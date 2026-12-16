-- menu_editor_homes_color_dots_smoke.lua <root> <client>
--
-- Check the color rule in the unit editor, Swing Timers, All frames and Icon Skins. Open each home with every tab and section.
-- No home shows a color as a row, a tile or a text button. No visible strip
-- button is a color action or names a color, no visible row or tile is a color value (a frame's own color keeps only its All frames
-- row, swatch hidden), greyed dots say why. Then every color every part offers is still reached: a reveal ends on its dots.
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
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
M.Theme.ReducedMotionEnabled = function() return true end
assert(M.Open("home"))
mw:RunTimers()
local W, Homes = M.Widgets, M.UnitEditorHomes
assert(W.IsDetailColor and W.IsColorAction, "the color rule is not in Widgets_ContextColors")
local flashed, picked
M.Theme.PlayNeonFlash = function(widget) flashed = widget end
M.Widgets.OpenColorContextPicker = function(_, owners) picked = owners end

local function Shown(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end
local function ColorWords(text)
    return type(text) == "string" and text:lower():gsub("›%s*$", ""):find("colou?rs?%s*$") ~= nil
end
local totals = { homes = 0, dots = 0, greyed = 0, reached = 0, own = 0 }
-- Everything the open view shows: strip buttons, rows, tile entries, the dots on headings.
local function CheckView(ui, where)
    for _, button in ipairs(ui.homeActionButtons or ui.actionButtons or {}) do
        if Shown(button) and (ui.homes or button ~= ui.headerPalette) then
            local label = button._msuf2Label and button._msuf2Label:GetText()
            assert(not W.IsColorAction(button.action), where .. ": the strip shows the color action " .. tostring(label))
            assert(not ColorWords(label), where .. ": the strip shows a color button " .. tostring(label))
        end
    end
    for _, entry in ipairs(ui.entries or {}) do
        if entry.setting then
            assert(not W.IsDetailColor(entry.setting), where .. ": " .. tostring(entry.setting.label) .. " is a row of its own")
        end
        local own = entry.custom and entry.custom.ownColor
        if own then
            local frame = ui.currentRows.widgets[entry.custom.key]
            assert(frame and not frame.ownWidget:IsShown(), where .. ": the All frames row of " .. tostring(own.label) .. " shows a swatch")
            totals.own = totals.own + 1
        end
    end
    for frame in pairs(ui.currentRows.visible or {}) do
        for _, tile in ipairs(frame.entries or {}) do
            if tile.setting and W.IsDetailColor(tile.setting) and tile.frame and Shown(tile.frame) then
                error(where .. ": the tile group shows the color " .. tostring(tile.setting.label))
            end
        end
    end
    local all = {}
    for _, button in ipairs(ui.homeDotButtons or {}) do all[#all + 1] = button end
    if ui.headerPalette then
        assert(Shown(ui.headerPalette) and not ui.headerPalette._msuf2Label:IsShown(), where .. ": hidden dots or visible text")
        all[#all + 1] = ui.headerPalette
    end
    if ui.homeStatusDots then all[#all + 1] = ui.homeStatusDots end
    for _, button in ipairs(all) do
        assert(button._msuf2ThreeDotTextures and button._msuf2ThreeDotTextures[3]:IsShown(), where .. ": dots without the three dots")
        if not button:IsEnabled() then
            assert(button.reason and button.reason ~= "", where .. ": greyed dots without a reason")
            totals.greyed = totals.greyed + 1
        end
        totals.dots = totals.dots + 1
    end
end
local function OpenAll(ui, home)
    local open = Homes.OpenState(ui, home)
    for _, entry in ipairs(ui.entries or {}) do
        if entry.disclosure then open[entry.heading] = true end
    end
    ui.refreshEditorControls = true
    ui:Paint()
    mw:RunTimers()
end
local function CheckEditor(ui, scopes)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 60000)
    ui:Layout()
    for _, scope in ipairs(scopes) do
        assert(ui:SetScope(scope) or ui.scope == scope, "no scope " .. scope)
        mw:RunTimers()
        assert(ui.homes, scope .. " has no homes")
        for _, home in ipairs(ui.homes) do
            for _, tab in ipairs(home.tabs or { false }) do
                local part = tab and tab.parts and tab.parts[1]
                if part then assert(ui:SelectPart(part.key, true)) else assert(Homes.Open(ui, home.key)) end
                mw:RunTimers()
                OpenAll(ui, home)
                CheckView(ui, client .. " " .. scope .. " > " .. home.key .. (tab and (" / " .. tostring(tab.label)) or ""))
            end
            totals.homes = totals.homes + 1
        end
        -- Every color a part offers is reached: the reveal ends on the dots that set it.
        for _, part in ipairs(ui.parts) do
            for _, s in ipairs(part.settings or {}) do
                if W.IsDetailColor(s) and not s.editorTwin and ui.mod.adapter.IsAvailable(s, ui.scope) and ui.homes.primary[part] then
                    flashed = nil
                    local where = client .. " " .. scope .. " > " .. part.key .. " > " .. tostring(s.label)
                    assert(ui:Reveal(ui.scope, part.key, s), where .. ": no reveal")
                    local dots = ui.colorDots and ui.colorDots[s]
                    assert(dots and flashed == dots and dots:IsVisible(), where .. ": the reveal did not end on its dots")
                    totals.reached = totals.reached + 1
                end
            end
        end
    end
end

local function CheckDefaults()
    local ui = assert(M.EditorPilot.Open("all frames"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 60000)
    ui:Layout()
    local start = totals.reached
    for _, part in ipairs(ui.parts) do
        if not part.utility then
            local where = client .. " All frames > " .. part.key
            for _, mode in ipairs({ "basics", "all" }) do
                assert(ui:SelectPart(part.key, true, nil, mode))
                mw:RunTimers()
                World.OpenSections(ui)
                CheckView(ui, where)
            end
            for _, s in ipairs(part.settings or {}) do
                if W.IsDetailColor(s) and not s.editorTwin and ui.mod.adapter.IsAvailable(s, ui.scope) then
                    local name = where .. " > " .. s.label
                    flashed, picked = nil, nil
                    assert(ui:Reveal(ui.scope, part.key, s), name .. ": no reveal")
                    local dots = assert(ui.headerPalette, name .. ": no header dots")
                    assert(dots:GetParent() == ui.inspector and dots:IsVisible() and flashed == dots and not picked, name .. ": wrong jump")
                    CheckView(ui, name)
                    if s.page == "opt_colors" then
                        flashed, picked = nil, nil
                        local exact = { controlId = s.control, editorScope = ui.scope, settingKey = s.savedKey }
                        assert(M.EditorPilot.RevealResult(s.page, exact) and flashed == ui.headerPalette and not picked, name .. ": search missed dots")
                    end
                    totals.reached = totals.reached + 1
                end
            end
        end
    end
    assert(totals.reached > start, "no All frames colors checked")
end

local function CheckSkins()
    assert(M.SelectPage("icon_skins"))
    mw:RunTimers()
    local page = assert(M.cache.icon_skins.skinsUI)
    M.IconSkinsPage.SelectDefault("CUSTOM")
    page.Show("look")
    for _, entry in ipairs(page.look.builder.collapsibles) do
        entry.SetOpenImmediate(true)
        local where = client .. " Icon Skins > " .. entry.sectionId
        for _, field in ipairs(entry.body.fields) do
            local widget = field.widget
            assert(widget._msuf2ControlKind ~= "color" and not W.IsDetailColor(widget._msuf2CommandAction), where .. ": loose color")
            assert(widget._msuf2ControlKind ~= "button" or not ColorWords(widget:GetText()), where .. ": color button")
        end
        local dots = assert(entry.body._msuf2ContextColorShortcut, where)
        assert(dots:GetParent() == entry.header and dots:IsVisible() and dots._msuf2ThreeDotTextures[3]:IsShown(), where .. ": no header dots")
        local record = assert(M.RuntimeControlCatalog.GetForWidget(dots), where .. ": no search target")
        page.Show("skins")
        flashed, picked = nil, nil
        local ok, found, exact = M.Search.OpenTarget("icon_skins", "", "", nil, nil, { controlId = record.controlId, sectionId = entry.sectionId })
        mw:RunTimers()
        local highlight = M.cache.icon_skins.wrapper._msuf2SearchHighlight
        assert(ok and found and exact and dots:IsVisible() and not picked, where .. ": wrong jump")
        assert(highlight and highlight:GetParent() == entry.header, where .. ": missed the header dots")
        assert(dots:IsEnabled(), where .. ": unexpectedly disabled")
        World.FireScript(dots, "OnClick", "LeftButton")
        assert(picked and #picked == 2, where .. ": colors did not share one picker")
        entry.SetOpenImmediate(false)
        assert(dots:IsVisible(), where .. ": folded section hid the dots")
        totals.dots = totals.dots + 1
    end
    local dots = page.custom._msuf2ContextColorShortcut
    M.IconSkinsPage.SelectDefault(page.tiles[1].skinId)
    mw:RunTimers()
    assert(dots:IsVisible() and not dots:IsEnabled() and dots.reason and dots.reason ~= "", "skin gate hid or failed to explain the dots")
    local tooltip, said = mw.env.GameTooltip
    local add, setOwner = tooltip.AddLine, tooltip.SetOwner
    tooltip.SetOwner = function() end
    tooltip.AddLine = function(_, line) said = said or line == dots.reason end
    World.FireScript(dots, "OnEnter")
    tooltip.AddLine, tooltip.SetOwner = add, setOwner
    World.FireScript(dots, "OnLeave")
    assert(said, "the skin gate did not reach the tooltip")
    M.IconSkinsPage.SelectDefault("CUSTOM")
    mw:RunTimers()
    assert(dots:IsEnabled() and not dots.reason, "the skin gate did not clear")
end

-- A single frame's health pick changes that frame only: in One color, no color its Health bar dots open writes the shared All
-- frames values (general.*; the frame's own unit color, unit.<scope>, is kept there). shortcut: health only; the power, class
-- resource, castbar text and gradient colors of a frame's palettes still write general.* (owner question; the health gradient color
-- follows the frame's Saved bar style scope, shared while that is off).
local function Text(value, out)
    if type(value) ~= "table" then out[#out + 1] = tostring(value) return end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
        out[#out + 1] = tostring(key) .. "="
        Text(value[key], out)
    end
end
local function General()
    local out = {}
    Text(M.EnsureDB().general, out)
    return table.concat(out, ";")
end
local function CheckOwnWrites(ui, scopes)
    local writes = 0
    for _, scope in ipairs(scopes) do
        assert(ui:SetScope(scope) or ui.scope == scope, "no scope " .. scope)
        mw:RunTimers()
        local conf = M.EnsureDB()[scope]
        local mode = conf and conf.healthColorMode
        if conf then conf.healthColorMode = "unified" end
        ui.refreshEditorControls = true
        for _, home in ipairs(ui.homes) do
            for _, tab in ipairs(home.key == "Health bar" and (home.tabs or { false }) or {}) do
                local part = tab and tab.parts and tab.parts[1]
                if part then assert(ui:SelectPart(part.key, true)) else assert(Homes.Open(ui, home.key)) end
                mw:RunTimers()
                local all = {}
                for _, button in ipairs(ui.homeDotButtons or {}) do all[#all + 1] = button end
                if ui.homeStatusDots then all[#all + 1] = ui.homeStatusDots end
                for _, button in ipairs(all) do
                    for _, source in ipairs(button:IsVisible() and button.dots.sources or {}) do
                        for _, target in ipairs(source.targets and source.targets() or {}) do
                            if target.setRGB and target.getRGB and target._msuf2ContextColorId ~= "unit." .. scope
                                and target.label ~= "Health gradient color" then
                                local before, r, g, b = General(), target.getRGB()
                                target.setRGB(.123, .456, .789)
                                assert(General() == before, ("%s %s > %s: %s writes the All frames colors"):format(client, scope, home.key,
                                    tostring(target.label)))
                                target.setRGB(r, g, b)
                                writes = writes + 1
                            end
                        end
                    end
                end
            end
        end
        if conf then conf.healthColorMode = mode end
    end
    assert(writes > 0, client .. ": no frame color was written")
end
local unit = assert(M.EditorPilot.Open("player"))
local scopes = {}
for _, tab in ipairs(unit.selector.values) do if not tab.page and tab.value ~= "all frames" then scopes[#scopes + 1] = tab.value end end
CheckEditor(unit, scopes)
if M.PageDescriptor("swingtimers") then
    assert(M.SelectPage("swingtimers"))
    mw:RunTimers()
    local swing = assert(M.cache.swingtimers.editorUI)
    local hands = {}
    for _, tab in ipairs(swing.mod.adapter.ScopeTabs()) do hands[#hands + 1] = tab.value end
    CheckEditor(swing, hands)
end
CheckDefaults()
CheckSkins()
CheckOwnWrites(assert(M.EditorPilot.Open("player")), scopes)
assert(totals.dots > 0 and totals.reached > 0, client .. ": the walk met no color dots")
print(("OK homes color dots %s: %d homes, %d dots (%d greyed with a reason), %d colors reached, %d All frames rows"):format(client,
    totals.homes, totals.dots, totals.greyed, totals.reached, totals.own))
