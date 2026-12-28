local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, mode = arg[2] or "Mainline", arg[3] or "resize"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local surfaces = {}
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world) MenuWorld.InstallNativeUnitInputs(world) end }, arg[4])
local M = mw.M
local checks, width = 0, 1000
M.GetContentMetrics = function() return width, 900 end
M.Theme.ReducedMotionEnabled = function() return true end
local function Check(ok, why)
    checks = checks + 1
    assert(ok, why .. "\n" .. table.concat(mw.world.reported, "\n"))
end
local function Settle()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    M.Theme.StopAllMenuAnimations()
end
local function Category(key)
    M.ColorsSetPainterCategory(key)
    Settle()
end
local function SetBarMode(value)
    local row
    for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:match("appearance%.bar%.mode$") then row = widget break end
    end
    assert(row, "missing global Bar mode control")
    for _, button in ipairs(row.buttons or {}) do
        if button._msuf2Value == value then MenuWorld.FireScript(button, "OnClick", "LeftButton") break end
    end
    Settle()
    Check(row:GetValue() == value, "Bar mode did not select " .. value)
end
local function SectionSelected(id, expected)
    local section = M.cache.opt_colors.sections[id]
    Check(section ~= nil, "missing section " .. id)
    local parent = section._msuf2CollapsibleEntry and section._msuf2CollapsibleEntry.outer or section
    while parent and parent ~= M.cache.opt_colors.wrapper do
        if not parent:IsShown() then
            Check(not expected, "selected category is hidden: " .. id)
            return
        end
        parent = parent:GetParent()
    end
    Check(expected, "inactive category is still shown: " .. id)
end
local function ColorOwner(sectionId, label)
    local section = M.cache.opt_colors.sections[sectionId]
    if section then M.Widgets.EnsureSectionContent(section) end
    local entry = section and section._msuf2CollapsibleEntry
    while entry and entry.ancestorEntry do entry = entry.ancestorEntry end
    for _, owner in ipairs(entry and entry._msuf2ColorContextOwners or {}) do
        if owner._msuf2ColorLabel == label or owner._msuf2ColorLabel == M.Tr(label) then return owner end
    end
end
local originalSurface = M.PreviewHelpers.NewRuntimeUnitSurface
M.PreviewHelpers.NewRuntimeUnitSurface = function(...)
    local surface = originalSurface(...)
    if mode == "resources" then
        local refresh = surface.Refresh
        function surface:Refresh(sample)
            -- Exercise populated native aura lanes even with factory auras off.
            if sample then sample.auraForceStandard = true end
            return refresh(self, sample)
        end
    end
    surfaces[#surfaces + 1] = surface
    return surface
end
Check(mw:Select("opt_colors") ~= false, "Colors did not open")
Settle()
if mode == "resize" then
    local preview = mw.world.core.UFPreview
    local refresh = preview.Refresh
    local db = mw.world.core.UF.Config.GetDB()
    db.general.unitPreviewGuidesEnabled = true
    local fallbackBadge = flavor ~= "Mainline" and flavor ~= "Forever"
    if fallbackBadge then
        local texture = mw.env.C_Texture
        mw.env.C_Texture = setmetatable({ GetAtlasInfo = function(atlas)
            if atlas ~= "UI-HUD-UnitFrame-SmallCircle" then return texture.GetAtlasInfo(atlas) end
        end }, { __index = texture })
    end
    db.player.showLevelIndicator, db.player.levelIndicatorForeverBadge = true, true
    mw.core.UF.Config.Refresh()
    mw.core.ApplyService.NoteWrite()
    local function ReopenColors(lateChange)
        Check(mw:Select("home") ~= false, "Colors could not return to the dashboard")
        Settle()
        local calls, host, originalWidth, detached = {}, nil, nil, false
        preview.Refresh = function(box, reason)
            if box._msuf2ColorPainterUnitKey then
                calls[box] = (calls[box] or 0) + 1
                if lateChange == "width" and not host then
                    host = box:GetParent()
                    originalWidth = host:GetWidth()
                    host:SetWidth(originalWidth + 4)
                end
            end
            local result = refresh(box, reason)
            if lateChange == "attachment" and not detached and box._msuf2ColorPainterUnitKey == "target" then
                detached = true
                M.ReleasePinnedPreviews("COLORS_SETTLE_FIXTURE", nil, "opt_colors")
            end
            return result
        end
        Check(mw:Select("opt_colors") ~= false, "Colors did not reopen")
        Settle()
        preview.Refresh = refresh
        if host then host:SetWidth(originalWidth) end
        local boxes = 0
        for box, count in pairs(calls) do
            if box._msuf2ColorPainterUnitKey == "target" then
                Check(not box.dragFrame and not box.sidebar and not box._msuf2SelectionBar and #box.handles == 0,
                    "Colors built a second layout editor")
                Check(not box.handleArenaTrinket, "read-only sample declared the arena editor's trinket")
                Check(box.handleAuraBuffs and box.handleAuraDebuffs and box.handleAuraBuffs:GetParent() == box.canvas
                    and box.handleAuraDebuffs:GetParent() == box.canvas,
                    "target aura hits left the color canvas")
            else
                Check(box._msuf2ColorPainterUnitKey == "player" and #box.handles > 0,
                    "Colors lost the owner of the page's preview controls")
                local scene = box._unitScene
                local body = scene:Frame()
                local ring = body.levelBackdropRing
                Check(box.layerVisibility.status == false and not body.levelText:IsShown(), "Colors left status text visible")
                Check(not body.levelBackdrop:IsShown() and not (ring and ring:IsShown()), "Colors left an empty level badge")
                scene:SetLayerFilter(nil)
                Check(body.levelText:IsShown() and body.levelBackdrop:IsShown(), "level badge did not restore with its number")
                Check(not fallbackBadge or (ring and ring:IsShown()), "fallback ring did not restore")
                scene:SetLayerFilter(box.layerVisibility)
            end
            Check(box.zoomBar and box.zoomBar:IsShown() and box.canvas and box.mock and box.mock._body,
                "color preview lost its zoom controls or live scene")
            Check(box.handleAuraBuffs and box.handleAuraDebuffs and box.handleAuraBuffs ~= box.handleAuraDebuffs,
                "Colors lost distinct aura click anchors")
            Check(box.layerVisibility.guides == true, "settlement overwrote the rendered guide state")
            boxes = boxes + 1
            if lateChange then
                Check(count >= 2, "settlement skipped the render after a late " .. lateChange .. " change")
            else
                Check(count == 1, "settlement redrew an already rendered preview")
            end
            Check(box:IsShown(), "settlement left a preview hidden")
        end
        Check(boxes == 2, "reopening Colors lost either unit preview")
        return calls
    end
    local function CheckAuraFocus(boxes, expected)
        for box in pairs(boxes) do
            local scene, unit = box._unitScene, box._msuf2ColorPainterUnitKey
            local body = scene:Frame()
            if not expected then
                -- Keep both lanes populated even when factory auras are off.
                scene.sample.auraForceStandard = true
                Check(scene:RefreshData(true), unit .. " could not paint aura samples")
            end
            local pool, hosts = body._msufGFFrameAuraPreviews, body._msufGFFrameAuraPreviewHosts
            for _, key in ipairs({ "buff", "debuff" }) do
                local count = 0
                for i = 1, pool.used do
                    local icon = pool[i]
                    if icon._sceneAuraLayoutHost == hosts[key] then
                        local region = icon._texture
                        Check(region:GetTexture() ~= nil, unit .. " missing " .. key .. " texture")
                        -- The stub's IsVisible only checks the region itself.
                        while region and region:IsShown() and region:GetAlpha() > 0 and region ~= body do
                            region = region:GetParent()
                        end
                        Check((region == body and body:IsShown()) == expected, unit .. " wrong " .. key .. " texture visibility")
                        count = count + 1
                    end
                end
                Check(count > 0 and hosts[key]:IsShown() == expected, unit .. " wrong " .. key .. " lane visibility")
            end
        end
    end
    ReopenColors()
    ReopenColors("width")
    local unitBoxes = ReopenColors("attachment")
    CheckAuraFocus(unitBoxes, false)
    Category("auras")
    CheckAuraFocus(unitBoxes, true)
    Category("unit")
    CheckAuraFocus(unitBoxes, false)
    Category("auras")
    width = 1500
    mw.win.maximizeButton:Click()
    Settle()
    Category("accessibility")
    width = 1000
    mw.win.maximizeButton:Click()
    Settle()
    Check(M.colorsPainterCategory == "accessibility", "resize changed selected category")
    SectionSelected("workbench_accessibility", true)
    SectionSelected("colors_auras", false)
    for _, key in ipairs({ "resources", "auras", "accessibility", "unit" }) do
        Category(key)
        local section = ({ resources = "colors_power", auras = "colors_auras",
            accessibility = "workbench_accessibility", unit = "colors_appearance" })[key]
        SectionSelected(section, true)
        width = 1500
        mw.win.maximizeButton:Click()
        Settle()
        SectionSelected(section, true)
        width = 1000
        mw.win.maximizeButton:Click()
        Settle()
        SectionSelected(section, true)
    end
else
    Category("resources")
    local powerSurface = assert(surfaces[#surfaces])
    local frame = assert(powerSurface.scene.frame)
    Check(frame.targetPowerBar:IsShown(), "resource power sample is missing")
    for index, icon in ipairs(frame._msufGFFrameAuraPreviews or {}) do
        Check(not icon:IsVisible(), "resource strip shows aura sample " .. index)
    end
    Check(frame._msufGFFrameAuraPreviews == nil, "resource strip built aura samples")
    for _, key in ipairs({ "hpBar", "incomingHealBar", "absorbBar", "healAbsorbBar", "tempMaxHealthBar",
        "nameText", "raidTargetIcon", "MSUFPortraitHolder" }) do
        local region = frame[key]
        Check(not region or not region:IsShown(), "resource strip leaks " .. key)
    end
    local powerRow = powerSurface.root.parent:GetParent()
    MenuWorld.FireVisibilityScripts(powerRow:GetParent())
    local pickers = 0
    M.Widgets.OpenColorContextPicker = function() pickers = pickers + 1 end
    powerRow:Click("LeftButton")
    Settle()
    local power = M.cache.opt_colors.sections.colors_power._msuf2CollapsibleEntry
    Check(power and power.open, "resource click did not open power selection")
    local resourceRow
    for _, child in ipairs({ powerRow:GetParent():GetChildren() }) do
        if child ~= powerRow and child:GetObjectType() == "Button" then resourceRow = child end
    end
    Check(resourceRow ~= nil, "class resource click target is missing")
    resourceRow:Click("LeftButton")
    Settle()
    local cp = M.cache.opt_colors.sections.colors_class_power._msuf2CollapsibleEntry
    Check(cp and cp.open, "resource click did not open class resource selection")
    Check(pickers == 0, "resource selection click opened a color picker")
    local function Control(suffix)
        suffix = suffix:gsub("_", ".")
        for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
            local record = widget._msuf2RuntimeControlRecord
            if record and record.controlId:sub(-#suffix) == suffix then return widget end
        end
        error("missing color control " .. suffix)
    end
    for _, token in ipairs({ "ENERGY", "MANA", "RAGE" }) do
        Control("power.editor.resource_selector")._msuf2OnValueChanged(token)
        Settle()
        Check(M.colorsPowerToken == token, "power selector rejected " .. token)
        Check(powerSurface.scene.sample.powerToken == token, "power preview retained old resource")
    end
    local choice = flavor == "Mainline" and "HOLY_POWER" or "COMBO_POINTS"
    Control("class_power.editor.resource_selector")._msuf2OnValueChanged(choice)
    Settle()
    Check(M.colorsCPToken == choice, "class resource selector rejected selection")
    -- One native bar has no slots to color: the page greys those options and keeps them in place.
    if flavor == "Mainline" then
        local names = { "class_power.resource_slots.mode", "class_power.full_resource.enabled", "class_power.full_resource.color",
            "class_power.resource_slots.reset", "class_power.full_resource.reset", "class_power.resource_slots.slot.1",
            "class_power.resource_slots.slot.4" }
        for _, case in ipairs({ { "HOLY_POWER", true }, { "WHIRLWIND", false }, { "HOLY_POWER", true } }) do
            Control("class_power.editor.resource_selector")._msuf2OnValueChanged(case[1])
            Settle()
            for _, name in ipairs(names) do
                local widget = Control(name)
                Check(widget:IsShown(), case[1] .. " hides " .. name)
                Check((widget._msuf2AppliedEnabled ~= false) == case[2], case[1] .. (case[2] and " disables " or " offers ") .. name)
            end
        end
    end
    Category("auras")
    Check(not powerSurface.root:IsActive(), "hidden resources retained an active scene")
    Category("resources")
    Check(powerSurface.root:IsActive(), "returning to resources did not reactivate its scene")
    Check(powerSurface.scene.sample.powerToken == "RAGE", "cached resources lost selected power")
end

-- The optional Suite attaches as one combined Suite tab whose preview chrome and Quick Palette stay hidden.
if mode == "resize" and (flavor == "Mainline" or flavor == "Forever") then
    local link = mw.world.core.SuiteLink
    local builds = 0
    link.HasColorsCategory = function() return true end
    link.BuildColorsCategory = function(_, builder)
        builds = builds + 1
        builder:CollapsibleSection("colors_suite_editors", "Edited in Module Previews", 42, true)
        builder:CollapsibleSection("colors_suite_combat", "Combat Text & Alerts", 42, false)
    end
    local function FindSuiteTab()
        for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
            if widget.buttons and widget.values then
                for i, value in ipairs(widget.values) do
                    if value.value == "suite" then return widget, widget.buttons[i] end
                end
            end
        end
        error("missing single Suite tab on the Colors page")
    end
    local function FindSectionFrame(title)
        local stack = { M.cache.opt_colors.wrapper }
        while #stack > 0 do
            local frame = table.remove(stack)
            if frame.title and frame.title.GetText and frame.title:GetText() == title then return frame end
            for _, child in ipairs(frame.GetChildren and { frame:GetChildren() } or {}) do stack[#stack + 1] = child end
        end
    end
    local function ReopenAt(w)
        mw:Select("home")
        width = w
        mw:Select("opt_colors")
        Settle()
        return FindSuiteTab()
    end
    -- A persisted split key from an older session falls back onto the single Suite tab.
    M.SetMenuStateValue("colorsPainterCategory", "colors_suite_announcements")
    local wide, suiteBtn = ReopenAt(1450)
    Check(M.colorsPainterCategory == "suite", "legacy split Suite selection did not normalize to suite")
    Check(#wide.values == 7, "Editing bar must stay on one row with 7 tabs, got " .. tostring(#wide.values))
    Check(builds == 1, "Suite colors did not build on Suite selection")
    SectionSelected("colors_suite_editors", true)
    local palette = FindSectionFrame("Quick Palette")
    Check(palette and not palette:IsShown() and palette._msuf2FlowHidden == true,
        "Quick Palette stayed visible on the Suite tab")
    local previewHeader = M.cache.opt_colors.pageHeaders and M.cache.opt_colors.pageHeaders[2]
    Check(previewHeader and previewHeader.hostHeight == 0 and not previewHeader.section:IsShown(),
        "Color Preview header stayed visible on the Suite tab")
    local function PreviewBox()
        M.RefreshPinnedPreviews(M.scrollFrame)
        Settle()
        for _, record in ipairs(M._dockedPreviews) do
            if record.stateKey == "colorPreview" and record.pageWrapper == M.cache.opt_colors.wrapper then return record.box end
        end
        error("missing color preview attachment")
    end
    Check(not PreviewBox():IsShown(), "pin refresh reopened the hidden Suite preview")
    Category("unit")
    Check(PreviewBox():IsShown(), "unit preview did not recover after the Suite tab")
    Check(previewHeader and previewHeader.hostHeight > 0 and previewHeader.section:IsShown(),
        "Color Preview header did not recover after the Suite tab")
    Check(palette and palette:IsShown() and not palette._msuf2FlowHidden,
        "Quick Palette did not recover after the Suite tab")
    SectionSelected("colors_suite_editors", false)
    -- Search/deep-link resolution for any colors_suite_* section activates the single Suite tab.
    local resolved = M.cache.opt_colors._msuf2ResolveMissingSection("colors_suite_combat")
    Check(resolved ~= nil and M.colorsPainterCategory == "suite",
        "resolving a Suite color section did not open the Suite tab")
    SectionSelected("colors_suite_combat", true)
    -- Narrow windows keep the exact same 7-tab selector with no overflow menu.
    local narrow = ReopenAt(500)
    Check(#narrow.values == 7 and M.colorsPainterCategory == "suite",
        "narrow resize broke the single Suite tab")
    Category("unit")
    MenuWorld.FireScript(suiteBtn, "OnClick", "LeftButton")
    Check(M.colorsPainterCategory == "suite", "clicking the Suite tab did not switch to Suite")
end
-- The cast picture is created by a deferred refresh. On its first visit
-- both the animated fill and the glyphs have to be selectable. German, so a target that
-- asks for its color by a translated name cannot pass by accident.
if mode == "resize" then
    local x, y = 265, 120
    local w = MenuWorld.Open(root, flavor, {
        locale = "deDE",
        beforeOptions = function(fixture)
            Check(fixture.core.FinalizeLocale() == "deDE", "the German language pack did not load")
        end,
        beforeCore = function(fixture)
            MenuWorld.InstallNativeUnitInputs(fixture)
            fixture.env.GetCursorPosition = function() return x, y end
            local function Released() return false end
            fixture.env.IsControlKeyDown, fixture.env.IsShiftKeyDown, fixture.env.IsModifierKeyDown = Released, Released, Released
        end,
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    })
    local menu, state = w.M
    local build = menu.ColorPainter.Build
    menu.ColorPainter.Build = function(...)
        local frame, data = build(...)
        state = data
        return frame, data
    end
    local sample = w.env.MSUF_DB.player
    sample.showName = true
    sample.portraitMode, sample.portraitBorderStyle, sample.portraitShape = "LEFT", "SOLID", "CIRCLE"
    sample.texLayerEnabled, sample.texLayerGradientEnabled = true, true
    sample.texLayer2Enabled, sample.texLayer2GradientEnabled = true, true
    assert(menu.Open("opt_colors") ~= false)
    w:RunTimers(500)
    state.ShowCategory("cast")
    w:RunTimers(500)
    local box = state.castBox
    local cast = box._castScene:Frame()
    local function Rect(region, l, b, width, height)
        region.GetRect = function(self)
            local s = self:GetEffectiveScale()
            return l / s, b / s, width / s, height / s
        end
    end
    local bar, text
    for _, button in ipairs(state.clickTargets) do
        local region = button._paintAnchor
        if region == box.mock.cast then
            bar = button
            Rect(region, 100, 100, 200, 40)
            Rect(button, 100, 100, 200, 40)
        elseif region == cast.castText then
            text = button
            Rect(region, 110, 110, 20, 20)
            Rect(button, 110, 110, 20, 20)
        else
            Rect(region, 350, 350, 20, 20)
            Rect(button, 350, 350, 20, 20)
        end
    end
    Check(bar and text, "missing first-paint targets")
    Rect(cast.statusBar, 100, 100, 200, 40)
    Rect(cast.statusBar:GetStatusBarTexture(), 100, 100, 120, 40)
    local opened, rows, choose
    menu.Widgets.OpenDropdown = function(_, items, _, callback)
        rows, choose = items, callback
        return true
    end
    menu.Widgets.OpenColorContextPicker = function(_, _, _, initial) opened = initial._msuf2ColorLabel end
    MenuWorld.FireScript(bar, "OnClick", "LeftButton")
    Check(opened == "Castbar background color", "background click opened the wrong color")
    opened, x = nil, 110
    MenuWorld.FireScript(text, "OnClick", "LeftButton")
    Check(not opened and rows and #rows == 2, "text and fill were not offered separately")
    choose(rows[1].value)
    Check(opened == "Castbar text color", "selected glyph did not open the text color")
    opened = nil
    MenuWorld.FireScript(text, "OnClick", "LeftButton")
    local stale, value = choose, rows[2].value
    M.editorBarsScope = "shared"
    SetBarMode("unified")
    state.ShowCategory("unit")
    w:RunTimers(500)
    menu.Widgets.OpenColorContextPicker = function(_, _, _, initial) opened = initial._msuf2ColorLabel end
    Check(ColorOwner("colors_appearance", "Unified bar color"):IsEnabled(),
        "Unit Unified color owner is still disabled in Unified mode")
    stale(value)
    Check(not opened, "a recycled paint target accepted the old category's choice")
    local function Target(region)
        local found
        for _, button in ipairs(state.clickTargets) do
            local anchor = button._paintAnchor
            local left = anchor == region and 100 or 350
            if anchor == region then found = button end
            Rect(anchor, left, 100, 100, 100)
            Rect(button, left, 100, 100, 100)
        end
        return assert(found, "missing decorative target")
    end
    local function Expect(button, point, label)
        opened, x, y = nil, point, 150
        MenuWorld.FireScript(button, "OnClick", "LeftButton")
        Check(opened == label, label .. " expected, got " .. tostring(opened))
    end
    local mock = state.unitBoxes[1].mock
    do
        local flash, hits = menu.Theme.PlayNeonFlash, {}
        menu.Theme.PlayNeonFlash = function(control) hits[control] = true end
        local function SelectName(box, mode)
            local target = Target(box.mock.nameText)
            -- The bar underneath the name must not force a second click.
            Rect(box.mock.hpBG or box.mock, 100, 100, 160, 60)
            Rect(box.mock.nameText, 100, 110, 30, 20)
            Rect(target, 100, 110, 30, 20)
            x, y, hits, rows = 115, 120, {}, nil
            MenuWorld.FireScript(target, "OnClick", "LeftButton")
            Check(not rows, "a name click asked to choose the underlying bar")
            w:RunTimers(500)
            local modes = menu.cache.opt_colors.sections.colors_font.textModes
            Check(modes and hits[target] and hits[modes[mode]], "no matching name mode for " .. mode)
            Check(not hits[modes[mode == "npc" and "player" or "npc"]], "unrelated name mode highlighted")
            Check((hits[modes.default] == true) == (modes[mode]:GetValue() == "DEFAULT"), "wrong default color link")
            return modes.default
        end
        local color = SelectName(state.unitBoxes[1], "player")
        SelectName(state.unitBoxes[2], "npc")
        local modes = menu.cache.opt_colors.sections.colors_font.textModes
        local savedPlayerMode = modes.player:GetValue()
        modes.player._msuf2CommandAction.set("CUSTOM")
        w:RunTimers(500)
        Check(not modes.npc:IsEnabled(), "NPC / Boss Name Color stayed enabled under Custom Player Name Color")
        modes.player._msuf2CommandAction.set(savedPlayerMode)
        w:RunTimers(500)
        Check(modes.npc:IsEnabled(), "NPC / Boss Name Color did not re-enable after Custom Player Name Color")
        menu.Theme.PlayNeonFlash = flash
        Check(not color._msuf2Swatch.M:IsShown() and #color._msuf2ThreeDotTextures == 3, "missing default font color dots")
        MenuWorld.FireScript(color, "OnClick", "LeftButton")
        Check(opened == "Default font color", "dots lost the default color owner")
        opened = nil
    end
    for _, key in ipairs({ "healPred", "absorb", "healAbsorb" }) do
        local bar = assert(mock[key], key)
        local fill = assert(bar:GetStatusBarTexture(), key)
        Check(Target(fill)._paintSpec.sectionId == "colors_bar_colors", key .. " hit outside the fill")
    end
    local function Paint(button, point, key)
        x, y, menu.colorsBrushHex = point, 150, "FF0000"
        MenuWorld.FireScript(button, "OnClick", "LeftButton")
        menu.colorsBrushHex = nil
        w:RunTimers(50)
        local red, green, blue = sample[key .. "R"], sample[key .. "G"], sample[key .. "B"]
        Check(red == 1 and green == 0 and blue == 0, "the red palette brush did not paint " .. key .. ", it is "
            .. tostring(red) .. "/" .. tostring(green) .. "/" .. tostring(blue))
    end
    local color, gradient = "Texture layer color", "Texture layer gradient end"
    local texture = Target(mock.texLayers[1])
    Expect(texture, 120, color)
    Expect(texture, 190, gradient)
    Paint(texture, 120, "texLayerColor")
    Paint(texture, 190, "texLayerGradient2")
    texture = Target(mock.texLayers[2])
    Expect(texture, 120, menu.Tr(color) .. " 2")
    Expect(texture, 190, menu.Tr(gradient) .. " 2")
    Paint(texture, 190, "texLayer2Gradient2")
    local portrait = Target(mock.portrait)
    Expect(portrait, 150, "Background color")
    Expect(portrait, 101, "Border custom color")
    Expect(Target(mock._body.MSUFBorderEdges.left), 101, "Frame outline color")
    local function Health(anchor, frame, background, fill)
        local body = Target(anchor)
        Rect(frame.hpBar, 100, 100, 100, 100)
        Rect(frame.hpBarBG, 100, 100, 100, 100)
        Rect(frame.hpBar:GetStatusBarTexture(), 100, 100, 60, 100)
        Expect(body, 180, background)
        Check(body._paintSpec and body._paintSpec.ownerLabel == fill, "health fill paint target lost its color owner label")
    end
    Health(mock.hpBG, mock._body, "Bar background tint", "Unified bar color")
    menu.scrollFrame:SetVerticalScroll(300)
    MenuWorld.FireScript(state.categoryBar.buttons[2], "OnClick", "LeftButton")
    w:RunTimers(500)
    Check(state.Current() == "group" and menu.scrollFrame:GetVerticalScroll() == 0,
        "group colors opened halfway down the previous category")
    local group = state.groupBox._mock
    local cell = group._cell
    w.env.MSUF_DB.gf_party.gfBarMode = "unified"
    M.Refresh()
    Settle()
    Expect(Target(cell.MSUFBorderEdges.top), 105, "Group Border Color")
    Health(group, cell, "Background Color", "Health bar color")
    local groupDB = w.env.MSUF_DB.gf_party
    local oldHealth = { groupDB.healthCustomR, groupDB.healthCustomG, groupDB.healthCustomB }
    groupDB.gfBarMode = "GLOBAL"
    local groupTarget = Target(group)
    menu.colorsBrushHex = "FF00FF"
    opened, x, y = nil, 120, 150
    MenuWorld.FireScript(groupTarget, "OnClick", "LeftButton")
    menu.colorsBrushHex = nil
    Settle()
    Check(groupDB.healthCustomR == oldHealth[1] and groupDB.healthCustomG == oldHealth[2]
        and groupDB.healthCustomB == oldHealth[3], "brush stored a hidden group health color while the group follows All frames")
    state.ShowCategory("unit")
    Settle()
    local general = w.env.MSUF_DB.general
    SetBarMode("class")
    M.editorBarsScope = "shared"
    local target = Target(state.unitBoxes[1].mock.hpBG)
    local oldR, oldG, oldB = general.unifiedBarR, general.unifiedBarG, general.unifiedBarB
    opened, x, y = nil, 120, 150
    MenuWorld.FireScript(target, "OnClick", "LeftButton")
    Check(not opened, "a disabled Unified bar color swatch opened the picker: " .. tostring(opened))
    menu.colorsBrushHex = "FF00FF"
    MenuWorld.FireScript(target, "OnClick", "LeftButton")
    menu.colorsBrushHex = nil
    Settle()
    Check(general.unifiedBarR == oldR and general.unifiedBarG == oldG and general.unifiedBarB == oldB,
        "brush stored a Unified color while the preview health bar follows Class color")
end
Check(#mw.world.reported == 0, "menu reported errors")
print("menu_colors_preview_regressions_smoke " .. flavor .. " " .. mode .. ": " .. checks .. " checks pass")
