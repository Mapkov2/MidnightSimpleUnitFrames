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
local isB89 = catalog.encoding == "b89"
local width = catalog.width or 4
local step = width + 1
local find, sub, byte, char = string.find, string.sub, string.byte, string.char
local floor, tonumber, pairs = math.floor, tonumber, pairs
local digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
local B89_CHARS = "!\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ^_`abcdefghijklmnopqrstuvwxyz{|"
local B89_BANK = 704969
local B89_MAX = B89_BANK * 3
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

local function DecodeB89Line(data, groups, first)
    local group = groups[first]
    if group then return group end
    group = {}
    local cur = first
    local b = byte(data, cur)
    while b and b ~= 10 do
        local bank = 0
        if b >= 125 then
            bank = (b - 124) * B89_BANK
            cur = cur + 1
        end
        local b1, b2, b3 = byte(data, cur, cur + 2)
        local d1 = b1 <= 90 and (b1 - 33) or (b1 - 36)
        local d2 = b2 <= 90 and (b2 - 33) or (b2 - 36)
        local d3 = b3 <= 90 and (b3 - 33) or (b3 - 36)
        group[#group + 1] = bank + (d1 * 89 + d2) * 89 + d3
        cur = cur + 3
        b = byte(data, cur)
    end
    groups[first] = group
    return group
end

local function ReadGroupB89(data, groups, token, isPrefixed)
    if not data then return end
    local pos = 1
    local at = find(data, token, pos, true)
    while at do
        local first
        if isPrefixed then
            first = at
            while first > 1 and byte(data, first - 1) ~= 10 do first = first - 1 end
        elseif at == 1 or byte(data, at - 1) < 125 then
            first = at
            while first > 1 and byte(data, first - 1) ~= 10 do first = first - 1 end
            local p = first
            while p < at do
                p = p + (byte(data, p) >= 125 and 4 or 3)
            end
            if p ~= at then first = nil end
        end
        if first then return DecodeB89Line(data, groups, first) end
        pos = at + 1
        at = find(data, token, pos, true)
    end
end

local function EncodeB89(spellID)
    local bank = floor(spellID / B89_BANK)
    local rem = spellID - bank * B89_BANK
    local d3 = rem % 89 + 1
    rem = floor(rem / 89)
    local d2 = rem % 89 + 1
    local d1 = floor(rem / 89) + 1
    local tok = sub(B89_CHARS, d1, d1) .. sub(B89_CHARS, d2, d2) .. sub(B89_CHARS, d3, d3)
    if bank == 0 then return tok, false end
    return char(124 + bank) .. tok, true
end

local function ResolveSpellGroup(spellID)
    if isB89 then
        if spellID >= B89_MAX then return nil end
        local token, isPrefixed = EncodeB89(spellID)
        return ReadGroupB89(common, commonGroups, token, isPrefixed)
            or ReadGroupB89(localized, localizedGroups, token, isPrefixed)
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
