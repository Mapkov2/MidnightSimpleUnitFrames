local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor)
local M, env = mw.M, mw.env
local dialog, clicks, messages = nil, 0, 0
local show = M.ShowPrompt
M.ShowPrompt = function(key, spec)
    dialog = show(key, spec)
    return dialog
end
env.print = function() messages = messages + 1 end
env.ReloadUI = function()
    assert(dialog:IsShown(), "reload ran after closing its dialog")
    clicks = clicks + 1
end
for _, open in ipairs({
    M.GlobalBarsParts.ShowRoundedReloadRequiredPopup,
    M.GlobalBarsParts.ShowDispelBorderReloadRequiredPopup,
    mw.world.core.Require("MSUF_ShowGroupFrameReloadRequiredPopup", "reload click smoke"),
}) do
    open()
    local accept = dialog._msufPromptButtons[1]
    assert(accept and dialog:IsShown())
    local before, warned = clicks, messages
    mw.world.widgets:EnterCombat()
    accept:Click()
    assert(clicks == before and messages > warned and dialog:IsShown(), "combat consumed the reload prompt")
    mw.world.widgets:LeaveCombat()
    accept:Click()
    assert(clicks == before + 1 and dialog:IsShown(), "native refusal must leave the click retryable")
    dialog:Hide()
end
print("Reload clicks retain their dialog through combat and a returning native call: " .. flavor)
