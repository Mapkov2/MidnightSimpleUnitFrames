-- Auras3 runtime: Containers.
-- Native groups/slots, creation and geometry repair. Blizzard owns incremental aura tracking; unchanged descriptors reuse native owners.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Auras3/Runtime/MSUF_Auras3_Runtime_Containers.lua")
MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
local pairs = pairs
local tostring = tostring
local tonumber = tonumber
local function ManagedAuraKey(config)
    return "msuf_" .. tostring(config and config.kind or "auras")
end

local function CopyNativeConfig(container, config, inputs)
    local configs = container._msufA3NativeButtonConfigs or {}
    container._msufA3NativeButtonConfigs = configs
    local copy = configs[config]
    if copy then return copy end
    copy = {}
    for key, value in pairs(config) do copy[key] = value end
    local template = getmetatable(config)
    if template and template._msufA3GroupLayout then setmetatable(copy, template) end
    copy._msufA3NativeVisualInputs = inputs
    -- A shared owner stays at alpha 1, so that range can gate it and each slot
    -- keeps its own opacity. There the buttons carry the opacity of their lane.
    copy._msufA3ButtonOwnsAlpha = container._msufA3GroupSlotsRoot
    configs[config] = copy
    configs[#configs + 1] = copy
    return copy
end

local function CaptureNativeInputs(A3, container, config, visuals)
    local inputs = A3.GetNativeVisualInputs()
    local copy = CopyNativeConfig(container, config, inputs)
    local copiedVisuals
    if visuals then
        copiedVisuals = {}
        for i = 1, #visuals do
            local visual = visuals[i]
            copiedVisuals[i] = { sensor = CopyNativeConfig(container, visual.sensor, inputs), sensorIndex = visual.sensorIndex }
        end
    end
    return copy, copiedVisuals
end

-- Blizzard caps each group alone. With more spells than places, spell number Max and every later
-- one makes its line so deep that the next line starts off the screen: never more than Max in view.
local OFFSCREEN_GAP = 10000

-- A second group for the same aura (listed under two of its IDs) would show it twice.
local function AddsSpellID(covered, spellIDs)
    local adds = false
    for spellID in pairs(spellIDs) do
        if not covered[spellID] then covered[spellID], adds = true, true end
    end
    return adds
end

-- The candidates of every priority group under the row's effective filter. A group off the curated list keeps an empty
-- include list, which Blizzard matches with nothing, so the groups and their order stay when the unit's reaction changes.
local function PriorityGroupFilters(container, lane, effectiveFilters, signature)
    local own = container._msufA3PriorityGroupFilters
    if not effectiveFilters or effectiveFilters ~= lane._msufA3BigDefensiveCandidateFilters then return own, false end
    if container._msufA3PriorityCuratedSignature == signature then return container._msufA3PriorityCuratedFilters, true end
    local curated, allowed = {}, effectiveFilters.includeSpellIDs
    for i = 1, #own do
        local filters, included = {}, {}
        for name, value in pairs(own[i]) do filters[name] = value end
        for spellID in pairs(own[i].includeSpellIDs) do
            if allowed[spellID] then included[spellID] = true end
        end
        filters.includeSpellIDs = included
        curated[i] = filters
    end
    container._msufA3PriorityCuratedFilters = curated
    container._msufA3PriorityCuratedSignature = signature
    return curated, true
end

-- A new exact-ID include gate is fail-closed on its own. Install it before
-- changing a native filter that may broaden (for example RAID -> HELPFUL).
-- When removing the include gate, narrow the native filter first so there
-- is likewise no intermediate unrestricted HELPFUL refresh.
-- A row leaving the curated list keeps its own, wider include list: that one waits for the native filter too.
local function InstallsCandidatesFirst(lane, nativeFilter, candidateFilters)
    return candidateFilters and candidateFilters.includeSpellIDs ~= nil
        and (not lane._msufA3BigDefensiveFilter or nativeFilter ~= lane.nativeFilter)
end

MSUF.Auras3RuntimeFactories.Containers = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local Runtime = A3.Runtime
local Containers = Runtime.Containers
local SpellIndicatorsRuntime = A3.SpellIndicators
local math_max = math.max
local math_min = math.min
local type = type
local AURA_CONTAINER_ADDON = dependencies.Platform.AURA_CONTAINER_ADDON
local SetRoundLayoutToNearestPixel = MSUF.Require("MSUF_SetRoundLayoutToNearestPixel", "Auras3/Runtime/MSUF_Auras3_Runtime_Containers.lua")
local ApplyAuraTooltipStyle = dependencies.Platform.ApplyAuraTooltipStyle
local AuraSortEnums = dependencies.Sort.AuraSortEnums
local AuraSortSignature = dependencies.Sort.AuraSortSignature
local ConfigureNativeAuraContainer = dependencies.NativeContract.ConfigureNativeAuraContainer
local CreateFrame = dependencies.Platform.CreateFrame
local DEFAULT_SHARED = dependencies.Schema.DEFAULT_SHARED
local DS = dependencies.Appearance.DS
local DispelSensorTarget = dependencies.DispelVisuals.DispelSensorTarget
local EffectiveLaneFilters = dependencies.ConfigValues.EffectiveLaneFilters
local EnsureBlizzardAuraContainerLoaded = dependencies.Platform.EnsureBlizzardAuraContainerLoaded
local ManagedLaneFrameLevel = dependencies.CustomConfig.ManagedLaneFrameLevel
local PrepareAuraButton = dependencies.ButtonVisuals.PrepareAuraButton
local PrepareDispelSensorButton = dependencies.DispelVisuals.PrepareDispelSensorButton
local ReadParentFrameStrata = dependencies.Platform.ReadParentFrameStrata
local RegisterNativeContainer
local ResolveFrameStrata = dependencies.Platform.ResolveFrameStrata
local SensorLayoutSignature = dependencies.Signatures.SensorLayoutSignature
local SyncContainerGeometry = dependencies.ButtonVisuals.SyncContainerGeometry
local GridPixel = dependencies.ButtonVisuals.GridPixel
local GridMetrics = dependencies.ButtonVisuals.GridMetrics
local SyncPixelFlow = dependencies.ButtonVisuals.SyncPixelFlow
local AurasAreSecret = dependencies.Platform.AurasAreSecret
local InCombat = dependencies.Platform.InCombat
local CombatBlocked = MSUF.Util.InCombat
local AuraRuntimeCombatBlocked = dependencies.Platform.AuraRuntimeCombatBlocked
local IsSecret = MSUF.Util.IsSecret
local pixelFlowOwners = setmetatable({}, { __mode = "k" })
local SyncFrameStrata = dependencies.Platform.SyncFrameStrata
local ValidateNativeAuraContainerContract = dependencies.NativeContract.ValidateNativeAuraContainerContract

local ConfigureContainer, SyncDispelSensorGeometry
local observedBatchSize
local deferBatchBlocked = false

-- Every builder ends here: register the finished owner, or hide it when the
-- registry refuses it.
-- Demand-loads Blizzard_AuraContainer; a refusal is recorded for diagnostics.
local function NativeAuraRuntimeReady()
    if EnsureBlizzardAuraContainerLoaded() then return true end
    A3.nativeAuraRuntimeAvailable = false
    A3._RecordNativeAuraRuntimeError(AURA_CONTAINER_ADDON .. " is not loaded: " .. tostring(A3.nativeAuraRuntimeLoadError or "unknown"))
    return false
end

local function PublishNativeContainer(container)
    container:Show()
    if not RegisterNativeContainer(container) then
        if container.Hide then container:Hide() end
        return nil
    end
    A3.nativeAuraRuntimeError = nil
    return container
end

-- Thanks to R41z0r (Enhance QoL) for the unused-button skip idea — our Auras are now faster.
-- Blizzard's CustomAuraContainer pre-builds FrameCreationBatchSize (10) buttons
-- per AddAuraGroup and acquires them LIFO (table.remove from availableFrames).
-- While auras are plain and out of combat, collect the batch inside
-- initializeFrame and style only the last `max` buttons after AddAuraGroup
-- returns. In secret/combat state, or when a pool later grows a second batch,
-- buttons seal immediately so initializeFrame styles eagerly.
local function IsAuraButtonAccessible(button)
    if not button then return false end
    if button.IsForbidden and button:IsForbidden() == true then return false end
    if button.CanBeAccessedInContext then
        local accessible = button:CanBeAccessedInContext()
        if IsSecret(accessible) or accessible ~= true then return false end
    end
    return true
end

local function IsCombatLocked()
    return InCombat() or CombatBlocked() == true
end

-- A Pandemic-only frame effect lives on the buttons of its lane instead of a
-- Spell Indicator slot. The lane remembers them, so that its retirement and
-- revival can take them off the frame's effect list and put them back.
local function PrepareLaneButton(container, button, lane, slotIndex)
    PrepareAuraButton(button, lane, slotIndex)
    if button._msufA3PandemicFrameEffectRegion then
        local buttons = container._msufA3LaneEffectButtons or {}
        container._msufA3LaneEffectButtons = buttons
        buttons[#buttons + 1] = button
    end
end

local function PrepareStyledGroupButton(container, button, lane, slotIndex, priorityIndex, bracketDisplay)
    if priorityIndex then container[priorityIndex] = button end
    -- 12.2+ exposes SuspendAuraDisplay/ResumeAuraDisplay so multi-setter setup
    -- outside initializeFrame collapses into one display update per button.
    -- Never resume inside initializeFrame: Blizzard already suspended the
    -- button there and resumes it itself after ApplyAccessRestrictions.
    local suspend = bracketDisplay and button.SuspendAuraDisplay
    local resume = bracketDisplay and button.ResumeAuraDisplay
    local didSuspend = false
    if suspend and resume and not (button.IsAuraDisplaySuspended and button:IsAuraDisplaySuspended() == true) then
        suspend(button)
        didSuspend = true
    end
    PrepareLaneButton(container, button, lane, slotIndex)
    if didSuspend then resume(button) end
end

local function CanDeferGroupBatch(maxCount)
    if deferBatchBlocked or IsCombatLocked() or AurasAreSecret() then return false end
    local limit = observedBatchSize or 10
    return maxCount ~= nil and maxCount > 0 and maxCount < limit
end

local function IsDeferBatchBlocked()
    return deferBatchBlocked == true
end

local function RegisterManagedAuraGroup(container, groupKey, filterString, lane, maxCount, candidateFilters, state, priorityIndex)
    lane = CaptureNativeInputs(A3, container, lane)
    local sortMethod, sortDirection = AuraSortEnums(lane)
    local defer = CanDeferGroupBatch(maxCount)
    local batch = defer and {} or nil
    local deferring = defer
    local nextIndex = 0
    local options = {
        maxFrameCount = maxCount,
        candidateFilters = candidateFilters,
        sortMethod = sortMethod,
        sortDirection = sortDirection,
        initializeFrame = function(button)
            button._msufA3ManagedAuraButton = true
            button._msufA3ParentFrame = container._msufA3ParentFrame
            if deferring then
                batch[#batch + 1] = button
                -- Keep skipped reserve buttons click-through before Blizzard
                -- applies access restrictions so they never swallow clicks.
                if button.SetMouseClickEnabled then button:SetMouseClickEnabled(false) end
                return
            end
            nextIndex = nextIndex + 1
            PrepareStyledGroupButton(container, button, lane, priorityIndex or nextIndex, priorityIndex, false)
        end,
    }

    container:AddAuraGroup(groupKey, filterString, options)
    deferring = false
    if not batch then return true end

    local count = #batch
    if count == 0 then return true end
    nextIndex = count
    if count > 1 then observedBatchSize = count end
    local want = math_min(maxCount, count)
    local firstStyled = count - want + 1
    -- LIFO acquisition pops batch[count] first (logical index 1) down to
    -- batch[firstStyled] (logical index want).
    for i = count, firstStyled, -1 do
        local button = batch[i]
        if not IsAuraButtonAccessible(button) then
            deferBatchBlocked = true
            return false
        end
        PrepareStyledGroupButton(container, button, lane, priorityIndex or (count - i + 1), priorityIndex, true)
    end
    if state and firstStyled > 1 then
        state._msufA3BatchButtons = batch
        state._msufA3BatchLane = lane
        state._msufA3BatchStyledFrom = firstStyled
    end
    return true
end

local function CanResizeAuraGroup(container, state, nextMax)
    state = state or container
    if not state or state._msufA3MaxFrameCount == nextMax then return true end
    local batch = state._msufA3BatchButtons
    local styledFrom = state._msufA3BatchStyledFrom
    if not (batch and styledFrom and styledFrom > 1) then return true end
    local count = #batch
    local targetFrom = math_max(1, count - (nextMax or count) + 1)
    if targetFrom >= styledFrom then return true end
    if IsCombatLocked() or AurasAreSecret() then return false end
    for i = styledFrom - 1, targetFrom, -1 do
        if not IsAuraButtonAccessible(batch[i]) then return false end
    end
    return true
end

local function EnsureAuraGroupMaxFrameCount(container, state, groupKey, nextMax)
    state = state or container
    if state._msufA3MaxFrameCount == nextMax then return true end
    local batch = state._msufA3BatchButtons
    local styledFrom = state._msufA3BatchStyledFrom
    if batch and styledFrom and styledFrom > 1 then
        local count = #batch
        local targetFrom = math_max(1, count - (nextMax or count) + 1)
        if targetFrom < styledFrom then
            if IsCombatLocked() or AurasAreSecret() then return false end
            local lane = state._msufA3BatchLane
            for i = styledFrom - 1, targetFrom, -1 do
                local button = batch[i]
                if not IsAuraButtonAccessible(button) then return false end
                PrepareStyledGroupButton(container, button, lane, count - i + 1, nil, true)
                state._msufA3BatchStyledFrom = i
            end
            if state._msufA3BatchStyledFrom <= 1 then
                state._msufA3BatchButtons = nil
                state._msufA3BatchLane = nil
                state._msufA3BatchStyledFrom = nil
            end
        end
    end
    container:SetAuraGroupMaxFrameCount(groupKey, nextMax)
    state._msufA3MaxFrameCount = nextMax
    return true
end

local function ManagedAuraGroupLayoutOptions(lane, index, pixel)
    local width, height, spacing = GridMetrics(lane, pixel, DEFAULT_SHARED)
    return {
        -- Blizzard 12.1.0 validates these per-group field names in
        -- Blizzard_CustomAuraContainer.lua. frameWidth/frameHeight (old) and
        -- elementSpacingX/elementSpacingY (pre-PTR7) are ignored; PTR 7 reads
        -- elementWidth/elementHeight plus elementSpacing (X) and lineSpacing (Y).
        elementWidth = width,
        elementHeight = height,
        elementSpacing = spacing,
        lineSpacing = spacing,
        layoutIndex = index,
        groupSpacing = index and 0 or nil,
    }
end

local function ApplyManagedAuraGroupLayout(container, groupKey, lane, index, state)
    state = state or container
    local pixel = GridPixel(container)
    container:SetAuraGroupLayout(groupKey, ManagedAuraGroupLayoutOptions(lane, index, pixel))
    if pixel then pixelFlowOwners[container] = true end
    container._msufA3FlowPixel = pixel
    state._msufA3FlowPixelRevision = A3._pixelLayoutRevision
    state._msufA3FlowLayoutIndex = index
    A3.nativeAuraRuntimeLayoutError = nil
    return true
end

local function CreateNativeAuraContainer(root, parentOverride)
    ApplyAuraTooltipStyle()
    local container = PixelLayoutRegion(CreateFrame("AuraContainer", nil, parentOverride or root, "CustomAuraContainerTemplate"))
    if not container then
        A3.nativeAuraRuntimeAvailable = false
        A3._RecordNativeAuraRuntimeError("CustomAuraContainerTemplate is unavailable")
        return nil
    end
    if not ValidateNativeAuraContainerContract(container) then
        if container.Hide then container:Hide() end
        return nil
    end
    -- Round the native owner itself. Rounding only the MSUF root does not cover
    -- AuraContainer's own flow/slot layout mutations.
    SetRoundLayoutToNearestPixel(container, true)
    -- Event registrations on CustomAuraContainerTemplate are intrinsic and
    -- carry Blizzard's forbidden EventRegistrations aspect. Leave the static
    -- AURA_DATA_PROVIDER_SWITCH subscription entirely Blizzard-owned; addon
    -- calls to RegisterEvent/UnregisterEvent on this object taint execution.
    container._msufA3Root = root
    return container
end

local function PriorityAuraCandidateFilters(container, lane, spellID)
    local cache = container._msufA3PriorityCandidateFilters
    if not cache then
        cache = {}
        container._msufA3PriorityCandidateFilters = cache
    end
    local key = tonumber(spellID) or 0
    local filters = cache[key]
    if filters then return filters end
    filters = {}
    for name, value in pairs(type(lane.candidateFilters) == "table" and lane.candidateFilters or {}) do
        if name ~= "includeSpellIDs" then filters[name] = value end
    end
    local included = {}
    if key > 0 then
        if type(A3.AddAuraSpellIDAndAliases) == "function" then
            A3.AddAuraSpellIDAndAliases(included, key, true)
        else
            included[key] = true
        end
    end
    filters.includeSpellIDs = included
    cache[key] = filters
    return filters
end

local function PriorityAuraGroupKey(lane, index)
    return ManagedAuraKey(lane) .. "_priority_" .. tostring(index)
end

local function ManagedPriorityAuraGroupLayoutOptions(lane, index, width, height, spacing, overflow, vertical)
    local gap = overflow and index >= lane.max and OFFSCREEN_GAP or 0
    -- A last line with spare cells has to end behind that icon as well.
    local spare = gap > 0 and (lane.cols or lane.max) * (lane.rows or 1) > lane.max
    return {
        -- Each priority entry owns one native AuraGroup. Empty groups contribute
        -- no spacing, while non-empty groups are packed by Blizzard in ascending
        -- layoutIndex order. elementSpacing must stay zero in view: the distance
        -- between these one-frame groups is owned by groupSpacing.
        elementWidth = vertical and width + gap or width,
        elementHeight = vertical and height or height + gap,
        elementSpacing = spare and gap or 0,
        lineSpacing = spacing,
        groupSpacing = spacing,
        groupLineSpacing = spacing,
        layoutIndex = index,
    }
end

local function ApplyPriorityFlowGeometry(container, lane)
    local pixel = GridPixel(container)
    local keys = container._msufA3PriorityGroupKeys
    local overflow = #keys > lane.max
    local vertical = dependencies.ButtonVisuals.PriorityColumn(lane)
    local width, height, spacing = GridMetrics(lane, pixel, DEFAULT_SHARED)
    for index = 1, #keys do
        local options = ManagedPriorityAuraGroupLayoutOptions(lane, index, width, height, spacing, overflow, vertical)
        container:SetAuraGroupLayout(keys[index], options)
    end
    if pixel then pixelFlowOwners[container] = true end
    container._msufA3FlowPixel = pixel
    container._msufA3FlowPixelRevision = A3._pixelLayoutRevision
end

function Containers.UpdatePriorityGroupFilters(container, lane)
    local nativeFilter, effectiveFilters, signature = EffectiveLaneFilters(lane)
    local filterChanged = container._msufA3FilterString ~= nativeFilter
    local candidatesChanged = container._msufA3CandidateFilterSignature ~= signature
    if not filterChanged and not candidatesChanged then return false end
    local groupFilters, curated = PriorityGroupFilters(container, lane, effectiveFilters, signature)
    local keys = container._msufA3PriorityGroupKeys
    for i = 1, #keys do
        -- The curated list goes in before the wider native filter and leaves after it.
        if candidatesChanged and curated then container:SetAuraGroupCandidateFilters(keys[i], groupFilters[i]) end
        if filterChanged then container:SetAuraGroupFilterString(keys[i], nativeFilter) end
        if candidatesChanged and not curated then container:SetAuraGroupCandidateFilters(keys[i], groupFilters[i]) end
    end
    container._msufA3FilterString = nativeFilter
    container._msufA3CandidateFilterSignature = signature
    return true
end

local function CreateManagedPriorityNativeLane(container, lane, parentFrame)
    if not container then return nil end
    A3.nativeAuraRuntimeAvailable = true
    ConfigureContainer(container, lane, parentFrame)
    container._msufA3ManagedAuraGroups = true
    container._msufA3PriorityAuraGroups = true
    container._msufA3PriorityGroupKeys = {}
    ConfigureNativeAuraContainer(container, lane.unit)

    local priority = lane.customPrioritySpellIDs or {}
    local groupCount, covered, own = 0, {}, {}
    container._msufA3PriorityGroupFilters = own
    for i = 1, #priority do
        local candidateFilters = PriorityAuraCandidateFilters(container, lane, priority[i])
        if AddsSpellID(covered, candidateFilters.includeSpellIDs) then
            groupCount = groupCount + 1
            own[groupCount] = candidateFilters
        end
    end
    local nativeFilter, effectiveFilters, signature = EffectiveLaneFilters(lane)
    local groupFilters = PriorityGroupFilters(container, lane, effectiveFilters, signature)
    for i = 1, groupCount do
        local groupKey = PriorityAuraGroupKey(lane, i)
        container._msufA3PriorityGroupKeys[i] = groupKey
        if not RegisterManagedAuraGroup(container, groupKey, nativeFilter, lane, 1, groupFilters[i], nil, i) then
            if container.Hide then container:Hide() end
            return nil
        end
    end
    ApplyPriorityFlowGeometry(container, lane)
    container._msufA3FilterString = nativeFilter
    container._msufA3CandidateFilterSignature = signature
    container.createdButtons = groupCount
    container._msufA3MaxFrameCount = lane.max
    return PublishNativeContainer(container)
end

local function ApplyItemEnchantmentFlow(container, lane)
    if lane.weaponEnchants ~= true or type(container.SetItemEnchantmentLayout) ~= "function" then return end
    local placement = CustomAuraContainerItemEnchantmentPlacement
    local width, height, gap = GridMetrics(lane, GridPixel(container), DEFAULT_SHARED)
    container:SetItemEnchantmentLayout({
        placement = placement and placement.BeforeAuraGroups or 0,
        elementWidth = width,
        elementHeight = height,
        elementSpacing = gap,
        lineSpacing = gap,
        layoutIndex = container._msufA3EnchantmentLayoutIndex,
    })
end

local function AttachItemEnchantments(container, lane, layoutIndex)
    -- PTR 7 item enchantments: temporary weapon enchants render as native
    -- buttons inside the player buff flow. The frames are CustomAuraButtons,
    -- so the normal initializeFrame styling pipeline applies unchanged.
    -- weaponEnchants is part of the structural signature -> toggling recreates.
    if lane.weaponEnchants == true and type(container.AddItemEnchantment) == "function" then
        local enchantLane = CaptureNativeInputs(A3, container, lane)
        local slots = AuraContainerItemEnchantmentSlot
        local enchantOptions = {
            initializeFrame = function(button)
                button._msufA3ManagedAuraButton = true
                button._msufA3ParentFrame = container._msufA3ParentFrame
                PrepareAuraButton(button, enchantLane, 1)
            end,
        }
        container:AddItemEnchantment(slots and slots.MainHand or 0, enchantOptions)
        container:AddItemEnchantment(slots and slots.OffHand or 1, enchantOptions)
        container._msufA3EnchantmentLayoutIndex = layoutIndex
        ApplyItemEnchantmentFlow(container, lane)
    end
end

local function CreateManagedNativeLane(container, lane, parentFrame)
    if not container then return nil end
    A3.nativeAuraRuntimeAvailable = true
    ConfigureContainer(container, lane, parentFrame)
    container._msufA3ManagedAuraGroups = true
    container._msufA3ManagedGroupKey = ManagedAuraKey(lane)
    container.createdButtons = lane.max or 0
    ConfigureNativeAuraContainer(container, lane.unit)

    local nativeFilter, candidateFilters, candidateFilterSignature = EffectiveLaneFilters(lane)
    if not RegisterManagedAuraGroup(container, container._msufA3ManagedGroupKey, nativeFilter, lane, lane.max,
        candidateFilters, container) then
        if container.Hide then container:Hide() end
        return nil
    end
    container._msufA3FilterString = nativeFilter
    container._msufA3CandidateFilterSignature = candidateFilterSignature
    container._msufA3SortSignature = AuraSortSignature(lane)
    AttachItemEnchantments(container, lane)
    if not ApplyManagedAuraGroupLayout(container, container._msufA3ManagedGroupKey, lane) then
        if container.Hide then container:Hide() end
        return nil
    end
    return PublishNativeContainer(container)
end

local function BindSymbolAnchor(container, sensor, parentFrame, index)
    local slot = sensor.visual == "symbol" and sensor.slots and sensor.slots[index]
    if not (slot and slot.pixelLane) then return end
    local key = "DispelSymbol:" .. index
    local ref = A3.ResolveOutlineSlotAnchor(parentFrame, slot.pixelLane, key, container)
    if ref == parentFrame then return end
    local anchors = sensor._msufA3SymbolAnchors or {}
    sensor._msufA3SymbolAnchors = anchors
    anchors[index] = ref
end

local function BuildManagedAuraSlotOptions(container, sensor, parentFrame, buttonIndex, sensorIndex, visuals)
    sensor, visuals = CaptureNativeInputs(A3, container, sensor, visuals)
    if visuals then
        for i = 1, #visuals do
            BindSymbolAnchor(container, visuals[i].sensor, parentFrame, visuals[i].sensorIndex)
        end
    else
        BindSymbolAnchor(container, sensor, parentFrame, sensorIndex or buttonIndex)
    end
    return {
        maxFrameCount = 1,
        initializeFrame = function(button)
            button._msufA3ManagedAuraButton = true
            container[buttonIndex] = button
            PrepareDispelSensorButton(button, sensor, parentFrame, sensorIndex or buttonIndex, visuals)
        end,
    }
end

local function GroupLaneSlotKey(lane)
    return ManagedAuraKey(lane)
end

local function BuildGroupLaneSlotOptions(container, lane, parentFrame, buttonIndex)
    local anchorFrame, x, y = parentFrame, lane.x, lane.y
    if parentFrame.MSUFSpec and lane.anchor ~= "CENTER" and dependencies.Platform.OutlineIconLane(lane) then
        if container._msufA3StandaloneAuraSlot and container._msufA3LayoutHost then
            anchorFrame, x, y = container._msufA3LayoutHost, 0, 0
        else
            anchorFrame, x, y = A3.ResolveOutlineSlotAnchor(parentFrame, lane, lane.rootKey, container)
        end
    end
    lane = CaptureNativeInputs(A3, container, lane)
    local sortMethod, sortDirection = AuraSortEnums(lane)
    local _, candidateFilters = EffectiveLaneFilters(lane)
    return {
        candidateFilters = candidateFilters,
        sortMethod = sortMethod,
        sortDirection = sortDirection,
        initializeFrame = function(button)
            button._msufA3ManagedAuraButton = true
            button._msufA3ParentFrame = parentFrame
            container[buttonIndex] = button
            -- AuraSlots share one native container with Spell/Dispel slots and
            -- an optional flowing AuraGroup, so the container cannot represent
            -- several independently configured lane Layers. Give this button
            -- the same final level/strata it would receive in a standalone
            -- flowing lane while initializeFrame is still allowed to mutate it.
            -- The sealed update path deliberately never touches it again.
            if button.SetFrameLevel then
                button:SetFrameLevel(ManagedLaneFrameLevel(parentFrame, lane) + 1)
            end
            SyncFrameStrata(button, ResolveFrameStrata(parentFrame, lane.strata))
            PrepareLaneButton(container, button, lane, 1)
            -- One icon fills the old fixed-size lane host exactly, so anchoring
            -- that icon by the configured outer anchor preserves its position.
            button:ClearAllPoints()
            button:SetPoint(lane.anchor, anchorFrame, lane.anchor, x, y)
        end,
    }
end

local function CreateManagedNativeSlotLane(container, lane, parentFrame)
    if not container then return nil end
    A3.nativeAuraRuntimeAvailable = true
    ConfigureContainer(container, lane, parentFrame)
    container._msufA3ManagedAuraSlots = true
    container._msufA3StandaloneAuraSlot = true
    container._msufA3ManagedSlotKey = GroupLaneSlotKey(lane)
    container._msufA3LaneSlotFilterStrings = {}
    container._msufA3LaneSlotCandidateSignatures = {}
    container._msufA3LaneSlotSortSignatures = {}
    container.createdButtons = 1
    ConfigureNativeAuraContainer(container, lane.unit)

    local slotKey = container._msufA3ManagedSlotKey
    local nativeFilter, _, candidateFilterSignature = EffectiveLaneFilters(lane)
    container:AddAuraSlot(slotKey, nativeFilter,
        BuildGroupLaneSlotOptions(container, lane, parentFrame, 1))
    container._msufA3LaneSlotFilterStrings[slotKey] = nativeFilter
    container._msufA3LaneSlotCandidateSignatures[slotKey] = candidateFilterSignature
    container._msufA3LaneSlotSortSignatures[slotKey] = AuraSortSignature(lane)
    container._msufA3FilterString = nativeFilter
    container._msufA3CandidateFilterSignature = candidateFilterSignature
    container._msufA3SortSignature = AuraSortSignature(lane)
    return PublishNativeContainer(container)
end

-- hot path: kept whole (perf rule)
local function UpdateAuraGroupEffectiveFilters(container, lane, state)
    state = state or container
    if not (container and lane and state._msufA3ManagedGroupKey) then return false end
    local groupKey = state._msufA3ManagedGroupKey
    local nativeFilter, candidateFilters, candidateSignature = EffectiveLaneFilters(lane)
    local oldFilter = state._msufA3FilterString
    local oldCandidateSignature = state._msufA3CandidateFilterSignature
    local filterChanged = oldFilter ~= nativeFilter
    local candidatesChanged = oldCandidateSignature ~= candidateSignature
    if not filterChanged and not candidatesChanged then return false end

    local installCandidatesFirst = filterChanged and candidatesChanged
        and InstallsCandidatesFirst(lane, nativeFilter, candidateFilters)
    if installCandidatesFirst then
        container:SetAuraGroupCandidateFilters(groupKey, candidateFilters)
        state._msufA3CandidateFilterSignature = candidateSignature
    end
    if filterChanged then
        container:SetAuraGroupFilterString(groupKey, nativeFilter)
        state._msufA3FilterString = nativeFilter
    end
    if candidatesChanged and not installCandidatesFirst then
        container:SetAuraGroupCandidateFilters(groupKey, candidateFilters)
        state._msufA3CandidateFilterSignature = candidateSignature
    end
    return true
end

-- hot path: kept whole (perf rule)
local function UpdateAuraSlotEffectiveFilters(container, lane, slotKey, filters, candidates)
    if not (container and lane) then return false end
    slotKey = slotKey or GroupLaneSlotKey(lane)
    filters = filters or container._msufA3LaneSlotFilterStrings
    candidates = candidates or container._msufA3LaneSlotCandidateSignatures
    local nativeFilter, candidateFilters, candidateSignature = EffectiveLaneFilters(lane)
    local oldFilter = filters[slotKey]
    local oldCandidateSignature = candidates[slotKey]
    local filterChanged = oldFilter ~= nativeFilter
    local candidatesChanged = oldCandidateSignature ~= candidateSignature
    if not filterChanged and not candidatesChanged then return false end
    local installCandidatesFirst = filterChanged and candidatesChanged
        and InstallsCandidatesFirst(lane, nativeFilter, candidateFilters)
    if installCandidatesFirst then
        container:SetAuraSlotCandidateFilters(slotKey, candidateFilters)
        candidates[slotKey] = candidateSignature
    end
    if filterChanged then
        container:SetAuraSlotFilterString(slotKey, nativeFilter)
        filters[slotKey] = nativeFilter
    end
    if candidatesChanged and not installCandidatesFirst then
        container:SetAuraSlotCandidateFilters(slotKey, candidateFilters)
        candidates[slotKey] = candidateSignature
    end
    return true
end

function Containers.UpdateGroupLaneSlot(container, lane)
    if not (container and lane) then return false end
    local slotKey = GroupLaneSlotKey(lane)
    local sorts = container._msufA3LaneSlotSortSignatures
    UpdateAuraSlotEffectiveFilters(container, lane)
    local sortSignature = AuraSortSignature(lane)
    if sorts[slotKey] ~= sortSignature then
        local sortMethod, sortDirection = AuraSortEnums(lane)
        container:SetAuraSlotSortMethod(slotKey, sortMethod, sortDirection)
        sorts[slotKey] = sortSignature
    end
    return true
end

function Containers.UpdateGroupFlowLane(container, lane, state)
    state = state or container
    if not (container and lane and state._msufA3ManagedGroupKey) then return false end
    local groupKey = state._msufA3ManagedGroupKey
    if not EnsureAuraGroupMaxFrameCount(container, state, groupKey, lane.max) then return false end
    UpdateAuraGroupEffectiveFilters(container, lane, state)
    local sortSignature = AuraSortSignature(lane)
    if state._msufA3SortSignature ~= sortSignature then
        local sortMethod, sortDirection = AuraSortEnums(lane)
        container:SetAuraGroupSortMethod(groupKey, sortMethod, sortDirection)
        state._msufA3SortSignature = sortSignature
    end
    if Containers.FlowPixelRefreshDue(container, state) then
        ApplyManagedAuraGroupLayout(container, groupKey, lane, state._msufA3FlowLayoutIndex, state)
    end
    return true
end

local function CreateManagedDispelSensor(container, sensor, parentFrame)
    if not container then return nil end
    A3.nativeAuraRuntimeAvailable = true
    container._msufA3ManagedAuraSlots = true
    container._msufA3NativeLane = sensor.kind
    container._msufA3NativeRegistered = nil
    container._msufA3NativeRegistrationPending = nil
    container.unit = sensor.unit
    container.createdButtons = sensor.max or 1
    container._msufA3SensorSlotFilterStrings = {}
    ConfigureNativeAuraContainer(container, sensor.unit)
    SyncDispelSensorGeometry(container, sensor, parentFrame)

    for i = 1, container.createdButtons do
        local slotKey = ManagedAuraKey(sensor) .. "_" .. tostring(i)
        container:AddAuraSlot(slotKey, sensor.nativeFilter, BuildManagedAuraSlotOptions(container, sensor, parentFrame, i, i))
        container._msufA3SensorSlotFilterStrings[slotKey] = sensor.nativeFilter
    end
    return PublishNativeContainer(container)
end

--- Symbol sensors in ALL mode narrow each slot to one dispel type; the PTR 8
--- Purge sensor narrows its single helpful slot to isStealable=true. Returns
--- the signature so the update path can skip a redundant native call.
function DS.SlotCandidateFilters(sensor, sensorIndex)
    local slot = sensor and sensor.visual == "symbol" and sensor.slots and sensor.slots[sensorIndex]
    if not slot then
        return sensor and sensor.candidateFilters, sensor and sensor.candidateFilterSignature
    end
    return slot.candidateFilters, slot.candidateFilterSignature
end

local function AddDispelSensorSlots(container, sensors, parentFrame, firstButtonIndex)
    local buttonIndex = firstButtonIndex or 0
    local first = buttonIndex + 1
    local slots, bySelection = container._msufA3SensorButtonSlots, {}
    -- Compile the whole selection plan before AddAuraSlot: its initializer can
    -- run immediately and seals each visual. Only exact selection/identity
    -- matches share a slot; ALL symbols retain one selection per dispel type.
    for sourceIndex = 1, #sensors do
        local sensor = sensors[sourceIndex]
        for sensorIndex = 1, math_max(1, sensor.max or 1) do
            local _, candidateSignature = DS.SlotCandidateFilters(sensor, sensorIndex)
            local key = sensor.nativeFilter .. "\030" .. tostring(candidateSignature)
                .. "\030" .. tostring(sensor.identityCandidateMode)
            local slot = bySelection[key]
            if slot then
                slot.visuals = slot.visuals or { { sensor = slot.sensor, sensorIndex = slot.sensorIndex } }
                slot.visuals[#slot.visuals + 1] = { sensor = sensor, sensorIndex = sensorIndex }
            else
                buttonIndex = buttonIndex + 1
                slot = { sensor = sensor, sensorIndex = sensorIndex, sourceIndex = sourceIndex,
                    slotKey = ManagedAuraKey(sensor) .. "_" .. tostring(sensorIndex) }
                slots[buttonIndex], bySelection[key] = slot, slot
            end
        end
    end
    local filters, candidates = {}, {}
    container._msufA3SensorSlotFilterStrings = filters
    container._msufA3SensorSlotCandidateSignatures = candidates
    for i = first, buttonIndex do
        local slot = slots[i]
        local sensor, slotKey = slot.sensor, slot.slotKey
        container:AddAuraSlot(slotKey, sensor.nativeFilter,
            BuildManagedAuraSlotOptions(container, sensor, parentFrame, i, slot.sensorIndex, slot.visuals))
        filters[slotKey] = sensor.nativeFilter
        local candidateFilters, candidateSignature = DS.SlotCandidateFilters(sensor, slot.sensorIndex)
        if candidateFilters then
            container:SetAuraSlotCandidateFilters(slotKey, candidateFilters)
        end
        candidates[slotKey] = candidateSignature
    end
    container._msufA3SensorButtonStart = first
    container._msufA3SensorButtonEnd = buttonIndex
    return buttonIndex
end

-- Sensor owners fill their unit frame's root at the health base level.
local function AnchorSensorContainer(container, parentFrame)
    local root = container:GetParent()
    if root then container:SetAllPoints(root) end
    if parentFrame and container.SetFrameLevel then
        -- The container owns native assignment only. Keep it at the health
        -- base so each AuraButton's explicit effect level remains authoritative
        -- and is not inherited above text/status overlays.
        container:SetFrameLevel((parentFrame:GetFrameLevel() or 0) + 1)
        SyncFrameStrata(container, ReadParentFrameStrata(parentFrame))
    end
end

local function SyncDispelSensorRootGeometry(container, sensorRoot, parentFrame, forceGeometry)
    if not (container and sensorRoot and sensorRoot.sensorRoot == true) then return false end
    forceGeometry = forceGeometry == true or container._msufA3ForceManagedAuraGeometry == true
    parentFrame = parentFrame or container._msufA3ParentFrame or container:GetParent()
    if not parentFrame then return false end
    container._msufA3NativeLaneConfig = sensorRoot
    container._msufA3ParentFrame = parentFrame
    local sig = sensorRoot._msufA3LayoutSignature
    if forceGeometry ~= true
        and sig ~= nil
        and container._msufA3GeomSig == sig
        and container._msufA3GeomParent == parentFrame
    then
        return true
    end
    container._msufA3GeomSig = sig
    container._msufA3GeomParent = parentFrame
    AnchorSensorContainer(container, parentFrame)
    -- AuraButton setup is callback-only on PTR 5. Layout changes are part of
    -- the structural signature and replace this container instead.
    if forceGeometry == true then container._msufA3ForceManagedAuraGeometry = nil end
    return true
end

local function CreateManagedDispelSensorRoot(container, sensorRoot, parentFrame)
    if not container then return nil end
    A3.nativeAuraRuntimeAvailable = true
    container._msufA3ManagedAuraSlots = true
    container._msufA3NativeLane = sensorRoot.kind
    container._msufA3NativeRegistered = nil
    container._msufA3NativeRegistrationPending = nil
    container._msufA3SensorButtonSlots = {}
    container._msufA3SensorSlotFilterStrings = {}
    container.unit = sensorRoot.unit
    container.createdButtons = sensorRoot.max or 1
    ConfigureNativeAuraContainer(container, sensorRoot.unit)
    SyncDispelSensorRootGeometry(container, sensorRoot, parentFrame)

    local sensors = sensorRoot.sensors or {}
    local buttonIndex = AddDispelSensorSlots(container, sensors, parentFrame, 0)
    container.createdButtons = buttonIndex
    return PublishNativeContainer(container)
end

local function UpdateDispelSensorRootSlots(container, sensorRoot)
    local slots = container and container._msufA3SensorButtonSlots
    local sensors = sensorRoot and sensorRoot.sensors
    if not (slots and type(sensors) == "table") then return false end
    local filters, candidates = container._msufA3SensorSlotFilterStrings, container._msufA3SensorSlotCandidateSignatures
    for i = container._msufA3SensorButtonStart, container._msufA3SensorButtonEnd do
        local slot = slots[i]
        local sensor = sensors[slot.sourceIndex]
        local slotKey = slot.slotKey
        slot.sensor = sensor
        if filters[slotKey] ~= sensor.nativeFilter then
            container:SetAuraSlotFilterString(slotKey, sensor.nativeFilter)
            filters[slotKey] = sensor.nativeFilter
        end
        local candidateFilters, candidateSignature = DS.SlotCandidateFilters(sensor, slot.sensorIndex)
        if candidates[slotKey] ~= candidateSignature then
            container:SetAuraSlotCandidateFilters(slotKey, candidateFilters)
            candidates[slotKey] = candidateSignature
        end
    end
    return true
end

SyncDispelSensorGeometry = function(container, sensor, parentFrame, forceGeometry)
    if not (container and sensor) then return false end
    forceGeometry = forceGeometry == true or container._msufA3ForceManagedAuraGeometry == true
    parentFrame = parentFrame or container._msufA3ParentFrame or container:GetParent()
    if not parentFrame then return false end
    container._msufA3NativeLaneConfig = sensor
    container._msufA3ParentFrame = parentFrame
    local target = DispelSensorTarget(parentFrame, sensor)
    local sig = sensor._msufA3LayoutSignature or SensorLayoutSignature(sensor)
    if forceGeometry ~= true
        and sig ~= nil
        and container._msufA3GeomSig == sig
        and container._msufA3GeomParent == parentFrame
        and container._msufA3GeomTarget == target
    then
        return true
    end
    container._msufA3GeomSig = sig
    container._msufA3GeomParent = parentFrame
    container._msufA3GeomTarget = target
    AnchorSensorContainer(container, parentFrame)
    -- Do not touch already initialized AuraButtons here; they may be forbidden
    -- while aura data is secret.
    if forceGeometry == true then container._msufA3ForceManagedAuraGeometry = nil end
    return true
end

local function CreateNativeDispelSensor(root, sensor, parentFrame)
    if not NativeAuraRuntimeReady() then return nil end
    local container = CreateNativeAuraContainer(root)
    if not container then return nil end
    return CreateManagedDispelSensor(container, sensor, parentFrame)
end

local function CreateNativeDispelSensorRoot(root, sensorRoot, parentFrame)
    if not NativeAuraRuntimeReady() then return nil end
    local container = CreateNativeAuraContainer(root)
    if not container then return nil end
    return CreateManagedDispelSensorRoot(container, sensorRoot, parentFrame)
end

local function SyncGroupSlotsGeometry(container, groupSlots, parentFrame, forceGeometry)
    parentFrame = parentFrame or container._msufA3ParentFrame or container:GetParent()
    if not parentFrame then return false end
    local ok = true
    local sensorRoot = groupSlots.sensorRoot
    local spellRoot = groupSlots.spellIndicatorRoot
    local flowLane = groupSlots.flowGeometry or groupSlots.flowLane
    -- Fixed AuraSlot buttons receive their final geometry in initializeFrame.
    -- Without a flow group, retain the existing full-root container geometry;
    -- when Spell Indicators share that slot-only owner, SyncGeometry owns its
    -- full-root anchor and birth-only frame level so forced syncs cannot shift
    -- sealed buttons by +1. With a flow group, SyncContainerGeometry owns the
    -- container's host anchor, strata, and level while SyncGeometry skips them.
    if sensorRoot and not flowLane and not spellRoot then
        ok = SyncDispelSensorRootGeometry(container, sensorRoot, parentFrame, forceGeometry) and ok
    end
    if spellRoot then
        -- A flowing lane in the same container owns its anchor, strata, and level; see SyncGeometry.
        ok = SpellIndicatorsRuntime.SyncGeometry(container, spellRoot, parentFrame, forceGeometry,
            flowLane ~= nil) and ok
    end
    if flowLane then
        ok = SyncContainerGeometry(container, flowLane, parentFrame, forceGeometry, true) and ok
    elseif not sensorRoot and not spellRoot
        and (forceGeometry == true or container._msufA3LaneSlotParent ~= parentFrame) then
        local root = container:GetParent()
        if root then container:SetAllPoints(root) end
        if container.SetFrameLevel then container:SetFrameLevel((parentFrame:GetFrameLevel() or 0) + 1) end
        SyncFrameStrata(container, ReadParentFrameStrata(parentFrame))
        container._msufA3LaneSlotParent = parentFrame
    end
    container._msufA3NativeLaneConfig = groupSlots
    container._msufA3ParentFrame = parentFrame
    if container._msufA3FixedButtonCount ~= nil then
        container.createdButtons = container._msufA3FixedButtonCount
            + (flowLane and flowLane.max or 0)
    end
    -- Last container-level write is done: re-assert the absolute level of every
    -- full-frame effect surface so a moved container cannot carry it out of its
    -- configured 0..30 slot.
    SpellIndicatorsRuntime.RefreshFrameEffects(parentFrame)
    return ok
end

local function AddManagedFlowGroup(container, lane, state, index)
    local nativeFilter, candidateFilters, candidateFilterSignature = EffectiveLaneFilters(lane)
    local key = ManagedAuraKey(lane)
    if not RegisterManagedAuraGroup(container, key, nativeFilter, lane, lane.max, candidateFilters, state) then
        return false
    end
    state._msufA3ManagedGroupKey = key
    state._msufA3FilterString = nativeFilter
    state._msufA3MaxFrameCount = lane.max
    state._msufA3CandidateFilterSignature = candidateFilterSignature
    state._msufA3SortSignature = AuraSortSignature(lane)
    return ApplyManagedAuraGroupLayout(container, key, lane, index, state)
end

local function RefreshPixelFlowGroup(container, lane, state)
    if lane and state and state._msufA3ManagedGroupKey then
        ApplyManagedAuraGroupLayout(container, state._msufA3ManagedGroupKey, lane, state._msufA3FlowLayoutIndex, state)
    end
end

local function FlowPixelsBlocked()
    return IsCombatLocked() or AuraRuntimeCombatBlocked()
end

function Containers.FlowPixelRefreshDue(container, state)
    return state._msufA3FlowPixelRevision ~= A3._pixelLayoutRevision
        and not FlowPixelsBlocked() and GridPixel(container) ~= nil
end

function Containers.CatchUpPendingFlow(container)
    if FlowPixelsBlocked() then
        -- Registration clears its own pending flag. Keep the missed sweep on the regen driver.
        if not A3._pixelLayoutPending then A3.RefreshPixelLayout() end
    elseif GridPixel(container) then
        Containers.RefreshFlowOwner(container, container._msufA3NativeLaneConfig)
    end
end

function Containers.RefreshFlowOwner(container, config)
    local flow = config
    if container._msufA3GroupSlotsRoot == true then
        flow = config.flowLane
        RefreshPixelFlowGroup(container, flow, container)
        RefreshPixelFlowGroup(container, config.trailingFlowLane, container._msufA3TrailingFlowGroup)
    elseif container._msufA3PriorityAuraGroups == true then
        ApplyPriorityFlowGeometry(container, config)
    else
        RefreshPixelFlowGroup(container, config, container)
    end
    if flow then
        ApplyItemEnchantmentFlow(container, flow)
        SyncPixelFlow(container, config.flowGeometry or flow)
    end
end

function Containers.RefreshFlowPixels(advanceRevision)
    if FlowPixelsBlocked() then return false end
    if advanceRevision then A3._pixelLayoutRevision = (A3._pixelLayoutRevision or 0) + 1 end
    for container in pairs(pixelFlowOwners) do
        local config = container._msufA3NativeLaneConfig
        local pixel = config and container._msufA3NativeRegistered == true and GridPixel(container)
        if pixel then
            if pixel ~= container._msufA3FlowPixel then
                Containers.RefreshFlowOwner(container, config)
            else
                container._msufA3FlowPixelRevision = A3._pixelLayoutRevision
                local trailing = container._msufA3TrailingFlowGroup
                if trailing then trailing._msufA3FlowPixelRevision = A3._pixelLayoutRevision end
            end
        end
    end
    return true
end

local function AbortGroupSlotsBuild(container, parentFrame)
    if container._msufA3SpellIndicatorRoot == true then
        SpellIndicatorsRuntime.ReleaseContainerEffects(container, parentFrame)
    end
    if container.Hide then container:Hide() end
    if container._msufA3LayoutHost and container._msufA3LayoutHost.Hide then
        container._msufA3LayoutHost:Hide()
    end
    return nil
end

local function CreateManagedGroupSlots(container, groupSlots, parentFrame)
    if not container then return nil end
    A3.nativeAuraRuntimeAvailable = true
    container._msufA3ManagedAuraSlots = true
    container._msufA3GroupSlotsRoot = true
    container._msufA3NativeLane = groupSlots.kind
    container._msufA3NativeRegistered = nil
    container._msufA3NativeRegistrationPending = nil
    container._msufA3SensorButtonSlots = {}
    container._msufA3LaneSlotFilterStrings = {}
    container._msufA3LaneSlotCandidateSignatures = {}
    container._msufA3LaneSlotSortSignatures = {}
    container._msufA3GroupRootKey = groupSlots.rootKey or "GroupSlots"
    container.unit = groupSlots.unit
    ConfigureNativeAuraContainer(container, groupSlots.unit)
    container:SetAlpha(1)
    local flowLane = groupSlots.flowLane
    if flowLane then
        local root = container._msufA3Root or container:GetParent()
        local host = PixelLayoutRegion(CreateFrame("Frame", nil, root))
        if not host then return nil end
        container._msufA3LayoutHost = host
    end
    if not SyncGroupSlotsGeometry(container, groupSlots, parentFrame) then return nil end

    local buttonIndex = 0
    local spellRoot = groupSlots.spellIndicatorRoot
    if spellRoot then
        buttonIndex = SpellIndicatorsRuntime.AttachSlots(container, spellRoot)
    end
    local sensorRoot = groupSlots.sensorRoot
    local sensors = sensorRoot and sensorRoot.sensors or nil
    if sensors then
        buttonIndex = AddDispelSensorSlots(container, sensors, parentFrame, buttonIndex)
    end
    local slotLanes = groupSlots.slotLanes
    if slotLanes then
        for i = 1, #slotLanes do
            local lane = slotLanes[i]
            local slotKey = GroupLaneSlotKey(lane)
            local nativeFilter, _, candidateFilterSignature = EffectiveLaneFilters(lane)
            buttonIndex = buttonIndex + 1
            container:AddAuraSlot(slotKey, nativeFilter,
                BuildGroupLaneSlotOptions(container, lane, parentFrame, buttonIndex))
            container._msufA3LaneSlotFilterStrings[slotKey] = nativeFilter
            container._msufA3LaneSlotCandidateSignatures[slotKey] = candidateFilterSignature
            container._msufA3LaneSlotSortSignatures[slotKey] = AuraSortSignature(lane)
        end
    end
    container._msufA3FixedButtonCount = buttonIndex
    if flowLane then
        container._msufA3ManagedAuraGroups = true
        local trailing = groupSlots.trailingFlowLane
        if not AddManagedFlowGroup(container, flowLane, container, trailing and 1 or nil) then
            return AbortGroupSlotsBuild(container, parentFrame)
        end
        buttonIndex = buttonIndex + (flowLane.max or 0)
        if trailing then
            local state = {}
            container._msufA3TrailingFlowGroup = state
            if not AddManagedFlowGroup(container, trailing, state, 2) then
                return AbortGroupSlotsBuild(container, parentFrame)
            end
            AttachItemEnchantments(container, flowLane, 0)
            buttonIndex = buttonIndex + trailing.max
        end
    end
    container.createdButtons = buttonIndex
    container._msufA3NativeLaneConfig = groupSlots
    return PublishNativeContainer(container)
end

local function HeaderGroupSlotsContainer(root, parentFrame)
    local container = parentFrame and parentFrame.AuraContainer
    if not container or container._msufA3HeaderContainerConsumed == true then return nil end
    if not ValidateNativeAuraContainerContract(container) then return nil end
    -- The header births this owner in the restricted environment, so it never
    -- passes CreateNativeAuraContainer's rounding. Give adopted owners the
    -- same root-only rounding on Midnight and Forever. No child masks or
    -- profile geometry are changed; clients without the API keep their layout.
    local roundLayout = MSUF.Util and MSUF.Util.EnablePixelPerfectLayout
    if roundLayout then roundLayout(container) end
    container._msufA3HeaderContainerConsumed = true
    container._msufA3Root = root
    return container
end

local function RememberGroupOwner(parentFrame, rootKey, container)
    if not (parentFrame and rootKey and container) then return end
    local owners = parentFrame._msufA3GroupOwners
    if not owners then
        owners = {}
        parentFrame._msufA3GroupOwners = owners
    end
    owners[rootKey] = container
end

local function CreateNativeGroupSlots(root, groupSlots, parentFrame)
    if not NativeAuraRuntimeReady() then return nil end
    -- SecureGroupHeader births one container with each party/raid child. Adopt
    -- it once for the fixed-slot owner; structural replacements deliberately
    -- fall back to a fresh container because AuraSlot definitions are immutable.
    local wasBlocked = deferBatchBlocked
    local container = groupSlots.rootKey == "GroupSlots" and HeaderGroupSlotsContainer(root, parentFrame)
        or CreateNativeAuraContainer(root)
    if not container then return nil end
    local built = CreateManagedGroupSlots(container, groupSlots, parentFrame)
    if not built and not wasBlocked and deferBatchBlocked then
        local retry = CreateNativeAuraContainer(root)
        if retry then return CreateManagedGroupSlots(retry, groupSlots, parentFrame) end
    end
    return built
end

-- World transitions are the only path that deliberately distrusts cached
-- desired geometry. Keep the dispatch here so every managed Auras3 container
-- gets one cache-bypassing repair without adding live GetPoint work to normal
-- UNIT_AURA updates.
Containers.ManagedAuraContainerSupportsGeometryRepair = function(container)
    if not container then return false end
    if container._msufA3SpellIndicatorRoot == true then
        return true
    end
    return type(container._msufA3NativeLaneConfig) == "table"
end

Containers.SyncManagedAuraContainerGeometry = function(container, forceGeometry)
    if not Containers.ManagedAuraContainerSupportsGeometryRepair(container) then return false end
    forceGeometry = forceGeometry == true
        or container._msufA3ForceManagedAuraGeometry == true
        or container._msufA3ForceSpellIndicatorGeometry == true
    local lane = container._msufA3NativeLaneConfig
    local parentFrame = container._msufA3ParentFrame
    local ok
    if container._msufA3GroupSlotsRoot == true then
        ok = SyncGroupSlotsGeometry(container, lane, parentFrame, forceGeometry)
    elseif container._msufA3SpellIndicatorRoot == true then
        -- This boolean sync API cannot hand a replacement back to callers
        -- holding the old container. Keep a native-button repair pending here;
        -- the direct identity pass recreates it after leaving the set iterator.
        ok = SpellIndicatorsRuntime.SyncGeometry(container, lane, parentFrame, forceGeometry)
    elseif lane and lane.sensorRoot == true then
        ok = SyncDispelSensorRootGeometry(container, lane, parentFrame, forceGeometry)
    elseif lane and lane.sensor == true then
        ok = SyncDispelSensorGeometry(container, lane, parentFrame, forceGeometry)
    else
        ok = SyncContainerGeometry(container, lane, parentFrame, forceGeometry)
    end
    if ok == true and forceGeometry == true then
        container._msufA3ForceManagedAuraGeometry = nil
        if container._msufA3SpellIndicatorRoot ~= true and container._msufA3GroupSlotsRoot ~= true then
            container._msufA3ForceSpellIndicatorGeometry = nil
        end
    end
    return ok == true
end

ConfigureContainer = function(container, lane, parentFrame)
    container._msufA3NativeLane = lane.kind
    container._msufA3NativeRegistered = nil
    container._msufA3NativeRegistrationPending = nil
    container.unit = lane.unit
    SyncContainerGeometry(container, lane, parentFrame)
end

Containers.NativeContainerVisible = function(container)
    if not container then return false end
    -- Native AuraContainers are Frames: IsVisible already includes both their
    -- own shown state and inherited parent visibility. Fall back to IsShown
    -- only for lightweight test/compatibility objects without IsVisible.
    if type(container.IsVisible) == "function" then
        return container:IsVisible() == true
    end
    if type(container.IsShown) == "function" then
        return container:IsShown() == true
    end
    return true
end

local exports = {
    ApplyManagedAuraGroupLayout = ApplyManagedAuraGroupLayout,
    CanResizeAuraGroup = CanResizeAuraGroup,
    CreateManagedNativeLane = CreateManagedNativeLane,
    CreateManagedNativeSlotLane = CreateManagedNativeSlotLane,
    CreateManagedPriorityNativeLane = CreateManagedPriorityNativeLane,
    CreateNativeAuraContainer = CreateNativeAuraContainer,
    CreateNativeDispelSensor = CreateNativeDispelSensor,
    CreateNativeDispelSensorRoot = CreateNativeDispelSensorRoot,
    CreateNativeGroupSlots = CreateNativeGroupSlots,
    EnsureAuraGroupMaxFrameCount = EnsureAuraGroupMaxFrameCount,
    IsDeferBatchBlocked = IsDeferBatchBlocked,
    ManagedAuraKey = ManagedAuraKey,
    RememberGroupOwner = RememberGroupOwner,
    SyncDispelSensorGeometry = SyncDispelSensorGeometry,
    SyncDispelSensorRootGeometry = SyncDispelSensorRootGeometry,
    SyncGroupSlotsGeometry = SyncGroupSlotsGeometry,
    UpdateAuraGroupEffectiveFilters = UpdateAuraGroupEffectiveFilters,
    UpdateAuraSlotEffectiveFilters = UpdateAuraSlotEffectiveFilters,
    UpdateDispelSensorRootSlots = UpdateDispelSensorRootSlots,
    -- Bootstrap-only cycle resolution; no lookup or forwarding wrapper is added to events.
    Bind = function(dependencies)
        RegisterNativeContainer = dependencies.RegisterNativeContainer
    end,
}
for name, value in pairs(exports) do Containers[name] = value end
return Containers
end
