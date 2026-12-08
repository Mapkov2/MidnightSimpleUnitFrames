-- The raid group suffix of a unit name is a status element of the editor preview; the runtime formatter owns its text.
local root, flavor = assert(arg[1]), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeCore = MenuWorld.InstallNativeUnitInputs, clientScriptBindings = true,
    nativeButtonLifecycle = true, tocMetadata = true })
local M, core = mw.M, mw.core
local U, statuses = core.UFPreview, core.UFStatusRuntime
Rows.Open(mw, "player")
local conf = M.EnsureDB().player
-- The cases write the saved settings directly, so each refresh announces a write (a menu control does it through the history).
local function Suffix()
    core.ApplyService.NoteWrite()
    U.active:RequestRefresh("SETTINGS")
    mw:RunTimers(20000)
    return U.active.mock._body.raidGroupNameText
end
for _, case in ipairs({ { "PAREN", "(2)" }, { "BRACKET", "[2]" }, { "NONE", "2" }, { "other", "(2)" } }) do
    conf.showRaidGroupInName, conf.raidGroupNameStyle = true, case[1]
    local text = Suffix()
    assert(text:IsShown() and text:GetText() == case[2], "name/group sample changed for " .. case[1])
    assert(text:GetText() == statuses.RaidGroupText(case[1], 2), "group sample bypassed runtime formatting")
end
conf.showRaidGroupInName = false
assert(not Suffix():IsShown(), "disabled group suffix survived refresh")
Rows.Open(mw, "target")
Rows.Open(mw, "player")
assert(not Suffix():IsShown(), "scope re-entry retained a stale group suffix")
conf.showRaidGroupInName = true
assert(Suffix():IsShown(), "enabled group suffix was not painted after scope re-entry")
print("PASS runtime group suffix, group styles, refresh and scope re-entry " .. flavor)
