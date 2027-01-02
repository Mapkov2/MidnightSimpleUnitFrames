--- Classic feature compiler for the scan-based Auras3 runtime.
---
--- Retail 12.1 assigns custom aura groups and fixed indicators through
--- CustomAuraContainerTemplate. Mists/TBC expose the same AuraData/filter
--- contract, but not that protected container. This module translates the
--- shared MSUF profile model into ordinary scan lanes consumed by the Classic
--- backend. It owns no events and performs no polling.
if not select(2, ...).Client.IsClassic then return end

local _, MSUF = ...
local A3 = MSUF.MSUF_Auras3

local Features = A3.ClassicFeatures or {}
A3.ClassicFeatures = Features
--- Visuals.lua loads right before this file in every Game/<Flavor>/Auras.xml.
local Visuals = A3.ClassicVisuals
assert(type(Visuals) == "table", "Classic aura features require Game/Classic/Auras/MSUF_Auras3_Visuals.lua")

local type, tostring, tonumber, pairs, next = type, tostring, tonumber, pairs, next
local math_floor, math_max, math_min = math.floor, math.max, math.min
-- Debuffs this player can dispel, in the filter this client honours
-- (Game/Shared/Initialize.lua; Classic Era needs HARMFUL|RAID).
local DISPELLABLE_DEBUFF_FILTER = MSUF.Client.DispellableDebuffFilter or "HARMFUL|RAID_PLAYER_DISPELLABLE"
local UnitClass = UnitClass
local C_Spell = C_Spell
local GetSpellInfo = GetSpellInfo
local IsSecret = issecretvalue or function() return false end

local function Number(value, fallback, minValue, maxValue)
    value = tonumber(value)
    if value == nil then value = fallback end
    if minValue and value < minValue then value = minValue end
    if maxValue and value > maxValue then value = maxValue end
    return value
end

local function Round(value)
    value = tonumber(value) or 0
    return math_floor(value + 0.5)
end

local function Scope(unit)
    if type(unit) == "string" and unit:match("^boss%d+$") then return "boss" end
    return unit
end

local function SpellName(spellID)
    spellID = tonumber(spellID)
    if not (spellID and spellID > 0) then return nil end
    -- Legacy GetSpellInfo resolves synchronously on Classic clients, so the
    -- compile-time name hashes (rank/alias matching, auto-exclusions) are
    -- deterministic at login. C_Spell.GetSpellName is lazy-load backed and
    -- returned nil for uncached IDs, which left name hashes empty and let the
    -- same DoT render in both the custom container and the debuff lane.
    local name
    if type(GetSpellInfo) == "function" then
        name = GetSpellInfo(spellID)
    end
    if (type(name) ~= "string" or name == "")
        and C_Spell and type(C_Spell.GetSpellName) == "function" then
        name = C_Spell.GetSpellName(spellID)
    end
    return type(name) == "string" and name ~= "" and name or nil
end

local function SpellIDHash(value)
    local out, count = {}, 0
    local function Add(raw)
        local spellID = tonumber(type(raw) == "number" and raw or tostring(raw or ""):match("%d+"))
        if spellID and spellID > 0 then
            spellID = math_floor(spellID + 0.5)
            if out[spellID] ~= true then
                out[spellID] = true
                count = count + 1
            end
        end
    end
    if type(value) == "string" then
        for token in value:gmatch("%d+") do Add(token) end
    elseif type(value) == "table" then
        for key, enabled in pairs(value) do
            if enabled ~= false then
                Add((type(enabled) == "number" or type(enabled) == "string") and enabled or key)
            end
        end
    elseif value ~= nil then
        Add(value)
    end
    return count > 0 and out or nil
end

local function MergeSpellIDs(out, source, disabled)
    out = out or {}
    for spellID in pairs(source or {}) do
        if not (disabled and disabled[spellID] == true) then
            A3.AddAuraSpellIDAndAliases(out, spellID)
        end
    end
    return out
end

local function NameHash(spellIDs)
    local out
    for spellID in pairs(spellIDs or {}) do
        local name = SpellName(spellID)
        if name then
            out = out or {}
            out[name] = true
        end
    end
    return out
end

-- Only preset actions opt into rank-family matching. Manually entered IDs
-- retain exact-ID semantics, and deleted entries cannot leave active aliases.
function Features.ActiveRankFamilyNames(list)
    if type(list) ~= "table" or type(list.spells) ~= "table" or type(list.rankFamilySpellIDs) ~= "table" then return nil end
    local ids = {}
    for key, enabled in pairs(list.rankFamilySpellIDs) do
        -- Marker and spell can each be saved under the ID as text or as a number.
        local id = enabled == true and tonumber(key)
        if id and (list.spells[id] == true or list.spells[tostring(id)] == true) then ids[id] = true end
    end
    return NameHash(ids)
end

-- Saved order is cold configuration. Runtime comparisons read these maps only.
local function PriorityComparator(value, allowed)
    local ranks, names, listed, count = {}, {}, {}, 0
    local function Add(raw, rank)
        local id = tonumber(raw)
        if not id or not allowed[id] or ranks[id] then return end
        if not rank then
            count = count + 1
            rank, listed[count] = count, id
        end
        ranks[id] = rank
        local name = SpellName(id)
        if name and not names[name] then names[name] = rank end
    end
    if type(value) == "string" then
        for id in value:gmatch("%d+") do Add(id) end
    elseif type(value) == "table" then
        for i = 1, #value do Add(value[i]) end
    end
    -- An alias stands in the place of its spell, unless the list gives it its own.
    for rank = 1, count do
        local aliases = A3.AuraSpellIDAliases[listed[rank]]
        for i = 1, aliases and #aliases or 0 do Add(aliases[i], rank) end
    end
    local missing = {}
    for id in pairs(allowed) do if not ranks[id] then missing[#missing + 1] = id end end
    table.sort(missing)
    for i = 1, #missing do Add(missing[i]) end
    local PlainNumber, PlainString = Visuals.PlainNumber, Visuals.PlainString
    local function Rank(data)
        return ranks[PlainNumber(data.spellId)] or names[PlainString(data.name)] or math.huge
    end
    return function(a, b)
        local ar, br = Rank(a), Rank(b)
        if ar ~= br then return ar < br end
        return (PlainNumber(a.auraInstanceID) or 0) < (PlainNumber(b.auraInstanceID) or 0)
    end
end

--- Compile Retail's aura-filter model into a Classic-safe scan filter plus
--- post-scan requirements.  Mists/TBC expose most modern AuraData fields, but
--- their AuraUtil whitelist does not accept every Retail token (notably
--- IMPORTANT, DISPELLABLE, BOSS, STEALABLE, and !PLAYER).  Passing those
--- strings into GetAuraSlots can silently empty a lane, so Classic scans only
--- with the universally valid base token plus the stable PLAYER/nameplate
--- tokens and resolves all remaining requirements after the scan.
local function NewFilterRequirements()
    return {}
end

local function HasFilterRequirements(req)
    return req and next(req) ~= nil or false
end

local function FinalizeFilterPlan(helpful, includeNameplateOnly, req)
    local base = helpful and "HELPFUL" or "HARMFUL"
    local scanFilter = includeNameplateOnly and (base .. "|INCLUDE_NAME_PLATE_ONLY") or base
    -- PLAYER is the one inclusive Classic token that must be applied by the
    -- native API. AuraData source fields are incomplete on supported Classic
    -- clients, while Blizzard's own filter resolves player/pet ownership.
    local nativePlayerFilter = req and req.player == true and req.notPlayer ~= true or false
    if nativePlayerFilter then scanFilter = scanFilter .. "|PLAYER" end
    return {
        helpful = helpful == true,
        scanFilter = scanFilter,
        requirements = HasFilterRequirements(req) and req or nil,
        hasRequirements = HasFilterRequirements(req),
        nativePlayerFilter = nativePlayerFilter,
        needsPlayerFlag = req and (req.player == true or req.notPlayer == true) or false,
        needsCombatRefresh = req and req.raidInCombat == true or false,
    }
end


function Features.CompileSettingsFilter(filters, helpful)
    filters = type(filters) == "table" and filters.enabled ~= false and filters or {}
    local req = NewFilterRequirements()
    -- Classic deliberately exposes only the stable PLAYER token. Keep every
    -- other Retail-era setting untouched in SavedVariables so profiles can be
    -- moved between clients without losing their richer Retail configuration.
    if filters.onlyMine == true then req.player = true end
    return FinalizeFilterPlan(helpful, false, req)
end

--- Custom container filters. The menu offers a container the full Retail
--- switch set on every client (MSUF_Menu2_Model_Auras_Custom.lua), and
--- Retail ANDs each enabled switch into the container's native filter string
--- (NativeFilter in Auras3/Runtime/MSUF_Auras3_Runtime_ConfigValues.lua).
--- Classic resolves the same switches as post-scan requirements; only PLAYER
--- and the nameplate token reach the scan filter. Every token used here is in
--- the Classic AuraUtil.AuraFilters list, except IMPORTANT and DISPELLABLE,
--- which MatchFilterRequirements decides from the AuraData. Unit Buff/Debuff
--- lanes keep CompileSettingsFilter: their Classic menu offers Only mine alone.
function Features.CompileContainerFilter(filters, helpful)
    filters = type(filters) == "table" and filters.enabled ~= false and filters or {}
    local req = NewFilterRequirements()
    if filters.onlyMine == true then req.player = true end
    if filters.raid == true or filters.exclusive == "raid" then req.raid = true end
    if filters.raidInCombat == true then req.raidInCombat = true end
    if filters.includeDispellable == true or filters.dispellable == true then req.raidPlayerDispellable = true end
    if filters.dispellableAny == true then req.dispellableAny = true end
    if filters.onlyImportant == true then req.important = true end
    if helpful then
        if filters.cancelable == true then req.cancelable = true end
        if filters.notCancelable == true then req.notCancelable = true end
        if filters.externalDefensive == true then req.externalDefensive = true end
        if filters.bigDefensive == true then req.bigDefensive = true end
    elseif filters.crowdControl == true then
        req.crowdControl = true
    end
    return FinalizeFilterPlan(helpful, filters.includeNameplateOnly == true, req)
end

function Features.CompileRawFilter(filter, helpful)
    local req = NewFilterRequirements()
    local includeNameplateOnly = false
    for raw in tostring(filter or ""):gmatch("[^|]+") do
        local token = raw:upper():gsub("^%s+", ""):gsub("%s+$", "")
        if token == "PLAYER" then req.player = true
        elseif token == "!PLAYER" or token == "NOT_PLAYER" then req.notPlayer = true
        elseif token == "IMPORTANT" then req.important = true
        elseif token == "RAID" then req.raid = true
        elseif token == "RAID_IN_COMBAT" then req.raidInCombat = true
        elseif token == "RAID_PLAYER_DISPELLABLE" then req.raidPlayerDispellable = true
        elseif token == "DISPELLABLE" then req.dispellableAny = true
        elseif token == "CANCELABLE" then req.cancelable = true
        elseif token == "!CANCELABLE" or token == "NOT_CANCELABLE" then req.notCancelable = true
        elseif token == "CROWD_CONTROL" then req.crowdControl = true
        elseif token == "EXTERNAL_DEFENSIVE" then req.externalDefensive = true
        elseif token == "!EXTERNAL_DEFENSIVE" or token == "NOT_EXTERNAL_DEFENSIVE" then req.notExternalDefensive = true
        elseif token == "BIG_DEFENSIVE" then req.bigDefensive = true
        elseif token == "STEALABLE" then req.stealable = true
        elseif token == "BOSS" then req.boss = true
        elseif token == "INCLUDE_NAME_PLATE_ONLY" then includeNameplateOnly = true end
    end
    return FinalizeFilterPlan(helpful, includeNameplateOnly, req)
end

function Features.IsImportantAura(data)
    local rawSpellID = data and data.spellId
    local spellID = not IsSecret(rawSpellID) and tonumber(rawSpellID) or nil
    local isImportant = C_Spell and C_Spell.IsSpellImportant
    if not (spellID and type(isImportant) == "function") then return false end
    return isImportant(spellID) == true
end

function Features.IsExternalDefensiveAura(data)
    local rawSpellID = data and data.spellId
    local spellID = not IsSecret(rawSpellID) and tonumber(rawSpellID) or nil
    local isExternalDefensive = C_Spell and C_Spell.IsExternalDefensive
    if not (spellID and type(isExternalDefensive) == "function") then return nil end
    local result = isExternalDefensive(spellID)
    if IsSecret(result) then return nil end
    return result == true
end

--- mine is the lane's own answer to "cast by the player" (the backend keeps it
--- per lane, outside the shared AuraData); a caller without one may still
--- carry it on its data as isPlayerAura.
function Features.MatchFilterRequirements(plan, unit, data, matchFilter, mine)
    local req = plan and plan.requirements or plan
    if not req then return true end
    if mine == nil then mine = data.isPlayerAura == true end
    if req.player == true and mine ~= true then return false end
    if req.notPlayer == true and mine == true then return false end
    if req.important == true and not Features.IsImportantAura(data) then return false end
    -- A secret flag cannot prove the requirement.
    if req.stealable == true then
        local stealable = data.isStealable
        if IsSecret(stealable) or stealable ~= true then return false end
    end
    if req.boss == true then
        local boss = data.isBossAura
        if IsSecret(boss) or boss ~= true then return false end
    end
    if req.dispellableAny == true then
        local dispelName = not IsSecret(data.dispelName) and data.dispelName or nil
        if type(dispelName) ~= "string" or dispelName == "" then return false end
    end
    local auraInstanceID = data.auraInstanceID
    local base = plan and plan.helpful == false and "HARMFUL" or "HELPFUL"
    if req.raid == true and not matchFilter(unit, auraInstanceID, base .. "|RAID") then return false end
    if req.raidInCombat == true and not matchFilter(unit, auraInstanceID, base .. "|RAID_IN_COMBAT") then return false end
    if req.raidPlayerDispellable == true and not matchFilter(unit, auraInstanceID,
        base == "HARMFUL" and DISPELLABLE_DEBUFF_FILTER or (base .. "|RAID_PLAYER_DISPELLABLE")) then
        return false
    end
    if req.cancelable == true and not matchFilter(unit, auraInstanceID, "HELPFUL|CANCELABLE") then return false end
    if req.notCancelable == true and not matchFilter(unit, auraInstanceID, "HELPFUL|NOT_CANCELABLE") then return false end
    if req.crowdControl == true and not matchFilter(unit, auraInstanceID, "HARMFUL|CROWD_CONTROL") then return false end
    if req.externalDefensive == true or req.notExternalDefensive == true then
        local externalDefensive = Features.IsExternalDefensiveAura(data)
        if externalDefensive == nil then
            externalDefensive = type(matchFilter) == "function"
                and matchFilter(unit, auraInstanceID, "HELPFUL|EXTERNAL_DEFENSIVE") == true
                or false
        end
        if req.externalDefensive == true and externalDefensive ~= true then return false end
        if req.notExternalDefensive == true and externalDefensive == true then return false end
    end
    if req.bigDefensive == true
        and not matchFilter(unit, auraInstanceID, "HELPFUL|BIG_DEFENSIVE") then return false end
    return true
end

local function PlayerClass()
    if type(UnitClass) ~= "function" then return nil end
    local _, class = UnitClass("player")
    -- UnitClass is SecretWhenUnitIdentityRestricted on 12.x engines.
    if IsSecret(class) then return nil end
    return class
end

local function PlayerDefensiveHash(entry)
    local class = PlayerClass()
    local spells = class and A3.PlayerDefensiveData[class]
    local base = {}
    for i = 1, type(spells) == "table" and #spells or 0 do
        local spellID = tonumber(spells[i] and spells[i][1])
        if spellID then base[spellID] = true end
    end
    local disabled = SpellIDHash(entry and entry.disabledPredefinedSpellIDs)
    local out = MergeSpellIDs(nil, base, disabled)
    out = MergeSpellIDs(out, SpellIDHash(entry and (entry.spellIDs or entry.includeSpellIDs)))
    return next(out) and out or nil
end

local function TargetDotKnownHash()
    local cached = Features._targetDotKnownHash
    if cached then return cached end
    cached = {}
    for _, spells in pairs(A3.TargetDotData or {}) do
        for i = 1, #spells do
            local spellID = tonumber(spells[i] and spells[i][1])
            if spellID then cached[spellID] = true end
        end
    end
    Features._targetDotKnownHash = cached
    return cached
end

local function TargetDotHash(entry)
    local selected = SpellIDHash(entry and (entry.spellIDs or entry.includeSpellIDs))
    if not selected then return nil end
    local known = TargetDotKnownHash()
    local custom = SpellIDHash(entry and entry.customSpellIDs)
    local out = {}
    for spellID in pairs(selected) do
        if known[spellID] == true or (custom and custom[spellID] == true) then
            A3.AddAuraSpellIDAndAliases(out, spellID)
        end
    end
    return next(out) and out or nil
end

local function Growth(value)
    value = tostring(value or "LEFTDOWN"):upper():gsub("[^A-Z]", "")
    local vertical = value:find("UP", 1, true) == 1 or value:find("DOWN", 1, true) == 1
    local xSign = value:find("LEFT", 1, true) and -1 or 1
    local ySign = value:find("UP", 1, true) and 1 or -1
    return xSign, ySign, vertical
end

local function Grid(maxCount, perRow, vertical)
    if maxCount <= 0 then return 0, 0 end
    -- Up/Down (Single Column) is one column of every icon (PositionButton).
    if vertical then return 1, maxCount end
    local primary = math_min(maxCount, perRow)
    local secondary = math_floor((maxCount + perRow - 1) / perRow)
    return primary, secondary
end

local function ButtonAnchor(xSign, ySign)
    return (ySign > 0 and "BOTTOM" or "TOP") .. (xSign < 0 and "RIGHT" or "LEFT")
end

local function Anchor(value, fallback)
    value = tostring(value or ""):upper()
    if value == "TOPLEFT" or value == "TOP" or value == "TOPRIGHT"
        or value == "LEFT" or value == "CENTER" or value == "RIGHT"
        or value == "BOTTOMLEFT" or value == "BOTTOM" or value == "BOTTOMRIGHT" then
        return value
    end
    return fallback or "TOPRIGHT"
end

local function BaseLane(unit, kind, entry, index, spellIDs, helpful, rootKey, forcePlayer)
    local placed = type(entry.placed) == "table" and entry.placed or {}
    local filters = type(entry.filters) == "table" and entry.filters
        or { enabled = true, onlyMine = entry.onlyOwn == true }
    local activeFilters = filters.enabled ~= false and filters or nil
    local size = Number(placed.size, 24, 1, 128)
    local buttonWidth = tostring(placed.type or "icon"):lower() == "bar"
        and Number(placed.barWidth, 54, 1, 512) or size
    local buttonHeight = math_max(1, Round(size * Number(placed.iconHeightPercent, 100, 25, 200) / 100))
    local spacing = Number(placed.spacing, 2, 0, 64)
    local maxCount = Round(Number(placed.max, 8, 0, 40))
    local perRow = Round(Number(placed.perRow, 4, 1, 40))
    local xSign, ySign, vertical = Growth(placed.growth)
    local cols, rows = Grid(maxCount, perRow, vertical)
    local lanePadding = Round(Number(placed.stylePadding, 0, 0, 16))
    -- The Buff/Debuff lane parser (MSUF_Auras3_Compile.lua, loaded before any
    -- lane compiles) with the same Player & Priority First fallback, so one
    -- sort name orders a container and a lane alike.
    local Compile = A3._ClassicCompile
    local sortOrder = Compile.SortMode(placed.sortMethod, Compile.SORT_MODE.PLAYER_FIRST)
    -- Switching aura type can leave the other lane's saved sort choice behind.
    if sortOrder == (helpful and Compile.SORT_MODE.DEBUFF_TYPE or Compile.SORT_MODE.BIG_DEFENSIVE) then
        sortOrder = Compile.SORT_MODE.PLAYER_FIRST
    end
    if forcePlayer == true and (not activeFilters or activeFilters.onlyMine ~= true) then
        local source = activeFilters or {}
        activeFilters = {}
        for key, value in pairs(source) do activeFilters[key] = value end
        activeFilters.onlyMine = true
    end
    local filterPlan = Features.CompileContainerFilter(activeFilters, helpful)
    local filter = filterPlan.scanFilter
    local onlyMine = activeFilters and activeFilters.onlyMine == true or false
    local hasInclusive = filterPlan.hasRequirements == true
    --- Compile.lua defines the normalizer; lanes compile only after it loaded.
    local debuffTypeBorderMode = helpful ~= true
        and A3.NormalizeClassicDebuffTypeBorderMode(placed.debuffTypeBorderMode, false, false) or "OFF"
    local cfg = {
        kind = kind,
        rootKey = rootKey,
        sourceIndex = index,
        unit = unit,
        enabled = maxCount > 0,
        renderEnabled = maxCount > 0,
        harmful = helpful ~= true,
        max = maxCount,
        size = size,
        buttonWidth = buttonWidth,
        buttonHeight = buttonHeight,
        spacing = spacing,
        step = size + spacing,
        stepX = buttonWidth + spacing,
        stepY = buttonHeight + spacing,
        perRow = perRow,
        cols = cols,
        rows = rows,
        padding = lanePadding,
        width = math_max(1, cols * buttonWidth + math_max(cols - 1, 0) * spacing + 2 * lanePadding),
        height = math_max(1, rows * buttonHeight + math_max(rows - 1, 0) * spacing + 2 * lanePadding),
        x = Round(Number(placed.x, 0, -4096, 4096)),
        y = Round(Number(placed.y, 0, -4096, 4096)),
        anchor = Anchor(placed.anchor, "TOPRIGHT"),
        layer = Round(Number(entry.layer, 9, 0, 30)),
        alpha = Number(placed.alpha, 1, 0, 1),
        xSign = xSign,
        ySign = ySign,
        verticalGrowth = vertical,
        initialAnchor = ButtonAnchor(xSign, ySign),
        visibleOnlyScan = false,
        cappedFilterScan = false,
        showTooltip = placed.showTooltip ~= false,
        showCooldownSwipe = placed.showCooldownSwipe ~= false,
        showCooldownText = placed.showCooldown ~= false,
        -- The Cooldown frame carries both: text off keeps a requested swipe.
        showCooldown = placed.showCooldown ~= false or placed.showCooldownSwipe ~= false,
        cooldownSwipeDarken = false,
        cooldownDecimalSeconds = Number(placed.cooldownDecimalSeconds, 3, 0, 30),
        showStacks = placed.showStacks ~= false,
        showDispelTypeBorder = debuffTypeBorderMode ~= "OFF",
        showDispelTypeSymbol = debuffTypeBorderMode == "SYMBOL",
        cooldownSize = Number(placed.cooldownSize, 14, 6, 40),
        cooldownAnchor = Anchor(placed.cooldownAnchor, "CENTER"),
        cooldownX = Number(placed.cooldownX, 0, -2000, 2000),
        cooldownY = Number(placed.cooldownY, 0, -2000, 2000),
        stackAnchor = Anchor(placed.stackAnchor, "BOTTOMRIGHT"),
        stackSize = Number(placed.stackSize, 14, 6, 40),
        stackX = Number(placed.stackX, 0, -2000, 2000),
        stackY = Number(placed.stackY, 0, -2000, 2000),
        includeSpellIDs = spellIDs,
        includeSpellNames = NameHash(spellIDs),
        filterPlan = filterPlan,
        filterRequirements = filterPlan.requirements,
        nativePlayerFilter = filterPlan.nativePlayerFilter == true,
        hasFilterWork = true,
        classicFeatureMatch = true,
        hidePermanent = filters.hidePermanent == true,
        -- Read whether or not the token filters are on, as the menu keeps the
        -- slider active and Retail compiles it (CustomConfig): 0 is off.
        maxDuration = Round(Number(filters.maxDuration, 0, 0, 180)),
        onlyMine = onlyMine,
        hasInclusive = hasInclusive,
        needsPlayerFlag = filterPlan.needsPlayerFlag == true
            or Compile.SORT_READS_OWNERSHIP[sortOrder] == true,
        needsCombatRefresh = filterPlan.needsCombatRefresh == true,
        -- Classic has no Pandemic state, so onlyInPandemicWindow is deliberately
        -- never read: a true saved by Retail (the menu hides that switch here)
        -- must not suppress the effect. The key stays in the profile for Retail.
        frameEffect = type(entry.frame) == "table" and entry.frame or nil,
        visual = tostring(placed.type or "icon"):lower(),
        iconEffect = tostring(placed.iconEffect or "none"):lower(),
        color = type(entry.color) == "table" and entry.color or { 0.69, 0.50, 0.88, 1 },
        display = entry.name or ("Custom " .. tostring(index)),
        icon = entry.icon,
    }
    -- The shared lane schema (MSUF_Auras3_Compile.lua): filter tokens, sort
    -- flags and the global countdown and stack colours, as every lane has them.
    local Schema = A3._ClassicCompile.LaneSchema
    Schema.FilterTokens(cfg, filter, filterPlan.nativePlayerFilter == true, "HARMFUL|BOSS")
    Schema.Ordering(cfg, sortOrder, placed.sortReverse == true)
    if sortOrder == Compile.SORT_MODE.CUSTOM_PRIORITY then
        cfg.priorityComparator = PriorityComparator(entry.prioritySpellIDs, spellIDs or {})
        cfg.sortComparator = cfg.priorityComparator
    end
    Schema.GlobalTextColors(cfg)
    return cfg
end

local function PortraitLane(lane, frameSpec, entry, kind, rootKey)
    local portrait = frameSpec and frameSpec.portrait
    local holderEnabled = portrait and (portrait.enabled == true or entry.portraitPositionWhenDisabled == true)
    if not holderEnabled then return nil end
    local width = Number(portrait.width or portrait.size, lane.size, 1, 512)
    local height = Number(portrait.height or portrait.size, lane.size, 1, 512)
    local maxCount = Round(Number(entry.portraitMaxIcons, 1, 1, 8))
    local out = {}
    for key, value in pairs(lane) do out[key] = value end
    out.kind = kind
    out.rootKey = rootKey
    out.anchorTarget = "portrait"
    out.portraitOverlay = true
    out.portraitPositionWhenDisabled = entry.portraitPositionWhenDisabled == true
    out.max = maxCount
    out.size = math_min(width, height)
    out.buttonWidth = width
    out.buttonHeight = height
    out.step = out.size + out.spacing
    out.stepX = width + out.spacing
    out.stepY = height + out.spacing
    -- Icon 1 covers the portrait; further icons grow outward in the lane's
    -- own Growth direction (xSign, ySign and verticalGrowth stay the lane's).
    out.perRow = maxCount
    out.padding = 0
    if out.verticalGrowth == true then
        out.cols, out.rows = 1, maxCount
        out.width = width
        out.height = maxCount * height + math_max(maxCount - 1, 0) * out.spacing
    else
        out.cols, out.rows = maxCount, 1
        out.width = maxCount * width + math_max(maxCount - 1, 0) * out.spacing
        out.height = height
    end
    out.anchor = "CENTER"
    out.initialAnchor = "CENTER"
    out.x, out.y = 0, 0
    out.showCooldownText = lane.showCooldownText == true and entry.portraitCooldownText ~= false
    return out
end

local function EffectiveContainers(auras, unit)
    local root = type(auras) == "table" and auras.customContainers or nil
    -- The menu keeps one Arena record for every arena slot (Menu_Common
    -- NormalizeUnit), as Mainline's UnitCustomContainerScope reads it.
    local scope = type(unit) == "string" and unit:match("^arena%d+$") and "arena" or Scope(unit)
    local record = type(root) == "table" and type(root.perUnit) == "table" and root.perUnit[scope] or nil
    return type(record) == "table" and type(record.items) == "table" and record.items or nil
end

local function EffectiveDisplays(auras, unit)
    local root = type(auras) == "table" and auras.customDisplays or nil
    local record = type(root) == "table" and type(root.perUnit) == "table" and root.perUnit[Scope(unit)] or nil
    if type(record) == "table" and record.override == true and type(record.items) == "table" then
        return record.items
    end
    return nil
end

-- Above the preset portrait lane (layers 0..30) including its countdown.
local controlEntry = {
    filters = { crowdControl = true },
    placed = { max = 1, showStacks = false, showTooltip = false },
}
function Features.CompileCrowdControlPortrait(unit, frameSpec)
    local portrait = frameSpec and frameSpec.portrait
    if not (portrait and portrait.crowdControl and portrait.enabled) then return end
    local lane = BaseLane(unit, "crowdControlPortrait", controlEntry, nil, nil, false, "CrowdControlPortrait")
    lane = PortraitLane(lane, frameSpec, controlEntry, lane.kind, lane.rootKey)
    lane.layer = 31 + (MSUF.UF.Layers.AURA_TEXT_LEVEL_OFFSET or 8)
    Visuals.EnrichCustomLane(lane, controlEntry, frameSpec)
    return lane
end

function Features.CompilePetHoTs(unit, entry, frameSpec)
    local lane = BaseLane(unit, "petHoTs", entry, nil, entry.spellIDs, true, "PetHoTs")
    lane.appearanceKind = "buff"
    Visuals.EnrichCustomLane(lane, entry, frameSpec)
    return lane
end

function Features.CompileUnitLanes(auras, unit, frameSpec)
    local source = EffectiveContainers(auras, unit)
    local lanes, order = {}, {}
    if type(source) == "table" then
        for index = 1, A3.CUSTOM_CONTAINER_COUNT do
            local entry = source[index]
            if type(entry) == "table" and entry.enabled == true then
                local preset = index == A3.PRESET_CUSTOM_CONTAINER_INDEX
                local playerDefensive = unit == "player" and (preset or entry.playerDefensives == true)
                local targetDot = not playerDefensive and preset and unit ~= "player"
                local spellIDs = playerDefensive and PlayerDefensiveHash(entry)
                    or (targetDot and TargetDotHash(entry) or SpellIDHash(entry.spellIDs or entry.includeSpellIDs))
                if spellIDs then
                    local helpful = playerDefensive or tostring(entry.auraType or "BUFF"):upper() ~= "DEBUFF"
                    local kind = "custom" .. tostring(index)
                    local lane = BaseLane(unit, kind, entry, index, spellIDs, helpful,
                        "CustomAuras" .. tostring(index), targetDot)
                    lane.appearanceKind = playerDefensive and "playerDefensives"
                        or targetDot and "targetDots" or (helpful and "buff" or "debuff")
                    if entry.portraitIcon == true and playerDefensive then
                        lane = PortraitLane(lane, frameSpec, entry, "defensivePortrait", "DefensivePortrait") or lane
                    elseif entry.portraitIcon == true and targetDot then
                        lane = PortraitLane(lane, frameSpec, entry, "targetDotPortrait", "TargetDotPortrait") or lane
                    end
                    Visuals.EnrichCustomLane(lane, entry, frameSpec)
                    lanes[lane.kind] = lane
                    order[#order + 1] = lane.kind
                end
            end
        end
        return lanes, order, source
    end

    local legacy = EffectiveDisplays(auras, unit)
    for index = 1, type(legacy) == "table" and #legacy or 0 do
        local entry = legacy[index]
        if type(entry) == "table" and entry.enabled ~= false then
            local spellIDs = SpellIDHash(entry.spellIDs or entry.includeSpellIDs)
            if spellIDs then
                local kind = "customDisplay" .. tostring(index)
                local lane = BaseLane(unit, kind, entry, index, spellIDs,
                    tostring(entry.auraType or "BUFF"):upper() ~= "DEBUFF", "CustomDisplay" .. tostring(index))
                lane.appearanceKind = lane.harmful == true and "debuff" or "buff"
                lane.max = 1
                Visuals.EnrichCustomLane(lane, entry, frameSpec)
                lanes[kind] = lane
                order[#order + 1] = kind
            end
        end
    end
    return next(lanes) and lanes or nil, order, nil
end

--- Group > Spell Icons > Spell Icon Style: one look for every spell icon of a
--- group scope, with the menu's defaults, as Retail compiles it
--- (Runtime_GroupConfig CompileGroupSpellIndicatorStyle, SpellIndicators_Config
--- CompileSlot). Text, swipe and the duration bar belong to icons; a stack
--- count to icons and numbers. Shape, border and shadow are the Buff appearance.
local function ApplySpellIconStyle(lane, style, iconZoom)
    local icon = lane.visual == "icon"
    lane.alpha = Number(style.alpha, 1, 0, 1)
    lane.showTooltip = lane.visual ~= "none" and style.showTooltip ~= false
    lane.showCooldownText = icon and style.showCooldownText ~= false
    lane.showCooldownSwipe = icon and style.showCooldownSwipe ~= false
    lane.showCooldown = lane.showCooldownText or lane.showCooldownSwipe
    lane.cooldownSwipeReverse = style.cooldownSwipeReverse == true
    lane.cooldownSize = Number(style.cooldownSize, 8, 6, 40)
    lane.cooldownAnchor = Anchor(style.cooldownAnchor, "CENTER")
    lane.cooldownX = Number(style.cooldownX, 0, -2000, 2000)
    lane.cooldownY = Number(style.cooldownY, 0, -2000, 2000)
    lane.cooldownDecimalSeconds = Number(style.cooldownDecimalSeconds, 3, 0, 30)
    lane.showStacks = lane.visual == "number" or (icon and style.showStacks ~= false)
    lane.stackSize = Number(style.stackSize, 10, 6, 40)
    lane.stackAnchor = Anchor(style.stackAnchor, "BOTTOMRIGHT")
    lane.stackX = Number(style.stackX, 0, -2000, 2000)
    lane.stackY = Number(style.stackY, 0, -2000, 2000)
    if lane.visual == "number" then
        -- The count is the whole indicator: its own Size and colour draw it, not the style's text on an icon.
        lane.stackAnchor, lane.stackX, lane.stackY = "CENTER", 0, 0
        lane.stackSize = math_max(6, lane.size * 0.72)
        lane.stackR, lane.stackG, lane.stackB = lane.color[1], lane.color[2], lane.color[3]
    end
    lane.showDurationBar = icon and style.showDurationBar == true
    lane.durationBarHeight = Number(style.durationBarHeight, 2, 1, 16)
    lane.durationBarDisplay = tostring(style.durationBarDisplay or ""):upper() == "OVERLAY" and "OVERLAY" or "BAR_ONLY"
    lane.durationBarPosition = tostring(style.durationBarPosition or ""):upper() == "TOP" and "TOP" or "BOTTOM"
    lane.durationBarDirection = tostring(style.durationBarDirection or ""):upper() == "ELAPSED" and "ELAPSED" or "REMAINING"
    lane.iconZoom = Number(iconZoom, 100, 100, 200)
end

--- A placed Bar is the aura duration itself, not a static colour block
--- (Retail SpellIndicators_Config CompileSlot): it fills the indicator in the
--- spell colour from its Growth side and runs in the style's Direction;
--- Smooth fill eases it and Show Timer Text puts the countdown on it.
local function ApplySpellIndicatorBar(lane, placed)
    local showTimer = placed.barShowTimer == true
    lane.spellIndicatorBar = true
    lane.showDurationBar = true
    lane.durationBarSmooth = placed.barSmoothFill == true
    lane.durationBarReverseFill = tostring(placed.growth or ""):upper():sub(1, 4) == "LEFT"
    lane.showCooldownText = showTimer
    lane.showCooldownSwipe = false
    lane.showCooldown = showTimer
    if showTimer then
        lane.cooldownAnchor = Anchor(placed.barTimerAnchor, "CENTER")
        lane.cooldownX = Number(placed.barTimerX, 0, -2000, 2000)
        lane.cooldownY = Number(placed.barTimerY, 0, -2000, 2000)
    end
end

local function AddIndicatorLane(lanes, order, unit, item, index, prefix, style, iconZoom)
    if type(item) ~= "table" or item.enabled == false then return end
    local spellIDs = item.includeSpellIDs or SpellIDHash(item.spellIDs)
    if not spellIDs then return end
    -- A corner Custom Spell slot carries its Filter dropdown as customFilter
    -- (HELPFUL|PLAYER, HELPFUL, HARMFUL|PLAYER or HARMFUL), which Retail
    -- scans with as given (SpellIndicators_Config CompileSlot).
    local customFilter = type(item.customFilter) == "string" and item.customFilter or nil
    local helpful = not (customFilter and customFilter:find("HARMFUL", 1, true))
    local onlyOwn = item.onlyOwn == true
    if customFilter then onlyOwn = customFilter:find("PLAYER", 1, true) ~= nil end
    local entry = {
        name = item.display or item.auraName,
        auraType = helpful and "BUFF" or "DEBUFF",
        onlyOwn = onlyOwn,
        placed = item.placed,
        frame = item.frame,
        layer = item.layer,
        color = item.color,
        icon = item.icon,
        filters = { onlyMine = onlyOwn },
    }
    local kind = prefix .. tostring(index)
    local lane = BaseLane(unit, kind, entry, index, spellIDs, helpful, "ClassicIndicator" .. tostring(prefix) .. tostring(index))
    lane.max = 1
    lane.cols, lane.rows = 1, 1
    lane.width, lane.height = lane.buttonWidth, lane.buttonHeight
    -- A corner slot's When (GF.CI_CUSTOM_MODES, compiled as item.mode). Show
    -- when missing lights the slot while no aura passes this lane's filters
    -- and darkens it while one does (Lanes.RenderLane). A corner slot has no
    -- Sort By, so it sorts Player first and never renders inline from a scan.
    lane.showWhenMissing = item.mode == "missing"
    Visuals.EnrichCustomLane(lane, entry, nil)
    if style and not item.placed and lane.frameEffect then
        lane.visual, lane.iconStyle = "none", nil
    end
    if style then ApplySpellIconStyle(lane, style, iconZoom) end
    if style and lane.visual == "bar" then ApplySpellIndicatorBar(lane, item.placed) end
    lanes[kind] = lane
    order[#order + 1] = kind
end

function Features.CompileGroupIndicatorLanes(frame, unit)
    local spec = frame and frame.MSUFSpec
    local lanes, order = {}, {}
    local spellRoot = spec and spec.spellIndicators
    local items = spellRoot and spellRoot.enabled == true and spellRoot.items
    -- Corner slots keep their own no-text look; only Spell Icons take the style.
    local style = type(items) == "table" and (type(spellRoot.style) == "table" and spellRoot.style or {}) or nil
    for i = 1, type(items) == "table" and #items or 0 do
        AddIndicatorLane(lanes, order, unit, items[i], i, "spellIndicator", style, spellRoot.iconZoom)
    end
    local corners = spec and spec.cornerIndicators
    local customSlots = corners and corners.enabled == true and corners.customSlots
    for i = 1, type(customSlots) == "table" and #customSlots or 0 do
        AddIndicatorLane(lanes, order, unit, customSlots[i], i, "cornerIndicator")
    end
    return next(lanes) and lanes or nil, order
end

local function PublicNumber(value)
    if IsSecret(value) then return nil end
    if value == nil then return nil end
    return tonumber(value)
end

--- matchFilter and timedAura are the backend's own predicates (ShouldShowAura in
--- MSUF_Auras3_Filters.lua), so a custom container decides filter-token
--- membership and Hide permanent exactly like a Buff/Debuff lane does.
function Features.MatchAura(cfg, unit, data, matchFilter, timedAura, mine)
    if not (cfg and type(data) == "table") then return false end
    if mine == nil then mine = data.isPlayerAura == true end
    local spellID = PublicNumber(data.spellId)
    local name = not IsSecret(data.name) and data.name or nil
    if cfg.includeSpellIDs then
        if not ((spellID and cfg.includeSpellIDs[spellID] == true)
            or (type(name) == "string" and cfg.includeSpellNames and cfg.includeSpellNames[name] == true)) then
            return false
        end
    end
    if cfg.hidePermanent == true and timedAura(unit, data) == false then return false end
    if cfg.maxDuration and cfg.maxDuration > 0 then
        local duration = PublicNumber(data.duration) or 0
        if duration > cfg.maxDuration then return false end
        -- As Blizzard's AuraContainerUtil candidate filter: a maximum duration
        -- also filters out permanent auras.
        if timedAura(unit, data) == false then return false end
    end
    -- Every filter switch of a container (Only mine included) compiles into
    -- these requirements (CompileContainerFilter); a lane has inclusive filter
    -- work exactly when it has requirements.
    if cfg.filterRequirements then
        return Features.MatchFilterRequirements(cfg.filterPlan or cfg.filterRequirements, unit, data, matchFilter, mine)
    end
    return true
end

function Features.ApplyAutoExclusions(buff, debuff, customLanes, source, unit)
    if type(customLanes) ~= "table" then return end
    for _, lane in pairs(customLanes) do
        local entry
        if type(source) == "table" then
            -- Portrait lane kinds carry no trailing index; sourceIndex is the
            -- authoritative link back to the container entry.
            local index = tonumber(lane.sourceIndex)
                or tonumber(tostring(lane.kind):match("(%d+)$"))
            entry = index and source[index] or nil
        end
        local target = lane.harmful == true and debuff or buff
        -- entry is nil for legacy customDisplay lanes (no source table) and
        -- for portrait lane kinds without a trailing index. Exclusion is the
        -- opt-out default, so a missing entry must still deduplicate -- those
        -- lanes previously rendered their auras a second time in the base
        -- buff/debuff lane.
        local allow
        if entry then
            allow = (unit == "player" and entry.autoBlacklistPlayerBuffs ~= false)
                or (unit ~= "player" and entry.autoBlacklistDebuffs ~= false)
        else
            allow = true
        end
        -- A lane that shows nothing (Max 0) leaves its auras in the base lane.
        if allow and target and lane.enabled == true then
            local exclusions = target.classicExcludeLanes or {}
            target.classicExcludeLanes = exclusions
            exclusions[#exclusions + 1] = lane
            target.needsPlayerFlag = target.needsPlayerFlag or lane.needsPlayerFlag
            target.needsCombatRefresh = target.needsCombatRefresh or lane.needsCombatRefresh
            target.hasFilterWork = true
            -- An exclusion is decided per aura, like the blacklist, so a lane
            -- without an inclusive filter keeps its capped visible-only scan.
            if target.hasInclusive ~= true then target.cappedFilterScan = true end
        end
    end
end

function Features.IsAutoExcluded(cfg, data, unit, matchFilter, timedAura, mine)
    local exclusions = cfg and cfg.classicExcludeLanes
    if not (exclusions and data) then return false end
    for i = 1, #exclusions do
        if Features.MatchAura(exclusions[i], unit, data, matchFilter, timedAura, mine) then return true end
    end
    return false
end

Features.SpellIDHash = SpellIDHash
Features.NameHash = NameHash
Features.Scope = Scope
