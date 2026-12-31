-- Older complete profiles keep explicit mana choices and manual castbar widths through upgrade/import.
local root, flavor = assert(arg[1]), assert(arg[2])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local function Copy(value) return assert(loadstring("return " .. H.Literal(value)))() end
local fixture = C.LoadSavedVariablesFixture(root, "tools/fixtures/profiles/sv/sv_forever_beta_rev17.lua")
local historical = fixture.MSUF_GlobalDB.profiles.Profile01
assert(historical and historical._msufProfileSchema == 600 and historical._msufDefaultsRevision == 17,
    "upgrade fixture must remain an actual pre-7.0 full profile")
local cases = {
    { "AbsentOff", false, false },
    { "StampedOff", false, false, true },
    { "FalseStampOff", false, false, false },
    { "AbsentOn", true, true },
    { "Missing" },
    { "StampedMissing", nil, nil, true },
    { "MixedMissing", false, nil, false },
    { "Mixed", true, false, true },
    { "Revision16", false, false, revision = 16 },
}
-- A manual width is stored as no width source. Earlier versions left the old "as wide as the unit frame" switch beside it.
local widthSwitches = {
    castbarPlayerMatchWidth = "castbarPlayerMatchUnitWidth", castbarTargetMatchWidth = "castbarTargetMatchUnitWidth",
    castbarFocusMatchWidth = "castbarFocusMatchUnitWidth", bossCastbarMatchWidth = "castbarBossMatchUnitWidth",
    arenaCastbarMatchWidth = "castbarArenaMatchUnitWidth",
}
local function Profile(row)
    local profile = Copy(historical)
    profile._msufDefaultsRevision = row.revision or 17
    for source, oldSwitch in pairs(widthSwitches) do profile.general[source], profile.general[oldSwitch] = nil, true end
    profile.general.castbarPlayerBarWidth = 321
    profile.bars.manaRegenPause, profile.bars.manaGainPulse = row[2], row[3]
    profile._msufForeverFiveSecondDefault_v1, profile._msufForeverManaTickDefault_v1 = row[4], row[4]
    profile.player.width, profile.player.nameOffsetX = 341, 0
    profile.player.showHP, profile.player.portraitEnabled = false, false
    profile.general.barBgOpacity = 0
    profile.retainedData = { enabled = false, zero = 0, empty = {}, text = "" }
    return profile
end
local function Load(saved)
    local world = C.NewWorld(root, flavor, "Upgrade-Realm")
    C.Login(world, saved or {})
    assert(world.core.Lifecycle.Bound, "login failed to bind")
    local errors = C.UnexpectedErrors({ world = world, flavor = flavor }, {})
    assert(#errors == 0, table.concat(errors, "; "))
    return world
end
-- A saved 7.0 profile can be as small as the values written during startup.
-- Even a previously fresh account and a new character must keep those values.
local function CheckFactoryBoundary()
    local function Small()
        return { _msufProfileSchema = 600, general = { showMinimapIcon = false, showGameMenuButton = false } }
    end
    local legacy = Load({ MSUF_DB = Small() }).env.MSUF_DB.general
    assert(legacy.showGameMenuButton == false and legacy.showMinimapIcon == false and not legacy._msufFactoryProfileApplied,
        "an existing standalone profile was treated as a temporary settings table")
    local saved = Load({ MSUF_GlobalDB = {
        profiles = { Default = Small(), Other = Small() },
        global = { firstLoad6 = { revision = 1, installKind = "fresh", status = "completed" } },
    } })
    local env = saved.env
    local detection = saved.core.FirstLoad6:GetDetection()
    assert(detection.installKind == "fresh" and detection.hadSavedState == true, "lost the distinction between setup and login")
    local function CheckSaved(stage)
        local g = env.MSUF_DB.general
        assert(g.showMinimapIcon == false and g.showGameMenuButton == false and not g._msufFactoryProfileApplied,
            stage .. ": factory settings replaced a stored profile")
    end
    CheckSaved("upgrade")
    local layouts = 0
    local function Fit(frame)
        layouts = layouts + 1
        local boss = Copy(frame.boss)
        boss.offsetX = -411
        return { boss = boss }
    end
    saved.core.SuiteLink.RegisterFactoryLayout(Fit, true)
    assert(layouts == 0, "Suite fitted an upgraded profile")
    assert(env.MSUF_SwitchProfile("Other"))
    CheckSaved("first switch")
    assert(env.MSUF_CreateProfile("New") and env.MSUF_SwitchProfile("New"))
    local profile = env.MSUF_DB
    assert(layouts == 1 and profile.boss.offsetX == -411, "new profile missed the Suite layout")
    local g = profile.general
    assert(g._msufFactoryProfileApplied and g.barMode == "class" and g.useClassColors and g.darkMode == false)
    assert(profile.player.width == 209 and profile.target.width == 209 and profile.gf_party.width == 156)
    assert(profile.player.healthColorMode ~= "DARK" and profile.gf_party.gfBarMode ~= "dark")
    g.barMode, g.useClassColors, g.darkMode = "dark", false, true
    profile.gf_party.gfBarMode = "dark"
    local again = Load({ MSUF_GlobalDB = Copy(env.MSUF_GlobalDB) }).env.MSUF_DB
    assert(again.general.barMode == "dark" and again.general.useClassColors == false and again.general.darkMode
        and again.gf_party.gfBarMode == "dark", "reload replaced the chosen dark mode")
    assert(env.MSUF_SwitchProfile("Default"))
    CheckSaved("return")
    assert(layouts == 1, "an existing profile was fitted on selection")
    assert(saved.core.PublicGlobals.MSUF_ResetProfile("Default"))
    assert(env.MSUF_DB.player.width == 209 and env.MSUF_DB.general.barMode == "class", "active reset lost the factory")
    assert(saved.core.PublicGlobals.MSUF_ResetProfile("Other") and env.MSUF_SwitchProfile("Other"))
    assert(env.MSUF_DB.player.width == 209 and env.MSUF_DB.general.barMode == "class", "inactive reset lost the factory")
    assert(layouts == 1, "reset ran the setup layout")
    local clean = Load()
    local boss = clean.env.MSUF_DB.boss
    clean.core.SuiteLink.RegisterFactoryLayout(Fit, true)
    assert(layouts == 2 and clean.env.MSUF_DB.boss == boss and boss.offsetX == -411, "fresh frame layout missing")
end
CheckFactoryBoundary()
local function CheckWidths(profile, stage)
    for source in pairs(widthSwitches) do
        assert(profile.general[source] == nil, ("%s: a castbar with a manual width follows the unit frame again (%s = %s)"):format(
            stage, source, tostring(profile.general[source])))
    end
    assert(profile.general.castbarPlayerBarWidth == 321, stage .. ": lost the manual castbar width")
end
local function Check(profile, row, stage)
    local function SameChoice(value, expected)
        if expected ~= nil then return value == expected end
        if flavor == "Forever" then return value == true end
        return value == nil or value == false
    end
    assert(SameChoice(profile.bars.manaRegenPause, row[2]), stage .. ": changed saved five-second-rule choice " .. row[1])
    assert(SameChoice(profile.bars.manaGainPulse, row[3]), stage .. ": changed saved mana-tick choice " .. row[1])
    assert(profile.player.width == 341 and profile.player.nameOffsetX == 0
        and profile.player.showHP == false and profile.player.portraitEnabled == false
        and profile.general.barBgOpacity == 0, stage .. ": changed other explicit settings")
    CheckWidths(profile, stage .. " of " .. row[1])
    if flavor == "Forever" then
        assert(profile._msufForeverFiveSecondDefault_v1 == true and profile._msufForeverManaTickDefault_v1 == true,
            stage .. ": missing settled migration stamps")
    end
end
local account = {
    profiles = {},
    char = { ["Upgrade-Realm"] = { activeProfile = "AbsentOff", specProfileMapVersion = 1,
        specProfileMap = { [1484] = "AbsentOff", [251] = "StampedOff" } },
        ["Other-Realm"] = { activeProfile = "Mixed", specProfileMapVersion = 1 } },
}
for _, row in ipairs(cases) do account.profiles[row[1]] = Profile(row) end
local original, bindings = H.Literal(account.profiles), H.Literal(account.char)
local fresh = Load()
assert(fresh.core.FirstLoad6:GetDetection().hadSavedState == false, "fresh installation misclassified")
local freshProfileBeforeChanges = H.Literal(fresh.env.MSUF_DB)
local factoryChanges, factoryWhy = fresh.core.ProfileWorkbench.Changes()
assert(factoryChanges, "fresh profile factory comparison failed: " .. tostring(factoryWhy))
assert(H.Literal(fresh.env.MSUF_DB) == freshProfileBeforeChanges,
    "factory comparison mutated the live fresh profile")
if #factoryChanges ~= 0 then
    local first = factoryChanges[1]
    error("an untouched factory profile reported " .. tostring(#factoryChanges) .. " changes; first="
        .. table.concat(first.path, ".") .. " factory=" .. tostring(first.default) .. " saved=" .. tostring(first.effective))
end
local world = Load({ MSUF_GlobalDB = Copy(account) })
local backup = assert(world.env.MSUF_GlobalDB._pre70ProfileBackup)
assert(H.Literal(backup.profiles) == original, "safety backup changed original old profiles")
local backupBytes = H.Literal(backup)
for pass = 1, 2 do
    assert(world.env.MSUF_ActiveProfile == "AbsentOff", "reload changed selected profile")
    assert(H.Literal(world.env.MSUF_GlobalDB.char) == bindings, "reload changed character/spec mapping")
    for _, row in ipairs(cases) do
        Check(world.env.MSUF_GlobalDB.profiles[row[1]], row, "inactive upgrade")
        assert(world.env.MSUF_SwitchProfile(row[1]))
        Check(world.env.MSUF_DB, row, "profile switch")
        assert(H.Literal(world.env.MSUF_DB.retainedData) == H.Literal(account.profiles[row[1]].retainedData),
            "upgrade changed extension data")
    end
    assert(world.env.MSUF_SwitchProfile("AbsentOff"))
    if pass == 1 then
        world:FireEvent("PLAYER_LOGOUT")
        world = Load({ MSUF_GlobalDB = Copy(world.env.MSUF_GlobalDB) })
        assert(H.Literal(world.env.MSUF_GlobalDB._pre70ProfileBackup) == backupBytes, "reload replaced safety copy")
    end
end
local imported = Load()
for index, row in ipairs(cases) do
    local text = H.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "all", payload = Profile(row) })
    local ok, why = imported.core.PublicGlobals.MSUF_ImportFromString(text)
    assert(ok, "old full import failed: " .. tostring(why))
    Check(imported.env.MSUF_DB, row, "import into current")
    ok, why = imported.core.PublicGlobals.MSUF_ImportIntoNewProfile("Imported " .. index, text)
    assert(ok, "old full new-profile import failed: " .. tostring(why))
    Check(imported.env.MSUF_DB, row, "import into new")
end
local castbars = H.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "castbar", payload = { general = Profile(cases[1]).general } })
assert(imported.core.PublicGlobals.MSUF_ImportFromString(castbars))
CheckWidths(imported.env.MSUF_DB, "import of the castbars only")
local workbench = imported.core.ProfileWorkbench
local saved = assert(workbench.Snapshot())
saved.core = Profile(cases[1])
assert(workbench.ApplySnapshot(saved, "Saved before the update"))
Check(imported.env.MSUF_DB, cases[1], "restored version")
local standalone = Load({ MSUF_DB = Profile(cases[1]) })
Check(standalone.env.MSUF_DB, cases[1], "standalone SavedVariable")
-- Syncing Castbars into an inactive pre-migration profile must run the same
-- real binding migration as switching it first, so the copied offset is not
-- converted a second time on the later switch.
do
    local syncWorld = Load()
    local activeName, active = syncWorld.env.MSUF_ActiveProfile, syncWorld.env.MSUF_DB
    local legacy = Copy(historical)
    legacy.general._msufBossCastbarPhysicalEdgeAnchor_v1 = nil
    legacy.general.bossCastbarOffsetY = -54
    syncWorld.env.MSUF_GlobalDB.profiles.Legacy = legacy
    local sync = syncWorld.core.ProfileSync
    assert(sync.Replace({ { name = "Castbars", members = { [activeName] = true, Legacy = true }, modules = { castbars = true } } }))
    sync.Activate(true)
    active.general.bossCastbarOffsetY = -13
    assert(sync.Flush(), "profile sync into a pre-migration member failed")
    assert(legacy.general._msufBossCastbarPhysicalEdgeAnchor_v1 == true
        and legacy.general.bossCastbarOffsetY == -13,
        ("sync did not normalize the old member before copying its castbar offset: %s/%s"):format(
            tostring(legacy.general._msufBossCastbarPhysicalEdgeAnchor_v1), tostring(legacy.general.bossCastbarOffsetY)))
    assert(syncWorld.env.MSUF_SwitchProfile("Legacy"))
    assert(syncWorld.env.MSUF_DB.general.bossCastbarOffsetY == -13,
        "switch re-applied the legacy boss castbar conversion after sync")
end
for _, checked in ipairs({ world, imported, standalone }) do
    local errors = C.UnexpectedErrors({ world = checked, flavor = flavor }, {})
    assert(#errors == 0, table.concat(errors, "; "))
end
local fresh = Load()
if flavor == "Forever" then
    assert(fresh.env.MSUF_DB.bars.manaRegenPause == true and fresh.env.MSUF_DB.bars.manaGainPulse == true,
        "fresh Forever login lost its current mana defaults")
    assert(fresh.env.MSUF_CreateProfile("Created"))
    assert(fresh.env.MSUF_GlobalDB.profiles.Created.bars.manaRegenPause == true
        and fresh.env.MSUF_GlobalDB.profiles.Created.bars.manaGainPulse == true,
        "new Forever factory profile lost its current mana defaults")
end
-- Only a saved bars switch can override the older general border setting.
local function CheckOutline(kind, legacy, bars, expected)
    local payload = { general = { useBarBorder = legacy, barBorderStyle = "THICK" }, bars = bars }
    local text = H.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = kind, payload = payload })
    assert(fresh.core.PublicGlobals.MSUF_ImportFromString(text))
    local db = fresh.env.MSUF_DB
    local border = fresh.core.UF.Config.CompileSpec("player", {}, false, db).border
    assert(db.bars.barOutlineThickness == expected and border.thickness == expected,
        kind .. " migrated border width to " .. tostring(db.bars.barOutlineThickness) .. " instead of " .. expected)
    assert(border.enabled == (expected > 0))
end
assert(fresh.env.MSUF_DB.bars.barOutlineThickness == 1)
CheckOutline("all", false, {}, 0)
assert(fresh.env.MSUF_DB.bars.showBarBorder == true, "the width slider must be able to restore the outline")
CheckOutline("all", false, { showBarBorder = true }, 3)
CheckOutline("unitframe", false, { barOutlineThickness = 5 }, 5)
CheckOutline("unitframe", false, nil, 5)
CheckOutline("unitframe", false, { powerBarHeight = 6 }, 0)
CheckOutline("all", true, { showBarBorder = false }, 0)
CheckOutline("all", true, { barOutlineThickness = 0 }, 0)
assert(#C.Errors(fresh) == 0)
print("PASS profile_65_upgrade_smoke " .. flavor .. ": 9 historical states, active/inactive, import, restore, switch, reload and fresh defaults")
