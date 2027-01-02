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
-- counting more, with word forms, spelling slips, short forms and everyday synonyms. The texts are only collected
-- (each distinct one once, in slices with the rest of the index); a query finds its own words in them with the
-- client's text search, which costs far less than filing every word of the menu for a few queries.
-- FIELD_AREA: a word written for the whole area only gives context. It must stay the lowest field (see Post).
-- The numbers are fitted on 1100 written player questions (German and English) and set so that the short queries of
-- the search tests keep their first rows.
local Rank = { FIELD_LABEL = 8, FIELD_SOURCE = 7, FIELD_HINT = 7, FIELD_TITLE = 3, FIELD_WORDS = 5, FIELD_HAY = 1,
    FIELD_AREA = 0.5, WORD_POWER = 1.35, AREA_COVER = 0.5, COVER_POWER = 2.7, LABEL_BONUS = 0.37, LABEL_LENGTH = 0.037, SWITCH_BONUS = 1.15,
    SUBJECT_MISS = 0.001, PAGE_BONUS = 3, OWN_BONUS = 1.5, PLACE_BONUS = 1.2 }
Search.Rank = Rank
-- A text's rows are stored as row number x 256 + field weight x 2.
for name, weight in pairs(Rank) do
    if name:find("^FIELD_") then assert((weight * 2) % 1 == 0 and weight * 2 < 256, "Rank." .. name .. " must be a multiple of 0.5") end
end

local floor, log, byte, sub, find, char, match = math.floor, math.log, string.byte, string.sub, string.find, string.char, string.match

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
    "everything nearly bit about before across completely never people " ..
    "he she his her hers him theirs ours yours itself himself who whom whose were am has have had having doing " ..
    "done might must may shall cannot don doesn didn isn aren wasn weren won wouldn couldn shouldn hasn haven " ..
    "hadn ain ve ll re because since until though although however than such both either neither few several lot " ..
    "lots kind sort bunch again already almost even ever often sometimes usually actually really quite rather " ..
    "pretty maybe perhaps know think seem seems feel tell telling happen happens work works working try trying " ..
    "tried keeps kept put puts gets got getting gone went comes came makes making made lets say says said things " ..
    "within without during while upon onto okay ok yes no hey hello thanks help guys folks anyone everyone nobody " ..
    "nothing anything somewhere", true)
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
                    if not STOP[term] then terms[#terms + 1] = Stem(term) end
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

-- Search words per setting (build_search_words.py): one text names the settings of each word list ("id,id", every id
-- but a list's last with a comma), the other holds the lists in the same order, each closed by "|". "menu2.uf_*.<path>"
-- stands for every unit frame, "<area>.*" for every setting of an area. The menu language's own lists add to the
-- English ones, and another addon adds its settings' lists in the same form ({ ids, words, distinct, matched }, MSUF
-- Suite; the clause matcher reads the `matched` ones too).
-- The lists join the index as they are: only their rows are looked up, no words are copied per row. `distinct` names
-- each of their words once, for the vocabulary.
Rank.lists = {}
local function SettingWords(locale)
    local lists = {}
    local function Add(ids, words, distinct, matched)
        if ids and words then lists[#lists + 1] = { ids = ids, words = words, distinct = distinct or words, matched = matched, rowsOf = {}, texts = {} } end
    end
    Add(Data.SETTING_IDS, Data.SETTING_WORDS, Data.SETTING_DISTINCT)
    if Data.LOCALE_SETTING_WORDS_LOCALE == locale then
        Add(Data.LOCALE_SETTING_IDS, Data.LOCALE_SETTING_WORDS, Data.LOCALE_SETTING_DISTINCT)
    end
    for _, own in ipairs(Rank.lists) do Add(own.ids, own.words, own.distinct, own.matched) end
    return lists
end
-- One slice of reading the ids: each word list gets the table its rows go into. True once they are in.
local function ReadSettingIds(list, due, deadline)
    list.next = list.next or list.ids:gmatch("([^,\n]+)(,?)")
    local rowsOf, texts, read = list.rowsOf, list.texts, 0
    for id, more in list.next do
        local rows = list.open or {}
        rowsOf[id] = rows
        if more == "" then
            texts[#texts + 1], list.open = rows, nil
        else
            list.open = rows
        end
        read = read + 1
        if due and read % 64 == 0 and due(deadline) then return false end
    end
    return true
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

function Rank.New(records, tieOrder)
    local locale = EffectiveLocale()
    return { records = records, index = 1, texts = {}, textRows = {}, blocks = {}, sources = {}, pages = {}, unranked = {},
        paired = {}, matched = {}, forms = {}, stems = {}, byLen = {}, words = {}, wordTexts = {}, heads = {}, cache = {}, noPhrase = {}, near = {},
        properties = {}, labels = {}, settings = SettingWords(locale), tieOrder = tieOrder or {}, roots = locale ~= "enUS" and locale ~= "enGB" }
end

-- Reading and scoring for one query stop when the time is up and go on in the next frame. A reader below does one piece
-- of its work before it looks at the clock, keeps its place with the query (`index.run.places`) and answers nil until it
-- is done. The query then starts over and finds every earlier answer ready: what is read to its end stays with the
-- index, so a dropped query leaves nothing half done.
local function Late(index)
    return index.deadline and debugprofilestop() >= index.deadline
end

-- The texts stand in blocks: { text, starts = where each text begins, base = the number before its first text }.
-- The number of the text at `position` in its block, looked up from the text `id` on (positions only grow in a pass).
local function TextAt(starts, id, position)
    local step = 1
    while starts[id + step] and starts[id + step] <= position do id, step = id + step, step * 2 end
    while step >= 1 do
        if starts[id + step] and starts[id + step] <= position then id = id + step end
        step = step / 2
    end
    return id
end

-- The texts that hold a written word: one pass of the client's text search over all texts, kept while the menu is open.
local function WordTexts(index, word)
    local list = index.wordTexts[word]
    if list then return list end
    local places = index.run.places
    local place = places[word]
    if not place then
        place = { list = {}, block = 1, at = 1, id = 1 }
        places[word] = place
    end
    list = place.list
    local blocks, needle, hits = index.blocks, word .. " ", 0
    while blocks[place.block] do
        local block = blocks[place.block]
        local text, starts, base, at, id = block.text, block.starts, block.base, place.at, place.id
        while at do
            local first = find(text, needle, at, true)
            if not first then break end
            if byte(text, first - 1) == 32 then
                id = TextAt(starts, id, first)
                list[#list + 1] = base + id
                -- One hit names the text.
                at = starts[id + 1]
            else
                at = first + 1
            end
            hits = hits + 1
            if at and hits % 256 == 0 and Late(index) then
                place.at, place.id = at, id
                return nil
            end
        end
        place.block, place.at, place.id = place.block + 1, 1, 1
        if blocks[place.block] and Late(index) then return nil end
    end
    index.wordTexts[word], places[word] = list, nil
    return list
end

-- The written words that begin like the typed one (its first five letters), all read in one pass: its forms and
-- longer words are asked for next, and typing on costs nothing.
local function ReadHead(index, typed)
    local head = find(typed, "^[\234-\237]") and match(typed, TWO) or match(typed, FIVE) or typed
    local found = index.heads[head]
    if found then return found end
    local places, key = index.run.places, "^" .. head
    local place = places[key]
    if not place then
        place = { found = {}, lists = {}, block = 1, at = 1, id = 1 }
        places[key] = place
    end
    found = place.found
    local blocks, wordTexts, lists, hits = index.blocks, index.wordTexts, place.lists, 0
    -- Every word follows a space; short beginnings also stand inside many words, so they are looked up with it.
    local needle = #head < 4 and " " .. head or head
    local skip = #needle - #head
    while blocks[place.block] do
        local block = blocks[place.block]
        local text, starts, base, id = block.text, block.starts, block.base, place.id
        local first, last = find(text, needle, place.at, true)
        while first do
            first = first + skip
            if byte(text, first - 1) == 32 then
                local word = match(text, "^[^ ]+", first)
                if starts[id + 1] and starts[id + 1] <= first then id = TextAt(starts, id, first) end
                local list = lists[word]
                if not list then
                    lists[word] = { base + id }
                    found[#found + 1] = word
                elseif list[#list] ~= base + id then
                    list[#list + 1] = base + id
                end
                last = first + #word - 1
            end
            hits = hits + 1
            if hits % 256 == 0 and Late(index) then
                place.at, place.id = last + 1, id
                return nil
            end
            first, last = find(text, needle, last + 1, true)
        end
        place.block, place.at, place.id = place.block + 1, 1, 1
        if blocks[place.block] and Late(index) then return nil end
    end
    for word, list in pairs(lists) do wordTexts[word] = list end
    index.heads[head], places[key] = found, nil
    return found
end

local function Has(index, term) return index.forms[term] ~= nil or index.cache[term] ~= nil end

-- A word's rows as a list (row, weight, row, weight ...), each row once with its highest weight; read on first use
-- while the menu is open. `own`: how rare a word is, its own rows say; an area word stands in every row of its area.
-- `label`: whether a row's label uses the word, the highest field a hit can come from.
local NONE = { own = 0 }
local function Post(index, term)
    local list = index.cache[term]
    if list then return list end
    local forms = index.forms[term]
    if not forms then return NONE end
    local places, key = index.run.places, "=" .. term
    local place = places[key]
    if not place then
        place = { list = {}, at = {}, words = forms:gmatch("%S+"), text = 1 }
        places[key], place.word = place, place.words()
    end
    list = place.list
    local n, at, textRows = #list, place.at, index.textRows
    while place.word do
        local texts = place.word == "#" and index.paired or WordTexts(index, place.word)
        if not texts then return nil end
        for j = place.text, #texts do
            local rows = textRows[texts[j]]
            local single = type(rows) == "number"
            for k = 1, single and 1 or #rows do
                local entry = single and rows or rows[k]
                local weight = entry % 256
                local row = (entry - weight) / 256
                weight = weight / 2
                local known = at[row]
                if not known then
                    list[n + 1] = row
                    n = n + 2
                    list[n] = weight
                    at[row] = n
                elseif list[known] < weight then
                    list[known] = weight
                end
            end
            if j % 256 == 0 and Late(index) then
                place.text = j + 1
                return nil
            end
        end
        place.word, place.text = place.words(), 1
    end
    local own, area, label = 0, Rank.FIELD_AREA, Rank.FIELD_LABEL
    for k = 2, n, 2 do
        if list[k] > area then own = own + 1 end
        if list[k] >= label then list.label = true end
    end
    list.own = own
    index.cache[term], places[key] = list, nil
    if Late(index) then return nil end
    return list
end

-- Whether any row's label uses the word; a stop word ("on") never counts as part of a label.
local function InLabel(index, term)
    if STOP[term] then return false end
    local list = Post(index, term)
    return list and list.label == true
end

-- Every word of the menu with its forms ("bar" -> "bar bars"), so a query only looks for words that exist: those of the
-- rows' texts and the distinct ones of each word list. The client's gsub looks each word up in `seen`: only a word's
-- first occurrence runs any Lua.
local VOCABULARY_SLICE = 4096
local function File(forms, term, word)
    local known = forms[term]
    forms[term] = known and known .. " " .. word or word
    return not known
end
local function ReadWords(job, due, deadline)
    local forms, allStems, byLen, words = job.forms, job.stems, job.byLen, job.words
    if not job.seen then
        job.source, job.at = 1, 1
        -- "|" and "+" end the lines of the setting words.
        job.seen = setmetatable({ ["|"] = false, ["+"] = false }, { __index = function(seen, word)
            seen[word] = false
            local length = #word
            if find(word, "[\128-\191]") then length = Search.Text.CharCount(word) end
            local same = words[length]
            if not same then
                same = {}
                words[length] = same
            end
            same[#same + 1] = word
            local s = Stem(word)
            if File(forms, s, word) then
                allStems[#allStems + 1] = s
                local alike = byLen[#s]
                if not alike then
                    alike = {}
                    byLen[#s] = alike
                end
                alike[#alike + 1] = s
            end
            local root = job.roots and Root(word)
            if root then File(forms, root, word) end
        end })
    end
    local sources = job.sources
    while sources[job.source] do
        local text = sources[job.source]
        local last, stop = #text, job.at + VOCABULARY_SLICE
        if stop < last then last = find(text, "\n", stop, true) or last end
        sub(text, job.at, last):gsub("[^ \n]+", job.seen)
        job.at = last + 1
        if job.at > #text then job.source, job.at = job.source + 1, 1 end
        if due and due(deadline) then break end
    end
    if sources[job.source] then return false end
    job.seen, job.at, job.source, job.sources = nil, nil, nil, nil
    return true
end

--- The rows (row number -> true) that can hold a written word of `scan.length` to `scan.last` characters which
--- `accepts(word, length)` answers for; nil when the deadline passed first (`scan` keeps the place). Chinese and
--- Japanese text and rows without postings always count.
local EVERY_ROW = setmetatable({}, { __index = function() return true end })
local function ReadWordRows(index, accepts, scan)
    local rows = scan.rows
    if not rows then
        local paired = Post(index, "#")
        if not paired then return nil end
        -- Where most rows count anyway (a list holds two numbers per row), looking at the words saves nothing.
        if #paired > #index.records then return EVERY_ROW end
        rows = {}
        for _, row in ipairs(index.unranked) do rows[row] = true end
        for k = 1, #paired, 2 do rows[paired[k]] = true end
        scan.rows, scan.word = rows, 1
    end
    while scan.length <= scan.last do
        local words = index.words[scan.length]
        while words and words[scan.word] do
            local word = words[scan.word]
            if accepts(word, scan.length) then
                local list = Post(index, Stem(word))
                if not list then return nil end
                for k = 1, #list, 2 do rows[list[k]] = true end
            end
            scan.word = scan.word + 1
            if scan.word % 64 == 0 and Late(index) then return nil end
        end
        scan.length, scan.word = scan.length + 1, 1
    end
    return rows
end
function Rank.WordRows(index, accepts, scan, deadline)
    scan.places = scan.places or {}
    index.run, index.deadline = scan, deadline
    local rows = ReadWordRows(index, accepts, scan)
    index.run, index.deadline = nil, nil
    return rows
end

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

-- Closes the block being filled: its texts as one, every word between two spaces, " \n " before, between and behind them.
local BLOCK_SIZE = 65536
local function CloseBlock(job)
    local block = job.block
    if not block then return end
    local parts = block.parts
    parts[0], parts[#parts + 1] = "", ""
    block.text, block.parts, block.size, job.block = table.concat(parts, " \n ", 0), nil, nil, nil
    job.sources[#job.sources + 1] = block.text
end
-- A new text of the index with its first row. Most texts keep that one row: `textRows` holds the entry itself, and a
-- table once there are more.
local function NewText(job, text, entry)
    local id, block = #job.textRows + 1, job.block
    if not block then
        block = { starts = {}, base = id - 1, parts = {}, size = 3 }
        job.blocks[#job.blocks + 1], job.block = block, block
    end
    local spaced = Spaced(text)
    job.textRows[id], job.texts[text] = entry, id
    -- Its written words are not its indexed words (see WordRows).
    if spaced ~= text then job.paired[#job.paired + 1] = id end
    if find(spaced, "[%z\1-/:-@%[-`{-\127]") then spaced = spaced:gsub("[^%w\128-\255]+", " ") end
    local at = id - block.base
    block.parts[at], block.starts[at] = spaced, block.size + 1
    block.size = block.size + #spaced + 3
    if block.size > BLOCK_SIZE then CloseBlock(job) end
end

-- Rows arrive in index order. The last entry already tells us whether this text occurred in the same row,
-- even when the fields have different weights.
local function AddText(job, text, weight)
    if type(text) ~= "string" or text == "" then return end
    local id, row, textRows = job.texts[text], job.row, job.textRows
    local value = row + weight * 2
    if not id then return NewText(job, text, value) end
    local rows = textRows[id]
    if type(rows) == "number" then
        if rows < row then textRows[id] = { rows, value } elseif rows < value then textRows[id] = value end
        return
    end
    local n = #rows
    if rows[n] < row then rows[n + 1] = value elseif rows[n] < value then rows[n] = value end
end

--- The property a setting's id ends in ("height" for the raid frame's own, "petsheight" for its pets').
function Rank.Property(rec)
    local target = rec.exactTarget
    local id = target and target.controlId
    if not id then return end
    -- An indicator link names a view, not a property of the frame.
    if target.prepareKind == "unitStatus" and find(id, ".unit.status.indicator.", 1, true) then return end
    return match(id, "([^.]+)$")
end

-- Files the row under the words written for its setting and for its area.
local function AddWords(job, target)
    local id, setting = target.controlId, target.settingKey
    local every = id
    if id and sub(id, 1, 9) == "menu2.uf_" then every = id:gsub("^menu2%.uf_%a+", "menu2.uf_*") end
    local name = every or setting
    local area = name and (match(name, "^menu2%.[^.]+%.[^.]+") or match(name, "^[^.]+%.[^.]+"))
    area = area and area .. ".*"
    for k = 1, #job.settings do
        local rowsOf = job.settings[k].rowsOf
        local rows = id and (rowsOf[id] or rowsOf[every]) or setting and rowsOf[setting]
        if rows then rows[#rows + 1] = job.row + Rank.FIELD_WORDS * 2 end
        rows = area and rowsOf[area]
        if rows then rows[#rows + 1] = job.row + Rank.FIELD_AREA * 2 end
    end
end
-- Each setting word list is a block as it is, behind the rows' own texts. The vocabulary reads its distinct words.
-- The clause matcher looks for a typed word in a row's text and in its companion module's words (`matched`).
-- One slice of it; true once every list is in.
local function AddLists(job, due, deadline)
    CloseBlock(job)
    local textRows = job.textRows
    for k = 1, #job.settings do
        local list = job.settings[k]
        local block = list.block
        if not block then
            block = { text = list.words, starts = { 1 }, base = #textRows }
            list.block, list.stops = block, list.words:gmatch("()|")
            if list.matched then
                list.matched = {}
                job.matched[#job.matched + 1] = list.matched
            end
            job.blocks[#job.blocks + 1], job.sources[#job.sources + 1] = block, list.distinct
        end
        local starts, matched = block.starts, list.matched
        for n = #starts, #list.texts do
            local rows, stop = list.texts[n], list.stops()
            starts[n + 1], textRows[block.base + n] = stop + 1, rows
            local text = matched and rows[1] and sub(list.words, starts[n] + 1, stop - 1)
            for r = 1, text and #rows or 0 do matched[floor(rows[r] / 256)] = text end
            if due and n % 256 == 0 and due(deadline) then return false end
        end
    end
    return true
end

-- The words of a label that can match, in order; many rows share a label.
local function LabelWords(index, label)
    local own = index.labels[label]
    if own then return own end
    own = {}
    for word in Spaced(label):gmatch("[%w\128-\255]+") do
        if not STOP[word] then own[#own + 1] = Stem(word) end
    end
    index.labels[label] = own
    return own
end

local function RowOrder(index, i) return (index.tieOrder[index.records[i].key] or 0) * 65536 + i end

--- One slice of collecting the texts; true once every row is in.
function Rank.Advance(job, due, deadline)
    if job.ready then return true end
    local records, texts, textRows = job.records, job.texts, job.textRows
    for k = 1, job.settings and #job.settings or 0 do
        if not ReadSettingIds(job.settings[k], due, deadline) then return false end
    end
    for i = job.index, #records do
        local rec = records[i]
        if rec.kind ~= "easteregg" then
            job.row = i * 256
            local hay = job.row + Rank.FIELD_HAY * 2
            local parts = rec.haystackWords
            if parts then
                -- A static row gives the length of its own text in the haystack, and its metadata (see StaticIndex).
                local own = type(parts) == "number" and parts
                if own then
                    AddText(job, sub(rec.haystack, 1, own), Rank.FIELD_HAY)
                    AddText(job, rec.groupNorm, Rank.FIELD_HAY)
                end
                -- A row's parts are its first texts and hardly ever repeat: no look at the last entry.
                for k = 1, own and 1 or #parts do
                    local text = own and rec.haystackMetadata or parts[k]
                    if text ~= "" then
                        local id = texts[text]
                        local rows = id and textRows[id]
                        if not id then NewText(job, text, hay)
                        elseif type(rows) == "number" then textRows[id] = { rows, hay }
                        else rows[#rows + 1] = hay end
                    end
                end
            else
                AddText(job, rec.haystack, Rank.FIELD_HAY)
            end
            if rec.exactTarget then AddWords(job, rec.exactTarget) end
            AddText(job, rec.titleNorm, Rank.FIELD_TITLE)
            AddText(job, rec.hintNorm, Rank.FIELD_HINT)
            AddText(job, rec.sourceLabelNorm, Rank.FIELD_SOURCE)
            AddText(job, rec.labelNorm, Rank.FIELD_LABEL)
            if rec.kind == "page" then job.pages[#job.pages + 1] = rec end
        else
            job.unranked[#job.unranked + 1] = i
        end
        if due and i % 4 == 0 and due(deadline) then
            job.index = i + 1
            return false
        end
    end
    job.index = #records + 1
    if job.settings then
        assert(#records < 65536, "word index: too many rows for the tie order")
        if not AddLists(job, due, deadline) then return false end
        if job.paired[1] then job.forms["#"] = "#" end
        -- The setting words' rows served only this pass.
        job.texts, job.row, job.settings = nil, nil, nil
        if due and due(deadline) then return false end
    end
    if not ReadWords(job, due, deadline) then return false end
    job.ready = true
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

-- The entries of a long list that fit, in its order; kept with the query.
local function Sift(index, key, from, fits)
    local places = index.run.places
    local place = places[key]
    if not place then
        place = { at = 1, out = {} }
        places[key] = place
    end
    local out = place.out
    while place.at <= #from do
        local last = math.min(place.at + 127, #from)
        for k = place.at, last do
            if fits(from[k]) then out[#out + 1] = from[k] end
        end
        place.at = last + 1
        if Late(index) then return nil end
    end
    return out
end

-- The stems that begin with a word being typed, in alphabetical order.
local function Prefixed(index, w, limit)
    local words = ReadHead(index, w)
    if not words then return nil end
    local out, seen, n = {}, {}, #w
    for _, word in ipairs(words) do
        local term = Stem(word)
        if term ~= w and not seen[term] and sub(term, 1, n) == w then
            seen[term] = true
            out[#out + 1] = term
        end
    end
    table.sort(out)
    for k = #out, limit + 1, -1 do out[k] = nil end
    return out
end

-- A compound's last word says what it is ("Textschriftart" for "schriftart"): the stems that end with the word.
local function Compounds(index, w, s)
    local n, m = #w, #s
    return Sift(index, ">" .. w, index.stems, function(v)
        return #v > n + 1 and (sub(v, -n) == w or sub(v, -m) == s)
    end)
end

local abbreviationPatterns = {}
local function Abbreviated(index, w)
    local pattern = abbreviationPatterns[w]
    if not pattern then
        pattern = "^" .. sub(w, 1, 1) .. sub(w, 2):gsub(".", ".-%0")
        abbreviationPatterns[w] = pattern
    end
    local n = #w
    return Sift(index, "~" .. w, index.stems, function(v) return #v > n and #v <= n * 3 and find(v, pattern) end)
end

-- The stems a slip away from the word.
local function Misspelled(index, w)
    local found, max = index.near[w], #w >= 8 and 2 or 1
    if found then return found end
    local function Fits(v) return Near(w, v, max) end
    found = {}
    for length = #w - max, #w + max do
        local alike = Sift(index, "?" .. length .. w, index.byLen[length] or NONE, Fits)
        if not alike then return nil end
        for k = 1, #alike do found[#found + 1] = alike[k] end
    end
    index.near[w] = found
    return found
end

-- Only a split whose two words meet in one row counts ("hptext"); "afkempower" stays one unknown word.
local function Together(index, a, b)
    if not Has(index, b) then return false end
    local places, key = index.run.places, a .. "+" .. b
    if places[key] ~= nil then return places[key] end
    local pa = Post(index, a)
    local pb = pa and Post(index, b)
    if not pb then return nil end
    if #pa > #pb then pa, pb = pb, pa end
    local rows, met = {}, false
    for k = 1, #pa, 2 do rows[pa[k]] = true end
    for k = 1, #pb, 2 do if rows[pb[k]] then met = true break end end
    places[key] = met
    if Late(index) then return nil end
    return met
end

-- The two words a word is made of, or false. The longest known beginning says most: "Lebensbalken" + "farbe", not
-- "Lebens" + "balkenfarbe".
local function Glued(index, w)
    for k = #w - 2, 2, -1 do
        local a = sub(w, 1, k)
        if Has(index, Stem(a)) then
            local b = sub(w, k + 1)
            local met = Together(index, Stem(a), Stem(b))
            if met == nil then return nil end
            if met then return a, b end
        end
    end
    return false
end

-- A synonym phrase ("cooldown manager") matches rows that carry all of its words, at its weakest field; false when no
-- row does. Built on first use and kept with the index under the phrase itself (a key no single word can be).
local function Phrase(index, terms)
    local key = table.concat(terms, " ")
    if index.cache[key] then return key end
    if index.noPhrase[key] then return false end
    for t = 1, #terms do if not Post(index, terms[t]) then return nil end end
    local rows
    for t = 1, #terms do
        local p, kept = Post(index, terms[t]), {}
        for k = 1, #p, 2 do
            local i, v = p[k], p[k + 1]
            if not rows then kept[i] = v
            elseif rows[i] then kept[i] = rows[i] < v and rows[i] or v end
        end
        rows = kept
    end
    local list = {}
    for i, v in pairs(rows or {}) do list[#list + 1] = i list[#list + 1] = v end
    if #list == 0 then index.noPhrase[key] = true else index.cache[key] = list end
    if Late(index) then return nil end
    return #list > 0 and key
end

-- One group per query word: the row words that stand for it, each with a weight. Nil while a word is not read yet.
local function QueryGroups(index, normalized)
    local syn, own = Synonyms(), LocaleWords()
    local ownStop, ownIntent, ownWeak = own.stop, own.intent, own.weak
    local words, stemmed, groups, wantsSwitch = {}, {}, {}, false
    for word in Spaced(normalized):gmatch("[%w\128-\255]+") do
        -- A lone letter says nothing ("pet s"), except the axes and numbers.
        if #word > 1 or find(word, "^[xyz%d]$") then words[#words + 1] = word end
    end
    -- Two words typed without their space count as two, unless a label uses the word itself ("hptext" is only an id
    -- word; "mouseover" is a label word and stays) or the synonyms name it ("Lebenspunkte").
    for k = #words, 1, -1 do
        local w = words[k]
        local s = Stem(w)
        if #w >= 5 and not (INTENT[w] or ownIntent[w] or STOP[w] or STOP[s] or ownStop[w] or syn[s])
            and not find(w, "[\227-\233]") then
            -- Its own forms, longer words and root come from one pass.
            local inLabel, a, b = ReadHead(index, w) and InLabel(index, s), false, nil
            if inLabel == nil then return nil end
            if not inLabel then a, b = Glued(index, w) end
            if a == nil then return nil end
            if a then
                words[k] = a
                table.insert(words, k + 1, b)
            end
        end
    end
    for k = 1, #words do stemmed[k] = Stem(words[k]) end
    local function Group(alts, weight, subject, equals)
        groups[#groups + 1] = { alts = alts, weight = weight, subject = subject, equals = equals }
    end
    for k = 1, #words do
        local w, s = words[k], stemmed[k]
        if INTENT[w] or ownIntent[w] then
            wantsSwitch = true
            -- A switch word that labels use ("Off hand") still counts, weakly.
            local inLabel = InLabel(index, s)
            if inLabel == nil then return nil end
            if inLabel then Group({ [s] = 1 }, 0.5) end
        elseif not STOP[w] and not STOP[s] and not ownStop[w] then
            if #w >= 3 and not ReadHead(index, w) then return nil end
            local alts, any, equals = {}, false, nil
            local function Alt(term, weight)
                if Has(index, term) and (alts[term] or 0) < weight then alts[term] = weight any = true end
            end
            local weight = WEAK[w] or WEAK[s] or ownWeak[w] and 0.5 or 1
            Alt(s, 1)
            Alt(w, 1)
            if index.roots and Root(w) then Alt(Root(w), 0.7) end
            local list = syn[s]
            for i = 1, list and #list or 0, 2 do
                local term = list[i]
                if type(term) == "table" then
                    term = Phrase(index, term)
                    if term == nil then return nil end
                end
                if term then Alt(term, list[i + 1]) end
                -- A synonym of weight 1 is the same word: however rare one of them is in the menu, they count alike.
                if term and list[i + 1] == 1 and alts[term] then
                    equals = equals or { [s] = alts[s] and true }
                    equals[term] = true
                end
            end
            if stemmed[k + 1] then Alt(s .. stemmed[k + 1], 1) Alt(w .. words[k + 1], 1) end
            if k > 1 then Alt(stemmed[k - 1] .. s, 1) end
            if #w >= 3 then
                local found = Prefixed(index, w, 40)
                if not found then return nil end
                for i = 1, #found do Alt(found[i], any and 0.5 or 0.8) end
            end
            if index.roots and #w >= 5 and not find(w, "[\227-\233]") then
                local found = Compounds(index, w, s)
                if not found then return nil end
                for i = 1, #found do Alt(found[i], any and 0.5 or 0.8) end
            end
            -- Spelling slips and short forms are byte patterns: Chinese pairs have none worth guessing.
            if not any and not find(w, "[\227-\233]") then
                if #s >= 4 then
                    local found = Misspelled(index, s)
                    if not found then return nil end
                    for i = 1, #found do Alt(found[i], 0.75) end
                    if s ~= w then
                        found = Misspelled(index, w)
                        if not found then return nil end
                        for i = 1, #found do Alt(found[i], 0.75) end
                    end
                    if not any and #w <= 6 and not find(w, "%d") then
                        found = Abbreviated(index, w)
                        if not found then return nil end
                        for i = 1, #found do Alt(found[i], 0.6) end
                    end
                elseif #w == 3 and not find(w, "%d") then
                    local found = Abbreviated(index, w)
                    if not found then return nil end
                    for i = 1, #found do Alt(found[i], 0.6) end
                end
            end
            Group(alts, weight, SUBJECT[w] or SUBJECT[s], equals)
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

-- The pages the query names lead. Second result: the query words that name a page ("font": Global Font); a setting
-- called that elsewhere is not the one meant.
local function NamedPages(index, said)
    local named, places, ownWeak = {}, {}, LocaleWords().weak
    -- A group page is named by a word the group pages share ("raid"). Its subject alone ("buffs") also means the player's.
    local shared = {}
    local pageTerms = {}
    for _, rec in ipairs(index.pages) do pageTerms[rec.key] = LabelWords(index, rec.labelNorm or "") end
    for key, terms in pairs(pageTerms) do
        for k = 1, find(key, "^gf_") and #terms or 0 do shared[terms[k]] = (shared[terms[k]] or 0) + 1 end
    end
    for key, terms in pairs(pageTerms) do
        local group = find(key, "^gf_")
        for k = 1, #terms do
            local term = terms[k]
            if said[term] and not (WEAK[term] or ownWeak[term]) and (not group or shared[term] > 1) then
                named[key], places[said[term]] = true, true
            end
        end
    end
    return named, places
end

-- One slice of adding up what each query word says about each row; true once all have spoken.
local function AddHits(index, run)
    local groups, n = run.groups, #index.records
    local areaField, areaCover, wordPower = Rank.FIELD_AREA, Rank.AREA_COVER, Rank.WORD_POWER
    local scores, hits, inArea, exact, all, strong = run.scores, run.hits, run.inArea, run.exact, run.all, run.strong
    while groups[run.group] do
        local group, part = groups[run.group], run.part
        if not part then
            part = { best = {}, sure = {}, context = {}, terms = {}, same = 0, term = 1, at = 1 }
            for term in pairs(group.equals or {}) do
                local list = Post(index, term)
                if not list then return false end
                part.same = part.same + #list / 2
            end
            for term in pairs(group.alts) do
                if not Post(index, term) then return false end
                part.terms[#part.terms + 1] = term
            end
            run.part = part
        end
        local best, sure, context = part.best, part.sure, part.context
        while part.terms[part.term] do
            local term = part.terms[part.term]
            local weight, p, equals = group.alts[term], Post(index, term), group.equals
            local own = p.own
            local idf = log(1 + n / (equals and equals[term] and part.same or own and own > 0 and own or #p / 2)) * weight
            local last = math.min(part.at + 1023, #p)
            for k = part.at, last, 2 do
                local i, v = p[k], idf * p[k + 1]
                local b = best[i]
                if not b or b < v then best[i] = v end
                if weight >= 0.9 then sure[i] = true end
                if p[k + 1] > areaField then context[i] = nil elseif not b then context[i] = true end
            end
            if last < #p then
                part.at = last + 1
            else
                part.term, part.at = part.term + 1, 1
                if weight >= 0.9 then strong[term] = run.group end
                for word in term:gmatch("%S+") do all[word] = true end
                all[term] = true
            end
            if Late(index) then return false end
        end
        local weight, seen = group.weight, 0
        for i, v in next, best, part.row do
            scores[i] = (scores[i] or 0) + v ^ wordPower * weight
            hits[i] = (hits[i] or 0) + (context[i] and weight * areaCover or weight)
            if sure[i] then exact[i] = (exact[i] or 0) + 1 end
            if group.subject then inArea[i] = (inArea[i] or 0) + 1 end
            seen = seen + 1
            if seen % 256 == 0 and Late(index) then
                part.row = i
                return false
            end
        end
        run.total = run.total + weight
        if group.subject then run.subjects = run.subjects + 1 end
        run.group, run.part = run.group + 1, nil
        if Late(index) then return false end
    end
    return true
end

-- Keeps the best `limit` rows in order (insertion into a short list; ties by tie order, then menu order). Nil when the
-- time is up first.
local function BestRows(index, run)
    local groups, wantsSwitch, limit, total, subjects = run.groups, run.wantsSwitch, run.limit, run.total, run.subjects
    local hits, inArea, all, strong = run.hits, run.inArea, run.all, run.strong
    local coverPower, labelBonus, labelLength, switchBonus = Rank.COVER_POWER, Rank.LABEL_BONUS, Rank.LABEL_LENGTH,
        Rank.SWITCH_BONUS
    if not run.named then
        run.named, run.pageWords = NamedPages(index, strong)
        run.ranked, run.top, run.count = {}, {}, 0
    end
    local named, pageWords, ranked, top, count, seen = run.named, run.pageWords, run.ranked, run.top, run.count, 0
    local properties, records = index.properties, index.records
    for i, score in next, run.scores, run.row do
        local rec = records[i]
        local property = properties[i]
        if property == nil then
            property = Rank.Property(rec) or false
            properties[i] = property
        end
        local cover = hits[i] / total
        local own, said = LabelWords(index, rec.labelNorm or ""), 0
        for k = 1, #own do if all[own[k]] then said = said + 1 end end
        score = score * cover ^ coverPower * (1 + labelBonus * (#own > 0 and said / #own or 0)) / (1 + labelLength * #own)
        if wantsSwitch and rec.kind == "toggle" then score = score * switchBonus end
        -- Settings on the page the query names ("font": Global Font) come before others that share the word.
        local here = named[rec.key]
        if here then score = score * Rank.PLACE_BONUS end
        local word = strong[property]
        if word and (here or not pageWords[word]) then score = score * Rank.OWN_BONUS end
        -- One broad word ("color") means the place of that name before one of its settings.
        if #groups == 1 and not wantsSwitch and rec.kind == "page" and said == #own then score = score * Rank.PAGE_BONUS end
        if (inArea[i] or 0) < subjects then score = score * Rank.SUBJECT_MISS end
        if count < limit or score > top[count] or (score == top[count] and RowOrder(index, i) < RowOrder(index, ranked[count])) then
            local at = count < limit and count + 1 or count
            while at > 1 and (top[at - 1] < score or (top[at - 1] == score and RowOrder(index, ranked[at - 1]) > RowOrder(index, i))) do
                top[at], ranked[at] = top[at - 1], ranked[at - 1]
                at = at - 1
            end
            top[at], ranked[at] = score, i
            if count < limit then count = count + 1 end
        end
        seen = seen + 1
        if seen % 64 == 0 and Late(index) then
            run.row, run.count = i, count
            return nil
        end
    end
    -- Whether the best row carries every query word itself (not only a prefix, root or slip of it); the caller
    -- trusts the clause matcher more when it does not.
    ranked.named = named
    ranked.broad = #groups == 1 and not wantsSwitch
    ranked.covered = count > 0 and (run.exact[ranked[1]] or 0) >= #groups
    for k = 1, count do
        local rec = records[ranked[k]]
        rec.wordScore, ranked[k] = top[k], rec
    end
    return ranked
end

local function Answer(index, run)
    if not run.groups then
        local groups, wantsSwitch = QueryGroups(index, run.text)
        if not groups then return nil end
        if #groups == 0 then return {} end
        run.groups, run.wantsSwitch = groups, wantsSwitch
    end
    return AddHits(index, run) and BestRows(index, run) or nil
end

--- Rows ranked for a normalized query: best first, at most `limit`; nil when the deadline passed first (what was
--- read or scored stays with the index, so asking again goes on from there). Each row gets rec.wordScore.
function Rank.Search(index, normalized, limit, deadline)
    if not (index and index.ready) or type(normalized) ~= "string" then return {} end
    limit = limit or 40
    local run = index.scoring
    if not (run and run.text == normalized and run.limit == limit) then
        run = { text = normalized, limit = limit, places = {}, scores = {}, hits = {}, inArea = {}, exact = {}, all = {},
            strong = {}, group = 1, total = 0, subjects = 0 }
        index.scoring = run
        if formCount >= MAX_QUERY_FORMS then
            stems, roots, abbreviationPatterns, formCount = {}, {}, {}, 0
            index.near, index.heads = {}, {}
        end
    end
    index.run, index.deadline = run, deadline
    local ranked = Answer(index, run)
    index.run, index.deadline = nil, nil
    if ranked then index.scoring = nil end
    return ranked
end

--- Word caches filled while building and querying (word forms, setting words, synonyms); rebuilt on next use.
function Rank.ReleaseCaches()
    stems, roots, abbreviationPatterns, synonyms, formCount = {}, {}, {}, nil, 0
    localeLists, localeKey = { stop = {}, intent = {}, weak = {} }, nil
end
