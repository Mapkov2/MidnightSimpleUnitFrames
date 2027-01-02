-- Recovery is bounded across live and deleted identities, with explicit management.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local w = C.NewWorld(root, flavor, "Tester-Realm")
C.Login(w, {})
local schema, store = w.core.DefaultsSchema, w.env.MSUF_GlobalDB
assert(type(schema.ListProfileRecovery) == "function", "account recovery budget/management missing")

-- Listing damaged history must never turn export into an error or restore into a deletion.
do
    local entry = {}
    local original = store.profiles.Default
    store._newerRevisionBackups = { Default = { identity = 1, order = { "damaged" }, entries = { damaged = entry } } }
    for _, data in ipairs({ false, "invalid", { invalid = math.huge } }) do
        entry.data = data or nil
        assert(not schema.ExportProfileRecovery("damaged"), "export accepted a damaged snapshot")
        assert(not schema.RestoreProfileBackup("Default", "damaged") and store.profiles.Default == original,
            "restore changed the destination of a damaged snapshot")
    end
    assert(schema.PurgeProfileRecovery("damaged") == 1)
    for _, legacy in ipairs({ { revision = 18 }, { revision = 19, data = false }, { revision = 20, data = "invalid" } }) do
        store._newerRevisionBackups = { Default = legacy }
        local key = schema.ListProfileRecovery()[1].key
        assert(not schema.ExportProfileRecovery(key), "export returned the legacy wrapper instead of missing data")
        assert(not schema.RestoreProfileBackup("Default", key) and store.profiles.Default == original)
        assert(schema.PurgeProfileRecovery(key) == 1)
    end
end

-- SavedVariables serializes a shared recovery payload separately at each path.
local function ReloadedBucket(key, identity)
    local data = { list = { false, 0, "" }, keyed = { [0] = "zero", [12345] = { enabled = false } } }
    local bucket = { identity = identity, order = { key }, revision = 20, data = data,
        entries = { [key] = { sequence = identity, revision = 20, data = data } } }
    return assert(loadstring("return " .. H.Literal(bucket)))()
end
local function Latest(bucket)
    return bucket.entries[bucket.order[#bucket.order]].data
end
do
    local account = { _newerRevisionBackups = {} }
    local backups = account._newerRevisionBackups
    local same, signed, keyed, extra = ReloadedBucket("same", 1), ReloadedBucket("signed", 2),
        ReloadedBucket("keyed", 3), ReloadedBucket("extra", 4)
    backups.same, backups.signed, backups.keyed, backups.extra = same, signed, keyed, extra
    local shared = { ['"\n\\\0001'] = "a\000b\r\n\"\\", [-2.5] = 1 / 3, empty = {} }
    for byte = 0, 255 do shared[byte + 1] = string.char(byte) end
    same.data.a, same.data.b = shared, shared
    Latest(same).a, Latest(same).b = shared, assert(loadstring("return " .. H.Literal(shared)))()
    local negativeZero = -1 / math.huge
    signed.data.zero, Latest(signed).zero = negativeZero, 0
    keyed.data.map, Latest(keyed).map = { [negativeZero] = true }, { [0] = true }
    Latest(extra).more = false
    local expected = H.Literal(account)
    assert(schema.BoundProfileRecovery(account) == #expected and H.Literal(account) == expected, "literal byte count drift")
    assert(same.data == Latest(same), "equal shared subtrees were not relinked")
    assert(signed.data ~= Latest(signed) and keyed.data ~= Latest(keyed), "signed zero lost in a value or key")
    assert(extra.data ~= Latest(extra), "alias comparison missed an extra field")
end
do
    local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
    local oldIsSecret = w.core.Util.IsSecret
    w.core.Util.IsSecret = Secrets.IsSecret
    local stop = Secrets.Watch({ root .. "/MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_Recovery.lua" }, { strict = true })
    local cycle = {}
    cycle.self = cycle
    for _, bad in ipairs({ cycle, setmetatable({}, {}), { value = math.huge }, { value = 0 / 0 }, { [false] = 1 },
        { value = Secrets.New("number") }, { [Secrets.New("string")] = true } }) do
        local account = { _newerRevisionBackups = { bad = { data = bad } } }
        assert(schema.BoundProfileRecovery(account) == #H.Literal({ _newerRevisionBackups = {} }) and not account._newerRevisionBackups.bad,
            "invalid recovery data was accepted")
    end
    local violations = stop()
    w.core.Util.IsSecret = oldIsSecret
    assert(#violations == 0, table.concat(violations, "\n"))
end
local named = ReloadedBucket("named", 1)
local archived = ReloadedBucket("archived", 2)
local differing = ReloadedBucket("different", 3)
differing.data.list[2] = false
local otherRevision = ReloadedBucket("other-revision", 4)
otherRevision.revision = 19
store._newerRevisionBackups = { Named = named, Different = differing }
store._profileRecoveryArchive = { _rejectedProfileBackups = { [2] = archived, [4] = otherRevision } }
local beforeRows, beforeBytes = schema.ListProfileRecovery()
local beforeDisk = H.Literal(store._profileRecoveryArchive)
local beforeNamed = H.Literal(store._newerRevisionBackups)
local beforeExport = assert(schema.ExportProfileRecovery("archived"))
assert(named.data ~= Latest(named) and archived.data ~= Latest(archived), "fixture already shares a payload")
schema.BeginRollbackSession(store)
assert(rawequal(named.data, Latest(named)), "startup kept duplicate named recovery data")
assert(rawequal(archived.data, Latest(archived)), "startup kept duplicate archived recovery data")
assert(differing.data ~= Latest(differing) and differing.data.list[2] == false, "startup replaced differing data")
assert(otherRevision.data ~= Latest(otherRevision), "startup replaced a differing revision")
local afterRows, afterBytes = schema.ListProfileRecovery()
assert(#afterRows == #beforeRows and beforeBytes == afterBytes, "sharing changed the recovery byte budget")
assert(H.Literal(store._profileRecoveryArchive) == beforeDisk, "sharing changed the serialized archive")
assert(H.Literal(store._newerRevisionBackups) == beforeNamed, "sharing changed the serialized named archive")
assert(schema.ExportProfileRecovery("archived") == beforeExport, "sharing changed exported bytes")
local restored = assert(schema.RestoreProfileBackup("Restored", "archived", "rejected"))
assert(restored ~= archived.data and restored.keyed ~= archived.data.keyed, "restore exposes aliased mutable data")
assert(H.Literal(restored) == H.Literal(archived.data), "shared payload cannot be restored")
store.profiles.Restored = nil
assert(schema.PurgeProfileRecovery("all") == #afterRows)

do
    local a, b = ReloadedBucket("large-a", 1), ReloadedBucket("large-b", 2)
    for _, bucket in ipairs({ a, b }) do
        bucket.data = Latest(bucket)
        bucket.data.padding = string.rep("x", 140000)
        bucket.data.branch = { a = { enabled = false }, b = { enabled = false } }
    end
    local world = C.NewWorld(root, flavor, "Tester-Realm")
    local c, d = ReloadedBucket("c", 3), ReloadedBucket("d", 4)
    c.order, d.order = {}, {}
    local store = { _profileRecoveryArchive = { _rejectedProfileBackups = { [1] = a, [2] = b, [3] = c, [4] = d } } }
    local expected = H.Literal(store._profileRecoveryArchive)
    C.Login(world, { MSUF_GlobalDB = store })
    local schema = world.core.DefaultsSchema
    assert(world.core.Lifecycle.Bound and not world.core.Lifecycle.CompactSavedBackups)
    assert(a.data.branch == b.data.branch, "large archived copies did not share equal branches")
    assert(c.entries.c.data.list ~= d.entries.d.data.list, "unindexed entries were shared")
    assert(H.Literal(store._profileRecoveryArchive) == expected, "archive compression changed the saved bytes")
    assert(loadstring(assert(schema.ExportProfileRecovery("large-a"))))()
    local restoredA = assert(schema.RestoreProfileBackup("RestoredA", "large-a", "rejected"))
    local restoredB = assert(schema.RestoreProfileBackup("RestoredB", "large-b", "rejected"))
    assert(a.data.branch == b.data.branch, "read-only recovery expanded the archive")
    restoredA.branch.a.enabled = true
    assert(not restoredA.branch.b.enabled and not restoredB.branch.a.enabled and not a.data.branch.a.enabled)
    local exposed = schema.ListProfileRecovery()
    assert(#exposed == 4 and a.data == Latest(a) and b.data == Latest(b))
    assert(a.data.branch ~= b.data.branch and H.Literal(store._profileRecoveryArchive) == expected)
    exposed[3].entry.data.branch.a.enabled = true
    assert(not exposed[4].entry.data.branch.a.enabled, "editing a listed entry changed another")
    store.profiles.RestoredA, store.profiles.RestoredB = nil, nil
    assert(schema.PurgeProfileRecovery("all") == 4)
end

local first, last
for i = 1, 16 do
    local p = { _msufDefaultsRevision = 20, future = string.rep(string.char(64 + i), 120000), zero = 0, flag = false }
    store.profiles.Future = p
    schema.BackupNewerRevision(p)
    local bucket = assert(store._newerRevisionBackups.Future)
    first, last = first or bucket.order[1], bucket.order[1]
    schema.RenameProfileRecovery("Future")
end
local rows, bytes, limit = schema.ListProfileRecovery()
assert(limit == 2 * 1024 * 1024 and bytes <= limit, "account bytes exceed the fixed 2 MiB budget")
assert(#rows > 0 and #rows < 16, "deleted identities escaped the account budget")
assert(not schema.ExportProfileRecovery(first), "oldest entry was not evicted")
local exported = assert(schema.ExportProfileRecovery(last))
local data = assert(loadstring(exported))()
assert(data.future == string.rep("P", 120000) and data.zero == 0 and data.flag == false, "export changed original bytes")
local profiles = H.Literal(store.profiles)
assert(schema.PurgeProfileRecovery(last) == 1 and not schema.ExportProfileRecovery(last), "key purge failed")
assert(H.Literal(store.profiles) == profiles, "purge changed a live profile")
local commands = w.core.SlashCommands
local registry, captured = w.core.PublicGlobals
local ensure, show = registry.MSUF_EnsureOptionsLoaded, registry.MSUF_ShowCopyLink
registry.MSUF_EnsureOptionsLoaded = function() return true end
registry.MSUF_ShowCopyLink = function(_, text) captured = text end
local remaining = schema.ListProfileRecovery()
local key = remaining[#remaining].key
commands.Dispatch("recovery export " .. key)
assert(captured == schema.ExportProfileRecovery(key), "export command did not deliver complete copyable bytes")
registry.MSUF_EnsureOptionsLoaded, registry.MSUF_ShowCopyLink = ensure, show
assert(commands.Get("recovery"), "/msuf recovery is not registered")
assert(commands.Dispatch("recovery list") ~= false, "list command failed")
assert(commands.Dispatch("recovery purge all") ~= false, "purge command failed")
assert(#schema.ListProfileRecovery() > 0, "purge deleted backups before it was confirmed")
assert(commands.Dispatch("recovery purge all confirm") ~= false, "purge confirm failed")
rows, bytes = schema.ListProfileRecovery()
assert(#rows == 0 and bytes <= limit, "purge retained recovery data")
-- Old saves without timestamps are migrated and bounded on login as well.
for i = 1, 12 do
    store._newerRevisionBackups = store._newerRevisionBackups or {}
    store._newerRevisionBackups["legacy" .. i] = { revision = 18, data = { future = string.rep("L", 240000) } }
end
schema.BeginRollbackSession(store)
rows, bytes = schema.ListProfileRecovery()
assert(bytes <= limit and #rows < 12, "legacy account was not bounded at login")
assert(loadstring(assert(schema.ExportProfileRecovery(rows[1].key))))()
local before = H.Literal(store)
schema.ListProfileRecovery()
assert(H.Literal(store) == before, "listing changed stable history")
schema.PurgeProfileRecovery("all")
for i = 1, 12 do
    store.profiles.Future = { _msufDefaultsRevision = 20, future = string.rep("X", limit) }
    schema.BackupNewerRevision(store.profiles.Future)
    schema.RenameProfileRecovery("Future")
end
local empty, emptyBytes = schema.ListProfileRecovery()
assert(#empty == 0 and emptyBytes < 1024, "oversized entries left empty archived buckets")
store._newerRevisionBackups = { Broken = { identity = 99,
    entries = { orphan = { data = { future = string.rep("x", limit + 100) } } }, order = {} } }
schema.BoundProfileRecovery(store)
local corruptRows, corruptBytes = schema.ListProfileRecovery()
assert(corruptBytes <= limit, "orphaned entries bypass account byte budget")
store._newerRevisionBackups = { Broken = { identity = 100, entries = { orphan = { data = { flag = false } } } } }
schema.BeginRollbackSession(store)
assert(schema.PurgeProfileRecovery("all") == 1, "unindexed history cannot be purged")
store._newerRevisionBackups = { Broken = string.rep("x", limit + 100) }
schema.BoundProfileRecovery(store)
local scalarRows, scalarBytes = schema.ListProfileRecovery()
assert(scalarBytes <= limit, "scalar recovery bucket bypassed byte budget")
store._newerRevisionBackups = { A = { identity = 1, entries = { a = { sequence = "bad", data = {} } }, order = { "a" } },
    B = { identity = 2, entries = { b = { sequence = 1, data = {} } }, order = { "b" } } }
schema.ListProfileRecovery()
schema.PurgeProfileRecovery("all")
store._profileRecoveryArchive = { unknown = string.rep("x", limit + 100) }
schema.BoundProfileRecovery(store)
local unknownRows, unknownBytes = schema.ListProfileRecovery()
assert(unknownBytes <= limit, "unrecognized archive group bypassed byte budget")
-- Only the eviction order needs sorting, even if login must relink duplicate payloads.
schema.PurgeProfileRecovery("all")
store._profileRecoveryArchive = nil
for i = 1, 4 do
    local nested = {}
    for n = 1, 50 do nested[n] = { value = n } end
    store.profiles["Filler" .. i] = { _msufDefaultsRevision = 20, nested = nested, id = i }
    schema.BackupNewerRevision(store.profiles["Filler" .. i])
    local bucket = store._newerRevisionBackups["Filler" .. i]
    bucket.data = assert(loadstring("return " .. H.Literal(bucket.data)))()
end
local same = { _msufDefaultsRevision = 20, future = "same" }
store.profiles.Same = same
schema.BackupNewerRevision(same)
local tableLib = w.env.table
local realSort, sorts = tableLib.sort, 0
tableLib.sort = function(...) sorts = sorts + 1 return realSort(...) end
schema.BackupNewerRevision(same)
local repeatSorts = sorts
sorts = 0
store.profiles.Same2, store.profiles.Same = same, nil
schema.RenameProfileRecovery("Same", "Same2")
local renameSorts = sorts
sorts = 0
store.profiles.Same2 = nil
schema.RenameProfileRecovery("Same2")
local deleteSorts = sorts
sorts = 0
local _, measured = schema.ListProfileRecovery()
local censusSorts = sorts
sorts = 0
assert(schema.BoundProfileRecovery(store) == measured)
tableLib.sort = realSort
assert(censusSorts == 1, "byte census sorted nested recovery data: " .. censusSorts .. " sorts")
assert(sorts == censusSorts, "login rescanned unchanged recovery data: " .. sorts .. " sorts, one census " .. censusSorts)
store._profileRecoveryArchive.empty = {}
assert(schema.BoundProfileRecovery(store) == measured and not store._profileRecoveryArchive.empty,
    "recovery byte count included a removed container")
assert(repeatSorts <= 2, "identical backup re-serialized the recovery store: " .. repeatSorts .. " sorts")
assert(renameSorts == 0 and deleteSorts == 0, "rename/delete re-serialized the recovery store: " .. renameSorts .. "/" .. deleteSorts)
local ids = store._profileRecoveryIDs
assert(ids.Same == nil and ids.Same2 == nil and ids.Filler1 ~= nil, "rename/delete left stale recovery identities")
assert(#schema.ListProfileRecovery() == 5, "rename/delete lost a recovery entry")
-- Medium-sized multi-profile rollback backups (>= 256 KiB, below 4 MiB) share identical
-- subtrees after login while restoring into independent writable profile trees.
do
    local base = C.NewWorld(root, flavor, "Tester-Realm")
    C.Login(base, {})
    local p1 = C.Copy(base.env.MSUF_DB)
    p1.sharedBranch = {}
    for i = 1, 24 do p1.sharedBranch["slot" .. i] = { enabled = true, pad = string.rep("a", 4000) } end
    local p2 = C.Copy(p1)
    p2.general = C.Copy(p1.general)
    p2.general.profileMarker = "second"
    local saved = { profiles = { One = p1, Two = p2 }, char = { ["Tester-Realm"] = { activeProfile = "One" } } }
    assert(base.core.DefaultsSchema.CaptureRollbackBackup(saved))
    local disk = assert(loadstring("return " .. H.Literal(saved)))()
    local expectedBackup = H.Literal(disk._pre70ProfileBackup)
    assert(disk._pre70ProfileBackup.validation.bytes >= 256 * 1024 and disk._pre70ProfileBackup.validation.bytes < 4 * 1024 * 1024)
    local world = C.NewWorld(root, flavor, "Tester-Realm")
    C.Login(world, { MSUF_GlobalDB = disk })
    local bk = world.env.MSUF_GlobalDB._pre70ProfileBackup
    assert(bk.profiles.One.sharedBranch == bk.profiles.Two.sharedBranch,
        "medium multi-profile rollback backup did not share equal subtrees on login")
    assert(H.Literal(bk) == expectedBackup, "rollback subtree sharing changed serialized backup")
    assert(world.core.DefaultsSchema.RestoreRollbackBackup(world.env.MSUF_GlobalDB))
    local r1, r2 = world.env.MSUF_GlobalDB.profiles.One, world.env.MSUF_GlobalDB.profiles.Two
    assert(r1.sharedBranch ~= r2.sharedBranch and r1.sharedBranch ~= bk.profiles.One.sharedBranch,
        "restored rollback profiles stayed aliased to each other or to the backup")
    r1.sharedBranch.slot1.enabled = false
    assert(r2.sharedBranch.slot1.enabled == true and bk.profiles.One.sharedBranch.slot1.enabled == true)
end
print(string.format("PASS recovery account %s: %d entries, %d / %d bytes", flavor, #rows, bytes, limit))
