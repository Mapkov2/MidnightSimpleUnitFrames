-- menu_history_combat_commit_smoke.lua <repoRoot> [flavor]
--
-- A drag that combat cuts off has written its values while every owner's apply refused at the edge.
-- Its commit queues one runtime apply that waits for combat to end; an unchanged bound control and
-- an Edit Mode source queue none.
-- Undo, Redo and a page reset switch the client's aura tooltip options (spell IDs, caster names) as their switches do.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { beforeCore = MW.InstallNativeUnitInputs })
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

-- The options' owner loads with the Mainline TOC only (Retail and Forever).
assert((core.TooltipSpellIDs ~= nil) == (flavor == "Mainline" or flavor == "Forever"), "the tooltip options' owner moved to another client")
if core.TooltipSpellIDs then
    local ids, names = "tooltipShowAuraSpellIDs", "tooltipShowAuraCasterNames"
    local client, writes = { [ids] = "0", [names] = "0" }, 0
    env.C_CVar = setmetatable({ GetCVar = function(key) return client[key] end,
        SetCVar = function(key, value) client[key], writes = value, writes + 1 end }, { __index = env.C_CVar })
    local factory = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
    core.MSUF_CreateFactoryDefaultProfile = function() return assert(core.ProfileFields.CopySnapshot(factory)) end
    assert(M.SelectPage("opt_misc") ~= false, "Miscellaneous did not open")
    mw:RunTimers()
    M.cache.opt_misc.sections.misc_tooltips._msuf2CollapsibleEntry.SetOpenImmediate(true)
    mw:RunTimers()
    local function Expect(want, what)
        mw:RunTimers()
        local g = M.EnsureDB().general
        for _, key in ipairs({ ids, names }) do
            assert((g[key] == true) == want, what .. ": " .. key .. " is saved as " .. tostring(g[key]))
            assert(client[key] == (want and "1" or "0"), what .. ": the client keeps " .. key .. " at " .. client[key])
        end
    end
    M.RunWithHistory("Aura tooltips", "menu:opt_misc", function()
        for _, key in ipairs({ ids, names }) do
            local _, control = M.RuntimeControlCatalog.FindBySettingKey("general." .. key, "opt_misc")
            local _, write = M.ControlSchema.Access(assert(control, key .. " has no switch")._msuf2ControlSchema)
            write(true)
        end
        return true
    end)
    Expect(true, "both switches")
    assert(M.Undo())
    Expect(false, "Undo")
    assert(M.Redo())
    Expect(true, "Redo")
    assert(M.ResetPageToDefaults("opt_misc"), "the page reset was refused")
    Expect(false, "the page reset")
    -- What the player or another addon turned on stays: no switch changes with these steps.
    client[ids], writes = "1", 0
    M.RunWithHistory("Text size", "menu:other", function()
        M.EnsureDB().general.fontSize = (tonumber(M.EnsureDB().general.fontSize) or 14) + 1
        return true
    end)
    assert(M.Undo())
    mw:RunTimers()
    assert(client[ids] == "1" and writes == 0, "Undo of another step wrote an aura tooltip option")
end

print("menu_history_combat_commit_smoke (" .. flavor .. "): ok")
