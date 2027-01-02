local _, MSUF = ...
local M = MSUF.MSUF2
local W, Schema = M.Widgets, M.ControlSchema
-- A single-line row's height, and a field's: a button as wide as its row is that tall and stands in the middle of the row's line.
local SINGLE, FIELD = M.Theme.editorRow.single, M.Theme.controlHeights.input
local BUTTON_TOP = (FIELD - SINGLE) / 2

-- The editor row of a setting (MSUF_Menu2_EditorSpecs.lua): one control, created once with the editor's widget factory
-- and bound with Schema.Bind from the spec's own Schema row. The spec resolves to
--   { kind, row, group, enabled, dependents, follows, alwaysOn, frame, switch, values, compact, wrap, searchable, beforeBind, afterBind,
--     invoke, onOptionSelected, action, painter, open, build, reason, tip, history }
-- kind is a value control (toggle, slider, segment, dropdown, textinput, color), a button (action, or painter for a
-- context-color shortcut), a tool (open) or a custom composite (build); row is the Schema row the 7.0 page passes to Schema.Build (without its
-- position); group = true marks a row the group page binds with Schema.GroupBinding (Schema.GroupSpec finds the group when it
-- reads or writes). invoke(fn, ...) is the scope the page sets while it reads or writes the row (aura view, bars scope; a group
-- page row gets its group's from Specs.Resolve).
-- frame: the frame a sibling page's row waits for, which is not the editor's own; its cover leads to that frame's switch.
-- history: the button records a whole-profile undo step after its click, as the page's { history = true } button does, named
-- by historyLabel when the page's button text (a glyph) differs from the editor row's label.
local SpecRows = {}
M.EditorSpecRows = SpecRows
local SCOPE_LOCK = "Use custom settings for this scope"
local LAYER_TIP = "Higher numbers draw on top."

-- What the editor factories read from a page control: range, step, choices and the switch look.
local function Traits(decl)
    local args = decl.row[4]
    local traits = { values = decl.values or args[2], _msuf2SwitchTrack = decl.switch, _msuf2CompactTabs = decl.compact,
        _msuf2WrapTabs = decl.wrap, _msuf2DropdownSearchable = decl.searchable }
    if decl.kind == "slider" then
        traits._msuf2Step = args[4]
        function traits.GetMinMaxValues() return args[2], args[3] end
    end
    return traits
end

-- A value control: the editor factory's widget, bound by Schema.Bind with the editor's guards around the
-- page row's own read and write (Active scope, Enabled, the row's refresh after a write). face: a tile layout's
-- factory (MSUF_Menu2_EditorTiles.lua) that draws the same control as a tile, or nil where it keeps the row's own.
local function BindLabel(ctx, control, spec, decl)
    local read, write = spec.wrapAccess(decl.readLabel, decl.writeLabel)
    local function Get() return MSUF.UFText.CleanLabel(read()) end
    local function Set(value)
        if control.value == "CUSTOMTEXT" then write(MSUF.UFText.CleanLabel(value)) end
    end
    control._msuf2SlotEditor = function(button, value)
        local visible = value == "CUSTOMTEXT"
        local edit = button._msuf2CustomText
        if visible and not edit then
            edit = W.InlineSlotText(button)
            button._msuf2CustomText = edit
            M.BindTextInput(ctx, edit, Get, Set, true)
        end
        if edit then
            if visible and not edit:HasFocus() then edit:SetText(Get()) end
            edit:EnableMouse(button._msuf2AppliedEnabled ~= false)
            edit:SetShown(visible)
            button._msuf2Label:SetShown(not visible)
        end
    end
end

local function ValueRow(parent, decl, ctx, width, Active, Enabled, after, face)
    local Specs = M.EditorSpecs
    -- A switch is a single-line row; the other rows hold a title above their field (Theme.editorRow).
    local height = decl.kind == "toggle" and SINGLE or nil
    return M.EditorRows.BuildRow(parent, { context = ctx, width = width, height = height, build = function(_, row)
        local label, traits = decl.row[4][1], Traits(decl)
        local control = face and face(row, decl.kind, label, traits, width, decl.invoke, Active)
            or M.EditorRows.factories[decl.kind](row, label, traits, width, decl.invoke, Active)
        if decl.beforeBind then decl.beforeBind(control) end
        local spec = Specs.Declaration(ctx, decl)
        -- The scope the declaration's own resolvers answer in, for a control part that asks after the row was built (the layer shortcut).
        spec.invoke = decl.invoke
        -- The context (a corner slot) the open picker was opened for: it edits that one, as a palette's target does.
        local opened
        -- follows: the one value a row's dependents show (the background color's mode); they repaint when it changes, not on every
        -- drag tick.
        local follows = decl.follows
        local function After(before)
            if after and not (follows and follows() == before) then return after() end
        end
        function spec.wrapAccess(get, set)
            -- An inactive read still returns one value: the bindings pass it straight to tonumber().
            return function(...) if Active() then return Specs.Run(decl, get, ...) end return nil end,
                function(...)
                    if not Enabled() then return end
                    if opened ~= nil and decl.contextKey() ~= opened and W.IsColorContextPickerOpen() then return end
                    if not after and not row.RefreshDefaultNote then return Specs.RunWrite(decl, set, ...) end
                    local before = follows and follows()
                    Specs.RunWrite(decl, set, ...)
                    if row.RefreshDefaultNote then row.RefreshDefaultNote() end
                    return After(before)
                end
        end
        if decl.readLabel then BindLabel(ctx, control, spec, decl) end
        Schema.Bind(ctx, control, spec)
        if decl.afterBind then decl.afterBind(control, Enabled, after) end
        -- The picker's cancel puts a swatch with companion state (a mode, an enable switch) back through its provider.
        if decl.state then
            -- The picker captures its owners' state as it opens.
            control._msuf2CaptureColorState = function()
                opened = decl.contextKey and decl.contextKey() or nil
                return Specs.CaptureColor(decl)
            end
            control._msuf2RestoreColorState = function(self, captured)
                if not Active() then return end
                local before = follows and follows()
                Specs.RestoreColor(decl, captured)
                self:SetRGB(self._msuf2CommandAction.get())
                if row.NotifyStyleEdit then row.NotifyStyleEdit() end
                -- A cancel puts the companion state back (Class color after a Custom tint): its dependents show it.
                After(before)
            end
        end
        -- A dropdown row that acts on a pick of the current value too (the page's SetOnOptionSelected).
        if decl.onOptionSelected then
            control:SetOnOptionSelected(function(value)
                if Enabled() and not M.IsConfigCombatLocked() then return Specs.RunWrite(decl, decl.onOptionSelected, value) end
            end)
        end
        M.TrackRefresh(ctx, function() W.SetControlEnabled(control, Enabled()) end)
        return control
    end })
end

-- A button row: a theme button whose click runs spec.action behind the editor guards. Its declaration is the
-- schema entry the page's button carries (id, saved key, write contract), so search and parity see the same row.
-- A painter row (spec.painter, the options the page hands W.AttachContextColorShortcut) is the page's color shortcut: the
-- click opens the painter, and the functions of its targets run behind the same guards inside the row's scope.
local function ButtonRow(parent, setting, decl, ctx, width, Active, Enabled, sample, after)
    local Specs, painter = M.EditorSpecs, decl.painter
    local holder = CreateFrame("Frame", nil, parent)
    if M.EditorRows and M.EditorRows.MarkRow then M.EditorRows.MarkRow(holder, parent) else holder._msuf2EditorRow = true end
    holder:SetSize(width, SINGLE)
    -- The button hangs from the row's top, so a reason link under it leaves it in place.
    local button = M.Theme.Button(holder, M.Tr(setting.label), width, FIELD, { history = decl.history })
    button._msuf2HistoryLabel = decl.historyLabel
    button:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, BUTTON_TOP)
    if painter then M.UnitEditorRows.StylePainterButton(holder, button, setting.label, painter) end
    local declaration = Specs.Declaration(ctx, decl)
    declaration.owner = button
    local function Allowed() return Active() and not M.IsConfigCombatLocked() and Enabled() end
    local function Guard(fn, writes, restore)
        return function(...)
            if restore then
                if M.IsConfigCombatLocked() then return end
            elseif not Allowed() then
                return
            end
            if writes and sample then sample() end
            if not writes then return Specs.Run(decl, fn, ...) end
            local result = Specs.RunWrite(decl, fn, ...)
            if holder.NotifyStyleEdit then holder.NotifyStyleEdit() end
            return result
        end
    end
    function declaration.action(_, mouse)
        if not Allowed() then return end
        if painter then return M.UnitEditorRows.OpenPainter(holder, painter, Guard) end
        if sample then sample() end
        local result = Specs.RunWrite(decl, decl.action, mouse or "LeftButton")
        if (decl.selected or decl.dependents) and after then after() end
        return result
    end
    Schema.Custom(button, declaration)
    if declaration.setting then Schema.SetSetting(button, declaration.setting) end
    if painter and M.AttachEditorOutlineGear then M.AttachEditorOutlineGear(button, "painter") end
    button:SetScript("OnClick", declaration.action)
    M.TrackRefresh(ctx, function()
        W.SetControlEnabled(button, Enabled())
        if decl.selected and Active() then button:SetActive(Specs.Run(decl, decl.selected)) end
    end)
    return button, holder
end

-- A tool row opens a tool, not a saved value: the click calls M.EditorPilot.OpenTool, which asks the spec.
local function ToolRow(parent, setting, ui, width)
    return M.EditorPilot.ToolRow(parent, setting, width, ui)
end

-- The visibility rules have one gate (the frame) and one hit target per line. Their labels and checks share that
-- target. The writer and its companion fields come from the same spec as reset and search.
local function RefreshCondition(button)
    local ui = button.ui
    if ui.scope ~= button.scope then return end
    button:SetChecked(button._msuf2CommandAction.get())
    local enabled = M.EditorSpecs.FrameOn(button.scope, ui)
    if button._msuf2DesiredEnabled ~= enabled then
        W.SetControlEnabled(button, enabled)
        if not enabled then W.SetControlDisabledReason(button, M.EditorSpecs.FrameReason(button.scope))
        elseif button._msuf2DisabledReason then W.SetControlDisabledReason(button, nil) end
        M.UnitEditorRows.FrameCover(button, button, ui, not enabled, false, button.scope)
    end
    button.editorControlRevision = ui.controlRevision
end
local function Condition(parent, setting, ui, width, ctx, scope, decl)
    local button = CreateFrame("CheckButton", nil, parent)
    M.EditorRows.MarkRow(button, parent)
    button:SetSize(width, SINGLE)
    button:SetScript("OnMouseDown", M.Theme.CommitFocusedInput)
    button._msuf2ControlKind, button.ui, button.scope = "toggle", ui, scope
    local row = decl.row
    if button.SetNormalFontObject then button:SetNormalFontObject("GameFontHighlightSmall") end
    button:SetText(M.TranslateText(row[4][1]))
    local label = button.GetFontString and button:GetFontString()
    if label then
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", 36, 0)
        label:SetJustifyH("LEFT")
        label:SetWidth(width - 36)
        M.Theme.StyleFontString(label, M.Theme.colors.text, 1, "control", button)
    end
    button._msuf2Label = label or button
    local media = M.Theme.media
    button:SetNormalTexture(media.checkBoxEdge)
    button:SetCheckedTexture(media.checkTickMedium or media.checkTick)
    local edge, tick = button:GetNormalTexture(), button:GetCheckedTexture()
    if edge then
        edge:ClearAllPoints()
        edge:SetSize(23, 23)
        edge:SetPoint("LEFT", button, "LEFT", 2, 0)
        local color = M.Theme.colors.checkInactiveEdge or M.Theme.colors.muted
        edge:SetVertexColor(color[1], color[2], color[3], 1)
    end
    if tick then
        tick:ClearAllPoints()
        tick:SetSize(15, 15)
        tick:SetPoint("LEFT", button, "LEFT", 6, 0)
    end
    local spec = M.EditorSpecs.Declaration(ctx, decl)
    local get, set = Schema.Access(spec)
    button._msuf2ControlSchema = spec
    local function Set(value)
        if M.activeKey ~= ui.ctx.key or ui.scope ~= scope or not button:IsVisible() or not M.EditorSpecs.FrameOn(scope, ui) then return end
        set(value and true or false)
        if decl.dependents then ui:RefreshSelection()
        elseif setting.scalarReset and ui.RefreshPartReset then ui:RefreshPartReset() end
    end
    M.BindToggle(ctx, button, get, Set, row.meta)
    if row.tip then M.AddTooltip(button, unpack(row.tip)) end
    button.RefreshEditorRow = RefreshCondition
    button:SetScript("OnShow", RefreshCondition)
    RefreshCondition(button)
    return button, button
end

-- Only the private scene reads this record. A scalar choice copies its own section,
-- so an inherited texture can actually remove its override. Never call a row setter here.
local function ChoiceProfile(scope, root, key, setting, decl, value)
    local db = MSUF.UF.Config.GetDB()
    local group = scope:sub(1, 3) == "gf_"
    local source
    if scope == "gf_priority" then source = MSUF.GF.GetPriorityConf()
    elseif group then source = M.GroupPage.Conf(scope:sub(4))
    else source = db[root] end
    if not source then return end
    local conf = {}
    for field, stored in pairs(source) do conf[field] = stored end
    -- A scoped choice owns just this field even when the real frame inherits All frames.
    local owners = root == scope and (setting.fontField and "fontStyle" or setting.barField and "barStyle")
    if owners then
        local keys = { [key] = true }
        if type(conf[owners]) == "table" then setmetatable(keys, { __index = conf[owners] }) end
        conf[owners] = keys
    end
    local apply = decl.previewChoice or decl.row and decl.row.previewChoice
    if apply then
        if apply(conf, value, owners and conf[owners] or nil) == false then return end
    else
        conf[key] = value
    end
    if group then return conf end
    return setmetatable({ [root] = conf }, { __index = db })
end

local function BindChoice(widget, setting, scope, decl, ui, enabled)
    if not widget or widget._msuf2TileFace or not W.BindDropdownPreview then return end
    local root, key = (setting.savedKey or ""):match("^([%w_]+)%.([%w_]+)$")
    if not root or root ~= scope and root ~= "general" and root ~= "bars" then return end
    local group, shared = scope:sub(1, 3) == "gf_", scope == "all frames"
    if group and root ~= scope then return end
    if scope == "gf_priority" and not (decl.row and decl.row.previewChoice) then return end
    local active
    local function Paint(value)
        local box = active
        if value ~= nil and enabled() then
            if shared then box = ui.sharedSample
            elseif scope == "gf_priority" then box = ui.prioritySample
            elseif group then box = ui.groupBox
            else box = ui.unitBox end
        else
            value = nil
        end
        if not box then return end
        local draft
        if value ~= nil then draft = ChoiceProfile(scope, root, key, setting, decl, value) end
        active = draft and box or nil
        box._msuf2ChoiceProfile = draft
        if M.IsConfigCombatLocked() or not (box.host or box):IsVisible() then return end
        if shared or group then box:Refresh()
        else MSUF.UFPreview.Refresh(box, "EDITOR_CHOICE") end
    end
    if decl.kind == "segment" then
        widget._msuf2ChoicePaint = Paint
        widget = widget._msuf2DropdownFace
    end
    if widget then W.BindDropdownPreview(widget, Paint) end
end

function SpecRows.Build(parent, setting, ui, width, scope, resolve)
    local Rows, Specs = M.UnitEditorRows, M.EditorSpecs
    -- The tile builder names its face for the one row it builds (Rows.ScopedInvoker "editorRowFace").
    local face = M.editorRowFace
    local editorScope = ui.scope
    local editorPage = ui.ctx.key
    -- historyPlace: an undo step of this row names the frame the editor shows, as the inspector title does.
    local ctx = { key = setting.page, refreshers = {}, historyPlace = Specs.ScopeLabel(ui.mod, editorScope) }
    local unit = Specs.UnitOf(setting, scope)
    local decl = Specs.Resolve(resolve, { ctx = ctx, unit = unit, width = width, setting = setting, ui = ui, scope = scope })
    -- A frame page's row with an All frames counterpart: its mark and All frames button (UnitEditorOverrides.StyleActions).
    local counterpart = editorScope ~= "all frames" and M.FrameDefaultsOwn.Of(setting, scope)
    if decl.condition and not face and not setting.ownerFlag and not counterpart then
        return Condition(parent, setting, ui, width, ctx, scope, decl)
    end
    local building, holder = true
    local function Active()
        return building or (M.activeKey == editorPage and ui.scope == editorScope and holder and holder:IsVisible())
    end
    local canWrite = Rows.CanWrite(setting, scope)
    local function Enabled()
        if not Active() or canWrite and not canWrite() then return false end
        return Specs.Gate(decl, unit, ui)
    end
    -- All frames edits the record every frame shares: a write asks the shared sample to redraw.
    local sample = scope == "all frames" and function() if ui.sharedSample then ui.sharedSample:RequestRefresh() end end
    local after
    -- A group page row, or any row with dependents, repaints the list and inspector as the group editor does; a shared row
    -- (Bars, Fonts) in a group editor keeps the unit rule, so a slider tick repaints nothing it does not change.
    local afterWrite = ui.mod.adapter.AfterWrite
    if afterWrite and (decl.dependents or setting.page:find("^gf_")) then
        after = function() afterWrite(ui, setting) end
    elseif decl.dependents then
        after = function() ui:RefreshSelection() end
    elseif setting.scalarReset then
        after = function() if ui.RefreshPartReset then ui:RefreshPartReset() end end
    end
    if counterpart then
        local refresh = after
        after = function()
            if refresh then refresh() end
            if holder and holder.NotifyStyleEdit then holder.NotifyStyleEdit() end
        end
    end
    if sample then
        local refresh = after
        after = function() if refresh then refresh() end sample() end
    end
    if decl.back then
        local refresh = after
        after = function()
            if refresh then refresh() end
            if holder and holder.RefreshBack then holder.RefreshBack() end
        end
    end
    local widget
    if decl.kind == "tool" then
        widget, holder = ToolRow(parent, setting, ui, width)
        -- A tool writes nothing itself, but a turned-off frame leaves it as inert as every other row.
        M.TrackRefresh(ctx, function() W.SetControlEnabled(widget, decl.alwaysOn or Specs.FrameOn(unit, ui)) end)
    elseif decl.kind == "button" then
        widget, holder = ButtonRow(parent, setting, decl, ctx, width, Active, Enabled, sample, after)
    elseif decl.kind == "custom" then
        -- A composite control owns its widgets; the spec builds it with the page's own editor factory.
        widget, holder = M.EditorRows.BuildRow(parent, { context = ctx, width = width, build = function(_, row)
            return decl.build(ctx, row, width, Active, Enabled)
        end })
    else
        widget, holder = ValueRow(parent, decl, ctx, width, Active, Enabled, after, face)
    end
    if decl.kind == "dropdown" or decl.kind == "segment" then BindChoice(widget, setting, scope, decl, ui, Enabled) end
    -- decl.reason is the page's own W.SetControlDisabledReason function: hover tooltip and reason link. A row that is not
    -- alwaysOn is greyed by its frame gate while the frame is off, and the frame's reason speaks alone, as the 7.0 page gate
    -- registers it on every gated control.
    local own = decl.reason ~= true and decl.reason or nil
    local frameSpeaks = not decl.alwaysOn
    local reason
    if own or frameSpeaks or decl.enabled then
        -- A hover asks outside the row's scope: the page's own reason reads its scope state inside decl.invoke.
        reason = function(control, linkOnly)
            if frameSpeaks and not Specs.FrameOn(unit, ui) then return Specs.FrameReason(unit) end
            if own then
                -- The switch or value choice the reason names rides along (W.TurnOnReason / SetValueReason).
                local text, label, off, choice = Specs.Run(decl, own, control, linkOnly)
                -- The page words its scope lock "Use custom settings for this scope"; the hover names the editor's switch for it
                -- (the reason link asks for the switch only, so its words stay the page's).
                if text and label == SCOPE_LOCK and not linkOnly then text = M.UnitEditorOverrides.Locked(setting) end
                if text then return text, label, off, choice end
            end
            -- A row only its override switch greys says the same on its hover; the part switch has nothing to add.
            if setting.ownerFlag and not M.UnitEditorOverrides.CanEdit(scope, setting) then
                return not linkOnly and M.UnitEditorOverrides.Locked(setting) or nil
            end
            local text, label, off, choice = Rows.PartSwitchReason(ui, scope, setting)
            -- decl.value = { control label, value }: the row waits for that choice (hover and clickable inline link).
            if text or not decl.value then return text, label, off, choice end
            if setting.textSlot and setting.control:match("%.slot%.size$") then
                if Specs.Gate(decl, unit, ui) then return end
                return M.Tr("This position is empty. Choose what to display to enable font size."), decl.value[1], "value"
            end
            return W.SetValueReason(decl.value[1], decl.value[2], function() return Specs.Gate(decl, unit, ui) end)()
        end
    end
    if reason and widget then W.SetControlDisabledReason(widget, reason) end
    -- The row's help tooltip ({ title, body, opts }, Specs.Tip), as Schema.Build gives the 7.0 row; a tool row has no row.
    -- A layer slider (W.Slider gave it the layer overview button) without a tip of its own gets the one layer tip.
    local tip = decl.tip or decl.row and decl.row.tip
    if not tip and widget and widget._msuf2LayerShortcutButton then
        tip = Specs.Tip(setting.localizedLabel and setting.label or decl.row and decl.row[4][1] or setting.label, LAYER_TIP)
    end
    if widget and tip then M.AddTooltip(widget, unpack(tip)) end
    -- A tile's group carries its mark; a row whose face kept its own control (a media list) carries its own.
    if counterpart then
        M.UnitEditorOverrides.StyleActions(holder, widget, ui, setting, scope, Enabled, widget ~= nil and widget._msuf2TileFace == true)
    end
    if decl.back then M.UnitEditorOverrides.WireBack(holder, widget, decl.back, ctx, ui, setting, Enabled) end
    Rows.WireRefresh(holder, ctx, setting, scope, ui, Active, widget, reason and widget or nil, decl.invoke, not decl.alwaysOn and unit, decl.frame)
    building = false
    return widget, holder
end
