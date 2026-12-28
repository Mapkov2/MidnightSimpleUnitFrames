local root = assert(arg[1])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local faqBuilds = 0
local mw = MenuWorld.Open(root, arg[2] or "Mainline", { page = "home", beforeCore = MenuWorld.InstallNativeUnitInputs, beforeOptions = function(world)
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        if path:match("MSUF_Menu2_Search_Catalog.lua$") then
            local data = self.core.MSUF2.SearchData
            local build = data.BuildFAQ
            data.BuildFAQ = function(...)
                faqBuilds = faqBuilds + 1
                return build(...)
            end
        end
        return load(self, path, addon, ns)
    end
end })
local M, env = mw.M, mw.env
local api = M.Search._CoreAPI
assert(faqBuilds == 0, "Home eagerly built the FAQ catalog")
assert(next(M.SearchData.QUERY_ALIASES) == nil, "Home eagerly expanded search aliases")
local function Drain()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("menu timers did not drain")
end
local queries = { "castbar", "font", "player size", "target enable", "crosshair", "pet happiness", "threat", "buff", "aura blacklist", "changelog", "group size", "texture", "reminder", "GCD", "empower", "import profile", "scale", "health text", "portrait", "range alpha" }
local function Signature(rows)
    local out = {}
    for i, r in ipairs(rows) do
        local t = r.exactTarget or {}
        out[i] = table.concat({r.key, r.kind, r.label, r.hint or "", tostring(r.score), t.controlId or "", t.sectionId or "", t.prepareKind or "", t.prepareValue or ""}, "\031")
    end
    return table.concat(out, "\030")
end
local function WriteSignatures()
    local out = {}
    for i, q in ipairs(queries) do out[i] = q .. "\029" .. Signature(api.SearchPages(q)) end
    return table.concat(out, "\n")
end
if arg[3] == "--reference" then
    local h = assert(io.open(assert(arg[4]), "wb"))
    local at = os.clock()
    api.GetSearchRecords()
    Drain()
    print(string.format("cold full build %s: %.2f ms", arg[2], (os.clock()-at)*1000))
    h:write(WriteSignatures()); h:close(); return
end
local clock = 0
env.debugprofilestop = function()
    if arg[3] == "--real" then return os.clock()*1000 end
    clock = clock + 0.05
    return clock
end
M.SelectPage("search")
Drain()
assert(not M.Search.StaticIndex.IsDecoded(), "empty search opened a cold build")
assert(faqBuilds == 0 and next(M.SearchData.QUERY_ALIASES) == nil, "empty search built its catalogs")
M.SelectPage("home")
local at = clock
assert(#api.GetSearchRecords() == 0, "cold getter synchronously built records")
assert(clock-at < 4, "cold getter used the frame budget")
api.OpenSearchResults("castbar")
assert(M.searchResultsPending and #M.searchResults == 0, "cold open did not remain pending")
local slices, max = 0, 0
local wallMax = 0
while #mw.world.widgets.timers > 0 do
    at = clock
    local wall = os.clock()
    mw:RunTimers(1)
    wallMax = math.max(wallMax, (os.clock()-wall)*1000)
    max = math.max(max, clock-at)
    slices = slices + 1
    assert(slices < 10000, "build never finishes")
    local state = M.Search._RenderContext.SEARCH_STATE
    if state.indexQueue and state.indexQueue.phase > 8 and not state.recordsReady then
        assert(#api.GetSearchRecords() == 0, "getter exposed partially warm records")
    end
end
assert(not M.searchResultsPending and #M.searchResults > 0 and slices > 4, "cold entry point failed to finish in slices")
-- A search on screen waits: its slices take 8 ms of a frame and overrun by one small step at most.
assert(max > 4 and max < 9, "a waiting search did not build in 8 ms slices: " .. max)
if arg[3] == "--real" then assert(wallMax < 24, "real callback exceeded 24 ms: " .. wallMax) end
assert(faqBuilds == 1, "first search did not build the FAQ exactly once")
local faq = api.GetFAQRecords()
assert(#faq == 17 and api.GetFAQRecords() == faq, "FAQ catalog content/count or reuse changed")
local expected = Signature(M.searchResults)
assert(Signature(api.SearchPages("castbar")) == expected, "query result changes after ready")
if arg[4] then
    local h = assert(io.open(arg[4], "rb")); local reference = h:read("*a"); h:close()
    assert(WriteSignatures() == reference, "ranked results differ from baseline")
end
local function MaterializedTargets()
    local count = 0
    for _, rec in ipairs(M.Search.StaticIndex.GetRecords()) do
        if rawget(rec, "exactTarget") then count = count + 1 end
    end
    return count
end
local targetsBefore = MaterializedTargets()
api.SearchPages("2d portrait")
api.SearchPages("mana preview")
assert(MaterializedTargets() == targetsBefore, "exact-setting comparisons allocated target tables")
api.MarkSearchIndexDirty()
api.RunSearchInputQuery("font", true)
assert(M.searchResultsPending, "direct input bypassed slices")
api.ScheduleSearchInputQuery(nil, "crosshair", false)
Drain()
assert(M.searchQuery == "crosshair" and #M.searchResults > 0, "latest query lost")
api.MarkSearchIndexDirty()
api.GetSearchRecords()
local task = M.Search._RenderContext.SEARCH_STATE.sliceTask
assert(task and task.active, "no build task queued")
api.CancelSearchBackgroundIndex()
assert(not task.active, "cancelled pump remains runnable")
api.OpenSearchResults("castbar")
Drain()
-- However little fits into a slice, each one gets further: a search always ends, with the answer of an uncut one.
for _, query in ipairs({ "health", "player castbar", "castbr" }) do
    local job, turns, found = { index = 1, results = {}, fuzzy = {} }, 0, nil
    repeat
        found = api.SearchPages(query, job, -1)
        turns = turns + 1
        assert(turns < 5000, "small slices never finish " .. query)
    until found
    M.Search._RenderContext.SEARCH_STATE.recentQueries = nil
    assert(#found > 0 and Signature(found) == Signature(api.SearchPages(query)), "small slices changed the answer to " .. query)
    M.Search._RenderContext.SEARCH_STATE.recentQueries = nil
end
-- Provider changes during scoring restart the cursor and accumulated results.
local rows = { { pageKey = "home", label = "Castbar obsolete provider", kind = "toggle", keywords = { "castbar" } } }
M.RegisterSearchProvider("e3-test", function() return rows end)
api.OpenSearchResults("castbar")
local state = M.Search._RenderContext.SEARCH_STATE
for i = 1, 10000 do
    mw:RunTimers(1)
    if state.request and state.request.job and state.request.job.index > 1 then break end
end
assert(state.request and state.request.job and state.request.job.index > 1, "provider test never entered scoring")
rows = { { pageKey = "home", label = "Castbar current provider", kind = "toggle", keywords = { "castbar" } } }
M.InvalidateSearchProvider("e3-test")
Drain()
assert(Signature(M.searchResults) == Signature(api.SearchPages("castbar")), "scoring retained stale provider records")
M.RegisterSearchProvider("e3-test", nil)
api.OpenSearchResults("castbar")
Drain()
-- Compare the bounded palette to the original sorted scan, including the
-- six optional dropdown slots, pinned targets, score ties and support floors.
local function CheckSelection()
    local finalize
    for i = 1, 100 do
        local name, value = debug.getupvalue(api.SearchPages, i)
        if name == "CurateSearchResults" then finalize = value break end
        if not name then break end
    end
    assert(finalize, "palette finalizer not found")
    local function Check(rows, support)
        local ranked, top = {}, 0
        for i, row in ipairs(rows) do
            ranked[i] = row
            if not row.exactQueryHit then top = math.max(top, row.score) end
        end
        table.sort(ranked, function(a, b)
            if a.score ~= b.score then return a.score > b.score end
            if a.hint ~= b.hint then return a.hint < b.hint end
            return a.order < b.order
        end)
        local floor = math.max(40, top >= 600 and top * (support and .70 or .42) or top >= 300 and top * .30 or 0)
        local maxResults = M.Search._RenderContext.SEARCH_MAX_RESULTS or 24
        local expected = {}
        for _, r in ipairs(ranked) do
            if r.exactQueryHit or r.score >= floor or (r.queryClauseCount > 1 and r.missedClauses == 0 and r.kind == "toggle")
                or (#expected < 6 and r.choiceLabels) then
                expected[#expected + 1] = r
                if #expected == maxResults then break end
            end
        end
        local actual, job, turns = nil, {}, 0
        while not actual do
            actual = finalize(rows, support, "quartz", job, -1)
            turns = turns + 1
            assert(turns < 400, "palette finalizer did not advance")
        end
        assert(#actual == #expected)
        for i, r in ipairs(expected) do assert(actual[i] == r, "palette order changed at " .. i) end
        if #rows > 48 then assert(turns > 2, "large palette was not interrupted") end
    end
    for _, count in ipairs({ 3, 6, 24, 48, 49, 127, 1021 }) do
        local rows = {}
        for i = 1, count do
            -- Only two unconditional high scores. A tied group of lower-scored
            -- choices competes with fully matched controls for the first six.
            local choice = i % 5 == 0
            rows[i] = { order = i, hint = tostring(i % 4), label = "row " .. i,
                score = i <= 2 and 800 or i % 5 * 55 + 1, exactQueryHit = i == 1,
                kind = choice and "dropdown" or (i % 7 == 0 and "toggle" or "faq"),
                queryClauseCount = 2, matchedClauses = choice and 1 or 2, missedClauses = choice and 1 or 0,
                choiceLabels = choice and { "Quartz" } or nil }
        end
        Check(rows, false)
        Check(rows, true)
    end
end
CheckSelection()

-- A cooperative snapshot may yield before producing rows, or produce several
-- batches. A change visible only through contextChanged must restart a scored
-- query before its old snapshot reaches the palette.
local begins, polls, generation, observed = 0, 0, 1, 1
local function BeginProbe()
    begins = begins + 1
    local step, captured = 0, generation
    return function(due)
        assert(type(due) == "function")
        step = step + 1
        if step == 1 then return nil, false end
        local key = "cooperative." .. captured .. "." .. step
        return {{ pageKey = "opt_bars", label = "Quarzprobe " .. captured .. " " .. step,
            kind = "toggle", settingKey = key }}, step == 3
    end
end
local function PollProbe()
    polls = polls + 1
    if generation ~= observed then observed = generation return true end
end
M.RegisterSearchProvider("slice-probe", function() error("cooperative provider collected synchronously") end, PollProbe, BeginProbe)
api.OpenSearchResults("quarzprobe")
for i = 1, 10000 do
    mw:RunTimers(1)
    if state.request and state.request.job and state.request.job.index > 1 then break end
end
assert(state.request and state.request.job and state.request.job.index > 1, "probe did not enter scoring")
generation = 2
Drain()
local function CheckBatch(rows, expected)
    local found = {}
    for _, row in ipairs(rows) do
        local key = row.exactTarget and row.exactTarget.settingKey
        if key and key:find("^cooperative%.") then found[key] = true end
    end
    assert(found["cooperative." .. expected .. ".2"] and found["cooperative." .. expected .. ".3"])
    for key in pairs(found) do assert(key:find("cooperative." .. expected .. ".", 1, true) == 1, "stale batch published") end
end
CheckBatch(M.searchResults, 2)
assert(begins == 2 and polls < 20, "provider polled repeatedly during scoring: " .. polls)
generation = 3
assert(#api.SearchPages("quarzprobe") == 0, "cached direct search ignored a provider change")
Drain()
CheckBatch(api.SearchPages("quarzprobe"), 3)
M.RegisterSearchProvider("slice-probe", nil)

-- Every edit of a saved spell list reaches the next search. An unchanged list rebuilds nothing.
do
    local model, spells = mw.core.MSUF_Auras3.MenuModel, "34914 589 17 139 774"
    local function Rows()
        api.SearchPages(spells)
        Drain()
        local out = {}
        for _, rec in ipairs(api.GetSearchProviderCache().records) do
            local target, id = rec.exactTarget, rec.label:match("^Spell (%d+)$")
            if id and target and target.prepareValue then out[#out + 1] = rec.key .. " " .. target.prepareValue .. " " .. id end
        end
        table.sort(out)
        return table.concat(out, ", ")
    end
    local base = Rows()
    local function Expect(what, ...)
        local want = { ... }
        if base ~= "" then want[#want + 1] = base end
        table.sort(want)
        local got = Rows()
        assert(got == table.concat(want, ", "), what .. ", search lists: " .. got)
    end
    assert(model.AddBlacklistSpell("target", 589, "debuff"))
    assert(mw.env.MSUF_DB.auras3.perUnit.target.blacklist.buffs == nil, "the debuff list must not need a buff list")
    Expect("a debuff was hidden on the target", "uf_target debuff 589")
    local cache, serial = api.GetSearchProviderCache(), state.dirtySerial
    api.SearchPages("castbar")
    api.SearchPages("589")
    assert(api.GetSearchProviderCache() == cache and state.dirtySerial == serial, "a search without an edit rebuilt the rows")
    assert(model.RemoveBlacklistSpell("target", 589, "debuff"))
    Expect("the debuff was removed again")
    assert(model.AddBlacklistSpell("target", 589, "debuff") and model.AddBlacklistSpell("target", 17, "buff"))
    Expect("both lists hold a spell", "uf_target debuff 589", "uf_target buff 17")
    assert(model.RemoveBlacklistSpell("target", 589, "debuff") and model.AddBlacklistSpell("target", 34914, "debuff"))
    Expect("one debuff replaced another", "uf_target debuff 34914", "uf_target buff 17")
    assert(model.RemoveBlacklistSpell("target", 34914, "debuff") and model.AddBlacklistSpell("target", 34914, "buff"))
    Expect("a spell moved to the other list", "uf_target buff 34914", "uf_target buff 17")
    M.ClearHistory()
    M.RunWithHistory("Aura list", "test:aura-list", function()
        model.RemoveBlacklistSpell("target", 17, "buff")
        model.AddBlacklistSpell("target", 589, "buff")
    end)
    Expect("a list edit with history", "uf_target buff 34914", "uf_target buff 589")
    assert(M.Undo())
    Expect("the list edit was undone", "uf_target buff 34914", "uf_target buff 17")

    local party = mw.env.MSUF_DB.gf_party
    local lane, corner = party.auras.debuff, party.ciCustomTL
    local blacklist = lane.blacklist
    lane.blacklist, party.ciCustomTL = { spells = { ["589"] = true } }, { spells = "139" }
    Expect("group lists", "uf_target buff 34914", "uf_target buff 17", "gf_auras party:debuff 589",
        "gf_indicators party:Corner indicators:TL 139")
    lane.blacklist.spells["589"], lane.blacklist.spells["17"], party.ciCustomTL.spells = nil, true, "774"
    Expect("swapped group spells", "uf_target buff 34914", "uf_target buff 17", "gf_auras party:debuff 17",
        "gf_indicators party:Corner indicators:TL 774")
    lane.blacklist, party.ciCustomTL = blacklist, corner
    party.ciCustomC = { spells = "139" }
    Expect("the center corner slot", "uf_target buff 34914", "uf_target buff 17", "gf_indicators party:Corner indicators:C 139")
    party.ciCustomC.spells = "774"
    Expect("another center spell", "uf_target buff 34914", "uf_target buff 17", "gf_indicators party:Corner indicators:C 774")
    party.ciCustomC = nil

    -- A list saved before buffs and debuffs were split counts for a lane only until that lane has its own.
    mw.env.MSUF_DB.auras3.perUnit.pet = { blacklist = { spells = { ["589"] = true } } }
    Expect("an old shared list", "uf_target buff 34914", "uf_target buff 17", "uf_pet buff 589", "uf_pet debuff 589")
    assert(model.RemoveBlacklistSpell("pet", 589, "buff"))
    Expect("removed from the buffs", "uf_target buff 34914", "uf_target buff 17", "uf_pet debuff 589")
    assert(model.RemoveBlacklistSpell("pet", 589, "debuff"))
    Expect("removed from both lanes", "uf_target buff 34914", "uf_target buff 17")

    local list1, list2 = "uf_target buff 34914", "uf_target buff 17"
    local dots = M.PageDescriptor("uf_boss") and "boss" or "target"
    assert(model.AddCustomContainerSpell("player", 1, 139, true) and model.AddCustomContainerSpell("player", 4, 774, true)
        and model.AddCustomContainerSpell(dots, 4, 589, true))
    Expect("own container spells", list1, list2, "uf_player Custom container 1 139", "uf_player Defensive Buffs 774",
        "uf_" .. dots .. " Dots on target 589")
    assert(model.RemoveCustomContainerSpell("player", 1, 139) and model.AddCustomContainerSpell("player", 1, 589, true))
    Expect("a container spell replaced another", list1, list2, "uf_player Custom container 1 589", "uf_player Defensive Buffs 774",
        "uf_" .. dots .. " Dots on target 589")
    assert(model.RemoveCustomContainerSpell("player", 1, 589) and model.RemoveCustomContainerSpell("player", 4, 774)
        and model.RemoveCustomContainerSpell(dots, 4, 589))
    Expect("the containers were emptied", list1, list2)

    M.HideSlashMenuAndMinibar(M.frame)
    Drain()
    model.ClearBlacklistSpells("target", "buff")
    model.AddBlacklistSpell("target", 774, "debuff")
    assert(M.Open("home") ~= false)
    Expect("a list changed while the menu was closed", "uf_target debuff 774")

    local profiles, original = mw.core.PublicGlobals, mw.env.MSUF_ActiveProfile
    local other = mw.env.CopyTable(mw.env.MSUF_DB)
    other.auras3.perUnit.target.blacklist.debuffs.spells = { ["589"] = true }
    mw.env.MSUF_GlobalDB.profiles["Search lists"] = other
    assert(profiles.MSUF_SwitchProfile("Search lists"))
    Expect("a profile with another spell", "uf_target debuff 589")
    assert(profiles.MSUF_SwitchProfile(original))
    Expect("back on the first profile", "uf_target debuff 774")
    model.ClearBlacklistSpells("target", "debuff")
    Expect("the last list was cleared")
end
-- Readiness callbacks can invalidate controls before the first scoring slice.
api.MarkSearchIndexDirty()
api.OpenSearchResults("castbar")
local ready = 0
api.WhenIndexReady(function() ready = ready + 1; api.MarkSearchIndexDirty() end)
Drain()
assert(ready == 1 and #M.searchResults > 0 and not M.searchResultsPending, "readiness invalidation published empty results")
assert(Signature(M.searchResults) == Signature(api.SearchPages("castbar")), "readiness restart changed ranking")
-- Invalidate a partial alias build after its key snapshot, then read directly.
M.InvalidateSearchLexicon()
api.OpenSearchResults("e3 unique alias")
local lexicon
for i = 1, 20 do
    local name, value = debug.getupvalue(M.InvalidateSearchLexicon, i)
    if name == "LEXICON_SOURCES" then lexicon = value end
end
for i = 1, 10000 do
    mw:RunTimers(1)
    if lexicon.job and lexicon.job.phase == 3 and lexicon.job.index > 1 then break end
end
assert(lexicon.job and lexicon.job.phase == 3, "alias test missed the key snapshot")
M.SearchData.QUERY_ALIASES["e3 unique alias"] = { "crosshair" }
assert(#api.SearchPages("e3 unique alias") == 0, "lexicon invalidation rebuilt synchronously")
Drain()
assert(#M.searchResults > 0 and Signature(M.searchResults) == Signature(api.SearchPages("e3 unique alias")), "partial alias build retained old key snapshot")
M.SearchData.QUERY_ALIASES["e3 unique alias"] = nil
M.InvalidateSearchLexicon()
api.OpenSearchResults("castbar")
Drain()
-- The suggestion palette must release row records.
local static = M.Search.StaticIndex
local weak = setmetatable({ store = getmetatable(static.GetRecords()[1]) }, { __mode = "v" })
local nav = M.CreateNavSearchPalette(M.frame, M.nav.searchBox)
nav:Refresh("castbar", false)
assert(nav.rows[1]._msuf2PaletteResult, "palette did not exercise a result row")
M.HideSlashMenuAndMinibar(M.frame)
Drain()
collectgarbage("collect")
assert(not M.Search.StaticIndex.IsDecoded() and M.Search._RenderContext.SEARCH_STATE.records == nil, "closed menu retains search records")
assert(M.Search._RenderContext.SEARCH_STATE.rank == nil, "closed menu kept the word index")
assert(M.MenuRuntime:PendingTaskCount() == 0, "closed menu has tasks")
assert(nav.rows[1]._msuf2PaletteResult == nil, "hidden palette retains records")
assert(weak.store == nil, "closed menu retains the entire column store")
assert(M.Open("search") ~= false)
Drain()
assert(Signature(M.searchResults) == expected, "reopening changed results")
local view = M.cache.search._msuf2SearchView
assert(view.rows[1].rec and view.rows[1].button:IsShown(), "async completion did not repaint cached search widgets")
-- Closing the menu after a header-field search clears M.searchQuery so reopening /msuf search does not list stale hits.
M.SearchBridge.RunSearchQuery("castbar")
Drain()
assert(M.nav.searchBox:GetText() == "castbar" and #M.searchResults > 0, "user search did not populate header and results")
M.HideSlashMenuAndMinibar(M.frame)
Drain()
assert(M.nav.searchBox:GetText() == "" and (M.searchQuery or "") == "" and M.Search._RenderContext.SEARCH_STATE.request == nil,
    "closing the menu after a typed search kept stale query: " .. tostring(M.searchQuery))
assert(M.Open("search") ~= false)
Drain()
assert(#(M.searchResults or {}) == 0 and not (view.rows[1] and view.rows[1].button:IsShown()),
    "reopening search after closing a typed search still showed old results")
print(string.format("search entry points (%s): %d slices, maximum clock budget %.2f ms; results identical; wall callback max %.2f ms", arg[2], slices, max, wallMax))

-- Give each ranking clock check a whole slice. A typo scan must yield even on a fully warm index.
do
    local rank, originalClock = M.Search.Rank, env.debugprofilestop
    local search = rank.Search
    local inRank, calls, pending, probes, peak, reference = false, 0, 0, 0, 0
    env.debugprofilestop = function()
        if not inRank then return originalClock() end
        probes = probes + 1
        clock = clock + 40
        return clock
    end
    local function Scores(rows)
        local labels = {}
        for i, row in ipairs(rows) do labels[i] = tostring(row.wordScore) end
        return Signature(rows) .. table.concat(labels, "|")
    end
    rank.Search = function(index, text, limit, deadline)
        if calls == 0 then
            -- The uninterrupted answer comes from an index of its own: words read once stay read.
            local whole = rank.New(index.records, index.tieOrder)
            rank.Advance(whole)
            reference = Scores(search(whole, text, limit))
        end
        calls, inRank, probes = calls + 1, true, 0
        local rows = search(index, text, limit, deadline)
        inRank, peak = false, math.max(peak, probes)
        if rows then assert(Scores(rows) == reference, "resumed ranking changed hits or scores")
        else pending = pending + 1 end
        return rows
    end
    local function Type(text)
        local box = M.nav.searchBox
        box._msuf2SearchInternal = true
        box:SetText(text)
        box._msuf2SearchInternal = nil
        M.SearchBridge.ScheduleSearchInputQuery(box, text, false, nil, true)
    end
    for _, q in ipairs({ "cstbar bordr colr textre", "raid frmaes debfus positon" }) do
        calls, pending = 0, 0
        Type(q)
        Drain()
        assert(pending > 2 and calls == pending + 1 and peak <= 1, "typo ranking did not split across slices: " .. calls)
        assert(M.searchResultsQuery == q and not M.searchResultsPending, "typo ranking never published")
    end
    calls, pending = 0, 0
    Type("castbra ccooldonw tempalte")
    for _ = 1, 2000 do
        if pending > 0 then break end
        mw:RunTimers(1)
    end
    assert(pending > 0, "could not interrupt typo ranking")
    rank.Search, env.debugprofilestop = search, originalClock
    Type("castbar")
    Drain()
    assert(M.searchResultsQuery == "castbar" and not M.searchResultsPending, "stale ranking replaced input")
end

-- Companion dictionaries keep cold writes and deletions while the source is pending.
do
local mw = MenuWorld.Open(root, arg[2] or "Mainline", { page = "home" })
local M, data = mw.M, mw.M.SearchData
local aliases = data.QUERY_ALIASES
-- A cold deletion must not be resurrected, including a set followed by delete.
aliases.castbar = {'cold replacement'}
aliases.castbar = nil
aliases.counterspell = nil
aliases['cold custom alias'] = {'crosshair'}
do
    local clock = 0
    mw.env.debugprofilestop = function() clock=clock+0.05; return clock end
    assert(not data.EnsureQueryAliases(0.10), 'alias build ignored its slice deadline')
    -- Writes while a source build is pending keep precedence as well.
    aliases.evoker = {'cold custom term'}
    local complete = false
    for i=1,5000 do
        if data.EnsureQueryAliases(clock+1) then complete = true; break end
    end
    assert(complete, 'alias source did not finish within bounded slices')
end
assert(rawget(aliases,'castbar') == nil, 'cold set/delete resurrected castbar')
assert(rawget(aliases,'counterspell') == nil, 'cold deletion resurrected counterspell')
assert(aliases.evoker[1] == 'cold custom term' and #aliases.evoker == 1, 'cold overwrite was merged with defaults')
assert(aliases['cold custom alias'][1] == 'crosshair', 'cold extension alias lost')
assert(rawget(aliases, 'pummel') and #rawget(aliases, 'pummel') > 0, 'untouched aliases were not initialized')
local serial=M.Search._RenderContext.SEARCH_STATE.dirtySerial
aliases['warm custom alias']={'font'}
assert(M.Search._RenderContext.SEARCH_STATE.dirtySerial > serial, 'warm source mutation no longer invalidates')
print('PASS cold source writes/deletes, sliced preparation, partial-build overrides, warm invalidation ' .. (arg[2] or 'Mainline'))
end
