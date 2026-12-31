-- Sliced search index construction, query execution and result routing.
local _, MSUF = ...
local Parts = MSUF.SearchIndexParts
local AddPageLocalizedSearchKeywords = Parts.AddPageLocalizedSearchKeywords
local AddRawSearchText = Parts.AddRawSearchText
local AddSearchRecord = Parts.AddSearchRecord
local AddSearchText = Parts.AddSearchText
local AddStaticIndexSearchRecords = Parts.AddStaticIndexSearchRecords
local BuildRegistrySearchRecord = Parts.BuildRegistrySearchRecord
local BuildSearchPageInfos = Parts.BuildSearchPageInfos
local BuildSearchQueryClauses = Parts.BuildSearchQueryClauses
local BuildSearchTokenList = Parts.BuildSearchTokenList
local CONTROL_KIND_LABEL = Parts.CONTROL_KIND_LABEL
local C_Timer = Parts.C_Timer
local CancelSearchBackgroundIndex = Parts.CancelSearchBackgroundIndex
local ClearSearchLocaleCaches = Parts.ClearSearchLocaleCaches
local ClearSearchRegistryPage = Parts.ClearSearchRegistryPage
local ContentHeight = Parts.ContentHeight
local ContentWidth = Parts.ContentWidth
local DASHBOARD_ROUTE_CHANGELOG = Parts.DASHBOARD_ROUTE_CHANGELOG
local DASHBOARD_ROUTE_RECOVERY = Parts.DASHBOARD_ROUTE_RECOVERY
local DASHBOARD_ROUTE_SCALING = Parts.DASHBOARD_ROUTE_SCALING
local EMPTY_SEARCH_RECORDS = Parts.EMPTY_SEARCH_RECORDS
local EnsureSearchLexicon = Parts.EnsureSearchLexicon
local EnsureSearchLocaleFresh = Parts.EnsureSearchLocaleFresh
local IsSearchPageAvailable = Parts.IsSearchPageAvailable
local M = Parts.M
local MIN_SEARCH_QUERY_LEN = Parts.MIN_SEARCH_QUERY_LEN
local MarkSearchIndexDirty = Parts.MarkSearchIndexDirty
local NormalizeSearchText = Parts.NormalizeSearchText
local RefreshSearchPlaceholder = Parts.RefreshSearchPlaceholder
local SEARCH_EASTER_EGGS = Parts.SEARCH_EASTER_EGGS
local GetFAQRecords = Parts.GetFAQRecords
local SEARCH_INPUT_DEBOUNCE_SEC = Parts.SEARCH_INPUT_DEBOUNCE_SEC
local SEARCH_KEYWORDS = Parts.SEARCH_KEYWORDS
local SEARCH_MAX_RESULTS = Parts.SEARCH_MAX_RESULTS
local SEARCH_MIN_RESULT_SCORE = Parts.SEARCH_MIN_RESULT_SCORE
local SEARCH_STATE = Parts.SEARCH_STATE
local SEARCH_VISIBLE_RESULTS = Parts.SEARCH_VISIBLE_RESULTS
local Search = Parts.Search
local SearchBoxHasText = Parts.SearchBoxHasText
local SearchCharCount = Parts.SearchCharCount
local SearchClauseScore = Parts.SearchClauseScore
local SearchCompoundQuery = Parts.SearchCompoundQuery
local SearchEquivalentPhrase = Parts.SearchEquivalentPhrase
local SearchCombatLocked = Parts.SearchCombatLocked
local SearchData = Parts.SearchData
local SearchEditDistanceWithin = Parts.SearchEditDistanceWithin
local SearchGenericLocationBoost = Parts.SearchGenericLocationBoost
local SearchGenericLocationSubjectClauses = Parts.SearchGenericLocationSubjectClauses
local SearchLooksLikeControlQuestion = Parts.SearchLooksLikeControlQuestion
local SearchLooksLikeSupportQuestion = Parts.SearchLooksLikeSupportQuestion
local SearchMenuClosed = Parts.SearchMenuClosed
local SearchNaming = Parts.SearchNaming
local SearchPlaceholderText = Parts.SearchPlaceholderText
local SearchProviders = Parts.SearchProviders
local SearchResultSpecificityBoost = Parts.SearchResultSpecificityBoost
local SearchSupportQuestionBoost = Parts.SearchSupportQuestionBoost
local SearchText = Parts.SearchText
local ShortLabel = Parts.ShortLabel
local T = Parts.T
local TrimText = Parts.TrimText
local UpdateSearchPlaceholder = Parts.UpdateSearchPlaceholder
local W = Parts.W
-- How much of a frame the build takes: 2 ms, and 8 ms while the search field has the keyboard or the player waits on
-- "Searching…" (the menu stays smooth). In combat it never runs.
local SearchIndexBuild = { SLICE_MS = 2, FOCUS_SLICE_MS = 8 }
function SearchIndexBuild.Due(deadline)
    return deadline ~= nil and debugprofilestop() >= deadline
end

--- Runtime search providers. An optional companion addon owns pages this layer
--- has no static rows for; it registers one function that returns plain rows
--- (M.RegisterSearchProvider). The rows become records shaped like the static
--- index records the first time the index is built after a registration or a
--- menu language change, and every later rebuild reuses them. No provider, no
--- work: nothing here runs per query, and the index build skips it entirely.
---
--- Row fields; a row with a wrong type or an unknown page is skipped:
---   pageKey     required, a page registered through M.RegisterPage
---   kind        "page", "faq", "section", "toggle", "dropdown", "segment",
---               "slider", "color", "button", "textinput" or "control" (default)
---   label       required except on page rows: translated display text
---   section     section title; the breadcrumb is "<nav group> > <page> > <section>"
---   hint        whole breadcrumb replacing the default
---   keywords    extra search words: a list of strings or one "a|b|c" string
---   help        searchable text, shown as the result's answer
---   settingKey  exact target: the control registered with this setting key
---   controlId   exact runtime control ID; also locates actions without running them
---   sectionId   accordion (b:CollapsibleSection id) opened on the way there
---   anchorText  page words that steer the route (sections, selections) when
---               there is no exact control; search never scrolls to text
--- A page row adds its keywords to the page's own record, help becomes the
--- page's answer and hint its breadcrumb. A faq row is a question (label) with
--- its answer (help) that opens pageKey, ranked like the built-in FAQ.
--- Page words reach a provider record through its breadcrumb and haystack but
--- never as a title match, so a query naming a page still ranks that page first.
function SearchIndexBuild.New()
    -- Preview handle records wait for a reader (RuntimeControlCatalog.DeferBatch); this index is one.
    M.RuntimeControlCatalog.RunDeferred()
    local pageInfos, pageInfoByKey = BuildSearchPageInfos()
    SEARCH_STATE.pageNames = SearchNaming.BuildPageNames(pageInfos)
    return { phase = 1, index = 1, records = {}, seenRecords = {}, covered = {},
        pageInfos = pageInfos, pageInfoByKey = pageInfoByKey, registryPageInfos = {} }
end

--- Each phase returns true when it is complete; false keeps job.index for the
--- next slice. Without a deadline every phase runs to its end.
SearchIndexBuild.PHASES = {
    -- Providers first: their page rows add to the page records.
    function(job, deadline)
        job.provided = next(SEARCH_STATE.providers) ~= nil and SearchProviders.Collect(job.pageInfoByKey, job, deadline) or nil
        return job.collect == nil
    end,
    function(job, deadline)
        local records, seenRecords, provided = job.records, job.seenRecords, job.provided
        for i = job.index, #job.pageInfos do
            local info = job.pageInfos[i]
            local pageParts = {}
            AddSearchText(pageParts, info.group)
            AddSearchText(pageParts, info.title)
            AddRawSearchText(pageParts, SEARCH_KEYWORDS[info.key])
            AddPageLocalizedSearchKeywords(pageParts, info.key)
            local extra = provided and provided.pages[info.key]
            for k = 1, #(extra and extra.parts or EMPTY_SEARCH_RECORDS) do pageParts[#pageParts + 1] = extra.parts[k] end
            local rec = AddSearchRecord(records, seenRecords, info, info.label or info.title or info.key, nil, "page", pageParts)
            if rec and extra then
                rec.answer = extra.answer
                if extra.hint then rec.hint, rec.hintNorm = extra.hint, NormalizeSearchText(extra.hint) end
            end
            if deadline and SearchIndexBuild.Due(deadline) then
                job.index = i + 1
                return false
            end
        end
        return true
    end,
    -- Live widgets, in the registry's own iteration order.
    function(job, deadline)
        local entries = job.entries
        if not entries then
            entries = {}
            for _, entry in pairs(SEARCH_STATE.registry) do entries[#entries + 1] = entry end
            job.entries = entries
        end
        local records, covered = job.records, job.covered
        for i = job.index, #entries do
            local entry = entries[i]
            local rec = SEARCH_STATE.registryRecords[entry.id]
            if not rec and BuildRegistrySearchRecord then
                rec = BuildRegistrySearchRecord(entry, job.registryPageInfos)
                SEARCH_STATE.registryRecords[entry.id] = rec
            end
            if rec then
                rec.order = #records + 1
                records[#records + 1] = rec
                covered[rec.searchIdentity] = rec
            end
            if deadline and SearchIndexBuild.Due(deadline) then
                job.index = i + 1
                return false
            end
        end
        job.registryPageInfos = nil
        return true
    end,
    -- The static decode is sliced; the row loop is one short step.
    function(job, deadline)
        local staticIndex = Search.StaticIndex
        if deadline and staticIndex and staticIndex.Advance then
            -- The decoder caps each call at 1 ms. Use the remaining input
            -- budget instead of waiting a whole frame between chunks.
            while not staticIndex.Advance(deadline) do
                if SearchIndexBuild.Due(deadline) or SearchCombatLocked() then return false end
            end
        end
        return AddStaticIndexSearchRecords(job, deadline)
    end,
    function(job, deadline)
        return not job.provided or SearchProviders.Append(job.records, job.provided, job, deadline)
    end,
    function(job, deadline)
        local records, seenRecords = job.records, job.seenRecords
        local SEARCH_FAQ = GetFAQRecords()
        for i = job.index, #SEARCH_FAQ do
            local faq = SEARCH_FAQ[i]
            local pageKey = faq.pageKey or "home"
            local info = job.pageInfoByKey[pageKey]
            if not info then
                local navPath = M.NavPath and M.NavPath(pageKey)
                local pageLabel = M.GetMenuPageLabel and M.GetMenuPageLabel(pageKey) or "FAQ"
                info = { key = pageKey, label = pageLabel, title = navPath or pageLabel, group = "" }
            end
            local extra = { faq.answer, faq.target, faq.anchorText }
            for k = 1, #(faq.keywords or {}) do extra[#extra + 1] = faq.keywords[k] end
            local rec = AddSearchRecord(records, seenRecords, info, faq.label, nil, "faq", extra)
            if rec then
                rec.answer = faq.answer
                rec.target = faq.target
                rec.anchorFallback = faq.anchorText or faq.label
                rec.route = faq.route
                rec.exactTarget = faq.exactTarget
                rec.priority = tonumber(faq.priority) or 0
                rec.faq = true
            end
            if deadline and SearchIndexBuild.Due(deadline) then
                job.index = i + 1
                return false
            end
        end
        return true
    end,
    function(job)
        for i = 1, #SEARCH_EASTER_EGGS do
            local egg = SEARCH_EASTER_EGGS[i]
            local info = { key = "search", label = "", title = "", group = "" }
            -- Found by its name only: its answer text holds ordinary words ("spells", "bind"),
            -- and with its priority it would push every real result below the curation floor.
            local rec = AddSearchRecord(job.records, job.seenRecords, info, egg.name, nil, "easteregg", { egg.name })
            if rec then
                rec.answer = egg.result
                rec.noOpen = true
                rec.priority = 1200
                rec.easterEgg = true
            end
        end
        return true
    end,
    function(job, deadline)
        return SearchProviders.FilterAvailable(job.records, job, deadline)
    end,
}

--- Runs phases until the job is done (true) or the deadline passes (false).
function SearchIndexBuild.Step(job, deadline)
    local phases = SearchIndexBuild.PHASES
    while job.phase <= #phases do
        if not phases[job.phase](job, deadline) then return false end
        job.phase, job.index = job.phase + 1, 1
        if job.phase <= #phases and SearchIndexBuild.Due(deadline) then return false end
    end
    return true
end

local SearchPages, SetSearchResults, RunSearchInputQuery, ScheduleSearchInputQuery

local function RefreshSearchResultsPage()
    if M.activeKey ~= "search" or SearchMenuClosed() then return end
    -- SearchPages already returns nothing in combat, but the refresh below still
    -- invalidated and rebuilt the search page. Stop before any of that runs.
    if SearchCombatLocked() then return end
    local query = TrimText(M.searchQuery or "")
    if query == "" or SearchText.QueryLength(query) < MIN_SEARCH_QUERY_LEN then return end
    SetSearchResults(SearchPages(query), query)
    -- The results page repaints in place (Search_Render); it is never rebuilt.
    Search._Render.ShowSearchPage()
end

-- The background indexer used to build every unvisited page just to register its
-- widgets. The generated static index supersedes it, so search no longer has any
-- path that constructs frames, runs on a timer, or touches the DB per query.
-- CancelSearchBackgroundIndex stays: menu chrome still calls it on close/hide.

local function RefreshProviderContexts()
    for _, provider in pairs(SEARCH_STATE.providers) do
        if provider.contextChanged and provider.contextChanged() == true then
            SEARCH_STATE.providerCache = nil
            MarkSearchIndexDirty()
        end
    end
end

local function GetSearchRecords()
    -- Combat does no search work at all. Everything below this line either builds
    -- UI (the deferred section pump) or rebuilds/decodes the index, so the gate has
    -- to sit above it rather than relying on every caller checking first.
    if SearchCombatLocked() or SearchMenuClosed() then return EMPTY_SEARCH_RECORDS end
    EnsureSearchLocaleFresh()
    RefreshProviderContexts()
    -- Lexicon invalidation clears recordsReady before any subsequent query.
    if not SEARCH_STATE.records or SEARCH_STATE.recordsDirty or not SEARCH_STATE.recordsReady then
        SearchIndexBuild.Queue()
        return EMPTY_SEARCH_RECORDS
    end
    return SEARCH_STATE.records
end

--- Caches flat string references for the inner scan loop so Pass 1 reads
--- haystacks and normalized labels without per-record metatable dispatch.
--- Released on menu quiescence alongside the record list.
function SearchIndexBuild.WarmFlatColumns(job, deadline)
    local records = job.records
    local haystacks = job.haystacks
    local labelNorms, captions = job.labelNorms, job.captions
    if not haystacks then
        haystacks, labelNorms, captions = {}, {}, {}
        job.haystacks, job.labelNorms, job.captions = haystacks, labelNorms, captions
        job.settingKeys = { guides = {} }
        job.guideNames = SearchData.FeatureNames()
    end
    for i = job.index, #records do
        local rec = records[i]
        haystacks[i] = rec.haystack or ""
        local target = rec.exactTarget
        local key = target and target.settingKey
        job.settingKeys[i] = key
        if not key and target and target.prepareKind == "suiteCDMSpell" and target.prepareValue then
            key = "suiteCDMSpell." .. target.prepareValue
        end
        local guide = job.guideNames[key]
        if guide and not job.settingKeys.guides[guide] then job.settingKeys.guides[guide] = rec end
        local label, source = rec.labelNorm or "", rec.sourceLabelNorm
        labelNorms[i] = label
        -- String keys point at the newest row for this caption. Numeric keys
        -- link earlier rows without keeping a separate table for each label.
        local previous = captions[label]
        if previous and previous ~= true then captions[i] = previous end
        captions[label] = i
        if source and not captions[source] then captions[source] = true end
        if deadline and i % 16 == 0 and SearchIndexBuild.Due(deadline) then
            job.index = i + 1
            return false
        end
    end
    SEARCH_STATE.haystacks, SEARCH_STATE.labelNorms = haystacks, labelNorms
    SEARCH_STATE.captions, job.captions = captions, nil
    SEARCH_STATE.settingKeys, job.settingKeys = job.settingKeys, nil
    job.haystacks, job.labelNorms = nil, nil
    job.flatReady = records
    return true
end

--- One slice for the debounced input path, from a menu task only (never in
--- combat; quiescing the menu drops the job): true once the records are current
--- and warm, false when the next frame has to continue.
function SearchIndexBuild.Advance(deadline)
    EnsureSearchLocaleFresh()
    local job = SEARCH_STATE.indexQueue
    if job and job.serial ~= SEARCH_STATE.dirtySerial then job = nil end
    -- Provider contexts are asked when a job starts and again before its records
    -- are installed; a change in between restarts the job (see below).
    if not job then
        RefreshProviderContexts()
        job = SEARCH_STATE.indexQueue
        if job and job.serial ~= SEARCH_STATE.dirtySerial then job = nil end
    end
    deadline = deadline or (debugprofilestop() + SearchIndexBuild.SLICE_MS)
    if not SEARCH_STATE.records or SEARCH_STATE.recordsDirty then
        if not (job and job.phase <= #SearchIndexBuild.PHASES) then job = SearchIndexBuild.New() end
        SEARCH_STATE.indexQueue = job
        local serial = SEARCH_STATE.dirtySerial
        local finished = SearchIndexBuild.Step(job, deadline)
        if serial ~= SEARCH_STATE.dirtySerial then
            SEARCH_STATE.indexQueue = nil
            return false
        end
        if not finished then
            job.serial = serial
            return false
        end
        RefreshProviderContexts()
        if SEARCH_STATE.dirtySerial ~= serial then
            SEARCH_STATE.indexQueue = nil
            return false
        end
        SEARCH_STATE.records, SEARCH_STATE.recordsDirty = job.records, false
        -- All build phases finished. Keep only the cursor used to warm the
        -- published records, releasing the deduplication and page lookups.
        job = nil
    end
    if not job or job.records ~= SEARCH_STATE.records then
        job = { records = SEARCH_STATE.records, index = 1, phase = #SearchIndexBuild.PHASES + 1 }
        SEARCH_STATE.indexQueue = job
    end
    if SearchIndexBuild.Due(deadline) or not EnsureSearchLexicon(deadline)
        or not SearchData.AdvanceNaturalQueryLexicon(deadline) then
        job.serial = SEARCH_STATE.dirtySerial
        return false
    end
    if job.flatReady ~= SEARCH_STATE.records and not SearchIndexBuild.WarmFlatColumns(job, deadline) then
        job.serial = SEARCH_STATE.dirtySerial
        return false
    end
    local rank = SEARCH_STATE.rank
    if not rank or rank.records ~= SEARCH_STATE.records then
        rank = Search.Rank.New(SEARCH_STATE.records, SearchIndexBuild.SCOPE_TIE_ORDER)
        SEARCH_STATE.rank = rank
    end
    if not rank.ready and not Search.Rank.Advance(rank, SearchIndexBuild.Due, deadline) then
        job.serial = SEARCH_STATE.dirtySerial
        return false
    end
    job.serial = SEARCH_STATE.dirtySerial
    SEARCH_STATE.recordsReady = true
    return true
end

-- Only an invalidation can wake a settled header search. Never poll for new
-- rows, reopen a dismissed popup, or replay a submitted navigation callback.
function SearchIndexBuild.WakeInput()
    local request = SEARCH_STATE.watched
    SEARCH_STATE.watched = nil
    if not request or SEARCH_STATE.request or request.serial ~= SEARCH_STATE.inputSerial then return end
    if SearchMenuClosed() or SearchCombatLocked() or TrimText(request.box:GetText()) ~= request.query then return end
    request.sourcePage = M.activeKey == "search" and M.searchReturnKey or M.activeKey
    request.refresh = true
    SEARCH_STATE.request = request
    M.searchResultsPending = true
    SearchIndexBuild.Queue()
end

local function RefreshVisibleInput(request)
    local box = request.box
    local palette = box and box._msuf2SearchPalette
    if palette and palette:IsShown() and palette.query == request.query then
        palette:Refresh(request.query, M.searchResultsPending)
    end
end

function SearchIndexBuild.SliceMs()
    local request, box = SEARCH_STATE.request, M.nav and M.nav.searchBox
    local palette = request and request.box and request.box._msuf2SearchPalette
    -- Somebody waits for an open list, the results page, or a link that opens once the index is there. A refresh
    -- behind a page the player reads has time.
    if SEARCH_STATE.readyCallbacks or request and (M.activeKey == "search" or palette and palette:IsShown()) then
        -- A slow computer: the share doubles after one and after two seconds, so that the wait ends within three.
        local now = GetTime()
        SEARCH_STATE.waitSince = SEARCH_STATE.waitSince or now
        local waited = now - SEARCH_STATE.waitSince
        return SearchIndexBuild.FOCUS_SLICE_MS * (waited < 1 and 1 or waited < 2 and 2 or 4)
    end
    SEARCH_STATE.waitSince = nil
    return box and box:HasFocus() and SearchIndexBuild.FOCUS_SLICE_MS or SearchIndexBuild.SLICE_MS
end

function SearchIndexBuild.Pump()
    SEARCH_STATE.sliceTask = nil
    SEARCH_STATE.sliceQueued = nil
    if SearchMenuClosed() then CancelSearchBackgroundIndex() return end
    -- Combat pauses the build and the pending search where they are; the menu's combat-end path resumes them
    -- (Search.ResumeAfterCombat). Nothing of the search runs until then.
    if SearchCombatLocked() then return end
    local request = SEARCH_STATE.request
    if request and request.refresh then
        -- The list on screen stays until the new one is ready (the rows still open their places).
        request.refresh = nil
        RefreshVisibleInput(request)
    end
    local deadline = debugprofilestop() + SearchIndexBuild.SliceMs()
    if not SearchIndexBuild.Advance(deadline) then SearchIndexBuild.Queue() return end
    local callbacks = SEARCH_STATE.readyCallbacks
    SEARCH_STATE.readyCallbacks = nil
    -- Queued first: a callback that raises ends this slice, not the search waiting behind it.
    if callbacks then SearchIndexBuild.Queue() end
    for i = 1, #(callbacks or EMPTY_SEARCH_RECORDS) do callbacks[i]() end
    request = SEARCH_STATE.request
    if not request or not request.debounced then return end
    if request.serial ~= SEARCH_STATE.inputSerial or (request.box and TrimText(request.box:GetText() or "") ~= request.query) then
        CancelSearchBackgroundIndex()
        return
    end
    if SearchIndexBuild.Due(deadline) then SearchIndexBuild.Queue() return end
    local queryJob = request.job
    if queryJob and (queryJob.serial ~= SEARCH_STATE.dirtySerial or queryJob.records ~= SEARCH_STATE.records
        or queryJob.lexicon ~= SEARCH_STATE.lexiconGeneration) then request.job = nil end
    request.job = request.job or { index = 1, results = {}, fuzzy = {}, serial = SEARCH_STATE.dirtySerial,
        records = SEARCH_STATE.records, lexicon = SEARCH_STATE.lexiconGeneration, sourcePage = request.sourcePage }
    local results = SearchPages(request.query, request.job, deadline)
    if not results then SearchIndexBuild.Queue() return end
    SEARCH_STATE.request, SEARCH_STATE.waitSince = nil, nil
    M.searchQuery, M.searchResultsPending = request.query, nil
    SetSearchResults(results, request.query)
    local callback, box = request.onComplete, request.box or (M.nav and M.nav.searchBox)
    request.job, request.onComplete, request.submitted, request.openPage = nil, nil, nil, false
    if box and TrimText(box:GetText()) == request.query then
        request.box = box
        SEARCH_STATE.watched = request
    end
    if M.activeKey == "search" then Search._Render.ShowSearchPage() end
    if callback then callback(request.query) else RefreshVisibleInput(request) end
end
--- The menu's combat-end path: a build or search that combat paused goes on.
function Search.ResumeAfterCombat()
    if SearchCombatLocked() or SearchMenuClosed() then return end
    SEARCH_STATE.waitSince = nil
    if SEARCH_STATE.request or SEARCH_STATE.indexQueue or SEARCH_STATE.readyCallbacks then SearchIndexBuild.Queue() end
end

function SearchIndexBuild.Queue()
    -- The menu's scheduler drops a slice that comes due in combat (its task goes inactive): queue a new one.
    local task = SEARCH_STATE.sliceTask
    if SEARCH_STATE.sliceQueued and not (task and task.active == false) then return end
    SEARCH_STATE.sliceTask = C_Timer.After(0, SearchIndexBuild.Pump)
    SEARCH_STATE.sliceQueued = SEARCH_STATE.sliceTask and true or nil
end

-- An exact option in a visited dropdown can fill an empty palette slot.
-- The labels were captured when the widget registered; never call its getter here.
local function HasChoiceLabel(rec, normalized)
    local known = rawget(rec, "choiceSet")
    if known then return known[normalized] end
    local choices = rawget(rec, "choiceLabels")
    if choices then
        for i = 1, #choices do
            if type(choices[i]) == "string" and NormalizeSearchText(choices[i]) == normalized then return true end
        end
    end
    return false
end

-- Equal scores mostly come from one control that every unit frame repeats
-- ("Level Text" exists on ten of them). Those ties follow the frames' menu
-- order, so Player and Target lead in the six suggestion slots, instead of
-- the alphabetical order of their translated paths. Every other page keeps
-- rank 0 and its earlier order.
local SCOPE_TIE_ORDER = {
    uf_player = 1, uf_target = 2, uf_focus = 3, uf_targettarget = 4, uf_pet = 5,
    gf_party = 6, gf_raid = 6, gf_mythicraid = 6, gf_layout = 6, gf_bars = 6, gf_auras = 6,
    gf_indicators = 6, gf_priority = 6,
    uf_boss = 7, uf_arena = 8, uf_focustarget = 9, uf_pettarget = 10,
}
SearchIndexBuild.SCOPE_TIE_ORDER = SCOPE_TIE_ORDER

local function BetterSearchResult(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local aScope, bScope = SCOPE_TIE_ORDER[a.key] or 0, SCOPE_TIE_ORDER[b.key] or 0
    if aScope ~= bScope then return aScope < bScope end
    if (a.hint or "") ~= (b.hint or "") then return tostring(a.hint or "") < tostring(b.hint or "") end
    if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) < (b.order or 0) end
    return tostring(a.label) < tostring(b.label)
end

local function ResultFloor(top, support)
    if top >= 600 then return math.max(SEARCH_MIN_RESULT_SCORE, top * (support and 0.70 or 0.42)) end
    if top >= 300 then return math.max(SEARCH_MIN_RESULT_SCORE, top * 0.30) end
    return SEARCH_MIN_RESULT_SCORE
end

-- The floor follows how well the best row matched. A fixed priority lifts its
-- own row over the floor, but must not raise the floor for every other row.
local function MatchScore(rec)
    return rec.matchScore or rec.score
end

local function NamesWholeWord(text, term)
    local at = text and term ~= "" and text:find(term, 1, true)
    while at do
        local tail = text:match("^%S*", at + #term)
        if (at == 1 or text:byte(at - 1) == 32) and (tail == "" or tail == "s" or tail == "es") then return true end
        at = text:find(term, at + 1, true)
    end
    return false
end

-- A FAQ's priority lifts it only when its question names a searched word as
-- a whole word ("bar texture" in "change bar textures"). A word that starts a
-- longer one ("text" in "textures") or reaches it through an alias ("font")
-- leaves the FAQ ranked by its match.
local function RecordPriority(rec, clauses)
    local priority = rawget(rec, "priority") or 0
    if priority == 0 or not rawget(rec, "faq") then return priority end
    local label, source = rec.labelNorm, rec.sourceLabelNorm
    for i = 1, #clauses do
        local word, literal = clauses[i].word, clauses[i].literal
        if NamesWholeWord(label, word) or NamesWholeWord(label, literal)
            or (source and (NamesWholeWord(source, word) or NamesWholeWord(source, literal))) then
            return priority
        end
    end
    return 0
end

local function EligibleResult(rec, floor)
    if rec.exactQueryHit or rec.score >= floor then return true end
    local count = rec.queryClauseCount
    return count >= 2 and rec.kind ~= "page" and rec.kind ~= "faq" and rec.kind ~= "easteregg"
        and rec.missedClauses == 0 and rec.matchedClauses == count
end

-- Between compactions the cutoff still denotes a row with at least limit
-- equally good or better candidates in the buffer.
local function KeepBest(rows, limit, rec)
    if rows.cutoff and not BetterSearchResult(rec, rows.cutoff) then return end
    rows[#rows + 1] = rec
    if #rows == 2 * limit then
        table.sort(rows, BetterSearchResult)
        rows.cutoff = rows[limit]
        for i = limit + 1, #rows do rows[i] = nil end
    end
end

local function CurateSearchResults(results, support, normalized, job, deadline, part)
    local selection = job and job.selection
    local top = selection and selection.top or 0
    if #results > 48 then
        if not selection then
            selection = { index = 1, regular = {}, choices = {} }
            if job then job.selection = selection end
        end
        if not selection.floor then
            for i = selection.index, #results do
                local rec = results[i]
                if not rec.exactQueryHit and MatchScore(rec) > top then top = MatchScore(rec) end
                if deadline and i % 32 == 0 and SearchIndexBuild.Due(deadline) then
                    selection.index, selection.top = i + 1, top
                    return nil
                end
            end
            selection.floor, selection.index = ResultFloor(top, support), 1
        end
        local regular, choices, floor = selection.regular, selection.choices, selection.floor
        for i = selection.index, #results do
            local rec = results[i]
            if EligibleResult(rec, floor) then
                KeepBest(regular, SEARCH_MAX_RESULTS, rec)
            elseif rec.kind == "dropdown" and HasChoiceLabel(rec, normalized) then
                KeepBest(choices, 6, rec)
            end
            if deadline and i % 16 == 0 and SearchIndexBuild.Due(deadline) then
                selection.index = i + 1
                return nil
            end
        end
        -- An unconditional hit after the best 24, and a conditional choice
        -- after the best six choices, cannot reach any of their allowed slots.
        -- Replay the original admission order on the two bounded buffers.
        for i = 1, #choices do regular[#regular + 1] = choices[i] end
        results = regular
    end
    table.sort(results, BetterSearchResult)
    if not selection then
        for i = 1, #results do
            if not results[i].exactQueryHit and MatchScore(results[i]) > top then top = MatchScore(results[i]) end
        end
    end
    local floor, eligible = selection and selection.floor or ResultFloor(top, support), {}
    for i = 1, #results do
        local rec = results[i]
        if EligibleResult(rec, floor) or (#eligible < 6 and rec.kind == "dropdown" and HasChoiceLabel(rec, normalized)) then
            eligible[#eligible + 1] = rec
        end
    end
    return SearchIndexBuild.Collect(eligible, part)
end

-- The frame page the player is on: the unit editor names its frame; a fold opens that frame first.
local function ActiveFramePage()
    local key = M.activeKey
    if key ~= "uf_editor" then return key end
    local entry = M.cache and M.cache.uf_editor
    local scope = entry and entry.editorUI and entry.editorUI.scope
    return type(scope) == "string" and "uf_" .. scope or key
end

--- The result list from ranked rows: one row per destination, the same setting on several frames folded into its
--- best-ranked row (the frame the player is on leads), at most SEARCH_MAX_RESULTS rows.
function SearchIndexBuild.Collect(results, part)
    local curated, destinations = {}, {}
    local folds, foldOf, foldAt = nil, nil, nil
    local owner = part and part.foldRelated and part.page
    local here = ActiveFramePage()
    for i = 1, #results do
        local rec = results[i]
        local target = rec.exactTarget
        local id, same = target and target.controlId, nil
        if id then
            if id:match("%.group%.copy%.open$") then id = "group.copy.open" end
            id = table.concat({ id, target.settingKey or "", target.prepareKind or "", target.prepareValue or "" }, "\031")
            -- Two controls of one page that write the same setting in the same view are one result.
            if target.settingKey then
                same = table.concat({ tostring(rec.key), target.settingKey, tostring(rec.kind), tostring(target.prepareKind),
                    tostring(target.prepareValue) }, "\031")
            end
        else
            -- Provider controls can share every visible caption (e.g. zoom
            -- in/out scale) and still write different settings.
            id = table.concat({ tostring(rec.key), tostring(rec.hint), tostring(rec.label), tostring(rec.kind),
                target and target.settingKey or "", target and target.prepareKind or "", target and target.prepareValue or "" }, "\031")
        end
        if not destinations[id] and not (same and destinations[same]) then
            destinations[id] = true
            if same then destinations[same] = true end
            -- The same setting on several frames is one result: the best-ranked frame opens, the others are named.
            local foldKey, foldName = SearchIndexBuild.FoldKey(rec)
            local first = foldKey and foldOf and foldOf[foldKey]
            local related = owner and rec.key ~= owner and target and target.prepareKind == part.kind
            if first then
                local fold = folds[first]
                if not related and rec.key == here and first.key ~= here and (rec.score or 0) == (first.score or 0)
                    and (rec.wordScore or 0) == (first.wordScore or 0) then
                    -- On a tie the player's own frame leads (a frame named in the query wins on score): it takes the
                    -- slot, the old leader joins the named frames.
                    table.insert(fold.names, 1, foldName)
                    fold.members[#fold.members + 1] = first
                    curated[foldAt[foldKey]], foldOf[foldKey], folds[rec], folds[first] = rec, rec, fold, nil
                else
                    fold.names[#fold.names + 1], fold.members[#fold.members + 1] = foldName, rec
                end
            elseif not related then
                -- Related views from another frame may join a fold, never lead it.
                if foldKey then
                    folds, foldOf, foldAt = folds or {}, foldOf or {}, foldAt or {}
                    foldOf[foldKey], foldAt[foldKey] = rec, #curated + 1
                    folds[rec] = { names = { foldName }, members = {} }
                end
                curated[#curated + 1] = rec
                if #curated >= SEARCH_MAX_RESULTS then break end
            end
        end
    end
    curated.folds = folds
    return curated
end

--- Folding: one fold key per setting that repeats on several frames. Unit frame rows share their
--- control path after the page segment, group frame rows (party, raid, Mythic raid) their setting after the
--- scope; provider rows name theirs (row.foldKey, row.foldName).
local UNIT_FOLD_NAMES = {}
local GROUP_FOLD_NAMES = { party = "Party", raid = "Raid", mythicraid = "Mythic Raid" }
local function GroupFoldKey(rec)
    if type(rec.key) ~= "string" or not rec.key:find("^gf_") then return nil end
    local scope, setting = tostring(Search.StaticIndex.TargetField(rec, "settingKey")):match("^gf_(%a+)%.(.+)$")
    local name = GROUP_FOLD_NAMES[scope]
    if not name then return nil end
    -- Renderer keys span independent lanes, while action IDs can include the group scope.
    if setting == "auras.renderer" and rec.exactTarget.prepareKind == "groupAuraWorkspace" then
        local view = rec.exactTarget.prepareValue
        if type(view) ~= "string" then return nil end
        local owner, part = view:match("^(%a+)_(.+)$")
        if owner ~= scope then return nil end
        setting = part
    end
    return "gf\031" .. rec.key .. "\031" .. tostring(rec.kind) .. "\031" .. tostring(rec.labelNorm) .. "\031" .. setting, M.Tr(name)
end
function SearchIndexBuild.FoldKey(rec)
    local row = rawget(rec, "providerRow")
    if row then
        local key = row.foldKey
        if type(key) ~= "string" or key == "" then return nil end
        return rec.key .. "\031" .. key, type(row.foldName) == "string" and row.foldName or rec.label
    end
    local unit = type(rec.key) == "string" and rec.key:match("^uf_(%a+)$")
    local id = unit and Search.StaticIndex.TargetField(rec, "controlId")
    if not id then return GroupFoldKey(rec) end
    local exact = rec.exactTarget
    local view = exact.prepareValue
    if view and (exact.prepareKind == "unitTextureLayer" or exact.prepareKind == "unitAuraWorkspace" and view:find("^custom%d+_")) then
        if rec.exactQueryHit then return end
        id = id .. "\031" .. view
    end
    local name = UNIT_FOLD_NAMES[unit]
    if not name then
        local module = M.EditorShell and M.EditorShell.Module("unitframes")
        name = M.Tr(module and module.spec.scopeLabels[unit] or unit)
        UNIT_FOLD_NAMES[unit] = name
    end
    return "uf\031" .. tostring(rec.kind) .. "\031" .. tostring(rec.labelNorm) .. "\031" .. (id:gsub("^menu2%.uf_%a+%.", "")), name
end

--- Puts a result list's fold on its records for painting; a record can lead the folds of several cached lists.
function SearchIndexBuild.ApplyFolds(list)
    local folds = list and list.folds
    for i = 1, #(list or EMPTY_SEARCH_RECORDS) do
        local rec, fold = list[i], folds and folds[list[i]]
        rec.foldNames, rec.foldMembers = fold and #fold.names > 1 and fold.names or nil, fold and fold.members[1] and fold.members or nil
    end
    return list
end


local exactQueryTargets, queryFrames, queryLocale
-- These two sets of question frames have historically worked across menu languages.
local COMMON_FRAMES = "could you #|could you show me #|can you #|can you show me #|please #|show me #|" ..
    "where is #|where do I find #|where can I find #|where is the setting for #|where do I #|where can I #|" ..
    "how do I #|how can I #|how to #|how do I change #|how can I change #|how do I change my #|I want to #|" ..
    "can you please show me #|could you please show me #|wie kann ich #|wie kann ich # ändern|wo kann ich #|ich möchte #|" ..
    "kannst du #|könntest du #|bitte #|zeig mir #|zeige mir #|wo ist #|wo finde ich #|wie ändere ich #|wie stelle ich # ein"
local COMMON_ARTICLES = "the|der|die|das|den|dem"
local QUERY_TRAILING = { please = true, thanks = true, bitte = true, danke = true, setting = true,
    settings = true, option = true, einstellung = true }

local function AddQueryFrames(frames, packed, topic)
    for pattern in packed:gmatch("[^|]+") do
        local left, right = pattern:match("^(.-)#(.*)$")
        local pre, suf = NormalizeSearchText(left), NormalizeSearchText(right)
        -- Restore only a boundary present in the template. Chinese and Korean
        -- particles may touch the subject; a Latin word must end at its space.
        if pre ~= "" and left:sub(-1) == " " then pre = pre .. " " end
        if suf ~= "" and right:sub(1, 1) == " " then suf = " " .. suf end
        local buckets = pre == "" and frames.tail or frames.head
        local key = pre == "" and suf:byte(-1) or pre:match("^(%S+) ") or pre:byte(1)
        local list = buckets[key]
        if not list then
            list = {}
            buckets[key] = list
        end
        list[#list + 1] = { pre, suf, topic }
    end
end

local function AddQuerySubjects(packed, caption, canonical)
    local target = exactQueryTargets[canonical]
    if not target then return end
    for phrase in packed:gmatch("[^|]+") do
        exactQueryTargets[NormalizeSearchText(phrase)] = target
    end
    local label = NormalizeSearchText(M.Tr(caption))
    if label ~= "" then exactQueryTargets[label] = target end
end

local function PrepareQueryTargets(locale)
    exactQueryTargets, queryFrames, queryLocale = {}, { head = {}, tail = {}, articles = {} }, locale
    for phrase, target in pairs(SearchData.CONTROL_QUERY_TARGETS or {}) do
        exactQueryTargets[NormalizeSearchText(phrase)] = target
    end
    AddQuerySubjects("", "How do I hide the combat timer?", "hide combat timer")
    AddQuerySubjects("", "Combat Timer", "show combat timer")
    AddQuerySubjects("", "Role Icon", "role icon")
    AddQuerySubjects("", "Ready Check", "ready check")
    local pack = SearchData.SearchLanguage(locale)
    local language = pack and pack.frames and pack or SearchData.ENGLISH_QUERIES
    if pack and pack.topics then
        local aliases = {}
        for canonical, words in pairs(pack.topics) do
            for word in words:gmatch("[^|]+") do aliases[NormalizeSearchText(word)] = canonical end
        end
        queryFrames.topics = aliases
        AddQueryFrames(queryFrames, pack.topicFrames, true)
        for _, example in ipairs(pack.examples) do
            if example[3] == "suite_cooldownManager" then
                exactQueryTargets[NormalizeSearchText(example[2])] = exactQueryTargets["cooldown timers"]
            end
        end
    end
    AddQueryFrames(queryFrames, COMMON_FRAMES)
    for _, verb in ipairs({ M.Tr("Enable"), M.Tr("Disable") }) do
        AddQueryFrames(queryFrames, verb .. " #|# " .. verb)
    end
    local articles = COMMON_ARTICLES
    if language then
        AddQueryFrames(queryFrames, language.frames)
        AddQuerySubjects(language.sync, "Sync group", "profile sync")
        AddQuerySubjects(language.mana, "Mana spend preview", "mana cost preview")
        AddQuerySubjects(language.variants, "Profile variants", "profile variants")
        if language.articles then articles = articles .. "|" .. language.articles end
    end
    for article in articles:gmatch("[^|]+") do queryFrames.articles[article] = true end
end

local function KnownQueryTarget(phrase)
    local builtin = exactQueryTargets[phrase]
    if builtin then return builtin end
    local providers = SEARCH_STATE.providerCache
    local phrases = providers and providers.queryTargets
    return phrases and phrases[phrase]
end

-- Keep whole subjects in the order the matching templates produced them. Raw
-- captions, stripped articles and the shortest subject all have different uses.
local function AddSubject(subjects, text)
    if text == "" or subjects[text] then return end
    subjects[text] = true
    subjects[#subjects + 1] = text
    if not subjects[0] or #text < #subjects[0] then subjects[0] = text end
end

local function CollectFrameSubjects(list, normalized, subjects)
    for _, frame in ipairs(list or EMPTY_SEARCH_RECORDS) do
        local pre, suf = frame[1], frame[2]
        if #normalized > #pre + #suf and normalized:find(pre, 1, true) == 1
            and (suf == "" or normalized:sub(-#suf) == suf) then
            local rest = TrimText(normalized:sub(#pre + 1, #normalized - #suf))
            subjects = subjects or {}
            AddSubject(subjects, rest)
            local word = rest:match("^(%S+) ")
            if word == "please" or word == "bitte" then rest = rest:sub(#word + 2) end
            for _ = 1, 2 do
                word = rest:match(" (%S+)$")
                if not QUERY_TRAILING[word] then break end
                rest = rest:sub(1, -#word - 2)
            end
            AddSubject(subjects, rest)
            word = rest:match("^(%S+) ")
            if queryFrames.articles[word] then
                rest = rest:sub(#word + 2)
                AddSubject(subjects, rest)
            end
            -- Only navigation questions can offer choices. Never strip a
            -- switch verb or a qualifier such as a unit or a color.
            if frame[3] and (not subjects.topic or #rest < #subjects.topic) then subjects.topic = rest end
        end
    end
    return subjects
end

local function QuestionSubjects(normalized)
    local locale = SearchText.SearchEffectiveLocale()
    if locale ~= queryLocale then PrepareQueryTargets(locale) end
    local subjects = CollectFrameSubjects(queryFrames.head[normalized:match("^(%S+) ")], normalized)
    subjects = CollectFrameSubjects(queryFrames.head[normalized:byte(1)], normalized, subjects)
    return CollectFrameSubjects(queryFrames.tail[normalized:byte(-1)], normalized, subjects)
end

-- Page filters share the menu's language, compounds, synonyms and spelling.
-- Resolving the wording needs no global index or open destination page.
function SearchText.ScopedQuery(text, scope)
    local short = SearchText.Utf8BytePrefix(tostring(text or ""), 480)
    local normalized = SearchData.QuestionWords(NormalizeSearchText((short:gsub("%%", " percent "))))
    if scope then
        local subject, target = SearchData.EditorSubject(normalized, scope)
        if subject then
            local query, clauses = BuildSearchQueryClauses(subject)
            return query, clauses, target
        end
    end
    local subjects = QuestionSubjects(normalized)
    local subject = subjects and subjects[0] or normalized
    return BuildSearchQueryClauses(subject)
end

local function StatusTarget(text)
    local target = M.UnitEditor and M.UnitEditor.StatusQueryTarget(text, NormalizeSearchText)
    return target or M.GroupEditor and M.GroupEditor.StatusQueryTarget(text, NormalizeSearchText)
end

local function ExactQueryTarget(normalized)
    local candidates = QuestionSubjects(normalized)
    local target = KnownQueryTarget(normalized)
    if target ~= nil then return target end
    for _, subject in ipairs(candidates or EMPTY_SEARCH_RECORDS) do
        target = KnownQueryTarget(subject)
        if target == nil then target = StatusTarget(subject) end
        if target ~= nil then return target end
    end
    local providers = SEARCH_STATE.providerCache
    local phrases = providers and providers.queryTargets
    local keywords = SearchData.RequestKeywords(normalized)
    if keywords then
        local request = phrases and phrases[keywords]
        if request then return request end
    end
    target = StatusTarget(normalized)
    if target then return target end
    target = SearchData.NaturalQueryTarget(normalized)
    if target == nil then target = SearchProviders.CompactTarget(SEARCH_STATE.providerCache, normalized) end
    if target ~= nil then return target end
    return nil, candidates
end

local function QueryScope(rec, target)
    local contracts = Search.StaticIndex.TargetField(rec, "prepareContracts")
    if not contracts then
        local entry = M.RuntimeControlCatalog.Get(Search.StaticIndex.TargetField(rec, "controlId"))
        contracts = entry and entry.widget and entry.widget._msuf2ExactTargetContracts
    end
    return Search.ResolveExactPreparation(contracts, target.querySettingKey)
end

-- Page fields can live on the shared descriptor. Keep them on query-local copies.
local function CopySearchResult(record)
    local result = {}
    for key, value in pairs(record) do result[key] = value end
    return setmetatable(result, getmetatable(record))
end

local function ScopedQueryResult(rec, target)
    if not target then return rec end
    if target.suggestOff then
        -- A placement request can require turning a switch off. Keep the hint local to this query.
        local result = CopySearchResult(rec)
        result.answer = rec.label .. "  >  " .. M.Tr("Off")
        return result
    end
    local kind, value, setting
    if target.indicator then
        kind, value, setting = "unitStatus", target.indicator, target.statusKey
    elseif target.prepareKind or target.editorScope then
        kind, value, setting = target.prepareKind, target.prepareValue, target.scopeSetting
    elseif target.querySettingKey then
        kind, value, setting = QueryScope(rec, target)
        if not kind or setting ~= target.querySettingKey then return rec end
    else
        return rec
    end
    local existing = rec.exactTarget
    if existing
        and existing.settingKey == setting
        and ((existing.prepareKind == kind and existing.prepareValue == value)
            or (not existing.prepareKind and tostring(existing.controlId or ""):find("%.unit%.status%.indicator%.")))
        and (not target.editorScope or existing.editorScope == target.editorScope)
        and (not target.displayLabel or rec.label == target.displayLabel)
    then
        return rec
    end
    local result, exact = CopySearchResult(rec), {}
    for k, v in pairs(rec.exactTarget) do exact[k] = v end
    exact.settingKey, exact.prepareKind, exact.prepareValue = setting, kind, value
    if target.editorScope then exact.editorScope = target.editorScope end
    result.exactTarget = exact
    local part = kind and Search.UnitPartName(rec.key, exact, M.Tr)
    if part then result.hint = rec.title .. " > " .. part end
    if target.indicatorLabel then
        result.hint = rec.title .. " > " .. target.indicatorLabel
        result.labelNorm = NormalizeSearchText(target.displayLabel)
    end
    if target.displayLabel then result.label, exact.label = target.displayLabel, target.displayLabel end
    return result
end

-- A translated module name can occur in many unrelated captions. The
-- corresponding page must exist in this client's filtered search records.
local questionPages = {
    bags = "suite_bags", minimap = "suite_minimap", nameplates = "suite_nameplates", tooltips = "suite_tooltips",
    chat = "suite_chat", ["action bars"] = "suite_actionbars", ["damage meter"] = "suite_damageMeter",
    ["cooldown manager"] = "suite_cooldownManager", ["unit frames"] = "uf_player", ["party frames"] = "gf_layout",
    ["raid frames"] = "gf_layout",
}

-- A page filter can rank the very same setting as the command palette without building any pages.
function SearchText.ScopedTarget(text)
    local normalized = NormalizeSearchText(SearchText.Utf8BytePrefix(tostring(text or ""), 480))
    normalized = SearchData.QuestionWords(normalized)
    local _, _, key = SearchData.FeatureQuestion(normalized)
    if key then return key end
    local target = ExactQueryTarget(normalized)
    return target and target.settingKey
end

local function ScopeWord(text, word)
    if not word or word == "" then return false end
    if word:find("[\227-\237][\128-\191]") then return text:find(word, 1, true) ~= nil end
    return (" " .. text .. " "):find(" " .. word .. " ", 1, true) ~= nil
end

-- Use the frame names the active editors show, including longer names such as
-- "Target of Target". A descriptor later in the query may itself name a unit.
local scopeLocale, scopeWords, scopeIds
local function QueryFrameScope(text)
    local locale = SearchText.SearchEffectiveLocale()
    if scopeLocale ~= locale then
        scopeWords, scopeIds, scopeLocale = {}, {}, locale
        for _, name in ipairs({ "unitframes", "groupframes" }) do
            local module = M.EditorShell and M.EditorShell.Module(name)
            for scope, label in pairs(module and module.spec.scopeLabels or {}) do
                scopeIds[scope] = true
                for _, word in ipairs({ scope, label, M.Tr(label) }) do
                    local normalized = NormalizeSearchText(word)
                    if normalized ~= "" then scopeWords[normalized] = scope end
                end
            end
        end
        if scopeIds.target then
            scopeWords["gegner"], scopeWords["enemy"], scopeWords["feind"] = "target", "target", "target"
        end
    end
    local source, bestAt, bestWord, owner = " " .. text .. " ", nil, "", nil
    for word, scope in pairs(scopeWords) do
        local cjk = word:find("[\227-\237][\128-\191]")
        local at = source:find(cjk and word or (" " .. word .. " "), 1, true)
        if at and (not bestAt or at < bestAt or at == bestAt and #word > #bestWord) then
            owner, bestWord, bestAt = scope, word, at
        end
    end
    return owner, bestWord
end

-- Only an editor part can qualify a slot number. Keep the remaining words for the control within it.
local function PartPhrase(text, label, slot)
    local english = NormalizeSearchText(label)
    if slot then english = english:gsub("1", slot) end
    if ScopeWord(text, english) then return english end
    local translated = NormalizeSearchText(M.Tr(label))
    if slot then translated = translated:gsub("1", slot) end
    if translated ~= english and ScopeWord(text, translated) then return translated end
end

local function SizeAlias(subject)
    local terms = SearchData.QUERY_ALIASES[subject]
    if not terms then return false end
    local width, height
    for i = 1, #terms do
        if terms[i] == "width" then width = true end
        if terms[i] == "height" then height = true end
    end
    return width and height
end

local function PartSubject(text, scope, scopePhrase, named, layer)
    -- A complete container name can consume part of a longer frame name in compact input.
    if named and scope ~= "player" and (scope == "target" or not text:find(scopePhrase, 1, true)) then
        local unit, word = QueryFrameScope(text)
        if not unit then return text, scope, scopePhrase, text:find("%d") ~= nil end
        if unit == "player" or not M.AuraLists.Supports(unit, "Dots on target") then return end
        scope, scopePhrase = unit, word
    end
    if text == scopePhrase then return "", scope, scopePhrase end
    local rest = scope and TrimText((text:gsub(scopePhrase, "", 1))) or text
    if rest:find("  ", 1, true) then rest = rest:gsub("  +", " ") end
    if scopeWords[rest] then return end
    local other, word = QueryFrameScope(rest)
    if not other then return rest, scope, scopePhrase, rest:find("%d") ~= nil end
    local captions = SEARCH_STATE.captions
    if captions[rest] then return rest, scope, scopePhrase, true end
    -- The recognized frame can follow a CJK caption without a space.
    if layer and text:sub(-#word) == word then
        local title = TrimText(text:sub(1, -#word - 1))
        if captions[title] then return title, other, word, true end
    end
end

local function QueryPart(text, scope, scopePhrase)
    local slot, nextAt = text:match("(%d+)()")
    local layer, custom, phrase
    -- In some locales the full layer name ends in the short texture name.
    local label = slot and PartPhrase(text, "Texture Layer")
    while slot do
        local full = label and label .. " " .. slot
        layer = full and ScopeWord(text, full) and full or PartPhrase(text, "Texture 1", slot)
        custom = PartPhrase(text, "Custom container 1", slot) or PartPhrase(text, "Custom 1", slot)
        phrase = layer or custom
        if phrase then break end
        slot, nextAt = text:match("(%d+)()", nextAt)
    end
    local named = scope and PartPhrase(text, scope == "player" and "Defensive Buffs" or "Dots on target")
    if not phrase and not named then return nil, scope, scopePhrase end
    local family = layer and "unitTextureLayer=" or "unitAuraWorkspace=custom"
    if layer and custom or named and (layer or slot and slot ~= "4") then
        return { ambiguous = true, family = family }, scope, scopePhrase
    end
    if named then
        text = text:gsub(named, "", 1)
        slot = slot or "4"
    end
    if phrase then text = text:gsub(phrase, "", 1) end
    local rest, unit, word, captionOnly = PartSubject(TrimText(text), scope, scopePhrase, named, layer)
    -- An invalid part has no page to promote and must not redirect unrelated results.
    if not rest then return { ambiguous = true, family = family }, scope, scopePhrase end
    local part = { page = unit and "uf_" .. unit, kind = layer and "unitTextureLayer" or "unitAuraWorkspace",
        prefix = (layer and slot or "custom" .. slot) .. "_", family = family, subject = rest, captionOnly = captionOnly }
    if layer and rest ~= "" and not captionOnly
        and (rest == "size" or rest == NormalizeSearchText(M.Tr("Size")) or SizeAlias(rest)) then part.dimensions = true end
    return part, unit, word
end

local function MatchesPart(rec, part)
    local exact = rec.exactTarget
    local contracts = exact and exact.prepareContracts
    if not contracts then return false end
    if part.subject == "" then
        if rec.kind ~= "toggle" or not exact.controlId or not exact.controlId:match("%.enabled$") then return false end
        if not contracts:find("_setup=", 1, true) then return false end
    elseif part.dimensions then
        local id = exact.controlId
        if not id or not (id:match("%.width$") or id:match("%.height$")) then return false end
    elseif part.subject ~= rec.labelNorm and part.subject ~= rec.sourceLabelNorm then
        return false
    end
    return contracts:find(part.family, 1, true) ~= nil
end

local function PartTarget(rec, part, contracts)
    if part.ambiguous then return false end
    -- Keep related rows folded across frames, but scope the requested dimensions to their owner.
    if part.page and rec.key ~= part.page and (not part.foldRelated or MatchesPart(rec, part)) then return false end
    if part.captionOnly and not MatchesPart(rec, part) then return false end
    local kind, value, key = Search.StaticIndex.PartView(contracts, part.kind, part.prefix)
    if not kind or not M.SupportsSearchTarget(rec.key, key, kind, value) then return false end
    return { prepareKind = kind, prepareValue = value, scopeSetting = key }
end

local function StoredOwner(setting)
    local prefix = setting and setting:match("^([%a_]+)%.")
    if prefix == "general" then prefix = setting:match("^general%.([a-z]+)[A-Z]") end
    if prefix then
        prefix = prefix:gsub("^gf_", "")
        if scopeIds and scopeIds[prefix] then return prefix end
    end
end

local function FrameTarget(rec, context)
    local scope, rawKey, cache = context.frameScope, context.rawSettingKey, context.frameTargetCache
    local exact = rec.exactTarget
    local recKey = rec.key
    local key = exact and exact.settingKey
    if rawKey and key == rawKey and recKey ~= "opt_colors" then return nil, true end
    local contracts = exact and exact.prepareContracts
    -- A frame alone cannot pick another marker. Keep aliases available for a pasted setting key.
    if contracts and not rawKey and exact.prepareKind == "unitStatus" then contracts = nil end
    local cacheKey
    if cache and not rawKey and contracts then
        -- The two ranking passes can share a part result only for the same source row.
        cacheKey = context.part and rec or recKey .. "\031" .. (key or "") .. "\031" .. contracts
        local hit = cache[cacheKey]
        if hit ~= nil then
            if hit == false then return false end
            if hit == true then return nil, true end
            if hit == 0 then return nil, nil end
            return hit, true
        end
    end
    local part = context.part
    if part and contracts and contracts:find(part.family, 1, true) then
        local target = PartTarget(rec, part, contracts)
        if cacheKey then cache[cacheKey] = target end
        return target, target and true
    end
    if part and (part.ambiguous or part.captionOnly) and contracts and (contracts:find("unitTextureLayer=", 1, true)
        or contracts:find("unitAuraWorkspace=custom", 1, true)) then return false end
    if not scope and not rawKey then return end
    if rawKey and key ~= rawKey and not (contracts and contracts:find("=" .. rawKey, 1, true)) then return end
    local fixed = recKey:match("^uf_(%a+)$")
    local own = StoredOwner(key) or fixed or (exact and exact.editorScope)
    if contracts then
        for kind, value, setting in contracts:gmatch("([^|=]+)=([^|=]+)=([^|]+)") do
            local owner = StoredOwner(setting)
            if not owner and (kind == "groupScope" or kind == "editorScope" or kind == "barsScope" or kind == "fontScope") then
                owner = value == "shared" and "all frames" or value
            elseif not owner and (kind == "groupStatus" or kind == "groupAuraWorkspace") then
                owner = value:match("^(%a+)_")
            end
            if (rawKey and setting == rawKey or not rawKey and owner == scope)
                and (not owner or not scopeIds[owner] or owner == "all frames" or M.SupportsFrameScope(owner))
                and M.SupportsSearchTarget(recKey, setting ~= "*" and setting or nil, kind, value) then
                local editorScope = recKey == "opt_colors" and owner and owner ~= "all frames" and owner or nil
                if not editorScope and exact.prepareKind == kind and exact.prepareValue == value
                    and (setting == "*" or key == setting) then
                    if cacheKey then cache[cacheKey] = true end
                    return nil, true
                end
                local target = { prepareKind = kind, prepareValue = value, scopeSetting = setting ~= "*" and setting or nil,
                    editorScope = editorScope }
                if cacheKey then cache[cacheKey] = target end
                return target, true
            end
            own = own or owner
        end
    end
    if rawKey and key == rawKey then return nil, true end
    if not rawKey and own then
        if own == scope then
            if cacheKey then cache[cacheKey] = true end
            return nil, true
        end
        if recKey:sub(1, 3) == "gf_" and (scope == "party" or scope == "raid" or scope == "mythicraid") then
            if cacheKey then cache[cacheKey] = false end
            return false
        end
    end
    if cacheKey then cache[cacheKey] = 0 end
end

local function MatchesExactQueryTarget(rec, target)
    if not target then return false end
    if target.pageKey and rec.key ~= target.pageKey then return false end
    if target.answerRow then return rec.providerRow == target.answerRow end
    if target.controlId then return Search.StaticIndex.TargetField(rec, "controlId") == target.controlId end
    if target.pageKey and not target.controlSuffix then return rec.kind == "page" end
    local field = Search.StaticIndex.TargetField
    if target.settingKey then return field(rec, "settingKey") == target.settingKey end
    if target.settingSuffix then
        local key = tostring(field(rec, "settingKey") or "")
        return key:sub(-#target.settingSuffix) == target.settingSuffix
    end
    if not target.controlSuffix or (not target.pageKey and rec.key ~= "profiles") then return false end
    local id = tostring(field(rec, "controlId") or "")
    if not id:find(target.controlSuffix, 1, true) then return false end
    if target.prepareKind and field(rec, "prepareKind") ~= target.prepareKind then
        local contracts = field(rec, "prepareContracts")
        local wanted = target.prepareKind .. "=" .. tostring(target.prepareValue) .. "="
        if type(contracts) ~= "string" or not ("|" .. contracts):find("|" .. wanted, 1, true) then return false end
    end
    if target.querySettingKey then
        local kind, _, setting = QueryScope(rec, target)
        return kind ~= nil and setting == target.querySettingKey
    end
    return true
end

local function IsFramePageHint(target, scope)
    if not scope or not target.pageKey or target.pageKey ~= "uf_" .. scope then return false end
    for key in pairs(target) do
        if key ~= "pageKey" then return false end
    end
    return true
end

local partOrdinals = { first = "1", second = "2", third = "3", fourth = "4" }

-- Only one unnumbered editor part may borrow an ordinal. Leave durations and mixed slots alone.
local function NumberedPartQuery(text)
    if not text:find(" texture", 1, true) and not text:find(" custom container", 1, true) then return end
    if text:find("%d") then return end
    local slot, first, after
    for at, word, stop in text:gmatch("()(%S+)()") do
        if partOrdinals[word] then
            if slot then return end
            slot, first, after = partOrdinals[word], at, stop
        end
    end
    if not slot then return end
    local tail = text:sub(after + 1)
    local label = tail:match("^(custom container)%f[%s%z]") or tail:match("^(texture layer)%f[%s%z]")
        or tail:match("^(texture)%f[%s%z]")
    if label then return text:sub(1, first - 1) .. label .. " " .. slot .. tail:sub(#label + 1) end
end

function SearchIndexBuild.QueryContext(query, caption)
    local numberedPart
    -- Keep a pasted settings path as an exact destination. Its camelCase words
    -- also find related captions when the current menu has no such path.
    local rawSettingKey = query:match("^([%a_][%w_]*%.[%w_%.]+)$")
    if not query:find("%s") and ((query:find("^[a-z]") and query:find("%l%u")) or query:find("%.")) then
        local stripped = query:gsub("^[%w_]+%.", "")
        if stripped ~= "" then query = stripped end
        query = query:gsub("(%l)(%u)", "%1 %2")
    end
    if not caption and not rawSettingKey then
        local text = NormalizeSearchText(SearchText.Utf8BytePrefix(query, 480))
        if not (SEARCH_STATE.captions and SEARCH_STATE.captions[text]) then
            local request = text
            if query:find("%", 1, true) or query:find("'", 1, true) or query:find("’", 1, true) then
                -- Keep possessives and the percent sign out of label normalization.
                request = SearchText.Utf8BytePrefix(query, 480):gsub("'[sS]%f[%A]", ""):gsub("’[sS]%f[%A]", "")
                request = NormalizeSearchText((request:gsub("%%", " percent ")))
            end
            numberedPart = NumberedPartQuery(request)
            query = numberedPart or SearchData.RequestSubject(request) or SearchText.CorrectPair(text) or query
        end
    end
    local normalized, clauses = BuildSearchQueryClauses(query)
    if #clauses == 0 then return { empty = true } end
    if SearchCharCount(normalized) < MIN_SEARCH_QUERY_LEN then return { empty = true } end

    local exactQueryTarget, captionSubjects
    if not caption then exactQueryTarget, captionSubjects = ExactQueryTarget(normalized) end
    local supportQuestion = SearchLooksLikeSupportQuestion(query, normalized)
    local genericLocationSubject, genericLocationClauses = SearchGenericLocationSubjectClauses(query, normalized)
    local genericLocationQuestion = genericLocationSubject ~= nil and genericLocationClauses ~= nil
    local controlQuestion = SearchLooksLikeControlQuestion(query, normalized)
    local switchRequested = normalized:find("turn on", 1, true) or normalized:find("turn off", 1, true)
        or normalized:find("%f[%a]enable%f[%A]") or normalized:find("%f[%a]disable%f[%A]")
        or normalized:find("aktivier", 1, true) or normalized:find("schalte", 1, true)
    local profileTransferQuestion = normalized:find("import", 1, true)
        or normalized:find("export", 1, true)
        or normalized:find("profile string", 1, true)
    local wagoBrowseQuestion = (normalized:find("wago", 1, true) and normalized:find("profile", 1, true))
        or normalized:find("browse wago", 1, true)
        or normalized:find("wago hub", 1, true)
    if profileTransferQuestion then wagoBrowseQuestion = false end
    local requiredMatches = #clauses
    if supportQuestion and #clauses > 3 then
        requiredMatches = math.max(2, math.ceil(#clauses * 0.55))
    end
    local frameScope, scopePhrase = QueryFrameScope(normalized)
    -- A page suggestion (e.g. "size") must not erase a slot or a slot conflict.
    local part
    if not rawSettingKey and (not exactQueryTarget or IsFramePageHint(exactQueryTarget, frameScope)) then
        part, frameScope, scopePhrase = QueryPart(normalized, frameScope, scopePhrase)
        if part and exactQueryTarget then
            if part.dimensions then part.foldRelated = true end
            exactQueryTarget = nil
        end
    end
    local colorRequested = frameScope and (ScopeWord(normalized, "color") or ScopeWord(normalized, "colour")
        or ScopeWord(normalized, NormalizeSearchText(M.Tr("Color"))))
        and not (ScopeWord(normalized, "mode") or ScopeWord(normalized, NormalizeSearchText(M.Tr("Mode"))))
    local scopeClauses
    if frameScope and #clauses > 1 then
        scopeClauses = {}
        for i, clause in ipairs(clauses) do
            if ScopeWord(scopePhrase, clause.literal) or ScopeWord(scopePhrase, clause.word) then scopeClauses[i] = true end
        end
    end
    local hasFuzzyClause = false
    local typoDistance = Parts.SearchTypoDistance
    if typoDistance then
        for i = 1, #clauses do
            local word = clauses[i].word
            if word and not word:find(" ", 1, true) and typoDistance(word) then
                hasFuzzyClause = true
                break
            end
        end
    end
    -- "hide", "show", "disable" leave no clause of their own; a label that names one still fits the query better.
    local actionWords
    for word in normalized:gmatch("%S+") do
        local clauseWord = false
        for i = 1, #clauses do
            if clauses[i].word == word or clauses[i].literal == word then clauseWord = true break end
        end
        if not clauseWord and Parts.SearchSoftStopWord(word) then
            actionWords = actionWords or {}
            actionWords[#actionWords + 1] = word
        end
    end
    return { normalized = normalized, clauses = clauses, exactQueryTarget = exactQueryTarget, actionWords = actionWords,
        switchRequested = switchRequested,
        frameScope = frameScope, scopeClauses = scopeClauses, rawSettingKey = rawSettingKey,
        frameTargetCache = frameScope and {} or nil,
        part = part, numberedPart = numberedPart,
        colorRequested = colorRequested, hasFuzzyClause = hasFuzzyClause,
        equivalentQuery = SearchEquivalentPhrase(normalized),
        supportQuestion = supportQuestion, genericLocationClauses = genericLocationClauses,
        genericLocationQuestion = genericLocationQuestion, controlQuestion = controlQuestion,
        profileTransferQuestion = profileTransferQuestion, wagoBrowseQuestion = wagoBrowseQuestion,
        requiredMatches = requiredMatches, captionSubjects = captionSubjects }
end

-- Only a unique nearby caption may correct the whole subject. Cache repeated
-- labels across slices; native scripts count characters, never UTF-8 bytes.
local function CheckSpelling(context, subject, caption)
    local seen = context.checkedCaptions
    if not caption or seen[caption] then return end
    seen[caption] = true
    local max = context.captionDistance
    if not max or math.abs(#subject - #caption) > max * 4 then return end
    for distance = 1, max do
        if Parts.SearchEditDistanceWithin(subject, caption, distance) then
            if distance < max then context.spelling = nil end
            context.captionDistance = distance
            context.spelling = context.spelling == nil and caption or false
            break
        end
    end
end

-- Keep exact question titles and captions. Otherwise rank the complete subject
-- with ordinary spelling and synonym matching, including any qualifiers.
local function ResolveCaptionContext(context, records, job, deadline)
    local subjects, best, original = context.captionSubjects, context.bestCaption, context.normalized
    local subject = subjects[0]
    local captions = SEARCH_STATE.captions
    if captions and not context.captionIndex then
        if captions[original] then
            context.captionSubjects = nil
            return context
        end
        for i = 1, #subjects do
            local candidate = subjects[i]
            if captions[candidate] and (not best or #candidate > #best) then best = candidate end
        end
    end
    if not best and not context.checkedCaptions then
        local length = SearchCharCount(subject)
        context.checkedCaptions = {}
        context.captionDistance = length >= 9 and 2 or length >= 3 and 1 or nil
    end
    for i = best and (#records + 1) or context.captionIndex or 1, #records do
        local rec = records[i]
        local caption = rec.labelNorm
        -- A FAQ title can itself be a question. Keep its full caption ahead
        -- of a shorter setting with the same words after the question prefix.
        if caption == original or rec.sourceLabelNorm == original then
            best, subject, context.spelling = nil, nil, nil
            break
        end
        if subjects[caption] == true and (not best or #caption > #best) then best = caption end
        local source = rec.sourceLabelNorm
        if subjects[source] == true and (not best or #source > #best) then best = source end
        if not best and context.captionDistance then
            CheckSpelling(context, subject, caption)
            CheckSpelling(context, subject, source)
        end
        if deadline and i % 32 == 0 and SearchIndexBuild.Due(deadline) then
            context.captionIndex, context.bestCaption = i + 1, best
            return nil
        end
    end
    context.captionSubjects = nil
    if best or subject then
        local ranked = SearchIndexBuild.QueryContext(best or context.spelling or subject, true)
        if not ranked.empty then context = ranked end
    end
    if job then job.context = context end
    return context
end

-- The search input accepts 120 letters, up to four UTF-8 bytes each.
local RECENT_QUERY_LIMIT, RECENT_QUERY_MAX_BYTES = 3, 480

function SearchIndexBuild.RecentQueries()
    local recent = SEARCH_STATE.recentQueries
    if recent and recent.serial == SEARCH_STATE.dirtySerial then return recent end
end

function SearchIndexBuild.FindRecent(query, page)
    local recent = SearchIndexBuild.RecentQueries()
    if not recent then return nil end
    if page == "home" or page == "search" then page = nil end
    for i = 1, #recent do
        local entry = recent[i]
        if entry.query == query and entry.page == page then return recent, i end
    end
end

function SearchIndexBuild.ReuseResults(query, page)
    local recent, index = SearchIndexBuild.FindRecent(query, page)
    if not recent then return nil end
    local entry = recent[index]
    if index > 1 then table.insert(recent, 1, table.remove(recent, index)) end
    local results, ranks = entry.results, entry.ranks
    for row = 1, #results do
        local rec, at = results[row], (row - 1) * 4
        rec.score, rec.exactQueryHit = ranks[at + 1], ranks[at + 2]
        rec.matchedClauses, rec.missedClauses = ranks[at + 3], ranks[at + 4]
        rec.queryClauseCount = entry.clauseCount
    end
    return results
end

function SearchIndexBuild.RememberResults(query, page, results)
    if type(query) ~= "string" or #query > RECENT_QUERY_MAX_BYTES then return end
    local recent = SearchIndexBuild.RecentQueries() or { serial = SEARCH_STATE.dirtySerial }
    local entry = recent[RECENT_QUERY_LIMIT] or { ranks = {} }
    entry.query, entry.page, entry.results = query, page, results
    entry.clauseCount = results[1] and results[1].queryClauseCount
    -- Index records are shared. Preserve this query's ranking fields without copying rows.
    local ranks = entry.ranks
    for row = 1, #results do
        local rec, at = results[row], (row - 1) * 4
        ranks[at + 1], ranks[at + 2] = rec.score, rec.exactQueryHit
        ranks[at + 3], ranks[at + 4] = rec.matchedClauses, rec.missedClauses
    end
    recent[RECENT_QUERY_LIMIT] = nil
    table.insert(recent, 1, entry)
    SEARCH_STATE.recentQueries = recent
end

-- The typed phrase anywhere in a row, or its abbreviated form ("hp text" for
-- "health text") where the row's label shows it.
local function QueryPhraseShown(rec, normalized, equivalent, haystack)
    local hay = haystack or rec.haystack
    if hay and hay:find(normalized, 1, true) then return true end
    return equivalent ~= nil and (rec.labelNorm:find(equivalent, 1, true) ~= nil
        or (rec.sourceLabelNorm or ""):find(equivalent, 1, true) ~= nil)
end

local function ShownInResults(results, word)
    for i = 1, #results do
        local rec = results[i]
        if rec.labelNorm:find(word, 1, true) or (rec.sourceLabelNorm or ""):find(word, 1, true)
            or rec.titleNorm:find(word, 1, true) then return true end
    end
    return false
end

-- A word typed without its space ("leveltarget", "Zielstufe") that no result
-- shows by name: search once more for the known words it joins. A row that
-- shows the typed word keeps the query as typed. The same job continues with
-- the split query; it keeps the first results in case the split finds none.
function SearchIndexBuild.CompoundRetry(context, curated, job, sourcePage)
    -- A known compound can name one exact switch. Splitting it would discard that match.
    if (job and job.compound) or (curated[1] and curated[1].exactQueryHit) then return nil end
    local split, compounds = SearchCompoundQuery(context.normalized)
    if not split then return nil end
    for i = 1, #compounds do
        if ShownInResults(curated, compounds[i]) then return nil end
    end
    local retry = SearchIndexBuild.QueryContext(split)
    if retry.empty then return nil end
    job = job or { fuzzy = {}, sourcePage = sourcePage }
    job.context, job.index, job.results, job.selection = retry, 1, {}, nil
    job.fuzzyPass, job.fuzzyIndex, job.pass1Matched, job.fuzzyScan, job.fuzzyRows = nil, nil, nil, nil, nil
    job.compound, job.fallback = split, curated
    return job
end

local function RankSearchRecord(rec, context, currentPageKey, namedPageKey, fuzzyDistanceCache, haystack)
    local normalized, clauses, exactQueryTarget = context.normalized, context.clauses, context.exactQueryTarget
    local requiredMatches = context.requiredMatches
    local score = 0
    local matched = true
    local matchedClauses, missedClauses, virtualClauses = 0, 0, 0
    local clauseCount = #clauses
    for c = 1, clauseCount do
        local ok, clauseScore = SearchClauseScore(rec, clauses[c], fuzzyDistanceCache, haystack)
        if not ok and context.scopeClauses and context.scopeClauses[c] then
            virtualClauses = virtualClauses + 1
        elseif not ok then
            missedClauses = missedClauses + 1
            if requiredMatches == clauseCount or (clauseCount - missedClauses) < requiredMatches then
                matched = false
                break
            end
        else
            matchedClauses = matchedClauses + 1
            score = score + clauseScore
        end
    end
    local labelNorm, sourceLabelNorm = rec.labelNorm, rec.sourceLabelNorm
    local frameTarget, ownerHit
    local part = context.part
    local partHit = part and rec.key == part.page and MatchesPart(rec, part)
    if partHit or context.rawSettingKey
        or matched and (part or context.frameScope and labelNorm ~= normalized and sourceLabelNorm ~= normalized) then
        frameTarget, ownerHit = FrameTarget(rec, context)
    end
    local kind
    if ownerHit then
        kind = rec.kind
        matchedClauses = matchedClauses + virtualClauses
        score = score + 260 + 160 * virtualClauses
        local key = frameTarget and frameTarget.scopeSetting or Search.StaticIndex.TargetField(rec, "settingKey")
        local leaf = key and key:match("([^.]+)$")
        if leaf then
            local words = SearchText.ControlContext(leaf):lower():gsub(" [rgba]$", "")
            if words:find(" ", 1, true) and ScopeWord(normalized, words) then score = score + 440 end
        end
        local last = clauses[clauseCount].literal
        if kind == "color" and context.colorRequested then score = score + 1000 end
        if NamesWholeWord(labelNorm, last) or NamesWholeWord(sourceLabelNorm, last) then score = score + 130 end
    else
        missedClauses = missedClauses + virtualClauses
    end
    local keyHit = (context.rawSettingKey or partHit) and ownerHit
    local exactQueryHit = keyHit or (exactQueryTarget ~= nil and MatchesExactQueryTarget(rec, exactQueryTarget))
    local options = rec.kind == "dropdown" and rawget(rec, "choiceSet")
    local optionMatch = options and #normalized >= 5 and options[normalized]
    if exactQueryHit then
        matched, matchedClauses, missedClauses = true, clauseCount, 0
        score = score + 5000
        kind = kind or rec.kind
        if keyHit and kind ~= "button" then score = score + 600 end
    elseif optionMatch then
        matched, matchedClauses, missedClauses = true, clauseCount, 0
        score = score + 180 + 125 * clauseCount
    elseif not matched and labelNorm == normalized then
        -- Typing a record's exact shown name always finds it, whatever the
        -- clause parser made of its words ("interrupt is ready", "Where are ...?").
        matched, matchedClauses, missedClauses = true, clauseCount, 0
    end
    if exactQueryHit and not keyHit then frameTarget = nil end
    if matched and frameTarget ~= false and matchedClauses >= requiredMatches then
        kind = kind or rec.kind
        local recKey = rec.key
        local exactLabel = labelNorm == normalized or sourceLabelNorm == normalized
        if exactLabel then
            -- SearchClauseScore pays an exact/prefix label bonus per clause, so a
            -- short label that nails one clause accumulates more than a record
            -- whose entire label is the query. "Status indicator size" lost every
            -- slot to sliders simply labelled "Size" on the same page. A whole
            -- label match has to scale with the clause count to stay ahead.
            score = score + 260 + 220 * clauseCount
        end
        if labelNorm:find(normalized, 1, true) == 1 then score = score + 130 end
        local labelNamed = exactLabel or SearchNaming.Label(rec, normalized)
        if labelNamed and labelNorm ~= normalized then score = score + 260 + 120 * clauseCount end
        if QueryPhraseShown(rec, normalized, context.equivalentQuery, haystack) then score = score + 80 end
        if kind == "section" then score = score + 70 end
        if kind == "faq" then score = score + 55 end
        local actionWords = context.actionWords
        for i = 1, actionWords and #actionWords or 0 do
            if NamesWholeWord(labelNorm, actionWords[i]) then score = score + 200 end
        end
        if context.genericLocationQuestion then
            score = score + SearchGenericLocationBoost(rec, context.genericLocationClauses, matchedClauses, missedClauses, normalized)
        elseif context.supportQuestion then
            score = score + SearchSupportQuestionBoost(rec, clauses)
        end
        score = score + SearchResultSpecificityBoost(rec, clauses)
        -- "raid frame height" is the frame's own height before its pets' or its healer mana's.
        local property = context.frameScope and not exactLabel and Search.Rank.Property(rec)
        for c = 1, property and clauseCount or 0 do
            local clause = clauses[c]
            if clause.word == property or clause.equivalent == property
                or (clause.correctedTerms and clause.correctedTerms[property]) then score = score + 60 break end
        end
        if missedClauses > 0 then score = score - (missedClauses * 60) end
        if kind ~= "page" then score = score + 45 end
        if currentPageKey and recKey == currentPageKey then score = score + 120 end
        if namedPageKey and recKey == namedPageKey then score = score + 150 end
        if kind == "slider" or kind == "dropdown" or kind == "toggle" then score = score + 25 end
        -- Demote internal accordion expand/collapse toggles below real settings.
        if kind == "toggle" and (
            (sourceLabelNorm and sourceLabelNorm:sub(-8) == " section")
            or (labelNorm and labelNorm:sub(-8) == " section")
            or (rec.hintNorm and rec.hintNorm:find("expands or collapses", 1, true))
        ) then
            score = score - 600
        end
        -- A record whose exact name was typed (a section, an FAQ question) keeps up with
        -- the controls this boost lifts, however few clauses its words left.
        if context.controlQuestion and (labelNorm == normalized
            or ((kind == "toggle" or kind == "dropdown" or kind == "slider" or kind == "segment"
                or kind == "textinput" or kind == "color" or (kind == "button" and labelNamed))
            and clauseCount >= 2 and missedClauses == 0 and matchedClauses == clauseCount)) then
            score = score + 1300
        end
        if context.switchRequested and missedClauses == 0 and (kind == "toggle" or kind == "dropdown" or kind == "segment") then
            score = score + 300
        end
        local priority = RecordPriority(rec, clauses)
        -- The general question and the setting that offers this mode precede
        -- specialized switches (nameplates, chat, individual cooldown bars).
        if normalized == "class color" and recKey == "opt_colors" then
            if kind == "faq" and priority > 0 then priority = priority + 400
            elseif Search.StaticIndex.TargetField(rec, "settingKey") == "general.barMode" then priority = priority + 550 end
        end
        score = score + priority
        if context.profileTransferQuestion then
            if recKey == "profiles" then score = score + 520 end
            if recKey == "home" and labelNorm == "wago profile hub" then score = score - 520 end
        elseif context.wagoBrowseQuestion then
            if recKey == "home" and labelNorm == "wago profile hub" then score = score + 720 end
            if recKey == "profiles" and kind == "page" then score = score - 180 end
        end
        rec.score, rec.matchScore = score, score - priority
        rec.exactQueryHit = exactQueryHit
        rec.matchedClauses = matchedClauses
        rec.missedClauses = missedClauses
        rec.queryClauseCount = clauseCount
        local result = ScopedQueryResult(rec, exactQueryHit and exactQueryTarget or frameTarget)
        if part and frameTarget then frameTarget.projected = result end
        return result
    end
end

function SearchIndexBuild.NeedsFuzzyPass(context, results)
    if not context.hasFuzzyClause then return false end
    local count = #results
    if count == 0 then return true end
    -- An exact destination is authoritative. All literal and synonym matches
    -- have already been collected. A second typo scan cannot improve it.
    if context.part or context.exactQueryTarget or context.rawSettingKey or SEARCH_STATE.captions[context.normalized] then
        for i = 1, count do
            local row = results[i]
            if row.exactQueryHit or row.labelNorm == context.normalized or row.sourceLabelNorm == context.normalized then return false end
        end
    end
    if context.supportQuestion or context.genericLocationQuestion then return count < 12 end
    local top = 0
    for i = 1, count do
        local s = results[i].score or 0
        if s > top then top = s end
    end
    if count >= 12 and top >= 450 then return false end
    if count >= 6 and #context.clauses == 1 and top >= 600 then return false end
    return true
end

-- A row's own text and, where a clause needs them, the words its companion module gives for the setting.
local function WithSettingWords(hay, lists, i)
    for k = 1, #lists do
        local words = lists[k][i]
        if words then hay = hay .. " " .. words end
    end
    return hay
end
local function SettingWordsHold(terms, lists, i)
    for k = 1, #lists do
        local words = lists[k][i]
        for t = 1, words and #terms or 0 do
            if words:find(terms[t], 1, true) then return true end
        end
    end
    return false
end

-- The rejection pass only asks whether *any* literal occurs. If "target" is
-- present as an alternative, testing "target frame" cannot change that answer.
-- Leave the scorer's full phrases intact, and reuse the filter across slices.
local function FilterTerms(terms)
    if not terms or #terms < 2 or #terms > 64 then return terms end
    local kept
    for i = 1, #terms do
        local term, covered = terms[i], false
        for j = 1, #terms do
            local other = terms[j]
            if #other < #term and term:find(other, 1, true) then covered = true break end
        end
        if covered then
            if not kept then
                kept = {}
                for j = 1, i - 1 do kept[j] = terms[j] end
            end
        elseif kept then kept[#kept + 1] = term end
    end
    return kept or terms
end

function SearchIndexBuild.ScanExact(records, context, currentPageKey, namedPageKey, results, pass1Matched, job, deadline)
    local haystacks, labelNorms = SEARCH_STATE.haystacks, SEARCH_STATE.labelNorms
    local normalized, clauses = context.normalized, context.clauses
    local scopeClauses = context.scopeClauses
    local target = context.exactQueryTarget
    -- A page-scoped exact target cannot override a failed clause on any other page.
    local page = target and target.pageKey or context.part and context.part.page
    local settings = SEARCH_STATE.settingKeys
    local rawKey = context.rawSettingKey
    local contractKey = rawKey and "=" .. rawKey
    local targetKey = target and target.settingKey
    local canFastReject = (not target or targetKey ~= nil or page)
        and context.requiredMatches == #clauses and #clauses >= 1
    local c1Terms, c2Terms = context.filterFirst, context.filterSecond
    if canFastReject and not c1Terms then
        for c = 1, #clauses do
            if not (scopeClauses and scopeClauses[c]) then
                local terms = clauses[c].terms
                if not c1Terms or #terms < #c1Terms then
                    c2Terms, c1Terms = c1Terms, terms
                elseif not c2Terms or #terms < #c2Terms then
                    c2Terms = terms
                end
            end
        end
        c1Terms, c2Terms = FilterTerms(c1Terms), FilterTerms(c2Terms)
        context.filterFirst, context.filterSecond = c1Terms, c2Terms
        canFastReject = c1Terms ~= nil
    end
    local c1Count = c1Terms and #c1Terms or 0
    local c1Single = c1Count == 1 and c1Terms[1] or nil
    local c2Count = c2Terms and #c2Terms or 0
    local c2Single = c2Count == 1 and c2Terms[1] or nil
    local find = string.find
    local lists = SEARCH_STATE.rank and SEARCH_STATE.rank.records == records and SEARCH_STATE.rank.matched or EMPTY_SEARCH_RECORDS
    local lists1 = lists[1]
    for i = job and job.index or 1, #records do
        local rec = records[i]
        local hay = haystacks[i]
        local worded = lists1 and lists1[i]
        local skip = false
        if canFastReject then
            if c1Single then
                if not find(hay, c1Single, 1, true) then skip = true end
            else
                skip = true
                for t = 1, c1Count do
                    if find(hay, c1Terms[t], 1, true) then skip = false break end
                end
            end
            if skip and worded and SettingWordsHold(c1Terms, lists, i) then skip = false end
            if not skip and c2Terms then
                if c2Single then
                    if not find(hay, c2Single, 1, true) then skip = true end
                else
                    skip = true
                    for t = 1, c2Count do
                        if find(hay, c2Terms[t], 1, true) then skip = false break end
                    end
                end
                if skip and worded and SettingWordsHold(c2Terms, lists, i) then skip = false end
            end
            if skip then
                if labelNorms[i] == normalized or rec.kind == "dropdown" and rawget(rec, "choiceSet")
                    or page and rec.key == page and (not context.part or MatchesPart(rec, context.part))
                    or targetKey and settings[i] == targetKey then skip = false
                elseif rawKey then
                    local exact = rec.exactTarget
                    local contracts = exact and exact.prepareContracts
                    if settings[i] == rawKey or contracts and find(contracts, contractKey, 1, true) then skip = false end
                end
            end
        end
        if not skip then
            local result = RankSearchRecord(rec, context, currentPageKey, namedPageKey, nil, worded and WithSettingWords(hay, lists, i) or hay)
            if result then
                results[#results + 1] = result
                if pass1Matched then pass1Matched[i] = true end
            end
        end
        if deadline and i % 16 == 0 and SearchIndexBuild.Due(deadline) then
            job.index = i + 1
            return false
        end
    end
    if job then job.index = #records + 1 end
    return true
end

-- A row the first pass left out can only join through a word that is a typed word with a slip: the word index names
-- those rows, so the other rows are not split into words and ranked again. Nil when the time is up.
local function FuzzyRows(context, fuzzyDistanceCache, job, deadline)
    local terms, distance, length = {}, {}, {}
    local shortest, longest = math.huge, 0
    for _, clause in ipairs(context.clauses) do
        local known = clause.word and Parts.FuzzyTerm(clause.word, fuzzyDistanceCache)
        if known and known[1] then
            local n = #terms + 1
            terms[n], distance[n], length[n] = clause.word, known[1], known[2]
            -- The longest accepted slip leaves out three vowels (IsFuzzyWord).
            shortest, longest = math.min(shortest, known[2] - math.floor(known[1])), math.max(longest, known[2] + 3)
        end
    end
    local scan = job and job.fuzzyScan or { length = shortest, last = longest }
    if job then job.fuzzyScan = scan end
    local IsFuzzyWord = Parts.IsFuzzyWord
    return Search.Rank.WordRows(SEARCH_STATE.rank, function(word, size)
        for t = 1, #terms do
            if IsFuzzyWord(word, terms[t], distance[t], size - length[t]) then return true end
        end
    end, scan, deadline)
end

function SearchIndexBuild.ScanFuzzy(records, context, currentPageKey, namedPageKey, results, pass1Matched, fuzzyDistanceCache, job, deadline)
    local haystacks = SEARCH_STATE.haystacks
    local rows = job and job.fuzzyRows or FuzzyRows(context, fuzzyDistanceCache, job, deadline)
    if not rows then return false end
    if job then job.fuzzyRows = rows end
    for i = job and job.fuzzyIndex or 1, #records do
        if rows[i] and not (pass1Matched and pass1Matched[i]) then
            local rec = records[i]
            local hay = haystacks and haystacks[i] or rec.haystack or ""
            local result = RankSearchRecord(rec, context, currentPageKey, namedPageKey, fuzzyDistanceCache, hay)
            if result then results[#results + 1] = result end
        end
        if deadline and i % 8 == 0 and SearchIndexBuild.Due(deadline) then
            job.fuzzyIndex = i + 1
            return false
        end
    end
    if job then job.fuzzyIndex = #records + 1 end
    return true
end

--- The clause matcher leads with up to three rows it is sure of: the exact name or route it knows, a curated
--- answer (FAQ priority), or a row that has every typed word (in its label for a one-word query). Then the word
--- ranking, then the matcher's other rows. Vague queries, where the matcher is not sure, are ranked by words alone.
--- A query that names a frame opens shared rows on that frame and leaves out rows of a sibling group frame.
local MATCHER_LEAD = 3
local function MatcherLeads(rec, normalized, context, words)
    local clauses = context and context.clauses
    if rec.exactQueryHit or rec.labelNorm == normalized or rec.sourceLabelNorm == normalized then return true end
    if rec.matchScore and rec.score and rec.score > rec.matchScore then return true end
    local count = rec.queryClauseCount or 0
    if count == 0 or rec.missedClauses ~= 0 or rec.matchedClauses ~= count then return false end
    -- No row has every typed word (a compound such as "Lebensbalkenfarbe"): the matcher's full match is surer.
    if count >= 2 or not words.covered then return true end
    -- A companion module's row leads only when the query names its page ("font" alone means the frames' own).
    if rec.providerRow and not words.named[rec.key] then return false end
    -- "hide buffs": the label names the verb the matcher kept out of its clauses.
    for _, word in ipairs(context and context.actionWords or {}) do
        if NamesWholeWord(rec.labelNorm, word) then return true end
    end
    local clause = clauses and clauses[1]
    -- A longer label that only mentions the word ("Font of the timer text") competes in the word ranking.
    return clause ~= nil and (rec.labelNorm == clause.word or rec.labelNorm == clause.literal)
end

-- Section result: when three or more of the first eight results share one section ("player health text"), the
-- query fits that group rather than one row. One row names the section and its count right after the group's best
-- row; it opens that row's place, where the section's rows are on screen. `sectionMembers` lists the rows.
local SECTION_WINDOW, SECTION_MIN = 8, 3
function SearchIndexBuild.AddSectionRow(list)
    local groups, best = {}, nil
    for i = 1, math.min(#list, SECTION_WINDOW) do
        local rec = list[i]
        local hint = rec.hint
        if type(hint) == "string" and hint:find(">", 1, true) and rec.kind ~= "page" and rec.kind ~= "faq" then
            local id = rec.key .. "\031" .. hint
            local group = groups[id]
            if not group then group = { at = i, members = {}, labels = {}, distinct = 0 } groups[id] = group end
            group.members[#group.members + 1] = rec
            -- One setting on several group frames is the same row three times, not a section.
            if not group.labels[rec.label] then group.labels[rec.label], group.distinct = true, group.distinct + 1 end
        end
    end
    for _, group in pairs(groups) do
        if group.distinct >= SECTION_MIN and group.at <= 3 and (not best or group.at < best.at) then best = group end
    end
    if not best then return list end
    local first = best.members[1]
    -- Consume " > " from the left so a name can start or end with ">".
    local leaf, levels = first.hint:gsub(".- > ", "")
    if levels == 0 then return list end
    local row = setmetatable({ kind = "section", sectionMembers = best.members,
        label = M.Format("%s (%d settings)", leaf, #best.members) }, { __index = first })
    table.insert(list, best.at + 1, row)
    if #list > SEARCH_MAX_RESULTS then list[#list] = nil end
    return list
end

-- Repeated labels can fill the whole palette. Promote other controls that
-- explicitly name the same topic, preferring a new page and a new label.
-- Keep the original lead, folds and full result set.
local function VaryTopicResults(rows, normalized)
    if #rows <= 6 then return rows end
    local repeated
    for i = 1, 4 do
        local label, count = rows[i].labelNorm, 1
        for j = i + 1, 6 do
            if rows[j].labelNorm == label then count = count + 1 end
        end
        if count >= 3 then repeated = label break end
    end
    if not repeated then return rows end
    local topic = SearchData.TopicSubject(normalized)
    if not topic and queryFrames and queryFrames.topics then
        local subjects = QuestionSubjects(normalized)
        topic = subjects and subjects.topic
    end
    topic = topic or normalized
    if not NamesWholeWord(repeated, topic) then return rows end

    local labels, pages = {}, {}
    for i = 1, 6 do
        local row = rows[i]
        local incidentalAction = i > 1 and row.kind == "button" and row.labelNorm ~= topic and NamesWholeWord(row.labelNorm, topic)
        if incidentalAction or row.labelNorm == repeated and labels[repeated] then
            local nextPage, nextLabel
            for j = i + 1, #rows do
                local option = rows[j]
                local label = option.labelNorm
                -- Spell names ("Obsidian Scales") and actions ("Reset slots")
                -- can share words with a setting without being alternatives.
                if option.exactTarget and not option.noOpen and option.kind ~= "section" and option.kind ~= "button"
                    and NamesWholeWord(label, topic) then
                    if not pages[option.key] then
                        if not labels[label] then nextPage = j break end
                        if pages[row.key] and not nextPage then nextPage = j end
                    end
                    if not labels[label] and not nextLabel then nextLabel = j end
                end
            end
            local pick = nextPage or nextLabel
            if pick then
                row = table.remove(rows, pick)
                table.insert(rows, i, row)
            end
        end
        if row.labelNorm then labels[row.labelNorm] = true end
        if row.key then pages[row.key] = true end
    end
    return rows
end

function SearchIndexBuild.MergeWordResults(curated, query, context, job, deadline)
    local index = SEARCH_STATE.rank
    local normalized = NormalizeSearchText(SearchText.Utf8BytePrefix(query, 480))
    local words = index and index.records == SEARCH_STATE.records
        and Search.Rank.Search(index, normalized, SEARCH_MAX_RESULTS, job and deadline)
    if index and words == nil then return nil end
    if not words or #words == 0 then return curated end
    local ordered, used, fromMatcher = {}, {}, {}
    local function Add(rec)
        if rec and not used[rec] then used[rec] = true ordered[#ordered + 1] = rec end
    end
    for i = 1, #curated do fromMatcher[curated[i]] = true end
    for _, fold in pairs(curated.folds or {}) do
        for i = 1, #fold.members do fromMatcher[fold.members[i]] = true end
    end
    -- One broad word ("color") opens with the page of that name, then the settings called so.
    if words.broad and words.covered and words[1].kind == "page" and not normalized:find(" ", 1, true)
        and not (curated[1] and curated[1].exactQueryHit) then Add(words[1]) end
    -- Keep every exact caption ahead of partial word hits, even when more
    -- than three settings on different pages share the same visible name.
    -- A pinned part switch precedes the regular caption matches.
    local lead = MATCHER_LEAD
    if context and context.part and curated[1] and curated[1].exactQueryHit then lead = lead + 1 end
    for i = 1, #curated do
        local rec = curated[i]
        if i > lead then
            if rec.labelNorm ~= normalized and rec.sourceLabelNorm ~= normalized then break end
        elseif not MatcherLeads(rec, normalized, context, words) then break end
        Add(rec)
    end
    local scoped = context and (context.frameScope or context.rawSettingKey or context.part)
    for i = 1, #words do
        local rec = words[i]
        -- Shared rows keep ranking fields from older queries; the clause matcher did not rank this one now.
        if not fromMatcher[rec] then rec.exactQueryHit, rec.score, rec.matchedClauses, rec.missedClauses = false, 0, 0, 0 end
        -- The frame name is one of the query's words, so the ranking already favours its rows; a group row of
        -- another group frame (party on a raid query) is left out.
        local target = scoped and FrameTarget(rec, context)
        if target ~= false then Add(target and (target.projected or ScopedQueryResult(rec, target)) or rec) end
    end
    for i = 1, #curated do Add(curated[i]) end
    local controls = {}
    for i = 1, #ordered do
        local rec = ordered[i]
        if rec.kind ~= "section" and rec.kind ~= "page" and rec.kind ~= "faq" and rec.labelNorm and rec.labelNorm ~= "" then
            controls[(rec.key or "") .. "\031" .. rec.labelNorm] = true
        end
    end
    local deduped = {}
    for i = 1, #ordered do
        local rec = ordered[i]
        if not (rec.kind == "section" and not rec.sectionMembers
            and controls[(rec.key or "") .. "\031" .. (rec.labelNorm or "")]) then
            deduped[#deduped + 1] = rec
        end
    end
    local rows = SearchIndexBuild.AddSectionRow(SearchIndexBuild.Collect(deduped, context and context.part))
    if scoped or context and context.switchRequested then return rows end
    return VaryTopicResults(rows, normalized)
end

-- A complete breadcrumb and label identify a control even when every word
-- also names unrelated settings. Use only visible labels from this generation.
local function QualifiedResults(text)
    local captions, records = SEARCH_STATE.captions, SEARCH_STATE.records
    local matches
    for boundary in text:gmatch("() ") do
        local i = captions[text:sub(boundary + 1)]
        if i and i ~= true then
            local place = text:sub(1, boundary - 1)
            local branded = "msuf " .. place
            while i do
                local rec = records[i]
                -- hintNorm can also contain a translated section's extra search
                -- words. Only the displayed breadcrumb belongs in an exact path.
                local hint = NormalizeSearchText(rec.hint or "")
                local group = rec.groupNorm
                local exact = rec.exactTarget
                if exact and (exact.controlId or exact.settingKey) and (hint == place or hint == branded
                    or group and group ~= "" and hint == group .. " " .. place) then
                    matches = matches or {}
                    matches[#matches + 1] = rec
                end
                i = captions[i]
            end
        end
    end
    if not matches then return end
    -- Walk duplicate captions in menu order. Avoid ranking state from a previous query.
    for i = 1, math.floor(#matches / 2) do
        local j = #matches + 1 - i
        matches[i], matches[j] = matches[j], matches[i]
    end
    for _, rec in ipairs(matches) do
        rec.exactQueryHit, rec.score, rec.wordScore = true, 0, nil
        rec.matchedClauses, rec.missedClauses, rec.queryClauseCount = 1, 0, 1
    end
    return SearchIndexBuild.Collect(matches)
end

-- Give a direct answer and real destinations from this build. A query-specific
-- explanation must never leak onto a shared row, a later query or a new locale.
local function GuidedResults(query)
    local text = NormalizeSearchText(SearchText.Utf8BytePrefix(query, 480))
    local original = text
    local percent = query:find("%%")
    local subjects
    if SEARCH_STATE.captions[text] and text ~= "aggro" and text ~= "hp" and text ~= "health" and not percent then return end
    if text:find(" ", 1, true) then
        local qualified = QualifiedResults(text)
        if qualified then return qualified end
        subjects = QuestionSubjects(text)
        for i = 1, subjects and #subjects or 0 do
            qualified = QualifiedResults(subjects[i])
            if qualified then return qualified end
        end
    elseif MSUF.MenuSearchLocale then
        -- A single word can also be a full question in Chinese. Resolve
        -- native aliases on the first input, even without a word boundary.
        subjects = QuestionSubjects(text)
    end
    -- A qualified status caption opens that exact indicator, even when its
    -- translated label also names a broad feature such as threat.
    if percent then
        if StatusTarget(original) then return end
        text = NormalizeSearchText((SearchText.Utf8BytePrefix(query, 480):gsub("%%", " percent ")))
    end
    local topics = SearchData.TopicChoices(text, subjects and subjects.topic, queryFrames and queryFrames.topics)
    if topics then
        local available, rows = SEARCH_STATE.settingKeys.guides, {}
        for i = 1, #topics do
            local row = available[topics[i]]
            if row then rows[#rows + 1] = row end
        end
        if #rows > 0 then return SearchIndexBuild.Collect(rows) end
    end
    local subject = SearchData.QuestionWords(text)
    local choices, first = SearchData.FeatureQuestion(subject)
    if not choices then
        if subject == text or SEARCH_STATE.captions[original] or ExactQueryTarget(original) then return end
        -- A question around an exact localized caption still belongs to that
        -- caption. Only use the translated words as a fallback for free text.
        for _, candidate in ipairs(subjects or EMPTY_SEARCH_RECORDS) do
            if SEARCH_STATE.captions[candidate] or KnownQueryTarget(candidate) then return end
        end
        -- A partial translation can erase a provider phrase or a unit
        -- qualifier. Only replace it when the whole subject has a route.
        if questionPages[subject] or KnownQueryTarget(subject) or SearchData.RequestSubject(subject) then return nil, subject end
        return
    end
    local available = SEARCH_STATE.settingKeys.guides
    if first == "resurrection" and not available.resurrection then first = "lust" end
    if first == "percent" and not available.percent then first = "platePercent" end
    local lead = available[first]
    if not lead then
        if first == "warning" or choices[1] == "pulse" then return {} end
        return
    end
    local answer
    if first == "border" and available.color then
        answer = M.Tr("Choose when the frame border shows aggro. You can also change the border color.")
    elseif first == "pulse" then answer = M.Tr("Turn this on to flash the spell icon in the middle of the screen when its cooldown ends.")
    elseif first == "sound" then answer = M.Tr("Choose a spell, then pick the sound to play when it is ready again.")
    elseif first == "light" then answer = M.Tr("Turn this on to highlight the icon while the spell is ready.") end
    local result = CopySearchResult(lead)
    result.answer, result.exactQueryHit = answer or lead.answer, true
    local rows = { result }
    for i = 1, #choices do
        local row = available[choices[i]]
        if row and row ~= lead then rows[#rows + 1] = row end
    end
    if choices[1] ~= "border" and choices[1] ~= "pulse" then return SearchIndexBuild.Collect(rows) end
    -- Include more detailed controls, including settings added by later
    -- providers. Only keep rows that actually name the feature.
    local threat = choices[1] == "border"
    local related = Search.Rank.Search(SEARCH_STATE.rank, threat and "aggro threat" or "ready pulse", SEARCH_MAX_RESULTS)
    for _, rec in ipairs(related) do
        local key = rec.exactTarget and rec.exactTarget.settingKey
        if key and not SearchData.GuideNames[key] then
            local lower = key:lower()
            local title = rec.sourceLabelNorm or rec.labelNorm or ""
            if threat and (title:find("aggro", 1, true) or title:find("threat", 1, true)
                or lower:find("threat", 1, true) and rec.kind ~= "button")
                or not threat and rec.key == "suite_cooldownManager" and (lower:find("pulse", 1, true) or lower:find("ready", 1, true)) then
                rows[#rows + 1] = rec
            end
        end
    end
    return SearchIndexBuild.Collect(rows)
end

function SearchPages(query, job, deadline)
    local input = query
    query = TrimText(query)
    if SearchCombatLocked() or SearchMenuClosed() then
        CancelSearchBackgroundIndex()
        return EMPTY_SEARCH_RECORDS
    end
    if SearchText.QueryLength(query) < MIN_SEARCH_QUERY_LEN then return EMPTY_SEARCH_RECORDS end
    -- A sliced request has a fixed snapshot. Explicit invalidations abort by
    -- generation; polling-only providers are checked at entry and publication.
    local records = job and job.context and SEARCH_STATE.records or GetSearchRecords()
    if SEARCH_STATE.recordsDirty or not SEARCH_STATE.records or not SEARCH_STATE.recordsReady then
        if not SEARCH_STATE.request then ScheduleSearchInputQuery(nil, query, false) end
        if job then return nil end
        return EMPTY_SEARCH_RECORDS
    end
    if not job then
        local request = SEARCH_STATE.request
        -- Direct searches update the same record scores as the sliced scorer.
        -- A partial scan must restart before those scores reach its sort.
        if request and request.job and request.job.index > 1 then request.job = nil end
    end
    -- Keep the same originating page throughout a sliced query.
    local currentPageKey = M.activeKey == "search" and M.searchReturnKey or M.activeKey
    if job then currentPageKey = job.sourcePage end
    if currentPageKey == "home" or currentPageKey == "search" then currentPageKey = nil end
    local context = job and job.context
    if not context then
        local cached = SearchIndexBuild.ReuseResults(input, currentPageKey)
        if cached then return Search.AddEditResult(input, SearchIndexBuild.ApplyFolds(cached), SEARCH_MAX_RESULTS) end
        local guided, subject = GuidedResults(query)
        if guided then
            SearchIndexBuild.RememberResults(input, currentPageKey, guided)
            return SearchIndexBuild.ApplyFolds(guided)
        end
        context = SearchIndexBuild.QueryContext(subject or query)
        local page = subject and questionPages[subject]
        if page then context.exactQueryTarget = { pageKey = page } end
        if job then
            job.context = context
            if deadline and SearchIndexBuild.Due(deadline) then return nil end
        end
    end
    if context.captionSubjects then
        context = ResolveCaptionContext(context, records, job, deadline)
        if not context then return nil end
    end
    if context.empty then return Search.AddEditResult(input, EMPTY_SEARCH_RECORDS, SEARCH_MAX_RESULTS) end
    local curated = job and job.rankCurated
    if not curated then
        local normalized = context.normalized
        local results = job and job.results or {}
        local namedPageKey = SearchNaming.Page(normalized)
        local pass1Matched = job and job.pass1Matched
        if not pass1Matched and context.hasFuzzyClause then
            pass1Matched = {}
            if job then job.pass1Matched = pass1Matched end
        end
        if not (job and job.fuzzyPass) then
            if (job and job.index or 1) <= #records then
                if not SearchIndexBuild.ScanExact(records, context, currentPageKey, namedPageKey, results, pass1Matched, job, deadline) then
                    return nil
                end
            end
            if #results == 0 and not (job and job.compound) then
                local earlyRetry = SearchIndexBuild.CompoundRetry(context, EMPTY_SEARCH_RECORDS, job, currentPageKey)
                if earlyRetry then return SearchPages(input, earlyRetry, deadline) end
            end
            if SearchIndexBuild.NeedsFuzzyPass(context, results) then
                if job then
                    job.fuzzyPass = true
                    job.fuzzyIndex = job.fuzzyIndex or 1
                    if deadline and SearchIndexBuild.Due(deadline) then return nil end
                end
                local fuzzyDistanceCache = job and job.fuzzy or {}
                if not SearchIndexBuild.ScanFuzzy(records, context, currentPageKey, namedPageKey, results, pass1Matched, fuzzyDistanceCache, job, deadline) then
                    return nil
                end
            end
        else
            local fuzzyDistanceCache = job and job.fuzzy or {}
            if not SearchIndexBuild.ScanFuzzy(records, context, currentPageKey, namedPageKey, results, pass1Matched, fuzzyDistanceCache, job, deadline) then
                return nil
            end
        end
        curated = CurateSearchResults(results, context.supportQuestion and not context.genericLocationQuestion,
            normalized, job, deadline, context.part)
        if not curated then return nil end
        local retry = SearchIndexBuild.CompoundRetry(context, curated, job, currentPageKey)
        if retry then return SearchPages(input, retry, deadline) end
        if #curated == 0 and job and job.fallback then curated = job.fallback end
    end
    -- A battle resurrection request is specific to the shared charge display.
    -- Do not offer the combat clock or battleground fonts if it is unavailable.
    local ranked = SearchIndexBuild.MergeWordResults(curated, context.numberedPart or query, context, job, deadline)
    if not ranked then
        job.rankCurated = curated
        return nil
    end
    if job and job.serial then
        RefreshProviderContexts()
        if job.serial ~= SEARCH_STATE.dirtySerial then return nil end
    end
    curated = ranked
    local exact = context.exactQueryTarget
    if exact and exact.settingKey == "msufsuite.battleRes.enabled" and not (curated[1] and curated[1].exactQueryHit) then
        curated = {}
    end
    SearchIndexBuild.RememberResults(input, currentPageKey, curated)
    return Search.AddEditResult(input, SearchIndexBuild.ApplyFolds(curated), SEARCH_MAX_RESULTS)
end

SetSearchResults = function(results, query)
    M.searchResults = results or {}
    M.searchResultsQuery = query or ""
end

local function ShowSearchPageForQuery(query)
    query = TrimText(query)
    if query ~= "" and M.activeKey ~= "search" then
        M.searchReturnKey = M.activeKey or M.searchReturnKey or "home"
    end
    if query ~= "" then
        Search._Render.ShowSearchPage()
    elseif M.activeKey == "search" then
        if not M.CancelPageSearch() then M.SelectPage(M.searchReturnKey or "home") end
    end
end

RunSearchInputQuery = function(query, openPage)
    if SearchCombatLocked() or SearchMenuClosed() then
        CancelSearchBackgroundIndex()
        if TrimText(query) == "" then
            M.searchQuery = ""
            M.searchResultsPending = nil
            SEARCH_STATE.request = nil
            SetSearchResults(nil, "")
        end
        return
    end
    query = TrimText(query)
    if query == "" or SearchText.QueryLength(query) < MIN_SEARCH_QUERY_LEN then
        CancelSearchBackgroundIndex(true)
    end
    M.searchQuery = query
    M.searchResultsPending = nil

    if query == "" then
        SEARCH_STATE.request = nil
        SetSearchResults(nil, "")
        if openPage then ShowSearchPageForQuery(query)
        elseif M.activeKey == "search" then Search._Render.ShowSearchPage() end
        return
    end

    if SearchText.QueryLength(query) < MIN_SEARCH_QUERY_LEN then
        SEARCH_STATE.request = nil
        SetSearchResults(nil, query)
        if openPage then ShowSearchPageForQuery(query)
        elseif M.activeKey == "search" then Search._Render.ShowSearchPage() end
        return
    end

    ScheduleSearchInputQuery(nil, query, openPage)
end

ScheduleSearchInputQuery = function(searchBox, query, openPage, onComplete, submitted)
    if SearchCombatLocked() or SearchMenuClosed() then
        CancelSearchBackgroundIndex()
        return
    end
    query = TrimText(query)
    openPage = openPage == true
    local sourcePage = M.activeKey == "search" and M.searchReturnKey or M.activeKey
    local pending = SEARCH_STATE.request
    if searchBox and pending and pending.serial == SEARCH_STATE.inputSerial and pending.box == searchBox
        and pending.query == query and pending.sourcePage == sourcePage and pending.openPage == openPage then
        if not submitted then
            pending.onComplete, pending.submitted = onComplete, nil
            return
        end
        if pending.submitted then return end
        if pending.delay then pending.delay:Cancel() pending.delay = nil end
        pending.onComplete, pending.submitted, pending.debounced = onComplete, true, true
        SearchIndexBuild.Queue()
        return
    end
    SEARCH_STATE.watched = nil
    if pending and pending.delay then pending.delay:Cancel() end
    SEARCH_STATE.inputSerial = SEARCH_STATE.inputSerial + 1
    local serial = SEARCH_STATE.inputSerial

    M.searchQuery = query

    if query == "" or SearchCombatLocked() or SearchText.QueryLength(query) < MIN_SEARCH_QUERY_LEN then
        RunSearchInputQuery(query, openPage)
        if type(onComplete) == "function" then onComplete(query) end
        return
    end

    M.searchResultsPending = true
    M.searchResults = {}
    M.searchResultsQuery = query
    if openPage or M.activeKey == "search" then
        ShowSearchPageForQuery(query)
    end

    local ready = submitted or not searchBox or SearchIndexBuild.FindRecent(query, sourcePage) ~= nil
    local request = { serial = serial, query = query, openPage = openPage, box = searchBox, onComplete = onComplete,
        sourcePage = sourcePage, submitted = submitted, debounced = ready }
    SEARCH_STATE.request = request
    if ready or not SEARCH_STATE.recordsReady then SearchIndexBuild.Queue() end
    if not ready then
        request.delay = C_Timer.After(SEARCH_INPUT_DEBOUNCE_SEC, function()
            request.delay = nil
            if SEARCH_STATE.request ~= request or serial ~= SEARCH_STATE.inputSerial or request.debounced then return end
            request.debounced = true
            SearchIndexBuild.Queue()
            -- A mover is already known before any provider finishes. The palette
            -- can offer it without publishing partial results to other consumers.
            local palette = searchBox._msuf2SearchPalette
            if palette and palette:IsShown() and palette.query == query and not SEARCH_STATE.recordsReady then
                local preview = Search.AddEditResult(query, EMPTY_SEARCH_RECORDS, 1)
                if preview[1] then palette:Refresh(query, true, preview) end
            end
        end)
    end
end

local function OpenSearchResults(query)
    ScheduleSearchInputQuery(nil, query, true)
end

Search._RoutingContext = {
    M = M,
    NormalizeSearchText = NormalizeSearchText,
    BuildSearchQueryClauses = BuildSearchQueryClauses,
    BuildSearchTokenList = BuildSearchTokenList,
    SearchEditDistanceWithin = SearchEditDistanceWithin,
    SearchCombatLocked = SearchCombatLocked,
    ContentWidth = ContentWidth,
    ContentHeight = ContentHeight,
    DASHBOARD_ROUTE_RECOVERY = DASHBOARD_ROUTE_RECOVERY,
    DASHBOARD_ROUTE_SCALING = DASHBOARD_ROUTE_SCALING,
    DASHBOARD_ROUTE_CHANGELOG = DASHBOARD_ROUTE_CHANGELOG,
}

local function OpenSearchTarget(...)
    local routing = Search._RoutingAPI
    if routing and routing.OpenSearchTarget then return routing.OpenSearchTarget(...) end
end

Search._RenderContext = {
    M = M,
    W = W,
    T = T,
    TrimText = TrimText,
    SearchCombatLocked = SearchCombatLocked,
    NormalizeSearchText = NormalizeSearchText,
    MIN_SEARCH_QUERY_LEN = MIN_SEARCH_QUERY_LEN,
    QueryLength = SearchText.QueryLength,
    SearchPages = SearchPages,
    SEARCH_STATE = SEARCH_STATE,
    SEARCH_MAX_RESULTS = SEARCH_MAX_RESULTS,
    SEARCH_VISIBLE_RESULTS = SEARCH_VISIBLE_RESULTS,
    CONTROL_KIND_LABEL = CONTROL_KIND_LABEL,
    FormatBreadcrumb = Search.FormatBreadcrumb,
    ShortLabel = ShortLabel,
    ShortPath = Search.Text.ShortPath,
    OpenSearchTarget = OpenSearchTarget,
    OpenSearchResults = OpenSearchResults,
    ContentHeight = ContentHeight,
}

Search._CoreAPI = {
    BumpSearchInputSerial = function()
        SEARCH_STATE.inputSerial = SEARCH_STATE.inputSerial + 1
    end,
    CancelSearchBackgroundIndex = CancelSearchBackgroundIndex,
    ClearSearchLocaleCaches = ClearSearchLocaleCaches,
    ClearSearchRegistryPage = ClearSearchRegistryPage,
    MarkSearchIndexDirty = MarkSearchIndexDirty,
    OpenSearchResults = OpenSearchResults,
    OpenSearchTarget = OpenSearchTarget,
    RefreshSearchResultsPage = RefreshSearchResultsPage,
    RefreshSearchPlaceholder = RefreshSearchPlaceholder,
    RunSearchInputQuery = RunSearchInputQuery,
    ScheduleSearchInputQuery = ScheduleSearchInputQuery,
    SearchBoxHasText = SearchBoxHasText,
    SearchPages = SearchPages,
    GetSearchRecords = GetSearchRecords,
    WarmSearchIndex = function()
        if SearchCombatLocked() or SearchMenuClosed() then return false end
        if SEARCH_STATE.recordsReady and not SEARCH_STATE.recordsDirty then return true end
        SearchIndexBuild.Queue()
        return true
    end,
    WhenIndexReady = function(callback)
        if SearchCombatLocked() or SearchMenuClosed() then return false end
        if SEARCH_STATE.recordsReady and not SEARCH_STATE.recordsDirty then callback() return true end
        local callbacks = SEARCH_STATE.readyCallbacks or {}
        SEARCH_STATE.readyCallbacks = callbacks
        callbacks[#callbacks + 1] = callback
        SearchIndexBuild.Queue()
        return true
    end,
    IsSearchPageAvailable = IsSearchPageAvailable,
    GetFAQRecords = GetFAQRecords,
    GetSearchProviderCache = function() return SEARCH_STATE.providerCache end,
    SearchPlaceholderText = SearchPlaceholderText,
    ShortLabel = ShortLabel,
    TrimText = TrimText,
    UpdateSearchPlaceholder = UpdateSearchPlaceholder,
}
if type(MSUF.RegisterLocaleCallback) == "function" then
    MSUF.RegisterLocaleCallback("MSUF2_Menu2_Search", function()
        SEARCH_STATE.localeKey = nil
        ClearSearchLocaleCaches()
        MarkSearchIndexDirty()
        if M.activeKey == "search" and not SEARCH_STATE.request then RefreshSearchResultsPage() end
    end)
end

-- A closed menu keeps nothing of the search (measured in docs/search-memory-budget.md), and nothing here runs while
-- the menu is closed.
M.MenuRuntime:SetQuiesceSettler("search-cache", function()
    CancelSearchBackgroundIndex()
    M.searchResults, M.searchResultsQuery = nil, nil
    if Search.ReleaseSwitchRows then Search.ReleaseSwitchRows() end
    if Search._Render then Search._Render.ReleaseResults() end
    ClearSearchLocaleCaches()
    SEARCH_STATE.records, SEARCH_STATE.pageNames = nil, nil
    SEARCH_STATE.haystacks, SEARCH_STATE.labelNorms, SEARCH_STATE.captions = nil, nil, nil
    SEARCH_STATE.settingKeys = nil
    SEARCH_STATE.searchableText, SEARCH_STATE.searchableTextCount = {}, 0
    SEARCH_STATE.aliasTypoCache, SEARCH_STATE.aliasTypoCount = {}, 0
    SEARCH_STATE.aliasTypoKeys, SEARCH_STATE.aliasTypoKeyLengths = nil, nil
    SearchProviders.ReleaseStaticRows()
    SearchText.ReleaseQueryCaches()
    SEARCH_STATE.multiWordAliases, SEARCH_STATE.queryCompounds, SEARCH_STATE.queryEquivalents = nil, nil, nil
    exactQueryTargets, queryFrames, queryLocale = nil, nil, nil
    scopeWords, scopeIds, scopeLocale = nil, nil, nil
    SearchData.ClearNaturalQueryCache()
    Search.StaticIndex.ClearCache()
    Search.Rank.ReleaseCaches()
    SEARCH_STATE.rank = nil
    MarkSearchIndexDirty()
end)

Parts.SearchIndexBuild = SearchIndexBuild

-- Complete forward bindings once; gameplay closures keep direct local calls.
Parts.Bind3()
MSUF.SearchIndexParts = nil
