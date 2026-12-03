-- Real menu mouse and keyboard scripts against the native timer sample and profile owner.
return function(world, mw)
    local M, env, bars = mw.M, mw.env, mw.core.TimerBars
    local old = env.MSUF_DB.general
    old.castbarTimers = nil -- pre-timer profile; browsing must keep it sparse
    old.castbarPlayerTimePosition, old.castbarPlayerTimeOffsetX, old.castbarPlayerTimeOffsetY = "BELOW", 8, 4
    old.castbarPlayerSpellNamePosition, old.castbarPlayerTextOffsetX, old.castbarPlayerTextOffsetY = "LEFT", 6, 3
    local ui = assert(M.EditorPilot.Open("all frames", "timer:breath"))
    local preview = assert(ui.castPreview)
    local api, sample = M.TimerBarPreview, assert(preview.timerSample)
    local canvas = preview.timerCanvas
    for _, id in ipairs(bars.Order) do
        if bars.IsAvailable(id) then
            assert(ui:SelectPart("timer:" .. id))
            local point, anchor, relative, x, y = sample.frame:GetPoint()
            assert(point == "CENTER" and anchor == preview.castSlot and relative == "CENTER" and x == 0 and y == 0,
                id .. " did not replace the default cast in its original slot")
        end
    end
    assert(ui:SelectPart("timer:breath") and not old.castbarTimers) -- selecting examples never moves a live bar
    -- The widget provider doesn't resolve mixed-parent anchors or cursor/scale.
    canvas:SetSize(520, 360)
    preview:Refresh()
    local key = "general.castbarTimers.breath."
    local label = assert(api.EditorHandle(preview, key .. "labelX"))
    local time = assert(api.EditorHandle(preview, key .. "timeY"))
    local bar = assert(api.EditorHandle(preview, key .. "y"))
    assert(api.EditorHandle(preview, key .. "labelY") == label and api.EditorHandle(preview, key .. "timeX") == time)
    assert(api.EditorHandle(preview, key .. "x") == bar and not api.EditorHandle(preview, key .. "width"))
    assert(not api.EditorHandle(preview, "general.castbarTimers.fatigue.x") and old.castbarTimers == nil)
    local cx, cy = 250, 150
    env.GetCursorPosition = function() return cx, cy end
    env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.ColorPickerFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.ColorPickerFrame:Hide()
    sample.frame.GetEffectiveScale = function(self) return .8 * self:GetScale() end
    local fire = world.FireScript
    local function Drag(grip, dx, dy)
        fire(grip, "OnMouseDown", "LeftButton")
        fire(grip, "OnDragStart")
        assert(grip:GetScript("OnUpdate"), "timer grip did not take drag ownership")
        cx, cy = cx + dx, cy + dy
        fire(grip, "OnUpdate", 0.016)
    end
    local function Value(part, x, y)
        assert(bars.Get("breath", part .. "X") == x and bars.Get("breath", part .. "Y") == y,
            string.format("%s offsets %s %s, expected %s %s", part, bars.Get("breath", part .. "X"), bars.Get("breath", part .. "Y"), x, y))
    end
    local function End(grip)
        fire(grip, "OnDragStop")
        assert(not grip:GetScript("OnUpdate"), "idle timer grip kept a ticker")
    end

    local scale = sample.frame:GetEffectiveScale()
    Drag(label, 10 * scale, 9 * scale)
    assert(sample.labelX == 16 and sample.labelY == 12 and old.castbarTimers == nil)
    fire(canvas, "OnKeyDown", "ESCAPE")
    End(label)
    assert(sample.labelPosition == "" and old.castbarTimers == nil, "cancel created an inherited override")

    local before = M.GetHistoryState().undoCount
    Drag(time, 11 * scale, -8 * scale)
    assert(sample.timeX == 21 and sample.timeY == -4 and old.castbarTimers == nil)
    End(time)
    Value("time", 21, -4)
    assert(bars.Get("breath", "timePosition") == "BELOW" and old.castbarPlayerTimeOffsetX == 8)
    assert(M.GetHistoryState().undoCount == before + 1 and M.Undo(), "two timer axes must undo as one")
    assert(bars.Get("breath", "timePosition") == "" and bars.Get("breath", "timeX") == 0)
    assert(M.Redo())
    Value("time", 21, -4)
    preview:Refresh()
    local p, initialY = preview.timerPlacement, bars.Get("breath", "y")
    scale = sample.frame:GetEffectiveScale()
    Drag(bar, 175 * scale * p.ratioX, -63 * scale * p.ratioY)
    assert(bars.Get("breath", "x") == 0)
    End(bar)
    assert(bars.Get("breath", "x") == 175 and bars.Get("breath", "y") == initialY - 63)
    assert(bars.Get("fatigue", "x") == 0)
    Drag(label, 6 * scale, 5 * scale)
    End(label)
    Value("label", 12, 8)
    fire(canvas, "OnKeyDown", "RIGHT")
    Value("label", 13, 8)
    env.ColorPickerFrame:Show()
    fire(canvas, "OnKeyDown", "RIGHT")
    Value("label", 13, 8)
    env.ColorPickerFrame:Hide()
    fire(preview.typeButton, "OnClick", "LeftButton")
    assert(M.Widgets.IsDropdownOpen())
    fire(canvas, "OnKeyDown", "RIGHT")
    Value("label", 13, 8)
    fire(preview.typeButton, "OnClick", "LeftButton")
    assert(not M.Widgets.IsDropdownOpen())
    env.IsShiftKeyDown = function() return true end
    fire(canvas, "OnKeyDown", "UP")
    Value("label", 13, 13)
    env.IsShiftKeyDown = function() return false end

    -- A stale mouse-up must never write to the replacement profile, another
    -- timer, or a hidden editor. Reopening must paint the committed values.
    local previous = env.MSUF_DB
    Drag(bar, 75, 12)
    env.MSUF_DB = { general = {} }
    End(bar)
    assert(env.MSUF_DB.general.castbarTimers == nil and previous.general.castbarTimers.breath.x == 175)
    env.MSUF_DB = previous
    preview:Refresh()
    Drag(time, 16, -24)
    assert(ui:SelectPart("timer:fatigue"))
    End(time)
    assert(bars.Get("fatigue", "timeX") == 0 and bars.Get("breath", "timeX") == 21)
    assert(ui:SelectPart("timer:breath"))
    Drag(bar, -41, 58)
    fire(bar, "OnEvent", "PLAYER_REGEN_DISABLED")
    End(bar)
    assert(bars.Get("breath", "x") == 175)
    Drag(bar, -41, 58)
    fire(canvas, "OnHide")
    End(bar)
    assert(ui:SelectPart("Castbar") and ui:SelectPart("timer:breath"))
    assert(sample.x == 175 and sample.labelX == 13 and sample.timeX == 21)
    assert(api.EditorHandle(preview, key .. "x") == bar, "reopen rebuilt timer grips")

    -- At opposing legal extremes the time remains inside the canvas.
    for _, direction in ipairs({ -1, 1 }) do
        assert(bars.SavePosition("breath", direction * 2000, -direction * 1200))
        assert(bars.SaveTextPosition("breath", "time", direction < 0 and "LEFT" or "RIGHT", direction * 300, -direction * 300))
        preview:Refresh()
        local _, anchor, _, x, y = sample.frame:GetPoint()
        local s = sample.frame:GetScale()
        assert(anchor == preview.castSlot and (direction * x + sample.frame:GetWidth() / 2 + 298) * s <= canvas:GetWidth() / 2 + 1)
        assert((-direction * y + 300 + time:GetHeight() / 2) * s <= canvas:GetHeight() / 2 + 1)
    end
    fire(time, "OnMouseDown", "LeftButton")
    fire(canvas, "OnKeyDown", "LEFT")
    Value("time", 299, -300)
    assert(not bars.IsPreview(), "menu gestures started live timers")
    local function Setting(field)
        local part = ui.partByKey["timer:breath"]
        for _, row in ipairs(part.settings) do
            if row.savedKey == key .. field then
                assert(ui:Reveal("all frames", part.key, row))
                return assert(ui.unitEditorWidgets[row.key])
            end
        end
    end
    fire(assert(Setting("ownSize")), "OnClick", "LeftButton")
    fire(assert(Setting("width")), "OnValueChanged", 310)
    assert(sample.ownSize and sample.frame:GetWidth() == 310 and bars.Get("breath", "width") == 310,
        string.format("right-hand timer size did not repaint (sample %s/%s, profile %s/%s)", tostring(sample.ownSize),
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
    assert(sample.r == .12 and sample.g == .37 and sample.b == .88)
end
