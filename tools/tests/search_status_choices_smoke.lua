-- Every choice the current client offers has a cold exact search destination.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", locale = locale })
local M, api = mw.M, mw.M.Search._CoreAPI
assert(mw.core.FinalizeLocale() == locale)
local function DrainTimers()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search timers did not drain")
end
local function ReadIndexById()
    api.GetSearchRecords()
    DrainTimers()
    local byId = {}
    for _, row in ipairs(api.GetSearchRecords()) do
        local id = M.Search.StaticIndex.TargetField(row, "controlId")
        if id then byId[id] = row end
    end
    return byId
end
local byId = ReadIndexById()
local count, failures = 0, {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
end
-- A status result can be painted first. Its scope cache must still include
-- other group pages, and a switch must act on the group named in the query.
if locale == "enUS" or locale == "enGB" then
    local db = M.EnsureDB()
    local party, raid = assert(db.gf_party), assert(db.gf_raid)
    local enabled, name, raidName = party.enabled, party.showName, raid.showName
    local parent = M.Theme.Button(M.frame, "", 260, 46, { history = false, noSearch = true })
    local query = "show party names"
    local hit = assert(api.SearchPages(query)[1])
    assert(hit.exactTarget.settingKey == "gf_party.showName")
    party.enabled = false
    M.Search.PaintSwitch(parent, api.SearchPages("party role icon")[1], "party role icon", true)
    assert(M.Search.PaintSwitch(parent, hit, query, true) == 0, "disabled group exposed a switch")
    party.enabled = true
    assert(M.Search.PaintSwitch(parent, hit, query, true) > 0, "enabled party name switch missing")
    M.searchResultsPending, M.searchResultsQuery, M.searchResults = false, query, { hit }
    local switch = parent._msuf2SearchSwitch
    local before = switch._current
    switch:GetScript("OnClick")(switch)
    assert(party.showName == not before and switch._current == not before and raid.showName == raidName, "wrong group switch")
    switch:GetScript("OnClick")(switch)
    assert(party.showName == before and switch._current == before, "could not restore party names")
    M.Search.PaintSwitch(parent)
    party.enabled, party.showName = enabled, name
end
for _, target in ipairs({
    { "uf_player", "unitStatusIndicator", "missingIndicator" },
    { "gf_indicators", "groupStatus", "player_roleIcon" },
    { "gf_indicators", "groupStatus", "party_missingIndicator" },
    { "uf_player", "groupStatus", "party_roleIcon" },
}) do
    Check(not M.SupportsSearchTarget(target[1], nil, target[2], target[3]), "invalid target accepted " .. target[3])
end
local legacy = { statusPetHappiness = "pet_happiness", statusPetXP = "pet_xp", statusThreat = "threat" }
local cases = {}
for page in pairs(M.editorSources) do
    local unit = page:match("^uf_(.+)$")
    if unit and M.SupportsUnitPage(page) then
        for _, choice in ipairs(M.UnitPage.StatusValues(unit)) do
            local id = "menu2." .. page .. ".unit.status.indicator." .. (legacy[choice.value] or choice.value:lower())
            local row = byId[id]
            Check(row ~= nil, "missing allowed choice " .. id)
            if row then
                local query = M.Tr(M.navSubpageLabels[page] or M.UnitPage.UnitTopLabelKey(unit)) .. " " .. M.Tr(choice.text)
                cases[#cases + 1] = { row = row, query = query, unit = unit, value = choice.value }
            end
        end
    end
end
for _, scopeInfo in ipairs(M.GroupPage.SCOPE_VALUES) do
    local scope = scopeInfo.value
    for _, spec in ipairs(M.GroupPage.GF_STATUS_ICON_SPECS) do
        local id = "menu2.gf_indicators.group.status.indicator." .. scope .. "." .. spec.value:lower()
        local row = byId[id]
        if mw.core.Client.SupportsGroupKind(scope) then
            Check(row ~= nil, "missing group choice " .. id)
            if row then cases[#cases + 1] = { row = row, query = M.Tr(scopeInfo.text) .. " " .. M.Tr(spec.text),
                scope = scope, value = spec.value } end
        else
            Check(row == nil, "unsupported group scope leaked " .. id)
        end
    end
end
local function TopChoice(case)
    local spec = case.unit and M.UnitPage.FindStatusSpec(case.unit, case.value)
    for rank, row in ipairs(api.SearchPages(case.query)) do
        if rank > 6 then break end
        if row == case.row then return row end
        if spec and spec.value == case.value and spec.show and row.key == "uf_" .. case.unit then
            local exact = row.exactTarget
            if exact and exact.controlId == "menu2." .. row.key .. ".unit.status.selected.enabled"
                and exact.prepareKind == "unitStatus" and exact.prepareValue == case.value
                and exact.settingKey == case.unit .. "." .. spec.show then
                return row
            end
        end
    end
end
local growth = {}
local function GenericGrowth(query)
    local target = assert(M.SearchData.NaturalQueryTarget(M.Search.Text.NormalizeSearchText(query)), query)
    assert(not target.querySettingKey and target.controlSuffix == ".field.growth.option.right", query)
end
local function Growth(query, scope, direction, preserve)
    local row = assert(api.SearchPages(query)[1], query)
    local exact = assert(row.exactTarget, query)
    assert(exact.controlId == "menu2.gf_layout.group.field.growth.option." .. direction, query)
    if preserve then
        GenericGrowth(query)
        assert(not exact.prepareKind and not exact.settingKey, query)
    else
        assert(exact.prepareKind == "groupScope" and exact.prepareValue == scope
            and exact.settingKey == "gf_" .. scope .. ".growth", "wrong growth scope for " .. query)
    end
    growth[#growth + 1] = { row = row, scope = scope, query = query, preserve = preserve }
end
if locale == "enUS" or locale == "deDE" then
    Growth("how do i put raid frames side by side", "raid", "right")
    Growth("raid horizontal growth", "raid", "right")
    Growth("how do i put party frames side by side", "party", "right")
    Growth("how do i put raid frames vertical", "raid", "down")
    Growth("how do i put party frames vertical", "party", "down")
    Growth("raid horizontal growth", "raid", "right")
    Growth("how do i put my M+ party frames side by side", "party", "right")
    Growth("how do i put raid frames and 小队框架 side by side", "party", "right", true)
    Growth("raid horizontal growth", "raid", "right")
    Growth("how do i put party frames and 团队框架 side by side", "raid", "right", true)
    for _, query in ipairs({
        "how do i put group members side by side",
        "how do i put party and raid frames side by side",
        "how do i put mythic raid frames side by side",
        "wie stelle ich gruppe und schlachtzug nebeneinander",
        "how do i put party frames and raidframes side by side",
        "how do i put raid frames and partyframes side by side",
        "how do i put party frames and raidframe side by side",
        "how do i put raid frames and partyframe side by side",
        "wie stelle ich raid und gruppenframes nebeneinander",
        "wie stelle ich raid und gruppenfenstern nebeneinander",
        "how do i put party and mythicraid frames side by side",
        "how do i put raid and mythicraid frames side by side",
        "how do i put party frames and banda side by side",
        "how do i put raid frames and groupe side by side",
        "how do i put raid frames and parties side by side",
        "wie stelle ich gruppe und schlachtzüge nebeneinander",
        "how do i put party and incursione frames side by side",
        "how do i put raid mitico frames side by side",
        "how do i put raid mythique frames side by side",
    }) do
        GenericGrowth(query)
    end
elseif locale == "frFR" and mw.core.Client.SupportsGroupKind("mythicraid") then
    Growth("comment mettre les cadres du raid mythique côte à côte", "mythicraid", "right", true)
end
-- Ranking uses the actual translated labels, before any target is built.
for _, case in ipairs(cases) do
    case.hit = TopChoice(case)
    Check(case.hit, "cold label missed " .. case.query)
end
Check(not M.cache.uf_editor and not M.cache.gf_editor and not M.cache.uf_player and not M.cache.gf_indicators, "cold label search constructed a destination")
-- Detached snapshots and complete deltas check the same profile values without
-- sorting and formatting every leaf into a second serialized string.
local Capture, _, _, Snapshot = assert(loadfile(root .. "/tools/tests/menu_schema_setter_parity_compare.lua"))()
local warmed, lastProfile = {}, nil
-- Cold routes build their destination once; cached view changes must preserve
-- the complete profile and reuse that tree while changing only menu selection.
local function CheckDestination(case, row)
    local exact = row.exactTarget
    local editorPage = case.unit and "uf_editor" or "gf_editor"
    local viewKey = row.key .. ":" .. (case.scope or "")
    -- Each snapshot still visits all live keys. Reuse unchanged immutable
    -- branches across successive choices, including changes made by cold pages.
    local before = warmed[viewKey] and Snapshot(lastProfile, mw.env.MSUF_DB)
    if before then lastProfile = before end
    local wrapper = warmed[viewKey] and M.cache[editorPage].wrapper
    local opened, anchor, matched = api.OpenSearchTarget(row.key, case.query, row.label, nil, nil, exact)
    DrainTimers()
    Check(opened and anchor and matched, "exact route failed " .. exact.controlId)
    local entry = M.cache[editorPage]
    local ui = entry and entry.editorUI
    local selected = ui and ui.inspectedSetting
    local status = selected and selected.status
    Check(selected and selected.control:match("%.status%.selected%.enabled$"), "did not select the native status toggle " .. exact.controlId)
    Check(M.activeKey == editorPage and ui and ui.scope == (case.unit or case.scope), "wrong frame " .. exact.controlId)
    Check((type(status) == "table" and status.value or status) == case.value, "wrong marker " .. exact.controlId)
    if before then
        Check(Capture(before, mw.env.MSUF_DB) == nil, "navigation changed profile " .. exact.controlId)
        Check(entry and entry.wrapper == wrapper, "navigation rebuilt cached page " .. exact.controlId)
    end
    warmed[viewKey] = true
end
for _, case in ipairs(cases) do
    if case.hit and case.hit ~= case.row then CheckDestination(case, case.hit) end
    CheckDestination(case, case.row)
    count = count + 1
end
-- All clicks use their original cold result. Request the index again once the
-- destination pages are built and check that every choice is still indexed.
local warmById = ReadIndexById()
for _, case in ipairs(cases) do
    local id = case.row.exactTarget.controlId
    Check(warmById[id] ~= nil, "missing choice in warm index " .. id)
    if case.hit and case.hit ~= case.row then
        CheckDestination(case, case.hit)
    end
end
-- Open the cold growth results in sequence so a stale group cannot satisfy both requests.
for _, case in ipairs(growth) do
    if case.scope == "mythicraid" then
        for _, status in ipairs(cases) do
            if status.scope == case.scope then
                CheckDestination(status, status.row)
                break
            end
        end
    end
    if case.preserve then assert(M.GroupEditor.CurrentScope() == case.scope, case.query) end
    local db, row = M.EnsureDB(), case.row
    local party, raid = db.gf_party.growth, db.gf_raid.growth
    assert(api.OpenSearchTarget(row.key, case.query, row.label, nil, nil, row.exactTarget))
    DrainTimers()
    local ui = M.cache.gf_editor.editorUI
    assert(M.activeKey == "gf_editor" and ui.scope == case.scope
        and ui.inspectedSetting.savedKey == "gf_" .. case.scope .. ".growth", case.query)
    assert(db.gf_party.growth == party and db.gf_raid.growth == raid, case.query)
end
-- A saved Raid spell has a scoped result even when Party has its own live preview of the same spec.
if flavor == "Mainline" and locale == "enUS" then
    local spec, gp, fire = "RestorationDruid", M.GroupPage, MenuWorld.FireScript
    local function Widget(ui, path)
        for _, row in ipairs(ui.partByKey["Spell indicators"].settings) do
            if row.control == "menu2.gf_auras.group.spell." .. path then return ui.unitEditorWidgets[row.key], row end
        end
        error(path)
    end
    local function Inspect(scope)
        local ui = assert(M.GroupEditor.Open(scope))
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
        DrainTimers()
        assert(ui:SelectPart("Spell indicators", true, nil, "all"))
        DrainTimers()
        local adapter, part, whole = ui.mod.adapter, ui.partByKey["Spell indicators"], ui.partByKey["Whole group"]
        local _, on = Widget(ui, "enabled")
        if not adapter.Presence(whole, scope) then assert(adapter.SetPresence(whole, scope, true)) end
        DrainTimers()
        if not adapter.Presence(part, scope, on) then
            assert(adapter.SetPresence(part, scope, true, on))
            -- The list normally refreshes the dependent rows after writing the switch.
            ui:RefreshSelection()
        end
        DrainTimers()
        local dropdown = Widget(ui, "spec")
        if dropdown:GetValue() ~= spec then
            dropdown:SetValue(spec)
            dropdown._msuf2OnValueChanged(spec)
            DrainTimers()
        end
        assert(gp.EffectiveSpellSpec(scope) == spec and gp.SpellIndicators(scope).enabled)
        return ui
    end
    local function Tile(ui, name)
        for _, tile in ipairs(Widget(ui, "tile.slot.1")._tiles) do
            if tile:IsVisible() and (name and tile._auraName == name or not name and tile._isAddTile) then return tile end
        end
        error("missing tile " .. tostring(name))
    end
    local function ClickRaid(from)
        mw:OpenNativePage("home")
        DrainTimers()
        local field = M.nav.searchBox
        if (field:GetText() or "") ~= "" then fire(field, "OnEscapePressed") end
        fire(field, "OnEditFocusGained")
        field:SetText("21562")
        fire(field, "OnTextChanged", true)
        DrainTimers()
        local palette = field._msuf2SearchPalette
        for i, hit in ipairs(palette.visibleResults) do
            local exact = hit.exactTarget
            if exact and exact.prepareKind == "groupSpellIndicator" and exact.prepareValue == "raid:" .. spec .. ":1459" then
                local button = palette.rows[i]
                assert(button:IsVisible() and button._msuf2PaletteResult == hit)
                fire(button, "OnClick", "LeftButton")
                DrainTimers()
                local ui = M.cache.gf_editor.editorUI
                assert(M.activeKey == "gf_editor" and ui.scope == "raid" and ui.inspectedKey == "Spell indicators")
                assert(Tile(ui, "1459") and gp.EffectiveSpellSpec("raid") == spec)
                local choice = assert(Widget(ui, "selected_aura"))
                assert(choice:IsVisible() and choice:GetValue() == "1459", from .. " to Raid chose " .. tostring(choice:GetValue()))
                assert(gp.CurrentSpellAura("raid") == "1459" and gp.CurrentSpellConfig("raid").spells == "1459,21562")
                return ui
            end
        end
        error("missing explicit Raid spell result")
    end
    local raid = Inspect("raid")
    assert(Tile(raid)._msuf2CommandAction.set("1459,21562"))
    DrainTimers()
    ClickRaid("Raid")
    for pass = 1, 2 do
        Inspect("party")
        local previous = gp.CurrentSpellAura("party")
        raid = ClickRaid("Party " .. pass)
        assert(gp.CurrentSpellAura("party") == previous)
        fire(Tile(raid, "Rejuvenation"), "OnClick", "LeftButton")
        DrainTimers()
        assert(Widget(raid, "selected_aura"):GetValue() == "Rejuvenation", "manual selection stayed on the search hit")
    end
end
for _, message in ipairs(failures) do print("FAIL: " .. message) end
assert(#failures == 0, #failures .. " status choice regressions")
if locale == "enUS" then
    -- The visible Alpha dropdown cannot supply Bravo's search destination.
    M.EnsureDB().profileVariants = assert(mw.core.ProfileVariants.Validate({ version = 1, entries = {
        { name = "Alpha", conditions = {}, patch = {} },
        { name = "Bravo", conditions = { inputMode = "gamepad" }, patch = {} },
    } }))
    M.ProfileSearch.Refresh()
    assert(mw:Select("profiles"))
    local inputs, dark = 0, 0
    for _, row in ipairs(M.ProfileSearch.Collect()) do
        if row.label == "Input mode" then inputs = inputs + 1 end
        if row.label == "Dark Mode condition" then dark = dark + 1 end
    end
    assert(dark == 2, "missing profile variant search controls")
    assert(inputs == (flavor == "Forever" and 2 or 0), "wrong number of Input mode targets: " .. inputs)
    if flavor == "Forever" then
        local api = M.Search._CoreAPI
        api.GetSearchRecords()
        mw:RunTimers(1000)
        local row = assert(api.SearchPages("Input mode Bravo")[1])
        assert(row.key == "profiles" and row.label == "Input mode" and row.answer == "Bravo",
            "first Input mode result did not identify Bravo")
        local ok, _, reached = M.Search.OpenTarget(row.key, row.label, row.anchorFallback or row.label,
            row.anchor, row.route, row.exactTarget)
        mw:RunTimers(1000)
        local control, dropdown = M.RuntimeControlCatalog.ResolveExactTarget(row.key, row.exactTarget)
        assert(ok and reached and control and dropdown and dropdown:GetValue() == "gamepad",
            "search did not open Bravo's Input mode")
    end
end
print("search_status_choices_smoke " .. flavor .. " " .. locale .. ": " .. count .. " cold choices and exact destinations")
