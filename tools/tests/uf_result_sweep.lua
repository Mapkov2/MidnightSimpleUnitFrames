-- <root> <client> [baseline directory or -] [case filter or measure].
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local addonSource = "@" .. root .. "/MidnightSimpleUnitFrames/"
local flavor = assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local Menu = dofile(root .. "/tools/tests/menu_core_world.lua")
local modified = newproxy(false)
local calcBuilds = 0
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    Menu.ApplyCoreTocMetadata(h.world)
    Menu.InstallNativeUnitInputs(h.world)
    h.env.MAX_BOSS_FRAMES = 5
    if flavor == "Mainline" then
        h.env.GetBuildInfo = function() return "12.2.0", "71269", "Dec 3 2026", 120200 end
        local secret = h.env.issecretvalue
        h.env.issecretvalue = function(value) return value == modified or secret(value) end
        h.env.CreateUnitHealPredictionCalculator = function()
            calcBuilds = calcBuilds + 1
            return { GetTotalModifiedMaxHealthPercent = function(calc)
                assert(calc.unit == "raid4", "max HP calculator used a stale unit")
                return modified
            end }
        end
        h.env.UnitGetDetailedHealPrediction = function(unit, healer, calc)
            assert(healer == nil, "max HP calculation depends on a healer")
            calc.unit = unit
        end
    end
    h.env.AbbreviateNumbers, h.env.AbbreviateLargeNumbers, h.env.BreakUpLargeNumbers = tostring, tostring, tostring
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
local UF, GF, Factory = h.UF, h.GF, h.UF.Factory
assert(Factory.SpawnAll())
GF.GetConf("raid").enabled = true
GF.InvalidateCompiledSpecs("raid")
GF.RefreshHeaderLayout()
h:SetRaid(5)
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local frame = assert(GF.FrameForUnit("raid4"))
local passed, reports = 0, 0
h.env.geterrorhandler = function() return function(why) reports = reports + 1; if arg[5] == "trace" then print(why) end end end
-- A raise fails the test. The injected-raise cases (a raising element Apply, anchor consumer, proxy Show, header
-- Show or class power consumer) need the client's secureexecuterange; they are on the full-release list
-- (child-process M3/M4 or a Kit.Turns cut). The cases below run clean and keep their success asserts.
local function Case(name, fn)
    if arg[4] and arg[4] ~= "measure" and not name:find(arg[4], 1, true) then return end
    fn()
    passed = passed + 1
end
-- Counts an element's Apply on one owner and keeps the element enabled there.
local function Spy(element, owner)
    local original, enabled = element.Apply, element.IsEnabled
    local state = { calls = 0 }
    element.IsEnabled = function(f, ...) if f == owner then return true end; if enabled then return enabled(f, ...) end return true end
    element.Apply = function(f, ...)
        if f == owner then state.calls = state.calls + 1 end
        return original(f, ...)
    end
    function state:Restore() element.Apply, element.IsEnabled = original, enabled end
    return state
end
local function Up(fn, wanted)
    for i = 1, 60 do
        local name, value = debug.getupvalue(fn, i)
        if name == wanted then return value end
        if not name then break end
    end
    error("missing upvalue " .. wanted)
end
local function Budget(label, fn)
    for _ = 1, 20 do fn() end
    local vm, calls = 0, 0
    debug.sethook(function(event)
        if debug.getinfo(2, "S").source:find(addonSource, 1, true) == 1 then
            if event == "count" then vm = vm + 1 else calls = calls + 1 end
        end
    end, "c", 1)
    fn()
    debug.sethook()
    local minimum = math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        for _ = 1, 20 do fn() end
        collectgarbage("stop")
        local kb = collectgarbage("count")
        for _ = 1, 100 do fn() end
        minimum = math.min(minimum, collectgarbage("count") - kb)
        collectgarbage("restart")
    end
    print(string.format("%s %s: %d VM, %d calls, %.3f KB/100", flavor, label, vm, calls, minimum))
end
if arg[4] == "measure" then
    Budget("roster", function() h:Event("GROUP_ROSTER_UPDATE"); h:RunTimers() end)
    Budget("role-overlay-unchanged", function() GF.RefreshFrameRoleOverlay(frame) end)
    Budget("roles", function() h:Event("PLAYER_ROLES_ASSIGNED"); h:RunTimers() end)
    return
end
for _, name in ipairs({ "Prediction", "TempMaxHealth" }) do
    Case("group-" .. name, function()
        local spy = Spy(assert(UF.elements[name]), frame)
        local refresh = name == "Prediction" and UF.RefreshPredictionBars or UF.RefreshTempMaxHealth
        local result = refresh("shared", "sweep")
        spy:Restore()
        assert(result == true and spy.calls > 0, "public group refresh failed or skipped the frame")
        assert(not frame._msufElementApplyFailed and not GF._pendingGroupRuntime, "refresh did not finish")
    end)
end
if flavor == "Mainline" then
    Case("PTR-temp-max-health", function()
        local value, writes = nil, 0
        local target = { MSUFUnitKey = "raid4", tempMaxHealthBar = {
            SetValue = function(_, newValue) writes = writes + 1; value = newValue end,
        } }
        local temp = UF.elements.TempMaxHealth
        temp.Update(target, "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "raid4", newproxy(false))
        assert(writes == 1 and value == modified, "PTR max-health event wrote the untagged value")
        temp.Update(target, "MSUF_FRAME_SHOWN", "raid4")
        assert(writes == 2 and value == modified and calcBuilds == 1, "PTR seed missed the reusable Quantity source")
        temp.ApplySample(target, .2)
        assert(value == .2 and calcBuilds == 1, "max-health preview stopped using its own sample")
    end)
end
Case("role-retry", function()
    local spy = Spy(UF.elements.Health, frame)
    local compile = GF.CompileSpec
    local function Changed(...)
        local spec = compile(...)
        spec.power.enabled = false
        return spec
    end
    -- The real compiler still runs; alter the role policy at its provider seam.
    local enabled = frame.MSUFSpec.power.enabled
    GF.CompileSpec = Changed
    frame.MSUFSpec.power.enabled = true
    assert(GF.ApplyStructureSpec(frame, frame.MSUFSpec, "sweep role seed"))
    local before = spy.calls
    local changed = GF.RefreshFrameRoleOverlay(frame)
    GF.CompileSpec = compile
    spy:Restore()
    frame.MSUFSpec.power.enabled = enabled
    assert(changed == true and spy.calls > before, "changed role overlay skipped its apply")
end)
for _, mode in ipairs({ "scheduled", "combat" }) do
    Case("anchors-" .. mode, function()
        local pendingName = mode == "combat" and "externalAnchorRefreshAfterCombat" or "externalAnchorRefreshPending"
        local callback
        if mode == "combat" then
            h:EnterCombat()
            Factory.RefreshExternalAnchor("EssentialCooldownViewer")
            Factory.RefreshExternalAnchor("UtilityCooldownViewer")
            h.widgets:SetCombat(false)
            callback = Up(Factory.deferredDriver.scripts.OnEvent, "FlushExternalAnchorRefreshAfterCombat")
        else
            Factory.ScheduleExternalAnchorRefresh("EssentialCooldownViewer")
            Factory.ScheduleExternalAnchorRefresh("UtilityCooldownViewer")
            local schedule = Factory.ScheduleExternalAnchorRefresh
            callback = Up(schedule, "FlushScheduledExternalAnchorRefresh")
        end
        local pending = Up(callback, pendingName)
        assert(pending.EssentialCooldownViewer and pending.UtilityCooldownViewer, "anchor request was not queued")
        callback()
        assert(next(pending) == nil, "successful anchor drain retained names with no consumers")
        h:LeaveCombat()
    end)
end

Case("attach-result", function()
    local target = assert(UF.frames.target)
    local spy = Spy(UF.elements.Health, target)
    local result = h.core.MSUFUnitFrames:AttachFrame(target, target.MSUFSpec, { Health = true })
    spy:Restore()
    assert(result == target and spy.calls > 0, "AttachFrame failed or skipped the element")
end)
Case("unit-scene", function()
    local scene = UF.UnitScene.New({ parent = h.env.UIParent, host = { active = true } }, "target")
    scene.shown, scene.level = true, 19
    local owner = scene:Frame()
    local spy = Spy(UF.elements.Health, owner)
    local applied = scene:Refresh()
    spy:Restore()
    assert(applied == true, "scene refresh failed")
end)
Case("unit-scene-power-strip", function()
    local player = UF.Config.GetUnitDB("player")
    local embed, enabled = player.embedPowerBarIntoHealth, player.tempMaxHealthEnabled
    local style = player.barStyle
    local owned = style and style.tempMaxHealthEnabled
    player.barStyle = style or {}
    player.barStyle.tempMaxHealthEnabled = true
    player.embedPowerBarIntoHealth, player.tempMaxHealthEnabled = false, true
    local scene = UF.UnitScene.New({ parent = h.env.UIParent, host = { active = true } }, "player", { power = .62 }, true)
    scene:SetLayerFilter({ health = false })
    assert(scene:Show())
    local owner = scene:Frame()
    local hp, power, loss = owner.hpBar, owner.targetPowerBar, assert(owner.tempMaxHealthBar)
    assert(not scene.spec.power.embed and scene.spec.tempMaxHealth.enabled and not scene.spec.tempMaxHealth.test,
        "power strip requires separate power and a configured loss sample")
    local function CheckStrip()
        assert(loss:GetValue() == .2, "power strip must paint the default loss sample")
        assert(not hp:IsShown() and power:IsShown(), "power strip must suppress only health")
        assert(not loss:IsShown(), "power strip leaked the maximum-health loss sample")
    end
    CheckStrip()
    assert(scene:Refresh())
    CheckStrip()
    scene:SetLayerFilter(nil)
    assert(hp:IsShown() and power:IsShown() and loss:IsShown() and loss:GetValue() == .2,
        "clearing the health filter must restore the loss sample")
    scene:SetLayerFilter({ health = false })
    assert(scene:SetSample({ reducedMax = 0 }))
    scene:SetLayerFilter(nil)
    assert(hp:IsShown() and not loss:IsShown(), "clearing the filter revived zero loss")
    scene:Hide()
    scene:SetLayerFilter({ health = false })
    scene:SetSample({ power = .62 })
    assert(scene:Show())
    CheckStrip()
    scene:SetLayerFilter(nil)
    assert(hp:IsShown() and power:IsShown() and loss:IsShown(), "reopened strip lost the restored sample")
    scene:Release()
    player.embedPowerBarIntoHealth, player.tempMaxHealthEnabled = embed, enabled
    if style then style.tempMaxHealthEnabled = owned end
    player.barStyle = style
end)
Case("preview-family", function()
    if not UF.frames.boss1 then return end
    local spy = Spy(UF.elements.Health, UF.frames.boss1)
    local first = UF.ApplyBossPreviewState(true, "sweep preview")
    spy:Restore()
    assert(first == true and spy.calls > 0, "preview refresh failed: " .. tostring(first) .. "/" .. spy.calls)
    UF.ApplyBossPreviewState(false, "sweep preview cleanup")
end)
Case("gradient-result", function()
    local spy = Spy(UF.elements.Health, frame)
    local refresh = h.core.Require("MSUF_UpdateAllBarGradients", "sweep test")
    local result = refresh("shared")
    spy:Restore()
    assert(result == true, "gradient refresh failed: " .. tostring(result) .. "/" .. spy.calls)
end)
Case("thaw-proxy", function()
    local thaw = Factory.ThawFrozenExternalAnchors
    local proxies = Up(thaw, "unitExternalAnchorProxies")
    local proxy = h.env.CreateFrame("Frame")
    local source = h.env.CreateFrame("Frame")
    source:SetSize(300, 40)
    source:SetPoint("CENTER", h.env.UIParent, "CENTER", 0, 0)
    proxy:SetSize(300, 40)
    proxy._msufUnitConsumerCount, proxy._msufExternalAnchorFrozen, proxy._msufExternalAnchorSource = 1, true, source
    proxies.sweep = proxy
    local frozenIndex
    for i = 1,60 do local name=debug.getupvalue(thaw,i); if name=="frozenUnitAnchorProxies" then frozenIndex=i; break end end
    assert(frozenIndex)
    debug.setupvalue(thaw, frozenIndex, true)
    local show, calls = proxy.Show, 0
    proxy.Show = function(self, ...) calls = calls + 1; return show(self, ...) end
    thaw()
    assert(calls > 0 and not proxy._msufExternalAnchorFrozen, "proxy thaw skipped the frozen proxy")
    proxies.sweep = nil
end)
Case("late-false", function()
    local schedule = h.core.Require("MSUF_ScheduleLateAnchorReanchor", "sweep test")
    local flush = Up(schedule, "QueueLateAnchorReanchor")
    flush = Up(flush, "FlushScheduledLateAnchorReanchor")
    local apply, calls = Factory.Apply, 0
    Factory.Apply = function() calls = calls + 1; return false end
    schedule()
    local state = assert(h.core.PublicGlobals.MSUF_LateAnchorReanchorState)
    local result = flush(state)
    Factory.Apply = apply
    assert(calls > 0 and result == false and state.failed, "late replay concealed failed consumer")
    h:Event("PLAYER_REGEN_ENABLED")
    h:RunTimers()
    assert(not state.failed, "failed late consumer set was not replayed at regen")
end)

Case("role-reverse-retry", function()
    local spec, compile = frame.MSUFSpec, GF.CompileSpec
    spec.power.enabled = true
    assert(GF.ApplyStructureSpec(frame, spec, "role A seed"))
    local spy, wanted = Spy(UF.elements.Health, frame), false
    GF.CompileSpec = function(...) local value = compile(...); value.power.enabled = wanted; return value end
    GF.RefreshFrameRoleOverlay(frame)
    local before = spy.calls
    wanted = true
    local result = GF.RefreshFrameRoleOverlay(frame)
    GF.CompileSpec = compile
    spy:Restore()
    assert(result == true and spy.calls > before, "return to role A skipped its apply after B")
end)

Case("prediction-skip-unit", function()
    local spy = Spy(UF.elements.Prediction, UF.frames.target)
    local result = UF.RefreshPredictionBars("shared", "group only", true)
    spy:Restore()
    assert(result == true and spy.calls == 0, "skipped unit work was classified as a failed apply")
end)

for _, domain in ipairs({ "group", "classpower" }) do
    Case("thaw-" .. domain, function()
        Factory.RefreshExternalAnchor("EssentialCooldownViewer")
        Factory.RefreshExternalAnchor("UtilityCooldownViewer")
        local thaw, index = Factory.ThawFrozenExternalAnchors
        local flag = domain == "group" and "frozenGroupAnchors" or "frozenClassPower"
        for i = 1,60 do local name=debug.getupvalue(thaw,i); if name == flag then index=i; break end end
        assert(index, "missing frozen domain")
        debug.setupvalue(thaw, index, true)
        local calls, restore = 0
        if domain == "group" then
            local header = assert(GF.headers.raid)
            local original = header.Show
            header.Show = function(self, ...)
                calls = calls + 1
                return original(self, ...)
            end
            restore = function() header.Show = original end
        else
            local original = h.core.Require("MSUF_ClassPower_Apply", "thaw test")
            h.core.ExportPublic("MSUF_ClassPower_Apply", function(...)
                calls = calls + 1
                return original(...)
            end)
            restore = function() h.core.ExportPublic("MSUF_ClassPower_Apply", original) end
        end
        thaw()
        restore()
        assert(calls > 0, "thaw skipped the frozen " .. domain .. " consumer")
    end)
end
print("PASS uf_result_sweep " .. flavor .. ": " .. passed .. " real-path cases, " .. reports .. " reports")
