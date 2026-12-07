-- Colors page: Power and Class Power color sections and the painter's Resources preview strip data, over the
-- resource color model (Model/MSUF_Menu2_Model_Colors_Resources.lua).
local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Schema = M.ControlSchema
local AP = M.AdvancedPage or {}
local floor = math.floor
local min = math.min
local Bars, ValueSwitchAt, ValueDropdownAt = AP.Bars, AP.ValueSwitchAt, AP.ValueDropdownAt
local CP = M.ColorsPage
local ApiRGB, ColorValueAt, Meta = CP.ApiRGB, CP.ColorValueAt, CP.Meta
local COLOR_DATA, COLOR_PAINTER_CATEGORIES, COLOR_POWER_TOKENS, COLOR_CP_TOKENS =
    CP.COLOR_DATA, CP.COLOR_PAINTER_CATEGORIES, CP.COLOR_POWER_TOKENS, CP.COLOR_CP_TOKENS
local GetPowerOverrideRGB, SetPowerOverrideRGB, ResetPowerOverride = CP.GetPowerOverrideRGB, CP.SetPowerOverrideRGB,
    CP.ResetPowerOverride
local GetClassPowerRGB, SetClassPowerRGB, GetClassPowerBgRGB, SetClassPowerBgRGB, ResetClassPowerRGB =
    CP.GetClassPowerRGB, CP.SetClassPowerRGB, CP.GetClassPowerBgRGB, CP.SetClassPowerBgRGB, CP.ResetClassPowerRGB
local ClassPowerSlotCount, GetClassPowerSlotMode, SetClassPowerSlotMode, GetClassPowerSlotRGB =
    CP.ClassPowerSlotCount, CP.GetClassPowerSlotMode, CP.SetClassPowerSlotMode, CP.GetClassPowerSlotRGB
local ClassPowerFullColorEnabled, GetClassPowerFullRGB, SetClassPowerSlotColor, SetClassPowerFullColor =
    CP.ClassPowerFullColorEnabled, CP.GetClassPowerFullRGB, CP.SetClassPowerSlotColor, CP.SetClassPowerFullColor
local ResetClassPowerSlots, ResetClassPowerFull, RequestClassPowerEditorRefresh =
    CP.ResetClassPowerSlots, CP.ResetClassPowerFull, CP.RequestClassPowerEditorRefresh
local full_resource_write, ApplyResourceExtrasColors = CP.FULL_RESOURCE_WRITE, CP.ApplyResourceExtrasColors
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
    slotCount = function() return ClassPowerSlotCount(M.colorsCPToken or "COMBO_POINTS") end,
    slot = function(i) return GetClassPowerSlotRGB(M.colorsCPToken or "COMBO_POINTS", i) end,
    fullEnabled = function() return ClassPowerFullColorEnabled(M.colorsCPToken or "COMBO_POINTS") end,
    full = function() return GetClassPowerFullRGB(M.colorsCPToken or "COMBO_POINTS") end,
}
CP.BuildPowerAndClassPowerColors = BuildPowerAndClassPowerColors
