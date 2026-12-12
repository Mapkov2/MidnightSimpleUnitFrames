-- Telemetry consent: off until the player chooses. The old default-on value (enabled
-- without the chosen marker) is switched off once at login, a stored choice survives,
-- and the Miscellaneous switch reads and writes that choice.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local function Login(analytics)
    local menu = MenuWorld.Open(root, flavor, { page = "opt_misc", beforeOptions = function(world)
        world:LoadSavedVariables("MidnightSimpleUnitFrames", { MSUF_GlobalDB = { global = { analytics = analytics } } })
        world:FireEvent("PLAYER_LOGIN")
    end })
    menu.world.widgets:RunTimers()
    return menu, menu.env.MSUF_GlobalDB.global.analytics, menu.core.Analytics
end

local _, fresh, A = Login(nil)
assert(not A.IsEnabled() and fresh == nil, "a fresh install sends usage data or wrote a choice it never got")
local _, old
_, old, A = Login({ enabled = true })
assert(not A.IsEnabled() and old.enabled == false and old.chosen == nil, "the old default-on value was not switched off once")
local _, on
_, on, A = Login({ enabled = true, chosen = true })
assert(A.IsEnabled() and on.enabled == true, "an explicit opt-in did not survive the login")
local _, off
_, off, A = Login({ enabled = false, chosen = true })
assert(not A.IsEnabled() and off.enabled == false, "an explicit opt-out did not survive the login")

-- The switch on the Miscellaneous page shows the choice and stores it through the analytics owner.
local menu
menu, _, A = Login(nil)
local M = menu.M
for _, body in pairs(M.cache.opt_misc.sections) do
    if body._msuf2CollapsibleEntry.open then M.Widgets.EnsureSectionContent(body) end
end
menu.world.widgets:RunTimers()
local switch
for _, widget in ipairs(M.cache.opt_misc.searchWidgets) do
    local record = widget._msuf2RuntimeControlRecord
    if record and record.controlId:sub(-#".telemetry.analytics") == ".telemetry.analytics" then switch = widget end
end
assert(switch and not switch:GetChecked(), "the usage data switch is missing or starts on")
switch:Click()
menu.world.widgets:RunTimers()
local stored = menu.env.MSUF_GlobalDB.global.analytics
assert(A.IsEnabled() and stored.enabled == true and stored.chosen == true, "turning the switch on did not store an opt-in")
switch:Click()
menu.world.widgets:RunTimers()
assert(not A.IsEnabled() and stored.enabled == false and stored.chosen == true, "turning the switch off did not store an opt-out")
print("PASS analytics consent: off by default, old default switched off once, choices kept, Miscellaneous switch (" .. flavor .. ")")
