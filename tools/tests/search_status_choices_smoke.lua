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
for _, message in ipairs(failures) do print("FAIL: " .. message) end
assert(#failures == 0, #failures .. " status choice regressions")
print("search_status_choices_smoke " .. flavor .. " " .. locale .. ": " .. count .. " cold choices and exact destinations")
