--- Player/vehicle GCD: native duration fill/text; keyed or OnCooldownDone teardown.
--- Secret fallback reads only NeverSecret isActive. Disabled feature unregisters events.
--- Settings and lifecycle details: Castbars/README.md.

local _, ns = ...
local Castbars = ns.Require("MSUF", "Castbars/MSUF_CastbarGCD.lua").Castbars
local Config = Castbars.Config
local Bridge = Castbars.Bridge
local Core = Castbars.Core
local Frames = Castbars.Frames
local GCD = Castbars.GCD
local Manager = Castbars.Manager
local Player = Castbars.Player
local PublicAPI = Castbars.PublicAPI
local Rounded = Castbars.Rounded
local Fade = Castbars.Style.Fade
local Utils = Castbars.Utils
local function RequireUtilsFunction(name)
    local provider = ns.Require(name, "Castbars/MSUF_CastbarGCD.lua", Utils)
    assert(type(provider) == "function", "Castbars/MSUF_CastbarGCD.lua requires Utils." .. name)
    return provider
end
local ApplyTexts = RequireUtilsFunction("CB_ApplyTexts")
local GetReverseFillSafe = RequireUtilsFunction("GetReverseFillSafe")

-- Kernel/MSUF_Util.lua and the Edit Mode public API load before this file.
local PixelLayoutRegion = ns.Require("MSUF_PixelLayoutRegion", "Castbars/MSUF_CastbarGCD.lua")
local EditModeAPI = ns.Require("MSUF_EditModeAPI", "Castbars/MSUF_CastbarGCD.lua")
local CreateFrame = CreateFrame
local GetTime = GetTime
local IS_FOREVER = ns.Client.IsForever == true
-- Kernel/MSUF_Scheduler.lua loads first in every TOC: keyed deadlines that
-- allocate nothing after the first use of a key.
local Scheduler = ns.Scheduler
local ScheduleAfter, CancelScheduled = Scheduler.ScheduleAfter, Scheduler.CancelScheduled
local SystemOff = ns.Lifecycle.SystemOff

--- The classic "Global Cooldown" dummy spell: querying its cooldown yields the
--- player's current GCD window.
local GCD_SPELL_ID = 61304

--- Safety cap for a secret GCD (2.5 s, the old 25 polls at 0.1 s). The GCD
--- never exceeds 1.5 s; anything past this is a stuck state we force-clear.
--- The poll fallback (no native completion frame) keeps the 0.1 s cadence.
local POLL_INTERVAL = 0.1
local POLL_MAX_TICKS = 25
local SECRET_FINISH_CAP = POLL_INTERVAL * POLL_MAX_TICKS
--- The finish deadline after a readable remaining time.
local FINISH_PAD = 0.03

-- Settings
local function GeneralDB()
    return Config.Read().general
end

local activeFrame, detachedFrame, detachedPreview, idleDuration, gcdBarSupported
local RefreshDetached, RegisterDetachedMover, FinishGCDBar

local function IsGCDBarEnabled(g)
    g = g or GeneralDB()
    return g ~= nil and g.showGCDBar == true
end

--- WoW Forever runs Classic Era spell data, and its client DB (build
--- 1.60.1.69876) has no row for the dummy spell. GetSpellCooldown then answers
--- nil, every instant would be skip-cached and the bar could never show, so
--- Forever arms the bar only while the client knows the spell (the answer is
--- kept for the session). Every other client keeps the unconditional path.
local function GCDBarSupported()
    if not IS_FOREVER then return true end
    if gcdBarSupported == nil then
        local spellAPI = C_Spell
        local doesSpellExist = spellAPI and spellAPI.DoesSpellExist
        gcdBarSupported = type(doesSpellExist) == "function" and doesSpellExist(GCD_SPELL_ID) == true
    end
    return gcdBarSupported
end

--- PLAYER_REGEN_DISABLED is delivered before InCombatLockdown() turns true, so
--- the combat-entry refresh also reads UnitAffectingCombat("player").
local function PlayerInCombat()
    return InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) == true
end

--- A client that cannot fill the bar (no Duration API, or Forever without the
--- GCD spell) and a session with Unit Frames off never show the separate bar
--- or its mover, even when an imported profile asks for it.
local function DetachedWantedFromGeneral(g)
    local spellAPI = C_Spell
    return g ~= nil and g.gcdBarDetached == true and GCDBarSupported() and not SystemOff("unitframes")
        and type(spellAPI) == "table" and type(spellAPI.GetSpellCooldownDuration) == "function"
end
local function DetachedWanted()
    return DetachedWantedFromGeneral(GeneralDB())
end
local function DetachedVisible(g)
    g = g or GeneralDB()
    return DetachedWantedFromGeneral(g) and ((detachedPreview and not InCombatLockdown())
        or (IsGCDBarEnabled(g) and (not g.gcdBarCombatOnly or PlayerInCombat())))
end
-- Keep the player's normal cast color cache in sync so the next real cast repaints.
local function PaintGCDColor(frame, g)
    if g and g.gcdBarColorEnabled == true then
        local color = g.gcdBarColor
        if type(color) == "table" then
            Utils.SetStatusBarColorIfChanged(frame.statusBar, tonumber(color[1] or color.r or color["1"]) or .2,
                tonumber(color[2] or color.g or color["2"]) or .75, tonumber(color[3] or color.b or color["3"]) or 1, 1)
            return
        end
    elseif not frame._msufDetachedGCD then
        local updateColor = Player.PlayerCastbar_UpdateColorForInterruptible
        if updateColor then updateColor(frame) end
        return
    end
    Utils.SetStatusBarColorIfChanged(frame.statusBar, .2, .75, 1, 1)
end

local function CreateDetachedSurface(parent, name)
    local frame = PixelLayoutRegion(CreateFrame("Frame", name, parent))
    frame.unit, frame._msufDetachedGCD = "player", true
    local bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, frame))
    bar:SetAllPoints(frame)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    frame.statusBar = bar
    local background = PixelLayoutRegion(bar:CreateTexture(nil, "BACKGROUND"))
    background:SetAllPoints(bar)
    background:SetColorTexture(.05, .05, .05, .8)
    frame.backgroundBar = background
    frame.castText = PixelLayoutRegion(bar:CreateFontString(nil, "OVERLAY"))
    frame.castText:SetPoint("LEFT", bar, "LEFT", 3, 0)
    frame.castText:SetJustifyH("LEFT")
    frame.castText:SetWordWrap(false)
    if frame.castText.SetMaxLines then frame.castText:SetMaxLines(1) end
    frame.timeText = PixelLayoutRegion(bar:CreateFontString(nil, "OVERLAY"))
    frame.timeText:SetPoint("RIGHT", bar, "RIGHT", -3, 0)
    frame.timeText:SetJustifyH("RIGHT")
    frame.timeText:SetWordWrap(false)
    if frame.timeText.SetMaxLines then frame.timeText:SetMaxLines(1) end
    frame.icon = PixelLayoutRegion(bar:CreateTexture(nil, "ARTWORK"))
    frame.icon:SetPoint("RIGHT", bar, "LEFT", -2, 0)
    frame.icon:SetTexCoord(.07, .93, .07, .93)
    frame:Hide()
    return frame
end

local function EnsureDetached()
    if not detachedFrame then
        local frame = CreateDetachedSurface(UIParent, "MSUF_DetachedGCDBar")
        Frames.Register("gcd", nil, frame)
        frame.unit, frame._msufDetachedGCD = "player", true
        frame:SetFrameStrata("MEDIUM")
        frame:EnableMouse(false)
        detachedFrame = frame
        -- The castbar shape (Castbars/MSUF_CastbarRounded.lua); in combat it waits for combat end.
        Rounded.RoundedCastbar_RefreshFrame(frame)
    end
    return detachedFrame
end
--- Geometry, opacity and fonts follow the settings, not the GCD: only the
--- settings, profile and Edit Mode paths pass layout = true.
local function ReleaseDetachedAnchor(frame)
    if frame._msufGCDAttached then
        ns.EditModeController.Registry.ReleaseAnchor(frame)
        frame._msufGCDAttached = nil
    end
end

-- Updating this one property leaves any running GCD and its duration intact.
function GCD.ApplyDetachedLayer(general)
    if detachedFrame then ns.UF.Layers.ApplyHUDLayer(detachedFrame, general.castbarGCDLayer) end
end

-- The attached bar borrows the player castbar's text. Only a separate bar
-- owns FontStrings, and an active cooldown must survive a font refresh.
local ApplyResolvedFont = ns.Require("MSUF_ApplyResolvedFont", "Castbars/MSUF_CastbarGCD.lua")
local function ApplyDetachedText(fs, g, prefix, font, autoSize)
    local source, base = ns.Castbars.Visuals.TextStyleSource(g, prefix)
    local face = source[base .. "Font"]
    if face and face ~= "" and face ~= "GLOBAL" then font = nil else face = g.fontKey end
    local flags, shadow, opacity, distance = ns.MSUF_ResolveHUDTextStyle(g, prefix, g, false)
    local size = tonumber(g[prefix .. "FontSize"]) or 0
    size = size > 0 and math.max(6, math.min(48, size)) or autoSize
    ApplyResolvedFont(fs, font, size, flags, face)
    local r, green, b = ns.MSUF_NormalizeRGB(g[prefix .. "Color"], 1, 1, 1)
    fs:SetTextColor(r, green, b, 1)
    if shadow then
        fs:SetShadowOffset(distance, -distance)
        fs:SetShadowColor(0, 0, 0, opacity)
    else
        fs:SetShadowOffset(0, 0)
    end
    return size
end

local function SetDetachedTextSpace(frame, showTime)
    local room = showTime and frame._msufGCDNameWithTime or frame._msufGCDNameOnly
    frame._msufGCDTimeShown = showTime
    frame.timeText:SetShown(showTime)
    frame.castText:SetWidth(math.max(1, room))
    frame.castText:SetShown(room > 0)
end

local function ApplyDetachedFonts(frame, g, width)
    local font = Core.GetFontPath() or STANDARD_TEXT_FONT
    local autoSize = math.min(12, math.max(8, (tonumber(g.gcdBarHeight) or 12) - 2))
    local nameSize = ApplyDetachedText(frame.castText, g, "gcdBarSpell", font, autoSize)
    local timeSize = ApplyDetachedText(frame.timeText, g, "gcdBarTime", font, autoSize)
    -- A font-only refresh must also update both budgets for the next binding transition.
    local inner = math.max(1, (width or frame:GetWidth()) - 6)
    local timer = math.min(inner, math.ceil(timeSize * 2.5))
    local room = inner - timer - 3
    frame._msufGCDNameOnly = inner
    frame._msufGCDNameWithTime = room >= nameSize and room or 0
    frame.timeText:SetWidth(timer)
    local showTime = g.showGCDBarTime ~= false
    local wasRequested = frame._msufGCDTimeRequested
    frame._msufGCDTimeRequested = showTime
    if frame == detachedFrame and frame._msufGCDActive then
        -- Only a change of setting needs to bind or disable a running GCD.
        if showTime and wasRequested == false then
            Castbars.Runtime:BindNativeTimeText(frame, frame.statusBar._msufTimerDuration, "CURRENT")
        elseif not showTime and frame._msufNativeTimeBound then
            Castbars.Runtime:DisableNativeTimeText(frame)
        end
        showTime = frame._msufNativeTimeBound == true
    end
    SetDetachedTextSpace(frame, showTime)
end
function GCD.ApplyDetachedFonts()
    if detachedFrame then ApplyDetachedFonts(detachedFrame, GeneralDB()) end
end

local function LayoutDetached(frame, g, parent)
    if frame == detachedFrame then
        GCD.ApplyDetachedLayer(g)
        if g.gcdBarAnchor and g.gcdBarAnchor ~= "none" and (g.showGCDBar or detachedPreview) then
            parent = ns.EditModeController.Registry.AnchorParent(frame, g.gcdBarAnchor, "CENTER")
            frame._msufGCDAttached = true
        else
            ReleaseDetachedAnchor(frame)
        end
    end
    PaintGCDColor(frame, g)
    local height = math.max(4, math.min(50, tonumber(g.gcdBarHeight) or 12))
    local width = math.max(40, math.min(600, tonumber(g.gcdBarWidth) or 180))
    frame:SetSize(width, height)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", parent or UIParent, "CENTER", tonumber(g.gcdBarX) or 0, tonumber(g.gcdBarY) or -180)
    local baseAlpha = (tonumber(g.gcdBarOpacity) or 100) / 100
    frame._msufBaseAlpha = baseAlpha
    frame._msufDetachedAlpha = nil
    if frame ~= detachedFrame then frame:SetAlpha(baseAlpha) end
    frame.icon:SetSize(height, height)
    ApplyDetachedFonts(frame, g, width)
    frame._msufIdleState = nil
    frame._msufLaidOut = true
end
--- A finished GCD leaves the bar bound to its expired duration (ClearTimer
--- only drops the runtime's bookkeeping), which keeps the fill at its end.
--- Rebind an empty duration so the idle background shows an empty bar.
local function BindIdleDuration(statusBar)
    if not idleDuration then
        local durationUtil = C_DurationUtil
        if not (durationUtil and durationUtil.CreateDuration) then return end
        idleDuration = durationUtil.CreateDuration()
    end
    if not statusBar.SetTimerDuration then return end
    idleDuration:Reset()
    statusBar:SetTimerDuration(idleDuration)
end
local function SetDetachedVisualsShown(frame, shown)
    if frame._msufDetachedVisualShown == shown then return end
    frame._msufDetachedVisualShown = shown
    frame.statusBar:SetShown(shown)
    local outline = frame._msufOutlineHost
    if outline then
        if shown then
            if outline._msufHiddenByGCDIdle then
                outline._msufHiddenByGCDIdle = nil
                outline:Show()
            end
        elseif outline:IsShown() then
            outline._msufHiddenByGCDIdle = true
            outline:Hide()
        end
    end
    local rounded = frame._msufRoundedCastbarOutlineHost
    if rounded then
        if shown then
            if rounded._msufHiddenByGCDIdle then
                rounded._msufHiddenByGCDIdle = nil
                rounded:Show()
            end
        elseif rounded:IsShown() then
            rounded._msufHiddenByGCDIdle = true
            rounded:Hide()
        end
    end
end
RefreshDetached = function(layout, general)
    local g = general or GeneralDB()
    if not g then return end
    if not DetachedWantedFromGeneral(g) then
        if detachedFrame then
            ReleaseDetachedAnchor(detachedFrame)
            detachedFrame:Hide()
            detachedFrame._msufDetachedShown = false
            detachedFrame._msufDetachedAlpha = nil
        end
        return
    end
    local frame = EnsureDetached()
    if layout == true or not frame._msufLaidOut then LayoutDetached(frame, g) end
    local visible = DetachedVisible(g)
    local active = frame._msufGCDActive == true
    local iconShown = g.showGCDBarSpell ~= false and (active or detachedPreview == true)
    if not frame._msufIconShown then
        frame.icon:Show()
        frame._msufIconShown = true
    end
    local iconAlpha = iconShown and 1 or 0
    if frame._msufIconAlpha ~= iconAlpha then
        frame.icon:SetAlpha(iconAlpha)
        frame._msufIconAlpha = iconAlpha
    end
    if active then
        frame._msufIdleState = nil
    else
        -- Idle texts and the preview sample are written once per state.
        local idleState = "idle"
        if detachedPreview then
            idleState = (g.showGCDBarSpell ~= false and "spell" or "") .. (g.showGCDBarTime ~= false and "+time" or "")
        end
        if frame._msufIdleState ~= idleState then
            frame._msufIdleState = idleState
            frame.statusBar:SetValue(detachedPreview and .65 or 0)
            frame.castText:SetText(detachedPreview and g.showGCDBarSpell ~= false and "GCD" or "")
            frame.timeText:SetText(detachedPreview and g.showGCDBarTime ~= false and "0.8" or "")
            if detachedPreview then frame.icon:SetTexture(136243) end
        end
    end
    if not visible then
        if frame._msufDetachedShown ~= false or frame:IsShown() then
            frame:Hide()
            frame._msufDetachedShown = false
        end
        frame._msufDetachedAlpha = nil
        return
    end
    local shown = (active or detachedPreview or g.gcdBarIdle == true) and true or false
    local targetAlpha = shown and (frame._msufBaseAlpha or 1) or 0
    if frame._msufDetachedAlpha ~= targetAlpha then
        frame:SetAlpha(targetAlpha)
        frame._msufDetachedAlpha = targetAlpha
    end
    SetDetachedVisualsShown(frame, shown)
    if not frame._msufDetachedShown or not frame:IsShown() then
        frame:Show()
        frame._msufDetachedShown = true
    end
end
-- The shared edit bridge owns dragging, nudging and history. Keep dimensions in
-- the captured state so its popup controls also participate in undo/discard.
local function DetachedPosition()
    local g = GeneralDB() or {}
    return { x = g.gcdBarX or 0, y = g.gcdBarY or -180, anchor = g.gcdBarAnchor or "none",
        width = g.gcdBarWidth or 180, height = g.gcdBarHeight or 12 }
end
local function SetDetachedPosition(position)
    local db = Config.Source()
    local g = db and db.general
    if not g or InCombatLockdown() then return false end
    g.gcdBarX, g.gcdBarY = position.x, position.y
    if type(position.anchor) == "string" then g.gcdBarAnchor = position.anchor end
    if position.width then g.gcdBarWidth = position.width end
    if position.height then g.gcdBarHeight = position.height end
    Config.Refresh()
    RefreshDetached(true)
    RegisterDetachedMover()
    if detachedFrame and detachedFrame._moverRegistered then
        EditModeAPI.RefreshElement("MSUF.GCD", "bar")
    end
    return true
end
local function Text(label) return ns.Translate and ns.Translate(label) or label end
local function DimensionControl(id, label, key, default, min, max)
    return { id = id, label = Text(label), kind = "number", min = min, max = max, step = 1,
        get = function()
            local g = GeneralDB()
            return g and g[key] or default
        end,
        set = function(value)
            local db = Config.Source()
            local g = db and db.general
            if not g or InCombatLockdown() then return false end
            g[key] = math.max(min, math.min(max, value))
            Config.Refresh()
            RefreshDetached(true)
            return true
        end }
end
RegisterDetachedMover = function()
    if not DetachedWanted() or detachedFrame and detachedFrame._moverRegistered then return end
    EnsureDetached()
    detachedFrame._moverRegistered = EditModeAPI.RegisterElement("MSUF.GCD", {
        id = "bar", label = Text("GCD Bar"), group = Text("Castbars"), order = 115,
        getFrame = function() return detachedFrame end,
        -- Placement stays editable while the master toggle or combat-only rule
        -- keeps the real bar hidden; entering Edit Mode never enables gameplay.
        isEnabled = DetachedWanted,
        getAnchorFrame = function() if DetachedWanted() and IsGCDBarEnabled() then return detachedFrame end end,
        getPosition = DetachedPosition, setPosition = SetDetachedPosition,
        captureState = DetachedPosition, restoreState = SetDetachedPosition,
        resetPosition = function() return SetDetachedPosition({ x = 0, y = -180, anchor = "none", width = 180, height = 12 }) end,
        extraControls = {
            DimensionControl("width", "Width", "gcdBarWidth", 180, 40, 600),
            DimensionControl("height", "Height", "gcdBarHeight", 12, 4, 50),
        },
        onSessionChanged = function(enabled)
            if enabled and activeFrame then FinishGCDBar(activeFrame) end
            detachedPreview = enabled
            RefreshDetached(true)
        end,
    }) == true
end

-- Static spell metadata cache (name/icon for instants, skip set)
--- Only spell metadata classifies hard-casts and off-GCD spells. An inactive
--- global window says nothing about the spell that just succeeded.
local spellSkip = {}
local spellNames = {}
local spellIcons = {}

-- MSUF_CastbarUtils.lua loads first and owns the shared scalar unwrapper.
local PlainNumber = RequireUtilsFunction("Castbar_PlainNumber")

--- Resolves and caches name/icon for an instant spell. Returns nil for
--- hard-casts; only spells with no GCD trigger enter the skip set.
local function ResolveInstantSpell(spellID)
    local name = spellNames[spellID]
    if name ~= nil then return name, spellIcons[spellID] end

    local spellAPI = C_Spell
    local getInfo = spellAPI and spellAPI.GetSpellInfo
    if type(getInfo) ~= "function" then return nil end

    local info = getInfo(spellID)
    if not info then return nil end

    -- Static spell data; plain on 12.1. An unreadable castTime is not cached:
    -- do not show, do not poison the skip set.
    local castTime = PlainNumber(info.castTime)
    if castTime == nil then return nil end
    if castTime > 0 then
        return nil
    end

    -- The second scalar describes this spell's own start-recovery (GCD),
    -- independently of any window another spell left running. Missing/secret
    -- metadata can seed an idle bar, but cannot identify a running bar's owner.
    -- Nothing is cached until the spell's own GCD trigger is verified.
    local getBaseCooldown = GetSpellBaseCooldown
    local gcdMS
    if type(getBaseCooldown) == "function" then
        local _, ms = getBaseCooldown(spellID)
        gcdMS = PlainNumber(ms)
    end
    if gcdMS == 0 then
        spellSkip[spellID] = true
        return nil
    end
    if gcdMS and gcdMS < 0 then return nil end

    name = info.name or ""
    if gcdMS == nil then
        if activeFrame and activeFrame._msufGCDActive == true then return nil end
        return name, info.iconID
    end
    spellNames[spellID] = name
    spellIcons[spellID] = info.iconID
    return name, info.iconID
end

-- Bar lifecycle
-- Exactly one GCD bar is active at a time (activeFrame), so its finish
-- callbacks are module-level keys of the Kernel scheduler.
local OnFinishTimer, OnPollTicker, OnSecretCap
local finishWake, finishWakeUnsupported, finishWakeArmed
-- The scheduler key of the pending finish deadline, if any.
local armedKey
local pollTicks = 0

local function Arm(key, delay)
    armedKey = key
    ScheduleAfter(key, delay, key)
end

local function CancelFinishTimers()
    if armedKey then
        CancelScheduled(armedKey)
        armedKey = nil
    end
    if finishWakeArmed then
        finishWakeArmed = false
        finishWake:Clear()
    end
end

--- A real cast/channel/empower or its interrupt feedback, a deliberate visual
--- hold, owns the bar; the GCD bar must never touch the frame while any of
--- these is active.
local function BarOwnedByRealCast(frame)
    return frame.MSUF_castActive == true
        or frame._msufActiveCastUnit ~= nil
        or frame.isEmpower == true
        or (frame.interruptFeedbackEndTime ~= nil and GetTime() < frame.interruptFeedbackEndTime)
end

FinishGCDBar = function(frame)
    if not frame then return end
    -- Cancel before the active check: a stray deadline must never survive an
    -- already-cleared GCD state.
    CancelFinishTimers()
    if frame._msufGCDActive ~= true then return end
    frame._msufGCDActive = nil

    -- A real cast took over: its apply path already rebound timer, text and
    -- color. Only drop GCD ownership.
    if BarOwnedByRealCast(frame) then return end

    local runtime = Castbars.Runtime
    if runtime then
        runtime:DisableNativeTimeText(frame)
        runtime:ClearTimer(frame.statusBar)
    end
    if frame._msufDetachedGCD then BindIdleDuration(frame.statusBar) end

    -- An edit-mode test cast that started mid-GCD owns the visuals now; only
    -- the native bindings above needed to be released.
    if frame.MSUF_testMode == true then return end

    ApplyTexts(frame, nil, "", "")

    if frame._msufDetachedGCD then RefreshDetached() else frame:Hide() end
end

--- Secret cooldown values: SpellCooldownInfo.isActive is NeverSecret, so this
--- stays legal when startTime/duration are not. The client builds a new
--- SpellCooldownInfo table per call (about half a kilobyte), so readable
--- GCDs use their duration object instead (GCDActive).
local function GCDStillActive()
    local spellAPI = C_Spell
    local getCooldown = spellAPI and spellAPI.GetSpellCooldown
    if type(getCooldown) ~= "function" then return false end
    local cooldown = getCooldown(GCD_SPELL_ID)
    return cooldown ~= nil and cooldown.isActive == true
end

--- The plain remaining time of a duration object, or nil when it has none
--- (secret values, no getter). HasSecretValues is ReturnsNeverSecret.
local function PlainRemaining(durationObj)
    if not durationObj then return nil end
    local hasSecret = durationObj.HasSecretValues
    if hasSecret and hasSecret(durationObj) == true then return nil end
    local getRemaining = durationObj.GetRemainingDuration or durationObj.GetRemaining
    if type(getRemaining) ~= "function" then return nil end
    return PlainNumber(getRemaining(durationObj))
end

--- Is the GCD running at this synchronous UNIT_SPELLCAST_SUCCEEDED? A readable
--- GCD duration answers it (isActive is true exactly while the GCD window has
--- time left; the GCD dummy spell is never held); a secret or missing one asks
--- the NeverSecret isActive.
local function GCDActive(durationObj)
    local remaining = PlainRemaining(durationObj)
    if remaining ~= nil then return remaining > 0 end
    return GCDStillActive()
end

OnFinishTimer = function()
    armedKey = nil
    local frame = activeFrame
    if not frame then return end
    FinishGCDBar(frame)
end

OnSecretCap = function() OnFinishTimer() end

OnPollTicker = function()
    armedKey = nil
    local frame = activeFrame
    if not frame then return end
    pollTicks = pollTicks + 1
    if frame._msufGCDActive ~= true
        or pollTicks >= POLL_MAX_TICKS
        or not GCDStillActive()
    then
        FinishGCDBar(frame)
        return
    end
    Arm(OnPollTicker, POLL_INTERVAL)
end

--- The hidden Cooldown frame whose native OnCooldownDone ends a secret GCD.
local function FinishWake()
    if finishWake or finishWakeUnsupported then return finishWake end
    local frame = CreateFrame("Cooldown", nil, UIParent)
    if not (frame and frame.SetCooldownFromDurationObject and frame.Clear) then
        finishWakeUnsupported = true
        return nil
    end
    frame:SetSize(1, 1)
    frame:SetAlpha(0)
    if frame.SetDrawSwipe then frame:SetDrawSwipe(false) end
    if frame.SetDrawEdge then frame:SetDrawEdge(false) end
    if frame.SetDrawBling then frame:SetDrawBling(false) end
    if frame.SetHideCountdownNumbers then frame:SetHideCountdownNumbers(true) end
    frame:SetScript("OnCooldownDone", function()
        if not finishWakeArmed then return end
        finishWakeArmed = false
        -- The secret cap is still armed (armedKey): FinishGCDBar cancels it.
        -- OnFinishTimer would forget the key first and leave the cap to end
        -- the next GCD.
        local active = activeFrame
        if active then FinishGCDBar(active) else CancelFinishTimers() end
    end)
    frame:Show()
    finishWake = frame
    return frame
end

local function ArmFinish(durationObj)
    CancelFinishTimers()

    -- Preferred: one exact deadline from the plain remaining time.
    local remaining = PlainRemaining(durationObj)
    if remaining and remaining > 0 then
        Arm(OnFinishTimer, remaining + FINISH_PAD)
        return
    end

    -- Secret cooldown: the native completion of the same duration, capped.
    local wake = FinishWake()
    if wake then
        finishWakeArmed = true
        wake:SetCooldownFromDurationObject(durationObj, true)
        Arm(OnSecretCap, SECRET_FINISH_CAP)
        return
    end

    -- No native completion frame: coarse NeverSecret poll, hard-capped.
    pollTicks = 0
    Arm(OnPollTicker, POLL_INTERVAL)
end

local function StartGCDBar(frame, spellName, iconID, durationObj, general)
    if activeFrame and activeFrame ~= frame then FinishGCDBar(activeFrame) end
    activeFrame = frame
    local runtime = Castbars.Runtime
    local statusBar = frame.statusBar
    if not (runtime and statusBar) then return end

    --- One mutable duration container per frame (shared with the cast path);
    --- Assign copies the GCD window into it without allocating.
    local stable = runtime:RetainDuration(frame, durationObj)

    local reverseFill = GetReverseFillSafe(frame, false) == true

    -- C-side fill or nothing: without a working SetTimerDuration there is no
    -- zero-cost way to animate the GCD, and this module never installs an
    -- OnUpdate tick.
    if not runtime:ApplyTimer(statusBar, stable, reverseFill, false, true) then
        return
    end

    -- Ends the last cast's fade-out here: later it would hide this bar and clear its texts.
    if Fade.IsFadingOut(frame) then Fade.Cancel(frame) end

    frame._msufGCDActive = true
    frame.interruptFeedbackEndTime = nil

    local g = general or GeneralDB()
    local showSpell = g == nil or g.showGCDBarSpell ~= false
    local icon = frame.icon
    -- The attached bar still holds the last cast's icon: a hidden spell clears it.
    if icon and (iconID or not showSpell or frame._msufPickupIconShown) then
        icon:SetTexture(showSpell and iconID or nil)
    end
    if frame._msufPickupIconShown then frame._msufPickupIconShown = false end
    ApplyTexts(frame, nil, showSpell and spellName or "", nil)

    local timeBound = false
    if (g == nil or g.showGCDBarTime ~= false) and frame.timeText then
        timeBound = runtime:BindNativeTimeText(frame, stable, "CURRENT")
    else
        runtime:DisableNativeTimeText(frame)
        ApplyTexts(frame, nil, nil, "")
    end

    -- An empowered, faded or interrupted cast leaves these, and the painter reads them.
    frame._msufActiveSpellID = nil
    frame.isNotInterruptible = nil
    PaintGCDColor(frame, g)

    if frame._msufDetachedGCD then
        if frame._msufGCDTimeShown ~= timeBound and frame._msufLaidOut then
            SetDetachedTextSpace(frame, timeBound)
        end
        RefreshDetached(nil, g)
    else
        -- What the cast before left on the attached bar.
        if frame.MSUF_latencyLastDurSec then Player.PlayerCastbar_UpdateLatencyZone(frame) end
        if frame._msufPlayerTargetPainted then Player.UpdateTargetText(frame) end
        if frame._msufPlayerChannelTickRuntimeActive then Castbars.ChannelTicks.PlayerChannelHasteMarkers_Hide(frame) end
        frame:Show()
    end
    ArmFinish(stable)
end

-- Driver: UNIT_SPELLCAST_SUCCEEDED -> GCD bar
local driver = MSUF.Lifecycle.OwnSystemFrame("unitframes", PixelLayoutRegion(CreateFrame("Frame", "MSUF_GCDBarDriver")))
local succeededRegistered, startRegistered = false, false

local function SyncRegistration()
    RefreshDetached(true)
    RegisterDetachedMover()
    if detachedFrame and detachedFrame._moverRegistered then
        EditModeAPI.RefreshElement("MSUF.GCD", "bar")
    end
    local want = IsGCDBarEnabled() and GCDBarSupported() and not SystemOff("unitframes")
    local g = GeneralDB()
    -- The player castbar normally invalidates cached instant metadata at
    -- START. Its event handler is absent on Blizzard and hidden backends.
    local needStart = want and DetachedWantedFromGeneral(g) and not Bridge.IsCastbarEnabledForUnit("player")
    GCD.invalidateInstantSpellActive = want and not needStart
    if needStart ~= startRegistered then
        startRegistered = needStart
        if needStart then
            driver:RegisterUnitEvent("UNIT_SPELLCAST_START", "player", "vehicle")
        else
            driver:UnregisterEvent("UNIT_SPELLCAST_START")
        end
    end
    -- Settings can change during an instant. The detached surface was refreshed above.
    if want and activeFrame and activeFrame._msufGCDActive and not activeFrame._msufDetachedGCD
        and not activeFrame.MSUF_testMode and not BarOwnedByRealCast(activeFrame) then
        PaintGCDColor(activeFrame, g)
    end
    if want and DetachedWanted() and g.gcdBarCombatOnly then
        driver:RegisterEvent("PLAYER_REGEN_DISABLED")
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        driver:UnregisterEvent("PLAYER_REGEN_DISABLED")
        driver:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
    if want == succeededRegistered then return end
    succeededRegistered = want
    if want then
        driver:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "vehicle")
    else
        driver:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    end
end

local function OnSucceeded(spellID)
    local general = GeneralDB()
    -- Guard against stale registration after a profile switch: read the live
    -- setting and self-heal the event registration.
    if not IsGCDBarEnabled(general) then
        SyncRegistration()
        return
    end

    spellID = PlainNumber(spellID)
    if not spellID or spellSkip[spellID] then return end

    local detached = DetachedWantedFromGeneral(general)
    if detached and (detachedPreview or not DetachedVisible(general)) then return end
    local frame = detached and EnsureDetached() or Frames.player
    if frame then
        if BarOwnedByRealCast(frame) then return end
        if frame.MSUF_testMode then return end
    end

    local spellName, iconID = ResolveInstantSpell(spellID)
    if spellName == nil then return end

    -- Verified metadata may replace attribution; unknown metadata only seeds
    -- an idle bar. The global duration supplies the window, not classification.
    local spellAPI = C_Spell
    local getDuration = spellAPI and spellAPI.GetSpellCooldownDuration
    local durationObj = type(getDuration) == "function" and getDuration(GCD_SPELL_ID) or nil
    if not GCDActive(durationObj) then return end

    if not detached and not Bridge.IsCastbarEnabledForUnit("player") then
        return
    end

    if not frame then
        local init = Manager.InitSafePlayerCastbar
        if type(init) ~= "function" then return end
        init()
        frame = Frames.player
        if not frame then return end
    end

    if not durationObj then return end

    StartGCDBar(frame, spellName, iconID, durationObj, general)
end

driver:SetScript("OnEvent", function(_, event, _, _, spellID)
    if event == "PLAYER_ENTERING_WORLD" then
        Config.Refresh()
        SyncRegistration()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        RefreshDetached()
        return
    end
    if event == "UNIT_SPELLCAST_START" then
        GCD.InvalidateInstantSpell(spellID)
        return
    end
    OnSucceeded(spellID)
end)
--- Kept registered permanently: fires once per loading screen and re-syncs the
--- SUCCEEDED registration after login-time profile binding.
driver:RegisterEvent("PLAYER_ENTERING_WORLD")

-- Public API (menu + castbar apply pipeline)
local Publish = PublicAPI.Publish

GCD.CreateSurface = function(parent, detached)
    if detached then return CreateDetachedSurface(parent) end
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    frame.unit, frame._msufPreviewScope, frame._msufIsPreview = "player", true, true
    Frames.BuildPlayerCastbarElements(frame)
    return frame
end
GCD.LayoutSurface = LayoutDetached
GCD.SetDetachedPosition = SetDetachedPosition
local function InvalidateInstantSpell(spellID)
    if not IsGCDBarEnabled(GeneralDB()) then return end
    spellID = PlainNumber(spellID)
    if spellID then
        spellNames[spellID], spellIcons[spellID], spellSkip[spellID] = nil, nil, nil
        return
    end
    -- Midnight can hide the event's spellID. Forget only positive metadata in
    -- place so a later successful event resolves the current cast state again.
    for id in pairs(spellNames) do
        spellNames[id], spellIcons[id] = nil, nil
    end
end
GCD.InvalidateInstantSpell = InvalidateInstantSpell
GCD.PaintSample = function(frame, g)
    if not frame._msufDetachedGCD then
        Castbars.Visuals.RefreshCastbarFrame(frame, "player", g)
        if frame.latencyBar then frame.latencyBar:Hide() end
    end
    PaintGCDColor(frame, g)
    frame.statusBar:SetReverseFill(GetReverseFillSafe(frame, false) == true)
    frame.statusBar:SetMinMaxValues(0, 1)
    frame.statusBar:SetValue(.65)
    local showSpell = g.showGCDBarSpell ~= false
    ApplyTexts(frame, nil, showSpell and "GCD" or "", g.showGCDBarTime ~= false and "0.8" or "")
    frame.icon:SetTexture(showSpell and 136243 or nil)
    if frame._msufDetachedGCD then
        frame.icon:SetShown(showSpell)
        Rounded.RoundedCastbar_RefreshFrame(frame)
    end
    frame:Show()
end
GCD.GCDBar_IsSupported = GCDBarSupported
Publish("MSUF_GCDBar_IsSupported", GCD.GCDBar_IsSupported)
GCD.GCDBar_SyncRegistration = SyncRegistration
GCD.GCDBar_RefreshLayout = function()
    Config.Refresh()
    if activeFrame then FinishGCDBar(activeFrame) end
    SyncRegistration()
end
Publish("MSUF_GCDBar_RefreshLayout", GCD.GCDBar_RefreshLayout)

GCD.SetGCDBarEnabled = function(enabled)
    local db = Config.Source()
    local g = db and db.general
    if g then
        g.showGCDBar = (enabled == true)
    end
    Config.Refresh()
    SyncRegistration()
    if not enabled then
        FinishGCDBar(activeFrame)
        RefreshDetached()
    end
end
Publish("MSUF_SetGCDBarEnabled", GCD.SetGCDBarEnabled)
