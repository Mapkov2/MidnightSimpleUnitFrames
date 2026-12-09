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
local function Apply(kind)
    local apply = applies[kind]
    if not apply then
        local run, write, flush, release, queue = Parts().CreateIconStyleApply(
            { appearanceKind = kind, RefreshStylePreview = Idle }, IDLE_GATES)
        apply = { run = run, write = write, flush = flush, release = release, queue = queue }
        applies[kind] = apply
    end
    return apply
end

-- The row a build returns ({ kind, label, path, get, set, values, min, max, enabled, dependents, beforeBind, tip, route }) as a spec;
-- a def that already is that row (the shared switches) needs no build. The control id is the page's: its metadata names the path
-- below the page's style tree and the route to the saved key.
local function Register(key, def, build)
    Specs.AddRow(key, function(env)
        local r = build and build(def, env.setting.prepareValue, env.ctx) or def
        local args = { r.label }
        if r.kind == "slider" then args = { r.label, r.min, r.max, 1 }
        elseif r.kind == "dropdown" then args = { r.label, r.values } end
        local row = M.AurasPage.PrepareRow({ r.kind, nil, nil, args, get = r.get, set = r.set, tip = r.tip,
            meta = M.AuraControls.AuraControlMeta(env.ctx, "style." .. r.path, nil, r.route) })
        local Invoker = M.UnitEditorAuraRows.Invoker
        return { kind = r.kind, row = row, values = r.values, enabled = r.enabled, reason = r.reason, dependents = r.dependents,
            beforeBind = r.beforeBind, invoke = Invoker(env.setting, nil, "read"), invokeWrite = Invoker(env.setting, nil, "write") }
    end)
end

-- Global icon shape of one aura type.
local SHAPE_NAMES = { playerDefensives = "Player Defensives", targetDots = "Dots on Target", externals = "External Defensive" }
local function ShapeRow(_, kind, ctx)
    return { kind = "dropdown", label = M.Format("%s Icon Shape", M.Tr(SHAPE_NAMES[kind] or M.AuraSettings.LaneTitle(kind))),
        path = "lane." .. kind:lower() .. ".auras3-icon-shape", values = M.AURA_ICON_SHAPE_VALUES,
        tip = Specs.Tip("Global icon shape", "Applies to every UnitFrame and GroupFrame icon of this Aura type. Spell Icons use the Buff appearance.", TIP),
        get = function() return Model().ReadSharedAppearanceIconShape(kind) end,
        set = function(value)
            Model().WriteSharedAppearanceIconShape(kind, value or "RECTANGLE")
            M.AuraControls.ApplyUnit(ctx, "shared", "AURAS3_ICON_SHAPE")
            Parts().ApplyService.Flush()
        end }
end

-- Icon Border & Shadow (saved per aura type in appearanceIconStyles). access reads and writes one field; a detail row
-- is enabled while its switch (gate) is on and no icon skin draws the icons.
local function Toggle(def, kind)
    return function() return Model().ReadSharedAppearanceBool(kind, def.field, false) end,
        function(value) Apply(kind).write(def.field, value == true, def.reason) end
end
local function Range(def, kind, drag)
    return function() return Model().ReadSharedAppearanceNumber(kind, def.field, def.default, def.min, def.max) end,
        function(value)
            local apply = Apply(kind)
            apply.write(def.field, tonumber(value) or def.default, def.reason, true)
            apply.queue(drag.control, def.reason)
        end
end
-- The alpha slider of a color: the swatch's RGB lives on the Colors page, only the alpha is edited here, as a percentage.
local function Alpha(def, kind, drag)
    local fallback = def.color
    local function Read()
        local color = Model().ReadSharedAppearanceValue(kind, def.field, fallback)
        return type(color) == "table" and color or fallback
    end
    return function() return math.floor(((tonumber(Read()[4]) or fallback[4]) * 100) + 0.5) end,
        function(value)
            local c, apply = Read(), Apply(kind)
            apply.write(def.field, { c[1] or fallback[1], c[2] or fallback[2], c[3] or fallback[3], (tonumber(value) or 100) / 100 },
                def.reason, true)
            apply.queue(drag.control, def.reason)
        end
end
local function BorderStyle(def, kind)
    return function() return Model().ReadSharedAppearanceBorderStyle(kind) end,
        function(value)
            Model().WriteSharedAppearanceBorderStyle(kind, value)
            Apply(kind).run(def.reason)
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
    { field = "styleBorderStyle", token = "border-style", kind = "dropdown", label = "Border Style", access = BorderStyle,
        reason = "AURAS3_ICON_STYLE_BORDER", gate = BORDER, tip = Specs.Tip("Icon border style", BORDER_TIP, TIP) },
    { field = "styleBorderThickness", kind = "slider", label = "Border Thickness", access = Range, reason = "AURAS3_ICON_STYLE_BORDER",
        gate = BORDER, min = 1, max = 8, default = 1 },
    { field = "styleBorderColor", token = "stylebordercolor-alpha", kind = "slider", label = "Border Alpha (%)", access = Alpha,
        reason = "AURAS3_ICON_STYLE_BORDER_COLOR", gate = BORDER, min = 0, max = 100, color = { 0, 0, 0, 1 } },
    { field = "styleShadowSize", kind = "slider", label = "Shadow Size", access = Range, reason = "AURAS3_ICON_STYLE_SHADOW",
        gate = SHADOW, min = 1, max = 16, default = 4 },
    { field = "styleShadowColor", token = "styleshadowcolor-alpha", kind = "slider", label = "Shadow Alpha (%)", access = Alpha,
        reason = "AURAS3_ICON_STYLE_SHADOW_COLOR", gate = SHADOW, min = 0, max = 100, color = { 0, 0, 0, 0.8 } },
}
-- A drag writes the preview only: the slider's release (or hiding it) applies the runtime once, as on the page.
local function HookRelease(drag, kind)
    return function(control)
        local apply = Apply(kind)
        drag.control = control
        control:HookScript("OnMouseUp", apply.release)
        control:HookScript("OnHide", apply.flush)
    end
end
local function IconStyleRow(def, kind)
    local drag = {}
    local get, set = def.access(def, kind, drag)
    local gate = def.gate
    local switchOn = gate and function() return Model().ReadSharedAppearanceBool(kind, gate, false) end
    return { kind = def.kind, label = def.label, path = "appearance.icon-style." .. (def.token or M.AuraCatalogToken(def.field)),
        values = def.kind == "dropdown" and Model().BorderStyleValues or nil, min = def.min, max = def.max, tip = def.tip,
        get = get, set = set, dependents = not gate, beforeBind = def.kind == "slider" and HookRelease(drag, kind) or nil,
        enabled = gate and function() return switchOn() and not M.IconSkinsPage.SkinDraws(kind) end,
        reason = gate and W.TurnOnReason(SWITCH_LABEL[gate], switchOn) }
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
        tip = Specs.Tip("Animate new icons", "Global Aura Appearance", TIP),
        route = { settingKey = "auras3.shared.animateNewIcons", setting = "auras3.shared.animateNewIcons" },
        get = function() return Model().ReadSharedBool("animateNewIcons", false) end,
        set = function(value)
            Model().WriteSharedBool("animateNewIcons", value == true)
            Request("AURAS3_NEW_ICON_ANIMATION")
            Parts().ApplyService.Flush()
        end },
}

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
end, { rows = { "menu2.auras3_styling.auras" } })
