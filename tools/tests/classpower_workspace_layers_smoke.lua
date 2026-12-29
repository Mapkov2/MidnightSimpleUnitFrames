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
local SEEDS = { detachedPowerBarWidth = SEED, powerBarBorderEnabled = true, powerBarBorderThickness = 4,
    detachedPowerBarOriginX = 400, detachedPowerBarOriginY = 300, showPowerText = false, powerTextMode = "MAX" }
M.RunWithHistory("Seed width", "test:seed-width", function()
    local player = Player()
    player.detachedPowerBarWidth, player.detachedPowerBarOriginX, player.detachedPowerBarOriginY = SEED, 400, 300
    player.showPowerText, player.powerTextMode = false, "MAX"
    env.MSUF_DB.bars.detachedPowerBarWidthMode = "cooldown"
    M.ClassPowerPageParts.SetPlayerPowerOutline(4, Applied)
end)
for key, seed in pairs(SEEDS) do Check(Player()[key] == seed and defaults.player[key] ~= seed, "the test did not seed " .. key) end
Check(env.MSUF_DB.bars.detachedPowerBarWidthMode == "cooldown", "the test did not seed the shared width mode")
local widthApply, widthApplyCount = M.ClassPowerPageParts.ApplyDetachedPowerWidthMode, 0
M.ClassPowerPageParts.ApplyDetachedPowerWidthMode = function(...) widthApplyCount = widthApplyCount + 1 return widthApply(...) end
Workspace.ResetToDefaults("power")
for key in pairs(SEEDS) do
    Check(Player()[key] == defaults.player[key], "ResetToDefaults left " .. key .. " at " .. tostring(Player()[key]))
end
Check(env.MSUF_DB.bars.detachedPowerBarWidthMode == defaults.bars.detachedPowerBarWidthMode,
    "ResetToDefaults left the shared width mode changed")
Check(widthApplyCount == 1, "reset did not apply the shared width mode to detached unit bars")
M.ClassPowerPageParts.ApplyDetachedPowerWidthMode = widthApply
M.ShowPrompt, M.ShowStatusFeedback = prompt, feedback
local undone = M.Undo()
for key, seed in pairs(SEEDS) do
    Check(undone and Player()[key] == seed,
        "ResetToDefaults is not one undo step: undo " .. tostring(undone) .. ", " .. key .. " " .. tostring(Player()[key]))
end
Check(undone and env.MSUF_DB.bars.detachedPowerBarWidthMode == "cooldown", "undo did not restore the shared width mode")

-- The editor asks first: same prompt key, text and buttons, and the Reset runs only on accept.
local function Action(prefix)
    -- A unit frame's home shows its parts' actions in one strip at its top.
    if ui.homes then
        ui.inspectorPanel:SetVerticalScroll(0)
        M.EditorShellPanels.Inspector.PaintRows(ui)
    end
    for _, button in ipairs(ui.homes and ui.homeActionButtons or ui.actionButtons) do
        if (ui.homes and button:IsVisible() or button:IsShown()) and button.action.label:find(prefix, 1, true) == 1 then return button end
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
-- An answer closes the question, so the next one comes from a new question. It belongs to the profile that was active then.
do
    local own, ownDB, other = env.MSUF_ActiveProfile, env.MSUF_DB, F.CopySnapshot(env.MSUF_DB)
    Action("Reset detached power bar"):Click("LeftButton")
    -- This world cannot apply a whole profile: bind the other one the way a switch leaves it.
    env.MSUF_GlobalDB.profiles.Other, env.MSUF_ActiveProfile, env.MSUF_DB = other, "Other", other
    prompts[2].spec.onAccept()
    Check(M.EnsureDB() == other and Player().detachedPowerBarWidth == SEED, "accept reset a profile the question was not about")
    env.MSUF_GlobalDB.profiles.Other, env.MSUF_ActiveProfile, env.MSUF_DB = nil, own, ownDB
    Check(M.EnsureDB() == ownDB and Player().detachedPowerBarWidth == SEED, "the asked profile lost its width")
end
Action("Reset detached power bar"):Click("LeftButton")
mw:RunTimers() -- the page's own work after the click must not take the question back
prompts[3].spec.onAccept()
Check(Player().detachedPowerBarWidth == defaults.player.detachedPowerBarWidth, "accept did not reset the bar")

-- The Copy to popup shows the Model's reason at the old level and duration.
shown = {}
local menuScale = M.frame:GetScale()
M.frame:SetScale(0.8)
Action("Copy detached power bar to"):Click("LeftButton")
local state = assert(ui.classPowerCopy, "the Copy to popup did not open")
local run = assert(state.popup.GetPopup()._runBtn, "the Copy to popup has no run button")
-- It opens at the menu's scale and hides what lies under it, as the Copy window does.
do
    local popup = state.popup.GetPopup()
    Check(math.abs(popup:GetEffectiveScale() - M.frame:GetEffectiveScale()) < 0.001, string.format(
        "the Copy to popup's scale is %.3f, the menu's %.3f", popup:GetEffectiveScale(), M.frame:GetEffectiveScale()))
    local fill = popup._msuf2SolidFill
    local alpha = fill and fill:IsShown() and fill.colorTexture and fill.colorTexture[4]
    Check(alpha == 1, "the Copy to popup is see-through: its solid fill is " .. tostring(alpha))
end
M.frame:SetScale(menuScale)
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
state.popup.Hide()
-- The real hand-off from the last open part to the chosen resource. Seed
-- the module registry as at world entry before taking a complete snapshot.
if mw.core.SwingTimer then mw.core.MSUF_ApplyModules() end
local db, bars = M.EnsureDB(), M.EnsureDB().bars
local function Transfer(kind, other, reverse, indices, verify)
    local before = F.CopySnapshot(db)
    M.SyncExternalHistoryState()
    local steps = M.GetHistoryState().undoCount
    local actions = Workspace.EditorActions(ui, { key = kind }, {})
    for _, action in ipairs(actions) do
        if action.label:find("^Copy") then action.click(ui.headerAction) end
    end
    local popup = state.popup.GetPopup()
    Check(popup:IsShown(), "missing resource copy window")
    if reverse then popup.from:Click("LeftButton") end
    popup._targetBtns[other]:Click("LeftButton")
    popup.checkNone:Click("LeftButton")
    Check(not state.popup.ready, "no resource category selected")
    for _, index in ipairs(indices) do
        local check = popup._checks[index]
        Check(check:IsEnabled(), "compatible resource category disabled")
        check:SetChecked(true)
        MW.FireScript(check, "OnClick", "LeftButton")
    end
    popup.run:Click("LeftButton")
    Check(not popup:IsShown() and verify(), kind .. " did not transfer to/from " .. other)
    Check(M.GetHistoryState().undoCount == steps + 1 and M.Undo() and F.Equal(before, (F.CopySnapshot(db))), "resource undo")
    Check(M.Redo() and verify() and M.Undo() and F.Equal(before, (F.CopySnapshot(db))), "resource redo")
end
db.player.width, db.player.powerSmoothFill, db.player.powerChunkedFill = 275, false, true
bars.classPowerSmoothFill, bars.classPowerOutline, bars.classPowerFontSize = true, 0, 23
bars.detachedPowerBarOutline, db.player.powerBarBorderEnabled, db.player.powerBarBorderThickness = 4, true, 4
bars.playerHPBarOutline, bars.playerHPBarWidthMode, bars.playerHPBarWidth = 7, "player", 321
bars.playerHPBarTextSize, bars.altManaTextSize, bars.altManaWidthMode, bars.altManaWidth = 39, nil, "player", 321
Transfer("Power", "class", true, { 2, 3, 4 }, function()
    return bars.detachedPowerBarOutline == 0 and not db.player.powerBarBorderEnabled
        and db.player.powerSmoothFill and not db.player.powerChunkedFill
        and M.ClassPowerPageParts.Page.DetachedTextFontSize() == 23
end)
Transfer("Extra health bar", "class", false, { 1, 2 }, function()
    return bars.classPowerWidth == 275 and bars.classPowerOutline == 4 and bars.playerHPBarWidth == 321
end)
Transfer("Extra health bar", "mana", true, { 1, 3 }, function()
    return bars.playerHPBarWidth == 271 and bars.playerHPBarTextSize == 12 and bars.altManaWidth == 321
end)
-- The editor exposes the effective custom width even when the profile stores the zero sentinel.
db.player.width = 275
bars.showClassPower, bars.showAltMana, bars.playerHPBarEnabled = true, true, true
local function CheckWidth(part, key, expected, minimum, maximum)
    local mode = key .. "Mode"
    bars[mode], bars[key] = "custom", 0
    for _, setting in ipairs(ui.partByKey[part].settings) do
        if setting.savedKey == "bars." .. key then
            local access = assert(M.EditorSpecs.RowAccess(setting, "player"), key)
            Check(access.get() == expected and bars[key] == 0, key .. " did not show inherited width")
            bars[key] = minimum - 1
            Check(access.get() == expected, key .. " kept an invalid width")
            bars[key] = nil
            Check(access.get() == expected and bars[key] == nil, key .. " seeded a missing width")
            access.set(expected + 1)
            Check(bars[key] == expected + 1 and access.get() == expected + 1, key .. " step did not stick")
            bars[key] = maximum
            Check(access.get() == maximum, key .. " lost explicit maximum")
            bars[mode], bars[key] = "player", 0
            Check(access.get() == 0, key .. " changed outside Custom")
            return
        end
    end
    error("missing " .. key)
end
CheckWidth("Class resource", "classPowerWidth", 271, 30, 800)
CheckWidth("Extra health bar", "playerHPBarWidth", 275, 20, 1200)
CheckWidth("Alt mana bar", "altManaWidth", 271, 20, 1200)

-- An imported scalar falls back to the legacy mode and must survive Undo exactly.
bars.classPowerSlotColorModes, bars.classPowerComboPointColorMode = "damaged", "ramp"
Check(M.ColorsPage.GetClassPowerSlotMode("COMBO_POINTS") == "ramp", "invalid slot map hid the legacy mode")
M.ClearHistory()
Workspace.ResetToDefaults("class")
Check(bars.classPowerSlotColorModes == nil and M.ColorsPage.GetClassPowerSlotMode("COMBO_POINTS") == "default",
    "class reset did not clear the invalid slot map")
Check(M.GetHistoryState().undoCount == 1 and M.Undo() and bars.classPowerSlotColorModes == "damaged"
    and bars.classPowerComboPointColorMode == "ramp", "undo did not restore the imported slot map and legacy mode")
-- The combo point control has both a legacy key and a slot override.
bars.classPowerComboPointColorMode = "ramp"
bars.classPowerSlotColorModes = { COMBO_POINTS = "ramp", HOLY_POWER = "custom" }
M.ClearHistory()
Workspace.ResetToDefaults("class")
Check(M.ColorsPage.GetClassPowerSlotMode("COMBO_POINTS") == "default", "class reset retained the combo ramp")
Check(bars.classPowerSlotColorModes.HOLY_POWER == "custom", "class reset changed Holy Power")
Check(M.GetHistoryState().undoCount == 1 and M.Undo(), "class reset has no undo")
Check(M.ColorsPage.GetClassPowerSlotMode("COMBO_POINTS") == "ramp" and bars.classPowerSlotColorModes.COMBO_POINTS == "ramp",
    "undo did not restore the combo slot")
bars.classPowerSlotColorModes.HOLY_POWER = nil
Workspace.ResetToDefaults("class")
Check(bars.classPowerSlotColorModes == nil, "class reset retained an empty slot map")
bars.classPowerCooldownTopAnchor = true
M.ClearHistory()
Workspace.ResetToDefaults("class")
Check(bars.classPowerCooldownTopAnchor == defaults.bars.classPowerCooldownTopAnchor,
    "class reset retained the marker that says the offset is measured from cooldowns")
Check(M.GetHistoryState().undoCount == 1 and M.Undo() and bars.classPowerCooldownTopAnchor == true,
    "class reset did not undo the cooldown offset marker")
bars.classPowerCooldownTopAnchor = nil
-- Size copies respect the same global width gate as the Player Power slider.
bars.detachedPowerBarWidthMode = "cooldown"
db.player.detachedPowerBarWidth, db.player.detachedPowerBarSyncClassPower = 210, true
db.target.detachedPowerBarWidth = 195
bars.playerHPBarHeight, bars.playerHPBarOrbSize, bars.playerHPBarWidthMode = 13, 61, "custom"
Check(Workspace.CopyResource("hp", "power", { size = true }), "size copy did not run")
Check(bars.detachedPowerBarWidthMode == "cooldown", "size copy replaced the shared source")
Check(Player().detachedPowerBarWidth == 210 and Player().detachedPowerBarSyncClassPower and db.target.detachedPowerBarWidth == 195,
    "a linked width was overwritten")
Check(Player().detachedPowerBarHeight == 13 and Player().detachedPowerOrbSize == 61, "size copy skipped height or orb size")
bars.detachedPowerBarWidthMode = nil
bars.classPowerWidthMode, bars.classPowerWidth = "custom", 240
Check(Workspace.CopyResource("class", "power", { size = true }), "manual size copy did not run")
Check(Player().detachedPowerBarWidth == 240 and not Player().detachedPowerBarSyncClassPower and bars.detachedPowerBarWidthMode == nil,
    "manual size copy lost the width or wrote a global source")

-- Size copies use the effective class height without restricting direct HP/Power copies.
for _, height in ipairs({ 22, 30, 40 }) do
    bars.playerHPBarHeight = height
    local expected = math.min(height, 30)
    Check(Workspace.CopyResource("hp", "class", { size = true }) and bars.classPowerHeight == expected,
        "class stored the wrong height for HP " .. height)
    bars.playerHPBarHeight = 8
    Check(Workspace.CopyResource("class", "hp", { size = true }) and bars.playerHPBarHeight == expected,
        "class returned the wrong height for HP " .. height)
end
bars.playerHPBarHeight = 40
Check(Workspace.CopyResource("hp", "power", { size = true }) and Player().detachedPowerBarHeight == 40,
    "direct HP to Power copy inherited the class height cap")
bars.classPowerHeight = 40
Check(Workspace.CopyResource("class", "power", { size = true }) and Player().detachedPowerBarHeight == 30
    and bars.classPowerHeight == 40, "copying a legacy class height ignored the layout cap or rewrote the source")
Player().detachedPowerBarHeight = 1
Check(Workspace.CopyResource("power", "class", { size = true }) and bars.classPowerHeight == 2,
    "legacy Power height fell below the class minimum")
bars.classPowerHeight = nil
Check(Workspace.CopyResource("class", "hp", { size = true }) and bars.playerHPBarHeight == 4,
    "missing class height lost its layout default")

-- Reset > Colors returns the slot mode with the slot colors, in one undo step, and leaves other resources alone.
do
    local colors, general = M.ColorsPage, env.MSUF_DB.general
    local ownSpec, openDropdown = M.GetClassPowerPreviewSpec, M.Widgets.OpenDropdown
    local token, onPick, accept
    M.GetClassPowerPreviewSpec = function() return { token = token } end
    M.Widgets.OpenDropdown = function(_, _, _, pick) onPick = pick end
    M.ShowPrompt = function(_, options) accept = options.onAccept end
    local function ResetColors()
        for _, action in ipairs(Workspace.EditorActions(ui, { key = "Class resource" })) do
            if action.label == "Reset…" then action.click({}) end
        end
        onPick("colors")
        accept()
    end
    local cases = flavor == "Mainline" and { "COMBO_POINTS", "HOLY_POWER" } or { "COMBO_POINTS" }
    for _, resource in ipairs(cases) do
        token = resource
        bars.classPowerSlotColorModes, bars.classPowerComboPointColorMode = { CHI = "custom" }, "default"
        M.SetMenuStateValue("colorsCPToken", token)
        local rows = colors.ClassPowerRows()
        local r, g, b = rows.color.get()
        for _, mode in ipairs({ "custom", "ramp" }) do
            if mode == "custom" then rows.slots[1].set(.1, .9, .2) else rows.slotMode.set(mode) end
            Check(rows.slotMode.get() == mode, token .. ": the test did not reach " .. mode)
            M.ClearHistory()
            ResetColors()
            Check(rows.slotMode.get() == "default", token .. ": Reset > Colors kept the slot mode " .. rows.slotMode.get())
            local sr, sg, sb = rows.slots[1].get()
            Check(sr == r and sg == g and sb == b, token .. ": Reset > Colors left another slot color")
            Check(bars.classPowerSlotColorModes.CHI == "custom", "Reset > Colors changed another resource")
            Check(M.GetHistoryState().undoCount == 1 and M.Undo() and rows.slotMode.get() == mode,
                token .. ": undo did not restore the slot mode")
            ResetColors()
        end
    end
    -- Whirlwind is one native bar: its slot and full color options stay listed, disabled, with their saved values.
    if flavor == "Mainline" then
        token = "WHIRLWIND"
        bars.classPowerSlotColorModes, bars.classPowerFullColorEnabled = { WHIRLWIND = "ramp" }, { WHIRLWIND = true }
        general.classPowerColorOverrides = { WHIRLWIND_1 = { 1, 0, 0 }, WHIRLWIND_FULL = { 0, 0, 1 } }
        M.SetMenuStateValue("colorsCPToken", token)
        local rows = colors.ClassPowerRows()
        for _, key in ipairs({ "slotMode", "fullSwitch", "full", "resetSlots", "resetFull" }) do
            Check(not rows[key].enabled(), "Whirlwind offers " .. key .. ", which its bar never uses")
        end
        for slot = 1, 4 do Check(not rows.slots[slot].enabled(), "Whirlwind offers slot color " .. slot) end
        Check(rows.color.enabled == nil and rows.background.enabled == nil, "Whirlwind lost its own colors")
        local slotRows = 0
        for _, setting in ipairs(ui.partByKey["Class resource"].settings) do
            if setting.control:match("%.slots%.slot%.%d+$") and ui.mod.adapter.IsAvailable(setting, "player") then
                slotRows = slotRows + 1
            end
        end
        Check(slotRows == 4, "Whirlwind lists " .. slotRows .. " slot colors instead of 4 disabled ones")
        Check(#M.ResolveContextColorReferences("class_power.current", { resourceToken = token }) == 2,
            "the color picker offers a slot or full color for Whirlwind")
        ResetColors()
        Check(bars.classPowerSlotColorModes.WHIRLWIND == "ramp" and bars.classPowerFullColorEnabled.WHIRLWIND
            and general.classPowerColorOverrides.WHIRLWIND_1[1] == 1, "a disabled Whirlwind option lost its saved value")
    end
    M.GetClassPowerPreviewSpec, M.Widgets.OpenDropdown, M.ShowPrompt = ownSpec, openDropdown, NoUI
end
print("classpower_workspace_layers_smoke: passed " .. flavor)
