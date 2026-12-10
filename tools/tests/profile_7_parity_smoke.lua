-- profile_7_parity_smoke.lua <repo root>/ <flavor> [--write <7.0 tree>/ <tag> <commit>]
--
-- Profiles against shipped 7.0 on one client. tools/fixtures/profiles/v7parity/<flavor>.lua was
-- written once by the 7.0 release tag named in PROVENANCE.txt, through the corpus harness
-- (tools/profile_corpus_golden.lua) loading that tag's core TOC graph. This tree must reproduce it:
--   keys    every key of 7.0's fresh profile keeps its default, and every general key its export owner;
--   ops     the same profile operations (value edits, create, copy, rename, delete, reset, a variant,
--           a sync group, spec profiles, a restore point, a second character) write 7.0's SavedVariables;
--   load    the SavedVariables 7.0 wrote load into 7.0's profiles, account and character bindings;
--   import  7.0's export strings (all and every partial kind) import into 7.0's profiles, and this
--           tree's own export of the same profile imports into the same profile;
--   corpus  every corpus SavedVariables file of the client gives 7.0's effective settings (count and
--           Adler-32 per profile root).
-- Profiles are stored as the paths that differ from 7.0's fresh profile. Any difference fails with
-- its paths; EXCEPTIONS lists the only allowed ones, each with its owner decision.
--
-- Regenerate only from a shipped 7.0 tree (git archive of the release tag), never from this tree:
--   lua tools/tests/profile_7_parity_smoke.lua <root>/ all --write <7.0 tree>/ <tag> <commit>
--
-- Plain Lua 5.1.

local root = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local only = assert(arg[2], "flavor required (Mainline, Forever, Vanilla, TBC, Mists or all with --write)")
local writing = arg[3] == "--write"
local source = writing and assert(arg[4], "7.0 tree required"):gsub("\\", "/"):gsub("/$", "") or nil
local tag, commit = arg[5], arg[6]
assert(not writing or (tag and commit), "--write needs the 7.0 tree, its tag and its commit")

local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local Emulator = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local DIR = root .. "/tools/fixtures/profiles/v7parity/"
local CLIENTS = { "Mainline", "Forever", "Vanilla", "TBC", "Mists" }
local KINDS = { "all", "unitframe", "castbar", "colors", "gameplay", "groupframe" }
local CHARACTER, SECOND, NEW = "Char01-Realm01", "Char02-Realm01", "NewChar-NewRealm"

-- Allowed differences: { pattern on "<section> <path>", owner decision }.
local EXCEPTIONS = {
    { "global%.guidedTour6[%.%[]", "owner 2026-12-06 01:46 (ux10 PLAN.md 6.12): the guided tour"
        .. " is removed (commit bc1fb7f6f2); a fresh 8.0 install no longer seeds global.guidedTour6" },
}

local flavor
local used = {}
local function Excepted(key)
    for index, rule in ipairs(EXCEPTIONS) do
        if key:find(rule[1]) then
            used[index] = (used[index] or 0) + 1
            return rule[2]
        end
    end
    return nil
end

local function Volatile(path)
    for _, rule in ipairs(C.VOLATILE) do
        if path:find(rule[1]) then return true end
    end
    return false
end

local function Thaw(text) return assert(loadstring("return " .. text))() end

local function World(saved, character)
    local world = C.NewWorld(root, flavor, character, function(w)
        w.env.GetNumSubgroupMembers = function() return 0 end
    end, source)
    C.Login(world, saved)
    return world
end

local function Clean(world, stage)
    local errors = C.UnexpectedErrors({ world = world, flavor = flavor }, {})
    assert(#errors == 0 and not world:FirstFailure(), flavor .. " " .. stage .. ":\n" .. table.concat(errors, "\n"))
end

local function Logout(world)
    world:FireEvent("PLAYER_LOGOUT")
    Clean(world, "logout")
    return H.Literal({ MSUF_DB = rawget(world.env, "MSUF_DB"), MSUF_GlobalDB = world.env.MSUF_GlobalDB })
end

-- d260f39a2a added these eight defaults after classic-v7.06. Project just their
-- unmodified values out of the legacy comparison. A different value is still a failure.
local groups, targetDefaults = C.TargetGroups, C.TargetDefaults
local function LegacyProfile(profile)
    if writing or type(profile) ~= "table" or not (profile.gf_party or profile.gf_raid or profile.gf_mythicraid) then
        return profile, 0
    end
    local legacy, bytes = C.Copy(profile), 0
    for group in pairs(groups) do
        local settings = legacy[group]
        for key, default in pairs(targetDefaults) do
            if settings and settings[key] == default then
                settings[key] = nil
                -- ProfileWorkbench.Snapshot charges 64 bytes per field plus string keys and values.
                bytes = bytes + 64 + #key + (type(default) == "string" and #default or 0)
            end
        end
    end
    return legacy, bytes
end

-- A SavedVariables literal as one map; account paths drop the leading dot so C.VOLATILE applies.
local function DiskMap(text, project)
    local disk, map = Thaw(text), {}
    if project then
        for name, profile in pairs(disk.MSUF_GlobalDB.profiles) do
            disk.MSUF_GlobalDB.profiles[name] = LegacyProfile(profile)
        end
        for _, point in ipairs(disk.MSUF_GlobalDB.global.profileWorkbench.points) do
            local core, bytes = LegacyProfile(point.snapshot.core)
            point.snapshot.core, point.bytes = core, point.bytes - bytes
        end
    end
    for path, literal in pairs(C.Flatten(disk.MSUF_GlobalDB)) do map[path:sub(2)] = literal end
    for path, literal in pairs(C.Flatten(disk.MSUF_DB)) do map["MSUF_DB" .. path] = literal end
    return map
end

-- Paths of one profile that differ from 7.0's fresh profile; "nil" marks a fresh path it lacks.
local function Delta(out, prefix, profile, defaults)
    local map = C.Flatten((LegacyProfile(profile)))
    for path, literal in pairs(map) do
        if defaults[path] ~= literal then out[prefix .. path] = literal end
    end
    for path in pairs(defaults) do
        if map[path] == nil then out[prefix .. path] = "nil" end
    end
end

-- Count and Adler-32 of the canonical lines of each root of a profile.
local function Digest(out, prefix, profile)
    local map, order = C.Flatten((LegacyProfile(profile)))
    local groups, names = {}, {}
    for _, path in ipairs(order) do
        local head = path:match("^%.[%a_][%w_]*") or path:match("^%b[]") or path
        if not groups[head] then groups[head], names[#names + 1] = {}, head end
        groups[head][#groups[head] + 1] = path .. "=" .. map[path]
    end
    for _, head in ipairs(names) do
        local lines = groups[head]
        out[prefix .. head] = string.format("%d %08x", #lines, Emulator.Checksums.Adler32(table.concat(lines, "\n")))
    end
end

local function ProfileKey(name) return "profile[" .. C.FormatScalar(name) .. "]" end

local function Names(world)
    local names = {}
    for name in pairs(world.env.MSUF_GlobalDB.profiles) do names[#names + 1] = name end
    table.sort(names)
    return names
end

-- Bind each profile with the real switch, complete it like an export does and record it.
local function RecordProfiles(world, out, record, ...)
    local env, P = world.env, world.core.PublicGlobals
    local login = env.MSUF_ActiveProfile
    for _, name in ipairs(Names(world)) do
        assert(P.MSUF_SwitchProfile(name), "switch refused: " .. name)
        world.core.ProfileIOEnsureCompleteProfileDB()
        record(out, ProfileKey(name), env.MSUF_GlobalDB.profiles[name], ...)
    end
    assert(P.MSUF_SwitchProfile(login), "switch back refused: " .. tostring(login))
end

-- The 7.0 rollback backup and the restore points copy whole profiles: one digest per root each.
local SNAPSHOTS = { _pre70ProfileBackup = true, profileWorkbench = true }

-- Active profile, account tables and what each character would bind.
local function RecordAccount(world, out)
    local env, db = world.env, world.env.MSUF_GlobalDB
    out.active = C.FormatScalar(env.MSUF_ActiveProfile)
    for _, key in ipairs(C.SortedKeys(db)) do
        local node = db[key]
        if SNAPSHOTS[key] then
            Digest(out, key, node)
        elseif key ~= "profiles" then
            for path, literal in pairs(C.Flatten(node)) do
                if not SNAPSHOTS[path:match("^%.([%w_]+)")] then out[key .. path] = literal end
            end
            for name in pairs(SNAPSHOTS) do
                if type(node) == "table" and node[name] ~= nil then Digest(out, key .. "." .. name, node[name]) end
            end
        end
    end
    local characters = C.SortedKeys(db.char or {})
    characters[#characters + 1] = NEW
    for _, character in ipairs(characters) do
        local name = world.core.ResolveStartupProfile(db, env.MSUF_DB, character)
        out["resolve[" .. C.FormatScalar(character) .. "]"] = C.FormatScalar(name) or "nil"
    end
end

-- Every stride-th number or boolean leaf in canonical key order changes; internal and version keys stay.
local function Edit(profile, stride, offset)
    local count = 0
    local function Visit(node, group)
        for _, key in ipairs(C.SortedKeys(node)) do
            local value = node[key]
            local name = tostring(key):lower()
            -- The same ordinal must edit the same legacy setting on both releases.
            local kept = (not writing and group and targetDefaults[key] ~= nil)
                or name:sub(1, 1) == "_" or name:find("version", 1, true) or name:find("revision", 1, true)
                or name:find("schema", 1, true) or name:find("migrat", 1, true)
            if not kept and type(value) == "table" then
                Visit(value, node == profile and groups[key])
            elseif not kept and (type(value) == "number" or type(value) == "boolean") then
                count = count + 1
                if count % stride == offset then
                    if type(value) == "boolean" then
                        node[key] = not value
                    elseif value % 1 == 0 then
                        node[key] = value + 1
                    else
                        node[key] = value / 2
                    end
                end
            end
        end
    end
    Visit(profile)
end

-- The profile operations a player runs, through 7.0's own API; returns the SavedVariables they leave.
local function Operations()
    local world = World({}, CHARACTER)
    local env, ns = world.env, world.core
    local P = ns.PublicGlobals
    local specs = flavor == "Forever" and { 1, 2 } or { 71, 72 }
    Edit(env.MSUF_DB, 37, 0)
    assert(P.MSUF_CreateProfile("Raid") and P.MSUF_SwitchProfile("Raid"), "create Raid")
    Edit(env.MSUF_DB, 41, 5)
    assert(P.MSUF_CopyProfile("Raid", "Raid Copy") and P.MSUF_RenameProfile("Raid Copy", "Healer"), "copy and rename")
    assert(P.MSUF_CreateProfile("Gone") and P.MSUF_DeleteProfile("Gone"), "create and delete")
    assert(P.MSUF_CreateProfile("Fresh") and P.MSUF_SwitchProfile("Fresh"), "create Fresh")
    Edit(env.MSUF_DB, 43, 1)
    assert(P.MSUF_ResetProfile("Fresh"), "reset")
    assert(P.MSUF_SwitchProfile("Healer"), "switch Healer")
    assert(ns.ProfileVariants.Replace(env.MSUF_DB, { version = 1, entries = {
        { name = "Always", patch = { { path = { "player", "width" }, value = 401 } } } } }), "variant")
    assert(ns.ProfileSync.Replace({ { name = "Parity", members = { Default = true, Raid = true, Healer = true },
        modules = { unitframes = true }, exclude = { { "player", "offsetX" } } } }), "sync group")
    env.MSUF_DB.player.height = 47
    P.MSUF_SetSpecProfile(specs[1], "Default")
    P.MSUF_SetSpecProfile(specs[2], "Raid")
    P.MSUF_SetSpecAutoSwitchEnabled(true)
    assert(ns.ProfileWorkbench.Checkpoint("Parity point"), "restore point")
    assert(P.MSUF_SwitchProfile("Default"), "switch Default")
    Clean(world, "operations")
    local second = World(Thaw(Logout(world)), SECOND)
    assert(second.core.PublicGlobals.MSUF_SwitchProfile("Raid"), "second character switch")
    return Logout(second)
end

-- 7.0's fresh profile and account, and the export owner of every general key (3d).
local function Keys(out)
    local world = World({}, CHARACTER)
    local profile = world.env.MSUF_DB
    if not writing then
        for group in pairs(groups) do
            for key, default in pairs(targetDefaults) do
                assert(profile[group][key] == default, "unexpected fresh default: " .. group .. "." .. key)
            end
        end
    end
    local defaults = C.Flatten((LegacyProfile(profile)))
    for path, literal in pairs(defaults) do out["default" .. path] = literal end
    for _, key in ipairs({ "global", "char" }) do
        for path, literal in pairs(C.Flatten(world.env.MSUF_GlobalDB[key])) do out["account." .. key .. path] = literal end
    end
    local Fields = world.core.ProfileFields
    for key in pairs(world.env.MSUF_DB.general) do
        out["owner." .. key] = Fields.GeneralOwner(key) .. "/" .. tostring(Fields.GeneralSyncOwner(key))
    end
    for key, module in pairs(Fields.RootModules) do out["root." .. key] = module end
    Clean(world, "keys")
    return defaults
end

local function Import(world, out, defaults, name, text)
    local P = world.core.PublicGlobals
    local ok, why = P.MSUF_ImportIntoNewProfile(name, text)
    out[ProfileKey(name) .. ".status"] = ok and "ok" or C.FormatScalar(tostring(why))
    if not ok then return end
    assert(P.MSUF_SwitchProfile(name), "switch refused: " .. name)
    world.core.ProfileIOEnsureCompleteProfileDB()
    Delta(out, ProfileKey(name), world.env.MSUF_GlobalDB.profiles[name], defaults)
end

-- Load 7.0's SavedVariables (3b), then import 7.0's strings (3a). Checking, this tree also exports the
-- same profile; its strings import under "Own <kind>" and are recorded under 7.0's "Import <kind>" names.
local function LoadAndImport(disk, defaults, exports, record)
    local world = World(Thaw(disk), CHARACTER)
    RecordAccount(world, record.load)
    RecordProfiles(world, record.load, Delta, defaults)
    local P = world.core.PublicGlobals
    assert(P.MSUF_SwitchProfile("Raid"), "switch Raid")
    local own = {}
    for _, kind in ipairs(KINDS) do own[kind] = assert(P.MSUF_ExportSelectionToString(kind), "export " .. kind) end
    for _, kind in ipairs(KINDS) do
        exports[kind] = exports[kind] or own[kind]
        Import(world, record.imports, defaults, "Import " .. kind, exports[kind])
        if not writing then
            local mine = {}
            Import(world, mine, defaults, "Own " .. kind, own[kind])
            for key, literal in pairs(mine) do record.own[(key:gsub('^profile%["Own ', 'profile["Import '))] = literal end
        end
    end
    Clean(world, "load and import")
end

-- Every corpus SavedVariables file of this client. Its pre-7.0 profile strings (the factory entry) stay
-- with profile_corpus_golden_smoke: their imports take most of a run, and that smoke's goldens are 7.0's.
local function Corpus(out)
    for _, entry in ipairs(C.EntriesFor(root, flavor)) do
        if entry.kind == "sv" then
            local world, entryOut = World(C.LoadSavedVariablesFixture(root, entry.file), entry.login), {}
            entryOut.active = C.FormatScalar(world.env.MSUF_ActiveProfile) or "nil"
            RecordProfiles(world, entryOut, Digest)
            Clean(world, entry.id)
            for key, literal in pairs(entryOut) do out[entry.id .. " " .. key] = literal end
        end
    end
end

---------------------------------------------------------------------------
-- Fixture files
---------------------------------------------------------------------------

local function Text(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    for index, key in ipairs(keys) do keys[index] = key .. "\t" .. map[key] end
    return table.concat(keys, "\n")
end

local function Map(text)
    local map = {}
    for key, literal in text:gsub("\r", ""):gmatch("([^\t\n]+)\t([^\n]*)") do map[key] = literal end
    return map
end

local function Long(text)
    local level = 0
    while text:find("]" .. string.rep("=", level) .. "]", 1, true) do level = level + 1 end
    local eq = string.rep("=", level)
    return "[" .. eq .. "[\n" .. text .. "]" .. eq .. "]"
end

local function Wrap(text)
    local lines = {}
    for index = 1, #text, 120 do lines[#lines + 1] = text:sub(index, index + 119) end
    return table.concat(lines, "\n")
end

-- The fresh profile and the SavedVariables are large and mechanical: Deflate and Base64 (the emulator).
local function Pack(text) return Wrap(Emulator.Base64.Encode(Emulator.Deflate.Compress(text))) end
local function Unpack(text) return Emulator.Deflate.Decompress(Emulator.Base64.Decode((text:gsub("%s+", "")))) end

local function WriteFile(path, text)
    local handle = assert(io.open(path, "wb"), "cannot write " .. path)
    handle:write((text:gsub("\n", "\r\n")))
    handle:close()
end

local function WriteFixture(record)
    local parts = { "-- Written by tools/tests/profile_7_parity_smoke.lua --write from the 7.0 release tag " .. tag
        .. " (" .. commit .. "). Do not edit; see PROVENANCE.txt.", "return {" }
    parts[#parts + 1] = "tag = " .. C.FormatScalar(tag) .. ", commit = " .. C.FormatScalar(commit) .. ","
    for _, section in ipairs({ "load", "imports", "corpus" }) do
        parts[#parts + 1] = section .. " = " .. Long(Text(record[section])) .. ","
    end
    parts[#parts + 1] = "keys = " .. Long(Pack(Text(record.keys))) .. ","
    parts[#parts + 1] = "ops = " .. Long(Pack(record.ops)) .. ","
    parts[#parts + 1] = "exports = {"
    for _, kind in ipairs(KINDS) do parts[#parts + 1] = kind .. " = " .. Long(Wrap(record.exports[kind])) .. "," end
    parts[#parts + 1] = "},"
    parts[#parts + 1] = "}"
    WriteFile(DIR .. flavor .. ".lua", table.concat(parts, "\n") .. "\n")
end

local function ReadFixture()
    local fixture = assert(loadfile(DIR .. flavor .. ".lua"), "missing fixture v7parity/" .. flavor .. ".lua")()
    local exports = {}
    for kind, text in pairs(fixture.exports) do exports[kind] = text:gsub("%s+", "") end
    fixture.exports = exports
    for _, section in ipairs({ "load", "imports", "corpus" }) do fixture[section] = Map(fixture[section]) end
    fixture.keys, fixture.ops = Map(Unpack(fixture.keys)), Unpack(fixture.ops)
    return fixture
end

---------------------------------------------------------------------------
-- Run
---------------------------------------------------------------------------

local function Shown(literal)
    return #literal > 100 and literal:sub(1, 100) .. "..." or literal
end

-- A profile path a record lacks holds 7.0's fresh value (defaults); any other missing path is absent.
local function Compare(section, expected, actual, failures, defaults)
    local keys = {}
    for key in pairs(expected) do keys[#keys + 1] = key end
    for key in pairs(actual) do
        if expected[key] == nil then keys[#keys + 1] = key end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local fresh = defaults and defaults[key:match("^profile%b[](.+)$") or ""]
        local missing = fresh and "(7.0 default " .. fresh .. ")" or "(absent)"
        local old, new = expected[key] or missing, actual[key] or missing
        local line = section .. " " .. key
        if old ~= new and not Volatile(key:gsub("^account%.", "")) and not Excepted(line) then
            failures[#failures + 1] = line .. ": 7.0 " .. Shown(old) .. " | now " .. Shown(new)
        end
    end
end

local function Run()
    local started = os.clock()
    local record = { keys = {}, load = {}, imports = {}, own = {}, corpus = {} }
    local defaults = Keys(record.keys)
    record.ops = Operations()
    local fixture = not writing and ReadFixture() or nil
    local disk = record.ops
    if fixture then
        -- Profiles are recorded as paths that differ from 7.0's fresh profile, never from this tree's.
        disk, defaults = fixture.ops, {}
        for key, literal in pairs(fixture.keys) do
            if key:sub(1, 8) == "default." or key:sub(1, 8) == "default[" then defaults[key:sub(8)] = literal end
        end
    end
    record.exports = fixture and fixture.exports or {}
    LoadAndImport(disk, defaults, record.exports, record)
    Corpus(record.corpus)
    if writing then
        WriteFixture(record)
        print(string.format("profile_7_parity_smoke: wrote %s from %s in %.1f s", flavor, tag, os.clock() - started))
        return 0
    end
    local failures = {}
    Compare("keys", fixture.keys, record.keys, failures)
    Compare("ops", DiskMap(disk), DiskMap(record.ops, true), failures)
    Compare("load", fixture.load, record.load, failures, defaults)
    Compare("import", fixture.imports, record.imports, failures, defaults)
    Compare("own-export", fixture.imports, record.own, failures, defaults)
    Compare("corpus", fixture.corpus, record.corpus, failures)
    for index, rule in ipairs(EXCEPTIONS) do
        if not used[index] then failures[#failures + 1] = "unused exception " .. rule[1] .. ": remove it" end
        print(string.format("  excepted %d: %s", used[index] or 0, rule[2]))
    end
    if #failures > 0 then
        print(string.format("profile_7_parity_smoke: %d differences from 7.0 (%s) on %s:", #failures, fixture.tag, flavor))
        for index = 1, math.min(#failures, 200) do print("  " .. failures[index]) end
        if #failures > 200 then print("  ... and " .. (#failures - 200) .. " more") end
        return 1
    end
    print(string.format("profile_7_parity_smoke: ok (%s, same as %s, %.1f s)", flavor, fixture.tag, os.clock() - started))
    return 0
end

local function Provenance()
    WriteFile(DIR .. "PROVENANCE.txt", table.concat({
        "Fixtures of tools/tests/profile_7_parity_smoke.lua: what shipped MSUF 7.0 does with profiles.",
        "",
        "Release tag: " .. tag .. " (commit " .. commit .. ")",
        "Source tree: git archive of that tag (remote msuf, Mapkov2/MidnightSimpleUnitFrames)",
        "Harness: this repository's tools/profile_corpus_golden.lua, tools/tests/client_world.lua and",
        "tools/tests/encoding_util_emulator.lua; the 7.0 core TOC graph is loaded from the source tree.",
        "Clients: " .. table.concat(CLIENTS, ", "),
        "Generator (64-bit Lua 5.1, from the repository root):",
        "  lua tools/tests/profile_7_parity_smoke.lua <root>/ all --write <7.0 tree>/ " .. tag .. " " .. commit,
        "Never regenerate from this tree: the files must stay what 7.0 wrote.",
        "",
    }, "\n"))
end

local status = 0
for _, client in ipairs(CLIENTS) do
    if only == client or (writing and only == "all") then
        flavor = client
        status = math.max(status, Run())
    end
end
assert(flavor, "unknown flavor " .. only)
if writing and only == "all" then Provenance() end
if status ~= 0 then error("profile_7_parity_smoke: profiles differ from shipped 7.0 on " .. only, 0) end
