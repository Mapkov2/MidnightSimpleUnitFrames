local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The aura bar rows of the Buffs and Debuffs parts, of a unit and of a group (7.0: Pages/MSUF_Menu2_AuraControls.lua
-- BuildAuraBarWorkspace builds the rows from a lane adapter; Pages/MSUF_Menu2_Auras_Layout.lua has the unit's,
-- Pages/MSUF_Menu2_GroupAuras.lua the group's). A unit's rows read and write inside the aura view the editor part names
-- (M.UnitEditorAuraRows.Invoker): reads go through a profile snapshot, a write runs the lane model's writer and releases
-- the snapshot. A group's rows run in their group (Specs.Resolve). One table row per control, for both lanes of both, with
-- the page's own read, write, gate and control id. tools/tests/menu_editor_spec_equiv.lua holds each to the page's control.
local VTP = M.ValueTextPairs
local FILL_DIRECTIONS = VTP "RIGHT=Left to Right|LEFT=Right to Left|UP=Bottom to Top|DOWN=Top to Bottom"
local FILL_COLORS = VTP "SHARED=Shared|CUSTOM=Custom|AUTO=By Aura Type|DARK=Dark by Aura Type"
local GROWTH = VTP "DEFAULT=Default|DOWN=Down|UP=Up|RIGHT=Right|LEFT=Left"
local ICON_POSITIONS = VTP "NONE=None|LEFT=Left (inside)|RIGHT=Right (inside)|OUTSIDE_LEFT=Left (outside)|OUTSIDE_RIGHT=Right (outside)"
local OUTLINE_COLORS = VTP "DEFAULT=Default|CUSTOM=Custom|AUTO=By Aura Type"
local NOTE = "Uses the selected aura lane model's compatibility and layout writer."
-- The page's help tooltip (AuraControls.AddTooltip options): the Buffs lane explains Combine, the Debuffs lane its Growth row.
local COMBINED_HELP = "Enable bars for both types to show Buffs first and Debuffs next, using the Buff anchor and growth direction."

local function NumberChoices(low, high, step, suffix)
    local values = {}
    for value = low, high, step do values[#values + 1] = { value = value, text = tostring(value) .. suffix, translate = false } end
    return values
end
local function OutlineStyles()
    local items = MSUF.BorderStyles.List()
    table.insert(items, 1, { value = "", text = "None" })
    return items
end

-- token, label, widget kind, saved field, style row, values, then the rule that enables the row (given the lane state).
local ROWS = {
    { "show-as-bars", "Show as Bars", "toggle", "showAuraBars", false },
    { "aura-bar-fill", "Fill direction", "dropdown", "auraBarFill", false, values = FILL_DIRECTIONS, on = "bars" },
    { "bar-growth", "Growth direction", "dropdown", "growth", true, values = GROWTH, on = "growth", helpLane = "debuff" },
    { "combine-debuff-bars", "Combine Buff and Debuff Bars", "toggle", "combineDebuffs", true, on = "bars", lane = "buff",
        helpLane = "buff" },
    { "icon-position", "Bar icon position", "dropdown", "iconPlacement", true, values = ICON_POSITIONS, on = "bars" },
    { "icon-size", "Bar icon size", "dropdown", "iconSize", true, values = NumberChoices(50, 100, 10, "%"), on = "icon" },
    { "icon-spacing", "Bar icon spacing", "dropdown", "iconGap", true, values = NumberChoices(0, 12, 1, ""), on = "icon" },
    { "bar-texture", "Aura bar texture", "dropdown", "texture", true, on = "bars",
        values = function() return M.StatusBarTextureItems("Default") end },
    { "outline-style", "Outline style", "dropdown", "outline", true, values = OutlineStyles, on = "bars" },
    { "outline-thickness", "Outline Thickness", "dropdown", "outlineThickness", true, values = NumberChoices(1, 4, 1, ""), on = "outlined" },
    { "fill-color-mode", "Fill Color Mode", "dropdown", "fillColorMode", true, values = FILL_COLORS, on = "bars" },
    { "fill-color", "Aura Bar Fill Color", "color", "fillColor", true, on = "fill" },
    { "outline-color-mode", "Outline Color Mode", "dropdown", "outlineColorMode", true, values = OUTLINE_COLORS, on = "outlined" },
    { "outline-color", "Outline Color", "color", "outlineColor", true, on = "outline" },
}

local function ReasonFor(def, adapter)
    if not def.on then return end
    local W, read = M.Widgets, MSUF.AuraConfig.ReadAuraBarStyle
    local function Shown() return not adapter.shown() end
    local bars = W.TurnOnReason("Show as Bars", function() return Shown() or adapter.get("showAuraBars") end)
    if def.on == "bars" then return bars end
    if def.on == "growth" then
        return W.ReasonChain(bars, W.TurnOffReason("Combine Buff and Debuff Bars",
            function() return Shown() or not adapter.get("showAuraBars") or not (adapter.followsBuff and adapter.followsBuff()) end))
    end
    if def.on == "fill" then
        return W.ReasonChain(bars, W.SetValueReason("Fill Color Mode", "Custom",
            function() return Shown() or not adapter.get("showAuraBars") or read(adapter.get("auraBarStyle"), "fillColorMode") == "CUSTOM" end))
    end
    if def.on == "icon" then
        return W.ReasonChain(bars, W.SetValueReason("Bar icon position", "Not None",
            function() return Shown() or not adapter.get("showAuraBars") or read(adapter.get("auraBarStyle"), "iconPlacement") ~= "NONE" end))
    end
    local style = W.SetValueReason("Outline style", "Not None",
        function() return Shown() or not adapter.get("showAuraBars") or read(adapter.get("auraBarStyle"), "outline") ~= "" end)
    if def.on == "outlined" then return W.ReasonChain(bars, style) end
    return W.ReasonChain(bars, style, W.SetValueReason("Outline Color Mode", "Custom",
        function() return Shown() or not adapter.get("showAuraBars") or read(adapter.get("auraBarStyle"), "outlineColorMode") == "CUSTOM" end))
end

-- One row of a lane: the unit editor's, keyed by its aura view, or (group) the group editor's, keyed by its whole control id.
local function Row(lane, def, group)
    if def.lane and def.lane ~= lane then return end
    local token, label, kind, field, isStyle = def[1], def[2], def[3], def[4], def[5]
    local key = (group and "menu2.gf_auras.auras.group-workspace.lane.%s.%s.%s" or "auras.unit-workspace.lane.%s.%s.%s\031%s_bars")
        :format(lane, isStyle and "bars" or "layout", token, lane)
    Specs.AddRow(key, function(env)
        local unit, ctx, setting, C, A = env.unit, env.ctx, env.setting, M.AuraControls, MSUF.AuraConfig
        -- The lane adapter of the scope's page. Search finds the row by the view the editor part selects (the page sets this
        -- while it builds a view).
        local adapter
        if group then
            C.ConfigureSearchView(ctx, setting.prepareKind, setting.prepareValue)
            adapter = M.GroupPage.AuraBarAdapter(unit:sub(4), lane)
        else
            ctx._auraSearchKind, ctx._auraSearchValue = setting.prepareKind, setting.prepareValue
            adapter = M.AurasParts.UnitBarAdapter(ctx, unit, lane)
        end
        local path = adapter.path .. ".bars." .. token
        local identity = isStyle and path or (adapter.path .. ".layout." .. token)
        local settingKey = isStyle and "auraBarStyle" or field
        local meta = C.AuraControlMetaAtVisiblePath(ctx, identity, path, nil, adapter.contract(settingKey, field))
        meta.id, meta.kind, meta.label = field, kind, label
        local values = type(def.values) == "function" and def.values() or def.values
        meta.values = values
        local write = adapter.write(settingKey, meta.setting)
        if kind == "color" then
            meta.get = function() return A.ReadAuraBarColor(adapter.get(settingKey), field) end
            write.convert = function(r, g, b) return A.CopyAuraBarStyle(adapter.get(settingKey), field, { r, g, b }) end
        elseif isStyle then
            meta.default = A.ReadAuraBarStyle(nil, field)
            meta.get = function() return A.ReadAuraBarStyle(adapter.get(settingKey), field) end
            local accept = write.accept
            write.accept = function(value) return (not accept or accept()) and meta.get() ~= value end
            write.convert = function(value) return A.CopyAuraBarStyle(adapter.get(settingKey), field, value) end
        else
            meta.default = field == "auraBarFill" and "RIGHT" or false
            meta.get = function() return adapter.get(field) end
        end
        meta.write = write
        local tip = def.helpLane == lane and Specs.Tip(label, COMBINED_HELP, Specs.TipOpts.aura) or nil
        local decl = { kind = kind, row = { kind, field, meta.default, { label, values }, tip = tip }, values = values,
            paletteField = kind == "color" and identity or nil,
            state = kind == "color" and adapter.colorState or nil,
            reason = ReasonFor(def, adapter),
            spec = function()
                return { id = meta.controlId, kind = kind, labelKey = label, scope = adapter.scope, applyDomain = "auras",
                    meta = meta, nativeMetadata = { meta }, setting = meta.setting, settingPath = meta.settingKey,
                    get = meta.get, write = write, customSetReason = NOTE }
            end,
            enabled = function()
                local style = adapter.get("auraBarStyle")
                local read = A.ReadAuraBarStyle
                if not adapter.shown() then return false end
                if token == "show-as-bars" then return true end
                if not adapter.get("showAuraBars") then return false end
                if def.on == "fill" then return read(style, "fillColorMode") == "CUSTOM" end
                if def.on == "growth" then return not (adapter.followsBuff and adapter.followsBuff()) end
                if def.on == "icon" then return read(style, "iconPlacement") ~= "NONE" end
                if def.on == "outlined" then return read(style, "outline") ~= "" end
                if def.on == "outline" then
                    return read(style, "outline") ~= "" and read(style, "outlineColorMode") == "CUSTOM"
                end
                return true
            end }
        if not group then
            local Invoker = M.UnitEditorAuraRows.Invoker
            decl.invoke, decl.invokeWrite = Invoker(setting, nil, "read"), Invoker(setting, nil, "write")
        end
        return decl
    end)
end

for _, lane in ipairs({ "buff", "debuff" }) do
    for _, def in ipairs(ROWS) do
        Row(lane, def)
        Row(lane, def, true)
    end
end
