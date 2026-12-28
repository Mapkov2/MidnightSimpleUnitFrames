-- The undo strip over a session of whole-profile looks, at real sizes: Undo gives back the saved profile key for key (also
-- markers a page wrote while it was read), the strip counts the edits across windows even when the byte budget
-- dropped old steps, Undo stops honestly there, and Undo all brings back the opening state.
--   lua tools/tests/history_look_session_smoke.lua <repo root> <Mainline|Forever|...> [suite root]
-- Without a Suite root the Suite checkout next to the repository is used when it exists; else made-up looks (every number
-- of the profile moved) stand in for the Suite's presets.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
local suiteRoot = arg[3]
if not suiteRoot then
    local probe = io.open(root .. "/../MSUF-Suite/MSUF_Suite_Presets/WayfarerFactory.lua", "rb")
    if probe then probe:close() suiteRoot = root .. "/../MSUF-Suite" end
end
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Emulator = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local w = World.Open(root, client, { beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
    world.env.C_EncodingUtil = Emulator.New()
    local enum = world.env.Enum
    enum.CompressionMethod, enum.CompressionLevel = Emulator.CompressionMethod, Emulator.CompressionLevel
end, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true })
local env, core, M = w.env, w.core, w.M
local Looks, Fields = M.Looks, core.ProfileFields
local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end return ok end
local function Profile() return core.ProfileVariants.BaseSnapshot(env.MSUF_DB, true) end
-- The first difference of two whole profiles, every key included.
local function FirstDiff(a, b, prefix)
    for key, value in pairs(a) do
        local path = prefix .. "." .. tostring(key)
        if type(value) == "table" and type(b[key]) == "table" then
            local found = FirstDiff(value, b[key], path)
            if found then return found end
        elseif not Fields.Equal(value, b[key]) then return path .. " " .. tostring(value) .. " -> " .. tostring(b[key]) end
    end
    for key, value in pairs(b) do
        if a[key] == nil then return prefix .. "." .. tostring(key) .. " nil -> " .. tostring(value) end
    end
end
local function Same(want, label)
    local diff = FirstDiff(want, Profile(), "MSUF_DB")
    Check(diff == nil, label .. ": the saved profile differs at " .. tostring(diff))
end
local function Commit(profile)
    core.ProfileRuntime.BeforeMutation()
    Check(core.ProfileImportReview.Commit(assert(core.ProfileImportReview.PrepareSnapshot(profile)), true), "a profile did not commit")
    w:RunTimers()
end

------------------------------------------------------------------ looks
local factory = Profile()
local presets, keys = {}, {}
if suiteRoot then
    local P = {}
    for _, file in ipairs({ "ModernDark", "Blizzard", "Wayfarer", "Yulu" }) do
        assert(loadfile(suiteRoot .. "/MSUF_Suite_Presets/" .. file .. "Factory.lua"))("MSUF_Suite_Presets", P)
    end
    presets = { { key = "modernDark", compact = P.ModernDarkUnitFramesCompact }, { key = "wayfarer", compact = P.WayfarerFramesCompact },
        { key = "yulu", compact = P.YuluFramesCompact }, { key = "blizzard", compact = P.BlizzardFramesCompact } }
    for _, preset in ipairs(presets) do preset.name = preset.key end
    keys = { "wayfarer", "modernDark", "yulu", "blizzard" }
else
    -- Made-up looks, exported like a profile string: every number moved by the look's step.
    local function Move(t, step)
        for key, value in pairs(t) do
            if type(value) == "number" then t[key] = value + step
            elseif type(value) == "table" then Move(value, step) end
        end
    end
    for step = 1, 4 do
        local made = M.DeepCopy(factory)
        for rootKey, value in pairs(made) do
            if type(value) == "table" and rootKey ~= "gameplay" and rootKey ~= "general" then Move(value, step) end
        end
        Commit(made)
        local ok, compact = env.MSUF_ExportExternal(env.MSUF_ActiveProfile)
        Check(ok and type(compact) == "string", "a made-up look did not export")
        presets[#presets + 1] = { key = "made" .. step, name = "made" .. step, compact = compact }
        keys[#keys + 1] = "made" .. step
    end
end
core.SuiteLink.SetupFramePresets = function() return presets end
-- An older profile: custom aura containers saved before their migration marker and the defensive row's icon shape existed.
Commit(factory)
local model = (core.MSUF_Auras3 or core.Auras3).MenuModel
for index = 1, 6 do model.CustomContainer("player", index, true) end
local old = Profile()
local record = old.auras3.customContainers.perUnit.player
record.items[2].placed.size, record.items[2].spellIDs = 31, "774, 8936"
record._msufA3CustomContainersMigrated_v1, record.items[4].placed.iconShape = nil, nil
Commit(old)
record = env.MSUF_DB.auras3.customContainers.perUnit.player
Check(record._msufA3CustomContainersMigrated_v1 == nil and record.items[4].placed.iconShape == nil,
    "the older profile did not keep its missing marker and shape: this test lost its case")

------------------------------------------------------------------ the session
local prompts = {}
M.ShowPrompt = function(_, info) prompts[#prompts + 1] = info end
-- The world shows the menu at load: close it, so the session starts at the open below, after the old profile is in place.
if M.frame and M.frame:IsShown() then M.frame:Hide() w:RunTimers() end
Check(M.GetHistoryState().activeSurfaces == 0, "a history session runs before the menu opens")
Check(M.Open("home"), "the menu did not open")
w:RunTimers()
local strip = Check(M.historyControls, "the menu has no undo strip")
-- A fresh session: Undo and Redo are both off and look alike. Desaturated, the green Redo art is lighter than the red Undo
-- art (mean luminance 117 to 85), so an off Redo needs the lower alpha to look as off as Undo.
do
    local undoA, redoA = select(4, strip.undo._msuf2HistoryIcon:GetVertexColor()), select(4, strip.redo._msuf2HistoryIcon:GetVertexColor())
    Check(not strip.undo:IsEnabled() and not strip.redo:IsEnabled(), "Undo or Redo is on before anything changed")
    Check(math.abs(redoA * 117 - undoA * 85) < 0.05 * undoA * 85, ("an off Redo looks lighter than an off Undo (alpha %.2f to %.2f)")
        :format(redoA, undoA))
end
-- Reading the containers (the player's aura page does) writes the marker and the default shape: no change of the player's.
model.CustomContainers("player")
model.CustomContainer("player", 4, false)
record = env.MSUF_DB.auras3.customContainers.perUnit.player
Check(record._msufA3CustomContainersMigrated_v1 == true and record.items[4].placed.iconShape == "RECTANGLE",
    "reading the containers no longer writes their marker and shape: this test lost its case")
local opened = Profile()
local states, picks = { [0] = opened }, {}
-- The first look and its Undo (the step that met the page's writes), then Redo.
Check(Looks.Apply(keys[1], "units"), "the first look changed nothing")
w:RunTimers()
local first = Profile()
Check(M.Undo(), "Undo of the first look refused")
w:RunTimers()
Same(opened, "Undo of the first look")
Check(M.Redo(), "Redo of the first look refused")
w:RunTimers()
Same(first, "Redo of the first look")
picks[1], states[1] = "units " .. keys[1], first
-- Every look one after another, then again, until the byte budget has dropped old steps.
local order = {}
for i = 2, #keys do order[#order + 1] = keys[i] end
order[#order + 1], order[#order + 2], order[#order + 3] = "default", "current", keys[1]
local round = 0
repeat
    round = round + 1
    for _, key in ipairs(order) do
        local scope = (#picks % 3 == 2) and "groups" or "units"
        local top = M.historyUndo[#M.historyUndo]
        Looks.Apply(key, scope)
        w:RunTimers()
        if M.historyUndo[#M.historyUndo] ~= top then
            picks[#picks + 1] = scope .. " " .. key
            states[#picks] = Profile()
        end
    end
    Check(round < 4, "the looks never filled the history budget: this test lost its case")
until M.GetHistoryState().undoCount < #picks
local s = M.GetHistoryState()
local stored = s.undoCount
Check(s.sessionUndoCount == #picks, "the strip counts " .. tostring(s.sessionUndoCount) .. " changes for " .. #picks)
Check(strip.count:GetText() == M.Format("%d changes this session", #picks), "the strip shows " .. tostring(strip.count:GetText()))
print(("history_look_session_smoke %s: %d picks, %d steps stored, %d KB"):format(client, #picks, stored,
    math.floor(M.HistoryRetainedBytes() / 1024)))

------------------------------------------------------------------ undo, redo, combat
local function Undo(at)
    Check(M.Undo(), "Undo refused at change " .. at)
    w:RunTimers()
    Same(states[at - 1], "Undo of " .. picks[at])
    Check(M.GetHistoryState().sessionUndoCount == at - 1, "after Undo of " .. picks[at] .. " the strip counts "
        .. tostring(M.GetHistoryState().sessionUndoCount))
end
Undo(#picks)
Check(M.Redo(), "Redo refused")
w:RunTimers()
Same(states[#picks], "Redo of " .. picks[#picks])
Check(M.GetHistoryState().sessionUndoCount == #picks, "Redo did not count its change again")
local combat = core.Public.IsConfigCombatLocked
core.Public.IsConfigCombatLocked = function() return true end
Check(not M.Undo() and not M.ResetHistorySession(), "Undo or Undo all ran in combat")
core.Public.IsConfigCombatLocked = combat
Same(states[#picks], "an Undo refused in combat")
for at = #picks, #picks - stored + 1, -1 do Undo(at) end
-- The oldest steps are gone: Undo says so and stays off instead of doing nothing.
local left = #picks - stored
s = M.GetHistoryState()
Check(not s.canUndo and s.canResetAll and s.sessionUndoCount == left, "past the stored steps: undo " .. tostring(s.canUndo)
    .. ", undo all " .. tostring(s.canResetAll) .. ", count " .. tostring(s.sessionUndoCount) .. " for " .. left)
Check(not strip.undo:IsEnabled(), "Undo stays on with no step left to undo")
Check(strip.label:GetText() == "Older changes can only be undone with Undo all", "the strip says " .. tostring(strip.label:GetText()))
Check(not M.Undo(), "Undo reported a step it does not hold")
Same(states[left], "an Undo with no step left")

------------------------------------------------------------------ undo all
strip.undoAll:Click()
local asked = Check(prompts[#prompts], "Undo all did not ask")
Check(asked.text:find("Changes undone: " .. left .. ".", 1, true), "Undo all asks: " .. tostring(asked.text))
asked.onAccept()
w:RunTimers()
Same(opened, "Undo all")
s = M.GetHistoryState()
Check(not s.canResetAll and s.sessionUndoCount == 0 and strip.label:GetText():find("^Changes undone: " .. left .. " %(.+%)$")
    and not strip.undoAll:IsEnabled(), "after Undo all the strip says " .. tostring(strip.label:GetText()))

------------------------------------------------------------------ window state
-- A resize writes the window size outside history: the next step does not take it, no Undo writes the old size back.
local general = env.MSUF_DB.general
local width, height = (tonumber(general.msuf2WindowW) or 1216) + 284, (tonumber(general.msuf2WindowH) or 1200) - 121
general.msuf2WindowW, general.msuf2WindowH = width, height
Check(Looks.Apply(keys[1], "units"), "a look after the resize changed nothing")
w:RunTimers()
Check(M.Undo(), "Undo after the resize refused")
w:RunTimers()
general = env.MSUF_DB.general
Check(general.msuf2WindowW == width and general.msuf2WindowH == height, "Undo wrote the window size back: "
    .. tostring(general.msuf2WindowW) .. "x" .. tostring(general.msuf2WindowH))
Check(M.Redo() and M.ResetHistorySession(), "Redo or Undo all after the resize refused")
w:RunTimers()
general = env.MSUF_DB.general
Check(general.msuf2WindowW == width and general.msuf2WindowH == height, "Undo all wrote the window size back")
-- An identical first pick confirms the click without freezing Current look or adding an undo step.
for _, kind in ipairs({ "units", "groups" }) do
    local key = suiteRoot and "modernDark" or "default"
    Commit(M.DeepCopy(assert(Looks.Stage(key))))
    local page = Check(M.LooksPage.Select(kind), "could not open " .. kind)
    w:RunTimers()
    local original, status = Profile(), M.frame.status
    local serial, count = status._msuf2FeedbackSerial or 0, M.GetHistoryState().sessionUndoCount
    World.FireScript(page.cards[suiteRoot and 3 or 2], "OnClick", "LeftButton")
    Check((status._msuf2FeedbackSerial or 0) > serial and status.feedbackText:GetText() == "This look already matches your settings.",
        kind .. ": identical preset gave no feedback")
    w:RunTimers()
    Check(not Looks.Before() and M.GetHistoryState().sessionUndoCount == count, kind .. ": identical preset changed history")
    Same(original, kind .. ": identical preset")
end
-- A card says that it only changes the look, and a click says what it kept. The complete layout has its own way in.
do
    Commit(M.DeepCopy(factory))
    local page = Check(M.LooksPage.Select("units"), "could not open units")
    w:RunTimers()
    M.LooksPage.Paint(page)
    for i, card in ipairs(page.cards) do
        Check(card.before:IsShown() == (i > 1) and (i == 1 or card.before:GetText() == "Look only"),
            card.key .. " does not say it is a look only")
    end
    local card = page.cards[#page.cards]
    local db = env.MSUF_DB
    db.player.width, db.player.offsetX = 311, 17
    World.FireScript(card, "OnClick", "LeftButton")
    Check(strip.feedback:IsShown() and strip.feedback:GetText():find("^Look applied: .+%. Size and position unchanged%.$"),
        "a look gave no confirmation: " .. tostring(strip.feedback:GetText()))
    db = env.MSUF_DB
    Check(db.player.width == 311 and db.player.offsetX == 17, "a look moved or resized the player frame")
    Check(card.selected:IsShown() and not card.before:IsShown(), "the picked card shows two notes")
    w:RunTimers()
    -- Opening the setup applies nothing, whether the Suite installer is there or not.
    local link, applied, opened = core.SuiteLink, Profile(), {}
    local can, open, frames = link.CanOpenInstaller, link.OpenInstaller, M.OpenUnitFrameSetup
    link.OpenInstaller = function(...) opened[#opened + 1] = "suite" .. select("#", ...) return false end
    M.OpenUnitFrameSetup = function(...) opened[#opened + 1] = "core" .. select("#", ...) return true end
    for _, suite in ipairs({ true, false }) do
        link.CanOpenInstaller = function() return suite end
        page.setup:Click("LeftButton")
    end
    link.CanOpenInstaller, link.OpenInstaller, M.OpenUnitFrameSetup = can, open, frames
    Check(table.concat(opened, " ") == "suite0 core0", "the complete layout opened " .. table.concat(opened, " "))
    Same(applied, "opening the setup")
end
print(("history_look_session_smoke %s: ok (%s)"):format(client, suiteRoot and "Suite looks" or "made-up looks"))
