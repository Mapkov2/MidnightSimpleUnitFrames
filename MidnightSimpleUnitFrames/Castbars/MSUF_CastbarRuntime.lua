--- Runtime applies normalized state; Engine/Driver own API reads, Frames construction.
--- Reused timer/binding flags clear to false to avoid per-cast table regrowth.
--- Full field ownership and teardown contract: Castbars/README.md.

local _, ns = ...
local Castbars = ns.Require("MSUF", "Castbars/MSUF_CastbarRuntime.lua").Castbars
local Config = Castbars.Config
local Fade = Castbars.Style.Fade
local Driver = Castbars.Driver
local Engine = Castbars.Engine
local Manager = Castbars.Manager
local PublicAPI = Castbars.PublicAPI
local Runtime = Castbars.Runtime
local Utils = Castbars.Utils

local Publish = PublicAPI.Publish
-- Kernel/MSUF_Scheduler.lua loads first in every TOC. Its keyed deadlines
-- allocate nothing after a key's first use; a C_Timer handle per cast did.
local Scheduler = ns.Scheduler

ns.MSUF_CastbarRuntime = Runtime
ns.Castbars = ns.Castbars or {}
ns.Castbars.Runtime = Runtime
Castbars.Runtime = Runtime

-- File-level aliases for the per-cast/per-tick paths. GetTime,
-- C_Timer and issecretvalue deliberately stay late-bound in
-- this file: the hotpath harness re-stubs them per scenario after load.
local type = type
local tostring = tostring
local pairs = pairs
local math_abs = math.abs
local C_DurationUtil = C_DurationUtil
local taggedBarValues = ns.Client.TaggedSecrets
-- The unit-frame alpha element loads before every castbar file.
local ApplyCastbarRangeAlpha = ns.Require("MSUF_UF_ApplyCastbarRangeAlpha", "Castbars/MSUF_CastbarRuntime.lua")
-- Utils precedes Runtime on every client; fail at load if this contract breaks.
local function RequireUtilsFunction(name)
    local provider = ns.Require(name, "Castbars/MSUF_CastbarRuntime.lua", Utils)
    assert(type(provider) == "function", "Castbars/MSUF_CastbarRuntime.lua requires Utils." .. name)
    return provider
end
local ResolvePushbackMS = RequireUtilsFunction("Castbar_ResolvePushbackMS")
local ApplyTexts = RequireUtilsFunction("CB_ApplyTexts")
local CountsDown = RequireUtilsFunction("GetCastbarCountsDown")

local StatusBarInterpolation = Enum and Enum.StatusBarInterpolation
local StatusBarTimerDirection = Enum and Enum.StatusBarTimerDirection

local INTERPOLATION_IMMEDIATE = (
    type(StatusBarInterpolation) == "table"
    and type(StatusBarInterpolation.Immediate) == "number"
) and StatusBarInterpolation.Immediate or nil

local TIMER_DIRECTION_ELAPSED = (
    type(StatusBarTimerDirection) == "table"
    and type(StatusBarTimerDirection.ElapsedTime) == "number"
) and StatusBarTimerDirection.ElapsedTime or nil

local TIMER_DIRECTION_REMAINING = (
    type(StatusBarTimerDirection) == "table"
    and type(StatusBarTimerDirection.RemainingTime) == "number"
) and StatusBarTimerDirection.RemainingTime or nil

local REASON_SUCCEEDED = "SUCCEEDED"
local REASON_FAILED = "FAILED"
local REASON_INTERRUPTED = "INTERRUPTED"
local REASON_STOPPED = "STOPPED"
local REASON_HARDHIDE = "HARDHIDE"

local EMPTY_OPTIONS = {}
local STOP_TIMERS = { "hideTimer", "succeededTimer" }

-- A castbar only belongs in the Lua manager while at least one of these jobs
-- still has to be performed by Lua.  The mask is compiled when a cast starts
-- (and when the cold settings revision changes), never in the update loop.
local WORK_TIME_TEXT = 1
local WORK_GLOW = 2
local WORK_CHANNEL = 4
local WORK_EMPOWER = 8
local WORK_DURATION_FALLBACK = 16
local WORK_UNIT_FAILSAFE = 32

Runtime.WorkMask = Runtime.WorkMask or {
    TIME_TEXT = WORK_TIME_TEXT,
    GLOW = WORK_GLOW,
    CHANNEL = WORK_CHANNEL,
    EMPOWER = WORK_EMPOWER,
    DURATION_FALLBACK = WORK_DURATION_FALLBACK,
    UNIT_FAILSAFE = WORK_UNIT_FAILSAFE,
}

Runtime.Phase = Runtime.Phase or {
    IDLE = "IDLE",
    CAST = "CAST",
    CHANNEL = "CHANNEL",
    EMPOWER = "EMPOWER",
    INTERRUPT_HOLD = "INTERRUPT_HOLD",
    HIDDEN = "HIDDEN",
}

function Runtime:SetPhase(frame, phase)
    if not frame then return end
    frame._msufCastPhase = phase
    local state = frame._msufCastState
    if state then state.phase = phase end
end

local activeDurationFrames = Runtime._activeDurationFrames
if not activeDurationFrames then
    activeDurationFrames = setmetatable({}, { __mode = "k" })
    Runtime._activeDurationFrames = activeDurationFrames
end

--- Drops the Lua text diff cache of a FontString the native binding writes.
--- Assigning nil to a key the table does not hold creates the key, so a
--- cache that is already empty is left alone.
local function InvalidateTextCache(fontString)
    if fontString and fontString._msufLastText ~= nil then fontString._msufLastText = nil end
end

-- MSUF_CastbarUtils.lua loads first and owns the shared OnUpdate teardown;
-- harnesses that load this file standalone load Utils first.
local DisableFrameOnUpdate = Utils.Castbar_DisableFrameOnUpdate

local function HideAfterManagerUnregister(frame, managerUnregistered)
    if not (frame and frame.Hide) then return end
    if managerUnregistered ~= true then
        frame:Hide()
        return
    end

    -- CastbarManager's OnHide hook normally unregisters the frame. Stop has
    -- already done that synchronously, so guard only this Hide notification and
    -- restore any outer re-entrancy state immediately afterwards.
    local unregisterGuard = frame._msufInUnregister
    frame._msufInUnregister = true
    frame:Hide()
    frame._msufInUnregister = unregisterGuard
end

local function CancelTimerHandle(timer)
    local timerType = type(timer)
    if timerType ~= "table" and timerType ~= "userdata" then
        return
    end

    local cancel = timer.Cancel
    if type(cancel) == "function" then
        cancel(timer)
    end
end

local function DurationHasSecretValues(durationObj)
    local hasSecretValues = durationObj and durationObj.HasSecretValues
    if type(hasSecretValues) ~= "function" then
        return false
    end

    -- HasSecretValues is ReturnsNeverSecret in the API contract (verified on
    -- 12.0.7 and 12.1 PTR docs); it is the sanctioned no-throw probe.
    return hasSecretValues(durationObj) == true
end

--- MSUF_CastbarUtils.lua loads first and owns the shared scalar unwrapper
--- (secret/nan/inf -> nil, wrappers unwrapped). Harnesses that load Runtime
--- standalone load Utils first.
local PlainNumber = Utils.Castbar_PlainNumber
-- The same file owns the fill direction, the status-bar colour write, the
-- interrupt shake and the empower teardown.
local GetCastbarReverseFillForFrame = RequireUtilsFunction("GetCastbarReverseFillForFrame")
local SetStatusBarColorIfChanged = Utils.SetStatusBarColorIfChanged
local PlayCastbarShake = Utils.PlayCastbarShake
local ClearEmpowerState = Utils.ClearEmpowerState

--- The castbar manager (Castbars/MSUF_Castbars.lua) and the driver's time
--- text load after this file, before any cast: resolved on first use.
local FILE = "Castbars/MSUF_CastbarRuntime.lua"
local RegisterCastbar, UpdateCastTimeText
local function Register(frame)
    RegisterCastbar = RegisterCastbar or Manager.RegisterCastbar
    return RegisterCastbar(frame)
end

local nativeTextFormats
local nativeTextFormatsUnavailable
local remainingTimeFormatter

local function BuildNativeTextFormats(allowRetry)
    if nativeTextFormats then return nativeTextFormats end
    if nativeTextFormatsUnavailable then return nil end

    local durationUtil = C_DurationUtil
    local stringUtil = C_StringUtil
    local durationProperties = Enum and Enum.DurationTextBindingProperty
    local rounding = Enum and Enum.NumericRuleFormatRounding
    local createFormatter = stringUtil and stringUtil.CreateNumericRuleFormatter
    if type(durationUtil) ~= "table"
        or type(durationUtil.CreateDurationTextBinding) ~= "function"
        or type(createFormatter) ~= "function"
        or type(durationProperties) ~= "table"
        or type(rounding) ~= "table"
    then
        if allowRetry ~= true then nativeTextFormatsUnavailable = true end
        return nil
    end

    local plainRule = { threshold = 0, step = 0.1, rounding = rounding.Nearest, format = "%.1f" }
    -- Fixed, ascending, docs-valid breakpoints: the 12.1 contract has no
    -- rejection path for this input, so the calls are direct. API absence on
    -- older clients is handled by the type guards above.
    local formatter = createFormatter()
    if not formatter or type(formatter.SetBreakpoints) ~= "function" then
        if allowRetry ~= true then nativeTextFormatsUnavailable = true end
        return nil
    end

    formatter:SetBreakpoints({ plainRule })
    local time = ns.MSUF_Util
    remainingTimeFormatter = createFormatter()
    remainingTimeFormatter:SetBreakpoints({
        plainRule,
        -- Breakpoints are inclusive. Offset by less than one millisecond so the boundary still counts down.
        { threshold = time.CastbarRemainingTimeLimit + 0.0001, format = time.CastbarLongRemainingText },
    })

    local remaining = { property = durationProperties.RemainingDuration, formatter = remainingTimeFormatter }
    local elapsed = { property = durationProperties.ElapsedDuration, formatter = formatter }
    local total = { property = durationProperties.TotalDuration, formatter = formatter }

    nativeTextFormats = {
        CURRENT = { "{}", { remaining } },
        -- Batches can legitimately exceed the individual cast time cap.
        CRAFT = { "~{}", { { property = durationProperties.RemainingDuration, formatter = formatter } } },
        CURRENT_MAX = { "{} / {}", { remaining, total } },
        ELAPSED = { "{}", { elapsed } },
        MAX_CURRENT = { "{} / {}", { total, remaining } },
        ELAPSED_MAX = { "{} / {}", { elapsed, total } },
        MAX_ELAPSED = { "{} / {}", { total, elapsed } },
    }
    return nativeTextFormats
end

function Runtime:GetRemainingTimeFormatter()
    if not nativeTextFormats then BuildNativeTextFormats() end
    return remainingTimeFormatter
end

local function DisableNativeTimeText(frame)
    if not frame then return end

    -- The common stop/prepare paths can converge on this helper several times.
    -- Once the binding is known disabled, avoid repeated C-method calls and
    -- repeated Lua text-cache invalidation.
    if frame._msufNativeTimeBound ~= true then
        return
    end

    -- Per the 12.1 contract Disable/SetEnabled cannot reject; the old
    -- rejection-retry bookkeeping is gone.
    local binding = frame._msufDurationTextBinding
    if binding then
        if type(binding.Disable) == "function" then
            binding:Disable()
        elseif type(binding.SetEnabled) == "function" then
            binding:SetEnabled(false)
        end
    end
    -- DurationTextBinding mutates the FontString behind MSUF's Lua-side diff
    -- cache. Invalidate that cache so the next Lua clear/update cannot be skipped
    -- against a stale pre-binding value.
    InvalidateTextCache(frame.timeText)
    -- false, not nil: the flag flips every cast, and a key cleared to nil is
    -- re-inserted (a table regrowth once the collector saw it) on the next.
    frame._msufNativeTimeBound = false
end

-- Build the immutable formatter graph and the frame-local binding while the
-- castbar itself is being prepared. A duration is deliberately not attached
-- here: Blizzard configures DurationTextBinding objects before the live aura
-- duration as well, and the binding remains idle until ApplyNativeTimeText
-- supplies a duration and enables it. This keeps formatter/binding creation
-- out of the first active target-cast event without adding idle updates.
local function PrepareNativeTimeText(frame, format, allowRetry)
    if not (frame and frame.timeText) then return false end

    local formats = BuildNativeTextFormats(allowRetry)
    local formatSpec = formats and formats[format]
    if not formatSpec then
        frame._msufNativeTextUnsafe = true
        return false
    end

    local binding = frame._msufDurationTextBinding
    if not binding then
        local createBinding = C_DurationUtil and C_DurationUtil.CreateDurationTextBinding
        if type(createBinding) ~= "function" then return false end

        binding = createBinding()
        if not binding then
            frame._msufNativeTextUnsafe = true
            return false
        end
        frame._msufDurationTextBinding = binding
    end

    -- Direct configuration per the 12.1 contract (all args
    -- AllowedWhenUntainted, no documented rejection). _msufNativeTextUnsafe now
    -- means exactly one thing: this client's binding lacks a required method,
    -- so the frame stays on the legacy Lua time text (the 120007 surface).
    if frame._msufDurationTextConfigured ~= true then
        if type(binding.SetFontString) ~= "function"
            or type(binding.SetUpdateInterval) ~= "function"
        then
            frame._msufNativeTextUnsafe = true
            return false
        end
        binding:SetFontString(frame.timeText)
        binding:SetUpdateInterval(0.10)
        frame._msufDurationTextConfigured = true
    end

    if frame._msufDurationTextFormat ~= format then
        if type(binding.SetTextFormat) ~= "function" then
            frame._msufNativeTextUnsafe = true
            return false
        end
        binding:SetTextFormat(formatSpec[1], formatSpec[2])
        frame._msufDurationTextFormat = format
    end

    frame._msufNativeTextUnsafe = false
    return true, binding
end

local function PrepareStableDuration(frame)
    if not frame or frame._msufStableDurationObj then return true end

    local createDuration = C_DurationUtil and C_DurationUtil.CreateDuration
    if type(createDuration) ~= "function" then return false end

    local durationObj = createDuration()
    if not durationObj or type(durationObj.Assign) ~= "function" then
        return false
    end

    frame._msufStableDurationObj = durationObj
    return true
end

--- Keep one duration container per frame. Blizzard's native statusbar and text
--- binding remain attached to that object while Assign updates its contents.
--- Clients without CreateDuration/Copy/Assign retain the direct-object fallback.
local function StableDuration(frame, incoming)
    if not (frame and incoming) then return incoming end

    local stable = frame._msufStableDurationObj
    if stable == incoming then
        frame._msufLastIncomingDuration = incoming
        return stable
    end

    if stable then
        if type(stable.Assign) == "function" then
            stable:Assign(incoming)
            frame._msufLastIncomingDuration = incoming
            return stable
        end
        stable = nil
    end

    if not stable and type(incoming.Copy) == "function" then
        stable = incoming:Copy()
    end

    stable = stable or incoming
    frame._msufStableDurationObj = stable
    frame._msufLastIncomingDuration = incoming
    return stable
end

function Runtime:RetainDuration(frame, incoming)
    return StableDuration(frame, incoming)
end

local function ApplyNativeTimeText(frame, durationObj, format)
    if not (frame and frame.timeText and durationObj) then return false end

    local previousFormat = frame._msufDurationTextFormat
    local prepared, binding = PrepareNativeTimeText(frame, format)
    if not prepared then return false end
    local formatChanged = previousFormat ~= format

    local durationChanged = frame._msufDurationTextDuration ~= durationObj
    if durationChanged then
        if type(binding.SetDuration) ~= "function" then
            frame._msufNativeTextUnsafe = true
            return false
        end
        binding:SetDuration(durationObj)
        frame._msufDurationTextDuration = durationObj
    end

    local wasBound = frame._msufNativeTimeBound == true
    if not wasBound then
        if type(binding.SetEnabled) ~= "function" then
            frame._msufNativeTextUnsafe = true
            return false
        end
        binding:SetEnabled(true)
    end

    if (durationChanged or formatChanged or not wasBound)
        and type(binding.UpdateFontString) == "function" then
        binding:UpdateFontString()
    end
    InvalidateTextCache(frame.timeText)
    frame._msufNativeTimeBound = true
    frame._msufNativeTextUnsafe = false
    return true
end

-- Shared by detached cast-time consumers such as the focus-kick icon.  Keep
-- formatter/binding construction here so every cast-time surface uses one
-- native implementation and one failure policy.
function Runtime:BindNativeTimeText(frame, durationObj, format)
    return ApplyNativeTimeText(frame, durationObj, format or "CURRENT")
end

function Runtime:PrewarmNativeTimeText(frame, format)
    if not frame then return false end
    -- Frame construction is outside the first-cast event. Prepare the mutable
    -- duration container here so the hot path can Assign instead of Copy.
    PrepareStableDuration(frame)
    if not frame.timeText then return false end
    local enabled, configuredFormat = self:RefreshWorkConfig(frame, false)
    if enabled == false then return false end
    return PrepareNativeTimeText(frame, format or configuredFormat or "CURRENT", true)
end

function Runtime:DisableNativeTimeText(frame)
    DisableNativeTimeText(frame)
end

local CastTimeUnitKey = Utils.CastTimeUnitKey

--- Compile settings shared by the text and manager paths.  DB reads are cold:
--- one per castbar settings revision, not one per manager registration/tick.
function Runtime:RefreshWorkConfig(frame, force)
    if not frame then return true, "CURRENT", 0 end

    local revision = Config.revision
    if not force
        and frame._msufCastTimeRev == revision
        and frame._msufCastTimeEnabled ~= nil
        and frame._msufCastbarConfigMask ~= nil
    then
        return frame._msufCastTimeEnabled, frame._msufCastTimeFormat, frame._msufCastbarConfigMask
    end

    local unit = CastTimeUnitKey(frame, frame.unit)
    local record = Config.Read(unit)
    local enabled = not record or record.timeEnabled
    local format = record and record.timeFormat or "CURRENT"

    if frame._msufCastTimeFormat ~= format then
        frame._msufLastTimeDecimal = nil
        frame._msufLastTimeTotalDecimal = nil
        frame._msufLastTimeFormat = nil
    end

    local glowEnabled = not record or record.showGlow
    local configMask = glowEnabled and WORK_GLOW or 0

    frame._msufCastTimeEnabled = enabled and true or false
    frame._msufCastTimeFormat = format
    frame._msufCastTimeRev = revision
    frame._msufCastbarConfigMask = configMask
    return frame._msufCastTimeEnabled, format, configMask
end

local function TryStartNativeGlow(frame)
    local plainEnd = frame._msufPlainEndTime
    local total = frame._msufPlainTotal or frame.castDuration
    if not plainEnd or not total or total <= 0 then
        return false
    end
    local startGlow = Utils.StartNativeCastbarGlow
    return startGlow ~= nil and startGlow(frame, plainEnd - GetTime(), total) == true
end

-- Bind on demand, even if the player first enabled time after frame creation.
-- Only this text clock spans the queue. The bar still uses its own duration.
local function CraftDuration(craft)
    if not (C_DurationUtil and C_DurationUtil.CreateDuration and C_DurationUtil.CreateDurationTextBinding) then return nil end
    local timer = craft.timer
    if not timer then
        timer = C_DurationUtil.CreateDuration()
        craft.timer = timer
    end
    if not (timer and timer.SetTimeFromEnd) then return nil end
    timer:SetTimeFromEnd(craft.ends, craft.ends - craft.first * 0.001)
    return timer
end

function Runtime:PrepareWork(frame)
    if not frame then return WORK_DURATION_FALLBACK end

    local hadGlowTick = frame._msufCastbarGlowTick == true
    local castTimeEnabled, format, mask = self:RefreshWorkConfig(frame, false)
    local durationObj = frame.MSUF_durationObj
    local isChanneled = frame.MSUF_isChanneled == true
    local isEmpower = frame.isEmpower == true
    local timerDriven = frame.MSUF_timerDriven == true
    local durationSnapshotUnsafe = frame._msufDurationSnapshotUnsafe == true

    -- RefreshWorkConfig returns either 0 or WORK_GLOW. Track that bit
    -- while adding each other flag once, including the shared fallback.
    local glowTick = mask == WORK_GLOW
    if isChanneled then mask = mask + WORK_CHANNEL end
    if isEmpower then mask = mask + WORK_EMPOWER end
    local fallback = not timerDriven or not durationObj
    -- The manager keeps a channel for its hard stop and writes its time as well.
    -- A restricted time it cannot read, so the client fills in the saved format.
    local canUseNativeText = not isEmpower and not fallback
        and (not isChanneled or DurationHasSecretValues(durationObj))

    if frame.timeText and castTimeEnabled then
        local bound
        if canUseNativeText and frame._msufForceLuaTimeTextFollower ~= true then
            local textDuration = durationObj
            if frame._msufActiveCraft then textDuration, format = CraftDuration(frame._msufActiveCraft), "CRAFT" end
            bound = ApplyNativeTimeText(frame, textDuration, format)
        end
        if not bound then
            DisableNativeTimeText(frame)
            mask = mask + WORK_TIME_TEXT
        end
    else
        DisableNativeTimeText(frame)
        if frame.timeText and frame.timeText.SetText then frame.timeText:SetText("") end
    end

    -- Secret durations can go directly to Blizzard's native statusbar and
    -- DurationTextBinding APIs. With event-owned target/focus/boss lifecycle,
    -- Lua polling cannot derive a completion or glow value from them. Keep the
    -- proven fallback intact whenever native text setup fails.
    local nativeSecretDurationOwned = durationSnapshotUnsafe
        and not isChanneled
        and not isEmpower
        and not fallback
        and frame._msufCastLifecycleOwned == true
        and (not (frame.timeText and castTimeEnabled) or frame._msufNativeTimeBound == true)
    if nativeSecretDurationOwned and glowTick then
        glowTick = false
        mask = mask - WORK_GLOW
    end

    local nativeGlowActive
    if canUseNativeText
        and not durationSnapshotUnsafe
        and not Utils.nativeGlowUnsupported
        and glowTick
        and TryStartNativeGlow(frame)
    then
        mask = mask - WORK_GLOW
        glowTick = false
        nativeGlowActive = true
    end

    if fallback or (not nativeSecretDurationOwned
        and not isChanneled
        and not isEmpower
        and timerDriven
        and (frame._msufPlainEndTime == nil
            or frame._msufNativeCompletionUnsafe == true))
    then
        mask = mask + WORK_DURATION_FALLBACK
    end

    local unitNeedsFailsafe = frame.unit ~= "player"
        and (
            frame._msufCastLifecycleOwned ~= true
            or frame._msufNativeCompletionUnsafe == true
            or frame._msufNativeTimerUnsafe == true
            or durationSnapshotUnsafe
            or frame._msufNativeTextUnsafe == true
        )
    if unitNeedsFailsafe then mask = mask + WORK_UNIT_FAILSAFE end

    local hadAnyGlow = hadGlowTick or frame._msufNativeGlowActive == true
    frame._msufCastbarWorkMask = mask
    frame._msufCastbarGlowTick = glowTick or nil
    frame._msufNativeGlowActive = nativeGlowActive
    if hadAnyGlow and frame._msufCastbarGlowTick ~= true and not nativeGlowActive then
        local resetGlow = Utils.ResetCastbarGlowFade
        if type(resetGlow) == "function" then resetGlow(frame) end
    end
    return mask
end

function Runtime:NeedsManager(frame)
    return not (frame and frame._msufCastbarWorkMask == 0)
end

-- The armed flag and deadline go to false, never nil: the fields stay in the
-- frame table between casts instead of being re-inserted every cast.
function Runtime:CancelNativeCompletion(frame)
    if not frame or frame._msufNativeCompletionTimer ~= true then return end
    Scheduler.CancelScheduled(frame._msufNativeCompletionCallback)
    frame._msufNativeCompletionTimer = false
    frame._msufNativeCompletionDeadline = false
end

local function NativeCompletionCallback(frame)
    frame._msufNativeCompletionTimer = false
    frame._msufNativeCompletionDeadline = false
    local workMask = frame._msufCastbarWorkMask
    if frame.MSUF_castActive ~= true
        or (workMask ~= 0 and workMask ~= WORK_UNIT_FAILSAFE)
        or frame.MSUF_isChanneled == true
        or frame.isEmpower == true
        or (frame.IsShown and not frame:IsShown())
    then
        return
    end

    local durationObj = frame.MSUF_durationObj
    local getter = durationObj and (durationObj.GetRemainingDuration or durationObj.GetRemaining)
    local remaining
    if type(getter) == "function" then
        -- 12.1 contract: no-arg getters cannot violate SecretArguments; a
        -- secret return is rejected by PlainNumber and keeps the manager path.
        remaining = PlainNumber(getter(durationObj))
    end

    if remaining and remaining > 0.001 then
        frame._msufPlainEndTime = GetTime() + remaining
        Runtime:ArmNativeCompletion(frame)
        return
    end

    if remaining == nil then
        -- A duration that became unreadable/secret stays on the proven manager
        -- path.  Do not guess whether it expired.
        frame._msufNativeCompletionUnsafe = true
        Runtime:PrepareWork(frame)
        Register(frame)
        return
    end

    if frame.SetSucceeded then
        frame:SetSucceeded()
    else
        Runtime:Stop(frame, REASON_SUCCEEDED)
    end
end

function Runtime:ArmNativeCompletion(frame)
    local workMask = frame and frame._msufCastbarWorkMask
    if not (frame
        and (workMask == 0 or workMask == WORK_UNIT_FAILSAFE)
        and frame._msufPlainEndTime) then
        return false
    end

    local deadline = frame._msufPlainEndTime + 0.05
    if frame._msufNativeCompletionTimer == true
        and frame._msufNativeCompletionDeadline
        and math_abs(frame._msufNativeCompletionDeadline - deadline) <= 0.001 then
        return true
    end
    self:CancelNativeCompletion(frame)

    local callback = frame._msufNativeCompletionCallback
    if not callback then
        callback = function()
            NativeCompletionCallback(frame)
        end
        frame._msufNativeCompletionCallback = callback
    end

    local delay = deadline - GetTime()
    if delay < 0.05 then delay = 0.05 end
    Scheduler.ScheduleAfter(callback, delay, callback)
    frame._msufNativeCompletionTimer = true
    frame._msufNativeCompletionDeadline = deadline
    return true
end

function Runtime:DeactivateNative(frame)
    if not frame then return end
    self:CancelNativeCompletion(frame)
    DisableNativeTimeText(frame)
    if frame._msufNativeGlowActive == true then
        frame._msufNativeGlowActive = nil
        local resetGlow = Utils.ResetCastbarGlowFade
        if resetGlow then resetGlow(frame) end
    end
end

--- End active-duration ownership without changing interrupt/hold visuals.
--- Terminal paths that intentionally keep the frame visible use this instead
--- of Stop(), so cold settings refreshes cannot resurrect the finished cast.
-- hot path: kept whole (perf rule)
function Runtime:ReleaseActive(frame)
    if not frame then return end

    activeDurationFrames[frame] = nil
    local setLifecycleActive = Driver.Castbar_SetLifecycleActive
    if type(setLifecycleActive) == "function" then setLifecycleActive(frame, false) end
    self:DeactivateNative(frame)
    frame.MSUF_castActive = false
    frame.MSUF_durationObj = nil
    frame._msufLastIncomingDuration = nil
    frame._msufActiveDurationSeq = nil
    frame._msufActiveDurationType = nil
    frame.MSUF_timerDriven = nil
    frame.MSUF_timerRangeSet = nil
    frame._msufPlainEndTime = nil
    frame._msufRemaining = nil
    frame._msufFastText = nil
    frame._msufPlainTotal = nil
    frame._msufCastbarWorkMask = nil
    frame._msufCastbarGlowTick = nil
    frame._msufNativeCompletionUnsafe = false
    frame._msufNativeTimerUnsafe = false
    frame._msufDurationSnapshotUnsafe = false
    frame._msufNativeTextUnsafe = false
end

function Runtime:RefreshActiveWork()
    local register = Manager.RegisterCastbar
    if type(register) ~= "function" then return end

    for frame in pairs(activeDurationFrames) do
        if frame.MSUF_castActive == true then
            self:PrepareWork(frame)
            register(frame)
        end
    end
end

local function SetText(frame, textKey, value)
    local fontString = frame and frame[textKey]
    if not fontString then
        return
    end

    if textKey == "castText" then
        ApplyTexts(frame, nil, value or "", nil)
    elseif textKey == "timeText" then
        ApplyTexts(frame, nil, nil, value or "")
    end

    if textKey == "timeText" and frame._msufTimeTextFollower then
        local syncFollower = Manager.Castbar_SyncTimeTextFollower
        if type(syncFollower) == "function" then syncFollower(frame) end
    end
end

local function TimerDirection(parent, isChanneled)
    -- Unified direction means channels fill up exactly like casts instead of
    -- draining; the classic drain look stays the non-unified default.
    if CountsDown(parent, isChanneled) then
        return TIMER_DIRECTION_REMAINING
    end

    return TIMER_DIRECTION_ELAPSED
end

local function ResolveReverseFill(frame, state, isChanneled)
    if state and state.reverseFill ~= nil then
        return state.reverseFill == true
    end

    return GetCastbarReverseFillForFrame(frame, isChanneled and true or false) == true
end

--- Prefer Blizzard's StatusBar timer object when available. That lets the
--- client drive smooth progress while MSUF only updates text/glow at its own
--- managed cadence.
--- SetTimerDuration snapshots the duration contents C-side (LuaDurationObject
--- is a value type: Assign/Copy are copies), so mutating the stable container
--- never reaches an already-bound bar. Callers that just re-assigned contents
--- must pass forceRebind; the identity skip only covers direction refreshes.
function Runtime:ApplyTimer(statusBar, durationObj, reverseFill, isChanneled, forceRebind)
    if not statusBar then
        return false
    end

    reverseFill = reverseFill and true or false
    if statusBar.SetReverseFill and statusBar._msufTimerReverseFill ~= reverseFill then
        statusBar:SetReverseFill(reverseFill and true or false)
        statusBar._msufTimerReverseFill = reverseFill
        -- Keep the spark on the moving edge (side opposite the fill anchor).
        local sparkParent = statusBar.GetParent and statusBar:GetParent() or nil
        local spark = sparkParent and sparkParent.spark
        if spark then
            local fillTexture = statusBar.GetStatusBarTexture and statusBar:GetStatusBarTexture() or nil
            if fillTexture then
                spark:ClearAllPoints()
                spark:SetPoint("CENTER", fillTexture, reverseFill and "LEFT" or "RIGHT", 0, 0)
            end
        end
    end

    if not durationObj or not statusBar.SetTimerDuration then
        return false
    end

    local parent = statusBar.GetParent and statusBar:GetParent() or nil
    local timerDirection = TimerDirection(parent, isChanneled)
    if forceRebind ~= true
        and statusBar._msufTimerDuration == durationObj
        and statusBar._msufTimerDirection == timerDirection then
        return true
    end

    if INTERPOLATION_IMMEDIATE ~= nil and timerDirection ~= nil then
        statusBar:SetTimerDuration(durationObj, INTERPOLATION_IMMEDIATE, timerDirection)
    else
        statusBar:SetTimerDuration(durationObj)
    end

    statusBar._msufTimerDuration = durationObj
    statusBar._msufTimerDirection = timerDirection
    return true
end

function Runtime:ClearTimer(statusBar)
    if statusBar then
        statusBar._msufTimerDuration = nil
        statusBar._msufTimerDirection = nil
    end
    return false
end

--- Snapshot duration into plain numbers for fallback text updates and manager
--- buckets. The duration object remains authoritative when the client supports
--- timer-driven StatusBars.
function Runtime:SnapshotDuration(frame, durationObj, nativeTimerOwned)
    if not (frame and durationObj) then
        return nil, nil
    end

    -- LuaDurationObject:HasSecretValues() is explicitly ReturnsNeverSecret in
    -- Blizzard's API contract. Once the client has accepted this object for the
    -- native statusbar, probing its protected numeric getters cannot produce a
    -- usable Lua completion snapshot. Keep the existing getter path as the full
    -- fallback for readable durations, missing APIs, and native timer failures.
    if nativeTimerOwned == true
        and frame.unit ~= "player"
        and frame.MSUF_isChanneled ~= true
        and frame.isEmpower ~= true
        and DurationHasSecretValues(durationObj)
    then
        frame._msufPlainEndTime = nil
        frame._msufRemaining = nil
        frame._msufPlainTotal = nil
        frame._msufDurationSnapshotUnsafe = true
        return nil, nil
    end

    -- 12.1 contract: secret state comes back as secret RETURNS, which
    -- PlainNumber below rejects into _msufDurationSnapshotUnsafe.
    local remaining
    if durationObj.GetRemainingDuration then
        remaining = durationObj:GetRemainingDuration()
    elseif durationObj.GetRemaining then
        remaining = durationObj:GetRemaining()
    end

    local total
    if durationObj.GetTotalDuration then
        total = durationObj:GetTotalDuration()
    end

    remaining = PlainNumber(remaining)
    total = PlainNumber(total)

    if remaining and remaining > 0 then
        frame._msufPlainEndTime = GetTime() + remaining
        frame._msufRemaining = remaining
    else
        frame._msufPlainEndTime = nil
        frame._msufRemaining = nil
    end

    frame._msufPlainTotal = total
    frame._msufDurationSnapshotUnsafe = remaining == nil
    return remaining, total
end

--- Shared active-cast entry used by both readable and legacy driver paths.
--- Options allow callers to skip work they already performed, but the default
--- path fully updates visuals and registers the frame with the manager.
function Runtime:ApplyActive(frame, state, options)
    if not (frame and state and state.active == true) then
        return false
    end

    local durationObj = StableDuration(frame, state.durationObj)
    local spellName = state.spellName
    -- A secret name (SecretWhenUnitSpellCastRestricted) is a spell; only a
    -- plain name is tested.
    if not durationObj or (not issecretvalue(spellName) and not spellName) then
        return false
    end

    options = options or EMPTY_OPTIONS

    frame._msufNativeCompletionUnsafe = false
    frame._msufNativeTimerUnsafe = false
    frame._msufDurationSnapshotUnsafe = false
    frame._msufNativeTextUnsafe = false
    activeDurationFrames[frame] = true

    local castType = state.castType or state.phase or "CAST"
    local isChanneled = castType == "CHANNEL"
    local unit = frame.unit or state.unit
    local sequenceID = state.spellSequenceID or state.castBarID
    local sameCast = frame.MSUF_castActive == true
        and frame._msufActiveDurationSeq == sequenceID
        and frame._msufActiveDurationType == castType

    frame.interrupted = nil
    frame.MSUF_castActive = true
    frame.MSUF_durationObj = durationObj
    frame.MSUF_isChanneled = isChanneled
    frame._msufActiveDurationSeq = sequenceID
    frame._msufActiveDurationType = castType
    self:SetPhase(frame, castType)

    if options.channelDirect ~= nil then
        frame.MSUF_channelDirect = options.channelDirect and true or nil
    elseif isChanneled and (unit == "target" or unit == "focus") then
        frame.MSUF_channelDirect = true
    else
        frame.MSUF_channelDirect = nil
    end

    if options.resetRuntime ~= false and not sameCast then
        frame.castDuration = nil
        frame.castElapsed = nil
        frame.endTime = nil
        frame.MSUF_timerDriven = nil
        frame.MSUF_timerRangeSet = nil
        frame._msufLastSBValue = nil
        frame._msufHardStopNoChannelSince = nil
        frame._msufHardStopNoCastSince = nil
    end

    if frame.icon and state.icon then
        frame.icon:SetTexture(state.icon)
    end

    -- Pushback: NeverSecret, captured once per cast so the text writer only
    -- reads a frame field. It is stored before the cast text write, which
    -- composes the "+x.x" suffix, so a pushed-back cast carries the suffix on
    -- its first paint. The shared resolver passes a client delayTimeMS through;
    -- nil when the state carries no delay.
    frame._msufPushbackMS = ResolvePushbackMS(frame, state)
    SetText(frame, "castText", state.text or spellName or "")

    local reverseFill = ResolveReverseFill(frame, state, isChanneled)
    frame._msufStripeReverseFill = reverseFill
    -- The anchor is direction-only, so every value-writing path has to read the
    -- count direction from the cast type instead of inferring it from the anchor.
    local countsDown = CountsDown(frame, isChanneled)
    frame._msufCountsDown = countsDown
    -- StableDuration just re-assigned this cast's times into the shared
    -- container, so the bar must rebind even when the object identity matches.
    local timerDriven = self:ApplyTimer(frame.statusBar, durationObj, reverseFill, isChanneled, true) and true or false
    frame.MSUF_timerDriven = timerDriven
    if timerDriven then
        frame._msufNativeTimerUnsafe = false
    else
        frame._msufNativeTimerUnsafe = true
    end
    frame._msufTimerAssumeCountdown = (timerDriven and countsDown) or nil

    if options.skipSnapshot ~= true then
        self:SnapshotDuration(frame, durationObj, timerDriven)
    end

    local castState = frame._msufCastState or state
    if options.skipCastState ~= true then
        frame._msufCastState = castState
        castState.key = frame._msufBarKey or castState.key
        castState.unit = unit
        castState.active = true
        castState.phase = castType
        castState.castType = castType
        castState.spellName = spellName
        castState.text = state.text or spellName
        castState.icon = state.icon
        castState.durationObj = durationObj
        castState.holdUntil = nil
    end

    if options.skipColor ~= true and frame.UpdateColorForInterruptible then
        frame:UpdateColorForInterruptible()
    end

    if options.skipShow ~= true and frame.Show then
        if Config.fadeEnabled or frame._msufFadeDriver then Fade.Show(frame) else frame:Show() end
    end

    if options.skipRegister ~= true then
        Register(frame)
    end

    if options.skipTimeText ~= true
        and frame.timeText
        and frame._msufNativeTimeBound ~= true
    then
        UpdateCastTimeText = UpdateCastTimeText or Driver.UpdateCastTimeText_FromStatusBar
        UpdateCastTimeText(frame)
    end

    ApplyCastbarRangeAlpha(frame, nil, true)

    return true
end

--- Interrupt feedback is a short-lived visual hold, not an active cast. It uses
--- the same frame so range alpha, outlines, and kick-ready state remain aligned.
--- Internal live callers use positional values so an interrupt does not need a
--- disposable options table. ApplyInterrupt below preserves the public table API.
function Runtime.CreateInterruptPainter(_G)
local function ApplyInterruptValues(self, frame, barValue, reverseFill, label, colorR, colorG, colorB, skipShake)
    if frame and frame._msufFadeDriver then Fade.Begin(frame) end
    if not frame then
        return
    end

    self:ReleaseActive(frame)
    self:SetPhase(frame, self.Phase.INTERRUPT_HOLD)

    local statusBar = frame.statusBar
    if not statusBar then
        return
    end

    if statusBar.SetMinMaxValues then
        statusBar:SetMinMaxValues(0, 1)
    end

    if statusBar.SetValue then
        statusBar:SetValue(barValue or 1)
    end

    if reverseFill ~= nil and statusBar.SetReverseFill then
        statusBar:SetReverseFill(reverseFill and true or false)
    end

    local red, green, blue = colorR, colorG, colorB
    if not (red and green and blue) then
        local resolveColor = Utils.ResolveInterruptFeedbackCastColor
        if type(resolveColor) == "function" then
            red, green, blue = resolveColor()
        end
    end
    if not (red and green and blue) then
        red, green, blue = 1.0, 0.82, 0.0
    end

    SetStatusBarColorIfChanged(statusBar, red, green, blue, 1)

    SetText(frame, "castText", label or INTERRUPTED)
    SetText(frame, "timeText", "")

    if frame.Show then
        if Config.fadeEnabled or frame._msufFadeDriver then Fade.Show(frame) else frame:Show() end
    end

    if not Config.fadeEnabled and frame.SetAlpha and frame._msufFocusKickSuppressed ~= true then
        frame:SetAlpha(1)
    end

    ApplyCastbarRangeAlpha(frame, nil, true)

    if skipShake ~= true then
        PlayCastbarShake(frame)
    end
end
return ApplyInterruptValues
end
Runtime.ApplyInterruptValues = Runtime.CreateInterruptPainter(_G)

--- Public table-argument form. It only unpacks the options table; every
--- default (barValue 1, the INTERRUPTED label, resolved feedback color, shake
--- unless skipped) is applied by ApplyInterruptValues.
function Runtime:ApplyInterrupt(frame, options)
    if not frame then
        return
    end

    options = options or EMPTY_OPTIONS
    self:ApplyInterruptValues(frame, options.barValue, options.reverseFill, options.label,
        options.colorR, options.colorG, options.colorB, options.skipShake)
end

--- Stop cleanup must be centralized because casts can end through normal stop,
--- fail, interrupt, hard hide, unit death, backend disable, or preview teardown.
local function ClearRetainedContent(frame)
    frame._msufRetainedCast = nil
    frame._msufPlayerCastRank, frame._msufBaseCastText = nil, nil
    frame._msufPlayerTargetCaptured, frame._msufPlayerTargetPainted = false, false
    frame._msufPlayerCastTarget = nil
    SetText(frame, "timeText", "")
    SetText(frame, "castText", "")
    SetText(frame, "castTargetText", "")
    if frame.castTargetText then frame.castTargetText:Hide() end
    if frame.latencyBar then frame.latencyBar:Hide() end
    if frame.latencyText then frame.latencyText:Hide() end
    Utils.ClearEmpowerState(frame)
    local hideTicks = Castbars.ChannelTicks.PlayerChannelHasteMarkers_Hide
    if hideTicks then hideTicks(frame) end
end

local function FreezeFadeFill(bar)
    local value = bar:GetValue()
    if not taggedBarValues or not issecretvalue(value) then
        bar:SetValue(value)
        return
    end
    local duration = bar._msufTimerDuration
    if not duration then return end
    -- Keep protected endpoints in the native object and freeze its default clock for the alpha fade.
    local clock = bar._msufFadeClock
    local frozen = bar._msufFadeDuration
    if not clock then
        clock = C_DurationUtil.CreateManualClock()
        frozen = C_DurationUtil.CreateDuration()
        bar._msufFadeClock, bar._msufFadeDuration = clock, frozen
    end
    clock:SetTime(GetTime())
    frozen:Assign(duration)
    frozen:SetClock(clock)
    bar:SetTimerDuration(frozen, INTERPOLATION_IMMEDIATE, bar._msufTimerDirection)
end

-- hot path: kept whole (perf rule)
function Runtime:Stop(frame, reasonOrOptions)
    if not frame then
        return
    end

    local reason = reasonOrOptions
    if type(reasonOrOptions) == "table" then
        reason = reasonOrOptions.reason or reasonOrOptions.kind or reasonOrOptions[1]
    end

    if type(reason) ~= "string" then
        reason = REASON_STOPPED
    end

    frame._msufHideToken = (frame._msufHideToken or 0) + 1
    for index = 1, #STOP_TIMERS do
        local timerKey = STOP_TIMERS[index]
        CancelTimerHandle(frame[timerKey])
        frame[timerKey] = nil
    end

    DisableFrameOnUpdate(frame)
    activeDurationFrames[frame] = nil
    local setLifecycleActive = Driver.Castbar_SetLifecycleActive
    if type(setLifecycleActive) == "function" then setLifecycleActive(frame, false) end
    local unregisterCastbar = Manager.UnregisterCastbar
    local unregistered = type(unregisterCastbar) == "function"
    if unregistered then
        -- The manager owns native deactivation during unregister. Calling it
        -- here as well repeated CancelNativeCompletion/DisableNativeTimeText on
        -- every stop.
        unregisterCastbar(frame)
        -- Preserve standalone/partial-manager safety: if an alternate or early
        -- unregister implementation did not release native ownership, finish
        -- the cleanup here. The normal manager path clears these flags first.
        if frame._msufNativeTimeBound == true
            or frame._msufNativeCompletionTimer == true
            or frame._msufNativeCompletionDeadline
            or frame._msufNativeGlowActive == true
        then
            self:DeactivateNative(frame)
        end
    else
        self:DeactivateNative(frame)
    end

    frame.MSUF_durationObj = nil
    frame._msufLastIncomingDuration = nil
    frame._msufActiveDurationSeq = nil
    frame._msufActiveDurationType = nil
    frame._msufPlainEndTime = nil
    frame._msufRemaining = nil
    frame._msufFastText = nil
    frame._msufPlainTotal = nil
    frame.MSUF_isChanneled = nil
    frame.MSUF_channelDirect = nil
    frame.MSUF_timerDriven = nil
    frame.MSUF_timerRangeSet = nil
    frame._msufLastSBValue = nil
    frame.castDuration = nil
    frame.castElapsed = nil
    frame.MSUF_castActive = false
    Castbars.KickReady.ReleaseFrame(frame)
    frame._msufCastbarWorkMask = nil
    frame._msufCastbarGlowTick = nil
    frame._msufNativeCompletionUnsafe = false
    frame._msufNativeTimerUnsafe = false
    frame._msufDurationSnapshotUnsafe = false
    frame._msufNativeTextUnsafe = false

    local castState = frame._msufCastState
    if castState then
        castState.unit = frame.unit
        castState.key = frame._msufBarKey or frame.unit
        castState.active = false
        castState.phase = (reason == REASON_INTERRUPTED) and self.Phase.INTERRUPT_HOLD or self.Phase.IDLE
        castState.durationObj = nil
        castState.holdUntil = nil
    end

    if reason ~= REASON_HARDHIDE and reason ~= REASON_INTERRUPTED and not frame.interrupted
        and Config.fadeEnabled and frame:IsShown() and frame:IsVisible() then
        Utils.ClearEmpowerRuntime(frame)
        if frame.statusBar then FreezeFadeFill(frame.statusBar) end
        self:ClearTimer(frame.statusBar)
        frame._msufRetainedCast = true
        Fade.Hide(frame, ClearRetainedContent)
        self:SetPhase(frame, self.Phase.IDLE)
        return
    end

    if reason == REASON_HARDHIDE then
        self:SetPhase(frame, self.Phase.HIDDEN)
        self:ClearTimer(frame.statusBar)
        SetText(frame, "timeText", "")

        if frame.latencyBar then
            frame.latencyBar:Hide()
        end

        HideAfterManagerUnregister(frame, unregistered)

        return
    end

    if reason == REASON_STOPPED then
        frame.isNotInterruptible, frame._msufApiNotInterruptibleRaw, frame.MSUF_kickInterruptibleConfirmed = nil, nil, nil
        if castState then castState.isNotInterruptible, castState.apiNotInterruptibleRaw = nil, nil
        end
        if frame.isEmpower then ClearEmpowerState(frame) end
        self:SetPhase(frame, self.Phase.IDLE)
        if frame.castTargetText then SetText(frame, "castTargetText", "") frame.castTargetText:Hide() end
        SetText(frame, "timeText", "")
        SetText(frame, "castText", "")

        if frame.latencyBar then
            frame.latencyBar:Hide()
        end

        if not frame.interrupted then
            HideAfterManagerUnregister(frame, unregistered)
        end

        return
    end

    if frame.isEmpower then
        ClearEmpowerState(frame)
    end

    if reason == REASON_SUCCEEDED or reason == REASON_FAILED then
        SetText(frame, "castText", "")
        SetText(frame, "timeText", "")

        HideAfterManagerUnregister(frame, unregistered)
    end
end

function Runtime:BuildState(unit, previousState)
    local engine = (Engine.GetCastbarEngine and Engine.GetCastbarEngine()) or nil
    if engine and engine.BuildState then
        return engine:BuildState(unit, previousState)
    end

    return nil
end

--- Compatibility globals for older castbar files. New code should call Runtime
--- methods through ns when possible, but these exports keep load order flexible.
Runtime.ApplyTimerAndFill = function(statusBar, durationObj, reverseFill, isChanneled, forceRebind)
    return Runtime:ApplyTimer(statusBar, durationObj, reverseFill, isChanneled, forceRebind)
end

Runtime.ApplyCastbarTimerDirection = function(statusBar, durationObj, reverseFill, isChanneled)
    return Runtime:ApplyTimer(statusBar, durationObj, reverseFill, isChanneled)
end

Runtime.ClearCastbarTimerDuration = function(statusBar)
    return Runtime:ClearTimer(statusBar)
end

Runtime.Castbar_ApplyActiveDuration = function(frame, state, options)
    return Runtime:ApplyActive(frame, state, options)
end

Runtime.ApplyInterruptBarVisuals = function(frame, options)
    return Runtime:ApplyInterrupt(frame, options)
end

-- Stop takes (frame, reason) where reason is a string or an options table;
-- every caller passes a reason string, so the forwarder carries exactly that.
Runtime.CB_ResetStateOnStop = function(frame, reason)
    return Runtime:Stop(frame, reason)
end

-- Historical export name; the implementation lives in MSUF_CastbarUtils.lua.
