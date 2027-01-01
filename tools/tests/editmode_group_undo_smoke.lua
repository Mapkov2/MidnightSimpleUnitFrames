-- Undo and Redo of elements that Edit Mode moved together (shift-click): every one goes back on the screen, not only the grabbed one.
--   lua5.1 tools/tests/editmode_group_undo_smoke.lua <repoRoot> <flavor>
local root = (arg[1] or "."):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local errors = {}
local shift, down, cx, cy = false, false, 300, 400
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local h = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(harness)
    local e = harness.env
    e.PlaySoundFile = function() return true end
    MW.ApplyCoreTocMetadata(harness.world)
    MW.InstallNativeUnitInputs(harness.world)
    e.MAX_BOSS_FRAMES = 5
    -- Edit box methods the widget stub lacks.
    for _, name in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
        "SetMaxLetters", "ClearFocus", "SetCursorPosition", "HighlightText", "SetAutoFocus" }) do
        harness.widgets.Methods[name] = harness.widgets.Methods[name] or function() end
    end
    harness.widgets.Methods.HasFocus = function(self) return self.focused == true end
    e.GetCursorPosition = function() return cx, cy end
    e.IsAltKeyDown = function() return false end
    e.IsShiftKeyDown = function() return shift end
    e.IsControlKeyDown = function() return false end
    e.IsMouseButtonDown = function() return down end
    e.geterrorhandler = function() return function(m) errors[#errors + 1] = tostring(m) end end
end })
local c, env, w = h.core, h.env, h.world
assert(c.UF.Factory.SpawnAll())
h:RunDeferred()
local em, H = c.PublicGlobals.MSUF_EM2, c.History
local frames = c.UF.frames
-- Classic Era has no Focus frame.
local SECOND = flavor == "Vanilla" and "targettarget" or "focus"
-- The pet is not selected and must never move. A castbar moves along: its place lives in the shared settings.
local KEYS = { "player", SECOND, "target", "castbar_target", "pet" }
local function Pump(seconds)
    for _ = 1, 8 do
        w.widgets:AdvanceTime(0.25)
        h:RunDeferred(1000)
    end
end
local function Places()
    local out = {}
    for _, key in ipairs(KEYS) do
        local box = assert(em.Movers.Get(key), "no mover for " .. key)
        local x, y = box:GetCenter()
        out[key] = { box = { x, y } }
        if frames[key] then out[key].frame = { frames[key]:GetCenter() } end
    end
    return out
end
local function Check(label, want)
    local now = Places()
    for _, key in ipairs(KEYS) do
        for part, at in pairs(want[key]) do
            local is = now[key][part]
            assert(math.abs(is[1] - at[1]) < 1.01 and math.abs(is[2] - at[2]) < 1.01, ("%s: the %s of %s stands at %.1f/%.1f, not %.1f/%.1f")
                :format(label, part, key, is[1], is[2], at[1], at[2]))
        end
    end
end
assert(c.PublicGlobals.MSUF_SetMSUFEditModeDirect(true, "player"))
Pump()
local function Run(m, name, ...)
    local f = m:GetScript(name)
    if f then return f(m, ...) end
end
local function Press(key, dx, dy)
    local m = assert(em.Movers.Get(key), key)
    cx, cy = m:GetCenter()
    local s = env.UIParent:GetEffectiveScale()
    cx, cy = cx * s, cy * s
    down = true
    Run(m, "OnMouseDown", "LeftButton")
    if dx then
        for i = 1, 10 do
            cx, cy = cx + dx / 10, cy + dy / 10
            for _, f in ipairs(w.widgets.frames) do
                if f:GetName() == "MSUF_EM2_Ticker" or (f:GetScript("OnUpdate") and debug.getinfo(f:GetScript("OnUpdate"), "S").source:find("EditMode_Layout", 1, true)) then
                    f:GetScript("OnUpdate")(f, 0.016)
                end
            end
        end
    end
    down = false
    Run(m, "OnMouseUp", "LeftButton")
    Run(m, "OnClick", "LeftButton")
    w.widgets:AdvanceTime(1)
end
if em.Snap and em.Snap.SetEnabled then em.Snap.SetEnabled(false) end
Press("player"); Pump()
em.Popups.CloseAll(); Pump()
shift = true
Press(SECOND); Press("castbar_target"); Press("target")
shift = false
Pump()
assert(em.Movers.GroupCount() == 4, "four elements are not selected together")
local start = Places()
local function Moved(label, places)
    for _, key in ipairs(KEYS) do
        local away = math.abs(places[key].box[1] - start[key].box[1]) > 5
        assert(away == (key ~= "pet"), label .. ": " .. key .. (away and " moved along" or " did not move"))
    end
end
for label, move in pairs({
    ["a drag"] = function() Press("target", 100, 50) end,
    ["arrow keys"] = function() for _ = 1, 5 do em.Nudge.By(10, 0) end end,
}) do
    local steps = H.GetHistoryState().undoCount
    move()
    Pump()
    local places = Places()
    Moved(label, places)
    assert(em.Undo.DoUndo() ~= false)
    assert(H.GetHistoryState().undoCount == steps, label .. " is more than one step")
    Pump()
    Check("Undo of " .. label, start)
    assert(em.Undo.DoRedo() ~= false)
    Pump()
    Check("Redo of " .. label, places)
    assert(em.Undo.DoUndo() ~= false)
    Pump()
    Check("second Undo of " .. label, start)
end
print("PASS " .. flavor .. ": Undo and Redo move every element of a group step")
