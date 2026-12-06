-- Additional group units and size-dependent appearance: the rules and rows the editor spec rows share.
local _, MSUF = ...
local M = MSUF.MSUF2
local GP = M.GroupPage
local Schema = M.ControlSchema
local max, min, floor = math.max, math.min, math.floor

-- Opacity is edited in percent and stored as 0-1: the scope slider binder saves
-- whole numbers, so a 0-1 slider could only store fully clear or opaque.
local function PercentSliderRow(ctx, label, key, default, width)
    local metadata = GP.ResolveControlMeta(ctx, nil, "field." .. key)
    metadata.step, metadata.roundStep = 1, true
    return { "slider", key, floor(default * 100 + 0.5), { label, 0, 100, 5, width }, get = function() return floor(GP.Num(GP.CurrentScope(),
        key, default) * 100 + 0.5) end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            write = {
                call = GP.Set, group = true, args = { "rebuild" },
                convert = function(v) return max(0, min(100, floor((tonumber(v) or 0) + 0.5))) / 100 end
            } --[[schema setter: H4.GroupLayoutAdditional.1]],
        meta = metadata, domain = "rebuild", scope = "group" }
end
-- The strip's color row (a record of three keys); the page places it, the editor spec row binds the same row.
local function NameBarColorRow(ctx)
    return { "color", "nameBarColor", nil, { "Strip color" }, setting = Schema.Record({
        "gf_{scope}.nameBarR", "gf_{scope}.nameBarG", "gf_{scope}.nameBarB" }),
        get = function()
            return GP.Num(GP.CurrentScope(), "nameBarR", .05), GP.Num(GP.CurrentScope(), "nameBarG", .05), GP.Num(GP.CurrentScope(), "nameBarB", .05)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", set = function(r, g, b)
            local conf = GP.Conf(GP.CurrentScope())
            conf.nameBarR, conf.nameBarG, conf.nameBarB = r, g, b
            GP.QueueGF(GP.CurrentScope(), "rebuild")
        end,
        meta = GP.ResolveControlMeta(ctx, nil, "color.nameBar"), domain = "rebuild", scope = "group" }
end

-- Buff coverage (WoW Forever). A toggle shows the client's own name for the
-- buff's first spell when it can read one, so every language sees the name it
-- knows from the game; the English text is the fallback and the locale key.
local BUFF_COVERAGE_TOGGLES = {
    { key = "buffCoverageWild", label = "Mark of the Wild", spell = 1126, default = true },
    { key = "buffCoverageThorns", label = "Thorns", spell = 467, default = false },
    { key = "buffCoverageIntellect", label = "Arcane Intellect", spell = 1459, default = true },
    { key = "buffCoverageBlessings", label = "Paladin blessings", default = true },
    { key = "buffCoverageStamina", label = "Power Word: Fortitude", spell = 1243, default = true },
    { key = "buffCoverageSpirit", label = "Divine Spirit", spell = 14752, default = false },
}
local ICON_ANCHORS = {
    {value="TOPLEFT",text="Top left"}, {value="TOP",text="Top"}, {value="TOPRIGHT",text="Top right"},
    {value="LEFT",text="Left"}, {value="CENTER",text="Center"}, {value="RIGHT",text="Right"},
    {value="BOTTOMLEFT",text="Bottom left"}, {value="BOTTOM",text="Bottom"}, {value="BOTTOMRIGHT",text="Bottom right"},
}
local function BuffLabel(entry)
    local spellAPI = C_Spell
    local name = entry.spell and spellAPI and type(spellAPI.GetSpellName) == "function" and spellAPI.GetSpellName(entry.spell)
    if not MSUF.Util.IsSecret(name) and type(name) == "string" and name ~= "" then return name end
    return entry.label
end
local BLESSING_CHOICES = {
    { value = 0, text = "Follow role / any blessing" },
    { value = 1, text = "Blessing of Might" }, { value = 2, text = "Blessing of Wisdom" },
    { value = 3, text = "Blessing of Kings" }, { value = 4, text = "Blessing of Salvation" },
    { value = 5, text = "Blessing of Light" }, { value = 6, text = "Blessing of Sanctuary" },
}
-- The blessing rows: the roles, the labels of the three choices, the first choice of each role and the class exceptions. The editor spec
-- rows (Specs/MSUF_Menu2_Specs_GroupLayoutAdditional.lua) read the same lists.
local BLESSING_ROLES = { "Tank", "Healer", "DPS" }
local BLESSING_RANKS = { "First choice", "Second choice", "Third choice" }
local FIRST_BLESSING = { Tank = 3, Healer = 2, DPS = 4 }
local BLESSING_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function BlessingDefault(role, rank) return rank == 1 and FIRST_BLESSING[role] or 0 end
-- The client's own class name; the token is the fallback.
local function ClassLabel(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return names and names[class] or class
end

-- The lists, rules and rows the editor spec rows (Specs/MSUF_Menu2_Specs_GroupLayoutAdditional.lua) show.
M.GroupFrameAdditionalSections = {
    BuffToggles = BUFF_COVERAGE_TOGGLES, IconAnchors = ICON_ANCHORS, BlessingChoices = BLESSING_CHOICES, BuffLabel = BuffLabel,
    PercentSliderRow = PercentSliderRow, NameBarColorRow = NameBarColorRow,
    BlessingRoles = BLESSING_ROLES, BlessingRanks = BLESSING_RANKS, BlessingDefault = BlessingDefault,
    BlessingClasses = BLESSING_CLASSES, ClassLabel = ClassLabel,
}