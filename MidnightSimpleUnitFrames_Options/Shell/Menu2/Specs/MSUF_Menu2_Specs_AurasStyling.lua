local _, MSUF = ...
local M = MSUF.MSUF2
local W, Specs = M.Widgets, M.EditorSpecs

-- The aura styling rows (7.0 page auras3_styling: Pages/MSUF_Menu2_Auras_Style.lua BuildUnitStyle, BuildBlizzardVisibility,
-- BindAuraAnimation) as editor specs. They are the rows of All frames' Aura appearance parts, one set per aura type (the
-- prepareValue of the part). Each row is the Schema row the page prepares (AurasPage.PrepareRow): the same control id, saved
-- key, read, write, apply reason and tip. Reads and writes run in the aura view the editor part names
-- (M.UnitEditorAuraRows.Invoker). tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control.
local PREFIX = "menu2.auras3_styling.auras.style."
local TIP = Specs.TipOpts.aura

local function Model() return MSUF.MSUF_Auras3.MenuModel end
local function Parts() return M.AurasParts end
-- The editor's shared sample repaints after a write, so the page's mini preview and its gate refresh have nothing to do here.
local function Idle() end
local IDLE_GATES = { Apply = Idle }

-- One aura type's writes share the page's apply timing: a switch applies at once, a slider drag applies once, on release.
local applies = {}
local function Apply(kind, writeAll)
    local key = writeAll and "all" or kind
    local apply = applies[key]
    if not apply then
        local run, write, writeColor, flush, release, queue = Parts().CreateIconStyleApply(
            { appearanceKind = kind, writeAll = writeAll, RefreshStylePreview = Idle }, IDLE_GATES)
        apply = { run = run, write = write, writeColor = writeColor, flush = flush, release = release, queue = queue }
        applies[key] = apply
    end
    return apply
end

-- The row a build returns ({ kind, label, path, get, set, values, min, max, enabled, dependents, beforeBind, tip, route }) as a spec;
-- a def that already is that row (the shared switches) needs no build. The control id is the page's: its metadata names the path
-- below the page's style tree and the route to the saved key.
local function Register(key, def, build)
    Specs.AddRow(key, function(env)
        local r = build and build(def, env.setting.prepareValue, env.ctx, env.setting) or def
        local args = { r.label }
        if r.kind == "slider" then args = { r.label, r.min, r.max, 1 }
        elseif r.kind == "dropdown" then args = { r.label, r.values } end
        local row = M.AurasPage.PrepareRow({ r.kind, nil, nil, args, get = r.get, set = r.set, tip = r.tip,
            meta = M.AuraControls.AuraControlMeta(env.ctx, "style." .. r.path, nil, r.route) })
        row.meta.reapplySelection = r.reapplySelection
        if r.path == "appearance.icon-skin.default" then
            row.meta.reapplySelection = true
            row.meta.historyScope = false -- the picker also updates registered Suite areas
        end
        local Invoker = M.UnitEditorAuraRows.Invoker
        local decl = { kind = r.kind, row = row, values = r.values, enabled = r.enabled, reason = r.reason, dependents = r.dependents,
            beforeBind = r.beforeBind, state = r.state, invoke = Invoker(env.setting, nil, "read"), invokeWrite = Invoker(env.setting, nil, "write") }
        if r.resolve then return Specs.BindTextChoice(decl, r.id, r.resolve, r.render) end
        return decl
    end)
end

-- Global icon shape of all aura types (or one aura type for legacy callers).
local SHAPE_NAMES = { playerDefensives = "Player Defensives", targetDots = "Dots on Target", externals = "External Defensive" }
local function ShapeRow(_, kind, ctx, setting)
    local globalAll = setting and setting.globalAuraStyle == true
    local readKind = kind or "buff"
    local label = globalAll and "Icon Shape"
        or M.Format("%s Icon Shape", M.Tr(SHAPE_NAMES[readKind] or M.AuraSettings.LaneTitle(readKind)))
    return { kind = "dropdown", label = label, reapplySelection = globalAll,
        path = "lane." .. readKind:lower() .. ".auras3-icon-shape", values = M.AURA_ICON_SHAPE_VALUES,
        tip = Specs.Tip("Global icon shape",
            "Applies to every UnitFrame and GroupFrame aura icon. Round, rounded and hex icon skins set this shape automatically.", TIP),
        get = function() return MSUF.MSUF_Auras3.IconShape.AtStrength(Model().ReadSharedAppearanceIconShape(readKind), 3) end,
        set = function(value)
            if globalAll and Model().WriteAllSharedAppearanceIconShape then
                Model().WriteAllSharedAppearanceIconShape(value or "RECTANGLE")
            else
                Model().WriteSharedAppearanceIconShape(readKind, value or "RECTANGLE")
            end
            M.AuraControls.ApplyUnit(ctx, "shared", "AURAS3_ICON_SHAPE")
            Parts().ApplyService.Flush()
        end }
end

-- Icon Border & Shadow (saved globally across aura types when globalAuraStyle is set). access reads and writes one field;
-- a detail row is enabled while its switch (gate) is on and no icon skin draws the icons.
local function Toggle(def, kind, _, writeAll)
    return function() return Model().ReadSharedAppearanceBool(kind, def.field, false) end,
        function(value) Apply(kind, writeAll).write(def.field, value == true, def.reason) end
end
local function Range(def, kind, drag, writeAll)
    return function() return Model().ReadSharedAppearanceNumber(kind, def.field, def.default, def.min, def.max) end,
        function(value)
            local apply = Apply(kind, writeAll)
            apply.write(def.field, tonumber(value) or def.default, def.reason, true)
            apply.queue(drag.control, def.reason)
        end
end
-- The alpha slider of a color: the swatch's RGB lives on the Colors page, only the alpha is edited here, as a percentage. With
-- writeAll it reads one type and sets the opacity of all; every type keeps its own RGB.
local function Alpha(def, kind, drag, writeAll)
    local fallback = def.color
    local function Read()
        local color = Model().ReadSharedAppearanceValue(kind, def.field, fallback)
        return type(color) == "table" and color or fallback
    end
    return function() return math.floor(((tonumber(Read()[4]) or fallback[4]) * 100) + 0.5) end,
        function(value)
            local apply = Apply(kind, writeAll)
            apply.writeColor(def.field, fallback, nil, nil, nil, (tonumber(value) or 100) / 100, def.reason, true)
            apply.queue(drag.control, def.reason)
        end
end
local function BorderStyle(def, kind, _, writeAll)
    return function() return Model().ReadSharedAppearanceBorderStyle(kind) end,
        function(value)
            if writeAll and Model().WriteAllSharedAppearanceBorderStyle then
                if not Model().WriteAllSharedAppearanceBorderStyle(value) then return end
            else
                Model().WriteSharedAppearanceBorderStyle(kind, value)
            end
            Apply(kind, writeAll).run(def.reason)
        end
end

local BORDER, SHADOW = "styleBorderEnabled", "styleShadowEnabled"
local SWITCH_LABEL = { [BORDER] = "Icon Border", [SHADOW] = "Icon Shadow" }
local BORDER_TIP = "Solid draws a crisp pixel ring around the icon. Soft Glow adds a halo, and Shadow shades the icon's own edges. "
    .. "The Blizzard entries and any LibSharedMedia border are drawn as edge art. Thickness scales the edge."
-- field, widget kind, label, access, apply reason; token (when the control id is not the field's), gate, range or color default.
local ICON_STYLE = {
    { field = BORDER, kind = "toggle", label = "Icon Border", access = Toggle, reason = "AURAS3_ICON_STYLE_BORDER" },
    { field = SHADOW, kind = "toggle", label = "Icon Shadow", access = Toggle, reason = "AURAS3_ICON_STYLE_SHADOW" },
    { field = "styleBorderStyle", token = "border-style", kind = "dropdown", label = "Border style", access = BorderStyle,
        reason = "AURAS3_ICON_STYLE_BORDER", gate = BORDER, tip = Specs.Tip("Icon border style", BORDER_TIP, TIP) },
    { field = "styleBorderThickness", kind = "slider", label = "Border thickness", access = Range, reason = "AURAS3_ICON_STYLE_BORDER",
        gate = BORDER, min = 1, max = 8, default = 1 },
    { field = "styleBorderColor", token = "stylebordercolor-alpha", kind = "slider", label = "Border opacity (%)", access = Alpha,
        reason = "AURAS3_ICON_STYLE_BORDER_COLOR", gate = BORDER, min = 0, max = 100, color = { 0, 0, 0, 1 } },
    { field = "styleShadowSize", kind = "slider", label = "Shadow size", access = Range, reason = "AURAS3_ICON_STYLE_SHADOW",
        gate = SHADOW, min = 1, max = 16, default = 4 },
    { field = "styleShadowColor", token = "styleshadowcolor-alpha", kind = "slider", label = "Shadow opacity (%)", access = Alpha,
        reason = "AURAS3_ICON_STYLE_SHADOW_COLOR", gate = SHADOW, min = 0, max = 100, color = { 0, 0, 0, 0.8 } },
}
-- A drag writes the preview only: the slider's release (or hiding it) applies the runtime once, as on the page.
local function HookRelease(drag, kind, writeAll)
    return function(control)
        local apply = Apply(kind, writeAll)
        drag.control = control
        control:HookScript("OnMouseUp", apply.release)
        control:HookScript("OnHide", apply.flush)
    end
end
local function SkinGate(kind, writeAll)
    local page = M.IconSkinsPage
    if writeAll then return page.CustomBorderActive, page.CustomBorderReason end
    local function active() return not page.SkinDraws(kind) end
    return active, function()
        if not active() then
            local skin = page.EffectiveSkin(kind)
            return M.Format("Drawn by icon skin (%s). Set Icon Skin to No skin to customize.", page.SkinName(skin))
        end
    end
end
local function IconStyleRow(def, kind, _, setting)
    local writeAll = setting and setting.globalAuraStyle == true
    local readKind = kind or "buff"
    local drag = {}
    local get, set = def.access(def, readKind, drag, writeAll)
    local gate = def.gate
    local switchOn = gate and function() return Model().ReadSharedAppearanceBool(readKind, gate, false) end
    local active, skinReason = SkinGate(readKind, writeAll)
    return { kind = def.kind, label = def.label, path = "appearance.icon-style." .. (def.token or M.AuraCatalogToken(def.field)),
        reapplySelection = writeAll and def.field == "styleBorderStyle",
        values = def.kind == "dropdown" and Model().BorderStyleValues or nil, min = def.min, max = def.max, tip = def.tip,
        get = get, set = set, dependents = not gate, beforeBind = def.kind == "slider" and HookRelease(drag, readKind, writeAll) or nil,
        enabled = gate and function() return switchOn() and active() end or active,
        reason = gate and W.ReasonChain(skinReason, W.TurnOnReason(SWITCH_LABEL[gate], switchOn)) or skinReason }
end

-- The switches that are one shared setting for every aura type: path, label, read, write, help.
local function Request(reason) M.AuraControls.RequestAuraRuntime("shared", reason) end
local SHARED = {
    { path = "appearance.blizzard-aura-frames.hide-buffs", kind = "toggle", label = "Hide Blizzard Buff Frame",
        tip = Specs.Tip("Blizzard Buff & Debuff Frames", "Hides Blizzard's player Buff Frame near the minimap.", TIP),
        get = function() return Model().ReadHideBlizzardBuffFrame() end,
        set = function(value) Model().WriteHideBlizzardBuffFrame(value == true) end },
    { path = "appearance.blizzard-aura-frames.hide-debuffs", kind = "toggle", label = "Hide Blizzard Debuff Frame",
        tip = Specs.Tip("Blizzard Buff & Debuff Frames",
            "Hides only Blizzard's normal Debuff icons near the minimap. Private Auras and Deadly Debuff warnings remain visible.", TIP),
        get = function() return Model().ReadHideBlizzardDebuffFrame() end,
        set = function(value) Model().WriteHideBlizzardDebuffFrame(value == true) end },
    { path = "appearance.native-flow.weapon-enchants", kind = "toggle", label = "Show Weapon Enchants on Player",
        tip = Specs.Tip("Native weapon enchant auras", "Adds Blizzard's temporary weapon-enchantment buttons to the Player Buff container. "
            .. "This is one shared setting and uses the native aura flow without an MSUF ticker or OnUpdate.", TIP),
        get = function() return Model().ReadSharedBool("showWeaponEnchants", false) end,
        set = function(value)
            Model().WriteSharedBool("showWeaponEnchants", value == true)
            Request("AURAS3_WEAPON_ENCHANTS")
        end },
    { path = "appearance.buff.animate-new-icons", kind = "toggle", label = "Animate new icons",
        tip = Specs.Tip("Animate new icons", "New icons fade in. This setting applies to Unit Frames and Group Frames.", TIP),
        route = { settingKey = "auras3.shared.animateNewIcons", setting = "auras3.shared.animateNewIcons" },
        get = function() return Model().ReadSharedBool("animateNewIcons", false) end,
        set = function(value)
            Model().WriteSharedBool("animateNewIcons", value == true)
            Request("AURAS3_NEW_ICON_ANIMATION")
            Parts().ApplyService.Flush()
        end },
    { path = "appearance.round-up-duration-text", kind = "toggle", label = "Round Up Duration Text (Global)",
        tip = Specs.Tip("Round Up Duration Text (Global)", "Turn on to round aura countdowns up or off to round them down. "
            .. "With decimals set to 0, 1.1s shows as 2 when on and 1 when off. Applies to all unit and group frames. Decimal values stay unchanged.", TIP),
        route = { settingKey = "auras3.shared.roundUpDurationText", setting = "auras3.shared.roundUpDurationText" },
        get = function() return Model().ReadSharedBool("roundUpDurationText", true) end,
        set = function(value)
            Model().WriteSharedBool("roundUpDurationText", value == true)
            Parts().ApplyService.RequestAuras("shared", "AURAS3_DURATION_ROUNDING", { visuals = true })
            Parts().ApplyService.Flush()
        end },
    { path = "appearance.icon-skin.default", kind = "dropdown", label = "Icon Skin", dependents = true,
        values = function()
            local skins = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.IconSkins
            return skins and skins.List() or {}
        end,
        tip = Specs.Tip("Global icon skin", "Synced with Style > Icon Skins. Choose a skin for all icons, or No skin to use your own border and shadow.", TIP),
        route = { settingKey = "auras3.shared.iconSkinDefault.styleSkin", setting = "auras3.shared.iconSkinDefault.styleSkin" },
        get = function() return M.IconSkinsPage and M.IconSkinsPage.DefaultSkin() or "CUSTOM" end,
        set = function(value)
            if M.IconSkinsPage then M.IconSkinsPage.SelectDefault(value) end
        end },
}

-- Unit and group icons, aura bars and custom displays share these two
-- styles. Only the lane owns size, layout, visibility and threshold colors.
local TEXTS = {
    { key = "countdownText", path = "countdown-text", label = "Aura countdown", sample = "1:23", size = "cooldownTextSize" },
    { key = "stackText", path = "stack-text", label = "Aura stacks", sample = "3", size = "stackTextSize" },
}
local function Style(text)
    return MSUF.MSUF_Auras3.GetAuraFontInputs()[text.key]
end
local function Write(key, value)
    if value == "" or value == 0 then value = nil end
    Model().WriteValue("shared", key, value)
    local apply = Parts().ApplyService
    apply.RequestAuraFonts("shared", "AURAS3_FONT_VISUALS")
    apply.Flush()
end
local function FaceValues() return M.GlobalPage.FontValues(true) end
local function ReadStyle(key, def)
    local value = Model().ReadValue("shared", key)
    if def.key == "Shadow" then return Specs.CastbarShadowChoice(value) end
    if def.metric then return tonumber(value) or 0 end
    if value == "GLOBAL" then return "" end
    return value or ""
end
local function ColorField(text, field, key)
    field.kind = "color"
    field.get = function()
        local style = Style(text)
        return style.r, style.g, style.b
    end
    field.set = function(r, g, b) Write(key, { r, g, b }) end
    field.state = function()
        return {
            captureState = function() return Model().ReadValue("shared", key) end,
            restoreState = function(value) Write(key, value) end,
        }
    end
end
local function TextField(text, def)
    local suffix, key = def.key, text.key .. def.key
    local saved = "auras3.shared." .. key
    local field = { id = suffix, label = def.label, kind = "dropdown", route = { setting = saved, settingKey = saved },
        path = "appearance." .. text.path .. "." .. suffix:lower(), dependents = suffix == "Rendering" or suffix == "Shadow" }
    if suffix == "Color" then
        ColorField(text, field, key)
        return field
    end
    field.get = function() return ReadStyle(key, def) end
    field.set = function(v)
        if suffix == "Shadow" then v = Specs.CastbarShadowValue(v) end
        Write(key, v)
    end
    if suffix == "Shadow" or suffix == "Outline" then
        field.resolve = function()
            local style = Style(text)
            return style.flags, style.shadow
        end
        field.render = function(mode) Model().WriteValue("shared", text.key .. "Rendering", mode) end
    end
    if suffix == "Shadow" then
        field.kind = "toggle"
    elseif suffix == "Outline" then
        field.get, field.values = Specs.CastbarOutlineField(field.get, function() return Style(text).flags:find("SLUG", 1, true) end, "GLOBAL")
    elseif suffix == "Font" then
        field.values = FaceValues
    else
        field.values = function() return Specs.CastbarTextChoices(suffix, "GLOBAL") end
    end
    field.enabled = function()
        if def.metric then return Style(text).shadow end
        return true
    end
    return field
end
local function TextFields(text)
    if text.fields then return text.fields end
    local fields = { TextField(text, { key = "Font", label = "Font" }) }
    for _, def in ipairs(Specs.CastbarTextStyles) do fields[#fields + 1] = TextField(text, def) end
    fields[#fields + 1] = TextField(text, { key = "Color", label = "Text color" })
    text.fields = fields
    return fields
end
function Specs.AddAuraFontRows(part)
    for _, text in ipairs(TEXTS) do
        for _, field in ipairs(TextFields(text)) do
            local control = PREFIX .. field.path
            part.settings[#part.settings + 1] = { key = control, control = control, page = "auras3_styling", section = text.path,
                detailGroup = text.label, group = "text", savedKey = field.route.setting, kind = field.kind, label = field.label,
                color = field.kind == "color", scalarReset = field.kind ~= "color" }
        end
    end
end

-- Global Font binds the same getters, choices and writes as All frames.
local AuraText = {}
AuraText.__index = AuraText
function AuraText:sample()
    local style = Style(self.text)
    self.flags, self.shadow, self.shadowAlpha, self.distance = style.flags, style.shadow, style.opacity, style.distance
    self.r, self.g, self.b, self.previewPath = style.r, style.g, style.b, style.path
end
function AuraText:read(global)
    local _, saved = Model().EnsureDB()
    local text = self.text
    self.value = TextFields(text)[1].get()
    self.ownFace = self.value ~= ""
    self.face = self.ownFace and self.value or global
    self.size = tonumber(saved[text.size]) or 14
    self.source = M.Tr(self.ownFace and "Custom font" or "Global Font")
    self.ownStyle = false
    for _, def in ipairs(Specs.CastbarTextStyles) do
        local value = saved[text.key .. def.key]
        if value ~= nil and value ~= "" and value ~= "GLOBAL" and value ~= 0 then self.ownStyle = true break end
    end
    self.ownColors = type(saved[text.key .. "Color"]) == "table"
    self.custom = self.ownFace or self.ownStyle or self.ownColors
    self.enabled, self.hasColors = true, true
end
AuraText.values = FaceValues
local function SetField(item, field, value)
    if M.BlockCombatAction() or not field.enabled() then return end
    M.RunWithHistory(item.label, "menu:font:" .. item.id .. "." .. field.id, function() field.set(value) end)
end
function AuraText:set(v) SetField(self, TextFields(self.text)[1], v) end
function AuraText:colors()
    local fields = TextFields(self.text)
    local field = fields[#fields]
    local target = field.state()
    target.label, target.get, target.set = M.Tr(field.label), field.get, field.set
    return { target }
end
function AuraText:fields()
    local fields = {}
    local all = TextFields(self.text)
    for i = 2, #all - 1 do
        local field = all[i]
        if field.enabled() then
            fields[#fields + 1] = Specs.TextChoiceField({ id = field.id, kind = field.kind, label = M.Tr(field.label),
                values = field.values and field.values(), enabled = field.enabled, get = field.get,
                set = function(v) SetField(self, field, v) end }, field.id, field.resolve, field.render)
        end
    end
    return fields
end
function Specs.CollectAuraFonts(rows)
    for _, text in ipairs(TEXTS) do
        rows[#rows + 1] = setmetatable({ id = "auras3." .. text.key, group = M.Tr("Auras"), label = M.Tr(text.label),
            text = text, example = text.sample }, AuraText)
    end
end

-- A shape row is one control id per aura type, keyed with the part's aura type; the icon style rows are one control id for all five parts.
Specs.Late(function()
    for _, choice in ipairs(M.SHARED_AURA_STYLE_CONTAINER_VALUES) do
        local kind = choice.value
        Register(PREFIX .. "lane." .. kind:lower() .. ".auras3-icon-shape\031" .. kind, nil, ShapeRow)
    end
    for _, def in ipairs(ICON_STYLE) do
        Register(PREFIX .. "appearance.icon-style." .. (def.token or M.AuraCatalogToken(def.field)), def, IconStyleRow)
    end
    for _, def in ipairs(SHARED) do Register(PREFIX .. def.path, def) end
    for _, text in ipairs(TEXTS) do
        for _, field in ipairs(TextFields(text)) do Register(PREFIX .. field.path, field) end
    end
end, { rows = { "menu2.auras3_styling.auras" } })
