-- Unit-preview mouse, keyboard and drag gestures plus their native handles.
-- Selection, profile writes and history remain in the selection owner.
local _, MSUF = ...
local FILE = "Menu2/UnitPreview_Input"
local M2 = MSUF.MSUF2
local RequireFields = M2.PreviewContracts.RequireFields
local Selection = RequireFields("UnitInput.Selection", MSUF.UFPreviewSelection,
    "SelectHandle RefreshVisuals ReadOffsets WriteOffsets NudgeSelected RidesOnMember StatusRefresh EnsureGear")
local SelectPreviewHandle, RefreshHandleSelectionVisuals = Selection.SelectHandle, Selection.RefreshVisuals
local ReadHandleOffsets, WriteHandleOffsets = Selection.ReadOffsets, Selection.WriteOffsets
local NudgeSelectedHandle, STATUS_REFRESH, EnsureHandleGear = Selection.NudgeSelected, Selection.StatusRefresh, Selection.EnsureGear
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local Preview, PreviewCore = MSUF.UFPreview, MSUF.UFPreviewCore
local PreviewHelpers, ViewHandles = M2.PreviewHelpers, MSUF.UFPreviewViewHandles
local ViewChrome, PreviewZoomPan = MSUF.UFPreviewViewChrome, MSUF.UFPreviewZoomPan
local TR, RoundOffset, MenuTheme = ViewChrome.TR, PreviewCore.RoundOffset, PreviewCore.MenuTheme
local BeginMenuHistory, CommitMenuHistory = ViewHandles.BeginMenuHistory, ViewHandles.CommitMenuHistory
local OpenPreviewHandleSettings = ViewHandles.OpenPreviewHandleSettings
local RequestPreviewLayoutRefresh = ViewChrome.RequestPreviewLayoutRefresh
local function PreviewArrowKeyDown(self, keyName)
    if PreviewHelpers.PreviewPopupOpen() then
        PreviewHelpers.SetKeyboardPropagate(self, true)
        return
    end
    if PreviewHelpers.ConsumeHandleKey(self, keyName) then return end
    -- Esc ends the zoom the editor chose for the selected part and is used up by it; otherwise it passes on as always.
    local zoomed = keyName == "ESCAPE" and (self.handles and self or self._preview or Preview.active)
    if zoomed and PreviewHelpers.ClosePreviewLayers(zoomed) then
        PreviewHelpers.SetKeyboardPropagate(self, false)
        return
    end
    if zoomed and (zoomed._msuf2Group or zoomed._msuf2PartZoom) then
        -- A Shift group goes first: Esc drops it, the next Esc ends the part zoom.
        if zoomed._msuf2Group then PreviewHelpers.ClearPreviewGroup(zoomed) else M2.EditorPreview.Fit(zoomed, true) end
        PreviewHelpers.SetKeyboardPropagate(self, false)
        return
    end
    -- Tab steps through the placed handles. Overlapping elements in dense
    -- corners cannot all be reached by clicking, so keyboard traversal is the
    -- only way to select what sits underneath.
    if keyName == "TAB" then
        local box = (self and self.handles and self) or Preview.active
        if M2.IsConfigCombatLocked() or PreviewHelpers.IsTextInputFocused() then
            PreviewHelpers.ReleaseKeyboardCapture(box)
            PreviewHelpers.SetKeyboardPropagate(self, true)
            return
        end
        if box and M2.PreviewSelectionBar
            and M2.PreviewSelectionBar.CycleHandle(box, IsShiftKeyDown and IsShiftKeyDown()) then
            PreviewHelpers.SetKeyboardPropagate(self, false)
            return
        end
    end
    if PreviewHelpers.ArrowKeyDown then
        return PreviewHelpers.ArrowKeyDown(self, keyName, {
            active = function() return Preview.active end,
            selectedField = "_selectedHandle",
            nudge = NudgeSelectedHandle,
        })
    end
end
local StartPreviewPan, StopPreviewPan = PreviewZoomPan.Start, PreviewZoomPan.Stop
-- Handle scripts read the owning preview from the handle, so every handle
-- shares one function per script instead of building a closure set per handle.
local function HandleOnEnter(self)
    local preview = self._preview
    local revealed = false
    if preview and preview._msuf2HideSelectionHighlight then
        preview._msuf2HideSelectionHighlight = nil
        revealed = true
        if preview._msuf2OnPreviewEnter then preview._msuf2OnPreviewEnter() end
    end
    self._hovering = true
    EnsureHandleGear(self)
    if revealed or not Selection.PaintHover then
        RefreshHandleSelectionVisuals(preview)
    else
        Selection.PaintHover(preview, self)
    end
    local showTooltip = GameTooltip and (not PreviewHelpers.ShouldShowPreviewHandleTooltip
        or PreviewHelpers.ShouldShowPreviewHandleTooltip(preview))
    if showTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        -- `_label` can be rebound per unit on the shared box (custom
        -- container 4 is Defensive Buffs on player, Dots on target
        -- elsewhere), so the tooltip reads it at hover time.
        GameTooltip:SetText(TR(self._label or self._key), 1, 1, 1)
        local stack = PreviewHelpers.PickPreviewOverlap(preview, self, preview.handles)
        GameTooltip:AddLine(stack and PreviewHelpers.PreviewStackHint() or TR("Drag to move. Arrow keys nudge."), 0.82, 0.82, 0.82, true)
        GameTooltip:AddLine(TR("Right-click opens quick actions."), 0.50, 0.78, 0.92, true)
        GameTooltip:Show()
    end
end
local function HandleOnLeave(self)
    local preview = self._preview
    self._hovering = nil
    if Selection.PaintHover then
        Selection.PaintHover(preview, self)
    else
        RefreshHandleSelectionVisuals(preview)
    end
    if GameTooltip then GameTooltip:Hide() end
    if preview and preview._msuf2OnPreviewLeave and not (preview.dragFrame and preview.dragFrame._handle) then
        preview._msuf2OnPreviewLeave()
    end
end
local function HandleOnClick(self, button, down)
    if down or (button == "LeftButton" and self._preview.dragFrame._handle) then return end
    if self._suppressNextClick then
        self._suppressNextClick = nil
        return
    end
    if button == "RightButton" then
        SelectPreviewHandle(self, true)
        if PreviewHelpers.ShowPreviewHandleContext then
            PreviewHelpers.ShowPreviewHandleContext(self, {
                M = M2,
                T = MenuTheme and MenuTheme(),
                Tr = TR,
                title = self._label or self._key,
                openSettings = OpenPreviewHandleSettings,
            })
        end
        return
    end
    SelectPreviewHandle(self)
end
local function DragFrameMouseUp(df, upButton)
    local activeHandle = df and df._handle
    local stop = activeHandle and activeHandle.GetScript and activeHandle:GetScript("OnMouseUp")
    if stop then stop(activeHandle, upButton) end
end
-- Per-drag state a handle carries between press and release.
local HANDLE_DRAG_STATE = { "_dragging", "_lastDragX", "_lastDragY", "_dragPoint", "_dragRelTo", "_dragRelPoint",
    "_dragOffsetX", "_dragOffsetY", "_didDragMove", "_msuf2GroupRider" }
local singleDrag = {}
local function MovesWithUnitHandle(box, dragged, candidate)
    if PreviewHelpers.MovesWithGroup(box, dragged, candidate) then return true end
    local members = PreviewHelpers.PreviewGroup(box)
    if members and members[dragged] then return Selection.RidesOnMember(box, candidate, members) end
    singleDrag[dragged] = true
    local rides = Selection.RidesOnMember(box, candidate, singleDrag)
    singleDrag[dragged] = nil
    return rides
end
local function SelectQuiet(handle) return SelectPreviewHandle(handle, true) end
-- The other members a drag of the lead carries, captured at its first move. A member drawn on another
-- member moves with it and is left out; so is the lead's own write when it rides on one.
local groupDrag = {}
local function CaptureGroupDrag(box, lead)
    local members = PreviewHelpers.PreviewGroup(box)
    if not (members and members[lead]) then return end
    lead._msuf2GroupRider = Selection.RidesOnMember(box, lead, members)
    for handle in pairs(members) do
        if handle ~= lead and not Selection.RidesOnMember(box, handle, members) then
            handle._startX, handle._startY = ReadHandleOffsets(handle)
            handle._dragging, handle._lastDragX, handle._lastDragY = true, nil, nil
            groupDrag[#groupDrag + 1] = handle
        end
    end
end
local function WriteDragStep(handle, x, y)
    if handle._lastDragX == x and handle._lastDragY == y then return end
    handle._lastDragX, handle._lastDragY = x, y
    WriteHandleOffsets(handle, x, y, "UNIT_PREVIEW_DRAG")
end
-- Settles the carried members inside the lead's history step: commit, drop the drag offsets and state.
local function FinishGroupDrag(commit)
    for i = #groupDrag, 1, -1 do
        local handle, fields = groupDrag[i], groupDrag[i]._fields
        groupDrag[i] = nil
        if commit and handle._lastDragX and fields.commitOffsets then fields.commitOffsets(handle, "UNIT_PREVIEW_DRAG_END") end
        if fields.clearDragOffsets then fields.clearDragOffsets(handle) end
        for k = 1, #HANDLE_DRAG_STATE do handle[HANDLE_DRAG_STATE[k]] = nil end
    end
end

local StopHandleDrag
local function StartHandleDrag(self, button)
    local preview = self._preview
    if button and button ~= "LeftButton" then return end
    if M2.IsConfigCombatLocked() then return end
    if self._dragging == true or preview.dragFrame._handle or (preview.canvas and preview.canvas._msufPreviewPanning) then return true end
    self._suppressNextClick = nil
    if button == "LeftButton" and IsControlKeyDown and IsControlKeyDown() and StartPreviewPan and StartPreviewPan(preview.canvas, preview, button) then
        self._suppressNextClick = true
        return
    end
    if preview._msuf2OverlayData then M2.EditorPreview.Materialize(preview, true) end
    local source = self
    self = PreviewHelpers.PreviewPressTarget(preview, source)
    self._didDragMove = nil
    self._pendingPick = PreviewHelpers.PickPreviewOverlap(preview, source, preview.handles, nil, nil, true)
    self._msuf2GroupPress = PreviewHelpers.PreviewGroupPress(preview, self)
    if not (self._pendingPick or self._msuf2GroupPress) then
        SelectPreviewHandle(self, true)
        if PreviewHelpers.ShowPreviewMoveCue then PreviewHelpers.ShowPreviewMoveCue(preview, self) end
    end
    local x, y = ReadHandleOffsets(self)
    self._startX = x
    self._startY = y
    self._lastDragX = nil
    self._lastDragY = nil
    self._dragging = true
    local cx, cy = GetCursorPosition()
    self._cursorX, self._cursorY = cx, cy
    self._dragPoint, self._dragRelTo, self._dragRelPoint, self._dragOffsetX, self._dragOffsetY = self:GetPoint(1)
    if PreviewHelpers.BeginPreviewSnap then
        PreviewHelpers.BeginPreviewSnap(preview, self, preview.canvas, preview.mock, preview.handles, MovesWithUnitHandle)
    end
    preview.dragFrame._handle, preview.dragFrame._pressSource = self, source
    PreviewHelpers.BeginHandlePress(preview.dragFrame, preview.key, StopHandleDrag)
    if preview.dragFrame.SetAllPoints then preview.dragFrame:SetAllPoints(preview.canvas) end
    preview.dragFrame:SetScript("OnUpdate", preview._onDragUpdate)
    preview.dragFrame:SetScript("OnMouseUp", DragFrameMouseUp)
    preview.dragFrame:Show()
    RefreshHandleSelectionVisuals(preview)
end
local HandleDragUpdate
StopHandleDrag = function(self, button, allowOpenSettings)
    local preview = self._preview
    if StopPreviewPan and preview.canvas and preview.canvas._msufPreviewPanning then StopPreviewPan(preview.canvas, button) end
    if button and button ~= "LeftButton" then return end
    local driver = preview.dragFrame
    local source = driver._pressSource or self
    if self == source and driver._handle then self = driver._handle end
    -- A carried group member hidden mid-drag leaves the drag to its lead.
    if driver._handle and driver._handle ~= self then return end
    local wasDragging = self._dragging == true or driver._handle == self
    if not wasDragging then return end
    local changed = PreviewHelpers.HandlePressChanged(driver, preview.key, self._msuf2PreviewHistoryTx)
    if not changed and button == "LeftButton" and not M2.IsConfigCombatLocked() then
        HandleDragUpdate(driver, nil, true)
    end
    PreviewHelpers.SmartPreview.End(preview)
    if PreviewHelpers.EndPreviewSnap then PreviewHelpers.EndPreviewSnap(preview) end
    local didMove = self._didDragMove == true
    if didMove or not button then preview._msuf2PickedDrag = nil end
    if didMove and PreviewHelpers.NotePreviewElementMoved then PreviewHelpers.NotePreviewElementMoved() end
    local openSettingsOnRelease = not changed and allowOpenSettings == true
        and button == "LeftButton"
        and not didMove
    if preview.dragFrame._handle == self then
        preview.dragFrame:SetScript("OnUpdate", nil)
        preview.dragFrame:SetScript("OnMouseUp", nil)
        PreviewHelpers.EndHandlePress(driver)
        driver._handle, driver._pressSource = nil, nil
        -- The click after a group drag would select the lead alone.
        if source ~= self or changed or not button or didMove and self._msuf2Grouped then source._suppressNextClick = true end
        preview.dragFrame:Hide()
    end
    local fields = self._fields or {}
    if didMove and not changed and fields.commitOffsets and not M2.IsConfigCombatLocked() then
        fields.commitOffsets(self, "UNIT_PREVIEW_DRAG_END")
    end
    FinishGroupDrag(not changed and not M2.IsConfigCombatLocked())
    local token = self._msuf2PreviewHistoryTx
    self._msuf2PreviewHistoryTx = nil
    if M2.IsHistoryTransactionActive(token) then CommitMenuHistory() end
    local hadFrozenScale = preview._dragFrozenScale ~= nil
    if didMove and not changed and button and hadFrozenScale and not preview._manualZoom then
        -- Keep the camera the user just positioned against. Fit validates it
        -- against the new bounds before drawing the released item.
        local view = preview._releasedView or {}
        preview._releasedView = view
        view.key, view.scale, view.handle = preview.key, preview._dragFrozenScale, self
        view.x, view.y = preview._dragFrozenBaseOffsetX, preview._dragFrozenBaseOffsetY
        view.width, view.height = preview.canvas:GetWidth(), preview.canvas:GetHeight()
        view.minX = nil
        view.castbar, view.barFits = self == preview.handleCastbar, nil
    end
    preview._dragFrozenScale = nil
    preview._dragFrozenBaseOffsetX = nil
    preview._dragFrozenBaseOffsetY = nil
    if fields.clearDragOffsets then fields.clearDragOffsets(self) end
    for i = 1, #HANDLE_DRAG_STATE do self[HANDLE_DRAG_STATE[i]] = nil end
    RefreshHandleSelectionVisuals(preview)
    if hadFrozenScale and not preview._manualZoom then RequestPreviewLayoutRefresh(preview, "UNIT_PREVIEW_DRAG_END") end
    if openSettingsOnRelease then
        if IsShiftKeyDown() and PreviewHelpers.TogglePreviewGroup(preview, self, SelectQuiet) then
            source._suppressNextClick = true
            OpenPreviewHandleSettings(preview._selectedHandle, "click")
            return
        end
        if IsShiftKeyDown() and PreviewHelpers.ToggleTextMovement(preview, self) then
            source._suppressNextClick = true
            return
        end
        if PreviewHelpers.PickPreviewOverlap(preview, source, preview.handles, nil, function(picked)
            SelectPreviewHandle(picked, true)
            OpenPreviewHandleSettings(picked, "click")
        end) then
            source._suppressNextClick = true
            return
        end
        if self._pendingPick or self._msuf2GroupPress then SelectPreviewHandle(self, true) end
        OpenPreviewHandleSettings(self, "click")
    end
end
local function HandleOnMouseUp(self, button) StopHandleDrag(self, button, true) end
local function HandleOnDragStop(self, button) StopHandleDrag(self, button or "LeftButton", false) end
local function HandleOnHide(self) StopHandleDrag(self, nil, false) end
local HANDLE_SCRIPTS = {
    OnEnter = HandleOnEnter, OnLeave = HandleOnLeave, OnClick = HandleOnClick,
    OnMouseDown = StartHandleDrag, OnMouseUp = HandleOnMouseUp, OnDragStart = StartHandleDrag,
    OnDragStop = HandleOnDragStop, OnHide = HandleOnHide, OnKeyDown = PreviewArrowKeyDown,
}
--- The handle frame: hit area, hover/selection textures and the selection border.
local function CreateHandleFrame(preview, key, fields, label, color)
    local h = PixelLayoutLeaf(CreateFrame("Button", nil, preview.canvas), true)
    local statusRefresh = fields and fields.statusRefresh
    if statusRefresh and STATUS_REFRESH[statusRefresh] == nil then
        STATUS_REFRESH[statusRefresh] = MSUF.Optional(statusRefresh) or false
    end
    -- Composite elements need a deterministic mouse-hit hierarchy. The broad
    -- container handle stays on the base interaction plane while its smaller
    -- icon/text/time handles sit above it; creation/show order must not decide
    -- which element receives the click.
    local interactionPriority = tonumber(fields and fields.interactionPriority) or 0
    h:SetFrameLevel((PreviewCore.InteractionFrameLevel and PreviewCore.InteractionFrameLevel(preview.canvas, interactionPriority))
        or ((preview.canvas:GetFrameLevel() or 0) + 30 + interactionPriority))
    h:SetSize(20, 20)
    h:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp")
    if h.RegisterForDrag then h:RegisterForDrag("LeftButton") end
    h:EnableMouse(true)
    if PreviewHelpers.BindPreviewWheel then PreviewHelpers.BindPreviewWheel(h, preview) end
    h:EnableKeyboard(true)
    if h.SetPropagateKeyboardInput then
        h._msuf2PropagateKeyboard = true
        h:SetPropagateKeyboardInput(true)
    end
    h.tex = PixelLayoutLeaf(h:CreateTexture(nil, "OVERLAY"))
    h.tex:SetAllPoints()
    h.tex:SetColorTexture(color[1], color[2], color[3], 0)
    h.edge = PixelLayoutLeaf(h:CreateTexture(nil, "BORDER"))
    h.edge:SetPoint("TOPLEFT", h, "TOPLEFT", 0, 0)
    h.edge:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    h.edge:SetColorTexture(color[1], color[2], color[3], 0)
    h._label = label
    h._fields = fields
    h._key = key
    h._previewLayerKey = ViewHandles.UnitPreviewLayerForHandle(key, fields)
    h._preview = preview
    h._color = color
    return h
end
local NOOP = function() end
local NOOP_FALSE = function() return false end
local NOOP_ZERO = function() return 0 end
-- Shared zero-allocation immutable stub returned for read-only color previews so they
-- skip creating 30+ draggable handle Button frames per preview box.
local NOOP_HANDLE_METHODS = {
    Hide = NOOP, Show = NOOP, SetShown = NOOP, SetSize = NOOP, SetWidth = NOOP, SetHeight = NOOP,
    SetPoint = NOOP, ClearAllPoints = NOOP, SetAllPoints = NOOP, SetFrameLevel = NOOP,
    EnableMouse = NOOP, EnableKeyboard = NOOP, SetAlpha = NOOP, SetScript = NOOP, HookScript = NOOP,
    SetPropagateKeyboardInput = NOOP, IsShown = NOOP_FALSE, IsVisible = NOOP_FALSE,
    GetWidth = NOOP_ZERO, GetHeight = NOOP_ZERO, GetFrameLevel = NOOP_ZERO,
    _msufPlaced = false, _msuf2ReadOnlyHandle = true,
}
local NOOP_HANDLE = setmetatable({}, { __index = NOOP_HANDLE_METHODS, __newindex = NOOP })
local READONLY_ANCHOR_KEYS = { auraBuffs = true, auraDebuffs = true }
local function MakeHandle(preview, key, fields, label, color)
    if preview and preview._msuf2ReadOnlyPreview == true then
        -- Colors_Painter anchors its click targets onto handleAuraBuffs/handleAuraDebuffs,
        -- so those two keep a plain hidden anchor Frame (no Button, textures, gears or scripts).
        if READONLY_ANCHOR_KEYS[key] then
            local anchor = PixelLayoutLeaf(CreateFrame("Frame", nil, preview.canvas), true)
            anchor:SetSize(20, 20)
            anchor:Hide()
            return anchor
        end
        return NOOP_HANDLE
    end
    local h = CreateHandleFrame(preview, key, fields, label, color)
    for script, handler in pairs(HANDLE_SCRIPTS) do h:SetScript(script, handler) end
    h._msuf2CommandAction = {
        kind = "button",
        historyMode = "none",
        interaction = "preview.handle.select",
        previewSurface = "unit",
        previewHandleKey = key,
        previewUnitKey = preview.key or tostring(M2.PageKeyForWidget(preview) or M2.activeKey or ""):match("^uf_(.+)$"),
        set = function()
            if h._msufPlaced == false then return false end
            if h.IsShown and not h:IsShown() then return false end
            SelectPreviewHandle(h, true)
            return preview._selectedHandle == h
        end,
    }
    -- A gear sits one level above its handle, the level of the raised castbar part handles, and of two frames on one
    -- level the one made later draws on top. Gears of the handles made before the first raised one are built now so
    -- they stay beneath the raised handles; every later gear is built on first use and lands above them as before.
    if (tonumber(fields and fields.interactionPriority) or 0) > 0 then preview._msuf2RaisedHandles = true end
    if not preview._msuf2RaisedHandles then EnsureHandleGear(h) end
    h:Hide()
    preview.handles[#preview.handles + 1] = h
    return h
end
--- While a handle is dragged this runs every frame on the drag frame; it only writes when the rounded position changed.
HandleDragUpdate = function(df, _, final)
    local h = df._handle
    if not h then return end
    if not final and (M2.IsConfigCombatLocked() or PreviewHelpers.HandlePressChanged(df, h._preview.key, h._msuf2PreviewHistoryTx)) then
        StopHandleDrag(h)
        return
    end
    if not final and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        local stop = h.GetScript and h:GetScript("OnMouseUp")
        if stop then stop(h, "LeftButton") end
        return
    end
    if h._msufAuraOnPortrait then return end
    local box = h._preview
    local cx, cy = GetCursorPosition()
    local scale = box._mockEffectiveScale or box._mockScale or 1
    local uiScale = (box.canvas and box.canvas.GetEffectiveScale and box.canvas:GetEffectiveScale())
        or (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
        or 1
    if uiScale <= 0 then uiScale = 1 end
    local dx = (cx or 0) - (h._cursorX or 0)
    local dy = (cy or 0) - (h._cursorY or 0)
    -- As in Group Frames, allow a little hand movement while clicking a
    -- stack. Decide before snapping can turn one pixel into a real edit.
    if not h._didDragMove and dx * dx + dy * dy < 9 then return end
    if PreviewHelpers.ApplyPreviewSnap then
        dx, dy = PreviewHelpers.ApplyPreviewSnap(box, dx, dy)
    end
    local screenX, screenY = dx, dy
    local mockX, mockY = dx / uiScale / scale, dy / uiScale / scale
    dx, dy = Preview.ActiveHandleDelta(h, mockX, mockY)
    local nextX = RoundOffset((h._startX or 0) + dx)
    local nextY = RoundOffset((h._startY or 0) + dy)
    if not h._didDragMove then
        -- A held click is still a selection. Do not materialize default offsets.
        if nextX == h._startX and nextY == h._startY then return end
        if h._pendingPick or h._msuf2GroupPress then
            PreviewHelpers.SelectInPreviewGroup(box, h, SelectQuiet)
            if PreviewHelpers.ShowPreviewMoveCue then PreviewHelpers.ShowPreviewMoveCue(box, h) end
        end
        h._didDragMove = true
        if box._msuf2PartZoom then box._msuf2OverlayData.followSelection = nil end
        PreviewHelpers.SmartPreview.Begin(box, box.canvas, h, box.handles, nil, MovesWithUnitHandle)
        box._dragFrozenScale = tonumber(box._mockScale) or tonumber(box._mockAutoScale) or 1
        box._dragFrozenBaseOffsetX = tonumber(box._mockBaseOffsetX) or 0
        box._dragFrozenBaseOffsetY = tonumber(box._mockBaseOffsetY) or 0
        local _, token = BeginMenuHistory(h, "Move")
        h._msuf2PreviewHistoryTx = token
        CaptureGroupDrag(box, h)
    end
    PreviewHelpers.SmartPreview.Update(box, screenX, screenY)
    for i = 1, #groupDrag do
        local member = groupDrag[i]
        local mx, my = Preview.ActiveHandleDelta(member, mockX, mockY)
        WriteDragStep(member, RoundOffset(member._startX + mx), RoundOffset(member._startY + my))
    end
    if not h._msuf2GroupRider then WriteDragStep(h, nextX, nextY) end
end
--- Gives the keyboard back: the shared capture release when it exists, else the plain propagate flag.
local function ReleasePreviewKeyboard(box)
    if PreviewHelpers.ReleaseKeyboardCapture then
        PreviewHelpers.ReleaseKeyboardCapture(box)
    elseif box.SetPropagateKeyboardInput then
        box:SetPropagateKeyboardInput(true)
    end
end
MSUF.UFPreviewInput = {
    MakeHandle = MakeHandle, ArrowKeyDown = PreviewArrowKeyDown,
    DragUpdate = HandleDragUpdate, ReleaseKeyboard = ReleasePreviewKeyboard,
}
