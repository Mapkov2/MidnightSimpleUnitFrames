-- Actual logout, serialized reload, identities and conservative full retention.
local root, flavor = assert(arg[1]), assert(arg[2])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local function Serial(value) return assert(loadstring("return " .. H.Literal(value)))() end
local function World(saved)
    local w = C.NewWorld(root, flavor, "Tester-Realm")
    C.Login(w, saved or {})
    return w, w.env, w.core
end
local w = C.NewWorld(root, flavor, "Tester-Realm")
assert(w.core.DefaultsStorageData.sparseV3Owners == nil,
    "sparse codec expanded its logout dictionaries at file load")
local early = w.env.CreateFrame("Frame")
local earlyAlias, earlyDefault
-- This consumer registers before the lifecycle's terminal native handlers.
early:RegisterEvent("PLAYER_LOGOUT")
early:SetScript("OnEvent", function()
    earlyAlias = w.env.MSUF_DB
    earlyDefault = earlyAlias.general.previewDragHintAnimationEnabled
end)
C.Login(w, {})
local env, ns = w.env, w.core
local profile, general, target = env.MSUF_DB, env.MSUF_DB.general, env.MSUF_DB.target
assert(profile == env.MSUF_GlobalDB.profiles[env.MSUF_ActiveProfile], "active identity differs")
assert(getmetatable(profile) == nil and getmetatable(general) == nil, "runtime needs proxy tables")
local pool = env.MSUF_GlobalDB.profiles
local factoryTemplate = Serial(profile)
-- Every explicit override is retained, including non-boolean historical values.
local values = { false, 0, "", {}, { false, 0, "" } }
local markerBudget = assert(loadfile(root .. "/tools/tests/profile_sparse_preview_marker.lua"))()(root, flavor, C, H)
for index, value in ipairs(values) do
    local copy = C.Copy(profile)
    copy.general.showGameMenuButton = C.Copy(value)
    copy.general.previewDragHintAnimationEnabled = C.Copy(value)
    copy.player.width = C.Copy(value)
    copy.general.unknownSparseTestValue = { false, 0, "", {}, [0] = "zero" }
    copy.general.castbarShowPushback = nil
    pool["Override" .. index] = copy
end
profile.general.showGameMenuButton = false
local guarded = C.Copy(factoryTemplate)
guarded.npcColors.legacySentinel = "keep"
guarded.general.castbarShowPushback = nil
pool.LegacySentinel = guarded
local before = Serial(env.MSUF_GlobalDB)
local bytes = #H.Literal(before.profiles)
assert(ns.ProfileVariants.Replace(profile, { version = 1, entries = {
    { name = "Menu", patch = { { path = { "general", "showGameMenuButton" }, value = true } } },
} }))
assert(profile.general.showGameMenuButton == true, "variant did not materialize")
local reference = Serial(env.MSUF_GlobalDB)
reference.profiles[env.MSUF_ActiveProfile].general.showGameMenuButton = false
bytes = #H.Literal(reference.profiles)
local observer = env.CreateFrame("Frame")
local seen
observer:RegisterEvent("PLAYER_LOGOUT")
observer:SetScript("OnEvent", function()
    seen = env.MSUF_GlobalDB.profiles[env.MSUF_ActiveProfile] == profile
end)
w:FireEvent("PLAYER_LOGOUT")
assert(env.MSUF_GlobalDB._pre70SparseValidated == nil,
    "session safety preflight leaked into SavedVariables")
assert(rawget(env, "MSUF_DB") == nil, "duplicate public SavedVariable survived")
assert(earlyAlias == profile and earlyDefault == true, "pruning ran before earlier logout consumers")
assert(seen and pool[env.MSUF_ActiveProfile] == profile, "terminal snapshot replaced stored profile")
assert(profile.general == general and profile.target == target, "nested identity changed")
assert(general.showGameMenuButton == false and general.previewDragHintAnimationEnabled == nil, "variant base/omission differs")
assert(#H.Literal(env.MSUF_GlobalDB.profiles) < bytes, "terminal serialization did not shrink")
for index, value in ipairs(values) do
    local copy = pool["Override" .. index]
    assert(H.Literal(copy.general.showGameMenuButton) == H.Literal(value), "explicit override removed")
    assert(H.Literal(copy.general.previewDragHintAnimationEnabled) == H.Literal(value), "second override removed")
    assert(H.Literal(copy.player.width) == H.Literal(value), "typed numeric-field override removed")
    assert(copy.general.castbarShowPushback == nil, "nil-sensitive field filled")
    assert(copy.general.unknownSparseTestValue[0] == "zero", "unknown data removed")
end
assert(pool.LegacySentinel.npcColors.legacySentinel == "keep", "a custom sentinel entered factory pruning")
assert(pool.LegacySentinel.general.castbarShowPushback == nil, "factory pruning filled an intentional absence")
-- Decode the actual stored mask before migrations can conceal any changed field.
local decoded = Serial(env.MSUF_GlobalDB)
for _, stored in pairs(decoded.profiles) do
    assert(stored._msufDefaultsRevision == 17.5 and type(stored._msufSparseDefaultsV2) == "string", "V2 stamps missing")
    assert(ns.DefaultsSchema.RestorePersistence(stored), "V2 restore refused a saved profile")
end
assert(H.Literal(decoded) == H.Literal(reference), "exact pre-migration V2 roundtrip differs")
local _, reloaded, reloadedCore = World({ MSUF_GlobalDB = Serial(env.MSUF_GlobalDB) })
local _, control = World({ MSUF_GlobalDB = reference })
local reloadedProfiles = reloaded.MSUF_GlobalDB.profiles
local activeName = reloaded.MSUF_ActiveProfile
local schema = reloadedCore.DefaultsSchema
assert(reloaded.MSUF_DB == reloadedProfiles[activeName], "reloaded identity differs")
assert(not schema.HasCurrentSparseProfile(reloaded.MSUF_DB), "active profile was left sparse")
local effective = Serial(reloaded.MSUF_GlobalDB)
for name, value in pairs(effective.profiles) do
    if name ~= activeName then
        assert(schema.IsValidSparseProfile(reloadedProfiles[name]), "inactive profile expanded at login: " .. name)
        effective.profiles[name] = reloadedCore.ProfileNormalize.ResolveStoredProfile(value)
    end
end
assert(H.Literal(effective) == H.Literal(control.MSUF_GlobalDB), "serialized current reload differs")
local outgoing = reloaded.MSUF_DB
local incoming = reloadedProfiles.Override1
assert(reloaded.MSUF_SwitchProfile("Override1"))
assert(reloaded.MSUF_DB == incoming and not schema.HasCurrentSparseProfile(incoming), "target was not activated in place")
assert(reloadedProfiles[activeName] == outgoing and schema.IsValidSparseProfile(outgoing), "outgoing profile stayed expanded")
assert(schema.IsValidSparseProfile(reloadedProfiles.Override2), "switch expanded an unrelated profile")
assert(reloaded.MSUF_SwitchProfile(activeName))
local base = assert(reloadedCore.ProfileVariants.BaseSnapshot(reloaded.MSUF_DB, true))
assert(reloaded.MSUF_DB == outgoing and base.general.showGameMenuButton == false, "switch back lost the base override")
assert(schema.IsValidSparseProfile(incoming), "switch back left the inactive profile expanded")
-- A full copy must compare the decoded member, then put the inactive profile back in sparse form.
do
    local member = reloadedCore.ProfileNormalize.ResolveStoredProfile(incoming, true)
    member.target.rangeFadeAlpha = 0.2
    member.player.healthBarColorR, member.player.healthBarColorG, member.player.healthBarColorB = 0.31, 0.66, 0.47
    member.profileVariants = { version = 1, entries = { { name = "Keep",
        patch = { { path = { "player", "healthBarColorG" }, value = 0.17 } } } } }
    member.bars.resourceMarks = { { value = 5 }, { value = 8 } }
    assert(schema.CompactInactiveProfile(reloaded.MSUF_GlobalDB, "Override1"))
    local sync = reloadedCore.ProfileSync
    outgoing.target.rangeFadeAlpha = nil
    outgoing.player.healthBarColorR, outgoing.player.healthBarColorG, outgoing.player.healthBarColorB = nil, nil, nil
    outgoing.bars.resourceMarks = { { value = 4 } }
    assert(sync.Replace({ { name = "Link", members = { [activeName] = true, Override1 = true },
        modules = { unitframes = true, resources = true }, exclude = { { "player", "healthBarColorB" } } } }))
    assert(sync.Flush(true) and schema.IsValidSparseProfile(incoming), "full copy left an inactive member expanded")
    member = reloadedCore.ProfileNormalize.ResolveStoredProfile(incoming)
    assert(member.target.rangeFadeAlpha == nil and #member.bars.resourceMarks == 1 and member.bars.resourceMarks[1].value == 4,
        "full copy kept a sparse member's override or list tail")
    assert(member.player.healthBarColorR == nil and member.player.healthBarColorG == 0.66 and member.player.healthBarColorB == 0.47,
        "full copy must retain only the sparse member's variant and excluded colors")
    -- Without an edit of a shared module a linked profile stays packed: repacking replaces its child tables.
    local packed = incoming.general
    assert(sync.Flush() and incoming.general == packed, "a flush without an edit unpacked a linked profile")
    assert(sync.Replace({ { name = "Link", members = { [activeName] = true, Override1 = true, Override2 = true },
        modules = { unitframes = true, resources = true } } }))
    assert(sync.Flush(true))
    packed = incoming.general
    outgoing.gameplay.enableCombatTimer = not outgoing.gameplay.enableCombatTimer
    local owner, asked = sync.Owner, 0
    sync.Owner = function(path) asked = asked + 1; return owner(path) end
    assert(sync.Flush() and incoming.general == packed, "an edit of an unshared module unpacked a linked profile")
    sync.Owner = owner
    assert(asked == 1, "one edit is checked once per linked profile instead of once: " .. asked)
    assert(sync.Replace({}))
end
-- Linked profiles of earlier versions can hold the emptied tables of removed marks and colors. They are no entries: the
-- login on such a profile and the change to it raise nothing and show the profile without them.
for _, active in ipairs({ "Raid", "Default" }) do
    local stored = Serial(factoryTemplate)
    stored.bars.resourceMarks = { { color = {} }, { target = "PLAYER", value = 40, color = { 1, 1, 1 } }, { color = {} },
        { target = "PLAYER", value = 60, color = { 0.5 } } } -- a mark linked while a variant owned two channels
    stored.classColors, stored.npcColors = { MAGE = {}, ROGUE = { r = 0.1, g = 0.2, b = 0.3 } }, { enemy = {} }
    stored.bars.manaUpcomingCost, stored.bars.manaCostColor, stored.bars.ignorePainColor = true, {}, { 0.1, 0.2, 0.3 }
    stored.general.dispelTypeColorOverrides = { Magic = {}, Curse = { 0.1, 0.2, 0.3 } }
    stored.general.aurasCooldownTextSafeColor = {}
    local linked = C.NewWorld(root, flavor, "Tester-Realm", function(world)
        world.env.UnitPowerType = function() return 0, "MANA" end -- the mana spend preview needs a mana bar
        local methods = world.widgets.Methods
        for _, name in ipairs({ "SetColorTexture", "SetStatusBarColor", "SetVertexColor" }) do
            local paint = methods[name]
            methods[name] = function(self, r, g, b, a) -- the client refuses a missing color part
                assert(type(r) == "number" and type(g) == "number" and type(b) == "number", name .. " got no color")
                return paint(self, r, g, b, a)
            end
        end
    end)
    C.Login(linked, { MSUF_GlobalDB = { profiles = { Default = Serial(factoryTemplate), Raid = stored },
        char = { ["Tester-Realm"] = { activeProfile = active } } } })
    if active == "Default" then assert(linked.env.MSUF_SwitchProfile("Raid"), "the change to the linked profile was refused") end
    linked:FireEvent("PLAYER_ENTERING_WORLD", false, true)
    linked.widgets:RunTimers(2000)
    local errors, db, colors = C.Errors(linked), linked.env.MSUF_DB, linked.core._colorsAPI
    assert(#errors == 0, "an emptied entry of a linked profile raised: " .. tostring(errors[1] and errors[1].message))
    assert(linked.env.MSUF_ActiveProfile == "Raid" and #db.bars.resourceMarks == 2 and db.bars.resourceMarks[1].value == 40,
        "the linked profile still lists an emptied resource mark")
    local partial = db.bars.resourceMarks[2].color
    assert(partial[1] == 0.5 and partial[2] == 1 and partial[3] == 1, "a mark color still lacks channels")
    local mage = linked.env.RAID_CLASS_COLORS.MAGE
    local r, g, b = colors.GetClassColor("MAGE")
    assert(r == mage.r and g == mage.g and b == mage.b and colors.GetClassColor("ROGUE") == 0.1,
        "an emptied class color replaced the default, or a real one was lost")
    r, g, b = colors.GetNPCColor("enemy")
    assert(r == 0.85 and g == 0.10 and b == 0.10, "an emptied reaction color replaced the default")
    local dispel = db.general.dispelTypeColorOverrides
    assert(dispel.Magic == nil and dispel.Curse[1] == 0.1, "an emptied dispel color still counts as custom, or a real one was lost")
    assert(db.bars.manaCostColor == nil and db.bars.ignorePainColor[1] == 0.1, "an emptied mana color stayed, or a real color was lost")
    assert(db.general.aurasCooldownTextSafeColor == nil, "an emptied aura timer color still replaces the font color")
end
-- Unknown data and absent leaves survive broader, presence-masked factory elision.
local factoryStore = { profiles = { Default = Serial(factoryTemplate) } }
assert(ns.DefaultsSchema.Persist(factoryStore))
assert(factoryStore.profiles.Default.npcColors ~= nil, "factory pruning forced destination repair")
local sparseTemplate = Serial(factoryStore.profiles.Default)
assert(sparseTemplate._msufDefaultsRevision == 17.5 and type(sparseTemplate._msufSparseDefaultsV2) == "string")
local schema = ns.DefaultsSchema
local function CheckInactiveCodec()
    local beforeValidation = H.Literal(sparseTemplate)
    assert(schema.HasCurrentSparseProfile(sparseTemplate) and schema.IsValidSparseProfile(sparseTemplate))
    assert(H.Literal(sparseTemplate) == beforeValidation, "validation changed an inactive profile")
    local malformed = Serial(sparseTemplate)
    malformed._msufSparseDefaultsV2 = "invalid mask"
    assert(schema.HasCurrentSparseProfile(malformed) and not schema.IsValidSparseProfile(malformed))
    assert(malformed._msufSparseDefaultsV2 == "invalid mask", "validation repaired a malformed profile")
    malformed._msufDefaultsRevision = 18
    assert(not schema.HasCurrentSparseProfile(malformed) and not schema.IsValidSparseProfile(malformed))

    local outgoing = Serial(factoryTemplate)
    local outgoingGeneral = outgoing.general
    outgoing.general.showGameMenuButton = false
    outgoing.general.fontSize = 0
    outgoing.general.castbarShowPushback = nil
    outgoing.unknown = { { [0] = "custom" } }
    local beforeCompaction = H.Literal(outgoing)
    local beforeGeneral = H.Literal(outgoingGeneral)
    local store = { profiles = { Outgoing = outgoing }, _compatSave = "armed" }
    assert(not schema.CompactInactiveProfile(store, "Outgoing"), "compaction ignored compatibility mode")
    store._compatSave = nil
    store.alias = outgoing.unknown[1]
    assert(not schema.CompactInactiveProfile(store, "Outgoing"), "compaction detached a shared subtree")
    assert(store.profiles.Outgoing == outgoing and H.Literal(outgoing) == beforeCompaction)
    store.alias = nil
    assert(schema.CompactInactiveProfile(store, "Outgoing"), "compaction did not store the outgoing profile")
    local inactive = store.profiles.Outgoing
    assert(inactive == outgoing and inactive.general ~= outgoingGeneral and schema.IsValidSparseProfile(inactive),
        "compaction lost the named root or kept the original children")
    assert(H.Literal(outgoingGeneral) == beforeGeneral, "compaction mutated the old child reference")
    assert(schema.RestorePersistence(inactive) and H.Literal(inactive) == beforeCompaction,
        "inactive compaction changed the exact values")
end
CheckInactiveCodec()
local cold = C.NewWorld(root, flavor, "Tester-Realm")
assert(cold.core.DefaultsStorageData.sparseV3Owners == nil, "cold codec was already initialized")
local coldProfile = Serial(sparseTemplate)
assert(cold.core.DefaultsSchema.RestorePersistence(coldProfile), "first sparse restore did not initialize the codec")
assert(H.Literal(coldProfile) == H.Literal(factoryTemplate), "cold sparse restore changed wire values")
local coldOwners = assert(cold.core.DefaultsStorageData.sparseV3Owners)
assert(cold.core.DefaultsSchema.Persist({ profiles = { Default = coldProfile } }))
assert(cold.core.DefaultsStorageData.sparseV3Owners == coldOwners, "warm persistence rebuilt its dictionaries")
local unchanged = H.Literal(factoryStore)
local repeated, count = ns.DefaultsSchema.Persist(factoryStore)
assert(repeated and count == 0 and H.Literal(factoryStore) == unchanged, "sparse persistence is not idempotent")
assert(ns.DefaultsSchema.RestorePersistence(factoryStore.profiles.Default))
assert(H.Literal(factoryStore.profiles.Default) == H.Literal(factoryTemplate), "factory V2 roundtrip differs")
-- An ineligible profile stays full while independent valid profiles may compact.
local full = Serial(before)
full.profiles.Malformed = { general = "wrong" }
local saved = H.Literal(full)
local accepted, removed = ns.DefaultsSchema.Persist(full)
assert(accepted and removed > 0, "independent valid profiles did not compact")
assert(H.Literal(full.profiles.Malformed) == H.Literal({ general = "wrong" }), "malformed profile changed")
for _, stored in pairs(full.profiles) do
    if stored._msufSparseDefaultsV2 ~= nil then assert(ns.DefaultsSchema.RestorePersistence(stored)) end
end
assert(H.Literal(full) == saved, "per-profile fallback changed the full store")
local secret = {}
local realSecret = ns.Util.IsSecret
ns.Util.IsSecret = function(value) return value == secret end
full.profiles.Malformed = nil
full.profiles.Default.general.showGameMenuButton = secret
local unknown = full.profiles.Default.general.previewDragHintAnimationEnabled
local secretSnapshot = H.Literal(full)
local accepted, removed = ns.DefaultsSchema.Persist(full)
assert(accepted and removed == 0, "secret settings entered sparse persistence")
assert(H.Literal(full) == secretSnapshot, "secret rejection changed the store")
assert(full.profiles.Default.general.previewDragHintAnimationEnabled == unknown, "secret failure partly pruned")
ns.Util.IsSecret = realSecret
local trap = setmetatable({}, { __index = function() error("metatable invoked") end })
assert(not ns.DefaultsSchema.Persist(trap), "metatable store was accepted")
-- Aliases of every edited ancestor keep the complete profile untouched.
local function Fallback(label, edit)
    local store = { profiles = { One = Serial(factoryTemplate) } }
    edit(store, store.profiles.One)
    local text = H.Literal(store)
    local ok, count = ns.DefaultsSchema.Persist(store)
    assert(ok and count == 0 and H.Literal(store) == text, label .. " failed full fallback")
end
Fallback("profiles alias", function(s) s.backup = s.profiles end)
Fallback("profile alias", function(s, p) s.profiles.Two = p end)
Fallback("owner alias", function(s, p) s.backup = p.general end)
Fallback("ancestor alias", function(s, p) s.backup = p.auras3 end)
Fallback("old full revision", function(s, p) p._msufDefaultsRevision = 15 end)
Fallback("unknown metadata", function(s, p) p._msufSparseDefaultsV2 = "future" end)

local listed = Serial(factoryTemplate)
listed.player[1] = { height = 20, enabled = true }
listed.general.userSettings = { fontSize = 12, enabled = true, spells = { [12345] = { size = 20 } } }
listed.auras3[1] = "list ancestor"
listed.general.fontSize = nil
local listedBefore = H.Literal(listed)
local playerBefore, auraBefore = H.Literal(listed.player), H.Literal(listed.auras3)
assert(select(2, ns.DefaultsSchema.Persist({ profiles = { One = listed } })) > 0)
assert(H.Literal(listed.player) == playerBefore and H.Literal(listed.auras3) == auraBefore, "list subtree elided")
assert(listed.general.fontSize == nil, "absent default materialized during persistence")
assert(ns.DefaultsSchema.RestorePersistence(listed))
assert(H.Literal(listed) == listedBefore, "list/user/spell/absence roundtrip changed a value")

-- V1 numeric and string representations retain the frozen dictionary and typed overrides.
local legacyResults = {}
for _, stamp in ipairs({ 17.5, "MSUF_SPARSE_DEFAULTS_1" }) do
    local old = { _msufDefaultsRevision = stamp, general = { fontSize = 0, fontOutline = "", showGameMenuButton = false },
        gf_party = {}, gf_raid = {}, gf_mythicraid = {}, unknown = { false, 0, "", [12345] = true } }
    assert(ns.DefaultsSchema.RestorePersistence(old), "legacy V1 representation refused")
    assert(old._msufDefaultsRevision == 17 and old._msufSparseDefaultsV2 == nil, "legacy V1 stamp not consumed")
    assert(old.general.previewDragHintAnimationEnabled == true and old.gf_party.showHPText == true, "legacy defaults missing")
    assert(old.general.showGameMenuButton == false and old.general.fontSize == 0 and old.general.fontOutline == "")
    assert(H.Literal(old.unknown) == H.Literal({ false, 0, "", [12345] = true }), "legacy unknown changed")
    assert(old.player == nil and old.auras3 == nil, "V1 expanded into the V2 dictionary")
    legacyResults[#legacyResults + 1] = H.Literal(old)
end
assert(legacyResults[1] == legacyResults[2], "V1 numeric/string results differ")

local mask = sparseTemplate._msufSparseDefaultsV2
for _, bad in ipairs({ false, 0, "", "future", {}, string.rep("0", #mask), string.rep("g", #mask), mask:sub(1, -2) .. "f" }) do
    local broken = Serial(sparseTemplate)
    broken._msufSparseDefaultsV2 = bad
    local text = H.Literal(broken)
    assert(not ns.DefaultsSchema.RestorePersistence(broken), "invalid V2 metadata accepted")
    assert(H.Literal(broken) == text, "invalid V2 metadata changed values or fell back to V1")
end
for _, edit in ipairs({ function(p) p.general = nil end, function(p) p._msufDefaultsRevision = 19 end }) do
    local broken = Serial(sparseTemplate)
    edit(broken)
    local text = H.Literal(broken)
    assert(not ns.DefaultsSchema.RestorePersistence(broken) and H.Literal(broken) == text, "invalid V2 owner/revision changed")
end
local overrides = Serial(sparseTemplate)
overrides.general.previewDragHintAnimationEnabled = false
overrides.general.fontSize = 0
overrides.general.fontOutline = ""
assert(ns.DefaultsSchema.RestorePersistence(overrides))
assert(overrides.general.previewDragHintAnimationEnabled == false and overrides.general.fontSize == 0
    and overrides.general.fontOutline == "", "V2 restore overwrote explicit typed values")
print("profile_sparse_persistence_smoke: " .. flavor .. " FUNCTIONAL_PASS V2/V1/typed/list/alias/roundtrip")

local function PersistenceBudget()
-- The terminal passes allocate no tables, including when defaults are removed.
local measured = Serial(before)
local owner = measured.profiles.Default.general
for _ = 1, 100 do
    owner.showGameMenuButton, owner.previewDragHintAnimationEnabled = true, true
    assert(ns.DefaultsSchema.Persist(measured))
end
local minimum = math.huge
for _ = 1, 2 do
    collectgarbage("collect")
    -- A full collect turns the cleared keys of the reused walk scratch into dead
    -- keys; the first walk after it re-seats them once. Measure the steady state.
    ns.DefaultsSchema.Persist(measured)
    collectgarbage("stop")
    local memory = collectgarbage("count")
    for _ = 1, 100 do
        owner.showGameMenuButton, owner.previewDragHintAnimationEnabled = true, true
        ns.DefaultsSchema.Persist(measured)
    end
    local allocated = (collectgarbage("count") - memory) * 1024
    collectgarbage("restart")
    if allocated < minimum then minimum = allocated end
end
assert(minimum == 0, "terminal persistence allocated " .. minimum .. " bytes")
print("profile_sparse_persistence_smoke: allocation bytes " .. minimum)
end
-- Run both original zero-allocation contracts even if one is red; never waive either.
local budgetFailures = {}
for _, check in ipairs({ PersistenceBudget, markerBudget }) do
    local ok, why = pcall(check)
    if not ok then budgetFailures[#budgetFailures + 1] = tostring(why) end
end
assert(#budgetFailures == 0, table.concat(budgetFailures, "\n"))
print("profile_sparse_persistence_smoke: " .. flavor .. " ok")
