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
        local original = conf[key]
        if key == "powerTenths" then assert(original == nil, "expected an unset power switch") end
        for _, enabled in ipairs({true, false}) do
            widget:GetScript("OnClick")(widget, "LeftButton")
            mw:RunTimers()
            assert((conf[key] == true) == enabled, key)
        end
        assert(conf[key] == original, key .. " did not restore its original storage")
        if key == "powerTenths" then
            conf[key] = false
            widget:Click("LeftButton")
            assert(conf[key] == true)
            widget:Click("LeftButton")
            assert(conf[key] == false, "an explicit false must survive two clicks")
            conf[key] = original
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
    -- A texture picked from the list is drawn, whatever the slot drew before.
    local Drawn = mw.core.TextureLayer.ResolveLayerTexture
    local function Pick(value, name)
        local before = Drawn(conf, prefix)
        Widget("Texture")._msuf2OnValueChanged(value)
        mw:RunTimers()
        assert(Drawn(conf, prefix) == Drawn({ [prefix .. "Texture"] = value }, prefix) and Drawn(conf, prefix) ~= before,
            prefix .. " " .. name .. " -> '" .. value .. "' is not drawn")
    end
    for _, mode in ipairs({ "PACK", "CUSTOM", "none" }) do
        for _, value in ipairs({ "Flat", "" }) do
            conf[prefix .. "SourceMode"], conf[prefix .. "CustomTexturePath"] = mode ~= "none" and mode or nil, "Interface\\Own\\Art"
            conf[prefix .. "Texture"] = ""
            ui:RefreshSelection()
            Pick(value, mode)
        end
    end
    conf[prefix .. "SourceMode"], conf[prefix .. "CustomTexturePath"] = "ATLAS", ""
    Widget("Texture")._msuf2OnValueChanged("Flat")
    mw:RunTimers()
    assert(conf[prefix .. "SourceMode"] == "SHAREDMEDIA", prefix .. ": an atlas still wins over the pick")
    -- One undo step brings an MSUF texture back.
    M.UnitPage.TexturePresets(ui.ctx, "player", i).ApplyPackTexture("RUNEBLADE")
    mw:RunTimers()
    local pack, steps = Drawn(conf, prefix), #M.historyUndo
    local dropdown = Widget("Texture")
    dropdown:Click("LeftButton")
    local choice
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == dropdown and row:IsVisible() and row._msuf2Value == "" then choice = row break end
    end
    World.FireScript(assert(choice, prefix .. ": missing inherited choice"), "OnEnter")
    mw:RunTimers()
    local draft = assert(ui.unitBox._msuf2ChoiceProfile, prefix .. ": no hover preview")
    assert(Drawn(draft.player, prefix) == Drawn({}, prefix) and Drawn(conf, prefix) == pack, prefix .. ": hover touched the wrong texture")
    ui:RefreshSelection()
    mw:RunTimers()
    assert(ui.unitBox._msuf2ChoiceProfile, prefix .. ": refresh dropped the open preview")
    local popup = choice:GetParent():GetParent():GetParent()
    World.FireScript(popup, "OnKeyDown", "ESCAPE")
    mw:RunTimers()
    assert(not ui.unitBox._msuf2ChoiceProfile and Drawn(conf, prefix) == pack and #M.historyUndo == steps,
        prefix .. ": Escape kept the trial or edited the profile")
    Pick("Flat", "RUNEBLADE")
    assert(#M.historyUndo == steps + 1 and M.Undo(), prefix .. ": not one undo step")
    mw:RunTimers()
    conf = M.EnsureDB().player
    assert(Drawn(conf, prefix) == pack, prefix .. ": Undo lost the MSUF texture")
end
do
    local rows = dofile(root .. "/tools/tests/menu_editor_unit_rows.lua")
    db.target.enabled, db.target.showLevelIndicator, db.target.showThreatIndicator = true, true, true
    local function CheckCurve(key, color)
        db.target[key], db.general[key], db.target[color], db.general[color] = nil, nil, nil, nil
        local widget = rows.Show(mw, "target", "target." .. key)
        local command = widget._msuf2CommandAction
        assert(command.get(), key .. " should inherit the curve")
        assert(widget:IsEnabled(), key .. " is disabled")
        widget:Click("LeftButton")
        assert(db.target[key] == false, key .. " did not turn off")
        db.target[color] = 0.4
        widget:Click("LeftButton")
        assert(command.get() and db.target[key] == true, key .. " ignored the click after a custom color")
        db.target[key], db.target[color] = nil, nil
        command.set(false)
        command.set(true)
        assert(db.target[key] == nil, key .. " lost inheritance with an unchanged default")
    end
    CheckCurve("levelIndicatorDifficultyColor", "levelIndicatorColorR")
    if mw.core.Client.SupportsThreatText then CheckCurve("threatIndicatorColorCurve", "threatIndicatorColorR") end
    -- An unset switch turned on, then the shared value changes to on: the next click turns Target off, not back to inheriting.
    local key = "levelIndicatorForeverBadge"
    db.target[key], db.general[key] = nil, nil
    local widget = rows.Show(mw, "target", "target." .. key)
    local command = widget._msuf2CommandAction
    assert(command.get() == false and widget:IsEnabled(), key .. " should start off and inherited")
    widget:Click("LeftButton")
    assert(db.target[key] == true, key .. " did not turn on")
    db.general[key] = true
    widget:Click("LeftButton")
    assert(db.target[key] == false and command.get() == false, key .. " went back to a stale inherited value")
    db.target[key], db.general[key] = nil, nil
end
-- A copied texture can be local even when the group still inherits its highlights.
do
    local bars, party, general = M.GlobalBarsParts, db.gf_party, db.general
    general.barTexture, general.barBackgroundTexture = "Blizzard", "Blizzard"
    party.barStyle, party.hlOverride, party.barTextureOverride = nil, false, true
    party.barTexture, party.barBackgroundTexture, party.barBgTexture = "Solid", "Solid", "Solid"
    M.editorBarsScope = "gf_party"
    assert(bars.SetBarTextureForScope("Blizzard") and bars.SetBarBackgroundTextureForScope("Blizzard"))
    assert(bars.BarTextureForScope() == "Blizzard" and bars.BarBackgroundTextureForScope() == "Blizzard",
        "Party ignored the shared texture choice under its independent override")
    assert(party.barBgTexture == "Blizzard" and not party.hlOverride, "Party lost its background alias or took over highlights")
    M.editorBarsScope = nil
    general.barTexture, general.barBackgroundTexture = "Solid", "Solid"
    mw.core.GF.InvalidateConfCache()
    local blizzard = mw.env.MSUF_ResolveStatusbarTextureKey("Blizzard")
    assert(mw.core.GF.ResolveBarTexture("party") == blizzard and mw.core.GF.ResolveBarBgTexture("party") == blizzard,
        "Party lost its texture ownership on the next shared edit")
end
print("PASS editor idle texture motion", client)
