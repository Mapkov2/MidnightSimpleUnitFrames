local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema
local max, min, floor = math.max, math.min, math.floor

-- The additional group layout rows (7.0 page gf_layout: Pages/MSUF_Menu2_GroupLayoutAdditional.lua): the member targets, pet, allied boss
-- and healer mana frames, the name strip and the Forever buff coverage and blessing sections. Each section is a master switch and the rows
-- that wait for it. The plain rows use the table form of MSUF_Menu2_Specs_GroupLayout.lua. The lists, the label and the rows with their own
-- read and write (the strip's opacity and color, the targets' color) are below; every row reads the group its editor scope names (env.unit).
-- The HP and power text rows of the page's Text section (7.0: Pages/MSUF_Menu2_GroupBars.lua) are here too, below the buff rows.
local ID = "menu2.gf_layout.group."
local FIELD = ID .. "field."

local function Page() return M.GroupPage end
-- A section's switch, read raw from the group's record: they default off in every scope.
local function Flag(group, key) return MSUF.GF.GetConf(group)[key] and true or false end
local function On(key) return function(scope) return Flag(scope:sub(4), key) end end

-- Opacity is edited in percent and stored as 0-1: the scope slider binder saves
-- whole numbers, so a 0-1 slider could only store fully clear or opaque.
local function PercentSliderRow(env, label, key, default)
    local GP, group = Page(), env.unit:sub(4) -- the page kit, named as its frozen setter (menu_schema_setter_legacy) spells it
    local metadata = GP.ResolveControlMeta(env.ctx, nil, "field." .. key)
    metadata.step, metadata.roundStep = 1, true
    return { "slider", key, floor(default * 100 + 0.5), { label, 0, 100, 5, env.width }, get = function() return floor(GP.Num(group,
        key, default) * 100 + 0.5) end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            write = {
                call = GP.Set, group = true, args = { "rebuild" },
                convert = function(v) return max(0, min(100, floor((tonumber(v) or 0) + 0.5))) / 100 end
            } --[[schema setter: H4.GroupLayoutAdditional.1]],
        meta = metadata, domain = "rebuild", scope = "group" }
end
-- A color row over a record of three keys (<prefix>R/G/B: the name strip's, the member targets' custom color), bound by an
-- editor spec row below.
local function ColorRow(env, prefix, label, dr, dg, db)
    local gp, group = Page(), env.unit:sub(4)
    local r, g, b = prefix .. "R", prefix .. "G", prefix .. "B"
    return { "color", prefix .. "Color", nil, { label }, setting = Schema.Record({
        "gf_{scope}." .. r, "gf_{scope}." .. g, "gf_{scope}." .. b }),
        get = function()
            return gp.Num(group, r, dr), gp.Num(group, g, dg), gp.Num(group, b, db)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", set = function(vr, vg, vb)
            local conf = gp.Conf(group)
            conf[r], conf[g], conf[b] = vr, vg, vb
            gp.QueueGF(group, "rebuild")
        end,
        meta = gp.ResolveControlMeta(env.ctx, nil, "color." .. prefix), domain = "rebuild", scope = "group" }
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
    local getName = C_Spell and C_Spell.GetSpellName
    local name = entry.spell and getName and getName(entry.spell)
    if not MSUF.Util.IsSecret(name) and type(name) == "string" and name ~= "" then return name end
    return entry.label
end
local BLESSING_CHOICES = {
    { value = 0, text = "Follow role / any blessing" },
    { value = 1, text = "Blessing of Might" }, { value = 2, text = "Blessing of Wisdom" },
    { value = 3, text = "Blessing of Kings" },
}
-- The blessing rows: the roles, the labels of the three choices, the first choice of each role and the class exceptions.
local BLESSING_ROLES = { "Tank", "Healer", "DPS" }
local BLESSING_RANKS = { "First choice", "Second choice", "Third choice" }
local FIRST_BLESSING = { Tank = 3, Healer = 2 }
local BLESSING_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local function BlessingDefault(role, rank) return rank == 1 and FIRST_BLESSING[role] or 0 end
-- The client's own class name; the token is the fallback.
local function ClassLabel(class)
    local names = LOCALIZED_CLASS_NAMES_MALE
    return names and names[class] or class
end
-- The label rule the secret-token smoke holds to a client name that comes back secret.
Specs.GroupLayoutAdditional = { BuffLabel = BuffLabel }

-- { key, label, apply domain }: the switch of each section.
local MASTERS = {
    { "targetsEnabled", "Enable", "rebuild" }, { "petsEnabled", "Enable", "rebuild" }, { "friendlyBossEnabled", "Enable", "rebuild" },
    { "healerManaEnabled", "Enable", "rebuild" }, { "nameBarEnabled", "Show names on a strip above the health bar", "rebuild" },
    { "buffCoverageEnabled", "Show buff coverage icons", "visual" }, { "buffCoverageBlessingPriorities", "Use blessing priorities", "visual" },
}
local function Master(env, e)
    local gp, ctx, key, group = Page(), env.ctx, e[1], env.unit:sub(4)
    -- The blessing priorities switch heads the blessing rows (UnitEditorSections blocks); the others are their parts' own switches.
    return { kind = "toggle", switch = key == "buffCoverageBlessingPriorities" or nil,
        row = { "sectionSwitch", key, false, { e[2] }, scope = "group", domain = e[3], tip = Specs.Tip(e[2]),
            get = function() return Flag(group, key) end,
            write = { call = gp.Set, group = true, args = { e[3] }, after = function() gp.RefreshContext(ctx) end },
            --[[schema setter: GroupLayoutAdditional.1]]
            meta = gp.ControlMeta(ctx, "field." .. key) } }
end

-- The member targets can ride their members' frames instead: a side from the group anchor list, then the gap, texture and color.
local TARGETS_ON = On("targetsEnabled")
local EDGES = { LEFT = true, RIGHT = true, TOP = true, BOTTOM = true }
local function SideValues()
    local values = {}
    for _, item in ipairs(Page().GF_ANCHOR_POINTS) do
        if EDGES[item.value] then values[#values + 1] = item end
    end
    return values
end
local TARGET_COLOR_MODES = { { value = "GROUP", text = "Use group settings" }, { value = "CUSTOM", text = "Custom color" } }
local function TargetColorModes() return TARGET_COLOR_MODES end
-- Empty follows the party's bar texture (the group power bar texture rows' pattern).
local function TargetTextures() return M.GlobalPage.TextureValues("Same as bar texture") end
local function TargetsInBlock(scope)
    local conf = MSUF.GF.GetConf(scope:sub(4))
    return conf.targetsEnabled == true and conf.targetsAttach ~= true
end
local function TargetsAttached(scope)
    local conf = MSUF.GF.GetConf(scope:sub(4))
    return conf.targetsEnabled == true and conf.targetsAttach == true
end
-- The member fixes the shared edge. Missing or unknown sides attach on the right.
local function TargetSize(height)
    return function(scope)
        local conf = MSUF.GF.GetConf(scope:sub(4))
        if conf.targetsEnabled ~= true then return false end
        local side = conf.targetsAttachPoint
        return conf.targetsAttach ~= true or (side == "TOP" or side == "BOTTOM") == height
    end
end
local function TargetsAttachReason(scope)
    return M.Widgets.TurnOnReason("Attach to member frames", function() return not TargetsInBlock(scope) end)
end
local function TargetsDetachReason(scope)
    return M.Widgets.TurnOffReason("Attach to member frames", function() return not TargetsAttached(scope) end)
end
local function TargetsCustom(scope) return TARGETS_ON(scope) and MSUF.GF.GetConf(scope:sub(4)).targetsColorMode == "CUSTOM" end

-- Member targets, pets, allied bosses and healer mana: a frame of its own, sized and placed from the middle of the screen.
local SECTIONS = {
    { prefix = "targets", columns = true, inBlock = TargetsInBlock, width = TargetSize(false), height = TargetSize(true),
        { "toggle", "targetsIncludePlayer", false, "Include your own target" },
        { "toggle", "targetsAttach", false, "Attach to member frames" },
        { "dropdown", "targetsAttachPoint", "RIGHT", "Side", values = SideValues, enabled = TargetsAttached, reason = TargetsAttachReason },
        { "slider", "targetsSpacing", 2, "Gap", 0, 40, 1 },
        { "dropdown", "targetsBarTexture", "", "Bar texture", values = TargetTextures },
        { "dropdown", "targetsColorMode", "GROUP", "Bar color", values = TargetColorModes } },
    { prefix = "pets", columns = true, { "toggle", "petsHealPrediction", false, "Show incoming pet heals" },
        { "toggle", "petsHoTsEnabled", false, "Show HoTs" }, { "toggle", "petsHoTsOnlyMine", false, "Only mine" },
        { "slider", "petsMaxCount", 40, "Pet limit", 1, 40, 1 } },
    { prefix = "friendlyBoss", columns = true, { "toggle", "friendlyBossHealerOnly", true, "Only while you are a healer" } },
    { prefix = "healerMana", { "toggle", "healerManaShowValue", true, "Show mana amount" } },
}
local PLAIN = {}
for _, section in ipairs(SECTIONS) do
    local prefix = section.prefix
    local master = prefix .. "Enabled"
    local function Add(entry, detachedOrFree)
        if detachedOrFree then entry.enabled, entry.reason = detachedOrFree, TargetsDetachReason end
        entry.domain, entry.enabled = "rebuild", entry.enabled or On(master)
        PLAIN[#PLAIN + 1] = entry
    end
    for _, entry in ipairs(section) do Add(entry) end
    Add({ "slider", prefix .. "Width", 100, "Width", 20, 500, 1 }, section.width)
    Add({ "slider", prefix .. "Height", 24, "Height", 10, 200, 1 }, section.height)
    Add({ "slider", prefix .. "X", 0, "Horizontal position", -2000, 2000, 1 }, section.inBlock)
    Add({ "slider", prefix .. "Y", -220, "Vertical position", -2000, 2000, 1 }, section.inBlock)
    if section.columns then
        Add({ "slider", prefix .. "Columns", 1, "Frames per row", 1, 8, 1 }, section.inBlock)
    end
    Add({ "slider", prefix .. "TextSize", 11, "Text size", 7, 32, 1 })
end
-- The name strip: its height here, its opacity and color as the page's own rows.
local NAME_BAR_ON = On("nameBarEnabled")
PLAIN[#PLAIN + 1] = { "slider", "nameBarHeight", 14, "Strip height", 4, 60, 1, domain = "rebuild", enabled = NAME_BAR_ON }

-- Buff coverage (WoW Forever): the page's toggles and lists; a toggle shows the client's own name for the buff's first spell when it can
-- read one (BuffLabel), the English text is the fallback and the locale key.
local BUFF_ON = On("buffCoverageEnabled")
local DETAILS = {
    { "toggle", "buffCoverageThornsTankOnly", true, "Thorns only on tanks" },
    { "toggle", "buffCoverageGlow", false, "Glow missing icons" },
    { "toggle", "buffCoverageCombat", false, "Keep showing during combat" },
    { "slider", "buffCoverageSize", 14, "Icon size", 8, 48, 1 },
    { "dropdown", "buffCoverageAnchor", "BOTTOM", "Icon anchor", values = function() return ICON_ANCHORS end },
    { "slider", "buffCoverageX", 0, "X", -200, 200, 1 },
    { "slider", "buffCoverageY", 2, "Y", -200, 200, 1 },
    { "slider", "buffCoverageLayer", 6, "Layer (1-30)", 1, 30, 1 },
}
for _, e in ipairs(DETAILS) do e.domain, e.enabled = "visual", BUFF_ON end
local BLESSING_ON = On("buffCoverageBlessingPriorities")
local function Blessing(key, default, label)
    return { "dropdown", key, default, label, domain = "visual", enabled = BLESSING_ON, values = function() return BLESSING_CHOICES end,
        -- A blessing WoW Forever no longer has reads as no choice, as in MSUF_GroupFrames_BlessingPriorities.lua.
        read = function(conf)
            local value = conf[key]
            if value == nil then return default end
            return type(value) == "number" and value >= 1 and value <= 3 and value == floor(value) and value or 0
        end }
end

-- HP and power text: the switch, the delimiter and the short numbers are plain rows (the HP text has reverse order and decimals too), and
-- each of the three slots has a mode, a hide-% switch and a size (the HP text an absorb style as well). A text waits for its switch.
-- The HP switch is read as the page does, with its default on; the power switch is the page's own function. The tabs (label, size key,
-- slots) and the slot rules are the page's (M.GroupBarsParts): each entry below adds the switch rule and is filled from the tab in Late.
local HpOn = Specs.GroupLayout.Flag("showHPText", true)
local function PowerTextOn() return M.GroupBarsParts.IsPowerTextEnabled() end
local TEXT = { hp = { on = HpOn }, power = { on = PowerTextOn } }
-- Enable format changes only when at least one visible slot uses that format.
local function HasValue(info, percent)
    return function(scope)
        if not info.on(scope) then return false end
        for _, slot in pairs(info.slots) do
            local mode = Page().Val(scope:sub(4), slot.key, slot.default)
            if percent then
                if M.GroupBarsParts.TextModeHasPercent(mode) then return true end
            elseif mode ~= "NONE" and mode ~= "PERCENT" and not MSUF.UFText.IsLabel(mode) then return true end
        end
        return false
    end
end
local TEXT_PLAIN = {
    { "switch", "showHPText", true, "Show HP Text", domain = "font" },
    { "dropdown", "textDelimiter", " / ", "Delimiter", enabled = HpOn, values = function() return Page().DELIMITER_VALUES end },
    { "toggle", "hpTextReverse", false, "Reverse order", enabled = HpOn },
    { "toggle", "healthTextDecimals", false, "Decimal percent", enabled = HasValue(TEXT.hp, true), value = { "Text slots", "Percent" } },
    { "toggle", "hpFullValueShort", true, "Short numbers", domain = "font", enabled = HasValue(TEXT.hp), value = { "Text slots", "Current" } },
    { "slider", "textLayer", 5, "Layer (1-30)", 1, 30, 1, domain = "font", enabled = HpOn },
    { "dropdown", "powerTextDelimiter", " / ", "Delimiter", enabled = PowerTextOn, values = function() return Page().DELIMITER_VALUES end },
    { "toggle", "powerFullValueShort", true, "Short numbers", domain = "font", path = "text.power.full_value_short", enabled = HasValue(TEXT.power),
        value = { "Text slots", "Current" } },
    { "slider", "powerTextLayer", 2, "Layer (1-30)", 1, 30, 1, domain = "font", enabled = PowerTextOn },
}
local SLOT = "Resolves the currently selected record or text slot at input time."
local LISTS = { dropdown = true, segment = true }
local function SlotMeta(ctx, kind, field)
    local meta = Page().ControlMeta(ctx, "text." .. kind .. ".slot." .. field)
    meta.setting = Schema.TextSlots("group", kind, field)
    return meta
end
-- A frozen slot write (the mode, hide-% and size rows: their H4.GroupBars setters) names its record when it happens: the group it writes
-- is the scope the schema resolves (Schema.ResolvePath, group = true), and menu_schema_setter_parity drives one control over every
-- scope, so the write side of those three rows reads the scope at write time (their reads, and the unfrozen absorb row, use the row's group).
local function Target(slotKey) return function() return "gf_" .. Page().CurrentScope() .. "." .. slotKey end end
-- A group's value, or the one a given profile (the factory one) holds: GF.Val reads the live group tables only.
local function GroupValue(group, key, db)
    if not db then return Page().Val(group, key) end
    local conf = db["gf_" .. group]
    local value = conf and conf[key]
    if value == nil then return MSUF.GF.GetDefault(group, key) end
    return value
end
-- A unit's copy picker can ask for Party before the group editor's late rows have been registered.
function Specs.GroupSlotSize(group, kind, key, db)
    local value = tonumber(GroupValue(group, key, db))
    if value and value > 0 then return value end
    for _, tab in ipairs(M.GroupBarsParts.TextValueTabs) do
        if tab[1] == kind then return tonumber(GroupValue(group, tab[6], db)) or tab[7] end
    end
end
-- Each builder returns the Schema row of one slot control and the rule that enables it; the slot is the one the setting names.
local SLOT_ROWS = {
    mode = function(env, info, slot)
        local gp, Bars, group = Page(), M.GroupBarsParts, env.unit:sub(4)
        local absorb = info.absorb
        local modes = absorb and M.UnitSectionsShared.HealthBaseModeValues(gp.HEALTH_TEXT_MODES) or gp.TEXT_MODES
        return { "dropdown", "mode", nil, { info.label, modes, env.width },
            scope = "group", domain = "visual", customSetReason = SLOT, meta = SlotMeta(env.ctx, info.kind, "mode"),
            get = function() return Bars.SlotModeShown(group, slot, absorb) end,
            readLabel = function() return gp.Val(group, slot.key .. "Custom", "") end,
            writeLabel = function(value) gp.Set(group, slot.key .. "Custom", value, "visual") end,
            write = { call = gp.Set, group = true, args = { "visual" }, resolve = Target(slot.key),
                convert = function(value) return Bars.SlotModeConvert(gp.CurrentScope(), slot, absorb, value) end }
                --[[schema setter: H4.GroupBars.8]] }, info.on
    end,
    absorb = function(env, info, slot)
        local Bars, group = M.GroupBarsParts, env.unit:sub(4)
        local kind, choices = Bars.AbsorbChoices(Page().Val(group, slot.absorbIconKey))
        return { kind, "absorb", nil, { "Absorb", choices, env.width }, scope = "group", domain = "visual",
            customSetReason = SLOT, meta = SlotMeta(env.ctx, info.kind, "absorb"),
            previewChoice = function(conf, value)
                conf[slot.key] = M.UnitSectionsShared.HealthModeWithAbsorb(conf[slot.key] or slot.default, value ~= "off")
                if value ~= "off" then conf[slot.absorbIconKey] = Bars.AbsorbValue(value) end
            end,
            get = function() return Bars.AbsorbStyle(group, slot) end,
            set = function(value) Bars.SetAbsorb(group, slot, value) end },
            function(scope) return info.on(scope) and Bars.SlotSupportsAbsorb(scope:sub(4), slot) end
    end,
    hide_percent = function(env, info, slot)
        local gp, Bars, group = Page(), M.GroupBarsParts, env.unit:sub(4)
        return { "toggle", "hidePercent", nil, { "Hide % sign" }, scope = "group", domain = "visual", customSetReason = SLOT,
            meta = SlotMeta(env.ctx, info.kind, "hide_percent"),
            get = function() return Bars.SlotHidePercentSymbol(group, slot.hidePercentKey) end,
            write = { call = gp.Set, group = true, boolean = true, args = { "visual" }, resolve = Target(slot.hidePercentKey) }
            --[[schema setter: H4.GroupBars.10]] },
            function(scope) return info.on(scope) and Bars.TextModeHasPercent(gp.Val(scope:sub(4), slot.key, slot.default)) end
    end,
    size = function(env, info, slot, side)
        local gp, key, group = Page(), M.TextSlotFontSizeKey(info.kind, side), env.unit:sub(4)
        local meta = SlotMeta(env.ctx, info.kind, "size")
        meta.step, meta.roundStep = 1, true
        return { "slider", "slotSize", 10, { "Selected slot size", 6, 48, 1, env.width }, scope = "group", domain = "font", roundStep = true,
            customSetReason = SLOT, meta = meta,
            get = function() return Specs.GroupSlotSize(group, info.kind, key) end,
            write = { call = gp.Set, group = true, args = { "font" }, resolve = Target(key) } --[[schema setter: H4.GroupBars.11]] },
            function(scope) return info.on(scope) and gp.Val(scope:sub(4), slot.key, slot.default) ~= "NONE" end
    end,
}

Specs.Late(function()
    local Kit, Bars = Specs.GroupLayout, M.GroupBarsParts
    for _, tab in ipairs(Bars.TextValueTabs) do
        local info = TEXT[tab[1]]
        info.kind, info.label, info.absorb = tab[1], tab[2], tab[1] == "hp"
        info.slots = Bars.TextSlotSpecs(tab)
    end
    for _, e in ipairs(MASTERS) do Specs.AddRow(FIELD .. e[1]:lower(), function(env) return Master(env, e) end) end
    for _, list in ipairs({ PLAIN, DETAILS, TEXT_PLAIN }) do
        for _, e in ipairs(list) do
            Specs.AddRow(ID .. (e.path or "field." .. e[2]):lower(), function(env) return Kit.Row(env, e) end)
        end
    end
    for _, entry in ipairs(BUFF_COVERAGE_TOGGLES) do
        Specs.AddRow(FIELD .. entry.key:lower(), function(env)
            return Kit.Row(env, { "toggle", entry.key, entry.default, BuffLabel(entry), domain = "visual", enabled = BUFF_ON })
        end)
    end
    for _, role in ipairs(BLESSING_ROLES) do
        for rank, label in ipairs(BLESSING_RANKS) do
            local key = "buffCoverageBlessing" .. role .. rank
            local row = Blessing(key, BlessingDefault(role, rank), label)
            Specs.AddRow(FIELD .. key:lower(), function(env) return Kit.Row(env, row) end)
        end
    end
    for _, class in ipairs(BLESSING_CLASSES) do
        Specs.AddRow(FIELD .. ("buffCoverageBlessing" .. class):lower(), function(env)
            return Kit.Row(env, Blessing("buffCoverageBlessing" .. class, 0, ClassLabel(class)))
        end)
    end
    -- The strip's opacity (percent on a 0-1 record) and the two colors have their own read and write.
    Specs.AddRow(FIELD .. "namebaralpha", function(env)
        return { kind = "slider", enabled = NAME_BAR_ON, row = PercentSliderRow(env, "Strip opacity", "nameBarAlpha", 0.95) }
    end)
    Specs.AddRow(ID .. "color.namebar", function(env)
        return { kind = "color", enabled = NAME_BAR_ON, row = ColorRow(env, "nameBar", "Strip color", .05, .05, .05) }
    end)
    Specs.AddRow(ID .. "color.targetscolor", function(env)
        return { kind = "color", enabled = TargetsCustom, value = { "Bar color", "Custom color" },
            row = ColorRow(env, "targetsColor", "Custom color", .18, .65, .38) }
    end)
    -- The power switch writes through the page's own function: it keeps its two saved keys together.
    Specs.AddRow(ID .. "text.power.show", function(env)
        local Bars = M.GroupBarsParts
        return { kind = "toggle", switch = true,
            row = { "switch", "show", nil, { "Show Power Text" }, scope = "group", domain = "visual",
                customSetReason = "Updates the selected text layout and its dependent power/text visibility fields.",
                get = Bars.IsPowerTextEnabled, set = Bars.SetPowerTextEnabled, meta = Page().ControlMeta(env.ctx, "text.power.show") } }
    end)
    for kind, info in pairs(TEXT) do
        for field, build in pairs(SLOT_ROWS) do
            if field ~= "absorb" or info.absorb then
                Specs.AddRow(ID .. "text." .. kind .. ".slot." .. field, function(env)
                    local side = env.setting.textSlot or "center"
                    local row, enabled = build(env, info, info.slots[side], side)
                    return { kind = row[1], row = row, enabled = enabled, values = LISTS[row[1]] and row[4][2] or nil,
                        readLabel = row.readLabel, writeLabel = row.writeLabel,
                        value = field == "hide_percent" and { M.UnitEditorRows.SlotLabel(side, info.label), "Percent" }
                            or field == "size" and { M.UnitEditorRows.SlotLabel(side, info.label), "Value" } or nil,
                        beforeBind = Specs.Relabel(env.setting, row[4][1], field == "mode" and
                            Specs.TextFormat(env.unit, kind == "power", info.slots[side].hidePercentKey) or nil) }
                end)
            end
        end
    end
end, { rows = { "menu2.gf_layout.group" } })
