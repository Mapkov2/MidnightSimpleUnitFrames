-- <root> [client] [baseline directory or -] [case filter or measure].
-- One core boot: the real scene, factory, power writer and castbar writer share
-- their actual timer/event registrations. Options is not needed for these paths.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local addonSource = "@" .. root .. "/MidnightSimpleUnitFrames/"
local flavor = arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local Menu = dofile(root .. "/tools/tests/menu_core_world.lua")
local reports, passed = {}, 0
local zone = { instance = "none", warMode = false, flagged = false }
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    Menu.ApplyCoreTocMetadata(h.world)
    Menu.InstallNativeUnitInputs(h.world)
    h.env.MAX_BOSS_FRAMES = 5
    h.env.IsInInstance = function() return zone.instance ~= "none", zone.instance end
    h.env.C_PvP = { IsWarModeDesired = function() return zone.warMode end }
    h.env.UnitIsPVP = function() return zone.flagged end
    h.env.UnitIsPVPFreeForAll = function() return false end
    h.env.UnitIsMercenary = function() return false end
    h.env.AbbreviateNumbers, h.env.AbbreviateLargeNumbers, h.env.BreakUpLargeNumbers = tostring, tostring, tostring
    h.env.geterrorhandler = function() return function(message) reports[#reports + 1] = tostring(message) end end
    if arg[3] and arg[3] ~= "-" then
        local load = h.world.LoadFile
        function h.world:LoadFile(path, addon, ns)
            local file = io.open(arg[3] .. "/" .. (path:match("(MidnightSimpleUnitFrames/.*)$") or path), "rb")
            if not file then return load(self, path, addon, ns) end
            local chunk = assert(loadstring(file:read("*a"), "@" .. path))
            file:close()
            setfenv(chunk, self.env)
            -- A fixture file that raises fails the test.
            chunk(addon, ns)
            return true
        end
    end
    local load = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
    end
end })
local UF, cb, db = h.UF, h.core.Castbars, h.env.MSUF_DB
assert(UF.Factory.SpawnAll())
h:RunTimers()
-- A raise fails the test. The injected scene SetSize/SetPoint raises and the cooldown width-flush raise with its
-- raising reporter need the client's secureexecuterange and the owner's report order; they are on the
-- full-release list (child-process M3/M4 or a Kit.Turns cut). The cases below keep their clean asserts.
local function Case(name, body)
    if arg[4] and arg[4] ~= "-" and arg[4] ~= "measure" and not name:find(arg[4], 1, true) then return end
    body()
    passed = passed + 1
    print("PASS " .. name)
end
local function Regen()
    -- Deliver only this event, without another source change or apply request.
    h.widgets:SetCombat(false)
    h:Event("PLAYER_REGEN_ENABLED")
    h:RunTimers()
end
local function Budget(label, callback)
    for _ = 1, 25 do callback() end
    local vm, calls = 0, 0
    debug.sethook(function(event)
        if debug.getinfo(2, "S").source:find(addonSource, 1, true) == 1 then
            if event == "count" then vm = vm + 1 else calls = calls + 1 end
        end
    end, "c", 1)
    callback()
    debug.sethook()
    local kb = math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        for _ = 1, 25 do callback() end
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 100 do callback() end
        kb = math.min(kb, collectgarbage("count") - before)
        collectgarbage("restart")
    end
    print(string.format("%s: %d VM, %d addon calls, %.3f KB/100", label, vm, calls, kb))
end

if arg[4] ~= "measure" then
    for _, method in ipairs({ "SetSize", "SetPoint" }) do
        Case("scene-" .. method, function()
            local scene = UF.UnitScene.New({ parent = h.env.UIParent, host = { active = true } }, "target")
            scene.shown = true
            local frame = scene:Frame()
            local native, hits = frame[method], 0
            frame[method] = function(self, ...)
                hits = hits + 1
                return native(self, ...)
            end
            local applied = scene:Refresh()
            frame[method] = native
            assert(applied == true and hits > 0, "scene refresh failed or skipped its native write")
            assert(frame:GetWidth() == scene.spec.width and frame:GetHeight() == scene.spec.height)
            local point, relative = frame:GetPoint()
            assert(point == "CENTER" and relative == scene.root.parent and frame._msufScenePlaced)
        end)
    end
end

Case("castbar-source-timer-regen", function()
    local sources, bars = {}, {}
    for _, unit in ipairs({ "target", "focus" }) do
        cb.Backend.Set(unit, "MSUF", db.general)
        local key = unit == "target" and "castbarTargetMatchWidth" or "castbarFocusMatchWidth"
        db.general[key] = "unitframe"
        -- A detached castbar still follows the unit frame's width. This exercises the
        -- numeric native writer. Attached modern bars follow their two anchors directly.
        db.general[cb.UNIT_CASTBAR[unit].detached] = true
        local bar = h.env.CreateFrame("Frame")
        bar:SetSize(200, 18)
        cb.Frames[unit], bars[unit] = bar, bar
        sources[unit] = assert(cb.Anchors.GetCastbarUnitframeWidthSource(unit))
    end
    cb.Config.Invalidate()
    local g = cb.Config.Read().general
    cb.Anchors.UpdateCastbarWidthSourceSync(g)
    h:RunTimers()
    local source = sources.target
    local changed = assert(source.scripts.OnSizeChanged, "source hook was not installed")
    if arg[4] == "measure" then
        Budget("castbar source hook (coalesced)", function() changed(source) end)
        h:RunTimers()
        return
    end
    local native, hits, fault = bars.target.SetWidth, 0, true
    bars.target.SetWidth = function(self, ...)
        hits = hits + 1
        if fault then error("injected castbar width") end
        return native(self, ...)
    end
    for unit, input in pairs(sources) do
        input:SetWidth(input:GetWidth() + 37)
        input.scripts.OnSizeChanged(input)
    end
    h:RunTimers()
    assert(hits > 0, "timer did not reach actual castbar SetWidth")
    local failedHits = hits
    -- A second failed delivery must retain the same registered resume route.
    Regen()
    assert(hits > failedHits, "regen ignored existing dirty castbar entries")
    fault = false
    local before = hits
    Regen()
    assert(hits > before, "unchanged regen retry skipped failed castbar writer")
    for _, unit in ipairs({ "target", "focus" }) do
        local bar = bars[unit]
        local expected = cb.Anchors.GetCastbarDesiredSize(unit, g, bar, bar:GetWidth(), bar:GetHeight())
        assert(bar:GetWidth() == expected, unit .. " dirty width entry was stranded")
    end
    before = hits
    Regen()
    assert(hits == before, "clean regen repeated successful castbar width work")
    bars.target.SetWidth = native
end)

Case("cooldown-width-timer-regen", function()
    db.target.detachedPowerBarWidthMode, db.focus.detachedPowerBarWidthMode = "cooldown", "cooldown"
    db.target.powerBarDetached, db.target.showPowerBar = true, true
    db.focus.powerBarDetached, db.focus.showPowerBar = true, true
    local source = h.env.CreateFrame("Frame")
    source:SetSize(321, 20)
    source:Show()
    h.env.EssentialCooldownViewer = source
    UF.Config.Refresh()
    assert(UF.Apply("target") and UF.Apply("focus"))
    h:RunTimers()
    local bar, later = assert(UF.frames.target.targetPowerBar), assert(UF.frames.focus.targetPowerBar)
    assert(UF.frames.target.MSUFSpec.power.detachedWidthFrameName == "EssentialCooldownViewer")
    local changed = assert(source.scripts.OnSizeChanged, "cooldown source hook was not installed")
    if arg[4] == "measure" then
        Budget("cooldown source hook (coalesced)", function() changed(source) end)
        h:RunTimers()
        return
    end
    local native, hits = bar.SetWidth, 0
    bar.SetWidth = function(self, ...)
        hits = hits + 1
        return native(self, ...)
    end
    source:SetWidth(417)
    changed(source)
    h:RunTimers()
    assert(hits > 0 and bar:GetWidth() == 417, "timer did not reach actual detached SetWidth")
    assert(later:GetWidth() == 417, "later detached power consumer was stranded")
    local before = hits
    Regen()
    assert(hits == before, "clean regen repeated successful cooldown batch")
    bar.SetWidth = native
    -- A timer queued before combat must transfer its work to the same event route.
    source:SetWidth(451)
    changed(source)
    h.widgets:SetCombat(true)
    h:RunTimers()
    assert(bar:GetWidth() == 417, "width timer wrote protected geometry in combat")
    Regen()
    assert(bar:GetWidth() == 451 and later:GetWidth() == 451, "combat-deferred batch did not drain on regen")
end)

Case("pvp-context-regen", function()
    if arg[4] == "measure" then return end
    local driver = UF.pvpIndicatorContextDriver
    h.core.GF.GetConf("party").enabled = true
    h.core.GF.InvalidateCompiledSpecs("party")
    h.core.GF.RefreshHeaderLayout()
    h:SetRoster({ "player", "party1" })
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    local member = assert(h.core.GF.FrameForUnit("party1"), "no party member frame")
    local refresh, refreshes = UF.RefreshElements, 0
    UF.RefreshElements = function(...)
        refreshes = refreshes + 1
        return refresh(...)
    end
    local function Move(instance)
        zone.instance = instance
        h:Event("PLAYER_ENTERING_WORLD", false, false)
        h:Event("ZONE_CHANGED_NEW_AREA")
        h:RunTimers()
    end
    local function Check(expected, when)
        local player = UF.frames.player.pvpIndicatorIcon
        assert((player ~= nil and player:IsShown() == true) == expected, when .. ": wrong player PvP icon")
        local status = member._msufGFStatusRuntimeStatus
        assert((status ~= nil and status.pvp.enabled == true) == expected, when .. ": wrong group PvP icon")
    end
    local function Armed() return driver.events.PLAYER_REGEN_ENABLED ~= nil end
    zone.flagged = true
    for _, case in ipairs({
        { "none", "raid", true, true, false }, { "raid", "none", true, false, true },
        { "none", "pvp", false, false, true }, { "arena", "none", false, true, false },
    }) do
        local from, to, before, after = case[1], case[2], case[4], case[5]
        local label = from .. " to " .. to
        zone.warMode = case[3]
        h:Event("WAR_MODE_STATUS_UPDATE", zone.warMode)
        Move(from)
        Check(before, label .. ", start")
        Move(to)
        Check(after, label .. ", no combat")
        Move(from)
        assert(not Armed(), label .. ": the driver waits for a combat end without combat")
        h.widgets:SetCombat(true)
        refreshes = 0
        Move(to)
        Check(before, label .. ", in combat")
        assert(refreshes == 0, label .. ": PvP specs were rebuilt in combat")
        Regen()
        Check(after, label .. ", combat end")
        assert(refreshes == 1 and not Armed(), label .. ": combat end did not finish with one refresh")
        Regen()
        assert(refreshes == 1, label .. ": the next combat end refreshed again")
    end
    -- In and out again in one fight: nothing changed, so nothing is rebuilt.
    h.widgets:SetCombat(true)
    refreshes = 0
    Move("raid")
    Move("none")
    Regen()
    assert(refreshes == 0 and not Armed(), "an unchanged PvP context was rebuilt at combat end")
    UF.RefreshElements = refresh
end)

print("PASS pending native writes: " .. passed .. " cases (" .. flavor .. ")")
