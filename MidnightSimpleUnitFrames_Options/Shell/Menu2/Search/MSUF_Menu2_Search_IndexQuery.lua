-- Search state, invalidation and shared limits.
--- Shell/Menu2/Search/MSUF_Menu2_Search_IndexQuery.lua
--- Cold-path search indexing, query scoring, target routing, and navigation.
---
--- Owns: search registry, background index construction, query matching,
--- route resolution, and anchor scrolling. Result UI rendering lives in
--- MSUF_Menu2_Search_Render.lua; public wrappers live in Search_API.lua.
local MSUF = select(2, ...)
local Parts = {}
MSUF.SearchIndexParts = Parts
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local C_Timer = M.MenuTimer or _G.C_Timer

local T = M.Theme
local W = M.Widgets
local Search = M.Search or {}
M.Search = Search
local SearchData = M.SearchData or {}
local NAV_ITEMS = M.navItems or {}


local byte = string.byte

local SearchText = Search.Text or {}
local ContentWidth, ContentHeight, TrimText, ShortLabel = SearchText.ContentWidth, SearchText.ContentHeight, SearchText.TrimText, SearchText.ShortLabel
local SearchPlaceholderText, SearchBoxHasText = SearchText.SearchPlaceholderText, SearchText.SearchBoxHasText
local RefreshSearchPlaceholder, UpdateSearchPlaceholder = SearchText.RefreshSearchPlaceholder, SearchText.UpdateSearchPlaceholder
local NormalizeSearchText, DisplaySearchText = SearchText.NormalizeSearchText, SearchText.DisplaySearchText
local SearchEffectiveLocale, SearchDisplayText, AddSearchText = SearchText.SearchEffectiveLocale, SearchText.SearchDisplayText, SearchText.AddSearchText
local AddRawSearchText, AddToggleQuestionSearchText = SearchText.AddRawSearchText, SearchText.AddToggleQuestionSearchText
local AddControlQuestionSearchText = SearchText.AddControlQuestionSearchText
local SEARCH_KEYWORDS = SearchText.KEYWORDS or SearchData.KEYWORDS or {}

local MIN_SEARCH_QUERY_LEN = 2
local SEARCH_TEXT_MAX_LEN = 170
local SEARCH_INPUT_DEBOUNCE_SEC = 0.06
local SEARCH_MAX_RESULTS = 48
local SEARCH_VISIBLE_RESULTS = 12
local SEARCH_MIN_RESULT_SCORE = 40
local SEARCH_MAX_RAW_WORDS = 12
local SEARCH_MAX_QUERY_CLAUSES = 8
local SEARCH_MAX_TERMS_PER_CLAUSE = 18
local SEARCH_MAX_RECORD_TOKENS = 90
local SEARCH_CONTROL_MAX_TOKENS = 36
local SEARCH_CONTROL_HAYSTACK_MAX_LEN = 1200
-- Shared empty result, so a combat-gated read never allocates.
local EMPTY_SEARCH_RECORDS = {}
local SEARCH_STATE = {
    records = nil,
    recordsDirty = true,
    -- Bumped by every invalidation; a sliced index build resumes only while
    -- nothing outside its own slices changed it.
    dirtySerial = 0,
    indexing = false,
    indexQueue = nil,
    inputSerial = 0,
    registrySerial = 0,
    aliasTypoKeys = nil,
    aliasTypoCache = {},
    queryClauseCacheNorm = nil,
    queryClauseCacheClauses = nil,
    registry = {},
    registryByPage = {},
    registryRecords = {},
    -- Page-list index of the last id a page move removed (a lookup hint).
    registryMoveAt = nil,
    -- IsSearchableDisplayText answers by source string (bounded).
    searchableText = {},
    searchableTextCount = 0,
    localeKey = nil,
    -- Runtime search providers (M.RegisterSearchProvider) by name, and their
    -- records, built on first use and dropped with the locale caches.
    providers = {},
    providerCache = nil,
    availability = {},
}
M.searchRegistry = SEARCH_STATE.registry

local function MarkSearchIndexDirty()
    SEARCH_STATE.recentQueries = nil
    SEARCH_STATE.recordsDirty = true
    SEARCH_STATE.recordsReady = false
    SEARCH_STATE.dirtySerial = SEARCH_STATE.dirtySerial + 1
    if SEARCH_STATE.watched then Parts.SearchIndexBuild.WakeInput() end
end

local function ClearSearchLocaleCaches()
    if SearchText.ClearLocaleCaches then SearchText.ClearLocaleCaches() end
    SEARCH_STATE.queryClauseCacheNorm = nil
    SEARCH_STATE.queryClauseCacheClauses = nil
    SEARCH_STATE.registryRecords = {}
    SEARCH_STATE.providerCache = nil
    SEARCH_STATE.dirtySerial = SEARCH_STATE.dirtySerial + 1
end

local function EnsureSearchLocaleFresh()
    -- SearchEffectiveLocale returns MSUF.LOCALE whenever it is a non-empty
    -- string, and a stored key is always one, so a match needs no call.
    if SEARCH_STATE.localeKey ~= nil and MSUF.LOCALE == SEARCH_STATE.localeKey then return end
    local localeKey = SearchEffectiveLocale()
    if SEARCH_STATE.localeKey == localeKey then return end
    SEARCH_STATE.localeKey = localeKey
    ClearSearchLocaleCaches()
    MarkSearchIndexDirty()
end

local function SearchCombatLocked()
    return (M.IsConfigCombatLocked and M.IsConfigCombatLocked())
        or (_G.InCombatLockdown and _G.InCombatLockdown())
        or (_G.UnitAffectingCombat and _G.UnitAffectingCombat("player"))
end

local function SearchMenuClosed()
    return not (M.frame and M.frame.IsShown and M.frame:IsShown())
end

--- Ends the pending search. Its index build ends too, unless `keepBuild`: an emptied field is typed in again.
local function CancelSearchBackgroundIndex(keepBuild)
    local request = SEARCH_STATE.request
    if request and request.delay then request.delay:Cancel() end
    SEARCH_STATE.watched, SEARCH_STATE.waitSince = nil, nil
    SEARCH_STATE.inputSerial = SEARCH_STATE.inputSerial + 1
    -- A search cut off before it ran left an empty list labelled with its query.
    -- Forget the label, so the next paint searches again instead of showing
    -- "no match" for a query nobody answered.
    if M.searchResultsPending then
        M.searchResultsQuery = nil
        Search._Render.ReleaseResults()
    end
    M.searchResultsPending = nil
    SEARCH_STATE.request = nil
    if keepBuild == true then return end
    if SEARCH_STATE.sliceTask then SEARCH_STATE.sliceTask:Cancel() end
    SEARCH_STATE.sliceTask, SEARCH_STATE.sliceQueued = nil, nil
    SEARCH_STATE.indexing = false
    SEARCH_STATE.indexQueue, SEARCH_STATE.readyCallbacks = nil, nil
end

local SEARCH_NOISE_TEXT, SEARCH_STOP_WORDS = SearchData.NOISE_TEXT or {}, SearchData.STOP_WORDS or {}
local SEARCH_QUERY_SOFT_STOP_WORDS, SEARCH_QUERY_ALIASES = SearchData.QUERY_SOFT_STOP_WORDS or {}, SearchData.QUERY_ALIASES or {}
local SEARCH_DISPEL_DEBUFF_KEYWORDS, SEARCH_HIGHLIGHT_BORDER_KEYWORDS = SearchData.DISPEL_DEBUFF_KEYWORDS or {}, SearchData.HIGHLIGHT_BORDER_KEYWORDS or {}
local SEARCH_DISPEL_OVERLAY_KEYWORDS, SEARCH_DEBUFF_STRIPE_KEYWORDS = SearchData.DISPEL_OVERLAY_KEYWORDS or {}, SearchData.DEBUFF_STRIPE_KEYWORDS or {}
local SEARCH_BLIZZARD_DISPEL_KEYWORDS = SearchData.BLIZZARD_DISPEL_KEYWORDS or {}
local SEARCH_UNIT_AURA_DISPEL_KEYWORDS = SearchData.UNIT_AURA_DISPEL_KEYWORDS or {}
local SEARCH_DASHBOARD_RECOVERY_KEYWORDS = SearchData.DASHBOARD_RECOVERY_KEYWORDS or {}
local SEARCH_DASHBOARD_DISCORD_KEYWORDS = SearchData.DASHBOARD_DISCORD_KEYWORDS or {}
local SEARCH_DASHBOARD_SUPPORT_KEYWORDS = SearchData.DASHBOARD_SUPPORT_KEYWORDS or {}
local SEARCH_DASHBOARD_HOMEPAGE_KEYWORDS = SearchData.DASHBOARD_HOMEPAGE_KEYWORDS or {}
local SEARCH_DASHBOARD_SCALING_KEYWORDS = SearchData.DASHBOARD_SCALING_KEYWORDS or {}
local SEARCH_DASHBOARD_CHANGELOG_KEYWORDS, CONTROL_KIND_LABEL = SearchData.DASHBOARD_CHANGELOG_KEYWORDS or {}, SearchData.CONTROL_KIND_LABEL or {}


local BREADCRUMB_UNIT_KEYS = {
    player = true, target = true, targettarget = true, focus = true, focustarget = true,
    pet = true, pettarget = true, boss = true, arena = true,
}
local BREADCRUMB_DEFAULTS_SUBS = {
    opt_castbar = "Castbar",
    auras3_styling = "Auras",
    auras3_buffs = "Buffs",
    auras3_debuffs = "Debuffs",
}
local BREADCRUMB_SKIP_TAILS = {
    Appearance = true, Bars = true, ["Unit frames"] = true, ["Unit Frames"] = true,
    ["Player/Target Frames"] = true, ["Individual Frames"] = true,
    ["Party/Raid Frames"] = true, ["Group Frames"] = true, ["Status and Indicators"] = true,
    Fonts = true, Shared = true, ["All frames"] = true, ["Frame Defaults"] = true,
    Layout = true, Auras = true, Boss = true, Player = true,
    Target = true, Focus = true, Pet = true, Arena = true, ["Target of Target"] = true,
    ["Focus Target"] = true, ["Pet Target"] = true, ["Global Font"] = true, Colors = true,
    Gameplay = true, Miscellaneous = true, Profiles = true, ["Icon Skins"] = true,
    ["Swing Timers"] = true, Dashboard = true, ["Class resource"] = true,
}

local function BreadcrumbUnitScope(key, exact)
    -- A control that moved off its page names the frame its result opens (the editor routes own that rule).
    local home = exact and M.EditorRoutes and M.EditorRoutes.ResultHome and M.EditorRoutes.ResultHome(key, exact)
    if home and BREADCRUMB_UNIT_KEYS[home] then return home end
    if exact then
        local setting = exact.settingKey
        if setting == "general.anchorToCooldown" or setting == "general.statusIconsUseMidnightStyle" then
            return nil
        end
        if type(setting) == "string" then
            local prefix = setting:match("^([%a_]+)%.")
            if prefix and BREADCRUMB_UNIT_KEYS[prefix] then return prefix end
        end
        if exact.prepareValue and BREADCRUMB_UNIT_KEYS[exact.prepareValue] then
            return exact.prepareValue
        end
        if exact.editorScope and BREADCRUMB_UNIT_KEYS[exact.editorScope] then
            return exact.editorScope
        end
    end
    local keyUnit = type(key) == "string" and key:match("^uf_(.+)$") or nil
    if keyUnit and BREADCRUMB_UNIT_KEYS[keyUnit] then return keyUnit end
    return nil
end

local function FormatBreadcrumbBase(rec, Tr)
    local key = tostring(rec.key or "")
    local exact = rec.exactTarget
    if key == "home" then return Tr("Dashboard") end
    if key == "icon_skins" then return Tr("Style") .. " > " .. Tr("Icon Skins") end
    if key == "opt_colors" then return Tr("Style") .. " > " .. Tr("Colors") end
    if key == "opt_fonts" then return Tr("Style") .. " > " .. Tr("Global Font") end
    if key == "gameplay" then return Tr("General") .. " > " .. Tr("Gameplay") end
    if key == "opt_misc" then return Tr("General") .. " > " .. Tr("Miscellaneous") end
    if key == "profiles" or key == "modules" or key == "profile_tools" then
        return Tr("General") .. " > " .. Tr("Profiles")
    end
    if key == "swingtimers" then return Tr("Combat") .. " > " .. Tr("Swing Timers") end
    if key:match("^gf_") then
        local label = M.EditorPilot and M.EditorPilot.ResultGroupLabel
            and M.EditorPilot.ResultGroupLabel(key, exact)
        local base = Tr("Frames") .. " > " .. Tr("Group Frames")
        return (label and label ~= "") and (base .. " > " .. label) or base
    end
    if key == "frame_defaults" or key == "opt_bars" or key == "opt_castbar"
        or key == "auras3_styling" or key == "auras3_buffs" or key == "auras3_debuffs"
        or key == "uf_editor" or key == "classpower"
        or key == "auras3_filters" or key == "auras3_custom" or key:match("^uf_")
    then
        local unit = BreadcrumbUnitScope(key, exact)
        if unit and BREADCRUMB_UNIT_KEYS[unit] then
            -- The frame's tab name ("Target of target"); the page label translates to "Target's Target" in English.
            local unitLabel = Tr(M.EditorShell.Module("unitframes").spec.scopeLabels[unit] or unit)
            -- A folded result names the frames it stands for: the one it opens first.
            local folded = rawget(rec, "foldNames")
            if folded then
                unitLabel = table.concat(folded, ", ", 1, math.min(3, #folded))
                if #folded > 3 then unitLabel = unitLabel .. " +" .. (#folded - 3) end
            end
            local base = Tr("Frames") .. " > " .. Tr("Unit Frames") .. " > " .. unitLabel
            if key == "classpower" then return base .. " > " .. Tr("Class resource") end
            local pageSub = M.navSubpageLabels and (key == "auras3_filters" or key == "auras3_custom")
                and M.navSubpageLabels[key]
            return pageSub and (base .. " > " .. Tr(pageSub)) or base
        end
        if key == "classpower" then
            return Tr("Frames") .. " > " .. Tr("Unit Frames") .. " > " .. Tr("Player") .. " > " .. Tr("Class resource")
        end
        if key == "auras3_filters" or key == "auras3_custom" then
            return Tr("Frames") .. " > " .. Tr("Unit Frames") .. " > " .. Tr("Player") .. " > "
                .. Tr(M.navSubpageLabels[key])
        end
        if key == "uf_editor" then return Tr("Frames") .. " > " .. Tr("Unit Frames") end
        local base = Tr("Frames") .. " > " .. Tr("Unit Frames") .. " > " .. Tr("All frames")
        -- Both All frames pages are called All frames: the detailed editor opens from this button of the looks page.
        if key == "frame_defaults" and rec.kind == "page" then return base .. " > " .. Tr("Customize every detail") end
        local sub = BREADCRUMB_DEFAULTS_SUBS[key]
        return sub and (base .. " > " .. Tr(sub)) or base
    end
    if M.NavPath then return M.NavPath(key) end
    local group, title = TrimText(rec.group), TrimText(rec.title)
    if group ~= "" and title ~= "" and group ~= title then return group .. " > " .. title end
    return title ~= "" and title or group
end

function Search.UnitPartName(page, exact, Tr)
    if exact and exact.prepareKind == "unitTextureLayer" then
        local layer = exact.prepareValue and exact.prepareValue:match("^([123])_")
        if layer == "1" then return Tr("Texture 1") end
        if layer == "2" then return Tr("Texture 2") end
        if layer == "3" then return Tr("Texture 3") end
    elseif exact and exact.prepareKind == "unitAuraWorkspace" then
        local index = exact.prepareValue and exact.prepareValue:match("^custom([1234])_")
        if index then
            return Tr(index ~= "4" and "Custom container " .. index or (page == "uf_player" and "Defensive Buffs" or "Dots on target"))
        end
    end
end

local FormatBreadcrumbPlain
function Search.FormatBreadcrumb(rec)
    local text = FormatBreadcrumbPlain(rec)
    -- Unit frames name their folded frames in place of the frame; other folds list them at the end.
    local folded = type(rec) == "table" and rawget(rec, "foldNames")
    if not folded or text == "" or tostring(rec.key):match("^uf_") then return text end
    -- A provider's fold names its place without the scope ("Health text > Text"); the scopes follow.
    local row = rawget(rec, "providerRow")
    local section = row and type(row.foldSection) == "string" and TrimText(row.foldSection) or ""
    if section ~= "" then text = FormatBreadcrumbBase(rec, M.Tr or tostring) .. " > " .. section end
    local names = table.concat(folded, ", ", 1, math.min(3, #folded))
    if #folded > 3 then names = names .. " +" .. (#folded - 3) end
    return text .. " (" .. names .. ")"
end

FormatBreadcrumbPlain = function(rec)
    if type(rec) ~= "table" then return "" end
    local Tr = M.Tr or tostring
    local base = FormatBreadcrumbBase(rec, Tr)
    local hint = TrimText(rec.hint)
    if hint == "" or rec.faq or rec.kind == "faq" or rec.kind == "page" then return base end
    -- A provider may expose identically named controls on several tabs.
    -- Keep its full path when it already identifies the destination page.
    if Search.IsSuiteRecord(rec) and hint:find(base .. " > ", 1, true) == 1 then return hint end
    local part = rec.kind == "toggle" and Search.UnitPartName(rec.key, rec.exactTarget, Tr)
    if part then return base .. " > " .. part end
    local tail = hint:match(" > ([^<>]+)$")
    if not tail or tail == "" then return base end
    tail = TrimText(tail)
    if tail == "" or BREADCRUMB_SKIP_TAILS[tail] or tail == Tr("Appearance")
        or tail == Tr("Bars") or tail == Tr("Fonts") or tail == Tr("Unit frames")
        or tail == Tr("Party/Raid Frames") or tail == Tr("Group Frames") then
        return base
    end
    local check = " > " .. base .. " > "
    if check:find(" > " .. tail .. " > ", 1, true) then return base end
    return base .. " > " .. tail
end

function Search.IsSuiteRecord(rec)
    if type(rec) ~= "table" then return false end
    local key = rec.key
    return type(key) == "string" and key:sub(1, 6) == "suite_"
end

local HIGHLIGHT_PREFIX = "|cff6fd6ff"
local HIGHLIGHT_SUFFIX = "|r"

function Search.HighlightQuery(text, query)
    if type(text) ~= "string" or text == "" or type(query) ~= "string" or query == "" then return text end
    if text:find("|", 1, true) then return text end
    local lowerText = text:lower()
    if #lowerText ~= #text then return text end
    local lowerQuery = TrimText(query):lower()
    if #lowerQuery < 2 then return text end
    local terms = {}
    for word in lowerQuery:gmatch("%S+") do
        if #word >= 2 and #terms < 4 then terms[#terms + 1] = word end
    end
    if #terms == 0 then return text end
    local spans = {}
    for t = 1, #terms do
        local term = terms[t]
        local pos = 1
        while true do
            local first, last = lowerText:find(term, pos, true)
            if not first then break end
            spans[#spans + 1] = { first, last }
            if #spans >= 12 then break end
            pos = last + 1
        end
        if #spans >= 12 then break end
    end
    if #spans == 0 then return text end
    table.sort(spans, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[2] > b[2]
    end)
    local out, cursor = {}, 1
    local mergeStart, mergeEnd = spans[1][1], spans[1][2]
    for i = 2, #spans do
        local s, e = spans[i][1], spans[i][2]
        if s <= mergeEnd + 1 then
            if e > mergeEnd then mergeEnd = e end
        else
            if mergeStart > cursor then out[#out + 1] = text:sub(cursor, mergeStart - 1) end
            out[#out + 1] = HIGHLIGHT_PREFIX .. text:sub(mergeStart, mergeEnd) .. HIGHLIGHT_SUFFIX
            cursor = mergeEnd + 1
            mergeStart, mergeEnd = s, e
        end
    end
    if mergeStart > cursor then out[#out + 1] = text:sub(cursor, mergeStart - 1) end
    out[#out + 1] = HIGHLIGHT_PREFIX .. text:sub(mergeStart, mergeEnd) .. HIGHLIGHT_SUFFIX
    if mergeEnd < #text then out[#out + 1] = text:sub(mergeEnd + 1) end
    return table.concat(out)
end

Parts.AddControlQuestionSearchText = AddControlQuestionSearchText
Parts.AddRawSearchText = AddRawSearchText
Parts.AddSearchText = AddSearchText
Parts.AddToggleQuestionSearchText = AddToggleQuestionSearchText
Parts.CONTROL_KIND_LABEL = CONTROL_KIND_LABEL
Parts.C_Timer = C_Timer
Parts.CancelSearchBackgroundIndex = CancelSearchBackgroundIndex
Parts.ClearSearchLocaleCaches = ClearSearchLocaleCaches
Parts.ContentHeight = ContentHeight
Parts.ContentWidth = ContentWidth
Parts.DisplaySearchText = DisplaySearchText
Parts.EMPTY_SEARCH_RECORDS = EMPTY_SEARCH_RECORDS
Parts.EnsureSearchLocaleFresh = EnsureSearchLocaleFresh
Parts.M = M
Parts.MIN_SEARCH_QUERY_LEN = MIN_SEARCH_QUERY_LEN
Parts.MarkSearchIndexDirty = MarkSearchIndexDirty
Parts.NAV_ITEMS = NAV_ITEMS
Parts.NormalizeSearchText = NormalizeSearchText
Parts.RefreshSearchPlaceholder = RefreshSearchPlaceholder
Parts.SEARCH_BLIZZARD_DISPEL_KEYWORDS = SEARCH_BLIZZARD_DISPEL_KEYWORDS
Parts.SEARCH_CONTROL_HAYSTACK_MAX_LEN = SEARCH_CONTROL_HAYSTACK_MAX_LEN
Parts.SEARCH_CONTROL_MAX_TOKENS = SEARCH_CONTROL_MAX_TOKENS
Parts.SEARCH_DASHBOARD_CHANGELOG_KEYWORDS = SEARCH_DASHBOARD_CHANGELOG_KEYWORDS
Parts.SEARCH_DASHBOARD_DISCORD_KEYWORDS = SEARCH_DASHBOARD_DISCORD_KEYWORDS
Parts.SEARCH_DASHBOARD_RECOVERY_KEYWORDS = SEARCH_DASHBOARD_RECOVERY_KEYWORDS
Parts.SEARCH_DASHBOARD_SCALING_KEYWORDS = SEARCH_DASHBOARD_SCALING_KEYWORDS
Parts.SEARCH_DASHBOARD_SUPPORT_KEYWORDS = SEARCH_DASHBOARD_SUPPORT_KEYWORDS
Parts.SEARCH_DASHBOARD_HOMEPAGE_KEYWORDS = SEARCH_DASHBOARD_HOMEPAGE_KEYWORDS
Parts.SEARCH_DEBUFF_STRIPE_KEYWORDS = SEARCH_DEBUFF_STRIPE_KEYWORDS
Parts.SEARCH_DISPEL_DEBUFF_KEYWORDS = SEARCH_DISPEL_DEBUFF_KEYWORDS
Parts.SEARCH_DISPEL_OVERLAY_KEYWORDS = SEARCH_DISPEL_OVERLAY_KEYWORDS
Parts.SEARCH_HIGHLIGHT_BORDER_KEYWORDS = SEARCH_HIGHLIGHT_BORDER_KEYWORDS
Parts.SEARCH_INPUT_DEBOUNCE_SEC = SEARCH_INPUT_DEBOUNCE_SEC
Parts.SEARCH_KEYWORDS = SEARCH_KEYWORDS
Parts.SEARCH_MAX_QUERY_CLAUSES = SEARCH_MAX_QUERY_CLAUSES
Parts.SEARCH_MAX_RAW_WORDS = SEARCH_MAX_RAW_WORDS
Parts.SEARCH_MAX_RECORD_TOKENS = SEARCH_MAX_RECORD_TOKENS
Parts.SEARCH_MAX_RESULTS = SEARCH_MAX_RESULTS
Parts.SEARCH_MAX_TERMS_PER_CLAUSE = SEARCH_MAX_TERMS_PER_CLAUSE
Parts.SEARCH_MIN_RESULT_SCORE = SEARCH_MIN_RESULT_SCORE
Parts.SEARCH_NOISE_TEXT = SEARCH_NOISE_TEXT
Parts.SEARCH_QUERY_ALIASES = SEARCH_QUERY_ALIASES
Parts.SEARCH_QUERY_SOFT_STOP_WORDS = SEARCH_QUERY_SOFT_STOP_WORDS
Parts.SEARCH_STATE = SEARCH_STATE
Parts.SEARCH_STOP_WORDS = SEARCH_STOP_WORDS
Parts.SEARCH_TEXT_MAX_LEN = SEARCH_TEXT_MAX_LEN
Parts.SEARCH_UNIT_AURA_DISPEL_KEYWORDS = SEARCH_UNIT_AURA_DISPEL_KEYWORDS
Parts.SEARCH_VISIBLE_RESULTS = SEARCH_VISIBLE_RESULTS
Parts.Search = Search
Parts.SearchBoxHasText = SearchBoxHasText
Parts.SearchCombatLocked = SearchCombatLocked
Parts.SearchData = SearchData
Parts.SearchDisplayText = SearchDisplayText
Parts.SearchEffectiveLocale = SearchEffectiveLocale
Parts.SearchMenuClosed = SearchMenuClosed
Parts.SearchPlaceholderText = SearchPlaceholderText
Parts.SearchText = SearchText
Parts.ShortLabel = ShortLabel
Parts.T = T
Parts.TrimText = TrimText
Parts.UpdateSearchPlaceholder = UpdateSearchPlaceholder
Parts.W = W
Parts.byte = byte
