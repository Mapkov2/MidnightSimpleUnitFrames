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
conf.texLayerEnabled, conf.texLayer2Enabled, conf.texLayer3Enabled = true, true, true
assert(M.Open("uf_player"))
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 6000)
ui:Layout()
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
    for _, enabled in ipairs({true, false}) do
        widget:GetScript("OnClick")(widget, "LeftButton")
        mw:RunTimers()
        assert((conf[key] == true) == enabled, key)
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
