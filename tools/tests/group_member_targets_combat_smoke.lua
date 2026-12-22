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

-- One shown bar for party1's target, on its member's frame or in the separate block. `target` is what the client answers
-- for party1target; a unit watch shows its frame while the unit exists, as SecureStateDriver does.
local function TargetWorld(attached)
    local target = { class = "MAGE" }
    local w = Harness.New(root, flavor, { xmlChildren = true, beforeBoot = function(w)
        local wenv, M = w.env, w.widgets.Methods
        local function Answer(name, read)
            local base = wenv[name]
            wenv[name] = function(unit, ...)
                if unit == "party1target" then return read() end
                return base(unit, ...)
            end
        end
        local function Yes() return true end
        Answer("UnitExists", Yes)
        Answer("UnitIsConnected", Yes)
        Answer("UnitIsPlayer", Yes)
        Answer("UnitName", function() return "Target" end)
        Answer("UnitClass", function() return target.class, target.class, 1 end)
        Answer("UnitHealth", function() return 100 end)
        Answer("UnitHealthMax", function() return 100 end)
        Answer("UnitIsDeadOrGhost", function() return false end)
        wenv.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
        M.SetStatusBarColor = function(bar, r, g, b) bar.color, bar.colorWrites = { r, g, b }, (bar.colorWrites or 0) + 1 end
        M.GetStatusBarColor = function(bar) return unpack(bar.color or { 1, 1, 1 }) end
        wenv.RegisterUnitWatch = function(frame)
            local shown = frame:IsShown()
            frame:Show()
            if not shown and frame.scripts.OnShow then frame.scripts.OnShow(frame) end
        end
    end })
    local party = w.GF.GetConf("party")
    party.enabled, party.showSolo, party.targetsEnabled, party.targetsAttach = true, true, true, attached
    w.env.MSUF_DB.general.barMode = "class"
    local function Repaint()
        w.GF.RefreshAll()
        w:Event("GROUP_ROSTER_UPDATE")
        w:RunTimers()
    end
    w:SetRoster({ "player", "party1" })
    Repaint()
    local bar
    for _, frame in ipairs(w.widgets.frames) do
        if frame.unit == "party1target" and frame.Name and (frame._msufMemberTarget == true) == attached then bar = frame end
    end
    assert(bar and bar:IsVisible(), "fixture: no shown bar for party1's target")
    return bar, target, party, Repaint
end
local function Colour(bar) return ("%.2f %.2f %.2f"):format(bar.Health:GetStatusBarColor()) end
local function Retarget(bar) bar:GetScript("OnEvent")(bar, "UNIT_TARGET", "party1") end

for _, attached in ipairs({ true, false }) do
    local where = attached and "attached: " or "separate: "
    -- The own colour writes past the shared status colour cache; leaving it must bring the class colour back.
    local bar, _, party, Repaint = TargetWorld(attached)
    assert(Colour(bar) == "0.25 0.78 0.92", where .. "a mage target is not in its class colour: " .. Colour(bar))
    party.targetsColorMode, party.targetsColorR, party.targetsColorG, party.targetsColorB = "CUSTOM", 1, 0, 0
    Repaint()
    assert(Colour(bar) == "1.00 0.00 0.00", where .. "the own colour was not painted: " .. Colour(bar))
    party.targetsColorMode = "GROUP"
    Repaint()
    assert(Colour(bar) == "0.25 0.78 0.92", where .. "the bar kept the own colour after Group: " .. Colour(bar))
    local writes = bar.Health.colorWrites
    Retarget(bar)
    assert(bar.Health.colorWrites == writes, where .. "an unchanged colour was written again")
end
print("group_member_targets_combat_smoke: PASS (" .. flavor .. ": off, attach, combat birth, replay, once, own colour and back)")
