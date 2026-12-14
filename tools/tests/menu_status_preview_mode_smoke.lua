-- menu_status_preview_mode_smoke.lua <repoRoot> <flavor>
-- A profile that 7.0 saved with "Preview current" (menu2State.gfStatusPreviewMode = "current"): the 8.0 group preview still shows every
-- active status icon (the editor has no Show all / Preview current choice), and the saved value is neither read into the menu nor
-- rewritten or deleted, so a rollback to 7.0 finds it as it was.
local root, flavor = assert(arg[1]):gsub('\\', '/'), arg[2] or 'Mainline'
local MenuWorld = assert(loadfile(root .. '/tools/tests/menu_core_world.lua'))()
local mw = MenuWorld.Open(root, flavor, { page = 'uf_player', clientScriptBindings = true, nativeButtonLifecycle = true,
    tocMetadata = true, beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.UnitExists = function() return true end
        world.env.UnitGroupRolesAssigned = function() return world.env.testRole end
        world.env.GetReadyCheckStatus = function() return world.env.testReady end
        local methods = world.widgets.Methods
        methods.GetLeft = function(r) return r.left or 0 end
        methods.GetBottom = function(r) return r.bottom or 0 end
        methods.GetRect = function(r) return r:GetLeft(), r:GetBottom(), math.max(1, r:GetWidth()), math.max(1, r:GetHeight()) end
    end })
local M = mw.M
local function settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
local function shown(region)
    return region ~= nil and region:IsShown() == true and (not region.GetAlpha or region:GetAlpha() > 0)
end

-- The profile as 7.0 left it: the saved menu state holds "current" (and the role icon as the one status icon it previewed).
local charKey = mw.core.PublicGlobals.MSUF_GetCharKey()
local saved = mw.env.MSUF_GlobalDB.char[charKey].menu2State
saved.gfStatusPreviewMode, saved.gfStatusIconSelection = 'current', 'roleIcon'
-- A new session reads the saved menu state again.
M._persistentMenuStateLoaded = false
M.EnsurePersistentMenuState()
assert(M.gfStatusPreviewMode == 'all', 'the saved Preview current was read into the menu: ' .. tostring(M.gfStatusPreviewMode))

assert(mw:Select('gf_layout') ~= false)
settle()
M.gfScope = 'party'
mw.core.GF.EnsureDB()
local conf = mw.core.GF.GetConf('party')
conf.enabled = true
local FIELDS = { roleIcon = 'roleIcon', leaderIcon = 'leaderIcon', raidMarker = 'raidTargetIcon', readyCheckIcon = 'readyCheckIcon',
    summonIcon = 'summonIcon' }
for key in pairs(FIELDS) do conf[key] = true end
conf.roleIconShowHealer, conf.roleIconShowTank, conf.roleIconShowDPS = true, true, true
M.gfPreviewRoles = { party = "HEALER" }
mw.core.GF.InvalidateCompiledSpecs('party')
local box = M.GroupPreview.CreateNative(mw.env.UIParent, { width = 760, key = 'gf_layout' })
box:Show()
box._stage:SetSize(600, 220)
box:Refresh('SETTINGS')
settle()
local cell = box._msufGFRenderState.mock._cell
for key, field in pairs(FIELDS) do
    assert(shown(cell[field]), 'the Party preview of a profile saved with Preview current does not show ' .. key)
end

conf.roleIconShowHealer = false
mw.core.GF.InvalidateCompiledSpecs("party")
box:Refresh("SETTINGS")
settle()
assert(not cell.roleIcon:IsShown(), "the preview ignored the hidden healer role")
M.gfPreviewRoles.party = "TANK"
box:Refresh("GROUP_PREVIEW_ROLE")
settle()
assert(shown(cell.roleIcon), "the tank role did not return")
-- Run the live event handlers on the same cell with simulated group inputs.
local core, env = mw.core, mw.env
local role, ready = cell.roleIcon, cell.readyCheckIcon
cell.MSUFUnitKey = "party1"
local st = cell.MSUFSpec.status
st.role.showHealer = true
for _, state in ipairs({ { "TANK", "waiting", "Waiting" }, { "HEALER", "notready", "NotReady" },
    { "DAMAGER", "ready", "Ready" }, { "NONE", nil } }) do
    env.testRole, env.testReady = state[1], state[2]
    core.UFStatusRuntime.UpdateRole(cell, st)
    core.UFStatusRuntime.UpdateReadyCheck(cell, st, "READY_CHECK_CONFIRM")
    assert(shown(role) == (state[1] ~= "NONE"), "role visibility: " .. state[1])
    assert(shown(ready) == (state[2] ~= nil), "ready status: " .. tostring(state[2]))
    if state[2] then
        assert(ready:GetTexture():find("ReadyCheck-" .. state[3], 1, true), "wrong ready-check art")
        assert(role:GetTexture(), "no role texture")
        local field = ({ TANK = "showTank", HEALER = "showHealer", DAMAGER = "showDPS" })[state[1]]
        st.role[field] = false
        core.UFStatusRuntime.UpdateRole(cell, st)
        assert(not shown(role), "role filter ignored: " .. state[1])
        st.role[field] = true
    end
end
env.testRole, env.testReady = "HEALER", "ready"
st.role.enabled, st.readyCheck.enabled = false, false
core.UFStatusRuntime.UpdateRole(cell, st)
core.UFStatusRuntime.UpdateReadyCheck(cell, st, "READY_CHECK")
assert(not shown(role) and not shown(ready), "disabled runtime icons remain visible")
cell._msufGFPreviewIndex = 1
mw.core.UF.elements.StatusIndicators.SceneApply(cell, cell.MSUFSpec)
mw.core.GF.PreviewSamples.ApplyPreviewData(cell, 1, "party")
assert(not cell.roleIcon:IsShown() and not cell.readyCheckIcon:IsShown(), "a reused sample restored disabled icons")

-- Saving the menu state and a change of another field leave the 7.0 value alone.
M.SavePersistentMenuState()
M.SetMenuStateValue('gfScope', 'raid')
assert(rawget(saved, 'gfStatusPreviewMode') == 'current', 'the saved Preview current was changed: ' .. tostring(saved.gfStatusPreviewMode))
assert(mw.env.MSUF_GlobalDB.char[charKey].menu2State == saved, 'the saved menu state was replaced')
print('PASS status preview mode: ' .. flavor)
