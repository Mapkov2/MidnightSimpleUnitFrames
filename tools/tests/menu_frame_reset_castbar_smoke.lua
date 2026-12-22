-- A frame's castbar belongs to the frame: the All frames reset keeps it, the frame's own reset takes all of it.
-- The shared castbar look, the power gradient direction, the status icon style and the new icon animation go back with All
-- frames. The question names three changed settings and says how many more there are. All frames also brings the shared font
-- back on screen, in the Suite and in the swing timer, as the Fonts reset does; Undo, Redo and a session revert show theirs.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeCore = function(world)
    MenuWorld.InstallNativeUnitInputs(world)
    local env = world.env
    env.C_EncodingUtil = codec.New()
    env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
end })
local M, core = mw.M, mw.core
assert(M.Open("home"))
mw:RunTimers()
local g = mw.env.MSUF_DB.general
local factory = core.MSUF_CreateFactoryDefaultProfile().general

local OWN = {
    player = { castbarPlayerOffsetX = 77, castbarPlayerOffsetY = -240, castbarPlayerBarWidth = 420, castbarPlayerBarHeight = 30,
        castbarPlayerDetached = true, castbarPlayerIconZoom = 80, castbarPlayerMatchWidth = "utility", castbarPlayerShowTargetName = true,
        castbarPlayerTargetNameFontSize = 22, showGCDBar = true, gcdBarDetached = true, gcdBarX = 12, gcdBarWidth = 333 },
    target = { castbarTargetOffsetY = 60, castbarTargetBarWidth = 350, enableTargetCastbar = false, castbarTargetBackend = "HIDE" },
    focus = { castbarFocusBarWidth = 300, enableFocusKickIcon = true, focusKickIconOffsetX = 55 },
    boss = { bossCastbarOffsetX = -40, bossCastbarWidth = 260 },
}
local SHARED = { castbarShakeStrength = 3, powerGradientDirUp = true, powerGradientDirRight = false, powerGradientDirection = "UP",
    statusIconsUseMidnightStyle = true }
local function Seed()
    for _, keys in pairs(OWN) do for key, value in pairs(keys) do g[key] = value end end
    for key, value in pairs(SHARED) do g[key] = value end
end
local function Check(keys, reset, why)
    for key, value in pairs(keys) do
        local want
        if reset then want = factory[key] else want = value end
        assert(g[key] == want or (not want and not g[key]),
            flavor .. ": " .. why .. ": " .. key .. " is " .. tostring(g[key]) .. ", not " .. tostring(want))
    end
end

Seed()
mw.env.MSUF_DB.auras3.shared.animateNewIcons = true
assert(M.ResetPageToDefaults("frame_defaults"))
mw:RunTimers()
for unit, keys in pairs(OWN) do Check(keys, false, "All frames reset took the castbar of " .. unit) end
Check(SHARED, true, "All frames reset left a shared setting")
assert(mw.env.MSUF_DB.auras3.shared.animateNewIcons == false, "All frames reset left the new icon animation")

for unit in pairs(OWN) do
    Seed()
    assert(M.ResetPageToDefaults("uf_" .. unit))
    mw:RunTimers()
    for other, keys in pairs(OWN) do Check(keys, other == unit, "Reset " .. unit .. ", castbar of " .. other) end
    Check(SHARED, false, "Reset " .. unit .. " changed a shared setting")
end

Seed()
local player, factoryPlayer = mw.env.MSUF_DB.player, core.MSUF_CreateFactoryDefaultProfile().player
player.showName, player.showHP = not factoryPlayer.showName, not factoryPlayer.showHP
M.SelectPage("uf_player")
mw:RunTimers()
local asked
M.ShowPrompt = function(_, spec) asked = spec.text return true end
assert(M.ShowPageResetConfirm("uf_player"))
local listed = asked:match("^(.-)\n\n")
local _, lines = listed:gsub("\n", "")
assert(lines == 3 and listed:match("\nand %d+ more$"), "the question hides further changes:\n" .. listed)

-- The Edit Mode reset stores the same fresh place, and 0/0 for a player castbar on the Utility row.
local em = core.EditModeController
for _, unit in ipairs({ "player", "target", "focus", "boss", "arena" }) do
    local fields = core.Castbars.UNIT_CASTBAR[unit]
    local moved = { [fields.x] = 40, [fields.y] = 200 }
    for key, value in pairs(moved) do g[key] = value end
    M.SyncExternalHistoryState()
    assert(em.CastPopup.ResetPosition(unit))
    mw:RunTimers()
    Check(moved, true, "Edit Mode reset, castbar of " .. unit)
    em.Undo.DoUndo()
    Check(moved, false, "Undo of the Edit Mode reset, castbar of " .. unit)
end
g.castbarPlayerAnchorToUtility = true
assert(em.CastPopup.ResetPosition("player") and g.castbarPlayerOffsetX == 0 and g.castbarPlayerOffsetY == 0,
    flavor .. ": the reset moved a castbar off the Utility row")

local public, swing = core.PublicGlobals, core.SwingTimer
local work = { suite = 0, swing = 0 }
mw.env.MSUFSuite_ApplyFontsFromMSUF = function() work.suite = work.suite + 1 end
if swing then
    local apply = swing.ApplyFonts
    swing.ApplyFonts = function(...) work.swing = work.swing + 1 return apply(...) end
end
-- The font on screen after `act`, and the followers it called.
local function Shown(act, ...)
    work.suite, work.swing = 0, 0
    assert(act(...) ~= false)
    for _ = 1, 12 do if #mw.world.widgets.timers > 0 then mw:RunTimers(500) end end
    return public.MSUF_FontPathKey, work.suite, work.swing
end
local function Arial()
    mw.env.MSUF_DB.general.fontKey = "ARIALN"
    public.MSUF_UpdateAllFonts_Immediate()
    M.SyncExternalHistoryState()
end
mw.env.MSUF_DB.general.fontKey = factory.fontKey
local own = Shown(public.MSUF_UpdateAllFonts_Immediate)
local arial = Shown(Arial)
assert(arial ~= own)
local font, suite, timer = Shown(M.ResetPageToDefaults, "opt_fonts")
assert(font == own and suite > 0 and (timer > 0) == (swing ~= nil), "the Fonts reset left the font on screen")
local function Expect(want, why, act, ...)
    local got, suiteCalls, swingCalls = Shown(act, ...)
    assert(got == want, flavor .. ": " .. why .. " left the font on screen at " .. tostring(got))
    assert(suiteCalls == suite and swingCalls == timer, flavor .. ": " .. why .. " did other font work than the Fonts reset: Suite "
        .. suiteCalls .. "/" .. suite .. ", swing timer " .. swingCalls .. "/" .. timer)
end
Shown(Arial)
local kept, unrelated = Shown(M.ResetPageToDefaults, "opt_bars")
assert(kept == arial and unrelated == 0, flavor .. ": the Bars reset did font work")
Expect(own, "All frames reset", M.ResetPageToDefaults, "frame_defaults")
Expect(arial, "Undo of the All frames reset", M.Undo)
Expect(own, "Redo of the All frames reset", M.Redo)
Shown(M.Undo)
Expect(own, "the session revert", M.ResetHistorySession)
print("menu_frame_reset_castbar_smoke " .. flavor .. ": ok")
