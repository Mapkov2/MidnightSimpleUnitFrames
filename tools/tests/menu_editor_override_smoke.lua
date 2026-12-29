local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})

local M, db = mw.M, mw.env.MSUF_DB
assert(M.UnitEditorOverrides, "missing registered override adapter")
local ui = assert(M.EditorPilot.Open("target"))
mw:RunTimers()
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()

-- R3 U3: a frame opens on its Health part, in the Health bar home: the settings column is titled with the home.
assert(ui.inspectedKey == "Health" and ui.homeKey == "Health bar" and ui.partTitle:GetText() == "Health bar",
    "Target did not open on its Health part")
local function CheckUnitHeader(scope)
    local expected = {}
    for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
        if M.SupportsFrameScope(unit) and M.editorSources["uf_" .. unit] then expected[#expected + 1] = unit end
    end
    -- The first tab is All frames (the looks page, LooksPage.Tabs); then only real unit scopes (no Frame Defaults tab).
    local looks = ui.selector.values[1]
    assert(looks.page == "looks_units" and looks.text == "All frames", "Unitframes bar lost its All frames tab")
    assert(#expected + 1 == #ui.selector.values, "Unitframes bar must list only real unit scopes (no Frame Defaults tab)")
    for i, unit in ipairs(expected) do assert(ui.selector.values[i + 1].value == unit) end
    assert(ui.headerAction:IsShown() and ui.headerAction:GetParent() == ui.head)
    -- The list is the frame's homes, flat, Whole frame first: no pinned row and no groups.
    assert(not (ui.pinned and ui.pinned:IsShown()) and ui.listEntries[1].home == ui.homes.byKey["Whole frame"])
    for _, hit in ipairs(ui.listEntries) do assert(not hit.heading, "unexpected accordion in the homes list: " .. tostring(hit.heading)) end
    assert(ui.columns.inspectorX > 0 and ui.columns.previewX > ui.columns.inspectorX)
end
CheckUnitHeader("target")
do
    local tabs = ui.selector.values
    -- TBC has Arena but no Boss frames: Arena is a plain last tab there, and its click opens it.
    if tabs[#tabs].value == "arena" and not mw.core.Client.SupportsUnit("boss1") then
        assert(tabs[#tabs - 1].value ~= "boss" and tabs[#tabs].text == "Arena", "Arena lost its own tab without Boss frames")
        World.FireScript(ui.selector.buttons[#tabs], "OnClick", "LeftButton")
        mw:RunTimers()
        assert(ui.scope == "arena", "the Arena tab did not open Arena")
        assert(ui:SetScope("target"))
        mw:RunTimers()
    elseif tabs[#tabs].value == "arena" then
        local open, selectScope = M.Widgets.OpenDropdown
        M.Widgets.OpenDropdown = function(_, choices, selected, pick)
            assert(choices[1].value == "boss" and choices[2].value == "arena" and selected == "target")
            selectScope = pick
        end
        World.FireScript(ui.selector.buttons[#tabs], "OnClick", "LeftButton")
        M.Widgets.OpenDropdown = open
        assert(selectScope, "the menu beside Boss lost Arena")("arena")
        mw:RunTimers()
        assert(ui.scope == "arena", "the overflow did not open Arena")
        assert(ui:SetScope("target"))
        mw:RunTimers()
    end
end
World.FireScript(ui.headerAction, "OnClick", "LeftButton")
assert(ui.copyPopup, "header button did not open the native copy popup")
local copyPopup = assert(ui.copyPopup.GetPopup())
assert(copyPopup:IsVisible())
-- Frame Defaults is now a dedicated top-level page under FRAMES with its own subtitle and Reset all own values action.
assert(not ui:SetScope("all frames"), "Unitframes editor should not accept Frame Defaults as an inline tab")
local defaultsUI = assert(M.EditorPilot.Open("all frames"))
defaultsUI.body:SetSize(1250, 540)
defaultsUI.inspectorPanel:SetSize(380, 470)
defaultsUI:Layout()
mw:RunTimers()
World.FireScript(ui.body, "OnHide")
assert(not copyPopup:IsShown(), "Target copy popup remained interactive after switching to Frame Defaults")
assert(M.activeKey == "frame_defaults" and defaultsUI.scope == "all frames")
assert(defaultsUI.headerSubtitle and defaultsUI.headerSubtitle:GetText() == M.Tr("Unit Frames and Group Frames"))
assert(defaultsUI.headerAction and defaultsUI.headerAction:IsShown() and defaultsUI.headerAction._msuf2Label:GetText() == M.Tr("Reset bars and fonts"))
do
    local old, request = db.general._fontScopeKey, M.RequestGeneralDomains
    local applied
    M.RequestGeneralDomains = function(reason, options, ...)
        if reason == "MSUF2_FONT_RESET_OVERRIDES" then applied = options.fontScope end
        return request(reason, options, ...)
    end
    for _, scope in ipairs({ "target", "gf_party", "shared" }) do
        db.general._fontScopeKey, applied = scope, nil
        M.GlobalFontsParts.ResetFontOverrides(defaultsUI.ctx, M.GlobalPage.SCOPE_VALUES)
        assert(applied == "shared", "reset missed a frame with Fonts on " .. scope)
    end
    db.general._fontScopeKey, M.RequestGeneralDomains = old, request
end
-- All frames opens on its first step (AF-B1); the title names the step, as a frame's home title names the home.
assert(defaultsUI.inspectedKey == "Health" and defaultsUI.homeKey == "Bar color" and defaultsUI.partTitle:GetText() == M.Tr("Bar color"))
assert(M.EditorPilot.Open("target") == ui and ui.inspectedKey == "Health")
do
    db.target.healthColorMode = "DARK"
    db.gf_party.gfBarMode, db.gf_party.barBgColorMode, db.gf_party.barBgColorOverride = "gradient", "custom", true
    M.SyncExternalHistoryState()
    defaultsUI:RefreshSelection()
    assert(defaultsUI.headerAction:IsEnabled(), "Reset bars and fonts was disabled with only own bar color modes left")
    M.RunWithHistory("Reset bars and fonts", "framedefaults:reset-all-overrides", function()
        M.GlobalBarsParts.ResetScopeOverrides(defaultsUI.ctx)
    end)
    assert(db.target.healthColorMode == nil, "Reset bars and fonts kept a unit health color mode")
    assert(db.gf_party.gfBarMode == nil and db.gf_party.barBgColorMode == nil and db.gf_party.barBgColorOverride == nil,
        "Reset bars and fonts kept a group bar mode or background override")
    assert(M.Undo(), "own bar mode reset did not create an undo step")
    assert(db.target.healthColorMode == "DARK" and db.gf_party.gfBarMode == "gradient"
        and db.gf_party.barBgColorMode == "custom" and db.gf_party.barBgColorOverride == true,
        "Undo did not restore the own unit and group bar color modes")
    db.target.healthColorMode = nil
    db.gf_party.gfBarMode, db.gf_party.barBgColorMode, db.gf_party.barBgColorOverride = nil, nil, nil
end

local function FindOn(editor, id)
    for _, part in ipairs(editor.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.control == id then return part, setting end
        end
    end
    error("unmapped control " .. id)
end
local function Find(id) return FindOn(ui, id) end
local function RevealOn(editor, id)
    local part, setting = FindOn(editor, id)
    assert(editor:Reveal(editor.scope, part.key, setting))
    mw:RunTimers()
    local widget = assert(editor.unitEditorWidgets[setting.key], "missing visible widget for " .. id)
    assert(widget:IsVisible() and not widget._msuf2EditorTool, id)
    return widget, setting
end
local function Reveal(id) return RevealOn(ui, id) end
-- A row's frame: its own in the column, or the one inside the tile group that paints its section (UnitEditorHomes' styled sections).
local function RowFrame(editor, record)
    local cache = editor.currentRows
    if cache.widgets[record.key] then return cache.widgets[record.key] end
    -- A color's thin row for its All frames link (UnitEditorHomes' OwnColorRow).
    if cache.widgets["own:" .. record.key] then return cache.widgets["own:" .. record.key] end
    for _, holder in pairs(cache.widgets) do
        for _, entry in ipairs(holder and holder.entries or {}) do
            if entry.setting == record then return entry.frame end
        end
    end
end

-- Per-field text overrides on Unitframes: no greyed-out master switch gate; editing one field sets fontStyle[field]
-- and surfaces Use Frame Defaults / Copy to… / Set as Frame Default right below the row.
db.target.fontOverride, db.target.fontStyle, db.target.fontTextAlpha, db.general.fontTextAlpha = false, nil, 0.70, 0.85
local opacityWidget, opacityRec = Reveal("menu2.opt.fonts.global.text.style.opacity")
assert(not opacityRec.ownerFlag and opacityRec.fontField == "fontTextAlpha" and opacityWidget:IsEnabled(),
    "text opacity must be directly editable without a master switch")
assert(math.abs(opacityWidget._msuf2CommandAction.get() - 0.85) < 1e-6, "inherited text opacity must read Frame Defaults")
local legacyFont, legacyFontRec = Find("menu2.opt.fonts.global.scope.override.enabled")
assert(not legacyFontRec.basics and not legacyFontRec.overrideSwitch and legacyFontRec.label == "Use saved text style")
-- A row locked behind the master switch names it as its Full list row reads.
assert(M.UnitEditorOverrides.Locked({ page = "opt_fonts" }) == M.Format("Set in All frames. Turn on \"%s\" to change it here.",
    M.Tr("Use saved text style")), "the locked text row names a switch the player does not see")
opacityWidget, opacityRec = Reveal("menu2.opt.fonts.global.text.style.opacity")
local methods = mw.world.widgets.Methods
local unbounded = methods.GetUnboundedStringWidth
local widths = { ["Use All frames"] = 86, ["Copy to…"] = 87, ["Set in All frames"] = 173 }
methods.GetUnboundedStringWidth = function(label)
    return widths[label:GetText()] or (unbounded and unbounded(label)) or label:GetStringWidth()
end
opacityWidget._msuf2CommandAction.set(0.70)
mw:RunTimers()
assert(db.target.fontStyle and db.target.fontStyle.fontTextAlpha == true and math.abs(db.target.fontTextAlpha - 0.70) < 1e-6
    and db.target.fontOverride == false, "per-field text write must own fontStyle without flipping fontOverride")
local textRow = assert(ui.currentRows.widgets[opacityRec.key])
-- The unit editor's homes show one All frames link (a click: Use Frame Defaults); its right-click shows Copy to… and Set as
-- Frame Default below it.
assert(textRow.styleDefault:IsVisible() and not textRow.styleCopy:IsShown() and not textRow.styleApplyAll:IsShown(),
    "customized text row must expose the All frames link alone")
World.FireScript(textRow.styleDefault, "OnClick", "RightButton")
mw:RunTimers()
methods.GetUnboundedStringWidth = unbounded
assert(textRow.styleDefault:IsVisible() and textRow.styleCopy:IsVisible() and textRow.styleApplyAll:IsVisible(),
    "the All frames link's right-click must expose Copy to… and Set in All frames")
assert(textRow.styleDefault._msuf2Label:GetText() == "Use All frames" and textRow.styleApplyAll._msuf2Label:GetText() == "Set in All frames",
    "the override bar does not read Use All frames / Set in All frames")
for _, btn in ipairs({ textRow.styleCopy, textRow.styleApplyAll }) do
    local caption = btn._msuf2Label:GetText()
    assert(btn:GetWidth() >= widths[caption] + 24 and btn:GetWidth() <= textRow:GetWidth(),
        caption .. " wraps inside a one-line button at width " .. btn:GetWidth())
end
-- The All frames button is its undo icon and caption, without a button's insets (UnitEditorOverrides.FitAllFramesButton).
local link = textRow.styleDefault
assert(link._msuf2Label:IsShown() and link:GetWidth() >= link._msuf2IconWidth + link._msuf2Label:GetStringWidth()
    and link:GetWidth() <= textRow:GetWidth(), "All frames wraps or leaves the row at width " .. link:GetWidth())
local _, _, _, _, rowY = textRow.styleDefault:GetPoint()
local _, _, _, _, nextY = textRow.styleApplyAll:GetPoint()
assert(rowY - nextY >= textRow.styleDefault:GetHeight(), "long actions overlap instead of moving to another row")
-- Set as Frame Default promotes Target's 0.70 text opacity to Frame Defaults and clears Target's local override in 1 Undo step.
M.ClearHistory()
World.FireScript(textRow.styleApplyAll, "OnClick", "LeftButton")
mw:RunTimers()
assert(math.abs(db.general.fontTextAlpha - 0.70) < 1e-6 and not (db.target.fontStyle and db.target.fontStyle.fontTextAlpha),
    "Set as Frame Default did not promote fontTextAlpha to Frame Defaults")
assert(not textRow.styleDefault:IsShown(), "Set as Frame Default left local style actions visible")
assert(M.Undo())
mw:RunTimers()
assert(math.abs(db.general.fontTextAlpha - 0.85) < 1e-6 and db.target.fontStyle and db.target.fontStyle.fontTextAlpha == true,
    "Undo did not restore prior Frame Default and Target override")
-- Use Frame Defaults restores Target to follow Frame Defaults.
World.FireScript(ui.currentRows.widgets[opacityRec.key].styleDefault, "OnClick", "LeftButton")
mw:RunTimers()
assert(math.abs(opacityWidget._msuf2CommandAction.get() - 0.85) < 1e-6 and not ui.currentRows.widgets[opacityRec.key].styleDefault:IsShown())
-- Legacy fontOverride frame: returning one field to default keeps other saved values via explicit false in fontStyle.
db.target.fontStyle = nil
db.target.fontOverride, db.target.fontTextAlpha, db.target.fontBaselineOffset = true, 0.70, 3
opacityWidget, opacityRec = Reveal("menu2.opt.fonts.global.text.style.opacity")
ui:RefreshSelection()
assert(math.abs(opacityWidget._msuf2CommandAction.get() - 0.70) < 1e-6)
World.FireScript(ui.currentRows.widgets[opacityRec.key].styleDefault, "OnClick", "LeftButton")
mw:RunTimers()
assert(math.abs(opacityWidget._msuf2CommandAction.get() - 0.85) < 1e-6 and db.target.fontStyle.fontTextAlpha == false)
assert(mw.core.UF.FontScopedValue(db.target, db.general, "fontBaselineOffset", 0) == 3)
db.target.fontOverride, db.target.fontStyle = false, nil
-- A disabled legacy master must never revive dormant values when one bar setting changes.
db.target.hlOverride, db.target.healthGlossEnabled, db.general.healthGlossEnabled = false, true, false
local gloss, record = Reveal("menu2.opt.bars.global.gloss.health.enabled")
assert(not record.ownerFlag and record.barField == "healthGlossEnabled" and gloss:IsEnabled())
assert(gloss._msuf2CommandAction.get() == false)
gloss._msuf2CommandAction.set(true)
assert(db.target.barStyle.healthGlossEnabled and not db.target.hlOverride)
db.general.healthGlossEnabled = true
gloss._msuf2CommandAction.set(false)
assert(gloss._msuf2CommandAction.get() == false and db.target.barStyle.healthGlossEnabled)
local row = assert(ui.currentRows.widgets[record.key])
assert(row.styleDefault:IsVisible())
World.FireScript(row.styleDefault, "OnClick", "LeftButton")
assert(gloss._msuf2CommandAction.get() == true and not db.target.hlOverride and not row.styleDefault:IsShown())

-- On an existing custom frame, one explicit return to default keeps the other old settings.
db.target.barStyle = nil
db.target.hlOverride, db.target.healthGlossEnabled, db.target.healthGlossStrength = true, false, .65
gloss, record = Reveal("menu2.opt.bars.global.gloss.health.enabled")
ui:RefreshSelection()
assert(gloss._msuf2CommandAction.get() == false)
World.FireScript(ui.currentRows.widgets[record.key].styleDefault, "OnClick", "LeftButton")
local UF = mw.core.UF
assert(gloss._msuf2CommandAction.get() == true and db.target.barStyle.healthGlossEnabled == false)
assert(UF.ConfigScopedValue(db.target, db.general, "healthGlossStrength") == .65)
db.target.hlOverride = false

-- The texture dropdown, shared updates, one-value multi-copy, undo and following defaults again.
db.general.barTexture, db.target.healthBarTexture = "Blizzard", nil
local texture, texRecord = Reveal("menu2.uf_target.unit.basics.health_texture")
local binding = texture._msuf2CommandAction
db.target.healthBarTexture = ""
ui:RefreshSelection()
assert(not RowFrame(ui, texRecord).styleActionsShown, "inheritance exposed a custom texture copy action")
assert(texture:IsEnabled() and binding.get() == "" and texture.values()[1].text == "Same as All frames (Blizzard)")
binding.set("Flat")
mw:RunTimers()
local texRow = assert(RowFrame(ui, texRecord))
-- Copy to… stands behind the All frames link's right-click in the unit editor's homes.
local function ShowMore(row)
    if not row.styleCopy:IsShown() then World.FireScript(row.styleDefault, "OnClick", "RightButton") mw:RunTimers() end
end
ShowMore(texRow)
assert(db.target.healthBarTexture == "Flat" and db.target.hlOverride == false and texRow.styleCopy:IsVisible())
db.general.barTexture = "RaidHP"
db.bars.barOutlineThickness = 4
local spec = assert(UF.Config.CompileSpec("target", {}))
assert(spec.health.texture == mw.core.Media.ResolveStatusbarTextureKey("Flat"))
assert(spec.texture == mw.core.Media.ResolveStatusbarTextureKey("RaidHP"))
assert(spec.border.thickness == 4, "custom texture stopped following shared border")
local second = M.SupportsFrameScope("focus") and "focus" or "targettarget"
db.player.enabled, db[second].enabled, db.gf_party.enabled = true, true, true
db.player.healthBarTexture, db[second].healthBarTexture = "Skills", nil
db[second].healthGlossStrength = .32
local petOn = db.pet.enabled
db.pet.enabled = false
M.SyncExternalHistoryState()
do
    World.FireScript(texRow.styleCopy, "OnClick", "LeftButton")
    local picker = assert(ui.styleCopy.popup.GetPopup())
    World.FireScript(picker.from, "OnClick", "LeftButton")
    for i, category in ipairs(ui.styleCopy.categories) do
        if category.key == "player" then
            local check = picker._checks[i]
            assert(check.compare:GetText() == "Skills", "unselected source must show its own texture")
            World.FireScript(check, "OnClick", "LeftButton")
            assert(check.compare:GetText() == "Flat -> Skills", "Copy from must put the destination first")
        end
    end
    World.FireScript(picker._runBtn, "OnClick", "LeftButton")
    assert(db.target.healthBarTexture == "Skills" and db.player.healthBarTexture == "Skills", "Copy from did not take Player's texture")
    assert(M.Undo() and db.target.healthBarTexture == "Flat", "undo Copy from Player")
    local savedStyle, savedTexture = db.gf_party.barStyle, db.gf_party.barTexture
    db.gf_party.barTexture, db.gf_party.barStyle = "FlatDark", { barTexture = true }
    M.SyncExternalHistoryState()
    World.FireScript(texRow.styleCopy, "OnClick", "LeftButton")
    World.FireScript(picker.from, "OnClick", "LeftButton")
    for i, category in ipairs(ui.styleCopy.categories) do
        if category.key == "gf_party" then
            assert(picker._checks[i]:IsEnabled(), "Party owns barTexture")
            World.FireScript(picker._checks[i], "OnClick", "LeftButton")
        end
    end
    World.FireScript(picker.run, "OnClick", "LeftButton")
    assert(db.target.healthBarTexture == "FlatDark" and db.gf_party.barTexture == "FlatDark")
    assert(M.Undo() and db.target.healthBarTexture == "Flat")
    db.gf_party.barStyle, db.gf_party.barTexture = savedStyle, savedTexture
    M.SyncExternalHistoryState()
end
World.FireScript(texRow.styleCopy, "OnClick", "LeftButton")
local picker = assert(ui.styleCopy.popup.GetPopup())
assert(picker:IsVisible())
-- UX12 C8-29: a destination that cannot take the copy is listed greyed with its reason, not left out without a word.
local sawOff
for i, category in ipairs(ui.styleCopy.categories) do
    local check = picker._checks[i]
    if category.key == "target" then assert(check._msuf2AppliedEnabled == false or not check:IsEnabled()) end
    if category.key == "pet" then
        sawOff = M.Widgets.DisabledReasonText(check) == M.Tr("Frame is off")
        assert(sawOff, "an off frame is greyed in Copy to… without a reason: " .. tostring(M.Widgets.DisabledReasonText(check)))
    end
    if category.key == "player" or category.key == second or category.key == "gf_party" then
        assert(check:IsEnabled())
        check:SetChecked(true)
        World.FireScript(check, "OnClick", "LeftButton")
    end
end
assert(sawOff, "Copy to… does not list the Pet frame")
db.pet.enabled = petOn
World.FireScript(picker._runBtn, "OnClick", "LeftButton")
assert(not picker:IsShown() and db.player.healthBarTexture == "Flat" and db[second].healthBarTexture == "Flat")
assert(db.gf_party.barTexture == "Flat" and db.gf_party.barStyle and db.gf_party.barStyle.barTexture == true,
    "cross-scope Copy to… did not translate Target healthBarTexture to Party barTexture")
assert(db[second].healthGlossStrength == .32 and db.general.barTexture == "RaidHP")
assert(M.Undo())
assert(db.player.healthBarTexture == "Skills" and db[second].healthBarTexture == nil and db.target.healthBarTexture == "Flat")
assert(not (db.gf_party.barStyle and db.gf_party.barStyle.barTexture), "Undo did not revert cross-scope Party texture copy")
assert(M.Redo() and db.player.healthBarTexture == "Flat" and db[second].healthBarTexture == "Flat" and db.gf_party.barTexture == "Flat")
db.gf_party.barStyle, db.gf_party.barTexture = nil, nil
texture, texRecord = Reveal("menu2.uf_target.unit.basics.health_texture")
texture._msuf2CommandAction.set("")
assert(db.target.healthBarTexture == nil and UF.Config.CompileSpec("target", {}).health.texture == mw.core.Media.ResolveStatusbarTextureKey("RaidHP"))
assert(db.player.healthBarTexture == "Flat")

-- An unavailable imported media key falls back to the shared art while keeping the profile choice.
db.target.healthBarTexture = "Addon texture not installed"
assert(UF.Config.CompileSpec("target", {}).health.texture == spec.texture and db.target.healthBarTexture == "Addon texture not installed")
db.target.healthBarTexture = nil

-- Set in All frames must use the same texture as the group renderer, including on a Health and bars copy.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local gf, value = mw.core.GF, M.UnitEditorOverrides.FrameValue
    local resolve = mw.core.Media.ResolveStatusbarTextureKey
    local function PromoteTexture(label, case)
        local front = case.front
        local shared = front and "barTexture" or "barBackgroundTexture"
        local peer = front and "barBackgroundTexture" or "barTexture"
        local key = front and "healthBarTexture" or "healthBarBackgroundTexture"
        local art = front and "texture" or "backgroundTexture"
        local g = db.general
        local old, savedPeer, savedAlias = g[shared], g[peer], g.barBgTexture
        local player, other, target = db.player[key], db[second][key], db.target[key]
        local party, raid = M.DeepCopy(db.gf_party), M.DeepCopy(db.gf_raid)
        g[shared], g[peer], g.barBgTexture = "Blizzard", "Blizzard", case.globalAlias
        db.player[key], db[second][key], db.target[key] = "Blizzard", "RaidHP", nil
        db.gf_party.hlOverride, db.gf_party.barStyle, db.gf_party.barTextureOverride = false, nil, nil
        db.gf_raid.hlOverride, db.gf_raid.barStyle, db.gf_raid.barTextureOverride = true, nil, nil
        db.gf_raid.barTexture = front and "Blizzard" or "RaidHP"
        db.gf_raid.barBackgroundTexture, db.gf_raid.barBgTexture = case.background, case.alias
        assert(M.GroupPage.CopyGroupSettings("raid", "party", { health = true }))
        M.SyncExternalHistoryState()
        local widget, record, editor
        if case.source then
            widget, record, editor = Rows.Show(mw, "party", "gf_party." .. shared)
        else
            widget, record, editor = Rows.Show(mw, "target", "target." .. key)
            widget._msuf2CommandAction.set("Flat")
            mw:RunTimers()
        end
        local row = assert(RowFrame(editor, record))
        local function Check(stage, applied)
            local conf = db.gf_party
            local context = label .. " " .. stage
            local common = applied and "Flat" or "Blizzard"
            local expected = case.keep and "RaidHP" or case.source and "Flat" or common
            local owner = (case.keep or case.source) and "own" or "same"
            if applied and not case.keep then owner = nil end
            assert(g.barBgTexture == case.globalAlias, context .. " changed global alias")
            assert(g[shared] == common and g[peer] == "Blizzard", context .. " wrong default")
            assert(gf.ResolveBarTexture("party", conf, g) == resolve(front and expected or "RaidHP"), context .. " foreground")
            assert(gf.ResolveBarBgTexture("party", conf, g) == resolve(front and "RaidHP" or expected), context .. " background")
            assert(conf.barTextureOverride == true and not conf.hlOverride, context .. " lost shared switch")
            assert(value("gf_party", "bar", shared) == owner and value("gf_party", "bar", peer) == "own", context .. " ownership")
            assert(value("player", "bar", key) == (not applied and "same" or nil) and value(second, "bar", key) == "own", context)
            assert(db.player[key] == (not applied and "Blizzard" or nil) and UF.Config.CompileSpec("player", {}).health[art] == resolve(common),
                context .. " Player kept the old default")
            assert(db[second][key] == "RaidHP" and UF.Config.CompileSpec(second, {}).health[art] == resolve("RaidHP"), context .. " custom unit")
            if not case.source then assert(db.target[key] == (not applied and "Flat" or nil), context .. " source") end
        end
        assert(db.gf_party.barBackgroundTexture == case.background and db.gf_party.barBgTexture == case.alias, label)
        Check("before", false)
        ShowMore(row)
        assert(row.styleApplyAll:IsVisible() and row.styleApplyAll:IsEnabled(), label)
        World.FireScript(row.styleApplyAll, "OnClick", "LeftButton")
        mw:RunTimers()
        Check("click", true)
        assert(M.Undo())
        mw:RunTimers()
        Check("undo", false)
        assert(M.Redo())
        mw:RunTimers()
        Check("redo", true)
        assert(M.Undo())
        mw:RunTimers()
        g[shared], g[peer], g.barBgTexture = old, savedPeer, savedAlias
        db.player[key], db[second][key], db.target[key] = player, other, target
        db.gf_party, db.gf_raid = party, raid
        gf.InvalidateConfCache()
        M.SyncExternalHistoryState()
    end
    PromoteTexture("front", { front = true, background = "RaidHP" })
    PromoteTexture("front with alias", { front = true, alias = "RaidHP" })
    PromoteTexture("background", { background = "Blizzard" })
    PromoteTexture("matching alias", { alias = "Blizzard" })
    PromoteTexture("both match", { background = "Blizzard", alias = "Blizzard" })
    PromoteTexture("matching primary", { background = "Blizzard", alias = "RaidHP" })
    PromoteTexture("own primary", { background = "RaidHP", alias = "Blizzard", keep = true })
    PromoteTexture("own alias", { alias = "RaidHP", keep = true })
    PromoteTexture("stale global alias", { alias = "RaidHP", globalAlias = "RaidHP", keep = true })
    PromoteTexture("alias source", { source = true, alias = "Flat" })
    PromoteTexture("duplicate source", { source = true, background = "Flat", alias = "Flat" })
    PromoteTexture("conflicting source", { source = true, background = "Flat", alias = "RaidHP" })
    -- Copy the Party background through the visible single-setting action, without changing either foreground.
    local function CopyPartyBackground(globalAlias, aliasFlag)
        local g, p, r = db.general, db.gf_party, db.gf_raid
        local party, raid = M.DeepCopy(p), M.DeepCopy(r)
        local front, back, alias = g.barTexture, g.barBackgroundTexture, g.barBgTexture
        g.barTexture, g.barBackgroundTexture, g.barBgTexture = "Blizzard", "Flat", globalAlias
        p.enabled, r.enabled = true, true
        p.hlOverride, p.barTextureOverride, p.barStyle = false, true, { barBgTexture = aliasFlag }
        p.barTexture, p.barBackgroundTexture, p.barBgTexture = "RaidHP", nil, "RaidPower"
        r.hlOverride, r.barTextureOverride, r.barStyle = false, true, nil
        r.barTexture, r.barBackgroundTexture, r.barBgTexture = "Skills", "Blizzard", nil
        gf.InvalidateCompiledSpecs()
        M.SyncExternalHistoryState()
        local _, record, editor = Rows.Show(mw, "party", "gf_party.barBackgroundTexture")
        local row = assert(RowFrame(editor, record))
        local function Check(expected)
            local src, dst = db.gf_party, db.gf_raid
            assert(g.barTexture == "Blizzard" and g.barBackgroundTexture == "Flat" and g.barBgTexture == globalAlias)
            assert(src.barBackgroundTexture == nil and src.barBgTexture == "RaidPower" and src.barStyle.barBgTexture == aliasFlag)
            assert(gf.ResolveBarTexture("party", src, g) == resolve("RaidHP") and gf.ResolveBarBgTexture("party", src, g) == resolve("RaidPower"))
            assert(gf.ResolveBarTexture("raid", dst, g) == resolve("Skills"))
            assert(gf.ResolveBarBgTexture("raid", dst, g) == resolve(expected), "Raid did not draw " .. expected)
            assert(gf.CompileSpec("raid").health.backgroundTexture == resolve(expected))
        end
        Check("Blizzard")
        ShowMore(row)
        assert(row.styleCopy:IsVisible() and row.styleCopy:IsEnabled())
        World.FireScript(row.styleCopy, "OnClick", "LeftButton")
        local popup = assert(editor.styleCopy.popup.GetPopup())
        for i, category in ipairs(editor.styleCopy.categories) do
            if category.key == "gf_raid" then
                local check = popup._checks[i]
                assert(check:IsEnabled())
                check:SetChecked(true)
                World.FireScript(check, "OnClick", "LeftButton")
            end
        end
        assert(popup._runBtn:IsEnabled())
        World.FireScript(popup._runBtn, "OnClick", "LeftButton")
        mw:RunTimers()
        Check("RaidPower")
        assert(M.Undo())
        mw:RunTimers()
        Check("Blizzard")
        assert(M.Redo())
        mw:RunTimers()
        Check("RaidPower")
        g.barTexture, g.barBackgroundTexture, g.barBgTexture = front, back, alias
        db.gf_party, db.gf_raid = party, raid
        gf.InvalidateConfCache()
        gf.InvalidateCompiledSpecs()
        M.SyncExternalHistoryState()
    end
    -- An imported false disables the group fallback independently of a single texture's mark.
    for _, field in ipairs({ "barTexture", "barBackgroundTexture" }) do
        local conf = db.gf_party
        local style, master, switch = conf.barStyle, conf.hlOverride, conf.barTextureOverride
        conf.barStyle, conf.hlOverride, conf.barTextureOverride = { [field] = true }, false, false
        M.UnitEditorOverrides.UseAllFrames("gf_party", "bar", field)
        assert(conf.barStyle[field] == false and conf.barTextureOverride == false, field .. " lost the explicit switch")
        conf.barStyle, conf.hlOverride, conf.barTextureOverride = style, master, switch
    end
    CopyPartyBackground("RaidPower")
    CopyPartyBackground(nil)
    CopyPartyBackground(nil, false)
    Rows.Open(mw, "target")
end

-- A frame's own One color (owner 2026-12-16): the row reads All frames until this frame has its own color, writes only this
-- frame, and Use Frame Defaults, Copy to (unit frames only), Set as Frame Default, Undo and the frame reset carry it.
local g, CompileHealth = db.general, function(unit) return UF.Config.CompileSpec(unit, {}).health end
local function Painted(unit, r, gg, b)
    local h = CompileHealth(unit)
    return math.abs(h.r - r) + math.abs(h.g - gg) + math.abs(h.b - b) < 1e-6
end
local savedColors = { g.barMode, g.unifiedBarR, g.unifiedBarG, g.unifiedBarB }
g.barMode, g.unifiedBarR, g.unifiedBarG, g.unifiedBarB = "unified", .2, .3, .4
db.target.healthColorMode, db.player.healthColorMode, db[second].healthColorMode = nil, nil, nil
-- These writes reach the settings cache and the editor as a saved write's apply does: the color group shows the mode in force.
UF.Config.RefreshSettingsCache()
ui:RefreshSelection()
-- A home's color sits behind the dots of its section (Widgets_ContextColors' rule): the reveal ends on them, and their picker
-- hands over the color's owner, which writes as the row's swatch did, one undo step per pick.
local _, ownRecord = Find("menu2.uf_target.unit.basics.health_color")
local function DotsOwner(record)
    assert(ui:Reveal(ui.scope, "Health", record))
    mw:RunTimers()
    local dots = assert(ui.colorDots and ui.colorDots[record], "no dots for " .. record.label)
    local label = M.EditorSpecs.RowAccess(record, ui.scope).decl.colorLabel or record.label
    local open, owners = M.Widgets.OpenColorContextPicker, nil
    M.Widgets.OpenColorContextPicker = function(_, list) owners = list end
    World.FireScript(dots, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    for _, owner in ipairs(owners or {}) do if owner._msuf2ColorLabel == label then return owner end end
end
local function Pick(owner, r, gg, b)
    owner:_msuf2BeginColorInteraction()
    owner._msuf2OnColorChanged(r, gg, b)
    owner:_msuf2CommitColorInteraction()
end
local ownColor = assert(DotsOwner(ownRecord), "the dots do not offer the own health color")
local r0, g0, b0 = ownColor:GetRGB()
assert(ownRecord.barField == "healthBarColor" and ownColor:IsEnabled() and r0 == .2 and g0 == .3 and b0 == .4,
    "an unset own color must show the All frames color")
local function OwnRowShown() local row = RowFrame(ui, ownRecord) return row ~= nil and row:IsVisible() end
assert(not OwnRowShown(), "an inherited own color has a row")
M.ClearHistory()
Pick(ownColor, .7, .1, .5)
mw:RunTimers()
-- The frame's own value brings the thin row with its All frames link; the color itself stays behind the dots.
local ownRow = assert(OwnRowShown() and RowFrame(ui, ownRecord), "a frame's own color has no All frames row")
assert(not ownRow.ownWidget:IsShown(), "the All frames row shows a swatch")
assert(db.target.healthBarColorR == .7 and db.target.healthBarColorG == .1 and db.target.healthBarColorB == .5, "own color not saved")
assert(db.player.healthBarColorR == nil and g.unifiedBarR == .2 and Painted("target", .7, .1, .5) and Painted("player", .2, .3, .4),
    "the own color reached another frame or the shared color")
local function Shown(r, gg, b)
    local fr, fg, fb = ui.unitBox._unitScene:Frame().hpBar:GetStatusBarColor()
    return math.abs(fr - r) + math.abs(fg - gg) + math.abs(fb - b) < 1e-6
end
assert(Shown(.7, .1, .5), "the preview did not paint the own color")
-- In the unit editor's homes Copy to waits behind the All frames link's right-click, as for the texture above.
if ownRow.styleDefault:IsVisible() and not ownRow.styleCopy:IsShown() then World.FireScript(ownRow.styleDefault, "OnClick", "RightButton") mw:RunTimers() end
assert(ownRow.styleDefault:IsVisible() and ownRow.styleCopy:IsVisible(), "an own color offered no Use Frame Defaults / Copy to")
assert(M.Undo() and db.target.healthBarColorR == nil and Painted("target", .2, .3, .4), "Undo kept the own color")
assert(M.Redo() and db.target.healthBarColorR == .7, "Redo lost the own color")
ui:RefreshSelection()
db.player.enabled, db[second].enabled, db.gf_party.enabled = true, true, true
M.SyncExternalHistoryState()
World.FireScript(ownRow.styleCopy, "OnClick", "LeftButton")
picker = assert(ui.styleCopy.popup.GetPopup())
for i, category in ipairs(ui.styleCopy.categories) do
    local check = picker._checks[i]
    if category.key == "gf_party" then assert(not check:IsEnabled() or check._msuf2AppliedEnabled == false, "group frames took a unit color") end
    if category.key == "player" then
        check:SetChecked(true)
        World.FireScript(check, "OnClick", "LeftButton")
    end
end
World.FireScript(picker._runBtn, "OnClick", "LeftButton")
assert(db.player.healthBarColorR == .7 and db.player.healthBarColorB == .5 and db[second].healthBarColorR == nil
    and db.gf_party.healthBarColorR == nil and Painted("player", .7, .1, .5), "Copy to did not carry the own color to Player only")
assert(M.Undo() and db.player.healthBarColorR == nil and Painted("player", .2, .3, .4), "Undo did not revert the copied color")
ui:RefreshSelection()
World.FireScript(ownRow.styleApplyAll, "OnClick", "LeftButton")
mw:RunTimers()
assert(g.unifiedBarR == .7 and g.unifiedBarG == .1 and g.unifiedBarB == .5 and db.target.healthBarColorR == nil
    and Painted(second, .7, .1, .5) and Shown(.7, .1, .5), "Set as Frame Default did not make the own color the All frames color")
assert(M.Undo() and g.unifiedBarR == .2 and db.target.healthBarColorR == .7, "Undo did not restore the shared and own colors")
ui:RefreshSelection()
mw:RunTimers()
-- The own value is back, and with it the row (listed anew).
ownRow = assert(OwnRowShown() and RowFrame(ui, ownRecord), "the own color's All frames row did not come back with Undo")
World.FireScript(ownRow.styleDefault, "OnClick", "LeftButton")
mw:RunTimers()
assert(db.target.healthBarColorR == nil and db.target.healthBarColorB == nil and Painted("target", .2, .3, .4)
    and Shown(.2, .3, .4), "Use Frame Defaults kept the own color")
-- The row and its actions leave with the own value.
assert(not OwnRowShown(), "the All frames row stayed after All frames ›")
assert(M.Undo() and db.target.healthBarColorR == .7, "Undo did not bring the own color back")
-- The frame's palette edits its own color; the Shared health colors action keeps the All frames one.
local frameColors = M.EditorSpecs.Palette(ui.partByKey.Health)({ unit = "target", ui = ui }).frame.getTargets()
local sharedColors = M.EditorSpecs.Palette(ui.partByKey.Health)({ unit = "target", ui = ui, shared = true }).frame.getTargets()
assert(frameColors[1].label == "Health bar color" and sharedColors[1].label == "Unified health bar", "palettes edit the wrong One color")
frameColors[1].setRGB(.3, .6, .9)
assert(db.target.healthBarColorR == .3 and g.unifiedBarR == .2 and Painted("target", .3, .6, .9), "the frame palette missed the own color")
-- The row is offered while the frame's scheme is Unified.
db.target.healthColorMode = "DARK"
ui:RefreshSelection()
assert(not ownColor:IsEnabled() and not Painted("target", .3, .6, .9), "a Dark frame offered or painted its own color")
db.target.healthColorMode = nil
-- Reset bars and fonts (Frame Defaults) clears every own color in one Undo step. Reset this frame replaces the whole unit
-- record (ReplaceRootTable); this world has no factory profile for it.
M.RunWithHistory("Reset bars and fonts", "framedefaults:reset-all-overrides", function() M.GlobalBarsParts.ResetScopeOverrides(ui.ctx) end)
mw:RunTimers()
assert(db.target.healthBarColorR == nil and db.target.healthBarColorB == nil and Painted("target", .2, .3, .4),
    "Reset bars and fonts kept the own color")
assert(M.Undo() and db.target.healthBarColorR == .3, "Reset bars and fonts has no undo for the own color")
db.target.healthBarColorR, db.target.healthBarColorG, db.target.healthBarColorB = nil, nil, nil
g.barMode, g.unifiedBarR, g.unifiedBarG, g.unifiedBarB = unpack(savedColors, 1, 4)

-- A Custom name color without saved channels paints white: Copy to and Set in All frames take that white with them.
do
    local function Tint(conf, r, gg, b) conf.nameColorR, conf.nameColorG, conf.nameColorB = r, gg, b end
    local function Named(unit, r, gg, b)
        local c = UF.Config.CompileSpec(unit, {}).text.nameCustomColor
        return c and c.r == r and c.g == gg and c.b == b
    end
    g.nameColorMode, g.nameClassColor = "CLASS", true
    Tint(g, .7, .3, .2)
    Tint(db[second], .1, .2, .3)
    Tint(db.gf_party, .1, .2, .3)
    Tint(db.target)
    local name, nameRecord = Reveal("menu2.opt.fonts.global.colors.player.name")
    name._msuf2CommandAction.set("CUSTOM")
    -- One channel saved: the two others stay white.
    db.target.nameColorG = .5
    M.SyncExternalHistoryState()
    ui:RefreshSelection()
    mw:RunTimers()
    assert(Named("target", 1, .5, 1), "an unset channel of the Custom name color is not white")
    local nameRow = assert(RowFrame(ui, nameRecord))
    ShowMore(nameRow)
    World.FireScript(nameRow.styleCopy, "OnClick", "LeftButton")
    picker = ui.styleCopy.popup.GetPopup()
    for i, category in ipairs(ui.styleCopy.categories) do
        if category.key == second or category.key == "gf_party" then
            picker._checks[i]:SetChecked(true)
            World.FireScript(picker._checks[i], "OnClick", "LeftButton")
        end
    end
    World.FireScript(picker._runBtn, "OnClick", "LeftButton")
    mw:RunTimers()
    local party = db.gf_party
    assert(Named(second, 1, .5, 1), "Copy to kept the old name tint of " .. second)
    assert(party.nameColorR == 1 and party.nameColorG == .5 and party.nameColorB == 1 and party.fontStyle.nameColorR,
        "Copy to kept the old name tint of Party")
    assert(M.Undo() and db[second].nameColorR == .1 and not Named(second, 1, .5, 1), "Undo kept the copied name color")
    ui:RefreshSelection()
    mw:RunTimers()
    nameRow = assert(RowFrame(ui, nameRecord))
    ShowMore(nameRow)
    World.FireScript(nameRow.styleApplyAll, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(Named("target", 1, .5, 1) and Named(second, 1, .5, 1), "Set in All frames painted the names in the old All frames tint")
    assert(M.Undo() and g.nameColorR == .7 and g.nameColorMode == "CLASS", "Undo kept the promoted name color")
    assert(M.Undo(), "the Custom name color has no undo step")
    Tint(db.target) Tint(db[second]) Tint(db.gf_party)
    M.SyncExternalHistoryState()
end

-- A frame can own a part of its name settings: a profile from version 6 saved just the changed one, a group with the saved text
-- style keeps its length without a format. Copy to and Set in All frames pass on the names this frame shows, the rest of it
-- taken from All frames.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local function Length(row) return row.control == "menu2.opt.fonts.global.name.shortening.max.length" end
    local function Names(scope)
        if scope == "party" then mw.core.GF.InvalidateCompiledSpecs("party") end
        local text = scope == "party" and mw.core.GF.CompileSpec("party").text or UF.Config.CompileSpec(scope, {}).text
        return mw.core.UFText.NameFormatter("Abcdefghijklmnop", text.nameShortenMax, text.nameShortenDots, text.nameShortenSide, {},
            text.nameFormat or text.nameShorten and "CUT" or "FULL")
    end
    local LISTS = { party = { "nameFormat", "nameShortenEnabled", "nameMaxChars", "nameClipSide", "nameNoEllipsis", "fontOverride", "fontStyle" },
        unit = { "nameFormat", "shortenNames", "shortenNameMaxChars", "shortenNameClipSide", "shortenNameShowDots", "fontOverride", "fontStyle" } }
    local function Save(owner, scope, values)
        local old = {}
        for _, key in ipairs(LISTS[scope] or LISTS.unit) do old[key], owner[key] = owner[key], values[key] end
        return old
    end
    for _, case in ipairs({
        { "player", { shortenNameShowDots = false }, true, { shortenNameMaxChars = 8, fontOverride = true }, "ijklmnop" },
        { "party", { nameFormat = "CUT", shortenNameShowDots = true }, false, { nameShortenEnabled = false, nameMaxChars = 9,
            nameClipSide = "RIGHT", nameNoEllipsis = false, fontOverride = true }, "Abcdefghi.." },
        { "party", { shortenNameShowDots = true }, true, { nameFormat = "LEGACY", nameShortenEnabled = true, nameMaxChars = 6,
            nameNoEllipsis = false, fontOverride = true }, "Abcdef.." },
        -- Only a color turned the text style on: the length is still the group default 0 and no side is saved.
        { "party", { nameFormat = "CUT", shortenNameMaxChars = 12, shortenNameShowDots = false }, true, { nameMaxChars = 0,
            nameNoEllipsis = false, fontOverride = true }, "..klmnop" },
    }) do
        local scope, shared, limited, own, expected = unpack(case)
        shared.shortenNameMaxChars, shared.shortenNameClipSide = shared.shortenNameMaxChars or 6, "LEFT"
        local now = mw.env.MSUF_DB
        local record = scope == "party" and "gf_party" or scope
        local before = { Save(now.general, "general", shared), Save(now[record], scope, own), Save(now[second], second, {}), now.shortenNames }
        now.shortenNames = limited
        M.SyncExternalHistoryState()
        local _, row, editor = Rows.Show(mw, scope, Length)
        assert(Names(scope) == expected and Names(second) ~= expected, scope .. " shows its names " .. Names(scope))
        if scope == "party" then
            local shown = M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)(M.GlobalFontsParts.GroupName.Side)
            assert(shown == mw.core.GF.CompileSpec(scope).text.nameShortenSide, "Party editor shows the wrong truncation side")
        end
        local holder = assert(RowFrame(editor, row))
        ShowMore(holder)
        World.FireScript(holder.styleCopy, "OnClick", "LeftButton")
        picker = editor.styleCopy.popup.GetPopup()
        for i, category in ipairs(editor.styleCopy.categories) do
            if category.key == second then
                picker._checks[i]:SetChecked(true)
                World.FireScript(picker._checks[i], "OnClick", "LeftButton")
            end
        end
        World.FireScript(picker._runBtn, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(Names(second) == expected, "names are " .. expected .. " on " .. scope .. " and after Copy to " .. Names(second) .. " on " .. second)
        assert(M.Undo())
        mw:RunTimers()
        editor:RefreshSelection()
        holder = assert(RowFrame(editor, row))
        ShowMore(holder)
        World.FireScript(holder.styleApplyAll, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(Names(scope) == expected and Names(second) == expected, "names are " .. expected .. " on " .. scope
            .. " and after Set in All frames " .. Names(scope) .. ", on " .. second .. " " .. Names(second))
        assert(M.Undo())
        mw:RunTimers()
        now = mw.env.MSUF_DB
        Save(now.general, "general", before[1]) Save(now[record], scope, before[2]) Save(now[second], second, before[3])
        now.shortenNames = before[4]
        M.SyncExternalHistoryState()
    end
    ui = assert(M.EditorPilot.Open("target"))
    mw:RunTimers()
end

-- A migrated profile could use local Health strength for Power. A one-setting copy preserves that visible Power value.
local gb, xu = M.GlobalBarsParts, M.EditorSpecs.Bars.Invoker
db.general.enableGradient, db.general.gradientStrength, db.general.powerGradientStrength = true, .4, .2
local dst = db[second]
dst.hlOverride, dst.gradientOverride, dst.gradientOverrideVersion, dst.gradientOverrideKeys = true, true, nil, nil
dst.barStyle, dst.gradientStrength, dst.powerGradientStrength = nil, .8, nil
assert(UF.ResolveBarGradient(dst, db.general, "enablePowerGradient").strength == .8)
local strength, strengthRecord = Reveal("menu2.opt.bars.global.gradient.health.strength")
strength._msuf2CommandAction.set(.5)
local clean = db.player
clean.hlOverride, clean.gradientOverride, clean.gradientOverrideVersion, clean.gradientOverrideKeys = true, false, nil, nil
clean.gradientStrength, clean.barStyle = .36, nil
local styleRow = ui.currentRows.widgets[strengthRecord.key]
ShowMore(styleRow)
World.FireScript(styleRow.styleCopy, "OnClick", "LeftButton")
assert(not clean.gradientOverride and clean.gradientOverrideKeys == nil and clean.barStyle == nil, "opening Copy changed an unselected legacy frame")
picker = ui.styleCopy.popup.GetPopup()
for i, category in ipairs(ui.styleCopy.categories) do
    if category.key == second then
        local check = picker._checks[i]
        check:SetChecked(true)
        World.FireScript(check, "OnClick", "LeftButton")
    end
end
World.FireScript(picker._runBtn, "OnClick", "LeftButton")
assert(UF.ResolveBarGradient(dst, db.general, "enableGradient").strength == .5)
assert(UF.ResolveBarGradient(dst, db.general, "enablePowerGradient").strength == .8)
assert(not db.target.barStyle.powerGradientStrength, "a health edit pinned an unrelated power setting")
dst.barStyle.powerGradientStrength = false
assert(UF.ResolveBarGradient(dst, db.general, "enablePowerGradient").strength == .2)
assert(xu(second)(gb.GradientScopeGet, "powerGradientStrength", .45, "gradientStrength") == .2)
-- Set in All frames on such a frame gives All frames its Health strength and direction and leaves its own Power as it was.
do
    local own, keep = db.target, M.DeepCopy(db.target)
    local shared = M.DeepCopy(g)
    g.enablePowerGradient = true
    for direction, on in pairs({ Up = false, Down = false, Left = false, Right = true }) do g["gradientDir" .. direction] = on end
    for direction, on in pairs({ Up = false, Down = true, Left = false, Right = false }) do g["powerGradientDir" .. direction] = on end
    own.hlOverride, own.gradientOverride, own.gradientOverrideVersion, own.gradientOverrideKeys = true, true, nil, nil
    own.barStyle, own.gradientStrength, own.powerGradientStrength = nil, .8, nil
    for direction, on in pairs({ Up = true, Down = false, Left = false, Right = false }) do own["gradientDir" .. direction] = on end
    M.SyncExternalHistoryState()
    local function Drawn(key) return UF.ResolveBarGradient(own, g, key) end
    assert(Drawn("enablePowerGradient").strength == .8 and Drawn("enablePowerGradient").up, "the fixture's Power does not borrow Health")
    for _, id in ipairs({ "strength", "direction.up" }) do
        local _, record = Reveal("menu2.opt.bars.global.gradient.health." .. id)
        ui:RefreshSelection()
        mw:RunTimers()
        local promoted = assert(RowFrame(ui, record), id)
        ShowMore(promoted)
        World.FireScript(promoted.styleApplyAll, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(Drawn("enablePowerGradient").strength == .8 and Drawn("enablePowerGradient").up,
            "Set in All frames of the Health " .. id .. " changed the same frame's Power gradient")
    end
    assert(g.gradientStrength == .8 and g.gradientDirUp and not g.gradientDirRight, "the Health gradient did not reach All frames")
    assert(Drawn("enableGradient").strength == .8 and Drawn("enableGradient").up, "the frame lost its Health gradient")
    assert(M.Undo() and M.Undo() and g.gradientStrength == .4 and g.gradientDirRight and own.barStyle == nil
        and Drawn("enablePowerGradient").strength == .8 and Drawn("enablePowerGradient").up, "Undo did not bring the borrowed Power gradient back")
    for key in pairs(own) do own[key] = keep[key] end
    for key in pairs(g) do g[key] = shared[key] end
    M.SyncExternalHistoryState()
end
-- Sparse legacy pads used only the old direction enum. Editing Health keeps that Power direction.
local legacy = { hlOverride = true, gradientOverride = true, gradientDirection = "LEFT" }
local defaults = { gradientDirection = "RIGHT" }
local _, _, linked = UF.PowerDirectionSource(legacy, defaults)
assert(linked and UF.ResolveBarGradient(legacy, defaults, "enablePowerGradient").left)
legacy.barStyle = { powerGradientDirection = false }
assert(UF.ResolveBarGradient(legacy, defaults, "enablePowerGradient").right)
defaults.powerGradientDirection = "UP"
assert(UF.ResolveBarGradient(legacy, defaults, "enablePowerGradient").up, "reset ignored the shared Power direction")
legacy.barStyle.powerGradientDirUp, legacy.powerGradientDirUp = true, true
assert(UF.ResolveBarGradient(legacy, defaults, "enablePowerGradient").up)
dst.hlOverride, dst.gradientOverride, dst.gradientStrength, dst.powerGradientStrength, dst.barStyle = true, true, 0, nil, nil
xu(second)(gb.GradientScopeSet, "enableGradient", true)
xu(second)(gb.ApplyGradientRuntime, "TEST", "health")
assert(UF.ResolveBarGradient(dst, db.general, "enablePowerGradient").strength == 0 and dst.gradientStrength == 0)
-- Compound shape presets used to be indexed under every unit they might restyle.
local master = "menu2.opt.bars.global.slanted.enabled"
local shape = "menu2.opt.bars.global.rounded.rounded.class.resources"
db.target.frameBarShape, db.target.slantedBarDirection = "SLANTED", "LEFT_UP"
    for _, tab in ipairs(ui.selector.values) do
        if not tab.page then ui:SetScope(tab.value) end
        for _, part in ipairs(ui.parts) do
            for _, setting in ipairs(part.settings) do
                if setting.control == master or setting.control == shape then
                    error("global shape leaked into " .. tab.value)
                end
            end
        end
    end
    assert(M.EditorPilot.Open("all frames") == defaultsUI)
    local shapes = FindOn(defaultsUI, master)
    assert(shapes.key == "Frame shape" and FindOn(defaultsUI, shape) == shapes and #shapes.switches == 2)
    assert(M.EditorPilot.RevealResult("opt_bars", {controlId=master, settingKey="target.frameBarShape",
        prepareKind="barsScope", prepareValue="target"}), "old scoped shape link missed its global switch")
    assert(M.activeKey == "frame_defaults" and defaultsUI.scope == "all frames" and defaultsUI.inspectedKey == "Frame shape")
    assert(not M.EditorPilot.RevealResult("opt_bars", {controlId=master, settingKey="target.fontKey"}))
    assert(not M.EditorPilot.RevealResult("opt_bars", {controlId=master, settingKey="gf_priority.frameBarShape"}))
    assert(M.EditorPilot.Open("target") == ui)
assert(db.target.frameBarShape == "SLANTED" and db.target.slantedBarDirection == "LEFT_UP")
local health, color = Find("menu2.uf_target.unit.basics.health_color_mode")
assert(health.key == "Health" and color.basicRank == 1 and not color.ownerFlag)
assert(Find("menu2.opt.bars.global.scope.override.enabled") == health, "local bar override is not next to its effects")
assert(ui:SelectPart("Health", true, nil, "basics"))
mw:RunTimers()
local scheme = ui.unitEditorWidgets[color.key]
assert(scheme:IsEnabled())
db.general.barMode = "unified"
-- A mode drawn as tiles keeps the row's choices, but the inherited one has no tile (the group's All frames button sets it); the row
-- offers it first, under the shared mode's name, and a control showing it names that mode.
local offered = scheme.values
if scheme._msuf2TileFace then
    local inherited
    for _, tile in ipairs(scheme.buttons) do inherited = inherited or tile._msuf2Value == "GLOBAL" end
    assert(not inherited, "the mode tiles show the inherited choice as a tile")
    local decl = assert(M.EditorSpecs.RowAccess(color, "target")).decl
    offered = decl.values or decl.row[4][2]
end
local inheritedChoice = (type(offered) == "function" and offered() or offered)[1]
assert(inheritedChoice.value == "GLOBAL" and inheritedChoice.text == M.Format("Same as All frames (%s)", M.Tr("Unified Color"))
    and inheritedChoice.shown == "Unified Color")
-- R3 U5: the sentence under the part is gone; the switch row names the source instead.
assert(not ui.actionsNote or not ui.actionsNote:IsShown(), "the old inheritance sentence came back")
local _, ownLook = Find("menu2.opt.bars.global.scope.override.enabled")
assert(not ownLook.basics and not ownLook.overrideSwitch and ownLook.label == "Use saved bar style")
do
    local access = assert(M.EditorSpecs.RowAccess(ownLook, "target"))
    local request, applied
    request, M.RequestUnitDomains = M.RequestUnitDomains, function(unit, reason, domains)
        if unit == "target" and reason == "MSUF2_BARS_OVERRIDE" then applied = domains end
        return request(unit, reason, domains)
    end
    local savedOverride = db.target.hlOverride
    access.set(false)
    mw:RunTimers()
    M.RequestUnitDomains = request
    assert(applied and applied.applyUnit == true and applied.preview == true,
        "returning a unit to the shared bar style did not request its live unit refresh")
    db.target.hlOverride = savedOverride
    mw:RunTimers()
end
-- The unit editor's homes have no Basics or Full list tabs: a home shows all its settings.
assert(not ui.allButton:IsShown() and not ui.basicButton:IsShown(), "tab label")
db.general.barMode, db.target.healthColorMode = "class", "DARK"
-- A home lists its rows anew after a write: the Dark mode is written as its tile would (the link below follows it).
assert(M.EditorSpecs.RowAccess(color, "target")).set("DARK")
-- The spec writes the lower-case form; the cases below read the saved form the fixture set.
db.target.healthColorMode = "DARK"
local openPalette
-- A Dark frame's Color section keeps the shared palette's route to the dark tone as a quiet link (UnitEditorHomes' RouteRow).
ui:RefreshSelection()
mw:RunTimers()
local route = ui.currentRows.widgets["route:Health"]
if route and route:IsVisible() then openPalette = route end
assert(openPalette, "missing shared health palette")
local picker, palette = M.Widgets.OpenColorContextPicker
M.Widgets.OpenColorContextPicker = function(_, owners) palette = owners end
World.FireScript(openPalette, "OnClick", "LeftButton")
M.Widgets.OpenColorContextPicker = picker
assert(palette and #palette > 0)
mw:RunTimers()
local tone = "menu2.opt.colors.advanced.appearance.dark.mode.tone"
assert(M.activeKey == "frame_defaults" and defaultsUI.scope == "all frames" and defaultsUI.inspectedSetting.control == tone, "unit palette missed dark tone")
local slider = defaultsUI.unitEditorWidgets[tone]
assert(slider:IsEnabled(), "shared dark tone must remain editable for a Dark unit")
World.FireScript(slider, "OnValueChanged", 21)
assert(slider._msuf2CommandAction.get() == 21, "the native dark tone writer did not apply")
assert(db.general.barMode == "class" and db.target.healthColorMode == "DARK" and db.target.hlOverride == false)
assert(M.EditorPilot.Open("target") == ui)
local _, size = Find("menu2.uf_target.unit.portrait.portraitsizeoverride")
assert(not size.overrideSwitch and not size.ownerFlag, "numeric portrait size was converted into a flag")
print("PASS native inherited style, protected writes, shared link and old values: " .. client)

-- The standalone Style page and the Frame Defaults inspector edit one global family.
assert(M.NavPath("opt_fonts") == "Style > Global Font")
assert(M.ALIASES.fonts == "opt_fonts" and M.ALIASES.globalfont == "opt_fonts")
db.general._fontScopeKey = "focus"
db.target.fontOverride, db.target.fontTextAlpha = true, 0.4
assert(M.EditorPilot.Open("all frames") == defaultsUI)
local family = "menu2.opt.fonts.global.font.family"
local picker, setting = RevealOn(defaultsUI, family)
assert(setting.savedKey == "general.fontKey")
local binding = assert(picker._msuf2CommandAction)
local chosen
for _, option in ipairs(M.GlobalPage.FontValues(false)) do
    if option.value and option.value ~= binding.get() then chosen = option.value break end
end
assert(chosen, "the native font picker offers no alternative family")
binding.set(chosen)
mw:RunTimers()
assert(db.general.fontKey == chosen and db.general._fontScopeKey == "focus", "shared family changed the wrong scope")
assert(db.target.fontOverride and db.target.fontTextAlpha == 0.4, "global font family reset the Target text style")
assert(mw:Select("opt_fonts") and M.GlobalPage.CurrentFontScope() == "focus", "classic Fonts lost its previous scope")
assert(M.GlobalPage.FontKeyGet() == chosen, "Style and Frame Defaults disagree about the font family")
-- D1 (owner, 2026-12-05): Fonts is the public global font page; the sidebar opens it, the editor keeps its own font part.
World.FireScript(assert(M.navButtons.opt_fonts), "OnClick", "LeftButton")
mw:RunTimers()
assert(M.activeKey == "opt_fonts", "Global Font sidebar did not open the Fonts page")
assert(db.general._fontScopeKey == "focus", "opening the shared family rewrote the saved compatibility selector")
assert(M.GlobalPage.FontKeyGet() == chosen and db.target.fontOverride and db.target.fontTextAlpha == 0.4,
    "opening the shared family changed Target typography")
print("PASS Global Font from Style and Frame Defaults with the Suite absent: " .. client)

-- Opening the original absorb sub-tab must preserve the editor scope in either direction.
ui = assert(M.EditorPilot.Open("target"))
for _, scope in ipairs({ "target", "all frames" }) do
    local editor = scope == "target" and M.EditorPilot.Open("target") or M.EditorPilot.Open("all frames")
    local _, row = FindOn(editor, "menu2.opt.bars.global.absorb.heal.prediction.enabled")
    local nativeScope = scope == "target" and "target" or "shared"
    db.general.hpPowerTextSelectedKey = nativeScope == "shared" and "target" or "shared"
    local exact = { controlId = row.control, sectionId = row.section, settingKey = row.savedKey, label = row.label,
        prepareKind = row.prepareKind, prepareValue = row.prepareValue, editorScope = nativeScope }
    assert(M.EditorPilot.RevealResult(row.page, exact), "absorb control did not focus")
    local expectedPage = scope == "all frames" and "frame_defaults" or "uf_editor"
    assert(M.activeKey == expectedPage and editor.scope == scope)
    assert(editor.unitEditorWidgets[row.key]:IsVisible() and not editor.unitEditorWidgets[row.key]._msuf2EditorTool)
    assert(db.general.hpPowerTextSelectedKey ~= nativeScope, "inspector changed the saved compatibility selector")
end

-- Unified per-field bar & text overrides on Party / Raid / Mythic Raid: no greyed-out Custom bar/text style switches;
-- editing any bar or text row writes barStyle/fontStyle directly, exposes Use Frame Defaults / Copy to… / Set as Frame Default,
-- and Font (SharedMedia) keeps its clear Frame Defaults hover.
for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    local c = db["gf_" .. tab.value]
    c.hlOverride, c.fontOverride, c.barStyle, c.fontStyle, c.enabled = false, false, nil, nil, true
end
for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    local group = assert(M.GroupEditor.Open(tab.value))
    mw:RunTimers()
    group.body:SetSize(1250, 540)
    group.inspectorPanel:SetSize(380, 470)
    group:Layout()
    assert(group:SelectPart("Text settings", true, nil, "basics"))
    mw:RunTimers()
    local widgetsByLabel, rowsByLabel = {}, {}
    for _, entry in ipairs(group.entries) do
        local s = entry.setting
        if s and group.unitEditorWidgets[s.key] then
            widgetsByLabel[s.label] = group.unitEditorWidgets[s.key]
            rowsByLabel[s.label] = s
        end
    end
    assert(widgetsByLabel.Outline and widgetsByLabel.Outline:IsEnabled(), tab.value .. " Outline must be directly editable")
    -- Font (SharedMedia) stays global in Full list with its explanatory hover.
    local _, fontRec = FindOn(group, "menu2.opt.fonts.global.font.family")
    assert(group:Reveal(tab.value, "Text settings", fontRec))
    mw:RunTimers()
    local fontWidget = assert(group.unitEditorWidgets[fontRec.key])
    assert(M.Widgets.DisabledReasonText(fontWidget) == "Set in All frames. Every frame uses the same font.",
        tab.value .. " font hover: " .. tostring(M.Widgets.DisabledReasonText(fontWidget)))
end

-- Party bar & text per-field edit + cross-scope Copy to… + Frame Defaults Reset all own values + Raid Sync.
local party = assert(M.GroupEditor.Open("party"))
mw:RunTimers()
local pGloss, pGlossRec = RevealOn(party, "menu2.opt.bars.global.gloss.health.enabled")
db.general.healthGlossEnabled = false
party:RefreshSelection()
assert(pGloss:IsEnabled() and pGloss._msuf2CommandAction.get() == false)
pGloss._msuf2CommandAction.set(true)
mw:RunTimers()
assert(db.gf_party.healthGlossEnabled == true and db.gf_party.barStyle and db.gf_party.barStyle.healthGlossEnabled == true
    and db.gf_party.hlOverride == false, "Party per-field bar override failed")
local pRow = assert(party.currentRows.widgets[pGlossRec.key])
-- In a home the row shows its link to All frames; a right-click on it offers Copy to and Set in All frames (as on the unit rows).
if pRow.styleDefault:IsVisible() and not pRow.styleCopy:IsShown() then World.FireScript(pRow.styleDefault, "OnClick", "RightButton") mw:RunTimers() end
assert(pRow.styleDefault:IsVisible() and pRow.styleCopy:IsVisible() and pRow.styleApplyAll:IsVisible())

-- Frame Defaults header "Reset all own values" clears barStyle & fontStyle across Unitframes + Party/Raid in 1 Undo step.
db.target.fontStyle = { fontTextAlpha = true }
db.target.fontTextAlpha = 0.55
assert(M.EditorPilot.Open("all frames") == defaultsUI)
mw:RunTimers()
defaultsUI:RefreshSelection()
assert(defaultsUI.headerAction:IsEnabled(), "Reset all own values should be enabled when own values exist")
local origPrompt = M.ShowPrompt
M.ShowPrompt = function(_, opts) if opts and opts.onAccept then opts.onAccept() end end
M.ClearHistory()
World.FireScript(defaultsUI.headerAction, "OnClick", "LeftButton")
M.ShowPrompt = origPrompt
mw:RunTimers()
assert(db.gf_party.barStyle == nil and db.target.fontStyle == nil and db.target.fontOverride ~= true,
    "Reset all own values did not clear unit and group own values")
assert(not defaultsUI.headerAction:IsEnabled(), "Reset all own values should disable after clearing all own values")
assert(M.Undo())
mw:RunTimers()
assert(db.gf_party.barStyle and db.gf_party.barStyle.healthGlossEnabled == true and db.target.fontStyle.fontTextAlpha == true,
    "Undo did not restore Reset all own values")

-- Sync look to all groups: copies visual/style/text/aura/highlight/font categories across Party/Raid/Mythic Raid
-- in 1 Undo step while preserving each group's Width, Height, Growth, Spacing, Columns and Position.
if #(M.GroupSpecs.SCOPE_VALUES or {}) > 1 then
    db.gf_party.width, db.gf_party.height, db.gf_party.offsetX = 148, 52, -210
    db.gf_raid.width, db.gf_raid.height, db.gf_raid.offsetX = 92, 38, 120
    db.gf_party.healthGlossEnabled = true
    db.gf_party.barStyle = { healthGlossEnabled = true }
    db.gf_raid.healthGlossEnabled = false
    db.gf_raid.barStyle = nil
    db.gf_party.fontTextAlpha = 0.65
    db.gf_party.fontStyle = { fontTextAlpha = true }
    db.gf_raid.fontTextAlpha = 0.95
    db.gf_raid.fontStyle = nil
    party = assert(M.GroupEditor.Open("party", "Whole group"))
    mw:RunTimers()
    local syncBtn
    -- A home's actions are its strip's buttons (EditorPilot.ActionButton reads them the same way).
    for _, btn in ipairs(party.homes and party.homeActionButtons or party.actionButtons or {}) do
        if btn:IsShown() and btn.action and btn.action.label == "Sync look to all groups" then syncBtn = btn break end
    end
    assert(syncBtn, "missing Sync look to all groups action on Whole group")
    M.ClearHistory()
    World.FireScript(syncBtn, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(db.gf_raid.healthGlossEnabled == true and db.gf_raid.barStyle and db.gf_raid.barStyle.healthGlossEnabled == true,
        "Sync look to all groups did not sync bar style to Raid")
    assert(math.abs(db.gf_raid.fontTextAlpha - 0.65) < 1e-6 and db.gf_raid.fontStyle and db.gf_raid.fontStyle.fontTextAlpha == true,
        "Sync look to all groups did not sync text style to Raid")
    assert(db.gf_raid.width == 92 and db.gf_raid.height == 38 and db.gf_raid.offsetX == 120,
        "Sync look to all groups overwrote Raid size or position")
    assert(M.Undo())
    assert(db.gf_raid.healthGlossEnabled == false and db.gf_raid.barStyle == nil and db.gf_raid.width == 92,
        "Undo did not revert Sync look to all groups")
end
-- A name format without a limit leaves the saved length, side and dots of All frames and of a copy's destination alone.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local function Format(row) return row.control == "menu2.opt.fonts.global.name.shortening.format" end
    local function Saved() return mw.env.MSUF_DB, mw.env.MSUF_DB.general end
    local function Text(entry) return table.concat({ tostring(entry.nameFormat), tostring(entry.shortenNameMaxChars),
        tostring(entry.shortenNameClipSide), tostring(entry.shortenNameShowDots) }, " ") end
    local now, g = Saved()
    local party = now.gf_party
    local ownStyle, ownFormat, ownShorten, ownChars, ownSide, ownDots = party.fontStyle, party.nameFormat, party.nameShortenEnabled,
        party.nameMaxChars, party.nameClipSide, party.nameNoEllipsis
    local shorten, format, chars, side, dots = now.shortenNames, g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots
    now.shortenNames, g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = true, "CUT", 12, "LEFT", false
    M.SyncExternalHistoryState()
    for _, case in ipairs({ { "FULL", "FULL 12 LEFT false" }, { "ABBREV", "ABBREV 12 LEFT false" }, { "ABBREV_CUT", "ABBREV_CUT 9 RIGHT true" },
        { "SHORT", "SHORT 9 RIGHT true" } }) do
        local mode, expected = case[1], case[2]
        local widget, row, editor = Rows.Show(mw, "party", Format)
        if expected:find(" 9 ", 1, true) then
            -- The group's own limit, as an older profile saved it.
            local own = Saved().gf_party
            own.nameFormat, own.nameShortenEnabled, own.nameMaxChars, own.nameClipSide, own.nameNoEllipsis = mode, true, 9, "RIGHT", false
            own.fontStyle = { nameFormat = true }
            M.SyncExternalHistoryState()
            editor:RefreshSelection()
        else
            widget._msuf2CommandAction.set(mode)
        end
        mw:RunTimers()
        local copy = { nameFormat = "CUT", shortenNames = true, shortenNameMaxChars = 12, shortenNameClipSide = "LEFT", shortenNameShowDots = false }
        assert(M.UnitEditorOverrides.CrossCopy("gf_party", "player", { font = true }, copy, {}) > 0)
        assert(Text(copy) == expected and copy.shortenNames == (mode == "ABBREV_CUT"), "a copy of " .. mode .. " saved " .. Text(copy))
        local holder = assert(editor.currentRows.widgets[row.key])
        ShowMore(holder)
        World.FireScript(holder.styleApplyAll, "OnClick", "LeftButton")
        mw:RunTimers()
        now, g = Saved()
        assert(Text(g) == expected and now.shortenNames == (mode == "ABBREV_CUT"), "Set in All frames of " .. mode .. " saved " .. Text(g))
        assert(not UF.FontKeyOwned(now.gf_party, "nameFormat"), "Party kept its own format")
        if mode == "FULL" then
            Rows.Show(mw, "all frames", Format)._msuf2CommandAction.set("CUT")
            mw:RunTimers()
            assert(Text(g) == "CUT 12 LEFT false", "All frames cut names again as " .. Text(g))
            assert(M.Undo())
            mw:RunTimers()
        end
        assert(M.Undo())
        mw:RunTimers()
        now, g = Saved()
        assert(Text(g) == "CUT 12 LEFT false" and now.shortenNames and now.gf_party.nameFormat == mode
            and UF.FontKeyOwned(now.gf_party, "nameFormat"), "Undo of " .. mode .. " left " .. Text(g))
        party = now.gf_party
        party.fontStyle, party.nameFormat, party.nameShortenEnabled = ownStyle, ownFormat, ownShorten
        party.nameMaxChars, party.nameClipSide, party.nameNoEllipsis = ownChars, ownSide, ownDots
        M.SyncExternalHistoryState()
    end
    -- The format picked for a group is what its row and its frames show, also beside a switch and a length of the group's own while
    -- All frames has no saved format. Without own details the group follows All frames again. A format with a limit starts with the
    -- length and the side All frames shows, unless the group has its own: "Full name" beside unused ones is no such choice.
    local function Length(row) return row.control == "menu2.opt.fonts.global.name.shortening.max.length" end
    local function Pick(match, value)
        Rows.Show(mw, "party", match)._msuf2CommandAction.set(value)
        mw:RunTimers()
    end
    local function Names()
        mw.core.GF.InvalidateCompiledSpecs("party")
        local text = mw.core.GF.CompileSpec("party").text
        local mode = text.nameFormat or (text.nameShorten and "CUT" or "FULL")
        local limit = (mode == "CUT" or mode == "ABBREV_CUT") and ", " .. text.nameShortenMax .. " letters " .. text.nameShortenSide
            .. (text.nameShortenDots and " with dots" or "") or ""
        return Rows.Show(mw, "party", Format)._msuf2CommandAction.get() .. " as " .. mode .. limit
    end
    local function Copied(mode, limited)
        return function(own)
            own.nameFormat, own.nameShortenEnabled, own.nameMaxChars, own.nameClipSide, own.nameNoEllipsis = mode, limited, 6, "RIGHT", false
            local limit = limited or nil
            own.fontStyle = { nameFormat = true, nameShortenEnabled = true, nameMaxChars = limit, nameClipSide = limit, nameNoEllipsis = limit }
        end
    end
    local function OwnLength() Pick(Format, "CUT") Pick(Length, 9) end
    local FULL, CUT, ABBREV_CUT = "FULL as FULL", "CUT as CUT, 12 letters LEFT", "ABBREV_CUT as ABBREV_CUT, 12 letters LEFT"
    for _, case in ipairs({
        { "alone", nil, false, function() Pick(Format, "CUT") end, "FULL", FULL, "CUT", CUT },
        { "after a copied limit", nil, false, Copied("CUT", true), "FULL", FULL, "CUT", "CUT as CUT, 6 letters RIGHT with dots" },
        { "after an own length", nil, false, OwnLength, "FULL", FULL, "CUT", "CUT as CUT, 9 letters LEFT" },
        { "after a copied Full name", nil, true, Copied("FULL", false), "CUT", CUT, "FULL", FULL },
        { "after a copied Full name beside a saved format", "CUT", true, Copied("FULL", false), "CUT", CUT, "FULL", FULL },
        { "after a copied Full name beside an older preset", "SHORT", true, Copied("FULL", false), "CUT", "CUT as CUT, 10 letters RIGHT", "FULL", FULL },
        { "after Full name", "CUT", true, function() Pick(Format, "FULL") end, "ABBREV_CUT", ABBREV_CUT, "CUT", CUT },
    }) do
        local name, saved, limited, prepare = case[1], case[2], case[3], case[4]
        now, g = Saved()
        party = now.gf_party
        now.shortenNames, g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = limited, saved, 12, "LEFT", false
        party.fontStyle, party.nameFormat, party.nameShortenEnabled, party.nameMaxChars, party.nameClipSide = nil, nil, nil, 0, "RIGHT"
        prepare(party)
        M.SyncExternalHistoryState()
        for i = 5, 7, 2 do
            Pick(Format, case[i])
            assert(Names() == case[i + 1], "Party's " .. case[i] .. " " .. name .. " shows " .. Names())
        end
        if name == "alone" then
            Pick(Format, "FULL")
            assert(party.fontStyle == nil, "Party kept a format that All frames shows")
        end
    end
    -- A group can own just a length, side or dots: a length changed before its own text style was turned off, or an older saved
    -- profile. Only All frames then decides whether the names are cut; the group's own details apply once they are.
    local ownOverride = party.fontOverride
    local function TextStyle(row) return row.control == "menu2.opt.fonts.global.scope.override.enabled" end
    local function StyleOff(own)
        own.fontOverride, own.nameShortenEnabled, own.nameMaxChars = true, true, 6
        M.SyncExternalHistoryState()
        Pick(Length, 9)
        Pick(TextStyle, false)
    end
    local function OwnDetails(own)
        own.nameMaxChars, own.fontStyle = 9, { nameMaxChars = true, nameClipSide = true, nameNoEllipsis = true }
        M.SyncExternalHistoryState()
    end
    for _, case in ipairs({
        { "an own length and its text style off", StyleOff, false, FULL },
        { "an own length and its text style off", StyleOff, true, "CUT as CUT, 9 letters LEFT" },
        { "a saved length, side and dots", OwnDetails, false, FULL },
        { "a saved length, side and dots", OwnDetails, true, "CUT as CUT, 9 letters RIGHT with dots" },
    }) do
        local name, prepare, limited, expected = case[1], case[2], case[3], case[4]
        now.shortenNames, g.nameFormat = limited, nil
        party.fontStyle, party.nameFormat, party.nameShortenEnabled, party.nameClipSide, party.nameNoEllipsis = nil, nil, nil, "RIGHT", false
        prepare(party)
        assert(Names() == expected, "Party with " .. name .. " shows " .. Names() .. " while All frames "
            .. (limited and "cuts names" or "shows full names"))
    end
    party.fontOverride = ownOverride
    party.fontStyle, party.nameFormat, party.nameShortenEnabled = ownStyle, ownFormat, ownShorten
    party.nameMaxChars, party.nameClipSide, party.nameNoEllipsis = ownChars, ownSide, ownDots
    now.shortenNames, g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = shorten, format, chars, side, dots
    M.SyncExternalHistoryState()
end
-- Mythic Raid's name color mode is its own: a copy and Set in All frames take it, also while Raid holds another one.
if client == "Mainline" then
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local function NameColor(row) return row.fontField == "nameColorMode" end
    local function Mode(scope, value)
        local widget, row, editor = Rows.Show(mw, scope, NameColor)
        widget._msuf2CommandAction.set(value)
        mw:RunTimers()
        assert(mw.env.MSUF_DB["gf_" .. scope].nameColorMode == value, scope .. " did not save its name color mode")
        return editor, row
    end
    local g = mw.env.MSUF_DB.general
    local savedMode, savedClass = g.nameColorMode, g.nameClassColor
    g.nameColorMode, g.nameClassColor = "CLASS", true
    M.SyncExternalHistoryState()
    for _, case in ipairs({ { "DEFAULT", "CUSTOM" }, { "CUSTOM", "DEFAULT" }, { "CUSTOM", "CUSTOM" } }) do
        local raidMode, mode = case[1], case[2]
        Mode("raid", raidMode)
        local editor, row = Mode("mythicraid", mode)
        local copy = {}
        assert(M.UnitEditorOverrides.CrossCopy("gf_mythicraid", "player", { font = true }, copy, {}) > 0)
        assert(copy.nameColorMode == mode and copy.nameClassColor == false, "the copy took " .. tostring(copy.nameColorMode) .. " for " .. mode)
        copy = {}
        assert(M.UnitEditorOverrides.CrossCopy("gf_raid", "player", { font = true }, copy, {}) > 0 and copy.nameColorMode == raidMode)
        local holder = assert(editor.currentRows.widgets[row.key])
        ShowMore(holder)
        World.FireScript(holder.styleApplyAll, "OnClick", "LeftButton")
        mw:RunTimers()
        local now = mw.env.MSUF_DB
        assert(now.general.nameColorMode == mode and now.general.nameClassColor == false,
            "Set in All frames saved " .. tostring(now.general.nameColorMode) .. " for Mythic Raid's " .. mode)
        assert(now.gf_raid.nameColorMode == raidMode and UF.FontKeyOwned(now.gf_raid, "nameColorMode")
            and not UF.FontKeyOwned(now.gf_mythicraid, "nameColorMode"), "Set in All frames released the wrong group")
        assert(M.Undo())
        mw:RunTimers()
        now = mw.env.MSUF_DB
        assert(now.general.nameColorMode == "CLASS" and UF.FontKeyOwned(now.gf_mythicraid, "nameColorMode"), "Undo lost Mythic Raid's own mode")
    end
    g = mw.env.MSUF_DB.general
    g.nameColorMode, g.nameClassColor = savedMode, savedClass
    M.SyncExternalHistoryState()
end
-- Apply runs after the ordinary selection refresh. The very first settings
-- paint must give the name, the scene and the next animation tick the same font.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    party = Rows.Open(mw, "party", "Text settings")
    local box = party.groupBox
    local refresh, paints = box.Refresh, 0
    function box:Refresh(...)
        paints = paints + 1
        return refresh(self, ...)
    end
    local function FontChoice(field, value)
        local widget = Rows.Show(mw, "party", "gf_party." .. field)
        local found
        for _, button in ipairs(widget.buttons) do
            if button._msuf2Value == value then found = button break end
        end
        paints = 0
        assert(found):Click()
        mw:RunTimers()
        local spec, name = box._mock._cell.MSUFSpec, assert(box._mock._cell.nameText or box._mock._cell.Name)
        local flags = mw.core.GF.ResolveFontFlags("party")
        assert(spec.fontFlags == flags and box._msufGFSceneFont.flags == flags and name._msufFontFlags == flags,
            field .. " painted the previous font " .. tostring(name._msufFontFlags) .. " instead of " .. tostring(flags))
        assert(paints == 1, field .. " required " .. paints .. " paints")
        assert(name._msufShadowA == (spec.fontShadow and spec.fontShadowAlpha or 0), "outdated group name shadow")
    end
    FontChoice("fontOutline", "NONE")
    FontChoice("fontMonochrome", "SHARP")
    FontChoice("fontMonochrome", "SMOOTH")
    FontChoice("fontOutline", "OUTLINE")
    -- Bar writes use a separate apply domain. Check the first paint after each actual
    -- row edit, before a part switch or an animation could hide a stale preview.
    local function BarEdit(field, value)
        local widget, row = Rows.Show(mw, "party", "gf_party." .. field)
        assert(widget:IsEnabled(), field)
        paints = 0
        if row.kind == "dropdown" then
            widget:Click()
            local option
            for _, item in ipairs(mw.world.widgets.frames) do
                if item._msuf2Owner == widget and item._msuf2Value == value and item:IsShown() then option = item break end
            end
            assert(option, field):Click()
        elseif row.kind == "slider" then
            World.FireScript(widget, "OnMouseDown", "LeftButton")
            widget:SetValue(value)
            World.FireScript(widget, "OnValueChanged", value)
            World.FireScript(widget, "OnMouseUp", "LeftButton")
        else
            assert(row.kind == "toggle", field)
            widget:Click()
        end
        mw:RunTimers()
        assert(db.gf_party[field] == value, field .. " did not save " .. tostring(value))
        assert(paints == 1, field .. " required " .. paints .. " paints")
        return box._mock._cell
    end
    local texture = mw.core.Media.ResolveStatusbarTextureKey
    assert(BarEdit("barTexture", "Solid").hpBar._msufTexture == texture("Solid"))
    assert(BarEdit("barBackgroundTexture", "RaidHP").hpBarBG._msufBgTexture == texture("RaidHP"))
    local function Prediction(bar, anchor, media)
        assert(BarEdit(bar .. "Texture", media)[bar]._msufTexture == texture(media))
        assert(BarEdit(bar .. "Opacity", 0.4)[bar]:GetAlpha() == 0.4)
        assert(BarEdit(bar .. "Height", 9)[bar]:GetHeight() == 9)
        assert(BarEdit(anchor, 1)[bar]._msufPredictionMode == 1)
        assert(BarEdit(bar .. "OffsetY", 4)[bar]._msufPredictionOffsetY == 4)
    end
    Prediction("absorbBar", "absorbAnchorMode", "Solid")
    Prediction("healAbsorbBar", "healAbsorbAnchorMode", "MSUF Lucent")
    Prediction("healPredictionBar", "healPredAnchorMode", "RaidHP")
    assert(BarEdit("fullHealthAbsorbStripe", true).MSUFSpec.prediction.fullHealthAbsorbStripe)
    assert(not BarEdit("overAbsorbOverlay", false).MSUFSpec.prediction.overAbsorbOverlay)
    assert(BarEdit("healPredAllHealers", true).MSUFSpec.prediction.healAllHealers)
    box.Refresh = refresh
end
-- Visiting Frame Defaults pools the Party cell. Its next sample has the same
-- numbers, even when the shared outline changed while the cell was hidden.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local cfg = db.gf_party
    cfg.width, cfg.height, cfg.showPlayer = 156, 38, false
    cfg.showHPText, cfg.textCenter, cfg.textRight = true, "NONE", "PERCENT"
    cfg.healthTextDecimals, cfg.hpTextRightOffsetY = true, 11
    cfg.powerTextCenter, cfg.showPowerText, cfg.powerBarEnabled = "PERCENT", false, false
    db.bars.barOutlineThickness = 2
    for _, showPower in ipairs({ false, true }) do
        cfg.showPowerText, cfg.powerBarEnabled = showPower, showPower
        mw.core.GF.InvalidateConfCache()
        mw.core.GF.InvalidateCompiledSpecs("party")
        local editor = Rows.Open(mw, "party", "Frame Outline")
        local cell = editor.groupBox._mock._cell
        local name, hp, power = cell.nameText, cell.hpTextRight, cell.powerTextCenter
        local powerValue = showPower and power:GetText()
        assert(name:GetText() == "Jaina" and hp:GetText() == "72.0%" and hp:IsShown(), "unexpected Party sample")
        if showPower then assert(power:IsShown() and powerValue and powerValue ~= "", "missing power sample") end

        local thickness = Rows.Show(mw, "all frames", "bars.barOutlineThickness")
        assert(not cell:IsShown() and hp:GetText() == "", "Party retained text in a pooled sample")
        if not showPower then
            World.FireScript(thickness, "OnMouseDown", "LeftButton")
            thickness:SetValue(1)
            World.FireScript(thickness, "OnValueChanged", 1)
            World.FireScript(thickness, "OnMouseUp", "LeftButton")
            mw:RunTimers()
            assert(db.bars.barOutlineThickness == 1)
        end
        Rows.Open(mw, "party", "Frame Outline")
        assert(editor.groupBox._mock._cell == cell and cell:IsShown() and name:GetText() == "Jaina")
        assert(hp:IsShown() and hp:GetText() == "72.0%", "right HP vanished after Frame Defaults")
        if showPower then assert(power:IsShown() and power:GetText() == powerValue, "power vanished on return") end
    end
end
-- The single-setting dialog must not copy a hidden highlight width, even if an old profile owns one there.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local current = M.EnsureDB()
    for _, scope in ipairs({ "player", "target", "targettarget" }) do
        local conf = current[scope]
        conf.enabled, conf.highlightBorderThickness, conf.hlAggroSize = true, 6, 6
        conf.barStyle = { highlightBorderThickness = true, hlAggroSize = true }
    end
    current.general.highlightBorderThickness = 2
    M.SyncExternalHistoryState()
    local _, record, editor = Rows.Show(mw, "player", "player.highlightBorderThickness")
    local row = assert(RowFrame(editor, record))
    ShowMore(row)
    World.FireScript(row.styleCopy, "OnClick", "LeftButton")
    local popup = assert(editor.styleCopy.popup.GetPopup())
    for _, reverse in ipairs({ false, true }) do
        if reverse then World.FireScript(popup.from, "OnClick", "LeftButton") end
        local seen = {}
        for i, category in ipairs(editor.styleCopy.categories) do
            if category.key == "target" or category.key == "targettarget" then
                local check = popup._checks[i]
                seen[category.key] = check:IsEnabled() and check._msuf2AppliedEnabled ~= false
            end
        end
        assert(seen.target and seen.targettarget == false, "hidden highlight copy offered, reverse=" .. tostring(reverse))
    end
end
print("PASS unified per-field overrides, cross-scope Copy to…, Apply to all, Frame Defaults page and Raid Sync: " .. client)
