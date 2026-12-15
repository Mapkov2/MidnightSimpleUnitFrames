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

-- R3 U3: a frame opens on its Health part ("Health bar" in the list).
assert(ui.inspectedKey == "Health" and ui.partTitle:GetText() == "Target  ›  Health bar", "Target did not open on its Health part")
local function CheckUnitHeader(scope)
    local expected = {}
    for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
        if M.SupportsFrameScope(unit) and M.editorSources["uf_" .. unit] then expected[#expected + 1] = unit end
    end
    assert(#expected == #ui.selector.values, "Unitframes bar must list only real unit scopes (no Frame Defaults tab)")
    for i, unit in ipairs(expected) do assert(ui.selector.values[i].value == unit) end
    assert(ui.headerAction:IsShown() and ui.headerAction:GetParent() == ui.head)
    assert(ui.pinned.hit.part.key == "Whole frame")
    local first
    for _, hit in ipairs(ui.listEntries) do if hit.heading then first = hit.heading break end end
    assert(first == "Frame", "unexpected first accordion: " .. tostring(first))
    assert(ui.columns.inspectorX > 0 and ui.columns.previewX > ui.columns.inspectorX)
end
CheckUnitHeader("target")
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
assert(defaultsUI.inspectedKey == "Health" and defaultsUI.partTitle:GetText() == "Frame Defaults  ›  Bar look and textures")
assert(M.EditorPilot.Open("target") == ui and ui.inspectedKey == "Health")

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
assert(M.UnitEditorOverrides.Locked({ page = "opt_fonts" }) == M.Format("Set in Frame Defaults. Turn on \"%s\" to change it here.",
    M.Tr("Use saved text style")), "the locked text row names a switch the player does not see")
opacityWidget, opacityRec = Reveal("menu2.opt.fonts.global.text.style.opacity")
local methods = mw.world.widgets.Methods
local unbounded = methods.GetUnboundedStringWidth
local widths = { ["Use Frame Defaults"] = 147, ["Copy to…"] = 87, ["Set as Frame Default"] = 173 }
methods.GetUnboundedStringWidth = function(label)
    return widths[label:GetText()] or (unbounded and unbounded(label)) or label:GetStringWidth()
end
opacityWidget._msuf2CommandAction.set(0.70)
mw:RunTimers()
methods.GetUnboundedStringWidth = unbounded
assert(db.target.fontStyle and db.target.fontStyle.fontTextAlpha == true and math.abs(db.target.fontTextAlpha - 0.70) < 1e-6
    and db.target.fontOverride == false, "per-field text write must own fontStyle without flipping fontOverride")
local textRow = assert(ui.currentRows.widgets[opacityRec.key])
assert(textRow.styleDefault:IsVisible() and textRow.styleCopy:IsVisible() and textRow.styleApplyAll:IsVisible(),
    "customized text row must expose Use Frame Defaults, Copy to… and Set as Frame Default")
assert(textRow.styleDefault._msuf2Label:GetText() == "Use Frame Defaults" and textRow.styleApplyAll._msuf2Label:GetText() == "Set as Frame Default",
    "the override bar does not read Use Frame Defaults / Set as Frame Default")
for _, btn in ipairs({ textRow.styleDefault, textRow.styleCopy, textRow.styleApplyAll }) do
    local caption = btn._msuf2Label:GetText()
    assert(btn:GetWidth() >= widths[caption] + 24 and btn:GetWidth() <= textRow:GetWidth(),
        caption .. " wraps inside a one-line button at width " .. btn:GetWidth())
end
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
assert(not ui.currentRows.widgets[texRecord.key].styleActionsShown, "inheritance exposed a custom texture copy action")
assert(texture:IsEnabled() and binding.get() == "" and texture.values()[1].text == "Same as Frame Defaults (Blizzard)")
binding.set("Flat")
mw:RunTimers()
local texRow = ui.currentRows.widgets[texRecord.key]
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
        ui:SetScope(tab.value)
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
local inheritedChoice = scheme.values()[1]
assert(inheritedChoice.value == "GLOBAL" and inheritedChoice.text == M.Format("Same as Frame Defaults (%s)", M.Tr("Unified Color")))
-- R3 U5: the sentence under the part is gone; the switch row names the source instead.
assert(not ui.actionsNote or not ui.actionsNote:IsShown(), "the old inheritance sentence came back")
local _, ownLook = Find("menu2.opt.bars.global.scope.override.enabled")
assert(not ownLook.basics and not ownLook.overrideSwitch and ownLook.label == "Use saved bar style")
-- ownlook: the tab that lists every row no longer reads like the Frame Defaults scope.
assert(ui.allButton:IsShown() and ui.allButton._msuf2Label:GetText() == M.Tr("Full list"), "tab label")
db.general.barMode, db.target.healthColorMode = "class", "DARK"
local openPalette
for _, button in ipairs(ui.actionButtons) do
    if button:IsShown() and button.action.label == "Shared health colors" then openPalette = button end
end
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
    assert(M.Widgets.DisabledReasonText(fontWidget) == "Set in Frame Defaults. Every frame uses the same font.",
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
    for _, btn in ipairs(party.actionButtons or {}) do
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
print("PASS unified per-field overrides, cross-scope Copy to…, Apply to all, Frame Defaults page and Raid Sync: " .. client)
