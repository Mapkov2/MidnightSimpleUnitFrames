local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- An empty client slash hash: no other addon owns "/rl", so the core registers it.
-- With the client's codec the resets below read the shipped factory profile.
local mw = MenuWorld.Open(root, flavor, { beforeCore = function(world)
    local env, Codec = world.env, assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.hash_SlashCmdList, env.C_EncodingUtil = {}, Codec.New()
    env.Enum = setmetatable({ CompressionMethod = Codec.CompressionMethod, CompressionLevel = Codec.CompressionLevel }, { __index = env.Enum })
end })
local M, env = mw.M, mw.env
local dialog, clicks, messages, said = nil, 0, 0, nil
local show = M.ShowPrompt
M.ShowPrompt = function(key, spec)
    dialog = show(key, spec)
    return dialog
end
env.print = function(text)
    messages, said = messages + 1, text
end
env.RELOAD = "Reload" -- the client's shared button string
env.ReloadUI = function()
    assert(dialog:IsShown(), "reload ran after closing its dialog")
    clicks = clicks + 1
end
for _, open in ipairs({
    M.GlobalBarsParts.ShowDispelBorderReloadRequiredPopup,
    mw.world.core.Require("MSUF_ShowGroupFrameReloadRequiredPopup", "reload click smoke"),
    function() mw.world.core.Require("MSUF_ShowReloadRecommendedPopup", "reload click smoke")("Test change") end,
    M.ShowLocaleReloadRequired,
}) do
    open()
    local accept, later = dialog._msufPromptButtons[1], dialog._msufPromptButtons[2]
    assert(accept and dialog:IsShown())
    assert(dialog._msufPromptText:GetText():sub(-11) == "Reload now?" and accept:GetText() == M.Tr("Reload")
        and later:GetText() == M.Tr("Not now"), "a reload prompt must ask \"Reload now?\" with Reload and Not now: "
        .. tostring(dialog._msufPromptText:GetText()))
    local before, warned = clicks, messages
    mw.world.widgets:EnterCombat()
    accept:Click()
    assert(clicks == before and messages > warned and dialog:IsShown(), "combat consumed the reload prompt")
    assert(said == "|cffffd700MSUF:|r Not available in combat.", "reload in combat said: " .. tostring(said))
    mw.world.widgets:LeaveCombat()
    accept:Click()
    assert(clicks == before + 1 and dialog:IsShown(), "native refusal must leave the click retryable")
    dialog:Hide()
    -- "Not now" and Escape close the prompt without a reload; the change stays saved.
    open()
    later:Click()
    assert(not dialog:IsShown() and clicks == before + 1, "Not now reloaded or kept the prompt")
    dialog.EnableKeyboard = function(self, enabled) self.fixtureKeyboard = enabled end
    open()
    assert(dialog.fixtureKeyboard == true, "Escape does not reach the reload prompt")
    dialog:GetScript("OnKeyDown")(dialog, "ESCAPE")
    assert(not dialog:IsShown() and clicks == before + 1, "Escape reloaded or kept the prompt")
end
-- Typed reloads refuse in combat the same way; the client would block the call.
local typed = 0
env.ReloadUI = function() typed = typed + 1 end
local slashReload = assert(env.SlashCmdList.MSUFRELOADUI, "/rl is not registered")
local dispatch = mw.world.core.SlashCommands.Dispatch
for _, run in ipairs({ slashReload, function() dispatch("reload") end }) do
    local warned = messages
    mw.world.widgets:EnterCombat()
    run()
    assert(typed == 0 and messages > warned and tostring(said):find("Not available in combat.", 1, true),
        "a typed reload ran in combat: " .. tostring(said))
    mw.world.widgets:LeaveCombat()
    run()
    assert(typed == 1, "a typed reload did not run out of combat")
    typed = 0
end
-- A reset or an undo that swaps the frame provider of a group leaves Blizzard's frames parked, like the provider
-- control itself: each asks for the reload once. One that keeps the providers asks nothing.
do
    local Group, db = M.GroupPage, env.MSUF_DB
    local reloads, accept = 0, nil
    local prompt = M.ShowPrompt
    M.ShowPrompt = function(key, spec)
        if not spec.reload then accept = spec.onAccept
        elseif key == "MSUF2_GROUPFRAMES_RELOAD_REQUIRED" then reloads = reloads + 1 end
    end
    local function Expect(what, count, run)
        reloads = 0
        run()
        assert(reloads == count, ("%s: %s asked for the reload %d times, not %d"):format(flavor, what, reloads, count))
    end
    local function Reset(scope)
        assert(M.GroupEditor.Open(scope)).mod.adapter.HeaderSecondaryAction(scope).click()
        accept()
    end
    local scopes = { "party", "raid" }
    for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do if entry.value == "mythicraid" then scopes[3] = "mythicraid" end end
    M.ResetPageToDefaults("gf_editor")
    for _, scope in ipairs(scopes) do
        local row = "gf_" .. scope
        local factory = Group.FrameProvider(scope)
        for _, provider in ipairs({ factory == "MSUF" and "AUTO" or "MSUF", "NONE" }) do
            Expect(scope .. " to " .. provider, 1, function() Group.SetFrameProvider(scope, provider) end)
            Expect("reset of " .. scope .. " from " .. provider, 1, function() Reset(scope) end)
            assert(Group.FrameProvider(scope) == factory)
            Expect("undo of the reset of " .. scope, 1, M.Undo)
            assert(Group.FrameProvider(scope) == provider)
            Expect("reset of all groups with " .. scope .. " on " .. provider, 1, function() M.ResetPageToDefaults("gf_editor") end)
            assert(Group.FrameProvider(scope) == factory)
        end
        Expect("reset of an untouched " .. scope, 0, function() Reset(scope) end)
        Expect("undo of an unrelated " .. scope .. " change", 0, function()
            Group.Set(scope, "width", db[row].width + 5)
            M.Undo()
        end)
    end
    Expect("reset of all untouched groups", 0, function() M.ResetPageToDefaults("gf_editor") end)
    -- A Retail profile can carry Mythic Raid frames into a client without that group: no frame of its own changes.
    if not scopes[3] then
        local function Imported() db.gf_mythicraid.enabled = true M.SyncExternalHistoryState() end
        Imported()
        assert(Group.FrameProvider("mythicraid") == "MSUF")
        Expect("reset of all groups with a foreign Mythic Raid", 0, function() M.ResetPageToDefaults("gf_editor") end)
        assert(db.gf_mythicraid.enabled ~= true, "the reset kept the foreign Mythic Raid row")
        Expect("undo of that reset", 0, M.Undo)
        M.ResetPageToDefaults("gf_editor")
    end
    -- Undo also runs from Edit Mode while the menu is closed.
    Group.SetFrameProvider("party", "NONE")
    M.HideSlashMenuAndMinibar(mw.win)
    mw:RunTimers()
    Expect("undo with the menu closed", 1, M.Undo)
    Expect("the next menu show", 0, function() M.Open("home") mw:RunTimers() end)
    M.ShowPrompt = prompt
end
-- The Gamepad UI must move A and B to the question, then back to the menu.
if flavor == "Forever" then
    local pad, input = assert(mw.core.PadNavigation)
    env.YES, env.NO, env.DONE, env.CANCEL = "Yes", "No", "Done", "Cancel"
    local popups = assert(loadfile(root .. "/tools/tests/static_popup_stub.lua"))().Install(env)
    assert(M.Open("profiles"))
    mw:RunTimers()
    local reset
    for _, widget in ipairs(M.cache.profiles.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:find("profile.reset.current", 1, true) then reset = widget end
    end
    assert(reset, "no profile reset button"):EnableMouse(true)
    local gamepad, asks, resets = true, 0, 0
    env.InputUtil = { IsGamepadUIEnabled = function() return gamepad end }
    local methods, create = mw.world.widgets.Methods, env.CreateFrame
    methods.EnableGamePadButton = function(self, active) if active then input = self end end
    methods.EnableGamePadStick = function() end
    -- Supply native visibility events and the widgets' mouse and layout defaults.
    env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "Frame" then MenuWorld.FireVisibilityScripts(frame) end
        if kind == "Button" then frame:EnableMouse(true) end
        if kind == "EditBox" then
            function frame:GetRect() return self.left, select(5, self:GetPoint()), self.width, self.height end
        end
        return frame
    end
    env.GameTooltip = false -- the widget fixture has no tooltip owner methods
    M.ResumeForeverPadNavigation()
    assert(pad.SelectControl(reset) and pad.IsCapturing())
    local function Press(button) input:GetScript("OnGamePadButtonDown")(input, button) end
    local confirm = M.ShowPageResetConfirm
    M.ShowPageResetConfirm = function(key) asks = asks + 1 return confirm(key) end
    M.ResetPageToDefaults = function(key) assert(key == "profiles") resets = resets + 1 end
    Press("PAD1")
    assert(asks == 1 and resets == 0, "profile reset bypassed confirmation")
    Press("PAD1")
    assert(asks == 1 and resets == 1 and popups.created == 0,
        ("pad reset asked %d, answered %d, Blizzard dialogs %d"):format(asks, resets, popups.created))
    assert(not dialog:IsShown() and pad.GetSelection() == reset, "accept did not restore menu focus")
    Press("PAD1")
    Press("PAD2")
    assert(not dialog:IsShown() and mw.win:IsShown() and resets == 1, "Back answered or closed the menu")
    local request = { generic = true, text = "Reset?", onAccept = function() resets = resets + 1 end }
    M.ConfirmEditorReset("provider", request)
    assert(popups.created == 0 and dialog:IsShown(), "provider bypassed gamepad confirmation")
    assert(dialog._msufPromptButtons[1]:GetText() == env.YES and dialog._msufPromptButtons[2]:GetText() == env.NO)
    M.CancelEditorReset()
    request.onAccept()
    assert(not dialog:IsShown() and resets == 1, "dismissed provider question still applied")

    local answer, cancelled
    local spec = { text = "Spell", accept = "Add", cancel = "Cancel", input = { maxLetters = 255 },
        onAccept = function(value) answer = value end, onCancel = function() cancelled = true end }
    M.ShowPrompt("spell", spec)
    local edit = assert(pad.GetSelection())
    assert(edit:IsObjectType("EditBox") and edit.maxLetters == 255 and edit:GetText() == "", "no pad input")
    local secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
    env.issecretvalue = secrets.IsSecret
    local stop = secrets.Watch(mw.world.root .. "/MidnightSimpleUnitFrames/Shell/UI/MSUF_Widgets.lua", { strict = true })
    edit.GetText = function() return secrets.New("string") end
    MenuWorld.FireScript(edit, "OnTextChanged")
    MenuWorld.FireScript(edit, "OnEnterPressed")
    edit.GetText = nil
    assert(#stop() == 0 and not answer and dialog:IsShown(), "restricted edit text reached the answer")
    Press("PAD1")
    assert(pad.Keyboard.target == edit, "A did not start typing")
    edit:SetText("   ")
    MenuWorld.FireScript(edit, "OnTextChanged")
    assert(not dialog._msufPromptButtons[1]:IsEnabled(), "blank input enabled Add")
    edit:SetText("12345")
    MenuWorld.FireScript(edit, "OnTextChanged")
    Press("PADFORWARD")
    assert(answer == "12345" and not dialog:IsShown() and not pad.Keyboard.target, "keyboard lost the answer")
    spec.accept, spec.cancel = nil, nil
    M.ShowPrompt("spell", spec)
    assert(edit:GetText() == "" and not dialog._msufPromptButtons[1]:IsEnabled(), "reused input kept text")
    assert(dialog._msufPromptButtons[1]:GetText() == env.DONE and dialog._msufPromptButtons[2]:GetText() == env.CANCEL,
        "input lost the generic button labels")
    Press("PAD2")
    assert(cancelled and not dialog:IsShown() and mw.win:IsShown() and popups.created == 0, "Back lost Cancel")
    local question = mw.core.UI.ShowPrompt("choice", { text = "Choose", hideOnEscape = false,
        accept = "Okay", cancel = "Undo", onCancel = function() error("Back chose Undo") end })
    Press("PAD2")
    assert(question:IsShown() and pad.IsSelectionIn(question), "Back dismissed a required choice")
    Press("PAD1")
    assert(not question:IsShown() and pad.GetSelection() == reset, "Core prompt lost the pad")
    gamepad = false
    local native = M.ShowPrompt("spell", spec)
    assert(native.which == "GENERIC_INPUT_BOX" and native:GetEditBox().maxLetters == 255)
    gamepad = true
    local owned = M.ShowPrompt("spell", spec)
    assert(owned:IsShown() and not native:IsShown(), "switching to gamepad duplicated a question")
    gamepad = false
    local again = M.ShowPrompt("spell", spec)
    assert(not owned:IsShown() and again:IsShown(), "switching to mouse left the pad prompt open")
    print("PASS Forever gamepad confirmation, cancellation and text input")
end

print("Reload clicks retain their dialog through combat and a returning native call: " .. flavor)
