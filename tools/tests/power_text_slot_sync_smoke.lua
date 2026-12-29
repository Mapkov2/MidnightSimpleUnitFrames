-- The editor's Power Text size rows write, inherit, undo, copy and reset by slot, and the frame preview follows them.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MW.Open(root, flavor, { page = "home", beforeCore = function(world)
    for _, name in ipairs({ "AbbreviateNumbers", "AbbreviateLargeNumbers", "BreakUpLargeNumbers" }) do
        world.env[name] = function(value) return tostring(value) end
    end
    if not arg[3] then return end
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        if path:match("MSUF_Menu2_AdvancedClassPower") or path:match("MSUF_Menu2_Model_ClassPower")
            or path:match("MSUF_Menu2_Tools_ClassPower")
            or path:match("_UnitSectionShared.lua$") or path:match("MSUF_Menu2_Model_UnitText.lua$")
            or path:match("MSUF_Menu2_ClassPowerPreview.lua$") then path = arg[3] .. path:sub(#root + 1) end
        return load(self, path, addon, ns)
    end
end })
local M, env, checks = mw.M, mw.env, 0
-- This binding test records the apply boundary; native-frame application has its own fixtures.
local fontRequests = 0
M.ApplyService.RequestUnit = function(_, _, opts)
    if opts and opts.fonts and opts.text then fontRequests = fontRequests + 1 end
    return true
end
M.ApplyService.RequestClassPower = function(_, _, opts)
    if opts and opts.fonts and opts.text then fontRequests = fontRequests + 1 end
    return true
end
M.ApplyService.RequestGeneral = function() return true end
if mw.core.ApplyService then
    mw.core.ApplyService.RequestUnitDomains = M.ApplyService.RequestUnit
    mw.core.ApplyService.RequestClassPowerDomains = M.ApplyService.RequestClassPower
    mw.core.ApplyService.RequestGeneralDomains = M.ApplyService.RequestGeneral
end
local function Check(ok, message) checks = checks + 1 assert(ok, flavor .. ": " .. message) end
local function Player() return env.MSUF_DB.player end
local function Set(widget, value)
    widget:SetValue(value)
    MW.FireScript(widget, "OnValueChanged", value)
    mw:RunTimers()
end
local F = mw.core.ProfileFields
local factory = F.CopySnapshot(env.MSUF_DB)
mw.core.MSUF_CreateFactoryDefaultProfile = function() return F.CopySnapshot(factory) end
local player = Player()
player.powerBarDetached, player.detachedPowerBarTextOnBar, player.showPowerText = true, true, true
player.showPower = true
player.powerTextLeft, player.powerTextCenter, player.powerTextRight = "CURRENT", "CURMAX", "PERCENT"
player.powerFontSize = 14
player.powerTextLeftFontSize, player.powerTextCenterFontSize, player.powerTextRightFontSize = 19, 21, 23

local ui = assert(M.EditorPilot.Open("player", "Power Text"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
mw:RunTimers()
local part, rows = assert(ui.partByKey["Power Text"]), {}
for _, row in ipairs(part.settings) do
    if row.control:match("%.slot%.size$") then rows[row.textSlot] = row end
end
local function Size(slot)
    Check(ui:Reveal("player", part.key, rows[slot]), "the " .. slot .. " Power Text size row is unreachable")
    return ui.unitEditorWidgets[rows[slot].key]
end
local function Cap(slot) return (slot:gsub("^%l", string.upper)) end
-- A click on the slot's preview handle selects the slot the Copy action reads.
local function SelectSlot(slot)
    local handle = assert(mw.core.UFPreviewSelection.FindHandle(ui.unitBox, "power" .. Cap(slot)))
    M.PreviewSelectionBar.SelectHandle(ui.unitBox, handle)
end
local body = ui.unitBox.mock._body
for index, slot in ipairs({ "left", "center", "right" }) do
    local key = M.TextSlotFontSizeKey("power", slot)
    local size = Size(slot)
    Check(size._msuf2CommandAction.get() == Player()[key], "the " .. slot .. " size row ignored its saved size")
    local otherKey = M.TextSlotFontSizeKey("power", slot == "left" and "right" or "left")
    local otherSize = Player()[otherKey]
    Set(size, 28 + index)
    Check(Player()[key] == 28 + index and Player()[otherKey] == otherSize, "size write missed slot or changed another slot")
    Check(Player().powerFontSize == 14, "slot size replaced the inherited base size")
    ui.unitBox:RequestRefresh("MSUF2_POWER_TEXT_TEST")
    mw:RunTimers()
    Check(select(2, body["powerText" .. Cap(slot)]:GetFont()) == 28 + index, "frame preview ignored " .. slot .. " size")
end
SelectSlot("right")
local before = Player().powerTextRightFontSize
local right = Size("right")
Set(right, 45)
Check(M.Undo() and Player().powerTextRightFontSize == before, "size Undo did not restore selected slot")
Check(M.Redo() and Player().powerTextRightFontSize == 45, "size Redo did not restore selected slot")
local Workspace = M.ClassPowerWorkspace
Check(Workspace.CopyResource("power", "class", { text = true }), "copy selected power text size failed")
Check(env.MSUF_DB.bars.classPowerFontSize == 32, "copy used stale base font size instead of selected slot (32 cap)")
env.MSUF_DB.bars.classPowerFontSize = 26
Check(Workspace.CopyResource("class", "power", { text = true }) and Player().powerTextRightFontSize == 26,
    "copy into power was masked by slot override")
local center = Size("center")
Player().powerTextCenterFontSize, Player().powerFontSize = nil, nil
env.MSUF_DB.general.powerFontSize = 17
Check(center._msuf2CommandAction.get() == 17, "base font inheritance failed")
env.MSUF_DB.general.powerTextCenterFontSize = 24
Check(center._msuf2CommandAction.get() == 24, "inherited per-slot size ignored")
local target = { controlId = "menu2.uf_player.unit.text.power.slot.size", settingKey = "player.powerTextLeftFontSize" }
local selected, found, exact = M.Search._RoutingAPI.OpenSearchTarget("uf_player", "", "", nil, nil, target)
Check(selected and found and exact and ui.inspectedSetting.savedKey == "player.powerTextLeftFontSize",
    "exact slot-size search edits another slot")
Check(ui:SelectPart("Power", true), "Power part did not open")
-- A disabled selection must not absorb edits to the only label still visible on the bar.
do
    local conf = Player()
    local l, r = conf.powerTextLeft, conf.powerTextRight
    conf.powerTextLeft, conf.powerTextRight = "NONE", "NONE"
    M.unitTextSlotSelection.player.power = "right"
    M.ClearHistory() -- Take the directly seeded profile as the baseline for Undo.
    local row
    for _, entry in ipairs(ui.partByKey.Power.settings) do
        if entry.savedKey == "player.powerFontSize" then row = entry end
    end
    Check(row and ui:Reveal("player", "Power", row), "missing detached power size")
    local size = ui.unitEditorWidgets[row.key]
    Check(size._msuf2CommandAction.get() == 24, "inactive right slot still owns detached size")
    Set(size, 30)
    Check(Player().powerTextCenterFontSize == 30 and Player().powerTextRightFontSize == 26, "wrote hidden right slot")
    Check(M.Undo() and Player().powerTextCenterFontSize == nil, "wrong target for size Undo")
    Player().powerTextLeft, Player().powerTextRight = l, r
end
local reset
-- A unit frame's home shows its parts' actions in one strip (ui.homeActionButtons).
for _, button in ipairs(ui.homes and ui.homeActionButtons or ui.actionButtons) do
    if (ui.homes and button:IsVisible() or button:IsShown()) and button.action.label == "Reset detached power bar" then reset = button end
end
local showPrompt = M.ShowPrompt
M.ShowPrompt = function(_, opts) opts.onAccept() end
Check(reset, "the Power part has no detached power reset")
reset:Click("LeftButton")
M.ShowPrompt = showPrompt
for _, slot in ipairs({ "Left", "Center", "Right" }) do
    local key = "powerText" .. slot .. "FontSize"
    Check(Player()[key] == factory.player[key], "Reset did not restore " .. slot .. " size")
end
Check(M.Undo() and Player().powerTextRightFontSize == 26, "Reset Undo lost the selected slot size")
Check(fontRequests >= 4, "size edits did not request text and font application")
local beforeCombat = F.CopySnapshot(env.MSUF_DB)
local locked = Size("center")
mw.world:EnterCombat()
Set(locked, 47)
Check(F.Equal(beforeCombat, env.MSUF_DB), "slot size write bypassed combat refusal")
mw.world:LeaveCombat()
-- With the direct layout a slot draws at the text's offset plus its own. The login checks the saved profile and keeps every sum
-- the two offsets can make: -300 is the end of both sliders, 500 the most each field holds.
for _, offset in ipairs({ -300, 500 }) do
    local conf = Player()
    conf.directTextLayout, conf.powerOffsetX, conf.powerTextCenterOffsetX = true, offset, offset
    M.SyncDirectTextOffsets(conf, "powerTextCenterOffsetX")
    mw.core.PublicGlobals.MSUF_EnsureDB(true)
    conf = Player()
    Check(conf.powerOffsetX == offset and conf.powerTextCenterOffsetX == offset and conf.directPowerCenterOffsetX == offset * 2,
        ("the login moved a text saved at %d to %s"):format(offset * 2, tostring(conf.directPowerCenterOffsetX)))
end
print("power_text_slot_sync_smoke " .. flavor .. ": " .. checks .. " checks passed")
