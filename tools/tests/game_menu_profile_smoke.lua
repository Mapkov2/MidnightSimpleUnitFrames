-- The "Open MSUF" button of the game menu follows the active profile, against the real Core: a switch, a reset,
-- a menu toggle just before the switch and a native menu that loads later.
-- Usage: lua tools/tests/game_menu_profile_smoke.lua <repoRoot> [Mainline|Vanilla|TBC|Mists|Forever]
local root, flavor = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local Codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local world = World.New(root, flavor)
local env, core = world.env, world.core
env.C_EncodingUtil = Codec.New()
env.Enum = setmetatable({ CompressionMethod = Codec.CompressionMethod, CompressionLevel = Codec.CompressionLevel }, { __index = env.Enum })
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitPower, env.UnitPowerMax = function() return 0 end, function() return 100 end
env.MAX_BOSS_FRAMES, env.TotemFrame, env.GameMenuFrame = 5, false, false
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))
local Public = function(name) return core.PublicGlobals[name] end
Public("MSUF_InitProfiles")()
local function Settle() world.widgets:RunTimers() end

-- Blizzard_GameMenu: OnShow fills buttonPool, the layout anchors the buttons on a later frame.
local menu, native
local function LoadNativeMenu()
    menu = env.CreateFrame("Frame", "GameMenuFrame", env.UIParent)
    menu:SetSize(200, 300)
    native = env.CreateFrame("Button", nil, menu)
    native:SetSize(180, 30)
    native.GetText = function() return "Options" end
    menu.buttonPool = { EnumerateActive = function() return pairs({ [native] = true }) end }
    menu.Layout = function()
        native:ClearAllPoints()
        native:SetPoint("TOP", menu, "TOP", 0, -20)
        menu:SetHeight(300)
    end
    env.GameMenuFrame = menu
    world:FireEvent("ADDON_LOADED", "Blizzard_GameMenu")
end
local function ButtonShown()
    for _, frame in ipairs(world.widgets.frames) do
        if frame.frameName == "MSUF_GameMenuButton" then return frame:IsShown() end
    end
    return false
end
local function Check(label, expected)
    menu:Show()
    local onShow = menu:GetScript("OnShow")
    if onShow then onShow(menu) end
    menu:Layout()
    Settle()
    local shown, grown = ButtonShown(), menu:GetHeight() > 300
    menu:Hide()
    assert(shown == expected and grown == expected, ("%s: %s: the Open MSUF button is %s, the menu %s"):format(
        flavor, label, shown and "shown" or "missing", grown and "grown" or "native"))
end
local function Switch(name) assert(Public("MSUF_SwitchProfile")(name)) end

local home = env.MSUF_ActiveProfile
assert(Public("MSUF_CreateProfile")("With button"))
local Toggle = Public("MSUF_SetGameMenuButtonEnabled")

-- Turned off before the native menu exists: its load must still find the button after the switch.
Toggle(false)
Switch("With button")
Settle()
LoadNativeMenu()
Check("switch to a profile with the button, menu loaded later", true)

Switch(home)
Check("switch back to the profile without it", false)
assert(env.MSUF_DB.general.showGameMenuButton == false, "the switch changed the saved setting")

Switch("With button")
Settle()
Check("second switch to the profile with the button", true)

-- An inherited default stays inherited: the refresh reads the setting only.
env.MSUF_DB.general.showGameMenuButton = nil
core.ProfileRuntime.Apply("PROFILE_SWITCH", false)
Check("inherited default", true)
assert(env.MSUF_DB.general.showGameMenuButton == nil, "the refresh stored the default")

-- The layout queued by the toggle in the open menu belongs to the old profile.
menu:Show()
Toggle(true)
Switch(home)
Settle()
assert(not ButtonShown(), "a layout queued before the switch showed the button")
Toggle(true)
Settle()
assert(ButtonShown(), "turning the button on in the open menu did not show it")
menu:Hide()

-- A profile apply that changes nothing leaves the closed menu alone; it still opens with the button.
local setPoint, writes = native.SetPoint, 0
native.SetPoint = function(...)
    writes = writes + 1
    return setPoint(...)
end
core.ProfileRuntime.Apply("PROFILE_VARIANT_CONTEXT", false)
Settle()
native.SetPoint = setPoint
assert(writes == 0, "a profile apply moved the buttons of the closed menu " .. writes .. " time(s)")
Check("same setting, applied with the menu closed", true)
Toggle(false)

assert(Public("MSUF_ResetProfile")(home))
Settle()
Check("reset to the shipped defaults", true)
print("game_menu_profile_smoke: ok (" .. flavor .. ")")
