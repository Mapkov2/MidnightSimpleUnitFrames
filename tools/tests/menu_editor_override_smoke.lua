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
local function CheckHeader(scope)
    local expected = { "all frames" }
    for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
        if M.SupportsFrameScope(unit) and M.editorSources["uf_" .. unit] then expected[#expected + 1] = unit end
    end
    assert(#expected == #ui.selector.values)
    for i, unit in ipairs(expected) do assert(ui.selector.values[i].value == unit) end
    assert(ui.headerAction:IsShown() == (scope == "target") and ui.headerAction:GetParent() == ui.head)
    assert(ui.pinned.hit.part.key == "Whole frame")
    -- R3 U10: single-part groups are plain rows above the first accordion.
    local first
    for _, hit in ipairs(ui.listEntries) do if hit.heading then first = hit.heading break end end
    assert(first == (scope == "all frames" and "Bars" or "Frame"), "unexpected first accordion: " .. tostring(first))
    assert(ui.columns.previewX > 0 and ui.columns.inspectorX > ui.columns.previewX)
end
CheckHeader("target")
World.FireScript(ui.headerAction, "OnClick", "LeftButton")
assert(ui.copyPopup, "header button did not open the native copy popup")
local copyPopup = assert(ui.copyPopup.GetPopup())
assert(copyPopup:IsVisible())
assert(ui:SetScope("all frames"))
assert(not copyPopup:IsShown(), "Target copy popup remained interactive after changing frame scope")
CheckHeader("all frames")
assert(ui.inspectedKey == "Health" and ui.partTitle:GetText() == "All frames  ›  Textures")
assert(ui:SetScope("target") and ui.inspectedKey == "Health")

local function Find(id)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.control == id then return part, setting end
        end
    end
    error("unmapped control " .. id)
end
local function Reveal(id)
    local part, setting = Find(id)
    assert(ui:Reveal(ui.scope, part.key, setting))
    mw:RunTimers()
    local widget = assert(ui.unitEditorWidgets[setting.key], "missing visible widget for " .. id)
    assert(widget:IsVisible() and not widget._msuf2EditorTool, id)
    return widget, setting
end
local function VerifyFamily(flag, masterId, rowId, field, sharedValue, ownValue, name)
    db.target[flag], db.target[field], db.general[field] = false, ownValue, sharedValue
    local master, meta = Reveal(masterId)
    -- ownlook: the switch says which style it frees from All frames, and its tooltip says what on and off do.
    assert(meta.overrideSwitch == flag and meta.label == name and master._msuf2Label:GetText() == name, "switch label: " .. tostring(meta.label))
    assert(meta.tip[1] == name and meta.tip[2]:find("All frames", 1, true) and master._msuf2TooltipTarget, "the switch lost its help")
    local widget, record = Reveal(rowId)
    assert(record.ownerFlag == flag and not M.UnitEditorOverrides.CanEdit("target", record))
    local binding = assert(widget._msuf2CommandAction)
    assert(not widget:IsEnabled() or widget._msuf2AppliedEnabled == false)
    -- ownlook: a greyed row says where its value is set and names the switch that frees it.
    assert(M.Widgets.DisabledReasonText(widget) == 'Set in All frames. Turn on "' .. name .. '" to change it here.',
        "locked row hover: " .. tostring(M.Widgets.DisabledReasonText(widget)))
    local inherited = binding.get()
    binding.set(inherited)
    assert(db.target[field] == ownValue and db.target[flag] == false, "inherited widget wrote a unit value")
    -- R3 U5: no per-row button; the switch row of the part says where the greyed settings are set and opens the shared row.
    for _, button in ipairs(ui.actionButtons) do
        assert(not (button:IsShown() and button.action.label == "Edit in All frames"), "per-row shared button came back")
    end
    local ownPart, ownRow = Find(rowId)
    for _, s in ipairs(ownPart.settings) do if s.overrideSwitch == flag then ownRow = s break end end
    assert(ownRow and ownRow.label == name, "governed part has no override switch")
    local function Link() return ui.currentRows.widgets[ownRow.key].inheritedSource end
    local source = assert(Link(), "override switch row lost its All frames link")
    assert(source:IsShown() and source:GetRegions():GetText() == "Greyed settings are set in All frames ›", "link wording")
    -- The reveal scrolled down to the governed row; the switch's line answers while its row is on screen, so scroll back up to it.
    ui.inspectorPanel:SetVerticalScroll(0)
    World.FireScript(ui.inspectorPanel, "OnVerticalScroll", 0)
    World.FireScript(source, "OnClick", "LeftButton")
    assert(ui.scope == "all frames" and ui.inspectedSetting.control == rowId, "shared link missed the corresponding field")
    assert(Reveal(rowId)._msuf2CommandAction.get() == inherited, "disabled field does not show the inherited value")
    ui:SetScope("target")
    master = Reveal(masterId)
    World.FireScript(master, "OnClick", "LeftButton")
    assert(db.target[flag] == true and db.target[field] == ownValue, "enabling ownership destroyed an old per-unit value")
    -- ownlook: the undo step carries the name the player clicked.
    assert(M.GetHistoryState().undoLabel == name, "undo step name: " .. tostring(M.GetHistoryState().undoLabel))
    widget = Reveal(rowId)
    assert(M.UnitEditorOverrides.CanEdit("target", record) and widget._msuf2CommandAction.get() ~= inherited)
    -- ownlook: while on, the same line says the frame keeps its own style and leads nowhere.
    local line = Link()
    assert(line:IsShown() and line:GetRegions():GetText() == "This frame keeps its own " .. name:match("^Custom (.+)$"),
        "on line: " .. tostring(line:GetRegions():GetText()))
    World.FireScript(line, "OnClick", "LeftButton")
    assert(ui.scope == "target", "the line of a switch that is on must not be a link")
    master = Reveal(masterId)
    World.FireScript(master, "OnClick", "LeftButton")
    assert(db.target[flag] == false and db.target[field] == ownValue, "disabling ownership discarded saved settings")
end
VerifyFamily("fontOverride", "menu2.opt.fonts.global.scope.override.enabled",
    "menu2.opt.fonts.global.text.style.opacity", "fontTextAlpha", 0.9, 0.4, "Custom text style")
VerifyFamily("hlOverride", "menu2.opt.bars.global.scope.override.enabled",
    "menu2.opt.bars.global.gloss.health.enabled", "healthGlossEnabled", false, true, "Custom bar style")
-- Compound shape presets used to be indexed under every unit they might restyle.
local master = "menu2.opt.bars.global.slanted.enabled"
local shape = "menu2.opt.bars.global.rounded.rounded.class.resources"
db.target.frameBarShape, db.target.slantedBarDirection = "SLANTED", "LEFT_UP"
for _, tab in ipairs(ui.selector.values) do
    ui:SetScope(tab.value)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.control == master or setting.control == shape then
                assert(tab.value == "all frames" and part.key == "Frame shape", "global shape leaked into " .. tab.value)
            end
        end
    end
end
ui:SetScope("all frames")
local shapes = Find(master)
assert(shapes.key == "Frame shape" and Find(shape) == shapes and #shapes.switches == 2)
assert(M.EditorPilot.RevealResult("opt_bars", {controlId=master, settingKey="target.frameBarShape",
    prepareKind="barsScope", prepareValue="target"}), "old scoped shape link missed its global switch")
assert(ui.scope == "all frames" and ui.inspectedKey == "Frame shape")
assert(not M.EditorPilot.RevealResult("opt_bars", {controlId=master, settingKey="target.fontKey"}))
assert(not M.EditorPilot.RevealResult("opt_bars", {controlId=master, settingKey="gf_priority.frameBarShape"}))
ui:SetScope("target")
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
assert(inheritedChoice.value == "GLOBAL" and inheritedChoice.text == M.Format("All frames (%s)", M.Tr("Unified Color")))
-- R3 U5: the sentence under the part is gone; the switch row names the source instead.
assert(not ui.actionsNote or not ui.actionsNote:IsShown(), "the old inheritance sentence came back")
local _, ownLook = Find("menu2.opt.bars.global.scope.override.enabled")
assert(ui.currentRows.widgets[ownLook.key].inheritedSource:IsShown(), "the override switch row does not name its source")
-- ownlook: the tab that lists every row no longer reads like the All frames scope.
assert(ui.allButton:IsShown() and ui.allButton._msuf2Label:GetText():find("^Full list %(%d+%)$"), "tab label")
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
assert(ui.scope == "all frames" and ui.inspectedSetting.control == tone, "unit palette missed dark tone")
local slider = ui.unitEditorWidgets[tone]
assert(slider:IsEnabled(), "shared dark tone must remain editable for a Dark unit")
World.FireScript(slider, "OnValueChanged", 21)
assert(slider._msuf2CommandAction.get() == 21, "the native dark tone writer did not apply")
assert(db.general.barMode == "class" and db.target.healthColorMode == "DARK" and db.target.hlOverride == false)
ui:SetScope("target")
local _, size = Find("menu2.uf_target.unit.portrait.portraitsizeoverride")
assert(not size.overrideSwitch and not size.ownerFlag, "numeric portrait size was converted into a flag")
print("PASS native inherited style, protected writes, shared link and old values: " .. client)

-- The standalone Style page and the All frames inspector edit one global family.
assert(M.NavPath("opt_fonts") == "Style > Global Font")
assert(M.ALIASES.fonts == "opt_fonts" and M.ALIASES.globalfont == "opt_fonts")
db.general._fontScopeKey = "focus"
db.target.fontOverride, db.target.fontTextAlpha = true, 0.4
ui:SetScope("all frames")
local family = "menu2.opt.fonts.global.font.family"
local picker, setting = Reveal(family)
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
assert(M.GlobalPage.FontKeyGet() == chosen, "Style and All frames disagree about the font family")
-- D1 (owner, 2026-12-05): Fonts is the public global font page; the sidebar opens it, the editor keeps its own font part.
World.FireScript(assert(M.navButtons.opt_fonts), "OnClick", "LeftButton")
mw:RunTimers()
assert(M.activeKey == "opt_fonts", "Global Font sidebar did not open the Fonts page")
assert(db.general._fontScopeKey == "focus", "opening the shared family rewrote the saved compatibility selector")
assert(M.GlobalPage.FontKeyGet() == chosen and db.target.fontOverride and db.target.fontTextAlpha == 0.4,
    "opening the shared family changed Target typography")
print("PASS Global Font from Style and All frames with the Suite absent: " .. client)

-- Opening the original absorb sub-tab must preserve the editor scope in either direction.
ui = assert(M.EditorPilot.Open("target"))
for _, scope in ipairs({ "target", "all frames" }) do
    ui:SetScope(scope)
    local _, row = Find("menu2.opt.bars.global.absorb.heal.prediction.enabled")
    local nativeScope = scope == "target" and "target" or "shared"
    db.general.hpPowerTextSelectedKey = nativeScope == "shared" and "target" or "shared"
    local exact = { controlId = row.control, sectionId = row.section, settingKey = row.savedKey, label = row.label,
        prepareKind = row.prepareKind, prepareValue = row.prepareValue, editorScope = nativeScope }
    assert(M.EditorPilot.RevealResult(row.page, exact), "absorb control did not focus")
    assert(M.activeKey == "uf_editor" and ui.scope == scope)
    assert(ui.unitEditorWidgets[row.key]:IsVisible() and not ui.unitEditorWidgets[row.key]._msuf2EditorTool)
    assert(db.general.hpPowerTextSelectedKey ~= nativeScope, "inspector changed the saved compatibility selector")
end

-- ownlook: a group's bar and text parts open with the same two switches (Power, Name and Text settings greyed rows for a switch
-- their part did not show), and the line under each opens the All frames part that holds those settings.
local groupParts = { { "Health", "hlOverride", "Custom bar style", "Health" }, { "Power", "hlOverride", "Custom bar style", "Bar gradients" },
    { "Name", "fontOverride", "Custom text style", "Name and texts" }, { "Text settings", "fontOverride", "Custom text style", "Name and texts" } }
-- The groups are on: a turned-off group greys its rows under its own reason alone (menu_editor_frame_off_smoke).
for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    db["gf_" .. tab.value].hlOverride, db["gf_" .. tab.value].fontOverride, db["gf_" .. tab.value].enabled = false, false, true
end
for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    for _, want in ipairs(groupParts) do
        local where = tab.value .. " " .. want[1]
        local group = assert(M.GroupEditor.Open(tab.value))
        mw:RunTimers()
        group.body:SetSize(1250, 540)
        group.inspectorPanel:SetSize(380, 470)
        group:Layout()
        assert(group:SelectPart(want[1], true, nil, "basics"))
        mw:RunTimers()
        local switch = group.entries[1].setting
        assert(switch.overrideSwitch == want[2] and switch.label == want[3], where .. " does not open with its switch")
        local link = assert(group.currentRows.widgets[switch.key].inheritedSource, where)
        assert(link:IsShown() and group.unitEditorWidgets[switch.key]._msuf2TooltipTarget, where .. " switch lost its line or its help")
        if want[1] == "Text settings" then
            local hover = {}
            for _, entry in ipairs(group.entries) do
                local widget = entry.setting and group.unitEditorWidgets[entry.setting.key]
                if widget then hover[entry.setting.label] = M.Widgets.DisabledReasonText(widget) end
            end
            assert(hover.Outline == 'Set in All frames. Turn on "Custom text style" to change it here.', where .. " locked row hover")
            -- The font is never a frame's own: its hover says so in the same words, with no switch to send the player to.
            assert(hover["Font (SharedMedia)"] == "Set in All frames. Every frame uses the same font.", where .. " font hover")
        end
        World.FireScript(link, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(M.activeKey == "uf_editor" and ui.scope == "all frames" and ui.inspectedKey == want[4], where .. " link opened " .. ui.inspectedKey)
    end
end
-- A group, like Boss and Arena, is several frames: its on line says so.
db.gf_party.hlOverride = true
local party = assert(M.GroupEditor.Open("party"))
mw:RunTimers()
assert(party:SelectPart("Health", true, nil, "basics"))
mw:RunTimers()
local partyLine = party.currentRows.widgets[party.entries[1].setting.key].inheritedSource
assert(partyLine:IsShown() and partyLine:GetRegions():GetText() == "These frames keep their own bar style", "group on line")
assert(M.UnitEditorOverrides.Line("fontOverride", "boss", true) == "These frames keep their own text style", "boss on line")
print("PASS group override switches lead Health, Power, Name and Text settings and open their All frames part: " .. client)
