--- EditMode/MSUF_EditMode_Compat.lua - Edit Mode global entry points
--- Global entry points other files call: the Edit Mode switch, the popup and
--- preview syncs and the castbar anchor toggle. (MSUF_EditState is published
--- by Core, which loads first.)
local _, MSUF = ...
local Preview = MSUF.Require("MSUF", "Shell/EditMode/MSUF_EditMode_Compat.lua").UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table",
  "MSUF: missing required dependency 'UF.Preview' required by Shell/EditMode/MSUF_EditMode_Compat.lua")
local validateKind = type(Preview.Validate)
assert(validateKind == "function",
  "MSUF: missing required dependency 'UF.Preview.Validate' required by Shell/EditMode/MSUF_EditMode_Compat.lua")
Preview.Validate("Shell/EditMode/MSUF_EditMode_Compat.lua")
local previewState = Preview.State
-- Functions other modules publish are resolved where they are called
-- (most load after Edit Mode): MSUF.Require raises naming this file when
-- one is missing, and a hook installed on the global still applies.
local CALLER = "Shell/EditMode/MSUF_EditMode_Compat.lua"
local RunNextFrame = MSUF.Require("MSUF_Scheduler", CALLER).RunWorkNextFrame
local SetAllOff = Preview.Bind("all", false)
local SetBossOff = Preview.Bind("boss", false)
local SetArenaOff = Preview.Bind("arena", false)
local SetUnitPageOff = Preview.Bind("unitPage", false)
local SetAllOn = Preview.Bind("all", true)
local SetBossOn = Preview.Bind("boss", true)
local SetArenaOn = Preview.Bind("arena", true)
local ExportPublic = MSUF.ExportPublic
local PublicGlobals = MSUF.PublicGlobals
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end
--- Loads with Elements: without a registry neither runs.
if not EM2.Registry then return end

local U = EM2.Util or {}
local IsConfigCombatLocked = U.IsConfigCombatLocked
local FrameRectToUI = MSUF.Require("MSUF_UF_FrameRectToUI", CALLER)
local RefreshUFPreview = EM2.Movers.RefreshUFPreview

--- Calls a collaborator that loads later or may be absent, resolved per call
--- so a wrapper installed on its global still applies.
--- --- MSUF_IsInEditMode ---
local function MSUF_IsInEditMode()
    if EM2.State then return EM2.State.IsActive() end
    return previewState.editMode == true
end
ExportPublic("MSUF_IsInEditMode", MSUF_IsInEditMode)

local function OpenMoverPopup(prefix, fallback, unit, parent)
    if EM2.Popups then
        EM2.Popups.Open(prefix and (prefix .. tostring(unit or "")) or unit, parent)
    elseif fallback and fallback.Open then
        fallback.Open(unit, parent)
    end
end

--- Castbar code calls this after it moves, resizes or re-anchors a castbar
--- (MSUF_ApplyCastbarUnitAndSync, behind the menu, the castbar popup and the
--- castbar preview drag). Movers are snapshots of their frame's rect, so while
--- Edit Mode is open the castbar's mover is put back on the castbar here, and
--- the toolbar's X/Y/W/H readout follows when that castbar is selected.
local CASTBAR_MOVER_KEYS = {
    player = "castbar_player", target = "castbar_target", focus = "castbar_focus",
    boss = "castbar_boss", arena = "castbar_arena",
}
local function MSUF_UpdateCastbarEditInfo(unit)
    local key = CASTBAR_MOVER_KEYS[unit]
    local state = EM2.State
    if not (key and state and state.IsActive()) then return false end
    local synced = EM2.Movers.SyncKey(key)
    local hud = EM2.HUD
    if state.GetUnitKey() == key and hud and hud.RefreshControls then hud.RefreshControls() end
    return synced
end
ExportPublic("MSUF_UpdateCastbarEditInfo", MSUF_UpdateCastbarEditInfo)

local function MSUF_OpenCastbarPositionPopup(unit, parent)
    OpenMoverPopup("castbar_", EM2.CastPopup, unit, parent)
end
ExportPublic("MSUF_OpenCastbarPositionPopup", MSUF_OpenCastbarPositionPopup)

local function MSUF_OpenAuras3PositionPopup(unit, parent)
    OpenMoverPopup("aura_", EM2.AuraPopup, unit, parent)
end
ExportPublic("MSUF_OpenAuras3PositionPopup", MSUF_OpenAuras3PositionPopup)

--- --- MSUF_SyncUnitPositionPopup ---
local function MSUF_SyncUnitPositionPopup(unit)
    if EM2.UnitPopup and EM2.UnitPopup.Sync then EM2.UnitPopup.Sync() end
    RefreshUFPreview("EM2_SYNC_UNIT_POPUP", unit)
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_SyncUnitPositionPopup")
end
ExportPublic("MSUF_SyncUnitPositionPopup", MSUF_SyncUnitPositionPopup)

--- --- MSUF_SyncCastbarPositionPopup ---
local function MSUF_SyncCastbarPositionPopup(unit)
    if EM2.CastPopup and EM2.CastPopup.Sync then EM2.CastPopup.Sync() end
    RefreshUFPreview("EM2_SYNC_CASTBAR_POPUP", unit)
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_SyncCastbarPositionPopup")
end
ExportPublic("MSUF_SyncCastbarPositionPopup", MSUF_SyncCastbarPositionPopup)

--- --- MSUF_SyncAuras3PositionPopup ---
local function MSUF_SyncAuras3PositionPopup(unit)
    if EM2.AuraPopup and EM2.AuraPopup.Sync then EM2.AuraPopup.Sync() end
    local menu = MSUF and MSUF.MSUF2
    if menu and type(menu.SyncAuras3PositionSettings) == "function" then
        menu.SyncAuras3PositionSettings(unit, PublicGlobals.MSUF_EM2_ActiveAuraGroup)
    end
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_SyncAuras3PositionPopup")
end
ExportPublic("MSUF_SyncAuras3PositionPopup", MSUF_SyncAuras3PositionPopup)

--- --- MSUF_SetMSUFEditModeDirect (THE primary entry point) ---
local function MSUF_SetMSUFEditModeDirect(active, unitKey)
    if not EM2.State then return end
    if active and MSUF.Require("MSUF_BlockConfigCombatLocked", CALLER)() then return false end
    if active and IsConfigCombatLocked() then
        MSUF.Require("MSUF_ShowConfigCombatLockMessage", CALLER)()
        return false
    end
    -- The EllesmereUI bridge loads on the Mainline TOC only.
    local tryOpenExternal = active and MSUF.Optional("MSUF_TryOpenExternalEditMode")
    if tryOpenExternal and tryOpenExternal(unitKey) then
        return true
    end
    local tryCloseExternal = not active and MSUF.Optional("MSUF_TryCloseExternalEditMode")
    if tryCloseExternal and tryCloseExternal() then
        return true
    end
    if active then MSUF.EditMode.Open(unitKey)
    else MSUF.EditMode.Close("direct") end
    return true
end
ExportPublic("MSUF_SetMSUFEditModeDirect", MSUF_SetMSUFEditModeDirect)

--- --- Preview System ---
--- One global flag: MSUF_PreviewTestMode. Mirrors MSUF_BossTestMode exactly.
--- The unit-frame engine (load conditions, visibility drivers, portrait)
--- reads this flag to force-show the frames and paints their preview data.
--- Zero hooks, zero timers, zero pipeline fighting.
SetUnitPageOff()
SetAllOff()

local PREVIEW_UNITS = { "target", "focus", "focustarget", "targettarget", "pet", "pettarget" }
local CASTBAR_TEST_FUNCS = {
    "MSUF_SetPlayerCastbarTestMode",
    "MSUF_SetTargetCastbarTestMode",
    "MSUF_SetFocusCastbarTestMode",
    "MSUF_SetBossCastbarTestMode",
    "MSUF_SetArenaCastbarTestMode",
}
local SyncCastbarEditModeWithUnitEdit

local function SyncPreviewMovers()
    if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
end

--- The first request's delay stands: later requests join the pending sync.
local function SchedulePreviewMoverSync(delay)
    if not (EM2.Movers and EM2.Movers.SyncAll) or EM2.State.IsTimerPending(SyncPreviewMovers) then return end
    EM2.State.After(SyncPreviewMovers, delay or 0.08, SyncPreviewMovers)
end

local function GetPreviewFrame(unitKey)
    -- Unit Frames off this session (or turned off since): no frame shows as a preview.
    if MSUF.Lifecycle.SystemOff("unitframes") then return nil end
    local UF = MSUF and MSUF.UF
    if UF and type(UF.GetFrame) == "function" then
        local frame = UF.GetFrame(unitKey)
        if frame then return frame end
    end
    local frames = UF and UF.frames
    return (frames and frames[unitKey])
        or MSUF.Optional("MSUF_" .. unitKey)
end

local function ReforcePreviewFrame(frame, _, want)
    if frame.ForceUpdate then frame:ForceUpdate("EM2_PREVIEW") end
    -- A frame that is switched off stays hidden: its visibility driver would hide it again only up to 0.2 s later.
    local spec = frame.MSUFSpec
    if want and not (spec and spec.enabled == false) then
        frame:Show()
        if frame.SetAlpha then frame:SetAlpha(1) end
        if frame.EnableMouse then frame:EnableMouse(true) end
    end
end

local function ForPreviewFrames(fn, value)
    for _, unitKey in ipairs(PREVIEW_UNITS) do
        local frame = GetPreviewFrame(unitKey)
        if frame then fn(frame, unitKey, value) end
    end
    MSUF.PreviewAnimation.SyncEditSamples(value)
end

local function SyncMoversAfterReforce()
    if previewState.all and EM2.Movers and EM2.Movers.SyncAll then
        EM2.Movers.SyncAll()
    end
end

local function MSUF_EM2_ReforcePreviewFrames()
    if not previewState.all then return end
    if IsConfigCombatLocked() then return end
    ForPreviewFrames(ReforcePreviewFrame, true)
    if EM2.Movers and EM2.Movers.SyncAll then
        EM2.Movers.SyncAll()
        EM2.State.After(SyncMoversAfterReforce, 0, SyncMoversAfterReforce)
    end
end
ExportPublic("MSUF_EM2_ReforcePreviewFrames", MSUF_EM2_ReforcePreviewFrames)

--- A colour drag calls this per value: the pending reforce keeps its first deadline.
local function MSUF_EM2_SchedulePreviewReforce()
    if EM2.State.IsTimerPending(MSUF_EM2_ReforcePreviewFrames) then return end
    EM2.State.After(MSUF_EM2_ReforcePreviewFrames, 0.1, MSUF_EM2_ReforcePreviewFrames)
end

--- Combat lockdown stops every unit preview: the test flags go off and the
--- castbar previews hide.
local function StopPreviewTestModes()
    SetAllOff()
    SetBossOff()
    SetArenaOff()
    MSUF.Require("MSUF_HideAllCastbarPreviews", CALLER)()
end
--- Castbar previews follow the unit edit: the boss castbars in one batch,
--- then every castbar test function.
local function SyncCastbarPreviewTests()
    MSUF.Require("MSUF_BeginBossCastbarPreviewBatch", CALLER)()
    SyncCastbarEditModeWithUnitEdit()
    --- Animated castbar motion is owned by the on-demand preview animation driver.
    for _, fn in ipairs(CASTBAR_TEST_FUNCS) do
        local f = MSUF.Optional(fn)
        if type(f) == "function" then
            f(false, true)
        end
    end
    MSUF.Require("MSUF_EndBossCastbarPreviewBatch", CALLER)()
end

local function MSUF_SyncAllUnitPreviews()
    local active = previewState.unitPage == true
    local editOn = EM2.State and EM2.State.IsActive()
    local want = active and editOn

    if IsConfigCombatLocked() then
        StopPreviewTestModes()
        return
    end

    --- Set preview flag (core visibility driver reads this)
    if want then SetAllOn() else SetAllOff() end

    --- 1) Boss: existing system
    if want then SetBossOn() else SetBossOff() end
    MSUF.Require("MSUF_SyncBossUnitframePreviewWithUnitEdit", CALLER)()

    --- 1b) Arena: mirrors the boss preview system
    if want then SetArenaOn() else SetArenaOff() end
    MSUF.Require("MSUF_SyncArenaUnitframePreviewWithUnitEdit", CALLER)()

    --- 2) Non-player: refresh visibility drivers (reads MSUF_PreviewTestMode),
    --- then update each frame (the engine paints preview data for unitless frames)
    MSUF.Require("MSUF_RefreshAllUnitVisibilityDrivers", CALLER)(want)

    ForPreviewFrames(ReforcePreviewFrame, want)
    --- 3) Castbars
    SyncCastbarPreviewTests()

    --- 4) Aura refresh
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 and type(a3.RefreshEditPreview) == "function" then
        a3.RefreshEditPreview()
    elseif a3 and type(a3.RefreshAll) == "function" then
        a3.RefreshAll()
    end

    --- 5) Sync movers
    SchedulePreviewMoverSync(0.08)
    if want then
        MSUF_EM2_SchedulePreviewReforce()
    end
end

ExportPublic("MSUF_SyncAllUnitPreviews", MSUF_SyncAllUnitPreviews)

--- --- Auto-reforce wrappers ---
--- Visual update functions can overwrite preview text/bars/colors while Edit
--- Mode preview is active. Wrap MSUF-owned entry points only for the active
--- preview window, then restore originals when preview mode stops.
do
    local PIPELINE_REFORCE_NAMES = {
        "MSUF_UpdateAllFonts",
        "MSUF_UpdateAllFonts_Immediate",
        "MSUF_RefreshAllIdentityColors",
        "MSUF_RefreshAllPowerTextColors",
        "MSUF_UpdateAllBarTextures",
        "MSUF_UpdateAllBarTextures_Immediate",
        "MSUF_ApplyBarOutlineThickness_All",
        "MSUF_ApplyPowerBarBorder_All",
        "MSUF_ApplyReverseFillBars",
        "MSUF_UpdateCastbarVisuals",
        "MSUF_UpdateCastbarVisuals_Immediate",
        "MSUF_UpdateCastbarTextures",
        "MSUF_UpdateCastbarTextures_Immediate",
        "MSUF_RefreshUnitDispelOverlays",
        "MSUF_ApplyAllAlpha",
    }
    local wrapped = {}
    local wrappers = {}
    local unpackResults = table.unpack or unpack

    -- One key per settle delay, so a newer sync moves both passes instead of stacking them.
    local function ScheduleReforce(delay)
        if not previewState.all then return end
        if IsConfigCombatLocked() then return end
        EM2.State.After("EditMode.Reforce" .. delay, delay, MSUF_EM2_ReforcePreviewFrames)
    end

    --- Wrappers go in and out through ExportPublic, so MSUF.Public,
    --- MSUF.PublicGlobals and the published global all see the same function.
    --- A re-export since install keeps its newer value, and a published global
    --- hooked since install keeps its hook.
    local function UninstallPipelineWrappers()
        for name, original in pairs(wrapped) do
            local wrapper = wrappers[name]
            if PublicGlobals[name] == wrapper then
                ExportPublic(name, original, _G[name] == wrapper)
            end
            wrapped[name] = nil
            wrappers[name] = nil
        end
    end
    -- Edit Mode exit puts the originals back at once instead of on their next call.
    MSUF.Require("MSUF_RegisterAnyEditModeListener", CALLER)(function(previewActive)
        if not previewActive then UninstallPipelineWrappers() end
    end)

    local function InstallPipelineWrappers()
        if not previewState.all then return end
        for _, name in ipairs(PIPELINE_REFORCE_NAMES) do
            local original = not wrapped[name] and MSUF.Optional(name)
            if type(original) == "function" then
                local function wrapper(...)
                    if not PublicGlobals.MSUF_PreviewTestMode then
                        UninstallPipelineWrappers()
                        return original(...)
                    end
                    --- A colour wheel or slider drag calls this per value
                    --- change: queue one coalesced reforce (it runs on a
                    --- timer, so before the call is fine) and tail-call.
                    if not IsConfigCombatLocked() then MSUF_EM2_SchedulePreviewReforce() end
                    return original(...)
                end
                wrapped[name] = original
                wrappers[name] = wrapper
                ExportPublic(name, wrapper)
            end
        end
    end

    local originalSyncAllUnitPreviews = MSUF_SyncAllUnitPreviews
    local function SyncAllUnitPreviewsWithPipelineWrappers(...)
        if previewState.all then
            InstallPipelineWrappers()
        else
            UninstallPipelineWrappers()
        end

        local results = { originalSyncAllUnitPreviews(...) }

        if previewState.all then
            InstallPipelineWrappers()
            ScheduleReforce(0.05)
            ScheduleReforce(0.20)
        else
            UninstallPipelineWrappers()
        end

        return unpackResults(results)
    end

    MSUF_SyncAllUnitPreviews = SyncAllUnitPreviewsWithPipelineWrappers
    ExportPublic("MSUF_SyncAllUnitPreviews", SyncAllUnitPreviewsWithPipelineWrappers)

    local asyncPreviewSerial = 0
    local function SyncAllUnitPreviewsAsync(opts)
        asyncPreviewSerial = asyncPreviewSerial + 1
        local serial = asyncPreviewSerial
        local active = previewState.unitPage == true
        local editOn = EM2.State and EM2.State.IsActive()
        local want = active and editOn
        local skipVisibility = type(opts) == "table" and opts.skipVisibility == true and want
        local fromEnter = type(opts) == "table" and opts.fromEnter == true and want

        if IsConfigCombatLocked() then
            StopPreviewTestModes()
            UninstallPipelineWrappers()
            return
        end

        if want then SetAllOn() else SetAllOff() end
        if want then SetBossOn() else SetBossOff() end
        if want then SetArenaOn() else SetArenaOff() end
        if want then
            InstallPipelineWrappers()
        else
            UninstallPipelineWrappers()
        end

        local timer = C_Timer
        if not (timer and type(timer.After) == "function") then
            return SyncAllUnitPreviewsWithPipelineWrappers()
        end

        local function Alive()
            if serial ~= asyncPreviewSerial then return false end
            if IsConfigCombatLocked() then return false end
            if want and not (PublicGlobals.MSUF_UnitPreviewActive and EM2.State and EM2.State.IsActive()) then return false end
            return true
        end

        -- Advancing from the scheduler's snapshot admits one phase per frame,
        -- even after a hitch has made all the former timer deadlines overdue.
        local deferFamilyAuras = want and { deferAuras = true } or nil
        local phases = {
            function() MSUF.Require("MSUF_SyncBossUnitframePreviewWithUnitEdit", CALLER)(deferFamilyAuras) end,
            function() MSUF.Require("MSUF_SyncArenaUnitframePreviewWithUnitEdit", CALLER)(deferFamilyAuras) end,
        }
        if not skipVisibility then
            phases[#phases + 1] = function() MSUF.Require("MSUF_RefreshAllUnitVisibilityDrivers", CALLER)(want) end
        end
        phases[#phases + 1] = function() ForPreviewFrames(ReforcePreviewFrame, want) end
        phases[#phases + 1] = SyncCastbarPreviewTests
        phases[#phases + 1] = function()
            local a3 = MSUF and MSUF.MSUF_Auras3
            if a3 and type(a3.RefreshEditPreview) == "function" then
                a3.RefreshEditPreview()
            elseif a3 and type(a3.RefreshAll) == "function" then
                a3.RefreshAll()
            end
        end
        phases[#phases + 1] = function()
            SchedulePreviewMoverSync(0.02)
            if want then
                if not fromEnter then
                    MSUF_EM2_SchedulePreviewReforce()
                    ScheduleReforce(0.05)
                    ScheduleReforce(0.20)
                end
                InstallPipelineWrappers()
            else
                UninstallPipelineWrappers()
            end
        end
        local phase = 0
        local function Step()
            if not Alive() then return end
            phase = phase + 1
            phases[phase]()
            if phase < #phases and Alive() then RunNextFrame(Step, SyncAllUnitPreviewsAsync) end
        end
        RunNextFrame(Step, SyncAllUnitPreviewsAsync)
    end
    ExportPublic("MSUF_SyncAllUnitPreviewsAsync", SyncAllUnitPreviewsAsync)
end

--- --- Castbar preview sync ---
function SyncCastbarEditModeWithUnitEdit()
    local db = MSUF_DB
    if not db then return end
    db.general = db.general or {}
    local g = db.general
    local active = EM2.State and EM2.State.IsActive()
    g.castbarPlayerPreviewEnabled = active and true or false
    MSUF.Castbars.Config.Invalidate()
    if not active then MSUF.Require("MSUF_HideAllCastbarPreviews", CALLER)() end

    MSUF.Require("MSUF_UpdatePlayerCastbarPreview", CALLER)()
end

--- --- Castbar anchor toggle (detach/attach to unitframe) ---
local function CastbarToggleFrameCenter(unit)
    local preview, runtime
    if unit == "player" then
        preview = MSUF.Castbars.Frames.Get("playerPreview")
        runtime = MSUF.Castbars.Frames.Get("player")
    elseif unit == "target" then
        preview = MSUF.Castbars.Frames.Get("targetPreview")
        runtime = MSUF.Castbars.Frames.Get("target")
    elseif unit == "focus" then
        preview = MSUF.Castbars.Frames.Get("focusPreview")
        runtime = MSUF.Castbars.Frames.Get("focus")
    elseif unit == "boss" then
        preview = MSUF.Castbars.Frames.Get("bossPreview")
        local bossCastbars = MSUF.Optional("MSUF_BossCastbars")
        runtime = (bossCastbars and bossCastbars[1])
            or MSUF.Optional("MSUF_BossCastbar1")
    elseif unit == "arena" then
        preview = MSUF.Castbars.Frames.Get("arenaPreview") or MSUF.Optional("MSUF_ArenaCastbarPreview1")
        local arenaCastbars = MSUF.Optional("MSUF_ArenaCastbars")
        runtime = (arenaCastbars and arenaCastbars[1])
            or MSUF.Optional("MSUF_ArenaCastbar1")
    end

    local function Center(frame, left, right, top, bottom)
        if left then return frame, (left + right) * 0.5, (top + bottom) * 0.5 end
    end

    local frame, x, y = Center(preview, FrameRectToUI(preview))
    if frame then return frame, x, y end
    -- Outside Edit Mode the live castbar is hidden while nothing is cast. It still stands on its place.
    return Center(runtime, MSUF.Geometry.ExternalRect(runtime))
end

local function ApplyCastbarAnchorState(unit)
    MSUF.Require("MSUF_ApplyCastbarUnitAndSync", CALLER)(unit)
    MSUF.Require("MSUF_PositionCastbarPreviewUnit", CALLER)(unit)
end

local RoundCastbarOffset = MSUF.Require("MSUF_RoundOffset", CALLER)

local MSUF_EM_SetCastbarAnchoredToUnit = function(unit, anchored)
    if not unit then return end
    local db = MSUF_DB
    if not db then
        return
    end
    db.general = db.general or {}
    local g = db.general

    local fields = MSUF.Castbars.UNIT_CASTBAR[unit]
    if not fields then return end
    local detachedKey, oxKey, oyKey = fields.detached, fields.x, fields.y

    local wantDetached = (anchored == false)
    local utility = unit == "player" and g.castbarPlayerAnchorToUtility == true
    if not utility and (g[detachedKey] == true) == wantDetached then return end

    local castbar, beforeX, beforeY = CastbarToggleFrameCenter(unit)
    -- The old offsets can put the bar off screen against the new anchor; the clamp would skew the measured move.
    local clamped = castbar and castbar.IsClampedToScreen and castbar:IsClampedToScreen()
    if clamped then castbar:SetClampedToScreen(false) end
    if utility then g.castbarPlayerAnchorToUtility = nil end
    g[detachedKey] = wantDetached or nil
    -- From here on the offset is read against the current anchor; the one-time conversion of old ones must not move it.
    if unit == "boss" then g._msufBossCastbarPhysicalEdgeAnchor_v1 = true end
    ApplyCastbarAnchorState(unit)

    if castbar and beforeX and beforeY then
        local left, right, top, bottom = MSUF.Geometry.ExternalRect(castbar)
        if left then
            local afterX = (left + right) * 0.5
            local afterY = (top + bottom) * 0.5
            local frameScale = castbar.GetEffectiveScale and tonumber(castbar:GetEffectiveScale()) or 1
            local uiScale = UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale()) or 1
            if not frameScale or frameScale <= 0 then frameScale = 1 end
            if not uiScale or uiScale <= 0 then uiScale = 1 end

            local defaultX, defaultY = MSUF.Require("MSUF_GetCastbarDefaultOffsets", CALLER)(unit)
            local currentX = tonumber(g[oxKey]) or tonumber(defaultX) or 0
            local currentY = tonumber(g[oyKey]) or tonumber(defaultY) or 0
            local localPerUI = uiScale / frameScale
            local nextX = RoundCastbarOffset(currentX + (beforeX - afterX) * localPerUI)
            local nextY = RoundCastbarOffset(currentY + (beforeY - afterY) * localPerUI)
            if nextX ~= currentX or nextY ~= currentY then
                g[oxKey], g[oyKey] = nextX, nextY
                ApplyCastbarAnchorState(unit)
            end
        end
    end
    if clamped then castbar:SetClampedToScreen(true) end

    RefreshUFPreview("EM2_CASTBAR_ANCHOR_TOGGLE", unit)
end
ExportPublic("MSUF_EM_SetCastbarAnchoredToUnit", MSUF_EM_SetCastbarAnchoredToUnit)
