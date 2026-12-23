-- Custom action/talent IDs may differ from their same-name aura IDs. Resolve
-- the complete client-data group once, while compiling configuration. Native
-- candidate filters then own selection, including restricted combat auras.
-- No aura reads, event listeners, timers, protected calls or live refreshes.
local _, MSUF = ...
local A3 = MSUF.MSUF_Auras3
local catalog = A3.AuraAliasCatalog
-- No catalog (camelot without a known Forever marker): resolve nothing.
if type(catalog) ~= "table" then function A3.CompileCustomAuraAliases() end return end
local common, localized = catalog.common, catalog.localized
local commonIndex, localizedIndex = catalog.commonIndex, catalog.localizedIndex
local width = catalog.width or 4
local step = width + 1
local find, sub, byte = string.find, string.sub, string.byte
local floor, tonumber, pairs = math.floor, tonumber, pairs
local digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local resolved, commonGroups, localizedGroups = {}, {}, {}

local function ReadGroupB36(data, groups, token)
    if not data then return end
    -- C performs the string search over the selected-locale catalog. This
    -- avoids a permanent reverse index with hundreds of thousands of Lua keys.
    -- The result (including a miss) is memoized for the configured source ID.
    local at = find(data, token, 1, true)
    if not at then return end
    local first = at
    while first > step and byte(data, first - step) == 95 do first = first - step end
    local group = groups[first]
    if group then return group end
    group = {}
    at = first
    while byte(data, at) == 95 do
        group[#group + 1] = tonumber(sub(data, at + 1, at + width), 36)
        at = at + step
    end
    groups[first] = group
    return group
end

-- Each record carries the gap from the previous ID and the byte length
-- of its encoded successor. Skip unrelated records with two direct reads.
-- Indexed by the raw printable byte (33 to 126), without conversion.
-- The last tag is a gap extension and consumes one additional digit.
local advance = {
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8,
    1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8,
    1, 2, 3, 4, 5, 6, 7, 8, 1, 2, 3, 4, 5, 6, 7, 8,
    9, 10, 11, 12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12,
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2, 3, 4,
    5, 6, 7, 8, 9, 10, 11, 12,
}
local recordSize = {
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3,
    4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 5, 5, 5, 5,
    5, 5, 5, 5, 5, 5, 5, 5, nil, nil, nil, nil, nil, 2,
}

-- The directory skips empty regions, then locates a 94-ID page. All
-- offsets use three base-94 digits. See generate_aura_alias_catalog.py.
local OFFSET_BIAS = 33 * (94 * 94 + 94 + 1)
local function Successor(index, data, spellID)
    local page = floor(spellID / 94)
    local region = floor(page / 94)
    local a, b, c = byte(index, 1, 3)
    if not c or region >= (a * 94 + b) * 94 + c - OFFSET_BIAS then return end
    local pos = region * 3 + 4
    a, b, c = byte(index, pos, pos + 2)
    if not c then return end
    local leaf = (a * 94 + b) * 94 + c - OFFSET_BIAS
    if leaf <= 0 then return end
    pos = leaf + page % 94 * 3 + 1
    local d, e, f
    a, b, c, d, e, f = byte(index, pos, pos + 5)
    if not f then return end
    local offset = (a * 94 + b) * 94 + c - OFFSET_BIAS + 1
    local limit = (d * 94 + e) * 94 + f - OFFSET_BIAS
    if offset < 1 or limit > #data then return end
    local id = page * 94 - 1
    local getByte, increments, sizes = byte, advance, recordSize
    while offset <= limit do
        local tag = getByte(data, offset)
        local gap = increments[tag]
        if not gap then
            if tag ~= 126 or offset >= limit then return end
            id = id + getByte(data, offset + 1) - 33
        else
            id = id + gap
            if id >= spellID then
                if id > spellID then return end
                if tag <= 64 then return id + floor((tag - 33) / 8) + 1 end
                if tag <= 72 then return id - 1 end
                if offset + sizes[tag] - 1 > limit then return end
                local value = 0
                for i = offset + 1, offset + sizes[tag] - 1 do
                    value = value * 94 + byte(data, i) - 33
                end
                local distance = floor(value / 2) + 1
                if value % 2 == 1 then return id - distance end
                return id + distance
            end
        end
        offset = offset + sizes[tag]
    end
end

local function ReadIndexedGroup(index, data, groups, spellID)
    if not index or not data then return end
    local cached = groups[spellID]
    if cached then return cached end
    local id = Successor(index, data, spellID)
    if not id or id == spellID then return end
    local group = { spellID }
    local previous = spellID
    local wrapped = false
    while id ~= spellID do
        -- A valid group is sorted cyclically and wraps only once.
        if not id or id <= 0 or id == previous then return end
        if id < previous then
            if wrapped or id > spellID then return end
            wrapped = true
        elseif wrapped and id > spellID then
            return
        end
        if groups[id] then return groups[id] end
        group[#group + 1] = id
        previous = id
        id = Successor(index, data, id)
    end
    if wrapped then table.sort(group) end
    groups[group[1]] = group
    return group
end

local function ResolveSpellGroup(spellID)
    if commonIndex then
        return ReadIndexedGroup(commonIndex, common, commonGroups, spellID)
            or ReadIndexedGroup(localizedIndex, localized, localizedGroups, spellID)
    end
    if spellID >= 36 ^ width then return nil end
    local value, token = spellID, ""
    for _ = 1, width do
        local digit = value % 36 + 1
        token = sub(digits, digit, digit) .. token
        value = floor(value / 36)
    end
    token = "_" .. token
    return ReadGroupB36(common, commonGroups, token)
        or ReadGroupB36(localized, localizedGroups, token)
end

function A3.CompileCustomAuraAliases(spellIDs)
    if not spellIDs then return end
    for spellID in pairs(spellIDs) do
        if not resolved[spellID] then
            resolved[spellID] = true
            if spellID > 0 and spellID % 1 == 0 then
                local group = ResolveSpellGroup(spellID)
                if group then
                    local aliases = A3.AuraSpellIDAliases[spellID]
                    if aliases then
                        -- Explicit aliases may deliberately have a different
                        -- name (e.g. Fade to Nothing). Never lose that contract
                        -- or mutate the immutable group shared by other IDs.
                        local merged, seen = {}, {}
                        for i = 1, #group do
                            local id = group[i]
                            merged[#merged + 1], seen[id] = id, true
                        end
                        for i = 1, #aliases do
                            local id = aliases[i]
                            if not seen[id] then merged[#merged + 1], seen[id] = id, true end
                        end
                        group = merged
                    end
                    A3.AuraSpellIDAliases[spellID] = group
                end
            end
        end
    end
end
