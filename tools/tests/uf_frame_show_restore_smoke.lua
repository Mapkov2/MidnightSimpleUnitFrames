-- Replay real unit-frame OnHide/OnShow hooks and compare the client's resulting
-- subscriptions to a full route compile. Pass "measure" to run on an older tree.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local measure = arg[3] == "measure"
-- Core-kernel instructions for each entire loaded OnShow, including followers.
-- The native registration and filter assertions below apply independently.
local budgets = {
    target = 1760, ["pet/nested-show"] = 844, raid1 = 1522, ["targettarget/native"] = 811,
    ["targettarget/rejected"] = 958, ["targettarget/secret-filter-after-hide"] = 949,
    ["targettarget/alias-after-hide"] = 705, ["raid1/hidden-raid2"] = 1545,
}
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local guidInstalled, playerIsDependent
local world = World.New(root, flavor, { beforeFile = function(path, env)
    if not measure and path:match("MSUF_Feature_GroupPulse%.lua$") then env.GetTimePreciseSec = env.GetTime end
    if guidInstalled then return end
    guidInstalled = true
    local original = env.UnitGUID
    env.UnitGUID = function(unit)
        if unit == "player" or (unit == "targettarget" and playerIsDependent) then return "Player-fixture" end
        return original(unit)
    end
end })
local h = world.h
local UF, env = h.UF, h.env
local function Single(unit)
    env.MSUF_DB[unit].enabled = true
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame.MSUFUnitKey = unit
    UF.AttachFrame(frame, { scope = "single" })
    UF.frames[unit] = frame
    UF.ApplySpec(frame, UF.Config.RefreshUnit(unit), "MSUF_APPLY", true)
    return frame
end

local function Replay(frame, label, compoundFallback, action, swapFilter, onEvent)
    local filters, calls = {}, 0
    local onShow, onHide = assert(frame:GetScript("OnShow")), assert(frame:GetScript("OnHide"))
    local nested, nestedFilters
    local unitWhileHidden = action == "rebind-raid2" and "raid2"
    local register, registerUnit = frame.RegisterEvent, frame.RegisterUnitEvent
    local unregister, unregisterAll = frame.UnregisterEvent, frame.UnregisterAllEvents
    function frame:RegisterEvent(event)
        register(self, event)
        filters[event] = "*"
        calls = calls + 1
    end
    function frame:RegisterUnitEvent(event, unit)
        registerUnit(self, event, unit)
        filters[event] = compoundFallback and unit == "targettarget" and "*" or unit
        calls = calls + 1
        if nested and (not onEvent or onEvent == event) then
            local action = nested
            nested = nil
            if action == "hide" then
                onHide(self)
            elseif action == "rebuild" then
                self._msufActiveElements = {}
                UF.RefreshFrameUnitEventRouting(self)
                nestedFilters = {}
                for name, value in pairs(filters) do nestedFilters[name] = value end
            else
                onShow(self)
            end
        end
    end
    function frame:IsEventRegistered(event)
        local filter = filters[event]
        if compoundFallback == "secret" and filter == "*" then return true, world.Secrets.New("string") end
        if filter and filter ~= "*" then return true, filter end
        return filter ~= nil
    end
    function frame:UnregisterEvent(event)
        unregister(self, event)
        filters[event] = nil
    end
    function frame:UnregisterAllEvents()
        unregisterAll(self)
        for event in pairs(filters) do filters[event] = nil end
    end
    UF.RefreshFrameUnitEventRouting(frame)
    local expected = {}
    for event, filter in pairs(filters) do expected[event] = filter end
    assert(next(expected) ~= nil, label .. " has no subscriptions")
    if frame._msufCoreScope == "group" then
        assert(not expected.PARTY_MEMBER_ENABLE and not expected.PARTY_MEMBER_DISABLE)
    elseif frame.MSUFUnitKey == "pet" and expected.UNIT_PET then
        assert(expected.UNIT_PET == "player", "pet change must be filtered to player")
    end
    if unitWhileHidden then
        h:EnterCombat()
        h.RunSecure(frame.Hide, frame)
    end
    onHide(frame)
    assert(not next(filters) and frame._msufCoreEventsSuspended == true, label .. " stayed subscribed while hidden")
    if unitWhileHidden then
        local old = frame.MSUFUnitKey
        calls = 0
        assert(UF.OnUnitChanged(frame, old, unitWhileHidden))
        assert(calls == 0 and not next(filters), label .. " registered events during hidden reassignment")
        assert(frame._msufCoreEventsSuspended and not frame:IsVisible())
        for event, filter in pairs(expected) do
            if filter == old then expected[event] = unitWhileHidden end
        end
        assert(expected.UNIT_HEALTH == unitWhileHidden, label .. " did not cover a unit-filtered health event")
    end
    if swapFilter then
        compoundFallback = swapFilter
        if swapFilter == "alias" then playerIsDependent = true end
    end
    local compilerCalls, coreInstructions = 0, 0
    local function Hook(event)
        local info = debug.getinfo(2, "Sn")
        if info and info.source:find("/Libs/MSUFUnitFrames/MSUF_UF_Core.lua", 1, true) then
            if event == "count" then coreInstructions = coreInstructions + 1
            elseif event == "call" and info.name == "RegisterFrameEvent" then compilerCalls = compilerCalls + 1 end
        end
    end
    calls = 0
    if not unitWhileHidden then nested = action end
    debug.sethook(Hook, "c", 1)
    if unitWhileHidden then h.RunSecure(frame.Show, frame) end
    onShow(frame)
    debug.sethook()
    local registrations = calls
    if action == "hide" then
        assert(frame._msufCoreEventsSuspended == true and not next(filters), label .. " reactivated a hidden frame")
        return
    end
    if nestedFilters then expected = nestedFilters end
    assert(frame._msufCoreEventsSuspended ~= true and not nested, label .. " never finished its show")
    if swapFilter then
        local actual = filters
        filters = {}
        UF.RefreshFrameUnitEventRouting(frame)
        expected, filters = filters, actual
        if swapFilter == "alias" then assert(filters.UNIT_HEALTH == "player", label .. " lost its new alias")
        else assert(filters.UNIT_HEALTH == nil, label .. " accepted an unfiltered compound event") end
    end
    for event, filter in pairs(expected) do
        assert(filters[event] == filter, label .. " failed to restore " .. event .. " for " .. filter)
    end
    for event in pairs(filters) do assert(expected[event], label .. " added " .. event) end
    if unitWhileHidden then h:LeaveCombat() end
    if not measure then
        assert(compilerCalls == 0, label .. " recompiled " .. compilerCalls .. " subscriptions")
        if flavor == "Mainline" and budgets[label] then
            assert(coreInstructions <= budgets[label], label .. " exceeded its OnShow budget: " .. coreInstructions)
        end
    end
    print(("%s: registrations=%d RegisterFrameEvent=%d coreVM=%d"):format(label, registrations, compilerCalls, coreInstructions))
end

Replay(world.single, "target")
Replay(Single("pet"), "pet/nested-show", false, true)
Replay(world.group, "raid1")
Replay(Single("targettarget"), "targettarget/native")
Replay(Single("targettarget"), "targettarget/rejected", true)
Replay(Single("targettarget"), "targettarget/secret-filter-after-hide", false, false, "secret")
Replay(Single("targettarget"), "targettarget/alias-after-hide", true, false, "alias")
if not measure then
    Replay(Single("target"), "target/hide-during-show", false, "hide")
    Replay(Single("target"), "target/rebuild-during-show", false, "rebuild")
    playerIsDependent = false
    local db = env.MSUF_DB.targettarget
    db.showPortrait, db.portraitMode, db.portraitRender = true, "LEFT", "2D"
    Replay(Single("targettarget"), "targettarget/hide-before-portrait-fallback",
        true, "hide", nil, "UNIT_PORTRAIT_UPDATE")
    Replay(world.group, "raid1/hidden-raid2", false, "rebind-raid2")
    local command, log = assert(env.SlashCmdList.MSUFGROUPPULSE), h.world.prints
    local target = Single("target")
    command("suspendhidden off")
    assert(h.core.PublicGlobals.MSUF_GF_SuspendHidden == false)
    target:GetScript("OnHide")(target)
    assert(target:IsEventRegistered("UNIT_HEALTH") and not target._msufCoreEventsSuspended)
    target:GetScript("OnShow")(target)
    local before = #log
    command("suspendhidden default")
    assert(h.core.PublicGlobals.MSUF_GF_SuspendHidden == nil)
    assert(#log == before + 1 and log[#log]:find("ON for single and group frames", 1, true),
        "default must report suspension for both single and group frames")
    Replay(target, "target/suspendhidden-default")
end
assert(#h.violations == 0, "protected write during show test")
