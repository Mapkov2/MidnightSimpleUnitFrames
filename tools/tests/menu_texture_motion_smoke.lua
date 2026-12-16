local root, client = ...
local World = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
local conf = db.player
local function CheckDivisionHistory()
    local function Active()
        return mw.core.PublicGlobals.MSUF_RoundedUF_Active == true
    end
    assert(not Active(), "disabled gaps left the decorator active")
    assert(M.Undo())
    mw:RunTimers()
    assert(M.EnsureDB().player.healthTenths == "wide", "Undo lost the gap width")
    assert(Active(), "Undo did not enable the gap decorator")
    assert(M.Redo())
    mw:RunTimers()
    assert(M.EnsureDB().player.healthTenths == false and not Active(), "Redo left the gap decorator active")
    conf = M.EnsureDB().player
end
assert(M.Open("uf_player"))
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 6000)
ui:Layout()
do
    assert(ui:SetScope("player") and ui:SelectPart("Texture 3", true, nil, "all"))
    ui:RefreshSelection()
    mw:RunTimers()
    local strip = ui.homes and assert(ui.currentRows.widgets["actions:Texture 3"])
    local button = assert(strip and strip.box.buttons[1] or ui.actionButtons[1])
    local fields = mw.core.ProfileFields
    local before, steps = assert(fields.CopySnapshot(db)), M.GetHistoryState().undoCount
    button:Click("LeftButton")
    mw:RunTimers()
    assert(M.Widgets.IsDropdownOpen(button))
    local popup, row
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame._msuf2DropdownList then popup = frame end
        if frame._msuf2Owner == button and frame._msuf2Value == 1 then row = frame end
    end
    assert(row and row:IsVisible() and row._msuf2Item.text == M.Tr("Text background"))
    local unchanged = fields.Equal(before, db)
    World.FireScript(row, "OnEnter")
    mw:RunTimers()
    local hovered = fields.Equal(before, db)
    World.FireScript(assert(popup), "OnKeyDown", "ESCAPE")
    mw:RunTimers()
    assert(not M.Widgets.IsDropdownOpen())
    assert(fields.Equal(before, db), "Escape left texture preset changes in the profile")
    assert(unchanged and hovered, "opening or hovering texture presets changed the profile")
    assert(M.GetHistoryState().undoCount == steps, "opening texture presets added an undo step")
    button:Click("LeftButton")
    assert(M.Widgets.IsDropdownOpen(button) and row:IsVisible())
    row:Click("LeftButton")
    mw:RunTimers()
    assert(conf.texLayer3Alpha == 0.65 and conf.texLayer3AnchorTarget == "HEALTH")
    assert(M.GetHistoryState().undoCount == steps + 1, "Text background must be one undo step")
    -- The history reads the unit right after "unit:"; any other shape restores the whole profile (and its spec switch).
    local source = tostring(M.historyUndo[#M.historyUndo].source)
    assert(source:find("^unit:player:"), "texture preset step names no unit: " .. source)
    assert(M.Undo())
    mw:RunTimers()
    assert(fields.Equal(before, db), "undo did not restore the profile")
end
conf.texLayerEnabled, conf.texLayer2Enabled, conf.texLayer3Enabled = true, true, true
for part, key in pairs({Health = "healthTenths", Power = "powerTenths", ["Class resource"] = "resourceTenths"}) do
    assert(ui:SetScope("player") and ui:SelectPart(part, true, nil, "all"))
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
    local widget
    for _, entry in ipairs(ui.entries) do
        local s = entry.setting
        if s and s.savedKey == "player." .. key then widget = ui.unitEditorWidgets[s.key] end
    end
    assert(widget, key)
    if key == "healthTenths" then
        for _, mode in ipairs({"marks", "split", "wide", "off"}) do
            widget._msuf2OnValueChanged(mode)
            mw:RunTimers()
            assert(conf[key] == (mode == "marks" or mode ~= "off" and mode), mode)
        end
        CheckDivisionHistory()
    else
        for _, enabled in ipairs({true, false}) do
            widget:GetScript("OnClick")(widget, "LeftButton")
            mw:RunTimers()
            assert((conf[key] == true) == enabled, key)
        end
    end
end
for i, part in ipairs({"Texture layer", "Texture 2", "Texture 3"}) do
    assert(ui:SetScope("player") and ui:SelectPart(part, true, nil, "all"))
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
    local prefix = "texLayer" .. (i == 1 and "" or i)
    local function Widget(field)
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            if s and s.savedKey == "player." .. prefix .. field then
                return assert(ui.unitEditorWidgets[s.key], s.key)
            end
        end
        error("no row " .. prefix .. field)
    end
    local pick = Widget("Motion")
    assert(pick:IsEnabled())
    assert(Widget("MotionSpeed")._msuf2AppliedEnabled == false)
    pick._msuf2OnValueChanged("SWEEP")
    mw:RunTimers()
    assert(conf[prefix .. "Motion"] == "SWEEP", prefix)
    assert(Widget("MotionSpeed")._msuf2AppliedEnabled)
    assert(Widget("MotionClip")._msuf2AppliedEnabled)
    assert(Widget("MotionReverse")._msuf2AppliedEnabled)
    assert(Widget("MotionStrength")._msuf2AppliedEnabled)
    Widget("Motion")._msuf2OnValueChanged("PULSE")
    mw:RunTimers()
    assert(Widget("MotionReverse")._msuf2AppliedEnabled == false)
    Widget("Motion")._msuf2OnValueChanged("NONE")
    mw:RunTimers()
    assert(conf[prefix .. "Motion"] == "NONE")
end
print("PASS editor idle texture motion", client)
