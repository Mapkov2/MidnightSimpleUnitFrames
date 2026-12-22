-- menu_status_preview_mode_smoke.lua <repoRoot> <flavor>
-- A profile that 7.0 saved with "Preview current" (menu2State.gfStatusPreviewMode = "current"): the 8.0 group preview still shows every
-- active status icon (the editor has no Show all / Preview current choice), and the saved value is neither read into the menu nor
-- rewritten or deleted, so a rollback to 7.0 finds it as it was.
local root, flavor = assert(arg[1]):gsub('\\', '/'), arg[2] or 'Mainline'
local MenuWorld = assert(loadfile(root .. '/tools/tests/menu_core_world.lua'))()
local testReady, participant = nil, "one"
local mw = MenuWorld.Open(root, flavor, { page = 'uf_player', clientScriptBindings = true, nativeButtonLifecycle = true,
    tocMetadata = true, beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.UnitExists = function() return true end
        world.env.UnitGroupRolesAssigned = function() return world.env.testRole end
        world.env.GetReadyCheckStatus = function() return testReady end
        local guid = world.env.UnitGUID
        world.env.UnitGUID = function(unit)
            if unit == "party1" then return participant end
            return guid(unit)
        end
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
    env.testRole, testReady = state[1], state[2]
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
local function Ready(event, value)
    testReady = value
    core.UFStatusRuntime.UpdateReadyCheck(cell, st, event)
end
for _, result in ipairs({ false, "waiting", "notready", "ready" }) do
    Ready("READY_CHECK", "waiting")
    Ready("READY_CHECK_FINISHED", result or nil)
    local art = result == "ready" and "Ready" or "NotReady"
    assert(shown(ready) and ready:GetTexture():find("ReadyCheck-" .. art, 1, true), "wrong final art for " .. tostring(result))
    mw.world.widgets:AdvanceTime(1)
    settle()
    local final = ready:GetTexture()
    core.UF.elements.GroupStatusRuntime.Update(cell, "MSUF_GF_STATUS_APPLY", "party1")
    assert(shown(ready) and ready:GetTexture() == final, "status apply changed final art for " .. tostring(result))
    mw.world.widgets:AdvanceTime(5.1)
    settle()
    assert(not shown(ready), "ready check never expired for " .. tostring(result))
end
for _, change in ipairs({ "token", "occupant", "disable" }) do
    Ready("READY_CHECK", "ready")
    Ready("READY_CHECK_FINISHED", nil)
    if change == "token" then cell.MSUFUnitKey = "party2"
    elseif change == "occupant" then participant = "two"
    else st.readyCheck.enabled = false end
    core.UF.elements.GroupStatusRuntime.Update(cell, "MSUF_GF_STATUS_APPLY", cell.MSUFUnitKey)
    assert(not shown(ready) and not cell._msufReadyResponse, "retained a result across " .. change)
    cell.MSUFUnitKey, participant, st.readyCheck.enabled = "party1", "one", true
end
Ready("READY_CHECK", "ready")
Ready("READY_CHECK_FINISHED", nil)
assert(shown(ready) and ready:GetTexture():find("ReadyCheck-Ready", 1, true), "lost last confirmed response")
Ready("READY_CHECK", "waiting")
mw.world.widgets:AdvanceTime(7)
settle()
assert(shown(ready) and ready:GetTexture():find("ReadyCheck-Waiting", 1, true), "old timer hid new check")
env.testRole, testReady = "HEALER", "ready"
st.role.enabled, st.readyCheck.enabled = false, false
core.UFStatusRuntime.UpdateRole(cell, st)
core.UFStatusRuntime.UpdateReadyCheck(cell, st, "READY_CHECK")
assert(not shown(role) and not shown(ready), "disabled runtime icons remain visible")
cell._msufGFPreviewIndex = 1
mw.core.UF.elements.StatusIndicators.SceneApply(cell, cell.MSUFSpec)
mw.core.GF.PreviewSamples.ApplyPreviewData(cell, 1, "party")
assert(not cell.roleIcon:IsShown() and not cell.readyCheckIcon:IsShown(), "a reused sample restored disabled icons")

-- The identity pass paints the level badge before the scene filters individual indicators.
local preview = env.CreateFrame("Frame", nil, env.UIParent)
preview.levelText = preview:CreateFontString()
preview.levelBackdrop, preview.levelBackdropRing = preview:CreateTexture(), preview:CreateTexture()
for _, mode in ipairs({ "level", "raidmarker", "level", "all" }) do
    core.UFStatusRuntime.SetForeverLevelBadgeShown(preview, true)
    preview.levelText:Show()
    preview.levelText._msufShown = true
    core.UFStatusRuntime.PaintSceneStatus(preview, {}, mode, {})
    local expected = mode ~= "raidmarker"
    assert(shown(preview.levelText) == expected and shown(preview.levelBackdrop) == expected
        and shown(preview.levelBackdropRing) == expected, "level badge visibility for " .. mode)
end
-- Saving the menu state and a change of another field leave the 7.0 value alone.
M.SavePersistentMenuState()
M.SetMenuStateValue('gfScope', 'raid')
assert(rawget(saved, 'gfStatusPreviewMode') == 'current', 'the saved Preview current was changed: ' .. tostring(saved.gfStatusPreviewMode))
assert(mw.env.MSUF_GlobalDB.char[charKey].menu2State == saved, 'the saved menu state was replaced')
print('PASS status preview mode: ' .. flavor)
