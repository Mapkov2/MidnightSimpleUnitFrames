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

-- Unit filters use RegisterUnitEvent up to the native four-token limit. A
-- larger shared union must use RegisterEvent and keep each subscriber's filter.
local bus, driver = world.ns.EventBus, world.ns.EventBus.driver
local registrationErrors = 0
world.ns.ReportError = function() registrationErrors = registrationErrors + 1 end
local registrationModes = {}
local rejectEventRegistration = false
local registerEvent, registerUnitEvent, unregisterEvent = driver.RegisterEvent, driver.RegisterUnitEvent, driver.UnregisterEvent
function driver:RegisterEvent(event)
    if rejectEventRegistration then return false end
    registrationModes[event] = "event"
    return registerEvent(self, event)
end
function driver:RegisterUnitEvent(event, ...)
    if select("#", ...) > 4 then return false end
    registrationModes[event] = "unit"
    return registerUnitEvent(self, event, ...)
end
function driver:UnregisterEvent(event)
    registrationModes[event] = nil
    return unregisterEvent(self, event)
end

local unionEvent = "UNIT_EVENTBUS_LIMIT_TEST"
local firstHits, secondHits = 0, 0
assert(bus:Register(unionEvent, "castbar-budget-four-units", function() firstHits = firstHits + 1 end,
    { "player", "target", "focus", "boss1" }))
assert(registrationModes[unionEvent] == "unit", "four unit tokens did not use RegisterUnitEvent")
assert(bus:Register(unionEvent, "castbar-budget-fifth-unit", function() secondHits = secondHits + 1 end,
    { "boss1", "boss2" }))
assert(registrationModes[unionEvent] == "event", "five unit tokens did not fall back to RegisterEvent")

local onBusEvent = driver.scripts.OnEvent
onBusEvent(driver, unionEvent, "boss1")
assert(firstHits == 1 and secondHits == 1, "overlapping unit filters did not deliver once per subscriber")
onBusEvent(driver, unionEvent, "boss2")
assert(firstHits == 1 and secondHits == 2, "fallback delivered to the wrong unit subscribers")
onBusEvent(driver, unionEvent, "arena1")
assert(firstHits == 1 and secondHits == 2, "fallback delivered an unrequested unit")

bus:Unregister(unionEvent, "castbar-budget-fifth-unit")
assert(registrationModes[unionEvent] == "unit", "shrinking to four tokens did not restore RegisterUnitEvent")
onBusEvent(driver, unionEvent, "boss2")
assert(firstHits == 1 and secondHits == 2, "removed subscriber received a fallback event")
onBusEvent(driver, unionEvent, "boss1")
assert(firstHits == 2 and secondHits == 2, "remaining subscriber did not receive the native unit event")
bus:Unregister(unionEvent, "castbar-budget-four-units")
assert(not driver:IsEventRegistered(unionEvent), "empty unit event remained registered")

local refusedEvent = "UNIT_EVENTBUS_REFUSAL_TEST"
local retainedHits = 0
assert(bus:Register(refusedEvent, "castbar-budget-retained", function() retainedHits = retainedHits + 1 end,
    { "player", "target", "focus", "boss1" }))
rejectEventRegistration = true
assert(bus:Register(refusedEvent, "castbar-budget-refused", function() end, "boss2"))
rejectEventRegistration = false
assert(registrationErrors == 1, "native RegisterEvent refusal was not reported")
assert(bus.handlers[refusedEvent].index["castbar-budget-retained"]
    and bus.handlers[refusedEvent].index["castbar-budget-refused"], "native refusal dropped bus subscribers")
bus:Unregister(refusedEvent, "castbar-budget-refused")
assert(registrationModes[refusedEvent] == "unit", "retained unit subscribers were not restored after refusal")
onBusEvent(driver, refusedEvent, "boss1")
assert(retainedHits == 1, "existing subscriber did not survive native RegisterEvent refusal")
bus:Unregister(refusedEvent, "castbar-budget-retained")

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
