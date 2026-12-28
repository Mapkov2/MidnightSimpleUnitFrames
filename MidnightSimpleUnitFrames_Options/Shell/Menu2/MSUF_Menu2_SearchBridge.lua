--- Menu2 search bridge.
---
--- The search implementation loads after the window shell, so shell code must
--- call it through late-bound wrappers. Keeping those wrappers here prevents
--- the window builder from owning search module internals.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local Bridge = M.SearchBridge or {}
M.SearchBridge = Bridge
local function SearchAPI()
    return M.Search
end
local function SearchCall(name, ...)
    local api = SearchAPI()
    local fn = api and api[name]
    if type(fn) == "function" then return true, fn(...) end
end
function Bridge.UpdateSearchPlaceholder(searchBox)
    local called = SearchCall("UpdateSearchPlaceholder", searchBox)
    if called then return end
    if searchBox and searchBox._msuf2SearchPlaceholder
        and searchBox._msuf2SearchPlaceholder.SetText then searchBox._msuf2SearchPlaceholder:SetText(M.Tr("Search or ask a question")) end
end
function Bridge.MarkSearchIndexDirty()
    SearchCall("MarkIndexDirty")
end
function Bridge.CancelSearchBackgroundIndex(keepBuild)
    SearchCall("CancelBackgroundIndex", keepBuild)
end
function Bridge.RefreshSearchResultsPage()
    SearchCall("RefreshResultsPage")
end
function Bridge.ScheduleSearchInputQuery(searchBox, query, openPage, onComplete, submitted)
    SearchCall("ScheduleInputQuery", searchBox, query, openPage, onComplete, submitted)
end
function Bridge.RunSearchInputQuery(query, openPage)
    SearchCall("RunInputQuery", query, openPage)
end
function Bridge.OpenSearchResults(query)
    return SearchCall("OpenResults", query)
end
function Bridge.WarmSearchIndex()
    SearchCall("WarmIndex")
end
function Bridge.RunSearchQuery(query)
    query = tostring(query or "")
    local searchBox = M.nav and M.nav.searchBox
    if searchBox and type(searchBox.SetText) == "function" then
        searchBox._msuf2SearchInternal = true
        searchBox:SetText(query)
        searchBox._msuf2SearchInternal = nil
        if type(searchBox.ClearFocus) == "function" then searchBox:ClearFocus() end
    end
    local called, result = SearchCall("OpenResults", query)
    if not called then return false, "Menu search is not available in this build." end
    if result == false then return false, "Menu search could not open that query." end
    return true, query
end
local function ExactRouteQuery(query, fallback, descriptor)
    if type(descriptor) ~= "table" then return query, false end
    -- controlPath is the stable selector-bearing identity (for example,
    -- .../lane/debuff/filters/...). `states` records which finite schema
    -- capture exposed the row, while the path supplies the concrete route.
    -- Do not mix legacy setting keys into this route: a historical key can say
    -- "blacklist" while the current control actually lives under Filters.
    local controlPath = tostring(descriptor.controlPath or "")
    if controlPath ~= "" then
        local workspace, lane, tool = controlPath:match("^auras/([^/]+)/lane/([^/]+)/([^/]+)")
        if (workspace == "unit-workspace" or workspace == "group-workspace") and lane ~= "" then
            -- The page key already identifies Unit vs Group. Omitting the
            -- workspace token is intentional: "group-workspace" would be read
            -- as Party scope and silently move a Raid user to Party.
            local selectorRoute = { "auras", "lane", lane }
            -- A lane's tool selector exists independently of the selected tool;
            -- all other rows name the concrete tool in the next path segment.
            if tool ~= "tool-selector" then selectorRoute[#selectorRoute + 1] = tool end
            selectorRoute[#selectorRoute + 1] = tostring(descriptor.states or "")
            return table.concat(selectorRoute, " "), true
        end
        return table.concat({ controlPath, tostring(descriptor.label or ""),
            tostring(descriptor.states or "") }, " "), true
    end
    return table.concat({
        tostring(query or ""), tostring(fallback or ""), tostring(descriptor.label or ""),
        tostring(descriptor.help or ""), tostring(descriptor.states or ""),
    }, " "), false
end

-- The route an exact target opens with, not yet applied: OpenSearchTarget
-- applies it once, right before it selects the page.
function Bridge.RouteForExactTarget(pageKey, query, fallback, exactTarget)
    local routeQuery, pathOwned = ExactRouteQuery(query, fallback, exactTarget)
    local called, route = SearchCall("RouteForTarget", pageKey, routeQuery, pathOwned and "" or fallback)
    return called and route or nil
end
function Bridge.OpenSearchTarget(pageKey, query, fallback, preferredAnchor, route, exactTarget)
    if route == nil and type(exactTarget) == "table" then
        local routeQuery, pathOwned = ExactRouteQuery(query, fallback, exactTarget)
        local called, exactRoute = SearchCall("RouteForTarget", pageKey, routeQuery,
            pathOwned and "" or fallback)
        if called then route = exactRoute end
    end
    return SearchCall("OpenTarget", pageKey, query, fallback, preferredAnchor, route, exactTarget)
end
function Bridge.BumpSearchInputSerial()
    SearchCall("BumpInputSerial")
end
--- After a hit opened: the field shows its hint again, without the typing path, and the search ends. It stays in the recent list.
function Bridge.EmptySearchField()
    local searchBox = M.nav and M.nav.searchBox
    if not searchBox then return end
    searchBox._msuf2SearchInternal = true
    searchBox:SetText("")
    searchBox._msuf2SearchInternal = nil
    if searchBox._msuf2SyncClearButton then searchBox._msuf2SyncClearButton() end
    Bridge.UpdateSearchPlaceholder(searchBox)
    Bridge.RunSearchInputQuery("", false)
end

-- Session search history: the searches a reader finished (opened a result,
-- pressed Enter, asked for every result or left the field with matches on
-- screen), newest first. It lives in memory only, so a reload starts empty,
-- and it is independent of the index caches that menu close and data changes
-- clear. The search field accepts 60 letters.
local SEARCH_HISTORY_LIMIT = 5
local SEARCH_HISTORY_MAX_LETTERS = 120
local searchHistory = {}

local function HistoryKey(query)
    return (query:lower():gsub("%s+", " "))
end

-- "Where > Label" of a search result, as both result lists show its place.
local function OpenedName(rec)
    if type(rec) ~= "table" then return nil end
    local TrimText = M.TrimText
    local format = M.Search and M.Search.FormatBreadcrumb
    local crumb = TrimText(format and format(rec) or rec.hint)
    if crumb == "" then crumb = TrimText(rec.group) end
    local label = TrimText(rec.label or rec.title)
    if crumb ~= "" and label ~= "" then return crumb .. " > " .. label end
    return crumb ~= "" and crumb or label
end

--- Records a finished search. `rec` is the result it opened, if any; a later
--- record of the same search without one keeps the earlier result's name.
function Bridge.RememberSearchQuery(query, rec)
    query = M.TrimText(query)
    local opened = OpenedName(rec)
    -- UTF-8 continuation bytes do not start a letter.
    local letters = #(query:gsub("[\128-\191]", ""))
    if letters < 2 or letters > SEARCH_HISTORY_MAX_LETTERS then return false end
    local key = HistoryKey(query)
    local entry
    for i = 1, #searchHistory do
        if searchHistory[i].key == key then
            entry = table.remove(searchHistory, i)
            break
        end
    end
    entry = entry or { key = key }
    entry.query = query
    if opened and opened ~= "" then entry.opened = opened end
    table.insert(searchHistory, 1, entry)
    searchHistory[SEARCH_HISTORY_LIMIT + 1] = nil
    return true
end

--- Returns the recorded searches, newest first. Callers read the entries
--- ({ query, opened }) and must not change the list.
function Bridge.RecentSearchQueries()
    return searchHistory
end
function Bridge.ClearSearchRegistryPage(pageKey)
    SearchCall("ClearRegistryPage", pageKey)
end
function Bridge.CurrentMenuLocaleKey()
    if type(MSUF.GetEffectiveLocale) == "function" then
        local locale = MSUF.GetEffectiveLocale()
        if locale then return tostring(locale) end
    end
    if MSUF.LOCALE then return tostring(MSUF.LOCALE) end
    if type(GetLocale) == "function" then return tostring(GetLocale()) end
    return ""
end
