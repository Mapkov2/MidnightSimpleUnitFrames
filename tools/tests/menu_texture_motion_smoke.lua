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
-- Include newly added pack frames automatically. A missing baked aperture
-- would silently fall back to the full rectangle and leave a large gap.
do
    local scene = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    scene.hpBar = mw.env.CreateFrame("StatusBar", nil, scene)
    scene.hpBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    scene.hpBar:SetSize(300, 36)
    local settings = { texLayerEnabled = true, texLayerAnchorTarget = "HEALTH_FIT", texLayerSourceMode = "PACK" }
    local frames, group = 0
    for _, item in ipairs(M.TextureLayerPackItems) do
        if item.header then
            group = item.value
        elseif group == "HEADER_FRAME" or group == "HEADER_BASE" then
            settings.texLayerCustomTexturePath = item.texturePreview
            mw.core.TextureLayer.PaintSample(scene, "player", 50, 100, "MAGE", settings)
            local art = scene._msufTexLayers[1]
            assert(art:GetWidth() >= 300 and art:GetHeight() > 36, item.value .. ": run tools/texture_layer_fit.py --write")
            frames = frames + 1
        end
    end
    assert(frames >= 29, "missing frame groups")
    local layer = scene._msufTexLayers[1]
    local size, masks = layer.SetSize, mw.core.RoundedSurfaceKit.BeginMaskRefresh
    local function Repaint() error("animated sample restamped static artwork") end
    layer.SetSize, mw.core.RoundedSurfaceKit.BeginMaskRefresh = Repaint, Repaint
    settings.texLayerHealthCondition, settings.texLayerHealthThreshold = "BELOW", 0.5
    mw.core.TextureLayer.PaintSample(scene, "player", 20, 100, "MAGE", settings, false)
    assert(layer:GetAlpha() == 1)
    mw.core.TextureLayer.PaintSample(scene, "player", 80, 100, "MAGE", settings, false)
    assert(layer:GetAlpha() == 0)
    layer.SetSize, mw.core.RoundedSurfaceKit.BeginMaskRefresh = size, masks
    scene:Hide()
end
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
    -- A new user can set up an inactive slot without expanding any section or changing inspector mode.
    assert(ui:SetScope("player") and ui:SelectPart("Texture 3"))
    mw:RunTimers()
    local actions = ui.homes and assert(ui.currentRows.widgets["actions:Texture 3"]).box.buttons or ui.actionButtons
    local fields = mw.core.ProfileFields
    local before, count = fields.CopySnapshot(db), M.GetHistoryState().undoCount
    local quick = assert(actions[3])
    assert(conf.texLayer3Enabled ~= true and quick:IsVisible() and quick:IsEnabled())
    quick:Click("LeftButton")
    mw:RunTimers()
    assert(conf.texLayer3Enabled and conf.texLayer3Motion == "FRAME_SCAN")
    assert(M.GetHistoryState().undoCount == count + 1 and M.Undo())
    mw:RunTimers()
    assert(fields.Equal(before, db), "undo left the default layer enabled or changed")
    conf = M.EnsureDB().player
end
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
        for _, mode in ipairs({"marks", "split", "angled", "wide", "off"}) do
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
            -- Restore this fixture through the real history owner. A raw write
            -- leaves the cached snapshot at false for the following Undo.
            M.RunWithHistory("Restore unset power marks", "unit:player:powerTenths", function()
                conf[key] = original
                return true
            end, "player")
            mw:RunTimers()
            assert(conf[key] == nil)
        end
    end
end
local function CheckTextureGallery(strip, prefix, slot)
    local fields = mw.core.ProfileFields
    local before, count = fields.CopySnapshot(db), M.GetHistoryState().undoCount
    local texture = M.TextureLayerPackItems[2]
    local function Open()
        local owner = assert(strip()[2])
        assert(owner:IsVisible() and owner:IsEnabled() and owner.action.label == "MSUF textures", prefix)
        owner:Click("LeftButton")
        mw:RunTimers()
        assert(M.Widgets.IsDropdownOpen(owner))
        for _, row in ipairs(mw.world.widgets.frames) do
            if row._msuf2Owner == owner and row._msuf2Value == texture.value and row:IsVisible() then
                assert(row._msuf2Item.texturePreview == texture.texturePreview)
                return row
            end
        end
        error("missing gallery row for " .. prefix)
    end
    local row = Open()
    local tip = mw.env.GameTooltip
    local oldOwner, oldLine = tip.SetOwner, tip.AddLine
    function tip:SetOwner(owner) self.owner = owner end
    function tip:AddLine() end
    World.FireScript(row, "OnEnter")
    tip.SetOwner, tip.AddLine = oldOwner, oldLine
    mw:RunTimers()
    assert(fields.Equal(before, db) and M.GetHistoryState().undoCount == count, "gallery hover wrote to " .. prefix)
    local popup
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame._msuf2DropdownList and frame:IsVisible() then popup = frame break end
    end
    World.FireScript(assert(popup), "OnKeyDown", "ESCAPE")
    mw:RunTimers()
    assert(not M.Widgets.IsDropdownOpen() and fields.Equal(before, db) and M.GetHistoryState().undoCount == count)
    Open():Click("LeftButton")
    mw:RunTimers()
    assert(not M.Widgets.IsDropdownOpen() and conf[prefix .. "CustomTexturePath"] == texture.texturePreview)
    assert(M.GetHistoryState().undoCount == count + 1)
    assert(M.historyUndo[#M.historyUndo].source == "unit:player:texture-layer-texture:" .. slot)
    for _, other in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
        if other ~= prefix then
            assert(before.player[other .. "CustomTexturePath"] == conf[other .. "CustomTexturePath"], "gallery leaked into " .. other)
        end
    end
    assert(M.Undo())
    mw:RunTimers()
    assert(fields.Equal(before, db), "undo left gallery artwork on " .. prefix)
    conf = M.EnsureDB().player
end
local function CheckTransitions(Widget, prefix, Strip)
    local mode, speed = prefix .. "Transition", prefix .. "TransitionSpeed"
    local visibility = prefix .. "Visibility"
    local function Active(enabled)
        for _, name in ipairs({ "Transition", "TransitionSpeed" }) do
            local control = Widget(name)
            assert(control:IsVisible() and control._msuf2AppliedEnabled == enabled, prefix .. name)
        end
    end
    Active(false)
    assert(Widget("Transition"):GetValue() == "FADE" and Widget("TransitionSpeed"):GetValue() == 1)
    Widget("Visibility")._msuf2OnValueChanged("FADE_OOC")
    mw:RunTimers()
    Active(true)
    local dropdown = Widget("Transition")
    dropdown:Click("LeftButton")
    mw:RunTimers()
    local rows = {}
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == dropdown and row:IsVisible() and row._msuf2Value then rows[row._msuf2Value] = row end
    end
    assert(rows.FADE and rows.LEFT and rows.RIGHT and rows.UP and rows.DOWN, "missing transition")
    rows.LEFT:Click("LeftButton")
    mw:RunTimers()
    local slider = Widget("TransitionSpeed")
    World.FireScript(slider, "OnMouseDown", "LeftButton")
    slider:SetValue(1.5)
    World.FireScript(slider, "OnValueChanged", 1.5, true)
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    assert(conf[mode] == "LEFT" and conf[speed] == 1.5)
    Widget("Visibility")._msuf2OnValueChanged("COMBAT")
    mw:RunTimers()
    Active(false)
    Widget("Visibility")._msuf2OnValueChanged("FADE_COMBAT")
    mw:RunTimers()
    Active(true)
    assert(conf[visibility] == "FADE_COMBAT", "combat entrance not saved")
    assert(conf[mode] == "LEFT" and conf[speed] == 1.5, "disabled controls lost saved values")
    Widget("Visibility")._msuf2OnValueChanged("FADE_OOC")
    mw:RunTimers()
    Active(true)
    assert(Widget("Transition"):GetValue() == "LEFT" and Widget("TransitionSpeed"):GetValue() == 1.5)
    local copy = { player = { [mode] = "LEFT", [speed] = 1.5 }, target = {} }
    assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { texlayer = true }))
    assert(copy.target[mode] == "LEFT" and copy.target[speed] == 1.5, "copy lost the transition")
    Strip()[3]:Click("LeftButton")
    mw:RunTimers()
    assert(conf[visibility] == "ALWAYS" and conf[mode] == "FADE" and conf[speed] == 1, "preset transition reset")
    Active(false)
    assert(M.Undo())
    mw:RunTimers()
    conf = M.EnsureDB().player
    assert(conf[visibility] == "FADE_OOC" and conf[mode] == "LEFT" and conf[speed] == 1.5, "transition undo")
    Active(true)
    Widget("Visibility")._msuf2OnValueChanged("ALWAYS")
    mw:RunTimers()
end

local function CheckMirror(Widget, prefix, slot)
    local frame = ui.unitBox._unitScene:Frame()
    local tex = assert(frame._msufTexLayers[slot].tex)
    local set, coords = tex.SetTexCoord
    tex.SetTexCoord = function(self, ...)
        coords = { ... }
        return set(self, ...)
    end
    for _, axis in ipairs({ "MirrorH", "MirrorV", "MirrorH", "MirrorV" }) do
        coords = nil
        local key = prefix .. axis
        local expected = not conf[key]
        Widget(axis):Click("LeftButton")
        mw:RunTimers()
        assert((conf[key] == true) == expected, key .. " did not toggle")
        assert(coords and (coords[1] > coords[2]) == (conf[prefix .. "MirrorH"] == true), key .. " wrong horizontal preview")
        assert((coords[3] > coords[4]) == (conf[prefix .. "MirrorV"] == true), key .. " wrong vertical preview")
    end
    tex.SetTexCoord = set
end

local function CheckCombatFade(Widget, prefix)
    local visibility, targetOnly = prefix .. "Visibility", prefix .. "TargetOnly"
    local fields = mw.core.ProfileFields
    local before = fields.CopySnapshot(db)
    M.RunWithHistory("Load legacy target visibility", "unit:player:" .. visibility, function()
        conf[visibility], conf[targetOnly] = "TARGET", nil
        return true
    end, "player")
    ui:RefreshSelection()
    mw:RunTimers()
    local dropdown = Widget("Visibility")
    assert(dropdown:GetValue() == "ALWAYS" and Widget("TargetOnly"):GetChecked(), prefix)
    local steps = M.GetHistoryState().undoCount
    dropdown:Click("LeftButton")
    mw:RunTimers()
    local rows = {}
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == dropdown and row:IsVisible() and row._msuf2Value then rows[row._msuf2Value] = row end
    end
    assert(rows.ALWAYS and rows.COMBAT and rows.OOC, prefix .. " lost a combat state")
    assert(rows.FADE_OOC and rows.FADE_OOC._msuf2Item.text == M.Tr("Fade out in combat"), prefix .. " missing combat fade")
    rows.FADE_OOC:Click("LeftButton")
    mw:RunTimers()
    local function CheckFade()
        conf = M.EnsureDB().player
        ui:RefreshSelection()
        assert(conf[visibility] == "FADE_OOC" and conf[targetOnly] == true, prefix .. " lost target visibility")
        assert(Widget("Visibility"):GetValue() == "FADE_OOC", prefix .. " lost the saved combat fade")
        assert(M.GetHistoryState().undoCount == steps + 1, prefix .. " combat fade history")
    end
    CheckFade()
    assert(M.Undo())
    mw:RunTimers()
    conf = M.EnsureDB().player
    assert(conf[visibility] == "TARGET" and conf[targetOnly] == nil, prefix .. " legacy target undo")
    assert(M.Redo())
    mw:RunTimers()
    CheckFade()
    assert(M.Undo())
    mw:RunTimers()
    assert(M.Undo())
    mw:RunTimers()
    conf = M.EnsureDB().player
    assert(fields.Equal(before, db), prefix .. " combat fade affected other settings")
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
    -- Direct setup edits exactly the selected layer in a single undoable operation.
    local function Strip()
        if ui.homes then return assert(ui.currentRows.widgets["actions:" .. part]).box.buttons end
        return ui.actionButtons
    end
    local fields = mw.core.ProfileFields
    local before, count = fields.CopySnapshot(db), M.GetHistoryState().undoCount
    local quick = assert(Strip()[3], "missing direct frame setup on " .. part)
    assert(quick:IsVisible() and quick:IsEnabled() and quick.action.label == "Glowing frame", part)
    quick:Click("LeftButton")
    mw:RunTimers()
    assert(conf[prefix .. "Enabled"] == true and conf[prefix .. "IncludePower"] == true)
    assert(conf[prefix .. "AnchorTarget"] == "HEALTH_FIT" and conf[prefix .. "Motion"] == "FRAME_SCAN")
    assert(conf[prefix .. "MotionSpeed"] == 1 and conf[prefix .. "MotionStrength"] == .8)
    assert(conf[prefix .. "CustomTexturePath"]:find("msuf_texlayer_midnight_vector.png", 1, true))
    assert(Widget("IncludePower")._msuf2AppliedEnabled and Widget("Width")._msuf2AppliedEnabled == false)
    assert(Widget("MotionReverse")._msuf2AppliedEnabled and Widget("MotionClip")._msuf2AppliedEnabled == false)
    for _, other in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
        if other ~= prefix then
            assert(before.player[other .. "Motion"] == conf[other .. "Motion"] and before.player[other .. "Enabled"] == conf[other .. "Enabled"])
        end
    end
    assert(M.GetHistoryState().undoCount == count + 1 and M.Undo(), "direct setup history")
    mw:RunTimers()
    assert(fields.Equal(before, db), "undo left a preset value on " .. prefix)
    conf = M.EnsureDB().player
    CheckTextureGallery(Strip, prefix, i)
    CheckCombatFade(Widget, prefix)
    CheckTransitions(Widget, prefix, Strip)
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
    local powerKey = prefix .. "IncludePower"
    local banner
    for _, entry in ipairs(ui.entries) do
        if entry.setting and entry.setting.savedKey == "player." .. prefix .. "NameBanner" then
            banner = Widget("NameBanner")
        end
    end
    assert((banner ~= nil) == (i == 1), "banner must only exist in slot 1")
    if banner then assert(not banner:GetChecked() and banner._msuf2AppliedEnabled == false) end
    assert(Widget("IncludePower")._msuf2AppliedEnabled == false)
    Widget("AnchorTarget")._msuf2OnValueChanged("HEALTH_FIT")
    mw:RunTimers()
    assert(Widget("IncludePower")._msuf2AppliedEnabled and not conf[powerKey])
    if banner then
        assert(Widget("NameBanner")._msuf2AppliedEnabled)
        Widget("NameBanner"):Click("LeftButton")
        mw:RunTimers()
        assert(conf.texLayerNameBanner == true)
        local copy = { player = { texLayerNameBanner = true }, target = {} }
        assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { texlayer = true }) and copy.target.texLayerNameBanner)
        Widget("AnchorTarget")._msuf2OnValueChanged("FRAME")
        mw:RunTimers()
        assert(conf.texLayerNameBanner and Widget("NameBanner")._msuf2AppliedEnabled == false)
        Widget("AnchorTarget")._msuf2OnValueChanged("HEALTH_FIT")
        mw:RunTimers()
        assert(Widget("NameBanner"):GetChecked() and Widget("NameBanner")._msuf2AppliedEnabled)
        Widget("NameBanner"):Click("LeftButton")
        mw:RunTimers()
        assert(conf.texLayerNameBanner ~= true)
    end
    Widget("IncludePower"):Click("LeftButton")
    mw:RunTimers()
    assert(conf[powerKey] == true)
    for mode = 1, 3 do
        local copy = { player = {}, target = { [powerKey] = true } }
        if mode > 1 then copy.player[powerKey] = mode == 3 end
        assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { texlayer = true }))
        assert(copy.target[powerKey] == copy.player[powerKey], powerKey .. " copy " .. mode)
    end
    mw:RunTimers()
    assert(conf[prefix .. "AnchorTarget"] == "HEALTH_FIT")
    for _, field in ipairs({ "Width", "Height", "Anchor" }) do assert(Widget(field)._msuf2AppliedEnabled == false, field) end
    M.UnitPage.TexturePresets(ui.ctx, "player", i).ApplyPackTexture("MIDNIGHT_VECTOR")
    mw:RunTimers()
    assert(conf[prefix .. "AnchorTarget"] == "HEALTH_FIT")
    assert(conf[powerKey] == true, "pack swap forgot " .. powerKey)
    CheckMirror(Widget, prefix, i)
    for _, style in ipairs({ "FRAME_SCAN", "FRAME_BEACON" }) do
        Widget("Motion")._msuf2OnValueChanged(style)
        mw:RunTimers()
        assert(conf[prefix .. "Motion"] == style)
        assert(Widget("MotionStrength")._msuf2AppliedEnabled and Widget("MotionSpeed")._msuf2AppliedEnabled)
        assert(Widget("MotionClip")._msuf2AppliedEnabled == false)
        assert(Widget("MotionReverse")._msuf2AppliedEnabled == (style == "FRAME_SCAN"), style)
    end
    Widget("Motion")._msuf2OnValueChanged("FRAME_GLOW")
    mw:RunTimers()
    assert(Widget("MotionStrength")._msuf2AppliedEnabled and Widget("MotionSpeed")._msuf2AppliedEnabled)
    assert(Widget("MotionClip")._msuf2AppliedEnabled == false and Widget("MotionReverse")._msuf2AppliedEnabled == false)
    Widget("Motion")._msuf2OnValueChanged("NONE")
    Widget("AnchorTarget")._msuf2OnValueChanged("FRAME")
    mw:RunTimers()
    assert(Widget("IncludePower")._msuf2AppliedEnabled == false and conf[powerKey] == true)
    Widget("AnchorTarget")._msuf2OnValueChanged("HEALTH_FIT")
    mw:RunTimers()
    Widget("IncludePower"):Click("LeftButton")
    mw:RunTimers()
    assert(conf[powerKey] == nil, "unset toggle should return to inherited off")
    conf[powerKey] = false
    Widget("IncludePower"):Click("LeftButton")
    mw:RunTimers()
    assert(conf[powerKey] == true)
    Widget("IncludePower"):Click("LeftButton")
    mw:RunTimers()
    assert(conf[powerKey] == false, "explicit off must survive a round trip")
    Widget("AnchorTarget")._msuf2OnValueChanged("FRAME")
    mw:RunTimers()
    for _, field in ipairs({ "Width", "Height", "Anchor" }) do assert(Widget(field)._msuf2AppliedEnabled, field) end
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
