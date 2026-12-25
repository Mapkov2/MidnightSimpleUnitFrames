-- menu_window_scale_bounds_smoke.lua <root> <client>
-- The menu scale slider and the window bounds:
--  1 dragging follows the cursor 1:1 along the thumb travel (inverse of SliderThumbX), without native slider jumps;
--  2 at the highest scale the slider reaches, the whole window, its footer and the scale control lie inside UIParent;
--  3 Maximize at that scale fits the screen;
--  4 a saved place off the screen is pulled back in on the first open (load or /reload).
local root, client = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true })
local M, env = mw.M, mw.env
local UIParent = env.UIParent
local win = assert(M.frame)
local bar = assert(M.minimizedBar, "the menu did not create its minimized window")
assert(not bar:IsShown() and bar.restoreButton and bar.closeButton and bar:GetWidth() == M.WindowParts.MINIMIZED_WINDOW_W
    and bar:GetHeight() == M.WindowParts.MINIMIZED_WINDOW_H, "the minimized window is incomplete")
local slider, control = assert(win.menuScaleSlider), assert(win.menuScaleControl)
local general = M.GetGeneralDB()
local savedScale, savedW, savedH = general.slashMenuScale, UIParent.width, UIParent.height
local cursorX, buttonDown = 0, true
local getCursor, buttonDownFn, reduced = env.GetCursorPosition, env.IsMouseButtonDown, M.Theme.ReducedMotionEnabled
env.GetCursorPosition = function() return cursorX, 400 end
env.IsMouseButtonDown = function() return buttonDown end
M.Theme.ReducedMotionEnabled = function() return true end

-- The harness lays nothing out: read the window's rect, in its own units, from its one anchor on UIParent.
local function Scale(frame) return frame:GetEffectiveScale() / UIParent:GetEffectiveScale() end
local function OwnRect(frame)
    local point, relative, relativePoint, x, y = frame:GetPoint(1)
    local s, w, h = Scale(frame), frame:GetWidth(), frame:GetHeight()
    assert(relative == UIParent, "the window is not anchored on UIParent")
    if point == "TOPLEFT" and relativePoint == "BOTTOMLEFT" then return x, y, w, h end
    assert(point == "CENTER" and relativePoint == "CENTER", "unexpected window anchor " .. tostring(point))
    return UIParent.width / s / 2 + x - w / 2, UIParent.height / s / 2 + y + h / 2, w, h
end
win.GetLeft = function(self) return (OwnRect(self)) end
win.GetTop = function(self) return select(2, OwnRect(self)) end
win.GetRight = function(self) local l, _, w = OwnRect(self) return l + w end
win.GetBottom = function(self) local _, t, _, h = OwnRect(self) return t - h end

local function Inside(what, left, right, top, bottom)
    local sw, sh = UIParent.width, UIParent.height
    assert(left >= -0.5 and bottom >= -0.5 and right <= sw + 0.5 and top <= sh + 0.5,
        ("%s %s at %dx%d: %.1f..%.1f x %.1f..%.1f is not inside the screen"):format(client, what, sw, sh, left, right, bottom, top))
end
local function CheckOnScreen(label)
    local s = Scale(win)
    local left, top, w, h = OwnRect(win)
    Inside(label .. ": window", left * s, (left + w) * s, top * s, (top - h) * s)
    -- The footer band is the window's bottom edge; the scale control sits in it, anchored to the window's corner.
    local point, relative, relativePoint, x, y = control:GetPoint(1)
    assert(point == "BOTTOMRIGHT" and relative == win and relativePoint == "BOTTOMRIGHT", "scale control anchor moved")
    local right, bottom = left + w + x, top - h + y
    Inside(label .. ": scale control", (right - control:GetWidth()) * s, right * s, (bottom + control:GetHeight()) * s, bottom * s)
end
local function Drag(dx)
    slider:GetScript("OnMouseDown")(slider, "LeftButton")
    cursorX = cursorX + dx
    local follow = slider:GetScript("OnUpdate")
    if follow then follow(slider, 0.016) end
    slider:GetScript("OnMouseUp")(slider, "LeftButton")
end
local function Percent() return general.slashMenuScale / 0.8 * 100 end
local function FinishAnimation()
    for _ = 1, 40 do
        local state = win._msuf2WindowLayoutAnim
        if not state then break end
        World.FireScript(state.driver, "OnUpdate", .05)
    end
    assert(not win._msuf2WindowLayoutAnim, "animation did not settle")
    mw:RunTimers()
end

-- Exercise the shipped scale setter and both viewport events while the menu is open.
-- The stub models the native UIParent dimension change caused by SetScale.
do
    local oldW, oldH, oldScale = UIParent.width, UIParent.height, UIParent:GetScale()
    local oldSetScale = UIParent.SetScale
    local oldSavedW, oldSavedH, oldZoom = general.msuf2WindowW, general.msuf2WindowH, general.slashMenuScale
    local physicalW, physicalH = 1920, 1080
    local function Screen(w, h, z)
        physicalW, physicalH = w, h
        oldSetScale(UIParent, z)
        UIParent.width, UIParent.height = w / z, h / z
    end
    UIParent.SetScale = function(self, z)
        oldSetScale(self, z)
        self.width, self.height = physicalW / z, physicalH / z
    end
    local function Fit(label)
        local l, t, w, h = OwnRect(win)
        local scale = Scale(win)
        local sw, sh = UIParent.width, UIParent.height
        assert(l * scale >= -.51 and t * scale <= sh + .51
            and (l + w) * scale <= sw + .51 and (t - h) * scale >= -.51,
            ("%s %s: %.2fx%.2f at %.3f, screen %.2fx%.2f"):format(client, label, w, h, scale, sw, sh))
        local contentW, contentH = M.GetContentMetrics()
        assert(contentW == math.max(420, w - M.FitNavRail(w) - 32) and contentH == math.max(320, h - 116),
            label .. ": content metrics did not follow window size")
    end
    local function Preferred(label)
        assert(general.msuf2WindowW == 1700 and general.msuf2WindowH == 860
            and math.abs(general.slashMenuScale - .8) < .001, ("%s changed saved preferences: %s %s %s"):format(
                label, tostring(general.msuf2WindowW), tostring(general.msuf2WindowH), tostring(general.slashMenuScale)))
    end
    Screen(1366, 768, .7)
    general.msuf2WindowW, general.msuf2WindowH, general.slashMenuScale = 1700, 860, .8
    win:SetSize(1700, 860)
    M.ApplyMenuFrameScale(win)
    mw:RunTimers()
    Fit("before")
    local apply = assert(mw.core.PublicGlobals.MSUF_SetGlobalUiScale)
    apply(1.15, true)
    Fit("scale smaller")
    mw:Fire("UI_SCALE_CHANGED")
    mw:RunTimers()
    Fit("scale smaller")
    Preferred("scale smaller")
    apply(.7, true)
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "synchronous size restore failed")
    mw:Fire("UI_SCALE_CHANGED")
    mw:RunTimers()
    Fit("scale larger")
    Preferred("scale larger")
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "preferred size did not return")
    Screen(1280, 720, 1)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    Fit("display smaller")
    Preferred("display smaller")
    Screen(3840, 2160, 1)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    Fit("display larger")
    Preferred("display larger")
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "display expansion did not restore size")

    local centerX, centerTop = win:GetLeft(), win:GetTop()
    win.maximizeButton:Click()
    mw:RunTimers()
    local restore = assert(win._msuf2RestoreLayout)
    Screen(1280, 720, 1.15)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    assert(win._msuf2WindowState == "maximized" and win._msuf2RestoreLayout == restore)
    Fit("maximized smaller")
    Screen(3840, 2160, 1)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    Fit("maximized larger")
    win.maximizeButton:Click()
    mw:RunTimers()
    Fit("normal restored")
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "maximize lost restore size")

    win.minimizeButton:Click()
    mw:RunTimers()
    assert(bar:IsShown() and not win:IsShown())
    local status = assert(win.status)
    assert(not (status.events and (status.events.UI_SCALE_CHANGED or status.events.DISPLAY_SIZE_CHANGED)),
        "hidden menu still listens")
    Screen(1280, 720, 1.15)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    bar.restoreButton:Click()
    mw:RunTimers()
    assert(win:IsShown() and not bar:IsShown())
    Fit("minimized restored")
    Preferred("minimized restored")
    Screen(3840, 2160, 1)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    Fit("restored larger")
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860)
    -- Restore from a maximized wide screen on a smaller viewport, then expand.
    local previousMotion = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return true end
    Screen(3840, 2160, 1)
    general.msuf2WindowW, general.msuf2WindowH, general.slashMenuScale = 1700, 860, .8
    M.ApplyMenuFrameScale(win, true)
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 1372, 1680)
    win.maximizeButton:Click()
    mw:RunTimers()
    Preferred("maximized")
    Screen(1280, 720, 1.15)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    win.maximizeButton:Click()
    mw:RunTimers()
    Fit("restore after shrink")
    Preferred("restore after shrink")
    Screen(3840, 2160, 1)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    Fit("expand after restore")
    assert(math.abs(win:GetLeft() - centerX) < .5 and math.abs(win:GetTop() - centerTop) < .5, "lost the default center")
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "restore lost preferred size")

    M.Theme.ReducedMotionEnabled = function() return false end
    win.maximizeButton:Click()
    FinishAnimation()
    win.maximizeButton:Click()
    local animation = assert(win._msuf2WindowLayoutAnim)
    mw:Fire("UI_SCALE_CHANGED")
    assert(win._msuf2WindowLayoutAnim == animation, "unchanged viewport interrupted restore")
    FinishAnimation()
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, ("animated restore lost size: %s %s saved %s %s"):format(
        win:GetWidth(), win:GetHeight(), tostring(general.msuf2WindowW), tostring(general.msuf2WindowH)))
    win.minimizeButton:Click()
    FinishAnimation()
    bar.restoreButton:Click()
    animation = assert(win._msuf2WindowLayoutAnim)
    mw:Fire("UI_SCALE_CHANGED")
    assert(win._msuf2WindowLayoutAnim == animation, "unchanged viewport interrupted bar restore")
    FinishAnimation()
    assert(not win._msuf2PreMinimizeLayout and win:IsShown(), "bar restore did not finish")
    win.maximizeButton:Click()
    FinishAnimation()
    win.maximizeButton:Click()
    assert(win._msuf2WindowLayoutAnim)
    Screen(1280, 720, 1.15)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    FinishAnimation()
    Fit("viewport changed during restore")
    Preferred("interrupted restore")
    Screen(3840, 2160, 1)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    FinishAnimation()
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "interrupted restore lost size")
    M.Theme.ReducedMotionEnabled = previousMotion

    -- A temporary clamp moves the window, never its saved drag/zoom anchor.
    local state = assert(M._persistentMenuState)
    local oldSnap, oldX, oldTop = general.slashMenuSnapEnabled, state.windowX, state.windowTop
    general.slashMenuSnapEnabled = false
    win:_msuf2BeginWindowDrag()
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 1400, 1750)
    win:_msuf2FinishWindowDrag(true)
    general.slashMenuScale = .88
    M.ApplyMenuFrameScale(win)
    assert(state.windowX == 1400 and state.windowTop == 1750, "drag/zoom anchor was not saved")
    for _, action in ipairs({ "minimize", "none", "close", "rail", "maximize" }) do
        Screen(1280, 720, 1.15)
        mw:Fire("DISPLAY_SIZE_CHANGED")
        Fit("clamped drag")
        if action == "minimize" then
            win.minimizeButton:Click()
            bar.restoreButton:Click()
            Fit("restore without a display change")
        elseif action == "close" then
            M.HideSlashMenuAndMinibar()
        elseif action == "rail" then
            M.ToggleNavRail()
            M.ToggleNavRail()
        elseif action == "maximize" then
            win.maximizeButton:Click()
        end
        mw:RunTimers()
        assert(state.windowX == 1400 and state.windowTop == 1750, action .. " overwrote the drag/zoom anchor")
        Screen(3840, 2160, 1)
        mw:Fire("DISPLAY_SIZE_CHANGED")
        if action == "close" then assert(M.Open("home")) end
        if action == "maximize" then win.maximizeButton:Click() end
        mw:RunTimers()
        Fit("unclamped drag")
        assert(win:GetLeft() == 1400 and win:GetTop() == 1750, action .. " kept the temporary anchor")
        assert(win:GetWidth() == 1700 and win:GetHeight() == 860 and math.abs(Scale(win) - .88 * 1.08) < .001,
            action .. " lost the preferred size or zoom")
    end
    general.slashMenuSnapEnabled, state.windowX, state.windowTop = oldSnap, oldX, oldTop

    -- A maximized window stays maximized when it is closed and opened again or gets another menu scale, and its button
    -- brings the player's own size and place back.
    general.slashMenuScale = .8
    M.ApplyMenuFrameScale(win)
    local own = { win:GetLeft(), win:GetTop() }
    local savedX, savedTop = state.windowX, state.windowTop
    for _, action in ipairs({ "close", "scale" }) do
        win.maximizeButton:Click()
        mw:RunTimers()
        local full = win:GetWidth()
        if action == "close" then
            M.HideSlashMenuAndMinibar()
            assert(M.Open("home"))
        else
            general.slashMenuScale = .72
            M.ApplyMenuFrameScale(win)
            mw:RunTimers()
            assert(state.windowX == savedX and state.windowTop == savedTop, "a new menu scale saved the place of the maximized window")
        end
        assert(win._msuf2WindowState == "maximized" and win:GetWidth() >= full,
            ("%s: %s left the maximized window %s and %d wide, it was %d"):format(client, action, win._msuf2WindowState, win:GetWidth(), full))
        Fit("maximized after " .. action)
        general.slashMenuScale = .8
        M.ApplyMenuFrameScale(win)
        win.maximizeButton:Click()
        mw:RunTimers()
        assert(win:GetWidth() == 1700 and win:GetHeight() == 860 and math.abs(win:GetLeft() - own[1]) < .5
            and math.abs(win:GetTop() - own[2]) < .5, ("%s: %s lost the player's window size or place"):format(client, action))
    end

    -- Close during the preview, on either side of the geometry commit.
    for _, action in ipairs({ "maximize", "restore", "minimize" }) do
        if action ~= "maximize" then win.maximizeButton:Click() end
        M.Theme.ReducedMotionEnabled = function() return false end
        if action == "minimize" then win.minimizeButton:Click() else win.maximizeButton:Click() end
        local animation = assert(win._msuf2WindowLayoutAnim)
        World.FireScript(animation.driver, "OnUpdate", action == "maximize" and .26 or .08)
        M.HideSlashMenuAndMinibar()
        M.Theme.ReducedMotionEnabled = function() return true end
        assert(M.Open("home"))
        assert(win._msuf2WindowState == "maximized", "closing during " .. action .. " lost the maximized window")
        win.maximizeButton:Click()
        mw:RunTimers()
        assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "closing during " .. action .. " lost the restore size")
    end

    -- Returning control to Blizzard may not send a scale event.
    local savedUI = general.UIScale
    local function ProfileScale(value)
        general.UIScale = { Enabled = value ~= nil, Scale = value or 1 }
        assert(mw.core.PublicGlobals.MSUF_ApplyCurrentProfileGlobalUiScale())
    end
    ProfileScale(nil)
    general.slashMenuScale = .8
    Screen(1366, 768, 1.15)
    mw:Fire("DISPLAY_SIZE_CHANGED")
    ProfileScale(.7)
    assert(win:GetWidth() == 1700 and win:GetHeight() == 860, "profile takeover did not expand the menu")
    ProfileScale(nil)
    assert(UIParent:GetScale() == 1.15, "profile did not restore Blizzard scale")
    Fit("profile off without scale event")
    Preferred("profile off")
    local version = M._msuf2LayoutVersion
    mw:Fire("UI_SCALE_CHANGED")
    mw:Fire("DISPLAY_SIZE_CHANGED")
    mw:RunTimers()
    assert(M._msuf2LayoutVersion == version, "duplicate scale events rebuilt the page")
    general.UIScale = savedUI
    UIParent.SetScale = oldSetScale
    oldSetScale(UIParent, oldScale)
    UIParent.width, UIParent.height = oldW, oldH
    general.msuf2WindowW, general.msuf2WindowH, general.slashMenuScale = oldSavedW, oldSavedH, oldZoom
    M.ApplyMenuFrameScale(win)
    mw:RunTimers()
end

local checked = 0
for _, screen in ipairs({ { 1920, 1080 }, { 1366, 768 } }) do
    UIParent.width, UIParent.height = screen[1], screen[2]
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 100, screen[2] - 40)
    general.slashMenuScale = 0.8 * 0.85
    M.ApplyMenuFrameScale(win)
    mw:RunTimers()
    -- 1 Press on the bar where the thumb sits (using SliderThumbX), then drag 10 slider units and back in one press.
    slider.left, slider.width = 1500, 92
    local sliderScale = slider:GetEffectiveScale()
    local inset = M.Theme.SLIDER_THUMB_INSET or 9
    local function CursorAtPercent(pct)
        return (1500 + M.Theme.SliderThumbX(slider, (pct - 25) / 175)) * sliderScale
    end
    cursorX = CursorAtPercent(85)
    local before = Percent()
    local hit = assert(control.sliderHit, client .. ": the scale slider lacks its pointer overlay")
    assert(slider:IsMouseEnabled() == false, client .. ": the scale slider still accepts native mouse drag")
    assert(hit:IsMouseEnabled(), client .. ": the scale slider overlay is not mouse-enabled")
    hit:GetScript("OnMouseDown")(hit, "LeftButton")
    assert(math.abs(slider:GetValue() - before) < 1e-6, client .. ": pressing on the thumb moved from " .. tostring(before))
    cursorX = cursorX + 10 * sliderScale
    slider:GetScript("OnUpdate")(slider, 0.016)
    local moved = slider:GetValue() - before
    assert(moved >= 20 and moved <= 30, ("%s: a 10 px thumb drag moved the menu scale by %.1f%%"):format(client, moved))
    assert(math.abs(Percent() - before) < 1e-6, client .. ": scale committed before mouse release")
    local applied = slider:GetValue()
    cursorX = CursorAtPercent(85)
    slider:GetScript("OnUpdate")(slider, 0.016)
    assert(math.abs(slider:GetValue() - before) < 1e-6, ("%s: dragging back did not restore %.1f%% (got %.1f%%)"):format(client, before, slider:GetValue()))
    hit:GetScript("OnMouseUp")(hit, "LeftButton")
    assert(math.abs(Percent() - before) < 1e-6, client .. ": releasing at start did not keep original scale")
    checked = checked + 1
    -- A native slider can deliver a track position before mouse-down or after the last update.
    -- The overlay owns pointer input and the drag guard keeps the visual locked to the cursor value.
    local function NativeJump(value)
        slider:SetValue(value)
        World.FireScript(slider, "OnValueChanged", value, true)
    end
    NativeJump(145)
    hit:GetScript("OnMouseDown")(hit, "LeftButton")
    assert(math.abs(slider:GetValue() - before) < 1e-6, client .. ": pressing on the thumb moved from " .. tostring(before))
    cursorX = CursorAtPercent(applied)
    slider:GetScript("OnUpdate")(slider, 0.016)
    assert(math.abs(slider:GetValue() - applied) < 1e-6, client .. ": dragging did not track the cursor")
    assert(math.abs(Percent() - before) < 1e-6, client .. ": scale committed before mouse release")
    NativeJump(145)
    assert(math.abs(slider:GetValue() - applied) < 1e-6, client .. ": a native jump moved the slider value during drag")
    assert(control.label:GetText() == M.Format("Menu %d%%", applied), client .. ": a native jump changed the label during drag")
    hit:GetScript("OnMouseUp")(hit, "LeftButton")
    assert(math.abs(Percent() - applied) < 1e-6, "releasing did not commit the cursor value")
    assert(not slider:GetScript("OnUpdate"), "the scale control kept tracking after release")
    -- After the scale committed, recompute cursor coords at the new effective scale.
    sliderScale = slider:GetEffectiveScale()
    -- Overlay drag down to minimum edge hits 25%; wheel on overlay restores.
    cursorX = (1500 + inset) * sliderScale
    hit:GetScript("OnMouseDown")(hit, "LeftButton")
    hit:GetScript("OnMouseUp")(hit, "LeftButton")
    assert(math.abs(Percent() - 25) < 1e-6, client .. ": dragging to left edge did not hit 25%")
    sliderScale = slider:GetEffectiveScale()
    cursorX = CursorAtPercent(before)
    hit:GetScript("OnMouseDown")(hit, "LeftButton")
    hit:GetScript("OnMouseUp")(hit, "LeftButton")
    assert(math.abs(Percent() - before) < 1e-6, client .. ": overlay drag did not return to start")
    sliderScale = slider:GetEffectiveScale()
    hit:GetScript("OnMouseWheel")(hit, 1)
    assert(math.abs(Percent() - (before + 5)) < 1e-6, client .. ": overlay wheel up did not raise the scale")
    hit:GetScript("OnMouseWheel")(hit, -1)
    assert(math.abs(Percent() - before) < 1e-6, client .. ": overlay wheel did not restore the scale")
    sliderScale = slider:GetEffectiveScale()
    cursorX = CursorAtPercent(before)
    checked = checked + 1
    slider:GetScript("OnMouseDown")(slider, "LeftButton")
    NativeJump(145)
    assert(math.abs(slider:GetValue() - before) < 1e-6, client .. ": a native jump moved the slider before a lost release")
    buttonDown = false
    slider:GetScript("OnUpdate")(slider, 0.016)
    buttonDown = true
    assert(math.abs(Percent() - before) < 1e-6, "a lost mouse-up changed the scale without motion")
    assert(not slider:GetScript("OnUpdate"), "the scale control kept tracking after a lost release")
    checked = checked + 1
    -- 2 Drag far right: the slider stops at the highest scale that fits, and the window stays on screen.
    cursorX = (1500 + 92) * sliderScale
    Drag(200)
    mw:RunTimers()
    assert(Percent() > 100, client .. ": the long drag did not raise the scale")
    CheckOnScreen("highest scale")
    assert(math.abs(slider:GetValue() - Percent()) < 0.01, "the slider does not show the applied scale")
    -- The saved value at the slider's own maximum is still accepted; it must not push the window off either.
    general.slashMenuScale = 0.8 * 2
    M.ApplyMenuFrameScale(win)
    mw:RunTimers()
    CheckOnScreen("200%")
    checked = checked + 1
    -- 3 Maximize at that scale fits the screen; the second press restores.
    win._msuf2WindowState = nil
    assert(M.MaximizeSlashMenuWindow(win))
    mw:RunTimers()
    assert(win._msuf2WindowState == "maximized", "Maximize did not maximize")
    CheckOnScreen("maximized")
    M.MaximizeSlashMenuWindow(win)
    mw:RunTimers()
    checked = checked + 1
end

-- A zoom round trip must restore the preferred size, including after closing at the screen limit.
do
    UIParent.width, UIParent.height = 1366, 768
    for _, size in ipairs({ { 1700, 1000 }, { 1380, 770 } }) do
        general.msuf2WindowW, general.msuf2WindowH = size[1], size[2]
        general.slashMenuScale = 0.8 * 0.80
        win:SetSize(size[1], size[2])
        M.ApplyMenuFrameScale(win)
        mw:RunTimers()
        local w, h = win:GetWidth(), win:GetHeight()
        assert(w == size[1] and h == size[2])
        general.slashMenuScale = 0.8 * 1.45
        M.ApplyMenuFrameScale(win)
        mw:RunTimers()
        CheckOnScreen("zoom limit")
        assert(win:GetWidth() < w and win:GetHeight() < h)
        assert(general.msuf2WindowW == w and general.msuf2WindowH == h, "zoom overwrote the preferred window size")
        win:Hide()
        M.Open()
        mw:RunTimers()
        CheckOnScreen("reopen at zoom limit")
        general.slashMenuScale = 0.8 * 0.80
        M.ApplyMenuFrameScale(win)
        mw:RunTimers()
        CheckOnScreen("zoom reset")
        assert(win:GetWidth() == w and win:GetHeight() == h, "zoom reset kept the clamped size")
        checked = checked + 1
    end
end

-- 4 A place saved on a larger screen: the first open (a load or /reload) pulls the window back in.
do
    UIParent.width, UIParent.height = 1366, 768
    general.slashMenuScale = 0.8 * 1.2
    M.HideSlashMenuAndMinibar(win)
    mw:RunTimers()
    local state = assert(M._persistentMenuState)
    state.windowX, state.windowTop = 1800, 1400
    M.activeKey = nil
    assert(M.Open("home"))
    mw:RunTimers()
    CheckOnScreen("restored place")
    checked = checked + 1
end

-- 5 The size grip is the player's own act: the place where it leaves the window is saved with the size, from the default center and
-- from a maximized window. A later display change then keeps that place too.
do
    local state = assert(M._persistentMenuState)
    local cursorY = 400
    env.GetCursorPosition = function() return cursorX, cursorY end
    local function CheckGrip(maximized, initialClip)
        UIParent.width, UIParent.height = 1920, 1080
        general.msuf2WindowW, general.msuf2WindowH, general.slashMenuScale = 1700, 860, 0.8
        M.ApplyMenuFrameScale(win)
        win:SetSize(1700, 860)
        win:ClearAllPoints()
        win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        state.windowX, state.windowTop = nil, nil
        if maximized then
            win.maximizeButton:Click()
            mw:RunTimers()
            assert(win._msuf2WindowState == "maximized" and not state.windowX, "maximize saved a place")
        end
        local width, left, top = win:GetWidth(), win:GetLeft(), win:GetTop()
        if initialClip ~= nil then win:SetClipsChildren(initialClip) end
        World.FireScript(win.resizeGrip, "OnMouseDown", "LeftButton")
        cursorX, cursorY = cursorX - 200, cursorY + 60
        if initialClip ~= nil then World.FireScript(win._msuf2ResizeProxy, "OnUpdate", .016) end
        World.FireScript(win.resizeGrip, "OnMouseUp", "LeftButton")
        if initialClip ~= nil then
            local anim = assert(win._msuf2WindowLayoutAnim, "grip release skipped the resize animation")
            assert(not anim.preview and win:DoesClipChildren(), "animated resize did not clip the window")
            FinishAnimation()
            assert(win:DoesClipChildren() == initialClip, "resize did not restore the previous clipping state")
            assert(not anim.driver:IsShown() and not anim.driver:GetScript("OnUpdate"), "resize driver kept running")
        else
            assert(not win._msuf2WindowLayoutAnim, "reduced motion animated the grip release")
            mw:RunTimers()
        end
        assert(win:GetWidth() < width and general.msuf2WindowW == win:GetWidth(), "the grip did not resize the window")
        assert(win:GetLeft() == left and win:GetTop() == top, "the grip moved the window's top left corner")
        assert(state.windowX == left and state.windowTop == top, ("%s: the grip saved the size but not the place (%s, %s)"):format(
            maximized and "maximized" or "never dragged", tostring(state.windowX), tostring(state.windowTop)))
        UIParent.height = 1070
        mw:Fire("DISPLAY_SIZE_CHANGED")
        mw:RunTimers()
        assert(win:GetLeft() == left, "a display change moved the resized window to the center")
        checked = checked + 1
    end
    CheckGrip(false)
    CheckGrip(true)
    -- Animated resize clips the actual window, unlike the title buttons' separate preview.
    local previousMotion, previousClip = M.Theme.ReducedMotionEnabled, win:DoesClipChildren()
    M.Theme.ReducedMotionEnabled = function() return false end
    CheckGrip(false, false)
    CheckGrip(false, true)
    win:SetClipsChildren(previousClip)
    M.Theme.ReducedMotionEnabled = previousMotion
    env.GetCursorPosition = function() return cursorX, 400 end
    state.windowX, state.windowTop = nil, nil
end

-- Drive the rendered preview at two frame rates. Guard both logical geometry
-- and the exact time to completion, including a long frame halfway through.
do
    UIParent.width, UIParent.height = 1920, 1080
    M.Theme.ReducedMotionEnabled = function() return false end
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", 120, 1000)
    win:SetSize(1250, 750)
    local writes, original, preview = 0, {}
    for _, name in ipairs({ "SetSize", "SetScale", "ClearAllPoints", "SetPoint" }) do
        local setter = win[name]
        original[name] = setter
        win[name] = function(self, ...)
            writes = writes + 1
            return setter(self, ...)
        end
    end
    local function Run(button, duration, shown, fps)
        writes = 0
        button:Click()
        local state = assert(win._msuf2WindowLayoutAnim)
        assert(state.duration == duration)
        local driver = assert(state.driver)
        local elapsed, prior = 0, state.start.w
        local delta = state.target.w - prior
        while win._msuf2WindowLayoutAnim do
            local dt = 1 / fps
            if fps == 60 and elapsed >= .09 and elapsed < .10 then dt = .085 end
            elapsed = elapsed + dt
            World.FireScript(driver, "OnUpdate", dt)
            assert(elapsed <= duration + 1 / fps + 0.00001, "window transition stalled")
            if elapsed < duration * .7 then
                assert(writes == 0, "titlebar moved the retained tree")
                assert(state.preview and state.preview ~= win and state.preview:IsShown())
                preview = preview or state.preview
                assert(state.preview == preview, "preview was not reused")
                local width = preview:GetWidth()
                assert((width - prior) * delta >= 0 and (state.target.w - width) * delta >= -0.001)
                prior = width
            end
        end
        assert(elapsed >= duration and not driver:GetScript("OnUpdate") and not driver:IsShown())
        assert(writes <= 3 and win:GetAlpha() == 1 and win:IsShown() == shown and M.minimizedBar:IsShown() ~= shown)
        checked = checked + 1
    end
    for _, fps in ipairs({ 60, 120 }) do
        Run(win.maximizeButton, .30, true, fps)
        assert(win:GetWidth() > 1250)
        Run(win.maximizeButton, .24, true, fps)
        assert(win:GetWidth() == 1250 and win:GetHeight() == 750)
        Run(win.minimizeButton, .22, false, fps)
        assert(M.minimizedBar == bar, "minimize replaced the window that owns the restore command")
        Run(M.minimizedBar.restoreButton, .24, true, fps)
    end
    win.maximizeButton:Click()
    win.minimizeButton:Click()
    assert(win._msuf2PreMinimizeLayout.w > 1250)
    local locked = M.IsConfigCombatLocked
    M.IsConfigCombatLocked = function() return true end
    World.FireScript(win._msuf2WindowLayoutDriver, "OnUpdate", 0.016)
    M.IsConfigCombatLocked = locked
    assert(not win:IsShown() and not M.minimizedBar:IsShown() and not win._msuf2WindowLayoutAnim)
    assert(M.Open("home"))
    win.minimizeButton:Click()
    mw:Fire("PLAYER_REGEN_DISABLED")
    assert(not win:IsShown() and not M.minimizedBar:IsShown() and not win._msuf2WindowLayoutAnim)
    assert(not preview:IsVisible() and win:GetAlpha() == 1)
    mw:Fire("PLAYER_REGEN_ENABLED")
    for name, setter in pairs(original) do win[name] = setter end
end

UIParent.width, UIParent.height = savedW, savedH
general.slashMenuScale = savedScale
M.ApplyMenuFrameScale(win)
env.GetCursorPosition, env.IsMouseButtonDown, M.Theme.ReducedMotionEnabled = getCursor, buttonDownFn, reduced
print(("menu_window_scale_bounds_smoke %s: ok (%d checks)"):format(client, checked))
