-- Run the saved Group Buff filter through the shipped group and aura compilers.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/client_world.lua")
local TOKEN = "MSUF_GROUP_HIGHLIGHTS_V1"

-- Samples cover learned cooldowns, triggered auras, other casters, and ranks.
local FOREVER_HIGHLIGHTS = {
    [12328] = "Death Wish", [12976] = "Last Stand aura", [3045] = "Rapid Fire", [19263] = "Deterrence",
    [19574] = "Bestial Wrath", [12292] = "Sweeping Strikes",
    [1311015] = "Templar's Bulwark", [10278] = "Blessing of Protection rank 3", [20729] = "Blessing of Sacrifice rank 2",
    [28682] = "Combustion aura", [13033] = "Ice Barrier rank 4", [12042] = "Arcane Power", [13877] = "Blade Flurry",
    [1277640] = "Contingency Plan rank 5", [1277466] = "Contingency Plan shield rank 5", [2651] = "Elune's Grace",
    [16166] = "Lightning Mastery", [425336] = "Rage of the Farseer", [1325257] = "Mana Tide rank 4",
    [19443] = "Voidwalker Sacrifice rank 6",
    [22842] = "Frenzied Regeneration", [9863] = "Tranquility rank 4",
}
local FOREVER_EXCLUSIONS = {
    [17] = "Power Word: Shield", [1459] = "Arcane Intellect", [1784] = "ordinary Stealth",
    [1966] = "Feint (threat reduction)", [19236] = "Desperate Prayer (instant heal)",
    [11129] = "hidden Combustion controller", [12975] = "Last Stand cast", [19752] = "Divine Intervention cast",
    [1857] = "Vanish cast", [1277460] = "separate Contingency Plan heal",
    [27619] = "non-player Ice Block", [13847] = "non-player Recklessness",
    [417141] = "removed Druid Berserk", [1310897] = "removed Voice of Truth",
    [33206] = "Retail Pain Suppression", [190319] = "Retail Combustion",
}

local function CheckMembership(flavor, hash)
    if flavor == "Forever" then
        for id, name in pairs(FOREVER_HIGHLIGHTS) do
            assert(hash[id] == true, "Forever lost " .. name .. " (" .. id .. ")")
        end
        for id, name in pairs(FOREVER_EXCLUSIONS) do
            assert(hash[id] == nil, "Forever admitted " .. name .. " (" .. id .. ")")
        end
    else
        assert(hash[33206] and hash[190319] and hash[114018] and hash[115834], "Retail lost its Highlights catalog")
        assert(not hash[1311015] and not hash[425336] and not hash[1277640], "Forever IDs leaked into Retail")
    end
end

local function ResolveLane(core, scope, unit)
    local gf = core.GF
    gf.InvalidateCompiledSpecs(scope)
    local frame = { _msufGFKind = scope, MSUFUnitKey = unit }
    frame.MSUFSpec = gf.GetCompiledSpec(scope, frame, unit)
    local config = assert(core.MSUF_Auras3.ResolveAuraPreviewConfig(frame, unit), "missing group aura config")
    return assert(config.lanes.buff, "missing group Buff lane")
end

local function CheckLane(core, scope, unit, hash)
    local conf = core.GF.GetConf(scope)
    conf.auras = {
        enabled = true,
        buff = { enabled = true, filterToken = TOKEN, hidePermanent = true, blacklist = { spells = { ["10060"] = true } } },
        externals = { enabled = false },
    }
    local lane = ResolveLane(core, scope, unit)
    local filters = assert(lane.candidateFilters, scope .. ": no native Highlights candidate filters")
    assert(lane.enabled and lane.nativeFilter == "HELPFUL", scope .. ": Highlights restricted the buff caster")
    assert(filters.includeSpellIDs == hash, scope .. ": did not send the shared Highlights list to the native lane")
    assert(filters.excludeSpellIDs and filters.excludeSpellIDs[10060] == true,
        scope .. ": the user's blacklist cannot hide Power Infusion")
    assert(not filters.hidePermanent and filters.maxDuration == nil, scope .. ": Highlights inherited duration filters")

    conf.auras.externals = { enabled = true, autoBlacklistBuffs = true, max = 2 }
    for _, token in ipairs({ "ExternalDefensive", "ExternalDefensivePlayer" }) do
        conf.auras.buff.filterToken = token
        lane = ResolveLane(core, scope, unit)
        assert(lane.nativeFilter == "HELPFUL|EXTERNAL_DEFENSIVE" .. (token == "ExternalDefensivePlayer" and "|PLAYER" or ""),
            scope .. ": separate Externals contradicted the selected filter " .. lane.nativeFilter)
    end
    conf.auras.externals.enabled = false
    conf.auras.buff.filterToken = "ALL"
    lane = ResolveLane(core, scope, unit)
    filters = lane.candidateFilters or {}
    assert(filters.includeSpellIDs == nil, scope .. ": disabling Highlights left its include list active")
    assert(type(filters.maxDuration) == "number" and filters.maxDuration > 0,
        scope .. ": ordinary Buff filter lost its hide-permanent setting")
end

local function CheckUnits(core, db, hash)
    local A3, config = core.MSUF_Auras3, assert(db.auras3)
    config.enabled = true
    local function Resolve(unit)
        A3.InvalidateUnitRuntimeConfig(unit)
        return assert(A3.ResolveUnitFrameConfig(unit)).lanes
    end
    for _, unit in ipairs(A3.LaneKeySchema.RUNTIME_UNITS) do
        config[A3.LaneKeySchema.UNIT_FLAG[unit]] = true
        local owner = unit:gsub("^boss%d+$", "boss1"):gsub("^arena%d+$", "arena1")
        local per = config.perUnit[owner] or {}
        config.perUnit[owner] = per
        per.filters = { buffs = { highlights = true, onlyMine = true, bigDefensive = true }, debuffs = { onlyImportant = true } }
        per.blacklist = { buffs = { hidePermanent = true, maxDuration = 30, spells = { [10060] = true } } }
        local lanes = Resolve(unit)
        local buff, debuff = lanes.buff, lanes.debuff
        local candidates = buff.candidateFilters or {}
        assert(candidates.includeSpellIDs == hash, unit .. ": missing exact Highlights list")
        assert(buff.nativeFilter == "HELPFUL" and candidates.maxDuration == nil and candidates.excludeSpellIDs[10060],
            unit .. ": Highlights must ignore ownership and duration, keeping exclusions")
        assert(debuff.nativeFilter == "HARMFUL|IMPORTANT", unit .. ": Highlights leaked into debuffs")
        per.filters.buffs.enabled = false
        buff = Resolve(unit).buff
        assert(buff.nativeFilter == "HELPFUL" and not buff.candidateFilters.includeSpellIDs and buff.candidateFilters.maxDuration == 30,
            unit .. ": disabled filters must keep duration and blacklist")
        per.filters.buffs = { onlyMine = true }
        assert(Resolve(unit).buff.nativeFilter == "HELPFUL|PLAYER", unit .. ": stale Highlights")
    end
    local per = config.perUnit.player
    per.blacklist = { debuffs = { hidePermanent = true } }
    for kind, choices in pairs({
        buff = { bigDefensive = "BIG_DEFENSIVE", externalDefensive = "EXTERNAL_DEFENSIVE",
            cancelable = "CANCELABLE", notCancelable = "!CANCELABLE" },
        debuff = { crowdControl = "CROWD_CONTROL" },
    }) do
        local base = kind == "buff" and "HELPFUL" or "HARMFUL"
        choices.onlyImportant, choices.raid, choices.raidInCombat = "IMPORTANT", "RAID", "RAID_IN_COMBAT"
        choices.includeDispellable, choices.dispellableAny = "RAID_PLAYER_DISPELLABLE", "DISPELLABLE"
        for field, token in pairs(choices) do
            local filters = { [field] = true }
            per.filters[kind .. "s"] = filters
            assert(Resolve("player")[kind].nativeFilter == base .. "|" .. token, kind .. "." .. field)
            filters.onlyMine, filters.includeNameplateOnly = true, true
            local result = Resolve("player")[kind].nativeFilter
            for _, component in ipairs({ token, "PLAYER", "INCLUDE_NAME_PLATE_ONLY" }) do
                assert(("|" .. result .. "|"):find("|" .. component .. "|", 1, true), result .. " missing " .. component)
            end
        end
    end
    per.filters.debuffs = { nonPlayer = true }
    local candidates = Resolve("player").debuff.candidateFilters
    assert(candidates.isFromPlayerOrPlayerPet == false and candidates.maxDuration > 0)
end

for _, flavor in ipairs({ "Forever", "Mainline" }) do
    local world = World.New(root, flavor):Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and (failure.file .. ": " .. failure.message))
    local core = world.core
    world:LoadSavedVariables("MidnightSimpleUnitFrames")
    core.GF.EnsureDB()
    local hash, signature, count = core.MSUF_Auras3.GetGroupHighlightsSpellIDHash()
    CheckMembership(flavor, hash)
    local size = 0
    for _ in pairs(hash) do size = size + 1 end
    assert(size == count and count == core.MSUF_Auras3.GroupHighlightsDataCount, "catalog count includes duplicate IDs")
    local filter = core.PublicGlobals.MSUF_GF_AuraFilter
    local shared, sharedSignature, sharedCount = filter.ResolveBuffIncludeHash(TOKEN)
    assert(hash == shared and signature == sharedSignature and count == sharedCount, "the menu token lost its shared list")
    if flavor == "Mainline" then
        assert(count == 122 and signature == "groupHighlights:12.1.0.69497-v1:122", "Retail catalog identity changed")
    end
    for _, kind in ipairs({ "buff", "debuff" }) do
        local resolve = kind == "buff" and filter.ResolveBuffFilter or filter.ResolveDebuffFilter
        local base = kind == "buff" and "HELPFUL" or "HARMFUL"
        assert(resolve("IMPORTANT") == base .. "|IMPORTANT")
        assert(resolve("ImportantPlayer") == base .. "|IMPORTANT|PLAYER")
        assert(resolve("RaidInCombatPlayer") == base .. "|RAID_IN_COMBAT|PLAYER")
    end
    assert(filter.ResolveDebuffFilter("CrowdControlPlayer") == "HARMFUL|CROWD_CONTROL|PLAYER")
    CheckUnits(core, world.env.MSUF_DB, hash)
    CheckLane(core, "party", "party1", hash)
    CheckLane(core, "raid", "raid1", hash)
    print(flavor .. " MSUF Highlights: " .. count .. " exact IDs; unit, party and raid filters passed")
end
