-- Auras3 runtime: OwnerConfig.
-- Compile independent neutral, friendly and enemy owner partitions. A container-level gate covers all its slots, so different policies cannot share an owner.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
MSUF.Auras3RuntimeFactories.OwnerConfig = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local Runtime = A3.Runtime
local OwnerConfig = Runtime.OwnerConfig
local SpellIndicatorsRuntime = A3.SpellIndicators
local math_max = math.max
local pairs = pairs
local table_concat = table.concat
local tostring = tostring
local type = type
local SensorLayoutSignature = dependencies.Signatures.SensorLayoutSignature
local SensorStructuralSignature = dependencies.Signatures.SensorStructuralSignature

local DISPEL_SENSOR_ORDER = { "dispelBorder", "purgeBorder", "dispelOverlay", "dispelCorner", "dispelSymbol", "debuffStripe" }
A3._normalAuraLaneOrder = {
    "buff", "trackedBuff", "debuff", "external",
    "custom1", "custom2", "custom3", "custom4", "defensivePortrait", "targetDotPortrait", "petHoTs", "crowdControlPortrait",
}
local NORMAL_LANE_ROOT_KEYS = {
    "Buffs", "TrackedBuffs", "Debuffs", "Externals",
    "CustomAuras1", "CustomAuras2", "CustomAuras3", "CustomAuras4", "DefensivePortrait", "TargetDotPortrait", "PetHoTs", "CrowdControlPortrait",
}
local EFFECT_ROOT_FIELDS = {
    "spellIndicators", "spellIndicatorsAssist", "spellIndicatorsHostile",
    "laneEffects", "laneEffectsAssist", "laneEffectsHostile",
    "targetDotEffects", "targetDotEffectsAssist", "targetDotEffectsHostile",
}
local EFFECT_ROOT_KEYS = {
    "SpellIndicators", "SpellIndicatorsAssist", "SpellIndicatorsHostile",
    "LaneEffects", "LaneEffectsAssist", "LaneEffectsHostile",
    "TargetDotEffects", "TargetDotEffectsAssist", "TargetDotEffectsHostile",
}
local UNIT_OWNER_KEYS = {
    "DispelSensor", "DispelSensorNeutral", "DispelSensorHostile",
    "UnitAuraNeutral", "UnitAuraAssist", "UnitAuraHostile", "GroupAuraFlow",
}
local GROUP_OWNER_KEYS = { "GroupSlots", "GroupAuraAssist", "GroupAuraHostile", "GroupAuraFlow" }

-- Blizzard attaches UNIT_FLAGS + UNIT_FACTION full-reparse listeners to the
-- entire AuraContainer whenever ANY group or slot carries includeSpellIDs or
-- excludeSpellIDs (Blizzard_AuraContainerUtil.AppendCandidateFilterUnitEvents).
local function LaneUsesExactSpellIDs(lane)
    if not lane then return false end
    if lane._msufA3BigDefensiveCandidateFilters then return true end
    local cf = lane.candidateFilters
    return cf ~= nil and (cf.includeSpellIDs ~= nil or cf.excludeSpellIDs ~= nil)
end

local function SensorRootUsesExactSpellIDs(sensorRoot)
    local sensors = sensorRoot and sensorRoot.sensors
    if type(sensors) ~= "table" then return false end
    for i = 1, #sensors do
        if LaneUsesExactSpellIDs(sensors[i]) then return true end
    end
    return false
end

-- One native owner per identity polarity: the container is the alpha sink of
-- the Unit identity gate, so assist-gated cleanse visuals and the ungated
-- "Any dispel type" / Purge / "cast by me" sensors can never share one.
-- Group sensors use the existing neutral/assist/hostile owner partitions.
local function BuildDispelSensorRootConfig(sensors, identityCandidateMode, rootKey, preview)
    if type(sensors) ~= "table" then return nil end
    local list, structuralParts, layoutParts, unit, maxCount, layer
    for i = 1, #DISPEL_SENSOR_ORDER do
        local sensor = sensors[DISPEL_SENSOR_ORDER[i]]
        if sensor and sensor.enabled == true and (preview or sensor.identityCandidateMode == identityCandidateMode) then
            if not list then
                list, structuralParts, layoutParts = {}, {}, {}
                unit = sensor.unit
                maxCount = 0
                layer = 0
            end
            list[#list + 1] = sensor
            local structure, layout = sensor._msufA3StructuralSignature
            if not structure then structure, layout = SensorStructuralSignature(sensor) end
            structuralParts[#structuralParts + 1] = structure
            layoutParts[#layoutParts + 1] = sensor._msufA3LayoutSignature or layout or SensorLayoutSignature(sensor)
            maxCount = maxCount + math_max(1, sensor.max or 1)
            layer = math_max(layer, sensor.layer or 0)
        end
    end
    if not list then return nil end
    return {
        sensor = true,
        sensorRoot = true,
        kind = "dispelSensors",
        rootKey = rootKey or "DispelSensor",
        unit = unit,
        enabled = true,
        sensors = list,
        max = maxCount,
        layer = layer,
        identityCandidateMode = identityCandidateMode,
        _msufA3StructuralSignature = "identity:" .. tostring(identityCandidateMode or "neutral")
            .. "\029" .. table_concat(structuralParts, "\029"),
        _msufA3LayoutSignature = table_concat(layoutParts, "\029"),
    }
end

local function GetDispelSensorRootConfig(cfg)
    if not cfg then return nil end
    local cached = cfg.sensorRoot
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    -- Group owners compile neutral sensors; Unit Frames compile their friendly
    -- cleanse visuals as the assist-polarity owner at the historical root key.
    local identityCandidateMode
    if cfg.group ~= true then identityCandidateMode = "assist" end
    cached = BuildDispelSensorRootConfig(cfg.sensors, identityCandidateMode, "DispelSensor",
        cfg.group == true and cfg.groupAssistGate ~= true)
    cfg.sensorRoot = cached or false
    return cached
end

-- Keep neutral and enemy-only sensors separate from friendly cleansing and
-- from each other: one container's identity alpha/enable gate covers all slots.
local function GetUnitDispelSensorRootConfig(cfg, identityCandidateMode)
    if not cfg or cfg.group == true then return nil end
    local cacheKey = identityCandidateMode == "hostile" and "hostileSensorRoot" or "neutralSensorRoot"
    local rootKey = identityCandidateMode == "hostile" and "DispelSensorHostile" or "DispelSensorNeutral"
    local cached = cfg[cacheKey]
    if cached ~= nil then
        return cached ~= false and cached or nil
    end
    cached = BuildDispelSensorRootConfig(cfg.sensors, identityCandidateMode, rootKey)
    cfg[cacheKey] = cached or false
    return cached
end
local function CombinedAuraBarOwner(cfg)
    local buff, debuff = MSUF.AuraConfig.CombinedAuraBarLanes(cfg.lanes)
    if not buff then return end
    local geometry = {}
    for key, value in pairs(buff) do geometry[key] = value end
    local template = getmetatable(buff)
    if template and template._msufA3GroupLayout then setmetatable(geometry, template) end
    geometry.combinedAuraBarFlow = true
    geometry.max = buff.max + debuff.max
    geometry.width, geometry.height = MSUF.AuraConfig.CombinedAuraBarBounds(buff, debuff)
    geometry._msufA3LayoutSignature = buff._msufA3LayoutSignature .. "\028" .. debuff._msufA3LayoutSignature
    return {
        kind = "combinedAuraBars", rootKey = "GroupAuraFlow", unit = buff.unit,
        flowLane = buff, trailingFlowLane = debuff, flowGeometry = geometry,
        ownedLaneKeys = { [buff.rootKey] = true, [debuff.rootKey] = true },
        _msufA3StructuralSignature = table_concat({ "combinedAuraBars", buff._msufA3StructuralSignature,
            debuff._msufA3StructuralSignature, tostring(buff.alpha), tostring(debuff.alpha) }, "\028"),
    }
end

local function UsesSeparateOwner(lane, buff, debuff)
    -- Portrait slots need their own holder as parent even on party frames.
    return lane and lane.enabled == true and lane ~= buff and lane ~= debuff and lane.portraitOverlay ~= true
end

local function BuildGroupAuraOwner(cfg, assistMode, includeFixed, rootKey, spellRootOverride)
    local sensorRoot = assistMode ~= nil and BuildDispelSensorRootConfig(cfg.sensors, assistMode)
        or (includeFixed and assistMode == nil and GetDispelSensorRootConfig(cfg)) or nil
    local spellRoot = spellRootOverride
    if spellRoot == nil and includeFixed and cfg.groupAssistGate ~= true then
        spellRoot = SpellIndicatorsRuntime.RootConfig(cfg)
    end
    local slotLanes, flowLane, fallbackFlowLane, ownedLaneKeys, signatureParts
    -- Sensors like Debuff Stripe inherit debuff candidateFilters (including
    -- excludeSpellIDs/includeSpellIDs). Treat an already ID-bearing owner as
    -- exact-ID capable and prefer absorbing an exact-ID flow lane so pure-token
    -- lanes (e.g. Buffs) stay free of UNIT_FLAGS/UNIT_FACTION full refreshes.
    local ownerHasExactIDs = spellRoot ~= nil or SensorRootUsesExactSpellIDs(sensorRoot)
    local keepPureTokens = assistMode == nil and sensorRoot ~= nil and not ownerHasExactIDs
    local lanes = cfg.lanes
    local joinedBuff, joinedDebuff = MSUF.AuraConfig.CombinedAuraBarLanes(lanes)
    local order = A3._normalAuraLaneOrder
    for i = 1, #order do
        local lane = lanes and lanes[order[i]]
        local laneAssistMode = cfg.groupAssistGate == true and lane and lane.groupAccessGate == true
            and lane.identityCandidateMode or nil
        if UsesSeparateOwner(lane, joinedBuff, joinedDebuff) and laneAssistMode == assistMode then
            local exactIDs = LaneUsesExactSpellIDs(lane)
            if not (keepPureTokens and exactIDs) then
                if lane.max == 1 then
                    slotLanes = slotLanes or {}
                    slotLanes[#slotLanes + 1] = lane
                    ownedLaneKeys = ownedLaneKeys or {}
                    ownedLaneKeys[lane.rootKey] = true
                elseif ownerHasExactIDs then
                    if exactIDs then
                        if not flowLane then flowLane = lane end
                    elseif not fallbackFlowLane then
                        fallbackFlowLane = lane
                    end
                elseif not flowLane then
                    flowLane = lane
                end
            end
        end
    end
    flowLane = flowLane or fallbackFlowLane
    if flowLane then
        ownedLaneKeys = ownedLaneKeys or {}
        ownedLaneKeys[flowLane.rootKey] = true
    end
    if not sensorRoot and not spellRoot and not slotLanes and not flowLane then return nil end

    signatureParts = {
        "identity:" .. tostring(assistMode or "neutral"),
        tostring(sensorRoot and sensorRoot._msufA3StructuralSignature or "-"),
        tostring(spellRoot and spellRoot._msufA3StructuralSignature or "-"),
        flowLane and ("flow:" .. tostring(flowLane.rootKey) .. ":"
            .. tostring(flowLane._msufA3StructuralSignature) .. "\030" .. tostring(flowLane.alpha)) or "-",
    }
    if slotLanes then
        for i = 1, #slotLanes do
            local lane = slotLanes[i]
            signatureParts[#signatureParts + 1] = "slot:" .. tostring(lane.rootKey) .. ":"
                .. tostring(lane._msufA3StructuralSignature) .. "\030" .. tostring(lane.alpha)
        end
    end
    return {
        kind = "groupAuraOwner",
        rootKey = rootKey,
        unit = (spellRoot or sensorRoot or flowLane or (slotLanes and slotLanes[1])).unit,
        sensorRoot = sensorRoot,
        spellIndicatorRoot = spellRoot,
        slotLanes = slotLanes,
        flowLane = flowLane,
        ownedLaneKeys = ownedLaneKeys,
        identityCandidateMode = assistMode,
        assistGated = assistMode ~= nil,
        _msufA3StructuralSignature = table_concat(signatureParts, "\028"),
    }
end

local function GetGroupSlotsRootConfig(cfg)
    if not (cfg and cfg.group == true) then return nil end
    local cached = cfg.groupSlotsRoot
    if cached ~= nil then return cached ~= false and cached or nil end

    local primary, secondary, tertiary
    if cfg.groupAssistGate == true then
        local spellRoot = SpellIndicatorsRuntime.RootConfig(cfg)
        local helpfulSpellRoot = SpellIndicatorsRuntime.PartitionRoot(
            spellRoot, "assist", "GroupSpellAssist")
        local hostileSpellRoot = SpellIndicatorsRuntime.PartitionRoot(
            spellRoot, "hostile", "GroupSpellHostile")
        local neutralSpellRoot = SpellIndicatorsRuntime.PartitionRoot(
            spellRoot, "neutral", "GroupSpellNeutral")
        primary = BuildGroupAuraOwner(cfg, nil, true, "GroupSlots", neutralSpellRoot)
        secondary = BuildGroupAuraOwner(cfg, "assist", false, "GroupAuraAssist", helpfulSpellRoot)
        tertiary = BuildGroupAuraOwner(cfg, "hostile", false, "GroupAuraHostile", hostileSpellRoot)
        if not primary then primary = BuildGroupAuraOwner(cfg, nil, true, "GroupSlots", false) end
        if not primary then
            primary = secondary or tertiary
            if primary == secondary then secondary = nil else tertiary = nil end
            if primary then primary.rootKey = "GroupSlots" end
        end
    else
        primary = BuildGroupAuraOwner(cfg, nil, true, "GroupSlots")
    end
    if not primary then
        cfg.groupSlotsRoot = false
        return nil
    end
    primary.secondaryRoot = secondary
    primary.tertiaryRoot = tertiary
    if secondary or tertiary then
        primary.allOwnedLaneKeys = {}
        for key in pairs(primary.ownedLaneKeys or {}) do primary.allOwnedLaneKeys[key] = true end
        for key in pairs(secondary and secondary.ownedLaneKeys or {}) do primary.allOwnedLaneKeys[key] = true end
        for key in pairs(tertiary and tertiary.ownedLaneKeys or {}) do primary.allOwnedLaneKeys[key] = true end
    else
        primary.allOwnedLaneKeys = primary.ownedLaneKeys
    end
    cfg.groupSlotsRoot = primary
    return primary
end

OwnerConfig.GetGroupSlotsRootConfig = GetGroupSlotsRootConfig

local function IsShareableUnitLane(lane, joinedBuff, joinedDebuff, identityMode)
    return UsesSeparateOwner(lane, joinedBuff, joinedDebuff)
        and lane.identityCandidateMode == identityMode
        and lane.customPriority ~= true
        and lane.weaponEnchants ~= true and not lane.pandemicFrameEffect
        and lane.kind ~= "petHoTs"
end

local function PackUnitAuraOwner(rootKey, unit, sensorRoot, identityMode, flow, slots)
    local owned, parts = {}, {}
    if sensorRoot then
        parts[1] = sensorRoot._msufA3StructuralSignature
    else
        parts[1] = "unitAura:" .. tostring(identityMode or "neutral")
    end
    if flow then
        owned[flow.rootKey] = true
        parts[#parts + 1] = flow.rootKey .. ":" .. flow._msufA3StructuralSignature .. "\030" .. tostring(flow.alpha)
    end
    for i = 1, slots and #slots or 0 do
        local lane = slots[i]
        owned[lane.rootKey] = true
        parts[#parts + 1] = lane.rootKey .. ":" .. lane._msufA3StructuralSignature .. "\030" .. tostring(lane.alpha)
    end
    return {
        kind = "unitAuraOwner", rootKey = rootKey, unit = unit, enabled = true,
        sensorRoot = sensorRoot, flowLane = flow, slotLanes = slots,
        identityCandidateMode = identityMode, ownedLaneKeys = owned,
        _msufA3StructuralSignature = table_concat(parts, "\028"),
    }
end

-- Share one native AuraContainer across compatible UnitFrame lanes of the same
-- polarity and exact-ID class. With a sensor root, preserve its historical key
-- and attach only pure-token lanes (keeping sensors free of UNIT_FLAGS churn).
-- Without a sensor (or for exact-ID lanes left unowned by a pure sensor),
-- consolidate whenever at least one max==1 slot shares with a flow lane or
-- sibling max==1 slot (cutting redundant UNIT_AURA + PrivateAura listeners).
local function BuildUnitAuraOwner(cfg, sensorRoot, identityMode, fallbackKey, filterMode)
    local lanes = cfg.lanes
    local joinedBuff, joinedDebuff = MSUF.AuraConfig.CombinedAuraBarLanes(lanes)
    local pureFlow, pureSlots, exactFlow, exactSlots
    for i = 1, #A3._normalAuraLaneOrder do
        local lane = lanes and lanes[A3._normalAuraLaneOrder[i]]
        if IsShareableUnitLane(lane, joinedBuff, joinedDebuff, identityMode) then
            local exact = LaneUsesExactSpellIDs(lane)
            if lane.max == 1 then
                if exact then
                    exactSlots = exactSlots or {}
                    exactSlots[#exactSlots + 1] = lane
                else
                    pureSlots = pureSlots or {}
                    pureSlots[#pureSlots + 1] = lane
                end
            elseif exact then
                if not exactFlow then exactFlow = lane end
            else
                if not pureFlow then pureFlow = lane end
            end
        end
    end
    if sensorRoot then
        if SensorRootUsesExactSpellIDs(sensorRoot) then
            if not exactFlow and not exactSlots then return sensorRoot end
            return PackUnitAuraOwner(sensorRoot.rootKey, sensorRoot.unit, sensorRoot, identityMode, exactFlow, exactSlots)
        end
        if not pureFlow and not pureSlots then return sensorRoot end
        return PackUnitAuraOwner(sensorRoot.rootKey, sensorRoot.unit, sensorRoot, identityMode, pureFlow, pureSlots)
    end
    if filterMode ~= "exact" then
        local pureCount = (pureFlow and 1 or 0) + (pureSlots and #pureSlots or 0)
        if pureSlots and pureCount >= 2 then
            return PackUnitAuraOwner(fallbackKey, (pureFlow or pureSlots[1]).unit, nil, identityMode, pureFlow, pureSlots)
        end
    end
    if filterMode ~= "pure" then
        local exactCount = (exactFlow and 1 or 0) + (exactSlots and #exactSlots or 0)
        if exactSlots and exactCount >= 2 then
            return PackUnitAuraOwner(fallbackKey, (exactFlow or exactSlots[1]).unit, nil, identityMode, exactFlow, exactSlots)
        end
    end
    return nil
end

-- Apply, refresh and reuse validation consume the same cold owner plan. This
-- prevents a lane merged at creation from acquiring a second update lifecycle.
local function GetNativeOwnerPlan(cfg)
    if cfg.nativeOwnerPlan then return cfg.nativeOwnerPlan end
    local group = cfg.group == true
    local plan = { keys = group and GROUP_OWNER_KEYS or UNIT_OWNER_KEYS, owners = {}, ownedLaneKeys = {} }
    local owners = plan.owners
    owners.GroupAuraFlow = CombinedAuraBarOwner(cfg)
    if group then
        local primary = GetGroupSlotsRootConfig(cfg)
        if primary then
            owners[primary.rootKey] = primary
            local secondary, tertiary = primary.secondaryRoot, primary.tertiaryRoot
            if secondary then owners[secondary.rootKey] = secondary end
            if tertiary then owners[tertiary.rootKey] = tertiary end
        end
    else
        local assistSensor = GetDispelSensorRootConfig(cfg)
        local neutralSensor = GetUnitDispelSensorRootConfig(cfg)
        local hostileSensor = GetUnitDispelSensorRootConfig(cfg, "hostile")
        owners.DispelSensor = assistSensor and BuildUnitAuraOwner(cfg, assistSensor, "assist") or nil
        owners.DispelSensorNeutral = neutralSensor and BuildUnitAuraOwner(cfg, neutralSensor, nil) or nil
        owners.DispelSensorHostile = hostileSensor and BuildUnitAuraOwner(cfg, hostileSensor, "hostile") or nil
        local function UnitFallbackMode(sensorRoot)
            if not sensorRoot then return nil end
            return SensorRootUsesExactSpellIDs(sensorRoot) and "pure" or "exact"
        end
        owners.UnitAuraNeutral = BuildUnitAuraOwner(cfg, nil, nil, "UnitAuraNeutral", UnitFallbackMode(neutralSensor))
        owners.UnitAuraAssist = BuildUnitAuraOwner(cfg, nil, "assist", "UnitAuraAssist", UnitFallbackMode(assistSensor))
        owners.UnitAuraHostile = BuildUnitAuraOwner(cfg, nil, "hostile", "UnitAuraHostile", UnitFallbackMode(hostileSensor))
    end
    for _, owner in pairs(owners) do
        for key in pairs(owner.ownedLaneKeys or {}) do plan.ownedLaneKeys[key] = true end
    end
    cfg.nativeOwnerPlan = plan
    return plan
end

local exports = {
    EFFECT_ROOT_FIELDS = EFFECT_ROOT_FIELDS,
    EFFECT_ROOT_KEYS = EFFECT_ROOT_KEYS,
    GetDispelSensorRootConfig = GetDispelSensorRootConfig,
    GetGroupSlotsRootConfig = GetGroupSlotsRootConfig,
    GetUnitDispelSensorRootConfig = GetUnitDispelSensorRootConfig,
    GetNativeOwnerPlan = GetNativeOwnerPlan,
    NORMAL_LANE_ROOT_KEYS = NORMAL_LANE_ROOT_KEYS,
}
for name, value in pairs(exports) do OwnerConfig[name] = value end
return OwnerConfig
end
