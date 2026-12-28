-- search_persist_smoke.lua <root> <client>
-- The search lives as long as the menu is open (owner 2026-12-18): a build keeps going in slices while the player
-- switches pages; opening a result keeps the typed words and the pick; a setting changed on another page shows its
-- new state when the list comes back; closing the menu clears the field.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true, locale = "enUS" })
local M, env, widgets = mw.M, mw.env, mw.world.widgets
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
local box, palette = M.nav.searchBox, nil
for _, item in ipairs(palettes) do if item.searchBox == box then palette = item end end
assert(palette, "no suggestion list under the header field")
local focused = false
function box:HasFocus() return focused end
function box:SetFocus() focused = true MenuWorld.FireScript(self, "OnEditFocusGained") end
function box:ClearFocus() focused = false MenuWorld.FireScript(self, "OnEditFocusLost") end
env.GetCurrentKeyBoardFocus = function() return focused and box or nil end
-- The build advances with the work done, so it spans many timer runs.
local clock, tick = 0, 0.05
env.debugprofilestop = function() clock = clock + tick return clock end
local function Drain()
    for _ = 1, 200000 do
        if #widgets.timers == 0 then return end
        widgets:RunTimers(1)
    end
    error("search did not settle")
end

-- 1. Typing starts the first build; switching pages part-way does not stop it.
local query = "player castbar"
box:SetFocus()
box:SetText(query)
MenuWorld.FireScript(box, "OnTextChanged", true)
for _ = 1, 30 do widgets:RunTimers(1) end
local state = M.Search._RenderContext.SEARCH_STATE
assert(not state.recordsReady, "the build finished before the page switch")
assert(M.SelectPage("opt_misc"))
Drain()
assert(state.recordsReady and M.searchResultsQuery == query and #M.searchResults > 0, "the build stopped at the page switch")
assert(box:GetText() == query, "the page switch cleared the field")

-- 2. The list shows a player switch; pick it and open it.
box:SetFocus()
Drain()
assert(palette:IsShown() and #palette.visibleResults > 0, "the list did not come back")
local pick
for i, rec in ipairs(palette.visibleResults) do
    if rec.key == "uf_player" and rec.kind == "toggle" and palette.rows[i]._msuf2SearchSwitch
        and palette.rows[i]._msuf2SearchSwitch:IsShown() then pick = i break end
end
assert(pick, "no player switch with its state among the matches")
palette.selectedIndex = pick
local wanted = palette.visibleResults[pick]
local before = palette.rows[pick]._msuf2SearchSwitch._current
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
assert(box:GetText() == query, "opening a result cleared the field")

-- 3. Change that setting through the editor's own write, on its page, then come back to the list.
local field = M.Search.StaticIndex.TargetField
local control = field(wanted, "controlId")
local row
for _, part in ipairs(M.EditorCatalog.Scope("Unit frames", "player")) do
    for _, group in ipairs(part.groups) do
        for _, r in ipairs(group.rows) do if r.control == control then row = r end end
    end
end
local access = assert(row and M.EditorSpecs.RowAccess(row, "player"), "no editor write for " .. tostring(control))
local state = M.Search._RenderContext.SEARCH_STATE
local serial, rank = state.dirtySerial, state.rank
access.set(not before)
M.RepaintPageAfterDataChange(M.activeKey, "test")
Drain()
-- A value-only write repaints the page; the index stays as built.
assert(state.dirtySerial == serial and state.recordsReady and state.rank == rank, "a value write dirtied the search index")
box:SetFocus()
Drain()
assert(palette:IsShown() and palette.query == query, "the list did not come back after the change")
local now = palette.visibleResults[palette.selectedIndex]
assert(now and field(now, "controlId") == control, "the pick did not come back")
assert(palette.rows[palette.selectedIndex]._msuf2SearchSwitch._current == not before, "the switch shows the old state")

-- 4. Closing the menu ends the search.
M.HideSlashMenuAndMinibar(M.frame)
Drain()
assert(box:GetText() == "", "closing the menu kept the search")
-- 5. The word index only collects the rows' texts, each once; a query reads the words it asks for.
local Rank = M.Search.Rank
local function Row(n) return { key = "bars", kind = "slider", label = "Bar " .. n .. " X offset",
    labelNorm = "bar " .. n .. " x offset", haystack = "bar " .. n .. " x offset", searchIdentity = "id:bars:bar" .. n .. "x" } end
local repeated = {}
for i = 1, 2001 do
    repeated[i] = Row(i)
    repeated[i].hintNorm = "shared place"
end
local wordSlices, settingSlices = 0, 0
local function Build(rows)
    local index = Rank.New(rows or repeated)
    while not Rank.Advance(index, function() return true end) do
        if index.at then wordSlices = wordSlices + 1
        elseif index.index == 1 then settingSlices = settingSlices + 1 end
    end
    return index
end
local long = Build()
local shippedWords = M.SearchData.SETTING_WORDS
local lists = select(2, (shippedWords .. M.SearchData.LOCALE_SETTING_WORDS):gsub("|", ""))
local settingIds = select(2, (M.SearchData.SETTING_IDS .. M.SearchData.LOCALE_SETTING_IDS):gsub("[^,\n]+", ""))
assert(wordSlices > 1, "the vocabulary was read in one step")
assert(settingSlices >= settingIds / 64 - 1, "the setting ids were read in long steps")
assert(#long.textRows == 2002 + lists, "a text shared by several fields or rows was collected more than once")
assert(not next(long.wordTexts) and not next(long.cache), "the build already read words nobody asked for")
assert(#Rank.Search(long, "bar", 5) == 5 and long.wordTexts.bar and not long.wordTexts["2001"], "a query read more than its words")
local bars = Rank.Search(long, "bar", 3000)
for i = 1, #repeated do assert(bars[i] == repeated[i], "a common word lost or moved row " .. i) end
assert(#Rank.Search(long, "place", 3000) == #repeated, "a query lost rows of a shared text")
-- A query cut off by its time goes on where it stopped and finds the same rows with the same scores.
local function CutOff(rows, words)
    local whole, scores = Rank.Search(Build(rows), words, 20), {}
    for i, rec in ipairs(whole) do scores[i] = rec.wordScore end
    local cut, calls, known, most, found = Build(rows), 0, 0, 0, nil
    repeat
        calls = calls + 1
        found = Rank.Search(cut, words, 20, env.debugprofilestop())
        assert(calls < 1000, "a cut-off query never finishes")
        local read = 0
        for _ in pairs(cut.labels) do read = read + 1 end
        known, most = read, math.max(most, read - known)
    until found
    assert(most <= 64, words .. " read " .. most .. " labels in one step")
    assert(#whole > 0 and calls > 2 and #found == #whole, words .. " was not cut off, or lost rows: " .. #found .. " of " .. #whole)
    for i, rec in ipairs(whole) do assert(found[i] == rec and rec.wordScore == scores[i], "a cut-off " .. words .. " ranks row " .. i .. " differently") end
end
CutOff(repeated, "bar 77 offset place")
-- A synonym of two words ("skada": damage meter) survives the cut too.
CutOff({
    { key = "a", kind = "slider", label = "Damage meter font", labelNorm = "damage meter font" },
    { key = "a", kind = "slider", label = "Damage text", labelNorm = "damage text" },
}, "skada")
-- "on" asks for a switch; a label that merely contains the word gains nothing from it.
local switches = {
    { key = "a", kind = "slider", label = "Tracker", labelNorm = "tracker" },
    { key = "a", kind = "slider", label = "Show on tracker", labelNorm = "show on tracker" },
}
local plain = Rank.New(switches)
assert(Rank.Advance(plain))
local base = Rank.Search(plain, "tracker", 5)[1].wordScore
local found = Rank.Search(plain, "tracker on", 5)
assert(found[1] == switches[1] and found[1].wordScore == base, "the switch word \"on\" counted as part of a label")
-- Abbreviations can find several words in reverse lexical order. Rank ties follow scope and row order.
local abbreviations = {
    { key = "late", label = "Zyxqvv", labelNorm = "zyxqvv", searchIdentity = "one" },
    { key = "early", label = "Zypqvv", labelNorm = "zypqvv", searchIdentity = "two" },
    { key = "late", label = "Zaaqvv", labelNorm = "zaaqvv", searchIdentity = "three" },
}
local short = Rank.New(abbreviations, { early = 1, late = 2 })
assert(Rank.Advance(short))
found = Rank.Search(short, "zqv")
assert(#found == 3 and found[1] == abbreviations[2] and found[2] == abbreviations[1] and found[3] == abbreviations[3],
    "abbreviation changed tie order")
-- 6. "third container" finds Container 3: a synonym may be a bare number.
local containers = {}
for i = 1, 5 do
    containers[i] = { key = "uf_player", kind = "dropdown", label = "Container " .. i, labelNorm = "container " .. i, exactTarget = {} }
end
local numbered = Rank.New(containers)
while not Rank.Advance(numbered) do end
for i, word in ipairs({ "first", "second", "third", "fourth", "fifth" }) do
    local found = Rank.Search(numbered, word .. " container", 5)
    assert(found.covered and found[1] == containers[i], word .. " container did not find " .. containers[i].label)
end
-- 7. A word written for a whole area leaves the rows that carry it themselves in front, with the same score.
local placed, shippedIds, shippedDistinct = {}, M.SearchData.SETTING_IDS, M.SearchData.SETTING_DISTINCT
for i = 1, 40 do
    placed[i] = { key = "uf_player", kind = "slider", label = "Slot " .. i, labelNorm = "slot " .. i,
        exactTarget = { controlId = "menu2.uf_player.slots.slot" .. i } }
end
local function Zephyr(ids, words)
    M.SearchData.SETTING_IDS, M.SearchData.SETTING_WORDS, M.SearchData.SETTING_DISTINCT = ids, words, nil
    local list = Rank.Search(Build(placed), "zephyr", 50)
    return #list, list[1], list[1].wordScore
end
local count, best, score = Zephyr("menu2.uf_*.slots.slot33", " zephyr |")
assert(count == 1 and best == placed[33], "a setting word did not find its row")
local all, first, same = Zephyr("menu2.uf_*.slots.slot33\nmenu2.uf_*.slots.*", " zephyr |\n zephyr |")
assert(all == 40 and first == best and same == score, "a word of the whole area changed the row that carries it")
M.SearchData.SETTING_IDS, M.SearchData.SETTING_WORDS, M.SearchData.SETTING_DISTINCT = shippedIds, shippedWords, shippedDistinct
-- 8. A closed menu keeps no word index, finished or not.
local api = M.Search._CoreAPI
assert(state.rank == nil, "closed menu retained the word index")
tick = 1 -- small slices, to stop inside each step
for _, phase in ipairs({ "rows", "words" }) do
    assert(M.Open("home") ~= false)
    api.GetSearchRecords()
    for _ = 1, 20000 do
        if state.rank and (state.rank.at ~= nil) == (phase == "words") then break end
        widgets:RunTimers(1)
    end
    assert(state.rank and not state.rank.ready and (state.rank.at ~= nil) == (phase == "words"),
        "missed interrupted build at " .. phase)
    M.HideSlashMenuAndMinibar(M.frame)
    Drain()
    assert(state.rank == nil, "closed menu retained an unfinished word index at " .. phase)
end
tick = 0.05
assert(M.Open("home") ~= false)
api.OpenSearchResults(query)
Drain()
assert(state.rank.ready and #M.searchResults > 0, "search did not recover after an interrupted build")
print("search_persist_smoke " .. flavor .. ": build survives a page switch, search and pick survive opening, new state shown, "
    .. "cut-off queries go on, ordinals find their number, interrupted searches release and recover")
