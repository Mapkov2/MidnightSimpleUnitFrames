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

Check(not illegalSizeHook, "the preview size command was skinned as a native slider")
for _, failure in ipairs(failures) do print("FAIL: " .. failure) end
assert(#failures == 0, #failures .. " search regressions")
print("search_status_findability_smoke " .. flavor .. " " .. locale .. ": " .. checked .. " checks")
