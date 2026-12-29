-- SearchPalette UX, full Search results pagination/FAQ wrapping, 8.0 FAQ paths & routing checks.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true, locale = "enUS" })
local M, api = mw.M, mw.M.Search._CoreAPI
assert(mw.core.FinalizeLocale() == "enUS")

local palettes, create = {}, M.CreateNavSearchPalette
M.CreateNavSearchPalette = function(...)
    local created = create(...)
    palettes[#palettes + 1] = created
    return created
end
M.BuildFirstLoadDashboardScene = function() return false end
assert(M.Open("home") ~= false)

local function DrainTimers()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search timers did not drain")
end

local function WaitForIndex()
    local rows
    for _ = 1, 1000 do
        rows = api.GetSearchRecords()
        if #rows > 0 and #mw.world.widgets.timers == 0 then return rows end
        mw:RunTimers(1000)
    end
    error("search records did not build")
end

DrainTimers()
MenuWorld.FireVisibilityScripts(M.frame)
local records = WaitForIndex()
assert(records and #records > 0, "search records did not build")

local box = assert(M.nav and M.nav.searchBox, "missing nav searchBox")
local palette
for _, item in ipairs(palettes) do
    if item.searchBox == box then palette = item break end
end
assert(palette, "missing nav searchPalette")

-- 1. Hide More button when there are 0 matches, show when >0 matches.
M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = "zzzznomatch999", "zzzznomatch999", {}, false
assert(palette:Refresh("zzzznomatch999", false))
assert(not palette.moreResults:IsShown(), "More button visible with 0 results")
WaitForIndex()

local castRows = api.SearchPages("castbar")
assert(#castRows > 0, "expected castbar matches")
M.searchQuery, M.searchResultsQuery, M.searchResults = "castbar", "castbar", castRows
assert(palette:Refresh("castbar", false))
assert(palette.moreResults:IsShown(), "More button hidden with positive results")

-- 2. Enter opens selected row even when rebuilt as a fresh table matching identity.
local openedCalls = {}
local origOpen = M.SearchBridge.OpenSearchTarget
M.SearchBridge.OpenSearchTarget = function(key, query, fallback, anchor, route, exactTarget)
    openedCalls[#openedCalls + 1] = { key = key, query = query, exactTarget = exactTarget }
    return true, true
end
local origSchedule = M.SearchBridge.ScheduleSearchInputQuery
M.SearchBridge.ScheduleSearchInputQuery = function(searchBox, query, openPage, onComplete)
    local clone = {}
    for k, v in pairs(castRows[1]) do clone[k] = v end
    setmetatable(clone, getmetatable(castRows[1]))
    M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = query, query, { clone }, false
    if onComplete then onComplete(query) end
end
palette.selectedIndex = 1
palette:Submit("castbar")
assert(#openedCalls == 1 and openedCalls[1].key == castRows[1].key, "Enter failed to open rebuilt matching row")
M.SearchBridge.ScheduleSearchInputQuery = origSchedule
M.SearchBridge.OpenSearchTarget = origOpen

-- 3. Clicking a noOpen record in SearchPalette opens full Search page instead of doing nothing.
local noOpenRec
for _, rec in ipairs(records) do
    if rec.noOpen then
        noOpenRec = rec
        break
    end
end
assert(noOpenRec, "expected a noOpen record")
assert(palette:OpenResult(noOpenRec, noOpenRec.label))
DrainTimers()
assert(M.activeKey == "search", "noOpen click in SearchPalette did not open Search page")

-- 4. Full Search results page: untruncated wrapped FAQ answer and >12 Show more results.
local longFaq
for _, rec in ipairs(records) do
    if rec.faq and type(rec.answer) == "string" and #rec.answer > 140 then
        longFaq = rec
        break
    end
end
assert(longFaq, "expected an FAQ answer > 140 chars")
local fullAnswer = M.Tr(longFaq.answer)
M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = longFaq.label, longFaq.label, { longFaq }, false
M.SelectPage("search")
DrainTimers()
M.Search._Render.ShowSearchPage()
local view = M.cache and M.cache.search and M.cache.search._msuf2SearchView
assert(view and view.rows[1] and view.rows[1].answer, "missing rendered FAQ row")
do
    local focus, highlight, focused, selected = box.SetFocus, box.HighlightText
    box.SetFocus = function() focused = true end
    box.HighlightText = function() selected = true end
    for _, child in ipairs({ view.header:GetChildren() }) do
        if child.GetText and child:GetText() == M.Tr("Search") then child:Click() end
    end
    box.SetFocus, box.HighlightText = focus, highlight
    assert(focused and selected, "Search header did not focus and select the navigation input")
end
assert(view.rows[1].answer:GetText() == fullAnswer, "FAQ answer was truncated on Search page")
assert(palette:Refresh(longFaq.label, false) and palette.rows[1], "FAQ missing from SearchPalette")
local palCrumb = palette.rows[1]._msuf2PaletteBreadcrumb:GetText() or ""
assert(#palCrumb > 15, "SearchPalette missing FAQ hint/snippet")

local many = api.SearchPages("health")
assert(#many > 12, "expected > 12 matches for 'health', got " .. #many)
M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = "health", "health", many, false
M.Search._Render.ShowSearchPage()
local first = view.rows[1]
assert(first.path and first.path:GetText() ~= "" and first.button:GetHeight() >= 42, "missing destination under the result name")
assert(not first.button:GetText():find(" > ", 1, true), "long path displaced the setting name")
assert(not first.answer:IsShown(), "previous answer remained on the first row")
assert(view.showMoreButton and view.showMoreButton:IsShown(), "missing Show more results button")
assert(view.rows[12] and view.rows[12].button:IsShown() and not (view.rows[13] and view.rows[13].button:IsShown()),
    "initial Search page did not stop at 12 rows")
MenuWorld.FireScript(view.showMoreButton, "OnClick")
assert(view.rows[13] and view.rows[13].button:IsShown(), "Show more results did not reveal row 13")

-- 5. Routing fixes & 8.0 breadcrumbs & FAQ catalog path hygiene.
local routeDiscord = M.SearchBridge.RouteForExactTarget("home", "discord", "discord")
assert(not (routeDiscord and routeDiscord.state and routeDiscord.state.dashboardRecoveryOpen),
    "discord erroneously routed to Recovery")
local routeSupportDiscord = M.SearchBridge.RouteForExactTarget("home", "support discord", "support discord")
assert(not (routeSupportDiscord and routeSupportDiscord.state and routeSupportDiscord.state.dashboardRecoveryOpen),
    "support discord erroneously routed to Recovery")
local routeTotem = M.SearchBridge.RouteForExactTarget("gameplay", "totem", "totem")
assert(routeTotem and routeTotem.accordion and routeTotem.accordion["gameplay:gameplay_class_specific"] == true,
    "totem did not route to gameplay_class_specific")

assert(M.Search.FormatBreadcrumb({ key = "opt_bars" }) == M.Tr("Frames") .. " > " .. M.Tr("Unit Frames") .. " > " .. M.Tr("All frames"))
assert(M.Search.FormatBreadcrumb({ key = "uf_target" })
    == M.Tr("Frames") .. " > " .. M.Tr("Unit Frames") .. " > " .. M.Tr("Target"))
assert(M.Search.FormatBreadcrumb({ key = "opt_fonts" }) == M.Tr("Style") .. " > " .. M.Tr("Global Font"))
assert(M.Search.FormatBreadcrumb({ key = "gf_layout", exactTarget = { prepareKind = "groupScope", prepareValue = "party" } })
    == M.Tr("Frames") .. " > " .. M.Tr("Group Frames") .. " > " .. M.Tr("Party"))
-- The looks page and the detailed editor are both pages called All frames: their places read apart.
local allFramesCrumbs, allFramesPages = {}, 0
for _, rec in ipairs(api.SearchPages("all frames")) do
    if rec.kind == "page" and rec.label == M.Tr("All frames") then
        local crumb = M.Search.FormatBreadcrumb(rec)
        assert(not allFramesCrumbs[crumb], "two All frames pages read the same place: " .. crumb)
        allFramesCrumbs[crumb], allFramesPages = true, allFramesPages + 1
    end
end
assert(allFramesPages >= 2, "all frames lost a page result")

-- Same caption, different place: the path tells the player which one it is.
local function PathsOf(...)
    local seen = {}
    for _, key in ipairs({ ... }) do
        local crumb
        for _, rec in ipairs(records) do
            local target = rec.exactTarget
            if target and target.settingKey == key then crumb = M.Search.FormatBreadcrumb(rec) break end
        end
        assert(crumb, "no search row for " .. key)
        assert(not seen[crumb], key .. " reads the same place as " .. tostring(seen[crumb]) .. ": " .. crumb)
        seen[crumb] = key
    end
end
PathsOf("auras3.perUnit.target.layout.buffAnchor", "auras3.perUnit.target.layout.debuffAnchor")
PathsOf("gameplay.combatOffsetX", "gameplay.combatStateOffsetX", "gameplay.playerTotemsOffsetX")

local forbidden = {
    "Boss > Frame Basics", "Boss Layout", "Dashboard > MSUF Edit Mode",
    "Style > Fonts", "Frames > Cast Bars", "Frames > Party/Raid Frames",
    "Frames > Bars", "Frame Basics", "Frame Defaults", "6.x",
}
for _, rec in ipairs(records) do
    if rec.faq then
        local combined = tostring(rec.answer or "") .. " " .. tostring(rec.target or "")
        for _, bad in ipairs(forbidden) do
            assert(not combined:find(bad, 1, true), "stale 7.0 path '" .. bad .. "' in FAQ: " .. tostring(rec.label))
        end
    end
end

-- 6. Speed/UX upgrades: match highlight, More count, stale-while-revalidate, Suite badge, filter chips & Dashboard parity.
assert(M.Search.HighlightQuery("Castbar Width", "cast") == "|cff6fd6ffCast|rbar Width", "HighlightQuery failed basic match")
assert(M.Search.HighlightQuery("|cff00ff00Colored|r", "color") == "|cff00ff00Colored|r", "HighlightQuery touched escape sequence")
assert(M.Search.IsSuiteRecord({ key = "suite_minimap" }) and not M.Search.IsSuiteRecord({ key = "uf_player" }), "IsSuiteRecord mismatch")

M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = "castbar", "castbar", castRows, false
assert(palette:Refresh("castbar", false))
assert(palette.moreResults._msuf2Label:GetText() == M.Format("Show all %d matches", #castRows),
    "More button missing result count: " .. tostring(palette.moreResults._msuf2Label:GetText()))
local highlightedLabel = palette.rows[1]._msuf2PaletteLabel:GetText() or ""
assert(highlightedLabel:find("|cff6fd6ff", 1, true), "Palette label missing query highlight: " .. highlightedLabel)

-- Stale-while-revalidate keeps previous rows dimmed while refining a query.
M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = "castbars", "castbars", {}, true
assert(palette:Refresh("castbars", true))
assert(palette.staleMode and palette.rows[1]:IsShown() and palette.rows[1]:GetAlpha() < 0.8,
    "Stale-while-revalidate did not keep dimmed rows while pending")
assert(palette.busyIndicator:IsShown() and palette.status:IsShown(), "Stale-while-revalidate hid busy feedback")
M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = "castbar", "castbar", castRows, false
assert(palette:Refresh("castbar", false))
assert(not palette.staleMode and palette.rows[1]:GetAlpha() == 1, "Settled refresh did not restore full alpha")

-- Two companion controls can have the same title and section, but different tabs.
local savedPath = M.NavPath
M.NavPath = function() return "Combat > Nameplates" end
for _, scope in ipairs({ "Enemy", "Friendly" }) do
    local path = "Combat > Nameplates > " .. scope .. " > Name > Colors"
    assert(M.Search.FormatBreadcrumb({ key = "suite_nameplates", hint = path }) == path, "missing provider tab for " .. path)
end
M.NavPath = savedPath

-- Full Search page filter chips appear for multi-category matches and filter rows cleanly.
local mixed = {
    castRows[1],
    { key = "opt_castbar", kind = "page", label = "Castbar Page", title = "Castbar", group = "Frames", hint = "Frames > Castbar" },
    longFaq,
    { key = "suite_minimap", kind = "toggle", label = "Suite Castbar Toggle", title = "Minimap", group = "MSUF Suite", hint = "MSUF Suite > Minimap" },
}
M.searchQuery, M.searchResultsQuery, M.searchResults, M.searchResultsPending = "castbar", "castbar", mixed, false
M.Search._Render.ShowSearchPage()
assert(view.filterChips and view.filterChips[1]:IsShown() and view.filterChips[5]:IsShown(),
    "Full Search page did not render category filter chips")
MenuWorld.FireScript(view.filterChips[5], "OnClick")
assert(view.activeFilter == "suite" and view.rows[1].button:IsShown() and not view.rows[2].button:IsShown(),
    "Suite filter chip did not isolate Suite matches")
assert((view.rows[1].button._msuf2Label:GetText() or ""):find(M.Tr("Suite"), 1, true),
    "Suite result row missing Suite badge")

-- One search field (the header's): 120 max letters and one inline clear button.
assert(#palettes == 1, "more than one search field was built")
assert(box._msuf2ClearButton, "missing inline clear button on the header search field")
assert(box.maxLetters == 120 or (box.GetMaxLetters and box:GetMaxLetters() == 120),
    "header search field max letters not 120")

-- 7. 4-char transposition typos, vowel-drop fuzzy, multi-word compounds & natural intent targets.
local fnotRows = api.SearchPages("fnot")
assert(#fnotRows > 0, "4-char transposition 'fnot' returned no matches")
local fontSzieRows = api.SearchPages("font szie")
assert(#fontSzieRows > 0, "multi-word 4-char transposition 'font szie' returned no matches")
local cstbrRows = api.SearchPages("cstbr")
assert(#cstbrRows > 0, "vowel-drop typo 'cstbr' returned no matches")
local compoundRows = api.SearchPages("targetcastbarheight")
assert(#compoundRows > 0 and compoundRows[1].key == "uf_target",
    "3-part compound 'targetcastbarheight' missed Target Castbar height")
local petOffRows = api.SearchPages("turn off pet frame")
assert(#petOffRows > 0 and petOffRows[1].key == "uf_pet" and petOffRows[1].label == "Enable",
    "intent 'turn off pet frame' did not prioritize Pet Enable")
local minimapBtnRows = api.SearchPages("minimapbutton")
assert(#minimapBtnRows > 0 and minimapBtnRows[1].label == "Show MSUF minimap icon",
    "intent 'minimapbutton' did not prioritize Show MSUF minimap icon")

-- 8. A result opens its own Dashboard card and leaves the shared route as it was: the next "ui scale" result opens only Scaling.
do
    local function Cards(query, label)
        M.dashboardScalingOpen, M.dashboardRecoveryOpen = false, false
        local found
        for _, record in ipairs(api.SearchPages(query)) do
            if record.key == "home" and record.label == label and not found then found = record end
        end
        assert(found, "no Dashboard result " .. label)
        local field = M.Search.StaticIndex.TargetField
        M.SearchBridge.OpenSearchTarget("home", query, label, nil, nil, { controlId = field(found, "controlId"), settingKey = field(found, "settingKey"),
            sectionId = field(found, "sectionId"), prepareKind = field(found, "prepareKind"), prepareValue = field(found, "prepareValue") })
        DrainTimers()
        return M.dashboardScalingOpen == true, M.dashboardRecoveryOpen == true
    end
    local scaling, recovery = Cards("ui scale", "Global UI Scale")
    assert(scaling and not recovery, "a scale result does not open the Scaling card alone")
    scaling, recovery = Cards("ui scale reset", "Reset positions")
    assert(recovery, "Reset positions does not open Display and recovery")
    scaling, recovery = Cards("ui scale", "Global UI Scale")
    assert(scaling and not recovery, "an earlier result opens a second Dashboard card for good")
end

print("search_palette_ux_smoke " .. flavor .. ": palette, FAQ wrap, >12 Show More, filters, highlight, stale-refresh, typos, compounds, routing and 8.0 breadcrumbs passed")
