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
