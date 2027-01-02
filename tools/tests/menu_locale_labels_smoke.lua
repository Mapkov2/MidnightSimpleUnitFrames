-- menu_locale_labels_smoke.lua <root> <client>
-- German menu: labels and slider values that the menu puts together itself are translated, not only plain texts.
local root, client = assert(arg[1]), assert(arg[2], "usage: <root> <client>")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local shift = false
local function InstallTimerInputs(world)
    World.InstallNativeUnitInputs(world)
    local env = world.env
    env.GetMirrorTimerInfo = function() return "UNKNOWN" end
    env.GetMirrorTimerProgress = function() return 0 end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown = function() return false end
    env.IsShiftKeyDown = function() return shift end
    env.GetCursorPosition = function() return 360, 240 end
end
-- Search before the group editor exists. The English query must still find the German caption.
do
    local mw = World.Open(root, client, { page = "home", locale = "deDE" })
    assert(mw.core.FinalizeLocale() == "deDE", "menu language did not load")
    local M = mw.M
    local id = "menu2.gf_layout.group.field.deadskull"
    local function Target(rec)
        return rec and rec.key == "gf_layout" and M.Search.StaticIndex.TargetField(rec, "controlId") == id
    end
    local function Plain(label)
        return (label:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    local function Drain()
        for i = 1, 1000 do
            if #mw.world.widgets.timers == 0 then return end
            mw:RunTimers(1000)
        end
        error("search did not finish")
    end
    local box = M.nav.searchBox
    local palette = box._msuf2SearchPalette
    box:SetFocus()
    World.FireScript(box, "OnEditFocusGained")
    box:SetText("skull instead of dead")
    World.FireScript(box, "OnTextChanged", true)
    Drain()
    local suggestion
    for _, button in ipairs(palette.rows) do
        if button:IsVisible() and Target(button._msuf2PaletteResult) then
            suggestion = Plain(button._msuf2PaletteLabel)
        end
    end
    assert(suggestion == "Totenkopf statt „Tot“", "cold skull suggestion: " .. tostring(suggestion))
    assert(palette.moreResults:IsVisible())
    World.FireScript(palette.moreResults, "OnClick", "LeftButton")
    Drain()
    assert(not M.cache.gf_editor and not M.cache.gf_layout, "group layout was already open")
    local result
    for _, row in ipairs(M.cache.search._msuf2SearchView.rows) do
        if row.button:IsVisible() and Target(row.rec) then result = row.button end
    end
    assert(result and Plain(result._msuf2Label) == suggestion, "wrong skull result caption")
    World.FireScript(result, "OnClick", "LeftButton")
    Drain()
    local ui = M.cache.gf_editor.editorUI
    assert(ui.scope == "party" and ui.inspectedSetting.control == id, "wrong skull search destination")

    -- Compact switches have their own caption. The history entry keeps its complete description.
    local toggle = Rows.Show(mw, "party", "gf_party.deadSkull")
    local history = toggle._msuf2EditorHistoryWidget
    assert(toggle._msuf2Label:GetText() == "Totenkopf statt „Tot“", "untranslated compact skull label")
    assert(history._msuf2Label:GetText() == M.Tr("Show skull instead of Dead"), "history lost the full label")
    assert(not toggle:GetChecked(), "search changed the skull toggle")
end

local mw = World.Open(root, client, {
    locale = "deDE", page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        InstallTimerInputs(world)
        local env = world.env
        local create = env.CreateFrame
        env.CreateFrame = function(kind, ...)
            local frame = create(kind, ...)
            if kind == "ColorSelect" then
                local function Thumb(self) return self:CreateTexture(nil, "OVERLAY") end
                function frame:SetColorWheelTexture() end
                function frame:SetColorValueTexture() end
                function frame:SetColorWheelThumbTexture() self.wheelThumb = Thumb(self) end
                function frame:SetColorValueThumbTexture() self.valueThumb = Thumb(self) end
                function frame:GetColorWheelThumbTexture() return self.wheelThumb end
                function frame:GetColorValueThumbTexture() return self.valueThumb end
                function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
                function frame:GetColorRGB() return self.r or 1, self.g or 1, self.b or 1 end
            end
            return frame
        end
    end,
})
assert(mw.core.FinalizeLocale() == "deDE", "menu language did not load")
local M = mw.M
local W = M.Widgets
M.Theme.ReducedMotionEnabled = function() return true end

-- 1. The color picker names a color shared by all frames in the menu language, once, in its title and in its list.
local panel, items
local openPicker, openDropdown = W.OpenColorContextPicker, W.OpenDropdown
W.OpenColorContextPicker = function(...) panel = openPicker(...) return panel end
local SUFFIX = " (all frames)"
local checked, prediction = 0, false
local function CheckPicker(where)
    if not (panel and panel:IsShown()) then return end
    W.OpenDropdown = function(_, values) items = values return true end
    panel:SetContextListShown(true)
    W.OpenDropdown = openDropdown
    for i, owner in ipairs(panel.owners) do
        local label = owner._msuf2ColorLabel
        if type(label) == "string" and label:sub(-#SUFFIX) == SUFFIX then
            local base = label:sub(1, -#SUFFIX - 1)
            assert(not base:find(SUFFIX, 1, true), where .. ": the suffix is there twice: " .. label)
            local want = M.Tr(base) .. " (alle Frames)"
            panel:SetOwner(owner)
            assert(panel.selector.label:GetText() == want, where .. ": the title shows " .. tostring(panel.selector.label:GetText()))
            local item = items[i]
            assert((item.translate == false and item.text or M.Tr(item.text)) == want, where .. ": the list shows " .. tostring(item.text))
            checked, prediction = checked + 1, prediction or base == "Heal prediction"
        end
    end
    panel:Finish(true)
    panel = nil
end
mw.env.MSUF_DB.player.showName = true
local ui = Rows.Open(mw, "player")
for _, key in ipairs({ "Buffs", "Debuffs" }) do
    local part = ui.partByKey[key]
    assert(ui:Reveal("player", key, part.presence))
    mw:RunTimers()
    local initial = ui.mod.adapter.Presence(part, "player")
    for step = 0, 2 do
        local switch = assert(ui.unitEditorWidgets[part.presence.key])
        local enabled = ui.mod.adapter.Presence(part, "player")
        assert(switch:IsVisible() and switch:GetChecked() == enabled and enabled == (initial ~= (step == 1)), key)
        local note = ui.actionsNote
        if enabled then
            assert(not (note and note:IsVisible()), key .. " still shows an off note")
        else
            local text = note and note:IsVisible() and note:GetText()
            assert(text == M.Tr(key) .. ": Aus", key .. " off note: " .. tostring(text))
        end
        if step < 2 then switch:Click() mw:RunTimers() end
    end
end
-- Composed switch labels must bypass the translation lookup on both new and pooled headings.
for _, key in ipairs({ "Custom container 1", "Defensive Buffs", "Custom container 2", "Custom container 1" }) do
    assert(ui:SelectPart(key, true))
    mw:RunTimers()
    local entry = ui.entries[2]
    local title = ui.currentRows.disclosures[entry.heading].title:GetText()
    local tab = M.UnitEditorHomes.Tab(ui, ui.homes.byKey.Buffs)
    local expected = key == "Defensive Buffs" and M.Tr("Enable defensive buffs") or M.Format("Enable %s", M.Tr(tab.label))
    assert(title == expected and not (M.missingLocaleKeys or {})[title], "translated heading looked up again: " .. title)
end
for _, home in ipairs(ui.homes) do
    M.UnitEditorHomes.Open(ui, home.key)
    mw:RunTimers()
    local buttons = {}
    for _, button in ipairs(ui.homeDotButtons or {}) do buttons[#buttons + 1] = button end
    for _, button in pairs(ui.headingActions or {}) do buttons[#buttons + 1] = button end
    for _, button in ipairs(buttons) do
        if button:IsVisible() and button:IsEnabled() then
            World.FireScript(button, "OnClick", "LeftButton")
            CheckPicker(home.key)
        end
    end
end
for _, part in ipairs(ui.parts) do
    for _, setting in ipairs(part.settings or {}) do
        local section = not prediction and ui.mod.adapter.IsAvailable(setting, "player")
            and M.UnitEditorHomes.SectionOf(ui.homes, part, setting)
        if section and section.name == "Heal prediction" and section.home.key == "Health bar"
            and ui:Reveal("player", part.key, setting) then
            mw:RunTimers()
            World.FireScript(ui.headingActions["Health bar//Heal prediction"], "OnClick", "LeftButton")
            CheckPicker("Heal prediction")
        end
    end
end
assert(checked > 5 and prediction, "too few shared colors were opened: " .. checked)

-- Selecting a status tile names the detail panel in German without toggling its switch.
do
    M.UnitEditorHomes.Open(ui, "Status icons")
    mw:RunTimers()
    local function ActiveTiles()
        for row in pairs(ui.focusRows) do
            if row.style == "icons" and row:IsVisible() then return row end
        end
        error("missing visible player status tiles")
    end
    local function SelectStatus(key, expected)
        local tile
        for _, entry in ipairs(ActiveTiles().entries) do
            if entry.status == key and entry.body then tile = entry break end
        end
        assert(tile and tile.body:IsVisible() and tile.body._msuf2Label:GetText() == expected, key .. " caption")
        local checkedBefore = tile.widget:GetChecked()
        tile.body:Click("LeftButton")
        mw:RunTimers()
        local row = ActiveTiles()
        assert(row.selected == key and row.heading:IsVisible(), key .. " selection")
        assert(tile.widget:GetChecked() == checkedBefore, key .. " changed its switch")
        assert(row.heading:GetText() == expected, key .. " heading: " .. tostring(row.heading:GetText()))
    end
    SelectStatus("statusCombat", "Kampf")
    SelectStatus("level", "Stufe")
end

-- The group sample shows the state words of the live frame: translated, or the skull when it is switched on.
do
    local conf = mw.core.GF.GetConf("party")
    conf.enabled = true
    local function Sample(key)
        return M.cache.gf_editor.editorUI.groupBox._msufGFRenderState.mock._cell["_msufScene_" .. key]
    end
    local function CheckTile(key, expected)
        local editor = Rows.Open(mw, "party")
        M.UnitEditorHomes.Open(editor, "Status icons")
        mw:RunTimers()
        local body
        for row in pairs(editor.focusRows) do
            for _, entry in ipairs(row:IsVisible() and row.entries or {}) do
                local status = type(entry.status) == "table" and entry.status.value or entry.status
                if status == key and entry.body then body = entry.body end
            end
        end
        assert(body, "missing group tile " .. key):Click("LeftButton")
        mw:RunTimers()
        local text = Sample(key)
        assert(text:IsVisible() and text:GetAlpha() == 1, key .. " sample is not visible")
        assert(text:GetText() == expected, key .. " sample: " .. tostring(text:GetText()))
    end
    local skull = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:0|t"
    CheckTile("statusText", "TOT")
    CheckTile("statusGhostText", "GEIST")
    for _, expected in ipairs({ skull, "TOT" }) do
        Rows.Show(mw, "party", "gf_party.deadSkull"):Click("LeftButton")
        mw:RunTimers()
        assert(conf.deadSkull == (expected == skull) and Sample("statusText"):GetText() == expected, "skull switch left the old sample")
        CheckTile("statusText", expected)
    end
    CheckTile("statusGhostText", "GEIST")
end

-- The 180-unit Focus Target sample leaves 94 units before the health text.
assert(M.Tr("Marked Add") == "Markiertes Add", "unexpected compact target sample")

-- 2. The combat icon with crossed throwing weapons is called what it shows.
local thrown
M.editorUnitStatus = { unit = "player", value = "statusCombat" }
for _, choice in ipairs(M.UnitPage.CurrentStatusSpec("player").symbols) do
    if choice.value == "weapon_thrown_crossed" then thrown = M.Tr(choice.text) end
end
assert(thrown == "Wurfwaffen", "the thrown weapon icon reads " .. tostring(thrown))

-- Only the outline section names are disabled. The solid entry remains selectable.
do
    local picker = Rows.Show(mw, "all frames", "bars.barOutlineTexture")
    picker:Click()
    mw:RunTimers()
    local headers, solid = {}, nil
    for _, row in ipairs(mw.world.widgets.frames) do
        local item = row._msuf2Item
        if row._msuf2Owner == picker and row:IsVisible() and type(item) == "table" then
            local text = row._msuf2Text:GetText()
            if item.header then
                assert(row._msuf2DropdownDisabled, "outline category became selectable")
                headers[item.text] = text
            elseif item.value == "" then
                solid = not row._msuf2DropdownDisabled and text
            elseif item.translate == false then
                assert(text == item.text, "literal outline media name changed")
            end
        end
    end
    assert(solid == "Keine (einfarbig)", "missing or disabled localized solid outline")
    assert(headers["True Outline"] == "Echte Kontur" and headers.Texture == "Textur", "untranslated outline category")
    picker:Click()
    mw:RunTimers()
    ui = Rows.Open(mw, "player")
end

-- 3. Slider boxes show words in the menu language and accept them again, next to the English ones.
local function Slider(scope, matches)
    if ui.scope ~= scope then ui:SetScope(scope) mw:RunTimers() end
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if matches(setting) then
                ui:SelectPart(part.key, false)
                mw:RunTimers()
                assert(ui:Reveal(scope, part.key, setting), "the row does not open on " .. scope)
                mw:RunTimers()
                return assert(ui.unitEditorWidgets[setting.key], "the row built no slider on " .. scope)
            end
        end
    end
end
local function Type(slider, typed, value, shown)
    local set = slider.SetValue
    function slider:SetValue(new) set(self, new) World.FireScript(self, "OnValueChanged", self:GetValue()) end
    World.FireScript(slider.editBox, "OnEditFocusGained")
    slider.editBox:SetText(typed)
    World.FireScript(slider.editBox, "OnEnterPressed")
    World.FireScript(slider.editBox, "OnEditFocusLost")
    mw:RunTimers()
    slider.SetValue = set
    assert(slider:GetValue() == value, typed .. " gives " .. tostring(slider:GetValue()))
    assert(slider.editBox:GetText() == shown, typed .. " shows " .. tostring(slider.editBox:GetText()))
    assert(slider.editBox:GetWidth() >= M.Theme.MeasureTabWidth(shown), shown .. " does not fit its box")
end
mw.env.MSUF_DB.boss.rangeFadeEnabled = true
local showPrompt = M.ShowPrompt
M.ShowPrompt = function() end
mw.env.MSUF_DB.player.nameTextLayer = 0
local layer = assert(Slider("player", function(setting) return setting.control == "menu2.uf_player.unit.text.advanced.nametextlayer" end))
layer._msuf2RefreshFromModel()
local low, high = layer:GetMinMaxValues()
assert(low == 0 and high == 30 and layer._msuf2LayerShortcutButton and layer.editBox:GetText() == "Basis",
    "a saved base placement must be distinct from Auto")
Type(layer, "1", 1, "1")
layer._msuf2RefreshFromModel()
assert(layer:GetMinMaxValues() == 1)
Type(layer, "Auto", 1, "1")
local icon = assert(Slider("player", function(setting) return setting.control == "menu2.uf_player.unit.castbar.detail.msuf2_castbar_icon_layer" end))
assert(icon.editBox:GetText() == "Auto" and icon._msuf2LayerShortcutButton)
Type(icon, "30", 30, "30")
Type(icon, "0", 30, "30")
Type(icon, "Auto", 0, "Auto")
M.ShowPrompt = showPrompt
local rate = Slider("boss", function(setting) return setting.control == "menu2.uf_boss.unit.range_fade.update_rate" end)
assert(rate or client ~= "Mainline", "no update rate row")
if rate then
    Type(rate, "7 / Sek.", 7, "7 / Sek.")
    Type(rate, " STANDARD ", 0, "Standard")
    Type(rate, "9 / sec", 9, "9 / Sek.")
    Type(rate, "abc7", 9, "9 / Sek.")
end
local duration = assert(Slider("player", function(setting) return setting.label == "Maximum duration" end), "no aura duration row")
Type(duration, "30", 30, "30s")
Type(duration, "aus", 0, "Aus")
Type(duration, "45s", 45, "45s")
Type(duration, " off ", 0, "Aus")

-- A name typed in the editor stays literal even when it is also a translation key.
do
    local prefix = "auras3.customContainers.perUnit.player.items.1."
    local id = "auras3.player.custom.1."
    local function Reveal(key)
        local widget, row, editor = Rows.Show(mw, "player", prefix .. key)
        return M.EditorSpecs.RowAccess(row, M.EditorSpecs.ScopeOf(editor, row)), widget, editor
    end
    local function Click(button)
        assert(button:IsVisible() and button:IsEnabled())
        World.FireScript(button, "OnClick", "LeftButton")
        mw:RunTimers()
    end
    local enabled = Reveal("enabled")
    if not enabled.get() then enabled.write(true) end
    mw:RunTimers()
    local function CheckName(name)
        local access, box = Reveal("name")
        if name then
            box:SetText(name)
            World.FireScript(box, "OnEnterPressed")
            mw:RunTimers()
        end
        local expected = name or M.Format("Custom %d", 1)
        assert(access.get() == expected)
        local effect, _, editor = Reveal("frame.type")
        if effect.get() ~= "border" then effect.write("border") end
        mw:RunTimers()
        Click(editor.layerButton)
        local popup = assert(M.LayerOverview.popup)
        local function Find(suffix)
            for i = 1, popup._visibleCount do
                local row = popup._rows[i]
                if row._data and row._data.id == id .. suffix and row:IsVisible() then return row end
            end
        end
        assert(Find("layer")._label:GetText() == expected, "layer overview translated the container name " .. expected)
        Click(popup._more)
        local full = M.Format("%s Full-Frame Effect", expected)
        assert(Find("layer")._label:GetText() == expected and Find("frame.layer")._label:GetText() == full)
        if name == "Target" then
            local strata = {}
            for _, row in ipairs(M.CollectFrameStrataRows()) do strata[row.id] = row.label end
            assert(strata[id .. "strata"] == M.Format("%s Icons", name) and strata[id .. "frame.strata"] == full)
            popup._search:SetText(name)
            World.FireScript(popup._search, "OnTextChanged", true)
            mw:RunTimers()
            assert(popup._searching and Find("layer") and Find("frame.layer"), "literal search lost the effect")
            local data = Find("layer")._data
            assert(M.LayerOverview.SetLayerValue(data, data.layer == 9 and 8 or 9))
            assert(M.GetHistoryState().undoLabel == M.Format("%s: %s", M.Tr("Layer"), name))
        end
        M.LayerOverview.Hide()
        mw:RunTimers()
        assert(Reveal("name").get() == expected)
    end
    CheckName(nil)
    CheckName("Target_Q7")
    CheckName("Target")
end

-- Blizzard's default pet frame keeps its player frame, so the switch that brings the pet frame back says so. The player's own does not.
local nativeTooltip, lines = mw.env.GameTooltip, {}
local function Keep(_, text) lines[#lines + 1] = tostring(text) end
local function Nothing() end
mw.env.GameTooltip = { SetText = Keep, AddLine = Keep, SetOwner = Nothing, Show = Nothing, Hide = Nothing }
-- The German Reset tooltip names the same warning whether Breath is folded or open.
do
    local breath, warning = Rows.Find(ui, "general.castbarTimers.breath.lowWarning")
    local adapter = ui.mod.adapter
    assert(breath and not ui.frameOff and not adapter.Presence(breath, "player"))
    assert(adapter.SetPresence(breath, "player", true))
    ui:RefreshSelection()
    assert(ui:Reveal("player", breath.key, warning))
    mw:RunTimers()
    local function Click(button)
        assert(button:IsVisible() and button:IsEnabled())
        button:Click("LeftButton")
        mw:RunTimers()
    end
    Click(ui.unitEditorWidgets[warning.key])
    local id = "Castbar//Breath"
    for i, entry in ipairs(ui.entries) do
        if entry.heading == id then
            local panel, offset = ui.inspectorPanel, ui.entryTops[i + 1]
            offset = math.min(offset, ui.inspectorChild:GetHeight() - panel:GetHeight())
            panel:SetVerticalScroll(offset)
            World.FireScript(panel, "OnVerticalScroll", offset)
            mw:RunTimers()
            break
        end
    end
    local function Marked(frame)
        return frame and frame._msufResetHoverFill and frame._msufResetHoverFill:IsShown() or false
    end
    for _, expanded in ipairs({ false, true }) do
        Click(ui.currentRows.disclosures[id])
        local cache, reset = ui.currentRows, ui.resetPart
        local header, row = cache.disclosures[id], cache.widgets[warning.key]
        assert(header.entry.expanded == expanded and header:IsVisible() and cache.visible[header])
        assert((row and cache.visible[row] and row:IsVisible() or false) == expanded)
        assert(ui.inspectedKey == breath.key and reset:IsVisible() and reset:IsEnabled() and reset.count == 1)
        lines = {}
        World.FireScript(reset, "OnEnter")
        assert(table.concat(lines, "\n"):find("Restzeitwarnung", 1, true))
        assert(Marked(header) == not expanded, "Reset missed folded Breath or marked its open heading")
        assert(Marked(row) == expanded, "Reset marked the wrong warning row state")
        World.FireScript(reset, "OnLeave")
        assert(not Marked(header) and not Marked(row))
    end
    Click(ui.unitEditorWidgets[warning.key])
    assert(adapter.SetPresence(breath, "player", false))
    ui:RefreshSelection()
    mw:RunTimers()
end
for unit, expected in pairs({ player = false, pet = true }) do
    local switch = assert(Slider(unit, function(setting) return setting.label == "Force Blizzard frame on" end), "no Blizzard frame switch on " .. unit)
    lines = {}
    World.FireScript(switch, "OnEnter")
    World.FireScript(switch, "OnLeave")
    local said = table.concat(lines, "\n")
    assert(said:find("Blizzards Standardfenster aktiv", 1, true), unit .. ": the switch shows no tooltip: " .. said)
    assert((said:find("Blizzards Begleiterrahmen an Blizzards Spielerrahmen", 1, true) ~= nil) == expected,
        unit .. ": wrong hint on Blizzard's player frame: " .. said)
end
local revisit
-- Reset still names and marks the visible Breath setting when only the Player frame is off.
do
    -- Keep the first Castbar visit in mw cold. Revisit the same Player home here after Reset.
    local resetWorld = World.Open(root, client, {
        locale = "deDE", page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = InstallTimerInputs,
    })
    assert(resetWorld.core.FinalizeLocale() == "deDE" and resetWorld.env.MSUF_DB ~= mw.env.MSUF_DB)
    resetWorld.M.Theme.ReducedMotionEnabled = M.Theme.ReducedMotionEnabled
    local ui = Rows.Open(resetWorld, "player")
    ui.listScroll:SetSize(220, 470)
    ui:Layout()
    local tooltip = resetWorld.env.GameTooltip
    resetWorld.env.GameTooltip = mw.env.GameTooltip
    local adapter = ui.mod.adapter
    local breath, warning = Rows.Find(ui, "general.castbarTimers.breath.lowWarning")
    assert(breath and breath.timer == "breath" and not adapter.Presence(breath, "player"))
    assert(adapter.Presence(ui.frameWhole, "player") and resetWorld.core.TimerBars.Get("breath", "lowWarning") == false)
    assert(adapter.SetPresence(breath, "player", true))
    ui:RefreshSelection()
    assert(ui:Reveal("player", breath.key, warning))
    resetWorld:RunTimers()
    assert(not ui.resetPart or not ui.resetPart:IsVisible(), "enabling Breath alone offered Reset")
    World.FireScript(assert(ui.unitEditorWidgets[warning.key]), "OnClick", "LeftButton")
    resetWorld:RunTimers()
    for _, enabled in ipairs({ true, false, true }) do
        if adapter.Presence(ui.frameWhole, "player") ~= enabled then
            assert(adapter.SetPresence(ui.frameWhole, "player", enabled))
            ui:RefreshSelection()
        end
        assert(ui:Reveal("player", breath.key, warning))
        resetWorld:RunTimers()
        assert(ui.frameOff == not enabled and ui.inspectedKey == breath.key and adapter.Presence(breath, "player"))
        assert(resetWorld.core.TimerBars.Get("breath", "lowWarning") == true)
        local row, reset = ui.currentRows.widgets[warning.key], ui.resetPart
        assert(row and ui.currentRows.visible[row] and row:IsVisible() and row:IsEnabled())
        assert(reset and reset:IsVisible() and reset:IsEnabled() and reset.count == 1)
        lines = {}
        World.FireScript(reset, "OnEnter")
        assert(table.concat(lines, "\n"):find("Restzeitwarnung", 1, true), "Breath Reset omitted Restzeitwarnung")
        assert(row._msufResetHoverFill and row._msufResetHoverFill:IsShown(), "Breath Reset missed the warning row")
        World.FireScript(reset, "OnLeave")
        assert(not row._msufResetHoverFill:IsShown())
    end
    World.FireScript(assert(ui.unitEditorWidgets[warning.key]), "OnClick", "LeftButton")
    resetWorld:RunTimers()
    -- Switch focus with the threshold still on screen. No scroll or visibility event can refresh it.
    local owner, threshold = Rows.Find(ui, "general.castbarTimers.breath.warningPercent")
    assert(owner == breath and adapter.Presence(breath, "player"))
    local cache, bars = ui.currentRows, resetWorld.core.TimerBars
    local holder = assert(cache.widgets[threshold.key], "missing Breath threshold")
    local function Visible()
        return ui.currentRows == cache and cache.widgets[threshold.key] == holder and cache.visible[holder] and holder:IsVisible()
    end
    local function UnderWarning()
        assert(ui.inspectedKey == breath.key and bars.Get("breath", "lowWarning") == false)
        assert(Visible() and cache.visible[cache.widgets[warning.key]] and cache.widgets[warning.key]:IsVisible())
        assert(ui.unitEditorWidgets[threshold.key]._msuf2AppliedEnabled == false)
        assert(not holder.needsLine or not holder.needsLine:IsVisible(), "redundant link under Breath warning")
        local head
        for _, entry in ipairs(ui.entries) do
            if entry.block == "head" then head = entry.setting end
            if entry.setting == threshold then
                assert(head == warning and entry.block == "row" and not entry.offPart)
                return
            end
        end
        error("missing Breath threshold entry")
    end
    UnderWarning()
    local revision, offset = ui.controlRevision, ui.inspectorPanel:GetVerticalScroll()
    assert(holder.editorControlRevision == revision)
    local trace = { world = resetWorld, ui = ui, cache = cache, holder = holder, threshold = threshold, shows = 0, hides = 0 }
    World.FireVisibilityScripts(holder)
    holder:HookScript("OnHide", function() trace.hides = trace.hides + 1 end)
    holder:HookScript("OnShow", function() trace.shows = trace.shows + 1 end)
    local castbar
    for _, row in ipairs(ui.listRows) do
        local hit = row.hit
        if row:IsVisible() and hit and hit.home == ui.homes.byKey.Castbar and not hit.setting and not hit.matched then
            castbar = row
            break
        end
    end
    assert(castbar and castbar:IsEnabled(), "missing Castbar list row")
    castbar:Click("LeftButton")
    assert(ui.inspectedKey == "Castbar" and Visible() and ui.inspectorPanel:GetVerticalScroll() == offset)
    assert(trace.hides == 0 and trace.shows == 0 and ui.controlRevision == revision and holder.editorControlRevision == revision)
    local link = holder.needsLine
    assert(link and link:IsVisible(), "Castbar lost the visible Breath warning link on focus change")
    assert(link.goal and link.goal.scope == "player" and link.goal.part == "timer:breath" and link.goal.key == warning.key)
    assert(link.caption:GetText():find("(" .. resetWorld.M.Tr(bars.Labels.breath) .. ")", 1, true), link.caption:GetText())
    link:Click("LeftButton")
    resetWorld:RunTimers()
    UnderWarning()
    trace.hides, trace.shows = 0, 0
    assert(adapter.SetPresence(breath, "player", false))
    ui:RefreshSelection()
    resetWorld:RunTimers()
    resetWorld.env.GameTooltip = tooltip
    assert(adapter.Presence(ui.frameWhole, "player"))
    assert(adapter.Presence(breath, "player") == false and resetWorld.core.TimerBars.Get("breath", "lowWarning") == false)
    resetWorld.env.MSUF_DB.gf_party.enabled = true
    resetWorld.core.GF.InvalidateConfCache()
    local group = Rows.Open(resetWorld, "party")
    assert(resetWorld.M.activeKey == group.ctx.key and group.ctx.key ~= ui.ctx.key)
    revisit = trace
end
if client == "Mainline" then
    local item = M.UnitEditorAuraRows.Item("player", 1)
    local enabled, fixed = item.enabled, item.placed.reminderEnabled
    item.enabled, item.placed.reminderEnabled = true, true
    M.UnitEditorAuraRows.Invalidate()
    local toggle = assert(Slider("player", function(setting)
        return setting.control == "menu2.uf_player.auras.custom-container.reminder.click-cast"
            and setting.prepareValue == "custom1_setup"
    end), "missing click-cast switch for custom container 1")
    assert(toggle:IsEnabled(), "fixed slots should enable the click-cast switch")
    assert(toggle:GetChecked(), "fixed slots should allow clicks by default")
    local hit = assert(toggle._msuf2LabelHit)
    lines = {}
    World.FireScript(hit, "OnEnter")
    World.FireScript(hit, "OnLeave")
    local tip = table.concat(lines, " ")
    assert(tip:find("verknüpften Gegenstand", 1, true) and tip:find("Ohne Gegenstand wirkst du", 1, true)
        and tip:find("Waffenerinnerungen sind nur mit", 1, true) and not tip:find("nur Zauber", 1, true),
        "reminder tooltip must explain linked items, spell fallback and the weapon item requirement: " .. tip)
    item.enabled, item.placed.reminderEnabled = enabled, fixed
    M.UnitEditorAuraRows.Invalidate()
end
local capturedTooltip = mw.env.GameTooltip
mw.env.GameTooltip = nativeTooltip

-- 4. The status texts of the Group Editor paint with shared colors too.
mw.env.MSUF_DB.gf_party.enabled = true
mw.core.GF.InvalidateConfCache()
local groupUI = Rows.Open(mw, "party")
-- Spell effect priority orders effects within one layer. A higher layer still takes precedence.
if client == "Mainline" then
    local level = mw.core.UF.Layers.AuraEffectLevel
    assert(level(9, 1) > level(9, 10) and level(10, 10) > level(9, 1), "spell effect priority or layer order changed")
    local setting = { page = "gf_auras", control = "menu2.gf_auras.group.spell.frame.priority" }
    local resolve = assert(M.EditorSpecs.Row(setting, "gf_party"))
    local help = resolve({ unit = "gf_party", ui = groupUI, setting = setting }).row.tip[2]
    assert(help:find("1 has the highest priority and 10 the lowest", 1, true), "wrong spell priority help: " .. help)
    local translated = M.Tr(help)
    assert(translated:find("1 die höchste Priorität und 10 die niedrigste", 1, true), "wrong deDE spell priority help: " .. translated)
end

for key, colors in pairs({ ["Level Text"] = 5, ["Threat %"] = 3 }) do
    local part = groupUI.partByKey[key]
    assert(part or key == "Threat %" and client ~= "Vanilla", "no part " .. key)
    if part then
        groupUI.mod.adapter.SetPresence(part, "party", true)
        assert(groupUI:Reveal("party", part.key, part.settings[1]), key .. " does not open")
        mw:RunTimers()
        local before = checked
        World.FireScript(groupUI.homeStatusDots, "OnClick", "LeftButton")
        CheckPicker(key)
        assert(checked == before + colors, key .. " names " .. checked - before .. " shared colors")
    end
end

-- Reusing the indicator size slider for a bar must also update the localized title.
do
    local conf = mw.core.GF.GetConf("party").spellIndicators
    local spec = client == "Mainline" and "AugmentationEvoker"
        or (client == "Forever" or client == "Vanilla") and "ClassicDruid" or "DisciplinePriest"
    conf.enabled, conf.spec = true, spec
    local function Field(suffix)
        return Rows.Show(mw, "party", function(row)
            return row.control and row.control:match("group%.spell%.(.+)$") == suffix
        end)
    end
    local selectAura = Field("selected_aura")
    local aura = spec == "AugmentationEvoker" and "EbonMight" or spec == "ClassicDruid" and "Regrowth" or "PainSuppression"
    selectAura._msuf2CommandAction.set(aura)
    mw:RunTimers()
    for _, mode in ipairs({ "icon", "bar", "icon" }) do
        Field("selected.placed.type")._msuf2CommandAction.set(mode)
        mw:RunTimers()
        local slider = Field("placed.size")
        local title = slider._msuf2Title or slider._msuf2Label
        assert(title:GetText() == (mode == "bar" and "Höhe" or "Größe"), "wrong indicator size label for " .. mode)
    end
end

-- The disabled thickness link and tooltip must translate the same source key exactly once.
if client == "Mainline" then
    local gp = M.GroupPage
    gp.Conf("party").spellIndicators = { enabled = true, spec = "DisciplinePriest", specs = { DisciplinePriest = {
        PowerWordShield = { enabled = true, frame = { type = "healthtint" } }
    } } }
    mw.core.GF.InvalidateCompiledSpecs("party")
    gp.SetCurrentSpellAura("party", "PowerWordShield", "DisciplinePriest")
    local width = Rows.Show(mw, "party", function(row) return row.control == "menu2.gf_auras.group.spell.frame.thickness" end)
    local text, _, _, key = W.DisabledReasonText(width)
    local choices = M.Tr("Border") .. " / " .. M.Tr("Glow") .. " / " .. M.Tr("Pulse")
    assert(key == "Border / Glow / Pulse" and text == M.Format("Needs %s: %s", M.Tr("Effect"), choices), "wrong translated thickness hint")
    assert(not (M.missingLocaleKeys or {})[choices], "translated effect choices looked up again: " .. choices)
end

-- 5. The color picker gives its German words the width they need, in both sizes. Widths as the client draws them.
local methods = mw.world.widgets.Methods
local unbounded = methods.GetUnboundedStringWidth
local widths = { Kopieren = 37.8, Speichern = 43.5, Bearbeiten = 47.3, ["Farbe anwenden"] = 71.8, ["Weitere Optionen"] = 76.3,
    ["Weniger Optionen"] = 78.1, Abbrechen = 46.9, ["Zuletzt verwendet"] = 100.7, Klasse = 36, Gespeichert = 65.8, Quick = 30.1 }
methods.GetUnboundedStringWidth = function(label) return widths[label:GetText()] or #(label:GetText() or "") * 5 end
W.OpenDropdown = function() return true end
local picker = openPicker("Power", { { _msuf2ColorLabel = "Power bar",
    GetRGB = function() return 0.9, 0.8, 1 end, SetRGB = function() end } })
W.OpenDropdown = openDropdown
-- Free pixels beside a button's word, and the button's width.
local function Row(room, gap, ...)
    local used = -gap
    for i = 1, select("#", ...) do
        local button = select(i, ...)
        local label, inset = button._msuf2Label, 0
        for point = 1, label:GetNumPoints() do
            local _, to, _, x = label:GetPoint(point)
            inset = inset + math.abs(x) + (to == button._msuf2FlatIcon and to and 17 or 0)
        end
        local word = label:GetText()
        assert(button:GetWidth() - inset >= widths[word], word .. " has " .. button:GetWidth() - inset .. " px")
        used = used + gap + button:GetWidth()
    end
    assert(used <= room + 0.01, "a button row is " .. used .. " px wide in " .. room)
end
Row(282, 10, picker.more, picker.cancel, picker.done)
local _, beside = picker.selector.separator:GetPoint(1)
assert(beside == picker.selector.editingLabel, "the line in the target selector does not follow the word before it")
picker:SetAdvanced(true)
Row(562, 10, picker.more, picker.cancel, picker.done)
local _, _, _, hexX = picker.hex:GetPoint(1)
Row(340 - hexX - picker.hex:GetWidth() - 6, 6, picker.copy, picker.save)
Row(328, 3, unpack(picker.paletteTabs))
-- The hint spans the card between the last row of saved colors (157) and the letters above the inputs (177).
assert(picker.savedHint:GetNumPoints() == 2, "the hint has no width")
local _, _, _, _, hintY = picker.savedHint:GetPoint(1)
assert(hintY <= -157 and hintY >= -165, "the hint is at " .. hintY)
assert(#picker.savedHint:GetText() * 5 <= 328, "the hint does not fit on its line")
picker:Finish(true)
methods.GetUnboundedStringWidth = unbounded

-- Choosing Custom color from Player while Target is expanded opens that one color directly.
do
    assert(mw:Select("opt_fonts"))
    local fonts = assert(M.cache.opt_fonts.fontList)
    local list = M.GlobalFontsParts.List
    local player, target = fonts.byId.player, fonts.byId.target
    list.Select(fonts, target, true)
    mw:RunTimers()
    list.OpenColors(fonts, player)
    local field = fonts.fields["colors.player_name"]
    local function Pick(value)
        World.FireScript(field, "OnClick", "LeftButton")
        assert(W.IsDropdownOpen(field))
        field:SetValue(value)
        field._msuf2OnValueChanged(value)
        W.CloseDropdown()
        mw:RunTimers()
    end
    Pick("CLASS")
    assert(not W.IsColorContextPickerOpen() and field.read() == "CLASS")
    local db = M.EnsureDB()
    local old, shared, other = db.player.nameColorR, db.general.nameColorR, db.target.nameColorR
    Pick("CUSTOM")
    assert(panel and panel:IsShown(), "Global Font > Player > Custom color did not open the MSUF picker")
    assert(#panel.owners == 1 and panel.owner._msuf2ColorLabel == "Custom name color")
    panel:Apply(.21, .43, .65)
    assert(db.player.nameColorR == .21 and field.read() == "CUSTOM")
    World.FireScript(panel.cancel, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(field.read() == "CLASS" and db.player.nameColorR == old, "Cancel lost the previous mode or RGB")
    Pick("CUSTOM")
    panel:Apply(.31, .45, .67)
    World.FireScript(panel.done, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(field.read() == "CUSTOM" and db.player.nameColorR == .31)
    Pick("CUSTOM")
    assert(panel:IsShown() and panel.owner:GetRGB() == .31, "reselect did not edit the saved tint")
    panel:Finish(true)
    mw:RunTimers()
    assert(db.general.nameColorR == shared and db.target.nameColorR == other and fonts.selected == target)
    assert(M.Undo(), "no picker undo")
    mw:RunTimers()
    assert(db.player.nameColorR == old and field.read() == "CLASS", "one undo must restore color and mode")
    Pick("CUSTOM")
    panel:Finish(false)
    mw:RunTimers()
    assert(field.read() == "CUSTOM", "Apply with unchanged RGB did not select Custom color")
end

-- The native All frames picker follows matching overrides exactly once. Cancel restores the old masks.
do
    local db = M.EnsureDB()
    local player, focus = db.player, db.focus
    db.general.colorHealthTextByHealth = false
    player.fontOverride, player.fontStyle, player.colorHealthTextByHealth = false, { colorHealthTextByHealth = true }, false
    focus.fontOverride, focus.fontStyle, focus.colorHealthTextByHealth = false, { colorHealthTextByHealth = true }, "CLASS"
    local function HealthPicker()
        local field = Rows.Show(mw, "all frames", function(row)
            return row.control == "menu2.opt.fonts.global.colors.color.health.text.by.health"
        end)
        World.FireScript(field, "OnClick", "LeftButton")
        assert(W.IsDropdownOpen(field))
        field:SetValue("CUSTOM")
        field._msuf2OnValueChanged("CUSTOM")
        W.CloseDropdown()
        assert(panel and panel:IsShown(), "missing All frames custom health picker")
        panel:Apply(.13, .36, .72)
        panel:Apply(.16, .37, .82)
        mw:RunTimers()
        assert(db.general.colorHealthTextByHealth == "CUSTOM" and not player.fontStyle.colorHealthTextByHealth,
            "All frames picker left a matching override behind")
        assert(focus.fontStyle.colorHealthTextByHealth and focus.colorHealthTextByHealth == "CLASS", "independent tint lost")
    end
    HealthPicker()
    panel:Finish(true)
    mw:RunTimers()
    assert(player.fontStyle.colorHealthTextByHealth and db.general.colorHealthTextByHealth == false, "cancel lost the exact masks")
    HealthPicker()
    panel:Finish(false)
    mw:RunTimers()
    assert(M.Undo(), "missing All frames color undo")
    mw:RunTimers()
    assert(player.fontStyle.colorHealthTextByHealth and db.general.colorHealthTextByHealth == false, "undo split the shared tint")
end

-- Suite uses the German direction "Links" as an English key for chat links.
do
    local locale = mw.core.L
    local saved = rawget(locale, "Links")
    locale.Links = "Chatlinks"
    local left = mw.core.EditModeController.HUDDock.EnsurePositionPopup()._dockButtons.LEFT
    assert(left._msuf2Label:GetText() == "Links", "left docking edge reads " .. tostring(left._msuf2Label:GetText()))
    assert(left._msuf2SearchText == "Left" and left._msuf2Label._msuf2SearchText == "Left", "lost the dock search key")
    assert(M.Tr("Links") == "Chatlinks", "chat link translation lost")
    locale.Links = saved
end

-- The spell grid shares only click and drag advice. Each tile explains its own right-click.
do
    local popups = assert(loadfile(root .. "/tools/tests/static_popup_stub.lua"))().Install(mw.env)
    local spec = (client == "Forever" or client == "Vanilla") and "ClassicDruid" or "RestorationDruid"
    local cfg = { enabled = true, spec = spec, specs = {} }
    M.GroupPage.Conf("party").spellIndicators = cfg
    if client == "Mainline" then
        cfg.spec = "multi"
        M.gfSpellMultiSpecSelection = { party = "ArcaneMage" }
    end
    mw.core.GF.InvalidateCompiledSpecs("party")
    local frame = Rows.Show(mw, "party", function(row) return row.control == "menu2.gf_auras.group.spell.tile.slot.1" end)
    local grid = frame._tiles[1]._grid
    if client == "Mainline" then
        assert(grid.hint:GetText() == M.Tr("No spells for this spec."), "missing empty spell hint")
        cfg.spec = spec
        grid:Refresh()
    end
    local function Tile(kind)
        for _, tile in ipairs(frame._tiles) do
            if tile:IsVisible() and (tile._isAddTile and "add" or tile._customBuff and "custom" or "default") == kind then return tile end
        end
        error("missing " .. kind .. " spell tile")
    end
    local function RightClick(tile, tooltip)
        lines = {}
        mw.env.GameTooltip = capturedTooltip
        World.FireScript(tile, "OnEnter")
        World.FireScript(tile, "OnLeave")
        mw.env.GameTooltip = nativeTooltip
        assert(table.concat(lines, "\n"):find(M.Tr(tooltip), 1, true), tooltip)
        World.FireScript(tile, "OnClick", "RightButton")
        mw:RunTimers()
    end
    World.FireScript(Tile("add"), "OnClick", "LeftButton")
    local _, input = mw.env.StaticPopup_Visible("GENERIC_INPUT_BOX")
    assert(input and M.IsPromptShown("MSUF2_GF_SPELL_CUSTOM_BUFF_ID"), "missing add buff prompt")
    -- The boot world has no spell names. Model one real buff and delegate every other lookup.
    local spells, previous = mw.env.C_Spell, rawget(mw.env, "C_Spell")
    local buffName = M.Tr("Arcane Intellect")
    mw.env.C_Spell = setmetatable({ GetSpellName = function(id)
        if id == 1459 then return buffName end
        return spells.GetSpellName(id)
    end }, { __index = spells })
    input.editBox:SetText("1459")
    assert(popups.Click(input, 1))
    mw:RunTimers()
    local custom, normal = Tile("custom"), Tile("default")
    assert(custom._auraName == "1459" and normal._specKey == spec)
    local key = "MSUF2_REMOVE_CUSTOM_SPELL_INDICATOR"
    local name = normal._auraName
    local function Enabled() return not cfg.specs[spec][name] or cfg.specs[spec][name].enabled ~= false end
    local before = Enabled()
    RightClick(normal, "Right-click to toggle")
    assert(Enabled() ~= before and not M.IsPromptShown(key), "built-in tile did not toggle directly")
    RightClick(Tile("custom"), "Right-click to remove")
    local _, prompt = mw.env.StaticPopup_Visible("GENERIC_CONFIRMATION")
    assert(prompt and M.IsPromptShown(key), "missing custom removal confirmation")
    assert(prompt.text == M.Format('Remove custom buff "%s"?', buffName), "wrong buff in removal confirmation")
    assert(popups.Click(prompt, 2))
    mw.env.C_Spell = previous
    assert(cfg.specs[spec]["1459"].enabled == true and not M.IsPromptShown(key), "cancel removed or toggled custom buff")
    local hint = "Click: edit. Drag: reorder or preview."
    assert(grid.hint:IsVisible() and grid.hint:GetText() == M.Tr(hint) and M.Tr(hint) ~= hint, "wrong shared spell hint after adding custom buff")
    assert(grid.hint._msuf2SearchText == hint, "wrong spell grid search hint")
end

-- Shift-expand Player Castbar without selecting a timer, both on first visit and after returning from Party.
local function CheckCastbar(mw, trace)
    local M, bars = mw.M, mw.core.TimerBars
    assert(bars.IsAvailable("breath"), "missing Breath dependency checks on " .. client)
    local ids = { "breath", "fatigue", "feign" }
    for _, id in ipairs(ids) do bars.Set(id, "enabled", true) end
    local editor = Rows.Open(mw, "player", "Castbar")
    if trace then assert(editor == trace.ui and editor.currentRows == trace.cache, "lost the Player Castbar home") end
    local function ToggleAll()
        for _, heading in ipairs(editor.homeFolds) do
            if heading:IsVisible() and heading.entry.disclosure then
                shift = true
                World.FireScript(heading, "OnClick", "LeftButton")
                shift = false
                mw:RunTimers()
                return
            end
        end
        error("no visible Castbar heading")
    end
    for _, entry in ipairs(editor.entries) do
        if entry.disclosure and entry.expanded then ToggleAll() break end
    end
    ToggleAll()
    local function Locate(path)
        for i, entry in ipairs(editor.entries) do
            if entry.setting and entry.setting.savedKey == path then return i, entry.setting end
        end
        error("missing " .. path)
    end
    local function Hint(path)
        local i, row = Locate(path)
        local panel = editor.inspectorPanel
        local y = math.min(editor.entryTops[i + 1] - 60, editor.inspectorChild:GetHeight() - panel:GetHeight())
        panel:SetVerticalScroll(y)
        World.FireScript(panel, "OnVerticalScroll", y)
        mw:RunTimers()
        local holder = assert(editor.unitEditorWidgets[row.key], path):GetParent()
        while holder and not holder.needsLine do holder = holder:GetParent() end
        assert(editor.inspectedKey == "Castbar" and not editor.entries[i].offPart, path)
        if trace and row == trace.threshold then
            assert(holder == trace.holder and editor.currentRows.visible[holder] and holder:IsVisible(), path)
            assert(trace.hides > 0 and trace.shows > 0, "missing Breath threshold Hide/Show on return")
            trace.checked = true
        end
        assert(holder and holder.needsLine:IsVisible(), path)
        return holder.needsLine
    end
    local function CheckHint(id, field, depends)
        local prefix = "general.castbarTimers." .. id .. "."
        local _, target = Locate(prefix .. depends)
        local link = Hint(prefix .. field)
        local goal = assert(link.goal, prefix .. field)
        assert(goal.part == "timer:" .. id and goal.key == target.key, prefix .. field .. " links to " .. goal.part)
        assert(link.caption:GetText():find("(" .. M.Tr(bars.Labels[id]) .. ")", 1, true), link.caption:GetText())
    end
    for _, id in ipairs(ids) do
        for _, field in ipairs({ "label", "time" }) do
            CheckHint(id, field .. "X", field .. "Position")
            CheckHint(id, field .. "Y", field .. "Position")
        end
        assert(bars.Get(id, "lowWarning") == false and bars.Get(id, "ownSize") == false)
        CheckHint(id, "warningPercent", "lowWarning")
        CheckHint(id, "width", "ownSize")
        CheckHint(id, "height", "ownSize")
    end
    local _, target = Locate("general.castbarTimers.feign.timePosition")
    World.FireScript(Hint("general.castbarTimers.feign.timeX"), "OnClick", "LeftButton")
    mw:RunTimers()
    local dropdown = assert(editor.unitEditorWidgets[target.key], "Feign Death time position")
    assert(editor.inspectedKey == "timer:feign" and dropdown:IsVisible(), "Feign Death time position")
    dropdown:SetValue("LEFT")
    dropdown._msuf2OnValueChanged("LEFT")
    mw:RunTimers()
    assert(bars.Get("feign", "timePosition") == "LEFT" and bars.Get("breath", "timePosition") == "")
end

CheckCastbar(mw)
CheckCastbar(revisit.world, revisit)
assert(revisit.checked, "did not revisit the cached Breath threshold")
revisit = nil

-- A button names what it will do. "Reset %s" alone is the report that it was done.
do
    local function Reset(unit, status)
        return (Rows.Show(mw, unit, function(row) return row.status == status and (row.control or ""):find("selected.reset", 1, true) end))
    end
    for status, want in pairs({ leader = "Anführer-Symbol zurücksetzen", assist = "Assistentensymbol zurücksetzen" }) do
        local got = Reset("player", status):GetText()
        assert(got == want, status .. " reset reads " .. tostring(got))
    end
    assert(M.Format("Reset %s", "X") == "X zurückgesetzt", "the report changed")
    assert(M.Tr("Elite / rare") == M.Tr("Elite / Rare") and M.Tr("Elite / rare") ~= "Elite / rare", "English Elite / rare heading")
    if client == "Forever" then
        assert(mw:OpenNativePage("swingtimers") ~= false)
        mw:RunTimers()
        local swing = M.cache.swingtimers.editorUI
        assert(swing.mod.adapter.HeaderSecondaryAction("main", swing).label == "Waffenhand zurücksetzen", "main hand reset")
    end
end
-- The list title separates its parts like every other path.
do
    local owner = Rows.Open(mw, "player")
    assert(M.AuraLists.Open("player", "Buffs", "buff"))
    mw:RunTimers()
    local title = owner.auraListTool.title:GetText()
    assert(title:find(" \226\128\186 ", 1, true) and not title:find("\195\162", 1, true), "aura list title: " .. title)
    M.AuraLists.Hide(owner)
end
-- The Global Font list finds a name in any letter case.
do
    assert(mw:OpenNativePage("opt_fonts") ~= false)
    mw:RunTimers()
    local list = M.cache.opt_fonts.fontList
    local function Found(text)
        list.search:SetText(text)
        World.FireScript(list.search, "OnTextChanged", true)
        return #list.visible
    end
    local count = Found("menüschrift")
    assert(count > 0 and Found("MENÜSCHRIFT") == count, "capital letters hide the menu font")
    Found("")
end
-- Texts of the locked Blizzard castbar and of a missing font.
for _, text in ipairs({ "The locked Blizzard castbar needs the Blizzard player frame. Type /reload or unlock the castbar in Blizzard Edit Mode.",
    "Unavailable font: %s" }) do
    assert(M.Tr(text) ~= text, "untranslated: " .. text)
end
if client == "Mainline" then
    local switch = Rows.Show(mw, "player", function(row) return row.label == "Force Blizzard frame on" end)
    local lines, native = {}, mw.env.GameTooltip
    local function Keep(_, text) lines[#lines + 1] = tostring(text) end
    mw.env.GameTooltip = setmetatable({ SetText = Keep, AddLine = Keep }, { __index = function(_, key)
        return native[key] or function() end
    end })
    World.FireScript(switch, "OnEnter")
    World.FireScript(switch, "OnLeave")
    mw.env.GameTooltip = native
    local tip = table.concat(lines, " ")
    assert(tip:find("Spielerframe", 1, true) and not tip:find("castbar", 1, true), "English castbar hint: " .. tip)
end
-- The whitelist describes the current display mode, even when a spell, an item and an oil are bound.
do
    local auras = mw.core.MSUF_Auras3
    local db, model = auras.EnsureDB(), auras.MenuModel
    db.enabled, db.showPlayer = true, true
    local item = assert(model.CustomContainer("player", 1, true))
    item.enabled, item.reminderEnchantMainHand = true, true
    mw.env.IsPlayerSpell = function(id) return id == 1459 end
    assert(model.AddCustomContainerSpell("player", 1, "1459"))
    assert(model.AddCustomContainerSpell("player", 1, "371339 item:191318"))
    assert(model.SetCustomContainerReminderEnchantItem("player", 1, "171285"))
    local editor = Rows.Open(mw, "player")
    local function Check(fixed, clicks, spell, consumable, oil)
        item.placed.reminderEnabled, item.placed.reminderClickCast = fixed, clicks
        M.UnitEditorAuraRows.Invalidate()
        assert(M.AuraLists.Open("player", "Custom container 1", "custom1"))
        mw:RunTimers()
        local entry = assert(editor.auraListEntry)
        assert(entry.wrapper:IsShown() and editor.auraListTool.frame:IsShown())
        local shown = {}
        for _, frame in ipairs(mw.world.widgets.frames) do
            local parent = frame
            while parent and parent ~= entry.wrapper and parent:IsShown() do parent = parent:GetParent() end
            if parent == entry.wrapper then
                for _, region in ipairs(frame.regions or {}) do
                    if region:IsShown() then shown[region:GetText() or ""] = true end
                end
            end
        end
        assert(shown[M.Format("Spell ID %s", "1459") .. " - " .. spell], "wrong whitelist spell hint: " .. spell)
        assert(shown[M.Format("Spell ID %s", "371339") .. " - " .. consumable], "wrong whitelist item hint: " .. consumable)
        if oil then assert(shown[oil], "wrong weapon enchant hint: " .. oil) end
        M.AuraLists.Hide(editor)
    end
    if mw.core.Client.IsClassic then
        local unavailable = M.Tr("Reminder clicks are unavailable on Classic")
        Check(true, true, unavailable, unavailable)
    else
        local off, active = "Klick-Wirken: Aus", "Nur aktive Auren"
        Check(true, false, off, off, "item:171285 - " .. off)
        Check(true, true, M.Tr("Click casts this"), M.Tr("Click uses this item"), M.Format("Click uses %s.", "item:171285"))
        Check(false, true, active, active, M.Tr("Needs Display set to Fixed slots in Setup · enchants have no aura to show otherwise."))
    end
end

-- Editing lists only available colors, even when opened from a sibling swatch.
do
    assert(mw:Select("opt_colors"))
    M.ColorsSetPainterCategory("unit")
    mw:RunTimers()
    local function Section(key)
        local body = assert(M.cache.opt_colors.sections[key])
        W.EnsureSectionContent(body)
        body._msuf2CollapsibleEntry.SetOpenImmediate(true)
        mw:RunTimers()
    end
    local function Widget(path)
        local id = M.ControlMeta("opt_colors", "advanced", path).controlId
        return assert(M.RuntimeControlCatalog.Get(id).widget, id)
    end
    local function Click(button)
        button:Click("LeftButton")
        mw:RunTimers()
    end
    local function Listed(source, target)
        Click(source)
        assert(panel:IsShown() and panel.owner == source)
        Click(panel.selector)
        local values = assert(panel._ownerDropdownValues)
        panel:SetContextListShown(false)
        for _, item in ipairs(values) do
            if item.value == target then return not item.disabled end
        end
        return false
    end
    local function Paint(owner, r)
        panel:SetOwner(owner)
        assert(panel.owner == owner and panel.selector.label:GetText() == M.Tr(owner._msuf2ColorLabel))
        World.FireScript(panel.colorSelect, "OnColorSelect", r, 0.25, 0.5)
        Click(panel.done)
    end
    Section("colors_gameplay")
    local sync = Widget("gameplay.combat_state_color_sync")
    local timer, enter = Widget("table.combatTimerColor"), Widget("gameplay.combat_enter_color")
    local leave = Widget("table.combatStateLeaveColor")
    local gp = mw.env.MSUF_DB.gameplay
    Click(sync)
    assert(gp.combatStateColorSync and not leave:IsEnabled())
    assert(not Listed(timer, leave), "Editing offers Combat Leave while Sync is on")
    panel:SetOwner(leave)
    assert(panel.owner == timer, "a stale choice selected locked Leave")
    Paint(enter, 0.125)
    assert(gp.combatStateEnterColor[1] == 0.125 and gp.combatStateLeaveColor[1] == 0.125)
    Click(sync)
    assert(leave:IsEnabled() and Listed(timer, leave), "unlock did not restore Leave")
    panel:SetOwner(leave)
    W.SetControlEnabled(leave, false)
    panel:Apply(0.75, 0.25, 0.5)
    assert(gp.combatStateLeaveColor[1] == 0.125, "picker wrote after the gate closed")
    W.SetControlEnabled(leave, true)
    Paint(leave, 0.75)
    assert(gp.combatStateLeaveColor[1] == 0.75 and gp.combatStateEnterColor[1] == 0.125)
    Section("colors_font")
    local custom = Widget("font.name_custom.color")
    local default = M.cache.opt_colors.sections.colors_font.textModes.default
    assert(not custom:IsEnabled() and Listed(default, custom), "lost the custom name mode switch")
    Paint(custom, 0.125)
    assert(mw.env.MSUF_DB.general.nameColorMode == "CUSTOM" and mw.env.MSUF_DB.general.nameColorR == 0.125)
end

if client == "Forever" then
    local target = Rows.Open(mw, "focustarget", "Whole frame")
    target:RefreshSelection()
    mw:RunTimers()
    local box = assert(target.unitBox or target.previewBox)
    World.FireScript(box.zoomOneButton, "OnClick", "LeftButton")
    mw:RunTimers()
    local body = box._unitScene:Frame()
    assert(not box._unitSample.liveUnit and box._unitSample.name == "Marked Add", "expected fallback sample")
    assert(body.nameText:IsShown() and body.nameText:GetText() == M.Tr("Marked Add"), "wrong Focus Target name")
    assert(box.mock.hpText:IsShown() and (box.mock.hpText:GetText() or ""):find("%d"), "missing Focus Target health")
end

print("menu_locale_labels_smoke " .. client .. ": " .. checked .. " shared color labels")
