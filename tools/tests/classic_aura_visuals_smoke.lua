-- classic_aura_visuals_smoke.lua <repoRoot> <client>
--
-- Target auras on the Classic clients, drawn by the whole shipped core graph:
-- the Bar Only display of a duration bar, the frame border that is redrawn only
-- when its dispel state changed, and the tooltip of the icon under the mouse.
local root, flavor = assert(arg[1], "repository root argument missing"), assert(arg[2], "client argument missing")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env = world.env
env.MAX_TOTEMS, env.MAX_BOSS_FRAMES, env.TotemFrame = 4, 5, false
env.UnitExists = function(unit) return unit == "player" or unit == "target" end
env.UnitGUID = function(unit) return "GUID-" .. tostring(unit) end
env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
env.UnitPower, env.UnitPowerMax = function() return 0 end, function() return 5 end
local methods = world.widgets.Methods
methods.GetEffectiveScale = function() return 1 end
methods.IsForbidden = methods.IsForbidden or function() return false end
for _, name in ipairs({ "SetRoundLayoutToNearestPixel", "SetScaleAnimationMode", "SetTextureSliceMargins",
    "SetTextureSliceMode", "SetToFinalAlpha", "SetVertexColorFromBoolean" }) do
    methods[name] = methods[name] or function() end
end

local auras, nextID = {}, 0
local function Aura(helpful, duration, dispelName)
    nextID = nextID + 1
    return { auraInstanceID = nextID, spellId = 900000 + nextID, name = "Aura" .. nextID, icon = 134400 + nextID,
        applications = 1, duration = duration, expirationTime = duration > 0 and 100 + duration or 0,
        isHelpful = helpful, isHarmful = not helpful, dispelName = dispelName, sourceUnit = "target" }
end
local function Visible(unit, filter)
    local out = {}
    for _, aura in ipairs(unit == "target" and auras or {}) do
        if aura.isHarmful == (filter:find("HARMFUL", 1, true) ~= nil) then out[#out + 1] = aura end
    end
    return out
end
env.C_UnitAuras = {
    GetAuraSlots = function(unit, filter)
        local slots = {}
        for _, aura in ipairs(Visible(unit, filter)) do slots[#slots + 1] = aura.auraInstanceID end
        return nil, unpack(slots)
    end,
    GetAuraDataByAuraInstanceID = function(_, id)
        for _, aura in ipairs(auras) do if aura.auraInstanceID == id then return aura end end
    end,
    GetAuraDataByIndex = function(unit, index, filter) return Visible(unit, filter)[index] end,
}
env.C_UnitAuras.GetAuraDataBySlot = env.C_UnitAuras.GetAuraDataByAuraInstanceID

world:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(world.client.tocSuffix or flavor), env.GetLocale()), world.core)
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))
local core = world.core
world:LoadSavedVariables("MidnightSimpleUnitFrames", { MSUF_GlobalDB = {
    profiles = { Auras = { _msufProfileSchema = core.ProfilePolicy.CurrentSchema, general = {},
        auras3 = { enabled = true, showTarget = true, shared = {}, perUnit = { target = {
            layout = {}, filters = {}, layoutShared = { showBuffs = true, showDebuffs = true } } } } } },
    char = { ["Tester-Realm"] = { activeProfile = "Auras" } },
} })
world:FireEvent("PLAYER_LOGIN")
world:FireEvent("PLAYER_ENTERING_WORLD", true, false)
local function Settle()
    local timers, n = world.widgets.timers, 0
    while #timers > 0 and n < 3000 do
        local entry = table.remove(timers, 1)
        n = n + 1
        if not entry.cancelled and type(entry.callback) == "function" then entry.callback() end
    end
end
Settle()

local A3, UF = core.MSUF_Auras3, core.UF
local frame = assert(UF.frames.target, "the target frame did not spawn")
local layout = env.MSUF_DB.auras3.perUnit.target.layoutShared
local function Update(event, payload) return UF.elements.Auras.Update(frame, event, "target", payload) end

-- 1. Bar Only: the icon stays hidden on every drawn button, the bar is what is left ----------------------------
local function Shown(kind)
    local button = frame._msufA3State.lanes[kind][1]
    local bar = button._msufA3DurationBar
    return button.Icon:IsShown(), bar and bar:IsShown() or false, bar and bar:GetValue()
end
local function Expect(what, icon, bar)
    for _, kind in ipairs({ "buff", "debuff" }) do
        local iconShown, barShown = Shown(kind)
        assert(iconShown == icon and barShown == bar, ("%s: the %s icon is %s and its bar is %s"):format(
            what, kind, iconShown and "shown" or "hidden", barShown and "shown" or "hidden"))
    end
end
local function Configure(show, display)
    for _, kind in ipairs({ "buff", "debuff" }) do
        layout[kind .. "ShowDurationBar"], layout[kind .. "DurationBarDisplay"] = show, display
    end
    A3.RefreshUnit("target")
    Settle()
end
auras = { Aura(true, 30), Aura(false, 30, "Magic") }
local timed = auras
Configure(true, "OVERLAY")
Expect("Overlay", true, true)
Configure(true, "BAR_ONLY")
Expect("Bar Only", false, true)
Update("UNIT_AURA", { updatedAuraInstanceIDs = { timed[1].auraInstanceID, timed[2].auraInstanceID } })
Expect("Bar Only after a refreshed aura", false, true)
auras = { Aura(true, 0), Aura(false, 0, "Magic") }
Update("ForceUpdate")
Expect("Bar Only on a permanent aura", false, true)
local _, _, value = Shown("buff")
assert(value == 1, "Bar Only: the bar of a permanent aura is not full: " .. tostring(value))
Configure(true, "OVERLAY")
Expect("Overlay on a permanent aura", true, false)
auras = timed
Configure(false, "BAR_ONLY")
Expect("Bar Only kept from before, duration bar off", true, false)

-- 2. The frame border follows the dispel state: no redraw while that state stands -------------------------------
local Borders, redraws = UF.elements.Borders, 0
local draw = Borders.Update
Borders.Update = function(owner, event, ...)
    if event == "MSUF_A3_AURA_VISUAL" then redraws = redraws + 1 end
    return draw(owner, event, ...)
end
local magic, buff = timed[2], Aura(true, 30)
Update("ForceUpdate")
assert(frame._msufActiveElements.Borders == true and frame._msufA3DispelActive == true,
    "precondition: the target draws no dispel border for its Magic debuff")
redraws = 0
for _ = 1, 10 do
    auras[3] = buff
    Update("UNIT_AURA", { addedAuras = { buff } })
    auras[3] = nil
    Update("UNIT_AURA", { removedAuraInstanceIDs = { buff.auraInstanceID } })
end
assert(redraws == 0, "10 gained and lost buffs redrew the unchanged dispel border " .. redraws .. " times")
for _ = 1, 10 do Update("ForceUpdate") end
assert(redraws == 0, "10 full updates redrew the unchanged dispel border " .. redraws .. " times")
auras[2] = nil
Update("UNIT_AURA", { removedAuraInstanceIDs = { magic.auraInstanceID } })
assert(redraws == 1 and frame._msufA3DispelActive == false, "a removed Magic debuff did not redraw the border once: " .. redraws)
auras[2] = magic
Update("UNIT_AURA", { addedAuras = { magic } })
assert(redraws == 2 and frame._msufA3DispelActive == true, "a new Magic debuff did not redraw the border once: " .. redraws)

-- 3. The tooltip under the mouse follows the icon: another aura moves into its place, or the target changes --------
-- As in the client, a shown tooltip asks its owner for an update five times a second (GameTooltip_OnUpdate).
local tip, described = env.GameTooltip, nil
local function Describe(self, _, id) described, self.shown = id, true end
function tip:SetOwner(owner) self.owner, self.shown, described = owner, false, nil end
function tip:Hide() self.owner, self.shown, described = nil, false, nil end
tip.SetUnitAuraByAuraInstanceID = Describe
local function Tick()
    if tip.shown and tip.owner and tip.owner.UpdateTooltip then tip.owner:UpdateTooltip() end
end
local first, second, third = Aura(false, 30), Aura(false, 30), Aura(false, 30)
auras = { first, second }
Update("ForceUpdate")
local hovered = frame._msufA3State.lanes.debuff[1]
hovered:GetScript("OnEnter")(hovered)
assert(tip.shown and described == first.auraInstanceID, "precondition: a hovered debuff shows no tooltip")
auras = { second }
Update("UNIT_AURA", { removedAuraInstanceIDs = { first.auraInstanceID } })
Tick()
assert(hovered.auraInstanceID == second.auraInstanceID, "precondition: the next debuff did not move under the mouse")
assert(described == second.auraInstanceID, "the tooltip still describes the debuff that ran out")
auras = { third }
Update("ForceUpdate")
Tick()
assert(described == third.auraInstanceID, "the tooltip still describes a debuff of the old target")
hovered:GetScript("OnLeave")(hovered)
Tick()
assert(not tip.shown, "the tooltip came back after the mouse left the icon")
print("classic_aura_visuals_smoke: ok (" .. flavor .. ")")
