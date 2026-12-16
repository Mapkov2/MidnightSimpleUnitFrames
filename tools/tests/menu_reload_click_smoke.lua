local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- An empty client slash hash: no other addon owns "/rl", so the core registers it.
local mw = MenuWorld.Open(root, flavor, { beforeCore = function(world) world.env.hash_SlashCmdList = {} end })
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
    M.GlobalBarsParts.ShowRoundedReloadRequiredPopup,
    M.GlobalBarsParts.ShowDispelBorderReloadRequiredPopup,
    mw.world.core.Require("MSUF_ShowGroupFrameReloadRequiredPopup", "reload click smoke"),
    function() mw.world.core.Require("MSUF_ShowReloadRecommendedPopup", "reload click smoke")("Test change") end,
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
print("Reload clicks retain their dialog through combat and a returning native call: " .. flavor)
