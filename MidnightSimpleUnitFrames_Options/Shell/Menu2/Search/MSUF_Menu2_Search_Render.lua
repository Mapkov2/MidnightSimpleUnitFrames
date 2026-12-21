--- Search results page rendering. Cold-path UI only; indexing/query/routing stay in Search_IndexQuery.
--- Renders result rows and detail bodies from the prepared render context. Clicking a result
--- delegates to routing; this file should not mutate settings or rebuild the search index.
---
--- The page is built once per cached page entry and every query repaints it in
--- place. WoW never frees a frame, so rebuilding the page for each query left the
--- previous page's whole tree behind (about 170 frames and regions per query).
--- Result rows and example buttons come from pools that only grow to their
--- visible maximum, the way SearchPalette keeps its rows.
local _, MSUF = ...
MSUF = MSUF or (_G.MSUF_NS) or {}

local M = MSUF.MSUF2 or _G.MSUF2
if not M then return end

local Search = M.Search or {}
M.Search = Search

local C = Search._RenderContext
if type(C) ~= "table" then return end

M = C.M or M
local W = C.W
local T = C.T
local TrimText = C.TrimText
local SearchCombatLocked = C.SearchCombatLocked
local NormalizeSearchText = C.NormalizeSearchText
local MIN_SEARCH_QUERY_LEN = C.MIN_SEARCH_QUERY_LEN or 2
-- Characters of the normalized query (one Cyrillic or CJK character is one).
local QueryLength = C.QueryLength
local SearchPages = C.SearchPages
local SEARCH_STATE = C.SEARCH_STATE or {}
local SEARCH_VISIBLE_RESULTS = C.SEARCH_VISIBLE_RESULTS or 12
local CONTROL_KIND_LABEL = C.CONTROL_KIND_LABEL or {}
local FormatBreadcrumb = C.FormatBreadcrumb or Search.FormatBreadcrumb
local ShortLabel = C.ShortLabel
local OpenSearchTarget = C.OpenSearchTarget
local OpenSearchResults = C.OpenSearchResults
local ContentHeight = C.ContentHeight

if not (W and T and TrimText and SearchCombatLocked and NormalizeSearchText and SearchPages and ShortLabel and OpenSearchTarget and OpenSearchResults
    and ContentHeight) then return end

local HEADER_HEIGHT = 78
local EXAMPLES_HEIGHT = 206
local SECTION_GAP = 12
local RESULT_GAP = 12
local EXAMPLE_COLUMNS = 3
local EMPTY_SUBTITLE = "Search enabled features in your own words."
-- One table for the whole session: example buttons are pooled per example entry.
local DEFAULT_EXAMPLES = { { "Profiles", "profiles" }, { "Castbar", "castbar" }, { "Buffs", "buffs" } }
local FILTER_SPECS = {
    { key = "all", label = "All" },
    { key = "settings", label = "Settings" },
    { key = "pages", label = "Pages" },
    { key = "help", label = "Help" },
    { key = "suite", label = "Suite" },
}
-- Counts paints, so ShowSearchPage repaints only when selecting the page did not.
local paintCount = 0

local function ResultCategory(rec)
    if not rec then return "settings" end
    if Search.IsSuiteRecord and Search.IsSuiteRecord(rec) then return "suite" end
    if rec.faq or rec.kind == "faq" or rec.kind == "easteregg" then return "help" end
    if rec.kind == "page" then return "pages" end
    return "settings"
end

local function SearchResultHasDetail(rec)
    if not rec then return false end
    if rec.kind == "faq" or rec.kind == "easteregg" then return rec.answer ~= nil and rec.answer ~= "" end
    return rec.answer ~= nil and rec.answer ~= ""
end
local function MenuShown()
    return M.frame and M.frame.IsShown and M.frame:IsShown()
end
-- Pooled text carries the same search metadata a fresh W.Text would. English
-- source text is translated by the font string's own setter; composed or
-- formatted text is translated already and is shown as it is.
local function SetPooledText(fs, text, translated)
    fs._msuf2SearchText = text
    if translated then T.SetTranslatedText(fs, text) else fs:SetText(text) end
end
local function PlaceText(fs, x, y, width)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(width)
end
local function PooledText(owner, key, parent, color)
    local fs = owner[key]
    if not fs then
        fs = W.Text(parent, "", 0, 0, 100, color)
        owner[key] = fs
    end
    return fs
end
local function HideField(owner, key)
    local region = owner[key]
    if region then region:Hide() end
end

local function OpenResultRow(row)
    if M.searchResultsPending or not row.rec or row.query ~= M.searchResultsQuery or SearchCombatLocked() or not MenuShown() then return end
    M.SearchBridge.RememberSearchQuery(row.query, row.rec)
    if row.rec.editKey then return Search.StartEdit(row.rec.editKey) end
    if row.noOpen then
        if M.nav and M.nav.searchBox then M.nav.searchBox:ClearFocus() end
        return
    end
    local exact = row.rec and row.rec.exactTarget
    -- The field keeps the search while the menu is open; only the player or closing the menu clears it.
    OpenSearchTarget(row.pageKey, row.query, row.fallback, row.anchor, row.route, exact)
end
local function EnsureResultRow(view, index)
    local row = view.rows[index]
    if row then return row end
    local button = T.Button(view.results, "", 100, 46, { history = false, noSearch = true, fontRole = "body" })
    local path = T.Font(button, "GameFontDisableSmall", "", T.colors.dim, "control")
    local badge = T.Font(button, "GameFontDisableSmall", "", T.colors.accent, "control")
    path:SetJustifyH("LEFT")
    badge:SetJustifyH("RIGHT")
    path:SetWordWrap(false)
    badge:SetWordWrap(false)
    button._msuf2Label:SetWordWrap(false)
    badge:SetPoint("RIGHT", button, "RIGHT", -12, 0)
    row = { button = button, path = path, badge = badge }
    button:SetScript("OnClick", function() OpenResultRow(row) end)
    view.rows[index] = row
    return row
end

-- Keep the destination readable even when its parent path is long. Only
-- the path is shortened, and a switch occupies the same slot as the type.
local function PaintCaption(row, rec, query, width)
    local button = row.button
    local reserve = Search.PaintSwitch(button, rec, query, true)
    local suite = Search.IsSuiteRecord and Search.IsSuiteRecord(rec)
    local kind = CONTROL_KIND_LABEL[rec.kind or ""] or (rec.kind == "page" and "Page")
    local badge = suite and M.Tr("Suite") or kind and M.Tr(kind)
    if reserve == 0 and badge and width >= 340 then
        T.SetTranslatedText(row.badge, badge)
        row.badge:SetWidth(math.min(128, width * 0.24))
        row.badge:Show()
        reserve = row.badge:GetWidth() + 8
    else
        row.badge:Hide()
    end
    local space = math.max(60, width - reserve - 24)
    local path = rec.editKey and rec.hint or FormatBreadcrumb and FormatBreadcrumb(rec) or rec.hint or ""
    if suite and button._msuf2SearchSwitch and button._msuf2SearchSwitch:IsShown() then path = M.Tr("Suite") .. " > " .. path end
    local label = M.Tr(rec.label or "")
    local text = Search.HighlightQuery and Search.HighlightQuery(label, query) or label
    button._msuf2SearchText = text
    PlaceText(button._msuf2Label, 12, path ~= "" and -6 or -15, space)
    SetPooledText(button._msuf2Label, text, true)
    PlaceText(row.path, 12, -25, space)
    SetPooledText(row.path, C.ShortPath(path, math.max(24, math.floor(space / 7))), true)
end
local function RegisterResultRow(row, index)
    local noOpen = row.noOpen
    local label = M.Format(noOpen and "Select search result %s" or "Open search result %s", tostring(row.rec.label or index))
    if row.chromeLabel == label then return end
    row.chromeLabel = label
    M.RegisterMenuChromeControl(row.button, "search.result." .. tostring(index), label, "action", {
        historyMode = "none",
        help = noOpen and "Selects this informational search result."
            or "Opens this search result, including its exact options route and anchor.",
    })
end
local function PaintResultRow(view, index, rec, query, x, y, width)
    local row = EnsureResultRow(view, index)
    local button = row.button
    button:SetWidth(width)
    PaintCaption(row, rec, query, width)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", view.results, "TOPLEFT", x, y)
    button:Show()
    row.rec, row.query, row.pageKey = rec, query, rec.key
    row.fallback = rec.anchorFallback or rec.label or rec.title
    row.anchor, row.route, row.noOpen = rec.anchor, rec.route, rec.noOpen
    RegisterResultRow(row, index)
    if not SearchResultHasDetail(rec) then
        HideField(row, "answer")
        HideField(row, "target")
        return 52
    end
    local answer = PooledText(row, "answer", view.results, T.colors.dim)
    if answer.SetWordWrap then answer:SetWordWrap(true) end
    if answer.SetJustifyH then answer:SetJustifyH("LEFT") end
    PlaceText(answer, x + 12, y - 51, width - 24)
    SetPooledText(answer, M.Tr(rec.answer), true)
    answer:Show()
    local answerH = math.max(16, math.ceil((answer.GetStringHeight and answer:GetStringHeight()) or 0))
    if rec.target and rec.target ~= "" then
        local target = PooledText(row, "target", view.results, T.colors.muted)
        if target.SetWordWrap then target:SetWordWrap(true) end
        if target.SetJustifyH then target:SetJustifyH("LEFT") end
        PlaceText(target, x + 12, y - 55 - answerH, width - 24)
        SetPooledText(target, M.Tr(rec.target), true)
        target:Show()
        local targetH = math.max(14, math.ceil((target.GetStringHeight and target:GetStringHeight()) or 0))
        return 55 + answerH + targetH + 10
    end
    HideField(row, "target")
    return 51 + answerH + 10
end
local function HideResultRows(view, first)
    for i = first, #view.rows do
        local row = view.rows[i]
        row.button:Hide()
        if row.button._msuf2SearchSwitch then Search.PaintSwitch(row.button) end
        row.rec = nil
        HideField(row, "answer")
        HideField(row, "target")
    end
end

-- The status lines above the result rows, for every page state.
local function PaintStatus(view, query, queryReady, results, visible, width)
    local first, firstTranslated, second, secondY
    if query == "" then
        first = "Start typing to search available settings and help."
    elseif not queryReady then
        first, firstTranslated = M.Format("Type at least %d characters to search.", MIN_SEARCH_QUERY_LEN), true
    elseif M.searchResultsPending then
        first, firstTranslated = M.Format("Searching for \"%s\"…", query), true
    elseif #results == 0 then
        first = "No setting matches."
        second = SEARCH_STATE.indexing and "Still indexing menu pages…" or "Try fewer words or a different spelling."
        secondY = -70
    else
        first, firstTranslated = visible == 1 and M.Tr("Best match. Open it to see its setting or help.")
            or M.Format("Best %d matches. Open one to see its setting or help.", visible), true
        if SEARCH_STATE.indexing then second, secondY = "Indexing more menu pages in the background.", -62 end
    end
    local status = PooledText(view, "status", view.results, T.colors.muted)
    local pending = queryReady and M.searchResultsPending == true
    if not view.busyIndicator then
        view.busyIndicator = M.CreateSearchBusyIndicator(view.results)
        view.busyIndicator:SetPoint("TOPLEFT", view.results, "TOPLEFT", 14, -41)
    end
    view.busyIndicator:SetPending(pending)
    PlaceText(status, pending and 42 or 14, -44, width - (pending and 56 or 28))
    SetPooledText(status, first, firstTranslated)
    status:Show()
    if second then
        local detail = PooledText(view, "statusDetail", view.results, T.colors.dim)
        PlaceText(detail, 14, secondY, width - 28)
        SetPooledText(detail, second)
        detail:Show()
    else
        HideField(view, "statusDetail")
    end
    -- Rows exist only for a ready query with results.
    return not (query == "" or not queryReady or M.searchResultsPending or #results == 0)
end

local function PaintHeader(view, query)
    local subtitle = view.header.subtitle
    if not subtitle then return end
    local text, translated = EMPTY_SUBTITLE, false
    if query ~= "" then text, translated = M.Format("Results for \"%s\"", query), true end
    view.subtitleText = text
    SetPooledText(subtitle, text, translated)
    local help = subtitle._msuf2HelpTarget
    if help then help:SetShown(not subtitle.IsTruncated or subtitle:IsTruncated()) end
end

local function RunExampleQuery(searchQuery)
    local bridge = M.SearchBridge
    if bridge and type(bridge.RunSearchQuery) == "function" then
        bridge.RunSearchQuery(searchQuery)
    else
        if M.nav and M.nav.searchBox then
            M.nav.searchBox._msuf2SearchInternal = true
            M.nav.searchBox:SetText(searchQuery)
            M.nav.searchBox._msuf2SearchInternal = nil
            M.nav.searchBox:ClearFocus()
        end
        OpenSearchResults(searchQuery)
    end
end
local function CreateExampleButton(view, shortcut, slot, width)
    local searchQuery = shortcut[2]
    local button = T.Button(view.examples, shortcut[1], width, T.controlHeights.button)
    button:SetScript("OnClick", function() RunExampleQuery(searchQuery) end)
    local shortcutToken = tostring(shortcut[1] or slot):lower():gsub("[^%w_]+", "."):gsub("^%.*", ""):gsub("%.*$", "")
    M.RegisterMenuChromeControl(button, "search.shortcut." .. (shortcutToken ~= "" and shortcutToken or tostring(slot)),
        M.Format("Search for %s", M.Tr(shortcut[1] or searchQuery)), "action", {
            actionKey = "menu_search_query",
            actionFixedArgs = { query = searchQuery },
            historyMode = "none",
            help = "Runs this built-in MSUF support search.",
        })
    view.exampleButtons[shortcut] = button
    return button
end
local function GridButtonWidth(width)
    return math.floor((width - 56) / EXAMPLE_COLUMNS)
end
local function PlaceGridButton(button, section, slot, buttonW)
    local col = (slot - 1) % EXAMPLE_COLUMNS
    local row = math.floor((slot - 1) / EXAMPLE_COLUMNS)
    button:SetWidth(buttonW)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", section, "TOPLEFT", 16 + col * (buttonW + 16), -40 - row * 28)
    button:Show()
end
-- An example tied to a page shows only where search offers that page;
-- asking never builds the index before anything was typed.
local function PaintExamples(view, width)
    local examples = M.SearchData and M.SearchData.SEARCH_EXAMPLES or {}
    local locale = MSUF.GetEffectiveLocale and MSUF.GetEffectiveLocale() or MSUF.LOCALE or "enUS"
    local candidates = examples[locale] or examples.enUS or DEFAULT_EXAMPLES
    if view.exampleCandidates ~= candidates then
        for _, button in pairs(view.exampleButtons) do button:Hide() end
        view.exampleCandidates = candidates
    end
    local IsSearchPageAvailable = Search._CoreAPI.IsSearchPageAvailable
    local buttonW = GridButtonWidth(width)
    local shown = 0
    for _, shortcut in ipairs(candidates) do
        local button = view.exampleButtons[shortcut]
        if not shortcut[3] or IsSearchPageAvailable(shortcut[3]) then
            shown = shown + 1
            button = button or CreateExampleButton(view, shortcut, shown, buttonW)
            PlaceGridButton(button, view.examples, shown, buttonW)
        elseif button then
            button:Hide()
        end
    end
end

-- One pooled button per history slot; its search changes with the history.
local function RecentButton(view, slot, buttonW)
    local button = view.recentButtons[slot]
    if button then return button end
    button = T.Button(view.recent, "", buttonW, 22)
    button:SetScript("OnClick", function(self)
        local searchQuery = self._msuf2RecentQuery
        if not searchQuery then return end
        M.SearchBridge.RememberSearchQuery(searchQuery)
        RunExampleQuery(searchQuery)
    end)
    view.recentButtons[slot] = button
    return button
end
local function PaintRecentButton(button, slot, searchQuery)
    button._msuf2SearchText = searchQuery
    button._msuf2Label._msuf2SearchText = searchQuery
    -- A reader's own words are no translation key.
    T.SetTranslatedText(button._msuf2Label, ShortLabel(searchQuery, 34))
    if button._msuf2RecentQuery == searchQuery then return end
    button._msuf2RecentQuery = searchQuery
    M.RegisterMenuChromeControl(button, "search.recent." .. slot, M.Format("Search for %s", searchQuery), "action", {
        actionKey = "menu_search_query",
        actionFixedArgs = { query = searchQuery },
        historyMode = "none",
        help = "Runs this search again from this session's recent searches.",
    })
end
--- Lists this session's other recent searches below the results; returns the
--- y the next section starts at (unchanged while there is nothing to list).
local function PaintRecent(view, query, width, topY)
    local key = query:lower()
    local buttonW, shown = GridButtonWidth(width), 0
    for _, entry in ipairs(M.SearchBridge.RecentSearchQueries()) do
        if entry.query:lower() ~= key then
            shown = shown + 1
            local button = RecentButton(view, shown, buttonW)
            PaintRecentButton(button, shown, entry.query)
            PlaceGridButton(button, view.recent, shown, buttonW)
        end
    end
    for i = shown + 1, #view.recentButtons do
        view.recentButtons[i]._msuf2RecentQuery = nil
        view.recentButtons[i]:Hide()
    end
    if shown == 0 then
        view.recent:Hide()
        return topY
    end
    local height = math.ceil(shown / EXAMPLE_COLUMNS) * 28 + 48
    view.recent:SetHeight(height)
    view.recent:ClearAllPoints()
    view.recent:SetPoint("TOPLEFT", view.builder.parent, "TOPLEFT", view.builder.x, topY)
    view.recent:Show()
    return topY - height - SECTION_GAP
end

local function BuildSkeleton(view)
    local b = W.PageBuilder(view.ctx)
    view.builder = b
    view.header = b:Header("Smart search", EMPTY_SUBTITLE, HEADER_HEIGHT)
    local search = T.Button(view.header, "Search", 124, 24, { history = false, noSearch = true })
    search:SetPoint("TOPRIGHT", -12, -8)
    search:SetScript("OnClick", function()
        local box = M.nav and M.nav.searchBox
        if box then box:SetFocus() box:HighlightText() end
    end)
    view.resultsY = b.y
    view.results = b:Section("Best matches", 160)
    view.recent = b:Section("Recent searches", 76)
    view.examples = b:Section("Search examples", EXAMPLES_HEIGHT)
    view.rows, view.exampleButtons, view.recentButtons = {}, {}, {}
    local help = view.header.subtitle and view.header.subtitle._msuf2HelpTarget
    if help and M.AddTooltip then
        M.AddTooltip(help, "Smart search", function() return view.subtitleText end)
    end
end

local PaintSearchPage

local function HideFilterChips(view)
    for _, chip in ipairs(view.filterChips or {}) do chip:Hide() end
end

local function EnsureFilterChip(view, index, spec)
    view.filterChips = view.filterChips or {}
    local chip = view.filterChips[index]
    if chip then return chip end
    chip = T.Button(view.results, "", 76, 22, { tab = true, history = false, noSearch = true })
    chip:SetScript("OnClick", function()
        if view.activeFilter == spec.key then return end
        view.activeFilter = spec.key
        view.resultLimit = SEARCH_VISIBLE_RESULTS
        PaintSearchPage(view)
    end)
    view.filterChips[index] = chip
    return chip
end

local function PaintFilterBar(view, results, showRows, topY, width)
    if not showRows or #results == 0 then
        HideFilterChips(view)
        return results, 0
    end
    local counts = { all = #results, settings = 0, pages = 0, help = 0, suite = 0 }
    for i = 1, #results do
        local cat = ResultCategory(results[i])
        counts[cat] = counts[cat] + 1
    end
    local categories = 0
    for i = 2, #FILTER_SPECS do
        if counts[FILTER_SPECS[i].key] > 0 then categories = categories + 1 end
    end
    if categories < 2 then
        view.activeFilter = "all"
        HideFilterChips(view)
        return results, 0
    end
    local active = view.activeFilter or "all"
    if active ~= "all" and (counts[active] or 0) == 0 then
        active = "all"
        view.activeFilter = active
    end
    local x, y, maxRight = 14, topY, math.max(200, width - 14)
    local rowsUsed = 1
    for i = 1, #FILTER_SPECS do
        local spec = FILTER_SPECS[i]
        local count = counts[spec.key] or 0
        local chip = EnsureFilterChip(view, i, spec)
        if count > 0 then
            local caption = M.Tr(spec.label) .. " (" .. tostring(count) .. ")"
            T.SetTranslatedText(chip._msuf2Label, caption)
            local measured = chip._msuf2Label.GetStringWidth and chip._msuf2Label:GetStringWidth() or 0
            local chipW = math.max(66, math.min(148, math.ceil((measured > 0 and measured or (#caption * 7)) + 22)))
            if x > 14 and x + chipW > maxRight then
                x = 14
                y = y - 26
                rowsUsed = rowsUsed + 1
            end
            chip:SetWidth(chipW)
            chip:ClearAllPoints()
            chip:SetPoint("TOPLEFT", view.results, "TOPLEFT", x, y)
            if chip.SetActive then chip:SetActive(active == spec.key) end
            chip:Show()
            x = x + chipW + 6
        else
            chip:Hide()
        end
    end
    local filtered = results
    if active ~= "all" then
        filtered = {}
        for i = 1, #results do
            if ResultCategory(results[i]) == active then
                filtered[#filtered + 1] = results[i]
            end
        end
    end
    return filtered, rowsUsed * 26 + 4
end

local function PaintMoreControls(view, painted, results, visible, listBottomY, width)
    if painted <= 0 or #results <= SEARCH_VISIBLE_RESULTS then
        HideField(view, "more")
        if view.showMoreButton then view.showMoreButton:Hide() end
        return 0
    end
    local more = PooledText(view, "more", view.results, T.colors.dim)
    local hasMore = #results > visible
    if hasMore then
        if not view.showMoreButton then
            local btn = T.Button(view.results, "Show more results", 156, 22, { history = false, noSearch = true })
            btn:SetScript("OnClick", function()
                view.resultLimit = (view.resultLimit or SEARCH_VISIBLE_RESULTS) + SEARCH_VISIBLE_RESULTS
                PaintSearchPage(view)
            end)
            view.showMoreButton = btn
        end
        view.showMoreButton:ClearAllPoints()
        view.showMoreButton:SetPoint("TOPLEFT", view.results, "TOPLEFT", 14, listBottomY - 4)
        view.showMoreButton:Show()
        PlaceText(more, 180, listBottomY - 8, math.max(120, width - 194))
        SetPooledText(more, M.Format("Showing %d of %d matches.", visible, #results), true)
        more:Show()
        return 30
    end
    if view.showMoreButton then view.showMoreButton:Hide() end
    PlaceText(more, 14, listBottomY - 4, width - 28)
    SetPooledText(more, M.Format("Showing %d of %d matches.", visible, #results), true)
    more:Show()
    return 20
end

--- Paints the page for the current query. Builds the frame tree on the first
--- paint that may build (never in combat or while the menu is hidden); every
--- later paint re-texts, re-places, shows and hides the pooled regions only.
PaintSearchPage = function(view)
    -- Render can lazily refresh stale results when the query changed, but it still calls the
    -- search query layer instead of reconstructing index data here.
    if SearchCombatLocked() or not MenuShown() then return false end
    local width = view.ctx.width
    local query = TrimText(M.searchQuery or "")
    local queryReady = QueryLength(query) >= MIN_SEARCH_QUERY_LEN
    local results = M.searchResults or {}
    if M.searchResultsQuery ~= query and not M.searchResultsPending then
        results = SearchPages(query)
        M.searchResults = results
        M.searchResultsQuery = query
    end
    if view.limitQuery ~= query then
        view.limitQuery = query
        view.resultLimit = SEARCH_VISIBLE_RESULTS
        view.activeFilter = "all"
    end
    if not view.header then BuildSkeleton(view) end
    paintCount = paintCount + 1
    PaintHeader(view, query)
    local baseTopY = SEARCH_STATE.indexing and -88 or -70
    local showRows = not (query == "" or not queryReady or M.searchResultsPending or #results == 0)
    local activeResults, filterH = PaintFilterBar(view, results, showRows, baseTopY, width)
    local visible = math.min(#activeResults, math.max(SEARCH_VISIBLE_RESULTS, view.resultLimit or SEARCH_VISIBLE_RESULTS))
    local resultTopY = baseTopY - filterH
    local full = width - 28
    local half = math.floor((full - RESULT_GAP) / 2)
    local listBottomY, painted = resultTopY - 90, 0
    if PaintStatus(view, query, queryReady, activeResults, visible, width) then
        local y, i = resultTopY, 1
        while i <= visible do
            -- Answers span the page. Other rows can still share a line on a wide menu.
            local pair = half >= 405 and i < visible and not SearchResultHasDetail(activeResults[i])
                and not SearchResultHasDetail(activeResults[i + 1])
            local height = PaintResultRow(view, i, activeResults[i], query, 14, y, pair and half or full)
            if pair then
                i = i + 1
                PaintResultRow(view, i, activeResults[i], query, 14 + half + RESULT_GAP, y, half)
            end
            y, i = y - height, i + 1
        end
        listBottomY, painted = y, visible
    end
    HideResultRows(view, painted + 1)
    local moreH = PaintMoreControls(view, painted, activeResults, visible, listBottomY, width)
    local sectionH = math.max(160, math.abs(listBottomY) + moreH + 12)
    view.results:SetHeight(sectionH)
    local examplesY = PaintRecent(view, query, width, view.resultsY - sectionH - SECTION_GAP)
    view.examples:ClearAllPoints()
    view.examples:SetPoint("TOPLEFT", view.builder.parent, "TOPLEFT", view.builder.x, examplesY)
    PaintExamples(view, width)
    local bottomY = examplesY - EXAMPLES_HEIGHT - SECTION_GAP
    view.ctx:SetContentHeight(math.max(ContentHeight(), math.abs(bottomY) + 42))
    return true
end

local function BuildSearchPage(ctx)
    local view = { ctx = ctx }
    if ctx.entry then ctx.entry._msuf2SearchView = view end
    -- Repaint when the page is shown again (history, reopening the menu) and
    -- when its entry is refreshed after a data change (undo, redo, reset).
    if ctx.wrapper and ctx.wrapper.HookScript then
        ctx.wrapper:HookScript("OnShow", function() PaintSearchPage(view) end)
    end
    M.AddRefresher(ctx, function() PaintSearchPage(view) end)
    PaintSearchPage(view)
end

local function ResetPageScroll()
    local scroll = M.scrollFrame
    if not scroll then return end
    if scroll.SetVerticalScroll then
        scroll:SetVerticalScroll(0)
    elseif scroll._msuf2RefreshScrollBar then
        scroll:_msuf2RefreshScrollBar()
    end
end
--- Shows the results page for the current query. Selecting the page builds it
--- once; when it was on screen already, the page repaints in place and the
--- reader lands at the top of the fresh result list.
local function ShowSearchPage()
    local wasActive = M.activeKey == "search"
    local before = paintCount
    if M.SelectPage("search") == false then return false end
    local entry = M.cache and M.cache.search
    local view = entry and entry._msuf2SearchView
    if view and paintCount == before then PaintSearchPage(view) end
    if wasActive then ResetPageScroll() end
    return true
end

Search._CoreAPI = Search._CoreAPI or {}
Search._CoreAPI.BuildSearchPage = BuildSearchPage
local function ReleaseResults()
    local variants = M._msuf2PageLayoutVariants.search or {}
    local function Release(entry)
        local view = entry and entry._msuf2SearchView
        if view and view.busyIndicator then
            view.busyIndicator:SetPending(false)
            view.status:Hide()
        end
        for _, row in ipairs(view and view.rows or {}) do
            row.rec, row.anchor, row.route = nil, nil, nil
            row.button:Hide()
            if row.button._msuf2SearchSwitch then Search.PaintSwitch(row.button) end
        end
        if view then HideFilterChips(view) end
    end
    Release(M.cache.search)
    for _, entry in pairs(variants) do Release(entry) end
end
Search._Render = {
    BuildSearchPage = BuildSearchPage,
    ShowSearchPage = ShowSearchPage,
    ReleaseResults = ReleaseResults,
}
