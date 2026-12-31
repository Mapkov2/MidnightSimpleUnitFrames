-- Recovery must obey profile-edit ownership and bound reconstructed data.
local root, flavor = assert(arg[1]), assert(arg[2])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local w = C.NewWorld(root, flavor, "Tester-Realm")
C.Login(w, {})
local ns, env = w.core, w.env
assert(ns.ProfileVariants.Replace(env.MSUF_DB, { version = 1, entries = {
    { name = "Editing", conditions = { context = "raid" }, patch = { { path = { "player", "width" }, value = 321 } } },
} }))
assert(ns.ProfileVariants.BeginRecording("Editing"))
local pool, active, profile = env.MSUF_GlobalDB.profiles, env.MSUF_ActiveProfile, env.MSUF_DB
local before = H.Literal(pool)
ns.SlashCommands.Dispatch("restorebackup")
local ok, why = pcall(ns.SlashCommands.Dispatch, "restorebackup confirm")
assert(ok, "restore refusal raised an error: " .. tostring(why))
assert(env.MSUF_GlobalDB.profiles == pool and env.MSUF_DB == profile and env.MSUF_ActiveProfile == active,
    "restore replaced account/binding during variant recording")
assert(H.Literal(pool) == before and ns.ProfileVariants.IsRecording(), "restore changed the active recording")
assert(ns.ProfileVariants.CancelRecording(false))
-- A damaged safety copy is refused before the active variant is lifted.
assert(ns.ProfileVariants.Replace(env.MSUF_DB, { version = 1, entries = {
    { name = "Wide", conditions = { manual = true }, patch = { { path = { "player", "width" }, value = 321 } } },
} }))
ns.ProfileVariants.SetManual("Wide")
ns.ProfileVariants.ResolveCurrent()
assert(env.MSUF_DB.player.width == 321)
local backup = env.MSUF_GlobalDB._pre70ProfileBackup
env.MSUF_GlobalDB._pre70ProfileBackup = { version = 1, profiles = {} }
assert(not ns.RestorePre70ProfileBackup(), "a damaged safety copy was restored")
assert(env.MSUF_DB.player.width == 321 and ns.ProfileVariants.GetManual() == "Wide",
    "a refused restore switched the active variant off")
env.MSUF_GlobalDB._pre70ProfileBackup = backup
-- Twelve independent copies fit below 1 MiB sparse on every client. In full
-- the same profiles exceed the 8 MiB rollback budget, even without the envelope.
local copies, store = 12, { profiles = {} }
for i = 1, copies do store.profiles["Profile" .. i] = C.Copy(env.MSUF_DB) end
assert(select(2, ns.DefaultsSchema.Persist(store)) > 0, "reconstruction-bound fixture was not sparse")
local sparse = H.Literal(store)
assert(#sparse < 1024 * 1024, "sparse fixture itself is oversize")
local one = { profiles = { A = C.Copy(store.profiles.Profile1) } }
assert(ns.DefaultsSchema.CaptureRollbackBackup(one), "one sparse profile must reconstruct")
local single = one._pre70ProfileBackup
assert(single.source == "reconstructed", "missing sparse reconstruction")
-- Discount a full KiB per copy for the small account wrapper in the single-profile cost.
assert((single.validation.bytes - 1024) * copies > 8 * 1024 * 1024, "expanded fixture is too small")
local restore, restored = ns.DefaultsSchema.RestorePersistence, 0
ns.DefaultsSchema.RestorePersistence = function(...)
    local result, status = restore(...)
    if result == true and status == "restored" then restored = restored + 1 end
    return result, status
end
local captured = ns.DefaultsSchema.CaptureRollbackBackup(store)
ns.DefaultsSchema.RestorePersistence = restore
assert(not captured, "expanded full snapshot exceeded its budget")
assert(restored == copies, "compact input was rejected before reconstruction")
print(flavor, "sparse", #sparse, "profiles", restored, "expanded-min", (single.validation.bytes - 1024) * copies)
assert(store._pre70ProfileBackup == nil and H.Literal(store) == sparse, "expanded size rejection changed input")
-- Deleting a selection ends its ownership even when the name is reused.
local V = ns.ProfileVariants
local base = V.BaseSnapshot(profile, true).player.width
for _, mode in ipairs({ "manual", "equipment" }) do
    local schema = { version = 1, entries = { { name = "Wide", hotkey = 2, conditions = { manual = true },
        patch = { { path = { "player", "width" }, value = base + 50 } } } } }
    if mode == "equipment" then assert(V.ApplyEquipmentVariant("Wide")) end
    assert(not V.Replace(profile, { version = 0, entries = {} }))
    assert(V.Replace(C.Copy(profile), nil))
    assert(V.Replace(profile, schema))
    local manual, equipped = V.GetSelection()
    assert(profile.player.width == base + 50 and (mode == "manual" and manual == "Wide"
        or mode == "equipment" and equipped == "Wide"), "edit lost the surviving " .. mode .. " selection")
    local empty = { version = 1, entries = {} }
    if mode == "equipment" then empty = nil end
    assert(V.Replace(profile, empty))
    assert(profile.player.width == base)
    assert(V.Replace(profile, schema))
    assert(profile.player.width == base, "recreated variant inherited the deleted " .. mode .. " selection")
    env.MSUF_ToggleProfileVariant(2)
    assert(profile.player.width == base + 50 and V.GetManual() == "Wide", "first press did not enable the replacement")
end
print("profile_rollback_guards_smoke: " .. flavor .. " variant-edit ownership / expanded snapshot bound ok")
