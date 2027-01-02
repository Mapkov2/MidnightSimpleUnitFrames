-- SecureGroupHeaders creates a plain party member even in combat. The attached
-- target is a separate protected button, created only by the out-of-combat pass.
local root, flavor = assert(arg[1]), arg[2] or "Forever"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local targetNames, additionalButtons = {}, {}
local h = Harness.New(root, flavor, { xmlChildren = true, beforeBoot = function(h)
    h.env.MAX_BOSS_FRAMES = 5
    h.env.AbbreviateNumbers, h.env.AbbreviateLargeNumbers, h.env.BreakUpLargeNumbers = tostring, tostring, tostring
    local origName = h.env.UnitName
    h.env.UnitName = function(u)
        if targetNames[u] ~= nil then return targetNames[u], nil end
        return origName(u)
    end
    local origCreate = h.env.CreateFrame
    h.env.CreateFrame = function(frameType, name, parent, template, ...)
        local frame = origCreate(frameType, name, parent, template, ...)
        if template == "MSUF_GroupAdditionalUnitTemplate" then
            local health = origCreate("StatusBar", nil, frame)
            health.Background = health:CreateTexture(nil, "BACKGROUND")
            health.Name = health:CreateFontString(nil, "OVERLAY")
            frame.Health = health
            local origSetAttr = frame.SetAttribute
            frame.SetAttribute = function(self, key, value)
                origSetAttr(self, key, value)
                local hook = self:GetScript("OnAttributeChanged")
                if hook then hook(self, key, value) end
            end
            additionalButtons[#additionalButtons + 1] = frame
            if h.env.MSUF_GroupAdditionalUnitOnLoad then
                h.env.MSUF_GroupAdditionalUnitOnLoad(frame)
            end
        end
        return frame
    end
end })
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

-- R055B-1: turning off Include your own target hides an already shown own attached bar,
-- and re-sorting player onto a shown bar also hides it out of combat.
conf.targetsIncludePlayer = true
Refresh()
local playerMember, otherMember
for _, member in ipairs(Members()) do
    if member:GetAttribute("unit") == "player" then playerMember = member else otherMember = member end
end
assert(playerMember and otherMember, "fixture: missing player or party member")
playerMember.MSUFTarget:Show()
assert(playerMember.MSUFTarget:IsShown() and playerMember.MSUFTarget._msufWatched == true, "own bar was not shown")
conf.targetsIncludePlayer = false
Refresh()
assert(not playerMember.MSUFTarget:IsShown() and playerMember.MSUFTarget._msufWatched ~= true,
    "turning off Include your own target left the attached bar visible")
conf.targetsIncludePlayer = true
Refresh()
assert(playerMember.MSUFTarget._msufWatched == true, "re-including own target did not re-watch the bar")
conf.targetsIncludePlayer = false
Refresh()
otherMember.MSUFTarget:Show()
otherMember:SetAttribute("unit", "player")
assert(not otherMember.MSUFTarget:IsShown(), "re-sorting player onto a shown bar left it visible")
otherMember:SetAttribute("unit", "party1")

-- R055-2: shifting roster occupants behind an unchanged party1target token repaints identity
-- on GROUP_ROSTER_UPDATE in both attached and standalone layouts, out of combat and in combat.
do
    -- Attached mode (OOC + combat)
    targetNames.party1target = "Anna"
    conf.targetsEnabled, conf.targetsAttach = true, true
    h:SetRoster({ "player", "party1", "party2" })
    Refresh()
    local p1Bar
    for _, member in ipairs(Members()) do
        if member:GetAttribute("unit") == "party1" then p1Bar = member.MSUFTarget end
    end
    assert(p1Bar, "fixture: missing party1 attached target bar")
    p1Bar:Show()
    assert(p1Bar.Name:GetText() == "Anna", "initial attached target name expected Anna, got " .. tostring(p1Bar.Name:GetText()))
    targetNames.party1target = "Bert"
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    assert(p1Bar.Name:GetText() == "Bert", "OOC attached roster shift kept stale target name: " .. tostring(p1Bar.Name:GetText()))
    h:EnterCombat()
    targetNames.party1target = "Cara"
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    assert(p1Bar.Name:GetText() == "Cara", "combat attached roster shift kept stale target name: " .. tostring(p1Bar.Name:GetText()))
    h:LeaveCombat()
    h:RunTimers()

    -- Standalone mode (OOC + combat)
    targetNames.party1target = "Anna"
    conf.targetsAttach = false
    Refresh()
    local standalone1
    for i = 1, #additionalButtons do
        if additionalButtons[i].unit == "party1target" then standalone1 = additionalButtons[i] break end
    end
    assert(standalone1, "fixture: standalone party1target button missing")
    standalone1:Show()
    assert(standalone1.Name:GetText() == "Anna", "initial standalone target name expected Anna, got " .. tostring(standalone1.Name:GetText()))
    targetNames.party1target = "Bert"
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    assert(standalone1.Name:GetText() == "Bert", "OOC standalone roster shift kept stale target name: " .. tostring(standalone1.Name:GetText()))
    h:EnterCombat()
    targetNames.party1target = "Cara"
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    assert(standalone1.Name:GetText() == "Cara", "combat standalone roster shift kept stale target name: " .. tostring(standalone1.Name:GetText()))
    h:LeaveCombat()
    h:RunTimers()
    conf.targetsAttach = true
    targetNames.party1target = nil
end

-- In an instance the header waits for the end of the fight, and the client tells the additional groups first (they registered
-- first): the member who joined in the fight is born after their pass and still gets a bar. Without attached bars the birth
-- asks for no second pass.
for round, attached in ipairs({ true, false }) do
    conf.targetsAttach = attached
    Refresh()
    local refresh, passes = GF.RefreshAdditionalGroups, 0
    GF.RefreshAdditionalGroups = function(...) passes = passes + 1 return refresh(...) end
    local frames, runtime, additional = h.widgets.frames, nil, nil
    for i, candidate in ipairs(frames) do
        local handler = candidate.scripts and candidate.scripts.OnEvent
        local source = handler and debug.getinfo(handler, "S").source or ""
        if source:find("MSUF_UF_Group_Runtime.lua", 1, true) then runtime = i end
        if source:find("MSUF_GroupFrames_Additional.lua", 1, true) then additional = additional or i end
    end
    assert(runtime and additional, "fixture: the two event frames are missing")
    local first, last = math.min(runtime, additional), math.max(runtime, additional)
    local inInstance, runtimeFrame, additionalFrame = env.IsInInstance, frames[runtime], frames[additional]
    frames[first], frames[last] = additionalFrame, runtimeFrame
    env.IsInInstance = function() return true, "party" end
    h:Event("PLAYER_ENTERING_WORLD")
    h:RunTimers()
    h:EnterCombat()
    h:SetRoster({ "player", "party1", "party2", "party3", round == 2 and "party4" or nil })
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    passes = 0
    h:LeaveCombat()
    h:RunTimers()
    assert(attached or passes == 1, "without attached bars the end of the fight ran " .. passes .. " passes")
    local count = 0
    for _, member in ipairs(Members()) do
        local unit = member:GetAttribute("unit")
        if unit and unit ~= "player" then
            count = count + 1
            assert(not attached or Bound(member), unit .. " joined in an instance fight and has no attached target bar after it")
        end
    end
    assert(count == 2 + round, "fixture: " .. count .. " party members after the instance fight")
    env.IsInInstance, frames[runtime], frames[additional] = inInstance, runtimeFrame, additionalFrame
    GF.RefreshAdditionalGroups = refresh
    h:SetRoster({ "player", "party1", "party2" })
    h:Event("PLAYER_ENTERING_WORLD")
    conf.targetsAttach = true
    Refresh()
end

-- An arena team is a raid group for the roster APIs and a party for the frames (Blizzard's ShouldShowArenaParty). Its member
-- targets stay, attached or separate, also with "Use Party layout for raids up to 5 players": raid units on the frames then.
do
    local arena = false
    env.IsActiveBattlefieldArena = function() return arena, arena end
    env.C_PvP = setmetatable({ IsInBrawl = function() return false end }, { __index = env.C_PvP })
    env.UnitInRaid = function(unit) return h.raid and unit == "player" and 1 or nil end
    -- The bars on screen when everybody has a target: a unit watch shows its bar while the unit exists.
    local function Watched()
        local bars, units = {}, {}
        for _, member in ipairs(Members()) do bars[#bars + 1] = member.MSUFTarget end
        for _, bar in ipairs(conf.targetsAttach and bars or additionalButtons) do
            if bar._msufWatched and bar:GetParent():IsShown() and env.UnitExists((bar.unit:gsub("target$", ""))) then
                units[#units + 1] = bar.unit
            end
        end
        return table.concat(units, " ")
    end
    for _, case in ipairs({
        { attach = true, small = false, bars = "party1target party2target" },
        { attach = true, small = true, bars = "raid2target raid3target" },
        { attach = false, small = false, bars = "party1target party2target" },
        { attach = false, small = true, bars = "party1target party2target" },
    }) do
        local where = (case.attach and "attached" or "separate") .. (case.small and ", Party layout for small raids: " or ": ")
        conf.targetsAttach, conf.smallRaidAsParty, conf.targetsIncludePlayer = case.attach, case.small, false
        arena = false
        h:SetRoster({ "player", "party1", "party2" })
        Refresh()
        assert(Watched() == "party1target party2target", where .. "wrong target bars before the arena: " .. Watched())
        arena = true
        h:SetRaid(3, { 2, 3 })
        Refresh()
        assert(Watched() == case.bars, where .. "wrong target bars for an arena team of three: " .. Watched())
    end
    arena = false
    conf.targetsAttach, conf.smallRaidAsParty = true, false
    h:SetRoster({ "player", "party1", "party2" })
    Refresh()
end

-- Attached samples follow eligible members and never travel through the shared pool into Raid.
do
    local function Samples(kind)
        local shown, frames = 0, GF._previewFrames[kind] or {}
        for _, frame in ipairs(frames) do
            for _, child in ipairs(h.widgets.frames) do
                if child._msufIsPreview and child.Name and child:GetParent() == frame and child:IsShown() then shown = shown + 1 end
            end
        end
        return shown .. "/" .. #frames
    end
    local function Show(kind, count, opts)
        assert(GF.ShowPreview(kind, count, opts) == true, "fixture: no " .. kind .. " preview")
        return Samples(kind)
    end
    local savedPlayer, savedInclude = conf.showPlayer, conf.targetsIncludePlayer
    h.core.ExportPublic("MSUF2_GFPagePreviewActive", true)
    conf.showPlayer, conf.targetsIncludePlayer = true, false
    local function PeersOnly()
        assert(Show("party", 5) == "4/5", "excluded player still has a target sample")
        local first = GF._previewFrames.party[1]
        for _, child in ipairs(h.widgets.frames) do
            assert(not (child._msufIsPreview and child.Name and child:GetParent() == first and child:IsShown()),
                "wrong party row excluded")
        end
    end
    PeersOnly()
    conf.targetsIncludePlayer = true
    assert(Show("party", 5) == "5/5")
    conf.targetsIncludePlayer = false
    PeersOnly()
    conf.showPlayer = false
    assert(Show("party", 5) == "4/4", "first peer lost its target in the player's place")
    conf.showPlayer = true
    assert(Show("party", 5, { singleSample = true }) == "1/1", "representative Bars sample lost its target")
    GF.HidePreview("party")
    conf.targetsIncludePlayer = true
    local hides = 0
    local function CountHides()
        for _, frame in ipairs(GF._previewFrames.party) do
            for _, child in ipairs(h.widgets.frames) do
                if child._msufIsPreview and child.Name and child:GetParent() == frame and child:IsShown() then
                    local hide = child.Hide
                    child.Hide = function(self)
                        hides = hides + 1
                        return hide(self)
                    end
                end
            end
        end
    end
    for _, when in ipairs({ "opened", "reopened" }) do
        local got = Show("party", 5)
        assert(got == "5/5", "the " .. when .. " party preview shows attached target bars on " .. got .. " frames")
        if when == "opened" then CountHides() end
        hides = 0
        GF.HidePreview("party")
        assert(hides == 5, "closing five targets used " .. hides .. " hides")
    end
    assert(Show("party", 1) == "1/1" and Show("party", 5) == "5/5", "a grown party preview misses attached target bars: " .. Samples("party"))
    hides = 0
    h:EnterCombat()
    assert(hides == 5, "combat closed five targets with " .. hides .. " hides")
    assert(Samples("party") == "0/0" and GF.ShowPreview("party", 5) == false, "the party preview stayed in combat")
    h:LeaveCombat()
    h:RunTimers()
    assert(Show("party", 5) == "5/5", "after combat the party preview misses attached target bars: " .. Samples("party"))
    -- The Bars page: one party and one raid sample. Then the Party page without Show player and a change to Raid or Mythic Raid.
    hides = 0
    assert(Show("party", 1) == "1/1")
    assert(hides == 4, "shrinking five targets to one used " .. hides .. " hides")
    GF.HideAdditionalGroupPreview("party")
    assert(hides == 5 and Samples("party") == "0/1", "standalone cleanup missed the last target")
    assert(Show("raid", nil, { singleSample = true }) == "0/1", "a shrunk party preview left its target bar on a raid sample")
    GF.HidePreview("raid")
    for _, kind in ipairs({ "raid", "mythicraid" }) do
        conf.showPlayer = true
        assert(Show("party", 5) == "5/5")
        conf.showPlayer = false
        assert(GF.RefreshPreviewLayout("party") == true and Samples("party") == "4/4", "fixture: party preview " .. Samples("party"))
        GF.HidePreview("party")
        local got = Show(kind, 5, { immediate = true })
        assert(got == "0/5", "a shrunk party preview left its target bar on a " .. kind .. " sample: " .. got)
        GF.HidePreview(kind)
    end
    GF.HidePreview("party")
    h.core.ExportPublic("MSUF2_GFPagePreviewActive", false)
    conf.showPlayer, conf.targetsIncludePlayer = savedPlayer, savedInclude
    Refresh()
    local live = 0
    for _, member in ipairs(Members()) do
        local unit = member:GetAttribute("unit")
        if unit and unit ~= "player" and Bound(member) then live = live + 1 end
    end
    assert(live == 2, "after the previews " .. live .. " of 2 live party members have their attached target bar")
end

assert(#h.violations == 0, "protected write in combat: " .. tostring(h.violations[1]))

-- On leaving a group the solo header and the shared extras must still agree.
do
    local difficulty = 14
    local w = Harness.New(root, flavor, { xmlChildren = true, beforeBoot = function(world)
        local e = world.env
        e.MAX_BOSS_FRAMES, e.TotemFrame = 5, false
        e.UnitLevel = function() return 49 end
        e.UnitPowerMax = function() return 100 end
        e.UnitPower = function() return 75 end
        e.UnitClass = function() return "Priest", "PRIEST", 5 end
        e.GetInstanceInfo = function() return "Outside", "none", 0 end
        e.GetRaidDifficultyID = function() return difficulty end
        local exists = e.UnitExists
        e.UnitExists = function(unit) return unit == "pet" or exists(unit) end
        e.UnitGroupRolesAssigned = function(unit)
            return (unit == "raid1" or unit == "player") and "HEALER" or "DAMAGER"
        end
    end })
    local gf, public = w.GF, w.core.PublicGlobals
    local kinds = { "party", "raid" }
    if w.core.Client.SupportsGroupKind("mythicraid") then kinds[3] = "mythicraid" end
    local pets, row
    local function CheckExtras(kind, unit)
        local mana = assert(public.MSUF_GroupAdditional_HealerMana)
        for _, frame in ipairs(w.widgets.frames) do
            if frame.frameName == "MSUF_GroupAdditional_Pets" then pets = frame end
            if frame:GetParent() == mana and frame.bar then row = frame end
        end
        assert(public.MSUF_GroupAdditional_PetsBlock:IsShown() and pets and pets:IsShown()
            and pets._msufAdditionalKind == kind, kind .. " lost pets for " .. unit)
        assert(mana:IsShown() and row and row:IsShown() and row.unit == unit and row._msufKind == kind,
            kind .. " lost healer mana for " .. unit)
    end
    for _, kind in ipairs(kinds) do
        for _, key in ipairs(kinds) do
            local c = gf.GetConf(key)
            c.enabled, c.showSolo, c.showPlayer = key == kind, key == kind, true
            c.petsEnabled, c.healerManaEnabled, c.rangeFadeEnabled = key == kind, key == kind, false
            gf.InvalidateCompiledSpecs(key)
        end
        difficulty = kind == "mythicraid" and 16 or 14
        if kind == "party" then w:SetRoster({ "player", "party1" }) else w:SetRaid(8) end
        gf.RefreshHeaderLayout()
        w:Event("GROUP_ROSTER_UPDATE")
        w:RunTimers()
        CheckExtras(kind, kind == "party" and "player" or "raid1")
        w:SetRoster({ "player" })
        w:Event("GROUP_ROSTER_UPDATE")
        w:RunTimers()
        local header = gf.headers[kind == "party" and "party" or "raid"]
        assert(gf.GetLiveGroupKind() == nil and gf.WantsLiveGroupKind(kind) and header:IsShown()
            and header._msufGFKind == kind and header:GetAttribute("child1"):GetAttribute("unit") == "player")
        CheckExtras(kind, "player")
        local queued = #w.widgets.timers
        gf.RequestAdditionalGroupsKind(nil)
        assert(#w.widgets.timers == queued, kind .. " queued a redundant solo refresh")
        if kind ~= "party" then
            local party = gf.GetConf("party")
            party.enabled, party.showSolo, party.petsEnabled, party.healerManaEnabled = true, true, true, true
            gf.RefreshAdditionalGroups()
            CheckExtras("party", "player")
            local housing = w.env.C_Housing
            w.env.C_Housing = { IsInsideHouseOrPlot = function() return true end }
            party.hideInHousing = true
            gf.RefreshAdditionalGroups()
            CheckExtras(kind, "player")
            w.env.C_Housing, party.hideInHousing, party.enabled = housing, false, false
            gf.RefreshAdditionalGroups()
            CheckExtras(kind, "player")
            gf.GetConf(kind).showPlayer = false
            gf.RefreshAdditionalGroups()
            assert(not pets:IsShown() and not row.unit and not row:IsShown(), kind .. " retained a hidden solo layout")
        end
    end
    assert(#w.eventErrors == 0 and #w.violations == 0, w.eventErrors[1] or w.violations[1])
end

-- One shown bar for party1's target, on its member's frame or in the separate block. `target` is what the client answers
-- for party1target; a unit watch shows its frame when the unit exists and hides it otherwise, as SecureStateDriver does.
-- everyone: a full party with your own target included, and every one of the five has a target.
local NewCurve = dofile(root .. "/tools/tests/health_tick_world.lua").NewCurve
-- The class of a player the client hides from addons (arena, other restricted PvP).
local HIDDEN_CLASS = newproxy()
local function TargetWorld(attached, everyone)
    local target, tickers = { class = "MAGE", hp = 100, dead = false, deadReads = 0 }, {}
    local w = Harness.New(root, flavor, { xmlChildren = true, beforeBoot = function(w)
        local wenv, M = w.env, w.widgets.Methods
        wenv.issecretvalue = function(value)
            return rawequal(value, HIDDEN_CLASS) or target.secret ~= nil and rawequal(value, target.secret)
        end
        -- The client shows a new frame unless its template hides it.
        local create = wenv.CreateFrame
        wenv.CreateFrame = function(kind, name, parent, template, ...)
            local frame = create(kind, name, parent, template, ...)
            if template == "MSUF_GroupAdditionalUnitTemplate" or not template and parent == wenv.UIParent then frame.shown = true end
            return frame
        end
        local newTicker = wenv.C_Timer.NewTicker
        wenv.C_Timer.NewTicker = function(delay, callback, ...)
            local ticker = newTicker(delay, callback, ...)
            if debug.getinfo(callback, "S").source:find("GroupFrames_Additional", 1, true) then
                tickers[#tickers + 1] = { ticker = ticker, run = callback }
            end
            return ticker
        end
        local function Answer(name, read)
            local base = wenv[name]
            wenv[name] = function(unit, ...)
                if unit == "party1target" then return read() end
                return base(unit, ...)
            end
        end
        local function Yes() return true end
        Answer("UnitExists", Yes)
        local exists = wenv.UnitExists
        wenv.UnitExists = function(unit)
            return everyone and (unit == "target" or tostring(unit):find("^party%dtarget$") ~= nil) or exists(unit)
        end
        Answer("UnitIsConnected", Yes)
        Answer("UnitIsPlayer", function() return not target.npc end)
        Answer("UnitReaction", function() return 2 end)
        Answer("UnitName", function() return "Target" end)
        Answer("UnitClass", function() return target.class, target.class, 1 end)
        Answer("UnitHealth", function() return target.secret or target.hp end)
        Answer("UnitHealthMax", function() return 100 end)
        Answer("UnitIsDeadOrGhost", function()
            target.deadReads = target.deadReads + 1
            return target.dead
        end)
        wenv.RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 }, PRIEST = { r = 0.9, g = 0.9, b = 0.9 },
            WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
        M.SetStatusBarColor = function(bar, r, g, b) bar.color, bar.colorWrites = { r, g, b }, (bar.colorWrites or 0) + 1 end
        M.GetStatusBarColor = function(bar) return unpack(bar.color or { 1, 1, 1 }) end
        -- A pushed colour change also anchors Blizzard's totem frame.
        wenv.TotemFrame = create("Frame", "TotemFrame", wenv.UIParent)
        -- The painters read a unit through the number curves; the colour curve is only their fallback.
        wenv.C_CurveUtil = { CreateCurve = NewCurve, CreateColorCurve = function()
            return { AddPoint = function() end, GetType = function() return 0 end }
        end }
        wenv.UnitHealthPercent = function(unit, _, curve)
            local percent = unit == "party1target" and target.hp / 100 or 1
            return curve and curve:Evaluate(percent) or percent
        end
        wenv.RegisterUnitWatch = function(frame)
            local was, now = frame:IsShown(), wenv.UnitExists(frame.unit) == true
            frame:SetShown(now)
            local script = was ~= now and frame.scripts[now and "OnShow" or "OnHide"]
            if script then script(frame) end
        end
    end })
    local party = w.GF.GetConf("party")
    party.enabled, party.showSolo, party.targetsEnabled, party.targetsAttach = true, true, true, attached
    party.targetsIncludePlayer = everyone == true
    w.env.MSUF_DB.general.barMode = "class"
    local function Repaint()
        w.GF.RefreshAll()
        w:Event("GROUP_ROSTER_UPDATE")
        w:RunTimers()
    end
    w:SetRoster(everyone and { "player", "party1", "party2", "party3", "party4" } or { "player", "party1" })
    Repaint()
    local bar
    for _, frame in ipairs(w.widgets.frames) do
        if frame.unit == "party1target" and frame.Name and (frame._msufMemberTarget == true) == attached then bar = frame end
    end
    assert(bar and bar:IsVisible(), "fixture: no shown bar for party1's target")
    -- Runs the live target tickers once and returns how many there are.
    function w.Tick()
        local ran = 0
        for _, entry in ipairs(tickers) do
            if not entry.ticker.cancelled then
                ran = ran + 1
                entry.run()
            end
        end
        return ran
    end
    return bar, target, party, Repaint, w
end
local function Colour(bar) return ("%.2f %.2f %.2f"):format(bar.Health:GetStatusBarColor()) end
local function NameColour(r, g, b) return ("%.2f %.2f %.2f"):format(r, g, b) end
local function Retarget(bar) bar:GetScript("OnEvent")(bar, "UNIT_TARGET", "party1") end

for _, attached in ipairs({ true, false }) do
    local where = attached and "attached: " or "separate: "
    -- The own colour writes past the shared status colour cache; leaving it must bring the class colour back.
    local bar, target, party, Repaint, world = TargetWorld(attached)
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

    -- Bar mode Gradient: the Colors page writes a colour and pushes it, which recompiles the group settings in place.
    local general = world.env.MSUF_DB.general
    general.barMode = "gradient"
    for _, high in ipairs({ { 0, 1, 0 }, { 0, 0, 1 } }) do
        general.healthGradientHighR, general.healthGradientHighG, general.healthGradientHighB = unpack(high)
        world.core._colorsAPI.PushVisualUpdates()
        world:RunTimers()
        assert(Colour(bar) == ("%.2f %.2f %.2f"):format(unpack(high)),
            where .. "a target at full health is not in the new High colour of the gradient: " .. Colour(bar))
    end

    -- "Player Name Color: Class color" names player characters only; an NPC follows "NPC / Boss Name Color".
    general.nameColorMode, general.nameClassColor = "CLASS", true
    local plain = NameColour(1, 1, 1)
    for _, case in ipairs({
        { expected = "0.25 0.78 0.92", what = "a mage target's name is not in its class colour: " },
        { npc = true, expected = plain, what = "an NPC target's name is in a class colour: " },
        { npc = true, npcClass = true, expected = "0.25 0.78 0.92", what = "an NPC target's name ignores the NPC class colour: " },
        { class = HIDDEN_CLASS, expected = plain, what = "the name of a player whose class is hidden left the font colour: " },
    }) do
        target.npc, target.class, general.nameNpcClassColor = case.npc, case.class or "MAGE", case.npcClass == true
        world.core._colorsAPI.PushVisualUpdates()
        world:RunTimers()
        local shown = NameColour(bar.Name:GetTextColor())
        assert(shown == case.expected, where .. case.what .. shown)
    end

    -- party1's target dies and comes back while it stays targeted: only the ticker can see it. `secret`: with health
    -- the addon cannot read, as on the current clients.
    for _, secret in ipairs({ true, false }) do
        local case = where .. (secret and "secret health: " or "readable health: ")
        local w
        bar, target, party, Repaint, w = TargetWorld(attached)
        -- Twice: the second pass sees the same values as the first.
        local function Tick()
            assert(w.Tick() == 1 and w.Tick() == 1, case .. "expected one running target ticker")
        end
        local function Health(hp, dead)
            target.hp, target.dead, target.secret = hp, dead, secret and newproxy() or nil
        end
        target.class = "PRIEST"
        Health(100, false)
        Retarget(bar)
        local reads = target.deadReads
        Tick()
        assert(Colour(bar) == "0.90 0.90 0.90" and target.deadReads == reads, case .. "the ticker asked a living target for its death")
        Health(0, true)
        if secret then Retarget(bar) else Tick() end
        assert(Colour(bar) == "0.35 0.35 0.35", case .. "a dead target is not grey: " .. Colour(bar))
        Health(60, false)
        Tick()
        assert(Colour(bar) == "0.90 0.90 0.90", case .. "a revived target stays grey: " .. Colour(bar))
        target.npc = true
        Health(0, true)
        Retarget(bar)
        assert(Colour(bar) == "0.35 0.35 0.35", case .. "the newly targeted dead NPC is not grey")
        Health(60, false)
        reads = target.deadReads
        Tick()
        assert(Colour(bar) == "0.85 0.10 0.10", case .. "a revived NPC stayed grey: " .. Colour(bar))
        assert(target.deadReads == reads + 1, case .. "NPC revival did not reuse the ticker's death read")
        target.npc = nil
        party.targetsColorMode, party.targetsColorR, party.targetsColorG, party.targetsColorB = "CUSTOM", 1, 0, 0
        Health(0, true)
        Repaint()
        reads = target.deadReads
        Tick()
        assert(Colour(bar) == "1.00 0.00 0.00" and target.deadReads == reads, case .. "the ticker follows the death of a bar in the own colour")
    end
    -- A reload while every target exists: no bar changes its visibility, and the ticker still has to run.
    local w
    bar, target, party, Repaint, w = TargetWorld(attached, true)
    assert(w.Tick() == 1, where .. "the target ticker does not run when every target exists from the start")
    Repaint()
    assert(w.Tick() == 1, where .. "a refresh changed the number of target tickers")
    target.class, target.hp, target.dead, target.secret = "PRIEST", 0, true, newproxy()
    Retarget(bar)
    assert(Colour(bar) == "0.35 0.35 0.35", where .. "a dead target is not grey in a full party: " .. Colour(bar))
    target.hp, target.dead, target.secret = 60, false, newproxy()
    assert(w.Tick() == 1 and Colour(bar) == "0.90 0.90 0.90", where .. "a revived target stays grey in a full party: " .. Colour(bar))
    party.targetsEnabled = false
    Repaint()
    assert(w.Tick() == 0, where .. "the target ticker runs without a target bar")

    -- A separate own target stays bound when a solo raid joins a Party layout with Show player off.
    if not attached then
        party.targetsEnabled, party.showPlayer = true, false
        w:SetRoster({ "player" })
        Repaint()
        local holder = assert(w.core.PublicGlobals.MSUF_GroupAdditional_Targets)
        local own
        for _, frame in ipairs(w.widgets.frames) do
            if frame:GetParent() == holder and frame.unit == "target" then own = frame break end
        end
        local function CheckOwnTarget(label)
            assert(own and own:IsVisible() and own.unit == "target" and own._msufWatched == true
                and own:IsEventRegistered("PLAYER_TARGET_CHANGED"), label .. " lost the separate own target")
        end
        CheckOwnTarget("solo Party")
        for _, kind in ipairs({ "raid", "mythicraid" }) do
            if kind == "raid" or w.core.Client.SupportsGroupKind(kind) then
                local raid = w.GF.GetConf(kind)
                raid.enabled, raid.showSolo, raid.showPlayer = true, true, true
                Repaint()
                assert(w.GF.GetLiveGroupKind() == nil and w.GF.WantsLiveGroupKind(kind))
                CheckOwnTarget("solo Party with " .. kind)
                raid.enabled = false
            end
        end
    end

    -- Group Frames turned off while running: the target bars stop with the module and stay off.
    bar, _, _, Repaint, w = TargetWorld(attached)
    assert(w.Tick() == 1 and bar._msufWatched == true, where .. "fixture: the target bar does not run before the stop")
    assert(w.core.Lifecycle.SetSystemWantedOff("groupframes", true) == true, where .. "the module switch was refused")
    for pass = 1, 2 do
        assert(w.Tick() == 0 and not bar:IsShown() and bar._msufWatched ~= true and next(bar.events) == nil,
            where .. "a target bar still runs with Group Frames off")
        Repaint()
    end
end

-- A pet wears its owner's class, but only its own death and connection gray it. The background matches the health colour,
-- so it shows the status colour even while the bar is empty. `secret`: with health the addon cannot read.
for _, secret in ipairs({ false, true }) do
    local OWNER, GREY = "0.67 0.83 0.45", "0.35 0.35 0.35"
    local pet, owner = { hp = 90, deadReads = 0 }, { class = "HUNTER" }
    local w = Harness.New(root, flavor, { xmlChildren = true, beforeBoot = function(world)
        local e = world.env
        e.MAX_BOSS_FRAMES, e.TotemFrame = 5, false
        e.issecretvalue = function(value) return rawequal(value, HIDDEN_CLASS) or pet.secret ~= nil and rawequal(value, pet.secret) end
        local function Answer(name, petRead, ownerRead)
            local base = e[name]
            e[name] = function(unit, ...)
                if unit == "partypet1" then return petRead() end
                if unit == "party1" and ownerRead then return ownerRead() end
                return base(unit, ...)
            end
        end
        Answer("UnitExists", function() return true end)
        Answer("UnitIsConnected", function() return not pet.offline end, function() return not owner.offline end)
        Answer("UnitIsPlayer", function() return false end, function() return true end)
        Answer("UnitReaction", function() return 5 end)
        Answer("UnitClass", function() return "WARRIOR", "WARRIOR", 1 end, function() return owner.class, owner.class, 3 end)
        Answer("UnitHealth", function() return pet.secret or pet.hp end)
        Answer("UnitHealthMax", function() return 100 end)
        Answer("UnitIsDeadOrGhost", function()
            pet.deadReads = pet.deadReads + 1
            return pet.dead == true
        end, function() return owner.dead == true end)
        e.RAID_CLASS_COLORS = { HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, WARRIOR = { r = 0.78, g = 0.61, b = 0.43 } }
        e.C_ClassColor = { GetClassColor = function(token)
            assert(rawequal(token, HIDDEN_CLASS), "the native class colour lookup got another token")
            return { GetRGB = function() return 0.11, 0.22, 0.33 end }
        end }
    end })
    local party = w.GF.GetConf("party")
    party.enabled, party.petsEnabled, party.barBgColorMode, party.gfBarMode = true, true, "match_health", "class"
    w:SetRoster({ "player", "party1" })
    local function Repaint()
        w.GF.InvalidateCompiledSpecs("party")
        w.GF.RefreshAll()
        w:Event("GROUP_ROSTER_UPDATE")
        w:RunTimers()
    end
    Repaint()
    local header
    for _, frame in ipairs(w.widgets.frames) do
        if frame.frameName == "MSUF_GroupAdditional_Pets" then header = frame end
    end
    assert(header, "fixture: no pet header")
    -- The client's pet header makes this button; it exists by UnitExists alone, also for a dead pet.
    local bar = w.env.CreateFrame("Button", nil, header, "MSUF_GroupAdditionalUnitTemplate")
    header:SetAttribute("child1", bar)
    bar:SetAttribute("unit", "partypet1")
    bar:Show()
    Repaint()
    local health = secret and "secret health: " or "readable health: "
    local function Check(expected, what)
        local back = ("%.2f %.2f %.2f"):format(bar.bg:GetVertexColor())
        assert(Colour(bar) == expected and back == expected,
            health .. what .. ": bar " .. Colour(bar) .. ", background " .. back .. ", expected " .. expected)
    end
    local function Event(event) bar:GetScript("OnEvent")(bar, event, "partypet1") end
    local function Health(hp, dead)
        pet.hp, pet.dead, pet.secret = hp, dead, secret and newproxy() or nil
        Event("UNIT_HEALTH")
    end
    assert(bar.unit == "partypet1" and bar:IsVisible(), "fixture: the pet bar is not bound")
    Check(OWNER, "a living pet is not in its owner's class colour")
    Health(0, true)
    Check(GREY, "a dead pet with a living owner")
    Repaint()
    Check(GREY, "a dead pet after a roster update")
    Health(60, false)
    Check(OWNER, "a revived pet")
    Health(0, true)
    Event("UNIT_NAME_UPDATE")
    Health(60, false)
    Check(OWNER, "a pet revived after an identity paint while dead")
    Health(0, true)
    pet.hp, pet.dead, pet.secret = 60, false, nil
    Event("UNIT_HEALTH")
    Check(OWNER, "a pet that died, revived with readable health")
    -- Health of a living pet paints no colour, and asks for its death only while that health cannot be read.
    local paints, set, reads = 0, bar.Health.SetStatusBarColor, pet.deadReads
    bar.Health.SetStatusBarColor = function(...) paints = paints + 1 return set(...) end
    for hp = 61, 70 do Health(hp, false) end
    assert(paints == 0 and pet.deadReads - reads == (secret and 10 or 0),
        health .. "living pet: " .. paints .. " colour writes, " .. (pet.deadReads - reads) .. " death reads in 10 health events")
    Event("UNIT_NAME_UPDATE")
    assert(paints == 0, health .. "an unchanged pet colour was written again")
    bar.Health.SetStatusBarColor = nil
    for _, field in ipairs({ "dead", "offline" }) do
        owner[field] = true
        Event("UNIT_NAME_UPDATE")
        Check(OWNER, "a living pet whose owner is " .. field)
        owner[field] = nil
    end
    pet.offline = true
    Event("UNIT_CONNECTION")
    Check(GREY, "a disconnected pet")
    pet.offline = nil
    Event("UNIT_CONNECTION")
    Check(OWNER, "a reconnected pet")
    -- The other bar modes never ask the owner.
    party.gfBarMode = "unified"
    Repaint()
    local unified = Colour(bar)
    assert(unified ~= OWNER, "fixture: the unified mode is not on")
    Health(0, true)
    Check(GREY, "a dead pet in the unified mode")
    Health(60, false)
    Check(unified, "a revived pet in the unified mode")
    party.gfBarMode, owner.class = "class", HIDDEN_CLASS
    Repaint()
    assert(Colour(bar) == "0.11 0.22 0.33", health .. "a pet lost the native colour of its owner's hidden class: " .. Colour(bar))
    owner.class = "HUNTER"
    Event("UNIT_NAME_UPDATE")
    Check(OWNER, "a pet whose owner's class is readable again")
    -- Pet frames off: the bar listens to nothing.
    party.petsEnabled = false
    Repaint()
    assert(not bar.unit and next(bar.events) == nil, health .. "a pet bar still listens with pet frames off")
    assert(#w.eventErrors == 0 and #w.violations == 0, table.concat(w.eventErrors, "\n") .. table.concat(w.violations, "\n"))
end

-- R055B-3: first standalone build with own target included and all buttons already shown
-- must start the 0.2 s target health ticker without waiting for a visibility transition.
do
    local hpByUnit = { party1target = 77 }
    local created, targetTickers = {}, {}
    local h2 = Harness.New(root, flavor, { xmlChildren = true, beforeBoot = function(w)
        w.env.MAX_BOSS_FRAMES = 5
        w.env.UnitIsPlayer = function(unit) return unit ~= "boss1" end
        w.env.UnitReaction = function(unit) return unit == "boss1" and 5 or 2 end
        w.env.UnitIsDeadOrGhost = function() return false end
        w.env.RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, HUNTER = { r = 0.67, g = 0.83, b = 0.45 } }
        local origTicker = w.env.C_Timer.NewTicker
        w.env.C_Timer.NewTicker = function(delay, cb, iter)
            local tk = origTicker(delay, cb, iter)
            if delay == 0.2 then targetTickers[#targetTickers + 1] = tk end
            return tk
        end
        local origHP = w.env.UnitHealth
        w.env.UnitHealth = function(u)
            if hpByUnit[u] ~= nil then return hpByUnit[u] end
            return origHP(u)
        end
        local origCreate = w.env.CreateFrame
        w.env.CreateFrame = function(frameType, name, parent, template, ...)
            local frame = origCreate(frameType, name, parent, template, ...)
            if template == "MSUF_GroupAdditionalUnitTemplate" then
                local health = origCreate("StatusBar", nil, frame)
                health.Background = health:CreateTexture(nil, "BACKGROUND")
                health.Name = health:CreateFontString(nil, "OVERLAY")
                frame.Health = health
                local origSetAttr = frame.SetAttribute
                frame.SetAttribute = function(self, key, value)
                    origSetAttr(self, key, value)
                    local hook = self:GetScript("OnAttributeChanged")
                    if hook then hook(self, key, value) end
                end
                created[#created + 1] = frame
                if w.env.MSUF_GroupAdditionalUnitOnLoad then
                    w.env.MSUF_GroupAdditionalUnitOnLoad(frame)
                end
            end
            return frame
        end
    end })
    local c2 = h2.GF.GetConf("party")
    c2.enabled, c2.showSolo, c2.targetsEnabled, c2.targetsAttach, c2.targetsIncludePlayer = true, true, true, false, true
    h2:SetRoster({ "player", "party1", "party2", "party3", "party4" })
    h2.GF.InvalidateCompiledSpecs("party")
    h2.GF.RefreshHeaderLayout()
    local beforeCount = #targetTickers
    h2:Event("GROUP_ROSTER_UPDATE")
    h2:RunTimers()
    local function ActiveTickers()
        local out = {}
        for i = beforeCount + 1, #targetTickers do
            local tk = targetTickers[i]
            if not (tk.cancelled or (tk.IsCancelled and tk:IsCancelled())) then out[#out + 1] = tk end
        end
        return out
    end
    local liveTickers = ActiveTickers()
    assert(#liveTickers == 1, "standalone targets expected 1 active health ticker, got " .. #liveTickers)
    local btn1
    for i = 1, #created do if created[i].unit == "party1target" then btn1 = created[i] break end end
    assert(btn1 and btn1.Health:GetValue() == 77, "initial standalone target health expected 77")
    hpByUnit.party1target = 31
    for i = 1, #liveTickers do
        (liveTickers[i].callback or liveTickers[i].fn or liveTickers[i][2])(liveTickers[i])
    end
    assert(btn1.Health:GetValue() == 31, "standalone target health stayed frozen at " .. tostring(btn1.Health:GetValue()))
    for i = 1, #created do
        created[i]:Hide()
        local onHide = created[i]:GetScript("OnHide")
        if onHide then onHide(created[i]) end
    end
    assert(#ActiveTickers() == 0, "target ticker stayed alive after hiding all standalone buttons")

    -- "Player Name Color: Custom color" is one colour for every name, also on the samples of the member targets and group pets.
    local general = h2.env.MSUF_DB.general
    general.nameColorMode, general.nameColorR, general.nameColorG, general.nameColorB = "CUSTOM", 0.25, 0.5, 0.75
    h2.GF.RefreshColors()
    h2:RunTimers()
    for _, prefix in ipairs({ "targets", "pets" }) do
        local samples = h2.GF.RenderAdditionalPreview(h2.env.UIParent, "party", prefix, 5, { showDisabled = true })
        local shown = NameColour(samples.buttons[1].Name:GetTextColor())
        assert(shown == "0.25 0.50 0.75", "the sample of " .. prefix .. " ignores the shared custom name colour: " .. shown)
    end
    general.nameColorMode = "DEFAULT"

    -- The extra blocks take their shadow from the same group spec as regular members.
    -- Reusing the preview must also clear an old shadow when it is turned off.
    do
        local oldShadow, oldSlug = general.textBackdrop, general.fontSlug
        local opacity, distance = general.fontShadowOpacity, general.fontShadowDistance
        general.fontSlug, general.fontShadowOpacity, general.fontShadowDistance = false, 0.65, 2
        for _, enabled in ipairs({ true, false }) do
            general.textBackdrop = enabled
            h2.GF.InvalidateCompiledSpecs("party")
            local function Shadow(region, label)
                local x, y = region:GetShadowOffset()
                local _, _, _, a = region:GetShadowColor()
                local expected = enabled and 2 or 0
                assert(x == expected and y == -expected and (not enabled or math.abs(a - 0.65) < 0.001), label .. " missed group shadow")
            end
            for _, prefix in ipairs({ "targets", "pets", "healerMana" }) do
                local samples = h2.GF.RenderAdditionalPreview(h2.env.UIParent, "party", prefix, 5, { showDisabled = true })
                Shadow(samples.buttons[1].Name, prefix)
                if prefix == "healerMana" then Shadow(samples.buttons[1].Value, "healer mana value") end
            end
        end
        general.textBackdrop, general.fontSlug = oldShadow, oldSlug
        general.fontShadowOpacity, general.fontShadowDistance = opacity, distance
        h2.GF.InvalidateCompiledSpecs("party")
    end

    -- A pooled pet sample reserves the same icon row as the live header, including after a resize or toggle.
    do
        local oldWidth, oldHeight, oldHoTs = c2.petsWidth, c2.petsHeight, c2.petsHoTsEnabled
        local oldEnabled = c2.petsEnabled
        c2.petsEnabled = true
        local first
        local function CheckPetName(width, height, enabled, expectedRight)
            c2.petsWidth, c2.petsHeight, c2.petsHoTsEnabled = width, height, enabled
            local pets = h2.GF.RenderAdditionalPreview(h2.env.UIParent, "party", "pets", 5)
            first = first or pets.buttons[1]
            assert(first == pets.buttons[1], "pet sample was replaced")
            local name = first.Name
            for i = name:GetNumPoints(), 1, -1 do
                local point, parent, relative, x = name:GetPoint(i)
                if point == "RIGHT" then
                    assert(parent == first.Health and relative == "RIGHT" and x == expectedRight,
                        "pet preview name right offset expected " .. expectedRight .. ", got " .. tostring(x))
                    return
                end
            end
            error("pet preview name missing right anchor")
        end
        CheckPetName(100, 24, false, -3)
        CheckPetName(100, 24, true, -54)
        CheckPetName(160, 20, true, -71)
        CheckPetName(160, 20, false, -3)
        c2.petsEnabled = oldEnabled
        c2.petsWidth, c2.petsHeight, c2.petsHoTsEnabled = oldWidth, oldHeight, oldHoTs
    end

    -- The visibility driver hides allied boss buttons while the boss is hostile.
    if h2.GF.ADDITIONAL_HAS_BOSS_UNITS then
        local origRole = h2.GF.GetUnitGroupRole
        h2.GF.GetUnitGroupRole = function() return "HEALER" end
        c2.friendlyBossEnabled, c2.friendlyBossHealerOnly = true, true
        h2:Event("GROUP_ROSTER_UPDATE")
        h2:RunTimers()
        local boss1
        for i = 1, #created do
            if created[i].unit == "boss1" then boss1 = created[i] break end
        end
        assert(boss1, "fixture: allied boss1 button missing")
        local registrations, register = 0, boss1.RegisterUnitEvent
        boss1.RegisterUnitEvent = function(self, event, unit, ...)
            assert(unit == "boss1", "allied boss subscribed to the wrong unit")
            registrations = registrations + 1
            return register(self, event, unit, ...)
        end
        local setValueCalls, origSetValue = 0, boss1.Health.SetValue
        boss1.Health.SetValue = function(self, v, ...)
            setValueCalls = setValueCalls + 1
            return origSetValue(self, v, ...)
        end
        -- Hostile boss: visibility driver hides the button.
        boss1:Hide()
        local onHide = boss1:GetScript("OnHide")
        if onHide then onHide(boss1) end
        setValueCalls = 0
        for v = 1, 50 do
            hpByUnit.boss1 = v
            h2:Event("UNIT_HEALTH", "boss1")
        end
        assert(setValueCalls == 0, "hidden hostile boss button repainted " .. setValueCalls .. " times")
        -- Friendly boss: visibility driver shows the button, paints fresh HP and listens.
        hpByUnit.boss1 = 42
        boss1:Show()
        local onShow = boss1:GetScript("OnShow")
        if onShow then onShow(boss1) end
        assert(boss1.Health:GetValue() == 42, "shown friendly boss did not repaint fresh health")
        assert(registrations == 4, "showing an allied boss must bind its four unit events once")
        -- An allied boss is an NPC: with "Player Name Color: Class color" its name and its sample still follow "NPC / Boss Name
        -- Color". The boss is a warrior, the sample a hunter.
        local names = h2.env.MSUF_DB.general
        names.nameColorMode, names.nameClassColor = "CLASS", true
        for _, case in ipairs({
            { mode = "Font color", live = "1.00 1.00 1.00", sample = "1.00 1.00 1.00" },
            { mode = "NPC colors", npc = true, live = "0.00 1.00 0.00", sample = "0.00 1.00 0.00" },
            { mode = "Class color", npcClass = true, live = "0.78 0.61 0.43", sample = "0.67 0.83 0.45" },
            { mode = "Custom color", tint = true, live = "0.25 0.50 0.75", sample = "0.25 0.50 0.75" },
        }) do
            names.npcNameRed, names.nameNpcClassColor = case.npc == true, case.tint and "CUSTOM" or case.npcClass == true
            if case.tint then names.npcNameColorR, names.npcNameColorG, names.npcNameColorB = 0.25, 0.5, 0.75 end
            h2.GF.RefreshColors()
            h2:RunTimers()
            local samples = h2.GF.RenderAdditionalPreview(h2.env.UIParent, "party", "friendlyBoss", 5)
            local live, sample = NameColour(boss1.Name:GetTextColor()), NameColour(samples.buttons[1].Name:GetTextColor())
            assert(live == case.live, "NPC / Boss Name Color = " .. case.mode .. ": wrong name colour of an allied boss: " .. live)
            assert(sample == case.sample, "NPC / Boss Name Color = " .. case.mode .. ": wrong name colour of its sample: " .. sample)
        end
        names.nameColorMode, names.nameClassColor, names.npcNameRed, names.nameNpcClassColor = "DEFAULT", false, false, false
        names.npcNameColorR, names.npcNameColorG, names.npcNameColorB = nil, nil, nil
        h2.GF.RefreshColors()
        h2:RunTimers()
        registrations = 0
        for i = 1, 20 do h2.GF.RefreshAdditionalGroups(true) end
        assert(registrations == 0, "unchanged allied boss repeated " .. registrations .. " unit event registrations")
        setValueCalls = 0
        for v = 43, 52 do
            hpByUnit.boss1 = v
            h2:Event("UNIT_HEALTH", "boss1")
        end
        assert(setValueCalls == 10 and boss1.Health:GetValue() == 52,
            "visible friendly boss expected 10 updates to 52, got " .. setValueCalls .. " / " .. tostring(boss1.Health:GetValue()))
        -- Back to hostile boss: hides and stops listening again.
        boss1:Hide()
        if onHide then onHide(boss1) end
        setValueCalls = 0
        for v = 1, 50 do
            hpByUnit.boss1 = v
            h2:Event("UNIT_HEALTH", "boss1")
        end
        assert(setValueCalls == 0, "re-hidden boss button still repainted " .. setValueCalls .. " times")
        -- A suspended button keeps its secure unit attribute, so re-enabling must bind it again.
        c2.friendlyBossEnabled = false
        h2.GF.RefreshAdditionalGroups()
        assert(not boss1.unit and not boss1:IsEventRegistered("UNIT_HEALTH"), "disabled allied boss stayed bound")
        c2.friendlyBossEnabled = true
        h2.GF.RefreshAdditionalGroups()
        hpByUnit.boss1 = 63
        boss1:Show()
        onShow(boss1)
        assert(registrations == 4 and boss1.Health:GetValue() == 63, "re-enabled allied boss did not resubscribe and repaint")
        h2.GF.GetUnitGroupRole = origRole
    end
end

print("group_member_targets_combat_smoke: PASS (" .. flavor .. ": off, attach, combat birth, replay, once, own colour and back, revive, module off)")
