-- menu_editor_reset_smoke.lua <repo root> <client> [child case]
-- Child read-raise: a row read that raises inside the part reset's count; the next frame puts the cleared key back.
-- Child read-logout: the same raise with a logout in its frame; the logout puts the key back before the profile flush.
local root, client, case = ...
local Kit = dofile(root .. "/tools/tests/armed_test_kit.lua")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.C_EncodingUtil = codec.New()
        env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
local factory = assert(M.UnitSectionsShared.FactoryProfile(), "could not decode the client's actual factory profile")
assert(factory.target.oocFadeEnabled == false and factory.target.alphaExcludeTextPortrait == true)
for key, value in pairs(factory.target) do db.target[key] = M.DeepCopy(value) end
local ui = assert(M.EditorPilot.Open("target", "Opacity"))
mw:RunTimers()
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
local part = assert(ui.partByKey["Opacity"])
for _, scope in ipairs({ "all frames", "target" }) do
    for _, candidatePart in ipairs(ui.mod.adapter.Parts(scope)) do
        for _, record in ipairs(candidatePart.settings) do
            local key = record.savedKey
            local scopeMatches = scope == "all frames" and (key:match("^general%.") or key:match("^auras3%.shared%.") or key:match("^bars%."))
                or scope == "target" and key:match("^target%.")
            if record.scalarReset and scopeMatches and not record.geometry and not record.overrideSwitch and record ~= candidatePart.presence then
                local actual = factory
                for token in key:gmatch("[^.]+") do
                    if type(actual) ~= "table" then actual = nil break end
                    actual = actual[tonumber(token) or token]
                end
                if type(actual) == "table" then actual = nil end
                assert(actual == record.factoryValue, "changed factory projection for " .. client .. " " .. key)
            end
        end
    end
end
local readFactory = M.UnitSectionsShared.FactoryProfile
M.UnitSectionsShared.FactoryProfile = function() error("opening or rendering Reset decoded the native factory") end
M.UnitEditorReset.Count(ui, part)
M.UnitSectionsShared.FactoryProfile = readFactory
local otherFlag = db.target.hlOverride
local enabled, range = db.target.enabled, db.target.rangeFadeEnabled
db.target.oocFadeEnabled, db.target.alphaExcludeTextPortrait = true, false
db.player.oocFadeEnabled, db.general.unrelated = true, 23
M.SyncExternalHistoryState()
local message
M.ShowPrompt = function(_, notice) message = notice return true end
local function Prompt()
    ui:RefreshSelection()
    assert(ui.resetPart and ui.resetPart:IsShown() and ui.resetPart.count == 2, "wrong number of factory changes")
    World.FireScript(ui.resetPart, "OnClick", "LeftButton")
    assert(message and message.text:find("Fade frame out of combat", 1, true) and message.text:find("Keep text + portrait visible", 1, true))
    return message.onAccept
end
local accept = Prompt()
local reset, clear = ui.resetPart, ui.resetPart.ClearAllPoints
reset.ClearAllPoints = function() error("the fixed reset button moved on a part switch") end
assert(db.target.oocFadeEnabled == true and db.target.alphaExcludeTextPortrait == false, "showing the confirmation wrote settings")
ui:SelectPart("Health")
assert(accept() == false and db.target.alphaExcludeTextPortrait == false, "stale confirmation changed another part")
ui:SelectPart("Opacity")
reset.ClearAllPoints = clear
local point, parent, relative = reset:GetPoint(1)
assert(reset:GetNumPoints() == 1 and point == "TOPRIGHT" and parent == ui.inspector and relative == "TOPRIGHT", "reset lost its anchor")
accept = Prompt()
ui:SelectPart("Health")
ui:SelectPart("Opacity")
assert(accept() == false and db.target.oocFadeEnabled == true, "returning revived an old reset")
accept = Prompt()
-- The part reset writes in a turn of its own (MSUF.RunEach); the stub notes the turn's batch and profile. Each setter
-- runs in that turn, on this profile, with changes.done naming its change. The harness RunEach walks the item in the
-- caller's turn, so a raise is played instead of raised: "partial" ends the turn after both setters wrote, "first"
-- ends it in the first setter before its write.
local core, turn, play, wrote = mw.core, nil, nil, nil
local runEach = core.RunEach
core.RunEach = function(list, fn, changes, profile, ...)
    if not debug.getinfo(fn, "S").source:find("MSUF_Menu2_UnitEditorReset.lua", 1, true) then
        return runEach(list, fn, changes, profile, ...)
    end
    turn = { changes = changes, db = profile }
    if play == "partial" then
        for i = 1, 2 do
            changes.done = i
            changes[i].binding.set(changes[i].default)
        end
        wrote = profile.target.oocFadeEnabled == false and profile.target.alphaExcludeTextPortrait == true
    elseif play == "first" then
        changes.done = 1
    else
        runEach(list, fn, changes, profile, ...)
    end
    turn = nil
end
local commands, done = {}, {}
for _, s in ipairs(part.settings) do
    if s.savedKey == "target.oocFadeEnabled" or s.savedKey == "target.alphaExcludeTextPortrait" then
        local command = M.EditorSpecs.RowAccess(s, "target").command
        local set = command.set
        commands[command] = set
        command.set = function(value)
            done[#done + 1] = turn and turn.db == db and turn.changes.done or false
            return set(value)
        end
    end
end
assert(accept(), "native confirmed reset refused")
for command, set in pairs(commands) do command.set = set end
assert(#done == 2 and done[1] == 1 and done[2] == 2, "a part reset setter ran outside its turn: " .. tostring(done[1]) .. "," .. tostring(done[2]))
assert(db.target.oocFadeEnabled == false and db.target.alphaExcludeTextPortrait == true and not ui.resetPart:IsShown())
assert(db.target.enabled == enabled and db.target.hlOverride == otherFlag and db.player.oocFadeEnabled and db.general.unrelated == 23 and db.target.rangeFadeEnabled == range)
assert(M.Undo(), "part reset lacked a native history entry")
mw:RunTimers()
assert(db.target.oocFadeEnabled and db.target.alphaExcludeTextPortrait == false, "both edits need one Undo")
assert(M.Redo(), "part reset could not Redo")
mw:RunTimers()
assert(db.target.oocFadeEnabled == false and db.target.alphaExcludeTextPortrait == true)
-- A turn that ends after part of the batch is written: in the same click each key the batch started on goes back to
-- what it held, directly (no setter, no undo step), the aura config generation is bumped once, and one profile apply
-- shows what was put back. A turn that ends before any write puts nothing back, bumps nothing and applies nothing.
local runtime, applied = core.ProfileRuntime, {}
local profileApply = runtime.Apply
runtime.Apply = function(reason, applyAll, ...)
    if not tostring(reason):find("^MSUF2_EDITOR_PART_RESET") then return profileApply(reason, applyAll, ...) end
    applied[#applied + 1] = tostring(reason) .. ":" .. tostring(applyAll)
end
local a3 = assert(core.MSUF_Auras3, "the aura runtime is not loaded")
local bump, bumps = a3.BumpRuntimeConfig, 0
a3.BumpRuntimeConfig = function(...)
    bumps = bumps + 1
    return bump(...)
end
local function Play(mode)
    db.target.oocFadeEnabled, db.target.alphaExcludeTextPortrait = true, false
    M.SyncExternalHistoryState()
    accept = Prompt()
    local before, undo = M.DeepCopy(db.target), M.GetHistoryState().undoCount
    play, wrote = mode, nil
    assert(accept() == false, "a part reset whose turn ended early answered true: " .. mode)
    play = nil
    for key, value in pairs(before) do
        if type(value) ~= "table" then assert(db.target[key] == value, mode .. ": the part reset did not put back target." .. key) end
    end
    assert(M.GetHistoryState().undoCount == undo, mode .. ": the part reset made an undo step for what it put back")
end
Play("partial")
assert(wrote and #applied == 1 and applied[1] == "MSUF2_EDITOR_PART_RESET_RESTORE:false" and bumps == 1,
    "the put-back did not bump the aura config and apply the profile once: " .. table.concat(applied, ",") .. " bumps=" .. bumps)
Play("first")
assert(#applied == 1 and bumps == 1, "a part reset with nothing put back applied the profile or bumped the aura config")
core.RunEach, runtime.Apply, a3.BumpRuntimeConfig = runEach, profileApply, bump
mw:RunTimers()
db.target.oocFadeEnabled, db.target.alphaExcludeTextPortrait = true, false
accept = Prompt()
db.target.alphaExcludeTextPortrait = true
assert(not accept() and db.target.oocFadeEnabled, "a changed candidate applied a stale multi-field reset")
-- UX12 C8-31: the prompt names each change once; a label two blocks share carries its block.
do
    local hp, power = db.target.hpBarAlpha, db.target.powerBarAlpha
    db.target.hpBarAlpha, db.target.powerBarAlpha = 0.5, 0.5
    message = nil
    assert(M.UnitEditorReset.Prompt(ui, part) and message, "the Opacity reset showed no prompt")
    for _, label in ipairs({ "Health bar opacity", "Power bar opacity" }) do
        local name = M.Tr(label)
        local _, last = message.text:find(name, 1, true)
        assert(last and not message.text:find(name, last + 1, true), "missing or repeated opacity label: " .. message.text)
    end
    db.target.hpBarAlpha, db.target.powerBarAlpha = hp, power
end
-- A slider whose key the factory profile leaves absent: the part reset clears the saved key (as 7.0's section reset did), the row reads
-- the value of an absent key again, and one Undo brings the saved value back. On one unit and on All frames.
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local function SavedValue(path, set, value)
    local record, keys = db, {}
    for token in path:gmatch("[^.]+") do keys[#keys + 1] = token end
    for i = 1, #keys - 1 do record = record[keys[i]] end
    if set then record[keys[#keys]] = value end
    return record[keys[#keys]]
end
-- Child read-raise: the read raises with the key and its read copy cleared. The exit probe sees them cleared, plays
-- the guard's next frame, and then sees both back and the count as before. Child read-logout: the same raise, then
-- PLAYER_LOGOUT with no frame in between, to every native handler in registration order: the key is back when the
-- profile sync flushes (the guard's logout heal, Kernel/MSUF_Lifecycle.lua).
if case == "read-raise" or case == "read-logout" then
    local scope, path, value = "all frames", "general.castbarOutlineThickness", 3
    SavedValue(path, true, nil)
    M.UnitEditorAuraRows.Release()
    local _, row, sliderUi, sliderPart = Rows.Show(mw, scope, path)
    local access = M.EditorSpecs.RowAccess(row, scope)
    local quiet = M.UnitEditorReset.Count(sliderUi, sliderPart)
    SavedValue(path, true, value)
    local copy, field = M.UnitEditorAuraRows.PreviewProfile().general, path:match("^general%.(.+)$")
    local read, guard = access.get, M.UnitEditorRows.Guard
    Kit.ExitProbe(function()
        local cleared = SavedValue(path) == nil and copy[field] == nil and guard.on
        if case == "read-logout" then
            local sync, flushed = mw.core.ProfileSync, nil
            local flush = sync.Flush
            sync.Flush = function(...)
                flushed = SavedValue(path) == value and copy[field] == value
                return flush(...)
            end
            for _, frame in ipairs(mw.world.widgets.frames) do
                local handler = frame.events and frame.events.PLAYER_LOGOUT and frame:GetScript("OnEvent")
                if handler then handler(frame, "PLAYER_LOGOUT") end
            end
            -- The flush frame registers one timer after PLAYER_LOGIN (Kernel/MSUF_Lifecycle.lua), which the menu world
            -- never fires. Its handler is ProfileSync.Flush alone, and it runs after every earlier handler: called here.
            if flushed == nil then sync.Flush() end
            print("EXIT-TICK read-logout cleared=" .. tostring(cleared) .. " flushed=" .. tostring(flushed))
            return
        end
        guard.frame:GetScript("OnUpdate")(guard.frame, 0.016)
        local healed = not guard.on and not guard.frame:IsShown()
        local back = SavedValue(path) == value and copy[field] == value
        access.get = read
        local counted = M.UnitEditorReset.Count(sliderUi, sliderPart) == quiet + 1
        print("EXIT-TICK read-raise cleared=" .. tostring(cleared) .. " healed=" .. tostring(healed) .. " back=" .. tostring(back)
            .. " counted=" .. tostring(counted))
    end)
    access.get = function() error("the row read failed") end -- raise: read-raise
    M.UnitEditorReset.Count(sliderUi, sliderPart)
    return
end
for _, case in ipairs({ { "player", "player.nameFontSize", 20 }, { "all frames", "general.castbarOutlineThickness", 3 } }) do
    local scope, path, value = case[1], case[2], case[3]
    SavedValue(path, true, nil)
    M.UnitEditorAuraRows.Release()
    local widget, row, sliderUi, sliderPart = Rows.Show(mw, scope, path)
    assert(row.kind == "slider" and row.factoryValue == nil, path .. " is not a slider the factory leaves absent")
    local access = M.EditorSpecs.RowAccess(row, scope)
    local absent, quiet = access.get(), M.UnitEditorReset.Count(sliderUi, sliderPart)
    M.SyncExternalHistoryState()
    widget._msuf2CommandAction.set(value)
    mw:RunTimers()
    assert(SavedValue(path) == value and access.get() == value, scope .. ": the slider did not store its value")
    assert(M.UnitEditorReset.Count(sliderUi, sliderPart) == quiet + 1, scope .. ": the part reset does not count the slider")
    -- The reset reads the row with its key cleared, with the editor row guard up first: a read that raises leaves the key
    -- cleared until the guard's next frame puts it back (child read-raise).
    local read, guard, during = access.get, M.UnitEditorRows.Guard, nil
    if guard.frame then guard.frame:GetScript("OnUpdate")(guard.frame, 0.016) end
    assert(not guard.on, scope .. ": the guard's next frame left it up")
    -- The binding check reads the row again with its key in place; only the read with the key cleared counts here.
    access.get = function(...)
        if SavedValue(path) == nil then during = guard.on and guard.frame:IsShown() end
        return read(...)
    end
    local counted = M.UnitEditorReset.Count(sliderUi, sliderPart)
    access.get = read
    assert(during == true, scope .. ": the reset read the row before the guard was up, or with its key in place")
    assert(SavedValue(path) == value and counted == quiet + 1, scope .. ": the reset read changed the saved key")
    -- The reset puts the value back into the aura rows' read copy as well. That copy is rewritten in place by the next read after a
    -- write, so a table goes into it as a copy: the saved table itself would be written to, even after the profile let go of it.
    local field = path:match("^general%.(.+)$")
    if field then
        local saved = SavedValue(path, true, { value })
        local copy = M.UnitEditorAuraRows.PreviewProfile().general
        access.get = function() return absent end
        M.UnitEditorReset.Count(sliderUi, sliderPart)
        access.get = read
        assert(SavedValue(path) == saved and copy == M.UnitEditorAuraRows.Snapshot().general, scope .. ": the reset count replaced a table")
        assert(copy[field] ~= saved and copy[field][1] == value, scope .. ": the read copy holds the saved table itself")
        SavedValue(path, true, value)
        M.UnitEditorAuraRows.Release()
    end
    M.SyncExternalHistoryState()
    local opts
    M.ShowPrompt = function(_, spec) opts = spec end
    assert(M.UnitEditorReset.Prompt(sliderUi, sliderPart), scope .. ": the part reset lists no change")
    assert(opts.onAccept() == true, scope .. ": the part reset refused")
    mw:RunTimers()
    assert(SavedValue(path) == nil and access.get() == absent, scope .. ": the part reset did not clear the slider key")
    assert(M.UnitEditorReset.Count(sliderUi, sliderPart) == quiet, scope .. ": the part reset still counts the slider")
    assert(M.Undo(), scope .. ": the slider reset left no undo step")
    mw:RunTimers()
    assert(SavedValue(path) == value and access.get() == value, scope .. ": one Undo did not bring the slider value back")
    assert(M.Redo(), scope .. ": the slider reset could not Redo")
    mw:RunTimers()
    assert(SavedValue(path) == nil, scope .. ": Redo did not clear the slider key again")
end
-- The group editor serves the same part reset: one group part's plain rows, in the open group only, to the factory profile, in one undo step.
-- Rows the preview moves (width, offsets) and rows of another group or part stay where they are.
mw.core.GF.EnsureDB()
M.ShowPrompt = function(_, notice) message = notice return true end
for _, group in ipairs({ "gf_party", "gf_raid" }) do
    for key, value in pairs(factory[group]) do db[group][key] = M.DeepCopy(value) end
end
local gui = assert(M.GroupEditor.Open("party"))
mw:RunTimers()
gui.body:SetSize(1250, 540)
gui.inspectorPanel:SetSize(380, 470)
gui:Layout()
-- The first paint of the group part reset reads the factory profile on the next frame.
mw:RunTimers()
local Group = assert(gui.mod.adapter.ResetPart, "the group editor has no part reset")
local whole = assert(gui.partByKey["Whole group"])
gui:SelectPart("Whole group")
local function Label(part, key)
    for _, s in ipairs(part.settings) do if s.savedKey == key then return s.label end end
    error("no row for " .. key)
end
-- A switch and two sliders the factory profile holds, and a switch it leaves absent (the reset clears that key again).
local FIELDS = { "clickCastEnabled", "maxColumns", "spacing", "centerSolo" }
local function Edit(group)
    local conf, base = db[group], factory[group]
    conf.clickCastEnabled, conf.maxColumns, conf.spacing, conf.centerSolo = not base.clickCastEnabled, base.maxColumns + 1, base.spacing + 3, true
end
local function Edited(group)
    local conf, base = db[group], factory[group]
    return conf.clickCastEnabled ~= base.clickCastEnabled and conf.maxColumns ~= base.maxColumns and conf.spacing ~= base.spacing
        and conf.centerSolo == true
end
local function Pristine(group)
    local conf, base = db[group], factory[group]
    return conf.clickCastEnabled == base.clickCastEnabled and conf.maxColumns == base.maxColumns and conf.spacing == base.spacing
        and not conf.centerSolo
end
assert(Group.Count(gui, whole) == 0 and Pristine("gf_party"), "a pristine group part counts a change")
for _, part in ipairs(gui.parts) do
    gui:SelectPart(part.key)
    assert(Group.Count(gui, part) == 0 and not (gui.resetPart and gui.resetPart:IsShown()), "a pristine group part offers a reset: " .. part.key)
end
gui:SelectPart("Whole group")
Edit("gf_party")
Edit("gf_raid")
local width, offsetX = db.gf_party.width, db.gf_party.offsetX
db.gf_party.width, db.gf_party.offsetX = width + 11, offsetX + 7
local rest = db.gf_party.hpBarAlpha
db.gf_party.hpBarAlpha = .31
M.SyncExternalHistoryState()
local function GroupPrompt()
    gui:RefreshSelection()
    assert(gui.resetPart and gui.resetPart:IsShown() and gui.resetPart.count == 4, "the group part does not count its four changes")
    message = nil
    World.FireScript(gui.resetPart, "OnClick", "LeftButton")
    assert(message, "the group part reset showed no prompt")
    return message.onAccept
end
local accept = GroupPrompt()
assert(message.text:find("Reset " .. gui.mod.adapter.PartLabel(whole, "party") .. " to defaults?", 1, true), "the prompt names another part")
for _, key in ipairs(FIELDS) do
    assert(message.text:find(Label(whole, "gf_party." .. key), 1, true), "the prompt does not name " .. key)
end
assert(Edited("gf_party"), "showing the group confirmation wrote settings")
-- Combat refuses the reset itself, however late the confirmation was answered.
mw.world.widgets:SetCombat(true)
assert(accept() == false and Edited("gf_party"), "combat allowed the group part reset")
message = nil
assert(Group.Prompt(gui, whole) == false and message == nil, "combat showed the group confirmation")
mw.world.widgets:SetCombat(false)
accept = GroupPrompt()
assert(accept() == true, "the confirmed group part reset refused")
mw:RunTimers()
assert(Pristine("gf_party") and Edited("gf_raid"), "the group part reset left a field changed, or reached another group")
assert(db.gf_party.centerSolo == nil, "the group part reset did not clear the key the factory leaves absent")
assert(db.gf_party.width == width + 11 and db.gf_party.offsetX == offsetX + 7, "the group part reset moved the frame the preview places")
assert(db.gf_party.hpBarAlpha == .31, "the group part reset reached another part")
assert(gui.resetPart and not gui.resetPart:IsShown(), "the group part kept its button after the reset")
assert(M.Undo(), "the group part reset lacked a history entry")
mw:RunTimers()
assert(Edited("gf_party") and Edited("gf_raid"), "the four group fields need one Undo")
assert(M.Redo(), "the group part reset could not Redo")
mw:RunTimers()
assert(Pristine("gf_party") and Edited("gf_raid") and db.gf_party.width == width + 11, "Redo did not put the group part back")
-- A part with no plain row to reset offers no button, whatever the group holds.
gui:SelectPart("Aura lists")
assert(Group.Count(gui, gui.partByKey["Aura lists"]) == 0 and not (gui.resetPart and gui.resetPart:IsShown()), "a part without plain rows shows a reset")
-- A row whose setter converts what it is given cannot take its stored value back: the strip opacity is typed in percent and stored as a
-- fraction, so at 0 the row reads what the key holds, and the factory fraction would go through the percent setter.
gui:SelectPart("Name bar")
local strip, was = gui.partByKey["Name bar"], { db.gf_party.nameBarEnabled, db.gf_party.nameBarAlpha }
db.gf_party.nameBarEnabled, db.gf_party.nameBarAlpha = true, 0
assert(Group.Count(gui, strip) == 0, "a converting group row is offered a reset")
db.gf_party.nameBarEnabled, db.gf_party.nameBarAlpha = was[1], was[2]
gui:SelectPart("Whole group")
-- A size the preview sets is not reset with the part: of a part's three edited fields only the plain one goes back.
gui:SelectPart("Member targets")
local targets, party = gui.partByKey["Member targets"], db.gf_party
local before = { party.targetsEnabled, party.targetsColumns, party.targetsHeight, party.targetsWidth }
party.targetsEnabled, party.targetsColumns, party.targetsHeight, party.targetsWidth = true, before[2] + 1, before[3] + 3, before[4] + 5
assert(Group.Count(gui, targets) == 1, "a size the preview sets is counted in the part reset")
message = nil
assert(Group.Prompt(gui, targets) and message, "the part with one plain change showed no confirmation")
assert(message.onAccept() == true, "the part reset with a size refused")
mw:RunTimers()
assert(party.targetsColumns == factory.gf_party.targetsColumns and party.targetsHeight == before[3] + 3 and party.targetsWidth == before[4] + 5,
    "the part reset moved a size the preview sets, or missed the plain field")
party.targetsEnabled, party.targetsColumns, party.targetsHeight, party.targetsWidth = before[1], before[2], before[3], before[4]
M.ClearHistory()
gui:SelectPart("Whole group")
-- A session without the factory profile offers no group part reset, and the editor keeps painting.
M.UnitSectionsShared.FactoryProfile = function() return nil end
assert(Group.Count(gui, whole) == 0 and gui.mod.adapter.ResetPart == nil, "the part reset stays offered without a factory profile")
gui:SelectPart("Whole group")
assert(not (gui.resetPart and gui.resetPart:IsShown()), "a part reset shows without a factory profile")
M.UnitSectionsShared.FactoryProfile = readFactory
local script = assert(arg and arg[0], "script path required")
local raise = "menu_editor_reset_smoke.lua:" .. Kit.LineOf(script, "-- raise: " .. "read-raise") .. ": the row read failed"
local output = Kit.Child(script, { root, client, "read-raise" }, raise)
assert(output:find("EXIT-TICK read-raise cleared=true healed=true back=true counted=true", 1, true),
    "a row read that raised kept its key cleared after the next frame:\n" .. output)
output = Kit.Child(script, { root, client, "read-logout" }, raise)
assert(output:find("EXIT-TICK read-logout cleared=true flushed=true", 1, true),
    "a row read that raised in the frame of a logout left its key cleared when the profile was flushed:\n" .. output)
-- Shared edits are a single profile action. Per-lane exceptions survive a
-- slider crossing, a family refresh, an own block's All the same and one-step Undo.
do
    local defaults = assert(M.EditorPilot.Open("all frames"))
    defaults.body:SetSize(1250, 540)
    defaults.inspectorPanel:SetSize(380, 470)
    defaults:Layout()
    local function Access(part, id)
        for _, row in ipairs(defaults.partByKey[part].settings) do
            if row.id == id then return assert(M.EditorSpecs.RowAccess(row, "all frames")) end
        end
        error("no shared editor setting " .. id)
    end
    Access("Cooldown text", "cooldownDecimalSeconds")
    local function Buff(unit) return db.auras3.perUnit[unit].layoutShared end
    local exceptionUnit = M.SupportsFrameScope("focus") and "focus" or "target"
    local function CheckValues(baseline, exception)
        assert(Buff("player").buffCooldownDecimalSeconds == baseline)
        assert(Buff(exceptionUnit).buffCooldownDecimalSeconds == exception)
        assert(db.gf_party.auras.buff.cooldownDecimalSeconds == baseline)
        assert(db.gf_party.spellIndicators.style.cooldownDecimalSeconds == baseline)
        if M.SupportsFrameScope("boss") then
            assert(Buff("boss1").buffCooldownDecimalSeconds == baseline)
            assert(Buff("boss2").buffCooldownDecimalSeconds == exception)
        end
    end
    Buff("player").buffCooldownDecimalSeconds = 3
    Buff(exceptionUnit).buffCooldownDecimalSeconds = 6
    db.gf_party.auras.buff.cooldownDecimalSeconds = 3
    if M.SupportsFrameScope("boss") then
        Buff("boss1").buffCooldownDecimalSeconds = 3
        Buff("boss2").buffCooldownDecimalSeconds = 6
    end
    local renderer = db.gf_party.auras.renderer
    local before = M.EditorShell.Module("unitframes").scope
    M.SyncExternalHistoryState()
    -- The crossing is one slider drag (one step) through the exceptions' value 6. Two separate edits are two steps: the
    -- second releases a frame that the first brought to the All frames value (menu_all_frames_own_smoke "edit").
    local cdRow
    for _, row in ipairs(defaults.partByKey["Cooldown text"].settings) do
        if row.id == "cooldownDecimalSeconds" then cdRow = row end
    end
    assert(defaults:Reveal("all frames", "Cooldown text", cdRow))
    mw:RunTimers()
    local slider = assert(defaults.unitEditorWidgets[cdRow.key], "no shared decimal slider")
    local steps = #M.historyUndo
    World.FireScript(slider, "OnMouseDown", "LeftButton")
    World.FireScript(slider, "OnValueChanged", 6)
    World.FireScript(slider, "OnValueChanged", 0)
    World.FireScript(slider, "OnMouseUp", "LeftButton")
    mw:RunTimers()
    assert(#M.historyUndo == steps + 1, "the shared decimal drag is not one step")
    CheckValues(0, 6)
    assert(db.gf_party.auras.renderer == renderer and before == M.EditorShell.Module("unitframes").scope)
    assert(M.Undo())
    CheckValues(3, 6)
    assert(M.Redo())
    CheckValues(0, 6)
    local found = assert(M.EditorPilot.RevealResult("frame_defaults", {
        controlId = "menu2.frame.defaults.shared.cooldown.decimal.seconds", settingKey = "general.frameDefaults.cooldownDecimalSeconds",
    }), "global decimal search missed")
    assert(found and defaults.inspectedKey == "Cooldown text")
    assert(defaults:SelectPart("Cooldown text"))
    local prompt, accept = M.ShowPrompt
    M.ShowPrompt = function(_, options) accept = options.onAccept end
    -- A section's own block (FrameDefaultsSteps) names the frames that keep their own value of a row, learned after the page
    -- opened; a chip brings its frame back, "All the same" every one, in one step each and with no prompt.
    local function OwnBlock(part, id)
        local field
        for _, row in ipairs(defaults.partByKey[part].settings) do if row.id == id then field = row end end
        M.ApplyService.NoteWrite()
        assert(defaults:Reveal("all frames", part, assert(field, "no shared editor setting " .. id)))
        mw:RunTimers()
        local key, chips = M.FrameDefaultsOwn.Key(field), {}
        for _, entry in ipairs(defaults.entries) do
            local name = entry.custom and entry.custom.key
            local block = name and name:find("^ownframes:") and defaults.currentRows.widgets[name]
            for _, s in ipairs(block and block.same.list or {}) do
                if M.FrameDefaultsOwn.Key(s) == key then
                    for _, chip in ipairs(block.chips) do if chip:IsShown() then chips[chip.scope] = chip end end
                    return block, chips
                end
            end
        end
        return nil, chips
    end
    local function Click(button)
        local steps = #M.historyUndo
        World.FireScript(assert(button, "no own block button"), "OnClick", "LeftButton")
        mw:RunTimers()
        assert(#M.historyUndo == steps + 1, "an own block button is not one step")
    end
    local oldSize = db.target.nameFontSize
    db.target.nameFontSize = 33
    local block, chips = OwnBlock("Name", "nameFontSize")
    assert(chips.target and db.target.nameFontSize == 33, "the own block missed the local name size")
    db.target.nameFontSize = oldSize
    block, chips = OwnBlock("Cooldown text", "cooldownDecimalSeconds")
    assert(chips[exceptionUnit] and not chips.player and (chips.boss or not M.SupportsFrameScope("boss")),
        "the own block did not name the frames with custom values")
    CheckValues(0, 6)
    Click(block.same)
    CheckValues(0, 0)
    Buff("player").buffCooldownDecimalSeconds = 2
    -- One of Player's lanes keeps its own value, the others follow All frames: its chip says how many.
    block, chips = OwnBlock("Cooldown text", "cooldownDecimalSeconds")
    assert(chips.player and chips.player.part and chips.player.part:find("^1 of ") and Buff("player").buffCooldownDecimalSeconds == 2,
        "mixed lanes need a chip that counts the own ones")
    Buff("player").buffCooldownDecimalSeconds = 0
    block, chips = OwnBlock("Cooldown text", "cooldownDecimalSeconds")
    assert(not chips.player, "reverted aura change still shown")
    assert(M.Undo())
    CheckValues(0, 6)
    local each = core.RunEach
    core.RunEach = function(list, fn, changes, profile, ...)
        if profile == db and changes and changes[1] and changes[1].binding then
            changes.done = 1
            changes[1].binding.set(changes[1].default)
            return
        end
        return each(list, fn, changes, profile, ...)
    end
    assert(M.UnitEditorReset.Prompt(defaults, defaults.partByKey["Cooldown text"]))
    assert(accept() == false)
    core.RunEach = each
    CheckValues(0, 6)
    assert(db.general.frameDefaults.cooldownDecimalSeconds == 0)
    do
        assert(defaults:SelectPart("Status icons", true, nil, "basics"))
        local sample = defaults.sharedSample
        local role, ready = Access("Status icons", "roleIcon"), Access("Status icons", "readyCheckIcon")
        local one, two = sample.groupTiles[1]:Frame(), sample.groupTiles[2]:Frame()
        local party, raid = db.gf_party, db.gf_raid
        party.roleIconShowTank, party.roleIconShowHealer, party.roleIconShowDPS = false, false, false
        raid.roleIconShowTank, raid.roleIconShowHealer, raid.roleIconShowDPS = false, true, false
        role.set(false)
        ready.set(false)
        role.set(true)
        ready.set(true)
        sample:Refresh()
        assert(one.roleIcon and one.roleIcon:IsVisible() and one.roleIcon:GetTexture(), "missing shared role sample")
        assert(two.readyCheckIcon and two.readyCheckIcon:IsVisible() and two.readyCheckIcon:GetTexture(), "missing shared ready check")
        assert(party.roleIcon and raid.roleIcon and party.readyCheckIcon and raid.readyCheckIcon)
        assert(party.roleIconShowTank and party.roleIconShowHealer and party.roleIconShowDPS, "role switch enabled no roles")
        assert(not raid.roleIconShowTank and raid.roleIconShowHealer and not raid.roleIconShowDPS, "lost the role filter")
        Access("Status icons", "roleIconSize").set(23)
        Access("Status icons", "readyCheckSize").set(19)
        sample:Refresh()
        assert(one.roleIcon:GetWidth() == 23 and two.readyCheckIcon:GetWidth() == 19)
        assert(defaults:SelectPart("Health"))
        assert(not one.roleIcon:IsShown() and not two.readyCheckIcon:IsShown())
        assert(defaults:SelectPart("Status icons"))
        assert(one.roleIcon:IsVisible() and two.readyCheckIcon:IsVisible())
        role.set(false)
        sample:Refresh()
        assert(not one.roleIcon:IsShown() and two.readyCheckIcon:IsVisible())
        ready.set(false)
        sample:Refresh()
        assert(not two.readyCheckIcon:IsShown() and not raid.readyCheckIcon)
    end
    do
        assert(defaults:SelectPart("Name", true, nil, "basics"))
        local field
        for _, row in ipairs(defaults.partByKey.Name.settings) do if row.id == "nameFontSize" then field = row end end
        local localField = { savedKey = "player.nameFontSize", kind = "slider" }
        db.player.nameFontSize, db.target.nameFontSize = 14, 33
        Access("Name", "nameFontSize").write(19)
        defaults:RefreshSelection()
        local _, chips = OwnBlock("Name", "nameFontSize")
        assert(chips.target and not chips.player and defaults.inspectorMode == "all", "the shared size's own block does not name custom Target alone")
        local annotation = defaults.unitEditorWidgets[field.key]:GetParent().needsLine
        assert(not annotation or not annotation:IsShown(), "per-row recipient list still visible in Customize")
        -- Player shows the All frames size (it follows); Target keeps its own, whose All frames button leads to this row.
        assert(M.FrameDefaultsOwn.Side(localField, "player") == false, "default shown as own")
        localField.savedKey = "target.nameFontSize"
        local of = M.FrameDefaultsOwn.Of(localField, "target")
        assert(M.FrameDefaultsOwn.Side(localField, "target") == true and of.pushed.control == field.control, "local override not marked")
        assert(db.target.nameFontSize == 33 and db.player.nameFontSize == 19)
    end
    local visible = Access("Status icons", "showRaidMarker")
    db.player.showRaidMarker, db.gf_party.raidMarker = true, true
    visible.set(false)
    assert(db.player.showRaidMarker == false and db.gf_party.raidMarker == false)
    local power = Access("Power Text", "showPowerText")
    db.gf_party.showPowerText, db.gf_party.showPower = true, true
    power.set(false)
    -- Where the party frame kept its own power text (a client whose All frames value differed before the write), its chip brings
    -- the text and the bar it needs back to All frames.
    block, chips = OwnBlock("Power Text", "showPowerText")
    assert((chips.party ~= nil) == (db.gf_party.showPowerText ~= false), "the party frame's own power text and its chip disagree")
    if chips.party then Click(chips.party) end
    assert(db.gf_party.showPowerText == false and db.gf_party.showPower == false)
    local portrait = Access("Portrait", "portraitMode")
    db.target.portraitMode, db.gf_party.portraitMode = "RIGHT", "RIGHT"
    portrait.set(true)
    -- Show portrait keeps each frame's side: a frame showing its portrait on its own side does not differ in the switch.
    block, chips = OwnBlock("Portrait", "portraitMode")
    assert(not (chips.target or chips.party), "Show portrait names frames that show their portrait")
    assert(db.target.portraitMode == "RIGHT" and db.gf_party.portraitMode == "RIGHT")
    portrait.set(false)
    assert(db.target.portraitMode == "OFF" and db.gf_party.portraitMode == "OFF")
    portrait.set(true)
    assert(db.target.portraitMode == "RIGHT" and db.gf_party.portraitMode == "RIGHT")
    M.ShowPrompt = prompt
    -- All frames' steps fold as a frame's homes do: no Open all button, a Shift-click on a heading folds or opens every section.
    assert(defaults:SelectPart("Status icons", true, nil, "all") and defaults.homeKey == "Status icons")
    assert(not (defaults.disclosure and defaults.disclosure:IsShown()), "All frames kept the parts view's Open all button")
    local function ShiftClick()
        local heading
        for _, entry in ipairs(defaults.entries) do
            if entry.disclosure and not heading then heading = defaults.currentRows.disclosures[entry.heading] end
        end
        mw.env.IsShiftKeyDown = function() return true end
        World.FireScript(assert(heading, "the Status icons step has no section to fold"), "OnClick", "LeftButton")
        mw.env.IsShiftKeyDown = function() return false end
        mw:RunTimers()
    end
    -- Every section ends in one state, the other one after the next Shift-click.
    local function AllExpanded(want)
        local count = 0
        for _, entry in ipairs(defaults.entries) do
            if entry.disclosure then
                if want == nil then want = entry.expanded and true or false end
                assert((entry.expanded and true or false) == want, "Shift-click left " .. tostring(entry.heading) .. (want and " folded" or " open"))
                count = count + 1
            end
        end
        assert(count > 1, "the Status icons step lists " .. count .. " sections")
        return want
    end
    ShiftClick()
    local first = AllExpanded()
    ShiftClick()
    AllExpanded(not first)
    -- The Basics/Customize tabs are gone (AF-B1): the switch each part's Basics showed alone is shown in its step.
    for key, want in pairs({ ["HP Text"] = { "showHP", "Texts" }, ["Power Text"] = { "showPowerText", "Texts" },
        Name = { "showName", "Texts" }, Portrait = { "portraitMode", "Portrait" }, ["Cooldown text"] = { "showCooldownText", "Aura icons" } }) do
        local field
        for _, s in ipairs(defaults.partByKey[key].settings) do if s.id == want[1] then field = s end end
        assert(field and defaults:Reveal("all frames", key, field), key .. " lost its switch")
        local widget = defaults.unitEditorWidgets[field.key]
        assert(widget and widget:IsVisible() and defaults.homeKey == want[2], key .. "'s switch is not shown in the " .. want[2] .. " step")
    end
    if M.SupportsFrameScope("boss") then
        local boss = assert(M.EditorPilot.Open("boss"))
        boss.body:SetSize(1250, 540)
        boss.inspectorPanel:SetSize(380, 470)
        boss:Layout()
        assert(boss:SelectPart("Buffs"))
        local buffs = boss.partByKey.Buffs
        Buff("boss1").buffCooldownDecimalSeconds = 7
        Buff("boss2").buffCooldownDecimalSeconds = 6
        Buff("boss3").buffCooldownDecimalSeconds = 7
        -- A raw write is announced as real writers do (the own values read it through the write stamp).
        M.ApplyService.NoteWrite()
        -- The boss page's own row: its All frames button brings Boss 1 and the siblings that match it back, Boss 2 keeps its own.
        local setting
        for _, s in ipairs(buffs.settings) do
            if s.savedKey == "auras3.perUnit.boss1.layoutShared.buffCooldownDecimalSeconds" then setting = s end
        end
        assert(setting and boss:Reveal("boss", "Buffs", setting), "the boss cooldown decimals row cannot be shown")
        mw:RunTimers()
        local row = assert(boss.currentRows.widgets[setting.key], "the boss cooldown decimals row is not shown")
        assert(row.styleDefault and row.styleDefault:IsShown(), "the boss's own cooldown decimals show no All frames button")
        World.FireScript(row.styleDefault, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(Buff("boss1").buffCooldownDecimalSeconds == 0 and Buff("boss2").buffCooldownDecimalSeconds == 6
            and Buff("boss3").buffCooldownDecimalSeconds == 0, "joining a boss lane missed matching siblings or changed a custom one")
    end
end
-- Setup > Reset of the Player's Defensive Buffs: the container of a new profile, so an untouched one keeps its place at the portrait.
do
    local items = db.auras3.customContainers.perUnit.player.items
    local shipped = factory.auras3.customContainers.perUnit.player.items[4]
    local player = assert(M.EditorPilot.Open("player"))
    mw:RunTimers()
    local home, setting
    for _, candidate in ipairs(player.parts) do
        for _, s in ipairs(candidate.settings) do
            if s.control:find("custom4.setup.reset", 1, true) then home, setting = candidate, s end
        end
    end
    assert(setting and player:Reveal("player", home.key, setting), "the Defensive Buffs Reset button cannot be shown")
    local function PressReset(state)
        World.FireScript(assert(player.unitEditorWidgets[setting.key], "no Defensive Buffs Reset button"), "OnClick", "LeftButton")
        mw:RunTimers()
        local item = items[4]
        assert(item.portraitIcon == shipped.portraitIcon, state .. " Defensive Buffs lost their place at the portrait on Reset")
        assert(item.placed.x == shipped.placed.x and item.placed.y == shipped.placed.y,
            ("%s Defensive Buffs went to %s/%s on Reset, a new profile has them at %s/%s"):format(state, tostring(item.placed.x),
                tostring(item.placed.y), tostring(shipped.placed.x), tostring(shipped.placed.y)))
        assert(item.enabled == shipped.enabled and item.placed.size == shipped.placed.size, state .. " Defensive Buffs were not reset")
    end
    assert(shipped.portraitIcon == true and items[4].portraitIcon == true and items[4].placed.x == shipped.placed.x,
        "the test profile does not start with the shipped Defensive Buffs")
    PressReset("untouched")
    items[4].portraitIcon, items[4].enabled = false, false
    items[4].placed.x, items[4].placed.size = 12, 40
    M.ApplyService.NoteWrite()
    PressReset("changed")
end
print("PASS confirmed part reset, exact native writers, unchanged siblings, stale guards and one-step Undo/Redo: " .. client)
