-- "Hide player power with Class Resource": bar, background and spent-power copies are gone out of combat and return at their own opacity.
local root, flavor = assert(arg[1], "repository root required"):gsub("\\", "/"), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local BACKGROUND, FILL = 0.4, 0.6
local ENERGY, energy = 3, 90
local energyReads, energyWrites, measuredBar = 0, 0, nil
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    local env, M = h.env, h.widgets.Methods
    env.MAX_BOSS_FRAMES = 5
    env.GetCursorPosition = function() return 300, 400 end
    env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    env.UnitAffectingCombat = function() return env.InCombatLockdown() end
    env.UnitPowerType = function() return ENERGY, "ENERGY" end
    env.UnitPower = function(unit, kind)
        if kind ~= nil and kind ~= ENERGY then return 3 end
        if unit == "player" then energyReads = energyReads + 1 end
        return energy
    end
    env.UnitPowerMax = function(_, kind) return (kind == nil or kind == ENERGY) and 100 or 5 end
    env.UnitPowerPercent = function(unit)
        if unit == "player" then energyReads = energyReads + 1 end
        return energy
    end
    local setValue = M.SetValue
    function M:SetValue(value, ...)
        if self == measuredBar then energyWrites = energyWrites + 1 end
        return setValue(self, value, ...)
    end
    env.GetComboPoints = function() return 3 end
    env.Enum = setmetatable({ StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 } }, { __index = env.Enum })
    -- A texture has one alpha: SetAlpha and the fourth colour value write the same one. FloatingChatFrame.lua reads the
    -- window opacity it wrote with SetAlpha back from GetVertexColor. A StatusBar's colour is its fill texture's.
    function M:SetVertexColor(r, g, b, a)
        self.vertexColor, self.alpha = { r, g, b, a }, a or 1
    end
    function M:SetStatusBarColor(r, g, b, a)
        self.color = { r, g, b, a }
        self:GetStatusBarTexture():SetVertexColor(r, g, b, a)
    end
end })
local db = h.UF.Config.GetDB()
local bars, own = db.bars, db.player
bars.showClassPower, bars.classPowerHideOOC, bars.classPowerSyncPlayerPowerOOC = true, true, true
own.enabled, own.showPowerBar = true, true
own.powerBarBgAlpha, own.powerBarAlpha, own.powerChunkedFill = BACKGROUND, FILL, true
assert(h.UF.Factory.SpawnAll(), "unit frames did not spawn")
h:RunDeferred()
local player = assert(h.UF.frames.player)
local notify = h.core.Require("MSUF_UFCore_NotifyConfigChanged", "player power hide test")
local refresh = h.core.Require("MSUF_ClassPower_Refresh", "player power hide test")
local setEditMode = h.core.PublicGlobals.MSUF_SetMSUFEditModeDirect
refresh()
h:RunDeferred()

-- What reaches the screen: every hidden or faded owner up to the Player frame counts.
local function Seen(region)
    local alpha = 1
    while region and region ~= player do
        if not region:IsShown() then return 0 end
        alpha, region = alpha * region:GetAlpha(), region:GetParent()
    end
    return alpha
end
local function Same(a, b) return math.abs(a - b) < 1e-6 end
local function Check(shown, moment)
    local bar, background = Seen(player.targetPowerBar), Seen(player.powerBarBG)
    assert(Same(bar, shown and 1 or 0) and Same(background, shown and BACKGROUND or 0),
        ("%s: the Player power bar is at %d %% and its background at %d %%, expected %d and %d"):format(moment,
            bar * 100, background * 100, shown and 100 or 0, shown and BACKGROUND * 100 or 0))
    -- Spending power leaves a fading copy of the lost part.
    energy = energy == 90 and 50 or 90
    h:Event("UNIT_POWER_UPDATE", "player", "ENERGY")
    h:Event("UNIT_POWER_FREQUENT", "player", "ENERGY")
    local copies, brightest = 0, 0
    for _, copy in ipairs(player.powerLossTrail._msufLossTrailPool) do
        if copy:IsShown() then copies = copies + 1 end
        brightest = math.max(brightest, Seen(copy:GetStatusBarTexture()))
    end
    assert(copies > 0, moment .. ": the fixture played no spent-power copy")
    assert(Same(brightest, shown and FILL or 0), ("%s: the spent-power copy is at %d %%, expected %d"):format(moment,
        brightest * 100, shown and FILL * 100 or 0))
end
Check(false, "out of combat")
for round = 1, 2 do
    h:EnterCombat()
    h:RunDeferred()
    Check(true, "in combat " .. round)
    h:LeaveCombat()
    h:RunDeferred()
    Check(false, "after combat " .. round)
end
h:Event("PLAYER_ENTERING_WORLD", false, false)
h:RunDeferred()
Check(false, "after a loading screen")
notify("player", true, true, "test")
h:RunDeferred()
Check(false, "after a Player setting")
setEditMode(true, "player")
h:RunDeferred()
Check(true, "in Edit Mode")
setEditMode(false)
h:RunDeferred()
Check(false, "after Edit Mode")
bars.classPowerSyncPlayerPowerOOC = false
refresh()
h:RunDeferred()
Check(true, "with the option off again")
-- A smooth Player bar must track regeneration between ordinary ticks even without a number.
local function ConfigurePower(smooth, chunked, showBar, showText, realtime)
    own.powerBarDetached, own.detachedPowerBarSyncClassPower = true, false
    own.powerFillDirection = "bt"
    own.powerSmoothFill, own.powerChunkedFill = smooth, chunked
    own.showPowerBar, own.showPowerText, bars.realtimePowerText = showBar, showText, realtime
    own.powerTextLeft, own.powerTextCenter, own.powerTextRight = "NONE", "NONE", showText and "CURRENT" or "NONE"
    notify("player", true, true, "test")
    h:RunDeferred()
end

local function CheckPowerTick(event, amount, message)
    energy = amount
    h:Event(event, "player", "ENERGY")
    local bar = player.targetPowerBar
    assert(bar:GetValue() == amount, message .. ": " .. tostring(bar:GetValue()) .. " instead of " .. amount)
end
ConfigurePower(true, false, true, false, true)
assert(player.MSUFSpec.power.vertical and player.MSUFSpec.power.smooth, "expected a smooth vertical bar")
CheckPowerTick("UNIT_POWER_FREQUENT", 51, "smooth detached bar without text")
bars.classPowerSyncPlayerPowerOOC = true
refresh()
h:RunDeferred()
measuredBar = player.targetPowerBar
local function MixedTicks()
    energyReads, energyWrites = 0, 0
    for i = 1, 21 do
        energy = 50 + i
        h:Event("UNIT_POWER_FREQUENT", "player", "ENERGY")
        if i % 5 == 0 then h:Event("UNIT_POWER_UPDATE", "player", "ENERGY") end
    end
    return energyReads, energyWrites
end

-- Other consumers still run in this world. Measure their reads with the bar off.
ConfigurePower(true, false, false, false, true)
local otherReads = MixedTicks()
energy = 40
ConfigurePower(true, false, true, false, true)
for round = 1, 2 do
    assert(Seen(measuredBar) == 0, "smooth bar still visible outside combat")
    local reads, writes = MixedTicks()
    assert(reads == otherReads and writes == 0, "hidden smooth bar consumed ticks in round " .. round)
    h:EnterCombat()
    assert(Seen(measuredBar) == 1 and measuredBar:GetValue() == 71, "stale energy on reveal")
    CheckPowerTick("UNIT_POWER_FREQUENT", 52, "combat regeneration")
    h:LeaveCombat()
    h:RunDeferred()
end
ConfigurePower(true, false, true, true, true)
energy, energyWrites = 77, 0
h:Event("UNIT_POWER_FREQUENT", "player", "ENERGY")
assert(energyWrites == 0, "hidden bar painted for a shared text subscriber")
assert(tostring(player.powerTextRight:GetText()) == "77", "hidden text missed its own tick")
h:EnterCombat()
assert(measuredBar:GetValue() == 77 and tostring(player.powerTextRight:GetText()) == "77", "stale text on reveal")
h:LeaveCombat()
h:RunDeferred()
bars.classPowerSyncPlayerPowerOOC = false
refresh()
h:RunDeferred()
ConfigurePower(true, false, true, true, true)
CheckPowerTick("UNIT_POWER_FREQUENT", 53, "realtime text and bar")
ConfigurePower(true, false, true, true, false)
CheckPowerTick("UNIT_POWER_FREQUENT", 54, "smooth bar with ordinary text")
local text = h.UF.elements.PowerText
assert(text.SelectEventUpdate(player, player.MSUFSpec, "UNIT_POWER_FREQUENT", text.Update) ==
    text.SelectEventUpdate(player, player.MSUFSpec, "UNIT_POWER_UPDATE", text.Update), "ordinary text lost its throttle")
ConfigurePower(false, false, true, false, true)
assert(not player.MSUFSpec.power.frequent, "ordinary bar requested fast ticks")
CheckPowerTick("UNIT_POWER_UPDATE", 55, "ordinary bar")
ConfigurePower(true, true, true, false, true)
assert(not player.MSUFSpec.power.frequent, "chunked fill requested fast ticks")
ConfigurePower(true, false, false, true, true)
assert(player.MSUFSpec.power.frequent, "text alone lost its realtime ticks")
ConfigurePower(true, false, false, false, true)
assert(not player.MSUFSpec.power.frequent, "disabled bar requested fast ticks")
ConfigurePower(true, false, true, false, false)
CheckPowerTick("UNIT_POWER_FREQUENT", 56, "smooth bar after reactivation")
assert(#h.eventErrors == 0, h.eventErrors[1])
print("PASS " .. flavor .. " Player power hides with the Class Resource and returns at its own opacity")
