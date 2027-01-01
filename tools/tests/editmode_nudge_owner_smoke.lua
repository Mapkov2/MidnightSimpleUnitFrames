-- The arrows move the selected element, also while the popup of a castbar selected before it is still open.
--   lua5.1 tools/tests/editmode_nudge_owner_smoke.lua <repoRoot> <flavor>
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
local em = c.PublicGlobals.MSUF_EM2
local function Pump()
    for _ = 1, 8 do
        w.widgets:AdvanceTime(0.25)
        h:RunDeferred(1000)
    end
end
assert(c.PublicGlobals.MSUF_SetMSUFEditModeDirect(true, "player"))
Pump()
local db = env.MSUF_DB
local function X()
    return { player = tonumber(db.player.offsetX) or 0, castbar = tonumber(db.general.castbarTargetOffsetX) or 0 }
end
local function Nudged(want, label)
    local before = X()
    assert(em.Nudge.By(1, 0) ~= false, flavor .. ", " .. label .. ": nothing moved")
    local after = X()
    for key in pairs(before) do
        assert((after[key] > before[key]) == (key == want), flavor .. ", " .. label .. ": " .. key
            .. (key == want and " stands still" or " moved"))
    end
end
em.Popups.Open("castbar_target", em.Movers.Get("castbar_target"))
Pump()
assert(em.CastPopup.IsOpen(), "the castbar popup is closed")
Nudged("castbar", "its own popup")
-- What a drag and the gamepad do: another selection, the popup stays.
em.State.SetUnitKey("player")
assert(em.CastPopup.IsOpen(), "the fixture closed the popup")
Nudged("player", "another selection")
em.State.SetUnitKey("castbar_target")
Nudged("castbar", "back to the castbar")
em.Popups.CloseAll()
Nudged("castbar", "popup closed")
for _, message in ipairs(errors) do
    assert(message:find("Blizzard_AuraContainer is not loaded", 1, true), message) -- the widget stub has none
end
print("PASS " .. flavor .. ": the arrows move the selection")
