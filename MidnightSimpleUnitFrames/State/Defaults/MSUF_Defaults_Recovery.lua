-- Profile quarantine, immutable backup histories and account rollback recovery.
local _, MSUF = ...
local Parts = MSUF.DefaultsSchemaParts
local AccountTableReferences = Parts.AccountTableReferences
local ClearScratch = Parts.ClearScratch
local CountTables = Parts.CountTables
local Plain = Parts.Plain
local Schema = Parts.Schema
local entries = Parts.entries
local scratchLists = Parts.scratchLists
local scratchPath = Parts.scratchPath
local scratchRefs = Parts.scratchRefs
local sparseToken = Parts.sparseToken
local sparseV2Marker = Parts.sparseV2Marker
local sparseV3 = Parts.sparseV3
local shared = setmetatable({}, { __mode = "k" })
local recoveryLimit = 2 * 1024 * 1024
local IndexedHistory
-- Capture stored newer data at the shared decoder entry, before either the
-- profile translator or the defaults normalizer can change it. Private copies
-- have no stored owner and must not overwrite the account's original backup.
local function CopyNewerProfile(value, seen)
    if MSUF.Util.IsSecret(value) or type(value) ~= "table" then return value end
    if seen and seen[value] then return seen[value] end
    local copy = {}
    if seen then seen[value] = copy end
    for key, child in pairs(value) do
        copy[CopyNewerProfile(key, seen)] = CopyNewerProfile(child, seen)
    end
    return copy
end

do
    local rejected, working = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
    local function ScalarLiteral(value, kind)
        if kind == "string" then return string.format("%q", value) end
        if kind == "boolean" then return tostring(value) end
        if kind == "number" and value == value and value ~= math.huge and value ~= -math.huge then
            return string.format("%.17g", value)
        end
        return nil
    end
    local function Literal(value, path)
        if MSUF.Util.IsSecret(value) then return nil end
        local kind = type(value)
        if kind ~= "table" then return ScalarLiteral(value, kind) end
        if not Plain(value) or path[value] then return nil end
        path[value] = true
        local keys, parts = {}, {}
        for key in pairs(value) do
            if MSUF.Util.IsSecret(key) or (type(key) ~= "string" and type(key) ~= "number") then return nil end
            keys[#keys + 1] = key
        end
        table.sort(keys, function(a, b)
            if type(a) ~= type(b) then return type(a) < type(b) end
            return a < b
        end)
        for _, key in ipairs(keys) do
            local name, child = Literal(key, path), Literal(value[key], path)
            if not name or not child then return nil end
            parts[#parts + 1] = "[" .. name .. "]=" .. child
        end
        path[value] = nil
        return "{" .. table.concat(parts, ",") .. "}"
    end
    -- Length is independent of key order. Count every occurrence of a shared
    -- subtree, keeping only the current path to reject cycles.
    local function LiteralBytes(value, path, isKey)
        if MSUF.Util.IsSecret(value) then return nil end
        local kind = type(value)
        if isKey and kind ~= "string" and kind ~= "number" then return nil end
        if kind ~= "table" then
            if kind == "string" and not value:find('[%c"\\]') then return #value + 2 end
            local text = ScalarLiteral(value, kind)
            return text and #text
        end
        if not Plain(value) or path[value] then return nil end
        path[value] = true
        local bytes, comma = 2, 0 -- braces
        for key, child in pairs(value) do
            local name = LiteralBytes(key, path, true)
            if not name then return nil end
            local size = LiteralBytes(child, path)
            if not size then return nil end
            bytes = bytes + comma + 3 + name + size -- [key]=value
            comma = 1
        end
        path[value] = nil
        return bytes
    end
    -- Both trees have passed LiteralBytes. Lua equality and table lookup
    -- conflate signed zeros, but %.17g distinguishes them, even as keys.
    local function SameLiteral(a, b)
        if MSUF.Util.IsSecret(a) or MSUF.Util.IsSecret(b) then return false end
        if a == b then return a ~= 0 or string.format("%.17g", a) == string.format("%.17g", b) end
        if type(a) ~= "table" or type(b) ~= "table" then return false end
        local count, zeroKey = 0, nil
        for key, child in pairs(a) do
            if MSUF.Util.IsSecret(key) or not SameLiteral(child, b[key]) then return false end
            if key == 0 then zeroKey = key end
            count = count + 1
        end
        for key in pairs(b) do
            if MSUF.Util.IsSecret(key) or (key == 0 and not SameLiteral(zeroKey, key)) then return false end
            count = count - 1
        end
        return count == 0
    end
    local function ContentHash(text)
        local a, b = 5381, 0
        for i = 1, #text do
            local byte = text:byte(i)
            a = (a * 33 + byte) % 4294967296
            b = (b * 65599 + byte) % 4294967296
        end
        return string.format("%08x%08x", a, b)
    end
    local recoveryFields = { "_newerRevisionBackups", "_rejectedProfileBackups" }
    function IndexedHistory(bucket)
        if type(bucket.entries) ~= "table" or type(bucket.order) ~= "table" then return false end
        local indexed = {}
        for _, key in ipairs(bucket.order) do
            if indexed[key] or type(bucket.entries[key]) ~= "table" then return false end
            indexed[key] = true
        end
        for key in pairs(bucket.entries) do if not indexed[key] then return false end end
        return true
    end
    local function Ordinal(value)
        if MSUF.Util.IsSecret(value) or type(value) ~= "number" then return 0 end
        if value ~= value or value < 0 or value == math.huge then return 0 end
        return value
    end
    local function RememberLatestAlias(bucket, aliases)
        if not Plain(bucket.order) or not Plain(bucket.entries) then return end
        local key = bucket.order[#bucket.order]
        if MSUF.Util.IsSecret(key) or key == nil then return end
        local entry = bucket.entries[key]
        if not Plain(entry) then return end
        local data, latest = bucket.data, entry.data
        if not Plain(data) or not Plain(latest) or data == latest then return end
        local revision, latestRevision = bucket.revision, entry.revision
        if MSUF.Util.IsSecret(revision) or MSUF.Util.IsSecret(latestRevision) then return end
        local kind = type(revision)
        if (kind == "number" or kind == "string" or kind == "nil") and revision == latestRevision then
            aliases[bucket] = latest
        end
    end
    local function LegacyKey(field, name, archived)
        return (archived and "legacy-archive:" or "legacy:") .. field .. ":" .. tostring(name)
    end
    local function RecoveryRows(store, aliases)
        local rows = {}
        local function Add(owner, name, field, archived)
            if type(owner) ~= "table" then return end
            local bucket = owner[name]
            if bucket == nil then return end
            if type(bucket) ~= "table" or not IndexedHistory(bucket) then
                rows[#rows + 1] = { owner = owner, name = name, bucket = bucket, field = field, archived = archived,
                    legacy = true, key = LegacyKey(field, name, archived),
                    entry = { data = Plain(bucket) and bucket.data } }
                return
            end
            if aliases and Plain(bucket) then RememberLatestAlias(bucket, aliases) end
            for index, key in ipairs(bucket.order) do
                rows[#rows + 1] = { owner = owner, name = name, bucket = bucket, key = key,
                    entry = bucket.entries[key], field = field, archived = archived, index = index }
            end
        end
        for _, field in ipairs(recoveryFields) do
            if type(store[field]) == "table" then
                for name in pairs(store[field]) do Add(store[field], name, field) end
            else Add(store, field, field) end
        end
        local archive = store._profileRecoveryArchive
        if type(archive) == "table" then
            for field, saved in pairs(archive) do
                if type(saved) == "table" then
                    for id in pairs(saved) do Add(saved, id, tostring(field), true) end
                else Add(archive, field, tostring(field), true) end
            end
        else Add(store, "_profileRecoveryArchive", "archive", true) end
        table.sort(rows, function(a, b)
            local x, y = Ordinal(a.entry.sequence), Ordinal(b.entry.sequence)
            if x ~= y then return x < y end
            local ai = type(a.bucket) == "table" and Ordinal(a.bucket.identity) or 0
            local bi = type(b.bucket) == "table" and Ordinal(b.bucket.identity) or 0
            if ai ~= bi then return ai < bi end
            if a.bucket == b.bucket then return (a.index or 0) < (b.index or 0) end
            return a.field .. tostring(a.name) .. tostring(a.key) < b.field .. tostring(b.name) .. tostring(b.key)
        end)
        return rows
    end
    local function RecoveryBytes(store, aliases)
        local view = {}
        for _, field in ipairs(recoveryFields) do view[field] = store[field] end
        view._profileRecoveryArchive = store._profileRecoveryArchive
        local bytes = LiteralBytes(view, {})
        if bytes and aliases then
            -- SavedVariables separates the compatibility view and the latest
            -- entry. Relink only exact copies after validating the whole view.
            for bucket, latest in pairs(aliases) do
                if SameLiteral(bucket.data, latest) then bucket.data = latest end
            end
        end
        return bytes or math.huge
    end
    local function RemoveRecovery(row)
        local bucket = row.bucket
        if row.legacy then row.owner[row.name] = nil return end
        bucket.entries[row.key] = nil
        for i = #bucket.order, 1, -1 do
            if bucket.order[i] == row.key then table.remove(bucket.order, i) end
        end
        local latest = bucket.entries[bucket.order[#bucket.order]]
        if latest then bucket.revision, bucket.data = latest.revision, latest.data
        else row.owner[row.name] = nil end
    end
    local function BoundRecovery(store, relinkLatest)
        local aliases = relinkLatest and {} or nil
        local rows = RecoveryRows(store, aliases)
        local bytes = RecoveryBytes(store, aliases)
        for _, row in ipairs(rows) do
            if bytes <= recoveryLimit then break end
            RemoveRecovery(row)
            bytes = RecoveryBytes(store)
        end
        -- Empty archived identities must not accumulate after their last eviction.
        local removed
        local function RemoveEmpty(owner)
            for name, bucket in pairs(type(owner) == "table" and owner or {}) do
                if type(bucket) == "table" and type(bucket.entries) == "table" and next(bucket.entries) == nil then
                    owner[name], removed = nil, true
                end
            end
        end
        for _, field in ipairs(recoveryFields) do RemoveEmpty(store[field]) end
        local archive = store._profileRecoveryArchive
        if type(archive) == "table" then
            for field, owner in pairs(archive) do
                RemoveEmpty(owner)
                if type(owner) == "table" and next(owner) == nil then archive[field], removed = nil, true end
            end
            if next(archive) == nil then store._profileRecoveryArchive, removed = nil, true end
        end
        return removed and RecoveryBytes(store) or bytes
    end
    local function Insert(bucket, profile, revision, store)
        local literal = Literal(profile, {})
        if not literal or #literal * 2 + 1024 > recoveryLimit then return false end
        local hash = ContentHash(literal)
        local base = tostring(bucket.identity) .. ":" .. tostring(revision) .. ":" .. hash
        local key, collision = base, 0
        while bucket.entries[key] do
            if Literal(bucket.entries[key].data, {}) == literal then return false, key end
            collision = collision + 1
            key = base .. ":" .. collision
        end
        local entry = { revision = revision, hash = hash, data = CopyNewerProfile(profile, {}) }
        store._profileRecoverySequence = Ordinal(store._profileRecoverySequence) + 1
        entry.sequence = store._profileRecoverySequence
        bucket.entries[key] = entry
        bucket.order[#bucket.order + 1] = key
        if #bucket.order > 3 then bucket.entries[table.remove(bucket.order, 1)] = nil end
        -- Compatibility view of the latest snapshot; immutable entries own the data.
        bucket.revision, bucket.data = entry.revision, entry.data
        return true, key
    end
    local function Identity(store, name)
        local ids = store._profileRecoveryIDs
        if type(ids) ~= "table" then
            ids = {}
            store._profileRecoveryIDs = ids
        end
        if ids[name] == nil then
            store._profileRecoveryIdentity = (tonumber(store._profileRecoveryIdentity) or 0) + 1
            ids[name] = store._profileRecoveryIdentity
        end
        return ids[name]
    end
    local function RecoveryBucket(store, field, name)
        local backups = store[field]
        if type(backups) ~= "table" then
            backups = {}
            store[field] = backups
        end
        local bucket = backups[name]
        if type(bucket) ~= "table" or type(bucket.entries) ~= "table" or type(bucket.order) ~= "table" or bucket.identity == nil then
            local legacy = bucket
            bucket = { identity = Identity(store, name), entries = {}, order = {} }
            -- Keep the original when the indexed compatibility copy would exceed the budget.
            if Plain(legacy) and Plain(legacy.data) and not Insert(bucket, legacy.data, legacy.revision, store) then return nil end
            backups[name] = bucket
        end
        return bucket
    end
    local function Save(store, field, name, profile)
        local bucket = RecoveryBucket(store, field, name)
        if not bucket then return false, false end
        local saved, key = Insert(bucket, profile, profile._msufDefaultsRevision, store)
        -- Only a stored entry adds bytes to the account budget.
        if saved then BoundRecovery(store) elseif next(bucket.entries) == nil then store[field][name] = nil end
        return saved, store[field][name] == bucket and IndexedHistory(bucket) and key ~= nil and bucket.entries[key] ~= nil
    end
    local refusedNotices = setmetatable({}, { __mode = "k" })
    local function SaveNamed(store, field, name, profile, notice)
        local saved, retained = Save(store, field, name, profile)
        if notice and retained and saved then
            MSUF.Chat("warn", "Profile '%s' was saved by a newer MSUF version. A backup of it as it was has been kept.", name)
        elseif notice and not retained and not refusedNotices[profile] then
            refusedNotices[profile] = true
            MSUF.Chat("warn", "Profile '%s' could not be backed up, so changes you make to it in this session will not be saved. "
                .. "The saved profile stays as it was.", name)
        end
        return retained
    end
    local function SaveOwned(profile, field, notice)
        local store = MSUF_GlobalDB
        if type(store) ~= "table" then return true end
        local found, retained = false, true
        if type(store.profiles) == "table" then
            for name, stored in pairs(store.profiles) do
                if stored == profile then
                    if not SaveNamed(store, field, name, profile, notice) then retained = false end
                    found = true
                end
            end
        end
        if found then return retained end
        -- Startup may normalize a copy before adding its selected saved source.
        local legacy = MSUF.FirstLoad6.GetLegacyProfileDB()
        local charKey = MSUF.Require("MSUF_GetCharKey", "State/Defaults/MSUF_Defaults_Schema.lua")()
        local legacyKey = MSUF.GetLegacyCharacterProfileKey(store.char, charKey)
        local name, source = MSUF.ResolveStartupProfile(store, legacy, charKey, legacyKey)
        if not Plain(source) or MSUF.Util.IsSecret(source._msufDefaultsRevision) then return true end
        if field == "_rejectedProfileBackups" and Literal(source, {}) ~= Literal(profile, {}) then return true end
        local revision = tonumber(source._msufDefaultsRevision)
        if field == "_newerRevisionBackups" and (not revision or revision <= 17 or revision == sparseToken) then return true end
        return SaveNamed(store, field, name, source, notice)
    end
    function Schema.BackupNewerRevision(profile, translating)
        local revision = tonumber(profile._msufDefaultsRevision)
        if revision and revision > 17 and revision ~= sparseToken then
            if not SaveOwned(profile, "_newerRevisionBackups", true) then return false end
            -- A second defaults pass must not archive the translator's intermediate result. One revision below the
            -- current one still gets the full repair, but not the one-time steps for old profiles.
            if translating then profile._msufDefaultsRevision = 16 end
        end
        return true
    end
    function Schema.IsQuarantinedProfile(profile)
        if MSUF.Util.IsSecret(profile) then return false end
        return rejected[profile] ~= nil or working[profile] == true
    end
    function Schema.ReleaseQuarantinedProfile(profile)
        rejected[profile], working[profile] = nil, nil
    end
    local function FillWorking(copy, defaults)
        for key, value in pairs(defaults) do
            local current = copy[key]
            if MSUF.Util.IsSecret(current) then
                copy[key] = nil
                current = nil
            end
            if type(value) == "table" then
                if not Plain(current) then copy[key] = {} end
                FillWorking(copy[key], value)
            elseif current == nil then copy[key] = value end
        end
    end
    function Schema.QuarantineProfile(profile)
        if not Plain(profile) then return Schema.BuildRecoveryDefaults() end
        if working[profile] then return profile end
        if rejected[profile] then return rejected[profile] end
        local revision = not MSUF.Util.IsSecret(profile._msufDefaultsRevision) and tonumber(profile._msufDefaultsRevision)
        SaveOwned(profile, "_rejectedProfileBackups", revision and revision > 17 and revision ~= sparseToken)
        local copy = CopyNewerProfile(profile, {})
        local defaults = Schema.BuildRecoveryDefaults()
        FillWorking(copy, defaults)
        copy[sparseV2Marker], copy[sparseV3.Marker] = nil, nil
        copy._msufDefaultsRevision = defaults._msufDefaultsRevision
        rejected[profile], working[copy] = copy, true
        return copy
    end
    local function Archive(store, field, name)
        local backups = store[field]
        local bucket = type(backups) == "table" and backups[name]
        if type(bucket) ~= "table" then return end
        local indexed = RecoveryBucket(store, field, name)
        local identity = indexed and indexed.identity or Identity(store, name)
        local archive = store._profileRecoveryArchive
        if type(archive) ~= "table" then
            archive = {}
            store._profileRecoveryArchive = archive
        end
        if type(archive[field]) ~= "table" then archive[field] = {} end
        archive[field][identity] = indexed or bucket
        backups[name] = nil
    end
    function Schema.RenameProfileRecovery(source, target)
        local store = MSUF_GlobalDB
        if type(store) ~= "table" then return end
        for _, field in ipairs({ "_newerRevisionBackups", "_rejectedProfileBackups" }) do
            local backups = store[field]
            if type(backups) == "table" then
                if target then
                    Archive(store, field, target)
                    backups[target], backups[source] = backups[source], nil
                else Archive(store, field, source) end
            end
        end
        local ids = store._profileRecoveryIDs
        if type(ids) == "table" then
            if target then ids[target] = ids[source] end
            ids[source] = nil
        end
    end
    local function ListRecovery(publish)
        local store = MSUF_GlobalDB
        if type(store) ~= "table" then return {}, 2, recoveryLimit end
        local rows = RecoveryRows(store)
        local archive = store._profileRecoveryArchive
        if publish then shared[store] = false end -- named buckets may later move into the archive
        if publish and Plain(archive) then
            -- Public rows expose owner, bucket and entry. Keep each root and
            -- its compatibility alias intact, detaching private children first.
            if shared[archive] then
                for _, row in ipairs(rows) do
                    local data = row.entry.data
                    if row.archived and Plain(data) and shared[data] then
                        local seen = { [data] = data }
                        for key, child in pairs(data) do
                            if not MSUF.Util.IsSecret(key) and Plain(child) then data[key] = CopyNewerProfile(child, seen) end
                        end
                        shared[data] = nil
                    end
                end
            end
            shared[archive] = false -- a caller may still hold these tables
        end
        return rows, RecoveryBytes(store), recoveryLimit
    end
    function Schema.ListProfileRecovery()
        return ListRecovery(true)
    end
    function Schema.ExportProfileRecovery(key)
        local rows = ListRecovery()
        for _, row in ipairs(rows) do
            if row.key == key then
                local text = Plain(row.entry.data) and Literal(row.entry.data, {})
                if text then return "return " .. text end
                return nil
            end
        end
    end
    function Schema.PurgeProfileRecovery(key)
        local rows, count = ListRecovery(), 0
        for _, row in ipairs(rows) do
            if key == "all" or row.key == key then RemoveRecovery(row) count = count + 1 end
        end
        if type(MSUF_GlobalDB) == "table" then BoundRecovery(MSUF_GlobalDB) end
        return count
    end
    function Schema.RegisterRecoveryCommands()
        local commands = MSUF.SlashCommands
        if commands.Get("recovery") then return end
        -- "/" and not "|" between the choices: help prints the usage inside a colour block.
        local usage = "/msuf recovery list / export <key> / purge <key or all> [confirm]"
        commands.Register({ name = "recovery", group = "profiles", dev = true, usage = usage,
            help = "List, export or delete the profile backups MSUF keeps for recovery.",
            run = function(rest)
                local action, key = (rest or ""):match("^(%S+)%s*(.-)%s*$")
                if action == "list" then
                    local rows, bytes, limit = ListRecovery()
                    MSUF.Chat("info", "Profile backups: %d of %d bytes used.", bytes, limit)
                    for _, row in ipairs(rows) do
                        print(string.format("%s %s %s", row.field, tostring(row.name), tostring(row.key or "legacy")))
                    end
                elseif action == "export" and key ~= "" then
                    local text = Schema.ExportProfileRecovery(key)
                    if not text or MSUF.Util.InCombat() then return false end
                    if not MSUF.Require("MSUF_EnsureOptionsLoaded", "State/Defaults/MSUF_Defaults_Recovery.lua")("recovery") then return false end
                    MSUF.Require("MSUF_ShowCopyLink", "State/Defaults/MSUF_Defaults_Recovery.lua")("Profiles", text)
                elseif action == "purge" and key ~= "" then
                    local target = key:match("^(.-)%s+confirm$")
                    if target and commands.TakeArmed("recovery") == target then
                        MSUF.Chat("info", "Profile backups deleted: %d.", Schema.PurgeProfileRecovery(target))
                    else
                        target = target or key
                        commands.AskConfirm("recovery", target, "/msuf recovery purge " .. target .. " confirm", target == "all"
                            and "This deletes every profile backup for good." or "This deletes the profile backup '%s' for good.", target)
                    end
                else MSUF.Chat("warn", "Usage: %s", usage) end
            end,
        })
    end
    function Schema.BoundProfileRecovery(store)
        return BoundRecovery(store, true)
    end
    -- Restore is explicit and does not bind or normalize the recovered bytes.
    function Schema.RestoreProfileBackup(name, key, kind)
        local store = MSUF_GlobalDB
        if type(store) ~= "table" or type(store.profiles) ~= "table" then return nil, "no profile store" end
        local field = kind == "rejected" and "_rejectedProfileBackups" or "_newerRevisionBackups"
        local backups = store[field]
        local bucket = type(backups) == "table" and backups[name]
        local function Find(saved, id, named)
            if not Plain(saved) then return end
            if IndexedHistory(saved) then
                if key ~= nil then return saved.entries[key] end
                if named then return saved.entries[saved.order[#saved.order]] end
                return
            end
            if (named and key == nil) or key == LegacyKey(field, id, not named) then return saved end
        end
        local entry = Find(bucket, name, true)
        if type(entry) ~= "table" then
            local archive = store._profileRecoveryArchive
            archive = type(archive) == "table" and archive[field]
            for id, saved in pairs(type(archive) == "table" and archive or {}) do
                entry = Find(saved, id, false)
                if entry then break end
            end
        end
        if not Plain(entry) or not Plain(entry.data) or not Literal(entry.data, {}) then return nil, "unknown profile backup" end
        local copy = CopyNewerProfile(entry.data, {})
        store.profiles[name] = copy
        if MSUF.ProfileSync then MSUF.ProfileSync.ForgetMember(name) end
        return copy
    end
end

-- The first return retains the historical changed/restored boolean contract.
-- Cold account recovery. One immutable snapshot, outside the compacted pool;
-- never a per-profile history or a copy on each logout.
do
    local blockedStore
    local sparseValidation = setmetatable({}, { __mode = "k" })
    local snapshotLimit = 8 * 1024 * 1024

    local function SnapshotCost(value, remaining)
        local kind = type(value)
        if kind == "string" then return #value * 4 + 2 end
        if kind ~= "table" then return 32 end
        local cost = 2
        for key, child in pairs(value) do
            cost = cost + SnapshotCost(key, remaining - cost) + 4
            if cost > remaining then return cost end
            cost = cost + SnapshotCost(child, remaining - cost)
            if cost > remaining then return cost end
        end
        return cost
    end

    local function Safe(value)
        local safe = CountTables(value, scratchRefs, scratchPath, 0, scratchLists)
        ClearScratch()
        return safe
    end

    local function CopySafe(value, bounded)
        if not Safe(value) then return nil end
        local cost = bounded and SnapshotCost(value, snapshotLimit)
        if cost and cost > snapshotLimit then return nil end
        return CopyNewerProfile(value, {}), cost
    end

    local function IsFull(profile)
        return Plain(profile) and Safe(profile) and profile._msufDefaultsRevision == 17
            and profile[sparseV2Marker] == nil and profile[sparseV3.Marker] == nil
            and Schema.IsCurrentProfile(profile)
    end

    local function ValidSnapshotUnit(owner)
        return Plain(owner) and type(owner.width) == "number" and owner.width > 0
            and type(owner.height) == "number" and owner.height > 0
    end

    local function ValidSnapshotProfile(profile)
        if not Plain(profile) or not Plain(profile.general) or type(profile.general.fontKey) ~= "string"
            or profile.general.fontKey == "" or not ValidSnapshotUnit(profile.player)
            or not ValidSnapshotUnit(profile.target) then return false end
        if profile[sparseV2Marker] ~= nil or profile[sparseV3.Marker] ~= nil
            or profile._msufDefaultsRevision == sparseToken or profile._msufDefaultsRevision == "MSUF_SPARSE_DEFAULTS_1" then return false end
        for key in pairs(Schema.Values.UnitFrames) do
            local owner = profile[key]
            if MSUF.Util.IsSecret(owner) or (owner ~= nil and not Plain(owner)) then return false end
        end
        return not MSUF.Util.IsSecret(profile.bars) and (profile.bars == nil or Plain(profile.bars))
    end

    local function ValidSnapshot(backup, knownCost)
        if not Plain(backup) or (not knownCost and not Safe(backup)) then return false end
        local cost = knownCost or SnapshotCost(backup, snapshotLimit)
        if cost > snapshotLimit then return false end
        if backup.version ~= 1 or not Plain(backup.profiles) or next(backup.profiles) == nil or not Plain(backup.char)
            or (backup.source ~= "full" and backup.source ~= "reconstructed") then return false end
        for name, profile in pairs(backup.profiles) do
            if type(name) ~= "string" or name == "" or not ValidSnapshotProfile(profile) then return false end
        end
        for name, binding in pairs(backup.char) do
            if type(name) ~= "string" or name == "" or not Plain(binding)
                or (binding.activeProfile ~= nil and type(binding.activeProfile) ~= "string") then return false end
        end
        return backup.legacy == nil or ValidSnapshotProfile(backup.legacy), cost
    end

    -- The payload is immutable. Persist only scalar validation facts; never
    -- serialize table identities or scan the profile tree on ordinary reload.
    local function StampKey(backup, stamp)
        return table.concat({ "1", stamp.bytes, stamp.profile, backup.source, tostring(backup.legacy ~= nil) }, ":")
    end

    local function Readable(...)
        for i = 1, select("#", ...) do
            if MSUF.Util.IsSecret(select(i, ...)) then return false end
        end
        return true
    end

    local function HasStamp(backup)
        if not Plain(backup) then return false end
        local stamp = backup.validation
        if not Plain(stamp) then return false end
        if not Readable(stamp.generator, stamp.bytes, stamp.profile, stamp.key, backup.version, backup.source, backup.legacy) then return false end
        if stamp.generator ~= 1 or type(stamp.bytes) ~= "number" or stamp.bytes ~= stamp.bytes
            or stamp.bytes <= 0 or stamp.bytes > snapshotLimit or type(stamp.profile) ~= "string"
            or stamp.profile == "" or type(stamp.key) ~= "string" or backup.version ~= 1
            or (backup.source ~= "full" and backup.source ~= "reconstructed")
            or not Plain(backup.profiles) or not Plain(backup.char) then return false end
        local profile = backup.profiles[stamp.profile]
        if not Plain(profile) or not Plain(profile.general) or not Plain(profile.player) or not Plain(profile.target) then return false end
        if not Readable(profile.general.fontKey, profile.player.width, profile.player.height,
            profile.target.width, profile.target.height, profile._msufDefaultsRevision,
            profile[sparseV2Marker], profile[sparseV3.Marker]) then return false end
        return ValidSnapshotProfile(profile) and stamp.key == StampKey(backup, stamp)
    end

    local function ValidateAndStamp(backup, knownCost)
        local valid, cost = ValidSnapshot(backup, knownCost)
        if not valid then return false end
        if not HasStamp(backup) then
            local stamp = { generator = 1, bytes = cost, profile = next(backup.profiles) }
            stamp.key = StampKey(backup, stamp)
            local overhead = SnapshotCost("validation", snapshotLimit) + 4 + SnapshotCost(stamp, snapshotLimit)
            if cost + overhead > snapshotLimit then return false end
            backup.validation = stamp
        end
        return true
    end

    function Schema.HasRollbackBackup(store, beforeSparse)
        if not Plain(store) then return false end
        local backup = store._pre70ProfileBackup
        if beforeSparse then
            -- Disk stamps keep login cheap; only this session's full content
            -- preflight can authorize removing defaults at logout or reload.
            if not Plain(backup) then return false end
            local valid = sparseValidation[backup]
            if valid == nil then
                valid = ValidateAndStamp(backup)
                sparseValidation[backup] = valid
            end
            return valid
        end
        return HasStamp(backup) or ValidateAndStamp(backup)
    end

    function Schema.CaptureRollbackBackup(store, legacy)
        if not Plain(store) then return false end
        if store._pre70ProfileBackup ~= nil then return Schema.HasRollbackBackup(store) end
        if store == blockedStore then return false end
        local profiles = store.profiles
        if not Plain(profiles) or next(profiles) == nil then
            if not Plain(legacy) then return false end
            profiles = { Default = legacy }
        end
        local snapshot, cost = CopySafe({ profiles = profiles, char = Plain(store.char) and store.char or {}, legacy = legacy }, true)
        if not snapshot then
            blockedStore = store
            return false
        end
        local source = "full"
        for _, profile in pairs(snapshot.profiles) do
            if not Plain(profile) then blockedStore = store return false end
            if profile[sparseV2Marker] ~= nil or profile[sparseV3.Marker] ~= nil
                or profile._msufDefaultsRevision == sparseToken or profile._msufDefaultsRevision == "MSUF_SPARSE_DEFAULTS_1" then
                local _, status = Schema.RestorePersistence(profile)
                if status == "rejected" then blockedStore = store return false end
                source = "reconstructed"
            end
        end
        if Plain(snapshot.legacy) and (snapshot.legacy[sparseV2Marker] ~= nil or snapshot.legacy[sparseV3.Marker] ~= nil
            or snapshot.legacy._msufDefaultsRevision == sparseToken
            or snapshot.legacy._msufDefaultsRevision == "MSUF_SPARSE_DEFAULTS_1") then
            local _, status = Schema.RestorePersistence(snapshot.legacy)
            if status == "rejected" then blockedStore = store return false end
            source = "reconstructed"
        end
        snapshot.version, snapshot.source = 1, source
        -- CopySafe already checked the full source tree. Only reconstruction
        -- changes its payload; avoid a second full walk for a fresh full copy.
        if source == "reconstructed" then cost = nil
        else cost = cost + SnapshotCost("version", snapshotLimit) + 36
            + SnapshotCost("source", snapshotLimit) + 4 + SnapshotCost(source, snapshotLimit) end
        if not ValidateAndStamp(snapshot, cost) then blockedStore = store return false end
        store._pre70ProfileBackup = snapshot
        return true
    end

    -- Compare similarly sized originals once, keeping the roots independent.
    -- Field counts only select candidates. ShareTable proves exact equality.
    local function ShareProfiles(roots, sizes)
        table.sort(roots, function(a, b) return sizes[a] > sizes[b] end)
        local budget = { remaining = 131072 }
        for i = 2, #roots do
            if budget.remaining == 0 then break end
            MSUF.ProfileWorkbench.ShareTable(roots[i], roots[i - 1], 0, budget)
        end
    end

    -- The account reference map excludes cycles and original aliases at
    -- every edge. Archive data passed LiteralBytes; for rollback (plan),
    -- check the full scalar domain and SnapshotCost in this same walk.
    local function PrivateFields(value, refs, depth, plan, inProfile)
        if depth > 68 or not Plain(value) or refs[value] ~= 1 then return nil end
        local fields, isSecret = 0, MSUF.Util.IsSecret
        if plan then
            plan.bytes = plan.bytes + 2
            inProfile = inProfile or plan.sizes[value]
        end
        for key, child in pairs(value) do
            local kind = type(child)
            if plan then
                if isSecret(key) or isSecret(child) then return nil end
                if type(key) ~= "string" and type(key) ~= "number" then return nil end
                if kind == "number" then
                    if child ~= child or child == math.huge or child == -math.huge then return nil end
                elseif kind ~= "string" and kind ~= "boolean" and kind ~= "table" then return nil end
                plan.bytes = plan.bytes + SnapshotCost(key) + 4
                if kind ~= "table" then plan.bytes = plan.bytes + SnapshotCost(child) end
                if plan.bytes > snapshotLimit then return nil end
            end
            fields = fields + 1
            if kind == "table" then
                local size = PrivateFields(child, refs, depth + 1, plan, inProfile)
                if not size then return nil end
                fields = fields + size
                if inProfile and size >= 128 and #plan.groups < 512 then
                    local sample = plan.samples[size]
                    if sample then
                        plan.groups[#plan.groups + 1] = child
                        plan.groups[#plan.groups + 1] = sample
                    else plan.samples[size] = child end
                end
            end
        end
        if plan and plan.sizes[value] then plan.sizes[value] = fields end
        return fields
    end

    local function ShareRollback(backup, refs)
        local roots, plan = {}, { bytes = 0, sizes = {}, samples = {}, groups = {} }
        if Plain(backup.legacy) then roots[1] = backup.legacy end
        for _, profile in pairs(backup.profiles) do
            if #roots == 16 then break end
            if not Plain(profile) then return end
            roots[#roots + 1] = profile
        end
        for _, profile in ipairs(roots) do plan.sizes[profile] = 0 end
        if not PrivateFields(backup, refs, 0, plan) or not ValidSnapshot(backup, plan.bytes) then return end
        -- Mark before the first write. Even an interrupted pass must expand
        -- every occurrence on restore, including children of one profile.
        shared[backup] = true
        local budget = { remaining = 131072 }
        for i = 1, #plan.groups, 2 do
            if budget.remaining == 0 then break end
            MSUF.ProfileWorkbench.ShareTable(plan.groups[i], plan.groups[i + 1], 0, budget)
        end
        ShareProfiles(roots, plan.sizes)
    end

    local function ShareArchive(archive, refs)
        if refs[archive] ~= 1 then return end
        local roots, sizes = {}, {}
        for _, owner in pairs(archive) do
            if Plain(owner) and refs[owner] == 1 then
                for _, bucket in pairs(owner) do
                    if #roots == 16 then break end
                    if Plain(bucket) and refs[bucket] == 1 and Plain(bucket.entries) and refs[bucket.entries] == 1
                        and Plain(bucket.order) and IndexedHistory(bucket) then
                        for _, key in ipairs(bucket.order) do
                            if #roots == 16 or MSUF.Util.IsSecret(key) then break end
                            local entry = bucket.entries[key]
                            if Plain(entry) and refs[entry] == 1 and Plain(entry.data) then
                                local data = entry.data
                                -- The latest view is the sole allowed extra reference.
                                if Plain(bucket.data) and bucket.data == data and refs[data] == 2 then refs[data] = 1 end
                                local size = PrivateFields(data, refs, 0)
                                if size then
                                    roots[#roots + 1] = data
                                    sizes[data] = size
                                end
                            end
                        end
                    end
                end
            end
        end
        if #roots < 2 then return end
        shared[archive] = true
        for _, data in ipairs(roots) do shared[data] = true end
        ShareProfiles(roots, sizes)
    end

    local function QueueBackupCompaction(store, legacy, backup, bytes)
        local lifecycle = MSUF.Lifecycle
        if not lifecycle or lifecycle.Phase ~= "settle" or not MSUF.ProfileWorkbench or not MSUF.ProfileWorkbench.ShareTable then return end
        local archive = store._profileRecoveryArchive
        local largeArchive = bytes >= recoveryLimit / 4 and bytes <= recoveryLimit and Plain(archive) and shared[archive] == nil
        local stamp = Plain(backup) and backup.validation
        local size = Plain(stamp) and stamp.bytes
        local largeBackup = not MSUF.Util.IsSecret(size) and type(size) == "number" and size >= snapshotLimit / 2 and not shared[backup]
        if not largeBackup and not largeArchive then return end
        -- Lifecycle takes this once, before migration. Only run after binding
        -- and include the legacy per-character root in the ownership check.
        lifecycle.CompactSavedBackups = function()
            local current = MSUF_GlobalDB
            if not Plain(current) or store ~= current then return end
            local original, saved = current._pre70ProfileBackup, current._profileRecoveryArchive
            local refs = AccountTableReferences({ store, legacy })
            if largeBackup and Plain(original) and backup == original and HasStamp(backup) then ShareRollback(backup, refs) end
            if largeArchive and shared[store] == nil and Plain(saved) and archive == saved then ShareArchive(archive, refs) end
        end
    end

    -- Inspect the on-disk envelope before login has decoded or migrated it.
    function Schema.BeginRollbackSession(store, legacy)
        if not Plain(store) then return end
        store._pre70SparseValidated = nil
        Schema.RegisterRecoveryCommands()
        local backup = store._pre70ProfileBackup
        local bytes = Schema.BoundProfileRecovery(store)
        if store._compatSave == "saved" then
            local full = Plain(store.profiles) and next(store.profiles) ~= nil
            if full then
                for _, profile in pairs(store.profiles) do
                    if not IsFull(profile) then full = false break end
                end
            end
            if full then store._compatSave = nil else store._compatSave = "armed" end
        end
        Schema.CaptureRollbackBackup(store, legacy)
        QueueBackupCompaction(store, legacy, backup, bytes)
    end

    function Schema.RestoreRollbackBackup(store)
        if not Plain(store) or not ValidateAndStamp(store._pre70ProfileBackup) then return false end
        local backup = store._pre70ProfileBackup
        local restored
        if shared[backup] then
            -- ValidateAndStamp proved this is a bounded acyclic graph. The
            -- original was a tree, so each path needs its own writable copy.
            restored = CopyNewerProfile(backup)
        else
            restored = CopySafe(backup, true)
        end
        if not restored then return false end
        store.profiles, store.char = restored.profiles, restored.char
        store._compatSave = "armed"
        return true, restored.legacy
    end

    function Schema.PersistCompat(store)
        local profiles = Schema.PreparePersistence(store)
        if not profiles then return false end
        for _, profile in pairs(profiles) do
            if not IsFull(profile) then
                -- Preflight detached data: an unknown envelope must never be
                -- stamped as revision 17 or silently presented as downgrade safe.
                local candidate = CopySafe(profile)
                if not Plain(candidate) then return false end
                local _, status = Schema.RestorePersistence(candidate)
                if status == "rejected" or (tonumber(candidate._msufDefaultsRevision) or 0) > 17 then return false end
                MSUF.Require("MSUF_NormalizeProfileDefaults", "State/Defaults/MSUF_Defaults_Schema.lua")(candidate, false, true)
                if not IsFull(candidate) then return false end
            end
        end
        for _, profile in pairs(profiles) do
            if not IsFull(profile) then
                Schema.RestorePersistence(profile)
                MSUF.Require("MSUF_NormalizeProfileDefaults", "State/Defaults/MSUF_Defaults_Schema.lua")(profile, false, true)
            end
        end
        return true, 0
    end

    function Schema.SetCompatSave(store, enabled)
        if not Plain(store) then return false end
        store._compatSave = enabled and "armed" or nil
        return true
    end
end



-- Complete forward bindings once; gameplay closures keep direct local calls.
Parts.Bind2()
MSUF.DefaultsSchemaParts = nil
