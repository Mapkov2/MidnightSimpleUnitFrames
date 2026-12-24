-- Explicit global color choices must also reach profiles with per-frame modes. The Colors page and the editor's All frames
-- Bar mode row run one write (owner 2026-12-18, replacing the 2026-12-08 clear): the frames that show the old mode follow the
-- new one, a frame with a mode of its own keeps it, and one Undo restores them.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "opt_colors", clientScriptBindings = true,
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.MAX_TOTEMS = 4
    end })
local M, config = mw.M, mw.core.UF.Config
mw.env.TotemFrame = false -- The fixture has no native totem frame.
local checks = 0
local surface = "page"
local function Check(ok, message)
    checks = checks + 1
    assert(ok, "menu_global_color_mode (" .. surface .. "): " .. message)
end
local function Settle()
    for _ = 1, 12 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(500)
    end
end
local function PageModeControl()
    for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:match("appearance%.bar%.mode$") then return widget end
    end
    error("global mode control missing")
end
-- The editor's row: the target editor in its All frames scope, Health part, Basics view.
local EDITOR_MODE_ID = "menu2.opt.colors.advanced.appearance.bar.mode"
local editor
local function EditorModeControl()
    if not editor then
        editor = assert(M.EditorPilot.Open("all frames"))
        editor.body:SetSize(1250, 540)
        editor.inspectorPanel:SetSize(380, 470)
        editor:Layout()
        assert(editor:SelectPart("Health", true, nil, "basics"))
        Settle()
    end
    return assert(editor.unitEditorWidgets[EDITOR_MODE_ID], "the editor lists no Bar mode row")
end
local function Click(mode, control)
    local row = control()
    local before, db = {}, M.EnsureDB()
    for key in pairs(M.UNIT_KEYS) do before[key] = db[key] and db[key].healthColorMode end
    for _, button in ipairs(row.buttons) do
        if button._msuf2Value == mode then MenuWorld.FireScript(button, "OnClick", "LeftButton") end
    end
    Settle()
    for key, value in pairs(before) do
        if value ~= M.EnsureDB()[key].healthColorMode then
            Check(M.ControlSchema.MatchesWrite(row._msuf2ControlSchema, key .. ".healthColorMode"),
                "global action changed an undeclared physical setting: " .. key)
        end
    end
    config.Refresh()
    Check(control():GetValue() == mode, "mode selection was not refreshed")
end
local unitKeys = { "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }
-- The frames this client has: a pick reaches those; a saved mode of a frame it lacks stays as saved.
local clientUnits, seeded = {}, nil
for _, tab in ipairs(M.EditorShell.Module("unitframes").adapter.ScopeTabs()) do clientUnits[tab.value] = true end
local function Seed(global, override)
    seeded = override
    local db = M.EnsureDB()
    db.general.barMode, db.general.darkMode, db.general.useClassColors = global, global == "dark", global == "class"
    for _, key in ipairs(unitKeys) do
        db[key] = db[key] or {}
        db[key].healthColorMode = override
        db[key].portraitBorderColorR = 0.173
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        db[key] = db[key] or {}
        db[key].gfBarMode = "gradient"
    end
    M.Refresh()
    M.SyncExternalHistoryState()
    config.Refresh()
    return db
end
-- After a pick of mode: every frame inherits it but those in own (key -> the mode it keeps); the client's groups keep their
-- seeded Gradient unless groupsFollow (the old global mode was Gradient too).
local clientGroups = {}
for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do clientGroups["gf_" .. entry.value] = true end
local function Inherits(mode, own, groupsFollow)
    own = own or {}
    local db = M.EnsureDB()
    for _, key in ipairs(unitKeys) do
        if clientUnits[key] then
            Check(db[key].healthColorMode == own[key], key .. (own[key] and " lost its own mode " .. own[key] or " still masks global " .. mode))
        else
            Check(db[key].healthColorMode == seeded, key .. ", a frame " .. flavor .. " lacks, lost its saved mode")
        end
        Check(db[key].portraitBorderColorR == 0.173, key .. " lost custom color channels")
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        if groupsFollow and clientGroups[key] then
            Check(db[key].gfBarMode == nil, key .. " showed the old mode Gradient but did not follow the pick")
        else
            Check(db[key].gfBarMode == "gradient", key .. " settings changed")
        end
    end
    local player = own.player and own.player:lower() or mode
    Check(config.GetSpec("player").health.mode:lower() == player, "runtime player does not use " .. player)
end
-- The saved mode keys one pick moves: the global three and every frame's own mode.
local function Modes()
    local db = M.EnsureDB()
    local saved = { barMode = db.general.barMode, darkMode = db.general.darkMode, useClassColors = db.general.useClassColors }
    for key in pairs(M.UNIT_KEYS) do saved[key] = db[key] and db[key].healthColorMode end
    return saved
end
local function SameModes(want, why)
    local have = Modes()
    for key, value in pairs(want) do Check(have[key] == value, why .. ": " .. key .. " is " .. tostring(have[key]) .. ", not " .. tostring(value)) end
    for key, value in pairs(have) do Check(want[key] == value, why .. ": " .. key .. " is " .. tostring(value) .. " beside the saved modes") end
end
Settle()
-- Suite presets/installer choices put a mode on every frame; exercise both
-- a changed global value and an already-selected value with conflicting locals.
local function Exercise(name, control)
    surface = name
    for _, mode in ipairs({ "dark", "class", "unified", "gradient" }) do
        -- Every frame shows the old mode (in the runtime's other spelling): all follow the pick.
        local old = mode == "dark" and "class" or "dark"
        Seed(old, old:upper())
        Click(mode, control)
        Inherits(mode)
        -- A re-selection with a mode of each frame's own: they keep it.
        local own = mode == "class" and "DARK" or "CLASS"
        Seed(mode, own)
        Click(mode, control)
        local kept = {}
        for _, key in ipairs(unitKeys) do kept[key] = own end
        Inherits(mode, kept, mode == "gradient")
    end
    -- One history step restores the exact mixed per-frame choice, and redo fans
    -- out again. A frame's own mode survives the pick; one that showed the old mode follows.
    local db = Seed("class", "CLASS")
    db.target.healthColorMode = "GRADIENT"
    M.SyncExternalHistoryState()
    local mixed, steps = Modes(), M.GetHistoryState().undoCount
    Click("dark", control)
    Check(control()._msuf2CommandAction.historyScope == false, "the pick's undo step is not the whole profile")
    Check(M.GetHistoryState().undoCount == steps + 1, "the global mode change took " .. (M.GetHistoryState().undoCount - steps) .. " undo steps")
    local picked = Modes()
    Check(M.Undo(), "global mode change was not undoable")
    Settle()
    Check(M.GetHistoryState().undoCount == steps, "one undo did not take back the whole global mode change")
    SameModes(mixed, "undo lost global or individual modes")
    Check(M.Redo(), "global mode change was not redoable")
    Settle()
    config.Refresh()
    Inherits("dark", { target = "GRADIENT" })
    SameModes(picked, "redo did not make the following frames follow again")
    db = M.EnsureDB()
    db.player.healthColorMode = "CLASS"
    config.Refresh()
    Check(config.GetSpec("player").health.mode == "class", "individual override no longer works")
    M.SyncExternalHistoryState()
    Click("dark", control)
    Inherits("dark", { player = "CLASS", target = "GRADIENT" })
end
-- The unit frame colors and the NPC type colors share one saved table: each card's reset clears its own colors only.
local function ResetOwnColors(section, path, own, other)
    M.Widgets.EnsureSectionContent(assert(M.cache.opt_colors.sections[section], section))
    M.EnsureDB().npcColors = {}
    for key in (own .. " " .. other):gmatch("%S+") do M.EnsureDB().npcColors[key] = { r = 0.17, g = 0.23, b = 0.49 } end
    M.ClearHistory()
    local id = M.ControlMeta("opt_colors", "advanced", path).controlId
    MenuWorld.FireScript(assert(M.RuntimeControlCatalog.Get(id), "no " .. path .. " button").widget, "OnClick", "LeftButton")
    Settle()
    local function Holds(keys, want, what)
        for key in keys:gmatch("%S+") do
            Check(((M.EnsureDB().npcColors or {})[key] ~= nil) == want, path .. " " .. what .. " " .. key)
        end
    end
    Holds(own, false, "left")
    Holds(other, true, "also cleared")
    Check(M.Undo(), path .. " was not undoable")
    Settle()
    Holds(own .. " " .. other, true, "Undo did not restore")
    M.EnsureDB().npcColors = {}
end
local REACTIONS, TYPES = "friendly neutral enemy dead tapped", "npcBoss npcMiniboss npcCaster npcMelee npcRegular"
ResetOwnColors("colors_unit", "unitframe.reset", REACTIONS, TYPES)
ResetOwnColors("colors_npc_type", "npc_type.reset", TYPES, REACTIONS)
-- The palette is one undoable edit. Its source is always the client's colors, even after a manual edit or a second click.
do
    M.Widgets.EnsureSectionContent(assert(M.cache.opt_colors.sections.colors_classes))
    local function Pick(path)
        local id = M.ControlMeta("opt_colors", "advanced", path).controlId
        local widget = assert(M.RuntimeControlCatalog.Get(id), "missing " .. path).widget
        MenuWorld.FireScript(widget, "OnClick", "LeftButton")
        Settle()
    end
    local source = mw.env.RAID_CLASS_COLORS.MAGE
    local red, green, blue = source.r, source.g, source.b
    local custom = { r = .11, g = .22, b = .33 }
    M.EnsureDB().classColors = { MAGE = custom }
    M.ClearHistory()
    Pick("class_bar.muted")
    local function CheckPalette(factor)
        local r, g, b = mw.core.UFBarTextCommon.ClassColorForToken("MAGE")
        Check(r == red * factor and g == green * factor and b == blue * factor, "wrong class tint in the runtime cache")
        Check(source.r == red and source.g == green and source.b == blue, "changed Blizzard colors")
    end
    CheckPalette(.75)
    for token, color in pairs(mw.env.RAID_CLASS_COLORS) do
        local stored = M.EnsureDB().classColors[token]
        Check(stored and stored.r == color.r * .75 and stored.g == color.g * .75 and stored.b == color.b * .75, "wrong tint for " .. token)
    end
    Pick("class_bar.muted")
    CheckPalette(.75)
    Check(M.Undo(), "palette was not undoable")
    Settle()
    Check(M.EnsureDB().classColors.MAGE.r == .11, "palette undo lost the custom color")
    Check(M.Redo(), "palette was not redoable")
    Settle()
    Pick("class_bar.reset_all")
    CheckPalette(1)
end
Exercise("page", PageModeControl)
Exercise("editor", EditorModeControl)
-- A later step on one frame's own mode (recorded under that frame's root, as its Health control does) is taken back alone: the
-- pick's step holds the whole profile, so the frame's step does not carry the mode the pick cleared. Last, because the apply of
-- a frame's undo queues timers this fixture cannot settle.
local function UndoFrameStepAfterPick(name, control)
    surface = name
    Seed("class", "CLASS")
    Click("dark", control)
    local cleared = Modes()
    M.CaptureHistory("Health color", "test:frame_mode", function() M.EnsureDB().player.healthColorMode = "UNIFIED" end,
        "player.healthColorMode")
    Check(M.Undo(), "a frame's own mode change was not undoable")
    SameModes(cleared, "undo of a frame's own mode after the pick")
    Check(M.Undo(), "the global mode change was not undoable after a frame's own mode change")
    Check(M.EnsureDB().player.healthColorMode == "CLASS" and M.EnsureDB().general.barMode == "class", "the second undo did not restore the pick")
end
UndoFrameStepAfterPick("editor", EditorModeControl)
surface = "page"
-- The ordinary segment no-op remains unchanged; only global coloring opts in.
local section = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
local ordinary = M.Widgets.Segment(section, "Regression", { { value = "a", text = "A" } }, 120)
local calls = 0
M.BindSegment(nil, ordinary, function() return "a" end, function() calls = calls + 1 end)
MenuWorld.FireScript(ordinary.buttons[1], "OnClick", "LeftButton")
Check(calls == 0, "an unchanged unrelated segment ran its setter")
print("menu_global_color_mode: " .. checks .. " checks passed (" .. flavor .. ")")