-- Colors link (PORT7 proof item 10): the Colors page (Public/MSUF_Menu2_Colors*.lua) and the editor's All frames color rows
-- (Specs_ColorsGlobal on Model/MSUF_Menu2_Model_Colors*.lua) are two views of one setting. A write through either is read by the
-- other under the row's saved key in one undo step, and the gates between them (Power background matches HP greys the power
-- background color; the bar mode frees each bar mode row in its 7.0 mode only; Health Gradient holds the gradient stops; Focus
-- override greys the focus cast color) answer the same on both.
--   lua menu_colors_editor_link_smoke.lua <root> <client>
local root, client = ...
assert(root and client, "usage: menu_colors_editor_link_smoke.lua <root> <client>")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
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
local M = mw.M
local Specs = assert(M.EditorSpecs)
local picked
M.Widgets.OpenColorContextPicker = function(_, owners) picked = owners end

local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 0.002 end
local function Is(want, r, g, b) return Near(r, want[1]) and Near(g, want[2]) and Near(b, want[3]) end
local function Saved(key)
    local value = mw.env.MSUF_DB
    for name in key:gmatch("[^.]+") do value = value and value[name] end
    return value
end
local function SavedRGB(prefix) return Saved(prefix .. "R"), Saved(prefix .. "G"), Saved(prefix .. "B") end
local function OneStep(label)
    mw:RunTimers()
    local steps = M.GetHistoryState().undoCount
    assert(steps == 1, client .. ": the " .. label .. " write took " .. steps .. " undo steps")
end
local function UndoOne(label)
    assert(M.Undo(), client .. ": nothing to undo after the " .. label .. " write")
    mw:RunTimers()
    assert(M.GetHistoryState().undoCount == 0, client .. ": the " .. label .. " write left more than one undo step")
end

-- The page: the Unit category of the painter with its Unitframe Global Coloring and Bar & Prediction Colors cards open.
local function ShowPage()
    assert(mw:Select("opt_colors") ~= false, client .. ": the Colors page did not open")
    mw:RunTimers()
end
ShowPage()
M.ColorsSetPainterCategory("unit")
mw:RunTimers()
for _, name in ipairs({ "colors_appearance", "colors_bar_colors" }) do
    local section = assert(M.cache.opt_colors.sections[name], client .. ": the Colors page has no " .. name)
    M.Widgets.EnsureSectionContent(section)
    section._msuf2CollapsibleEntry.SetOpenImmediate(true)
end
mw:RunTimers()
local function ControlId(path) return M.ControlMeta("opt_colors", "advanced", path).controlId end
local function PageControl(path)
    local record = assert(M.RuntimeControlCatalog.Get(ControlId(path)), client .. ": the Colors page has no control " .. path)
    return assert(record.widget, client .. ": the Colors page built no widget for " .. path)
end
local function PageEnabled(widget) return widget._msuf2AppliedEnabled ~= false and widget:IsEnabled() and true or false end

-- The editor: the target editor in its All frames scope (the focus scope for the focus castbar rows), wide enough to list every
-- row of a part.
local ui, editorScope = assert(M.EditorPilot.Open("all frames")), "all frames"
local function ShowEditor(partKey)
    ui = assert(M.EditorPilot.Open(editorScope), client .. ": the editor has no " .. editorScope .. " scope")
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 20000)
    ui:Layout()
    mw:RunTimers()
    assert(ui.scope == editorScope, client .. ": the editor has no " .. editorScope .. " scope")
    if partKey then
        assert(ui:SelectPart(partKey, true, nil, "all"), client .. ": the editor has no part " .. partKey)
        mw:RunTimers()
        World.OpenSections(ui)
    end
end
ShowEditor()
-- The editor's row with the page control's id: its part, the row and the row's access (the spec's read, write and gate; none
-- for an action button).
local function EditorRow(path, action)
    local id = ControlId(path)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            if row.control == id then
                local access = Specs.RowAccess(row, Specs.ScopeOf(ui, row))
                assert(access or action, client .. ": no access to " .. id)
                return part.key, row, access
            end
        end
    end
    error(client .. ": the editor's " .. editorScope .. " scope has no row " .. id)
end
-- The color owner the part's own palette hands the picker for a row: All frames' steps keep it behind the dots of the row's
-- section (UnitEditorHomes' SectionDots), listed in the order those dots offer their colors.
local function PaletteOwner(partKey, row)
    assert(ui:Reveal(editorScope, partKey, row), client .. ": the editor does not show " .. row.label)
    local dots = assert(ui.colorDots and ui.colorDots[row], client .. ": no dots set " .. row.label)
    local d = dots.dots
    assert(d.own and d.sources[1] == d.own, client .. ": " .. row.label .. " sits in a bespoke palette")
    local offered, index = M.EditorRows.InPalette(ui, d.colors), nil
    for i, s in ipairs(offered) do
        if s == row then index = i end
    end
    assert(index, client .. ": the palette does not set " .. row.label)
    picked = nil
    World.FireScript(dots, "OnClick", "LeftButton")
    local owner = assert(picked and picked[index], client .. ": the palette offers no color for " .. row.label)
    assert(owner._msuf2ColorLabel == row.label, client .. ": the palette's color " .. index .. " is " .. tostring(owner._msuf2ColorLabel))
    return owner
end

-- 1. A color, page to editor and editor to page: Health loss glow, saved as general.healthLossColor R / G / B.
local LOSS, LOSS_KEY = "bar.health_loss_color", "general.healthLossColor"
local lossPart, lossRow, lossAccess = EditorRow(LOSS)
assert(lossRow.savedKey == LOSS_KEY .. "R", client .. ": Health loss glow saves under " .. tostring(lossRow.savedKey))
local lossOld = { lossAccess.get() }
ShowPage()
local lossSwatch = PageControl(LOSS)
assert(Is(lossOld, lossSwatch._msuf2CommandAction.get()), client .. ": the page and the editor start on different Health loss glows")
M.ClearHistory()
local fromPage = { 0.21, 0.43, 0.65 }
lossSwatch._msuf2OnColorChanged(fromPage[1], fromPage[2], fromPage[3])
OneStep("page's Health loss glow")
assert(Is(fromPage, SavedRGB(LOSS_KEY)), client .. ": the page's Health loss glow missed " .. LOSS_KEY)
ShowEditor(lossPart)
assert(Is(fromPage, lossAccess.get()), client .. ": the editor's row does not read the page's Health loss glow")
assert(Is(fromPage, PaletteOwner(lossPart, lossRow):GetRGB()), client .. ": the editor's palette does not show the page's Health loss glow")
UndoOne("page's Health loss glow")
assert(Is(lossOld, lossAccess.get()), client .. ": one Undo did not give the editor the old Health loss glow")

local fromEditor = { 0.17, 0.29, 0.83 }
M.ClearHistory()
local owner = PaletteOwner(lossPart, lossRow)
owner:_msuf2BeginColorInteraction()
owner._msuf2OnColorChanged(fromEditor[1], fromEditor[2], fromEditor[3])
owner:_msuf2CommitColorInteraction()
OneStep("editor's Health loss glow")
assert(Is(fromEditor, SavedRGB(LOSS_KEY)), client .. ": the editor's Health loss glow missed " .. LOSS_KEY)
ShowPage()
assert(Is(fromEditor, lossSwatch._msuf2CommandAction.get()), client .. ": the page does not read the editor's Health loss glow")
assert(Is(fromEditor, lossSwatch:GetRGB()), client .. ": the page's swatch does not show the editor's Health loss glow")
UndoOne("editor's Health loss glow")
assert(Is(lossOld, lossSwatch:GetRGB()), client .. ": one Undo did not give the page the old Health loss glow")

-- 2. A switch and the gate it holds, both ways: Power background matches HP (general.powerBarBgMatchBarColor) greys the
-- Power Bar Background Color on the page and on the editor alike.
local MATCH, MATCH_KEY, POWER_BG = "bar.power_background_match_health", "general.powerBarBgMatchBarColor", "api.SetPowerBarBackgroundColor"
local powerPart, matchRow, matchAccess = EditorRow(MATCH)
local _, bgRow, bgAccess = EditorRow(POWER_BG)
assert(matchRow.savedKey == MATCH_KEY, client .. ": Power background matches HP saves under " .. tostring(matchRow.savedKey))
local matchSwitch, bgSwatch = PageControl(MATCH), PageControl(POWER_BG)
local function MatchOn() return Saved(MATCH_KEY) == true end
-- Both views of the gate: the page's swatch and the editor's row are editable exactly while the background does not match.
local function GateAgrees(on, label)
    assert(matchAccess.get() == on, client .. ": the editor reads Power background matches HP as " .. tostring(matchAccess.get()) .. " after " .. label)
    assert(bgAccess.enabled() == not on, client .. ": the editor's Power Bar Background Color gate is wrong after " .. label)
    ShowEditor(powerPart)
    -- All frames' steps keep the color behind the dots of its section (UnitEditorHomes' SectionDots).
    assert(ui:Reveal(editorScope, powerPart, bgRow), client .. ": the editor does not show the power background after " .. label)
    local dots, widget = ui.colorDots[bgRow], ui.unitEditorWidgets[bgRow.key]
    assert(dots and dots:IsVisible() and not (widget and widget:IsVisible()), "power background missed its dots")
    local offered = M.EditorRows.InPalette(ui, dots.dots.colors or {})
    local inPalette = offered[bgRow] and true or false
    assert(inPalette == not on, client .. ": the editor's palette " .. (on and "still sets" or "does not set") .. " the power background after " .. label)
    if on then
        assert(offered[1] or not dots:IsEnabled() and dots.reason and dots.reason ~= "", "power background gate has no reason")
    end
    ShowPage()
    assert((matchSwitch:GetChecked() and true or false) == on, client .. ": the page's switch does not show " .. label)
    assert(PageEnabled(bgSwatch) == not on, client .. ": the page's Power Bar Background Color gate is wrong after " .. label)
end
local matchOld = MatchOn()
GateAgrees(matchOld, "the start")
M.ClearHistory()
World.FireScript(matchSwitch, "OnClick", "LeftButton")
OneStep("page's Power background matches HP")
assert(MatchOn() == not matchOld, client .. ": the page's switch missed " .. MATCH_KEY)
GateAgrees(not matchOld, "the page's switch")
UndoOne("page's Power background matches HP")
GateAgrees(matchOld, "the Undo of the page's switch")

ShowEditor(powerPart)
local editorSwitch = assert(ui.unitEditorWidgets[matchRow.key], client .. ": the editor lists no Power background matches HP")
M.ClearHistory()
World.FireScript(editorSwitch, "OnClick", "LeftButton")
OneStep("editor's Power background matches HP")
assert(MatchOn() == not matchOld, client .. ": the editor's switch missed " .. MATCH_KEY)
GateAgrees(not matchOld, "the editor's switch")
UndoOne("editor's Power background matches HP")
GateAgrees(matchOld, "the Undo of the editor's switch")

-- 3. The bar mode gate: for every mode the page's mode row picks, each bar mode row is editable on the page and in the editor
-- exactly when 7.0 frees it: the unified color in Unified, the Health Gradient switch in Gradient, its strength, stops and reset
-- while that switch is on too, and the dark tone in Dark Mode. The dark tone also stays on while a frame's own mode is Dark
-- Mode, on the page and in the editor alike (owner 2026-12-08).
local modeRow = PageControl("appearance.bar_mode")
local function GradientSwitchOn() return Saved("general.enableHealthGradient") ~= false end
local function FrameDark()
    local db = M.AdvancedPage.DB()
    for unit in pairs(M.UNIT_KEYS) do
        local own = db[unit] and db[unit].healthColorMode
        if type(own) == "string" and own:lower() == "dark" then return true end
    end
    return false
end
local function Stops(mode) return mode == "gradient" and GradientSwitchOn() end
local function StrengthOn() return Saved("general.enableGradient") == true end
local GATED = {
    { "general.unifiedBar", function(mode) return mode == "unified" end },
    { "appearance.gradient.enabled", function() return true end },
    { "appearance.gradient.strength", StrengthOn }, { "general.healthGradientLow", Stops }, { "general.healthGradientMid", Stops },
    { "general.healthGradientHigh", Stops }, { "appearance.gradient.reset", Stops, action = true },
    { "appearance.dark_mode_tone", function(mode) return mode == "dark" or FrameDark() end },
}
local gated = {}
for _, def in ipairs(GATED) do
    local part, row, access = EditorRow(def[1], def.action)
    gated[#gated + 1] = { path = def[1], page = PageControl(def[1]), part = part, row = row, access = access, want = def[2] }
end
-- The editor's answer for a row: its access gate, or for the Reset gradient button (no access) its shown widget's state.
local function InEditor(item)
    if item.access then return item.access.enabled() and true or false end
    ShowEditor(item.part)
    local widget = assert(ui.unitEditorWidgets[item.row.key], client .. ": the editor shows no " .. item.path)
    return widget._msuf2AppliedEnabled ~= false
end
local modes, flips = 0, 0
-- Every gated row answers the rule on the page and in the editor alike, in the global mode the page shows now.
local function GatesAgree(mode, state)
    for _, item in ipairs(gated) do
        local onPage = PageEnabled(item.page)
        assert(onPage == item.want(mode), client .. ": in bar mode " .. tostring(mode) .. state .. " " .. item.path .. " is "
            .. (onPage and "editable" or "greyed") .. " on the page")
        if not onPage then flips = flips + 1 end
    end
    for _, item in ipairs(gated) do
        local inEditor = InEditor(item)
        assert(inEditor == item.want(mode), client .. ": in bar mode " .. tostring(mode) .. state .. " " .. item.path .. " is "
            .. (inEditor and "editable" or "greyed") .. " in the editor")
    end
end
local function PickOnPage(mode)
    ShowPage()
    for _, button in ipairs(modeRow.buttons) do
        if button._msuf2Value == mode then World.FireScript(button, "OnClick", "LeftButton") end
    end
    mw:RunTimers()
    assert(modeRow:GetValue() == mode, client .. ": the page's mode row did not pick " .. tostring(mode))
end
for _, button in ipairs(modeRow.buttons) do
    PickOnPage(button._msuf2Value)
    modes = modes + 1
    GatesAgree(button._msuf2Value, "")
    local strength = assert(gated[3], client .. ": missing health strength gate")
    local general = M.AdvancedPage.DB().general
    local savedStrength = general.enableGradient
    for _, enabled in ipairs({ false, true }) do
        general.enableGradient = enabled
        for _, refresh in ipairs(M.cache.opt_colors.refreshers or {}) do refresh() end
        assert(mw:Select("opt_home") ~= false, client .. ": home page did not open for strength gate refresh")
        mw:RunTimers()
        ShowPage()
        M.ColorsSetPainterCategory("unit")
        mw:RunTimers()
        assert(PageEnabled(strength.page) == enabled, client .. ": Health strength gate did not follow shade in " .. button._msuf2Value)
        assert(strength.access.enabled() == enabled,
            client .. ": editor Health strength gate did not follow shade in " .. button._msuf2Value)
    end
    general.enableGradient = savedStrength
    for _, refresh in ipairs(M.cache.opt_colors.refreshers or {}) do refresh() end
    assert(mw:Select("opt_home") ~= false)
    mw:RunTimers()
    ShowPage()
    M.ColorsSetPainterCategory("unit")
    mw:RunTimers()
end
assert(modes >= 3 and flips > 0, client .. ": the bar mode gate was never met (" .. modes .. " modes)")
-- A frame's own Dark Mode keeps the dark tone editable while the global mode is another: the page slider answers as the editor's
-- row does, and the other rows still follow the global mode.
PickOnPage("class")
local frameConf = assert(M.AdvancedPage.DB().target, client .. ": the profile has no target frame record")
frameConf.healthColorMode = "DARK"
M.Refresh()
mw:RunTimers()
assert(FrameDark(), client .. ": the frame's own Dark Mode was not stored")
for _, item in ipairs(gated) do
    if item.path == "appearance.dark_mode_tone" then
        assert(PageEnabled(item.page), client .. ": a frame's own Dark Mode left the page's dark tone greyed under Class Colors")
    end
end
GatesAgree("class", " with a frame's own Dark Mode")
frameConf.healthColorMode = nil
-- In Gradient mode the Health Gradient switch holds the stop colors. Strength has its independent shade-switch gate above.
local STOPS = { "general.healthGradientLow", "general.healthGradientMid", "general.healthGradientHigh" }
local stops = {}
for _, path in ipairs(STOPS) do
    local _, _, access = EditorRow(path)
    stops[#stops + 1] = { path = path, page = PageControl(path), access = access }
end
local gradientSwitch = PageControl("appearance.gradient.enabled")
local function StopsAgree(on)
    local state = on and "on" or "off"
    for _, item in ipairs(stops) do
        assert(PageEnabled(item.page) == on, client .. ": with Health Gradient " .. state .. " " .. item.path .. " is "
            .. (on and "greyed" or "editable") .. " on the page")
        assert((item.access.enabled() and true or false) == on, client .. ": with Health Gradient " .. state .. " " .. item.path
            .. " is " .. (on and "greyed" or "editable") .. " in the editor")
    end
end
ShowPage()
for _, button in ipairs(modeRow.buttons) do
    if button._msuf2Value == "gradient" then World.FireScript(button, "OnClick", "LeftButton") end
end
mw:RunTimers()
assert(modeRow:GetValue() == "gradient", client .. ": the page's mode row did not pick Gradient")
if GradientSwitchOn() then
    World.FireScript(gradientSwitch, "OnClick", "LeftButton")
    mw:RunTimers()
end
assert(not GradientSwitchOn(), client .. ": the page's Health Gradient switch did not turn off")
StopsAgree(false)
World.FireScript(gradientSwitch, "OnClick", "LeftButton")
mw:RunTimers()
assert(GradientSwitchOn(), client .. ": the page's Health Gradient switch did not turn on")
StopsAgree(true)

-- 4. The focus castbar override, both ways: Focus override (general.focusCastbarOverrideEnabled) greys Focus interruptible cast
-- color on the page and in the editor alike.
M.ColorsSetPainterCategory("cast")
mw:RunTimers()
local castSection = assert(M.cache.opt_colors.sections.colors_castbar, client .. ": the Colors page has no colors_castbar")
M.Widgets.EnsureSectionContent(castSection)
castSection._msuf2CollapsibleEntry.SetOpenImmediate(true)
mw:RunTimers()
local FOCUS, FOCUS_KEY, FOCUS_COLOR = "castbar.focus_override.enabled", "general.focusCastbarOverrideEnabled",
    "castbar.focus_override.custom_color"
if client == "Vanilla" then
    -- A shared profile can have a Focus override from another client.
    assert(not M.SupportsFrameScope("focus") and not M.EditorPilot.Open("focus"), "unexpected Vanilla Focus editor")
    mw.env.MSUF_DB.general.focusCastbarOverrideEnabled = true
    ShowPage()
    assert(not PageEnabled(PageControl(FOCUS)), "unsupported Focus override accepted input")
    assert(not PageEnabled(PageControl(FOCUS_COLOR)), "unsupported Focus color accepted input")
    assert(mw.env.MSUF_DB.general.focusCastbarOverrideEnabled, "viewing Colors changed an imported Focus override")
    print("menu_colors_editor_link_smoke Vanilla: shared controls, undo, gradients and unavailable Focus controls passed")
    return
end
editorScope = "focus"
ShowEditor()
local focusPart, focusRow, focusAccess = EditorRow(FOCUS)
local _, focusColorRow, focusColorAccess = EditorRow(FOCUS_COLOR)
assert(focusRow.savedKey == FOCUS_KEY, client .. ": Focus override saves under " .. tostring(focusRow.savedKey))
ShowPage()
local focusSwitch, focusSwatch = PageControl(FOCUS), PageControl(FOCUS_COLOR)
local function FocusOn() return Saved(FOCUS_KEY) == true end
local function FocusAgrees(on, label)
    assert((focusAccess.get() and true or false) == on, client .. ": the editor reads Focus override wrong after " .. label)
    assert((focusColorAccess.enabled() and true or false) == on, client .. ": the editor's focus color gate is wrong after " .. label)
    ShowEditor(focusPart)
    if ui.homes then
        -- A home has the focus color behind the dots of its section (Widgets_ContextColors' rule), offered while the override is on.
        assert(ui:Reveal(editorScope, focusPart, focusColorRow), client .. ": the editor does not show the focus color")
        local dots = assert(ui.colorDots and ui.colorDots[focusColorRow], client .. ": no dots for the focus color")
        local offered = M.EditorRows.InPalette(ui, dots.dots.colors or {})
        -- Off, a bar color can still be prepared in the picker (Rows.PaletteAccess paletteField), but it reads as not applied.
        local access = offered[focusColorRow]
        assert(on and access ~= nil or not on and (access == nil or access.decl.paletteField and not access.enabled()),
            client .. ": the editor's focus color dots gate is wrong after " .. label .. " (override " .. tostring(on) .. ", offered "
            .. tostring(access ~= nil) .. ", prepare-only " .. tostring(access and access.decl.paletteField) .. ")")
    else
        local inPalette = ui.inPalette and ui.inPalette[focusColorRow] and true or false
        assert(inPalette == on, client .. ": the editor's palette " .. (on and "does not set" or "still sets") .. " the focus color after " .. label)
        if not on then
            assert(ui.unitEditorWidgets[focusColorRow.key]._msuf2AppliedEnabled == false,
                client .. ": the editor's focus color row is not greyed after " .. label)
        end
    end
    ShowPage()
    assert((focusSwitch:GetChecked() and true or false) == on, client .. ": the page's Focus override does not show " .. label)
    assert(PageEnabled(focusSwatch) == on, client .. ": the page's focus color gate is wrong after " .. label)
end
local focusOld = FocusOn()
FocusAgrees(focusOld, "the start")
for _, side in ipairs({ "page", "editor" }) do
    local switch = focusSwitch
    if side == "editor" then
        ShowEditor(focusPart)
        switch = assert(ui.unitEditorWidgets[focusRow.key], client .. ": the editor lists no Focus override")
    end
    M.ClearHistory()
    World.FireScript(switch, "OnClick", "LeftButton")
    OneStep(side .. "'s Focus override")
    assert(FocusOn() == not focusOld, client .. ": the " .. side .. "'s Focus override missed " .. FOCUS_KEY)
    FocusAgrees(not focusOld, "the " .. side .. "'s switch")
    UndoOne(side .. "'s Focus override")
    FocusAgrees(focusOld, "the Undo of the " .. side .. "'s switch")
end
-- The group link opens the shared setting without changing the saved group mode. Local dots edit only this group.
local function CheckGroupHealth(scope)
    local db = M.EnsureDB()
    local conf = db["gf_" .. scope]
    conf.enabled, conf.gfBarMode = true, "unified"
    mw.core.GF.InvalidateConfCache()
    local group = assert(M.GroupEditor.Open(scope, "Health"))
    group.body:SetSize(1250, 540)
    group.inspectorPanel:SetSize(380, 2400)
    group:Layout()
    local fallback
    for _, row in ipairs(group.partByKey.Health.settings) do
        if row.savedKey == "gf_" .. scope .. ".healthColorMode" then fallback = row end
    end
    assert(fallback and group:Reveal(scope, "Health", fallback), scope .. ": could not reveal Health color fallback")
    local fallbackWidget = assert(group.currentRows.widgets[fallback.key] or group.unitEditorWidgets[fallback.key],
        scope .. ": missing Health color fallback widget")
    assert(fallbackWidget._msuf2AppliedEnabled == false and not fallbackWidget:IsEnabled(),
        scope .. ": ineffective Health color fallback remained editable")
    local color
    for _, row in ipairs(group.partByKey.Health.settings) do if row.label == "Health bar color" then color = row end end
    assert(group:Reveal(scope, "Health", assert(color)))
    local button = assert(group.colorDots[color])
    assert(button:IsVisible() and button:IsEnabled() and not group.unitEditorWidgets[color.key])
    picked = nil
    World.FireScript(button, "OnClick", "LeftButton")
    assert(picked and #picked == 1 and picked[1]._msuf2ColorLabel == color.label)
    local shared = db.general.unifiedBarR
    local owner = picked[1]
    M.ClearHistory()
    owner:_msuf2BeginColorInteraction()
    owner._msuf2OnColorChanged(.123, .456, .789)
    owner:_msuf2CommitColorInteraction()
    OneStep(scope .. " health color")
    assert(Is({ .123, .456, .789 }, SavedRGB("gf_" .. scope .. ".gfUnified")) and db.general.unifiedBarR == shared)
    UndoOne(scope .. " health color")
    for mode, field in pairs({ dark = "darkBarGray", unified = "unifiedBarB", gradient = "healthGradientLowB", class = "barMode" }) do
        db = M.EnsureDB()
        db.general.barMode, db.general.enableHealthGradient = mode, true
        db["gf_" .. scope].gfBarMode = mode
        mw.core.UF.Config.RefreshSettingsCache()
        group = assert(M.GroupEditor.Open(scope, "Health"))
        group:RefreshSelection()
        mw:RunTimers()
        local route
        for _, entry in ipairs(group.entries) do
            if entry.custom and entry.custom.route then route = group.currentRows.widgets[entry.custom.key] end
        end
        local label = mode == "dark" and "Dark tone in All frames" or "Shared health colors in All frames"
        assert(route and route:IsVisible() and route._msuf2Label:GetText() == label .. " ›", scope .. ": wrong route for " .. mode)
        World.FireScript(route, "OnClick", "LeftButton")
        mw:RunTimers()
        local defaults = assert(M.cache.frame_defaults.editorUI)
        assert(M.activeKey == "frame_defaults" and defaults.scope == "all frames" and defaults.inspectedSetting.savedKey == "general." .. field,
            scope .. ": missed shared " .. field)
        assert(db["gf_" .. scope].gfBarMode == mode, "navigation changed the local mode")
    end
    db = M.EnsureDB()
    db.general.barMode, db["gf_" .. scope].gfBarMode = "class", "DARK"
    mw.core.UF.Config.RefreshSettingsCache()
    group = assert(M.GroupEditor.Open(scope, "Health"))
    group:RefreshSelection()
    mw:RunTimers()
    local route
    for _, entry in ipairs(group.entries) do
        if entry.custom and entry.custom.route then route = group.currentRows.widgets[entry.custom.key] end
    end
    assert(route and route:IsVisible() and route._msuf2Label:GetText() == "Dark tone in All frames ›",
        scope .. ": local Dark Mode did not expose the shared dark tone route")
    World.FireScript(route, "OnClick", "LeftButton")
    mw:RunTimers()
    local defaults = assert(M.cache.frame_defaults.editorUI)
    assert(M.activeKey == "frame_defaults" and defaults.scope == "all frames"
        and defaults.inspectedSetting.savedKey == "general.darkBarGray",
        scope .. ": local Dark Mode route missed the shared dark tone setting")
    assert(db["gf_" .. scope].gfBarMode == "DARK", "local-mode navigation changed the group mode")
    db.general.barMode, db["gf_" .. scope].gfBarMode = "dark", "GLOBAL"
    mw.core.UF.Config.RefreshSettingsCache()
    group = assert(M.GroupEditor.Open(scope, "Health"))
    group:RefreshSelection()
    mw:RunTimers()
    route = nil
    for _, entry in ipairs(group.entries) do
        if entry.custom and entry.custom.route then route = group.currentRows.widgets[entry.custom.key] end
    end
    assert(route and route:IsVisible() and route._msuf2Label:GetText() == "Dark tone in All frames ›",
        scope .. ": GLOBAL mode did not follow and expose the shared dark tone route")
    World.FireScript(route, "OnClick", "LeftButton")
    mw:RunTimers()
    defaults = assert(M.cache.frame_defaults.editorUI)
    assert(M.activeKey == "frame_defaults" and defaults.inspectedSetting.savedKey == "general.darkBarGray",
        scope .. ": GLOBAL route missed the shared dark tone setting")
end
for _, item in ipairs(M.GroupSpecs.SCOPE_VALUES) do CheckGroupHealth(item.value) end
print("menu_colors_editor_link_smoke " .. client .. ": Health loss glow and Power background matches HP written on the page are read by the"
    .. " editor and written in the editor are read by the page, under the row's saved key in one undo step; the bar mode gate of "
    .. #gated .. " rows over " .. modes .. " modes frees each row in its 7.0 mode only, the dark tone also under a frame's own Dark"
    .. " Mode; the power background gate, the Health"
    .. " Gradient gate of " .. #stops .. " rows and the Focus override gate answer the same on both")
