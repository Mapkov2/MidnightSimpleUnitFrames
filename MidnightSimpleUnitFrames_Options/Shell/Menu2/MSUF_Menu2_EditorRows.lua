local _, MSUF = ...
local M = MSUF.MSUF2
local W, Schema = M.Widgets, M.ControlSchema
local Rows = {}
M.EditorRows = Rows

local function Toggle(parent, label, old, width)
    if old._msuf2SwitchTrack or old._msuf2SwitchKnob then
        local x, y = W.NextRow(parent, 32)
        return W.SwitchAt(parent, label, x, y, width)
    end
    return W.Toggle(parent, label)
end

local function Slider(parent, label, old, width)
    local low, high = old:GetMinMaxValues()
    local row = W.Slider(parent, label, low, high, old._msuf2Step or old:GetValueStep(), width)
    if old._msuf2ValueFormatter then row:SetValueFormatter(old._msuf2ValueFormatter) end
    if old._msuf2ValueParser then row:SetValueParser(old._msuf2ValueParser) end
    return row
end

local factories = {
    toggle = Toggle,
    slider = Slider,
    dropdown = function(parent, label, old, width, invoke, isActive)
        local values = old.values
        if invoke and type(values) == "function" then
            local nativeValues = values
            values = function(...)
                if isActive() then return invoke(nativeValues, ...) end
            end
        end
        return W.Dropdown(parent, label, values, width, { searchable = old._msuf2DropdownSearchable })
    end,
    segment = function(parent, label, old, width)
        -- In the clipped inspector a separate selection surface can cover the caption.
        return W.Segment(parent, label, old.values, width, {
            compact = old._msuf2CompactTabs, wrap = old._msuf2WrapTabs, staticSelection = true,
        })
    end,
    textinput = function(parent, label, _, width) return W.TextInput(parent, label, width) end,
    color = W.Color,
}
local binders = { toggle = M.BindToggle, slider = M.BindSlider, dropdown = M.BindDropdown,
    segment = M.BindSegment, color = M.BindColor }
local function IsEnabled(widget)
    return widget._msuf2AppliedEnabled ~= false and (not widget.IsEnabled or widget:IsEnabled())
end
-- Resolve native sources on the first click. The picker can outlive a page,
-- slot or profile change, so its setters check their original scope again.
local function PaletteTarget(ui, part, setting)
    local scope, db, page = ui.scope, MSUF_DB, M.activeKey
    local old, invoke, entry, valid = ui.mod.adapter.PaletteSource(setting, scope)
    if not old then return end
    local slot = setting.control == "menu2.gf_indicators.group.corner.editor.color" and (M.gfCornerSlotSelection or "TL")
    local function Call(fn, ...)
        if invoke then return invoke(fn, ...) end
        return fn(...)
    end
    local options = old._msuf2ContextColorOptions
    local source = options and options.getTargets and Call(options.getTargets)
    source = source and #source == 1 and source[1] or nil
    if source and (not source.getRGB or not source.setRGB) then source = nil end
    local binding = old._msuf2CommandAction
    if not source and (not binding or binding.kind ~= "color") then return end
    local function Enabled()
        if MSUF_DB ~= db or ui.scope ~= scope or M.activeKey ~= page or ui.inspectedKey ~= part.key
            or M.IsConfigCombatLocked() or (slot and (M.gfCornerSlotSelection or "TL") ~= slot) then return false end
        if valid then
            if not valid() then return false end
        elseif M.cache[setting.page] ~= entry or entry._msuf2Invalidated then return false end
        if old._msuf2RefreshEditorGate then Call(old._msuf2RefreshEditorGate) end
        if setting.ownerFlag and not M.UnitEditorOverrides.CanEdit(scope, setting) then return false end
        local gate = old._msuf2ControlSchema.gate
        return IsEnabled(old) and (not gate or Call(gate)) and (not source or not source.isEnabled or Call(source.isEnabled))
    end
    if not Enabled() then return end
    local function Get() return Call(source and source.getRGB or binding.get) end
    local _, _, _, alpha = Get()
    local target = { label = source and source.label or old._msuf2ColorLabel or setting.label, getRGB = Get,
        hasOpacity = type(alpha) == "number" or source and source.hasOpacity, isEnabled = Enabled }
    function target.getOpacity()
        if source and source.getOpacity then return Call(source.getOpacity) end
        return select(4, Get())
    end
    function target.setRGB(r, g, b, a)
        if not Enabled() then return end
        if a == nil and target.hasOpacity then a = target.getOpacity() end
        Call(source and source.setRGB or binding.set, r, g, b, a)
        if ui.sharedSample then ui.sharedSample:RequestRefresh() end
        if ui.prioritySample and ui.prioritySample:IsVisible() then ui.prioritySample:Refresh() end
    end
    if source and source.captureState and source.restoreState then
        target.captureState = function() return Call(source.captureState) end
        target.restoreState = function(state) if Enabled() then Call(source.restoreState, state) end end
    elseif old._msuf2CaptureColorState and old._msuf2RestoreColorState then
        target.captureState = function() return Call(old._msuf2CaptureColorState, old) end
        target.restoreState = function(state) if Enabled() then Call(old._msuf2RestoreColorState, old, state) end end
    end
    return target
end
function Rows.PartPalette(ui, part, settings)
    local adapter = ui.mod.adapter
    if not adapter.PaletteSource then return end
    local colors = {}
    for _, setting in ipairs(settings or part.settings or {}) do
        if setting.color and (not adapter.IsAvailable or adapter.IsAvailable(setting, ui.scope)) then
            colors[#colors + 1] = setting
        end
    end
    if #colors == 0 then return end
    local scope = ui.scope
    return { label = "Colors", header = true, palette = true, click = function(button)
        if ui.scope ~= scope or ui.inspectedKey ~= part.key or M.IsConfigCombatLocked() then return end
        local targets, seen = {}, {}
        for _, row in ipairs(colors) do
            if not seen[row.savedKey] then
                local target = PaletteTarget(ui, part, row)
                if target then
                    seen[row.savedKey] = true
                    targets[#targets + 1] = target
                end
            end
        end
        if #targets == 0 then return ui:Reveal(scope, part.key, colors[1]) end
        return W.OpenContextColors(button, { title = part.label or part.key, maxTargets = #targets,
            historySource = "editor:colors:" .. scope .. ":" .. part.key }, targets)
    end }
end
function Rows.CanBuild(old)
    if not old then return false end
    local spec, binding = old._msuf2ControlSchema, old._msuf2CommandAction
    return spec and spec.setting and (old._msuf2BuildEditorRow or binding and factories[binding.kind]
        and binding.get and binding.set) ~= nil
end
local function FromLegacy(parent, ctx, old, width, isActive, invoke, canWrite)
    assert(isActive and isActive(), "editor row requires its active native scope")
    if old._msuf2BuildEditorRow then return old._msuf2BuildEditorRow(ctx, parent, width, isActive, invoke, canWrite) end
    local spec = assert(old._msuf2ControlSchema, "native control has no schema")
    local binding = assert(old._msuf2CommandAction, "native control requires its composite factory")
    local factory = assert(factories[binding.kind], "native control requires its composite factory")
    local caption = old._msuf2Title or old._msuf2Label
    local label = spec.labelKey or caption and caption._msuf2SearchText or old._msuf2SearchTitle or ""
    local widget = factory(parent, label, old, width, invoke, isActive)
    local title = widget._msuf2Title or widget._msuf2Label
    if title and caption and caption:GetText() then M.Theme.SetTranslatedText(title, caption:GetText()) end
    widget._msuf2EditorHistoryWidget = old
    local function Get()
        if not isActive() then return nil end
        if invoke then return invoke(binding.get) end
        return binding.get()
    end
    local function Enabled()
        if not isActive() or canWrite and not canWrite() then return false end
        if ctx.refreshNativeGate then ctx.refreshNativeGate() end
        if old._msuf2EditorEnabled and invoke then
            if W.HasDisableGate(old) or not invoke(old._msuf2EditorEnabled) then return false end
        elseif not IsEnabled(old) then return false end
        if not spec.gate then return true end
        if invoke then return invoke(spec.gate) end
        return spec.gate()
    end
    if ctx.prepareFilterHistory then
        function ctx.prepareNativeHistory()
            if Enabled() and not M.IsConfigCombatLocked() then ctx.prepareFilterHistory() end
        end
    end
    local function Set(...)
        if not Enabled() then return end
        if ctx.afterNativeWrite then
            if invoke then invoke(binding.set, ...) else binding.set(...) end
            return ctx.afterNativeWrite()
        end
        if invoke then return invoke(binding.set, ...) end
        return binding.set(...)
    end
    if binding.kind == "textinput" then
        M.BindTextInput(ctx, widget, Get, Set, old._msuf2CommitOnBlur, binding.bindingOptions)
    else
        binders[binding.kind](ctx, widget, Get, Set, binding.bindingOptions)
    end
    if binding.kind == "color" and old._msuf2CaptureColorState and old._msuf2RestoreColorState then
        local contextKey
        local function NativeColor(fn, ...)
            if invoke then return invoke(fn, old, ...) end
            return fn(old, ...)
        end
        widget._msuf2CaptureColorState = function()
            if old._msuf2ColorContextKey then contextKey = NativeColor(old._msuf2ColorContextKey) end
            return NativeColor(old._msuf2CaptureColorState)
        end
        widget._msuf2RestoreColorState = function(self, state)
            if isActive() then
                NativeColor(old._msuf2RestoreColorState, state)
                self:SetRGB(Get())
            end
        end
        if old._msuf2ColorContextKey then
            local change = widget._msuf2OnColorChanged
            widget:SetOnColorChanged(function(...)
                if not contextKey or contextKey == NativeColor(old._msuf2ColorContextKey) then change(...) end
            end)
        end
    end
    if binding.kind == "dropdown" and old._msuf2OnOptionSelected then
        widget:SetOnOptionSelected(function(value)
            if not Enabled() or M.IsConfigCombatLocked() then return end
            if invoke then return invoke(old._msuf2OnOptionSelected, value) end
            return old._msuf2OnOptionSelected(value)
        end)
    end
    local declaration = {}
    for key, value in pairs(spec) do declaration[key] = value end
    if declaration.owner == old then declaration.owner = widget end
    widget._msuf2ControlSchema = declaration
    local function RefreshGate()
        W.SetControlEnabled(widget, Enabled())
    end
    RefreshGate()
    M.TrackRefresh(ctx, RefreshGate)
    return widget
end

local hasRows
function Rows.Owns(widget)
    if not hasRows then return false end
    local parent = widget
    while parent do
        if parent._msuf2EditorRow then return true end
        parent = parent.GetParent and parent:GetParent()
    end
    return false
end

-- The shell supplies the native declaration or the owning factory of a composite.
-- A retained binding uses the legacy read/write closures with a fresh native widget.
function Rows.BuildRow(parent, setting)
    local ctx = assert(setting.context, "editor row requires its native context")
    local width = setting.width or 280
    local row = CreateFrame("Frame", nil, parent)
    row._msuf2EditorRow, hasRows = true, true
    row._msuf2Width, row._msuf2ContentX, row._msuf2CursorY = width + 14, 0, 0
    row:SetSize(width, setting.height or 48)
    local widget
    if setting.build then
        widget = setting.build(ctx, row)
    else
        local old = assert(setting.widget, "editor row requires its native control")
        widget = FromLegacy(row, ctx, old, width, setting.isActive, setting.invoke, setting.canWrite)
    end
    local spec = assert(widget._msuf2ControlSchema, "editor row requires a setting declaration")
    return Schema.SetSetting(widget, assert(spec.setting, "editor row must declare a saved setting")), row
end
