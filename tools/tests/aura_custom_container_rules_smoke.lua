-- A custom aura container shows only its own whitelist, and its fixed reminder slots follow its settings.
-- Usage: lua aura_custom_container_rules_smoke.lua <root> [flavor]
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local known = { [22812] = true }
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, flavor, { open = false, beforeCore = function(world)
    local env = world.env
    env.C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
    env.IsPlayerSpell = function() return false end
    env.C_Spell = {
        GetSpellInfo = function(id) return { name = "Spell" .. id, iconID = 100000 + id, spellID = id } end,
        GetSpellTexture = function(id) return 100000 + id end,
    }
end })
local A3 = w.core.MSUF_Auras3
local Model, Custom, Values = A3.MenuModel, A3.Runtime.CustomConfig, A3.Runtime.ConfigValues

local function Container(unit, spells, filters, placed)
    Model.ResetCustomContainer(unit, 1)
    local item = Model.CustomContainer(unit, 1, true)
    item.enabled, item.auraType = true, "BUFF"
    item.spellIDs, item.prioritySpellIDs = table.concat(spells, ", "), spells
    item.filters = filters or {}
    for key, value in pairs(placed or {}) do item.placed[key] = value end
    return item
end
local function Compile(unit) return Custom.CompileUnitCustomContainers(Model.EnsureDB(), unit or "player", {}) end
local function Equal(actual, expected, label)
    assert(actual == expected, ("%s: %s instead of %s"):format(label, tostring(actual), tostring(expected)))
end

-- Big defensive narrows the whitelist, it never replaces it.
local catalog = A3.GetBigDefensiveSpellIDHash()
assert(catalog[22812] and catalog[22842] and not catalog[1459], "big defensive catalog precondition")
local function Admitted(unit, spell)
    Container(unit, { spell }, { enabled = true, bigDefensive = true })
    local lane = Compile(unit).custom1
    local filter, candidates = Values.EffectiveLaneFilters(lane)
    local ids = candidates.includeSpellIDs
    for id in pairs(ids) do
        assert(lane.candidateFilters.includeSpellIDs[id], unit .. ": Big defensive admits " .. id .. ", which is not whitelisted")
    end
    return ids, filter:find("BIG_DEFENSIVE", 1, true) ~= nil
end
assert(Admitted("player", 22812)[22812], "Big defensive dropped a whitelisted defensive")
assert(not next((Admitted("player", 1459))), "Big defensive admits a whitelisted spell that is no defensive")
local bossIDs, bossToken = Admitted("boss1", 22812)
assert(bossIDs[22812] and bossToken, "a boss container lost its whitelist or its native Big defensive token")
local plain = Values.FinalizeLane({ kind = "buff", unit = "player", nativeFilter = "HELPFUL|BIG_DEFENSIVE" })
assert(select(2, Values.EffectiveLaneFilters(plain)).includeSpellIDs == catalog, "the plain Buff row lost the shared catalog")

print("aura_custom_container_rules_smoke " .. flavor .. ": passed")
