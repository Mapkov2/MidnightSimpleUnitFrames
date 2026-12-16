-- menu_review_minor_fixes_smoke.lua <root> <client>
-- Two small menu promises:
--  1 a menu scale change saves the window's place again, so a reload puts the shown window where it now is;
--  2 Forever Swing Timers: "My colors" with nothing remembered keeps the colors in use, as its tile shows them.
local root, client = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true })
local M = mw.M
local checked = 0

-- 1 The window keeps its place on screen through a scale change (a place set by its centre, as before the first drag):
-- its left and top in its own units change with the scale, and the saved place follows them.
do
    assert(M.Open("home"))
    mw:RunTimers()
    local frame, general = assert(M.frame), M.GetGeneralDB()
    local was = general.slashMenuScale
    frame.GetLeft = function(self) return 400 / self:GetScale() end
    frame.GetTop = function(self) return 900 / self:GetScale() end
    local scale = frame:GetScale()
    general.slashMenuScale = (tonumber(was) or 0.8) + 0.2
    M.ApplyMenuFrameScale(frame)
    assert(frame:IsShown() and frame:GetScale() ~= scale, "the menu scale did not change")
    local state = assert(M._persistentMenuState)
    local x, y = tonumber(state.windowX) or -1, tonumber(state.windowTop) or -1
    assert(math.abs(x - frame:GetLeft()) < 0.01 and math.abs(y - frame:GetTop()) < 0.01,
        ("the saved place %s, %s is not the window's %.2f, %.2f after a scale change"):format(tostring(state.windowX),
            tostring(state.windowTop), frame:GetLeft(), frame:GetTop()))
    general.slashMenuScale = was
    M.ApplyMenuFrameScale(frame)
    frame.GetLeft, frame.GetTop = nil, nil
    checked = checked + 1
end

-- 2 A bar already on a palette, nothing remembered yet: "My colors" writes nothing.
if mw.core.Client.IsForever and mw.core.SwingTimer then
    local db = mw.env.MSUF_DB
    db.swingTimers = db.swingTimers or {}
    db.swingTimers.main = db.swingTimers.main or {}
    local cfg = db.swingTimers.main
    local function Hex(hex) return { M.Theme.MenuAccentHexToRGB(hex) } end
    -- Midnight Blue.
    cfg.color, cfg.backgroundColor, cfg.borderColor = Hex("57c7df"), Hex("0a1522"), Hex("000000")
    local before = M.DeepCopy(cfg)
    assert(M.Open("swingtimers"))
    mw:RunTimers()
    local editor = assert(M.cache.swingtimers.editorUI)
    local palette
    for _, part in ipairs(editor.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.field == "palette" then palette = setting end
        end
    end
    local access = assert(M.EditorSpecs.RowAccess(assert(palette, "no Colors pick"), "main"))
    assert(access.get() == "Midnight Blue", "the bar's colors read " .. tostring(access.get()))
    access.set("My colors")
    mw:RunTimers()
    for _, key in ipairs({ "color", "backgroundColor", "borderColor" }) do
        assert(mw.core.ProfileFields.Equal(cfg[key], before[key]), "My colors with nothing remembered rewrote " .. key)
    end
    checked = checked + 1
end
print(("menu_review_minor_fixes_smoke %s: ok (%d checks)"):format(client, checked))
