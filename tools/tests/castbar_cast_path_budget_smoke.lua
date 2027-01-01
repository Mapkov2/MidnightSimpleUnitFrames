-- castbar_cast_path_budget_smoke.lua <repoRoot> [print]
--
-- Cost budgets for whole castbar cast paths on the real Mainline core
-- (tools/tests/castbar_secret_world.lua in budget mode: every object a native
-- returns and every secret is reused, so the bytes below are the addon's own).
-- Each operation is one complete cast as the client delivers it, and is
-- measured three ways:
--   * Lua VM instructions inside addon files (the harness's own excluded);
--   * bytes the addon allocates, with a full collection before every run and
--     the collector stopped during it. The collection turns the nil fields of
--     the castbar frames into dead keys, as the client's collector does
--     between casts, so re-inserting a cleared field shows up as the table
--     growth it causes in game;
--   * native calls that return a new object in the client (a cooldown info
--     table, a duration object, a colour object, a C_Timer handle), which the
--     raid trace showed are invisible to the other two.
-- Paths: a target cast with its spell target name and interrupt-ready box,
-- readable and secret; a boss cast with secret values (the failsafe ticker);
-- the GCD bar for a readable and a secret GCD; an interrupt cooldown event.
-- "print" reports the measured values.
--
-- Plain Lua 5.1, repo root (absolute) as arg 1.

local root = assert(arg and arg[1], "repository root argument missing"):gsub("\\", "/"):gsub("/$", "")
local printOnly = arg[2] == "print"
local SecretWorld = assert(loadfile(root .. "/tools/tests/castbar_secret_world.lua"))()

-- instructions, bytes, native object calls per operation. Frozen 2026-10-02
-- from the measured cost plus 2 % (bytes: plus 10 %, a table regrowth moves
-- with the hash layout; native calls exact). Before this smoke the paths cost
-- (instructions / bytes / natives): target readable 7460 / 204 / 7, target
-- secret 7429 / 183 / 7, boss secret 7540 / 163 / 7, GCD readable
-- 1082 / 0 / 3, GCD secret 1554 / 0 / 19 (a SpellCooldownInfo table per
-- 0.1 s poll), cooldown event 1530 / 0 / 2. The GCD paths trade about 130
-- VM instructions for the cooldown info table and the C_Timer handle.
local BUDGETS = {
    ["target cast, readable"] = { 7660, 224, 5 },
    ["target cast, secret"] = { 7596, 202, 6 },
    ["boss cast, secret"] = { 7709, 180, 6 },
    ["GCD instant, readable"] = { 1238, 8, 1 },
    ["GCD instant, secret"] = { 1207, 8, 2 },
    ["interrupt cooldown event"] = { 1561, 8, 2 },
}

-- Natives whose result is a new Lua object in the client.
local OBJECT_NATIVES = { "GetSpellCooldown", "GetSpellCooldownDuration", "UnitDuration", "GetClassColor",
    "EvaluateColorFromBoolean", "NewTimer", "NewTicker" }

local world = SecretWorld.New(root, { budget = true })
local env = world.env
local public = world.core.Public
public.EnsureDB(true)
local g = env.MSUF_DB.general
g.kickReadyShowTarget, g.kickReadyShowBoss, g.kickReadyStyle = true, true, "box"
g.castbarTargetShowTargetName, g.showBossCastTargetName = true, true
g.showGCDBar, g.showGCDBarTime, g.showGCDBarSpell = true, true, true
public.Castbars_OnSettingsChanged()
public.KickReady_RefreshAll()
world:Advance(0.5)
for index = #world.errors, 1, -1 do world.errors[index] = nil end

local target = assert(env.MSUF.Castbars.Frames.Get("target"), "target castbar missing")
local boss = assert(public.BossCastbars and public.BossCastbars[1], "boss castbar missing")
local gcdDriver = assert(world:Named("MSUF_GCDBarDriver"), "GCD driver missing")
local readyFrame = assert(world:Named("MSUF_InterruptReady_EventFrame"), "interrupt-ready event frame missing")

-- Reused casts and payloads: the harness allocates nothing per operation.
local casts = {}
local function Cast(unit, seconds, barID)
    local cast = casts[unit] or {}
    casts[unit] = cast
    local startMS = math.floor(world.clock * 1000)
    cast.name, cast.startMS, cast.endMS, cast.spellID, cast.castBarID = "Shadow Bolt", startMS, startMS + seconds * 1000,
        133, barID
    world.casting[unit] = cast
end

-- One cast with a pushback: START, DELAYED, the manager ticks to the end, STOP
-- and its confirmation.
local function CastCycle(frame, unit)
    Cast(unit, 0.6, 7)
    world:Fire(frame, "UNIT_SPELLCAST_START", unit, nil, nil, 7)
    world:Advance(0.2)
    world:Fire(frame, "UNIT_SPELLCAST_DELAYED", unit, nil, nil, 7)
    world:Advance(0.5)
    world.casting[unit] = nil
    world:Fire(frame, "UNIT_SPELLCAST_STOP", unit, nil, nil, 7)
    world:Advance(0.6)
end

local OPERATIONS = {
    { "target cast, readable", function() world.secretCasts = false end, function() CastCycle(target, "target") end },
    { "target cast, secret", function() world.secretCasts = true end, function() CastCycle(target, "target") end },
    { "boss cast, secret", function() world.secretCasts = true end, function() CastCycle(boss, "boss1") end },
    { "GCD instant, readable", function() world.secretCooldowns = false end, function()
        world.cooldowns[61304] = world.cooldowns[61304] or {}
        world.cooldowns[61304].startTime, world.cooldowns[61304].total = world.clock, 1.5
        world:Fire(gcdDriver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1449)
        world:Advance(1.7)
    end },
    { "GCD instant, secret", function() world.secretCooldowns = true end, function()
        world.cooldowns[61304].startTime, world.cooldowns[61304].total = world.clock, 1.5
        world:Fire(gcdDriver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1449)
        world:Advance(1.7)
    end },
    { "interrupt cooldown event", function()
        world.secretCooldowns, world.secretCasts = false, false
        world.cooldowns[2139] = { startTime = world.clock, total = 0 }
        Cast("target", 600, 9)
        world:Fire(target, "UNIT_SPELLCAST_START", "target", nil, nil, 9)
    end, function()
        world.cooldowns[2139].startTime, world.cooldowns[2139].total = world.clock, 0.5
        world:Fire(readyFrame, "SPELL_UPDATE_COOLDOWN", 2139, 2139)
        world:Advance(0.6)
    end },
}

-- A full collection also shrinks the Lua stack; the next deep call regrows it.
-- That is the collector's cost, not the cast path's, so the stack is regrown
-- before each measured run.
local function RegrowStack(depth)
    local a, b, c, d, e, f, g2, h = 1, 2, 3, 4, 5, 6, 7, 8
    if depth > 0 then return RegrowStack(depth - 1) + a + b + c + d + e + f + g2 + h end
    return 0
end

-- The frozen byte ceilings used 32-bit Lua strings (16-byte headers).
-- These casts create five short strings when readable and four when secret:
-- MSUF_Colors' detail key and its R/G/B suffixes, plus one additional transient
-- string in the readable path. Count their payloads and baseline headers, correcting
-- only the runtime's larger header representation, never other allocations.
local STRING_COUNTS = {
    ["target cast, readable"] = 5, ["target cast, secret"] = 4, ["boss cast, secret"] = 4,
}
collectgarbage("collect")
collectgarbage("stop")
RegrowStack(300)
local stringBefore = collectgarbage("count")
local stringProbe = string.rep("q", 257)
local stringHeader = (collectgarbage("count") - stringBefore) * 1024 - #stringProbe - 1
collectgarbage("restart")
assert(stringHeader == 16 or stringHeader == 24, "unexpected Lua 5.1 string representation")
local stringHeaderExcess = stringHeader - 16

local WARMUP, REPS = 4, 12
local measured = {}
for _, operation in ipairs(OPERATIONS) do
    local label, setup, run = operation[1], operation[2], operation[3]
    assert(BUDGETS[label], "no budget for " .. label)
    setup()
    -- A full collection turns the nil fields of the cast state into dead keys, and
    -- the cast after it regrows that table once. Whether the regrowth falls in a
    -- measured run depends on the collector phase, i.e. on the live heap at world
    -- creation, and on any uncollected runs before it. Every warm-up and counting
    -- run therefore follows a full collection, exactly like a measured run, so the
    -- regrowth always lands before the measurement and the measured runs see the
    -- steady state the budgets describe.
    local function Settled()
        collectgarbage("collect")
        run()
    end
    for _ = 1, WARMUP do Settled() end
    local ticks = world:AddonInstructions(function()
        for _ = 1, REPS do Settled() end
    end)
    local before = {}
    for index = 1, #OBJECT_NATIVES do before[index] = world.counts[OBJECT_NATIVES[index]] end
    local bytes = 0
    for _ = 1, REPS do
        collectgarbage("collect")
        collectgarbage("stop")
        RegrowStack(300)
        local harness = world.harnessBytes
        local start = collectgarbage("count")
        run()
        bytes = bytes + (collectgarbage("count") - start) * 1024 - (world.harnessBytes - harness)
            - (STRING_COUNTS[label] or 0) * stringHeaderExcess
        collectgarbage("restart")
    end
    local natives, detail = 0, {}
    for index = 1, #OBJECT_NATIVES do
        local calls = world.counts[OBJECT_NATIVES[index]] - before[index]
        if calls > 0 then
            natives = natives + calls
            detail[#detail + 1] = ("%s %.1f"):format(OBJECT_NATIVES[index], calls / REPS)
        end
    end
    measured[#measured + 1] = { label = label, instructions = ticks / REPS, bytes = bytes / REPS,
        natives = natives / REPS, detail = table.concat(detail, ", ") }
end
assert(#world.errors == 0, "castbar errors during the measurement: " .. table.concat(world.errors, "; "))

-- Field churn. A field a cast clears to nil and the next cast sets again is
-- dead after the collector ran in between, so setting it inserts a new key
-- and can regrow the frame table (the raid trace's ApplyNativeTimeText and
-- ApplyCastTargetTextColor bytes). These per-cast flags stay false instead,
-- and an empty text cache is not cleared again. A __newindex recorder sees
-- every insertion of a key the table does not hold; only castbar files are
-- held to it (the shared text cache of Kernel/MSUF_Util.lua is not theirs).
local CHURN_WATCH = {
    _msufNativeTimeBound = true, _msufNativeTextUnsafe = true, _msufNativeCompletionTimer = true,
    _msufNativeCompletionDeadline = true, _msufNativeCompletionUnsafe = true, _msufNativeTimerUnsafe = true,
    _msufDurationSnapshotUnsafe = true, _msufLastText = true, _msufCastTargetColorPlain = true,
    _msufCastTargetClassSequence = true, _msufCastTargetClassGeneration = true,
}
local churned = {}
local function Record(widget, label)
    local meta = getmetatable(widget)
    setmetatable(widget, { __index = meta.__index, __newindex = function(t, key, value)
        if CHURN_WATCH[key] and debug.getinfo(2, "S").source:find("/Castbars/", 1, true) then
            churned[label .. "." .. key] = (value == nil) and "nil into an absent key" or "re-inserted"
        end
        rawset(t, key, value)
    end })
end
Record(target, "target")
Record(target.timeText, "target.timeText")
Record(target.castTargetText, "target.castTargetText")
Record(boss, "boss1")
for _, secret in ipairs({ false, true }) do
    world.secretCasts = secret
    CastCycle(target, "target")
    CastCycle(boss, "boss1")
end
for key in pairs(churned) do churned[key] = nil end
for _, secret in ipairs({ false, true }) do
    world.secretCasts = secret
    for _ = 1, 3 do
        CastCycle(target, "target")
        CastCycle(boss, "boss1")
    end
end
local churn = {}
for key, kind in pairs(churned) do churn[#churn + 1] = key .. " (" .. kind .. ")" end
table.sort(churn)

local failures = {}
for _, entry in ipairs(measured) do
    local budget = BUDGETS[entry.label]
    local line = ("%-26s %9.1f instructions %8.1f bytes %5.2f object natives (%s)  (budget %d / %d / %g)"):format(
        entry.label, entry.instructions, entry.bytes, entry.natives, entry.detail, budget[1], budget[2], budget[3])
    if printOnly then
        print(line)
    elseif entry.instructions > budget[1] or entry.bytes > budget[2] or entry.natives > budget[3] + 1e-9 then
        failures[#failures + 1] = line
    end
end
if printOnly then
    print("field churn: " .. (#churn > 0 and table.concat(churn, ", ") or "none"))
    return
end
if #churn > 0 then failures[#failures + 1] = "per-cast fields re-inserted every cast: " .. table.concat(churn, ", ") end
if #failures > 0 then
    error("castbar cast path over budget:\n  " .. table.concat(failures, "\n  "), 0)
end

-- Wave 4 B4: Focus-Kick state-only mode skips visual frame:Cast when focus castbar is suppressed
-- without a time-text follower, while keeping secret interruptibility, castBarID, KickReady,
-- interruptibility updates, lifecycle death handling, and Classic/fallback behavior intact.
do
    local focus = env.MSUF.Castbars.Frames.Get("focus") or target
    local unitKey = focus == target and "target" or "focus"
    local origCast = focus.Cast
    local kickReady = env.MSUF.Castbars.KickReady
    local origKickRefresh = kickReady and kickReady.KickReady_RefreshFrame
    local visualCasts, published, interruptedEvents, kickRefreshes = 0, 0, 0, 0
    local lastState, lastEvent
    focus.Cast = function(self, ...)
        visualCasts = visualCasts + 1
        return origCast(self, ...)
    end
    if kickReady and origKickRefresh then
        kickReady.KickReady_RefreshFrame = function(fr, st, ...)
            if fr == focus then kickRefreshes = kickRefreshes + 1 end
            return origKickRefresh(fr, st, ...)
        end
    end
    local engine = env.MSUF and env.MSUF.Castbars and env.MSUF.Castbars.Engine
    local subFn = function(state, event)
        published = published + 1
        lastState, lastEvent = state, event
        if event == "UNIT_SPELLCAST_INTERRUPTED" then interruptedEvents = interruptedEvents + 1 end
    end
    if engine and engine.Subscribe then engine:Subscribe(unitKey, subFn) end

    -- 1. Visible Cast A (castBarID 40), then suppress, then Cast B (secret, castBarID 41):
    -- must skip visual Cast, not throw on secret apiNotInterruptibleRaw, update _msufActiveCastBarID,
    -- refresh KickReady, and reject late Cast A interrupt while accepting Cast B interrupt.
    world.secretCasts = false
    Cast(unitKey, 2.0, 40)
    world:Fire(focus, "UNIT_SPELLCAST_START", unitKey, nil, 133, 40)
    assert(focus._msufActiveCastBarID == 40, "visible cast A must store active castBarID 40")
    visualCasts, published, interruptedEvents, kickRefreshes = 0, 0, 0, 0

    focus._msufFocusKickSuppressed = true
    focus._msufTimeTextFollower = nil
    focus:Hide()
    world.casting[unitKey] = nil
    local startMS = math.floor(world.clock * 1000)
    world.secretCasts = true
    world.channeling[unitKey] = { name = "Mind Flay", startMS = startMS, endMS = startMS + 2000, spellID = 15407, castBarID = 41 }
    world:Fire(focus, "UNIT_SPELLCAST_CHANNEL_START", unitKey, nil, 15407, nil, 41)
    assert(visualCasts == 0 and not focus:IsShown() and focus.MSUF_castActive == true and focus.MSUF_isChanneled == true,
        "suppressed secret channel must skip visual Cast while tracking active channel state")
    assert(focus._msufActiveCastBarID == 41, "suppressed cast B must replace stale castBarID 40 with 41")
    assert(not (kickReady and origKickRefresh) or kickRefreshes > 0, "suppressed cast must refresh KickReady")
    assert(not (engine and engine.Subscribe) or published > 0, "suppressed secret cast must publish state to subscribers")

    -- 2. Interruptibility transitions during suppressed cast publish active state, sync flags AND refresh KickReady
    -- (including when _msufCastState was nil before the interruptibility event).
    local kickBefore = kickRefreshes
    focus._msufCastState = nil
    world:Fire(focus, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", unitKey)
    assert(lastEvent == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" and lastState and lastState.active == true
        and lastState.isNotInterruptible == true and focus.isNotInterruptible == true
        and focus.MSUF_kickInterruptibleConfirmed == false and focus._msufApiNotInterruptibleRaw == true,
        "NOT_INTERRUPTIBLE must rebuild missing state and publish updated active cast state")
    assert(not (kickReady and origKickRefresh) or kickRefreshes > kickBefore,
        "NOT_INTERRUPTIBLE in state-only mode must refresh KickReady")
    kickBefore = kickRefreshes
    world:Fire(focus, "UNIT_SPELLCAST_INTERRUPTIBLE", unitKey)
    assert(lastEvent == "UNIT_SPELLCAST_INTERRUPTIBLE" and lastState and lastState.active == true
        and lastState.isNotInterruptible == false and focus.isNotInterruptible == false
        and focus.MSUF_kickInterruptibleConfirmed == true and focus._msufApiNotInterruptibleRaw == false,
        "INTERRUPTIBLE must publish active state with isNotInterruptible == false and confirmed == true")
    assert(not (kickReady and origKickRefresh) or kickRefreshes > kickBefore,
        "INTERRUPTIBLE in state-only mode must re-register KickReady")

    -- 3. Late Cast A interrupt (castBarID 40) must be ignored; Cast B (41) must interrupt cleanly.
    world:Fire(focus, "UNIT_SPELLCAST_CHANNEL_STOP", unitKey, nil, 133, "Player-1", 40)
    assert(focus.MSUF_castActive == true and interruptedEvents == 0, "late Cast A interrupt must not end Cast B")
    world.channeling[unitKey] = nil
    world:Fire(focus, "UNIT_SPELLCAST_CHANNEL_STOP", unitKey, nil, 15407, "Player-1", 41)
    assert(visualCasts == 0 and not focus:IsShown() and focus.MSUF_castActive == false,
        "suppressed channel interrupt must reset state without showing castbar")
    assert(not (engine and engine.Subscribe) or interruptedEvents == 1,
        "suppressed channel interrupt must publish UNIT_SPELLCAST_INTERRUPTED")

    -- 4. Unit death during suppressed cast ends cast via lifecycle events even while hidden.
    world.secretCasts = false
    Cast(unitKey, 2.0, 42)
    world:Fire(focus, "UNIT_SPELLCAST_START", unitKey, nil, 133, 42)
    assert(focus.MSUF_castActive == true and focus:IsEventRegistered("UNIT_FLAGS"),
        "suppressed active cast must register lifecycle death events")
    world.dead[unitKey] = true
    world:Fire(focus, "UNIT_FLAGS", unitKey)
    world.dead[unitKey] = nil
    assert(focus.MSUF_castActive == false, "unit death during suppressed cast must terminate active state")

    -- 5. Classic / missing durationObj fallback keeps visual Cast active even before follower attaches.
    local driver = env.MSUF.Castbars.Driver
    local nowMS = math.floor(world.clock * 1000)
    driver.ShowState(focus, {
        active = true, unit = unitKey, castType = "CAST",
        spellName = "Fireball", text = "Fireball", icon = 135812, spellId = 133, castBarID = 43,
        startTimeMS = nowMS, endTimeMS = nowMS + 1500, durationObj = nil,
    })
    assert(visualCasts > 0, "missing native durationObj must keep visual Cast active for Lua time-text follower")

    -- 6. Explicit time-text follower fallback keeps visual Cast active even with native durationObj.
    visualCasts = 0
    focus._msufTimeTextFollower = {}
    Cast(unitKey, 1.5, 44)
    world:Fire(focus, "UNIT_SPELLCAST_START", unitKey, nil, 133, 44)
    assert(visualCasts > 0, "time-text follower fallback must keep visual Cast active")

    focus._msufTimeTextFollower = nil
    focus._msufFocusKickSuppressed = nil
    focus.Cast = origCast
    if kickReady and origKickRefresh then kickReady.KickReady_RefreshFrame = origKickRefresh end
    if engine and engine.Unsubscribe then engine:Unsubscribe(unitKey, subFn) end
    world.casting[unitKey] = nil
    world:Fire(focus, "UNIT_SPELLCAST_STOP", unitKey, nil, 133, 44)
end
-- The detached preview and live bar share the same one-line layout.
do
    local gcd = env.MSUF.Castbars.GCD
    local frame = gcd.CreateSurface(env.UIParent, true)
    local settings = { gcdBarHeight = 14, gcdBarWidth = 40 }
    local function Layout(width, showTime)
        settings.gcdBarWidth, settings.showGCDBarTime = width, showTime
        gcd.LayoutSurface(frame, settings, env.UIParent)
        local name, timer = frame.castText, frame.timeText
        if showTime then
            assert(timer:GetWidth() <= width - 6, "timer does not fit the detached bar")
            assert(timer:IsShown() and timer:GetWidth() > 0, "missing detached countdown")
            assert(not name:IsShown() or name:GetWidth() + timer:GetWidth() + 9 <= width, "name overlaps GCD time")
        else
            assert(not timer:IsShown() and name:IsShown() and name:GetWidth() == width - 6, "hidden timer kept its space")
        end
        return name:IsShown()
    end
    assert(not Layout(40, true))
    assert(Layout(300, true))
    assert(Layout(40, false))
    assert(not Layout(40, true))

    -- The budget world reuses spell metadata. Exercise the success handler and a live settings sync.
    world.secretCooldowns, world.secretCasts = false, false
    env.C_Spell.GetSpellInfo(21562).name = "Power Word: Fortitude"
    local general = env.MSUF_DB.general
    general.showGCDBar, general.gcdBarDetached, general.gcdBarCombatOnly = true, true, false
    general.showGCDBarSpell, general.showGCDBarTime = true, true
    general.gcdBarWidth, general.gcdBarHeight = 40, 14
    gcd.GCDBar_RefreshLayout()
    local live = assert(world:Named("MSUF_DetachedGCDBar"))
    local name, timer = live.castText, live.timeText
    local function StartInstant()
        world.cooldowns[61304] = { startTime = world.clock, total = 1 }
        world:Fire(gcdDriver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 21562)
        world:Advance(0.15)
    end
    local function SyncTime(enabled, width)
        general.showGCDBarTime, general.gcdBarWidth = enabled, width
        env.MSUF.Castbars.Config.Refresh()
        gcd.GCDBar_SyncRegistration()
    end
    StartInstant()
    assert(live._msufGCDActive and name:GetText() == "Power Word: Fortitude" and timer:GetText() == "1.0")
    assert(timer:IsShown() and not name:IsShown(), "long spell covers the native timer")
    SyncTime(false, 40)
    assert(live._msufGCDActive and name:IsShown() and name:GetWidth() == 34 and not timer:IsShown(),
        "active native timer remained in the reclaimed space")
    SyncTime(true, 40)
    assert(live._msufNativeTimeBound and timer:IsShown() and not name:IsShown())
    SyncTime(true, 300)
    assert(timer:IsShown() and name:IsShown() and name:GetWidth() + timer:GetWidth() + 9 <= live:GetWidth())
    world:Advance(1)

    SyncTime(false, 40)
    StartInstant()
    assert(live._msufGCDActive and not live._msufNativeTimeBound and timer:GetText() == ""
        and name:IsShown() and name:GetText() == "Power Word: Fortitude")
    local duration = live.statusBar._msufTimerDuration
    SyncTime(true, 40)
    assert(live._msufGCDActive and live._msufNativeTimeBound and timer:IsShown() and timer:GetText() == "1.0"
        and not name:IsShown() and duration and live._msufDurationTextDuration == duration,
        "enabling time during a name-only GCD hid the name without binding the countdown")
    SyncTime(false, 40)
    assert(live._msufGCDActive and not live._msufNativeTimeBound and not timer:IsShown()
        and name:IsShown() and name:GetWidth() == 34)
    world:Advance(1)
    assert(not live._msufGCDActive and not live._msufNativeTimeBound)

    -- A missing required method can fail a bind after the formatters have been built.
    local binding = live._msufDurationTextBinding
    local enable = binding.SetEnabled
    binding.SetEnabled = nil
    SyncTime(true, 40)
    StartInstant()
    assert(live._msufGCDActive and not timer:IsShown() and name:IsShown() and name:GetWidth() == 34,
        "failed countdown binding hid the narrow spell name")
    SyncTime(false, 40)
    SyncTime(true, 40)
    assert(live._msufGCDActive and not timer:IsShown() and name:IsShown() and name:GetWidth() == 34)
    world:Advance(1)
    binding.SetEnabled = enable
    StartInstant()
    assert(live._msufNativeTimeBound and timer:IsShown() and timer:GetText() == "1.0" and not name:IsShown(),
        "next successful bind inherited the name-only layout")
    world:Advance(1)
end

-- Some clients can drive the fill but have no duration text binding at boot.
do
    local w = SecretWorld.New(root, { budget = true, setup = function(e)
        e.C_DurationUtil.CreateDurationTextBinding = nil
    end })
    w.core.Public.EnsureDB(true)
    w:Advance(2)
    w.secretCooldowns, w.secretCasts = false, false
    local e = w.env
    e.C_Spell.GetSpellInfo(21562).name = "Power Word: Fortitude"
    local general = e.MSUF_DB.general
    general.showGCDBar, general.gcdBarDetached, general.gcdBarCombatOnly = true, true, false
    general.showGCDBarSpell, general.showGCDBarTime = true, true
    general.gcdBarWidth, general.gcdBarHeight = 40, 14
    e.MSUF.Castbars.GCD.GCDBar_RefreshLayout()
    local live = assert(w:Named("MSUF_DetachedGCDBar"))
    local driver = assert(w:Named("MSUF_GCDBarDriver"))
    for i = 1, 2 do
        w.cooldowns[61304] = { startTime = w.clock, total = 1 }
        w:Fire(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 21562)
        w:Advance(0.15)
        assert(live._msufGCDActive and live.statusBar._msufTimerDuration and live.statusBar:IsShown())
        assert(live.castText:IsShown() and live.castText:GetWidth() == 34
            and live.castText:GetText() == "Power Word: Fortitude" and not live.timeText:IsShown(),
            "a client without duration text lost the name during a working GCD fill")
        w:Advance(1)
        assert(not live._msufGCDActive)
    end
end
-- The native text may count the whole queue, but the bar and completion
-- driver must still follow the current craft. Start with a fresh player,
-- independent of the preceding cooldown and secret-metadata budget runs.
do
    local world = SecretWorld.New(root, { budget = true, setup = function(client)
        -- The fake client omits the spell's own start recovery. Model a known
        -- instant that triggers the GCD, including its attribution metadata.
        client.GetSpellBaseCooldown = function(spell)
            if spell == 1449 then return 0, 1500 end
        end
    end })
    local env, public = world.env, world.core.Public
    public.EnsureDB(true)
    -- Let the login profile finish loading before enabling the attached bar.
    world:Advance(0.5)
    local g = env.MSUF_DB.general
    g.showGCDBar, g.showGCDBarTime, g.showGCDBarSpell, g.gcdBarDetached = true, true, true, false
    public.Castbars_OnSettingsChanged()
    local player = assert(env.MSUF.Castbars.Frames.Get("player"))
    local gcdDriver = assert(world:Named("MSUF_GCDBarDriver"))
    world:Fire(gcdDriver, "PLAYER_ENTERING_WORLD")
    assert(env.MSUF.Castbars.Config.Read().general.showGCDBar, "the GCD driver needs the enabled settings snapshot")
    world.secretCasts, world.secretCooldowns = false, false
    local function Instant()
        world.cooldowns[61304] = { startTime = world.clock, total = 1.5 }
        local calls = world.counts.GetSpellCooldownDuration
        world:Fire(gcdDriver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1449)
        assert(world.counts.GetSpellCooldownDuration > calls, "instant must reach the GCD duration API")
        assert(player._msufGCDActive and player._msufDurationTextBinding.enabled, "instant must own the player's time text")
    end
    -- Establish that this exact instant succeeds on the idle bar, too.
    Instant()
    world:Advance(1.7)
    assert(not player._msufGCDActive, "control GCD must expire before crafting")
    local left, reads = 0, 0
    env.C_TradeSkillUI = { GetRemainingRecasts = function() reads = reads + 1 return left end }
    local function Begin(id, count, trade)
        left = count
        world:StartCast("player", "Bolt", 2, id, { tradeskill = trade ~= false, guid = "craft-" .. id })
        world:Fire(player, "UNIT_SPELLCAST_START", "player", "craft-" .. id, 133, id)
        return player.castText:GetText()
    end
    local function Finish(id)
        world.casting.player = nil
        world:Fire(player, "UNIT_SPELLCAST_SUCCEEDED", "player", "craft-" .. id, 133, id)
        world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "craft-" .. id, 133, id)
    end
    local stopped = "UPDATE_TRADESKILL_CAST_STOPPED"
    assert(Begin(100, 0) == "Bolt" and not player:IsEventRegistered(stopped), "single craft must use normal cast text")
    Finish(100)
    assert(Begin(101, 2):find("1/3", 1, true), "first craft must include current item in queue total")
    local binding = player._msufDurationTextBinding
    local timer = assert(binding and binding.duration)
    assert(math.abs(timer:Remaining() - 6) < 0.002, "native text must include the queued crafts")
    assert(player.MSUF_durationObj:GetTotalDuration() == 2, "batch must not stretch individual cast")
    assert(player:IsEventRegistered(stopped), "a batch needs cancellation notification")
    world:Advance(0.25)
    assert(math.abs(timer:Remaining() - 5.75) < 0.002 and reads == 2, "native countdown must not poll")
    world:Fire(player, "UNIT_SPELLCAST_DELAYED", "player", "craft-101", 133, 101)
    assert(player.castText:GetText():find("1/3", 1, true) and reads == 2, "reread must not advance or query the queue")
    Finish(101)
    Instant()
    assert(binding.duration ~= timer, "instant GCD between crafts retained the queue timer")
    assert(binding.duration:GetTotalDuration() == 1.5, "instant GCD between crafts must use its own duration")
    assert(binding.format == "{}", "instant GCD between crafts must use its own format")
    world:Advance(1.7)
    assert(Begin(102, 1):find("2/3", 1, true) and binding.duration == timer, "queue must reuse its native duration")
    Finish(102)
    assert(Begin(103, 0):find("3/3", 1, true), "last item must still show total")
    Finish(103)
    assert(not player:IsEventRegistered(stopped), "last stop must release queue event")
    assert(Begin(104, 3):find("1/4", 1, true))
    world.casting.player = nil
    world:Fire(player, "UNIT_SPELLCAST_INTERRUPTED", "player", "craft-104", 133, nil, 104)
    assert(not player:IsEventRegistered(stopped), "interruption must release queue event")
    assert(Begin(105, 2):find("1/3", 1, true), "same recipe after interruption must restart")
    Finish(105)
    world:Broadcast(stopped, false)
    assert(Begin(106, 1):find("1/2", 1, true), "queue stop between crafts must clear the count")
    Finish(106)
    local before = reads
    assert(Begin(107, 3, false) == "Bolt" and reads == before, "ordinary casts must not query or retain a batch")
    assert(binding.duration ~= timer and not player:IsEventRegistered(stopped))
    Finish(107)
    assert(Begin(108, world.Secrets.New("number")) == "Bolt", "unknown queue length must fall back")
    Finish(108)
    world.secretCasts = true
    before = reads
    Begin(109, 3)
    assert(not player:IsEventRegistered(stopped) and reads == before, "restricted timing must not start a batch")
    Finish(109)
    world.secretCasts = false
    -- Losing just the queue must put the still-running cast back on its own time.
    assert(Begin(120, 2):find("1/3", 1, true))
    left = 0
    world:Broadcast(stopped, false)
    assert(player.MSUF_castActive and player.castText:GetText() == "Bolt" and binding.duration:GetTotalDuration() == 2
        and not player:IsEventRegistered(stopped), "queue cancellation while casting must restore the individual cast")
    Finish(120)
    player._msufForceLuaTimeTextFollower = true
    assert(Begin(121, 2):find("1/3", 1, true))
    world:Advance(0.35)
    local fallback = player.timeText:GetText()
    assert(fallback and fallback:match("^~5%."), "Lua text must update the entire queue, not freeze or count one craft")
    player._msufForceLuaTimeTextFollower = nil
    Finish(121)
    world:Broadcast(stopped, false)
    g.castbarSpellNameShortening, g.castbarSpellNameMaxLen = 1, 6
    public.Castbars_OnSettingsChanged()
    for n = 1, 100 do
        local text = Begin(200 + n, 100 - n)
        if n == 100 then
            assert(text == "100/100  Bolt", "the progress prefix must not consume the recipe-name limit")
            env.MSUF.Castbars.Utils.RefreshCastbarSpellNameText(player)
            assert(player.castText:GetText() == text, "re-layout must preserve the complete prefix exactly once")
        end
        Finish(200 + n)
    end
    env.C_TradeSkillUI = nil
    assert(Begin(110, 3) == "Bolt", "clients without repeat counts must use the single-cast path")
    Finish(110)
end
do
    local fresh = SecretWorld.New(root, { budget = true })
    local api, client = fresh.core.Public, fresh.env
    api.EnsureDB(true)
    local general = client.MSUF_DB.general
    general.showPlayerCastTime = false
    api.Castbars_OnSettingsChanged()
    fresh:Advance(0.5)
    local player = assert(client.MSUF.Castbars.Frames.Get("player"))
    assert(not player._msufDurationTextBinding, "disabled player time must not prewarm a binding")
    general.showPlayerCastTime = true
    api.Castbars_OnSettingsChanged()
    client.C_TradeSkillUI = { GetRemainingRecasts = function() return 2 end }
    fresh.secretCasts = false
    fresh:StartCast("player", "Bolt", 2, 400, { tradeskill = true })
    fresh:Fire(player, "UNIT_SPELLCAST_START", "player", "Bolt-guid", 133, 400)
    local binding = player._msufDurationTextBinding
    assert(binding and binding.duration:GetTotalDuration() == 6 and player.castText:GetText() == "1/3  Bolt",
        "first craft after enabling time must immediately bind the full queue")
end
print(("castbar_cast_path_budget_smoke: ok (%d cast paths within instruction, byte and native budgets)"):format(#measured))
