-- Contract: on every unit frame with Dispel displays, every way a player turns one on leaves each effective display with a
-- working Aura sensor: its own switch (Dispel border, Dispel, Dispel Symbol), All frames, a copy, a reset to All frames,
-- undo, redo and a profile change. Looks preserve displays and sensors. Turning a display off never changes the sensor (on with both lanes off it shows
-- nothing). Usage: lua menu_dispel_sensor_contract_smoke.lua <root> [client]
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world) MW.InstallNativeUnitInputs(world) end })
local core, M, env = mw.core, mw.M, mw.env
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
mw:RunTimers()
local Model, Parts = core.MSUF_Auras3.MenuModel, M.AurasParts
local function DB() return env.MSUF_DB end
local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end

local UNITS = {}
for _, unit in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
    if M.SupportsUnitPage("uf_" .. unit) then UNITS[#UNITS + 1] = unit end
end
local function Sensor(unit) return Model.UnitEnabled(unit) == true end
local function Invariant(what)
    for _, unit in ipairs(UNITS) do
        Check(not Parts.UnitDispelRequested(unit) or Sensor(unit), what .. ": " .. unit .. " shows a Dispel display without its sensor")
    end
end
-- No Dispel display on unit (its own border Off, both icon switches off) and its sensor off with both lanes hidden.
local function Quiet(unit)
    local conf = DB()[unit]
    conf.barStyle = type(conf.barStyle) == "table" and conf.barStyle or {}
    conf.barStyle.dispelOutlineMode, conf.dispelOutlineMode = true, 0
    conf.unitDispelOverlayEnabled, conf.unitDispelSymbolEnabled = false, false
    Model.SetGroupShown(unit, "buff", false)
    Model.SetGroupShown(unit, "debuff", false)
    Model.SetUnitEnabled(unit, false)
    assert(not Parts.UnitDispelRequested(unit), unit .. " still shows a Dispel display")
end
-- unit follows the All frames border again.
local function Follow(unit)
    local conf = DB()[unit]
    if type(conf.barStyle) == "table" then conf.barStyle.dispelOutlineMode = nil end
    conf.dispelOutlineMode = nil
end

-- The editors, sized as the effects tool sizes them so the inspector lists its rows.
local function Open(scope)
    local ui = assert(M.EditorPilot.Open(scope), "the " .. scope .. " editor did not open")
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
local BORDER = "menu2.opt.bars.global.highlight.border.mode.dispel.outline.mode"
-- The Dispel border row of scope's editor, nil when the frame has none.
local function BorderRow(scope)
    local ui = Open(scope)
    local part = Part(ui, scope == "all frames" and "Outline and borders" or "Borders and highlights")
    for _, setting in ipairs(part and part.settings or {}) do
        if setting.control == BORDER then
            ui.controlRevision = (ui.controlRevision or 0) + 1
            assert(ui:Reveal(scope, part.key, setting), "the Dispel border row did not open on " .. scope)
            mw:RunTimers()
            return ui.unitEditorWidgets[(setting.revealAs or setting).key], ui
        end
    end
end
local function Pick(widget, value)
    widget:Click("LeftButton")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == widget and row._msuf2Value == value and row:IsVisible() then row:Click("LeftButton") mw:RunTimers() return end
    end
    error("the dropdown lists no " .. tostring(value))
end
local function SetAllFrames(value)
    Pick(assert(BorderRow("all frames"), "All frames has no Dispel border row"), value)
end

SetAllFrames(0)
for _, unit in ipairs(UNITS) do Quiet(unit) end
for _, unit in ipairs(UNITS) do
    -- Its own Dispel border; turning it off again leaves the sensor on.
    local row, ui = BorderRow(unit)
    if row then
        Quiet(unit)
        Pick(row, 1)
        Invariant(unit .. " Dispel border on")
        Pick(BorderRow(unit), 0)
        Check(Sensor(unit), unit .. " Dispel border off changed the sensor")
        -- Undo of the off step brings the border back; undo and redo of the on step (from a quiet frame) carry the sensor.
        assert(M.Undo(), unit .. " Dispel border off has no undo step")
        mw:RunTimers()
        Invariant(unit .. " undo of the Dispel border off")
        Quiet(unit)
        Pick(BorderRow(unit), 1)
        assert(M.Undo(), unit .. " Dispel border on has no undo step")
        mw:RunTimers()
        assert(M.Redo(), unit .. " Dispel border on has no redo step")
        mw:RunTimers()
        Invariant(unit .. " redo of the Dispel border on")
        -- Reset to All frames while All frames shows the border.
        Quiet(unit)
        SetAllFrames(1)
        Quiet(unit)
        local holder = BorderRow(unit)
        while holder and not holder.styleDefault do holder = holder.parent end
        assert(holder and holder.styleDefault:IsShown(), unit .. " Dispel border shows no All frames link")
        holder.styleDefault:Click("LeftButton")
        mw:RunTimers()
        Invariant(unit .. " Use All frames")
        SetAllFrames(0)
        Quiet(unit)
        -- All frames on, the frame following it.
        Follow(unit)
        SetAllFrames(1)
        Invariant(unit .. " All frames Dispel border on")
        SetAllFrames(0)
    end
    -- The Dispel and Dispel Symbol switches.
    ui = Open(unit)
    for _, key in ipairs({ "Dispel", "Dispel Symbol" }) do
        local part = Part(ui, key)
        Quiet(unit)
        -- A frame whose switch writes nothing (no such display there) shows none.
        if part and ui.mod.adapter.SetPresence(part, unit, true) then
            mw:RunTimers()
            Invariant(unit .. " " .. key .. " on")
            ui.mod.adapter.SetPresence(part, unit, false)
            mw:RunTimers()
            Check(Sensor(unit), unit .. " " .. key .. " off changed the sensor")
        end
        Invariant(unit .. " " .. key .. " switch")
    end
    Quiet(unit)
end

-- All frames shows the border and every quiet frame follows it again: the page's reset, then each frame's saved bar style off.
local function Lanes(what)
    for _, unit in ipairs(UNITS) do
        for _, lane in ipairs({ "buff", "debuff" }) do
            Check(not Parts.UnitLaneShown(unit, lane), what .. ": " .. unit .. " shows its " .. lane .. " icons")
        end
    end
end
SetAllFrames(1)
for _, unit in ipairs(UNITS) do Quiet(unit) end
M.SyncExternalHistoryState()
local defaults = Open("all frames")
local prompt, accept = M.ShowPrompt, nil
M.ShowPrompt = function(_, spec) accept = spec.onAccept end
defaults.mod.adapter.HeaderAction("all frames", defaults).click()
M.ShowPrompt = prompt
assert(accept and accept(), "Reset bars and fonts did not run")
mw:RunTimers()
for _, unit in ipairs(UNITS) do Check(Parts.UnitDispelRequested(unit), "Reset bars and fonts left the own border of " .. unit) end
Invariant("Reset bars and fonts")
Lanes("Reset bars and fonts")
if core.Client.IsRetail then
    core.MSUF_Auras3.InvalidateUnitRuntimeConfig("focus")
    local compiled = core.MSUF_Auras3.ResolveUnitFrameConfig("focus", core.UF.Config.CompileSpec("focus", {}, false))
    Check(compiled.sensors and compiled.sensors.dispelBorder, "Reset bars and fonts: the focus aura config watches no Dispel border")
end
assert(M.Undo(), "Reset bars and fonts has no undo step")
mw:RunTimers()
for _, unit in ipairs(UNITS) do
    Check(not Parts.UnitDispelRequested(unit) and not Sensor(unit), "undo of Reset bars and fonts left the border or sensor of " .. unit)
end
assert(M.Redo(), "Reset bars and fonts has no redo step")
mw:RunTimers()
Invariant("redo of Reset bars and fonts")
for _, unit in ipairs(UNITS) do Quiet(unit) end
for _, unit in ipairs(UNITS) do
    DB()[unit].barStyle, DB()[unit].hlOverride = nil, true
    local ui = Open(unit)
    for _, setting in ipairs(Part(ui, "Health").settings) do
        if setting.control == "menu2.opt.bars.global.scope.override.enabled" then
            assert(ui:Reveal(unit, "Health", setting), "Use saved bar style did not open on " .. unit)
            mw:RunTimers()
            ui.unitEditorWidgets[(setting.revealAs or setting).key]:Click("LeftButton")
            mw:RunTimers()
        end
    end
    Check(Parts.UnitDispelRequested(unit), unit .. " keeps its border with the saved bar style off")
    Invariant(unit .. " saved bar style off")
    Quiet(unit)
end
Lanes("saved bar style off")
SetAllFrames(0)
for _, unit in ipairs(UNITS) do Quiet(unit) end

-- Copies: a Health bar that brings a Dispel border, and Buffs and debuffs of a frame without a sensor onto one with a border.
local Plan = M.CopyPlan
local function Only(id)
    local manual, chip = {}, nil
    for _, item in ipairs(Plan.CHIPS) do
        manual[item.id] = item.id == id
        if item.id == id then chip = item end
    end
    return manual, chip
end
for _, dst in ipairs(UNITS) do
    for _, src in ipairs(UNITS) do
        local health, healthChip = Only("health")
        local auras, aurasChip = Only("auras")
        if src ~= dst and Plan.Offers(src, dst, healthChip) then
            Quiet(dst)
            -- The source shows the All frames border with its sensor, as the menu leaves it.
            Follow(src)
            DB().general.dispelOutlineMode = 1
            Model.SetUnitEnabled(src, true)
            Plan.Begin()
            Plan.Run({ { src, dst } }, health, "Copy test")
            mw:RunTimers()
            Invariant("Health bar copy " .. src .. " > " .. dst)
            DB().general.dispelOutlineMode = 0
            Quiet(src)
        end
        if src ~= dst and Plan.Offers(src, dst, aurasChip) then
            Quiet(src)
            Quiet(dst)
            DB()[dst].dispelOutlineMode = 1
            Model.SetUnitEnabled(dst, true)
            Plan.Begin()
            Plan.Run({ { src, dst } }, auras, "Copy test")
            mw:RunTimers()
            Invariant("Buffs and debuffs copy " .. src .. " > " .. dst)
        end
    end
end
for _, unit in ipairs(UNITS) do Quiet(unit) end

-- A look with different Dispel borders must leave every display and sensor alone.
local factory = M.DeepCopy(env.MSUF_DB)
for _, unit in ipairs(UNITS) do factory[unit].dispelOutlineMode = 1 end
factory.player.showName = not DB().player.showName
core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(factory) end
-- Start with the aura master off and verify both directions of the look change.
Model.EnsureDB().enabled = false
local Looks = M.Looks
local looked = Looks.Apply("default", "units")
mw:RunTimers()
Check(looked and DB().player.showName == factory.player.showName, "the Default look did not change the name switch")
for _, unit in ipairs(UNITS) do
    Check(not Parts.UnitDispelRequested(unit), "the Default look turned on a Dispel display for " .. unit)
end
Invariant("Default look")
local function SensorLeft()
    local now, saved = Parts.SensorPaths(), Parts.SensorPaths(Looks.Before().auras3)
    for _, side in ipairs({ now, saved }) do
        for path in pairs(side) do if now[path] ~= saved[path] then return path end end
    end
end
Check(not SensorLeft(), "the Default look changed a sensor key")
Looks.Merge(M.EnsureDB(), Looks.Before(), false)
Check(Looks.Apply("current", "units"), "Current look refused with no look setting left to put back")
mw:RunTimers()
local left = SensorLeft()
Check(not left, "Current look left the sensor key " .. tostring(left))
Looks.Apply("default", "units")
mw:RunTimers()
Parts.SetUnitLaneShown({ refreshers = {} }, "target", "buff", true)
Looks.Apply("current", "units")
mw:RunTimers()
Check(Parts.UnitLaneShown("target", "buff") == true, "Current look hid the Target buffs turned on after the look")
Invariant("Current look")
for _, unit in ipairs(UNITS) do Quiet(unit) end
-- A profile change: the profile the menu set up keeps each display with its sensor after a switch away and back.
local name = env.MSUF_ActiveProfile
for _, unit in ipairs(UNITS) do Quiet(unit) end
local row = BorderRow("focus")
if row then Pick(row, 1) end
-- The test world has no factory profile: the new profile starts as a copy of this one.
core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end
local created, why = env.MSUF_CreateProfile("Sensor contract")
assert(created, "the second profile was not created: " .. tostring(why))
assert(env.MSUF_SwitchProfile("Sensor contract"), "the switch to the second profile failed")
mw:RunTimers()
assert(env.MSUF_SwitchProfile(name), "the switch back failed")
mw:RunTimers()
Invariant("profile switch")

-- A frame the player did not touch keeps what it showed before the looks: with the aura master off then, Current look leaves
-- the Target buffs hidden although Player buffs turned on since keep the master on. The look leaves the Target border off.
-- The other profile starts a new look session: its Current look is the profile as set up here.
assert(env.MSUF_SwitchProfile("Sensor contract"), "the switch to the second profile failed")
mw:RunTimers()
for _, unit in ipairs(UNITS) do Quiet(unit) end
local CTX = { refreshers = {} }
factory.target.dispelOutlineMode = 0
core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(factory) end
Model.SetUnitEnabled("target", true)
Model.SetGroupShown("target", "buff", true)
Model.EnsureDB().enabled = false
Looks.Apply("default", "units")
mw:RunTimers()
Parts.SetUnitLaneShown(CTX, "player", "buff", true)
Looks.Apply("current", "units")
mw:RunTimers()
Check(Parts.UnitLaneShown("player", "buff"), "Current look hid the Player buffs turned on after the look")
Check(not Parts.UnitLaneShown("target", "buff"), "Current look showed the Target buffs the aura master hid before the looks")
for _, unit in ipairs(UNITS) do Quiet(unit) end
-- Each Boss member has its own lanes: Boss 2 buffs on while Boss 1 buffs are hidden are saved off too when the master goes on.
if Model.UnitSupported("boss") and M.SupportsUnitPage("uf_boss") then
    Model.SetUnitEnabled("boss", true)
    Model.SetGroupShown("boss", "buff", true)
    local pu = Model.EnsureDB().perUnit.boss1
    local layout = type(pu.layoutShared) == "table" and pu.layoutShared.showBuffs ~= nil and pu.layoutShared or pu.layout
    layout.showBuffs = false
    Model.EnsureDB().enabled = false
    assert(not Model.GroupShown("boss1", "buff") and Model.GroupShown("boss2", "buff"), "the Boss members did not take their own lanes")
    Parts.SetUnitLaneShown(CTX, "player", "buff", true)
    mw:RunTimers()
    Check(not Parts.UnitLaneShown("boss2", "buff"), "turning on Player buffs showed the Boss 2 buffs the aura master hid")
    for _, unit in ipairs(UNITS) do Quiet(unit) end
end


assert(#failures == 0, "Dispel sensor contract failed (" .. flavor .. "):\n  " .. table.concat(failures, "\n  "))
print("Dispel sensor contract passed (" .. flavor .. "): " .. #UNITS .. " frames")
