-- A Druid form controls bar art and text independently, including the shaped outline.
local root, flavor = assert(arg[1]):gsub("\\", "/"), assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local CP, build, config, driver, mana
local MANA, ENERGY, COMBO = 0, 3, 4
local primary, form, now = ENERGY, 1, 1000
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    h.env.UnitClass = function() return "Druid", "DRUID", 11 end
    h.env.GetShapeshiftFormID = function() return form end
    if flavor == "Forever" then
        h.env.Enum = setmetatable({ PowerType = { Mana = MANA, Rage = 1, Energy = ENERGY, ComboPoints = COMBO } },
            { __index = h.env.Enum })
        h.env.UnitPowerMax = function(_, power) return power == COMBO and 5 or 100 end
        h.env.UnitPower = function(_, power) return power == COMBO and 3 or 50 end
        h.env.GetComboPoints = function() return 3 end
        h.env.GetTime = function() return now end
        h.env.UnitPowerType = function() return primary end
    end
    local load = h.world.LoadFile
    function h.world:LoadFile(path, addon, ns)
        if path:match("/MSUF_CP_Controller%.lua$") then
            local builders = ns.CPFactoryShared.Core.builders
            local events = builders.CONTROLLER_EVENTS
            builders.CONTROLLER_EVENTS = function(env)
                driver, mana = env.eventFrame, env.AM
                return events(env)
            end
            local original = builders.BUILD
            builders.BUILD = function(env)
                CP, config = env.CP, env._cpDB
                build = original(env)
                return build
            end
        end
        return load(self, path, addon, ns)
    end
end })
local bars = h.UF.Config.GetDB().bars
bars.roundedFramesEnabled, bars.roundedClassResources = true, true
bars.classPowerShape = "BAR"
bars.classPowerOutline = 2
assert(build and CP and config, "production class resource builder did not load")
config.bars = bars
build.CP_Create(h.env.UIParent)
build.CP_EnsureMainText()
CP.currentMax = 5
local apply = h.core.Require("MSUF_ClassPower_ApplyRoundedSurface", "class resource test")
assert(apply(true), "rounded class resources did not activate")
local outline = assert(CP._msufRCPOutlineHost, "rounded outline was not built")
assert(outline:IsShown() and CP._msufRCPOutlineEdge:IsShown(), "expected visible rounded outline")

local function EffectiveAlpha(frame)
    local alpha = 1
    while frame do
        alpha = alpha * frame:GetAlpha()
        if frame:IsIgnoringParentAlpha() then break end
        frame = frame:GetParent()
    end
    return alpha
end

local function Check(mode, barAlpha, textAlpha, label)
    bars.classPowerCatVisibility = mode
    CP.RefreshDruidFormVisibility(false)
    assert(EffectiveAlpha(CP.druidVisual) == barAlpha, label .. " ignored bar alpha")
    assert(EffectiveAlpha(CP.textFrame) == textAlpha, label .. " ignored text alpha")
    assert(EffectiveAlpha(CP._msufRCPOutlineEdge) == barAlpha, label .. " left the outline at the wrong alpha")
end
Check(1, 1, 1, "show bar and text")
Check(2, 0, 1, "hide bar")
Check(3, 1, 0, "hide text")
Check(4, 0, 0, "hide bar and text")
Check(1, 1, 1, "restore both")
print("PASS " .. flavor .. " Druid class resource form visibility with a rounded outline")

-- WoW Forever: the opt-in per-form arrangement of the existing surfaces.
local provider = h.core.CPClient
if flavor ~= "Forever" then
    assert(not (provider and provider.CreateDruidFormStack), "the form arrangement must stay Forever-only")
    CP.RefreshDruidFormStack("all", false)
    assert(not CP.formStack, "a non-Forever client built a form arrangement")
    return
end
local env = h.env
local player = env.CreateFrame("Frame", nil, env.UIParent)
player:SetSize(200, 40)
player:SetPoint("CENTER")
local bar = env.CreateFrame("StatusBar", nil, player)
bar:SetSize(180, 6)
bar:SetPoint("TOP", player, "BOTTOM", 3, -4)
bar._msufDetached, player.targetPowerBar = true, bar
local classBox = env.CreateFrame("Frame", nil, player)
classBox:SetSize(160, 4)
classBox:SetPoint("BOTTOM", player, "TOP", 0, 12)
local manaBox = env.CreateFrame("Frame", nil, player)
manaBox:SetPoint("TOPLEFT", player, "BOTTOMLEFT", 2, -30)
manaBox:SetPoint("TOPRIGHT", player, "BOTTOMRIGHT", -2, -30)
manaBox:SetHeight(4)
local fakeCP, fakeAM = { container = classBox, visible = true }, { container = manaBox, visible = true }
local powerHidden
local stack = assert(provider.CreateDruidFormStack({ CP = fakeCP, AM = fakeAM,
    GetPlayerFrame = function() return player end, SetPowerHidden = function(value) powerHidden = value end }),
    "a Druid got no form arrangement")
local function At(frame, point, y)
    local p, relative, relativePoint, x, offset = frame:GetPoint(1)
    return frame:GetNumPoints() == 1 and p == point and relative == player and relativePoint == "BOTTOM"
        and x == 3 and math.abs(offset - y) < 1e-6
end
local function Own()
    local p1, r1, rp1, x1, y1 = classBox:GetPoint(1)
    local p2, r2, rp2, x2, y2 = manaBox:GetPoint(2)
    return classBox:GetNumPoints() == 1 and p1 == "BOTTOM" and r1 == player and rp1 == "TOP" and x1 == 0 and y1 == 12
        and manaBox:GetNumPoints() == 2 and p2 == "TOPRIGHT" and rp2 == "BOTTOMRIGHT" and x2 == -2 and y2 == -30
end
bars.druidFormResourceLayout = nil
stack.Apply("all", false)
assert(Own() and powerHidden == false and not fakeCP.formClassHidden, "an old profile changed its resource placement")
bars.druidFormResourceLayout = true
local manaWidth = manaBox:GetWidth()
form, primary = nil, ENERGY
stack.Apply("all", false)
assert(At(classBox, "TOP", -12) and At(manaBox, "TOP", -18), "missing form ID lost the active Energy layout")
primary = MANA
stack.Apply(nil, false)
assert(Own(), "caster without a form kept the Cat arrangement")
form, primary = 1, ENERGY
stack.Apply("all", false)
assert(At(classBox, "TOP", -12) and At(manaBox, "TOP", -18) and powerHidden == false,
    "the default Cat Form order is Energy, combo points, Mana")
assert(classBox:GetWidth() == 160 and manaBox:GetWidth() == manaWidth, "the arrangement changed a bar's width")
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2 = "class", "power"
stack.Apply(nil, false)
assert(At(classBox, "BOTTOM", -2) and At(manaBox, "TOP", -12), "combo points above Energy were not stacked")
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2, bars.druidCatResourceOrder3 = "mana", "none", "power"
stack.Apply(nil, false)
assert(fakeCP.formClassHidden and At(manaBox, "BOTTOM", -2) and classBox:GetPoint(1) == "BOTTOM"
    and select(5, classBox:GetPoint(1)) == 12, "a left-out Class Resource kept a slot or lost its own place")
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2, bars.druidCatResourceOrder3 = "class", "class", "mana"
stack.Apply(nil, false)
assert(powerHidden == true and At(classBox, "TOP", -4) and At(manaBox, "TOP", -10),
    "a Cat Form without Energy must hide Player Power and take its place, once per surface")
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2, bars.druidCatResourceOrder3 = nil, nil, nil
-- Automatic form changes, also in combat: plain child frames only.
h.widgets:SetCombat(true)
form = 5
bars.druidBearResourceOrder1, bars.druidBearResourceOrder2 = "mana", "power"
stack.Apply(nil, false)
assert(powerHidden == false and fakeCP.formClassHidden and At(manaBox, "BOTTOM", -2),
    "Bear Form shows Rage and Mana in its own order")
bars.druidBearResourceOrder1 = "none"
stack.Apply(nil, false)
assert(not manaBox:IsShown(), "a left-out Mana bar stayed visible")
form = 0
stack.Apply(nil, false)
h.widgets:SetCombat(false)
assert(Own() and manaBox:IsShown() and powerHidden == false and not fakeCP.formClassHidden,
    "leaving the form did not restore the owners' anchors and visibility")
bars.druidBearResourceOrder1, bars.druidBearResourceOrder2 = nil, nil
form = 1
stack.Apply(nil, false)
assert(At(classBox, "TOP", -12))
stack.Apply(nil, true)
assert(Own(), "Edit Mode must show the owners' own placement")
local db = h.UF.Config.GetDB()
db.player = db.player or {}
form = 1
db.player.detachedPowerBarAnchorToClassPower = true
stack.Apply(nil, false)
assert(Own() and powerHidden == false, "Player Power anchored to the Class Resource must keep the owners' anchors")
db.player.detachedPowerBarAnchorToClassPower = nil
-- A full refresh re-anchors the owners; the arrangement replaces their new places.
stack.Apply(nil, false)
manaBox:ClearAllPoints()
manaBox:SetPoint("TOPLEFT", player, "BOTTOMLEFT", 2, -40)
manaBox:SetPoint("TOPRIGHT", player, "BOTTOMRIGHT", -2, -40)
classBox:ClearAllPoints()
classBox:SetPoint("BOTTOM", player, "TOP", 0, 12)
stack.Apply("all", false)
form = 0
stack.Apply(nil, false)
assert(select(5, manaBox:GetPoint(2)) == -40, "restore used an anchor from before the owner's relayout")
-- A container promoted into a protected anchor family keeps its geometry in
-- combat: the restore waits for PLAYER_REGEN_ENABLED, plain children still move.
form = 1
stack.Apply(nil, false)
assert(At(classBox, "TOP", -12) and At(manaBox, "TOP", -18))
local promoted = false
function classBox:IsProtected() return promoted end
local function Guard(name)
    local write = classBox[name]
    classBox[name] = function(self, ...)
        assert(not (promoted and env.InCombatLockdown()), "protected form-stack geometry was written in combat: " .. name)
        return write(self, ...)
    end
end
Guard("ClearAllPoints") Guard("SetPoint") Guard("SetWidth")
h:EnterCombat()
promoted = true
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2 = "mana", "power"
stack.Apply(nil, false)
assert(At(classBox, "TOP", -12) and At(manaBox, "BOTTOM", -2) and stack.pending,
    "a promoted container moved in combat or a plain child stopped rearranging")
bars.druidFormResourceLayout = nil
stack.Apply(nil, false)
assert(At(classBox, "TOP", -12) and stack.pending, "a promoted restore ran during combat")
assert(select(5, manaBox:GetPoint(2)) == -40, "the plain child did not restore during combat")
h:LeaveCombat()
local cp1, cr1, crp1, cx1, cy1 = classBox:GetPoint(1)
assert(classBox:GetNumPoints() == 1 and cp1 == "BOTTOM" and cr1 == player and crp1 == "TOP" and cx1 == 0 and cy1 == 12
    and not stack.pending, "PLAYER_REGEN_ENABLED did not resume the deferred restore")
promoted = false
classBox.ClearAllPoints, classBox.SetPoint, classBox.SetWidth, classBox.IsProtected = nil, nil, nil, nil
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2 = nil, nil
bars.druidFormResourceLayout = nil

-- A promoted Alternative Mana container rejects Show/Hide in combat as well:
-- both wait for PLAYER_REGEN_ENABLED, which applies the then-current choice.
bars.druidFormResourceLayout = true
stack.Apply(nil, false)
assert(manaBox:IsShown() and At(manaBox, "TOP", -18))
local manaPromoted = false
function manaBox:IsProtected() return manaPromoted end
for _, name in ipairs({ "Show", "Hide", "ClearAllPoints", "SetPoint", "SetWidth" }) do
    local write = manaBox[name]
    manaBox[name] = function(self, ...)
        assert(not (manaPromoted and env.InCombatLockdown()), "protected Mana container changed in combat: " .. name)
        return write(self, ...)
    end
end
h:EnterCombat()
manaPromoted = true
bars.druidCatResourceOrder3 = "none"
stack.Apply(nil, false)
assert(manaBox:IsShown() and stack.pending, "a promoted Mana container was hidden in combat")
h:LeaveCombat()
assert(not manaBox:IsShown() and not stack.pending, "the deferred Mana hide did not run after combat")
h:EnterCombat()
bars.druidFormResourceLayout = nil
stack.Apply(nil, false)
assert(not manaBox:IsShown() and stack.pending, "a promoted Mana container was shown in combat")
h:LeaveCombat()
assert(manaBox:IsShown() and select(5, manaBox:GetPoint(2)) == -40 and not stack.pending,
    "leaving combat did not restore the Mana container's visibility and anchor")
manaPromoted = false
for _, name in ipairs({ "Show", "Hide", "ClearAllPoints", "SetPoint", "SetWidth", "IsProtected" }) do manaBox[name] = nil end
bars.druidCatResourceOrder3 = nil

-- The Player Power alpha lane composes the form request with the OOC sync.
local calls = {}
local sync = h.UF.SetPlayerPowerClassResourceHidden
h.UF.SetPlayerPowerClassResourceHidden = function(_, hidden) calls[#calls + 1] = hidden end
h.UF.frames.player = h.UF.frames.player or player
CP.SetFormPlayerPowerHidden(true)
CP.SetFormPlayerPowerHidden(true)
CP.SetFormPlayerPowerHidden(false)
h.UF.SetPlayerPowerClassResourceHidden = sync
assert(#calls == 2 and calls[1] == true and calls[2] == false, "the form request did not drive the Player Power lane once")
print("PASS Forever Druid form arrangement: opt-in order, assignment, combat form changes, Edit Mode and restore")

-- /cancelform can hide the last resource before a rapid return to Cat Form.
-- The shapeshift notification can still see mana. Deliver only subscribed events.
local function Fire(event, unit)
    now = now + 1
    if driver.events[event] then driver.scripts.OnEvent(driver, event, unit) end
end
local function Switch(combo, hp)
    bars.showClassPower, bars.showAltMana, bars.playerHPBarEnabled = combo, not combo, hp
    form, primary = 1, ENERGY
    CP.RefreshPublic()
    assert((combo and CP.visible) or (not combo and mana.visible), "Cat Form did not show resources")
    form, primary = nil, MANA
    Fire("UNIT_DISPLAYPOWER", "player")
    assert(not CP.visible and not mana.visible and not driver.events.UNIT_POWER_FREQUENT, "caster form kept active combo updates")
    form = 1
    Fire("UPDATE_SHAPESHIFT_FORM")
    primary = ENERGY
    Fire("UNIT_DISPLAYPOWER", "player")
    if combo then
        assert(CP.visible and CP.powerType == COMBO and CP.container:IsShown(), "late Energy failed to bring back combo points")
    else
        assert(mana.visible and mana.container:IsShown(), "late Energy failed to bring back alternative mana")
    end
end
Switch(true, false)
Switch(true, true)
Switch(false, false)
bars.showClassPower, bars.showAltMana = false, false
CP.RefreshPublic()
assert(not driver.events.UNIT_DISPLAYPOWER, "disabled resources still watch power type")
print("PASS Forever Druid combo points and alternative mana after delayed Cat Form energy")

-- A form event that keeps the resource and its count (in Cat Form, a Rogue's Stealth) paints no pip again.
do
    bars.showClassPower, bars.showAltMana, bars.playerHPBarEnabled = true, false, false
    form, primary = 1, ENERGY
    CP.RefreshPublic()
    Fire("UPDATE_SHAPESHIFT_FORM")
    local pip = CP.bars[1]
    assert(CP.visible and pip._msufCPAlpha, "Cat Form did not paint its combo points")
    pip._msufCPAlpha = nil
    Fire("UPDATE_SHAPESHIFT_FORM")
    assert(pip._msufCPAlpha == nil, "an unchanged form painted every pip again")
    CP.RefreshPublic()
end
print("PASS Forever Druid pips stay as they are while the form keeps its count")

-- Moving or resizing Player Power in the menu takes the arranged bars along, with and without
-- a class resource on screen. The real frames and the menu's own request.
do
    local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
    local RAGE = 1
    local w = Harness.New(root, flavor, { beforeBoot = function(world)
        MenuWorld.InstallNativeUnitInputs(world.world)
        local e = world.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.GetShapeshiftFormID = function() return form end
        e.Enum = setmetatable({ PowerType = { Mana = MANA, Rage = RAGE, Energy = ENERGY, ComboPoints = COMBO } },
            { __index = e.Enum })
        e.UnitPowerMax = function(_, power) return power == COMBO and 5 or 100 end
        e.UnitPower = function(_, power) return power == COMBO and 3 or 50 end
        e.GetComboPoints = function() return 3 end
        e.UnitPowerType = function() return primary end
    end })
    form, primary = 5, RAGE
    local profile = w.UF.Config.GetDB()
    local menuBars, menuPlayer = profile.bars, profile.player
    menuPlayer.showPower, menuPlayer.showPowerBar, menuPlayer.powerBarDetached = true, true, true
    menuPlayer.detachedPowerBarWidth, menuPlayer.detachedPowerBarHeight = 200, 6
    menuPlayer.detachedPowerBarOffsetX, menuPlayer.detachedPowerBarOffsetY = 0, -4
    menuPlayer.detachedPowerBarSyncClassPower, menuPlayer.detachedPowerBarAnchorToClassPower = false, false
    menuBars.showClassPower, menuBars.showAltMana, menuBars.druidFormResourceLayout = true, true, true
    w.UF.Config.Refresh()
    assert(w.UF.Factory.SpawnAll())
    w:Event("PLAYER_ENTERING_WORLD")
    w:RunDeferred()
    local fullRefresh = w.core.Require("MSUF_ClassPower_Refresh", "class resource test")
    local power = w.UF.frames.player.targetPowerBar
    local function Named(name)
        for _, frame in ipairs(w.widgets.frames) do if frame:GetName() == name then return frame end end
        error(name .. " was not built")
    end
    local function Edit(height, y)
        menuPlayer.detachedPowerBarHeight, menuPlayer.detachedPowerBarOffsetY = height, y
        w.core.ApplyService.RequestClassPowerDomains("MSUF2_DETACHED_POWER_BAR",
            { anchor = true, cdm = true, playerHP = true, syncNow = false },
            { preview = true, power = true, detachedPowerBar = true, applyAll = false, unit = "player", classpowerApplied = true })
        w:RunTimers()
        w:RunDeferred()
    end
    local function Below(name, above, why)
        local surface, _, relative, relativePoint, x, top = Named(name), power:GetPoint(1)
        local point, anchor, anchorPoint, offsetX, y = surface:GetPoint(1)
        assert(surface:IsShown() and point == "TOP" and anchor == relative and anchorPoint == relativePoint and offsetX == x
            and math.abs(y - (top - above)) < 1e-6, ("%s: %s sits at %s, wants %s"):format(why, name, tostring(y), top - above))
    end
    fullRefresh()
    fullRefresh()
    assert(power._msufDetached and power:IsShown(), "the detached Player Power bar is missing (harness broken)")
    Below("MSUF_AltManaContainer", 6 + 2, "Bear Form")
    for _, edit in ipairs({ { 20, -30 }, { 20, -80 }, { 40, -80 } }) do
        Edit(edit[1], edit[2])
        Below("MSUF_AltManaContainer", edit[1] + 2, ("Bear Form after height %d, Y %d"):format(edit[1], edit[2]))
    end
    form, primary = 1, ENERGY
    fullRefresh()
    Edit(10, -50)
    local combo = Named("MSUF_ClassPowerContainer")
    Below("MSUF_ClassPowerContainer", 10 + 2, "Cat Form after height 10, Y -50")
    Below("MSUF_AltManaContainer", 10 + 2 + combo:GetHeight() + 2, "Cat Form after height 10, Y -50")
    -- Without the arrangement the Mana bar keeps its own place.
    form, primary, menuBars.druidFormResourceLayout = 5, RAGE, nil
    fullRefresh()
    local _, _, _, _, own = Named("MSUF_AltManaContainer"):GetPoint(1)
    Edit(30, -90)
    assert(select(5, Named("MSUF_AltManaContainer"):GetPoint(1)) == own, "the Mana bar moved without the arrangement")
    assert(#w.eventErrors == 0, w.eventErrors[1])
end
print("PASS Forever Druid form arrangement follows Player Power edits")

-- The arrangement is the only resource feature: a Cat Form without Energy hides
-- Player Power for that form alone, and the module teardown gives the bar back.
bars.manaRegenPause, bars.manaGainPulse, bars.manaUpcomingCost = false, false, false
bars.druidFormResourceLayout = true
bars.druidCatResourceOrder1, bars.druidCatResourceOrder2, bars.druidCatResourceOrder3 = "class", "mana", "none"
form, primary = 1, ENERGY
CP.RefreshPublic()
local power = h.UF.frames.player.targetPowerBar
assert(power:GetAlpha() == 0, "Cat Form without Energy still shows Player Power")
form = nil
Fire("UPDATE_SHAPESHIFT_FORM")
primary = MANA
Fire("UNIT_DISPLAYPOWER", "player")
assert(power:GetAlpha() == 1, "Player Power stays hidden in caster form")
form, primary = 1, ENERGY
Fire("UPDATE_SHAPESHIFT_FORM")
assert(power:GetAlpha() == 0, "returning to Cat Form lost its arrangement")
form, primary = 5, 1
Fire("UPDATE_SHAPESHIFT_FORM")
assert(power:GetAlpha() == 1, "Player Power stays hidden in Bear Form")
form, primary = 1, ENERGY
Fire("UPDATE_SHAPESHIFT_FORM")
CP.DisableNow()
assert(power:GetAlpha() == 1, "the class power teardown left Player Power hidden")
print("PASS Forever Druid form arrangement without any other resource feature")
