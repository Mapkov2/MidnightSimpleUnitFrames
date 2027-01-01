--- Normalizes Blizzard cast/channel/empower API output into one cast-state
--- table used by the player, target, focus, boss, kick-ready, and preview code.
---
--- This is a data layer, not a visual layer. Keep frame mutation in Runtime,
--- Driver, Frames, or Visuals; Engine should answer "what is the unit casting?"
--- and cache only enough to avoid duplicate work within the same frame.

local _, ns = ...
local Castbars = ns.Require("MSUF", "Castbars/MSUF_CastbarEngine.lua").Castbars
local Config = Castbars.Config
local Engine = Castbars.Engine
local PublicAPI = Castbars.PublicAPI
local Utils = Castbars.Utils
local Publish = PublicAPI.Publish

-- MSUF_CastbarUtils.lua loads first and owns the shared scalar unwrapper;
-- harnesses that load the engine standalone load Utils first.
local PlainNumber = Utils.Castbar_PlainNumber
local type = type
local pairs = pairs

ns.MSUF_CastbarEngine = Castbars.Engine

ns.Castbars = ns.Castbars or {}
ns.Castbars.Engine = Engine
local buildStateCacheTime = {}
local INACTIVE_STATE = { active = false }
local GetTime = GetTime
local IsSecretValue = issecretvalue or ns.Util.IsSecret
local LONG_CAST_LIMIT_MS = ns.MSUF_Util.CastbarRemainingTimeLimit * 1000
local UnitCastingInfo = UnitCastingInfo
local UnitChannelInfo = UnitChannelInfo
local UnitCastingDuration = UnitCastingDuration
local UnitChannelDuration = UnitChannelDuration
local GetUnitEmpowerStageCount = GetUnitEmpowerStageCount
local UnitShouldDisplaySpellTargetName = UnitShouldDisplaySpellTargetName
local UnitSpellTargetName = UnitSpellTargetName
local UnitSpellTargetClass = UnitSpellTargetClass

Engine.VERSION = 4
Engine._subs = Engine._subs or {}
Engine._state = Engine._state or {}
Engine._generation = Engine._generation or {}

--- Stable subscription nodes let nested dispatch compact without moving an
--- outer cursor. Only Subscribe allocates; removal is a callback tombstone.
function Engine:Subscribe(key, callback)
    if not key or type(callback) ~= "function" then return false end
    local subscriptions = self._subs[key]
    if not subscriptions then
        subscriptions = { serial = 0, count = 0 }
        self._subs[key] = subscriptions
    end
    -- Cold subscription changes also compact: an idle topic with one lasting
    -- subscriber must not retain a history of temporary subscriptions.
    local node, previous, found = subscriptions.first
    while node do
        if node.callback then
            if node.callback == callback then found = true end
            if previous then previous.next = node else subscriptions.first = node end
            previous = node
        end
        node = node.next
    end
    if previous then previous.next = nil else subscriptions.first = nil end
    subscriptions.last, subscriptions.dirty = previous, nil
    if found then return true end
    local serial = subscriptions.serial + 1
    node = { callback = callback, serial = serial }
    if subscriptions.last then subscriptions.last.next = node else subscriptions.first = node end
    subscriptions.last, subscriptions.serial = node, serial
    subscriptions.count = subscriptions.count + 1
    return true
end

function Engine:Unsubscribe(key, callback)
    local subscriptions = key and self._subs[key]
    if not subscriptions then return false end
    local node = subscriptions.first
    while node do
        if node.callback == callback then
            node.callback = false
            subscriptions.dirty = true
            subscriptions.count = subscriptions.count - 1
            if subscriptions.count == 0 then self._subs[key] = nil end
            return true
        end
        node = node.next
    end
    return false
end

-- The serial limit excludes subscriptions added during this notify; a nested
-- notify is the next notify and sees them. No dispatch latch survives an error.
function Engine:Notify(key, payload, event)
    local subscriptions = self._subs[key]
    if not subscriptions then return end
    local limit, node = subscriptions.serial, subscriptions.first
    while node and node.serial <= limit do
        local callback = node.callback
        if callback then callback(payload, event) end
        node = node.next
    end
    if subscriptions.dirty then
        local previous
        node = subscriptions.first
        while node do
            if node.callback then
                if previous then previous.next = node else subscriptions.first = node end
                previous = node
            end
            node = node.next
        end
        if previous then previous.next = nil else subscriptions.first = nil end
        subscriptions.last, subscriptions.dirty = previous, nil
    end
end

function Engine:AdvanceGeneration(unit)
    if not unit then return 0 end
    local generation = (self._generation[unit] or 0) + 1
    self._generation[unit] = generation
    self:Invalidate(unit)
    return generation
end

function Engine:Invalidate(unit)
    if unit then
        if buildStateCacheTime[unit] then buildStateCacheTime[unit] = nil end
        return
    end

    for key in pairs(buildStateCacheTime) do
        buildStateCacheTime[key] = nil
    end
end

function Engine:GetState(unit)
    return Engine._state and Engine._state[unit]
end

local function ApplyIdentity(state)
    local unit, active = state.unit, state.active == true
    local generation = Engine._generation[unit] or 0
    if generation == 0 and active then
        generation = 1
        Engine._generation[unit] = generation
    end

    local castBarID = active and type(state.castBarID) == "number" and state.castBarID or nil
    local sequenceID = castBarID or generation
    state.spellSequenceID = sequenceID
    local identity = state.identity
    if not identity then
        identity = {}
        state.identity = identity
    end
    identity.unit = unit
    identity.castType = state.castType
    identity.castBarID = castBarID
    identity.generation = generation
    identity.sequenceID = sequenceID
    identity.active = active
    return identity
end

function Engine:SameIdentity(left, right)
    left = left and (left.identity or left)
    right = right and (right.identity or right)
    if not (left and right and left.active ~= false and right.active ~= false) then return false end
    if left.unit ~= right.unit or left.castType ~= right.castType then return false end
    if left.castBarID ~= nil or right.castBarID ~= nil then
        return left.castBarID ~= nil and left.castBarID == right.castBarID
    end
    return left.generation ~= nil and left.generation == right.generation
end

-- MSUF_CastbarUtils.lua loads first and owns the shared lazy DB bootstrap and
-- the fill-anchor rule (MSUF_GetCastbarReverseFillForFrame, target override
-- included); harnesses that load this file standalone load Utils first.
local EnsureDBLazy = Utils.EnsureDBLazy

-- Filter before creating a duration object or preparing a visible bar.
local function CastFilter(isTradeSkill, startMS, endMS)
    local general = Config.Geometry().general
    if isTradeSkill == true and general and general.castbarHideTradeSkills == true then
        return "PROFESSION"
    end
    -- The cast APIs return millisecond timestamps. Restricted timestamps stay
    -- on the existing display path.
    if (not general or general.castbarHideLongCasts ~= false)
        and not IsSecretValue(startMS) and not IsSecretValue(endMS)
        and startMS and endMS and endMS - startMS > LONG_CAST_LIMIT_MS then
        return "DURATION"
    end
end

--- UNIT_SPELLCAST_INTERRUPTIBLE/NOT_INTERRUPTIBLE can arrive separately from
--- cast start. Preserve the previous value until the interruptibility event
--- confirms the new cast's state.
local function PreserveInterruptState(_, previousState)
    if previousState and previousState.isNotInterruptible ~= nil then
        return previousState.isNotInterruptible == true
    end

    return false
end

local function UnitIsEmpowering(unit)
    if unit ~= "player" then
        return false
    end

    if type(GetUnitEmpowerStageCount) ~= "function" then
        return false
    end

    local stageCount = PlainNumber(GetUnitEmpowerStageCount(unit))
    return type(stageCount) == "number" and stageCount > 0
end

local function ResetState(state, unit)
    state.active = false
    state.unit = unit
    state.castType = "NONE"
    state.spellName = nil
    state.text = nil
    state.icon = nil
    state.spellId = nil
    state.castID = nil
    state.castBarID = nil
    state.spellSequenceID = nil
    if state.delayTimeMS ~= nil then state.delayTimeMS = nil end
    state.isTradeskill = nil
    state.longCastFiltered = false
    state.filterReason = false
    if state.isEmpowered ~= nil then state.isEmpowered = nil end
    if state.numEmpowerStages ~= nil then state.numEmpowerStages = nil end
    state.startTimeMS = nil
    state.endTimeMS = nil
    state.durationObj = nil
    state.isNotInterruptible = false
    state.apiNotInterruptible = nil
    state.apiNotInterruptibleRaw = nil
    state.reverseFill = nil
    -- Name and class can be secret: only the plain ready flag is asked.
    if state.targetInfoReady == true then
        state.targetInfoReady = false
        state.targetNameAllowed = false
        state.targetName = nil
        state.targetClass = nil
    end
    state._msufInactiveNormalized = true
end

local function BuildInactiveState(state, unit, longCastFiltered, filter)
    -- Idle units already have a normalized state.
    if state._msufInactiveNormalized ~= true then ResetState(state, unit) end
    state.longCastFiltered = longCastFiltered or false
    state.filterReason = filter or false
    ApplyIdentity(state)
    return state
end

--- Main API: return a reusable state table for the unit. The same-frame cache
--- avoids repeated UnitCastingInfo/UnitChannelInfo reads when multiple castbar
--- helpers ask for state during one event burst.
function Engine:BuildState(unit, previousState)
    if not unit then
        return INACTIVE_STATE
    end

    local now = GetTime()
    if buildStateCacheTime[unit] == now and Engine._state[unit] then
        return Engine._state[unit]
    end

    buildStateCacheTime[unit] = now

    local state = Engine._state[unit]
    if not state then
        state = {}
        Engine._state[unit] = state
    end

    -- isEmpowered/numEmpowerStages are only produced by the channel query
    -- below; declare them here so that poll never writes globals.
    local isEmpowered, numEmpowerStages
    local name, text, icon, startTimeMS, endTimeMS, isTradeskill, castID, apiNotInterruptible, spellId, castBarID, delayTimeMS = UnitCastingInfo(unit)
    -- Keep the cast's profession flag even when a channel replaces it or is filtered too.
    state.hasTradeCast = isTradeskill
    local filter = name and CastFilter(isTradeskill, startTimeMS, endTimeMS)
    if name and not filter then
        ResetState(state, unit)
        state._msufInactiveNormalized = nil
        local isEmpower = UnitIsEmpowering(unit)

        state.castType = isEmpower and "EMPOWER" or "CAST"
        state.spellName = name
        state.text = text or name
        state.icon = icon
        state.spellId = spellId
        state.castID = castID
        state.castBarID = castBarID
        state.delayTimeMS = delayTimeMS
        state.isTradeskill = isTradeskill
        state.isEmpowered = isEmpower
        state.startTimeMS = startTimeMS
        state.endTimeMS = endTimeMS
        state.active = true
        state.apiNotInterruptible = apiNotInterruptible
        state.apiNotInterruptibleRaw = apiNotInterruptible
        state.isNotInterruptible = PreserveInterruptState(unit, previousState)

        if type(UnitCastingDuration) == "function" then
            state.durationObj = UnitCastingDuration(unit)
        end

        state.reverseFill = Utils.GetCastbarReverseFillForFrame(state)
        ApplyIdentity(state)
        return state
    elseif filter == "DURATION" then
        return BuildInactiveState(state, unit, true, filter)
    end

    local castFilter = filter

    name, text, icon, startTimeMS, endTimeMS, isTradeskill, apiNotInterruptible, spellId, isEmpowered, numEmpowerStages, castBarID = UnitChannelInfo(unit)
    filter = name and CastFilter(isTradeskill, startTimeMS, endTimeMS)
    if name and not filter then
        ResetState(state, unit)
        state._msufInactiveNormalized = nil
        state.castType = "CHANNEL"
        state.apiNotInterruptible = apiNotInterruptible
        state.apiNotInterruptibleRaw = apiNotInterruptible
        state.spellName = name
        state.text = text or name
        state.icon = icon
        state.spellId = spellId
        state.castBarID = castBarID
        state.isTradeskill = isTradeskill
        state.isEmpowered = isEmpowered
        state.numEmpowerStages = numEmpowerStages
        state.startTimeMS = startTimeMS
        state.endTimeMS = endTimeMS
        state.active = true
        state.isNotInterruptible = PreserveInterruptState(unit, previousState)

        if type(UnitChannelDuration) == "function" then
            state.durationObj = UnitChannelDuration(unit)
        end

        state.reverseFill = Utils.GetCastbarReverseFillForFrame(state)
        ApplyIdentity(state)
        return state
    end

    return BuildInactiveState(state, unit, filter == "DURATION" or nil, filter or castFilter)
end

-- Canonical resolver: gates on state.active and caches on the state.
-- MSUF_CastbarDriver.lua keeps a stateless copy purely as its no-Engine
-- fallback; the two differ on purpose and are not interchangeable.
function Engine:ResolveTargetInfo(state)
    if not (state and state.active == true and state.unit) then
        return nil
    end

    if state.targetInfoReady == true then
        return state.targetName, state.targetClass, state.targetNameAllowed == true
    end

    state.targetInfoReady = true
    state.targetNameAllowed = false
    state.targetName = nil
    state.targetClass = nil

    local unit = state.unit
    if not (UnitShouldDisplaySpellTargetName and UnitSpellTargetName) then
        return nil
    end

    if not UnitShouldDisplaySpellTargetName(unit) then
        return nil
    end

    local targetName = UnitSpellTargetName(unit)
    state.targetNameAllowed = true
    state.targetName = targetName
    if UnitSpellTargetClass then
        state.targetClass = UnitSpellTargetClass(unit)
    end

    return state.targetName, state.targetClass, true
end

if not Engine.BuildCastState then
    Engine.BuildCastState = function(unit, previousState)
        return Engine:BuildState(unit, previousState)
    end
end

if not Engine.ResolveCastbarTargetInfo then
    Engine.ResolveCastbarTargetInfo = function(state)
        return Engine:ResolveTargetInfo(state)
    end
end

if not Engine.GetCastbarEngine then
    Engine.GetCastbarEngine = function()
        return Engine
    end
end
