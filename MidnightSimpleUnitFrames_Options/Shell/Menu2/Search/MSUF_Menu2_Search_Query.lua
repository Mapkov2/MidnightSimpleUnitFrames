-- Search lexicon, query clauses, fuzzy matching and ranking.
local _, MSUF = ...
local Parts = MSUF.SearchIndexParts
local AddSearchText = Parts.AddSearchText
local EMPTY_SEARCH_RECORDS = Parts.EMPTY_SEARCH_RECORDS
local M = Parts.M
local NormalizeSearchText = Parts.NormalizeSearchText
local SEARCH_BLIZZARD_DISPEL_KEYWORDS = Parts.SEARCH_BLIZZARD_DISPEL_KEYWORDS
local SEARCH_DASHBOARD_CHANGELOG_KEYWORDS = Parts.SEARCH_DASHBOARD_CHANGELOG_KEYWORDS
local SEARCH_DASHBOARD_RECOVERY_KEYWORDS = Parts.SEARCH_DASHBOARD_RECOVERY_KEYWORDS
local SEARCH_DASHBOARD_SCALING_KEYWORDS = Parts.SEARCH_DASHBOARD_SCALING_KEYWORDS
local SEARCH_DASHBOARD_SUPPORT_KEYWORDS = Parts.SEARCH_DASHBOARD_SUPPORT_KEYWORDS
local SEARCH_DASHBOARD_HOMEPAGE_KEYWORDS = Parts.SEARCH_DASHBOARD_HOMEPAGE_KEYWORDS
local SEARCH_DEBUFF_STRIPE_KEYWORDS = Parts.SEARCH_DEBUFF_STRIPE_KEYWORDS
local SEARCH_DISPEL_DEBUFF_KEYWORDS = Parts.SEARCH_DISPEL_DEBUFF_KEYWORDS
local SEARCH_DISPEL_OVERLAY_KEYWORDS = Parts.SEARCH_DISPEL_OVERLAY_KEYWORDS
local SEARCH_HIGHLIGHT_BORDER_KEYWORDS = Parts.SEARCH_HIGHLIGHT_BORDER_KEYWORDS
local SEARCH_MAX_QUERY_CLAUSES = Parts.SEARCH_MAX_QUERY_CLAUSES
local SEARCH_MAX_RAW_WORDS = Parts.SEARCH_MAX_RAW_WORDS
local SEARCH_MAX_RECORD_TOKENS = Parts.SEARCH_MAX_RECORD_TOKENS
local SEARCH_MAX_TERMS_PER_CLAUSE = Parts.SEARCH_MAX_TERMS_PER_CLAUSE
local SEARCH_QUERY_ALIASES = Parts.SEARCH_QUERY_ALIASES
local SEARCH_QUERY_SOFT_STOP_WORDS = Parts.SEARCH_QUERY_SOFT_STOP_WORDS
local SEARCH_STATE = Parts.SEARCH_STATE
local SEARCH_STOP_WORDS = Parts.SEARCH_STOP_WORDS
local SEARCH_UNIT_AURA_DISPEL_KEYWORDS = Parts.SEARCH_UNIT_AURA_DISPEL_KEYWORDS
local SearchData = Parts.SearchData
local SearchText = Parts.SearchText
local byte = Parts.byte
-- Locale dictionaries use natural spellings. Fold their keys exactly like
-- input so accents/case never turn grammar into an unmatched required clause.
-- Built on the first visible, out-of-combat query, and again after a source
-- dictionary gains or replaces a key (a companion addon may add words after
-- that query; QUERY_ALIASES lists are shared/immutable, so replace the key with
-- a new table rather than mutating it in place) or M.InvalidateSearchLexicon().
-- The SearchData source tables stay intact.
local LEXICON_SOURCES = { stop = SEARCH_STOP_WORDS, soft = SEARCH_QUERY_SOFT_STOP_WORDS, aliases = SEARCH_QUERY_ALIASES }
local searchLexiconReady = false
local compactQueryKeys
function M.InvalidateSearchLexicon()
    searchLexiconReady, LEXICON_SOURCES.job = false, nil
    SEARCH_STATE.recordsReady = false
    SEARCH_STATE.dirtySerial = SEARCH_STATE.dirtySerial + 1
    if SEARCH_STATE.watched then Parts.SearchIndexBuild.WakeInput() end
end
LEXICON_SOURCES.watch = { __newindex = function(dictionary, key, value)
    rawset(dictionary, key, value)
    M.InvalidateSearchLexicon()
end }
if getmetatable(LEXICON_SOURCES.stop) == nil then setmetatable(LEXICON_SOURCES.stop, LEXICON_SOURCES.watch) end
if getmetatable(LEXICON_SOURCES.soft) == nil then setmetatable(LEXICON_SOURCES.soft, LEXICON_SOURCES.watch) end
local aliasMeta = getmetatable(LEXICON_SOURCES.aliases)
local writeAlias = aliasMeta.__newindex
aliasMeta.__newindex = function(dictionary, key, value)
    writeAlias(dictionary, key, value)
    M.InvalidateSearchLexicon()
end
local function EnsureSearchLexicon(deadline)
    if searchLexiconReady then return true end
    if not SearchData.EnsureQueryAliases(deadline) then return false end
    local job = LEXICON_SOURCES.job
    if not job then
        job = { phase = 1, stop = {}, soft = {}, keys = {}, aliases = {}, seen = {}, multiWord = {} }
        LEXICON_SOURCES.job = job
    end
    local function Due() return deadline and debugprofilestop() >= deadline end
    local function FoldFlags(source, result)
        local key, value = next(source, job.key)
        while key ~= nil do
            local folded = NormalizeSearchText(key)
            if folded ~= "" then result[folded] = value end
            job.key = key
            if Due() then return false end
            key, value = next(source, key)
        end
        job.key = nil
        return true
    end
    if job.phase == 1 then
        if not FoldFlags(LEXICON_SOURCES.stop, job.stop) then return false end
        job.phase = 2
    end
    if job.phase == 2 then
        if not FoldFlags(LEXICON_SOURCES.soft, job.soft) then return false end
        for key in pairs(LEXICON_SOURCES.aliases) do job.keys[#job.keys + 1] = key end
        table.sort(job.keys)
        job.phase, job.index = 3, 1
    end
    if job.phase == 3 then
        for i = job.index, #job.keys do
            local key = job.keys[i]
            local folded = NormalizeSearchText(key)
            if folded ~= "" then
                local terms = job.aliases[folded]
                if not terms then terms = {} job.aliases[folded], job.seen[folded] = terms, {} end
                local seen = job.seen[folded]
                for _, term in ipairs(LEXICON_SOURCES.aliases[key]) do
                    term = NormalizeSearchText(term)
                    if term ~= "" and not seen[term] then terms[#terms + 1], seen[term] = term, true end
                end
            end
            if Due() then job.index = i + 1 return false end
        end
        job.phase = 4
    end
    if job.phase == 4 then
        local folded = next(job.aliases, job.key)
        while folded ~= nil do
            if folded:find(" ", 1, true) then
                local words = {}
                for word in folded:gmatch("%S+") do words[#words + 1] = word end
                local bucket = job.multiWord[words[1]] or {}
                job.multiWord[words[1]] = bucket
                bucket[#bucket + 1] = { key = folded, words = words }
            end
            job.key = folded
            if Due() then return false end
            folded = next(job.aliases, folded)
        end
    end
    for _, bucket in pairs(job.multiWord) do
        table.sort(bucket, function(a, b) return #a.words == #b.words and a.key < b.key or #a.words > #b.words end)
    end
    SEARCH_STOP_WORDS, SEARCH_QUERY_SOFT_STOP_WORDS, SEARCH_QUERY_ALIASES = job.stop, job.soft, job.aliases
    SEARCH_STATE.multiWordAliases = job.multiWord
    local compounds = {}
    for source, expanded in pairs(SearchData.QUERY_COMPOUNDS or EMPTY_SEARCH_RECORDS) do
        source, expanded = NormalizeSearchText(source), NormalizeSearchText(expanded)
        if source ~= "" and source ~= expanded then compounds[#compounds + 1] = { source, expanded } end
    end
    table.sort(compounds, function(a, b) return #a[1] == #b[1] and a[1] < b[1] or #a[1] > #b[1] end)
    SEARCH_STATE.queryCompounds = compounds
    local equivalents = {}
    for source, target in pairs(SearchData.QUERY_EQUIVALENTS or EMPTY_SEARCH_RECORDS) do
        source, target = NormalizeSearchText(source), NormalizeSearchText(target)
        if source ~= "" and target ~= "" and source ~= target then equivalents[source] = target end
    end
    SEARCH_STATE.queryEquivalents = equivalents
    compactQueryKeys = nil
    SEARCH_STATE.aliasTypoKeys, SEARCH_STATE.aliasTypoKeyLengths = nil, nil
    SEARCH_STATE.aliasTypoCache, SEARCH_STATE.aliasTypoCount = {}, 0
    SEARCH_STATE.queryClauseCacheNorm, SEARCH_STATE.queryClauseCacheClauses = nil, nil
    SEARCH_STATE.lexiconGeneration = (SEARCH_STATE.lexiconGeneration or 0) + 1
    searchLexiconReady, LEXICON_SOURCES.job = true, nil
    return true
end

local function SearchIgnoreQueryWord(word)
    return SEARCH_STOP_WORDS[word] or SEARCH_QUERY_SOFT_STOP_WORDS[word]
end

local function SearchKeywordList(...)
    local out = {}
    for i = 1, select("#", ...) do
        local list = select(i, ...)
        if type(list) == "table" then
            for k = 1, #list do out[#out + 1] = list[k] end
        elseif type(list) == "string" and list:find("|", 1, true) then
            for keyword in list:gmatch("[^|]+") do out[#out + 1] = keyword end
        elseif list then
            out[#out + 1] = list
        end
    end
    return out
end

local SEARCH_PAGE_LOCALIZED_KEYWORDS = {}

local function AppendSearchKeywords(pageKey, list)
    if not (pageKey and type(list) == "table" and #list > 0) then return end
    local pageList = SEARCH_PAGE_LOCALIZED_KEYWORDS[pageKey]
    if not pageList then
        pageList = {}
        SEARCH_PAGE_LOCALIZED_KEYWORDS[pageKey] = pageList
    end
    for i = 1, #list do pageList[#pageList + 1] = list[i] end
end

local function AddPageLocalizedSearchKeywords(parts, pageKey)
    -- The transfer picker and its switches are built lazily inside the Profiles card.
    if pageKey == "profiles" then
        AddSearchText(parts, "Macros only")
        AddSearchText(parts, "Include general macros")
        AddSearchText(parts, "Include character macros")
        local profiles = MSUF.SuiteLink.Profiles()
        if profiles and profiles.CaptureBindings and profiles.Available() then
            AddSearchText(parts, "Key bindings only")
            AddSearchText(parts, "Include action bar key bindings")
        end
    end
    local list = SEARCH_PAGE_LOCALIZED_KEYWORDS[pageKey]
    if type(list) ~= "table" then return end
    for i = 1, #list do AddSearchText(parts, list[i]) end
end

-- Loops at chunk level would hold their control variables as chunk locals
-- (the chunk has a local budget), so each table fill runs in a function.
local function AppendPageKeywordRows(rows)
    for _, row in ipairs(rows) do
        for i = 2, #row do AppendSearchKeywords(row[1], row[i]) end
    end
end
AppendPageKeywordRows({
    { "gf_bars", SEARCH_DISPEL_OVERLAY_KEYWORDS, SEARCH_DEBUFF_STRIPE_KEYWORDS },
    { "gf_auras", SEARCH_DISPEL_DEBUFF_KEYWORDS, SEARCH_BLIZZARD_DISPEL_KEYWORDS },
    { "gf_indicators", SEARCH_DISPEL_DEBUFF_KEYWORDS, SEARCH_HIGHLIGHT_BORDER_KEYWORDS },
    { "opt_bars", SEARCH_HIGHLIGHT_BORDER_KEYWORDS, SEARCH_DISPEL_DEBUFF_KEYWORDS, SEARCH_DISPEL_OVERLAY_KEYWORDS },
    { "uf_player", SEARCH_UNIT_AURA_DISPEL_KEYWORDS, SEARCH_DISPEL_DEBUFF_KEYWORDS },
    { "uf_target", SEARCH_UNIT_AURA_DISPEL_KEYWORDS, SEARCH_DISPEL_DEBUFF_KEYWORDS },
    { "uf_focus", SEARCH_UNIT_AURA_DISPEL_KEYWORDS, SEARCH_DISPEL_DEBUFF_KEYWORDS },
    { "uf_boss", SEARCH_UNIT_AURA_DISPEL_KEYWORDS, SEARCH_DISPEL_DEBUFF_KEYWORDS },
    { "uf_arena", SEARCH_UNIT_AURA_DISPEL_KEYWORDS, SEARCH_DISPEL_DEBUFF_KEYWORDS },
    { "home", SEARCH_DASHBOARD_RECOVERY_KEYWORDS, SEARCH_DASHBOARD_SUPPORT_KEYWORDS, SEARCH_DASHBOARD_HOMEPAGE_KEYWORDS, SEARCH_DASHBOARD_SCALING_KEYWORDS },
    { "changelog", SEARCH_DASHBOARD_CHANGELOG_KEYWORDS },
})

local DASHBOARD_ROUTE_RECOVERY = { state = { dashboardRecoveryOpen = true } }
local DASHBOARD_ROUTE_SCALING = { state = { dashboardScalingOpen = true } }
local DASHBOARD_ROUTE_CHANGELOG = { state = { dashboardChangelogOpen = true } }

--- allowSoftStop keeps words like "enable"/"visible"/"off" usable as search terms.
--- They are normally dropped because they are filler in a sentence, but they are
--- also real control labels, and a query made only of them must not collapse.
--- "all" keeps the hard stop words too, for labels made only of them ("To", "Aus").
local function AddSearchTermUnique(list, seen, term, allowSoftStop)
    if #list >= SEARCH_MAX_TERMS_PER_CLAUSE then return end
    term = NormalizeSearchText(term)
    if term == "" or seen[term] then return end
    if allowSoftStop then
        if allowSoftStop ~= "all" and SEARCH_STOP_WORDS[term] then return end
    elseif SearchIgnoreQueryWord(term) then
        return
    end
    seen[term] = true
    list[#list + 1] = term
end

-- Compact CJK text has no whitespace. Use the finite translated concept
-- vocabulary, longest term first, and preserve unknown runs as normal terms.
-- This is query-only and bounded by the input/word limits.
-- Keys are bucketed by their first character in that global order, so each
-- position only compares the keys that can start there (compactQueryKeys is
-- declared with the lexicon, which drops it on every rebuild).
local function UTF8LeadLength(first)
    return first >= 240 and 4 or (first >= 224 and 3 or (first >= 192 and 2 or 1))
end
local function CompactQueryKeys()
    if compactQueryKeys then return compactQueryKeys end
    local keys, seen = {}, {}
    for _, dictionary in ipairs({ SEARCH_QUERY_ALIASES, SEARCH_STOP_WORDS, SEARCH_QUERY_SOFT_STOP_WORDS }) do
        for key in pairs(dictionary) do
            if key:find("[\227-\237][\128-\191][\128-\191]") and not seen[key] then
                seen[key] = true
                keys[#keys + 1] = key
            end
        end
    end
    table.sort(keys, function(a, b) return #a == #b and a < b or #a > #b end)
    -- A key shorter than its own first character (malformed UTF-8) keeps the
    -- any-position comparison; rank decides between it and a bucket key.
    local byLead, short, rank = {}, {}, {}
    for i = 1, #keys do
        local key = keys[i]
        rank[key] = i
        local leadLength = UTF8LeadLength(byte(key, 1))
        if #key < leadLength then
            short[#short + 1] = key
        else
            local lead = key:sub(1, leadLength)
            local bucket = byLead[lead]
            if not bucket then
                bucket = {}
                byLead[lead] = bucket
            end
            bucket[#bucket + 1] = key
        end
    end
    compactQueryKeys = { byLead = byLead, short = short, rank = rank }
    return compactQueryKeys
end
local function CompactKeyAt(compact, word, index)
    local found
    local bucket = compact.byLead[word:sub(index, index + UTF8LeadLength(byte(word, index)) - 1)]
    if bucket then
        for k = 1, #bucket do
            local key = bucket[k]
            if word:sub(index, index + #key - 1) == key then
                found = key
                break
            end
        end
    end
    local short = compact.short
    for k = 1, #short do
        local key = short[k]
        if word:sub(index, index + #key - 1) == key then
            if not found or compact.rank[key] < compact.rank[found] then found = key end
            break
        end
    end
    return found
end
local function SearchRawWords(normalized, allowSoftStop)
    for _, compound in ipairs(SEARCH_STATE.queryCompounds or EMPTY_SEARCH_RECORDS) do
        local offset = 1
        while true do
            local first, last = normalized:find(compound[1], offset, true)
            if not first then break end
            normalized = normalized:sub(1, first - 1) .. compound[2] .. normalized:sub(last + 1)
            offset = first + #compound[2]
        end
    end
    local raw = {}
    local function Add(word)
        local ignored
        if allowSoftStop then ignored = allowSoftStop ~= "all" and SEARCH_STOP_WORDS[word] else ignored = SearchIgnoreQueryWord(word) end
        if not ignored and word ~= "" and #raw < SEARCH_MAX_RAW_WORDS then raw[#raw + 1] = word end
    end
    local words = {}
    for word in tostring(normalized or ""):gmatch("%S+") do words[#words + 1] = word end
    local multiWord = SEARCH_STATE.multiWordAliases or EMPTY_SEARCH_RECORDS
    local position = 0
    while position < #words do
        position = position + 1
        local word = words[position]
        local bucket = multiWord[word]
        for b = 1, bucket and #bucket or 0 do
            local candidate = bucket[b].words
            local matched = true
            for k = 2, #candidate do
                if words[position + k - 1] ~= candidate[k] then
                    matched = false
                    break
                end
            end
            if matched then
                word = bucket[b].key
                position = position + #candidate - 1
                break
            end
        end
        if not SEARCH_QUERY_ALIASES[word] and word:find("[\227-\237][\128-\191][\128-\191]") then
            local compact, index, unknown = CompactQueryKeys(), 1, ""
            while index <= #word and #raw < SEARCH_MAX_RAW_WORDS do
                local found = CompactKeyAt(compact, word, index)
                if found then
                    Add(unknown)
                    unknown = ""
                    Add(found)
                    index = index + #found
                else
                    local length = UTF8LeadLength(byte(word, index))
                    unknown = unknown .. word:sub(index, index + length - 1)
                    index = index + length
                end
            end
            Add(unknown)
        else
            Add(word)
        end
        if #raw >= SEARCH_MAX_RAW_WORDS then break end
    end
    return raw
end

local SearchEditDistanceWithin

-- ASCII keeps the allocation-free byte path. Native text uses bounded cached
-- UTF-8 symbols so one typed character is one edit in every supported locale.
local utfTokens, utfTokenCount = {}, 0
local function SearchUTFCharacters(text)
    local cached = utfTokens[text]
    if cached then return cached end
    local chars = {}
    for char in text:gmatch("[%z\001-\127\194-\244][\128-\191]*") do chars[#chars + 1] = char end
    if utfTokenCount >= 512 then utfTokens, utfTokenCount = {}, 0 end
    utfTokens[text], utfTokenCount = chars, utfTokenCount + 1
    return chars
end
-- #SearchUTFCharacters(text) without building the table: one character per
-- lead byte of that pattern. ASCII text is its byte length.
local SearchCharCount = SearchText.CharCount
local function IsAdjacentTransposition(a, b)
    local n = #a
    if n ~= #b or n < 3 then return false end
    local first, count = nil, 0
    for i = 1, n do
        if byte(a, i) ~= byte(b, i) then
            count = count + 1
            first = first or i
            if count > 2 then return false end
        end
    end
    return count == 2 and first < n
        and byte(a, first) == byte(b, first + 1)
        and byte(a, first + 1) == byte(b, first)
end
local function IsVowelDropMatch(short, long)
    local ls, ll = #short, #long
    if ls < 4 or ll <= ls or ll - ls > 3 then return false end
    if byte(short, 1) ~= byte(long, 1) then return false end
    if short:find("[\128-\255]") or long:find("[\128-\255]") then return false end
    local i, j = 2, 2
    while i <= ls and j <= ll do
        local cj = byte(long, j)
        if byte(short, i) == cj then
            i = i + 1
            j = j + 1
        elseif cj == 97 or cj == 101 or cj == 105 or cj == 111 or cj == 117 then
            j = j + 1
        else
            return false
        end
    end
    if i <= ls then return false end
    while j <= ll do
        local cj = byte(long, j)
        if cj ~= 97 and cj ~= 101 and cj ~= 105 and cj ~= 111 and cj ~= 117 then return false end
        j = j + 1
    end
    return true
end
local function SearchTypoDistance(text)
    local native = text:find("[\128-\255]") ~= nil
    local length = native and SearchCharCount(text) or #text
    if not native and length == 4 then return 0.5 end
    if length < (native and 2 or 5) then return nil end
    return length >= 8 and 2 or 1
end
-- The characters of SearchUTFCharacters as numbers in a reused array: a lead
-- byte and its continuation bytes in base 256 (unique per byte sequence). A
-- character longer than four bytes returns nil; the caller then compares the
-- strings. Edit-distance rows are reused too: every cell is written before
-- it is read, so nothing is allocated per comparison.
local EDIT_SCRATCH = { codesA = {}, codesB = {}, rowA = {}, rowB = {}, rowC = {} }
local function SearchUTFCodes(text, out)
    local count, i, n = 0, 1, #text
    while i <= n do
        local lead = byte(text, i)
        if lead < 128 or (lead >= 194 and lead <= 244) then
            local code, j = lead, i + 1
            while j <= n do
                local continuation = byte(text, j)
                if continuation < 128 or continuation > 191 then break end
                code = code * 256 + continuation
                j = j + 1
            end
            if j - i > 4 then return nil end
            count = count + 1
            out[count] = code
            i = j
        else
            i = i + 1
        end
    end
    return count
end
local function SearchSymbolDistanceWithin(a, b, distance, ascii)
    local first, second = EDIT_SCRATCH.codesA, EDIT_SCRATCH.codesB
    local la, lb
    if ascii then
        la, lb = #a, #b
        for i = 1, la do first[i] = byte(a, i) end
        for j = 1, lb do second[j] = byte(b, j) end
    else
        la, lb = SearchUTFCodes(a, first), SearchUTFCodes(b, second)
        if not (la and lb) then
            first, second = SearchUTFCharacters(a), SearchUTFCharacters(b)
            la, lb = #first, #second
        end
    end
    distance = math.floor(distance)
    if math.abs(la - lb) > distance then return false end
    -- Band of half-width distance around the diagonal. A distance + 1 sentinel
    -- is written just outside each row's band, so cells left by an earlier,
    -- larger comparison are never read.
    local big = distance + 1
    local before, previous, current = EDIT_SCRATCH.rowA, EDIT_SCRATCH.rowB, EDIT_SCRATCH.rowC
    local edge = lb < distance and lb or distance
    for j = 0, edge do previous[j] = j end
    if edge < lb then previous[edge + 1] = big end
    for i = 1, la do
        local lo, hi = i - distance, i + distance
        if lo < 1 then lo = 1 end
        if hi > lb then hi = lb end
        local rowMin = lo == 1 and i or big
        current[lo - 1] = rowMin
        local ci = first[i]
        for j = lo, hi do
            local cj = second[j]
            local value = previous[j - 1]
            if ci ~= cj then value = value + 1 end
            local other = previous[j] + 1
            if other < value then value = other end
            other = current[j - 1] + 1
            if other < value then value = other end
            if i > 1 and j > 1 and ci == second[j - 1] and first[i - 1] == cj then
                other = before[j - 2] + 1
                if other < value then value = other end
            end
            current[j] = value
            if value < rowMin then rowMin = value end
        end
        if hi < lb then current[hi + 1] = big end
        if rowMin > distance then return false end
        before, previous, current = previous, current, before
    end
    return previous[lb] <= distance
end

local function SearchAliasTypoKeys()
    if SEARCH_STATE.aliasTypoKeys then return SEARCH_STATE.aliasTypoKeys, SEARCH_STATE.aliasTypoKeyLengths end
    local keys = {}
    for key in pairs(SEARCH_QUERY_ALIASES) do
        if SearchTypoDistance(key) then keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b)
        if #a ~= #b then return #a < #b end
        return a < b
    end)
    local lengths = {}
    for i = 1, #keys do lengths[i] = SearchCharCount(keys[i]) end
    SEARCH_STATE.aliasTypoKeys, SEARCH_STATE.aliasTypoKeyLengths = keys, lengths
    return keys, lengths
end

local function SearchAliasKeysForTypo(word)
    local maxDistance = SearchTypoDistance(word)
    if not SearchEditDistanceWithin or not maxDistance then return nil end
    if SEARCH_STATE.aliasTypoCache[word] ~= nil then return SEARCH_STATE.aliasTypoCache[word] or nil end
    local bestKeys, bestDistance, bestDelta, bestLength
    local keys, lengths = SearchAliasTypoKeys()
    local wordLength = SearchCharCount(word)
    local transposeOnly = maxDistance < 1
    for i = 1, #keys do
        local key = keys[i]
        local lengthDelta = lengths[i] - wordLength
        local matched
        if transposeOnly then
            matched = lengthDelta == 0 and IsAdjacentTransposition(word, key)
        else
            matched = lengthDelta <= maxDistance and lengthDelta >= -maxDistance
                and SearchEditDistanceWithin(word, key, maxDistance)
        end
        if matched then
            local delta = math.abs(#key - #word)
            local distance = maxDistance <= 1 and 1 or (SearchEditDistanceWithin(word, key, 1) and 1 or maxDistance)
            if not bestKeys or distance < bestDistance or (distance == bestDistance
                and (delta < bestDelta or (delta == bestDelta and #key < bestLength))) then
                bestKeys, bestDistance, bestDelta, bestLength = { key }, distance, delta, #key
            elseif distance == bestDistance and delta == bestDelta and #key == bestLength and #bestKeys < 4 then
                bestKeys[#bestKeys + 1] = key
            end
        end
    end
    SEARCH_STATE.aliasTypoCount = (SEARCH_STATE.aliasTypoCount or 0) + 1
    if SEARCH_STATE.aliasTypoCount > 128 then
        SEARCH_STATE.aliasTypoCache = {}
        SEARCH_STATE.aliasTypoCount = 1
    end
    SEARCH_STATE.aliasTypoCache[word] = bestKeys or false
    return bestKeys
end

local SEARCH_CANONICAL_PAIRS = {}
local function AddSearchCanonicalPairs(result, firstWords, secondWords)
    for first in tostring(firstWords or ""):gmatch("%S+") do
        local bucket = SEARCH_CANONICAL_PAIRS[first]
        if not bucket then
            bucket = {}
            SEARCH_CANONICAL_PAIRS[first] = bucket
        end
        for second in tostring(secondWords or ""):gmatch("%S+") do
            bucket[second] = result
        end
    end
end

local function AddSearchCanonicalRows(text)
    -- Rows end at ";" or at a line break; a wrapped line never joins two rows.
    for row in text:gmatch("[^;\n]+") do
        row = row:match("^%s*(.-)%s*$")
        local result, firstWords, secondWords = row:match("^([^|]*)|([^|]*)|(.+)$")
        if result then AddSearchCanonicalPairs(result, firstWords, secondWords) end
    end
end
AddSearchCanonicalRows([[
demonhunter|demon|hunter;deathknight|death|knight;windshear|wind|shear;castbar|cast|bar;healthbar|health|bar;powerbar|power|bar;showbuffs|show|buffs;
maxbuffs|max|buffs;customcaps|custom|caps
smoothfill|smooth soft fluid|fill;smoothfill|weiche weichen sanfte fluessige|fuellung;smoothfill|relleno llenado|suave fluido;
smoothfill|remplissage|doux fluide;smoothfill|riempimento|fluido morbido;smoothfill|preenchimento|suave fluido
classpower|class|resource resources power;clickcast|click|cast casting;clickthrough|click|through;editmode|edit|mode;
loadconditions|load|condition conditions;readycheck|ready|check;raidmarker|raid|marker;groupnumber|group|number
nameshortening|name|shortening;globalcooldown|global|cooldown;fokuskick|focus|kick;interruptready|interrupt|ready;leveltext|level|text;
levelindicator|level|indicator;statusindicators|status|indicator indicators;statusicons|status|icon icons
onoff|turn|off;minimapicon|minimap|icon button;kofi|ko|fi;menuscale|menu|scale;uiscale|ui|scale;targetsound|target|sound sounds;
unitauras|unit|aura auras;globalstyle|global|style;spellid|spell|id
healthtext|health|text;powertext|power|text;nametext|name|text;classcolor|class|color;rangecheck|range|check checker checking;
rangeindicator|range distance|indicator;distancecheck|distance|check checker checking;outofrange|out|range;unitframe|unit|frame frames
playerframe|player|frame;targetframe|target|frame;focusframe|focus|frame;petframe|pet|frame;bossframes|boss|frame frames;
arenaframes|arena|frame frames;partyframes|party|frame frames;raidframes|raid|frame frames
]])

-- Correct only a unique familiar pair, never a stand-alone word, short
-- abbreviation or a known alternative. Both words may contain a typo.
function SearchText.CorrectPair(text)
    local first, second = text:match("^(%a%a%a%a+) (%a%a%a%a+)$")
    if not first then return end
    local exact = SEARCH_CANONICAL_PAIRS[first]
    if exact and exact[second] or SEARCH_QUERY_ALIASES[second] then return end
    local found
    for head, tails in pairs(SEARCH_CANONICAL_PAIRS) do
        if head == first or not exact and not SEARCH_QUERY_ALIASES[first] and SearchEditDistanceWithin(head, first, 1) then
            for tail in pairs(tails) do
                if SearchEditDistanceWithin(tail, second, 1) then
                    if found then return end
                    found = head .. " " .. tail
                end
            end
        end
    end
    return found
end

--- Also returns, by word position, the typed pair a canonical word replaced:
--- labels that spell it out ("global cooldown", "Ko-fi") must still match.
local function SearchCanonicalWords(raw)
    local words, phrases = {}, nil
    local i = 1
    while i <= #raw do
        local word = raw[i]
        local nextWord = raw[i + 1]
        local canonical = nextWord and SEARCH_CANONICAL_PAIRS[word] and SEARCH_CANONICAL_PAIRS[word][nextWord]
        if canonical then
            words[#words + 1] = canonical
            phrases = phrases or {}
            phrases[#words] = word .. " " .. nextWord
            i = i + 2
        elseif (word == "плавное" or word == "плавная") and (nextWord == "заполнение" or nextWord == "заливка") then
            words[#words + 1] = "smoothfill"
            i = i + 2
        elseif (word == "부드러운" and nextWord == "채우기") or (word == "막대" and nextWord == "애니메이션") then
            words[#words + 1] = "smoothfill"
            i = i + 2
        elseif word == "focus" and nextWord == "target" then
            words[#words + 1] = "focustarget"
            local thirdWord = raw[i + 2]
            if thirdWord == "frame" then
                words[#words + 1] = "focustargetframe"
                i = i + 3
            else
                i = i + 2
            end
        else
            words[#words + 1] = word
            i = i + 1
        end
    end
    return words, phrases
end

-- The typed words with each word the menu abbreviates replaced by that
-- abbreviation ("health text" -> "hp text"); nil when no word has one.
local function EquivalentPhrase(literal)
    local map = SEARCH_STATE.queryEquivalents
    if not (map and next(map)) then return nil end
    local changed = false
    local phrase = literal:gsub("%S+", function(word)
        local target = map[word]
        if target then changed = true end
        return target
    end)
    return changed and phrase or nil
end

local function BuildSearchQueryClauses(query)
    EnsureSearchLexicon()
    local normalized = NormalizeSearchText(SearchText.Utf8BytePrefix(tostring(query or ""), 480))
    -- The common extra L otherwise makes "Dispellable" outrank every Dispel control.
    if normalized:find("dispell", 1, true) then normalized = normalized:gsub("%f[%w]dispell%f[%W]", "dispel") end
    if normalized == SEARCH_STATE.queryClauseCacheNorm and SEARCH_STATE.queryClauseCacheClauses then
        return normalized, SEARCH_STATE.queryClauseCacheClauses
    end

    local function Collect(allowSoftStop)
        local raw = SearchRawWords(normalized, allowSoftStop)
        local words, phrases = SearchCanonicalWords(raw)
        local clauses = {}
        for i = 1, #words do
            if #clauses >= SEARCH_MAX_QUERY_CLAUSES then break end
            local word = words[i]
            local terms, seen = {}, {}
            AddSearchTermUnique(terms, seen, word, allowSoftStop)
            if phrases and phrases[i] then AddSearchTermUnique(terms, seen, phrases[i], allowSoftStop) end
            local equivalent = EquivalentPhrase(phrases and phrases[i] or word)
            if equivalent then AddSearchTermUnique(terms, seen, equivalent, allowSoftStop) end
            local aliases = SEARCH_QUERY_ALIASES[word]
            local correctedTerms
            if not aliases then
                local typoKeys = SearchAliasKeysForTypo(word)
                if typoKeys then
                    correctedTerms = {}
                    -- Keep a bounded set of equally close native spellings.
                    -- A new synonym must not displace the typed word's meaning.
                    for _, key in ipairs(typoKeys) do
                        AddSearchTermUnique(terms, seen, key, allowSoftStop)
                        local normKey = NormalizeSearchText(key)
                        if normKey ~= "" then correctedTerms[normKey] = 90 end
                    end
                    for _, key in ipairs(typoKeys) do
                        local list = SEARCH_QUERY_ALIASES[key]
                        for idx, term in ipairs(list) do
                            AddSearchTermUnique(terms, seen, term, allowSoftStop)
                            if idx == 1 then
                                local normFirst = NormalizeSearchText(term)
                                if normFirst ~= "" and not correctedTerms[normFirst] then
                                    correctedTerms[normFirst] = 60
                                end
                            end
                        end
                    end
                end
            end
            if aliases then
                for k = 1, #aliases do AddSearchTermUnique(terms, seen, aliases[k], allowSoftStop) end
            end
            if #terms > 0 then
                local literal = phrases and phrases[i] or word
                for _, term in ipairs(terms) do
                    if term ~= word and term:gsub(" ", "") == word then literal = term break end
                end
                clauses[#clauses + 1] = { word = word, literal = literal, terms = terms,
                    correctedTerms = correctedTerms,
                    equivalent = equivalent and seen[equivalent] and equivalent or nil }
            end
        end
        return clauses
    end

    local clauses = Collect(false)
    -- "enable", "visible", "off", "aktivieren" and friends are soft stop words, so a
    -- query consisting only of them produced no clauses at all and search returned
    -- nothing. Those are real control labels; retry keeping them as terms.
    if #clauses == 0 and normalized ~= "" then clauses = Collect(true) end
    -- A label made only of hard stop words ("To", "Not now", "Zu", "Aus") is still a label.
    if #clauses == 0 and normalized ~= "" then clauses = Collect("all") end

    if #clauses == 1 then
        local clause = clauses[1]
        clause.onlyClause = true
        if #normalized <= 3 and normalized == clause.literal and normalized:match("^%a%a%a?$") then
            clause.shortWord = normalized
        end
    end
    SEARCH_STATE.queryClauseCacheNorm = normalized
    SEARCH_STATE.queryClauseCacheClauses = clauses
    return normalized, clauses
end

-- A word typed without its space ("leveltarget", "Zielstufe", "targetcastbarheight")
-- as the known words it joins: longest known first word, then a known rest, the rest
-- after a German linking s/n ("Lebens|text", "Zauberleiste|n|farbe"), or recursive splits.
local COMPOUND_WORD_PARTS = M.KeySetFromWords [[
    width height offset spacing gap padding zoom delay speed timer time duration format style shape mode count limit cap layer
    bar bars text icon icons frame frames color colors alpha opacity scale size border outline shadow font aura auras buff buffs
    debuff debuffs combat range target player focus pet boss arena party raid group health power mana castbar minimap portrait
    name level status dispel absorb heal threat aggro click tooltip profile profiles enable disable hide show button toggle
    breite hoehe groesse farbe farben schrift symbol leiste leisten balken rahmen rand abstand deckkraft transparenz kampf
    reichweite spieler ziel gruppe gruppen schlachtzug zauberleiste zauberleisten gesundheit leben lebensbalken ressource portraet
]]
local function KnownCompoundPart(part)
    return #part >= 2 and (SEARCH_QUERY_ALIASES[part] ~= nil or COMPOUND_WORD_PARTS[part] == true)
        and not SearchIgnoreQueryWord(part)
end
local function SplitCompoundWord(word, depth)
    depth = depth or 0
    for cut = #word - 2, 2, -1 do
        local nextByte = byte(word, cut + 1)
        if nextByte < 128 or nextByte > 191 then
            local head, tail = word:sub(1, cut), word:sub(cut + 1)
            if KnownCompoundPart(head) then
                if KnownCompoundPart(tail) then return head .. " " .. tail end
                local lead = byte(tail, 1)
                local stripped = (lead == 115 or lead == 110) and #tail >= 3 and tail:sub(2) or nil
                if stripped and KnownCompoundPart(stripped) then return head .. " " .. stripped end
                if depth < 2 then
                    local rest = SplitCompoundWord(tail, depth + 1)
                    if rest then return head .. " " .. rest end
                    if stripped then
                        local strippedRest = SplitCompoundWord(stripped, depth + 1)
                        if strippedRest then return head .. " " .. strippedRest end
                    end
                end
            end
        end
    end
end
--- The query with each unknown compound word split, and the list of those
--- words; nil when no word splits. CJK runs have their own compact split.
local function SearchCompoundQuery(normalized)
    EnsureSearchLexicon()
    local words, compounds = {}, nil
    for word in tostring(normalized or ""):gmatch("%S+") do
        local parts = #word >= 5 and not SEARCH_QUERY_ALIASES[word] and not SearchIgnoreQueryWord(word)
            and not word:find("[^%l\128-\255]") and not word:find("[\227-\237][\128-\191][\128-\191]")
            and SplitCompoundWord(word)
        words[#words + 1] = parts or word
        if parts then
            compounds = compounds or {}
            compounds[#compounds + 1] = word
        end
    end
    if compounds then return table.concat(words, " "), compounds end
end

local searchTokenScratch = {}
local searchTokenScratchBusy = false
local function BuildSearchTokenList(normalized, limit)
    limit = tonumber(limit) or SEARCH_MAX_RECORD_TOKENS
    local wasBusy = searchTokenScratchBusy
    local scratch = wasBusy and {} or searchTokenScratch
    searchTokenScratchBusy = true
    local count = 0
    for token in tostring(normalized or ""):gmatch("%S+") do
        if #token >= 2 and not SEARCH_STOP_WORDS[token] and not scratch[token] then
            count = count + 1
            scratch[token], scratch[count] = true, token
            if count >= limit then break end
        end
    end
    -- SETLIST sizes this long-lived array to its actual word count. Avoid
    -- unpack's argument limit if a provider requests an unusually large list.
    local tokens
    if count <= 128 then
        tokens = { unpack(scratch, 1, count) }
    else
        tokens = {}
        for i = 1, count do tokens[i] = scratch[i] end
    end
    for i = 1, count do
        scratch[scratch[i]] = nil
        scratch[i] = nil
    end
    searchTokenScratchBusy = wasBusy
    return tokens
end

SearchEditDistanceWithin = function(a, b, maxDistance)
    if a == b then return true end
    maxDistance = tonumber(maxDistance) or 1
    if maxDistance <= 0 then return false end
    if maxDistance < 1 then return IsAdjacentTransposition(a, b) end
    if a:find("[\128-\255]") or b:find("[\128-\255]") then
        return SearchSymbolDistanceWithin(a, b, maxDistance)
    end
    local la, lb = #a, #b
    if math.abs(la - lb) > maxDistance then return false end

    if maxDistance <= 1 then
        if la == lb then
            local firstMismatch, mismatches = nil, 0
            for i = 1, la do
                if byte(a, i) ~= byte(b, i) then
                    mismatches = mismatches + 1
                    firstMismatch = firstMismatch or i
                    if mismatches > 2 then return false end
                end
            end
            if mismatches <= 1 then return true end
            return mismatches == 2
                and firstMismatch < la
                and byte(a, firstMismatch) == byte(b, firstMismatch + 1)
                and byte(a, firstMismatch + 1) == byte(b, firstMismatch)
        end

        local short, long = a, b
        if la > lb then short, long = b, a end
        local i, j, edits = 1, 1, 0
        while i <= #short and j <= #long do
            if byte(short, i) == byte(long, j) then
                i = i + 1
                j = j + 1
            else
                edits = edits + 1
                if edits > 1 then return false end
                j = j + 1
            end
        end
        return true
    end

    return SearchSymbolDistanceWithin(a, b, maxDistance, true)
end

--- The spelling slip a typed word may have (false: none) and its length, kept per query.
local function FuzzyTerm(term, distanceCache)
    local termCache = distanceCache[term]
    if not termCache then
        local maxDistance = not term:find(" ", 1, true) and SearchTypoDistance(term) or false
        termCache = { maxDistance or false, maxDistance and SearchCharCount(term) or 0 }
        distanceCache[term] = termCache
    end
    return termCache
end
local function IsFuzzyWord(token, term, maxDistance, lengthDelta)
    if maxDistance < 1 then
        return (lengthDelta == 0 and IsAdjacentTransposition(token, term))
            or (lengthDelta >= 1 and lengthDelta <= 3 and IsVowelDropMatch(term, token))
    end
    return (lengthDelta <= maxDistance and lengthDelta >= -maxDistance and SearchEditDistanceWithin(token, term, maxDistance))
        or (lengthDelta >= 1 and lengthDelta <= 3 and IsVowelDropMatch(term, token))
end

-- Memoize both matches and misses per query, since many records repeat the same tokens.
local function SearchFuzzyTokenMatch(rec, term, distanceCache)
    if not rec then return false end
    local termCache = FuzzyTerm(term, distanceCache)
    local maxDistance = termCache[1]
    if not maxDistance then return false end
    local tokens = rec.tokens
    if not tokens or rec.tokensLexicon ~= SEARCH_STATE.lexiconGeneration then
        -- Tokens drop stop words, so a rebuilt lexicon re-tokenizes once.
        tokens = BuildSearchTokenList(rec.haystack or "", rec.tokenLimit)
        rec.tokens, rec.tokensLexicon = tokens, SEARCH_STATE.lexiconGeneration
    end
    local termLength = termCache[2]
    for i = 1, #tokens do
        local token = tokens[i]
        local matched = termCache[token]
        if matched == nil then
            matched = IsFuzzyWord(token, term, maxDistance, SearchCharCount(token) - termLength)
            termCache[token] = matched
        end
        if matched then return token end
    end
    return false
end

local function SearchClauseScore(rec, clause, fuzzyDistanceCache, haystack)
    haystack = haystack or rec.haystack or ""
    local best = 0
    local clauseWord, clauseLiteral, clauseEquiv = clause.word, clause.literal, clause.equivalent
    local correctedTerms = clause.correctedTerms
    for i = 1, #clause.terms do
        local term = clause.terms[i]
        local literal = term == clauseWord or term == clauseLiteral
        local correctedBoost = correctedTerms and correctedTerms[term]
        if not (best >= 40 and not literal and not correctedBoost and term ~= clauseEquiv) then
            local score = 0
            local at = haystack:find(term, 1, true)
            if at then
                local label, source, title = rec.labelNorm, rec.sourceLabelNorm, rec.titleNorm
                local labelAt = label:find(term, 1, true)
                local sourceAt = source and source:find(term, 1, true)
                local titleAt = title:find(term, 1, true)
                if label == term or source == term or title == term then score = score + 180 end
                if labelAt == 1 or sourceAt == 1 or titleAt == 1 then score = score + 90 end
                if labelAt or sourceAt then score = score + 70 end
                if titleAt then score = score + 55 end
                local hint = rec.hintNorm
                if hint and hint:find(term, 1, true) then score = score + 45 end
                if rec.groupNorm:find(term, 1, true) then score = score + 35 end
                score = score + 10
                -- An abbreviation counts like the typed word where a label shows it.
                if literal or (term == clauseEquiv and (labelAt or sourceAt or titleAt)) then
                    score = score + (literal and 120 or 100)
                    -- For short searches, a complete keyword such as "erz" is
                    -- stronger than an incidental substring such as "fuerzas".
                    if term == clause.shortWord then
                        while at do
                            if (at == 1 or haystack:byte(at - 1) == 32)
                                and (at + #term > #haystack or haystack:byte(at + #term) == 32) then
                                score = score + 230
                                break
                            end
                            at = haystack:find(term, at + #term, true)
                        end
                    end
                    -- Aliases cap at 40. With one literal and no abbreviation, no later term can win.
                    if clauseWord == clauseLiteral and not clauseEquiv and not correctedTerms then return true, score end
                elseif correctedBoost then
                    score = score + correctedBoost
                else
                    score = math.min(score, 40)
                end
            elseif fuzzyDistanceCache and term == clauseWord then
                local token = SearchFuzzyTokenMatch(rec, term, fuzzyDistanceCache)
                if token then
                    -- A typo in the whole visible label is stronger than one in help text.
                    -- A literal match always scores at least 130.
                    score = clause.onlyClause and token == rec.labelNorm and 105 or 28
                end
            end
            if score > best then best = score end
        end
    end
    return best > 0, best
end

local function SearchLooksLikeSupportQuestion(query, normalized)
    normalized = normalized or NormalizeSearchText(query)
    if normalized == "" then return false end
    if tostring(query or ""):find("?", 1, true) then return true end
    if normalized:find("how ", 1, true) or normalized:find("where ", 1, true) or normalized:find("why ", 1, true) then return true end
    if normalized:find("what ", 1, true) or normalized:find("help ", 1, true) then return true end
    if normalized:find("do i", 1, true) or normalized:find("can i", 1, true) then return true end
    if normalized:find("can you", 1, true) or normalized:find("could you", 1, true)
        or normalized:find("would you", 1, true) or normalized:find("please ", 1, true) then return true end
    if normalized:find("kannst du", 1, true) or normalized:find("konntest du", 1, true)
        or normalized:find("kannst ", 1, true) or normalized:find("bitte ", 1, true) then return true end
    for word in ("missing|gone|invisible|broken|bugged|wrong|offscreen|overlap|overlapping|lag|fps|lockdown"):gmatch("[^|]+") do
        if normalized:find(word, 1, true) then return true end
    end
    if normalized:find("not showing", 1, true) or normalized:find("doesnt show", 1, true) or normalized:find("not working", 1, true) then return true end
    if normalized:find("too big", 1, true) or normalized:find("too small", 1, true) or normalized:find("too many", 1, true) then return true end
    local actionVerbs = "move|drag|resize|hide|show|enable|disable|change|reset|import|export|" ..
        "verschieben|ausblenden|einblenden|anzeigen|verstecken|aktivieren|deaktivieren|zuruecksetzen|vergroessern|verkleinern"
    for word in actionVerbs:gmatch("[^|]+") do
        if normalized == word or normalized:find("^" .. word .. " ", 1, false)
            or normalized:find(" " .. word .. " ", 1, false) or normalized:find(" " .. word .. "$", 1, false) then
            return true
        end
    end
    if normalized:find("my ", 1, true) and (
        normalized:find("change", 1, true)
        or normalized:find("move", 1, true)
        or normalized:find("hide", 1, true)
        or normalized:find("show", 1, true)
        or normalized:find("not", 1, true)
    ) then
        return true
    end
    return false
end

local SEARCH_CONTROL_QUERY_TERMS = "toggle checkbox switch enable disable enabled disabled show hide dropdown select choose slider adjust " ..
    "increase decrease color colour swatch input field textfield editbox aktivier deaktivier einschalt ausschalt anzeigen ausblenden auswahl " ..
    "auswaehlen dropdown regler schieberegler aument reducir ajustar seleccionar choisir activer desactiver selezionare attivare disattivare " ..
    "ativar desativar выбрать включить отключить 설정 선택 사용 비활성 활성 下拉 选择 启用 停用 選擇 啟用 停用"

local function SearchLooksLikeControlQuestion(query, normalized)
    normalized = normalized or NormalizeSearchText(query)
    if normalized == "" then return false end
    if normalized:find("turn on", 1, true) or normalized:find("turn off", 1, true) then return true end
    for term in SEARCH_CONTROL_QUERY_TERMS:gmatch("%S+") do
        if normalized:find(term, 1, true) then return true end
    end
    return false
end

local SEARCH_GENERIC_LOCATION_QUESTION_TERMS = "where|where is|where are|where do|where can|where to|how do|how to|how can|wo|wo ist|wo sind|wo " ..
    "kann|wo finde|wie|wie kann"

local SEARCH_GENERIC_LOCATION_ACTION_TERMS = "change|changed|changing|configure|customize|customise|edit|find|set|select|choose|adjust|move|" ..
    "resize|enable|disable|show|hide|turn on|turn off|aendern|aendere|andern|einstellen|finden|auswaehlen|verschieben|aktivieren|deaktivieren|" ..
    "anzeigen|ausblenden"

local SEARCH_CONTROL_KINDS = M.KeySetFromWords "toggle dropdown segment slider color button textinput"

local function SearchContainsTerm(normalized, term)
    normalized = tostring(normalized or "")
    if normalized == "" or term == "" then return false end
    if term:find(" ", 1, true) then return normalized:find(term, 1, true) ~= nil end
    return (" " .. normalized .. " "):find(" " .. term .. " ", 1, true) ~= nil
end

local function SearchContainsAnyTerm(normalized, terms)
    for term in terms:gmatch("[^|]+") do
        if SearchContainsTerm(normalized, term) then return true end
    end
    return false
end

local function SearchLooksLikeGenericLocationQuestion(query, normalized)
    normalized = normalized or NormalizeSearchText(query)
    if normalized == "" then return false end
    local hasQuestion = SearchContainsAnyTerm(normalized, SEARCH_GENERIC_LOCATION_QUESTION_TERMS)
    if not hasQuestion then return false end
    if normalized:find("where is", 1, true) or normalized:find("where are", 1, true) then return true end
    if normalized:find("wo ist", 1, true) or normalized:find("wo sind", 1, true) then return true end
    return SearchContainsAnyTerm(normalized, SEARCH_GENERIC_LOCATION_ACTION_TERMS)
end

local function SearchGenericLocationSubjectClauses(query, normalized)
    normalized = normalized or NormalizeSearchText(query)
    if not SearchLooksLikeGenericLocationQuestion(query, normalized) then return nil, nil end
    local raw = SearchRawWords(normalized)
    if #raw == 0 then return nil, nil end
    local words = SearchCanonicalWords(raw)
    local subject = table.concat(words, " ")
    if subject == "" then return nil, nil end
    local subjectNorm, subjectClauses = BuildSearchQueryClauses(subject)
    if type(subjectClauses) ~= "table" or #subjectClauses == 0 then return nil, nil end
    return subjectNorm, subjectClauses
end

local function SearchDirectSubjectMatches(rec, clauses)
    if not rec or type(clauses) ~= "table" then return 0, 0, 0 end
    local labelText = (rec.labelNorm or "") .. " " .. (rec.sourceLabelNorm or "") .. " " .. (rec.titleNorm or "")
    local contextText = labelText .. " " .. tostring(rec.hintNorm or "") .. " " .. tostring(rec.groupNorm or "")
    local haystack = tostring(rec.haystack or "")
    local labelMatches, contextMatches, haystackMatches = 0, 0, 0
    for i = 1, #clauses do
        local terms = clauses[i] and clauses[i].terms
        local inLabel, inContext, inHaystack = false, false, false
        if type(terms) == "table" then
            for k = 1, #terms do
                local term = terms[k]
                if term == clauses[i].word or term == clauses[i].literal or term == clauses[i].equivalent then
                    if labelText:find(term, 1, true) then inLabel = true end
                    if contextText:find(term, 1, true) then inContext = true end
                    if haystack:find(term, 1, true) then inHaystack = true end
                end
                if inLabel and inContext and inHaystack then break end
            end
        end
        if inLabel then labelMatches = labelMatches + 1 end
        if inContext then contextMatches = contextMatches + 1 end
        if inHaystack then haystackMatches = haystackMatches + 1 end
    end
    return labelMatches, contextMatches, haystackMatches
end

local function SearchGenericLocationBoost(rec, clauses, matchedClauses, missedClauses, normalized)
    if not rec or type(clauses) ~= "table" or #clauses == 0 then return 0 end
    if rec.labelNorm == normalized or rec.sourceLabelNorm == normalized then return 860 + #clauses * 160 end
    local labelMatches, contextMatches, haystackMatches = SearchDirectSubjectMatches(rec, clauses)
    local direct = math.max(labelMatches, contextMatches)
    local allMatched = (tonumber(missedClauses) or 0) == 0 and (tonumber(matchedClauses) or 0) >= #clauses

    if SEARCH_CONTROL_KINDS[rec.kind or ""] then
        if labelMatches > 0 then return 860 + labelMatches * 160 end
        if contextMatches > 0 then return 640 + contextMatches * 120 end
        if allMatched then return 420 end
        return -120
    end
    if rec.kind == "section" then
        if labelMatches > 0 then return 560 + labelMatches * 120 end
        if contextMatches > 0 then return 360 + contextMatches * 80 end
        if allMatched then return 180 end
        return -80
    end
    if rec.kind == "page" then
        if direct > 0 then return 110 + direct * 45 end
        if haystackMatches > 0 then return 40 end
        return -80
    end
    if rec.kind == "faq" then
        if labelMatches >= #clauses and #clauses >= 2 then return 100 end
        if direct > 0 then return -120 end
        return -260
    end
    if direct > 0 then return 180 + direct * 60 end
    return allMatched and 80 or 0
end

local function SearchSupportQuestionBoost(rec, clauses)
    if not rec or rec.kind ~= "faq" then return 0 end
    local haystack = rec.haystack or ""
    local direct = 0
    for i = 1, #(clauses or {}) do
        local word = clauses[i].word
        if word and word ~= "" and haystack:find(word, 1, true) then
            direct = direct + 1
        end
    end
    if direct > 0 then return 160 + direct * 90 end
    return -160
end

local function SearchResultSpecificityBoost(rec, clauses)
    if not rec then return 0 end
    local clauseCount = #(clauses or {})
    if clauseCount == 0 then return 0 end

    local label = rec.labelNorm or ""
    local source, title = rec.sourceLabelNorm or label, rec.titleNorm or ""
    local direct = 0
    for i = 1, clauseCount do
        local clause = clauses[i]
        local terms = clause and clause.terms
        local matched = false
        if type(terms) == "table" then
            for k = 1, #terms do
                local term = terms[k]
                if (term == clause.word or term == clause.literal or term == clause.equivalent)
                    and (label:find(term, 1, true) or source:find(term, 1, true) or title:find(term, 1, true)) then
                    matched = true
                    break
                end
            end
        end
        if matched then direct = direct + 1 end
    end

    if direct == 0 then
        if rec.kind == "faq" and clauseCount >= 2 then return -90 end
        if rec.kind == "page" and clauseCount >= 3 then return -40 end
        return 0
    end

    local boost = direct * 45
    if direct == clauseCount and clauseCount >= 2 then
        if rec.kind == "page" then
            boost = boost + 90
        elseif rec.kind == "faq" then
            boost = boost + 100
        else
            boost = boost + 260
        end
    end
    return boost
end


function SearchText.ReleaseQueryCaches()
    searchLexiconReady, LEXICON_SOURCES.job, compactQueryKeys = false, nil, nil
    SEARCH_STOP_WORDS, SEARCH_QUERY_SOFT_STOP_WORDS = LEXICON_SOURCES.stop, LEXICON_SOURCES.soft
    SEARCH_QUERY_ALIASES = LEXICON_SOURCES.aliases
    utfTokens, utfTokenCount = {}, 0
end

SearchText.BuildQueryClauses = BuildSearchQueryClauses
SearchText.ClauseScore = SearchClauseScore

Parts.AddPageLocalizedSearchKeywords = AddPageLocalizedSearchKeywords
Parts.BuildSearchQueryClauses = BuildSearchQueryClauses
Parts.BuildSearchTokenList = BuildSearchTokenList
Parts.DASHBOARD_ROUTE_CHANGELOG = DASHBOARD_ROUTE_CHANGELOG
Parts.DASHBOARD_ROUTE_RECOVERY = DASHBOARD_ROUTE_RECOVERY
Parts.DASHBOARD_ROUTE_SCALING = DASHBOARD_ROUTE_SCALING
Parts.EnsureSearchLexicon = EnsureSearchLexicon
Parts.SearchCharCount = SearchCharCount
Parts.SearchClauseScore = SearchClauseScore
Parts.SearchCompoundQuery = SearchCompoundQuery
Parts.SearchEquivalentPhrase = EquivalentPhrase
Parts.SearchEditDistanceWithin = SearchEditDistanceWithin
Parts.SearchGenericLocationBoost = SearchGenericLocationBoost
Parts.SearchGenericLocationSubjectClauses = SearchGenericLocationSubjectClauses
Parts.SearchIgnoreQueryWord = SearchIgnoreQueryWord
Parts.SearchKeywordList = SearchKeywordList
Parts.SearchLooksLikeControlQuestion = SearchLooksLikeControlQuestion
Parts.SearchLooksLikeSupportQuestion = SearchLooksLikeSupportQuestion
Parts.SearchResultSpecificityBoost = SearchResultSpecificityBoost
Parts.SearchSoftStopWord = function(word) return SEARCH_QUERY_SOFT_STOP_WORDS[word] end
Parts.SearchSupportQuestionBoost = SearchSupportQuestionBoost
Parts.SearchTypoDistance = SearchTypoDistance
Parts.FuzzyTerm, Parts.IsFuzzyWord = FuzzyTerm, IsFuzzyWord
