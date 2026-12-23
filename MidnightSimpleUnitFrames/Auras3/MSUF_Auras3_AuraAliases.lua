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

-- These tables mirror the record types in generate_aura_alias_catalog.py.
-- One indexed read gives the ID increment and one gives the full record
-- size, so the scan does not decode payloads for unrelated spells.
local advance, recordSize, jump
if commonIndex then
    advance = {
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 1, 2, 3, 4, 5, 1,
        2, 3, 1, 2, 1, 1, 1, 1, 1, 1, 1, 1, 2, 1, 3, 1,
        1, 1, 2, 3, 1, 1, 1, 1, 1, 2, 2, 3, 4, 1, 2, 3,
        4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2, 3, 4, 5, 6, 7,
        8, 9, 10, 11, 12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11,
        12, 2, 3, 4, 6, 10, 16, 12, 24, 36, 48, 60, 72, 84,
    }
    recordSize = {
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
        2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3, 3, 3, 2, 2, 2,
        2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 3, 3, 3, 3,
        3, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4,
        4, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    }
    jump = {
        1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 2, 3,
        3, 3, 4, 4, 5, 6, 7, 8, 9, 10, -1, -2, -2, -3, -3, -4,
        74, 168, 74, 74, 7036, 15872, 24708, 33544, 42380, 7036, 15872, 7036, 7036,
    }
end

-- The directory omits empty regions. Each leaf holds 95 two-digit
-- corrections relative to a base offset and a 94-byte stride per page.
local TWO_BIAS = 33 * (94 + 1)
local THREE_BIAS = 33 * (94 * 94 + 94 + 1)
local BASE_BIAS = THREE_BIAS + 94 * 94 + TWO_BIAS
local function Successor(index, data, spellID)
    local page = floor(spellID / 94)
    local region = floor(page / 94)
    local a, b = byte(index, 1, 2)
    if not b or region >= a * 94 + b - TWO_BIAS then return end
    local pos = region * 6 + 3
    local c, d, e, f
    a, b, c, d, e, f = byte(index, pos, pos + 5)
    if not f then return end
    local leaf = (a * 94 + b) * 94 + c - THREE_BIAS
    if leaf <= 0 then return end
    local slot = page % 94
    local base = (d * 94 + e) * 94 + f - BASE_BIAS + slot * 94
    pos = leaf + slot * 2 + 1
    a, b, c, d = byte(index, pos, pos + 3)
    if not d then return end
    local offset = base + a * 94 + b + 1
    local limit = base + c * 94 + d + 94
    if offset < 1 or limit > #data then return end
    local id = page * 94 - 1
    local getByte, increments, sizes = byte, advance, recordSize
    while offset <= limit do
        local tag = getByte(data, offset)
        local gap = increments[tag]
        if not gap then return end
        id = id + gap
        if id >= spellID then
            -- Skip tags cover holes. A run contains only consecutive
            -- IDs with successor +1, including its final member.
            if tag >= 120 then return end
            if tag >= 114 then return spellID + 1 end
            if id > spellID then return end
            if tag <= 64 then return id + jump[tag - 32] end
            local last = offset + sizes[tag] - 1
            if last > limit then return end
            a, b, c = getByte(data, offset + 1, last)
            if c then
                -- The first digit selects a nonempty region in the
                -- reverse directory at the end of the index.
                pos = (32 - a) * 2
                d, e = getByte(index, pos, pos + 1)
                if not e then return end
                return ((d * 94 + e - TWO_BIAS) * 94 + b - 33) * 94 + c - 33
            end
            local value = b and (a - 33) * 94 + b - 33 or a - 33
            if tag <= 77 then return id + value + jump[tag - 32] end
            return id + value - (b and 1800 or 20)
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
