-- uf_dispatch_budget_smoke.lua <repoRoot> <flavor>
--
-- Hot-path budget of the unit-frame engine's event dispatch (quality program
-- net N2, "engine dispatch: health, power, text"). Ten secure raid children
-- built by the real core load graph on the SecureGroupHeader emulator of
-- tools/tests/group_header_world.lua receive 100 rounds of each unit event
-- through their own OnEvent script, the compiled routes of MSUF_UF_Core.lua.
-- Two deterministic measures, never wall-clock time: Lua VM instructions
-- (count hook, thousands) and kilobytes allocated with the collector stopped.
--
-- Budgets (2026-10-02, 32-bit PUC Lua 5.1, 1000 dispatches each): the base
-- 4e83620c and the current tree measure the same, UNIT_HEALTH 95k / 0.12 KB,
-- UNIT_MAXHEALTH 1391k / 2.35 KB, UNIT_POWER_UPDATE 120k / 0.05 KB,
-- UNIT_NAME_UPDATE 927k / 0.05 KB, UNIT_FLAGS 1216k / 2.63 KB, on Mainline and
-- Vanilla. Each instruction limit sits 2% above. KB limits are for 32-bit
-- Lua; on any interpreter the value events (health, power) must stay
-- allocation-free (one table per dispatch would cost 16 KB or more).
--
-- 2026-10-14: restored group NameText route measures 920k -> 1211k on both
-- clients, with allocation unchanged at 0.05 KB. The 1236k cap adds 290k,
-- below production 6.501's 301k allowance; other event limits stay fixed.
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg and arg[2], "flavor required")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")

-- [event] = { k instructions, KB (32-bit) }
local BUDGETS = {
    UNIT_HEALTH = { 97, 1 },
    UNIT_MAXHEALTH = { 1419, 3 },
    UNIT_POWER_UPDATE = { 123, 1 },
    UNIT_NAME_UPDATE = { 1236, 1 },
    UNIT_FLAGS = { 1241, 3 },
}
local EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_NAME_UPDATE", "UNIT_FLAGS" }
local VALUE_EVENTS = { UNIT_HEALTH = true, UNIT_POWER_UPDATE = true }
local MEASURE_ONLY = os.getenv("MSUF_BUDGET_MEASURE") == "1"

local function Check(condition, message)
    if not condition then error(flavor .. ": " .. message, 2) end
end

-- Plain, varying unit values: every dispatch reads a new health value. Every
-- member is a healer, so the raid frames carry their mana bar and its routes.
local tick = 0
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    local env = harness.env
    env.MAX_BOSS_FRAMES = 5
    env.UnitHealth = function() tick = tick + 1; return 50000 + (tick % 7) * 1000 end
    env.UnitHealthMax = function() return 100000 end
    env.UnitHealthPercent = function() return 0.5 + (tick % 7) / 100 end
    env.UnitPower = function() return 30 + tick % 5 end
    env.UnitPowerMax = function() return 100 end
    env.UnitPowerPercent = function() return 0.3 end
    env.UnitPowerType = function() return 0, "MANA" end
    env.UnitGroupRolesAssigned = function() return "HEALER" end
    env.UnitIsDeadOrGhost = function() return false end
    env.UnitIsDead = function() return false end
    env.UnitIsGhost = function() return false end
    env.UnitGetTotalAbsorbs = function() return 0 end
    env.UnitGetIncomingHeals = function() return 0 end
    env.UnitGetTotalHealAbsorbs = function() return 0 end
end })
local GF = h.GF

local raid = GF.GetConf("raid")
raid.enabled = true
GF.RefreshHeaderLayout()
h:SetRaid(10)
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local frames = {}
for index = 1, 10 do
    local frame = GF.FrameForUnit("raid" .. index)
    Check(frame and frame._msufCoreVisible == true and frame._msufCoreSpecEnabled == true
        and type(frame.scripts.OnEvent) == "function", "raid" .. index .. " is not a live group frame")
    Check(frame.UNIT_HEALTH ~= nil and frame.UNIT_POWER_UPDATE ~= nil, "raid" .. index .. " compiled no value routes")
    frames[index] = frame
end

local function Dispatch(event)
    for index = 1, #frames do
        local frame = frames[index]
        frame.scripts.OnEvent(frame, event, "raid" .. index)
    end
end

local results = {}
local function Measure(event)
    -- Warm route caches and coalescers, then drain what they queued.
    for _ = 1, 3 do Dispatch(event) end
    h:RunTimers()
    collectgarbage("collect")
    collectgarbage("stop")
    -- A full collect can shrink Lua 5.1's string table. Keep the smaller
    -- allocation of two identical batches without collecting between them;
    -- drain coalescers after each batch so both start with the same queues.
    local maxTicks, minKB = 0, math.huge
    for _ = 1, 2 do
        local ticks = 0
        local kb = collectgarbage("count")
        debug.sethook(function() ticks = ticks + 1 end, "", 1000)
        for _ = 1, 100 do Dispatch(event) end
        debug.sethook()
        kb = collectgarbage("count") - kb
        maxTicks, minKB = math.max(maxTicks, ticks), math.min(minKB, kb)
        h:RunTimers()
    end
    collectgarbage("restart")
    results[#results + 1] = { event = event, k = maxTicks, kb = minKB }
end
for _, event in ipairs(EVENTS) do Measure(event) end

collectgarbage("collect")
collectgarbage("stop")
local tableBefore = collectgarbage("count")
local tableProbe = {}
local emptyTableBytes = (collectgarbage("count") - tableBefore) * 1024
collectgarbage("restart")
assert(emptyTableBytes == 32 or emptyTableBytes == 64,
    "unmeasured Lua table layout: " .. tostring(emptyTableBytes) .. " bytes")
local wideTables = emptyTableBytes == 64

local summary = {}
for _, result in ipairs(results) do
    local budget = BUDGETS[result.event]
    if not MEASURE_ONLY then
        Check(result.k <= budget[1], string.format("%s: %d k instructions per 1000 dispatches, budget %d k",
            result.event, result.k, budget[1]))
        if not wideTables then
            Check(result.kb <= budget[2], string.format("%s: %.2f KB per 1000 dispatches, budget %d KB",
                result.event, result.kb, budget[2]))
        end
        if VALUE_EVENTS[result.event] then
            Check(result.kb < 1, string.format("%s allocates on the value path: %.2f KB per 1000 dispatches",
                result.event, result.kb))
        end
    end
    summary[#summary + 1] = string.format("%s %dk/%.2fKB", result.event, result.k, result.kb)
end
-- Dispatch staggered threat events through real unit routes, advancing only this element's timers.
if flavor == "TBC" or flavor == "Forever" then
    local World = dofile(root .. "/tools/tests/client_world.lua")
    local w = World.New(root, flavor)
    local env, core = w.env, w.core
    local now, active = 100, false
    local values, reads = { target = 25, focus = 45 }, {}
    if flavor == "Forever" then values.boss1 = 50 end
    env.MAX_BOSS_FRAMES = 5
    env.GetTime = function() return now end
    env.UnitExists = function(u) return u == "player" or values[u] ~= nil end
    env.UnitIsConnected = env.UnitExists
    env.UnitCanAttack = function(u, mob) return u == "player" and values[mob] ~= nil end
    env.UnitGUID = function(u) if env.UnitExists(u) then return "unit-" .. u end end
    env.UnitAffectingCombat = function(u) return active and env.UnitExists(u) end
    env.InCombatLockdown = function() return active end
    env.UnitDetailedThreatSituation = function(_, mob)
        if active and debug.getinfo(2, "S").source:match("MSUF_UF_ThreatText.lua$") then
            reads[mob] = (reads[mob] or 0) + 1
        end
        return false, 1, values[mob]
    end
    w:Boot()
    assert(not w:FirstFailure())
    for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
    (core.PublicGlobals.MSUF_InitProfiles or env.MSUF_InitProfiles)()
    core.UF.Factory.SpawnAll()
    active = true
    local event = "UNIT_THREAT_LIST_UPDATE"
    local function send(time, unit, value)
        now, values[unit] = time, value
        local f = assert(core.UF.GetFrame(unit))
        assert(f.events[event] and f._msufCoreVisible)
        f:GetScript("OnEvent")(f, event, unit)
    end
    local function fire(start, due, actual, expected)
        local queue = w.widgets.timers
        local index, count = nil, 0
        for i, t in ipairs(queue) do
            if debug.getinfo(t.callback, "S").source:match("MSUF_UF_ThreatText.lua$")
                    and not (t.timer and t.timer:IsCancelled()) then
                index, count = i, count + 1
            end
        end
        if not due then return assert(not index, "unexpected pending threat timer") end
        assert(count == (expected or 1), "wrong number of pending threat timers")
        local t = table.remove(queue, index)
        assert(math.abs(start + t.delay - due) < 1e-8, "wrong threat deadline")
        now = actual or due
        t.callback()
    end
    local function burst(base, other, shared, changed)
        reads = {}
        local first = base + 0.190
        send(base, "target", 26)
        if shared then send(base + 0.020, "target", 27) end
        send(first, other, 42)
        send(base + 0.195, other, changed and 52 or 42)
        if shared then
            fire(base + 0.020, base + 0.2)
            assert(reads.target == 2 and reads[other] == 1, "target timer repainted another unit early")
        end
        local scheduled = now
        send(base + 0.230, other, 62)
        fire(scheduled, first + 0.2)
        assert(reads[other] == 2 and core.UF.GetFrame(other).threatIndicatorText:GetText() == "62%")
        fire()
    end
    burst(100, "focus", false, false)
    burst(101, "focus", true, false)
    burst(102, "focus", true, true)
    if flavor == "Forever" then burst(103, "boss1", true, true) end

    -- The later deadline arrives first. A late callback must not repeat a leading read.
    reads = {}
    send(104, "target", 30)
    send(104.100, "focus", 40)
    send(104.120, "focus", 45)
    send(104.140, "target", 35)
    fire(104.140, 104 + 0.2)
    assert(reads.target == 2 and reads.focus == 1)
    send(104.310, "focus", 50)
    fire(104 + 0.2, 104.100 + 0.2, 104.320)
    assert(reads.focus == 2, "late timer repeated an immediate read")
    send(104.340, "focus", 55)
    local f = core.UF.GetFrame("focus")
    core.UF.elements.ThreatIndicator.Disable(f)
    fire()
    send(104.350, "focus", 60)
    assert(reads.focus == 3 and f.threatIndicatorText:GetText() == "60%", "reactivation stayed throttled")
    fire()

    local function hidden(base, hideAt, showAt)
        reads = {}
        local first = base + 0.190
        send(base, "target", 26)
        send(base + 0.020, "target", 27)
        send(first, "focus", 42)
        send(base + 0.195, "focus", 52)
        if hideAt > 0.2 then fire(base + 0.020, base + 0.2) end
        now = base + hideAt
        f:Hide()
        f:GetScript("OnHide")(f)
        assert(f._msufCoreVisible == false)
        if hideAt < 0.2 then
            fire(base + 0.020, base + 0.2)
            fire()
        elseif showAt > 0.390 then
            fire(base + 0.2, first + 0.2)
        end
        assert(reads.focus == 1, "hidden focus was read")
        now = base + showAt
        f:Show()
        f:GetScript("OnShow")(f)
        assert(f._msufCoreVisible and f.threatIndicatorText:GetText() == "52%", "focus did not reseed")
        fire()
        send(now + 0.005, "focus", 62)
        assert(f.threatIndicatorText:GetText() == "62%", "old window delayed the visible focus")
        fire()
    end
    hidden(105, 0.198, 0.395)
    hidden(106, 0.210, 0.395)
    hidden(107, 0.210, 0.215)

    -- After cannot cancel the original later callback. Reuse it even on an early wake.
    env.C_Timer.NewTimer, env.C_Timer.NewTicker = nil, nil
    local function reversed(base, early)
        reads = {}
        send(base, "target", 30)
        send(base + 0.100, "focus", 40)
        send(base + 0.120, "focus", 45)
        send(base + 0.140, "target", 35)
        local start = base + 0.140
        if early then
            fire(start, base + 0.2, base + 0.199, 2)
            assert(reads.target == 1 and reads.focus == 1, "early callback painted")
            start = now
        end
        fire(start, base + 0.2, nil, 2)
        assert(reads.target == 2 and reads.focus == 1, "missed earlier deadline")
        fire(base + 0.120, base + 0.100 + 0.2)
        assert(reads.focus == 2 and f.threatIndicatorText:GetText() == "45%")
        fire()
    end
    reversed(108, false)
    reversed(109, true)
end

print(string.format("uf_dispatch_budget_smoke: ok (%s, %s-bit%s: %s)", flavor, wideTables and "64" or "32",
    MEASURE_ONLY and ", measure only" or "", table.concat(summary, ", ")))
