-- The cold index excludes the retired welcome actions. A saved result from an earlier version
-- still lands safely on the Dashboard without running an action or changing first-run state.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", beforeOptions = function(world)
    world.core.FirstLoad6:Dismiss("existing_installation")
end })
local M, api = mw.M, mw.M.Search._CoreAPI
local state = mw.core.FirstLoad6:GetState()
assert(not M.IsUnitFrameSetupActive(), "existing installation opened the setup scene before search")
local before = { state.status, state.step, state.installKind, state.updatedAt }
local function Ready()
    api.GetSearchRecords()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not settle")
end
Ready()
local function Find(suffix)
    for _, row in ipairs(api.GetSearchRecords()) do
        local id = row.exactTarget and row.exactTarget.controlId or ""
        if id:sub(-#suffix) == suffix then return row end
    end
end
local opened = 0
for _, route in ipairs({ "import_profile", "use_defaults", "whats_new", "not_now", "full_settings" }) do
    assert(not Find(".first_load_6." .. route), "removed welcome action is still indexed: " .. route)
    local stale = { pageKey = "home", controlId = "menu2.home.first_load_6." .. route, label = route }
    assert(not M.RuntimeControlCatalog.Get(stale.controlId), "the removed control is registered again: " .. route)
    assert(M.SelectPage("opt_misc"))
    Ready()
    local selected, anchored = api.OpenSearchTarget("home", route, route, nil, nil, stale)
    Ready()
    assert(selected == true and anchored == false and M.activeKey == "home", "stale route did not fail closed: " .. route)
    assert(not M.IsUnitFrameSetupActive(), "stale route opened the setup scene: " .. route)
    opened = opened + 1
end
local after = { state.status, state.step, state.installKind, state.updatedAt }
for i = 1, #before do assert(before[i] == after[i], "a stale route changed the first-load record") end
print("search_removed_welcome_routes_smoke " .. flavor .. ": " .. opened .. " stale routes failed closed")
