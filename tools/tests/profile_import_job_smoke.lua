-- Real core graphs: staged import matches the synchronous API and does not
-- publish candidate data between frames. The frozen corpus pins old outcomes.
local root, flavor = assert(arg[1]):gsub("\\", "/"), assert(arg[2])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local function World()
    local world = C.NewWorld(root, flavor, "Tester-Realm")
    C.Login(world, {})
    return world
end
local function Fixture(id)
    return C.ReadImportFixture(root, "tools/fixtures/profiles/imports/" .. id .. ".txt")
end
-- Startup and minimap preferences stay local even for older Unit frames strings.
do
    local source, target = World(), World()
    local send, receive = source.core.PublicGlobals, target.core.PublicGlobals
    local g = target.env.MSUF_DB.general
    g.versionCheckEnabled, g.showWelcomeMessage, g.showGameMenuButton = false, false, false
    assert(receive.MSUF_SetMinimapIconPosition(74))
    receive.MSUF_SetMinimapIconEnabled(false)
    local function CheckLocal(profile)
        local general = profile.general
        assert(general.versionCheckEnabled == false, "lost the version sharing opt-out")
        assert(general.showWelcomeMessage == false and general.showGameMenuButton == false)
        assert(general.showMinimapIcon == false and general.minimapIconDB.hide == true
            and general.minimapIconDB.minimapPos == 74, "lost the hidden minimap button or its position")
    end
    local function ImportFrames(text, width)
        local job = assert(target.core.HostAPI.Profiles_BeginImport(text))
        while job.phase ~= "apply" do assert(not job:Step()) end
        assert(select(2, job:Step()))
        assert(target.env.MSUF_DB.player.width == width)
        CheckLocal(target.env.MSUF_DB)
    end
    source.env.MSUF_DB.player.width = 231
    ImportFrames(assert(send.MSUF_ExportSelectionToString("unitframe")), 231)
    ImportFrames(H.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "unitframe",
        payload = { player = { width = 232 }, general = { versionCheckEnabled = true, showWelcomeMessage = true,
            showMinimapIcon = true, minimapIconDB = { hide = false, minimapPos = 220 } } } }), 232)

    local frames = assert(receive.MSUF_TryDecodeCompactString(receive.MSUF_ExportSelectionToString("unitframe")))
    for _, key in ipairs({ "versionCheckEnabled", "showWelcomeMessage", "showMinimapIcon", "minimapIconDB" }) do
        assert(frames.payload.general[key] == nil, "Unit frames exported " .. key)
        assert(not target.core.ProfileSync.Owner({ "general", key }), "Unit frames sync owns " .. key)
    end
    assert(send.MSUF_ImportFromString(receive.MSUF_ExportSelectionToString("all")))
    CheckLocal(source.env.MSUF_DB)
end
-- An older profile can own the name format without any length or shadow fields.
if flavor == "Mainline" then
    local w = World()
    local api, config, db = w.core.PublicGlobals, w.core.UF.Config, w.env.MSUF_DB
    db.general.nameFormat, db.general.shortenNameMaxChars = "CUT", 11
    db.target = { width = 253, fontOverride = true, nameFormat = "FULL" }
    db.focus = { width = 253, fontOverride = true, nameFormat = "ABBREV" }
    db.pet = { width = 253, fontOverride = false, nameFormat = "FULL" }
    db.targettarget = { width = 253, fontOverride = true, nameFormat = "FULL", fontStyle = { nameFormat = false } }
    db.gf_party = { fontOverride = true, nameFormat = "ABBREV" }
    db.gf_raid = { nameFormat = "FULL", nameMaxChars = 0, nameNoEllipsis = false }
    db.gf_mythicraid = { nameFormat = "ABBREV" }
    local text = assert(api.MSUF_ExportSelectionToString("all"))
    assert(api.MSUF_ImportIntoNewProfile("Name formats", text))
    db = w.env.MSUF_DB
    config.Refresh()
    local function Name(unit)
        local s = config.GetSpec(unit).text
        return w.core.UFText.FormatName({}, "Alexandriana Brightwhisper", s.nameFormat,
            s.nameShortenMax, s.nameShortenDots, s.nameShortenSide)
    end
    assert(db.target.fontOverride == true and Name("target") == "Alexandriana Brightwhisper", "lost FULL on import")
    assert(db.focus.fontOverride == true and Name("focus") == "A. Brightwhisper", "lost ABBREV on import")
    assert(db.gf_party.fontOverride == true and db.gf_party.nameFormat == "ABBREV", "lost party format on repair")
    for _, key in ipairs({ "gf_raid", "gf_mythicraid" }) do
        local group = db[key]
        assert(not group.fontOverride and not w.core.UF.FontKeyOwned(group, "nameFormat"), key .. " activated an unowned format on repair")
    end
    assert(db.pet.fontOverride == false and config.GetSpec("pet").text.nameFormat == "CUT")
    assert(db.targettarget.fontStyle.nameFormat == false and config.GetSpec("targettarget").text.nameFormat == "CUT")
end
-- Missing details follow the shared CUT, even with a saved style or a mask on an empty field.
if flavor == "Mainline" then
    local w = World()
    local api, gf, config = w.core.PublicGlobals, w.core.GF, w.core.UF.Config
    local db, home = w.env.MSUF_DB, w.env.MSUF_ActiveProfile
    db.general.nameFormat, db.general.shortenNameMaxChars = "CUT", 11
    db.general.shortenNameClipSide, db.general.shortenNameShowDots = "LEFT", false
    db.gf_party = { fontOverride = true, nameFormat = "ABBREV_CUT", nameMaxChars = 0, nameNoEllipsis = false }
    db.gf_raid = { fontOverride = true, nameFormat = "CUT", nameMaxChars = 17, nameClipSide = "RIGHT", nameNoEllipsis = true }
    db.focustarget = { width = 315, fontTextAlpha = .7, nameClipSide = "RIGHT", nameNoEllipsis = false,
        fontStyle = { fontTextAlpha = true, nameClipSide = false, nameNoEllipsis = false,
            shortenNameClipSide = true, shortenNameShowDots = true } }
    local failures = {}
    local function Check(stage)
        db = w.env.MSUF_DB
        local function Text(kind)
            return gf.CompileSpecFromConf(kind, db["gf_" .. kind], 5, db.general, db).text
        end
        local mythic, party, raid = Text("mythicraid"), Text("party"), Text("raid")
        local saved = db.gf_mythicraid
        if mythic.nameFormat ~= "CUT" or mythic.nameShortenMax ~= 11 or mythic.nameShortenDots ~= false
            or mythic.nameShortenSide ~= "LEFT" or saved.nameMaxChars ~= nil or saved.nameClipSide ~= nil
            or saved.nameNoEllipsis ~= nil then
            failures[#failures + 1] = stage .. " filled missing inherited group CUT details"
        end
        assert(party.nameFormat == "ABBREV_CUT" and party.nameShortenMax == 0 and party.nameShortenDots == true,
            stage .. " lost saved zero or false")
        assert(raid.nameShortenMax == 17 and raid.nameShortenSide == "RIGHT" and raid.nameShortenDots == false,
            stage .. " changed explicit raid details")
        config.Refresh()
        local spec = config.GetSpec("focustarget").text
        if spec.nameShortenSide ~= "LEFT" or spec.nameShortenDots ~= false then
            failures[#failures + 1] = stage .. " copied a disabled alias into an owned unit field"
        end
    end
    local function Exercise(name, group)
        db.gf_mythicraid = group
        Check("before repair")
        gf.RepairGroupDB(db)
        Check("after repair")
        assert(api.MSUF_ImportIntoNewProfile(name, assert(api.MSUF_ExportSelectionToString("all"))))
        Check("first import")
        assert(api.MSUF_ImportFromString(assert(api.MSUF_ExportSelectionToString("all"))))
        Check("second import")
        assert(api.MSUF_SwitchProfile(home) and api.MSUF_SwitchProfile(name))
        Check("switch back")
        assert(db.gf_mythicraid.fontOverride == group.fontOverride, "import changed the group switch")
    end
    Exercise("Sparse names", { fontOverride = true, shortenNameMaxChars = 9, shortenNameShowDots = true,
        fontStyle = { shortenNameMaxChars = false, shortenNameShowDots = false, nameMaxChars = false, nameNoEllipsis = false } })
    Exercise("Masked names", { fontOverride = false, shortenNameMaxChars = 9, shortenNameClipSide = "RIGHT", shortenNameShowDots = true,
        fontStyle = { nameMaxChars = true, nameClipSide = true, nameNoEllipsis = true } })
    assert(#failures == 0, table.concat(failures, ", "))
end
-- A field edited on its own must not claim the other fields during import.
if flavor == "Mainline" then
    local w = World()
    local api, gf, db = w.core.PublicGlobals, w.core.GF, w.env.MSUF_DB
    db.general.nameFormat, db.general.shortenNameMaxChars, db.general.shortenNameShowDots = "CUT", 11, false
    db.general.nameColorMode, db.general.nameColorR = "CUSTOM", .13
    db.gf_party = { nameMaxChars = 12, nameNoEllipsis = false, fontStyle = { nameMaxChars = true } }
    db.gf_raid = { nameFormat = "CUT", nameMaxChars = 9, nameClipSide = "RIGHT", nameNoEllipsis = false,
        fontStyle = { nameFormat = true } }
    db.gf_mythicraid = { useGlobalFontColor = false, fontR = .2, fontG = .4, fontB = .6,
        nameFormat = "CUT", shortenNameMaxChars = 9, shortenNameShowDots = true,
        fontStyle = { useGlobalFontColor = true, nameFormat = true, shortenNameMaxChars = false, shortenNameShowDots = false } }
    db.target = { width = 315, fontOverride = true, fontShadowStrength = "SOFT", fontStyle = { fontShadowStrength = false },
        fontShadowOpacity = .55, fontShadowDistance = 1 }
    db.focus = { width = 315, fontShadowStrength = "SOFT", fontStyle = { fontShadowStrength = false, fontShadowOpacity = true },
        fontShadowOpacity = .8 }
    db.general.fontSlug, db.general.fontMonochrome = false, false
    db.focustarget = { width = 315, fontTextAlpha = .7, nameMaxChars = 9, nameNoEllipsis = false,
        shortenNameMaxChars = 9, shortenNameShowDots = true,
        fontStyle = { fontTextAlpha = true, nameMaxChars = false, nameNoEllipsis = false } }
    db.pettarget = { width = 315, nameMaxChars = 9, nameNoEllipsis = false }
    db.player = { width = 315, fontOverride = false, fontShadowStrength = "SOFT", fontShadowOpacity = .8,
        fontStyle = { fontShadowOpacity = true } }
    db.targettarget = { width = 315, fontOverride = false, fontShadowStrength = "SOFT", fontShadowOpacity = .8,
        fontStyle = { fontShadowStrength = true, fontShadowOpacity = false } }
    db.pet = { width = 315, fontSlug = true, fontMonochrome = true, boldText = true,
        fontStyle = { fontSlug = false, fontMonochrome = true, boldText = true } }
    db.boss = { width = 315, fontOverride = true, fontShadowStrength = "DEEP", fontShadowDistance = 1,
        fontStyle = { fontShadowDistance = false } }
    db.arena = { width = 315, fontSlug = true, fontMonochrome = true }
    db.general.fontShadowOpacity, db.general.fontShadowDistance, db.general.textBackdrop = .9, 1, true
    local failures = {}
    local function Check(ok, message)
        if not ok then failures[#failures + 1] = message end
    end
    for pass = 1, 2 do
        assert(api.MSUF_ImportFromString(assert(api.MSUF_ExportSelectionToString("all"))))
        db = w.env.MSUF_DB
        assert(not db.gf_party.fontOverride and db.gf_party.fontStyle.nameNoEllipsis == nil, "inherited ellipsis was claimed")
        gf.InvalidateCompiledSpecs("party")
        assert(gf.CompileSpec("party").text.nameShortenDots == false, "inherited dots changed")
        assert(not db.gf_raid.fontOverride and db.gf_raid.fontStyle.nameMaxChars == nil, "CUT details activated the group style")
        assert(not db.gf_mythicraid.fontOverride, "pinned group RGB activated the group style")
        assert(db.target.fontShadowOpacity == .55 and db.target.fontShadowDistance == 1
            and w.core.UF.FontKeyOwned(db.target, "fontShadowOpacity") and w.core.UF.FontKeyOwned(db.target, "fontShadowDistance"),
            "inactive shadow preset masked active metrics")
        assert(db.focus.fontShadowOpacity == .8 and db.focus.fontStyle.fontShadowDistance == false, "inactive preset replaced opacity")
        local config = w.core.UF.Config
        config.Refresh()
        local inherited, legacy = config.GetSpec("focustarget").text, config.GetSpec("pettarget").text
        local owners = db.focustarget.fontStyle
        Check(db.focustarget.fontOverride == nil and owners.shortenNameMaxChars == false
            and owners.shortenNameShowDots == false and inherited.nameShortenMax == 11 and inherited.nameShortenDots == false,
            "disabled name aliases became active")
        Check(legacy.nameShortenMax == 9 and legacy.nameShortenDots == true, "unmarked name aliases no longer migrate")
        Check(db.player.fontOverride == false and db.player.fontStyle.fontShadowOpacity == true
            and db.player.fontShadowOpacity == .8 and config.GetSpec("player").fontShadowAlpha == .8,
            "disabled whole style replaced a marked opacity")
        local groupText = gf.CompileSpecFromConf("mythicraid", db.gf_mythicraid, 5, db.general, db).text
        Check(groupText.nameShortenMax == 11 and groupText.nameShortenDots == false,
            "disabled legacy group aliases filled sparse CUT details")
        Check(db.targettarget.fontOverride == false and config.GetSpec("targettarget").fontShadowAlpha == .55
            and db.targettarget.fontStyle.fontShadowOpacity == false and db.targettarget.fontShadowOpacity == .8,
            "active SOFT or dormant opacity lost")
        Check(db.boss.fontOverride == true and config.CompileSpec("boss1", {}, false, db).fontShadowX == 2
            and db.boss.fontStyle.fontShadowDistance == false and db.boss.fontShadowDistance == 1,
            "active DEEP or dormant distance lost")
        Check(db.pet.fontOverride == nil and db.pet.fontStyle.fontSlug == false and db.pet.fontMonochrome == true
            and db.pet.boldText == true and config.GetSpec("pet").fontFlags == "THICKOUTLINE,MONOCHROME",
            "disabled slug discarded active flags")
        Check(db.arena.fontOverride == true and db.arena.fontMonochrome == false, "legacy slug stopped normalizing")
    end
    assert(#failures == 0, table.concat(failures, ", "))
end
-- One own shadow setting: restoring a version and importing keep the other one following All frames.
do
    local w = World()
    local api, gf, bench = w.core.PublicGlobals, w.core.GF, w.core.ProfileWorkbench
    local function Copy(action, step)
        if action == "restore" then
            local ok, id = bench.Checkpoint("Shadow")
            assert(ok, id)
            assert(bench.Restore(id))
        else
            assert(api.MSUF_ImportIntoNewProfile("Shadow " .. step, assert(api.MSUF_ExportSelectionToString("all"))))
        end
    end
    local function Expect(kind, alpha, x, step)
        local db = w.env.MSUF_DB
        local _, gotAlpha, gotX = gf.ResolveFontShadow(kind, db["gf_" .. kind], db.general)
        assert(gotAlpha == alpha and gotX == x, ("%s: %s shadow is %s / %s"):format(step, kind, gotAlpha, gotX))
    end
    for _, own in ipairs({ "fontShadowOpacity", "fontShadowDistance" }) do
        for _, switch in ipairs({ true, false }) do
            for _, action in ipairs({ "restore", "import" }) do
                local step = ("%s, own %s, switch %s"):format(action, own, tostring(switch))
                local missing = own == "fontShadowOpacity" and "fontShadowDistance" or "fontShadowOpacity"
                local db = w.env.MSUF_DB
                local g = db.general
                g.textBackdrop, g.fontShadowOpacity, g.fontShadowDistance = true, .5, 2
                if own == "fontShadowOpacity" then g.fontShadowOpacity = .8 else g.fontShadowDistance = 1 end
                for _, kind in ipairs({ "party", "raid" }) do
                    local conf = db["gf_" .. kind]
                    conf.fontOverride, conf.fontStyle = switch, { [own] = true }
                    conf[own], conf[missing] = own == "fontShadowOpacity" and .5 or 2, nil
                    Expect(kind, .5, 2, "before " .. step)
                end
                -- Filled in by an older version, and a style from before single settings had owners: both stay as they were.
                local mythic, target = db.gf_mythicraid, db.target
                mythic.fontOverride, mythic.fontStyle = true, { fontShadowOpacity = true }
                mythic.fontShadowOpacity, mythic.fontShadowDistance = .6, 1
                if target then
                    target.fontOverride, target.fontStyle = true, nil
                    target.fontShadowOpacity, target.fontShadowDistance = .7, nil
                end
                Copy(action, step)
                db = w.env.MSUF_DB
                for _, kind in ipairs({ "party", "raid" }) do
                    Expect(kind, .5, 2, step)
                    assert(db["gf_" .. kind][missing] == nil and db["gf_" .. kind].fontOverride == switch, step .. " claimed " .. missing)
                end
                Expect("mythicraid", .6, 1, step)
                assert(not db.target or db.target.fontShadowOpacity == .7 and db.target.fontShadowDistance == 1, step .. " changed an old style")
            end
        end
    end
end
if flavor == "Mainline" then
    local w = World()
    local api, config, db = w.core.PublicGlobals, w.core.UF.Config, w.env.MSUF_DB
    local g = db.general
    g.nameColorMode, g.nameColorR, g.nameColorG, g.nameColorB = "CUSTOM", .13, .37, .96
    db.target = { width = 315, textBackdrop = false, fontStyle = { textBackdrop = true } }
    db.focus = { width = 315, fontOverride = false, textBackdrop = false, fontStyle = { textBackdrop = true } }
    db.gf_raid = { textBackdrop = false, fontStyle = { textBackdrop = true } }
    db.player = { width = 315, fontShadowOpacity = .8, fontStyle = { fontShadowOpacity = true } }
    db.pet = { width = 315, fontShadowDistance = 2, fontStyle = { fontShadowDistance = true } }
    db.arena = { width = 315, fontSlug = true, fontStyle = { fontSlug = true } }
    db.boss = { width = 315, fontShadowStrength = "SOFT", fontStyle = { fontShadowStrength = false } }
    db.targettarget = { width = 315, fontShadowStrength = "SOFT", fontStyle = { fontShadowStrength = true } }
    for _, key in ipairs({ "focustarget", "pettarget" }) do
        local scope = db[key]
        assert(scope.fontOverride == nil, key .. " factory switch")
        scope.enabled, scope.showName = true, true
        scope.fontTextAlpha, scope.fontStyle = .7, { fontTextAlpha = true }
    end
    for pass = 1, 2 do
        local text = assert(api.MSUF_ExportSelectionToString("all"))
        local payload = assert(api.MSUF_TryDecodeCompactString(text)).msuf6.payload
        assert(api.MSUF_ImportFromString(text))
        db = w.env.MSUF_DB
        config.Refresh()
        assert(db.gf_raid.fontOverride == nil and db.gf_raid.fontStyle.nameNoEllipsis == nil
            and db.gf_raid.fontStyle.nameMaxChars == nil, "group repair promoted a masked shadow")
        assert(db.arena.fontOverride == nil, "rendering migration promoted a masked setting")
        for _, key in ipairs({ "boss", "targettarget" }) do
            local scope = db[key]
            assert(scope.fontOverride == nil and scope.fontShadowOpacity == .55 and scope.fontShadowDistance == 1
                and scope.fontStyle.fontShadowOpacity == (key == "targettarget")
                and scope.fontStyle.fontShadowDistance == (key == "targettarget"), "legacy shadow owner was lost")
        end
        assert(db.player.fontOverride == nil and db.pet.fontOverride == nil, "shadow migration promoted a masked metric")
        for _, key in ipairs({ "focustarget", "pettarget", "target", "focus" }) do
            local spec = config.GetSpec(key)
            local r, g, b, a = w.core.UFText.NameTextColor({ MSUFSpec = spec, MSUFUnitKey = key }, key)
            assert(db[key].fontOverride == payload[key].fontOverride and r == .13 and g == .37 and b == .96,
                key .. " lost the shared name color on import " .. pass)
            if key == "target" or key == "focus" then
                assert(db[key].textBackdrop == false and db[key].fontStyle.textBackdrop == true)
            else
                assert(a == .7 and db[key].fontStyle.fontTextAlpha == true)
            end
        end
    end
end
-- Wago can re-encode both the portable and full sections with CBOR text
-- strings. Independent fixture (canonical CBOR, raw deflate): the portable
-- player is 190 wide, the full profile is 242 wide.
do
    local text = "MSUF3:Vc0xCsIwFMZx7Cn0Eh3dXRSR4lDEDlkeee+lxTQpSUS7eRNpEbyEuPQansLNTcUqOH9/vt9Zchki3BQGJWhNgGgNJulqSqXf8vj0m9jLnEoYRZmqoNYWsOVKQ02upV2BIR/elWX2FLLH7aAUGXKgG8XWhAXV+3huAjkGSWKCuDRepDk4woSwAPGuvJi57tIdKbaBVeUsF5pwDa/bjz34yk0vN718/auf"
    local w = World()
    local job = assert(w.core.HostAPI.Profiles_BeginImport(text, "Wago"))
    local done, ok, reason
    repeat done, ok, reason = job:Step() until done
    assert(ok, reason)
    local db = w.env.MSUF_DB
    assert(w.env.MSUF_ActiveProfile == "Wago" and db.player.width == 242 and db.player.offsetX == -288,
        "the Wago import lost the full profile")
    assert(db.general.fontKey == "Interface\\AddOns\\SharedMedia\\fonts\\Grüße.otf", "the Wago import changed the font path")
end
-- Full imports carry the Edit Mode backdrop. Partial imports must keep the local choice.
do
    local world = World()
    local grid = world.core.Optional("MSUF_EM2").Grid
    local api = world.core.PublicGlobals
    assert(grid.GetBgAlpha() == .55)
    for _, kind in ipairs({ "gameplay", "castbar", "groupframe", "colors", "unitframe" }) do
        grid.SetBgAlpha(.55)
        local text = assert(api.MSUF_ExportSelectionToString(kind))
        grid.SetBgAlpha(0)
        assert(api.MSUF_ImportFromString(text))
        assert(grid.GetBgAlpha() == 0, kind .. " changed the local backdrop")
    end
    for _, alpha in ipairs({ 0, .05, .55, .85 }) do
        grid.SetBgAlpha(alpha)
        local text = assert(api.MSUF_ExportSelectionToString("all"))
        grid.SetBgAlpha(.4)
        assert(api.MSUF_ImportFromString(text))
        assert(grid.GetBgAlpha() == alpha, "lost imported backdrop " .. alpha)
    end
    assert(#C.Errors(world) == 0)
end
-- An import into a new profile replaces even settings that a partial string
-- never mentions. Apply the final profile's aura style, not the old profile's.
if flavor == "Mainline" or flavor == "Forever" then
    local provider, resets = "GAME", 0
    local w = C.NewWorld(root, flavor, "Tester-Realm", function(world)
        world.env.AuraContainerInbound = {
            SetTooltipBackdrop = function() provider = "MSUF" end,
            ResetTooltipStyle = function() provider, resets = "GAME", resets + 1 end,
        }
    end)
    local function Drain()
        for _ = 1, 6 do
            local frame = w.core.Scheduler.frame
            local tick = frame:GetScript("OnUpdate")
            if tick then tick(frame, .02) end
            w.widgets:RunTimers(1000)
        end
    end
    C.Login(w, {})
    Drain()
    w.env.MSUF_DB.general.unitTooltipProvider = "MSUF"
    w.core.MSUF_Auras3.RefreshAll()
    Drain()
    assert(provider == "MSUF")
    local initial = resets
    local text = Fixture("base_msuf4_castbar")
    assert(w.core.PublicGlobals.MSUF_ImportFromString(text))
    Drain()
    assert(provider == "MSUF" and resets == initial, "an in-place castbar import changed the tooltip")
    assert(w.core.PublicGlobals.MSUF_ImportIntoNewProfile("Castbar", text))
    Drain()
    assert(w.env.MSUF_DB.general.unitTooltipProvider == "GAME" and provider == "GAME" and resets == initial + 1,
        "new profile retained the previous aura tooltip after a partial import")
    assert(#C.Errors(w) == 0)
end
-- How many chat lines after the first `from` ones give the reason.
local function Said(world, from, reason)
    local count = 0
    for i = from + 1, #world.prints do
        if world.prints[i]:find("Import failed: " .. reason, 1, true) then count = count + 1 end
    end
    return count
end
-- What the chat tells a player: a half copied or a foreign text is called that, and a new profile is not "the active" one.
do
    local world = World()
    local api = world.core.PublicGlobals
    local text = assert(api.MSUF_ExportSelectionToString("all"))
    for _, bad in ipairs({ text:sub(1, 60), "hello, can you invite me?", "MSUF9:abc" }) do
        local lines = #world.prints
        assert(not api.MSUF_ImportIntoNewProfile("Bad", bad), "accepted " .. bad:sub(1, 20))
        assert(#world.prints == lines + 1 and Said(world, lines, "this text is incomplete or not an MSUF profile.") == 1,
            "the chat does not explain a broken text: " .. tostring(world.prints[#world.prints]))
    end
    local lines = #world.prints
    assert(api.MSUF_ImportIntoNewProfile("Friend", text))
    local said = table.concat(world.prints, "\n", lines + 1)
    assert(said:find("Created new profile 'Friend'.", 1, true) and said:find("Switched to profile 'Friend'.", 1, true)
        and not said:find("into the active profile", 1, true), "the import of a new profile says: " .. said)
end
local sync, async = World(), World()
local begin = async.core.HostAPI.Profiles_BeginImport
assert(begin == async.env.MSUF_HostAPI.Profiles_BeginImport)
local api = sync.core.PublicGlobals

local function Prepare(job)
    local before = H.Literal(async.env.MSUF_GlobalDB)
    local db, active = async.env.MSUF_DB, async.env.MSUF_ActiveProfile
    while job.completed < job.total - 1 do
        local previous = job.completed
        local done, ok, reason, stage = job:Step()
        assert(async.env.MSUF_DB == db and async.env.MSUF_ActiveProfile == active, "preparation switched profile")
        assert(H.Literal(async.env.MSUF_GlobalDB) == before, "preparation modified stored data")
        if done then return done, ok, reason, stage end
        assert(job.completed == previous + 1, "step skipped or repeated a phase")
    end
end

local cases = {
    { "hist_2026-01-18_msuf2_preset", "Old MSUF2" },
    { "hist_2026-05-27_msuf3_portable", "Old MSUF3" },
    { "hist_2026-07-14_msuf3_raw_profile" },
    { "base_msuf4_unitselection" },
    { "synth_text_gameplay", "Old literal" },
    { "hist_2026-05-04_msuf3_corrupt", "Broken" },
}
for _, case in ipairs(cases) do
    local text, name = Fixture(case[1]), case[2]
    local applied = #async.runtimeApplies
    local job = assert(begin(text, name))
    assert(job.completed == 0 and job.phase == "decode")
    local done, ok, reason, stage = Prepare(job)
    if not done then
        assert(job.phase == "apply")
        done, ok, reason, stage = job:Step()
    end
    assert(done and job:Step() == true)
    local expected, expectedReason, expectedStage
    if name then expected, expectedReason, expectedStage = api.MSUF_ImportIntoNewProfile(name, text)
    else expected, expectedReason, expectedStage = api.MSUF_ImportFromString(text) end
    assert(ok == expected and reason == expectedReason and stage == expectedStage, case[1] .. ": return changed")
    if name and ok then
        assert(#async.runtimeApplies == applied + 1 and async.runtimeApplies[applied + 1] == "PROFILE_IMPORT",
            case[1] .. ": rendered temporary factory settings during import")
    end
    assert(H.Literal(async.env.MSUF_GlobalDB) == H.Literal(sync.env.MSUF_GlobalDB),
        case[1] .. ": staged import persisted different settings")
    assert(async.env.MSUF_DB == async.env.MSUF_GlobalDB.profiles[async.env.MSUF_ActiveProfile])
end

-- Both public export/import paths share the session's layout opt-in.
do
    local source = World()
    local receiver = World()
    local send, receive = source.core.PublicGlobals, receiver.core.PublicGlobals
    local fixture = C.LoadSavedVariablesFixture(root, "tools/fixtures/profiles/sv/sv_retail_rev16_17.lua")
    local layout = assert(fixture.MSUF_GlobalDB.profiles.Profile01.general.blizzardEditModeSnapshot)
    assert(layout.bags and layout.bags.point)
    local sourceActive = source.env.MSUF_ActiveProfile
    source.env.MSUF_DB.general.blizzardEditModeSnapshot = C.Copy(layout)
    assert(send.MSUF_CopyProfile(sourceActive, "Stored layout"))
    local native = { arrangement = "local" }
    local applied, commitImportedStaged = 0, nil
    receive.MSUF_BlizzardEditMode_ApplyProfileSnapshot = function(commit)
        commitImportedStaged = commit
        applied = applied + 1
        native = receiver.env.MSUF_DB.general.blizzardEditModeSnapshot
    end
    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot = C.Copy(layout)
    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x = 999
    local localLayout = C.Copy(receiver.env.MSUF_DB.general.blizzardEditModeSnapshot)
    assert(receive.MSUF_CopyProfile(receiver.env.MSUF_ActiveProfile, "Inactive"))

    for _, include in ipairs({ false, true }) do
        send.MSUF_Profiles_SetExportBlizzardEditMode(include)
        for _, name in ipairs({ sourceActive, "Stored layout" }) do
            local ok, text = send.MSUF_ExportExternal(name)
            assert(ok, text)
            local envelope = assert(send.MSUF_TryDecodeCompactString(text))
            for _, payload in ipairs({ envelope.payload, envelope.msuf6.payload }) do
                assert(source.core.ProfileFields.Equal(payload.general.blizzardEditModeSnapshot, include and layout or nil),
                    "external export did not honor the Blizzard layout opt-in for " .. name)
            end
        end
    end
    local text = assert(send.MSUF_ExportSelectionToString("all"))
    for _, include in ipairs({ false, true }) do
        receive.MSUF_Profiles_SetImportBlizzardEditMode(include)
        local active = receiver.env.MSUF_ActiveProfile
        for _, name in ipairs({ "Inactive", active, "New external" }) do
            local before = applied
            assert(receive.MSUF_ImportExternal(text, name))
            local stored = receiver.env.MSUF_GlobalDB.profiles[name].general.blizzardEditModeSnapshot
            local expected = include and layout or name ~= "New external" and localLayout or nil
            assert(receiver.core.ProfileFields.Equal(stored, expected), "external import ignored the layout preference")
            local wantApply = include and name == active and receiver.core.Client.SupportsBlizzardEditMode
            assert(applied == before + (wantApply and 1 or 0), "external import applied the wrong profile's layout")
            if wantApply then assert(commitImportedStaged == true, "active external import did not commit its own native settings") end
            if not include then assert(native.arrangement == "local", "disabled import changed the active native layout") end
        end
    end

    -- A change to the checkbox invalidates either pending route.
    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot = C.Copy(layout)
    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x = 999
    local workbench = receiver.core.ProfileWorkbench
    local pending = assert(receiver.core.HostAPI.Profiles_BeginImport(text))
    while pending.phase ~= "apply" do assert(not pending:Step()) end
    local review = assert(workbench.ReviewImport(text))
    local previousCalls = applied
    receive.MSUF_Profiles_SetImportBlizzardEditMode(false)
    assert(select(4, pending:Step()) == "stale", "staged import accepted a changed layout preference")
    assert(workbench.CommitReview(review) == false, "review accepted a changed layout preference")
    assert(receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x == 999 and applied == previousCalls)

    assert(receive.MSUF_ImportFromString(text))
    assert(receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x == 999 and applied == previousCalls)
    local kept = assert(receiver.core.HostAPI.Profiles_BeginImport(text))
    while kept.phase ~= "apply" do assert(not kept:Step()) end
    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x = 1000
    assert(select(2, kept:Step()))
    assert(receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x == 1000 and applied == previousCalls)
    assert(workbench.CommitReview(assert(workbench.ReviewImport(text))))
    assert(receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x == 1000 and applied == previousCalls)
    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x = 999

    local partial = Fixture("base_msuf4_castbar")
    -- A hand-made text can carry a layout where none belongs.
    local stray = H.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "unitframe",
        payload = { player = { width = 233 }, general = { blizzardEditModeSnapshot = C.Copy(layout) } } })
    for _, include in ipairs({ false, true }) do
        receive.MSUF_Profiles_SetImportBlizzardEditMode(include)
        assert(receive.MSUF_ImportFromString(partial))
        assert(receive.MSUF_ImportFromString(stray) and receiver.env.MSUF_DB.player.width == 233)
        assert(workbench.CommitReview(assert(workbench.ReviewImport(partial))))
        assert(applied == previousCalls, "a castbar-only import reapplied the local Blizzard layout")
        assert(receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x == 999, "partial import replaced the stored layout")
    end
    review = assert(workbench.ReviewImport(text))
    for _, row in ipairs(review.changes) do
        if row.path[1] == "general" and row.path[2] == "blizzardEditModeSnapshot" then row.selected = false end
    end
    assert(workbench.CommitReview(review))
    assert(applied == previousCalls, "an unselected layout was applied")
    assert(workbench.CommitReview(assert(workbench.ReviewImport(text))))
    assert(applied == previousCalls + (receiver.core.Client.SupportsBlizzardEditMode and 1 or 0),
        "a selected changed layout was not applied")
    if receiver.core.Client.SupportsBlizzardEditMode then
        assert(not commitImportedStaged, "Workbench changed the existing native restore mode")
    end

    -- Blizzard numbers the settings of its layout from zero. A layout that differs there, or that only one side has, is one
    -- change to review like any other and blocks neither the review nor the other comparisons of the profile.
    local variants = receiver.core.ProfileVariants
    local function Own(value) receiver.env.MSUF_DB.general.blizzardEditModeSnapshot = value end
    local function Stored() return receiver.env.MSUF_DB.general.blizzardEditModeSnapshot end
    local function Review(case)
        local opened, why = workbench.ReviewImport(text)
        assert(opened, "the review of a string with a Blizzard layout was refused " .. case .. ": " .. tostring(why))
        local found
        for _, row in ipairs(opened.changes) do
            if row.path[2] == "blizzardEditModeSnapshot" then
                assert(not found, "the review lists the Blizzard layout more than once " .. case)
                found = row
            end
        end
        assert(found and found.selected, "the review does not list the different Blizzard layout " .. case)
        return opened, found
    end
    local own = C.Copy(layout)
    own.bags.settings[0] = 1 - layout.bags.settings[0]
    for case, value in pairs({ ["for another setting 0"] = own, ["for a profile without a layout"] = false }) do
        Own(value and C.Copy(value) or nil)
        previousCalls = applied
        local opened, row = Review(case)
        workbench.Preserve(opened, "positions", true)
        assert(not row.selected, "Keep positions still takes the Blizzard layout " .. case)
        assert(workbench.CommitReview(opened))
        assert(receiver.core.ProfileFields.Equal(Stored(), value or nil) and applied == previousCalls,
            "a review without the Blizzard layout changed it " .. case)
        assert(workbench.CommitReview((Review(case))))
        assert(receiver.core.ProfileFields.Equal(Stored(), layout), "the reviewed Blizzard layout was not stored " .. case)
        assert(applied == previousCalls + (receiver.core.Client.SupportsBlizzardEditMode and 1 or 0),
            "the reviewed Blizzard layout was not applied once " .. case)
    end
    receiver.env.MSUF_DB.player.width = 317
    local listed, reason = workbench.Changes()
    assert(listed, "a stored Blizzard layout hides the changed settings: " .. tostring(reason))
    local width
    for _, change in ipairs(listed) do
        if change.path[1] == "player" and change.path[2] == "width" then width = change.effective end
    end
    assert(width == 317, "the changed settings lack a changed frame width")
    -- The first own Blizzard layout can be made while a variant is edited. It belongs to the profile, not to the variant.
    Own(nil)
    assert(variants.Replace(receiver.env.MSUF_DB, { version = 1, entries = { { name = "Layout", conditions = {}, patch = {} } } }))
    assert(variants.BeginRecording("Layout"))
    Own(C.Copy(layout))
    receiver.env.MSUF_DB.player.height = 44
    local recorded, refused = variants.SaveRecording()
    assert(recorded, "a Blizzard layout made during the recording blocks the variant: " .. tostring(refused))
    local patch = variants.Find(receiver.env.MSUF_DB, "Layout").patch
    assert(#patch == 1 and patch[1].path[2] == "height" and patch[1].value == 44, "the variant did not record only the frame height")
    receiver.env.MSUF_DB.profileVariants = nil
    Own(C.Copy(layout))

    receiver.env.MSUF_DB.general.blizzardEditModeSnapshot.bags.x = 999
    previousCalls = applied
    local restores = 0
    workbench.RegisterProvider("layoutFailure", {
        Capture = function() return {} end,
        Restore = function() restores = restores + 1 return restores ~= 1 end,
    })
    assert(not workbench.CommitReview(assert(workbench.ReviewImport(text))))
    assert(restores == 2 and applied == previousCalls, "provider refusal reapplied a layout the transaction never changed")
end

-- A new profile whose import fails, also by an error in the middle of it, leaves nothing behind: not the profile, not a
-- finished first start, not Blizzard's layout, and later changes are announced again. What an import changes outside its
-- profile waits until the outermost import (the Suite's) is decided.
do
    local sender, receiver = World(), World()
    local layout = assert(C.LoadSavedVariablesFixture(root, "tools/fixtures/profiles/sv/sv_retail_rev16_17.lua")
        .MSUF_GlobalDB.profiles.Profile01.general.blizzardEditModeSnapshot)
    sender.env.MSUF_DB.general.blizzardEditModeSnapshot = C.Copy(layout)
    sender.core.PublicGlobals.MSUF_Profiles_SetExportBlizzardEditMode(true)
    local text = assert(sender.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    local core, env = receiver.core, receiver.env
    local public, runtime, home = core.PublicGlobals, core.ProfileRuntime, env.MSUF_ActiveProfile
    public.MSUF_Profiles_SetImportBlizzardEditMode(true)
    -- As the client: an error ends its own turn only.
    core.RunEach = function(list, run, ...) for key, value in pairs(list) do pcall(run, key, value, ...) end end
    local layouts, firstLoads, systems = 0, 0, 0
    public.MSUF_BlizzardEditMode_ApplyProfileSnapshot = function() layouts = layouts + 1 end
    core.FirstLoad6.CompleteProfileImport = function() firstLoads = firstLoads + 1 return true end
    local applySystems = core.Lifecycle.ApplyProfileSystems
    core.Lifecycle.ApplyProfileSystems = function(...) systems = systems + 1 return applySystems(...) end
    local once = core.Client.SupportsBlizzardEditMode and 1 or 0
    -- A full list of restore points: the automatic point of a failed import must not cost the oldest one.
    for index = 1, 12 do assert(core.ProfileWorkbench.Checkpoint("Working " .. index)) end
    local function Points()
        local labels = {}
        for index, point in ipairs(core.ProfileWorkbench.Points(true)) do labels[index] = point.label end
        return table.concat(labels, ",")
    end
    local points = Points()
    local function Untouched(way)
        assert(Points() == points, way .. ": a refused import cost a restore point")
        assert(env.MSUF_ActiveProfile == home and env.MSUF_DB == env.MSUF_GlobalDB.profiles[home]
            and not env.MSUF_GlobalDB.profiles.New, way .. ": the refused profile was left behind")
        assert(layouts == 0 and firstLoads == 0, way .. ": a refused import changed Blizzard's layout or ended the first start")
    end
    for way, broken in pairs({ ["error while applying"] = { core.UF, "DisableBlizzardFrames" } }) do
        local owner, key = broken[1], broken[2]
        local original, raised = owner[key], false
        owner[key] = function(...)
            if not raised and env.MSUF_ActiveProfile == "New" then
                raised = true
                error("broken")
            end
            return original(...)
        end
        local ok, why = public.MSUF_ImportIntoNewProfile("New", text)
        owner[key] = original
        assert(raised and ok == false and why, way .. ": the import did not fail")
        Untouched(way)
        systems = 0
        assert(public.MSUF_SwitchProfile(home) and systems == 1, way .. ": later profile changes stay unannounced")
    end
    -- The Suite imports the frames, then refuses.
    local outer = runtime.BeginProfileImport()
    local _, back = runtime.CaptureImportSelection("New")
    assert(public.MSUF_ImportIntoNewProfile("New", text))
    assert(layouts == 0 and firstLoads == 0, "an undecided import already changed something outside its profile")
    assert(back() and public.MSUF_DeleteProfile("New"))
    runtime.EndProfileImport(outer)
    Untouched("refused by the Suite")
    outer = runtime.BeginProfileImport()
    assert(public.MSUF_ImportIntoNewProfile("New", text))
    runtime.EndProfileImport(outer)
    assert(layouts == once and firstLoads == 1, "an accepted import lost Blizzard's layout or the end of the first start")
    assert(public.MSUF_ImportIntoNewProfile("Direct", text) and layouts == 2 * once and firstLoads == 2,
        "a direct import lost Blizzard's layout or the end of the first start")
    -- A name of blanks is read once from each side.
    local blanks, started = (" "):rep(20000), os.clock()
    assert(select(3, public.MSUF_ImportIntoNewProfile(blanks, text)) == "name"
        and select(3, public.MSUF_ImportIntoNewProfile("a" .. blanks .. "b", text)) == "name"
        and os.clock() - started < 1, "a long name of blanks holds the game")
end

-- Settings no restore point can hold are refused before anything changes. One table level less imports and restores.
do
    local deep = World()
    local public, workbench = deep.core.PublicGlobals, deep.core.ProfileWorkbench
    local active, width = deep.env.MSUF_ActiveProfile, deep.env.MSUF_DB.player.width
    local function Text(levels)
        return 'return {addon="MSUF",fmt=2,schema=600,kind="all",payload={general={},player={width=399},extra='
            .. ("{a="):rep(levels) .. "1" .. ("}"):rep(levels) .. "}}"
    end
    local function Job(text)
        local job = assert(deep.core.HostAPI.Profiles_BeginImport(text))
        local done, ok, why
        repeat done, ok, why = job:Step() until done
        return ok, why
    end
    local added, point = workbench.Checkpoint("Working")
    assert(added, point)
    local before = H.Literal(deep.env.MSUF_GlobalDB)
    for name, import in pairs({
        job = Job,
        -- With the Blizzard layout included, the job stages the profile before its last step.
        layout = function(text)
            public.MSUF_Profiles_SetImportBlizzardEditMode(true)
            local ok, why = Job(text)
            public.MSUF_Profiles_SetImportBlizzardEditMode(false)
            return ok, why
        end,
        sync = public.MSUF_ImportFromString,
        new = function(text) return public.MSUF_ImportIntoNewProfile("Deep", text) end,
        external = function(text) return public.MSUF_ImportExternal(text, active) end,
        stored = function(text) return public.MSUF_ImportExternal(text, "Deep") end,
    }) do
        local lines = #deep.prints
        local ok, why = import(Text(31))
        assert(ok == false and why == "Restore point exceeds the storage limit.",
            name .. ": accepted settings no restore point can hold")
        assert(H.Literal(deep.env.MSUF_GlobalDB) == before, name .. ": a refused import changed stored data")
        -- An addon that imports for the player gets the reason and tells it itself.
        assert(Said(deep, lines, why) == ((name == "external" or name == "stored") and 0 or 1),
            name .. ": the chat does not say once why the import was refused")
    end
    assert(deep.env.MSUF_ActiveProfile == active and workbench.Restore(point), "a refused import blocked the restore point")
    assert(Job(Text(30)) and deep.env.MSUF_DB.player.width == 399, "the deepest storable import was refused")
    assert(workbench.Restore(point) and deep.env.MSUF_DB.player.width == width, "an accepted import could not be undone")
end

-- The provider and the private candidate must fit in the same restore point.
do
    local world = World()
    local workbench, db = world.core.ProfileWorkbench, world.env.MSUF_DB
    local extra, covered, captures = "", true, 0
    assert(workbench.RegisterProvider("external", {
        Capture = function()
            captures = captures + 1
            return { value = extra }
        end,
        Restore = function() return true end,
        OwnsRoots = { suiteModules = true },
        OwnsSnapshot = function() return covered end,
    }))
    local snapshot, why, bytes = workbench.Snapshot()
    assert(snapshot, why)
    extra = ("A"):rep(8 * 1024 * 1024 - bytes - 1024)
    local before, reason, total = workbench.Snapshot()
    assert(before and total == 8 * 1024 * 1024 - 1024, reason)
    local blob = ("B"):rep(60000)
    -- Transfer the same full profile shape. A sparse replacement can free
    -- more than the blob adds when factory defaults grow.
    local sender = World()
    sender.env.MSUF_DB.player.width, sender.env.MSUF_DB.extra = 399, blob
    local text = assert(sender.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    local import = world.core.PublicGlobals.MSUF_ImportFromString
    local width, saved = db.player.width, H.Literal(world.env.MSUF_GlobalDB)
    captures = 0
    local lines = #world.prints
    local ok, problem = import(text)
    assert(ok == false and problem == "Restore point exceeds the storage limit.", "import ignored provider bytes")
    assert(Said(world, lines, problem) == 1, "the chat does not say why the current profile refused the import")
    assert(captures == 1 and world.env.MSUF_DB == db and db.player.width == width and H.Literal(world.env.MSUF_GlobalDB) == saved,
        "rejected import recaptured the provider or changed the profile")
    assert(workbench.Snapshot(), "rejected import blocked the next snapshot")
    local candidate, modules = before.core, { value = blob }
    candidate.suiteModules = modules
    assert(workbench.Storable(candidate) == candidate and candidate.suiteModules == modules,
        "provider-owned root was counted twice or stripped from the candidate")
    covered = false
    assert(not workbench.Storable(candidate), "uncovered root was excluded from the snapshot")
    extra = ""
    assert(import(text) and db.player.width == 399 and workbench.Snapshot(), "storable import failed after freeing space")
end

local subset = Fixture("base_msuf4_unitselection")
do
    local receiver = World()
    local imported = receiver.core.PublicGlobals.MSUF_ImportFromString
    local castbarOnly = Fixture("base_msuf4_castbar")
    receiver.env.MSUF_DB.general.tempMaxHealthTexture = ""
    receiver.env.MSUF_DB.general.castbarWidth = 317
    assert(imported(castbarOnly), "castbar-only import failed")
    assert(receiver.env.MSUF_DB.general.castbarWidth ~= 317, "castbar-only fixture did not apply")
    assert(receiver.env.MSUF_DB.general.tempMaxHealthTexture == "",
        "castbar-only import replaced the explicit same-as-foreground health texture")
end
do
    local sender, receiver = World(), World()
    local missingPath = "Interface\\MSUF_Test_Missing\\B35_17"
    sender.env.MSUF_DB.player.healthBarTexture = missingPath
    sender.env.MSUF_DB.gf_priority.powerBarTexture = missingPath
    sender.env.MSUF_DB.general.healPredictionBarTexture = missingPath
    sender.env.MSUF_DB.general.barTexture = "MSUF Local - Gone"
    -- A registered name whose file is missing stays in use as well.
    sender.env.MSUF_DB.general.castbarTexture = "Broken pack"
    receiver.core.LSM:Register("statusbar", "Broken pack", missingPath)
    -- A registered name may contain a slash. It is a name, not a path, and its file is there.
    sender.env.MSUF_DB.target.healthBarTexture = "MSUF_Test_Missing/Fine"
    receiver.core.LSM:Register("statusbar", "MSUF_Test_Missing/Fine", receiver.core.Media.BUILTIN_BAR_TEXTURES.Blizzard)
    local text = assert(sender.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    local isKnown = receiver.core.PublicGlobals.MSUF_IsKnownFileAsset
    receiver.core.PublicGlobals.MSUF_IsKnownFileAsset = function(path)
        if type(path) == "string" and path:find("MSUF_Test_Missing", 1, true) then return false end
        return isKnown and isKnown(path)
    end
    local lines = #receiver.prints
    assert(receiver.core.PublicGlobals.MSUF_ImportFromString(text), "media-warning profile import failed")
    local warnings = assert(receiver.core.PublicGlobals.MSUF_ProfileIO_GetLastImportWarnings(),
        "import did not publish missing-texture warnings")
    local found = {}
    for _, warning in ipairs(warnings) do found[warning.label] = warning.value end
    assert(found["player.healthBarTexture"] == missingPath, "missing unit health texture was not reported")
    assert(found["gf_priority.powerBarTexture"] == missingPath, "missing Priority power texture was not reported")
    assert(found["general.healPredictionBarTexture"] == missingPath, "missing heal-prediction texture was not reported")
    -- The chat promises the fallback texture only where the bars really get one.
    local said, media = table.concat(receiver.prints, "\n", lines + 1), receiver.core.Media
    local function Reported(text) return said:find("Import warning: missing texture " .. text, 1, true) ~= nil end
    for label, value in pairs(found) do
        local path = media.ResolveTextureCandidate(value)
        assert(Reported("'" .. value .. "' in " .. label .. ". Using fallback texture.") == (path == nil),
            label .. ": wrong fallback promise in chat: " .. said)
        assert(Reported("file '" .. missingPath .. "' in " .. label .. ". Add the file and restart WoW") == (path == missingPath),
            label .. ": the chat does not say that the file is missing: " .. said)
    end
    assert(found["general.barTexture"] and found["general.castbarTexture"], "missing texture names were not reported")
    assert(not found["target.healthBarTexture"], "a registered texture name with a slash was reported as a missing file")
    assert(media.GetBarTexture() == media.BUILTIN_BAR_TEXTURES.Blizzard, "an unknown texture name did not fall back")
    assert(receiver.env.MSUF_DB.player.healthBarTexture == missingPath, "the import changed the saved texture path")
end
local live = assert(begin(Fixture("base_msuf4_castbar")))
assert(not Prepare(live))
async.env.MSUF_DB.focus.width = 173
assert(select(2, live:Step()) == true)
assert(async.env.MSUF_DB.focus.width == 173, "partial import restored a stale copy of an unrelated frame")

local pending = assert(begin(subset, "Concurrent name"))
assert(not Prepare(pending))
assert(async.core.PublicGlobals.MSUF_CreateProfile("Concurrent name"))
local afterCreate = H.Literal(async.env.MSUF_GlobalDB)
local done, ok, _, stage = pending:Step()
assert(done and ok == false and stage == "exists", "did not recheck target at commit")
assert(H.Literal(async.env.MSUF_GlobalDB) == afterCreate)

pending = assert(begin(subset))
assert(not Prepare(pending))
assert(async.core.PublicGlobals.MSUF_SwitchProfile("Concurrent name"))
local switched = H.Literal(async.env.MSUF_GlobalDB)
done, ok = pending:Step()
assert(done and ok == false, "did not reject changed profile identity")
assert(H.Literal(async.env.MSUF_GlobalDB) == switched)

pending = assert(begin(subset))
assert(not Prepare(pending))
local sameProfile = async.env.MSUF_DB
assert(async.core.PublicGlobals.MSUF_ImportFromString(subset))
assert(async.env.MSUF_DB == sameProfile)
done, ok = pending:Step()
assert(done and ok == false, "same-table synchronous import did not invalidate pending work")

pending = assert(begin(subset))
assert(not Prepare(pending))
async.core.PublicGlobals.MSUF_Profiles_SetImportVariants(false)
local optionBefore = H.Literal(async.env.MSUF_GlobalDB)
done, ok = pending:Step()
assert(done and ok == false, "did not reject changed import options")
assert(H.Literal(async.env.MSUF_GlobalDB) == optionBefore)
async.core.PublicGlobals.MSUF_Profiles_SetImportVariants(true)

pending = assert(begin(subset))
assert(not Prepare(pending))
local workbench = async.core.ProfileWorkbench
local checkpoint, currentDB = workbench.Checkpoint, async.env.MSUF_DB
local beforeRefusal, beforeName = H.Literal(async.env.MSUF_GlobalDB), async.env.MSUF_ActiveProfile
workbench.Checkpoint = function()
    assert(pending:Step() == false, "job could re-enter its own commit")
    return false, "checkpoint refused"
end
local refusal
local lines = #async.prints
done, ok, refusal = pending:Step()
workbench.Checkpoint = checkpoint
assert(done and ok == false and refusal == "checkpoint refused")
assert(Said(async, lines, refusal) == 1, "the chat does not say that the restore point before the import was refused")
assert(async.env.MSUF_DB == currentDB and H.Literal(async.env.MSUF_GlobalDB) == beforeRefusal, "a refused checkpoint changed the profile")
-- A new profile has nothing to go back to: a point would hold the factory settings and push out one of another profile.
workbench.Checkpoint = function() error("a new profile got a restore point") end
pending = assert(begin(subset, "No restore point"))
while not pending:Step() do end
workbench.Checkpoint = checkpoint
assert(async.env.MSUF_ActiveProfile == "No restore point")
assert(async.core.PublicGlobals.MSUF_SwitchProfile(beforeName))

pending = assert(begin(subset, "Combat blocked"))
assert(not Prepare(pending))
-- Signal the combat edge without running unrelated protected roster handlers.
assert(async.core.Util.InCombat("PLAYER_REGEN_DISABLED"))
local reason
done, ok, reason = pending:Step()
assert(done and ok == false and reason == "combat", "did not recheck combat before commit")
assert(not async.env.MSUF_GlobalDB.profiles["Combat blocked"])
print("profile_import_job_smoke: " .. flavor .. " historical formats, staged parity, combat and stale targets passed")
