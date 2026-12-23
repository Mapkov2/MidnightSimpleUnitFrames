-- The AFK timer must repaint even if the group driver sees a flag before the timer listener.
local root, flavor = assert(arg[1]), arg[2] or "Forever"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local secret = Secrets.New("boolean")
local afk, now, ticker, timerDriver = {}, 100
local tickerStarts, afkReads = 0, 0
local otherGroup, ownParty, ownRaid = {}, {}, {}
local ledgerFile = "/MSUF_UF_Elements_StatusAFKTimer.lua"
local h = Harness.New(root, flavor, { beforeBoot = function(world)
    local env = world.env
    env.issecretvalue = issecretvalue
    env.UnitIsAFK = function(unit)
        afkReads = afkReads + 1
        return afk[unit]
    end
    -- UnitInAnyGroup answers for every group in the world (the unit menu asks it while the player has none),
    -- UnitPlayerOrPetInParty and UnitPlayerOrPetInRaid only for the player's own.
    env.UnitInAnyGroup = function(unit) return otherGroup[unit] or ownParty[unit] or ownRaid[unit] or false end
    env.UnitPlayerOrPetInParty = function(unit) return ownParty[unit] or false end
    env.UnitPlayerOrPetInRaid = function(unit) return ownRaid[unit] or false end
    env.GetTime = function() return now end
    env.C_Timer.NewTicker = function(interval, callback)
        assert(interval == 10 and not ticker, "expected one shared AFK ticker")
        tickerStarts = tickerStarts + 1
        ticker = callback
        return { Cancel = function() ticker = nil end }
    end
end, afterFile = function(world, path)
    if not path:find(ledgerFile, 1, true) then return end
    for _, frame in ipairs(world.widgets.frames) do
        local handler = frame.scripts and frame.scripts.OnEvent
        if handler and debug.getinfo(handler, "S").source:find(ledgerFile, 1, true) then
            timerDriver = frame
            break
        end
    end
end })
local driver = assert(timerDriver, "missing AFK-timer event listener")
local handleTimerEvent = driver.scripts.OnEvent
assert(not driver.events.PLAYER_FLAGS_CHANGED, flavor .. ": the AFK ledger listens although no frame shows the timer")
local GF = h.GF
local unit, other = "party1", "party2"
local conf = GF.GetConf("party")
conf.enabled, conf.statusAFKText, conf.statusAFKTimerText = true, true, true
GF.InvalidateCompiledSpecs("party")
GF.RefreshHeaderLayout()
h:SetRoster({ "player", unit, other })
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local frame = assert(GF.FrameForUnit(unit))
local otherFrame = assert(GF.FrameForUnit(other))
local groupDriver
for _, candidate in ipairs(h.widgets.frames) do
    local handler = candidate.scripts and candidate.scripts.OnEvent
    if handler and candidate.events.PLAYER_FLAGS_CHANGED
        and debug.getinfo(handler, "S").source:find("/MSUF_UF_Group_Status.lua", 1, true) then
        groupDriver = candidate
        break
    end
end
assert(groupDriver, "group status runtime did not subscribe to flags")
local function GroupFlags(token)
    h.RunInsecure(groupDriver.scripts.OnEvent, groupDriver, "PLAYER_FLAGS_CHANGED", token)
end
local function TimerFlags(token)
    assert(driver.events.PLAYER_FLAGS_CHANGED, "timer listener suspended")
    h.RunInsecure(handleTimerEvent, driver, "PLAYER_FLAGS_CHANGED", token)
end
local function Expect(frame, expected)
    local region = frame.statusAFKTimerText
    local text = region and region:IsShown() and region:GetText() or nil
    assert(text == expected, flavor .. ": expected " .. tostring(expected) .. ", got " .. tostring(text))
end

local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements" .. ledgerFile, { strict = true })
afk[other] = true
assert(GF.ApplyButton(otherFrame, "party", "MSUF_GF_AFK_TEST"))
Expect(otherFrame, nil)
assert(tickerStarts == 0, "an unknown AFK start must not arm a ticker")
afk[unit] = true
GroupFlags(unit)
assert(frame.statusIndicatorText:IsShown() and frame.statusIndicatorText:GetText() == h.core.Translate("AFK"),
    "the group driver must paint AFK before the timer listener")
Expect(frame, nil)
frame._msufAlphaLastFG = 0.4
frame.statusIndicatorText:SetAlpha(0.4)
TimerFlags(unit)
Expect(frame, "<1m")
assert(math.abs(frame.statusAFKTimerText:GetAlpha() - 0.4) < 0.001,
    flavor .. ": AFK duration ignored the frame foreground opacity")
frame.MSUFSpec.status.alpha, frame._msufAlphaLastFG = 0.5, 0.8
frame._msufAFKTimerLayout = nil
h.core.UFStatusRuntime.UpdateStatusText(frame, frame.MSUFSpec.status, "MSUF_APPLY")
assert(math.abs(frame.statusAFKTimerText:GetAlpha() - 0.4) < 0.001,
    flavor .. ": changing status alpha left stale text-alpha cache after foreground composition")
Expect(otherFrame, nil)
assert(tickerStarts == 1, "the known start must arm exactly one ticker")
now = 161
ticker()
Expect(frame, "1m")
TimerFlags(unit)
Expect(frame, "1m")

-- A different frame which first observes this known AFK character in combat has no pre-combat attachment.
local copy = h.env.CreateFrame("Button", nil, h.env.UIParent)
copy.MSUFUnitKey, copy.MSUFSpec = unit, frame.MSUFSpec
copy.statusIndicatorText = copy:CreateFontString()
local runtime = h.core.UFStatusRuntime
h:EnterCombat(function()
    runtime.UpdateStatusText(copy, copy.MSUFSpec.status, "PLAYER_TARGET_CHANGED")
    Expect(copy, nil)
    Expect(frame, nil)
    assert(not ticker and not driver.events.PLAYER_FLAGS_CHANGED, "combat entry must suspend AFK tracking")
end)
h:LeaveCombat()
Expect(frame, "1m")
Expect(copy, "1m")
h.core.UFAFKTimer.Detach(copy)
Expect(otherFrame, nil)
frame:Hide()
h.RunInsecure(frame.scripts.OnHide, frame)
assert(not ticker, "hidden AFK consumer kept its ticker")
local starts = tickerStarts
now = now + 60
runtime.UpdateStatusText(frame, frame.MSUFSpec.status, "MSUF_APPLY")
assert(not ticker, "hidden repaint rearmed the AFK ticker")
frame:Show()
h.RunInsecure(frame.scripts.OnShow, frame)
Expect(frame, "2m")
assert(ticker and tickerStarts == starts + 1, "show must reseed exactly one ticker")

afk[unit] = false
TimerFlags(unit)
GroupFlags(unit)
Expect(frame, nil)
assert(not ticker, "last AFK timer must stop ticking")

-- The timer-first order also works, including with AFK Text disabled.
conf.statusAFKText = false
GF.InvalidateCompiledSpecs("party")
assert(GF.ApplyButton(frame, "party", "MSUF_GF_AFK_TEST"))
afk[unit] = true
TimerFlags(unit)
GroupFlags(unit)
Expect(frame, "<1m")
assert(not frame.statusIndicatorText:IsShown(), "separately disabled AFK text must stay hidden")
afk[unit] = false
GroupFlags(unit)
TimerFlags(unit)
Expect(frame, nil)

-- A stranger's flag repaints no group frame; a token the index cannot answer still repaints them all.
local function FlagReads(token)
    afkReads = 0
    GroupFlags(token)
    return afkReads
end
local direct = FlagReads(unit)
GF.unitFrames[unit] = nil
local everyFrame = FlagReads(unit)
GF.unitFrames[unit] = frame
assert(direct > 0 and everyFrame > direct, flavor .. ": a stale index must fall back to every group frame")
for _, token in ipairs({ "nameplate3", "target", "focus" }) do
    assert(FlagReads(token) == 0, flavor .. ": the flag of a stranger on " .. token .. " repainted the group")
    otherGroup[token] = true
    assert(FlagReads(token) == 0, flavor .. ": a stranger in somebody else's group on " .. token .. " repainted ours")
    otherGroup[token] = nil
end
for _, own in ipairs({ ownParty, ownRaid }) do
    own.target = true
    assert(FlagReads("target") == everyFrame, flavor .. ": a member seen as target must reach the group frames")
    own.target = secret
    assert(FlagReads("target") == everyFrame, flavor .. ": an unreadable membership must reach the group frames")
    own.target = nil
end

afk[unit] = secret
TimerFlags(unit)
GroupFlags(unit)
Expect(frame, nil)
assert(not ticker, "a secret AFK flag must not create a stamp")
stop()

-- Flags are heard only while a frame shows the timer; a release without a flag in between keeps the known start.
local function ShowTimer(shown)
    conf.statusAFKTimerText = shown
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshVisuals("party", GF.DIRTY_ALL)
    h:RunTimers()
end
local function GoAway()
    for _, away in ipairs({ false, true }) do
        afk[unit] = away
        TimerFlags(unit)
        GroupFlags(unit)
    end
    Expect(frame, "<1m")
end
GoAway()
ShowTimer(false)
Expect(frame, nil)
now = now + 120
ShowTimer(true)
Expect(frame, "2m")
ShowTimer(false)
TimerFlags(unit)
for _, event in ipairs({ "PLAYER_FLAGS_CHANGED", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE" }) do
    assert(not driver.events[event], flavor .. ": the AFK ledger still hears " .. event .. " with the timer off")
end
h:EnterCombat(function() end)
h:LeaveCombat()
assert(not driver.events.PLAYER_FLAGS_CHANGED, flavor .. ": combat end turned the unused AFK ledger on again")
ShowTimer(true)
Expect(frame, nil)
GoAway()
print("AFK timer event order passed (" .. flavor .. ")")
