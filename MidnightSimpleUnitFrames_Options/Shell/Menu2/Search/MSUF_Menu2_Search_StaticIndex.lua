--- Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex.lua
--- Complete, pre-normalized search coverage for pages the player never opened.
---
--- Records only ever entered the search index while a page was being built, so a
--- setting on an unvisited page was unreachable. This module decodes the generated
--- inventory in MSUF_Menu2_Search_StaticIndex_Data.lua instead, which needs no page
--- construction at all.
---
--- Cost contract: the generated file is a single string constant, so login pays only
--- its parse. The split into records happens the first time the player actually uses
--- search, and the blob is released afterwards. Label/haystack text is normalized at
--- generation time, so no NormalizeSearchText work happens here beyond the localized
--- label overlay.
local _, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Search = M.Search or {}
M.Search = Search

local StaticIndex = Search.StaticIndex or {}
Search.StaticIndex = StaticIndex

local CONTROL_TOKEN_LIMIT = 36
local COLUMN_BLOCK_SIZE = 512
local StringByte = string.byte
-- Includes the retained source blob, columns and localized strings, after full GC.
-- Fuzzy/query caches belong to IndexQuery and are discarded on menu quiescence.
StaticIndex.HEAP_BUDGET_KIB = 5632
local FIELD = {
    label = 1, kind = 2, hint = 3, labelNorm = 4, searchIdentity = 5,
    hintNorm = 6, haystack = 7, settingKey = 8, actionKey = 9, sectionId = 10,
    -- Fields 11 through 14 share one immutable preparation tuple.
    prepareKinds = 11, prepareContracts = 12, prepareKind = 13, prepareValue = 14,
}
local PAGE_FIELD = { title = "title", group = "group", titleNorm = "titleNorm", groupNorm = "groupNorm", key = "key", pageKey = "key" }

-- Kind, section and preparation repeat within each block. Keep their shared
-- values in a dictionary and store a two-byte index per row (zero means nil).
local function PackedColumn()
    return { bytes = {}, values = {}, codes = {} }
end

local function PutPackedValue(column, id, value)
    local token = "\0\0"
    if value ~= nil then
        token = column.codes[value]
        if not token then
            local code = #column.values + 1
            column.values[code] = value
            token = string.char(code % 256, math.floor(code / 256))
            column.codes[value] = token
        end
    end
    column.bytes[id] = token
end

local function PackedValue(column, id)
    local i = (id - 1) * 2 + 1
    local low, high = StringByte(column.bytes, i, i + 1)
    return column.values[low + high * 256]
end

local function RowIdentity(store, id)
    local offsets = store.columns[5]
    local suffix
    if store.identities then
        local i = (id - 1) * 2 + 1
        local a, b, c, d = offsets:byte(i, i + 3)
        suffix = store.identities:sub(a + b * 256, c + d * 256 - 1)
    else
        suffix = offsets[id]
    end
    if not store.prefixes then return suffix end
    local prefixes = store.prefixes
    local prefix = PackedValue(prefixes, id)
    return prefix .. suffix
end

-- A row is just its numeric ID. All immutable fields live in dense columns;
-- page metadata is shared through the per-page hints. Mutable ranking/fuzzy fields stay on the row.
local function ColumnField(row, key)
    local store = getmetatable(row)
    local id = row[1] - store.offset
    if key == "labelNorm" then return store.columns[1][id][2] end
    if key == "hint" then return store.columns[3][id][1] end
    if key == "sourceLabelNorm" then return store.columns[1][id][3] end
    if key == "hintNorm" then return store.columns[3][id][2] end
    if key == "label" then return store.columns[1][id][1] end
    if key == "searchIdentity" then return RowIdentity(store, id) end
    if key == "controlId" then return StaticIndex.ControlId(row) end
    local column = FIELD[key]
    if column then
        if column >= 11 then
            local preparation = PackedValue(store.preparations, id)
            local value = preparation and preparation[column - 10]
            -- Generated contracts point into the shared context. Inline indexes keep literal text.
            if column == 12 and type(value) == "number" then
                local blob = store.contextBlob
                return blob:sub(value, (blob:find("\n", value, true) or (#blob + 1)) - 1)
            end
            return value
        end
        if column == 2 or column == 10 then return PackedValue(store.columns[column], id) end
        return store.columns[column][id]
    end
    local pageField = PAGE_FIELD[key]
    if pageField then return store.columns[3][id][3][pageField] end
end
function StaticIndex.TargetField(row, key)
    if getmetatable(row) and getmetatable(row)._staticColumns then return ColumnField(row, key) end
    local target = row.exactTarget
    return target and target[key]
end
local function RecordField(row, key)
    if key == "static" then return true end
    if key == "tokenLimit" then return CONTROL_TOKEN_LIMIT end
    if key ~= "exactTarget" then
        -- Target-only fields keep the public row shape they had before columns.
        local field = FIELD[key]
        if (field and field > 7) or key == "controlId" or key == "pageKey" then return nil end
        return ColumnField(row, key)
    end
    local controlId, settingKey, actionKey = ColumnField(row, "controlId"), ColumnField(row, "settingKey"), ColumnField(row, "actionKey")
    if not controlId and not settingKey and not actionKey then return nil end
    local target = { pageKey = ColumnField(row, "key"), label = ColumnField(row, "label"), controlId = controlId }
    for field in pairs(FIELD) do
        if field ~= "kind" and field ~= "hint" and field ~= "labelNorm" and field ~= "searchIdentity"
            and field ~= "hintNorm" and field ~= "haystack" then target[field] = ColumnField(row, field) end
    end
    rawset(row, "exactTarget", target)
    return target
end

local state = {
    records = nil,
    localeKey = nil,
    -- A decode in progress (StaticIndex.Advance): line iterator and records so far.
    decoder = nil,
}

local function Normalize(text)
    local normalize = Search.Text and Search.Text.NormalizeSearchText
    if type(normalize) ~= "function" then return tostring(text or "") end
    return normalize(text)
end

local function Translate(text)
    if type(M.Tr) ~= "function" then return text end
    local translated = M.Tr(text)
    if type(translated) == "string" and translated ~= "" then return translated end
    return text
end

--- Page titles and nav group headers are localized, so they are resolved here rather
--- than baked. There are only a few dozen pages, unlike the ~1.7k control rows.
local function BuildPageInfo()
    local info = {}
    local function Ensure(pageKey)
        local entry = info[pageKey]
        if not entry then
            local spec = M.pages and M.pages[pageKey]
            local title = Translate((spec and spec.title) or pageKey)
            entry = {
                key = pageKey,
                title = title,
                titleNorm = Normalize(title),
                group = "",
                groupNorm = "",
            }
            info[pageKey] = entry
        end
        return entry
    end

    local groupLabels = {}
    local navItems = M.navItems or {}
    for i = 1, #navItems do
        local item = navItems[i]
        if type(item) == "table" then
            if item.header then groupLabels[item.id or item.header] = item.header end
            if item.title then groupLabels[item.id or item.title] = item.title end
        end
    end
    for i = 1, #navItems do
        local item = navItems[i]
        if type(item) == "table" and type(item.key) == "string" and item.key ~= "" then
            local entry = Ensure(item.key)
            local group = item.group and groupLabels[item.group]
            if group then
                entry.group = Translate(group)
                entry.groupNorm = Normalize(entry.group)
            end
        end
    end
    return info, Ensure
end

--- The baked breadcrumb is English. Each segment the locale knows is shown
--- translated, and since the hint joins the haystack, a section is then found by
--- its translated name too (the baked haystack keeps the English one). These are
--- path segments, not locale keys, so the lookup skips M.Tr's key tracking.
local function TranslateHint(hint, cache)
    local cached = cache[hint]
    if cached then return cached end
    local parts, changed = {}, false
    for segment in hint:gmatch("[^>]+") do
        local text = segment:match("^%s*(.-)%s*$")
        local localized = MSUF.Translate(text)
        if localized ~= "" and localized ~= text then changed = true else localized = text end
        parts[#parts + 1] = localized
    end
    cached = changed and table.concat(parts, " > ") or hint
    cache[hint] = cached
    return cached
end

-- Every "%XX" escape (either hex case) to its byte: a lookup instead of a
-- callback per escape.
local HEX_ESCAPE_BYTES = {}
do
    local digits = "0123456789abcdefABCDEF"
    for i = 1, #digits do
        for j = 1, #digits do
            local pair = digits:sub(i, i) .. digits:sub(j, j)
            HEX_ESCAPE_BYTES[pair] = string.char(tonumber(pair, 16))
        end
    end
end

local function DecodeIdentityPart(value)
    return value and value:gsub("%%(%x%x)", HEX_ESCAPE_BYTES)
end

local function ValidEncodedControl(value)
    if not value or value == "" or value:find("[^%w_%%%.:/%-]") then return false end
    local offset = 1
    while true do
        local first = value:find("%", offset, true)
        if not first then return true end
        local decoded = HEX_ESCAPE_BYTES[value:sub(first + 1, first + 2)]
        if not decoded or decoded:find("[^%w_%.:/%-]") then return false end
        offset = first + 3
    end
end

-- Control IDs are needed only for navigation. Keep the encoded identity once;
-- thousands of decoded duplicate ID strings need not live beside the source.
function StaticIndex.ControlId(row)
    local store = getmetatable(row)
    local id = row[1] - store.offset
    if store.invalidControls[id] then return nil end
    local encoded = RowIdentity(store, id):match("^id\031[^\031]+\031([^\031]+)$")
    return DecodeIdentityPart(encoded)
end

-- Contracts carry exact view identities. A multi-view selector without one
-- matching setting is deliberately ambiguous and must not guess a destination.
-- Every kind a contract names is a view: the generator proves each kind and
-- value against the control's own prepare hook (a kind without a hook fails
-- the build), and Catalog.ResolveExactTarget re-checks the hook at run time.
-- So the contract is the whole list. A hand-kept list left the portrait tabs,
-- texture layer views and the Bars scope without a prepareKind, and the tab
-- switch never ran for them.
-- A control whose setting key depends on the selected view has none of its own
-- (the texture layer slot controls, the Bars scope controls). When its contract
-- names exactly one view, that view's setting is the control's key: the third
-- result, which the prepare hook compares against the target's settingKey. Rank
-- 3 is the control's own key, 2 a wildcard, 1 that key-less single view.
local function ConsiderPreparation(kind, value, score, ambiguous, picked, k, v, setting, settingKey)
    local hasKey = settingKey ~= nil and settingKey ~= ""
    local rank = hasKey and setting == settingKey and 3
        or (setting == "*" or setting == true) and 2
        or (not hasKey and type(setting) == "string") and 1 or 0
    if rank > score then return k, v, rank, false, setting end
    if rank > 0 and rank == score and (kind ~= k or value ~= v) then ambiguous = true end
    return kind, value, score, ambiguous, picked
end
local function TrackPreparationAlias(aliasKey, ambiguous, setting)
    if type(setting) ~= "string" or setting == "*" then return aliasKey, ambiguous end
    if aliasKey and aliasKey ~= setting then ambiguous = true end
    return setting, ambiguous
end
function Search.ResolveExactPreparation(contracts, settingKey)
    local kind, value, score, ambiguous, picked = nil, nil, 0, false, nil
    local aliasKey, aliasAmbiguous
    if type(contracts) == "string" then
        for k, v, setting in contracts:gmatch("([^|=]+)=([^|=]+)=([^|]+)") do
            aliasKey, aliasAmbiguous = TrackPreparationAlias(aliasKey, aliasAmbiguous, setting)
            kind, value, score, ambiguous, picked =
                ConsiderPreparation(kind, value, score, ambiguous, picked, k, v, setting, settingKey)
        end
    elseif type(contracts) == "table" then
        for k, values in pairs(contracts) do
            for v, setting in pairs(values) do
                aliasKey, aliasAmbiguous = TrackPreparationAlias(aliasKey, aliasAmbiguous, setting)
                kind, value, score, ambiguous, picked =
                    ConsiderPreparation(kind, value, score, ambiguous, picked, k, v, setting, settingKey)
            end
        end
    end
    if not ambiguous then
        if picked == "*" or picked == true then
            picked = not aliasAmbiguous and aliasKey or nil
        end
        return kind, value, picked
    end
end

local function DescriptionPrefix(text, limit)
    if #text <= limit then return text end
    local last = limit
    while last > 0 and text:byte(last + 1) >= 128 and text:byte(last + 1) < 192 do last = last - 1 end
    return text:sub(1, last)
end

local function LocalizedMetadata(decoder, metadata)
    local id = metadata:match("^@(%d+)$")
    if id then
        id = tonumber(id)
        while #decoder.metadata < id do
            decoder.metadata[#decoder.metadata + 1] = assert(decoder.metadataLines(), "Search metadata is missing")
        end
        metadata = decoder.metadata[id]
    end
    local normalized, keys = metadata:match("^(.-)\031(.*)$")
    if not keys then return metadata end
    if decoder.locale == "enUS" then return normalized end
    for encoded in keys:gmatch("%d+") do
        local id = tonumber(encoded)
        while #decoder.translations < id do
            local key = DecodeIdentityPart(decoder.keys())
            if not key then error("Search locale key is missing: " .. encoded) end
            local limit, source = key:match("^!(%d+)!(.*)$")
            if limit then key = source end
            local text = MSUF.Translate(key)
            local normalized = text ~= key and Normalize(text) or ""
            if limit then normalized = DescriptionPrefix(normalized, tonumber(limit)) end
            decoder.translations[#decoder.translations + 1] = normalized
        end
        local translated = decoder.translations[id]
        if translated ~= "" then normalized = normalized .. " " .. translated end
    end
    return normalized
end

local function ContextValue(decoder, id)
    assert(id and id >= 1, "Search context reference is missing")
    while #decoder.contextValues < id do
        local index = #decoder.contextValues + 1
        local start, value = decoder.contextLines()
        assert(value, "Search context is missing")
        decoder.contextOffsets[index] = start
        decoder.contextValues[index] = value
    end
    return decoder.contextValues[id]
end

local function ContextText(decoder, value)
    if not decoder.contextValues or value == "" then return value end
    local id = tonumber(value:match("^@(%d+)$"))
    local text = ContextValue(decoder, id)
    return text, decoder.contextOffsets[id]
end

local function ContextWordToken(tokens, token)
    local comma = token:byte(-1) == 44
    local id = comma and token:sub(1, -2) or token
    local value = ContextValue(tokens._decoder, tonumber(id))
    if comma then value = value .. " " end
    rawset(tokens, token, value)
    return value
end

local function ContextWords(decoder, value)
    if not decoder.contextValues then return value end
    local encoded = value:match("^@([%d,]+)$")
    assert(encoded and encoded:sub(1, 1) ~= "," and encoded:sub(-1) ~= ","
        and not encoded:find(",,", 1, true), "Search identity reference is missing")
    return (encoded:gsub("%d+,?", decoder.wordTokens))
end

local function ContextIdentity(decoder, value)
    if not decoder.contextValues then return value, nil, value end
    local id, suffix = value:match("^@(%d+):(.*)$")
    local prefix = ContextValue(decoder, tonumber(id))
    return prefix .. suffix, prefix, suffix
end

-- Each block retains one string instead of one interned string per control.
-- The compact offsets are resolved only when search or navigation uses an ID.
local function FinishIdentityColumn(store)
    local identities = store.columns[5]
    local joined = table.concat(identities)
    if #joined >= 65535 then return end
    local offset = 1
    for i = 1, #identities do
        local length = #identities[i]
        identities[i] = string.char(offset % 256, math.floor(offset / 256))
        offset = offset + length
    end
    identities[#identities + 1] = string.char(offset % 256, math.floor(offset / 256))
    store.columns[5], store.identities = table.concat(identities), joined
end

local function FinishPackedColumn(column)
    column.bytes = table.concat(column.bytes)
    column.codes = nil
end

local function FinishColumnBlock(store)
    if not store then return end
    FinishIdentityColumn(store)
    if store.prefixes then FinishPackedColumn(store.prefixes) end
    FinishPackedColumn(store.columns[2])
    FinishPackedColumn(store.columns[10])
    FinishPackedColumn(store.preparations)
end

local function DecodeLine(decoder, line)
    local EnsurePage, records, hintCache = decoder.EnsurePage, decoder.records, decoder.hintCache
    local pageKey, label, kind, settingKey, actionKey, hint, labelNorm, searchIdentity,
        exactSectionId, exactTargetKinds, exactTargetContracts, haystack =
        line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
    local contractStart, identityPrefix, identitySuffix
    if pageKey then
        pageKey, label, kind = ContextText(decoder, pageKey), ContextText(decoder, label), ContextText(decoder, kind)
        hint, labelNorm = ContextText(decoder, hint), ContextText(decoder, labelNorm)
        searchIdentity, identityPrefix, identitySuffix = ContextIdentity(decoder, searchIdentity)
        exactSectionId = ContextText(decoder, exactSectionId)
        exactTargetKinds = ContextText(decoder, exactTargetKinds)
        exactTargetContracts, contractStart = ContextText(decoder, exactTargetContracts)
    end
    if pageKey and pageKey ~= "" then
        -- The compact extension keeps the twelve TSV columns and accepts older
        -- blobs too. Both pieces are already normalized by the generator.
        local base, metadataNorm = haystack:match("^(.-)|(.*)$")
        if base then
            base = ContextWords(decoder, base)
            metadataNorm = LocalizedMetadata(decoder, metadataNorm)
            haystack = metadataNorm ~= "" and (base .. " " .. metadataNorm) or base
        end
        local encodedPage, encodedControl = searchIdentity:match("^id\031([^\031]+)\031([^\031]+)$")
        local hasControlId = DecodeIdentityPart(encodedPage) == pageKey and ValidEncodedControl(encodedControl)
        local page = EnsurePage(pageKey)
        local sourceLabelNorm, displayLabel = labelNorm, Translate(label)
        -- The baked text is English. A localized label is added on top instead of
        -- replacing it, so a player can find a setting by either wording.
        if displayLabel ~= label then
            local localizedNorm = Normalize(displayLabel)
            if localizedNorm ~= "" and localizedNorm ~= labelNorm then
                labelNorm = localizedNorm
                haystack = haystack .. " " .. localizedNorm
            end
        end
        local pageHints = decoder.hints[pageKey]
        if not pageHints then
            pageHints = {}
            decoder.hints[pageKey] = pageHints
        end
        local localizedHint = hint ~= "" and TranslateHint(hint, hintCache) or hint
        local hintInfo = pageHints[hint]
        if not hintInfo then
            local displayHint = hint ~= "" and (page.title .. " > " .. localizedHint) or page.title
            local hintNorm = Normalize(displayHint)
            if localizedHint ~= hint then hintNorm = hintNorm .. " " .. Normalize(hint) end
            hintInfo = { displayHint, hintNorm, page }
            pageHints[hint] = hintInfo
        end
        -- The clause scorer gates on the haystack before it inspects the page
        -- title, so page/group words have to be present here too.
        -- The baked base already contains the English breadcrumb. Retain it
        -- once; append only page/group names and genuinely translated segments.
        haystack = haystack .. " " .. page.titleNorm .. " " .. page.groupNorm
        if localizedHint ~= hint then haystack = haystack .. " " .. Normalize(localizedHint) end

        local prepareKind, prepareValue, declaredSetting = Search.ResolveExactPreparation(exactTargetContracts, settingKey)
        if settingKey == "" then settingKey = declaredSetting or "" end
        local count = decoder.count + 1
        decoder.count = count
        local rowMeta = decoder.rowMeta
        if not rowMeta or count > rowMeta.offset + COLUMN_BLOCK_SIZE then
            FinishColumnBlock(rowMeta)
            -- Lua doubles a dense array when it fills. Limit the unused tail to the final block.
            -- Each group of rows owns its columns while keeping the public row IDs consecutive.
            local columns = { {}, PackedColumn(), {}, {}, {}, {}, {}, {}, {}, PackedColumn() }
            rowMeta = { __index = RecordField, columns = columns, preparations = PackedColumn(), invalidControls = {},
                contextBlob = Search.StaticIndexContextBlob, prefixes = identityPrefix and PackedColumn(),
                offset = count - 1, _staticColumns = true }
            decoder.rowMeta = rowMeta
        end
        local columns, id = rowMeta.columns, count - rowMeta.offset
        local labelInfo = decoder.labels[label]
        if not labelInfo then
            labelInfo = { displayLabel, labelNorm, sourceLabelNorm ~= labelNorm and sourceLabelNorm or nil }
            decoder.labels[label] = labelInfo
        end
        columns[1][id] = labelInfo
        PutPackedValue(columns[2], id, kind ~= "" and kind or "control")
        columns[3][id] = hintInfo
        -- Generated rows share a long page and control prefix. Pack it once
        -- per block and keep just the suffix in the compact identity string.
        if identityPrefix then PutPackedValue(rowMeta.prefixes, id, identityPrefix) end
        columns[5][id], columns[7][id] = identitySuffix, haystack
        columns[8][id] = settingKey ~= "" and settingKey or nil
        columns[9][id] = actionKey ~= "" and actionKey or nil
        PutPackedValue(columns[10], id, exactSectionId ~= "" and exactSectionId or nil)
        local preparation
        if exactTargetContracts ~= "" or exactTargetKinds ~= "" then
            local kinds = exactTargetKinds ~= "" and exactTargetKinds or prepareKind
            preparation = decoder.preparationsByContract[exactTargetContracts]
            if not preparation or preparation[1] ~= kinds
                or preparation[3] ~= prepareKind or preparation[4] ~= prepareValue then
                -- Controls can share a contract but select different views through their setting key.
                preparation = { kinds, contractStart or exactTargetContracts ~= "" and exactTargetContracts or nil,
                    prepareKind, prepareValue }
                decoder.preparationsByContract[exactTargetContracts] = preparation
            end
        end
        PutPackedValue(rowMeta.preparations, id, preparation)
        if not hasControlId then rowMeta.invalidControls[id] = true end
        records[count] = setmetatable({ count }, rowMeta)
    end
end

--- Decodes the blob, or with a deadline as much of it as fits: returns the
--- records once every line is done, nil while lines remain (state.decoder keeps
--- the place). Line order and record contents do not depend on the slicing.
local function Decode(deadline)
    local decoder = state.decoder
    if not decoder then
        local blob = Search.StaticIndexBlob
        if type(blob) ~= "string" or blob == "" then return {} end
        local _, EnsurePage = BuildPageInfo()
        decoder = { lines = blob:gmatch("[^\n]+"), records = {}, count = 0, hintCache = {}, EnsurePage = EnsurePage,
            labels = {}, hints = {}, preparationsByContract = {}, translations = {},
            locale = Search.Text.SearchEffectiveLocale and Search.Text.SearchEffectiveLocale(), metadata = {},
            contextValues = Search.StaticIndexContextBlob and {},
            contextOffsets = {}, contextLines = (Search.StaticIndexContextBlob or ""):gmatch("()([^\n]+)"),
            metadataLines = (Search.StaticIndexMetadataBlob or ""):gmatch("[^\n]+"),
            keys = (Search.StaticIndexLocaleKeys or ""):gmatch("[^\n]+") }
        decoder.wordTokens = setmetatable({ _decoder = decoder }, { __index = ContextWordToken })
        state.decoder = decoder
    end
    for line in decoder.lines do
        DecodeLine(decoder, line)
        if deadline and debugprofilestop() >= deadline then return nil end
    end
    FinishColumnBlock(decoder.rowMeta)
    state.decoder = nil
    -- Keep the compact source for a sliced rebuild after menu-close cache release.
    return decoder.records
end

local function LocaleKey()
    local effective = Search.Text and Search.Text.SearchEffectiveLocale
    if type(effective) == "function" then
        local key = effective()
        if key then return key end
    end
    return "?"
end

local EMPTY = {}

local function CombatLocked()
    return ((_G.InCombatLockdown and _G.InCombatLockdown())
        or (_G.UnitAffectingCombat and _G.UnitAffectingCombat("player"))) and true or false
end

--- Returns the decoded static records, building them on first use.
--- Menu language changes force a reload (see M.ApplyLocaleSelection), so the decoded set
--- cannot go stale within a session and is built exactly once.
---
--- The first decode is the only non-trivial cost this module has, so it never runs
--- in combat. Callers are already gated; this is the backstop that keeps a stray
--- entry point from spending it at the worst possible moment.
function StaticIndex.GetRecords()
    return state.records or EMPTY
end

--- Decodes until the deadline (debugprofilestop milliseconds): true once
--- GetRecords has its records without further work. Every reader uses this sliced build.
function StaticIndex.Advance(deadline)
    if not state.records then
        if CombatLocked() then return false end
        local now = debugprofilestop()
        deadline = math.min(deadline or (now + 1), now + 1)
        local records = Decode(deadline)
        if not records then return false end
        state.records = records
        state.localeKey = LocaleKey()
    end
    return true
end

--- True once the blob has been decoded, so callers can avoid forcing the cost.
function StaticIndex.IsDecoded()
    return state.records ~= nil
end

function StaticIndex.ClearCache()
    state.records, state.decoder = nil, nil
    state.localeKey = nil
end
