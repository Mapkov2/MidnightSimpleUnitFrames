-- Auras3 runtime: NativeApply.
-- Container retirement/reuse and configuration application. Keep ownership changes atomic and preserve native handoff, geometry and protected-click
-- retirement contracts.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Auras3/Runtime/MSUF_Auras3_Runtime_NativeApply.lua")
MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
local tostring, type = tostring, type
local function RebindCommittedOwners(A3, root, keys, oldUnit, unit)
    local NativeApply = A3.Runtime.NativeApply
    for i = 1, #keys do
        local container = root[keys[i]]
        if container and container.unit == oldUnit then
            local configs = container._msufA3NativeButtonConfigs
            if configs then
                for j = 1, #configs do
                    local config = configs[j]
                    if config.unit == oldUnit then config.unit = unit end
                end
            end
            local slots = container._msufA3SpellIndicatorButtonSlots
            if slots then
                for j = 1, #slots do
                    if slots[j].unit == oldUnit then slots[j].unit = unit end
                end
            end
            NativeApply.RebindNativeContainerUnit(container, unit)
        end
    end
end

-- Pooled identity keeps following the secure roster while only visual apply
-- waits for colour commit. Callback configs are private copies; shared compiled
-- cache entries and committed visual snapshots remain immutable.
local function RebindColorInteraction(A3, frame, cfg, owners)
    local IdentityTopology, Identity, Presence = A3.Runtime.IdentityTopology, A3.Runtime.Identity, A3.Runtime.Presence
    local root = frame.Auras
    local unit = cfg.unit or frame.MSUFUnitKey
    if root.unit == unit then return true end
    local oldUnit = root.unit
    IdentityTopology.BeginDirectIdentityEventTopologyBatch()
    Presence.SeedGroupAuraPresenceGate(frame, unit, false)
    RebindCommittedOwners(A3, root, owners.NORMAL_LANE_ROOT_KEYS, oldUnit, unit)
    local plan = owners.GetNativeOwnerPlan(root._msufA3Config)
    RebindCommittedOwners(A3, root, plan.keys, oldUnit, unit)
    RebindCommittedOwners(A3, root, owners.EFFECT_ROOT_KEYS, oldUnit, unit)
    root.unit, root._msufA3AppliedUnit = unit, unit
    Identity.SeedGroupAuraAssistGate(frame)
    Presence.SeedGroupAuraPresenceGate(frame, unit, true)
    IdentityTopology.EndDirectIdentityEventTopologyBatch()
    return true
end

local function UpdatePriorityGroupFilters(container, nativeFilter)
    if container._msufA3FilterString == nativeFilter then return end
    for _, groupKey in ipairs(container._msufA3PriorityGroupKeys) do
        container:SetAuraGroupFilterString(groupKey, nativeFilter)
    end
    container._msufA3FilterString = nativeFilter
end

local function UpdateNativeUnit(container, unit)
    local changed = container.unit ~= unit or (type(container.GetUnit) == "function" and container:GetUnit() ~= unit)
    container.unit = unit
    if changed and type(container.SetUnit) == "function" then
        container:SetUnit(unit)
    end
    return changed
end

-- Blizzard's container takes a new update request only after its last update ran to the end (DirtyPhaseMixin). One that an error
-- cuts off leaves it stuck: it keeps the icons of that moment and ignores everything after, UNIT_AURA included. A healthy one
-- answers a request by scheduling its update at once, so a stuck one shows itself right there. Buttons the lost update had
-- handed out cannot be taken back, so the container is replaced.
local function StuckContainers(Runtime, RunNextFrame, issecretvalue)
    -- Frames are never freed: a cause that cuts off every update must not build containers without end.
    local replacementsLeft = 32
    local list

    local function Replace()
        local stuck = list
        list = nil
        for i = 1, #stuck do
            local container = stuck[i]
            local root = container._msufA3Root
            container._msufA3Stuck = nil
            if replacementsLeft > 0 and root._msufA3Config and container:IsEnabled() then
                replacementsLeft = replacementsLeft - 1
                container._msufA3StructuralSignature = nil
                Runtime.NativeApply.ApplyConfig(root._msufA3ParentFrame, root._msufA3Config, "AURAS3_STUCK_CONTAINER")
            end
        end
    end

    -- Call right after a request or when the container comes on screen. The replacement waits for the next frame, because callers walk
    -- the registered containers.
    return function(container)
        -- A secure unit watch can show the frame with a secret mode. Only a readable Disabled mode proves it is stuck.
        local mode = container:GetOnUpdateMode()
        if issecretvalue(mode) or mode ~= 0 or container._msufA3Stuck then return end -- Enum.OnUpdateMode.Disabled
        container._msufA3Stuck = true
        if not list then
            list = {}
            RunNextFrame(Replace)
        end
        list[#list + 1] = container
    end
end

MSUF.Auras3RuntimeFactories.NativeApply = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local Runtime = A3.Runtime
local Containers = Runtime.Containers
local Identity = Runtime.Identity
local IdentityTopology = Runtime.IdentityTopology
local NativeApply = Runtime.NativeApply
local Presence = Runtime.Presence
local SpellIndicatorsRuntime = A3.SpellIndicators

local AURA_CONTAINER_ADDON = dependencies.Platform.AURA_CONTAINER_ADDON
local ApplyManagedAuraGroupLayout = dependencies.Containers.ApplyManagedAuraGroupLayout
local AuraSortEnums = dependencies.Sort.AuraSortEnums
local AuraSortSignature = dependencies.Sort.AuraSortSignature
local CanResizeAuraGroup = dependencies.Containers.CanResizeAuraGroup
local ConfigGen = dependencies.NativeContract.ConfigGen
local ConfigureNativeAuraContainer = dependencies.NativeContract.ConfigureNativeAuraContainer
local ConfigureStandaloneAuraDurationText = dependencies.DurationText.ConfigureStandaloneAuraDurationText
local CreateFrame = dependencies.Platform.CreateFrame
local CreateManagedNativeLane = dependencies.Containers.CreateManagedNativeLane
local CreateManagedNativeSlotLane = dependencies.Containers.CreateManagedNativeSlotLane
local CreateManagedPriorityNativeLane = dependencies.Containers.CreateManagedPriorityNativeLane
local CreateNativeAuraContainer = dependencies.Containers.CreateNativeAuraContainer

local CreateNativeDispelSensorRoot = dependencies.Containers.CreateNativeDispelSensorRoot
local CreateNativeGroupSlots = dependencies.Containers.CreateNativeGroupSlots
local EFFECT_ROOT_FIELDS = dependencies.OwnerConfig.EFFECT_ROOT_FIELDS
local EFFECT_ROOT_KEYS = dependencies.OwnerConfig.EFFECT_ROOT_KEYS
local EffectiveLaneFilters = dependencies.ConfigValues.EffectiveLaneFilters
local EnsureAuraGroupMaxFrameCount = dependencies.Containers.EnsureAuraGroupMaxFrameCount
local IsDeferBatchBlocked = dependencies.Containers.IsDeferBatchBlocked
local EnsureBlizzardAuraContainerLoaded = dependencies.Platform.EnsureBlizzardAuraContainerLoaded
local EnsureRoot = dependencies.NativeContract.EnsureRoot
local IsLiveGroupAuraFrame = dependencies.Identity.IsLiveGroupAuraFrame
local LaneLayoutSignature = dependencies.Signatures.LaneLayoutSignature
local GetNativeOwnerPlan = dependencies.OwnerConfig.GetNativeOwnerPlan
local LaneStructuralSignature = dependencies.Signatures.LaneStructuralSignature
local NativeOwnerSignature = dependencies.NativeContract.NativeOwnerSignature
local LaneTrackingSignature = dependencies.Signatures.LaneTrackingSignature

local ManagedLaneFrameLevel = dependencies.CustomConfig.ManagedLaneFrameLevel
local NORMAL_LANE_ROOT_KEYS = dependencies.OwnerConfig.NORMAL_LANE_ROOT_KEYS
local PrepareAuraButton = dependencies.ButtonVisuals.PrepareAuraButton
local RememberGroupOwner = dependencies.Containers.RememberGroupOwner
local ResolveFrameStrata = dependencies.Platform.ResolveFrameStrata
local ResolveLaneParentFrame = dependencies.CustomConfig.ResolveLaneParentFrame
local RootAppliedConfigIsCurrent = dependencies.NativeContract.RootAppliedConfigIsCurrent


local SetAssistAlpha = dependencies.Identity.SetAssistAlpha
local Shape = dependencies.Appearance.Shape
local SyncContainerGeometry = dependencies.ButtonVisuals.SyncContainerGeometry

local SyncDispelSensorRootGeometry = dependencies.Containers.SyncDispelSensorRootGeometry
local SyncFrameStrata = dependencies.Platform.SyncFrameStrata
local SyncGroupSlotsGeometry = dependencies.Containers.SyncGroupSlotsGeometry
local UpdateAuraGroupEffectiveFilters = dependencies.Containers.UpdateAuraGroupEffectiveFilters
local UpdateDispelSensorRootSlots = dependencies.Containers.UpdateDispelSensorRootSlots
local UpdateGroupFlowLane = dependencies.Containers.UpdateGroupFlowLane
local UpdateGroupLaneSlot = dependencies.Containers.UpdateGroupLaneSlot
local UsesStandaloneAuraSlot = dependencies.Signatures.UsesStandaloneAuraSlot
local ValidateNativeAuraButtonContract = dependencies.NativeContract.ValidateNativeAuraButtonContract
local VisualGen = dependencies.NativeContract.VisualGen

local ApplyLane, RecreateGroupSlots, RefreshAppliedNativeRoot, RegisterNativeContainer

RegisterNativeContainer = function(container, forceRefresh)
    if not container then return false end
    if forceRefresh ~= true and container._msufA3NativeRegistered == true then
        -- Reuse paths apply geometry after rebinding, which restores the lane's
        -- configured alpha. Re-seed only registered exact-ID Unit owners here
        -- so that cold layout/config work cannot expose the wrong polarity.
        if container._msufA3DirectIdentityUnitGated == true then
            Identity.SeedUnitAuraIdentityOwner(container, container.unit)
        elseif type(container.IsEnabled) == "function" and container:IsEnabled() == false
            and type(container.SetEnabled) == "function"
            and not IsLiveGroupAuraFrame(container._msufA3ParentFrame) then
            -- A Unit owner that lost its identity polarity keeps the disabled
            -- flag written by its last gate pass; ungated owners stay enabled
            -- unless their target/focus is out of view (Presence).
            container:SetEnabled(Presence.UnitAuraOwnerPresent(container))
        end
        return true
    end
    if not Containers.NativeContainerVisible(container) then
        container._msufA3NativeRegistrationPending = true
        return true
    end

    -- Enable the container so Blizzard registers it for UNIT_AURA on this unit
    -- (ShouldRegisterForEvents = IsVisible() and IsEnabled()). Without this the
    -- container never self-updates: a hidden->shown transition reparses via
    -- OnShow, but a same-token target swap or an aura expiring/refreshing does
    -- not, so content goes stale. Enabling routes all steady-state updates
    -- through the container's cheap incremental delta path (added/updated/
    -- removed) instead of an MSUF forced reparse. SetEnabled is a secure
    -- delegate (safe to call directly) and is idempotent. A target/focus that
    -- is out of view or phased registers its owners switched off (Presence).
    container:SetEnabled(Presence.UnitAuraOwnerPresent(container))
    -- The identity seed runs inside registration and may immediately disable an
    -- ineligible exact-ID owner. Mark lifecycle ownership first so that initial
    -- seed uses the same SetEnabled gate as every later identity refresh.
    container._msufA3NativeRegistered = true
    IdentityTopology.RegisterDirectIdentityRefreshContainer(container)
    container._msufA3NativeRegistrationPending = nil
    return true
end

NativeApply.UnregisterNativeContainer = function(container)
    if not container then return true end
    IdentityTopology.UnregisterDirectIdentityRefreshContainer(container)
    container:SetEnabled(false)
    container._msufA3NativeRegistered = nil
    container._msufA3NativeRegistrationPending = nil
    return true
end

NativeApply.RebindNativeContainerUnit = function(container, unit)
    if not (container and type(unit) == "string" and unit ~= "") then return false end
    local changed = UpdateNativeUnit(container, unit)
    IdentityTopology.RegisterDirectIdentityRefreshContainer(container)
    return changed
end

NativeApply.CreateNativeLane = function(root, lane, parentFrame)
    if not EnsureBlizzardAuraContainerLoaded() then
        A3.nativeAuraRuntimeAvailable = false
        A3._RecordNativeAuraRuntimeError(AURA_CONTAINER_ADDON .. " is not loaded: " .. tostring(A3.nativeAuraRuntimeLoadError or "unknown"))
        return nil
    end

    -- Blizzard sizes AuraContainers to their current visible contents. Keep the
    -- user-selected MSUF anchor on a fixed addon-owned host so that native
    -- layout can remain completely unwrapped without shifting right/bottom
    -- anchored lanes as aura counts change.
    parentFrame = ResolveLaneParentFrame(parentFrame, lane)
    local host = PixelLayoutRegion(CreateFrame("Frame", nil,
        lane and lane.portraitOverlay == true and (parentFrame._msufHealthVisualRoot or parentFrame) or root))
    if not host then return nil end
    -- Birth-order levels: the host receives its final strata/level BEFORE the
    -- container (and later its batch-created AuraButtons) are born as its
    -- children. Children spawn at parent level + 1, so the whole chain starts
    -- at the correct absolute level without ever needing a SetFrameLevel call
    -- on the sealed intrinsic objects. Layer/strata changes recreate the lane
    -- (tracking signature), which re-runs this birth ordering.
    if parentFrame then
        local hostStrata = ResolveFrameStrata(parentFrame, lane and lane.strata)
        if hostStrata then SyncFrameStrata(host, hostStrata) end
        if host.SetFrameLevel and parentFrame.GetFrameLevel then
            host:SetFrameLevel(ManagedLaneFrameLevel(parentFrame, lane))
        end
    end
    local function BuildOnHost()
        local container = CreateNativeAuraContainer(root, host)
        if not container then return nil end
        container._msufA3LayoutHost = host
        container._msufA3HostParented = true
        if UsesStandaloneAuraSlot(lane) then
            return CreateManagedNativeSlotLane(container, lane, parentFrame)
        end
        if lane and lane.customPriority == true then
            return CreateManagedPriorityNativeLane(container, lane, parentFrame)
        end
        return CreateManagedNativeLane(container, lane, parentFrame)
    end
    local wasBlocked = IsDeferBatchBlocked()
    local built = BuildOnHost()
    if not built and not wasBlocked and IsDeferBatchBlocked() then
        built = BuildOnHost()
    end
    if not built and host.Hide then host:Hide() end
    return built
end

NativeApply.HideLane = function(lane)
    if lane then
        lane._msufA3OutlineRetired = true
        NativeApply.UnregisterNativeContainer(lane)
        lane:Hide()
        if lane._msufA3LayoutHost and lane._msufA3LayoutHost.Hide then
            lane._msufA3LayoutHost:Hide()
        end
        local config = lane._msufA3NativeLaneConfig
        local holder = config and config.portraitOverlay == true and lane._msufA3ParentFrame
        if config and config.portraitPositionWhenDisabled == true then
            local frame = holder and (holder._msufUnitFrameOwner or (holder.GetParent and holder:GetParent()))
            local element = UF and UF.elements and UF.elements.Portrait
            if frame and element and type(element.ReleasePositionAnchor) == "function" then
                element.ReleasePositionAnchor(frame)
            end
        end
    end
end

NativeApply.NormalLaneForRootKey = function(lanes, rootKey)
    if type(lanes) ~= "table" or rootKey == nil then return nil end
    local order = A3._normalAuraLaneOrder
    for i = 1, #order do
        local lane = lanes[order[i]]
        if lane and lane.rootKey == rootKey then return lane end
    end
end

local function GroupSlotsOwnsLane(groupSlots, lane)
    if not (groupSlots and lane) then return false end
    local owned = groupSlots.allOwnedLaneKeys or groupSlots.ownedLaneKeys
    return owned and owned[lane.rootKey] == true or false
end

-- A frame is never freed, so retiring a container used to orphan it and its
-- batch of AuraButtons for good: every structural slider step and every lane
-- toggle built another one. Every retired owner (lane, dispel sensor, group
-- owner, Spell Indicator root, and all of them on HideState) is parked on its
-- root by structural signature instead, and the next apply that asks for that
-- signature takes it back through its ordinary reuse path. Parked containers
-- are hidden and disabled, so they receive no UNIT_AURA. Nothing is evicted:
-- Blizzard removes no AuraGroup or AuraSlot and seals each button after
-- initializeFrame, so a container only ever serves its own signature. A forced
-- recreate (PLAYER_ENTERING_WORLD's fresh duration objects) discards the one it
-- replaces and drops the key's park, which may hold containers from before it.
local function ParkNativeLane(root, key, container)
    local signature = container and container._msufA3StructuralSignature
    if signature == nil then return end
    local parked = root._msufA3ParkedLanes or {}
    root._msufA3ParkedLanes = parked
    parked[key] = parked[key] or {}
    parked[key][signature] = container
end

-- `discard` drops the container instead of parking it (a forced recreate).
local function RetireNativeLane(root, key, container, parentFrame, discard)
    NativeApply.HideLane(container)
    SpellIndicatorsRuntime.ReleaseContainerEffects(container, parentFrame)
    if discard ~= true then ParkNativeLane(root, key, container) end
    root[key] = nil
end

local function RestoreOutlineHosts(owner, frame)
    owner._msufA3OutlineRetired = nil
    local layoutHost = owner._msufA3LayoutHost
    if layoutHost and layoutHost._msufA3OutlineLane then
        dependencies.Platform.BindLaneHost(layoutHost, frame, layoutHost._msufA3OutlineLane)
    end
    local slots = owner._msufA3OutlineSlotLanes
    if slots then
        for key, slot in pairs(slots) do A3.ResolveOutlineSlotAnchor(frame, slot, key, owner) end
    end
end

-- Swaps the container parked under `signature` in for `current`, which
-- `retire` parks. Returns `current` when it already fits or none is parked.
local function ReviveNativeLane(root, key, current, signature, retire, parentFrame, forceRecreate)
    if forceRecreate == true and root._msufA3ParkedLanes then root._msufA3ParkedLanes[key] = nil end
    if forceRecreate == true or (current and current._msufA3StructuralSignature == signature) then return current end
    local pool = root._msufA3ParkedLanes and root._msufA3ParkedLanes[key]
    local parked = pool and pool[signature]
    if not parked then return current end
    pool[signature] = nil
    retire(root, key, current, parentFrame)
    root[key] = parked
    RestoreOutlineHosts(parked, parentFrame)
    -- The host carries the lane's geometry; showing it lets the reuse path register the container.
    if parked._msufA3LayoutHost then parked._msufA3LayoutHost:Show() end
    SpellIndicatorsRuntime.RelistContainerEffects(parked, parentFrame)
    if parked.UpdateAllAuras then
        parked:UpdateAllAuras()
        NativeApply.ReplaceIfStuck(parked)
    end
    return parked
end

NativeApply.HideNormalLaneContainers = function(root, lanes, parentFrame, groupSlots)
    if not root then return end
    for i = 1, #NORMAL_LANE_ROOT_KEYS do
        local key = NORMAL_LANE_ROOT_KEYS[i]
        local current = root[key]
        if current then
            local lane = NativeApply.NormalLaneForRootKey(lanes, key)
            if not (lane and lane.enabled == true) or GroupSlotsOwnsLane(groupSlots, lane) then
                RetireNativeLane(root, key, current, parentFrame)
            end
        end
    end
end

NativeApply.ApplyNormalLaneContainers = function(root, lanes, parentFrame, forceRecreate, groupSlots)
    NativeApply.HideNormalLaneContainers(root, lanes, parentFrame, groupSlots)
    if type(lanes) ~= "table" then return true, false end
    local ok, any = true, false
    local order = A3._normalAuraLaneOrder
    for i = 1, #order do
        local lane = lanes[order[i]]
        if lane and lane.enabled == true and not GroupSlotsOwnsLane(groupSlots, lane) then
            any = true
            if not ApplyLane(root, lane, parentFrame, forceRecreate) then ok = false end
        end
    end
    return ok, any
end

local function LaneOwnerSignature(lane, frame)
    local signature = lane._msufA3StructuralSignature or LaneStructuralSignature(lane)
    if lane.pandemicFrameEffect then return NativeOwnerSignature(lane, frame, signature) end
    return signature
end

-- hot path: kept whole (perf rule)
ApplyLane = function(root, lane, parentFrame, forceRecreate)
    if not (root and lane and lane.enabled) then return nil end
    local key = lane.rootKey
    local trackingSignature = lane._msufA3TrackingSignature or LaneTrackingSignature(lane)
    local structuralSignature = LaneOwnerSignature(lane, parentFrame)
    local layoutSignature = lane._msufA3LayoutSignature or LaneLayoutSignature(lane)
    local current = ReviveNativeLane(root, key, root[key], structuralSignature, RetireNativeLane, parentFrame, forceRecreate)
    local canReuse = forceRecreate ~= true and current and current._msufA3StructuralSignature == structuralSignature
        and (current._msufA3StandaloneAuraSlot == true or current._msufA3PriorityAuraGroups == true
            or CanResizeAuraGroup(current, current, lane.max))
    if canReuse then
        NativeApply.RebindNativeContainerUnit(current, lane.unit)
        if current._msufA3ManagedAuraGroups == true and Containers.FlowPixelRefreshDue(current, current) then
            Containers.RefreshFlowOwner(current, lane)
        end
        if current._msufA3StandaloneAuraSlot == true then
            UpdateGroupLaneSlot(current, lane)
        elseif current._msufA3PriorityAuraGroups == true then
            UpdatePriorityGroupFilters(current, lane.nativeFilter)
        else
            local layoutChanged = current._msufA3LayoutSignature ~= layoutSignature
            UpdateAuraGroupEffectiveFilters(current, lane)
            if not EnsureAuraGroupMaxFrameCount(current, current, current._msufA3ManagedGroupKey, lane.max) then
                canReuse = false
            end
            if canReuse then
                local sortSignature = AuraSortSignature(lane)
                if current._msufA3SortSignature ~= sortSignature then
                    local sortMethod, sortDirection = AuraSortEnums(lane)
                    current:SetAuraGroupSortMethod(current._msufA3ManagedGroupKey, sortMethod, sortDirection)
                    current._msufA3SortSignature = sortSignature
                end
                if layoutChanged then
                    ApplyManagedAuraGroupLayout(current, current._msufA3ManagedGroupKey, lane)
                end
            end
        end
        if canReuse then
            SyncContainerGeometry(current, lane, parentFrame)
            current:Show()
            if not RegisterNativeContainer(current) then return nil end
            current._msufA3TrackingSignature = trackingSignature
            current._msufA3StructuralSignature = structuralSignature
            current._msufA3LayoutSignature = layoutSignature
            if current._msufA3StandaloneAuraSlot == true then current._msufA3MaxFrameCount = 1 end
            return current
        end
    end
    local nativeFilter, _, candidateFilterSignature = EffectiveLaneFilters(lane)
    RetireNativeLane(root, key, current, parentFrame, forceRecreate == true)
    current = NativeApply.CreateNativeLane(root, lane, parentFrame)
    if current then
        current._msufA3TrackingSignature = trackingSignature
        current._msufA3StructuralSignature = structuralSignature
        current._msufA3LayoutSignature = layoutSignature
        current._msufA3MaxFrameCount = lane.max
        current._msufA3FilterString = nativeFilter
        current._msufA3CandidateFilterSignature = candidateFilterSignature
        root[key] = current
    end
    return current
end

local function ApplyDispelSensorRoot(root, sensorRoot, parentFrame, forceRecreate)
    if not (root and sensorRoot and sensorRoot.enabled == true and sensorRoot.sensorRoot == true) then return nil end
    local key = sensorRoot.rootKey or "DispelSensor"
    local structuralSignature = NativeOwnerSignature(sensorRoot, parentFrame)
    local layoutSignature = sensorRoot._msufA3LayoutSignature
    local current = ReviveNativeLane(root, key, root[key], structuralSignature, RetireNativeLane, parentFrame, forceRecreate)
    if forceRecreate ~= true and current and current._msufA3StructuralSignature == structuralSignature then
        NativeApply.RebindNativeContainerUnit(current, sensorRoot.unit)
        UpdateDispelSensorRootSlots(current, sensorRoot)
        SyncDispelSensorRootGeometry(current, sensorRoot, parentFrame)
        current:Show()
        if not RegisterNativeContainer(current) then return nil end
        current._msufA3StructuralSignature = structuralSignature
        current._msufA3LayoutSignature = layoutSignature
        return current
    end
    RetireNativeLane(root, key, current, parentFrame, forceRecreate == true)
    current = CreateNativeDispelSensorRoot(root, sensorRoot, parentFrame)
    if current then
        current._msufA3StructuralSignature = structuralSignature
        current._msufA3LayoutSignature = layoutSignature
        root[key] = current
    end
    return current
end

local function RetireGroupSlots(root, rootKey, current, parentFrame, discard)
    if current and current._msufA3SpellIndicatorRoot == true then
        local currentConfig = current._msufA3NativeLaneConfig
        SpellIndicatorsRuntime.HideRootMissing(
            parentFrame, currentConfig and currentConfig.spellIndicatorRoot, current)
    end
    RetireNativeLane(root, rootKey, current, parentFrame, discard)
end

local function ApplyGroupSlots(root, groupSlots, parentFrame, forceRecreate)
    if not (root and groupSlots) then return nil end
    local rootKey = groupSlots.rootKey or "GroupSlots"
    local structuralSignature = NativeOwnerSignature(groupSlots, parentFrame)
    local current = ReviveNativeLane(root, rootKey, root[rootKey], structuralSignature, RetireGroupSlots, parentFrame, forceRecreate)
    local parked = parentFrame and parentFrame._msufA3GroupOwners
        and parentFrame._msufA3GroupOwners[rootKey]
    if not current and parked and parked._msufA3StructuralSignature == structuralSignature then
        current = parked
        current._msufA3Root = root
        root[rootKey] = current
        RestoreOutlineHosts(current, parentFrame)
    end
    local headerContainer = parentFrame and parentFrame.AuraContainer
    if rootKey == "GroupSlots"
        and not current
        and headerContainer
        and headerContainer._msufA3GroupSlotsRoot == true
        and headerContainer._msufA3StructuralSignature == structuralSignature then
        current = headerContainer
        current._msufA3Root = root
        root[rootKey] = current
        RestoreOutlineHosts(current, parentFrame)
    end
    local canReuse = forceRecreate ~= true and current and current._msufA3StructuralSignature == structuralSignature
        and (not groupSlots.flowLane or CanResizeAuraGroup(current, current, groupSlots.flowLane.max))
        and (not groupSlots.trailingFlowLane
            or CanResizeAuraGroup(current, current._msufA3TrailingFlowGroup, groupSlots.trailingFlowLane.max))
    if canReuse then
        NativeApply.RebindNativeContainerUnit(current, groupSlots.unit)
        local spellRoot = groupSlots.spellIndicatorRoot
        if spellRoot then SpellIndicatorsRuntime.UpdateSlots(current, spellRoot) end
        local sensorRoot = groupSlots.sensorRoot
        if sensorRoot then
            UpdateDispelSensorRootSlots(current, sensorRoot)
        end
        local slotLanes = groupSlots.slotLanes
        if slotLanes then
            for i = 1, #slotLanes do UpdateGroupLaneSlot(current, slotLanes[i]) end
        end
        if groupSlots.flowLane and Containers.FlowPixelRefreshDue(current, current) then
            Containers.RefreshFlowOwner(current, groupSlots)
        end
        if groupSlots.flowLane and not UpdateGroupFlowLane(current, groupSlots.flowLane) then
            canReuse = false
        end
        if canReuse and groupSlots.trailingFlowLane
            and not UpdateGroupFlowLane(current, groupSlots.trailingFlowLane, current._msufA3TrailingFlowGroup) then
            canReuse = false
        end
        if canReuse then
            SyncGroupSlotsGeometry(current, groupSlots, parentFrame)
            if current._msufA3LayoutHost then current._msufA3LayoutHost:Show() end
            current:Show()
            if not RegisterNativeContainer(current) then return nil end
            RememberGroupOwner(parentFrame, rootKey, current)
            current._msufA3StructuralSignature = structuralSignature
            return current
        end
    end
    RetireGroupSlots(root, rootKey, root[rootKey], parentFrame, forceRecreate == true)
    current = CreateNativeGroupSlots(root, groupSlots, parentFrame)
    if current then
        current._msufA3StructuralSignature = structuralSignature
        root[rootKey] = current
        RememberGroupOwner(parentFrame, rootKey, current)
    end
    return current
end

RecreateGroupSlots = function(container)
    if not (container and container._msufA3GroupSlotsRoot == true) then return nil end
    local groupSlots = container._msufA3NativeLaneConfig
    local parentFrame = container._msufA3ParentFrame
    local root = container._msufA3Root or container:GetParent()
    if not (root and groupSlots and parentFrame) then return nil end
    local replacement = ApplyGroupSlots(root, groupSlots, parentFrame, true)
    if replacement then
        replacement._msufA3ForceManagedAuraGeometry = nil
        replacement._msufA3ForceSpellIndicatorGeometry = nil
    end
    return replacement
end

NativeApply.ApplyGroupSlots = ApplyGroupSlots

local function RefreshNativeContainer(container, forceRefresh, lane, parentFrame, shown)
    lane = lane or (container and container._msufA3NativeLaneConfig)
    if container then
        container._msufA3NativeLaneConfig = lane or container._msufA3NativeLaneConfig
        container._msufA3ParentFrame = parentFrame or container._msufA3ParentFrame
    end
    local forceGeometry = container and (container._msufA3ForceManagedAuraGeometry == true
        or container._msufA3ForceSpellIndicatorGeometry == true)
    if not Containers.SyncManagedAuraContainerGeometry(container, forceGeometry) then return false end
    if not RegisterNativeContainer(container, forceRefresh == true) then return false end
    if not Containers.NativeContainerVisible(container) then return true end
    if forceRefresh == true and type(container.UpdateAllAuras) == "function" then
        container:UpdateAllAuras()
        shown = true
    end
    -- One that comes on screen has an update to run that it asked for itself, in its own OnHide at the latest.
    if shown == true then NativeApply.ReplaceIfStuck(container) end
    return true
end

RefreshAppliedNativeRoot = function(root, forceRefresh, shown)
    if not (root and root._msufA3NativeRoot == true and root._msufA3Applied == true) then return false end
    local cfg = root._msufA3Config
    local lanes = cfg and cfg.lanes or nil
    if not lanes then return false end

    local ok, any = true, false
    local parentFrame = root._msufA3ParentFrame or root:GetParent()
    local group = cfg.group == true
    local groupSlots = GetNativeOwnerPlan(cfg)
    local order = A3._normalAuraLaneOrder
    for i = 1, #order do
        local lane = lanes[order[i]]
        if lane and lane.enabled == true and not GroupSlotsOwnsLane(groupSlots, lane) then
            any = true
            ok = RefreshNativeContainer(root[lane.rootKey], forceRefresh, lane, parentFrame, shown) and ok
        end
    end
    for i = 1, #groupSlots.keys do
        local key = groupSlots.keys[i]
        local owner = groupSlots.owners[key]
        if owner then
            any = true
            ok = RefreshNativeContainer(root[key], forceRefresh, owner, parentFrame, shown) and ok
        end
    end
    for i = group and 4 or 1, #EFFECT_ROOT_FIELDS do
        local spellIndicatorRoot = cfg[EFFECT_ROOT_FIELDS[i]]
        if SpellIndicatorsRuntime.IsRoot(spellIndicatorRoot) then
            any = true
            ok = RefreshNativeContainer(root[spellIndicatorRoot.rootKey], forceRefresh, spellIndicatorRoot, parentFrame, shown) and ok
        end
    end
    if ok and any then A3.nativeAuraRuntimeError = nil end
    return ok and any
end

NativeApply.RefreshAppliedNativeAuras = function(frame, forceRefresh)
    return RefreshAppliedNativeRoot(frame and frame.Auras, forceRefresh)
end


local MANAGED_ROOT_KEYS = {
    "Buffs", "TrackedBuffs", "Debuffs", "Externals", "CustomAuras1",
    "CustomAuras2", "CustomAuras3", "CustomAuras4", "DefensivePortrait", "TargetDotPortrait", "PetHoTs",
    "GroupSlots", "GroupAuraFlow", "GroupAuraAssist", "GroupAuraHostile", "DispelSensor",
    "DispelSensorNeutral", "DispelSensorHostile", "UnitAuraNeutral", "UnitAuraAssist", "UnitAuraHostile",
    "DispelBorderSensor", "DispelOverlaySensor", "DispelCornerSensor",
    "SpellIndicators", "SpellIndicatorsAssist", "SpellIndicatorsHostile", "LaneEffects", "LaneEffectsAssist",
    "LaneEffectsHostile", "TargetDotEffects", "TargetDotEffectsAssist", "TargetDotEffectsHostile",
}

local function HideState(frame)
    local root = frame and frame.Auras
    if not (root and root._msufA3NativeRoot) then return end
    -- Park every owner: turning the unit's auras back on takes them back.
    for i = 1, #MANAGED_ROOT_KEYS do
        local key = MANAGED_ROOT_KEYS[i]
        RetireNativeLane(root, key, root[key], frame)
    end
    SpellIndicatorsRuntime.HideAll(frame)
    root._msufA3Config = nil
    root._msufA3Applied = nil
    root._msufA3ConfigGen = nil
    root._msufA3VisualGen = nil
    root._msufA3AppliedUnit = nil
    root._msufA3FrameSpec = nil
    root:Hide()
    local unit = frame and frame.MSUFUnitKey
    if unit and A3._runtimeFrames and A3._runtimeFrames[unit] == frame then
        A3._runtimeFrames[unit] = nil
    end
    if unit and A3._unitFrameOwners and A3._unitFrameOwners[unit] == frame then
        A3._unitFrameOwners[unit] = nil
    end
    frame._msufA3UnitAuraOwner = nil
end

local function ApplyConfig(frame, cfg, reason)
    if not (frame and cfg and cfg.enabled) then
        HideState(frame)
        return false
    end
    if A3._nativeColorInteraction and frame.Auras and frame.Auras._msufA3Applied then
        return RebindColorInteraction(A3, frame, cfg, dependencies.OwnerConfig)
    end
    local root = EnsureRoot(frame)
    if not root then return false end
    Presence.SeedGroupAuraPresenceGate(frame, cfg.unit, false)
    if RootAppliedConfigIsCurrent(root, frame, cfg, reason) then
        RefreshAppliedNativeRoot(root, false)
        Identity.SeedGroupAuraAssistGate(frame)
        Presence.SeedGroupAuraPresenceGate(frame, cfg.unit, true)
        return true
    end
    root.unit = cfg.unit or frame.MSUFUnitKey
    root:SetAllPoints(frame)
    root:Show()
    local lanes = cfg.lanes or {}
    local group = cfg.group == true
    local groupSlots = GetNativeOwnerPlan(cfg)
    -- A late native button can first request a mask during lockdown.
    -- Leave its tint hidden until the queued, out-of-combat initialization.
    local forceRecreate = frame._msufA3PendingTintMask == true and not MSUF.RoundedSurfaceKit.IsCombatLocked()
    if forceRecreate then
        frame._msufA3PendingTintMask = nil
    elseif frame._msufA3PendingTintMask then
        -- The frame was out of use when its last fight ended, and that queue is spent.
        A3._QueueDeferredAuraRuntime(group and frame._msufGFKind or cfg.unit, "AURAS3_TINT_MASK")
    end
    local ok = true
    local lanesOk = true
    lanesOk = NativeApply.ApplyNormalLaneContainers(root, lanes, frame, forceRecreate, groupSlots)
    ok = lanesOk and ok
    local firstEffectRoot = group and 4 or 1
    local anyEffectRoot = false
    for i = 1, #groupSlots.keys do
        local key = groupSlots.keys[i]
        local owner = groupSlots.owners[key]
        if owner then
            anyEffectRoot = anyEffectRoot or owner.spellIndicatorRoot ~= nil
            local apply = owner.sensorRoot == true and ApplyDispelSensorRoot or ApplyGroupSlots
            if not apply(root, owner, frame, forceRecreate) then ok = false end
        else
            RetireGroupSlots(root, key, root[key], frame)
        end
    end
    for i = firstEffectRoot, #EFFECT_ROOT_FIELDS do
        local spellIndicatorRoot = cfg[EFFECT_ROOT_FIELDS[i]]
        local active = SpellIndicatorsRuntime.IsRoot(spellIndicatorRoot)
        local key = active and spellIndicatorRoot.rootKey or EFFECT_ROOT_KEYS[i]
        if active then
            anyEffectRoot = true
            if not SpellIndicatorsRuntime.Apply(root, spellIndicatorRoot, frame, forceRecreate) then ok = false end
        else
            -- Reminder placeholders and click-to-cast buttons live on the
            -- UnitFrame, not inside the container, so hiding the lane alone
            -- would leave a dimmed icon and an invisible click target.
            if SpellIndicatorsRuntime.RetireRoot(frame, key, root[key]) == true
                and type(A3._QueueDeferredAuraRuntime) == "function"
            then
                A3._QueueDeferredAuraRuntime(cfg.unit, "AURAS3_REMINDER_CLICK_CAST")
            end
            RetireNativeLane(root, key, root[key], frame)
        end
    end
    if not anyEffectRoot and SpellIndicatorsRuntime.HideAll(frame) == true
        and type(A3._QueueDeferredAuraRuntime) == "function"
    then
        -- Click-to-cast buttons are protected; combat defers their retirement.
        A3._QueueDeferredAuraRuntime(cfg.unit, "AURAS3_REMINDER_CLICK_CAST")
    end
    NativeApply.HideLane(root.DispelBorderSensor)
    NativeApply.HideLane(root.DispelOverlaySensor)
    NativeApply.HideLane(root.DispelCornerSensor)
    root._msufA3Config = cfg
    root._msufA3Applied = ok == true
    root._msufA3ConfigGen = ConfigGen(cfg)
    root._msufA3VisualGen = VisualGen(cfg)
    root._msufA3AppliedUnit = cfg.unit or frame.MSUFUnitKey
    root._msufA3FrameSpec = frame.MSUFSpec
    root._msufA3DispelFrameSignature = dependencies.NativeContract.FrameDispelSignature(frame)
    root.needFullUpdate = nil
    root:Show()
    Identity.SeedGroupAuraAssistGate(frame)
    Presence.SeedGroupAuraPresenceGate(frame, cfg.unit, true)
    return ok == true
end

local function RootCanReuseContainersForConfig(root, cfg)
    if not (root and root._msufA3NativeRoot == true and root._msufA3Applied == true and cfg and cfg.enabled == true) then
        return false
    end
    local parent = root._msufA3ParentFrame
    if parent and parent._msufA3PendingTintMask then return false end
    local lanes = cfg.lanes or {}
    local group = cfg.group == true
    local groupSlots = GetNativeOwnerPlan(cfg)
    -- Compiled lane names and root keys have the same order. Check that
    -- invariant here. An unfamiliar mapping must take the full apply path.
    local order = A3._normalAuraLaneOrder
    for i = 1, #NORMAL_LANE_ROOT_KEYS do
        local key = NORMAL_LANE_ROOT_KEYS[i]
        local lane = lanes[order[i]]
        if lane and lane.rootKey ~= key then return false end
        local current = root[key]
        if lane and lane.enabled == true and not GroupSlotsOwnsLane(groupSlots, lane) then
            if not (current and current._msufA3StructuralSignature == LaneOwnerSignature(lane, parent)
                and (current._msufA3StandaloneAuraSlot == true or current._msufA3PriorityAuraGroups == true
                    or CanResizeAuraGroup(current, current, lane.max))) then
                return false
            end
        elseif current and current.IsShown and current:IsShown() == true then
            return false
        end
    end
    for i = 1, #groupSlots.keys do
        local key = groupSlots.keys[i]
        local owner, current = groupSlots.owners[key], root[key]
        if owner then
            if not (current and current._msufA3StructuralSignature == NativeOwnerSignature(owner, root._msufA3ParentFrame)
                and (not owner.flowLane or CanResizeAuraGroup(current, current, owner.flowLane.max))
                and (not owner.trailingFlowLane
                    or CanResizeAuraGroup(current, current._msufA3TrailingFlowGroup, owner.trailingFlowLane.max))) then
                return false
            end
        elseif current and current.IsShown and current:IsShown() == true then
            return false
        end
    end
    for i = group and 4 or 1, #EFFECT_ROOT_FIELDS do
        local spellIndicatorRoot = cfg[EFFECT_ROOT_FIELDS[i]]
        local active = SpellIndicatorsRuntime.IsRoot(spellIndicatorRoot)
        local key = active and spellIndicatorRoot.rootKey or EFFECT_ROOT_KEYS[i]
        local current = root[key]
        if active then
            if not (current and current._msufA3StructuralSignature == NativeOwnerSignature(spellIndicatorRoot, parent)) then return false end
        elseif current and current.IsShown and current:IsShown() == true then
            return false
        end
    end
    return true
end

local function CreateClassPowerAuraSensor(parent, key, spellIDs, initializeFrame)
    if not (parent and type(spellIDs) == "table" and type(initializeFrame) == "function") then return nil end
    if not EnsureBlizzardAuraContainerLoaded() then return nil end

    local container = CreateNativeAuraContainer(parent)
    if not container then return nil end
    -- This standalone slot receives its geometry from a caller-owned
    -- initializeFrame callback and deliberately has no managed lane descriptor.
    -- The shared identity registry may therefore reparse its candidate filters
    -- on UNIT_FACTION/player UNIT_FLAGS, while geometry ownership remains with
    -- the caller instead of the generic world/zone repair path.
    container.unit = "player"
    ConfigureNativeAuraContainer(container, "player")
    container:AddAuraSlot(tostring(key or "msuf_classpower"), "HELPFUL", {
        maxFrameCount = 1,
        candidateFilters = { includeSpellIDs = spellIDs },
        initializeFrame = initializeFrame,
    })
    container:Show()
    if not RegisterNativeContainer(container) then
        container:Hide()
        return nil
    end
    return container
end

local exports = {
    ApplyConfig = ApplyConfig,
    ApplyLane = ApplyLane,
    ReplaceIfStuck = StuckContainers(Runtime, dependencies.Platform.RunNextFrame, dependencies.Platform.issecretvalue),
    CreateClassPowerAuraSensor = CreateClassPowerAuraSensor,
    HideState = HideState,
    RecreateGroupSlots = RecreateGroupSlots,
    RefreshAppliedNativeRoot = RefreshAppliedNativeRoot,
    RegisterNativeContainer = RegisterNativeContainer,
    RootCanReuseContainersForConfig = RootCanReuseContainersForConfig,
    Initialize = function()
        SpellIndicatorsRuntime.Install({
            addonName = AURA_CONTAINER_ADDON,
            EnsureLoaded = EnsureBlizzardAuraContainerLoaded,
            CreateContainer = CreateNativeAuraContainer,
            ConfigureContainer = ConfigureNativeAuraContainer,
            RegisterContainer = RegisterNativeContainer,
            RebindUnit = NativeApply.RebindNativeContainerUnit,
            IsVisible = Containers.NativeContainerVisible,
            HideContainer = NativeApply.HideLane,
            RetireContainer = RetireNativeLane,
            ReviveContainer = ReviveNativeLane,
            NativeOwnerSignature = NativeOwnerSignature,
            RecreateGroupSlots = RecreateGroupSlots,
            SetAssistAlpha = SetAssistAlpha,
            ValidateAuraButton = ValidateNativeAuraButtonContract,
            PrepareAuraButton = PrepareAuraButton,
            ConfigureStandaloneAuraDurationText = ConfigureStandaloneAuraDurationText,
            -- Buff Reminder placeholders reuse the shared aura icon shape module so
            -- a masked slot cannot leave uncovered placeholder corners.
            IconShape = Shape,
        })
    end,
}
for name, value in pairs(exports) do NativeApply[name] = value end
return NativeApply
end
