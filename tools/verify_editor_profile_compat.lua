-- Compare the normal SavedVariables and import paths against a separate release checkout.
local root, reference, client = assert(arg[1]), assert(arg[2]), assert(arg[3])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()

local function Login(source, character, disk)
    local world = C.NewWorld(root, client, character, function(w)
        w.env.GetNumSubgroupMembers = function() return 0 end
    end, source)
    C.Login(world, disk)
    return world
end

local function Healthy(world)
    local errors = C.UnexpectedErrors({ world = world, flavor = client }, {})
    assert(#errors == 0, table.concat(errors, "\n"))
    assert(not world:FirstFailure(), "client graph reported a failure")
end

local function Disk(world)
    world:FireEvent("PLAYER_LOGOUT")
    Healthy(world)
    local env = world.env
    return H.Literal({ MSUF_DB = env.MSUF_DB, MSUF_GlobalDB = env.MSUF_GlobalDB })
end

local function ReadDisk(bytes)
    return assert(loadstring("return " .. bytes))()
end

local function Replay(source, character, original)
    local w = Login(source, character, ReadDisk(original))
    local profiles = H.Literal(w.env.MSUF_GlobalDB.profiles)
    local bindings = H.Literal(w.env.MSUF_GlobalDB.char)
    local target = w.env.MSUF_DB.target
    target.showName = not target.showName
    local exported = assert(w.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    assert(type(exported) == "string" and #exported > 0)
    return profiles, bindings, Disk(w), exported
end

local function Import(source, character, bytes, payload)
    local w = Login(source, character, ReadDisk(bytes))
    assert(w.core.PublicGlobals.MSUF_ImportIntoNewProfile("Editor compatibility", payload))
    Healthy(w)
    return H.Literal(w.env.MSUF_GlobalDB.profiles), H.Literal(w.env.MSUF_GlobalDB.char)
end

local function Check(entry)
    local character = entry.login or "Tester-Realm"
    local saved = entry.file and C.LoadSavedVariablesFixture(root, entry.file) or {}
    local old = Login(reference, character, saved)
    old.env.MSUF_DB.general.editorCompatibilityFixture = { [3] = 0, [11] = false, text = "" }
    local original = Disk(old)
    local baseline, oldChars, oldDisk, oldExport = Replay(reference, character, original)
    local upgraded, newChars, newDisk, newExport = Replay(root, character, original)
    assert(upgraded == baseline and newChars == oldChars, entry.id .. ": upgrade changed profiles or character bindings")
    assert(oldDisk == newDisk, entry.id .. ": 8.0 wrote different SavedVariables")
    local expected, characters = Import(reference, character, oldDisk, oldExport)
    local after, bindings = Import(reference, character, newDisk, newExport)
    assert(after == expected and bindings == characters, entry.id .. ": rollback differs from 7.0")
    after, bindings = Import(root, character, oldDisk, oldExport)
    assert(after == expected and bindings == characters, entry.id .. ": 7.0 import changed on 8.0")
end

local cases = 0
for _, entry in ipairs(C.Manifest(root)) do
    for _, flavor in ipairs(entry.clients) do
        if flavor == client then
            Check(entry)
            cases = cases + 1
            break
        end
    end
end
assert(cases > 0)
print(("PASS %s: %d historical/factory profiles, upgrade, both imports and rollback"):format(client, cases))
