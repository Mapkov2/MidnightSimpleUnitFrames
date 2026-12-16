-- The option faults the effects tool (menu_option_effects.lua) found, each checked where a player meets it:
--   1. from a unit whose Aura sensor is off, the Buffs switch shows Buffs only and the Debuffs switch Debuffs only;
--   2. a Dispel display that switched the sensor on shows no icons, and switched off leaves the sensor alone;
--   3. a group's outline colour reaches its power bar border (compiled spec and the elements the border refresh applies);
--   4. the resource mark rows are greyed with a reason while there is no mark, the spell box while the mode is not Spell; the
--      Class Resource width and its undo reach a detached power bar;
--   5. the group layout rows of another frame kind and the spell indicator colours name why they are greyed;
--      Party Hide permanent is greyed under MSUF Highlights, which leaves it out.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world) MW.InstallNativeUnitInputs(world) end })
local core, M, env = mw.core, mw.M, mw.env
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
mw:RunTimers()
local Model, Parts, DB = core.MSUF_Auras3.MenuModel, M.AurasParts, env.MSUF_DB
-- Every check runs; the failures are reported together at the end.
local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end

-- 1. Lane switches.
local CTX = { refreshers = {} }
local function Shown(unit, kind) return Parts.UnitLaneShown(unit, kind) == true end
for _, case in ipairs({ { "buff", "debuff" }, { "debuff", "buff" } }) do
    local on, other = case[1], case[2]
    Model.SetUnitEnabled("focus", false)
    Parts.SetUnitLaneShown(CTX, "focus", on, true)
    mw:RunTimers()
    Check(Shown("focus", on), "the " .. on .. " switch did not show its lane")
    Check(not Shown("focus", other), "the " .. on .. " switch also showed the " .. other .. " lane")
end
-- A unit whose sensor is on keeps both lanes as they are.
Model.SetUnitEnabled("target", true)
Model.SetGroupShown("target", "buff", true)
Model.SetGroupShown("target", "debuff", true)
Parts.SetUnitLaneShown(CTX, "target", "buff", true)
Check(Shown("target", "buff") and Shown("target", "debuff"), "a shown lane changed with the other one")

-- 2. A Dispel display turned on switches the sensor on and shows no icons; turned off, it leaves the sensor alone
--    (menu_dispel_sensor_contract_smoke.lua checks every way to turn one on, for every frame).
local UP, OVERLAY = M.UnitPage, "unitDispelOverlayEnabled"
local function Sensor(unit) return Model.UnitEnabled(unit) == true end
DB.general.dispelOutlineMode = 0
Model.SetUnitEnabled("target", false)
UP.SetDispelMasterValue("target", OVERLAY, true, "SMOKE")
mw:RunTimers()
Check(Sensor("target"), "a Dispel display did not switch the sensor on")
Check(not Shown("target", "buff") and not Shown("target", "debuff"), "a Dispel display showed aura icons")
-- Layer Overview reads the lanes the sensor saved off as off.
for _, row in ipairs(M.CollectLayerOverviewRows()) do
    if row.id == "auras3.target.buffLayer" or row.id == "auras3.target.debuffLayer" then
        Check(row.enabled == false, "Layer Overview lists the hidden Target lane " .. row.id .. " as on")
    end
end
UP.SetDispelMasterValue("target", OVERLAY, false, "SMOKE")
Check(Sensor("target"), "turning a Dispel display off changed the sensor")
-- A copy of a part that holds no Dispel or aura setting (Texts) leaves the sensor and its lanes alone, even for a frame
-- that shows a Dispel border without its sensor.
DB.focus.barStyle = DB.focus.barStyle or {}
DB.focus.barStyle.dispelOutlineMode, DB.focus.dispelOutlineMode = true, 1
Model.SetUnitEnabled("focus", false)
local aurasBefore = M.DeepCopy(DB.auras3)
local texts = {}
for _, chip in ipairs(M.CopyPlan.CHIPS) do texts[chip.id] = chip.id == "texts" end
M.CopyPlan.Run({ { "target", "focus" } }, texts, "Copy test")
mw:RunTimers()
Check(core.ProfileFields.Equal(aurasBefore, DB.auras3), "a Texts copy changed the aura settings")
DB.focus.barStyle.dispelOutlineMode, DB.focus.dispelOutlineMode = nil, nil
if not next(DB.focus.barStyle) then DB.focus.barStyle = nil end
-- A live Health bar copy carries the Dispel border, overlay and symbol, which the aura runtime draws: it asks for that refresh.
local Request, asked = M.RequestUnitDomains, nil
M.RequestUnitDomains = function(unit, reason, domains)
    if reason == "MSUF2_COPY_UNIT" then asked = domains end
    return Request(unit, reason, domains)
end
local health = {}
for _, chip in ipairs(M.CopyPlan.CHIPS) do health[chip.id] = chip.id == "health" end
M.CopyPlan.Run({ { "target", "focus" } }, health, "Copy test")
mw:RunTimers()
M.RequestUnitDomains = Request
Check(asked and asked.auras == true, "a Health bar copy did not ask for the aura refresh")
-- A sensor turned on while the aura master is off: other frames whose own flag is on were hidden by the master and stay so.
local overlay = DB.player.unitDispelOverlayEnabled
Model.SetUnitEnabled("target", true)
Model.SetGroupShown("target", "buff", true)
Model.SetUnitEnabled("player", false)
Model.EnsureDB().enabled = false
DB.player.unitDispelOverlayEnabled = true
Parts.EnsureUnitAuraSensor("player")
Check(Sensor("player"), "the Player Dispel overlay did not get its sensor")
Check(not Shown("target", "buff") and not Shown("target", "debuff"), "a sensor turned on with the master off showed the Target icons")
DB.player.unitDispelOverlayEnabled = overlay
-- A custom aura container runs on its own switch, without the frame's sensor or the aura master: Layer Overview lists it on.
local custom = Model.EnsureDB().customContainers
custom.perUnit = custom.perUnit or {}
local savedCustom = custom.perUnit.focus
custom.perUnit.focus = { items = { { id = "verifyCustom", name = "Verify custom", enabled = true } } }
Model.SetUnitEnabled("focus", false)
Model.EnsureDB().enabled = false
local listed
for _, row in ipairs(M.CollectLayerOverviewRows()) do
    if row.id == "auras3.focus.custom.verifyCustom.layer" then listed = row end
end
Check(listed and listed.enabled == true, "Layer Overview lists an active Focus custom aura container as off")
custom.perUnit.focus = savedCustom
Model.EnsureDB().enabled = true

-- 3. Outline colour and the power bar border.
local GF = core.GF
local base = GF.GetCompiledSpec("party")
assert(base and base.power, "the party spec has no power bar")
local general = DB.general
local conf = GF.GetConf("party")
conf.barOutlineColorR, conf.barOutlineColorG, conf.barOutlineColorB = nil, nil, nil
general.barOutlineColorR, general.barOutlineColorG, general.barOutlineColorB = 0.25, 0.5, 0.75
assert(GF.RefreshCompiledSpecDomains("party", GF.DIRTY_BORDER), "the border refresh did not run")
Check(base.power.borderR == 0.25 and base.power.borderG == 0.5 and base.power.borderB == 0.75,
    "the power bar border kept its old colour: " .. tostring(base.power.borderR))
Check(GF.Metadata.MASK_BORDER.Power == true, "a border refresh does not apply the power bar")

-- The editors, sized as the effects tool sizes them so the inspector lists its rows.
local function Size(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    if ui.listScroll then ui.listScroll:SetSize(220, 470) end
    ui:Layout()
    mw:RunTimers()
    return ui
end
local function Part(ui, key)
    for _, part in ipairs(ui.parts) do if part.key == key then return part end end
end
-- The control a player finds for a row (the inspector's own widget), and the reason it is greyed.
local function Row(ui, scope, partKey, control)
    local part = assert(Part(ui, partKey), "no part " .. partKey)
    for _, setting in ipairs(part.settings or {}) do
        if setting.control == control then
            ui.controlRevision = (ui.controlRevision or 0) + 1
            assert(ui:Reveal(scope, part.key, setting), "the row did not open: " .. control)
            mw:RunTimers()
            return assert(ui.unitEditorWidgets[(setting.revealAs or setting).key], "the inspector does not list " .. control)
        end
    end
    error("part " .. partKey .. " has no row " .. control)
end
local function Greyed(widget, want, what)
    local reason = M.Widgets.DisabledReasonText(widget)
    if widget:IsEnabled() then return Check(false, what .. " is not greyed") end
    if not reason or reason == "" then return Check(false, what .. " is greyed with no reason") end
    Check(not want or reason:find(want, 1, true), what .. " says: " .. reason)
end

local function Pick(widget, value)
    widget:Click("LeftButton")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == widget and row._msuf2Value == value and row:IsVisible() then row:Click("LeftButton") mw:RunTimers() return end
    end
    error("the dropdown lists no " .. tostring(value))
end

-- 4. Resource marks.
DB.bars.resourceMarks = nil
local player = Size(assert(M.EditorPilot.Open("player"), "the player editor did not open"))
local MARKS = "menu2.classpower.advanced.resource.extras.marks."
if Part(player, "Resource marks") then
    Greyed(Row(player, "player", "Resource marks", MARKS .. "width"), "Add a resource mark first", "Mark width without a mark")
    -- Add and Remove repaint the mark rows in view with them: their gates follow the mark list.
    local function Visible(frame)
        while frame do if not frame.shown then return false end frame = frame.parent end
        return true
    end
    local function Click(name)
        local button = Row(player, "player", "Resource marks", MARKS .. name)
        local rows = {}
        for _, setting in ipairs(Part(player, "Resource marks").settings) do
            local widget = player.unitEditorWidgets[setting.key]
            -- The spell box also waits for the Spell value mode.
            if widget and widget ~= button and setting.control:find(MARKS, 1, true) and not setting.control:find("%.add$")
                and not setting.control:find("%.remove$") and not setting.control:find("%.spell%.id$") and Visible(widget) then
                rows[#rows + 1] = widget
            end
        end
        assert(Visible(button) and #rows > 0, "no mark row is in view next to " .. name)
        button:Click("LeftButton")
        mw:RunTimers()
        return rows
    end
    for _, row in ipairs(Click("add")) do Check(row:IsEnabled(), "a mark row stays greyed after Add resource mark") end
    for _, row in ipairs(Click("remove")) do Check(not row:IsEnabled(), "a mark row stays live after Remove resource mark") end
    DB.bars.resourceMarks = { { target = "PLAYER", resource = "ALL", mode = "PERCENT", value = 50, width = 2, mark = true } }
    Check(Row(player, "player", "Resource marks", MARKS .. "width"):IsEnabled(), "Mark width stays greyed with a mark")
    if core.Client.IsRetail then
        Greyed(Row(player, "player", "Resource marks", MARKS .. "spell.id"), "Value mode", "the spell box in Percent mode")
    end
    DB.bars.resourceMarks = nil
else
    assert(flavor ~= "Mainline", "the player editor has no Resource marks part")
end
-- The Custom Class Resource width reaches a detached power bar that syncs to it while no class bar is live.
local UF, P = core.UF, DB.player
P.showPower, P.showPowerBar, P.powerBarDetached = true, true, true
P.detachedPowerBarSyncClassPower, P.detachedPowerBarAnchorToClassPower, P.detachedPowerBarWidth = true, false, nil
DB.bars.showClassPower, DB.bars.classPowerWidthMode, DB.bars.classPowerWidth = true, "player", 271
-- The mode pick compiles the player frame with these settings; the width slider then moves only the width.
Pick(Row(player, "player", "Class resource", "menu2.classpower.advanced.layout.width.mode"), "custom")
local slider = Row(player, "player", "Class resource", "menu2.classpower.advanced.layout.width")
MW.FireScript(slider, "OnMouseDown", "LeftButton")
slider:SetValue(417)
MW.FireScript(slider, "OnValueChanged", 417)
MW.FireScript(slider, "OnMouseUp", "LeftButton")
mw:RunTimers()
local applied = UF.Config.specs.player.power.detachedClassWidth
Check(DB.bars.classPowerWidth == 417 and applied == UF.Config.CompileSpec("player", {}, false).power.detachedClassWidth,
    "the Class Resource width left the detached power bar at " .. tostring(applied))
assert(M.Undo(), "the Class Resource width has no undo step")
mw:RunTimers()
applied = UF.Config.specs.player.power.detachedClassWidth
Check(DB.bars.classPowerWidth == 271 and applied == UF.Config.CompileSpec("player", {}, false).power.detachedClassWidth,
    "undo of the Class Resource width left the detached power bar at " .. tostring(applied))

-- 5. Group rows of another frame kind, and the spell indicator colours.
core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end
local function OpenGroup(kind)
    local ui = assert(M.GroupEditor.Open(kind), "the group editor did not open " .. kind)
    mw:RunTimers()
    if ui.scope ~= kind then return nil end
    Size(ui)
    for _, part in ipairs(ui.parts) do
        if part.presence and part.presence.savedKey == "gf_" .. kind .. ".enabled" then ui.mod.adapter.SetPresence(part, kind, true) end
    end
    mw:RunTimers()
    return ui
end
local LAYOUT = "menu2.gf_layout.group.field."
local party = assert(OpenGroup("party"), "no party scope")
for _, case in ipairs({ { "Whole group", "collapseemptygroups" }, { "Whole group", "preserveraidgroups" },
    { "Scaling", "layouttiersenabled" }, { "Scaling", "tier10width" }, { "Sorting", "sortrolesacrossraid" } }) do
    Greyed(Row(party, "party", case[1], LAYOUT .. case[2]), "Raid frames only", "Party " .. case[2])
end
-- Clients without Mythic Raid frames list no Mythic-only row.
local mythic = assert(Part(party, "Visibility"), "no part Visibility")
for _, setting in ipairs(mythic.settings or {}) do
    if setting.control == LAYOUT .. "hidemythicgroupsfivetoeight" then
        Greyed(Row(party, "party", "Visibility", setting.control), "Mythic Raid frames only", "Party hidemythicgroupsfivetoeight")
    end
end
local spells = Part(party, "Spell indicators")
if spells then
    party.mod.adapter.SetPresence(spells, "party", true)
    mw:RunTimers()
    -- A live row has nothing to explain; on Mainline both start greyed and must say why.
    for _, case in ipairs({ { "frame", "the health bar highlight colour" }, { "selected", "the selected spell colour" } }) do
        local widget = Row(party, "party", "Spell indicators", "menu2.gf_auras.group.spell." .. case[1] .. ".color")
        if flavor == "Mainline" or not widget:IsEnabled() then Greyed(widget, nil, case[2]) end
    end
end
-- MSUF Highlights leaves Hide permanent out of its own list, and the tracked buffs that read it are never shown
-- (MSUF_UF_Group_Config showTrackedBuffs), so the row waits with its reason.
local HIDE = "menu2.gf_auras.auras.group-workspace.lane.buff.filters.hide-permanent"
DB.gf_party.auras.buff.filterToken = "MSUF_GROUP_HIGHLIGHTS_V1"
local hide = Row(party, "party", "Buffs", HIDE)
if core.Client.IsClassic then
    -- These clients load no Highlights list. An imported token means All buffs, so duration filtering still applies.
    Check(hide:IsEnabled(), "Party Hide permanent is greyed without a Highlights list")
    local buff = DB.gf_party.auras.buff
    if not buff.blacklist.hidePermanent then
        hide:Click("LeftButton")
        mw:RunTimers()
    end
    Check(buff.blacklist.hidePermanent == true, "Party Hide permanent did not save its value")
    GF.InvalidateCompiledSpecs("party")
    Check(GF.GetCompiledSpec("party").auras.buffHidePermanent, "Party ignored Hide permanent without a Highlights list")
else
    Greyed(hide, "MSUF Highlights", "Party Hide permanent under MSUF Highlights")
end
local raid = OpenGroup("raid")
if raid then
    Greyed(Row(raid, "raid", "Whole group", LAYOUT .. "centersolo"), "Party frames only", "Raid centersolo")
end
assert(#failures == 0, "menu option fixes smoke failed (" .. flavor .. "):\n  " .. table.concat(failures, "\n  "))
print("menu option fixes smoke passed (" .. flavor .. ")")
