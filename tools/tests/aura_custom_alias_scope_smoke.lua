-- A custom aura list finds the auras that share a chosen spell's name. That stays with the list: blacklists and the
-- Defensive Buffs of other frames keep the IDs the player gave them, before and after a reload.
--   lua5.1 tools/tests/aura_custom_alias_scope_smoke.lua <repoRoot> <Mainline|Forever>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local retail = flavor == "Mainline"
-- Earth Shield and Power Word: Shield: one ID for the lists, one that only shares its name.
local CHOSEN, SAME_NAME = retail and 383648 or 17, retail and 974 or 592
local function Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = Copy(v) end
    return out
end
local function Boot(saved)
    return Harness.New(root, flavor, { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        MenuWorld.InstallEmptyAuraContainer(h.world)
        local env = h.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitClass = function() if retail then return "Shaman", "SHAMAN", 7 end return "Priest", "PRIEST", 5 end
        env.UnitExists = function(unit) return unit == "player" end
        for key, value in pairs(saved or {}) do rawset(env, key, Copy(value)) end
    end })
end
local function Settle(w)
    for _ = 1, 4 do
        w:RunTimers()
        local frame = w.core.Scheduler and w.core.Scheduler.frame
        local update = frame and frame:GetScript("OnUpdate")
        if update then update(frame, 1 / 60) end
    end
end
local function Lanes(w, unit)
    local frame = assert(w.UF.frames[unit], unit)
    return assert(frame.Auras and frame.Auras._msufA3Config, unit .. " has no applied aura config").lanes
end
local function Count(t) local n = 0 for _ in pairs(t or {}) do n = n + 1 end return n end
local function State(w)
    local lanes = Lanes(w, "player")
    local defensive = assert(lanes.custom4 or lanes.defensivePortrait, "no Defensive Buffs row")
    return ("blacklist %s/%d, defensive %s/%d"):format(
        tostring(lanes.buff.candidateFilters.excludeSpellIDs[SAME_NAME] == true), Count(lanes.buff.candidateFilters.excludeSpellIDs),
        tostring(defensive.candidateFilters.includeSpellIDs[SAME_NAME] == true), Count(defensive.candidateFilters.includeSpellIDs))
end
local w = Boot()
Settle(w)
local M = w.core.MSUF_Auras3.MenuModel
if flavor == "Forever" then
    -- The shipped Suite reads the host's read-only rank list through this interface.
    local auras = w.core.MSUF_Auras3
    local function Ranks(id)
        auras.CompileCustomAuraAliases({ [id] = true })
        return auras.AuraSpellIDAliases[id]
    end
    local ranks = assert(Ranks(CHOSEN))
    local found = false
    for _, id in ipairs(ranks) do if id == SAME_NAME then found = true end end
    assert(found and Ranks(CHOSEN) == ranks, "Forever lost its shared spell ranks")
    local poisons = assert(Ranks(2818))
    found = false
    for _, id in ipairs(poisons) do if id == 25349 then found = true end end
    assert(found, "the catalog replaced the explicit poison ranks")
end
M.SetUnitEnabled("player", true)
M.SetGroupShown("player", "buff", true)
local own = M.CustomContainer("player", 4, true)
own.enabled, own.autoBlacklistPlayerBuffs = true, false
if retail then assert(M.SetPlayerDefensiveSpellEnabled("player", SAME_NAME, false)) end
assert(M.AddBlacklistSpell("player", tostring(CHOSEN), "buff"))
M.Apply("player", "test")
Settle(w)
local before = State(w)
if retail then assert(before:find("blacklist false/1, defensive false", 1, true), before) end
local list = M.CustomContainer("target", 1, true)
list.enabled = true
assert(M.AddCustomContainerSpell("target", 1, tostring(CHOSEN)))
M.Apply("target", "test")
M.WriteNumber("player", "buffGroupIconSize", 31, 1, 128)
M.Apply("player", "test")
Settle(w)
assert(State(w) == before, flavor .. ": a list on the target changed the player's: " .. before .. " -> " .. State(w))
local custom = Lanes(w, "target").custom1.candidateFilters.includeSpellIDs
assert(custom[CHOSEN] and custom[SAME_NAME], flavor .. ": the custom list lost the auras of the same name")
-- The list's Full-Frame Effect, its fixed reminder slots and its priority order watch the same auras as its icons.
local function SlotIDs(unit, what)
    local frame = assert(w.UF.frames[unit])
    local slots = assert(frame.Auras._msufA3Config.spellIndicators, flavor .. ": no slots for " .. what)
    for _, slot in ipairs(slots.slots or slots.items or slots) do
        local ids = slot.candidateFilters and slot.candidateFilters.includeSpellIDs
        if ids and ids[CHOSEN] then return ids end
    end
    error(flavor .. ": " .. what .. " does not watch the chosen spell")
end
list.frame = list.frame or {}
list.frame.type = "border"
M.Apply("target", "test")
Settle(w)
assert(SlotIDs("target", "the effect")[SAME_NAME], flavor .. ": the effect lost the auras of the same name")
list.frame.type = "none"
list.placed = list.placed or {}
list.placed.reminderEnabled = true
assert(M.AddCustomContainerSpell("target", 1, "1459"))
local customConfig, reminders = w.core.MSUF_Auras3.Runtime.CustomConfig, nil
local compileReminders = customConfig.CompileCustomReminderItems
customConfig.CompileCustomReminderItems = function(lane, ...)
    local items = compileReminders(lane, ...)
    if lane.unit == "target" and items then reminders = { items = items, source = lane.sourceSpellIDs } end
    return items
end
M.Apply("target", "test")
Settle(w)
customConfig.CompileCustomReminderItems = compileReminders
assert(SlotIDs("target", "the reminder")[SAME_NAME], flavor .. ": the reminder lost the auras of the same name")
-- A slot watches its own spell by ID and by name. That takes one set, and finds what two equal ones would.
assert(reminders and #reminders.items == 2, flavor .. ": the reminder has not one slot per spell")
local normalize, slotSpells = w.core.MSUF_Auras3.SpellIndicators.NormalizeCandidateSpellIDs, {}
for _, item in ipairs(reminders.items) do
    local id = next(item.includeSpellIDs)
    slotSpells[id] = true
    assert(Count(item.includeSpellIDs) == 1, flavor .. ": a reminder slot watches more than its own spell")
    local ids, signature = normalize(item.includeSpellIDs, "includeSpellIDs", item.byNameSpellIDs)
    local _, expected = normalize({ [id] = true }, "includeSpellIDs", { [id] = true })
    assert(signature == expected and ids[id], flavor .. ": reminder " .. id .. " watches other auras: " .. tostring(signature))
    local _, exact = normalize(item.includeSpellIDs, "includeSpellIDs")
    assert((signature ~= exact) == retail, flavor .. ": reminder " .. id .. " no longer differs from its exact ID")
    assert(item.byNameSpellIDs == item.includeSpellIDs or item.byNameSpellIDs == reminders.source,
        flavor .. ": reminder " .. id .. " built the same set twice")
end
assert(slotSpells[CHOSEN] and slotSpells[1459], flavor .. ": a reminder slot is missing")
list.placed.reminderEnabled = nil
M.Apply("target", "test")
Settle(w)
local reloaded = Boot({ MSUF_DB = w.env.MSUF_DB, MSUF_GlobalDB = w.env.MSUF_GlobalDB })
Settle(reloaded)
assert(State(reloaded) == before, flavor .. ": the reload changed the player's lists: " .. before .. " -> " .. State(reloaded))
M.ResetCustomContainer("target", 1)
M.Apply("target", "test")
M.Apply("player", "test")
Settle(w)
assert(State(w) == before, flavor .. ": the removed list still counts: " .. State(w))
-- The Defensive Buffs row's own extra ID adds its name there, and "Auto-blacklist" takes the same auras out of the buffs.
M.RemoveBlacklistSpell("player", CHOSEN, "buff")
local EXTRA, listed = 1459, Count((Lanes(w, "player").custom4 or Lanes(w, "player").defensivePortrait).candidateFilters.includeSpellIDs)
assert(M.AddCustomContainerSpell("player", 4, tostring(EXTRA)))
own.autoBlacklistPlayerBuffs = true
M.Apply("player", "test")
Settle(w)
local lanes = Lanes(w, "player")
local shown = (lanes.custom4 or lanes.defensivePortrait).candidateFilters.includeSpellIDs
local hidden = lanes.buff.candidateFilters.excludeSpellIDs
assert(shown[EXTRA] and Count(shown) > listed + 1, flavor .. ": the player's own defensive ID lost its name")
for id in pairs(shown) do assert(hidden[id], flavor .. ": " .. id .. " stands in both player rows") end
-- Use the final compiled set once. Expanding it again risks removing a spell the row never displays.
local auras = w.core.MSUF_Auras3
local expand, calls = auras.AddAuraSpellIDAndAliases, 0
auras.AddAuraSpellIDAndAliases = function(...)
    calls = calls + 1
    return expand(...)
end
local filters = auras.Runtime.CustomConfig.AddPlayerDefensiveAutoBlacklist(nil, nil, own, shown)
auras.AddAuraSpellIDAndAliases = expand
assert(calls == 0, flavor .. ": auto-blacklist expanded " .. calls .. " compiled IDs a second time")
assert(Count(filters.excludeSpellIDs) == Count(shown), flavor .. ": unexpected auto-blacklist IDs")
for id in pairs(shown) do assert(filters.excludeSpellIDs[id], flavor .. ": missing auto-blacklist ID " .. id) end
print("PASS " .. flavor .. ": aura names stay with the list that chose them")
