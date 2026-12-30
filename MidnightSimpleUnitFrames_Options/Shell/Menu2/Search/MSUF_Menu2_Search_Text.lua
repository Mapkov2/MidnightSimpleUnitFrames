-- Menu2 search text index: provides normalized labels and help strings for Search.
-- Keep entries data-like and side-effect free so lookup remains deterministic.
local addonName, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Search = M.Search or {}
M.Search = Search
local SearchData = M.SearchData or {}
local Text = Search.Text or {}
Search.Text = Text

-- Search text utilities and shared search UI context.
-- Normalizes labels, placeholder text, content metrics, and keyword tables for index/render/
-- routing shards. This file should not expand sections or select controls by itself.
local function ContentMetrics()
    local w, h = 720, 520
    if type(M.GetContentMetrics) == "function" then
        local cw, ch = M.GetContentMetrics()
        w = tonumber(cw) or w
        h = tonumber(ch) or h
    end
    return w, h
end

local function ContentWidth()
    local w = ContentMetrics()
    return w
end

local function ContentHeight()
    local _, h = ContentMetrics()
    return h
end

local SEARCH_KEYWORDS, SEARCH_TEXT_FOLDS, SEARCH_UTF_PUNCTUATION = SearchData.KEYWORDS or {}, SearchData.TEXT_FOLDS or {}, SearchData.UTF_PUNCTUATION or {}

local function TrimText(text)
    text = tostring(text or "")
    if not text:find("^%s") and not text:find("%s$") then return text end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- The first `limit` bytes of text, shortened so the cut never ends inside a
--- UTF-8 character: a continuation byte (128-191) after the cut moves it back.
local function Utf8BytePrefix(text, limit)
    if #text <= limit then return text end
    local cut = limit
    while cut > 0 do
        local nextByte = string.byte(text, cut + 1)
        if not nextByte or nextByte < 128 or nextByte >= 192 then break end
        cut = cut - 1
    end
    return text:sub(1, cut)
end

--- Characters, not bytes: one per ASCII byte and per UTF-8 lead byte.
local function CharCount(text)
    if not text:find("[\128-\255]") then return #text end
    local count = 0
    for i = 1, #text do
        local b = string.byte(text, i)
        if b < 128 or (b >= 194 and b <= 244) then count = count + 1 end
    end
    return count
end

local function ShortLabel(text, limit) return M.ShortenUtf8(TrimText(text), tonumber(limit) or 22) end

--- The width of text in Latin letters: a CJK or Hangul character (three bytes, lead byte 227 or higher) takes two.
local function Columns(text) return CharCount(text) + select(2, text:gsub("[\227-\239]", "")) end

-- A long result path keeps its last place whole: look-alike rows differ there ("Main hand" / "Off hand").
local function ShortPath(path, limit)
    path, limit = TrimText(path), tonumber(limit) or 22
    if Columns(path) <= limit then return path end
    local last = path:match(".* > (.-)$")
    if not last or Columns(last) + 6 > limit then return ShortLabel(path, limit) end
    local head = path:sub(1, #path - #last - 3)
    while head and Columns(head) + Columns(last) + 9 > limit do head = head:match("^.- > (.*)$") end
    return head and ("... > " .. head .. " > " .. last) or ("... > " .. last)
end


local function SearchPlaceholderText()
    -- The placeholder is translated through Menu2, but always has an English fallback so the
    -- search box remains useful when locale data loads late.
    local text = M.Tr("Search or ask a question")
    if type(text) ~= "string" or text == "" then text = "Search or ask a question" end
    return text
end
local function SearchBoxHasText(searchBox)
    if not (searchBox and searchBox.GetText) then return false end
    return (searchBox:GetText() or ""):match("%S") ~= nil
end

-- Existing localized questions, all available without Suite. Pick once per focus,
-- never on a timer or while the player is typing.
local examples = {
    "How do I hide the combat timer?",
    "Where is HP?",
    "How do I change castbars?",
    "How do I undo a change?",
    "How do I change fonts and text?",
    "How do I unlock or move frames?",
    "How do I resize party or raid frames?",
}
local function RefreshSearchPlaceholder(searchBox)
    if not searchBox then return end
    local focused = searchBox.HasFocus and searchBox:HasFocus()
    local index = searchBox._msuf2Example
    if focused and not searchBox._msuf2ExampleShown then
        index = index and (index - 1 + math.random(#examples - 1)) % #examples + 1 or 1
        searchBox._msuf2Example = index
    end
    searchBox._msuf2ExampleShown = focused
    local text = focused and M.Tr(examples[index]) or SearchPlaceholderText()
    if searchBox.Instructions and searchBox.Instructions.SetText then
        searchBox.Instructions:SetText(text)
    end
    if searchBox._msuf2SearchPlaceholder ~= searchBox.Instructions
        and searchBox._msuf2SearchPlaceholder and searchBox._msuf2SearchPlaceholder.SetText then
        searchBox._msuf2SearchPlaceholder:SetText(text)
    end
end

local function UpdateSearchPlaceholder(searchBox)
    if not searchBox then return end
    local placeholder = searchBox._msuf2SearchPlaceholder
    if not placeholder then return RefreshSearchPlaceholder(searchBox) end
    if SearchBoxHasText(searchBox) then
        placeholder:Hide()
    else
        RefreshSearchPlaceholder(searchBox)
        placeholder:Show()
    end
end

--- string.lower folds ASCII only. Cyrillic capitals are two-byte UTF-8:
--- U+0400-U+040F (\208\128-\143) lower to U+0450-U+045F (\209\144-\159),
--- U+0410-U+041F (\208\144-\159) to U+0430-U+043F (\208\176-\191) and
--- U+0420-U+042F (\208\160-\175) to U+0440-U+044F (\209\128-\143). Ё and ё
--- fold to е, the spelling most typed queries use.
local UTF_FOLD = { ["\208\129"] = "\208\181", ["\209\145"] = "\208\181" }
for b = 128, 175 do
    local capital = "\208" .. string.char(b)
    if not UTF_FOLD[capital] then
        UTF_FOLD[capital] = (b < 144 and ("\209" .. string.char(b + 16)))
            or (b < 160 and ("\208" .. string.char(b + 32)))
            or ("\209" .. string.char(b - 32))
    end
end

-- Each supported replacement is one UTF-8 character. Scan accented labels
-- and translated descriptions once, irrespective of the number of folds.
UTF_FOLD["\195\132"], UTF_FOLD["\195\164"] = "ae", "ae"
UTF_FOLD["\195\150"], UTF_FOLD["\195\182"] = "oe", "oe"
UTF_FOLD["\195\156"], UTF_FOLD["\195\188"] = "ue", "ue"
UTF_FOLD["\195\159"] = "ss"
for from, to in pairs(SEARCH_TEXT_FOLDS) do UTF_FOLD[from] = to end
for i = 1, #SEARCH_UTF_PUNCTUATION do UTF_FOLD[SEARCH_UTF_PUNCTUATION[i]] = " " end

-- Literal filters keep punctuation in names, setting keys and spell searches.
function Text.FoldSearchCase(text)
    text = tostring(text or "")
    -- The Latin and Cyrillic folds use two-byte letters. Skip the punctuation folds.
    if text:find("[\195\208\209]") then text = text:gsub("[\195\208\209][\128-\191]", UTF_FOLD) end
    return string.lower(text)
end

local NORMALIZED_TEXT_CACHE_LIMIT = 4096
local NORMALIZED_TEXT_CACHE_MAX_SOURCE_LEN = 256
-- Two generations: a full cache becomes the previous one instead of being
-- dropped, so a long index build keeps its repeated strings (bounded at twice
-- the limit). Answers are pure, so a hit in either generation is exact.
local normalizedTextCache, normalizedTextCacheOld, normalizedTextCacheCount = {}, {}, 0
local function RememberNormalized(source, text)
    if normalizedTextCacheCount >= NORMALIZED_TEXT_CACHE_LIMIT then
        normalizedTextCacheOld, normalizedTextCache, normalizedTextCacheCount = normalizedTextCache, {}, 0
    end
    normalizedTextCache[source] = text
    normalizedTextCacheCount = normalizedTextCacheCount + 1
    return text
end
local function NormalizeSearchText(text)
    -- Cache keys are source strings: a repeated string returns before tostring.
    local hit = normalizedTextCache[text]
    if hit ~= nil then return hit end
    text = tostring(text or "")
    local source = text
    local cacheable = #source <= NORMALIZED_TEXT_CACHE_MAX_SOURCE_LEN
    if cacheable then
        local cached = normalizedTextCache[source]
        if cached ~= nil then return cached end
        cached = normalizedTextCacheOld[source]
        if cached ~= nil then return RememberNormalized(source, cached) end
    end
    if text:find("|", 1, true) then
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    end
    if text:find("[\128-\255]") then
        text = text:gsub("[\194-\239][\128-\191][\128-\191]?", UTF_FOLD)
        text = text:gsub("[\240-\244][\128-\191][\128-\191][\128-\191]", " ")
    end
    text = string.lower(text)
    -- Keep the common dungeon shorthand searchable as words on both queries
    -- and live companion controls (whose labels say "Mythic+").
    if text:find("+", 1, true) then
        text = text:gsub("[/\\_%-%.:;,%(%)]", " ")
        text = text:gsub("%f[%w]myhtic%s*%+", "mythic plus ")
        text = text:gsub("%f[%w]mythic%s*%+", "mythic plus ")
        text = text:gsub("%f[%w]m%s*%+", "mythic plus ")
    end
    -- One pass over provider text for ASCII separators. These byte ranges
    -- leave digits, letters and every byte of a UTF-8 character intact.
    text = text:gsub("[\001-\047\058-\064\091-\096\123-\127]+", " ")
    -- Every whitespace run is one space now, so trimming drops at most one
    -- space per end (TrimText's "%s$" probe scans the whole string).
    if string.byte(text, 1) == 32 then text = text:sub(2) end
    if string.byte(text, -1) == 32 then text = text:sub(1, -2) end
    if cacheable then RememberNormalized(source, text) end
    return text
end

local DISPLAY_TEXT_CACHE_LIMIT = 4096
local DISPLAY_TEXT_CACHE_MAX_SOURCE_LEN = 256
local displayTextCache, displayTextCacheOld, displayTextCacheCount = {}, {}, 0
local function RememberDisplay(source, text)
    if displayTextCacheCount >= DISPLAY_TEXT_CACHE_LIMIT then
        displayTextCacheOld, displayTextCache, displayTextCacheCount = displayTextCache, {}, 0
    end
    displayTextCache[source] = text
    displayTextCacheCount = displayTextCacheCount + 1
    return text
end
local function DisplaySearchText(text)
    local hit = displayTextCache[text]
    if hit ~= nil then return hit end
    text = tostring(text or "")
    local source = text
    local cacheable = #source <= DISPLAY_TEXT_CACHE_MAX_SOURCE_LEN
    if cacheable then
        local cached = displayTextCache[source]
        if cached ~= nil then return cached end
        cached = displayTextCacheOld[source]
        if cached ~= nil then return RememberDisplay(source, cached) end
    end
    if text:find("|", 1, true) then
        text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    end
    text = text:gsub("%s+", " ")
    if string.byte(text, 1) == 32 then text = text:sub(2) end
    if string.byte(text, -1) == 32 then text = text:sub(1, -2) end
    if cacheable then RememberDisplay(source, text) end
    return text
end

local SEARCH_LOCALE_KEY_PREFIX = "MSUF2_SEARCH_"
local SEARCH_DEFAULT_LOCALE = "enUS"
local SEARCH_LOCALE_TEXT_CACHE = {}

local function IsSearchLocaleKey(text)
    return type(text) == "string" and text:find(SEARCH_LOCALE_KEY_PREFIX, 1, true) == 1
end

local function SearchEffectiveLocale()
    -- The first-party resolver returns this exact value. Prefer the direct
    -- field on the high-volume search-index path while retaining fallbacks
    -- for isolated load/test environments.
    if type(MSUF.LOCALE) == "string" and MSUF.LOCALE ~= "" then return MSUF.LOCALE end
    if type(MSUF.GetEffectiveLocale) == "function" then
        local locale = MSUF.GetEffectiveLocale()
        if type(locale) == "string" and locale ~= "" then return locale end
    end
    if type(_G.GetLocale) == "function" then
        local locale = _G.GetLocale()
        if type(locale) == "string" and locale ~= "" then return locale end
    end
    return SEARCH_DEFAULT_LOCALE
end

local function AddUniqueSearchPart(parts, seen, text)
    if text == "" or seen[text] then return end
    seen[text] = true
    parts[#parts + 1] = text
end

local function Translation(text, translated)
    translated = translated and translated ~= text and DisplaySearchText(translated)
    return translated ~= "" and translated or nil
end
-- The answers are shared: callers only read them. Most texts have none.
local NO_TRANSLATIONS = {}
local function SearchLocaleTranslations(text)
    if type(text) ~= "string" then text = tostring(text or "") end
    -- SearchEffectiveLocale's own first answer, without the call.
    local locale = MSUF.LOCALE
    if type(locale) ~= "string" or locale == "" then locale = SearchEffectiveLocale() end
    local localeCache = SEARCH_LOCALE_TEXT_CACHE[locale]
    if not localeCache then
        localeCache = {}
        SEARCH_LOCALE_TEXT_CACHE[locale] = localeCache
    end
    local cached = localeCache[text]
    if cached then return cached end

    local first = type(M.Tr) == "function" and Translation(text, M.Tr(text)) or nil
    local L = type(MSUF.RegisterLocale) == "function" and MSUF.RegisterLocale(locale)
    local second = L and Translation(text, L[text]) or nil
    if first == nil then first, second = second, nil end
    local out = NO_TRANSLATIONS
    if second and second ~= first then out = { first, second } elseif first then out = { first } end
    localeCache[text] = out
    return out
end

local function SearchDisplayText(text)
    text = DisplaySearchText(text)
    if text == "" then return "" end
    local translations = SearchLocaleTranslations(text)
    if #translations > 0 then return translations[1] end
    if IsSearchLocaleKey(text) then return "" end
    return text
end

local addSearchTextSeenScratch = {}
local addSearchTextSeenScratchBusy = false
local function AddSearchText(parts, text)
    if text == nil then return end
    text = DisplaySearchText(text)
    if text == "" then return end
    local translations = SearchLocaleTranslations(text)
    -- No translation, or one (never ""): append without the duplicate guard,
    -- which only a longer list needs. Same parts, same order.
    -- text is a display string here, so the locale-key test is IsSearchLocaleKey's find.
    if #translations == 0 then
        if text:find(SEARCH_LOCALE_KEY_PREFIX, 1, true) ~= 1 then parts[#parts + 1] = text end
        return
    elseif #translations == 1 then
        local translated = translations[1]
        parts[#parts + 1] = translated
        if translated ~= text and text:find(SEARCH_LOCALE_KEY_PREFIX, 1, true) ~= 1 then parts[#parts + 1] = text end
        return
    end
    local wasBusy = addSearchTextSeenScratchBusy
    local seen = wasBusy and {} or addSearchTextSeenScratch
    addSearchTextSeenScratchBusy = true
    local firstAdded = #parts + 1
    local translations = SearchLocaleTranslations(text)
    if #translations > 0 then
        for i = 1, #translations do
            AddUniqueSearchPart(parts, seen, translations[i])
        end
        if not IsSearchLocaleKey(text) then
            AddUniqueSearchPart(parts, seen, text)
        end
    elseif not IsSearchLocaleKey(text) then
        AddUniqueSearchPart(parts, seen, text)
    end
    for i = firstAdded, #parts do seen[parts[i]] = nil end
    addSearchTextSeenScratchBusy = wasBusy
end

local function AddSearchTextVariants(out, seen, text)
    local translations = SearchLocaleTranslations(text)
    if #translations > 0 then
        for i = 1, #translations do
            AddUniqueSearchPart(out, seen, translations[i])
        end
        if not IsSearchLocaleKey(text) then
            AddUniqueSearchPart(out, seen, DisplaySearchText(text))
        end
    elseif not IsSearchLocaleKey(text) then
        AddUniqueSearchPart(out, seen, DisplaySearchText(text))
    end
end

local function AddRawSearchText(parts, text)
    if text == nil then return end
    text = tostring(text)
    if text ~= "" then parts[#parts + 1] = text end
end

local function SearchTextVariants(text)
    local out, seen = {}, {}
    AddSearchTextVariants(out, seen, text)
    return out
end

local SEARCH_TOGGLE_ACTION_KEYWORDS = "MSUF2_SEARCH_TOGGLE_ACTION_KEYWORDS"
local SEARCH_TOGGLE_PATTERNS = "MSUF2_SEARCH_TOGGLE_PATTERNS"
local SEARCH_DROPDOWN_ACTION_KEYWORDS = "MSUF2_SEARCH_DROPDOWN_ACTION_KEYWORDS"
local SEARCH_DROPDOWN_PATTERNS = "MSUF2_SEARCH_DROPDOWN_PATTERNS"
local SEARCH_SEGMENT_ACTION_KEYWORDS = "MSUF2_SEARCH_SEGMENT_ACTION_KEYWORDS"
local SEARCH_SEGMENT_PATTERNS = "MSUF2_SEARCH_SEGMENT_PATTERNS"
local SEARCH_SLIDER_ACTION_KEYWORDS = "MSUF2_SEARCH_SLIDER_ACTION_KEYWORDS"
local SEARCH_SLIDER_PATTERNS = "MSUF2_SEARCH_SLIDER_PATTERNS"
local SEARCH_COLOR_ACTION_KEYWORDS = "MSUF2_SEARCH_COLOR_ACTION_KEYWORDS"
local SEARCH_COLOR_PATTERNS = "MSUF2_SEARCH_COLOR_PATTERNS"
local SEARCH_BUTTON_ACTION_KEYWORDS = "MSUF2_SEARCH_BUTTON_ACTION_KEYWORDS"
local SEARCH_BUTTON_PATTERNS = "MSUF2_SEARCH_BUTTON_PATTERNS"
local SEARCH_TEXTINPUT_ACTION_KEYWORDS = "MSUF2_SEARCH_TEXTINPUT_ACTION_KEYWORDS"
local SEARCH_TEXTINPUT_PATTERNS = "MSUF2_SEARCH_TEXTINPUT_PATTERNS"

local SEARCH_KIND_ACTION_KEYWORDS = {
    toggle = SEARCH_TOGGLE_ACTION_KEYWORDS,
    dropdown = SEARCH_DROPDOWN_ACTION_KEYWORDS,
    segment = SEARCH_SEGMENT_ACTION_KEYWORDS,
    slider = SEARCH_SLIDER_ACTION_KEYWORDS,
    color = SEARCH_COLOR_ACTION_KEYWORDS,
    button = SEARCH_BUTTON_ACTION_KEYWORDS,
    textinput = SEARCH_TEXTINPUT_ACTION_KEYWORDS,
}

local SEARCH_KIND_PATTERNS = {
    toggle = SEARCH_TOGGLE_PATTERNS,
    dropdown = SEARCH_DROPDOWN_PATTERNS,
    segment = SEARCH_SEGMENT_PATTERNS,
    slider = SEARCH_SLIDER_PATTERNS,
    color = SEARCH_COLOR_PATTERNS,
    button = SEARCH_BUTTON_PATTERNS,
    textinput = SEARCH_TEXTINPUT_PATTERNS,
}

local function AddToggleQuestionSearchText(parts, label)
    label = DisplaySearchText(label)
    if label == "" then return end
    AddRawSearchText(parts, "toggle " .. label)
end

local function AddControlQuestionSearchText(parts, label, kind, values)
    label = DisplaySearchText(label)
    if label == "" then return end

    kind = kind or "control"
    AddRawSearchText(parts, kind .. " " .. label)

    if type(values) ~= "table" then return end
    local limit = math.min(#values, 12)
    for i = 1, limit do
        local value = values[i]
        if type(value) == "table" then value = value.text or value.label or value.name or value.title or value.value or value.key end
        if value ~= nil then AddRawSearchText(parts, label .. " " .. tostring(value)) end
    end
end


Text.ContentMetrics = ContentMetrics
Text.ContentWidth = ContentWidth
Text.ContentHeight = ContentHeight
Text.TrimText = TrimText
Text.ShortLabel = ShortLabel
Text.ShortPath = ShortPath
Text.Utf8BytePrefix = Utf8BytePrefix
Text.CharCount = CharCount
--- Query length as the minimum-length rule counts it: characters of the
--- normalized query, so one Cyrillic or CJK character is not two or three.
Text.QueryLength = function(query) return CharCount(NormalizeSearchText(query)) end
Text.SearchPlaceholderText = SearchPlaceholderText
Text.SearchBoxHasText = SearchBoxHasText
Text.RefreshSearchPlaceholder = RefreshSearchPlaceholder
Text.UpdateSearchPlaceholder = UpdateSearchPlaceholder
Text.NormalizeSearchText = NormalizeSearchText
Text.DisplaySearchText = DisplaySearchText
Text.IsSearchLocaleKey = IsSearchLocaleKey
Text.SearchEffectiveLocale = SearchEffectiveLocale
Text.SearchLocaleTranslations = SearchLocaleTranslations
Text.SearchDisplayText = SearchDisplayText
-- Build-time context only: keep terse labels such as Enable searchable by
-- their section and by readable words from the persisted setting path.
function Text.ControlContext(value)
    return type(value) == "string" and value:gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2"):gsub("[_.]", " ") or ""
end
-- Preserve the full translation key, then bound each resolved description.
function Text.AddSearchDescription(parts, text, limit)
    local first = #parts + 1
    AddSearchText(parts, text)
    for i = first, #parts do parts[i] = Utf8BytePrefix(NormalizeSearchText(parts[i]), limit) end
end
Text.AddSearchText = AddSearchText
Text.AddSearchTextVariants = AddSearchTextVariants
Text.AddRawSearchText = AddRawSearchText
Text.SearchTextVariants = SearchTextVariants
Text.AddToggleQuestionSearchText = AddToggleQuestionSearchText
Text.AddControlQuestionSearchText = AddControlQuestionSearchText
Text.KEYWORDS = SEARCH_KEYWORDS
Text.KIND_ACTION_KEYWORDS = SEARCH_KIND_ACTION_KEYWORDS
Text.KIND_PATTERNS = SEARCH_KIND_PATTERNS
Text.ClearLocaleCaches = function()
    SEARCH_LOCALE_TEXT_CACHE = {}
    normalizedTextCache, normalizedTextCacheOld, normalizedTextCacheCount = {}, {}, 0
    displayTextCache, displayTextCacheOld, displayTextCacheCount = {}, {}, 0
end
