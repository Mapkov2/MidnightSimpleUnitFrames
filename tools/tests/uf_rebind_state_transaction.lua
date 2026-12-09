-- Real Core, group adapter, bridge, aura facade and topology on native method doubles.
-- Args: root, flavor (Mainline/Forever/Vanilla/TBC/Mists), case (aura/index/budget).
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, mode = arg[2] or "Mainline", arg[3] or "aura"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local function Upvalue(fn, wanted)
    for i = 1, 60 do
        local name, value = debug.getupvalue(fn, i)
        if name == wanted then return value end
        if name == nil then break end
    end
    error("missing upvalue " .. wanted)
end
local function New()
    local state = { reports = {}, syncs = 0 }
    local h = Harness.New(root, flavor, { beforeBoot = function(h)
        -- This contract owns Core only; the load-on-demand menu is irrelevant.
        local loadGraph = h.world.LoadGraph
        function h.world:LoadGraph(addon, ...)
            if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
        end
        -- Only the Blizzard native surface is doubled; every MSUF caller is real.
        h.env.C_AddOns.IsAddOnLoaded = function() return true end
        local M = h.widgets.Methods
        local function Noop() end
        for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
            "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "AddAuraSlot",
            "SetAuraSlotFilterString", "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment",
            "SetFlowLayoutAnchorPoint", "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize" }) do
            M[name] = Noop
        end
        function M:SetEnabled(enabled) self.nativeEnabled = enabled end
        function M:GetUnit() return self.nativeUnit end
        function M:SetUnit(unit)
            if state.nest and self._msufA3ParentFrame == state.outer then
                local nest = state.nest
                state.nest = nil
                nest()
            end
            self.nativeUnit = unit
        end
        h.env.UnitHealth = function() return 50000 end
        h.env.UnitHealthMax = function() return 100000 end
        h.env.UnitHealthPercent = function() return 0.5 end
    end })
    local GF, UF, A3 = h.GF, h.UF, h.core.MSUF_Auras3
    local conf = GF.GetConf("raid")
    conf.enabled = true
    conf.auras = { enabled = true }
    GF.InvalidateCompiledSpecs("raid")
    GF.RefreshHeaderLayout()
    h:SetRaid(5)
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    state.h, state.GF, state.UF, state.A3 = h, GF, UF, A3
    state.outer, state.victim = assert(GF.FrameForUnit("raid3")), assert(GF.FrameForUnit("raid4"))
    state.shell = state.victim._msufSecureShell or state.victim
    function state:Depths()
        return (flavor == "Mainline" or flavor == "Forever")
                and Upvalue(A3.BeginTopologyBatch, "directIdentityEventTopologyBatchDepth") or 0,
            Upvalue(GF.ResolveLifecycleFrame, "unitIndexRebindDepth")
    end
    if flavor == "Mainline" or flavor == "Forever" then
        assert(state.victim._msufActiveElements.Auras == true, "fixture skipped the real aura bridge")
        assert(state.victim.Auras.GroupSlots, "fixture has no native aura owner")
        local topology = A3.Runtime.IdentityTopology
        local sync = topology.SyncGroupAuraAssistFlagShards
        topology.SyncGroupAuraAssistFlagShards = function(...)
            state.syncs = state.syncs + 1
            return sync(...)
        end
    end
    h.env.geterrorhandler = function() return function(message)
        local aura, index = state:Depths()
        state.reports[#state.reports + 1] = { aura = aura, index = index, message = message }
    end end
    return state
end
local function Exact(state, unit)
    local frame, exact = state.GF.ResolveLifecycleFrame(unit)
    assert(frame == state.victim and exact == true, "targeted lifecycle route did not recover")
    assert(state.GF.unitFrames["raid4"] ~= state.victim, "old authoritative index survived")
    assert(state.victim._msufGFIndexedUnit == unit and state.shell:GetAttribute("unit") == unit,
        "secure, visual and adapter indices disagree")
end
local function TargetedEvent(state, unit)
    local full, global, seen = {}, {}, {}
    for _, frame in ipairs(state.GF.frameList) do
        local plan = assert(frame._msufGroupLifecyclePlan)
        if not seen[plan] then
            seen[plan] = true
            local fullPath, globalPath = plan.fullPath, plan.globalPath
            plan.fullPath = function(self, ...)
                full[self] = (full[self] or 0) + 1
                return fullPath(self, ...)
            end
            if globalPath then
                plan.globalPath = function(self, ...)
                    global[self] = (global[self] or 0) + 1
                    return globalPath(self, ...)
                end
            end
        end
    end
    local driver
    for _, frame in ipairs(state.h.widgets.frames) do
        local handler = frame.scripts and frame.scripts.OnEvent
        if frame.events.PARTY_MEMBER_ENABLE and handler
            and debug.getinfo(handler, "S").source:find("MSUF_UF_Core.lua", 1, true) then
            driver = frame
        end
    end
    assert(driver, "real lifecycle driver missing")
    driver.scripts.OnEvent(driver, "PARTY_MEMBER_ENABLE", unit)
    assert(full[state.victim] == 1, "target did not receive exactly one full lifecycle")
    for _, frame in ipairs(state.GF.frameList) do
        if frame ~= state.victim then
            assert(not full[frame], "targeted event became a full broadcast")
            if frame._msufGroupLifecyclePlan.globalPath then
                assert(global[frame] == 1, "targeted event lost an unrelated global lifecycle refresh")
            end
        end
    end
end
local function NoReports(s, route)
    assert(#s.reports == 0, route .. ": unexpected report: " .. tostring(s.reports[1] and s.reports[1].message))
end
-- The injected-raise cases (a native aura, topology sync, unregister or health fault, each with and without a
-- throwing reporter) need the client's secureexecuterange; they are on the full-release list (child-process
-- M3/M4 or a Kit.Turns cut). Each route here runs clean, then keeps the original follow-up asserts.
local cases = 0
if mode == "aura" then
    assert(flavor == "Mainline" or flavor == "Forever", "native aura topology is Mainline-family only")
    for _, route in ipairs({ "direct", "child", "nested-child", "header" }) do
        local s = New()
        local held = s.UF._msufApplyingSpec
        local function RebindChild() s.shell:SetAttribute("unit", "raid31") end
        if route == "direct" then
            s.UF.OnUnitChanged(s.victim, "raid4", "raid31")
        elseif route == "child" then
            RebindChild()
        elseif route == "nested-child" then
            s.nest = RebindChild
            local shell = s.outer._msufSecureShell or s.outer
            shell:SetAttribute("unit", "raid32")
        else
            s.nest = RebindChild
            -- A real ScanHeader -> ApplyButton -> ApplySpec -> Auras.Apply;
            -- its native sink triggers the nested real child/bridge rebind.
            local shell = s.outer._msufSecureShell or s.outer
            shell.attributes.unit = "raid32"
            s.GF.ScanHeader("raid", "raid")
        end
        local aura, index = s:Depths()
        assert(aura == 0 and index == 0 and s.UF._msufApplyingSpec == held, route .. ": rebind leaked state")
        local syncs = s.syncs
        s.shell:SetAttribute("unit", "raid31")
        aura, index = s:Depths()
        assert(aura == 0 and index == 0, "same-token rebind leaked depth")
        -- A same-token rebind needs no second topology pass.
        assert(s.syncs - syncs <= 1, route .. ": duplicate same-token topology sync")
        Exact(s, "raid31")
        local owners = 0
        for unit, containers in pairs(s.A3._directIdentityAuraContainers) do
            for container in pairs(containers) do
                if container._msufA3ParentFrame == s.victim then
                    owners = owners + 1
                    assert(unit == "raid31" and container.unit == unit and container.nativeUnit == unit,
                        "native owner kept a stale unit or topology bucket")
                end
            end
        end
        assert(owners >= 2, "rebind lost native owner registrations")
        syncs = s.syncs
        s.shell:SetAttribute("unit", "raid33")
        assert(s.syncs == syncs + 1, route .. ": later rebind did not sync exactly once")
        Exact(s, "raid33")
        NoReports(s, route)
        cases = cases + 1
    end
elseif mode == "index" then
    for _, route in ipairs({ "changed", "suspend", "nested", "unchanged-party" }) do
        local s = New()
        if route == "unchanged-party" then
            s.GF.AdoptHeaderChild(s.shell, { _msufGFKind = "party" })
            s.victim._msufGFCatchupFrameStamp = nil
        end
        local function Rebind()
            if route == "suspend" then s.shell:SetAttribute("unit", nil)
            elseif route == "unchanged-party" then s.shell:SetAttribute("unit", "raid4")
            else s.shell:SetAttribute("unit", "raid31") end
        end
        if route == "nested" then
            local hpBar = assert(s.outer.hpBar)
            local setValue = hpBar.SetValue
            hpBar.SetValue = function(self, ...)
                hpBar.SetValue = setValue
                Rebind()
                return setValue(self, ...)
            end
            local outerShell = s.outer._msufSecureShell or s.outer
            outerShell:SetAttribute("unit", "raid32")
        else Rebind() end
        local _, depth = s:Depths()
        assert(depth == 0, route .. ": child index lock leaked")
        s.shell:SetAttribute("unit", "raid31")
        NoReports(s, route)
        Exact(s, "raid31")
        TargetedEvent(s, "raid31")
        cases = cases + 1
    end
else
    assert(mode == "budget", "unknown mode")
    local s = New()
    local function Measure(label, run)
        run()
        local best
        for _ = 1, 2 do
            collectgarbage("collect")
            collectgarbage("stop")
            local instructions, kb = 0, collectgarbage("count")
            debug.sethook(function() instructions = instructions + 1 end, "", 1)
            for i = 1, 100 do run(i) end
            debug.sethook()
            kb = collectgarbage("count") - kb
            collectgarbage("restart")
            if not best or kb < best.kb then best = { instructions = instructions, kb = kb } end
        end
        print(string.format("%s %s: %d instructions, %.3f KB / 100", flavor, label, best.instructions, best.kb))
    end
    Measure("other-attribute", function() s.shell:SetAttribute("unused", false) end)
    Measure("unchanged-raid", function() s.shell:SetAttribute("unit", s.victim.MSUFUnitKey) end)
    Measure("child-shift", function(i) s.shell:SetAttribute("unit", i and i % 2 == 0 and "raid31" or "raid33") end)
end
print(string.format("uf_rebind_state_transaction: ok (%s %s, %d cases)", flavor, mode, cases))
