-- Edit Mode shows every unit and group frame without its out-of-combat fade and with a visible health fill,
-- from the moment it opens; closing it, also by combat, brings each frame's own opacity back.
local root, flavor = assert(arg[1], "repository root required"):gsub("\\", "/"), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local FADE, FILL, EDIT_FILL = 0, 0.1, 0.35
local absent = { target = true, targettarget = true, focus = true, focustarget = true, pet = true, pettarget = true }
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    local env, exists = h.env, h.env.UnitExists
    env.MAX_BOSS_FRAMES = 5
    env.GetCursorPosition = function() return 300, 400 end
    env.UnitExists = function(unit) return not absent[unit] and exists(unit) end
end })
local UF, GF = h.UF, h.GF
local db = UF.Config.GetDB()
for _, key in ipairs({ "player", "target", "pet" }) do
    local conf = db[key]
    conf.enabled, conf.oocFadeEnabled, conf.oocFadeAlpha, conf.hpBarAlpha = true, true, FADE, FILL
end
local party = GF.GetConf("party")
party.enabled, party.rangeFadeEnabled = true, false
party.oocFadeEnabled, party.oocFadeAlpha, party.hpBarAlpha = true, FADE, FILL
assert(UF.Factory.SpawnAll(), "unit frames did not spawn")
GF.RefreshAll()
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()

local function Check(moment, opacity, fill)
    for _, label in ipairs({ "player", "target", "pet", "party1" }) do
        local frame = assert(UF.frames[label] or GF.FrameForUnit(label), "the fixture has no frame for " .. label)
        local seen, health = frame:GetAlpha(), frame.hpBar:GetStatusBarTexture():GetAlpha()
        assert(seen == opacity, ("%s: the %s frame is at %d %% opacity, not %d %%"):format(moment, label, seen * 100, opacity * 100))
        assert(health == fill, ("%s: the %s health fill is at %d %% opacity, not %d %%"):format(moment, label, health * 100, fill * 100))
    end
end
local SetEditMode = h.core.PublicGlobals.MSUF_SetMSUFEditModeDirect
Check("out of combat", FADE, FILL)
SetEditMode(true, "player")
h:RunDeferred()
Check("in Edit Mode", 1, EDIT_FILL)
SetEditMode(false)
h:RunDeferred()
Check("after Edit Mode", FADE, FILL)
SetEditMode(true, "player")
h:RunDeferred()
Check("in Edit Mode again", 1, EDIT_FILL)
h:EnterCombat()
Check("when combat closed Edit Mode", 1, FILL)
h:LeaveCombat()
h:RunDeferred()
Check("after that fight", FADE, FILL)
assert(#h.eventErrors == 0, h.eventErrors[1])
print("PASS " .. flavor .. ": frames are visible while Edit Mode is open and keep their own opacity outside it")
