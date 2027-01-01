--- Shell/Menu2/MSUF_Menu2_PreviewSelectionBar.lua
--- Cold-path selection chrome shared by the Unit and Group frame previews.
---
--- Owns the surface that answers "what is selected and where is it": the
--- selection bar (element name, exact X/Y inputs, the frame's W/H, reset) and Tab cycling, which
--- reaches an overlapped handle that a click cannot.
---
--- Each preview owns its handles, offsets and section routing, so the surface
--- registers those as dependencies on its own box instead of this file reaching
--- into either preview.
local addonName, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/MSUF_Menu2_PreviewSelectionBar.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local SB = M.PreviewSelectionBar or {}
M.PreviewSelectionBar = SB

local TEX_W8 = "Interface\\Buttons\\WHITE8X8"
local floor = math.floor
local SWATCH_DEFAULT = { 0.70, 0.80, 1.00 }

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

--- Each surface decides which placed handles remain selectable.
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
    if not handle or handle._locked then return false end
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
    end
    local anchorEnabled = enabled and not handle._locked
    if anchorEnabled ~= quick.anchorEnabled then
        quick.anchorEnabled = anchorEnabled
        quick.anchor:SetEnabled(anchorEnabled)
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

-- What a field edits: the handle's identity, or with no handle the frame size provider's (a group frame's scope).
local function Identity(box, handle)
    if handle then return Call(box, "QuickIdentity", box, handle) end
    local frame = box._msuf2SelectionBar and box._msuf2SelectionBar.frameSize
    if frame and frame.Identity then return frame.Identity(box) end
end

local function SizeAccess(ui, setting)
    if not setting then return end
    local specs = M.EditorSpecs
    local access = specs.RowAccess(setting, specs.ScopeOf(ui, setting))
    if not access then return end
    local decl = access.decl
    local args = decl.row and decl.row[4]
    access.sizeGate = M.UnitEditorRows.CanWrite(setting, specs.ScopeOf(ui, setting))
    access.sizeLow = args and args[2] or decl.spec.min
    access.sizeHigh = args and args[3] or decl.spec.max
    return access
end

function SB.BindAuraSize(box, ui, part)
    if not box then return end
    box._msuf2AuraSize = nil
    if not part or part.key ~= "Buffs" and part.key ~= "Debuffs" then return end
    for _, setting in ipairs(part.settings) do
        local id = setting.control or ""
        if id:find("%.layout%.icon%-size$") or id:find("%.layout%.size$") then
            local access = SizeAccess(ui, setting)
            if access then access.sizeLane = part.key == "Buffs" and "buff" or "debuff" end
            box._msuf2AuraSize = access
            return
        end
    end
end

local function AuraSize(box, handle)
    local access = box._msuf2AuraSize
    if access and handle and (handle._fields and handle._fields.auraPreviewKind or handle._key) == access.sizeLane then return access end
end

-- Cache only the binding. Values and edit permissions always come from the current profile.
local function SizeRow(box, handle)
    local aura = AuraSize(box, handle)
    local ui, bar = box._msuf2TextEditor, box._msuf2SelectionBar
    if aura or not ui or not handle then return aura end
    local picked = handle._slotRegions and ui.inspectedSetting
    if bar.fontHandle ~= handle or bar.fontParts ~= ui.partByKey or bar.fontScope ~= ui.scope or bar.fontPick ~= picked then
        bar.fontHandle, bar.fontParts, bar.fontScope, bar.fontPick = handle, ui.partByKey, ui.scope, picked
        bar.fontAccess = SizeAccess(ui, M.EditorPreview.FontSizeSetting(ui, handle))
    end
    return bar.fontAccess
end

local function MatchesAxisTarget(box, edit)
    if edit.axis == "size" and edit.sizeRow ~= SizeRow(box, edit.handle) then return false end
    return edit.profile == MSUF_DB and edit.unit == box.key and box:IsVisible()
        and (edit.isSize and edit.handle == SizeHandle(box) and edit.scope == Identity(box, edit.handle)
            or not edit.isSize and MatchesSelectedTarget(box, edit.handle, edit.scope, edit.spec, edit.spell))
end

--- The frame-size provider (SB.SetFrameSize) answers while the frame is the selection: no element selected or inspected.
local function FrameProvider(box)
    local bar = box._msuf2SelectionBar
    if bar and bar.frameSize and not (SelectedHandle(box) or bar.inspectedStatus or box._msufGFSuspendedSelectionKey) then
        return bar.frameSize
    end
end

local function ShowValue(controls, value, enabled, editing)
    if editing ~= controls.edit then controls.edit:SetText(tostring(value)) end
    enabled = enabled and not ConfigLocked()
    controls.edit:SetEnabled(enabled)
    controls.minusButton:SetEnabled(enabled)
    controls.plusButton:SetEnabled(enabled)
    controls:SetAlpha(enabled and 1 or 0.45)
end

-- Keep the frame fields' space reserved to avoid moving the preview on selection.
-- Only the whole frame has width and height. Never show two blank inputs for an element.
local function ShowFrameAxis(controls, frame, value, enabled, editing)
    local text = frame and tostring(value) or ""
    local on = frame ~= nil and enabled == true and not ConfigLocked()
    if controls.shownOn == on and (editing == controls.edit or controls.edit:GetText() == text) then return end
    controls.shownOn = on
    controls:SetShown(frame ~= nil)
    ShowValue(controls, text, on, editing)
end

local function Focused(edit)
    return edit and edit._msuf2Focused and edit
end

-- A specific selection names the bar even when frame dimensions are available.
local function PaintLabel(box, bar, text, color)
    if not text and bar.frameLabel == "Size" and not bar.partOff then
        local scope = bar.frameSize and bar.frameSize.Scope and bar.frameSize.Scope(box)
        text = scope and M.Format("Size (only %s)", M.CopyPlan.Label(scope)) or Tr(box, "Size")
    elseif not text and bar.partName then
        text = Tr(box, bar.partName)
        if bar.partOff then text = text .. " " .. Tr(box, "(off)") end
    elseif not text and bar.frameLabel then
        text = Tr(box, bar.frameLabel)
    end
    bar.label:SetText(text or HandleLabel(box, nil))
    -- Moving between regions usually changes only the caption.
    local tint = text and color or false
    if bar.labelTint == tint and (not tint or tint == SWATCH_DEFAULT) then return end
    bar.labelTint = tint
    if text then
        bar.swatch:SetColorTexture(color[1], color[2], color[3], 1)
        bar.label:SetTextColor(0.90, 0.94, 1.00, 1)
    else
        bar.swatch:SetColorTexture(0.30, 0.36, 0.46, 0.55)
        bar.label:SetTextColor(0.55, 0.62, 0.74, 0.90)
    end
end

-- A frame-size provider with Reset (the unit frame) makes the frame's bar a size bar: Width, Height and Reset size in the slot X/Y
-- leave free; the bar still names what is selected (a region mark's title).
local function SizeCaption(box, controls, text)
    controls.title:SetText(Tr(box, text))
    local w = math.max(8, math.ceil(controls.title:GetStringWidth()) + 2)
    controls.titleHolder:SetWidth(w)
    controls:SetWidth(controls.baseWidth + w - 8)
end
local function PlaceText(value) return (("%.1f"):format(value):gsub("%.0$", "")) end
-- Build X and Y beside Width and Height for the first frame that provides them.
local function BuildPlace(box, bar)
    local place = {}
    local function Commit(axis, raw)
        local frame = FrameProvider(box)
        local value = raw and tonumber((raw:gsub(",", ".")))
        -- The field rounds: text left as it was shown keeps the exact offset.
        if value and frame and frame.ReadPlace then
            local x, y = frame.ReadPlace(box)
            if raw == PlaceText(axis == "x" and x or y) then value = nil end
        end
        if value and value >= -4096 and value <= 4096 and frame and frame.WritePlace and not ConfigLocked() then
            frame.WritePlace(box, axis, value)
        end
        SB.Refresh(box)
    end
    local provider = { Commit = Commit }
    function provider.Step(axis, delta)
        local frame = FrameProvider(box)
        if not (frame and frame.ReadPlace) then return end
        local x, y = frame.ReadPlace(box)
        Commit(axis, tostring((axis == "x" and x or y) + delta))
    end
    function provider.Tab(axis, back)
        if axis == "x" and back then return SB.FocusFrameSize(box, true) end
        local edit = axis == "x" and place.y.edit or back and place.x.edit
        if edit and edit:IsVisible() and edit:IsEnabled() then edit:SetFocus() end
    end
    local _, x = SB.BuildAxis(box, bar, "x", "X", bar.axisH, 12, provider)
    local _, y = SB.BuildAxis(box, bar, "y", "Y", x, 12, provider)
    place.x, place.y = x, y
    -- Room for a sign, four digits and a decimal ("-1234.5"); the bar's other fields keep their size.
    for _, controls in ipairs({ x, y }) do
        controls:SetWidth(controls:GetWidth() + 16)
        controls.edit:SetWidth(60)
        controls.edit:SetMaxLetters(7)
    end
    return place
end
-- Keep both offsets on the same row as the size fields when they fit.
local function FitPlace(bar)
    local place, width = bar.place, bar:GetWidth()
    local fields = place.on and width >= 46 + bar.axisW:GetWidth() + bar.axisH:GetWidth() + place.x:GetWidth() + place.y:GetWidth()
    place.x:SetShown(fields)
    place.y:SetShown(fields)
end
local function PaintPlace(box, bar, frame, enabled)
    local place = bar.place
    local on = frame ~= nil and frame.ReadPlace ~= nil
    if on and not place then place = BuildPlace(box, bar) bar.place = place end
    if not place then return end
    place.on = on
    for _, controls in ipairs({ place.x, place.y }) do
        local edit = controls.edit
        if edit._msuf2Focused and (not on or edit.unit ~= box.key) then
            edit._msuf2Focused = nil
            edit:ClearFocus()
        end
    end
    if on then
        local x, y = frame.ReadPlace(box)
        ShowValue(place.x, PlaceText(x), enabled, Focused(place.x.edit))
        ShowValue(place.y, PlaceText(y), enabled, Focused(place.y.edit))
    end
    FitPlace(bar)
end
local function PaintSizeBar(box, bar, frame, enabled)
    local on = frame ~= nil and frame.Reset ~= nil
    local reset = bar.resetButton
    if bar.sizeLook ~= on then
        bar.sizeLook = on
        for _, controls in ipairs({ bar.axisW, bar.axisH }) do controls.baseWidth = controls.baseWidth or controls:GetWidth() end
        SizeCaption(box, bar.axisW, on and "Width" or "W")
        SizeCaption(box, bar.axisH, on and "Height" or "H")
        local T = Theme(box)
        if reset and T then
            T.SetTranslatedText(reset._msuf2Label, Tr(box, on and "Reset size" or "Reset position"))
            if T.FitButtonWidth then T.FitButtonWidth(reset, 60, 160) end
        end
        bar:LayoutFields()
    end
    PaintPlace(box, bar, on and frame or nil, enabled)
    if not on then return end
    if reset then
        local want = enabled == true and not ConfigLocked()
        reset:Show()
        -- A part switch paints the bar again: a button that keeps its state is not repainted.
        if reset:IsEnabled() ~= want then reset:SetEnabled(want) end
        reset:SetAlpha(1)
    end
end

local function ReadSize(box, handle)
    local access = SizeRow(box, handle)
    if access then
        local value = access.get()
        if access.sizeLow == 0 and value and value < 6 then
            value = M.EditorPreview.PaintedFontSize(box, handle) or value
        end
        return value, access.sizeLow, access.sizeHigh, access.enabled() and (not access.sizeGate or access.sizeGate())
    end
    return Call(box, "ReadStatusSize", box, handle)
end

function SB.Refresh(box)
    local bar = box and box._msuf2SelectionBar
    if not bar then return end
    local handle = SelectedHandle(box)
    -- A region mark (a part without a handle) gives way to whatever the bar names now.
    if M.EditorPreview then M.EditorPreview.RefreshMark(box) end
    local named, movable = NamedHandle(box, bar, handle), Movable(box, handle)
    local sizeHandle = bar.editSize and SizeHandle(box)
    local size, sizeEnabled
    if sizeHandle then
        local value, _, _, enabled = ReadSize(box, sizeHandle)
        size, sizeEnabled = value, enabled
    end
    if size and not named then named = sizeHandle end
    local frame = FrameProvider(box)
    local width, height, frameEnabled
    if frame then
        width, height, frameEnabled = frame.Read(box)
        if not (width and height) then frame = nil end
    end
    local editing = Focused(bar.editX) or Focused(bar.editY) or Focused(bar.editSize) or Focused(bar.editW) or Focused(bar.editH)
    if editing and not MatchesAxisTarget(box, editing) then
        editing._msuf2Focused, editing.profile, editing.handle = nil, nil, nil
        editing:ClearFocus()
        editing = nil
    end
    -- A part named by SB.NamePart keeps its name until a handle takes the selection, as the region mark does.
    if handle or bar.inspectedStatus then bar.partName, bar.partOff = nil, nil end
    bar.labelFree, bar.frameLabel = not named, frame and frame.label
    if frame and frame.Reset then bar.frameLabel = "Size" end
    local lane = AuraSize(box, named)
    local label = lane and Tr(box, lane.sizeLane == "buff" and "Buffs" or "Debuffs") or named and HandleLabel(box, named)
    PaintLabel(box, bar, label, named and named._color or SWATCH_DEFAULT)
    if not editing or editing.isSize then
        local x, y
        if movable then x, y = ReadOffsets(box, handle) end
        bar.editX:SetText(movable and tostring(Round(box, x)) or "")
        bar.editY:SetText(movable and tostring(Round(box, y)) or "")
    end
    local editable = handle ~= nil and not handle._locked
    bar:MSUF2SetEnabled(editable and not ConfigLocked(), frame ~= nil, bar.axisW ~= nil and frame ~= nil and frame.Reset ~= nil)
    if editable and not movable then bar:MSUF2SetAxesEnabled(false) end
    if bar.axisW then
        ShowFrameAxis(bar.axisW, frame, width, frameEnabled, editing)
        ShowFrameAxis(bar.axisH, frame, height, frameEnabled, editing)
    end
    if bar.editSize then
        local shown = size ~= nil
        local step = bar.axisSize
        if step:IsShown() ~= shown then step:SetShown(shown) end
        if shown then ShowValue(step, size, sizeEnabled, editing) end
    end
    local aura = size and AuraSize(box, sizeHandle) ~= nil or false
    if aura ~= (bar.auraSizeShown or false) then
        bar.auraSizeShown = aura
        bar:LayoutFields()
    end
    local text = size and not aura and Call(box, "ReadSample", box, sizeHandle) or nil
    local sample = bar.sampleButton
    if text and sample == false then sample = SB.CreateSampleButton(box, bar) bar.sampleButton = sample end
    if sample then
        if (text ~= nil) ~= sample:IsShown() then sample:SetShown(text ~= nil) end
        if text and text ~= sample.shownText then
            sample.shownText = text
            sample:SetText(string.format(Tr(box, "Sample: %s"), text))
        end
        if text then sample:SetEnabled(not ConfigLocked()) end
    end
    if bar.axisW and (frame ~= nil and frame.Reset ~= nil or bar.sizeLook) then PaintSizeBar(box, bar, frame, frameEnabled) end
    RefreshQuick(box, bar.quick, handle)
    bar:MSUF2SetSelected(movable)
    if movable and handle ~= bar._msuf2AttentionHandle then bar:MSUF2PulseAxes() end
    bar._msuf2AttentionHandle = movable and handle or nil
end

local function ReadAxis(box, axis)
    if axis == "size" then return ReadSize(box, SizeHandle(box)) end
    local frame = FrameProvider(box)
    if frame then
        local width, height, enabled = frame.Read(box)
        local lo, hi = frame.Limits(axis)
        return axis == "w" and width or height, lo, hi, enabled
    end
end

local function FontStep(box, handle, access, value)
    local ui = box._msuf2TextEditor
    local mod, scope = ui.mod, ui.scope
    local name = HandleLabel(box, handle)
    if handle._slotRegions and ui.inspectedSetting and ui.inspectedSetting.textSlot then
        name = M.UnitEditorRows.SlotLabel(ui.inspectedSetting.textSlot, name)
    end
    local before = ReadSize(box, handle)
    if access.sizeLow == 0 then
        if access.get() == 0 then before = M.Tr("Inherited") .. " (" .. before .. ")" end
        if value == 0 then value = M.Tr("Inherited") end
    end
    return M.HistoryStepLabel(function() return M.EditorSpecs.ScopeLabel(mod, scope) end,
        M.Format("%s - %s", name, M.Tr("Font size")), value, nil, before)
end

local function WriteAxis(box, axis, value)
    if axis == "size" then
        local handle = SizeHandle(box)
        local access = SizeRow(box, handle)
        if not access then return Call(box, "WriteStatusSize", box, handle, value) end
        if access.sizeLane then return access.write(value) end
        access.write(value, FontStep(box, handle, access, value))
        return box._msuf2TextEditor:RefreshSelection()
    end
    FrameProvider(box).Write(box, axis, value)
end

local function CommitAxis(box, axis, raw)
    local handle = SelectedHandle(box)
    local value = tonumber(raw)
    if axis ~= "x" and axis ~= "y" then
        local current, lo, hi, enabled = ReadAxis(box, axis)
        if enabled and current and value and not ConfigLocked() and box:IsVisible() then
            -- Zero explicitly restores the inherited font. The renderer never draws a glyph smaller than six.
            if axis == "size" and lo == 0 and value ~= 0 then lo = 6 end
            value = math.max(lo, math.min(hi, Round(box, value)))
            if current ~= value then WriteAxis(box, axis, value) end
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
    if axis ~= "x" and axis ~= "y" then
        local size = ReadAxis(box, axis)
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

-- X/Y pulse when a new element is selected (MSUF2PulseAxes); the other fields never do and build none of it.
local function AddPulse(controls, T)
    local titleHolder = controls.titleHolder
    local attention = PixelLayoutRegion(controls:CreateTexture(nil, "BACKGROUND"))
    attention:SetAllPoints(controls)
    attention:SetColorTexture(0.18, 0.70, 1.00, 0.32)
    attention:SetAlpha(0)
    attention:Hide()
    controls.attention = attention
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
end

-- Size links and Tab land on a replaceable value. An off frame keeps its ordinary inspector controls.
function SB.FocusFrameSize(box, height)
    local bar = box and box._msuf2SelectionBar
    local input = bar and (height and bar.editH or bar.editW)
    if not input or not input:IsVisible() or not input:IsEnabled() or ConfigLocked() or not FrameProvider(box) then return end
    input:SetFocus()
    input:HighlightText()
end

-- Tab goes on from the frame's Height to its own X.
local function FocusPlace(bar)
    if bar.place and bar.place.x:IsVisible() then bar.place.x.edit:SetFocus() end
end

-- A first mouse release can move the caret after focus. Later clicks
-- within the same edit should still let the user position the caret.
local function SelectValue(edit)
    edit._selectOnRelease = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
    edit._msuf2StartText = edit:GetText()
    edit:HighlightText()
end
local function FinishSelection(edit, button)
    if edit._selectOnRelease and button == "LeftButton" then
        edit._selectOnRelease = nil
        if edit:HasFocus() then edit:HighlightText() end
    end
end
function SB.BindNumberSelection(edit)
    edit:HookScript("OnEditFocusGained", SelectValue)
    edit:HookScript("OnMouseUp", FinishSelection)
    edit._msuf2CommitOnPointer = true -- a press on another control saves the typed number (Theme CommitFocusedInput)
end
-- The base of a step from a focused field: the number typed into it, nil while it still shows the saved one, false for no number.
local function TypedNumber(edit)
    local text = edit:GetText()
    if text == edit._msuf2StartText then return nil end
    return tonumber((text:gsub(",", "."))) or false
end
local function BuildAxis(box, bar, axis, caption, anchor, gap, provider)
    local T = Theme(box)
    local colors = (T and T.colors) or {}
    local controls = PixelLayoutLeaf(CreateFrame("Frame", nil, bar))
    controls:SetSize(98, 18)
    controls:SetPoint("LEFT", anchor, "RIGHT", gap, 0)

    local function FinishAxis(self, submit, value)
        if not self._msuf2Focused then return end
        local valid = submit and (provider and self.unit == box.key and self.profile == MSUF_DB and box:IsVisible()
            or not provider and MatchesAxisTarget(box, self))
        self._msuf2Focused, self.profile, self.handle = nil, nil, nil
        value = value or self:GetText()
        if provider then provider.Commit(axis, valid and value or nil)
        elseif valid then CommitAxis(box, axis, value) else SB.Refresh(box) end
    end
    -- A step from the field's own + or - is saved once with the number typed into it. False: there is none, step the saved value.
    local function StepTyped(edit, delta)
        if not edit._msuf2Focused then return false end
        local typed = TypedNumber(edit)
        if typed == false then return true end -- stays in the field until corrected or cancelled, as on a slider
        if typed then FinishAxis(edit, true, tostring(typed + delta))
        else edit._msuf2Focused, edit.profile, edit.handle = nil, nil, nil end
        edit:ClearFocus()
        return typed ~= nil
    end

    local function StepButton(delta, glyph)
        local btn = PixelLayoutLeaf(CreateFrame("Button", nil, controls))
        btn:SetSize(18, 18)
        local bg = PixelLayoutLeaf(btn:CreateTexture(nil, "BACKGROUND"))
        bg:SetAllPoints()
        bg:SetColorTexture(0.030, 0.070, 0.115, 0.94)
        MSUF.BorderStyles.PaintLineBorder(btn, 0.086, 0.149, 0.227, 0.85)
        btn.fs = PixelLayoutLeaf(btn:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
        btn.fs:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn.fs:SetText(glyph)
        -- Same control role as the axis value and checkbox labels.
        if T and T.ApplyMenuFont then T.ApplyMenuFont(btn.fs, 0, "control") end
        btn:SetScript("OnClick", function()
            if StepTyped(controls.edit, delta) then return end
            -- Settle another field's draft before reading the frame's position or resizing it.
            M.Theme.CommitFocusedInput()
            if provider then provider.Step(axis, delta) else StepAxis(box, axis, delta) end
        end)
        return btn
    end

    local minus = StepButton(-1, "-")
    local titleHolder = PixelLayoutLeaf(CreateFrame("Frame", nil, controls))
    titleHolder:SetPoint("LEFT", controls, "LEFT", 0, 0)
    minus:SetPoint("LEFT", titleHolder, "RIGHT", 4, 0)
    titleHolder:SetSize(8, 18)
    local title = PixelLayoutLeaf(titleHolder:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    -- Centred without a width: "W" is wider than the 8 unit slot and was cut.
    title:SetPoint("CENTER", titleHolder, "CENTER", 0, 0)
    title:SetJustifyH("CENTER")
    title:SetText(caption)
    if T and T.StyleFontString then T.StyleFontString(title, colors.muted or { 0.62, 0.70, 0.82, 1 }, 0, box._msuf2SmartEditor and "editorTile") end
    local edit = PixelLayoutRegion(CreateFrame("EditBox", nil, controls, "InputBoxTemplate"))
    edit:SetPoint("LEFT", minus, "RIGHT", 3, 0)
    edit:SetSize(44, 18)
    edit:SetAutoFocus(false)
    edit:SetJustifyH("RIGHT")
    edit.axis = axis
    edit.isSize = axis ~= "x" and axis ~= "y"
    if edit.isSize then edit:SetNumeric(true) end
    edit:SetMaxLetters(provider and 6 or edit.isSize and 3 or 6)
    -- Slim insets keep a signed/fractional offset ("-123.5") inside the 44 box.
    if edit.SetTextInsets then edit:SetTextInsets(2, 3, 0, 0) end
    if T and T.SkinEditBox then T.SkinEditBox(edit) end
    -- Compact 18/22 axis keeps its height; the value uses the checkbox role.
    if T and T.ApplyMenuFont then T.ApplyMenuFont(edit, 0, box._msuf2SmartEditor and "editorTile" or "control") end
    edit:SetScript("OnEditFocusGained", function(self)
        self.handle, self.profile, self.unit = self.isSize and SizeHandle(box) or SelectedHandle(box), MSUF_DB, box.key
        self.scope, self.spec, self.spell = Identity(box, self.handle)
        if axis == "size" then self.sizeRow = SizeRow(box, self.handle) end
        self._msuf2Focused = true
    end)
    SB.BindNumberSelection(edit)
    edit:SetScript("OnEscapePressed", function(self)
        FinishAxis(self, false)
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(self)
        FinishAxis(self, true)
        self:ClearFocus()
    end)
    edit:SetScript("OnEditFocusLost", function(self) FinishAxis(self, true) end)
    edit:SetScript("OnTabPressed", function(self)
        if provider then
            FinishAxis(self, true)
            self:ClearFocus()
            provider.Tab(axis, IsShiftKeyDown())
            return
        end
        local valid, handle, back = MatchesAxisTarget(box, self), self.handle, IsShiftKeyDown()
        FinishAxis(self, true)
        self:ClearFocus()
        if not valid or ConfigLocked() then return end
        if axis == "w" or axis == "h" then
            if (axis == "h") == back then SB.FocusFrameSize(box, axis == "w") elseif axis == "h" then FocusPlace(bar) end
            return
        end
        if not handle or handle ~= SelectedHandle(box) then return end
        local other
        if axis == "x" and not back or axis == "size" and back then other = bar.editY
        elseif axis == "y" then other = back and bar.editX or bar.editSize end
        if other and other:IsVisible() and other:IsEnabled() then
            other:SetFocus()
            other:HighlightText()
        end
    end)
    local plus = StepButton(1, "+")
    plus:SetPoint("LEFT", edit, "RIGHT", 3, 0)
    controls.minusButton, controls.plusButton = minus, plus
    controls.titleHolder, controls.title, controls.edit = titleHolder, title, edit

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

    if axis == "x" or axis == "y" then AddPulse(controls, T) end
    return edit, controls
end

SB.BuildAxis = BuildAxis
SB.ShowValue = ShowValue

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

-- A number typed for one profile or element never lands in the next.
local function MatchesQuickTarget(box, edit)
    return MSUF.ProfileRuntime.IsCurrentIdentity(edit.profile)
        and MatchesSelectedTarget(box, edit.handle, edit.scope, edit.spec, edit.spell)
end

local function StepQuickSize(box, step)
    local handle = SelectedHandle(box)
    if not handle then return end
    local edit, typed = box._msuf2SelectionBar.quick.size, nil
    if edit.handle then
        if MatchesQuickTarget(box, edit) then typed = TypedNumber(edit) end
        if typed == false then return end
        -- The step saves the result once: the blur must not write the field.
        edit.handle = nil
        edit:ClearFocus()
    end
    local row, size = Call(box, "ReadQuick", box, handle)
    if size then WriteQuickSize(box, handle, row, size, (typed or size) + step) end
    SB.Refresh(box)
end

local function BindQuickSize(box, edit)
    edit:SetScript("OnEditFocusGained", function(self)
        local handle = SelectedHandle(box)
        self.handle = handle
        self.profile = MSUF.ProfileRuntime.Identity()
        if handle then self.scope, self.spec, self.spell = Call(box, "QuickIdentity", box, handle) end
    end)
    SB.BindNumberSelection(edit)
    edit:SetScript("OnEscapePressed", function(self)
        self.handle = nil
        self:ClearFocus()
    end)
    edit:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:SetScript("OnEditFocusLost", function(self)
        local handle, matches = self.handle, MatchesQuickTarget(box, self)
        self.handle, self.profile = nil, nil
        self:GetParent().shownSize = nil
        if matches then
            local row, size = Call(box, "ReadQuick", box, handle)
            WriteQuickSize(box, handle, row, size, self:GetText())
        end
        SB.Refresh(box)
    end)
end

local function OpenQuickAnchor(box, button)
    local handle = SelectedHandle(box)
    if not handle or handle._locked or ConfigLocked() then return end
    local row, _, anchor, values = Call(box, "ReadQuick", box, handle)
    if not (row and values) then return end
    local scope, spec, spell = Call(box, "QuickIdentity", box, handle)
    local profile = MSUF.ProfileRuntime.Identity()
    M.Widgets.OpenDropdown(button, values, anchor, function(value)
        if ConfigLocked() or not MSUF.ProfileRuntime.IsCurrentIdentity(profile)
            or not MatchesSelectedTarget(box, handle, scope, spec, spell) then return end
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
    -- Its own - and + take the typed number themselves (Theme CommitFocusedInput leaves it to them).
    edit._msuf2ControlPartOf, quick.editBox, quick.minusButton, quick.plusButton = quick, edit, minus, plus
    quick:Hide()
    return quick
end

local function CreateSnapToggle(box, bar, helpers, inside)
    local toggle = QuickButton(box, bar, "", 96)
    toggle:SetPoint("BOTTOMRIGHT", bar, inside and "BOTTOMRIGHT" or "TOPRIGHT", -12, 12)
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
    if M.AddTooltip then M.AddTooltip(toggle, "Grid and snap", "Hold Alt to place freely.", { hook = true }) end
    return toggle
end

-- Steps a status icon's sample variant (faction, marker) in the preview; nothing is saved.
SB.CreateSnapToggle = CreateSnapToggle
local SAMPLE_WIDTH = 124
function SB.CreateSampleButton(box, bar)
    local button = QuickButton(box, bar, "", SAMPLE_WIDTH)
    button:SetPoint("LEFT", bar.axisSize, "RIGHT", 8, 0)
    button:Hide()
    button:SetScript("OnClick", function()
        local handle = SizeHandle(box)
        if handle then
            Call(box, "CycleSample", box, handle)
            SB.Refresh(box)
        end
    end)
    if M.AddTooltip then
        M.AddTooltip(button, "Sample icon", "Steps the preview through this icon's variants. Only the preview changes; no setting is saved.",
            { hook = true })
    end
    return button
end

-- "Open settings" is the Suite's: its previews read bar.openButton (DropOpenSettings hides it where a click already selects the part)
-- and show it when they pass an OpenSettings dep. The editors pass OpenSettings = false: no button, and Reset keeps the corner.
local function OpenButton(box, bar, btn)
    btn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -3)
    btn:SetScript("OnClick", function()
        local handle = SelectedHandle(box)
        if handle then Call(box, "OpenSettings", box, handle, "selectionbar") end
    end)
    btn:SetShown(DepFn(box, "OpenSettings") ~= nil)
    if M.AddTooltip then
        M.AddTooltip(btn, "Open settings", "Jumps to the options section that owns the selected preview element.", { hook = true })
    end
    return btn
end

-- Two fields at their selected size, each behind a 12 gap: X/Y's slot, and the room W/H take.
local AXIS_PAIR_WIDTH = 244

local function FollowWidth(bar)
    if bar._msuf2FollowsWidth then return end
    bar._msuf2FollowsWidth = true
    bar:HookScript("OnSizeChanged", function(self, width)
        if self.fieldWidth == width then return end
        self.fieldWidth = width
        self:LayoutFields()
        if self.place then FitPlace(self) end
    end)
end

local function AttachBarTooltips(box, bar, resetBtn, editX, editY)
    if not M.AddTooltip then return end
    M.AddTooltip(resetBtn, function() return bar.sizeLook and "Reset size" or "Reset position" end, function()
        return bar.sizeLook and "Puts this frame back to its default width and height." or "Puts the selected part back to its default position."
    end, { hook = true })
    M.AddTooltip(editX, "X", "Moves the selected part left or right. Positive values move right. Arrow keys and dragging move it too.",
        { hook = true })
    M.AddTooltip(editY, "Y", "Moves the selected part up or down. Positive values move up. Arrow keys and dragging move it too.",
        { hook = true })
    if bar.editSize then
        M.AddTooltip(bar.editSize, "Size", "0 = default size.", { hook = true, enabled = function()
            local access = SizeRow(box, SizeHandle(box))
            return access and access.sizeLow == 0
        end })
    end
    M.AddTooltip(bar, "Preview bar",
        "Click an element to position it, press Tab to cycle overlapping items, or Ctrl+wheel to zoom.",
        { hook = true, enabled = function() return not (SelectedHandle(box) or FrameProvider(box)) end })
end

-- Reset position: the selected handle goes back to its default offset.
local function ResetSelectedOffset(box)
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
end

-- The size bar's Reset puts the frame's width and height back; otherwise Reset puts the selected part's offset back.
local function ResetClicked(box, bar)
    local frame = bar.sizeLook and FrameProvider(box)
    if not frame then return ResetSelectedOffset(box) end
    if ConfigLocked() then return end
    frame.Reset(box)
    SB.Refresh(box)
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
    label:SetPoint("LEFT", swatch, "RIGHT", T and T.spacing and T.spacing.sm or 8, 0)
    label:SetJustifyH("LEFT")
    label:SetWidth(132)
    if label.SetMaxLines then label:SetMaxLines(1) end
    if T and T.StyleFontString then T.StyleFontString(label, colors.text or { 1, 1, 1, 1 }, 0, box._msuf2SmartEditor and "editorLabel") end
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
    bar.sampleButton = false -- built on the first status icon that has variants, so a cold open does not pay for it
    function bar:LayoutFields()
        local width = self:GetWidth()
        -- Width alone decides how many rows the editor reserves. Its canvas
        -- is anchored to this bar, even during an overlap choice. Size and
        -- sample controls share the slot reserved for W/H.
        local sizeWidth = self.axisSize and self.axisSize:GetWidth() + 8 or 0
        if DepFn(box, "ReadSample") then sizeWidth = sizeWidth + SAMPLE_WIDTH + 8 end
        local extra = math.max(self.reserveFrameSize and AXIS_PAIR_WIDTH or 0, sizeWidth)
        local wrap = box._msuf2SmartEditor or self.editorNarrow or width < 580 + extra
        local wrapFrame = self.reserveFrameSize and width < 250 + AXIS_PAIR_WIDTH
        local wrapSize = self.axisSize and width < 250 + sizeWidth
        local rows = (wrap and 1 or 0) + ((wrapFrame or wrapSize) and 1 or 0)
        self:SetHeight((withQuick and 48 or 24) + 26 * rows)
        -- Before the anchors settle, a cached bar may still have the
        -- default frame width. Keep its title legible on that first paint.
        self.label:SetWidth(wrap and width >= 250 and math.min(260, width - 210) or 132)
        self.axisX:ClearAllPoints()
        if wrap then self.axisX:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -26)
        else self.axisX:SetPoint("LEFT", self.label, "RIGHT", 6, 0) end
        if self.reserveFrameSize then
            self.axisW:ClearAllPoints()
            if wrapFrame then self.axisW:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -52)
            -- Past X/Y's slot, not Y's edge: X/Y grow with a selected element and W/H stay put.
            else self.axisW:SetPoint("LEFT", self.axisX, "LEFT", self.sizeLook and 0 or AXIS_PAIR_WIDTH, 0) end
        end
        if self.axisSize then
            self.axisSize:ClearAllPoints()
            if self.auraSizeShown and not wrapSize then
                if wrap then self.axisSize:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -26)
                else self.axisSize:SetPoint("LEFT", self.label, "RIGHT", 6, 0) end
                self.axisX:ClearAllPoints()
                self.axisX:SetPoint("LEFT", self.axisSize, "RIGHT", 10, 0)
            elseif wrapSize then self.axisSize:SetPoint("TOPLEFT", self, "TOPLEFT", 10, -26 * rows)
            else self.axisSize:SetPoint("LEFT", self.axisY, "RIGHT", 8, 0) end
        end
    end
    if bar.editSize then FollowWidth(bar) end

    local function BarButton(text, width, opts)
        local btn = (T and T.Button and T.Button(bar, text, width, 18, opts))
            or PixelLayoutRegion(CreateFrame("Button", nil, bar, "BackdropTemplate"))
        if T and T.CenterButtonLabel then T.CenterButtonLabel(btn) end
        return btn
    end
    local openBtn = box._msuf2SelectionDeps.OpenSettings ~= false and OpenButton(box, bar, BarButton("Open settings", 110)) or nil
    local resetBtn = BarButton("Reset position", 60, { history = true })
    if T and T.FitButtonWidth then T.FitButtonWidth(resetBtn, 60, 160) end
    if openBtn and openBtn:IsShown() then resetBtn:SetPoint("RIGHT", openBtn, "LEFT", -6, 0)
    else resetBtn:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -8, -3) end
    resetBtn:SetScript("OnClick", function() ResetClicked(box, bar) end)
    bar.openButton, bar.resetButton = openBtn, resetBtn
    AttachBarTooltips(box, bar, resetBtn, editX, editY)
    -- A surface with no position to go back to passes ResetOffsets = false (the castbar grips): the button stays hidden.
    if box._msuf2SelectionDeps.ResetOffsets == false then resetBtn:Hide() bar.resetButton = nil end

    local function Shade(widget, enabled)
        if widget.SetEnabled then widget:SetEnabled(enabled) end
        if widget.SetAlpha then widget:SetAlpha(enabled and 1 or 0.45) end
    end
    local function ShadeAxis(controls, on)
        Shade(controls.edit, on)
        controls:SetAlpha(on and 1 or 0.45)
        controls.minusButton:SetEnabled(on)
        controls.plusButton:SetEnabled(on)
    end
    function bar:MSUF2SetAxesEnabled(enabled)
        enabled = enabled == true
        ShadeAxis(stepX, enabled)
        ShadeAxis(stepY, enabled)
    end

    -- frameSelected: the frame provider answers, so no element offset is there to reset. sizeBar: the frame's size bar shows its
    -- Reset size button (PaintSizeBar), so it is left as it is, not greyed and hidden first.
    function bar:MSUF2SetEnabled(enabled, frameSelected, sizeBar)
        enabled = enabled == true
        if self.openButton then Shade(self.openButton, enabled) end
        if self.resetButton and not sizeBar then
            Shade(self.resetButton, enabled)
            self.resetButton:SetShown(not frameSelected)
        end
        -- The size bar's W/H take the hint's place; X/Y follow the selection on their own (a size bar hid the hint, not X/Y).
        local hint = frameSelected == true and not sizeBar
        if self.positionHint and self.positionHint:IsShown() ~= hint then self.positionHint:SetShown(hint) end
        if self.positionHint and self.axisX:IsShown() == (frameSelected == true) then
            self.axisX:SetShown(not frameSelected)
            self.axisY:SetShown(not frameSelected)
        end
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

--- Gives the bar the frame's own W/H fields beside X/Y. The provider is
--- { label, Read(box) -> width, height, enabled; Limits(axis) -> min, max; Write(box, axis, value) } for axis "w" or "h",
--- optionally Identity(box) -> what a typed value belongs to (a value typed for one frame never lands on another) and
--- Scope(box) -> the one frame it sizes, which the bar then names;
--- ReadPlace(box) -> x, y and WritePlace(box, axis, value) add the frame's own X/Y fields.
--- it answers while the frame is the selection. false keeps W/H in place but off, nil removes them. The caller refreshes the bar.
function SB.SetFrameSize(box, provider)
    local bar = box and box._msuf2SelectionBar
    if not bar then return end
    bar.frameSize = provider or nil
    local shown = provider ~= nil
    if shown and not bar.axisW then
        -- Use exactly the inactive X/Y slot. W/H and element positions never change anchors on selection.
        local hint = PixelLayoutRegion(bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
        hint:SetPoint("LEFT", bar.axisX, "LEFT", 0, 0)
        hint:SetJustifyH("LEFT")
        hint:SetWordWrap(false)
        local theme = Theme(box)
        if theme and theme.StyleFontString then theme.StyleFontString(hint, theme.colors.muted, 0) end
        hint:SetText(Tr(box, "X/Y: Move & resize (top right)"))
        if hint:GetStringWidth() > AXIS_PAIR_WIDTH - 12 then hint:SetText("X/Y  ›  " .. Tr(box, "Move & resize")) end
        hint:SetWidth(AXIS_PAIR_WIDTH - 12)
        hint:Hide()
        bar.positionHint = hint
        bar.editW, bar.axisW = BuildAxis(box, bar, "w", "W", bar.axisY, 12)
        bar.editH, bar.axisH = BuildAxis(box, bar, "h", "H", bar.axisW, 12)
        if M.AddTooltip then
            M.AddTooltip(bar.editW, "Frame width", "Sets the width of this frame, the same value as Edit Mode's size field.", { hook = true })
            M.AddTooltip(bar.editH, "Frame height", "Sets the height of this frame, the same value as Edit Mode's size field.", { hook = true })
        end
        FollowWidth(bar)
    elseif not bar.axisW or bar.reserveFrameSize == shown then
        return
    end
    bar.reserveFrameSize = shown
    bar:LayoutFields()
end

--------------------------------------------------------------------------
-- Selection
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

-- The selection goes and nothing else: the surface repaints and refreshes the bar once. For a part pick that has no handle, whose own
-- refresh follows (SelectHandle would refresh the bar three times).
function SB.Deselect(box)
    local bar = box._msuf2SelectionBar
    if bar then bar.inspectedStatus = nil end
    return Call(box, "SelectHandle", box, nil)
end

--- A part the surface picked that has no handle of its own: the bar names it (X/Y and Reset stay off) until a handle takes the
--- selection; nil drops the name. The Suite's editor pages call it for their parts without a preview handle.
function SB.NamePart(box, name, off)
    local bar = box and box._msuf2SelectionBar
    off = off == true
    if not bar or (bar.partName == name and bar.partOff == off) then return end
    bar.partName, bar.partOff = name, off
    -- A region pick changes only the title. Keep all existing dimension controls intact.
    if bar.labelFree then PaintLabel(box, bar, nil, SWATCH_DEFAULT) end
end

-- A hidden marker can still be configured without enabling its layer or binding movement keys.
function SB.InspectStatus(box, handle, focus)
    local bar = box and box._msuf2SelectionBar
    if not (bar and bar.editSize and handle and M.EditorPreview.Shown(box)) or ConfigLocked()
        or not Call(box, "ReadStatusSize", box, handle) then return false end
    if IsPlaced(box, handle) then
        SelectHandle(box, handle)
    else
        if box._selectedHandle then Call(box, "SelectHandle", box, nil) end
        bar.inspectedStatus = handle
        SB.Refresh(box)
    end
    if focus and bar.editSize:IsVisible() and bar.editSize:IsEnabled() then
        bar.editSize:SetFocus()
        bar.editSize:HighlightText()
    end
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

--- Compact previews are a reference strip, not an editing surface; the
--- selection chrome only belongs to the full canvas and the floating window.
function SB.SetShown(box, shown)
    -- Color Painter embeds the normal UF/GF preview renderers, but it is not
    -- an editing surface. Renderer refreshes may request their usual chrome;
    -- honor the per-preview owner flag so those refreshes cannot resurrect it.
    shown = shown == true and not (box and box._msuf2ColorPainterHideSelectionChrome == true)
    local bar = box and box._msuf2SelectionBar
    if bar then bar:SetShown(shown) end
end

-- Keep the original zoom controls, including keyboard/wheel handlers and
-- search targets. Keep the same Fit, minus, percent, plus and 1:1 order as Suite.
local function CompactTool(box, canvas, button, previous, width)
    if not button then return previous end
    button:ClearAllPoints()
    button:SetParent(box)
    button:SetSize(width, 22)
    if previous then button:SetPoint("RIGHT", previous, "LEFT", -5, 0)
    else button:SetPoint("TOPRIGHT", box, "TOPRIGHT", -10, -10) end
    button:SetFrameLevel(canvas:GetFrameLevel() + 90)
    button:Show()
    return button
end

function SB.LayoutEditor(box, canvas)
    local bar = box._msuf2SelectionBar
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 8, 8)
    bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -8, 8)
    canvas:ClearAllPoints()
    canvas:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
    canvas:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 6)
    SB.SetShown(box, true)
end

function SB.ShowFrameOnly(box, canvas, editor)
    box._msuf2TextEditor = editor
    box._msuf2PaintReady = M.EditorTiles.PreviewReady
    local animate = box.animateCombatButton or box._previewAnimationButton
    if animate then animate._msuf2BesideSnap = true end
    box:ApplyCompactPreviewPresentation(true)
    -- Fit the first layout without forcing another render.
    box._manualZoom, box._zoomPanX, box._zoomPanY = nil, 0, 0
    box._msuf2ZoomLockDefaultPending, box._msuf2ZoomLockIsDefault, box._msuf2ZoomLockDefaultDropped = nil, nil, nil
    local help = CompactTool(box, canvas, box._zoomHelpButton or box.zoomHelpButton, nil, 22)
    local one = CompactTool(box, canvas, box._zoomOneButton or box.zoomOneButton, help, 34)
    local plus = CompactTool(box, canvas, box._zoomInButton or box.zoomInButton, one, 24)
    local readout = box._zoomReadout or box.zoomReadout
    if readout and plus then
        readout:SetParent(plus)
        readout:ClearAllPoints()
        readout:SetPoint("RIGHT", plus, "LEFT", -5, 0)
        readout:SetSize(46, 22)
        readout:Show()
    end
    local minus = CompactTool(box, canvas, box._zoomOutButton or box.zoomOutButton, readout or plus, 24)
    local fit = box._zoomFitButton or box.zoomFitButton
    if fit then
        fit._msuf2FitBar = nil
        fit._msuf2FitWidth = math.max(36, fit._msuf2FitWidth)
        CompactTool(box, canvas, fit, minus, fit._msuf2FitWidth)
    end
    -- One line left of the zoom tools. Its presence is what turns on Shift multi-select (Preview_Input).
    local holder = canvas
    if box.canvas == canvas then
        -- A unit close-up can bring any visual layer under the instruction.
        local layers = MSUF.UF.Layers
        holder = PixelLayoutLeaf(CreateFrame("Frame", nil, canvas))
        holder:SetAllPoints(canvas)
        holder:SetFrameLevel(canvas:GetFrameLevel() + layers.ElementLevel(30, 30, layers.ELEMENT_DETAIL_MAX) + layers.ELEMENT_LEVEL_STRIDE)
        holder:EnableMouse(false)
    end
    local groupHint = PixelLayoutRegion(holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
    if holder ~= canvas then
        local back = PixelLayoutLeaf(holder:CreateTexture(nil, "BACKGROUND"))
        back:SetPoint("TOPLEFT", groupHint, "TOPLEFT", -4, 3)
        back:SetPoint("BOTTOMRIGHT", groupHint, "BOTTOMRIGHT", 4, -3)
        back:SetColorTexture(0, 0, 0, 0.65)
    end
    groupHint:SetPoint("TOPLEFT", canvas, "TOPLEFT", 10, -8)
    if fit then
        groupHint:SetPoint("TOPRIGHT", fit, "TOPLEFT", -10, -6)
    else
        groupHint:SetPoint("TOPRIGHT", canvas, "TOPRIGHT", -10, -8)
    end
    groupHint:SetJustifyH("LEFT")
    groupHint:SetWordWrap(false)
    local theme = Theme(box)
    if theme and theme.StyleFontString then theme.StyleFontString(groupHint, theme.colors.text, 1, "card", canvas) end
    groupHint:SetText(Tr(box, "Shift-click several, then drag"))
    box._msuf2GroupHint = groupHint
    SB.LayoutEditor(box, canvas)
    local bar = box._msuf2SelectionBar
    if animate and bar.snap then
        animate:ClearAllPoints()
        animate:SetPoint("RIGHT", bar.snap, "LEFT", -6, 0)
        animate:SetHeight(bar.snap:GetHeight())
        animate:SetFrameLevel(math.max(bar.snap:GetFrameLevel(), canvas:GetFrameLevel() + 180))
        animate:Show()
    end
end

SB.PlacedHandles = PlacedHandles
SB.SelectHandle = SelectHandle
return SB
