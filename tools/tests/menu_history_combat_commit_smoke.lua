-- menu_history_combat_commit_smoke.lua <repoRoot> [flavor]
--
-- A drag that combat cuts off has written its values while every owner's apply refused at the edge.
-- Its commit queues one runtime apply that waits for combat to end; an unchanged bound control and
-- an Edit Mode source queue none.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor)
mw:Fire("PLAYER_LOGIN")
local M, env, core, widgets = mw.M, mw.env, mw.core, mw.world.widgets
assert(M.Open("uf_player") ~= false, "the menu did not open")
mw:RunTimers()

local rounded, groups = 0, 0
local pg, gf = core.PublicGlobals, core.GF
local applyRounded, rebuild = pg.MSUF_ApplyRoundedUnitframes, gf.Rebuild
pg.MSUF_ApplyRoundedUnitframes = function(...) rounded = rounded + 1 return applyRounded(...) end
gf.Rebuild = function(...) groups = groups + 1 return rebuild(...) end

-- The edge: the config lock holds while InCombatLockdown() still answers false; the menu quiesces first.
local function CutByCombat(source, announced, write)
    mw:RunTimers()
    rounded, groups = 0, 0
    assert(M.BeginHistoryTransaction("Drag", source, nil, announced), "history refused the transaction")
    if write then write() end
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    core.ApplyService.Quiesce(true)
    M.CommitHistoryTransaction()
    widgets:SetCombat(true)
    mw:RunTimers()
    local during = rounded + groups
    widgets:SetCombat(false)
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    widgets:FireEvent("PLAYER_REGEN_ENABLED")
    mw:RunTimers()
    return during, rounded, groups
end

local general = env.MSUF_DB.general
local during, r, g = CutByCombat("menu:drag", nil, function()
    general.barOutlineThickness = (tonumber(general.barOutlineThickness) or 1) + 1
end)
assert(during == 0, "the cut drag applied in combat")
assert(r == 1 and g == 1, "the cut drag applied " .. r .. " bar and " .. g .. " group rebuilds after combat, expected one each")

during, r, g = CutByCombat("menu:control", true)
assert(during + r + g == 0, "an unchanged bound control queued an apply")

during, r, g = CutByCombat("edit_mode:move:player", nil, function()
    env.MSUF_DB.player.offsetX = (tonumber(env.MSUF_DB.player.offsetX) or 0) + 1
end)
assert(during + r + g == 0, "an Edit Mode source queued the menu's apply")

print("menu_history_combat_commit_smoke (" .. flavor .. "): ok")
