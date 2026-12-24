local addonName, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local Search = M.Search or {}
M.Search = Search
local Data = M.SearchData or {}
M.SearchData = Data

-- Word ranking: every searchable row is a bag of words (its label, its place, its id words, its help and the
-- search words players use for it). A query is ranked by how many of its own words a row carries, rare words
-- counting more, with word forms, spelling slips, short forms and everyday synonyms. It is built once per index
-- (in slices with the rest of the index) and kept with it; a query reads only the rows its words name.
local Rank = { FIELD_LABEL = 4, FIELD_SOURCE = 3.5, FIELD_HINT = 3, FIELD_TITLE = 1.5, FIELD_WORDS = 2, FIELD_HAY = 1,
    COVER_POWER = 2, LABEL_BONUS = 0.5, LABEL_LENGTH = 0.05, SWITCH_BONUS = 1.15, SUBJECT_MISS = 0.001 }
Search.Rank = Rank
-- Packed postings store a field weight as one byte of weight x 2 (see Pack).
for name, weight in pairs(Rank) do
    if name:find("^FIELD_") then assert((weight * 2) % 1 == 0 and weight * 2 < 256, "Rank." .. name .. " must be a multiple of 0.5") end
end

local floor, log, byte, sub, find, char, min = math.floor, math.log, string.byte, string.sub, string.find, string.char, math.min

local function Set(text, value)
    local set = {}
    for word in text:gmatch("%S+") do set[word] = value end
    return set
end

-- Words that never decide a match. Intent words ask for a switch; weak words are too common to rank much.
local STOP = Set("a an the my me i im my mine you your how do does did can could would should where what which when " ..
    "why is are was be been to of on in at for from with by it its this that these those there here and or but so if then " ..
    "want wanna need please find setting settings option options menu change changing set setup adjust edit modify " ..
    "make get let thing stuff some any all every way only just also too very really much more less still keep other " ..
    "another different between bring own each one not new after as many whole while whether instead like going go else " ..
    "they them their into once same together who will using used take give come goes am us someone something " ..
    "everything nearly bit about before across completely never people", true)
local INTENT = Set("show hide turn off on enable disable toggle remove stop see visible hidden shown showing hiding " ..
    "appear disappear switch display", true)
local WEAK = Set("show hide turn off on enable disable toggle use display remove add see visible frame frames ui uf bar " ..
    "bars icon icons text size color colour number auto automatic", 0.5)

-- Areas with their own module or window: a row outside the area the query names ranks below every row in it
-- ("CDM round up" is no aura timer question), however well it matches the other words.
local SUBJECT = Set("chat minimap nameplate nameplates plate plates bag bags meter meters cdm tooltip tooltips " ..
    "actionbar actionbars quest quests cursor datatext datatexts", true)

-- The menu language's own stop, switch and weak words (Data.RANK_LOCALE_WORDS), read once per language.
local localeLists, localeKey = { stop = {}, intent = {}, weak = {} }, nil
local function LocaleWords()
    local text = Search.Text
    local locale = text and text.SearchEffectiveLocale and text.SearchEffectiveLocale() or "enUS"
    if locale ~= localeKey then
        localeKey, localeLists = locale, { stop = {}, intent = {}, weak = {} }
        for kind, words in (Data.RANK_LOCALE_WORDS or ""):gmatch(locale .. " (%a+) = ([^\n]*)") do
            local set = localeLists[kind]
            if set then for word in words:gmatch("%S+") do set[word] = true end end
        end
    end
    return localeLists
end

-- A failed word split creates many unique fragments. Bound their lifetime while
-- the menu stays open without evicting any posting, label or ranked result.
local MAX_QUERY_FORMS = 1024
local stems, formCount = {}, 0
local function Stem(w)
    local known = stems[w]
    if known then return known end
    local s = w
    local n = #w
    if n > 3 then
        if sub(w, -3) == "ies" and n > 4 then s = sub(w, 1, -4) .. "y"
        elseif sub(w, -4) == "sses" then s = sub(w, 1, -3)
        elseif (sub(w, -3) == "ing" and n > 5) or (sub(w, -2) == "ed" and n > 4) then
            s = sub(w, 1, sub(w, -1) == "g" and -4 or -3)
            if #s > 3 and byte(s, -1) == byte(s, -2) and not find(s, "[aeiouls]$") then s = sub(s, 1, -2) end
        elseif sub(w, -2) == "es" and (find(w, "[sxz]es$") or find(w, "[cs]hes$")) then s = sub(w, 1, -3)
        elseif sub(w, -1) == "s" and not find(w, "[sui]s$") then s = sub(w, 1, -2) end
    end
    stems[w] = s
    formCount = formCount + 1
    return s
end
Rank.Stem = Stem

-- Everyday words for what the menu names ("picture" for portrait). query word = row word[:weight], ...
local synonyms
local function Synonyms()
    if synonyms then return synonyms end
    synonyms = {}
    for line in (Data.RANK_SYNONYMS or ""):gmatch("[^\n]+") do
        local word, list = line:match("^%s*([%w]+)%s*=%s*(.-)%s*$")
        if word then
            local key = Stem(word)
            local alts = synonyms[key] or {}
            synonyms[key] = alts
            for item in list:gmatch("[^,]+") do
                local phrase, weight = item:match("^%s*([%w ]+)%s*:?%s*([%d%.]*)%s*$")
                weight = tonumber(weight) or 0.9
                -- A phrase ("damage meter") matches rows that carry all of its words (see Phrase).
                local terms = {}
                for term in (phrase or ""):gmatch("%w+") do
                    if not (STOP[term] or WEAK[term]) then terms[#terms + 1] = Stem(term) end
                end
                if #terms > 0 then
                    alts[#alts + 1] = #terms == 1 and terms[1] or terms
                    alts[#alts + 1] = weight
                end
            end
        end
    end
    return synonyms
end

-- Search words per setting id ("id\twords"; a line "\twords" goes on with the id above); unit frame ids use "menu2.uf_*." for
-- every frame. A client's own language block (Data.LOCALE_SETTING_WORDS, see build_search_words.py) adds its words
-- while the menu speaks that language; without one the English words stand alone.
local settingWords, settingWordsLocale
local function ReadSettingWords(into, text)
    local last
    for id, words in text:gmatch("([^\t\n]*)\t([^\n]*)") do
        if id ~= "" then last = id end
        local known = last and into[last]
        if last then into[last] = known and known .. ", " .. words or words end
    end
end
local function SettingWords()
    local text = Search.Text
    local locale = text and text.SearchEffectiveLocale and text.SearchEffectiveLocale() or "enUS"
    if settingWords and settingWordsLocale == locale then return settingWords end
    settingWords, settingWordsLocale = {}, locale
    ReadSettingWords(settingWords, Data.SETTING_WORDS or "")
    if Data.LOCALE_SETTING_WORDS and Data.LOCALE_SETTING_WORDS_LOCALE == locale then
        ReadSettingWords(settingWords, Data.LOCALE_SETTING_WORDS)
    end
    return settingWords
end

local function RowWords(rec, words)
    local target = rawget(rec, "exactTarget") or rec.exactTarget
    if type(target) ~= "table" then return nil end
    local id = target.controlId
    local found = id and (words[id] or words[(id:gsub("^menu2%.uf_%a+%.", "menu2.uf_*."))])
    if not found and target.settingKey then found = words[target.settingKey] end
    return found
end

--- `tieOrder` (page key -> number) orders rows that score the same: the player's copy of a unit setting leads.
-- Word forms in other menu languages ("полоса"/"полоску", "Leiste"/"Leisten", "체력바를"): besides the English
-- word stems, a word of six to nine characters also counts by its first five (three to six Hangul syllables by
-- their first two). The key starts with "#",
-- which no typed word does, and stays out of the prefix and spelling vocabulary.
local roots = {}
local CHAR = "[%z\1-\127\194-\244][\128-\191]*"
local FIVE, TWO = "^" .. CHAR:rep(5), "^" .. CHAR:rep(2)
local function Root(w)
    local known = roots[w]
    if known ~= nil then return known end
    -- Only a short ending may differ (at most four characters): a long word is no inflection of its first five.
    local root, chars = false, #w - select(2, w:gsub("[\128-\191]", ""))
    if find(w, "^[\234-\237]") then
        if chars >= 3 and chars <= 6 then root = "#" .. w:match(TWO) end
    elseif not find(w, "[\227-\233]") and chars > 5 and chars <= 9 then
        root = "#" .. w:match(FIVE)
    end
    roots[w] = root
    return root
end

local function EffectiveLocale()
    return Search.Text and Search.Text.SearchEffectiveLocale and Search.Text.SearchEffectiveLocale() or "enUS"
end

-- A cheap fingerprint of the rows in order (text lengths, label ends, place); Reattach then compares each row's
-- identity and label exactly.
-- shortcut: a hint or text edit that keeps its length goes unnoticed; keep those strings too if that can happen.
local function Stamp(records)
    local h = #records
    for i = 1, #records do
        local rec = records[i]
        local label = rec.label or ""
        local a, b, c, d = byte(label, 1, 4)
        local e, f, g, k = byte(label, -4, -1)
        h = (h * 31 + #(rec.searchIdentity or "") + #(rec.hint or "") * 3 + #(rec.haystack or "") * 7 + #label * 11
            + (a or 0) + (b or 0) * 2 + (c or 0) * 3 + (d or 0) * 5 + (e or 0) * 7 + (f or 0) * 11 + (g or 0) * 13
            + (k or 0) * 17 + i) % 2147483629
    end
    return h
end

function Rank.New(records, tieOrder)
    local locale = EffectiveLocale()
    return { records = records, index = 1, post = {}, sharedLabels = {}, labels = {}, labelTerms = {}, order = {}, noPhrase = {},
        tieOrder = tieOrder or {}, roots = locale ~= "enUS" and locale ~= "enGB", locale = locale, cache = {},
        packList = {} }
end

--- Closing the menu keeps only the packed index: decoded word lists and phrases go.
--- `records` (optional) are the rows the closed menu keeps; the index then stays attached to them.
function Rank.Detach(index, records)
    if not index then return end
    index.records, index.cache, index.noPhrase = records, {}, {}
    -- Scope priorities are derived from the rows. Restore them in the existing identity pass.
    if not records then index.order = nil end
    Rank.ReleaseCaches()
end

--- A kept index serves rebuilt rows when they are the same rows in the same language; false means build anew.
function Rank.Reattach(index, records)
    if not (index and index.ready and index.locale == EffectiveLocale() and index.stamp == Stamp(records)) then return false end
    -- Look-alike rows ("Bar 1 X offset", "Bar 2 X offset") can trade places with the same stamp.
    local ids, names, order, tieOrder = index.ids, index.names, {}, index.tieOrder
    if #ids ~= #records then return false end
    for i = 1, #records do
        local rec = records[i]
        if ids[i] ~= (rec.searchIdentity or "") or names[i] ~= (rec.label or "") then return false end
        order[i] = (tieOrder[rec.key] or 0) * 65536 + i
    end
    index.records, index.order = records, order
    return true
end

-- Postings are packed per word: three bytes per row (row number high, low, field weight x 2).
local function Pack(p, bytes)
    -- Reuse one bounded buffer even for a word that appears on every row.
    local parts
    for from = 1, #p, 999 do
        local n = 0
        for k = from, min(from + 998, #p) do
            local entry = p[k]
            local weight = entry % 256
            local i = (entry - weight) / 256
            local low = i % 256
            bytes[n + 1] = (i - low) / 256
            bytes[n + 2] = low
            n = n + 3
            bytes[n] = weight
        end
        local chunk = char(unpack(bytes, 1, n))
        if #p <= 999 then return chunk end
        parts = parts or {}
        parts[#parts + 1] = chunk
    end
    return table.concat(parts)
end

-- A word's rows as a list (row, weight, row, weight ...), decoded on first use while the menu is open.
local function Post(index, term)
    local list = index.cache[term]
    if list then return list end
    local packed = index.post[term]
    if not packed then return nil end
    list = {}
    local n = 0
    for from = 1, #packed, 2997 do
        local b = { byte(packed, from, min(from + 2996, #packed)) }
        for k = 1, #b, 3 do
            list[n + 1] = b[k] * 256 + b[k + 1]
            n = n + 2
            list[n] = b[k + 2] / 2
        end
    end
    index.cache[term] = list
    return list
end
local function Has(index, term) return index.post[term] ~= nil or index.cache[term] ~= nil end

-- Chinese and Japanese write without spaces: a run of their characters becomes its overlapping character pairs
-- ("隐藏血量" -> "隐藏 藏血 血量"), a lone character stays a word. Latin, Cyrillic and Hangul text is unchanged.
local function Pairs(run)
    local chars = {}
    for char in run:gmatch("[\227-\233][\128-\191][\128-\191]") do chars[#chars + 1] = char end
    if #chars < 2 then return " " .. run .. " " end
    local out = {}
    for k = 1, #chars - 1 do out[k] = chars[k] .. chars[k + 1] end
    return " " .. table.concat(out, " ") .. " "
end
local function Spaced(text)
    if not find(text, "[\227-\233]") then return text end
    return (text:gsub("[\227-\233][\128-\191][\128-\191][\227-\233\128-\191]*", Pairs))
end
Rank.Spaced = Spaced

-- Rows arrive in index order. The last entry already tells us whether this
-- word occurred in the same row, even when the fields have different weights.
local function AddText(job, text, weight, own)
    if type(text) ~= "string" or text == "" then return end
    text = Spaced(text)
    local post, keys, withRoots, row = job.post, job.packList, job.roots, job.row
    local value = row + weight * 2
    -- Keep a byte cursor instead of allocating an iterator for every field.
    local cursor = 1
    while true do
        local _, lastByte, word = find(text, "([%w\128-\255]+)", cursor)
        if not word then break end
        cursor = lastByte + 1
        local s = stems[word] or Stem(word)
        if own and not STOP[word] then
            own[#own + 1] = s
            job.labelTerms[s] = true
        end
        local p = post[s]
        if not p then
            post[s] = { value }
            keys[#keys + 1] = s
        else
            local n = #p
            local last = p[n]
            if last < row then
                p[n + 1] = value
            elseif last < value then
                p[n] = value
            end
        end
        -- Use the same rule for locale roots. Keep both updates inline in
        -- this per-word loop to avoid a call for every index term.
        if withRoots then
            local r = roots[word]
            if r == nil then r = Root(word) end
            if r then
                local bucket = post[r]
                if not bucket then
                    post[r] = { value }
                    keys[#keys + 1] = r
                else
                    local n = #bucket
                    local last = bucket[n]
                    if last < row then
                        bucket[n + 1] = value
                    elseif last < value then
                        bucket[n] = value
                    end
                end
            end
        end
    end
end

--- One slice of the word index; true once every row is in.
function Rank.Advance(job, due, deadline)
    if job.ready then return true end
    local records, post, labels, order, tieOrder = job.records, job.post, job.labels, job.order, job.tieOrder
    local words = job.index <= #records and SettingWords()
    local keys = job.packList
    for i = job.index, #records do
        local rec = records[i]
        order[i] = (tieOrder[rec.key] or 0) * 65536 + i
        if rec.kind ~= "easteregg" then
            job.row = i * 256
            if Rank.FIELD_HAY > 0 then AddText(job, rec.haystack, Rank.FIELD_HAY) end
            AddText(job, RowWords(rec, words), Rank.FIELD_WORDS)
            AddText(job, rec.titleNorm, Rank.FIELD_TITLE)
            AddText(job, rec.hintNorm, Rank.FIELD_HINT)
            AddText(job, rec.sourceLabelNorm, Rank.FIELD_SOURCE)
            -- Repeated controls have identical immutable label terms, even across scopes.
            -- Each row still needs its own postings and the highest weight for every term.
            local label = rec.labelNorm or ""
            local own = job.sharedLabels[label]
            if own then
                AddText(job, label, Rank.FIELD_LABEL)
            else
                own = {}
                job.sharedLabels[label] = own
                AddText(job, label, Rank.FIELD_LABEL, own)
            end
            labels[i] = own
        end
        if due and i % 4 == 0 and due(deadline) then
            job.index = i + 1
            return false
        end
    end
    job.index = #records + 1
    if not job.bytes then
        job.row, job.sharedLabels = nil, nil
        -- The setting dictionary and per-word build caches are no longer
        -- needed. Queries use the same small, fresh caches as on reopen.
        settingWords, stems, roots, formCount = nil, {}, {}, 0
        job.bytes = {}
        job.packAt, job.sorted, job.byLen = 1, {}, {}
    end
    -- Pack each word's rows, and file it in the vocabulary for typed prefixes, short forms and spelling slips.
    local sorted, byLen = job.sorted, job.byLen
    assert(#records < 65536, "word index: too many rows to pack")
    for k = job.packAt, #keys do
        local s = keys[k]
        post[s] = Pack(post[s], job.bytes)
        if byte(s, 1) ~= 35 then
            sorted[#sorted + 1] = s
            local len = #s
            local l = byLen[len] or {}
            byLen[len] = l
            l[#l + 1] = s
        end
        if due and k % 64 == 0 and due(deadline) then
            job.packAt = k + 1
            return false
        end
    end
    job.packAt = #keys + 1
    table.sort(sorted)
    -- Post decodes queried terms only, just as on a reopened menu.
    job.bytes, job.packList = nil, nil
    local ids, names = {}, {}
    for i = 1, #records do ids[i], names[i] = records[i].searchIdentity or "", records[i].label or "" end
    job.stamp, job.ids, job.names, job.ready = Stamp(records), ids, names, true
    return true
end

-- Edit distance of at most `max` (1 or 2), with a swap of two neighbours counting as one.
local distanceA, distanceB, distanceC = {}, {}, {}
local function Near(a, b, max)
    local la, lb = #a, #b
    if la - lb > max or lb - la > max then return false end
    local prev, cur, prev2 = distanceA, distanceB, distanceC
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        cur[0] = i
        local best, ai = i, byte(a, i)
        for j = 1, lb do
            local bj = byte(b, j)
            local c = prev[j - 1] + (ai == bj and 0 or 1)
            if prev[j] + 1 < c then c = prev[j] + 1 end
            if cur[j - 1] + 1 < c then c = cur[j - 1] + 1 end
            if i > 1 and j > 1 and ai == byte(b, j - 1) and byte(a, i - 1) == bj and prev2[j - 2] + 1 < c then
                c = prev2[j - 2] + 1
            end
            cur[j] = c
            if c < best then best = c end
        end
        if best > max then return false end
        prev2, prev, cur = prev, cur, prev2
    end
    return prev[lb] <= max
end

local function FirstPrefix(index, w)
    local list, lo, hi = index.sorted, 1, #index.sorted
    while lo < hi do
        local mid = (lo + hi) / 2
        mid = mid - mid % 1
        if list[mid] < w then lo = mid + 1 else hi = mid end
    end
    return lo
end

local function Prefixed(index, w, limit, out)
    local list, n = index.sorted, #w
    for k = FirstPrefix(index, w), #list do
        local v = list[k]
        if sub(v, 1, n) ~= w then break end
        if v ~= w then out[#out + 1] = v end
        if #out >= limit then break end
    end
    return out
end

local abbreviationPatterns = {}
local function Abbreviated(index, w, out)
    local pattern = abbreviationPatterns[w]
    if not pattern then
        pattern = "^" .. sub(w, 1, 1) .. sub(w, 2):gsub(".", ".-%0")
        abbreviationPatterns[w] = pattern
    end
    -- The sorted vocabulary already groups words with the same initial.
    local b, initial = index.sorted, byte(w, 1)
    for k = FirstPrefix(index, sub(w, 1, 1)), #b do
        local v = b[k]
        if byte(v, 1) ~= initial then break end
        if #v > #w and #v <= #w * 3 and find(v, pattern) then out[#out + 1] = v end
    end
    return out
end

local function Misspelled(index, w, out, job, deadline)
    local max = #w >= 8 and 2 or 1
    for len = job and job.nearLen or #w - max, #w + max do
        local b = index.byLen[len]
        for k = job and job.nearIndex or 1, b and #b or 0 do
            if Near(w, b[k], max) then out[#out + 1] = b[k] end
            if deadline and k % 64 == 0 and debugprofilestop() >= deadline then
                job.nearLen, job.nearIndex, job.nearFound = len, k + 1, out
                return nil
            end
        end
        if job then job.nearIndex, job.nearLen = nil, nil end
    end
    return out
end

-- Only a split whose two words meet in one row counts ("hptext"); "afkempower" stays one unknown word.
local function Together(index, a, b)
    if not index.post[b] then return false end
    local pa, pb = Post(index, a), Post(index, b)
    if #pa > #pb then pa, pb = pb, pa end
    local rows = {}
    for k = 1, #pa, 2 do rows[pa[k]] = true end
    for k = 1, #pb, 2 do if rows[pb[k]] then return true end end
    return false
end

local function Glued(index, w)
    if #w < 5 then return nil end
    for k = 2, #w - 2 do
        local a = Stem(sub(w, 1, k))
        if index.post[a] then
            local b = Stem(sub(w, k + 1))
            if Together(index, a, b) then return a, b end
        end
    end
end

-- A synonym phrase ("cooldown manager") matches rows that carry all of its words, at its weakest field.
-- Built on first use and kept with the index under the phrase itself (a key no single word can be).
local function Phrase(index, terms)
    local key = table.concat(terms, " ")
    if index.cache[key] then return key end
    if index.noPhrase[key] then return nil end
    local rows
    for t = 1, #terms do
        local p, kept = Post(index, terms[t]), {}
        if not p then rows = nil break end
        for k = 1, #p, 2 do
            local i, v = p[k], p[k + 1]
            if not rows then kept[i] = v
            elseif rows[i] then kept[i] = rows[i] < v and rows[i] or v end
        end
        rows = kept
    end
    local list = {}
    for i, v in pairs(rows or {}) do list[#list + 1] = i list[#list + 1] = v end
    if #list == 0 then index.noPhrase[key] = true return nil end
    index.cache[key] = list
    return key
end

-- One group per query word: the row words that stand for it, each with a weight.
local function QueryGroups(index, normalized, job, deadline)
    local syn, own = Synonyms(), LocaleWords()
    local ownStop, ownIntent, ownWeak = own.stop, own.intent, own.weak
    local words, stemmed, groups, wantsSwitch
    if job and job.nearLen then
        words, stemmed, groups, wantsSwitch = job.words, job.stemmed, job.groups, job.wantsSwitch
    else
        if formCount >= MAX_QUERY_FORMS then
            stems, roots, abbreviationPatterns, formCount = {}, {}, {}, 0
        end
        words, stemmed, groups, wantsSwitch = {}, {}, {}, false
        for word in Spaced(normalized):gmatch("[%w\128-\255]+") do
            -- A lone letter says nothing ("pet s"), except the axes and numbers.
            if #word > 1 or find(word, "^[xyz%d]$") then words[#words + 1] = word end
        end
        for k = 1, #words do stemmed[k] = Stem(words[k]) end
    end
    local function Group(alts, weight, subject) groups[#groups + 1] = { alts = alts, weight = weight, subject = subject } end
    for k = job and job.wordIndex or 1, #words do
        local w, s = words[k], stemmed[k]
        if INTENT[w] or ownIntent[w] then
            wantsSwitch = true
            -- A switch word that labels use ("Off hand") still counts, weakly.
            if index.labelTerms[s] and Has(index, s) then Group({ [s] = 1 }, 0.5) end
        elseif not STOP[w] and not STOP[s] and not ownStop[w] then
            local alts, any = {}, false
            local function Alt(term, weight)
                if Has(index, term) and (alts[term] or 0) < weight then alts[term] = weight any = true end
            end
            local weight = WEAK[w] or WEAK[s] or ownWeak[w] and 0.5 or 1
            if not (job and job.nearLen) then
                Alt(s, 1)
                Alt(w, 1)
                if index.roots and Root(w) then Alt(Root(w), 0.7) end
                local list = syn[s]
                for i = 1, list and #list or 0, 2 do
                    local term = list[i]
                    if type(term) == "table" then term = Phrase(index, term) end
                    if term then Alt(term, list[i + 1]) end
                end
                if stemmed[k + 1] then Alt(s .. stemmed[k + 1], 1) Alt(w .. words[k + 1], 1) end
                if k > 1 then Alt(stemmed[k - 1] .. s, 1) end
                if #w >= 3 then
                    local found = Prefixed(index, w, 40, {})
                    for i = 1, #found do Alt(found[i], any and 0.5 or 0.8) end
                end
                -- Two words typed without their space: split when no label uses the word itself ("hptext" is only an
                -- id word; "mouseover" is a label word and stays).
                local a, b
                if #w >= 5 and not index.labelTerms[s] and not find(w, "[\227-\233]") then a, b = Glued(index, w) end
                if a then
                    local first = { [a] = 0.9 }
                    for term, value in pairs(alts) do first[term] = value end
                    Group(first, weight)
                    alts, any = { [b] = 0.9 }, true
                end
            end
            -- Spelling slips and short forms are byte patterns: Chinese pairs have none worth guessing.
            if not any and not find(w, "[\227-\233]") then
                if #s >= 4 then
                    local found = job and job.nearFound or {}
                    if not (job and job.originalWord) then found = Misspelled(index, s, found, job, deadline) end
                    if found and s ~= w then
                        if job then job.originalWord = true end
                        found = Misspelled(index, w, found, job, deadline)
                    end
                    if not found then
                        job.words, job.stemmed, job.groups = words, stemmed, groups
                        job.wantsSwitch, job.wordIndex = wantsSwitch, k
                        return nil
                    end
                    if job then job.originalWord, job.nearFound, job.wordIndex = nil, nil, nil end
                    for i = 1, #found do Alt(found[i], 0.75) end
                    if not any and #w <= 6 and not find(w, "%d") then
                        found = Abbreviated(index, w, {})
                        for i = 1, #found do Alt(found[i], 0.6) end
                    end
                elseif #w == 3 and not find(w, "%d") then
                    local found = Abbreviated(index, w, {})
                    for i = 1, #found do Alt(found[i], 0.6) end
                end
            end
            Group(alts, weight, SUBJECT[w] or SUBJECT[s])
        end
    end
    if #groups == 0 and wantsSwitch then
        -- "show" alone: search the word itself, if any row has it.
        for k = 1, #words do
            if (INTENT[words[k]] or ownIntent[words[k]]) and Has(index, stemmed[k]) then Group({ [stemmed[k]] = 1 }, 1) end
        end
        wantsSwitch = false
    end
    return groups, wantsSwitch
end

--- Rows ranked for a normalized query: best first, at most `limit`. Each row gets rec.wordScore.
function Rank.Search(index, normalized, limit, job, deadline)
    if not (index and index.ready) or type(normalized) ~= "string" then return {} end
    local groups, wantsSwitch = QueryGroups(index, normalized, job, deadline)
    if not groups then return nil end
    if #groups == 0 then return {} end
    local n = #index.records
    local scores, hits, total, all, subjects, inArea, exact = {}, {}, 0, {}, 0, {}, {}
    for g = 1, #groups do
        local group = groups[g]
        total = total + group.weight
        local best, sure = {}, {}
        for term, weight in pairs(group.alts) do
            all[term] = true
            local p = Post(index, term)
            local idf = log(1 + n / (#p / 2)) * weight
            for k = 1, #p, 2 do
                local i, v = p[k], idf * p[k + 1]
                local b = best[i]
                if not b or b < v then best[i] = v end
                if weight >= 0.9 then sure[i] = true end
            end
        end
        local weight = group.weight
        if group.subject then subjects = subjects + 1 end
        for i, v in pairs(best) do
            scores[i] = (scores[i] or 0) + v * weight
            hits[i] = (hits[i] or 0) + weight
            if sure[i] then exact[i] = (exact[i] or 0) + 1 end
            if group.subject then inArea[i] = (inArea[i] or 0) + 1 end
        end
    end
    -- Keep the best `limit` rows in order (insertion into a short list; ties by tie order, then menu order).
    limit = limit or 40
    local coverPower, labelBonus, labelLength, switchBonus = Rank.COVER_POWER, Rank.LABEL_BONUS, Rank.LABEL_LENGTH,
        Rank.SWITCH_BONUS
    local records, labels, order, ranked, top, count = index.records, index.labels, index.order, {}, {}, 0
    for i, score in pairs(scores) do
        local cover = hits[i] / total
        local own, said = labels[i], 0
        for k = 1, #own do if all[own[k]] then said = said + 1 end end
        score = score * cover ^ coverPower * (1 + labelBonus * (#own > 0 and said / #own or 0)) / (1 + labelLength * #own)
        if wantsSwitch and records[i].kind == "toggle" then score = score * switchBonus end
        if (inArea[i] or 0) < subjects then score = score * Rank.SUBJECT_MISS end
        local place = order[i]
        if count < limit or score > top[count] or (score == top[count] and place < order[ranked[count]]) then
            local at = count < limit and count + 1 or count
            while at > 1 and (top[at - 1] < score or (top[at - 1] == score and order[ranked[at - 1]] > place)) do
                top[at], ranked[at] = top[at - 1], ranked[at - 1]
                at = at - 1
            end
            top[at], ranked[at] = score, i
            if count < limit then count = count + 1 end
        end
    end
    -- Whether the best row carries every query word itself (not only a prefix, root or slip of it); the caller
    -- trusts the clause matcher more when it does not.
    ranked.covered = count > 0 and (exact[ranked[1]] or 0) >= #groups
    for k = 1, count do
        local rec = records[ranked[k]]
        rec.wordScore, ranked[k] = top[k], rec
    end
    return ranked
end

--- Word caches filled while building and querying (word forms, setting words, synonyms); rebuilt on next use.
function Rank.ReleaseCaches()
    stems, roots, abbreviationPatterns, settingWords, synonyms, formCount = {}, {}, {}, nil, nil, 0
    localeLists, localeKey = { stop = {}, intent = {}, weak = {} }, nil
end
