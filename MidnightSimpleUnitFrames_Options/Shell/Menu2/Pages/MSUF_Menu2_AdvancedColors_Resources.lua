local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_AdvancedColors_Resources.lua"
-- Core functions this page calls by their global names: required here at
-- load, resolved at use time so a hook installed on one later still applies.
M.RequireGlobals("Shell/Menu2/Pages/MSUF_Menu2_AdvancedColors_Resources.lua", {
    "MSUF_GetDefaultPowerColor",
})

-- Advanced Colors page: Power and Class Resource colors.
-- Owns the power-type and class-power override readers and writers, the
-- combo-slot palettes, the Power / Class Power color sections and the painter's
-- Resources preview strip data. Split from MSUF_Menu2_AdvancedColors.lua: it
-- loads after that page (and its Group sibling), picks the page helpers from
-- M.ColorsPage and publishes its readers there for the context-color registry.
local W = M.Widgets
local Schema = M.ControlSchema
local AP = M.AdvancedPage or {}
local floor = math.floor
local min = math.min
local G, Bars, ValueToggleAt, ValueSwitchAt, ValueDropdownAt = AP.G, AP.Bars, AP.ValueToggleAt, AP.ValueSwitchAt, AP.ValueDropdownAt
local WL, ColorRows, KeyLabelMap, ValueTextPairs = M.WordList, M.ColorRows, M.KeyLabelMap, M.ValueTextPairs
local CP = M.ColorsPage or {}
M.ColorsPage = CP
local CurrentApplyService, RequestGeneral, ApplyColors, ApiRGB = CP.CurrentApplyService, CP.RequestGeneral, CP.ApplyColors, CP.ApiRGB
local TableRGB, ColorValueAt, Meta, Req, Opt = CP.TableRGB, CP.ColorValueAt, CP.Meta, CP.Req, CP.Opt
local COLOR_DATA, COLOR_PAINTER_CATEGORIES, COLOR_POWER_TOKENS, COLOR_CP_TOKENS =
    CP.COLOR_DATA, CP.COLOR_PAINTER_CATEGORIES, CP.COLOR_POWER_TOKENS, CP.COLOR_CP_TOKENS
local function ApplyClassPowerColors()
    M.RequestRefresh(nil, "class-power-colors")
    -- The painter's Resources strip paints straight from these DB values and
    -- has no writer of its own, so both apply paths poke it. Kept inline in
    -- this apply path.
    local painter = M.ColorPainter
    if painter and type(painter.RefreshResourcesStrip) == "function" then painter.RefreshResourcesStrip() end
    local apply = CurrentApplyService()
    if apply and type(apply.RequestClassPowerDomains) == "function" then
        return apply.RequestClassPowerDomains("MSUF2_CLASSPOWER_COLORS", { colors = true, playerHP = true },
            { preview = true, applyAll = false, colors = true, colorScope = "player" })
    end
    RequestGeneral("MSUF2_CLASSPOWER_COLORS", { preview = true, applyAll = false, colors = true, colorScope = "player" })
    Req.MSUF_ClassPower_InvalidateColors()
end
local COLOR_CP_SLOT_TOKENS = WL [[COMBO_POINTS_1 COMBO_POINTS_2 COMBO_POINTS_3 COMBO_POINTS_4 COMBO_POINTS_5 COMBO_POINTS_6 COMBO_POINTS_7]]
local COLOR_CP_SLOT_DEFAULTS = {}
for _, row in ipairs(ColorRows("COMBO_POINTS_1|1|0.00|0.95|1.00;COMBO_POINTS_2|2|0.00|0.95|1.00;COMBO_POINTS_3|3|1.00|1.00|0.00;"
    .. "COMBO_POINTS_4|4|1.00|1.00|0.00;COMBO_POINTS_5|5|1.00|1.00|0.00;COMBO_POINTS_6|6|1.00|0.05|0.05;COMBO_POINTS_7|7|1.00|0.05|0.05")) do
    COLOR_CP_SLOT_DEFAULTS[row.key] = { row.dr, row.dg, row.db }
end
local COLOR_CP_SLOT_MODES = ValueTextPairs "default=Resource color|ramp=Color ramp|custom=Custom slots"
local COLOR_CP_SLOT_COUNTS = {}
for _, resource in ipairs(CP.CLASS_POWER_SLOT_RESOURCES) do COLOR_CP_SLOT_COUNTS[resource[1]] = resource[2] end
if MSUF.Client.IsClassic or MSUF.Client.IsForever then
    COLOR_CP_SLOT_COUNTS.COMBO_POINTS = 5
    if MSUF.Client.IsMists then
        COLOR_CP_SLOT_COUNTS.CHI, COLOR_CP_SLOT_COUNTS.SOUL_SHARDS = 5, 4
        COLOR_CP_SLOT_COUNTS.SHADOW_ORBS, COLOR_CP_SLOT_COUNTS.BURNING_EMBERS = 3, 4
    end
end
COLOR_DATA.CP_SLOT_TOKENS = COLOR_CP_SLOT_TOKENS
COLOR_DATA.CP_SLOT_MODES = COLOR_CP_SLOT_MODES
local function PowerDefaultRGB(token)
    --- MSUF's own class-resource defaults (runes, soul shards) come first.
    if token then
        local r, g, b = Req.MSUF_GetDefaultPowerColor(token)
        if tonumber(r) and tonumber(g) and tonumber(b) then return tonumber(r), tonumber(g), tonumber(b) end
    end
    local col = PowerBarColor and token and PowerBarColor[token]
    if type(col) == "table" then
        local r = tonumber(col.r or col[1])
        local g = tonumber(col.g or col[2])
        local b = tonumber(col.b or col[3])
        if r and g and b then return r, g, b end
    end
    return 0.8, 0.8, 0.8
end
local function EnsurePowerOverrides()
    local g = G()
    if type(g.powerColorOverrides) ~= "table" then g.powerColorOverrides = {} end
    return g.powerColorOverrides
end
local function GetPowerOverrideRGB(token)
    local overrides = G().powerColorOverrides
    local r, g, b = PowerDefaultRGB(token)
    if type(overrides) == "table" then return TableRGB(overrides, token, r, g, b) end
    return r, g, b
end
local function SetPowerOverrideRGB(token, r, g, b)
    EnsurePowerOverrides()[token] = { r, g, b }
    ApplyColors()
end
local function ResetPowerOverride(token)
    EnsurePowerOverrides()[token] = nil
    ApplyColors()
end
local CLASS_POWER_STATIC_DEFAULTS = {}
for _, row in ipairs(ColorRows("CHARGED|Charged|0.60|0.20|0.80;SOUL_FRAGMENTS|Soul Fragments|0.00|0.80|0.00;"
    .. "SOUL_FRAGMENTS_META|Soul Fragments Meta|0.60|0.20|0.93;MAELSTROM_ABOVE_5|Maelstrom Above 5|1.00|0.50|0.00;"
    .. "ECLIPSE_SOLAR|Eclipse Solar|0.82|0.56|0.25;ECLIPSE_LUNAR|Eclipse Lunar|0.41|0.49|0.82;ECLIPSE_CA|Eclipse CA|0.30|1.00|0.43;"
    .. "STAGGER_GREEN|Stagger Green|0.52|1.00|0.52;STAGGER_YELLOW|Stagger Yellow|1.00|0.98|0.72;STAGGER_RED|Stagger Red|1.00|0.42|0.42;"
    .. "SOUL_FRAGMENTS_VENG|Soul Fragments Veng|0.34|0.06|0.46;WHIRLWIND|Whirlwind|0.20|0.80|0.20;TIP_OF_THE_SPEAR|Tip of the Spear|0.60|0.80|0.20;"
    .. "ICICLES|Icicles|0.50|0.80|1.00;EBON_MIGHT|Ebon Might|0.40|0.80|0.60")) do
    CLASS_POWER_STATIC_DEFAULTS[row.key] = { row.dr, row.dg, row.db }
end
local CLASS_POWER_POWER_DEFAULTS = KeyLabelMap("MAELSTROM=MAELSTROM|MAELSTROM_POWER=MAELSTROM|ASTRAL_POWER=LUNAR_POWER|AP_PREDICTION=LUNAR_POWER|"
    .. "INSANITY=INSANITY")
local function ClassPowerDefaultRGB(token)
    local slot = COLOR_CP_SLOT_DEFAULTS[token]
    if slot then return slot[1], slot[2], slot[3] end
    local static = CLASS_POWER_STATIC_DEFAULTS[token]
    if static then return static[1], static[2], static[3] end
    if token == "RESOURCE_TEXT" then return ApiRGB("GetGlobalFontColor", 1, 1, 1) end
    local powerToken = CLASS_POWER_POWER_DEFAULTS[token]
    if powerToken then return GetPowerOverrideRGB(powerToken) end
    return GetPowerOverrideRGB(token)
end
local function EnsureClassPowerOverrides()
    local g = G()
    if type(g.classPowerColorOverrides) ~= "table" then g.classPowerColorOverrides = {} end
    if type(g.classPowerBgColorOverrides) ~= "table" then g.classPowerBgColorOverrides = {} end
    return g
end
local function GetClassPowerRGB(token)
    local dr, dg, db = ClassPowerDefaultRGB(token)
    local g = G()
    return TableRGB(g.classPowerColorOverrides, token, dr, dg, db)
end
local function SetClassPowerRGB(token, r, g, b)
    EnsureClassPowerOverrides().classPowerColorOverrides[token] = { r, g, b }
    ApplyClassPowerColors()
end
-- Empowered / Charged: the empty-pip background defaults to the darkened fill.
-- The stored color applies only while Class Resources > Appearance selects the
-- custom empowered background; these writers change the color alone, so color
-- cancel/undo never changes that mode.
local CHARGED_BG_DEFAULTS = { bars = {} }
local function ClassPowerBgDefaultRGB(token)
    local shared = MSUF.ClassPowerColors
    if token == "CHARGED" and shared and shared.ResolveChargedBgColor then
        local r, g, b = GetClassPowerRGB(token)
        r, g, b = shared.ResolveChargedBgColor(r, g, b, CHARGED_BG_DEFAULTS)
        return r, g, b
    end
    return 0, 0, 0
end
local function GetClassPowerBgRGB(token)
    local dr, dg, db = ClassPowerBgDefaultRGB(token)
    return TableRGB(G().classPowerBgColorOverrides, token, dr, dg, db)
end
local function SetClassPowerBgRGB(token, r, g, b)
    EnsureClassPowerOverrides().classPowerBgColorOverrides[token] = { r, g, b }
    ApplyClassPowerColors()
end
local function ResetClassPowerRGB(token, bg)
    local g = EnsureClassPowerOverrides()
    if bg then g.classPowerBgColorOverrides[token] = nil else g.classPowerColorOverrides[token] = nil end
    ApplyClassPowerColors()
end
local function ClassPowerSlotToken(resourceToken, slot)
    if resourceToken == "COMBO_POINTS" and slot <= #COLOR_CP_SLOT_TOKENS then
        return COLOR_CP_SLOT_TOKENS[slot]
    end
    return tostring(resourceToken or "COMBO_POINTS") .. "_" .. tostring(slot)
end
local function ClassPowerSlotCount(resourceToken)
    return COLOR_CP_SLOT_COUNTS[resourceToken] or 0
end
local function GetClassPowerSlotMode(resourceToken)
    local bars = Bars()
    local modes = bars.classPowerSlotColorModes
    local mode = type(modes) == "table" and modes[resourceToken] or nil
    if mode == nil and resourceToken == "COMBO_POINTS" then mode = bars.classPowerComboPointColorMode end
    if mode ~= "ramp" and mode ~= "custom" then return "default" end
    return mode
end
local function SetClassPowerSlotMode(resourceToken, mode)
    local bars = Bars()
    if type(bars.classPowerSlotColorModes) ~= "table" then bars.classPowerSlotColorModes = {} end
    mode = (mode == "ramp" or mode == "custom") and mode or "default"
    bars.classPowerSlotColorModes[resourceToken] = mode ~= "default" and mode or nil
    if resourceToken == "COMBO_POINTS" then bars.classPowerComboPointColorMode = mode end
    ApplyClassPowerColors()
end
local function GetClassPowerSlotRGB(resourceToken, slot)
    local token = ClassPowerSlotToken(resourceToken, slot)
    local overrides = G().classPowerColorOverrides
    if type(overrides) == "table" and type(overrides[token]) == "table" then
        return TableRGB(overrides, token, 1, 1, 1)
    end
    if resourceToken ~= "COMBO_POINTS" and GetClassPowerSlotMode(resourceToken) ~= "ramp" then
        return GetClassPowerRGB(resourceToken)
    end
    local rampSlot = slot > 7 and 7 or slot
    local fallback = COLOR_CP_SLOT_DEFAULTS[COLOR_CP_SLOT_TOKENS[rampSlot]]
    if fallback then return fallback[1], fallback[2], fallback[3] end
    return GetClassPowerRGB(resourceToken)
end
local function ClassPowerFullColorToken(resourceToken)
    return tostring(resourceToken or "COMBO_POINTS") .. "_FULL"
end
local function ClassPowerFullColorEnabled(resourceToken)
    local enabled = Bars().classPowerFullColorEnabled
    return type(enabled) == "table" and enabled[resourceToken] == true
end
local function SetClassPowerFullColorEnabled(resourceToken, enabled)
    local bars = Bars()
    if type(bars.classPowerFullColorEnabled) ~= "table" then bars.classPowerFullColorEnabled = {} end
    bars.classPowerFullColorEnabled[resourceToken] = enabled == true and true or nil
    ApplyClassPowerColors()
end
local function GetClassPowerFullRGB(resourceToken)
    local token = ClassPowerFullColorToken(resourceToken)
    local overrides = G().classPowerColorOverrides
    if type(overrides) == "table" and type(overrides[token]) == "table" then
        return TableRGB(overrides, token, 1, 1, 1)
    end
    return GetClassPowerRGB(resourceToken)
end
local function BindPowerColor(ctx, widget, kind, label, get, set, meta)
    local write
    if type(set) == "table" then write, set = set.write, nil end
    return Schema.Bind(ctx, widget, { id = meta.controlId, kind = kind, labelKey = label,
        scope = "colors", applyDomain = "powerColors", get = get,
            customSetReason = "Writes the selected resource color mode, slot or color-channel record.",
        set = set, write = write, meta = meta })
end
local CLASS_POWER_CONTROLS = {
    Color = function(...) return Schema.Owned(ColorValueAt(...), "colors", "classPowerColors") end,
    Button = function(CH, ...) return Schema.Owned(CH.ButtonAt(...), "colors", "classPowerColors") end,
}
local function FullResourceRecord()
    local bars = Bars()
    if type(bars.classPowerFullColorEnabled) ~= "table" then bars.classPowerFullColorEnabled = {} end
    return bars.classPowerFullColorEnabled
end
-- The resource the Class Power Colors section edits, and the writes of its rows: the page and the editor's row specs
-- (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) bind the same functions. ctx is the owner's refresh context.
local function ClassPowerToken() return M.colorsCPToken or "COMBO_POINTS" end
local function RequestClassPowerEditorRefresh(ctx, reason)
    if M.RequestRefresh then
        M.RequestRefresh(ctx, reason or "class-power-resource-editor")
    elseif M.Refresh then
        M.Refresh(ctx)
    end
end
-- Writing a slot swatch or the full swatch turns its mode or switch on, so the section repaints.
local function SetClassPowerSlotColor(ctx, slot, r, g, c)
    local resourceToken = ClassPowerToken()
    local custom = GetClassPowerSlotMode(resourceToken) == "custom"
    if not custom then SetClassPowerSlotMode(resourceToken, "custom") end
    SetClassPowerRGB(ClassPowerSlotToken(resourceToken, slot), r, g, c)
    if not custom then RequestClassPowerEditorRefresh(ctx, "class-power-slot-color") end
end
local function SetClassPowerFullColor(ctx, r, g, b)
    local resourceToken = ClassPowerToken()
    local enabled = ClassPowerFullColorEnabled(resourceToken)
    if not enabled then SetClassPowerFullColorEnabled(resourceToken, true) end
    SetClassPowerRGB(ClassPowerFullColorToken(resourceToken), r, g, b)
    if not enabled then RequestClassPowerEditorRefresh(ctx, "class-power-full-color") end
end
local function ResetClassPowerSlots(ctx)
    local resourceToken = ClassPowerToken()
    local g = EnsureClassPowerOverrides()
    for i = 1, ClassPowerSlotCount(resourceToken) do
        g.classPowerColorOverrides[ClassPowerSlotToken(resourceToken, i)] = nil
    end
    ApplyClassPowerColors()
    RequestClassPowerEditorRefresh(ctx, "class-power-slots-reset")
end
local function ResetClassPowerFull(ctx)
    local resourceToken = ClassPowerToken()
    EnsureClassPowerOverrides().classPowerColorOverrides[ClassPowerFullColorToken(resourceToken)] = nil
    SetClassPowerFullColorEnabled(resourceToken, false)
    RequestClassPowerEditorRefresh(ctx, "class-power-full-color-reset")
end
local full_resource_write = { source = FullResourceRecord,
    resolve = function() return "bars.classPowerFullColorEnabled." .. ClassPowerToken() end,
    convert = function(value) return value == true and true or nil end, after = ApplyClassPowerColors
} --[[schema setter: J5.Colors.FullResource]]
-- The apply of the additional resource colors (Arcane window, marks): the page and the editor's row specs share it.
local function ApplyResourceExtrasColors()
    local apply=CurrentApplyService()
    if apply and apply.RequestClassPowerDomains then
        apply.RequestClassPowerDomains("MSUF2_RESOURCE_EXTRAS_COLORS", { full = true }, { preview = true, applyAll = false })
    else
        local refresh = Opt.MSUF_ClassPower_Refresh
        if refresh then refresh() end
    end
end
local function BuildPowerAndClassPowerColors(ctx, b, CH)
    if M.ResourceExtrasPage then M.ResourceExtrasPage.BuildColors(ctx,b,Bars,ColorValueAt,ApplyResourceExtrasColors) end
    local power = Schema.Section(b:CollapsibleSection("colors_power", "Power Bar Colors", 150, false), "colors")
    AP.MoveWidget(BindPowerColor(ctx, W.Toggle(power, "Power bar color by class"), "toggle", "Power bar color by class",
        function() return M.PowerBarColorByClass.Get() end,
        { write = M.PowerBarColorByClass.write },
        Meta("power.color_by_class")), power, 12, -94)
    M.colorsPowerToken = M.colorsPowerToken or "MANA"
    local powerColor
    AP.MoveWidget(BindPowerColor(ctx, W.Dropdown(power, "Power type", COLOR_DATA.POWER_TOKENS, 260), "dropdown", "Power type",
        function() return M.colorsPowerToken or "MANA" end,
        function(v)
            M.SetMenuStateValue("colorsPowerToken", v or "MANA")
            if powerColor then powerColor:SetRGB(GetPowerOverrideRGB(M.colorsPowerToken)) end
            -- The painter's resources preview strip mirrors this selection.
            if M.RequestRefresh then M.RequestRefresh(ctx, "power-color-token") end
        end,
        Meta("power.editor.resource_selector", "ephemeral")), power, 12, -10)
    powerColor = CP.FinishColorRow(ctx, BindPowerColor(ctx, W.Color(power, "Color"), "color", "Color",
        function() return GetPowerOverrideRGB(M.colorsPowerToken or "MANA") end,
        function(r, g, c) SetPowerOverrideRGB(M.colorsPowerToken or "MANA", r, g, c) end,
        Meta("power.editor.color")), power, 360, -10)
    Schema.Owned(CH.ButtonAt(power, "Reset", 360, -54, 90, function()
        ResetPowerOverride(M.colorsPowerToken or "MANA")
        if powerColor then powerColor:SetRGB(GetPowerOverrideRGB(M.colorsPowerToken or "MANA")) end
    end, "power.editor.reset"), "colors", "powerColors")
    local classPower = Schema.Section(b:CollapsibleSection("colors_class_power", "Class Power Colors", 430, false), "colors")
    M.colorsCPToken = M.colorsCPToken or "COMBO_POINTS"
    if MSUF.Client.SupportsClassResource and not MSUF.Client.SupportsClassResource(M.colorsCPToken) then
        M.colorsCPToken = "COMBO_POINTS"
    end
    local cpColor, cpBg, slotMode, slotReset, fullToggle, fullColor, fullReset, slotChrome
    local slotControls = {}
    local visibleSlotCount, slotControlsAvailable
    local function RefreshSlotControls()
        local resourceToken = M.colorsCPToken or "COMBO_POINTS"
        local count = min(#slotControls, ClassPowerSlotCount(resourceToken))
        local hasSlots = count > 0
        if slotControlsAvailable ~= hasSlots then
            -- New controls start shown. Avoid reapplying that default on the
            -- common slot-based resources; SetControlShown also refreshes the
            -- control layout and is intentionally reserved for real deltas.
            if slotControlsAvailable ~= nil or not hasSlots then
                for i = 1, 5 do W.SetControlShown(slotChrome[i], hasSlots) end
            end
            slotControlsAvailable = hasSlots
        end
        if visibleSlotCount == nil then
            for i = count + 1, #slotControls do W.SetControlShown(slotControls[i], false) end
        elseif count < visibleSlotCount then
            for i = count + 1, visibleSlotCount do W.SetControlShown(slotControls[i], false) end
        elseif count > visibleSlotCount then
            for i = visibleSlotCount + 1, count do W.SetControlShown(slotControls[i], true) end
        end
        visibleSlotCount = count
    end
    ValueDropdownAt(ctx, classPower, "Resource type", 12, -10, COLOR_DATA.CP_TOKENS, 310,
        function() return M.colorsCPToken or "COMBO_POINTS" end,
        function(v)
            M.SetMenuStateValue("colorsCPToken", v or "COMBO_POINTS")
            RequestClassPowerEditorRefresh(ctx, "class-power-resource-selection")
        end,
        Meta("class_power.editor.resource_selector", "ephemeral"))
    cpColor = CLASS_POWER_CONTROLS.Color(ctx, classPower, "Color", 360, -10,
        function() return GetClassPowerRGB(M.colorsCPToken or "COMBO_POINTS") end,
        function(r, g, c) SetClassPowerRGB(M.colorsCPToken or "COMBO_POINTS", r, g, c) end,
        nil, nil, Meta("class_power.editor.foreground_color"))
    cpBg = CLASS_POWER_CONTROLS.Color(ctx, classPower, "Background", 360, -46,
        function() return GetClassPowerBgRGB(M.colorsCPToken or "COMBO_POINTS") end,
        function(r, g, c) SetClassPowerBgRGB(M.colorsCPToken or "COMBO_POINTS", r, g, c) end,
        nil, nil, Meta("class_power.editor.background_color"))
    CLASS_POWER_CONTROLS.Button(CH, classPower, "Reset color", 360, -86, 110, function()
        ResetClassPowerRGB(M.colorsCPToken or "COMBO_POINTS", false)
        if cpColor then cpColor:SetRGB(GetClassPowerRGB(M.colorsCPToken or "COMBO_POINTS")) end
    end, "class_power.editor.reset_foreground")
    CLASS_POWER_CONTROLS.Button(CH, classPower, "Reset bg", 480, -86, 110, function()
        ResetClassPowerRGB(M.colorsCPToken or "COMBO_POINTS", true)
        if cpBg then cpBg:SetRGB(GetClassPowerBgRGB(M.colorsCPToken or "COMBO_POINTS")) end
    end, "class_power.editor.reset_background")
    slotMode = ValueDropdownAt(ctx, classPower, "Resource slot mode", 12, -92, COLOR_DATA.CP_SLOT_MODES, 230,
        function()
            return GetClassPowerSlotMode(M.colorsCPToken or "COMBO_POINTS")
        end,
        function(v)
            SetClassPowerSlotMode(M.colorsCPToken or "COMBO_POINTS", v)
        end,
        Meta("class_power.resource_slots.mode"))
    fullToggle = ValueSwitchAt(ctx, classPower, "Full resource color", 360, -116, 150,
        function() return ClassPowerFullColorEnabled(M.colorsCPToken or "COMBO_POINTS") end,
        { write = full_resource_write },
        Meta("class_power.full_resource.enabled"))
    fullColor = CLASS_POWER_CONTROLS.Color(ctx, classPower, "Full", 540, -116,
        function() return GetClassPowerFullRGB(M.colorsCPToken or "COMBO_POINTS") end,
        function(r, g, b) SetClassPowerFullColor(ctx, r, g, b) end, 36, 44, Meta("class_power.full_resource.color"))
    for i = 1, 10 do
        local slot = i
        slotControls[i] = CLASS_POWER_CONTROLS.Color(ctx, classPower, tostring(i), 12 + ((i - 1) % 4) * 160, -154 - floor((i - 1) / 4) * 38,
            function() return GetClassPowerSlotRGB(M.colorsCPToken or "COMBO_POINTS", slot) end,
            function(r, g, c) SetClassPowerSlotColor(ctx, slot, r, g, c) end, 24, 44, Meta("class_power.resource_slots.slot." .. tostring(i)))
    end
    slotReset = CLASS_POWER_CONTROLS.Button(CH, classPower, "Reset slots", 12, -284, 120, function() ResetClassPowerSlots(ctx) end,
        "class_power.resource_slots.reset")
    fullReset = CLASS_POWER_CONTROLS.Button(CH, classPower, "Reset full", 142, -284, 110, function() ResetClassPowerFull(ctx) end,
        "class_power.full_resource.reset")
    slotChrome = { slotMode, slotReset, fullToggle, fullColor, fullReset }
    M.TrackRefresh(ctx, RefreshSlotControls)
end
local function TokenText(list, value)
    for i = 1, #(list or {}) do
        local item = list[i]
        if item.value == value then return item.text or tostring(value) end
    end
    return tostring(value or "")
end
-- The Resources tab renders a menu-only preview strip instead of the live unit
-- frames: it must follow the Power type / Resource type dropdown selection,
-- which the player's real frames cannot show for foreign classes.
local COLOR_RESOURCES_CATEGORY
for i = 1, #COLOR_PAINTER_CATEGORIES do
    if COLOR_PAINTER_CATEGORIES[i].key == "resources" then COLOR_RESOURCES_CATEGORY = COLOR_PAINTER_CATEGORIES[i] end
end
COLOR_RESOURCES_CATEGORY.preview = {
    powerLabel = function() return TokenText(COLOR_POWER_TOKENS, M.colorsPowerToken or "MANA") end,
    power = function() return GetPowerOverrideRGB(M.colorsPowerToken or "MANA") end,
    powerBg = function() return ApiRGB("GetPowerBarBackgroundColor", 0, 0, 0) end,
    resourceLabel = function() return TokenText(COLOR_CP_TOKENS, M.colorsCPToken or "COMBO_POINTS") end,
    resource = function() return GetClassPowerRGB(M.colorsCPToken or "COMBO_POINTS") end,
    resourceBg = function() return GetClassPowerBgRGB(M.colorsCPToken or "COMBO_POINTS") end,
    slotCount = function() return ClassPowerSlotCount(M.colorsCPToken or "COMBO_POINTS") end,
    slot = function(i) return GetClassPowerSlotRGB(M.colorsCPToken or "COMBO_POINTS", i) end,
    fullEnabled = function() return ClassPowerFullColorEnabled(M.colorsCPToken or "COMBO_POINTS") end,
    full = function() return GetClassPowerFullRGB(M.colorsCPToken or "COMBO_POINTS") end,
}
-- Published for the context-color registry sibling, the Fonts swatches and
-- the page's lazy category builders.
CP.GetPowerOverrideRGB = GetPowerOverrideRGB
CP.SetPowerOverrideRGB = SetPowerOverrideRGB
CP.ApplyClassPowerColors = ApplyClassPowerColors
CP.GetClassPowerRGB = GetClassPowerRGB
CP.SetClassPowerRGB = SetClassPowerRGB
CP.GetClassPowerBgRGB = GetClassPowerBgRGB
CP.SetClassPowerBgRGB = SetClassPowerBgRGB
CP.ClassPowerSlotToken = ClassPowerSlotToken
CP.ClassPowerSlotCount = ClassPowerSlotCount
CP.GetClassPowerSlotMode = GetClassPowerSlotMode
CP.SetClassPowerSlotMode = SetClassPowerSlotMode
CP.GetClassPowerSlotRGB = GetClassPowerSlotRGB
CP.ClassPowerFullColorToken = ClassPowerFullColorToken
CP.ClassPowerFullColorEnabled = ClassPowerFullColorEnabled
CP.SetClassPowerFullColorEnabled = SetClassPowerFullColorEnabled
CP.GetClassPowerFullRGB = GetClassPowerFullRGB
CP.ApplyResourceExtrasColors = ApplyResourceExtrasColors
CP.ClassPowerToken = ClassPowerToken
CP.ResetClassPowerRGB = ResetClassPowerRGB
CP.SetClassPowerSlotColor = SetClassPowerSlotColor
CP.SetClassPowerFullColor = SetClassPowerFullColor
CP.ResetClassPowerSlots = ResetClassPowerSlots
CP.ResetClassPowerFull = ResetClassPowerFull
CP.FULL_RESOURCE_WRITE = full_resource_write
CP.BuildPowerAndClassPowerColors = BuildPowerAndClassPowerColors
