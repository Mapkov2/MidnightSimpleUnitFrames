--- Runtime/MSUF_FontRuntime.lua
--- Runtime font refresh and deferred castbar/font apply wrappers.
--- Shared font application runtime helpers with stable exported globals.
---
--- FontRegistry resolves font keys and catalogues. This file applies the active
--- font/color/shadow settings to existing frames and schedules layout refreshes
--- when font metrics become available after login.

local addonName, MSUF = ...
local FILE = "Runtime/MSUF_FontRuntime.lua"
local Require, Optional = MSUF.Require, MSUF.Optional
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
MSUF.Fonts = MSUF.Fonts or {}

local type, tostring, tonumber, pairs = type, tostring, tonumber, pairs

local ExportPublic = MSUF.ExportPublic
local PublicGlobals = MSUF.PublicGlobals
-- Fonts.lua and the scheduler load well ahead of this file.
local GetFontFlags = Require("MSUF_GetFontFlags", FILE)
local GetFontPath = Require("MSUF_GetFontPath", FILE)
local ResolveFontPath = Require("MSUF_ResolveFontPath", FILE)
local ScheduleOnce = Require("MSUF_ScheduleOnce", FILE)

local EnsureDBSafe = MSUF.Util.EnsureDBSafe

--- REQUIRED: Kernel/MSUF_Util.lua is listed unconditionally in the TOC well
--- ahead of this file and is the only writer of the boss-token helper.
local GetBossIndexFromToken = Require("GetBossIndexFromToken", FILE, MSUF.Public)
-- The forced font recovery, exported as MSUF_RequestFontRecovery below.
local RequestFontRecovery

local function NormalizeFontScopeKey(key)
    if key == nil then return nil end
    key = tostring(key)
    if key == "" then return nil end
    if key == "tot" or key == "targetoftarget" then return "targettarget" end
    if key == "focus_target" or key == "focustargettarget" then return "focustarget" end
    if GetBossIndexFromToken(key) then return "boss" end
    if Require("GetArenaIndexFromToken", FILE, MSUF.Public)(key) then return "arena" end
    return key
end

local function CastbarUnitForFontScope(scope)
    if scope == "player" or scope == "target" or scope == "focus" or scope == "boss"
        or scope == "arena" then return scope end
    return nil
end

local UNITFRAME_FONT_ELEMENTS = {
    "Text", "NameText", "HealthText", "PowerText", "InlineToT", "StatusIndicators",
}
-- The threat text (Game/Shared/UnitFrames/MSUF_UF_ThreatText.lua) lays out its
-- own font, so the clients that offer it refresh it with the other unit texts.
if MSUF.Client.SupportsThreatText == true then
    UNITFRAME_FONT_ELEMENTS[#UNITFRAME_FONT_ELEMENTS + 1] = "ThreatIndicator"
end

local function ApplyScopedFontFollowers(scope, skipCastbars, skipClassPower, skipAuras)
    if scope then
        local castbarUnit = CastbarUnitForFontScope(scope)
        if skipCastbars ~= true and castbarUnit then
            Require("MSUF_ApplyCastbarVisualsForUnit", FILE)(castbarUnit)
        end
        local a3 = MSUF and MSUF.MSUF_Auras3
        if skipAuras ~= true and a3 and type(a3.ApplyFontsFromGlobal) == "function" then
            a3.ApplyFontsFromGlobal(scope, "FONT_RUNTIME_SCOPE")
        end
        -- Required by Kernel/MSUF_RuntimeContracts.lua like the castbar calls above.
        if skipClassPower ~= true and scope == "player" then
            Require("MSUF_ClassPower_Apply", FILE)({ fonts = true, playerHP = true })
        end
        return
    end

    if skipCastbars ~= true then Require("MSUF_UpdateCastbarVisuals_Immediate", FILE)() end
    local a3 = MSUF and MSUF.MSUF_Auras3
    if skipAuras ~= true and a3 and type(a3.ApplyFontsFromGlobal) == "function" then a3.ApplyFontsFromGlobal() end
    if skipClassPower ~= true then Require("MSUF_ClassPower_ApplyFonts", FILE)() end
    if MSUF.SwingTimer then MSUF.SwingTimer.ApplyFonts() end
end

local _MSUF_MatchesApplication = Require("MSUF_FontApplicationMatches", FILE)
local _MSUF_SetFontCheckedFn = Require("MSUF_SetFontChecked", FILE)

--- Cold-start font coordinator. Path/size readback may become exact before the
--- selected face's glyph metrics are active, so the first fanout is always
--- provisional. Unready retries touch one hidden FontString; a delayed epoch
--- transition performs one forced final fanout and then leaves no timer active.
local _fontSettle = {
    tuple = nil,
    path = nil,
    generation = 0,
    attempt = 0,
    pending = false,
    active = false,
    forceNext = false,
    recoveredPaths = {},
}
local MSUF_FONT_SETTLE_DELAYS = { 1.0, 0.5, 1.0, 2.0, 4.0, 8.0 }
local _measureFS
local _MSUF_ScheduleFontProbe
local _MSUF_RunFontProbe
local _fontRecoveryCombatFrame
local _fontFailureRecoveryPending = false

ExportPublic("MSUF_FontApplyEpoch", tonumber(MSUF_FontApplyEpoch) or 0)
local function _MSUF_FontCombatLocked()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function _MSUF_ScheduleLateFontRecovery()
    if _fontSettle.active
        or _fontSettle.timedOutTuple == _fontSettle.tuple
        or _fontFailureRecoveryPending
    then
        return
    end
    _fontFailureRecoveryPending = true
    local function RecoverLateFontString()
        _fontFailureRecoveryPending = false
        if not _fontSettle.active
            and _fontSettle.timedOutTuple ~= _fontSettle.tuple
        then
            RequestFontRecovery("LATE_FONTSTRING_FAILURE")
        end
    end
    ScheduleOnce("FONT_APPLY_FAILURE_RECOVERY", RecoverLateFontString)
end

ExportPublic("MSUF_OnFontApplyFailed", function(_, path)
    if _fontSettle.active or _fontSettle.timedOutTuple == _fontSettle.tuple then return end
    -- An unreadable file fails again after every recovery, so each font file gets one.
    path = path or ""
    if _fontSettle.recoveredPaths[path] then return end
    _fontSettle.recoveredPaths[path] = true
    _MSUF_ScheduleLateFontRecovery()
end)

local function _MSUF_BumpFontApplyEpoch()
    local epoch = (tonumber(MSUF_FontApplyEpoch) or 0) + 1
    ExportPublic("MSUF_FontApplyEpoch", epoch)
    return epoch
end

local function _MSUF_FontTuple(path, flags, fontKey)
    return tostring(path or ""):gsub("/", "\\"):lower()
        .. "\001" .. tostring(flags or "")
        .. "\001" .. tostring(fontKey or "")
end

local function _MSUF_BeginFontGeneration(path, flags, fontKey, force)
    local tuple = _MSUF_FontTuple(path, flags, fontKey)
    if _fontSettle.tuple ~= tuple then
        _fontSettle.recoveredPaths = {}
    elseif not force then
        return false
    end
    _fontSettle.tuple = tuple
    _fontSettle.path = path
    _fontSettle.generation = _fontSettle.generation + 1
    _fontSettle.attempt = 0
    _fontSettle.pending = false
    _fontSettle.active = true
    _fontSettle.timedOutTuple = nil
    _MSUF_BumpFontApplyEpoch()
    return true
end

local function _MSUF_DeferFontRecoveryAfterCombat(requested)
    if requested then
        _fontSettle.deferredRequest = true
        _fontSettle.deferredProbe = nil
    elseif not _fontSettle.deferredRequest then
        _fontSettle.deferredProbe = true
    end
    if not _fontRecoveryCombatFrame and type(CreateFrame) == "function" then
        local frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", function(self, event)
            if event ~= "PLAYER_REGEN_ENABLED" then return end
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            local runRequest, runProbe = _fontSettle.deferredRequest, _fontSettle.deferredProbe
            _fontSettle.deferredRequest, _fontSettle.deferredProbe = nil, nil
            if runRequest then
                RequestFontRecovery("PLAYER_REGEN_ENABLED")
            elseif runProbe and type(_MSUF_RunFontProbe) == "function" then
                _MSUF_RunFontProbe()
            end
        end)
        _fontRecoveryCombatFrame = frame
    end
    if _fontRecoveryCombatFrame then _fontRecoveryCombatFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
end

local function _ConfiguredFontReady(path)
    path = path or _fontSettle.path
    if type(path) ~= "string" or path == "" then return false end
    if not _measureFS then
        if not UIParent then return true end
        _measureFS = PixelLayoutRegion(UIParent:CreateFontString(nil, "BACKGROUND"), true)
        _measureFS:Hide()
    end
    if not _MSUF_SetFontCheckedFn(_measureFS, path, 14, "") then return false end
    -- If path or size do not match yet, the client is still publishing
    -- provisional/fallback font metrics.
    if not _MSUF_MatchesApplication(_measureFS, path, 14) then return false end
    _measureFS:SetText("ABCabcgjpqy0123")
    local w = _measureFS:GetStringWidth()
    return type(w) == "number" and w > 0
end

-- The login probe refreshes glyph metrics. A face that resolved after spawn still needs fresh specs.
local function UnitFontPathsMatch(path)
    local uf = MSUF.UF
    if not uf.spawned or uf.Config.dirty then return false end
    for _, spec in pairs(uf.Config.specs) do
        if spec.font ~= path then return false end
    end
    return true
end

local function ApplyFonts(loginPass, onlyKey, skipUnitFrames, skipCastbars, skipClassPower, skipAuras)
    EnsureDBSafe()
    local g = MSUF_DB.general
    local flags = GetFontFlags()
    local path = ResolveFontPath(GetFontPath(), 14, flags, g.fontKey)
    local forceGeneration = _fontSettle.forceNext == true
    _fontSettle.forceNext = false
    local newFontGeneration = _MSUF_BeginFontGeneration(path, flags, g.fontKey, forceGeneration)
    if newFontGeneration then
        _fontSettle.loginProbe = loginPass and forceGeneration
        -- Prewarm only; the delayed generation probe must confirm readiness.
        _ConfiguredFontReady(path)
    end
    local getColor = MSUF.MSUF_GetConfiguredFontColor or Optional("MSUF_GetConfiguredFontColor")
    local fr, fg, fb = 1, 1, 1
    if type(getColor) == "function" then
        fr, fg, fb = getColor()
    end
    fr, fg, fb = tonumber(fr) or 1, tonumber(fg) or 1, tonumber(fb) or 1

    onlyKey = NormalizeFontScopeKey(onlyKey)

    local pathKey = tostring(path) .. "|" .. tostring(flags) .. "|" .. tostring(fr) .. "|" .. tostring(fg) .. "|" .. tostring(fb)
    if PublicGlobals.MSUF_FontPathKey ~= pathKey then
        ExportPublic("MSUF_FontPathKey", pathKey)
        ExportPublic("MSUF_FontPathSerial", (PublicGlobals.MSUF_FontPathSerial or 0) + 1)
    end

    if skipUnitFrames ~= true then
        local keepSpecs = loginPass and _fontSettle.loginProbe and UnitFontPathsMatch(path)
        MSUF.UF.RefreshElements(onlyKey, UNITFRAME_FONT_ELEMENTS, "FONT_RUNTIME", keepSpecs)
    end

    -- Group name FontStrings are the source for Auras3 name-color overlays.
    -- Refresh them before Auras3 copies their font during the final fanout.
    if not onlyKey then
        local gf = MSUF and MSUF.GF
        if gf and type(gf.RefreshFonts) == "function" then gf.RefreshFonts() end
    end
    ApplyScopedFontFollowers(onlyKey, skipCastbars, skipClassPower, skipAuras)
    --- Registered font followers outside the unit-frame engine, looked up per
    --- full refresh on purpose: MSCB_ApplyFontsFromMSUF belongs to a separate
    --- companion addon that may load later or not at all, and
    --- MSUF_FocusKick_ApplyTimeTextFont is exported by
    --- Castbars/MSUF_FocusKickIcon.lua, which loads after this file.
    if not onlyKey then
        if MSUF and MSUF.MSUF_ApplyGameplayFontFromGlobal then MSUF.MSUF_ApplyGameplayFontFromGlobal() end
        local gcd = MSUF.Castbars and MSUF.Castbars.GCD
        if gcd and gcd.ApplyDetachedFonts then gcd.ApplyDetachedFonts() end
        if type(MSCB_ApplyFontsFromMSUF) == "function" then MSCB_ApplyFontsFromMSUF() end
        -- The optional Suite follows full font applies and cold-start recovery.
        MSUF.SuiteLink.ApplyFonts(true)
    end
    if not onlyKey then
        -- Castbars/MSUF_FocusKickIcon.lua loads after this file, and a media
        -- refresh can apply fonts while the core is still loading.
        local focusKickFont = MSUF.Optional("MSUF_FocusKick_ApplyTimeTextFont")
        if focusKickFont then focusKickFont() end
    end
    if _fontSettle.active then
        _MSUF_ScheduleFontProbe()
    end

    if PublicGlobals.MSUF_BossTestMode and MSUF_UnitEditModeActive and not PublicGlobals.MSUF_InCombat then
        local frames = (MSUF and MSUF.UF and MSUF.UF.frames) or {}
        local max = 5
        for i = 1, max do
            local bf = frames["boss" .. i]
            if bf and bf.isBoss and bf.ForceUpdate then
                bf:ForceUpdate("FONT_RUNTIME")
            end
        end
    end
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_UpdateAllFonts")
end

-- No apply flush follows a font recovery or the later probe, so they repaint an open boss or arena sample themselves.
local function RepaintOpenSamples()
    -- State/MSUF_ApplyService.lua loads after this file, and a media refresh can apply fonts while the core is still loading.
    local applyService = MSUF.ApplyService
    if applyService then applyService.RefreshActiveOpponentPreviews() end
end

_MSUF_RunFontProbe = function(expectedGeneration)
    if expectedGeneration and expectedGeneration ~= _fontSettle.generation then return end
    _fontSettle.pending = false
    if not _fontSettle.active then return end
    if _MSUF_FontCombatLocked() then
        _MSUF_DeferFontRecoveryAfterCombat(false)
        return
    end

    local generation = _fontSettle.generation
    _fontSettle.attempt = _fontSettle.attempt + 1
    if _ConfiguredFontReady(_fontSettle.path) then
        _MSUF_BumpFontApplyEpoch()
        _fontSettle.active = false
        ApplyFonts(_fontSettle.loginProbe)
        RepaintOpenSamples()

        if generation ~= _fontSettle.generation then
            _MSUF_ScheduleFontProbe()
            return
        end
        _fontSettle.attempt = 0
        return
    end

    if generation == _fontSettle.generation
        and _fontSettle.active
        and _fontSettle.attempt < #MSUF_FONT_SETTLE_DELAYS
    then
        _MSUF_ScheduleFontProbe()
    else
        _fontSettle.active = false
        _fontSettle.timedOutTuple = _fontSettle.tuple
    end
end

_MSUF_ScheduleFontProbe = function()
    if _fontSettle.pending or not _fontSettle.active then return end
    local delay = MSUF_FONT_SETTLE_DELAYS[_fontSettle.attempt + 1]
    if not delay then
        _fontSettle.active = false
        _fontSettle.timedOutTuple = _fontSettle.tuple
        return
    end
    local generation = _fontSettle.generation
    local function RunCapturedFontProbe()
        if generation ~= _fontSettle.generation then return end
        _MSUF_RunFontProbe(generation)
    end
    C_Timer.After(delay, RunCapturedFontProbe)
    _fontSettle.pending = true
end

RequestFontRecovery = function(reason)
    _fontSettle.forceNext = true
    if _MSUF_FontCombatLocked() then
        _MSUF_DeferFontRecoveryAfterCombat(true)
        return false
    end
    ApplyFonts(reason == "PLAYER_ENTERING_WORLD")
    RepaintOpenSamples()
end
local function UpdateAllFonts(...)
    return ApplyFonts(false, ...)
end
local function RequestExternalFontRecovery()
    -- Newly registered media may make a failed file readable.
    _fontSettle.recoveredPaths = {}
    return RequestFontRecovery()
end
ExportPublic("MSUF_RequestFontRecovery", RequestExternalFontRecovery)

MSUF.MSUF_UpdateAllFonts = UpdateAllFonts
ExportPublic("MSUF_UpdateAllFonts", UpdateAllFonts)

if not Optional("MSUF_UpdateAllFonts_Immediate") then
    ExportPublic("MSUF_UpdateAllFonts_Immediate", UpdateAllFonts)
    --- In combat the request becomes one forced recovery after combat;
    --- otherwise it applies at once.
    ExportPublic("MSUF_UpdateAllFonts", function(onlyKey)
        if _MSUF_FontCombatLocked() then
            _fontSettle.forceNext = true
            _MSUF_DeferFontRecoveryAfterCombat(true)
            return false
        end
        return UpdateAllFonts(onlyKey)
    end)
end

MSUF.Fonts.UpdateAllFonts = UpdateAllFonts
--- Namespaced mirror of the _G export above; new internal callers should use
--- this instead of the global.
MSUF.Fonts.RequestRecovery = RequestExternalFontRecovery

-- The per-frame init layout uses a font snapshot that can pre-date the font being
-- loadable, so kick one font apply + readiness-gated text relayout at login
-- through the same UpdateAllFonts path. Self-unregisters; the retry inside
-- UpdateAllFonts handles cold starts.
do
    local kick = CreateFrame("Frame")
    kick:RegisterEvent("PLAYER_ENTERING_WORLD")
    kick:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        RequestFontRecovery("PLAYER_ENTERING_WORLD")
    end)
end
