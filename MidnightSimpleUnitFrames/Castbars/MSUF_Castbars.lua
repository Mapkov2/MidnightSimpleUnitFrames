-- Player frame/backend setup, shared castbar manager and timer text updates.

local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_Castbars.lua").Castbars
local Bridge = Castbars.Bridge
local Config = Castbars.Config
local Core = Castbars.Core
local Empower = Castbars.Empower
local Engine = Castbars.Engine
local Frames = Castbars.Frames
local GCD = Castbars.GCD
local Manager = Castbars.Manager
local Player = Castbars.Player
local PublicAPI = Castbars.PublicAPI
local Runtime = Castbars.Runtime
local Style = Castbars.Style
local Utils = Castbars.Utils
local Publish = PublicAPI.Publish

-- File-level aliases for the manager tick/update paths. The Kernel Util and
-- Colors helpers load before every castbar file and resolve once here; the
-- guarded call sites keep their plain fallbacks.
local type = type
local tonumber = tonumber
local tostring = tostring
local next = next
local math_floor = math.floor
local math_abs = math.abs
-- UnitCastingInfo and UnitChannelInfo return timestamps on the GetTime clock.
local Now = GetTime
local C_Timer = C_Timer
local GetCVar = GetCVar
local UnitExists = UnitExists
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitHasVehicleUI = UnitHasVehicleUI
local UnitChannelInfo = UnitChannelInfo

local FILE = "Castbars/MSUF_Castbars.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local SetTextIfChanged = MSUF.Require("MSUF_SetTextIfChanged", FILE)
local SetCastTimeTextShared = MSUF.Require("MSUF_SetCastTimeText", FILE)
local CASTBAR_REMAINING_TIME_LIMIT = MSUF.MSUF_Util.CastbarRemainingTimeLimit
local CASTBAR_LONG_REMAINING_TEXT = MSUF.MSUF_Util.CastbarLongRemainingText
local SetRoundLayoutToNearestPixel = MSUF.Require("MSUF_SetRoundLayoutToNearestPixel", FILE)
local GetCastbarBackgroundColor = MSUF.Require("MSUF_GetCastbarBackgroundColor", FILE)
local PlayerCastbarCast = Player.PlayerCastbar_Cast
local PlayerCastbarOnEvent = Player.PlayerCastbar_OnEvent
local UpdateLatencyZone = Player.PlayerCastbar_UpdateLatencyZone
local LayoutEmpowerTicks = Empower.LayoutEmpowerTicks
local BlinkEmpowerTick = Empower.BlinkEmpowerTick
local IsEmpowerStageBlinkEnabled = Empower.IsEmpowerStageBlinkEnabled

local PLAYER_EMPOWER_EVENTS = {
    "UNIT_SPELLCAST_EMPOWER_START",
    "UNIT_SPELLCAST_EMPOWER_STOP",
    "UNIT_SPELLCAST_EMPOWER_UPDATE",
}

local PLAYER_CAST_EVENTS = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_INTERRUPTIBLE",
    "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED",
}

-- Hard-stop grace for a channel whose end produced no stop event (seconds).
local HARD_STOP_CHANNEL_THRESHOLD = 0.45      -- base grace before the silent end counts as finished
local HARD_STOP_CHANNEL_QUEUE_PAD = 0.10      -- SpellQueueWindow CVar plus this pad, when larger than the base
local HARD_STOP_CHANNEL_THRESHOLD_MAX = 0.80  -- ceiling for the queue-derived grace

local RegisterCastbar
local UnregisterCastbar
local UpdateCastbarFrame

local function AfterZero(callback)
    if C_Timer and C_Timer.After then C_Timer.After(0, callback) end
end

local EnsureGeneralDB = Utils.EnsureCastbarGeneralDB

local issecretvalue = issecretvalue

-- MSUF_CastbarUtils.lua loads first and owns the shared scalar unwrapper. The
-- former inline copy here only differed when a ToPlain or MSUF_ToPlainNumber
-- global existed; neither is defined by the addon or the client, so the two
-- were equivalent in practice.
local ToPlainNumber = Utils.Castbar_PlainNumber

local function SetText(fontString, text)
    if not fontString then return end
    SetTextIfChanged(fontString, text or "")
end

local function SyncTimeTextFollower(frame)
    local follower = frame and frame._msufTimeTextFollower
    local source = frame and frame.timeText
    if not (follower and source and source.GetText and follower.SetText) then return end
    local text = source:GetText()
    if issecretvalue(text) == true then
        follower:SetText(text)
    else
        follower:SetText(text or "")
    end
end

Manager.Castbar_SyncTimeTextFollower = SyncTimeTextFollower

local function SetCastTimeText(frame, remaining, total)
    SetCastTimeTextShared(frame, remaining, total)
    if frame and frame._msufTimeTextFollower then SyncTimeTextFollower(frame) end
end

local function SetCastTimeTextIfChanged(frame, remaining, total)
    if not (frame and frame.timeText) then return end

    local craft = frame._msufActiveCraft
    if craft then
        -- Use the existing Lua text cadence on clients without native text.
        -- Do not inflate the actual cast's fill or completion countdown.
        local estimate = remaining + craft.extra
        local decimal = math_floor(estimate * 10)
        if decimal ~= frame._msufLastTimeDecimal or frame._msufLastTimeFormat ~= "CRAFT" then
            frame._msufLastTimeDecimal, frame._msufLastTimeFormat = decimal, "CRAFT"
            frame.timeText._msufLastText = nil
            frame.timeText:SetFormattedText("~%.1f", estimate)
        end
        return
    end
    local remainingDecimal = math_floor((remaining or 0) * 10)
    local totalDecimal = total and math_floor((total or 0) * 10) or -1
    local format = frame._msufCastTimeFormat or "CURRENT"
    if remainingDecimal >= CASTBAR_REMAINING_TIME_LIMIT * 10 and remaining > CASTBAR_REMAINING_TIME_LIMIT
        and (format == "CURRENT" or (format == "CURRENT_MAX" or format == "MAX_CURRENT")
            and (not total or total <= 0 or total > CASTBAR_REMAINING_TIME_LIMIT))
    then
        -- All capped values share one cache key. The exact cutoff still needs its own paint.
        remainingDecimal = CASTBAR_LONG_REMAINING_TEXT
    end
    if remainingDecimal == frame._msufLastTimeDecimal
        and totalDecimal == frame._msufLastTimeTotalDecimal
        and format == frame._msufLastTimeFormat
    then
        return
    end

    frame._msufLastTimeDecimal = remainingDecimal
    frame._msufLastTimeTotalDecimal = totalDecimal
    frame._msufLastTimeFormat = format
    if remainingDecimal == CASTBAR_LONG_REMAINING_TEXT and format == "CURRENT" then
        SetTextIfChanged(frame.timeText, CASTBAR_LONG_REMAINING_TEXT)
        if frame._msufTimeTextFollower then SyncTimeTextFollower(frame) end
    else
        SetCastTimeText(frame, remaining, total)
    end
end

local function SetPlayerCastbarEventsRegistered(frame, enabled)
    if not frame then return end
    Player.SyncSentEvent(frame, enabled)
    Player.SyncSuccessEvent(frame, enabled)

    if enabled then
        if frame._msufPlayerEventsRegistered then return end
        for index = 1, #PLAYER_EMPOWER_EVENTS do
            frame:RegisterUnitEvent(PLAYER_EMPOWER_EVENTS[index], "player")
        end
        for index = 1, #PLAYER_CAST_EVENTS do
            frame:RegisterUnitEvent(PLAYER_CAST_EVENTS[index], "player", "vehicle")
        end
        frame:RegisterEvent("PLAYER_ENTERING_WORLD")
        frame:RegisterEvent("QUEST_ACCEPTED")
        frame:RegisterEvent("QUEST_REMOVED")
        frame:SetScript("OnEvent", PlayerCastbarOnEvent)
        frame._msufPlayerEventsRegistered = true
        return
    end

    if not frame._msufPlayerEventsRegistered then return end
    for index = 1, #PLAYER_EMPOWER_EVENTS do
        frame:UnregisterEvent(PLAYER_EMPOWER_EVENTS[index])
    end
    for index = 1, #PLAYER_CAST_EVENTS do
        frame:UnregisterEvent(PLAYER_CAST_EVENTS[index])
    end
    frame:UnregisterEvent("PLAYER_ENTERING_WORLD")
    frame:UnregisterEvent("QUEST_ACCEPTED")
    frame:UnregisterEvent("QUEST_REMOVED")
    frame:SetScript("OnEvent", nil)
    frame._msufPlayerEventsRegistered = nil
end

local function InitializeExistingPlayerCast()
    local playerFrame = Frames.player
    if not (playerFrame and playerFrame._msufPlayerEventsRegistered and PlayerCastbarCast) then return end

    local buildState = Engine.BuildCastState
    local state = type(buildState) == "function" and buildState("player") or nil
    local active = state and state.active == true
    if not active
        and type(UnitHasVehicleUI) == "function"
        and UnitHasVehicleUI("player")
        and type(UnitExists) == "function"
        and UnitExists("vehicle")
    then
        state = type(buildState) == "function" and buildState("vehicle") or nil
        active = state and state.active == true
    end

    if active then PlayerCastbarCast(playerFrame) end
end

local function BuildPlayerCastbarElements(frame)
    -- Native pixel rounding for the castbar rect (12.1.5). Root only: the
    -- rounded-corner art below deliberately runs with pixel snapping off.
    SetRoundLayoutToNearestPixel(frame, true)
    frame:SetClampedToScreen(true)
    frame.unit = "player"
    frame:SetSize(200, 18)

    local background = PixelLayoutRegion(frame:CreateTexture(nil, "BACKGROUND"))
    background:SetAllPoints(frame)
    background:SetColorTexture(0, 0, 0, 0)
    frame.background = background

    local icon = PixelLayoutRegion(frame:CreateTexture(nil, "OVERLAY", nil, 7))
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", frame, "LEFT", 0, 0)
    frame.icon = icon

    local statusBar = PixelLayoutRegion(CreateFrame("StatusBar", nil, frame))
    SetRoundLayoutToNearestPixel(statusBar, true)
    statusBar:SetPoint("LEFT", icon, "RIGHT", 0, 0)
    statusBar:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
    statusBar:SetPoint("TOP", frame, "TOP", 0, 0)
    statusBar:SetPoint("BOTTOM", frame, "BOTTOM", 0, 0)

    local barTexture = "Interface\\TargetingFrame\\UI-StatusBar"
    if type(Core.GetCastbarTexture) == "function" then
        barTexture = Core.GetCastbarTexture() or barTexture
    end
    statusBar:SetStatusBarTexture(barTexture)
    statusBar:GetStatusBarTexture():SetHorizTile(false)
    frame.statusBar = statusBar

    local backgroundBar = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    backgroundBar:SetPoint("TOPLEFT", statusBar, "TOPLEFT", 0, 0)
    backgroundBar:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)

    local backgroundTexture = barTexture
    if type(Core.GetCastbarBackgroundTexture) == "function" then
        local texture = Core.GetCastbarBackgroundTexture()
        if texture and texture ~= "" then backgroundTexture = texture end
    end
    backgroundBar:SetTexture(backgroundTexture)

    backgroundBar:SetVertexColor(GetCastbarBackgroundColor())
    frame.backgroundBar = backgroundBar

    local fontPath, fontSize, fontFlags = GameFontHighlight:GetFont()
    local castText = PixelLayoutRegion(statusBar:CreateFontString(nil, "OVERLAY"))
    castText:SetFont(fontPath, fontSize, fontFlags)
    castText:SetPoint("LEFT", statusBar, "LEFT", 2, 0)
    frame.castText = castText

    local general = EnsureGeneralDB()
    local timeOffsetX = general.castbarPlayerTimeOffsetX or -2
    local timeOffsetY = general.castbarPlayerTimeOffsetY or 0

    local timeText = PixelLayoutRegion(statusBar:CreateFontString(nil, "OVERLAY"))
    timeText:SetFont(fontPath, fontSize, fontFlags)
    timeText:SetPoint("RIGHT", statusBar, "RIGHT", timeOffsetX, timeOffsetY)
    timeText:SetJustifyH("RIGHT")
    timeText:SetText("")
    frame.timeText = timeText
    frame.castTargetText = PixelLayoutRegion(statusBar:CreateFontString(nil, "OVERLAY"))
    frame.CastTargetNameText = frame.castTargetText
    frame.castTargetText:SetFont(fontPath, 10, fontFlags)
    frame.castTargetText:SetText("")
    frame.castTargetText:Hide()

    local latencyBar = PixelLayoutRegion(statusBar:CreateTexture(nil, "OVERLAY"))
    latencyBar:SetColorTexture(1, 0, 0, 0.25)
    latencyBar:SetPoint("TOPRIGHT", statusBar, "TOPRIGHT", 0, 0)
    latencyBar:SetPoint("BOTTOMRIGHT", statusBar, "BOTTOMRIGHT", 0, 0)
    latencyBar:SetWidth(0)
    latencyBar:Hide()
    frame.latencyBar = latencyBar

    if not frame.MSUF_latencyHooked and frame.HookScript then
        frame:HookScript("OnSizeChanged", function(changedFrame)
            if changedFrame
                and changedFrame.latencyBar
                and changedFrame.MSUF_latencyLastDurSec
                and changedFrame.MSUF_latencyLastDurSec > 0
            then
                UpdateLatencyZone(
                    changedFrame,
                    changedFrame.MSUF_latencyLastIsChanneled,
                    changedFrame.MSUF_latencyLastDurSec
                )
            end
        end)
        frame.MSUF_latencyHooked = true
    end

    if Style.ApplyCastbarOutline then Style.ApplyCastbarOutline(frame, true) end

    frame.empowerStageTicks = frame.empowerStageTicks or {}
    for index = 1, 4 do
        local tick = frame.empowerStageTicks[index]
        if not tick then
            tick = PixelLayoutRegion(statusBar:CreateTexture(nil, "OVERLAY"))
            tick:SetColorTexture(1, 1, 1, 0.8)
            frame.empowerStageTicks[index] = tick
        end
        tick:SetSize(3, 18)
        tick:Hide()
    end

end
Frames.BuildPlayerCastbarElements = BuildPlayerCastbarElements

local function CreatePlayerCastbarFrame()
    local frame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_PlayerCastBar", UIParent))
    BuildPlayerCastbarElements(frame)
    SetPlayerCastbarEventsRegistered(frame, Bridge.IsCastbarEnabledForUnit("player"))
    local runtime = Castbars.Runtime
    if runtime and runtime.PrewarmNativeTimeText then
        runtime:PrewarmNativeTimeText(frame)
    end
    frame:Hide()
    return frame
end

local function InitSafePlayerCastbar()
    if not Frames.player then
        Frames.Register("player", nil, CreatePlayerCastbarFrame())
    end
    AfterZero(InitializeExistingPlayerCast)
end

Manager.InitSafePlayerCastbar = InitSafePlayerCastbar

local function PlayerCastbarApplyBackendState()
    local enabled = true
    local isCastbarEnabled = Bridge.IsCastbarEnabledForUnit
    if type(isCastbarEnabled) == "function" then
        enabled = isCastbarEnabled("player") == true
    end

    -- Coldpath apply pass: re-sync the GCD bar's event registration so profile
    -- switches enable/disable it without a reload.
    if type(GCD.GCDBar_SyncRegistration) == "function" then
        GCD.GCDBar_SyncRegistration()
    end

    if enabled then
        InitSafePlayerCastbar()
        if Frames.player then
            SetPlayerCastbarEventsRegistered(Frames.player, true)
        end
        return Frames.player
    end

    if Frames.player then
        SetPlayerCastbarEventsRegistered(Frames.player, false)
        Player.PlayerCastbar_Disable(Frames.player)
    end
    return nil
end

Manager.PlayerCastbar_ApplyBackendState = PlayerCastbarApplyBackendState

Config.styleRevision = Config.styleRevision or 1
local castbarStyleRev = Config.styleRevision

Config.timeRevision = Config.timeRevision or 1
local castTimeRev = Config.timeRevision or 1

local applyGlowFade = Utils.ApplyCastbarGlowFade
local resetGlowFade = Utils.ResetCastbarGlowFade
local refreshStyleCache = Core.RefreshCastbarStyleCache
local castbarRuntime = Castbars.Runtime
local updateCastbarFrameRef

AfterZero(function()
    applyGlowFade = Utils.ApplyCastbarGlowFade or applyGlowFade
    resetGlowFade = Utils.ResetCastbarGlowFade or resetGlowFade
    refreshStyleCache = Core.RefreshCastbarStyleCache or refreshStyleCache
    castbarRuntime = Castbars.Runtime or castbarRuntime
    updateCastbarFrameRef = Manager.UpdateCastbarFrame
end)

local function BumpCastbarStyleRev()
    Config.Advance("style")
    castbarStyleRev = Config.styleRevision
end

Manager.BumpCastbarStyleRev = BumpCastbarStyleRev

local function BumpCastTimeRev()
    Config.Advance("time")
    castTimeRev = Config.timeRevision
    local runtime = castbarRuntime or Castbars.Runtime
    if runtime and runtime.RefreshActiveWork then runtime:RefreshActiveWork() end
end

Manager.BumpCastTimeRev = BumpCastTimeRev

--- The enabled flag and the time format are compiled once per revision by
--- Runtime:RefreshWorkConfig (Castbars/MSUF_CastbarRuntime.lua loads first).
local function IsCastTimeEnabled(frame, force)
    if not (frame and frame.unit) then return true end

    local revision = Config.revision
    if force or frame._msufCastTimeRev ~= revision or frame._msufCastTimeEnabled == nil then
        local runtime = castbarRuntime or Castbars.Runtime
        runtime:RefreshWorkConfig(frame, true)
        frame._msufCastTimeRev = revision
    end

    return frame._msufCastTimeEnabled ~= false
end

Manager.IsCastTimeEnabled = function(frame)
    return IsCastTimeEnabled(frame, false)
end

local oldManager = Manager.CastbarManager
if oldManager then
    if oldManager.SetScript then
        oldManager:SetScript("OnUpdate", nil)
    end
    if oldManager.Hide then oldManager:Hide() end
    if oldManager.active and wipe then wipe(oldManager.active) end
end

local CastbarManager = CreateFrame("Frame")
CastbarManager.active = {}
CastbarManager.low = {}
CastbarManager.high = {}
CastbarManager.failsafe = {}
CastbarManager:Hide()
Manager.CastbarManager = CastbarManager

local activeCount = 0
local highFrequencyCount = 0
local failsafeOnlyCount = 0
local lowFrequencyInterval = 0.10
local failsafeInterval = 0.25
local managerTime = 0
-- Frame clock shared by the high bucket, its Lua fills and the low pass when due.
local managerFrameNow = 0
local lowFrequencyTicker
local lowFrequencyLastTime
local failsafeTicker
local managerDriverMode = "IDLE"
local WORK_UNIT_FAILSAFE = castbarRuntime and castbarRuntime.WorkMask
    and castbarRuntime.WorkMask.UNIT_FAILSAFE or 32

-- Resolve optional APIs once. With no signal, leave the cast running.
local CastUnitExists = type(UnitExists) == "function" and UnitExists
local CastUnitDead = type(UnitIsDeadOrGhost) == "function" and UnitIsDeadOrGhost

local function StopCastbarIfUnitMissing(frame, now)
    -- An explicit time comes only from the bucket after its deadline check.
    if not now then
        if frame.unit == "player" or frame.interrupted then return false end
        now = Now()
        local nextCheck = frame._msufUnitExistNext
        if nextCheck and now < nextCheck then return false end
    end
    frame._msufUnitExistNext = now + failsafeInterval

    local unit = frame.unit
    if not unit or unit == "" then return end
    if (not CastUnitExists or CastUnitExists(unit)) and (not CastUnitDead or not CastUnitDead(unit)) then return end

    -- Boss and arena bars (and their previews) stop through the pool module.
    local pools = (frame._msufIsBossCastbar or frame._msufIsArenaCastbar) and MSUF.Castbars and MSUF.Castbars.Pools
    if pools then
        pools.Stop(frame)
    else
        -- Castbars/MSUF_CastbarRuntime.lua loads before this file in every TOC.
        Runtime.CB_ResetStateOnStop(frame, "STOPPED")
    end
    return true
end

local function UpdateFastTextFrame(frame, elapsed)
    local remaining = frame._msufRemaining
    if not remaining then return end

    remaining = remaining - elapsed
    if remaining <= 0.001 then
        frame._msufRemaining = remaining < 0 and 0 or remaining
        -- This countdown is a local estimate. A channel ends by its stop event
        -- or by the duration and hard-stop checks of the heavy path, which
        -- also reseeds the countdown from the duration object.
        if frame.MSUF_isChanneled then
            frame._msufRemaining = nil
            return false
        end
        if frame.SetSucceeded then frame:SetSucceeded() else Runtime.CB_ResetStateOnStop(frame, "STOPPED") end
        return true
    end

    frame._msufRemaining = remaining
    local decimal = math_floor(remaining * 10)
    local format = frame._msufCastTimeFormat or "CURRENT"
    if format == "CURRENT" and remaining <= CASTBAR_REMAINING_TIME_LIMIT and not frame._msufActiveCraft then
        if decimal ~= frame._msufLastTimeDecimal then
            frame._msufLastTimeDecimal = decimal
            frame._msufLastTimeTotalDecimal = -1
            frame._msufLastTimeFormat = format
            frame.timeText._msufLastText = nil
            frame.timeText:SetFormattedText("%.1f", remaining)
            if frame._msufTimeTextFollower then SyncTimeTextFollower(frame) end
        end
    else
        SetCastTimeTextIfChanged(frame, remaining, frame._msufPlainTotal)
    end

    if frame.MSUF_isChanneled and remaining < 1.0 then
        local heavyIn = frame._msufHeavyIn or 0
        heavyIn = heavyIn - elapsed
        if heavyIn <= 0 then
            heavyIn = frame._msufTickInterval or 0.10
            local updater = updateCastbarFrameRef or Manager.UpdateCastbarFrame
            if updater then updater(frame, elapsed, nil, managerTime) end
        end
        frame._msufHeavyIn = heavyIn
    elseif frame._msufCastbarGlowTick and applyGlowFade then
        local total = frame._msufPlainTotal
        if total and total > 0 then
            local glowIn = frame._msufGlowIn or 0
            glowIn = glowIn - elapsed
            if glowIn <= 0 then
                frame._msufGlowIn = 0.04
                applyGlowFade(frame, remaining, total)
            else
                frame._msufGlowIn = glowIn
            end
        end
    end

    return true
end

local function UpdateHeavyFrame(frame, elapsed)
    -- Plain end-time casts without a native timer fill every rendered frame
    -- (one subtraction, at most one SetValue), as Blizzard's Classic castbar
    -- does. Text, glow and hard stops keep the heavy cadence below. The flag
    -- is only set for high-bucket frames, so managerFrameNow is this frame's.
    local frameNow
    if frame._msufLuaFill then
        frameNow = managerFrameNow
        local endTime, total = frame._msufPlainEndTime, frame._msufPlainTotal
        if endTime and total and total > 0 then
            local remaining = endTime - frameNow
            if remaining < 0 then
                remaining = 0
            elseif remaining > total then
                remaining = total
            end
            local value = frame._msufCountsDown and remaining or (total - remaining)
            if value ~= frame._msufLuaFillValue then
                frame._msufLuaFillValue = value
                frame.statusBar:SetValue(value)
            end
        end
    end

    local heavyIn = frame._msufHeavyIn or 0
    heavyIn = heavyIn - elapsed
    if heavyIn <= 0 then
        heavyIn = frame._msufTickInterval or 0.10
        local updater = updateCastbarFrameRef or Manager.UpdateCastbarFrame
        if updater then updater(frame, elapsed, frameNow, managerTime) end
    end
    frame._msufHeavyIn = heavyIn
end

local function UpdateManagedFrame(frame, elapsed)
    local stopped = StopCastbarIfUnitMissing(frame)
    if not stopped and (not frame._msufFastText or not UpdateFastTextFrame(frame, elapsed)) then
        UpdateHeavyFrame(frame, elapsed)
    end
end

local function UpdateBucket(bucket, elapsed, now)
    local frame = next(bucket)
    if not frame then return end
    repeat
        local nextFrame = next(bucket, frame)
        -- Keep the recurring ticker path inlined; UpdateManagedFrame exists for
        -- the O(1) registration refresh and must not add another Lua call to
        -- every active castbar tick. Reuse the current timestamp for each due unit.
        local checkAt = frame.unit ~= "player" and not frame.interrupted and (now or Now())
        local due = frame._msufUnitExistNext
        if (not checkAt or (due and checkAt < due) or not StopCastbarIfUnitMissing(frame, checkAt))
            and (not frame._msufFastText or not UpdateFastTextFrame(frame, elapsed)) then
            UpdateHeavyFrame(frame, elapsed)
        end
        frame = nextFrame
    until not frame
end

local function UpdateFailsafeBucket()
    local bucket = CastbarManager.failsafe
    local frame = next(bucket)
    while frame do
        local nextFrame = next(bucket, frame)
        StopCastbarIfUnitMissing(frame)
        frame = nextFrame
    end
end

local RefreshManagerOnUpdate

local function StopLowFrequencyTicker()
    if lowFrequencyTicker then
        lowFrequencyTicker:Cancel()
        lowFrequencyTicker = nil
    end
    lowFrequencyLastTime = nil
end

local function StopFailsafeTicker()
    if failsafeTicker then
        failsafeTicker:Cancel()
        failsafeTicker = nil
    end
end

local function FailsafeTicker()
    if failsafeOnlyCount <= 0 then
        StopFailsafeTicker()
        return
    end
    UpdateFailsafeBucket()
end

local function RefreshFailsafeTicker()
    if failsafeOnlyCount <= 0 then
        StopFailsafeTicker()
        return
    end
    if not failsafeTicker and C_Timer and C_Timer.NewTicker then
        UpdateFailsafeBucket()
        if failsafeOnlyCount > 0 then
            failsafeTicker = C_Timer.NewTicker(failsafeInterval, FailsafeTicker)
        end
    end
end

local function LowFrequencyTicker()
    if activeCount - failsafeOnlyCount <= 0 then
        StopLowFrequencyTicker()
        if RefreshManagerOnUpdate then RefreshManagerOnUpdate() end
        return
    end

    if highFrequencyCount > 0 then
        StopLowFrequencyTicker()
        if RefreshManagerOnUpdate then RefreshManagerOnUpdate() end
        return
    end

    local now = Now()
    local elapsed = lowFrequencyLastTime and (now - lowFrequencyLastTime) or lowFrequencyInterval
    lowFrequencyLastTime = now

    if elapsed <= 0 or elapsed > 0.5 then
        elapsed = lowFrequencyInterval
    end

    managerTime = managerTime + elapsed
    UpdateBucket(CastbarManager.low, elapsed, now)
end

local function ManagerOnUpdate(manager, elapsed)
    if activeCount <= 0 then
        StopLowFrequencyTicker()
        StopFailsafeTicker()
        manager._msufLowTickAccum = 0
        managerDriverMode = "IDLE"
        manager:Hide()
        return
    end

    elapsed = elapsed or 0
    managerTime = managerTime + elapsed

    if highFrequencyCount > 0 then
        managerFrameNow = Now()
        UpdateBucket(manager.high, elapsed, managerFrameNow)
    else
        managerFrameNow = nil
    end

    local lowFrequencyCount = activeCount - highFrequencyCount - failsafeOnlyCount
    if lowFrequencyCount > 0 then
        local accumulated = (manager._msufLowTickAccum or 0) + elapsed
        if accumulated >= lowFrequencyInterval then
            manager._msufLowTickAccum = 0
            UpdateBucket(manager.low, accumulated, managerFrameNow)
        else
            manager._msufLowTickAccum = accumulated
        end
    else
        manager._msufLowTickAccum = 0
    end
end

RefreshManagerOnUpdate = function()
    if activeCount <= 0 then
        StopLowFrequencyTicker()
        StopFailsafeTicker()
        CastbarManager:SetScript("OnUpdate", nil)
        managerDriverMode = "IDLE"
        CastbarManager:Hide()
        return false
    end

    CastbarManager:Show()
    RefreshFailsafeTicker()

    local runtimeCount = activeCount - failsafeOnlyCount
    if runtimeCount <= 0 then
        StopLowFrequencyTicker()
        CastbarManager:SetScript("OnUpdate", nil)
        managerDriverMode = "FAILSAFE"
        return false
    end

    if highFrequencyCount > 0 then
        StopLowFrequencyTicker()
        CastbarManager:SetScript("OnUpdate", ManagerOnUpdate)
        managerDriverMode = "FRAME"
        return false
    end

    CastbarManager:SetScript("OnUpdate", nil)

    if C_Timer and C_Timer.NewTicker then
        local topologyChanged = managerDriverMode ~= "LOW_TICKER"
        if not lowFrequencyTicker then
            lowFrequencyLastTime = Now()
            lowFrequencyTicker = C_Timer.NewTicker(lowFrequencyInterval, LowFrequencyTicker)
        end
        managerDriverMode = "LOW_TICKER"
        if topologyChanged then
            -- A real driver hand-off (idle/failsafe/frame -> ticker) gets one
            -- immediate coherent pass. Steady-state Register/Unregister calls
            -- initialize only their affected frame below.
            UpdateBucket(CastbarManager.low, 0, lowFrequencyLastTime)
            return true
        end
        return false
    end

    local topologyChanged = managerDriverMode ~= "FRAME"
    managerDriverMode = "FRAME"
    CastbarManager:SetScript("OnUpdate", ManagerOnUpdate)
    if topologyChanged then
        UpdateBucket(CastbarManager.low, 0)
        return true
    end
    return false
end

-- RegisterCastbar can run once for target, focus, and boss in the same event
-- tick. If the first registration already installed the exact driver topology
-- required by the aggregate buckets, later registrations only need to add and
-- initialize their own frame; repeating Show/SetScript/ticker arbitration is
-- pure dispatch overhead.
local function ManagerTopologyMatches()
    if activeCount <= 0 then
        return managerDriverMode == "IDLE"
    end

    local canUseTicker = C_Timer and type(C_Timer.NewTicker) == "function"
    if failsafeOnlyCount > 0 and canUseTicker and not failsafeTicker then
        return false
    end

    local runtimeCount = activeCount - failsafeOnlyCount
    if runtimeCount <= 0 then
        return managerDriverMode == "FAILSAFE"
    end
    if highFrequencyCount > 0 then
        return managerDriverMode == "FRAME"
    end
    if canUseTicker then
        return managerDriverMode == "LOW_TICKER" and lowFrequencyTicker ~= nil
    end
    return managerDriverMode == "FRAME"
end

CastbarManager:SetScript("OnHide", function(manager)
    StopLowFrequencyTicker()
    StopFailsafeTicker()
    manager:SetScript("OnUpdate", nil)
    managerDriverMode = "IDLE"
end)

local function FrameHasRuntimeWork(frame)
    if frame.IsShown and not frame:IsShown()
        and frame._msufPreview ~= true then
        return false
    end
    return frame.MSUF_castActive == true
        or frame.isEmpower == true
        or frame.MSUF_timerDriven == true
        or frame._msufPlainEndTime ~= nil
        or frame._msufPlainTotal ~= nil
        or frame.MSUF_durationObj ~= nil
        or frame.MSUF_castDuration ~= nil
        or frame.MSUF_channelDuration ~= nil
        or frame.castDuration ~= nil
        or frame.channelDuration ~= nil
end

local function CastbarOnHide(hiddenFrame)
    if hiddenFrame._msufInUnregister then return end
    -- A hidden parent leaves the castbar locally shown and still casting.
    local shown = hiddenFrame:IsShown()
    if not issecretvalue(shown) and shown then return end
    if UnregisterCastbar then UnregisterCastbar(hiddenFrame) end
end

--- RegisterCastbar stage 1: the frame's runtime work mask (nil without the
--- runtime). false: the native completion timer alone owns this frame, which
--- has no manager work left.
local function ResolveRegisteredWork(frame)
    local runtime = castbarRuntime or Castbars.Runtime
    local workMask
    if runtime and runtime.PrepareWork then
        workMask = runtime:PrepareWork(frame)
    else
        IsCastTimeEnabled(frame, true)
    end

    if workMask == 0 then
        if CastbarManager.active[frame] == true and UnregisterCastbar then
            UnregisterCastbar(frame)
            workMask = runtime:PrepareWork(frame)
        end
        if workMask == 0 and runtime:ArmNativeCompletion(frame) then
            return false
        end
        workMask = runtime:PrepareWork(frame)
    elseif workMask == WORK_UNIT_FAILSAFE and runtime and runtime.ArmNativeCompletion then
        if not runtime:ArmNativeCompletion(frame) then
            workMask = runtime:PrepareWork(frame)
        end
    elseif runtime and runtime.CancelNativeCompletion then
        runtime:CancelNativeCompletion(frame)
    end
    return workMask
end

--- RegisterCastbar stage 2: the frame's tick cadence (empower 0.03 s, plain
--- bars at most 0.05 s, timer-driven text at least 0.10 s) and its first
--- remaining time.
local function SetRegisteredCadence(frame)
    frame._msufFastText = (frame.timeText and frame._msufCastTimeEnabled ~= false and frame.MSUF_timerDriven == true
        and frame._msufNativeTimeBound ~= true and not frame.isEmpower) or false

    if frame.isEmpower then
        frame._msufTickInterval = 0.03
    elseif frame._msufFastText ~= true and frame.MSUF_timerDriven ~= true then
        if frame._msufTickInterval == nil or frame._msufTickInterval > 0.05 then
            frame._msufTickInterval = 0.05
        end
    elseif frame._msufTickInterval == nil or frame._msufTickInterval < 0.10 then
        frame._msufTickInterval = 0.10
    end

    frame._msufHeavyIn = 0
    if frame._msufPlainEndTime then
        local remaining = frame._msufPlainEndTime - Now()
        frame._msufRemaining = (remaining > 0) and remaining or 0
    end
end

--- RegisterCastbar stage 3: move the frame into its manager bucket (failsafe,
--- high or low frequency) and keep the bucket counts. Returns failsafeOnly,
--- highFrequency.
local function PlaceRegisteredFrame(frame, workMask)
    local failsafeOnly = workMask == WORK_UNIT_FAILSAFE
        and C_Timer and type(C_Timer.NewTicker) == "function" or false
    local highFrequency = not failsafeOnly
        and frame._msufTickInterval and frame._msufTickInterval < 0.10 or false
    local wasActive = CastbarManager.active[frame] == true
    local wasHighFrequency = frame._msufManagerHighFreq == true
    local wasFailsafeOnly = frame._msufManagerFailsafeOnly == true
    if wasActive and wasHighFrequency then highFrequencyCount = highFrequencyCount - 1 end
    if wasActive and wasFailsafeOnly then failsafeOnlyCount = failsafeOnlyCount - 1 end
    if highFrequencyCount < 0 then highFrequencyCount = 0 end
    if failsafeOnlyCount < 0 then failsafeOnlyCount = 0 end
    frame._msufManagerHighFreq = highFrequency or nil
    frame._msufManagerFailsafeOnly = failsafeOnly or nil
    -- Per-frame Lua fill (see UpdateHeavyFrame): a readable end time with no
    -- native timer or duration object. Re-registration (start, pushback)
    -- clears the dedupe stamp so the next frame always repaints.
    frame._msufLuaFill = (highFrequency
        and frame.MSUF_timerDriven ~= true
        and not frame.isEmpower
        and frame.MSUF_durationObj == nil
        and frame._msufPlainEndTime ~= nil
        and (frame._msufPlainTotal or 0) > 0) or nil
    frame._msufLuaFillValue = nil
    frame._msufInferSecretObj = nil

    local oldBucket = frame._msufManagerBucket
    local newBucket = failsafeOnly and CastbarManager.failsafe
        or (highFrequency and CastbarManager.high or CastbarManager.low)
    if wasActive and oldBucket ~= newBucket then
        if oldBucket then oldBucket[frame] = nil end
        newBucket[frame] = true
        frame._msufManagerBucket = newBucket
    end

    if wasActive then
        if highFrequency then highFrequencyCount = highFrequencyCount + 1 end
        if failsafeOnly then failsafeOnlyCount = failsafeOnlyCount + 1 end
    else
        activeCount = activeCount + 1
        if highFrequency then highFrequencyCount = highFrequencyCount + 1 end
        if failsafeOnly then failsafeOnlyCount = failsafeOnlyCount + 1 end
        CastbarManager.active[frame] = true
        newBucket[frame] = true
        frame._msufManagerBucket = newBucket
    end
    return failsafeOnly, highFrequency
end

RegisterCastbar = function(frame)
    if not (frame and frame.statusBar) then return end
    if not (CastbarManager and CastbarManager.active) then return end

    if not FrameHasRuntimeWork(frame) then
        if CastbarManager.active[frame] == true and UnregisterCastbar then
            UnregisterCastbar(frame)
        end
        return
    end

    if not frame._msufOnHideHooked then
        frame._msufOnHideHooked = true
        frame:HookScript("OnHide", CastbarOnHide)
    end

    local workMask = ResolveRegisteredWork(frame)
    if workMask == false then return end
    SetRegisteredCadence(frame)
    local failsafeOnly, highFrequency = PlaceRegisteredFrame(frame, workMask)

    local lowBucketScanned = false
    if not ManagerTopologyMatches() then
        lowBucketScanned = RefreshManagerOnUpdate()
    end
    -- Failsafe-only frames have no visual work: the first frame is sampled
    -- when its ticker starts and later additions retain that ticker's cadence.
    if not lowBucketScanned
        and not failsafeOnly
        and not highFrequency
        and CastbarManager.active[frame] == true
    then
        -- Preserve the old zero-delay low-frequency initialization without
        -- walking sibling frames. High-frequency casts already have a caller-
        -- owned initial render and enter the frame driver on the next tick.
        UpdateManagedFrame(frame, 0)
    end
end

UnregisterCastbar = function(frame)
    if not frame then return end
    if not (CastbarManager and CastbarManager.active) then return end

    frame._msufInUnregister = true
    local runtime = castbarRuntime or Castbars.Runtime
    if runtime and runtime.DeactivateNative then runtime:DeactivateNative(frame) end
    if resetGlowFade then resetGlowFade(frame) end

    if CastbarManager.active[frame] then
        CastbarManager.active[frame] = nil
        if CastbarManager.low then CastbarManager.low[frame] = nil end
        if CastbarManager.high then CastbarManager.high[frame] = nil end
        if CastbarManager.failsafe then CastbarManager.failsafe[frame] = nil end

        activeCount = activeCount - 1
        if activeCount < 0 then activeCount = 0 end

        if frame._msufManagerHighFreq then
            highFrequencyCount = highFrequencyCount - 1
            if highFrequencyCount < 0 then highFrequencyCount = 0 end
        end
        if frame._msufManagerFailsafeOnly then
            failsafeOnlyCount = failsafeOnlyCount - 1
            if failsafeOnlyCount < 0 then failsafeOnlyCount = 0 end
        end
    end

    frame._msufHeavyIn = nil
    frame._msufHardStopNext = nil
    frame._msufUnitExistNext = nil
    frame._msufZeroCount = nil
    frame._msufLastTimeDecimal = nil
    frame._msufLastTimeTotalDecimal = nil
    frame._msufLastTimeFormat = nil
    frame._msufFastText = nil
    frame._msufLuaFill = nil
    frame._msufLuaFillValue = nil
    frame._msufInferSecretObj = nil
    frame._msufRemaining = nil
    frame._msufGlowIn = nil
    frame._msufCastTimeWasEnabled = nil
    frame._msufManagerHighFreq = nil
    frame._msufManagerFailsafeOnly = nil
    frame._msufManagerBucket = nil
    frame._msufInUnregister = nil

    RefreshManagerOnUpdate()
end

local function CompleteOrHideFrame(frame)
    if frame.SetSucceeded then
        frame:SetSucceeded()
    else
        Runtime.CB_ResetStateOnStop(frame, "STOPPED")
    end
end

local function UpdateEmpowerFrame(frame, now)
    local total = frame._msufEmpowerTotalNum
    if not total then
        total = ToPlainNumber(frame.empowerTotalWithGrace) or 0
        if total > 0 then frame._msufEmpowerTotalNum = total end
    end
    if total <= 0 then total = 0.01 end

    now = now or Now()
    local startTime = frame._msufEmpowerStartNum
    if not startTime then
        startTime = ToPlainNumber(frame.empowerStartTime) or now
        frame._msufEmpowerStartNum = startTime
    end

    local elapsed = now - startTime
    if elapsed < 0 then elapsed = 0 end
    if elapsed > total then elapsed = total end
    frame._msufEmpowerElapsed = elapsed

    if not frame._msufEmpowerMinMaxSet then
        frame._msufEmpowerMinMaxSet = true
        if frame.statusBar.SetMinMaxValues then frame.statusBar:SetMinMaxValues(0, total) end
    end
    if frame.statusBar.SetValue then frame.statusBar:SetValue(elapsed) end

    local baseTotal = frame._msufEmpowerBaseNum
    if not baseTotal then
        baseTotal = ToPlainNumber(frame.empowerTotalBase) or total
        if baseTotal > 0 then frame._msufEmpowerBaseNum = baseTotal end
    end
    if baseTotal <= 0 then baseTotal = total end

    if frame.timeText and frame._msufCastTimeEnabled ~= false then
        local remaining = baseTotal - elapsed
        if remaining < 0 then remaining = 0 end
        SetCastTimeTextIfChanged(frame, remaining, baseTotal)
    end

    if frame.MSUF_empowerLayoutPending and LayoutEmpowerTicks then
        LayoutEmpowerTicks(frame)
    end

    if frame.empowerStageEnds and frame.empowerTicks and BlinkEmpowerTick then
        frame.empowerNextStage = frame.empowerNextStage or 1
        local stageEnds = frame._msufEmpowerStageEndsNum
        while frame.empowerNextStage <= #frame.empowerStageEnds do
            local stageIndex = frame.empowerNextStage
            local stageEnd = stageEnds and stageEnds[stageIndex]
            if not stageEnd then
                stageEnd = frame.empowerStageEnds[stageIndex]
                if type(stageEnd) ~= "number" then stageEnd = ToPlainNumber(stageEnd) end
                if stageEnd and stageEnds then stageEnds[stageIndex] = stageEnd end
            end
            if not stageEnd then break end

            if elapsed >= stageEnd then
                if IsEmpowerStageBlinkEnabled and IsEmpowerStageBlinkEnabled() then
                    BlinkEmpowerTick(frame, stageIndex)
                end
                frame.empowerNextStage = stageIndex + 1
            else
                break
            end
        end
    end

    if frame._msufCastbarGlowTick and applyGlowFade and baseTotal > 0 then
        local remaining = baseTotal - elapsed
        if remaining < 0 then remaining = 0 end
        applyGlowFade(frame, remaining, baseTotal)
    end
end

local function CheckChannelHardStop(frame, sampleTime)
    if not frame.MSUF_isChanneled then return false end

    local nextCheck = frame._msufHardStopNext
    if nextCheck and sampleTime < nextCheck then return false end
    frame._msufHardStopNext = sampleTime + 0.15

    local unit = frame.unit
    if unit == "player" then
        local activeUnit = frame._msufActiveCastUnit
        if activeUnit == "player" or activeUnit == "vehicle" then
            unit = activeUnit
        end
    end
    if not unit or unit == "" then return false end

    -- The name is SecretWhenUnitSpellCastRestricted: a secret name is a
    -- running channel and is never compared with nil.
    local channelName = UnitChannelInfo(unit)
    local channelActive = issecretvalue(channelName) == true or channelName ~= nil
    if not channelActive and frame.unit == "player" then
        -- Vehicle transitions are event-owned, but the hard-stop guard must not
        -- produce a false completion during the narrow hand-off window. Probe
        -- the alternate token only after the stored active token returned no
        -- channel; the steady channel tick therefore performs one API read and
        -- never rebuilds a full cast state/DurationObject.
        local alternateUnit
        if unit == "vehicle" then
            alternateUnit = "player"
        elseif type(UnitHasVehicleUI) == "function"
            and UnitHasVehicleUI("player")
            and type(UnitExists) == "function"
            and UnitExists("vehicle")
        then
            alternateUnit = "vehicle"
        end
        if alternateUnit and UnitChannelInfo(alternateUnit) then
            frame._msufActiveCastUnit = alternateUnit
            channelActive = true
        end
    end

    if channelActive then
        frame._msufHardStopNoChannelSince = nil
        frame._msufHardStopChanThresh = nil
        return false
    end

    local noChannelSince = frame._msufHardStopNoChannelSince
    if not noChannelSince then
        frame._msufHardStopNoChannelSince = sampleTime

        local spellQueueMs = 0
        if GetCVar then spellQueueMs = tonumber(GetCVar("SpellQueueWindow") or "0") or 0 end
        if spellQueueMs < 0 then spellQueueMs = 0 end

        local threshold = HARD_STOP_CHANNEL_THRESHOLD
        local queueThreshold = (spellQueueMs / 1000) + HARD_STOP_CHANNEL_QUEUE_PAD
        if queueThreshold > threshold then threshold = queueThreshold end
        if threshold > HARD_STOP_CHANNEL_THRESHOLD_MAX then threshold = HARD_STOP_CHANNEL_THRESHOLD_MAX end
        frame._msufHardStopChanThresh = threshold
        return false
    end

    local threshold = frame._msufHardStopChanThresh or HARD_STOP_CHANNEL_THRESHOLD
    if (sampleTime - noChannelSince) >= threshold then
        if frame.SetSucceeded then frame:SetSucceeded() else Runtime.CB_ResetStateOnStop(frame, "STOPPED") end
        return true
    end

    return false
end

local function InferRemainingFromStatusBar(frame)
    local statusBar = frame.statusBar
    if not (statusBar and statusBar.GetMinMaxValues and statusBar.GetValue) then return nil, nil end

    local minValue, maxValue = statusBar:GetMinMaxValues()
    local value = statusBar:GetValue()
    minValue = ToPlainNumber(minValue) or 0
    maxValue = ToPlainNumber(maxValue)
    value = ToPlainNumber(value)
    if not (maxValue and value and maxValue > minValue) then return nil, nil end

    local total = maxValue - minValue
    local assumeCountdown = frame._msufTimerAssumeCountdown
    if assumeCountdown == nil then
        if frame._msufCountsDown ~= nil then
            assumeCountdown = frame._msufCountsDown == true
        elseif frame.MSUF_timerDriven == true then
            assumeCountdown = frame.MSUF_isChanneled == true
        else
            local fromMin = math_abs(value - minValue)
            local fromMax = math_abs(maxValue - value)
            assumeCountdown = fromMax < fromMin
        end
        frame._msufTimerAssumeCountdown = assumeCountdown
    end

    local remaining = assumeCountdown and (value - minValue) or (maxValue - value)
    if remaining < 0 then remaining = 0 end
    if remaining > total then remaining = total end
    return remaining, total
end

local function ReadDurationTotal(frame, durationObj, inferredTotal)
    local total
    if durationObj.GetTotalDuration then
        total = ToPlainNumber(durationObj:GetTotalDuration())
    end
    if not total and inferredTotal then total = inferredTotal end
    if not total and frame.statusBar and frame.statusBar.GetMinMaxValues then
        local minValue, maxValue = frame.statusBar:GetMinMaxValues()
        minValue = ToPlainNumber(minValue) or 0
        maxValue = ToPlainNumber(maxValue)
        if maxValue and maxValue > minValue then total = maxValue - minValue end
    end
    return total
end

local function UpdateDurationObjectFrame(frame, now)
    local durationObj = frame.MSUF_durationObj
    if not durationObj then return false end
    local readRemaining = durationObj.GetRemainingDuration or durationObj.GetRemaining
    if not readRemaining then return false end

    local firstTextRemaining, firstChannel
    if frame._msufLastDurationObj ~= durationObj then
        -- Player activation resets the text key before registration. A fast
        -- CURRENT paint at elapsed zero can therefore only belong to this cast.
        firstChannel = frame.unit == "player" and frame.MSUF_isChanneled
        if firstChannel and frame._msufLastTimeDecimal
            and frame._msufLastTimeTotalDecimal == -1 and frame._msufLastTimeFormat == "CURRENT"
            and (frame._msufCastTimeFormat or "CURRENT") == "CURRENT" then
            firstTextRemaining = frame._msufRemaining
        end
        frame._msufLastDurationObj = durationObj
        frame._msufTimerAssumeCountdown = nil
        frame._msufPlainEndTime = nil
        frame._msufPlainTotal = nil
        frame._msufRemaining = nil
        frame._msufZeroCount = nil
        frame._msufInferSecretObj = nil
    end

    local plainEndTime = frame._msufPlainEndTime
    local remainingFromEnd = plainEndTime and (plainEndTime - now) or nil
    local shouldPollDuration = (not remainingFromEnd) or (remainingFromEnd < 1.0)
    local remaining
    local inferredTotal

    if shouldPollDuration then
        -- Hottest duration read in the addon (up to 20 Hz per bar in a cast's
        -- final second). 12.1 contract: no-arg getters cannot violate
        -- SecretArguments; secret returns are rejected by ToPlainNumber.
        local rawRemaining = readRemaining(durationObj)
        remaining = ToPlainNumber(rawRemaining)
        if firstChannel then
            frame._msufDurationSnapshotUnsafe = remaining == nil
        end

        local inferKey = frame._msufLastIncomingDuration or durationObj
        if not remaining and frame.statusBar and frame.MSUF_timerDriven and frame._msufInferSecretObj ~= inferKey then
            remaining, inferredTotal = InferRemainingFromStatusBar(frame)
            if not remaining and issecretvalue(rawRemaining) == true then
                frame._msufInferSecretObj = inferKey
            end
        end

        if not remaining and not remainingFromEnd then
            -- A secret remaining time still goes to the text sink below; it is
            -- never compared, not even with nil.
            if frame.timeText
                and frame._msufCastTimeEnabled ~= false
                and frame._msufNativeTimeBound ~= true
                and (issecretvalue(rawRemaining) == true or rawRemaining ~= nil)
            then
                local formatter = durationObj.FormatRemainingDuration and Runtime:GetRemainingTimeFormatter()
                if formatter and frame.timeText.SetText then
                    SetTextIfChanged(frame.timeText, durationObj:FormatRemainingDuration(formatter))
                elseif type(rawRemaining) == "number" and frame.timeText.SetFormattedText then
                    frame.timeText:SetFormattedText("%.1f", rawRemaining)
                else
                    SetText(frame.timeText, tostring(rawRemaining or ""))
                end
                frame._msufZeroCount = nil
            end
            return true
        end
    else
        remaining = remainingFromEnd
    end

    if not remaining then return true end
    if remaining < 0 then remaining = 0 end
    if shouldPollDuration then
        frame._msufPlainEndTime = now + remaining
        frame._msufRemaining = remaining
    end

    local needsLuaTimeText = frame.timeText
        and frame._msufCastTimeEnabled ~= false
        and frame._msufNativeTimeBound ~= true
    local needsTotal = frame._msufCastbarGlowTick or needsLuaTimeText
    local total
    if needsTotal then
        total = frame._msufPlainTotal
        if not total then
            total = ReadDurationTotal(frame, durationObj, inferredTotal)
            if total then frame._msufPlainTotal = total end
        end
    end

    if needsLuaTimeText then
        -- Comparing just floor(seconds * 10) would hide rounding changes.
        if firstTextRemaining == remaining then
            frame._msufLastTimeTotalDecimal = total and math_floor(total * 10) or -1
        else
            SetCastTimeTextIfChanged(frame, remaining, total)
        end
    end

    if frame._msufCastbarGlowTick and applyGlowFade then
        if total and total > 0 then applyGlowFade(frame, remaining, total) end
    end

    if remaining <= 0.001 then
        frame._msufZeroCount = (frame._msufZeroCount or 0) + 1
        if frame._msufZeroCount >= 2 then
            frame._msufZeroCount = nil
            CompleteOrHideFrame(frame)
        end
    else
        frame._msufZeroCount = nil
    end

    return true
end

local function UpdateEndTimeFrame(frame, now)
    if not frame.endTime then return end

    local endTime = ToPlainNumber(frame.endTime) or 0
    local remaining = endTime - now
    if remaining < 0 then remaining = 0 end

    local total = frame._msufPlainTotal
    if total and total > 0 and frame.statusBar and frame.statusBar.SetValue then
        -- Cast type decides the count direction; the anchor only decides which
        -- edge the fill grows from (see MSUF_GetCastbarCountsDown).
        local value = frame._msufCountsDown and remaining or (total - remaining)
        if value < 0 then value = 0 end
        if value > total then value = total end
        -- The per-frame Lua fill already painted this value in the same frame;
        -- frames without it keep a nil stamp and always write.
        if value ~= frame._msufLuaFillValue then
            frame.statusBar:SetValue(value)
            if frame._msufLuaFill then frame._msufLuaFillValue = value end
        end
    end

    if frame.timeText
        and frame._msufCastTimeEnabled ~= false
        and frame._msufNativeTimeBound ~= true
    then
        SetCastTimeTextIfChanged(frame, remaining, total)
    end

    if frame._msufCastbarGlowTick and applyGlowFade then
        if total and total > 0 then
            applyGlowFade(frame, remaining, total)
        elseif frame.statusBar and frame.statusBar.GetMinMaxValues then
            local minValue, maxValue = frame.statusBar:GetMinMaxValues()
            minValue = ToPlainNumber(minValue) or 0
            maxValue = ToPlainNumber(maxValue)
            if maxValue and maxValue > minValue then
                applyGlowFade(frame, remaining, maxValue - minValue)
            end
        end
    end

    if remaining <= 0.001 then CompleteOrHideFrame(frame) end
end

UpdateCastbarFrame = function(frame, elapsed, now, sampleTime)
    if not (frame and frame.statusBar) then return end
    if frame._msufCastbarWorkMask == 0 then return end

    local castTimeEnabled = frame._msufCastTimeEnabled
    if castTimeEnabled == nil or frame._msufCastTimeRev ~= Config.revision then
        castTimeEnabled = IsCastTimeEnabled(frame, false)
    end

    if frame.timeText and not castTimeEnabled and frame._msufCastTimeWasEnabled then
        SetText(frame.timeText, "")
    end
    if frame._msufCastTimeWasEnabled ~= castTimeEnabled then
        frame._msufCastTimeWasEnabled = castTimeEnabled
    end

    if frame._msufCastbarStyleRev ~= castbarStyleRev then
        if refreshStyleCache then refreshStyleCache(frame) end
        frame._msufCastbarStyleRev = castbarStyleRev
    end

    sampleTime = sampleTime or 0
    if frame.isEmpower and frame.empowerStartTime and frame.empowerTotalWithGrace then
        UpdateEmpowerFrame(frame, now)
        return
    end

    if CheckChannelHardStop(frame, sampleTime) then return end

    now = now or Now()
    if UpdateDurationObjectFrame(frame, now) then return end
    UpdateEndTimeFrame(frame, now)
end

Manager.RegisterCastbar = RegisterCastbar
Manager.UnregisterCastbar = UnregisterCastbar
Manager.UpdateCastbarFrame = UpdateCastbarFrame
