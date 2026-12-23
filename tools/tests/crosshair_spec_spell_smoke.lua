-- "Store per spec" keeps one melee range spell of the Combat Crosshair for each specialization. A WoW Forever class has
-- a single specialization; the player switches between Blizzard's two talent groups, so each group keeps its own spell.
local root, flavor = assert(arg[1]), assert(arg[2])
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local CLAW, WRATH = 1082, 5176
local forever, group, inCombat, checks = flavor == "Forever", 1, false, {}
local w = World.Open(root, flavor, { page = "gameplay", beforeCore = function(world)
    local env = world.env
    env.TotemFrame = false
    env.C_SpecializationInfo = {
        GetActiveSpecGroup = function() return group end,
        GetNumSpecializations = function() return forever and 1 or 4 end,
        GetSpecialization = function() return forever and 1 or group end,
        GetSpecializationInfo = function(index) return forever and 1484 or 101 + index, "Druid", "", 0, "DAMAGER", 1 end,
    }
    env.UnitExists = function(unit) return unit == "player" or unit == "target" end
    env.UnitCanAttack = function(_, unit) return unit == "target" end
    env.UnitIsDeadOrGhost = function() return false end
    env.UnitAffectingCombat = function() return inCombat end
    env.C_Spell = setmetatable({
        GetSpellInfo = function(id) return { name = "Spell " .. id, spellID = id } end,
        EnableSpellRangeCheck = function(id, on) checks[id] = on or nil end,
        IsSpellInRange = function() return true end,
        GetOverrideSpell = function(id) return id end,
    }, { __index = env.C_Spell })
end })
local M, core = w.M, w.core
for _, section in pairs(M.cache.gameplay.sections) do
    if section._msuf2CollapsibleEntry then section._msuf2CollapsibleEntry.SetOpenImmediate(true) end
end
w:RunTimers()
-- One drawn frame: the addon's scheduler runs from OnUpdate, everything else waits on C_Timer.
local function NextFrame()
    local scheduler = core.Scheduler.frame
    local update = scheduler and scheduler:GetScript("OnUpdate")
    if update then update(scheduler, 0.02) end
    w:RunTimers()
end
local function Control(key)
    local _, widget = M.RuntimeControlCatalog.FindBySettingKey("gameplay." .. key, "gameplay")
    return assert(widget, "missing Combat Crosshair control: " .. key)
end
for _, key in ipairs({ "enableCombatCrosshair", "enableCombatCrosshairMeleeRangeColor", "meleeSpellPerSpec" }) do
    Control(key)._msuf2CommandAction.set(true)
end
local box = Control("nameplateMeleeSpellID")
local function Choose(spell)
    box:SetText(tostring(spell))
    box:GetScript("OnEnterPressed")(box)
end
local function SwitchTalents(to)
    local previous = group
    group = to
    w.world:FireEvent("ACTIVE_TALENT_GROUP_CHANGED", to, previous)
end
-- What the player gets: the spell whose range colors the crosshair in combat, and the spell the menu shows.
local function Expect(spell, message)
    NextFrame()
    inCombat = true
    w.world:EnterCombat()
    w.world:FireEvent("PLAYER_TARGET_CHANGED")
    NextFrame()
    local checked = next(checks)
    inCombat = false
    w.world:LeaveCombat()
    NextFrame()
    M.Refresh(M.cache.gameplay.ctx)
    assert(checked == spell and box:GetText() == tostring(spell), ("%s: %s: the crosshair checks %s, the menu shows %s, expected %d"):format(
        flavor, message, tostring(checked), box:GetText(), spell))
end
Choose(CLAW)
Expect(CLAW, "the spell chosen for the first specialization is not used")
SwitchTalents(2)
if forever then Expect(CLAW, "the stored spell is gone for the second talent group") end
Choose(WRATH)
Expect(WRATH, "the spell chosen for the second specialization is not used")
SwitchTalents(1)
Expect(CLAW, "the spell chosen for the second specialization replaced the first one's")
SwitchTalents(2)
Expect(WRATH, "the second specialization lost its spell")
print("PASS crosshair spell per specialization: " .. flavor)
