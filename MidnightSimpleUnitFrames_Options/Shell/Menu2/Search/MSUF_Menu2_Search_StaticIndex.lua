--- Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex.lua
--- Complete, pre-normalized search coverage for pages the player never opened.
---
--- Records only ever entered the search index while a page was being built, so a
--- setting on an unvisited page was unreachable. This module decodes the generated
--- inventory in MSUF_Menu2_Search_StaticIndex_Data.lua instead, which needs no page
--- construction at all.
---
--- Keep the generated blobs compact at load. Only a search decodes them,
--- directly into the plain records used by both ranking and navigation.
local _, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Search = M.Search or {}
M.Search = Search

local StaticIndex = Search.StaticIndex or {}
Search.StaticIndex = StaticIndex

local CONTROL_TOKEN_LIMIT = 36
-- Includes the retained source and the decoded records after full GC.
StaticIndex.HEAP_BUDGET_KIB = 11776
function StaticIndex.TargetField(row, key)
    local target = row.exactTarget
    return target and target[key]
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
    if type(translated) == "string" and translated ~= "" and translated ~= text then return translated end
    local left, right = text:match("^(.-) %- (.+)$")
    if left then return Translate(left) .. " - " .. Translate(right) end
    if MSUF.LOCALE == "enUS" then return text end
    -- Cold search stores the expanded English labels. Reuse the live controls'
    -- templates so the selected language also determines argument order.
    local subject = text:match("^Open (.+) settings$")
    if subject then return M.Tr("Open %s settings"):format(M.Tr(subject)) end
    subject = text:match("^Search for (.+)$")
    if subject then return M.Tr("Search for %s"):format(M.Tr(subject)) end
    subject = text:match("^Toggle profile variant (%d)$")
    if subject then return M.Tr("Toggle profile variant %d"):format(subject) end
    subject = text:match("^(.+) / %% / None$")
    if subject then return M.Tr(subject) .. " / % / " .. M.Tr("None") end
    return text
end

--- Page titles and nav group headers are localized, so they are resolved here rather
--- than baked. There are only a few dozen pages, unlike the ~1.7k control rows.
local function BuildPageInfo()
    local info = {}
    local function Ensure(pageKey)
        local entry = info[pageKey]
        if not entry then
            local spec = M.PageDescriptor(pageKey)
            local title = Translate((spec and spec.title) or pageKey)
            entry = {
                key = pageKey,
                title = title,
                titleNorm = Normalize(title),
                group = "",
                groupNorm = "",
            }
            entry.recordMeta = { __index = entry }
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

local function ControlId(identity, pageKey)
    local encodedPage, encoded = identity:match("^id\031([^\031]+)\031([^\031]+)$")
    if not encoded or (encodedPage ~= pageKey and DecodeIdentityPart(encodedPage) ~= pageKey) then return nil end
    -- A broken escape leaves its "%" behind, which no control id contains.
    local decoded = encoded:gsub("%%(%x%x)", HEX_ESCAPE_BYTES)
    return not decoded:find("[^%w_%.:/%-]") and decoded or nil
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
    -- An icon can have both its editor switch and its original selector route.
    -- Keep its client availability check when both name the very same setting.
    if rank > 0 and rank == score and value == v and setting == picked and type(setting) == "string" and setting ~= "*"
        and ((kind == "unitStatus" and k == "unitStatusIndicator") or (kind == "unitStatusIndicator" and k == "unitStatus")) then
        return "unitStatus", value, score, ambiguous, picked
    end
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

-- Shared rows can name an unavailable unit first. Keep an actual supported
-- declaration as the default destination, including for a cold Classic menu.
local function SupportedPreparation(page, contracts, key, rowKind)
    local kind, value, setting = Search.ResolveExactPreparation(contracts, key)
    local supports = M.SupportsSearchTarget
    local actual = key ~= "" and key or setting
    if not supports or contracts == "" then return kind, value, actual end
    local valid = supports(page, actual, kind, value)
    local choose = not valid or (not actual and contracts:find("editorScope=", 1, true))
        or (key == "" and kind and setting and contracts:find("|", 1, true))
    if not choose then return kind, value, actual end
    local requiredKind, requiredValue = valid and kind, value
    local best = 0
    for k, v, s in contracts:gmatch("([^|=]+)=([^|=]+)=([^|]+)") do
        if s ~= "*" and (not requiredKind or k == requiredKind and v == requiredValue) then
            local prefix = s:match("^([%a_]+)%.")
            local rank = (prefix == "general" or prefix == "bars") and 4 or prefix == "player" and 3 or prefix == "gf_party" and 2 or 1
            if rank > best and supports(page, s, k, v) then best, kind, value, actual = rank, k, v, s end
        end
    end
    if best == 0 and not valid and rowKind == "button" then
        -- An action's wildcard belongs to its actual view even when a unit-specific
        -- color stored on another client cannot be the action's default setting.
        for k, v in contracts:gmatch("([^|=]+)=([^|=]+)=%*") do
            if supports(page, nil, k, v) then return k, v, nil end
        end
    end
    return kind, value, actual
end

-- A phrase the row's text (its own, then the shared metadata) does not hold yet joins the few words added behind it.
local function IncludePhrase(own, metadata, added, phrase)
    if phrase == "" or own:find(phrase, 1, true) or metadata:find(phrase, 1, true) or added:find(phrase, 1, true) then return added end
    return added .. " " .. phrase
end

local function DescriptionPrefix(text, limit)
    if #text <= limit then return text end
    local last = limit
    while last > 0 and text:byte(last + 1) >= 128 and text:byte(last + 1) < 192 do last = last - 1 end
    return text:sub(1, last)
end

local function LocalizeMetadata(decoder, metadata)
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

-- The same control on several frames shares its metadata.
local function LocalizedMetadata(decoder, metadata)
    local text = decoder.metadataText[metadata]
    if not text then
        text = LocalizeMetadata(decoder, metadata)
        decoder.metadataText[metadata] = text
    end
    return text
end

local function ContextValue(decoder, id)
    assert(id and id >= 1, "Search context reference is missing")
    while #decoder.contextValues < id do
        local index = #decoder.contextValues + 1
        local value = decoder.contextLines()
        assert(value, "Search context is missing")
        decoder.contextValues[index] = value
    end
    return decoder.contextValues[id]
end

local function ContextText(decoder, value)
    if not decoder.contextValues or value == "" then return value end
    local text = decoder.contextText[value]
    if not text then
        text = ContextValue(decoder, tonumber(value:match("^@(%d+)$")))
        decoder.contextText[value] = text
    end
    return text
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
    if not decoder.contextValues then return value end
    local id, suffix = value:match("^@(%d+):(.*)$")
    return ContextValue(decoder, tonumber(id)) .. suffix
end

function StaticIndex.PartView(contracts, kind, prefix)
    local view, key
    for k, v, setting in contracts:gmatch("([^|=]+)=([^|=]+)=([^|]+)") do
        if k == kind and v:sub(1, #prefix) == prefix then
            if view or setting == "*" then return end
            view, key = v, setting
        end
    end
    if view then return kind, view, key end
end

-- The baked, untranslated editor part disambiguates shared switches for both navigation and editing.
local function PartPreparation(hint, contracts)
    local layer = hint:match("^Texture (%d+)$")
    local slot = layer or hint:match("^Custom container (%d+)$")
    if not slot then return end
    local kind = layer and "unitTextureLayer" or "unitAuraWorkspace"
    local prefix = (layer or "custom" .. slot) .. "_"
    return StaticIndex.PartView(contracts, kind, prefix)
end

-- The untranslated indicator name disambiguates shared fields. Leader and Assist even share an anchor.
local function StatusPreparation(page, label, contracts, field)
    local unit = page:sub(4)
    local value, key
    for id, setting in contracts:gmatch("unitStatus=([^|=]+)=([^|]+)") do
        local spec = M.UnitPage.FindStatusSpec(unit, id)
        if spec and spec.value == id and spec.text == label and spec[field] and setting == unit .. "." .. spec[field]
            and M.SupportsSearchTarget(page, setting, "unitStatus", id) then
            if value then return end
            value, key = id, setting
        end
    end
    if value then return "unitStatus", value, key end
end

local function DecodeLine(decoder, line)
    local EnsurePage, records, hintCache = decoder.EnsurePage, decoder.records, decoder.hintCache
    local pageKey, label, kind, settingKey, actionKey, hint, labelNorm, searchIdentity,
        exactSectionId, exactTargetKinds, exactTargetContracts, haystack =
        line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
    if pageKey then
        pageKey, label, kind = ContextText(decoder, pageKey), ContextText(decoder, label), ContextText(decoder, kind)
        hint, labelNorm = ContextText(decoder, hint), ContextText(decoder, labelNorm)
        searchIdentity = ContextIdentity(decoder, searchIdentity)
        exactSectionId = ContextText(decoder, exactSectionId)
        exactTargetKinds = ContextText(decoder, exactTargetKinds)
        exactTargetContracts = ContextText(decoder, exactTargetContracts)
    end
    if pageKey and pageKey ~= "" then
        -- The compact extension keeps the twelve TSV columns and accepts older
        -- blobs too. Both pieces are already normalized by the generator.
        local base, metadataNorm = haystack:match("^(.-)|(.*)$")
        if base then
            base = ContextWords(decoder, base)
            metadataNorm = LocalizedMetadata(decoder, metadataNorm)
        else
            base, metadataNorm = haystack, ""
        end
        local page = EnsurePage(pageKey)
        local labelInfo = decoder.labels[label]
        if not labelInfo or (labelInfo[3] or labelInfo[2]) ~= labelNorm then
            local sourceLabelNorm, displayLabel = labelNorm, Translate(label)
            -- The baked text is English. A localized label is added on top instead of
            -- replacing it, so a player can find a setting by either wording.
            if displayLabel ~= label then
                local localizedNorm = Normalize(displayLabel)
                if localizedNorm ~= "" and localizedNorm ~= labelNorm then
                    labelNorm = localizedNorm
                end
            end
            labelInfo = { displayLabel, labelNorm, sourceLabelNorm ~= labelNorm and sourceLabelNorm or nil }
            decoder.labels[label] = labelInfo
        end
        local pageHints = decoder.hints[pageKey]
        if not pageHints then
            pageHints = {}
            decoder.hints[pageKey] = pageHints
        end
        local hintInfo = pageHints[hint]
        if not hintInfo then
            local localizedHint = hint ~= "" and TranslateHint(hint, hintCache) or hint
            local displayHint = hint ~= "" and (page.title .. " > " .. localizedHint) or page.title
            local hintNorm = Normalize(displayHint)
            if localizedHint ~= hint then
                local localizedHintNorm = Normalize(localizedHint)
                hintNorm = hintNorm .. " " .. localizedHintNorm
                hintInfo = { displayHint, hintNorm, localizedHintNorm }
            else
                hintInfo = { displayHint, hintNorm }
            end
            pageHints[hint] = hintInfo
        end
        -- The clause scorer gates on the haystack before it inspects the page
        -- title, so page/group words have to be present here too.
        -- The baked base already contains the English breadcrumb. Retain it
        -- once; append only page/group names and genuinely translated segments.
        local added = labelInfo[3] and IncludePhrase(base, metadataNorm, "", labelInfo[2]) or ""
        added = IncludePhrase(base, metadataNorm, IncludePhrase(base, metadataNorm, added, page.titleNorm), page.groupNorm)
        if hintInfo[3] then added = IncludePhrase(base, metadataNorm, added, hintInfo[3]) end
        haystack = metadataNorm ~= "" and base .. " " .. metadataNorm .. added or base .. added

        local prepareKind, prepareValue, declaredSetting
        local controlId = ControlId(searchIdentity, pageKey)
        local field = settingKey == "" and exactTargetContracts ~= "" and controlId and exactTargetKinds:find("unitStatus", 1, true)
            and M.SupportsSearchTarget and M.UnitEditor and M.UnitEditor.StatusField(controlId)
        if field then
            prepareKind, prepareValue, declaredSetting = StatusPreparation(pageKey, hint, exactTargetContracts, field)
            if field == "show" or not prepareKind then exactTargetContracts = "" end
        elseif exactTargetContracts == "" then
            declaredSetting = settingKey ~= "" and settingKey or nil
        else
            local prepKey = pageKey .. "\031" .. exactTargetContracts .. "\031" .. settingKey .. "\031" .. kind
            local prep = decoder.prepCache[prepKey]
            if not prep then
                prepareKind, prepareValue, declaredSetting = SupportedPreparation(pageKey, exactTargetContracts, settingKey, kind)
                prep = { prepareKind, prepareValue, declaredSetting }
                decoder.prepCache[prepKey] = prep
            else
                prepareKind, prepareValue, declaredSetting = prep[1], prep[2], prep[3]
            end
        end
        if kind == "toggle" and not declaredSetting and not prepareKind and exactTargetContracts ~= "" and pageKey:match("^uf_") then
            prepareKind, prepareValue, declaredSetting = PartPreparation(hint, exactTargetContracts)
        end
        local target
        if controlId or declaredSetting or actionKey ~= "" then
            target = { pageKey = pageKey, label = labelInfo[1], controlId = controlId, settingKey = declaredSetting,
                actionKey = actionKey ~= "" and actionKey or nil, sectionId = exactSectionId ~= "" and exactSectionId or nil }
            if exactTargetContracts ~= "" or exactTargetKinds ~= "" then
                target.prepareKinds = exactTargetKinds ~= "" and exactTargetKinds or prepareKind
                target.prepareContracts = exactTargetContracts ~= "" and exactTargetContracts or nil
                target.prepareKind, target.prepareValue = prepareKind, prepareValue
                -- A shared editor row contributes its canonical buff view even to another lane's alias.
                if pageKey == "auras3_styling" and prepareKind == "auraStyleContainer" and prepareValue == "buff" and controlId
                    and (declaredSetting == "auras3.shared.appearanceIconShapes.buff" and controlId:match("%.lane%.%a+%.auras3%-icon%-shape$")
                    or declaredSetting == "auras3.shared.animateNewIcons" and controlId:match("%.appearance%.%a+%.animate%-new%-icons$")) then
                    target.prepareValue = nil
                end
            end
        end
        local count = #records + 1
        -- For the word index: how much of the haystack is this row's own text, and the metadata many rows repeat.
        -- It reads label, place, page and group from the row itself. Two fields: they fit the row's 16 slots, a table would not.
        records[count] = setmetatable({ count, static = true, tokenLimit = CONTROL_TOKEN_LIMIT, exactTarget = target,
            key = pageKey, kind = kind ~= "" and kind or "control", searchIdentity = searchIdentity,
            label = labelInfo[1], labelNorm = labelInfo[2], sourceLabelNorm = labelInfo[3],
            hint = hintInfo[1], hintNorm = hintInfo[2], haystack = haystack,
            haystackWords = #base, haystackMetadata = metadataNorm }, page.recordMeta)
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
        decoder = { lines = blob:gmatch("[^\n]+"), records = {}, hintCache = {}, EnsurePage = EnsurePage,
            labels = {}, hints = {}, prepCache = {}, translations = {}, metadataText = {},
            locale = Search.Text.SearchEffectiveLocale and Search.Text.SearchEffectiveLocale(), metadata = {},
            contextValues = Search.StaticIndexContextBlob and {},
            contextText = {}, contextLines = (Search.StaticIndexContextBlob or ""):gmatch("[^\n]+"),
            metadataLines = (Search.StaticIndexMetadataBlob or ""):gmatch("[^\n]+"),
            keys = (Search.StaticIndexLocaleKeys or ""):gmatch("[^\n]+") }
        decoder.wordTokens = setmetatable({ _decoder = decoder }, { __index = ContextWordToken })
        state.decoder = decoder
    end
    for line in decoder.lines do
        DecodeLine(decoder, line)
        if deadline and debugprofilestop() >= deadline then return nil end
    end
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
