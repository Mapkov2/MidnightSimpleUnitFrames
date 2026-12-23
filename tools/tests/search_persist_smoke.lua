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
local clock = 0
env.debugprofilestop = function() clock = clock + 0.05 return clock end
local function Drain()
    for _ = 1, 200000 do
        if #widgets.timers == 0 then return end
        widgets:RunTimers(1)
    end
    error("search did not settle")
end

-- 1. Typing starts the first build; switching pages part-way does not stop it.
local query = "player castbar icon"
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
-- 5. A kept word index never serves look-alike rows that traded places (same lengths, same label ends).
local Rank = M.Search.Rank
local function Row(n) return { key = "bars", kind = "slider", label = "Bar " .. n .. " X offset",
    labelNorm = "bar " .. n .. " x offset", haystack = "bar " .. n .. " x offset", searchIdentity = "id:bars:bar" .. n .. "x" } end
local one, two = Row(1), Row(2)
-- A common word crosses two packing boundaries, followed by short lists.
local repeated = {}
for i = 1, 2001 do repeated[i] = Row(i) end
local long = Rank.New(repeated)
while not Rank.Advance(long, function() return true end) do end
assert(not next(long.cache), "the first build retained all decoded word lists")
assert(#Rank.Search(long, "bar", 5) == 5 and long.cache.bar and not long.cache["2001"],
    "a query should decode only the postings it reads")
assert(not long.bytes and #long.post.bar == 3 * #repeated and #long.post["2001"] == 3, "word buffer leaked across postings")
for i = 1, #repeated do
    local hi, lo, weight = long.post.bar:byte(3 * i - 2, 3 * i)
    assert(hi * 256 + lo == i and weight == Rank.FIELD_LABEL * 2, "wrong packed rank at " .. i)
end
local kept = Rank.New({ one, two })
assert(Rank.Advance(kept) and kept.ready, "word index of two rows did not build")
Rank.Detach(kept)
assert(Rank.Reattach(kept, { Row(1), Row(2) }), "the same rows did not reattach")
assert(not Rank.Reattach(kept, { Row(2), Row(1) }), "swapped look-alike rows reattached to the old word index")
-- Abbreviations can find several words in reverse lexical order. Rank ties follow scope and row order.
local abbreviations = {
    { key = "late", label = "Zyxqvv", labelNorm = "zyxqvv", searchIdentity = "one" },
    { key = "early", label = "Zypqvv", labelNorm = "zypqvv", searchIdentity = "two" },
    { key = "late", label = "Zaaqvv", labelNorm = "zaaqvv", searchIdentity = "three" },
}
local short = Rank.New(abbreviations, { early = 1, late = 2 })
assert(Rank.Advance(short))
for pass = 1, 2 do
    local found = Rank.Search(short, "zqv")
    assert(#found == 3 and found[1] == abbreviations[2] and found[2] == abbreviations[1] and found[3] == abbreviations[3],
        "abbreviation changed tie order, pass " .. pass)
    if pass == 1 then
        Rank.Detach(short)
        assert(Rank.Reattach(short, abbreviations))
    end
end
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
-- 7. Only a finished word index can be reused after closing the menu.
local api = M.Search._CoreAPI
assert(state.rank and state.rank.ready and not state.rank.records, "completed word index did not detach")
state.rank = nil -- start with a cold search
for _, phase in ipairs({ "rows", "pack" }) do
    assert(M.Open("home") ~= false)
    api.GetSearchRecords()
    for _ = 1, 20000 do
        if state.rank and (state.rank.bytes ~= nil) == (phase == "pack") then break end
        widgets:RunTimers(1)
    end
    assert(state.rank and not state.rank.ready and (state.rank.bytes ~= nil) == (phase == "pack"),
        "missed interrupted build at " .. phase)
    M.HideSlashMenuAndMinibar(M.frame)
    Drain()
    assert(state.rank == nil, "closed menu retained an unfinished word index at " .. phase)
end
assert(M.Open("home") ~= false)
api.OpenSearchResults(query)
Drain()
assert(state.rank.ready and #M.searchResults > 0, "search did not recover after an interrupted build")
print("search_persist_smoke " .. flavor .. ": build survives a page switch, search and pick survive opening, new state shown, "
    .. "swapped rows rebuild, ordinals find their number, interrupted searches release and recover")
