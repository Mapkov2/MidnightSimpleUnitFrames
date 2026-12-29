-- Icon Skins: the original schema, client gates, exact routes and retained layout.
local root, flavor = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, beforeCore = World.InstallNativeUnitInputs })
World.InstallColorSelect(mw)
local M = mw.M
local Page, Catalog = M.IconSkinsPage, M.RuntimeControlCatalog
local saved, specs, enabled, refuse = {}, {}, true, nil
for i = 1, 5 do
    local key = "test_suite_icon_" .. i
    saved[key] = "DEFAULT"
    specs[i] = {
        key = key, group = "Suite", order = 6 - i,
        label = i == 1 and "Additional defensive cooldown icons" or "Suite icons " .. i,
        icon = "Interface/Icons/Spell_Holy_PowerWordShield",
        read = function() return saved[key] end,
        -- false: the module asks the player first and writes after the answer (the Suite's icon border question).
        write = function(value)
            if refuse == key then return false end
            saved[key] = value
        end,
        available = function() return enabled, "Module off" end,
    }
    assert(Page.RegisterArea(specs[i]))
end
local methods = mw.world.widgets.Methods
local originalStringHeight, lineHeight = methods.GetStringHeight, 13
function methods:GetStringHeight()
    if self.parent and self.parent.skinId and self == self.parent._msuf2Label then
        return lineHeight * math.ceil(#self:GetText() * 8 / math.max(1, self:GetWidth()))
    end
    if not self.parent or self.parent.label ~= self or not self.parent.icons then return originalStringHeight(self) end
    return lineHeight * math.ceil(#self:GetText() * 14 / self:GetWidth())
end

local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
local function Click(button)
    assert(button:IsVisible(), "unreachable button")
    button:Click()
    Settle()
end
local function Open(width)
    M.GetContentMetrics = function() return width, 700 end
    assert(M.SelectPage("icon_skins"))
    Settle()
    return assert(M.cache.icon_skins.skinsUI, "Icon Skins needs the gallery and preview layout")
end
local function Offset(frame)
    local _, _, _, x, y = frame:GetPoint()
    return x, -y
end
local function Inside(frame, parent, pad)
    local x, y = Offset(frame)
    assert(x >= 0 and x + frame:GetWidth() <= parent:GetWidth() + 1, "control outside column")
    assert(y >= 0 and y + frame:GetHeight() + (pad or 0) <= parent:GetHeight() + 1, "control outside measured height")
end
local function CheckStrip(P)
    local bottom = 0
    assert(#P.samples == 10, "one row for each of five products and five registered samples")
    for _, sample in ipairs(P.samples) do
        local _, y = Offset(sample)
        assert(y >= bottom + 6, "next row overlaps wrapped caption or icons")
        Inside(sample, P.preview.scene)
        assert(sample.label:GetWidth() <= sample:GetWidth(), "label outside row")
        for _, icon in ipairs(sample.icons) do
            local _, top = Offset(icon)
            assert(top >= sample.label:GetStringHeight() + 6, "wrapped title overlaps icons")
            Inside(icon, sample)
        end
        bottom = y + sample:GetHeight()
    end
    assert(bottom + 12 <= P.preview.scene:GetHeight(), "last icons clipped")
    local view = P.preview
    assert(view.scroll and view.scroll:GetHeight() > 0, "sample rows need a viewport below the hint")
    assert(view.child:GetHeight() >= bottom * view.host._mockScale, "last preview group unreachable")
    assert(select(2, Offset(view.scroll)) >= select(2, Offset(view.hint)) + view.hint:GetHeight(), "hint overlaps preview")
    return P.preview.scene:GetHeight()
end
local function ScrollOneRow(scroll)
    scroll:SetVerticalScroll(0)
    local shift, ctrl = mw.env.IsShiftKeyDown, mw.env.IsControlKeyDown
    mw.env.IsShiftKeyDown = function() return false end
    mw.env.IsControlKeyDown = mw.env.IsShiftKeyDown
    assert(scroll:GetVerticalScroll() == 0, "gallery did not return to top")
    World.FireScript(scroll, "OnMouseWheel", -1)
    mw.env.IsShiftKeyDown, mw.env.IsControlKeyDown = shift, ctrl
end
local function CheckBounds(P)
    local total, visible = 0, 0
    local viewport, lastBottom, nextRow = P.galleryScroll:GetHeight(), 0, nil
    local seen = {}
    for _, tile in ipairs(P.tiles) do
        assert(not seen[tile.skinId], "duplicate skin")
        seen[tile.skinId] = true
        if tile:IsShown() then
            Inside(tile, P.grid)
            local label = tile._msuf2Label
            assert(label:GetWidth() > 0 and label:GetWidth() <= tile:GetWidth(), "caption outside tile")
            local textBottom = select(2, Offset(tile.icon)) + tile.icon:GetHeight() + select(2, Offset(label)) + label:GetStringHeight()
            assert(textBottom <= tile:GetHeight(), label:GetText() .. " clipped inside its tile")
            local top = select(2, Offset(tile))
            if top > 0 and not nextRow then nextRow = top end
            if top < viewport then
                lastBottom = top + tile:GetHeight()
                assert(lastBottom <= viewport, label:GetText() .. " row ends at " .. lastBottom .. " in viewport " .. viewport)
            end
            visible = visible + 1
        end
    end
    for _, skin in ipairs(mw.core.MSUF_Auras3.IconSkins.List()) do
        assert(seen[skin.value], "missing skin " .. skin.value)
        total = total + 1
    end
    assert(total == #P.tiles and total > 40 and P.tiles[total].skinId == "CUSTOM")
    Inside(P.galleryScroll, P.skins)
    if P.grid:GetHeight() > viewport then
        assert(lastBottom == viewport, "viewport does not end on a whole row")
        local scroll = P.galleryScroll
        ScrollOneRow(scroll)
        local target = scroll._msuf2SmoothScrollTarget or scroll:GetVerticalScroll()
        assert(target > 0 and target == nextRow, "wheel stopped at " .. target .. ", second row starts at " .. tostring(nextRow))
        scroll:SetVerticalScroll(nextRow * 0.75)
        World.FireScript(scroll._msuf2ScrollBar, "OnMouseUp", "LeftButton")
        assert(scroll:GetVerticalScroll() == nextRow, "scrollbar left a partial row after release")
        scroll:SetVerticalScroll(0)
    end
    Inside(P.chipRow, P.skins)
    Inside(P.customize, P.skins)
    for _, chip in ipairs(P.chips) do Inside(chip, P.chipRow) end
    local _, y = Offset(P.galleryScroll)
    assert(y + P.galleryScroll:GetHeight() + 14 < select(2, Offset(P.chipRow)), "gallery spills into chips")
    assert(select(2, Offset(P.chipRow)) + P.chipRow:GetHeight() + 14 < select(2, Offset(P.customize)))
    return visible
end
local function CheckPanel(panel)
    local bottom = -8
    for _, entry in ipairs(panel.builder.collapsibles) do
        local _, y = Offset(entry.outer)
        assert(y >= bottom + 8, "section overlaps previous section")
        assert(entry.contentHeight == entry.body:GetHeight(), "accordion height mismatch")
        if entry.open then
            for _, field in ipairs(entry.body.fields) do
                local widget = field.widget
                if widget:IsShown() then
                    Inside(widget, entry.body, 14)
                    if widget._msuf2ControlKind == "toggle" then
                        assert(Offset(widget) + widget:GetWidth() + 8 + widget._msuf2Label:GetWidth() <= entry.body:GetWidth(), "switch label clipped")
                    end
                end
            end
        end
        bottom = y + entry.outer:GetHeight()
    end
    assert(bottom <= panel.child:GetHeight(), "last section clipped")
end

-- Original control IDs and saved keys captured before the rebuild, independent of the new builders.
local expected = {}
local function Expect(id, key, tab, section)
    expected["menu2.icon_skins." .. id] = { key = key, tab = tab, section = "icon_skins_" .. section }
end
local function Setting(id, key, tab, section) Expect("icon_skins." .. id, key, tab, section) end
Setting("default-skin.family", nil, "skins", "default")
for id, key in pairs({ skin = "styleSkin", gloss = "styleSkinGloss", ["own-color"] = "styleSkinColorOverride",
    ["styleskincolor-alpha"] = "styleSkinColor", ["styleskinglosscolor-alpha"] = "styleSkinGlossColor" }) do
    Setting("default-skin." .. id, "auras3.shared.iconSkinDefault." .. key, "look", "default")
end
Setting("custom-look.icon-shape", "auras3.shared.appearanceIconShapes.buff", "look", "custom")
for id, key in pairs({ ["border-enabled"] = "styleBorderEnabled", ["border-style"] = "styleBorderStyle",
    ["border-thickness"] = "styleBorderThickness", ["border-alpha"] = "styleBorderColor", ["shadow-enabled"] = "styleShadowEnabled",
    ["shadow-size"] = "styleShadowSize", ["shadow-alpha"] = "styleShadowColor" }) do
    Setting("custom-look." .. id, "auras3.shared.appearanceIconStyles.buff." .. key, "look", "custom")
end
for _, kind in ipairs({ "buff", "debuff", "playerDefensives", "targetDots", "externals" }) do
    Setting("where-it-applies." .. kind:lower(), "auras3.shared.appearanceIconStyles." .. kind .. ".styleSkin", "areas", "areas")
end
for key in pairs(saved) do Setting("where-it-applies." .. key, nil, "areas", "areas") end
local function Cast(unit, key) Setting("castbar_shape." .. unit, "general." .. key .. "IconShape", "areas", "castbar_shapes") end
Cast("player", "castbarPlayer")
Cast("target", "castbarTarget")
if flavor ~= "Vanilla" then
    Cast("focus", "castbarFocus")
    Setting("focus_kick_shape", "general.focusKickIconShape", "areas", "focus_shape")
    if flavor ~= "TBC" then Cast("boss", "bossCast") end
    if flavor ~= "Forever" then
        Cast("arena", "arenaCast")
        Expect("unit.trinket_shape", "arena.trinketShape", "areas", "trinket_shape")
    end
end
local function Search(target)
    local ok, found, exact = M.Search.OpenTarget("icon_skins", "", "", nil, nil, target)
    Settle()
    assert(ok and found and exact, "failed search for " .. (target.controlId or target.sectionId))
end
local function Inventory(P)
    local counts, total = {}, 0
    local function Count(widget)
        local record = assert(Catalog.GetForWidget(widget))
        local id = record.controlId
        local want = assert(expected[id], "unexpected control " .. id)
        assert(record.settingKey == (want.key or "") and not record.collision, "binding drift " .. id)
        counts[id] = (counts[id] or 0) + 1
    end
    Count(P.familyBar)
    for _, panel in ipairs({ P.look, P.areas }) do
        for _, entry in ipairs(panel.builder.collapsibles) do
            for _, field in ipairs(entry.body.fields) do Count(field.widget) end
        end
    end
    for id, want in pairs(expected) do
        assert(counts[id] == 1, "missing or repeated " .. id)
        local target = { controlId = id, settingKey = want.key, sectionId = want.section }
        Search(target)
        local _, widget = Catalog.ResolveExactTarget("icon_skins", target)
        assert(P.tab == want.tab and widget:IsVisible(), "hidden search target " .. id)
        if want.tab ~= "skins" then CheckPanel(P[want.tab]) end
        total = total + 1
    end
    return total
end

local homeHeight = M.scrollChild:GetHeight()
local tips, titles, addTooltip = {}, {}, M.AddTooltip
M.AddTooltip = function(widget, title, body, opts)
    tips[widget], titles[widget] = body, title
    return addTooltip(widget, title, body, opts)
end
local stripKey = "icon_skins:icon_skins_strip"
M.accordionState[stripKey] = false
local hidden = assert(M.BuildPageEntry("icon_skins", true))
assert(M.accordionState[stripKey] == false, "hidden build changed the preview state")
assert(hidden.hiddenBuild and hidden.sections.icon_skins_strip, "hidden search build must construct the icon strip")
assert(M.scrollChild:GetHeight() == homeHeight, "hidden search build changed another page's height")
-- A link into the second tab that builds the page lands on that tab.
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = { explicit = true, pageKey = "icon_skins", sectionId = "icon_skins_castbar_shapes" }
local P = Open(1000)
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = nil
assert(P.tab == "areas" and M.cache.icon_skins.sections.icon_skins_castbar_shapes:IsVisible(), "first-open link stayed on Skins")
assert(P.preview.scroll:IsVisible() and CheckStrip(P) > 0, "saved collapse hid the icon preview on entry")
Click(P.preview.hint)
assert(not P.preview.scroll:IsShown(), "the preview cannot be collapsed during this visit")
World.FireScript(M.cache.icon_skins.wrapper, "OnShow")
assert(P.preview.scroll:IsVisible() and CheckStrip(P) > 0, "returning to Icon Skins left the preview empty")
local function CheckSelectedTab(index)
    local tab = P.selector.buttons[index]
    local label = tab._msuf2Label
    local art = tab._msuf2SelectionMotion.driver.art
    local name = P.selector.values[index].text
    assert(tab._msuf2Active and label:IsVisible() and label:GetText() == name, name .. " selected label hidden")
    local r, g, b, a = label:GetTextColor()
    local fill = art._msuf2Fill._msuf2GradientTopColor
    assert(a > 0 and (r ~= fill[1] or g ~= fill[2] or b ~= fill[3]), name .. " text matches selection fill")
    local host = label:GetParent()
    assert(host:GetFrameLevel() > art:GetFrameLevel(), name .. " label starts under its selection fill")
    -- A retained sticky header can change frame levels without changing the selected value.
    host:SetFrameLevel(41)
    art:SetFrameLevel(42)
    P.Layout()
    assert(host:GetFrameLevel() > art:GetFrameLevel(), name .. " label covered after header layout")
end
CheckSelectedTab(2)
-- Each sample card says where its icons are, by its group, and one plain line says where its skin comes from.
local names = {}
for _, sample in ipairs(P.samples) do
    local name, tip = sample.label:GetText(), tips[sample]()
    assert(not names[name], "two sample cards named " .. name)
    names[name] = true
    assert(name:find("^Auras ") or name:find("^Suite "), name .. " does not say where its icons are")
    assert(tip == "Same as default" and Page.ProductSkin(sample.key) == "DEFAULT", sample.key .. " reads " .. tip)
    local title = titles[sample]
    if type(title) == "function" then title = title() end
    assert(title == name, "the tooltip of " .. name .. " is titled " .. tostring(title))
    assert(sample._msuf2TTOwner == "ANCHOR_BOTTOM", name .. " tooltip must open below the sample, clear of the zoom bar")
end
Click(P.selector.buttons[1])
CheckSelectedTab(1)
-- Keep all labels, anchors and search targets. Only the visible rows need live skin layers.
do
    local scroll = P.galleryScroll
    local last = P.tiles[#P.tiles - 1]
    assert(P.tiles[1].paintedStamp and not last.paintedStamp, "first visit painted the whole gallery")
    for y = 0, P.grid:GetHeight(), P.rowStep do
        scroll:SetVerticalScroll(y)
        World.FireScript(scroll, "OnVerticalScroll", y)
    end
    assert(last.paintedStamp, "scrolling left the last gallery row unpainted")
    -- Parent Show can precede native visibility. The first row must paint without a scroll event.
    local visible = scroll.IsVisible
    scroll.IsVisible = function() return false end
    P.tiles[1].paintedStamp = nil
    Click(P.familyBar.buttons[2])
    Click(P.familyBar.buttons[1])
    scroll.IsVisible = visible
    assert(P.tiles[1].paintedStamp and scroll:GetVerticalScroll() == 0, "filter change left the top row blank")
    scroll:SetVerticalScroll(0)
    World.FireScript(scroll, "OnVerticalScroll", 0)
end

local function Field(id)
    return assert(Catalog.Get("menu2.icon_skins.icon_skins." .. id)).widget
end
do
    local function Choose(field, value)
        Click(field)
        for _, entry in ipairs(mw.world.widgets.frames) do
            if entry._msuf2Owner == field and entry._msuf2Value == value and entry:IsVisible() then
                assert(not entry._msuf2DropdownDisabled)
                return Click(entry)
            end
        end
        error("missing dropdown choice " .. value)
    end
    local shape = Field("custom-look.icon-shape")
    local function ReapplyRectangle()
        assert(shape:GetValue() == "RECTANGLE")
        Choose(shape, "RECTANGLE")
        for _, kind in ipairs(mw.core.MSUF_Auras3.MenuModel.ALL_APPEARANCE_KINDS) do
            assert(Page.ProductShape(kind) == "RECTANGLE", kind .. " stayed " .. Page.ProductShape(kind))
        end
    end
    Click(P.customize)
    assert(Page.ProductShape("playerDefensives") == "FOLLOW_PORTRAIT")
    M.ClearHistory()
    local owner, applies = {}, 0
    Page.OnChange(owner, function() applies = applies + 1 end)
    ReapplyRectangle()
    assert(applies == 1, "mixed shape applied " .. applies .. " times")
    ReapplyRectangle()
    Page.OnChange(owner, nil)
    assert(applies == 1, "uniform shape triggered another apply")
    assert(M.GetHistoryState().undoCount == 1 and M.Undo(), "uniform shape added an undo step")
    Settle()
    assert(Page.ProductShape("playerDefensives") == "FOLLOW_PORTRAIT")
    Click(P.back)
    Click(P.selector.buttons[2])
    Choose(Field("where-it-applies.debuff"), "RING")
    assert(Page.ProductShape("debuff") == "CIRCLE")
    Click(P.selector.buttons[1])
    Click(P.customize)
    ReapplyRectangle()
    assert(Page.ProductSkin("debuff") == "RING" and M.Undo())
    Settle()
    assert(Page.ProductShape("debuff") == "CIRCLE" and Page.ProductShape("buff") == "RECTANGLE")
    assert(M.Undo())
    Settle()
    Click(P.back)
end

-- The mock does not propagate parent visibility events to the scroll frame.
for _, fraction in ipairs({ 0.75, 0.25 }) do
    local scroll = P.galleryScroll
    ScrollOneRow(scroll)
    local step = assert(scroll._msuf2SmoothScrollTarget, "expected a pending wheel scroll")
    assert(step == P.rowStep, "expected a single row")
    scroll:_msuf2RawSetVerticalScroll(step * fraction)
    Click(P.selector.buttons[2])
    World.FireScript(scroll, "OnHide")
    assert(P.tab == "areas" and not P.skins:IsShown(), "second tab did not hide the gallery")
    assert(not scroll._msuf2SmoothScrollTarget, "hidden gallery kept scrolling")
    Click(P.selector.buttons[1])
    World.FireScript(scroll, "OnShow")
    local expected = fraction > 0.5 and step or 0
    assert(scroll:GetVerticalScroll() == expected, "gallery reopened at " .. scroll:GetVerticalScroll() .. " instead of " .. expected)
end
-- Restoring the window's cached layout keeps the preview's default open state.
assert(M.accordionState["icon_skins:icon_skins_strip"] == nil)
M.RehydratePageAccordion(M.cache.icon_skins)
assert(P.preview.scroll:IsShown() and M.accordionState["icon_skins:icon_skins_strip"] ~= false, "layout restore closed the preview")
World.FireVisibilityScripts(M.cache.icon_skins.wrapper)
local count = Inventory(P)
do
    local view = P.preview
    local host, hint, text, scene = view.host, view.hint, view.hintText, view.scene
    local initialWidth, message, setScale = host:GetWidth(), text:GetText(), scene.SetScale
    local unbounded, getHeight = text.GetUnboundedStringWidth, text.GetStringHeight
    local scales, controls, update = 0, 0, view.zoom.UpdateControls
    function view.zoom.UpdateControls(box) controls = controls + 1 update(box) end
    local translate, shortCalls, messageCalls = mw.core.Translate, 0, 0
    local short = "Your icons"
    assert(message == "Click a group to give it its own skin")
    local function CountTranslation(key, ...)
        if key == short then shortCalls = shortCalls + 1 end
        if key == message then messageCalls = messageCalls + 1 end
        return translate(key, ...)
    end
    function text:GetUnboundedStringWidth() return self:GetText() == message and 600 or 70 end
    function text:GetStringHeight() return self:GetText() == message and 32 or 18 end
    function scene:SetScale(value) scales = scales + 1 setScale(self, value) end
    host:SetWidth(560)
    M.Theme.RefreshTabLayouts(true)
    for _, menuZoom in ipairs({ true, false }) do
        scales, controls, shortCalls, messageCalls = 0, 0, 0, 0
        mw.core.Translate = CountTranslation
        Click(hint)
        mw.core.Translate = translate
        local closeShort, closeMessage = shortCalls, messageCalls
        assert(text:GetText() == short and not view.scroll:IsShown())
        if menuZoom then M.Theme.RefreshTabLayouts(true) end
        assert(scales == 0 and controls == 0 and hint:GetWidth() == 106 and hint:GetHeight() == 28 and select(2, Offset(hint)) == 10,
            "closed strip kept the long message layout")
        shortCalls, messageCalls = 0, 0
        mw.core.Translate = CountTranslation
        Click(hint)
        mw.core.Translate = translate
        print("strip translations", "menu zoom", menuZoom, "close", closeShort, closeMessage, "open", shortCalls, messageCalls)
        assert(host:GetWidth() == 560 and text:GetText() == message and view.scroll:IsShown())
        assert(hint:GetWidth() == 536 and hint:GetHeight() == 42 and select(2, Offset(hint)) == 42,
            "opening without resize kept the short caption metrics")
        assert(select(2, Offset(view.scroll)) == 92 and scales == 1 and controls == 1, "strip scaled before its final scroll origin")
        assert(closeShort == 1 and closeMessage == 0 and shortCalls == 0 and messageCalls == 0,
            "a strip caption already translated for display went through Translate again")
    end
    local oldHeight, oldZoom, keepFit = host:GetHeight(), host._manualZoom, host._msuf2KeepFit
    view.zoom.SetZoom(host, 0.75)
    local scale, room = scene:GetScale(), view.scroll:GetHeight()
    scales, controls = 0, 0
    host:SetHeight(oldHeight + 1)
    World.FireScript(host, "OnSizeChanged", host:GetWidth(), host:GetHeight())
    assert(scene:GetScale() == scale and view.scroll:GetHeight() == room + 1 and scales == 1 and controls == 1,
        "an unchanged scale skipped the scroll layout")
    host:SetHeight(oldHeight)
    view.zoom.SetZoom(host, oldZoom)
    host._msuf2KeepFit, view.zoom.UpdateControls = keepFit, update
    text.GetUnboundedStringWidth, text.GetStringHeight, scene.SetScale = unbounded, getHeight, setScale
    host:SetWidth(initialWidth)
    M.Theme.RefreshTabLayouts(true)
    view.Refresh()
end
local states = mw.core.MSUF_Auras3.IconSkins.states
Click(P.selector.buttons[1])
for _, width in ipairs({ 1000, 1500, 1650, 720, 630, 1000 }) do
    assert(Open(width) == P, "resize discarded the retained page")
    local height = CheckStrip(P)
    local toggle = assert(Catalog.GetForWidget(P.preview.hint), "missing preview collapse control")
    assert(toggle.controlId == "menu2.icon_skins.section.icon_skins_strip.expanded")
    Click(P.preview.hint)
    assert(not P.preview.scroll:IsShown() and M.accordionState["icon_skins:icon_skins_strip"] == false)
    Click(P.preview.hint)
    assert(P.preview.scroll:IsVisible() and CheckStrip(P) == height and M.accordionState["icon_skins:icon_skins_strip"])
    assert(P.grid:GetWidth() == P.skins:GetWidth() - 12)
    assert(P.skins:GetWidth() == (P.stacked and width - 56 or math.floor((width - 72) * 0.46)), "stale gallery width")
    local total = CheckBounds(P)
    assert(P.familyBar._msuf2WrapTabs, "family choices must wrap")
    local gridH = P.grid:GetHeight()
    Click(P.familyBar.buttons[2])
    assert(P.family == "Shadow" and CheckBounds(P) < total and P.grid:GetHeight() < gridH)
    Click(P.familyBar.buttons[1])
    assert(CheckBounds(P) == total and P.grid:GetHeight() == gridH,
        table.concat({width, total, CheckBounds(P), gridH, P.grid:GetHeight(), P.grid:GetWidth(), P.skins:GetWidth()}, " "))
    Click(P.customize)
    for _, entry in ipairs(P.look.builder.collapsibles) do
        entry.SetOpenImmediate(false)
        assert(not entry.body:IsShown())
        entry.SetOpenImmediate(true)
        assert(entry.body:IsShown())
    end
    CheckPanel(P.look)
    Click(P.back)
    assert(CheckBounds(P) == total)
    lineHeight = 24
    M.Refresh()
    Settle()
    assert(CheckStrip(P) > height, "taller captions did not grow scene")
    CheckBounds(P)
    lineHeight = 13
    M.Refresh()
    Settle()
    assert(CheckStrip(P) == height, "short captions did not shrink scene")
    assert(P.stacked == (width < 900), "bad stacked mode")
    assert(M.SelectPage("home"))
    Settle()
    local scrollHeight = M.scrollChild:GetHeight()
    Page.SelectDefault("BORDERLESS")
    Settle()
    assert(M.scrollChild:GetHeight() == scrollHeight, "hidden icon strip changed another page's scroll height")
    M.GetContentMetrics = function() return width, 700 end
    assert(M.SelectPage("icon_skins"))
    assert(M.cache.icon_skins.skinsUI == P and CheckStrip(P) == height, "cached return lost preview before settle")
    Settle()
    Page.SelectDefault("CUSTOM")
    Settle()
end

local function ChooseLayout(index)
    local choices, choose
    local open = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, items, _, callback) choices, choose = items, callback end
    Click(P.layoutButton)
    M.Widgets.OpenDropdown = open
    assert(#choices == 2 and P.layoutButton._msuf2DropdownFocus)
    local order = choices[index].value
    local play = M.Widgets.PlayLayoutMotion
    M.Widgets.PlayLayoutMotion = function(driver) play(driver, true) end
    choose(order)
    M.Widgets.PlayLayoutMotion = play
    local left = order == "center"
    assert((M.GetPersistentMenuStateTable("editorView").order or "right") == order)
    if P.stacked then
        assert((select(5, P.preview.host:GetPoint(1)) > select(5, P[P.tab]:GetPoint(1))) == left)
    else
        assert((Offset(P.preview.host) < Offset(P[P.tab])) == left, "wrong column order " .. order)
    end
end
for _, width in ipairs({ 1500, 630 }) do
    Open(width)
    for _, button in ipairs({ P.selector.buttons[1], P.customize, P.selector.buttons[2] }) do
        Click(button)
        for index = 1, 2 do ChooseLayout(index) end
    end
end
Open(1500)
Click(P.preview.host.zoomFitButton)
assert(P.preview.scene:GetHeight() * P.preview.host._mockScale <= P.preview.scroll:GetHeight() + 1, "Fit clipped the last sample")
Click(P.preview.host.zoomOneButton)
assert(P.preview.host._mockScale == 1, "real size zoom failed")
-- Zoom in a narrow preview stops at the column width; Ctrl + wheel over the rows zooms instead of scrolling.
Open(630)
for _ = 1, 8 do Click(P.preview.host.zoomInButton) end
assert(P.preview.scene:GetWidth() * P.preview.host._mockScale <= P.preview.scroll:GetWidth() + 1, "zoom cut icons off at the side")
Click(P.preview.host.zoomFitButton)
local fitScale, rowsScroll = P.preview.host._mockScale, P.preview.scroll:GetVerticalScroll()
mw.env.IsControlKeyDown = function() return true end
World.FireScript(P.preview.child, "OnMouseWheel", 1)
mw.env.IsControlKeyDown = function() return false end
Settle()
assert(P.preview.host._mockScale > fitScale and P.preview.scroll:GetVerticalScroll() == rowsScroll, "Ctrl + wheel did not zoom the rows")
Click(P.preview.host.zoomFitButton)
Open(1500)
Click(P.selector.buttons[1])
M.ClearHistory()
Click(P.preview.hint)
assert(not P.preview.scroll:IsShown(), "test setup did not close the icon preview")
Click(P.tiles[1])
assert(P.preview.scroll:IsVisible() and CheckStrip(P) > 0, "a gallery pick left the right-hand preview closed")
assert(Page.DefaultSkin() == P.tiles[1].skinId and P.tiles[1]._msuf2Active, "tile did not select default")
for _, tile in ipairs(P.tiles) do
    if tile.skinId ~= "CUSTOM" then
        local state = assert(states[tile.icon], "unpainted tile " .. tile.skinId)
        assert(state.skin and state.skin.id == tile.skinId, "wrong tile painter " .. tile.skinId)
    end
end
for _, row in ipairs(P.samples) do
    for _, icon in ipairs(row.icons) do
        assert(states[icon] and states[icon].skin.id == Page.DefaultSkin(), "wrong preview skin " .. row.key)
    end
end
assert(M.GetHistoryState().undoCount == 1 and M.Undo(), "tile should write one undo step")
Settle()
-- A pick moves the highlight; the tiles keep their art until the look changes.
local paint, tilePaints = Page.PaintSample, 0
local tileIcons = {}
for _, tile in ipairs(P.tiles) do tileIcons[tile.icon] = true end
Page.PaintSample = function(icon, ...)
    if tileIcons[icon] then tilePaints = tilePaints + 1 end
    return paint(icon, ...)
end
Click(P.tiles[2])
Page.PaintSample = paint
assert(tilePaints == 0 and P.tiles[2]._msuf2Active, "a pick repainted " .. tilePaints .. " gallery tiles")
assert(M.Undo())
Settle()
assert(Page.DefaultSkin() == "CUSTOM")
Click(P.tiles[1])
Click(P.customize)
assert(P.tab == "look" and P.custom.fields[1].widget:IsVisible(), "shape must stay reachable")
assert(not P.custom.fields[2].widget:IsVisible(), "custom border visible with a skin")
-- Debuffs set to No skin draw your border and shadow: their rows show, although the default is a skin.
Page.SelectProduct("debuff", "CUSTOM")
Settle()
assert(P.custom.fields[2].widget:IsVisible() and P.custom.fields[2].widget:IsEnabled(), "custom border hidden while Debuffs use it")
Page.SelectProduct("debuff", "DEFAULT")
Settle()
assert(not P.custom.fields[2].widget:IsVisible(), "custom border stays after Debuffs follow the skin again")
Search({ sectionId = "icon_skins_custom", controlId = "menu2.icon_skins.icon_skins.custom-look.border-enabled" })
assert(P.custom.fields[2].widget:IsVisible() and not P.custom.fields[2].widget:IsEnabled(), "search must explain the skin gate")
Click(P.back)
Click(P.familyBar.buttons[2])
local named = P.tiles[#P.tiles - 1]
Search({ sectionId = "icon_skins_default", label = named._msuf2Label:GetText() })
assert(named:IsVisible() and P.family == "ALL" and P.galleryScroll:GetVerticalScroll() > 0, "skin search did not reveal tile")
Click(P.tiles[#P.tiles])
Click(P.customize)
local default = M.cache.icon_skins.sections.icon_skins_default
local colors = default._msuf2ContextColorShortcut._msuf2ContextColorOptions.getTargets()
local customColors = P.custom._msuf2ContextColorShortcut._msuf2ContextColorOptions.getTargets()
assert(#colors == 2 and #customColors == 2 and colors[1].label == "Skin Color" and colors[2].label == "Gloss Color")
assert(customColors[1].label == "Icon Border Color" and customColors[2].label == "Icon Shadow Color")
do
    -- A drag in the color picker repaints the preview before the picker closes.
    local paint, open, paints, picker = Page.PaintSample, M.Widgets.OpenColorContextPicker, 0, nil
    Page.PaintSample = function(icon, key, size, skinId)
        if key == "buff" and not skinId then paints = paints + 1 end
        return paint(icon, key, size, skinId)
    end
    M.Widgets.OpenColorContextPicker = function(...) picker = open(...) return picker end
    P.preview.Refresh()
    local once = paints
    P.custom._msuf2ContextColorShortcut:GetScript("OnClick")(P.custom._msuf2ContextColorShortcut)
    M.Widgets.OpenColorContextPicker = open
    for _, owner in ipairs(assert(picker, "the color picker did not open").owners) do
        paints = 0
        picker:SetOwner(owner)
        picker:Apply(.31, .42, .53)
        Settle()
        assert(once > 0 and paints == once, owner._msuf2ColorLabel .. ": a drag painted the preview " .. paints .. " times")
    end
    picker:Finish(true)
    Settle()
    Page.PaintSample = paint
end
colors[1].setRGB(0.1, 0.2, 0.3)
colors[2].setRGB(0.4, 0.5, 0.6)
assert(Page.Look().styleSkinColor[1] == 0.1 and Page.Look().styleSkinGlossColor[3] == 0.6)
local function Toggle(id)
    local widget = Field(id)
    local before = widget:GetChecked() == true
    Click(widget)
    assert((widget:GetChecked() == true) ~= before, "switch did not change " .. id)
end
Toggle("default-skin.own-color")
for _, id in ipairs({ "custom-look.border-enabled", "custom-look.shadow-enabled" }) do
    if not Field(id):GetChecked() then Toggle(id) end
end
local model = mw.core.MSUF_Auras3.MenuModel
for id, item in pairs({ ["border-thickness"] = { "styleBorderThickness", 5 }, ["shadow-size"] = { "styleShadowSize", 9 },
    ["border-alpha"] = { "styleBorderColor", 44 }, ["shadow-alpha"] = { "styleShadowColor", 51 } }) do
    local widget = Field("custom-look." .. id)
    assert(widget:IsEnabled() and widget:IsVisible())
    World.FireScript(widget, "OnValueChanged", item[2])
    Settle()
    for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
        local value = model.ReadSharedAppearanceValue(kind, item[1])
        if type(value) == "table" then value = math.floor(value[4] * 100 + 0.5) end
        assert(value == item[2], "write missed " .. kind .. " " .. id)
    end
end
-- Each aura type keeps a color of its own: a change for all of them and its Undo must not merge them into one.
do
    local channels = {}
    for i, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
        channels[kind] = { i / 10, i / 20, i / 40, 1 - i / 10 }
        model.WriteSharedAppearanceValue(kind, "styleBorderColor", channels[kind])
    end
    local function Color(kind) return model.ReadSharedAppearanceValue(kind, "styleBorderColor") end
    M.ClearHistory()
    M.CaptureHistory("test", "test:all-aura-types", function()
        model.WriteAllSharedAppearanceValue("styleBorderColor", { .7, .8, .9, .6 })
    end)
    for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do assert(Color(kind)[1] == .7, "write missed " .. kind) end
    assert(M.Undo(), "no Undo for a color of all aura types")
    Settle()
    for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
        for i = 1, 4 do assert(Color(kind)[i] == channels[kind][i], "Undo gave " .. kind .. " the color of another aura type") end
    end
    -- An opacity slider sets only the opacity of every type and the color dots only its color.
    local function Check(write, from, to, expected, what)
        write()
        Settle()
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            for i = 1, 4 do
                local value = i >= from and i <= to and expected[i] or channels[kind][i]
                assert(math.abs(Color(kind)[i] - value) < .001, what .. " changed more than its own channels of " .. kind)
            end
            model.WriteSharedAppearanceValue(kind, "styleBorderColor", channels[kind])
        end
    end
    Check(function() World.FireScript(Field("custom-look.border-alpha"), "OnValueChanged", 44) end, 4, 4, { [4] = .44 }, "Border opacity")
    Check(function() customColors[1].setRGB(.7, .8, .9) end, 1, 3, { .7, .8, .9 }, "Icon Border Color")
end
-- The same for a color written to all boss frames.
if mw.core.Client.SupportsUnit("boss") then
    local key = "buffFrameEffectColor"
    model.WriteValue("boss", key, { 1, 1, 1, 1 })
    local perUnit = mw.env.MSUF_DB.auras3.perUnit
    for i = 1, 5 do perUnit["boss" .. i].layoutShared[key] = { i / 10, 0, 0, 1 } end
    M.ClearHistory()
    M.CaptureHistory("test", "test:all-bosses", function() model.WriteValue("boss", key, { .7, .8, .9, 1 }) end)
    assert(perUnit.boss5.layoutShared[key][1] == .7, "write missed a boss frame")
    assert(M.Undo(), "no Undo for a color of all boss frames")
    Settle()
    for i = 1, 5 do assert(perUnit["boss" .. i].layoutShared[key][1] == i / 10, "Undo gave boss" .. i .. " the color of another one") end
end
local shape = Field("custom-look.icon-shape")
shape._msuf2OnValueChanged("CIRCLE")
Settle()
for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do assert(Page.ProductShape(kind) == "CIRCLE", kind) end
shape._msuf2OnValueChanged("RECTANGLE")
Settle()
local gloss = default.fields[2].widget
for _, value in ipairs({ "ON", "OFF", "AUTO" }) do
    gloss._msuf2OnValueChanged(value)
    Settle()
    assert(gloss:GetValue() == value, "gloss did not persist")
end
local slider = default.fields[3].widget
slider._msuf2SliderActive = true
World.FireScript(slider, "OnValueChanged", 37)
assert(P.pending and not P.timer, "drag applied too soon")
slider._msuf2SliderActive = nil
World.FireScript(slider, "OnMouseUp", "LeftButton")
assert(not P.pending and Page.Look().styleSkinGlossColor[4] == 0.37, "release did not flush")
World.FireScript(slider, "OnValueChanged", 45)
assert(P.pending and P.timer, "wheel did not queue")
P.timer:Cancel()
P.FlushStranded(false)
assert(not P.pending, "cancelled timer stranded the apply")
Click(P.back)
assert(#P.chips == 6, "registered group needs a single chip")
for _, chip in ipairs(P.chips) do
    local media = M.Theme.media
    assert(chip.edge and chip.edge.texture == media.checkBoxEdge and chip.edge:GetWidth() == 23, "missing menu checkbox edge")
    assert(chip.fill and chip.fill.texture == media.checkBoxFill and chip.fill:GetWidth() == 21, "missing menu checkbox fill")
    assert(chip.mark.texture == media.checkTickMedium and chip.mark:GetWidth() == 15, "wrong menu check mark")
    assert(select(4, chip._msuf2Label:GetPoint()) >= select(4, chip.check:GetPoint()) + chip.check:GetWidth() + 6,
        "checkbox overlaps its label")
end
local tooltip = mw.env.GameTooltip
function tooltip:SetOwner(owner) self.owner, self.body = owner, nil end
function tooltip:GetOwner() return self.owner end
function tooltip:AddLine(text) self.body = text end
World.FireScript(P.chips[1], "OnEnter")
assert(tooltip:IsShown() and tooltip:GetOwner() == P.chips[1] and tooltip.body == "Same as default", "missing default tooltip")
Click(P.chips[1])
assert(Page.ProductSkin("buff") == "CUSTOM")
assert(not P.chips[1].mark:IsVisible() and not P.chips[1].dash:IsVisible(), "off chip still has a mark")
assert(tooltip:IsShown() and tooltip.body == Page.SkinName("CUSTOM"), "Buffs tooltip after click: " .. tostring(tooltip.body))
Click(P.chips[1])
assert(Page.ProductSkin("buff") == "DEFAULT")
assert(tooltip:IsShown() and tooltip.body == "Same as default", "Buffs tooltip stayed off after restoring the default")
World.FireScript(P.chips[1], "OnLeave")
local function CheckDefaultChip(chip)
    assert(chip.mark:IsVisible() and not (chip.dash and chip.dash:IsVisible()), "default chip needs a check mark")
end
CheckDefaultChip(P.chips[1])
Page.SelectProduct("buff", P.tiles[2].skinId)
Settle()
local function CheckOverrideChip(chip, name, skinId)
    local expected = M.Format("%s (%s)", name, Page.SkinName(skinId))
    assert(chip:GetText() == expected, "expected " .. expected .. ", got " .. chip:GetText())
    assert(chip._msuf2Active and chip.mark:IsVisible() and not chip.dash:IsVisible(), name .. " override needs a check mark")
    assert(titles[chip] == name and tips[chip](chip) == Page.SkinName(skinId), name .. " tooltip lost its own skin")
end
CheckOverrideChip(P.chips[1], P.groups[1].rows[1].label, P.tiles[2].skinId)
Click(P.chips[1])
assert(P.tab == "areas" and P.areas:IsVisible() and Page.ProductSkin("buff") == P.tiles[2].skinId, "override must open the second tab unchanged")
Click(P.selector.buttons[1])
local group = P.chips[6]
for key in pairs(saved) do saved[key] = P.tiles[1].skinId end
M.Refresh()
Settle()
CheckOverrideChip(group, P.groups[2].title, P.tiles[1].skinId)
-- Simulate a translated override wider than the entire column.
local caption = group._msuf2Label
function caption:GetUnboundedStringWidth() return P.chipRow:GetWidth() + 40 end
function caption:GetStringHeight() return 18 * math.ceil(self:GetUnboundedStringWidth() / math.max(1, self:GetWidth())) end
P.Layout()
local gx, gy = Offset(group)
assert(gx == 0 and gy >= select(2, Offset(P.chips[5])) + P.chips[5]:GetHeight(), "long chip did not start a new row")
assert(caption:GetWidth() <= group:GetWidth() - 37 and caption:GetStringHeight() <= group:GetHeight(), "long override clipped")
Inside(group, P.chipRow)
Inside(P.chipRow, P.skins)
caption.GetUnboundedStringWidth, caption.GetStringHeight = nil, nil
for key in pairs(saved) do
    if key ~= "test_suite_icon_1" then saved[key] = "DEFAULT" end
end
M.Refresh()
Settle()
assert(group:GetText() == P.groups[2].title and titles[group] == P.groups[2].title, "mixed group must keep its plain name")
assert(group._msuf2Active and not group.mark:IsVisible() and group.dash:IsVisible(), "mixed group needs a dash")
local mixedTip = tips[group](group)
assert(mixedTip == M.Tr("Mixed"), "expected Mixed, got " .. tostring(mixedTip))
Click(group)
assert(P.tab == "areas" and saved.test_suite_icon_1 == P.tiles[1].skinId, "mixed group overwrote an override")
saved.test_suite_icon_1 = "DEFAULT"
Click(P.selector.buttons[1])
CheckDefaultChip(group)
assert(tips[group](group) == "Same as default", "cleared override left a stale skin in the tooltip")
Click(group)
for _, value in pairs(saved) do assert(value == "CUSTOM") end
Click(group)
for _, value in pairs(saved) do assert(value == "DEFAULT") end
-- A row that asks first leaves its whole group as it was and opens that row: one question, nothing half applied.
for key in pairs(saved) do saved[key] = "CUSTOM" end
refuse = "test_suite_icon_3"
M.Refresh()
Settle()
Click(group)
for key, value in pairs(saved) do assert(value == "CUSTOM", "group half applied: " .. key) end
assert(P.tab == "areas", "the asking row was not opened")
-- A skin takes its shape along, so a row that says it will ask is asked before any other row is written.
do
    local shapes, asked, writes = {}, 0, {}
    for _, area in ipairs(specs) do
        local key, write = area.key, area.write
        shapes[key] = "CIRCLE"
        writes[area] = write
        area.asks = function(value) return refuse == key and value == "DEFAULT" end
        area.write = function(value)
            if refuse == key then asked = asked + 1 else shapes[key] = "RECTANGLE" end
            return write(value)
        end
    end
    Click(P.selector.buttons[1])
    M.ClearHistory()
    Click(group)
    for key, value in pairs(saved) do
        assert(value == "CUSTOM" and shapes[key] == "CIRCLE", "a cancelled question changed " .. key .. " to " .. value .. " " .. shapes[key])
    end
    assert(asked == 1 and P.tab == "areas" and M.GetHistoryState().undoCount == 0, "the group must ask once and leave no undo step")
    for area, write in pairs(writes) do area.asks, area.write = nil, write end
end
refuse = nil
Click(P.selector.buttons[1])
Click(group)
for _, value in pairs(saved) do assert(value == "DEFAULT") end
-- A skin pick restores inheritance for both No skin and explicit overrides.
Page.SelectProduct("debuff", "CUSTOM")
saved.test_suite_icon_1, saved.test_suite_icon_2 = "CUSTOM", P.tiles[2].skinId
Click(P.tiles[#P.tiles])
assert(Page.ProductSkin("buff") == P.tiles[2].skinId and saved.test_suite_icon_1 == "CUSTOM", "No skin cleared overrides")
M.ClearHistory()
Click(P.tiles[1])
for _, key in ipairs(Page.Keys()) do
    assert(Page.ProductSkin(key) == "DEFAULT" and Page.EffectiveSkin(key) == P.tiles[1].skinId, key .. " did not follow the pick")
end
for _, chip in ipairs(P.chips) do
    CheckDefaultChip(chip)
    assert(tips[chip](chip) == "Same as default", "stale chip after a skin pick")
end
Click(P.selector.buttons[2])
do
    local field, pick = P.groups[1].rows[1].dropdown, P.tiles[2].skinId
    local sample, neighbor = P.samples[1], P.samples[2]
    assert(sample.key == P.groups[1].rows[1].key)
    Click(field)
    local found
    for _, entry in ipairs(mw.world.widgets.frames) do
        if entry._msuf2Owner == field and entry._msuf2Value == pick and entry:IsVisible() then
            World.FireScript(entry, "OnEnter")
            found = true
            break
        end
    end
    assert(found)
    mw:RunTimers()
    assert(states[sample.icons[1]].skin.id == pick, "the sample did not try its row's skin")
    assert(states[neighbor.icons[1]].skin.id == Page.DefaultSkin() and Page.ProductSkin(sample.key) == "DEFAULT")
    M.Widgets.CloseDropdown()
    assert(states[sample.icons[1]].skin.id == Page.DefaultSkin() and M.GetHistoryState().undoCount == 1)
end
for _, section in ipairs(P.groups) do
    for _, row in ipairs(section.rows) do
        assert(row.dropdown:GetValue() == "DEFAULT", "stale Where it is used selection for " .. row.key)
    end
end
Click(P.selector.buttons[1])
assert(M.GetHistoryState().undoCount == 1 and M.Undo())
Settle()
assert(Page.DefaultSkin() == "CUSTOM" and Page.ProductSkin("buff") == P.tiles[2].skinId and Page.ProductSkin("debuff") == "CUSTOM")
enabled, saved.test_suite_icon_1 = false, "CUSTOM"
P.skinDropdown._msuf2OnValueChanged(P.tiles[1].skinId)
Settle()
assert(Page.ProductSkin("debuff") == "DEFAULT" and saved.test_suite_icon_1 == "CUSTOM", "dropdown changed an unavailable area")
enabled, refuse, saved.test_suite_icon_2 = true, "test_suite_icon_1", "CUSTOM"
Click(P.tiles[1])
assert(saved.test_suite_icon_1 == "CUSTOM" and saved.test_suite_icon_2 == "CUSTOM", "continued a group with a pending question")
refuse = nil
Click(P.tiles[1])
assert(saved.test_suite_icon_1 == "DEFAULT", "reselecting the current skin did not reapply it")
-- A filter by a skin name follows a default skin picked on the other tab.
local registered, pick = P.groups[2].rows[1], P.tiles[3]
Click(P.selector.buttons[2])
P.areaSearch:SetText(Page.SkinName(pick.skinId))
World.FireScript(P.areaSearch, "OnTextChanged", true)
assert(not registered.dropdown:IsVisible())
Click(P.selector.buttons[1])
Click(pick)
Click(P.selector.buttons[2])
assert(registered.dropdown:IsVisible(), "area filter kept the old skin name")
P.areaSearch:SetText("")
World.FireScript(P.areaSearch, "OnTextChanged", true)
Click(P.selector.buttons[1])
Click(P.tiles[#P.tiles])
enabled = false
M.Refresh()
Settle()
assert(not group:IsEnabled() and group.reason == "Module off")
enabled = true
M.Refresh()
Settle()
Click(P.selector.buttons[2])
local row = P.groups[2].rows[5]
P.areaSearch:SetText("no such area")
World.FireScript(P.areaSearch, "OnTextChanged", true)
assert(not row.dropdown:IsVisible())
Click(P.samples[10])
assert(row.dropdown:IsVisible() and P.areaSearch:GetText() == "" and P.areas.scroll:GetVerticalScroll() > 0, "sample did not reveal area")
P.areaSearch:SetText("additional")
World.FireScript(P.areaSearch, "OnTextChanged", true)
assert(row.dropdown:IsVisible() and not P.groups[1].rows[1].dropdown:IsVisible())
Search({ sectionId = "icon_skins_areas", controlId = "menu2.icon_skins.icon_skins.where-it-applies.buff" })
assert(P.areaSearch:GetText() == "" and P.groups[1].rows[1].dropdown:IsVisible(), "exact target stayed filtered")
Search({ sectionId = "icon_skins_castbar_shapes" })
assert(P.tab == "areas" and M.cache.icon_skins.sections.icon_skins_castbar_shapes:IsVisible())
for _, field in ipairs(M.cache.icon_skins.sections.icon_skins_castbar_shapes.fields) do
    local widget = field.widget
    assert(widget:IsEnabled() == field.reset:IsEnabled(), "castbar reset has the wrong gate")
    if widget:IsEnabled() then
        widget._msuf2OnValueChanged("CIRCLE")
        Settle()
        assert(widget:GetValue() == "CIRCLE")
        Click(field.reset)
        assert(widget:GetValue() == "RECTANGLE")
    end
end
Click(P.preview.hint)
Search({ sectionId = "icon_skins_strip" })
assert(P.tab == "skins" and P.preview.scroll:IsVisible())
Click(P.selector.buttons[2])
Click(P.preview.hint)
assert(M.Widgets.FocusCollapsibleSection(M.cache.icon_skins.sections.icon_skins_strip, { persist = true }), "direct preview link failed")
Settle()
assert(P.tab == "skins" and P.preview.scroll:IsVisible(), "direct preview link did not open the preview")
Click(P.selector.buttons[2])
Click(P.preview.hint)
Search({ controlId = "menu2.icon_skins.section.icon_skins_strip.expanded", sectionId = "icon_skins_strip" })
assert(P.tab == "skins" and P.preview.scroll:IsVisible(), "toggle search did not open the preview")
local arena, trinket = mw.env.MSUF_DB.arena, M.cache.icon_skins.sections.icon_skins_trinket_shape
assert((trinket ~= nil) == (mw.core.Client.MaxArenaOpponents ~= 0), "the PvP Trinket section has the wrong client gate")
if trinket then trinket.fields[1].widget._msuf2OnValueChanged("CIRCLE") end
Settle()
local shape = arena and arena.trinketShape
assert(not trinket or shape == "CIRCLE", "the PvP Trinket shape was not saved")
-- The Focus interrupt icon takes its shape through its own apply, on clients with a focus unit.
local kicks, applyKick, hasFocus = 0, M.GlobalPage.ApplyFocusKickOptions, mw.core.Client.SupportsUnit("focus")
M.GlobalPage.ApplyFocusKickOptions = function() kicks = kicks + 1 return applyKick() end
mw.env.MSUF_DB.general.focusKickIconShape = "CIRCLE"
assert(M.ResetPageToDefaults("icon_skins"))
Settle()
M.GlobalPage.ApplyFocusKickOptions = applyKick
assert(mw.env.MSUF_DB.general.focusKickIconShape == "RECTANGLE", "the page reset kept the focus interrupt shape")
assert(kicks == (hasFocus and 1 or 0), "the page reset applied the focus interrupt shape " .. kicks .. " times")
assert(Page.DefaultSkin() == "CUSTOM" and Page.ProductSkin("buff") == "DEFAULT")
if trinket then assert(arena.trinketShape == "RECTANGLE", "the page reset kept the PvP Trinket shape")
else assert(mw.env.MSUF_DB.arena == arena and (not arena or arena.trinketShape == shape), "the page reset wrote arena settings") end
assert(M.Undo())
Settle()
assert(not trinket or mw.env.MSUF_DB.arena.trinketShape == "CIRCLE", "Undo did not bring the PvP Trinket shape back")
print("Icon Skins " .. flavor .. ": " .. count .. " controls once, including 5 registered areas. Layout, search, preview, writes and reset pass.")
