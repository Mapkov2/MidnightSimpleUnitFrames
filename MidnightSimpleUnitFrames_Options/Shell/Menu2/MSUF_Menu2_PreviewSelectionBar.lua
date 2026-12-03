--- Shell/Menu2/MSUF_Menu2_PreviewSelectionBar.lua
--- Cold-path selection chrome shared by the Unit and Group frame previews.
---
--- Owns the two surfaces that answer "what is selected and where is it":
--- the selection bar (element name, exact X/Y inputs, reset, jump to settings)
--- and the element picker (a list of every placed handle, plus Tab cycling).
--- Both used to be carried by a single hint FontString that doubled as the
--- tutorial line, and dense frames had no way to reach an overlapped handle.
---
--- Each preview owns its handles, offsets and section routing, so the surface
--- registers those as dependencies on its own box instead of this file reaching
--- into either preview.
local addonName, MSUF = ...
MSUF = MSUF or {}
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_PreviewSelectionBar.lua")
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local SB = M.PreviewSelectionBar or {}
M.PreviewSelectionBar = SB

local TEX_W8 = "Interface\\Buttons\\WHITE8X8"
local floor = math.floor

-- A preview surface registers its own handles and callbacks on its box; each
-- accessor below falls back to the shared Menu2 behaviour when one is missing.
local function DepFn(box, name)
    local deps = box and box._msuf2SelectionDeps
    local fn = deps and deps[name]
    if type(fn) == "function" then return fn end
end
local function Call(box, name, ...)
    local fn = DepFn(box, name)
    if not fn then return nil end
    return fn(...)
end
local function Tr(box, value)
    local fn = DepFn(box, "Tr")
    if fn then return fn(value) end
    return value
end
local function Theme(box)
    local fn = DepFn(box, "Theme")
    if fn then return fn() end
    return M.Theme
end
local function Round(box, value)
    local fn = DepFn(box, "Round")
    if fn then return fn(value) end
    return floor((tonumber(value) or 0) + 0.5)
end
local function ConfigLocked()
    return type(M.IsConfigCombatLocked) == "function" and M.IsConfigCombatLocked() == true
end
local function SelectionAttentionEnabled(box)
    local db = MSUF_DB
    local general = db and db.general
    if type(general) == "table" and general.previewDragHintAnimationEnabled == false then return false end
    local T = Theme(box)
    return not (T and T.ReducedMotionEnabled and T.ReducedMotionEnabled())
end
local function ApplyBackdrop(box, frame, bg, border)
    local fn = DepFn(box, "ApplyBackdrop")
    if fn then return fn(frame, bg, border) end
    if not (frame and frame.SetBackdrop) then return end
    PixelLayoutRegion(frame, "SetBackdrop", { bgFile = TEX_W8, edgeFile = TEX_W8, edgeSize = 1 })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end
local function Chrome(box, frame, role)
    local helpers = M.PreviewHelpers or {}
    if helpers.ApplyPreviewChrome then
        helpers.ApplyPreviewChrome(frame, role, Theme(box), function(f, bg, border)
            ApplyBackdrop(box, f, bg, border)
        end)
        return
    end
    ApplyBackdrop(box, frame, { 0.020, 0.039, 0.071, 0.56 }, { 0.086, 0.149, 0.227, 0.32 })
end

--- A handle counts as reachable when the renderer actually placed it; hidden or
--- locked elements must never become a selectable row or a Tab stop.
local function IsPlaced(box, handle)
    if not handle then return false end
    local fn = DepFn(box, "IsPlaced")
    if fn then return fn(handle) == true end
    if handle._msufPlaced == false then return false end
    if handle.IsShown and not handle:IsShown() then return false end
    return true
end
local function SelectedHandle(box)
    local handle = box and box._selectedHandle
    if not IsPlaced(box, handle) then return nil end
    return handle
end
--- X/Y belong to a placed handle the surface lets move. deps.IsMovable(box,
--- handle) is optional: false keeps X/Y off for an element without offsets,
--- while its name, reset and size row still follow the selection.
local function Movable(box, handle)
    if not handle then return false end
    local fn = DepFn(box, "IsMovable")
    return not fn or fn(box, handle) ~= false
end
--- The selection the bar names: the placed one, or on a bar set by
--- MSUF2SetNamesAnySelection also a shown one the surface does not place (a
--- whole window, a feed). That one has no position, so X/Y and reset stay off.
local function NamedHandle(box, bar, placed)
    if placed or not bar._msuf2NamesAnySelection then return placed end
    local handle = box._selectedHandle
    if handle and not (handle.IsShown and not handle:IsShown()) then return handle end
end
local function HandleLabel(box, handle)
    if not handle then return Tr(box, "No element selected") end
    local fn = DepFn(box, "HandleLabel")
    if fn then
        local label = fn(handle)
        if label and label ~= "" then return Tr(box, label) end
    end
    return Tr(box, handle._label or handle._key or "?")
end
local function HandleList(box)
    local fn = DepFn(box, "HandleList")
    return fn and fn(box) or nil
end
local function PlacedHandles(box, out)
    out = out or {}
    for index = #out, 1, -1 do out[index] = nil end
    local list = HandleList(box)
    for index = 1, #(list or {}) do
        local handle = list[index]
        if IsPlaced(box, handle) then out[#out + 1] = handle end
    end
    return out
end
local function ReadOffsets(box, handle)
    local x, y = Call(box, "ReadOffsets", box, handle)
    return tonumber(x) or 0, tonumber(y) or 0
end

--- Resolve the center of a rendered preview handle in one shared coordinate
--- space. Preview surfaces can use this for elements whose controls expose an
--- absolute visual position; anchor-local controls (such as Group Name) read
--- their stored offsets instead. For rendered coordinates the mock center is 0,0;
--- render scaling is divided back out so the readout remains stable at Fit,
--- 1:1, any manual zoom, and unit-specific runtime visual scales. This is
--- deliberately derived from rendered geometry instead
--- of SavedVariables: imported legacy and direct-layout profiles can store the
--- same visual placement in very different anchor/offset key families.
function SB.ReadRenderedCoordinates(handle, reference, renderScale)
    if not (handle and reference and handle.GetCenter and reference.GetCenter) then return nil end
    local hx, hy = handle:GetCenter()
    local rx, ry = reference:GetCenter()
    if hx == nil or hy == nil or rx == nil or ry == nil then return nil end
    renderScale = tonumber(renderScale) or 1
    if renderScale <= 0 then renderScale = 1 end
    return (hx - rx) / renderScale, (hy - ry) / renderScale
end

local function HandleByKey(box, handleKey)
    local list = HandleList(box)
    for index = 1, #(list or {}) do
        local handle = list[index]
        if handle and tostring(handle._key or "") == tostring(handleKey or "") then return handle end
    end
end

--- Builds the command behind an exact X/Y field whose visible selection bar is
--- shared by many preview handles. The command pins reads and writes to the
--- declared handle so Search routing never depends on whichever element the
--- user happened to select last.
function SB.BuildExactOffsetCommand(box, handleKey, axis, metadata)
    axis = axis == "y" and "y" or "x"
    metadata = type(metadata) == "table" and metadata or {}
    local command = {
        kind = "textinput",
        historyMode = "single",
        interaction = "preview.handle.offset",
        previewSurface = metadata.previewSurface,
        previewHandleKey = handleKey,
        previewUnitKey = metadata.previewUnitKey,
        previewScope = metadata.previewScope,
    }
    command.get = function()
        local handle = HandleByKey(box, handleKey)
        if not handle then return nil end
        local x, y = ReadOffsets(box, handle)
        return axis == "x" and x or y
    end
    command.set = function(value)
        local handle = HandleByKey(box, handleKey)
        value = tonumber(value)
        if not handle or value == nil or ConfigLocked() then return false end
        local x, y = ReadOffsets(box, handle)
        if axis == "x" then x = Round(box, value) else y = Round(box, value) end
        Call(box, "SelectHandle", box, handle)
        local ok = Call(box, "WriteOffsets", box, handle, x, y, "PREVIEW_SEARCH_EXACT_OFFSET")
        Call(box, "UpdateHint", box, handle)
        SB.Refresh(box)
        return ok ~= false
    end
    return command
end

--- Exact search highlighting should show the same handle that owns the shared
--- X/Y input. This hook is consumed only by the cold exact search route.
function SB.BindExactOffsetSearchTarget(widget, box, handleKey)
    if not widget then return widget end
    widget._msuf2PrepareExactSearchTarget = function()
        local handle = HandleByKey(box, handleKey)
        if not handle then return false end
        Call(box, "SelectHandle", box, handle)
        Call(box, "UpdateHint", box, handle)
        SB.Refresh(box)
        return true
    end
    return widget
end

--------------------------------------------------------------------------
-- Selection bar
--------------------------------------------------------------------------

function SB.HasQuickControls(box, handle)
    local bar = box._msuf2SelectionBar
    return handle and bar and bar.quick and bar:IsVisible() and Call(box, "ReadQuick", box, handle) ~= nil
end

local function RefreshQuick(box, quick, handle)
    if not quick then return end
    local row, size, anchor, anchors
    if handle then row, size, anchor, anchors = Call(box, "ReadQuick", box, handle) end
    if row ~= quick.row then
        quick.row = row
        quick:SetShown(row ~= nil)
        if row then quick.label:SetText(row.label) end
    end
    if not row then return end
    if size ~= quick.shownSize and not quick.size:HasFocus() then
        quick.shownSize = size
        quick.size:SetText(tostring(size))
    end
    if anchor ~= quick.shownAnchor or anchors ~= quick.shownAnchors then
        quick.shownAnchor, quick.shownAnchors = anchor, anchors
        quick.anchor:SetText(M.OptionText(anchors, anchor))
    end
    local enabled = not ConfigLocked()
    if enabled ~= quick.enabled then
        quick.enabled = enabled
        quick.minus:SetEnabled(enabled)
        quick.plus:SetEnabled(enabled)
        quick.size:SetEnabled(enabled)
        quick.anchor:SetEnabled(enabled)
    end
end

local function MatchesSelectedTarget(box, handle, scope, spec, spell)
    if not handle or handle ~= SelectedHandle(box) then return false end
    local newScope, newSpec, newSpell = Call(box, "QuickIdentity", box, handle)
    return scope == newScope and spec == newSpec and spell == newSpell
end

local function SizeHandle(box)
    local bar = box._msuf2SelectionBar
    return box._selectedHandle or bar and bar.inspectedStatus
end

local function MatchesAxisTarget(box, edit)
    return edit.profile == MSUF_DB and edit.unit == box.key and box:IsVisible()
        and (edit.isSize and edit.handle == SizeHandle(box) and edit.scope == Call(box, "QuickIdentity", box, edit.handle)
            or not edit.isSize and MatchesSelectedTarget(box, edit.handle, edit.scope, edit.spec, edit.spell))
end

function SB.Refresh(box)
    local bar = box and box._msuf2SelectionBar
    if not bar then return end
    local handle = SelectedHandle(box)
    local named, movable = NamedHandle(box, bar, handle), Movable(box, handle)
    local sizeHandle = bar.editSize and SizeHandle(box)
    local size, sizeEnabled
    if sizeHandle then
        local value, _, _, enabled = Call(box, "ReadStatusSize", box, sizeHandle)
        size, sizeEnabled = value, enabled
    end
    if size and not named then named = sizeHandle end
    local editing = bar.editX._msuf2Focused and bar.editX or bar.editY._msuf2Focused and bar.editY
        or bar.editSize and bar.editSize._msuf2Focused and bar.editSize
    if editing and not MatchesAxisTarget(box, editing) then
        editing._msuf2Focused, editing.profile, editing.handle = nil, nil, nil
        editing:ClearFocus()
        editing = nil
    end
    bar.label:SetText(HandleLabel(box, named))
    if named then
        local c = named._color or { 0.70, 0.80, 1.00 }
        bar.swatch:SetColorTexture(c[1], c[2], c[3], 1)
        bar.label:SetTextColor(0.90, 0.94, 1.00, 1)
    else
        bar.swatch:SetColorTexture(0.30, 0.36, 0.46, 0.55)
        bar.label:SetTextColor(0.55, 0.62, 0.74, 0.90)
    end
    if not editing or editing.isSize then
        local x, y
        if movable then x, y = ReadOffsets(box, handle) end
        bar.editX:SetText(movable and tostring(Round(box, x)) or "")
        bar.editY:SetText(movable and tostring(Round(box, y)) or "")
    end
    bar:MSUF2SetEnabled(handle ~= nil and not ConfigLocked())
    if handle and not movable then bar:MSUF2SetAxesEnabled(false) end
    if bar.editSize then
        local shown = size ~= nil
        local step = bar.axisSize
        if step:IsShown() ~= shown then step:SetShown(shown) bar:LayoutFields() end
        if shown then
            if editing ~= bar.editSize then bar.editSize:SetText(tostring(size)) end
            local enabled = sizeEnabled and not ConfigLocked()
            bar.editSize:SetEnabled(enabled)
            step.minusButton:SetEnabled(enabled)
            step.plusButton:SetEnabled(enabled)
            step:SetAlpha(enabled and 1 or 0.45)
        end
    end
    RefreshQuick(box, bar.quick, handle)
    bar:MSUF2SetSelected(movable)
    if movable and handle ~= bar._msuf2AttentionHandle then bar:MSUF2PulseAxes() end
    bar._msuf2AttentionHandle = movable and handle or nil
    if box._msuf2ElementPicker then box._msuf2ElementPicker:MSUF2Refresh() end
end

local function CommitAxis(box, axis, raw)
    local handle = SelectedHandle(box)
    local value = tonumber(raw)
    if axis == "size" then
        handle = SizeHandle(box)
        local current, lo, hi, enabled = Call(box, "ReadStatusSize", box, handle)
        if enabled and current and value and not ConfigLocked() and box:IsVisible() then
            value = math.max(lo, math.min(hi, Round(box, value)))
            if current ~= value then Call(box, "WriteStatusSize", box, handle, value) end
        end
        SB.Refresh(box)
        return
    end
    if not Movable(box, handle) or ConfigLocked() or value == nil then
        SB.Refresh(box)
        return false
    end
    local x, y = ReadOffsets(box, handle)
    if axis == "x" then x = Round(box, value) else y = Round(box, value) end
    Call(box, "WriteOffsets", box, handle, x, y, "PREVIEW_EXACT_OFFSET")
    Call(box, "UpdateHint", box, handle)
    SB.Refresh(box)
    return true
end

local function StepAxis(box, axis, delta)
    if axis == "size" then
        local size = Call(box, "ReadStatusSize", box, SizeHandle(box))
        if size then CommitAxis(box, axis, size + delta) end
        return
    end
    local handle = SelectedHandle(box)
    if not Movable(box, handle) or ConfigLocked() then return false end
    local ok = Call(box, "NudgeDelta", box, axis == "x" and delta or 0, axis == "y" and delta or 0)
    Call(box, "UpdateHint", box, box._selectedHandle)
    SB.Refresh(box)
    return ok == true
end

local function TrackedAnimationGroup(region, T)
    local group = region:CreateAnimationGroup()
    if T and T.TrackMenuAnimationGroup then T.TrackMenuAnimationGroup(group) end
    return group
end
local function AddAlphaStep(group, order, fromAlpha, toAlpha, duration, smoothing)
    local step = group:CreateAnimation("Alpha")
    step:SetOrder(order)
    step:SetFromAlpha(fromAlpha)
    step:SetToAlpha(toAlpha)
    step:SetDuration(duration)
    if step.SetSmoothing then step:SetSmoothing(smoothing) end
end

local function BuildAxis(box, bar, axis, caption, anchor, gap)
    local T = Theme(box)
    local colors = (T and T.colors) or {}
    local controls = PixelLayoutRegion(CreateFrame("Frame", nil, bar))
    controls:SetSize(98, 18)
    controls:SetPoint("LEFT", anchor, "RIGHT", gap, 0)

    local attention = PixelLayoutRegion(controls:CreateTexture(nil, "BACKGROUND"))
    attention:SetAllPoints(controls)
    attention:SetColorTexture(0.18, 0.70, 1.00, 0.32)
    attention:SetAlpha(0)
    attention:Hide()

    local function StepButton(delta, glyph)
        local btn = PixelLayoutRegion(CreateFrame("Button", nil, controls, "BackdropTemplate"))
        btn:SetSize(18, 18)
        PixelLayoutRegion(btn, "SetBackdrop", { bgFile = TEX_W8, edgeFile = TEX_W8, edgeSize = 1 })
        btn:SetBackdropColor(0.030, 0.070, 0.115, 0.94)
        btn:SetBackdropBorderColor(0.086, 0.149, 0.227, 0.85)
        btn.fs = PixelLayoutRegion(btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
        btn.fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.fs:SetText(glyph)
        -- Same control role as the axis value and checkbox labels.
        if T and T.ApplyMenuFont then T.ApplyMenuFont(btn.fs, 0, "control") end
        btn:SetScript("OnClick", function() StepAxis(box, axis, delta) end)
        return btn
    end

    local minus = StepButton(-1, "-")
    minus:SetPoint("LEFT", controls, "LEFT", 0, 0)
    local titleHolder = PixelLayoutRegion(CreateFrame("Frame", nil, controls))
    titleHolder:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    titleHolder:SetSize(8, 18)
    local title = PixelLayoutRegion(titleHolder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    title:SetAllPoints(titleHolder)
    title:SetJustifyH("CENTER")
    title:SetText(caption)
    if T and T.StyleFontString then T.StyleFontString(title, colors.muted or { 0.62, 0.70, 0.82, 1 }, 0) end
    local edit = PixelLayoutRegion(CreateFrame("EditBox", nil, controls, "InputBoxTemplate"))
    edit:SetPoint("LEFT", titleHolder, "RIGHT", 3, 0)
    edit:SetSize(44, 18)
    edit:SetAutoFocus(false)
    edit:SetJustifyH("RIGHT")
    edit.isSize = axis == "size"
    if edit.isSize then edit:SetNumeric(true) end
    edit:SetMaxLetters(edit.isSize and 3 or 6)
    -- Slim insets keep a signed/fractional offset ("-123.5") inside the 44 box.
    if edit.SetTextInsets then edit:SetTextInsets(2, 3, 0, 0) end
    if T and T.SkinEditBox then T.SkinEditBox(edit) end
    -- Compact 18/22 axis keeps its height; the value uses the checkbox role.
    if T and T.ApplyMenuFont then T.ApplyMenuFont(edit, 0, "control") end
    edit:SetScript("OnEditFocusGained", function(self)
        self.handle, self.profile, self.unit = self.isSize and SizeHandle(box) or SelectedHandle(box), MSUF_DB, box.key
        if self.handle then self.scope, self.spec, self.spell = Call(box, "QuickIdentity", box, self.handle) end
        self._msuf2Focused = true
    end)
    local function FinishAxis(self, submit)
        if not self._msuf2Focused then return end
        local valid = submit and MatchesAxisTarget(box, self)
        self._msuf2Focused, self.profile, self.handle = nil, nil, nil
        if valid then CommitAxis(box, axis, self:GetText()) else SB.Refresh(box) end
    end
    edit:SetScript("OnEscapePressed", function(self)
        FinishAxis(self, false)
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(self)
        FinishAxis(self, true)
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function(self) FinishAxis(self, true) end)
    local plus = StepButton(1, "+")
    plus:SetPoint("LEFT", edit, "RIGHT", 3, 0)
    controls.minusButton, controls.plusButton = minus, plus
    controls.titleHolder, controls.title, controls.edit, controls.attention = titleHolder, title, edit, attention

    function controls:MSUF2SetSelected(selected)
        selected = selected == true
        self:SetSize(selected and 110 or 98, selected and 22 or 18)
        self.minusButton:SetSize(selected and 22 or 18, selected and 22 or 18)
        self.plusButton:SetSize(selected and 22 or 18, selected and 22 or 18)
        self.titleHolder:SetSize(selected and 10 or 8, selected and 22 or 18)
        self.edit:SetSize(selected and 46 or 44, selected and 22 or 18)
        if selected then
            self.title:SetTextColor(0.66, 0.90, 1.00, 1)
        else
            local muted = colors.muted or { 0.62, 0.70, 0.82, 1 }
            self.title:SetTextColor(muted[1], muted[2], muted[3], muted[4] or 1)
        end
    end

    if attention.CreateAnimationGroup then
        local group = TrackedAnimationGroup(attention, T)
        AddAlphaStep(group, 1, 0, 1, 0.16, "OUT")
        AddAlphaStep(group, 2, 1, 0, 0.44, "IN_OUT")
        group:SetScript("OnFinished", function()
            attention:SetAlpha(0)
            attention:Hide()
            titleHolder:SetAlpha(1)
        end)
        controls._msuf2AttentionAnim = group
    end
    if titleHolder.CreateAnimationGroup then
        local group = TrackedAnimationGroup(titleHolder, T)
        AddAlphaStep(group, 1, 1, 0.28, 0.16, "IN")
        AddAlphaStep(group, 2, 0.28, 1, 0.44, "OUT")
        group:SetScript("OnFinished", function() titleHolder:SetAlpha(1) end)
        controls._msuf2TitleAttentionAnim = group
    end

    function controls:MSUF2Pulse()
        local group = self._msuf2AttentionAnim
        if group and group.Stop then group:Stop() end
        local titleGroup = self._msuf2TitleAttentionAnim
        if titleGroup and titleGroup.Stop then titleGroup:Stop() end
        self.titleHolder:SetAlpha(1)
        if group and group.Play then
            self.attention:SetAlpha(0)
            self.attention:Show()
            group:Play()
        else
            self.attention:SetAlpha(0)
            self.attention:Hide()
        end
        if titleGroup and titleGroup.Play then titleGroup:Play() end
    end
    return edit, controls
end

local function QuickButton(box, parent, text, width)
    local theme = Theme(box)
    local button = theme.Button(parent, text, width, 20, { noSearch = true, history = false })
    theme.CenterButtonLabel(button)
    return button
end

local function WriteQuickSize(box, handle, row, current, raw)
    local size = tonumber(raw)
    if not (row and size) or ConfigLocked() then return end
    size = math.max(row.min, math.min(row.max, Round(box, size)))
    if size ~= current then Call(box, "WriteQuick", box, handle, row, row.size, size) end
end

local function StepQuickSize(box, step)
    local handle = SelectedHandle(box)
    if not handle then return end
    local row, size = Call(box, "ReadQuick", box, handle)
    if size then WriteQuickSize(box, handle, row, size, size + step) end
    SB.Refresh(box)
end

local function BindQuickSize(box, edit)
    edit:SetScript("OnEditFocusGained", function(self)
        local handle = SelectedHandle(box)
        self.handle = handle
        if handle then self.scope, self.spec, self.spell = Call(box, "QuickIdentity", box, handle) end
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self.handle = nil
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusLost", function(self)
        local handle = self.handle
        self.handle = nil
        self:GetParent().shownSize = nil
        if MatchesSelectedTarget(box, handle, self.scope, self.spec, self.spell) then
            local row, size = Call(box, "ReadQuick", box, handle)
            WriteQuickSize(box, handle, row, size, self:GetText())
        end
        SB.Refresh(box)
    end)
end

local function OpenQuickAnchor(box, button)
    local handle = SelectedHandle(box)
    if not handle or ConfigLocked() then return end
    local row, _, anchor, values = Call(box, "ReadQuick", box, handle)
    if not (row and values) then return end
    local scope, spec, spell = Call(box, "QuickIdentity", box, handle)
    M.Widgets.OpenDropdown(button, values, anchor, function(value)
        if ConfigLocked() or not MatchesSelectedTarget(box, handle, scope, spec, spell) then return end
        local currentRow, _, currentAnchor = Call(box, "ReadQuick", box, handle)
        if row == currentRow and value ~= currentAnchor then
            Call(box, "WriteQuick", box, handle, row, row.anchor, value)
            SB.Refresh(box)
        end
    end)
end

local function CreateQuickControls(box, bar)
    local theme = Theme(box)
    local quick = PixelLayoutRegion(CreateFrame("Frame", nil, bar))
    quick:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 10, 2)
    quick:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -8, 2)
    quick:SetHeight(22)
    local label = theme.Font(quick, "GameFontHighlightSmall", "", theme.colors.muted)
    label:SetPoint("LEFT", quick, "LEFT", 0, 0)
    label:SetWidth(132)
    label:SetJustifyH("LEFT")
    local minus = QuickButton(box, quick, "-", 24)
    minus:SetPoint("LEFT", label, "RIGHT", 0, 0)
    minus:SetScript("OnClick", function() StepQuickSize(box, -1) end)
    local edit = PixelLayoutRegion(CreateFrame("EditBox", nil, quick, "InputBoxTemplate"))
    edit:SetSize(42, 20)
    edit:SetPoint("LEFT", minus, "RIGHT", 3, 0)
    edit:SetAutoFocus(false)
    edit:SetNumeric(true)
    edit:SetMaxLetters(3)
    edit:SetJustifyH("CENTER")
    theme.SkinEditBox(edit)
    BindQuickSize(box, edit)
    local plus = QuickButton(box, quick, "+", 24)
    plus:SetPoint("LEFT", edit, "RIGHT", 3, 0)
    plus:SetScript("OnClick", function() StepQuickSize(box, 1) end)
    local anchorLabel = theme.Font(quick, "GameFontHighlightSmall", "Anchor", theme.colors.muted)
    anchorLabel:SetPoint("LEFT", plus, "RIGHT", 12, 0)
    local anchor = QuickButton(box, quick, "", 104)
    anchor:SetPoint("LEFT", anchorLabel, "RIGHT", 6, 0)
    anchor:SetScript("OnClick", function(self) OpenQuickAnchor(box, self) end)
    quick.label, quick.size, quick.minus, quick.plus, quick.anchor = label, edit, minus, plus, anchor
    quick:Hide()
    return quick
end

local function CreateSnapToggle(box, bar, helpers)
    local toggle = QuickButton(box, bar, "", 96)
    toggle:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", -8, 10)
    toggle:SetFrameLevel(bar:GetFrameLevel() + 100)
    function toggle:RefreshSnap()
        local enabled = helpers.PreviewSnapEnabled()
        if enabled == self._msufSnapEnabled then return end
        self._msufSnapEnabled = enabled
        self:SetText(enabled and "EM_SNAP_ON" or "EM_SNAP_OFF")
        self:SetActive(enabled)
    end
    toggle:RefreshSnap()
    toggle:SetScript("OnShow", toggle.RefreshSnap)
    toggle:HookScript("OnEnter", toggle.RefreshSnap)
    toggle:SetScript("OnClick", function(self)
        helpers.TogglePreviewSnap()
        self:RefreshSnap()
    end)
    if M.AddTooltip then M.AddTooltip(toggle, "Grid & Snap", "Hold Alt to place freely.", { hook = true }) end
    return toggle
end

function SB.Create(box, deps)
    if not box then return nil end
    box._msuf2SelectionDeps = deps or box._msuf2SelectionDeps or {}
    if box._msuf2SelectionBar then return box._msuf2SelectionBar end
    local T = Theme(box)
    local colors = (T and T.colors) or {}
    local bar = PixelLayoutRegion(CreateFrame("Frame", nil, box, "BackdropTemplate"))
    local withQuick = DepFn(box, "ReadQuick") ~= nil
    bar:SetHeight(withQuick and 48 or 24)
    Chrome(box, bar, "sidebar")
    local swatch = PixelLayoutRegion(bar:CreateTexture(nil, "ARTWORK"))
    swatch:SetSize(8, 8)
    swatch:SetPoint("TOPLEFT", bar, "TOPLEFT", 10, -8)
    bar.swatch = swatch
    local label = PixelLayoutRegion(bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    label:SetPoint("LEFT", swatch, "RIGHT", 7, 0)
    label:SetJustifyH("LEFT")
    label:SetWidth(132)
    if label.SetMaxLines then label:SetMaxLines(1) end
    if T and T.StyleFontString then T.StyleFontString(label, colors.text or { 1, 1, 1, 1 }, 0) end
    bar.label = label
    local editX, stepX = BuildAxis(box, bar, "x", "X", label, 6)
    local editY, stepY = BuildAxis(box, bar, "y", "Y", stepX, 12)
    bar.editX, bar.editY = editX, editY
    bar.axisX, bar.axisY = stepX, stepY
    if DepFn(box, "ReadStatusSize") then
        local caption = Tr(box, "Size")
        bar.editSize, bar.axisSize = BuildAxis(box, bar, "size", caption, stepY, 8)
        local size = bar.axisSize
        local titleWidth = math.max(24, math.ceil(size.title:GetStringWidth()) + 2)
        size.titleHolder:SetWidth(titleWidth)
        size:SetWidth(90 + titleWidth)
        size:Hide()
    end
    function bar:LayoutFields()
        local width = self:GetWidth()
        local sizeShown = self.axisSize and self.axisSize:IsShown()
        local sizeWidth = sizeShown and self.axisSize:GetWidth() + 8 or 0
        local wrap = self.editorNarrow or width < 580 + sizeWidth
        local wrapSize = sizeShown and wrap and width < 250 + sizeWidth
        local rows = (wrap and 1 or 0) + (wrapSize and 1 or 0)
        self:SetHeight((withQuick and 48 or 24) + 26 * rows)
        self.label:SetWidth(wrap and math.max(35, math.min(132, width - 210)) or 132)
        self.axisX:ClearAllPoints()
        if wrap then self.axisX:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -26)
        else self.axisX:SetPoint("LEFT", self.label, "RIGHT", 6, 0) end
        if sizeShown then
            self.axisSize:ClearAllPoints()
            if wrapSize then self.axisSize:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -52)
            else self.axisSize:SetPoint("LEFT", self.axisY, "RIGHT", 8, 0) end
        end
    end
    if bar.editSize then
        bar:HookScript("OnSizeChanged", function(self, width)
            if self.fieldWidth ~= width then self.fieldWidth = width self:LayoutFields() end
        end)
    end

    local function BarButton(text, width, opts)
        local btn = (T and T.Button and T.Button(bar, text, width, 18, opts))
            or PixelLayoutRegion(CreateFrame("Button", nil, bar, "BackdropTemplate"))
        if T and T.CenterButtonLabel then T.CenterButtonLabel(btn) end
        return btn
    end
    local openBtn = BarButton("Open settings", 110)
    openBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -3)
    openBtn:SetScript("OnClick", function()
        local handle = SelectedHandle(box)
        if handle then Call(box, "OpenSettings", box, handle, "selectionbar") end
    end)
    local resetBtn = BarButton("Reset", 60, { history = true })
    resetBtn:SetPoint("RIGHT", openBtn, "LEFT", -6, 0)
    resetBtn:SetScript("OnClick", function()
        local handle = SelectedHandle(box)
        if not handle or ConfigLocked() then return end
        local reset = Call(box, "ResetOffsets", box, handle, "PREVIEW_RESET_OFFSET")
        if reset == nil then
            local dx, dy = Call(box, "DefaultOffsets", box, handle)
            if dx == nil then return end
            Call(box, "WriteOffsets", box, handle, dx, dy or 0, "PREVIEW_RESET_OFFSET")
        end
        Call(box, "UpdateHint", box, handle)
        SB.Refresh(box)
    end)
    bar.openButton, bar.resetButton = openBtn, resetBtn

    if M.AddTooltip then
        M.AddTooltip(openBtn, "Open settings", "Jumps to the options section that owns the selected preview element.", { hook = true })
        M.AddTooltip(resetBtn, "Reset offset", "Puts the selected element back to its default X/Y offset.", { hook = true })
        M.AddTooltip(editX, "Exact X offset",
            "Edits the selected child element's local X offset. Positive values move right. Arrow keys and dragging update the same offset.", { hook = true })
        M.AddTooltip(editY, "Exact Y offset",
            "Edits the selected child element's local Y offset. Positive values move up. Arrow keys and dragging update the same offset.", { hook = true })
    end

    local function Shade(widget, enabled)
        if widget.SetEnabled then widget:SetEnabled(enabled) end
        if widget.SetAlpha then widget:SetAlpha(enabled and 1 or 0.45) end
    end
    function bar:MSUF2SetAxesEnabled(enabled)
        enabled = enabled == true
        for _, controls in ipairs({ stepX, stepY }) do
            Shade(controls.edit, enabled)
            controls:SetAlpha(enabled and 1 or 0.45)
            controls.minusButton:SetEnabled(enabled)
            controls.plusButton:SetEnabled(enabled)
        end
    end

    function bar:MSUF2SetEnabled(enabled)
        enabled = enabled == true
        Shade(self.openButton, enabled)
        Shade(self.resetButton, enabled)
        self:MSUF2SetAxesEnabled(enabled)
    end

    --- Off by default, so the unit and group previews keep "No element
    --- selected" for a locked handle; editor surfaces name every selection.
    function bar:MSUF2SetNamesAnySelection(enabled)
        self._msuf2NamesAnySelection = enabled == true
        SB.Refresh(box)
    end

    function bar:MSUF2SetSelected(selected)
        self.axisX:MSUF2SetSelected(selected)
        self.axisY:MSUF2SetSelected(selected)
    end

    function bar:MSUF2PulseAxes()
        if not SelectionAttentionEnabled(box) then return end
        self.axisX:MSUF2Pulse()
        self.axisY:MSUF2Pulse()
    end

    if withQuick then bar.quick = CreateQuickControls(box, bar) end
    local helpers = M.PreviewHelpers
    if deps and deps.Snap and helpers and helpers.PreviewSnapEnabled then bar.snap = CreateSnapToggle(box, bar, helpers) end
    box._msuf2SelectionBar = bar
    SB.Refresh(box)
    return bar
end

--------------------------------------------------------------------------
-- Element picker
--------------------------------------------------------------------------

local function SelectHandle(box, handle, source)
    local bar = box._msuf2SelectionBar
    if bar then bar.inspectedStatus = nil end
    local ok = Call(box, "SelectHandle", box, handle)
    if ok == false then return false end
    Call(box, "UpdateHint", box, handle)
    SB.Refresh(box)
    if source and M.EditorPreview then M.EditorPreview.Open(box, handle, source) end
    return true
end

-- A hidden marker can still be configured without enabling its layer or binding movement keys.
function SB.InspectStatus(box, handle, focus)
    local bar = box and box._msuf2SelectionBar
    if not (bar and bar.editSize and handle and box:IsVisible()) or ConfigLocked()
        or not Call(box, "ReadStatusSize", box, handle) then return false end
    if IsPlaced(box, handle) then
        SelectHandle(box, handle)
    else
        if box._selectedHandle then Call(box, "SelectHandle", box, nil) end
        bar.inspectedStatus = handle
        SB.Refresh(box)
    end
    if focus and bar.editSize:IsVisible() and bar.editSize:IsEnabled() then bar.editSize:SetFocus() end
    return bar.editSize:IsVisible()
end

--- Tab moves to the next placed handle, Shift+Tab to the previous one. Dense
--- frames stack handles on top of each other, where clicking can only ever
--- reach the topmost one.
function SB.CycleHandle(box, backwards)
    if not box then return false end
    local placed = PlacedHandles(box, box._msuf2PlacedHandleScratch)
    box._msuf2PlacedHandleScratch = placed
    local count = #placed
    if count == 0 then return false end
    local current = box._selectedHandle
    local index = 0
    for position = 1, count do
        if placed[position] == current then
            index = position
            break
        end
    end
    local nextIndex
    if backwards then
        nextIndex = (index <= 1) and count or (index - 1)
    else
        nextIndex = (index >= count) and 1 or (index + 1)
    end
    return SelectHandle(box, placed[nextIndex], "keyboard")
end

local function EnsurePickerPopup(box, picker)
    local popup = box._msuf2ElementPickerPopup
    if popup then return popup end
    if type(M.CreateMenuPopupPanel) == "function" then
        popup = M.CreateMenuPopupPanel(UIParent, { name = nil, glass = "popup" })
    else
        popup = PixelLayoutRegion(CreateFrame("Frame", nil, UIParent, "BackdropTemplate"))
        ApplyBackdrop(box, popup, { 0.014, 0.024, 0.050, 0.985 }, { 0.10, 0.22, 0.44, 0.80 })
    end
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:EnableMouse(true)
    popup:Hide()
    popup._rows = {}
    popup._anchor = picker
    box._msuf2ElementPickerPopup = popup
    return popup
end

--- The color dot and the single-line label both the picker button and its rows carry.
local function AddDotLabel(owner, rightInset)
    owner.dot = PixelLayoutRegion(owner:CreateTexture(nil, "ARTWORK"))
    owner.dot:SetSize(7, 7)
    owner.dot:SetPoint("LEFT", owner, "LEFT", 7, 0)
    owner.fs = PixelLayoutRegion(owner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    owner.fs:SetPoint("LEFT", owner.dot, "RIGHT", 7, 0)
    owner.fs:SetPoint("RIGHT", owner, "RIGHT", rightInset, 0)
    owner.fs:SetJustifyH("LEFT")
end

local function PickerRow(box, popup, index)
    local row = popup._rows[index]
    if row then return row end
    local T = Theme(box)
    row = PixelLayoutRegion(CreateFrame("Button", nil, popup))
    row:SetSize(190, 18)
    row:SetPoint("TOPLEFT", popup, "TOPLEFT", 6, -(6 + (index - 1) * 18))
    row.bg = PixelLayoutRegion(row:CreateTexture(nil, "BACKGROUND"))
    row.bg:SetAllPoints()
    row.bg:SetColorTexture(0, 0, 0, 0)
    AddDotLabel(row, -6)
    if T and T.StyleFontString then T.StyleFontString(row.fs, { 0.82, 0.88, 1.00, 1 }, 0) end
    row:SetScript("OnEnter", function(self) self.bg:SetColorTexture(0.10, 0.28, 0.42, 0.55) end)
    row:SetScript("OnLeave", function(self)
        self.bg:SetColorTexture(0.08, 0.22, 0.34, self._msuf2Selected and 0.62 or 0)
    end)
    popup._rows[index] = row
    return row
end

local function RefreshPickerPopup(box, popup)
    local placed = PlacedHandles(box, popup._placed)
    popup._placed = placed
    local count = #placed
    for index = 1, count do
        local handle = placed[index]
        local row = PickerRow(box, popup, index)
        local c = handle._color or { 0.70, 0.80, 1.00 }
        row.dot:SetColorTexture(c[1], c[2], c[3], 1)
        row.fs:SetText(HandleLabel(box, handle))
        row._msuf2Selected = handle == box._selectedHandle
        row.bg:SetColorTexture(0.08, 0.22, 0.34, row._msuf2Selected and 0.62 or 0)
        row:SetScript("OnClick", function()
            popup:Hide()
            SelectHandle(box, handle, "picker")
        end)
        row:Show()
    end
    for index = count + 1, #popup._rows do popup._rows[index]:Hide() end
    popup:SetSize(202, math.max(24, 12 + count * 18))
    return count
end

function SB.CreatePicker(box, parent)
    if not (box and parent) then return nil end
    if box._msuf2ElementPicker then return box._msuf2ElementPicker end
    local T = Theme(box)
    local picker = PixelLayoutRegion(CreateFrame("Button", nil, parent, "BackdropTemplate"))
    picker:SetSize(158, 20)
    PixelLayoutRegion(picker, "SetBackdrop", { bgFile = TEX_W8, edgeFile = TEX_W8, edgeSize = 1 })
    if picker.SetFrameLevel and parent.GetFrameLevel then
        picker:SetFrameLevel((parent:GetFrameLevel() or 0) + 82)
    end
    AddDotLabel(picker, -16)
    picker.caret = PixelLayoutRegion(picker:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    picker.caret:SetPoint("RIGHT", picker, "RIGHT", -6, 0)
    picker.caret:SetText("v")
    local helpers = M.PreviewHelpers or {}
    if helpers.StylePreviewPillButton then helpers.StylePreviewPillButton(picker, T, { fontField = "fs" }) end

    function picker:MSUF2Refresh()
        local handle = SelectedHandle(box)
        local c = handle and (handle._color or { 0.70, 0.80, 1.00 }) or { 0.30, 0.36, 0.46 }
        self.dot:SetColorTexture(c[1], c[2], c[3], handle and 1 or 0.55)
        self.fs:SetText(HandleLabel(box, handle))
    end

    picker:SetScript("OnClick", function(self)
        local popup = EnsurePickerPopup(box, self)
        if popup:IsShown() then
            popup:Hide()
            return
        end
        if RefreshPickerPopup(box, popup) == 0 then return end
        if type(M.ApplyPopupFramePriority) == "function" then M.ApplyPopupFramePriority(popup) end
        popup:ClearAllPoints()
        popup:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -3)
        popup:Show()
    end)
    picker:SetScript("OnHide", function()
        local popup = box._msuf2ElementPickerPopup
        if popup and popup.Hide then popup:Hide() end
    end)
    if M.AddTooltip then
        M.AddTooltip(picker, "Preview element",
            "Lists every element the preview placed, including those hidden behind another handle. Tab and Shift+Tab step through the same list.",
            { hook = true })
    end
    picker:MSUF2Refresh()
    box._msuf2ElementPicker = picker
    return picker
end

--- Compact previews are a reference strip, not an editing surface; the
--- selection chrome only belongs to the full canvas and the floating window.
function SB.SetShown(box, shown)
    -- Color Painter embeds the normal UF/GF preview renderers, but it is not
    -- an editing surface. Renderer refreshes may request their usual chrome;
    -- honor the per-preview owner flag so those refreshes cannot resurrect it.
    shown = shown == true and not (box and box._msuf2ColorPainterHideSelectionChrome == true)
    local bar = box and box._msuf2SelectionBar
    if bar then bar:SetShown(shown) end
    local picker = box and box._msuf2ElementPicker
    if picker then picker:SetShown(shown) end
    if not shown then
        local popup = box and box._msuf2ElementPickerPopup
        if popup and popup.Hide then popup:Hide() end
    end
end

SB.PlacedHandles = PlacedHandles
SB.SelectHandle = SelectHandle
return SB
