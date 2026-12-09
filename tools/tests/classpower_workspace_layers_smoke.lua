-- The class power workspace's Model writes without UI (no popup, no status line); the editor's Tools file asks before a Reset
-- and shows why a Copy did nothing.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { page = "home", beforeCore = function(world)
    for _, name in ipairs({ "AbbreviateNumbers", "AbbreviateLargeNumbers", "BreakUpLargeNumbers" }) do
        world.env[name] = function(value) return tostring(value) end
    end
end })
local M, env = mw.M, mw.env
local Workspace = M.ClassPowerWorkspace
-- The apply boundary is not under test here; native-frame application has its own fixtures.
local function Applied() return true end
M.ApplyService.RequestUnit, M.ApplyService.RequestClassPower, M.ApplyService.RequestGeneral = Applied, Applied, Applied
if mw.core.ApplyService then
    mw.core.ApplyService.RequestUnitDomains, mw.core.ApplyService.RequestClassPowerDomains = Applied, Applied
    mw.core.ApplyService.RequestGeneralDomains = Applied
end
local function Check(ok, message) assert(ok, flavor .. ": " .. message) end
local function Player() return env.MSUF_DB.player end
local F = mw.core.ProfileFields
local defaults = F.CopySnapshot(env.MSUF_DB)
mw.core.MSUF_CreateFactoryDefaultProfile = function() return F.CopySnapshot(defaults) end

-- Opening the editor starts the history session the Undo below reads.
local ui = assert(M.EditorPilot.Open("player", "Power"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
mw:RunTimers()

-- The Model never reaches a popup or the status line.
local prompt, feedback = M.ShowPrompt, M.ShowStatusFeedback
local function NoUI() error("the Model reached the UI") end
M.ShowPrompt, M.ShowStatusFeedback = NoUI, NoUI
Check(Workspace.ResetResource == nil, "the Model still exports a Reset that asks")
local copied, reason = Workspace.CopyResource("power", "class", {})
Check(copied == false and reason == "No copy categories selected.", "an empty category set gave no reason")
copied, reason = Workspace.CopyResource("power", "mana", { appearance = true })
Check(copied == false and reason == "No compatible settings to copy.", "a copy without a shared field gave no reason")
copied, reason = Workspace.CopyResource("power", "power", { size = true })
Check(copied == false and reason == nil, "a copy onto itself gave a reason")
local SEED = (defaults.player.detachedPowerBarWidth or 250) + 7
M.RunWithHistory("Seed width", "test:seed-width", function() Player().detachedPowerBarWidth = SEED end)
Workspace.ResetToDefaults("power")
Check(Player().detachedPowerBarWidth == defaults.player.detachedPowerBarWidth, "ResetToDefaults left the saved width")
M.ShowPrompt, M.ShowStatusFeedback = prompt, feedback
local undone = M.Undo()
Check(undone and Player().detachedPowerBarWidth == SEED,
    "ResetToDefaults is not one undo step: undo " .. tostring(undone) .. ", width " .. tostring(Player().detachedPowerBarWidth))

-- The editor asks first: same prompt key, text and buttons, and the Reset runs only on accept.
local function Action(prefix)
    for _, button in ipairs(ui.actionButtons) do
        if button:IsShown() and button.action.label:find(prefix, 1, true) == 1 then return button end
    end
    error("the Power part has no action " .. prefix)
end
local prompts, shown = {}, {}
M.ShowPrompt = function(key, spec) prompts[#prompts + 1] = { key = key, spec = spec } end
M.ShowStatusFeedback = function(...) shown[#shown + 1] = { ... } end
Action("Reset detached power bar"):Click("LeftButton")
Check(#prompts == 1 and prompts[1].key == "MSUF2_RESOURCE_BAR_RESET", "the Reset button did not ask first")
local spec = prompts[1].spec
Check(spec.text == M.Format("Reset %s to defaults?", M.Tr("Player Power")) and spec.accept == M.Tr("Reset")
    and spec.cancel == env.CANCEL, "the Reset prompt changed its text or buttons")
Check(Player().detachedPowerBarWidth == SEED, "the Reset ran before the answer")
mw.world:EnterCombat()
spec.onAccept()
Check(Player().detachedPowerBarWidth == SEED, "accept reset a bar in combat")
mw.world:LeaveCombat()
spec.onAccept()
Check(Player().detachedPowerBarWidth == defaults.player.detachedPowerBarWidth, "accept did not reset the bar")

-- The Copy to popup shows the Model's reason at the old level and duration.
shown = {}
Action("Copy detached power bar to"):Click("LeftButton")
local state = assert(ui.classPowerCopy, "the Copy to popup did not open")
local run = assert(state.popup.GetPopup()._runBtn, "the Copy to popup has no run button")
for key in pairs(state.scopes) do state.scopes[key] = false end
run:Click("LeftButton")
Check(#shown == 1 and shown[1][1] == "No copy categories selected." and shown[1][2] == "warning" and shown[1][3] == 2,
    "an empty category set was not shown as before")
state.target, state.scopes.appearance = "mana", true
run:Click("LeftButton")
Check(#shown == 2 and shown[2][1] == "No compatible settings to copy." and shown[2][2] == "warning" and shown[2][3] == 2,
    "a copy without a shared field was not shown as before")
Check(state.popup.GetPopup():IsShown(), "a copy that did nothing closed the popup")
M.ShowPrompt, M.ShowStatusFeedback = prompt, feedback
print("classpower_workspace_layers_smoke: passed " .. flavor)
