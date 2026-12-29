-- The option faults the effects tool (menu_option_effects.lua) found, each checked where a player meets it:
--   1. from a unit whose Aura sensor is off, the Buffs switch shows Buffs only and the Debuffs switch Debuffs only;
--   2. a Dispel display that switched the sensor on shows no icons, and switched off leaves the sensor alone;
--   3. a group's outline colour reaches its power bar border (compiled spec and the elements the border refresh applies);
--   4. the resource mark rows are greyed with a reason while there is no mark, the spell box while the mode is not Spell; the
--      Class Resource width and its undo reach a detached power bar;
--   5. the group layout rows of another frame kind and the spell indicator colours name why they are greyed;
--      Party Hide permanent is greyed under MSUF Highlights, which leaves it out;
--   6. the Priority Frames hotkey button names the minus key;
--   7. every bar row of every unit frame set to another value and back again leaves the whole profile as it was.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world) MW.InstallNativeUnitInputs(world) end })
local core, M, env = mw.core, mw.M, mw.env
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
mw:RunTimers()
local Model, Parts, DB = core.MSUF_Auras3.MenuModel, M.AurasParts, env.MSUF_DB
do
    local r, g, b = core._colorsAPI.GetAggroBorderColor()
    assert(r == 1 and g == 0.55 and b == 0, "Aggro border API default differs from the runtime fallback")
    local owner = assert(M.ContextColorReferenceFactories["bar.aggro_border"])()
    r, g, b = owner.getRGB()
    assert(r == 1 and g == 0.55 and b == 0, "Aggro border color swatch shows a different unset default")
    r, g, b = M.GlobalPage.PriorityColor("aggro")
    assert(r == 1 and g == 0.55 and b == 0, "Aggro priority color shows a different unset default")
    -- The Boss Target row wears the color of the border the frame draws.
    local general, saved = DB.general, DB.general.bossTargetHighlightColor
    M.ContextColorReferenceFactories["highlight.boss_target"]().setRGB(0.1, 0.9, 0.3)
    r, g, b = M.GlobalPage.PriorityColor("bossTarget")
    assert(r == 0.1 and g == 0.9 and b == 0.3, "Boss Target priority color ignores the saved color")
    general.bossTargetHighlightColor = nil
    r, g, b = M.GlobalPage.PriorityColor("bossTarget")
    assert(r == 1 and g == 0.82 and b == 0, "Boss Target priority color lost its default")
    general.bossTargetHighlightColor = saved
end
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
            -- A bar color now opens from its section's dots. Check the actual picker when the color is available.
            if ui.homes and control:find("^menu2%.opt%.bars%.") and M.Widgets.IsDetailColor(setting) then
                local dots = assert(ui.colorDots[setting], "no color button for " .. control)
                assert(dots:IsVisible(), "hidden color button for " .. control)
                local access = assert(M.EditorSpecs.RowAccess(setting, scope))
                if not access.enabled() then
                    assert(not dots.dots.offered[setting] and (dots:IsEnabled() or dots.reason), "wrong color gate for " .. control)
                    return dots
                end
                assert(dots:IsEnabled() and dots.dots.offered[setting], "missing color for " .. control)
                local open, owners = M.Widgets.OpenColorContextPicker
                M.Widgets.OpenColorContextPicker = function(_, list) owners = list end
                MW.FireScript(dots, "OnClick", "LeftButton")
                M.Widgets.OpenColorContextPicker = open
                for _, owner in ipairs(owners or {}) do
                    if owner._msuf2ColorLabel == (access.decl.colorLabel or setting.label) then return owner end
                end
                error("the picker does not list " .. control)
            end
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
for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
    if core.Client.SupportsGroupKind(kind) then
        local ui = assert(OpenGroup(kind))
        local conf = DB["gf_" .. kind]
        local saved = conf.autoScaleTrackedOnResize
        local id = LAYOUT .. "autoscaletrackedonresize"
        for _, value in ipairs({ false, true }) do
            conf.autoScaleTrackedOnResize = value
            local toggle = Row(ui, kind, "Scaling", id)
            assert(toggle:IsVisible(), kind .. " lost the tracked buff scaling row")
            Greyed(toggle, "Tracked Buffs: Unavailable", kind .. " tracked buff scaling")
            Check(conf.autoScaleTrackedOnResize == value and toggle:GetChecked() == value,
                kind .. " lost its tracked buff scaling preference")
        end
        conf.autoScaleTrackedOnResize = saved
        for _, field in ipairs({ "autoscaleaurasonresize", "autoscaleindicatorsonresize" }) do
            Check(Row(ui, kind, "Scaling", LAYOUT .. field):IsEnabled(), kind .. " disabled " .. field)
        end
    end
end

-- 6. The Priority Frames hotkey button: the client writes Shift and the minus key as "SHIFT--" and names it itself.
do
    local bound, down, asked = nil, {}, nil
    env.GetConvertedKeyOrButton = function(key) return key end
    env.IsKeyPressIgnoredForBinding = function() return false end
    env.CreateKeyChordStringUsingMetaKeyState = function(key)
        return (down.alt and "ALT-" or "") .. (down.ctrl and "CTRL-" or "") .. (down.shift and "SHIFT-" or "") .. key
    end
    env.GetBindingText = function(key) return "<" .. key .. ">" end
    env.GetBindingKey = function(command) if command == "MSUF_PRIORITY_TOGGLE" then return bound end end
    env.GetBindingAction = function(key) return key == "ALT--" and "JUMP" or "" end
    env.SetBinding = function(key, command)
        if command then bound = key elseif bound == key then bound = nil end
        return true
    end
    env.SaveBindings = function() end
    env.BINDING_NAME_JUMP = "Jump"
    env.GetCurrentBindingSet = function() return 1 end
    assert(M.Open("gf_priority"), "Priority Frames did not open")
    mw:RunTimers()
    local button
    local function Find(frame)
        local record = frame._msuf2ControlSchema
        if record and tostring(record.id):find("binding.capture", 1, true) then button = frame end
        for _, child in ipairs({ frame:GetChildren() }) do Find(child) end
    end
    Find(M.frame)
    assert(button, "no hotkey button on Priority Frames")
    local show = M.ShowPrompt
    M.ShowPrompt = function(_, spec) asked = spec.text end
    for _, case in ipairs({ { "G", "<G>" }, { "-", "<->" }, { "G", "<SHIFT-G>", "shift" }, { "-", "<SHIFT-->", "shift" },
        { "-", "<CTRL-SHIFT-->", "shift", "ctrl" }, { "-", nil, "alt" } }) do
        down = { [case[3] or 0] = true, [case[4] or 0] = true }
        button:GetScript("OnClick")(button, "LeftButton")
        button:GetScript("OnKeyDown")(button, case[1])
        if case[2] then Check(button:GetText() == case[2], "the hotkey button reads " .. tostring(button:GetText()) .. ", not " .. case[2]) end
    end
    Check(asked and asked:find("<ALT--> ", 1, true) == 1, "the question about a taken key reads " .. tostring(asked))
    M.ShowPrompt = show
end

-- 7. Every bar row of every unit frame set to another value and back again leaves the whole profile as it was: a value
--    written back to what the frame inherits hands the key back to All frames.
local function Diff(a, b, path)
    if type(a) ~= "table" or type(b) ~= "table" then return a ~= b and path .. "=" .. tostring(b) or nil end
    for key, value in pairs(a) do
        local found = Diff(value, b[key], path .. "." .. tostring(key))
        if found then return found end
    end
    for key, value in pairs(b) do
        if a[key] == nil then return path .. "." .. tostring(key) .. "=" .. tostring(value) end
    end
end
local function Choices(widget)
    local values, out = widget.values, {}
    if type(values) == "function" then values = values() end
    for _, item in ipairs(type(values) == "table" and values or {}) do
        local value = type(item) ~= "table" and item or not (item.header or item.disabled) and (item.value or item.key or item[1])
        if value ~= nil and value ~= false then out[#out + 1] = value end
    end
    return out
end
-- The value a row reads now and another one it can take, then the write of one value as a player makes it.
-- The Aggro heading presents the numeric mode as a switch. Exercise real clicks and keep the runtime comparison numeric.
local modeSwitch = {
    read = function(w) return w:GetChecked() and 1 or 0 end,
    other = function(_, v) return 1 - v end,
    set = function(w, v) if (w:GetChecked() and 1 or 0) ~= v then w:Click("LeftButton") end end,
}
local SWEEP = {
    toggle = { read = function(w) return w:GetChecked() and true or false end, other = function(_, v) return not v end,
        set = function(w, v) if (w:GetChecked() and true or false) ~= v then w:Click("LeftButton") end end },
    slider = { read = function(w) return w:GetValue() end,
        other = function(w, v) local low, high = w:GetMinMaxValues() return v > (low + high) / 2 and low or high end,
        set = function(w, v)
            MW.FireScript(w, "OnMouseDown", "LeftButton")
            w:SetValue(v)
            MW.FireScript(w, "OnValueChanged", v)
            MW.FireScript(w, "OnMouseUp", "LeftButton")
        end },
    dropdown = { read = function(w) return w:GetValue() end,
        other = function(w, v) for _, value in ipairs(Choices(w)) do if value ~= v then return value end end end,
        set = function(w, v) w._msuf2OnValueChanged(v) end },
    color = { read = function(w) return { w:GetRGB() } end, other = function(_, v) return { v[1] > 0.5 and 0.1 or 0.9, 0.4, 0.6, v[4] } end,
        set = function(w, v) w._msuf2OnColorChanged(v[1], v[2], v[3], v[4]) end },
}
local Config, RUNTIME_UNIT = core.UF.Config, { boss = "boss1", arena = "arena1" }
local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b or type(a) == "function" and type(b) == "function" end
    for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
local function Compiled(profile, scope) return Config.CompileSpec(RUNTIME_UNIT[scope] or scope, {}, false, M.DeepCopy(profile)) end
local handedBack = {}
local predictionTextures = { absorbBarTexture = "absorbTexture", healAbsorbBarTexture = "healAbsorbTexture", healPredictionBarTexture = "texture" }
local function CheckHandBack(scope, control, before, mid, old)
    local owned = type(before[scope].barStyle) == "table" and before[scope].barStyle or {}
    for key, own in pairs(type(mid[scope].barStyle) == "table" and mid[scope].barStyle or {}) do
        if own == true and owned[key] ~= true and DB.general[key] == nil and (DB.bars or {})[key] == nil then
            local name = scope .. " " .. control .. ": " .. key
            Check(not core.UF.BarKeyOwned(DB[scope], key), name .. " stayed own")
            handedBack[key] = true
            local own = M.DeepCopy(DB)
            own[scope].barStyle = own[scope].barStyle or {}
            own[scope].barStyle[key], own[scope][key] = true, old
            local drawn = Compiled(DB, scope)
            Check(Same(drawn, Compiled(before, scope)), name .. " changed the original drawing")
            local pinned, texture = Compiled(own, scope), predictionTextures[key]
            if texture and old == "" then
                -- The prediction painter uses the foreground for both an empty selection and an absent texture.
                Check(pinned.prediction[texture] == "", name .. " lost the explicit foreground selection")
                if drawn.prediction[texture] == nil then drawn.prediction[texture] = drawn.texture end
                pinned.prediction[texture] = pinned.texture
            end
            Check(Same(drawn, pinned), name .. " handed back changes the look")
        end
    end
end
-- Exercise the row declarations too, including sliders and dropdowns behind switches. Batch the rows of one
-- frame into each history step so the sweep uses the real copy and history engines without hundreds of restores.
local GB, UF = M.GlobalBarsParts, core.UF
-- Restoring an inherited toggle and order should follow the next change to All frames.
-- A group that explicitly chose the same values keeps its own choices.
do
    local general = DB.general
    local enabled, order = general.hlPrioEnabled, general.hlPrioOrder
    for _, scope in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local invoke, old = M.EditorSpecs.Bars.Invoker(scope), DB[scope]
        for _, own in ipairs({ false, true }) do
            general.hlPrioEnabled, general.hlPrioOrder = 1, { "dispel", "aggro", "purge", "bossTarget" }
            local frame = {}
            DB[scope] = frame
            if own then
                frame.barStyle = { hlPrioOrder = true, hlPrioEnabled = true }
                frame.hlPrioEnabled, frame.hlPrioOrder = true, { "dispel", "aggro", "purge", "bossTarget" }
            end
            invoke(GB.BarScopeSet, "hlPrioEnabled", false, nil, true, false)
            invoke(GB.BarScopeSet, "hlPrioOrder", { "aggro", "dispel", "purge", "bossTarget" }, nil, true)
            assert(not invoke(GB.HighlightPriorityEnabled) and invoke(GB.PriorityOrder)[1] == "aggro")
            invoke(GB.BarScopeSet, "hlPrioEnabled", true, nil, true, false)
            invoke(GB.BarScopeSet, "hlPrioOrder", { "dispel", "aggro", "purge", "bossTarget" }, nil, true)
            general.hlPrioEnabled, general.hlPrioOrder = 0, { "purge" }
            local on, sorted = UF.CompileBorderPriority(frame, general)
            assert(on == own and sorted[1] == (own and "dispel" or "purge"), scope .. ": restored priority changed ownership")
            assert(invoke(GB.HighlightPriorityEnabled) == on and invoke(GB.PriorityOrder)[1] == sorted[1])
        end
        DB[scope] = old
    end
    general.hlPrioEnabled, general.hlPrioOrder = enabled, order
end
local function BarRow(scope, setting, widget)
    local key = setting.savedKey:match("([^.]+)$")
    if setting.ephemeral or key == "hlOverride" or key == "bossTargetOutlineMode" then return end
    local access = M.EditorSpecs.RowAccess(setting, scope)
    if key == "hlPrioOrder" then
        local invoke, order = M.EditorSpecs.Bars.Invoker(scope), GB.HighlightOrderCommand
        return { key = key, get = function() return invoke(order.get) end, set = function(v) invoke(order.set, v) end,
            old = "dispel,aggro,purge,bossTarget", other = "aggro,dispel,purge,bossTarget" }
    end
    local gradient = setting.control:match("gradient%.(%w+)%.direction%.up$")
    if gradient then
        local invoke = M.EditorSpecs.Bars.Invoker(scope)
        return { key = key, direction = true, old = false, other = true,
            get = function() return invoke(GB.CurrentGradientDirectionsForScope, gradient).UP end,
            set = function(v)
                if invoke(GB.CurrentGradientDirectionsForScope, gradient).UP ~= v then
                    invoke(GB.ToggleGradientDirectionForScope, gradient, "UP")
                end
            end }
    end
    assert(access, "unhandled bar row " .. setting.control)
    if access.kind == "color" then
        local prefix = key:gsub("ColorA$", "Color")
        return { key = prefix, group = true, get = function() return { access.get() } end,
            set = function(v) access.set(unpack(v)) end, old = { 0.1, 0.2, 0.3 }, other = { 0.8, 0.7, 0.3 } }
    end
    if key == "highlightPrioEnabled" then key = "hlPrioEnabled" end
    if key == "absorbTextMode" then key = "enableAbsorbBar" end
    local old = access.get()
    if key == "hlPrioEnabled" then old = true end
    if key == "slantedBarDirection" then old = "DEFAULT" end
    local sweep = key == "aggroOutlineMode" and modeSwitch or assert(SWEEP[access.kind], setting.control)
    local other = sweep.other(widget, old)
    assert(other ~= nil and old ~= nil and other ~= old, "no alternative for " .. setting.control)
    return { key = key, old = old, other = other, get = access.get, set = access.set }
end
local function PutBar(profile, scope, row, value)
    local key = row.key
    local entry = scope and profile[scope] or (key:find("^barOutline") and not row.group or key == "slantedBarDirection")
        and profile.bars or profile.general
    local function Put(field, raw)
        entry[field] = raw
        if scope and field ~= "slantedBarDirection" then
            entry.barStyle = entry.barStyle or {}
            entry.barStyle[field] = true
        end
    end
    if type(value) == "table" then
        for i, channel in ipairs({ "R", "G", "B" }) do Put(key .. channel, value[i]) end
    elseif key == "hlPrioOrder" then
        local order = {}
        for item in value:gmatch("[^,]+") do order[#order + 1] = item end
        Put(key, order)
    elseif key == "hlPrioEnabled" and not scope then Put(key, value and 1 or 0)
    elseif key:find("GlossStrength$") then Put(key, value / 100)
    elseif key == "slantedBarDirection" and value == "DEFAULT" then
        if scope then entry[key] = nil else entry[key] = "LEFT_UP" end
    else
        Put(key, value)
        if key == "enableAbsorbBar" then Put("absorbTextMode", value and 2 or 1) end
        if key == "highlightBorderThickness" then Put("hlAggroSize", value) end
        if row.direction then Put(key:gsub("Up$", "Right"), true) end
    end
end
local function ExerciseBars(scope, rows)
    local src = scope == "target" and "player" or "target"
    local saved = M.DeepCopy(DB)
    local function Shared(which)
        for _, row in ipairs(rows) do PutBar(DB, nil, row, row[which]) end
    end
    local function Write(which)
        for _, row in ipairs(rows) do row.set(row[which]) end
    end
    -- Independently pin every expected value in the reference spec, including companion fields and menu conversions.
    local function Verify(step, which, explicit, grouped)
        local expected = M.DeepCopy(DB)
        for _, row in ipairs(rows) do
            local key, want = row.key, row[which]
            if grouped and row.group then want = row[grouped] end
            if key == "slantedBarDirection" and not explicit then want = "DEFAULT" end
            local got = row.get()
            local name = scope .. " " .. step .. " " .. key
            Check(Same(got, want), name .. " menu reads " .. tostring(got) .. " instead of " .. tostring(want))
            PutBar(expected, scope, row, want)
            local field = type(want) == "table" and key .. "R" or key
            if key ~= "slantedBarDirection" then
                Check(UF.BarKeyOwned(DB[scope], field) == (explicit or grouped ~= nil and row.group == true), name .. " ownership")
            end
        end
        Check(Same(Compiled(DB, scope), Compiled(expected, scope)), scope .. " " .. step .. " drawing differs from the menu")
    end
    local function Change(which)
        M.RunWithHistory("Bar rows", "test:bars", function() Write(which) end)
    end
    local frame = DB[scope]
    frame.barStyle, frame.hlOverride, frame.slantedBarDirection = nil, nil, nil
    Shared("old")
    M.ClearHistory()
    Verify("initial", "old", false)
    Change("other")
    Verify("set", "other", true)
    Change("old")
    Verify("back", "old", false, "old")
    assert(M.Undo())
    Verify("undo back", "other", true)
    assert(M.Redo())
    Verify("redo back", "old", false, "old")
    Shared("other")
    Verify("later shared", "other", false, "old")
    Shared("old")
    Write("other")
    Verify("second set", "other", true)
    Write("old")
    Verify("second back", "old", false, "old")
    for _, row in ipairs(rows) do PutBar(DB, src, row, row.other) end
    local copy = M.DeepCopy(health)
    copy.size = true
    M.ClearHistory()
    assert(M.CopyPlan.Run({ { src, scope } }, copy, "Copy bars") == 1)
    Verify("copy", "other", true)
    assert(M.Undo())
    Verify("undo copy", "old", false, "old")
    assert(M.Redo())
    Verify("redo copy", "other", true)
    Write("old")
    Verify("copied back", "old", true)
    Shared("other")
    Verify("copied choice", "old", true)
    Shared("old")
    for _, row in ipairs(rows) do PutBar(DB, scope, row, row.other) end
    frame.barStyle, frame.hlOverride, frame.gradientOverride, frame.gradientOverrideVersion = nil, true, true, nil
    GB.ScopeSetOverride(scope, "hlOverride", false)
    frame.slantedBarDirection = nil
    Verify("saved off", "old", false)
    Write("other")
    GB.ScopeSetOverride(scope, "hlOverride", true)
    Verify("saved on", "other", true)
    Write("old")
    Verify("restored edit", "old", true)
    Shared("other")
    Verify("saved edit", "old", true)
    for key in pairs(DB) do DB[key] = saved[key] end
    for key, value in pairs(saved) do DB[key] = value end
    GF.InvalidateConfCache(true)
    M.ClearHistory()
end
-- Drag the second item onto the first through the real list, including its scope and history callbacks.
local function ExerciseBarOwnership(scope)
    local saved, invoke = M.DeepCopy(DB), M.EditorSpecs.Bars.Invoker(scope)
    local frame, general = DB[scope], DB.general
    local source = scope == "target" and "player" or "target"
    local function Draw() return Compiled(DB, scope) end
    local function Gloss(on) invoke(GB.BarScopeSet, "healthGlossEnabled", on, nil, true, false) end
    local function CheckGloss(want, step)
        Check(Draw().health.barGloss.enabled == want and invoke(GB.BarScopeGet, "healthGlossEnabled", false) == want, scope .. " " .. step)
    end
    frame.barStyle, frame.healthGlossEnabled, general.healthGlossEnabled = nil, nil, false
    GB.ScopeSetOverride(scope, "hlOverride", true)
    Gloss(true)
    CheckGloss(true, "missing saved gloss on")
    Gloss(false)
    CheckGloss(false, "missing saved gloss back")
    general.healthGlossEnabled = true
    CheckGloss(true, "empty saved style blocked shared gloss")
    GB.ScopeSetOverride(scope, "hlOverride", false)
    CheckGloss(true, "disabled empty style blocked shared gloss")

    local function Height(value) invoke(GB.BarScopeSet, "absorbBarHeight", value, nil, true, 0) end
    local function CheckHeight(want, step)
        Check(Draw().prediction.absorbHeight == want and invoke(GB.BarScopeGet, "absorbBarHeight", 0) == want, scope .. " " .. step)
    end
    general.absorbBarHeight, frame.absorbBarHeight = 0, nil
    DB[source].barStyle = { absorbBarHeight = true, healthGlossEnabled = true }
    DB[source].absorbBarHeight, DB[source].healthGlossEnabled = 24, false
    Height(6)
    Gloss(false)
    M.ClearHistory()
    assert(M.CopyPlan.Run({ { source, scope } }, health, "Copy without size") == 1)
    CheckHeight(6, "copy replaced retained height")
    CheckGloss(false, "copy missed gloss")
    Height(0)
    general.absorbBarHeight = 8
    CheckHeight(8, "copy detached retained height before undo")
    general.absorbBarHeight = 0
    Height(6)
    assert(M.Undo() and M.Redo())
    CheckHeight(6, "redo replaced retained height")
    Height(0)
    Gloss(true)
    CheckHeight(0, "height back after copy")
    general.absorbBarHeight, general.healthGlossEnabled = 8, false
    CheckHeight(8, "copy detached retained height")
    CheckGloss(true, "copy released replaced gloss")

    general.hlPrioEnabled, general.hlPrioOrder = 1, { "dispel", "aggro", "purge", "bossTarget" }
    frame.barStyle, frame.hlOverride, frame.hlPrioOrder, frame.highlightPrioOrder = nil, nil, nil, nil
    local list, refresh = GB.BuildHighlightOrder(env.UIParent, 0, 0, 220, invoke, function() return true end)
    local function Order(first, step)
        refresh()
        local border = Draw().border
        Check(border.prioEnabled and border.prioOrder[1] == first and list.rows[1].key == first,
            scope .. " " .. step .. " enabled=" .. tostring(border.prioEnabled) .. " drawn=" .. border.prioOrder[1] .. " list=" .. list.rows[1].key)
    end
    local function Drag()
        refresh()
        local row = list.rows[2].frame
        MW.FireScript(row, "OnDragStart")
        local center = row.GetCenter
        row.GetCenter = function() return 0, (list:GetTop() or 0) - 11 end
        MW.FireScript(row, "OnDragStop")
        row.GetCenter = center
    end
    Drag()
    Order("aggro", "drag")
    Drag()
    Order("dispel", "drag back")
    general.hlPrioOrder = { "purge" }
    Order("purge", "inherited order after drag")
    general.hlPrioOrder = { "dispel" }
    if M.SupportsFrameScope("party") then
        local party = DB.gf_party
        assert(party == M.GroupPage.Conf("party"))
        party.hlOverride, party.barStyle, party.hlPrioOrder = true, nil, nil
        party.highlightPrioOrder, party.hlPrioEnabled = { "Aggro", "Dispel" }, true
        -- Local legacy names must win over the modern All frames keys, just as on the drawn group.
        local groupInvoke = M.EditorSpecs.Bars.Invoker("gf_party")
        local saved = party.highlightPrioEnabled
        party.hlPrioEnabled, party.highlightPrioEnabled = nil, false
        local enabled, expected = UF.CompileBorderPriority(party, general)
        assert(not enabled and expected[1] == "aggro")
        assert(groupInvoke(GB.HighlightPriorityEnabled) == enabled, "Party switch shows All frames instead of its own priority")
        assert(groupInvoke(GB.PriorityOrder)[1] == expected[1], "Party order shows All frames instead of its own priority")
        party.hlPrioEnabled, party.highlightPrioEnabled = true, saved
        assert(M.CopyPlan.Run({ { "party", scope } }, health, "Copy old order") == 1)
        if M.EditorSpecs.HiddenOn(scope)["menu2.opt.bars.global.highlight.priority.order.order"] then
            -- Target of Target and Focus Target draw no highlight border to rank, so a copy leaves the order out.
            Check(not UF.BarKeyOwned(frame, "highlightPrioOrder"), scope .. " got the order of borders it never draws")
        else
            Check(not frame.hlOverride and frame.highlightPrioOrder and UF.BarKeyOwned(frame, "highlightPrioOrder"), scope .. " missing alias")
            Order("aggro", "copied alias")
            Drag()
            Order("dispel", "drag over copied alias")
            general.hlPrioOrder = { "purge" }
            Order("dispel", "explicit order after drag")
        end
    end
    list:Hide()
    for _, kind in ipairs({ "health", "power" }) do
        local prefix = kind == "health" and "gradientDir" or "powerGradientDir"
        local enabled = kind == "health" and "enableGradient" or "enablePowerGradient"
        frame.barStyle, frame.hlOverride, general[enabled] = nil, nil, true
        for _, suffix in ipairs({ "Left", "Right", "Up", "Down" }) do general[prefix .. suffix] = suffix == "Right" end
        local function Toggle(dir) invoke(GB.ToggleGradientDirectionForScope, kind, dir) end
        local function Directions(up, left, step)
            local drawn, menu = Draw()[kind].barGradient, invoke(GB.CurrentGradientDirectionsForScope, kind)
            Check(drawn.enabled and drawn.right and drawn.up == up and drawn.left == left and not drawn.down
                and menu.RIGHT and menu.UP == up and menu.LEFT == left and not menu.DOWN, scope .. " " .. kind .. " " .. step)
        end
        Toggle("UP")
        Toggle("LEFT")
        Toggle("UP")
        Directions(false, true, "partial return")
        general[prefix .. "Up"] = true
        Directions(false, true, "partial return lost the set")
        general[prefix .. "Up"] = false
        Toggle("LEFT")
        Directions(false, false, "full return")
        general[prefix .. "Up"] = true
        Directions(true, false, "full return blocked shared directions")
    end
    for key in pairs(DB) do DB[key] = saved[key] end
    for key, value in pairs(saved) do DB[key] = value end
    GF.InvalidateConfCache(true)
    M.ClearHistory()
end
local barRows = {}
local function CheckBarWidgets()
    local swept = 0
    for _, scope in ipairs({ "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena" }) do
        if M.SupportsFrameScope(scope) then
            local ui = Size(assert(M.EditorPilot.Open(scope), "the " .. scope .. " editor did not open"))
            local rows = {}
            barRows[scope] = rows
            for _, part in ipairs(ui.parts) do
                for _, setting in ipairs(part.settings or {}) do
                    local control = setting.control
                    if type(control) == "string" and control:find("^menu2%.opt%.bars%.") then
                        local widget = Row(ui, scope, part.key, control)
                        rows[#rows + 1] = BarRow(scope, setting, widget)
                        local action = widget._msuf2CommandAction
                        local sweep = setting.barField == "aggroOutlineMode" and modeSwitch or action and SWEEP[action.kind]
                        if sweep and widget:IsEnabled() then
                            local old = sweep.read(widget)
                            local other = sweep.other(widget, old)
                            if other ~= nil then
                                local before = M.DeepCopy(DB)
                                sweep.set(widget, other)
                                mw:RunTimers()
                                local mid = M.DeepCopy(DB)
                                sweep.set(widget, old)
                                mw:RunTimers()
                                swept = swept + 1
                                CheckHandBack(scope, control, before, mid, old)
                                -- A Dispel border turned on switches its frame's aura sensor on, which stays on (part 2 and
                                -- menu_dispel_sensor_contract_smoke.lua): the sensor keys are left out of this check.
                                if control:find("dispel", 1, true) then before.auras3 = DB.auras3 end
                                local left = Diff(before, DB, "DB")
                                Check(not left, scope .. " " .. control .. " set and set back left " .. tostring(left))
                                if left then
                                    for key in pairs(DB) do DB[key] = before[key] end
                                    for key, value in pairs(before) do DB[key] = value end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    Check(swept > 100, "the bar row sweep reached only " .. swept .. " rows")
    for _, key in ipairs({ "absorbBarTexture", "healAbsorbBarTexture", "healPredictionBarTexture",
        "highlightBorderThickness", "hlAggroSize", "hlPrioEnabled", "purgeOutlineMode" }) do
        Check(handedBack[key], "the sweep never reached " .. key)
    end
    local names = {}
    for key in pairs(handedBack) do names[#names + 1] = key end
    table.sort(names)
    print("bar keys handed back to the runtime default: " .. table.concat(names, " "))
end
CheckBarWidgets()
do
    local saved = M.DeepCopy(DB)
    -- Stage the factory fixture from part 5 before the edits below change its live source.
    assert(M.Looks.Stage("default"))
    local function Setting(scope, key)
        for _, row in ipairs(barRows[scope]) do if row.key == key then return row end end
        error("missing " .. scope .. " bar row " .. key)
    end
    local function Border(scope, key, field, initial, other, later)
        local row = Setting(scope, key)
        local function Draw() return Compiled(DB, scope).border[field] end
        Check(Draw() == initial and row.get() == initial, key .. " did not start at the inherited value")
        row.set(other)
        Check(Draw() == other, key .. " did not change")
        row.set(initial)
        Check(Draw() == initial and not UF.BarKeyOwned(DB[scope], key), key .. " kept the fallback")
        PutBar(DB, nil, row, later)
        Check(Draw() == later and row.get() == later, key .. " blocked a later All frames change")
    end
    local general = DB.general
    general.hlPrioEnabled, general.highlightPrioEnabled = nil, nil
    Border("player", "hlPrioEnabled", "prioEnabled", false, true, true)
    general.highlightBorderThickness, general.hlAggroSize, DB.bars.highlightBorderThickness = nil, nil, nil
    DB.bars.barOutlineThickness = 4
    Border("player", "highlightBorderThickness", "highlightThickness", 4, 7, 6)
    Check(not UF.BarKeyOwned(DB.player, "hlAggroSize"), "the thickness companion stayed own")
    local function PlayerBorder() return Compiled(DB, "player").border end
    general.highlightBorderThickness, general.hlAggroSize = nil, nil
    local width, highlight = Setting("player", "barOutlineThickness"), Setting("player", "highlightBorderThickness")
    width.set(0)
    Check(PlayerBorder().thickness == 0 and highlight.get() == 1, "hidden outline missed the minimum highlight thickness")
    highlight.set(4)
    Check(PlayerBorder().highlightThickness == 4, "hidden outline blocked a highlight edit")
    highlight.set(1)
    Check(not UF.BarKeyOwned(DB.player, highlight.key) and not UF.BarKeyOwned(DB.player, "hlAggroSize"),
        "hidden outline retained a highlight thickness key")
    PutBar(DB, nil, highlight, 6)
    Check(PlayerBorder().highlightThickness == 6 and highlight.get() == 6, "hidden outline blocked later All frames highlights")
    width.set(4)
    -- A frame without an own highlight thickness: its slider shows each step of the outline, so its own "+" adds to that.
    general.highlightBorderThickness, general.hlAggroSize = nil, nil
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    -- All frames is the shared case of it: Target of Target has no own value here and draws what that slider shows.
    for _, item in ipairs({ { "target", "target" }, { "party", "gf_party" }, { "all frames", "bars", "general" } }) do
        local scope, root, own = item[1], item[2], item[3] or item[2]
        if scope ~= "all frames" then DB[root].enabled = true end
        local editor = Rows.Open(mw, scope)
        editor.inspectorPanel:SetSize(380, 3000) -- both rows are painted
        editor:Layout()
        local outline = Rows.Show(mw, scope, root .. ".barOutlineThickness")
        local slider = Rows.Show(mw, scope, own .. ".highlightBorderThickness")
        local function Drawn(value)
            return scope ~= "all frames" or Compiled(DB, "targettarget").border.highlightThickness == value
        end
        for _, value in ipairs({ 5, 7 }) do
            MW.FireScript(outline, "OnValueChanged", value)
            mw:RunTimers()
            Check(DB[root].barOutlineThickness == value and slider:GetValue() == value and Drawn(value),
                scope .. " outline " .. value .. " shows as highlight " .. slider:GetValue())
        end
        slider:SetValue(9)
        MW.FireScript(slider, "OnValueChanged", 9)
        mw:RunTimers()
        Check(DB[own].highlightBorderThickness == 9 and slider:GetValue() == 9 and Drawn(9), scope .. " highlight lost its own thickness")
        general.highlightBorderThickness, general.hlAggroSize = nil, nil
    end
    general.hlAggroSize = 12
    Check(Rows.Show(mw, "all frames", "general.highlightBorderThickness"):GetValue() == Compiled(DB, "targettarget").border.highlightThickness,
        "All frames shows the legacy group thickness, which no unit frame draws")
    general.hlAggroSize = nil
    local ui = Size(assert(M.EditorPilot.Open("player")))
    local gear = Row(ui, "player", "Borders and highlights", "menu2.opt.bars.global.outline.thickness")._msuf2OutlineGear
    DB.bars.barOutlineThickness, general.useBarBorder = nil, true
    gear:Click("LeftButton")
    local outline
    for _, panel in ipairs(mw.world.widgets.frames) do
        if panel.anchor == gear and panel.rows then outline = panel.rows["core.frame.player"] end
    end
    assert(outline and outline.getWidth() == 1, "missing Player outline width fallback")
    outline.setWidth(3)
    Check(PlayerBorder().thickness == 3, "overview width did not change")
    outline.setWidth(1)
    PutBar(DB, nil, width, 5)
    Check(PlayerBorder().thickness == 5, "overview width fallback blocked later All frames outlines")
    M.CloseOutlineOverview()

    local function OverviewRow(rows, key)
        for _, row in ipairs(rows) do if row.id == "bars.player." .. key then return row end end
        error("missing Player overview row " .. key)
    end
    local layer = Setting("player", "barOutlineLayer")
    PutBar(DB, nil, layer, 0)
    layer.set(4)
    local row = OverviewRow(M.CollectLayerOverviewRows(), layer.key)
    Check(row.layer == 4 and PlayerBorder().layer == 4, "Layer Overview missed the editor change")
    M.LayerOverview.SetLayerValue(row, row.layer)
    layer.set(0)
    PutBar(DB, nil, layer, 7)
    Check(PlayerBorder().layer == 7 and layer.get() == 7, "unchanged Layer Overview entry blocked later All frames layers")
    local function OverviewEdit(key, field, collect, write, initial, other, later)
        DB.bars[key] = initial
        write(OverviewRow(collect(), key), other)
        Check(PlayerBorder()[field] == other, key .. " overview edit did not apply")
        write(OverviewRow(collect(), key), initial)
        DB.bars[key] = later
        Check(PlayerBorder()[field] == later, key .. " overview edit blocked a later All frames change")
    end
    OverviewEdit(layer.key, "layer", M.CollectLayerOverviewRows, M.LayerOverview.SetLayerValue, 0, 3, 8)
    OverviewEdit("barOutlineStrata", "strata", M.CollectFrameStrataRows, M.LayerOverview.SetStrataValue, "AUTO", "HIGH", "LOW")

    local color = Setting("player", "barOutlineColor")
    PutBar(DB, nil, color, color.old)
    color.set(color.get())
    PutBar(DB, nil, color, color.other)
    Check(PlayerBorder().r == color.other[1] and PlayerBorder().g == color.other[2], "unchanged outline color blocked All frames")
    local party, previousScope = DB.gf_party, M.editorBarsScope
    party.barStyle, party.hlOverride = { barOutlineLayer = false }, nil
    for _, item in ipairs(M.CollectLayerOverviewRows()) do
        if item.id == "bars.gf_party.barOutlineLayer" then M.LayerOverview.SetLayerValue(item, 5) end
    end
    Check(UF.ConfigScopedValue(party, DB.bars, layer.key) == 5 and not party.hlOverride,
        "group layer edit failed to override just the selected field")
    M.editorBarsScope = "gf_party"
    party.barStyle, party.hlOverride, party.barTextureOverride = nil, nil, nil
    for _, key in ipairs({ "barOutlineClassColor", "barOutlineInside" }) do
        local saved, localValue = DB.bars[key], party[key]
        DB.bars[key], party[key] = nil, nil
        GB.BarScopeSetBars(key, true, nil, true, false)
        Check(GB.BarScopeGetBars(key, false), "group outline edit failed for " .. key)
        GB.BarScopeSetBars(key, false, nil, true, false)
        DB.bars[key] = true
        Check(party[key] == nil and not (party.barStyle and party.barStyle[key]) and GB.BarScopeGetBars(key, false),
            "group outline toggle stopped inheriting " .. key)
        DB.bars[key], party[key] = saved, localValue
    end
    general.barBackgroundTexture = "shared"
    GB.SetBarBackgroundTextureForScope("shared")
    general.barBackgroundTexture = "later"
    Check(GB.BarBackgroundTextureForScope() == "later", "unchanged background texture blocked All frames")
    Check(GB.SetBarBackgroundTextureForScope("custom") and party.barBackgroundTexture == "custom" and party.barBgTexture == "custom",
        "group background edit missed a texture alias")
    M.editorBarsScope = previousScope
    local purge = Setting("target", "purgeOutlineMode")
    for _, enabled in ipairs({ false, true }) do
        general.purgeOutlineMode, general.purgeBorderEnabled, general.hlPurgeBorderEnabled = nil, nil, enabled
        local function Draw() return Compiled(DB, "target").border.purge end
        local initial, other = enabled and 1 or 0, enabled and 0 or 1
        Check(Draw() == enabled and purge.get() == initial, "Purge border missed the legacy fallback")
        purge.set(other)
        Check(Draw() ~= enabled, "Purge border did not change")
        purge.set(initial)
        Check(Draw() == enabled and not UF.BarKeyOwned(DB.target, purge.key), "Purge border kept the fallback")
        PutBar(DB, nil, purge, other)
        Check(Draw() ~= enabled and purge.get() == other, "Purge border blocked a later All frames change")
    end

    ui = Size(assert(M.EditorPilot.Open("player")))
    local function Reset(kind)
        local control = "menu2.opt.bars.global.gloss." .. kind .. ".enabled"
        for _, part in ipairs(ui.parts) do
            for _, setting in ipairs(part.settings or {}) do
                if setting.control == control then
                    local holder = Row(ui, "player", part.key, control)
                    while holder and not holder.styleDefault do holder = holder.parent end
                    assert(holder and holder.styleDefault:IsShown(), "missing reset for " .. kind)
                    holder.styleDefault:Click("LeftButton")
                    mw:RunTimers()
                    return
                end
            end
        end
        error("missing " .. control)
    end
    local hp, power = Setting("player", "healthGlossEnabled"), Setting("player", "powerGlossEnabled")
    local function Gloss(kind) return Compiled(DB, "player")[kind].barGloss.enabled end
    general.healthGlossEnabled, general.powerGlossEnabled = false, false
    hp.set(true)
    power.set(true)
    M.ClearHistory()
    Reset("health")
    Reset("power")
    Check(not Gloss("health") and not Gloss("power"), "two resets did not clear both gloss settings")
    assert(M.Undo())
    Check(not Gloss("health") and Gloss("power"), "undo did not restore just Power gloss")
    power.set(false)
    Check(not Gloss("power"), "Power gloss stayed on after undo and edit")
    PutBar(DB, nil, power, true)
    Check(Gloss("power"), "undo of the second reset blocked later All frames Power gloss")

    hp.set(true)
    M.ClearHistory()
    for i = 1, 2 do
        assert(M.Looks.Apply("default", "units"))
        Check(not Gloss("health"), "default look kept Health gloss")
        assert(M.Looks.Apply("current", "units"))
        Check(Gloss("health"), "Current look lost Health gloss")
        hp.set(false)
        Check(not Gloss("health"), "Health gloss stayed on after Current look and edit")
        PutBar(DB, nil, hp, true)
        Check(Gloss("health"), "Current look blocked later All frames Health gloss on pick " .. i)
    end
    for key in pairs(DB) do DB[key] = saved[key] end
    for key, value in pairs(saved) do DB[key] = value end
    GF.InvalidateConfCache(true)
    M.ClearHistory()
end
-- A frame's own choice made before All frames took the same value stays its own: All frames turned off again leaves it on.
do
    local GLOSS, ui, home = "menu2.opt.bars.global.gloss.health.enabled", Size(assert(M.EditorPilot.Open("player"))), nil
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings or {}) do if setting.control == GLOSS then home = part.key end end
    end
    local function Click() Row(ui, "player", assert(home, "no Health gloss row"), GLOSS):Click("LeftButton") mw:RunTimers() end
    DB.general.healthGlossEnabled = false
    Click()
    DB.general.healthGlossEnabled = true
    Click()
    Click()
    DB.general.healthGlossEnabled = false
    Check(DB.player.healthGlossEnabled == true and core.UF.BarKeyOwned(DB.player, "healthGlossEnabled"),
        "the Player gloss chosen before All frames turned it on went back to All frames")
end
-- A hand back restores what the frame held before it took the key over, and only a whole setting goes back.
do
    local GB, P, G = M.GlobalBarsParts, DB.player, DB.general
    M.editorBarsScope = "player"
    -- The Power strength handed back keeps skipping the older Health strength the frame's saved style holds.
    G.powerGradientStrength, P.hlOverride, P.gradientStrength, P.powerGradientStrength = 0.25, true, 0.8, nil
    P.barStyle = { powerGradientStrength = false }
    GB.GradientScopeSet("powerGradientStrength", 0.5)
    GB.GradientScopeSet("powerGradientStrength", 0.25)
    Check(GB.GradientScopeGet("powerGradientStrength", 0.45, "gradientStrength") == 0.25,
        "the Power strength handed back reads the older Health strength")
    Check(type(P.barStyle) == "table" and P.barStyle.powerGradientStrength == false, "the Power strength hand back lost its own mark")
    P.hlOverride, P.gradientStrength, P.barStyle = nil, nil, nil
    -- One channel of a colour never goes back alone: Player red stays red when All frames turns blue.
    G.tempMaxHealthColorR, G.tempMaxHealthColorG, G.tempMaxHealthColorB = 0, 0, 0
    for channel, value in pairs({ R = 1, G = 0, B = 0 }) do GB.BarScopeSet("tempMaxHealthColor" .. channel, value, nil, true) end
    G.tempMaxHealthColorB = 1
    Check(GB.BarScopeGet("tempMaxHealthColorR", 0) == 1 and GB.BarScopeGet("tempMaxHealthColorB", 1) == 0,
        "a Player colour lost a channel to All frames")
    -- The priority switch turned off stays off under the older All frames switch (highlightPrioEnabled = 1).
    G.hlPrioEnabled, G.highlightPrioEnabled = nil, 1
    GB.BarScopeSet("hlPrioEnabled", false, nil, true, false)
    Check(core.UF.CompileBorderPriority(P, G) == false, "the Player priority switch could not be turned off")
    G.highlightPrioEnabled = nil
    -- A saved style switched off keeps its own Aggro border Off through a borrow and hand back.
    P.hlOverride, P.aggroOutlineMode, G.aggroOutlineMode, P.barStyle = true, 0, 1, nil
    GB.ScopeSetOverride("player", "hlOverride", false)
    GB.BarScopeSet("aggroOutlineMode", 0, nil, true, 1)
    GB.BarScopeSet("aggroOutlineMode", 1, nil, true, 1)
    GB.ScopeSetOverride("player", "hlOverride", true)
    Check(P.aggroOutlineMode == 0, "the saved style lost its Aggro border Off")
    P.hlOverride, P.aggroOutlineMode = nil, nil
    -- Undo the hand-back through the real history, including its non-profile state.
    G.healthGlossEnabled, P.barStyle, P.healthGlossEnabled = false, nil, nil
    GB.BarScopeSet("healthGlossEnabled", true, nil, true, false)
    local function Off() GB.BarScopeSet("healthGlossEnabled", false, nil, true, false) end
    M.ClearHistory()
    M.RunWithHistory("Gloss", "test:gloss", Off)
    assert(M.Undo() and DB.player == P and P.healthGlossEnabled and core.UF.BarKeyOwned(P, "healthGlossEnabled"))
    Off()
    Check(not core.UF.BarKeyOwned(P, "healthGlossEnabled"), "after an undo the Player gloss no longer goes back to All frames")
    -- Redo must restore the borrow too, even when the previous hand-back removed the owner table.
    M.ClearHistory()
    M.RunWithHistory("Gloss", "test:gloss", function() GB.BarScopeSet("healthGlossEnabled", true, nil, true, false) end)
    assert(M.Undo() and M.Redo() and P.healthGlossEnabled)
    Off()
    Check(not UF.BarKeyOwned(P, "healthGlossEnabled"), "redo lost the gloss borrow")
    -- A formerly dormant style must not replace the click that returns to the shared value.
    P.healthGlossEnabled, P.hlOverride = true, true
    GB.ScopeSetOverride("player", "hlOverride", false)
    GB.BarScopeSet("healthGlossEnabled", true, nil, true, false)
    GB.ScopeSetOverride("player", "hlOverride", true)
    Off()
    Check(GB.BarScopeGet("healthGlossEnabled", false) == false, "restoring the saved style swallowed the gloss click")
    P.hlOverride, P.barStyle = nil, nil
    for _, on in ipairs({ true, false }) do
        G.hlPrioEnabled = on and 1 or 0
        GB.BarScopeSet("hlPrioEnabled", not on, nil, true, false)
        GB.BarScopeSet("hlPrioEnabled", on, nil, true, false)
        G.hlPrioEnabled = on and 0 or 1
        Check(core.UF.CompileBorderPriority(P, G) == not on, "priority stayed own after returning to " .. tostring(on))
        P.barStyle, P.hlPrioEnabled = nil, nil
    end
    -- Power also reads a shared profile that stores only the older Health strength.
    G.powerGradientStrength, G.gradientStrength = nil, 0.35
    P.powerGradientStrength = nil
    GB.GradientScopeSet("powerGradientStrength", 0.8)
    GB.GradientScopeSet("powerGradientStrength", 0.35)
    G.gradientStrength = 0.6
    Check(GB.GradientScopeGet("powerGradientStrength", 0.45, "gradientStrength") == 0.6, "Power kept the older shared strength")
    local opacity = "tempMaxHealthBackgroundOpacity"
    G[opacity] = 0.6500000357627869
    GB.BarScopeSet(opacity, 0.8, nil, true, 0.65)
    GB.BarScopeSet(opacity, 0.65, nil, true, 0.65)
    Check(not core.UF.BarKeyOwned(P, opacity), "65% left an invisible override")
    P.barStyle = nil
    GB.BarScopeSet(opacity, 0.8, nil, true, 0.65)
    G[opacity] = 0.65
    GB.BarScopeSet(opacity, 0.65, nil, true, 0.65)
    Check(not core.UF.BarKeyOwned(P, opacity), "the recorded opacity was compared exactly")
    M.editorBarsScope = "focus"
    GB.BarScopeSet("healthGlossEnabled", true, nil, true, false)
    Off()
    DB.target.barStyle, DB.target.healthGlossEnabled = { healthGlossEnabled = true }, true
    assert(M.CopyPlan.Run({ { "target", "focus" } }, health, "Copy gloss") == 1)
    Off()
    G.healthGlossEnabled = true
    Check(GB.BarScopeGet("healthGlossEnabled", false) == false, "the previous borrow released copied Focus gloss")
    -- Copy over an outstanding edit with the same value. Undo must revive only the previous borrow.
    local function Borrow()
        G.healthGlossEnabled, DB.focus.barStyle, DB.focus.healthGlossEnabled = false, nil, nil
        GB.BarScopeSet("healthGlossEnabled", true, nil, true, false)
        M.ClearHistory()
    end
    Borrow()
    assert(M.CopyPlan.Run({ { "target", "focus" } }, health, "Copy over edit") == 1)
    assert(M.Undo())
    Off()
    Check(not UF.BarKeyOwned(DB.focus, "healthGlossEnabled"), "undo copy lost the previous borrow")
    Borrow()
    assert(M.CopyPlan.Run({ { "target", "focus" } }, health, "Copy over edit") == 1)
    assert(M.Undo() and M.Redo())
    Off()
    Check(UF.BarKeyOwned(DB.focus, "healthGlossEnabled"), "redo copy revived a stale borrow")
    Borrow()
    M.GlobalPage.SetBarKeyOwner(DB.focus, "healthGlossEnabled", false)
    M.GlobalPage.SetBarKeyOwner(DB.focus, "healthGlossEnabled", true)
    Off()
    Check(UF.BarKeyOwned(DB.focus, "healthGlossEnabled"), "a field reset retained its borrow")
    Borrow()
    DB.focus = M.DeepCopy(DB.focus)
    Off()
    Check(UF.BarKeyOwned(DB.focus, "healthGlossEnabled"), "a frame reset retained its borrow")
    Borrow()
    core.ProfileRuntime.BeforeMutation()
    Off()
    Check(UF.BarKeyOwned(DB.focus, "healthGlossEnabled"), "a profile replacement retained its borrow")
    M.editorBarsScope = nil
    M.ClearHistory()
end
-- A second click gives the entire gradient direction back, even after undo and redo of the first click.
do
    local saved = M.DeepCopy(DB)
    for _, scope in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local invoke = M.EditorSpecs.Bars.Invoker(scope)
        for _, kind in ipairs({ "health", "power" }) do
            DB[scope] = {}
            local prefix = kind == "health" and "gradientDir" or "powerGradientDir"
            local function Draw() return invoke(GB.CurrentGradientDirectionsForScope, kind) end
            local function Toggle() invoke(GB.ToggleGradientDirectionForScope, kind, "UP") end
            for _, dir in ipairs({ "Left", "Right", "Up", "Down" }) do DB.general[prefix .. dir] = dir == "Right" end
            M.ClearHistory()
            M.RunWithHistory("Gradient", "test:direction", Toggle)
            Check(Draw().UP and Draw().RIGHT, scope .. " missing first direction")
            Check(M.Undo() and not Draw().UP and M.Redo() and Draw().UP, scope .. " direction history")
            Toggle()
            Check(not Draw().UP and Draw().RIGHT and not DB[scope].barStyle, scope .. " retained a direction override")
            DB.general[prefix .. "Left"] = true
            Check(Draw().LEFT, scope .. " stopped following " .. kind .. " direction")
        end
    end
    for key in pairs(DB) do DB[key] = saved[key] end
    for key, value in pairs(saved) do DB[key] = value end
    core.GF.InvalidateConfCache(true)
    M.ClearHistory()
end
-- Missing shared values still have visible defaults. Returning to them must release a new group edit only.
do
    local general = DB.general
    for _, scope in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local invoke, saved = M.EditorSpecs.Bars.Invoker(scope), DB[scope]
        for _, kind in ipairs({ "health", "power" }) do
            local function Verify(key, initial, other, setter, read)
                local old = general[key]
                general[key] = nil
                local entry = {}
                DB[scope] = entry
                local function Write(v) invoke(setter, key, v, nil, true, initial) end
                local tag = scope .. "." .. key
                Write(other)
                Check(read(entry) == other and entry[key] == other, tag .. " missed first edit")
                Write(initial)
                Check(entry[key] == nil and entry.barStyle == nil, tag .. " left an override")
                general[key] = other
                Check(read(entry) == other, tag .. " ignored a later shared edit")
                entry[key], entry.barStyle, general[key] = initial, { [key] = true }, nil
                Write(other)
                Write(initial)
                general[key] = other
                Check(read(entry) == initial and entry[key] == initial, tag .. " dropped a saved override")
                general[key] = old
            end
            local gradient = kind == "health" and "enableGradient" or "enablePowerGradient"
            Verify(gradient, false, true, GB.GradientScopeSet, function(e) return UF.ResolveBarGradient(e, general, gradient).enabled end)
            local strength = kind == "health" and "gradientStrength" or "powerGradientStrength"
            local fallback = kind == "power" and general.gradientStrength or nil
            Verify(strength, fallback or .45, .73, GB.GradientScopeSet, function(e) return UF.ResolveBarGradient(e, general, gradient).strength end)
            Verify(kind .. "GlossEnabled", false, true, GB.BarScopeSet, function(e) return UF.ResolveBarGloss(e, general, kind).enabled end)
            Verify(kind .. "GlossStrength", .5, .8, GB.BarScopeSet, function(e) return UF.ResolveBarGloss(e, general, kind).strength end)
        end
        DB[scope] = saved
    end
end
do
    local general, target = DB.general, DB.target
    local savedGeneral, savedTarget, oldScope = M.DeepCopy(general), M.DeepCopy(target), M.editorBarsScope
    local row = M.AdvancedColorsParts.GradientColorRow("health")
    general.healthBarGradientColorR, general.healthBarGradientColorG, general.healthBarGradientColorB = .3, .4, .5
    target.healthBarGradientColorR, target.healthBarGradientColorG, target.healthBarGradientColorB = nil, nil, nil
    M.editorBarsScope = "shared"
    local r, g, b = row[3].current()
    Check(r == 0 and g == 0 and b == 0, "the All frames gradient still compares against its live color instead of factory black")
    M.editorBarsScope = "target"
    r, g, b = row.get()
    Check(r == .3 and g == .4 and b == .5, "an inherited gradient row does not read the All frames color")
    r, g, b = row[3].current()
    Check(r == .3 and g == .4 and b == .5, "an inherited gradient row compares against a stale factory black")
    row.set(.2, .6, .8)
    r, g, b = row.get()
    Check(r == .2 and g == .6 and b == .8, "the own gradient color did not override All frames")
    row[3].reset()
    Check(target.healthBarGradientColorR == nil and target.healthBarGradientColorG == nil and target.healthBarGradientColorB == nil,
        "right-click reset saved a local black instead of restoring inheritance")
    r, g, b = row.get()
    Check(r == .3 and g == .4 and b == .5, "right-click reset did not return to the shared gradient color")
    M.editorBarsScope, DB.general, DB.target = oldScope, savedGeneral, savedTarget
end
-- A group's color is one choice: a pick that shares a channel with All frames owns all three, a pick that changes nothing none.
do
    local general, GF = DB.general, core.GF
    local loss = GB.TempMaxHealthColor(GB.RefreshTempMaxHealth)
    local gradient = M.AdvancedColorsParts.GradientColorRow("health")
    for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
        local scope = "gf_" .. kind
        local invoke, saved = M.EditorSpecs.Bars.Invoker(scope), DB[scope]
        for prefix, row in pairs({ tempMaxHealthColor = loss, healthBarGradientColor = gradient }) do
            local tag = scope .. "." .. prefix
            local function Share(...) for i, channel in ipairs({ "R", "G", "B" }) do general[prefix .. channel] = (select(i, ...)) end end
            local function Drawn() return table.concat({ invoke(row.get) }, "/") end
            local entry = M.DeepCopy(saved)
            DB[scope] = entry
            entry.barStyle, entry.hlOverride = nil, nil
            Share(nil, nil, nil)
            local r, g, b = 0, 0, 1
            if row == loss then r, g, b = .7, .1, .9 end
            invoke(row.set, r, g, row == loss and .1 or 0)
            Check(entry.barStyle == nil, tag .. ": selecting the unwritten default stopped inheritance")
            entry.barStyle = nil
            invoke(row.set, r, g, b)
            if row == loss then Share(0, 0, 1) else Share(1, .5, 0) end
            Check(Drawn() == table.concat({ r, g, b }, "/"), tag .. ": the picker lost an unwritten default channel")
            GF.InvalidateConfCache(true)
            GF.InvalidateCompiledSpecs(kind)
            local spec = GF.GetCompiledSpec(kind)
            local rgb = row == loss and spec.tempMaxHealth or spec.health.barGradient
            Check(rgb.r == r and rgb.g == g and rgb.b == b, tag .. ": the frame lost an unwritten default channel")
            Share(nil, nil, nil)
            entry.barStyle = nil
            local write, read = M.GlobalPage.ScopeWrite, M.GlobalPage.ScopeRead
            invoke(write, scope, "hlOverride", general, prefix .. "R", r, r)
            invoke(write, scope, "hlOverride", general, prefix .. "G", g, g)
            invoke(write, scope, "hlOverride", general, prefix .. "B", b, row == loss and .1 or 0)
            Share(1, .5, 0)
            Check(invoke(read, scope, "hlOverride", general, prefix .. "R") == r
                and invoke(read, scope, "hlOverride", general, prefix .. "G") == g
                and invoke(read, scope, "hlOverride", general, prefix .. "B") == b, tag .. ": explicit defaults lost a channel")
            GF.InvalidateConfCache(true)
            GF.InvalidateCompiledSpecs(kind)
            spec = GF.GetCompiledSpec(kind)
            rgb = row == loss and spec.tempMaxHealth or spec.health.barGradient
            Check(rgb.r == r and rgb.g == g and rgb.b == b, tag .. ": explicit defaults changed the compiled frame")
            entry.barStyle = nil
            Share(1, 0, 0)
            invoke(row.set, 1, 0, 0)
            Check(entry.barStyle == nil, tag .. ": a pick that changes nothing left All frames")
            M.ClearHistory()
            M.RunWithHistory("Color", "test:group-color", function() invoke(row.set, 1, 0.5, 0) end)
            Share(0, 0, 1)
            Check(Drawn() == "1/0.5/0", tag .. ": All frames turned the group's own color into " .. Drawn())
            if row == loss then
                general.tempMaxHealthEnabled = true
                GF.InvalidateConfCache(true)
                GF.InvalidateCompiledSpecs(kind)
                local t = GF.GetCompiledSpec(kind).tempMaxHealth
                Check(t.r == 1 and t.g == 0.5 and t.b == 0, tag .. ": the frames draw " .. table.concat({ t.r, t.g, t.b }, "/"))
                local before = loss.capture and invoke(loss.capture)
                invoke(row.set, 0, 1, 0)
                invoke(loss.restore, before)
                Check(Drawn() == "1/0.5/0", tag .. ": Cancel lost the group's own color")
            end
            Share(1, 0, 0)
            Check(M.Undo() and Drawn() == "1/0/0", tag .. ": Undo did not give the color back to All frames")
            Share(0, 0, 1)
            Check(Drawn() == "0/0/1", tag .. ": after Undo the group stopped following All frames")
        end
        DB[scope] = saved
    end
    M.ClearHistory()
end
for scope, rows in pairs(barRows) do
    assert(#rows > 30, "too few bar rows on " .. scope)
    ExerciseBars(scope, rows)
    ExerciseBarOwnership(scope)
    print(scope .. " bar rows checked: " .. #rows)
end
assert(#failures == 0, "menu option fixes smoke failed (" .. flavor .. "):\n  " .. table.concat(failures, "\n  "))
print("menu option fixes smoke passed (" .. flavor .. ")")
