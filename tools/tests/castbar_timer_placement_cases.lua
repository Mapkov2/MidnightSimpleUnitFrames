-- Real menu mouse and keyboard scripts against the Player preview's timer sample (Player > Castbar) and the profile owner.
return function(world, mw)
    local M, env, bars = mw.M, mw.env, mw.core.TimerBars
    local old = env.MSUF_DB.general
    old.castbarTimers = nil -- pre-timer profile; browsing must keep it sparse
    old.castbarPlayerTimePosition, old.castbarPlayerTimeOffsetX, old.castbarPlayerTimeOffsetY = "BELOW", 8, 4
    old.castbarPlayerSpellNamePosition, old.castbarPlayerTextOffsetX, old.castbarPlayerTextOffsetY = "LEFT", 6, 3
    local cx, cy = 250, 150
    env.GetCursorPosition = function() return cx, cy end
    env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.ColorPickerFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.ColorPickerFrame:Hide()
    local ui = assert(M.EditorPilot.Open("player", "timer:breath"))
    ui.body:SetSize(1250, 540)
    ui:Layout()
    mw:RunTimers()
    local box = ui.unitBox
    for _, id in ipairs(bars.Order) do
        if bars.IsAvailable(id) then
            assert(ui:SelectPart("timer:" .. id))
            assert(box._msuf2TimerSample.id == id and box._msuf2TimerHolder:IsShown(), id .. " drew no sample on the Player preview")
        end
    end
    assert(ui:SelectPart("timer:breath") and not old.castbarTimers) -- selecting a timer never moves a live bar
    mw:RunTimers()
    local api, sample = M.TimerBarPreview, box._msuf2TimerSample
    local part, key = ui.partByKey["timer:breath"], "general.castbarTimers.breath."
    local function Row(field)
        for _, row in ipairs(part.settings) do
            if row.savedKey == key .. field then return row end
        end
    end
    -- Each placed row answers with its handle on the Player preview (UnitEditor PreviewField).
    local Field = ui.mod.adapter.PreviewField
    local label = assert(Field(ui, part, Row("labelX")))
    local time = assert(Field(ui, part, Row("timeY")))
    local bar = assert(Field(ui, part, Row("y")))
    assert(Field(ui, part, Row("labelY")) == label and Field(ui, part, Row("timeX")) == time)
    assert(Field(ui, part, Row("x")) == bar and not Field(ui, part, Row("width")))
    assert(bar == box.handleTimer_breath_bar and label == box.handleTimer_breath_label and time == box.handleTimer_breath_time)
    local other = box.handleTimer_fatigue_bar
    assert(not (other and other:IsShown()) and old.castbarTimers == nil, "another timer kept its handle on the preview")
    local fire = world.FireScript
    -- A move of (dx, dy) in the timer's own offsets: the cursor moves by the preview's scale and the timer's ratio to the frame.
    -- The preview ignores a hand tremor under 3 px, so the cursor first leaves the press point, then stops at the target.
    local pressX, pressY
    local function Press(grip)
        fire(grip, "OnMouseDown", "LeftButton")
        fire(grip, "OnDragStart")
        assert(box.dragFrame._handle == grip, "the timer handle did not take the drag")
        pressX, pressY = cx, cy
    end
    local function Move(dx, dy)
        local k = box._mockEffectiveScale * box.canvas:GetEffectiveScale() * box._msuf2TimerRatio
        cx, cy = pressX + 40, pressY + 40
        fire(box.dragFrame, "OnUpdate", 0.016)
        cx, cy = pressX + dx * k, pressY + dy * k
        fire(box.dragFrame, "OnUpdate", 0.016)
    end
    local function Drag(grip, dx, dy)
        Press(grip)
        Move(dx, dy)
    end
    local function End(grip)
        fire(grip, "OnDragStop")
        fire(grip, "OnMouseUp", "LeftButton")
        mw:RunTimers()
        assert(not box.dragFrame._handle and not box.dragFrame:GetScript("OnUpdate"), "an idle timer handle kept its drag")
    end
    local function Value(field, x, y)
        assert(bars.Get("breath", field .. "X") == x and bars.Get("breath", field .. "Y") == y,
            string.format("%s offsets %s %s, expected %s %s", field, bars.Get("breath", field .. "X"), bars.Get("breath", field .. "Y"), x, y))
    end

    -- Moving an inherited text freezes the castbar's anchor and offsets: the anchor and both axes are one undo step.
    local before = M.GetHistoryState().undoCount
    Drag(label, 10, 9)
    End(label)
    Value("label", 16, 12)
    assert(bars.Get("breath", "labelPosition") == "LEFT" and old.castbarPlayerTextOffsetX == 6)
    assert(M.GetHistoryState().undoCount == before + 1 and M.Undo(), "a label move must undo as one step")
    assert(bars.Get("breath", "labelPosition") == "" and bars.Get("breath", "labelX") == 0, "undo kept the frozen label anchor")
    before = M.GetHistoryState().undoCount
    Drag(time, 11, -8)
    End(time)
    Value("time", 21, -4)
    assert(bars.Get("breath", "timePosition") == "BELOW" and old.castbarPlayerTimeOffsetX == 8)
    assert(M.GetHistoryState().undoCount == before + 1 and M.Undo(), "two timer axes must undo as one")
    assert(bars.Get("breath", "timePosition") == "" and bars.Get("breath", "timeX") == 0)
    assert(M.Redo())
    Value("time", 21, -4)
    mw:RunTimers()
    local initialY = bars.Get("breath", "y")
    Drag(bar, 175, -63)
    End(bar)
    assert(bars.Get("breath", "x") == 175 and bars.Get("breath", "y") == initialY - 63,
        string.format("bar at %s %s, expected 175 %s", bars.Get("breath", "x"), bars.Get("breath", "y"), initialY - 63))
    assert(bars.Get("fatigue", "x") == 0, "moving one timer moved another")
    Drag(label, 6, 5)
    End(label)
    Value("label", 12, 8)
    -- The arrow keys nudge the selected handle; an open color picker or list keeps the key; Shift moves five.
    assert(box._selectedHandle == label)
    fire(box, "OnKeyDown", "RIGHT")
    Value("label", 13, 8)
    env.ColorPickerFrame:Show()
    fire(box, "OnKeyDown", "RIGHT")
    Value("label", 13, 8)
    env.ColorPickerFrame:Hide()
    M.Widgets.OpenDropdown(box, { { value = 1, text = "One" } }, 1, function() end)
    assert(M.Widgets.IsDropdownOpen())
    fire(box, "OnKeyDown", "RIGHT")
    Value("label", 13, 8)
    M.Widgets.CloseDropdown()
    assert(not M.Widgets.IsDropdownOpen())
    env.IsShiftKeyDown = function() return true end
    fire(box, "OnKeyDown", "UP")
    Value("label", 13, 13)
    env.IsShiftKeyDown = function() return false end
    -- Another timer's section paints its own sample and handles; the first timer's values stay.
    assert(ui:SelectPart("timer:fatigue"))
    assert(sample.id == "fatigue" and not bar:IsShown() and not label:IsShown(), "the breath handles stayed with Fatigue in focus")
    assert(bars.Get("fatigue", "timeX") == 0 and bars.Get("breath", "timeX") == 21)
    assert(ui:SelectPart("Castbar") and ui:SelectPart("timer:breath"))
    assert(sample.id == "breath" and sample.x == 175 and sample.labelX == 13 and sample.timeX == 21)
    assert(Field(ui, part, Row("x")) == bar, "reopen rebuilt timer handles")
    assert(not bars.IsPreview(), "menu gestures started live timers")

    -- Tab walks the placed handles: from the bar to its label and its time, the keyboard way to the two texts.
    assert(bar._msuf2CommandAction.set() and box._selectedHandle == bar)
    fire(box, "OnKeyDown", "TAB")
    assert(box._selectedHandle == label, "Tab did not move from the timer bar to its label")
    fire(box, "OnKeyDown", "TAB")
    assert(box._selectedHandle == time, "Tab did not move from the timer label to its time")
    env.IsShiftKeyDown = function() return true end
    fire(box, "OnKeyDown", "TAB")
    env.IsShiftKeyDown = function() return false end
    assert(box._selectedHandle == label, "Shift+Tab did not step back to the timer label")

    -- A press that outlives its profile writes into neither one: the replacement gets no timers and the old profile keeps
    -- what it held at the swap, with no move (a) and after one (b).
    local previous, barY = env.MSUF_DB, bars.Get("breath", "y")
    local function Swapped(moved)
        Press(bar)
        if moved then Move(20, 0) end
        local replacement = { general = {} }
        env.MSUF_DB = replacement
        Move(75, 12)
        End(bar)
        assert(replacement.general.castbarTimers == nil, "a drag wrote its timer into the replacement profile")
        env.MSUF_DB = previous
        mw:RunTimers()
        local x = bars.Get("breath", "x")
        assert(x == (moved and 195 or 175) and bars.Get("breath", "y") == barY,
            string.format("the old profile took a write after the swap: %s %s", tostring(x), tostring(bars.Get("breath", "y"))))
    end
    Swapped(false)
    Swapped(true)
    assert(bars.SavePosition("breath", 175, barY))
    mw:RunTimers()

    -- A part switch mid-drag ends the drag where it was: the stale release moves neither timer.
    Drag(time, 16, -24)
    local timeX, timeY = bars.Get("breath", "timeX"), bars.Get("breath", "timeY")
    assert(ui:SelectPart("timer:fatigue"))
    Move(30, 30)
    End(time)
    assert(bars.Get("fatigue", "timeX") == 0 and bars.Get("breath", "timeX") == timeX and bars.Get("breath", "timeY") == timeY,
        string.format("a stale release after a part switch wrote a timer: fatigue %s, breath %s %s (held %s %s), drag %s",
            tostring(bars.Get("fatigue", "timeX")), tostring(bars.Get("breath", "timeX")), tostring(bars.Get("breath", "timeY")),
            tostring(timeX), tostring(timeY), tostring(box.dragFrame._handle)))
    assert(ui:SelectPart("timer:breath"))
    mw:RunTimers()

    -- Combat ends a drag on its next frame: nothing is written after the lock, and the release raises nothing.
    Drag(bar, -41, 58)
    local lockedX, lockedY = bars.Get("breath", "x"), bars.Get("breath", "y")
    env.InCombatLockdown = function() return true end
    mw.core.Util.InCombat("PLAYER_REGEN_DISABLED")
    Move(-90, 20)
    assert(not box.dragFrame._handle and not M.previewHandleDriver, "combat left the drag running")
    End(bar)
    assert(bars.Get("breath", "x") == lockedX and bars.Get("breath", "y") == lockedY, "the drag wrote in combat")
    env.InCombatLockdown = function() return false end
    mw.core.Util.InCombat("PLAYER_REGEN_ENABLED")
    mw:RunTimers()

    -- The preview hidden mid-drag ends the drag and its ticker; shown again, it paints the saved values.
    Drag(bar, 30, -20)
    local hiddenX, hiddenY = bars.Get("breath", "x"), bars.Get("breath", "y")
    world.FireVisibilityScripts(box) -- the client's OnHide and OnShow on Hide() and Show()
    box:Hide()
    assert(not box.dragFrame._handle and not box.dragFrame:GetScript("OnUpdate") and not M.previewHandleDriver,
        "a hidden preview kept its drag")
    Move(90, 40)
    End(bar)
    assert(bars.Get("breath", "x") == hiddenX and bars.Get("breath", "y") == hiddenY, "a hidden preview's drag wrote on")
    box:Show()
    assert(ui:SelectPart("Castbar") and ui:SelectPart("timer:breath"))
    mw:RunTimers()
    assert(sample.x == hiddenX and sample.y == hiddenY and box._msuf2TimerHolder:IsShown(), "reopening lost the saved place")

    -- Esc while a handle is held is the preview's: no cancel and no window close. The drag goes on, and Undo takes the whole
    -- move back in one step.
    local escX, undoBefore = bars.Get("breath", "x"), M.GetHistoryState().undoCount
    Drag(bar, 30, 0)
    fire(box, "OnKeyDown", "ESCAPE")
    fire(M.frame, "OnKeyDown", "ESCAPE")
    assert(box.dragFrame._handle == bar and M.frame:IsShown(), "Esc ended the drag or closed the window")
    Move(45, 0)
    End(bar)
    assert(bars.Get("breath", "x") == escX + 45, "the drag after Esc did not land")
    assert(M.GetHistoryState().undoCount == undoBefore + 1 and M.Undo() and bars.Get("breath", "x") == escX,
        "a drag through Esc did not undo as one step")
    assert(bars.SavePosition("breath", 175, barY))
    mw:RunTimers()
    local function Setting(field)
        assert(ui:Reveal("player", part.key, Row(field)))
        return assert(ui.unitEditorWidgets[Row(field).key])
    end
    fire(assert(Setting("ownSize")), "OnClick", "LeftButton")
    fire(assert(Setting("width")), "OnValueChanged", 310)
    mw:RunTimers()
    assert(sample.ownSize and sample.frame:GetWidth() == 310 and bars.Get("breath", "width") == 310,
        string.format("timer size did not repaint (sample %s/%s, profile %s/%s)", tostring(sample.ownSize),
            tostring(sample.frame:GetWidth()), tostring(bars.Get("breath", "ownSize")), tostring(bars.Get("breath", "width"))))
    assert(not bars.IsPreview())
    local nativePicker, owner = M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, items) owner = items[1] end
    assert(api.OpenColor(bar, "breath"))
    M.Widgets.OpenColorContextPicker = nativePicker
    owner:_msuf2BeginColorInteraction()
    owner._msuf2OnColorChanged(.12, .37, .88)
    owner:_msuf2CommitColorInteraction()
    assert(M.GetHistoryState().undoLabel == M.Format("%s: %s", M.Tr("Breath"), M.Tr("Bar color")))
    mw:RunTimers()
    assert(sample.r == .12 and sample.g == .37 and sample.b == .88)

    -- (e) The fit. At its factory place every timer sits in one slot under the castbar and leaves the frame at least 90 % of its
    -- scale without a timer; at the four far corners (bar +-2000/+-1200, texts +-300) the frame keeps 60 % of it, and the
    -- sample, its three handles and the frame stay inside the canvas. A wide canvas (the scale capped at 100 %) and a short one.
    local canvas = box.canvas
    local FX = { LEFT = 0, CENTER = .5, RIGHT = 1, TOP = .5, BOTTOM = .5, TOPLEFT = 0, TOPRIGHT = 1, BOTTOMLEFT = 0, BOTTOMRIGHT = 1 }
    local FY = { LEFT = .5, CENTER = .5, RIGHT = .5, TOP = 1, BOTTOM = 0, TOPLEFT = 1, TOPRIGHT = 1, BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }
    -- A region's rect in canvas units around the canvas centre, through its anchors and scales.
    local function Rect(r)
        if r == canvas then return -canvas:GetWidth() / 2, -canvas:GetHeight() / 2, canvas:GetWidth() / 2, canvas:GetHeight() / 2 end
        if r.allPoints then return Rect(r.allPoints) end
        local s, p = 1, r
        while p and p ~= canvas do
            s = s * (p.GetScale and p:GetScale() or 1)
            p = p:GetParent()
        end
        local point, rel, relPoint, x, y = r:GetPoint(1)
        local l, b, rr, t = Rect(rel or r:GetParent())
        local px = l + (rr - l) * FX[relPoint or point] + (x or 0) * s
        local py = b + (t - b) * FY[relPoint or point] + (y or 0) * s
        if r:GetNumPoints() >= 2 then
            local _, rel2, point2, x2, y2 = r:GetPoint(2)
            local l2, b2, r2, t2 = Rect(rel2 or r:GetParent())
            local qx, qy = l2 + (r2 - l2) * FX[point2] + (x2 or 0) * s, b2 + (t2 - b2) * FY[point2] + (y2 or 0) * s
            return math.min(px, qx), math.min(py, qy), math.max(px, qx), math.max(py, qy)
        end
        local w, h = r:GetWidth() * s, r:GetHeight() * s
        return px - w * FX[point], py - h * FY[point], px - w * FX[point] + w, py - h * FY[point] + h
    end
    local function Inside(what, r)
        local l, b, rr, t = Rect(r)
        local cw, ch = canvas:GetWidth() / 2 + 0.5, canvas:GetHeight() / 2 + 0.5
        assert(l >= -cw and rr <= cw and b >= -ch and t <= ch,
            string.format("%s left the canvas: %.1f %.1f %.1f %.1f in %dx%d", what, l, b, rr, t, canvas:GetWidth(), canvas:GetHeight()))
    end
    assert(bars.Set("breath", "ownSize", false))
    for _, size in ipairs({ { 610, 360 }, { 610, 230 } }) do
        box:SetSize(size[1] + 20, size[2] + 70)
        canvas:SetSize(size[1], size[2])
        assert(bars.Set("breath", "labelPosition", "") and bars.Set("breath", "timePosition", ""))
        for _, id in ipairs(bars.Order) do assert(bars.SavePosition(id, bars.Default(id, "x"), bars.Default(id, "y"))) end
        assert(ui:SelectPart("Castbar"))
        M.EditorPreview.Fit(box, true)
        mw:RunTimers()
        local plain = box._mockAutoScale
        for _, id in ipairs(bars.Order) do
            if bars.IsAvailable(id) then
                assert(ui:SelectPart("timer:" .. id))
                mw:RunTimers()
                assert(box._mockAutoScale >= 0.9 * plain, string.format("%s at its factory place took the frame from %.3f to %.3f",
                    id, plain, box._mockAutoScale))
                Inside(id .. " sample", sample.frame)
            end
        end
        for _, corner in ipairs({ { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } }) do
            local side = corner[1] < 0 and "LEFT" or "RIGHT"
            assert(bars.SavePosition("breath", 2000 * corner[1], 1200 * corner[2]))
            assert(bars.SaveTextPosition("breath", "time", side, 300 * corner[1], 300 * corner[2]))
            assert(bars.SaveTextPosition("breath", "label", side, 300 * corner[1], 300 * corner[2]))
            assert(ui:SelectPart("Castbar") and ui:SelectPart("timer:breath"))
            mw:RunTimers()
            local where = string.format("breath at %d %d in %dx%d", 2000 * corner[1], 1200 * corner[2], size[1], size[2])
            assert(box._mockAutoScale >= 0.6 * plain - 1e-6, string.format("%s took the frame from %.3f to %.3f", where, plain,
                box._mockAutoScale))
            Inside(where .. ": the sample", sample.frame)
            Inside(where .. ": the bar handle", bar)
            Inside(where .. ": the label handle", label)
            Inside(where .. ": the time handle", time)
            Inside(where .. ": the Player frame", box.mock._body)
        end
    end
end
