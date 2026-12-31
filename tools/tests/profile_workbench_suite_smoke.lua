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
-- The client's error boundary; catching: an error ends its own call only, as there.
local securecall, catching = env.securecallfunction or function(run, ...) return run(...) end, false
env.securecallfunction = function(run, ...)
    if not catching then return securecall(run, ...) end
    local results = { pcall(run, ...) }
    if results[1] then return unpack(results, 2, table.maxn(results)) end
end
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
do -- The optional skin can be enabled but fail to load. Core-only work must still be possible.
    local P, profiles = core.PublicGlobals, Suite.SuiteProfiles
    local addons, skin, owner = Suite.Client.AddOnEnabled, Suite.Skin.EnsureEngine, env.MSUFSuite
    env.MSUFSuite = Suite
    local previous, width = env.MSUF_ActiveProfile, env.MSUF_DB.player.width
    local text = assert(P.MSUF_ExportSelectionToString("all"))
    local chat = assert(profiles.ExportModule("chat"))
    Suite.Client.AddOnEnabled = function(id) return id == "MSUF_Suite_Skin" or addons(id) end
    Suite.Skin.EnsureEngine = function() return false, "LOAD_FAILED" end
    local point, why = W.Checkpoint("Full backup")
    assert(not point and why == "Skin engine unavailable", "a manual backup silently omitted a skin")
    assert(not profiles.Export() and not profiles.SaveAs("Partial"), "an incomplete full profile was accepted")
    assert(P.MSUF_ImportIntoNewProfile("Frames only", text))
    assert(env.MSUF_ActiveProfile == "Frames only" and Suite.Database.GetActiveProfileName() == "Frames only")
    env.MSUF_DB.player.width = width + 15
    local review = assert(W.ReviewImport(text))
    assert(W.CommitReview(review))
    assert(env.MSUF_DB.player.width == width, "review did not apply frames")
    assert(W.Restore(W.Points(true)[1].id) and env.MSUF_DB.player.width == width + 15, "skinless undo lost frames")
    assert(P.MSUF_ImportFromString(text) and env.MSUF_DB.player.width == width)
    assert(profiles.ImportModule(chat))
    assert(P.MSUF_SwitchProfile(previous))
    assert(P.MSUF_DeleteProfile("Frames only"))
    Suite.Client.AddOnEnabled, Suite.Skin.EnsureEngine, env.MSUFSuite = addons, skin, owner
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
-- MSUF frames imported into a new profile (the menu's button and the one-step API) keep the player's Suite modules
-- and Skin; the profile they come from stays as it was. A profile created by hand still starts from the factory.
do
    local DB, skins = Suite.Database, {}
    local engine = { addonName = "MSUF_Suite_Skin", ProfileIO = {
        ExportProfile = function() return "MSKIN1:" .. skins[DB.GetActiveProfileName()].accent end,
        PrepareProfile = function(text) return { accent = text:match("^MSKIN1:(.+)$") } end,
    }, Database = {
        GetHistoryEpoch = function() return 0 end,
        GetProfile = function(name) return skins[name] end,
        CreateProfile = function(name) skins[name] = { accent = "factory" } return true end,
        SetProfile = function(name, value) skins[name] = value return true end,
        DeleteProfile = function(name) skins[name] = nil return true end,
        GetActiveProfileName = function() return DB.GetActiveProfileName() end,
        SetActiveProfile = function() return true end,
        CanActivate = function() return true end,
    } }
    local skinOwner, suiteOwner = env.MapkoSkin, env.MSUFSuite
    env.MapkoSkin, env.MSUFSuite = engine, Suite
    local M, home = mw.M, env.MSUF_ActiveProfile
    assert(DB.GetActiveProfileName() == home, "the Suite did not follow the active profile")
    skins[home] = { accent = "mine" }
    local chat, minimap = Suite.DB.suite.modules.chat, Suite.DB.suite.modules.minimap
    chat.enabled, minimap.enabled = false, false
    local harness = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
    local width = env.MSUF_DB.player.width + 19
    local text = harness.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "unitframe", payload = { player = { width = width } } })
    local function Check(name, way)
        assert(env.MSUF_ActiveProfile == name and env.MSUF_DB.player.width == width, way .. ": frames were not imported")
        assert(DB.GetActiveProfileName() == name, way .. ": the Suite did not follow")
        local modules = Suite.DB.suite.modules
        assert(modules.chat.enabled == false and modules.minimap.enabled == false, way .. ": Suite modules fell back to the factory")
        assert(skins[name].accent == "mine" and skins[name] ~= skins[home], way .. ": the Skin fell back to the factory")
        modules.chat.enabled, skins[name].accent = true, "other"
        assert(env.MSUF_SwitchProfile(home) ~= false and env.MSUF_ActiveProfile == home, way .. ": could not return")
        modules = Suite.DB.suite.modules
        assert(modules.chat.enabled == false and modules.minimap.enabled == false and skins[home].accent == "mine"
            and env.MSUF_DB.player.width ~= width, way .. ": the import changed the profile it started from")
    end
    assert(core.MSUF_ImportIntoNewProfile("One step", text))
    Check("One step", "one-step import")

    local function Drain()
        for _ = 1, 60 do
            if #mw.world.widgets.timers == 0 then return end
            mw:RunTimers(1000)
        end
        error("menu timers did not settle")
    end
    assert(mw:Select("profiles") ~= false)
    Drain()
    local section = M.cache.profiles.sections.profiles_io
    assert(M.Widgets.FocusCollapsibleSection(section) and M.Widgets.EnsureSectionContent(section))
    Drain()
    local function Control(suffix)
        for _, widget in ipairs(M.cache.profiles.searchWidgets or {}) do
            local record = widget._msuf2RuntimeControlRecord
            if record and record.controlId:sub(-#suffix) == suffix then return widget end
        end
        error("the menu has no control " .. suffix)
    end
    M.ShowPrompt = function() end
    -- The export picker and the text being imported are independent.
    -- Switching the pasted text must update the scope before the click.
    do
        local box, button = Control("import.export.buffer"), Control("import.execute")
        local picker = M.profileExportKind
        M.profileExportKind, M.profileImportCreateNew = "suite_all", true
        local frames = assert(env.MSUF_Profiles_ExportSelectionToString("all"))
        local function Paste(value)
            box:SetText(value)
            box:GetScript("OnTextChanged")(box, true)
            return button._msuf2SearchTooltipBody or ""
        end
        assert(Paste(frames):find("MSUF only", 1, true), "a Core import looks like a complete Suite transfer")
        M.profileExportKind = "all"
        assert(Paste(assert(Suite.SuiteProfiles.Export())):find("MSUF + Suite", 1, true), "the import kept the Core label")
        M.profileImportCreateNew = false
        local warning = Paste(frames)
        assert(warning:find("MSUF only", 1, true) and warning:find("active profile", 1, true),
            "the import scope replaced the overwrite warning")
        assert(not Paste(""):find("MSUF only", 1, true), "an empty input kept the import scope")
        M.profileExportKind = picker
    end
    M.profileImportCreateNew, M.profileImportString = true, text
    Control("import.new.profile.name"):SetText("Menu")
    Control("import.export.buffer"):SetText(text)
    local button = Control("import.execute")
    button:GetScript("OnClick")(button)
    Drain()
    Check("Menu", "menu import")

    do -- A created copy can exist even though activation failed.
        local management = M.cache.profiles.sections.profiles_management
        assert(M.Widgets.FocusCollapsibleSection(management) and M.Widgets.EnsureSectionContent(management))
        Drain()
        local switch, prompt, feedback = env.MSUF_SwitchProfile, M.ShowPrompt, M.ShowStatusFeedback
        local notified, warned
        M.ShowPrompt = function(id) notified = id end
        M.ShowStatusFeedback = function(_, level) if level == "danger" then warned = true end end
        env.MSUF_SwitchProfile = function() return false, "refused" end
        local function Submit(action, name)
            local edit, submit = Control("draft.create.copy.name"), Control(action)
            edit:SetText(name)
            submit:GetScript("OnClick")(submit)
            Drain()
            return edit
        end
        local draft = Submit("profile.copy.current", "Inactive copy")
        assert(env.MSUF_GlobalDB.profiles["Inactive copy"] and env.MSUF_ActiveProfile == home)
        assert(warned and not notified and draft:GetText() == "Inactive copy", "copy reported a failed switch as success")
        env.MSUF_SwitchProfile = switch
        Submit("profile.create", "Activated")
        assert(env.MSUF_ActiveProfile == "Activated" and notified == "MSUF2_PROFILE_SWITCH_RELOAD",
            "creating a profile did not offer to reload the newly active settings")
        M.ShowPrompt, M.ShowStatusFeedback = prompt, feedback
        assert(switch(home) ~= false)
        Drain()
    end

    -- The setup reads a text part by part before it becomes a profile: what it shows is what the import makes, a broken
    -- text never reaches the picture, and nothing is saved.
    local function Read(payload, kind)
        local reading = assert(Suite.SuiteProfiles.BeginReading(env.MSUF_EncodeCompactTable({ addon = "MSUF", fmt = 2, schema = 600,
            kind = kind, profile = "Friend", payload = payload }, "MSUF3"), "Unused"))
        local steps, done, found, reason = 0, nil, nil, nil
        repeat
            done, found, reason = reading:Step()
            steps = steps + 1
        until done
        assert(env.MSUF_ActiveProfile == home and not env.MSUF_GlobalDB.profiles.Unused and not env.MSUF_GlobalDB.profiles.Friend,
            "reading a text made or changed a profile")
        return found, reason, steps
    end
    local found, _, steps = Read({ player = { width = width } }, "unitframe")
    assert(found.kind == "frames" and found.part and found.name == "Friend" and steps == 4, "a text of unit frames is not read as one")
    local made = env.MSUF_GlobalDB.profiles.Menu
    assert(found.frames.player.width == width and found.frames.target.height == (made.target.height or found.frames.target.height)
        and type(found.frames.general) == "table", "the picture is not what the import makes")
    for kind, payload in pairs({ groupframe = { pet = 123 }, unitframe = { player = 5 }, all = { target = "x", general = 1 } }) do
        local broken, why = Read(payload, kind)
        assert(broken and type(broken.frames.pet) ~= "number" and type(broken.frames.player) == "table"
            and type(broken.frames.target) == "table" and type(broken.frames.general) == "table" or not broken and why,
            kind .. ": broken settings reached the picture")
    end
    assert(core.ProfileImportReview.BeginImport("MSUF3:broken", "Unused"):Preview() == nil, "an unread text has a preview")
    -- MSUF's older texts are a plain Lua table: the setup takes what the Profiles page takes.
    for _, old in ipairs({ text, "-- Saved settings\n" .. text, "return -- mine\n" .. text }) do
        local plain, done, seen = assert(Suite.SuiteProfiles.BeginReading(old, "Unused")), nil, nil
        repeat done, seen = plain:Step() until done
        assert(seen and seen.kind == "frames" and seen.frames.player.width == width, "the setup refuses an older text: " .. old:sub(1, 24))
    end

    -- A copy on this account never moves Blizzard's frames: its text leaves Blizzard's Edit Mode layout out, although
    -- the player's own export brings it while the switch of the Profiles page is on.
    core.PublicGlobals.MSUF_Profiles_SetExportBlizzardEditMode(true)
    env.MSUF_DB.general.blizzardEditModeSnapshot = { layout = "mine" }
    local export, texts = env.MSUF_Profiles_ExportSelectionToString, {}
    env.MSUF_Profiles_ExportSelectionToString = function(...)
        texts[#texts + 1] = export(...)
        return texts[#texts]
    end
    local function Layout() return env.MSUF_TryDecodeCompactString(table.remove(texts)).msuf6.payload.general.blizzardEditModeSnapshot end
    env.MSUF_Profiles_ExportSelectionToString("all")
    assert(Layout().layout == "mine", "the player's export lost Blizzard's layout")
    -- Its variants stay in it too: the page's switches are about texts the player shares or gets.
    assert(core.ProfileVariants.Replace(env.MSUF_DB, { version = 1, entries = { { name = "Wide",
        conditions = { context = "raid" }, patch = { { path = { "player", "width" }, value = 321 } } } } }))
    local function Variant() return env.MSUF_DB.profileVariants and env.MSUF_DB.profileVariants.entries[1] end
    local share, take = core.PublicGlobals.MSUF_Profiles_SetExportVariants, core.PublicGlobals.MSUF_Profiles_SetImportVariants
    share(false) take(false)
    assert(mw.world:LoadFile(suiteRoot .. "/MSUF_Suite/Core/InstallerFrameColors.lua", "MSUF_Suite", Suite))
    assert(env.MSUF_TryDecodeCompactString(assert(export("all"))).msuf6.payload.profileVariants == nil, "a shared text has the variants")
    local module = assert(Suite.SuiteProfiles.ExportModule("chat"))
    for way, copy in pairs({ ["save as"] = function() return Suite.SuiteProfiles.SaveAs("Copy") end,
        ["one module"] = function() return Suite.SuiteProfiles.ImportModuleIntoNew("Module", module) end,
        ["one module in steps"] = function()
            local job, done, ok, why = assert(Suite.SuiteProfiles.BeginImport(module, "Steps")), nil, nil, nil
            repeat done, ok, why = job:Step() until done
            return ok, why
        end,
        ["the setup with its own colors"] = function()
            return Suite.SuiteProfiles.InstallSuiteFactory(home, Suite.CopyValue(Suite.DB), nil, nil, nil,
                { colorProfileName = "Colors", frameColors = { unit = "class" } })
        end }) do
        assert(copy())
        assert(#texts == 1 and Layout() == nil, way .. " carries Blizzard's Edit Mode layout")
        assert(Variant() and Variant().name == "Wide", way .. " lost the variants of the profile")
        assert(env.MSUF_SwitchProfile(home) ~= false)
    end
    -- Only the code that made a copy knows it as one: a text that calls itself a copy is someone else's text.
    share(true)
    local claims = assert(env.MSUF_TryDecodeCompactString(assert(export("all"))))
    claims.copy, claims.msuf6.copy = true, true
    assert(claims.msuf6.payload.profileVariants.entries[1].name == "Wide", "fixture: the shared text has no variants")
    assert(core.MSUF_ImportIntoNewProfile("Claims", env.MSUF_EncodeCompactTable(claims, "MSUF3")))
    assert(Variant() == nil, "a text that calls itself a copy brought its variants along")
    assert(env.MSUF_SwitchProfile(home) ~= false)
    take(true)
    assert(core.ProfileVariants.Replace(env.MSUF_DB, { version = 1, entries = {} }))
    env.MSUF_Profiles_ExportSelectionToString = export
    core.PublicGlobals.MSUF_Profiles_SetExportBlizzardEditMode(false)
    env.MSUF_DB.general.blizzardEditModeSnapshot = nil

    -- A Skin that refuses the new profile, or fails while it takes it, leaves none of the three behind.
    local database, reports = engine.Database, core.RunEach
    core.RunEach = function(list, run, ...) for key, value in pairs(list) do pcall(run, key, value, ...) end end
    catching = true
    local set, firstLoads = database.SetProfile, 0
    local complete = core.FirstLoad6.CompleteProfileImport
    core.FirstLoad6.CompleteProfileImport = function() firstLoads = firstLoads + 1 return true end
    local names = 0
    for _ in pairs(env.MSUF_GlobalDB.profiles) do names = names + 1 end
    for how, refuse in pairs({ refuses = function() return false, "refused" end, fails = function() error("broken") end }) do
        database.SetProfile = function(profile, value)
            if profile == "Refused" then return refuse() end
            return set(profile, value)
        end
        for way, import in pairs({
            ["one step"] = function() return core.MSUF_ImportIntoNewProfile("Refused", text) end,
            ["one module"] = function() return Suite.SuiteProfiles.ImportModuleIntoNew("Refused", module) end,
            copy = function() return core.PublicGlobals.MSUF_CopyProfile(home, "Refused") end }) do
            local ok, why = import()
            local left = 0
            for _ in pairs(env.MSUF_GlobalDB.profiles) do left = left + 1 end
            assert(not ok and why, way .. ": a Skin that " .. how .. " did not refuse the profile")
            assert(env.MSUF_ActiveProfile == home and DB.GetActiveProfileName() == home and left == names
                and not DB.HasProfile("Refused") and not skins.Refused and firstLoads == 0,
                way .. ": a Skin that " .. how .. " left a part of the profile behind or ended the first start")
        end
    end
    database.SetProfile = set
    -- Once the profile is in use, an error while the history restarts is no failed import.
    local restart = Suite.HostBridge.RestartHistory
    Suite.HostBridge.RestartHistory = function() error("broken") end
    local ok = Suite.SuiteProfiles.ImportModuleIntoNew("Kept", module)
    Suite.HostBridge.RestartHistory = restart
    assert(ok == true and env.MSUF_ActiveProfile == "Kept" and DB.GetActiveProfileName() == "Kept",
        "an import that is in use was reported as failed")
    assert(env.MSUF_SwitchProfile(home) ~= false)
    core.FirstLoad6.CompleteProfileImport = complete
    core.RunEach, catching = reports, false

    -- Frames imported through the setup keep the notes beside the Suite's settings too, like the menu's import.
    local states = { nameplates = { edited = { enemyLevelX = true }, beforeClassic = { enemyLevelX = -6 } } }
    Suite.DB.suite.moduleState = states
    local job, done, imported, why = assert(Suite.SuiteProfiles.BeginImport(env.MSUF_EncodeCompactTable({ addon = "MSUF", fmt = 2,
        schema = 600, kind = "unitframe", payload = { player = { width = width } } }, "MSUF3"), "Setup")), nil, nil, nil
    repeat done, imported, why = job:Step() until done
    assert(imported and DB.GetActiveProfileName() == "Setup", why)
    local notes = Suite.DB.suite.moduleState
    notes = notes and notes.nameplates
    assert(notes and notes ~= states.nameplates and notes.edited.enemyLevelX == true and notes.beforeClassic.enemyLevelX == -6,
        "frames imported through the setup lost the notes of the modules")
    assert(env.MSUF_SwitchProfile(home) ~= false)
    Suite.DB.suite.moduleState = nil

    -- A setup or an import that is taken back leaves the restore points as they were, the oldest included.
    local function Labels()
        local labels = {}
        for i, point in ipairs(W.Points(true)) do labels[i] = point.label end
        return table.concat(labels, "|")
    end
    local function Refused() return false, "refused" end
    env.MSUF_GlobalDB.global.profileWorkbench = nil
    assert(not Suite.SuiteProfiles.InstallSuiteFactory(home, Suite.CopyValue(Suite.DB), nil, nil, Refused))
    assert(Labels() == "", "a setup that was taken back left its restore point")
    for i = 1, 12 do assert(W.Checkpoint("Working " .. i)) end
    local labels, apply = Labels(), Suite.Suite.SetMany
    assert(not Suite.SuiteProfiles.InstallSuiteFactory(home, Suite.CopyValue(Suite.DB), nil, nil, Refused))
    assert(Labels() == labels, "a setup that was taken back changed the restore points")
    local before = Suite.ProfileVariants.BeforeMutation
    Suite.ProfileVariants.BeforeMutation = Refused
    assert(not Suite.SuiteProfiles.InstallSuiteFactory(home, Suite.CopyValue(Suite.DB)) and not Suite.SuiteProfiles.ImportModule(module))
    Suite.ProfileVariants.BeforeMutation = before
    assert(Labels() == labels, "a refused change changed the restore points")
    local refuse = true
    Suite.Suite.SetMany = function(...)
        if refuse then refuse = false return false, "refused" end
        return apply(...)
    end
    assert(not Suite.SuiteProfiles.ImportModule(module) and not refuse)
    Suite.Suite.SetMany = apply
    assert(Labels() == labels, "a module import that was taken back changed the restore points")
    database.SetProfile = function(name, value)
        if value.accent == "new" then return false, "refused" end
        return set(name, value)
    end
    assert(not Suite.SuiteProfiles.ImportModule("MSKIN1:new") and skins[home].accent == "mine")
    database.SetProfile = set
    assert(Labels() == labels, "a skin import that was taken back changed the restore points")
    -- Unless a part did not come back: then the restore point is the only way there.
    local enabled = Suite.Client.AddOnEnabled
    Suite.Client.AddOnEnabled = function(name) return name == "MSUF_Suite_Skin" or enabled(name) end
    database.SetProfile = function(name, value)
        if value.accent == "mine" then return false, "refused" end
        return set(name, value)
    end
    assert(not Suite.SuiteProfiles.InstallSuiteFactory(home, Suite.CopyValue(Suite.DB), "MSKIN1:new", nil, Refused, { preserveSkinLayout = true }))
    assert(skins[home].accent == "new" and Labels():find("Before Suite setup", 1, true), "a skin that stayed changed lost its restore point")
    Suite.Client.AddOnEnabled, database.SetProfile = enabled, set
    skins[home] = { accent = "mine" }

    -- Modules that did not follow the last switch: the restore point still holds the settings the setup replaces.
    local own = Suite.DB.suite.modules.objectives.width
    assert(Suite.SuiteProfiles.SaveAs("Behind"))
    Suite.DB.suite.modules.objectives.width = own + 5
    assert(env.MSUF_SwitchProfile(home) ~= false and DB.Activate("Behind") and env.MSUF_ActiveProfile == home)
    local replaced = Suite.CopyValue(Suite.DB)
    replaced.suite.modules.objectives.width = own + 9
    assert(Suite.SuiteProfiles.InstallSuiteFactory(home, replaced))
    assert(DB.GetActiveProfileName() == home and Suite.DB.suite.modules.objectives.width == own + 9)
    assert(W.Restore(W.Points(true)[1].id))
    assert(DB.GetActiveProfileName() == home and Suite.DB.suite.modules.objectives.width == own,
        "the restore point of a setup brought the settings of another profile: " .. Suite.DB.suite.modules.objectives.width .. " / " .. own)

    -- MSUF profiles with names the Suite cannot store keep the Suite settings that were active before them.
    local long = ("L"):rep(90)
    env.MSUF_GlobalDB.profiles[long] = core.ProfileFields.CopySnapshot(env.MSUF_GlobalDB.profiles[home])
    assert(env.MSUF_SwitchProfile(long) ~= false and env.MSUF_ActiveProfile == long and DB.GetActiveProfileName() == home,
        "fixture: the Suite followed a name it cannot store")
    assert(core.MSUF_ImportIntoNewProfile("From a long name", text) and DB.GetActiveProfileName() == "From a long name")
    assert(Suite.DB.suite.modules.chat.enabled == false and skins["From a long name"].accent == "mine",
        "frames imported beside a profile the Suite cannot store lost the modules or the Skin in use")
    assert(env.MSUF_SwitchProfile(home) ~= false)

    assert(env.MSUF_CreateProfile("Fresh"))
    assert(DB.GetProfile("Fresh").suite.modules.chat.enabled ~= false and skins.Fresh.accent == "factory",
        "a new profile did not start from the factory")
    chat = Suite.DB.suite.modules
    chat.chat.enabled, chat.minimap.enabled = true, true
    env.MapkoSkin, env.MSUFSuite = skinOwner, suiteOwner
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
