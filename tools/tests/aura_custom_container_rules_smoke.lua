-- A custom aura container shows only its own whitelist, and its fixed reminder slots follow its settings.
-- Usage: lua aura_custom_container_rules_smoke.lua <root> [flavor]
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local known = { [22812] = true }
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local w = World.Open(root, flavor, { open = false, beforeCore = function(world)
    local env = world.env
    local baseEnum = env.Enum
    env.Enum = setmetatable({ SecrecyLevel = { NeverSecret = 1, Secret = 2 } }, { __index = baseEnum })
    env.C_Secrets = { GetSpellAuraSecrecy = function(spellID) return spellID == 57723 and 1 or 2 end }
    env.C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
    env.IsPlayerSpell = function() return false end
    env.TotemFrame = false
    env.UnitPowerMax = function() return 0 end
    env.C_Spell = {
        GetSpellInfo = function(id) return { name = "Spell" .. id, iconID = 100000 + id, spellID = id } end,
        GetSpellTexture = function(id) return 100000 + id end,
    }
end })
local A3 = w.core.MSUF_Auras3
local Model, Custom, Values = A3.MenuModel, A3.Runtime.CustomConfig, A3.Runtime.ConfigValues

-- Use a separate alias cache so this fixture cannot affect later custom lanes.
-- The same-name groups come from the original Retail 12.1.0 SpellName export.
if flavor == "Mainline" then
    local catalog = assert(A3.AuraAliasCatalog)
    local bytes = #catalog.common + #catalog.commonIndex + #catalog.localized + #catalog.localizedIndex
    assert(bytes <= 710 * 1024, "Retail aura alias catalog grew beyond 710 KiB")
    local aliases = { [835] = { 1258605, 42 } }
    local isolated = { AuraAliasCatalog = catalog, AuraSpellIDAliases = aliases }
    assert(loadfile(root .. "/MidnightSimpleUnitFrames/Auras3/MSUF_Auras3_AuraAliases.lua"))("Core", { MSUF_Auras3 = isolated })
    isolated.CompileCustomAuraAliases({ [835] = true, [1258605] = true, [15698] = true, [25878] = true, [2000000] = true })
    assert(table.concat(aliases[835], ",") == "835,1258605,42", "explicit aliases must merge without duplicates")
    assert(table.concat(aliases[1258605], ",") == "835,1258605", "cross-region lookup mutated the shared group")
    assert(table.concat(aliases[15698], ",") == "15698,15699,15702", "first spell on an index page")
    local run = aliases[25878]
    assert(#run == 20 and not aliases[2000000], "consecutive aliases or missing region")
    for i = 1, #run do assert(run[i] == 25864 + i, "unordered or incomplete alias run") end
    isolated.CompileCustomAuraAliases({ [25865] = true, [25878] = true })
    assert(aliases[25865] == run and aliases[25878] == run, "repeated lookup must reuse a decoded group")
end


do
    local auras = Model.EnsureDB()
    local shared = auras.shared
    local pet = auras.perUnit.pet
    local oldMode, oldLegacy = shared.debuffTypeBorderMode, shared.useDebuffTypeBorders
    local petLayout = pet and pet.layoutShared and pet.layoutShared.debuff
    local oldPetMode, oldPetLegacy = petLayout and petLayout.debuffTypeBorderMode,
        petLayout and petLayout.useDebuffTypeBorders
    shared.debuffTypeBorderMode, shared.useDebuffTypeBorders = "BORDER", true
    if petLayout then petLayout.debuffTypeBorderMode, petLayout.useDebuffTypeBorders = nil, nil end
    A3.InvalidateUnitRuntimeConfig("pet")
    local live = assert(A3.ResolveUnitFrameConfig("pet").lanes.debuff)
    assert(Model.ReadDebuffTypeBorderMode("pet") == "BORDER" and live.showAuraBorder,
        "Pet Debuff Border read the shared 6.x value in the menu but not at runtime")
    shared.debuffTypeBorderMode, shared.useDebuffTypeBorders = oldMode, oldLegacy
    if petLayout then petLayout.debuffTypeBorderMode, petLayout.useDebuffTypeBorders = oldPetMode, oldPetLegacy end
    A3.InvalidateUnitRuntimeConfig("pet")
end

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

local defensive = Model.ResetCustomContainer("player", 4)
local factoryDefensive = assert(w.core.MSUF_CreateFactoryPlayerDefensiveAuraContainer())
assert(defensive.portraitIcon == factoryDefensive.portraitIcon
    and defensive.placed.x == factoryDefensive.placed.x and defensive.placed.y == factoryDefensive.placed.y
    and defensive.portraitIcon == true,
    "resetting Defensive Buffs did not restore its shipped portrait placement")

-- A never-secret helpful spell may appear on a hostile unit; ordinary helpful IDs stay assist-gated.
Container("target", { 57723 })
Equal(Compile("target").custom1.identityCandidateMode, "neutral", "never-secret buff on target")
Container("target", { 123456 })
local ordinary = Compile("target").custom1
Equal(ordinary.identityCandidateMode, "assist", "ordinary helpful spell on target")

-- The Deadly Poison preset covers every rank: Forever names each rank apart ("Deadly Poison II").
if flavor == "Forever" then
    local item = Model.CustomContainer("target", 4, true)
    item.enabled = true
    assert(Model.AddCustomContainerSpell("target", 4, "2818"))
    local included = Compile("target").custom4.candidateFilters.includeSpellIDs
    for _, id in ipairs({ 2818, 2819, 11353, 11354, 25349, 434312, 434313, 434314, 434315, 434316 }) do
        assert(included[id], "Dots on target misses the Deadly Poison rank " .. id)
    end
    Model.ResetCustomContainer("target", 4)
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

-- The icon cap counts the slots a character sees, and a reminder with nothing to show stays a reminder.
local function Slots(unit)
    local lanes, root = Compile(unit)
    local out, keys = {}, {}
    for i, slot in ipairs(root and root.slots or {}) do out[slot.itemKey], keys[i] = slot, slot.itemKey end
    return out, table.concat(keys, " "), lanes.custom1
end
local function Reminder(max, castable, filters)
    return Container("player", { 1459, 22812 }, filters,
        { max = max, reminderEnabled = true, reminderOnlyCastable = castable })
end
-- The Full-Frame effect of a container is gated like its icons, and like its slots in reminder mode.
for _, case in ipairs({ { 57723, false, "neutral" }, { 123456, false, "assist" }, { 57723, true, "assist" } }) do
    local spell, reminder, mode = case[1], case[2], case[3]
    Container("target", { spell }, nil, { reminderEnabled = reminder }).frame = { type = "border" }
    local slots, _, lane = Slots("target")
    Equal((lane or slots["reminder_1_" .. spell]).identityCandidateMode, mode, "icons of " .. spell)
    Equal(slots["ufcustom_effect:1"].identityCandidateMode, mode,
        "Full-Frame effect of " .. spell .. (reminder and " as a reminder" or ""))
end
Model.ResetCustomContainer("target", 1)
local item = Reminder(1, true)
local slots, keys, lane = Slots()
Equal(keys, "reminder_1_22812", "Max 1 with an unknown spell first")
assert(not lane and slots.reminder_1_22812.castSpellID == 22812, "the visible reminder does not own the container and its click")
item.reminderKeepSpells = { [1459] = true }
Equal(select(2, Slots()), "reminder_1_1459", "Max 1 with an Always show spell first")
item.reminderKeepSpells, known[22812] = nil, nil
slots, keys, lane = Slots()
assert(keys == "" and not lane, "a character without any of the spells gets the flowing container")
known[22812] = true
Reminder(1, false)
Equal(select(2, Slots()), "reminder_1_1459", "Max 1 without the self-cast switch")
item = Reminder(8, false)
item.placed.reminderEnabled = false
slots, keys, lane = Slots()
assert(keys == "" and lane, "Active auras mode lost its flowing container")

-- Tooltip and stack text of the container reach its fixed slots.
Reminder(8, false)
local slot = Slots().reminder_1_22812
assert(slot.showTooltip == true, "a reminder without a tooltip setting shows no tooltip")
Equal(slot.stackSize, Model.CustomContainer("player", 1, true).placed.stackSize or 14, "untouched stack text size")
item = Reminder(8, false)
item.placed.showTooltip, item.placed.stackSize, item.placed.stackAnchor = false, 24, "TOPLEFT"
item.placed.stackX, item.placed.stackY = 5, 6
slot = Slots().reminder_1_22812
assert(slot.showTooltip == false, "Tooltip off still shows a tooltip")
Equal(table.concat({ slot.stackSize, slot.stackAnchor, slot.stackX, slot.stackY }, " "), "24 TOPLEFT 5 6", "reminder stack text")
-- A display that is no reminder keeps its fixed look.
local display = A3.SpellIndicators.CompileSlots("player", { enabled = true, items = { { key = "plain", enabled = true,
    includeSpellIDs = { [22812] = true }, placed = { type = "icon", showTooltip = true, stackSize = 24, stackAnchor = "TOPLEFT" } } } }).slots[1]
assert(display.showTooltip == false and display.stackSize == 10 and display.stackAnchor == "BOTTOMRIGHT",
    "a plain custom display took over the reminder rule")

-- Every group display with a tooltip follows the tooltip setting, not only icons.
do
    local general = w.env.MSUF_DB.general
    for setting, anchor in pairs({ CURSOR = "ANCHOR_CURSOR", FRAME = "ANCHOR_BOTTOMRIGHT" }) do
        general.unitTooltipAnchor = setting
        for _, kind in ipairs({ "icon", "square", "bar", "number" }) do
            local shown = A3.SpellIndicators.CompileSlots("party1", { enabled = true, items = { { key = kind, enabled = true,
                includeSpellIDs = { [22812] = true }, placed = { type = kind } } } }, { showTooltip = true }).slots[1]
            Equal(shown.auraTooltipAnchor, anchor, "tooltip of a group " .. kind)
        end
    end
    general.unitTooltipAnchor = nil
end

-- Maximum duration and Hide permanent bound the reminder slot and the frame effect like the container itself.
local function Bounds(filters)
    Reminder(8, false, filters).frame = { type = "border" }
    local found = Slots()
    local slot, effect = found.reminder_1_22812, found["ufcustom_effect:1"]
    return slot.candidateFilters.maxDuration, effect.candidateFilters.maxDuration, slot.candidateFilterSignature
end
for _, seconds in ipairs({ 5, 10 }) do
    local reminder, effect, signature = Bounds({ enabled = true, maxDuration = seconds })
    Equal(reminder, seconds, "reminder slot duration")
    Equal(effect, seconds, "frame effect duration")
    assert(signature:find("maxDuration:" .. seconds .. "$"), "a new duration does not reach a running reminder slot")
end
local reminder, effect = Bounds({ enabled = true, hidePermanent = true })
assert(reminder == 2147483647 and effect == 2147483647, "Hide permanent no longer reaches the slots")
reminder, effect = Bounds({ enabled = true })
assert(reminder == nil and effect == nil, "slots without a duration filter are bounded")

-- The self-cast watch follows the reminders in use: a switched-off one costs no spellbook read and no rebuild.
local reads, bumps, refreshes = 0, 0, 0
w.env.C_SpellBook.IsSpellKnown = function(id) reads = reads + 1 return known[id] == true end
A3.BumpRuntimeConfig = function() bumps = bumps + 1 end
A3.RefreshAll = function() refreshes = refreshes + 1 end
local function SpellsChanged(times)
    reads, bumps, refreshes = 0, 0, 0
    local watch = A3._reminderSelfCastWatch
    for _ = 1, times or 1 do
        if watch:IsEventRegistered("SPELLS_CHANGED") then watch:GetScript("OnEvent")(watch, "SPELLS_CHANGED") end
    end
    return table.concat({ reads, bumps, refreshes }, " ")
end
item = Reminder(8, true)
Compile()
known[22812] = nil
Equal(SpellsChanged(), "2 1 1", "a watched spell that changes (reads, bumps, refreshes)")
Equal(SpellsChanged(), "2 0 0", "a watched spell that stays")
local watch = assert(A3._reminderSelfCastWatch)
local function CheckWatch(active, pending)
    assert(A3._reminderSelfCastWatch == watch, "the reminder watcher was replaced")
    for _, event in ipairs({ "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "PLAYER_TALENT_UPDATE" }) do
        Equal(watch:IsEventRegistered(event), active, event .. " subscription")
    end
    Equal(watch:IsEventRegistered("PLAYER_REGEN_ENABLED"), pending, "deferred self-cast check")
end
CheckWatch(true, false)
local liveSpells = A3._reminderSelfCastState.player
Model.editorReadProfile = {}
A3.UnitFrameAuraEnabled("player", {})
Model.editorReadProfile = nil
assert(A3._reminderSelfCastState.player == liveSpells, "preview detached the player's live watch")
w.world:EnterCombat()
Equal(SpellsChanged(2), "0 0 0", "a spellbook burst during combat")
CheckWatch(true, true)
item.enabled = false
Compile()
CheckWatch(false, false)
w.world:LeaveCombat()
assert(not next(watch.events), "last disabled reminder retained spellbook or deferred events")
Model.editorReadProfile = {}
Reminder(8, true)
A3.UnitFrameAuraEnabled("player", {})
Model.editorReadProfile = nil
assert(not next(watch.events) and not next(A3._reminderSelfCastState),
    "a draft reminder started a live spellbook watch")
Equal(SpellsChanged(100), "0 0 0", "100 spellbook events with the reminder off")
known[22812] = true
Equal(SpellsChanged(), "0 0 0", "a spell change with the reminder off")
local specUnit, registerUnit = nil, watch.RegisterUnitEvent
function watch:RegisterUnitEvent(event, unit, ...)
    if event == "PLAYER_SPECIALIZATION_CHANGED" then specUnit = unit end
    return registerUnit(self, event, unit, ...)
end
local targetReminder = Container("target", { 22812 }, nil, { reminderEnabled = true, reminderOnlyCastable = true })
Compile("target")
watch.RegisterUnitEvent = registerUnit
assert(watch == A3._reminderSelfCastWatch and specUnit == "player" and watch:IsEventRegistered("PLAYER_TALENT_UPDATE"),
    "reminder reactivation must reuse its frame and listen to the player's specialization")
Compile()
CheckWatch(true, false)
known[22812] = nil
Equal(SpellsChanged(), "1 1 1", "a spell change while another unit still uses it")
item.enabled, known[22812] = true, true
Compile()
known[1459] = true
Equal(SpellsChanged(), "3 1 1", "a reminder that is switched on again")

targetReminder.enabled = false
Compile("target")
w.world:EnterCombat()
known[1459] = nil
Equal(SpellsChanged(2), "0 0 0", "last remaining unit defers changes")
CheckWatch(true, true)
w.world:LeaveCombat()
CheckWatch(true, false)
assert(reads == 2 and bumps == 1 and refreshes == 1, "deferred recheck did not run exactly once")
targetReminder.enabled, known[1459] = true, true
Compile("target")
Compile()

-- Replacing one unit's set must not cancel another unit's deferred work.
w.world:EnterCombat()
w.world:FireEvent("SPELLS_CHANGED")
CheckWatch(true, true)
item.placed.reminderOnlyCastable = false
Compile()
CheckWatch(true, true)
Compile("target")
CheckWatch(true, true)
known[22812] = nil
w.world:LeaveCombat()
CheckWatch(true, false)
Equal(A3._reminderSelfCastState.target[22812], false, "remaining unit rechecked on regen")

-- An unknown spell is still watched. Removing that last filter cancels the now-empty recheck.
w.world:EnterCombat()
w.world:FireEvent("SPELLS_CHANGED")
CheckWatch(true, true)
targetReminder.placed.reminderOnlyCastable = false
Compile("target")
CheckWatch(false, false)
w.world:FireEvent("SPELLS_CHANGED")
CheckWatch(false, false)
w.world:LeaveCombat()
CheckWatch(false, false)
targetReminder.placed.reminderOnlyCastable = true
Compile("target")
CheckWatch(true, false)
known[22812] = true
w.world:FireEvent("SPELLS_CHANGED")
Equal(A3._reminderSelfCastState.target[22812], true, "re-enabled watcher received the spell change")
local second = Model.ResetCustomContainer("target", 2)
second.enabled, second.spellIDs = true, "1459"
second.placed.reminderEnabled, second.placed.reminderOnlyCastable = true, true
Compile("target")
targetReminder.enabled = false
Compile("target")
CheckWatch(true, false)
Equal(A3._reminderSelfCastState.target[1459], true, "another container on the same unit")

-- A preview of another profile leaves the live watch and the live aura cache alone, whichever of the two has the reminder.
do
    local copy, picture = w.core.ProfileFields.CopySnapshot, w.core.MSUF2.FramePicture.Create(w.env.UIParent, 200, 100)
    local function Previews(profile, active, label)
        Model.editorReadProfile = profile
        Compile()
        Model.editorReadProfile = nil
        CheckWatch(active, false)
        A3.InvalidateUnitRuntimeConfig("player")
        picture:Paint("player", profile)
        picture:Hide()
        CheckWatch(active, false)
        Equal((A3._reminderSelfCastState.player or {})[22812] ~= nil, active, label .. " changed what the live reminder watches")
        Equal(A3.ResolveUnitFrameConfig("player").spellIndicators ~= nil, active, label .. " left its auras in the live cache")
    end
    item = Reminder(8, true)
    Compile()
    local with = copy(w.env.MSUF_DB)
    item.enabled = false
    local without = copy(w.env.MSUF_DB)
    item.enabled = true
    Previews(without, true, "a profile without the reminder")
    item.enabled = false
    Compile()
    Custom.CompileUnitCustomContainers({}, "target", {})
    Previews(with, false, "a profile with the reminder")
    Compile("target")
end
Custom.CompileUnitCustomContainers({}, "target", {})
CheckWatch(false, false)
Model.ResetCustomContainer("target", 1)
Model.ResetCustomContainer("target", 2)

-- A refused whitelist entry leaves no item behind for a later entry of the same spell.
Container("player", {}, nil, { max = 40, reminderEnabled = true })
for id = 1001, 1040 do assert(Model.AddCustomContainerSpell("player", 1, tostring(id))) end
local function Add(text) return select(2, Model.AddCustomContainerSpell("player", 1, text)) end
local function BoundItem(id) return (Model.CustomContainer("player", 1, true).reminderItems or {})[id] end
Equal(Add("1459 item:6948"), "full", "the 41st spell")
Equal(BoundItem(1459), nil, "item of the refused spell")
Equal(Add("1002 item:5512"), nil, "an item for a listed spell in a full container")
Equal(BoundItem(1002), 5512, "item of the listed spell")
assert(Model.RemoveCustomContainerSpell("player", 1, "1001"))
Equal(Add("1459"), nil, "the spell without an item")
slot = Slots().reminder_1_1459
assert(slot.castSpellID == 1459 and slot.castItem == nil, "the reminder uses the refused item instead of casting the spell")
Model.ResetCustomContainer("target", 4)
Equal(select(2, Model.AddCustomContainerSpell("target", 4, "1459 item:6948")), "not-dot", "a spell that is no damage over time")
Equal((Model.CustomContainer("target", 4, true).reminderItems or {})[1459], nil, "item of the refused spell on target")

-- The preview shows the reminder slots the character really gets, the whitelist keeps every row.
known[1459], known[22812] = nil, true
item = Reminder(2, true)
item.reminderEnchantMainHand = true
local function Preview()
    local out = {}
    for i, entry in ipairs(Model.CustomContainerPreviewEntries("player", 1)) do out[i] = tostring(entry.enchantSlot or entry.spellID) end
    return table.concat(out, " ")
end
Equal(Preview(), "22812 MAINHAND", "preview with a spell this character cannot cast")
Equal(select(2, Slots()), "reminder_1_22812 reminderench_1_mainHand", "runtime slots of the same container")
Equal(#Model.CustomContainerSpellEntries("player", 1), 2, "whitelist rows")
w.core.Client.IsClassic = true
assert(Preview():find("1459 22812", 1, true), "Classic has no reminders, yet its preview lost a spell")
w.core.Client.IsClassic = false
item.reminderKeepSpells = { [1459] = true }
Equal(Preview(), "1459 22812", "preview with an Always show spell")
item.reminderKeepSpells, item.placed.reminderOnlyCastable = nil, false
Equal(Preview(), "1459 22812", "preview without the self-cast switch")

-- Fixed slots use the saved priority followed by numeric IDs, even when the editor lists names alphabetically.
item = Container("player", { 1459, 17, 22812 }, nil, { reminderEnabled = true, max = 2 })
item.prioritySpellIDs = nil
Equal(Preview(), "17 1459 22812", "undragged reminder preview")
Equal(select(2, Slots()), "reminder_1_17 reminder_1_1459", "first two undragged slots")
Equal(item.prioritySpellIDs, nil, "preview wrote a priority")
local dragged = { 22812 }
item.prioritySpellIDs = dragged
Equal(Preview(), "22812 17 1459", "partial priority leaves a numeric tail")
Equal(select(2, Slots()), "reminder_1_22812 reminder_1_17", "first two partially ordered slots")
assert(item.prioritySpellIDs == dragged and #dragged == 1, "preview rewrote the dragged order")
item.prioritySpellIDs = { 1459, 22812, 17 }
Equal(Preview(), "1459 22812 17", "fully dragged reminder preview")
item.prioritySpellIDs = nil
Equal(Model.CustomContainerSpellEntries("player", 1)[1].spellID, 1459, "editable whitelist still sorts by name")
item.placed.reminderEnabled = false
Equal(Preview(), "1459 17 22812", "ordinary preview still sorts by name")

-- A cached item can put its row after a spell that would follow the underlying aura.
do
    local originalItem = w.env.C_Item
    local itemName = "Zoned item"
    w.env.C_Item = { GetItemNameByID = function(id) if id == 6948 then return itemName end end }
    local list = Model.ResetCustomContainer("player", 1)
    assert(Model.AddCustomContainerSpell("player", 1, "1459 item:6948"))
    assert(Model.AddCustomContainerSpell("player", 1, "22812"))
    local rows = Model.CustomContainerSpellEntries("player", 1)
    Equal(rows[1].spellID, 22812, "first row before dragging")
    Equal(rows[2].itemName, "Zoned item", "bound item label")
    assert(Model.MoveCustomContainerSpellToIndex("player", 1, rows[1].spellID, 2), "first drag followed the hidden spell name")
    assert(Model.EnableCustomContainerSpellPriority("player", 1))
    Equal(table.concat(list.prioritySpellIDs, ","), "1459,22812", "first drop order")
    Equal(list.placed.sortMethod, "CUSTOM_PRIORITY", "first drop sort method")

    list.prioritySpellIDs = nil
    assert(not Model.MoveCustomContainerSpellToIndex("player", 1, 22812, 1))
    Equal(list.prioritySpellIDs, nil, "unchanged drop wrote a priority")

    -- The item name can arrive between painting the list and dropping a row.
    itemName = nil
    rows = Model.CustomContainerSpellEntries("player", 1)
    Equal(rows[1].spellID, 1459, "first row without item name")
    itemName = "Zoned item"
    assert(Model.MoveCustomContainerSpellToIndex("player", 1, 1459, 2, rows), "late item name cancelled the drop")
    Equal(table.concat(list.prioritySpellIDs, ","), "22812,1459", "drop after item name loaded")

    list.prioritySpellIDs, itemName = nil, nil
    assert(Model.AddCustomContainerSpell("player", 1, "6673"))
    rows = Model.CustomContainerSpellEntries("player", 1)
    Equal(rows[3].spellID, 6673, "third row before item name loaded")
    itemName = "Zoned item"
    assert(Model.MoveCustomContainerSpellToIndex("player", 1, 6673, 1, rows))
    Equal(table.concat(list.prioritySpellIDs, ","), "6673,1459,22812", "other rows kept their painted order")

    list.prioritySpellIDs = { 6673 }
    assert(Model.EnableCustomContainerSpellPriority("player", 1))
    Equal(table.concat(list.prioritySpellIDs, ","), "6673,22812,1459", "saved prefix followed by displayed labels")
    w.env.C_Item = originalItem
end

-- The preset container takes its auras out of the normal row only while it shows them: with Max 0 they stay there, unless
-- they stand at the portrait, which has a cap of its own.
do
    local auras = Model.EnsureDB()
    auras.enabled, auras.showPlayer, auras.showTarget = true, true, true
    local function Excluded(unit, row, spell)
        A3.InvalidateUnitRuntimeConfig(unit)
        local lane = assert(A3.ResolveUnitFrameConfig(unit, { portrait = { enabled = true, width = 30, height = 30 } }).lanes[row])
        local filters = lane.candidateFilters
        return filters ~= nil and filters.excludeSpellIDs ~= nil and filters.excludeSpellIDs[spell] == true
    end
    for _, case in ipairs({ { "target", "debuff", 589 }, { "player", "buff", 22812 } }) do
        local unit, row, spell = case[1], case[2], case[3]
        local preset = Model.ResetCustomContainer(unit, 4)
        preset.enabled, preset.portraitIcon, preset.placed.max = true, false, 8
        assert(Model.AddCustomContainerSpell(unit, 4, tostring(spell)) or unit == "player")
        Equal(Excluded(unit, row, spell), true, unit .. " row beside a container that shows " .. spell)
        preset.placed.max = 0
        Equal(Excluded(unit, row, spell), false, unit .. " row beside a container with Max 0")
        preset.portraitIcon = true
        Equal(Excluded(unit, row, spell), true, unit .. " row beside a portrait that shows " .. spell)
        Model.ResetCustomContainer(unit, 4)
    end
end

-- A reminder inherits shared motion until its container explicitly opts in or out.
local shared = Model.EnsureDB().shared
local priorMotion = shared.animateNewIcons
item = Reminder(2, false)
shared.animateNewIcons = false
local still = Slots().reminder_1_1459
assert(not still.animateAppearance, "a reminder ignored shared motion off")
item.placed.animateNewIcons = true
local moving = Slots().reminder_1_1459
assert(moving.animateAppearance, "a reminder ignored its own motion on")
assert(still._msufA3StructuralSignature ~= moving._msufA3StructuralSignature, "motion toggle reused an incompatible slot")
shared.animateNewIcons, item.placed.animateNewIcons = true, false
Equal(Slots().reminder_1_1459._msufA3StructuralSignature, still._msufA3StructuralSignature, "explicit motion off")
item.placed.animateNewIcons = nil
Equal(Slots().reminder_1_1459._msufA3StructuralSignature, moving._msufA3StructuralSignature, "inherited motion on")
shared.animateNewIcons = priorMotion

-- Only a harmful aura has a dispel-type border. Every change must reach the native initializer.
item = Container("target", { 17 }, nil, { reminderEnabled = true, debuffTypeBorderMode = "SYMBOL" })
local helpful = Slots("target").reminder_1_17
assert(not helpful.showAuraBorder and not helpful.showAuraSymbol, "a buff acquired a dispel border")
item.auraType = "DEBUFF"
local function Dispel(mode)
    item.placed.debuffTypeBorderMode = mode
    return Slots("target").reminder_1_17
end
local off, border, symbol = Dispel("OFF"), Dispel("BORDER"), Dispel("SYMBOL")
assert(not off.showAuraBorder and not off.showAuraSymbol, "a disabled reminder border remained visible")
assert(border.showAuraBorder and not border.showAuraSymbol, "a fixed debuff ignored Border")
assert(symbol.showAuraBorder and symbol.showAuraSymbol, "a fixed debuff ignored Border + Symbol")
assert(off._msufA3StructuralSignature ~= border._msufA3StructuralSignature
    and border._msufA3StructuralSignature ~= symbol._msufA3StructuralSignature, "a dispel toggle reused stale bindings")
Equal(Dispel("OFF")._msufA3StructuralSignature, off._msufA3StructuralSignature, "dispel border reset")

-- A running reminder fully covers its missing icon. The flowing lane's stored opacity resumes in active mode.
item = Reminder(1, false)
item.placed.alpha, item.placed.reminderAlpha = 0.6, 0.3
local frame = w.env.CreateFrame("Frame", nil, w.env.UIParent)
frame:SetSize(150, 30)
frame:SetPoint("CENTER")
frame:Show()
A3._runtimeFrames = A3._runtimeFrames or {}
A3._runtimeFrames.player = frame
w.core.PublicGlobals.MSUF_EditState.active = true
w.core.ExportPublic("MSUF_UnitPreviewActive", true)
Model.EnsureDB().showPlayer = true
local function PreviewAlpha()
    A3.InvalidateUnitRuntimeConfig("player")
    A3.RefreshEditPreview("player")
    return A3.EditMode.groups.player.custom1.Body:GetAlpha()
end
slot = Slots().reminder_1_1459
Equal(slot.reminderAlpha, 0.3, "missing aura opacity")
Equal(slot.alpha, 1, "active reminder must occlude the missing icon")
Equal(PreviewAlpha(), slot.alpha, "fixed reminder preview opacity")
item.placed.reminderEnabled = false
Equal(PreviewAlpha(), 0.6, "restored active lane preview opacity")
Equal(Compile().custom1.alpha, 0.6, "restored active lane opacity")

print("aura_custom_container_rules_smoke " .. flavor .. ": passed")
