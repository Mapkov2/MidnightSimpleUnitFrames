-- menu_all_frames_own_smoke.lua <root> <client> [case]
-- Own values of All frames (FrameDefaultsOwn): a frame whose value differs from the All frames value keeps it through every
-- All frames edit; only a release brings it back. The third argument runs one case:
--   page     a frame page opened first answers Custom / Use All frames by the same rule, with no saved All frames value
--   vote     a fresh profile shows what most frames use; exactly the odd frames are own
--   frames   each client votes over its own frames (fewer on Classic)
--   globals  the static key map matches each frame's decorated parts
--   factory  a slot never saved that differs ab Werk is own before any edit, stays unsaved through an edit, a release writes it
--   edit     an edit sets the following slots, keeps the own ones and writes no frameDefaultOverrides
--   flag     an old frameDefaultOverrides flag on a slot that equals All frames follows the next edit
--   release  a release of one frame or of all is one undo step; Undo brings the own values back
--   drag     a slider drag through an own frame's value does not capture it and stays one step
--   picker   a color picker drag (an unannounced transaction) through an own frame's color does not capture it
--   dots     a mapped color painted through the section dots releases the frame that owns the old color, keeps the other
--   family   boss1-5 / arena1-3: one own member stays, its siblings follow, a release takes it back
--   global   an All frames write of a real global releases the frames that own its old value, keeps the others
--   barmode  a frame's own bar mode survives a pick, one that shows the old mode follows; release and undo
--   castfont a frame's own castbar text sizes survive a shared size write, the others follow; release and undo
--   warm     own counts are learned in timer slices while All frames is open, never while the menu is closed
-- A raw profile write is announced as real writers do (ApplyService.NoteWrite, which SyncExternalHistoryState also calls): the own
-- values read it through the write stamp.
local root, client, only = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        -- The factory profile the own values compare with is decoded through the client's codec.
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
local Own = M.FrameDefaultsOwn
local factory = assert(M.UnitSectionsShared.FactoryProfile(), "no factory profile")
local Read = M.UnitEditorReset.Read
local EMPTY = {}
local function Announce() M.ApplyService.NoteWrite() end

-- The All frames catalog, built on first use: the page case runs before it, as a frame page opened first does.
local rows, globals, globalRows
local function Catalog()
    if rows then return end
    rows, globals, globalRows = {}, {}, {}
    for _, part in ipairs(M.EditorShell.Module("framedefaults").adapter.Parts("all frames")) do
        for _, s in ipairs(part.settings) do
            if s.frameDefault then rows[s.id] = rows[s.id] or s
            elseif s.savedKey then
                globals[s.savedKey] = globals[s.savedKey] or s
                globalRows[#globalRows + 1] = s
            end
        end
    end
end
local function Row(id)
    Catalog()
    return assert(rows[id], "no All frames row " .. id)
end
local function Access(row) return assert(M.EditorSpecs.RowAccess(row, "all frames"), "no access to " .. row.savedKey) end
-- A slot as a frame shows it: the saved value, else the factory one.
local function Value(path)
    local value = Read(db, path)
    if value == nil then value = Read(factory, path) end
    return value
end
local function Steps() return #M.historyUndo end
local function OwnScopes(row)
    local list = {}
    for _, frame in ipairs(Own.Frames(row)) do list[#list + 1] = frame.scope end
    table.sort(list)
    return table.concat(list, " ")
end
local groups, mythic = {}, false
for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    groups[#groups + 1] = entry.value
    mythic = mythic or entry.value == "mythicraid"
end
-- A saved slot of a frame's own table ("gf_party.nameFontSize").
local function Put(path, value)
    local scope, key = path:match("^([^.]+)%.([^.]+)$")
    db[scope][key] = value
end
local function Find(parts, key)
    for _, part in ipairs(parts) do
        for _, s in ipairs(part.settings or EMPTY) do
            if s.savedKey == key then return part, s end
        end
    end
end
local function Editor(scope)
    local ui = assert(M.EditorPilot.Open(scope))
    mw:RunTimers()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 2400)
    ui:Layout()
    return ui
end

local cases, order = {}, {}
local function Case(name, fn) cases[name], order[#order + 1] = fn, name end

Case("page", function()
    local saved = db.general.frameDefaults
    assert(not (saved and saved.nameFontSize ~= nil), "the profile saved an All frames name size")
    -- Target of Target's name size is apart from what most frames use: its row says Custom, Player's (it follows) keeps no note.
    local ui = Editor("targettarget")
    local part, own = Find(ui.parts, "targettarget.nameFontSize")
    assert(own, "no Target of Target name size row")
    local note, goal = M.FrameDefaults.Origin(own)
    assert(note and note:find("^Custom %- All frames") and goal and goal.scope == "all frames",
        "Target of Target's own name size says " .. tostring(note))
    local units = M.EditorShell.Module("unitframes").adapter
    local _, follows = Find(units.Parts("player"), "player.nameFontSize")
    assert(follows and M.FrameDefaults.Origin(follows) == nil, "Player follows an unsaved All frames value but shows a note")
    local _, party = Find(M.EditorShell.Module("groupframes").adapter.Parts("party"), "gf_party.nameFontSize")
    note = party and M.FrameDefaults.Origin(party)
    assert(note and note:find("^Custom %- All frames"), "Party's own name size says " .. tostring(note))
    -- A status row: its field comes from the status catalog, built for that row alone.
    local _, marker = Find(units.Parts("player"), "player.showRaidMarker")
    assert(marker and marker.section == "status_icons", "no Player raid marker status row")
    local keptMarker = Read(db, "player.showRaidMarker")
    assert(M.FrameDefaults.Origin(marker) == nil, "Player's raid marker follows but shows a note")
    Put("player.showRaidMarker", not Value("player.showRaidMarker"))
    Announce()
    note = M.FrameDefaults.Origin(marker)
    assert(note and note:find("^Custom %- All frames"), "Player's own raid marker switch says " .. tostring(note))
    Put("player.showRaidMarker", keptMarker)
    Announce()
    -- "Use All frames" offers the own row and writes the value most frames use, in one step.
    local before = Value("targettarget.nameFontSize")
    assert(ui:SelectPart(part.key))
    mw:RunTimers()
    local actions = assert(M.FrameDefaults.LocalAction(ui, part, {}), "no actions for " .. part.key)
    local use = actions[#actions]
    assert(use and use.label == "Use All frames", "Target of Target offers no Use All frames for its own name size")
    local open, offered = M.Widgets.OpenDropdown, nil
    M.Widgets.OpenDropdown = function(_, items, _, choose)
        for _, item in ipairs(items) do
            if item.key == "targettarget.nameFontSize" then
                offered = true
                choose(item.value)
            end
        end
    end
    local steps = Steps()
    use.click(ui.headerAction)
    M.Widgets.OpenDropdown = open
    assert(offered and Value("targettarget.nameFontSize") == 14 and Steps() == steps + 1,
        "Use All frames did not write the value most frames use in one step: " .. tostring(Value("targettarget.nameFontSize")))
    -- Use All frames saves the value it wrote as the All frames value (Project): the row then shows the plain link.
    note = M.FrameDefaults.Origin(own)
    assert(note and not note:find("^Custom") and db.general.frameDefaults.nameFontSize == 14,
        "Target of Target follows All frames but says " .. tostring(note))
    assert(M.Undo())
    mw:RunTimers()
    assert(Value("targettarget.nameFontSize") == before, "Undo did not bring Target of Target's own name size back")
    -- The status catalog is built for a status row alone (FrameDefaults' Field): every frame row a status field reaches is one.
    Catalog()
    local status, checked = {}, 0
    for _, row in pairs(rows) do
        if row.indicator then M.FrameDefaults.Slots(row, function(_, path) status[path] = row.kind end) end
    end
    local function Check(parts)
        for _, p in ipairs(parts) do
            for _, s in ipairs(p.settings or EMPTY) do
                if s.savedKey and status[s.savedKey] == s.kind then
                    assert(s.section == "status_icons" or s.section == "sicons", s.savedKey .. " reaches a status field from section "
                        .. tostring(s.section))
                    checked = checked + 1
                end
            end
        end
    end
    for _, tab in ipairs(units.ScopeTabs()) do
        if tab.value ~= "all frames" then Check(units.Parts(tab.value)) end
    end
    for _, name in ipairs(groups) do Check(M.EditorShell.Module("groupframes").adapter.Parts(name)) end
    assert(checked > 50, "only " .. checked .. " frame rows reach a status field")
end)

Case("vote", function()
    local marker = Access(Row("raidMarkerSize"))
    assert(marker.get() == 14, "a fresh profile shows raid marker size " .. tostring(marker.get()) .. ", not what most frames use (14)")
    assert(OwnScopes(Row("raidMarkerSize")) == (mythic and "mythicraid" or ""), "own raid marker frames: " .. OwnScopes(Row("raidMarkerSize")))
    -- The group frames' factory name size is smaller, Target of Target's too: those are the own frames.
    local name = Row("nameFontSize")
    assert(Access(name).get() == 14 and OwnScopes(name) == (mythic and "mythicraid " or "") .. "party raid targettarget",
        "own name size frames: " .. OwnScopes(name))
    -- The aura icon size: the own frames are exactly those with a slot (saved or not) apart from the shown value, per slot.
    local icon = Row("groupIconSize")
    local shown, apart = Access(icon).get(), {}
    M.FrameDefaults.Slots(icon, function(scope, _, value)
        if value ~= shown then apart[scope] = (apart[scope] or 0) + 1 end
    end)
    for _, frame in ipairs(Own.Frames(icon)) do
        assert(apart[frame.scope] == frame.own, frame.scope .. " owns " .. frame.own .. " icon sizes, " .. tostring(apart[frame.scope]) .. " differ")
        apart[frame.scope] = nil
    end
    assert(not next(apart), "a frame apart from All frames is not listed as own: " .. tostring(next(apart)))
    assert(shown ~= icon.initial, "the aura icon size shows its initial value " .. tostring(shown) .. ", not what most frames use")
end)

Case("frames", function()
    local expect = ({
        Mainline = "arena boss focus focustarget mythicraid party pet pettarget player raid target targettarget",
        Mists = "arena boss focus focustarget party pet pettarget player raid target targettarget",
        Forever = "boss focus focustarget party pet pettarget player raid target targettarget",
        TBC = "arena focus focustarget party pet pettarget player raid target targettarget",
        Vanilla = "party pet pettarget player raid target targettarget",
    })[client]
    Catalog()
    local seen, count = {}, 0
    for _, row in pairs(rows) do
        count = count + 1
        M.FrameDefaults.Slots(row, function(scope) seen[scope] = true end)
        Own.Value(row)
        for _, frame in ipairs(Own.Frames(row)) do
            assert(frame.own >= 1 and frame.own <= frame.total, row.id .. " " .. frame.scope .. " counts " .. frame.own .. "/" .. frame.total)
        end
    end
    local list = {}
    for scope in pairs(seen) do list[#list + 1] = scope end
    table.sort(list)
    assert(count > 100 and table.concat(list, " ") == expect, client .. " frames: " .. table.concat(list, " "))
end)

Case("globals", function()
    Catalog()
    -- Each frame's parts decorate the per-frame key of a real global (UnitEditorOverrides): by control, unit and group side.
    local decorated = {}
    local function Collect(parts, side)
        for _, part in ipairs(parts) do
            for _, s in ipairs(part.settings or EMPTY) do
                local field = s.barField or s.fontField
                if field then
                    local entry = decorated[s.control] or { kind = s.barField and "bar" or "font" }
                    decorated[s.control] = entry
                    assert(entry[side] == nil or entry[side] == field, s.control .. " decorates two " .. side .. " keys")
                    entry[side] = field
                end
            end
        end
    end
    local units = M.EditorShell.Module("unitframes").adapter
    for _, tab in ipairs(units.ScopeTabs()) do
        if tab.value ~= "all frames" then Collect(units.Parts(tab.value), "unit") end
    end
    for _, name in ipairs(groups) do Collect(M.EditorShell.Module("groupframes").adapter.Parts(name), "group") end
    -- The unit editor shows its health textures under its own Basics controls.
    local TEXTURES = { ["general.barTexture"] = "healthBarTexture", ["general.barBackgroundTexture"] = "healthBarBackgroundTexture" }
    local seen, mapped = {}, 0
    for _, row in ipairs(globalRows) do
        local key, entry = row.savedKey, decorated[row.control]
        local map = Own.Global(key)
        if entry then
            local unit = entry.unit or TEXTURES[key] or false
            assert(map and map[1] == entry.kind and map[2] == unit and map[3] == (entry.group or false),
                key .. " maps to " .. (map and tostring(map[1]) .. " " .. tostring(map[2]) .. " " .. tostring(map[3]) or "nothing")
                .. ", its parts to " .. entry.kind .. " " .. tostring(unit) .. " " .. tostring(entry.group))
            if not seen[key] then seen[key], mapped = true, mapped + 1 end
        end
    end
    for key in pairs(globals) do
        local map = Own.Global(key)
        assert(seen[key] or not map or map.value, key .. " is mapped but no frame decorates its rows")
    end
    assert(client ~= "Mainline" or mapped == 73, "Mainline maps " .. mapped .. " real globals, the pin is 73")
    -- The per-frame values outside UnitEditorOverrides read and release their own slots (cases barmode, castfont).
    for _, key in ipairs({ "general.barMode", "general.castbarSpellNameFontSize", "general.castbarTimeFontSize" }) do
        assert(globals[key] and Own.Global(key) and Own.Global(key).value, key .. " is no own-value row of All frames")
    end
end)

Case("factory", function()
    -- A slot the profile never saved shows its factory value. Party's and Raid's name size (and Mythic raid's raid marker size)
    -- are apart ab Werk: own before any edit, untouched and unsaved through an edit, written by a release.
    local function Check(id, odd)
        local row = Row(id)
        local access = Access(row)
        local kept = {}
        for _, path in ipairs(odd) do
            kept[path] = Read(db, path)
            Put(path, nil)
        end
        Announce()
        -- History takes the unsaved slots as its new start, so an Undo can leave them unsaved again.
        M.ClearHistory()
        local shown = access.get()
        for _, path in ipairs(odd) do
            local made = Read(factory, path)
            assert(made ~= nil and made ~= shown, path .. ": factory " .. tostring(made) .. " is not apart from " .. tostring(shown))
            assert(Own.Owns(row, path), path .. " (unsaved, factory " .. tostring(made) .. ") is not own before any edit")
        end
        local before, paths = {}, {}
        M.FrameDefaults.Slots(row, function(_, path, value) before[path], paths[#paths + 1] = value, path end)
        local own = {}
        for _, path in ipairs(paths) do own[path] = Own.Owns(row, path) end
        local steps, new = Steps(), shown + 2
        access.write(new)
        -- Display equals write: every slot the page reported as following took the value, every own one kept its own.
        M.FrameDefaults.Slots(row, function(_, path, value)
            if own[path] then assert(value == before[path], path .. " (own) changed to " .. tostring(value))
            else assert(value == new, path .. " (following) shows " .. tostring(value) .. ", not " .. new) end
        end)
        for _, path in ipairs(odd) do
            assert(Read(db, path) == nil and Value(path) == Read(factory, path), path .. " was written by the edit")
            assert(Own.Owns(row, path), path .. " is no longer own after the edit")
        end
        assert(Own.Release({ row }))
        for _, path in ipairs(odd) do assert(Read(db, path) == new, path .. " was not written by the release") end
        assert(Steps() == steps + 2, "the edit and the release are not one step each")
        assert(M.Undo())
        -- Checked before the timers: the group refresh they run saves its own defaults into empty group slots.
        for _, path in ipairs(odd) do assert(Read(db, path) == nil, "Undo of the release did not leave " .. path .. " unsaved") end
        mw:RunTimers()
        assert(M.Undo())
        mw:RunTimers()
        assert(access.get() == shown, "Undo of the edit left All frames at " .. tostring(access.get()))
        for _, path in ipairs(odd) do Put(path, kept[path]) end
        Announce()
        M.ClearHistory()
    end
    Check("nameFontSize", { "gf_party.nameFontSize", "gf_raid.nameFontSize" })
    if mythic then Check("raidMarkerSize", { "gf_mythicraid.raidMarkerSize" }) end
end)

Case("edit", function()
    -- Party and Raid own their factory name size; Target gets a value of its own.
    local row = Row("nameFontSize")
    local access = Access(row)
    -- An unsaved slot whose factory value is the All frames value follows.
    db.target.nameFontSize, db.pet.nameFontSize = 30, nil
    M.SyncExternalHistoryState()
    local party, raid = Value("gf_party.nameFontSize"), Value("gf_raid.nameFontSize")
    assert(access.get() == 14 and party ~= 14 and raid ~= 14)
    local overrides = db.general.frameDefaultOverrides
    access.write(20)
    assert(Value("player.nameFontSize") == 20 and Value("pet.nameFontSize") == 20, "the edit missed a following frame")
    assert(Value("target.nameFontSize") == 30, "the edit overwrote Target's own value")
    assert(Value("gf_party.nameFontSize") == party and Value("gf_raid.nameFontSize") == raid, "the edit overwrote a group's own value")
    assert(db.general.frameDefaultOverrides == overrides, "the edit wrote frameDefaultOverrides")
    access.write(22)
    assert(Value("player.nameFontSize") == 22 and Value("target.nameFontSize") == 30 and Value("gf_party.nameFontSize") == party)
    assert(OwnScopes(row):find("target", 1, true) and OwnScopes(row):find("party", 1, true))
    -- Once All frames reaches Target's value, Target owns nothing apart: the next edit takes it along.
    access.write(30)
    access.write(31)
    assert(Value("target.nameFontSize") == 31 and Value("gf_party.nameFontSize") == party, "Target kept a value equal to All frames")
end)

Case("flag", function()
    local row = Row("raidMarkerSize")
    local g = db.general
    g.frameDefaults = g.frameDefaults or {}
    g.frameDefaults.raidMarkerSize = 16
    db.player.raidMarkerSize, db.target.raidMarkerSize = 16, 30
    local flags = { ["player.raidMarkerSize"] = true, ["target.raidMarkerSize"] = true }
    g.frameDefaultOverrides = flags
    M.SyncExternalHistoryState()
    Access(row).write(18)
    assert(Value("player.raidMarkerSize") == 18, "a flagged Player that shows the All frames value did not follow")
    assert(Value("target.raidMarkerSize") == 30, "a flagged Target with its own value was overwritten")
    local count = 0
    for _ in pairs(flags) do count = count + 1 end
    assert(g.frameDefaultOverrides == flags and count == 2 and flags["player.raidMarkerSize"] and flags["target.raidMarkerSize"],
        "the edit changed frameDefaultOverrides")
    g.frameDefaultOverrides = nil
    Announce()
end)

Case("release", function()
    local row = Row("raidMarkerSize")
    local access = Access(row)
    db.target.raidMarkerSize, db.gf_raid.raidMarkerSize = 30, 9
    M.SyncExternalHistoryState()
    local before = OwnScopes(row)
    assert(before:find("raid", 1, true) and before:find("target", 1, true), "own raid marker frames: " .. before)
    local raid, shown = Value("gf_raid.raidMarkerSize"), access.get()
    local steps = Steps()
    assert(Own.Release({ row }, "raid"))
    assert(Steps() == steps + 1, "a release of one frame is not one step")
    assert(Value("gf_raid.raidMarkerSize") == shown and access.get() == shown, "Raid did not take the All frames value")
    assert(not (" " .. OwnScopes(row) .. " "):find(" raid ", 1, true), "Raid is still own after its release")
    assert(M.Undo())
    mw:RunTimers()
    assert(Value("gf_raid.raidMarkerSize") == raid and OwnScopes(row) == before, "Undo did not bring Raid's own value back")
    local kept = {}
    M.FrameDefaults.Slots(row, function(_, path, value) kept[path] = value end)
    assert(Own.Release({ row }))
    assert(Steps() == steps + 1 and OwnScopes(row) == "", "a release of every frame is not one step or left " .. OwnScopes(row))
    M.FrameDefaults.Slots(row, function(_, path, value) assert(value == shown, path .. " kept " .. tostring(value)) end)
    assert(M.Undo())
    mw:RunTimers()
    M.FrameDefaults.Slots(row, function(_, path, value) assert(value == kept[path], "Undo lost " .. path) end)
    assert(Own.Release({ Row("cooldownDecimalSeconds") }, "raid") == false and Steps() == steps, "a release of nothing own made a step")
end)

Case("drag", function()
    local ui = Editor("all frames")
    local row
    for _, s in ipairs(ui.partByKey.Name.settings) do if s.id == "nameFontSize" then row = s end end
    assert(row and ui:Reveal("all frames", "Name", row))
    mw:RunTimers()
    local slider = assert(ui.unitEditorWidgets[row.key], "no All frames name size slider")
    local shown, party, raid = Access(row).get(), Value("gf_party.nameFontSize"), Value("gf_raid.nameFontSize")
    assert(party ~= shown and raid ~= shown, "Party and Raid do not own their name size")
    local steps, player = Steps(), Read(db, "player.nameFontSize")
    World.FireScript(slider, "OnMouseDown", "LeftButton")
    World.FireScript(slider, "OnValueChanged", party)
    assert(Value("player.nameFontSize") == party, "the drag did not pass Party's value")
    World.FireScript(slider, "OnValueChanged", party + 5)
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    assert(Value("player.nameFontSize") == party + 5, "the drag did not end on its last value")
    assert(Value("gf_party.nameFontSize") == party, "the drag captured Party's own value it passed")
    assert(Value("gf_raid.nameFontSize") == raid, "the drag overwrote Raid's own value")
    assert(Steps() == steps + 1, "the drag is not one step")
    assert(M.Undo())
    mw:RunTimers()
    assert(Read(db, "player.nameFontSize") == player and Value("gf_party.nameFontSize") == party and Access(row).get() == shown,
        "Undo did not bring the values before the drag back")
end)

-- The maximum health loss color, a real global with a per-frame override: Player owns the All frames color itself (it follows the
-- next write), Target owns another one (it keeps it). Returns the All frames editor with the color's row revealed.
local COLOR, KEYS = "general.tempMaxHealthColor", { "tempMaxHealthColorR", "tempMaxHealthColorG", "tempMaxHealthColorB" }
local function Near(a, b) return type(a) == "number" and math.abs(a - b) < 0.002 end
local function Is(t, r, g, b) return Near(t[KEYS[1]], r) and Near(t[KEYS[2]], g) and Near(t[KEYS[3]], b) end
local function ColorSetup()
    local g = db.general
    g.tempMaxHealthEnabled = true
    g[KEYS[1]], g[KEYS[2]], g[KEYS[3]] = 0.7, 0.1, 0.1
    for unit, rgb in pairs({ player = { 0.7, 0.1, 0.1 }, target = { 0.2, 0.2, 0.2 } }) do
        local conf = db[unit]
        conf.barStyle = conf.barStyle or {}
        for i, key in ipairs(KEYS) do conf.barStyle[key], conf[key] = true, rgb[i] end
    end
    M.SyncExternalHistoryState()
    local Overrides = M.UnitEditorOverrides
    assert(Overrides.FrameValue("player", "bar", "tempMaxHealthColor") == "same", "Player does not own the All frames color")
    assert(Overrides.FrameValue("target", "bar", "tempMaxHealthColor") == "own", "Target does not own another color")
    local ui = Editor("all frames")
    local part, s = Find(ui.parts, COLOR)
    assert(s and ui:Reveal("all frames", part.key, s), "no All frames row " .. COLOR)
    mw:RunTimers()
    assert(ui.inPalette and ui.inPalette[s] and ui.headerPalette and ui.headerPalette:IsEnabled(), COLOR .. " is not behind enabled dots")
    return ui, s
end
local function ColorResult(steps, r, g, b, what)
    local Overrides = M.UnitEditorOverrides
    assert(Steps() == steps + 1, what .. " is not one step")
    assert(Is(db.general, r, g, b), what .. " did not reach All frames")
    assert(Overrides.FrameValue("player", "bar", "tempMaxHealthColor") == nil, what .. ": Player kept the old All frames color as its own")
    assert(Overrides.FrameValue("target", "bar", "tempMaxHealthColor") == "own" and Is(db.target, 0.2, 0.2, 0.2),
        what .. " took Target's own color")
    assert(M.Undo())
    mw:RunTimers()
    assert(Is(db.general, 0.7, 0.1, 0.1) and Overrides.FrameValue("player", "bar", "tempMaxHealthColor") == "same",
        "Undo of " .. what .. " lost Player's own color")
end

Case("picker", function()
    -- MenuWorld's ColorSelect gets the native texture slots the real picker uses (menu_group_homes_review_smoke).
    local create = mw.env.CreateFrame
    mw.env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "ColorSelect" then
            local function Thumb(self, path)
                local region = self:CreateTexture()
                region:SetTexture(path)
                return region
            end
            function frame:SetColorWheelTexture(texture) self.wheelTexture = texture end
            function frame:SetColorValueTexture(texture) self.valueTexture = texture end
            function frame:SetColorWheelThumbTexture(path) self.wheelThumb = Thumb(self, path) end
            function frame:SetColorValueThumbTexture(path) self.valueThumb = Thumb(self, path) end
            function frame:GetColorWheelThumbTexture() return self.wheelThumb end
            function frame:GetColorValueThumbTexture() return self.valueThumb end
            function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
        end
        return frame
    end
    local ui, s = ColorSetup()
    local open, panel = M.Widgets.OpenColorContextPicker, nil
    M.Widgets.OpenColorContextPicker = function(...)
        panel = open(...)
        return panel
    end
    World.FireScript(ui.headerPalette, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    mw.env.CreateFrame = create
    assert(panel, "the color picker did not open")
    local label = ui.inPalette[s].decl.colorLabel or s.label
    for _, owner in ipairs(panel.owners or EMPTY) do
        if owner._msuf2ColorLabel == label then panel:SetOwner(owner) end
    end
    assert(panel.owner and panel.owner._msuf2ColorLabel == label, "the picker has no " .. label)
    local steps = Steps()
    -- The drag passes Target's color: at the next tick All frames equals it, and a fresh own set would take Target along.
    panel:Apply(0.5, 0.5, 0.5)
    assert(mw.core.History.OpenHistoryTransaction(), "the picker drag runs outside a transaction")
    panel:Apply(0.2, 0.2, 0.2)
    panel:Apply(0.9, 0.8, 0.7)
    panel:Finish(false)
    mw:RunTimers()
    ColorResult(steps, 0.9, 0.8, 0.7, "the picker drag")
end)

Case("dots", function()
    -- The section dots' palette writes each color through its row's access (EditorRows' palette target), as the painter does.
    local ui, s = ColorSetup()
    local open, picked = M.Widgets.OpenColorContextPicker, nil
    M.Widgets.OpenColorContextPicker = function(_, owners) picked = owners end
    World.FireScript(ui.headerPalette, "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    local label, owner = ui.inPalette[s].decl.colorLabel or s.label, nil
    for _, item in ipairs(picked or EMPTY) do
        if item._msuf2ColorLabel == label then owner = item end
    end
    assert(owner, "the dots offer no " .. label)
    local steps = Steps()
    owner:_msuf2BeginColorInteraction()
    owner._msuf2OnColorChanged(0.3, 0.6, 0.9, 1)
    owner:_msuf2CommitColorInteraction()
    mw:RunTimers()
    ColorResult(steps, 0.3, 0.6, 0.9, "the dots write")
end)

Case("family", function()
    local boss, arena = M.SupportsFrameScope("boss"), M.SupportsFrameScope("arena")
    if not boss and not arena then return print("family: " .. client .. " has no boss or arena frames") end
    local row = Row("cooldownDecimalSeconds")
    local access = Access(row)
    local shown = access.get()
    local function Path(unit) return "auras3.perUnit." .. unit .. ".layoutShared.buffCooldownDecimalSeconds" end
    local function Set(unit, value)
        local perUnit = db.auras3.perUnit
        perUnit[unit] = perUnit[unit] or {}
        perUnit[unit].layoutShared = perUnit[unit].layoutShared or {}
        perUnit[unit].layoutShared.buffCooldownDecimalSeconds = value
    end
    if boss then Set("boss3", shown + 4) end
    if arena then Set("arena2", shown + 4) end
    M.SyncExternalHistoryState()
    -- Members per family as the client has them (boss1-5; arena1-3 on Mainline, arena1-5 on the classic clients).
    local members = mw.core.MSUF_Auras3.LaneKeySchema.UNIT_FAMILIES
    local family = {}
    for _, name in ipairs({ "boss", "arena" }) do
        for _, unit in ipairs(M.SupportsFrameScope(name) and members[name] or EMPTY) do
            if unit ~= "boss3" and unit ~= "arena2" then family[#family + 1] = unit end
        end
    end
    for _, frame in ipairs(Own.Frames(row)) do
        assert(frame.scope == "boss" or frame.scope == "arena", frame.scope .. " owns cooldown decimals")
        assert(frame.own == 1 and frame.total == 2 * #members[frame.scope], frame.scope .. " owns " .. frame.own .. "/" .. frame.total)
    end
    assert(OwnScopes(row) == (arena and boss and "arena boss" or boss and "boss" or "arena"), "own family frames: " .. OwnScopes(row))
    local overrides = db.general.frameDefaultOverrides
    access.write(shown + 1)
    for _, unit in ipairs(family) do assert(Value(Path(unit)) == shown + 1, unit .. " did not follow All frames") end
    if boss then assert(Value(Path("boss3")) == shown + 4, "the edit overwrote boss3's own value") end
    if arena then assert(Value(Path("arena2")) == shown + 4, "the edit overwrote arena2's own value") end
    assert(db.general.frameDefaultOverrides == overrides, "the edit wrote frameDefaultOverrides")
    local steps = Steps()
    assert(Own.Release({ row }, boss and "boss" or "arena"))
    assert(Steps() == steps + 1)
    assert(Value(Path(boss and "boss3" or "arena2")) == shown + 1, "the release missed the own family member")
    if boss and arena then assert(Value(Path("arena2")) == shown + 4 and OwnScopes(row) == "arena", "the boss release reached arena") end
end)

Case("global", function()
    Catalog()
    local key = "general.healthGlossStrength"
    local access = Access(assert(globals[key], "no All frames row " .. key))
    local g, Overrides = db.general, M.UnitEditorOverrides
    g.healthGlossEnabled, g.healthGlossStrength = true, 30
    db.player.barStyle, db.player.healthGlossStrength = { healthGlossStrength = true }, 30
    db.target.barStyle, db.target.healthGlossStrength = { healthGlossStrength = true }, 80
    M.SyncExternalHistoryState()
    assert(Overrides.FrameValue("player", "bar", "healthGlossStrength") == "same")
    assert(Overrides.FrameValue("target", "bar", "healthGlossStrength") == "own")
    local steps = Steps()
    access.write(60)
    assert(Steps() == steps + 1, "the global write is not one step")
    assert(g.healthGlossStrength ~= 30, "the global write did not reach All frames")
    assert(Overrides.FrameValue("player", "bar", "healthGlossStrength") == nil, "Player kept the old All frames value as its own")
    assert(Overrides.FrameValue("target", "bar", "healthGlossStrength") == "own" and db.target.healthGlossStrength == 80,
        "the global write took Target's own value")
    assert(OwnScopes(globals[key]) == "target", "own gloss frames: " .. OwnScopes(globals[key]))
    assert(M.Undo())
    mw:RunTimers()
    assert(g.healthGlossStrength == 30 and Overrides.FrameValue("player", "bar", "healthGlossStrength") == "same", "Undo lost Player's own value")
    assert(Own.Release({ globals[key] }, "target"))
    assert(Overrides.FrameValue("target", "bar", "healthGlossStrength") == nil and Steps() == steps + 1, "the release kept Target's value")
    assert(M.Undo())
end)

-- The bar mode (owner 2026-12-18, replaces the pick that cleared every frame's mode): a frame's mode apart from All frames is
-- own and survives a pick, one that shows the All frames mode follows it; a release brings the own one back.
Case("barmode", function()
    Catalog()
    local key = "general.barMode"
    local row, g, config = globals[key], db.general, mw.core.UF.Config
    local access = Access(row)
    assert(OwnScopes(row) == "", "a fresh profile owns bar modes: " .. OwnScopes(row))
    local kept = { g.barMode, g.darkMode, g.useClassColors }
    g.barMode, g.darkMode, g.useClassColors = "dark", true, false
    -- Player and Party show Dark Mode (they follow), Target and Raid have modes of their own.
    db.player.healthColorMode, db.target.healthColorMode = "DARK", "CLASS"
    db.gf_party.gfBarMode, db.gf_raid.gfBarMode = "dark", "CUSTOM"
    M.SyncExternalHistoryState()
    assert(OwnScopes(row) == "raid target", "own bar mode frames: " .. OwnScopes(row))
    local steps = Steps()
    access.write("unified")
    assert(Steps() == steps + 1, "the pick is not one step")
    assert(g.barMode == "unified" and db.player.healthColorMode == nil and db.gf_party.gfBarMode == nil,
        "the frames that showed the old mode did not follow the pick")
    assert(db.target.healthColorMode == "CLASS" and db.gf_raid.gfBarMode == "CUSTOM", "the pick cleared a frame's own mode")
    assert(OwnScopes(row) == "raid target", "own bar mode frames after the pick: " .. OwnScopes(row))
    config.Refresh()
    assert(config.GetSpec("player").health.mode:lower() == "unified" and config.GetSpec("target").health.mode:lower() == "class",
        "the frames do not draw the modes the pick left them")
    assert(M.Undo())
    mw:RunTimers()
    assert(g.barMode == "dark" and db.player.healthColorMode == "DARK" and db.gf_party.gfBarMode == "dark"
        and db.target.healthColorMode == "CLASS", "Undo did not bring the modes before the pick back")
    -- The release of one frame, then of every frame: one step each.
    assert(Own.Release({ row }, "target"))
    assert(Steps() == steps + 1 and db.target.healthColorMode == nil and db.gf_raid.gfBarMode == "CUSTOM"
        and OwnScopes(row) == "raid", "the release of Target: " .. OwnScopes(row))
    assert(M.Undo())
    mw:RunTimers()
    assert(db.target.healthColorMode == "CLASS", "Undo did not bring Target's own mode back")
    assert(Own.Release({ row }))
    assert(Steps() == steps + 1 and db.target.healthColorMode == nil and db.gf_raid.gfBarMode == nil and OwnScopes(row) == "",
        "the release of every frame left " .. OwnScopes(row))
    assert(M.Undo())
    mw:RunTimers()
    -- The Health gradient switch picks Gradient for a while: the following frames go along and come back on Off, own modes stay.
    local gradient = Access(assert(globals["general.enableHealthGradient"], "no All frames Health gradient switch"))
    gradient.write(true)
    assert(g.barMode == "gradient" and db.player.healthColorMode == nil and db.gf_party.gfBarMode == nil, "the gradient switch left a follower behind")
    assert(db.target.healthColorMode == "CLASS" and db.gf_raid.gfBarMode == "CUSTOM", "the gradient switch cleared a frame's own mode")
    gradient.write(false)
    assert(g.barMode == "dark" and db.player.healthColorMode == "DARK" and db.gf_party.gfBarMode == "dark"
        and db.target.healthColorMode == "CLASS", "the gradient switch's Off did not bring the modes back")
    db.player.healthColorMode, db.target.healthColorMode, db.gf_party.gfBarMode, db.gf_raid.gfBarMode = nil, nil, nil, nil
    g.barMode, g.darkMode, g.useClassColors = kept[1], kept[2], kept[3]
    M.SyncExternalHistoryState()
end)

-- The castbar text sizes of a frame against the shared ones (0: the font size; a time 0: the frame's spell text size).
Case("castfont", function()
    Catalog()
    local spell, time = globals["general.castbarSpellNameFontSize"], globals["general.castbarTimeFontSize"]
    assert(OwnScopes(spell) == "" and OwnScopes(time) == "", "a fresh profile owns castbar text sizes")
    local g = db.general
    local keys = { "fontSize", "castbarSpellNameFontSize", "castbarTimeFontSize", "castbarPlayerSpellNameFontSize",
        "castbarTargetSpellNameFontSize", "castbarPlayerTimeFontSize", "castbarTargetTimeFontSize" }
    local kept = {}
    for i, k in ipairs(keys) do kept[i] = g[k] end
    -- Player's spell size is the one it shows anyway (the font size), Target's is its own; the times alike against a shared 12.
    g.fontSize, g.castbarSpellNameFontSize, g.castbarTimeFontSize = 14, 0, 12
    g.castbarPlayerSpellNameFontSize, g.castbarTargetSpellNameFontSize = 14, 18
    g.castbarPlayerTimeFontSize, g.castbarTargetTimeFontSize = 12, 9
    M.SyncExternalHistoryState()
    assert(OwnScopes(spell) == "target" and OwnScopes(time) == "target", "own castbar sizes: " .. OwnScopes(spell) .. " / " .. OwnScopes(time))
    local steps = Steps()
    Access(spell).write(16)
    assert(Steps() == steps + 1 and g.castbarSpellNameFontSize == 16, "the shared spell size write is not one step")
    assert(g.castbarPlayerSpellNameFontSize == nil and g.castbarTargetSpellNameFontSize == 18, "the write did not keep the own size alone")
    Access(time).write(13)
    assert(g.castbarPlayerTimeFontSize == nil and g.castbarTargetTimeFontSize == 9 and OwnScopes(time) == "target",
        "the shared time size write did not keep the own size alone")
    assert(M.Undo() and M.Undo())
    mw:RunTimers()
    assert(g.castbarSpellNameFontSize == 0 and g.castbarPlayerSpellNameFontSize == 14 and g.castbarPlayerTimeFontSize == 12,
        "Undo did not bring the sizes back")
    assert(Own.Release({ spell }, "target"))
    assert(Steps() == steps + 1 and g.castbarTargetSpellNameFontSize == nil and OwnScopes(spell) == "", "the release kept Target's size")
    assert(M.Undo())
    mw:RunTimers()
    assert(g.castbarTargetSpellNameFontSize == 18, "Undo did not bring Target's own size back")
    for i, k in ipairs(keys) do g[k] = kept[i] end
    M.SyncExternalHistoryState()
end)

Case("warm", function()
    Catalog()
    local ui = assert(M.EditorPilot.Open("all frames"))
    mw:RunTimers()
    assert(M.activeKey == "frame_defaults" and M.frame:IsShown())
    local list = {}
    for _, s in ipairs(ui.partByKey["Status text"].settings) do if s.frameDefault then list[#list + 1] = s end end
    list[#list + 1] = Row("nameFontSize")
    list[#list + 1] = globals["general.healthGlossStrength"]
    local seen, want = {}, 0
    for _, s in ipairs(list) do
        for _, frame in ipairs(Own.Frames(s)) do
            if not seen[frame.scope] then seen[frame.scope], want = true, want + 1 end
        end
    end
    M.MarkMenuDataDirty()
    assert(Own.StepCount(list) == nil, "the counts were known before they were learned")
    mw:RunTimers()
    assert(Own.StepCount(list) == want, "learned " .. tostring(Own.StepCount(list)) .. " own frames, " .. want .. " own")
    -- The menu closes while a slice waits: the close cancels it and nothing is learned until All frames opens again.
    M.MarkMenuDataDirty()
    assert(Own.StepCount(list) == nil)
    M.frame:Hide()
    assert(not M.frame:IsShown())
    mw:RunTimers()
    assert(Own.StepCount(list) == nil, "own counts were learned while the menu was closed")
    mw:RunTimers()
    assert(Own.StepCount(list) == nil, "own counts were learned while the menu was closed")
    assert(M.Open("home"))
    assert(M.EditorPilot.Open("all frames"))
    mw:RunTimers()
    assert(M.activeKey == "frame_defaults" and M.frame:IsShown(), "All frames did not open again")
    M.MarkMenuDataDirty()
    assert(Own.StepCount(list) == nil)
    mw:RunTimers()
    assert(Own.StepCount(list) == want, "the slices did not resume after the menu opened again")
end)

local ran = 0
for _, name in ipairs(order) do
    if not only or only == name then
        cases[name]()
        ran = ran + 1
    end
end
assert(ran > 0, "no case " .. tostring(only))
print("PASS all frames own values (" .. (only or "all cases") .. "): " .. client)
