local _, MSUF = ...
local M = MSUF.MSUF2
local W, Schema = M.Widgets, M.ControlSchema
local Row, Heights, Space = M.Theme.editorRow, M.Theme.controlHeights, M.Theme.spacing
-- A part's first select builds every one of its rows, so the row geometry is read from the tokens once: a single-line and a titled
-- row's height, where a row's content and its field start, the middle of a single line, how far a pill drops to stand in that
-- line, and the air of a color's name (the row's pad and spacing.xs, over and under it).
local SINGLE, TITLED, CONTENT_TOP, FIELD_TOP = Row.single, Row.titled, -Row.pad, Row.fieldTop
local MIDDLE, SWITCH_DROP, NAME_AIR = -Row.single / 2, (Row.line - Heights.switchTrack) / 2, 2 * (Row.pad + Space.xs)
local Rows = {}
M.EditorRows = Rows

local function Toggle(parent, label, old, width)
    if old._msuf2SwitchTrack or old._msuf2SwitchKnob then
        -- The pill stands in the middle of the row's line, so its label reads where a check box's does. SwitchAt takes 22 off
        -- the label width it is given: the label then ends with the row.
        local x, y = W.NextRow(parent, SINGLE)
        return W.SwitchAt(parent, label, x, y - SWITCH_DROP, width - 22)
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

-- A segment whose choices do not fit its row offers the same choices in a dropdown field. The segment
-- stays the bound control: a pick runs that choice's own click, so value, gate and history are unchanged.
local function FitSegment(segment)
    local tight = segment._msuf2TabNaturalWidth + 8 * (#segment.buttons - 1) > segment:GetWidth() + 0.5
    local face = segment._msuf2DropdownFace
    if tight and not face then
        local row = segment:GetParent()
        local cursor = row._msuf2CursorY
        face = W.Dropdown(row, "", segment.values, segment:GetWidth())
        row._msuf2CursorY = cursor
        face._msuf2Title:Hide()
        face:ClearAllPoints()
        face:SetPoint("TOPLEFT", segment, "TOPLEFT", 0, 0)
        face:SetPoint("TOPRIGHT", segment, "TOPRIGHT", 0, 0)
        face:SetOnValueChanged(function(value)
            for _, button in ipairs(segment.buttons) do
                if button._msuf2Value == value and button:IsEnabled() then button:GetScript("OnClick")(button, "LeftButton") end
            end
            face:SetValue(segment:GetValue())
        end)
        segment._msuf2DropdownFace = face
        if segment._msuf2ChoicePaint then W.BindDropdownPreview(face, segment._msuf2ChoicePaint) end
        W.SetControlEnabled(face, segment._msuf2AppliedEnabled ~= false)
    end
    if not face then return end
    for _, button in ipairs(segment.buttons) do button:SetShown(not tight) end
    face:SetShown(tight)
    if tight then face:SetValue(segment:GetValue()) end
end
local function Segment(parent, label, old, width)
    -- In the clipped inspector a separate selection surface can cover the caption.
    local segment = W.Segment(parent, label, old.values, width, {
        compact = old._msuf2CompactTabs, wrap = old._msuf2WrapTabs, staticSelection = true,
    })
    if old._msuf2WrapTabs then return segment end
    local SetValue, SetEnabled, Remeasure = segment.SetValue, segment.SetEnabled, segment._msuf2TabLayoutRefresh
    function segment:SetValue(value)
        SetValue(self, value)
        if self._msuf2DropdownFace then self._msuf2DropdownFace:SetValue(value) end
    end
    -- W.SetControlEnabled reaches the field through the bound segment.
    function segment:SetEnabled(enabled)
        if SetEnabled then SetEnabled(self, enabled) end
        if self._msuf2DropdownFace then W.SetControlEnabled(self._msuf2DropdownFace, enabled) end
    end
    M.Theme.TrackTabLayout(segment, function(self)
        Remeasure(self)
        FitSegment(self)
    end, true)
    segment:HookScript("OnShow", FitSegment)
    segment:HookScript("OnSizeChanged", FitSegment)
    FitSegment(segment)
    return segment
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
    segment = Segment,
    textinput = function(parent, label, _, width) return W.TextInput(parent, label, width) end,
    color = function(parent, label)
        local swatch = W.Color(parent, label)
        -- Label and swatch stand in the middle of the row's own line, on its left and right edge. They hang from the row's top,
        -- so a row that grows by a line under it (a reason link, the actions of a customized value) keeps them in place.
        swatch:ClearAllPoints()
        swatch:SetPoint("RIGHT", parent, "TOPRIGHT", 0, MIDDLE)
        local title = swatch._msuf2Title
        title:ClearAllPoints()
        title:SetPoint("LEFT", parent, "TOPLEFT", 0, MIDDLE)
        title:SetPoint("RIGHT", swatch, "LEFT", -Space.sm, 0)
        title:SetJustifyH("LEFT")
        local tall = title:GetStringHeight() + NAME_AIR
        if tall > SINGLE then
            -- A name of two lines: the row is as tall as the name needs.
            swatch:SetPoint("RIGHT", parent, "TOPRIGHT", 0, -tall / 2)
            title:SetPoint("LEFT", parent, "TOPLEFT", 0, -tall / 2)
        end
        parent:SetHeight(math.max(SINGLE, tall))
        return swatch
    end,
}
-- The spec row builder (MSUF_Menu2_EditorSpecRows.lua) creates its widgets from a trait table.
Rows.factories = factories
-- A color row gives the palette its read, write and gate straight from its spec. The picker can outlive a page, slot
-- or profile change, so its setters check their original scope and context (the corner slot) again. A row's access stays for
-- the session once the specs gave it (Specs.rowAccess), so every refresh asks only its gate again.
local colorAccess = setmetatable({}, { __mode = "k" })
-- Nearly all colors of a palette wait for the same frame: its switch is read once for a run of them (Rows.InPalette starts the
-- run; an open picker's isEnabled is a run of one), not once per color, and each color then asks only its own rule.
local frameAsked, frameOn
local function PaletteAccess(ui, setting)
    local Specs = M.EditorSpecs
    local scope, known = Specs.ScopeOf(ui, setting), colorAccess[setting]
    local access = known and known[scope]
    if not access then
        access = Specs.RowAccess(setting, scope)
        if not access or access.kind ~= "color" then return end
        if not known then known = {} colorAccess[setting] = known end
        known[scope] = access
    end
    if setting.ownerFlag and not M.UnitEditorOverrides.CanEdit(ui.scope, setting) then return end
    local decl, unit = access.decl, access.unit
    if not decl.alwaysOn then
        if frameAsked ~= unit then frameAsked, frameOn = unit, Specs.FrameOn(unit) end
        if not frameOn then return end
    end
    -- A custom bar color can be prepared before switching the lane to bars or its color mode to Custom.
    if decl.paletteField then return access end
    return Specs.Gate(decl, unit, nil, true) and access or nil
end
-- The colors a palette sets now, combat aside: the first editable row of each saved key, in order and by row (its spec access).
-- Detail colors stay behind their header dots even while waiting for a switch. If none are usable, the dots explain why.
function Rows.InPalette(ui, colors, dots)
    local rows, seen = {}, {}
    rows.dots = dots
    frameAsked = nil
    for _, row in ipairs(colors) do
        if dots then dots[row] = true end
        local access = PaletteAccess(ui, row)
        -- Fill and outline are separate fields of one style table. Their saved key alone cannot identify a color.
        local key = access and access.decl.paletteField or row.savedKey
        if access and not seen[key] then rows[#rows + 1], rows[row], seen[key] = row, access, true end
    end
    return rows
end
-- Keep the scope for the entire edit, including the repaint after Cancel.
local function GradientTarget(scope, lane, fields)
    local invoke = M.EditorSpecs.Bars.Invoker(scope)
    local target = invoke(M.ResolveContextColorReferences, "gradient." .. lane, { gradientFields = fields })[1]
    local get, set, capture, restore = target.getRGB, target.setRGB, target.captureState, target.restoreState
    function target.getRGB() return invoke(get) end
    function target.setRGB(...) return invoke(set, ...) end
    function target.captureState() return invoke(capture) end
    function target.restoreState(state) return invoke(restore, state) end
    return target
end

function Rows.FrameGradient(scope, lane)
    local conf, UF = M.EnsureDB()[scope], MSUF.UF
    local own, shared = {}, {}
    for _, channel in ipairs({ "R", "G", "B" }) do
        local key = lane .. "BarGradientColor" .. channel
        local fields = (UF.GradientKeyActive(conf, key) or UF.BarKeyOwned(conf, key)) and own or shared
        fields[#fields + 1] = key
    end
    if not own[1] then return GradientTarget("shared", lane) end
    if not shared[1] then return GradientTarget(scope, lane) end

    -- A partially customized color reads the compiled mix, but writes and restores only each owner's channels.
    local target, other = GradientTarget(scope, lane, own), GradientTarget("shared", lane, shared)
    local set, capture, restore = target.setRGB, target.captureState, target.restoreState
    target.sharedColor = true
    function target.setRGB(...) set(...) other.setRGB(...) end
    function target.captureState() return { capture(), other.captureState() } end
    function target.restoreState(state) restore(state[1]) other.restoreState(state[2]) end
    return target
end

local function PaletteTarget(ui, part, setting, access, covers)
    local scope, db, page, Specs = ui.scope, MSUF_DB, M.activeKey, M.EditorSpecs
    local decl = access.decl
    local contextKey, follows = decl.contextKey, decl.follows
    local repaint = decl.row and (decl.row.inheritGradient and ui._msuf2RepaintGradientTile or decl.row[2] == "health" and ui.repaintHealth)
    local function Changed(before)
        if not (follows or repaint) or M.activeKey ~= page or not ui.body:IsVisible() then return end
        if follows and follows() ~= before then ui:RefreshSelection() end
        if repaint and ui.homeKey == "Health bar" then repaint() end
    end
    local context = contextKey and contextKey()
    -- A Cancel puts the captured state back; it names its own corner and was written while the row was on, so the slot and the
    -- row's gate no longer apply: the same profile and scope, out of combat.
    local function Restorable() return MSUF_DB == db and ui.scope == scope and not M.IsConfigCombatLocked() end
    local function Enabled()
        frameAsked = nil
        local focused = ui.inspectedKey == part.key or covers and covers[ui.inspectedKey]
        if not Restorable() or M.activeKey ~= page or not focused or contextKey and contextKey() ~= context then return false end
        return PaletteAccess(ui, setting) ~= nil
    end
    -- The undo step keeps the name the color's row gave it: "<frame>, <color>" (EditorSpecRows historyPlace).
    local place = Specs.ScopeLabel(ui.mod, scope)
    local label = access.decl.colorLabel or setting.label
    local gradient
    if ui.mod.id == "unitframes" and scope ~= "all frames" then
        local key, control = setting.savedKey or "", setting.control or ""
        local shared = key:find("^general%.") or key:find("^general%.", 1, true)
            or control:find("%.class%.power%.full%.resource%.color$") or control:find("%.castbar%.text%.color%.")
            or control:find("%.portrait%.%a+%.color$")
        local lane = control:match("%.bar%.gradient%.(%a+)%.color$")
        if lane then
            gradient = Rows.FrameGradient(scope, lane)
            shared = gradient.sharedColor
        end
        if shared then label = label .. " (all frames)" end
    end
    local get = gradient and gradient.getRGB or access.get
    local _, _, _, alpha = get()
    local target = { label = label, getRGB = get, hasOpacity = type(alpha) == "number",
        isEnabled = Enabled, historyLabel = M.HistoryStepLabel(function() return place end,
            setting.localizedLabel and setting.label or M.Tr(setting.label)) }
    function target.getOpacity() return select(4, get()) end
    function target.setRGB(r, g, b, a)
        if not Enabled() then return end
        if a == nil and target.hasOpacity then a = target.getOpacity() end
        local before = follows and follows()
        if gradient then gradient.setRGB(r, g, b) else access.set(r, g, b, a) end
        Changed(before)
        -- Mirror a live drag on the active row without repainting the panel.
        local swatches = ui.currentRows and ui.currentRows.paletteSwatches
        local swatch = swatches and swatches[setting.savedKey]
        if swatch and swatch:IsVisible() then swatch:SetRGB(r, g, b) end
        if ui.sharedSample then ui.sharedSample:RequestRefresh() end
        if ui.prioritySample and ui.prioritySample:IsVisible() then ui.prioritySample:Refresh() end
    end
    local painted = decl.painter and decl.painter.getTargets()[1]
    if gradient then
        target.captureState = gradient.captureState
        function target.restoreState(state) if Restorable() then gradient.restoreState(state) end end
    elseif painted and painted.captureState and painted.restoreState then
        -- A painter hands the picker its own capture and restores it in the row's scope, as the page's palette does.
        function target.captureState() return Specs.Run(decl, painted.captureState) end
        function target.restoreState(state) if Restorable() then Specs.RunWrite(decl, painted.restoreState, state) end end
    elseif decl.state then
        function target.captureState() return Specs.CaptureColor(decl) end
        function target.restoreState(state)
            if not Restorable() then return end
            local before = follows and follows()
            Specs.RestoreColor(decl, state)
            Changed(before)
        end
    end
    return target
end
-- A section can show a color catalogued on another part without moving the user's reset focus.
function Rows.PartPalette(ui, part, settings)
    local covers = part.colorFocus
    local adapter = ui.mod.adapter
    local colors = {}
    for _, setting in ipairs(settings or part.settings or {}) do
        local color = setting.color or (settings or ui.scope == "all frames") and W.IsDetailColor(setting)
        if color and (not adapter.IsAvailable or adapter.IsAvailable(setting, ui.scope)) then
            colors[#colors + 1] = setting
        end
    end
    if #colors == 0 then return end
    local scope = ui.scope
    -- The colors usable now as picker targets, the note they need and the one asked for (a home's dots merge them with others).
    local function Targets(requested)
        local targets, offered = {}, Rows.InPalette(ui, colors)
        local note, initial
        for _, row in ipairs(offered) do
            local access = offered[row]
            if access.decl.paletteField and not access.enabled() then
                note = "Bar colors apply when the corresponding color mode is set to Custom."
            end
            local target = PaletteTarget(ui, part, row, access, covers)
            targets[#targets + 1] = target
            if row == (requested or ui.inspectedSetting) then initial = target end
        end
        return targets, note, initial
    end
    return { label = "Colors", header = true, palette = true, colors = colors, covers = covers, targets = Targets, click = function(button, requested)
        local focused = ui.inspectedKey == part.key or covers and covers[ui.inspectedKey]
        if ui.scope ~= scope or not focused or M.IsConfigCombatLocked() then return end
        local targets, note, initial = Targets(requested)
        if #targets == 0 then return ui:Reveal(scope, part.key, colors[1]) end
        return W.OpenContextColors(button, { title = part.label or part.key, maxTargets = #targets, note = note, initialTarget = initial,
            historySource = "editor:colors:" .. scope .. ":" .. part.key }, targets)
    end }
end
local hasRows
local nonEditorParents = setmetatable({}, { __mode = "k" })
function Rows.MarkRow(row, parent)
    if not row then return end
    row._msuf2EditorRow, hasRows = true, true
    nonEditorParents[row] = nil
    local cur = parent or (row.GetParent and row:GetParent())
    if not cur or cur._msuf2ContainsEditorRow or Rows.Owns(cur) then return end
    while cur and not cur._msuf2ContainsEditorRow do
        cur._msuf2ContainsEditorRow = true
        nonEditorParents[cur] = nil
        if cur._msuf2PageWrapper then break end
        cur = cur.GetParent and cur:GetParent()
    end
end
function Rows.Owns(widget)
    if not hasRows then return false end
    local uiParent, menuFrame = UIParent, M.frame
    local parent = widget
    while parent do
        if parent._msuf2EditorRow then return true end
        if nonEditorParents[parent] or parent._msuf2ContainsEditorRow or parent._msuf2PageWrapper
            or parent == menuFrame or parent == uiParent then
            break
        end
        local gp = parent.GetParent
        parent = gp and gp(parent)
    end
    local owner = widget and widget.GetParent and widget:GetParent()
    if owner and not owner._msuf2ContainsEditorRow and not owner._msuf2PageWrapper
        and owner ~= menuFrame and owner ~= uiParent then
        nonEditorParents[owner] = true
    end
    return false
end

-- W.Dropdown, W.Segment and W.TextInput give their title no width (the 7.0 pages sized it through W.MoveWidget). An unsized title
-- keeps the width its text had before the menu font applied, and a longer title is cut. In a row a title has the row's width,
-- and reads from the left, where the editor row always drew it.
local UNSIZED_TITLES = { dropdown = true, segment = true, textinput = true }
local function FitTitles(row, width)
    for _, control in ipairs({ row:GetChildren() }) do
        local title = UNSIZED_TITLES[control._msuf2ControlKind] and control._msuf2Title
        if title then
            title:SetWidth(width)
            title:SetJustifyH("LEFT")
        end
    end
end

-- The spec row builder (MSUF_Menu2_EditorSpecRows.lua) supplies the owning factory of the row's control.
function Rows.BuildRow(parent, setting)
    local ctx = assert(setting.context, "editor row requires its native context")
    local width = setting.width or 280
    local row = CreateFrame("Frame", nil, parent)
    Rows.MarkRow(row, parent)
    row._msuf2Width, row._msuf2ContentX, row._msuf2CursorY, row._msuf2FieldTop = width + 14, 0, CONTENT_TOP, FIELD_TOP
    row:SetSize(width, setting.height or TITLED)
    local widget = assert(setting.build, "editor row requires its builder")(ctx, row)
    FitTitles(row, width)
    local spec = assert(widget._msuf2ControlSchema, "editor row requires a setting declaration")
    if not spec.setting and spec.ephemeralReason then return widget, row end
    return Schema.SetSetting(widget, assert(spec.setting, "editor row must declare a saved setting")), row
end
