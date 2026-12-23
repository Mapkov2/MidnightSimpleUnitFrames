-- V2 sparse decoder, round-trip persistence and public storage entry points.
local _, MSUF = ...
local Parts = MSUF.DefaultsSchemaParts
local ClearScratch = Parts.ClearScratch
local CountTables = Parts.CountTables
local Plain = Parts.Plain
local RestoreLegacyPersistence = Parts.RestoreLegacyPersistence
local Schema = Parts.Schema
local scratchLists = Parts.scratchLists
local scratchPath = Parts.scratchPath
local scratchRefs = Parts.scratchRefs
local sparseToken = Parts.sparseToken
local sparseV2Fields, sparseV2Owners, sparseV2Bytes
local sparseV3 = Parts.sparseV3
-- V2 records only fields actually removed; unlike V1 it never reconstructs an
-- absent optional field merely because its owner exists. The field pool and
-- owner order above are immutable. Future dictionary changes need a new version.
local sparseV2Marker = "_msufSparseDefaultsV2"
local sparseV2Before, sparseV2Tables, sparseV2Nibbles, sparseV2Pieces = {}, {}, {}, {}
local sparseV2Absent = {}
local sparseV2Symbols, sparseV2Bits = {}, { 1, 2, 4, 8 }
for i = 0, 15 do sparseV2Symbols[i] = ("0123456789abcdef"):sub(i + 1, i + 1) end
local sparseV2Size = 0
local sparseV2MaskSize
local function InitializeSparse()
    if sparseV2MaskSize then return end
    local data = MSUF.DefaultsStorageData
    data.Load()
    sparseV2Fields, sparseV2Owners = data.sparseV2Fields, data.sparseV2Owners
    for i = 1, #sparseV2Owners do
        local owner = sparseV2Owners[i]
        owner.offset = sparseV2Size
        sparseV2Tables[i] = false
        for j = 1, #owner.fields do sparseV2Before[sparseV2Size + j] = false end
        sparseV2Size = sparseV2Size + #owner.fields
    end
    sparseV2Bytes = {}
    for i = 1, #sparseV2Fields do
        local field = sparseV2Fields[i]
        sparseV2Bytes[i] = #field[1] + #tostring(field[2]) + 4
    end
    sparseV2MaskSize = math.ceil(sparseV2Size / 4)
    for i = 1, sparseV2MaskSize do sparseV2Nibbles[i], sparseV2Pieces[i] = 0, "" end
    sparseV3.Initialize()
end

local function ResolveSparseV2Owners(profile, refs, lists)
    for i = 1, #sparseV2Owners do
        local node = profile
        local path = sparseV2Owners[i].path
        for j = 1, #path do
            if type(node) ~= "table" or lists[node] then
                node = nil
                break
            end
            if refs[node] ~= 1 then return false end
            node = node[path[j]]
        end
        if type(node) == "table" then
            if refs[node] ~= 1 then return false end
            if lists[node] then node = nil end
        else
            node = nil
        end
        sparseV2Tables[i] = node or false
    end
    return true
end

local function ReleaseSparseV2(rollback)
    sparseV3.Release(rollback)
    for i = 1, #sparseV2Owners do
        local spec, owner = sparseV2Owners[i], sparseV2Tables[i]
        for j = 1, #spec.fields do
            local slot = spec.offset + j
            local before = sparseV2Before[slot]
            if rollback and owner then
                local key = sparseV2Fields[spec.fields[j]][1]
                if before == sparseV2Absent then owner[key] = nil else owner[key] = before end
            end
            sparseV2Before[slot] = false
        end
        sparseV2Tables[i] = false
    end
end

local function SparseV2Bit(slot)
    local index = math.floor((slot - 1) / 4) + 1
    local bit = sparseV2Bits[(slot - 1) % 4 + 1]
    return math.floor(sparseV2Nibbles[index] / bit) % 2 == 1
end

local function ReadSparseV2Mask(mask)
    if type(mask) ~= "string" or #mask ~= sparseV2MaskSize then return false end
    local nonzero = false
    for i = 1, sparseV2MaskSize do
        local byte = mask:byte(i)
        local value
        if byte >= 48 and byte <= 57 then value = byte - 48
        elseif byte >= 97 and byte <= 102 then value = byte - 87
        else return false end
        sparseV2Nibbles[i] = value
        if value ~= 0 then nonzero = true end
    end
    local tail = sparseV2Size % 4
    return nonzero and (tail == 0 or sparseV2Nibbles[sparseV2MaskSize] < 2 ^ tail)
end

local function ValidateSparseV2MaskOwners()
    for i = 1, #sparseV2Owners do
        local spec = sparseV2Owners[i]
        if not sparseV2Tables[i] then
            for j = 1, #spec.fields do
                if SparseV2Bit(spec.offset + j) then return false end
            end
        end
    end
    return true
end

local function ApplySparseV2(restore)
    local count = 0
    for i = 1, #sparseV2Owners do
        local spec, owner = sparseV2Owners[i], sparseV2Tables[i]
        if owner then
            for j = 1, #spec.fields do
                if SparseV2Bit(spec.offset + j) then
                    local field = sparseV2Fields[spec.fields[j]]
                    local key, default = field[1], field[2]
                    if restore then
                        if owner[key] == nil then
                            owner[key] = default
                            count = count + 1
                        end
                    elseif owner[key] == default then
                        owner[key] = nil
                        count = count + 1
                    end
                end
            end
        end
    end
    return count
end

local function ValidateSparseV2(profile, prepared, revision)
    if profile._msufDefaultsRevision ~= (revision or sparseToken) or not ReadSparseV2Mask(profile[sparseV2Marker]) then return false end
    if not prepared then
        local ok = CountTables(profile, scratchRefs, scratchPath, 0, scratchLists)
            and ResolveSparseV2Owners(profile, scratchRefs, scratchLists)
            and (profile[sparseV3.Marker] == nil or sparseV3.Resolve(profile, scratchRefs, scratchLists))
        ClearScratch()
        if not ok then return false end
    end
    return ValidateSparseV2MaskOwners() and sparseV3.Validate(profile)
end

local function RestoreSparseV2(profile, prepared, revision)
    -- Validate the entire mask and all referenced owners before the first write.
    if not ValidateSparseV2(profile, prepared, revision) then return false end
    if profile[sparseV3.Marker] ~= nil then sparseV3.Apply(true, prepared) end
    ApplySparseV2(true)
    profile[sparseV3.Marker] = nil
    profile[sparseV2Marker] = nil
    profile._msufDefaultsRevision = 17
    return true
end

function Schema.HasCurrentSparseProfile(profile)
    if not Plain(profile) then return false end
    local revision, mask, extension = profile._msufDefaultsRevision, profile[sparseV2Marker], profile[sparseV3.Marker]
    local IsSecret = MSUF.Util.IsSecret
    return not IsSecret(revision) and not IsSecret(mask) and not IsSecret(extension)
        and revision == sparseToken and type(mask) == "string" and (extension == nil or type(extension) == "string")
end

function Schema.IsValidSparseProfile(profile)
    if not Schema.HasCurrentSparseProfile(profile) or Schema.IsQuarantinedProfile(profile) then return false end
    InitializeSparse()
    local valid = ValidateSparseV2(profile, false)
    ReleaseSparseV2(false)
    return valid
end

-- Revision 18 belongs to 6.5. A 6.510 login may keep 7.0's state stamp and
-- sparse masks while replacing only the defaults revision.
local function IsLegacyProfileShape(profile)
    if not Plain(profile) then return false end
    local schema, state = profile._msufProfileSchema, profile._msufStateSchema
    local IsSecret = MSUF.Util.IsSecret
    if IsSecret(schema) or IsSecret(state) then return false end
    return schema == 600 and (state == nil or state == 700)
        and Plain(profile.general) and Plain(profile.bars) and Plain(profile.player) and Plain(profile.target)
end

function Schema.IsLegacyFullProfile(profile)
    if not IsLegacyProfileShape(profile) then return false end
    local marker, extension = profile[sparseV2Marker], profile[sparseV3.Marker]
    if MSUF.Util.IsSecret(marker) or MSUF.Util.IsSecret(extension) then return false end
    return marker == nil and extension == nil
end

local function RestoreRevision18(profile, marker, extension)
    if not IsLegacyProfileShape(profile) or MSUF.Util.IsSecret(marker) or MSUF.Util.IsSecret(extension) then return false end
    if marker == nil and extension == nil then
        profile._msufDefaultsRevision = 17
        return true
    end
    if type(marker) ~= "string" or (extension ~= nil and type(extension) ~= "string") then return false end
    InitializeSparse()
    local restored = RestoreSparseV2(profile, false, 18)
    ReleaseSparseV2(false)
    return restored
end

-- The second distinguishes ordinary full data from an undecodable envelope.
function Schema.RestorePersistence(profile, translating)
    if not Plain(profile) or MSUF.Util.IsSecret(profile._msufDefaultsRevision) then return false, "rejected" end
    if Schema.IsQuarantinedProfile(profile) then return false, "rejected" end
    local marker = profile[sparseV2Marker]
    local extension = profile[sparseV3.Marker]
    local revision = profile._msufDefaultsRevision
    if revision == 18 and RestoreRevision18(profile, marker, extension) then
        return true, "restored"
    end
    if MSUF.Util.IsSecret(marker) or MSUF.Util.IsSecret(extension) then return false, "rejected" end
    local stale = (marker ~= nil or extension ~= nil) and (revision == nil or (type(revision) == "number" and revision < sparseToken)
        or (revision ~= sparseToken and type(marker) ~= "string" and type(extension) ~= "string"))
    -- A newer revision with a non-stale sparse envelope fails decoding and belongs only to quarantine.
    if (stale or (marker == nil and extension == nil)) and not Schema.BackupNewerRevision(profile, translating) then return false, "rejected" end
    if stale then
        if revision == "MSUF_SPARSE_DEFAULTS_1" and not RestoreLegacyPersistence(profile) then return false, "rejected" end
        profile[sparseV2Marker], profile[sparseV3.Marker] = nil, nil
        return true, "restored"
    elseif marker ~= nil then
        InitializeSparse()
        local restored = RestoreSparseV2(profile, false)
        ReleaseSparseV2(false)
        return restored, restored and "restored" or "rejected"
    end
    if extension ~= nil then return false, "rejected" end
    if revision == sparseToken or revision == "MSUF_SPARSE_DEFAULTS_1" then
        local restored = RestoreLegacyPersistence(profile)
        return restored, restored and "restored" or "rejected"
    end
    return translating == true and profile._msufDefaultsRevision ~= revision, "not-sparse"
end

local function CaptureSparseV2()
    local fields, bytesById = sparseV2Fields, sparseV2Bytes
    local count, bytes = 0, 0
    for i = 1, sparseV2MaskSize do sparseV2Nibbles[i] = 0 end
    for i = 1, #sparseV2Owners do
        local spec, owner = sparseV2Owners[i], sparseV2Tables[i]
        for j = 1, #spec.fields do
            local slot, id = spec.offset + j, spec.fields[j]
            local field = fields[id]
            local value
            if owner then value = owner[field[1]] end
            if value == nil then sparseV2Before[slot] = sparseV2Absent else sparseV2Before[slot] = value end
            if not field.retain and value == field[2] then
                local index = math.floor((slot - 1) / 4) + 1
                sparseV2Nibbles[index] = sparseV2Nibbles[index] + sparseV2Bits[(slot - 1) % 4 + 1]
                count, bytes = count + 1, bytes + bytesById[id]
            end
        end
    end
    return count, bytes
end

local function SameSparseV2()
    for i = 1, #sparseV2Owners do
        local spec, owner = sparseV2Owners[i], sparseV2Tables[i]
        for j = 1, #spec.fields do
            local before, value = sparseV2Before[spec.offset + j]
            if before == sparseV2Absent then before = nil end
            if owner then value = owner[sparseV2Fields[spec.fields[j]][1]] end
            if type(value) ~= type(before) or value ~= before then return false end
        end
    end
    return true
end

local function PersistProfile(profile, refs, lists)
    if not Plain(profile) or profile._msufDefaultsRevision ~= 17 or profile[sparseV2Marker] ~= nil
        or profile[sparseV3.Marker] ~= nil or refs[profile] ~= 1 then return 0 end
    if not ResolveSparseV2Owners(profile, refs, lists) or not sparseV3.Resolve(profile, refs, lists) then
        ReleaseSparseV2(false)
        return 0
    end
    local legacyRemoved = CaptureSparseV2()
    local removed, bytes = sparseV3.Capture()
    -- A short/incomplete profile remains full when the fixed mask would cost more.
    if legacyRemoved == 0 or bytes <= sparseV2MaskSize + #sparseV2Marker + 32 + sparseV3.Overhead then
        ReleaseSparseV2(false)
        return 0
    end
    for i = 1, sparseV2MaskSize do sparseV2Pieces[i] = sparseV2Symbols[sparseV2Nibbles[i]] end
    local mask = table.concat(sparseV2Pieces)
    local extension = sparseV3.Mask()
    profile[sparseV2Marker], profile._msufDefaultsRevision = mask, sparseToken
    profile[sparseV3.Marker] = extension
    local elided = sparseV3.Apply(false) + ApplySparseV2(false)
    -- The real decoder's nil-only fill runs against the existing owner tables.
    -- Compare every known original field by type AND value, including nil/false/0.
    -- Only these fields and the two stamps can change; all other keys and table
    -- identities are untouched. Rollback returns the complete original profile.
    local restored = RestoreSparseV2(profile, true)
    if elided ~= removed or not restored or not SameSparseV2() or not sparseV3.Same() then
        ReleaseSparseV2(true)
        profile[sparseV2Marker], profile._msufDefaultsRevision = nil, 17
        profile[sparseV3.Marker] = nil
        return 0
    end
    local committed = sparseV3.Apply(false) + ApplySparseV2(false)
    if committed ~= removed then
        ReleaseSparseV2(true)
        profile[sparseV2Marker], profile._msufDefaultsRevision = nil, 17
        profile[sparseV3.Marker] = nil
        return 0
    end
    ReleaseSparseV2(false)
    profile[sparseV2Marker], profile._msufDefaultsRevision = mask, sparseToken
    profile[sparseV3.Marker] = extension
    return committed
end

function Schema.PreparePersistence(globalDB)
    if not Plain(globalDB) or not Plain(globalDB.profiles) then return nil end
    return globalDB.profiles
end

local sparseRefusalNotices = setmetatable({}, { __mode = "k" })

-- Only raw table edges matter for ownership. An unrelated runtime cache can
-- contain unsupported scalar values or metatables, without sharing a profile.
local function AccountTableReferences(store)
    local refs, pending = { [store] = 1 }, { store }
    local IsSecret = MSUF.Util.IsSecret
    local function Reference(value)
        if IsSecret(value) then return end
        local count = refs[value]
        refs[value] = (count or 0) + 1
        if not count then pending[#pending + 1] = value end
    end
    local index = 1
    while index <= #pending do
        for key, value in next, pending[index] do
            if type(key) == "table" then Reference(key) end
            if type(value) == "table" then Reference(value) end
        end
        index = index + 1
    end
    return refs
end

local function OwnsProfileTree(value, refs)
    if type(value) ~= "table" then return true end
    if refs[value] ~= 1 then return false end
    for _, child in pairs(value) do
        if not OwnsProfileTree(child, refs) then return false end
    end
    return true
end

local function EligibleInactiveProfile(profile)
    if not Plain(profile) or Schema.IsQuarantinedProfile(profile) then return false end
    local revision, mask, extension = profile._msufDefaultsRevision, profile[sparseV2Marker], profile[sparseV3.Marker]
    local IsSecret = MSUF.Util.IsSecret
    return not IsSecret(revision) and not IsSecret(mask) and not IsSecret(extension)
        and revision == 17 and mask == nil and extension == nil
end

local function CompactProfileTree(profile, refs)
    local safe = CountTables(profile, scratchRefs, scratchPath, 0, scratchLists) and OwnsProfileTree(profile, refs)
    ClearScratch()
    if not safe then return false end
    local copy = MSUF.Util.DeepCopy(profile)
    local compacted = CountTables(copy, scratchRefs, scratchPath, 0, scratchLists)
        and PersistProfile(copy, scratchRefs, scratchLists) > 0
    ClearScratch()
    if not compacted then return false end
    -- Keep the named root identity. Copy its compact children again since Lua
    -- 5.1 does not shrink the hash capacity of the tables pruned by the codec.
    local compact = MSUF.Util.DeepCopy(copy)
    for key in pairs(profile) do profile[key] = nil end
    for key, value in pairs(compact) do profile[key] = value end
    return true
end

function Schema.CompactInactiveProfiles(globalDB, names)
    local profiles = Schema.PreparePersistence(globalDB)
    if not profiles or not Plain(names) then return 0 end
    local compatibility = globalDB._compatSave
    local IsSecret = MSUF.Util.IsSecret
    if IsSecret(compatibility) or compatibility == "armed" or compatibility == "saved" then return 0 end
    local live = globalDB == MSUF_GlobalDB
    if live and MSUF.Util.InCombat() then return 0 end
    local candidates = {}
    for _, name in ipairs(names) do
        if not IsSecret(name) and type(name) == "string" then
            local profile = profiles[name]
            if EligibleInactiveProfile(profile) and (not live or (name ~= MSUF_ActiveProfile and profile ~= MSUF_DB)) then
                candidates[profile] = true
            end
        end
    end
    if not next(candidates) or (live and not Schema.HasRollbackBackup(globalDB, true)) then return 0 end

    -- A single private walk guards saved aliases without retaining an account-
    -- sized reference table in the shared codec scratch after a profile switch.
    local refs = AccountTableReferences(globalDB)
    if refs[profiles] ~= 1 then return 0 end
    InitializeSparse()
    local count = 0
    for profile in pairs(candidates) do
        if CompactProfileTree(profile, refs) then count = count + 1 end
    end
    return count
end

function Schema.CompactInactiveProfile(globalDB, name)
    return Schema.CompactInactiveProfiles(globalDB, { name }) > 0
end

function Schema.Persist(globalDB)
    local profiles = Schema.PreparePersistence(globalDB)
    if not profiles then return false end
    if globalDB._compatSave == "armed" or globalDB._compatSave == "saved" then
        local ok, count = Schema.PersistCompat(globalDB)
        if ok then globalDB._compatSave = "saved" end
        if not ok then MSUF.Chat("error", "The save for MSUF 6.5 failed because a profile could not be converted. Stay on this MSUF version.") end
        return ok, count
    end
    -- A failed safety snapshot leaves the live account full. Standalone codec
    -- callers have no account/login lifecycle and retain their pure contract.
    if globalDB == MSUF_GlobalDB and not Schema.HasRollbackBackup(globalDB, true) then
        if not sparseRefusalNotices[globalDB] then
            sparseRefusalNotices[globalDB] = true
            MSUF.Chat("warn", "MSUF could not make a safety copy of your profiles, so it saves them in full. They take more space; nothing else changes.")
        end
        return false
    end
    InitializeSparse()
    local count = 0
    if CountTables(globalDB, scratchRefs, scratchPath, 0, scratchLists) and scratchRefs[profiles] == 1 then
        for _, profile in pairs(profiles) do count = count + PersistProfile(profile, scratchRefs, scratchLists) end
    end
    ClearScratch()
    return true, count
end


Parts.AccountTableReferences = AccountTableReferences
Parts.sparseV2Bits = sparseV2Bits
Parts.sparseV2Marker = sparseV2Marker
Parts.sparseV2Symbols = sparseV2Symbols
