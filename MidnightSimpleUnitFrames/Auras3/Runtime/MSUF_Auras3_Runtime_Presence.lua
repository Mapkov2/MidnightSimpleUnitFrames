-- Auras3 runtime: Presence.
-- Group token generation, connection/phase and out-of-combat presence state. Presence hides output without interrupting native incremental tracking.
-- Target and focus owners take a separate visibility/phase gate on Blizzard's enable flag.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
MSUF.Auras3RuntimeFactories.Presence = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local Runtime = A3.Runtime
local Identity = Runtime.Identity
local Presence = Runtime.Presence
local IdentityRefresh = Runtime.IdentityRefresh
local SpellIndicatorsRuntime = A3.SpellIndicators
local pairs = pairs
local type = type
local RunNextFrame = dependencies.Platform.RunNextFrame
local InCombat = dependencies.Platform.InCombat
local IsLiveGroupAuraFrame = dependencies.Identity.IsLiveGroupAuraFrame
local SetAssistAlpha = dependencies.Identity.SetAssistAlpha
local UpdateAuraGroupEffectiveFilters = dependencies.Containers.UpdateAuraGroupEffectiveFilters
local UpdateAuraSlotEffectiveFilters = dependencies.Containers.UpdateAuraSlotEffectiveFilters
local UpdatePriorityGroupFilters = dependencies.Containers.UpdatePriorityGroupFilters
local issecretvalue = dependencies.Platform.issecretvalue

-- Group Aura presence is deliberately independent from geometric range and
-- from identity-filter permission.  Unknown state remains visible; only hard,
-- distance-independent negatives hide the output.  Native AuraContainers stay
-- shown and enabled so Blizzard can continue delivering incremental UNIT_AURA
-- updates while another party member is in a different instance.
Presence.ReadGroupAuraPresenceMapID = function(unit)
    local unitPosition = UnitPosition
    if type(unitPosition) ~= "function" then return nil, false end
    local _, _, _, mapID = unitPosition(unit)
    if issecretvalue(mapID) == true or type(mapID) ~= "number" or mapID <= 0 then
        return nil, false
    end
    return mapID, true
end

Presence.ApplyGroupAuraPresenceFrame = function(frame, present, unit, revision)
    if not IsLiveGroupAuraFrame(frame) or type(present) ~= "boolean" then return false end
    frame._msufA3GroupAuraPresenceVisible = present
    frame._msufA3GroupAuraPresenceUnit = unit
    frame._msufA3GroupAuraPresenceRevision = revision
    local root = frame.Auras
    local any = false
    if root and root._msufA3NativeRoot == true and root.SetAlphaFromBoolean then
        root:SetAlphaFromBoolean(present, 1, 0)
        any = true
    elseif root and root._msufA3NativeRoot == true and root.SetAlpha then
        root:SetAlpha(present and 1 or 0)
        any = true
    end
    any = SpellIndicatorsRuntime.ApplyGroupPresenceGate(frame, present) or any
    return any
end

Presence.ApplyGroupAuraPresenceContainer = function(container, present, assistState)
    if not container or type(present) ~= "boolean" then return false end
    local outputVisible = present
    if outputVisible and Identity.ContainerOwnsGroupAuraAssistGate(container) then
        outputVisible = assistState ~= nil and assistState.assistKnown == true
            and assistState.dirty ~= true
            and Identity.GroupAuraAssistOwnerVisible(container, assistState.canAssist)
    end
    local config = container._msufA3NativeLaneConfig
    local trueAlpha = container._msufA3GroupSlotsRoot == true
        and 1 or type(config) == "table" and (config.alpha or 1) or 1
    return SetAssistAlpha(container, outputVisible == true, trueAlpha)
end

Presence.ApplyGroupAuraPresenceStateToUnit = function(unit, present, revision)
    local byUnit = A3._directIdentityAuraContainers
    local containers = byUnit and byUnit[unit]
    if not containers or type(present) ~= "boolean" then return false end
    local assistState = A3._groupAuraAssistState and A3._groupAuraAssistState[unit]
    local parents, any = {}, false
    for container in pairs(containers) do
        local parentFrame = container and container._msufA3ParentFrame
        if IsLiveGroupAuraFrame(parentFrame) then
            if parents[parentFrame] ~= true then
                parents[parentFrame] = true
                any = Presence.ApplyGroupAuraPresenceFrame(
                    parentFrame, present, unit, revision) or any
            end
            any = Presence.ApplyGroupAuraPresenceContainer(
                container, present, assistState) or any
        end
    end
    return any
end

Presence.GroupAuraPresenceUnitHasOwners = function(unit)
    local counts = A3._directIdentityGroupOwnerCounts
    return counts ~= nil and (counts[unit] or 0) > 0
end

Presence.EnsureGroupAuraPresenceState = function(unit, allowUnregistered)
    if issecretvalue(unit) == true or type(unit) ~= "string" or unit == "" then return nil end
    if unit ~= "player" and not Identity.IsGroupUnitToken(unit) then return nil end
    if allowUnregistered ~= true and not Presence.GroupAuraPresenceUnitHasOwners(unit) then
        local states = A3._groupAuraPresenceState
        if states then states[unit] = nil end
        return nil
    end
    local states = A3._groupAuraPresenceState
    if not states then
        states = {}
        A3._groupAuraPresenceState = states
    end
    local state = states[unit]
    if not state then
        state = { revision = 0 }
        states[unit] = state
    end
    return state
end

local function GroupAuraPresenceDerivedValue(state)
    return not (state.awaitingFullPresence == true or state.disabled == true
        or state.mapMismatch == true or state.phaseAbsent == true
        or state.otherParty == true or state.offline == true)
end

Presence.CommitGroupAuraPresenceState = function(unit, state, forceApply)
    if not state then return false end
    local hadState = state.initialized == true
    local previous = state.present ~= false
    local present = unit == "player" or GroupAuraPresenceDerivedValue(state)
    state.initialized = true
    state.present = present
    local changed = hadState ~= true or previous ~= present
    if changed then state.revision = (state.revision or 0) + 1 end
    if changed or forceApply == true then
        return Presence.ApplyGroupAuraPresenceStateToUnit(unit, present, state.revision)
    end
    return true
end

-- Token generations must remain live in combat so a reused raidN/partyN slot
-- can never inherit the previous member's absence latches.  This path reads no
-- map, phase, other-party, or connection state.
-- The client sends no UNIT_AURA when a slot changes hands, so its containers read
-- it again at once: Blizzard merges that with a rebind in the same frame.
local function RefreshGroupAuraPresenceGUID(unit, state, resetUnknown)
    local unitGUID = UnitGUID
    if type(unitGUID) ~= "function" then return end
    local guid = unitGUID(unit)
    if issecretvalue(guid) == true then
        -- Nobody can tell whether it is still the same member.
        IdentityRefresh.DirectIdentityRefreshUnit(unit)
        return
    end
    if type(guid) ~= "string" then return end
    if state.guidKnown == true then
        if state.guid == guid then return end
        IdentityRefresh.DirectIdentityRefreshUnit(unit)
    end
    if state.initialized == true and (state.guidKnown == true or resetUnknown) then
        state.disabled = nil
        state.mapMismatch = nil
        state.phaseAbsent = nil
        state.otherParty = nil
        state.offline = nil
        state.awaitingFullPresence = nil
    end
    state.guid = guid
    state.guidKnown = true
end

Presence.UpdateGroupAuraPresenceIdentityState = function(unit, forceApply, allowUnregistered)
    local state = Presence.EnsureGroupAuraPresenceState(unit, allowUnregistered)
    if not state then return false end
    if unit == "player" then
        state.guid = nil
        state.guidKnown = true
        state.awaitingFullPresence = nil
    else
        RefreshGroupAuraPresenceGUID(unit, state, true)
    end
    return Presence.CommitGroupAuraPresenceState(unit, state, forceApply)
end

Presence.UpdateAllGroupAuraPresenceIdentityStates = function()
    local any = false
    for unit, count in pairs(A3._directIdentityGroupOwnerCounts or {}) do
        if count > 0 then
            any = Presence.UpdateGroupAuraPresenceIdentityState(unit, false) or any
        end
    end
    return any
end

-- Phase and connection are combat-relevant hard states.  Their narrow readers
-- intentionally do not consult UnitPosition or UnitInOtherParty; those 6.07
-- presence checks are owned exclusively by the OOC full reconciliation below.
Presence.UpdateGroupAuraPresencePhaseState = function(unit, forceApply, allowUnregistered)
    local state = Presence.EnsureGroupAuraPresenceState(unit, allowUnregistered)
    if not state then return false end
    if unit == "player" then return Presence.CommitGroupAuraPresenceState(unit, state, forceApply) end
    -- UnitPhaseReason is SecretWhenUnitIdentityRestricted: assign its result
    -- first, and test it only after issecretvalue says it is plain.
    local unitPhaseReason = UnitPhaseReason
    local phaseReason = nil
    if type(unitPhaseReason) == "function" then phaseReason = unitPhaseReason(unit) end
    if issecretvalue(phaseReason) ~= true then
        state.phaseAbsent = phaseReason ~= nil or nil
    end
    return Presence.CommitGroupAuraPresenceState(unit, state, forceApply)
end

Presence.UpdateAllGroupAuraPresencePhaseStates = function()
    local any = false
    for unit, count in pairs(A3._directIdentityGroupOwnerCounts or {}) do
        if count > 0 then
            any = Presence.UpdateGroupAuraPresencePhaseState(unit, false) or any
        end
    end
    return any
end

Presence.UpdateGroupAuraPresenceConnectionState = function(
    unit, connectedPayload, forceApply, allowUnregistered)
    local state = Presence.EnsureGroupAuraPresenceState(unit, allowUnregistered)
    if not state then return false end
    if unit == "player" then return Presence.CommitGroupAuraPresenceState(unit, state, forceApply) end
    local wasOffline = state.offline == true
    if issecretvalue(connectedPayload) ~= true and type(connectedPayload) == "boolean" then
        state.offline = connectedPayload == false or nil
    elseif type(UnitIsConnected) == "function" then
        local connected = UnitIsConnected(unit)
        if issecretvalue(connected) ~= true and type(connected) == "boolean" then
            state.offline = connected == false or nil
        end
    end
    -- A phase reason read while the unit was offline says nothing about it now:
    -- Blizzard's party frame asks a connected unit only.
    if wasOffline and state.offline ~= true then
        return Presence.UpdateGroupAuraPresencePhaseState(unit, forceApply, allowUnregistered)
    end
    return Presence.CommitGroupAuraPresenceState(unit, state, forceApply)
end

Presence.UpdateGroupAuraPresenceState = function(
    unit, checkIdentity, forceApply, playerMapID, playerMapKnown, allowUnregistered)
    local state = Presence.EnsureGroupAuraPresenceState(unit, allowUnregistered)
    if not state then return false end
    -- Full presence is a cold OOC operation.  Seed/rebind/world callbacks can
    -- reach this function during combat; retain/apply the cached gate, update
    -- only token identity, and merge one post-combat reconciliation request.
    if InCombat() then
        local needsInitialFullPresence = state.initialized ~= true
        if checkIdentity == true or needsInitialFullPresence then
            Presence.UpdateGroupAuraPresenceIdentityState(unit, false, allowUnregistered)
            state = A3._groupAuraPresenceState and A3._groupAuraPresenceState[unit] or state
        end
        if forceApply == true then
            Presence.ApplyGroupAuraPresenceStateToUnit(unit, state.present ~= false, state.revision or 0)
        end
        if type(Presence.ScheduleGroupAuraPresenceRefreshAll) == "function" then
            Presence.ScheduleGroupAuraPresenceRefreshAll(checkIdentity, false)
        end
        return true
    end

    if checkIdentity == true or state.initialized ~= true then
        Presence.UpdateGroupAuraPresenceIdentityState(unit, false, allowUnregistered)
        state = A3._groupAuraPresenceState and A3._groupAuraPresenceState[unit] or state
    end
    if unit == "player" then
        state.mapMismatch = nil
        state.phaseAbsent = nil
        state.otherParty = nil
        state.offline = nil
        state.disabled = nil
        state.awaitingFullPresence = nil
    else
        if playerMapKnown == nil then
            playerMapID, playerMapKnown = Presence.ReadGroupAuraPresenceMapID("player")
        end
        local unitMapID, unitMapKnown = Presence.ReadGroupAuraPresenceMapID(unit)
        state.mapMismatch = playerMapKnown == true and unitMapKnown == true
            and playerMapID ~= unitMapID or nil

        local unitPhaseReason = UnitPhaseReason
        local phaseReason = nil
        if type(unitPhaseReason) == "function" then phaseReason = unitPhaseReason(unit) end
        state.phaseAbsent = issecretvalue(phaseReason) ~= true and phaseReason ~= nil or nil

        -- Blizzard checks this before its other party-frame not-present
        -- reasons. It is the dedicated signal for a member that is currently
        -- inside a different instance group, including same-map copies where
        -- mapID and phase alone cannot distinguish presence.
        local unitInOtherParty = UnitInOtherParty
        local inOtherParty = type(unitInOtherParty) == "function"
            and unitInOtherParty(unit) or nil
        state.otherParty = issecretvalue(inOtherParty) ~= true
            and type(inOtherParty) == "boolean" and inOtherParty == true or nil

        local unitIsConnected = UnitIsConnected
        local connected
        if type(unitIsConnected) == "function" then connected = unitIsConnected(unit) end
        state.offline = issecretvalue(connected) ~= true
            and type(connected) == "boolean" and connected == false or nil
        state.awaitingFullPresence = nil
    end
    return Presence.CommitGroupAuraPresenceState(unit, state, forceApply)
end

-- Combat never reaches the full reader, so a latch that waits for it would hide
-- a returned member for the rest of the fight. The two combat-live readers
-- answer instead; map and other-party keep their last out-of-combat value.
local function ReleaseGroupAuraPresenceLatch(unit, state)
    Presence.UpdateGroupAuraPresenceConnectionState(unit, nil, false, true)
    state.awaitingFullPresence = nil
    return Presence.UpdateGroupAuraPresencePhaseState(unit, false, true)
end

Presence.SetGroupAuraPresenceDisabled = function(unit, disabled, deferReveal)
    if issecretvalue(unit) == true or not Identity.IsGroupUnitToken(unit)
        or (not Presence.GroupAuraPresenceUnitHasOwners(unit)
            and (A3._directIdentityGroupOwnerCount or 0) <= 0) then return false end
    -- PARTY_MEMBER_DISABLE can precede the secure child's final registration.
    -- Keep one bounded token hint without invoking the cold presence reader;
    -- the later owner seed consumes this state immediately.
    local state = Presence.EnsureGroupAuraPresenceState(unit, true)
    if not state then return false end
    state.memberEventRevision = (state.memberEventRevision or 0) + 1
    local wasDisabled = state.disabled == true
    -- Bind the hint before committing visibility, even when a roster refresh is still queued.
    if disabled == true and unit ~= "player" then RefreshGroupAuraPresenceGUID(unit, state, false) end
    state.disabled = disabled == true or nil
    state.initialized = true
    if disabled == true then
        state.awaitingFullPresence = nil
    elseif deferReveal == true and (wasDisabled or state.present == false) then
        -- ENABLE is an invalidation, not proof that the unit has returned to
        -- this instance. Keep the previous fail-closed output until the
        -- coalesced reader has refreshed map, phase and connection state.
        state.awaitingFullPresence = true
        if InCombat() then
            ReleaseGroupAuraPresenceLatch(unit, state)
        else
            Presence.CommitGroupAuraPresenceState(unit, state, false)
        end
        return true
    end
    Presence.CommitGroupAuraPresenceState(unit, state, false)
    -- A valid directional hint may precede the owner's secure-header
    -- registration, so retaining state counts as success without an alpha sink.
    return true
end

Presence.InvalidateSingleGroupAuraPresenceDisabled = function()
    local states = A3._groupAuraPresenceState
    if not states then return false end
    local candidate
    for unit, state in pairs(states) do
        if state and state.disabled == true and Presence.GroupAuraPresenceUnitHasOwners(unit) then
            if candidate ~= nil then
                -- A restricted ENABLE payload cannot identify which of several
                -- absent members returned. Keep all fail-closed rather than
                -- revealing an unrelated same-map instance member.
                return false
            end
            candidate = unit
        end
    end
    if candidate == nil then return false end
    states[candidate].disabled = nil
    return true
end

Presence.CaptureSingleGroupAuraPresenceDisabled = function()
    local states = A3._groupAuraPresenceState
    local candidate, revision, candidateState
    for unit, state in pairs(states or {}) do
        if state and state.disabled == true and Presence.GroupAuraPresenceUnitHasOwners(unit) then
            if candidate ~= nil then
                candidate = nil
                break
            end
            candidate = unit
            candidateState = state
            revision = state.memberEventRevision or 0
        end
    end
    A3._groupAuraPresenceRefreshAllEnableCandidate = candidate
    A3._groupAuraPresenceRefreshAllEnableCandidateRevision = candidate and revision or nil
    A3._groupAuraPresenceRefreshAllEnableCandidateState = candidate and candidateState or nil
    return candidate ~= nil
end

Presence.InvalidateCapturedGroupAuraPresenceDisabled = function()
    local unit = A3._groupAuraPresenceRefreshAllEnableCandidate
    local revision = A3._groupAuraPresenceRefreshAllEnableCandidateRevision
    local capturedState = A3._groupAuraPresenceRefreshAllEnableCandidateState
    A3._groupAuraPresenceRefreshAllEnableCandidate = nil
    A3._groupAuraPresenceRefreshAllEnableCandidateRevision = nil
    A3._groupAuraPresenceRefreshAllEnableCandidateState = nil
    local state = unit and A3._groupAuraPresenceState
        and A3._groupAuraPresenceState[unit]
    if not state or state ~= capturedState or state.disabled ~= true
        or (state.memberEventRevision or 0) ~= revision then
        return false
    end
    state.disabled = nil
    return true
end

Presence.FlushScheduledGroupAuraPresenceRefreshAll = function()
    A3._groupAuraPresenceRefreshAllTimerPending = nil
    if A3._groupAuraPresenceRefreshAllPending ~= true then return false end
    -- A roster or ENABLE event queued just before the pull still needs its
    -- combat-safe pass. Keep the full presence request for regen.
    local roster = A3._groupAuraRosterIdentityPending
    A3._groupAuraRosterIdentityPending = nil
    if InCombat() then
        if roster then
            Presence.UpdateAllGroupAuraPresenceIdentityStates()
            Identity.ScheduleGroupAuraAssistRefreshAll(true, false)
        end
        for unit, state in pairs(A3._groupAuraPresenceState or {}) do
            if state.awaitingFullPresence == true then ReleaseGroupAuraPresenceLatch(unit, state) end
        end
        return false
    end
    A3._groupAuraPresenceRefreshAllPending = nil
    local checkIdentity = A3._groupAuraPresenceRefreshAllCheckIdentity == true
    local checkAssist = A3._groupAuraPresenceRefreshAllCheckAssist == true
    local invalidateSingleDisabled =
        A3._groupAuraPresenceRefreshAllEnableCandidate ~= nil
    A3._groupAuraPresenceRefreshAllCheckIdentity = nil
    A3._groupAuraPresenceRefreshAllCheckAssist = nil
    if invalidateSingleDisabled then
        Presence.InvalidateCapturedGroupAuraPresenceDisabled()
    end
    local playerMapID, playerMapKnown = Presence.ReadGroupAuraPresenceMapID("player")
    local any = false
    for unit, count in pairs(A3._directIdentityGroupOwnerCounts or {}) do
        if count > 0 then
            any = Presence.UpdateGroupAuraPresenceState(
                unit, checkIdentity, false, playerMapID, playerMapKnown) or any
        end
    end
    if checkAssist then
        any = Identity.UpdateAllGroupAuraAssistStates(checkIdentity, false) or any
    end
    return any
end

Presence.QueueGroupAuraPresenceRefreshAllFlush = function()
    if A3._groupAuraPresenceRefreshAllPending ~= true
        or A3._groupAuraPresenceRefreshAllTimerPending == true
        or InCombat() then return false end
    A3._groupAuraPresenceRefreshAllTimerPending = true
    RunNextFrame(Presence.FlushScheduledGroupAuraPresenceRefreshAll)
    return true
end

Presence.ScheduleGroupAuraPresenceRefreshAll = function(checkIdentity, checkAssist)
    if (A3._directIdentityGroupOwnerCount or 0) <= 0 then return false end
    if checkIdentity == true then A3._groupAuraPresenceRefreshAllCheckIdentity = true end
    if checkAssist == true then A3._groupAuraPresenceRefreshAllCheckAssist = true end
    A3._groupAuraPresenceRefreshAllPending = true
    Presence.QueueGroupAuraPresenceRefreshAllFlush()
    return true
end

Presence.SeedGroupAuraPresenceGate = function(frame, fallbackUnit, cachedOnly)
    if not IsLiveGroupAuraFrame(frame) then return false end
    local unit = frame.MSUFUnitKey
    if issecretvalue(unit) == true or type(unit) ~= "string" or unit == "" then
        unit = fallbackUnit
        if issecretvalue(unit) == true or type(unit) ~= "string" or unit == "" then return false end
    end
    if unit ~= "player" and not Identity.IsGroupUnitToken(unit) then return false end
    local state = A3._groupAuraPresenceState and A3._groupAuraPresenceState[unit]
    if cachedOnly ~= true or not (state and state.initialized == true) then
        Presence.UpdateGroupAuraPresenceState(unit, true, false, nil, nil, true)
        state = A3._groupAuraPresenceState and A3._groupAuraPresenceState[unit]
    end
    local present = not state or state.present ~= false
    local revision = state and state.revision or 0
    local any = Presence.ApplyGroupAuraPresenceFrame(frame, present, unit, revision)
    -- The primary SecureGroupHeader AuraContainer can be a direct child of the
    -- member frame instead of frame.Auras. Re-apply the cached state to every
    -- registered owner after config/rebind so that container cannot bypass the
    -- root gate during its first visible frame.
    if Presence.GroupAuraPresenceUnitHasOwners(unit) then
        any = Presence.ApplyGroupAuraPresenceStateToUnit(unit, present, revision) or any
    end
    return any
end

-- Unit-frame presence for target and focus. A target or focus out of the
-- client's view (another zone, past the visibility range) or in another phase
-- can still deliver aura data that no longer matches the native buttons, so
-- their icons and tooltips disagree. Such a unit's owners are switched off with
-- Blizzard's own enable flag: SetEnabled(false) drops their UNIT_AURA
-- registration and releases every button (no icon, no tooltip, no parse while
-- away); SetEnabled(true) on return is Blizzard's full reparse. Only a plain
-- negative hides: a cleared token or a secret answer keeps the owners as they
-- are. Group frames keep their own gate above; Spell Indicator roots are left
-- alone because their reminder placeholders would read an emptied container as
-- a missing aura. The reader runs on target/focus/world edges and on rare unit
-- events only; UNIT_AURA is observed just for a unit that is away, as its
-- return probe, so a present unit adds nothing per aura.
-- UNIT_CTR_OPTIONS carries Chromie Time phase edges, as on Blizzard's phase icons.
local UNIT_PRESENCE_EVENTS = {
    "UNIT_PHASE", "UNIT_CTR_OPTIONS", "UNIT_CONNECTION", "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED",
}
local CreateFrame = dependencies.Platform.CreateFrame

local function UnitPresenceGatesOwner(container)
    return container._msufA3SpellIndicatorRoot ~= true
        and not IsLiveGroupAuraFrame(container._msufA3ParentFrame)
end

local function UnitPresenceAbsent(unit)
    local absent = A3._unitAuraPresenceAbsent
    return absent ~= nil and absent[unit] == true
end

-- False only for a unit that exists and is plainly out of view or phased.
Presence.ReadUnitAuraPresent = function(unit)
    local visible = UnitIsVisible(unit)
    if issecretvalue(visible) == true then return true end
    if visible ~= false then
        -- UnitPhaseReason is SecretWhenUnitIdentityRestricted.
        local phaseReason = UnitPhaseReason(unit)
        return issecretvalue(phaseReason) == true or phaseReason == nil
    end
    local exists = UnitExists(unit)
    return issecretvalue(exists) == true or exists ~= true
end

-- The enable flag every registration path gives a native owner of a unit.
Presence.UnitAuraOwnerPresent = function(container)
    local unit = container and container.unit
    if unit == nil or not UnitPresenceAbsent(unit) then return true end
    return not UnitPresenceGatesOwner(container)
end

local function ApplyUnitAuraPresence(unit)
    local byUnit = A3._directIdentityAuraContainers
    local containers = byUnit and byUnit[unit]
    if not containers then return false end
    local present = not UnitPresenceAbsent(unit)
    -- A returning unit re-reads its identity: the cached UnitCanAssist answer
    -- was taken while it was away and may be unknown or stale. Exact-ID owners
    -- then take the same hide/enable/reveal pass as a target change.
    local identityState = present and Identity.RefreshUnitAuraIdentityState(unit) or nil
    local any = false
    for container in pairs(containers) do
        if container._msufA3NativeRegistered == true and UnitPresenceGatesOwner(container) then
            if present and container._msufA3DirectIdentityUnitGated == true then
                Identity.SetUnitAuraIdentityOwnerReady(container, identityState and identityState.canAssist, false)
            else
                container:SetEnabled(present)
            end
            any = true
        end
    end
    if identityState and identityState.assistKnown == true then
        Identity.ScheduleUnitAuraIdentityReveal(unit, identityState.revision)
    end
    return any
end

local function UnitPresenceKey(hasTarget, hasFocus)
    if hasTarget then return hasFocus and "both" or "target" end
    return hasFocus and "focus" or nil
end

local function RegisterUnitPresenceEvent(frame, event, key)
    frame:UnregisterEvent(event)
    if key == "both" then
        frame:RegisterUnitEvent(event, "target", "focus")
    elseif key ~= nil then
        frame:RegisterUnitEvent(event, key)
    end
end

local function SyncUnitAuraPresenceProbe()
    local frame = A3._unitAuraPresenceFrame
    if not frame then return false end
    local key = UnitPresenceKey(UnitPresenceAbsent("target"), UnitPresenceAbsent("focus"))
    if A3._unitAuraPresenceProbeKey == key then return false end
    A3._unitAuraPresenceProbeKey = key
    RegisterUnitPresenceEvent(frame, "UNIT_AURA", key)
    return true
end

Presence.UpdateUnitAuraPresence = function(unit)
    if unit ~= "target" and unit ~= "focus" then return false end
    local byUnit = A3._directIdentityAuraContainers
    if not (byUnit and byUnit[unit]) then return false end
    local away = not Presence.ReadUnitAuraPresent(unit)
    if away == UnitPresenceAbsent(unit) then return false end
    local absent = A3._unitAuraPresenceAbsent
    if not absent then
        absent = {}
        A3._unitAuraPresenceAbsent = absent
    end
    absent[unit] = away or nil
    ApplyUnitAuraPresence(unit)
    SyncUnitAuraPresenceProbe()
    return true
end

Presence.UpdateAllUnitAuraPresence = function()
    local any = Presence.UpdateUnitAuraPresence("target")
    return Presence.UpdateUnitAuraPresence("focus") or any
end

local function OnUnitPresenceEvent(_, _, unit)
    if issecretvalue(unit) == true then
        Presence.UpdateAllUnitAuraPresence()
        return
    end
    Presence.UpdateUnitAuraPresence(unit)
end

-- Follows the identity topology: the rare unit events stay registered exactly
-- while target or focus have native owners, and a unit that loses its owners
-- drops its presence state.
Presence.SyncUnitAuraPresenceEvents = function(hasTarget, hasFocus)
    hasTarget, hasFocus = hasTarget == true, hasFocus == true
    local key = UnitPresenceKey(hasTarget, hasFocus)
    if A3._unitAuraPresenceEventKey == key then return false end
    local frame = A3._unitAuraPresenceFrame
    if not frame then
        if key == nil then return false end
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", OnUnitPresenceEvent)
        A3._unitAuraPresenceFrame = frame
    end
    A3._unitAuraPresenceEventKey = key
    for i = 1, #UNIT_PRESENCE_EVENTS do
        RegisterUnitPresenceEvent(frame, UNIT_PRESENCE_EVENTS[i], key)
    end
    local absent = A3._unitAuraPresenceAbsent
    if absent then
        if not hasTarget then absent.target = nil end
        if not hasFocus then absent.focus = nil end
    end
    if hasTarget then Presence.UpdateUnitAuraPresence("target") end
    if hasFocus then Presence.UpdateUnitAuraPresence("focus") end
    SyncUnitAuraPresenceProbe()
    return true
end

local function SyncCuratedBigDefensiveContainer(container)
    local config = container and container._msufA3NativeLaneConfig
    if not config then return false end
    local changed = false
    if container._msufA3GroupSlotsRoot == true then
        local slotLanes = config.slotLanes
        for i = 1, slotLanes and #slotLanes or 0 do
            local lane = slotLanes[i]
            if lane and lane._msufA3BigDefensiveFilter then
                changed = UpdateAuraSlotEffectiveFilters(container, lane) or changed
            end
        end
        local flowLane = config.flowLane
        if flowLane and flowLane._msufA3BigDefensiveFilter then
            changed = UpdateAuraGroupEffectiveFilters(container, flowLane) or changed
        end
    elseif config._msufA3BigDefensiveFilter then
        if container._msufA3StandaloneAuraSlot == true then
            changed = UpdateAuraSlotEffectiveFilters(container, config)
        elseif container._msufA3PriorityAuraGroups == true then
            changed = UpdatePriorityGroupFilters(container, config)
        else
            changed = UpdateAuraGroupEffectiveFilters(container, config)
        end
    elseif container._msufA3SpellIndicatorRoot == true then
        local slots = container._msufA3SpellIndicatorButtonSlots
        for i = 1, #slots do
            local slot = slots[i]
            if slot._msufA3BigDefensiveFilter then
                changed = UpdateAuraSlotEffectiveFilters(container, slot, slot.slotKey,
                    container._msufA3SpellIndicatorSlotFilterStrings,
                    container._msufA3SpellIndicatorSlotCandidateFilterSignatures) or changed
            end
        end
    end
    return changed
end
Presence.SyncCuratedBigDefensiveContainer = SyncCuratedBigDefensiveContainer

local exports = {
    SyncCuratedBigDefensiveContainer = SyncCuratedBigDefensiveContainer,
}
for name, value in pairs(exports) do Presence[name] = value end
return Presence
end
