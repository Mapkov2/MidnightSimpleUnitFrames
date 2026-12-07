local _, MSUF = ...
local M = MSUF.MSUF2
local AdvancedPage = M.AdvancedPage
local BoolValue, NumValue, SetValue = AdvancedPage.BoolValue, AdvancedPage.NumValue, AdvancedPage.SetValue

-- AdvancedPage helper module.
-- Provides the binding adapters and layout primitives of the advanced option pages over the AdvancedPage base
-- (Model/MSUF_Menu2_Model_Advanced.lua). Keep page-specific controls in their domain files and common glue here.
local W = M.Widgets
local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
local function NativeInput(widget)
    -- Draft and transport editors install their native handlers after styling.
    -- Their declaration dispatches the current owner, including later handlers.
    Schema.Custom(widget, { id = "advanced.nativeInput", kind = widget._msuf2ControlKind or "textinput",
        scope = "profiles", applyDomain = "menuState", owner = widget,
        get = function()
            local command = widget._msuf2CommandAction
            if command and command.get then return command.get() end
            if widget._msuf2ControlKind == "dropdown" then return widget:GetValue() end
            if widget._msuf2ControlKind == "toggle" then return widget:GetChecked() end
            return widget:GetText()
        end,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set = function(value)
            local command = widget._msuf2CommandAction
            if command and command.set then return command.set(value) end
            if widget._msuf2OnValueChanged then return widget._msuf2OnValueChanged(value) end
            if widget._msuf2ControlKind == "toggle" then
                if (widget:GetChecked() and true or false) ~= (value and true or false) then
                    return widget:Click()
                end
                return
            end
            widget:SetText(value)
        end,
    })
end
local function Row(ctx, parent, row)
    local widget = Schema.Build(ctx, parent, { row }, ROW_OPTIONS)[row[2]]
    if widget._msuf2ControlSchema then
        widget._msuf2ControlSchema.id = row.meta and row.meta.controlId or row[2]
    end
    if row.bind and row.bind ~= NativeInput and widget._msuf2RuntimeControlRecord then
        Schema.Owned(widget, row.scope or widget._msuf2RuntimeControlRecord.pageKey or (ctx and ctx.key) or "shared",
            row.domain or "menuState")
    elseif row[1] == "button" then
        Schema.Custom(widget, { id = row[2], kind = "button", labelKey = row[4][1],
            scope = row.scope or (ctx and ctx.key) or "shared", applyDomain = row.domain or "menuState",
            owner = widget, action = Schema.ButtonAction(widget) })
    end
    return widget
end
-- Every bound row declares through Schema.Bind: the row metadata names the stable ID and the setting key,
-- the get/set pair keeps the page's own writer and apply route.
local function BoundRow(ctx, parent, kind, key, default, args, metadata, get, set, writePolicy)
    if type(set) == "table" then writePolicy, set = set.write, nil end
    local id = type(metadata) == "table" and metadata.controlId
    assert(id, "advanced bound row needs a stable control ID: " .. tostring(key))
    return Row(ctx, parent, { kind, key, default, args, bind = function(widget)
        local spec = { id = id, kind = (kind == "slider" or kind == "dropdown") and kind or "toggle",
            labelKey = args[1], settingPath = metadata.settingKey, scope = ctx and ctx.key or "shared",
            applyDomain = "advanced", meta = metadata, get = get, set = set, write = writePolicy,
            customSetReason = set and "Runs the supplied business command or selection-dependent writer.",
            defaultSource = function() return default end }
        if kind == "slider" then spec.range, spec.roundStep = { args[2], args[3], args[4] }, true end
        Schema.Bind(ctx, widget, spec)
    end })
end
-- Getter/setter pair over one DB sub-table key, shared by the toggle and switch rows.
local function TableBool(getTable, key, default, apply)
    local write = { call = SetValue, source = getTable, args = { apply } } --[[schema setter: Advanced.TableBool]]
    return function() return BoolValue(getTable(), key, default) end, nil, write
end
local function BindTableSwitchAt(ctx, section, label, x, y, labelWidth, getTable, key, default, apply, metadata)
    return BoundRow(ctx, section, "switch", key, default, { label, x, y, labelWidth }, metadata,
        TableBool(getTable, key, default, apply))
end
local function BindTableSlider(ctx, section, label, minVal, maxVal, step, width, getTable, key, default, apply, metadata)
    local write = { call = SetValue, source = getTable, args = { apply } } --[[schema setter: Advanced.TableNumber]]
    return BoundRow(ctx, section, "slider", key, default, { label, minVal, maxVal, step, width or 300 }, metadata,
        function() return NumValue(getTable(), key, default) end, nil, write)
end
local function BindTableDropdown(ctx, section, label, values, width, getTable, key, default, apply, metadata)
    local write = { call = SetValue, source = getTable, fallback = default, args = { apply } } --[[schema setter: Advanced.TableChoice]]
    return BoundRow(ctx, section, "dropdown", key, default, { label, values, width or 220 }, metadata,
        function()
            local tbl = getTable()
            if tbl and tbl[key] ~= nil then return tbl[key] end
            return default
        end,
        nil, write)
end
local function BindValueDropdown(ctx, section, label, values, width, getValue, setValue, metadata)
    return BoundRow(ctx, section, "dropdown", metadata and metadata.controlId or label, nil,
        { label, values, width or 220 }, metadata, getValue, setValue)
end
local function MoveWidget(widget, parent, x, y)
    return W.MoveWidget(widget, parent, x, y)
end
local function LabelAt(parent, text, x, y, width, template, color)
    local widget = W.LabelAt(parent, text, x, y, width, template, color)
    local entry = parent._msuf2CollapsibleEntry
    local record = entry and entry.header._msuf2RuntimeControlRecord
    local owner = parent._msuf2ControlSchema
    return Schema.Custom(widget, { id = (record and record.controlId or owner and owner.id or "advanced.label")
        .. "." .. tostring(x) .. "." .. tostring(y), kind = "text", labelKey = text,
        scope = "shared", applyDomain = "presentation", owner = widget })
end
local function BindValueToggle(ctx, section, label, getValue, setValue, metadata)
    return BoundRow(ctx, section, "flowToggle", metadata and metadata.controlId or label, nil, { label }, metadata, getValue, setValue)
end
local function BindValueSwitchAt(ctx, section, label, x, y, labelWidth, getValue, setValue, metadata)
    return BoundRow(ctx, section, "switch", metadata and metadata.controlId or label, nil, { label, x, y, labelWidth }, metadata, getValue, setValue)
end
local function BindValueSlider(ctx, section, label, minVal, maxVal, step, width, getValue, setValue, metadata)
    return BoundRow(ctx, section, "slider", metadata and metadata.controlId or label, minVal,
        { label, minVal, maxVal, step, width or 160 }, metadata, getValue, setValue)
end
-- The *At variants take (ctx, section, label, x, y, ...) and place the row the bind function builds.
local function At(bind)
    return function(ctx, section, label, x, y, ...)
        return MoveWidget(bind(ctx, section, label, ...), section, x, y)
    end
end
local ValueToggleAt, SliderAt = At(BindValueToggle), At(BindTableSlider)
local ValueSliderAt, ValueDropdownAt = At(BindValueSlider), At(BindValueDropdown)
local SetControlEnabled = W.SetControlEnabled
M.Assign(AdvancedPage, {
    Row = Row, NativeInput = NativeInput, BindTableDropdown = BindTableDropdown, MoveWidget = MoveWidget, LabelAt = LabelAt,
    SwitchAt = BindTableSwitchAt, ValueToggleAt = ValueToggleAt, ValueSwitchAt = BindValueSwitchAt,
    SliderAt = SliderAt, ValueSliderAt = ValueSliderAt, ValueDropdownAt = ValueDropdownAt,
    SetControlEnabled = SetControlEnabled,
})
