-- MSUF key bindings live in the menu: Bindings.xml hides every command from the game's key binding page, whose rows
-- an addon label makes slow, and Miscellaneous > Key bindings sets, replaces and clears each of them.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

-- The client's binding set: one command per key. Forever returns gamepad keys only for key mode 1.
local bound, saves, meta = { F4 = "MSUF_TOGGLE_OPTIONS", G = "TOGGLEGUILDTAB" }, 0, ""
local forever = flavor == "Forever"
local function InstallBindings(env)
    env.GetBindingKey = function(command, mode)
        local keys = {}
        for key, owner in pairs(bound) do
            local pad = key:find("^PAD") ~= nil
            if owner == command and (not forever or pad == (mode == 1)) then keys[#keys + 1] = key end
        end
        table.sort(keys)
        return unpack(keys)
    end
    env.GetBindingAction = function(key) return bound[key] or "" end
    env.SetBinding = function(key, command) bound[key] = command return true end
    env.SaveBindings = function() saves = saves + 1 end
    env.GetCurrentBindingSet = function() return 1 end
    env.BINDING_NAME_TOGGLEGUILDTAB = "Guild window"
    env.GetBindingText = function(key) return "<" .. key .. ">" end
    env.GetConvertedKeyOrButton = function(key) return (key:gsub("^Button", "BUTTON"):gsub("^MiddleButton$", "BUTTON3")) end
    env.IsKeyPressIgnoredForBinding = function(key) return key == "LSHIFT" or key == "UNKNOWN" end
    env.CreateKeyChordStringUsingMetaKeyState = function(key) return meta .. key end
end
local menu = MenuWorld.Open(root, flavor, { page = "opt_misc", beforeOptions = function(world)
    InstallBindings(world.env)
    -- Another addon (the Suite) adds its own section.
    if world.core.AddKeyBindings then
        world.core.AddKeyBindings("test_keys", "Test addon keys", { "TESTADDON_OPEN" })
        world.env.BINDING_NAME_TESTADDON_OPEN = "Open the test addon"
    end
end })
local M, env, Fire = menu.M, menu.env, MenuWorld.FireScript
local commands = menu.core.KeyBindingGroups and menu.core.KeyBindingGroups[1].commands

-- Every command of Bindings.xml is hidden from the game's page and listed for the menu, and the other way round.
local file = assert(io.open(root .. "/MidnightSimpleUnitFrames/Bindings.xml", "rb"))
local xml = file:read("*a")
file:close()
local tags, known = 0, {}
for tag in xml:gmatch("<Binding%s[^>]*>") do
    local command = tag:match('name="([^"]*)"')
    tags, known[command] = tags + 1, true
    assert(tag:find('hidden="true"', 1, true), command .. " still shows on the game's key binding page")
end
for _, command in ipairs(commands) do assert(known[command], command .. " is not in Bindings.xml") end
assert(tags == #commands and tags > 0, "the menu lists " .. #commands .. " of " .. tags .. " commands")

local section = assert(M.cache.opt_misc.sections.misc_key_bindings, "Miscellaneous has no Key bindings section")
M.Widgets.EnsureSectionContent(section)
menu.world.widgets:RunTimers()
local rows = {}
for _, widget in ipairs(M.cache.opt_misc.searchWidgets) do
    local record = widget._msuf2RuntimeControlRecord
    local id = record and record.controlId:match("^menu2%.opt%.misc%.global%.key%.binding%.(.+)$")
    if id then rows[#rows + 1], rows[id] = widget, widget end
end
assert(#rows == #commands, "the section shows " .. #rows .. " key buttons for " .. #commands .. " commands")
for _, widget in ipairs(rows) do
    local label = widget._msuf2RuntimeControlRecord.label
    assert(label ~= "Not bound" and not label:find("[<_]"), "the search names a row " .. label)
end

-- A narrower window keeps the built page: the button follows the right edge of the section, the command name ends at the
-- button, and two long keys end at the button's own edge.
for id, button in pairs(rows) do
    if type(id) == "string" then
        local parent, name = button:GetParent(), nil
        assert(button:GetNumPoints() == 1 and button:GetPointByName("TOPRIGHT") == "TOPRIGHT"
            and select(2, button:GetPoint()) == parent and select(3, button:GetPoint()) == "TOPRIGHT",
            id .. ": the button stays where the first window width put it")
        for _, region in ipairs({ parent:GetRegions() }) do
            if region.GetText and region:GetText() == button._msuf2RuntimeControlRecord.label then name = region end
        end
        local _, edge, side, x = assert(name, id .. " has no name"):GetPointByName("TOPRIGHT")
        assert(edge == parent and side == "TOPRIGHT" and x < select(4, button:GetPoint()) - button:GetWidth(),
            id .. ": the command name runs under the button")
        local key = button._msuf2Label
        assert(select(2, key:GetPointByName("LEFT")) == button and select(2, key:GetPointByName("RIGHT")) == button
            and key.wordWrap == false, id .. ": a long key leaves the button")
    end
end

local options, edit, variant = rows["toggle.options"], rows["toggle.editmode"], rows["variant.1"]
assert(options and edit and variant, "a key button is missing")
local function Text(button) return button:GetText() end
-- Setting one of these scripts turns its input on in the client: an idle row would keep the player's keys and the wheel.
local function CheckIdle(button, reason)
    for _, script in ipairs({ "OnKeyDown", "OnGamePadButtonDown", "OnMouseWheel" }) do
        assert(not button:GetScript(script), reason .. ": an idle button takes " .. script)
    end
    assert(button.propagateKeyboardInput == false, reason .. ": a captured key also reaches the game")
end
for _, widget in ipairs(rows) do CheckIdle(widget, "built") end
local function Capture(button, key, script)
    button:Click("LeftButton")
    assert(button.gamePadButtonEnabled == true, "the gamepad is not captured while a key is awaited")
    Fire(button, script or "OnKeyDown", key)
end
assert(Text(options) == "<F4>", "a key saved before the move is not shown: " .. tostring(Text(options)))
assert(Text(edit) == "Not bound", "an unbound command says " .. tostring(Text(edit)))

-- A new key replaces the old one; a modifier alone waits; Escape changes nothing.
meta = "SHIFT-"
options:Click("LeftButton")
Fire(options, "OnKeyDown", "LSHIFT")
assert(options.gamePadButtonEnabled == true and bound.F4, "a modifier alone ended the capture")
Fire(options, "OnKeyDown", "K")
assert(bound["SHIFT-K"] == "MSUF_TOGGLE_OPTIONS" and not bound.F4 and saves == 1, "the new key did not replace the old one")
assert(Text(options) == "<SHIFT-K>" and options.gamePadButtonEnabled == false, "the button still listens or shows " .. Text(options))
meta = ""
Capture(options, "ESCAPE")
assert(bound["SHIFT-K"] and saves == 1 and options.gamePadButtonEnabled == false, "Escape changed the key")
-- One button listens at a time: starting or clearing another one ends the first, which shows its keys again.
for _, mouseButton in ipairs({ "LeftButton", "RightButton" }) do
    options:Click("LeftButton")
    edit:Click(mouseButton)
    assert(options.gamePadButtonEnabled == false, "two buttons listen at once after a click with " .. mouseButton)
    assert(Text(options) == "<SHIFT-K>", "the first button still says " .. Text(options))
    if mouseButton == "LeftButton" then Fire(edit, "OnKeyDown", "ESCAPE") end
end
-- Start leaves the capture like Escape: a player without a keyboard has no other way out.
Capture(options, "PADFORWARD", "OnGamePadButtonDown")
assert(not bound.PADFORWARD and options.gamePadButtonEnabled == false, "Start was bound instead of ending the capture")
-- Forever's menu navigation takes every gamepad button, so it lets go while a key is awaited (PadNavigation.lua). The
-- unit menu keys stay off all the same (PadUnitMenu.lua): they would open their menu instead of being bound anew.
local pad = menu.core.PadNavigation
assert((pad ~= nil) == forever, "the gamepad navigation belongs to Forever")
if pad then
    local function Listeners()
        local count = 0
        for _, frame in ipairs(menu.world.widgets.frames) do if frame.gamePadButtonEnabled then count = count + 1 end end
        return count
    end
    local window = env.CreateFrame("Frame")
    window:Show()
    env.InputUtil = { IsGamepadUIEnabled = function() return true end }
    pad.Activate(window)
    assert(pad.IsCapturing() and Listeners() == 1, "the fixture has no gamepad navigation")
    edit:Click("LeftButton")
    assert(edit.gamePadButtonEnabled and Listeners() == 1, "the navigation keeps the button that should be bound")
    assert(pad.IsCapturing(), "the unit menu keys are live while a key is awaited")
    Fire(edit, "OnGamePadButtonDown", "PAD1")
    assert(bound.PAD1 == "MSUF_TOGGLE_EDITMODE", "the gamepad button was not bound")
    assert(not edit.gamePadButtonEnabled and Listeners() == 1, "the navigation did not take the gamepad back")
    edit:Click("LeftButton")
    Fire(edit, "OnHide")
    assert(not edit.gamePadButtonEnabled and Listeners() == 1, "a hidden button leaves the gamepad without navigation")
    pad.Release(window)
    assert(not pad.IsCapturing() and Listeners() == 0, "the closed window keeps the gamepad")
    bound.PAD1, saves = nil, 1
    M.Refresh(M.cache.opt_misc)
end
CheckIdle(options, "after a capture")
-- Delete alone clears; with a modifier it is a key like any other.
meta = "CTRL-"
Capture(options, "DELETE")
assert(bound["CTRL-DELETE"] == "MSUF_TOGGLE_OPTIONS", "CTRL-Delete cleared the row")
meta = "SHIFT-"
Capture(options, "K")
meta, saves = "", 1

-- A key of another action asks first, and only the confirmation takes it.
local prompt
M.ShowPrompt = function(_, spec) prompt = spec end
Capture(edit, "G")
assert(prompt and bound.G == "TOGGLEGUILDTAB" and saves == 1, "a used key was taken without asking")
assert(prompt.text == "<G> is currently bound to Guild window. Replace that binding?", "the question reads " .. prompt.text)
prompt.onAccept()
assert(bound.G == "MSUF_TOGGLE_EDITMODE" and saves == 2 and Text(edit) == "<G>", "the confirmed key was not set")
-- Taken from another MSUF command, it leaves that row as well.
Capture(variant, "G")
prompt.onAccept()
assert(bound.G == "MSUF_VARIANT_1" and Text(variant) == "<G>" and Text(edit) == "Not bound", "the old row still shows " .. Text(edit))

-- Mouse buttons and the wheel work; a gamepad button joins the keyboard key and is replaced only by another one.
Capture(edit, "Button4", "OnMouseDown")
assert(bound.BUTTON4 == "MSUF_TOGGLE_EDITMODE", "a mouse button was not taken")
Capture(edit, 1, "OnMouseWheel")
assert(bound.MOUSEWHEELUP == "MSUF_TOGGLE_EDITMODE" and not bound.BUTTON4, "the wheel was not taken")
Capture(variant, "PADRSTICK", "OnGamePadButtonDown")
Capture(variant, "NUMPAD1")
assert(bound.PADRSTICK == "MSUF_VARIANT_1" and bound.NUMPAD1 == "MSUF_VARIANT_1" and not bound.G, "keyboard and gamepad replaced each other")
assert(Text(variant) == "<NUMPAD1>, <PADRSTICK>", "the row shows " .. Text(variant))

-- Right-click clears every key; combat changes nothing.
variant:Click("RightButton")
assert(not bound.PADRSTICK and not bound.NUMPAD1 and Text(variant) == "Not bound", "right-click did not clear the row")
-- A section of another addon takes keys as well, and the search finds its row before the section was ever open.
local api, ready, record = M.Search._CoreAPI, false, nil
api.GetSearchRecords()
assert(api.WhenIndexReady(function() ready = true end), "the search index was refused")
for _ = 1, 3000 do
    if ready then break end
    menu:RunTimers(1000)
end
for _, rec in ipairs(api.GetSearchRecords()) do if rec.label == "Open the test addon" then record = rec end end
assert(record and record.key == "opt_misc" and record.sectionId == "test_keys", "the search does not know the other addon's row")
M.Widgets.EnsureSectionContent(assert(M.cache.opt_misc.sections.test_keys, "the other addon has no section"))
local added = assert(env.MSUF_SetManagedBinding or menu.core.PublicGlobals.MSUF_SetManagedBinding)
assert(added("TESTADDON_OPEN", "F8") and bound.F8 == "TESTADDON_OPEN", "the other addon's key was refused")
bound.F8 = nil
env.InCombatLockdown = function() return true end
local before = saves
Fire(options, "OnClick", "RightButton")
assert(bound["SHIFT-K"] == "MSUF_TOGGLE_OPTIONS" and saves == before, "a key was cleared in combat")
print("PASS key bindings page: " .. tags .. " hidden commands, set, ask, replace, clear, gamepad (" .. flavor .. ")")
