-- Read the painted health bar after native inspector edits on an upgraded profile.
local root, client = assert(arg[1]), assert(arg[2])
local corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local clientWorld = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local menuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local fixture = client == "Forever" and "sv_forever_beta_rev17" or "sv_retail_rev16_17"
local character = client == "Forever" and "Char01-Realm01" or "Char16-Realm03"
local world = corpus.NewWorld(root, client, character)
corpus.Login(world, corpus.LoadSavedVariablesFixture(root, "tools/fixtures/profiles/sv/" .. fixture .. ".lua"))
local gameType = world.client.isForever and "camelot" or nil
local paths = clientWorld.Graph(root, clientWorld.OptionsTOC(world.client.tocSuffix or client), "enUS", gameType)
world:LoadGraph("MidnightSimpleUnitFrames_Options", paths, world.options)
local menu = menuWorld.Open(root, client, { world = world, clientScriptBindings = true, nativeButtonLifecycle = true })
local M, db = menu.M, menu.env.MSUF_DB
local ui = assert(M.EditorPilot.Open("player", "Health"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()

-- A disabled frame retains its stored mode when people only browse its settings.
assert(ui:SetScope("targettarget"))
local whole = assert(M.EditorShellPanels.List.ShowPart(ui, ui.partByKey["Whole frame"]))
if M.UnitPage.FrameEnabled("targettarget") then whole.presence:Click("LeftButton") end
assert(not M.UnitPage.FrameEnabled("targettarget"))
local previous = world.core.ProfileFields.CopySnapshot(db.targettarget)
assert(ui:SelectPart("Health", true, nil, "basics"))
menu:RunTimers()
local disabled = assert(ui.unitEditorWidgets["menu2.uf_targettarget.unit.basics.health_color_mode"])
assert(disabled:IsVisible() and not disabled:IsEnabled())
disabled._msuf2CommandAction.set("CLASS")
assert(world.core.ProfileFields.Equal(previous, db.targettarget), "disabled Target of Target lost its stored settings")

local function Select(scope)
    ui = assert(M.EditorPilot.Open(scope))
    if ui.body:GetWidth() < 1250 then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
    end
    menu:RunTimers()
    if scope ~= "all frames" and not M.UnitPage.FrameEnabled(scope) then
        local whole = ui.partByKey["Whole frame"]
        local row = assert(M.EditorShellPanels.List.ShowPart(ui, whole))
        row.presence:Click("LeftButton")
        assert(M.UnitPage.FrameEnabled(scope))
    end
    assert(ui:SelectPart("Health", true, nil, "basics"))
    menu:RunTimers()
    local id = scope == "all frames" and "menu2.opt.colors.advanced.appearance.bar.mode"
        or "menu2.uf_" .. scope .. ".unit.basics.health_color_mode"
    local widget = assert(ui.unitEditorWidgets[id], scope .. " missing health color on Basics")
    assert(widget:IsVisible() and widget:IsEnabled() and not widget._msuf2EditorTool, id)
    return widget
end

local function CheckPaint(scope, mode)
    local scene = scope == "all frames" and ui.sharedSample.unit or ui.unitBox._unitScene
    local frame = scene:Frame()
    local bar = assert(frame.hpBar)
    assert(frame:IsVisible() and bar:IsVisible() and bar:GetStatusBarTexture():IsVisible(), scope .. " hidden fill")
    local preset = mode == "healthclassic" or mode == "classred"
    assert(frame.MSUFSpec.health.mode == (preset and "gradient" or mode), scope .. " " .. mode)
    assert(frame.MSUFSpec.health.gradientPreset == (preset and mode or nil), "stale health preset")
    local r, g, b = bar:GetStatusBarColor()
    local wantR, wantG, wantB
    if preset then
        local pct = bar:GetValue() / bar._msufMinMax
        local hr, hg, hb = 0, 1, 0
        if mode == "classred" then hr, hg, hb = world.core.UFBarTextCommon.ClassColorForToken(scene.sample.class) end
        if mode == "healthclassic" or hr > hg * 2 and hr > hb * 2 then
            wantR, wantG, wantB = 1, pct * 2, 0
            if pct > .5 then
                local t = 2 * pct - 1
                wantR, wantG, wantB = 1 + (hr - 1) * t, 1 + (hg - 1) * t, hb * t
            end
        else
            wantR, wantG, wantB = 1 + (hr - 1) * pct, hg * pct, hb * pct
        end
    elseif mode == "class" then
        assert(scene.sample.player, scope .. " must have a player-class sample")
        wantR, wantG, wantB = world.core.UFBarTextCommon.ClassColorForToken(scene.sample.class)
    elseif mode == "dark" then
        local color = {}
        world.core.UF.Config.ResolveDarkColor(db.general, color)
        wantR, wantG, wantB = color.r, color.g, color.b
    else
        wantR, wantG, wantB = db.general.unifiedBarR or .1, db.general.unifiedBarG or .6, db.general.unifiedBarB or .9
    end
    assert(wantR and math.abs(r - wantR) + math.abs(g - wantG) + math.abs(b - wantB) < .001,
        ("%s %s painted %.3f %.3f %.3f, expected %s %s %s"):format(scope, mode, r, g, b, tostring(wantR), tostring(wantG), tostring(wantB)))
end

local function PickDropdown(widget, value)
    -- The health bar home paints the mode as picture tiles (EditorTiles' choice face): the same values, one button each.
    if widget._msuf2TileFace then
        if value == "GLOBAL" then
            -- The value that follows All frames has no tile: the group's All frames button takes it back (FrameDefaultsOwn.Back).
            local group = widget
            while group and not group.ownBack do group = group:GetParent() end
            assert(group and group.ownBack:IsVisible(), "no All frames button on the color tiles")
            group.ownBack:Click("LeftButton")
            menu:RunTimers()
            return
        end
        for _, tile in ipairs(widget.buttons) do
            if tostring(tile._msuf2Value):lower() == value:lower() then
                assert(tile:IsVisible() and tile:IsEnabled(), "hidden tile " .. value)
                tile:Click("LeftButton")
                menu:RunTimers()
                return
            end
        end
        error("missing color tile " .. value)
    end
    local function FindRow(parent, depth)
        for _, child in ipairs({ parent:GetChildren() }) do
            if child._msuf2Item and child._msuf2Index and child:IsVisible()
                and tostring(child._msuf2Value):lower() == value:lower() then return child end
            if depth < 6 then
                local row = FindRow(child, depth + 1)
                if row then return row end
            end
        end
    end
    M.Widgets.CloseDropdown(true)
    widget:Click("LeftButton")
    local row = assert(FindRow(menu.env.UIParent, 0), "missing dropdown choice " .. value)
    row:Click("LeftButton")
    menu:RunTimers()
end

local function ChooseUnit(scope, value)
    local widget = Select(scope)
    PickDropdown(widget, value)
    if value == "GLOBAL" then assert(db[scope].healthColorMode == nil)
    else assert(db[scope].healthColorMode == value:lower()) end
    CheckPaint(scope, value == "GLOBAL" and db.general.barMode or value:lower())
end

local function ChooseShared(value)
    local widget = Select("all frames")
    local face = widget._msuf2DropdownFace
    if face and face:IsVisible() then
        assert(face:IsEnabled())
        PickDropdown(face, value)
        assert(db.general.barMode == value)
        CheckPaint("all frames", value)
        return
    end
    for _, button in ipairs(widget.buttons) do
        if button._msuf2Value == value then
            assert(button:IsVisible() and button:IsEnabled())
            button:Click("LeftButton")
            menu:RunTimers()
            assert(db.general.barMode == value)
            CheckPaint("all frames", value)
            return
        end
    end
    error("missing shared color mode " .. value)
end

local savedStop = db.general.healthGradientHighR
db.general.healthGradientHighR = .414
ChooseShared("healthclassic")
Select("player")
CheckPaint("player", "healthclassic")
ChooseUnit("player", "CLASSRED")
ChooseShared("classred")
ChooseUnit("player", "HEALTHCLASSIC")
assert(db.general.healthGradientHighR == .414, "preset changed custom colors")
db.general.healthGradientHighR = savedStop
ChooseUnit("player", "DARK")
ChooseUnit("target", "DARK")
ChooseUnit("targettarget", "CLASS")
-- Focus names the global mode itself: it shows it, so it follows the next pick. Its sample is no player, which the
-- classred paint check above does not model, so only the saved pick is checked here.
PickDropdown(Select("focus"), "CLASSRED")
assert(db.focus.healthColorMode == "classred" and db.general.barMode == "classred")
ChooseShared("unified")
-- A global pick keeps each frame's own mode (owner 2026-12-18, replacing the 2026-12-08 clear); a frame that showed the old
-- mode follows the new one.
assert(db.player.healthColorMode == "dark" and db.target.healthColorMode == "dark" and db.targettarget.healthColorMode == "class",
    "the global pick cleared a frame's own mode")
assert(db.focus.healthColorMode == nil, "Focus showed the old global mode but did not follow the pick")
for _, paint in ipairs({ { "player", "dark" }, { "target", "dark" }, { "targettarget", "class" }, { "focus", "unified" } }) do
    Select(paint[1])
    CheckPaint(paint[1], paint[2])
end
ChooseUnit("target", "GLOBAL")
ChooseShared("dark")
Select("target")
CheckPaint("target", "dark")
ChooseUnit("target", "UNIFIED")
Select("all frames")
CheckPaint("all frames", "dark")
-- Target of Target's own Class Colors survive both picks.
Select("targettarget")
CheckPaint("targettarget", "class")
-- Picking an effect plays the native loss and heal on the selected frame.
Select("player")
local effect
for _, setting in ipairs(ui.partByKey.Health.settings) do
    if setting.savedKey == "player.healthLossStyle" then effect = setting break end
end
assert(effect and ui:Reveal("player", "Health", effect))
local dropdown = assert(ui.unitEditorWidgets[effect.key])
local scene = assert(ui.unitBox._unitScene)
menuWorld.FireVisibilityScripts(ui.unitBox)
menuWorld.FireVisibilityScripts(scene:Frame())
assert(scene:Frame().hpBar:IsVisible() and world.core.UFPreview.active == ui.unitBox)
local steps, step = {}, scene.StepHealth
local emberR, emberG, emberB
function scene:StepHealth(fraction)
    local painted = step(self, fraction)
    if painted then
        steps[#steps + 1] = fraction
        local trail = self:Frame().healthLossTrail
        if fraction == .45 and trail and trail:IsVisible() then
            emberR, emberG, emberB = trail:GetStatusBarColor()
        end
    end
    return painted
end
-- The widget harness normally drains its timers in insertion order. Hold the
-- demo callbacks while the options apply and the first scene paint settle.
local function DeferredPick(widget)
    local timer, pending = M.MenuTimer, {}
    local after = timer.After
    timer.After = function(delay, callback)
        if debug.getinfo(callback, "S").source:find("MSUF_Menu2_Tools_UnitSectionShared.lua", 1, true) then
            pending[#pending + 1] = callback
        else
            return after(delay, callback)
        end
    end
    PickDropdown(widget, "ember")
    timer.After = after
    assert(#pending == 3, "missing loss, heal, or final sample restore")
    return pending
end
for _, run in ipairs(DeferredPick(dropdown)) do run() end
assert(db.player.healthLossStyle == "ember")
assert(#steps == 2 and steps[1] == .45 and steps[2] == .85, "inspector pick did not play the native health-change preview")
assert(emberR == (db.general.healthFxEmberColorR or 1) and emberG == (db.general.healthFxEmberColorG or .55)
    and emberB == (db.general.healthFxEmberColorB or .08), "visible damage trail used the wrong Ember color")
CheckPaint("player", "dark")
Select("target")
local target = assert(ui.unitBox._unitScene)
local targetSteps, targetStep = 0, target.StepHealth
function target:StepHealth(...)
    targetSteps = targetSteps + 1
    return targetStep(self, ...)
end
dropdown._msuf2OnOptionSelected("ember")
menu:RunTimers()
assert(#steps == 2 and targetSteps == 0, "a hidden Player control replayed its effect after changing scope")
for _, nextScope in ipairs({ "target", "all frames" }) do
    for _, returnToPlayer in ipairs({ false, true }) do
        Select("player")
        assert(ui:Reveal("player", "Health", effect))
        local pending = DeferredPick(assert(ui.unitEditorWidgets[effect.key]))
        Select(nextScope)
        if returnToPlayer then Select("player") end
        local snap, original = 0, scene.RefreshData
        function scene:RefreshData(...)
            snap = snap + 1
            return original(self, ...)
        end
        for _, run in ipairs(pending) do run() end
        scene.RefreshData = original
        assert(#steps == 2 and targetSteps == 0 and snap == 0, "stale demo ran after leaving Player for " .. nextScope)
    end
end
-- The Health shortcut uses the native palette; its shared Ember swatch paints
-- the next local Player hit while the Player's fill stays Dark.
Select("player")
local paletteButton
-- A home shows its parts' actions in a strip at the top of the settings column; the parts list keeps them under the title.
local function ActionButtons()
    local strips = { { box = { buttons = ui.actionButtons or {} } } }
    for key, strip in pairs(ui.homes and ui.currentRows.widgets or {}) do
        if type(key) == "string" and key:find("^actions:") then strips[#strips + 1] = strip end
    end
    local out = {}
    for _, strip in ipairs(strips) do
        for _, button in ipairs(strip.box.buttons) do out[#out + 1] = button end
    end
    return out
end
for _, button in ipairs(ActionButtons()) do
    if button:IsVisible() and button.action.label == "Shared health colors" then paletteButton = button end
end
-- A home has no text button for colors (Widgets_ContextColors' rule): a Dark frame's Color section keeps the shared palette's
-- route to the dark tone as a quiet link, which opens that palette in All frames as the button did.
local route = ui.homes and ui.currentRows.widgets["route:Health"]
if route and route:IsVisible() then paletteButton = route end
local picker, ember = M.Widgets.OpenColorContextPicker
M.Widgets.OpenColorContextPicker = function(_, owners)
    for _, owner in ipairs(owners) do
        if owner._msuf2ColorLabel:lower():find("ember", 1, true) then ember = owner end
    end
end
assert(paletteButton):Click("LeftButton")
M.Widgets.OpenColorContextPicker = picker
ui = assert(M.cache.frame_defaults and M.cache.frame_defaults.editorUI)
assert(ui.scope == "all frames" and ember, "shared palette lost the selected unit's Ember swatch")
ember._msuf2OnColorChanged(.27, .61, .83)
menu:RunTimers()
assert(db.general.healthFxEmberColorR == .27 and db.general.healthFxEmberColorG == .61 and db.general.healthFxEmberColorB == .83)
Select("player")
assert(ui:Reveal("player", "Health", effect))
for _, run in ipairs(DeferredPick(assert(ui.unitEditorWidgets[effect.key]))) do run() end
assert(emberR == .27 and emberG == .61 and emberB == .83, "the native shared color pick did not reach the visible Ember trail")
CheckPaint("player", "dark")
-- An upgraded profile may color its text independently of the visible bars.
db.player.fontOverride, db.player.nameColorMode, db.player.colorHealthTextByHealth = true, "CUSTOM", "HEALTH"
db.player.nameColorR, db.player.nameColorG, db.player.nameColorB = .31, .27, .66
local otherName = db.target.nameColorR
assert(ui:SelectPart("Whole frame", true, nil, "basics"))
local original, textColors = M.Widgets.OpenContextColors, {}
M.Widgets.OpenContextColors = function(_, _, targets)
    for _, target in ipairs(targets) do textColors[target._msuf2ContextColorId or target.label] = target end
end
local headerPalette = ui.headerPalette
for _, button in ipairs(ui.homes and ui.homeDotButtons or {}) do
    if button:IsVisible() and button.dots.part.key == "Whole frame" then headerPalette = button end
end
menuWorld.FireScript(headerPalette, "OnClick", "LeftButton")
M.Widgets.OpenContextColors = original
for _, id in ipairs({ "health.gradient.low", "health.gradient.mid", "health.gradient.high" }) do assert(textColors[id], id) end
local name = assert(textColors["Custom name color"])
local saved = name.captureState()
name.setRGB(.62, .54, .12)
assert(db.player.nameColorR == .62 and db.target.nameColorR == otherName)
name.restoreState(saved)
assert(db.player.nameColorR == .31 and db.player.nameColorG == .27 and db.player.nameColorMode == "CUSTOM")
Select("target")
local texture = assert(ui.unitEditorWidgets["menu2.uf_target.unit.basics.health_texture"])
PickDropdown(texture, "RaidHP")
local sample = ui.unitBox._unitScene:Frame()
local expected = world.core.Media.ResolveStatusbarTextureKey("RaidHP")
assert(sample.MSUFSpec.health.texture == expected and sample.hpBar._msufTexture == expected, "the preview did not repaint its health texture")
PickDropdown(texture, "")
assert(db.target.healthBarTexture == nil and sample.hpBar._msufTexture == sample.MSUFSpec.texture)
local originalTexture, textureItems = db.general.barTexture, M.StatusBarTextureItems
db.general.barTexture = "Flat"
M.StatusBarTextureItems = function() error("displaying the default rebuilt the full texture picker") end
texture:SetValue("")
-- A texture that follows All frames names it (FrameDefaultsOwn plain values).
assert(texture._msuf2Label:GetText() == "Flat")
M.StatusBarTextureItems, db.general.barTexture = textureItems, originalTexture
print("PASS " .. client .. " " .. fixture .. ": painted health colors and texture follow frame defaults and individual overrides")
