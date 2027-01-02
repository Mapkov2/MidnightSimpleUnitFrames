-- menu_7_parity_restored_smoke.lua <repoRoot> <flavor>
-- The 7.0 controls that menu_7_parity_smoke.lua found missing in the 8.0 editor and that 8.0 restored. Each one is listed on its tab,
-- is painted, writes the saved key it wrote in 7.0 or runs its action, and leads where the 7.0 button led:
-- 1. Target of Target text inline (Target tab, Text settings): the switch, the color, the separator and the custom separator, saved
--    on the Target of Target record; they wait for the Target frame and the switch, as on the 7.0 Target page.
-- 2. Enable Focus (Focus Target tab): listed while Focus Target or Focus is off; turns the Focus parent on first, then Focus Target.
-- 3. Open Icon Skins (All frames: Buffs, Debuffs, Defensive Buffs, Dots on target, External Defensives, Auras) opens the Icon Skins
--    page; Group Frames (All frames: Auras) opens the group editor's Auras part.
-- 4. Global Aura Appearance (every part of the unit and group aura workspaces: Buffs, Debuffs, Custom containers 1-3, Defensive Buffs
--    or Dots on target, Externals) opens that container's shared appearance on All frames.
-- 5. Search: the records of the shipped static index for these controls and for the inline text rows, as the index carries them (page,
--    saved key and view of the 7.0 control), open the editor on their scope and on a part that lists the control.
-- 6. The inline text color: the preview colors the name like the live Target frame, like its own sample without a target, and with the
--    colors of a profile that is only tried on; a sample paint asks the client about no unit.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- Units of part 6; every other token keeps the world's answers. The runtime captures the unit APIs while it loads.
local units, asked = {}, nil
local function UnitInputs(world)
    World.InstallNativeUnitInputs(world)
    local env = world.env
    for api, field in pairs({ UnitExists = "exists", UnitName = "name", UnitIsPlayer = "player", UnitClass = "class",
        UnitReaction = "reaction", UnitIsConnected = "exists", UnitIsDeadOrGhost = "dead" }) do
        local native = env[api]
        env[api] = function(unit, ...)
            if asked and unit ~= "player" then asked[#asked + 1] = api .. " " .. tostring(unit) end
            local held = units[unit]
            if held then return held[field], held[field] end
            if native then return native(unit, ...) end
        end
    end
end
-- Icon Skins' Reset page: the real page, toolbar button and apply. Every value of the section is changed for every icon type, then the page is reset.
do
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    local menu = World.Open(root, client, { keepFlush = true, clientScriptBindings = true, nativeButtonLifecycle = true,
        tocMetadata = true, beforeCore = function(world)
            World.InstallNativeUnitInputs(world)
            local env = world.env
            env.C_EncodingUtil = codec.New() -- the real factory profile: Forever's has an icon border
            env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
                { __index = env.Enum })
        end })
    local m, popup = menu.M, nil
    -- The three slices share one gradient. A different paint on one texture
    -- must be repaired in isolation on the next otherwise identical refresh.
    do
        local theme, env = m.Theme, menu.env
        local owner = env.CreateFrame("Frame", nil, env.UIParent)
        owner:SetSize(102, 24)
        local fill = theme.CreateSuperellipseLayers(owner)
        local base = { .3, .4, .5, .8 }
        local calls = 0
        local function Gradient(self, direction, ...)
            calls = calls + 1
            self.gradientAlpha = { direction, ... }
        end
        fill.L.SetGradientAlpha, fill.M.SetGradientAlpha, fill.R.SetGradientAlpha = Gradient, Gradient, Gradient
        theme.SetFillGradient(fill, base)
        local first = fill.L.gradientAlpha
        assert(first[1] == "VERTICAL" and first[5] == .8 and calls == 3)
        theme.SetFillGradient(fill, base)
        assert(calls == 3, "repainted an unchanged gradient")
        theme.ApplyTextureGradient(fill.M, "HORIZONTAL", base, base, true)
        theme.SetFillGradient(fill, base)
        assert(calls == 5 and fill.M.gradientAlpha[1] == "VERTICAL" and fill.M.gradientAlpha[2] == first[2],
            "one slice kept a stale gradient or invalidated its neighbours")
        base[1] = .7
        theme.SetFillGradient(fill, base, .2, -.1, .5)
        assert(calls == 8 and fill.R.gradientAlpha[2] ~= first[2] and fill.R.gradientAlpha[5] == .4)
        -- The other client path passes one pair of Color objects to all three pieces.
        local oldColor, made = env.CreateColor, 0
        env.CreateColor = function(r, g, b, a)
            made = made + 1
            return { r, g, b, a }
        end
        local function Paint(self, direction, top, bottom)
            calls = calls + 1
            self.firstColor, self.lastColor = top, bottom
            assert(direction == "VERTICAL")
        end
        for _, piece in ipairs({ fill.L, fill.M, fill.R }) do
            piece.SetGradientAlpha, piece.SetGradient = false, Paint
        end
        base[1] = .312345
        theme.SetFillGradient(fill, base)
        theme.SetFillGradient(fill, base)
        fill.R._msuf2TextureMode = nil
        theme.SetFillGradient(fill, base)
        env.CreateColor = oldColor
        local colors = theme.controlGradientScale == 0 and 1 or 2
        assert(made == colors and calls == 12 and fill.L.firstColor == fill.M.firstColor and fill.M.lastColor == fill.R.lastColor,
            "a shared gradient rebuilt its colors or repainted unchanged slices")
        owner:Hide()
    end
    menu.env.StaticPopup_ShowCustomGenericConfirmation = function(data) popup = data end
    local catalog = menu.core.MSUF_Auras3.IconSkins
    local list, builds = catalog.List, 0
    catalog.List = function() builds = builds + 1 return list() end
    assert(menu:OpenNativePage("icon_skins") ~= false)
    menu:RunTimers()
    local ui = m.cache.icon_skins.skinsUI
    do
        -- One style per product, every icon painted. An unchanged refresh must
        -- leave both the strip and the gallery anchored where they are.
        local engine, reads, paints, anchors = menu.core.MSUF_Auras3, 0, 0, 0
        local style, paint = m.AurasPage.ProductIconStyle, engine.ApplyIconStyleSkinned
        local sample, tile = ui.samples[1], ui.filteredTiles[1]
        local icon = sample.icons[1]
        local iconPoint, tilePoint = icon.SetPoint, tile.SetPoint
        local total = 0
        for _, group in ipairs(ui.samples) do total = total + #group.icons end
        m.AurasPage.ProductIconStyle = function(...) reads = reads + 1 return style(...) end
        engine.ApplyIconStyleSkinned = function(...) paints = paints + 1 return paint(...) end
        icon.SetPoint = function(...) anchors = anchors + 1 return iconPoint(...) end
        tile.SetPoint = function(...) anchors = anchors + 1 return tilePoint(...) end
        ui.Refresh()
        icon.SetPoint, tile.SetPoint = iconPoint, tilePoint
        m.AurasPage.ProductIconStyle, engine.ApplyIconStyleSkinned = style, paint
        assert(paints == total and reads == #ui.samples and anchors == 0,
            ("skin refresh used %d styles, %d paints and %d anchors for %d rows / %d icons")
                :format(reads, paints, anchors, #ui.samples, total))
        local all = ui.tileCount
        ui.familyBar.buttons[2]:Click("LeftButton")
        assert(ui.tileCount > 0 and ui.tileCount < all, "gallery did not filter the current rows")
        for i = 1, ui.tileCount do
            local item = ui.filteredTiles[i]
            assert(item:IsShown() and (item.family == "Shadow" or item.skinId == "CUSTOM"))
        end
        ui.familyBar.buttons[1]:Click("LeftButton")
        assert(ui.tileCount == all and ui.filteredTiles[1] == tile, "gallery lost tiles after filtering")
    end
    ui.Show("look")
    menu:RunTimers()
    catalog.List = list
    assert(builds <= 1, "rebuilt the skin catalog " .. builds .. " times on open")
    local A3, model = menu.core.MSUF_Auras3, m.AurasParts.Model
    local SAVED = { "styleBorderEnabled", "styleBorderStyle", "styleBorderThickness", "styleBorderColor", "styleShadowEnabled",
        "styleShadowSize", "styleShadowColor" }
    local DRAWN = { "borderEnabled", "borderStyle", "borderThickness", "borderR", "borderG", "borderB", "borderA", "shadowEnabled",
        "shadowSize", "shadowR", "shadowG", "shadowB", "shadowA" }
    local function Shared() return m.EnsureDB().auras3.shared end
    local function Text(value)
        return type(value) == "table" and table.concat({ value[1], value[2], value[3], value[4] }, "/") or tostring(value)
    end
    local function Widget(id)
        for _, field in ipairs(m.cache.icon_skins.skinsUI.custom.fields) do
            local widget = field.widget
            local control = widget._msuf2ControlId or (widget._msuf2CommandAction or {}).controlId
            if control == "menu2.icon_skins.icon_skins.custom-look." .. id then return widget end
        end
        error("the page has no " .. id)
    end
    -- What the profile holds, the compiled icon style and the page's controls.
    local function Look()
        local look = {}
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            local drawn = A3.IconStylePreviewForKind(kind)
            look[kind .. " shape"] = model.ReadSharedAppearanceIconShape(kind)
            for _, key in ipairs(SAVED) do look[kind .. " " .. key] = Text(model.ReadSharedAppearanceValue(kind, key)) end
            for _, key in ipairs(DRAWN) do look[kind .. " drawn " .. key] = Text(drawn[key]) end
        end
        look["border switch"] = tostring(Widget("border-enabled"):GetChecked() == true)
        look["shadow switch"] = tostring(Widget("shadow-enabled"):GetChecked() == true)
        look["thickness slider"] = Text(Widget("border-thickness"):GetValue())
        return look
    end
    local wrong = {}
    local function Same(where, want)
        local now = Look()
        for name, value in pairs(want) do
            if now[name] ~= value then wrong[#wrong + 1] = ("%s: %s is %s, not %s"):format(where, name, now[name], value) end
        end
    end
    local function Toggle(id)
        Widget(id):Click("LeftButton")
        menu:RunTimers()
    end
    local function Slide(id, value)
        local slider = Widget(id)
        slider:SetValue(value)
        World.FireScript(slider, "OnValueChanged", value, true)
        World.FireScript(slider, "OnMouseUp", "LeftButton")
        menu:RunTimers()
    end
    local function Reset()
        popup = nil
        m.frame.status.resetPageButton:Click("LeftButton")
        menu:RunTimers()
        assert(popup, "the Icon Skins reset asks nothing")
        popup.callback()
        menu:RunTimers()
    end

    local new, border = Look(), client == "Forever"
    for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
        assert(new[kind .. " styleBorderEnabled"] == tostring(border) and new[kind .. " styleShadowEnabled"] == "false",
            kind .. ": not the border and shadow of a new " .. client .. " profile")
    end
    if not border then Toggle("border-enabled") end
    Toggle("shadow-enabled")
    Widget("border-style")._msuf2OnValueChanged("SHADOW")
    menu:RunTimers()
    Slide("border-thickness", 5)
    Slide("border-alpha", 60)
    Slide("shadow-size", 9)
    Slide("shadow-alpha", 30)
    if border then Toggle("border-enabled") end
    -- The color picker's writes, and a type with a border of its own from its All frames part.
    model.WriteAllSharedAppearanceColor("styleBorderColor", { 0, 0, 0, 1 }, 1, 0.5, 0.25)
    model.WriteAllSharedAppearanceColor("styleShadowColor", { 0, 0, 0, 0.8 }, 0.25, 0.5, 1)
    model.WriteSharedAppearanceValue("debuff", "styleBorderThickness", 7)
    model.WriteAllSharedAppearanceIconShape("CIRCLE")
    -- Settings of other pages in the same saved tables.
    Shared().buffGroupIconSize, m.EnsureDB().auras3.perUnit.player.layout.buffGroupIconSize = 43, 41
    m.IconSkinsPage.Apply()
    menu:RunTimers()
    m.SyncExternalHistoryState()
    local own, steps = Look(), m.GetHistoryState().undoCount
    for name, value in pairs(new) do assert(own[name] ~= value, name .. " was not edited") end

    Reset()
    Same("Reset page", new)
    if not popup.text_arg1:find("border and shadow", 1, true) then wrong[#wrong + 1] = "the question does not name border and shadow" end
    assert(m.GetHistoryState().undoCount == steps + 1, "the reset is not one undo step")
    assert(m.Undo(), "the reset cannot be undone")
    menu:RunTimers()
    Same("Undo", own)
    assert(m.Redo(), "the reset cannot be redone")
    menu:RunTimers()
    Same("Redo", new)
    Reset()
    Same("a second Reset", new)
    assert(Shared().buffGroupIconSize == 43 and m.EnsureDB().auras3.perUnit.player.layout.buffGroupIconSize == 41,
        "the Icon Skins reset took settings of other pages")
    -- No factory profile gives External Defensives a shadow: they follow Buffs again. Forever's gives them a border of their own.
    model.WriteSharedAppearanceValue("buff", "styleShadowSize", 3)
    local follows = model.ReadSharedAppearanceValue("externals", "styleShadowSize")
    if follows ~= 3 then wrong[#wrong + 1] = "External Defensives keep shadow size " .. tostring(follows) end
    table.sort(wrong)
    assert(#wrong == 0, "Icon Skins\n" .. table.concat(wrong, "\n"))
    -- A caller owns its public list. Menu choices must follow later catalog edits.
    local page = m.IconSkinsPage
    local public = catalog.List()
    public[1].text = "changed"
    assert(page.ProductValues("buff")[2].text ~= "changed")
    local function Last()
        local items = page.ProductValues("buff")
        return items[#items]
    end
    assert(catalog.Register("TEST_SKIN", { layers = {}, text = "First" }))
    assert(Last().text == "First")
    catalog.AssignFamilies({ { "TEST_", "Metal" } })
    assert(Last().family == "Metal")
    assert(catalog.Register("TEST_SKIN", { layers = {}, text = "Replaced" }))
    assert(Last().text == "Replaced")
    local shape = "RECTANGLE"
    assert(page.RegisterArea({ key = "testShape", group = "Test", label = "Test", shape = function() return shape end,
        read = function() return "DEFAULT" end, write = function() return false end }))
    local function OffersTestSkin()
        for _, item in ipairs(page.ProductValues("testShape")) do
            if item.value == "TEST_SKIN" then return true end
        end
        return false
    end
    assert(OffersTestSkin(), "fixed square area cannot find its skin")
    shape = "CIRCLE"
    assert(not OffersTestSkin(), "fixed area reused choices for its former shape")
    shape = "RECTANGLE"
    assert(OffersTestSkin(), "fixed area did not recover its square choices")
    local label = page.ProductValues("buff")[1].text
    page.SelectDefault("TEST_SKIN")
    assert(page.ProductValues("buff")[1].text ~= label, "default skin label stayed stale")
end
local mw = World.Open(root, client, { open = false, keepFlush = true, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = UnitInputs })
local M = mw.M
local GLOBAL = "all frames"
-- Cold launcher work belongs to the window. Opening a real editor below must
-- still populate every row without relying on prebuilt unit or group catalogs.
do
    local scope, decodes = M.EditorCatalog.Scope, 0
    M.EditorCatalog.Scope = function(...) decodes = decodes + 1 return scope(...) end
    for _ = 1, 200 do
        if M.PrepareLauncherWindow() then break end
    end
    M.EditorCatalog.Scope = scope
    assert(M.frame and not M.frame:IsShown(), "launcher did not finish its hidden window")
    assert(decodes == 0, "launcher decoded " .. decodes .. " unrequested editor scopes")
end
assert(mw:OpenNativePage("home") ~= false)
mw:RunTimers()
local db = mw.env.MSUF_DB

-- The editor open on a tab (a unit's, "all frames" or a group's "gf_<group>"), tall enough that every row of a part is painted at once.
local function Editor(scope)
    assert(M.Open("home") and mw.env.MSUF_DB == db, "the profile table changed under the test")
    mw:RunTimers()
    local group = scope:match("^gf_(.+)$")
    local ui = assert(group and M.GroupEditor.Open(group) or not group and M.EditorPilot.Open(scope), "no editor on " .. scope)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 6000)
    ui:Layout()
    mw:RunTimers()
    return ui
end
-- The painted row of a control in a part: its setting and widget.
local function Row(ui, part, control)
    assert(ui:SelectPart(part, true, nil, "all"), "no part " .. part .. " on " .. ui.scope)
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
    for _, entry in ipairs(ui.entries) do
        local setting = entry.setting
        if setting and setting.control == control then
            return setting, assert(ui.unitEditorWidgets[setting.key], control .. " is listed on " .. ui.scope .. " but not painted")
        end
    end
    error(control .. " is not a row of " .. part .. " on " .. ui.scope)
end
local function Click(widget)
    World.FireScript(widget, "OnClick", "LeftButton")
    mw:RunTimers()
end
-- The catalog files the rows of a tab's own 7.0 page under the unit whose key they write, and lists them on the tab of their page too
-- (tools/editor_catalog.py add_page_rows): the tab holds the same rows (control, saved key, kind, section, label, group, part and
-- factory value) as the donor tab, and the editor lists them. The rows of `scope`'s page in a tab's catalog scope, by control.
local function PageRows(tab, scope, foreign)
    local rows = {}
    for _, source in ipairs(M.EditorCatalog.Scope("Unit frames", tab)) do
        for _, group in ipairs(source.groups) do
            for _, row in ipairs(group.rows) do
                if row.page == "uf_" .. scope and row.key:find(foreign) then rows[row.control] = { row = row, group = group.id, part = source.id } end
            end
        end
    end
    return rows
end
-- Returns how many rows there are; a row on one side only fails. `labels` names the label the editor gives a row where it differs.
local function MatchesCatalog(ui, scope, donor, foreign, labels)
    local wanted, own, listed, count = PageRows(donor, scope, foreign), PageRows(scope, scope, foreign), {}, 0
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.savedKey:find(foreign) then listed[setting.control] = setting end
        end
    end
    for control, want in pairs(wanted) do
        local row, held = want.row, assert(own[control], control .. " is filed under " .. donor .. " but not listed on the " .. scope .. " tab's catalog")
        assert(held.row.key == row.key and held.row.kind == row.kind and held.row.section == row.section and held.row.label == row.label
            and held.group == want.group and held.part == want.part and held.row.factoryValue == row.factoryValue,
            control .. " is listed on " .. scope .. " differently from the " .. donor .. " tab")
        local setting = assert(listed[control], control .. " is in the catalog of " .. scope .. " but the editor does not list it")
        assert(setting.savedKey == row.key and setting.kind == row.kind and setting.section == row.section and setting.group == want.group
            and setting.label == (labels and labels[control] or M.UnitEditorRows.SwitchLabel(row)) and setting.scalarReset == row.scalarReset
            and setting.factoryValue == row.factoryValue, control .. " is listed by the editor of " .. scope .. " differently from the catalog")
        count = count + 1
    end
    for control in pairs(listed) do assert(wanted[control], control .. " is listed on " .. scope .. " but the catalog files no such row") end
    return count
end

-- 1. Target of Target text inline, on the Target tab.
do
    local INLINE = { show_target_of_target = "showToTInTargetName", color = "totInlineColorMode", separator = "totInlineSeparator",
        custom_separator = "totInlineCustomSeparator" }
    local VALUE = { showToTInTargetName = true, totInlineColorMode = "TARGET_NAME", totInlineSeparator = "__CUSTOM__",
        totInlineCustomSeparator = "#" }
    db.target, db.targettarget = db.target or {}, db.targettarget or {}
    db.target.enabled, db.targettarget.enabled, db.targettarget.showToTInTargetName = true, true, false
    db.targettarget.totInlineSeparator = "|"
    local ui = Editor("target")
    assert(MatchesCatalog(ui, "target", "targettarget", "^targettarget%.") == 4, "the Target tab does not list the four inline text rows")
    local rows = {}
    for name, field in pairs(INLINE) do
        local setting, widget = Row(ui, "Text settings", "menu2.uf_target.unit.inline_text." .. name)
        local action = assert(widget._msuf2CommandAction, name .. " has no command")
        assert(action.settingKey == "targettarget." .. field, name .. " writes " .. tostring(action.settingKey))
        rows[name] = { setting = setting, action = action }
    end
    local function Live(name)
        local row = rows[name]
        Row(ui, "Text settings", row.setting.control)
        return ui.unitEditorWidgets[row.setting.key]._msuf2AppliedEnabled ~= false
    end
    -- The color and the separator wait for the switch, the custom text also for the Custom separator choice.
    assert(Live("show_target_of_target") and not Live("color") and not Live("separator") and not Live("custom_separator"),
        "the inline rows are not gated by the switch")
    rows.show_target_of_target.action.set(true)
    assert(db.targettarget.showToTInTargetName == VALUE.showToTInTargetName, "the switch did not save showToTInTargetName")
    assert(Live("color") and Live("separator") and not Live("custom_separator"), "the switch does not free the color and separator")
    rows.color.action.set(VALUE.totInlineColorMode)
    assert(db.targettarget.totInlineColorMode == VALUE.totInlineColorMode, "the color did not save totInlineColorMode")
    rows.separator.action.set(VALUE.totInlineSeparator)
    assert(db.targettarget.totInlineSeparator == VALUE.totInlineSeparator, "the separator did not save totInlineSeparator")
    assert(Live("custom_separator"), "the Custom separator choice does not free the custom text")
    rows.custom_separator.action.set(VALUE.totInlineCustomSeparator)
    assert(db.targettarget.totInlineCustomSeparator == VALUE.totInlineCustomSeparator, "the custom text did not save totInlineCustomSeparator")
    -- The rows set what the Target frame shows: with the Target frame off every one is greyed, with Target of Target off none is.
    db.targettarget.enabled = false
    assert(Live("show_target_of_target") and Live("color") and Live("custom_separator"), "Target of Target off greys an inline row")
    db.target.enabled = false
    for name in pairs(INLINE) do
        assert(not Live(name), name .. " stays live with the Target frame off")
    end
end

-- 2. Enable Focus on the Focus Target tab (Classic Era has no Focus): listed while Focus Target or Focus is off, not while both are on.
if client ~= "Vanilla" then
    local ENABLE = "menu2.uf_focustarget.unit.basics.enable_now"
    db.focus, db.focustarget = db.focus or {}, db.focustarget or {}
    db.focus.enabled, db.focustarget.enabled = false, false
    local ui = Editor("focustarget")
    assert(MatchesCatalog(ui, "focustarget", "focus", "^focus%.", { [ENABLE] = "Enable Focus" }) == 1,
        "the Focus Target tab does not list the Enable button")
    local setting, button = Row(ui, ui.mod.spec.global, ENABLE)
    assert(button:IsShown() and setting.label == "Enable Focus" and button._msuf2Label:GetText() == "Enable Focus",
        "the Enable Focus button of Focus Target is not shown")
    Click(button)
    assert(db.focus.enabled == true and db.focustarget.enabled == true, "Enable did not turn Focus and Focus Target on")
    assert(mw.M.Undo(), "Enable Focus did not create an undo step")
    assert(db.focus.enabled == false and db.focustarget.enabled == false,
        "one Undo did not restore both Focus and Focus Target")
    mw:RunTimers()
    assert(mw.core.UF.Config.GetSpec("focus").enabled == false, "Undo of Enable Focus did not reach the Focus frame")
    local function Listed(focus, focusTarget)
        db.focus.enabled, db.focustarget.enabled = focus, focusTarget
        local tab = Editor("focustarget")
        assert(tab:SelectPart(tab.mod.spec.global, true, nil, "all"))
        tab:RefreshSelection()
        World.OpenSections(tab)
        mw:RunTimers()
        for _, entry in ipairs(tab.entries) do
            if entry.setting and entry.setting.control == ENABLE then return true end
        end
        return false
    end
    assert(not Listed(true, true), "the Enable Focus button is listed while Focus and Focus Target are on")
    assert(Listed(true, false) and Listed(false, true) and Listed(false, false), "the Enable Focus button is not listed while one is off")
end

-- The menu check must recognize editor sources without hiding missing registrations.
do
    local env = mw.env
    local function MenuCheck()
        local lines, previous = {}, env.print
        env.print = function(line) lines[#lines + 1] = line end
        env.SlashCmdList.MSUFMENUCHECK("")
        env.print = previous
        return table.concat(lines, "\n")
    end
    M.navButtons.gf_layout:Click()
    mw:RunTimers()
    assert(M.activeKey == "looks_groups", "Group Frames navigation failed")
    local report = MenuCheck()
    assert(not report:find("nav item 'gf_layout'", 1, true), "menu check rejected Group Frames")
    assert(not report:find("nav item 'uf_player'", 1, true), "menu check rejected Unit Frames")
    assert(not report:find("alias 'target'", 1, true), "menu check rejected the target alias")
    assert(not report:find("icon grid entry 'uf_target'", 1, true), "menu check rejected the target icon")
    assert(M.activeKey == "looks_groups", "menu check changed pages")
    env.SlashCmdList.MSUF2OPTIONS("target")
    mw:RunTimers()
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == "target")

    local sources = M.editorSources
    local group, target = assert(sources.gf_layout), assert(sources.uf_target)
    sources.gf_layout, sources.uf_target = nil, nil
    local missing = MenuCheck()
    sources.gf_layout, sources.uf_target = group, target
    assert(missing:find("nav item 'gf_layout'", 1, true))
    assert(missing:find("alias 'target' points to unknown page 'uf_target'", 1, true))
    assert(missing:find("icon grid entry 'uf_target'", 1, true))
    assert(not missing:find("nav item 'home'", 1, true))
end
-- Priority uses the preview column for the hotkey and pins. Party needs the interactive preview hint back.
do
    local ui = Editor("gf_priority")
    ui.mod.adapter.OnShow(ui)
    mw:RunTimers()
    local function Priority()
        assert(ui.scope == "priority" and ui.inspectedKey == "Whole group" and ui.priorityTools.binding:IsVisible())
        -- The shared fixture reports a FontString's own shown flag even while its parent is hidden.
        local chip = ui.homesHintChip
        assert(not chip or not chip:IsShown(), "preview hint over Priority hotkey")
        assert(not ui.homesHint or chip and ui.homesHint:GetParent() == chip, "Priority hint detached from its chip")
    end
    local function Party()
        assert(ui:SetScope("party"))
        mw:RunTimers()
        assert(ui.groupBox:IsVisible() and not ui.priorityTools:IsVisible(), "Party preview missing")
        local chip = assert(ui.homesHintChip, "Party preview hint missing")
        assert(chip:IsShown() and ui.homesHint:GetParent() == chip and ui.homesHint:IsShown(), "Party preview hint hidden")
    end
    Priority()
    Party()
    assert(ui:SetScope("priority"))
    mw:RunTimers()
    ui:RefreshSelection()
    mw:RunTimers()
    Priority()
    Party()
end

-- 3. The Icon Skins button of the shared aura pages, on All frames: Icon Skins on every appearance part. The Group Frames button is
-- gone (PLAN-B.md:76: it wrote nothing, Group Frames are in the frame list); its page key still opens the group editor's Auras.
local function Leads(scope, part, control, label, goes)
    local ui = Editor(scope)
    local setting, button = Row(ui, part, control)
    assert(setting.label == label and setting.kind == "button", control .. " on " .. scope .. " is not the " .. label .. " button")
    Click(button)
    assert(goes(), ("%s on %s / %s leads to %s"):format(label, scope, part, tostring(M.activeKey)))
end
-- The part names of a tab.
local function PartNames(scope)
    local names = {}
    for _, part in ipairs(Editor(scope).parts) do names[part.key] = part end
    return names
end
local SKINS = ".auras.style.appearance.icon-skin.open"
local skinParts = {}
for key, part in pairs(PartNames(GLOBAL)) do
    if part.appearanceKind or key == "Auras" then skinParts[#skinParts + 1] = key end
end
assert(#skinParts == 1 and skinParts[1] == "Auras", "All frames consolidates appearance into Auras, got " .. #skinParts)
Leads(GLOBAL, "Auras", "menu2.auras3_styling" .. SKINS, "Open Icon Skins", function() return M.activeKey == "icon_skins" end)
-- A global border or shadow still applies when only one aura kind has no skin.
do
    local skins, model = M.IconSkinsPage, M.AurasParts.Model
    local function Guidance(reason)
        assert(reason and reason:find("Glossy Shadow", 1, true) and reason:find("Where it is used", 1, true)
            and reason:find("No skin keeps", 1, true) and not reason:find("Set Icon Skin to No skin", 1, true), reason)
    end
    local function Inspect(unskinned, switches, mode)
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            if mode == "explicit" then assert(skins.ProductSkin(kind) == (kind == unskinned and "CUSTOM" or "SHADOW1"), kind) end
            assert(skins.SkinDraws(kind) == (kind ~= unskinned), kind)
        end
        local ui = Editor(GLOBAL)
        Row(ui, "Auras", "menu2.auras3_styling" .. SKINS)
        local count = 0
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            if s and s.globalAuraStyle and s.control:find(".appearance.icon-style.", 1, true) then
                local widget = assert(ui.unitEditorWidgets[s.key])
                local enabled = unskinned ~= nil and (s.kind == "toggle" or switches)
                assert(widget:IsVisible() and widget:IsEnabled() == enabled, s.label .. " with unskinned " .. tostring(unskinned))
                local reason = widget._msuf2DisabledReason
                if type(reason) == "function" then reason = reason() end
                if not unskinned then Guidance(reason)
                elseif enabled then assert(not reason, s.label)
                else assert(reason and not reason:find("Glossy Shadow", 1, true), s.label) end
                count = count + 1
            end
        end
        assert(count == 7)
    end
    local function Check(unskinned, switches, mode)
        skins.SelectDefault("SHADOW1")
        if mode == "explicit" then
            skins.SelectDefault("CUSTOM")
            for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do skins.SelectProduct(kind, "SHADOW1") end
            assert(skins.DefaultSkin() == "CUSTOM")
        elseif mode == "shape" then
            model.WriteSharedAppearanceIconShape(unskinned, "CIRCLE")
            assert(skins.EffectiveSkin(unskinned) == "SHADOW1")
        elseif unskinned then
            skins.SelectProduct(unskinned, "CUSTOM")
            if unskinned == "buff" then skins.SelectProduct("externals", "DEFAULT") end
        end
        model.WriteAllSharedAppearanceBool("styleBorderEnabled", switches)
        model.WriteAllSharedAppearanceBool("styleShadowEnabled", switches)
        mw:RunTimers()
        Inspect(unskinned, switches, mode)
    end
    Check("debuff", true)
    Check("debuff", false)
    Check("buff", true)
    Check(nil, true)
    Check("debuff", true, "shape")
    Check(nil, true, "explicit")
    skins.SelectDefault("CUSTOM")
    mw:RunTimers()
    Inspect(nil, true, "explicit")
    assert(mw:OpenNativePage("icon_skins") ~= false)
    mw:RunTimers()
    local look = M.cache.icon_skins.skinsUI
    look.Show("look")
    mw:RunTimers()
    local reason = look.custom.fields[2].widget._msuf2DisabledReason
    Guidance(type(reason) == "function" and reason() or reason)
    skins.SelectProduct("debuff", "CUSTOM")
    mw:RunTimers()
    Inspect("debuff", true, "explicit")
    skins.SelectDefault("SHADOW1")
    skins.SelectDefault("CUSTOM")
    model.WriteAllSharedAppearanceBool("styleBorderEnabled", false)
    model.WriteAllSharedAppearanceBool("styleShadowEnabled", false)
    mw:RunTimers()
end
for _, part in ipairs(Editor(GLOBAL).parts) do
    for _, setting in ipairs(part.settings) do
        assert(setting.control ~= "menu2.auras3_custom.auras.moved-page.open.gf-auras", "All frames still lists the Group Frames button")
    end
end
-- Explicit group shortcuts switch tabs. The generic layout keeps the selected group.
do
    local function CheckGroup(scope, command)
        mw:RunTimers()
        mw:RunTimers()
        local ui = assert(M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI, command)
        assert(ui.scope == scope and M.GroupEditor.CurrentScope() == scope, command .. " expected " .. scope .. ", got " .. tostring(ui.scope))
        assert(ui.groupBox:IsVisible() and M.EditorPreview.Attached(ui.groupBox, scope), command .. " preview")
    end
    assert(M.Open("party"))
    CheckGroup("party", "M.Open(party)")
    for _, key in ipairs({ "MSUF2OPTIONS", "MSUFOPTIONS" }) do
        local slash = assert(mw.env.SlashCmdList[key])
        slash("raid")
        CheckGroup("raid", key .. " raid")
        slash("group")
        CheckGroup("raid", key .. " group")
        slash("party")
        CheckGroup("party", key .. " party")
    end
end

assert(M.EditorPilot.Navigate("gf_auras"))
mw:RunTimers()
assert(M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI.inspectedKey == "Auras", "gf_auras no longer opens the group Auras")

-- 4. Global Aura Appearance, on every part of a tab with an aura workspace: opens the single global Auras part on Frame Defaults.
local WORKSPACE = { Buffs = { "Auras", "buff" }, Debuffs = { "Auras", "debuff" }, Externals = { "Auras", "buff" },
    ["Defensive Buffs"] = { "Auras" }, ["Dots on target"] = { "Auras" } }
local CUSTOM = { { "Custom container 1", "buff" }, { "Custom container 2", "debuff" }, { "Custom container 3", "buff" } }
local function Opened(part)
    return function()
        local ui = M.cache.frame_defaults and M.cache.frame_defaults.editorUI
        return M.activeKey == "frame_defaults" and ui.scope == GLOBAL and ui.inspectedKey == part
    end
end
local covered = {}
local function Appearance(scope, control)
    local names = PartNames(scope)
    for key, target in pairs(WORKSPACE) do
        if names[key] then
            covered[key] = true
            if target[2] then M.SetMenuStateValue("auraStyleGFLane", target[2] == "buff" and "debuff" or "buff") end
            Leads(scope, key, control, "Global Aura Appearance", Opened(target[1]))
            assert(not target[2] or M.auraStyleGFLane == target[2], key .. " on " .. scope .. " did not make its lane current")
        end
    end
    for _, custom in ipairs(CUSTOM) do
        if names[custom[1]] then
            covered[custom[1]] = true
            M.SetMenuStateValue("auraStyleGFLane", custom[2])
            Leads(scope, custom[1], control, "Global Aura Appearance", Opened("Auras"))
        end
    end
end
local seen = 0
for _, unit in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
    if M.editorSources["uf_" .. unit] and M.SupportsFrameScope(unit) and M.AuraLists.Supports(unit, "Buffs") then
        Appearance(unit, "menu2.uf_" .. unit .. ".auras.unit-workspace.open-aura-style")
        seen = seen + 1
    end
end
for _, group in ipairs({ "party", "raid", "mythicraid" }) do
    local ui = M.GroupEditor.Open(group)
    if ui and ui.scope == group then
        Appearance("gf_" .. group, "menu2.gf_auras.auras.group-workspace.open-aura-style")
        seen = seen + 1
    end
end
assert(seen >= 4, "too few tabs with an aura workspace: " .. seen)
for _, key in ipairs({ "Buffs", "Debuffs", "Externals", "Defensive Buffs", "Dots on target", "Custom container 1", "Custom container 2",
    "Custom container 3" }) do
    assert(covered[key], "no tab with a " .. key .. " part was tested")
end

-- 5. The search records of the shipped static index. The index holds none for Open Icon Skins and Group Frames today: a rebuilt index
-- that has them is searched here too.
local SEARCHED = { link = "%.open%-aura%-style$", skins = "icon%-skin%.open$", groups = "moved%-page%.open%.gf%-auras$",
    inline = "^menu2%.uf_target%.unit%.inline_text%.", enable = "^menu2%.uf_focustarget%.unit%.basics%.enable_now$" }
local function IndexTargets()
    local index, guard, targets = M.Search.StaticIndex, 0, {}
    while not index.Advance(1e12) do
        guard = guard + 1
        assert(guard < 100000, "the static index did not finish")
    end
    for _, record in ipairs(index.GetRecords()) do
        local target = record.exactTarget
        for family, pattern in pairs(SEARCHED) do
            if target and (target.controlId or ""):find(pattern) then
                targets[family] = targets[family] or {}
                targets[family][#targets[family] + 1] = target
            end
        end
    end
    return targets
end
-- A cold editor has no width until its first layout, which paints the row the search selected: that answer counts as found. A laid out
-- editor opens a link row's tool, which leads where the button leads (All frames).
local function Finds(target, family)
    assert(M.Open("home"))
    mw:RunTimers()
    local ok, why = M.EditorPilot.RevealResult(target.pageKey, target)
    mw:RunTimers()
    local ui = (M.activeKey == "uf_editor" or M.activeKey == "gf_editor" or M.activeKey == "frame_defaults") and M.cache[M.activeKey].editorUI
    local what = ("the search record of %s (page %s, key %s)"):format(target.controlId, target.pageKey, tostring(target.settingKey))
    assert(ok == true or why == "layout", what .. " finds nothing: " .. tostring(why))
    if family == "skins" and M.activeKey == "icon_skins" then return end
    if family == "groups" and M.activeKey == "gf_editor" and ui and ui.inspectedKey == "Auras" then return end
    local scope = target.pageKey:match("^uf_(%a+)$") or (target.prepareValue or ""):match("^(%a+)_")
    assert(ui and (ui.scope == scope or family == "link" and ui.scope == GLOBAL), what .. " opened the editor on " .. tostring(ui and ui.scope))
    local lists = false
    for _, row in ipairs(ui.partByKey[ui.inspectedKey] and ui.partByKey[ui.inspectedKey].settings or {}) do
        lists = lists or row.control == target.controlId
    end
    assert(lists or family == "link" and ui.scope == GLOBAL, what .. " opened a part that does not list the control: " .. tostring(ui.inspectedKey))
end
db.focus, db.focustarget = db.focus or {}, db.focustarget or {}
db.focus.enabled, db.focustarget.enabled = false, false
db.target.enabled, db.targettarget.enabled = true, true
local found = {}
for family, targets in pairs(IndexTargets()) do
    for _, target in ipairs(targets) do
        if M.SupportsSearchTarget(target.pageKey, target.settingKey, target.prepareKind, target.prepareValue) then
            found[family] = (found[family] or 0) + 1
            Finds(target, family)
        end
    end
end
assert(found.link and found.inline, "the static index holds no searchable record of the aura workspace link or the inline text rows")
assert(client == "Vanilla" or found.enable, "the static index holds no searchable record of the Enable Focus button")
-- Spell tiles accept list drops only inside the grid. The preview is a separate destination.
do
    local gf, env = mw.core.GF, mw.env
    local party, spells = gf.GetConf("party"), gf.SpellIndicators
    local cfg, spec = party.spellIndicators
    for key, list in pairs(spells.TrackableAuras) do
        if spells.SpecInfo[key] and #list >= 2 and (not spec or key < spec) then spec = key end
    end
    party.enabled, cfg.enabled, cfg.spec = true, true, assert(spec)
    local _, grid = Row(Editor("gf_party"), "Spell indicators", "menu2.gf_auras.group.spell.tile.slot.1")
    local first, second = grid._tiles[1]._auraName, assert(grid._tiles[2]._auraName)
    assert(grid._tiles[1]._specKey == spec and not (cfg.sortOrder and cfg.sortOrder[spec]))
    grid.left, grid.bottom = 750, 460
    for _, box in ipairs(M._gfNativePreviews) do
        if box:IsVisible() and box._mock then box._mock.left, box._mock.bottom = 140, 440 end
    end
    local x, y, held
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function(button) return held and button == "LeftButton" end
    local function Drag(cx, cy)
        local tile, scale = grid._tiles[1], grid:GetEffectiveScale()
        local half = tile:GetWidth() / 2
        x, y, held = (grid:GetLeft() + half) * scale, (grid:GetTop() - half) * scale, true
        World.FireScript(tile, "OnMouseDown", "LeftButton")
        x = x + 20
        World.FireScript(tile, "OnUpdate", 0.016)
        assert(tile._dragged and tile.moving, "spell drag did not start")
        tile:ClearAllPoints()
        tile.left, tile.bottom = cx - half, cy - half
        grid.mouseOver = cx >= grid:GetLeft() and cx <= grid:GetRight() and cy >= grid:GetBottom() and cy <= grid:GetTop()
        x, y, held = cx * scale, cy * scale, false
        World.FireScript(tile, "OnMouseUp", "LeftButton")
        mw:RunTimers()
        assert(not tile.moving and not tile:GetScript("OnUpdate"))
    end
    M.SyncExternalHistoryState()
    local before = M.GetHistoryState()
    Drag(grid:GetRight() + 90, grid:GetBottom() - 90)
    local after = M.GetHistoryState()
    assert(not (cfg.sortOrder and cfg.sortOrder[spec]), "outside drop saved a spell order")
    assert(after.undoCount == before.undoCount and after.redoCount == before.redoCount, "outside drop changed history")
    local point, parent, _, dx, dy = grid._tiles[1]:GetPoint()
    assert(grid._tiles[1]._auraName == first and point == "TOPLEFT" and parent == grid and dx == 0 and dy == 0,
        "cancelled spell did not return to its slot")
    local sx, sy = grid._tiles[1]._grid:SlotPosition(2)
    local half = grid._tiles[1]:GetWidth() / 2
    Drag(grid:GetLeft() + sx + half, grid:GetTop() + sy - half)
    assert(cfg.sortOrder[spec][1] == second and cfg.sortOrder[spec][2] == first and grid._tiles[1]._auraName == second)
    assert(M.GetHistoryState().undoCount == before.undoCount + 1, "list drop should add one undo step")
end
-- Both global pickers show Buffs even when a saved Debuff border differs.
do
    local model = mw.core.MSUF_Auras3.MenuModel
    local function Mixed()
        model.WriteAllSharedAppearanceBool("styleBorderEnabled", true)
        model.WriteAllSharedAppearanceBorderStyle("SOLID")
        model.WriteSharedAppearanceBorderStyle("debuff", "SHADOW")
        mw:RunTimers()
        assert(model.ReadSharedAppearanceBorderStyle("debuff") == "SHADOW")
    end
    local function Unskinned()
        Mixed()
        local skins = M.IconSkinsPage
        -- Selecting No skin alone preserves explicit per-product overrides.
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            if skins.ProductSkin(kind) ~= "DEFAULT" then skins.SelectProduct(kind, "DEFAULT") end
        end
        skins.SelectDefault("CUSTOM")
        mw:RunTimers()
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            assert(not skins.SkinDraws(kind) and model.ReadSharedAppearanceBool(kind, "styleBorderEnabled", false), kind)
        end
    end
    local function Pick(widget, value, page)
        assert(widget:IsVisible(), page .. " border hidden before " .. value)
        assert(widget:IsEnabled(), page .. " border disabled before " .. value)
        World.FireScript(widget, "OnClick", "LeftButton")
        assert(M.Widgets.IsDropdownOpen(widget), page)
        for _, item in ipairs(mw.world.widgets.frames) do
            if item._msuf2Owner == widget and item._msuf2Value == value and item:IsVisible() and item:GetScript("OnClick") then
                assert(item:IsEnabled() and not item._msuf2DropdownDisabled, page)
                Click(item)
                assert(not M.Widgets.IsDropdownOpen(widget), page)
                for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
                    assert(model.ReadSharedAppearanceBorderStyle(kind) == value, page .. " failed to apply " .. value .. " to " .. kind)
                end
                return
            end
        end
        error(page .. " has no border style " .. value)
    end
    local function Check(widget, page)
        assert(widget:GetValue() == "SOLID" and model.ReadSharedAppearanceBorderStyle("debuff") == "SHADOW", page)
        Pick(widget, "SOLID", page)
        Pick(widget, "SHADOW", page)
        Pick(widget, "SOLID", page)
    end
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    Unskinned()
    local border, setting = Rows.Show(mw, GLOBAL, "auras3.shared.appearanceIconStyles.buff.styleBorderStyle")
    assert(setting.globalAuraStyle)
    Check(border, "Frame Defaults")
    Unskinned()
    assert(mw:OpenNativePage("icon_skins") ~= false)
    mw:RunTimers()
    local ui = M.cache.icon_skins.skinsUI
    ui.Show("look")
    mw:RunTimers()
    local customBorder
    for _, field in ipairs(ui.custom.fields) do
        local widget = field.widget
        local id = widget._msuf2ControlId or (widget._msuf2CommandAction or {}).controlId
        if id == "menu2.icon_skins.icon_skins.custom-look.border-style" then customBorder = widget end
    end
    Check(assert(customBorder), "Icon Skins")
    -- Re-select the displayed global style while only Debuffs draw a custom border.
    M.IconSkinsPage.SelectDefault("SHADOW1")
    M.IconSkinsPage.SelectProduct("debuff", "CUSTOM")
    Mixed()
    local mixedBorder = Rows.Show(mw, GLOBAL, "auras3.shared.appearanceIconStyles.buff.styleBorderStyle")
    assert(mixedBorder:GetValue() == "SOLID" and M.IconSkinsPage.SkinDraws("buff") and not M.IconSkinsPage.SkinDraws("debuff"))
    local service, requests = M.ApplyService, 0
    local request = service.RequestAuras
    service.RequestAuras = function(scope, reason, ...)
        if scope == "shared" and reason == "AURAS3_ICON_STYLE_BORDER" then requests = requests + 1 end
        return request(scope, reason, ...)
    end
    Pick(mixedBorder, "SOLID", "Frame Defaults mixed skins")
    assert(requests == 1, "the overridden Debuff style needs one apply")
    Pick(mixedBorder, "SOLID", "Frame Defaults unchanged")
    service.RequestAuras = request
    assert(requests == 1, "an unchanged global border was applied twice")
end
-- Party member targets retain their block settings while attached to a member.
do
    local conf = mw.core.GF.GetConf("party")
    conf.enabled, conf.targetsEnabled, conf.targetsAttach, conf.targetsAttachPoint = true, true, false, "RIGHT"
    conf.targetsX, conf.targetsY, conf.targetsWidth, conf.targetsHeight = 13, 73, 145, 53
    local ui = Editor("gf_party")
    assert(ui:SelectPart("Member targets", true))
    ui:RefreshSelection()
    local function Check(attached, width, height)
        World.OpenSections(ui)
        mw:RunTimers()
        local rows = {}
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            local key = s and s.savedKey:match("^gf_party%.targets(.+)$")
            if key then rows[key] = ui.unitEditorWidgets[s.key] end
        end
        local function Gate(key, enabled)
            local widget = assert(rows[key], key)
            assert(widget:IsVisible() and widget:IsEnabled() == enabled, "member target layout gate: " .. key)
            if not enabled then
                local _, label, off = M.Widgets.DisabledReasonText(widget)
                assert(label == "Attach to member frames" and (off == true) == attached, "member target reason: " .. key)
            end
        end
        Gate("AttachPoint", attached)
        Gate("Width", width)
        Gate("Height", height)
        Gate("X", not attached)
        Gate("Y", not attached)
        Gate("Columns", not attached)
        Gate("Spacing", true)
        Gate("Attach", true)
        return rows
    end
    local rows = Check(false, true, true)
    Click(rows.Attach)
    rows = Check(true, true, false)
    for _, side in ipairs({ "TOP", "LEFT", "BOTTOM" }) do
        rows.AttachPoint._msuf2OnValueChanged(side)
        mw:RunTimers()
        assert(conf.targetsAttachPoint == side)
        rows = Check(true, side == "LEFT", side ~= "LEFT")
    end
    Click(rows.Attach)
    Check(false, true, true)
    assert(conf.targetsAttach == false and conf.targetsAttachPoint == "BOTTOM")
    assert(conf.targetsX == 13 and conf.targetsY == 73 and conf.targetsWidth == 145 and conf.targetsHeight == 53)
end
-- Short numbers uses the numeric slots on the whole part, regardless of which slot is selected.
do
    local ui = Editor("player")
    local conf = M.UnitPage.GetConf("player")
    for _, kind in ipairs({ "hp", "power" }) do
        local hp = kind == "hp"
        local part = hp and "HP Text" or "Power Text"
        local show = hp and "showHP" or "showPowerText"
        local short = kind .. "FullValueShort"
        local slots = M.UnitPage.VALUE_TEXT_SLOTS[kind]
        local left, center, right = slots.left.key, slots.center.key, slots.right.key
        local custom = right .. "Custom"
        local saved = {}
        local keys = { show, short, left, center, right, custom }
        for _, key in ipairs(keys) do saved[key] = rawget(conf, key) end
        conf[show], conf[short], conf[center], conf[custom] = true, false, "NONE", "Test 123456"
        local function Check(mode, other, enabled)
            conf[right], conf[left] = mode, other
            local _, toggle = Row(ui, part, "menu2.uf_player.unit.text." .. kind .. ".full_value_short")
            assert(toggle:IsEnabled() == enabled, part .. " Short numbers gate for " .. mode .. " / " .. other)
            if not enabled then Click(assert(toggle._msuf2LabelHit)) end
            assert(conf[short] == false, part .. " lost the saved Short numbers override")
        end
        local label = hp and "HEALTHLABEL" or "POWERLABEL"
        Check(label, "NONE", false)
        if not hp then Check("SHORTLABEL", "NONE", false) end
        Check("CUSTOMTEXT", "NONE", false)
        Check("PERCENT", "NONE", false)
        Check("NONE", "NONE", false)
        Check("CURRENT", "NONE", true)
        Check(label, "CURRENT", true)
        Check(label, "PERCENT", false)
        if hp then Check("PERCENTABSORB", "NONE", true) end
        for _, key in ipairs(keys) do conf[key] = saved[key] end
        ui:RefreshSelection()
    end
end
-- Only effects that draw an edge use thickness. A direct change of effect keeps the saved width.
if client == "Mainline" then
    local gp, party = M.GroupPage, M.GroupPage.Conf("party")
    local enabled, indicators = party.enabled, party.spellIndicators
    party.enabled = true
    party.spellIndicators = { enabled = true, spec = "DisciplinePriest", specs = { DisciplinePriest = {
        PowerWordShield = { enabled = true, frame = { type = "border", thickness = 2 } }
    } } }
    mw.core.GF.InvalidateCompiledSpecs("party")
    gp.SetCurrentSpellAura("party", "PowerWordShield", "DisciplinePriest")
    local ui = Editor("gf_party")
    local function SpellRow(path)
        local _, widget = Row(ui, "Spell indicators", "menu2.gf_auras.group.spell." .. path)
        return widget
    end
    local width = SpellRow("frame.thickness")
    assert(width._msuf2AppliedEnabled ~= false and gp.FrameEffectConfig("party", false).type == "border")
    width._msuf2CommandAction.set(8)
    mw:RunTimers()
    assert(gp.FrameEffectConfig("party", false).thickness == 8, "border thickness write")
    for _, effect in ipairs({ "healthtint", "namecolor", "border", "glow", "pulse", "none" }) do
        SpellRow("selected.frame.type")._msuf2CommandAction.set(effect)
        mw:RunTimers()
        width = SpellRow("frame.thickness")
        local frame = gp.FrameEffectConfig("party", false)
        assert((frame and frame.type or "none") == effect, "wrong selected effect " .. effect)
        if effect == "none" then assert(frame == false) else assert(frame.thickness == 8, "lost thickness on " .. effect) end
        local edge = effect == "border" or effect == "glow" or effect == "pulse"
        assert((width._msuf2AppliedEnabled ~= false) == edge, "wrong thickness gate for " .. effect)
        if not edge then
            local text, label, kind, choices = M.Widgets.DisabledReasonText(width)
            assert(text and label == "Effect" and kind == "value" and choices == "Border / Glow / Pulse",
                "wrong thickness reason for " .. effect)
        end
        assert((SpellRow("frame.priority")._msuf2AppliedEnabled ~= false) == (effect ~= "none"), "priority gate changed")
    end
    party.enabled, party.spellIndicators = enabled, indicators
    mw.core.GF.InvalidateCompiledSpecs("party")
end
-- Growth on a single placed spell controls bar fill, with either suffix of the old four-way choice.
if client == "Mainline" then
    local GF, P = mw.core.GF, M.GroupIndicatorsParts
    local party, spec, name = GF.GetConf("party"), "RestorationDruid", "Rejuvenation"
    local spell = { enabled = true, placed = { type = "icon", anchor = "TOPLEFT", x = 7, y = -5, size = 18, growth = "LEFTUP" } }
    party.enabled = true
    party.spellIndicators = { enabled = true, spec = spec, specs = { [spec] = { [name] = spell } } }
    GF.InvalidateCompiledSpecs("party")
    P.SetCurrentSpellAura("party", name, spec)
    local ui = Editor("gf_party")
    local function SpellRow(path)
        local _, widget = Row(ui, "Spell indicators", "menu2.gf_auras.group.spell." .. path)
        return widget
    end
    for _, shape in ipairs({ "icon", "square", "number", "bar" }) do
        SpellRow("selected.placed.type")._msuf2CommandAction.set(shape)
        mw:RunTimers()
        local bar = shape == "bar"
        assert((SpellRow("placed.growth")._msuf2AppliedEnabled ~= false) == bar, "wrong Growth gate for " .. shape)
        assert((SpellRow("placed.barwidth")._msuf2AppliedEnabled ~= false) == bar)
        assert(SpellRow("placed.size")._msuf2AppliedEnabled ~= false)
        assert(P.PlacedConfig("party", false).growth == "LEFTUP", "shape change rewrote legacy growth")
    end
    local function Fill(saved, reverse)
        local row = SpellRow("placed.growth")
        assert(#row.values == 2 and row:GetValue() == (reverse and "LEFTDOWN" or "RIGHTDOWN"), "wrong bar fill choices")
        assert(P.PlacedConfig("party", false).growth == saved, "wrong saved bar direction")
        local compiled = GF.CompileSpellIndicators(GF.GetConf("party"), "party", 5)
        local root = mw.core.MSUF_Auras3.SpellIndicators.CompileSlots("party1", compiled, compiled.style)
        for _, slot in ipairs(root.slots) do
            if slot.specKey == spec and slot.auraName == name then
                assert(slot.visual == "bar" and slot.durationBarReverseFill == reverse, "wrong compiled bar fill")
                return row
            end
        end
        error("missing Rejuvenation bar")
    end
    Fill("LEFTUP", true)._msuf2OnValueChanged("RIGHTDOWN")
    mw:RunTimers()
    Fill("RIGHTUP", false)
    assert(M.Undo(), "bar fill change missing from history")
    mw:RunTimers()
    Fill("LEFTUP", true)
    P.PlacedConfig("party", true).growth = "RIGHTDOWN"
    Fill("RIGHTDOWN", false)._msuf2OnValueChanged("LEFTDOWN")
    mw:RunTimers()
    Fill("LEFTDOWN", true)
end
-- A sidebar summary must never toggle all the tabs. Only each tab's own switch changes its display.
do
    local ui = Editor("player")
    -- This test opens the page with open=false, without the window's OnShow history callbacks.
    M.AttachRuntimeUI(true)
    -- A folded section mirrors its first switch. Its real row keeps search, reset and the full label.
    do
        assert(M.UnitEditorHomes.Open(ui, "Power bar"))
        mw:RunTimers()
        local function Shortcut(name)
            local id = "Power bar//" .. name
            local frame = assert(ui.currentRows.disclosures[id], id)
            assert(frame.presence and frame.presence:IsVisible() and not frame.open, "missing folded switch " .. name)
            assert(not frame.value or not frame.value:IsShown(), "two values on " .. name)
            return frame.presence
        end
        for _, name in ipairs({ "Gradient and gloss", "Border", "Detached: shape and place" }) do
            local button = Shortcut(name)
            local setting = button:GetParent().entry.first
            local access = M.EditorSpecs.RowAccess(setting, "player")
            local before = access.get()
            assert(button:GetChecked() == before and button:IsEnabled(), name)
            local steps = #M.historyUndo
            Click(button)
            assert(ui.homeKey == "Power bar" and access.get() ~= before and Shortcut(name):GetChecked() ~= before, name)
            assert(#M.historyUndo == steps + 1, name .. " did not add exactly one undo step")
            Click(Shortcut(name))
            assert(access.get() == before, name)
        end
        local detached = Shortcut("Detached: shape and place")
        if not detached:GetChecked() then
            assert(not Shortcut("Detached: text"):IsEnabled())
            Click(detached)
            assert(Shortcut("Detached: text"):IsEnabled())
            Click(Shortcut("Detached: shape and place"))
        end
    end
    local function Summary(key, expected)
        local home = ui.homes.byKey[key]
        assert(home.auraTabs and not home.switchPart, key .. " still reports just one switch")
        local row = assert(M.EditorShellPanels.List.ShowPart(ui, home.focusPart), key .. " sidebar row missing")
        if not home.tabs[2] then
            assert(row.presence and row.presence:IsShown() and row.presence:GetChecked() == (expected == M.Tr("On")), key)
            assert(not row.countText or not row.countText:IsShown(), "count overlaps the switch")
            return row
        end
        assert(row.hit.home == home and row.hit.noSwitch and not (row.presence and row.presence:IsShown()))
        local text = row.countText:GetText()
        assert(text == expected, key .. " expected " .. expected .. ", got " .. tostring(text))
        return row
    end
    local function Switch(part, category, enabled)
        assert(ui:Reveal(ui.scope, part.key, part.presence), "cannot reveal " .. part.key)
        mw:RunTimers()
        local home = ui.homes.byKey[category]
        assert(ui.homeKey == category and M.UnitEditorHomes.Tab(ui, home).parts[1] == part, part.key .. " misrouted")
        local first = home.tabs[2] and 2 or 1
        assert(ui.entries[first].switch == part.presence, "missing top switch for " .. part.key)
        if home.tabs[2] then
            local strip = assert(ui.currentRows.widgets["tabs:" .. home.key])
            assert(#strip.buttons == #home.tabs, "stale " .. category .. " tabs")
            for i, button in ipairs(strip.buttons) do
                local owner = home.tabs[i].parts[1]
                local on = ui.mod.adapter.Presence(owner, ui.scope)
                assert(button.tab == home.tabs[i] and button.auraOn == on and button.auraHole:IsShown() == not on,
                    "wrong status on " .. owner.key)
            end
        end
        local check = assert(ui.unitEditorWidgets[part.presence.key], "no switch for " .. part.key)
        assert(check:IsVisible() and check:GetChecked() == enabled, part.key .. " displays the wrong state")
        return check
    end
    local parts, adapter = ui.partByKey, ui.mod.adapter
    local buffs, defensives = parts.Buffs, parts["Defensive Buffs"]
    for _, tab in ipairs(ui.homes.byKey.Buffs.tabs) do
        assert(adapter.SetPresence(tab.parts[1], "player", false))
    end
    ui:RefreshSelection()
    Summary("Buffs", M.Tr("Off"))
    -- A click on a covered row must bring its own switch back into a short viewport.
    do
        local scroll = ui.inspectorPanel
        local height = scroll:GetHeight()
        scroll:SetHeight(220)
        assert(ui:SelectPart("Buffs", true))
        World.OpenSections(ui)
        mw:RunTimers()
        scroll:SetVerticalScroll(ui.inspectorChild:GetHeight() - scroll:GetHeight())
        M.EditorShellPanels.Inspector.PaintRows(ui)
        assert(scroll:GetVerticalScroll() > scroll:GetHeight(), "test did not scroll the switch away")
        local flash, previous = nil, M.Theme.PlayNeonFlash
        M.Theme.PlayNeonFlash = function(target) flash = target end
        for frame in pairs(ui.currentRows.visible) do
            local cover = frame._msuf2OffCover
            if cover and cover:IsVisible() and cover.targetPart == buffs then cover:Click() break end
        end
        M.Theme.PlayNeonFlash = previous
        assert(flash and flash == ui.unitEditorWidgets[buffs.presence.key] and flash:IsVisible(), "wrong switch highlighted")
        local top = flash:GetParent()._msuf2AtY - scroll:GetVerticalScroll()
        assert(top >= 0 and top + flash:GetHeight() <= scroll:GetHeight(), "disabled row did not bring the switch back")
        scroll:SetHeight(height)
    end
    Switch(defensives, "Buffs", false):Click()
    mw:RunTimers()
    Summary("Buffs", "1/5"):Click()
    mw:RunTimers()
    assert(not adapter.Presence(buffs, "player") and adapter.Presence(defensives, "player"), "overview changed the lanes")
    Switch(buffs, "Buffs", false):Click()
    mw:RunTimers()
    Summary("Buffs", "2/5")
    local function FrameState(enabled)
        assert(adapter.SetPresence(ui.frameWhole, "player", enabled))
        ui:RefreshSelection()
        local row = Summary("Buffs", "2/5")
        local c = enabled and M.Theme.colors.accent or M.Theme.colors.muted
        local r, g, b = row.countText:GetTextColor()
        assert(ui.frameOff == not enabled and r == c[1] and g == c[2] and b == c[3], "aura count ignored the frame switch")
    end
    FrameState(false)
    FrameState(true)
    Switch(defensives, "Buffs", true):Click()
    mw:RunTimers()
    Switch(buffs, "Buffs", true)
    Summary("Buffs", "1/5")
    local custom = parts["Custom container 1"]
    Switch(custom, "Buffs", false):Click()
    mw:RunTimers()
    local kind
    for _, s in ipairs(custom.settings) do if s.control:match("%.setup%.aura%-type$") then kind = s end end
    local access = M.EditorSpecs.Access(assert(kind), "player")
    assert(adapter.SetPresence(parts.Debuffs, "player", false))
    access.write("DEBUFF")
    mw:RunTimers()
    ui:RefreshSelection()
    assert(ui.homeKey == "Debuffs" and ui.inspectedKey == custom.key, "type change lost the custom tab")
    Summary("Buffs", "1/4")
    Summary("Debuffs", "1/2")
    Switch(custom, "Debuffs", true)
    assert(M.Undo(), "no undo for custom type")
    mw:RunTimers()
    assert(ui.homes.primary[custom].key == "Buffs", "undo left a custom list under Debuffs")
    assert(ui.homeKey == "Buffs" and ui.inspectedKey == custom.key)
    Summary("Buffs", "2/5")
    Summary("Debuffs", M.Tr("Off"))
    assert(M.Redo(), "no redo for custom type")
    mw:RunTimers()
    assert(ui.homes.primary[custom].key == "Debuffs", "redo left a custom list under Buffs")
    assert(ui.homeKey == "Debuffs" and ui.inspectedKey == custom.key)
    Summary("Debuffs", "1/2")
    Switch(parts.Debuffs, "Debuffs", false):Click()
    mw:RunTimers()
    Summary("Debuffs", M.Tr("On"))
    access.write("BUFF")
    mw:RunTimers()
    ui:RefreshSelection()
    Switch(custom, "Buffs", true)
    Click(Summary("Debuffs", M.Tr("On")).presence)
    assert(not adapter.Presence(parts.Debuffs, "player") and adapter.Presence(custom, "player"))
    Click(Summary("Debuffs", M.Tr("Off")).presence)
    Switch(custom, "Buffs", true)
    -- A parked editor misses profile writes. Another reader may update the shared list before the editor returns.
    World.FireVisibilityScripts(ui.body)
    local item = assert(M.UnitEditorAuraRows.StoredItem("player", 1))
    for _, newKind in ipairs({ "DEBUFF", "BUFF" }) do
        ui.body:Hide()
        item.auraType = newKind
        if newKind == "BUFF" then ui.mod.adapter.Homes("player") end
        ui.body:Show()
        local expected = newKind == "BUFF" and "Buffs" or "Debuffs"
        assert(ui.homeKey == expected and ui.inspectedKey == custom.key, "reopen left the tab under " .. ui.homeKey)
        assert(ui.homes.primary[custom] == ui.homes.byKey[expected] and ui.entries[2].switch == custom.presence)
    end
    ui = Editor("target")
    assert(ui.auraMask == ui.homes.auraMask, "scope retained a different frame's custom types")
    Switch(ui.partByKey["Dots on target"], "Debuffs", ui.mod.adapter.Presence(ui.partByKey["Dots on target"], "target"))
    ui = Editor("gf_party")
    do
        local model = M.AurasParts.Model
        assert(model.AddGroupBlacklistSpell("party", "debuff", 123456))
        assert(ui:SelectPart("Debuffs", true))
        ui:RefreshSelection()
        for _, entry in ipairs(ui.entries) do
            if entry.homeSection and entry.homeSection.name == "Never show" then
                local frame = assert(ui.currentRows.disclosures[entry.heading])
                local count = model.GroupBlacklistCount("party", "debuff")
                assert(frame.value:IsShown() and frame.value:GetText() == M.Format(count == 1 and "%d spell" or "%d spells", count))
                assert(not (frame.presence and frame.presence:IsShown()))
            end
        end
        assert(model.RemoveGroupBlacklistSpell("party", "debuff", 123456))
    end
    for _, name in ipairs({ "Buffs", "Debuffs" }) do
        local home = ui.homes.byKey[name]
        assert(home.auraTabs and not home.switchPart, "group " .. name .. " has a misleading switch")
        for _, tab in ipairs(home.tabs) do
            local part = tab.parts[1]
            Switch(part, name, ui.mod.adapter.Presence(part, ui.scope))
        end
    end
    -- Short numbers needs a numeric value. A disabled command must preserve the saved choice.
    local conf = mw.core.GF.GetConf("party")
    conf.enabled, conf.showHPText = true, true
    mw.core.GF.SetPowerTextEnabled("party", true)
    local function Short(part, id, key, prefix, modes, number)
        local function Check(mode, enabled)
            local _, toggle = Row(ui, part, "menu2.gf_layout.group." .. id)
            assert(toggle._msuf2AppliedEnabled == enabled, part .. " Short numbers gate for " .. mode)
            toggle._msuf2CommandAction.set(true)
            assert(conf[key] == enabled, part .. " Short numbers write for " .. mode)
        end
        conf[prefix .. "Left"], conf[prefix .. "Right"], conf[key] = "NONE", "NONE", false
        for _, mode in ipairs(modes) do
            conf[prefix .. "Center"] = mode
            Check(mode, false)
        end
        conf[prefix .. "Right"] = number
        Check(number, true)
    end
    Short("Health text", "field.hpfullvalueshort", "hpFullValueShort", "text",
        { "NONE", "PERCENT", "HEALTHLABEL", "CUSTOMTEXT" }, "PERCENTABSORB")
    Short("Power text", "text.power.full_value_short", "powerFullValueShort", "powerText",
        { "NONE", "PERCENT", "POWERLABEL", "SHORTLABEL", "CUSTOMTEXT" }, "CURRENT")
end
-- Party > My spells: the list defines membership, while the key owns the saved icon.
do
    local parts = M.GroupIndicatorsParts
    local runtime, cfg = parts.SpellIndicatorRuntime(), parts.SpellIndicators("party")
    local spec = runtime.SpecInfo.RestorationDruid and "RestorationDruid" or "ClassicDruid"
    local entries = {}
    cfg.enabled, cfg.spec, cfg.specs[spec] = true, spec, entries
    local duplicate = M.Tr("Buff already exists; selected existing icon.")
    local collision = M.Tr("No IDs added. Edit Aura Spell IDs on the selected icon.")
    local function Feedback(expected)
        local status = M.frame.status
        assert(status._msuf2FeedbackShown and status.feedbackText:GetText() == expected, "expected feedback: " .. expected)
    end
    local function Add(ids, selected)
        runtime.RefreshFromDB()
        assert(parts.AddCustomBuffResolved(nil, "party", spec, ids))
        assert(M.gfSpellIndicatorSelection.party == selected, "adding " .. table.concat(ids, ",") .. " should select " .. selected)
    end
    Add({ 1459, 21562 }, "1459")
    local first = assert(entries["1459"])
    first.spells = "21562"
    Add({ 6673, 21562 }, "1459")
    Feedback(duplicate)
    assert(not entries["6673"], "retained ID duplicated")
    Add({ 1459, 6673 }, "1459")
    Feedback(collision)
    assert(entries["1459"] == first and first.spells == "21562", "occupied icon was overwritten")
    Add({ 6673, 1459 }, "6673")
    local second = assert(entries["6673"])
    assert(second.spells == "6673,1459" and entries["1459"] == first)
    Add({ 1459 }, "6673") -- direct membership wins over the occupied key
    Feedback(duplicate)
    second.spells, first.spells = "", ""
    Add({ 1459 }, "1459")
    Feedback(collision)
    local resolved = parts.GF().CompileSpellIndicators(parts.Conf("party"), "party", 2)
    assert(entries["1459"] == first and first.spells == "" and not (resolved.watched and resolved.watched[1459]),
        "key collision restored a removed ID")
    first.custom, first.spells = nil, nil
    Add({ 99999, 1459 }, "1459")
    assert(not entries["99999"], "missing list lost the legacy match")
    first.spells = ""
    Add({ 99999, 1459 }, "99999")
    assert(entries["99999"].spells == "99999,1459", "cleared icon blocked a new buff")
    Add({ 774 }, "Rejuvenation")
    if runtime.AuraSpellIDAliases[403876] then
        second.spells = "403876"
        Add({ 498 }, "6673")
        assert(not entries["498"], "alias created a duplicate")
        first.spells = "498"
        Add({ 498 }, "1459") -- an explicit ID wins over another icon's alias
    end

    -- The Add tile offers a same-name aura only if the entered key can be saved.
    first.spells, second.spells = "", ""
    Add({ 403876 }, "403876")
    local occupied = assert(entries["403876"])
    occupied.spells = "21562"
    local spells, auras = mw.env.C_Spell, mw.env.C_UnitAuras
    local show, input, question, suggested = M.ShowPrompt
    mw.env.C_Spell = setmetatable({ GetSpellInfo = function(id)
        if id == 403876 or id == 498 then return { name = "Divine Protection", iconID = 135954 } end
        if spells and spells.GetSpellInfo then return spells.GetSpellInfo(id) end
    end }, { __index = spells })
    mw.env.C_UnitAuras = setmetatable({ GetAuraDataBySpellName = function(unit, name, filter)
        if unit == "player" and name == "Divine Protection" and filter == "HELPFUL" then return { spellId = suggested } end
    end }, { __index = auras })
    function M.ShowPrompt(key, prompt)
        -- Use the menu-owned input because the harness has no Blizzard dialog.
        if key == "MSUF2_GF_SPELL_CUSTOM_BUFF_ID" then prompt.owned = true end
        local frame = show(key, prompt)
        if key == "MSUF2_GF_SPELL_CUSTOM_BUFF_ID" then input = frame._msufPromptInput end
        if key == "MSUF2_GF_SPELL_CUSTOM_BUFF_AURA_ID" then question = frame end
        return frame
    end
    local function Enter(id, activeID)
        runtime.RefreshFromDB()
        input, question, suggested = nil, nil, activeID
        parts.SpellTileGrid.OnMouseUp({}, { _isAddTile = true, _specKey = spec }, "LeftButton")
        assert(input):SetText(tostring(id))
        World.FireScript(input, "OnEnterPressed")
    end
    parts.SetCurrentSpellAura("party", "Rejuvenation", spec)
    Enter(403876, 498)
    Feedback(collision)
    assert(not question and M.gfSpellIndicatorSelection.party == "403876", "offered a pair for an occupied destination")
    assert(entries["403876"] == occupied and occupied.spells == "21562" and not entries["498"])
    second.spells = "123456"
    Enter(403876, 123456)
    Feedback(duplicate)
    assert(not question and M.gfSpellIndicatorSelection.party == "6673", "occupied key hid a genuine suggested match")
    Enter(403876, nil)
    Feedback(collision)
    assert(not question and M.gfSpellIndicatorSelection.party == "403876" and occupied.spells == "21562")
    Enter(498, 403876)
    assert(question and question:IsShown(), "a suggested ID reserved its old key")
    World.FireScript(question._msufPromptButtons[1], "OnClick", "LeftButton")
    assert(entries["498"].spells == "498,403876" and entries["403876"] == occupied and occupied.spells == "21562")
    M.ShowPrompt, mw.env.C_Spell, mw.env.C_UnitAuras = show, spells, auras
end
-- A castbar copy carries all text roles, including sparse overrides and explicit false.
do
    local copy = M.DeepCopy(db)
    local g = copy.general
    g.castbarPlayerSpellNameFont, g.castbarPlayerSpellNameOutline = "GLOBAL", "OUTLINE"
    g.castbarPlayerTimeRendering, g.castbarPlayerTimeShadow = "SHARP", false
    g.castbarPlayerTimeOwn, g.castbarTargetTimeOwn = false, true
    g.castbarPlayerSpellNameOwn, g.castbarTargetSpellNameOwn = true, false
    g.castbarPlayerTargetNameOwn, g.castbarTargetTargetNameOwn = nil, true
    g.castbarPlayerTargetNameShadowOpacity, g.castbarPlayerTargetNameShadowDistance = .45, nil
    g.castbarTargetTimeShadow, g.castbarTargetTargetNameShadowDistance = true, 2
    assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { castbar = true }))
    assert(g.castbarTargetSpellNameFont == "GLOBAL" and g.castbarTargetSpellNameOutline == "OUTLINE"
        and g.castbarTargetTimeRendering == "SHARP" and g.castbarTargetTimeShadow == false
        and g.castbarTargetTargetNameShadowOpacity == .45 and g.castbarTargetTargetNameShadowDistance == nil,
        "castbar copy lost a role or left the old shadow in place")
    local function Saved(from, to)
        from.fontFamily, from.fontStyle = "ARIALN", { fontFamily = false }
        from.savedFontStyle, to.savedFontStyle = { fontFamily = true, textBackdrop = false }, { fontSlug = true }
    end
    local function Copied(from, to)
        local saved = to.savedFontStyle
        return saved and saved ~= from.savedFontStyle and saved.fontFamily and saved.textBackdrop == false
            and saved.fontSlug == nil and to.fontFamily == "ARIALN" and to.fontStyle.fontFamily == false
    end
    Saved(copy.player, copy.target)
    assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { text = true }))
    local party, raid = {}, {}
    copy.gf_party, copy.gf_raid = party, raid
    Saved(party, raid)
    assert(M.GroupPage.CopyGroupSettings("party", "raid", { text = true }, copy))
    assert(raid.savedFontStyle.fontSlug, "group layout copy touched the font switch")
    assert(M.GroupPage.CopyGroupSettings("party", "raid", { font = true }, copy))
    local cast = g.castbarTargetTimeOwn == false and g.castbarTargetSpellNameOwn == true
        and g.castbarTargetTargetNameOwn == nil
    local unit, group = Copied(copy.player, copy.target), Copied(party, raid)
    assert(cast and unit and group, ("lost text ownership in copy: cast=%s unit=%s group=%s")
        :format(tostring(cast), tostring(unit), tostring(group)))
    party.savedFontStyle, copy.player.savedFontStyle = nil, nil
    assert(M.GroupPage.CopyGroupSettings("party", "raid", { font = true }, copy))
    assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { text = true }))
    assert(not raid.savedFontStyle and not copy.target.savedFontStyle, "copy retained a stale Custom mask")
end
-- The native editors and Global Font are two views of the same scoped fields. In particular,
-- switching renderer must never discard a saved shadow or enable it while Slug is selected.
local function ClickThickOutline(widget, expectChooser)
    local thick
    for _, button in ipairs(widget.buttons) do
        if button._msuf2Value == "THICKOUTLINE" then thick = button break end
    end
    assert(thick and thick:IsEnabled() and thick._msuf2OnClickHandler, "missing styled thick outline button")
    -- Bound the actual themed dispatch. Recursing into its proxy would otherwise play clicks forever.
    local sound, count = M.Widgets.PlayMenuClickSound, 0
    M.Widgets.PlayMenuClickSound = function()
        count = count + 1
        assert(count == 1, "thick outline re-entered the themed click proxy")
    end
    local ok, err = pcall(World.FireScript, thick, "OnClick", "LeftButton")
    M.Widgets.PlayMenuClickSound = sound
    assert(ok, err)
    mw:RunTimers()
    assert(count == 1, "thick outline bypassed the themed click handler")
    if expectChooser then
        local anchor = thick:IsVisible() and thick or widget._msuf2DropdownFace
        assert(anchor and M.Widgets.IsDropdownOpen(anchor), "missing Slug outline renderer choice")
        M.Widgets.CloseDropdown()
    else
        assert(widget._msuf2CommandAction.get() == "THICKOUTLINE", "thick outline click lost its selection")
    end
end
if mw.core.Client.SupportsUnit("focus") then
    db.focus.enabled = true
    local ui = Editor("focus")
    local _, rendering = Row(ui, "Text settings", "menu2.opt.fonts.global.text.style.rendering")
    rendering._msuf2CommandAction.set("SMOOTH")
    local _, outline = Row(ui, "Text settings", "menu2.opt.fonts.global.text.style.outline")
    outline._msuf2CommandAction.set("OUTLINE")
    ClickThickOutline(outline)
    assert(db.focus.boldText and not db.focus.noOutline, "focus outline was not saved")
end
for _, key in ipairs({ "target", "gf_party" }) do
    local conf = assert(db[key])
    conf.enabled, conf.showName, conf.showHPText, conf.showPowerText = true, true, true, true
    local ui = Editor(key)
    local home = assert(ui.homes.byKey["Text style"], key .. " hides text style")
    assert(home.byName.Font.open and home.byName.Shadow.open, key .. " hides shadow controls")
    local function Font(suffix)
        local _, widget = Row(ui, "Text settings", "menu2.opt.fonts.global.text.style." .. suffix)
        assert(ui.homeKey == "Text style", key .. " opened the wrong text editor")
        return widget
    end
    local function Set(suffix, value)
        local widget = Font(suffix)
        assert(widget._msuf2AppliedEnabled ~= false, key .. " disabled " .. suffix)
        M.RunWithHistory(suffix, "editor:" .. key .. ":" .. suffix, function() widget._msuf2CommandAction.set(value) end)
        mw:RunTimers()
    end
    Set("rendering", "SMOOTH")
    ClickThickOutline(Font("outline"))
    Set("shadow.enabled", false)
    Click(Font("shadow.enabled"))
    assert(conf.textBackdrop and Font("shadow.enabled"):GetChecked(), key .. " ordinary shadow click did not toggle on")
    Set("shadow.opacity", 0.65)
    Set("shadow.distance", 2)
    assert(conf.textBackdrop and math.abs(conf.fontShadowOpacity - 0.65) < 0.001 and conf.fontShadowDistance == 2, key .. " shadow owner")
    Set("shadow.enabled", false)
    Set("rendering", "SLUG")
    ClickThickOutline(Font("outline"), true)
    assert(conf.fontSlug and not conf.textBackdrop, key .. " cancelling the outline chooser changed the style")
    local shadow = Font("shadow.enabled")
    assert(shadow._msuf2SwitchKnob and shadow._msuf2AppliedEnabled ~= false and not shadow:GetChecked(), key .. " locked Slug switch")
    assert(Font("shadow.opacity")._msuf2AppliedEnabled == false, key .. " enabled Slug opacity")
    local function Offer()
        World.FireScript(shadow, "OnClick", "LeftButton")
        assert(M.Widgets.IsDropdownOpen(shadow) and conf.fontSlug and not conf.textBackdrop, key .. " silently changed rendering")
        return assert(shadow._msuf2DropdownListSelect)
    end
    Offer()
    M.Widgets.CloseDropdown()
    assert(conf.fontSlug and not conf.textBackdrop and not shadow:GetChecked(), key .. " changed style on cancel")
    Offer()("SHARP")
    M.Widgets.CloseDropdown()
    mw:RunTimers()
    assert(conf.fontMonochrome and not conf.fontSlug and conf.textBackdrop, key .. " missing resolved shadow")
    assert(M.Undo(), key .. " missing combined shadow undo")
    mw:RunTimers()
    assert(db[key].fontSlug and not db[key].textBackdrop, key .. " shadow and renderer need multiple undos")
    assert(M.Redo(), key .. " missing combined shadow redo")
    mw:RunTimers()
    conf = db[key]
    assert(Font("shadow.distance")._msuf2CommandAction.get() == 2 and conf.textBackdrop, key .. " lost its shadow")
    assert(Font("outline")._msuf2CommandAction.get() == "THICKOUTLINE", key .. " Slug discarded the saved outline")
    Set("outline", "OUTLINE")
    ClickThickOutline(Font("outline"))
    assert(conf.fontMonochrome and not conf.fontSlug, key .. " thick outline changed Sharp rendering")
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local W, scope = M.Widgets, key == "gf_party" and "party" or key
    local function Tint(suffix, mode, r, g, b)
        local id = "menu2.opt.fonts.global.colors." .. suffix
        local widget = Rows.Show(mw, scope, function(row) return row.control == id end)
        local opened, finish, open = nil, nil, W.OpenColorContextPicker
        W.OpenColorContextPicker = function(_, owners, _, first, done)
            assert(#owners == 1 and owners[1] == first, id .. " selected a different color")
            opened, finish = first, done
        end
        local before = conf[mode]
        World.FireScript(widget, "OnClick", "LeftButton")
        assert(W.IsDropdownOpen(widget), key .. " did not open " .. id)
        widget:SetValue("CUSTOM")
        widget._msuf2OnValueChanged("CUSTOM")
        W.CloseDropdown()
        W.OpenColorContextPicker = open
        assert(opened and conf[mode] == before, key .. " " .. id .. " must open the picker before changing the mode")
        opened._msuf2OnColorChanged(r, g, b)
        if finish then finish(false) end
        mw:RunTimers()
        assert(conf[mode] == "CUSTOM" and widget._msuf2CommandAction.get() == "CUSTOM", key .. " lost its " .. mode)
    end
    Tint("color.health.text.by.health", "colorHealthTextByHealth", 0.1, 0.2, 0.3)
    Tint("color.power.text.by.type", "colorPowerTextByType", 0.4, 0.5, 0.6)
    Tint("npc.name", "nameNpcClassColor", 0.7, 0.8, 0.9)
    local function Compile()
        if key == "gf_party" then return mw.core.GF.CompileSpecFromConf("party", conf, 5, db.general, db) end
        return mw.core.UF.Config.CompileSpec(key, {}, false, db)
    end
    local gp, parts = M.GlobalPage, M.GlobalFontsParts
    local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", key)
    local sibling = key == "target" and db.player or db.gf_raid
    local other, shared = sibling.fontFamily, db.general.fontKey
    local family
    for _, font in ipairs(gp.FontValues(false)) do
        if font.value ~= gp.SharedFontValue() then family = font.value break end
    end
    assert(family, "missing a second family in the media catalogue")
    local setting, face = Row(ui, "Text settings", "menu2.opt.fonts.global.font.family")
    assert(setting.savedKey == key .. ".fontFamily" and face._msuf2AppliedEnabled ~= false, key .. " disabled family override")
    local map = M.FrameDefaultsOwn.Global("general.fontKey")
    assert(setting.fontField == "fontFamily" and map and map[2] == setting.fontField and map[3] == setting.fontField,
        key .. " lacks a frame-default link for its font family")
    M.RunWithHistory("Font", "test:family:" .. key, function() face._msuf2CommandAction.set(family) end)
    mw:RunTimers()
    assert(invoke(parts.Rows.family.get) == family and Compile().font == mw.core.MSUF_GetFontPathForKey(family),
        key .. " font selection did not reach the renderer")
    assert(sibling.fontFamily == other and db.general.fontKey == shared, key .. " overwrote another font")
    ui:RefreshSelection()
    local holder = assert(ui.currentRows.widgets[setting.key])
    assert(holder.styleDefault and holder.styleDefault:IsShown() and holder.styleCopy and holder.styleApplyAll,
        key .. " omitted individual font actions")
    local current, common = M.UnitEditorOverrides.CompareField(key, "font", "fontFamily")
    assert(current == family and common == gp.SharedFontValue(), key .. " compared to the wrong shared font")
    if not holder.styleApplyAll:IsShown() then World.FireScript(holder.styleDefault, "OnClick", "RightButton") end
    Click(holder.styleApplyAll)
    assert(gp.SharedFontValue() == family and db.general.fontFamily == nil and db[key].fontFamily == nil
        and not M.FrameDefaultsOwn.Side(setting, key), key .. " did not promote the font to general.fontKey")
    assert(M.Undo(), key .. " missing shared font undo")
    mw:RunTimers()
    conf = db[key]
    assert(db.general.fontKey == shared and conf.fontFamily == family, key .. " font promotion lost its old scope")
    ui:RefreshSelection()
    Click(assert(ui.currentRows.widgets[setting.key].styleDefault))
    assert(conf.fontFamily == nil and not (conf.fontStyle and conf.fontStyle.fontFamily), key .. " reset left a local family")
    invoke(parts.Rows.family.set, family)
    invoke(parts.Rows.family.set, "")
    assert(face._msuf2CommandAction.get() == "" and conf.fontFamily == nil and Compile().font == mw.core.MSUF_GetFontPathForKey(shared),
        key .. " did not return to the global font")
    -- An explicitly selected face stays selected even when it happens to match today's default.
    do
        local prior = gp.SharedFontValue()
        invoke(parts.Rows.family.set, prior)
        local change = M.FrameDefaultsOwn.GlobalWrite("general.fontKey")
        M.RunWithHistory("Font", "test:family-pin:" .. key, function()
            if change then change(parts.Rows.family.set, family) else parts.Rows.family.set(family) end
        end)
        assert(gp.SharedFontValue() == family and conf.fontFamily == prior and invoke(parts.Rows.family.get) == prior,
            key .. " All frames silently dropped an explicit matching face")
        assert(M.Undo())
        mw:RunTimers()
        conf = db[key]
        invoke(parts.Rows.family.set, "")
    end
    local spec = Compile()
    local text = spec.text
    assert(text.healthTextColor.r == 0.1 and text.powerTextColor.g == 0.5 and text.nameNpcTint.b == 0.9, key .. " mixed up text tints")
    assert(not text.healthColorByHealth and not text.healthColorByClass and not text.powerColorByType, key .. " kept a dynamic color")
    assert(spec.fontShadow and math.abs(spec.fontShadowAlpha - 0.65) < 0.001 and spec.fontShadowX == 2, key .. " shadow did not compile")
    Tint("player.name", "nameColorMode", 0.8, 0.6, 0.4)
    text = Compile().text
    assert(text.nameColor.r == 0.8 and not text.nameNpcTint, key .. " custom name override must still own all names")
end
-- Native resource captions, the Global Font rows and the cold runtime resolver must share
-- one sparse record. A disabled shadow and the absence of an override are distinct.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local bars, captions, byId = db.bars, {}, {}
    bars.showClassPower, bars.showAltMana, bars.altManaTextEnabled = true, true, true
    bars.playerHPBarEnabled, bars.playerHPBarTextEnabled, bars.playerHPBarUsePlayerText = true, true, true
    bars.showIgnorePain, bars.showArcaneWindow = true, true
    M.EditorSpecs.CollectClassPowerFonts(captions)
    for _, caption in ipairs(captions) do
        caption:read(db.general.fontKey)
        byId[caption.id] = caption
    end
    local mana, health = assert(byId["classpower.mana"]), assert(byId["classpower.health"])
    assert(mana.enabled and not health.enabled and health.mirror, "Player HP mirror must own its text")
    local playerSize = db.player.hpFontSize
    db.player.hpFontSize = 23
    local player = mw.core.UF.Config.RefreshUnit("player")
    health:sample()
    assert(player.healthFontSize == 23 and health.size == player.healthFontSize,
        "mirrored HP caption must use the compiled player health font size")
    db.player.hpFontSize = playerSize
    mw.core.UF.Config.RefreshUnit("player")
    local function Widget(kind, field)
        return Rows.Show(mw, "player", "bars.classPowerTextStyles." .. kind .. "." .. field)
    end
    local function Set(kind, field, value)
        local widget = Widget(kind, field)
        assert(widget._msuf2AppliedEnabled ~= false, "resource editor disabled " .. kind .. "." .. field)
        widget._msuf2CommandAction.set(value)
        mw:RunTimers()
    end
    local function Field(caption, key)
        for _, field in ipairs(caption:fields()) do if field.id == key then return field end end
        error(caption.id .. " has no field " .. key)
    end
    Set("mana", "Rendering", "SMOOTH")
    Set("mana", "Outline", "NONE")
    Set("mana", "Shadow", false)
    assert(bars.classPowerTextStyles.mana.Shadow == false and Field(mana, "Shadow").get() == false,
        "explicit resource shadow Off became inherited")
    Field(mana, "Shadow").set(true)
    Set("mana", "ShadowDistance", 2)
    Set("mana", "ShadowOpacity", 0.65)
    local tint = mana:colors()[1]
    local before = tint.captureState()
    tint.set(0.13, 0.27, 0.48)
    mana:sample()
    assert(mana.flags == "" and mana.shadow and mana.distance == 2 and math.abs(mana.shadowAlpha - 0.65) < 0.001,
        "resource rendering or shadow did not reach the runtime")
    -- The inspector folds colors into the three dots on the section header.
    local ui = Rows.Open(mw, "player")
    local part, color = Rows.Find(ui, "bars.classPowerTextStyles.mana.Color")
    assert(color and ui:Reveal("player", part.key, color), "could not reveal the Alt mana text color")
    mw:RunTimers()
    local dots = assert(ui.colorDots and ui.colorDots[color], "Alt mana text has no color dots")
    local offered = M.EditorRows.InPalette(ui, dots.dots.colors)
    assert(dots:IsVisible() and offered[color], "Alt mana text tint missing from its visible palette")
    local owners, swatch, open = nil, nil, M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, targets, _, initial) owners, swatch = targets, initial end
    World.FireScript(dots, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    assert(owners and #owners == #offered and swatch and swatch._msuf2ColorLabel == (offered[color].decl.colorLabel or color.label),
        "Alt mana color dots did not select the text tint")
    local r, g, b = swatch:GetRGB()
    assert(r == 0.13 and g == 0.27 and b == 0.48 and mana.g == g, "resource picker and runtime differ")
    swatch:SetRGB(0.6, 0.3, 0.1)
    swatch._msuf2OnColorChanged(0.6, 0.3, 0.1)
    mana:sample()
    assert(mana.r == 0.6 and mana.g == 0.3 and mana.b == 0.1, "Alt mana dots missed the Global Font owner")
    tint.restoreState(before)
    assert(bars.classPowerTextStyles.mana.Color == nil, "cancel created an explicit white tint")
    Set("mana", "Rendering", "SLUG")
    mana:sample()
    for _, field in ipairs(mana:fields()) do
        assert(field.id ~= "ShadowDistance" and field.id ~= "ShadowOpacity", "resource Slug exposed shadow metrics")
    end
    assert(Widget("mana", "ShadowDistance")._msuf2AppliedEnabled == false, "resource Slug enabled the native shadow distance")
    local toggle = Widget("mana", "Shadow")
    assert(not mana.shadow and Field(mana, "Shadow").enabled()
        and toggle._msuf2SwitchKnob and toggle._msuf2AppliedEnabled ~= false and not toggle:GetChecked(),
        "resource Slug must suppress its shadow without locking the switch")
    World.FireScript(toggle, "OnClick", "LeftButton")
    assert(M.Widgets.IsDropdownOpen(toggle) and Field(mana, "Rendering").get() == "SLUG", "silent resource renderer change")
    toggle._msuf2DropdownListSelect("SHARP")
    M.Widgets.CloseDropdown()
    mw:RunTimers()
    mana:sample()
    assert(mana.shadow and mana.distance == 2 and mana.flags == "MONOCHROME", "resource renderer lost shadow or outline")
    local mirror = Rows.Show(mw, "player", "bars.playerHPBarUsePlayerText")
    mirror._msuf2CommandAction.set(false)
    mw:RunTimers()
    Set("health", "Shadow", false)
    assert(bars.classPowerTextStyles.health.Shadow == false and bars.classPowerTextStyles.mana.Shadow == true,
        "Extra health and Alt mana captions share settings")
    Set("resource", "Rendering", "SMOOTH")
    local primary = byId["classpower.resource"]:colors()[1]
    local saved = primary.captureState()
    primary.set(0.13, 0.27, 0.48)
    byId["classpower.resource"]:sample()
    assert(byId["classpower.resource"].b == 0.48, "resource text missed the Colors owner")
    primary.restoreState(saved)
    if mw.core.Client.IsRetail and not mw.core.Client.IsForever then
        Set("pain", "Size", 19)
        Set("arcane", "Size", 21)
        local arcane = assert(byId["classpower.arcane"])
        assert(#arcane:colors() == 2 and Field(arcane, "Size").get() == 21 and Field(byId["classpower.pain"], "Size").get() == 19,
            "resource duration sizes or Arcane warning color missing")
    else
        assert(not byId["classpower.pain"] and not byId["classpower.arcane"], "unavailable resource captions leaked to Classic")
    end
end
-- The preview has room for either baseline extreme, even at the three-column breakpoint.
do
    local link = mw.core.SuiteLink
    local hasPlates = link.HasNameplateFonts
    link.HasNameplateFonts = function() return true end
    assert(mw:Select("opt_fonts"))
    local ui, list = assert(M.cache.opt_fonts.fontList), M.GlobalFontsParts.List
    if not ui.plate then ui.revision = nil list.Refresh(ui) end
    local width = ui.width
    for _, row in ipairs({ ui.global, ui.byId.target }) do
        list.Select(ui, row, true)
        ui.width = 1498
        for _, baseline in ipairs({ 4, -4 }) do
            ui.baseline._msuf2CommandAction.set(baseline)
            list.LayoutDetails(ui, row)
            local top = -select(5, ui.sample:GetPoint(1))
            assert(top >= ui.styleTitle:GetHeight() and (not ui.inherit:IsShown() or top >= ui.inherit:GetHeight())
                and top + ui.sample:GetHeight() <= -ui.rendering._msuf2ContextLayoutY,
                row.id .. " font preview overlaps its heading, reset or rendering field at " .. baseline)
        end
    end
    ui.width = width
    mw:RunTimers()
    -- Drain the initial click's scheduled refresh before choosing a renderer.
    local mana = assert(ui.byId["classpower.mana"])
    list.Select(ui, mana, true)
    local function Slot(kind, id)
        for _, widget in pairs(ui.slots[kind]) do
            if widget.field and widget.field.id == id then return widget end
        end
    end
    local render = assert(Slot("dropdown", "Rendering"))
    render._msuf2OnValueChanged("SLUG")
    mw:RunTimers()
    local toggle = assert(Slot("toggle", "Shadow"))
    assert(not toggle:GetChecked() and not Slot("dropdown", "ShadowDistance"))
    Click(toggle)
    assert(toggle._msuf2DropdownListSelect)("SMOOTH")
    M.Widgets.CloseDropdown()
    mw:RunTimers()
    assert(toggle:GetChecked() and Slot("dropdown", "ShadowDistance") and render:GetValue() == "SMOOTH",
        "the overview did not repaint its renderer, switch and shadow metrics after the choice")
    assert(not toggle.restore and ui.styleOwner:IsShown(), "two competing controls for shadow inheritance")
    Click(ui.styleOwner.buttons[1])
    assert(not ui.styleOwner.owner.get() and ui.selected.linked,
        "the overview did not link back to the class resource style")

    -- A mode change can reveal an already stored thick outline or shadow.
    -- The second choice must still commit exactly once and repaint the editor.
    local W, gp = M.Widgets, M.GlobalPage
    local function Compatible(row, shadow)
        list.Refresh(ui)
        list.Select(ui, row, true)
        mw:RunTimers()
        local field = shadow and ui.shadow or ui.outline
        assert(ui.rendering:GetValue() == "SLUG" and field._msuf2AppliedEnabled ~= false, row.id .. " locked inherited style")
        World.FireScript(field, "OnClick", "LeftButton")
        if not shadow then
            assert(W.IsDropdownOpen(field))
            field:SetValue("THICKOUTLINE")
            field._msuf2OnValueChanged("THICKOUTLINE")
            W.CloseDropdown()
            mw:RunTimers()
        end
        local choose = assert(field._msuf2DropdownListSelect, row.id .. " did not offer compatible rendering")
        local request, calls = M.RequestGeneralDomains, 0
        M.RequestGeneralDomains = function(reason, opts)
            if opts and opts.fonts and opts.fontScope == row.scope then calls = calls + 1 end
            return request(reason, opts)
        end
        choose("SMOOTH")
        M.RequestGeneralDomains = request
        W.CloseDropdown()
        mw:RunTimers()
        assert(calls == 1, row.id .. " compatibility change applied " .. calls .. " times")
        assert(ui.rendering:GetValue() == "SMOOTH" and ui.outline:GetValue() == "THICKOUTLINE"
            and ui.shadow:GetChecked() and ui.distance:IsShown(), row.id .. " kept stale Slug constraints")
    end
    local function Slug(entry)
        entry.fontSlug, entry.fontMonochrome, entry.boldText, entry.noOutline, entry.textBackdrop = true, false, true, false, true
    end
    Slug(db.general)
    Compatible(ui.global)
    Slug(db.target)
    db.target.fontOverride, db.target.fontStyle = true, nil
    Compatible(ui.byId.target)
    Slug(db.general)
    local plate = assert(ui.plate)
    local function Dormant()
        db.nameplates = { fontOverride = false, fontKey = "DORMANT", noOutline = true, fontMonochrome = true,
            textBackdrop = false, fontShadowDistance = 1, fontColorR = .1, nameColorMode = "CUSTOM", nameColorR = .3,
            nameMaxChars = 4, nameFormat = "CUT", enabled = false }
        list.Refresh(ui)
        list.Select(ui, plate, true)
        assert(plate.enabled and plate.hasColors and not plate.master and plate.face == ui.global.face,
            "dormant plate style blocked its first edit")
    end
    local function Restored()
        local p = db.nameplates
        assert(p.fontOverride == false and p.fontKey == "DORMANT" and p.noOutline and p.fontMonochrome
            and p.textBackdrop == false and p.nameFormat == "CUT" and p.nameMaxChars == 4 and p.fontStyle == nil
            and p.fontColorR == .1 and p.nameColorR == .3 and p.enabled == false, "cancel lost the saved nameplate style")
    end
    db.general.fontShadowDistance, db.general.nameFormat = 2, "FULL"
    db.general.nameColorMode, db.general.nameColorR = "CUSTOM", .7
    local function PlateSpec() return mw.core.UF.Config.ResolveNameplateFont({}) end
    Dormant()
    Compatible(plate)
    local spec = PlateSpec()
    assert(spec.fontShadow and spec.fontShadowX == 2 and spec.nameDisplayFormat == "FULL"
        and spec.text.nameColor.r == .7 and db.nameplates.enabled == false, "inactive fields replaced the visible plate style")
    assert(M.Undo(), "first nameplate edit needs one undo")
    mw:RunTimers()
    Restored()
    Dormant()
    Compatible(plate, true)
    assert(db.nameplates.fontOverride and PlateSpec().fontShadow, "shadow did not take ownership")
    Dormant()
    local family
    for _, font in ipairs(gp.FontValues(false)) do
        if font.value ~= ui.global.face then family = font.value break end
    end
    plate.invoke(list.WriteFamily, plate, assert(family))
    assert(PlateSpec().font == mw.core.MSUF_GetFontPathForKey(family) and plate.invoke(ui.rendering.def.get) == "SLUG"
        and db.nameplates.enabled == false, "plate family revived dormant rendering or enabled a module")
    Dormant()
    Click(ui.own.buttons[2])
    assert(db.nameplates.fontOverride and db.nameplates.fontKey == "DORMANT" and db.nameplates.noOutline
        and not db.nameplates.textBackdrop and db.nameplates.nameMaxChars == 4, "explicit Custom lost its saved style")
    Dormant()
    list.OpenColors(ui, plate)
    assert(ui.editColors._msuf2AppliedEnabled ~= false and ui.fields["colors.player_name"]._msuf2AppliedEnabled ~= false)
    local color = assert(plate.invoke(list.CoreColors, plate)[1])
    assert(color._msuf2ContextColorId == "font.default.nameplates" and color.isEnabled())
    local state = color.captureState()
    color.setRGB(.2, .4, .6)
    assert(PlateSpec().textColor.b == .6 and PlateSpec().text.nameColor.r == .7 and db.nameplates.enabled == false)
    color.restoreState(state)
    Restored()
    local custom = W.EditorTextColorTarget("nameplates", plate.invoke, "name")
    state = custom.captureState()
    custom.setRGB(.2, .5, .8)
    assert(PlateSpec().text.nameColor.b == .8 and db.nameplates.fontOverride and not db.nameplates.noOutline)
    custom.restoreState(state)
    Restored()
    link.HasNameplateFonts = hasPlates
end
-- Inspector disclosures use the clicked section, even when its part is already selected.
do
    local motion, shift = db.general.reduceMotion, mw.env.IsShiftKeyDown
    mw.env.IsShiftKeyDown = function() return false end
    local function Section(ui, home, name, snap)
        db.general.reduceMotion = snap
        assert(M.UnitEditorHomes.Open(ui, home))
        mw:RunTimers()
        local scroll, id = ui.inspectorPanel, home .. "//" .. name
        local function Top()
            for i, entry in ipairs(ui.entries) do
                if entry.heading == id then return ui.entryTops[i + 1] end
            end
            error("missing " .. id)
        end
        local function Header() return assert(ui.currentRows.disclosures[id], id) end
        local function Position()
            scroll:SetVerticalScroll(math.max(0, Top() - 96))
            World.FireScript(scroll, "OnVerticalScroll", scroll:GetVerticalScroll())
        end
        local function Toggle()
            Click(Header())
            ui.sectionFold.driver:Stop()
            mw:RunTimers()
        end
        scroll:SetHeight(320)
        ui:RefreshSelection()
        Position()
        if Header().entry.expanded then Toggle() end
        Position()
        World.FireScript(scroll, "OnEnter")
        Toggle()
        local target = math.min(Top(), math.max(0, ui.inspectorChild:GetHeight() - scroll:GetHeight()))
        assert(math.abs(scroll:GetVerticalScroll() - target) < 1, id .. " missed its own heading")
        assert(not ui._msuf2HidePreviewHighlight, id .. " left the preview highlight hidden")
        local highlight = assert(Header().openHighlight, id)
        assert(highlight.middle:IsShown() and highlight.middle._msuf2GradientOrientation == "HORIZONTAL", id)
        if home == "Health text" then
            local handle = mw.core.UFPreviewSelection.FindHandle(ui.unitBox, "hp" .. name)
            local visible = handle and handle:IsShown() and handle._msufPlaced ~= false
            assert(ui.unitBox._selectedHandle == (visible and handle or nil), id .. " selected a different text slot")
        end
        local part = ui.inspectedKey
        Toggle()
        assert(not highlight.middle:IsShown() and ui.inspectedKey == part, id .. " changed focus on close")
        if not snap and name == "Gradient and gloss" then
            -- A newer pick in the same home uses the same row cache and must win over the moving fold.
            local targetRow
            for _, item in ipairs(ui.entries) do
                if item.setting and item.setting.control:match("%.health_tenths$") then targetRow = item.setting end
            end
            assert(targetRow, "missing health segments row")
            Position()
            World.FireScript(Header(), "OnClick", "LeftButton")
            assert(ui:Reveal(ui.scope, "Health", targetRow))
            local selected = scroll:GetVerticalScroll()
            ui.sectionFold.driver:Stop()
            assert(scroll:GetVerticalScroll() == selected and not ui.revealSetting, "old fold replaced newer pick")
            Toggle()
        end
        scroll:SetHeight(6000)
        ui:RefreshSelection()
    end
    local ui = Editor("player")
    Section(ui, "Health bar", "Gradient and gloss", false)
    Section(ui, "Health bar", "Opacity", true)
    assert(ui.inspectedKey == "Opacity" and ui.unitBox._msuf2MarkedPart == "Health", "health opacity preview")
    Section(ui, "Power bar", "Opacity", true)
    assert(ui.inspectedKey == "Opacity" and ui.unitBox._msuf2MarkedPart == "Power", "power opacity preview")
    Section(ui, "Health text", "Left", false)
    assert(ui.inspectedSetting and ui.inspectedSetting.textSlot == "left", "left text slot")
    Section(ui, "Health text", "Right", true)
    assert(ui.inspectedSetting and ui.inspectedSetting.textSlot == "right", "right text slot")
    Section(Editor("gf_party"), "Health bar", "Gradient and gloss", true)
    db.general.reduceMotion, mw.env.IsShiftKeyDown = motion, shift
end
-- A wheel notch belongs to the editor column while it can move and to the outer page at a settled edge.
do
    local motion, shift, ctrl = db.general.reduceMotion, mw.env.IsShiftKeyDown, mw.env.IsControlKeyDown
    db.general.reduceMotion = true
    mw.env.IsShiftKeyDown = function() return false end
    mw.env.IsControlKeyDown = mw.env.IsShiftKeyDown
    local ui = Editor("player")
    -- Older catalogs keep the text style controls in Whole frame.
    local style = ui.homes.byKey["Text style"] and "Text style" or "Whole frame"
    assert(M.UnitEditorHomes.Open(ui, style))
    mw:RunTimers()
    local page, inner = M.scrollFrame, ui.inspectorPanel
    local function Position(scroll, child, offset)
        child:SetHeight(scroll:GetHeight() + 320)
        scroll:_msuf2RefreshScrollBar()
        scroll:SetVerticalScroll(offset)
    end
    Position(page, M.scrollChild, 128)
    assert(inner._msuf2MaxScroll == 0, "Text style should fit")
    World.FireScript(inner, "OnMouseWheel", 1)
    assert(page:GetVerticalScroll() == 64 and inner:GetVerticalScroll() == 0, "empty area under Shadow blocked page up")
    World.FireScript(ui.inspectorChild, "OnMouseWheel", -1)
    assert(page:GetVerticalScroll() == 128 and ui.homeKey == style, "empty area did not scroll the page back")
    ui.inspectorChild:SetHeight(inner:GetHeight() + 0.5)
    inner:_msuf2RefreshScrollBar()
    World.FireScript(inner, "OnMouseWheel", -1)
    assert(page:GetVerticalScroll() == 192 and inner:GetVerticalScroll() == 0, "rounding swallowed a wheel notch")
    assert(M.UnitEditorHomes.Open(ui, "Name"))
    mw:RunTimers()
    Position(page, M.scrollChild, 128)
    for _, scroll in ipairs({ inner, ui.listScroll }) do
        Position(scroll, scroll:GetScrollChild(), 0)
        World.FireScript(scroll, "OnMouseWheel", -1)
        assert(scroll:GetVerticalScroll() > 0 and page:GetVerticalScroll() == 128, "one notch moved the wrong column")
        scroll:SetVerticalScroll(320)
        World.FireScript(scroll, "OnMouseWheel", -1)
        assert(scroll:GetVerticalScroll() == 320 and page:GetVerticalScroll() == 192, "bottom edge swallowed wheel")
        World.FireScript(scroll, "OnMouseWheel", 1)
        assert(scroll:GetVerticalScroll() < 320 and page:GetVerticalScroll() == 192, "reverse wheel skipped local scroll")
        scroll:SetVerticalScroll(0)
        World.FireScript(scroll, "OnMouseWheel", 1)
        assert(page:GetVerticalScroll() == 128 and ui.homeKey == "Name", "top edge changed selection or blocked page")
    end
    db.general.reduceMotion, mw.env.IsShiftKeyDown, mw.env.IsControlKeyDown = motion, shift, ctrl
end

-- 6. The inline text color in the preview.
do
    -- A world of its own: the parts above leave Target switched off and its name recolored.
    local mw = World.Open(root, client, { open = false, keepFlush = true, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = UnitInputs })
    assert(mw:OpenNativePage("home") ~= false)
    mw:RunTimers()
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local core, M, db = mw.core, mw.M, mw.env.MSUF_DB
    db.general.nameClassColor, db.general.npcNameRed = true, true
    db.target.enabled, db.targettarget.enabled, db.targettarget.showToTInTargetName = true, true, true
    core.UF.Config.Refresh()
    if not core.UF.frames.target then assert(core.UF.Factory.SpawnAll()) end
    core.UF.Apply("target")
    local ui
    local function RGB(text)
        local r, g, b = text:GetTextColor()
        return ("%.2f %.2f %.2f"):format(r, g, b)
    end
    local function Choose(mode)
        local widget, _
        widget, _, ui = Rows.Show(mw, "target", function(row) return row.control == "menu2.uf_target.unit.inline_text.color" end)
        widget._msuf2CommandAction.set(mode)
        M.ApplyService.Flush()
        mw:RunTimers()
        ui.unitBox:RequestRefresh()
        mw:RunTimers()
        return ui.unitBox._unitScene
    end
    local PRIEST, WARRIOR, ROGUE, ENEMY, NEUTRAL, FONT = "0.25 0.75 0.50", "0.05 0.95 0.50", "0.20 0.80 0.50", "0.85 0.10 0.10",
        "1.00 1.00 0.00", "1.00 1.00 1.00"
    local brute = { exists = true, name = "Brute", player = false, class = "WARRIOR", reaction = 2, dead = false }
    local healer = { exists = true, name = "Healer", player = true, class = "PRIEST", reaction = 5, dead = false }
    local rogue = { exists = true, name = "Rogue", player = true, class = "ROGUE", reaction = 5, dead = false }
    for _, case in ipairs({
        { "a player behind an NPC", brute, healer, AUTO = PRIEST, TOT_NAME = PRIEST, TARGET_NAME = ENEMY, NPC = FONT, DEFAULT = FONT },
        { "an NPC behind a player", rogue, brute, AUTO = ENEMY, TOT_NAME = ENEMY, TARGET_NAME = ROGUE, NPC = ENEMY, DEFAULT = FONT },
        { "no target", nil, nil, AUTO = WARRIOR, TOT_NAME = WARRIOR, TARGET_NAME = NEUTRAL, NPC = FONT, DEFAULT = FONT },
    }) do
        units.target, units.targettarget = case[2], case[3]
        for _, mode in ipairs({ "AUTO", "TOT_NAME", "TARGET_NAME", "NPC", "DEFAULT" }) do
            local label = case[1] .. ", " .. mode
            local scene = Choose(mode)
            local frame = scene:Frame()
            if case[2] then
                local live = core.UF.frames.target
                live:Show()
                core.UFText.UpdateInline(live, "PLAYER_TARGET_CHANGED", "target")
                local shown, sample = live.totInlineText:GetText(), frame.totInlineText:GetText()
                assert(shown == case[3].name and sample == case[3].name,
                    ("%s: the live frame names %s, the preview %s"):format(label, tostring(shown), tostring(sample)))
                assert(RGB(live.totInlineText) == case[mode], label .. ": the live name is " .. RGB(live.totInlineText))
            end
            assert(RGB(frame.totInlineText) == case[mode], label .. ": the preview shows " .. RGB(frame.totInlineText) .. ", not " .. case[mode])
            asked = {}
            scene:RefreshData()
            local calls = table.concat(asked, ", ")
            asked = nil
            assert(calls == "", label .. ": the sample paint asked " .. calls)
        end
    end
    -- A tried-on profile brings its own colors.
    for mode, want in pairs({ AUTO = "0.11 0.22 0.33", TARGET_NAME = "0.44 0.55 0.66", DEFAULT = FONT }) do
        local scene = Choose(mode)
        scene.choiceProfile = setmetatable({ classColors = { WARRIOR = { .11, .22, .33 } }, npcColors = { neutral = { .44, .55, .66 } } },
            { __index = db })
        scene:RefreshData()
        scene.choiceProfile = nil
        assert(RGB(scene:Frame().totInlineText) == want, mode .. ": the tried-on profile shows " .. RGB(scene:Frame().totInlineText))
    end
end
-- A gradient strength of 0% is a choice: its slider, its arrows and its switch all keep it.
do
    local general = db.general
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local function Widget(tail)
        return (Rows.Show(mw, GLOBAL, function(row) return row.control and row.control:find("menu2.opt.bars.global.gradient." .. tail, 1, true) end))
    end
    for kind, keys in pairs({ health = { "enableGradient", "gradientStrength", "enable.gradient" },
        power = { "enablePowerGradient", "powerGradientStrength", "enable.power.gradient" } }) do
        local function Switch(on)
            Widget(keys[3])._msuf2CommandAction.set(on)
            assert(general[keys[1]] == on, keys[1] .. " was not saved")
        end
        local function Saved(where, value)
            local drawn = mw.core.UF.ResolveBarGradient(db.player, general, keys[1])
            assert(general[keys[2]] == value and drawn.enabled and drawn.strength == (value or .45),
                ("%s %s: saved %s, drawn %s"):format(keys[2], where, tostring(general[keys[2]]), tostring(drawn.strength)))
        end
        Switch(true)
        for _, value in ipairs({ .2, 0 }) do
            Widget(kind .. ".strength")._msuf2CommandAction.set(value)
            Saved("after the slider", value)
        end
        Click(Widget(kind .. ".direction.left"))
        Saved("after an arrow", 0)
        Switch(false)
        Switch(true)
        Saved("after the switch", 0)
    end
end
-- The group role icon keeps the roles the player picked while it is off; an untouched first switch-on still shows all three.
do
    local ROLES = { "roleIconShowTank", "roleIconShowHealer", "roleIconShowDPS" }
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    for _, scope in ipairs({ "party", "raid" }) do
        local conf = mw.core.GF.GetConf(scope)
        local function Toggle(key, where, icon, tank, healer, dps)
            Click((Rows.Show(mw, scope, "gf_" .. scope .. "." .. key)))
            assert(conf.roleIcon == icon and conf.roleIconShowTank == tank and conf.roleIconShowHealer == healer
                and conf.roleIconShowDPS == dps, ("%s, %s: icon %s, roles %s/%s/%s"):format(scope, where, tostring(conf.roleIcon),
                tostring(conf.roleIconShowTank), tostring(conf.roleIconShowHealer), tostring(conf.roleIconShowDPS)))
        end
        conf.enabled, conf.roleIcon = true, false
        for _, key in ipairs(ROLES) do conf[key] = false end
        Toggle("roleIcon", "first on", true, true, true, true)
        Toggle("roleIcon", "untouched off", false, false, false, false)
        Toggle("roleIcon", "on again", true, true, true, true)
        Toggle("roleIconShowDPS", "DPS hidden", true, true, true, false)
        Toggle("roleIcon", "off with DPS hidden", false, true, true, false)
        Toggle("roleIcon", "on with DPS hidden", true, true, true, false)
    end
end
-- Reset counts only what its click can write: a changed value under a switch that is off again offers no dead button.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    -- The click compares with the factory profile, so this world starts from it.
    local mw = World.Open(root, client, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
        beforeCore = function(world)
            World.InstallNativeUnitInputs(world)
            local env = world.env
            env.C_EncodingUtil = codec.New()
            env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
                { __index = env.Enum })
        end })
    local M, db = mw.M, mw.env.MSUF_DB
    local ui = Rows.Open(mw, "player")
    local part, switch = Rows.Find(ui, "player.oocFadeEnabled")
    local _, alpha = Rows.Find(ui, "player.oocFadeAlpha")
    local _, other = Rows.Find(ui, "player.hpBarAlpha")
    local access = M.EditorSpecs.RowAccess
    local fade, opacity, health = access(switch, "player"), access(alpha, "player"), access(other, "player")
    local prompt, count
    M.ShowPrompt = function(_, spec) prompt = spec return true end
    local function Offers(expected, where)
        assert(ui:SelectPart(part.key, true, nil, "all"))
        ui:RefreshSelection()
        mw:RunTimers()
        local reset = ui.resetPart
        local shown = reset and reset:IsVisible() or false
        prompt, count = nil, #M.UnitEditorReset.List(ui, part)
        if shown then World.FireScript(reset, "OnClick", "LeftButton") end
        assert(shown == (expected > 0) and count == expected and (prompt ~= nil) == shown, where .. ": Reset shown " .. tostring(shown)
            .. ", lists " .. count .. ", asks " .. tostring(prompt ~= nil))
    end
    local function Write(row, value) row.write(value) mw:RunTimers() end
    assert(not fade.get() and opacity.get() == 0.5)
    local before = health.get()
    Offers(0, "fresh")
    Write(fade, true)
    Write(opacity, 0.3)
    Offers(2, "fade on")
    Write(fade, false)
    Offers(0, "fade off again")
    assert(db.player.oocFadeAlpha == 0.3, "the hidden value was lost")
    Write(health, 0.4)
    Offers(1, "fade off, another change")
    assert(prompt.onAccept() and health.get() == before and db.player.oocFadeAlpha == 0.3, "Reset wrote the wrong rows")
    mw:RunTimers()
    Write(fade, true)
    Offers(2, "fade on again")
    assert(prompt.onAccept() and not fade.get() and opacity.get() == 0.5)
    mw:RunTimers()
    Offers(0, "after reset")
end
-- Aura bars place their own texts and have no swipe, so the icon-only rows wait for "Show as Bars" and keep their values.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local retail = mw.core.Client.IsRetail
    local model = mw.core.MSUF_Auras3.MenuModel
    local motion, party = db.general.reduceMotion, mw.core.GF.GetConf("party")
    db.general.reduceMotion, party.enabled = true, true
    local UNIT = { icon = { "showcooldownswipe", "auras3-cooldown-swipe-direction", "auras3-cooldown-anchor", "cooldowntextoffsetx",
        "cooldowntextoffsety", "stack-anchor", "stacktextoffsetx", "stacktextoffsety" },
        both = { "showcooldowntext", "cooldowntextsize", "cooldowndecimalseconds", "showstackcount", "stacktextsize" } }
    local GROUP = { icon = { "showcooldownswipe", "cooldown-swipe-direction", "cooldownanchor", "cooldownx", "cooldowny", "stackanchor",
        "stackx", "stacky" }, both = { "showcooldown", "cooldownsize", "cooldowndecimalseconds", "showstacks", "stacksize" } }
    local function Find(ui, id)
        local part, row = Rows.Find(ui, function(setting) return setting.control == id end)
        return row, part
    end
    for _, case in ipairs({ { "target", UNIT, "menu2.uf_target.auras.unit-workspace.lane.", "menu2.uf_target.auras.style.lane." },
        { "gf_party", GROUP, "menu2.gf_auras.auras.group-workspace.lane.", "menu2.gf_auras.auras.group-style.lane." } }) do
        local scope, rows = case[1], case[2]
        for _, lane in ipairs({ "buff", "debuff" }) do
            local ui = Editor(scope)
            local prefix, where = case[4] .. lane .. ".", scope .. " " .. lane
            local function Access(token)
                local row = assert(Find(ui, prefix .. token), where .. " has no " .. token)
                return assert(M.EditorSpecs.RowAccess(row, scope), token), row
            end
            local saved = {}
            for _, token in ipairs(rows.icon) do saved[token] = Access(token).get() end
            local function Check(bars)
                for token, value in pairs(saved) do
                    local access = Access(token)
                    assert(access.enabled() == not (bars and retail), where .. ": " .. token .. " ignores bars " .. tostring(bars))
                    assert(access.get() == value, where .. ": " .. token .. " lost its value")
                end
                for _, token in ipairs(rows.both) do assert(Access(token).enabled(), where .. ": " .. token .. " is locked") end
            end
            Check(false)
            if retail then
                local function Bars(value)
                    local bars = Find(ui, case[3] .. lane .. ".layout.show-as-bars")
                    M.EditorSpecs.RowAccess(bars, scope).write(value)
                    mw:RunTimers()
                end
                Bars(true)
                Check(true)
                -- The painted section: its switch is grey, its heading still folds and its text rows still take a click.
                local _, part = Find(ui, prefix .. "showcooldownswipe")
                assert(ui:SelectPart(part.key, true, nil, "all"))
                ui:RefreshSelection()
                World.OpenSections(ui)
                mw:RunTimers()
                local widgets, anchor = ui.unitEditorWidgets, select(2, Access(rows.icon[3]))
                local _, label, off = M.Widgets.DisabledReasonText(assert(widgets[anchor.key], "the anchor is not painted"))
                assert(label == "Show as Bars" and off == true, where .. ": wrong reason " .. tostring(label))
                local _, stack = Access(rows.icon[6])
                _, label, off = M.Widgets.DisabledReasonText(assert(widgets[stack.key], "the stack anchor is not painted"))
                assert(label == "Show as Bars" and off == true, where .. ": wrong stack reason " .. tostring(label))
                local _, swipe = Access("showcooldownswipe")
                local text, textRow = Access(rows.both[1])
                local function Head()
                    for _, entry in ipairs(ui.entries) do
                        if entry.disclosure and entry.switch == swipe then return entry, ui.currentRows.disclosures[entry.heading] end
                    end
                end
                local entry, frame = Head()
                assert(entry and entry.expanded and not widgets[swipe.key]:IsEnabled(), where .. ": the swipe switch is not greyed")
                for _, expanded in ipairs({ false, true }) do
                    Click(frame)
                    entry, frame = Head()
                    assert(entry.expanded == expanded, where .. ": the Cooldown section does not fold")
                end
                local widget = ui.unitEditorWidgets[textRow.key]
                assert(widget:IsVisible() and widget:IsEnabled(), where .. ": Show Cooldown Text is not usable")
                local shown = text.get()
                Click(widget)
                assert(text.get() == not shown, where .. ": Show Cooldown Text did not switch")
                Click(ui.unitEditorWidgets[textRow.key])
                assert(text.get() == shown)
                Bars(false)
                Check(false)
            else
                -- The Classic clients draw no aura bars: a flag from another client locks nothing.
                if scope == "target" then model.WriteLaneAuraBars("target", lane, true)
                else party.auras[lane].showAuraBars = true end
                M.UnitEditorAuraRows.Invalidate()
                Check(true)
                if scope == "target" then model.WriteLaneAuraBars("target", lane, false)
                else party.auras[lane].showAuraBars = nil end
                M.UnitEditorAuraRows.Invalidate()
            end
        end
    end
    db.general.reduceMotion = motion
end
print("PASS restored 7.0 rows (Target inline text, Focus Target Enable, Icon Skins, Group Frames, Global Aura Appearance, search, player buff switches): " .. client)
