local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.GetCurrentKeyBoardFocus = function() end
        world.env.GetCursorPosition = function() return 360, 240 end
        world.env.IsControlKeyDown = function() return false end
        world.env.IsShiftKeyDown = function() return false end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
local id = "menu2.opt.colors.advanced.font.text.mode.hp.text"
local scope = "all frames"
M.SetMenuStateValue("colorsPainterCategory", "auras")
assert(mw:Select("opt_colors"))
mw:RunTimers()
local palette = assert(M.cache.opt_colors)
assert(not palette.editorSource)
local ui = assert(M.EditorPilot.Open(scope))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui:RefreshSelection()
local part = assert(ui.partByKey.Health)
local setting
for _, row in ipairs(part.settings) do
    if row.control == id then setting = row break end
end
assert(setting and ui:Reveal(scope, part.key, setting))
local button = assert(ui.unitEditorWidgets[setting.key])
assert(M.activeKey == "frame_defaults" and ui.scope == scope and button:IsVisible())
assert(not button._msuf2EditorTool and button._msuf2CommandAction.kind == "dropdown")
assert(M.colorsPainterCategory == "auras", "editing a color initialized a different Palette tab")
local resolved = button
local choose = assert(resolved._msuf2OnValueChanged)
choose("CLASS")
assert(mw.env.MSUF_DB.general.colorHealthTextByHealth == "CLASS", "the native HP text dropdown did not write the chosen mode")
choose("HEALTH")
assert(mw.env.MSUF_DB.general.colorHealthTextByHealth == "HEALTH" or mw.env.MSUF_DB.general.colorHealthTextByHealth == true)
assert(M.activeKey == "frame_defaults" and ui.inspectedKey == part.key)
-- The editor row writes through its own control now: the Palette entry must stay the one retained entry.
assert(M.cache.opt_colors == palette and not palette.editorSource, "editing a color replaced the retained Palette page")
assert(mw:Select("opt_colors") and M.cache.opt_colors == palette and M.colorsPainterCategory == "auras")
assert(M.EditorPilot.Open(scope):Reveal(scope, part.key, setting) and M.cache.opt_colors == palette)
print("Retained Palette and editor dropdown keep their controls and selected category for " .. client)

local textureUI = assert(M.EditorPilot.Open("target"))
textureUI.body:SetSize(1250, 540)
textureUI.inspectorPanel:SetSize(380, 470)
textureUI:Layout()
do
    local mode = assert(textureUI.unitEditorWidgets["menu2.uf_target.unit.basics.health_color_mode"])
    assert(mode._msuf2TileFace and #mode.buttons > 0, "missing Target health color choices")
    for _, tile in ipairs(mode.buttons) do
        assert(tile.sample and tile._msuf2VisualRev == 1, "Target health tile missing or painted twice before interaction")
    end
end
textureUI:RefreshSelection()
local rows, textureOwner = {}, {}
for slot, key in ipairs({ "Texture layer", "Texture 2", "Texture 3" }) do
    local texture = assert(textureUI.partByKey[key])
    assert(texture.textureSlot == slot and texture.presence)
    for _, setting in ipairs(texture.settings) do
        assert(setting.prepareKind == "unitTextureLayer")
        textureOwner[setting] = key
        local storedSlot = setting.savedKey:match("^target%.texLayer(%d*)%u")
        assert(slot == (tonumber(storedSlot) or 1))
        assert(setting.prepareValue:match("^(%d)_") == tostring(slot), setting.savedKey)
        assert(setting.section == "texture_layer" and setting.group == "Texture " .. slot)
        assert(not rows[setting.savedKey], setting.savedKey)
        rows[setting.savedKey] = setting
    end
end
local function TextureControl(setting)
    ui = assert(M.EditorPilot.Open("target"))
    assert(ui:Reveal("target", textureOwner[setting], setting))
    mw:RunTimers()
    local control = assert(ui.unitEditorWidgets[setting.key])
    assert(control:IsVisible(), setting.savedKey)
    assert(M.activeKey == "uf_editor" and not control._msuf2EditorTool, "texture opened a separate tool: " .. setting.savedKey)
    return control
end
local db = mw.env.MSUF_DB.target
local function Prefix(slot) return slot == 1 and "texLayer" or "texLayer" .. slot end
for slot = 1, 3 do
    local prefix = Prefix(slot)
    db[prefix .. "Enabled"], db[prefix .. "GradientEnabled"] = true, true
    for _, direction in ipairs({ "Up", "Down", "Left", "Right" }) do db[prefix .. "GradientDir" .. direction] = true end
end
for slot = 1, 3 do
    local prefix = Prefix(slot)
    for _, direction in ipairs({ "Up", "Down", "Left", "Right" }) do
        local suffix = "GradientDir" .. direction
        local control = TextureControl(assert(rows["target." .. prefix .. suffix]))
        control:Click("LeftButton")
        assert(db[prefix .. suffix] == false, prefix .. suffix)
        for other = 1, 3 do
            if other ~= slot then assert(db[Prefix(other) .. suffix] == true, "arrow wrote to another slot") end
        end
        -- Down, left and right are hidden stubs of the gradient pad: the click's repaint folds a revealed stub away again.
        control = TextureControl(rows["target." .. prefix .. suffix])
        control:Click("LeftButton")
        assert(db[prefix .. suffix] == true)
    end
    local setting = assert(rows["target." .. prefix .. "Level"])
    for _, n in ipairs({ 0, 30 }) do
        local old = {}
        for other = 1, 3 do old[other] = db[Prefix(other) .. "Level"] end
        TextureControl(setting)._msuf2CommandAction.set(n)
        assert(db[prefix .. "Level"] == n, setting.savedKey)
        for other = 1, 3 do
            if other ~= slot then assert(db[Prefix(other) .. "Level"] == old[other], "layer level wrote to another slot") end
        end
    end
end
assert(ui:SelectPart("Texture 2"))
local originalDropdown, items, choosePreset = M.Widgets.OpenDropdown
M.Widgets.OpenDropdown = function(_, choices, _, select) items, choosePreset = choices, select end
-- A home shows its parts' actions in a strip at the top of the settings column; the parts list keeps them under the title.
local strip = ui.homes and assert(ui.currentRows.widgets["actions:Texture 2"], "Texture 2 lists no action strip")
local second = assert(strip and strip.box.buttons[1] or not ui.homes and ui.actionButtons[1])
assert(second:IsVisible())
second:Click("LeftButton")
assert(items[1].text == M.Tr("Text background") and items[3].text == M.Tr("MSUF textures"))
local before1, before3, before2, steps = db.texLayerAlpha, db.texLayer3Alpha, db.texLayer2Alpha, M.GetHistoryState().undoCount
choosePreset(items[1].value)
assert(db.texLayer2Alpha == 0.65 and db.texLayerAlpha == before1 and db.texLayer3Alpha == before3, "wrong texture preset slot")
-- A preset is one Undo step, and Undo takes it back (Escape only closes the list).
assert(M.GetHistoryState().undoCount == steps + 1, "the Text background preset left no Undo step")
M.Undo()
mw:RunTimers()
assert(db.texLayer2Alpha == before2, "Undo did not take the Text background preset back")
second:Click("LeftButton")
choosePreset(items[3].value)
local choosePack = choosePreset
local snapshot = mw.core.ProfileFields.CopySnapshot(db)
assert(ui:SetScope("player"))
choosePack(items[1].value)
assert(mw.core.ProfileFields.Equal(snapshot, db), "a stale texture picker wrote to Target")
M.Widgets.OpenDropdown = originalDropdown
do
    assert(ui:SetScope("target") and ui:SelectPart("Texture 2"))
    local owner = ui.homes and ui.currentRows.widgets["actions:Texture 2"].box.buttons[1] or ui.actionButtons[1]
    local function Pick(value)
        for _, row in ipairs(mw.world.widgets.frames) do
            if row._msuf2Owner == owner and row._msuf2Value == value and row:IsVisible() then
                row:Click("LeftButton")
                return
            end
        end
        error("missing preset choice " .. value)
    end
    local texture = M.TextureLayerPackItems[2]
    local before = M.GetHistoryState().undoCount
    owner:Click("LeftButton")
    Pick(3)
    assert(M.Widgets.IsDropdownOpen(owner), "MSUF textures closed without opening its list")
    Pick(texture.value)
    assert(not M.Widgets.IsDropdownOpen() and db.texLayer2CustomTexturePath == texture.texturePreview)
    assert(M.GetHistoryState().undoCount == before + 1)
    M.Undo()
    mw:RunTimers()
    assert(db.texLayer2CustomTexturePath == snapshot.texLayer2CustomTexturePath)
    owner:Click("LeftButton")
    assert(M.Widgets.IsDropdownOpen(owner))
    owner:Click("LeftButton")
    assert(not M.Widgets.IsDropdownOpen())
    local list, propagate
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame._msuf2DropdownList then list = frame break end
    end
    local original, combat = list.SetPropagateKeyboardInput, mw.env.InCombatLockdown
    list.SetPropagateKeyboardInput = function(_, value)
        assert(not mw.env.InCombatLockdown(), "keyboard propagation changed in combat")
        propagate = value
    end
    local function Key(key)
        propagate = nil
        World.FireScript(list, "OnKeyDown", key)
        return propagate
    end
    for _, key in ipairs({ "ENTER", "SPACE" }) do
        owner:Click("LeftButton")
        assert(propagate == true and Key("END") == false)
        assert(Key(key) == false, key .. " propagated while opening MSUF textures")
        assert(M.Widgets.IsDropdownOpen(owner) and Key("W") == true)
        assert(Key("ESCAPE") == false and not M.Widgets.IsDropdownOpen())
        owner:Click("LeftButton")
        assert(Key("HOME") == false and Key(key) == false and not M.Widgets.IsDropdownOpen())
        assert(M.Undo())
        mw:RunTimers()
    end
    owner:Click("LeftButton")
    Pick(3)
    mw.env.InCombatLockdown = function() return true end
    assert(Key("ENTER") == nil and not M.Widgets.IsDropdownOpen())
    mw.env.InCombatLockdown, list.SetPropagateKeyboardInput = combat, original
end
print("Three texture slots, twelve gradient arrows, layer endpoints and scoped presets passed for " .. client)

local function MarkerControl(editor, partName, control, marker)
    local part = assert(editor.partByKey[partName])
    for _, row in ipairs(part.settings) do
        local selected = type(row.status) == "table" and row.status.value or row.status
        if row.control == control and selected == marker then
            assert(editor:Reveal(editor.scope, partName, row))
            local widget = assert(editor.unitEditorWidgets[row.key])
            assert(widget:IsVisible() and not widget._msuf2EditorTool, control)
            return widget
        end
    end
    error("missing " .. control .. " for " .. marker)
end
local unitUI = assert(M.EditorPilot.Open("target"))
db.leaderIconCustomIcon, db.assistIconCustomIcon = "LEADER-ICON", "ASSIST-ICON"
M.unitStatusSelection.target = "leader"
local unitPrefix = "menu2.uf_target.unit.status."
MarkerControl(unitUI, "status:raidmarker", unitPrefix .. "selected.anchor", "raidmarker")
MarkerControl(unitUI, "status:assist", unitPrefix .. "selected.reset", "assist"):Click("LeftButton")
assert(db.leaderIconCustomIcon == "LEADER-ICON" and db.assistIconCustomIcon == nil, "unit status reset hit the wrong marker")
assert(not M.EditorPilot.RevealResult("uf_target", {controlId = "menu2.uf_target.unit.copy.open", editorScope = "player"}))

local groupUI = assert(M.GroupEditor.Open("raid"))
groupUI.body:SetSize(1250, 540)
groupUI.inspectorPanel:SetSize(380, 470)
groupUI:Layout()
local raid = mw.env.MSUF_DB.gf_raid
raid.enabled, raid.raidMarker, raid.leaderIcon = true, true, true
raid.leaderIconSize, raid.raidMarkerSize = 38, 29
mw.core.GF.InvalidateConfCache()
groupUI:RefreshSelection()
local groupPrefix = "menu2.gf_indicators.group.status."
MarkerControl(groupUI, "Raid Marker", groupPrefix .. "selected.anchor", "raidMarker")
MarkerControl(groupUI, "Raid Marker", groupPrefix .. "selected.layer.extended", "raidMarker")
MarkerControl(groupUI, "Raid Marker", groupPrefix .. "selected.reset", "raidMarker"):Click("LeftButton")
assert(raid.leaderIconSize == 38 and raid.raidMarkerSize ~= 29, "group status reset hit the wrong marker")
print("Unit and group marker anchors, layers and isolated resets passed for " .. client)

local function StatusSize(editor, key, savedKey, marker)
    local part = assert(editor.partByKey[key], key)
    for _, setting in ipairs(part.settings) do
        local id = type(setting.status) == "table" and setting.status.value or setting.status
        if setting.previewSize and setting.savedKey == savedKey and id == marker then
            assert(editor:Reveal(editor.scope, key, setting), savedKey)
            local bar = (editor.unitBox or editor.groupBox)._msuf2SelectionBar
            assert(bar.editSize:IsVisible() and bar.axisSize:IsVisible(), savedKey)
            local duplicate = editor.unitEditorWidgets and editor.unitEditorWidgets[setting.key]
            assert(not duplicate or not duplicate:IsVisible(), "duplicate status size slider")
            return bar, setting
        end
    end
    error("missing preview size: " .. savedKey)
end
local function SubmitSize(bar, n)
    bar.editSize:SetFocus()
    bar.editSize:GetScript("OnEditFocusGained")(bar.editSize)
    bar.editSize:SetText(tostring(n))
    bar.editSize:GetScript("OnEnterPressed")(bar.editSize)
end
unitUI = assert(M.EditorPilot.Open("target"))
db.raidMarkerSize, db.leaderIconSize = 31, 23
local bar, targetSize = StatusSize(unitUI, "status:raidmarker", "target.raidMarkerSize", "raidmarker")
assert(tonumber(bar.editSize:GetText()) == 31)
SubmitSize(bar, 99)
assert(db.raidMarkerSize == 64 and db.leaderIconSize == 23)
local undo = M.historyUndo[#M.historyUndo]
assert(undo.label == "Size" and undo.source == "uf_target:slider:Size")
bar.axisSize.minusButton:Click()
assert(db.raidMarkerSize == 63)
SubmitSize(bar, 1)
assert(db.raidMarkerSize == 8)
db.showLevelIndicator, db.levelIndicatorSize, db.nameFontSize = true, nil, 21
bar = StatusSize(unitUI, "status:level", "target.levelIndicatorSize", "level")
assert(tonumber(bar.editSize:GetText()) == 21 and db.levelIndicatorSize == nil)
SubmitSize(bar, 27)
assert(db.levelIndicatorSize == 27 and db.nameFontSize == 21)
SubmitSize(bar, 14)
assert(db.levelIndicatorSize == 14, "the level size control did not save its explicit size")
local liveTarget = assert(mw.core.UF.frames.target, "the target unit frame is not live")
local function LiveLevelSize()
    local _, size = liveTarget.levelText:GetFont()
    return size
end
assert(LiveLevelSize() == 14, "the menu size write did not apply to the live level text")
M.UnitPage.SetNumber("target", "nameFontSize", 24, "MSUF2_NAME_SIZE", { preview = true })
mw:RunTimers()
assert(LiveLevelSize() == 14, "changing name size overwrote the explicit level size")
if client == "Mainline" then
    mw.env.MSUF_DB.boss.enabled, mw.env.MSUF_DB.boss.showRaidMarker = true, true
    db.raidMarkerSize, mw.env.MSUF_DB.boss.raidMarkerSize = 29, 44
    assert(M.EditorPilot.RevealResult("uf_boss", { controlId = "menu2.uf_boss.unit.status.selected.size",
        settingKey = "boss.raidMarkerSize", prepareKind = "unitStatus", prepareValue = "raidmarker" }))
    assert(unitUI.unitBox.key == "boss" and tonumber(bar.editSize:GetText()) == 44)
    bar.axisSize.plusButton:Click()
    assert(db.raidMarkerSize == 29 and mw.env.MSUF_DB.boss.raidMarkerSize == 45)
    assert(unitUI:SetScope("target"))
end
assert(unitUI:SelectPart("Health"))
assert(not bar.axisSize:IsShown(), "UF kept Size for a different element")
groupUI = assert(M.GroupEditor.Open("raid"))
raid.raidMarkerSize, raid.leaderIconSize = 22, 38
bar = StatusSize(groupUI, "Raid Marker", "gf_raid.raidMarkerSize", "raidMarker")
assert(tonumber(bar.editSize:GetText()) == 22)
SubmitSize(bar, 99)
assert(raid.raidMarkerSize == 40 and raid.leaderIconSize == 38)
undo = M.historyUndo[#M.historyUndo]
assert(undo.label == "Size" and undo.source == "group:raid:gf_indicators:slider:Size")
SubmitSize(bar, 1)
assert(raid.raidMarkerSize == 6)
bar.axisSize.plusButton:Click()
assert(raid.raidMarkerSize == 7)
raid.showGroupNumber = false
bar = StatusSize(groupUI, "Group Number", "gf_raid.groupNumberSize", nil)
local beforeNumber = raid.groupNumberSize
SubmitSize(bar, 39)
assert(not bar.editSize:IsEnabled() and raid.groupNumberSize == beforeNumber)
raid.showGroupNumber = true
M.PreviewSelectionBar.Refresh(groupUI.groupBox)
assert(bar.editSize:IsEnabled())
SubmitSize(bar, 39)
assert(raid.groupNumberSize == 24 and raid.raidMarkerSize == 7)
bar.editSize:GetScript("OnEditFocusGained")(bar.editSize)
bar.editSize:SetText("17")
local priorPartySize = mw.env.MSUF_DB.gf_party.groupNumberSize
assert(groupUI:SetScope("party"))
bar.editSize:GetScript("OnEditFocusLost")(bar.editSize)
assert(mw.env.MSUF_DB.gf_party.groupNumberSize == priorPartySize)
print("Status Size in the UF and GF toolbars, inherited fonts, scope isolation and original limits passed for " .. client)

local function CheckFold(editor, key)
    local part = assert(editor.partByKey[key])
    M.EditorShellPanels.List.ShowPart(editor, part)
    local category = editor.mod.adapter.PartGroup(part, editor.scope)
    for index, hit in ipairs(editor.listEntries) do
        if hit.heading == category then
            editor.listScroll:SetVerticalScroll(math.max(0, (index - (editor.hasPin and 2 or 1)) * (editor.pinned or editor.listRows[1]):GetHeight()))
            M.EditorShellPanels.List.Layout(editor.elementPanel)
            break
        end
    end
    local header
    for _, h in ipairs(editor.listHeaders) do if h.heading == category and h:IsVisible() then header = h break end end
    assert(header and header:GetScript("OnClick"), category)
    header:Click()
    M.Theme.StopAllMenuAnimations()
    for _, item in ipairs(editor.listEntries) do assert(item.part ~= part, "group did not fold") end
    assert(M.EditorShellPanels.List.ShowPart(editor, part), "preview/search did not open the group")
end
-- A unit frame lists flat home rows and All frames its flat steps (AF-B1): neither has a group to fold.
for _, scope in ipairs({ "target", "all frames" }) do
    unitUI = assert(M.EditorPilot.Open(scope))
    assert(unitUI.homes and unitUI.listEntries[1], scope .. " lists no homes")
    for _, hit in ipairs(unitUI.listEntries) do assert(not hit.heading, scope .. "'s list shows a group heading") end
end
for _, scopeName in ipairs({ "party", "raid", "mythicraid" }) do
    local config = mw.env.MSUF_DB["gf_" .. scopeName]
    -- A turned-off group greys its override switch (menu_editor_frame_off_smoke), so the groups are on.
    config.hlOverride, config.enableAbsorbBar, config.enabled = false, false, true
end
mw.env.MSUF_DB.general.enableAbsorbBar = true
for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    local scopeName = tab.value
    local editor = assert(M.GroupEditor.Open(scopeName))
    local parts = editor.partByKey
    local pos, neg, heal = assert(parts["Absorb (positive)"]), assert(parts["Absorb (negative)"]), assert(parts["Heal Prediction"])
    assert(#pos.settings >= 8 and #neg.settings >= 6 and #heal.settings >= 7)
    assert(pos.presence and neg.presence and heal.presence)
    for _, field in ipairs({ "enableAbsorbBar", "absorbTextMode" }) do
        assert(M.EditorPilot.RevealResult("opt_bars", { controlId = pos.presence.control, settingKey = "gf_" .. scopeName .. "." .. field,
            prepareKind = "barsAbsorbTab", prepareValue = "positive" }), field)
    end
    local owner = editor.mod.adapter
    -- Per-field barStyle: inherited prediction bars show Frame Defaults values and can be toggled directly without a master switch.
    assert(owner.Presence(pos, scopeName) == true and owner.CanToggle(pos, scopeName))
    -- With homes the list has no category headings (and no On filter): the count is that of the prediction bars' section
    -- switches their home shows as on.
    local home = editor.homes and assert(editor.homes.primary[pos], "the positive absorb has no home")
    local bars = { [pos.presence] = true, [neg.presence] = true, [heal.presence] = true }
    local function HealthCount()
        if home then
            -- A switch row reads its state once per editor refresh: the writes above came from outside the editor.
            editor:RefreshSelection()
            assert(M.UnitEditorHomes.Open(editor, home.key))
            mw:RunTimers()
            local on, known = 0, 0
            for _, entry in ipairs(editor.entries) do
                if entry.section and bars[entry.switch] then
                    -- Search centres one switch. Other headings may be outside the painted rows until scrolled into view.
                    local frame = editor.currentRows.disclosures[entry.heading]
                    if not frame or not frame:IsVisible() then
                        editor.revealSetting = entry.heading
                        M.EditorShellPanels.Inspector.PaintRows(editor)
                        frame = editor.currentRows.disclosures[entry.heading]
                    end
                    assert(frame and frame:IsVisible(), entry.heading .. " did not appear")
                    known = known + 1
                    if assert(frame.presence, entry.heading .. " shows no switch"):GetChecked() then on = on + 1 end
                end
            end
            return on, known
        end
        for _, entry in ipairs(editor.listEntries) do if entry.heading == pos.category then return entry.enabled, entry.known end end
    end
    local config = mw.env.MSUF_DB["gf_" .. scopeName]
    mw.env.MSUF_DB.general.healAbsorbEnabled, mw.env.MSUF_DB.general.healPredEnabled = true, true
    config.barStyle = nil
    config.enableAbsorbBar, config.healAbsorbEnabled, config.healPredEnabled = false, false, false
    editor.matchesDirty = true
    editor:Paint()
    local beforeEnabled, total = HealthCount()
    assert(beforeEnabled >= 3 and total >= 3, "all three prediction bars inherit Frame Defaults")
    local function CheckAbsorb(on)
        assert(owner.Presence(pos, scopeName) == on and owner.CanToggle(pos, scopeName), scopeName)
        assert(mw.core.GF.CompileSpecFromConf(scopeName, config).prediction.absorb == on, scopeName)
    end
    CheckAbsorb(true)
    -- A scope that follows the shared look takes its heal prediction switch too, not a leftover of its own.
    local general = mw.env.MSUF_DB.general
    local shared, legacy = general.healPredEnabled, general.showSelfHealPrediction
    general.healPredEnabled, general.showSelfHealPrediction, config.healPredEnabled = false, false, true
    assert(mw.core.GF.CompileSpecFromConf(scopeName, config).prediction.heal == false,
        "a scope's leftover heal prediction switch beat the shared Off: " .. scopeName)
    general.healPredEnabled, general.showSelfHealPrediction, config.healPredEnabled = shared, legacy, false
    local oldBar, oldMode = config.enableAbsorbBar, config.absorbTextMode
    assert(owner.SetPresence(pos, scopeName, false) and owner.SetPresence(neg, scopeName, false) and owner.SetPresence(heal, scopeName, false))
    CheckAbsorb(false)
    editor.matchesDirty = true
    editor:Paint()
    local afterEnabled, afterTotal = HealthCount()
    assert(afterTotal == total and afterEnabled == beforeEnabled - 3, "stale absorb heading count: " .. scopeName)
    World.FireScript(editor.onFilter, "OnClick", "LeftButton")
    if home then
        assert(afterEnabled == 0 and afterTotal == 3, "an inactive prediction switch still counts as on")
        assert(not editor.onFilter:IsShown() and editor.onOnly, "the hidden On filter was not exercised")
        for _, part in ipairs({ pos, neg, heal }) do
            assert(not M.EditorShellPanels.List.AllowsPart(editor, part), "On kept " .. part.key)
        end
        for _, entry in ipairs(editor.listEntries) do
            assert(entry.heading ~= pos.category and entry.part ~= pos and entry.part ~= neg and entry.part ~= heal,
                "On kept the empty prediction heading or an inactive prediction part")
        end
    elseif afterEnabled == 0 then
        assert(HealthCount() == nil, "On kept the empty prediction heading")
    end
    assert(owner.SetPresence(pos, scopeName, true), scopeName)
    editor:RefreshSelection()
    if home then
        local list = M.EditorShellPanels.List
        assert(list.AllowsPart(editor, pos) and not list.AllowsPart(editor, neg) and not list.AllowsPart(editor, heal),
            "On did not restore just the positive absorb")
    end
    local filteredEnabled, filteredTotal = HealthCount()
    assert(filteredEnabled == afterEnabled + 1 and filteredTotal == total, "On filter changed the enabled count")
    World.FireScript(editor.allFilter, "OnClick", "LeftButton")
    local restoredEnabled, restoredTotal = HealthCount()
    assert(restoredEnabled == filteredEnabled and restoredTotal == total, "All filter changed the enabled count")
    -- Inherited on -> off -> on restores both keys without pinning the shared setting.
    CheckAbsorb(true)
    assert(config.enableAbsorbBar == oldBar and config.absorbTextMode == oldMode, scopeName)
    assert(config.barStyle and config.barStyle.enableAbsorbBar == nil and config.barStyle.absorbTextMode == nil, scopeName)
    assert(config.barStyle.healAbsorbEnabled and config.barStyle.healPredEnabled, scopeName)
    for _, other in ipairs({ "party", "raid", "mythicraid" }) do
        if other ~= scopeName then
            local o = mw.env.MSUF_DB["gf_" .. other]
            assert(not (o.barStyle and o.barStyle.enableAbsorbBar) and o.hlOverride ~= true, other)
        end
    end
    -- A saved local off is a different starting point, even when on matches the shared setting.
    config.barStyle.enableAbsorbBar, config.barStyle.absorbTextMode = true, true
    config.enableAbsorbBar, config.absorbTextMode = false, 1
    CheckAbsorb(false)
    assert(owner.SetPresence(pos, scopeName, true) and config.enableAbsorbBar == true and config.absorbTextMode == 2, scopeName)
    assert(config.barStyle and config.barStyle.enableAbsorbBar == true and owner.CanToggle(pos, scopeName), scopeName)
    assert(config.barStyle.absorbTextMode == true, scopeName)
    CheckAbsorb(true)
    assert(owner.SetPresence(pos, scopeName, false) and config.enableAbsorbBar == false and config.absorbTextMode == 1, scopeName)
    local opacity
    for _, row in ipairs(pos.settings) do if row.savedKey == "gf_" .. scopeName .. ".absorbBarOpacity" then opacity = row end end
    assert(owner.SetPresence(pos, scopeName, true))
    assert(opacity and editor:Reveal(scopeName, pos.key, opacity))
    local slider = assert(editor.unitEditorWidgets[opacity.key])
    -- Reset local per-field overrides so the next group scope loop starts clean.
    config.barStyle = nil
    assert(slider:IsVisible() and not slider._msuf2EditorTool)
    slider._msuf2CommandAction.set(0.45)
    assert(math.abs(config.absorbBarOpacity - 0.45) < 0.001, scopeName)
    assert(mw.env.MSUF_DB.general.enableAbsorbBar and mw.env.MSUF_DB.general.absorbBarOpacity ~= config.absorbBarOpacity)
    if home then
        -- As in the unit editor: the group's homes are flat rows, with no group to fold.
        for _, hit in ipairs(editor.listEntries) do assert(not hit.heading, "the group frame list shows a group heading") end
    else
        CheckFold(editor, pos.key)
    end
    config.hlOverride = false
end
print("Collapsible UF/GF categories and three scoped group prediction bars passed for " .. client)

local auraUI = assert(M.GroupEditor.Open("party"))
auraUI.body:SetSize(1250, 540)
auraUI.inspectorPanel:SetSize(380, 470)
auraUI:Layout()
-- The two fields share one saved style. A reveal followed by a click on the
-- three dots must select that exact field, without rearranging the list.
local bars = "menu2.gf_auras.auras.group-workspace.lane.buff.bars."
local checked = {}
local openPicker = M.Widgets.OpenColorContextPicker
for _, part in ipairs(auraUI.mod.adapter.Parts("party")) do
    for _, setting in ipairs(part.settings) do
        if setting.control == bars .. "fill-color" or setting.control == bars .. "outline-color" then
            assert(auraUI:Reveal("party", part.key, setting))
            local button = assert(auraUI.colorDots[setting])
            assert(button:IsVisible() and button:IsEnabled() and button._msuf2ThreeDotTextures[3]:IsShown())
            assert(not (auraUI.unitEditorWidgets[setting.key] and auraUI.unitEditorWidgets[setting.key]:IsVisible()))
            local access = assert((auraUI.inPalette or button.dots.offered)[setting])
            local initial
            M.Widgets.OpenColorContextPicker = function(_, owners, _, owner)
                assert(#owners == 2 and owners[1]._msuf2ColorLabel == "Aura Bar Fill Color" and owners[2]._msuf2ColorLabel == "Outline Color")
                initial = owner
            end
            World.FireScript(button, "OnClick", "LeftButton")
            M.Widgets.OpenColorContextPicker = openPicker
            assert(initial and initial._msuf2ColorLabel == setting.label, "wrong initial color for " .. setting.control)
            local red, green, blue, alpha = access.get()
            assert(type(red) == "number" and type(green) == "number" and type(blue) == "number",
                "group color binding truncated the native channels")
            local r, g, b = initial:GetRGB()
            assert(red == r and green == g and blue == b)
            assert((initial._msuf2GetColorOpacity and initial._msuf2GetColorOpacity()) == alpha)
            checked[setting.control] = true
        end
    end
end
local expected = client == "Mainline" or client == "Forever"
for _, suffix in ipairs({ "fill-color", "outline-color" }) do
    assert((checked[bars .. suffix] == true) == expected, "wrong client availability for " .. suffix)
end

-- Open the shipped Class Resources result and exercise the visible native Power Text dropdown.
do
    local player = assert(M.EditorPilot.Open("player"))
    player.body:SetSize(1250, 540)
    player.inspectorPanel:SetSize(380, 470)
    player:Layout()
    local index = M.Search.StaticIndex
    while not index.Advance() do end
    local found
    for _, record in ipairs(index.GetRecords()) do
        if index.TargetField(record, "controlId") == "menu2.classpower.advanced.detached.power.text.sep" then
            local opened, _, matched = M.Search._RoutingAPI.OpenSearchTarget("classpower", record.label, nil, nil, nil, record.exactTarget)
            assert(opened and matched and player.inspectedKey == "Power Text")
            local row = player.inspectedSetting
            assert(row.control == "menu2.uf_player.unit.text.power.separator" and row.savedKey == "player.powerTextSeparator")
            local dropdown = assert(player.unitEditorWidgets[row.key])
            assert(dropdown:IsVisible())
            dropdown._msuf2CommandAction.set("~")
            assert(mw.env.MSUF_DB.player.powerTextSeparator == "~")
            found = true
            break
        end
    end
    assert(found, "the shipped detached player power separator result was missing")
end
