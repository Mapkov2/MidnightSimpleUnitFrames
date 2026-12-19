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
-- The page's Bar mode row counts the frames that keep a mode of their own (FrameDefaultsOwn); its note leads to All frames'
-- Bar mode row, where their chips are.
do
    local scopes, own = {}, M.FrameDefaultsOwn.Frames(M.AdvancedColorsParts.BAR_MODE_SETTING)
    for _, frame in ipairs(own) do scopes[frame.scope] = true end
    assert(scopes.player and scopes.target and not scopes.pet, "Player and Target do not keep their own modes, or Pet does")
    local note
    for _, child in ipairs({ Page():GetChildren() }) do if child.caption then note = child end end
    assert(note and note:IsShown() and note.caption:GetText() == M.Format("%d frames keep their own mode ›", #own),
        "the Bar mode row does not count the own modes")
    note:Click("LeftButton")
    settle()
    local editor = assert(M.activeKey == "frame_defaults" and M.cache.frame_defaults.editorUI, "the own modes note does not open All frames")
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 470)
    editor:Layout()
    settle()
    local widget = (editor.unitEditorWidgets or {})["menu2.opt.colors.advanced.appearance.bar.mode"]
    assert(widget and widget:IsVisible(), "the own modes note does not lead to All frames' Bar mode row")
    local key, named = M.FrameDefaultsOwn.Key(M.AdvancedColorsParts.BAR_MODE_SETTING), {}
    for _, entry in ipairs(editor.entries) do
        local name = entry.custom and entry.custom.key
        local block = name and name:find("^ownframes:") and editor.currentRows.widgets[name]
        for _, s in ipairs(block and block.same.list or {}) do
            if M.FrameDefaultsOwn.Key(s) == key then
                for _, chip in ipairs(block.chips) do named[chip.scope] = chip:IsShown() or nil end
            end
        end
    end
    assert(named.player and named.target and not named.pet, "All frames' Bar mode section does not name the frames with own modes")
    local db = M.EnsureDB()
    db.player.healthColorMode, db.target.healthColorMode, db.gf_party.gfBarMode = nil, nil, nil
    M.Refresh()
    assert(M.SelectPage("opt_colors"))
    settle()
    assert(not note:IsShown(), "the note stays without own modes")
end
local ui = Rows.Open(mw, "all frames", "Health")
Check(function() return assert(ui.unitEditorWidgets["menu2.opt.colors.advanced.appearance.bar.mode"]) end)
print("menu_bar_mode_hint_smoke " .. client .. ": pass")
