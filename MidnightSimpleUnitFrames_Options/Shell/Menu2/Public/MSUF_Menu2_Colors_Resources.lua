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
local GetClassPowerRGB, ClassPowerSlotCount, GetClassPowerSlotRGB = CP.GetClassPowerRGB, CP.ClassPowerSlotCount,
    CP.GetClassPowerSlotRGB
local ClassPowerFullColorEnabled, GetClassPowerFullRGB = CP.ClassPowerFullColorEnabled, CP.GetClassPowerFullRGB
local RequestClassPowerEditorRefresh, ApplyResourceExtrasColors = CP.RequestClassPowerEditorRefresh, CP.ApplyResourceExtrasColors
local RowColorAt, ResetAt = M.AdvancedColorsParts.RowColorAt, M.AdvancedColorsParts.ResetAt
local function BindPowerColor(ctx, widget, kind, label, get, set, meta)
    local write
    if type(set) == "table" then write, set = set.write, nil end
    return Schema.Bind(ctx, widget, { id = meta.controlId, kind = kind, labelKey = label,
        scope = "colors", applyDomain = "powerColors", get = get,
            customSetReason = "Writes the selected resource color mode, slot or color-channel record.",
        set = set, write = write, meta = meta })
end
local function BuildPowerAndClassPowerColors(ctx, b, CH)
    if M.ResourceExtrasPage then M.ResourceExtrasPage.BuildColors(ctx,b,Bars,ColorValueAt,ApplyResourceExtrasColors) end
    local power = Schema.Section(b:CollapsibleSection("colors_power", "Power Bar Colors", 150, false), "colors")
    local byClass = M.PowerBarColorByClass
    AP.MoveWidget(BindPowerColor(ctx, W.Toggle(power, byClass.label), byClass.kind, byClass.label, byClass.get,
        { write = byClass.write }, Meta(byClass.path)), power, 12, -94)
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
    local classPower = Schema.Section(b:CollapsibleSection("colors_class_power", "Class Resource Colors", 430, false), "colors")
    M.colorsCPToken = M.colorsCPToken or "COMBO_POINTS"
    if MSUF.Client.SupportsClassResource and not MSUF.Client.SupportsClassResource(M.colorsCPToken) then
        M.colorsCPToken = "COMBO_POINTS"
    end
    local cpColor, cpBg, bgControls, slotMode, slotReset, fullToggle, fullColor, fullReset, slotChrome
    local slotControls = {}
    local visibleSlotCount, slotControlsAvailable, slotColorsUsed, backgroundUsed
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
            -- Losing a swatch is part of the selection change, not a later search visit.
            local slot = M.pageHistoryAnchor and CP.NATIVE_CLASS_POWER_COLOR_STATES[M.pageHistoryAnchor]
            if slot and slot > count then M.pageHistoryAnchor = nil end
            for i = count + 1, visibleSlotCount do W.SetControlShown(slotControls[i], false) end
        elseif count > visibleSlotCount then
            for i = visibleSlotCount + 1, count do W.SetControlShown(slotControls[i], true) end
        end
        if visibleSlotCount and count ~= visibleSlotCount and M.activeKey == "opt_colors" then
            M.RefreshPageHistoryNav()
        end
        visibleSlotCount = count
        local used = CP.ClassPowerUsesSlotColors(resourceToken)
        if slotColorsUsed ~= used then
            W.SetControlsEnabled(slotChrome, used)
            W.SetControlsEnabled(slotControls, used)
            slotColorsUsed = used
        end
        local hasBackground = CP.ClassPowerHasBackground(resourceToken)
        if backgroundUsed ~= hasBackground then
            W.SetControlsEnabled(bgControls, hasBackground)
            backgroundUsed = hasBackground
        end
    end
    ValueDropdownAt(ctx, classPower, "Resource type", 12, -10, COLOR_DATA.CP_TOKENS, 310,
        function() return M.colorsCPToken or "COMBO_POINTS" end,
        function(v)
            M.SetMenuStateValue("colorsCPToken", v or "COMBO_POINTS")
            RequestClassPowerEditorRefresh(ctx, "class-power-resource-selection")
        end,
        Meta("class_power.editor.resource_selector", "ephemeral"))
    local rows = CP.ClassPowerRows(ctx)
    local mode, switch = rows.slotMode, rows.fullSwitch
    cpColor = RowColorAt(ctx, classPower, rows.color, 360, -10)
    cpBg = RowColorAt(ctx, classPower, rows.background, 360, -46)
    ResetAt(classPower, rows.resetColor, 360, -86, 110, function() if cpColor then cpColor:SetRGB(rows.color.get()) end end)
    bgControls = { cpBg, ResetAt(classPower, rows.resetBackground, 480, -86, 110,
        function() if cpBg then cpBg:SetRGB(rows.background.get()) end end) }
    slotMode = ValueDropdownAt(ctx, classPower, mode.label, 12, -92, mode.values, 230, mode.get, mode.set, Meta(mode.path))
    fullToggle = ValueSwitchAt(ctx, classPower, switch.label, 360, -116, 150, switch.get, { write = switch.write }, Meta(switch.path))
    fullColor = RowColorAt(ctx, classPower, rows.full, 540, -116, 36, 44)
    for i, row in ipairs(rows.slots) do
        slotControls[i] = RowColorAt(ctx, classPower, row, 12 + ((i - 1) % 4) * 160, -154 - floor((i - 1) / 4) * 38, 24, 44)
    end
    slotReset = ResetAt(classPower, rows.resetSlots, 12, -284, 120)
    fullReset = ResetAt(classPower, rows.resetFull, 142, -284, 110)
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
    fullEnabled = function()
        local token = M.colorsCPToken or "COMBO_POINTS"
        return CP.ClassPowerUsesSlotColors(token) and ClassPowerFullColorEnabled(token)
    end,
    full = function() return GetClassPowerFullRGB(M.colorsCPToken or "COMBO_POINTS") end,
}
CP.BuildPowerAndClassPowerColors = BuildPowerAndClassPowerColors
