local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema, W = M.EditorSpecs, M.ControlSchema, M.Widgets

-- Spec family: the Whole frame switch, Health, Absorb and heal prediction, Borders and highlights.
-- Each row is the Schema row its 7.0 page bound, minus its card position: the Basics, Boss and Arena layout and Boss target
-- highlight rows live here, the power border in Model/MSUF_Menu2_Model_UnitVisual_Power.lua, the shared Bars rows in
-- Model/MSUF_Menu2_Model_Bars*.lua; tools/tests/menu_editor_spec_equiv.lua holds each one to its control.
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_Health.lua"
local BarsRow, ScopeReason, ChainReason = Specs.Bars.Row, Specs.Bars.ScopeReason, Specs.Bars.ChainReason

-- ---------------------------------------------------------------------------------------------------------------
-- Whole frame and the Basics rows of the unit page.
-- ---------------------------------------------------------------------------------------------------------------

-- The frame switch stays reachable while the frame is off. Its tip is the one W.SectionSwitch gives every section switch:
-- the label alone.
local function EnabledRow(ctx, unit)
    local UP = M.UnitPage
    return { "sectionSwitch", "enabled", true, { "Enable", "Enable" }, tip = Specs.Tip("Enable"),
        get = function() return UP.ReadBool(unit, "enabled", true) end,
        write = { call = UP.SetBool, args = { "MSUF2_FRAME_ENABLED", { preview = true } }, after = function() M.Refresh(ctx) end },
        --[[schema setter: UnitSections.1]]
        meta = UP.SettingMeta(ctx, "basics.enabled", unit, "enabled"), scope = unit }
end
Specs.AddRow("unit.basics.enabled", function(env)
    return { kind = "toggle", alwaysOn = true, frameSwitch = true, dependents = true, row = EnabledRow(env.ctx, env.unit) }
end)
-- The list switch of the Whole frame part: the same row, stays on while the frame is off. The list repaints the selection
-- itself, so the write carries no refresh of its own.
Specs.AddPresence("unit.basics.enabled", { enabled = function() return true end,
    row = function(ctx, unit)
        local row = EnabledRow(ctx, unit)
        row.write.after = nil
        return row, "toggle"
    end })

-- The Enable button of the disabled-frame notice. Focus Target has no setting of its own to write: it turns its
-- Focus parent on first.
Specs.AddRow("unit.basics.enable_now", function(env)
    local UP, ctx, unit = M.UnitPage, env.ctx, env.unit
    local function Meta()
        local meta = UP.ControlMeta(ctx, "basics.enable_now", unit ~= "focustarget" and "setting" or "action")
        meta.label, meta.kind = "Enable", "button"
        if unit == "focustarget" then
            meta.actionKey = "enable_focus_target_frame"
            return meta
        end
        meta.settingKey = unit .. ".enabled"
        meta.command = { kind = "toggle", valueKind = "boolean",
            get = function() return UP.ReadBool(unit, "enabled", true) end,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            write = { virtual = true, call = UP.SetBool, strictBoolean = true, args = { "MSUF2_FRAME_ENABLED", { preview = true } } }
                --[[schema setter: H4.UnitSections.6]] }
        return meta
    end
    return { kind = "button", alwaysOn = true, frameSwitch = true,
        row = { "button", "enable_now", nil, { "Enable" } },
        spec = function()
            local meta = Meta()
            local spec = { id = meta.controlId, kind = "button", labelKey = "Enable", settingPath = meta.settingKey,
                scope = unit, applyDomain = "unit", meta = meta, actionKey = meta.actionKey,
                setting = Schema.FromMeta(meta) }
            if meta.command then
                spec.get, spec.write = meta.command.get, meta.command.write
                spec.customSetReason = meta.command.customSetReason
            end
            return spec
        end,
        enabled = function() return true end,
        action = function()
            local function EnableFrame()
                if unit == "focustarget" and not UP.ReadBool("focus", "enabled", true) then
                    UP.SetBool("focus", "enabled", true, "MSUF2_FOCUSTARGET_PARENT_ENABLED", { preview = true })
                end
                UP.SetBool(unit, "enabled", true, "MSUF2_FRAME_ENABLED", { preview = true })
            end
            if unit == "focustarget" then
                -- Two units change: a source that names one of them would restore that one only.
                M.RunWithHistory(M.Tr("Enable Focus"), "menu:enable_focus", EnableFrame)
            else
                EnableFrame()
            end
            M.RequestOrRefresh(ctx, "frame-basics-enable-now")
        end }
end)

-- Boss and Arena frames only (the page builds the switch for those two units).
Specs.AddRow("unit.basics.right_click_focus_in_combat", function(env)
    local UP, ctx, unit = M.UnitPage, env.ctx, env.unit
    return { kind = "toggle",
        row = { "toggle", "rightClickFocusInCombat", false, { "Right-click focus in combat" },
            meta = UP.SettingMeta(ctx, "basics.right_click_focus_in_combat", unit, "rightClickFocusInCombat"), scope = unit,
            reason = "MSUF2_COMBAT_RIGHT_CLICK_FOCUS", unit = unit, domain = "layout",
            tip = Specs.Tip("Right-click focus in combat",
                "In combat, right-click this unit frame to set that unit as your focus. Out of combat, right-click opens the context menu.",
                Specs.TipOpts.right) } }
end)

-- Keeps Blizzard's native frame. It sets what Blizzard shows instead of the MSUF frame, so it stays reachable while the frame
-- is off (outsideFrame); Pet Target has no native frame to keep. The committed catalog lists Pet Target's switch without a
-- section (the search index has no row for it), so there the generators keep the page's registration (pageProjection). A
-- change asks for a reload.
-- Core functions resolved once at load.
local Core = { ShowReloadPopup = MSUF.Require("MSUF_ShowReloadRecommendedPopup", FILE) }
local function BlizzardFrameTip(unit)
    if unit == "pettarget" then return M.Format("Blizzard has no native Pet Target frame.") end
    local tooltip = M.Format("Turning an MSUF unit frame off hides it completely — Blizzard's frame stays hidden by default. " ..
        "Turn this on to keep Blizzard's native frame active (alone or alongside MSUF). A UI reload is required.")
    if unit == "player" and MSUF.Client.IsRetail and not MSUF.Client.IsForever then
        tooltip = tooltip .. " " .. M.Format(
            "A Blizzard castbar locked to the player frame keeps that frame visible. Unlock the castbar in Blizzard Edit Mode to hide the frame.")
    elseif unit == "targettarget" then
        tooltip = tooltip .. " " .. M.Format("Blizzard Target of Target is a child of Blizzard Target, so both native frames must remain active.")
    elseif unit == "focustarget" then
        tooltip = tooltip .. " " .. M.Format("Blizzard Focus Target is a child of Blizzard Focus, so both native frames must remain active.")
    elseif unit == "pet" then
        tooltip = tooltip .. " " .. M.Format("At its default position, Blizzard's pet frame is attached to Blizzard's player frame, " ..
            "so both native frames stay active. To hide Blizzard's player frame, move the pet frame in Blizzard Edit Mode and reload the UI.")
    end
    return tooltip
end
Specs.AddRow("unit.basics.force_blizzard_frame", function(env)
    local UP, unit = M.UnitPage, env.unit
    local function Read() return UP.ReadBool(unit, "useBlizzardFrame", false) end
    if env.summary then return { kind = "toggle", reader = Read } end
    local ReadBool, SetBool, label = UP.ReadBool, UP.SetBool, UP.UnitTopLabel(unit)
    local row = { "switch", "useBlizzardFrame", false, { "Force Blizzard frame on" },
        get = Read,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", write = { call = SetBool,
            accept = function(v)
                return unit ~= "pettarget" and ReadBool(unit, "useBlizzardFrame", false) ~= (v == true)
            end,
            args = { "MSUF2_BLIZZARD_FRAME_OWNERSHIP", { preview = false } },
            after = function()
                Core.ShowReloadPopup(M.Format("%s Blizzard frame ownership", label))
            end
        } --[[schema setter: H4.UnitSections.5]],
        meta = UP.SettingMeta(env.ctx, "basics.force_blizzard_frame", unit, "useBlizzardFrame"), scope = unit,
        tip = Specs.Tip("Force Blizzard frame on", BlizzardFrameTip(unit), Specs.TipOpts.right) }
    return { kind = "toggle", alwaysOn = true, outsideFrame = true, enabled = function(u) return u ~= "pettarget" end, row = row,
        pageProjection = unit == "pettarget" or nil }
end)

-- Health Color Scheme: All frames follows the shared scheme (the choice names the scheme in force), or the frame picks one.
local HEALTH_COLOR = { labels = { class = "Class / Reaction", gradient = "Health Gradient",
    healthclassic = "Green to red", classred = "Class to red", unified = "Unified Color", dark = "Dark Mode" },
    aliases = {}, options = { { value = "GLOBAL", text = "Use Global" } } }
for _, mode in ipairs({ "class", "gradient", "unified", "dark", "healthclassic", "classred" }) do
    HEALTH_COLOR.aliases[mode], HEALTH_COLOR.aliases[mode:upper()] = mode, mode
    HEALTH_COLOR.options[#HEALTH_COLOR.options + 1] = { value = mode, text = HEALTH_COLOR.labels[mode] }
end
local function NormalizeHealthColorMode(value)
    if value == nil or value == "GLOBAL" then return nil end
    if type(value) ~= "string" then return nil end
    return HEALTH_COLOR.aliases[value] or HEALTH_COLOR.aliases[value:lower()]
end
function HEALTH_COLOR.Options()
    local labels, g = HEALTH_COLOR.labels, M.UnitPage.GetGeneral()
    local mode = g and g.barMode
    if type(mode) == "string" then mode = mode:lower() end
    if not labels[mode] then
        mode = g and g.useClassColors == true and "class" or "dark"
    end
    if mode == "gradient" and g and g.enableHealthGradient == false then mode = "class" end
    HEALTH_COLOR.options[1].text = M.Format("Same as All frames (%s)", M.Tr(labels[mode] or labels.dark))
    HEALTH_COLOR.options[1].shown = labels[mode] or labels.dark
    return HEALTH_COLOR.options
end
local function HealthColorRow(ctx, unit, width)
    local UP = M.UnitPage
    local GetConf = UP.GetConf
    return { "dropdown", "healthColorMode", "GLOBAL", { "Health color scheme", HEALTH_COLOR.Options, width },
        get = function()
            return NormalizeHealthColorMode(GetConf(unit).healthColorMode) or "GLOBAL"
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", write = {
            source = function() return GetConf(unit) end, convert = NormalizeHealthColorMode,
            after = function()
                M.RequestUnitDomains(unit, "MSUF2_HEALTH_COLOR_MODE", { preview = true, colors = true })
                M.Refresh(ctx)
            end
        } --[[schema setter: H4.UnitSections.1]],
        tip = Specs.Tip("Health color scheme", "Same as All frames, or a color scheme for this frame only.",
            Specs.TipOpts.right),
        meta = UP.SettingMeta(ctx, "basics.health_color_mode", unit, "healthColorMode"), scope = unit }
end
-- Health textures inherit through an absent key.
local function TextureDefault(unit, item)
    if item[4] == "Power" then return M.GlobalBarsParts.FollowedPowerTexture(unit) end
end
-- The empty choice follows shared media. The HP background inherits the local
-- foreground if All frames has no background texture of its own.
local function TextureRow(env, item)
    local UP, unit = M.UnitPage, env.unit
    local field, path, title = item[1], "basics." .. item[2], item[3]
    local function DefaultChoice()
        local general, bars = UP.GetGeneral(), UP.GetBars()
        local foreground = general.barTexture
        local background = general.barBackgroundTexture or general.barBgTexture
        local shared = foreground
        if field == "healthBarBackgroundTexture" then
            shared = background
            if not shared or shared == "" then shared = UP.GetConf(unit).healthBarTexture or foreground end
        elseif field == "powerBarTexture" then
            shared = bars.powerBarTexture
            if not shared or shared == "" then shared = foreground end
        elseif field == "powerBarBgTexture" then
            shared = bars.powerBarBgTexture
            if not shared or shared == "" then shared = background end
            if not shared or shared == "" then shared = foreground end
        end
        if type(shared) ~= "string" or shared == "" then shared = "Blizzard" end
        return { value = "", text = M.Format("Same as All frames (%s)", shared), shown = shared }
    end
    local function Choices() return M.StatusBarTextureItems(DefaultChoice().text) end
    local row = { "dropdown", field, "", { title, Choices, env.width },
        get = function() return UP.GetConf(unit)[field] or "" end,
        set = function(value)
            UP.GetConf(unit)[field] = value ~= "" and value or TextureDefault(unit, item)
            M.RequestUnitDomains(unit, "MSUF2_HEALTH_TEXTURE", { preview = true, applyUnit = true, power = item[4] == "Power" })
        end,
        customSetReason = "An empty media choice restores the shared texture.",
        meta = UP.SettingMeta(env.ctx, path, unit, field), scope = unit }
    return { kind = "dropdown", row = row, values = Choices, enabled = item[4] == "Power" and Specs.UnitPowerOn or nil, reason = true,
        previewChoice = function(conf, value) conf[field] = value ~= "" and value or TextureDefault(unit, item) end,
        beforeBind = function(widget) widget._msuf2EmptyChoice = DefaultChoice end }
end

local MEDIA = {
    { "healthBarTexture", "health_texture", "Health bar texture", "Health" },
    { "healthBarBackgroundTexture", "health_background_texture", "Background texture", "Health" },
    { "powerBarTexture", "power_texture", "Power bar texture", "Power" },
    { "powerBarBgTexture", "power_background_texture", "Power background texture", "Power" },
}
for _, item in ipairs(MEDIA) do
    Specs.AddRow("unit.basics." .. item[2], function(env) return TextureRow(env, item) end)
end

-- Fill Direction merges the fill axis (verticalFillBars) with the in-axis direction (reverseFillBars) into one control. Compiled
-- by CompileUnitHealth/CompileUnitPower (MSUF_UF_Config.lua) and applied via the SetOrientation + SetReverseFill blocks in the
-- Health/Power elements.
local FILL_DIRECTION = {
    options = { { value = "lr", text = "Left to Right" }, { value = "rl", text = "Right to Left" },
        { value = "bt", text = "Bottom to Top" }, { value = "tb", text = "Top to Bottom" } },
    state = { lr = { reverse = false, vertical = false }, rl = { reverse = true, vertical = false },
        bt = { reverse = false, vertical = true }, tb = { reverse = true, vertical = true } },
}
local function HealthDirection(conf, reverseKey)
    if conf.verticalFillBars then return conf[reverseKey] and "tb" or "bt" end
    return conf[reverseKey] and "rl" or "lr"
end
local function DirectionRow(env, group, power)
    local unit, ctx = env.unit, env.ctx
    local kind = group and unit:sub(4)
    local function Conf()
        if group then return M.GroupPage.Conf(kind) end
        return M.UnitPage.GetConf(unit)
    end
    local reverse = group and "reverseFill" or "reverseFillBars"
    local key = power and "powerFillDirection" or group and reverse or "verticalFillBars"
    local path = power and "basics.power_fill_direction" or "basics.fill_direction"
    local function Choices()
        local direction = HealthDirection(Conf(), reverse)
        local choices = { { value = "health", text = M.Tr("Same as Health bar") } }
        for _, option in ipairs(FILL_DIRECTION.options) do
            if option.value == direction then choices[1].text = M.Format("Same as Health bar (%s)", M.Tr(option.text)) end
            choices[#choices + 1] = option
        end
        return choices
    end
    local function ApplyDirection(conf, value)
        local state = FILL_DIRECTION.state[value]
        if power then
            conf[key] = state and value or nil
        elseif state then
            conf.verticalFillBars, conf[reverse] = state.vertical, state.reverse
        else
            return false
        end
        return true
    end
    local values = power and Choices or FILL_DIRECTION.options
    local row = { "dropdown", key, power and "health" or "lr", { "Fill direction", values, env.width },
        scope = group and "group" or unit, domain = group and "visual" or nil,
        meta = group and M.GroupPage.ControlMeta(ctx, "field." .. key) or M.UnitPage.SettingMeta(ctx, path, unit, key),
        get = function()
            local conf = Conf()
            if power then return FILL_DIRECTION.state[conf[key]] and conf[key] or "health" end
            return HealthDirection(conf, reverse)
        end,
        customSetReason = "Apply both direction flags together or clear the independent power direction.",
        set = function(value)
            if not ApplyDirection(Conf(), value) then return false end
            if group then
                M.GroupPage.QueueGF(kind, "visual")
            else
                M.RequestUnitDomains(unit, "MSUF2_FILL_DIRECTION", { preview = true, power = true, applyUnit = true })
            end
            M.Refresh(ctx)
        end }
    if not power then
        row.companionWrites = group and Schema.GroupKeys("verticalFillBars").keys or { unit .. ".reverseFillBars" }
    end
    local gate = power and (group and Specs.GroupPowerOn or Specs.UnitPowerOn) or nil
    row.meta.keywords = power and "power fill direction mana energy resource" or "hp fill direction health reverse fill direction"
    row.tip = Specs.Tip("Fill direction", power and "Power bar fill direction" or "Health bar fill direction", Specs.TipOpts.right)
    return { kind = "dropdown", values = values, row = row, reason = true, enabled = gate, previewChoice = ApplyDirection }
end
local GROUP_FIELD = "menu2.gf_layout.group.field."
Specs.AddRow("unit.basics.fill_direction", function(env) return DirectionRow(env, false, false) end)
Specs.AddRow("unit.basics.power_fill_direction", function(env) return DirectionRow(env, false, true) end)
Specs.AddRow(GROUP_FIELD .. "reversefill", function(env) return DirectionRow(env, true, false) end)
Specs.AddRow(GROUP_FIELD .. "powerfilldirection", function(env) return DirectionRow(env, true, true) end)
Specs.AddRow("unit.basics.health_color_mode", function(env)
    local row = HealthColorRow(env.ctx, env.unit, env.width)
    return { kind = "dropdown", values = row[4][2], row = row, beforeBind = row.beforeBind, reason = true }
end)

local HP_DIVISIONS = {
    { value = "off", text = "Off" }, { value = "marks", text = "10% marks" },
    { value = "split", text = "Small gaps" }, { value = "wide", text = "Wide gaps" },
}
-- Keep boolean profiles and their section copy/reset keys intact.
local function HealthDivision(value)
    if value == "split" or value == "wide" then return value end
    return value == "marks"
end
local function PreviewDivision(conf, value) conf.healthTenths = HealthDivision(value) end
local TENTHS = {
    { "healthTenths", "health_tenths", "10 HP segments", "Health" },
    { "powerTenths", "power_tenths", "10 power segments", "Power" },
    { "resourceTenths", "resource_tenths", "10 resource segments", "Class resource" },
}
local function AddBarSetting(part, unit, item, kind, section)
    local id = "menu2.uf_" .. unit .. ".unit.basics." .. item[2]
    part.settings[#part.settings + 1] = { key = id, control = id, page = "uf_" .. unit,
        kind = kind, savedKey = unit .. "." .. item[1], group = "look", section = section or "frame_basics",
        label = item[3], divisionPart = item[4], scalarReset = section ~= nil or item[1] == "powerFillDirection" or item[1] == "powerTenths",
        factoryValue = section and TextureDefault(unit, item),
        barField = section and item[4] == "Health" and item[1] or nil }
end
function Specs.AddBarSettings(part, unit, section)
    for _, option in ipairs(TENTHS) do
        if option[1] ~= "resourceTenths" or unit == "player" then
            AddBarSetting(part, unit, option, option[1] == "healthTenths" and "dropdown" or "toggle")
        end
    end
    AddBarSetting(part, unit, { "powerFillDirection", "power_fill_direction", "Fill direction", "Power" }, "dropdown")
    for _, item in ipairs(MEDIA) do AddBarSetting(part, unit, item, "dropdown", section) end
end
local function ReadDivisions(mode)
    if mode == "split" or mode == "wide" then return mode end
    return mode == true and "marks" or "off"
end
function Specs.AddGroupBarSettings(scope, add)
    if scope == "priority" then return end
    local function Field(part, key, label, kind)
        add(part, { key = "gf_" .. scope .. "." .. key, control = GROUP_FIELD .. key:lower(),
            page = "gf_layout", section = "layout", kind = kind, label = label, group = "look" })
    end
    Field("Health", "healthTenths", "10 HP segments", "dropdown")
    Field("Power", "powerFillDirection", "Fill direction", "dropdown")
    Field("Power", "powerTenths", "10 power segments", "toggle")
end
Specs.AddRow(GROUP_FIELD .. "healthtenths", function(env)
    local group, gp = env.unit:sub(4), M.GroupPage
    return { kind = "dropdown", values = HP_DIVISIONS, previewChoice = PreviewDivision,
        row = { "dropdown", "healthTenths", "off", { "10 HP segments", HP_DIVISIONS, env.width },
            scope = "group", domain = "visual", meta = gp.ControlMeta(env.ctx, "field.healthTenths"),
            get = function() return ReadDivisions(gp.Conf(group).healthTenths) end,
            customSetReason = "Keep the same boolean marks and gap modes as unit frames.",
            set = function(value)
                gp.Conf(group).healthTenths = HealthDivision(value)
                gp.QueueGF(group, "visual")
                MSUF.RoundedSurfaceKit.RefreshHealthDivisions(env.unit)
            end } }
end)
local function RegisterUnitDivisionRows()
    local UNIT_HP_DIVISIONS = {}
    for i, item in ipairs(HP_DIVISIONS) do UNIT_HP_DIVISIONS[i] = item end
    UNIT_HP_DIVISIONS[#UNIT_HP_DIVISIONS + 1] = { value = "angled", text = "Slanted segments" }
    local function UnitDivision(value)
        return value == "angled" and value or HealthDivision(value)
    end
    local function PreviewUnitDivision(conf, value) conf.healthTenths = UnitDivision(value) end
    for _, option in ipairs(TENTHS) do
        local key, path, title = option[1], "basics." .. option[2], option[3]
        Specs.AddRow("unit." .. path, function(env)
            local unit, UP = env.unit, M.UnitPage
            if key == "healthTenths" then
                local row = { "dropdown", key, "off", { title, UNIT_HP_DIVISIONS, env.width },
                    get = function()
                        local mode = UP.GetConf(unit).healthTenths
                        return mode == "angled" and mode or ReadDivisions(mode)
                    end,
                    write = { call = M.SetUnitValue, convert = UnitDivision, args = { "MSUF2_BAR_TENTHS", { preview = true } },
                        after = function() MSUF.RoundedSurfaceKit.RefreshHealthDivisions(unit) end },
                    tip = Specs.Tip(title, "Mark each 10% with a line or split the health bar into ten sections with gaps.", Specs.TipOpts.right),
                    meta = UP.SettingMeta(env.ctx, path, unit, key), scope = unit }
                return { kind = "dropdown", values = UNIT_HP_DIVISIONS, previewChoice = PreviewUnitDivision, row = row, reason = true }
            end
            local row = { "toggle", key, false, { title, 0, 0, env.width },
                get = function() return UP.ReadBool(unit, key, false) end,
                write = { call = UP.SetBool, args = { "MSUF2_BAR_TENTHS", { preview = true } }, after = function()
                    if key == "resourceTenths" then
                        MSUF.Require("MSUF_Menu2_ApplyService", FILE).RequestClassPowerDomains("MSUF2_BAR_TENTHS", { full = true })
                    else
                        MSUF.TextureLayer.Refresh(unit)
                    end
                end },
                tip = Specs.Tip(title, "Marks every 10% without changing the fill. Combo points and runes keep their own count.", Specs.TipOpts.right),
                meta = UP.SettingMeta(env.ctx, path, unit, key), scope = unit }
            return { kind = "toggle", row = row, reason = true, enabled = key == "powerTenths" and Specs.UnitPowerOn or nil }
        end)
    end
end
RegisterUnitDivisionRows()

-- Pet only: paint the Pet health bar with the player's class color (7.0 showed it beside Health Color Scheme). The Colors
-- page keeps its own switch for the same saved key (Public/MSUF_Menu2_Colors_Frames.lua, AdvancedColors.7).
Specs.AddRow("unit.basics.use_player_class_color", function(env)
    local UP, ctx, unit = M.UnitPage, env.ctx, env.unit
    return { kind = "toggle",
        row = { "toggle", "petFrameUsePlayerClassColor", false, { "Player Class Color" },
            get = function() return UP.GetGeneral().petFrameUsePlayerClassColor == true end,
            write = { source = UP.GetGeneral, boolean = true,
                call = function(record, key, value) record[key] = MSUF.ProfileFields.SwitchValue(record, key, value, false) end,
                after = function()
                    M.RequestUnitDomains("pet", "MSUF2_PET_PLAYER_CLASS_COLOR", { preview = true })
                    if M.Refresh then M.Refresh(ctx) end
                end } --[[schema setter: UnitSections.4]],
            tip = Specs.Tip("Use player's class color for Pet Frame",
                "Colors the Pet health bar with your class color while its Health Color Scheme is Class / Reaction.", Specs.TipOpts.right),
            meta = UP.SettingMeta(ctx, "basics.use_player_class_color", "general", "petFrameUsePlayerClassColor"), scope = unit } }
end)

-- The frame's own One color (healthBarColorR/G/B): set, it wins over the All frames color; unset, the row shows and follows that
-- shared color (general.unifiedBar*). Offered while the frame's effective scheme is Unified; the power bar keeps the shared color.
local OWN_HEALTH_COLOR = { "healthBarColorR", "healthBarColorG", "healthBarColorB" }
Specs.AddRow("unit.basics.health_color", function(env)
    local UP, unit = M.UnitPage, env.unit
    local function Unified() return Specs.EffectiveHealthMode(unit) == "unified" end
    return { kind = "color", enabled = Unified, value = { "Health color scheme", "Unified Color" },
        row = { "color", "healthBarColor", nil, { "Health bar color" }, setting = Schema.Fields({ unit }, OWN_HEALTH_COLOR),
            get = function() return M.ColorsPage.OwnHealthRGB(unit) end,
            set = function(r, g, b)
                local conf = UP.GetConf(unit)
                conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB = r, g, b
                M.RequestUnitDomains(unit, "MSUF2_HEALTH_OWN_COLOR", { preview = true, colors = true })
            end,
            customSetReason = "Writes the three color channels together.",
            tip = Specs.Tip("Health bar color", "A color for this frame only. Without one, it uses the color of all frames.",
                Specs.TipOpts.right),
            meta = UP.SettingMeta(env.ctx, "basics.health_color", unit, "healthBarColorR"), scope = unit } }
end)

-- Health loss, Heal and Fill edge: how health shows damage, healing and any change (kind, label, path, default, hover text,
-- search words). A pick previews the style on the frame (the page's SetOnOptionSelected), and search finds the dropdowns by
-- the names of the toggles they replaced. Writes stay schema-derived; an unset style reads through the legacy fill switches.
local HEALTH_CHANGE_ROWS = {
    { "loss", "Health loss", "basics.health_loss_style", "instant",
        "How health shows damage. Open the list to watch each style. The ::: button on this card sets the colors the styles use.",
        "smooth fill chunked health loss ember trail damage animation falling flash sparks liquid magma lava" },
    { "gain", "Heal", "basics.health_gain_style", "none", "How health shows healing. Works with every loss style.",
        "heal highlight heal flash healing animation golden glow light sweep heal preview" },
    { "edge", "Fill edge", "basics.health_edge_style", "none",
        "A short accent on the fill edge whenever health changes, for damage and heals alike.",
        "fill edge flare splash health change animation" },
}
for _, info in ipairs(HEALTH_CHANGE_ROWS) do
    Specs.AddRow("unit." .. info[3], function(env)
        local UP, ctx, unit = M.UnitPage, env.ctx, env.unit
        local Shared = M.UnitSectionsShared
        local kind, key = info[1], Shared.HealthChangeKey(info[1])
        local choices = Shared.HealthChangeChoices(kind, function() return UP.GetConf(unit) end)
        local meta = UP.SettingMeta(ctx, info[3], unit, key)
        meta.keywords = info[6]
        return { kind = "dropdown", values = choices, onOptionSelected = Shared.PlayHealthChangeDemo, reason = true,
            row = { "dropdown", key, info[4], { info[2], choices, env.width },
                get = function() return Shared.HealthChangeStyle(UP.GetConf(unit), kind) end,
                tip = Specs.Tip(info[2], info[5], Specs.TipOpts.right),
                meta = meta, scope = unit,
                reason = "MSUF2_HEALTH_CHANGE_STYLE", unit = unit, domain = "background" } }
    end)
end

-- ---------------------------------------------------------------------------------------------------------------
-- Power bar border (two rows of the Power Bar section, listed under Borders and highlights). The page's own border
-- functions (Model/MSUF_Menu2_Model_UnitVisual_Power.lua, UP.PowerBorder) read and write it.
-- ---------------------------------------------------------------------------------------------------------------

local POWER_OPTS = { power = true, preview = true }

-- The power rows wait for the Power switch.
local function PowerOn(unit) return M.UnitPage.ReadBool(unit, "showPowerBar", true) end
local function PowerReason(unit)
    return W.TurnOnReason("Show power bar", function() return PowerOn(unit) end)
end
local function PowerBorderMeta(ctx, unit, key)
    local meta = M.UnitPage.SettingMeta(ctx, "power." .. key, unit, key)
    -- SetSynced writes both player and bars, so a player-only history step would lose the shared outline.
    if unit == "player" then meta.historyScope = false end
    return meta
end

Specs.AddRow("unit.power.powerbarborderenabled", function(env)
    local UP, ctx, unit = M.UnitPage, env.ctx, env.unit
    local Border = UP.PowerBorder
    return { kind = "toggle", dependents = true, reason = PowerReason(unit),
        enabled = function() return PowerOn(unit) end,
        row = { "toggle", "powerBorder", false, { "Power bar border" },
            get = function() return Border.Enabled(unit) end,
            companionWrites = { "bars.detachedPowerBarOutline", unit .. ".powerBarBorderThickness" },
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            set = function(value)
                if unit ~= "player" or UP.GetConf(unit).powerBarDetached ~= true then
                    UP.SetBool(unit, "powerBarBorderEnabled", value, "MSUF2_POWER_BORDER", POWER_OPTS)
                    return
                end
                local thickness = Border.Thickness(unit)
                if value and thickness <= 0 then
                    thickness = tonumber(UP.GetConf(unit).powerBarBorderThickness) or 1
                    if thickness <= 0 then thickness = 1 end
                end
                Border.SetSynced(unit, value and thickness or 0, "MSUF2_POWER_BORDER")
            end,
            scope = unit, meta = PowerBorderMeta(ctx, unit, "powerBarBorderEnabled") } }
end)

Specs.AddRow("unit.power.powerbarborderthickness", function(env)
    local UP, ctx, unit = M.UnitPage, env.ctx, env.unit
    local Border = UP.PowerBorder
    local function BorderOn() return Border.Enabled(unit) end
    return { kind = "slider", reason = W.ReasonChain(PowerReason(unit), W.TurnOnReason("Power bar border", BorderOn)),
        enabled = function() return PowerOn(unit) and BorderOn() end,
        -- Player's thickness is also its "Power bar outline" (Specs_Power): each step shows there.
        dependents = unit == "player" or nil,
        row = { "slider", "borderSize", 1, { "Border thickness", 0, unit == "player" and 8 or 6, 1, env.width },
            get = function() return Border.Thickness(unit) end,
            companionWrites = { "bars.detachedPowerBarOutline", unit .. ".powerBarBorderEnabled" },
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            set = function(value)
                if unit == "player" then Border.SetSynced(unit, value, "MSUF2_POWER_BORDER_SIZE")
                else UP.SetNumber(unit, "powerBarBorderThickness", value, "MSUF2_POWER_BORDER_SIZE", POWER_OPTS) end
            end,
            scope = unit, meta = PowerBorderMeta(ctx, unit, "powerBarBorderThickness"),
            roundStep = true } }
end)

-- ---------------------------------------------------------------------------------------------------------------
-- Rows of the shared Bars page (opt_bars) that a unit's parts borrow. The page reads and writes them through its bars
-- scope; the editor row runs the read, the write and the gate inside the unit's bars scope (M.editorBarsScope) with no
-- Bars page built (the kit in Specs/MSUF_Menu2_Specs_Bars.lua, which the gloss rows use too).
-- ---------------------------------------------------------------------------------------------------------------

-- ---- Absorb and heal prediction ------------------------------------------------------------------------------

-- The tab frames the page's search metadata tells apart by identity; the editor has no tabs, so these stand in.
local ABSORB_FRAMES = { positive = {}, negative = {}, heal = {} }
local function SelectAbsorbTab(tab)
    M.globalBarsAbsorbTabSelection = M.globalBarsAbsorbTabSelection or {}
    M.globalBarsAbsorbTabSelection[M.GlobalBarsParts.CurrentBarsScope()] = tab
end
-- tab, control id tail, kind, saved key, default, label, range or nil, page path, apply reason, tip.
local ABSORB = {
    { "positive", "absorb.positive.enabled", "toggle", "enableAbsorbBar", true, "Show positive absorbs", nil,
        "absorb.positive.enabled", "MSUF2_ABSORB_ENABLED",
        "Draws absorb shields on the unit, such as Power Word: Shield, as an overlay on the health bar." },
    { "positive", "absorb.positive.anchor", "dropdown", "absorbAnchorMode", 2, "Anchor", nil,
        "absorb.positive.anchor", "MSUF2_ABSORB_ANCHOR" },
    { "positive", "absorb.positive.height", "slider", "absorbBarHeight", 0, "Bar height (0 = full)", { 0, 100, 1 },
        "absorb.positive.height", "MSUF2_ABSORB_HEIGHT" },
    { "positive", "absorb.positive.offset.y", "slider", "absorbBarOffsetY", 0, "Y", { -100, 100, 1 },
        "absorb.positive.offset_y", "MSUF2_ABSORB_OFFSET" },
    { "positive", "absorb.positive.texture", "dropdown", "absorbBarTexture", "", "Texture", nil,
        "absorb.positive.texture", "MSUF2_ABSORB_TEXTURE" },
    { "positive", "absorb.positive.opacity", "slider", "absorbBarOpacity", 0.75, "Opacity", { 0, 1, 0.05 },
        "absorb.positive.opacity", "MSUF2_ABSORB_OPACITY" },
    { "positive", "absorb.positive.over.absorb", "toggle", "overAbsorbOverlay", false, "Over-absorb overlay", nil,
        "absorb.positive.over_absorb", "MSUF2_OVER_ABSORB_OVERLAY",
        "Adds a shield glow at the end of the health bar when absorbs plus incoming heals cover all of the missing health." },
    { "positive", "absorb.positive.full.health.stripe", "toggle", "fullHealthAbsorbStripe", false, "Full-health absorb stripe", nil,
        "absorb.positive.full_health_stripe", "MSUF2_FULL_HEALTH_ABSORB_STRIPE",
        "Shows a shield glow at the end of the health bar while the unit is at full health and still has an absorb shield." },
    { "negative", "absorb.negative.enabled", "toggle", "healAbsorbEnabled", true, "Show negative heal absorbs", nil,
        "absorb.negative.enabled", "MSUF2_HEAL_ABSORB_ENABLED",
        "Shows heal absorbs, effects that soak up incoming healing before health can rise, as a bar over current health." },
    { "negative", "absorb.negative.anchor", "dropdown", "healAbsorbAnchorMode", 3, "Anchor", nil,
        "absorb.negative.anchor", "MSUF2_HEAL_ABSORB_ANCHOR" },
    { "negative", "absorb.negative.height", "slider", "healAbsorbBarHeight", 0, "Bar height (0 = full)", { 0, 100, 1 },
        "absorb.negative.height", "MSUF2_HEAL_ABSORB_HEIGHT" },
    { "negative", "absorb.negative.offset.y", "slider", "healAbsorbBarOffsetY", 0, "Y", { -100, 100, 1 },
        "absorb.negative.offset_y", "MSUF2_HEAL_ABSORB_OFFSET" },
    { "negative", "absorb.negative.texture", "dropdown", "healAbsorbBarTexture", "", "Texture", nil,
        "absorb.negative.texture", "MSUF2_HEAL_ABSORB_TEXTURE" },
    { "negative", "absorb.negative.opacity", "slider", "healAbsorbBarOpacity", 1, "Opacity", { 0, 1, 0.05 },
        "absorb.negative.opacity", "MSUF2_HEAL_ABSORB_OPACITY" },
    { "heal", "absorb.heal.prediction.enabled", "toggle", "healPredEnabled", false, "Show heal prediction", nil,
        "absorb.heal_prediction.enabled", "MSUF2_HEAL_PRED_ENABLED",
        "Shows incoming heals as a bar on the health bar before they land. Only your own heals count unless Include healing from others is on." },
    { "heal", "absorb.heal.prediction.anchor", "dropdown", "healPredAnchorMode", 3, "Anchor", nil,
        "absorb.heal_prediction.anchor", "MSUF2_HEALPRED_ANCHOR" },
    { "heal", "absorb.heal.prediction.height", "slider", "healPredictionBarHeight", 0, "Bar height (0 = full)", { 0, 100, 1 },
        "absorb.heal_prediction.height", "MSUF2_HEALPRED_HEIGHT" },
    { "heal", "absorb.heal.prediction.offset.y", "slider", "healPredictionBarOffsetY", 0, "Y", { -100, 100, 1 },
        "absorb.heal_prediction.offset_y", "MSUF2_HEALPRED_OFFSET" },
    { "heal", "absorb.heal.prediction.texture", "dropdown", "healPredictionBarTexture", "", "Texture", nil,
        "absorb.heal_prediction.texture", "MSUF2_HEALPRED_TEXTURE" },
    { "heal", "absorb.heal.prediction.opacity", "slider", "healPredictionBarOpacity", 0.45, "Opacity", { 0, 1, 0.05 },
        "absorb.heal_prediction.opacity", "MSUF2_HEALPRED_OPACITY" },
    { "heal", "absorb.heal.prediction.all.healers", "toggle", "healPredAllHealers", false, "Include healing from others", nil,
        "absorb.heal_prediction.all_healers", "MSUF2_HEALPRED_ALL_HEALERS",
        "Counts incoming heals from every healer, not only your own. Useful on group frames when several healers are active." },
}
-- The first row of a tab is its switch; the tab's other rows wait for it.
local ABSORB_SWITCHES = { enableAbsorbBar = "positive", healAbsorbEnabled = "negative", healPredEnabled = "heal" }
local ABSORB_TAB_LABELS = { positive = "Show positive absorbs", negative = "Show negative heal absorbs", heal = "Show heal prediction" }
local function AbsorbTabOn(GB, tab)
    if tab == "positive" then return GB.BarScopeGet("enableAbsorbBar", true) ~= false end
    if tab == "negative" then return GB.BarScopeGet("healAbsorbEnabled", true) ~= false end
    return GB.BarScopeGet("healPredEnabled", GB.ReadGBool("showSelfHealPrediction", false)) == true
end
-- The rows of a tab share one hover reason and one gate, built on first use.
local tabRules = {}
local function TabRules(GB, tab)
    local rules = tabRules[tab]
    if not rules then
        local function isOn() return AbsorbTabOn(GB, tab) end
        rules = { reason = ChainReason(GB, ABSORB_TAB_LABELS[tab], isOn), enabled = function() return GB.ScopedControls() and isOn() end }
        tabRules[tab] = rules
    end
    return rules
end
local absorbOptions
local function AbsorbOptions(GB)
    absorbOptions = absorbOptions or { read = GB.BarScopeGet, write = GB.BarScopeSet, changed = GB.ApplyBars, direct = true }
    return absorbOptions
end
-- What a switch writes besides its own key.
local ABSORB_AFTER = {
    enableAbsorbBar = function(GB)
        return function(value) GB.BarScopeSet("absorbTextMode", value and 2 or 1, "MSUF2_ABSORB_ENABLED", true) end
    end,
    healPredEnabled = function(GB)
        return function(value) if GB.SharedScope() then GB.G().showSelfHealPrediction = value end end
    end,
}

local function RegisterAbsorbRow(def)
    local tab, tail, kind, key, default, label, range, path, applyReason, tip = unpack(def)
    local isSwitch = ABSORB_SWITCHES[key] ~= nil
    BarsRow(tail, function(GB, env)
        local anchor = key:find("Anchor", 1, true) ~= nil
        local args = { label }
        if kind == "slider" then args = { label, range[1], range[2], range[3], env.width }
        elseif kind == "dropdown" then
            args = { label, anchor and GB.AbsorbAnchorValues(tab) or function() return GB.TextureValues("Same as foreground texture") end,
                env.width }
        end
        local initial = default
        if key == "absorbBarTexture" or key == "healAbsorbBarTexture" then initial = function() return GB.ReadG(key, "") end
        elseif key == "healPredEnabled" then initial = GB.ReadGBool("showSelfHealPrediction", false) end
        local row = { kind, key, initial, args, path = path, reason = applyReason, tip = tip,
            numeric = anchor or nil, afterWrite = ABSORB_AFTER[key] and ABSORB_AFTER[key](GB) or nil,
            meta = GB.GP.AbsorbControlMeta(ABSORB_FRAMES[tab], path, nil, ABSORB_FRAMES, SelectAbsorbTab) }
        local rules = TabRules(GB, tab)
        return { kind = kind, row = row, dependents = isSwitch, switch = isSwitch or nil, options = AbsorbOptions(GB),
            reason = isSwitch and ScopeReason(GB) or rules.reason, enabled = not isSwitch and rules.enabled or GB.ScopedControls }
    end)
end
for _, def in ipairs(ABSORB) do RegisterAbsorbRow(def) end

-- The positive tab's list switch is the absorbTextMode setting, whose page toggle is the Absorb switch: its presence reads that
-- switch and is gated by the scope's own settings, so a list paint builds no Bars page (on All frames and groups too).
Specs.AddPresence("menu2.opt.bars.global.absorb.positive.enabled", { fromRow = true,
    read = function(scope) return Specs.Bars.Invoker(scope)(AbsorbTabOn, M.GlobalBarsParts, "positive") end,
    enabled = function(scope) return Specs.Bars.Invoker(scope)(M.GlobalBarsParts.ScopedControls) end })

-- ---- Health gradient ---------------------------------------------------------------------------------------------

-- The strength and the four arrows of the pad wait for the Health gradient switch.
local function HealthGradientRules(GB)
    local function On() return GB.GradientScopeGet("enableGradient", false) == true end
    return function() return GB.GradientControlsActive() and On() end, ChainReason(GB, "Health gradient", On)
end

BarsRow("gradient.enable.gradient", function(GB, env)
    return { kind = "toggle", switch = true, dependents = true, reason = ScopeReason(GB), enabled = GB.GradientControlsActive,
        row = { "toggle", "enableGradient", false, { "Health gradient", env.width },
            path = "gradient.enableGradient", reason = "MSUF2_HP_GRADIENT", gradientKind = "health",
            tip = "Adds a shade over the filled part of health bars that darkens toward the arrows you pick. The strength slider sets how dark it gets." },
        options = { read = function(key, fallback) return GB.GradientScopeGet(key, fallback) end,
            write = function(key, value, _, default) GB.GradientScopeSet(key, value, nil, nil, default) end,
            changed = function(row) GB.ApplyGradientRuntime(row.reason, row.gradientKind) end } }
end)

BarsRow("gradient.health.strength", function(GB, env)
    local enabled, reason = HealthGradientRules(GB)
    return { kind = "slider", enabled = enabled, reason = reason, beforeBind = M.UsePercentInput,
        row = { "slider", "gradientStrength", 0.45, { "Health strength (%)", 0, 1, 0.05, env.width },
            path = "gradient.health.strength", reason = "MSUF2_HP_GRADIENT_STRENGTH", gradientKind = "health",
            beforeWrite = function() GB.FreezePowerGradientScope("strength") end,
            tip = "How dark the health bar shade gets at its strongest edge. 0% shows no shade, 100% uses the full shade color." },
        options = { read = GB.GradientScopeGet, write = GB.GradientScopeSet, changed = GB.ApplyGradientRuntime, direct = true } }
end)

Specs.Bars.GradientArrows("health", "MSUF2_HP_GRADIENT_DIRECTION", HealthGradientRules)

-- ---- Maximum health loss -----------------------------------------------------------------------------------------

local function TempMaxOptions(GB)
    return { read = function(key, fallback, row)
            if row.booleanFallback then return GB.BarScopeGet(key, GB.ReadGBool(key, fallback)) end
            return GB.BarScopeGet(key, GB.ReadG(key, fallback))
        end,
        write = function(key, value, row, default) GB.BarScopeSet(key, value, row.reason, true, default) end,
        changed = function(row) GB.RefreshTempMaxHealth(row.reason) end }
end
local function TempMaxOn(GB)
    return GB.ScopedControls() and GB.BarScopeGet("tempMaxHealthEnabled", GB.ReadGBool("tempMaxHealthEnabled", false)) == true
end
-- control id tail, kind, saved key, default, label, range or nil, page path, apply reason.
local TEMP_MAX = {
    { "temp.max.health.enabled", "toggle", "tempMaxHealthEnabled", false, "Show maximum-health loss", nil,
        "temp_max_health.enabled", "MSUF2_TEMP_MAX_HEALTH_ENABLED" },
    { "temp.max.health.texture", "dropdown", "tempMaxHealthTexture", "Solid", "Texture", nil,
        "temp_max_health.texture", "MSUF2_TEMP_MAX_HEALTH_TEXTURE" },
    { "temp.max.health.opacity", "slider", "tempMaxHealthOpacity", 1, "Overlay opacity", { 0.05, 1, 0.05 },
        "temp_max_health.opacity", "MSUF2_TEMP_MAX_HEALTH_OPACITY" },
    { "temp.max.health.background.opacity", "slider", "tempMaxHealthBackgroundOpacity", 0.65, "Background opacity", { 0, 1, 0.05 },
        "temp_max_health.background_opacity", "MSUF2_TEMP_MAX_HEALTH_BACKGROUND" },
}

for _, def in ipairs(TEMP_MAX) do
    local tail, kind, key, default, label, range, path, applyReason = unpack(def)
    BarsRow(tail, function(GB, env)
        local args = { label, env.width }
        if kind == "slider" then args = { label, range[1], range[2], range[3], env.width }
        elseif kind == "dropdown" then args = { label, function() return GB.TextureValues("Same as foreground texture") end, env.width } end
        local isSwitch = kind == "toggle"
        local reason = ScopeReason(GB)
        if not isSwitch then reason = ChainReason(GB, TEMP_MAX[1][5], function() return TempMaxOn(GB) end) end
        return { kind = kind, switch = isSwitch or nil, dependents = isSwitch, options = TempMaxOptions(GB), reason = reason,
            enabled = isSwitch and GB.ScopedControls or function() return TempMaxOn(GB) end,
            row = { kind, key, default, args, path = path, reason = applyReason, booleanFallback = isSwitch or nil,
                writeDefault = kind == "dropdown" and "" or nil } }
    end)
end

Specs.Bars.Painter("temp.max.health.color", function(GB) return GB.TempMaxHealthColor(GB.RefreshTempMaxHealth) end)

-- ---- Slanted bars and the frame outline ------------------------------------------------------------------------

BarsRow("slanted.direction", function(GB, env)
    local function Values()
        return GB.CurrentBarsScope() == "shared" and GB.SLANTED_DIRECTION_VALUES or GB.SLANTED_SCOPED_DIRECTION_VALUES
    end
    return { kind = "dropdown", options = { read = GB.ReadB }, enabled = GB.SlantedSwitchOn, reason = W.TurnOnReason("Enable slanted bars"),
        row = { "dropdown", "direction", nil, { "Cut direction", Values, env.width },
            path = "slanted.direction",
            get = GB.SlantedDirectionForScope,
            writeTargets = GB.Rows.Schema.Family(GB.Rows.keys["slanted.direction"]),
            customSetReason = "Changes preview or editor selection state through its existing owner.",
            set = function(value)
                if not GB.SetSlantedDirectionForScope(value) then return end
                GB.ApplyRoundedRuntime()
                M.RequestRefresh(env.ctx, "slanted-bar-direction")
            end } }
end)

local function OutlineOptions(GB)
    return { read = GB.BarScopeGetBars, write = GB.BarScopeSetBars, changed = GB.RequestOutlineRuntime, direct = true }
end
local function BorderStyles() return MSUF.BorderStyles or MSUF.Require("MSUF_BorderStyles", FILE) end
-- Keep outline on frame applies to the True Outline style only.
local function FrameBorderOn(GB)
    local styles = BorderStyles()
    return GB.ScopedControls() and styles.ResolveFrame(GB.BarScopeGetBars("barOutlineTexture", "")) == styles.FRAME_BORDER
end
-- control id tail, kind, saved key, default, label, range or nil, page path, apply reason, tip.
local OUTLINE = {
    { "outline.thickness", "slider", "barOutlineThickness", 1, "Bar outline thickness", { 0, 8, 1 }, "outline.thickness",
        "MSUF2_BAR_OUTLINE",
        "Width in pixels of the normal frame outline; 0 hides it. Aggro, dispel and other highlight borders use their own thickness." },
    { "outline.layer", "slider", "barOutlineLayer", 0, "Frame outline layer (1-30)", { 0, 30, 1 }, "outline.layer",
        "MSUF2_BAR_OUTLINE_LAYER",
        "Draw order on the shared 1-30 layer scale. Raise it to draw the outline above text, icons or auras on a lower layer." },
    { "outline.inside", "toggle", "barOutlineInside", false, "Keep outline on frame", nil, "outline.inside",
        "MSUF2_BAR_OUTLINE_INSIDE", "Moves True Outline artwork inside the frame edge." },
    { "outline.class.color", "toggle", "barOutlineClassColor", false, "Class Color Outline", nil, "outline.class_color",
        "MSUF2_BAR_OUTLINE_CLASS_COLOR",
        "Uses each player character's class color when available. All other units use the selected outline color." },
}

for _, def in ipairs(OUTLINE) do
    local tail, kind, key, default, label, range, path, applyReason, tip = unpack(def)
    local inside = key == "barOutlineInside"
    BarsRow(tail, function(GB, env)
        local slider = kind == "slider"
        return { kind = kind, options = OutlineOptions(GB), reason = not inside and ScopeReason(GB) or nil,
            -- The highlight border is as thick as the outline until it has its own thickness (BorderValues): its row shows each step.
            dependents = key == "barOutlineThickness" or nil,
            value = inside and { "Outline style", "True Outline" } or nil,
            enabled = inside and function() return FrameBorderOn(GB) end or GB.ScopedControls,
            row = { kind, key, default, slider and { label, range[1], range[2], range[3], env.width } or { label },
                path = path, reason = applyReason, tip = tip, tipOpts = slider and "plain" or nil,
                exact = slider and { step = 1, roundStep = true } or nil } }
    end)
end
Specs.Bars.Painter("outline.color", function(GB) return GB.OutlineColor() end)
-- The style decides whether Keep outline on frame applies, so a pick refreshes the selection.
BarsRow("outline.texture", function(GB, env)
    local function Values() return BorderStyles().FrameList("None (solid color)") end
    return { kind = "dropdown", dependents = true, options = OutlineOptions(GB), enabled = GB.ScopedControls,
        reason = ScopeReason(GB),
        row = { "dropdown", "texture", "", { "Outline style", Values, env.width }, path = "outline.texture",
            get = function() return BorderStyles().NormalizeFrame(GB.BarScopeGetBars("barOutlineTexture", "")) end,
            write = { call = GB.BarScopeSetBars, keyOnly = true, fallback = "",
                resolve = function()
                    local scope = GB.CurrentBarsScope()
                    return (scope == "shared" and "bars" or scope) .. ".barOutlineTexture"
                end,
                args = { "MSUF2_BAR_OUTLINE_TEXTURE", true }, after = GB.RequestOutlineRuntime } --[[schema setter: J5.GlobalBars.OutlineTexture]] } }
end)

-- ---- Highlight borders -------------------------------------------------------------------------------------------

-- The dropdown of one border mode: Off or On. A pick stops that mode's test, applies it and may warn about a reload.
local function BorderModeSet(GB, def)
    local apply = GB[def.apply]
    local onEnabled, onChanged = def.onEnabled and GB[def.onEnabled], def.onChanged and GB[def.onChanged]
    return function(v)
        local value = tonumber(v) or def.default
        local previous = tonumber(GB.BarScopeGet(def.key, def.default)) or def.default
        GB.BarScopeSet(def.key, value, def.applyReason, true, def.default)
        if value == 1 and onEnabled then onEnabled() end
        GB.Rows.testModes[def.test].stop(value == 1)
        apply()
        if value ~= previous and onChanged then onChanged() end
    end
end
local function BorderOn(GB, key, default) return tonumber(GB.BarScopeGet(key, default)) == 1 end
local function HighlightOptions(GB)
    return { read = GB.BarScopeGet, write = function(key, value, row, default) GB.BarScopeSet(key, value, row.reason, true, default) end,
        changed = function(row) row.apply() end }
end

local BORDER_MODES = {
    { tail = "highlight.border.mode.aggro.outline.mode", key = "aggroOutlineMode", default = 1, label = "Aggro border",
        applyReason = "MSUF2_AGGRO_BORDER", test = "aggro", apply = "RequestAggroBorderRuntime", path = "aggroOutlineMode",
        tip = "Shows the aggro color on the border when the unit has threat: your frame while " ..
            "you hold aggro, enemies attacking you, and group members with high threat." },
    { tail = "highlight.border.mode.dispel.outline.mode", key = "dispelOutlineMode", default = 1, label = "Dispel border",
        applyReason = "MSUF2_DISPEL_BORDER", test = "dispel", apply = "RequestDispelPurgeBorderRuntime", path = "dispelOutlineMode",
        onEnabled = "EnsureUnitFrameAuraSensorsForScope", onChanged = "ShowDispelBorderReloadRequiredPopup",
        tip = "Colors the border by debuff type while the unit has a debuff that Dispel border detects. Changing it asks for a UI reload." },
    { tail = "highlight.border.mode.purge.outline.mode", key = "purgeOutlineMode", default = 0, label = "Purge border",
        applyReason = "MSUF2_PURGE_BORDER", test = "purge", apply = "RequestDispelPurgeBorderRuntime", path = "purgeOutlineMode",
        gate = "PurgeScopeSupported",
        tip = "Colors the border while the unit has a buff you can purge or spellsteal. Only Target and Focus frames support it." },
}

for _, def in ipairs(BORDER_MODES) do
    BarsRow(def.tail, function(GB, env)
        -- The border's test switch (below) waits for the mode.
        return { kind = "dropdown", dependents = true, options = HighlightOptions(GB),
            enabled = def.gate and function() return GB.HighlightControls() and GB[def.gate]() end or GB.HighlightControls,
            row = { "dropdown", def.key, def.default, { def.label, GB.VT(0, "Off", 1, "On"), env.width },
                path = "highlight.border_mode." .. def.path, numeric = true, set = BorderModeSet(GB, def),
                -- The Dispel border also switches Aura sensors (another profile root): one whole-profile undo step.
                exact = def.onEnabled and { historyScope = false } or nil,
                tip = def.tip, tipOpts = "plain" } }
    end)
end

BarsRow("highlight.border.thickness", function(GB, env)
    return { kind = "slider", options = HighlightOptions(GB), enabled = GB.HighlightControls,
        row = { "slider", "highlightBorderThickness", 2, { "Highlight border thickness", 1, 30, 1, env.width },
            path = "highlight.border_thickness", exact = { step = 1, roundStep = true },
            -- All frames shows what a unit frame without own values draws: only a group reads the legacy hlAggroSize.
            get = function()
                local scope = GB.CurrentBarsScope()
                local conf = M.GlobalPage.IsFrameScope(scope) and M.EnsureDB()[scope] or nil
                local _, highlight = M.UnitEditorOverrides.BorderValues(scope, conf)
                return math.max(1, math.min(30, highlight))
            end,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = GB.Rows.Schema.ScopedFields({ "hlAggroSize" }, "general", "hlOverride").keys,
            set = function(v)
                local n = math.floor((tonumber(v) or 2) + 0.5)
                GB.BarScopeSet("highlightBorderThickness", n, "MSUF2_HIGHLIGHT_BORDER", true, 2)
                GB.BarScopeSet("hlAggroSize", n, "MSUF2_HIGHLIGHT_BORDER", true, 2)
                GB.RequestAllHighlightBorderRuntime()
            end } }
end)
BarsRow("highlight.aggro.roles", function(GB, env)
    return { kind = "dropdown", options = HighlightOptions(GB),
        enabled = function() return GB.HighlightControls() and (GB.SharedScope() or GB.GroupScope()) end,
        row = { "dropdown", "aggroMode", "ALL", { "Group threat visuals show for",
            GB.VT("ALL", "All roles", "NON_TANK", "Non-tanks", "HEALER", "Healers only", "TANK", "Tanks only"), env.width },
            path = "highlight.aggro.roles", readValue = GB.NormalizeAggroMode, writeValue = GB.NormalizeAggroMode,
            reason = "MSUF2_AGGRO_MODE", apply = GB.RequestGroupAggroRoleRuntime } }
end)

-- Dispel border detects and Show on wait for the Dispel border switch.
local function DispelGate(GB)
    local function On() return BorderOn(GB, "dispelOutlineMode", 1) end
    return function() return GB.HighlightControls() and On() end, W.TurnOnReason("Dispel border", On)
end
local function DispelShowOn(value) return (value == "FRIENDLY" or value == "ENEMY") and value or "BOTH" end

BarsRow("highlight.dispel.trigger", function(GB, env)
    local enabled, reason = DispelGate(GB)
    return { kind = "dropdown", options = HighlightOptions(GB), enabled = enabled, reason = reason,
        row = { "dropdown", "dispelBorderTrigger", "DISPEL_TYPE", { "Dispel border detects", GB.DISPEL_TRIGGERS, env.width },
            path = "highlight.dispel.trigger", readValue = GB.NormalizeDispelTrigger,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            set = function(v)
                local value = GB.NormalizeDispelTrigger(v)
                local previous = GB.NormalizeDispelTrigger(GB.BarScopeGet("dispelBorderTrigger", "DISPEL_TYPE"))
                GB.BarScopeSet("dispelBorderTrigger", value, "MSUF2_DISPEL_TRIGGER", true)
                GB.RequestDispelPurgeBorderRuntime()
                if value ~= previous then GB.ShowDispelBorderReloadRequiredPopup() end
            end } }
end)
BarsRow("highlight.dispel.show.on", function(GB, env)
    local enabled, reason = DispelGate(GB)
    return { kind = "dropdown", options = HighlightOptions(GB), enabled = enabled, reason = reason,
        row = { "dropdown", "dispelBorderShowOn", "BOTH", { "Show on", GB.DISPEL_SHOW_ON, env.width },
            path = "highlight.dispel.show_on", readValue = DispelShowOn, writeValue = DispelShowOn,
            reason = "MSUF2_DISPEL_BORDER", apply = GB.RequestDispelPurgeBorderRuntime } }
end)

local function BossTargetMode(GB)
    local fallback = GB.ReadGBool("bossTargetHighlightEnabled", true) and 1 or 0
    return tonumber(GB.ReadG("bossTargetOutlineMode", fallback)) or fallback
end

-- One setting for all boss frames: it can only change on the Shared scope.
BarsRow("highlight.boss.target.mode", function(GB, env)
    return { kind = "dropdown", dependents = true, options = { read = GB.BarScopeGet }, enabled = GB.SharedScope,
        reason = function()
            if not GB.SharedScope() then return M.Tr("Boss target border is a shared boss-frame setting.") end
            return nil
        end,
        row = { "dropdown", "boss", 1, { "Boss target border", GB.VT(0, "Off", 1, "On"), env.width },
            path = "highlight.boss_target.mode",
            get = function() return BossTargetMode(GB) end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            set = function(v)
                local value = tonumber(v) or 1
                local general = GB.G()
                general.bossTargetOutlineMode = value
                general.bossTargetHighlightEnabled = value == 1
                GB.Rows.testModes.bossTarget.stop(value == 1)
                GB.RequestBossTargetBorderRuntime()
            end,
            tip = "Highlights the Boss frame of the boss you are targeting. It is shared by all boss frames, so it changes only in All frames.",
            tipOpts = "plain" } }
end)

-- ---- Border test modes -------------------------------------------------------------------------------------------

-- The 7.0 Preview tab's switches (highlight.preview.<id>): a core hook paints the border on the scope's live frames, nothing
-- is saved and no undo step is made. A switch sits under its mode row (Specs.BorderTestSetting), stops when its part or scope
-- is left (Specs.DispelPreviewLifecycle) and waits for its border mode. gate names the scope rule that greys it besides.
local BORDER_TESTS = {
    { id = "aggro", kind = "aggro", label = "Preview aggro border", border = "Aggro border", key = "aggroOutlineMode", default = 1,
        mode = "highlight.border.mode.aggro.outline.mode" },
    { id = "dispel", kind = "dispel", label = "Preview dispel border", border = "Dispel border", key = "dispelOutlineMode", default = 1,
        mode = "highlight.border.mode.dispel.outline.mode" },
    { id = "purge", kind = "purge", label = "Preview purge border", border = "Purge border", key = "purgeOutlineMode", default = 0,
        mode = "highlight.border.mode.purge.outline.mode", gate = "PurgeScopeSupported",
        gateText = "Only Target and Focus frames support it." },
    { id = "boss_target", kind = "bossTarget", label = "Preview boss target border", border = "Boss target border", boss = true,
        mode = "highlight.boss.target.mode", gate = "SharedScope", gateText = "Boss target border is a shared boss-frame setting." },
}
local BORDER_TEST_OF_MODE = {}
for _, def in ipairs(BORDER_TESTS) do BORDER_TEST_OF_MODE["menu2.opt.bars.global." .. def.mode] = def end

for _, def in ipairs(BORDER_TESTS) do
    BarsRow("highlight.preview." .. def.id, function(GB, env)
        local invoke, testMode = Specs.Bars.Invoker(env.unit), GB.Rows.testModes[def.kind]
        local function On()
            if def.boss then return BossTargetMode(GB) == 1 end
            return BorderOn(GB, def.key, def.default)
        end
        local function Allowed() return not def.gate or GB[def.gate]() end
        local meta = GB.Meta("highlight.preview." .. def.id, "ephemeral")
        meta.ephemeralReason = "Paints the border on the live frames to judge it; no profile setting is written."
        return { kind = "toggle", options = GB.Rows.Commands, enabled = function() return Allowed() and On() end,
            reason = W.ReasonChain(function() if not Allowed() then return M.Tr(def.gateText) end end, W.TurnOnReason(def.border, On)),
            beforeBind = function(control)
                Specs.DispelPreviewLifecycle(control, env, function() return invoke(On) end, function(box)
                    testMode.stop(false)
                    box:SetChecked(false)
                end)
            end,
            row = { "toggle", "test", false, { def.label }, path = "highlight.preview." .. def.id, meta = meta, domain = "preview",
                get = testMode.flag,
                customSetReason = "Changes preview or editor selection state through its existing owner.",
                set = function(value)
                    if value and not On() then return end
                    GB.Rows.SetTest(def.kind, value and true or false, not def.boss and GB.BorderTestScope() or nil)
                end } }
    end)
end

-- The settings the editors append under a border mode row (the unit editor's Parts and the group editor's): the catalog lists rows
-- by saved key and a test switch has none, so the saved key below only names the row. A client without the core hook lists none.
function Specs.BorderTestSetting(modeControl, scope)
    local def = BORDER_TEST_OF_MODE[modeControl]
    if not (def and M.GlobalBarsParts.Rows.TestSetter(def.kind)) then return end
    local control = "menu2.opt.bars.global.highlight.preview." .. def.id
    return { key = control, control = control, savedKey = (scope == "all frames" and "general" or scope) .. "." .. def.kind .. "BorderTest",
        page = "opt_bars", section = "bars_highlight", group = "look", label = def.label, kind = "toggle", ephemeral = true }
end

-- ---- Highlight priority ------------------------------------------------------------------------------------------

BarsRow("highlight.priority.enabled", function(GB, env)
    return { kind = "toggle", switch = true, dependents = true, options = { read = GB.BarScopeGet }, enabled = GB.HighlightControls,
        row = { "switch", "priority", false, { "Custom highlight priority", env.width },
            path = "highlight.priority.enabled", get = GB.HighlightPriorityEnabled,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            set = function(v)
                local on = v == true or v == 1 or v == "1"
                if GB.CurrentBarsScope() == "shared" then
                    GB.G().hlPrioEnabled = on and 1 or 0
                    GB.G().highlightPrioEnabled = on and 1 or 0
                else
                    GB.BarScopeSet("hlPrioEnabled", on, "MSUF2_HIGHLIGHT_PRIORITY", true, false)
                end
                GB.RequestHighlightPriorityRuntime()
            end,
            tip = "When several highlight borders show at once, the highest one in the list wins. Turn this on to reorder the list by dragging.",
            tipOpts = "plain" } }
end)

-- The drag-order list: the page's own list builder (GB.BuildHighlightOrder) and order command, placed in the editor row. The
-- builder asks the scope and the switch itself; Enabled adds the editor's guards to the drag.
Specs.AddRow("menu2.opt.bars.global.highlight.priority.order.order", function(env)
    local GB = M.GlobalBarsParts
    local command = GB.HighlightOrderCommand
    local meta = GB.Meta("highlight.priority.order.order", "setting", {
        searchSettingKeyPatterns = { "^barScope%.[%w_]+%.hlPrioOrder$" }, command = command })
    local invoke = Specs.Bars.Invoker(env.unit)
    return { kind = "custom", build = function(ctx, parent, width, _, Enabled)
        local editor, sync = GB.BuildHighlightOrder(parent, 0, -2, math.min(220, width), invoke, Enabled)
        M.TrackRefresh(ctx, sync)
        parent:SetHeight(editor:GetHeight() + 6)
        local owner = editor.rows[1].frame
        Schema.Custom(owner, { id = meta.controlId, kind = "dragrow", labelKey = env.setting.label, settingPath = meta.settingKey,
            scope = "bars", applyDomain = "bars", meta = meta, setting = Schema.FromMeta(meta), get = command.get, set = command.set,
            owner = owner, companionWrites = command.companionWrites, customSetReason = command.customSetReason })
        local declaration = owner._msuf2ControlSchema
        declaration.dragStart, declaration.dragStop = owner:GetScript("OnDragStart"), owner:GetScript("OnDragStop")
        return owner
    end }
end)

-- ---- Boss and Arena frame layout ---------------------------------------------------------------------------------

-- Boss and Arena stack their frames with the same model: a spacing slider and a layout choice (the 7.0 page's tile picker,
-- listed here as a plain segment of the same choices, read and write).
local Spacing = MSUF.UnitFrameSpacing
local function WriteStackSpacing(set, ...)
    set(...)
    MSUF.EditModeController.UnitPopup.Sync()
end
local STACKED_LAYOUTS = {
    boss = { id = "boss_layout", spacingLabel = "Boss spacing", spacingReason = "MSUF2_BOSS_SPACING",
        modeReason = "MSUF2_BOSS_LAYOUT_MODE", legacyInvert = true },
    arena = { id = "arena_layout", spacingLabel = "Arena spacing", spacingReason = "MSUF2_ARENA_SPACING",
        modeReason = "MSUF2_ARENA_LAYOUT_MODE", tilesTitle = "Arena frame layout" },
}
local function StackedLayoutModeSpec(ctx, unit, def)
    local UP = M.UnitPage
    local meta = UP.SettingMeta(ctx, def.id .. ".mode", unit, "bossLayoutMode")
    return {
        id = meta.controlId, kind = "segment", labelKey = def.tilesTitle or "Boss frame layout", meta = meta, scope = unit,
        applyDomain = "layout",
        get = function()
            local conf = UP.GetConf(unit)
            return UP.NormalizeBossLayoutMode(conf.bossLayoutMode, def.legacyInvert and conf.invertBossOrder)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        companionWrites = { unit .. ".invertBossOrder" },
        set = function(v)
            local conf = UP.GetConf(unit)
            conf.bossLayoutMode = UP.NormalizeBossLayoutMode(v)
            if def.legacyInvert and conf.invertBossOrder then conf.invertBossOrder = nil end
            M.RequestUnitDomains(unit, def.modeReason, { preview = true })
        end,
    }
end
for _, section in ipairs({ "boss_layout", "arena_layout" }) do
    Specs.AddRow("unit." .. section .. ".mode", function(env)
        local options = M.UnitPage.BOSS_LAYOUT_OPTIONS
        local spec = StackedLayoutModeSpec(env.ctx, env.unit, STACKED_LAYOUTS[env.unit])
        return { kind = "segment", values = options, spec = function() return spec end,
            row = { "segment", "mode", nil, { spec.labelKey, options, env.width } } }
    end)
    -- The spacing between the stacked frames.
    Specs.AddRow("unit." .. section .. ".spacing", function(env)
        local unit, def = env.unit, STACKED_LAYOUTS[env.unit]
        return { kind = "slider", invokeWrite = WriteStackSpacing,
            row = { "slider", "spacing", Spacing.fallback[unit], { def.spacingLabel, Spacing.min, Spacing.max, 1, env.width },
            meta = M.UnitPage.SettingMeta(env.ctx, def.id .. ".spacing", unit, "spacing"),
            scope = unit, unit = unit, domain = "layout", reason = def.spacingReason, roundStep = true } }
    end)
end

-- ---- Boss target highlight (Boss frames only) --------------------------------------------------------------------

-- The highlight style (shared by the boss frames), the marker rows and the multiple-only switch. Every write repaints the boss
-- frames and the preview.
local VT = M.ValueTextList
local MARKER_LIMIT = MSUF.BossTargetIndicator.OFFSET_LIMIT
local BOSS_HIGHLIGHT = {
    styles = VT("OFF", "Off", "BORDER", "Border", "ARROW", "Arrow", "DOUBLE_ARROW", "Double arrow",
        "TRIPLE_ARROW", "Triple arrow", "DIAMOND", "Diamond", "CROSS", "Cross", "BORDER_ARROW", "Border and arrow"),
    -- The marker rows: kind, label, default, and the native arguments between the label and the width.
    markers = {
        bossTargetIndicatorAnchor = { "dropdown", "Marker anchor", "LEFT", { VT("LEFT", "Left", "RIGHT", "Right", "TOP", "Top",
            "BOTTOM", "Bottom", "CENTER", "Center", "TOPLEFT", "Top left", "TOPRIGHT", "Top right", "BOTTOMLEFT", "Bottom left",
            "BOTTOMRIGHT", "Bottom right") } },
        bossTargetIndicatorDirection = { "dropdown", "Arrow direction", "RIGHT", { VT("RIGHT", "Right", "LEFT", "Left", "UP", "Up",
            "DOWN", "Down") } },
        bossTargetIndicatorSize = { "slider", "Marker size", 24, { 8, 96, 1 } },
        bossTargetIndicatorOffsetX = { "slider", "Marker X", -28, { -MARKER_LIMIT, MARKER_LIMIT, 1 } },
        bossTargetIndicatorOffsetY = { "slider", "Marker Y", 0, { -MARKER_LIMIT, MARKER_LIMIT, 1 } },
        bossTargetIndicatorLayout = { "dropdown", "Marker layout", "SINGLE", { VT("SINGLE", "Single marker",
            "BOTH_IN", "Both sides: > frame <", "BOTH_OUT", "Both sides: < frame >") } },
    },
}
function BOSS_HIGHLIGHT.Apply()
    M.RequestUnitDomains("boss", "MSUF2_BOSS_TARGET_HIGHLIGHT", { preview = true })
end
function BOSS_HIGHLIGHT.Marker(ctx, unit, key)
    local UP, info, Apply = M.UnitPage, BOSS_HIGHLIGHT.markers[key], BOSS_HIGHLIGHT.Apply
    local GetConf, kind, default = UP.GetConf, info[1], info[3]
    local native = { info[2] }
    for _, value in ipairs(info[4]) do native[#native + 1] = value end
    native[#native + 1] = 270
    return { kind, key, default, native,
        meta = UP.SettingMeta(ctx, "boss_target_highlight." .. key, unit, key), scope = unit,
        domain = "bossHighlight", roundStep = kind == "slider",
        get = function() return kind == "slider" and UP.ReadNumber(unit, key, default) or GetConf(unit)[key] or default end,
        write = { source = function() return GetConf(unit) end, after = Apply } --[[schema setter: UnitSections.17]] }
end
function BOSS_HIGHLIGHT.Style(ctx, unit)
    local UP = M.UnitPage
    return { "dropdown", "bossTargetHighlightStyle", nil, { "Highlight style", BOSS_HIGHLIGHT.styles, 270 },
        meta = UP.SettingMeta(ctx, "boss_target_highlight.style", "general", "bossTargetHighlightStyle"), scope = unit,
        domain = "bossHighlight",
        get = function()
            local g = UP.GetGeneral()
            local conf = UP.GetConf(unit)
            local mode = MSUF.UF.ConfigScopedValue(conf, nil, "bossTargetOutlineMode")
            if mode == nil then mode = g.bossTargetOutlineMode end
            if mode == 0 or (mode == nil and g.bossTargetHighlightEnabled == false) then return "OFF" end
            return MSUF.BossTargetIndicator.Style(g)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        companionWrites = { "general.bossTargetHighlightEnabled", "general.bossTargetOutlineMode", unit .. ".bossTargetOutlineMode" },
        set = function(v)
            local g = UP.GetGeneral()
            g.bossTargetHighlightEnabled = v ~= "OFF"
            g.bossTargetOutlineMode = v ~= "OFF" and 1 or 0
            UP.GetConf(unit).bossTargetOutlineMode = nil
            if v ~= "OFF" then g.bossTargetHighlightStyle = v end
            BOSS_HIGHLIGHT.Apply()
        end }
end
function BOSS_HIGHLIGHT.MultipleOnly(ctx, unit)
    local UP, Apply = M.UnitPage, BOSS_HIGHLIGHT.Apply
    local GetConf = UP.GetConf
    return { "toggle", "bossTargetMultipleOnly", false, { "Only highlight with multiple boss frames" },
        meta = UP.SettingMeta(ctx, "boss_target_highlight.multiple_only", unit, "bossTargetMultipleOnly"),
        scope = unit, domain = "bossHighlight",
        get = function() return GetConf(unit).bossTargetMultipleOnly == true end,
        write = { source = function() return GetConf(unit) end, strictBoolean = true, after = Apply }, --[[schema setter: UnitSections.19]]
        tip = { "Only highlight with multiple boss frames",
            "Requires at least two existing boss units, not two bosses taking damage. Updates during combat. Previews remain visible." } }
end
for _, info in ipairs({
    { "style", "bossTargetHighlightStyle", BOSS_HIGHLIGHT.Style }, { "bosstargetindicatoranchor", "bossTargetIndicatorAnchor" },
    { "bosstargetindicatordirection", "bossTargetIndicatorDirection" }, { "bosstargetindicatorsize", "bossTargetIndicatorSize" },
    { "bosstargetindicatoroffsetx", "bossTargetIndicatorOffsetX" }, { "bosstargetindicatoroffsety", "bossTargetIndicatorOffsetY" },
    { "bosstargetindicatorlayout", "bossTargetIndicatorLayout" }, { "multiple_only", "bossTargetMultipleOnly", BOSS_HIGHLIGHT.MultipleOnly },
}) do
    local Row = info[3] or BOSS_HIGHLIGHT.Marker
    Specs.AddRow("unit.boss_target_highlight." .. info[1], function(env)
        local row = Row(env.ctx, env.unit, info[2])
        return { kind = row[1], values = row[1] == "dropdown" and row[4][2] or nil, row = row }
    end)
end

-- ---- Own bar settings --------------------------------------------------------------------------------------------

-- The switch that gives the scope its own bar settings (the first row of Health). Its label is the part's, and so is the
-- name of its undo step; the declaration keeps the page's. A write also makes the editor list its rows again.
Specs.AddRow("menu2.opt.bars.global.scope.override.enabled", function(env)
    local GB = M.GlobalBarsParts
    local ctx, ui = env.ctx, env.ui
    local row = { "toggle", "menu2." .. tostring(ctx.key) .. ".scope.override", false, { env.setting.label },
        get = function() return GB.ScopeHasOverride(GB.CurrentBarsScope(), "hlOverride") end,
        set = function(value)
            local key = GB.CurrentBarsScope()
            if key ~= "shared" then
                GB.ScopeSetOverride(key, "hlOverride", value)
                -- Group textures follow this switch again, also after a Copy To flag.
                GB.GP.SetGroupTextureOwner(key, nil)
                -- The switch can turn the unit's Dispel border on.
                GB.EnsureUnitFrameAuraSensorsForScope(key)
                -- Texture refresh alone leaves the unit outline's painted state stale.
                local unit = not GB.IsGFScope(key)
                M.RequestGeneralDomains("MSUF2_BARS_OVERRIDE", {
                    preview = true, applyAll = false, bars = true,
                    barOutline = unit, dispelPurgeBorder = unit, barsScope = key,
                })
                if unit then
                    M.RequestUnitDomains(key, "MSUF2_BARS_OVERRIDE", { applyUnit = true, preview = true })
                end
            end
            if ui then ui.matchesDirty = true end
            M.RequestRefresh(ctx, "bars-scope-override")
        end,
        customSetReason = "Updates scope ownership flags and seeds or clears dependent override fields.",
        meta = GB.Meta("scope.override.enabled"), domain = "global" }
    local spec = Schema.UnitSpec(ctx, row, "toggle")
    -- The page re-declares the bound switch as an owned Bars control (Schema.Owned(..., "bars", "bars")).
    spec.labelKey, spec.scope, spec.applyDomain = "Use custom settings for this scope", "bars", "bars"
    return { kind = "toggle", switch = true, dependents = true, row = row, spec = function() return spec end,
        invoke = Specs.Bars.Invoker(env.unit), tip = env.setting.tip }
end)

-- ---- Colors page swatches ----------------------------------------------------------------------------------------
-- The editor shares the color definitions but always supplies its own bar scope.
local COLORS = "menu2.opt.colors.advanced."
for _, swatch in ipairs({ { "table.boss.target.highlight.color", "BossHighlightRow" },
    { "bar.gradient.health.color", "GradientColorRow", "health" }, { "bar.gradient.power.color", "GradientColorRow", "power" } }) do
    local function ResolveSwatch(env)
        local C = M.AdvancedColorsParts
        local row = C[swatch[2]](swatch[3])
        return { kind = "color", row = row, invoke = swatch[3] and Specs.Bars.Invoker(env.unit),
            spec = function() return C.SchemaRowSpec(row, "color") end }
    end
    Specs.AddRow(COLORS .. swatch[1], ResolveSwatch)
    Specs.AddRow(COLORS .. swatch[1] .. "\031unit", ResolveSwatch)
end
Specs.AddRow(COLORS .. "bar.gradient.reset", function(env)
    local C = M.AdvancedColorsParts
    local meta = C.Meta(C.GRADIENT_RESET.path, "action")
    return { kind = "button", history = true,
        spec = function()
            return { id = meta.controlId, kind = "button", labelKey = C.GRADIENT_RESET.label, scope = "colors", applyDomain = "barGradients",
                meta = meta, actionKey = meta.actionKey, setting = M.ControlSchema.FromMeta(meta), settingPath = meta.settingKey }
        end,
        action = function()
            -- Like the picker beside it, each lane resets the color this frame shows: its own, or the shared one it follows.
            M.EditorRows.FrameGradient(env.unit, "health").setRGB(0, 0, 0)
            M.EditorRows.FrameGradient(env.unit, "power").setRGB(0, 0, 0)
            M.RequestRefresh(nil, "advanced-colors-button")
        end }
end)
