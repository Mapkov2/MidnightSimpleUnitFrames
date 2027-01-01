-- Group preview HandleDrag owner.
local _, MSUF = ...
local M = MSUF.MSUF2
local FILE = "Menu2/GroupPreview_Handles"
local Stage = {}
local max = math.max
local RequestBoxRefresh = M.PreviewContracts.RequireFields("GroupHandleDrag.HandleStorage", M.GroupPreviewHandleStorage, "RequestBoxRefresh").RequestBoxRefresh
local SymbolOffset = M.GroupPreviewHandleStorage.SymbolOffset
local HANDLE_CLICK_DRAG_THRESHOLD = 3
local function ResolveTextDragPixelDelta(round, current, startValue, scale, endpointBias)
    endpointBias = tonumber(endpointBias) or 0
    return round(((tonumber(current) or 0) + endpointBias) * scale)
        - round(((tonumber(startValue) or 0) + endpointBias) * scale)
end
local DRAG_STATE_KEYS = {
    "_dragging", "_dragCfgAnchor", "_dragPoint", "_dragRelTo", "_dragRelPoint", "_dragStartX", "_dragStartY", "_dragCfgStartX", "_dragCfgStartY",
    "_dragEndpointBiasX", "_dragEndpointBiasY", "_dragCursorX", "_dragCursorY", "_dragScale", "_suppressSettingsOnRelease", "_didDragMove",
    "_msuf2GroupRider",
}
-- Region pools every aura handle keeps, one entry per pooled icon.
-- Preview font strings that paint a text handle when H.TextRegions has no answer: the slot picks one, no slot takes all three.
local TEXT_REGION_KEYS = {
    name = { "_nameFS" },
    hp = { "_hpLeftFS", "_hpCenterFS", "_hpRightFS" },
    power = { "_powerLeftFS", "_powerCenterFS", "_powerRightFS" },
}
local TEXT_REGION_SLOT = { left = 1, center = 2, right = 3 }
local function MirrorTextRegions(m, kind, slot)
    local keys = TEXT_REGION_KEYS[kind]
    if not keys then return nil end
    local index = #keys == 1 and 1 or TEXT_REGION_SLOT[slot]
    if index then return { m[keys[index]] } end
    return { m[keys[1]], m[keys[2]], m[keys[3]] }
end
-- Capture every point so grouped HP/Power regions and their focus frame
-- retain their complete geometry during the temporary drag preview.
local function CaptureTextDragFrame(list, frame)
    if not (list and frame and frame.GetPoint and frame.ClearAllPoints and frame.SetPoint) then return end
    if frame.IsShown and not frame:IsShown() then return end
    local count = (frame.GetNumPoints and frame:GetNumPoints()) or 1
    if count < 1 then return end
    local points
    for i = 1, count do
        local point, relTo, relPoint, xOfs, yOfs = frame:GetPoint(i)
        if point then
            points = points or {}
            points[#points + 1] = { point = point, relTo = relTo, relPoint = relPoint, x = xOfs or 0, y = yOfs or 0 }
        end
    end
    if not points then return end
    list[#list + 1] = { frame = frame, points = points }
end
-- Group Aura lanes only render in the CUSTOM renderer: moving one has to show.
function Stage.BindTextDrag(st)
    local H, Round, box, UpdateHint, RefreshHandleSelection = st.H, st.Round, st.box, st.UpdateHint, st.RefreshHandleSelection
    local RefreshGroupPreviewAfterMove = st.RefreshGroupPreviewAfterMove
    local function TextRegionsForHandle(handle)
        if not (handle and box._mock) then return nil end
        local kind = handle._cfgTextKind or H.CurrentTextKind()
        local slot = handle._cfgTextSlot
        if kind == "hp" and (slot == "left" or slot == "right") then
            -- Under reverse order the configured left slot renders on the
            -- physical right FontString (and vice versa); pair the handle with
            -- the FontString that shows its slot's content.
            local conf = H.Conf(H.CurrentScope())
            if conf and conf.hpTextReverse == true then
                slot = slot == "left" and "right" or "left"
            end
        end
        if type(H.TextRegions) == "function" then
            local regions = H.TextRegions(box._mock, kind, slot)
            if regions then return regions end
        end
        return MirrorTextRegions(box._mock, kind, slot)
    end
    local function CaptureTextDragRegions(handle)
        if not handle then return end
        local captured = {}
        local regions = TextRegionsForHandle(handle)
        if regions then
            for i = 1, #regions do
                CaptureTextDragFrame(captured, regions[i])
            end
        end
        local focus = box._msufMenuTextFocus
        if focus and focus.kind == (handle._cfgTextKind or H.CurrentTextKind()) and focus.slot == handle._cfgTextSlot then
            CaptureTextDragFrame(captured, box._msufMenuTextFocusFrame)
        end
        handle._textDragRegions = captured
    end
    local function ApplyTextRegionDrag(handle, nextX, nextY)
        if not handle then return false end
        local previewScale = handle._previewScale or (box._mock and box._mock._previewScale) or 1
        if previewScale <= 0 then previewScale = 1 end
        local dx = ResolveTextDragPixelDelta(Round, nextX, handle._dragCfgStartX or 0, previewScale, handle._dragEndpointBiasX)
        local dy = ResolveTextDragPixelDelta(Round, nextY, handle._dragCfgStartY or 0, previewScale, handle._dragEndpointBiasY)
        local moved = false
        local captured = handle._textDragRegions
        if captured then
            -- The delta is in the units of the outer preview frame. The engine texts sit in the zoomed cell, whose
            -- offsets are in the cell's own units: the same screen distance is the delta over the scale ratio.
            local mockScale = box._mock and box._mock.GetEffectiveScale and box._mock:GetEffectiveScale() or 1
            for i = 1, #captured do
                local item = captured[i]
                local frame = item and item.frame
                local points = item and item.points
                if frame and points and frame.ClearAllPoints and frame.SetPoint then
                    local owner = frame.GetEffectiveScale and frame or (frame.GetParent and frame:GetParent())
                    local frameScale = owner and owner.GetEffectiveScale and owner:GetEffectiveScale() or mockScale
                    local k = (mockScale and mockScale > 0 and frameScale and frameScale > 0) and mockScale / frameScale or 1
                    frame:ClearAllPoints()
                    for j = 1, #points do
                        local p = points[j]
                        frame:SetPoint(p.point, p.relTo or box._mock, p.relPoint or p.point, (p.x or 0) + dx * k, (p.y or 0) + dy * k)
                    end
                    -- Direct drag painting temporarily mutates the same region
                    -- cached by Group Preview Name layout. Mark it dirty so the
                    -- next render reasserts saved geometry even if a write was
                    -- rejected or rounded back to its starting value.
                    if frame._msufPreviewNameNaturalWidth == true then
                        frame._msufPreviewNameGeometryDirty = true
                    end
                    moved = true
                end
            end
        end
        if handle._dragPoint then
            handle:ClearAllPoints()
            handle:SetPoint(handle._dragPoint, handle._dragRelTo or box._mock, handle._dragRelPoint or handle._dragPoint, (handle._dragStartX or 0) + dx,
                (handle._dragStartY or 0) + dy)
            moved = true
        end
        return moved
    end
    local function ReleaseTextDragRegions(handle)
        if handle then handle._textDragRegions = nil end
    end
    local function WriteTextHandleOffsets(handle, x, y, previewOnly)
        if not handle then return false end
        local conf = H.Conf(H.CurrentScope())
        if not conf then return false end
        local kind = handle._cfgTextKind or H.CurrentTextKind()
        if kind == "name" and conf.nameBarEnabled == true then return false end
        local xKey, yKey = H.TextOffsetKeys(kind, handle._cfgTextSlot)
        conf[xKey] = Round(x or 0)
        conf[yKey] = Round(y or 0)
        if previewOnly then
            ApplyTextRegionDrag(handle, x, y)
            UpdateHint(box, handle)
            RefreshHandleSelection(box)
        else
            RefreshGroupPreviewAfterMove(handle)
        end
        return true
    end
    st.CaptureTextDragRegions = CaptureTextDragRegions
    st.ReleaseTextDragRegions, st.WriteTextHandleOffsets = ReleaseTextDragRegions, WriteTextHandleOffsets
end

local function BindPickerLabel(st)
    -- The small on-frame abbreviations are ambiguous in a chooser. Use the
    -- same names as the destination inspector and retain slot-specific labels.
    function st.PickerLabel(handle)
        if handle._statusSpec then return handle._statusSpec.text or st.HandleText(handle) end
        if handle._key == "buff" then return "Buffs" end
        if handle._key == "debuff" then return "Debuffs" end
        if handle._key == "external" then return "External Defensives" end
        if handle._cfgText then
            if handle._cfgTextSlot then return handle._previewText end
            if handle._cfgTextKind == "hp" then return "Health text" end
            if handle._cfgTextKind == "power" then return "Power text" end
            if handle._cfgTextKind == "name" then return "Name" end
        end
        return st.HandleText(handle)
    end
end

local function OpenSettings(st, box, handle)
    local selection = st.M.PreviewSelectionBar
    local hasQuickControls = selection and selection.HasQuickControls and selection.HasQuickControls(box, handle)
    st.OpenHandleSettings(handle, hasQuickControls, handle._slotRegions and "click")
end

local function OpenOnRelease(st, box, PreviewHelpers, handle, source)
    if IsShiftKeyDown() and PreviewHelpers.TogglePreviewGroup(box, handle, st.SelectHandle) then
        source._suppressNextClick = true
        OpenSettings(st, box, box._selectedHandle)
        return
    end
    if IsShiftKeyDown() and PreviewHelpers.ToggleTextMovement(box, handle) then
        source._suppressNextClick = true
        return
    end
    if PreviewHelpers.PickPreviewOverlap(box, source or handle, box._handleList, st.PickerLabel, function(picked)
        st.SelectHandle(picked)
        st.OpenHandleSettings(picked, false, "click")
    end) then
        source._suppressNextClick = true
        return
    end
    if handle._pendingPick or handle._msuf2GroupPress then st.SelectHandle(handle) end
    OpenSettings(st, box, handle)
end

-- A smart editor drags a status, aura lane or spell from its configured offset, not from its hit box.
local function CaptureCfgStart(st, handle)
    if handle._cfgDispelSymbol or (st.box._msuf2SmartEditor and (handle._cfgStatus or handle._cfgGroup or handle._cfgSpell)) then
        handle._dragCfgAnchor, handle._dragCfgStartX, handle._dragCfgStartY = st.HandleOffsets(handle)
    end
end

-- One handle's drag origin: its anchor point, cursor and scale and, for a text, its config start and live regions.
local function CaptureDragOrigin(st, handle, cx, cy)
    local box = st.box
    local point, relativeTo, relativePoint, xOfs, yOfs = handle:GetPoint(1)
    if not (point and cx and cy) then return false end
    handle._dragging = true
    if handle._cfgText then
        local _, cfgX, cfgY = st.HandleOffsets(handle)
        handle._dragCfgStartX = tonumber(cfgX) or 0
        handle._dragCfgStartY = tonumber(cfgY) or 0
        if handle._cfgTextKind == "name" then
            local fs = box._mock and box._mock._nameFS
            handle._dragEndpointBiasX = (tonumber(fs and fs._msufPreviewNameEndpointX)
                or handle._dragCfgStartX) - handle._dragCfgStartX
            handle._dragEndpointBiasY = (tonumber(fs and fs._msufPreviewNameEndpointY)
                or handle._dragCfgStartY) - handle._dragCfgStartY
        end
        st.CaptureTextDragRegions(handle)
        if box.SetTextDragRefreshSuppressed then
            box:SetTextDragRefreshSuppressed(true)
        elseif box.CancelPendingRefresh then
            box:CancelPendingRefresh()
        end
    end
    handle._dragPoint = point
    handle._dragRelTo = relativeTo or box._mock
    handle._dragRelPoint = relativePoint or point
    handle._dragStartX = xOfs or 0
    handle._dragStartY = yOfs or 0
    handle._dragCursorX = cx
    handle._dragCursorY = cy
    handle._lastDragX = nil
    handle._lastDragY = nil
    local rel = handle._dragRelTo
    handle._dragScale = (rel and rel.GetEffectiveScale and rel:GetEffectiveScale())
        or (UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale())
        or 1
    return true
end

local singleGroupDrag = {}
local function MovesWithGroupHandle(st, box, dragged, candidate)
    if st.PreviewHelpers.MovesWithGroup(box, dragged, candidate) then return true end
    local members = st.PreviewHelpers.PreviewGroup(box)
    if members and members[dragged] then return st.RidesOnMember(candidate, members) end
    singleGroupDrag[dragged] = true
    local rides = st.RidesOnMember(candidate, singleGroupDrag)
    singleGroupDrag[dragged] = nil
    return rides
end

-- The other members a drag of the lead carries, captured at its first move at the lead's cursor origin.
-- A member drawn on another member moves with it and is left out; so is the lead's own step when it rides on one.
local groupDrag = {}
local function CaptureGroupDrag(st, lead)
    local members = st.PreviewHelpers.PreviewGroup(st.box)
    if not (members and members[lead]) then return end
    lead._msuf2GroupRider = st.RidesOnMember(lead, members)
    for handle in pairs(members) do
        if handle ~= lead and not handle._locked and not st.RidesOnMember(handle, members)
            and CaptureDragOrigin(st, handle, lead._dragCursorX, lead._dragCursorY) then
            CaptureCfgStart(st, handle)
            groupDrag[#groupDrag + 1] = handle
        end
    end
end

-- Settles the carried members: drag state off, then the runtime and preview refresh a real move needs.
local function FinishGroupDrag(st, moved)
    for i = #groupDrag, 1, -1 do
        local member = groupDrag[i]
        groupDrag[i] = nil
        for k = 1, #DRAG_STATE_KEYS do member[DRAG_STATE_KEYS[k]] = nil end
        if moved and (member._lastDragX ~= nil or member._lastDragY ~= nil) then st.RefreshGroupPreviewAfterMove(member) end
        st.ReleaseTextDragRegions(member)
    end
end

-- Every handle drags in screen pixels over the scale of the frame it is anchored to; a text also divides by the
-- preview scale, as it writes config units.
local function StepHandle(st, handle, cursorDX, cursorDY)
    local box = st.box
    local startX, startY, scale, previewScale = handle._dragStartX, handle._dragStartY, handle._dragScale or 1, 1
    if scale <= 0 then scale = 1 end
    if handle._cfgText then
        startX, startY = handle._dragCfgStartX, handle._dragCfgStartY
        previewScale = handle._previewScale or (box._mock and box._mock._previewScale) or 1
        if previewScale <= 0 then previewScale = 1 end
    end
    local nextX, nextY, symbolX, symbolY
    if handle._cfgDispelSymbol then
        -- The captured handle point already includes the row's anchor and hit-box bias.
        local x, y = handle._dragCfgStartX, handle._dragCfgStartY
        local zoom = handle._previewWriteScale or handle._previewScale or 1
        if zoom <= 0 then zoom = 1 end
        symbolX = SymbolOffset(x + st.Round(cursorDX / scale / zoom))
        symbolY = SymbolOffset(y + st.Round(cursorDY / scale / zoom))
        if not handle._lastDragX and symbolX == x and symbolY == y then return end
        nextX, nextY = startX + (symbolX - x) * zoom, startY + (symbolY - y) * zoom
    else
        nextX = st.Round((startX or 0) + cursorDX / scale / previewScale)
        nextY = st.Round((startY or 0) + cursorDY / scale / previewScale)
    end
    if handle._lastDragX == nextX and handle._lastDragY == nextY then return end
    handle._lastDragX = nextX
    handle._lastDragY = nextY
    if handle._cfgText then
        st.WriteTextHandleOffsets(handle, nextX, nextY, true)
        return
    end
    handle:ClearAllPoints()
    handle:SetPoint(handle._dragPoint or "CENTER", handle._dragRelTo or box._mock, handle._dragRelPoint or "CENTER", nextX, nextY)
    st.UpdateHint(box, handle)
    st.SaveHandlePosition(handle, cursorDX / scale, cursorDY / scale, symbolX, symbolY)
end

--- Position writer: saving a dragged handle into the config.
function Stage.BindDrag(st)
    local M, PreviewHelpers, box = st.M, st.PreviewHelpers, st.box
    local ConfigCombatLocked, RefreshHandleSelection = st.ConfigCombatLocked, st.RefreshHandleSelection
    local ReleaseTextDragRegions, StopPan = st.ReleaseTextDragRegions, st.StopPan
    local UpdateHandleDrag, dragHistory
    BindPickerLabel(st)
    local function StopHandleDrag(handle, button, allowOpenSettings)
        if box._stage and box._stage._msufGFPreviewPanning then StopPan(box._stage, button) end
        if button and button ~= "LeftButton" then return end
        local driver = box._dragFrame
        local source = driver._pressSource or handle or driver._handle
        if not handle or handle == source then handle = driver._handle or handle end
        if driver._handle and driver._handle ~= handle then return end
        if not driver._handle and not (handle and handle._locked) then return end
        local wasDragging = handle and handle._dragging == true
        local textDrag = handle and handle._cfgText
        local changed = wasDragging and PreviewHelpers.HandlePressChanged(driver, st.H.CurrentScope(), dragHistory)
        if wasDragging and not changed and button == "LeftButton" and not ConfigCombatLocked() then
            UpdateHandleDrag(driver, nil, true)
        end
        if wasDragging then PreviewHelpers.SmartPreview.End(box) end
        if wasDragging and PreviewHelpers.EndPreviewSnap then PreviewHelpers.EndPreviewSnap(box) end
        local didMove = handle and handle._didDragMove == true
        if didMove or not button then box._msuf2PickedDrag = nil end
        if didMove and PreviewHelpers.NotePreviewElementMoved then PreviewHelpers.NotePreviewElementMoved() end
        local openSettingsOnRelease = handle and not changed and allowOpenSettings == true
            and button == "LeftButton"
            and handle._suppressSettingsOnRelease ~= true
            and not didMove
        if box._dragFrame then
            box._dragFrame:SetScript("OnUpdate", nil)
            PreviewHelpers.EndHandlePress(driver)
            driver._handle, driver._pressSource = nil, nil
            -- The click after a group drag would select the lead alone.
            if source and (source ~= handle or changed or not button or didMove and handle._msuf2Grouped) then source._suppressNextClick = true end
            box._dragFrame:Hide()
        end
        local hadFrozenScale = box._dragFrozenScale ~= nil
        if not textDrag then box._dragFrozenScale = nil end
        if handle then
            -- A text drag holds preview refreshes back, and so may a text the group drag carried.
            if (textDrag or groupDrag[1]) and box.SetTextDragRefreshSuppressed then box:SetTextDragRefreshSuppressed(false) end
            for i = 1, #DRAG_STATE_KEYS do
                handle[DRAG_STATE_KEYS[i]] = nil
            end
        end
        FinishGroupDrag(st, didMove and not changed)
        local didFinalRefresh
        if changed then
            RefreshHandleSelection(box)
        elseif wasDragging and textDrag then
            if handle._lastDragX ~= nil or handle._lastDragY ~= nil then
                st.RefreshGroupPreviewAfterMove(handle, true)
                if box.Refresh then box:Refresh("GROUP_PREVIEW_TEXT_DRAG_END") end
                if M.RequestRefresh then M.RequestRefresh(nil, "gf-text-drag-controls") end
                didFinalRefresh = true
            else
                RefreshHandleSelection(box)
            end
        elseif wasDragging and didMove and (not handle._cfgDispelSymbol or handle._lastDragX ~= nil) then
            -- The final cursor sample already wrote the position before
            -- the drag state was released. Apply it to the runtime once.
            st.RefreshGroupPreviewAfterMove(handle)
            didFinalRefresh = true
        else
            RefreshHandleSelection(box)
        end
        local token = dragHistory
        dragHistory = nil
        if M.IsHistoryTransactionActive(token) then M.CommitHistoryTransaction() end
        if hadFrozenScale and not box._manualZoom and not didFinalRefresh and not openSettingsOnRelease then
            RequestBoxRefresh(box, "GROUP_PREVIEW_DRAG_END")
        end
        if textDrag then
            ReleaseTextDragRegions(handle)
            box._dragFrozenScale = nil
        end
        if openSettingsOnRelease then OpenOnRelease(st, box, PreviewHelpers, handle, source) end
    end
    box._dragFrame:SetScript("OnMouseUp", function(_, button)
        StopHandleDrag(nil, button, true)
    end)
    UpdateHandleDrag = function(df, _, final)
        local handle = df and df._handle
        if not (handle and handle._dragging) then return end
        if not final and (ConfigCombatLocked() or PreviewHelpers.HandlePressChanged(df, st.H.CurrentScope(), dragHistory)) then
            StopHandleDrag(handle)
            return
        end
        if not final and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            StopHandleDrag(handle, "LeftButton", true)
            return
        end
        local cx, cy = GetCursorPosition()
        if not (cx and cy) then return end
        local cursorX, cursorY = handle._dragCursorX or cx, handle._dragCursorY or cy
        local cursorDX, cursorDY = cx - cursorX, cy - cursorY
        if handle._didDragMove ~= true then
            if cursorDX * cursorDX + cursorDY * cursorDY < HANDLE_CLICK_DRAG_THRESHOLD * HANDLE_CLICK_DRAG_THRESHOLD then
                return
            end
            if handle._pendingPick or handle._msuf2GroupPress then
                PreviewHelpers.SelectInPreviewGroup(box, handle, st.SelectHandle)
                if PreviewHelpers.ShowPreviewMoveCue then PreviewHelpers.ShowPreviewMoveCue(box, handle) end
            end
            handle._didDragMove = true
            CaptureCfgStart(st, handle)
            local _, token = st.BeginHandleHistory(handle, "Move")
            dragHistory = token
            PreviewHelpers.SmartPreview.Begin(box, box._stage, handle, box._handleList, nil,
                function(owner, dragged, candidate) return MovesWithGroupHandle(st, owner, dragged, candidate) end, st.PickerLabel)
            CaptureGroupDrag(st, handle)
        end
        if PreviewHelpers.ApplyPreviewSnap then cursorDX, cursorDY = PreviewHelpers.ApplyPreviewSnap(box, cursorDX, cursorDY) end
        PreviewHelpers.SmartPreview.Update(box, cursorDX, cursorDY)
        for i = 1, #groupDrag do StepHandle(st, groupDrag[i], cursorDX, cursorDY) end
        if not handle._msuf2GroupRider then StepHandle(st, handle, cursorDX, cursorDY) end
    end
    st.StopHandleDrag, st.UpdateHandleDrag = StopHandleDrag, UpdateHandleDrag
end

--- Pointer drag start: selection, the pan shortcut and the drag origin of every
--- handle kind.
function Stage.BindDragStart(st)
    local PreviewHelpers, box, ConfigCombatLocked, SelectHandle = st.PreviewHelpers, st.box, st.ConfigCombatLocked, st.SelectHandle
    local RefreshHandleSelection, StartPan, UpdateHandleDrag = st.RefreshHandleSelection, st.StartPan, st.UpdateHandleDrag
    local function StartHandleDrag(handle, button)
        if ConfigCombatLocked() then return end
        if button and button ~= "LeftButton" then return end
        if not handle or handle._dragging or box._dragFrame._handle then return end
        st.T.CommitFocusedInput()
        handle._suppressNextClick = nil
        if button == "LeftButton" and IsControlKeyDown and IsControlKeyDown() and StartPan(box._stage, box, button) then
            handle._suppressNextClick = true
            handle._suppressSettingsOnRelease = true
            return
        end
        local source = handle
        handle = PreviewHelpers.PreviewPressTarget(box, source)
        handle._didDragMove = nil
        handle._pendingPick = PreviewHelpers.PickPreviewOverlap(box, source, box._handleList, st.PickerLabel, nil, true)
        handle._msuf2GroupPress = PreviewHelpers.PreviewGroupPress(box, handle)
        if not (handle._pendingPick or handle._msuf2GroupPress) then
            SelectHandle(handle)
            if PreviewHelpers.ShowPreviewMoveCue then PreviewHelpers.ShowPreviewMoveCue(box, handle) end
        end
        if handle._locked then
            -- A fixed part may still open its inspector. Keep its release
            -- paired with the physical button without starting any motion.
            if source ~= handle then box._dragFrame._handle, box._dragFrame._pressSource = handle, source end
            return
        end
        local cx, cy = GetCursorPosition()
        if not CaptureDragOrigin(st, handle, cx, cy) then return end
        box._dragFrozenScale = tonumber(box._mockScale) or tonumber(box._mockAutoScale) or 1
        if PreviewHelpers.BeginPreviewSnap then
            PreviewHelpers.BeginPreviewSnap(box, handle, box._stage, box._mock, box._handleList,
                function(owner, dragged, candidate) return MovesWithGroupHandle(st, owner, dragged, candidate) end)
        end
        box._dragFrame._handle, box._dragFrame._pressSource = handle, source
        PreviewHelpers.BeginHandlePress(box._dragFrame, st.H.CurrentScope(), st.StopHandleDrag)
        if box._dragFrame.SetAllPoints then box._dragFrame:SetAllPoints(box._stage or box) end
        box._dragFrame:SetScript("OnUpdate", UpdateHandleDrag)
        box._dragFrame:Show()
        RefreshHandleSelection(box)
    end
    st.StartHandleDrag = StartHandleDrag
end

--- Handle factory: the preview handle button (scripts, tooltip, quick actions,
--- control registration).
M.GroupPreviewHandleDrag = Stage
