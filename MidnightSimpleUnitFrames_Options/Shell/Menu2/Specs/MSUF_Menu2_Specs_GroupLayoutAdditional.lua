local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema

-- The additional group layout rows (7.0 page gf_layout: Pages/MSUF_Menu2_GroupLayoutAdditional.lua): the member targets, pet, allied boss
-- and healer mana frames, the name strip and the Forever buff coverage and blessing sections. Each section is a master switch and the rows
-- that wait for it. The plain rows use the table form of MSUF_Menu2_Specs_GroupLayout.lua. The lists, the label and the rows with their own
-- read and write (the strip's opacity and color) come from the page.
-- The HP and power text rows of the page's Text section (Pages/MSUF_Menu2_GroupBars.lua) are here too, below the buff rows.
local ID = "menu2.gf_layout.group."
local FIELD = ID .. "field."

local function GP() return M.GroupPage end
local function AS() return M.GroupFrameAdditionalSections end
-- A section's switch, read raw from the group's record: they default off in every scope.
local function Flag(group, key) return MSUF.GF.GetConf(group)[key] and true or false end
local function On(key) return function(scope) return Flag(scope:sub(4), key) end end

-- { key, label, apply domain }: the switch of each section.
local MASTERS = {
    { "targetsEnabled", "Enable", "rebuild" }, { "petsEnabled", "Enable", "rebuild" }, { "friendlyBossEnabled", "Enable", "rebuild" },
    { "healerManaEnabled", "Enable", "rebuild" }, { "nameBarEnabled", "Show names on a strip above the health bar", "rebuild" },
    { "buffCoverageEnabled", "Show buff coverage icons", "visual" }, { "buffCoverageBlessingPriorities", "Use blessing priorities", "visual" },
}
local function Master(env, e)
    local gp, ctx, key = GP(), env.ctx, e[1]
    -- The blessing priorities switch heads the blessing rows (UnitEditorSections blocks); the others are their parts' own switches.
    return { kind = "toggle", switch = key == "buffCoverageBlessingPriorities" or nil,
        row = { "sectionSwitch", key, false, { e[2] }, scope = "group", domain = e[3], tip = Specs.Tip(e[2]),
            get = function() return Flag(gp.CurrentScope(), key) end,
            write = { call = gp.Set, group = true, args = { e[3] }, after = function() gp.RefreshContext(ctx) end },
            --[[schema setter: GroupLayoutAdditional.1]]
            meta = gp.ControlMeta(ctx, "field." .. key) } }
end

-- Member targets, pets, allied bosses and healer mana: a frame of its own, sized and placed from the middle of the screen.
local SECTIONS = {
    { prefix = "targets", columns = true, { "toggle", "targetsIncludePlayer", false, "Include your own target" } },
    { prefix = "pets", columns = true, { "toggle", "petsHoTsEnabled", false, "Show HoTs" }, { "toggle", "petsHoTsOnlyMine", false, "Only mine" },
        { "slider", "petsMaxCount", 40, "Pet limit", 1, 40, 1 } },
    { prefix = "friendlyBoss", columns = true, { "toggle", "friendlyBossHealerOnly", true, "Only while you are a healer" } },
    { prefix = "healerMana", { "toggle", "healerManaShowValue", true, "Show mana amount" } },
}
local PLAIN = {}
for _, section in ipairs(SECTIONS) do
    local prefix = section.prefix
    local master = prefix .. "Enabled"
    local function Add(entry)
        entry.domain, entry.enabled = "rebuild", On(master)
        PLAIN[#PLAIN + 1] = entry
    end
    for _, entry in ipairs(section) do Add(entry) end
    Add({ "slider", prefix .. "Width", 100, "Width", 20, 500, 1 })
    Add({ "slider", prefix .. "Height", 24, "Height", 10, 200, 1 })
    Add({ "slider", prefix .. "X", 0, "Horizontal position", -2000, 2000, 1 })
    Add({ "slider", prefix .. "Y", -220, "Vertical position", -2000, 2000, 1 })
    if section.columns then Add({ "slider", prefix .. "Columns", 1, "Frames per row", 1, 8, 1 }) end
    Add({ "slider", prefix .. "TextSize", 11, "Text size", 7, 32, 1 })
end
-- The name strip: its height here, its opacity and color as the page's own rows.
local NAME_BAR_ON = On("nameBarEnabled")
PLAIN[#PLAIN + 1] = { "slider", "nameBarHeight", 14, "Strip height", 4, 60, 1, domain = "rebuild", enabled = NAME_BAR_ON }

-- Buff coverage (WoW Forever): the page's toggles and lists; a toggle shows the client's own name for the buff's first spell when it can
-- read one (AS().BuffLabel), the English text is the fallback and the locale key.
local BUFF_ON = On("buffCoverageEnabled")
local DETAILS = {
    { "toggle", "buffCoverageThornsTankOnly", true, "Thorns only on tanks" },
    { "toggle", "buffCoverageGlow", false, "Glow missing icons" },
    { "toggle", "buffCoverageCombat", false, "Keep showing during combat" },
    { "slider", "buffCoverageSize", 14, "Icon size", 8, 48, 1 },
    { "dropdown", "buffCoverageAnchor", "BOTTOM", "Icon anchor", values = function() return AS().IconAnchors end },
    { "slider", "buffCoverageX", 0, "Horizontal offset", -200, 200, 1 },
    { "slider", "buffCoverageY", 2, "Vertical offset", -200, 200, 1 },
    { "slider", "buffCoverageLayer", 6, "Layer", 0, 30, 1 },
}
for _, e in ipairs(DETAILS) do e.domain, e.enabled = "visual", BUFF_ON end
local BLESSING_ON = On("buffCoverageBlessingPriorities")
local function Blessing(key, default, label)
    return { "dropdown", key, default, label, domain = "visual", enabled = BLESSING_ON, values = function() return AS().BlessingChoices end }
end

-- HP and power text: the switch, the delimiter and the short numbers are plain rows (the HP text has reverse order and decimals too), and
-- each of the three slots has a mode, a hide-% switch and a size (the HP text an absorb style as well). A text waits for its switch.
-- The HP switch is read as the page does, with its default on; the power switch is the page's own function. The tabs (label, size key,
-- slots) and the slot rules are the page's (M.GroupBarsParts): each entry below adds the switch rule and is filled from the tab in Late.
local HpOn = Specs.GroupLayout.Flag("showHPText", true)
local function PowerTextOn() return M.GroupBarsParts.IsPowerTextEnabled() end
local TEXT = { hp = { on = HpOn }, power = { on = PowerTextOn } }
-- The short numbers switch means something once a slot shows a number.
local function Numeric(info)
    return function(scope)
        if not info.on(scope) then return false end
        for _, slot in pairs(info.slots) do
            local mode = GP().Val(scope:sub(4), slot.key, slot.default)
            if mode ~= "NONE" and mode ~= "PERCENT" then return true end
        end
        return false
    end
end
local TEXT_PLAIN = {
    { "switch", "showHPText", true, "Show HP Text", domain = "font" },
    { "dropdown", "textDelimiter", " / ", "Delimiter", enabled = HpOn, values = function() return GP().DELIMITER_VALUES end },
    { "toggle", "hpTextReverse", false, "Reverse order", enabled = HpOn },
    { "toggle", "healthTextDecimals", false, "Decimal percent", enabled = HpOn },
    { "toggle", "hpFullValueShort", true, "Short numbers", domain = "font", enabled = Numeric(TEXT.hp) },
    { "slider", "textLayer", 5, "HP layer", 0, 30, 1, domain = "font", enabled = HpOn },
    { "dropdown", "powerTextDelimiter", " / ", "Delimiter", enabled = PowerTextOn, values = function() return GP().DELIMITER_VALUES end },
    { "toggle", "powerFullValueShort", true, "Short numbers", domain = "font", path = "text.power.full_value_short", enabled = Numeric(TEXT.power) },
    { "slider", "powerTextLayer", 2, "Power layer", 0, 30, 1, domain = "font", enabled = PowerTextOn },
}
local SLOT = "Resolves the currently selected record or text slot at input time."
local LISTS = { dropdown = true, segment = true }
local function SlotMeta(ctx, kind, field)
    local meta = GP().ControlMeta(ctx, "text." .. kind .. ".slot." .. field)
    meta.setting = Schema.TextSlots("group", kind, field)
    return meta
end
local function Target(slotKey) return function() return "gf_" .. GP().CurrentScope() .. "." .. slotKey end end
-- Each builder returns the Schema row of one slot control and the rule that enables it; the slot is the one the setting names.
local SLOT_ROWS = {
    mode = function(env, info, slot)
        local gp, Bars = GP(), M.GroupBarsParts
        local absorb = info.absorb
        local modes = absorb and M.UnitSectionsShared.HealthBaseModeValues(gp.HEALTH_TEXT_MODES) or gp.TEXT_MODES
        return { "dropdown", "mode", nil, { info.label, modes, env.width },
            scope = "group", domain = "visual", customSetReason = SLOT, meta = SlotMeta(env.ctx, info.kind, "mode"),
            get = function() return Bars.SlotModeShown(gp.CurrentScope(), slot, absorb) end,
            write = { call = gp.Set, group = true, args = { "visual" }, resolve = Target(slot.key),
                convert = function(value) return Bars.SlotModeConvert(gp.CurrentScope(), slot, absorb, value) end }
                --[[schema setter: H4.GroupBars.8]] }, info.on
    end,
    absorb = function(env, info, slot)
        local gp, Bars = GP(), M.GroupBarsParts
        return { "segment", "absorb", nil, { "Absorb", Bars.AbsorbStyles, env.width }, scope = "group", domain = "visual",
            customSetReason = SLOT, meta = SlotMeta(env.ctx, info.kind, "absorb"),
            get = function() return Bars.AbsorbStyle(gp.CurrentScope(), slot) end,
            set = function(value) Bars.SetAbsorb(gp.CurrentScope(), slot, value) end },
            function(scope) return info.on(scope) and Bars.SlotSupportsAbsorb(scope:sub(4), slot) end
    end,
    hide_percent = function(env, info, slot)
        local gp, Bars = GP(), M.GroupBarsParts
        return { "toggle", "hidePercent", nil, { "Hide % sign" }, scope = "group", domain = "visual", customSetReason = SLOT,
            meta = SlotMeta(env.ctx, info.kind, "hide_percent"),
            get = function() return Bars.SlotHidePercentSymbol(gp.CurrentScope(), slot.hidePercentKey) end,
            write = { call = gp.Set, group = true, boolean = true, args = { "visual" }, resolve = Target(slot.hidePercentKey) }
            --[[schema setter: H4.GroupBars.10]] },
            function(scope) return info.on(scope) and Bars.TextModeHasPercent(gp.Val(scope:sub(4), slot.key, slot.default)) end
    end,
    size = function(env, info, slot, side)
        local gp, key = GP(), M.TextSlotFontSizeKey(info.kind, side)
        local meta = SlotMeta(env.ctx, info.kind, "size")
        meta.step, meta.roundStep = 1, true
        return { "slider", "slotSize", 10, { "Selected slot size", 6, 48, 1, env.width }, scope = "group", domain = "font", roundStep = true,
            customSetReason = SLOT, meta = meta,
            get = function()
                local group = gp.CurrentScope()
                local value = tonumber(gp.Val(group, key, nil))
                return value and value > 0 and value or tonumber(gp.Val(group, info.sizeKey, info.sizeDefault)) or info.sizeDefault
            end,
            write = { call = gp.Set, group = true, args = { "font" }, resolve = Target(key) } --[[schema setter: H4.GroupBars.11]] }, info.on
    end,
}

Specs.Late(function()
    local Kit, Bars = Specs.GroupLayout, M.GroupBarsParts
    for _, tab in ipairs(Bars.TextValueTabs) do
        local info = TEXT[tab[1]]
        info.kind, info.label, info.sizeKey, info.sizeDefault, info.absorb = tab[1], tab[2], tab[6], tab[7], tab[1] == "hp"
        info.slots = Bars.TextSlotSpecs(tab)
    end
    for _, e in ipairs(MASTERS) do Specs.AddRow(FIELD .. e[1]:lower(), function(env) return Master(env, e) end) end
    for _, list in ipairs({ PLAIN, DETAILS, TEXT_PLAIN }) do
        for _, e in ipairs(list) do
            Specs.AddRow(ID .. (e.path or "field." .. e[2]):lower(), function(env) return Kit.Row(env, e) end)
        end
    end
    for _, entry in ipairs(AS().BuffToggles) do
        Specs.AddRow(FIELD .. entry.key:lower(), function(env)
            return Kit.Row(env, { "toggle", entry.key, entry.default, AS().BuffLabel(entry), domain = "visual", enabled = BUFF_ON })
        end)
    end
    for _, role in ipairs(AS().BlessingRoles) do
        for rank, label in ipairs(AS().BlessingRanks) do
            local key = "buffCoverageBlessing" .. role .. rank
            local row = Blessing(key, AS().BlessingDefault(role, rank), label)
            Specs.AddRow(FIELD .. key:lower(), function(env) return Kit.Row(env, row) end)
        end
    end
    for _, class in ipairs(AS().BlessingClasses) do
        Specs.AddRow(FIELD .. ("buffCoverageBlessing" .. class):lower(), function(env)
            return Kit.Row(env, Blessing("buffCoverageBlessing" .. class, 0, AS().ClassLabel(class)))
        end)
    end
    -- The strip's opacity (percent on a 0-1 record) and color are the page's rows.
    Specs.AddRow(FIELD .. "namebaralpha", function(env)
        return { kind = "slider", enabled = NAME_BAR_ON, row = AS().PercentSliderRow(env.ctx, "Strip opacity", "nameBarAlpha", 0.95, env.width) }
    end)
    Specs.AddRow(ID .. "color.namebar", function(env) return { kind = "color", enabled = NAME_BAR_ON, row = AS().NameBarColorRow(env.ctx) } end)
    -- The power switch writes through the page's own function: it keeps its two saved keys together.
    Specs.AddRow(ID .. "text.power.show", function(env)
        local Bars = M.GroupBarsParts
        return { kind = "toggle", switch = true,
            row = { "switch", "show", nil, { "Show Power Text" }, scope = "group", domain = "visual",
                customSetReason = "Updates the selected text layout and its dependent power/text visibility fields.",
                get = Bars.IsPowerTextEnabled, set = Bars.SetPowerTextEnabled, meta = GP().ControlMeta(env.ctx, "text.power.show") } }
    end)
    for kind, info in pairs(TEXT) do
        for field, build in pairs(SLOT_ROWS) do
            if field ~= "absorb" or info.absorb then
                Specs.AddRow(ID .. "text." .. kind .. ".slot." .. field, function(env)
                    local side = env.setting.textSlot or "center"
                    local row, enabled = build(env, info, info.slots[side], side)
                    return { kind = row[1], row = row, enabled = enabled, values = LISTS[row[1]] and row[4][2] or nil,
                        beforeBind = Specs.Relabel(env.setting, row[4][1]) }
                end)
            end
        end
    end
end, { rows = { "menu2.gf_layout.group" } })
