--- Search public API wiring and page registration.

local _, MSUF = ...
MSUF = MSUF or (_G.MSUF_NS) or {}

local M = MSUF.MSUF2 or _G.MSUF2
if not M then return end

local Search = M.Search or {}
M.Search = Search

local API = Search._CoreAPI
if type(API) ~= "table" then return end

Search.SearchPlaceholderText = API.SearchPlaceholderText
Search.SearchBoxHasText = API.SearchBoxHasText
Search.RefreshSearchPlaceholder = API.RefreshSearchPlaceholder
Search.UpdateSearchPlaceholder = API.UpdateSearchPlaceholder
Search.MarkIndexDirty = API.MarkSearchIndexDirty
Search.CancelBackgroundIndex = API.CancelSearchBackgroundIndex
Search.ClearRegistryPage = API.ClearSearchRegistryPage
Search.BumpInputSerial = API.BumpSearchInputSerial
Search.RefreshResultsPage = API.RefreshSearchResultsPage
Search.ScheduleInputQuery = API.ScheduleSearchInputQuery
Search.RunInputQuery = API.RunSearchInputQuery
Search.OpenResults = API.OpenSearchResults
Search.OpenTarget = API.OpenSearchTarget
Search.WarmIndex = API.WarmSearchIndex
Search.SearchPages = API.SearchPages
Search.GetFAQRecords = API.GetFAQRecords
Search.TrimText = API.TrimText
Search.ShortLabel = API.ShortLabel
local Routing = Search._RoutingAPI
if type(Routing) == "table" then
    Search.RouteForTarget = Routing.SearchRouteForTarget
    Search.ApplyRoute = Routing.ApplySearchRoute
end

if type(M.RegisterPage) == "function" and type(API.BuildSearchPage) == "function" then
    M.RegisterPage("search", { title = "Search", build = API.BuildSearchPage, version = 1 })
end

local GROUP_KINDS = { "party", "raid", "mythicraid" }
local UNIT_SCOPES = {
    { db = "player", page = "uf_player" },
    { db = "target", page = "uf_target" },
    { db = "focus", page = "uf_focus" },
    { db = "targettarget", page = "uf_targettarget" },
    { db = "focustarget", page = "uf_focustarget" },
    { db = "pet", page = "uf_pet" },
    { db = "pettarget", page = "uf_pettarget" },
    { db = "boss1", page = "uf_boss" },
    { db = "arena1", page = "uf_arena" },
}
local CORNER_SLOTS = { "TL", "TR", "BL", "BR" }
local DEBUFF_PRESETS = { SATED = true, DESERTER = true, CHALLENGE_DEBUFFS = true }
local HEALER_PRESETS = {
    PRESERVATION_EVOKER = true, AUGMENTATION_EVOKER = true, RESTO_DRUID = true,
    DISC_PRIEST = true, HOLY_PRIEST = true, MISTWEAVER_MONK = true,
    RESTO_SHAMAN = true, HOLY_PALADIN = true,
}

local function PlainString(value)
    if issecretvalue and issecretvalue(value) then return nil end
    if type(value) == "string" and value ~= "" then return value end
    return nil
end

local function SafeSpellName(spellID)
    spellID = tonumber(spellID)
    if not spellID or spellID <= 0 then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local name = PlainString(C_Spell.GetSpellName(spellID))
        if name then return name end
    end
    if GetSpellInfo then
        local name = PlainString(GetSpellInfo(spellID))
        if name then return name end
    end
    return nil
end

local function SortedKeys(tbl)
    local keys = {}
    for key in pairs(type(tbl) == "table" and tbl or {}) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

local function PushText(list, seen, value)
    if type(value) ~= "string" or value == "" then return end
    local key = value:lower()
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = value
end

local function PushTranslated(list, seen, value)
    if type(value) ~= "string" or value == "" then return end
    PushText(list, seen, value)
    if M.Tr then PushText(list, seen, M.Tr(value)) end
end

local function TrackableSpellIDs(si, specKey, info)
    local ids, seen = {}, {}
    local function Add(raw)
        local id = tonumber(raw)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    if type(info) == "table" then
        Add(info.spellID or info.spellId or info.id)
        local auraName = info.name
        if auraName then
            if si.SpellIDs and si.SpellIDs[specKey] then Add(si.SpellIDs[specKey][auraName]) end
            if si.SecretSpellIDs and si.SecretSpellIDs[specKey] then Add(si.SecretSpellIDs[specKey][auraName]) end
            local alts = si.AltSpellIDs and si.AltSpellIDs[specKey]
            for altID, mapped in pairs(type(alts) == "table" and alts or {}) do
                if mapped == auraName then Add(altID) end
            end
            Add(auraName)
        end
    end
    return ids
end

local function SupportsGroup(kind)
    local client = MSUF.Client
    return not (client and client.SupportsGroupKind) or client.SupportsGroupKind(kind) == true
end

local function Tr(text)
    return M.Tr and M.Tr(text) or text
end

local function PageBreadcrumb(pageKey)
    if M.NavPath then
        local path = M.NavPath(pageKey)
        if type(path) == "string" and path ~= "" and path ~= pageKey then return path end
    end
    if pageKey == "gf_auras" or pageKey == "gf_indicators" then return Tr("Party/Raid Frames") end
    local unit = pageKey and pageKey:match("^uf_(.+)$")
    if unit then
        local info = M.UnitPage and M.UnitPage.UNIT_PAGES and M.UnitPage.UNIT_PAGES[pageKey]
        return Tr(info and info.title or unit)
    end
    return Tr(pageKey or "")
end

local function EmitSpellIndicatorRow(emit, label, groupCrumb, sectionLabel, specDisplayTr, prepareValue, kw)
    emit({
        pageKey = "gf_auras", kind = "button", label = label,
        section = sectionLabel .. " - " .. specDisplayTr,
        hint = groupCrumb .. " > " .. sectionLabel .. " > " .. specDisplayTr,
        sectionId = "gf_auras_spell_indicators",
        prepareKind = "groupSpellIndicator",
        prepareValue = prepareValue,
        keywords = kw,
    })
end

local function EmitSpellIndicatorRows(emit, seenIDs, step)
    if not M.PageDescriptor("gf_auras") then return end
    local si = MSUF.GF and MSUF.GF.SpellIndicators
    if not (si and type(si.TrackableAuras) == "table") then return end
    local specInfo = type(si.SpecInfo) == "table" and si.SpecInfo or {}
    local emitted = {}
    local groupCrumb = PageBreadcrumb("gf_auras")
    local sectionLabel = Tr("Spell indicators")
    for _, specKey in ipairs(SortedKeys(si.TrackableAuras)) do
        if step then step() end
        local list = si.TrackableAuras[specKey]
        local sInfo = specInfo[specKey]
        local specDisplay = type(sInfo) == "table" and sInfo.display or specKey
        local specDisplayTr = Tr(specDisplay)
        for i = 1, type(list) == "table" and #list or 0 do
            local info = list[i]
            local auraName = type(info) == "table" and info.name or nil
            if auraName and auraName ~= "" and info.custom ~= true then
                local ids = TrackableSpellIDs(si, specKey, info)
                local liveName = ids[1] and SafeSpellName(ids[1]) or nil
                local english = PlainString(info.display) or auraName
                local label = liveName or Tr(english)
                local kw, kwSeen = {}, {}
                PushTranslated(kw, kwSeen, english)
                PushText(kw, kwSeen, auraName)
                PushText(kw, kwSeen, liveName)
                PushTranslated(kw, kwSeen, specDisplay)
                PushTranslated(kw, kwSeen, "Spell indicators")
                PushText(kw, kwSeen, "spell icon")
                PushText(kw, kwSeen, "spell icons")
                for j = 1, #ids do
                    seenIDs[ids[j]] = true
                    PushText(kw, kwSeen, tostring(ids[j]))
                    PushText(kw, kwSeen, SafeSpellName(ids[j]))
                end
                emitted[specKey .. "\031" .. auraName] = true
                EmitSpellIndicatorRow(emit, label, groupCrumb, sectionLabel, specDisplayTr, ":" .. specKey .. ":" .. auraName, kw)
            end
        end
    end
    local db = type(MSUF_DB) == "table" and MSUF_DB or nil
    if not db then return end
    for _, kind in ipairs(GROUP_KINDS) do
        local gf = SupportsGroup(kind) and db["gf_" .. kind]
        local specs = type(gf) == "table" and type(gf.spellIndicators) == "table" and gf.spellIndicators.specs or nil
        for _, specKey in ipairs(SortedKeys(specs)) do
            if step then step() end
            local specCfg = specs[specKey]
            local sInfo = specInfo[specKey]
            local specDisplay = type(sInfo) == "table" and sInfo.display or specKey
            local specDisplayTr = Tr(specDisplay)
            for _, auraName in ipairs(SortedKeys(specCfg)) do
                local entry = specCfg[auraName]
                local dedupe = specKey .. "\031" .. auraName
                if type(entry) == "table" and (entry.custom == true or tonumber(auraName)) and not emitted[dedupe] then
                    local primary = tonumber(entry.spellID) or tonumber(auraName)
                    local liveName = SafeSpellName(primary)
                    local label = liveName or PlainString(entry.display) or tostring(primary or auraName)
                    local kw, kwSeen = {}, {}
                    PushText(kw, kwSeen, label)
                    PushText(kw, kwSeen, PlainString(entry.display))
                    PushTranslated(kw, kwSeen, specDisplay)
                    PushTranslated(kw, kwSeen, "Spell indicators")
                    PushText(kw, kwSeen, "custom buff")
                    PushText(kw, kwSeen, "spell icon")
                    if primary then PushText(kw, kwSeen, tostring(primary)) end
                    if type(entry.spells) == "string" then
                        for idText in entry.spells:gmatch("%d+") do
                            PushText(kw, kwSeen, idText)
                            PushText(kw, kwSeen, SafeSpellName(idText))
                        end
                    end
                    emitted[dedupe] = true
                    EmitSpellIndicatorRow(emit, label, groupCrumb, sectionLabel, specDisplayTr, kind .. ":" .. specKey .. ":" .. auraName, kw)
                end
            end
        end
    end
end

local function EmitCuratedSpellMap(emit, dataMap, pageKey, partName, sectionId, extraWords, seenIDs, step)
    if type(dataMap) ~= "table" or not M.PageDescriptor(pageKey) then return end
    local section = Tr(partName)
    local hint = PageBreadcrumb(pageKey) .. " > " .. section
    local byName = {}
    local order = {}
    for _, classKey in ipairs(SortedKeys(dataMap)) do
        if step then step() end
        local entries = dataMap[classKey]
        for i = 1, type(entries) == "table" and #entries or 0 do
            local item = entries[i]
            local id, english = type(item) == "table" and tonumber(item[1]) or nil, type(item) == "table" and PlainString(item[2]) or nil
            if id and english and english ~= "Defensive" then
                local bucket = byName[english]
                if not bucket then
                    bucket = { english = english, ids = {}, seen = {} }
                    byName[english] = bucket
                    order[#order + 1] = bucket
                end
                if not bucket.seen[id] then
                    bucket.seen[id] = true
                    bucket.ids[#bucket.ids + 1] = id
                end
                if type(item[3]) == "table" then
                    for k = 1, #item[3] do
                        local aliasID = tonumber(item[3][k])
                        if aliasID and not bucket.seen[aliasID] then
                            bucket.seen[aliasID] = true
                            bucket.ids[#bucket.ids + 1] = aliasID
                        end
                    end
                end
            end
        end
    end
    for i = 1, #order do
        local bucket = order[i]
        local liveName = SafeSpellName(bucket.ids[1])
        local label = liveName or bucket.english
        local kw, kwSeen = {}, {}
        PushText(kw, kwSeen, bucket.english)
        PushText(kw, kwSeen, liveName)
        PushTranslated(kw, kwSeen, partName)
        for j = 1, #bucket.ids do
            local id = bucket.ids[j]
            if seenIDs then seenIDs[id] = true end
            PushText(kw, kwSeen, tostring(id))
            PushText(kw, kwSeen, SafeSpellName(id))
        end
        for j = 1, #extraWords do PushText(kw, kwSeen, extraWords[j]) end
        emit({
            pageKey = pageKey, kind = "button", label = label,
            section = section, hint = hint, sectionId = sectionId,
            prepareKind = "coreAuraTarget", prepareValue = partName,
            keywords = kw,
        })
    end
end

local function EmitGroupHighlightsRows(emit, seenIDs, step)
    local a3 = MSUF.MSUF_Auras3
    if not (a3 and a3.GetGroupHighlightsSpellIDHash and M.PageDescriptor("gf_auras")) then return end
    local hash = a3.GetGroupHighlightsSpellIDHash()
    local section = Tr("Group Highlights")
    local hint = PageBreadcrumb("gf_auras") .. " > " .. section
    local emittedNames = {}
    for _, spellID in ipairs(SortedKeys(hash)) do
        if step then step() end
        local id = tonumber(spellID)
        if id and id > 0 and not seenIDs[id] then
            local liveName = SafeSpellName(id)
            if liveName and not emittedNames[liveName] then
                emittedNames[liveName] = true
                local kw, kwSeen = {}, {}
                PushText(kw, kwSeen, liveName)
                PushText(kw, kwSeen, tostring(id))
                PushTranslated(kw, kwSeen, "Group Highlights")
                PushText(kw, kwSeen, "external")
                PushText(kw, kwSeen, "externals")
                PushText(kw, kwSeen, "cooldown")
                emit({
                    pageKey = "gf_auras", kind = "button", label = liveName,
                    section = section, hint = hint, sectionId = "gf_auras_highlights",
                    prepareKind = "coreAuraTarget", prepareValue = "Buffs",
                    keywords = kw,
                })
            end
        end
    end
end

local function EmitAuraPresetRows(emit, step)
    local a3 = MSUF.MSUF_Auras3
    local model = a3 and a3.MenuModel
    if not (model and model.BlacklistPresetValues and model.BlacklistSpellValues and M.PageDescriptor("uf_player")) then return end
    local presets = model.BlacklistPresetValues()
    local section = Tr("Aura lists")
    local hint = PageBreadcrumb("uf_player") .. " > " .. section
    for i = 1, type(presets) == "table" and #presets or 0 do
        if step then step() end
        local item = presets[i]
        if type(item) == "table" and not item.header and type(item.value) == "string" and item.value ~= "" then
            local kw, kwSeen = {}, {}
            PushTranslated(kw, kwSeen, item.text)
            PushTranslated(kw, kwSeen, "Blacklist")
            PushTranslated(kw, kwSeen, "Aura lists")
            PushText(kw, kwSeen, "preset")
            if not HEALER_PRESETS[item.value] then
                PushText(kw, kwSeen, item.tooltip)
                local spells = model.BlacklistSpellValues(item.value)
                for j = 1, math.min(type(spells) == "table" and #spells or 0, 14) do
                    local s = spells[j]
                    if type(s) == "table" and s.value then
                        PushText(kw, kwSeen, s.value)
                        PushText(kw, kwSeen, SafeSpellName(s.value))
                    end
                end
            end
            local lane = DEBUFF_PRESETS[item.value] and "debuff" or "buff"
            emit({
                pageKey = "uf_player", kind = "button",
                label = Tr(item.text),
                section = section, hint = hint, sectionId = "uf_player_aura_lists",
                prepareKind = "coreAuraList", prepareValue = lane,
                keywords = kw,
            })
        end
    end
end

local function EmitSavedSpellID(emit, seen, pageKey, section, sectionId, prepareKind, prepareValue, spellID, extraWord)
    local id = tonumber(spellID)
    if not id or id <= 0 then return end
    local dedupe = pageKey .. "\031" .. prepareValue .. "\031" .. id
    if seen[dedupe] then return end
    seen[dedupe] = true
    local liveName = SafeSpellName(id)
    local label = liveName or ("Spell " .. id)
    local kw, kwSeen = {}, {}
    PushText(kw, kwSeen, liveName)
    PushText(kw, kwSeen, tostring(id))
    PushText(kw, kwSeen, section)
    PushText(kw, kwSeen, extraWord)
    emit({
        pageKey = pageKey, kind = "button", label = label,
        section = section, hint = PageBreadcrumb(pageKey) .. " > " .. section,
        sectionId = sectionId,
        prepareKind = prepareKind, prepareValue = prepareValue,
        keywords = kw,
    })
end

local function EmitSavedAuraRows(emit)
    local db = type(MSUF_DB) == "table" and MSUF_DB or nil
    if not db then return end
    local seen = {}
    local blacklistLabel = M.Tr and M.Tr("Aura lists") or "Aura lists"
    local perUnit = type(db.auras3) == "table" and type(db.auras3.perUnit) == "table" and db.auras3.perUnit or nil
    if perUnit then
        for _, unitInfo in ipairs(UNIT_SCOPES) do
            local pu = M.PageDescriptor(unitInfo.page) and perUnit[unitInfo.db]
            if type(pu) == "table" then
                local bl = type(pu.blacklist) == "table" and pu.blacklist or nil
                if bl then
                    local lanes = { { bl.buffs, "buff" }, { bl.debuffs, "debuff" }, { bl, "buff" } }
                    for i = 1, #lanes do
                        local spells = type(lanes[i][1]) == "table" and lanes[i][1].spells or nil
                        for _, idKey in ipairs(SortedKeys(spells)) do
                            if spells[idKey] then
                                EmitSavedSpellID(emit, seen, unitInfo.page, blacklistLabel, unitInfo.page .. "_aura_lists",
                                    "coreAuraList", lanes[i][2], idKey, "blacklist")
                            end
                        end
                    end
                end
                local custom = type(pu.customContainers) == "table" and pu.customContainers or nil
                for idx = 1, 5 do
                    local c = custom and custom[idx]
                    local spells = type(c) == "table" and c.spells or nil
                    if type(spells) == "table" then
                        local partName = idx <= 3 and ("Custom container " .. idx)
                            or (unitInfo.db == "player" and "Defensive Buffs" or "Dots on target")
                        for _, idKey in ipairs(SortedKeys(spells)) do
                            if spells[idKey] then
                                EmitSavedSpellID(emit, seen, unitInfo.page, M.Tr and M.Tr(partName) or partName,
                                    unitInfo.page .. "_custom_" .. idx, "coreAuraTarget", partName, idKey, "whitelist")
                            end
                        end
                    end
                end
            end
        end
    end
    for _, kind in ipairs(GROUP_KINDS) do
        local gf = SupportsGroup(kind) and db["gf_" .. kind]
        if type(gf) == "table" then
            local auras = type(gf.auras) == "table" and gf.auras or nil
            if auras and M.PageDescriptor("gf_auras") then
                for _, lane in ipairs({ "buff", "debuff" }) do
                    local bl = type(auras[lane]) == "table" and type(auras[lane].blacklist) == "table" and auras[lane].blacklist.spells or nil
                    for _, idKey in ipairs(SortedKeys(bl)) do
                        if bl[idKey] then
                            EmitSavedSpellID(emit, seen, "gf_auras", blacklistLabel, "gf_auras_blacklist",
                                "coreAuraList", kind .. ":" .. lane, idKey, "blacklist")
                        end
                    end
                end
            end
            if M.PageDescriptor("gf_indicators") then
                local cornerLabel = M.Tr and M.Tr("Corner indicators") or "Corner indicators"
                for _, slot in ipairs(CORNER_SLOTS) do
                    local cfg = gf["ciCustom" .. slot]
                    if type(cfg) == "table" and type(cfg.spells) == "string" and cfg.spells ~= "" then
                        for idText in cfg.spells:gmatch("%d+") do
                            EmitSavedSpellID(emit, seen, "gf_indicators", cornerLabel, "gf_indicators_corners",
                                "coreAuraTarget", kind .. ":Corner indicators:" .. slot, idText, "corner indicator")
                        end
                    end
                end
            end
        end
    end
end

local function EmitDynamicKnobRows(emit)
    local client = MSUF.Client
    if not (client and client.SupportsPartyFrameDebuffFilter and M.PageDescriptor("gf_auras")) then return end
    local label = M.Tr and M.Tr("Hide debuffs Blizzard hides") or "Hide debuffs Blizzard hides"
    local section = M.Tr and M.Tr("Debuffs") or "Debuffs"
    for _, kind in ipairs(GROUP_KINDS) do
        if SupportsGroup(kind) then
            local kw, kwSeen = {}, {}
            PushTranslated(kw, kwSeen, "Hide debuffs Blizzard hides")
            PushTranslated(kw, kwSeen, "Debuffs")
            PushText(kw, kwSeen, kind)
            PushText(kw, kwSeen, "blizzard hidden debuffs")
            PushText(kw, kwSeen, "party frame debuff filter")
            emit({
                pageKey = "gf_auras", kind = "toggle", label = label, section = section,
                controlId = "menu2.gf_auras.auras.group-workspace.lane.debuff.filters.hide-blizzard-hidden",
                settingKey = "gf_" .. kind .. ".auras.debuff.hideBlizzardHidden",
                prepareKind = "groupScope", prepareValue = kind,
                keywords = kw,
            })
        end
    end
end

local function RunCoreSpellEmit(emit, step)
    local seenIDs = {}
    EmitSpellIndicatorRows(emit, seenIDs, step)
    local a3 = MSUF.MSUF_Auras3
    if a3 then
        EmitCuratedSpellMap(emit, a3.BigDefensiveData, "uf_player", "Defensive Buffs", "uf_player_defensives",
            { "defensive", "defensives", "big defensive", "defensive buffs", "group highlights", "cooldown", "buff" }, seenIDs, step)
        EmitCuratedSpellMap(emit, a3.TargetDotData, "uf_target", "Dots on target", "uf_target_dots",
            { "dot", "dots", "dots on target", "debuff", "target", "aura" }, nil, step)
        EmitGroupHighlightsRows(emit, seenIDs, step)
        EmitAuraPresetRows(emit, step)
    end
    EmitSavedAuraRows(emit)
    EmitDynamicKnobRows(emit)
end

local lastCoreSpellStamp
local function BuildCoreSpellStamp()
    local db = type(MSUF_DB) == "table" and MSUF_DB or nil
    if not db then return "empty" end
    local custom, bl, cc, corners = 0, 0, 0, 0
    for _, kind in ipairs(GROUP_KINDS) do
        local gf = db["gf_" .. kind]
        if type(gf) == "table" then
            local specs = type(gf.spellIndicators) == "table" and gf.spellIndicators.specs or nil
            for _, specCfg in pairs(type(specs) == "table" and specs or {}) do
                for auraName, entry in pairs(type(specCfg) == "table" and specCfg or {}) do
                    if type(entry) == "table" and (entry.custom == true or tonumber(auraName)) then custom = custom + 1 end
                end
            end
            local auras = type(gf.auras) == "table" and gf.auras or nil
            for _, lane in ipairs({ "buff", "debuff" }) do
                local spells = auras and type(auras[lane]) == "table" and type(auras[lane].blacklist) == "table" and auras[lane].blacklist.spells or nil
                for _, on in pairs(type(spells) == "table" and spells or {}) do if on then bl = bl + 1 end end
            end
            for _, slot in ipairs(CORNER_SLOTS) do
                local cfg = gf["ciCustom" .. slot]
                if type(cfg) == "table" and type(cfg.spells) == "string" then corners = corners + #cfg.spells end
            end
        end
    end
    local perUnit = type(db.auras3) == "table" and type(db.auras3.perUnit) == "table" and db.auras3.perUnit or nil
    for _, pu in pairs(perUnit or {}) do
        if type(pu) == "table" then
            local b = type(pu.blacklist) == "table" and pu.blacklist or nil
            if b then
                for _, sub in ipairs({ b.buffs, b.debuffs, b }) do
                    for _, on in pairs(type(sub) == "table" and type(sub.spells) == "table" and sub.spells or {}) do
                        if on then bl = bl + 1 end
                    end
                end
            end
            for idx = 1, 5 do
                local c = type(pu.customContainers) == "table" and pu.customContainers[idx] or nil
                for _, on in pairs(type(c) == "table" and type(c.spells) == "table" and c.spells or {}) do
                    if on then cc = cc + 1 end
                end
            end
        end
    end
    return custom .. ":" .. bl .. ":" .. cc .. ":" .. corners
end

local function CoreSpellContextChanged()
    local stamp = BuildCoreSpellStamp()
    if lastCoreSpellStamp == nil then
        lastCoreSpellStamp = stamp
        return false
    end
    if stamp ~= lastCoreSpellStamp then
        lastCoreSpellStamp = stamp
        return true
    end
    return false
end

local function CollectCoreSpellRows()
    lastCoreSpellStamp = BuildCoreSpellStamp()
    local rows = {}
    RunCoreSpellEmit(function(row) rows[#rows + 1] = row end)
    return rows
end

local function BeginCoreSpellRows()
    return coroutine.wrap(function(due)
        lastCoreSpellStamp = BuildCoreSpellStamp()
        local batch = {}
        local function Step()
            if due() then
                local out = #batch > 0 and batch or nil
                batch = {}
                due = coroutine.yield(out, false)
            end
        end
        local function Emit(row)
            batch[#batch + 1] = row
            if #batch >= 6 or due() then
                local out = batch
                batch = {}
                due = coroutine.yield(out, false)
            end
        end
        RunCoreSpellEmit(Emit, Step)
        return batch, true
    end)
end

local function ResolveCoreSpellTarget(pageKey, target)
    if type(target) ~= "table" then return end
    local kind = target.prepareKind
    if kind ~= "groupSpellIndicator" and kind ~= "coreAuraTarget" and kind ~= "coreAuraList" then return end
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    local value = tostring(target.prepareValue or "")
    if kind == "groupSpellIndicator" then
        local scopeHint, specKey, auraName = value:match("^([^:]*):([^:]+):(.+)$")
        if not (specKey and auraName) then return false end
        local scope = (scopeHint ~= "" and scopeHint)
            or (M.GroupEditor and M.GroupEditor.CurrentScope and M.GroupEditor.CurrentScope())
            or M.gfScope or "party"
        if not SupportsGroup(scope) then scope = "party" end
        M.gfSpellInspectSpec = M.gfSpellInspectSpec or {}
        M.gfSpellInspectSpec[scope] = specKey
        if M.GroupPage then
            local siCfg = M.GroupPage.SpellIndicators and M.GroupPage.SpellIndicators(scope)
            if type(siCfg) == "table" and siCfg.spec == "multi" then
                M.gfSpellMultiSpecSelection = M.gfSpellMultiSpecSelection or {}
                M.gfSpellMultiSpecSelection[scope] = specKey
            end
            if M.GroupPage.SetCurrentSpellAura then
                M.GroupPage.SetCurrentSpellAura(scope, auraName, specKey)
            end
        end
        return "gf_auras", {
            pageKey = "gf_auras",
            controlId = "menu2.gf_auras.group.spell.tile.slot.1",
            prepareKind = "groupScope",
            prepareValue = scope,
            label = target.label,
            _msufSpellAura = auraName,
        }
    end
    if kind == "coreAuraList" then
        local scopeHint, lane = value:match("^([^:]+):([^:]+)$")
        if scopeHint then
            return pageKey, {
                pageKey = pageKey, prepareKind = "groupScope", prepareValue = scopeHint,
                label = target.label, _msufCoreAuraList = lane,
            }
        end
        return pageKey, { pageKey = pageKey, label = target.label, _msufCoreAuraList = value }
    end
    local scopeHint, partName, cornerSlot = value:match("^([^:]+):([^:]+):([^:]+)$")
    if scopeHint and partName then
        if cornerSlot and M.SetMenuStateValue then M.SetMenuStateValue("gfCornerSlotSelection", cornerSlot) end
        return pageKey, {
            pageKey = pageKey, prepareKind = "groupScope", prepareValue = scopeHint,
            label = target.label, _msufCoreAuraPart = partName,
        }
    end
    return pageKey, { pageKey = pageKey, label = target.label, _msufCoreAuraPart = value }
end

if M.RegisterSearchProvider then
    M.RegisterSearchProvider("MSUF_Core.Spells", CollectCoreSpellRows, CoreSpellContextChanged, BeginCoreSpellRows)
end
if M.RegisterSearchTargetResolver then
    M.RegisterSearchTargetResolver("core-spell-search", ResolveCoreSpellTarget)
end
