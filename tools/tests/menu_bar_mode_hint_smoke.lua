-- Global Bar mode keeps the frames' own modes (owner 2026-12-18, replacing the 2026-12-08 reset and its warning): the row
-- always says Bar mode, and a pick, a re-selection included, takes along only the frames that show the old mode.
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
    assert(Title() == "Bar mode", "groups or inheritance changed the label")
    -- Player and Target have modes of their own; Pet shows Class Colors, the global mode, and follows.
    db.player.healthColorMode, db.target.healthColorMode, db.pet.healthColorMode = "unified", "GRADIENT", "CLASS"
    M.Refresh()
    settle()
    M.SyncExternalHistoryState()
    local steps = M.GetHistoryState().undoCount
    assert(Title() == "Bar mode" and Title() ~= warning, "own modes changed the label to " .. tostring(Title()))
    local row = control()
    for _, button in ipairs(row.buttons) do
        if button._msuf2Value == "class" then button:Click("LeftButton") end
    end
    settle()
    db = M.EnsureDB()
    assert(db.player.healthColorMode == "unified" and db.target.healthColorMode == "GRADIENT", "the re-selection cleared a frame's own mode")
    assert(db.pet.healthColorMode == nil, "Pet showed the picked mode but did not follow it")
    assert(db.gf_party.gfBarMode == "gradient" and Title() == "Bar mode", "the pick changed a group's own mode or the label")
    assert(M.GetHistoryState().undoCount == steps + 1 and M.Undo())
    settle()
    db = M.EnsureDB()
    assert(db.player.healthColorMode == "unified" and db.target.healthColorMode == "GRADIENT" and db.pet.healthColorMode == "CLASS",
        "Undo did not bring the modes before the pick back")
    assert(Title() == "Bar mode", "undo changed the label")
    assert(M.Redo())
    settle()
    db = M.EnsureDB()
    assert(Title() == "Bar mode" and db.pet.healthColorMode == nil and db.player.healthColorMode == "unified", "Redo did not repeat the pick")
end
settle()
Check(Page)
local ui = Rows.Open(mw, "all frames", "Health")
Check(function() return assert(ui.unitEditorWidgets["menu2.opt.colors.advanced.appearance.bar.mode"]) end)
print("menu_bar_mode_hint_smoke " .. client .. ": pass")
