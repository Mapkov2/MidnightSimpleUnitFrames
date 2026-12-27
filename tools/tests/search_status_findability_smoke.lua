-- Actual cold search and cached navigation; no page builders run to seed search.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", locale = locale })
local M, failures, checked = mw.M, {}, 0
assert(mw.core.FinalizeLocale() == locale)
local api, index = M.Search._CoreAPI, M.Search.StaticIndex
local methods, illegalSizeHook = mw.world.widgets.Methods, false
local hook = methods.HookScript
function methods:HookScript(name, ...)
    if self._msuf2PreviewRange and name == "OnValueChanged" then illegalSizeHook = true end
    return hook(self, name, ...)
end
local function Check(ok, message)
    checked = checked + 1
    if not ok then failures[#failures + 1] = message end
end
local function Ready()
    api.GetSearchRecords()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search timers did not drain")
end
local function Status(row, page)
    local section = index.TargetField(row, "sectionId")
    local id = index.TargetField(row, "controlId") or ""
    return (not page or row.key == page) and
        (section == "status_icons" or section == "sicons" or id:find(".status.", 1, true))
end
local function Find(query, page, limit)
    Ready()
    local rows = api.SearchPages(query)
    for i = 1, math.min(limit or 5, #rows) do
        if Status(rows[i], page) then return rows[i] end
    end
    return nil, rows[1] and (rows[1].key .. "/" .. rows[1].label) or "empty"
end
Ready()
-- A named switch owns its indicator even when the frame has many possible status contracts.
local function CheckStatusTarget(scope, query, value)
    local page = "uf_" .. scope
    if not M.SupportsUnitPage(page) then return end
    local spec = M.UnitPage.FindStatusSpec(scope, value)
    for _, row in ipairs(api.SearchPages(query)) do
        if index.TargetField(row, "controlId") == "menu2." .. page .. ".unit.status.selected.enabled" then
            local exact = row.exactTarget
            Check(exact.prepareKind == "unitStatus" and exact.prepareValue == value and exact.settingKey == scope .. "." .. spec.show
                and row.label:find(M.Tr(spec.text), 1, true) and M.Search.FormatBreadcrumb(row):find(M.Tr(spec.text), 1, true),
                "status target, label or path mismatch for " .. query .. " -> " .. tostring(exact.prepareValue))
            return
        end
    end
    Check(false, "missing status switch for " .. query)
end
CheckStatusTarget("boss", "boss raid icon", "raidmarker")
CheckStatusTarget("player", M.Tr("Player") .. " " .. M.Tr("Leader Icon"), "leader")
CheckStatusTarget("player", "player ghost text shown", "statusGhostText")
local ranksSupported = flavor == "Forever" or flavor == "Vanilla" or flavor == "TBC"
for _, case in ipairs({
    { "Show spell rank", "general.castbarPlayerShowSpellRank", ranksSupported },
    { "Show PvP countdown", "player.pvpIndicatorCountdownEnabled", flavor == "Forever" },
}) do
    local found = false
    for _, row in ipairs(api.SearchPages(M.Tr(case[1]))) do
        if index.TargetField(row, "settingKey") == case[2] then found = true break end
    end
    Check(found == case[3], "cold search exposed the wrong client setting: " .. case[1])
end
local cold = {
    { "status icons" }, { "statusicons" }, { "Status-Icons" },
    { "where are status icons" }, { "where are player status icons", "uf_player" },
    { "where are party status icons", "gf_indicators" },
    { "player status icons", "uf_player" }, { "target status icons", "uf_target" },
    { "party status icons", "gf_indicators" }, { "raid status icons", "gf_indicators" },
    { "combat icon", "uf_player" }, { "resting icon", "uf_player" },
    { "leader icon", "uf_player" }, { "assist icon", "uf_player" },
    { "ready check", "gf_indicators" }, { "role icon", "gf_indicators" },
    { M.Tr("Assist Icon"), "uf_player" }, { M.Tr("Rested (player only)"), "uf_player" },
}
if locale == "deDE" then
    for _, case in ipairs({ { "Statussymbole" }, { "Status Symbole" }, { "Kampfsymbol", "uf_player" },
        { "Ruhesymbol", "uf_player" }, { "Gruppenleiter", "uf_player" }, { "Rollensymbol", "gf_indicators" } }) do
        cold[#cold + 1] = case
    end
end
for _, case in ipairs(cold) do
    local found, first = Find(case[1], case[2])
    Check(found ~= nil, "cold query " .. case[1] .. " -> " .. tostring(first))
end
Check(not M.cache.uf_player and not M.cache.gf_indicators, "cold search built a destination page")
-- A generic query must lead to the switch, not the shared offsets or an unrelated custom icon.
for _, case in ipairs({
    { "role icon", "roleIcon", "Role Icon", "party" },
    { M.Tr("Raid") .. " " .. M.Tr("Role Icon"), "roleIcon", "Role Icon", "raid" },
    { M.Tr("Ready Check"), "readyCheckIcon", "Ready Check", "party" },
    { "raid ready check", "readyCheckIcon", "Ready Check", "raid" },
    { M.Tr("Role Icon"), "roleIcon", "Role Icon", "party" },
    { "ready check", "readyCheckIcon", "Ready Check", "party" },
}) do
    local row = api.SearchPages(case[1])[1]
    local setting = "gf_" .. case[4] .. "." .. case[2]
    Check(row and row.key == "gf_indicators" and row.label == M.Tr(case[3])
        and index.TargetField(row, "settingKey") == setting, "first result for " .. case[1])
    if row then
        local opened, _, exact = api.OpenSearchTarget(row.key, case[1], row.label, nil, row.route, row.exactTarget)
        Ready()
        local ui = M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI
        Check(opened and exact and ui and ui.scope == case[4] and ui.inspectedKey == case[3]
            and ui.inspectedSetting and ui.inspectedSetting.savedKey == setting, "wrong icon for " .. case[1])
    end
end
for _, query in ipairs({ "leader icon", "group leader icon", "Gruppenleiter" }) do
    local row = api.SearchPages(query)[1]
    Check(row and row.key == "uf_player" and index.TargetField(row, "controlId") == "menu2.uf_player.unit.status.indicator.leader",
        "first result for " .. query)
    if row then
        local opened, _, exact = api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget)
        Ready()
        local ui = M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI
        Check(opened and exact and ui and ui.scope == "player" and ui.inspectedSetting
            and ui.inspectedSetting.status == "leader", "wrong icon for " .. query)
    end
end
local routes = {
    { "player assist icon", "uf_player", "player", "assist" },
    { "player assist icon size", "uf_player", "player", "assist" },
    { "player combat icon size", "uf_player", "player", "statusCombat" },
    { "target race text color", "uf_target", "target", "raceText" },
    { "player combat icon", "uf_player", "player", "statusCombat" },
    { "player resting icon", "uf_player", "player", "statusResting" },
    { "target race text", "uf_target", "target", "raceText" },
    { "target class text", "uf_target", "target", "classText" },
    { "boss number", "uf_boss", "boss", "bossNumber" },
    { M.Tr("Player") .. " " .. M.Tr("Assist Icon"), "uf_player", "player", "assist" },
}
for _, case in ipairs(routes) do
    if not M.SupportsUnitPage(case[2]) then
        Check(Find(case[1], case[2]) == nil, "unsupported unit found: " .. case[2])
    else
    for pass = 1, 2 do
        M.unitStatusSelection = M.unitStatusSelection or {}
        M.unitStatusSelection[case[3]] = "leader"
        local row = Find(case[1], case[2])
        Check(row ~= nil, "route query " .. case[1] .. " pass " .. pass)
        if row then
            local opened, anchor, exact = api.OpenSearchTarget(row.key, case[1], row.label, nil, row.route, row.exactTarget)
            Ready()
            Check(opened and anchor and exact, "exact navigation " .. case[1] .. " pass " .. pass)
            local ui = M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI
            local selected = ui and ui.inspectedSetting
            Check(ui and ui.scope == case[3] and selected and selected.status == case[4],
                "wrong selection " .. case[1] .. ": " .. tostring(selected and selected.status))
        end
    end
    end
end
local colorRow = assert(Find("target race text color", "uf_target"))
local ui = assert(M.cache.uf_editor.editorUI)
if locale == "enUS" then
    local query, play, flash = "Player Level Text Color", M.Theme.PlayNeonFlash
    local row = assert(api.SearchPages(query)[1])
    M.Theme.PlayNeonFlash = function(frame) flash = frame end
    assert(not ui.columns and api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 360)
    ui:Layout()
    Ready()
    M.Theme.PlayNeonFlash = play
    Check(flash and flash == ui.homeStatusDots and ui.inspectorPanel:GetVerticalScroll() > 0, "first layout missed " .. query)
end
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
local _, _, exact = api.OpenSearchTarget(colorRow.key, "target race text color", colorRow.label, nil, colorRow.route, colorRow.exactTarget)
Check(exact, "laid out target color action did not receive focus")
-- The inspector's action row, or the action strip of a unit frame's home.
local colorButton = M.EditorPilot.ActionButton(ui, index.TargetField(colorRow, "controlId"))
assert(colorButton and colorButton:IsVisible(), "missing Race Text color button")
local picker, owners = M.Widgets.OpenColorContextPicker
M.Widgets.OpenColorContextPicker = function(_, items) owners = items end
colorButton:Click("LeftButton")
M.Widgets.OpenColorContextPicker = picker
assert(owners and #owners == 1, "missing native color owner")
local f = assert(M.UnitPage.FindStatusSpec("target", "raceText").colorPrefix)
local db = mw.env.MSUF_DB
local other = db.player[f .. "ColorR"]
owners[1]._msuf2OnColorChanged(.21, .43, .65)
Check(db.target[f .. "ColorR"] == .21 and db.target[f .. "ColorG"] == .43 and db.target[f .. "ColorB"] == .65
    and db.player[f .. "ColorR"] == other, "native text dialog wrote another indicator")
local hasLayerStatus = false
for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
    if spec.value == "layerStatusText" then hasLayerStatus = true end
end
Check(hasLayerStatus == (flavor == "Forever"), "layer status client availability")
if flavor == "Forever" then
    local queries = { "party layer status", "raid layer status" }
    if locale == "deDE" then queries[#queries + 1] = "party Layerstatus" end
    for _, query in ipairs(queries) do
        local row = Find(query, "gf_indicators")
        Check(row ~= nil, "layer status search: " .. query)
        if row then
            local opened, anchor, exact = api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget)
            Ready()
            Check(opened and anchor and exact, "layer status navigation: " .. query)
            local ui = M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI
            local selected = ui and ui.inspectedSetting
            Check(selected and selected.status and selected.status.value == "layerStatusText", "layer status selection: " .. query)
        end
    end
end
Ready()
local auraQuery = locale == "deDE" and "Raid Debuffs größer" or "Raid Debuff Size"
local auraRow = api.SearchPages(auraQuery)[1]
Check(auraRow and auraRow.key == "gf_auras" and auraRow.exactTarget.prepareValue == "raid_debuff_layout",
    "raid aura size query did not rank the scoped control first")
if auraRow and auraRow.key == "gf_auras" then
    local group = assert(M.GroupEditor.Open("party"))
    group.body:SetSize(1250, 540)
    group.inspectorPanel:SetSize(380, 470)
    group:Layout()
    local opened, _, exact = api.OpenSearchTarget(auraRow.key, auraQuery, auraRow.label, nil, auraRow.route, auraRow.exactTarget)
    Ready()
    local setting = group.inspectedSetting
    local widget = setting and group.unitEditorWidgets[setting.key]
    Check(opened and exact and group.scope == "raid" and group.inspectedKey == "Debuffs"
        and setting.savedKey == "gf_raid.auras.debuff.size" and widget and widget:IsVisible(),
        "raid aura size result did not reach the exact slider")
end
Ready()
local castQuery = locale == "deDE" and "Ziel Zauberzeit" or "target cast time"
local castRow = api.SearchPages(castQuery)[1]
Check(castRow and index.TargetField(castRow, "settingKey") == "general.castbarTargetTimePosition",
    "target cast time did not rank the position control first")

-- The fixture stores anchors but does not clip children. Resolve the actual flash relative to the scroll child.
local function Edge(point, low, high, size)
    if point:find(low) then return 0 end
    return point:find(high) and size or size / 2
end
local function Position(frame, child)
    if frame == child then return 0, 0 end
    local point, parent, relative, x, y = frame:GetPoint(1)
    assert(point and parent and relative, "flash outside the inspector")
    local left, top = Position(parent, child)
    return left + x + Edge(relative, "LEFT", "RIGHT", parent:GetWidth()) - Edge(point, "LEFT", "RIGHT", frame:GetWidth()),
        top - y + Edge(relative, "TOP", "BOTTOM", parent:GetHeight()) - Edge(point, "TOP", "BOTTOM", frame:GetHeight())
end
local function Visible(editor, frame, where)
    local panel, child = editor.inspectorPanel, editor.inspectorChild
    local left, top = Position(frame, child)
    local width, height, offset = frame:GetWidth(), frame:GetHeight(), panel:GetVerticalScroll()
    local view = panel:GetHeight()
    Check(frame:IsVisible() and width > 0 and height > 0 and left >= 0 and left + width <= panel:GetWidth()
        and top >= offset and top + height <= offset + view,
        where .. " flash " .. top .. ".." .. (top + height) .. " outside " .. offset .. ".." .. (offset + view))
    local center = math.max(0, math.min(top + (height - view) / 2, child:GetHeight() - view))
    Check(math.abs(offset - center) < 1, where .. " expected scroll " .. center .. ", got " .. offset)
end
local function FirstJump(query)
    assert(M.SelectPage("home"))
    M.InvalidatePage("uf_editor")
    Ready()
    local row = assert(api.SearchPages(query)[1], query)
    local play, flash = M.Theme.PlayNeonFlash
    M.Theme.PlayNeonFlash = function(frame) flash = frame end
    local opened, _, matched = api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget)
    local editor = assert(M.cache.uf_editor.editorUI)
    assert(not editor.columns, query .. " already laid out")
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 360)
    editor:Layout()
    Ready()
    M.Theme.PlayNeonFlash = play
    Check(opened and matched and M.activeKey == "uf_editor" and editor.scope == "player", query .. " missed player")
    return editor, flash
end
local function FirstJumps()
    local editor, flash = FirstJump("Player Add buff custom 1")
    Check(editor.auraListLane == "custom1" and editor.auraListEntry and editor.auraListEntry.wrapper:IsVisible()
        and flash and flash:IsVisible() and flash._msuf2RuntimeControlId == "menu2.aura_lists.auras.custom-container.custom1.whitelist.add",
        "first tool search missed the add button in the list editor")
    if editor.auraListEntry then editor.auraListTool.back:Click("LeftButton") end

    editor, flash = FirstJump("Player Health Bar Color")
    local setting = editor.inspectedSetting
    Check(setting and setting.savedKey == "player.healthBarColor" and flash and flash == editor.colorDots[setting], "first color search missed dots")
    if flash then Visible(editor, flash, "first health color") end
    Check(not editor.revealSetting, "first color search left a reveal pending")
    local child, writes = editor.inspectorChild, 0
    local setHeight = child.SetHeight
    function child:SetHeight(height)
        writes = writes + 1
        setHeight(self, height)
    end
    for i = 1, 3 do M.EditorShellPanels.Inspector.PaintRows(editor) end
    child.SetHeight = setHeight
    Check(writes == 0, "unchanged color repaints recalculated child height " .. writes .. " times")
end
local function Jumps(height)
    local group = assert(M.GroupEditor.Open("party"))
    local unit = assert(M.EditorPilot.Open("player"))
    local flash, play = nil, M.Theme.PlayNeonFlash
    for _, editor in ipairs({ group, unit }) do
        editor.body:SetSize(1250, height + 100)
        editor.inspectorPanel:SetSize(380, height)
        editor:Layout()
    end
    Ready()
    for _, case in ipairs({
        { "Player Level Text Color", unit, "player", "Status icons", "status:level" },
        { "Player Status Indicator Selector", unit, "player", "Status icons", "player.showLeaderIcon" },
        { "Player Buff Blacklist", unit, "player", "Buffs", "menu.auraLists" },
        { "Target Race Text", unit, "target", "Status icons", "target.showRaceIndicator" },
        { "Party Role Icon", group, "party", "Status icons", "gf_party.roleIcon" },
        { "Player Status Icons", unit, "player", "Status icons", "icons" },
        { "Party Status Icons", group, "party", "Status icons", "icons" },
        { "Raid Role Icon DPS", group, "raid", "Status icons", "gf_raid.roleIconShowDPS" },
        { "Raid Debuff Size", group, "raid", "Debuffs", "gf_raid.auras.debuff.size", "Debuffs/Debuffs/Rows and place" },
        { "Party Health Gradient", group, "party", "Health bar", "gf_party.enableGradient", "Health bar//Gradient and gloss" },
        { "Target Health Gloss Strength", unit, "target", "Health bar", "target.healthGlossStrength", "Health bar//Gradient and gloss" },
        { "Player Maximum Health Loss Color", unit, "player", "Health bar", "player.tempMaxHealthColor", "Health bar//Maximum-health loss" },
        { "Player Health Bar Color", unit, "player", "Health bar", "player.healthBarColor" },
        { "Player Heal Prediction", unit, "player", "Health bar", "player.healPredEnabled", "Health bar//Heal prediction" },
        { "Maximum-health loss", unit, "player", "Health bar", "heading", "Health bar//Maximum-health loss" },
    }) do
        local query, editor, scope, home, key, fold = unpack(case)
        local where = query .. " at " .. height
        if fold then
            assert(editor:SetScope(scope))
            local state = M.UnitEditorHomes.OpenState(editor, editor.homes.byKey[home])
            state[fold] = false
            editor:RefreshSelection()
        end
        local row = key == "heading" and { key = "opt_bars", exactTarget = { editorScope = scope, sectionId = "bars_temp_max_health" } }
            or assert(api.SearchPages(query)[1], where)
        flash = nil
        M.Theme.PlayNeonFlash = function(frame) flash = frame end
        local opened, _, matched = api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget)
        Ready()
        M.Theme.PlayNeonFlash = play
        Check(opened and matched and M.cache[M.activeKey].editorUI == editor and editor.scope == scope and editor.homeKey == home, where .. " wrong home")
        Check(editor.inspectorPanel:GetHeight() == height, where .. " wrong inspector height")
        if fold then Check(editor.currentRows.openDetails[fold], where .. " section stayed folded") end
        local setting, target = editor.inspectedSetting
        if key == "heading" then target = editor.currentRows.disclosures[fold]
        elseif key == "icons" then
            local holder = flash and flash:GetParent()
            if holder and holder.captions and select(2, flash:GetPoint(1)) == holder.captions.icons then target = flash end
        elseif key == "status:level" then
            Check(editor.inspectedKey == key, where .. " wrong status")
            target = editor.homeStatusDots
        elseif setting and setting.savedKey == key then
            target = editor.colorDots and editor.colorDots[setting] or editor.unitEditorWidgets[setting.key]
        end
        Check(flash and flash == target, where .. " missed flash target")
        if flash and flash == target then Visible(editor, flash, where) end
        if key == "menu.auraLists" then
            Check(not editor.auraListEntry and setting.listPart == "Buffs", where .. " did not land on the card")
            target:Click("LeftButton")
            Check(editor.auraListLane == "buff" and editor.auraListTool.frame:IsVisible(), where .. " card did not open the full list")
            editor.auraListTool.back:Click("LeftButton")
            Ready()
        end
    end
end
if locale == "enUS" then
    Jumps(360)
    Jumps(700)
    FirstJumps()
end
-- All frames lists the shared Midnight Style switch once, under a frame page this client has.
do
    local key, query, row = "general.statusIconsUseMidnightStyle", "status indicator style"
    assert(M.SelectPage("home"))
    Ready()
    for _, candidate in ipairs(api.SearchPages(query)) do
        if index.TargetField(candidate, "settingKey") == key then row = candidate break end
    end
    Check(row ~= nil, "the status indicator style switch is not among the results")
    if row then
        local opened, _, matched = api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget)
        Ready()
        local editor = M.activeKey == "frame_defaults" and M.cache.frame_defaults.editorUI
        Check(opened and matched and editor and editor.scope == "all frames" and editor.inspectedSetting
            and editor.inspectedSetting.savedKey == key, "the status indicator style result did not open All frames")
    end
end
Check(not illegalSizeHook, "the preview size command was skinned as a native slider")
for _, failure in ipairs(failures) do print("FAIL: " .. failure) end
assert(#failures == 0, #failures .. " search regressions")
print("search_status_findability_smoke " .. flavor .. " " .. locale .. ": " .. checked .. " checks")
