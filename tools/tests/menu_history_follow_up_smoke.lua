-- menu_history_follow_up_smoke.lua <repoRoot> [flavor]
--
-- What Undo and Redo leave alone and what they carry along, against the real menu and core.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { keepFlush = true, beforeCore = MW.InstallNativeUnitInputs })
mw:Fire("PLAYER_LOGIN")
local M, env, core = mw.M, mw.env, mw.core
env.UnitPower, env.UnitPowerMax = function() return 50 end, function() return 100 end
assert(M.Open("opt_misc") ~= false, "the menu did not open")
mw:RunTimers()

local QUIET = { preview = false, applyAll = false, notify = false }
local function General() return env.MSUF_DB.general end
local function Set(key, value, opts)
    M.SetGeneralValue(key, value, "smoke:" .. key, opts or QUIET)
    mw:RunTimers()
end
local function Step(name)
    assert(M[name](), name .. " refused")
    mw:RunTimers()
end
local function Fresh()
    M.ClearHistory()
    mw:RunTimers()
end

-- A held slider or an open color picker owns the cursor: Undo and Redo wait for its commit, so each step keeps its own change.
do
    Fresh()
    Set("reduceMotion", true)
    Set("reduceMotion", false)
    Step("Undo")
    assert(M.BeginHistoryTransaction("Drag", "menu:drag", "general"), "history refused the drag")
    General().muteMenuSounds = "drag"
    for _, name in ipairs({ "Undo", "Redo" }) do
        assert(not M[name](), name .. " ran while a slider was held")
        assert(General().reduceMotion == true, name .. " while a slider was held changed the step before it")
    end
    M.CommitHistoryTransaction()
    Step("Undo")
    assert(General().muteMenuSounds ~= "drag" and General().reduceMotion == true, "Undo took more or less than the drag back")
end

-- The mouseover highlight keeps its own copy of its settings: Undo, Redo and the page reset refresh it like an edit does.
do
    local drawn
    local public = core.PublicGlobals
    local Refresh = public.MSUF_RefreshMouseoverHighlight
    public.MSUF_RefreshMouseoverHighlight = function(...)
        drawn = tostring(General().highlightEnabled) .. General().highlightThickness
        return Refresh(...)
    end
    local function Drawn(what, enabled)
        assert(General().highlightEnabled == enabled, what .. " missed the mouseover switch")
        assert(drawn == tostring(enabled) .. General().highlightThickness, what .. " left the old mouseover highlight")
    end
    local factory = M.DeepCopy(env.MSUF_DB)
    core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(factory) end
    Fresh()
    Set("highlightEnabled", false, { preview = false, applyAll = false, mouseoverHighlight = true })
    Drawn("The switch", false)
    Step("Undo")
    Drawn("Undo", true)
    Step("Redo")
    Drawn("Redo", false)
    drawn = nil
    assert(M.ResetPageToDefaults("opt_misc"), "the page reset was refused")
    mw:RunTimers()
    Drawn("The page reset", true)
end

-- A look can bring its own font. The followers (nameplates, class resource) copy it, so Undo and Redo hand it on again.
do
    local heard
    local ApplyFonts, Stage = core.SuiteLink.ApplyFonts, M.Looks.Stage
    core.SuiteLink.ApplyFonts = function(...)
        heard = tostring(General().fontKey) .. tostring(env.MSUF_DB.shortenNames)
        return ApplyFonts(...)
    end
    core.MSUF_ApplyGameplayVisuals = function() return true end -- The world has no totem frame.
    local function Follow(what, change)
        M.Looks.Stage = function()
            local look = M.DeepCopy(env.MSUF_DB)
            change(look)
            return look
        end
        Fresh()
        assert(M.Looks.Apply("wayfarer", "units"), "the look was not applied")
        mw:RunTimers()
        for _, name in ipairs({ "Undo", "Redo" }) do
            heard = nil
            Step(name)
            assert(heard == tostring(General().fontKey) .. tostring(env.MSUF_DB.shortenNames),
                name .. " of a look left " .. what .. " in the followers")
        end
    end
    Follow("its font", function(look) look.general.fontKey = "Friz Quadrata TT" end)
    Follow("its name length", function(look) look.shortenNames = not look.shortenNames end)
    M.Looks.Stage = Stage
end

-- The module switch and the place of the minimap button are written outside history: no step takes them along.
do
    local switch
    local ModuleSwitchAt = M.Widgets.ModuleSwitchAt
    M.Widgets.ModuleSwitchAt = function(...)
        switch = ModuleSwitchAt(...)
        return switch
    end
    Fresh()
    local motion = General().reduceMotion
    Set("reduceMotion", not motion)
    M.SelectPage("looks_groups")
    mw:RunTimers()
    switch:SetChecked(false)
    switch:GetScript("OnClick")(switch)
    General().minimapIconDB.minimapPos = 42
    mw:RunTimers()
    assert(core.Lifecycle.SystemWantedOff("groupframes"), "the module switch did not turn Group Frames off")
    local function Kept(what)
        assert(General().groupFramesOff == true, what .. " turned Group Frames back on")
        assert(General().minimapIconDB.minimapPos == 42, what .. " moved the minimap button")
    end
    Step("Undo")
    assert(General().reduceMotion == motion, "Undo missed its own step")
    Kept("Undo")
    Step("Redo")
    assert(General().reduceMotion == not motion, "Redo missed its own step")
    Kept("Redo")
    Set("showMinimapIcon", false)
    Step("Undo")
    assert(General().showMinimapIcon ~= false, "Undo no longer brings the minimap button back")
    Kept("Undo of the next step")
    -- Also when minimapIconDB starts absent before the first drag: Undo keeps the new position without wiping the table.
    General().minimapIconDB = nil
    Fresh()
    local motion2 = General().reduceMotion
    Set("reduceMotion", not motion2)
    General().minimapIconDB = { minimapPos = 135 }
    Step("Undo")
    assert(General().reduceMotion == motion2, "Undo missed its step after a fresh minimap drag")
    assert(type(General().minimapIconDB) == "table" and General().minimapIconDB.minimapPos == 135,
        "Undo wiped minimapPos when minimapIconDB started absent")
end

print("menu_history_follow_up_smoke (" .. flavor .. "): ok")
