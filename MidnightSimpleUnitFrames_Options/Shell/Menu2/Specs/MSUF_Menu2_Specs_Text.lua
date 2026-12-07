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
        layerLabel = "HP layer", layerKey = "hpTextLayer", layerDefault = 5, layerReason = "MSUF2_HP_TEXT_LAYER_ADV",
    },
    power = {
        showKey = "showPowerText", showLabel = "Show Power Text", showReason = "MSUF2_SHOW_POWER_TEXT",
        showTip = "Turns every power text slot on this frame on or off. The power bar is not affected, and your slot setup is kept.",
        legacyKey = "powerTextMode", valueLabel = "Power value", mouseoverKey = "powerTextMouseover",
        separatorKey = "powerTextSeparator", separatorReason = "MSUF2_POWER_TEXT_SEPARATOR",
        fullValueShortKey = "powerFullValueShort", fullValueShortReason = "MSUF2_POWER_FULL_VALUE_SHORT",
        slotSizeReason = "MSUF2_POWER_SLOT_SIZE", sizeKey = "powerFontSize",
        layerLabel = "Power text layer", layerKey = "powerTextLayer", layerDefault = 2, layerReason = "MSUF2_POWER_TEXT_LAYER_ADV",
    },
}
local NAME = { showKey = "showName", showLabel = "Show Name", showReason = "MSUF2_SHOW_NAME_TEXT", showDefault = true,
    showTip = "Turns this frame's name text on or off. Its anchor, size and color stay saved while it is off.",
    mouseoverKey = "nameTextMouseover", layerLabel = "Name layer", layerKey = "nameTextLayer", layerDefault = 5,
    layerReason = "MSUF2_NAME_TEXT_LAYER_ADV" }

local function Meta(ctx, unit, path, key) return M.UnitPage.SettingMeta(ctx, path, unit, key) end
local function Slots(kind) return M.UnitPage.VALUE_TEXT_SLOTS[kind] end
-- A cloned slot row reads "Value · Left"; the page's row carries the shared label, which stays the undo step's name.
local function Relabel(setting, pageLabel)
    return function(control)
        M.Theme.SetTranslatedText(control._msuf2Label or control._msuf2Title, setting.localizedLabel and setting.label or M.Tr(setting.label))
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
            row = { "slider", "control", cfg.layerDefault, { cfg.layerLabel, 0, 30, 1, 260 },
                get = function() return UP.ReadNumber(unit, cfg.layerKey, cfg.layerDefault) end,
                write = { call = UP.SetNumber, args = { cfg.layerReason, TextFlags() } }, --[[schema setter: UnitText.18]]
                meta = Meta(env.ctx, unit, "text.advanced." .. cfg.layerKey, cfg.layerKey), roundStep = true, scope = unit,
                tip = Specs.Tip(cfg.layerLabel,
                    "Higher numbers draw this text in front. Portrait, aura and status icon layers use the same 0-30 scale; "
                        .. "set it above whatever covers the text.") } }
    end)
end

-- HP and power: slots, delimiter, reverse order, decimals and short numbers.
local ABSORB_STYLE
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
        local modes = kind == "power" and UP.POWER_MODES or Shared.HealthBaseModeValues(UP.HP_MODES)
        return PageProjected({ kind = "dropdown", values = modes, dependents = true, reason = TextReason(unit, cfg), enabled = On,
            beforeBind = Relabel(env.setting, cfg.valueLabel),
            row = { "dropdown", "mode", nil, { cfg.valueLabel, modes, 260 },
                get = function()
                    local mode = Mode()
                    return hasAbsorb and Shared.HealthBaseMode(mode) or mode
                end,
                write = { call = UP.SetText, selected = { get = function() return slot end, key = "key", reason = "reason" },
                    convert = function(value)
                        local mode, oldMode = value or "NONE", Mode()
                        if hasAbsorb and Shared.HealthModeHasAbsorb(oldMode) and Shared.HealthModeSupportsAbsorb(mode) then
                            mode = Shared.HealthModeWithAbsorb(mode, true)
                        end
                        return mode
                    end }, --[[schema setter: K5.UnitText.Mode]]
                meta = SlotMeta(env.ctx, unit, kind, "mode"), scope = unit,
                tip = Specs.Tip(cfg.valueLabel, "What the selected slot shows. None leaves the slot empty; choices with several values are joined by " ..
                    "the Delimiter.") } })
    end)
    Specs.AddRow(prefix .. "hide_percent", function(env)
        local unit, slot, Mode, On = Env(env)
        local UP = M.UnitPage
        -- The slot's value row is "HP value · Left" where this one is "Hide % sign · Left".
        return PageProjected({ kind = "toggle", reason = TextReason(unit, cfg), beforeBind = Relabel(env.setting, "Hide % sign"),
            value = { (env.setting.label or ""):gsub("^.- · ", cfg.valueLabel .. " · "), "Percent" },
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
                    "Shows the percent as a bare number (63 instead of 63%) in the selected slot only. Available when that slot's value "
                    .. "includes a percent.", TIP_TOGGLE) } })
    end)
    Specs.AddRow(prefix .. "size", function(env)
        local unit, slot, _, On = Env(env)
        local UP = M.UnitPage
        local sizeKey = M.TextSlotFontSizeKey(kind, env.setting.textSlot or "center")
        return PageProjected({ kind = "slider", reason = TextReason(unit, cfg), enabled = On, beforeBind = Relabel(env.setting, "Selected slot size"),
            row = { "slider", "slotSize", 10, { "Selected slot size", 6, 48, 1, 260 },
                get = function()
                    return MSUF.UF.Shared.ResolveTextSlotFontSize(UP.GetConf(unit), UP.GetGeneral(), sizeKey,
                        EffectiveSize(unit, cfg.sizeKey))
                end,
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
            ABSORB_STYLE = ABSORB_STYLE or M.ValueTextList("off", "Off", "value", "+ Value", "icon", "|TInterface\\Icons\\INV_Shield_06:14|t + Value")
            return PageProjected({ kind = "segment", values = ABSORB_STYLE, dependents = true, reason = TextReason(unit, cfg),
                beforeBind = Relabel(env.setting, "Absorb"),
                enabled = function() return On() and Shared.HealthModeSupportsAbsorb(Mode()) end,
                row = { "segment", "absorb", nil, { "Absorb", ABSORB_STYLE, 304 },
                    get = function()
                        if not Shared.HealthModeHasAbsorb(Mode()) then return "off" end
                        return UP.ReadText(unit, slot.absorbIconKey, UP.ReadText(unit, cfg.absorbIconKey, false)) == true and "icon" or "value"
                    end,
                    customSetReason = "Resolves the currently selected record or text slot at input time.",
                    set = function(v)
                        local mode = Shared.HealthModeWithAbsorb(Mode(), v ~= "off")
                        UP.SetText(unit, slot.key, mode, slot.reason)
                        if v ~= "off" then UP.SetText(unit, slot.absorbIconKey, v == "icon", cfg.absorbIconReason) end
                    end,
                    meta = SlotMeta(env.ctx, unit, kind, "absorb"), scope = unit } })
        end)
    end
    Specs.AddRow("unit.text." .. kind .. ".separator", function(env)
        local unit, UP = env.unit, M.UnitPage
        local function Get()
            if kind == "power" then return UP.ReadText(unit, cfg.separatorKey, UP.ReadText(unit, "hpTextSeparator", "")) end
            return UP.ReadText(unit, cfg.separatorKey, "")
        end
        return { kind = "dropdown", values = UP.SEPARATORS, reason = TextReason(unit, cfg), enabled = function() return ShowOn(unit, cfg) end,
            row = { "dropdown", "separator", nil, { "Delimiter", UP.SEPARATORS, 160 }, get = Get,
                write = { call = UP.SetText, fallback = "", args = { cfg.separatorReason } }, --[[schema setter: UnitText.14]]
                meta = Meta(env.ctx, unit, "text." .. kind .. ".separator", cfg.separatorKey), scope = unit,
                tip = Specs.Tip("Delimiter",
                    "Symbol placed between values that share one slot, like Current and Percent. Used by all slots of this text.") } }
    end)
    Specs.AddRow("unit.text." .. kind .. ".full_value_short", function(env)
        local unit, UP = env.unit, M.UnitPage
        return { kind = "toggle", reason = TextReason(unit, cfg), enabled = function()
                if not ShowOn(unit, cfg) then return false end
                for _, slot in pairs(Slots(kind)) do
                    local mode = ReadSlot(unit, cfg, slot)
                    if mode ~= "NONE" and mode ~= "PERCENT" then return true end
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
                return { kind = "toggle", reason = TextReason(unit, cfg), enabled = function() return ShowOn(unit, cfg) end,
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
    UP.SetBool(unit, key, value, reason, { preview = true, text = true, fonts = spec and spec.value == "level" })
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
StatusPlacement("unit.status.placement.msuf2_status_layer", "Layer", "Status indicator layer", 0, 30, "layer", "defaultLayer", 7,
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
        return { args = { "Test mode", 0, 0, 0 }, search = search, setting = unit .. ".stateIconsTestMode",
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
StatusTest("unit.status.preview.msuf2_status_test", "MSUF2_STATUS_TEST", "Status indicator test mode", false)
StatusTest("unit.status.preview.msuf2_status_adv_test", "MSUF2_STATUS_ADV_TEST", "Advanced status indicator test mode", true)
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
local function ColorUnset(unit, UP, colorKey, key)
    local conf, g = UP.GetConf(unit), UP.GetGeneral()
    local custom = conf and conf[colorKey]
    if custom == nil then custom = g and g[colorKey] end
    return UP.ReadStatusBool(unit, key, custom == nil)
end
StatusOption("unit.status.level.difficulty_color", "Color by level difficulty",
    "Red far above your level, white at your level, gray when trivial. Turn off to use the status text color instead.",
    "levelIndicatorDifficultyColor", "MSUF2_STATUS_LEVEL_DIFFICULTY_COLOR", "level", "Level Difficulty Colors",
    function(unit, UP) return ColorUnset(unit, UP, "levelIndicatorColorR", "levelIndicatorDifficultyColor") end)
StatusOption("unit.status.level.forever_badge", "Round level badge",
    "Centers the level on a dark round medallion with a gold rim on every supported WoW version.",
    "levelIndicatorForeverBadge", "MSUF2_STATUS_LEVEL_FOREVER_BADGE", "level", "Round Level Badge", nil, false)
StatusOption("unit.status.threat.color_curve", "Color by threat",
    "Green at low threat, yellow at half, pink at 100% when you have aggro. Turn off to use the status text color instead.",
    "threatIndicatorColorCurve", "MSUF2_STATUS_THREAT_COLOR_CURVE", "statusThreat", "Threat % Colors",
    function(unit, UP) return ColorUnset(unit, UP, "threatIndicatorColorR", "threatIndicatorColorCurve") end)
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
    return { kind = "button", invoke = StatusInvoke(env), row = { "button", "status.selected.reset", nil, { "Reset selected" } },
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

-- Inline Text (7.0 page: Model/MSUF_Menu2_Model_UnitSections_Layout.lua, the Target page): the Target of Target name on the Target
-- frame's name line. The rows are the page's own (UnitPage.InlineTextRows, saved on the Target of Target record); Target of
-- Target lists them in its Text settings part. The colour and separator wait for the switch, the custom text also for the
-- Custom separator choice; the switch and the choice repaint those gates. They set what the Target frame shows, so they wait for the
-- Target frame, not for Target of Target's own (decl.frame): Target of Target off leaves them live, Target off greys them and a click leads
-- to the Target switch.
local INLINE_ROWS = { show_target_of_target = { "show", "toggle" }, color = { "color", "dropdown" },
    separator = { "separator", "dropdown" }, custom_separator = { "custom", "textinput" } }
for control, info in pairs(INLINE_ROWS) do
    local name, kind = info[1], info[2]
    Specs.AddRow("unit.inline_text." .. control, function(env)
        local UP = M.UnitPage
        local rows = UP.InlineTextRows(env.ctx, env.unit, env.width)
        local row = rows[name]
        local decl = { kind = kind, row = row, beforeBind = row.beforeBind, dependents = name == "show" or name == "separator" or nil,
            frame = env.unit, values = kind == "dropdown" and row[4][2] or nil }
        if name ~= "show" then
            local function InlineOn() return (UP.InlineTextState()) end
            decl.reason = M.Widgets.TurnOnReason(rows.show[4][1], InlineOn)
            decl.value = name == "custom" and { rows.separator[4][1], "Custom" } or nil
            decl.enabled = name ~= "custom" and InlineOn or function()
                local _, custom = UP.InlineTextState()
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
local function PSeparate(conf)
    local mode = conf.portraitSizeMode
    if mode == "SEPARATE" then return true end
    if mode == "UNIFORM" then return false end
    if (tonumber(conf.portraitSizeOverride) or 0) > 0 then return false end
    return (tonumber(conf.portraitWidth) or 0) > 0 or (tonumber(conf.portraitHeight) or 0) > 0
end
local function PBordered(conf) return (conf.portraitBorderStyle or "NONE") ~= "NONE" end
local function PDragon(conf)
    return conf.portraitDragonArtwork == true or (PBlizzard(conf) and conf.portraitBlizzardElite == true)
end
local GATE = {
    active = function(unit) return PActive(unit) end,
    attached = function(unit) return PActive(unit) and (PConf(unit).portraitPlacement or "ATTACHED") == "ATTACHED" end,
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
    { "portraitLevelOffset", "slider", 7, "Layer offset", { 0, 30, 1 }, "MSUF2_PORTRAIT_LEVEL", "active" },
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
    { "portraitBgAlpha", "slider", 85, "Background opacity", { 0, 100, 1 }, "MSUF2_PORTRAIT_BG_ALPHA", "background" },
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
-- The controls the page's gate group locks while the portrait is off name the Portrait switch on hover and in the Needs line.
local PORTRAIT_NEEDS = { portraitRender = true, portraitClickable = true, portraitShape = true, portraitSizeOverride = true,
    portraitWidth = true, portraitHeight = true, portraitEdgeSoftness = true, portraitBgEnabled = true, portraitCastSpellIcon = true,
    portraitPlacement = true, portraitLevelOffset = true, portraitAlpha = true }
local function PortraitReason(unit, key)
    if PORTRAIT_NEEDS[key] then return M.Widgets.TurnOnReason("Portrait", function() return PActive(unit) end) end
    if key == "portraitModelRotation" then
        return function()
            if GATE.model(unit) then return nil end
            return (M.TranslateText or M.Tr)("Choose the 3D portrait render to change this.")
        end
    end
end
for _, def in ipairs(PORTRAIT_ROWS) do
    local key, kind, default, label, list, reason, gate = def[1], def[2], def[3], def[4], def[5], def[6], def[7]
    local slider, dropdown = kind == "slider", kind == "dropdown"
    Specs.AddRow("unit.portrait." .. key:lower(), function(env)
        local unit, UP = env.unit, M.UnitPage
        local normalize = def.normalize
        local row = { kind, key, default, nil, scope = unit, roundStep = slider,
            meta = Meta(env.ctx, unit, "portrait." .. key, key), tip = def.tip and Specs.Tip(label, def.tip) or nil }
        if slider then
            row[4] = { label, list[1], list[2], list[3], 280 }
            row.get = function() return UP.ReadNumber(unit, key, default) end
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
        local decl = { kind = kind, dependents = def.dependents, row = row, reason = PortraitReason(unit, key), value = def.value,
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
    { "layer", "slider", "trinketLayer", "Layer", "layer" },
    { "anchor", "dropdown", "trinketAnchor", "Anchor", "anchor" },
    { "offset_x", "slider", "trinketOffsetX", "X offset", "x" },
    { "offset_y", "slider", "trinketOffsetY", "Y offset", "y" },
}) do
    local path, kind, key, label, field = def[1], def[2], def[3], def[4], def[5]
    Specs.AddRow("unit.trinket." .. path, function(env)
        local unit, UP, runtime = env.unit, M.UnitPage, MSUF.ArenaTrinkets
        local defaults, limits = runtime.DEFAULTS, runtime.LIMITS
        local fallback = kind == "toggle" and true or kind == "slider" and 0 or defaults[field]
        local args = { label }
        if path == "size" then args[2], args[3], args[4] = limits.sizeMin, limits.sizeMax, 1
        elseif path == "layer" then args[2], args[3], args[4] = 0, 30, 1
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
    return { kind = "segment", enabled = function() return GATE.attached(unit) end,
        row = { "segment", "portrait", "LEFT", { "Position", PortraitLists().sides, 220 },
            get = function() return UP.NormalizePortrait(unit) == "RIGHT" and "RIGHT" or "LEFT" end,
            write = { call = UP.SetPortraitValue, fallback = "LEFT", args = { "MSUF2_PORTRAIT_MODE" },
                before = function(value) LastSide()[unit] = value == "RIGHT" and "RIGHT" or "LEFT" end }, --[[schema setter: J5.UnitPortrait.Position]]
            scope = unit, meta = Meta(env.ctx, unit, "portrait.position", "portraitMode") } }
end)
Specs.AddRow("unit.portrait.portraitsizemode", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "segment", dependents = true, reason = PortraitReason(unit, "portraitSizeOverride"), enabled = function() return GATE.sizeMode(unit) end,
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
    return { kind = "segment", values = directions, enabled = function() return not MSUF.Client.IsVanilla and GATE.blizzard(unit) end,
        row = { "segment", "portraitBlizzardDirection", nil, { "Blizzard frame direction", directions, 340 } },
        spec = function(ctx)
            local meta = Meta(ctx, unit, "portrait.portraitBlizzardDirection", "portraitBlizzardDirection")
            return { id = meta.controlId, kind = "segment", labelKey = "Blizzard frame direction", settingPath = meta.settingKey, meta = meta,
                scope = unit, applyDomain = "portrait",
                get = function() return MSUF.PortraitDetails.NormalizeBlizzardDirection(UP.GetConf(unit).portraitBlizzardDirection) end,
                write = { call = UP.SetPortraitValue, args = { "MSUF2_PORTRAIT_BLIZZARD_DIRECTION" } } --[[schema setter: UnitFrameVisuals.3]] }
        end }
end)

-- Text settings, colors and name shortening of the shared Fonts page (Public/MSUF_Menu2_Fonts.lua, Model/MSUF_Menu2_Model_Fonts.lua). The page
-- reads and writes them through its font scope; the editor row runs the read, the write and the gate inside the
-- unit's font scope (M.editorFontScope) with no Fonts page built. The family stays shared: its row only reads.
local FONT_PREVIEW = "Changes preview or editor selection state through its existing owner."
local FONT_COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."
local FONT_NAMES = "Updates per-scope font overrides and their matching legacy alias fields."

local function FontRow(id, build)
    Specs.AddRow("menu2.opt.fonts.global." .. id, function(env)
        local P, GP = M.GlobalFontsParts, M.GlobalPage
        local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", env.unit)
        local scopeReason = M.Widgets.TurnOnReason("Use custom settings for this scope", P.CurrentFontScopeCanEdit)
        local decl = build(P, GP, M.ValueTextList, function(...) return invoke(P.Meta, ...) end, scopeReason, GP.IsGFScope(env.unit), env)
        decl.invoke = invoke
        return decl
    end)
end
local function FontCanEdit(P) return P.CurrentFontScopeCanEdit() end

-- The switch that gives the scope its own fonts, the first row of its text parts (a group's: Name and Text settings).
-- Its label is the part's, and so is the name of its undo step; the declaration keeps the page's. A write also makes the
-- editor list its rows again.
FontRow("scope.override.enabled", function(P, GP, _, Meta, _, _, env)
    local ctx, ui = env.ctx, env.ui
    local row = { "toggle", "menu2." .. tostring(ctx.key) .. ".scope.override", false, { env.setting.label },
        get = function()
            local key = GP.CurrentFontScope()
            return key ~= "shared" and GP.ScopeHasOverride(key, "fontOverride")
        end,
        set = function(value)
            P.SetFontOverride(GP.CurrentFontScope(), value)
            if ui then ui.matchesDirty = true end
            M.RequestRefresh(ctx, "fonts-scope-override")
        end,
        customSetReason = "Updates scope ownership flags and seeds or clears dependent override fields.",
        meta = Meta("scope.override.enabled"), domain = "global" }
    local spec = Schema.UnitSpec(ctx, row, "toggle")
    spec.labelKey = "Use custom settings for this scope"
    return { kind = "toggle", switch = true, dependents = true, row = row, spec = function() return spec end, tip = env.setting.tip }
end)
-- The shadow rows also wait for Text shadow (Slug is explained on hover).
local function ShadowReason(P, GP, scopeReason)
    local shadowReason = M.Widgets.TurnOnReason("Text shadow", function() return GP.FontScopeGet("textBackdrop", true) == true end)
    return M.Widgets.ReasonChain(scopeReason, function(control)
        if P.FontRenderingMode() ~= "SLUG" then return shadowReason(control) end
    end)
end
local function ShadowGate(P, GP)
    return P.CurrentFontScopeCanEdit() and P.FontRenderingMode() ~= "SLUG" and GP.FontScopeGet("textBackdrop", true) == true
end

FontRow("font.family", function(P, GP, _, Meta)
    local values = function() return GP.FontValues(false) end
    return { kind = "dropdown",
        reason = function()
            local scope = GP.CurrentFontScope()
            if scope == "shared" or P.NameplateFontEditable() then return nil end
            return M.Tr("Set in All frames. Every frame uses the same font.")
        end,
        enabled = function() return GP.CurrentFontScope() == "shared" or P.NameplateFontEditable() end,
        row = { "dropdown", "font.family", nil, { "Font (SharedMedia)", values, 340 },
            get = function() return GP.FontKeyGet() end, customSetReason = FONT_PREVIEW,
            set = function(v)
                GP.FontKeySet(v)
                P.Core.MSUF_NormalizeStoredFontKeys()
                GP.ApplyFonts("MSUF2_FONT_KEY")
            end,
            meta = Meta("font.family"), domain = "global",
            tip = Specs.Tip("Font (SharedMedia)", "The typeface for all unit and group frame text; every scope shares it. "
                .. "Fonts other addons register through SharedMedia also appear here.") } }
end)

FontRow("text.style.outline", function(P, GP, VT, Meta, scopeReason)
    return { kind = "segment", reason = scopeReason, enabled = function() return FontCanEdit(P) end,
        row = { "segment", "text_style.outline", nil, { "Outline", VT("OUTLINE", "Outline", "THICKOUTLINE", "Thick Outline", "NONE", "None"), 420 },
            get = function() return GP.FontOutlineGetFor(GP.CurrentFontScope()) end, customSetReason = FONT_PREVIEW,
            set = function(v) GP.FontOutlineSetFor(GP.CurrentFontScope(), v) end,
            meta = Meta("text_style.outline"), domain = "global",
            tip = Specs.Tip("Outline", "Draws a dark edge around each letter for readability. Thick Outline helps on bright or busy bars; "
                .. "Slug rendering allows only None or Outline.") } }
end)
FontRow("text.style.rendering", function(P, _, VT, Meta, scopeReason)
    return { kind = "segment", dependents = true, reason = scopeReason, enabled = function() return FontCanEdit(P) end,
        row = { "segment", "text_style.rendering", nil, { "Rendering", VT("SMOOTH", "Smooth", "SHARP", "Sharp / Pixel", "SLUG", "Slug"), 420 },
            get = P.FontRenderingMode, customSetReason = FONT_PREVIEW, set = P.SetFontRenderingMode,
            meta = Meta("text_style.rendering"), domain = "global",
            tip = Specs.Tip("Font rendering", "Slug uses WoW's crisp vector font renderer. Slug supports None or normal "
                .. "Outline; Thick Outline and text shadow are unavailable while it is active.", Specs.TipOpts.right) } }
end)
FontRow("text.style.shadow.enabled", function(P, GP, VT, Meta, scopeReason)
    return { kind = "segment", dependents = true, reason = scopeReason, enabled = function() return FontCanEdit(P) and P.FontRenderingMode() ~= "SLUG" end,
        row = { "segment", "text_style.shadow.enabled", nil, { "Text shadow", VT("ON", "On", "OFF", "Off"), 260 },
            get = function() return GP.FontScopeGet("textBackdrop", true) and "ON" or "OFF" end, customSetReason = FONT_PREVIEW,
            set = function(v) P.SetFontAndApply("textBackdrop", v == "ON", "MSUF2_FONT_SHADOW") end,
            meta = Meta("text_style.shadow.enabled"), domain = "global",
            tip = Specs.Tip("Text shadow", "Adds a black drop shadow below and to the right of the text so it stands out from the bar. "
                .. "Unavailable while Slug rendering is active.") } }
end)
FontRow("text.style.shadow.opacity", function(P, GP, _, Meta, scopeReason)
    -- A drag moves the sample only; the runtime refresh is committed once on mouse up, never once per tick.
    local queue = {}
    local function Cancel()
        if queue.timer and queue.timer.Cancel then queue.timer:Cancel() end
        queue.timer = nil
    end
    local function Flush()
        if not queue.pending then return end
        queue.pending = nil
        Cancel()
        M.RequestGeneralDomains("MSUF2_FONT_SHADOW_OPACITY", { history = false, preview = true, applyAll = false, fonts = true,
            fontScope = queue.scope or GP.CurrentFontScope() })
        queue.scope = nil
    end
    local timers = M.MenuTimer or C_Timer
    return { kind = "slider", reason = ShadowReason(P, GP, scopeReason), enabled = function() return ShadowGate(P, GP) end,
        beforeBind = function(control)
            queue.control = control
            if M.UsePercentInput then M.UsePercentInput(control) end
            control:HookScript("OnMouseUp", Flush)
            control:HookScript("OnHide", Flush)
        end,
        row = { "slider", "text_style.shadow.opacity", 1, { "Shadow opacity", 0.20, 1, 0.05, 300 },
            get = function() return (P.ShadowMetrics()) end, customSetReason = FONT_PREVIEW,
            set = function(v)
                P.SetShadowValueWithoutApply("fontShadowOpacity", P.NormalizeShadowOpacity(v))
                queue.pending, queue.scope = true, GP.CurrentFontScope()
                Cancel()
                if queue.control and queue.control._msuf2SliderActive then return end
                if timers and timers.NewTimer then queue.timer = timers.NewTimer(P.SHADOW_OPACITY_APPLY_DELAY, Flush) else Flush() end
            end,
            meta = Meta("text_style.shadow.opacity", "setting", { step = 0.05 }), domain = "global" } }
end)
FontRow("text.style.shadow.distance", function(P, GP, VT, Meta, scopeReason)
    return { kind = "segment", reason = ShadowReason(P, GP, scopeReason), enabled = function() return ShadowGate(P, GP) end,
        row = { "segment", "text_style.shadow.distance", nil, { "Shadow distance", VT(1, "1 px", 2, "2 px"), 260 },
            get = function() local _, distance = P.ShadowMetrics() return distance end, customSetReason = FONT_PREVIEW,
            set = function(v) P.SetShadowAndApply("fontShadowDistance", P.NormalizeShadowDistance(v), "MSUF2_FONT_SHADOW_DISTANCE") end,
            meta = Meta("text_style.shadow.distance"), domain = "global" } }
end)
FontRow("text.style.opacity", function(P, GP, VT, Meta, scopeReason)
    return { kind = "segment", reason = scopeReason, enabled = function() return FontCanEdit(P) end,
        row = { "segment", "text_style.opacity", nil, { "Text opacity", VT(1, "100%", 0.85, "85%", 0.70, "70%"), 320 },
            get = function() return P.NormalizeTextAlpha(GP.FontScopeGet("fontTextAlpha", 1)) end, customSetReason = FONT_PREVIEW,
            set = function(v) P.SetFontAndApply("fontTextAlpha", P.NormalizeTextAlpha(v), "MSUF2_FONT_TEXT_ALPHA") end,
            meta = Meta("text_style.opacity"), domain = "global" } }
end)
FontRow("text.style.baseline", function(P, GP, _, Meta, scopeReason)
    return { kind = "slider", reason = scopeReason, enabled = function() return FontCanEdit(P) end,
        beforeBind = function(control)
            control:SetValueFormatter(function(v)
                v = P.NormalizeBaselineOffset(v)
                if v > 0 then return "+" .. tostring(v) .. " px" end
                return tostring(v) .. " px"
            end)
        end,
        row = { "slider", "text_style.baseline", 0, { "Baseline", -4, 4, 1, 300 },
            get = function() return P.NormalizeBaselineOffset(GP.FontScopeGet("fontBaselineOffset", 0)) end, customSetReason = FONT_COMPOSITE,
            set = function(v) P.SetFontAndApply("fontBaselineOffset", P.NormalizeBaselineOffset(v), "MSUF2_FONT_BASELINE") end,
            meta = Meta("text_style.baseline", "setting", { step = 1, roundStep = true }), domain = "global",
            tip = Specs.Tip("Baseline", "Shifts name, health and power text up (+) or down (-) by up to 4 px on top of their own offsets. "
                .. "Handy when a font sits too high or low.") } }
end)

-- id, page path, label, value list (an export of the page), kind of text, help.
for _, def in ipairs({
    { "colors.player.name", "colors.player_name", "Player Name Color", "NameColorValues", "name",
        "Class Color tints player character names only; NPC names follow NPC / Boss Name Color. Custom Color gives every name one color." },
    { "colors.npc.name", "colors.npc_name", "NPC / Boss Name Color", "NPCColorValues", "npc",
        "Colors names of non-player units. NPC / Reaction uses hostile, neutral and "
            .. "friendly colors; Class Color uses the NPC's class and falls back to reaction." },
    { "colors.color.health.text.by.health", "colors.colorHealthTextByHealth", "HP Text Color", "HealthColorValues", "hp",
        "Health Gradient colors the health text by current health, using the health bar's gradient colors. Class Color uses the unit's class color." },
    { "colors.color.power.text.by.type", "colors.colorPowerTextByType", "Power Text Color", "PowerColorValues", "power" },
}) do
    local id, path, label, list, kind, help = def[1], def[2], def[3], def[4], def[5], def[6]
    FontRow(id, function(P, GP, _, Meta, scopeReason)
        return { kind = "dropdown", reason = scopeReason, enabled = function() return FontCanEdit(P) end,
            row = { "dropdown", path, nil, { label, P[list], 280 },
                get = function() return GP.FontTextColorModeGetFor(GP.CurrentFontScope(), kind) end, customSetReason = FONT_COMPOSITE,
                set = function(v) GP.FontTextColorModeSetFor(GP.CurrentFontScope(), kind, v) end,
                meta = Meta(path), domain = "global", tip = help and Specs.Tip(label, help) or nil } }
    end)
end

-- Name shortening: the four methods share one editor; a unit's scope edits its own unit name keys, a group scope its own
-- group name fields (P.GroupName, as the Fonts page shows them).
local function NameShortened(P, GP, group)
    if group then return P.GroupName.Enabled() end
    return GP.FontScopeGet("shortenNames", false, "shortenNames") and true or false
end
local function NameEditor(P, GP, group)
    local name = P.GroupName
    if group then return P.NameFormatEditor(name.Enabled, name.Side, name.Chars, name.NoEllipsis) end
    return P.NameFormatEditor(
        function() return NameShortened(P, GP) end,
        function() return GP.FontScopeGet("shortenNameClipSide", "LEFT") end,
        function() return tonumber(GP.FontScopeGet("shortenNameMaxChars", 6)) or 6 end,
        function() return not GP.FontScopeGet("shortenNameShowDots", true) end)
end
local function LimitReason(P, GP, scopeReason, group)
    return M.Widgets.ReasonChain(scopeReason, function()
        if not P.NameFormatHasLimit(NameShortened(P, GP, group)) then return P.NameFormatLimitReason() end
    end)
end
local function LimitGate(P, GP, group)
    return P.CurrentFontScopeCanEdit() and P.NameFormatHasLimit(NameShortened(P, GP, group))
end
-- The page hides its own Shorten switch; the part's switch row stands for the format choice, as the page's row does.
for _, id in ipairs({ "name.shortening.format", "name.shortening.enabled" }) do
FontRow(id, function(P, GP, VT, Meta, scopeReason, group)
    local editor = NameEditor(P, GP, group)
    return { kind = "dropdown", dependents = true, reason = scopeReason, enabled = function() return FontCanEdit(P) end,
        row = { "dropdown", "name_shortening.format", nil, { "Name format", VT(
            "FULL", "Full name", "CUT", "Shorten to length",
            "ABBREV", "Abbreviate words", "ABBREV_CUT", "Abbreviate and shorten"), 430 },
            get = editor.GetMode, set = editor.SetMode,
            customSetReason = "Updates the name format and its length, clipping and ellipsis settings together.",
            meta = Meta("name_shortening.format"), domain = "global",
            tip = Specs.Tip("Name format", "Choose a method, then use Max name length for limited names. Abbreviated words keep the last word. "
                .. "The preview follows every change.") } }
end)
end
FontRow("name.shortening.style", function(P, GP, VT, Meta, scopeReason, group)
    local editor = NameEditor(P, GP, group)
    return { kind = "segment", reason = LimitReason(P, GP, scopeReason, group), enabled = function() return LimitGate(P, GP, group) end,
        row = { "segment", "name_shortening.style", nil,
            { "Truncation style", VT("LEFT", "Keep end (last letters)", "RIGHT", "Keep start (first letters)"), 430 },
            get = editor.GetSide, customSetReason = FONT_NAMES, set = editor.SetSide,
            meta = Meta("name_shortening.style"), domain = "global",
            tip = Specs.Tip("Truncation style", "Chooses which side of a long name is cut. Keep end drops the front, "
                .. "which helps when many names start the same way.") } }
end)
FontRow("name.shortening.max.length", function(P, GP, _, Meta, scopeReason, group)
    local editor = NameEditor(P, GP, group)
    local min = group and P.GroupName.MIN or 4
    return { kind = "slider", reason = LimitReason(P, GP, scopeReason, group), enabled = function() return LimitGate(P, GP, group) end,
        beforeBind = group and function(control) control:SetValueFormatter(P.GroupName.Format) end or nil,
        row = { "slider", "name_shortening.max_length", min, { "Max name length", min, 30, 1, 300 },
            get = editor.GetMax, customSetReason = FONT_NAMES, set = editor.SetMax,
            meta = Meta("name_shortening.max_length", "setting", { step = 1, roundStep = true }), domain = "global",
            tip = Specs.Tip("Max name length", "About how many letters of a name stay visible before it is cut. "
                .. "Names with wide letters may show a little less.") } }
end)
-- The surname choice (a client whose characters carry one; the page lists it on the shared scope only). The page repaints
-- its own name preview after the write; the editor has no such page preview.
FontRow("name.shortening.character.name.parts", function(P, _, _, Meta)
    local parts = P.CharacterNameParts
    return { kind = "segment", row = { "segment", "name_shortening.character_name_parts", nil,
        { "Character names (all frames)", parts.values, 430 },
        get = parts.Get, customSetReason = FONT_NAMES, set = parts.Set,
        meta = Meta("name_shortening.character_name_parts"), domain = "global" } }
end)
FontRow("name.shortening.no.ellipsis", function(P, GP, _, Meta, scopeReason, group)
    local editor = NameEditor(P, GP, group)
    return { kind = "toggle", reason = LimitReason(P, GP, scopeReason, group), enabled = function() return LimitGate(P, GP, group) end,
        row = { "flowToggle", "name_shortening.no_ellipsis", nil, { "No Ellipsis (truncate without ..)" },
            get = editor.GetNoEllipsis, customSetReason = FONT_NAMES, set = editor.SetNoEllipsis,
            meta = Meta("name_shortening.no_ellipsis"), domain = "global",
            tip = Specs.Tip("No Ellipsis (truncate without ..)", "Shortened names end at the cut without the .. marker. "
                .. "Only names that are actually too long are affected.", TIP_TOGGLE) } }
end)
