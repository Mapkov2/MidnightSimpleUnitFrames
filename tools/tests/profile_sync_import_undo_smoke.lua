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
print("PASS " .. flavor .. ": undoing an import stays in its profile")
