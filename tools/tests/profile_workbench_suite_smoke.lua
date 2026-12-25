local root, suiteRoot = assert(arg[1]), assert(arg[2])
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, arg[3] or "Mainline", { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        MW.InstallNativeUnitInputs(world)
    end })
local env, core = mw.env, mw.core
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) return name == "MidnightSimpleUnitFrames", name == "MidnightSimpleUnitFrames" end,
    DoesAddOnExist = function() return false end,
    GetAddOnEnableState = function() return 2 end,
    LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local Suite = {}
local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
for _, file in ipairs(Support.TocFiles(suiteRoot, "MSUF_Suite", "Mainline")) do
    if file:match("%.lua$") then
        local ok, why = mw.world:LoadFile(suiteRoot .. "/MSUF_Suite/" .. file, "MSUF_Suite", Suite)
        assert(ok, file .. ": " .. tostring(why))
    end
    if file == "Core/ProfileVariants.lua" then break end
end
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
local W = core.ProfileWorkbench
-- The font, plate width and native aura padding have three different owners.
do
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = codec.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    local db = env.MSUF_DB
    local original = db.nameplates
    local native, padding = env.C_CVar, "8"
    env.C_CVar = setmetatable({
        GetCVar = function(key)
            if key == "nameplateDebuffPadding" then return padding end
            return native.GetCVar(key)
        end,
        SetCVar = function(key, value)
            if key == "nameplateDebuffPadding" then padding = tostring(value) end
        end,
    }, { __index = native })
    local oldWidth = Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta
    db.nameplates = { fontOverride = true, fontSize = 35, boldText = false }
    Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta = 159
    local bundle = assert(Suite.SuiteProfiles.Export())
    local blizzard = assert(Suite.SuiteProfiles.ExportModule("nameplates", { nameplateSections = { blizzard = true } }))
    padding = "2"
    db.nameplates = { fontOverride = true, fontSize = 21, boldText = true }
    Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta = 121
    assert(core.History.ClearHistory()) -- baseline after seeding both stores outside the menu
    local review = assert(W.ReviewImport(bundle))
    assert(review.after.core.nameplates.fontSize == 35, "full bundle lost the font before review")
    assert(W.CommitReview(review))
    assert(db.nameplates.fontSize == 35 and db.nameplates.boldText == false, "full review lost Core nameplate settings")
    assert(Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta == 159, "full review lost Suite nameplate settings")
    assert(padding == "8", "full review lost Blizzard nameplate settings")
    assert(core.History.Undo() and db.nameplates.fontSize == 21 and Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta == 121)
    assert(padding == "2", "undo left native nameplate overrides behind")
    assert(W.CommitReview(assert(W.ReviewImport(blizzard))))
    assert(padding == "8" and db.nameplates.fontSize == 21 and Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta == 121,
        "Blizzard-only review changed the MSUF font or Suite layout")
    assert(core.History.Undo() and padding == "2")
    env.C_CVar = native
    db.nameplates = original
    Suite.DB.suite.modules.nameplates.enemyHealthWidthDelta = oldWidth
    assert(core.History.ClearHistory())
end
local before = assert(W.Snapshot())
assert(before.providers.suiteSkin.suite.modules.nameplates, "full restore points include native skin settings")
assert(before.providers.suiteSkin.suite.modules.loot, "full restore points include deliberate automation settings")
assert(not before.core.suiteModules, "the full provider avoids duplicate module restoration")
local current = Suite.DB.suite.modules
local oldWidth = current.objectives.width
current.loot.quickLoot = not current.loot.quickLoot
current.objectives.width = oldWidth + 30
assert(W.ApplySnapshot(before, "Suite restore"))
assert(Suite.DB.suite.modules.objectives.width == oldWidth)
assert(Suite.DB.suite.modules.loot.quickLoot == before.providers.suiteSkin.suite.modules.loot.quickLoot)
local after = assert(W.Snapshot())
after.providers.suiteSkin.suite.modules.objectives.width = oldWidth + 40
local review = assert(W.ReviewSnapshot(after, "Suite review"))
assert(#review.changes > 0)
assert(W.CommitReview(review))
assert(Suite.DB.suite.modules.objectives.width == oldWidth + 40)
assert(core.History.Undo())
assert(Suite.DB.suite.modules.objectives.width == oldWidth, "Suite provider participates in one shared undo")
do
    local S, active, profiles = core.ProfileSync, env.MSUF_ActiveProfile, env.MSUF_GlobalDB.profiles
    profiles.Member = core.ProfileFields.CopySnapshot(profiles[active])
    assert(Suite.Database.Create("Member", true))
    assert(Suite.ProfileVariants.Register())
    local member = Suite.Database.GetProfile("Member").suite.modules.objectives
    assert(S.Replace({ { name = "Shared", members = { [active] = true, Member = true },
        modules = { ["suite:objectives"] = true }, exclude = {} } }))
    local point = assert(W.Snapshot())
    Suite.DB.suite.modules.objectives.width = oldWidth + 50
    assert(S.Flush() and member.width == oldWidth + 50, "a shared Suite edit did not sync")
    assert(W.CommitReview(assert(W.ReviewSnapshot(point, "Shared review"))))
    assert(S.Flush() and Suite.DB.suite.modules.objectives.width == oldWidth, "the reviewed Suite settings were not applied")
    assert(member.width == oldWidth + 50, "reviewed Suite settings overwrote a synced profile")
    assert(S.Replace({}))
end
local persisted, active = { accent = 1 }, "Default"
local fake = {
    Database = {
        GetActiveProfileName = function() return active end,
        SetProfile = function(_, value) persisted = value return true end,
        SetActiveProfile = function(name) active = name return true end,
        GetHistoryEpoch = function() return 0 end,
    },
}
Suite.SuiteProfiles.WorkbenchSkinEngine = function() return fake end
Suite.SuiteProfiles.WorkbenchSkinSnapshot = function() return Suite.CopyValue(persisted) end
local skinSnapshot = assert(W.Snapshot())
persisted.accent = 2
assert(W.ApplySnapshot(skinSnapshot, "Skin restore"))
assert(persisted.accent == 1)
-- Identical tracking-only raid patches have different meanings before and after the XP parent switch.
do
    local variants, db = core.ProfileVariants, env.MSUF_DB
    local step = Support.MigrationStep(suiteRoot, "NS.MigrateBlizzardBars")
    local point = assert(W.Snapshot())
    local provider = point.providers.suiteSkin
    local xp = provider.suite.modules.xpBar
    xp.hideBlizzard, xp.hideBlizzardTracking = false, false
    provider.edited.xpBar = { hideBlizzard = true, hideBlizzardTracking = true }
    point.core.profileVariants = { version = 1, entries = { { name = "Raid", conditions = { context = "raid" },
        patch = { { path = { "suiteModules", "xpBar", "hideBlizzardTracking" }, value = true } } } } }
    local function CheckRaid(hidden)
        assert(variants.Resolve(db, { location = "raid" }))
        assert(#db.profileVariants.entries[1].patch == (hidden and 2 or 1), "wrong number of restored switches")
        local bars = Suite.DB.suite.modules.xpBar
        assert(bars.hideBlizzard == hidden and bars.hideBlizzardTracking, "restored raid used the wrong XP switch")
        variants.Restore()
        assert(bars.hideBlizzard == false and bars.hideBlizzardTracking == false, "raid switches leaked into the base")
    end
    provider.suite.revision = step
    assert(W.ApplySnapshot(point, "New raid"))
    CheckRaid(false)
    assert(core.History.ClearHistory())
    provider.suite.revision = step - 1
    assert(W.ApplySnapshot(point, "Old raid"))
    CheckRaid(true)
    assert(#point.core.profileVariants.entries[1].patch == 1 and provider.suite.revision == step - 1, "restore edited the point")
    assert(core.History.Undo())
    CheckRaid(false)
    assert(core.History.Redo())
    CheckRaid(true)
end
-- Opening a previously inactive Suite profile may migrate its paired Core raid patch.
do
    local profiles = env.MSUF_GlobalDB.profiles
    local legacy = { general = {}, profileVariants = { version = 1, entries = { {
        name = "Raid", conditions = { context = "raid" }, patch = {
            { path = { "suiteModules", "xpBar", "hideBlizzard" }, value = false },
            { path = { "suiteModules", "xpBar", "hideBlizzardTracking" }, value = true },
        },
    } } } }
    profiles.Legacy = legacy
    assert(Suite.Database.Create("Legacy", true))
    local store = Suite.Database.GetProfile("Legacy").suite
    local step = Support.MigrationStep(suiteRoot, "NS.MigrateBlizzardBars")
    store.revision = step - 1
    local variants = core.ProfileVariants
    local excluded = assert(variants.BaseSnapshot(legacy, true, { suiteModules = true }))
    assert(not excluded.suiteModules and store.revision == step - 1, "excluded provider was opened")
    local copy = assert(variants.BaseSnapshot(legacy, true))
    local source = legacy.profileVariants.entries[1].patch
    local patch = copy.profileVariants.entries[1].patch
    assert(store.revision >= step and source[1].value == true and not legacy.suiteModules)
    assert(patch[1].value == true and patch[2].value == true, "copy lost the migrated XP switch")
    assert(patch ~= source and copy.suiteModules.xpBar ~= store.modules.xpBar, "copy retained a source reference")
end
print("profile_workbench_suite_smoke: full module state, review, undo and skin restoration passed")
