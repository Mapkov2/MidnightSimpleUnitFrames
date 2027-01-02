-- An import stays in the active profile, and so does its Undo: a profile in the same sync group keeps its own values.
--   lua5.1 tools/tests/profile_sync_import_undo_smoke.lua <repoRoot> <flavor>
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local ClientWorld = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = Corpus.NewWorld(root, flavor, "Tester-Realm")
Corpus.Login(world, {})
world:LoadGraph("MidnightSimpleUnitFrames_Options", ClientWorld.Graph(root,
    ClientWorld.OptionsTOC(world.client.tocSuffix or flavor), "enUS", world.client.isForever and "camelot" or nil), world.options)
local mw = MenuWorld.Open(root, flavor, { world = world, page = "profiles" })
local env, core, M = mw.env, mw.core, mw.M
local P, W, Sync = core.PublicGlobals, core.ProfileWorkbench, core.ProfileSync
local function Timers() mw.world.widgets:RunTimers() end
local function Switch(name)
    P.MSUF_SwitchProfile(name)
    Timers()
    assert(env.MSUF_ActiveProfile == name, "no switch to " .. name)
end
local function Set(key, value) M.SetUnitValue("player", key, value) Timers() end
local function Read(name, key)
    local profile = env.MSUF_GlobalDB.profiles[name]
    if name ~= env.MSUF_ActiveProfile then profile = core.ProfileNormalize.ResolveStoredProfile(profile, true) or profile end
    return profile.player[key]
end
for _, name in ipairs({ "A", "B", "C" }) do assert(P.MSUF_CreateProfile(name)) end
Switch("C") Set("portraitWidth", 120) Set("height", 77)
local text = assert(P.MSUF_ExportSelectionToString("all"))
Switch("B") Set("portraitWidth", 90) Set("height", 55)
Switch("A") Set("portraitWidth", 60) Set("height", 44)
assert(Sync.Replace({ { name = "G", members = { A = true, B = true }, modules = { unitframes = true }, exclude = {} } }))
local function Import()
    local review = assert(W.ReviewImport(text))
    assert(W.CommitReview(review))
    Timers()
    assert(Read("A", "portraitWidth") == 120, "the import did not arrive")
end
local function CheckB(step)
    Switch("B") Switch("A")
    assert(Read("B", "portraitWidth") == 90 and Read("B", "height") == 55,
        ("%s, %s: the other profile now has %s and %s"):format(flavor, step, tostring(Read("B", "portraitWidth")), tostring(Read("B", "height"))))
end
Import()
assert(M.Undo()) Timers()
assert(Read("A", "portraitWidth") == 60 and Read("A", "height") == 44, "Undo did not bring A back")
CheckB("import and Undo")
Import()
assert(M.Undo()) Timers()
assert(M.Redo()) Timers()
assert(Read("A", "portraitWidth") == 120, "Redo did not bring the import back")
assert(M.Undo()) Timers()
CheckB("import, Undo, Redo, Undo")
-- An edit still travels, and so does its Undo, on both sides of an import.
Set("portraitOffsetX", 7)
Import()
assert(M.Undo()) Timers()
Switch("B") Switch("A")
assert(Read("B", "portraitOffsetX") == 7, flavor .. ": an edit before the import did not reach the other profile")
Set("portraitOffsetX", 9)
assert(M.Undo()) Timers()
Switch("B") Switch("A")
assert(Read("B", "portraitOffsetX") == 7 and Read("B", "portraitWidth") == 90, flavor .. ": an ordinary Undo went wrong")
-- "Undo all" of a session with an import.
M.StartHistorySession("menu")
M.ClearHistory()
Import()
assert(M.ResetHistorySession()) Timers()
assert(Read("A", "portraitWidth") == 60, "the session was not undone")
CheckB("import and Undo all")
-- Every case below: a fresh session, and what both profiles hold after the next switch.
local H, em = core.History, env.MSUF_EM2
local function Start(modules)
    assert(Sync.Replace({}))
    Switch("B") Set("portraitWidth", 90) Set("height", 55) Set("portraitOffsetX", 0)
    Switch("A") Set("portraitWidth", 60) Set("height", 44) Set("portraitOffsetX", 0)
    assert(Sync.Replace({ { name = "G", members = { A = true, B = true }, modules = modules or { unitframes = true }, exclude = {} } }))
    M.StartHistorySession("menu")
    M.ClearHistory()
end
local function Expect(step, a, b)
    Switch("B") Switch("A")
    for name, want in pairs({ A = a, B = b }) do
        for i, key in ipairs({ "portraitWidth", "height", "portraitOffsetX" }) do
            local is = Read(name, key)
            assert(is == want[i], ("%s, %s: %s of %s is %s, not %s"):format(flavor, step, key, name, tostring(is), tostring(want[i])))
        end
    end
end
-- Edits before the import are undone in both profiles, by "Undo all" as by single steps.
for step, undo in pairs({
    ["edits, import, Undo all"] = function() assert(M.ResetHistorySession()) end,
    ["edits, import, three Undo"] = function() for _ = 1, 3 do assert(M.Undo()) Timers() end end,
}) do
    Start()
    Set("portraitWidth", 70) Set("portraitOffsetX", 7)
    Import()
    undo() Timers()
    Expect(step, { 60, 44, 0 }, { 60, 55, 0 })
end
-- An edit after the import that the other profile never got does not reach it by "Undo all" either.
Start() Import() Set("portraitOffsetX", 9)
assert(M.ResetHistorySession()) Timers()
Expect("import, edit, Undo all", { 60, 44, 0 }, { 90, 55, 0 })
-- An edit of an imported value that went out comes back with the value from before the import, never with the imported one.
Start() Import() Set("portraitWidth", 130)
assert(Sync.Flush() and Read("B", "portraitWidth") == 130)
assert(M.Undo()) Timers()
assert(Read("A", "portraitWidth") == 120)
Expect("import, sent edit, Undo", { 120, 77, 0 }, { 60, 55, 0 })
Start() Import() Set("portraitWidth", 130) assert(Sync.Flush())
assert(M.Undo()) Timers() assert(M.Undo()) Timers()
Expect("import, sent edit, two Undo", { 60, 44, 0 }, { 60, 55, 0 })
-- The player can set the imported value by hand: that is an edit.
Start() Import() Set("portraitWidth", 130) assert(Sync.Flush()) Set("portraitWidth", 120)
Expect("import, edit, imported value set by hand", { 120, 77, 0 }, { 120, 55, 0 })
Start() Import() assert(M.Undo()) Timers() Set("portraitWidth", 120)
Expect("import, Undo, imported value set by hand", { 120, 44, 0 }, { 120, 55, 0 })
-- "Undo all" fails: the edit after the import still travels.
Start() Import() Set("portraitOffsetX", 9)
local transaction = core.HistoryProviders.Transaction
core.HistoryProviders.Transaction = function() return false, "history_snapshot_failed" end
assert(not M.ResetHistorySession()) Timers()
core.HistoryProviders.Transaction = transaction
Expect("import, edit, failed Undo all", { 120, 77, 9 }, { 90, 55, 9 })
-- The same with a provider that refuses after the profile was written: everything rolls back.
Start() Import() Set("portraitOffsetX", 9)
local refuse, held = false, { v = 1 }
assert(H.RegisterHistoryProvider("probe", function() return held end, function() return not refuse end))
refuse = true
assert(not M.ResetHistorySession()) Timers()
refuse = false
H.UnregisterHistoryProvider("probe")
Expect("import, edit, rolled back Undo all", { 120, 77, 9 }, { 90, 55, 9 })
-- The byte budget dropped the step of the import.
Start() Import()
for i = 1, 15 do
    assert(H.CaptureHistory("fixture", "test:large", function()
        env.MSUF_DB.testChunk = string.char(64 + i):rep(150000)
        return true
    end))
end
assert(M.GetHistoryState().stepsDropped and H.historyUndo[1].source == "test:large", "the import is still in the list")
assert(H.HistoryRetainedBytes() <= 4 * 1024 * 1024, "the history is over its budget")
assert(M.ResetHistorySession()) Timers()
Expect("import dropped from the list, Undo all", { 60, 44, 0 }, { 90, 55, 0 })
-- Edit Mode: Undo of the import, then "Discard" brings the import back.
Start() Set("portraitOffsetX", 7) Import()
assert(em.State.Enter("player") ~= false) Timers()
assert(em.Undo.DoUndo()) Timers()
assert(Read("A", "portraitWidth") == 60)
em.State.CancelAll() Timers()
Expect("edit, import, Undo in Edit Mode, discard", { 120, 77, 0 }, { 90, 55, 7 })
Start() Set("portraitOffsetX", 7) Import()
assert(em.State.Enter("player") ~= false) Timers()
assert(em.Undo.DoUndo()) Timers() assert(em.Undo.DoUndo()) Timers()
assert(Sync.Flush() and Read("B", "portraitOffsetX") == 0)
em.State.CancelAll() Timers()
Expect("edit, import, two Undo in Edit Mode, discard", { 120, 77, 0 }, { 90, 55, 7 })
-- Two imports of the same settings.
Start() Import()
Set("portraitWidth", 61)
Import()
assert(M.Undo()) Timers() assert(M.Undo()) Timers() assert(M.Undo()) Timers()
Expect("import, edit, import, three Undo", { 60, 44, 0 }, { 60, 55, 0 })
-- The group is made between the import and its Undo.
Start() assert(Sync.Replace({})) Import()
assert(Sync.Replace({ { name = "G", members = { A = true, B = true }, modules = { unitframes = true }, exclude = {} } }))
assert(M.Undo()) Timers()
Expect("import, new group, Undo", { 60, 44, 0 }, { 90, 55, 0 })
-- A full copy gives the import to the other profile: from then on it follows.
Start() Import() assert(Sync.Flush(true))
assert(Read("B", "portraitWidth") == 120)
assert(M.Undo()) Timers()
Expect("import, full copy, Undo", { 60, 44, 0 }, { 60, 44, 0 })
-- Resource marks sync by rows.
local function Marks(name)
    local profile = env.MSUF_GlobalDB.profiles[name]
    if name ~= env.MSUF_ActiveProfile then profile = core.ProfileNormalize.ResolveStoredProfile(profile, true) or profile end
    local out = {}
    for i, mark in ipairs(profile.bars.resourceMarks or {}) do out[i] = tostring(mark.value) end
    return table.concat(out, " ")
end
local function Mark(value) return { target = "player", resource = "MANA", mode = "percent", value = value } end
local function SetMarks(change)
    assert(H.CaptureHistory("marks", "opt_bars:marks", function()
        local bars = env.MSUF_DB.bars
        bars.resourceMarks = bars.resourceMarks or {}
        change(bars.resourceMarks)
        return true
    end))
    Timers()
end
local function Fill(...)
    local values = { ... }
    SetMarks(function(marks)
        for i = #marks, 1, -1 do marks[i] = nil end
        for i, value in ipairs(values) do marks[i] = Mark(value) end
    end)
end
assert(Sync.Replace({}))
Switch("C") Fill(81, 82, 83)
text = assert(P.MSUF_ExportSelectionToString("all"))
local function StartMarks(...)
    assert(Sync.Replace({}))
    Switch("B") if ... then Fill(...) else Fill(10, 20) end
    Switch("A") Fill(10, 20)
    Start({ unitframes = true, resources = true })
    assert(Marks("A") == "10 20" and Marks("B") == (... and table.concat({ ... }, " ") or "10 20"), flavor .. ": the marks do not start as set")
end
local function ExpectMarks(step, a, b)
    Switch("B") Switch("A")
    assert(Marks("A") == a and Marks("B") == b, ("%s, marks, %s: A has %s and B has %s"):format(flavor, step, Marks("A"), Marks("B")))
end
StartMarks() Import()
ExpectMarks("import", "81 82 83", "10 20")
StartMarks() Import() assert(M.Undo()) Timers()
ExpectMarks("import, Undo", "10 20", "10 20")
for step, undo in pairs({
    ["mark, import, Undo all"] = function() assert(M.ResetHistorySession()) end,
    ["mark, import, two Undo"] = function() for _ = 1, 2 do assert(M.Undo()) Timers() end end,
}) do
    StartMarks()
    SetMarks(function(marks) marks[3] = Mark(30) end)
    Import()
    assert(Marks("A") == "81 82 83" and Marks("B") == "10 20 30", flavor .. ": the mark before the import did not travel")
    undo() Timers()
    ExpectMarks(step, "10 20", "10 20")
end
StartMarks() Import() assert(M.Undo()) Timers() assert(M.Redo()) Timers()
ExpectMarks("import, Undo, Redo", "81 82 83", "10 20")
StartMarks() Import() SetMarks(function(marks) marks[1].value = 85 end)
refuse = false
assert(H.RegisterHistoryProvider("probe", function() return held end, function() return not refuse end))
refuse = true
assert(not M.ResetHistorySession()) Timers()
refuse = false
H.UnregisterHistoryProvider("probe")
-- What both hold once the edits so far went out. The session goes on.
local function Sent(step, a, b)
    Timers()
    assert(Sync.Flush())
    assert(Marks("A") == a and Marks("B") == b, ("%s, marks, %s: A has %s and B has %s"):format(flavor, step, Marks("A"), Marks("B")))
end
Sent("import, edit, rolled back Undo all", "85 82 83", "85 20")
-- An edit of an imported mark goes out to the mark behind it, and its Undo brings that one back, never the imported one.
local function First(value) SetMarks(function(marks) marks[1].value = value end) end
StartMarks() Import() First(85)
Sent("import, edit", "85 82 83", "85 20")
assert(M.Undo()) Sent("import, edit, Undo", "81 82 83", "10 20")
assert(M.Redo()) Sent("import, edit, Undo, Redo", "85 82 83", "85 20")
assert(M.Undo()) Timers() assert(M.Undo()) Sent("import, edit, two Undo", "10 20", "10 20")
assert(M.Redo()) Timers() assert(M.Redo()) Sent("import, edit, two Undo, two Redo", "85 82 83", "85 20")
First(81) Sent("import, edit, imported value set by hand", "81 82 83", "81 20")
assert(M.ResetHistorySession()) Sent("import, edits, Undo all", "10 20", "10 20")
ExpectMarks("import, edits, Undo all, switch", "10 20", "10 20")
-- Marks of B that differ stay, and the edited one fares as without an import.
for _, import in ipairs({ false, true }) do
    local step = import and "own marks in B, import" or "own marks in B"
    StartMarks(11, 21)
    if import then Import() end
    First(85) Sent(step .. ", edit", import and "85 82 83" or "85 20", "85 21")
    assert(M.Undo()) Sent(step .. ", edit, Undo", import and "81 82 83" or "10 20", "10 21")
    assert(M.Redo()) Timers() assert(M.ResetHistorySession())
    Sent(step .. ", edit, Undo all", "10 20", "10 21")
end
-- A second import keeps what went out after the first.
StartMarks() Import() First(85) Import()
Sent("import, edit, import", "81 82 83", "85 20")
SetMarks(function(marks) marks[2].value = 86 end)
Sent("import, edit, import, edit", "81 86 83", "85 86")
assert(M.Undo()) Sent("import, edit, import, edit, Undo", "81 82 83", "85 20")
assert(M.Undo()) Sent("import, edit, import, edit, two Undo", "85 82 83", "85 20")
assert(M.Undo()) Sent("import, edit, import, edit, three Undo", "81 82 83", "10 20")
assert(M.Undo()) Sent("import, edit, import, edit, four Undo", "10 20", "10 20")
StartMarks() Import() First(85) Import() assert(M.ResetHistorySession())
Sent("import, edit, import, Undo all", "10 20", "10 20")
-- A mark only the import has goes out when it is edited, a new one at once. Deleting an imported one leaves B's.
StartMarks() Import() SetMarks(function(marks) marks[3].value = 84 end)
Sent("import, edit of the third mark", "81 82 84", "10 20 84")
assert(M.Undo()) Sent("import, edit of the third mark, Undo", "81 82 83", "10 20")
SetMarks(function(marks) table.remove(marks, 1) end)
Sent("import, imported mark deleted", "82 83", "10 20")
SetMarks(function(marks) marks[2].value = 50 marks[3] = Mark(60) end)
Sent("import, mark deleted, edit, new mark", "82 50 60", "10 20 50 60")
SetMarks(function(marks) table.remove(marks, 2) end)
Sent("import, sent mark deleted", "82 60", "10 20 60")
assert(M.ResetHistorySession()) Sent("import, marks deleted and added, Undo all", "10 20", "10 20")
-- Edit Mode: Undo of the edit, then "Discard" brings it back.
StartMarks() Import() First(85)
assert(em.State.Enter("player") ~= false) Timers()
assert(em.Undo.DoUndo()) Sent("import, edit, Undo in Edit Mode", "81 82 83", "10 20")
em.State.CancelAll() Sent("import, edit, Undo in Edit Mode, discard", "85 82 83", "85 20")
-- A full copy gives B the imported marks, too.
StartMarks() Import() First(85) assert(Sync.Flush(true))
Sent("import, edit, full copy", "85 82 83", "85 82 83")
assert(M.Undo()) Sent("import, edit, full copy, Undo", "81 82 83", "81 82 83")
assert(M.Undo()) Sent("import, edit, full copy, two Undo", "10 20", "10 20")
-- An import from a larger screen: a frame converts its place when it first shows. That is no edit, and a place from before the
-- import counts in the screen of that time. Group frames of a solo player keep the sender's screen until then.
local here = env.UIParent:GetHeight()
local function Put(root, x, height)
    local conf = env.MSUF_DB[root]
    conf.screenPositionMode, conf.screenPositionHeight, conf.screenPositionWidth, conf.offsetX = "relativeHeight", height, nil, x
end
local function PlaceOf(name, root)
    local profile = env.MSUF_GlobalDB.profiles[name]
    if name ~= env.MSUF_ActiveProfile then profile = core.ProfileNormalize.ResolveStoredProfile(profile, true) or profile end
    return profile[root].offsetX
end
Switch("C") Put("player", -400, here * 1.25) Put("gf_raid", -400, here * 1.25)
text = assert(P.MSUF_ExportSelectionToString("all"))
local function StartPlaces()
    assert(Sync.Replace({}))
    for name, x in pairs({ A = -100, B = -130 }) do Switch(name) Put("player", x, here) Put("gf_raid", x, here) end
    Start({ unitframes = true, groupframes = true })
    Import()
end
local function MoveRaid(x)
    assert(H.CaptureHistory("place", "test:place", function() env.MSUF_DB.gf_raid.offsetX = x return true end))
end
local function ExpectPlaces(step, a, b)
    Timers()
    assert(Sync.Flush())
    for i, root in ipairs({ "player", "gf_raid" }) do
        local isA, isB = PlaceOf("A", root), PlaceOf("B", root)
        assert(math.abs(isA - a[i]) < .01 and math.abs(isB - b[i]) < .01,
            ("%s, %s: %s stands at %s in A and %s in B"):format(flavor, step, root, tostring(isA), tostring(isB)))
    end
end
StartPlaces() ExpectPlaces("import from a larger screen", { -320, -400 }, { -130, -130 })
core.UF.Config.AdaptScreenPosition(env.MSUF_DB.gf_raid)
ExpectPlaces("import from a larger screen, raid shown", { -320, -320 }, { -130, -130 })
assert(M.Undo()) ExpectPlaces("import from a larger screen, raid shown, Undo", { -100, -100 }, { -130, -130 })
-- -100 is another place on the larger screen than on this one.
for _, x in ipairs({ -200, -100 }) do
    StartPlaces() MoveRaid(x) ExpectPlaces("import, place edited", { -320, x }, { -130, x / 1.25 })
    assert(M.Undo()) ExpectPlaces("import, place edited, Undo", { -320, -400 }, { -130, -100 })
    assert(M.Redo()) Timers() assert(M.ResetHistorySession())
    ExpectPlaces("import, place edited, Undo all", { -100, -100 }, { -130, -100 })
end
-- A setting of another add-on, beside one a variant covers: setting the restored value by hand is an edit there, too.
local F, V = core.ProfileFields, core.ProfileVariants
local store = { A = { v = 1, w = 1 }, B = { v = 2, w = 2 }, C = { v = 3, w = 3 } }
local function Own() return store[env.MSUF_ActiveProfile] end
F.RegisterExternal("suiteModules", { Resolve = function(name) return store[name] end, Owner = function() return "suite:probe" end })
assert(H.RegisterHistoryProvider("probe", function() return F.CopySnapshot(Own()) end, function(to)
    for key in pairs(Own()) do Own()[key] = nil end
    for key, value in pairs(to) do Own()[key] = value end
    return true
end, { roots = { suiteModules = true }, covers = function() return true end,
    merge = function(_, profile) return F.CopySnapshot(profile.suiteModules) end }))
for _, covered in ipairs({ false, true }) do
    local function ExpectV(step, a, b)
        Timers()
        assert(Sync.Flush())
        assert(store.A.v == a and store.B.v == b and store.B.w == 2 and store.A.w == (covered and 9 or 1),
            ("%s, %s%s: A has %s and B has %s"):format(flavor, step, covered and " under a variant" or "", store.A.v, store.B.v))
    end
    local function SetV(value) assert(H.CaptureHistory("v", "test:v", function() store.A.v = value return true end)) end
    assert(Sync.Replace({}))
    Switch("A")
    assert(V.Replace(env.MSUF_DB, { version = 1, entries = covered and { { name = "V", enabled = true, conditions = {},
        patch = { { path = { "suiteModules", "w" }, value = 9 } } } } or {} }))
    V.ResolveCurrent() Timers()
    store.B.v, store.A.v = 2, 5
    local saved, id = W.Checkpoint("five")
    assert(saved, id)
    store.A.v = 1
    assert(Sync.Replace({ { name = "G", members = { A = true, B = true }, modules = { ["suite:probe"] = true }, exclude = {} } }))
    M.StartHistorySession("menu")
    M.ClearHistory()
    assert(W.Restore(id)) ExpectV("version restored", 5, 2)
    SetV(7) ExpectV("version restored, edit", 7, 7)
    SetV(5) ExpectV("version restored, edit, restored value set by hand", 5, 5)
    assert(M.Undo()) ExpectV("version restored, two edits, Undo", 7, 7)
    assert(M.Undo()) ExpectV("version restored, two edits, two Undo", 5, 1)
    assert(M.Undo()) ExpectV("version restored, two edits, three Undo", 1, 1)
end
print("PASS " .. flavor .. ": undoing an import stays in its profile")
