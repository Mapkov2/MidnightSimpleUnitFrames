-- castbar_hotpath_budget_smoke.lua <repoRoot> [print]
--
-- Deterministic cost budgets for the castbar hot paths, never wall-clock time:
--   * Lua VM instructions per operation (count hook, every instruction);
--   * bytes allocated per operation, with the collector stopped.
-- The real stack runs in tools/tests/castbar_world.lua (Mists TOC order, Lua
-- fill: no Classic client has duration objects). Covered:
--   * the castbar manager tick for one target cast and one focus channel
--     (per rendered frame);
--   * target, boss and arena driver events: START, DELAYED, the active-cast
--     UNIT_HEALTH death signal and the pool's UNIT_FLAGS hook;
--   * the pool lifecycle: a boss encounter engage pass (five bars plus the
--     prewarm) and an arena opponent update.
-- Budgets were frozen on 2026-10-01 from the measured cost before the Boss and
-- Arena castbars were merged into one module, plus 2 % (AGENTS_QUALITY.md §1.2).
-- A restructure may only stay inside them. "print" reports the measured values.
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root argument missing"):gsub("\\", "/"):gsub("/$", "")
local printOnly = arg[2] == "print"
local World = assert(loadfile(root .. "/tools/tests/castbar_world.lua"))()

-- instructions, bytes per operation (8 bytes: below any per-operation table)
local BUDGETS = {
    ["manager tick: target cast"] = { 181, 8 },
    -- Added 2026-10-02 from the cost measured before the channel hard-stop
    -- check learned to test a secret name (304 instructions), plus 2 %.
    ["manager tick: focus channel"] = { 310, 8 },
    -- 2026-11-17: bounded optional fade/recipient dispatch; <=2% above
    -- measured preimage costs (2167 START, 2025 DELAYED). Idle/heap caps unchanged.
    ["target START"] = { 2210, 8 },
    ["target DELAYED"] = { math.ceil(2025 * 1.02), 8 },
    ["boss1 START"] = { 2279, 8 },
    ["boss1 UNIT_HEALTH"] = { 109, 8 },
    ["boss1 UNIT_FLAGS"] = { 202, 8 },
    ["arena1 START"] = { 2302, 8 },
    ["arena1 UNIT_HEALTH"] = { 109, 8 },
    ["arena1 UNIT_FLAGS"] = { 202, 8 },
    ["boss encounter engage pass"] = { 6120, 8 },
    ["arena opponent update"] = { 2075, 8 },
}

-- Instructions are averaged over 240 operations (a multiple of the manager's
-- heavy-tick cadence). Bytes are averaged over 2,000 more with the collector
-- stopped, after a warm-up: a one-off table or string-table resize amortizes
-- away, a per-operation allocation does not. Every path here is allocation-free,
-- so the byte budgets sit just above zero.
local WARMUP, INSTRUCTION_REPS, ALLOCATION_REPS = 60, 240, 2000
local measured = {}

local function Measure(label, setup, operation)
    assert(BUDGETS[label], "no budget for " .. label)
    if setup then setup() end
    for _ = 1, WARMUP do operation() end
    local ticks = 0
    debug.sethook(function() ticks = ticks + 1 end, "", 1)
    for _ = 1, INSTRUCTION_REPS do operation() end
    debug.sethook()
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, ALLOCATION_REPS do operation() end
    local bytes = (collectgarbage("count") - before) * 1024
    collectgarbage("restart")
    measured[#measured + 1] = {
        label = label, instructions = ticks / INSTRUCTION_REPS, bytes = bytes / ALLOCATION_REPS,
    }
end

-- The budgets pin the castbar code's own cost: the colour palette
-- (Runtime/MSUF_Colors.lua) is not under test, so a colour key resolves to
-- nothing and the cast colour defaults answer, as in the world these budgets
-- were frozen on (the palette lookup is a real-client cost on top).
local world = World.New(root, "timer", { pools = true, setup = function()
    _G.MSUF_DB.general.castbarHideLongCasts = false
    _G.MSUF_GetColorRGBFromKey = function() return nil end
    _G.MSUF_GetColorFromKey = function() return nil end
end })

-- Exercise native registrations and delivery without depending on bus internals.
local frames, registrationErrors, invalidRegistrations = {}, 0, 0
local rejectOverflow = false
local nativeCreateFrame = CreateFrame
function CreateFrame()
    local frame = { events = {}, scripts = {} }
    frames[#frames + 1] = frame
    function frame:Hide() end
    function frame:SetScript(script, fn) self.scripts[script] = fn end
    function frame:IsEventRegistered(event) return self.events[event] ~= nil end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:RegisterEvent(event)
        invalidRegistrations = invalidRegistrations + 1
        self.events[event] = true
    end
    function frame:RegisterUnitEvent(event, ...)
        local count = select("#", ...)
        if count < 1 or count > 4 then
            invalidRegistrations = invalidRegistrations + 1
            return false
        end
        if rejectOverflow then
            for _, other in ipairs(frames) do
                if other ~= self and other:IsEventRegistered(event) then return false end
            end
        end
        local units = {}
        for i = 1, count do units[select(i, ...)] = true end
        self.events[event] = units
    end
    return frame
end

local event = "UNIT_EVENTBUS_LIMIT_TEST"
local testNS = { ExportPublic = function() end, ReportError = function()
    registrationErrors = registrationErrors + 1
end }
local bus = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_EventBus.lua"))(
    "MidnightSimpleUnitFrames", testNS)
local firstHits, secondHits = 0, 0
local function First() firstHits = firstHits + 1 end
local function Second() secondHits = secondHits + 1 end

local function CheckRegistrations(expectedUnits, expectedFrames)
    local seen, count, active = {}, 0, 0
    for _, frame in ipairs(frames) do
        local units = frame.events[event]
        if units then
            assert(type(units) == "table", "unit event registered broadly")
            active = active + 1
            local perFrame = 0
            for unit in pairs(units) do
                assert(not seen[unit], "unit registered on multiple frames")
                seen[unit], count, perFrame = true, count + 1, perFrame + 1
            end
            assert(perFrame <= 4, "native unit limit exceeded")
        end
    end
    assert(count == expectedUnits and active == expectedFrames, "unexpected native registrations")
    assert(invalidRegistrations == 0, "invalid native registration attempted")
end

local function Fire(unit, expectedFirst, expectedSecond)
    firstHits, secondHits = 0, 0
    for _, frame in ipairs(frames) do
        local units = frame.events[event]
        if units and units[unit] then frame.scripts.OnEvent(frame, event, unit) end
    end
    assert(firstHits == expectedFirst and secondHits == expectedSecond, "incorrect native delivery: " .. unit)
end

local function CheckFour()
    for _, unit in ipairs({ "player", "target", "focus", "boss1" }) do Fire(unit, 1, 0) end
    Fire("boss2", 0, 0)
    Fire("arena1", 0, 0)
end

assert(bus:Register(event, "first", First, { "player", "target", "focus", "boss1" }))
CheckRegistrations(4, 1)
local firstFrame
for _, frame in ipairs(frames) do
    if frame:IsEventRegistered(event) then firstFrame = frame end
end
CheckFour()
assert(bus:Register(event, "second", Second, { "boss1", "boss2" }))
CheckRegistrations(5, 2)
for _, unit in ipairs({ "player", "target", "focus" }) do Fire(unit, 1, 0) end
Fire("boss1", 1, 1)
Fire("boss2", 0, 1)
Fire("arena1", 0, 0)
local overflowFrame
for _, frame in ipairs(frames) do
    if frame ~= firstFrame and frame:IsEventRegistered(event) then overflowFrame = frame end
end
assert(overflowFrame, "overflow frame missing")
bus:Unregister(event, "second")
CheckRegistrations(4, 1)
assert(not overflowFrame:IsEventRegistered(event), "overflow remained registered")
CheckFour()
local frameCount = #frames
assert(bus:Register(event, "second", Second, { "boss1", "boss2" }))
CheckRegistrations(5, 2)
assert(#frames == frameCount and overflowFrame:IsEventRegistered(event), "overflow driver was not reused")
Fire("boss1", 1, 1)
Fire("boss2", 0, 1)
Fire("arena1", 0, 0)
bus:Unregister(event, "second")
bus:Unregister(event, "first")
CheckRegistrations(0, 0)
Fire("boss1", 0, 0)

assert(bus:Register(event, "first", First, { "player", "target", "focus", "boss1" }))
rejectOverflow = true
assert(bus:Register(event, "second", Second, "boss2"))
rejectOverflow = false
assert(registrationErrors == 1, "native refusal was not reported")
CheckRegistrations(4, 1)
bus:Unregister(event, "second")
CheckRegistrations(4, 1)
CheckFour()
bus:Unregister(event, "first")
CheckRegistrations(0, 0)
CreateFrame = nativeCreateFrame

-- The pool lifecycle handler is measured through its private frame (the path
-- the pools take when the EventBus declines a subscription).
world.busRefuses = true
world.exists.boss2, world.exists.boss3, world.exists.boss4, world.exists.boss5 = true, true, true, true
_G.MSUF.Castbars.Pools.ApplyBossCastbarsEnabled()
_G.MSUF.Castbars.Pools.ApplyArenaCastbarsEnabled()

local function LifecycleFrame(event)
    for index = 1, #world.frames do
        local frame = world.frames[index]
        if frame.events[event] and frame.scripts.OnEvent and not frame.unit then return frame end
    end
    error("no lifecycle frame listens to " .. event)
end

local scheduler = world.ns.Scheduler
local function FlushNextFrame()
    local onUpdate = scheduler.frame.scripts.OnUpdate
    if onUpdate then onUpdate(scheduler.frame, World.STEP) end
end

-- Manager tick: one target Lua-fill cast, one rendered frame per operation.
local target = world:Driver("target")
local manager = assert(_G.MSUF.Castbars.Manager.CastbarManager, "castbar manager missing")
Measure("manager tick: target cast", function()
    world:StartCast("target", "Fireball", 600, 7)
    world:Fire(target, "UNIT_SPELLCAST_START")
end, function()
    world.clock = world.clock + World.STEP
    manager.scripts.OnUpdate(manager, World.STEP)
end)

-- Manager tick: one focus channel. The 0.15 s channel hard-stop check reads
-- UnitChannelInfo and tests the (possibly secret) name; 240 ticks at 1/120 s
-- span 13 checks.
local focus = world:Driver("focus")
Measure("manager tick: focus channel", function()
    world:StartChannel("focus", "Mind Flay", 600, 8)
    world:Fire(focus, "UNIT_SPELLCAST_CHANNEL_START")
end, function()
    world.clock = world.clock + World.STEP
    manager.scripts.OnUpdate(manager, World.STEP)
end)
assert(focus.MSUF_castActive == true and focus.MSUF_isChanneled == true, "focus channel is not active")
world.channeling.focus = nil
world:Fire(focus, "UNIT_SPELLCAST_CHANNEL_STOP")
world:Advance(2)

Measure("target START", nil, function() world:Fire(target, "UNIT_SPELLCAST_START") end)
Measure("target DELAYED", nil, function() world:Fire(target, "UNIT_SPELLCAST_DELAYED") end)

for _, unit in ipairs({ "boss1", "arena1" }) do
    local pool = world.ns.Castbars.Pools.live[unit == "boss1" and "boss" or "arena"]
    local bar = world:PoolCastbar(pool and pool[1])
    Measure(unit .. " START", function()
        world:StartCast(unit, "Shadow Bolt", 600, 9)
    end, function() world:Fire(bar, "UNIT_SPELLCAST_START") end)
    assert(bar.MSUF_castActive == true and bar.events.UNIT_HEALTH == true, unit .. ": the cast is not active")
    Measure(unit .. " UNIT_HEALTH", nil, function() world:Fire(bar, "UNIT_HEALTH") end)
    Measure(unit .. " UNIT_FLAGS", nil, function() world:Fire(bar, "UNIT_FLAGS") end)
    assert(bar.MSUF_castActive == true, unit .. ": a living unit's flags stopped the cast")
end

-- Boss encounter engage: the lifecycle event queues one pool pass and the
-- prewarm; the next rendered frame runs the pass.
local bossLifecycle = LifecycleFrame("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
Measure("boss encounter engage pass", nil, function()
    bossLifecycle.scripts.OnEvent(bossLifecycle, "INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    FlushNextFrame()
    FlushNextFrame()
end)

local arenaLifecycle = LifecycleFrame("ARENA_OPPONENT_UPDATE")
Measure("arena opponent update", nil, function()
    arenaLifecycle.scripts.OnEvent(arenaLifecycle, "ARENA_OPPONENT_UPDATE", "arena1", "seen")
end)

local failures = {}
for _, entry in ipairs(measured) do
    local budget = BUDGETS[entry.label]
    local line = string.format("%-28s %8.1f instructions %8.1f bytes  (budget %d / %d)",
        entry.label, entry.instructions, entry.bytes, budget[1], budget[2])
    if printOnly then
        print(line)
    elseif entry.instructions > budget[1] or entry.bytes > budget[2] then
        failures[#failures + 1] = line
    end
end
if printOnly then return end
if #failures > 0 then
    error("castbar hot path over budget:\n  " .. table.concat(failures, "\n  "), 0)
end
print(string.format("castbar_hotpath_budget_smoke: ok (%d operations within budget)", #measured))
