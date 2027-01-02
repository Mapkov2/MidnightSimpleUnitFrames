-- <root> [client] [case filter]. Independent read-only review regressions.
-- Execute with the lane Lua slot. Each case loads the actual shipped modules;
-- injected failures sit at native frame methods or an existing consumer callback.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local addonSource = "@" .. root .. "/MidnightSimpleUnitFrames/"
local flavor = arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local kept, failed, passed = {}, {}, 0
local function Find(fn, wanted, seen)
    if type(fn) ~= "function" then return end
    seen = seen or {}
    if seen[fn] then return end
    seen[fn] = true
    for index = 1, 60 do
        local name, value = debug.getupvalue(fn, index)
        if not name then break end
        if name == wanted then return value, fn, index end
    end
    for index = 1, 60 do
        local name, value = debug.getupvalue(fn, index)
        if not name then break end
        if type(value) == "function" then
            local found, owner, slot = Find(value, wanted, seen)
            if owner then return found, owner, slot end
        end
    end
end
local function Required(fn, wanted)
    local value, owner, index = Find(fn, wanted)
    assert(owner, "missing reachable real upvalue " .. wanted)
    return value, owner, index
end
local function Set(fn, wanted, value)
    local _, owner, index = Required(fn, wanted)
    kept[#kept + 1] = value
    debug.setupvalue(owner, index, value)
end
local function World(nativeLayout, prepare)
    local h = Harness.New(root, flavor, { nativeLayout = nativeLayout, beforeBoot = function(h)
        MenuWorld.ApplyCoreTocMetadata(h.world)
        MenuWorld.InstallNativeUnitInputs(h.world)
        h.env.MAX_BOSS_FRAMES = 5
        h.env.AbbreviateNumbers, h.env.AbbreviateLargeNumbers, h.env.BreakUpLargeNumbers = tostring, tostring, tostring
        h.env.geterrorhandler = function() return function() end end
        if arg[4] and arg[4] ~= "-" then
            local load = h.world.LoadFile
            function h.world:LoadFile(path, addon, ns)
                local f = io.open(arg[4] .. "/" .. (path:match("(MidnightSimpleUnitFrames/.*)$") or path), "rb")
                if not f then return load(self, path, addon, ns) end
                local fn = assert(loadstring(f:read("*a"), "@" .. path))
                f:close()
                setfenv(fn, self.env)
                return pcall(fn, addon, ns)
            end
        end
        local load = h.world.LoadGraph
        function h.world:LoadGraph(addon, ...)
            if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
        end
        if prepare then prepare(h) end
    end })
    assert(h.UF.Factory.SpawnAll(), "real unit-frame factory did not spawn")
    return h
end
local function Handler(h, suffix)
    for _, frame in ipairs(h.widgets.frames) do
        local fn = frame.scripts and frame.scripts.OnEvent
        local info = fn and debug.getinfo(fn, "S")
        if info and info.source:find(suffix, 1, true) then return fn, frame end
    end
    error("missing live event handler " .. suffix)
end

local function Budget(label, fn)
    for _ = 1, 25 do fn() end
    local vm, calls = 0, 0
    debug.sethook(function(event)
        if debug.getinfo(2, "S").source:find(addonSource, 1, true) == 1 then
            if event == "count" then vm = vm + 1 else calls = calls + 1 end
        end
    end, "c", 1)
    fn()
    debug.sethook()
    local kb = math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        for _ = 1, 25 do fn() end
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 100 do fn() end
        kb = math.min(kb, collectgarbage("count") - before)
        collectgarbage("restart")
    end
    print(string.format("%s %s: %d VM, %d addon calls, %.3f KB/100", flavor, label, vm, calls, kb))
end
local function Case(name, body)
    if arg[3] == "measure" then
        if name ~= "castbar-pool-pass" and name ~= "focus-kick-supplied-state" then return end
    elseif arg[3] and arg[3] ~= "-" and not name:find(arg[3], 1, true) then return end
    local ok, why = pcall(body)
    if ok then passed = passed + 1; print("PASS " .. name)
    else failed[#failed + 1] = name .. ": " .. tostring(why); print("FAIL " .. failed[#failed]) end
end

for _, global in ipairs({ false, true }) do
    Case("alpha-" .. (global and "all" or "unit"), function()
        local h = World()
        local alpha, target = h.UF.elements.Alpha, assert(h.UF.frames.target)
        local flush = Required(alpha.RequestRefresh, "Flush")
        local pending = Required(flush, "pendingUnits")
        h.env.MSUF_DB.target.hpBarAlpha = 0.5
        local alphaTarget = assert(target.hpBar:GetStatusBarTexture())
        local native, hits, fault = alphaTarget.SetAlpha, 0, true
        alphaTarget.SetAlpha = function(self, ...)
            hits = hits + 1
            if fault then error("injected alpha native") end
            return native(self, ...)
        end
        local scope
        if not global then scope = "target" end
        alpha.RequestRefresh(scope)
        pcall(flush)
        assert(hits > 0, "actual alpha native method was not reached")
        if global then
            assert(Required(flush, "pendingAll"), "failed all-alpha request was acknowledged")
        else
            assert(pending.target, "failed unit-alpha request was acknowledged")
        end
        local before = hits
        fault = false
        assert(pcall(flush), "alpha retry raised")
        assert(hits > before, "unchanged alpha retry skipped the failed frame")
        assert(not pending.target, "successful alpha retry retained unit request")
        if global then assert(not Required(flush, "pendingAll"), "successful all-alpha request stayed pending") end
    end)
end

Case("preview-host", function()
    local h, hits, fault = World(), 0, true
    local kit = h.UF.PreviewKit
    local host = kit.NewHost(h.env.UIParent, { after = function() end, paint = function()
        hits = hits + 1
        if fault then error("injected preview paint") end
    end })
    -- Activate is deliberately clean; the failure is the actual coalesced run.
    fault = false
    host:Activate()
    host:Request("retained-preview-reason")
    fault = true
    pcall(host.run)
    assert(host.queued and host.reason == "retained-preview-reason", "failed preview consumed queued paint/reason")
    local before = hits
    fault = false
    host.run()
    assert(hits > before and not host.queued, "unchanged preview retry did not finish")
end)

Case("preview-host-deactivate-request", function()
    local h, jobs = World(), {}
    local host = h.UF.PreviewKit.NewHost(h.env.UIParent, {
        after = function(_, fn) jobs[#jobs + 1] = fn end, paint = function() end,
    })
    host:Activate()
    assert(host:Request("same") and #jobs == 1)
    host:Deactivate()
    table.remove(jobs, 1)()
    host:Activate()
    assert(host:Request("same") and #jobs == 1,
        "inactive callback left scheduled=true and permanently suppressed fresh request")
end)

Case("preview-host-reentrant-same-reason", function()
    local h, jobs, hits, again = World(), {}, 0, false
    local host
    host = h.UF.PreviewKit.NewHost(h.env.UIParent, {
        after = function(_, fn) jobs[#jobs + 1] = fn end,
        paint = function()
            hits = hits + 1
            if again then again = false; host:Request("same") end
        end,
    })
    host:Activate()
    assert(host:Request("same") and #jobs == 1)
    again = true
    local before = hits
    table.remove(jobs, 1)()
    assert(#jobs == 1, "reentrant same-reason paint did not schedule followup")
    table.remove(jobs, 1)()
    assert(hits == before + 2 and not host.queued and not host.scheduled,
        "old paint success acknowledged newer same-reason request")
end)

Case("blizzard-pending-hide", function()
    local h = World()
    local event = Handler(h, "MSUF_UF_Group_Blizzard.lua")
    local flush = Required(event, "FlushPending")
    local pending = Required(flush, "pendingHide")
    local owned = Required(flush, "ownedFrames")
    local frame = h.env.CreateFrame("Frame")
    owned[frame], pending[frame] = { hidden = true }, true
    local native, fault, hits = frame.Hide, true, 0
    frame.Hide = function(self, ...)
        hits = hits + 1
        if fault then error("injected native group Hide") end
        return native(self, ...)
    end
    pcall(flush)
    assert(hits > 0, "real pending-hide native method was not reached")
    assert(pending[frame], "failed pending-hide entry was acknowledged")
    fault = false
    local before = hits
    assert(pcall(flush))
    assert(hits > before and not pending[frame], "unchanged hide retry did not finish")
end)

-- No MSUF group frames, and only one of Raid and Mythic Raid on Blizzard's frames: they share one container. After a login in a
-- raid it is on screen and can be parked only once the raid is left. Missing that moment hides it hard at the next switch.
for _, kinds in ipairs({ { "raid", "mythicraid" }, { "mythicraid", "raid" } }) do
    Case("blizzard-raid-container-after-leaving-" .. kinds[1], function()
        local container
        local difficulty = { raid = 15, mythicraid = 16 }
        local live = kinds[1]
        local h = World(false, function(h)
            local env = h.env
            env.GetInstanceInfo = function() return "Place", h.raid and "raid" or "none", h.raid and difficulty[live] or 0 end
            env.GetRaidDifficultyID = function() return difficulty[live] end
            container = env.CreateFrame("Frame", "CompactRaidFrameContainer", env.UIParent)
            env.CompactRaidFrameContainer = container
            -- CompactRaidFrameManager_OnEvent: Blizzard shows the container in a raid only.
            local manager = env.CreateFrame("Frame")
            manager:SetScript("OnEvent", function() container:SetShown(env.IsInRaid()) end)
            manager:RegisterEvent("PLAYER_ENTERING_WORLD")
            manager:RegisterEvent("GROUP_ROSTER_UPDATE")
        end)
        local gf = h.GF
        if not h.core.Client.SupportsGroupKind("mythicraid") then return end
        for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
            gf.GetConf(kind).enabled, gf.GetConf(kind).blizzardFallbackMode = false, kind == kinds[2] and "NONE" or "SHOW"
        end
        local function Parked() return container:GetParent():GetName() == "MSUF_GF_BlizzardSmallRaidParent" end
        local function Go(size)
            if size == 1 then h:SetRoster({ "player" }) else h:SetRaid(size) end
            h:Event("GROUP_ROSTER_UPDATE")
            h:RunDeferred()
        end
        h:SetRaid(20)
        gf.RefreshHeaderLayout()
        h:Event("PLAYER_ENTERING_WORLD")
        h:RunDeferred()
        assert(container:IsShown() and not Parked(), "the login did not leave Blizzard's raid frames on screen")
        Go(1)
        assert(Parked(), "leaving the raid did not park Blizzard's raid container")
        Go(20)
        for _, kind in ipairs({ kinds[2], kinds[1] }) do
            live = kind
            h:Event("PLAYER_DIFFICULTY_CHANGED")
            h:RunDeferred()
            assert(container:IsShown() and Parked(), "the switch to " .. kind .. " hid Blizzard's raid container until a reload")
            assert(container:GetParent():GetAttribute("msufRevealRaid") == (kind == kinds[1]), kind .. ": wrong Blizzard raid frames")
        end
        assert(#h.violations == 0, h.violations[1])
    end)
end

Case("width-source-signature", function()
    local h = World()
    local cb, db = h.core.Castbars, h.env.MSUF_DB
    db.general.enableTargetCastbar, db.general.castbarTargetMatchWidth = true, "unitframe"
    cb.Backend.Set("target", "MSUF", db.general)
    cb.Config.Invalidate()
    local g = cb.Config.Read().general
    local bar = h.env.CreateFrame("Frame")
    bar:SetSize(200, 18)
    cb.Frames.target = bar
    cb.Anchors.UpdateCastbarWidthSourceSync(g, "target")
    local flush = Required(cb.Anchors.UpdateCastbarWidthSourceSync, "FlushWidthSourceSync")
    local dirty = Required(flush, "dirtyWidthSourceUnits")
    local source = assert(h.core.Client.IsRetail and h.UF.frames.target or cb.Anchors.GetCastbarUnitframeWidthSource("target"))
    source:SetWidth(source:GetWidth() + 37)
    dirty.target = true
    local native, hits, fault = bar.SetWidth, 0, true
    bar.SetWidth = function(self, ...)
        hits = hits + 1
        if fault then error("injected castbar native width") end
        return native(self, ...)
    end
    pcall(flush)
    assert(hits > 0, "real castbar width native was not reached")
    assert(dirty.target, "failed source-width request was acknowledged")
    fault = false
    local before = hits
    assert(pcall(flush))
    assert(hits > before, "unchanged source signature suppressed failed castbar retry")
    assert(not dirty.target, "successful width-source retry stayed dirty")
end)

-- Width mode = Unit frame: the castbar covers its frame and the outline around it, so a new outline thickness moves both
-- edges at once. Rounded frames and the Classic clients place it by its left edge and a width, the others by two corners.
for _, shape in ipairs({ "square", "rounded" }) do
    Case("castbar-follows-outline-" .. shape, function()
        local h = World(true)
        local cb, db = h.core.Castbars, h.env.MSUF_DB
        db.bars.roundedFramesEnabled, db.bars.roundedUnitFrames = shape == "rounded", true
        db.bars.barOutlineThickness = 2
        local units = {}
        for _, unit in ipairs({ "player", "target", "focus" }) do
            local def, frame = cb.UNIT_CASTBAR[unit], h.UF.frames[unit]
            if frame then
                units[#units + 1] = unit
                db.general[def.enable], db.general[def.match], db.general[def.detached] = true, "unitframe", false
                -- In the client the health bar spans its frame; the fixture has no stretch sizing.
                frame.hpBar.GetWidth = function() return frame:GetWidth() end
                frame.hpBar.GetLeft = function() return frame:GetLeft() end
            end
        end
        assert(#units >= 2, "player and target frames are missing")
        h.core.ProfileRuntime.Apply("LOGIN", true)
        cb.Previews.PositionTargetCastbarPreview()
        h:RunTimers()
        local left, width = {}, {}
        local function Bars(visit)
            for _, unit in ipairs(units) do visit(unit, assert(cb.Frames[unit], unit .. " castbar missing")) end
            visit("target preview", assert(cb.Frames.targetPreview, "target preview missing"))
        end
        Bars(function(name, bar) left[name], width[name] = bar:GetLeft(), bar:GetWidth() end)
        db.bars.barOutlineThickness = 8
        h.core.ApplyService.RequestBarOutline("MSUF2_BAR_OUTLINE")
        h:RunTimers()
        Bars(function(name, bar)
            assert(bar:GetWidth() == width[name] + 12, name .. " castbar kept the width of the old frame outline: "
                .. bar:GetWidth() .. " instead of " .. width[name] + 12)
            assert(bar:GetLeft() == left[name] - 6, name .. " castbar kept the left edge of the old frame outline: "
                .. bar:GetLeft() .. " instead of " .. left[name] - 6)
        end)
        -- The texts and the artwork follow the new width too: a full refresh finds nothing left to change.
        local general = db.general
        general.castbarTargetShowTargetName, general.castbarArtworkEnabled = true, true
        general.castbarPlayerSpellNamePosition, general.castbarTargetSpellNamePosition = "BELOW", "BELOW"
        cb.Core.ApplyAllCastbarsAndSync()
        h:RunTimers()
        local function Widths(bar)
            local art = bar._msufCastbarArtwork
            return { bar.castText:GetWidth(), bar.castTargetText:GetWidth(), art and art.name and art.name:GetWidth() or 0,
                bar.statusBar:GetWidth(), outer = bar:GetWidth() }
        end
        local before = {}
        Bars(function(name, bar) before[name] = Widths(bar) end)
        for _, unit in ipairs(units) do
            db[unit].width = 120
            h.core.ApplyService.RequestUnit(unit, "MENU_TEST", { applyUnit = true })
        end
        h:RunTimers()
        db.bars.barOutlineThickness = 4
        h.core.ApplyService.RequestBarOutline("MSUF2_BAR_OUTLINE")
        h:RunTimers()
        Bars(function(name, bar)
            local synced = Widths(bar)
            assert(synced.outer < before[name].outer, name .. " castbar did not shrink with its frame")
            cb.Visuals.RefreshCastbarFrame(bar)
            for index, part in ipairs({ "spell name", "target name", "name panel", "status bar" }) do
                local want = Widths(bar)[index]
                assert(synced[index] == want, name .. " castbar kept a stale " .. part .. " width: " .. synced[index] .. " instead of " .. want)
            end
        end)
    end)
end

-- A cooldown addon can hang its viewer on a restricted aura container: the viewer's geometry, and that of a castbar anchored to
-- it, is secret then. The next pass moves the castbar off the viewer; until then nothing may use the height it reads.
Case("castbar-leaves-secret-viewer", function()
    local h = World(true)
    if not h.core.Client.IsRetail then return end
    local cb, general, env = h.core.Castbars, h.env.MSUF_DB.general, h.env
    local secret = {}
    local viewer = env.CreateFrame("Frame")
    viewer:SetSize(300, 30)
    viewer:SetPoint("CENTER", env.UIParent, "CENTER", 0, 0)
    viewer:Show()
    local viewerSecret = false
    viewer.IsAnchoringSecret = function() return viewerSecret end
    env.UtilityCooldownViewer = viewer
    general.enablePlayerCastbar, general.castbarPlayerMatchWidth, general.castbarPlayerAnchorToUtility = true, "utility", true
    general.castbarPlayerBarHeight = 22
    h.core.ProfileRuntime.Apply("LOGIN", true)
    h:RunTimers()
    local bar = assert(cb.Frames.player, "player castbar missing")
    local tick = bar.statusBar:CreateTexture()
    bar.empowerStageTicks = { tick }
    local function OnViewer() return select(2, bar:GetPoint(1)) == viewer end
    assert(OnViewer() and bar:GetWidth() == 300, "fixture did not anchor the player castbar to the viewer")
    viewer:SetWidth(130)
    cb.Anchors.RefreshCastbarCooldownWidthSource("UtilityCooldownViewer")
    local textWidth = bar.castText:GetWidth()
    assert(OnViewer() and bar:GetWidth() == 130 and textWidth < 130, "the player castbar texts did not follow the viewer's width")
    assert(tick:GetHeight() == 22, "empower stage ticks missed the castbar height")
    viewerSecret = true
    local getHeight, used = bar.GetHeight, false
    bar.GetHeight = function(self) if OnViewer() then return secret end return getHeight(self) end
    local setHeight = tick.SetHeight
    tick.SetHeight = function(self, height) used = used or height == secret return setHeight(self, height) end
    cb.Anchors.RefreshCastbarCooldownWidthSource("UtilityCooldownViewer")
    assert(not used, "empower stage ticks used the secret height of a castbar still anchored to the viewer")
    assert(not OnViewer() and tick:GetHeight() == 22, "the player castbar stayed on a viewer with secret geometry")
end)

Case("cooldown-width-pending", function()
    local h = World()
    local db = h.env.MSUF_DB
    db.target.detachedPowerBarWidthMode = "cooldown"
    db.target.powerBarDetached, db.target.showPowerBar = true, true
    local source = h.env.CreateFrame("Frame")
    source:SetSize(321, 20)
    source:Show()
    h.env.EssentialCooldownViewer = source
    h.UF.Config.Refresh()
    assert(h.UF.Apply("target"))
    local target = h.UF.frames.target
    local bar = assert(target.targetPowerBar)
    assert(target.MSUFSpec.power.detachedWidthFrameName == "EssentialCooldownViewer",
        "actual detached power spec did not select viewer")
    local schedule = h.core.PublicGlobals.MSUF_ScheduleCooldownWidthRefresh
    local flush = Required(schedule, "FlushCooldownWidthRefresh")
    source:SetWidth(417)
    local native, hits, fault = bar.SetWidth, 0, true
    bar.SetWidth = function(self, ...)
        hits = hits + 1
        if fault then error("injected detached native width") end
        return native(self, ...)
    end
    assert(schedule("EssentialCooldownViewer"))
    pcall(flush)
    assert(hits > 0, "real detached power width writer was not reached")
    assert(Required(flush, "cooldownWidthRefreshPendingMask") ~= 0,
        "failed cooldown-width batch consumed pending mask")
    local before = hits
    fault = false
    assert(pcall(flush))
    assert(hits > before, "unchanged cooldown-width retry skipped actual writer")
    assert(Required(flush, "cooldownWidthRefreshPendingMask") == 0, "successful width batch stayed pending")
end)

Case("cooldown-observer-hook-latch", function()
    local h = World()
    local ensure = h.core.PublicGlobals.MSUF_EnsureCooldownWidthObservers
    local observe = Required(ensure, "ObserveCooldownWidthFrame")
    local hooked = Required(observe, "cooldownWidthHooked")
    local source = h.env.CreateFrame("Frame")
    source:SetSize(321, 20)
    source:Show()
    local native, fault, hits = source.HookScript, true, 0
    source.HookScript = function(self, ...)
        hits = hits + 1
        if fault then error("injected native source HookScript") end
        return native(self, ...)
    end
    pcall(observe, source, 1)
    assert(hits > 0, "real source HookScript was not reached")
    assert(not hooked[source], "failed first HookScript stamped source fully hooked")
    fault = false
    local before = hits
    assert(observe(source, 1))
    assert(hits >= before + 3 and hooked[source], "unchanged observer retry omitted one of three hooks")
end)

Case("portrait-click-regen", function()
    local h = World()
    local portrait = h.UF.elements.Portrait
    local applyClick = Required(portrait.Apply, "ApplyPortraitClickTarget")
    local pending = Required(applyClick, "pendingPortraitClicks")
    local target = h.UF.frames.target
    -- Test the disabling branch too: it is a real protected click-target write.
    local button = h.env.CreateFrame("Button", nil, target)
    target.MSUFPortraitClickTarget = button
    local native, hits, fault = button.Hide, 0, false
    button.Hide = function(self, ...)
        hits = hits + 1
        if fault then error("injected portrait click native") end
        return native(self, ...)
    end
    h:EnterCombat()
    applyClick(target, { enabled = false })
    assert(pending[target], "actual portrait request was not deferred")
    local driver = Required(applyClick, "portraitClickReplay")
    h.widgets:SetCombat(false)
    fault = true
    pcall(driver.scripts.OnEvent, driver, "PLAYER_REGEN_ENABLED")
    assert(hits > 0, "portrait replay bypassed actual click-target method")
    assert(pending[target] and driver.events.PLAYER_REGEN_ENABLED,
        "portrait failure lost request or unregistered its only retry driver")
    local before = hits
    fault = false
    assert(pcall(driver.scripts.OnEvent, driver, "PLAYER_REGEN_ENABLED"))
    assert(hits > before and not pending[target], "unchanged portrait retry did not finish")
end)

Case("range-covered-movement", function()
    local h = World()
    local driver = Required(h.UF.Range.Driver.SetEventHandler, "eventHandler")
    local move = Required(driver, "HandleMovement")
    local rearm = Required(move, "RearmPoll")
    local arm = Required(rearm, "ArmPollTimer")
    local samples, starts, cancels, boss = 0, 0, 0, 0
    -- Feed the real movement dispatcher a covered target and observe the
    -- sampling/scheduler boundaries. No frame or timer is created by the test.
    Set(move, "pollSetDirty", false)
    Set(move, "pollCount", 1)
    Set(move, "pollUnits", { "target" })
    Set(move, "pollBossCount", 0)
    Set(rearm, "pollBlindCount", 0)
    Set(arm, "pollQueued", false)
    Set(move, "EvaluateUnit", function(unit)
        if unit == "boss1" then boss = boss + 1
        elseif unit == "target" then samples = samples + 1 end
    end)
    Set(arm, "Scheduler", {
        ScheduleAfter = function() starts = starts + 1 end,
        CancelScheduled = function() cancels = cancels + 1 end,
    })
    local calls, vm = 0, 0
    local function Observe(kind)
        local info = debug.getinfo(2, "Sf")
        if kind == "call" and info.func == rearm then calls = calls + 1 end
        if kind == "count" and info.source:find("MSUF_UF_RangeFade.lua", 1, true) then vm = vm + 1 end
    end
    local n = arg[3] == "range-covered-movement" and 48 or 2
    debug.sethook(Observe, "c", n == 48 and 1 or 0)
    local ok, err = pcall(function()
        for i = 1, n do
            driver(nil, "PLAYER_STARTED_MOVING")
            driver(nil, "PLAYER_STOPPED_MOVING")
        end
    end)
    debug.sethook()
    assert(ok, err)
    assert(samples == n * 2 and starts == n and cancels == n and not Required(arm, "pollQueued"),
        "covered movement lost its immediate final sample or left a wake queued")
    if n == 48 then print(("movement: %d samples, %d starts, %d cancels, %d rearms, %d range VM"):format(samples, starts, cancels, calls, vm)) end
    Set(rearm, "pollBlindCount", 1)
    driver(nil, "PLAYER_STOPPED_MOVING")
    assert(starts == n + 1 and Required(arm, "pollQueued"), "blind target lost its idle heartbeat")
    Set(rearm, "pollBlindCount", 0)
    driver(nil, "PLAYER_STOPPED_MOVING")
    Set(move, "pollBossCount", 1)
    Set(move, "pollBossUnits", { "boss1" })
    Set(rearm, "pollBossInterval", 0.25)
    driver(nil, "PLAYER_STOPPED_MOVING")
    assert(boss == 1 and starts == n + 2 and Required(arm, "pollQueued"), "boss lost its sample or independent deadline")
    assert(calls == n, "covered stops rebuilt a schedule without a deadline")
end)

Case("realtime-power-current", function()
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local id, token, value, maximum = 1, "RAGE", 30, 100
    local h = World(false, function(w)
        local e = w.env
        e.issecretvalue = secrets.IsSecret
        e.UnitPowerType = function() return id, token end
        e.UnitPower = function(_, kind) return (kind == nil or kind == id) and value or 0 end
        e.UnitPowerMax = function(_, kind) return (kind == nil or kind == id) and maximum or 5 end
        e.UnitPowerPercent = function() return value * 100 / maximum end
        local function Format(v) return secrets.IsSecret(v) and "protected" or tostring(v) end
        e.AbbreviateNumbers, e.AbbreviateLargeNumbers, e.BreakUpLargeNumbers = Format, Format, Format
    end)
    local db = h.env.MSUF_DB
    db.bars.realtimePowerText, db.general.colorPowerTextByType = true, true
    local cfg = db.player
    cfg.showPower, cfg.showPowerText, cfg.showPowerBar = true, true, true
    cfg.powerTextLeft, cfg.powerTextCenter, cfg.powerTextRight = "NONE", "NONE", "CURRENT"
    local function Apply()
        h.UF.Config.Refresh()
        assert(h.UF.Apply("player"))
        h:RunDeferred()
    end
    Apply()
    local f = assert(h.UF.frames.player)
    local rt, text = f._msufTextRuntime, h.UF.elements.PowerText
    local event, onEvent = "UNIT_POWER_FREQUENT", assert(f.scripts.OnEvent)
    local selected = text.SelectEventUpdate(f, f.MSUFSpec, event, text.Update)
    onEvent(f, "UNIT_DISPLAYPOWER", "player", token)
    onEvent(f, "UNIT_MAXPOWER", "player", token)
    local hot, calls = assert(rt.powerHot), 0
    value = 41
    debug.sethook(function()
        if debug.getinfo(2, "f").func == hot then calls = calls + 1 end
    end, "c")
    local ok, err = pcall(onEvent, f, event, "player", token)
    debug.sethook()
    assert(ok, err)
    assert(rt._lastPowerRaw == 41 and rt._lastPowerMaxRaw == nil, "realtime text missed the bar payload")
    assert(calls == 0, "steady realtime CURRENT entered the generic power runtime")
    local fs = rt.powerSlots[1].fs
    local write, writes = fs.SetText, 0
    fs.SetText = function(self, ...) writes = writes + 1; return write(self, ...) end
    for i = 1, 2 do
        selected(f, event, "player", secrets.New(), nil, id, token, false)
        assert(secrets.IsSecret(rt._lastPowerRaw) and writes == i, "protected write was lost or delayed")
    end
    -- A queued ordinary update must yield to the realtime sample, with no second paint at drain.
    local deferred = text.SelectEventUpdate(f, f.MSUFSpec, "UNIT_POWER_UPDATE", text.Update)
    local flush = Required(deferred, "FlushDirtyText")
    local previousMask = f._msufTextDirtyMask
    deferred(f, "UNIT_POWER_UPDATE", "player", value, nil, id, token, false)
    assert(f._msufTextDirtyQueued and f._msufTextDirtyMask ~= previousMask and writes == 2, "ordinary power update did not queue")
    value = 46
    onEvent(f, event, "player", token)
    assert(f._msufTextDirtyMask == previousMask and rt._lastPowerRaw == 46 and writes == 3, "pending power survived the realtime write")
    flush()
    assert(not f._msufTextDirtyQueued and writes == 3 and rt._lastPowerRaw == 46, "drain replayed the superseded power update")
    fs.SetText = write
    f._msufTextPowerTypeKnown, f._msufPowerTextColorInitialized = nil, nil
    id, token, value = 3, "ENERGY", 49
    onEvent(f, "UNIT_DISPLAYPOWER", "player", token)
    onEvent(f, event, "player", token)
    assert(f._msufTextPowerToken == token and f._msufPowerTextColorToken == token, "stale resource identity or color")
    -- A temporary percent source changes the native range and fill. Switch
    -- back without Apply or another MAXPOWER, with an unchanged raw value.
    do
        local bar, power = assert(f.targetPowerBar), h.UF.elements.Power
        local native, last = bar.SetValue
        bar.SetValue = function(self, n, ...) last = n return native(self, n, ...) end
        maximum, value = 100000, 50000
        onEvent(f, "UNIT_MAXPOWER", "player", token)
        assert(bar._msufMinMax == maximum)
        power.UpdateValuePercentPath(f, event, "player", token)
        if bar._msufMinMax == 100 then
            assert(last == 50, "percent fixture did not paint half power")
            onEvent(f, event, "player", token)
            assert(bar._msufMinMax == maximum and last == value, "current route reused a percent range or value")
        else
            assert(flavor == "Forever", "Mainline did not use the percent source")
        end
        bar.SetValue = native
        maximum, value = 100, 49
        onEvent(f, "UNIT_MAXPOWER", "player", token)
    end
    -- Change only the color. Both the bar and the text still identify the same ENERGY sample.
    local function CheckColor(byType)
        local runtime = f._msufTextRuntime
        assert(runtime.powerColorByType == byType and f._msufTextPowerToken == token, "wrong color fixture")
        local slot = runtime.powerSlots[1].fs
        local r, g, b, a = slot._msufTextR, slot._msufTextG, slot._msufTextB, slot._msufTextA
        h.core.UFText.SetPowerTextColor(f, 0.19, 0.27, 0.35, 0.125)
        assert(a and slot._msufTextA ~= a, "color fixture did not displace the text color")
        if byType then f._msufPowerTextColorToken = "RAGE" else f._msufPowerTextColorType = id end
        f.scripts.OnEvent(f, event, "player", token)
        assert(slot._msufTextR == r and slot._msufTextG == g and slot._msufTextB == b and slot._msufTextA == a,
            "same-resource tick did not repair the text color")
        assert(f._msufTextPowerType == id and f._msufTextPowerToken == token and runtime._lastPowerRaw == value,
            "color repair changed the resource")
    end
    CheckColor(true)
    db.general.colorPowerTextByType, cfg.directTextLayout = false, false
    Apply()
    f.scripts.OnEvent(f, event, "player", token)
    CheckColor(false)
    cfg.powerTextRight = "CURMAX"
    Apply()
    selected(f, event, "player", 51, 120, id, token, false)
    rt = f._msufTextRuntime
    assert(rt._lastPowerRaw == 51 and rt._lastPowerMaxRaw == 120, "previous event route lost the new maximum")
end)

Case("group-power-deficit", function()
    local unit, mana, cap = "party1", 35, 100
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local h = Harness.New(root, flavor, { beforeBoot = function(w)
        local e = w.env
        e.MAX_BOSS_FRAMES, e.TotemFrame = 5, false
        e.issecretvalue = secrets.IsSecret
        e.UnitGroupRolesAssigned = function(u) return u == unit and "HEALER" or "DAMAGER" end
        e.UnitClass = function() return "Priest", "PRIEST", 5 end
        e.UnitPowerType = function() return 0, "MANA" end
        e.UnitPower = function(u) return u == unit and mana or 100 end
        e.UnitPowerMax = function(u) return u == unit and cap or 100 end
        e.UnitPowerPercent = function(u) return e.UnitPower(u) * 100 / e.UnitPowerMax(u) end
        e.UnitHasPowerType = function() return true end
        e.UnitHealth = function() return 80 end
        e.UnitHealthMax = function() return 100 end
        e.AbbreviateNumbers, e.AbbreviateLargeNumbers, e.BreakUpLargeNumbers = tostring, tostring, tostring
    end })
    local gf, menu = h.GF, h.core.MSUF2
    local page, bars = menu.GroupPage, menu.GroupBarsParts
    gf.GetConf("party").enabled = true
    gf.InvalidateCompiledSpecs("party")
    gf.RefreshHeaderLayout()
    h:SetRoster({ "player", unit })
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
    local f = assert(gf.FrameForUnit(unit))
    assert(f:IsShown() and page.CurrentScope() == "party" and gf.GetUnitGroupRole(unit) == "HEALER")
    bars.SetPowerTextEnabled(true)
    h:RunDeferred()
    local slots = bars.TextSlotSpecs(bars.TextValueTabs[2])
    local function Choose(side, mode)
        local slot = slots[side:lower()]
        page.Set("party", slot.key, bars.SlotModeConvert("party", slot, false, mode), "visual")
        h:RunDeferred()
        f = assert(gf.FrameForUnit(unit))
        assert(f.MSUFSpec.text["power" .. side] == mode)
    end
    local function PowerText(side)
        local fs = assert(f["powerText" .. side], side .. " power text missing after selection")
        assert(f:IsShown() and fs:IsShown(), side .. " power text hidden")
        return fs:GetText()
    end
    local function Tick(event, value, maximum)
        mana, cap = value, maximum
        h:Event(event, unit, "MANA")
        h:RunDeferred()
        if f._msufTextDirtyMask then
            for _, t in ipairs(h.widgets.tickers) do
                if not t.cancelled and debug.getinfo(t.callback, "S").source:find("MSUF_UF_Text_Drain.lua", 1, true) then
                    h.widgets:AdvanceTime(t.delay)
                    t.callback(t)
                end
            end
            h:RunDeferred()
        end
        assert(not f._msufTextDirtyMask and #h.eventErrors == 0, h.eventErrors[1] or "power text did not drain")
    end
    for _, side in ipairs({ "Center", "Left", "Right" }) do
        Choose(side, "CURMAX")
        assert(PowerText(side) == "35 / 100")
        Choose(side, "DEFICIT")
        assert(PowerText(side) == "-65", side .. " power deficit at 35/100 should be -65")
        Tick("UNIT_POWER_UPDATE", 44, 100)
        assert(PowerText(side) == "-56")
        Tick("UNIT_MAXPOWER", 44, 110)
        assert(PowerText(side) == "-66", "maximum-only change left stale power deficit")
        Tick("UNIT_POWER_UPDATE", 110, 110)
        assert(PowerText(side) == "")
        Tick("UNIT_POWER_UPDATE", 35, 110)
        assert(PowerText(side) == "-75")
        Tick("UNIT_MAXPOWER", 35, 100)
        assert(PowerText(side) == "-65")
        local rt = f._msufTextRuntime
        rt.powerHot(f, "UNIT_POWER_UPDATE", unit, secrets.New(), 100, 0, "MANA")
        assert(PowerText(side) == "")
        rt.powerHot(f, "UNIT_POWER_UPDATE", unit, 35, 100, 0, "MANA")
        assert(PowerText(side) == "-65")
        rt.powerHot(f, "UNIT_POWER_UPDATE", unit, 35, secrets.New(), 0, "MANA")
        assert(PowerText(side) == "")
        Choose(side, "NONE")
    end
    Choose("Center", "DEFICIT")
    Choose("Left", "CURMAX")
    assert(PowerText("Left") == "35 / 100" and PowerText("Center") == "-65")
    Tick("UNIT_POWER_UPDATE", 44, 100)
    assert(PowerText("Left") == "44 / 100" and PowerText("Center") == "-56")
end)

Case("group-role-settle", function()
    local h = World()
    h.GF.GetConf("raid").enabled = true
    h.GF.InvalidateCompiledSpecs("raid")
    h:SetRaid(5)
    h.GF.RefreshHeaderLayout()
    h:RunTimers()
    local frame = assert(h.GF.FrameForUnit("raid4"))
    local event = Handler(h, "MSUF_UF_Group_Runtime.lua")
    local flush = Required(event, "FlushHeaderLayoutSettle")
    local original, fault, hits = assert(frame._msufUpdateGroupStatusState), true, 0
    frame._msufUpdateGroupStatusState = function(self, ...)
        hits = hits + 1
        if fault then error("injected actual role status update") end
        return original(self, ...)
    end
    event(nil, "PLAYER_ROLES_ASSIGNED")
    pcall(flush)
    assert(hits > 0, "actual settled role-update callback was not reached")
    local before = hits
    fault = false
    assert(pcall(flush))
    assert(hits > before, "failed role settle reset to layout and skipped unchanged role retry")
end)

local function BusHandler(h, event, key)
    local bus = h.core.EventBus
    local entry = assert(bus and bus.handlers[event], "missing actual bus event " .. event)
    local index = assert(entry.index[key], "missing actual bus listener " .. key)
    return assert(entry.list[index].fn)
end

Case("castbar-pool-pass", function()
    local h = World()
    local cb = h.core.Castbars
    local kind = h.UF.frames.boss1 and "boss" or h.UF.frames.arena1 and "arena"
    if not kind then print("NOT APPLICABLE: no supported boss/arena pool on " .. flavor); return end
    cb.Backend.Set(kind, "MSUF", h.env.MSUF_DB.general)
    cb.Config.Invalidate()
    local pool = assert(cb.Pools.kinds[kind])
    local bars = assert(pool.Ensure())
    local first = assert(bars[1])
    local queue = Required(pool.HandleLifecycle, "QueuePass")
    local flush = Required(queue, "FlushPass")
    if arg[3] == "measure" then Budget("pool-pass", function() queue(); flush() end); return end
    local native, fault, hits = first.Hide, true, 0
    first.Hide = function(self, ...)
        hits = hits + 1
        if fault then error("injected pool native Hide") end
        return native(self, ...)
    end
    queue()
    pcall(flush)
    assert(hits > 0, "actual RefreshFromUnit -> StopCastbar -> native Hide was not reached")
    assert(Required(flush, "passPendingGeneration") ~= nil, "failed pool pass acknowledged its generation")
    local before = hits
    fault = false
    assert(pcall(flush))
    assert(hits > before and Required(flush, "passPendingGeneration") == nil,
        "unchanged pool pass retry did not finish")
    -- Reopen the bar so this pass must cross the native Hide boundary again.
    -- A fully stopped hidden bar legitimately has no native work to reenter.
    first:Show()
    local reentered = false
    first.Hide = function(self, ...)
        if not reentered then reentered = true; queue() end
        return native(self, ...)
    end
    queue()
    flush()
    assert(reentered, "visible pool bar did not reach the reentrant native Hide")
    assert(Required(flush, "passPendingGeneration") ~= nil, "old pool pass consumed reentrant same-generation request")
    flush()
    assert(Required(flush, "passPendingGeneration") == nil)
end)

Case("castbar-preview-end-batch", function()
    local h = World()
    local preview = assert(h.core.Castbars.Pools.previews.boss)
    local frame = assert(preview:Create(1))
    local native, fault, hits = frame.Hide, true, 0
    frame.Hide = function(self, ...)
        hits = hits + 1
        if fault then error("injected batch preview native Hide") end
        return native(self, ...)
    end
    preview:BeginBatch()
    preview:Update()
    assert(preview.batchPending)
    pcall(preview.EndBatch, preview)
    assert(hits > 0, "actual batched Preview.Update -> HideAll did not reach native Hide")
    assert(preview.batchPending, "failed preview batch acknowledged its pending paint")
    local before = hits
    fault = false
    preview:BeginBatch()
    preview:EndBatch()
    assert(hits > before and not preview.batchPending, "unchanged next batch skipped failed preview paint")
end)

Case("castbar-preview-combat-pending", function()
    local h = World()
    local cb, db = h.core.Castbars, h.env.MSUF_DB
    local kind = h.UF.frames.boss1 and "boss" or h.UF.frames.arena1 and "arena"
    if not kind then print("NOT APPLICABLE: no supported boss/arena unit preview on " .. flavor); return end
    local function CheckSubscriptions(expected)
        local count = 0
        for _, entry in pairs(h.core.EventBus.handlers) do
            for key in pairs(entry.index) do
                if key:find("^MSUF_BOSS_PREVIEW") then count = count + 1 end
            end
        end
        assert(count == expected, "pool preview listeners: expected " .. expected .. ", got " .. count)
    end
    CheckSubscriptions(0)
    db.general.castbarPlayerPreviewEnabled = true
    cb.Backend.Set(kind, "MSUF", db.general)
    cb.Config.Invalidate()
    h.env.MSUF_UnitEditModeActive = true
    cb.Previews.UpdatePlayerCastbarPreview()
    cb.Previews.UpdatePlayerCastbarPreview()
    CheckSubscriptions(7)
    local preview = assert(cb.Pools.previews[kind])
    local frame = assert(preview:Create(1))
    assert(preview:ShownInEditMode(), "actual preview is not enabled in Edit Mode")
    h.UF.frames[kind .. "1"]:Hide()
    -- A hidden unit preview makes Update hide its paired castbar.
    local native, fault, hits = frame.Hide, true, 0
    frame.Hide = function(self, ...)
        hits = hits + 1
        if fault then error("injected pending pool preview native Hide") end
        return native(self, ...)
    end
    local markPending = BusHandler(h, "PLAYER_REGEN_DISABLED", "MSUF_BOSS_PREVIEW_COMBAT_START")
    local flush = BusHandler(h, "PLAYER_REGEN_ENABLED", "MSUF_BOSS_PREVIEW_COMBAT_END")
    markPending()
    assert(Required(flush, "poolPreviewsPending"))
    pcall(flush)
    assert(hits > 0, "actual combat pending preview loop did not reach native Hide")
    assert(Required(flush, "poolPreviewsPending"), "failed combat preview paint acknowledged pending work")
    local before = hits
    fault = false
    assert(pcall(flush))
    assert(hits > before and not Required(flush, "poolPreviewsPending"), "unchanged pending preview retry failed")
    markPending()
    cb.Previews.HideAllCastbarPreviews()
    CheckSubscriptions(0)
    assert(not Required(flush, "poolPreviewsPending"), "pending preview work survived exit")
    db.general.castbarPlayerPreviewEnabled = true
    cb.Previews.UpdatePlayerCastbarPreview()
    CheckSubscriptions(7)
    db.general.castbarPlayerPreviewEnabled = false
    cb.Previews.UpdatePlayerCastbarPreview()
    CheckSubscriptions(0)
end)

Case("focus-kick-supplied-state", function()
    local h = World()
    local cb, db = h.core.Castbars, h.env.MSUF_DB
    db.general.enableFocusKickIcon, db.general.focusKickShowCastbar = true, false
    cb.Backend.Set("focus", "MSUF", db.general)
    cb.Config.Invalidate()
    local frame = h.env.CreateFrame("Frame")
    cb.Frames.focus = frame
    -- UI already initialized is a supported real state. The supplied inactive
    -- cast does not need any icon geometry and must retain exact payload identity.
    h.core.PublicGlobals.__MSUF_FocusKickUIInit = true
    local queue = Required(cb.FocusDriver.FocusKickDriver_ForceUpdate, "QueueRefresh")
    local flush = Required(queue, "FlushQueuedRefresh")
    local state = { active = false }
    if arg[3] == "measure" then Budget("focus-queue-flush", function() queue(state, true); flush() end); return end
    local native, fault, hits = frame.SetAlpha, true, 0
    frame.SetAlpha = function(self, ...)
        hits = hits + 1
        if fault then error("injected focus suppression native alpha") end
        return native(self, ...)
    end
    queue(state, true)
    pcall(flush)
    assert(hits > 0, "actual ApplyState -> source suppression native alpha was not reached")
    assert(Required(flush, "pendingState") == state and Required(flush, "pendingStateSet") == true,
        "failed focus paint discarded exact supplied-state payload")
    local before = hits
    fault = false
    assert(pcall(flush))
    assert(hits > before and Required(flush, "pendingState") == nil,
        "unchanged supplied-state retry did not finish")
    local reentered = false
    frame.SetAlpha = function(self, ...)
        if not reentered then reentered = true; queue(state, true) end
        return native(self, ...)
    end
    queue(state, true)
    flush()
    assert(Required(flush, "pendingState") == state, "old focus paint consumed reentrant same-table request")
    flush()
    assert(Required(flush, "pendingState") == nil)
end)

-- A druid in the real class resource graph; form nil is the caster, 1 is Cat Form.
local SECRET = {}
-- The client's rule: what a protected frame is parented or anchored to is protected itself.
local function Protected(h, wanted)
    local function Reaches(frame, seen)
        if frame == wanted then return true end
        if type(frame) ~= "table" or seen[frame] then return false end
        seen[frame] = true
        if Reaches(rawget(frame, "parent"), seen) or Reaches(rawget(frame, "allPoints"), seen) then return true end
        for _, point in ipairs(rawget(frame, "points") or {}) do
            for _, value in pairs(point) do if type(value) == "table" and Reaches(value, seen) then return true end end
        end
        return false
    end
    for _, frame in ipairs(h.widgets.frames) do
        if rawget(frame, "protected") and Reaches(frame, {}) then return true end
    end
    return false
end
local function Druid(setup)
    local s = {}
    local h = World(false, function(h)
        local e = h.env
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.UnitClassBase = function() return "DRUID" end
        if e.C_SpecializationInfo then e.C_SpecializationInfo.GetSpecialization = function() return 2 end end
        e.GetShapeshiftFormID = function() return s.form end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() if s.form then return 3, "ENERGY" end return 0, "MANA" end
        e.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
        e.UnitPower = function(_, kind) return kind == 4 and 3 or 50 end
        e.GetComboPoints = function() return 3 end
        h.widgets.Methods.IsProtected = function(frame) return Protected(h, frame) end
        local isSecret = e.issecretvalue
        e.issecretvalue = function(value) return value == SECRET or isSecret(value) == true end
        e.UnitHealth, e.UnitHealthMax = function() return 70 end, function() return 100 end
    end)
    s.h, s.bars, s.player = h, h.env.MSUF_DB.bars, h.env.MSUF_DB.player
    if setup then setup(s) end
    function s.Settle() h:RunDeferred(); h.widgets.now = h.widgets.now + 1 end
    function s.Form(form)
        s.form = form
        h:Event("UPDATE_SHAPESHIFT_FORM"); h:Event("UNIT_DISPLAYPOWER", "player"); s.Settle()
    end
    function s.Apply() h.core.Require("MSUF_ClassPower_Apply", "test")({ full = true, cdm = true }); s.Settle() end
    function s.Bar()
        for _, frame in ipairs(h.widgets.frames) do
            if frame:GetName() == "MSUF_ClassPowerContainer" then return frame end
        end
    end
    function s.Place()
        local bar = assert(s.Bar(), "no class resource")
        assert(bar:GetNumPoints() == 1, "the class resource needs one point")
        local _, anchor, _, x, y = bar:GetPoint(1)
        return x, y, anchor, bar
    end
    function s.Login() h:Event("PLAYER_ENTERING_WORLD", true, false); s.Settle() end
    return s
end

Case("player-hp-pending-hide", function()
    local h = World()
    local php = assert(h.UF.PlayerHP)
    php.State.frame = h.env.CreateFrame("Frame")
    php.State.visible = true
    local frame = php.State.frame
    local native, fault, hits = frame.Hide, true, 0
    frame.Hide = function(self, ...)
        hits = hits + 1
        if fault then error("injected PlayerHP native Hide") end
        return native(self, ...)
    end
    h.widgets:SetCombat(true)
    php.Hide()
    h.widgets:SetCombat(false)
    local driver = Required(php.Hide, "pendingDriver")
    pcall(driver.scripts.OnEvent, driver, "PLAYER_REGEN_ENABLED")
    assert(hits > 0, "actual pending PlayerHP hide did not reach native Hide")
    assert(php.State.pending and php.State.pendingDisable and driver.events.PLAYER_REGEN_ENABLED,
        "failed PlayerHP hide discarded pending request or retry registration")
    local before = hits
    fault = false
    assert(pcall(driver.scripts.OnEvent, driver, "PLAYER_REGEN_ENABLED"))
    assert(hits > before and not php.State.pending and not driver.events.PLAYER_REGEN_ENABLED,
        "unchanged PlayerHP pending hide did not finish")
end)

Case("class-resource-moved-while-hidden", function()
    local function Moved(s) s.bars.classPowerOffsetX, s.bars.classPowerOffsetY = 100, 50; s.Apply() end
    local function At(s, x, y, why)
        local gotX, gotY = s.Place()
        assert(gotX == x and gotY == y, why .. ": " .. tostring(gotX) .. ", " .. tostring(gotY))
    end
    local s = Druid()
    s.Login(); s.Form(1); s.Form(nil)
    At(s, 0, -2, "starting place")
    Moved(s)
    local _, _, _, bar = s.Place()
    assert(not bar:IsShown(), "moving it must not show the hidden class resource")
    At(s, 100, 48, "the hidden class resource kept its old place")
    s.h:EnterCombat(); s.Form(1)
    assert(bar:IsShown(), "Cat Form in combat shows no class resource")
    At(s, 100, 48, "Cat Form in combat")
    -- Combat still freezes the place it found.
    s.bars.classPowerOffsetX = 300; s.Apply()
    At(s, 100, 48, "the place moved during combat")
    s.Form(nil); s.Apply()
    At(s, 100, 48, "the hidden place moved during combat")
    s.h:LeaveCombat(); s.Settle(); s.Apply()
    At(s, 300, 48, "the place after combat")
    -- Off builds and places nothing.
    s.bars.showClassPower, s.bars.classPowerOffsetX = false, 7
    local writes, native = 0, bar.SetPoint
    bar.SetPoint = function(...) writes = writes + 1; return native(...) end
    s.Apply()
    assert(writes == 0, "a switched off class resource was placed")
    bar.SetPoint = nil
    s.bars.showClassPower = true; s.Apply()
    At(s, 7, 48, "switched on again outside Cat Form")
    assert(#s.h.violations == 0, tostring(s.h.violations[1]))

    s = Druid(); s.Login(); Moved(s)
    assert(not s.Bar(), "a class resource that was never shown was built")
    s.h:EnterCombat(); s.Form(1); At(s, 100, 48, "first Cat Form in combat")
end)

Case("class-resource-hidden-repeat", function()
    local viewer
    local s = Druid(function(s)
        local e = s.h.env
        viewer = e.CreateFrame("Frame", "EssentialCooldownViewer", e.UIParent)
        viewer:SetSize(300, 40); viewer:SetPoint("CENTER", 0, -100); viewer:Show()
        e.EssentialCooldownViewer = viewer
    end)
    s.Login(); s.Form(1); s.Form(nil); s.Apply()
    local _, _, _, bar = s.Place()
    -- The client publishes frame names, this harness does not: the combat freeze finds the bar by its name.
    s.h.env.MSUF_ClassPowerContainer = bar
    local sizes, points = 0, 0
    for _, name in ipairs({ "SetSize", "ClearAllPoints", "SetPoint" }) do
        local native = bar[name]
        bar[name] = function(...)
            if name == "SetSize" then sizes = sizes + 1 else points = points + 1 end
            return native(...)
        end
    end
    local function Writes(wantSizes, wantPoints, why, action)
        sizes, points = 0, 0
        action()
        assert(sizes == wantSizes and points == wantPoints, why .. ": " .. sizes .. " size and " .. points .. " point writes")
    end
    local function Unchanged(why) Writes(0, 0, why, function() s.Apply(); s.Apply() end) end
    Unchanged("an unchanged hidden apply wrote the class resource")
    Writes(0, 0, "a form change wrote the unchanged place", function() s.Form(1); s.Form(nil) end)
    s.bars.classPowerOffsetX = 40
    Writes(0, 2, "a new offset", s.Apply)
    assert(s.Place() == 40, "the new offset is missing")
    s.bars.classPowerHeight = (tonumber(s.bars.classPowerHeight) or 4) + 3
    Writes(1, 0, "a new height", s.Apply)
    local player = s.h.UF.frames.player
    Writes(1, 0, "a wider player frame", function() player:SetWidth(player:GetWidth() + 30); s.Apply() end)
    assert(bar:GetWidth() == player:GetWidth(), "the class resource kept the old player width")
    -- Something else moved the bar, as the combat freeze does.
    bar:ClearAllPoints(); bar:SetPoint("CENTER", s.h.env.UIParent, "CENTER", 5, 5)
    s.Apply()
    assert(s.Place() == 40 and select(3, s.Place()) == player, "a bar moved elsewhere did not come back")
    bar:SetPoint("BOTTOM", s.h.env.UIParent, "BOTTOM", 0, 0)
    s.Apply(); s.Place()
    -- An unreadable place is written, not compared.
    local native = bar.GetPoint
    bar.GetPoint = function() return SECRET, SECRET, SECRET, SECRET, SECRET end
    Writes(0, 2, "a secret place", s.Apply)
    bar.GetPoint = native
    Writes(1, 0, "a secret size", function() s.h.core.Util.SetSizeOnce(bar, SECRET, 4) end)
    Writes(1, 0, "the readable size after it", s.Apply)

    s.bars.classPowerAnchorToCooldown = true; s.Apply()
    assert(select(3, s.Place()) == viewer, "the cooldown anchor is missing")
    Unchanged("an unchanged cooldown anchor wrote the class resource")
    s.h:EnterCombat()
    local x, y, frozen = s.Place()
    assert(frozen == s.h.env.UIParent, "combat kept the live cooldown anchor")
    Unchanged("combat wrote the frozen hidden place")
    s.Form(1); s.Form(nil)
    local x2, y2, still = s.Place()
    assert(x2 == x and y2 == y and still == frozen, "a form change in combat moved the frozen place")
    s.h:LeaveCombat(); s.Settle()
    assert(select(3, s.Place()) == viewer, "the hidden place stayed frozen after combat")
    viewer:Hide(); viewer:SetSize(0, 0); s.Apply()
    assert(select(3, s.Place()) ~= viewer, "a missing cooldown viewer stayed the anchor")
    Unchanged("an unchanged last cooldown place wrote the class resource")
    viewer:SetSize(300, 40); viewer:Show(); s.Apply()
    assert(select(3, s.Place()) == viewer, "the cooldown viewer did not come back as the anchor")
    assert(#s.h.violations == 0, tostring(s.h.violations[1]))
end)

-- Edit Mode keeps an empty class resource for its mover. The extra health bar stands on it only when Player Power does too.
for _, kept in ipairs({ false, true }) do
    Case("player-hp-edit-session" .. (kept and "-power" or ""), function()
        local s = Druid(function(s)
            s.bars.showClassPower, s.bars.playerHPBarEnabled = true, true
            s.bars.classPowerWidthMode, s.bars.classPowerWidth = "custom", 333
            s.player.powerBarDetached, s.player.detachedPowerBarAnchorToClassPower = kept, kept
        end)
        s.Login(); s.Form(1); s.Form(nil)
        local session = assert(s.h.core.EditModeController).State
        local bar = s.h.UF.PlayerHP.State.frame
        local function Check(onClass, why)
            local _, anchor = bar:GetPoint(1)
            local wanted = onClass and s.Bar() or s.h.UF.frames.player
            assert(anchor == wanted and math.abs(bar:GetWidth() - wanted:GetWidth()) < 1,
                why .. ": the extra health bar stands on the " .. (anchor == s.Bar() and "class resource" or "other place"))
        end
        Check(kept, "caster before Edit Mode")
        assert(session.Enter("player") ~= false, "Edit Mode did not open")
        s.Settle(); Check(kept, "Edit Mode opened")
        s.Form(1); Check(true, "Cat Form in Edit Mode")
        s.Form(nil); Check(kept, "caster in Edit Mode")
        local moves = 0
        for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize" }) do
            local native = bar[name]
            bar[name] = function(...) moves = moves + 1; return native(...) end
        end
        session.Exit(); s.Settle(); s.Settle()
        Check(kept, "Edit Mode closed")
        s.Apply(); Check(kept, "full refresh afterwards")
        assert(moves == 0, "closing Edit Mode laid out an unchanged extra health bar: " .. moves)
        s.Form(1); Check(true, "Cat Form afterwards")
        assert(#s.h.violations == 0, tostring(s.h.violations[1]))
    end)
end

Case("player-hp-combat-login", function()
    local s = Druid(function(s)
        s.bars.showClassPower, s.bars.playerHPBarEnabled = true, true
        s.form = 1
    end)
    local h, php = s.h, s.h.UF.PlayerHP
    h.env.UnitAffectingCombat = function() return h.env.InCombatLockdown() end
    h:EnterCombat()
    s.Login()
    local bar = assert(php.State.frame, "a reload in combat left the extra health bar out")
    assert(bar:IsShown() and php.State.visible and not php.State.pending, "the extra health bar waits for the end of combat")
    assert(not bar:IsProtected() and Protected(h, h.UF.frames.player), "only the player frame is protected")
    local _, anchor, container = nil, nil, assert(s.Bar(), "no class resource")
    _, anchor = bar:GetPoint(1)
    assert(anchor == container and bar:GetWidth() == container:GetWidth(), "the first layout misses the class resource")
    -- The class resource takes its settled width after the first layout.
    s.bars.classPowerWidthMode, s.bars.classPowerWidth = "custom", 333
    s.Apply()
    assert(bar:GetWidth() == container:GetWidth() and math.abs(bar:GetWidth() - 333) < 1,
        "the extra health bar kept the provisional width: " .. tostring(bar:GetWidth()))
    assert(#h.violations == 0, tostring(h.violations[1]))

    -- Something secure hangs on the bar: every write waits, whether or not the answer can be read.
    local native, writes = bar.IsProtected, 0
    for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "Show", "Hide", "SetFrameLevel" }) do
        local real = bar[name]
        bar[name] = function(...) writes = writes + 1; return real(...) end
    end
    for _, answer in ipairs({ true, SECRET }) do
        bar.IsProtected = function() return answer end
        s.bars.playerHPBarOffsetX = (s.bars.playerHPBarOffsetX or 0) + 20
        php.Refresh()
        assert(writes == 0 and php.State.pending, "a protected extra health bar was written in combat")
    end
    bar.IsProtected = native

    -- Switching it off in combat keeps waiting.
    s.bars.playerHPBarEnabled = false
    php.Refresh()
    assert(bar:IsShown() and writes == 0 and php.State.pendingDisable, "the hide did not wait for the end of combat")
    h:LeaveCombat(); s.Settle()
    assert(not bar:IsShown() and not php.State.pending, "the waiting hide did not finish")
    s.bars.playerHPBarEnabled = true
    php.Refresh()
    assert(bar:IsShown() and php.State.visible and not php.State.pending, "the extra health bar did not come back")
end)

Case("rounded-pending-apply", function()
    local h = World()
    local apply = Required(h.core.PublicGlobals.MSUF_ApplyRoundedUnitframes, "ApplyAll")
    local defer = Required(apply, "DeferApply")
    local original = Required(apply, "ApplyRoundedClassPower")
    local fault, hits = true, 0
    -- Fault at an existing real consumer entry; all queue/driver/ApplyAll logic
    -- stays shipped code, and the successful retry delegates to that consumer.
    local injected = function(...)
        hits = hits + 1
        if fault then error("injected rounded ClassPower consumer") end
        return original(...)
    end
    Set(apply, "ApplyRoundedClassPower", injected)
    defer()
    pcall(apply)
    assert(hits > 0, "actual rounded ApplyAll did not reach ClassPower consumer")
    assert(h.core.__msufRoundedPending, "failed rounded ApplyAll acknowledged pending work")
    local before = hits
    fault = false
    assert(pcall(apply))
    assert(hits > before and not h.core.__msufRoundedPending, "unchanged rounded retry did not finish")
end)


Case("native-owner-pending", function()
    local h = World()
    local cb = h.core.Castbars
    local frame = h.env.CreateFrame("Frame")
    h.env.PlayerCastingBarFrame = frame
    frame.unit = "player"
    frame.SetUnit = function() end
    cb.Backend.Set("player", "MSUF", h.env.MSUF_DB.general)
    cb.Config.Invalidate()
    local native, fault, hits = frame.UnregisterAllEvents, false, 0
    frame.UnregisterAllEvents = function(self, ...)
        hits = hits + 1
        if fault then error("injected native castbar suppression") end
        return native(self, ...)
    end
    h.widgets:SetCombat(true)
    cb.NativeOwner:Apply()
    h.widgets:SetCombat(false)
    fault = true
    pcall(cb.NativeOwner.Apply, cb.NativeOwner)
    assert(hits > 0 and Required(cb.NativeOwner.Apply, "nativeOwnershipPending"), "failed native ownership consumed pending work")
    fault = false
    cb.NativeOwner:Apply()
    assert(not Required(cb.NativeOwner.Apply, "nativeOwnershipPending"), "successful native ownership stayed pending")
    cb.Backend.Set("player", "BLIZZARD", h.env.MSUF_DB.general)
    cb.Config.Invalidate()
    local register, calls = frame.RegisterUnitEvent, 0
    frame.RegisterUnitEvent = function() calls = calls + 1; error("injected native castbar registration") end
    pcall(cb.NativeOwner.Apply, cb.NativeOwner)
    frame.RegisterUnitEvent = function(self, ...) calls = calls + 1; return register(self, ...) end
    local before = calls
    cb.NativeOwner:Apply()
    assert(calls > before, "failed native registration committed release before retry")
    frame:Show()
    local hide = frame.Hide
    frame.Hide = function() error("injected native conceal after detachment") end
    cb.Backend.Set("player", "MSUF", h.env.MSUF_DB.general)
    cb.Config.Invalidate()
    pcall(cb.NativeOwner.Apply, cb.NativeOwner)
    frame.Hide = hide
    cb.Backend.Set("player", "BLIZZARD", h.env.MSUF_DB.general)
    cb.Config.Invalidate()
    before = calls
    cb.NativeOwner:Apply()
    assert(calls > before, "partly suppressed native frame lost its detached events on backend switch")
end)
assert(#failed == 0, table.concat(failed, "\n"))
print("PASS N1-review-drains " .. passed .. " real-path cases")
