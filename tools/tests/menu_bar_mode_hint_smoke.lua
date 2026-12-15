-- Global Bar mode is an explicit reset of per-unit modes. Warn only
-- when the next choice would clear a real one, including a re-selection.
local root, client = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = World.Open(root, client, { page = "opt_colors", clientScriptBindings = true, nativeButtonLifecycle = true,
    beforeCore = function(world) World.InstallNativeUnitInputs(world) end })
local M = mw.M
local function settle() mw:RunTimers(20000) end
local function Page()
    for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:match("appearance%.bar%.mode$") then return widget end
    end
    error("missing Bar mode")
end
local function Check(control)
    local db = M.EnsureDB()
    for unit in pairs(M.UNIT_KEYS) do
        if db[unit] then db[unit].healthColorMode = nil end
    end
    db.general.barMode, db.general.darkMode, db.general.useClassColors = "class", false, true
    db.gf_party.gfBarMode = "gradient"
    db.target.healthColorMode = "GLOBAL"
    M.Refresh()
    settle()
    local function Title() return control()._msuf2Title:GetText() end
    local warning = "Bar mode (resets per-unit modes)"
    assert(Title() == "Bar mode", "groups or inheritance triggered the unit warning")
    db.player.healthColorMode, db.target.healthColorMode = "unified", "GRADIENT"
    M.Refresh()
    settle()
    M.SyncExternalHistoryState()
    local steps = M.GetHistoryState().undoCount
    assert(Title() == warning, "existing custom color choices are not announced")
    local row = control()
    for _, button in ipairs(row.buttons) do
        if button._msuf2Value == "class" then button:Click("LeftButton") end
    end
    settle()
    db = M.EnsureDB()
    assert(not db.player.healthColorMode and not db.target.healthColorMode)
    assert(db.gf_party.gfBarMode == "gradient" and Title() == "Bar mode", "warning outlived the local modes")
    assert(M.GetHistoryState().undoCount == steps + 1 and M.Undo())
    settle()
    db = M.EnsureDB()
    assert(db.player.healthColorMode == "unified" and db.target.healthColorMode == "GRADIENT")
    assert(Title() == warning, "undo failed to restore the warning")
    assert(M.Redo())
    settle()
    assert(Title() == "Bar mode")
end
settle()
Check(Page)
local ui = Rows.Open(mw, "all frames", "Health")
Check(function() return assert(ui.unitEditorWidgets["menu2.opt.colors.advanced.appearance.bar.mode"]) end)
print("menu_bar_mode_hint_smoke " .. client .. ": pass")
