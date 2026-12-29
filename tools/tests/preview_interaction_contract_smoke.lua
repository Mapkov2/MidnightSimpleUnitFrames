-- Real unit/group preview input, storage and history through the shipped menu.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local cursorX, cursorY, mouseDown = 300, 200, false
local focus, clearFocusCalls, shiftDown, combatLocked = nil, 0, false, false
local bindings = {}
local altDown = false
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Open = MenuWorld.Open
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = Open(root, flavor, { page = "uf_player", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.InCombatLockdown = function() return combatLocked end
        -- The headless fixture has no native layout engine. Supply measurable
        -- rectangles for hit areas; the render oracle checks actual anchor data.
        local methods = world.widgets.Methods
        methods.GetLeft = function(region) return region.left or 0 end
        methods.GetBottom = function(region) return region.bottom or 0 end
        methods.GetRect = function(region)
            return region:GetLeft(), region:GetBottom(), math.max(1, region:GetWidth()), math.max(1, region:GetHeight())
        end
        world.env.GetCursorPosition = function() return cursorX, cursorY end
        world.env.IsMouseButtonDown = function() return mouseDown end
        world.env.IsShiftKeyDown = function() return shiftDown end
        world.env.IsControlKeyDown = function() return false end
        world.env.IsAltKeyDown = function() return altDown end
        world.env.GetCurrentKeyBoardFocus = function() return focus end
        world.env.SetOverrideBindingClick = function(_, _, key, button) bindings[key] = button end
        world.env.ClearOverrideBindings = function() for key in pairs(bindings) do bindings[key] = nil end end
        local overlay = arg[3]
        if overlay then
            local load = world.LoadFile
            function world:LoadFile(path, addon, ns)
                local relative = path:sub(#root + 1)
                local alternate = overlay .. relative
                local file = io.open(alternate, "rb")
                if file then file:close(); path = alternate end
                return load(self, path, addon, ns)
            end
        end
    end })
local M, U = mw.M, mw.core.UFPreview
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
local function Click(widget, button)
    assert(widget and widget:GetScript("OnClick"), "clickable preview control missing")(widget, button or "LeftButton")
    Settle()
end
local function UnitPosition()
    local ok, x, y = U.NudgeHandle("player", "name", 0, 0)
    assert(ok, "unit coordinate read refused")
    return x, y
end
local function UnitAt(x, y, message)
    local actualX, actualY = UnitPosition()
    assert(actualX == x and actualY == y, message .. ": " .. actualX .. "," .. actualY)
end
Settle()
Rows.Open(mw, "player")
M.ControlSchema.SetUnit("layout", "player", "showName", true, "PREVIEW_INTERACTION_TEST", "toggle")
Settle()
local box, handle = U.active, U.active.handleName
Click(handle)
assert(box._selectedHandle == handle, "unit click did not select name")
local function BindingCount()
    local count = 0
    for _ in pairs(bindings) do count = count + 1 end
    return count
end
assert(BindingCount() == 20, "selected unit handle did not register arrow overrides")
focus = {
    IsObjectType = function(_, kind) return kind == "EditBox" end,
    ClearFocus = function() clearFocusCalls = clearFocusCalls + 1; focus = nil end,
}
for _, shifted in ipairs({ false, true }) do
    shiftDown = shifted
    box:GetScript("OnKeyDown")(box, "TAB")
    assert(box._selectedHandle == handle and clearFocusCalls == 0, "Tab stole text input focus")
end
shiftDown, focus = false, nil
combatLocked = true
box:GetScript("OnKeyDown")(box, "TAB")
assert(box._selectedHandle == handle, "Tab changed selection in combat")
combatLocked = false
M.ControlSchema.SetUnit("layout", "player", "showName", false, "PREVIEW_INTERACTION_TEST", "toggle")
Settle()
assert(not handle:IsShown() and box._selectedHandle == nil, "disabled name retained selection")
assert(BindingCount() == 0 and mw.env.MSUF_UFPreview_ActiveNudgeBox == nil,
    "hidden selected handle retained keyboard overrides")
M.ControlSchema.SetUnit("layout", "player", "showName", true, "PREVIEW_INTERACTION_TEST", "toggle")
Settle()
Click(handle)
assert(BindingCount() == 20, "reselected name did not restore keyboard overrides")

-- An open list owns navigation even if the preview or its override button gets a key first.
local function CheckPopupKeys(preview, selected)
    local owner = preview._msuf2SelectionBar.resetButton
    local rows = { { text = "One", value = 1 }, { text = "Unavailable", value = 2, disabled = true },
        { text = "Three", value = 3 } }
    local chosen
    local history = #M.historyUndo
    assert(M.Widgets.OpenDropdown(owner, rows, 1, function(value) chosen = value end))
    local function Named(name)
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame:GetName() == name then return frame end
        end
    end
    local popup = Named("MSUF2NativeDropdownList")
    assert(popup and popup:IsShown(), "list did not open")
    local original, propagate = popup.SetPropagateKeyboardInput
    popup.SetPropagateKeyboardInput = function(_, value) propagate = value end
    local function Navigate(key, index)
        propagate = nil
        popup:GetScript("OnKeyDown")(popup, key)
        assert(propagate == false and popup._msuf2KeyboardIndex == index, "list lost " .. key)
    end
    local key = preview:GetScript("OnKeyDown")
    if preview == box then
        local button = assert(bindings.RIGHT and Named(bindings.RIGHT), "missing preview nudge binding")
        button:GetScript("OnClick")(button)
        assert(not preview._msufPreviewNudgeTarget:IsActive(), "Edit Mode still owns the arrow")
    end
    key(preview, "RIGHT")
    key(preview, "TAB")
    Settle()
    assert(#M.historyUndo == history and preview._selectedHandle == selected, "list key edited the preview")
    Navigate("RIGHT", 3)
    Navigate("LEFT", 1)
    shiftDown = true
    Navigate("TAB", 3)
    shiftDown = false
    Navigate("TAB", 1)
    Navigate("DOWN", 3)
    popup:GetScript("OnKeyDown")(popup, "ESCAPE")
    popup.SetPropagateKeyboardInput = original
    assert(not M.Widgets.IsDropdownOpen() and not chosen and #M.historyUndo == history, "list cancellation wrote a value")
    assert(preview._selectedHandle == selected, "list cancellation lost the selected handle")
    if preview ~= box then return end
    assert(preview._msufPreviewNudgeTarget:IsActive(), "arrow binding never returned")
    owner._msuf2DropdownSearchable = true
    assert(M.Widgets.OpenDropdown(owner, rows, 1, function(value) chosen = value end))
    local search = assert(popup._msuf2SearchBox)
    local tab = assert(search:GetScript("OnTabPressed"), "search field lost list navigation")
    tab(search)
    assert(popup._msuf2KeyboardIndex == 3, "Tab in search did not skip the disabled entry")
    shiftDown = true
    tab(search)
    shiftDown = false
    assert(popup._msuf2KeyboardIndex == 1, "Shift+Tab in search did not return")
    search:SetText("Three")
    search:GetScript("OnTextChanged")(search)
    tab(search)
    search:GetScript("OnEnterPressed")(search)
    owner._msuf2DropdownSearchable = nil
    assert(chosen == 3 and not M.Widgets.IsDropdownOpen(), "search committed an unfiltered choice")

    -- A long media list opens at the saved entry, often several pages away
    -- from the desired one. Opening the list must not apply a value.
    local media, fonts = {}, {}
    for i = 1, 45 do
        media[i] = { text = "Texture " .. i, value = i, previewKind = "statusbar", texture = "test" }
        fonts[i] = { text = "Font " .. i, value = i, fontPath = "Fonts\\FRIZQT__.TTF" }
    end
    media[4].text = "Solid"
    local function OpenList(list)
        chosen = nil
        assert(M.Widgets.OpenDropdown(owner, list, 44, function(value) chosen = value end))
    end
    local function Cancel()
        search:GetScript("OnEscapePressed")(search)
        assert(not chosen and not M.Widgets.IsDropdownOpen() and #M.historyUndo == history)
    end
    -- Keep the search field beside the owner and shrink only the result area.
    local previousClamp = owner._msuf2DropdownClampFrame
    for _, above in ipairs({ false, true }) do
        owner._msuf2DropdownClampFrame = {
            GetLeft = function() return owner:GetLeft() - 600 end,
            GetRight = function() return owner:GetRight() + 600 end,
            GetTop = function() return owner:GetTop() + (above and 900 or 30) end,
            GetBottom = function() return owner:GetBottom() - (above and 30 or 900) end,
        }
        OpenList(media)
        local width, height, rows = popup:GetWidth(), popup:GetHeight(), popup._msuf2ListHeight
        local function Filter(text)
            search:SetText(text)
            search:GetScript("OnTextChanged")(search)
            assert(popup:GetWidth() == width and owner._msuf2DropdownOpenAbove == above)
        end
        Filter("sol")
        local one = popup:GetHeight()
        assert(popup._msuf2RowCount == 1 and one < height and one == height - rows + rows / 12,
            "a single result retained an empty page")
        assert(search:GetPoint(1) == (above and "BOTTOMLEFT" or "TOPLEFT"))
        Filter("no such texture")
        assert(popup._msuf2RowCount == 0 and search._msuf2Empty:IsShown() and popup:GetHeight() == one)
        Filter("")
        assert(popup:GetHeight() == height and popup._msuf2KeyboardIndex == 44)
        Cancel()
    end
    owner._msuf2DropdownClampFrame = previousClamp
    OpenList(media)
    assert(search:IsShown() and search:GetText() == "", "long texture list is not searchable")
    assert(popup._msuf2KeyboardIndex == 44, "lost saved row")
    search:SetText("sol")
    search:GetScript("OnTextChanged")(search)
    assert(popup._msuf2RowCount == 1)
    search:GetScript("OnEnterPressed")(search)
    assert(chosen == 4 and not M.Widgets.IsDropdownOpen(), "texture search committed the wrong option")
    OpenList(fonts)
    assert(search:IsShown() and search:GetText() == "" and popup._msuf2RowCount == #fonts, "font list inherited query")
    Cancel()
    OpenList({media[1], media[2]})
    assert(not search:IsShown(), "two textures need no search field")
    M.Widgets.CloseDropdown()
    OpenList(media)
    assert(Named("MSUF2NativeDropdownScroll"):GetVerticalScroll() > 0, "saved texture was outside the visible list")
    assert(popup._msuf2KeyboardIndex == 44 and not chosen, "opening the list changed keyboard selection")
    Cancel()
    OpenList(rows)
    assert(not search:IsShown())
    M.Widgets.CloseDropdown()
end
CheckPopupKeys(box, handle)

local beforeX, beforeY = UnitPosition()
M.ClearHistory()
assert(U.NudgeHandle("player", "name", 7, -5), "exact unit nudge refused")
Settle()
UnitAt(beforeX + 7, beforeY - 5, "unit exact nudge")
assert(#M.historyUndo == 1, "exact nudge did not create one history entry")
assert(M.Undo(), "unit nudge undo refused") Settle()
UnitAt(beforeX, beforeY, "unit undo")
assert(M.Redo(), "unit nudge redo refused") Settle()
UnitAt(beforeX + 7, beforeY - 5, "unit redo")
local rejected, why = U.NudgeHandle("target", "name", 99, 99)
assert(rejected == false and why == "unit-preview-mismatch", "unit mismatch wrote another preview")
box, handle = U.active, U.active.handleName
local dragX, dragY = UnitPosition()
M.ClearHistory()
mouseDown = true
assert(handle:GetScript("OnMouseDown"))(handle, "LeftButton")
assert(handle._dragging == true and box.dragFrame._handle == handle, "unit drag did not start")
local scale = box._mockEffectiveScale or box._mockScale or 1
local uiScale = box.canvas:GetEffectiveScale()
local snap = assert(box._msufPreviewSnap)
assert(snap.active, "unit drag never armed snapping")
-- The editor preview runs at a small scale: the cursor must still travel past the snap start threshold (3 cursor units).
local k = math.max(1, math.ceil(4 / (6 * scale * uiScale)))
local moveX, moveY = 6 * k, 4 * k
local deltaX, deltaY = moveX * scale * uiScale, -moveY * scale * uiScale
snap.x, snap.y = { snap.right + deltaX + 6 }, {}
cursorX, cursorY = cursorX + deltaX, cursorY + deltaY
assert(box.dragFrame:GetScript("OnUpdate"))(box.dragFrame, .016)
assert(snap.vertical:IsShown(), "unit drag did not draw its active snap guide")
altDown = true  -- press Alt and release before another update
mouseDown = false
assert(handle:GetScript("OnDragStop"))(handle)
Settle()
assert(not handle._dragging and not handle._msuf2PreviewHistoryTx and not box.dragFrame._handle, "unit drag did not release")
altDown = false
UnitAt(dragX + moveX, dragY - moveY, "unit free drag result")
assert(#M.historyUndo == 1, "drag was not one history transaction")
assert(M.Undo(), "unit drag undo refused") Settle()
UnitAt(dragX, dragY, "unit drag undo")
assert(M.Redo(), "unit drag redo refused") Settle()
UnitAt(dragX + moveX, dragY - moveY, "unit drag redo")
box, handle = U.active, U.active.handleName
local defaultX, defaultY = U.DefaultSelectionOffsets(box, handle)
Click(box._msuf2SelectionBar.resetButton)
UnitAt(defaultX, defaultY, "unit reset")
assert(M.Undo(), "unit reset undo refused") Settle()
UnitAt(dragX + moveX, dragY - moveY, "unit reset undo")
box, handle = U.active, U.active.handleName
assert(box:GetScript("OnKeyDown"))(box, "TAB")
assert(box._selectedHandle and box._selectedHandle ~= handle, "unit Tab did not cycle selection")
Click(handle)
local keyX, keyY = UnitPosition()
assert(box:GetScript("OnKeyDown"))(box, "RIGHT")
Settle()
UnitAt(keyX + 1, keyY, "unit arrow nudge")

-- With Snap off a complete pointer gesture may fall between two updates.
local function QuickMove(part, surface, read, kind)
    local bx, by = read()
    local count = M.GetHistoryState().undoCount
    M.PreviewHelpers.TogglePreviewSnap()
    local function Move(px)
        mouseDown = true
        part:GetScript("OnMouseDown")(part, "LeftButton")
        assert(surface._handle == part and not part._pendingPick, kind .. " quick press")
        cursorX = cursorX + px
        mouseDown = false
        part:GetScript("OnMouseUp")(part, "LeftButton")
        Settle()
        assert(not surface._handle and not M.IsHistoryCapturing(), kind .. " leaked drag")
    end
    Move(1)
    assert(read() == bx and M.GetHistoryState().undoCount == count, kind .. " a shaky click moved the element")
    Move(26)
    local ax, ay = read()
    assert(ax > bx and ay == by and M.GetHistoryState().undoCount == count + 1, kind .. " release lost fast drag")
    assert(M.Undo()) Settle()
    assert(read() == bx, kind .. " fast drag undo")
    M.PreviewHelpers.TogglePreviewSnap()
end
QuickMove(handle, box.dragFrame, UnitPosition, "player")

-- A handle starts a pan with Ctrl; releasing Ctrl first must still finish that pan.
local function CheckPan(preview, part, stop)
    local surface = preview.canvas or preview._stage
    local ctrl = mw.env.IsControlKeyDown
    mw.env.IsControlKeyDown = function() return true end
    mouseDown = true
    part:GetScript("OnMouseDown")(part, "LeftButton")
    mw.env.IsControlKeyDown = ctrl
    local scale = surface:GetEffectiveScale()
    cursorX = cursorX + 16 * scale
    surface:GetScript("OnUpdate")(surface, .016)
    local mid = preview._zoomPanX
    cursorX, mouseDown = cursorX + 9 * scale, false
    part:GetScript(stop)(part, stop == "OnMouseUp" and "LeftButton" or nil)
    assert(preview._zoomPanX == mid + 9 and not surface:GetScript("OnUpdate"), stop .. " lost the pan endpoint")
    assert(not M.IsHistoryCapturing(), "canvas movement started a settings transaction")
end
CheckPan(box, handle, "OnMouseUp")
CheckPan(box, box.canvas, "OnDragStop")

-- The pointer owns the selection and its undo step until it is released.
-- The same native handles are reused by the next scope.
local function InterruptedDrag(ui, preview, part, driver, from, to, prefix)
    local function Position(scope) return M.EnsureDB()[prefix .. scope].nameOffsetX end
    local old, other = Position(from), Position(to)
    local function Begin()
        Click(part)
        mouseDown, altDown = true, true
        part:GetScript("OnMouseDown")(part, "LeftButton")
        cursorX = cursorX + 27
        driver:GetScript("OnUpdate")(driver, .016)
        assert(driver._handle == part and Position(from) ~= old and M.IsHistoryCapturing(), from .. " no drag transaction")
        return Position(from)
    end
    local function Release()
        mouseDown = false
        part:GetScript("OnMouseUp")(part, "LeftButton")
        altDown = false
        Settle()
        assert(not driver._handle and not part._dragging and not part._msuf2PreviewHistoryTx
            and not M.previewHandleDriver, from .. " leaked press")
    end
    local function Undo()
        assert(not M.IsHistoryCapturing() and M.Undo(), from .. " no movement undo")
        Settle()
        assert(Position(from) == old and Position(to) == other, from .. " wrong undo")
    end
    M.CaptureHistory("Earlier change", "test:earlier", function()
        local db = M.EnsureDB().target
        db.nameOffsetY = (db.nameOffsetY or 0) + 1
    end, "target.nameOffsetY")
    local count, moved = #M.historyUndo, Begin()
    for _, key in ipairs({ "RIGHT", "TAB", "ESCAPE" }) do
        preview:GetScript("OnKeyDown")(preview, key)
        assert(preview._selectedHandle == part and Position(from) == moved, from .. " drag lost selection to " .. key)
    end
    if preview._msufPreviewNudgeTarget then
        assert(not preview._msufPreviewNudgeTarget:IsActive(), "Edit Mode still owns the arrow during drag")
        local ok, why = U.NudgeHandle(from, "hpRight", 3, 0)
        assert(not ok and why == "handle-busy", "scripted nudge stole the pointer")
    end
    local ctrl = mw.env.IsControlKeyDown
    mw.env.IsControlKeyDown = function() return true end
    M.frame:GetScript("OnKeyDown")(M.frame, "Z")
    mw.env.IsControlKeyDown = ctrl
    assert(#M.historyUndo == count and M.IsHistoryCapturing(), from .. " keyboard split a drag")
    Release()
    assert(#M.historyUndo == count + 1, from .. " expected one movement")
    Undo()
    assert(M.Undo()) Settle() -- earlier change

    moved = Begin()
    local started, foreign = M.BeginHistoryTransaction("Other control", "test:other", "target")
    assert(started == true and M.IsHistoryTransactionActive(foreign), "missing transaction token")
    cursorX = cursorX + 20
    driver:GetScript("OnUpdate")(driver, .016)
    Release()
    assert(Position(from) == moved and M.IsHistoryTransactionActive(foreign), from .. " drag took another control's transaction")
    assert(M.CancelHistoryTransaction())
    Undo()

    Begin()
    combatLocked = true
    preview:GetScript("OnEvent")(preview, "PLAYER_REGEN_DISABLED")
    assert(not driver._handle and not M.IsHistoryCapturing(), from .. " drag entered combat")
    combatLocked = false
    -- Combat ends as in the client: the runtime apply the cut drag queued runs now.
    mw.world.widgets:FireEvent("PLAYER_REGEN_ENABLED")
    M.FlushDeferredHistory()
    Release()
    Undo()

    if preview.ReleasePreviewInteraction then
        Begin()
        preview:ReleasePreviewInteraction()
        assert(not driver._handle and not M.IsHistoryCapturing(), from .. " drag survived hide")
        Release()
        Undo()
    end
    moved = Begin()
    assert(ui:SetScope(to)) Settle()
    cursorX = cursorX + 19
    Release()
    assert(Position(from) == moved and Position(to) == other, from .. " release wrote the new scope")
    Undo()
    assert(ui:SetScope(from)) Settle()
    -- A profile swapped in between press and release gets no write, and the old one keeps its value.
    Click(part)
    mouseDown, altDown = true, true
    part:GetScript("OnMouseDown")(part, "LeftButton")
    local previous, replacement = mw.env.MSUF_DB, {}
    mw.env.MSUF_DB = replacement
    cursorX = cursorX + 23
    driver:GetScript("OnUpdate")(driver, .016)
    mouseDown = false
    part:GetScript("OnMouseUp")(part, "LeftButton")
    altDown = false
    mw.env.MSUF_DB = previous
    local swapped = rawget(replacement, prefix .. from)
    assert(not (swapped and swapped.nameOffsetX), from .. " drag wrote into the swapped-in profile")
    Settle()
    assert(not driver._handle and not M.previewHandleDriver and not M.IsHistoryCapturing() and Position(from) == old,
        from .. " a drag across a profile swap moved the old profile")
end
InterruptedDrag(M.cache.uf_editor.editorUI, box, handle, box.dragFrame, "player", "target", "")

-- An earlier scoped switch and a keyboard move need independent undo steps.
do
    local toggle, _, ui = Rows.Show(mw, "target", "target.texLayerEnabled")
    local target = ui.unitBox
    local incoming
    for _, h in ipairs(target.handles) do
        if h._key == "statusIncomingRes" then incoming = h end
    end
    assert(incoming and incoming:IsShown(), "Incoming Rez missing from the target preview")
    M.ClearHistory()
    Click(toggle)
    local conf = mw.env.MSUF_DB.target
    assert(conf.texLayerEnabled and #M.historyUndo == 1, "texture layer switch")
    Click(incoming)
    assert(target._selectedHandle == incoming, "could not select Incoming Rez")
    local read = mw.core.UFPreviewSelection.ReadOffsets
    local x, _, xKey, yKey = read(incoming)
    local oldX, oldY = conf[xKey], conf[yKey]
    local function HoldStill(expectedX)
        mouseDown = true
        incoming:GetScript("OnMouseDown")(incoming, "LeftButton")
        assert(target.dragFrame._handle == incoming and not incoming._pendingPick, "single press missed Incoming Rez")
        target.dragFrame:GetScript("OnUpdate")(target.dragFrame, 0.05)
        mouseDown = false
        incoming:GetScript("OnMouseUp")(incoming, "LeftButton")
        Settle()
        assert(#M.historyUndo == 1 and conf[xKey] == expectedX and conf[yKey] == oldY, "holding a click wrote offsets")
    end
    HoldStill(oldX)
    -- Restored offsets can be fractional. A click must not round them.
    conf[xKey] = 0.5
    assert(read(incoming) == 0.5)
    HoldStill(0.5)
    conf[xKey] = oldX
    target:GetScript("OnKeyDown")(target, "LEFT")
    Settle()
    assert(read(incoming) == x - 1 and #M.historyUndo == 2, "nudge merged into the layer switch")
    assert(M.Undo()) Settle()
    assert(read(incoming) == x and mw.env.MSUF_DB.target.texLayerEnabled, "undo disabled the layer")
    assert(M.Redo()) Settle()
    assert(read(incoming) == x - 1 and mw.env.MSUF_DB.target.texLayerEnabled, "redo lost the nudge")
    assert(M.Undo() and M.Undo()) Settle()
    assert(not mw.env.MSUF_DB.target.texLayerEnabled and read(incoming) == x, "second undo lost the original state")
end

mw.core.GF.EnsureDB()
mw.core.GF.GetConf("party").enabled = true
mw.core.GF.GetConf("raid").enabled = true
local group = Rows.Open(mw, "party").groupBox
Settle()
group:Refresh("SETTINGS")
local name = assert(group._textHandles.name, "group name handle missing")
Click(name)
assert(group._selectedHandle == name, "group click did not select name")
CheckPopupKeys(group, name)
CheckPan(group, name, "OnDragStop")
CheckPan(group, group._mock, "OnMouseUp")
M.ClearHistory()
QuickMove(name, group._dragFrame, function()
    local ok, x, y = group:NudgeHandleExact(name._key, 0, 0)
    assert(ok)
    return x, y
end, "party")
InterruptedDrag(M.cache.gf_editor.editorUI, group, name, group._dragFrame, "party", "raid", "gf_")
local ok, x, y = group:NudgeHandleExact(name._key, 5, -3)
assert(ok, "group exact nudge refused") Settle()
local moved, movedX, movedY = group:NudgeHandleExact(name._key, 0, 0)
assert(moved and movedX == x + 5 and movedY == y - 3, "group exact nudge result")
assert(M.Undo(), "group nudge undo refused") Settle()
local restored, undoX, undoY = group:NudgeHandleExact(name._key, 0, 0)
assert(restored and undoX == x and undoY == y, "group undo result")
assert(M.Redo(), "group nudge redo refused") Settle()
Click(name)
assert(group:GetScript("OnKeyDown"))(group, "RIGHT") Settle()
local arrow, arrowX, arrowY = group:NudgeHandleExact(name._key, 0, 0)
assert(arrow and arrowX == x + 6 and arrowY == y - 3, "group arrow nudge result")
assert(group:GetScript("OnKeyDown"))(group, "TAB")
assert(group._selectedHandle and group._selectedHandle ~= name, "group Tab did not cycle selection")
do
    local propagate = group.SetPropagateKeyboardInput
    group.SetPropagateKeyboardInput = function() error("group preview set keyboard propagation in combat") end
    combatLocked = true
    group:GetScript("OnKeyDown")(group, "RIGHT")
    combatLocked = false
    group.SetPropagateKeyboardInput = propagate
end
-- Native keyboard setters can be hooked. Both releases must visit shared
-- handles once per invocation, even when one setter initiates another release.
do
    local calls, nestedCalls = 0, 0
    local handle = { SetPropagateKeyboardInput = function(_, propagate)
        assert(propagate == true)
        calls = calls + 1
    end }
    local nested = { handles = { handle, handle }, SetPropagateKeyboardInput = function()
        nestedCalls = nestedCalls + 1
    end }
    local owner = { handles = { handle }, _handleList = { handle } }
    owner.SetPropagateKeyboardInput = function() M.PreviewHelpers.ReleaseKeyboardCapture(nested) end
    owner._handleList[2] = owner
    for i = 1, 2 do M.PreviewHelpers.ReleaseKeyboardCapture(owner) end
    assert(calls == 4 and nestedCalls == 2, "duplicate or skipped keyboard release")
end
local function SnapFixture(scale)
    local function Region(x, y, w, h)
        local frame = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
        frame:SetSize(w / scale, h / scale)
        frame.left, frame.bottom = x / scale, y / scale
        frame.GetEffectiveScale = function() return scale end
        return frame
    end
    local helper = M.PreviewHelpers
    local owner, surface = {}, Region(0, 0, 240, 200)
    local moving = Region(10, 10, 10, 10)
    local target = Region(50, 80, 20, 20)
    local hidden = Region(48, 10, 10, 10)
    hidden:Hide()
    helper.BeginPreviewSnap(owner, moving, surface, nil, { moving, target, hidden })
    local x, y = helper.ApplyPreviewSnap(owner, 1, 0)
    assert(x == 1 and y == 0, "a click should not activate snapping")
    x, y = helper.ApplyPreviewSnap(owner, 27, 57)
    assert(x == 30 and y == 60, "snap must line up both edges in cursor units")
    local snap = owner._msufPreviewSnap
    assert(snap.vertical:IsShown() and snap.horizontal:IsShown(), "snap guides were absent")
    altDown = true
    x, y = helper.ApplyPreviewSnap(owner, 27, 57)
    assert(x == 27 and y == 57 and not snap.vertical:IsShown(), "Alt did not bypass snapping")
    altDown = false
    assert(helper.ApplyPreviewSnap(owner, 27, 57) == 30, "snapping did not resume at a stationary cursor")
    helper.EndPreviewSnap(owner)
    assert(not snap.vertical:IsShown() and not snap.horizontal:IsShown(), "guide lingered after release")
    helper.TogglePreviewSnap()
    helper.BeginPreviewSnap(owner, moving, surface, nil, { target })
    assert(helper.ApplyPreviewSnap(owner, 27, 57) == 27, "disabled snapping still moved the element")
    helper.TogglePreviewSnap()
end
SnapFixture(0.5)
SnapFixture(2)

local function ExerciseQuickControls(group)
    local gp, registry = M.GroupPage, mw.core.GF.SpellIndicators
    local conf = gp.Conf("raid")
    conf.showName, conf.nameFontSize = true, 12
    group:Refresh("SETTINGS")
    assert(group._msuf2SelectionBar.snap, "group preview has no snap toggle")
    local quick = assert(group._msuf2SelectionBar.quick, "group selection bar has no quick controls")
    Click(group._textHandles.name)
    assert(quick:IsShown() and tonumber(quick.size:GetText()) == 12, "Raid Name size did not bind")
    M.ClearHistory()
    Click(quick.plus)
    assert(gp.Num("raid", "nameFontSize", 12) == 13, "Raid Name size was not written")
    assert(#M.historyUndo == 1 and M.Undo(), "Raid Name size did not create one undo step")
    Settle()
    assert(gp.Num("raid", "nameFontSize", 12) == 12, "Raid Name size undo did not restore the setting")
    -- A typed size and the step of its own button are saved once; a press on another button saves the typed size.
    local keyboard, focused = mw.env.GetCurrentKeyBoardFocus, nil
    mw.env.GetCurrentKeyBoardFocus = function() return focused end
    quick.size.ClearFocus = function(self)
        if not focused then return end
        focused = nil
        MenuWorld.FireScript(self, "OnEditFocusLost")
    end
    local function TypeAndPress(text, button)
        focused = quick.size
        MenuWorld.FireScript(quick.size, "OnEditFocusGained")
        quick.size:SetText(text)
        M.ClearHistory()
        MenuWorld.FireScript(button, "OnMouseDown", "LeftButton")
        if button == quick.plus then Click(button) end
    end
    TypeAndPress("17", quick.plus)
    assert(gp.Num("raid", "nameFontSize", 12) == 18 and #M.historyUndo == 1 and not focused, "+ did not save the typed size once with its step")
    TypeAndPress("12", quick.anchor)
    assert(gp.Num("raid", "nameFontSize", 12) == 12 and not focused, "another button discarded the typed size")
    quick.size.ClearFocus, mw.env.GetCurrentKeyBoardFocus = nil, keyboard
    gp.Set("raid", "dispelSymbolEnabled", true, "visual")
    gp.Set("raid", "dispelSymbolSize", 14, "visual")
    -- Select the part in the editor, as the preview has no manual layer picker.
    assert(M.cache.gf_editor.editorUI:SelectPart("Dispel Symbol", true, nil, "all"))
    Settle()
    group:Refresh("SETTINGS")
    local dispel = assert(group._handles.dispelSymbol)
    assert(dispel:IsShown(), "Dispel Symbol handle stayed hidden after selecting its part")
    Click(dispel)
    assert(quick:IsShown() and tonumber(quick.size:GetText()) == 14, "Dispel Symbol size did not bind")
    Click(quick.plus)
    assert(gp.Num("raid", "dispelSymbolSize", 12) == 15, "Dispel Symbol size was not written")
    local open, chooseAnchor = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, values, current, callback)
        assert(#values == 9 and current == gp.Val("raid", "dispelSymbolAnchor", "TOPRIGHT"))
        chooseAnchor = callback
    end
    Click(quick.anchor)
    M.Widgets.OpenDropdown = open
    assert(chooseAnchor, "Dispel Symbol had no quick anchor action")
    chooseAnchor("CENTER")
    assert(gp.Val("raid", "dispelSymbolAnchor", "TOPRIGHT") == "CENTER", "Dispel Symbol anchor was not written")
    Click(group._textHandles.name)
    chooseAnchor("BOTTOMRIGHT")
    assert(gp.Val("raid", "dispelSymbolAnchor", "TOPRIGHT") == "CENTER", "stale anchor action wrote to an old selection")

    -- A size field left and an anchor list picked after a profile switch write nothing into the new profile.
    local core, env, first = mw.core, mw.env, mw.env.MSUF_ActiveProfile
    env.MSUF_GlobalDB.profiles["Quick other"] = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
    local other = env.MSUF_GlobalDB.profiles["Quick other"].gf_raid
    other.nameFontSize, other.dispelSymbolAnchor = 20, "LEFT"
    assert(quick:IsShown() and tonumber(quick.size:GetText()) == 12, "Raid Name size did not bind again")
    MenuWorld.FireScript(quick.size, "OnEditFocusGained")
    assert(core.Require("MSUF_SwitchProfile", "test")("Quick other"))
    MenuWorld.FireScript(quick.size, "OnEditFocusLost")
    Settle()
    assert(gp.Num("raid", "nameFontSize", 12) == 20, "a focused size field wrote into the new profile")
    assert(tonumber(quick.size:GetText()) == 20, "the size field still shows the old profile")
    Click(dispel)
    M.Widgets.OpenDropdown = function(_, _, _, callback) chooseAnchor = callback end
    Click(quick.anchor)
    M.Widgets.OpenDropdown = open
    assert(core.Require("MSUF_SwitchProfile", "test")(first))
    assert(core.Require("MSUF_SwitchProfile", "test")("Quick other"))
    Settle()
    chooseAnchor("BOTTOMRIGHT")
    assert(gp.Val("raid", "dispelSymbolAnchor", "TOPRIGHT") == "LEFT", "an open anchor list wrote into the new profile")
    assert(core.Require("MSUF_SwitchProfile", "test")(first))
    Settle()
    group:Refresh("SETTINGS")

    conf = gp.Conf("raid")
    local defaults = registry.SpecDefaults
    defaults.PreviewTest = { PreviewAura = { enabled = true, placed = { type = "bar", size = 11, anchor = "LEFT" } } }
    conf.spellIndicators = { enabled = true, spec = "multi", specs = {} }
    local item = { spellIndicatorSlot = true, visual = "bar", size = 11, anchor = "LEFT",
        display = "PreviewAura", auraName = "PreviewAura", specKey = "PreviewTest" }
    local spell = assert(group:EnsureSpellIndicatorHandle(item, 1))
    spell:Show()
    assert(spell:GetScript("OnClick"))(spell, "LeftButton")
    assert(quick:IsShown() and tonumber(quick.size:GetText()) == 11, "compiled spell size did not bind")
    assert(not conf.spellIndicators.specs.PreviewTest, "reading compiled spell mutated its saved config")
    assert(quick.plus:GetScript("OnClick"))(quick.plus, "LeftButton")
    local placed = conf.spellIndicators.specs.PreviewTest.PreviewAura.placed
    assert(placed.size == 12 and placed.type == "bar", "compiled spell shape or size was not preserved")
    assert(item.size == 11, "spell update wrote into its compiled preview slot")
    defaults.PreviewTest = nil
end
group = Rows.Open(mw, "raid").groupBox
Settle()
ExerciseQuickControls(group)

-- Escape closes a preview popup only, from its first opening on: a new frame is already shown, and the
-- client reads key propagation after the key handler.
do
    local helpers, create = M.PreviewHelpers, M.CreateMenuPopupPanel
    local propagate, keyboard
    M.CreateMenuPopupPanel = function(...)
        local frame = create(...)
        MenuWorld.FireVisibilityScripts(frame)
        frame.SetPropagateKeyboardInput = function(_, value) propagate = value end
        frame.EnableKeyboard = function(_, value) keyboard = value end
        return frame
    end
    helpers._previewControlsHelpPopup = nil
    local popup = helpers.ShowPreviewControlsHelp(group)
    M.CreateMenuPopupPanel = create
    assert(popup:IsShown() and keyboard == true and propagate == true, "a new preview popup does not listen for Escape")
    popup:GetScript("OnKeyDown")(popup, "A")
    assert(popup:IsShown() and propagate == true, "preview popup kept a game key")
    popup:GetScript("OnKeyDown")(popup, "ESCAPE")
    assert(not popup:IsShown() and propagate == false, "Escape on a preview popup also closes the menu")
    combatLocked, propagate = true, nil
    popup:Show()
    assert(keyboard == false and propagate == nil, "preview popup changed key propagation in combat")
    combatLocked = false
    popup:Hide()

    -- A long line wraps inside the popup, pushes the next one down and never runs under the button.
    local function Wrapped(self)
        assert(self:GetWidth() == 352, "a help line has no fixed text width")
        return 13 * math.max(1, math.ceil(#self:GetText() * 6 / self:GetWidth()))
    end
    for _, fs in ipairs(popup._lines) do
        assert(fs.wordWrap ~= false and (fs.maxLines or 0) ~= 1, "a help line cannot wrap")
        fs.GetStringHeight = Wrapped
    end
    for _, case in ipairs({ { 5, 180 }, { 6, 60 }, { 2, 60 }, { 5, 20 } }) do
        local lines = {}
        for i = 1, case[1] do lines[i] = ("ж"):rep(case[2] / 2) end
        helpers.ShowPreviewControlsHelp(group, { lines = lines })
        local bottom = 0
        for i, fs in ipairs(popup._lines) do
            assert(fs:IsShown() == (i <= #lines), "help line " .. i .. " has the wrong visibility")
            local point, relative, relativePoint, _, y = fs:GetPoint(1)
            assert(point == "TOPLEFT" and relative == (i == 1 and popup or popup._lines[i - 1])
                and relativePoint == (i == 1 and "TOPLEFT" or "BOTTOMLEFT"), "help line " .. i .. " does not follow the line above")
            if fs:IsShown() then bottom = bottom - y + fs:GetStringHeight() end
        end
        local _, _, _, _, up = popup._close:GetPoint(1)
        assert(bottom <= popup:GetHeight() - up - popup._close:GetHeight() - 8,
            ("%d help lines end at %.0f in a popup of %.0f"):format(#lines, bottom, popup:GetHeight()))
        assert(popup:GetHeight() >= 188, "the help popup shrank below its size")
    end
    assert(popup:GetHeight() == 188, "a short help text left the popup tall")
    popup:Hide()
end

-- What is typed into a row and not confirmed belongs to the profile it was typed for: after a switch the box drops it and
-- shows the value of the new profile, however the box is left.
do
    local core, env, first, second = mw.core, mw.env, mw.env.MSUF_ActiveProfile, "Typed other"
    local function Switch(name) assert(core.Require("MSUF_SwitchProfile", "test")(name)); Settle() end
    local function Player(name) return env.MSUF_GlobalDB.profiles[name].player end
    -- Both profiles hold the same font size: the row's value alone does not tell them apart.
    Player(first).nameFontSize, Player(first).offsetX = 14, -300
    env.MSUF_GlobalDB.profiles[second] = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
    Player(second).offsetX = -260
    local rows = { nameFontSize = "player.nameFontSize", offsetX = "player.offsetX",
        anchorFrameName = function(row) return row.control:find("anchoring.custom.value", 1, true) end }
    local function Box(key)
        local widget = Rows.Show(mw, "player", rows[key])
        local set = widget.editBox and widget.SetValue
        if set and not widget.reportsValue then
            -- The client reports every changed slider value.
            widget.reportsValue = true
            widget.SetValue = function(self, value)
                local old = self:GetValue()
                set(self, value)
                if self:GetValue() ~= old then MenuWorld.FireScript(self, "OnValueChanged", self:GetValue()) end
            end
        end
        return widget.editBox or widget
    end
    -- The fixture has no keyboard focus: a box keeps it until it is cleared, then the client runs OnEditFocusLost.
    local function Type(edit, text)
        local held = true
        edit.HasFocus = function() return held end
        edit.ClearFocus = function(self)
            if held then held = false; MenuWorld.FireScript(self, "OnEditFocusLost") end
        end
        MenuWorld.FireScript(edit, "OnEditFocusGained")
        if text then edit:SetText(text) end
    end
    local function Leave(edit, how)
        if how == "click elsewhere" then edit:ClearFocus() else MenuWorld.FireScript(edit, how) end
        Settle()
    end
    for _, step in ipairs({
        { "nameFontSize", "20", "click elsewhere" }, { "nameFontSize", "20", "OnEnterPressed" },
        { "offsetX", "-100", "click elsewhere" }, { "offsetX", "-100", "OnEnterPressed" }, { "offsetX", "-100", "OnEscapePressed" },
        -- Only the focus, nothing typed: the box still held the old profile's text.
        { "offsetX", false, "click elsewhere" }, { "offsetX", false, "OnEnterPressed" },
        { "anchorFrameName", "MSUF_player", "OnEnterPressed" },
    }) do
        local key, text, how = step[1], step[2], step[3]
        local old, new, edit = Player(first)[key], Player(second)[key], Box(key)
        Type(edit, text)
        Switch(second)
        Leave(edit, how)
        local where = ("%s, %s for another profile, then %s"):format(key, text and "typed " .. text or "focused", how)
        assert(Player(second)[key] == new, where .. ": the new profile now has " .. tostring(Player(second)[key]))
        assert(edit:GetText() == tostring(new or ""), where .. ": the box shows " .. tostring(edit:GetText()))
        Switch(first)
        assert(Player(first)[key] == old, where .. ": the old profile now has " .. tostring(Player(first)[key]))
    end
    for key, value in pairs({ nameFontSize = 20, offsetX = -100 }) do
        local edit = Box(key)
        Type(edit, tostring(value))
        Leave(edit, "click elsewhere")
        assert(Player(first)[key] == value, key .. " typed without a switch was not saved")
    end
    -- A slider still held when the profile changes lets go: the new profile keeps its own value.
    do
        Box("nameFontSize")
        local slider = Rows.Show(mw, "player", rows.nameFontSize)
        local old, new = Player(first).nameFontSize, Player(second).nameFontSize
        cursorX, mouseDown = slider:GetLeft() + slider:GetWidth() * 0.6, true
        MenuWorld.FireScript(slider, "OnMouseDown", "LeftButton")
        local dragged = Player(first).nameFontSize
        assert(slider._msuf2HistoryTransaction == true, "Suite expects a boolean during the slider transaction")
        assert(dragged ~= old and dragged ~= new, "the pressed slider wrote nothing")
        Switch(second)
        local held = slider:GetScript("OnUpdate")
        if held then held(slider, 0) end
        mouseDown = false
        MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
        Settle()
        assert(Player(second).nameFontSize == new, "a held slider wrote " .. tostring(Player(second).nameFontSize) .. " into the new profile")
        assert(not slider:GetScript("OnUpdate") and not slider._msuf2HistoryTransaction)
        assert(slider:GetValue() == new, "the released slider shows " .. tostring(slider:GetValue()))
        Switch(first)
        assert(Player(first).nameFontSize == dragged, "the old profile lost the dragged value")

        -- A second press can reach the new profile before the old release timer runs.
        cursorX, mouseDown = slider:GetLeft() + slider:GetWidth() * 0.4, true
        MenuWorld.FireScript(slider, "OnMouseDown", "LeftButton")
        assert(core.Require("MSUF_SwitchProfile", "test")(second))
        mouseDown = false
        MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
        assert(Player(second).nameFontSize == new)
        cursorX, mouseDown = slider:GetLeft() + slider:GetWidth() * 0.5, true
        MenuWorld.FireScript(slider, "OnMouseDown", "LeftButton")
        local token = assert(core.History.OpenHistoryTransaction())
        Settle()
        assert(M.IsHistoryTransactionActive(token), "the previous profile's release ended the new drag")
        cursorX = slider:GetLeft() + slider:GetWidth() * 0.72
        MenuWorld.FireScript(slider, "OnUpdate", 0)
        mouseDown = false
        MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
        Settle()
        assert(Player(second).nameFontSize ~= new and #M.historyUndo == 1 and M.Undo())
        Settle()
        assert(Player(second).nameFontSize == new, "one Undo did not restore the new profile's value")
        Switch(first)
    end
    -- A context variant reapplies the same profile. Its slider step must still finish.
    do
        local inGroup, inInstance = env.IsInGroup, env.IsInInstance
        local grouped = false
        env.IsInGroup = function() return grouped end
        env.IsInInstance = function() return false, "none" end
        local db = M.EnsureDB()
        assert(core.ProfileVariants.Replace(db, { version = 1, entries = {
            { name = "Grouped", enabled = true, conditions = { context = "world" },
                patch = { { path = { "target", "width" }, value = 251 } } },
        } }))
        Settle()
        Box("nameFontSize")
        local slider = Rows.Show(mw, "player", rows.nameFontSize)
        local old, before = db.player.nameFontSize, #M.historyUndo
        cursorX, mouseDown = slider:GetLeft() + slider:GetWidth() * 0.3, true
        MenuWorld.FireScript(slider, "OnMouseDown", "LeftButton")
        assert(db.player.nameFontSize ~= old and db.target.width ~= 251)
        grouped = true
        mw.world:FireEvent("GROUP_ROSTER_UPDATE")
        Settle()
        assert(M.EnsureDB() == db and db.target.width == 251, "variant did not apply to the current profile")
        mouseDown = false
        MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
        Settle()
        assert(not core.History.OpenHistoryTransaction(), "a variant change left the slider transaction open")
        assert(#M.historyUndo == before + 1 and M.Undo())
        Settle()
        assert(db.player.nameFontSize == old, "Undo lost the original slider value")
        local shown = db.player.showName
        Rows.Show(mw, "player", "player.showName"):Click("LeftButton")
        Settle()
        assert(db.player.showName ~= shown and #M.historyUndo == before + 1 and M.Undo(), "toggle did not get its own step")
        Settle()
        assert(db.player.showName == shown)
        assert(core.ProfileVariants.Replace(db, nil))
        env.IsInGroup, env.IsInInstance = inGroup, inInstance
        Settle()
    end
    -- Menu scale previews the drag, then commits only on release, even if OnUpdate has not run yet.
    do
        local slider, hit = M.frame.menuScaleSlider, M.frame.menuScaleControl.sliderHit
        local function General(name) return env.MSUF_GlobalDB.profiles[name].general end
        local before, other = General(first).slashMenuScale, General(second).slashMenuScale
        General(first).slashMenuScale, General(second).slashMenuScale = 1, 1.2
        M.frame.RefreshMenuScaleControl()
        slider:SetWidth(100)
        for _, tick in ipairs({ false, true }) do
            cursorX, mouseDown = 40, true
            MenuWorld.FireScript(hit, "OnMouseDown", "LeftButton")
            assert(slider:GetValue() ~= 100 and slider:GetScript("OnUpdate"))
            Switch(second)
            if tick then MenuWorld.FireScript(slider, "OnUpdate", 0) end
            mouseDown = false
            MenuWorld.FireScript(hit, "OnMouseUp", "LeftButton")
            Settle()
            assert(General(second).slashMenuScale == 1.2, "a held menu scale changed the new profile")
            assert(not slider:GetScript("OnUpdate") and not slider._msuf2MenuScaleDragging)
            local shown = slider:GetValue()
            M.frame.RefreshMenuScaleControl()
            assert(shown == slider:GetValue(), "the footer still shows the cancelled drag")
            Switch(first)
            assert(General(first).slashMenuScale == 1, "a cancelled menu scale drag committed")
        end
        General(first).slashMenuScale, General(second).slashMenuScale = before, other
        M.frame.RefreshMenuScaleControl()
    end
    -- The name for a new profile is a draft of no profile: a switch leaves it in its box.
    assert(M.SelectPage("profiles")); Settle()
    local draft = assert(M.RuntimeControlCatalog.Get(M.ControlMeta("profiles", "advanced", "draft.create_copy_name").controlId)).widget
    Type(draft, "Typed third")
    Switch(second)
    Leave(draft, "click elsewhere")
    assert(draft:GetText() == "Typed third", "a profile switch dropped the name typed for a new profile")
    Switch(first)
end

local schema = M.EnsureDB()
local marker = schema.player.nameOffsetX
group:Hide()
mw.M.HideSlashMenuAndMinibar(mw.win)
assert(schema.player.nameOffsetX == marker, "closing previews wrote a setting")
-- The native aura addon is deliberately absent from MenuWorld. Its one-time
-- demand-load diagnostic is expected when a real unit is applied; every other
-- report is an error. Aura rendering/lifecycle is covered by the scene tests.
assert(#mw.world.reported <= 1, table.concat(mw.world.reported, "\n"))
for _, report in ipairs(mw.world.reported) do
    assert(report == "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING", report)
end
print("PASS preview interaction " .. flavor .. ": click, nudge, drag, snap, quick controls, reset, undo/redo, Tab, close")
