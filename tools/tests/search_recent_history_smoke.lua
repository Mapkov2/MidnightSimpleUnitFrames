-- Real navigation search: equal-score ties follow the unit frames' menu order,
-- and the session keeps the reader's recent searches across menu reopen and
-- index invalidation, offered in the empty field and on the results page.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true, locale = locale })
local M = mw.M
assert(mw.core.FinalizeLocale() == locale)
local failures, checked = {}, 0
local function Check(ok, message)
    checked = checked + 1
    if not ok then failures[#failures + 1] = message end
end
local palettes, create = {}, M.CreateNavSearchPalette
M.CreateNavSearchPalette = function(...)
    local palette = create(...)
    palettes[#palettes + 1] = palette
    return palette
end
M.BuildFirstLoadDashboardScene = function() return false end
assert(M.Open("home") ~= false)
mw:RunTimers()
MenuWorld.FireVisibilityScripts(M.frame)
local box = M.nav.searchBox
local palette
for _, item in ipairs(palettes) do if item.searchBox == box then palette = item end end
assert(palette, "navigation suggestions were not created")

-- The client fires OnTextChanged for every SetText and the focus scripts on a
-- focus change; the shared stubs do neither.
local focused, setText = false, box.SetText
function box:SetText(text)
    setText(self, text)
    MenuWorld.FireScript(self, "OnTextChanged", false)
end
function box:HasFocus() return focused end
function box:SetFocus()
    if focused then return end
    focused = true
    MenuWorld.FireScript(self, "OnEditFocusGained")
end
function box:ClearFocus()
    if not focused then return end
    focused = false
    MenuWorld.FireScript(self, "OnEditFocusLost")
end
local function Drain()
    for _ = 1, 200 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end
local function Type(text)
    box:SetFocus()
    box:SetText(text)
    Drain()
end
local function Recent()
    local list = {}
    for i, entry in ipairs(M.SearchBridge.RecentSearchQueries()) do list[i] = entry.query end
    return list
end
local function Same(list, expected) return table.concat(list, "|") == table.concat(expected, "|") end
local function Rank(results, key, limit)
    for i = 1, math.min(limit, #results) do
        if results[i].key == key then return i end
    end
end

-- Ties: "Level Text" exists on every unit frame with one score. The six
-- suggestion slots must lead with Player and Target in every language.
local levelText = M.Tr("Level Text")
Type(levelText)
local results = M.searchResults
Check(#results >= 6 and results[1].score == results[6].score, "fixture lost its equal-score tie")
local player, target = Rank(results, "uf_player", 6), Rank(results, "uf_target", 6)
Check(player == 1, "player level text is not the first suggestion: " .. tostring(player))
Check(target == 2, "target level text is not the second suggestion: " .. tostring(target))
Check(palette:IsShown() and palette.visibleResults[2] and palette.visibleResults[2].key == "uf_target",
    "the suggestion list does not offer target level text")
for i = 2, #results do
    if results[i].score == results[i - 1].score and results[i].key == "uf_boss" then
        Check(Rank(results, "uf_focus", #results) < i, "boss level text outranks focus at the same score")
        break
    end
end

-- History: nothing is offered before the first finished search.
box:SetText("")
box:ClearFocus()
Check(#Recent() == 0, "a search counted before it finished")
box:SetFocus()
Check(not palette:IsShown(), "an empty history opened the suggestions")
box:ClearFocus()

-- Leaving the field with matches on screen finishes the search.
Type(levelText)
box:ClearFocus()
Check(Same(Recent(), { levelText }), "leaving the field did not keep the search")
-- Enter opens the first suggestion and keeps its search and destination.
Type("castbar")
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
local first = M.SearchBridge.RecentSearchQueries()[1]
Check(first and first.query == "castbar" and (first.opened or "") ~= "", "Enter did not keep the opened search")
-- A suggestion click keeps its search.
Type("font")
local row = palette.rows[1]
MenuWorld.FireScript(row, "OnClick")
Drain()
-- The opened search ends with the field: the next results page must not show its matches.
Check(M.searchQuery == "" and #(M.searchResults or {}) == 0, "opening a suggestion left its search active")
Check(Same(Recent(), { "font", "castbar", levelText }), "the last three searches are not kept newest first")
-- Short and matchless input is no search.
Type("x")
box:ClearFocus()
Type("zzzxqvvzzz")
box:ClearFocus()
Check(#Recent() == 3, "short or matchless input entered the history")
-- The same search moves to the front once; the history holds five.
Type("CASTBAR")
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
Check(Same(Recent(), { "CASTBAR", "font", levelText }), "a repeated search was duplicated")
Check(M.SearchBridge.RecentSearchQueries()[1].opened ~= nil, "repeating a search lost its destination")
for _, query in ipairs({ "health", "power", "portrait" }) do
    M.SearchBridge.RememberSearchQuery(query)
end
Check(#Recent() == 5 and Recent()[1] == "portrait" and Recent()[5] == "font", "the history does not hold five searches")

-- The history outlives menu close, the search caches and index invalidation.
box:ClearFocus()
box:SetText("")
M.HideSlashMenuAndMinibar(M.frame)
Drain()
M.MenuRuntime:Quiesce("combat", "PLAYER_REGEN_DISABLED")
Drain()
M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
M.MenuRuntime:Resume("test")
M.Search.MarkIndexDirty()
assert(M.Open("home") ~= false)
Drain()
Check(#Recent() == 5 and Recent()[1] == "portrait", "menu close or cache release dropped the history")

-- An empty focused field lists the history; Enter types the selected search.
box:SetFocus()
Check(palette:IsShown() and palette.recentMode, "the empty field does not list recent searches")
Check(palette.heading:GetText() == M.Tr("Recent searches"), "recent heading missing")
Check(palette.rows[1]._msuf2PaletteLabel:GetText() == "portrait" and palette.rows[1]:IsShown(), "newest search not listed first")
Check(not palette.moreResults:IsShown(), "recent list shows the More button")
palette:MoveSelection(1)
MenuWorld.FireScript(box, "OnEnterPressed")
Check(box:GetText() == "power", "Enter did not use the selected recent search")
Drain()
Check(palette:IsShown() and not palette.recentMode and M.searchResultsQuery == "power" and #M.searchResults > 0,
    "a recent search did not show its suggestions")
Check(palette.heading:GetText() == M.Tr("Best matches"), "suggestion heading not restored")
-- Clearing the field brings the history back; a click types that search.
box:SetText("")
Check(palette:IsShown() and palette.recentMode, "clearing the field did not list recent searches")
MenuWorld.FireScript(palette.rows[4], "OnClick")
Check(box:GetText() == "CASTBAR" and focused, "clicking a recent search did not type it")
Drain()
box:ClearFocus()

-- The results page lists the other recent searches and runs one on click.
M.Search._CoreAPI.OpenSearchResults("font")
Drain()
local view = assert(M.cache.search._msuf2SearchView)
Check(view.recent:IsShown(), "results page does not list recent searches")
local listed = {}
for _, button in ipairs(view.recentButtons) do
    if button:IsShown() then listed[#listed + 1] = button._msuf2RecentQuery end
end
Check(#listed == 4 and not table.concat(listed, "|"):find("font", 1, true), "results page repeats the current search")
local _, examplesY = select(4, view.examples:GetPoint(1))
local _, recentY = select(4, view.recent:GetPoint(1))
Check(examplesY < recentY - view.recent:GetHeight(), "recent searches overlap the examples")
MenuWorld.FireScript(view.recentButtons[1], "OnClick")
Drain()
Check(M.searchResultsQuery == listed[1] and #M.searchResults > 0, "a recent search on the results page did not run")
Check(Recent()[1] == listed[1], "running a recent search did not move it to the front")

if #failures > 0 then
    error(table.concat(failures, "\n"))
end
print(("search recent history %s/%s: %d checks"):format(flavor, locale, checked))
