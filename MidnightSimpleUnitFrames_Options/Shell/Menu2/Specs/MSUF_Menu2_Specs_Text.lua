local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema

-- Spec family: Name, HP text, power text, text settings, portrait and status icons.

-- The unit text rows (7.0 page: Model/MSUF_Menu2_Model_UnitText.lua). Each row is the Schema row that page binds, minus
-- its card position and the page's own preview focus / header refresh callbacks. A text slot row (Left, Center,
-- Right) names its slot in the spec instead of reading the page's selected slot. tools/tests/menu_editor_spec_equiv.lua
-- holds every row to the page's control.
local TIP_TOGGLE = { hook = true, labelHit = true, labelHitWhenDisabled = true }
local function TextFlags() return { text = true, fonts = true, preview = true } end
local function PreviewFlags() return { text = true, preview = true } end

local KINDS = {
    hp = {
        showKey = "showHP", showLabel = "Show HP Text", showReason = "MSUF2_SHOW_HP_TEXT", showDefault = true,
        showTip = "Turns every HP text slot on this frame on or off. The health bar is not affected, and your slot setup is kept.",
        legacyKey = "hpTextMode", valueLabel = "HP value", mouseoverKey = "hpTextMouseover",
        separatorKey = "hpTextSeparator", separatorReason = "MSUF2_HP_SEPARATOR",
        reverseKey = "hpTextReverse", reverseReason = "MSUF2_HP_REVERSE",
        decimalsKey = "healthTextDecimals", decimalsReason = "MSUF2_HP_TEXT_DECIMALS",
        absorbIconKey = "hpAbsorbIcon", absorbIconReason = "MSUF2_HP_ABSORB_ICON",
        fullValueShortKey = "hpFullValueShort", fullValueShortReason = "MSUF2_HP_FULL_VALUE_SHORT",
        slotSizeReason = "MSUF2_HP_SLOT_SIZE", sizeKey = "hpFontSize",
        layerLabel = "Layer (1-30)", layerKey = "hpTextLayer", layerDefault = 5, layerReason = "MSUF2_HP_TEXT_LAYER_ADV",
    },
    power = {
        showKey = "showPowerText", showLabel = "Show Power Text", showReason = "MSUF2_SHOW_POWER_TEXT",
        showTip = "Turns every power text slot on this frame on or off. The power bar is not affected, and your slot setup is kept.",
        legacyKey = "powerTextMode", valueLabel = "Power value", mouseoverKey = "powerTextMouseover",
        separatorKey = "powerTextSeparator", separatorReason = "MSUF2_POWER_TEXT_SEPARATOR",
        fullValueShortKey = "powerFullValueShort", fullValueShortReason = "MSUF2_POWER_FULL_VALUE_SHORT",
        slotSizeReason = "MSUF2_POWER_SLOT_SIZE", sizeKey = "powerFontSize",
        layerLabel = "Layer (1-30)", layerKey = "powerTextLayer", layerDefault = 2, layerReason = "MSUF2_POWER_TEXT_LAYER_ADV",
    },
}
local NAME = { showKey = "showName", showLabel = "Show Name", showReason = "MSUF2_SHOW_NAME_TEXT", showDefault = true,
    showTip = "Turns this frame's name text on or off. Its anchor, size and color stay saved while it is off.",
    mouseoverKey = "nameTextMouseover", layerLabel = "Layer (1-30)", layerKey = "nameTextLayer", layerDefault = 5,
    layerReason = "MSUF2_NAME_TEXT_LAYER_ADV" }

local function Meta(ctx, unit, path, key) return M.UnitPage.SettingMeta(ctx, path, unit, key) end
local function Slots(kind) return M.UnitPage.VALUE_TEXT_SLOTS[kind] end
-- Read live slot options on refresh, including after undo replaces the profile table.
-- The dropdown owns only the example numbers and the space available for them.
function Specs.TextFormat(scope, power, hideKey)
    local group = scope:match("^gf_(.+)")
    return function(mode)
        local general = M.UnitPage.GetGeneral()
        local conf, delimiter, reverse
        if scope == "all frames" then
            conf, delimiter = general.frameDefaults, " / "
            if not conf then return mode, delimiter, "75%" end
        elseif group then
            conf = M.GroupPage.Conf(group)
            delimiter = conf[power and "powerTextDelimiter" or "textDelimiter"] or " / "
            reverse = conf.hpTextReverse
        else
            conf = M.UnitPage.GetConf(scope)
            delimiter = power and (conf.powerTextSeparator or general.powerTextSeparator)
            delimiter = delimiter or conf.hpTextSeparator or general.hpTextSeparator or " - "
            reverse = conf.hpTextReverse
            if reverse == nil then reverse = general.hpTextReverse end
        end
        if not power and reverse then mode = MSUF.UFText.REVERSE_HEALTH_MODE[mode] or mode end
        local decimals = not power and (conf.healthTextDecimals or conf.hpTextDecimals)
        local hide = MSUF.UF.Shared.ResolveTextSlotHidePercentSymbol(conf, scope ~= "all frames" and general, hideKey)
        return mode, M.TextDelimiterOption(delimiter, true), (decimals and "75.0" or "75") .. (hide and "" or "%")
    end
end
-- The dropdown label holds its current value. The title identifies the slot, and undo keeps the page label.
local function Relabel(setting, pageLabel, textFormat)
    return function(control)
        control._msuf2TextFormat = textFormat
        M.Theme.SetTranslatedText(control._msuf2Title or control._msuf2Label, setting.localizedLabel and setting.label or M.Tr(setting.label))
        control._msuf2EditorHistoryWidget = { _msuf2Title = { GetText = function() return M.Tr(pageLabel) end } }
    end
end
Specs.Relabel = Relabel
local function ShowDefault(unit, cfg)
    if cfg.showKey == "showPowerText" then return M.UnitPage.PowerTextDefault(unit) end
    return cfg.showDefault
end
local function ShowOn(unit, cfg) return M.UnitPage.ReadBool(unit, cfg.showKey, ShowDefault(unit, cfg)) end
-- The page's hover reason: a text's controls wait for its Show switch, its fade times also for the mouseover switch.
local function TextReason(unit, cfg, fadeKey)
    local W = M.Widgets
    local show = W.TurnOnReason(cfg.showLabel, function() return ShowOn(unit, cfg) end)
    if not fadeKey then return show end
    return W.ReasonChain(show, W.TurnOnReason("Only show on mouseover", function() return M.UnitPage.ReadBool(unit, fadeKey, false) end))
end
-- The Show switch of a text: a row of the part and the part's list switch.
local function ShowRow(ctx, unit, kind)
    local UP, cfg = M.UnitPage, kind == "name" and NAME or KINDS[kind]
    local id = kind == "name" and "showNameText" or "show"
    return { "switch", id, nil, { cfg.showLabel, 16, -24, 0, "HIDDEN" },
        get = function() return ShowOn(unit, cfg) end,
        write = { call = UP.SetBool, args = { cfg.showReason, PreviewFlags() } }, --[[schema setter: UnitText.4, UnitText.9]]
        meta = Meta(ctx, unit, "text." .. kind .. ".show", cfg.showKey), scope = unit,
        tip = Specs.Tip(cfg.showLabel, cfg.showTip) }
end
for _, kind in ipairs({ "name", "hp", "power" }) do
    local control = "unit.text." .. kind .. ".show"
    Specs.AddRow(control, function(env)
        return { kind = "toggle", switch = true, dependents = true, row = ShowRow(env.ctx, env.unit, kind) }
    end)
    Specs.AddPresence(control, {
        enabled = function(unit) return M.UnitPage.FrameEnabled(unit) end,
        row = function(ctx, unit) return ShowRow(ctx, unit, kind), "toggle" end,
    })
end

-- Name: anchor and size.
Specs.AddRow("unit.text.name.anchor", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "dropdown", values = UP.TEXT_ANCHORS, reason = TextReason(unit, NAME), enabled = function() return ShowOn(unit, NAME) end,
        row = { "dropdown", "nameAnchor", nil, { "Anchor", UP.TEXT_ANCHORS, 210 },
            get = function() return UP.ReadNameAnchor(unit) end,
            companionWrites = { unit .. ".directNamePoint", unit .. ".directNameRelativePoint" },
            write = { call = UP.SetText, fallback = "TOPLEFT", args = { "MSUF2_NAME_ANCHOR" } }, --[[schema setter: UnitText.5]]
            meta = Meta(env.ctx, unit, "text.name.anchor", "nameTextAnchor"), scope = unit,
            tip = Specs.Tip("Anchor", "Where the name is pinned on the frame and how it aligns. Dragging it in Preview offsets it from this point.") } }
end)
-- The size a text uses: the frame's own value, then the shared one, then the general font size.
local function EffectiveSize(unit, key)
    local UP = M.UnitPage
    local value = tonumber(UP.GetConf(unit)[key])
    if value ~= nil then return value end
    local g = UP.GetGeneral()
    value = tonumber(g and g[key])
    if value ~= nil then return value end
    return tonumber(g and g.fontSize) or 14
end
Specs.UnitTextSize = EffectiveSize
function Specs.UnitSlotSize(unit, kind, sizeKey)
    local UP = M.UnitPage
    return MSUF.UF.Shared.ResolveTextSlotFontSize(UP.GetConf(unit), UP.GetGeneral(), sizeKey,
        EffectiveSize(unit, KINDS[kind].sizeKey))
end
Specs.AddRow("unit.text.name.size", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "slider", reason = TextReason(unit, NAME), enabled = function() return ShowOn(unit, NAME) end,
        row = { "slider", "nameSize", 12, { "Size", 6, 48, 1, 260 },
            get = function() return EffectiveSize(unit, "nameFontSize") end,
            write = { call = UP.SetNumber, args = { "MSUF2_NAME_SIZE", TextFlags() } }, --[[schema setter: UnitText.6]]
            meta = Meta(env.ctx, unit, "text.name.size", "nameFontSize"), roundStep = true, scope = unit } }
end)

-- Mouseover: the switch and the two fade times, for each text.
for _, kind in ipairs({ "name", "hp", "power" }) do
    local cfg = kind == "name" and NAME or KINDS[kind]
    local key = cfg.mouseoverKey
    Specs.AddRow("unit.text." .. kind .. ".mouseover", function(env)
        local unit, UP = env.unit, M.UnitPage
        -- The Name part heads a block with it (UnitEditorSections blocks); the other texts list it as a plain row.
        return { kind = "toggle", switch = kind == "name" or nil, dependents = true, reason = TextReason(unit, cfg),
            enabled = function() return ShowOn(unit, cfg) end,
            row = { "toggle", "control", nil, { "Only show on mouseover", 16, -48, 304 },
                get = function() return UP.ReadBool(unit, key, false) end,
                write = { call = UP.SetBool, args = { "MSUF2_TEXT_MOUSEOVER", PreviewFlags() } }, --[[schema setter: UnitText.1]]
                meta = Meta(env.ctx, unit, "text." .. kind .. ".mouseover", key), scope = unit,
                tip = Specs.Tip("Only show on mouseover",
                    "Keeps this text hidden until your mouse is over the unit frame. Name, HP and power text each have their own switch.",
                    { hook = true, labelHit = true }) } }
    end)
    for _, fade in ipairs({ { "FadeIn", "Fade in (seconds)",
        "How long the text takes to fully appear once your mouse enters the unit frame. 0 shows it instantly." },
        { "FadeOut", "Fade out (seconds)",
            "How long the text takes to fully fade away after your mouse leaves the unit frame. 0 hides it instantly." } }) do
        local suffix, label, help = fade[1], fade[2], fade[3]
        Specs.AddRow("unit.text." .. kind .. ".mouseover." .. suffix:lower(), function(env)
            local unit, UP = env.unit, M.UnitPage
            local settingKey = key .. suffix
            local meta = Meta(env.ctx, unit, "text." .. kind .. ".mouseover." .. suffix, settingKey)
            meta.step = 0.05
            return { kind = "slider", reason = TextReason(unit, cfg, key), enabled = function() return ShowOn(unit, cfg) and UP.ReadBool(unit, key, false) end,
                row = { "slider", "slider", 0, { label, 0, 2, 0.05, 304 },
                    get = function() return UP.ReadNumber(unit, settingKey, 0) end,
                    write = { call = UP.SetNumber, args = { "MSUF2_TEXT_MOUSEOVER_FADE", PreviewFlags() } }, --[[schema setter: UnitText.2]]
                    meta = meta, scope = unit, tip = Specs.Tip(label, help) } }
        end)
    end
    -- The layer of each text (Advanced tab).
    Specs.AddRow("unit.text.advanced." .. kind .. "textlayer", function(env)
        local unit, UP = env.unit, M.UnitPage
        return { kind = "slider", reason = TextReason(unit, cfg), enabled = function() return ShowOn(unit, cfg) end,
            row = { "slider", "control", cfg.layerDefault, { cfg.layerLabel, 1, 30, 1, 260 },
                get = function() return UP.ReadNumber(unit, cfg.layerKey, cfg.layerDefault) end,
                write = { call = UP.SetNumber, args = { cfg.layerReason, TextFlags() } }, --[[schema setter: UnitText.18]]
                meta = Meta(env.ctx, unit, "text.advanced." .. cfg.layerKey, cfg.layerKey), roundStep = true, scope = unit,
                tip = Specs.Tip(cfg.layerLabel,
                    "Higher numbers draw this text in front. Portrait, aura and status icon layers use the same 1-30 scale; "
                        .. "set it above whatever covers the text.") } }
    end)
end

-- HP and power: slots, delimiter, reverse order, decimals and short numbers.
local function SlotMeta(ctx, unit, kind, field)
    local meta = M.UnitPage.ReviewedMeta(ctx, "text." .. kind .. ".slot." .. field, "setting", "dynamic",
        "This control targets the HP or power text slot selected in the slot editor.")
    meta.setting = Schema.TextSlots(unit, kind, field)
    return meta
end
-- The page's meta of these controls names no single saved key (the slot rows act on the slot picked in the editor, the
-- portrait switch on one enum), so the generators keep the page's projection; menu_spec_records.lua skips a decl.spec row.
local function PageProjected(decl)
    decl.spec = function(ctx) return Schema.UnitSpec(ctx, decl.row, decl.kind) end
    return decl
end
local function ReadSlot(unit, cfg, slot)
    local UP = M.UnitPage
    local value = UP.ReadText(unit, slot.key, nil)
    if value == nil or value == "" then value = UP.ReadText(unit, cfg.legacyKey, slot.default) end
    return value or slot.default
end
for kind, cfg in pairs(KINDS) do
    local hasAbsorb = cfg.absorbIconKey ~= nil
    local prefix = "unit.text." .. kind .. ".slot."
    local function Env(env)
        local slot = Slots(kind)[env.setting.textSlot or "center"]
        local unit = env.unit
        local function Mode() return ReadSlot(unit, cfg, slot) end
        return unit, slot, Mode, function() return ShowOn(unit, cfg) end
    end
    Specs.AddRow(prefix .. "mode", function(env)
        local unit, slot, Mode, On = Env(env)
        local UP, Shared = M.UnitPage, M.UnitSectionsShared
        local modes = kind == "power" and { unpack(UP.POWER_MODES) } or Shared.HealthBaseModeValues(UP.HP_MODES)
        modes[#modes + 1] = { value = "CUSTOMTEXT", text = "Custom Text" }
        local custom = slot.key .. "Custom"
        local function ConvertMode(value)
            local mode, oldMode = value or "NONE", Mode()
            if hasAbsorb and Shared.HealthModeHasAbsorb(oldMode) and Shared.HealthModeSupportsAbsorb(mode) then
                mode = Shared.HealthModeWithAbsorb(mode, true)
            end
            return mode
        end
        return PageProjected({ kind = "dropdown", values = modes, dependents = true, reason = TextReason(unit, cfg), enabled = On,
            beforeBind = Relabel(env.setting, cfg.valueLabel, Specs.TextFormat(unit, kind == "power", slot.hidePercentKey)),
            readLabel = function() return UP.ReadText(unit, custom, "") end,
            writeLabel = function(value) UP.SetText(unit, custom, value, slot.reason) end,
            previewChoice = hasAbsorb and function(conf, value) conf[slot.key] = ConvertMode(value) end or nil,
            row = { "dropdown", "mode", nil, { cfg.valueLabel, modes, 260 },
                get = function()
                    local mode = Mode()
                    return hasAbsorb and Shared.HealthBaseMode(mode) or mode
                end,
                write = { call = UP.SetText, selected = { get = function() return slot end, key = "key", reason = "reason" },
                    convert = ConvertMode }, --[[schema setter: K5.UnitText.Mode]]
                meta = SlotMeta(env.ctx, unit, kind, "mode"), scope = unit,
                tip = Specs.Tip(cfg.valueLabel, "What the slot picked in Text slots shows. None leaves the slot empty; choices with several "
                    .. "values are joined by the Delimiter.") } })
    end)
    Specs.AddRow(prefix .. "hide_percent", function(env)
        local unit, slot, Mode, On = Env(env)
        local UP = M.UnitPage
        return PageProjected({ kind = "toggle", dependents = true, reason = TextReason(unit, cfg), beforeBind = Relabel(env.setting, "Hide % sign"),
            value = { M.UnitEditorRows.SlotLabel(env.setting.textSlot, cfg.valueLabel), "Percent" },
            enabled = function() return On() and tostring(Mode() or ""):find("PERCENT", 1, true) ~= nil end,
            row = { "toggle", "hidePercent", nil, { "Hide % sign", 16, -216, 304 },
                get = function()
                    if not slot.hidePercentKey then return false end
                    local conf = UP.GetConf(unit)
                    if conf and conf[slot.hidePercentKey] ~= nil then return conf[slot.hidePercentKey] == true end
                    local g = UP.GetGeneral()
                    return g and g.hidePercentSymbol == true
                end,
                write = { call = UP.SetText, boolean = true,
                    selected = { get = function() return slot end, key = "hidePercentKey", reason = "hidePercentReason" } },
                --[[schema setter: K5.UnitText.HidePercent]]
                meta = SlotMeta(env.ctx, unit, kind, "hide_percent"), scope = unit,
                tip = Specs.Tip("Hide % sign",
                    "Shows the percent as a bare number (63 instead of 63%) in the slot picked in Text slots only. Available when that slot's value "
                    .. "includes a percent.", TIP_TOGGLE) } })
    end)
    Specs.AddRow(prefix .. "size", function(env)
        local unit, _, Mode, On = Env(env)
        local UP = M.UnitPage
        local sizeKey = M.TextSlotFontSizeKey(kind, env.setting.textSlot or "center")
        return PageProjected({ kind = "slider", reason = TextReason(unit, cfg), beforeBind = Relabel(env.setting, "Selected slot size"),
            value = { M.UnitEditorRows.SlotLabel(env.setting.textSlot, cfg.valueLabel), "Value" },
            enabled = function() return On() and Mode() ~= "NONE" end,
            row = { "slider", "slotSize", 10, { "Selected slot size", 6, 48, 1, 260 },
                get = function() return Specs.UnitSlotSize(unit, kind, sizeKey) end,
                customSetReason = "Resolves the currently selected record or text slot at input time.",
                write = { call = UP.SetNumber, args = { cfg.slotSizeReason, TextFlags() }, resolve = function() return unit .. "." .. sizeKey end },
                --[[schema setter: H4.UnitText.3]]
                meta = SlotMeta(env.ctx, unit, kind, "size"), roundStep = true, scope = unit,
                tip = Specs.Tip("Selected slot size",
                    "Font size of the slot picked in Text slots only. Slots you never resize keep the normal text size.") } })
    end)
    if hasAbsorb then
        Specs.AddRow(prefix .. "absorb", function(env)
            local unit, slot, Mode, On = Env(env)
            local UP, Shared = M.UnitPage, M.UnitSectionsShared
            local bars = M.GroupBarsParts
            local control, choices = bars.AbsorbChoices(UP.ReadText(unit, slot.absorbIconKey, nil))
            return PageProjected({ kind = control, values = choices, dependents = true, reason = TextReason(unit, cfg),
                beforeBind = Relabel(env.setting, "Absorb"),
                enabled = function() return On() and Shared.HealthModeSupportsAbsorb(Mode()) end,
                previewChoice = function(conf, value)
                    conf[slot.key] = Shared.HealthModeWithAbsorb(Mode(), value ~= "off")
                    if value ~= "off" then conf[slot.absorbIconKey] = bars.AbsorbValue(value) end
                end,
                row = { control, "absorb", nil, { "Absorb", choices, 304 },
                    get = function()
                        if not Shared.HealthModeHasAbsorb(Mode()) then return "off" end
                        return bars.AbsorbChoice(UP.ReadText(unit, slot.absorbIconKey, nil), UP.ReadText(unit, cfg.absorbIconKey, false))
                    end,
                    customSetReason = "Resolves the currently selected record or text slot at input time.",
                    set = function(v)
                        local mode = Shared.HealthModeWithAbsorb(Mode(), v ~= "off")
                        UP.SetText(unit, slot.key, mode, slot.reason)
                        if v ~= "off" then UP.SetText(unit, slot.absorbIconKey, bars.AbsorbValue(v), cfg.absorbIconReason) end
                    end,
                    meta = SlotMeta(env.ctx, unit, kind, "absorb"), scope = unit } })
        end)
    end
    Specs.AddRow("unit.text." .. kind .. ".separator", function(env)
        local unit, UP = env.unit, M.UnitPage
        local function Get()
            local fallback = kind == "power" and UP.ReadText(unit, "hpTextSeparator", "") or ""
            return M.TextDelimiterOption(UP.ReadText(unit, cfg.separatorKey, fallback))
        end
        return { kind = "dropdown", dependents = true, values = UP.SEPARATORS, reason = TextReason(unit, cfg),
            enabled = function() return ShowOn(unit, cfg) end,
            row = { "dropdown", "separator", nil, { "Delimiter", UP.SEPARATORS, 160 }, get = Get,
                write = { call = UP.SetText, fallback = "", args = { cfg.separatorReason } }, --[[schema setter: UnitText.14]]
                meta = Meta(env.ctx, unit, "text." .. kind .. ".separator", cfg.separatorKey), scope = unit,
                tip = Specs.Tip("Delimiter",
                    "Symbol placed between values that share one slot, like Current and Percent. Used by all slots of this text.") } }
    end)
    Specs.AddRow("unit.text." .. kind .. ".full_value_short", function(env)
        local unit, UP = env.unit, M.UnitPage
        return { kind = "toggle", reason = TextReason(unit, cfg), value = { "Text slots", "Current" }, enabled = function()
                if not ShowOn(unit, cfg) then return false end
                for _, slot in pairs(Slots(kind)) do
                    local mode = ReadSlot(unit, cfg, slot)
                    if mode ~= "NONE" and mode ~= "PERCENT" and not MSUF.UFText.IsLabel(mode) then return true end
                end
                return false
            end,
            row = { "toggle", "fullValueShort", nil, { "Short numbers", 16, -78, 150 },
                get = function()
                    local value = UP.GetConf(unit)[cfg.fullValueShortKey]
                    if value ~= nil then return value == true end
                    local general = UP.GetGeneral()
                    return not general or Specs.Flagged(general, "useShortNumbers", true)
                end,
                write = { call = UP.SetText, boolean = true, args = { cfg.fullValueShortReason } }, --[[schema setter: UnitText.17]]
                meta = Meta(env.ctx, unit, "text." .. kind .. ".full_value_short", cfg.fullValueShortKey), scope = unit,
                tip = kind == "hp" and Specs.Tip("Short numbers", "Abbreviates large HP numbers, absorb included, instead of printing the full value. " ..
                    "Available while a slot shows a number.", TIP_TOGGLE) or nil } }
    end)
    if hasAbsorb then
        for _, def in ipairs({
            { "reverse", "reverseKey", "reverseReason", "Reverse order",
                "Mirrors the HP text: left and right slots swap sides and multi-value choices flip, so Current / Percent " ..
                "becomes Percent / Current." },
            { "decimals", "decimalsKey", "decimalsReason", "Decimal percent",
                "Shows HP percent with one decimal (for example, 63.4 instead of 63) in every HP slot that shows a percent." },
        }) do
            local path, keyField, reasonField, label, help = def[1], def[2], def[3], def[4], def[5]
            Specs.AddRow("unit.text.hp." .. path, function(env)
                local unit, UP = env.unit, M.UnitPage
                return { kind = "toggle", dependents = true, reason = TextReason(unit, cfg),
                    value = path == "decimals" and { "Text slots", "Percent" } or nil, enabled = function()
                        if not ShowOn(unit, cfg) then return false end
                        if path ~= "decimals" then return true end
                        for _, slot in pairs(Slots(kind)) do
                            if ReadSlot(unit, cfg, slot):find("PERCENT", 1, true) then return true end
                        end
                        return false
                    end,
                    row = { "toggle", path, nil, { label, 150, -50, 150 },
                        get = function() return UP.ReadText(unit, cfg[keyField], false) == true end,
                        write = { call = UP.SetText, boolean = true, args = { cfg[reasonField] } }, --[[schema setter: UnitText.15, UnitText.16]]
                        meta = Meta(env.ctx, unit, "text.hp." .. path, cfg[keyField]), scope = unit,
                        tip = Specs.Tip(label, help, TIP_TOGGLE) } }
            end)
        end
    end
end

-- Status icons (7.0 page: Model/MSUF_Menu2_Model_UnitStatusSection.lua). One control id serves every indicator: a
-- status:<name> part runs each read, write and gate inside the editor's status scope (M.editorUnitStatus), which is
-- what CurrentStatusSpec answers; the page reads the same selection from its own indicator dropdown. The declaration
-- is the one the page's BindScalar builds, with the search label the page registers as its label.
local STATUS_FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_Text.lua"
local STATUS_PREVIEW = { preview = true }
local RAID_GROUP_STYLES, RefreshStatusIcons
local function StatusInvoke(env)
    local status = env.setting.status
    return status and M.UnitEditorRows.ScopedInvoker("editorUnitStatus", { unit = env.unit, value = status }) or nil
end
local function StatusOn(unit)
    local UP = M.UnitPage
    return UP.StatusEnabled(unit, UP.CurrentStatusSpec(unit))
end
local function StatusHas(unit, field)
    local UP = M.UnitPage
    local spec = UP.CurrentStatusSpec(unit)
    return spec ~= nil and spec[field] ~= nil and StatusOn(unit)
end
local function StatusIs(unit, value)
    local spec = M.UnitPage.CurrentStatusSpec(unit)
    return spec ~= nil and spec.value == value and StatusOn(unit)
end
local function RefreshRuntime(unit, requested)
    local UP = M.UnitPage
    UP.RefreshStatusRuntime(unit, UP.CurrentStatusSpec(unit), requested)
end
-- The page's BindScalar: a setting, or the family of every indicator's field the selected indicator picks from.
local function StatusScalar(ctx, unit, path, kind, d)
    local UP = M.UnitPage
    local setting, field, policy = d.setting, d.field, d.write
    if field then
        local keys = {}
        for _, entry in ipairs(UP.StatusValues(unit)) do
            local spec = UP.FindStatusSpec(unit, entry.value)
            if spec and spec[field] then keys[#keys + 1] = unit .. "." .. spec[field] end
        end
        local function Available()
            local selected = UP.CurrentStatusSpec(unit)
            return selected and selected[field] ~= nil
        end
        setting = Schema.Family(keys, function()
            local selected = UP.CurrentStatusSpec(unit)
            return selected and selected[field] and unit .. "." .. selected[field]
        end)
        policy.accept, policy.targetAvailable = Available, Available
    end
    local meta = UP.ControlMeta(ctx, path, "setting")
    local spec = { id = meta.controlId, kind = kind, labelKey = d.search, scope = unit, applyDomain = "unitStatus", meta = meta,
        setting = setting, get = d.get, write = policy, nativeMetadata = { d.native }, defaultSource = function() return d.fallback end }
    if kind == "slider" then spec.range = { d.args[2], d.args[3], 1 } end
    return spec
end
local function AddStatus(control, kind, make)
    local path = (control:gsub("^unit%.", ""))
    Specs.AddRow(control, function(env)
        local unit = env.unit
        local d = make(unit, M.UnitPage)
        if d.field == "show" and env.setting.status then d.search = env.setting.label end
        return { kind = kind, switch = d.switch, dependents = d.dependents, enabled = d.enabled, invoke = StatusInvoke(env),
            beforeBind = env.setting.status and Relabel(env.setting, d.args[1]) or nil,
            row = { kind, path, d.fallback, d.args, tip = d.tip },
            spec = function(ctx) return StatusScalar(ctx, unit, path, kind, d) end }
    end)
end

-- The click asks for the status domains once: the write carries them and the refresh after it only runs the runtime.
local function SetStatusShown(unit, key, value, reason)
    local UP = M.UnitPage
    local spec = UP.CurrentStatusSpec(unit)
    local opts = { preview = true, text = true, fonts = spec and spec.value == "level" }
    UP.SetBool(unit, key, value, reason, opts, function() return UP.StatusEnabled(unit, spec) end)
end

-- The selected indicator: its switch, anchor, symbol, custom icon and layer.
AddStatus("unit.status.selected.enabled", "toggle", function(unit, UP)
    return { switch = true, args = { "Enabled", 0, -24, 0, "HIDDEN" }, search = "Status indicator enabled",
        get = function() return UP.StatusEnabled(unit, UP.CurrentStatusSpec(unit)) end,
        field = "show", write = { call = SetStatusShown, args = { "MSUF2_STATUS_ENABLED" }, after = function() RefreshRuntime(unit, true) end }
            --[[schema setter: J5.UnitStatus.Enabled]] }
end)
local function StatusChoice(control, label, search, specField, default, reason, values, enabled)
    AddStatus(control, "dropdown", function(unit, UP)
        local function Default(spec) return type(default) == "function" and default(spec) or default end
        return { enabled = enabled and function() return enabled(unit) end or nil,
            args = { label, values(unit, UP), 260 }, search = search, field = specField,
            get = function()
                local spec = UP.CurrentStatusSpec(unit)
                local key = spec and spec[specField]
                local legacyKey = specField == "anchor" and spec and spec.legacyAnchor or nil
                return key and UP.ReadStatusString(unit, key, Default(spec), legacyKey) or Default(spec)
            end,
            write = { call = UP.SetString, args = { reason, STATUS_PREVIEW },
                convert = function(value) return value or Default(UP.CurrentStatusSpec(unit)) end,
                after = function() RefreshRuntime(unit) end }
                --[[schema setter: J5.UnitStatus.Choice]] }
    end)
end
local function AnchorValues(unit, UP)
    return function()
        local spec = UP.CurrentStatusSpec(unit)
        local values = (spec and spec.anchors) or UP.STATUS_ANCHORS
        if spec and UP.ReadBool(unit, "showName", true) == false then return M.UnitSectionsShared.DisabledNameAnchorValues(values) end
        return values
    end
end
StatusChoice("unit.status.selected.anchor", "Anchor", "Status indicator anchor", "anchor",
    function(spec) return (spec and spec.defaultAnchor) or "TOPLEFT" end, "MSUF2_STATUS_ANCHOR", AnchorValues,
    function(unit) return StatusOn(unit) end)
StatusChoice("unit.status.selected.symbol", "Symbol", "Status indicator symbol", "symbol", "DEFAULT", "MSUF2_STATUS_SYMBOL",
    function(unit, UP) return function() local spec = UP.CurrentStatusSpec(unit) return (spec and spec.symbols) or UP.DEFAULT_SYMBOLS end end,
    function(unit) return StatusHas(unit, "symbol") end)
StatusChoice("unit.status.selected.customicon", "Custom icon", "Specific icon override", "customIcon", "", "MSUF2_STATUS_CUSTOM_ICON",
    function(unit, UP)
        return function() return UP.StatusIconAssetValues(UP.StatusPreviewEntries(UP.CurrentStatusSpec(unit))) end
    end, function(unit) return StatusHas(unit, "customIcon") end)

-- Layer (and the pet XP bar width) share the page's placement slider.
local function StatusPlacement(control, label, search, low, high, specKey, defaultKey, fallback, reason, normalize, field)
    AddStatus(control, "slider", function(unit, UP)
        return { enabled = function() return field and StatusHas(unit, field) or StatusOn(unit) end,
            args = { label, low, high, 1, 300 }, search = search, field = specKey, fallback = fallback, native = { step = 1, roundStep = true },
            get = function()
                local spec = UP.CurrentStatusSpec(unit)
                if not spec then return fallback end
                local legacyKey = specKey == "x" and spec.legacyX or specKey == "y" and spec.legacyY or specKey == "layer" and spec.legacyLayer or nil
                local value = UP.ReadStatusNumber(unit, spec[specKey], spec[defaultKey], legacyKey)
                return normalize and normalize(value, spec) or value
            end,
            write = { call = UP.SetNumber, args = { reason, STATUS_PREVIEW },
                convert = normalize and function(value) return normalize(value, UP.CurrentStatusSpec(unit)) end or nil,
                after = function() RefreshRuntime(unit) end }
                --[[schema setter: J5.UnitStatus.Placement]] }
    end)
end
StatusPlacement("unit.status.placement.msuf2_status_layer", "Layer", "Status indicator layer", 1, 30, "layer", "defaultLayer", 7,
    "MSUF2_STATUS_LAYER", function(value, spec) return M.UnitPage.ClampStatusLayer(value, spec and spec.defaultLayer) end)
StatusPlacement("unit.status.placement.msuf2_pet_xp_width", "Bar width", "Pet XP bar width", 8, 400, "width", "defaultWidth", 80,
    "MSUF2_PET_XP_WIDTH", nil, "width")

-- The raid group name style, the test mode switch and the options that belong to one indicator.
AddStatus("unit.status.raid_group.style", "dropdown", function(unit, UP)
    RAID_GROUP_STYLES = RAID_GROUP_STYLES or M.ValueTextList("PAREN", "(2)", "BRACKET", "[2]", "NONE", "2")
    return { values = RAID_GROUP_STYLES, args = { "Style", RAID_GROUP_STYLES, 180 }, search = "Raid group style", setting = unit .. ".raidGroupNameStyle",
        enabled = function()
            local spec = UP.CurrentStatusSpec(unit)
            return spec ~= nil and spec.inlineName == true and StatusOn(unit)
        end,
        get = function() return UP.ReadStatusString(unit, "raidGroupNameStyle", "PAREN") end,
        write = { call = UP.SetString, args = { "MSUF2_RAID_GROUP_NAME_STYLE", { preview = true, text = true } },
            convert = function(value) return (value == "BRACKET" or value == "NONE") and value or "PAREN" end,
            after = function() RefreshRuntime(unit) end }
            --[[schema setter: J5.UnitStatus.RaidGroup]] }
end)
local function StatusTest(control, reason, search, enabled)
    AddStatus(control, "toggle", function(unit, UP)
        return { args = { "Preview status icons", 0, 0, 0 }, search = search, setting = unit .. ".stateIconsTestMode",
            enabled = enabled and function()
                local spec = UP.CurrentStatusSpec(unit)
                return spec ~= nil and spec.statusRuntime == true and StatusOn(unit)
            end or nil,
            get = function() return UP.ReadBool(unit, "stateIconsTestMode", UP.ReadGeneralBool("stateIconsTestMode", false)) end,
            write = { call = UP.SetBool, args = { reason, STATUS_PREVIEW },
                after = function()
                    RefreshStatusIcons = RefreshStatusIcons or MSUF.Require("MSUF_RequestStatusIconsRefreshForCurrent", STATUS_FILE)
                    RefreshStatusIcons(unit, reason)
                end }
                --[[schema setter: J5.UnitStatus.TestMode]] }
    end)
end
StatusTest("unit.status.preview.msuf2_status_test", "MSUF2_STATUS_TEST", "Preview status icons", false)
StatusTest("unit.status.preview.msuf2_status_adv_test", "MSUF2_STATUS_ADV_TEST", "Preview status icons (advanced)", true)
-- The one style switch of every status icon (a general setting; All frames lists it through the arena page).
AddStatus("unit.status.midnight_style", "toggle", function(_, UP)
    return { args = { "Use Midnight Style", 0, 0, 0 }, search = "Status indicator style", setting = "general.statusIconsUseMidnightStyle",
        get = function() return UP.ReadGeneralBool("statusIconsUseMidnightStyle", false) end,
        write = { call = UP.SetGeneralBool, keyOnly = true, args = { "MSUF2_STATUS_STYLE", { preview = true, applyAll = false, notify = false } },
            after = function()
                RefreshStatusIcons = RefreshStatusIcons or MSUF.Require("MSUF_RequestStatusIconsRefreshForCurrent", STATUS_FILE)
                RefreshStatusIcons()
            end }
            --[[schema setter: J5.UnitStatus.Midnight]] }
end)

-- label, help, key, default, reason, indicator, search label; get overrides the plain read.
local function StatusOption(control, label, help, key, reason, indicator, search, get, default)
    AddStatus(control, "toggle", function(unit, UP)
        return { args = { label, 16, 0, 0 }, search = search, setting = unit .. "." .. key, enabled = function() return StatusIs(unit, indicator) end,
            tip = Specs.Tip(label, help),
            get = get and function() return get(unit, UP) end or function() return UP.ReadStatusBool(unit, key, default) end,
            write = { call = UP.SetBool, args = { reason, STATUS_PREVIEW }, after = function() RefreshRuntime(unit) end }
                --[[schema setter: J5.UnitStatus.Option]] }
    end)
end
StatusOption("unit.status.level.difficulty_color", "Color by level difficulty",
    "Red far above your level, white at your level, gray when trivial. Turn off to use the status text color instead.",
    "levelIndicatorDifficultyColor", "MSUF2_STATUS_LEVEL_DIFFICULTY_COLOR", "level", "Level Difficulty Colors")
StatusOption("unit.status.level.forever_badge", "Round level badge",
    "Centers the level on a dark round medallion with a gold rim on every supported WoW version.",
    "levelIndicatorForeverBadge", "MSUF2_STATUS_LEVEL_FOREVER_BADGE", "level", "Round Level Badge", nil, false)
StatusOption("unit.status.threat.color_curve", "Color by threat",
    "Green at low threat, yellow at half, pink at 100% when you have aggro. Turn off to use the status text color instead.",
    "threatIndicatorColorCurve", "MSUF2_STATUS_THREAT_COLOR_CURVE", "statusThreat", "Threat % Colors")
StatusOption("unit.status.threat.background", "Background",
    "A dark plate behind the number keeps it readable on any bar color, red enemy bars included.",
    "threatIndicatorBackground", "MSUF2_STATUS_THREAT_BACKGROUND", "statusThreat", "Threat % Background", nil, true)
StatusOption("unit.status.pvp.open_world_faction", "Faction Symbol Without PvP Flag", "Show the faction symbol for unflagged players in the open world.",
    "pvpIndicatorShowOpenWorldFaction", "MSUF2_STATUS_PVP_OPEN_WORLD_FACTION", "statusPvp", "Faction Symbol Without PvP Flag",
    function(unit, UP) return UP.GetConf(unit).pvpIndicatorShowOpenWorldFaction == true end)
StatusOption("unit.status.pvp.countdown", "Show PvP countdown", "Show the remaining time next to your PvP flag.",
    "pvpIndicatorCountdownEnabled", "MSUF2_STATUS_PVP_COUNTDOWN", "statusPvp", "Show PvP countdown", nil, true)

-- Reset selected: clears the selected indicator's saved placement, look and options in one undo step.
Specs.AddRow("unit.status.selected.reset", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "button", dependents = true, invoke = StatusInvoke(env), row = { "button", "status.selected.reset", nil, { "Reset selected" } },
        spec = function(ctx)
            local meta = UP.ControlMeta(ctx, "status.selected.reset", "action")
            return { id = meta.controlId, kind = "button", labelKey = "Reset selected status indicator", scope = unit, applyDomain = "unitStatus",
                actionKey = "reset_unit_status_indicator" }
        end,
        action = function()
            local spec = UP.CurrentStatusSpec(unit)
            if not spec then return end
            M.RunWithHistory("Reset: " .. tostring(spec.text or spec.value or "Status icon"), "status:reset:" .. tostring(unit) .. ":"
                .. tostring(spec.value), function()
                UP.ClearStatusSettings(unit, spec)
                UP.RefreshStatusRuntime(unit, spec)
            end)
        end }
end)
-- The size is a field of the preview (geometry is edited there); the page's row is a hidden preview button, so the row
-- is a tool that selects the field of the part's indicator.
Specs.AddRow("unit.status.selected.size", function() return { kind = "tool", open = Specs.OpenPreviewField } end)

-- Inline Text (7.0: the Target page's Inline Text card): the Target of Target name on the Target frame's name line, saved on the
-- Target of Target record; Target of Target lists the rows in its Text settings part. The colour and separator wait for the switch,
-- the custom text also for the Custom separator choice; the switch and the choice repaint those gates. They set what the Target
-- frame shows, so they wait for the Target frame, not for Target of Target's own (decl.frame): Target of Target off leaves them
-- live, Target off greys them and a click leads to the Target switch.
local Inline = { CUSTOM = "__CUSTOM__", CUSTOM_MAX = 5, COLORS = M.KeySet("AUTO", "TOT_NAME", "TARGET_NAME", "NPC", "DEFAULT"),
    ApplyService = MSUF.Require("MSUF_Menu2_ApplyService", STATUS_FILE) }
-- The separator choices (the shared delimiters, then Custom) and the tokens they save. Built on first use: the unit page model
-- loads after the specs.
function Inline.Separators()
    if Inline.separators then return Inline.separators end
    local separators, options, values = M.UnitPage.SEPARATORS, {}, {}
    for i = 1, #separators do
        local item = separators[i]
        local value = item and item.value
        options[#options + 1] = item
        if value ~= nil then values[value == "" and " " or value] = true end
    end
    options[#options + 1] = { value = Inline.CUSTOM, text = "Custom" }
    Inline.separators = { options = options, values = values }
    return Inline.separators
end
function Inline.CustomText(value) return M.CleanToTInlineCustomSeparator(value, Inline.CUSTOM_MAX) end
function Inline.SeparatorValue(conf)
    local token = conf and conf.totInlineSeparator
    if token == Inline.CUSTOM then return Inline.CUSTOM end
    if type(token) == "string" and token ~= "" then return Inline.Separators().values[token] and (token == " " and "" or token)
        or Inline.CUSTOM end
    return "|"
end
-- The stored colour choice, also while NPC colours are off (the option is then disabled, so NPC cannot be newly picked): the
-- runtime, the colour picker and the preview keep using it, and the row never rewrites it.
function Inline.NormalizeColor(value)
    value = tostring(value or "")
    if Inline.COLORS[value] then return value end
    return "AUTO"
end
function Inline.NPCColorAvailable()
    local db = M.EnsureDB()
    local gen = db and db.general
    local wantNpc = gen and gen.npcNameRed
    local conf = M.UnitPage.GetConf("targettarget")
    if conf and MSUF.UF.FontKeyOwned(conf, "npcNameRed") and conf.npcNameRed ~= nil then wantNpc = conf.npcNameRed end
    if wantNpc ~= true then return false end
    if not gen then return false end
    if gen.npcColorMode ~= "type" then return false end
    if gen.npcTypeColorText == false then return false end
    if gen.npcTypeToT == false then return false end
    return true
end
function Inline.ColorOptions()
    local npcAvailable = Inline.NPCColorAvailable()
    return {
        { value = "AUTO", text = "Auto" },
        { value = "TOT_NAME", text = "Target of target name color" },
        { value = "TARGET_NAME", text = "Target name color" },
        { value = "NPC", text = "NPC / type color", disabled = not npcAvailable },
        { value = "DEFAULT", text = "Default font color" },
    }
end
-- The writes of a unit's part: each requests the Target and the Target of Target text; a colour or separator change
-- applies the Target of Target at once.
function Inline.Applier()
    local applyFlags = { text = true, preview = true, history = false }
    return function(reason, forceToT)
        M.RequestUnitDomains("target", reason, applyFlags)
        if M.RequestUnitDomains("targettarget", reason, applyFlags) ~= false and forceToT then Inline.ApplyService.Flush() end
    end
end
-- The four rows of a unit's part, one builder each; the other rows' hovers name the switch and the separator by label.
Inline.SHOW_LABEL, Inline.SEPARATOR_LABEL = "Show Target of Target text inline", "Inline separator"
function Inline.Show(ctx, unit)
    local GetConf, ApplyToTInline = M.UnitPage.GetConf, Inline.Applier()
    return { "flowToggle", "showToTInTargetName", false, { Inline.SHOW_LABEL },
        get = function() return GetConf("targettarget").showToTInTargetName == true end,
        write = { source = function() return GetConf("targettarget") end, boolean = true,
            after = function() ApplyToTInline("MSUF2_TOT_INLINE") end }, --[[schema setter: UnitSections.12]]
        meta = M.UnitPage.SettingMeta(ctx, "inline_text.show_target_of_target", "targettarget", "showToTInTargetName"), scope = unit,
    }
end
function Inline.Color(ctx, unit, rightW)
    local GetConf, ApplyToTInline = M.UnitPage.GetConf, Inline.Applier()
    return { "dropdown", "totInlineColorMode", "AUTO", { "Inline color", Inline.ColorOptions, rightW },
        get = function() return Inline.NormalizeColor(GetConf("targettarget").totInlineColorMode) end,
        customSetReason = "Applies the inline-name color mode and refreshes its dependent target text.",
        set = function(value)
            GetConf("targettarget").totInlineColorMode = Inline.NormalizeColor(value)
            ApplyToTInline("MSUF2_TOT_INLINE_COLOR", true)
        end,
        meta = M.UnitPage.SettingMeta(ctx, "inline_text.color", "targettarget", "totInlineColorMode"), scope = unit,
    }
end
function Inline.Separator(ctx, unit)
    local GetConf, ApplyToTInline, CUSTOM = M.UnitPage.GetConf, Inline.Applier(), Inline.CUSTOM
    return { "dropdown", "totInlineSeparator", "|", { Inline.SEPARATOR_LABEL, Inline.Separators().options, 170 },
        get = function() return Inline.SeparatorValue(GetConf("targettarget")) end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        companionWrites = { "targettarget.totInlineCustomSeparator" },
        set = function(v)
            local conf = GetConf("targettarget")
            if v == CUSTOM then
                conf.totInlineSeparator = CUSTOM
                conf.totInlineCustomSeparator = Inline.CustomText(conf.totInlineCustomSeparator)
            else
                conf.totInlineSeparator = (v ~= nil and tostring(v) ~= "") and tostring(v) or " "
            end
            ApplyToTInline("MSUF2_TOT_INLINE_SEPARATOR", true)
        end,
        meta = M.UnitPage.SettingMeta(ctx, "inline_text.separator", "targettarget", "totInlineSeparator"), scope = unit,
    }
end
function Inline.Custom(ctx, unit, rightW)
    local GetConf, ApplyToTInline, CUSTOM, CustomText = M.UnitPage.GetConf, Inline.Applier(), Inline.CUSTOM, Inline.CustomText
    local separators = Inline.Separators()
    return { "textinput", "totInlineCustomSeparator", "", { "Custom separator", rightW },
        beforeBind = function(widget)
            if widget.SetMaxLetters then widget:SetMaxLetters(Inline.CUSTOM_MAX) end
        end,
        get = function()
            local conf = GetConf("targettarget")
            local token = conf and conf.totInlineSeparator
            if token ~= CUSTOM and type(token) == "string" and token ~= ""
                and not separators.values[token] then return CustomText(token) end
            return CustomText(conf and conf.totInlineCustomSeparator)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        companionWrites = { "targettarget.totInlineSeparator" },
        set = function(v)
            local conf = GetConf("targettarget")
            local token = conf and conf.totInlineSeparator
            local isCustom = token == CUSTOM
                or (type(token) == "string" and token ~= "" and not separators.values[token])
            conf.totInlineCustomSeparator = CustomText(v)
            if isCustom then
                conf.totInlineSeparator = CUSTOM
                ApplyToTInline("MSUF2_TOT_INLINE_CUSTOM_SEPARATOR", true)
            end
        end,
        commitOnBlur = true,
        meta = M.UnitPage.SettingMeta(ctx, "inline_text.custom_separator", "targettarget", "totInlineCustomSeparator"), scope = unit,
    }
end
-- The gates: the switch, and whether the Custom separator is chosen.
function Inline.State()
    local conf = M.UnitPage.GetConf("targettarget")
    return conf.showToTInTargetName == true, Inline.SeparatorValue(conf) == Inline.CUSTOM
end
local INLINE_ROWS = { show_target_of_target = { "Show", "toggle" }, color = { "Color", "dropdown" },
    separator = { "Separator", "dropdown" }, custom_separator = { "Custom", "textinput" } }
for control, info in pairs(INLINE_ROWS) do
    local name, kind = info[1], info[2]
    Specs.AddRow("unit.inline_text." .. control, function(env)
        local row = Inline[name](env.ctx, env.unit, env.width)
        local decl = { kind = kind, row = row, beforeBind = row.beforeBind, dependents = name == "Show" or name == "Separator" or nil,
            frame = env.unit, values = kind == "dropdown" and row[4][2] or nil }
        if name ~= "Show" then
            local function InlineOn() return (Inline.State()) end
            decl.reason = M.Widgets.TurnOnReason(Inline.SHOW_LABEL, InlineOn)
            decl.value = name == "Custom" and { Inline.SEPARATOR_LABEL, "Custom" } or nil
            decl.enabled = name ~= "Custom" and InlineOn or function()
                local _, custom = Inline.State()
                return InlineOn() and custom
            end
        end
        return decl
    end)
end

-- Portrait (7.0 page: Pages/MSUF_Menu2_UnitVisual_Portrait.lua). Each row is the stored-setting row the page's
-- PortraitRow builds; the gate is the one the page's gate group ends on for that control (the last group that names
-- it wins), minus the page's own refresh callback (a row that feeds another row's gate refreshes the editor instead).
local PORTRAIT_LISTS
local function PortraitLists()
    if PORTRAIT_LISTS then return PORTRAIT_LISTS end
    local VT = M.ValueTextList
    local lists = M.UnitSectionsShared.PortraitPlacementValues()
    lists.dragonLayer = VT("BACKGROUND", "Background", "BORDER", "Border", "ARTWORK", "Artwork", "OVERLAY", "Overlay")
    lists.sizeModes = VT("UNIFORM", "Uniform", "SEPARATE", "Width & height")
    lists.bgColorModes = VT("CUSTOM", "Custom color", "CLASS", "Class color", "REACTION", "Reaction color")
    lists.directions = VT("TOPLEFT", "Top left", "TOPRIGHT", "Top right", "BOTTOMLEFT", "Bottom left", "BOTTOMRIGHT", "Bottom right", "AUTO", "Auto")
    lists.sides = VT("LEFT", "Left", "RIGHT", "Right")
    PORTRAIT_LISTS = lists
    return lists
end
local function ClassStyleValues()
    local PM = MSUF.PortraitMedia
    local options = (PM and PM.GetPackOptions and PM.GetPackOptions()) or { { value = "BLIZZARD", text = "Blizzard Class Icon" } }
    local values = {}
    for i = 1, #options do
        local item = options[i]
        values[#values + 1] = { value = item.value or item.key, text = item.text or item.label or item.value or item.key }
    end
    return values
end
local function PActive(unit) return M.UnitPage.NormalizePortrait(unit) ~= "OFF" end
local function PConf(unit) return M.UnitPage.GetConf(unit) end
local function PBlizzard(conf) return (conf.portraitShape or "SQUARE") == "BLIZZARD" end
local function PFillsBar(conf) return (conf.portraitPlacement or "ATTACHED") == "OVERLAY" and (conf.portraitOverlayAlign or "LEFT") == "FULL" end
local function PSeparate(conf) return M.UnitPage.PortraitSeparate(conf) end
local function PBordered(conf) return (conf.portraitBorderStyle or "NONE") ~= "NONE" end
local function PDragon(conf)
    return conf.portraitDragonArtwork == true or (PBlizzard(conf) and conf.portraitBlizzardElite == true)
end
local GATE = {
    active = function(unit) return PActive(unit) end,
    side = function(unit) return PActive(unit) and PConf(unit).portraitPlacement ~= "OVERLAY" end,
    detached = function(unit) return PActive(unit) and PConf(unit).portraitPlacement == "DETACHED" end,
    overlay = function(unit) return PActive(unit) and PConf(unit).portraitPlacement == "OVERLAY" end,
    sizeMode = function(unit) return PActive(unit) and not PFillsBar(PConf(unit)) end,
    uniform = function(unit) local c = PConf(unit) return PActive(unit) and not PFillsBar(c) and not PSeparate(c) end,
    separate = function(unit) local c = PConf(unit) return PActive(unit) and not PFillsBar(c) and PSeparate(c) end,
    image = function(unit) return PActive(unit) and (PConf(unit).portraitRender or "2D") ~= "CLASS" end,
    model = function(unit) return PActive(unit) and PConf(unit).portraitRender == "3D" end,
    classRender = function(unit) return PActive(unit) and (PConf(unit).portraitRender or "2D") == "CLASS" end,
    background = function(unit) return PActive(unit) and PConf(unit).portraitBgEnabled == true end,
    square = function(unit) return PActive(unit) and (PConf(unit).portraitShape or "SQUARE") == "SQUARE" end,
    dragon = function(unit) return PActive(unit) and PDragon(PConf(unit)) end,
    dragonInstances = function(unit)
        local c = PConf(unit)
        return PActive(unit) and PBlizzard(c) and c.portraitBlizzardElite == true and c.portraitDragonArtwork ~= true
    end,
    blizzard = function(unit) return PActive(unit) and PBlizzard(PConf(unit)) end,
    ownBorder = function(unit) return PActive(unit) and not PBlizzard(PConf(unit)) end,
    softEdge = function(unit) local c = PConf(unit) return PActive(unit) and not PBlizzard(c) and (c.portraitBorderStyle or "NONE") == "NONE" end,
    border = function(unit) local c = PConf(unit) return PActive(unit) and PBordered(c) and not PBlizzard(c) end,
    relief = function(unit)
        local c = PConf(unit)
        return PActive(unit) and PBordered(c) and (c.portraitBorderArt or "FLAT") == "RELIEF" and not PBlizzard(c)
    end,
    fill = function(unit)
        local c = PConf(unit)
        return PActive(unit) and PBordered(c) and (c.portraitShape or "SQUARE") == "SQUARE" and (c.portraitBorderArt or "FLAT") ~= "RELIEF"
    end,
}
local TIP_DRAW_ORDER = "Places the dragon in front of or behind the art on the frame it shares: the portrait image at level 0, the gold ring at level 1. " ..
    "From level 2 on the dragon has a frame of its own above the ring."
-- key, kind, default, label, list name (or function) / { low, high, step }, apply reason, gate, then the row's options.
local PORTRAIT_ROWS = {
    { "portraitRender", "dropdown", "2D", "Render", "RENDER", "MSUF2_PORTRAIT_RENDER", "active", dependents = true, threeD = true },
    { "portraitClickable", "toggle", false, "Clickable portrait", nil, "MSUF2_PORTRAIT_CLICKABLE", "active" },
    { "portraitShape", "dropdown", "SQUARE", "Shape", "SHAPES", "MSUF2_PORTRAIT_SHAPE", "active", dependents = true },
    { "portraitBlizzardElite", "toggle", false, "Elite and rare dragon", nil, "MSUF2_PORTRAIT_BLIZZARD_ELITE", "blizzard", dependents = true },
    { "portraitBlizzardCorner", "toggle", false, "Gold corner connector", nil, "MSUF2_PORTRAIT_BLIZZARD_CORNER", "blizzard", dependents = true },
    { "portraitSizeOverride", "slider", 0, "Size override", { 0, 128, 1 }, "MSUF2_PORTRAIT_SIZE", "uniform" },
    { "portraitWidth", "slider", 0, "Width override", { 0, 256, 1 }, "MSUF2_PORTRAIT_WIDTH", "separate" },
    { "portraitHeight", "slider", 0, "Height override", { 0, 256, 1 }, "MSUF2_PORTRAIT_HEIGHT", "separate" },
    { "portraitZoom", "slider", 100, "Portrait zoom", { 100, 300, 1 }, "MSUF2_PORTRAIT_ZOOM", "image" },
    { "portraitPanX", "slider", 0, "Zoom center X", { -100, 100, 1 }, "MSUF2_PORTRAIT_PAN_X", "image" },
    { "portraitPanY", "slider", 0, "Zoom center Y", { -100, 100, 1 }, "MSUF2_PORTRAIT_PAN_Y", "image" },
    { "portraitModelRotation", "slider", 0, "3D rotation", { -180, 180, 1 }, "MSUF2_PORTRAIT_MODEL_ROTATION", "model" },
    { "portraitPlacement", "dropdown", "ATTACHED", "Placement", "modes", "MSUF2_PORTRAIT_PLACEMENT", "active", dependents = true },
    { "portraitDetachedPoint", "dropdown", "RIGHT", "Portrait anchor point", "points", "MSUF2_PORTRAIT_DETACHED_POINT", "detached" },
    { "portraitDetachedTo", "dropdown", "LEFT", "Attach to frame point", "points", "MSUF2_PORTRAIT_DETACHED_TO", "detached" },
    { "portraitOverlayAlign", "dropdown", "LEFT", "Overlay alignment", "overlay", "MSUF2_PORTRAIT_OVERLAY_ALIGN", "overlay", dependents = true,
        value = { "Placement", "Overlay on bar" } },
    { "portraitLevelOffset", "slider", 7, "Layer (1-30)", { 0, 30, 1 }, "MSUF2_PORTRAIT_LEVEL", "active" },
    { "portraitAlpha", "slider", 100, "Portrait opacity", { 0, 100, 1 }, "MSUF2_PORTRAIT_ALPHA", "active" },
    { "portraitClassStyle", "dropdown", "BLIZZARD", "Class portrait style", ClassStyleValues, "MSUF2_PORTRAIT_CLASS_STYLE", "classRender",
        normalize = function(value) return M.NormalizePortraitClassStyle(value) end, value = { "Render", "Class portrait" } },
    { "portraitBorderStyle", "dropdown", "NONE", "Border", "BORDERS", "MSUF2_PORTRAIT_BORDER", "ownBorder", dependents = true },
    { "portraitEdgeSoftness", "slider", 0, "Portrait edge softness", { 0, 30, 2 }, "MSUF2_PORTRAIT_EDGE_SOFTNESS", "softEdge" },
    { "portraitBorderArt", "dropdown", "FLAT", "Border art", "borderArt", "MSUF2_PORTRAIT_BORDER_ART", "border", dependents = true },
    { "portraitBorderDirection", "dropdown", "UP", "Border direction", "borderDirection", "MSUF2_PORTRAIT_BORDER_DIRECTION", "relief" },
    { "portraitBorderThickness", "slider", 2, "Border thickness", { 1, 12, 1 }, "MSUF2_PORTRAIT_BORDER_SIZE", "border" },
    { "portraitFillBorder", "toggle", false, "Fill border into frame gap", nil, "MSUF2_PORTRAIT_FILL_BORDER", "fill" },
    { "portraitBgEnabled", "toggle", false, "Portrait background", nil, "MSUF2_PORTRAIT_BG", "active", dependents = true },
    { "portraitBgColorMode", "dropdown", "CUSTOM", "Background color", "bgColorModes", "MSUF2_PORTRAIT_BG_COLOR_MODE", "background",
        normalize = function(value) return MSUF.UF.Shared.NormalizePortraitBgColorMode(value) end,
        tip = "Custom uses the Portrait Background Color. Class color tints players; NPCs keep the custom color." },
    { "portraitBgAlpha", "slider", 85, "Background opacity", { 0, 100, 1 }, "MSUF2_PORTRAIT_BG_ALPHA", "background",
        read = function(unit)
            local alpha = MSUF.UF.Shared.PortraitBgAlpha(PConf(unit).portraitBgAlpha, M.UnitPage.GetGeneral().portraitBgColorA)
            return math.floor(alpha * 100 + 0.5)
        end },
    { "portraitCastSpellIcon", "toggle", false, "Show cast spell icon in portrait", nil, "MSUF2_PORTRAIT_CAST_ICON", "active" },
    { "portraitFlip", "toggle", false, "Flip portrait left to right", nil, "MSUF2_PORTRAIT_FLIP", "active" },
    { "portraitInnerShadow", "slider", 0, "Inset shadow strength", { 0, 100, 1 }, "MSUF2_PORTRAIT_SHADOW", "square",
        tip = "Darkens the inner edges of square portraits." },
    { "portraitDragonArtwork", "toggle", false, "Always show dragon artwork", nil, "MSUF2_DRAGON_ARTWORK", "active", dependents = true,
        tip = "Always displays the gold dragon as decoration, independent of the unit's classification." },
    { "portraitDragonScale", "slider", 100, "Dragon size", { 25, 300, 1 }, "MSUF2_DRAGON_SCALE", "dragon" },
    { "portraitDragonX", "slider", 0, "Dragon horizontal shift", { -200, 200, 1 }, "MSUF2_DRAGON_X", "dragon" },
    { "portraitDragonY", "slider", 0, "Dragon vertical shift", { -200, 200, 1 }, "MSUF2_DRAGON_Y", "dragon" },
    { "portraitDragonLayer", "dropdown", "OVERLAY", "Dragon draw order", "dragonLayer", "MSUF2_DRAGON_LAYER", "dragon", tip = TIP_DRAW_ORDER },
    { "portraitDragonLevel", "slider", 1, "Dragon level above portrait", { 0, 30, 1 }, "MSUF2_DRAGON_LEVEL", "dragon" },
    { "portraitDragonFlip", "toggle", false, "Flip dragon left to right", nil, "MSUF2_DRAGON_FLIP", "dragon" },
    { "portraitDragonInInstances", "toggle", true, "Keep enemy dragons in instances", nil, "MSUF2_DRAGON_INSTANCES", "dragonInstances" },
}
-- Each portrait gate maps to the switch and choice chain its rows wait for (hover tooltip and clickable inline link).
local function PortraitReason(unit, gate)
    local W = M.Widgets
    local portrait = W.TurnOnReason("Portrait", function() return PActive(unit) end)
    if gate == "active" then return portrait end
    local c = function() return PConf(unit) end
    local blizzard = W.SetValueReason("Shape", "Blizzard ring", function() return not PActive(unit) or PBlizzard(c()) end)
    local ownBorder = W.SetValueReason("Shape", "Not Blizzard ring", function() return not PActive(unit) or not PBlizzard(c()) end)
    local square = W.SetValueReason("Shape", "Square", function() return not PActive(unit) or (c().portraitShape or "SQUARE") == "SQUARE" end)
    local bordered = W.SetValueReason("Border", nil, function() return not PActive(unit) or PBordered(c()) end)
    local notFull = W.SetValueReason("Overlay alignment", "Not Fill bar", function() return not PActive(unit) or not PFillsBar(c()) end)
    local map = {
        side = { portrait, W.SetValueReason("Placement", "Attached to bar", function() return GATE.side(unit) end) },
        detached = { portrait, W.SetValueReason("Placement", "Detached", function() return GATE.detached(unit) end) },
        overlay = { portrait, W.SetValueReason("Placement", "Overlay on bar", function() return GATE.overlay(unit) end) },
        sizeMode = { portrait, notFull },
        uniform = { portrait, notFull, W.SetValueReason("Size mode", "Uniform",
            function() return not PActive(unit) or PFillsBar(c()) or not PSeparate(c()) end) },
        separate = { portrait, notFull, W.SetValueReason("Size mode", "Width & height",
            function() return not PActive(unit) or PFillsBar(c()) or PSeparate(c()) end) },
        image = { portrait, W.SetValueReason("Render", "2D or 3D portrait", function() return GATE.image(unit) end) },
        model = { portrait, W.SetValueReason("Render", "3D portrait", function() return GATE.model(unit) end) },
        classRender = { portrait, W.SetValueReason("Render", "Class portrait", function() return GATE.classRender(unit) end) },
        background = { portrait, W.TurnOnReason("Portrait background", function() return GATE.background(unit) end) },
        square = { portrait, square },
        dragon = { portrait, W.TurnOnReason("Always show dragon artwork", function() return GATE.dragon(unit) end) },
        dragonInstances = { portrait, blizzard,
            W.TurnOnReason("Elite and rare dragon", function() return not GATE.blizzard(unit) or c().portraitBlizzardElite == true end),
            W.TurnOffReason("Always show dragon artwork", function() return c().portraitDragonArtwork ~= true end) },
        blizzard = { portrait, blizzard },
        ownBorder = { portrait, ownBorder },
        softEdge = { portrait, ownBorder, W.SetValueReason("Border", "No border",
            function() return not GATE.ownBorder(unit) or not PBordered(c()) end) },
        border = { portrait, ownBorder, bordered },
        relief = { portrait, ownBorder, bordered, W.SetValueReason("Border art", "Relief",
            function() return not GATE.border(unit) or (c().portraitBorderArt or "FLAT") == "RELIEF" end) },
        fill = { portrait, square, bordered, W.SetValueReason("Border art", "Flat",
            function() return not PActive(unit) or not PBordered(c()) or (c().portraitShape or "SQUARE") ~= "SQUARE"
                or (c().portraitBorderArt or "FLAT") ~= "RELIEF" end) },
    }
    return W.ReasonChain(unpack(map[gate]))
end
for _, def in ipairs(PORTRAIT_ROWS) do
    local key, kind, default, label, list, reason, gate = def[1], def[2], def[3], def[4], def[5], def[6], def[7]
    local slider = kind == "slider"
    Specs.AddRow("unit.portrait." .. key:lower(), function(env)
        local unit, UP = env.unit, M.UnitPage
        local normalize = def.normalize
        local row = { kind, key, default, nil, scope = unit, roundStep = slider,
            meta = Meta(env.ctx, unit, "portrait." .. key, key), tip = def.tip and Specs.Tip(label, def.tip) or nil }
        if slider then
            row[4] = { label, list[1], list[2], list[3], 280 }
            row.get = def.read and function() return def.read(unit) end or function() return UP.ReadNumber(unit, key, default) end
            row.write = { call = UP.SetNumber, args = { reason, { preview = true } } } --[[schema setter: UnitFrameVisuals.PortraitRows]]
        elseif kind == "toggle" then
            row[4] = { label, 16, 0, 0 }
            row.get = function() return UP.ReadBool(unit, key, default) end
            row.write = { call = UP.SetPortraitValue, boolean = true, args = { reason } } --[[schema setter: UnitFrameVisuals.PortraitRows]]
        else
            local values = type(list) == "function" and list or PortraitLists()[list] or UP["PORTRAIT_" .. list]
            row[4] = { label, values, 220 }
            row.get = function()
                local value = UP.GetConf(unit)[key]
                if value == nil then value = default end
                return normalize and normalize(value) or value
            end
            if normalize then
                row.customSetReason = "Canonicalizes the portrait shape or size mode before applying the portrait."
                row.write = { call = UP.SetPortraitValue, args = { reason },
                    convert = function(value) return normalize(value or default) or (value or default) end } --[[schema setter: H4.UnitFrameVisuals.3]]
            else
                row.write = { call = UP.SetPortraitValue, args = { reason }, fallback = default } --[[schema setter: UnitFrameVisuals.PortraitRows]]
            end
        end
        local decl = { kind = kind, dependents = def.dependents, row = row, reason = PortraitReason(unit, gate), value = def.value,
            enabled = function() return GATE[gate](unit) end }
        if def.threeD then
            decl.onOptionSelected = function(value)
                if value == "3D" then M.UnitSectionsShared.Show3DPortraitWarning(unit ~= "player" and unit ~= "pet") end
            end
        end
        return decl
    end)
end

-- The arena PvP trinket (Preview/MSUF_Menu2_UnitArenaTrinket.lua): the switch, and five rows that wait for it.
local TRINKET_SIDES = { { value = "RIGHT", text = "Right" }, { value = "LEFT", text = "Left" },
    { value = "TOP", text = "Top" }, { value = "BOTTOM", text = "Bottom" } }
for _, def in ipairs({
    { "show", "toggle", "showTrinket", "Show PvP trinket" },
    { "size", "slider", "trinketSize", "Size", "size" },
    { "layer", "slider", "trinketLayer", "Layer (1-30)", "layer" },
    { "anchor", "dropdown", "trinketAnchor", "Anchor", "anchor" },
    { "offset_x", "slider", "trinketOffsetX", "X", "x" },
    { "offset_y", "slider", "trinketOffsetY", "Y", "y" },
}) do
    local path, kind, key, label, field = def[1], def[2], def[3], def[4], def[5]
    Specs.AddRow("unit.trinket." .. path, function(env)
        local unit, UP, runtime = env.unit, M.UnitPage, MSUF.ArenaTrinkets
        local defaults, limits = runtime.DEFAULTS, runtime.LIMITS
        local fallback = kind == "toggle" and true or defaults[field]
        local args = { label }
        if path == "size" then args[2], args[3], args[4] = limits.sizeMin, limits.sizeMax, 1
        elseif path == "layer" then args[2], args[3], args[4] = 1, 30, 1
        elseif path == "offset_x" or path == "offset_y" then args[2], args[3], args[4] = -limits.offset, limits.offset, 1
        elseif kind == "dropdown" then args[2] = TRINKET_SIDES end
        local function TrinketOn() return Specs.Flagged(UP.GetConf(unit), "showTrinket", true) end
        local waits = kind ~= "toggle"
        return { kind = kind, switch = kind == "toggle" or nil, dependents = kind == "toggle" or nil,
            values = kind == "dropdown" and TRINKET_SIDES or nil,
            enabled = waits and TrinketOn or nil, reason = waits and M.Widgets.TurnOnReason("Show PvP trinket", TrinketOn) or nil,
            row = { kind, key, fallback, args,
                get = function()
                    if kind == "toggle" then return UP.ReadBool(unit, key, fallback) end
                    if kind == "slider" then return UP.ReadNumber(unit, key, fallback) end
                    return UP.GetConf(unit)[key] or fallback
                end,
                write = { unitDomain = "arenaTrinket", reason = "MSUF2_ARENA_TRINKET" }, --[[schema setter: UnitArenaTrinket.1]]
                meta = Meta(env.ctx, unit, "trinket." .. path, key), scope = unit, domain = "arenaTrinket",
                roundStep = kind == "slider",
                tip = path == "show" and Specs.Tip("Show PvP trinket",
                    "Shows each opponent's PvP trinket and its cooldown next to the arena frame. "
                        .. "The arena frame preview of this page and Edit Mode shows it too.",
                    Specs.TipOpts.right) or nil } }
    end)
end

-- The portrait switch, its side, the size mode and the Blizzard ring direction.
local function LastSide()
    M._msuf2LastPortraitSide = M._msuf2LastPortraitSide or {}
    return M._msuf2LastPortraitSide
end
Specs.AddRow("unit.portrait.enabled", function(env)
    local unit, UP = env.unit, M.UnitPage
    return PageProjected({ kind = "toggle", switch = true, dependents = true,
        row = { "toggle", "portraitEnable", false, { "Portrait" },
            get = function() return UP.NormalizePortrait(unit) ~= "OFF" end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            set = function(on)
                local sides = LastSide()
                if on then
                    UP.SetPortraitValue(unit, "portraitMode", sides[unit] or "LEFT", "MSUF2_PORTRAIT_MODE")
                else
                    local mode = UP.NormalizePortrait(unit)
                    if mode == "LEFT" or mode == "RIGHT" then sides[unit] = mode end
                    UP.SetPortraitValue(unit, "portraitMode", "OFF", "MSUF2_PORTRAIT_MODE")
                end
            end,
            scope = unit, setting = unit .. ".portraitMode",
            meta = UP.ReviewedMeta(env.ctx, "portrait.enabled", "setting", "compound",
                "Portrait is a boolean shortcut over the OFF/LEFT/RIGHT portraitMode enum and restores the remembered side when enabled.") } })
end)
Specs.AddRow("unit.portrait.position", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "segment", enabled = function() return GATE.side(unit) end, reason = PortraitReason(unit, "side"),
        row = { "segment", "portrait", "LEFT", { "Position", PortraitLists().sides, 220 },
            get = function() return (UP.PortraitSide(unit)) end,
            write = { call = UP.SetPortraitValue, fallback = "LEFT", args = { "MSUF2_PORTRAIT_MODE" },
                before = function(value)
                    value = value == "RIGHT" and "RIGHT" or "LEFT"
                    LastSide()[unit] = value
                    UP.SetDetachedPortraitSide(unit, value)
                end }, --[[schema setter: J5.UnitPortrait.Position]]
            scope = unit, meta = Meta(env.ctx, unit, "portrait.position", "portraitMode") } }
end)
Specs.AddRow("unit.portrait.portraitsizemode", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "segment", dependents = true, reason = PortraitReason(unit, "sizeMode"), enabled = function() return GATE.sizeMode(unit) end,
        row = { "segment", "sizeMode", "UNIFORM", { "Size mode", PortraitLists().sizeModes, 360 },
            get = function()
                local conf = UP.GetConf(unit)
                local mode = conf.portraitSizeMode
                if mode == "UNIFORM" or mode == "SEPARATE" then return mode end
                if (tonumber(conf.portraitSizeOverride) or 0) > 0 then return "UNIFORM" end
                return ((tonumber(conf.portraitWidth) or 0) > 0 or (tonumber(conf.portraitHeight) or 0) > 0) and "SEPARATE" or "UNIFORM"
            end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            write = { call = UP.SetPortraitValue, args = { "MSUF2_PORTRAIT_SIZE_MODE" },
                convert = function(value) return value == "SEPARATE" and "SEPARATE" or "UNIFORM" end }, --[[schema setter: H4.UnitFrameVisuals.6]]
            scope = unit, meta = Meta(env.ctx, unit, "portrait.portraitSizeMode", "portraitSizeMode") } }
end)
-- The page draws this one as a pad of corner arrows; the editor row offers the same five choices as a segment.
Specs.AddRow("unit.portrait.portraitblizzarddirection", function(env)
    local unit, UP = env.unit, M.UnitPage
    local directions = PortraitLists().directions
    local reason = M.Widgets.ReasonChain(
        function() if MSUF.Client.IsVanilla then return M.Tr("Unavailable on Vanilla.") end end,
        PortraitReason(unit, "blizzard"))
    return { kind = "segment", values = directions, reason = reason,
        enabled = function() return not MSUF.Client.IsVanilla and GATE.blizzard(unit) end,
        row = { "segment", "portraitBlizzardDirection", nil, { "Blizzard frame direction", directions, 340 } },
        spec = function(ctx)
            local meta = Meta(ctx, unit, "portrait.portraitBlizzardDirection", "portraitBlizzardDirection")
            return { id = meta.controlId, kind = "segment", labelKey = "Blizzard frame direction", settingPath = meta.settingKey, meta = meta,
                scope = unit, applyDomain = "portrait",
                get = function() return MSUF.PortraitDetails.NormalizeBlizzardDirection(UP.GetConf(unit).portraitBlizzardDirection) end,
                write = { call = UP.SetPortraitValue, args = { "MSUF2_PORTRAIT_BLIZZARD_DIRECTION" } } --[[schema setter: UnitFrameVisuals.3]] }
        end }
end)

-- Text settings, colors and name shortening of the shared Fonts page. Each row is the model's definition (Rows in
-- Model/MSUF_Menu2_Model_Fonts.lua), which the page (Public/MSUF_Menu2_Fonts.lua) lays out too; the editor row runs the read,
-- the write and the gate inside the unit's font scope (M.editorFontScope) with no Fonts page built.
-- `names` is the scope's name fields: P.UnitName, or P.GroupName for a group scope.
local function FontRow(id, build)
    Specs.AddRow("menu2.opt.fonts.global." .. id, function(env)
        local P = M.GlobalFontsParts
        local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", env.unit)
        local scopeReason = M.Widgets.TurnOnReason("Use custom settings for this scope", P.CurrentFontScopeCanEdit)
        local names = M.GlobalPage.IsGFScope(env.unit) and P.GroupName or P.UnitName
        local decl = build(P, function(...) return invoke(P.Meta, ...) end, scopeReason, names, env)
        decl.invoke = invoke
        return decl
    end)
end
-- The editor's declaration of a definition: the row with its help as the tooltip, the hover reason and the gate.
local function FontDecl(P, def, Meta, reason, editor, min, tipOpts)
    local row = P.FontRow(def, Meta, editor, min)
    row.tip = def.help and Specs.Tip(def.helpTitle or def.label, def.help, tipOpts) or nil
    return { kind = def.kind == "flowToggle" and "toggle" or def.kind, reason = reason, enabled = def.enabled, row = row }
end

-- The switch that gives the scope its own fonts, the first row of its text parts (a group's: Name and Text settings).
-- Its label is the part's, and so is the name of its undo step; the declaration keeps the page's. A write also makes the
-- editor list its rows again.
FontRow("scope.override.enabled", function(P, Meta, _, _, env)
    local ctx, ui = env.ctx, env.ui
    local row = { "toggle", "menu2." .. tostring(ctx.key) .. ".scope.override", false, { env.setting.label },
        get = P.ScopeOverrideOn,
        set = function(value)
            P.SetFontOverride(M.GlobalPage.CurrentFontScope(), value)
            if ui then ui.matchesDirty = true end
            M.RequestRefresh(ctx, "fonts-scope-override")
        end,
        customSetReason = "Updates scope ownership flags and seeds or clears dependent override fields.",
        meta = Meta("scope.override.enabled"), domain = "global" }
    local spec = Schema.UnitSpec(ctx, row, "toggle")
    spec.labelKey = "Own text style"
    return { kind = "toggle", switch = true, dependents = true, row = row, spec = function() return spec end, tip = env.setting.tip }
end)
FontRow("font.family", function(P, Meta)
    local decl = FontDecl(P, P.Rows.family, Meta)
    decl.row.tip = nil
    decl.values = function() return decl.invoke(P.Rows.family.values) end
    decl.back = decl.values
    return decl
end)
local function PreviewTextStyle(which, isGroup)
    return function(conf, value, owned)
        if which == "outline" then
            if isGroup then
                conf.fontOutline = value
                if owned then owned.fontOutline = true end
            else
                conf.noOutline, conf.boldText = value == "NONE", value == "THICKOUTLINE"
                if owned then owned.noOutline, owned.boldText = true, true end
            end
        elseif which == "rendering" then
            conf.fontMonochrome, conf.fontSlug = value == "SHARP", value == "SLUG"
            if owned then owned.fontMonochrome, owned.fontSlug = true, true end
        end
    end
end
-- id, definition, and whether a write changes other rows' gates (the editor lists them again).
for _, info in ipairs({
    { "text.style.outline", "outline", true }, { "text.style.rendering", "rendering", true }, { "text.style.shadow.enabled", "shadow", true },
    { "text.style.opacity", "opacity" },
}) do
    FontRow(info[1], function(P, Meta, scopeReason, _, env)
        local def = P.Rows[info[2]]
        if env.summary and def.get and def.kind == "segment" then
            return { kind = def.kind, reader = def.get, values = def.values }
        end
        local decl = FontDecl(P, def, Meta, scopeReason, nil, nil, info[2] == "rendering" and Specs.TipOpts.right or nil)
        decl.dependents = info[3]
        if def == P.Rows.shadow then
            decl.switch = true
            decl.afterBind = function(control, enabled) P.BindShadowSwitch(control, decl.invoke, enabled) end
        elseif def == P.Rows.outline then
            decl.previewChoice = PreviewTextStyle("outline", M.GlobalPage.IsGFScope(env.unit))
            decl.afterBind = function(control, enabled) P.BindThickOutline(control, decl.invoke, enabled) end
        elseif def == P.Rows.rendering then
            decl.previewChoice = PreviewTextStyle("rendering")
        end
        return decl
    end)
end
-- The shadow rows also wait for Text shadow (Slug is explained on hover). The opacity write only stores the value; the
-- runtime refresh is committed once on mouse up (P.ShadowOpacityApply), never once per tick.
FontRow("text.style.shadow.opacity", function(P, Meta, scopeReason)
    local def, apply = P.Rows.shadowOpacity, P.ShadowOpacityApply()
    local decl = FontDecl(P, def, Meta, M.Widgets.ReasonChain(scopeReason, P.ShadowWaitReason))
    decl.beforeBind = function(control)
        apply.control = control
        if M.UsePercentInput then M.UsePercentInput(control) end
        control:HookScript("OnMouseUp", apply.Flush)
        control:HookScript("OnHide", apply.Flush)
    end
    decl.row.set = function(v)
        def.set(v)
        apply.Queue()
    end
    return decl
end)
FontRow("text.style.shadow.distance", function(P, Meta, scopeReason)
    return FontDecl(P, P.Rows.shadowDistance, Meta, M.Widgets.ReasonChain(scopeReason, P.ShadowWaitReason))
end)
FontRow("text.style.baseline", function(P, Meta, scopeReason)
    local decl = FontDecl(P, P.Rows.baseline, Meta, scopeReason)
    decl.beforeBind = function(control) control:SetValueFormatter(P.Rows.baseline.format) end
    return decl
end)
local function PickTextColor(anchor, scope, decl, kind, done)
    M.Widgets.PickEditorTextColor(anchor, scope, decl.invoke, kind,
        { title = decl.row[4][1], historySource = "editor:colors:" .. scope .. ":" .. kind, followKey = decl.followKey }, done)
end
function Specs.NamePalette(ui, setting)
    local scope = Specs.ScopeOf(ui, setting)
    local access = Specs.RowAccess(setting, scope)
    local function Custom() return access.enabled() and access.get() == "CUSTOM" end
    return { label = "Custom name color", palette = true, enabled = Custom, click = function(button)
        if button:IsVisible() and Custom() and not M.BlockCombatAction() then
            PickTextColor(button, scope, access.decl, "name", function() M.RequestRefresh(ui.ctx, "editor-colors") end)
        end
    end }
end

-- A dropdown's binding normally writes the selected mode immediately. The native picker
-- takes over that transaction for custom colors (including a re-selection of CUSTOM).
function Specs.BindTextModePicker(control, pick)
    if not control._msuf2DropdownField then return end
    local W, changed, profile = M.Widgets, control._msuf2OnValueChanged
    control:HookScript("OnClick", function(self)
        profile = W.IsDropdownOpen(self) and MSUF.ProfileRuntime.Identity() or nil
    end)
    control:HookScript("OnHide", function() profile = nil end)
    control:SetOnValueChanged(function(value)
        local opened = profile
        profile = nil
        if opened and not MSUF.ProfileRuntime.IsCurrentIdentity(opened) then return end
        if value ~= "CUSTOM" then return changed(value) end
        if opened then pick(control) end
    end)
end

local function BindTextColor(env, decl, control, kind, enabled, after)
    local scope, ui = env.unit, env.ui
    local function Refresh()
        if not enabled() then return end
        control:SetValue(Specs.Run(decl, decl.row.get))
        if after then after() end
        M.RequestRefresh(ui.ctx, "editor-colors")
    end
    local function Pick(anchor)
        if not enabled() or M.BlockCombatAction() then return end
        PickTextColor(anchor, scope, decl, kind, Refresh)
    end
    Specs.BindTextModePicker(control, Pick)
    -- Group name already has its own three-dot action.
    if kind == "name" and ui.homes and ui.mod.id == "groupframes" then return end
    local function Custom() return enabled() and Specs.Run(decl, decl.row.get) == "CUSTOM" end
    local chip = Specs.InlineSwatch(env, control, Custom, function()
        return decl.invoke(M.GlobalFontsParts.CustomTextColorRGB, scope, kind)
    end)
    if kind == "name" then control.nameSwatch = chip end
    chip:SetScript("OnClick", function() if Custom() then Pick(chip) end end)
end
local function PreviewFontColor(kind, isGroup)
    return function(conf, value, owned)
        value = tostring(value or "DEFAULT"):upper()
        if kind == "name" then
            if value ~= "CLASS" and value ~= "CUSTOM" then value = "DEFAULT" end
            conf.nameColorMode = value
            if not isGroup then conf.nameClassColor = value == "CLASS" end
            if owned then
                owned.nameColorMode = true
                if not isGroup then owned.nameClassColor = true end
            end
        elseif kind == "npc" then
            conf.nameNpcClassColor = value == "CUSTOM" and value or value == "CLASS"
            conf.npcNameRed = value == "NPC"
            if owned then owned.nameNpcClassColor, owned.npcNameRed = true, true end
        elseif kind == "hp" then
            conf.colorHealthTextByHealth = (value == "CLASS" or value == "CUSTOM") and value or value == "HEALTH"
            if owned then owned.colorHealthTextByHealth = true end
        elseif kind == "power" then
            local on = value == "CUSTOM" and value or value == "RESOURCE"
            conf.colorPowerTextByType = on
            if owned then owned.colorPowerTextByType = true end
            if owned and conf.powerTextColorByType ~= nil and MSUF.UF.FontKeyOwned(conf, "powerTextColorByType") then
                conf.powerTextColorByType = on
            end
        end
    end
end
for i, info in ipairs({
    { "colors.player.name", "name" },
    { "colors.npc.name", "npc" },
    { "colors.color.health.text.by.health", "hp" },
    { "colors.color.power.text.by.type", "power" },
}) do
    FontRow(info[1], function(P, Meta, scopeReason, _, env)
        local decl = FontDecl(P, P.Rows.colors[i], Meta, scopeReason)
        if env.scope == "all frames" and M.FrameDefaultsOwn.Global(env.setting.savedKey) then decl.followKey = env.setting.savedKey end
        decl.previewChoice = PreviewFontColor(info[2], M.GlobalPage.IsGFScope(env.unit))
        if env.ui then
            decl.dependents = i == 1
            function decl.afterBind(control, enabled, after)
                BindTextColor(env, decl, control, info[2], enabled, after)
            end
        end
        return decl
    end)
end

-- Name shortening: the four methods share one editor over the scope's name fields, as the Fonts page shows them. The page
-- and the editor route the old Shorten switch to the format choice.
local function NameEditor(P, names) return P.NameFormatEditor(names.Enabled, names.Side, names.Chars, names.NoEllipsis) end
for _, id in ipairs({ "name.shortening.format", "name.shortening.enabled" }) do
    FontRow(id, function(P, Meta, scopeReason, names, env)
        local editor = NameEditor(P, names)
        local isGroup = M.GlobalPage.IsGFScope(env.unit)
        local decl = FontDecl(P, P.Rows.format, Meta, scopeReason, editor)
        decl.dependents = true
        decl.previewChoice = function(conf, value, owned)
            conf.nameFormat = value
            if owned then owned.nameFormat = true end
            if value == "CUT" or value == "ABBREV_CUT" then
                local chars, side, noEllipsis = decl.invoke(function()
                    return editor.GetMax(), editor.GetSide(), editor.GetNoEllipsis()
                end)
                if isGroup then
                    conf.nameMaxChars, conf.nameClipSide, conf.nameNoEllipsis = chars, side, noEllipsis
                    if owned then owned.nameMaxChars, owned.nameClipSide, owned.nameNoEllipsis = true, true, true end
                else
                    conf.shortenNameMaxChars, conf.shortenNameClipSide, conf.shortenNameShowDots = chars, side, not noEllipsis
                    if owned then owned.shortenNameMaxChars, owned.shortenNameClipSide, owned.shortenNameShowDots = true, true, true end
                end
            end
        end
        return decl
    end)
end
-- The rows below the format wait for a format with a length limit.
local function NameDecl(P, key, Meta, scopeReason, names, min)
    local function LimitReason()
        local text = P.NameLimitReason(names)
        if text then return text, P.Rows.format.label, "value" end
    end
    local decl = FontDecl(P, P.Rows[key], Meta, M.Widgets.ReasonChain(scopeReason, LimitReason),
        NameEditor(P, names), min, key == "noEllipsis" and TIP_TOGGLE or nil)
    decl.enabled = function() return P.NameLimitEditable(names) end
    return decl
end
FontRow("name.shortening.style", function(P, Meta, scopeReason, names, env)
    local decl = NameDecl(P, "style", Meta, scopeReason, names)
    local field = M.GlobalPage.IsGFScope(env.unit) and "nameClipSide" or "shortenNameClipSide"
    decl.previewChoice = function(conf, value, owned)
        conf[field] = value
        if owned then owned[field] = true end
    end
    return decl
end)
FontRow("name.shortening.max.length", function(P, Meta, scopeReason, names)
    local decl = NameDecl(P, "maxLength", Meta, scopeReason, names, names.MIN)
    decl.beforeBind = names.Format and function(control) control:SetValueFormatter(names.Format) end or nil
    return decl
end)
-- The surname choice (a client whose characters carry one; the page lists it on the shared scope only). The page repaints
-- its own name preview after the write; the editor has no such page preview.
FontRow("name.shortening.character.name.parts", function(P, Meta) return FontDecl(P, P.Rows.characterNameParts, Meta) end)
FontRow("name.shortening.no.ellipsis", function(P, Meta, scopeReason, names) return NameDecl(P, "noEllipsis", Meta, scopeReason, names) end)
