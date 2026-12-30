-- Target/focus events, delayed stop confirmation and death/unit-change cleanup.
-- Hands Engine cast state to Runtime; frame layout belongs to Frames/Visuals.

local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarDriver.lua").Castbars
local Config = Castbars.Config
local Fade = Castbars.Style.Fade
local Backend = Castbars.Backend
local Bridge = Castbars.Bridge
local Core = Castbars.Core
local Driver = Castbars.Driver
local Engine = Castbars.Engine
local Frames = Castbars.Frames
local KickReady = Castbars.KickReady
local Manager = Castbars.Manager
local PublicAPI = Castbars.PublicAPI
local Runtime = Castbars.Runtime
local Utils = Castbars.Utils

--- The castbar Utils load before this file in every client TOC; a missing
--- helper is a load-order bug, so it fails here, loudly, and the cast paths
--- call the resolved function instead of a guarded global.
local FILE = "Castbars/MSUF_CastbarDriver.lua"
local Require = MSUF.Require
local EnsureDBLazy = Utils.EnsureDBLazy
local ApplyCastbarTexts = Utils.CB_ApplyTexts
local GetReverseFillSafe = Utils.GetReverseFillSafe
local GetCastbarCountsDown = Utils.GetCastbarCountsDown
local RefreshCastbarSpellNameText = Utils.RefreshCastbarSpellNameText
local GetInterruptUnavailableTintArgs = Utils.Castbar_GetInterruptUnavailableTintArgs
local ApplyNonInterruptibleTint = Utils.Castbar_ApplyNonInterruptibleTint

local Publish = PublicAPI.Publish

-- Kernel/MSUF_Util.lua loads before every castbar file; the text writers are
-- resolved once here so every cast-time and target-text write is one call.
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
local SetTextIfChanged = Require("MSUF_SetTextIfChanged", FILE)
local SetCastTimeText = Require("MSUF_SetCastTimeText", FILE)
local RunNextFrame = Require("MSUF_RunNextFrame", FILE)
local ScheduleAfter = Require("MSUF_ScheduleAfter", FILE)
local CancelScheduled = Require("MSUF_CancelScheduled", FILE)
-- Runtime/MSUF_Colors.lua loads before every castbar file.
local GetCastbarDetailTextColor = Require("MSUF_GetCastbarDetailTextColor", FILE)
local GetCastbarTargetNameColor = Require("MSUF_GetCastbarTargetNameColor", FILE)

local GetTime = GetTime
local GetCVar = GetCVar
local UnitExists = UnitExists
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsConnected = UnitIsConnected
local UnitShouldDisplaySpellTargetName = UnitShouldDisplaySpellTargetName
local UnitSpellTargetName = UnitSpellTargetName
local UnitSpellTargetClass = UnitSpellTargetClass
local C_ClassColor_GetClassColor = C_ClassColor and C_ClassColor.GetClassColor
local CreateFrame = CreateFrame
local UIParent = UIParent
local type = type
local tonumber = tonumber
local tostring = tostring
local castbarEngine = Castbars.Engine
local castbarRuntime = Castbars.Runtime
local function RequireInterruptFunction(name, owner)
    local provider = MSUF.Require(name, FILE, owner)
    assert(type(provider) == "function", FILE .. " requires " .. name)
    return provider
end
local ApplyInterruptValues = RequireInterruptFunction("ApplyInterruptValues", castbarRuntime)
local GetInterruptFeedbackDuration = RequireInterruptFunction("GetInterruptFeedbackDuration", Utils)

local function ScheduleDelayed(callback, delay)
    return ScheduleAfter(callback, delay, callback)
end

local function CancelDelayed(callback)
    if callback then
        CancelScheduled(callback)
    end
end

local function CastbarEngine()
    return castbarEngine
end

Driver.INTERRUPT_FEEDBACK_DURATION = Driver.INTERRUPT_FEEDBACK_DURATION or 0.5

local ACTIVE_DURATION_OPTIONS = {
    skipColor = true,
    skipRegister = true,
    skipTimeText = true,
    skipShow = true,
}

local function IsCastbarEnabledForUnit(unit)
    local record = Config.Read(unit)
    return not record or record.backend == "MSUF"
end

local CASTBAR_UNIT_EVENTS = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_CHANNEL_UPDATE",
    "UNIT_SPELLCAST_EMPOWER_START",
    "UNIT_SPELLCAST_EMPOWER_STOP",
    "UNIT_SPELLCAST_EMPOWER_UPDATE",
    "UNIT_SPELLCAST_INTERRUPTIBLE",
    "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_INTERRUPTED",
}

local ACTIVE_LIFECYCLE_EVENTS = {
    "UNIT_FLAGS",
    "UNIT_CONNECTION",
}

local SetCastLifecycleActive
local HandleUnitDeathEvent
local ResolveCastState

-- Target/focus token changes are owned by the permanent driver events, while
-- dead/ghost and disconnect events are needed only for the short lifetime of
-- an active cast. UNIT_FLAGS is Blizzard's authoritative dead/ghost lifecycle
-- signal and avoids routing every high-frequency UNIT_HEALTH tick through the
-- castbar fallback. Boss and arena pools already own a richer lifecycle
-- (persistent UNIT_FLAGS plus encounter or opponent events); an active cast only
-- adds the UNIT_HEALTH fast death signal, so neither needs the manager poll.
SetCastLifecycleActive = function(frame, active)
    if not frame or frame.unit == "player" then return true end

    if frame._msufIsBossCastbar or frame._msufIsArenaCastbar then
        local lifecycleReady = frame._msufPoolEventsRegistered == true
        if not lifecycleReady then
            if frame._msufPoolHealthEventRegistered then
                frame:UnregisterEvent("UNIT_HEALTH")
                frame._msufPoolHealthEventRegistered = nil
            end
            frame._msufCastLifecycleOwned = nil
            return false
        end

        if active then
            if not frame._msufPoolHealthEventRegistered then
                frame:RegisterUnitEvent("UNIT_HEALTH", frame.unit)
                frame._msufPoolHealthEventRegistered = true
            end
        elseif frame._msufPoolHealthEventRegistered then
            frame:UnregisterEvent("UNIT_HEALTH")
            frame._msufPoolHealthEventRegistered = nil
        end

        frame._msufCastLifecycleOwned = true
        return frame._msufCastLifecycleOwned == true
    end

    if frame.unit ~= "target" and frame.unit ~= "focus" then
        frame._msufCastLifecycleOwned = nil
        return false
    end

    if not active then
        if frame._msufCastLifecycleMode == nil
            and frame._msufActiveLifecycleEventsRegistered == nil
            and frame._msufCastLifecycleOwned == nil
        then
            return true
        end
        if frame._msufActiveLifecycleEventsRegistered then
            for index = 1, #ACTIVE_LIFECYCLE_EVENTS do
                frame:UnregisterEvent(ACTIVE_LIFECYCLE_EVENTS[index])
            end
        end
        frame._msufActiveLifecycleEventsRegistered = nil
        frame._msufCastLifecycleMode = nil
        frame._msufCastLifecycleOwned = nil
        return true
    end

    if frame._msufActiveLifecycleEventsRegistered then
        frame._msufCastLifecycleOwned = true
        return true
    end

    -- RegisterUnitEvent with a compile-time event literal and a validated unit
    -- token does not fail; the old per-event rollback branch was dead weight.
    for index = 1, #ACTIVE_LIFECYCLE_EVENTS do
        frame:RegisterUnitEvent(ACTIVE_LIFECYCLE_EVENTS[index], frame.unit)
    end

    frame._msufActiveLifecycleEventsRegistered = true
    frame._msufCastLifecycleMode = "FLAGS"
    frame._msufCastLifecycleOwned = true
    return true
end

Driver.Castbar_SetLifecycleActive = SetCastLifecycleActive

local function SetDriverEventsRegistered(frame, unit, enabled)
    if not frame then return end

    if enabled then
        frame._msufDriverBackendEnabled = true
        if frame._msufDriverEventsRegistered then return end
        for index = 1, #CASTBAR_UNIT_EVENTS do
            frame:RegisterUnitEvent(CASTBAR_UNIT_EVENTS[index], unit)
        end
        if unit == "target" or unit == "focus" then
            frame:RegisterEvent("PLAYER_" .. unit:upper() .. "_CHANGED")
        end
        frame._msufDriverEventsRegistered = true
        return
    end

    if not frame._msufDriverEventsRegistered then return end
    SetCastLifecycleActive(frame, false)
    for index = 1, #CASTBAR_UNIT_EVENTS do
        frame:UnregisterEvent(CASTBAR_UNIT_EVENTS[index])
    end
    if unit == "target" or unit == "focus" then
        frame:UnregisterEvent("PLAYER_" .. unit:upper() .. "_CHANGED")
    end
    frame._msufDriverEventsRegistered = nil
    frame._msufDriverBackendEnabled = nil
end

local function AnchorDriverFrameToUnitFrame(frame, unit)
    local uf = MSUF.UF
    local unitFrame = uf.GetFrame(unit)
    unitFrame = unitFrame or (uf.frames and uf.frames[unit]) or _G["MSUF_" .. unit]
    if not unitFrame then return end

    frame:ClearAllPoints()
    if unit == "target" then
        frame:SetPoint("BOTTOMLEFT", unitFrame, "TOPLEFT", 0, 5)
    elseif unit == "focus" then
        frame:SetPoint("TOPLEFT", unitFrame, "BOTTOMLEFT", 0, -5)
    elseif unit == "player" then
        frame:SetPoint("BOTTOM", unitFrame, "TOP", 0, 5)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, -300)
    end

    local width = unitFrame:GetWidth()
    if width and width > 0 then
        frame:SetWidth(width)
    end
end

local toPlainIsSecret = issecretvalue

-- MSUF_CastbarUtils.lua loads first and owns the shared scalar unwrapper;
-- harnesses that load the driver standalone load Utils first.
local ToPlainNumber = Utils.Castbar_PlainNumber

--- Tri-state read for lifecycle decisions: true/false only when the client
--- handed us an ordinary value. The 12.x client exposes no unwrapper for secret
--- values, so a secret stays `nil` == "unknown" and every caller must treat that
--- as "no information" rather than as a state change.
local function ToKnownPlainBool(value)
    if value == nil then return nil end
    if toPlainIsSecret(value) == true then return nil end
    if value == true or value == 1 or value == "true" then return true end
    if value == false or value == 0 or value == "false" then return false end
    return nil
end

--- Another unit's empowered cast arrives through UnitChannelInfo (isEmpowered
--- is NeverSecret) but fills like a cast in Blizzard's HandleCastStart
--- (reverseChanneling), so it must not take the channel drain. The player's
--- own empower stages are the player runtime's and never pass through here.
--- UnitChannelDuration ends at the last stage; Blizzard's bar also runs
--- through the hold at max rank (CastingBarFrame: endTime +
--- GetUnitEmpowerHoldAtMaxTime), which UnitEmpoweredChannelDuration includes.
local function FillEmpoweredLikeCast(state)
    if state.castType == "CHANNEL" and state.unit ~= "player"
        and ToKnownPlainBool(state.isEmpowered) == true then
        state.castType = "EMPOWER"
        local withHold = UnitEmpoweredChannelDuration and UnitEmpoweredChannelDuration(state.unit)
        if withHold ~= nil then state.durationObj = withHold end
    end
end

local function CastStateActive(state)
    -- Engine-owned lifecycle flag. Preserve the legacy numeric/string forms.
    local value = state and state.active
    return value == true or value == 1 or value == "true"
end

local function CastStateHasSpell(state)
    -- The name is SecretWhenUnitSpellCastRestricted: a secret name is a cast
    -- with a spell and is never compared, not even with nil.
    if not CastStateActive(state) then return false end
    local name = state.spellName
    return toPlainIsSecret(name) or name ~= nil
end

local function GetRemainingFromStatusBar(frame)
    local statusBar = frame and frame.statusBar
    if not (statusBar and statusBar.GetValue and statusBar.GetMinMaxValues) then
        return nil
    end

    local value = ToPlainNumber(statusBar:GetValue())
    local minValue, maxValue = statusBar:GetMinMaxValues()
    minValue = ToPlainNumber(minValue)
    maxValue = ToPlainNumber(maxValue)
    if not (value and minValue and maxValue) then
        return nil
    end

    local total = maxValue - minValue
    if not (type(total) == "number" and total > 0) then
        return nil
    end

    local assumeCountdown = frame._msufTimerAssumeCountdown
    local previous = frame._msufLastSBValue
    frame._msufLastSBValue = value
    if assumeCountdown == nil then
        local countsDown = frame._msufCountsDown
        if countsDown ~= nil then
            assumeCountdown = countsDown == true
        elseif frame.MSUF_timerDriven == true then
            assumeCountdown = frame.MSUF_isChanneled == true
        else
            assumeCountdown = previous ~= nil and value < (previous - 0.0001)
        end
        frame._msufTimerAssumeCountdown = assumeCountdown and true or false
    end

    local remaining = assumeCountdown and (value - minValue) or (maxValue - value)
    if type(remaining) ~= "number" then
        return nil
    end
    if remaining < 0 then
        remaining = 0
    end
    return remaining
end

local function MSUF_UpdateCastTimeText_FromStatusBar(frame)
    if not (frame and frame.timeText) then return end
    if frame._msufNativeTimeBound == true then return end

    if not Manager.IsCastTimeEnabled(frame) then
        SetTextIfChanged(frame.timeText, "")
        return
    end

    local remaining = GetRemainingFromStatusBar(frame)
    if type(remaining) ~= "number" then
        SetTextIfChanged(frame.timeText, "")
        return
    end

    local total = frame._msufPlainTotal
    if not total and frame.statusBar and frame.statusBar.GetMinMaxValues then
        local minValue, maxValue = frame.statusBar:GetMinMaxValues()
        minValue = ToPlainNumber(minValue) or 0
        maxValue = ToPlainNumber(maxValue)
        if maxValue and maxValue > minValue then
            total = maxValue - minValue
        end
    end

    SetCastTimeText(frame, remaining, total)
end

local ClearEmpowerState = Utils.ClearEmpowerState

local function ClearFrameOnUpdate(frame)
    if not (frame and frame.SetScript) or frame._msufDriverOnUpdateCleared == true then return end
    frame:SetScript("OnUpdate", nil)
    -- Driver frames are bare Frames and this module never installs a Lua
    -- OnUpdate. Remember the one-time cleanup so idle target swaps do not
    -- repeat the native SetScript transition.
    frame._msufDriverOnUpdateCleared = true
end

local function BuildState(frame)
    local engine = CastbarEngine()
    if engine and engine.BuildState then
        return engine:BuildState(frame.unit, frame)
    end
    return nil
end

local function PublishState(frame, state, event)
    local engine = CastbarEngine()
    if engine and engine.Notify and frame and frame.unit then
        engine:Notify(frame.unit, state, event)
    end
end

local function InvalidateBuildState(unit)
    local engine = CastbarEngine()
    if engine and engine.Invalidate then
        engine:Invalidate(unit)
    end
end

-- _msufPushbackCastID/_msufPushbackStartMS are deliberately not cleared here:
-- the legacy pushback delay is the start shift since the first sighting of the
-- same cast, and every DELAYED re-read passes through this reset first.
local ResetFallbackTiming = Utils.ResetTimingScalars

local function CaptureFallbackTiming(frame, state)
    if not (frame and state) then return nil, nil end
    local startMS = ToPlainNumber(state.startTimeMS)
    local endMS = ToPlainNumber(state.endTimeMS)
    if type(endMS) ~= "number" then
        return nil, nil
    end

    local now = GetTime and GetTime() or 0
    local endSeconds = endMS / 1000
    local remaining = endSeconds - now
    if type(remaining) ~= "number" or remaining <= 0 then
        return nil, nil
    end

    local total
    if type(startMS) == "number" then
        total = (endMS - startMS) / 1000
    end
    if type(total) ~= "number" or total <= 0 then
        total = remaining
    end
    if remaining > total then
        remaining = total
    end

    frame.endTime = endSeconds
    frame._msufPlainEndTime = endSeconds
    frame._msufPlainTotal = total
    frame._msufRemaining = remaining
    return remaining, total
end

local function SetFallbackStatusBar(frame, remaining, total, reverseFill, countsDown)
    local statusBar = frame and frame.statusBar
    if not (statusBar and statusBar.SetMinMaxValues and statusBar.SetValue) then
        return false
    end
    if statusBar.SetReverseFill then
        statusBar:SetReverseFill(reverseFill and true or false)
    end
    if total <= 0 then
        total = 0.001
    end
    if remaining < 0 then
        remaining = 0
    elseif remaining > total then
        remaining = total
    end
    statusBar:SetMinMaxValues(0, total)
    -- The anchor stays where the fill direction put it; only the value decides
    -- whether the bar fills (elapsed) or drains (remaining).
    statusBar:SetValue(countsDown and remaining or (total - remaining))
    return true
end

local function ApplyFallbackActiveDuration(frame, state, isChannel)
    ResetFallbackTiming(frame)
    frame._msufLastTimeTotalDecimal = nil
    frame._msufLastSBValue = nil
    local remaining, total = CaptureFallbackTiming(frame, state)
    if not (remaining and total) then
        return false
    end

    frame.interrupted = nil
    frame.MSUF_castActive = true
    frame.MSUF_durationObj = nil
    frame.MSUF_timerDriven = nil
    frame.MSUF_isChanneled = isChannel
    frame.MSUF_channelDirect = (isChannel and (frame.unit == "target" or frame.unit == "focus")) and true or nil
    frame._msufHardStopNoChannelSince = nil
    frame._msufHardStopNoCastSince = nil

    if frame.icon and state.icon then
        frame.icon:SetTexture(state.icon)
    end
    ApplyCastbarTexts(frame, nil, state.text or state.spellName or "", nil)

    local reverseFill = state.reverseFill
    if reverseFill == nil then
        reverseFill = GetReverseFillSafe(frame, isChannel)
    end
    reverseFill = reverseFill == true
    frame._msufStripeReverseFill = reverseFill
    local countsDown = GetCastbarCountsDown(frame, isChannel and true or false) == true
    frame._msufCountsDown = countsDown
    local resolvePushback = Utils.Castbar_ResolvePushbackMS
    frame._msufPushbackMS = resolvePushback(frame, state)
    -- The cast text above was written before the legacy delay was known, so a
    -- measured start shift repaints it once with the "+x.x" suffix.
    if state.delayTimeMS == nil
        and frame._msufPushbackMS ~= nil
        and frame.castText
    then
        RefreshCastbarSpellNameText(frame)
    end
    if not SetFallbackStatusBar(frame, remaining, total, reverseFill, countsDown) then
        return false
    end

    local castState = frame._msufCastState or {}
    frame._msufCastState = castState
    castState.key = frame._msufBarKey or frame.unit
    castState.unit = frame.unit
    castState.active = true
    castState.phase = state.castType or (isChannel and "CHANNEL" or "CAST")
    castState.castType = castState.phase
    castState.spellName = state.spellName
    castState.text = state.text or state.spellName
    castState.icon = state.icon
    castState.durationObj = nil
    castState.holdUntil = nil
    return true
end

local function StoreActiveStateIdentity(frame, state)
    if not frame then return end

    if CastStateActive(state) then
        frame._msufActiveSeq = state.spellSequenceID
        return true
    end

    frame._msufActiveSeq = nil
    return false
end

--- castBarID is NeverSecret. A terminal event that names another cast bar than
--- the one shown belongs to a cast this bar no longer shows (a late interrupt
--- of the previous cast); Blizzard's HandleInterruptOrSpellFailed matches its
--- cast the same way. frame:Cast records the shown one; unknown on either side
--- means "no information".
local function NamesOtherCastBar(frame, castBarID)
    local active = frame._msufActiveCastBarID
    return active ~= nil and type(castBarID) == "number" and not toPlainIsSecret(castBarID)
        and castBarID ~= active
end

local function ActiveSequenceChanged(frame, sequenceID)
    if not frame or sequenceID == nil then
        return false
    end

    local activeSeq = frame._msufActiveSeq
    if activeSeq == nil then
        return false
    end
    if type(sequenceID) ~= "number" or type(activeSeq) ~= "number" then
        return false
    end

    return activeSeq ~= sequenceID
end

local function CastbarAlreadyIdle(frame)
    if not frame then return true end
    if frame.MSUF_castActive == true or frame.interrupted or frame.hideTimer then return false end
    if frame.IsShown and frame:IsShown() then return false end
    return true
end

local function ShouldSkipVisualCast(frame, state)
    if not (frame ~= nil and frame._msufFocusKickSuppressed == true and frame._msufTimeTextFollower == nil) then
        return false
    end
    -- Keep the visual driver (at alpha 0) when an active cast has no native
    -- DurationObject (Classic or fallback clients where FocusKickIcon attaches
    -- its Lua time-text follower after PublishState).
    if state ~= nil and state.active == true and state.durationObj == nil then
        local seq = state.spellSequenceID
        if not (type(seq) == "number" and frame._msufLastDurationSeq == seq and frame._msufLastDurationObj ~= nil) then
            return false
        end
    end
    return true
end

local function SyncSuppressedCastState(frame, state, alreadyBuilt)
    local hasSpell, durationObj
    if state ~= nil or not alreadyBuilt then
        state, hasSpell, durationObj = ResolveCastState(frame, state)
    else
        frame._msufActiveCastBarID = nil
        frame._msufLastDurationSeq = nil
        frame._msufLastDurationObj = nil
    end
    local active = hasSpell == true and CastStateActive(state)
    frame.MSUF_castActive = active
    frame.MSUF_isChanneled = active and state.castType == "CHANNEL" or false
    frame.MSUF_durationObj = active and durationObj or nil
    if active then
        frame.isNotInterruptible = state.isNotInterruptible
        frame._msufApiNotInterruptibleRaw = state.apiNotInterruptibleRaw
        if frame.hideTimer then
            frame._msufHideToken = (frame._msufHideToken or 0) + 1
            frame.hideTimer = nil
        end
        frame.succeededTimer = nil
        if frame.isEmpower then ClearEmpowerState(frame) end
        local castState = frame._msufCastState or {}
        frame._msufCastState = castState
        castState.unit = frame.unit
        castState.key = frame._msufBarKey or frame.unit
        castState.active = true
        castState.phase = state.castType or "CAST"
        castState.castType = state.castType
        castState.spellName = state.spellName
        castState.text = state.text
        castState.icon = state.icon
        castState.spellId = state.spellId
        castState.castGUID = state.castGUID
        castState.castBarID = state.castBarID
        castState.durationObj = durationObj
        castState.startTimeMS = state.startTimeMS
        castState.endTimeMS = state.endTimeMS
        castState.isNotInterruptible = state.isNotInterruptible
        castState.apiNotInterruptibleRaw = state.apiNotInterruptibleRaw
        castState.isEmpowered = state.isEmpowered
        castState.numEmpowerStages = state.numEmpowerStages
        castState.holdAtMaxTimeMS = state.holdAtMaxTimeMS
        castState.holdUntil = nil
        SetCastLifecycleActive(frame, true)
    else
        frame.isNotInterruptible = nil
        frame._msufApiNotInterruptibleRaw = nil
        frame.MSUF_kickInterruptibleConfirmed = nil
        if frame._msufCastState then
            frame._msufCastState.active = false
            frame._msufCastState.durationObj = nil
        end
        SetCastLifecycleActive(frame, false)
    end
    if KickReady.KickReady_RefreshFrame then
        KickReady.KickReady_RefreshFrame(frame, active and state or nil)
    end
    if frame.IsShown and frame:IsShown() then
        ClearFrameOnUpdate(frame)
        frame:Hide()
    end
    return state, active
end

--- Shows an active cast the driver re-read outside the cast's own START event
--- (stop and start re-checks, the end of a hold, a target or focus swap) and
--- tells the engine subscribers, as RefreshFromEngine does: the focus-kick icon
--- learns of a cast only through PublishState.
local function ShowActiveState(frame, state)
    StoreActiveStateIdentity(frame, state)
    if ShouldSkipVisualCast(frame, state) then
        state = SyncSuppressedCastState(frame, state, false)
    else
        frame:Cast(state)
    end
    PublishState(frame, state)
end

--- The driver's entry for code that shows a unit's state outside the driver's
--- own events: the boss and arena pool lifecycle (encounter, opponent and
--- settings passes). It stores the shown cast's identity and publishes it like
--- every driver path, so an engine subscriber of a pool unit sees those casts
--- too. state nil reads the unit's state.
MSUF.Castbars = MSUF.Castbars or {}
local Driver = MSUF.Castbars.Driver or {}
MSUF.Castbars.Driver = Driver
-- The spellcast events every hostile-unit bar listens to; the boss and arena
-- pools (MSUF_CastbarPools.lua) register the same list.
MSUF.Castbars.UnitCastEvents = CASTBAR_UNIT_EVENTS
function Driver.ShowState(frame, state)
    ShowActiveState(frame, state or BuildState(frame))
end

local function RefreshFromEngine(frame, event)
    if frame.interrupted then return end

    local state = BuildState(frame)
    local active = StoreActiveStateIdentity(frame, state)
    if ShouldSkipVisualCast(frame, active and state or nil) then
        local syncedState, syncedActive = SyncSuppressedCastState(frame, active and state or nil, true)
        PublishState(frame, syncedState or state, event)
        return syncedState or state, syncedActive == true
    end
    local name = active and state.spellName
    if (not active or (not toPlainIsSecret(name) and name == nil)) and CastbarAlreadyIdle(frame) then
        PublishState(frame, state, event)
        return state, false
    end
    frame:Cast(state)
    PublishState(frame, state, event)
    return state, true
end

local function ClearStopExpectation(frame)
    if not frame then return end

    frame._msufStopExpToken = -1
    frame._msufStopTimer1 = nil
    frame._msufStopTimer2 = nil
    frame._msufStopTimer3 = nil
    CancelDelayed(frame._msufStopCB_chanT1)
    CancelDelayed(frame._msufStopCB_chanT2)
    CancelDelayed(frame._msufStopCB_castT1)
    CancelDelayed(frame._msufStopCB_failsafe)
end

local function ClearStartRetry(frame)
    if not frame then return end

    frame._msufStartRetryToken = -1
    frame._msufStartRetryTimer = nil
    frame._msufStartRetryPending = nil
    CancelDelayed(frame._msufStartRetryCB)
end

--- For a bar that goes off for good: a check still open would show the unit's next cast on it.
function Driver.DropPendingChecks(frame)
    ClearStopExpectation(frame)
    ClearStartRetry(frame)
end

local function StopDriverFrame(frame, reason, deferPublish)
    if not frame then return end

    ClearStopExpectation(frame)
    ClearStartRetry(frame)
    if frame.castTargetText and not (Config.fadeEnabled and reason ~= "HARDHIDE") then
        SetTextIfChanged(frame.castTargetText, "")
        frame.castTargetText:Hide()
    end
    Runtime.CB_ResetStateOnStop(frame, reason)
    if not deferPublish then PublishState(frame, nil, reason) end
end

-- Stop-confirmation timing (seconds). A UNIT_SPELLCAST_*_STOP can arrive a few
-- frames before the follow-up cast/channel is visible, so the driver re-reads
-- the engine after these delays instead of hiding on the event itself.
local STOP_CONFIRM_FIRST_DELAY = 0.12       -- first re-check after a stop (cast and channel)
local STOP_CONFIRM_CAST_FAILSAFE = 0.40     -- final re-check for a plain cast
local CHANNEL_STOP_QUEUE_PAD = 0.08         -- added to the SpellQueueWindow CVar to form the channel stop window
local CHANNEL_STOP_WINDOW_MIN = 0.20        -- clamp of that stop window
local CHANNEL_STOP_WINDOW_MAX = 0.70
local CHANNEL_STOP_SECOND_DELAY_MIN = 0.08  -- floor for the second channel re-check (also its default)
local CHANNEL_STOP_FAILSAFE_PAD = 0.55      -- added to the stop window for the channel failsafe
local CHANNEL_STOP_FAILSAFE_MIN = 0.70      -- clamp of that failsafe
local CHANNEL_STOP_FAILSAFE_MAX = 1.20

local function EnsureDriverCallbacks(frame)
    if frame._msufDriverCBReady then return end
    frame._msufDriverCBReady = true

    -- Each deadline keeps its own callback identity for the keyed scheduler.
    -- The first channel check schedules the second; the others confirm success.
    local function NewConfirmStopOrSucceed(scheduleSecond)
        -- hot path: kept whole (perf rule)
        return function()
            if not frame or frame.interrupted then return end
            if (frame._msufCastToken or 0) ~= (frame._msufStopExpToken or 0) then return end

            local state = BuildState(frame)
            if CastStateActive(state) then
                ShowActiveState(frame, state)
                return
            end

            if ActiveSequenceChanged(frame, frame._msufStopExpSeq) then
                RefreshFromEngine(frame)
                return
            end

            if scheduleSecond then
                frame._msufStopTimer2 = true
                ScheduleDelayed(frame._msufStopCB_chanT2, frame._msufStopT2 or CHANNEL_STOP_SECOND_DELAY_MIN)
            else
                frame:SetSucceeded()
            end
        end
    end

    frame._msufStopCB_chanT1 = NewConfirmStopOrSucceed(true)
    frame._msufStopCB_chanT2 = NewConfirmStopOrSucceed(false)
    frame._msufStopCB_failsafe = NewConfirmStopOrSucceed(false)
    frame._msufStopCB_castT1 = NewConfirmStopOrSucceed(false)

    frame._msufStartRetryCB = function()
        frame._msufStartRetryPending = nil
        frame._msufStartRetryTimer = nil
        if not frame or frame.interrupted then return end
        if (frame._msufCastToken or 0) ~= (frame._msufStartRetryToken or 0) then return end

        local state = BuildState(frame)
        if CastStateActive(state) then
            ShowActiveState(frame, state)
        end
    end

    frame._msufInactiveRecheckCB = function()
        frame._msufInactiveRecheckPending = nil
        local token = frame._msufInactiveRecheckToken
        frame._msufInactiveRecheckToken = nil
        if frame._msufHideToken ~= token or not frame.unit then return end
        frame.hideTimer = nil

        local nextState = BuildState(frame)
        if CastStateActive(nextState) then
            ShowActiveState(frame, nextState)
            return
        end

        Runtime.CB_ResetStateOnStop(frame, "STOPPED")
    end

    frame._msufInterruptHideCB = function()
        local token = frame._msufInterruptHideToken
        local deadline = frame._msufInterruptHideDeadline
        if frame._msufHideToken ~= token or not frame.unit then
            frame._msufInterruptHidePending = nil
            frame._msufInterruptHideToken = nil
            frame._msufInterruptHideDeadline = nil
            return
        end

        local now = (type(GetTime) == "function") and GetTime() or 0
        if deadline and deadline > now then
            frame._msufInterruptHidePending = deadline
            ScheduleDelayed(frame._msufInterruptHideCB, deadline - now)
            return
        end

        frame._msufInterruptHidePending = nil
        frame._msufInterruptHideToken = nil
        frame._msufInterruptHideDeadline = nil
        frame.hideTimer = nil
        local nextState = BuildState(frame)
        if CastStateActive(nextState) then
            frame.interrupted = nil
            ShowActiveState(frame, nextState)
            return
        end

        if frame.interrupted then
            frame.interrupted = nil
            if not Fade.Hide(frame) then frame:Hide() end
        end
    end
end

local function AdvanceCastToken(frame)
    frame._msufCastToken = (frame._msufCastToken or 0) + 1
    return frame._msufCastToken
end

local function InvalidateTargetFocusState(frame)
    frame._msufChannelStartAt = nil
    ClearStopExpectation(frame)
    ClearStartRetry(frame)
    AdvanceCastToken(frame)
    frame.interrupted = nil
    frame.MSUF_kickInterruptibleConfirmed = nil
    StoreActiveStateIdentity(frame, nil)
    InvalidateBuildState(frame.unit)
end

local CASTBAR_CONFIG_UNIT_KEYS = {
    player = "player", target = "target", focus = "focus",
    boss = "boss", boss1 = "boss", boss2 = "boss", boss3 = "boss", boss4 = "boss", boss5 = "boss",
    arena = "arena", arena1 = "arena", arena2 = "arena", arena3 = "arena", arena4 = "arena", arena5 = "arena",
}

local function CastbarConfigUnitKey(unit)
    local mapped = CASTBAR_CONFIG_UNIT_KEYS[unit]
    if mapped then return mapped end
    if type(unit) ~= "string" then return unit end
    if unit:match("^boss%d+$") then return "boss" end
    if unit:match("^arena%d+$") then return "arena" end
    return unit
end

local function CastTargetTextEnabled(frame)
    if not (frame and frame.castTargetText) then return false end
    local record = Config.Read(CastbarConfigUnitKey(frame.unit))
    return record ~= nil and record.showTargetName == true
end

local function SetCastTargetText(frame, text)
    local fs = frame and frame.castTargetText
    if not fs then return end
    SetTextIfChanged(fs, text)
end

local function SetCastTargetTextPlainColorIfChanged(fs, red, green, blue)
    if fs._msufCastTargetColorPlain == true
        and fs._msufCastTargetColorR == red
        and fs._msufCastTargetColorG == green
        and fs._msufCastTargetColorB == blue
    then
        return
    end
    fs._msufCastTargetColorPlain = true
    fs._msufCastTargetColorR = red
    fs._msufCastTargetColorG = green
    fs._msufCastTargetColorB = blue
    fs._msufCastTargetClassSequence = false
    fs:SetTextColor(red, green, blue)
end

--- sequenceID and generation (optional) name the cast whose spell target is
--- being coloured: its castBarID-or-generation sequence and the engine
--- generation its START advanced. UnitSpellTargetClass is SecretReturns, so
--- the class colour comes from C_ClassColor.GetClassColor, which builds a new
--- ColorMixin table per call; a cast's spell target does not change, so one
--- cast asks for it once (pushback and interruptibility repaints reuse it).
local function ApplyCastTargetTextColor(frame, classFilename, sequenceID, generation)
    local fs = frame and frame.castTargetText
    if not fs then return end
    -- A per-castbar target-name color is the most specific choice the user can
    -- make, so it wins over the shared custom color and over the class-color
    -- fallback below. Checked here because this path recolors on every cast and
    -- would otherwise overwrite what the castbar font pass applied.
    if frame.unit then
        local r, g, b, custom = GetCastbarDetailTextColor(frame.unit, "TargetName")
        if custom == true then
            SetCastTargetTextPlainColorIfChanged(fs, r, g, b)
            return
        end
    end
    do
        local r, g, b, custom = GetCastbarTargetNameColor()
        if custom == true then
            SetCastTargetTextPlainColorIfChanged(fs, r, g, b)
            return
        end
    end
    if classFilename and type(C_ClassColor_GetClassColor) == "function" then
        if sequenceID ~= nil and fs._msufCastTargetClassSequence == sequenceID
            and fs._msufCastTargetClassGeneration == generation then
            return
        end
        -- UnitSpellTargetClass returns a secret value. Passing it directly to
        -- C_ClassColor is allowed for tainted callers; indexing any Lua table
        -- with it is not.
        local classColor = C_ClassColor_GetClassColor(classFilename)
        if classColor and type(classColor.GetRGB) == "function" then
            -- GetRGB may return secret numbers. SetTextColor explicitly accepts
            -- them, but Lua comparisons do not. Mark the plain cache invalid
            -- and forward the tuple without retaining or inspecting it.
            fs._msufCastTargetColorPlain = false
            fs._msufCastTargetClassSequence = sequenceID ~= nil and sequenceID or false
            fs._msufCastTargetClassGeneration = generation ~= nil and generation or false
            fs:SetTextColor(classColor:GetRGB())
            return
        end
    end
    SetCastTargetTextPlainColorIfChanged(fs, 1, 1, 1)
end
Driver.ApplyCastTargetTextColor = ApplyCastTargetTextColor

local function AdvanceBuildStateGeneration(unit)
    local engine = CastbarEngine()
    if engine and engine.AdvanceGeneration then
        return engine:AdvanceGeneration(unit)
    end
end

local function ResolveCastTargetInfo(state)
    local engine = Engine.GetCastbarEngine()
    return engine:ResolveTargetInfo(state)
end

function Driver.CreateTargetPainter(ResolveCastTargetInfo, CastStateHasSpell)
local function UpdateCastTargetText(frame, state)
    local fs = frame and frame.castTargetText
    if not fs then return end
    if not CastStateHasSpell(state) or not CastTargetTextEnabled(frame) then
        -- The cast is over: the next one asks for its target's class again.
        if fs._msufCastTargetClassSequence then fs._msufCastTargetClassSequence = false end
        SetCastTargetText(frame, "")
        fs:Hide()
        return
    end

    local targetName, targetClass, targetNameAllowed = ResolveCastTargetInfo(state)
    if targetNameAllowed ~= true then
        if fs._msufCastTargetClassSequence then fs._msufCastTargetClassSequence = false end
        SetCastTargetText(frame, "")
        fs:Hide()
        return
    end

    SetCastTargetText(frame, targetName)
    local identity = state.identity
    ApplyCastTargetTextColor(frame, targetClass, state.spellSequenceID, identity and identity.generation)
    fs:Show()
end
return UpdateCastTargetText
end
local UpdateCastTargetText = Driver.CreateTargetPainter(ResolveCastTargetInfo, CastStateHasSpell)

local function RefreshCastTargetText(frame)
    if not (frame and frame.castTargetText) then return end
    if not CastTargetTextEnabled(frame) then
        UpdateCastTargetText(frame, nil)
        return
    end
    if frame._msufRetainedCast then return end
    if frame.unit == "player" then
        Castbars.Player.UpdateTargetText(frame)
    elseif not (frame._msufFadeDriver and frame._msufFadeDriver.cleanup) then
        UpdateCastTargetText(frame, BuildState(frame))
    end
end
Driver.RefreshCastTargetText = RefreshCastTargetText

local function RefreshAllCastTargetTextColors()
    local function RefreshLive(frame)
        if frame and frame.castTargetText then RefreshCastTargetText(frame) end
    end
    local function RefreshPreview(frame)
        if frame and frame.castTargetText then ApplyCastTargetTextColor(frame) end
    end

    RefreshLive(Frames.player)
    RefreshPreview(Frames.playerPreview)
    RefreshLive(Frames.target)
    RefreshLive(Frames.focus)
    RefreshPreview(Frames.targetPreview)
    RefreshPreview(Frames.focusPreview)

    -- Boss, then arena: every slot's live bar and preview (MSUF_CastbarPools.lua).
    local pools = MSUF.Castbars and MSUF.Castbars.Pools
    local forEachFrame = pools and pools.ForEachFrame
    if forEachFrame then forEachFrame(RefreshLive, RefreshPreview) end
end
Driver.RefreshAllCastTargetTextColors = RefreshAllCastTargetTextColors
Publish("MSUF_RefreshAllCastTargetTextColors", Driver.RefreshAllCastTargetTextColors)

local function RefreshTargetFocusChanged(frame)
    if not frame then return false end
    local wasIdle = CastbarAlreadyIdle(frame)
    InvalidateTargetFocusState(frame)
    frame.isNotInterruptible = false
    frame.MSUF_kickInterruptibleConfirmed = nil

    -- Blizzard's live TargetSpellBarMixin resolves UnitCastingInfo and
    -- UnitChannelInfo synchronously on PLAYER_TARGET_CHANGED. Do the same:
    -- retire the old unit first, then build the replacement state in this
    -- event instead of paying for a zero-delay callback on every target swap.
    if not wasIdle then
        StopDriverFrame(frame, "HARDHIDE")
    else
        ClearFrameOnUpdate(frame)
    end

    local state = BuildState(frame)
    if CastStateHasSpell(state) then
        ShowActiveState(frame, state)
        return true
    end

    return false
end

local function ScheduleStopConfirmation(frame, castType)
    if not frame or frame.interrupted then return end

    local token = frame._msufCastToken or 0
    local activeSeq = frame._msufActiveSeq
    ClearStopExpectation(frame)
    EnsureDriverCallbacks(frame)
    frame._msufStopExpToken = token
    frame._msufStopExpSeq = activeSeq

    if castType == "CHANNEL" then
        local queueWindowMS = 0
        if GetCVar then
            queueWindowMS = tonumber(GetCVar("SpellQueueWindow") or "0") or 0
        end
        if queueWindowMS < 0 then
            queueWindowMS = 0
        end

        local stopWindow = (queueWindowMS / 1000) + CHANNEL_STOP_QUEUE_PAD
        if stopWindow < CHANNEL_STOP_WINDOW_MIN then stopWindow = CHANNEL_STOP_WINDOW_MIN end
        if stopWindow > CHANNEL_STOP_WINDOW_MAX then stopWindow = CHANNEL_STOP_WINDOW_MAX end

        local firstDelay = STOP_CONFIRM_FIRST_DELAY
        if firstDelay > stopWindow then
            firstDelay = stopWindow
        end

        local secondDelay = stopWindow - firstDelay
        if secondDelay < CHANNEL_STOP_SECOND_DELAY_MIN then
            secondDelay = CHANNEL_STOP_SECOND_DELAY_MIN
        end

        local failsafeDelay = stopWindow + CHANNEL_STOP_FAILSAFE_PAD
        if failsafeDelay < CHANNEL_STOP_FAILSAFE_MIN then failsafeDelay = CHANNEL_STOP_FAILSAFE_MIN end
        if failsafeDelay > CHANNEL_STOP_FAILSAFE_MAX then failsafeDelay = CHANNEL_STOP_FAILSAFE_MAX end

        frame._msufStopT2 = secondDelay
        frame._msufStopTimer1 = true
        ScheduleDelayed(frame._msufStopCB_chanT1, firstDelay)
        frame._msufStopTimer3 = true
        ScheduleDelayed(frame._msufStopCB_failsafe, failsafeDelay)
        return
    end

    frame._msufStopTimer1 = true
    ScheduleDelayed(frame._msufStopCB_castT1, STOP_CONFIRM_FIRST_DELAY)
    frame._msufStopTimer3 = true
    ScheduleDelayed(frame._msufStopCB_failsafe, STOP_CONFIRM_CAST_FAILSAFE)
end

HandleUnitDeathEvent = function(frame, event)
    if frame.MSUF_castActive ~= true or frame.interrupted
        or (not frame:IsShown() and not ShouldSkipVisualCast(frame)) then return end

    local unit = frame.unit
    local exists, dead, connected
    -- UNIT_HEALTH is the active-boss fast signal. Keep that hot path to the
    -- single authoritative death read; sparse FLAGS/CONNECTION events own the
    -- missing-unit and connection fallbacks.
    if event ~= "UNIT_HEALTH" and unit then
        exists = ToKnownPlainBool(UnitExists(unit))
        if UnitIsConnected then connected = ToKnownPlainBool(UnitIsConnected(unit)) end
    end
    if unit and UnitIsDeadOrGhost then
        dead = ToKnownPlainBool(UnitIsDeadOrGhost(unit))
    end
    if exists == false or dead == true or connected == false then
        StopDriverFrame(frame, "STOPPED")
    end
end

local function NormalizeEventForUnit(frame, event)
    if frame.unit == "player" then
        if event == "UNIT_SPELLCAST_EMPOWER_START" or event == "UNIT_SPELLCAST_EMPOWER_UPDATE" then
            frame.MSUF_wantsEmpower = true
        elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
            frame.MSUF_wantsEmpower = nil
        elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
            frame.MSUF_wantsEmpower = nil
        end
        return event
    end

    frame.MSUF_wantsEmpower = nil
    if event == "UNIT_SPELLCAST_EMPOWER_START" then
        return "UNIT_SPELLCAST_START"
    elseif event == "UNIT_SPELLCAST_EMPOWER_UPDATE" then
        return "UNIT_SPELLCAST_DELAYED"
    elseif event == "UNIT_SPELLCAST_EMPOWER_STOP" then
        return "UNIT_SPELLCAST_STOP"
    end

    return event
end

--- Cold path (an interrupt is a one-shot): builds the "Interrupted by <name>"
--- label from the event's interrupter GUID, mirroring Blizzard's
--- CastingBarMixin:GetInterruptText. Fails open to the plain label whenever the
--- per-unit toggle is off or identity is restricted (secret GUID/name), so a
--- PvP-restricted interrupter can never raise.
function Driver.Castbar_ResolveInterruptLabel(interruptedBy, unit, fallback)
    fallback = fallback or INTERRUPTED
    local issecret = issecretvalue
    if (issecret and issecret(interruptedBy) == true) or interruptedBy == nil then
        return fallback
    end
    local db = Config.Read()
    local configUnit = CastbarConfigUnitKey(unit)
    local unitDB = db and configUnit and db[configUnit] or nil
    if not (unitDB and unitDB.showInterruptSource == true) then
        return fallback
    end
    local nameFromGUID = UnitNameFromGUID
    if type(nameFromGUID) ~= "function" then return fallback end
    local name = nameFromGUID(interruptedBy)
    if (issecret and issecret(name) == true) or type(name) ~= "string" or name == "" then
        return fallback
    end
    local classFromGUID = UnitClassFromGUID
    if type(classFromGUID) == "function" then
        local _, classFilename = classFromGUID(interruptedBy)
        if not (issecret and issecret(classFilename) == true)
            and type(classFilename) == "string" and classFilename ~= "" then
            -- Class color through the secret-safe C API, never a Lua table
            -- keyed by class (castbar_target_name_color contract).
            local getClassColor = C_ClassColor and C_ClassColor.GetClassColor
            local classColor = type(getClassColor) == "function" and getClassColor(classFilename) or nil
            if classColor and classColor.WrapTextInColorCode then
                name = classColor:WrapTextInColorCode(name)
            end
        end
    end
    local fmt = SPELL_INTERRUPTED_BY
    if type(fmt) == "string" and fmt:find("%%s") ~= nil then
        return fmt:format(name)
    end
    return fallback
end

-- Unit spellcast events by kind. Each handler takes (frame, event, eventUnit,
-- interruptedBy, castBarID); the payload positions follow the INTERRUPTED and
-- CHANNEL_STOP events (UnitDocumentation.lua), the others ignore them.

--- A cast, channel or (another unit's) empower started.
local function OnCastStart(frame, event)
    ClearStopExpectation(frame)
    ClearStartRetry(frame)
    AdvanceBuildStateGeneration(frame.unit)
    local token = AdvanceCastToken(frame)
    -- A new cast ends the interrupt feedback hold at once, as in Blizzard's
    -- CastingBarMixin:HandleCastStart; Cast() retires the pending hide.
    frame.interrupted = nil
    frame.isNotInterruptible = false
    frame.MSUF_kickInterruptibleConfirmed = nil
    local style = Config.revision
    local state = RefreshFromEngine(frame, event)
    if event == "UNIT_SPELLCAST_CHANNEL_START" and style == Config.revision and token == frame._msufCastToken
        and frame.MSUF_isChanneled and not frame._msufDurationSnapshotUnsafe then
        frame._msufChannelStartAt = GetTime()
        frame._msufChannelStartStyle = style
    end

    if not CastStateHasSpell(state) and not (state and state.longCastFiltered) then
        EnsureDriverCallbacks(frame)
        frame._msufStartRetryToken = token
        if not frame._msufStartRetryPending then
            frame._msufStartRetryPending = true
            frame._msufStartRetryTimer = true
            ScheduleDelayed(frame._msufStartRetryCB, 0.05)
        end
    end
end

--- Pushback, a channel's new end, an empower stage.
local function OnCastUpdate(frame, event)
    InvalidateBuildState(frame.unit)
    if event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
        and (frame._msufStopTimer1 or frame._msufStopTimer2 or frame._msufStopTimer3) then
        ClearStopExpectation(frame)
        AdvanceCastToken(frame)
    end
    RefreshFromEngine(frame, event)
end

--- STOP, EMPOWER_STOP and FAILED: the stop re-checks decide.
local function OnCastStop(frame)
    frame.MSUF_kickInterruptibleConfirmed = nil
    ScheduleStopConfirmation(frame, "CAST")
end

local function OnChannelStop(frame, _, eventUnit, interruptedBy, castBarID)
    if NamesOtherCastBar(frame, castBarID) then return end
    frame.MSUF_kickInterruptibleConfirmed = nil
    -- A kicked channel ends with its interrupter on CHANNEL_STOP, not with
    -- UNIT_SPELLCAST_INTERRUPTED (CastingBarFrame.lua: complete =
    -- interruptedBy == nil). A secret interrupter is still an interrupter,
    -- so it is tested before the nil comparison.
    local kicked = toPlainIsSecret(interruptedBy) or interruptedBy ~= nil
    if kicked and eventUnit == frame.unit and frame.MSUF_isChanneled == true
        and frame.MSUF_castActive == true and not frame.interrupted then
        ClearStopExpectation(frame)
        frame:SetInterrupted(interruptedBy)
        -- Subscribers (the focus-kick icon) play one interrupt feedback.
        PublishState(frame, nil, "UNIT_SPELLCAST_INTERRUPTED")
        return
    end
    ScheduleStopConfirmation(frame, "CHANNEL")
end

-- A channel may report success immediately after its start. The engine
-- reuses its state table. Keep the old fields on this stack across the read.
local HasSecrets = hasanysecretvalues
local function RefreshChannelSuccess(frame, event)
    local engine = CastbarEngine()
    local old = engine and engine.GetState and engine:GetState(frame.unit)
    if not (old and old.active and old.castType == "CHANNEL" and frame.MSUF_timerDriven
        and frame.MSUF_isChanneled and frame.MSUF_castActive and frame:IsShown()
        and not frame.interrupted and not frame._msufFadeDriver and not Config.fadeEnabled
        and frame._msufChannelStartStyle == Config.revision and not frame._msufDurationSnapshotUnsafe
        and HasSecrets) then return false end
    local id, startMS, endMS = old.castBarID, old.startTimeMS, old.endTimeMS
    local name, text, icon, spell = old.spellName, old.text, old.icon, old.spellId
    local wasLocked, empowered = old.apiNotInterruptibleRaw, old.isEmpowered
    local state = BuildState(frame)
    local duration = state and state.durationObj
    if not (duration and state.active and state.castType == "CHANNEL"
        and state.unit == frame.unit
        and duration.GetRemainingDuration and duration.GetTotalDuration) then return false end
    -- Identity alone cannot validate a native timer snapshot after Assign.
    local remaining, total = duration:GetRemainingDuration(), duration:GetTotalDuration()
    local newID, newStart, newEnd = state.castBarID, state.startTimeMS, state.endTimeMS
    local newName, newText, newIcon, newSpell = state.spellName, state.text, state.icon, state.spellId
    local locked, newEmpowered = state.apiNotInterruptibleRaw, state.isEmpowered
    if HasSecrets(id, startMS, endMS, name, text, icon, spell, wasLocked,
        newID, newStart, newEnd, newName, newText, newIcon, newSpell, locked, remaining, total,
        empowered, newEmpowered) ~= false then return false end
    if empowered or newEmpowered or type(id) ~= "number" or id ~= frame._msufActiveCastBarID or id ~= frame._msufActiveSeq
        or not startMS or not endMS or not name
        or newID ~= id or newStart ~= startMS or newEnd ~= endMS or newName ~= name
        or newText ~= text or newIcon ~= icon or newSpell ~= spell or not remaining or not total
        or remaining ~= frame._msufRemaining or total ~= frame._msufPlainTotal then return false end

    -- Keep the native bar bound to the same mutable timer. A different
    -- incoming object must still update its contents, including its rate.
    local bound = frame.MSUF_durationObj
    if duration ~= bound and (not bound or bound ~= frame._msufStableDurationObj
        or not bound.Assign) then return false end
    if frame.PrepareForCast then frame:PrepareForCast() end
    -- RetainDuration checks the method type and returns the bound object
    -- only on successful reuse. A replacement needs the normal bind path.
    if duration ~= bound and Runtime:RetainDuration(frame, duration) ~= bound then return false end
    -- SetTimerDuration snapshots the timer. Refresh that snapshot even
    -- when only the rate changed between START and SUCCEEDED.
    if not Runtime:ApplyTimer(frame.statusBar, bound, frame._msufStripeReverseFill, true, true) then return false end
    frame._msufLastDurationObj = duration
    frame._msufApiNotInterruptibleRaw = locked
    if locked ~= wasLocked or Utils.Castbar_ShouldUseInterruptUnavailableColor(frame) then
        Utils.CB_ApplyColor(frame, state)
    elseif KickReady.KickReady_RefreshFrame then
        KickReady.KickReady_RefreshFrame(frame, state)
    end
    UpdateCastTargetText(frame, state)
    PublishState(frame, state, event)
    return true
end

local function OnCastSucceeded(frame, event)
    InvalidateBuildState(frame.unit)
    if frame.unit ~= "player" then
        local start = frame._msufChannelStartAt
        if start then
            frame._msufChannelStartAt = nil
            if start == GetTime() and RefreshChannelSuccess(frame, event) then return end
        end
        RefreshFromEngine(frame, event)
        return
    end

    local state = BuildState(frame)
    if CastStateActive(state) then
        ShowActiveState(frame, state)
    end
end

--- INTERRUPTIBLE / NOT_INTERRUPTIBLE: the bar tint and the published state.
local function SetInterruptibility(frame, event, eventUnit, notInterruptible)
    if eventUnit ~= frame.unit then return end
    local skipVisual = ShouldSkipVisualCast(frame)
    local state = frame._msufCastState
    if skipVisual and not (state and state.active == true) then
        local built = BuildState(frame)
        if CastStateActive(built) then
            SyncSuppressedCastState(frame, built, true)
            state = frame._msufCastState or built
        end
    end
    frame.isNotInterruptible = notInterruptible
    frame.MSUF_kickInterruptibleConfirmed = not notInterruptible
    frame._msufApiNotInterruptibleRaw = notInterruptible
    if state then
        state.isNotInterruptible = notInterruptible
        state.apiNotInterruptibleRaw = notInterruptible
    end
    if skipVisual then
        if KickReady.KickReady_RefreshFrame then
            KickReady.KickReady_RefreshFrame(frame, (state and state.active == true) and state or nil)
        end
    elseif frame.UpdateColorForInterruptible then
        Utils.CB_ApplyColor(frame)
    end
    PublishState(frame, state, event)
end

local function OnInterruptible(frame, event, eventUnit) SetInterruptibility(frame, event, eventUnit, false) end
local function OnNotInterruptible(frame, event, eventUnit) SetInterruptibility(frame, event, eventUnit, true) end

local function OnCastInterrupted(frame, event, eventUnit, interruptedBy, castBarID)
    if eventUnit ~= frame.unit or NamesOtherCastBar(frame, castBarID) then return end
    -- A kicked channel may already show its feedback from CHANNEL_STOP.
    if frame.interrupted then return end
    -- Only a cast this bar shows gets feedback (as CHANNEL_STOP above and
    -- CastingBarMixin:HandleInterruptOrSpellFailed: IsShown and casting).
    -- A profession cast hidden by castbarHideTradeSkills never showed it.
    if frame.MSUF_castActive ~= true then return end
    ClearStopExpectation(frame)
    frame.MSUF_kickInterruptibleConfirmed = nil
    frame:SetInterrupted(interruptedBy)
    PublishState(frame, nil, "UNIT_SPELLCAST_INTERRUPTED")
end

local CAST_EVENT_HANDLERS = {
    UNIT_SPELLCAST_START = OnCastStart,
    UNIT_SPELLCAST_CHANNEL_START = OnCastStart,
    UNIT_SPELLCAST_EMPOWER_START = OnCastStart,
    UNIT_SPELLCAST_DELAYED = OnCastUpdate,
    UNIT_SPELLCAST_CHANNEL_UPDATE = OnCastUpdate,
    UNIT_SPELLCAST_EMPOWER_UPDATE = OnCastUpdate,
    UNIT_SPELLCAST_STOP = OnCastStop,
    UNIT_SPELLCAST_EMPOWER_STOP = OnCastStop,
    UNIT_SPELLCAST_FAILED = OnCastStop,
    UNIT_SPELLCAST_CHANNEL_STOP = OnChannelStop,
    UNIT_SPELLCAST_SUCCEEDED = OnCastSucceeded,
    UNIT_SPELLCAST_INTERRUPTIBLE = OnInterruptible,
    UNIT_SPELLCAST_NOT_INTERRUPTIBLE = OnNotInterruptible,
    UNIT_SPELLCAST_INTERRUPTED = OnCastInterrupted,
}

local function HandleDriverEvent(frame, event, eventUnit, _castID, _spellID, interruptedBy, castBarID, empowerCastBarID)
    if frame._msufDriverBackendEnabled ~= true then
        if frame.unit == "target" or frame.unit == "focus" then
            SetDriverEventsRegistered(frame, frame.unit, false)
        end
        StopDriverFrame(frame, "HARDHIDE")
        return
    end

    if (event == "PLAYER_TARGET_CHANGED" and frame.unit == "target")
        or (event == "PLAYER_FOCUS_CHANGED" and frame.unit == "focus") then
        RefreshTargetFocusChanged(frame)
        return
    end

    if event == "UNIT_HEALTH" or event == "UNIT_FLAGS" or event == "UNIT_CONNECTION" then
        HandleUnitDeathEvent(frame, event)
        return
    end

    if event == "UNIT_SPELLCAST_EMPOWER_STOP" then
        local complete = interruptedBy
        interruptedBy, castBarID = castBarID, empowerCastBarID
        if toPlainIsSecret(complete) then
            -- A secret completion uses CHANNEL_STOP's interrupter presence rule.
            complete = not (toPlainIsSecret(interruptedBy) or interruptedBy ~= nil)
        end
        if complete == false then
            OnCastInterrupted(frame, event, eventUnit, interruptedBy, castBarID)
            return
        end
    end
    event = NormalizeEventForUnit(frame, event)
    if event ~= "UNIT_SPELLCAST_SUCCEEDED" then frame._msufChannelStartAt = nil end
    local handler = CAST_EVENT_HANDLERS[event]
    if handler then handler(frame, event, eventUnit, interruptedBy, castBarID) end
end

--- Castbars/MSUF_CastbarFrames.lua (loaded before this file) builds the
--- regions; resolved when a castbar is built, a cold path.
local function BuildCastbarFrameElements(frame)
    return Frames.BuildCastbarFrameElements(frame)
end

--- CreateCastBar build stage 1: the driver frame plus the identity fields the
--- other castbar modules key on (_msufCastbarDriver, _msufBarKey).
local function CreateDriverFrame(frameName, unit)
    local frame = PixelLayoutRegion(CreateFrame("Frame", frameName, UIParent))
    frame:SetClampedToScreen(true)
    frame.unit = unit
    frame._msufCastbarDriver = true
    frame._msufBarKey = unit
    frame.reverseFill = false
    return frame
end

--- CreateCastBar build stage 2: interruptibility tint method.
local function InstallDriverColorMethod(frame)
    -- Target/focus/boss tint. MSUF_PlayerCastbarRuntime.lua has a same-named
    -- player-only routine that also honours the player color override and the
    -- nameplate-derived interruptibility; the two are intentionally separate.
    -- hot path: kept whole (perf rule)
    function frame:UpdateColorForInterruptible()
        if not (self and self.statusBar and self.statusBar.SetStatusBarColor) then
            return
        end

        local forcedNotInterruptible = self.isNotInterruptible == true
        local castR, castG, castB, nonR, nonG, nonB = Utils.ResolveCastbarColors(self.unit)
        local rawApiNotInterruptible = self._msufApiNotInterruptibleRaw
        if forcedNotInterruptible then
            rawApiNotInterruptible = true
        end

        local unavailableR, unavailableG, unavailableB, unavailableA, interruptReadyBool, useUnavailableColor =
            GetInterruptUnavailableTintArgs(self)

        ApplyNonInterruptibleTint(
            self,
            rawApiNotInterruptible,
            nonR,
            nonG,
            nonB,
            1,
            castR,
            castG,
            castB,
            1,
            forcedNotInterruptible,
            unavailableR,
            unavailableG,
            unavailableB,
            unavailableA,
            interruptReadyBool,
            useUnavailableColor
        )
    end
end

--- CreateCastBar build stage 3: unit spellcast event script. HandleDriverEvent
--- is a direct upvalue of this stage (boss_castbar_lifecycle_smoke reaches the
--- real handler through it).
local function WireDriverEventScript(frame)
    frame:SetScript("OnEvent", HandleDriverEvent)
end

--- frame:Cast stage 1: the state to show (a missing, empty or other unit's
--- state is read again), the frame's view of that cast (its NeverSecret
--- castBarID and the raw interruptibility) and the cast's duration object: a
--- re-read of the same cast (same sequence) may come without one, the frame
--- keeps it per sequence. Returns state, hasSpell, durationObj.
ResolveCastState = function(frame, state)
    local hasSpell = CastStateHasSpell(state)
    if not (hasSpell and state.unit == frame.unit) then
        state = BuildState(frame)
        hasSpell = CastStateHasSpell(state)
    end
    if hasSpell then FillEmpoweredLikeCast(state) end
    local stateActive = CastStateActive(state)
    local castBarID = stateActive and state.castBarID or nil
    frame._msufActiveCastBarID = (type(castBarID) == "number" and not toPlainIsSecret(castBarID))
        and castBarID or nil

    if state ~= nil then
        frame._msufApiNotInterruptibleRaw = state.apiNotInterruptibleRaw
    else
        frame._msufApiNotInterruptibleRaw = nil
    end

    local durationObj = (state and state.durationObj ~= nil) and state.durationObj or nil
    if durationObj == nil and stateActive then
        local sequenceID = state.spellSequenceID
        if type(sequenceID) == "number"
            and frame._msufLastDurationSeq == sequenceID
            and frame._msufLastDurationObj ~= nil then
            durationObj = frame._msufLastDurationObj
            state.durationObj = durationObj
        end
    end

    if stateActive and durationObj ~= nil then
        local sequenceID = state.spellSequenceID
        if type(sequenceID) == "number" then
            frame._msufLastDurationSeq = sequenceID
            frame._msufLastDurationObj = durationObj
        end
    elseif not stateActive then
        frame._msufApiNotInterruptibleRaw = nil
        frame._msufLastDurationSeq = nil
        frame._msufLastDurationObj = nil
    end
    return state, hasSpell, durationObj
end

--- frame:Cast stage 2: show the active cast (native duration or the plain
--- end-time fallback, which the caller already applied).
local function ShowActiveCast(frame, state, durationObj, isChannel, spellName, label, icon)
    if frame.PrepareForCast then frame:PrepareForCast() end
    SetCastLifecycleActive(frame, true)
    if durationObj then
        state.durationObj = durationObj
        state.text = label or spellName
        state.icon = icon
        Runtime.Castbar_ApplyActiveDuration(frame, state, ACTIVE_DURATION_OPTIONS)
    end

    -- ApplyActive already resolved and installed reverse fill for the
    -- native-duration path. Only the legacy fallback still needs the
    -- global resolver.
    local reverseFill
    if durationObj then reverseFill = frame._msufStripeReverseFill end
    if reverseFill == nil then
        reverseFill = Utils.GetReverseFillSafe(frame, isChannel)
    end
    reverseFill = reverseFill == true
    frame._msufStripeReverseFill = reverseFill

    if frame.UpdateColorForInterruptible then
        -- ApplyColor owns the single KickReady refresh; pass the state
        -- through so the decorator does not have to infer it again.
        Utils.CB_ApplyColor(frame, state)
    end
    if Config.fadeEnabled or frame._msufFadeDriver then Fade.Show(frame) else frame:Show() end
    frame.MSUF_castActive = true
    if Manager.RegisterCastbar then
        Manager.RegisterCastbar(frame)
    end
    if frame.timeText
        and frame._msufNativeTimeBound ~= true
        and frame._msufCastTimeEnabled ~= false
    then
        Driver.UpdateCastTimeText_FromStatusBar(frame)
        -- This initial paint bypasses the manager's countdown cache.
        frame._msufLastTimeDecimal = nil
    end
    UpdateCastTargetText(frame, state)

    if frame.unit ~= "player" then
        frame._msufZeroCount = nil
        ClearFrameOnUpdate(frame)
    end
end

--- frame:Cast stage 2, nothing to show: end the cast's lifecycle and confirm
--- the idle state on the next frame (a follow-up cast may not be visible yet).
local function ShowNoCast(frame)
    SetCastLifecycleActive(frame, false)
    ClearFrameOnUpdate(frame)
    frame.MSUF_castActive = false
    frame.MSUF_kickInterruptibleConfirmed = nil
    if not Config.fadeEnabled then UpdateCastTargetText(frame, nil) end
    if KickReady.KickReady_RefreshFrame then KickReady.KickReady_RefreshFrame(frame, nil) end

    if frame.hideTimer then
        frame._msufHideToken = (frame._msufHideToken or 0) + 1
    end
    frame.hideTimer = true
    frame._msufHideToken = (frame._msufHideToken or 0) + 1
    EnsureDriverCallbacks(frame)
    frame._msufInactiveRecheckToken = frame._msufHideToken
    if not frame._msufInactiveRecheckPending then
        frame._msufInactiveRecheckPending = true
        RunNextFrame(frame._msufInactiveRecheckCB)
    end
end

--- CreateCastBar build stage 4: cast lifecycle methods.
local function InstallDriverCastMethods(frame)
    function frame:Cast(state)
        -- The timer resets below touch only their own plain fields, so the
        -- resolve stage may take the duration bookkeeping ahead of them.
        local hasSpell, durationObj
        state, hasSpell, durationObj = ResolveCastState(self, state)

        local spellName, label, icon
        local isChannel = false
        if hasSpell then
            if self._msufFadeDriver then Fade.Begin(self) end
            spellName = state.spellName
            label = state.text or state.spellName
            icon = state.icon
            isChannel = state.castType == "CHANNEL"
        end

        if self.hideTimer then
            self._msufHideToken = (self._msufHideToken or 0) + 1
            self.hideTimer = nil
        end
        if self.succeededTimer then
            self.succeededTimer = nil
        end

        if self.isEmpower then
            ClearEmpowerState(self)
        end

        if spellName and (durationObj or ApplyFallbackActiveDuration(self, state, isChannel)) then
            ShowActiveCast(self, state, durationObj, isChannel, spellName, label, icon)
        elseif state and state.filterReason then
            StopDriverFrame(self, "HARDHIDE", true)
            if KickReady.KickReady_RefreshFrame then KickReady.KickReady_RefreshFrame(self, nil) end
        else
            ShowNoCast(self)
        end
    end

    function frame:SetInterrupted(interruptedBy)
        ClearFrameOnUpdate(self)
        self._msufHideToken = (self._msufHideToken or 0) + 1
        self._msufInactiveRecheckToken = nil
        self._msufInterruptHideToken = nil
        self._msufInterruptHideDeadline = nil
        Runtime.CB_ResetStateOnStop(self, "INTERRUPTED")
        self.interrupted = true
        self._msufApiNotInterruptibleRaw = nil
        self.MSUF_castActive = false
        self.MSUF_kickInterruptibleConfirmed = nil
        if KickReady.KickReady_RefreshFrame then KickReady.KickReady_RefreshFrame(self, nil) end
        if ShouldSkipVisualCast(self) then
            SetCastLifecycleActive(self, false)
            self.interrupted = nil
            self.MSUF_isChanneled = false
            self.MSUF_durationObj = nil
            self._msufActiveCastBarID = nil
            if self._msufCastState then
                self._msufCastState.active = false
                self._msufCastState.durationObj = nil
            end
            self:Hide()
            return
        end
        local configUnit = CastbarConfigUnitKey(self.unit)
        local unitDB = (configUnit and Config.Read()[configUnit]) or nil
        if unitDB and unitDB.showInterrupt == false then
            self.interrupted = nil
            if self.castText and Utils.CB_ApplyTexts then
                Utils.CB_ApplyTexts(self, nil, "", nil)
            end
            if self.timeText and Utils.CB_ApplyTexts then
                Utils.CB_ApplyTexts(self, nil, nil, "")
            end
            self:Hide()
            return
        end

        local reverseFill = Utils.GetReverseFillSafe(self, false)
        local interruptLabel = Driver.Castbar_ResolveInterruptLabel(interruptedBy, self.unit, INTERRUPTED)
        ApplyInterruptValues(castbarRuntime, self, 1, reverseFill, interruptLabel)
        local feedbackDuration = GetInterruptFeedbackDuration()

        if self._msufCastState then
            local now = (type(GetTime) == "function") and GetTime() or 0
            local castState = self._msufCastState
            castState.unit = self.unit
            castState.key = self._msufBarKey or self.unit
            castState.active = false
            castState.phase = "INTERRUPT"
            castState.durationObj = nil
            castState.holdUntil = now + feedbackDuration
        end

        self.hideTimer = true
        self._msufHideToken = (self._msufHideToken or 0) + 1
        EnsureDriverCallbacks(self)
        self._msufInterruptHideToken = self._msufHideToken
        local deadline = ((type(GetTime) == "function") and GetTime() or 0) + feedbackDuration
        self._msufInterruptHideDeadline = deadline
        -- Pending is the scheduled wake time, which can precede an extended hold.
        local pending = self._msufInterruptHidePending
        if not pending or deadline < pending then
            self._msufInterruptHidePending = deadline
            ScheduleDelayed(self._msufInterruptHideCB, feedbackDuration)
        end
    end

    function frame:SetSucceeded()
        if self.interrupted then return end

        -- The earliest confirmation wins. Retire the remaining native signal
        -- keys so the later failsafe cannot rebuild the same idle state.
        ClearStopExpectation(self)
        ClearFrameOnUpdate(self)
        Runtime.CB_ResetStateOnStop(self, "SUCCEEDED")
        PublishState(self, nil, "SUCCEEDED")
    end
end

--- CreateCastBar build stage 5: event registration, unit-frame anchor, bar
--- regions, native prewarm; the frame starts hidden.
local function FinishDriverFrame(frame, unit)
    SetDriverEventsRegistered(frame, unit, true)
    AnchorDriverFrameToUnitFrame(frame, unit)
    BuildCastbarFrameElements(frame)
    ClearFrameOnUpdate(frame)
    -- Resolve the shared ColorObjects while this hidden frame is constructed;
    -- otherwise their first CreateColor calls land in the first active cast.
    if frame.UpdateColorForInterruptible then
        frame:UpdateColorForInterruptible()
    end
    local runtime = MSUF.MSUF_CastbarRuntime or Castbars.Runtime
    if runtime and runtime.PrewarmNativeTimeText then
        runtime:PrewarmNativeTimeText(frame)
    end
    frame:Hide()
end

--- CreateCastBar build stage 6: legacy per-unit global handles.
local function ExportDriverFrame(frame, unit)
    if unit == "target" then
        Frames.Register("target", nil, frame)
    elseif unit == "focus" then
        Frames.Register("focus", nil, frame)
    elseif unit == "player" then
        Frames.Register("player", nil, frame)
    end
end

--- Cold path: builds one target/focus/boss driver frame. The stages run in the
--- historical order; all _msuf* fields keep their names.
local function CreateCastBar(frameName, unit)
    local frame = CreateDriverFrame(frameName, unit)
    InstallDriverColorMethod(frame)
    WireDriverEventScript(frame)
    InstallDriverCastMethods(frame)
    FinishDriverFrame(frame, unit)
    ExportDriverFrame(frame, unit)
    return frame
end

local function EnsureDriverUnit(unit)
    if not IsCastbarEnabledForUnit(unit) then
        return nil
    end

    if unit == "target" then
        local frame = Frames.target
        if frame and frame._msufCastbarDriver == true then
            return frame
        end
        return CreateCastBar("MSUF_TargetCastBar", "target")
    elseif unit == "focus" then
        local frame = Frames.focus
        if frame and frame._msufCastbarDriver == true then
            return frame
        end
        return CreateCastBar("MSUF_FocusCastBar", "focus")
    end

    return nil
end

local function CancelTimerField(frame, key)
    if not frame then return end

    if key == "hideTimer" then
        frame._msufHideToken = (frame._msufHideToken or 0) + 1
    elseif key == "_msufStartRetryTimer" then
        frame._msufStartRetryToken = -1
    elseif key == "_msufStopTimer1" or key == "_msufStopTimer2" or key == "_msufStopTimer3" then
        frame._msufStopExpToken = -1
    end

    frame[key] = nil
end

local function HardHideDriverFrame(frame)
    if not frame then return end

    ClearFrameOnUpdate(frame)
    CancelTimerField(frame, "hideTimer")
    CancelTimerField(frame, "_msufStopTimer1")
    CancelTimerField(frame, "_msufStopTimer2")
    CancelTimerField(frame, "_msufStopTimer3")
    CancelTimerField(frame, "_msufStartRetryTimer")
    frame._msufStartRetryPending = nil
    frame.MSUF_castActive = false
    frame.interrupted = nil
    frame.MSUF_kickInterruptibleConfirmed = nil

    if Runtime.CB_ResetStateOnStop then
        Runtime.CB_ResetStateOnStop(frame, "HARDHIDE")
    elseif frame.Hide then
        frame:Hide()
    end

    if Manager.UnregisterCastbar then
        Manager.UnregisterCastbar(frame)
    end
end

local function GetExistingDriverFrame(unit)
    if unit == "target" then
        local frame = Frames.target
        if frame and frame._msufCastbarDriver == true then return frame end
    elseif unit == "focus" then
        local frame = Frames.focus
        if frame and frame._msufCastbarDriver == true then return frame end
    end
    return nil
end

local function ApplyDriverBackendState(unit)
    if unit ~= "target" and unit ~= "focus" then
        return nil
    end

    local enabled = IsCastbarEnabledForUnit(unit)
    local frame = GetExistingDriverFrame(unit)
    if enabled then
        local wasRegistered = frame and frame._msufDriverEventsRegistered == true
        frame = frame or EnsureDriverUnit(unit)
        if frame then
            SetDriverEventsRegistered(frame, unit, true)
            if not wasRegistered then
                RefreshTargetFocusChanged(frame)
            end
        end
        return frame
    end

    if frame then
        SetDriverEventsRegistered(frame, unit, false)
        HardHideDriverFrame(frame)
    end

    return nil
end

--- Login re-anchor and visual pass per unit. Castbars/MSUF_Castbars_Core.lua
--- loads before this file in every TOC and owns MSUF_ApplyCastbarUnitAndSync,
--- so its old per-function fallbacks never ran; resolved at login (cold path).
local function MSUF_CastbarDriver_OnLogin()
    local any = Bridge.AreAnyCastbarsEnabled
    if not any() then return end
    ApplyDriverBackendState("target")
    ApplyDriverBackendState("focus")
    -- Castbars/MSUF_Castbars_Core.lua loads before this file.
    local applyUnit = Core.ApplyCastbarUnitAndSync
    applyUnit("target", true)
    applyUnit("focus", true)
    applyUnit("player", true)
    if Core.UpdateCastbarTextures then Core.UpdateCastbarTextures(true) end
end

local function MSUF_CastbarDriver_OnEnteringWorld()
    local any = Bridge.AreAnyCastbarsEnabled
    if not any() then return end
    ApplyDriverBackendState("target")
    ApplyDriverBackendState("focus")

    Require("MSUF_EventBus_Unregister", FILE)("PLAYER_ENTERING_WORLD", "MSUF_CASTBAR_DRIVER_WORLD")
end

--- atLoad: the file-load registration. The client loads the SavedVariables
--- after every file ran, so no profile is read then (it answered the defaults,
--- castbars on); both handlers ask the saved profile themselves when they run.
local function SyncCastbarDriverLifecycle(runNow, atLoad)
    local register, unregister = Require("MSUF_EventBus_Register", FILE), Require("MSUF_EventBus_Unregister", FILE)
    unregister("PLAYER_LOGIN", "MSUF_CASTBAR_DRIVER_LOGIN")
    unregister("PLAYER_ENTERING_WORLD", "MSUF_CASTBAR_DRIVER_WORLD")
    if atLoad ~= true and not Bridge.AreAnyCastbarsEnabled() then return false end
    register("PLAYER_LOGIN", "MSUF_CASTBAR_DRIVER_LOGIN", MSUF_CastbarDriver_OnLogin, nil, true)
    register("PLAYER_ENTERING_WORLD", "MSUF_CASTBAR_DRIVER_WORLD", MSUF_CastbarDriver_OnEnteringWorld)
    if runNow == true then MSUF_CastbarDriver_OnLogin() end
    return true
end
SyncCastbarDriverLifecycle(false, true)

Driver.UpdateCastTimeText_FromStatusBar = MSUF_UpdateCastTimeText_FromStatusBar
Driver.CreateCastBar = CreateCastBar
Driver.CastbarDriver_ApplyBackendState = ApplyDriverBackendState
Driver.CastbarDriver_SyncLifecycle = SyncCastbarDriverLifecycle
