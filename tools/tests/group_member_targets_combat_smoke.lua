-- SecureGroupHeaders creates a plain party member even in combat. The attached
-- target is a separate protected button, created only by the out-of-combat pass.
local root, flavor = assert(arg[1]), arg[2] or "Forever"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local h = Harness.New(root, flavor, { xmlChildren = true })
local GF, env = h.GF, h.env
local loads = {}
local function Counted(fn)
    return function(button, ...)
        loads[button] = (loads[button] or 0) + 1
        return fn(button, ...)
    end
end
assert(type(env.MSUF_GroupAdditionalUnitOnLoad) == "function", "the XML OnLoad export is missing")
env.MSUF_GroupAdditionalUnitOnLoad = Counted(env.MSUF_GroupAdditionalUnitOnLoad)
GF.AdditionalUnitOnLoad = Counted(GF.AdditionalUnitOnLoad)

local conf = GF.GetConf("party")
conf.enabled, conf.showSolo, conf.targetsEnabled, conf.targetsAttach = true, true, false, true
conf.targetsAttachPoint, conf.targetsSpacing, conf.targetsIncludePlayer = "LEFT", 3, false
local function Refresh()
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshHeaderLayout()
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
end
local function Members()
    local header = assert(GF.headers.party, "no party header")
    local out = {}
    for _, member in ipairs(h:Children(header)) do
        assert(member.forClicks and member.forClicks[1] == "AnyUp", "party click registration lost")
        out[#out + 1] = member
    end
    return out
end
local function Bound(member)
    local bar, unit = member.MSUFTarget, member:GetAttribute("unit")
    return bar and bar:GetParent() == member and bar._msufMemberTarget and bar.Health and bar.Name
        and bar:GetAttribute("useparent-unit") == true and bar:GetAttribute("unitsuffix") == "target"
        and bar:GetAttribute("type1") == "target" and bar.forClicks and bar.forClicks[1] == "AnyUp"
        and loads[bar] == 1 and bar.unit == unit .. "target" and bar._msufWatched == true and bar._msufSide == "LEFT"
        and bar._msufGap == 3 and bar:GetScript("OnEvent") ~= nil and env.ClickCastFrames[bar] == true
end

-- Reproduce the first invite with targets disabled. The second member must
-- have no protected target button inside the native CreateFrame call.
h:SetRoster({ "player" })
Refresh()
local header = assert(GF.headers.party)
assert(header:GetAttribute("child1") and not header:GetAttribute("child2"), "expected one solo child")
h:EnterCombat()
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local second = assert(header:GetAttribute("child2"), "no new member in combat")
assert(not second.MSUFTarget, "secure party child2 created a nested target during combat")
assert(second:GetAttribute("unit") == "party1" and second:IsShown(), "new member is missing")
h:LeaveCombat()
h:RunTimers()
local members = Members()
assert(#members == 2, "fixture: expected two party children, got " .. #members)
for _, member in ipairs(members) do
    assert(not member.MSUFTarget, "created a protected target with the feature off")
end

-- On, out of combat: every bar is loaded once, styled, placed and bound; the own row stays excluded.
conf.targetsEnabled = true
Refresh()
for _, member in ipairs(Members()) do
    if member:GetAttribute("unit") == "player" then
        assert(loads[member.MSUFTarget] == 1 and member.MSUFTarget.unit == nil, "the excluded own row was bound")
    else
        assert(Bound(member), "party1's target bar was not attached")
    end
end

-- A member joins in combat: the header births a child; no addon OnLoad runs inside that CreateFrame.
h:EnterCombat()
h:SetRoster({ "player", "party1", "party2" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local born
for _, entry in ipairs(h.born) do
    if entry.combat and entry.header == GF.headers.party then born = entry.child end
end
assert(born, "fixture: no party child was born in combat")
for _, entry in ipairs(h.xmlOnLoads) do
    assert(not entry.combat, "addon OnLoad ran inside the header's CreateFrame in combat")
end
assert(not born.MSUFTarget, "a combat-born member acquired its protected target before regen")
-- Combat traffic around the unloaded bar: target changes, a reorder, names, the target ticker.
h:Event("UNIT_TARGET", "party2")
h:Event("PLAYER_TARGET_CHANGED")
h:SetRoster({ "player", "party2", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
GF.RefreshGroupNames()
h:RunTimers()
assert(#h.violations == 0, "protected write in combat: " .. tostring(h.violations[1]))

-- Combat ends: the pending replay attaches the new member's bar.
h:LeaveCombat()
h:RunTimers()
for _, member in ipairs(Members()) do
    if member:GetAttribute("unit") ~= "player" then
        assert(Bound(member), "after combat " .. tostring(member:GetAttribute("unit")) .. " has no attached target bar")
    end
end

-- Exactly once: switch off and on, hide and show the header, restyle.
conf.targetsEnabled = false
Refresh()
for _, member in ipairs(Members()) do
    assert(member.MSUFTarget._msufWatched ~= true and not member.MSUFTarget:IsShown(), "a bar stayed live while off")
end
conf.targetsEnabled = true
Refresh()
GF.headers.party:Hide()
GF.headers.party:Show()
Refresh()
for _, member in ipairs(Members()) do
    assert(loads[member.MSUFTarget] == 1, "a member target bar loaded more than once")
end
assert(#h.violations == 0, "protected write in combat: " .. tostring(h.violations[1]))
print("group_member_targets_combat_smoke: PASS (" .. flavor .. ": off, attach, combat birth, replay, once)")
