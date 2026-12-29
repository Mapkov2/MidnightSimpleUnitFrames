-- <root> [client] [measure]: real runtime and native secure-header lifecycle.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local mana
local h = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(h)
    local unitPower = h.env.UnitPower
    h.env.UnitPower = function(unit, power, ...)
        if mana and unit == "raid2" and power == 0 then return mana end
        return unitPower(unit, power, ...)
    end
    local load = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
    end
end })
local GF, env = h.GF, h.env
local difficulty = 14
env.GetRaidDifficultyID = function() return difficulty end
env.GetInstanceInfo = function() return "Instance", h.raid and "raid" or "party", difficulty end
for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
    local conf = GF.GetConf(kind)
    conf.enabled, conf.smallRaidAsParty = true, false
end
h:SetRoster({ "player", "party1", "party2", "party3", "party4" })
GF.InvalidateCompiledSpecs()
GF.RefreshHeaderLayout()
h:RunTimers()
local refresh, calls = GF.RefreshHeaderLayout, 0
GF.RefreshHeaderLayout = function(...)
    calls = calls + 1
    return refresh(...)
end
local function Burst()
    for _ = 1, 16 do h:Event("PLAYER_DIFFICULTY_CHANGED") end
end
do
    local vm, kb = math.huge, math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        collectgarbage("stop")
        local before, ticks = collectgarbage("count"), 0
        debug.sethook(function() ticks = ticks + 1 end, "", 1000)
        Burst()
        h:RunTimers()
        debug.sethook()
        vm, kb = math.min(vm, ticks), math.min(kb, collectgarbage("count") - before)
        collectgarbage("restart")
    end
    local natives, nativeCalls = {}, 0
    for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetWidth", "SetHeight", "SetAttribute",
        "Show", "Hide", "SetScale", "GetScale", "RegisterEvent", "UnregisterEvent" }) do
        natives[assert(h.widgets.Methods[name])] = true
    end
    for _, name in ipairs({ "IsInRaid", "IsInGroup", "GetNumGroupMembers", "GetNumSubgroupMembers",
        "UnitGroupRolesAssigned", "GetRaidRosterInfo", "GetRaidDifficultyID", "GetInstanceInfo" }) do
        natives[assert(env[name])] = true
    end
    debug.sethook(function()
        if natives[debug.getinfo(2, "f").func] then nativeCalls = nativeCalls + 1 end
    end, "c")
    Burst()
    h:RunTimers()
    debug.sethook()
    print(string.format("MEASURE difficulty %s: %dk VM, %.3f KB, %d counted native calls, %d layouts/three bursts",
        flavor, vm, kb, nativeCalls, calls))
    if arg[3] == "measure" then return end
    -- Measured five-client maximum plus a small margin; the allocation limit
    -- allows 64-bit Lua object sizes. Native and VM work remain separate limits.
    assert(vm <= 76 and kb <= 32, "difficulty burst exceeded VM/allocation budget")
    assert(nativeCalls <= (flavor == "Mainline" and 292 or 221), "difficulty burst exceeded native-call budget")
    calls = 0
end
Burst()
assert(calls == 1, "identical difficulty burst must apply immediately once, got " .. calls)
h:RunTimers()
assert(calls == 2, "native footprint still needs one trailing settle, got " .. calls)
Burst()
assert(calls == 3, "next frame must not reuse an old burst")
h:RunTimers()
assert(calls == 4)

-- A roster-owned settle must also end a difficulty burst's lifetime.
calls = 0
h:Event("GROUP_ROSTER_UPDATE")
Burst()
assert(calls == 1)
h:RunTimers()
assert(calls == 2)
Burst()
assert(calls == 3)
h:RunTimers()
assert(calls == 4)

-- Group kind can change while the numerical difficulty stays the same.
calls = 0
Burst()
h:SetRaid(20)
h:Event("PLAYER_DIFFICULTY_CHANGED")
assert(calls == 2 and GF.headers.raid, "party-to-raid layout switch was delayed")
h:SetRoster({ "player", "party1", "party2", "party3", "party4" })
h:Event("PLAYER_DIFFICULTY_CHANGED")
assert(calls == 3 and GF.headers.party, "raid-to-party layout switch was delayed")
h:RunTimers()

-- Party event-derived combat starts before native lockdown, too.
h:EnterCombat(function() Burst() end)
Burst()
h:RunTimers()
local partyCalls = calls
h:LeaveCombat()
h:RunTimers()
assert(calls > partyCalls, "party combat-deferred layout was lost")

-- A real layout-kind change must remain immediate, even within a pending burst.
h:SetRaid(20)
calls = 0
h:Event("PLAYER_DIFFICULTY_CHANGED")
assert(calls == 1)
local header = assert(GF.headers.raid)
difficulty = 16
h:Event("PLAYER_DIFFICULTY_CHANGED")
local supportsMythic = h.core.Client.SupportsGroupKind("mythicraid")
assert(calls == (supportsMythic and 2 or 1), "raid-kind change was delayed or unsupported kind rebuilt")
if supportsMythic then assert(header._msufGFKind == "mythicraid", "shared header did not switch immediately") end
difficulty = 14
h:Event("PLAYER_DIFFICULTY_CHANGED")
assert(calls == (supportsMythic and 3 or 1), "return to normal raid was delayed")
assert(header._msufGFKind == "raid", "shared header retained mythic configuration")
h:RunTimers()
assert(calls == (supportsMythic and 4 or 2))

-- An unsuccessful immediate layout must be retried; it is never cached as done.
local fail = true
GF.RefreshHeaderLayout = function(...)
    calls = calls + 1
    if fail then fail = false; return false, false end
    return refresh(...)
end
calls = 0
h:Event("PLAYER_DIFFICULTY_CHANGED")
h:Event("PLAYER_DIFFICULTY_CHANGED")
assert(calls == 2, "failed immediate layout was swallowed")
h:RunTimers()
assert(calls == 3)

-- The event-derived combat gate precedes lockdown; leave-combat performs repair.
h:EnterCombat(function() Burst() end)
Burst()
h:RunTimers()
local before = calls
h:LeaveCombat()
h:RunTimers()
assert(calls > before, "combat-deferred layout was lost")
assert(#h.violations == 0, table.concat(h.violations, "\n"))

-- R055B-4: difficulty-only raid <-> mythicraid switch must refresh extra blocks without a roster event.
if supportsMythic then
    local savedMaxBoss = env.MAX_BOSS_FRAMES
    env.MAX_BOSS_FRAMES = 5
    GF.GetConf("raid").healerManaEnabled = true
    GF.GetConf("mythicraid").healerManaEnabled = false
    local origRole = GF.GetUnitGroupRole
    GF.GetUnitGroupRole = function(u) return u == "raid2" and "HEALER" or "DAMAGER" end
    difficulty = 14
    h:SetRaid(20)
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    local manaHolder = h.core.PublicGlobals.MSUF_GroupAdditional_HealerMana
    assert(manaHolder and manaHolder:IsShown(), "fixture: raid healer mana holder was not shown at difficulty 14")
    local row
    for _, frame in ipairs(h.widgets.frames) do
        if frame:GetParent() == manaHolder and frame.unit == "raid2" then row = frame end
    end
    assert(row and row.value:IsShown(), "missing healer mana value")
    local set, writes = row.value.SetText, 0
    mana = 610
    function row.value:SetText(value)
        writes = writes + 1
        return set(self, value)
    end
    local function ShowManaText(show)
        GF.GetConf("raid").healerManaShowValue = show
        GF.RebuildAll()
        h:RunTimers()
        assert(row.value:IsShown() == show)
    end
    ShowManaText(false)
    writes = 0
    for i = 1, 10 do
        mana = 610 + i
        row:GetScript("OnEvent")(row, "UNIT_POWER_UPDATE", "raid2", "MANA")
    end
    assert(writes == 0 and row.bar:GetValue() == mana, "hidden healer text painted or mana bar stopped")
    mana = 712
    ShowManaText(true)
    assert(writes == 1 and row.value:GetText() == mana, "same healer did not get one fresh value on re-enable")
    mana = 703
    row:GetScript("OnEvent")(row, "UNIT_POWER_UPDATE", "raid2", "MANA")
    assert(writes == 2 and row.value:GetText() == mana, "visible mana stopped updating")
    row.value.SetText, mana = set, nil
    difficulty = 16
    h:Event("PLAYER_DIFFICULTY_CHANGED")
    h:RunTimers()
    assert(not manaHolder:IsShown(), "difficulty-only switch to mythicraid left raid healer mana holder visible")
    difficulty = 14
    h:Event("PLAYER_DIFFICULTY_CHANGED")
    h:RunTimers()
    assert(manaHolder:IsShown(), "difficulty-only switch back to normal raid did not restore healer mana holder")
    GF.GetUnitGroupRole = origRole
    env.MAX_BOSS_FRAMES = savedMaxBoss
end

-- A group header that comes back for another kind is measured with that kind's buttons: raid and Mythic raid share the
-- raid headers, party and raid the Priority strip. A wrong measure moves the block until the next roster event.
do
    local priority, widths = GF.GetPriorityConf(), { party = 120, raid = 90, mythicraid = 70 }
    for kind, width in pairs(widths) do
        local conf = GF.GetConf(kind)
        conf.enabled, conf.width, conf.height, conf.spacing, conf.unitsPerColumn, conf.frameScaleMode = true, width, 40, 1, 5, "off"
        conf.maxColumns = kind == "party" and 1 or 8
    end
    priority.enabled, priority.autoTanks, priority.width, priority.height, priority.unitsPerColumn = true, false, 0, 0, 5
    local function Enter(kind)
        difficulty = kind == "mythicraid" and 16 or 14
        if kind == "party" then h:SetRoster({ "player", "party1", "party2" })
        elseif kind then h:SetRaid(20)
        else h:SetRoster({ "player" }) end
        h:Event("GROUP_ROSTER_UPDATE")
        h:RunTimers()
    end
    local function Check(kind, label)
        local columns, width = kind == "party" and 1 or 4, widths[kind]
        if kind ~= "party" and GF.GetConf(kind).preserveRaidGroups then columns = 1 end
        local key = kind == "party" and "party" or "raid"
        for name, header in pairs({ [key] = GF.headers[key], priority = GF.headers.priority }) do
            local count = name == "priority" and 1 or columns
            local expected = count * width + (count - 1)
            assert(header:IsShown() and header:GetWidth() == expected, ("%s: the %s header is %g wide, its buttons take %g"):format(
                label, name, header:GetWidth(), expected))
            assert(h:Children(header)[1]:GetWidth() == width, label .. ": a button kept the width of the former layout")
        end
    end
    for _, preserve in ipairs({ false, true }) do
        GF.GetConf("raid").preserveRaidGroups, GF.GetConf("mythicraid").preserveRaidGroups = preserve, preserve
        Enter("raid")
        GF.RebuildAll()
        h:RunTimers()
        if not preserve then
            assert(GF.TogglePriorityUnit("raid2"))
            Enter("party")
            assert(GF.TogglePriorityUnit("party1"))
        end
        for _, kind in ipairs({ "raid", "mythicraid", "raid", "party", "mythicraid", "party", "raid" }) do
            if kind ~= "mythicraid" or supportsMythic then
                for _, between in ipairs({ "alone", "directly" }) do
                    if between == "alone" then Enter(nil) end
                    Enter(kind)
                    Check(kind, ("%s, joined %s%s"):format(kind, between, preserve and ", groups preserved" or ""))
                end
            end
        end
    end
    GF.ClearPriorityPins()
    priority.enabled = false
    GF.GetConf("raid").preserveRaidGroups, GF.GetConf("mythicraid").preserveRaidGroups = false, false
    difficulty = 14
    GF.RebuildAll()
    h:RunTimers()
end

-- The raid difficulty setting stays on Mythic in other content (Blizzard's ReadyCheck.lua asks the instance first).
-- With the Mythic Raid layout off, as in profiles made before it shipped on, taking it there leaves the raid without frames.
if supportsMythic then
    GF.GetConf("mythicraid").enabled = false
    local setting, instanceType, instanceDifficulty
    env.GetRaidDifficultyID = function() return setting end
    env.GetInstanceInfo = function() return "Place", instanceType, instanceDifficulty end
    local function RaidFrames()
        local count = 0
        for key, live in pairs(GF.headers) do
            if tostring(key):match("^raid%d*$") and live:IsVisible() then
                for _, child in ipairs(h:Children(live)) do
                    if child:GetAttribute("unit") and child:IsVisible() then count = count + 1 end
                end
            end
        end
        return count
    end
    local function Zone(kind, number)
        instanceType, instanceDifficulty = kind, number
        h:Event("PLAYER_ENTERING_WORLD", false, false)
        h:RunTimers()
        return GF.GetLiveRaidKind(), RaidFrames()
    end
    h:SetRaid(20)
    for _, case in ipairs({
        { "a battleground", 16, "pvp", 0, "raid", 20 },
        { "Raid Finder", 16, "raid", 17, "raid", 20 },
        { "a Heroic raid", 16, "raid", 15, "raid", 20 },
        { "a Mythic raid", 14, "raid", 16, "mythicraid", 0 },
        { "a Mythic Flex raid", 16, "raid", 233, "mythicraid", 0 },
        { "the open world with the raid set to Mythic", 16, "none", 0, "mythicraid", 0 },
        { "the open world with the raid set to Normal", 14, "none", 0, "raid", 20 },
        { "the open world without a raid difficulty", nil, "none", 0, "raid", 20 },
    }) do
        setting = case[2]
        local kind, frames = Zone(case[3], case[4])
        assert(kind == case[5] and frames == case[6], string.format("%s must use the %s layout with %d frames, got %s with %d",
            case[1], case[5], case[6], kind, frames))
    end
    assert(#h.violations == 0, table.concat(h.violations, "\n"))
end

print("PASS instance_difficulty_layout_smoke " .. flavor .. ": burst, real kind switches, retry, combat and native settle")
