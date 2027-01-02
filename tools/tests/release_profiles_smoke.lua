-- Old SavedVariables use the existing real-graph corpus/login/codec harness.
local root, flavor = assert(arg[1]), assert(arg[2])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local function Serial(value) return assert(loadstring("return " .. H.Literal(value)))() end
local function Same(a, b, context) assert(H.Literal(a) == H.Literal(b), context) end
local function Clean(w)
    local unexpected = C.UnexpectedErrors({ world = w, flavor = flavor }, {})
    assert(#unexpected == 0, "unexpected profile error:\n" .. table.concat(unexpected, "\n"))
end
local function World(saved, character)
    local w = C.NewWorld(root, flavor, character or "Tester-Realm", function(world)
        -- A solo client's native roster count is a number. H1 correctly keeps
        -- applying after an isolated frame failure, so the scale timer now
        -- reaches this provider too; the generic unknown-global stub is invalid.
        world.env.GetNumSubgroupMembers = function() return 0 end
    end)
    C.Login(w, saved or {})
    Clean(w)
    return w, w.env, w.core
end
local entries, profiles = 0, 0
-- Mainline covers the complete Mainline/Forever corpus; Vanilla the Classic
-- corpus. The fast check already tests sparse transfer on all five clients.
if flavor == "Mainline" or flavor == "Vanilla" then
    for _, entry in ipairs(C.EntriesFor(root, flavor)) do
        if entry.kind == "sv" then
            local saved = C.LoadSavedVariablesFixture(root, entry.file)
            local w, env, ns = World(saved, entry.login)
            local full = Serial(env.MSUF_GlobalDB)
            local sparse = Serial(full)
            assert(ns.DefaultsSchema.Persist(sparse), entry.id .. ": sparse save refused")
            local restored = Serial(sparse)
            for name, profile in pairs(restored.profiles) do
                -- Conservative ineligible profiles remain full; that is also a
                -- valid save. Every restored or retained field must match.
                ns.DefaultsSchema.RestorePersistence(profile)
                Same(profile, full.profiles[name], entry.id .. "/" .. name .. ": sparse roundtrip changed fields")
                profiles = profiles + 1
            end
            local _, reloaded = World({ MSUF_GlobalDB = Serial(sparse) }, entry.login)
            local _, control = World({ MSUF_GlobalDB = Serial(full) }, entry.login)
            Same(reloaded.MSUF_GlobalDB.profiles, control.MSUF_GlobalDB.profiles, entry.id .. ": migrated reload changed profiles")
            assert(reloaded.MSUF_DB == reloaded.MSUF_GlobalDB.profiles[reloaded.MSUF_ActiveProfile], "reload lost active identity")
            entries = entries + 1
        end
    end
    assert(entries > 0 and profiles > 0, "old-profile corpus was empty")
end
local w, env, ns = World()
local P = ns.PublicGlobals
local original = env.MSUF_ActiveProfile
assert(P.MSUF_CreateProfile("Release A"), "create refused")
assert(P.MSUF_SwitchProfile("Release A"), "switch refused")
env.MSUF_DB.player.width = 317
assert(P.MSUF_CopyProfile("Release A", "Release B"), "copy refused")
assert(P.MSUF_SwitchProfile("Release B") and env.MSUF_DB.player.width == 317, "copy lost width")
assert(env.MSUF_DB == env.MSUF_GlobalDB.profiles["Release B"], "switch lost active identity")
assert(P.MSUF_ResetProfile("Release B"), "reset refused")
local reset = Serial(env.MSUF_DB)
assert(reset.player.width ~= 317, "reset retained custom width")
assert(P.MSUF_SwitchProfile("Release A") and env.MSUF_DB.player.width == 317, "switch lost stored state")
assert(P.MSUF_DeleteProfile("Release B") and not env.MSUF_GlobalDB.profiles["Release B"], "delete retained profile")
assert(P.MSUF_SwitchProfile(original), "return to original refused")

-- Core staging and copy do not own external roots. Workbench and the Suite
-- lifecycle still have to approve their own part of each operation.
do
    local _, e, core = World()
    local api, W = core.PublicGlobals, core.ProfileWorkbench
    local db, name = e.MSUF_DB, e.MSUF_ActiveProfile
    db.player.width = 373
    local text = assert(api.MSUF_ExportSelectionToString("all"))
    api.MSUF_Profiles_SetImportBlizzardEditMode(false)
    db.player.width = 293
    local modules, owned, captures = { width = 412 }, true, 0
    core.ProfileFields.RegisterExternal("suiteModules", {
        Resolve = function() return modules end,
        Snapshot = function() captures = captures + 1 return nil, false end,
    })
    assert(W.RegisterProvider("module-store", {
        Capture = function() return { width = modules.width } end,
        Restore = function(snapshot) modules.width = snapshot.width return true end,
        OwnsRoots = { suiteModules = true },
        OwnsSnapshot = function() return owned end,
    }))
    local copies = 0
    core.SuiteLink.NotifyProfileLifecycle = function(kind, source, target)
        assert(kind == "copy" and source == name)
        copies = copies + 1
        if target == "Refused" then return false, "refused" end
        return true
    end
    local copied, copyWhy = api.MSUF_CopyProfile(name, "Local")
    local imported, importWhy = api.MSUF_ImportFromString(text)
    local importedWidth = db.player.width
    db.player.width = 312
    local named, namedWhy = api.MSUF_ImportExternal(text, name)
    assert(copied and imported and named and captures == 0,
        ("redundant Suite snapshots: copy=%s, import=%s, named=%s, calls=%d"):format(
            tostring(copyWhy), tostring(importWhy), tostring(namedWhy), captures))
    local copy = core.ProfileNormalize.ResolveStoredProfile(e.MSUF_GlobalDB.profiles.Local)
    assert(copy.player.width == 293 and not copy.suiteModules and not db.suiteModules
        and importedWidth == 373 and db.player.width == 373 and e.MSUF_DB == db)
    local accepted, why = api.MSUF_CopyProfile(name, "Refused")
    assert(not accepted and why == "refused" and copies == 2 and not e.MSUF_GlobalDB.profiles.Refused)
    local point = W.Points()[1]
    modules.width = 461
    assert(point and W.Restore(point.id) and db.player.width == 293 and modules.width == 412,
        "Core import lost its provider-backed restore point")
    owned = false
    local count = #W.Points()
    assert(not api.MSUF_ImportFromString(text) and captures > 0 and db.player.width == 293 and #W.Points() == count,
        "import ignored a required external restore snapshot")
end

-- The Suite keeps its modules in its own store.
do
    local F, S = ns.ProfileFields, ns.ProfileSync
    assert(P.MSUF_CreateProfile("Synced"))
    local store = { [original] = { objectives = { width = 370 } }, Synced = { objectives = { width = 370 } } }
    F.RegisterExternal("suiteModules", { Resolve = function(name) return store[name] end,
        Owner = function(path) return "suite:" .. path[2] end })
    local lifecycle = ns.SuiteLink.NotifyProfileLifecycle
    ns.SuiteLink.NotifyProfileLifecycle = function(kind, name)
        if kind == "reset" then store[name] = { objectives = { width = 310 } } end
        return true
    end
    local function MemberWidth()
        return ns.ProfileNormalize.ResolveStoredProfile(env.MSUF_GlobalDB.profiles.Synced).player.width
    end
    local reset, stored = ns.SuiteLink.NotifyProfileLifecycle, env.MSUF_GlobalDB.profiles.Synced
    ns.SuiteLink.NotifyProfileLifecycle = function() return false, "skin-unavailable" end
    local accepted, reason = P.MSUF_ResetProfile("Synced")
    assert(not accepted and reason == "skin-unavailable" and env.MSUF_GlobalDB.profiles.Synced == stored,
        "a denied reset replaced the inactive Core profile")
    ns.SuiteLink.NotifyProfileLifecycle = reset
    assert(S.Replace({ { name = "Shared", members = { [original] = true, Synced = true },
        modules = { unitframes = true, ["suite:objectives"] = true }, exclude = {} } }))
    env.MSUF_DB.player.width, store[original].objectives.width = 351, 380
    assert(P.MSUF_ResetProfile(original), "reset of a synced profile refused")
    assert(S.Flush())
    assert(store[original].objectives.width == 310 and env.MSUF_DB.player.width ~= 351, "the active profile was not reset")
    assert(MemberWidth() == 351, "a reset changed the core settings of a synced profile")
    assert(store.Synced.objectives.width == 380, "a reset overwrote the shared Suite settings of a synced profile")
    store[original].objectives.width = 333
    assert(S.Flush() and store.Synced.objectives.width == 333, "an edit after the reset did not sync")
    assert(P.MSUF_ResetProfile("Synced") and S.Flush())
    assert(store.Synced.objectives.width == 310 and store[original].objectives.width == 333,
        "resetting a stored profile changed the active one")
    assert(S.Replace({}))
    ns.SuiteLink.NotifyProfileLifecycle = lifecycle
    F.RegisterExternal("suiteModules", { Resolve = function() end })
    assert(P.MSUF_DeleteProfile("Synced"))
end

-- "Revert this setting" is an edit of one setting: a synced profile gets its result, never the value it takes back.
do
    local F, S, W, H, V = ns.ProfileFields, ns.ProfileSync, ns.ProfileWorkbench, ns.History, ns.ProfileVariants
    assert(P.MSUF_CreateProfile("Revert A") and P.MSUF_CreateProfile("Revert B") and P.MSUF_SwitchProfile("Revert A"))
    local modules = {}
    for _, id in ipairs(S.Modules) do modules[id] = true end
    local group = { { name = "Revert", members = { ["Revert A"] = true, ["Revert B"] = true }, modules = modules, exclude = {} } }
    local function Member() return ns.ProfileNormalize.ResolveStoredProfile(env.MSUF_GlobalDB.profiles["Revert B"], true) end
    -- Forever fills a new swing timer with the automatic layer -1, which a write normalizes to 0: the same layer.
    local function Stored()
        local member = Member()
        ns.PublicGlobals.MSUF_NormalizeNumericLayers(member)
        return Serial(member)
    end
    local function Edit(path, value)
        assert(H.CaptureHistory("edit", "test:edit", function() F.Write(env.MSUF_DB, path, value) return true end))
    end
    local function Revert(path)
        for _, change in ipairs(assert(W.Changes())) do
            if F.Equal(change.path, path) then return W.Revert(change) end
        end
        error("no inspector row: " .. table.concat(path, "."))
    end
    local function Expect(path, mine, other, step)
        assert(S.Flush())
        local a, b = F.Read(env.MSUF_DB, path), F.Read(Member(), path)
        assert(F.Equal(a, mine) and F.Equal(b, other), ("%s, %s, %s: the profile has %s and the synced one %s"):format(
            flavor, table.concat(path, "."), step, tostring(a), tostring(b)))
    end
    H.StartHistorySession("menu")
    for _, path in ipairs({ { "player", "portraitWidth" }, { "general", "castbarPlayerBarWidth" }, { "gf_party", "width" },
        { "bars", "classPowerHeight" }, { "gameplay", "combatFontSize" } }) do
        local factory = assert(W.InspectSetting(table.concat(path, "."))).default
        assert(type(factory) == "number" and F.Read(env.MSUF_DB, path) == factory, "no factory value: " .. table.concat(path, "."))
        for _, own in ipairs({ factory, factory + 3 }) do
            assert(S.Replace({}) and P.MSUF_SwitchProfile("Revert B"))
            F.Write(env.MSUF_DB, path, own)
            assert(P.MSUF_SwitchProfile("Revert A") and S.Replace(group))
            local before = Stored()
            Edit(path, factory + 7)
            assert(Revert(path))
            Expect(path, factory, own, "edit, revert")
            Same(Stored(), before, "a revert changed other settings of the synced profile")
            assert(H.Undo()) Expect(path, factory + 7, factory + 7, "revert, Undo")
            assert(H.Redo()) Expect(path, factory, factory, "revert, Undo, Redo")
            Edit(path, factory + 7) Expect(path, factory + 7, factory + 7, "synced edit")
            assert(Revert(path)) Expect(path, factory, factory, "synced edit, revert")
        end
    end
    local width, height = { "player", "portraitWidth" }, { "player", "portraitHeight" }
    local factory, other = F.Read(env.MSUF_DB, width), F.Read(env.MSUF_DB, height)
    -- Another edit that waits still arrives, and a refused revert leaves both waiting.
    Edit(width, factory + 7) Edit(height, other + 5)
    assert(Revert(width))
    Expect(width, factory, factory, "two edits, one reverted") Expect(height, other + 5, other + 5, "two edits, the other reverted")
    Edit(width, factory + 7)
    local commit = ns.ProfileImportReview.Commit
    ns.ProfileImportReview.Commit = function(...) ns.ProfileImportReview.Commit = commit return false, "refused" end
    assert(Revert(width) == false)
    Expect(width, factory + 7, factory + 7, "edit, refused revert")
    assert(Revert(width))
    -- A saved version stays in its profile.
    local _, id = assert(W.Checkpoint("Revert version"))
    Edit(width, factory + 7)
    assert(W.Restore(id)) Expect(width, factory, factory + 7, "edit, version restored")
    Edit(width, factory + 8) Edit(width, factory) Expect(width, factory, factory, "restored setting edited by hand")
    -- A setting of a variant: the revert removes the override and keeps the waiting edit of the base.
    Edit(width, factory + 9)
    assert(V.Replace(env.MSUF_DB, { version = 1, entries = { { name = "Over", enabled = true, conditions = {},
        patch = { { path = height, value = other + 11 } } } } }))
    V.ResolveCurrent()
    assert(V.Source(height) == "Over" and F.Read(env.MSUF_DB, height) == other + 11)
    assert(Revert(height) and not V.Source(height))
    Expect(height, other + 5, other + 5, "variant reverted") Expect(width, factory + 9, factory + 9, "edit beside a reverted variant")
    assert(V.Replace(env.MSUF_DB, nil))
    -- Marks sync by rows: a revert of another setting keeps the rows apart.
    local marks = { "bars", "resourceMarks" }
    local function Mark(value) return { target = "player", resource = "MANA", mode = "percent", value = value } end
    local function Values(db)
        local out = {}
        for i, mark in ipairs(F.Read(db, marks) or {}) do out[i] = mark.value end
        return table.concat(out, " ")
    end
    Edit(marks, { Mark(10), Mark(20), Mark(30) })
    assert(S.Flush() and Values(Member()) == "10 20 30")
    assert(H.CaptureHistory("marks", "test:marks", function() table.remove(env.MSUF_DB.bars.resourceMarks, 1) return true end))
    Edit(width, factory + 7)
    assert(Revert(width) and S.Flush())
    assert(Values(env.MSUF_DB) == "20 30" and Values(Member()) == "20 30", flavor .. ": marks after a revert: " .. Values(Member()))
    H.EndHistorySession("menu")
    assert(S.Replace({}) and P.MSUF_SwitchProfile(original))
    assert(P.MSUF_DeleteProfile("Revert A") and P.MSUF_DeleteProfile("Revert B"))
end

do
    local api, active = P, original
    local W = ns.ProfileWorkbench
    assert(W.Checkpoint("Unrelated version"))
    assert(api.MSUF_CreateProfile("Raid setup"))
    assert(api.MSUF_SwitchProfile("Raid setup"))
    local ok, id = W.Checkpoint("Before raid")
    assert(ok and W.Points()[1].id == id)
    -- Released builds deleted the profile table and kept its Workbench row.
    local disk = Serial(env.MSUF_GlobalDB)
    disk.profiles["Raid setup"] = nil
    disk.char["Tester-Realm"].activeProfile = active
    local upgraded, _, upgradedNS = World({ MSUF_GlobalDB = disk })
    local upgradedAPI, upgradedW = upgraded.core.PublicGlobals, upgradedNS.ProfileWorkbench
    assert(upgradedW.Points()[1].label == "Unrelated version", "upgrade lost a valid owner's restore point")
    assert(upgradedAPI.MSUF_CreateProfile("Raid setup") and upgradedAPI.MSUF_SwitchProfile("Raid setup"))
    assert(#upgradedW.Points() == 0 and not upgradedW.Restore(id), "fresh profile inherited a deleted legacy profile's settings")
    local lifecycle = ns.SuiteLink.NotifyProfileLifecycle
    ns.SuiteLink.NotifyProfileLifecycle = function() return false, "profile-exists" end
    assert(not api.MSUF_RenameProfile("Raid setup", "Refused rename"))
    ns.SuiteLink.NotifyProfileLifecycle = lifecycle
    assert(W.Points()[1].id == id, "refused rename moved the owner's restore points")
    local staleDestination = Serial(W.Points()[1])
    staleDestination.profile, staleDestination.id = "Progress", id + 5000
    table.insert(env.MSUF_GlobalDB.global.profileWorkbench.points, staleDestination)
    assert(api.MSUF_RenameProfile("Raid setup", "Progress"))
    assert(#W.Points() == 1 and W.Points()[1].id == id and W.Restore(id), "rename lost or mixed the profile's restore points")
    assert(api.MSUF_CreateProfile("Raid setup") and api.MSUF_SwitchProfile("Raid setup"))
    assert(#W.Points() == 0 and not W.Restore(id), "fresh profile inherited another profile's restore point")
    assert(api.MSUF_SwitchProfile("Progress"))
    local after = assert(W.Snapshot())
    after.core.player.width = after.core.player.width + 17
    local draft = assert(W.ReviewSnapshot(after, "Before replacement"))
    local sameSettings = C.Copy(env.MSUF_DB)
    assert(api.MSUF_DeleteProfile("Progress") and api.MSUF_CreateProfile("Progress") and api.MSUF_SwitchProfile("Progress"))
    for key in pairs(env.MSUF_DB) do env.MSUF_DB[key] = nil end
    for key, value in pairs(sameSettings) do env.MSUF_DB[key] = value end
    assert(not W.CommitReview(draft), "review applied to a replacement profile with identical settings")
    assert(#W.Points() == 0 and not W.Restore(id), "reusing a deleted profile name adopted its restore points")
    assert(api.MSUF_SwitchProfile(active) and W.Points()[1].label == "Unrelated version", "another profile's points changed")
    local saved = env.MSUF_GlobalDB.global.profileWorkbench
    local template = Serial(W.Points()[1])
    local function AddOrphan(name)
        local point = Serial(template)
        saved.serial = saved.serial + 1
        point.id, point.profile = saved.serial, name
        table.insert(saved.points, point)
        return point.id
    end
    local function HasPoint(name)
        for _, point in ipairs(saved.points) do if point.profile == name then return true end end
        return false
    end
    -- Observe at publication: lazy cleanup on opening Workbench is too late.
    ns.SuiteLink.NotifyProfileLifecycle = function(kind, source, destination)
        if kind == "create" or kind == "copy" then
            assert(not HasPoint(destination or source), "new profile became visible with stale restore points")
        end
        return true
    end
    AddOrphan("Fresh create")
    assert(api.MSUF_CreateProfile("Fresh create"))
    AddOrphan("Fresh copy")
    assert(api.MSUF_CopyProfile(active, "Fresh copy"))
    ns.SuiteLink.NotifyProfileLifecycle = lifecycle
    assert(api.MSUF_SwitchProfile("Fresh copy") and #W.Points() == 0, "copy adopted another owner's points")
    local resetOK, resetID = W.Checkpoint("Before reset")
    assert(resetOK and api.MSUF_ResetProfile("Fresh copy"))
    assert(W.Points()[2].id == resetID, "reset lost the existing owner's restore point")
    assert(not api.MSUF_CreateProfile("Fresh copy") and W.Points()[2].id == resetID,
        "refused create cleared the existing owner's restore point")
    assert(api.MSUF_SwitchProfile(active))
    local orphanID = AddOrphan("Removed profile")
    assert(not W.Restore(orphanID) and not HasPoint("Removed profile"), "legacy orphan survived storage validation")
    local empty = Serial(env.MSUF_GlobalDB)
    empty.profiles, empty.char = {}, {}
    template.profile = "Default"
    empty.global.profileWorkbench.points = { template }
    local _, _, rebuiltNS = World({ MSUF_GlobalDB = empty })
    assert(#rebuiltNS.ProfileWorkbench.Points() == 0, "startup Default adopted a deleted owner's restore point")
end

-- A reset whose restore point is refused changes nothing: the active variant stays on.
do
    assert(P.MSUF_CreateProfile("Variant reset") and P.MSUF_SwitchProfile("Variant reset"))
    local V, W, db = ns.ProfileVariants, ns.ProfileWorkbench, env.MSUF_DB
    local base = db.player.width
    assert(V.Replace(db, { version = 1, entries = { { name = "Wide", conditions = { manual = true },
        patch = { { path = { "player", "width" }, value = base + 40 } } } } }))
    V.SetManual("Wide")
    V.ResolveCurrent()
    assert(db.player.width == base + 40, "the variant did not apply")
    W.RegisterProvider("refusing", { Capture = function() return false, "refused" end })
    local ok, why = P.MSUF_ResetProfile("Variant reset")
    assert(ok == false and why == "refused", "a reset without a restore point went ahead")
    assert(env.MSUF_DB == db and db.player.width == base + 40 and V.GetManual() == "Wide" and V.IsMaterialized(db),
        "a refused reset switched the active variant off")
    W.RegisterProvider("refusing", {})
    local lifecycle = ns.SuiteLink.NotifyProfileLifecycle
    local identity, count = ns.ProfileRuntime.Identity(), #W.Points()
    ns.SuiteLink.NotifyProfileLifecycle = function() return false, "skin-unavailable" end
    ok, why = P.MSUF_ResetProfile("Variant reset")
    ns.SuiteLink.NotifyProfileLifecycle = lifecycle
    assert(not ok and why == "skin-unavailable" and env.MSUF_DB == db and ns.ProfileRuntime.IsCurrentIdentity(identity)
        and db.player.width == base + 40 and V.GetManual() == "Wide" and V.IsMaterialized(db) and #W.Points() == count,
        "a denied reset changed the active profile, variant or restore points")
    assert(P.MSUF_ResetProfile("Variant reset") and env.MSUF_DB.player.width == base and V.GetManual() == nil, "reset refused")
    assert(P.MSUF_SwitchProfile(original) and P.MSUF_DeleteProfile("Variant reset"))
end

-- Drive the real native event listener, including the combat deferral.
local active = 1
if flavor == "Vanilla" or flavor == "TBC" then
    assert(P.MSUF_GetPlayerSpecID() == nil, "client without specs reported a specialization")
    P.MSUF_SetSpecProfile(71, "Release A")
    P.MSUF_SetSpecAutoSwitchEnabled(true)
    local listener = assert(P.MSUF_SpecProfileEventFrame)
    listener:GetScript("OnEvent")(listener, "PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(env.MSUF_ActiveProfile == original, "client without specs auto-switched")
    Clean(w)
    print(string.format("profiles: %s, %d corpus entries / %d sparse roundtrips; CRUD and no-spec event passed", flavor, entries, profiles))
    return
end
if flavor == "Forever" then
    env.C_SpecializationInfo = { GetActiveSpecGroup = function() return active end }
else
    ns.Specialization.GetSpecialization = function() return active end
    ns.Specialization.GetSpecializationInfo = function(index) return index == 1 and 71 or 72 end
end
local first, second = flavor == "Forever" and 1 or 71, flavor == "Forever" and 2 or 72
P.MSUF_SetSpecProfile(first, original)
P.MSUF_SetSpecProfile(second, "Release A")
P.MSUF_SetSpecAutoSwitchEnabled(true)
local listener = assert(P.MSUF_SpecProfileEventFrame):GetScript("OnEvent")
active = 2
w.widgets:SetCombat(true)
listener(P.MSUF_SpecProfileEventFrame, "ACTIVE_TALENT_GROUP_CHANGED")
assert(env.MSUF_ActiveProfile == original, "spec changed profile in combat")
w.widgets:SetCombat(false)
local deferred = assert(P.MSUF_SpecProfileDeferFrame, "spec event queued no deferred switch")
deferred:GetScript("OnEvent")(deferred, "PLAYER_REGEN_ENABLED")
assert(env.MSUF_ActiveProfile == "Release A" and env.MSUF_DB.player.width == 317, "spec event did not switch after combat")
active = 1
listener(P.MSUF_SpecProfileEventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
assert(env.MSUF_ActiveProfile == original, "spec event did not return to original")

-- A mapped spec change blocked by variant recording replays on Save and Cancel without pulling unrelated edits.
do
    local V = ns.ProfileVariants
    assert(V.Replace(env.MSUF_DB, { version = 1, entries = {
        { name = "EditSpec", conditions = { manual = true }, patch = {} },
    } }))
    -- Case 1: spec changes during recording -> Save switches to mapped profile.
    assert(V.BeginRecording("EditSpec"))
    active = 2
    listener(P.MSUF_SpecProfileEventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(env.MSUF_ActiveProfile == original, "spec switched profile during variant recording")
    assert(V.SaveRecording())
    assert(env.MSUF_ActiveProfile == "Release A", "mapped spec change during recording was lost after Save")
    -- Return to original and verify Cancel replays it too.
    active = 1
    listener(P.MSUF_SpecProfileEventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(env.MSUF_ActiveProfile == original)
    assert(V.BeginRecording("EditSpec"))
    active = 2
    listener(P.MSUF_SpecProfileEventFrame, "ACTIVE_TALENT_GROUP_CHANGED")
    assert(env.MSUF_ActiveProfile == original)
    assert(V.CancelRecording())
    assert(env.MSUF_ActiveProfile == "Release A", "mapped spec change during recording was lost after Cancel")
    -- Control 1: spec changed back before Save -> stays on original.
    active = 1
    listener(P.MSUF_SpecProfileEventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(env.MSUF_ActiveProfile == original)
    assert(V.BeginRecording("EditSpec"))
    active = 2
    listener(P.MSUF_SpecProfileEventFrame, "PLAYER_SPECIALIZATION_CHANGED", "player")
    active = 1
    assert(V.SaveRecording())
    assert(env.MSUF_ActiveProfile == original, "Save switched even though spec returned to original")
    -- Control 2: manually on original while spec is mapped to Release A, no spec event during recording -> stays on original.
    active = 2
    assert(V.BeginRecording("EditSpec"))
    assert(V.SaveRecording())
    assert(env.MSUF_ActiveProfile == original, "Save pulled a manually chosen profile without a refused spec event")
    -- Disabling auto-switch after a refused route invalidates the request.
    assert(V.BeginRecording("EditSpec"))
    listener(P.MSUF_SpecProfileEventFrame, "ACTIVE_TALENT_GROUP_CHANGED")
    P.MSUF_SetSpecAutoSwitchEnabled(false)
    assert(V.CancelRecording())
    assert(env.MSUF_ActiveProfile == original, "Cancel ignored the disabled profile switch")
    active = 1
    assert(V.Replace(env.MSUF_DB, nil))
end

Clean(w)
print(string.format("profiles: %s, %d corpus entries / %d profile sparse roundtrips; CRUD and spec events passed", flavor, entries, profiles))
