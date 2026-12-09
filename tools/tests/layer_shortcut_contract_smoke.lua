-- MSUF's one layer shortcut (W.LayerShortcut / M.CreateLayerShortcut):
--   * every 0-30 layer slider of every public page and of every unit and group
--     editor scope carries it: the two-squares layer symbol (textures), never
--     the dot symbol;
--   * a click opens the addon-wide layer overview at the shortcut with the
--     slider's own element selected and listed first; the same click again
--     closes it;
--   * the host API takes a row descriptor (a Suite preview part): the row and
--     its related rows join the overview, the descriptor's row is selected, and
--     an edit reaches the descriptor's setter; a provider's row id selects that
--     row without a second copy of it.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeCore = MenuWorld.InstallNativeUnitInputs, clientScriptBindings = true,
    nativeButtonLifecycle = true, tocMetadata = true })
local M, env = mw.M, mw.env
M.EagerSections = true
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
local function Click(widget)
    assert(widget and widget:GetScript("OnClick"), "clickable control missing")(widget, "LeftButton")
    Settle()
end
local function Symbol(button)
    local squares = button._msuf2LayerSquares
    return squares and #squares == 2 and button._msuf2ThreeDotTextures == nil
        and button._msuf2Label._msuf2AlwaysHidden == true and not button._msuf2Label:IsShown()
end
local function Popup() return M.LayerOverview.popup end
local function FirstDataRow(popup)
    for _, row in ipairs(popup._rows or {}) do
        if row:IsShown() and row._rowType == "data" then return row end
    end
end
-- The row a slider's setting path belongs to, by the schema's own resolver.
local function ExpectedRow(slider)
    local ok, path = pcall(M.ControlSchema.ResolvePath, slider._msuf2ControlSchema)
    if not ok then return nil end
    for _, row in ipairs(M.CollectLayerOverviewRows()) do
        if row.settingKey == path then return row.id end
        for _, alias in ipairs(row.paths or {}) do if alias == path then return row.id end end
    end
end

------------------------------------------------------------------ every slider
local pages = {}
for key in pairs(M.pages) do pages[#pages + 1] = key end
table.sort(pages)
local sliders, selectedCount = 0, 0
local groupScopes = { party = true, raid = true, mythicraid = true, priority = true }
-- The overview rows that claim a path the shortcut looks for: none when the overview does not list the element (a spell's
-- own frame effect), several when the shortcut cannot tell which one is meant.
local function ClaimedRows(shortcut)
    local focus, claimed = shortcut._msuf2LayerFocus.resolve(), {}
    for _, row in ipairs(M.CollectLayerOverviewRows()) do
        for _, key in ipairs(focus and focus.settingKeys or {}) do
            local hit = row.settingKey == key
            for _, alias in ipairs(row.paths or {}) do hit = hit or alias == key end
            if hit then claimed[row.id] = true end
        end
    end
    return claimed
end
-- The selection findings are collected, so one run names every slider whose shortcut misses its row.
local gaps = {}
-- A click opens the overview at the slider's own row, the same click closes it. `want` names the row the editor scope
-- itself selects, for a slider whose schema resolves its path with the very resolver the shortcut uses.
local function CheckOverview(frame, shortcut, name, want)
    Click(shortcut)
    local popup = Popup()
    Check(popup and popup:IsShown() and popup._anchor == shortcut, name .. ": the overview did not open")
    local selected, expected, claimed = popup._selected, ExpectedRow(frame), ClaimedRows(shortcut)
    local id = selected and selected.id
    if want and id ~= want then
        gaps[#gaps + 1] = ("%s: selected %s instead of the scope's %s"):format(name, tostring(id), want)
    elseif expected and id ~= expected then
        gaps[#gaps + 1] = ("%s: selected %s instead of %s"):format(name, tostring(id), expected)
    elseif not expected and (id and not claimed[id] or not id and next(claimed)) then
        local ids = {}
        for claimedId in pairs(claimed) do ids[#ids + 1] = claimedId end
        table.sort(ids)
        gaps[#gaps + 1] = ("%s: selected %s, its path is claimed by %s"):format(name, tostring(id), table.concat(ids, ", "))
    end
    if selected then
        selectedCount = selectedCount + 1
        local first = FirstDataRow(popup)
        Check(first and first._data == selected and first._selected, name .. ": the selected row does not lead")
    end
    Click(shortcut)
    Check(not popup:IsShown(), name .. ": a second click did not close the overview")
end
-- The layer symbol on a slider's shortcut, then the overview contract.
local function CheckSlider(frame, shortcut, name, want)
    sliders = sliders + 1
    Check(Symbol(shortcut) and shortcut._msuf2LayerOverviewButton, name .. ": the shortcut lost the layer symbol")
    CheckOverview(frame, shortcut, name, want)
end
-- The public pages still holding layer sliders.
for _, key in ipairs(pages) do
    assert(M.SelectPage(key) ~= false, "page did not open: " .. key)
    Settle()
    for _, frame in ipairs(mw.world.widgets.frames) do
        local shortcut = frame._msuf2LayerShortcutButton
        if shortcut and frame:IsVisible() then
            CheckSlider(frame, shortcut, key .. " " .. tostring(frame._msuf2Title and frame._msuf2Title:GetText()))
        end
    end
end
-- The editor holds the unit and group sliders: reveal every layer row of every part of every scope this client offers.
local db, GF = M.EnsureDB(), mw.core.GF
GF.EnsureDB()
local offered = {}
for _, editor in ipairs({ "player", "party" }) do
    for _, tab in ipairs(Rows.Open(mw, editor).selector.values) do offered[tab.value] = true end
end
local scopes = {}
for _, scope in ipairs({ "all frames", "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss",
    "arena", "party", "raid", "mythicraid", "priority" }) do
    if offered[scope] then scopes[#scopes + 1] = scope end
end
for _, scope in ipairs(scopes) do
    if groupScopes[scope] then GF.GetConf(scope).enabled = true elseif db[scope] then db[scope].enabled = true end
    local ui = Rows.Open(mw, scope)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            -- The shortcut belongs to a slider whose label names a layer; a draw-order slider is not one.
            if row.layer and tostring(row.label):lower():find("layer", 1, true) then
                local name = scope .. " " .. part.key .. " " .. tostring(row.label)
                Check(ui:Reveal(scope, part.key, row), name .. ": the row did not reveal")
                Settle()
                local widget = ui.unitEditorWidgets[row.key]
                local shortcut = widget and widget:IsVisible() and widget._msuf2LayerShortcutButton
                Check(shortcut, name .. ": the layer slider has no shortcut")
                -- The frame outline layer is the editor scope's own bars row: All frames is the shared one.
                local schema = widget._msuf2ControlSchema
                local outline = schema and schema.id == "menu2.opt.bars.global.outline.layer"
                local barsScope = scope == "all frames" and "shared" or groupScopes[scope] and "gf_" .. scope or scope
                CheckSlider(widget, shortcut, name, outline and ("bars.%s.barOutlineLayer"):format(barsScope) or nil)
            end
        end
    end
end
Check(sliders >= 10, ("only %d layer sliders"):format(sliders))

------------------------------------------------------------------ host API
local parent = env.CreateFrame("Frame", nil, env.UIParent)
local writes = {}
local function Part(id, label, value)
    return { id = id, area = "Suite Test", scope = "Preview", label = label, value = value, default = 0,
        settingKey = "suite.test." .. id, edit = { kind = "external", set = function(edit, layer)
            writes[#writes + 1] = { id, layer }
            return edit ~= nil
        end } }
end
local plate = Part("test.plate", "Plate", 4)
plate.related = { Part("test.text", "Text", 7), Part("test.icon", "Icon", 2) }
local button = M.CreateLayerShortcut(parent, plate)
Check(Symbol(button), "the host API shortcut lost the layer symbol")
Click(button)
local popup = Popup()
Check(popup:IsShown() and popup._selected and popup._selected.id == "test.plate" and popup._selected.layer == 4,
    "the descriptor's row is not selected")
local listed = {}
for _, row in ipairs(popup._rows) do
    if row:IsShown() and row._rowType == "data" then listed[#listed + 1] = row._data.id end
end
Check(table.concat(listed, ",") == "test.plate,test.text,test.icon",
    "the related rows are not the overview's context: " .. table.concat(listed, ","))
Check(M.LayerOverview.SetLayerValue(popup._selected, 9) and writes[1][1] == "test.plate" and writes[1][2] == 9,
    "an edit did not reach the descriptor's setter")
Click(button)
local providerRow = assert(M.CollectLayerOverviewRows()[1], "no provider rows")
local byId = M.CreateLayerShortcut(parent, providerRow.id)
Click(byId)
local copies = 0
for _, row in ipairs(popup._rows) do
    if row:IsShown() and row._rowType == "data" and row._data.id == providerRow.id then copies = copies + 1 end
end
Check(popup._selected and popup._selected.id == providerRow.id and copies == 1, "a provider row id did not select its one row")
byId:Hide()

local areaPages = { suite_minimap = "Suite Minimap", suite_nameplates = "Suite Nameplates", suite_hud = "Suite HUD" }
M.RegisterLayerOverviewProvider("suite-page-contract", function(sink)
    for page, area in pairs(areaPages) do
        local row = Part(page, area, 2)
        row.area = area
        sink:Layer(row)
    end
end)
local oldPage = M.activeKey
for page, area in pairs(areaPages) do
    popup:Hide()
    M.activeKey = page
    M.ShowLayerOverview(parent)
    local first = FirstDataRow(popup)
    Check(popup._context.label == area and first and first._data.id == page,
        page .. ": overview opened outside its provider area")
end
popup:Hide()
M.activeKey = oldPage

------------------------------------------------------------------ Edit Mode and sources
-- The unit popup's detached power bar layer button: the same symbol, its own row selected.
local EM = assert(env.MSUF_EM2, "Edit Mode is not loaded")
Check(EM.UnitPopup.Open("player", env.UIParent), "the unit popup did not open")
Settle()
local unitPopup
for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == "MSUF_EM2_UnitPopup" then unitPopup = frame end end
local dpb = assert(unitPopup and unitPopup.dpbLayerInfoButton, "the unit popup has no layer button")
Check(dpb._msuf2LayerSquares and #dpb._msuf2LayerSquares == 2, "the Edit Mode layer button lost the layer symbol")
Click(dpb)
Check(popup:IsShown() and popup._anchor == dpb and popup._selected
    and popup._selected.id == "unit.player.detachedPowerBarFrameLevelOffset", "Edit Mode did not select the detached power bar")
EM.UnitPopup.Close()
-- Every source that makes a layer shortcut draws it with the one symbol helper.
local makers = 0
for _, relative in ipairs(mw.world.loaded) do
    local file = io.open(root .. "/" .. relative, "rb")
    local source = file and file:read("*a") or ""
    if file then file:close() end
    if source:find("_msuf2LayerOverviewButton = true", 1, true) then
        makers = makers + 1
        Check(source:find("AddLayerSymbol(", 1, true) or source:find("AddLayerSquaresTextures(", 1, true),
            relative .. " makes a layer shortcut without the layer symbol")
    end
end
Check(makers >= 2, "the layer shortcut makers were not found")
Check(#gaps == 0, ("%d layer shortcuts miss their row:\n%s"):format(#gaps, table.concat(gaps, "\n")))
mw.M.HideSlashMenuAndMinibar(mw.win)
print(("PASS layer shortcut %s: %d sliders, %d selected rows, host API; %d checks"):format(flavor, sliders, selectedCount, checks))
