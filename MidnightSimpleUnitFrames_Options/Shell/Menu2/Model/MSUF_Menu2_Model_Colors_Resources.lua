local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this page calls by their global names: required here at
-- load, resolved at use time so a hook installed on one later still applies.
M.RequireGlobals("Shell/Menu2/Model/MSUF_Menu2_Model_Colors_Resources.lua", {
    "MSUF_GetDefaultPowerColor",
})

-- Colors model: Power and Class Resource colors.
-- Owns the power-type and class-power override readers and writers and the
-- combo-slot palettes. It loads after the Colors model (and its Group sibling),
-- picks the helpers from M.ColorsPage and publishes its readers there for the
-- Power / Class Power sections (Public/MSUF_Menu2_Colors_Resources.lua) and the
-- context-color registry.
local AP = M.AdvancedPage or {}
local G, Bars = AP.G, AP.Bars
local WL, ColorRows, KeyLabelMap, ValueTextPairs = M.WordList, M.ColorRows, M.KeyLabelMap, M.ValueTextPairs
local CP = M.ColorsPage or {}
M.ColorsPage = CP
local CurrentApplyService, RequestGeneral, ApplyColors, ApiRGB = CP.CurrentApplyService, CP.RequestGeneral, CP.ApplyColors, CP.ApiRGB
local TableRGB, Req, Opt = CP.TableRGB, CP.Req, CP.Opt
local COLOR_DATA = CP.COLOR_DATA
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
local COLOR_CP_SLOT_COUNTS, COLOR_CP_SINGLE_BAR = {}, {}
for _, resource in ipairs(CP.CLASS_POWER_SLOT_RESOURCES) do
    COLOR_CP_SLOT_COUNTS[resource[1]], COLOR_CP_SINGLE_BAR[resource[1]] = resource[2], resource.singleBar
end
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
    .. "EBON_MIGHT|Ebon Might|0.40|0.80|0.60")) do
    CLASS_POWER_STATIC_DEFAULTS[row.key] = { row.dr, row.dg, row.db }
end
local resourceDefaults = MSUF.Require("MSUF_CP_CONST", "Shell/Menu2/Model/MSUF_Menu2_Model_Colors_Resources.lua").RESOURCE_COLOR_DEFAULTS or {}
for token, color in pairs(resourceDefaults) do CLASS_POWER_STATIC_DEFAULTS[token] = color end
local CLASS_POWER_POWER_DEFAULTS = KeyLabelMap("MAELSTROM=MAELSTROM|MAELSTROM_POWER=MAELSTROM|AP_PREDICTION=LUNAR_POWER|"
    .. "INSANITY=INSANITY")
local function ClassPowerDefaultRGB(token)
    local slot = COLOR_CP_SLOT_DEFAULTS[token]
    if slot then return slot[1], slot[2], slot[3] end
    local static = CLASS_POWER_STATIC_DEFAULTS[token]
    if static then return static[1], static[2], static[3] end
    if token == "RESOURCE_TEXT" then return ApiRGB("GetGlobalFontColor", 1, 1, 1) end
    local powerToken = CLASS_POWER_POWER_DEFAULTS[token]
    if token == "MAELSTROM_POWER" then
        -- The bar's own fallback (ClassPower/MSUF_CP_Controller_Colors.lua): Maelstrom Weapon first.
        return TableRGB(G().classPowerColorOverrides, powerToken, GetPowerOverrideRGB(powerToken))
    end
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
    if token == "MAELSTROM_POWER" then return TableRGB(G().classPowerBgColorOverrides, "MAELSTROM", 0, 0, 0) end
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
    local key = bg and "classPowerBgColorOverrides" or "classPowerColorOverrides"
    local shipped = MSUF.Defaults.Get("general", key)
    EnsureClassPowerOverrides()[key][token] = shipped and shipped[token]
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
-- Whether the live bar paints slot and full resource colors.
local function ClassPowerUsesSlotColors(resourceToken)
    return ClassPowerSlotCount(resourceToken) > 0 and not COLOR_CP_SINGLE_BAR[resourceToken]
end
-- Colors of a part on another bar (upper pips, prediction, text) or of Player Power (Ebon Might, Eclipse outside Mists):
-- no background of their own to paint.
local COLOR_CP_NO_BACKGROUND = M.KeySetFromWords("MAELSTROM_ABOVE_5 AP_PREDICTION EBON_MIGHT RESOURCE_TEXT"
    .. (MSUF.Client.IsMists and "" or " ECLIPSE_SOLAR ECLIPSE_LUNAR ECLIPSE_CA"))
local function ClassPowerHasBackground(resourceToken) return not COLOR_CP_NO_BACKGROUND[resourceToken] end
local Schema = M.ControlSchema
local function GetClassPowerSlotMode(resourceToken, original)
    local bars = Bars()
    local modes = bars.classPowerSlotColorModes
    local mode
    if type(modes) == "table" then
        mode = modes[resourceToken]
        if original then mode = Schema.OriginalValue(modes, resourceToken) end
    end
    if mode == nil and resourceToken == "COMBO_POINTS" then
        mode = bars.classPowerComboPointColorMode
        if original then mode = Schema.OriginalValue(bars, "classPowerComboPointColorMode") end
    end
    if mode ~= "ramp" and mode ~= "custom" then return "default" end
    return mode
end
local function SetClassPowerSlotMode(resourceToken, mode)
    local bars = Bars()
    if type(bars.classPowerSlotColorModes) ~= "table" then bars.classPowerSlotColorModes = {} end
    Schema.ForgetProjection(bars.classPowerSlotColorModes, resourceToken)
    if resourceToken == "COMBO_POINTS" then Schema.ForgetProjection(bars, "classPowerComboPointColorMode") end
    local overrides = G().classPowerColorOverrides
    if overrides then
        for i = 1, ClassPowerSlotCount(resourceToken) do Schema.ForgetProjection(overrides, ClassPowerSlotToken(resourceToken, i)) end
    end
    mode = (mode == "ramp" or mode == "custom") and mode or "default"
    bars.classPowerSlotColorModes[resourceToken] = mode ~= "default" and mode or nil
    if resourceToken == "COMBO_POINTS" then bars.classPowerComboPointColorMode = mode end
    ApplyClassPowerColors()
end
local function SlotFallback(resourceToken, slot, mode)
    if mode == "default" or mode == "custom" and resourceToken ~= "COMBO_POINTS" then
        return GetClassPowerRGB(resourceToken)
    end
    local rampSlot = slot > 7 and 7 or slot
    local fallback = COLOR_CP_SLOT_DEFAULTS[COLOR_CP_SLOT_TOKENS[rampSlot]]
    if fallback then return fallback[1], fallback[2], fallback[3] end
    return GetClassPowerRGB(resourceToken)
end
local function GetClassPowerSlotRGB(resourceToken, slot)
    local mode = GetClassPowerSlotMode(resourceToken)
    local r, g, b = SlotFallback(resourceToken, slot, mode)
    if mode ~= "custom" then return r, g, b end
    return TableRGB(G().classPowerColorOverrides, ClassPowerSlotToken(resourceToken, slot), r, g, b)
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
local function SetClassPowerSlotColor(ctx, resourceToken, slot, r, g, c)
    local general, bars = G(), Bars()
    local token = ClassPowerSlotToken(resourceToken, slot)
    local overrides = type(general.classPowerColorOverrides) == "table" and general.classPowerColorOverrides or {}
    local oldMode = GetClassPowerSlotMode(resourceToken)
    local original = GetClassPowerSlotMode(resourceToken, true)
    local dr, dg, db = SlotFallback(resourceToken, slot, original)
    if original == "custom" then
        local saved = Schema.OriginalValue(overrides, token)
        if saved then dr, dg, db = TableRGB({ saved }, 1, dr, dg, db) end
        Schema.Companion(overrides, token, r ~= dr or g ~= dg or c ~= db, { r, g, c })
    else
        -- Until every edited slot matches the old mode, custom slots must still render all picks.
        Schema.Companion(overrides, token, true, { r, g, c })
        local custom = false
        for i = 1, ClassPowerSlotCount(resourceToken) do
            local key = ClassPowerSlotToken(resourceToken, i)
            local _, edited = Schema.OriginalValue(overrides, key)
            if edited then
                local rr, gg, bb = SlotFallback(resourceToken, i, original)
                local rgb = overrides[key]
                if rgb[1] ~= rr or rgb[2] ~= gg or rgb[3] ~= bb then custom = true break end
            end
        end
        if not custom then
            for i = 1, ClassPowerSlotCount(resourceToken) do Schema.Companion(overrides, ClassPowerSlotToken(resourceToken, i), false) end
        end
        local modes = type(bars.classPowerSlotColorModes) == "table" and bars.classPowerSlotColorModes or {}
        Schema.Companion(modes, resourceToken, custom, "custom")
        bars.classPowerSlotColorModes = next(modes) and modes or nil
        if resourceToken == "COMBO_POINTS" then Schema.Companion(bars, "classPowerComboPointColorMode", custom, "custom") end
    end
    general.classPowerColorOverrides = next(overrides) and overrides or nil
    ApplyClassPowerColors()
    if GetClassPowerSlotMode(resourceToken) ~= oldMode then RequestClassPowerEditorRefresh(ctx, "class-power-slot-color") end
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
    -- Editing a slot turned the custom mode on; without its colors that mode shows the ramp.
    SetClassPowerSlotMode(resourceToken, "default")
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
-- The Class Power Colors rows (Model/MSUF_Menu2_Model_Colors.lua row definitions) of the resource the menu has selected:
-- the page builds them with its refresh context, the editor's specs with none (they refresh the active entry). Slot swatch n
-- waits for the resource's n-th slot; the slot mode, the full color pair and the slot and full resets for a resource that paints them.
local CP_COLORS = "classPowerColors"
local ColorRow = M.AdvancedColorsParts.ColorRow
local function HasSlots() return ClassPowerUsesSlotColors(ClassPowerToken()) end
local function HasBackground() return ClassPowerHasBackground(ClassPowerToken()) end
local function SetSlotMode(mode) SetClassPowerSlotMode(ClassPowerToken(), mode) end
local function ClassPowerSlotRow(ctx, slot)
    local row = ColorRow("class_power.resource_slots.slot." .. slot, tostring(slot), CP_COLORS, nil,
        function() return GetClassPowerSlotRGB(ClassPowerToken(), slot) end,
        function(r, g, b) SetClassPowerSlotColor(ctx, ClassPowerToken(), slot, r, g, b) end)
    row.enabled, row.dependents = function() return HasSlots() and ClassPowerSlotCount(ClassPowerToken()) >= slot end, true
    return row
end
local function ClassPowerRows(ctx)
    local rows = {
        color = ColorRow("class_power.editor.foreground_color", "Color", CP_COLORS, nil,
            function() return GetClassPowerRGB(ClassPowerToken()) end,
            function(r, g, b) SetClassPowerRGB(ClassPowerToken(), r, g, b) end),
        background = ColorRow("class_power.editor.background_color", "Background", CP_COLORS, nil,
            function() return GetClassPowerBgRGB(ClassPowerToken()) end,
            function(r, g, b) SetClassPowerBgRGB(ClassPowerToken(), r, g, b) end),
        full = ColorRow("class_power.full_resource.color", "Full", CP_COLORS, nil,
            function() return GetClassPowerFullRGB(ClassPowerToken()) end,
            function(r, g, b) SetClassPowerFullColor(ctx, r, g, b) end),
        fullSwitch = { path = "class_power.full_resource.enabled", kind = "toggle", label = "Full resource color", switch = true,
            dependents = true, enabled = HasSlots, write = full_resource_write,
            get = function() return ClassPowerFullColorEnabled(ClassPowerToken()) end },
        slotMode = { path = "class_power.resource_slots.mode", kind = "dropdown", label = "Resource slot mode", dependents = true,
            enabled = HasSlots, values = COLOR_CP_SLOT_MODES, set = SetSlotMode,
            get = function() return GetClassPowerSlotMode(ClassPowerToken()) end },
        resetColor = { path = "class_power.editor.reset_foreground", label = "Reset color", domain = CP_COLORS,
            action = function() ResetClassPowerRGB(ClassPowerToken(), false) end },
        resetBackground = { path = "class_power.editor.reset_background", label = "Reset bg", domain = CP_COLORS,
            enabled = HasBackground, action = function() ResetClassPowerRGB(ClassPowerToken(), true) end },
        resetSlots = { path = "class_power.resource_slots.reset", label = "Reset slots", domain = CP_COLORS, enabled = HasSlots,
            action = function() ResetClassPowerSlots(ctx) end },
        resetFull = { path = "class_power.full_resource.reset", label = "Reset full", domain = CP_COLORS, enabled = HasSlots,
            action = function() ResetClassPowerFull(ctx) end },
        slots = {},
    }
    rows.background.enabled, rows.background.dependents = HasBackground, true
    rows.full.enabled, rows.full.dependents = HasSlots, true
    for slot = 1, 10 do rows.slots[slot] = ClassPowerSlotRow(ctx, slot) end
    return rows
end
-- Published for the context-color registry sibling, the Fonts swatches and
-- the page's lazy category builders.
CP.ClassPowerRows = ClassPowerRows
CP.GetPowerOverrideRGB = GetPowerOverrideRGB
CP.SetPowerOverrideRGB = SetPowerOverrideRGB
CP.ApplyClassPowerColors = ApplyClassPowerColors
CP.GetClassPowerRGB = GetClassPowerRGB
CP.SetClassPowerRGB = SetClassPowerRGB
CP.GetClassPowerBgRGB = GetClassPowerBgRGB
CP.SetClassPowerBgRGB = SetClassPowerBgRGB
CP.ClassPowerSlotToken = ClassPowerSlotToken
CP.ClassPowerSlotCount = ClassPowerSlotCount
CP.ClassPowerUsesSlotColors = ClassPowerUsesSlotColors
CP.ClassPowerHasBackground = ClassPowerHasBackground
CP.GetClassPowerSlotMode = GetClassPowerSlotMode
CP.SetClassPowerSlotMode = SetClassPowerSlotMode
CP.GetClassPowerSlotRGB = GetClassPowerSlotRGB
CP.SetClassPowerSlotColor = SetClassPowerSlotColor
CP.ClassPowerFullColorToken = ClassPowerFullColorToken
CP.ClassPowerFullColorEnabled = ClassPowerFullColorEnabled
CP.SetClassPowerFullColorEnabled = SetClassPowerFullColorEnabled
CP.GetClassPowerFullRGB = GetClassPowerFullRGB
CP.ApplyResourceExtrasColors = ApplyResourceExtrasColors
CP.ClassPowerToken = ClassPowerToken
CP.ResetPowerOverride = ResetPowerOverride
CP.RequestClassPowerEditorRefresh = RequestClassPowerEditorRefresh
