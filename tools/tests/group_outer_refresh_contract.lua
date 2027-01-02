-- <root> <client> [source fixture directory or -] [measure]: real outer refresh/replay.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local addonSource = "@" .. root .. "/MidnightSimpleUnitFrames/"
local flavor = assert(arg[2])
local measure = arg[4] == "measure"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    h.env.MAX_BOSS_FRAMES = 5
    local unitName = h.env.UnitName
    h.env.UnitName = function(unit)
        if unit == "player" then return "OuterPlayer" end
        return unitName(unit)
    end
    local role = h.env.UnitGroupRolesAssigned
    h.env.UnitGroupRolesAssigned = function(unit)
        if h.priorityRoleActive and unit == "raid1" then return "TANK" end
        return role(unit)
    end
    h.env.UnitClass = function() if h.playerSpec then return "Paladin", "PALADIN", 2 end return "Warrior", "WARRIOR", 1 end
    h.env.GetSpecialization = function() return h.playerSpec end
    h.env.C_SpecializationInfo.GetSpecialization = h.env.GetSpecialization
    h.env.AbbreviateNumbers, h.env.AbbreviateLargeNumbers, h.env.BreakUpLargeNumbers = tostring, tostring, tostring
    if arg[3] and arg[3] ~= "-" then
        local load = h.world.LoadFile
        function h.world:LoadFile(path, addon, namespace)
            local file = io.open(arg[3] .. "/" .. path:match("[^/]+$"), "rb")
            if not file then return load(self, path, addon, namespace) end
            local source = file:read("*a")
            file:close()
            local chunk = assert(loadstring(source, "@" .. path))
            setfenv(chunk, self.env)
            -- A fixture file that raises fails the test.
            chunk(addon, namespace)
            return true
        end
    end
    local load = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
    end
end })
local GF, UF = h.GF, h.UF
GF.GetConf("raid").enabled = true
GF.InvalidateCompiledSpecs("raid")
GF.RefreshHeaderLayout()
h:SetRaid(5)
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local frame = assert(GF.FrameForUnit("raid4"))
-- Equal raid configurations reuse only the registered, frame-independent handlers.
local peer = assert(GF.FrameForUnit("raid3"))
for _, event in ipairs({ "UNIT_LEVEL", "UNIT_MAXHEALTH", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_PREDICTION",
    "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE" }) do
    assert(frame[event] and frame[event] == peer[event], "duplicated raid route for " .. event)
end
assert(frame._msufGroupLifecyclePlan and frame._msufGroupLifecyclePlan == peer._msufGroupLifecyclePlan,
    "duplicated equivalent raid lifecycle plans")
local health, attempts = assert(UF.elements.Health), 0
local apply = health.Apply
health.Apply = function(owner, ...)
    if owner == frame then attempts = attempts + 1 end
    return apply(owner, ...)
end
local reports, lastReport = 0, nil
h.env.geterrorhandler = function() return function(message)
    reports, lastReport = reports + 1, message
end end
-- Frozen before this repair, same full graph and fixture. VM/calls/fixture calls/KB per 100.
-- 2026-10-29, owner-approved exception: the roster settle repaints as an identity
-- change so a raid slot that kept its token for another occupant drops the old
-- OFFLINE/DEAD/AFK (group_roster_identity_status_smoke). roster5 measured
-- Mainline 30325 -> 39210 VM, 1757 -> 2282 calls, 1601 -> 1986 natives (Forever
-- 39100/2302/1780, Vanilla/TBC 39400/2337/1805, Mists 39403/2337/1805); KB
-- unchanged. Its three cost caps are ceil(measured * 1.02); the rest stay frozen.
-- 2026-11-03, accepted scoped-background-color fix: the fifth `override` field
-- grows the two compiled background tables' Lua hash capacity by 256 bytes per
-- visual refresh (+25 KB/100). Only visual5 allocation caps change; every other
-- allocation, VM, Lua-call and native-call budget remains frozen.
local BUDGETS = {
    Mainline = { scan5 = { 3784, 252, 153, 28.516 }, visual5 = { 97370, 5051, 3292, 1969.922 },
        roster5 = { 39995, 2328, 2026, 568.359 } },
    Forever = { scan5 = { 3859, 252, 163, 28.516 }, visual5 = { 98545, 5116, 3300, 1969.922 },
        roster5 = { 39882, 2349, 1816, 568.359 } },
    Vanilla = { scan5 = { 3816, 252, 163, 28.516 }, visual5 = { 100796, 5231, 3385, 1969.922 },
        roster5 = { 40188, 2384, 1842, 732.422 } },
    TBC = { scan5 = { 3816, 252, 163, 28.516 }, visual5 = { 100796, 5231, 3385, 1969.922 },
        roster5 = { 40188, 2384, 1842, 732.422 } },
    Mists = { scan5 = { 3816, 252, 163, 28.516 }, visual5 = { 99891, 5186, 3380, 1969.922 },
        roster5 = { 40192, 2384, 1842, 732.422 } },
}
local function Budget(label, operation)
    for _ = 1, 20 do operation() end
    local vm, calls, natives = 0, 0, 0
    local native = {}
    for _, fn in pairs(h.widgets.Methods) do if type(fn) == "function" then native[fn] = true end end
    for _, fn in pairs(h.env) do if type(fn) == "function" then native[fn] = true end end
    debug.sethook(function(event)
        local info = debug.getinfo(2, "Sf")
        if event == "count" then
            if info.source:find(addonSource, 1, true) == 1 then vm = vm + 1 end
        elseif event == "call" then
            if info.source:find(addonSource, 1, true) == 1 then calls = calls + 1 end
            if native[info.func] then natives = natives + 1 end
        end
    end, "c", 1)
    operation()
    debug.sethook()
    local minimum = math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        for _ = 1, 20 do operation() end
        collectgarbage("stop")
        local kb = collectgarbage("count")
        for _ = 1, 100 do operation() end
        minimum = math.min(minimum, collectgarbage("count") - kb)
        collectgarbage("restart")
    end
    print(string.format("%s %s: %d VM, %d Lua calls, %d native fixture calls, %.3f KB/100", flavor, label, vm, calls, natives, minimum))
    if not measure then
        local cap = BUDGETS[flavor][label]
        assert(vm <= cap[1] and calls <= cap[2] and natives <= cap[3] and minimum <= cap[4] + .001,
            label .. " cost regressed")
    end
end
Budget("scan5", function() GF.ScanHeader("raid", "raid") end)
Budget("visual5", function() GF.RefreshVisuals("raid", GF.DIRTY_COLOR) end)
Budget("roster5", function() h:Event("GROUP_ROSTER_UPDATE"); h:RunTimers() end)
if measure then return end
if flavor == "Forever" then
    local icon = assert(frame.pvpIndicatorIcon, "Forever group PvP texture was not prepared")
    local conf = GF.GetConf("raid")
    local previous = conf.pvpIconX
    conf.pvpIconX = (icon._msufStatusX or 0) + 5
    GF.InvalidateCompiledSpecs("raid")
    GF.RefreshVisuals("raid", GF.DIRTY_COLOR)
    assert(frame.pvpIndicatorIcon == icon and icon._msufStatusX == conf.pvpIconX,
        "a changed PvP layout must invalidate the retained geometry")
    conf.pvpIconX = previous
    GF.InvalidateCompiledSpecs("raid")
    GF.RefreshVisuals("raid", GF.DIRTY_COLOR)
end
-- A raise fails the test. The injected-raise cases (a failing child Apply in layout, rebind, visual, regen,
-- binding and priority refreshes, a native priority rebind fault, the throwing reporters) need the client's
-- secureexecuterange; they are on the full-release list (child-process M3/M4 or a Kit.Turns cut). Each case
-- below runs clean and keeps its success asserts.
local function Case(_, fn) fn() end
Case("event-selection", function()
    local original = health.SelectEventUpdate
    local function Alternate() end
    assert(UF.FrameEventRoutingMatches(frame), "unchanged raid routes did not match")
    for _, changed in ipairs({ "UNIT_HEALTH", "PARTY_MEMBER_DISABLE" }) do
        health.SelectEventUpdate = function(owner, spec, event, update)
            if event == changed then return Alternate end
            return original(owner, spec, event, update)
        end
        assert(not UF.FrameEventRoutingMatches(frame), "missed a changed updater for " .. changed)
    end
    health.SelectEventUpdate = original
    assert(UF.FrameEventRoutingMatches(frame), "restored raid routes did not match")
end)
Case("layout", function()
    GF.InvalidateCompiledSpecs("raid")
    local before = attempts
    local did, success = GF.RefreshHeaderLayout("raid")
    assert(did and success and attempts == before + 1, "changed layout skipped the child")
end)
Case("layout-rebind", function()
    GF.GetConf("raid").spacing = GF.GetConf("raid").spacing + 1
    GF.InvalidateCompiledSpecs("raid")
    local did, success = GF.RefreshHeaderLayout("raid")
    assert(did == true and success == true, "synchronous rebind scan failed")
end)
Case("visual", function()
    local before = attempts
    local did, success = GF.RefreshVisuals("raid", GF.DIRTY_ALL)
    assert(did and success and attempts == before + 1, "visual refresh skipped the child")
end)
-- The loading screen's own repaint uses a new compile; the scan after it must not build the same frames again.
Case("loading-screen", function()
    for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "ZONE_CHANGED_NEW_AREA" }) do
        h:Event("PLAYER_ENTERING_WORLD", false, false)
        h:RunTimers()
        local before = attempts
        h:Event(event)
        h:RunTimers()
        assert(attempts == before, event .. " after a loading screen built an unchanged raid frame again")
    end
end)
for _, route in ipairs({ "layout", "refresh", "refreshAll", "rebuild", "roster", "visibility" }) do
    Case("regen-" .. route, function()
        GF.RefreshAll()
        GF.InvalidateCompiledSpecs("raid")
        h:EnterCombat()
        GF.DeferGroupRuntime(route, "raid", GF.DIRTY_ALL)
        local before = attempts
        h:LeaveCombat()
        assert(attempts > before and not frame._msufElementApplyFailed, "regen " .. route .. " skipped the frame")
        assert(not GF._pendingGroupRuntime, "successful regen retained completed work")
    end)
end
Case("empty-and-filtered", function()
    local did, success = GF.RefreshVisuals("party", GF.DIRTY_ALL)
    assert(did == false and success == true, "filtered frames counted as failed applies")
    local header = GF.headers.raid
    GF.headers.raid = nil
    did, success = GF.ScanHeader("raid", "raid")
    GF.headers.raid = header
    assert(did == false and success == true, "empty scan counted as failure")
end)
Case("bindings", function()
    GF.InvalidateCompiledSpecs("raid")
    local before = attempts
    local _, success = GF.RefreshUnitBindings("raid")
    assert(success == true and attempts > before and not frame._msufElementApplyFailed and not GF._pendingGroupRuntime,
        "binding scan skipped the child or left work pending")
end)
Case("reentrant-replay", function()
    local once = true
    GF.RegisterRuntimeObserver("outer-reentrant", function()
        if once then
            once = false
            GF.DeferGroupRuntime("refresh", "party", GF.DIRTY_FONT)
        end
    end)
    h:EnterCombat()
    GF.DeferGroupRuntime("refresh", "raid", GF.DIRTY_COLOR)
    h:LeaveCombat()
    GF.UnregisterRuntimeObserver("outer-reentrant")
    assert(not once and GF._pendingGroupRuntime and GF._pendingGroupRuntimeKind == false,
        "successful older replay consumed new kind")
    assert(GF._pendingGroupRuntimeReasons.refresh and GF._pendingGroupRuntimeMask ~= GF.DIRTY_COLOR,
        "successful older replay consumed new mask")
    h:Event("PLAYER_REGEN_ENABLED")
    assert(not GF._pendingGroupRuntime, "merged reentrant replay did not finish")
end)
Case("priority", function()
    local conf = GF.GetPriorityConf()
    h.priorityRoleActive = true
    conf.enabled, conf.autoTanks = true, true
    assert(GF.RefreshPriorityFrames("outer test") == true, "priority fixture did not start")
    local header = assert(GF.headers.priority)
    local child = assert(header:GetAttribute("child1"))
    local originalFrame = frame
    frame = child._msufVisualFrame or child
    GF.InvalidateCompiledSpecs("raid")
    conf.spacing = (conf.spacing or 2) + 1
    local before = attempts
    local _, success = GF.RefreshPriorityFrames("outer change")
    assert(success == true and attempts > before and not frame._msufElementApplyFailed and not GF._pendingPriorityRefresh,
        "priority refresh skipped the child or left work pending")
    h:EnterCombat()
    GF.RefreshPriorityFrames("combat outer change")
    GF.InvalidateCompiledSpecs("raid")
    conf.spacing = conf.spacing + 1
    before = attempts
    h:LeaveCombat()
    assert(attempts > before and not frame._msufElementApplyFailed, "priority-only replay skipped the child")
    assert(not GF._pendingGroupRuntime and not GF._pendingPriorityRefresh, "priority-only replay remained pending")
    GF.InvalidateCompiledSpecs("raid")
    before = attempts
    local _, bound = GF.RefreshUnitBindings("raid")
    assert(bound == true and attempts > before and not frame._msufElementApplyFailed and not GF._pendingGroupRuntime,
        "mixed binding scan skipped the priority child")
    -- A layout change rebinds the priority header natively.
    conf.spacing = conf.spacing + 1
    local _, rebound = GF.RefreshPriorityFrames("native rebind")
    assert(rebound == true and not GF._pendingGroupRuntime and not GF._pendingPriorityRefresh, "priority rebind failed")
    frame = originalFrame
    conf.enabled, conf.autoTanks = false, false
    h.priorityRoleActive = false
    GF.RefreshHeaderLayout()
end)
if flavor == "Mainline" then
    Case("priority housing visibility", function()
        local inside = false
        local world = Harness.New(root, flavor, { beforeBoot = function(w)
            w.env.MAX_BOSS_FRAMES, w.env.TotemFrame = 5, false
            w.env.UnitPowerMax = function() return 100 end
            w.env.C_Housing = { IsInsideHouseOrPlot = function() return inside end }
        end })
        local gf, env = world.GF, world.env
        local party = gf.GetConf("party")
        party.enabled = true
        world:SetRoster({ "player", "party1" })
        world:Event("GROUP_ROSTER_UPDATE")
        world:RunDeferred(40)
        assert(gf.SetPriorityOption("enabled", true))
        local focus
        for _, child in ipairs(world:Children(gf.headers.party)) do
            if child:GetAttribute("unit") == "party1" then focus = child end
        end
        assert(focus and focus:IsShown())
        env.GetMouseFoci = function() return { focus } end
        assert(gf.ToggleHoveredPriorityFrame())
        world:RunDeferred(40)
        local menu = world.world.options.MSUF2 or world.core.MSUF2
        local host = menu.GroupPage.BuildEditorPriorityTools({ refreshers = {}, controls = {}, pageID = "gf_priority" }, env.UIParent)
        local function Check(visible)
            world:RunDeferred(40)
            local header = gf.headers.priority
            if visible then
                assert(header and header:IsShown() and header:GetAttribute("child1"):GetAttribute("unit") == "party1")
            else
                assert(not header and not gf._headerPool.priority:IsShown() and not gf.anchors.priority:IsShown())
            end
            local state, rows = gf.GetPriorityMenuSnapshot()
            local pin = assert(rows[1])
            assert(state.enabled and state.baseFramesEnabled and state.selectedCount == 1)
            assert(pin.present and pin.selected and pin.unit == "party1" and not pin.isTank)
            assert(pin.active == visible and state.active == visible, "Priority must follow the applied housing visibility")
            assert(state.visibleCount == (visible and 1 or 0) and state.activeCount == state.visibleCount)
            assert(gf.GetPriorityState().visibleCount == state.visibleCount and gf.GetPriorityPinView()[1].active == visible)
            if env.InCombatLockdown() then return end
            host:Show()
            host:RefreshTools()
            local row = host.pins.rows[1]
            assert(row.frame:IsVisible() and row.name:GetText() == env.UnitName("party1"))
            assert(row.status:GetText() == (visible and "Visible" or "Saved"))
            host:Hide()
        end
        local function Plot(on)
            inside = on
            world:Event(on and "HOUSE_PLOT_ENTERED" or "HOUSE_PLOT_EXITED")
        end
        Check(true)
        Plot(true)
        Check(true)
        Plot(false)
        party.hideInHousing = true
        gf.RefreshVisuals("party", gf.DIRTY_ALL)
        Check(true)
        local retired = 0
        gf.RegisterPriorityListener("housing-test", function(_, count)
            if count == 0 and not gf.headers.priority then retired = retired + 1 end
        end)
        Plot(true)
        Check(false)
        assert(retired == 1, "open Priority list missed retirement")
        gf.RefreshPriorityFrames("still hidden")
        assert(retired == 1, "repeated hidden refresh repainted Priority")
        Plot(false)
        Check(true)
        world:EnterCombat()
        Plot(true)
        Check(true)
        assert(retired == 1, "Priority retired before combat ended")
        world:LeaveCombat()
        Check(false)
        assert(retired == 2, "deferred Priority retirement was not published")
        Plot(false)
        Check(true)
        assert(#world.eventErrors + #world.callMethodErrors + #world.violations == 0)
    end)
end
Case("group power colors", function()
    local general, raid = h.env.MSUF_DB.general, GF.GetConf("raid")
    local savedMode, legacy = general.powerColorMode, general.powerBarColorMode
    local savedRed, savedGray = raid.gfUnifiedR, raid.gfDarkR
    raid.gfUnifiedR, raid.gfDarkR = .91, .94
    general.powerColorMode = "Class"
    GF.RefreshColors()
    assert(frame.MSUFSpec.power.mode == "class", "raid ignored global class power color")
    for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
        if h.core.Client.SupportsGroupKind(kind) then
            GF.InvalidateCompiledSpecs(kind)
            assert(GF.CompileSpec(kind).power.mode == "class", kind .. " lost class mode on rebuild")
        end
    end
    general.powerColorMode = nil
    for _, mode in ipairs({ "static", "dark", "unified" }) do
        general.powerBarColorMode = mode
        GF.RefreshColors("raid")
        local group, unit = frame.MSUFSpec.power, UF.Config.CompileSpec("player").power
        assert(group.mode == mode and group.r == unit.r and group.g == unit.g and group.b == unit.b,
            "raid did not inherit " .. mode .. " power color")
    end
    raid.powerColorMode = "UNIFIED"
    GF.RefreshColors("raid")
    assert(frame.MSUFSpec.power.r == .91, "explicit group override lost")
    raid.powerColorMode, raid.gfUnifiedR, raid.gfDarkR = nil, savedRed, savedGray
    h:EnterCombat()
    general.powerColorMode = "power"
    GF.RefreshColors()
    assert(frame.MSUFSpec.power.mode == "unified", "power change escaped combat deferral")
    h:LeaveCombat()
    h:RunTimers()
    assert(frame.MSUFSpec.power.mode == "type" and frame.MSUFSpec.power.r == nil, "stale power after combat")
    general.powerColorMode, general.powerBarColorMode = savedMode, legacy
    GF.RefreshColors()
end)
Case("specialization", function()
    -- Spell Icons on Automatic follow every change of the specialization, also to one whose list the profile already holds.
    local icons = GF.GetConf("raid").spellIndicators
    local function Listening()
        local on = {}
        for _, owner in ipairs(h.widgets.frames) do
            local handler = owner.scripts and owner.scripts.OnEvent
            if handler and debug.getinfo(handler, "S").source:find("GroupFrames_DB_SpellIndicators", 1, true) then
                for event, state in pairs(owner.events or {}) do if state then on[#on + 1] = event end end
            end
        end
        return #on
    end
    -- The menu switch repaints visuals only; no header pass may be needed for the events to follow it.
    local function Switch(on)
        icons.enabled = on
        GF.SpellIndicators.InvalidateRuntimeCaches()
        h.core.ApplyService.RequestGroup("raid", "visual", "GF_PAGE")
        h:RunTimers()
    end
    icons.spec = "auto"
    assert(icons.enabled == false and Listening() == 0, "Spell Icons listen while they are off")
    local mythic = GF.GetConf("mythicraid")
    local enabled, show = mythic.enabled, mythic.spellIndicators.enabled
    local wanted = h.core.Client.SupportsGroupKind("mythicraid") and 6 or 0
    mythic.enabled, mythic.spellIndicators.enabled = true, true
    GF.RefreshHeaderLayout()
    h:RunTimers()
    assert(Listening() == wanted, "saved Mythic icons listen to " .. Listening() .. " events on " .. flavor)
    Switch(true)
    assert(Listening() == 6, "supported raid icons did not start listening")
    h:EnterCombat()
    Switch(false)
    assert(Listening() == 6, "combat changed seed subscriptions before regen")
    h:LeaveCombat()
    h:RunTimers()
    assert(Listening() == wanted and mythic.enabled and mythic.spellIndicators.enabled,
        "saved Mythic icons changed or kept unwanted events after regen")
    mythic.enabled, mythic.spellIndicators.enabled = enabled, show
    GF.UpdateGroupVisibility()
    assert(Listening() == 0, "restored profile left seed events")
    if h.core.Client.IsForever or not (h.core.Client.IsRetail or h.core.Client.IsMists) then return end
    h.playerSpec = 1
    Switch(true)
    assert(Listening() == 6, "Spell Icons switched on listen to " .. Listening() .. " of 6 events")
    for _, wanted in ipairs({ "HolyPaladin", "RetributionPaladin", "HolyPaladin" }) do
        h.playerSpec = wanted == "HolyPaladin" and 1 or 3
        h:Event("PLAYER_SPECIALIZATION_CHANGED", "player")
        h:RunTimers()
        local compiled = frame.MSUFSpec.spellIndicators
        assert(compiled.activeSpec == wanted, "Automatic shows the icons of " .. tostring(compiled.activeSpec) .. " to a " .. wanted)
    end
    Switch(false)
    assert(Listening() == 0, "Spell Icons switched off still listen to " .. Listening() .. " events")
    -- Combat holds the repaint back; the events follow with it after the fight.
    h:EnterCombat()
    Switch(true)
    h:LeaveCombat()
    h:RunTimers()
    assert(Listening() == 6, "after combat Spell Icons listen to " .. Listening() .. " of 6 events")
    -- Repaints with nothing switched queue no second seed.
    local seed, seeds = GF.SeedCurrentSpecSpellIndicatorDefaults, 0
    GF.SeedCurrentSpecSpellIndicatorDefaults = function() seeds = seeds + 1 return seed() end
    GF.RefreshVisuals("raid", GF.DIRTY_COLOR)
    GF.UpdateGroupVisibility()
    h:RunTimers()
    assert(seeds == 0, "a plain repaint seeded Spell Icons " .. seeds .. " times")
    GF.SeedCurrentSpecSpellIndicatorDefaults = seed
    -- A visibility pass alone: the group leaves and comes back with its icons.
    local raid = GF.GetConf("raid")
    raid.enabled = false
    GF.UpdateGroupVisibility()
    assert(Listening() == 0, "Spell Icons of a disabled group listen to " .. Listening() .. " events")
    raid.enabled = true
    GF.UpdateGroupVisibility()
    h:RunTimers()
    assert(Listening() == 6, "Spell Icons of a re-enabled group listen to " .. Listening() .. " of 6 events")
    -- Group Frames turned off for the session end the events as well, and a later pass keeps them off.
    -- The system itself cannot come back without a reload, so only its reading is switched here.
    local lifecycle = h.core.Lifecycle
    local systemOff = lifecycle.SystemOff
    lifecycle.SystemOff = function(system) return system == "groupframes" or systemOff(system) end
    GF.UpdateGroupVisibility()
    GF.RefreshHeaderLayout()
    assert(Listening() == 0, "Spell Icons of stopped Group Frames listen to " .. Listening() .. " events")
    lifecycle.SystemOff = systemOff
    GF.RefreshHeaderLayout()
    Switch(false)
    h.playerSpec = nil
    frame = assert(GF.FrameForUnit("raid4"))
end)
-- /msuf absorb writes the shared switch, which the group frames follow too: they change with the command, both ways.
do
    h.env.print = function() end
    local general = h.env.MSUF_DB.general
    assert(frame.MSUFSpec.prediction.absorb == general.enableAbsorbBar, "the raid frame does not follow the shared absorb switch")
    for _, unit in ipairs({ "raid4", "party1" }) do
        if unit == "party1" then
            GF.GetConf("party").enabled = true
            GF.InvalidateCompiledSpecs("party")
            GF.RefreshHeaderLayout()
            h:SetRoster({ "player", "party1" })
            h:Event("GROUP_ROSTER_UPDATE")
            h:RunTimers()
        end
        local member = assert(GF.FrameForUnit(unit), "no frame for " .. unit)
        for _ = 1, 2 do
            local want = not general.enableAbsorbBar
            h.core.SlashCommands.Dispatch("absorb")
            assert(general.enableAbsorbBar == want, "/msuf absorb did not switch")
            assert((member.MSUFSpec.prediction.absorb == true) == want and (member._msufPredictionAbsorbActive == true) == want,
                "/msuf absorb left the absorb bar of " .. unit .. " " .. (want and "off" or "on"))
        end
    end
end
Case("supported roster subscriptions", function()
    local runtime
    for _, owner in ipairs(h.widgets.frames) do
        local handler = owner.scripts and owner.scripts.OnEvent
        if handler and debug.getinfo(handler, "S").source:match("MSUF_UF_Group_Runtime%.lua$") then
            runtime = owner
        end
    end
    local party, raid, mythic = GF.GetConf("party"), GF.GetConf("raid"), GF.GetConf("mythicraid")
    local supported = h.core.Client.SupportsGroupKind("mythicraid")
    assert(runtime:IsEventRegistered("GROUP_ROSTER_UPDATE"), "active Party needs roster updates")
    h:EnterCombat()
    party.enabled, raid.enabled, mythic.enabled = false, false, true
    GF.RefreshHeaderLayout()
    assert(runtime:IsEventRegistered("PLAYER_REGEN_ENABLED"), "combat shutdown lost regen")
    h:LeaveCombat()
    h:RunTimers()
    assert(GF.AnyMSUFGroupFrameEnabled() == supported and runtime:IsEventRegistered("GROUP_ROSTER_UPDATE") == supported,
        "Mythic-only profile has the wrong roster subscription on " .. flavor)
    assert(mythic.enabled, "saved Mythic layout changed")
    party.enabled = true
    GF.RefreshHeaderLayout()
    assert(runtime:IsEventRegistered("GROUP_ROSTER_UPDATE"), "Party did not restart roster updates")

    -- The capability gate costs two VM instructions on Mainline visual5/roster5, no extra calls.
    h:SetRoster({ "player" })
    party.showSolo, mythic.showSolo, mythic.showPlayer = false, true, true
    raid.enabled, raid.showSolo, raid.showPlayer = true, true, true
    GF.RefreshHeaderLayout()
    assert(GF.headers.raid._msufGFKind == "raid", "ordinary solo raid must take precedence")
    raid.enabled = false
    GF.RefreshHeaderLayout()
    local header = GF.headers.raid
    assert((header ~= nil) == supported and GF.WantsLiveGroupHeader("raid") == supported,
        "wrong solo Mythic selection on " .. flavor)
    if supported then assert(header._msufGFKind == "mythicraid") end
    h:EnterCombat()
    party.enabled = false
    h.core.ApplyService.RequestGroup("party", "rebuild", "GF_PAGE")
    h:RunTimers()
    h:LeaveCombat()
    h:RunDeferred()
    assert(GF.headers.raid == header and runtime:IsEventRegistered("GROUP_ROSTER_UPDATE") == supported,
        "Party shutdown left the wrong solo header or driver")
    h:SetRaid(6)
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
    assert(not GF.headers.raid and mythic.enabled and mythic.showSolo and mythic.showPlayer,
        "ordinary raid inherited a solo header or lost the saved layout")

    raid.enabled = true
    GF.RefreshHeaderLayout()
    header = assert(GF.headers.raid)
    raid.enabled, mythic.enabled = false, false
    GF.Rebuild("party")
    assert(not GF.headers.raid and not header:IsShown() and not runtime:IsEventRegistered("GROUP_ROSTER_UPDATE"),
        "last layout disabled with a live raid header")

    local api = h.core.API
    h:SetRoster({ "player", "party1" })
    for _, request in ipairs({ "rebuild", "reset", "refresh", "visibility", "apply" }) do
        party, raid, mythic = api.GF_GetConf("party"), api.GF_GetConf("raid"), api.GF_GetConf("mythicraid")
        party.enabled, raid.enabled, mythic.enabled = false, false, request ~= "refresh"
        GF.RefreshHeaderLayout()
        h:RunDeferred()
        local active = mythic.enabled == true and supported
        assert(not GF.headers.party and runtime:IsEventRegistered("PLAYER_REGEN_ENABLED") == active, "unexpected initial driver")
        h:EnterCombat()
        if not active and request == "rebuild" then
            api.GF_RefreshVisuals("party", GF.DIRTY_COLOR)
            assert(not runtime:IsEventRegistered("PLAYER_REGEN_ENABLED"), "visual refresh woke an idle driver")
        end
        if request == "reset" then
            assert(api.GF_ResetAllToDefaults({ gf_party = { enabled = true }, gf_raid = { enabled = false },
                gf_mythicraid = { enabled = false }, gf_priority = { enabled = false } }, false))
        else
            party.enabled = true
            if request == "rebuild" then
                api.GF_RebuildAll()
                api.GF_RebuildAll()
            elseif request == "refresh" then
                api.GF_RefreshAll()
            elseif request == "visibility" then
                api.GF_UpdateGroupVisibility()
            else
                h.core.ApplyService.RequestGroup("party", "rebuild", "GF_PAGE")
            end
        end
        h:RunTimers()
        assert(not GF.headers.party and runtime:IsEventRegistered("GROUP_ROSTER_UPDATE") == active, "combat changed live roster: " .. request)
        if request ~= "apply" then
            assert(GF._pendingGroupRuntime and runtime:IsEventRegistered("PLAYER_REGEN_ENABLED"), "no replay listener: " .. request)
        end
        h:LeaveCombat()
        h:RunDeferred()
        assert(GF.headers.party and not GF._pendingGroupRuntime and runtime:IsEventRegistered("GROUP_ROSTER_UPDATE"),
            "missing party or pending work after regen: " .. request)
    end
end)
Case("solo raid border ownership", function()
    local raid, mythic = GF.GetConf("raid"), GF.GetConf("mythicraid")
    local difficulty = 14
    h.env.GetInstanceInfo = function() return "Raid", "raid", difficulty end
    raid.enabled, raid.showSolo, raid.showPlayer, raid.groupBorderEnabled = true, true, false, true
    GF.RefreshHeaderLayout()
    local function Check(kind, expected)
        local anchor = assert(GF.anchors.raid)
        local header = GF.headers.raid
        assert(anchor._msufGFKind == kind and (header ~= nil) == (expected > 0), "wrong header for " .. kind)
        if header then assert(header:IsShown() and header._msufGFKind == kind) end
        local count = 0
        for _, edge in pairs(anchor.MSUFGFGroupBorder or {}) do
            if edge:IsShown() then count = count + 1 end
        end
        assert(count == expected, kind .. " expected " .. expected .. " border edges, got " .. count)
    end
    local function LeaveRaid(kind)
        h:SetRaid(6)
        h:Event("GROUP_ROSTER_UPDATE")
        h:RunDeferred()
        Check(kind, 4)
        h:SetRoster({ "player" })
        h:Event("GROUP_ROSTER_UPDATE")
        h:RunDeferred()
        Check(kind, 0)
    end
    LeaveRaid("raid")
    if h.core.Client.SupportsGroupKind("mythicraid") then
        difficulty, raid.showSolo = 16, false
        mythic.enabled, mythic.showSolo, mythic.showPlayer, mythic.groupBorderEnabled = true, true, false, true
        LeaveRaid("mythicraid")
        mythic.showPlayer = true
        GF.RefreshHeaderLayout("mythicraid")
        Check("mythicraid", 4)
        -- Normal Raid takes precedence even while the anchor retains Mythic's settings.
        raid.showSolo = true
        LeaveRaid("mythicraid")
    end
    raid.showPlayer = true
    GF.RefreshHeaderLayout("raid")
    Check("raid", 4)
end)
Case("collapsed raid block releases its ready-check binding", function()
    local answers = {}
    local raid = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(world)
        local env = world.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitPowerMax = function() return 100 end
        env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
        env.GetReadyCheckStatus = function(unit) return answers[unit] end
        local roster = env.GetRaidRosterInfo
        env.GetRaidRosterInfo = function(index)
            local name, rank, group, level, class, file, zone, online = roster(index)
            if name then return name, rank, index == 5 and 2 or group, level, class, file, zone, online, false, nil, false, "DAMAGER" end
        end
    end })
    local gf = raid.GF
    local conf = gf.GetConf("raid")
    conf.enabled, conf.preserveRaidGroups, conf.collapseEmptyGroups, conf.sortMode = true, true, true, "ROLE"
    raid:SetRaid(5, { 2, 3, 4 })
    local function SortAcrossRaid(across)
        conf.sortRolesAcrossRaid = across
        raid.core.ApplyService.RequestGroup("raid", "rebuild", "GF_PAGE")
        raid:RunDeferred(40)
    end
    local function VisibleMember(block)
        local header = assert(gf.raidGroupHeaders[block])
        assert(header:IsShown())
        for _, child in ipairs(raid:Children(header)) do
            if child:GetAttribute("unit") == "raid5" and child:IsShown() then return child._msufVisualFrame or child end
        end
        error("raid5 missing from block " .. block)
    end
    SortAcrossRaid(false)
    local original = VisibleMember(2)
    assert(gf.FrameForUnit("raid5") == original)
    SortAcrossRaid(true)
    local current = VisibleMember(1)
    assert(not gf.raidGroupHeaders[2]:IsShown() and current ~= original)
    answers.raid3, answers.raid5 = "waiting", "waiting"
    raid:Event("READY_CHECK", "Name-raid1", 30)
    local icon = current.readyCheckIcon
    local waiting = assert(icon:GetTexture())
    assert(icon:IsShown() and current._msufReadyResponse == "waiting")
    answers.raid5 = "ready"
    raid:Event("READY_CHECK_CONFIRM", "raid5", true)
    assert(icon:IsShown() and icon:GetTexture() ~= waiting and current._msufReadyResponse == "ready",
        "raid5 still waiting on the visible block after confirmation")
    assert(gf.FrameForUnit("raid3")._msufReadyResponse == "waiting")
    assert(not gf.frames[original] and gf.FrameForUnit("raid5") == current)
    raid:Event("READY_CHECK_FINISHED")
    answers = {}
    raid.widgets:AdvanceTime(30)
    raid:RunDeferred(40)
    local did, ok = gf.RefreshUnitBindings("raid")
    assert(did and ok and not gf.frames[original] and gf.FrameForUnit("raid5") == current)
    SortAcrossRaid(false)
    assert(VisibleMember(2) == original and gf.FrameForUnit("raid5") == original)
    assert(#raid.eventErrors == 0 and #raid.callMethodErrors == 0 and #raid.violations == 0)
end)
Case("returning block measures its anchor", function()
    local world = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(w)
        local env = w.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitPowerMax = function() return 100 end
        env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
        -- The client counts ancestors; the shared stub answers with the frame's own flag.
        w.widgets.Methods.IsVisible = function(frame)
            while frame and frame.shown do frame = frame.parent end
            return frame == nil
        end
        -- Raid slot 1 is the player, so Show player off can drop it from the name list.
        local isUnit = env.UnitIsUnit
        env.UnitIsUnit = function(a, b)
            if w.raid then a, b = a == "player" and "raid1" or a, b == "player" and "raid1" or b end
            return isUnit(a, b)
        end
    end })
    local gf = world.GF
    local party, raid = gf.GetConf("party"), gf.GetConf("raid")
    party.enabled, raid.enabled, raid.showSolo, raid.groupBorderEnabled = true, true, true, true
    gf.RebuildAll()
    world:RunDeferred(40)
    local function Roster(units, peers)
        if type(units) == "number" then world:SetRaid(units, peers) else world:SetRoster(units) end
        world:Event("GROUP_ROSTER_UPDATE")
        world:RunDeferred(40)
    end
    local function Check(label, count)
        local header, anchor, shown = assert(gf.headers.raid, label), gf.anchors.raid, 0
        for _, child in ipairs(world:Children(header)) do
            if child:IsShown() and child:GetAttribute("unit") then shown = shown + 1 end
        end
        assert(header:IsShown() and shown == count, label .. ": shows " .. shown .. " of " .. count .. " frames")
        assert(anchor.MSUFGFGroupBorder.top:IsShown(), label .. ": no border")
        local w, high = header:GetWidth(), header:GetHeight()
        assert(math.abs(anchor:GetWidth() - w) < .1 and math.abs(anchor:GetHeight() - high) < .1,
            string.format("%s: border %gx%g around a %gx%g block", label, anchor:GetWidth(), anchor:GetHeight(), w, high))
    end
    local five = { "player", "party1", "party2", "party3", "party4" }
    Roster(5)
    Check("raid of five", 5)
    Roster({ "player" })
    Check("raid to solo", 1)
    Roster(5)
    Roster(five)
    assert(not gf.headers.raid, "party kept the raid block")
    local updates = world.headerUpdates
    Roster({ "player" })
    Check("raid to party to solo", 1)
    assert(world.headerUpdates - updates <= 2, "returning block laid out " .. world.headerUpdates - updates .. " times")
    Roster(five)
    world:EnterCombat()
    Roster({ "player" })
    world:LeaveCombat()
    world:RunDeferred(40)
    Check("party left in combat", 1)
    raid.showPlayer = false
    Roster({ "player", "party1", "party2" })
    Roster(3, { 2, 3 })
    Check("party to raid without the player", 2)
    Roster({ "player", "party1", "party2" })
    raid.showPlayer = true
    Roster(3, { 2, 3 })
    Check("party to raid with the player", 3)
    -- Under a hidden parent the native header keeps its old layout until the parent returns.
    local function HiddenRoster(units)
        local parent = world.widgets.UIParent
        parent.shown = false
        Roster(units)
        parent.shown = true
        for _, header in ipairs(world.headers) do
            if header.shown then header.scripts.OnShow(header) end
        end
        world:RunDeferred(40)
    end
    Roster(5)
    Roster(five)
    HiddenRoster(3)
    Check("raid of three returns under a hidden parent", 3)
    HiddenRoster(5)
    Check("shown raid grows under a hidden parent", 5)
    assert(#world.eventErrors == 0 and #world.callMethodErrors == 0 and #world.violations == 0)
end)
assert(reports == 0, "unexpected report: " .. tostring(lastReport))
assert(#h.violations == 0, "protected writes")
print("PASS group_outer_refresh_contract " .. flavor .. ": real layout/visual/regen/priority refreshes")
