local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
-- Stock Lua 5.1 accepts a zero divisor. WoW 12.2 raises before the checkpoint can be saved.
local source = assert(io.open(root .. "/MidnightSimpleUnitFrames/State/MSUF_ProfileWorkbench.lua", "rb"))
local compare = assert(source:read("*a"):match("local function ShareTable%b()(.-)\nend"))
source:close()
assert(not compare:match("1%s*/"), "snapshot comparison must not take the reciprocal of zero")

local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        MW.InstallNativeUnitInputs(world)
    end }, arg[3])
local M, W, F = mw.M, mw.core.ProfileWorkbench, mw.core.ProfileFields
mw.env.GetPhysicalScreenSize = function() return 1920, 1080 end -- the size of the world's UIParent
assert(W, "profile workbench is loaded on every supported client")
local db = M.EnsureDB()

-- Use the same SavedVariables shape on both sides of a save/load boundary.
do
    local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
    local global = mw.env.MSUF_GlobalDB.global
    local original = global.profileWorkbench
    local meta = { version = 1, serial = 2, points = {} }
    local function MakePoint(id, width, zero, extra)
        return { id = id, label = "Version " .. id, profile = F.ProfileName(db), bytes = 128,
            snapshot = { core = { player = { width = width }, layout = { [0] = false, name = "Layout" },
                zeros = { positive = 0, negative = -1 / math.huge },
                signed = { value = zero }, unknown = extra and { [7] = "" } or {} },
                providers = { test = { nested = { [false] = true } } } } }
    end
    local newer, older = MakePoint(2, 234, -1 / math.huge, true), MakePoint(1, 123, 0, false)
    newer.snapshot.core.keyed = { [-1 / math.huge] = false }
    older.snapshot.core.keyed = { [0] = false }
    newer.snapshot.core.mixed = { [10] = false, ["10"] = 1, [true] = "one", ["true"] = 2 }
    older.snapshot.core.mixed = { ["true"] = 2, [true] = "one", ["10"] = 1, [10] = false }
    meta.points[1], meta.points[2] = newer, older
    global.profileWorkbench = meta
    local originalText = H.Literal(meta)
    local compact = W.CompactStoredPoints
    assert(compact, "restore-point duplicate storage can be compacted before opening the menu")
    compact()
    assert(newer.snapshot.core.layout == older.snapshot.core.layout, "exact layouts did not share storage")
    assert(newer.snapshot.providers == older.snapshot.providers, "exact providers did not share storage")
    assert(newer.snapshot.core.player ~= older.snapshot.core.player, "differing settings were shared")
    assert(newer.snapshot.core.zeros == older.snapshot.core.zeros, "zeros with matching signs did not share storage")
    assert(newer.snapshot.core.signed ~= older.snapshot.core.signed, "signed zero was merged")
    assert(newer.snapshot.core.keyed ~= older.snapshot.core.keyed, "signed zero key was merged")
    assert(newer.snapshot.core.unknown ~= older.snapshot.core.unknown, "missing and explicit values were merged")
    assert(H.Literal(meta) == originalText, "saved restore points changed during compaction")
    local reload = assert(loadstring("return " .. H.Literal(meta)))()
    assert(reload.points[1].snapshot.core.layout ~= reload.points[2].snapshot.core.layout,
        "native-style serialization must recover independent legacy tables")
    local legacy = assert(loadstring("return " .. originalText))()
    assert(H.Literal(reload) == H.Literal(legacy), "legacy reload changed a restore point")
    local metadata = W.Points(true)
    assert(metadata[1].id == 2 and metadata[1].label == newer.label and metadata[1].snapshot == nil)
    assert(newer.snapshot.providers == older.snapshot.providers, "opening the list expanded restore points")
    local published = W.Points()
    assert(published[1] == newer and published[2] == older, "listing changed a public record's identity")
    published[1].snapshot.core.layout[0] = true
    assert(published[2].snapshot.core.layout[0] == false, "mutating a published point changed another version")
    compact()
    assert(published[2].snapshot.core.layout[0] == false, "compaction touched a published point")

    -- Different profiles and intervening versions may omit whole branches.
    local first, middle, last = MakePoint(5, 123, 0), MakePoint(4, 321, 0), MakePoint(3, 123, 0)
    first.snapshot.core.player.stateIconsTestMode = true
    last.snapshot.core.player.stateIconsTestMode = true
    first.snapshot.providers.test = { width = 123, stateIconsTestMode = true }
    last.snapshot.providers.test = { width = 123, stateIconsTestMode = true }
    middle.snapshot.providers = nil
    first.snapshot.core.unknown.foo = false
    local other = "Workbench alternate"
    local profiles = mw.env.MSUF_GlobalDB.profiles
    local previous = profiles[other]
    profiles[other], last.profile = {}, other
    meta.points = { first, middle, last, older }
    local before = H.Literal(meta)
    compact()
    compact()
    assert(H.Literal(meta) == before, "sharing across versions changed a saved value")
    assert(first.snapshot.core.player == last.snapshot.core.player, "a repeated setting was kept twice")
    assert(first.snapshot.providers == last.snapshot.providers, "a missing version blocked provider sharing")
    assert(first.snapshot.core.unknown ~= last.snapshot.core.unknown, "false and missing were merged")
    assert(first.snapshot.core.layout ~= older.snapshot.core.layout, "a published version became a donor")
    assert(W.Points(true)[1].id == first.id and first.snapshot.core.player.stateIconsTestMode == false)
    assert(first.snapshot.providers.test.stateIconsTestMode, "status cleanup changed a separate provider")
    local current = W.Points()[1]
    current.snapshot.providers.test.stateIconsTestMode = false
    current.snapshot.core.player.width = 77
    compact()
    assert(last.snapshot.providers.test.stateIconsTestMode and last.snapshot.core.player.width == 123,
        "publishing one profile exposed a private version from another")
    profiles[other] = previous
    global.profileWorkbench = original
end

-- Older stores can have malformed points. Compare only bounded plain trees,
-- including when the intervening record contains a secret at the same path.
do
    local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
    local env = mw.env
    local oldType, oldNumber, oldString, oldIsSecret = env.type, env.tonumber, env.tostring, env.issecretvalue
    setfenv(Secrets.Install, { _G = env })
    Secrets.Install()
    local secret, key = Secrets.New("number"), Secrets.New("string")
    assert(env.type(secret) == "number" and mw.core.Util.IsSecret(secret), "strict secret fixture is not installed")
    local global = mw.env.MSUF_GlobalDB.global
    local original = global.profileWorkbench
    local function Point(child)
        return { snapshot = { core = { branch = child } } }
    end
    local a, b = Point({ flag = false }), Point({ flag = false })
    local middle = Point(secret)
    local invalid = setmetatable({}, { __index = function() error("read through metatable") end })
    local points = { a, { snapshot = secret }, middle, { snapshot = {} }, Point(invalid), b, Secrets.New("table") }
    global.profileWorkbench = { version = 1, points = points }
    local stop = Secrets.Watch(debug.getinfo(W.CompactStoredPoints, "S").source:sub(2), { strict = true })
    W.CompactStoredPoints()
    for _, bad in ipairs({ { value = secret }, { [key] = false }, invalid }) do
        local budget = { remaining = 20 }
        assert(not W.ShareTable(bad, { value = false }, 0, budget))
        assert(not W.ShareTable({ value = false }, bad, 0, budget))
    end
    local violations = stop()
    env.type, env.tonumber, env.tostring, env.issecretvalue = oldType, oldNumber, oldString, oldIsSecret
    global.profileWorkbench = original
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(a.snapshot == b.snapshot and Secrets.IsSecret(middle.snapshot.core.branch), "malformed point changed another version")
    local left, right = {}, {}
    left.self, right.self = left, right
    local budget = { remaining = 100 }
    assert(not W.ShareTable(left, right, 0, budget) and budget.remaining == 68, "snapshot depth limit lost")
    budget.remaining = 1
    assert(not W.ShareTable({ 1, 2 }, { 1, 2 }, 0, budget) and budget.remaining == 0, "snapshot field limit lost")
end

do
    local glyph = string.char(231, 149, 140)
    for _, prefix in ipairs({ "", "A", "AB", "ABC" }) do
        assert(W.Checkpoint(prefix .. glyph:rep(32)))
        assert(W.Points(true)[1].label == prefix .. glyph:rep(math.floor((96 - #prefix) / 3)),
            "restore point label ended in a partial UTF-8 character")
    end
    assert(W.Checkpoint(("A"):rep(99)) and W.Points(true)[1].label == ("A"):rep(96))
end
local width = db.player.width
local added, pointID = W.Checkpoint("Named version")
assert(added)
db.player.width = width + 10
assert(W.Checkpoint("Changed width"))
local savedPoints = mw.env.MSUF_GlobalDB.global.profileWorkbench.points
assert(savedPoints[1].snapshot.core.target == savedPoints[2].snapshot.core.target,
    "new checkpoints keep identical subtrees shared")
db.player.width = width
assert(W.Checkpoint("Original width"))
assert(savedPoints[1].snapshot.core.player == savedPoints[3].snapshot.core.player, "a reverted edit duplicated the original")
db.player.width = width + 10
assert(W.Restore(pointID))
assert(db.player.width == width, "restore keeps the live table and restores its value")
local after = assert(W.Snapshot())
after.core.player.width = width + 33
after.core.player.offsetX = (db.player.offsetX or 0) + 17
local review = assert(W.ReviewSnapshot(after, "Selection test"))
W.Preserve(review, "positions", true)
assert(W.CommitReview(review))
assert(db.player.width == width + 33)
assert(db.player.offsetX ~= after.core.player.offsetX, "preserved placement was not imported")
assert(mw.core.History.Undo())
assert(db.player.width == width, "one undo restores an accepted import review")
-- A full profile owns nameplate typography in Core, even with no Suite provider.
do
    local original = db.nameplates
    db.nameplates = { fontOverride = true, fontSize = 21, boldText = true, fontKey = "FRIZQT", noOutline = false, textBackdrop = true }
    assert(mw.core.History.ClearHistory()) -- baseline after seeding the fixture outside the menu
    local incoming = assert(W.Snapshot())
    incoming.core.nameplates = { fontOverride = true, fontSize = 35, boldText = false, noOutline = true, textBackdrop = false, nameFormat = "CUT" }
    local changes = assert(W.ReviewSnapshot(incoming, "Nameplate text"))
    local rows = {}
    for _, change in ipairs(changes.changes) do
        if change.path[1] == "nameplates" then rows[change.path[2]] = change end
    end
    assert(rows.fontSize and rows.fontSize.before == 21 and rows.fontSize.value == 35, "missing Core nameplate font review")
    assert(rows.fontKey.remove and rows.boldText.value == false, "nameplate reset or explicit false lost")
    assert(not F.Path(rows.fontSize.path) and not F.ValidatePatch({ rows.fontSize }),
        "review-only nameplate settings leaked into variants or sync")
    W.Preserve(changes, "fonts", true)
    assert(not rows.fontSize.selected and not rows.fontKey.selected, "keep fonts overlooked nameplates")
    assert(not rows.boldText.selected and not rows.noOutline.selected and not rows.textBackdrop.selected,
        "keep fonts overlooked nameplate font styles")
    assert(rows.nameFormat.selected, "keep fonts also blocked name formatting")
    W.Preserve(changes, "fonts", false)
    assert(rows.boldText.selected and rows.noOutline.selected and rows.textBackdrop.selected)
    rows.boldText.selected = false
    assert(W.CommitReview(changes))
    assert(db.nameplates.fontSize == 35 and db.nameplates.fontKey == nil and db.nameplates.boldText == true,
        "review failed to apply exactly the chosen nameplate changes")
    assert(mw.core.History.Undo() and db.nameplates.fontSize == 21 and db.nameplates.fontKey == "FRIZQT")
    db.nameplates = original
    assert(mw.core.History.ClearHistory())
end
-- Style values and per-key ownership travel together, independently of names, bar effects and geometry.
do
    local oldOwners = db.target.fontStyle
    local incoming = assert(W.Snapshot())
    local core = incoming.core
    local frames = { "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena",
        "gf_party", "gf_raid", "gf_mythicraid" }
    for _, key in ipairs(frames) do
        local group = key:sub(1, 3) == "gf_"
        local conf = core[key] or {}
        core[key] = conf
        conf.textBackdrop = not conf.textBackdrop
        conf.fontStyle = { textBackdrop = true, nameFormat = true }
        if group then
            conf.fontOutline, conf.fontStyle.fontOutline = "THICKOUTLINE", true
        else
            conf.boldText, conf.noOutline = not conf.boldText, not conf.noOutline
            conf.fontStyle.boldText, conf.fontStyle.noOutline = true, false
        end
    end
    db.target.fontStyle = { textBackdrop = false, noOutline = true, boldText = false }
    core.general.noOutline, core.general.boldText, core.general.textBackdrop = true, false, not db.general.textBackdrop
    core.player.width = width + 15
    core.player.nameFormat = "ABBREV"
    assert(mw.core.History.ClearHistory())
    local changes = assert(W.ReviewSnapshot(incoming, "Text style"))
    W.Preserve(changes, "fonts", true)
    local owners = {}
    for _, change in ipairs(changes.changes) do
        local path = change.path
        local key = path[#path]
        if path[1] == "player" and path[2] == "fontStyle" then owners[key] = change end
        if key == "boldText" or key == "noOutline" or key == "textBackdrop" or key == "fontOutline" then
            assert(not change.selected, "keep fonts overlooked " .. table.concat(path, "."))
        elseif key == "nameFormat" or key == "width" then
            assert(change.selected, "keep fonts blocked " .. table.concat(path, "."))
        end
    end
    local unrelated = { changes = {
        { path = { "general", "outline" }, selected = true },
        { path = { "swingTimers", "other", "outline" }, selected = true },
        { path = { "swingTimers", "off", "border", "outline" }, selected = true },
        { path = { "swingTimers", "main", "outline" }, provider = true, selected = true },
        { path = { "foreign", "player", "textBackdrop" }, provider = true, selected = true },
        { path = { "suiteModules", "other", "boldText" }, selected = true },
        { path = { "player", "other", "noOutline" }, selected = true },
    } }
    W.Preserve(unrelated, "fonts", true)
    for _, item in ipairs(unrelated.changes) do assert(item.selected) end
    assert(W.CommitReview(changes))
    assert(db.player.width == width + 15 and db.player.nameFormat == "ABBREV" and db.player.fontStyle.nameFormat == true)
    assert(db.target.fontStyle.textBackdrop == false and db.target.fontStyle.noOutline == true and db.target.fontStyle.boldText == false)
    assert(mw.core.History.Undo() and db.player.width == width)
    assert(owners.nameFormat and owners.textBackdrop)
    local manual = assert(W.ReviewSnapshot(incoming, "Individual style fields"))
    for _, change in ipairs(manual.changes) do
        local path = change.path
        if path[1] == "player" and path[2] == "fontStyle" and path[3] == "nameFormat" then change.selected = false end
    end
    assert(W.CommitReview(manual))
    assert(db.player.fontStyle.textBackdrop and not db.player.fontStyle.nameFormat and db.player.nameFormat == "ABBREV")
    assert(mw.core.History.Undo() and db.player.width == width)
    local remove = assert(W.Snapshot())
    remove.core.target.fontStyle = nil
    local reset = assert(W.ReviewSnapshot(remove, "Remove ownership"))
    assert(W.CommitReview(reset))
    assert(db.target.fontStyle == nil, "removing a complete style map left an empty override")
    assert(mw.core.History.Undo() and db.target.fontStyle.textBackdrop == false)
    db.target.fontStyle = oldOwners
    assert(mw.core.History.ClearHistory())
end
-- Forever labels the timer's text flags "Font outline". The bar itself remains independently selectable.
if flavor == "Forever" then
    local timer, hands = assert(mw.core.SwingTimer), { "main", "off", "ranged" }
    local old = F.CopySnapshot(db.swingTimers)
    for i, hand in ipairs(hands) do
        assert(timer.Store(hand, "outline", i == 2 and "THICKOUTLINE" or ""))
        assert(timer.Store(hand, "fontSize", 10 + i))
        assert(timer.Store(hand, "width", 240 + i))
    end
    assert(mw.core.History.ClearHistory())
    local incoming = assert(W.Snapshot())
    for i, hand in ipairs(hands) do
        local bar = incoming.core.swingTimers[hand]
        bar.outline, bar.fontSize, bar.width = i == 2 and "" or "THICKOUTLINE", 16 + i, 310 + i
    end
    local review = assert(W.ReviewSnapshot(incoming, "Timer text"))
    W.Preserve(review, "fonts", true)
    for _, change in ipairs(review.changes) do
        if change.path[1] == "swingTimers" then
            assert(change.selected == (change.path[3] == "width"), table.concat(change.path, "."))
        end
    end
    assert(W.CommitReview(review))
    for i, hand in ipairs(hands) do
        assert(timer.Get(hand, "outline") == (i == 2 and "THICKOUTLINE" or ""))
        assert(timer.Get(hand, "fontSize") == 10 + i and timer.Get(hand, "width") == 310 + i)
    end
    assert(mw.core.History.Undo() and timer.Get("off", "width") == 242)
    local manual = assert(W.ReviewSnapshot(incoming, "Timer text selection"))
    for _, change in ipairs(manual.changes) do
        if table.concat(change.path, ".") == "swingTimers.off.outline" then change.selected = false end
    end
    assert(W.CommitReview(manual))
    assert(timer.Get("off", "outline") == "THICKOUTLINE" and timer.Get("main", "outline") == "THICKOUTLINE")
    assert(timer.Get("off", "fontSize") == 18 and timer.Get("off", "width") == 312)
    assert(mw.core.History.Undo() and timer.Get("main", "outline") == "")
    db.swingTimers.off = nil
    assert(mw.core.History.ClearHistory())
    local sparse = assert(W.ReviewSnapshot(incoming, "First off-hand timer"))
    W.Preserve(sparse, "fonts", true)
    assert(W.CommitReview(sparse))
    assert(timer.Get("off", "outline") == timer.Default("off", "outline") and timer.Get("off", "fontSize") == timer.Default("off", "fontSize"))
    assert(timer.Get("off", "width") == 312 and mw.core.History.Undo())
    db.swingTimers = old
    assert(mw.core.History.ClearHistory())
end
-- Every kind of saved place stays with "Keep positions"; the sizes and growth directions beside them are imported.
do
    local growth = db.auras3.shared.buffGrowthX == "LEFT" and "RIGHT" or "LEFT"
    local rows = { -- path, the player's value, the imported value, and whether it is no place
        { { "gf_raid", "tier25X" }, -300, -500 }, { { "gf_raid", "tier25Y" }, 100, 200 }, { { "gf_party", "petsX" }, 30, 70 },
        { { "gf_party", "roleIconY" }, 3, 9 }, { { "general", "gcdBarX" }, 30, 70 },
        { { "player", "detachedPowerBarOriginX" }, 11, 111 }, { { "player", "detachedPowerBarOriginY" }, -22, -222 },
        { { "player", "point" }, "TOPLEFT", "CENTER" }, { { "player", "relativePoint" }, "BOTTOM", "CENTER" },
        { { "player", "portraitDetachedPoint" }, "LEFT", "RIGHT" }, { { "gf_party", "portraitDetachedTo" }, "TOP", "BOTTOM" },
        { { "gf_raid", "targetsAttachPoint" }, "LEFT", "TOP" }, { { "gf_priority", "attachGap" }, 8, 60 },
        { { "bars", "playerHPBarGap" }, 2, 40 }, { { "general", "minimapIconDB", "minimapPos" }, 100, 300 },
        { { "gf_raid", "tier25Width" }, 60, 90, true },
        { { "auras3", "shared", "buffGrowthX" }, db.auras3.shared.buffGrowthX, growth, true },
    }
    for _, row in ipairs(rows) do
        row.original = F.Read(db, row[1])
        F.Write(db, row[1], row[2])
    end
    local import = assert(W.Snapshot())
    for _, row in ipairs(rows) do F.Write(import.core, row[1], row[3]) end
    local places = assert(W.ReviewSnapshot(import, "Places"))
    W.Preserve(places, "positions", true)
    assert(W.CommitReview(places))
    for _, row in ipairs(rows) do
        local want, now = row[4] and row[3] or row[2], F.Read(db, row[1])
        assert(now == want, ("Keep positions: %s should be %s after the import, but is %s"):format(table.concat(row[1], "."), want, tostring(now)))
        F.Write(db, row[1], row.original)
    end
end
-- The Suite saves its places through a provider: the side they hang on stays together with their offsets.
do
    local function Modules(imported)
        return {
            actionbars = { bar1Point = imported and 5 or 8, bar1X = imported and 1 or 0, bar1KeybindPoint = imported and 7 or 3 },
            dataTexts = { bar1Point = imported and 2 or 9, bar1Dock = imported and 2 or 1, bar12MinimapDock = imported,
                bar1MinimapDockGap = imported and 12 or 0, minimizedWindowsPoint = imported and 8 or 3, bar1Height = imported and 30 or 20 },
            cooldownManager = { ess_anchor = imported and 1 or 2, ess_side = imported and 2 or 1, ess_gap = imported and 16 or 2,
                ess_x = imported and 9 or 0, ess_spacing = imported and 7 or 3 },
            tooltipDetails = { cursorPoint = imported and 2 or 3, cursorX = imported and 5 or 16 },
        }
    end
    local imports = { bar1Height = true, ess_spacing = true }
    local saved = { suite = { modules = Modules(false) } }
    W.RegisterProvider("suiteSkin", { Capture = function() return saved end, Restore = function(value) saved = value return true end })
    local import = assert(W.Snapshot())
    import.providers.suiteSkin.suite.modules = Modules(true)
    local places = assert(W.ReviewSnapshot(import, "Suite places"))
    W.Preserve(places, "positions", true)
    assert(W.CommitReview(places))
    for module, settings in pairs(Modules(false)) do
        for key, own in pairs(settings) do
            local want, now = imports[key] and Modules(true)[module][key] or own, saved.suite.modules[module][key]
            assert(now == want, ("Keep positions: %s.%s should be %s after the import, but is %s"):format(module, key, tostring(want), tostring(now)))
        end
    end
    W.RegisterProvider("suiteSkin", { Capture = function() return {} end, Restore = function() return true end })
end
-- A setting the profile always derives from another one is offered once: its own row would decide nothing.
do
    local general, S = db.general, F.CopySnapshot(db.general)
    local import = assert(W.Snapshot())
    local derived = {
        castbarPlayerBackend = { "BLIZZARD", enablePlayerCastbar = false }, castbarTargetBackend = { "HIDE", enableTargetCastbar = false },
        castbarFocusBackend = { "HIDE", enableFocusCastbar = false }, bossCastbarBackend = { "HIDE", enableBossCastbar = false },
        arenaCastbarBackend = { "HIDE", enableArenaCastbar = false },
        barMode = { "class", darkMode = false, useClassColors = true },
        barBgColorMode = { "class", barBgMatchHPColor = false, barBgClassColor = true },
        absorbTextMode = { 1, enableAbsorbBar = false },
    }
    for owner, set in pairs(derived) do
        for key, value in pairs(set) do
            if key == 1 then key = owner else general[key] = not value end
            import.core.general[key] = value
        end
    end
    for _, key in ipairs({ "castbarPlayerBackend", "castbarTargetBackend", "castbarFocusBackend", "bossCastbarBackend", "arenaCastbarBackend" }) do
        general[key] = "MSUF"
    end
    general.barMode, general.barBgColorMode, general.absorbTextMode = "dark", "match_health", 2
    local rows = {}
    for _, change in ipairs(assert(W.ReviewSnapshot(import, "Derived")).changes) do
        if change.path[1] == "general" then rows[change.path[2]] = true end
    end
    for key in pairs(general) do general[key] = nil end
    for key, value in pairs(import.core.general) do general[key] = value end
    local listed = {}
    for _, change in ipairs(assert(W.Changes())) do
        if change.path[1] == "general" then listed[change.path[2]] = true end
    end
    for owner, set in pairs(derived) do
        assert(rows[owner], "the import review lost " .. owner)
        for key in pairs(set) do
            if key ~= 1 then
                assert(not rows[key], "the import review offers " .. key .. " beside " .. owner)
                assert(not (listed[owner] and listed[key]), "the changed settings list " .. key .. " beside " .. owner)
            end
        end
    end
    assert(listed.castbarTargetBackend and listed.castbarPlayerBackend, "the changed settings lost the castbar choice")
    for key in pairs(general) do general[key] = nil end
    for key, value in pairs(S) do general[key] = value end
end
-- Returning just the enable switch to base leaves a valid backend-only variant.
do
    local variants, backend = mw.core.ProfileVariants, mw.core.Castbars.Backend
    local units = { "target", "focus", "boss", "arena", "player" }
    local patch, original, baseWidth = {}, db.profileVariants, db.target.width
    for _, unit in ipairs(units) do
        backend.Set(unit, "MSUF", db.general)
        patch[#patch + 1] = { path = { "general", backend.BackendKey(unit) }, value = "HIDE" }
    end
    db.profileVariants = assert(variants.Validate({ version = 1, entries = { { name = "Hidden", patch = patch } } }))
    local incoming = assert(W.Snapshot())
    incoming.core.target.width = baseWidth + 17
    assert(variants.Resolve(db))
    for _, unit in ipairs(units) do
        assert(backend.Get(unit, db.general) == "HIDE" and db.general[backend.LegacyEnableKey(unit)] == false)
    end
    local review = assert(W.ReviewSnapshot(incoming, "Backend overlay"))
    for _, unit in ipairs(units) do
        local key = backend.LegacyEnableKey(unit)
        assert(review.before.core.general[key] == true, "backend overlay leaked into the base: " .. key)
        assert(not variants.Source({ "general", key }), "a derived switch has no variant owner")
    end
    assert(#review.changes == 1 and F.Equal(review.changes[1].path, { "target", "width" }))
    local previous = savedPoints[1]
    review.changes[1].selected = false
    assert(W.CommitReview(review) and db.target.width == baseWidth and savedPoints[1] == previous)
    review.changes[1].selected = true
    assert(W.CommitReview(review) and db.target.width == baseWidth + 17)
    assert(savedPoints[1] ~= previous and savedPoints[1].automatic and savedPoints[1].snapshot.core.general.enableTargetCastbar == true)
    variants.Restore()
    for _, unit in ipairs(units) do
        assert(db.general[backend.LegacyEnableKey(unit)] == true and db.general[backend.BackendKey(unit)] == "MSUF")
    end
    db.profileVariants = original
end
do
    local variants, backend = mw.core.ProfileVariants, mw.core.Castbars.Backend
    local flag = { "general", "enableTargetCastbar" }
    local overlay = { name = "Show", patch = { { path = { "general", "castbarTargetBackend" }, value = "MSUF" } } }
    local explicit = { name = "Switch", patch = { { path = flag, value = true } } }
    local function Check(base, entries, owner)
        local profile = { general = { castbarTargetBackend = "HIDE", enableTargetCastbar = base },
            profileVariants = { version = 1, entries = entries } }
        assert(variants.Resolve(profile, {}))
        assert(backend.Get("target", profile.general) == "MSUF" and profile.general.enableTargetCastbar == true)
        assert(variants.Source(flag) == owner and variants.Source({ "general" }))
        if owner then profile.general.enableTargetCastbar = false end
        variants.Restore()
        assert(profile.general.enableTargetCastbar == base and profile.general.castbarTargetBackend == "HIDE")
        if owner then assert(variants.Find(profile, owner).patch[1].value == false) end
    end
    Check(nil, { overlay })
    Check(false, { overlay })
    Check(false, { explicit, overlay }, "Switch")
    Check(false, { overlay, explicit }, "Switch")
end
assert(W.CommitReview(assert(W.ReviewSnapshot(after, "Second review"))))
local stale = assert(W.ReviewSnapshot(after, "Stale test"))
db.player.width = width + 34
assert(W.CommitReview(stale) == false, "stale reviews must not overwrite intervening edits")
local external = { color = 1 }
W.RegisterProvider("test", {
    Capture = function() return external end,
    AcceptsImport = function(text) return text == "review-provider" end,
    PrepareImport = function() return { provider = { color = 3, custom = true } } end,
    ValidateReview = function(value)
        if value.color == 3 and not value.custom then return false, "Select a custom color" end
        return true
    end,
    Restore = function(value)
        external = value
        return value.color ~= 2
    end,
})
do
    local changes = assert(W.ReviewImport("review-provider"))
    local serial = mw.env.MSUF_GlobalDB.global.profileWorkbench.serial
    for _, change in ipairs(changes.changes) do change.selected = change.path[2] == "color" end
    local ok, why = W.CommitReview(changes)
    assert(not ok and why == "Select a custom color", "the provider must see the final selection")
    assert(external.color == 1 and mw.env.MSUF_GlobalDB.global.profileWorkbench.serial == serial)
    for _, change in ipairs(changes.changes) do change.selected = true end
    assert(W.CommitReview(changes) and external.custom and external.color == 3)
    assert(mw.core.History.Undo() and external.color == 1 and not external.custom)
end
local restore = assert(W.Snapshot())
restore.providers.test.color = 2
do
    local kept = { unpack(savedPoints) }
    assert(W.ApplySnapshot(restore, "Provider failure") == false)
    assert(external.color == 1, "failed provider is rolled back")
    assert(#savedPoints == #kept, "a refused restore added a point")
    for i, point in ipairs(kept) do
        assert(savedPoints[i] == point, "a refused restore displaced a point")
    end
    -- If the provider refuses both writes, the automatic point is the user's recovery path.
    external.color = 2
    local ok, why = W.ApplySnapshot(restore, "Failed rollback")
    assert(ok == false and why:find("rollback failed", 1, true))
    assert(savedPoints[1].automatic and savedPoints[1].label == "Failed rollback"
        and savedPoints[1].snapshot.providers.test.color == 2, "a failed rollback lost its recovery point")
    external.color = 1
end
-- A restored version belongs to the active profile; its sync members keep their shared provider settings.
do
    local S, active = mw.core.ProfileSync, mw.env.MSUF_ActiveProfile
    local profiles = mw.env.MSUF_GlobalDB.profiles
    profiles.Member = F.CopySnapshot(db)
    local member = { color = 1 }
    F.RegisterExternal("suiteModules", {
        Resolve = function(name)
            if name == "Member" then return { test = member } elseif name == active then return { test = external } end
        end,
        Owner = function() return "suite:test" end,
    })
    assert(S.Replace({ { name = "Shared", members = { [active] = true, Member = true },
        modules = { unitframes = true, ["suite:test"] = true }, exclude = {} } }))
    local function Member() return mw.core.ProfileNormalize.ResolveStoredProfile(profiles.Member).player.width end
    local width = db.player.width
    local saved, id = W.Checkpoint("Shared version")
    assert(saved)
    local storedProvider = savedPoints[1].snapshot.providers.test
    external = { color = 3 }
    assert(S.Flush() and member.color == 3, "a shared provider edit did not sync")
    db.player.width = width + 5
    assert(W.Restore(id) and external.color == 1 and db.player.width == width, "the synced profile was not restored")
    assert(external ~= storedProvider, "provider restore exposed the saved version for writing")
    assert(member.color == 3, "a restored version overwrote the shared provider settings of a sync member")
    assert(Member() == width + 5, "an edit made before the restore did not reach the sync member")
    external = { color = 4 }
    assert(S.Flush() and member.color == 4, "an edit after the restore did not sync")
    local broken = assert(W.Snapshot())
    broken.providers.test.color = 2
    assert(W.ApplySnapshot(broken, "Provider failure") == false and external.color == 4)
    assert(S.Flush() and member.color == 4, "a rolled back restore reached the sync member")
    assert(S.Replace({}))
    F.RegisterExternal("suiteModules", { Resolve = function() end })
    profiles.Member = nil
end
-- A provider can carry MSUF's own nameplate settings: what the review accepts of them stays after the commit.
do
    local Settings, reason = mw.core.NameplateSettings, "none"
    local text, switch = F.CopySnapshot(db.nameplates), db.general.kickReadyShowNameplates
    W.RegisterProvider("plates", {
        NameplateSettings = "shared",
        Capture = function() return { shared = (Settings.Capture()) } end,
        Restore = function(value, why) reason = why return value.shared.nameplates.fontSize ~= 99 end,
    })
    local function Review(edit, keep)
        local snapshot = assert(W.Snapshot())
        edit(snapshot.providers.plates.shared, snapshot.core)
        local plates = assert(W.ReviewSnapshot(snapshot, "Nameplates"))
        for _, change in ipairs(plates.changes) do change.selected = change.path[#change.path] ~= keep end
        return W.CommitReview(plates)
    end
    db.general.kickReadyShowNameplates = false
    local before = Settings.Capture().nameplates
    assert(Review(function(shared)
        shared.nameplates.fontSize, shared.nameplates.nameFontSize = 23, 27
        shared.general.kickReadyShowNameplates = true
    end, "nameFontSize"))
    assert(reason == nil, "a provider restore got a history reason")
    assert(db.general.kickReadyShowNameplates == true, "the commit dropped the accepted nameplate switch")
    if Settings.HasFontScope() then
        assert(db.nameplates and db.nameplates.fontSize == 23, "the commit dropped the accepted nameplate font")
        assert(db.nameplates.fontOverride and db.nameplates.nameFontSize == before.nameFontSize, "a kept nameplate font changed")
        assert(Review(function(shared) shared.nameplates.fontSize, shared.clear = 99, nil end) == false
            and db.nameplates.fontSize == 23, "a failed provider changed the nameplate font")
        assert(Review(function(shared) shared.nameplates.fontSize, shared.clear = nil, { "nameplates.fontSize" } end))
        assert(db.nameplates.fontSize == nil, "an accepted nameplate reset did not reach the profile")
    end
    assert(Review(function(shared, core)
        shared.nameplates.fontSize, core.general.kickReadyShowNameplates = 24, false
    end) and db.general.kickReadyShowNameplates == false, "the provider's nameplate part overwrote another accepted change")
    db.nameplates, db.general.kickReadyShowNameplates = text, switch
end
for i = 1, 16 do assert(W.Checkpoint("Version " .. i)) end
assert(#W.Points() <= 12, "history is bounded")
-- The harness runs no OnUpdate: build the open bodies the page defers to later frames, as the client's next frames do.
local function BuildDeferred()
    for _, body in pairs(M.cache.profiles.sections) do
        if body._msuf2CollapsibleEntry.open then M.Widgets.EnsureSectionContent(body) end
    end
end
assert(mw:Select("profiles"))
mw:RunTimers()
M.Theme.StopAllMenuAnimations()
BuildDeferred()
local page = assert(M.cache.profiles)
assert(#page.searchWidgets > 20, "normal menu exposes actionable workbench controls")
local function Control(suffix)
    for _, widget in ipairs(page.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and (record.controlId:sub(-#suffix) == suffix
            or record.controlId:find("." .. suffix .. ".s", 1, true)) then return widget end
    end
    error("missing workbench control " .. suffix)
end
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local function WithEdit(id, value, finish)
    local box = Control(id)
    assert(box:IsEnabled(), id)
    local initial, set, clear, has = box:GetText(), box.SetText, box.ClearFocus, box.HasFocus
    local focused, keyboardFocus = box, mw.env.GetCurrentKeyBoardFocus
    mw.env.GetCurrentKeyBoardFocus = function() return focused end
    function box:HasFocus() return focused == self end
    function box:ClearFocus()
        if focused ~= self then return end
        focused = nil
        MW.FireScript(self, "OnEditFocusLost")
    end
    function box:SetText(text)
        set(self, text)
        MW.FireScript(self, "OnTextChanged", false)
    end
    MW.FireScript(box, "OnEditFocusGained")
    if value then
        set(box, value)
        MW.FireScript(box, "OnTextChanged", true)
    end
    finish(box, initial, set)
    mw.env.GetCurrentKeyBoardFocus = keyboardFocus
    box.SetText, box.ClearFocus, box.HasFocus = set, clear, has
    assert(not focused, id .. " retained keyboard focus")
end
local function Edit(id, value, key, refresh)
    WithEdit(id, value, function(box, initial)
        if refresh then mw:RunTimers() end
        MW.FireScript(box, key)
        assert(box:GetText() == (key == "OnEscapePressed" and initial or value), id)
    end)
end
local function CancelFilter(prefix, refresh)
    local find, picker = prefix .. ".find", prefix .. ".change"
    local previous = Control(find):GetText()
    assert(Control(picker):IsEnabled())
    Edit(find, "unmatched workbench text", "OnEscapePressed", refresh)
    mw:RunTimers()
    assert(Control(find):GetText() == previous and Control(picker):IsEnabled(), find .. " kept a cancelled filter")
end
local function RestartFilteredReview(prefix, restart)
    local find, picker = prefix .. ".find", prefix .. ".change"
    for _, confirmed in ipairs({ true, false }) do
        for _, refresh in ipairs({ true, false }) do
            Edit(find, confirmed and "old filter" or "", "OnEnterPressed")
            mw:RunTimers()
            local draft
            if not confirmed then draft = "unconfirmed draft" end
            WithEdit(find, draft, function(box, _, set)
                mw:RunTimers()
                restart()
                if refresh then mw:RunTimers() end
                assert(box:HasFocus(), find .. " lost focus on restart")
                set(box, box:GetText() .. "i")
                MW.FireScript(box, "OnTextChanged", true)
                MW.FireScript(box, "OnEnterPressed")
            end)
            Edit(find, "discard this", "OnEscapePressed", refresh)
            mw:RunTimers()
            assert(Control(find):GetText() == "i" and Control(picker):IsEnabled(), find .. " kept the old prefix")
        end
    end
    for _, refresh in ipairs({ false, true }) do
        restart()
        Edit(find, "confirmed unmatched", "OnEnterPressed")
        Edit(find, nil, "OnEscapePressed", refresh)
        mw:RunTimers()
        assert(Control(find):GetText() == "confirmed unmatched" and not Control(picker):IsEnabled(),
            find .. " lost the new review's confirmed filter on immediate refocus")
    end
    WithEdit(find, "old draft", function(box)
        restart()
        MW.FireScript(box, "OnEscapePressed")
    end)
    WithEdit(find, nil, function(box)
        assert(box:GetText() == "", find .. " reused the old filter on immediate refocus")
        MW.FireScript(box, "OnEscapePressed")
    end)
    mw:RunTimers()
    assert(Control(find):GetText() == "" and Control(picker):IsEnabled(), find .. " restored a stale filter")
    for _, text in ipairs({ "different filter", "" }) do
        for _, timing in ipairs({ "before refresh", "after refresh", "after typing before refresh" }) do
            Edit(find, "previous unmatched filter", "OnEnterPressed")
            mw:RunTimers()
            assert(not Control(picker):IsEnabled())
            WithEdit(find, text, function(box)
                mw:RunTimers()
                restart()
                if timing == "after refresh" then mw:RunTimers() end
                if timing == "after typing before refresh" then
                    box:SetText("typed before redraw")
                    MW.FireScript(box, "OnTextChanged", true)
                end
                assert(box:HasFocus(), find .. " lost focus during review")
                MW.FireScript(box, "OnEscapePressed")
            end)
            mw:RunTimers()
            assert(Control(find):GetText() == "" and Control(picker):IsEnabled(), find .. " kept a filter on Escape " .. timing)
        end
    end
end
Control("version.save"):Click()
mw:RunTimers()
assert(#W.Points() > 0)
assert(mw.core.ProfileVariants.Validate({ version = 1, entries = {
    { name = "Wide", conditions = { display = { minWidth = 1920, minAspect = 2 } }, patch = {} },
} }))
assert(not mw.core.ProfileVariants.Validate({ version = 1, entries = {
    { name = "Invalid", conditions = { display = { minWidth = 3000, maxWidth = 1000 } }, patch = {} },
} }))
local variants = mw.core.ProfileVariants
local mode = false
local input, original = mw.env.InputUtil, db.profileVariants
mw.env.InputUtil = { IsGamepadUIEnabled = function() return mode end }
db.profileVariants = assert(variants.Validate({ version = 1, entries = {
    { name = "Gamepad layout", conditions = { inputMode = "gamepad" }, patch = {} },
    { name = "Keyboard layout", conditions = { inputMode = "keyboard" }, patch = {} },
} }))
assert(variants.MatchSignature(db) == (flavor == "Forever" and 2 or 0))
mode = true
assert(variants.MatchSignature(db) == (flavor == "Forever" and 1 or 0))
db.profileVariants, mw.env.InputUtil = original, input
do
    local base = db.player.width
    local partyX = db.gf_party.offsetX or 0
    local activeSpec = variants.Context(db).spec
    local otherTankSpec = tostring(activeSpec == 66 and 73 or 66)
    db.profileVariants = assert(variants.Validate({ version = 1, entries = {
        { name = "Healer", conditions = { manual = true }, patch = {
            { path = { "player", "width" }, value = base + 20 },
            { path = { "gf_party", "offsetX" }, value = partyX + 180 },
        } },
        { name = "Tank", conditions = { specs = { [otherTankSpec] = true } }, patch = {
            { path = { "gf_party", "offsetX" }, value = partyX - 120 },
        } },
        { name = "DPS", patch = {
            { path = { "player", "width" }, value = base + 10 },
            { path = { "gf_party", "offsetX" }, value = partyX + 40 },
        } },
    } }))
    assert(variants.ApplyEquipmentVariant("Healer"))
    assert(db.player.width == base + 20 and db.gf_party.offsetX == partyX + 180,
        "the assigned equipment variant must win an automatic layout")
    assert(variants.ApplyEquipmentVariant("Healer") and db.player.width == base + 20,
        "re-equipping the set toggled its variant off")
    assert(variants.ApplyEquipmentVariant("Tank") and db.gf_party.offsetX == partyX - 120,
        "the Tank equipment variant could not override a different native specialization")
    assert(variants.Context(db).spec == activeSpec, "an equipment variant changed the native specialization")
    assert(variants.ApplyEquipmentVariant(nil) and db.player.width == base + 10 and db.gf_party.offsetX == partyX + 40,
        "clearing the equipment override did not resume the normal variant conditions")
    variants.Restore()
    db.profileVariants = original
    variants.ResolveCurrent()
end
do
    -- A layout whose recording cannot start leaves no empty variant behind: the same name works on the next try.
    local sync = mw.core.ProfileSync
    local flush, before = sync.Flush, db.profileVariants
    sync.Flush = function() return false, "refused" end
    local ok, why = W.BeginDisplayLayout("Desk")
    sync.Flush = flush
    assert(ok == false and why == "refused", "the refused layout recording was not reported")
    assert(F.Equal(db.profileVariants, before), "a refused layout recording left its variant behind")
    assert(W.BeginDisplayLayout("Desk"), "the layout name stayed blocked after a refused recording")
    assert(variants.RecordingName() == "Desk" and variants.CancelRecording())
    assert(variants.Replace(db, before))
end
do
    local bounds = { minWidth = 900, minAspect = 1, maxWidth = 3000, maxAspect = 3 }
    local other = { minWidth = 1400, minAspect = 1.2, maxWidth = 3100, maxAspect = 2.8 }
    assert(variants.Replace(db, { version = 1, entries = {
        { name = "Desk", conditions = { display = bounds }, patch = {} },
        { name = "Other", conditions = { display = other }, patch = {} },
    } }))
    M.ProfileWorkbenchUI.Refresh()
    mw:RunTimers()
    local display = page.sections.workbench_display
    display._msuf2CollapsibleEntry.SetOpenImmediate(true)
    M.Widgets.EnsureSectionContent(display)
    Control("display.variant")._msuf2OnValueChanged("Desk")
    mw:RunTimers()
    Edit("display.width", "1200", "OnEnterPressed")
    Control("display.save"):Click()
    mw:RunTimers()
    assert(variants.Find(db, "Desk").conditions.display.minWidth == 1200, "Enter lost the new width")
    Edit("display.width", "1600", "OnEscapePressed")
    Edit("display.aspect", "1.5", "OnEscapePressed")
    Edit("display.maxwidth", "2500", "OnEscapePressed")
    Edit("display.maxaspect", "2.5", "OnEscapePressed")
    Control("display.save"):Click()
    mw:RunTimers()
    local saved = variants.Find(db, "Desk").conditions.display
    assert(saved.minWidth == 1200 and saved.minAspect == 1 and saved.maxWidth == 3000 and saved.maxAspect == 3,
        "Save used cancelled display bounds")
    local function SelectVariant(name)
        Control("display.variant")._msuf2OnValueChanged(name)
        mw:RunTimers()
    end
    for _, field in ipairs({
        { id = "display.width", key = "minWidth", draft = "1600", edit = "1750" },
        { id = "display.aspect", key = "minAspect", draft = "1.2", edit = "1.4" },
        { id = "display.maxwidth", key = "maxWidth", edit = "2750" },
        { id = "display.maxaspect", key = "maxAspect", draft = "2.5", edit = "2.6" },
    }) do
        WithEdit(field.id, field.draft, function(box)
            SelectVariant("Other")
            assert(not box:HasFocus() and box:GetText() == tostring(other[field.key]), field.id .. " carried an edit into Other")
        end)
        Edit(field.id, field.edit, "OnEscapePressed")
        Control("display.save"):Click()
        mw:RunTimers()
        assert(F.Equal(variants.Find(db, "Other").conditions.display, other), field.id .. " changed Other after refocus")
        for _, refresh in ipairs({ false, true }) do
            for _, typed in ipairs({ false, true }) do
                local name = typed and "Other" or "Desk"
                Control("display.variant")._msuf2OnValueChanged(name)
                WithEdit(field.id, typed and field.edit or nil, function(box)
                    if refresh then mw:RunTimers() end
                    MW.FireScript(box, "OnEscapePressed")
                    local expected = typed and other or saved
                    assert(box:GetText() == tostring(expected[field.key]), field.id .. " restored the old variant after early focus")
                end)
                Control("display.save"):Click()
                mw:RunTimers()
                assert(F.Equal(variants.Find(db, "Other").conditions.display, other), field.id .. " changed Other")
                assert(F.Equal(variants.Find(db, "Desk").conditions.display, saved), field.id .. " changed Desk")
            end
        end
        SelectVariant("Desk")
    end
    Edit("display.name", "Current layout", "OnEnterPressed")
    WithEdit("display.name", "Pending layout", function(box)
        SelectVariant("Other")
        assert(box:HasFocus() and box:GetText() == "Pending layout", "variant switch disrupted a separate draft")
        MW.FireScript(box, "OnEscapePressed")
        assert(box:GetText() == "Current layout", "variant switch reset the layout name")
    end)
    Edit("display.name", "", "OnEnterPressed")
    local keyboardFocus = mw.env.GetCurrentKeyBoardFocus
    local foreign = { ClearFocus = function() error("variant switch cleared an unrelated edit box") end }
    mw.env.GetCurrentKeyBoardFocus = function() return foreign end
    SelectVariant("Desk")
    mw.env.GetCurrentKeyBoardFocus = keyboardFocus
    Edit("display.name", "Discard layout", "OnEscapePressed")
    Control("display.record"):Click()
    assert(not variants.RecordingName(), "a cancelled name started a recording")
    assert(variants.Replace(db, original))
    if flavor == "Mainline" then
        local api, spec = mw.core.PublicGlobals, mw.core.Specialization
        local getIndex, getInfo = spec.GetSpecialization, spec.GetSpecializationInfo
        local source, target = mw.env.MSUF_ActiveProfile, "Display switch"
        local profiles = mw.env.MSUF_GlobalDB.profiles
        assert(not profiles[target] and not api.MSUF_GetSpecProfile(63) and not api.MSUF_IsSpecAutoSwitchEnabled())
        local current = 62
        spec.GetSpecialization = function() return 1 end
        spec.GetSpecializationInfo = function() return current end
        api.MSUF_SetSpecProfile(63, target)
        api.MSUF_SetSpecAutoSwitchEnabled(true)
        local id, enter, escape = "display.name", "OnEnterPressed", "OnEscapePressed"
        local function SwitchProfile(beforeRefresh)
            current = 63
            MW.FireScript(api.MSUF_SpecProfileEventFrame, "OnEvent", "PLAYER_SPECIALIZATION_CHANGED", "player")
            if not beforeRefresh then mw:RunTimers() end
            assert(mw.env.MSUF_ActiveProfile == target and M.EnsureDB() == profiles[target] and M.EnsureDB() ~= db)
        end
        local function SwitchLayout(beforeRefresh, draft, typed, key, expected, again)
            profiles[target] = M.DeepCopy(db)
            Edit(id, "Old layout", enter)
            if draft == nil then
                assert(not Control(id):HasFocus())
                SwitchProfile(beforeRefresh)
                Edit(id, nil, key)
            else
                WithEdit(id, draft, function(box, _, set)
                    SwitchProfile(beforeRefresh)
                    assert(Control(id) == box and box:IsVisible() and box:HasFocus())
                    assert(box:GetText() == (beforeRefresh and draft or ""))
                    if typed then
                        set(box, typed)
                        MW.FireScript(box, "OnTextChanged", true)
                    end
                    MW.FireScript(box, key)
                end)
            end
            if again then again() end
            local shown = Control(id):GetText()
            assert(Control("display.record"):IsEnabled())
            Control("display.record"):Click()
            assert(not variants.Find(M.EnsureDB(), "Old layout"), "recorded the previous profile's layout name")
            assert(not variants.Find(M.EnsureDB(), "Temporary layout"), "recorded the discarded edit")
            assert(variants.RecordingName() == expected, "wrong layout after profile switch")
            if expected then
                assert(shown == expected and variants.Find(M.EnsureDB(), expected) and variants.CancelRecording())
            else
                assert(not variants.Find(M.EnsureDB(), "New layout"), "a discarded layout was stored")
                if beforeRefresh then mw:RunTimers() else assert(shown == "") end
                assert(Control("display.name"):GetText() == "")
            end
            current = 62
            assert(api.MSUF_SwitchProfile(source))
            mw:RunTimers()
            assert(M.EnsureDB() == db)
        end
        local function CancelAgain() Edit(id, nil, escape) end
        for _, early in ipairs({ true, false }) do
            SwitchLayout(early, "", nil, escape)
            SwitchLayout(early, "Discarded layout", nil, escape)
            SwitchLayout(early, "Discarded layout", "New layout", escape)
            SwitchLayout(early, "Discarded layout", "New layout", enter, "New layout")
            SwitchLayout(early, "Discarded layout", "New layout", enter, "New layout", CancelAgain)
            SwitchLayout(early, "", "New layout", enter, "New layout", function() Edit(id, "Temporary layout", escape) end)
            SwitchLayout(early, "", nil, escape, nil, CancelAgain)
            SwitchLayout(early, nil, nil, escape)
            SwitchLayout(early, "", nil, escape, "New layout", function()
                Edit(id, "New layout", enter)
                CancelAgain()
            end)
        end
        api.MSUF_SetSpecAutoSwitchEnabled(false)
        api.MSUF_SetSpecProfile(63, nil)
        profiles[target] = nil
        spec.GetSpecialization, spec.GetSpecializationInfo = getIndex, getInfo
    end
end
local saved = W.Points()[1]
mw.world:LoadFile(root .. "/MidnightSimpleUnitFrames/State/MSUF_ProfileWorkbench.lua", "MidnightSimpleUnitFrames", mw.core)
assert(mw.core.ProfileWorkbench.Points()[1] == saved, "restore points survive module reload through SavedVariables")
local store = mw.env.MSUF_GlobalDB.global.profileWorkbench
assert(mw.core.ProfileWorkbench.Checkpoint("Finite ID"))
store.points[1].id, store.serial = math.huge, math.huge
local validID, nextID = mw.core.ProfileWorkbench.Checkpoint("After malformed ID")
assert(validID and nextID > 0 and nextID < math.huge, "malformed saved IDs cannot poison future restore points")
store.points[1].id, store.serial = 9007199254740990, 9007199254740990
local wrapped, wrappedID = mw.core.ProfileWorkbench.Checkpoint("After highest valid ID")
assert(wrapped and wrappedID < 100, "the highest valid saved ID wraps by renumbering retained points")
assert(mw.core.ProfileWorkbench.Points()[1].id == wrappedID, "the next storage read retains the newly created point")
store.points = false
assert(#mw.core.ProfileWorkbench.Points() == 0)
local locked = mw.core.Public.IsConfigCombatLocked
mw.core.Public.IsConfigCombatLocked = function() return true end
assert(mw.core.ProfileWorkbench.Checkpoint("Combat") == false)
assert(mw.core.ProfileWorkbench.ApplySnapshot(after, "Combat") == false)
mw.core.Public.IsConfigCombatLocked = locked
local A3 = mw.core.MSUF_Auras3
if A3 and A3.ResolveUnitFrameConfig then
    local config = A3.ResolveUnitFrameConfig("player")
    local expected = 0
    for _ in pairs(config and config.lanes or {}) do expected = expected + 1 end
    local seen = 0
    for _, row in ipairs(W.Visibility()) do if row.unit == "player" then seen = seen + 1 end end
    assert(seen == expected, "visibility inspection follows the real keyed lane resolver")
end
local accessibility = assert(W.Accessibility("deuteranopia"))
assert(not accessibility.after.core.auras3 or not accessibility.after.core.auras3.shared
    or accessibility.after.core.auras3.shared.dispelSymbolEnabled == nil, "no unused unit-aura shape key")
for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
    local group = accessibility.after.core[key]
    if group then assert(group.dispelSymbolEnabled and group.dispelSymbolStyle == "MSUF_SHAPES") end
end
local V = mw.core.ProfileVariants
db.npcColors.enemy = { r = 0.85, g = 0.10, b = 0.10 }
local baseColor = F.CopySnapshot(db.npcColors.enemy)
assert(V.Replace(db, { version = 1, entries = { { name = "Inspector source", conditions = {}, patch = {
    { path = { "npcColors", "enemy" }, value = { r = 0.12, g = 0.34, b = 0.56 } },
} } } }))
assert(V.Resolve(db))
assert(V.Source({ "npcColors", "enemy", "r" }) == "Inspector source")
assert(W.Revert({ path = { "npcColors", "enemy", "r" }, default = baseColor.r }))
assert(db.npcColors.enemy.r == baseColor.r, "individual revert handles a compound parent override")
assert(db.npcColors.enemy.g == 0.34, "individual revert preserves the neighboring override")
assert(V.Replace(db, { version = 1, entries = {
    { name = "Lower", conditions = {}, patch = {
        { path = { "npcColors", "enemy" }, value = { r = 0.25, g = 0.20, b = 0.20 } },
    } },
    { name = "Upper", conditions = {}, patch = {
        { path = { "npcColors", "enemy" }, value = { r = 0.12, g = 0.34, b = 0.56 } },
    } },
} }))
assert(V.Resolve(db))
assert(W.Revert({ path = { "npcColors", "enemy", "r" }, default = baseColor.r }))
assert(db.npcColors.enemy.r == 0.25 and db.npcColors.enemy.g == 0.34,
    "reverting a compound upper override reveals the lower layer while preserving neighbors")
assert(V.Source({ "npcColors", "enemy", "r" }) == "Lower", "reverted value retains its real lower-layer provenance")
-- A factory diff can group an entirely custom record while its variant only
-- overrides a child. Reverting that row must remove the overlapping child.
assert(V.Replace(db, nil))
db.npcColors.workbenchCustom = { r = 0.31, g = 0.42 }
assert(V.Replace(db, { version = 1, entries = {
    { name = "Custom child", conditions = {}, patch = {
        { path = { "npcColors", "workbenchCustom", "r" }, value = 0.81 },
    } },
} }))
assert(V.Resolve(db))
local customChange
for _, change in ipairs(assert(F.Diff({ npcColors = {} }, { npcColors = { workbenchCustom = db.npcColors.workbenchCustom } }))) do
    if F.ID(change.path) == F.ID({ "npcColors", "workbenchCustom" }) then customChange = change end
end
assert(customChange, "the absent factory record is represented by its table change")
assert(W.Revert(customChange))
assert(db.npcColors.workbenchCustom.r == 0.31, "reverting a grouped custom record removes its child override")
assert(db.npcColors.workbenchCustom.g == 0.42, "reverting a grouped custom record preserves its base neighbors")

-- Valid sparse patch data can reach the snapshot's comparison boundary only
-- after the variant and review wrappers add their own nesting.
local nested = { marker = true }
for i = 1, 9 do nested = { child = nested } end
assert(V.Replace(db, { version = 1, entries = {
    { name = "Nested custom", conditions = {}, patch = {
        { path = { "auras3", "customContainers" }, value = nested },
    } },
} }))
assert(V.Resolve(db))
local nestedSnapshot = assert(W.Snapshot())
local nestedCopy = assert(F.CopySnapshot(nestedSnapshot))
assert(F.Equal(nestedSnapshot, nestedCopy), "equal valid snapshots can exceed patch depth")
local nestedReview = assert(W.ReviewSnapshot(nestedSnapshot, "Nested unchanged review"))
assert(W.CommitReview(nestedReview), "an unchanged valid deep snapshot must not be rejected as stale")

-- Repeated editor actions retain their page, sections and row widgets.
assert(mw:Select("profiles"))
mw:RunTimers()
BuildDeferred()
page = assert(M.cache.profiles)
local retained = #mw.world.widgets.frames
for i = 1, 4 do
    Control("version.save"):Click()
    mw:RunTimers()
    assert(M.cache.profiles == page, "Workbench action discarded the pooled Profiles page")
end
assert(#mw.world.widgets.frames == retained, "Workbench actions allocated replacement frames")
local draft
for _, widget in ipairs(page.searchWidgets) do
    local record = widget._msuf2RuntimeControlRecord
    if widget._msufWorkbenchInputHooked == true and record and record.controlId:sub(-12) == "version.name" then draft = widget break end
end
assert(draft, "the pooled draft input is missing")
local defaultLabel = W.Points(true)[1].label
Edit("version.name", "Discard point", "OnEscapePressed")
Control("version.save"):Click()
mw:RunTimers()
assert(W.Points(true)[1].label == defaultLabel, "Escape lost the default restore point label")
Edit("version.name", "Named", "OnEnterPressed")
Edit("version.name", "", "OnEnterPressed")
Edit("version.name", "Discard point", "OnEscapePressed")
Control("version.save"):Click()
mw:RunTimers()
assert(W.Points(true)[1].label == "", "Escape replaced a deliberately cleared name with the default")
draft:SetText("Pooled draft")
-- The first hook of a script without a handler becomes the handler.
local function DraftHandlers()
    local hooks = draft._clientHooks and draft._clientHooks.OnTextChanged
    return draft:GetScript("OnTextChanged"), hooks and #hooks or 0
end
local draftHandler, draftHooks = DraftHandlers()
assert(draftHandler, "the draft input follows no typing")
MW.FireScript(draft, "OnTextChanged", true)
local setText, draftWrites = draft.SetText, 0
draft.SetText = function(self, ...)
    draftWrites = draftWrites + 1
    return setText(self, ...)
end
Control("version.save"):Click()
mw:RunTimers()
assert(draftWrites == 0 and draft:GetText() == "Pooled draft", "an unchanged draft was rewritten and lost its cursor state")
local handlerNow, hooksNow = DraftHandlers()
assert(handlerNow == draftHandler and hooksNow == draftHooks, "pooled input accumulated text-change handlers")
draft.SetText = setText
Edit("version.name", "Discard point", "OnEscapePressed")
Control("version.save"):Click()
mw:RunTimers()
assert(W.Points(true)[1].label == "Pooled draft", "Save used a cancelled restore point name")
-- Deleting a restore point asks first; only the answer deletes it.
local function HasPoint(id)
    for _, point in ipairs(W.Points(true)) do if point.id == id then return true end end
    return false
end
-- An import into this profile saves a version without telling the page: the picker lists it with the import's refresh, also
-- when it was made while another page showed. The typed name stays.
for index, away in ipairs({ false, true }) do
    if away then assert(mw:Select("home")) mw:RunTimers() end
    local _, id = assert(W.Checkpoint("Before importing settings", true))
    M.RequestRefresh(nil, "profiles-change")
    mw:RunTimers()
    if away then assert(mw:Select("profiles")) mw:RunTimers() end
    assert(M.cache.profiles == page and Control("version.select").values[2].value == id,
        "Saved versions misses the version of import " .. index)
    assert(draft:GetText() == "Pooled draft", "a version saved elsewhere cleared the typed name")
end
local savedPoints = W.Points(true)
local victim = assert(savedPoints[#savedPoints], "no restore point to delete")
Control("version.select")._msuf2OnValueChanged(victim.id)
mw:RunTimers()
local showPrompt, asked = M.ShowPrompt, nil
M.ShowPrompt = function(_, spec) asked = spec end
Control("version.delete"):Click()
mw:RunTimers()
M.ShowPrompt = showPrompt
assert(asked and asked.cancel and HasPoint(victim.id), "Delete restore point deleted without asking")
asked.onAccept()
mw:RunTimers()
assert(not HasPoint(victim.id), "the delete answer kept the restore point")
local reviewAfter = assert(W.Snapshot())
reviewAfter.core.player.width = db.player.width + 1
local uiReview = assert(W.ReviewSnapshot(reviewAfter, "Pooled review"))
local prepareImport = W.ReviewImport
W.ReviewImport = function() return uiReview end
assert(M.ProfileWorkbenchUI.ReviewImport("pooled-review-fixture"))
W.ReviewImport = prepareImport
mw:RunTimers()
BuildDeferred()
page = assert(M.cache.profiles)
retained = #mw.world.widgets.frames
for i = 1, 20 do
    local expected = uiReview.changes[1].selected and "Accept this change" or "Keep current value"
    Control("review.toggle"):Click()
    mw:RunTimers()
    assert(Control("review.toggle"):GetText() == M.Tr(expected), "review toggle label did not repaint")
    local item = Control("review.change").values[1]
    local marker = uiReview.changes[1].selected and "Accept: " or "Keep: "
    assert(item and item.text:sub(1, #marker) == marker,
        "review picker did not repaint its selected marker")
    assert(M.cache.profiles == page, "review action discarded the pooled Profiles page")
end
assert(#mw.world.widgets.frames == retained, "review actions allocated replacement frames")
local oldReviewSection = page.sections.workbench_review
M.ProfileWorkbenchUI.ImportChanged("finished-fixture")
assert(not oldReviewSection._msuf2CollapsibleEntry.outer:IsShown(), "removed import review stayed visible")
M.ProfileWorkbenchUI.Refresh()
mw:RunTimers()
page = assert(M.cache.profiles)
assert(page.sections.workbench_review == nil, "removed import review retained live controls")
do
    local sync = mw.core.ProfileSync
    assert(sync.Replace({ { name = "Review team", members = { [mw.env.MSUF_ActiveProfile] = true }, modules = { unitframes = true }, exclude = {} } }))
    M.ProfileWorkbenchUI.Refresh()
    mw:RunTimers()
    local module = Control("sync.module.colors")
    module:Click()
    Control("sync.group.name"):SetText("Unsaved team")
    Control("sync.field.search"):SetText("player")
    assert(module:GetChecked(), "sync draft setup failed")
end
local nextAfter = assert(W.Snapshot())
nextAfter.core.player.width, nextAfter.core.player.height = db.player.width + 2, db.player.height + 2
local nextReview = assert(W.ReviewSnapshot(nextAfter, "Replacement review"))
assert(#nextReview.changes >= 2)
W.ReviewImport = function() return nextReview end
assert(M.ProfileWorkbenchUI.ReviewImport("replacement-review-fixture"))
W.ReviewImport = prepareImport
mw:RunTimers()
page = assert(M.cache.profiles)
assert(page.sections.workbench_review:IsShown(), "reinserted import review stayed hidden")
do
    local function Draft(why)
        assert(Control("sync.module.colors"):GetChecked() and Control("sync.group.name"):GetText() == "Unsaved team"
            and Control("sync.field.search"):GetText() == "player", why)
    end
    Draft("opening a review lost the sync draft")
    W.ReviewImport = function()
        nextReview = assert(W.ReviewSnapshot(nextAfter, "Replacement review"))
        return nextReview
    end
    RestartFilteredReview("review", function()
        assert(M.ProfileWorkbenchUI.ReviewImport("replacement-review-fixture"))
    end)
    W.ReviewImport = prepareImport
    mw:RunTimers()
    Draft("rechecking the same import lost the sync draft")
end
local choose = Control("review.change")
choose._msuf2OnValueChanged(2)
mw:RunTimers()
assert(Control("review.change"):GetValue() == 2, "retained picker did not select its latest review value")
Control("review.toggle"):Click()
mw:RunTimers()
assert(nextReview.changes[1].selected and not nextReview.changes[2].selected,
    "pooled dropdown/review action retained an obsolete selected change")
do
    local find = Control("review.find")
    local function Filter(text)
        find:SetText(text)
        MW.FireScript(find, "OnTextChanged", true)
        mw:RunTimers()
    end
    Filter(M.ProfileVariantPage.FieldLabel(nextReview.changes[1].path))
    CancelFilter("review", false)
    CancelFilter("review", true)
    assert(Control("sync.module.colors"):GetChecked() and Control("sync.group.name"):GetText() == "Unsaved team",
        "review lost the unsaved sync draft")
    assert(Control("review.change"):GetValue() == 1, "the selected change was filtered out")
    Control("review.toggle"):Click()
    mw:RunTimers()
    assert(not nextReview.changes[1].selected and not nextReview.changes[2].selected, "filter edited a hidden change")
    local toggle = Control("review.toggle")
    Filter("nothing matches this setting")
    assert(not toggle:IsShown() and not Control("review.change"):IsEnabled(), "empty filter still edits the last change")
    Filter("")
    local apply = Control("review.apply")
    assert(not apply:IsEnabled(), "all changes were rejected but Apply is still enabled")
    local serial = mw.env.MSUF_GlobalDB.global.profileWorkbench.serial
    apply:GetScript("OnClick")(apply)
    assert(M.ProfileWorkbenchUI.HasReview(), "empty selection discarded the draft")
    assert(W.CommitReview(nextReview))
    assert(mw.env.MSUF_GlobalDB.global.profileWorkbench.serial == serial, "empty selection consumed a restore point")
    Control("review.all"):Click()
    mw:RunTimers()
    assert(apply:IsEnabled(), "selecting changes did not restore Apply")
    Control("review.none"):Click()
    apply:GetScript("OnClick")(apply)
    mw:RunTimers()
    assert(M.ProfileWorkbenchUI.HasReview(), "Clear and immediate Apply discarded the draft")
    assert(mw.env.MSUF_GlobalDB.global.profileWorkbench.serial == serial)
    Control("review.all"):Click()
    mw:RunTimers()
    -- More than one page must stay reachable, including the final partial page.
    for i = 3, 201 do
        nextReview.changes[i] = { path = { "player", "setting" .. i }, selected = true, value = i }
    end
    Control("review.filter"):Click()
    mw:RunTimers()
    for _, first in ipairs({ 101, 201 }) do
        Control("review.next"):Click()
        mw:RunTimers()
        assert(Control("review.change"):GetValue() == first, "paging edits the wrong row")
    end
    Edit("review.find", nil, "OnEscapePressed")
    mw:RunTimers()
    assert(Control("review.change"):GetValue() == 201, "Escape without editing reset review paging")
    assert(Control("sync.module.colors"):GetChecked() and Control("sync.group.name"):GetText() == "Unsaved team",
        "paging the review lost the sync draft")
    assert(not Control("review.next"):IsEnabled() and #Control("review.change").values == 1)
    Control("review.toggle"):Click()
    mw:RunTimers()
    assert(not nextReview.changes[201].selected and nextReview.changes[101].selected)
    Control("review.previous"):Click()
    mw:RunTimers()
    assert(Control("review.change"):GetValue() == 101)
    find:SetText("Setting201")
    MW.FireScript(find, "OnTextChanged", true)
    Control("review.toggle"):Click()
    Control("review.next"):Click()
    mw:RunTimers()
    assert(nextReview.changes[101].selected, "editing the filter left the old toggle active")
    assert(Control("review.change"):GetValue() == 201 and #Control("review.change").values == 1, "stale paging skipped a filtered result")
end
assert(mw.core.ProfileSync.Replace({}))
-- Another pasted string hides the drawn review; its own review shows the section again.
local pastedAfter = assert(W.Snapshot())
pastedAfter.core.player.width = db.player.width + 3
local pastedReview = assert(W.ReviewSnapshot(pastedAfter, "Pasted review"))
assert(M.Widgets.EnsureSectionContent(page.sections.profiles_io))
local importBox = Control("import.export.buffer")
-- The review card takes no room while its string is replaced: the next card moves up to its place, and back down.
local review = page.sections.workbench_review._msuf2CollapsibleEntry
local flow, below = review.builder.layoutEntries, nil
for i, item in ipairs(flow) do if item == review then below = flow[i + 1] end end
local function Top(item) return select(5, item.outer:GetPoint(1)) end
local reviewTop, belowTop, pageHeight = Top(review), Top(assert(below, "no card under the import review")), page.contentHeight
importBox:SetText("pasted-review-fixture")
MW.FireScript(importBox, "OnTextChanged", true)
assert(not review.outer:IsShown(), "the review of the replaced string stayed visible")
assert(Top(below) == reviewTop, ("the hidden review left a gap of %d"):format(reviewTop - Top(below)))
assert(page.contentHeight == pageHeight - (reviewTop - belowTop), "the page kept the height of the hidden review")
W.ReviewImport = function() return pastedReview end
Control("import.review"):Click()
W.ReviewImport = prepareImport
mw:RunTimers()
assert(M.cache.profiles == page and review.outer:IsShown() and page.sections.workbench_review:IsShown(),
    "the review of the next pasted string stayed hidden")
assert(Top(review) == reviewTop and Top(below) == belowTop and page.contentHeight == pageHeight, "the shown review has no room")
local pastedSelected = pastedReview.changes[1].selected
Control("review.toggle"):Click()
mw:RunTimers()
assert(pastedReview.changes[1].selected == not pastedSelected, "the shown review edits an older draft")
local inspectorChanges = {
    { path = { "player", "width" }, effective = 301, default = 240, source = "Profile value" },
    { path = { "player", "height" }, effective = 77, default = 32, source = "Profile value" },
}
local changesOwner, revertOwner = W.Changes, W.Revert
W.Changes = function() return inspectorChanges end
local inspector = assert(page.sections.workbench_inspector)
inspector._msuf2CollapsibleEntry.SetOpenImmediate(true)
assert(M.Widgets.EnsureSectionContent(inspector))
mw:RunTimers()
local rows = inspector._msuf2ProfileRows
assert(rows["workbench.text.-92"].widget:GetText() == M.Format("Effective value: %s", "301"))
local inspectorFrameCount = #mw.world.widgets.frames
Control("inspector.select")._msuf2OnValueChanged(2)
mw:RunTimers()
assert(rows["workbench.text.-92"].widget:GetText() == M.Format("Effective value: %s", "77"),
    "inspector retained the prior setting's effective value")
assert(rows["workbench.text.-122"].widget:GetText() == M.Format("Factory value: %s", "32"),
    "inspector retained the prior setting's factory value")
local reverted, revertCalls
W.Revert = function(change) reverted, revertCalls = change, (revertCalls or 0) + 1 return true end
Control("inspector.revert"):Click()
mw:RunTimers()
assert(reverted == inspectorChanges[2] and revertCalls == 1, "inspector revert retained an obsolete or duplicate callback")
assert(#mw.world.widgets.frames == inspectorFrameCount, "inspector setting changes allocated replacement frames")
-- Colors and switches read as a short summary, never as a saved-table dump.
inspectorChanges[1].effective, inspectorChanges[1].default = { r = 1, g = 0.5, b = 0 }, true
Control("inspector.select")._msuf2OnValueChanged(1)
mw:RunTimers()
assert(rows["workbench.text.-92"].widget:GetText() == M.Format("Effective value: %s", "#FF8000")
    and rows["workbench.text.-122"].widget:GetText() == M.Format("Factory value: %s", M.Tr("On")),
    "inspector shows a raw value dump instead of a player-readable summary")
W.Changes, W.Revert = changesOwner, revertOwner
do
    M.SetMenuStateValue("colorsPainterCategory", "accessibility")
    assert(mw:Select("opt_colors"))
    mw:RunTimers()
    page = M.cache.opt_colors
    Control("accessibility.review"):Click()
    mw:RunTimers()
    CancelFilter("accessibility.review", true)
    RestartFilteredReview("accessibility.review", function() Control("accessibility.review"):Click() end)
    local apply = Control("accessibility.review.apply")
    local old, commit, accepted = apply:GetScript("OnClick"), W.CommitReview
    W.CommitReview = function(review) accepted = review return true end
    Control("accessibility.preset")._msuf2OnValueChanged("tritanopia")
    mw:RunTimers()
    old(apply)
    assert(not accepted and not apply:IsShown(), "a previous color preset remained applicable")
    Control("accessibility.review"):Click()
    mw:RunTimers()
    Control("accessibility.review.apply"):Click()
    mw:RunTimers()
    W.CommitReview = commit
    assert(accepted and accepted.after.core.npcColors.friendly.g == 0.65, "the fresh color review lost its palette")
end
-- Entering combat closes the menu, so exercise the real combat edges last.
do
    local base = db.player.width
    variants.Restore()
    db.profileVariants = assert(variants.Validate({ version = 1, entries = {
        { name = "First", hotkey = 1, patch = { { path = { "player", "width" }, value = base + 20 } } },
        { name = "Last", patch = { { path = { "player", "width" }, value = base + 10 } } },
    } }))
    assert(variants.ApplyEquipmentVariant("First") and db.player.width == base + 20)
    local runtime, calls = mw.core.ProfileRuntime, 0
    local apply = runtime.Apply
    runtime.Apply = function(...)
        calls = calls + 1
        return apply(...)
    end
    mw.world:EnterCombat()
    mw.env.MSUF_ToggleProfileVariant(1)
    assert(variants.GetManual() == "First" and calls == 0 and db.player.width == base + 20)
    mw.world:LeaveCombat()
    assert(db.player.width == base + 10 and calls == 1, "regen ignored a change of priority between the same matching variants")
    variants.RequestApply("GROUP_ROSTER_UPDATE")
    assert(calls == 1, "unchanged priority reapplied the profile")
    runtime.Apply = apply
    variants.SetManual(nil)
    variants.Restore()
    db.profileVariants = original
    variants.ResolveCurrent()
end
-- An exception and a normal refusal both use the same rollback path.
do
    local W, db = mw.core.ProfileWorkbench, mw.env.MSUF_DB
    local points = mw.env.MSUF_GlobalDB.global.profileWorkbench.points
    -- Emulate the client's secureexecuterange boundary for the two deliberate errors.
    local runEach, raised = mw.core.RunEach, {}
    mw.core.RunEach = function(list, fn, ...)
        for key, value in next, list do
            local ok, err = pcall(fn, key, value, ...)
            if not ok then raised[#raised + 1] = tostring(err) end
        end
    end
    local action
    W.RegisterProvider("rollback-check", {
        Capture = function() return { active = false } end,
        Restore = function(value)
            if value.active then return action() end
            return true
        end,
    })
    local proposed = assert(W.Snapshot())
    proposed.providers["rollback-check"].active = true
    local latest = points[1]
    action = function() error("deliberate provider exception") end
    local ok, why = W.ApplySnapshot(proposed, "Provider exception")
    assert(ok == false and why == "Profile provider failed." and points[1] == latest,
        "successful rollback referred to a missing recovery point")

    -- A provider can change the point list before refusing the new state.
    local removed
    action = function()
        removed = points[#points]
        assert(W.DeletePoint(removed.id))
        return false
    end
    assert(not W.ApplySnapshot(proposed, "Concurrent delete") and removed)
    for _, point in ipairs(points) do assert(point ~= removed, "rollback undid an explicit deletion") end

    assert(#raised == 1 and raised[1]:find("deliberate provider exception", 1, true))
    if mw.core.Client.SupportsBlizzardEditMode then
        local globals = mw.core.PublicGlobals
        local apply = globals.MSUF_BlizzardEditMode_ApplyProfileSnapshot
        local calls = 0
        db.general.blizzardEditModeSnapshot = { bags = { x = 5 } }
        local moved = assert(W.Snapshot())
        moved.core.general.blizzardEditModeSnapshot.bags.x = 35
        globals.MSUF_BlizzardEditMode_ApplyProfileSnapshot = function()
            calls = calls + 1
            if calls == 1 then error("deliberate partial native write") end
            return false
        end
        local accepted, failure = W.ApplySnapshot(moved, "Native recovery")
        globals.MSUF_BlizzardEditMode_ApplyProfileSnapshot = apply
        assert(not accepted and calls == 2 and failure:find("rollback failed", 1, true))
        assert(points[1].label == "Native recovery" and points[1].snapshot.core.general.blizzardEditModeSnapshot.bags.x == 5,
            "a rejected native rollback lost its recovery point")
        assert(#raised == 2 and raised[2]:find("deliberate partial native write", 1, true))
    end
    mw.core.RunEach = runEach
end
print("profile_workbench_smoke: " .. flavor .. " passed")
