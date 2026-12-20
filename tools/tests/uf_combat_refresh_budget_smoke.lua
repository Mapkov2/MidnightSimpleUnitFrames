-- Real combat routes, including the native prediction driver's OnUpdate.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local onReadMax
local w = World.New(root, flavor, { beforeFile = function(path, env)
    if path:find("MSUF_UF_Elements_Prediction.lua", 1, true) then
        local getMax = env.UnitHealthMax
        env.UnitHealthMax = function(token)
            if onReadMax then onReadMax(token) end
            return getMax(token)
        end
    end
end })
local frame, unit, S = w.group, "raid1", w.S
local function fire(event) w:Fire(frame, unit, event) end

local prefix = "@" .. root .. "/MidnightSimpleUnitFrames/"
local function instructions(fn)
    local total, owned = 0, {}
    local function step()
        local f = debug.getinfo(2, "f").func
        local own = owned[f]
        if own == nil then
            own = debug.getinfo(2, "S").source:sub(1, #prefix) == prefix
            owned[f] = own
        end
        if own then total = total + 1 end
    end
    debug.sethook(step, "", 1)
    fn()
    debug.sethook()
    assert(total > 0, "missing addon code in instruction count")
    return total
end

local function driver()
    for _, widget in ipairs(w.h.widgets.frames) do
        local update = widget.scripts and widget.scripts.OnUpdate
        if update and debug.getinfo(update, "S").source:find("MSUF_UF_Prediction_Queue.lua", 1, true) then
            return widget, update
        end
    end
    error("prediction driver missing")
end

w.h:EnterCombat()
assert(w.env.InCombatLockdown())
S.secret, S.absorb, S.incoming, S.pct = false, .35, 0, .50
w:Prime(frame, unit)
fire("UNIT_HEALTH")
local holder = assert(frame.overAbsorbGlowBar)
assert(holder._msufShown ~= true)
fire("UNIT_HEAL_PREDICTION")
local widget, update = driver()
local function drain()
    assert(widget:IsShown() and frame._msufPredictionQueued, "missing queued update")
    update(widget, 1 / 60)
    assert(not frame._msufPredictionQueued and not frame._msufPredictionGlowDeferred, "unfinished update")
end
-- An incoming heal alone has no new shield amount. A health change must
-- still show the glow immediately, before the queued heal is applied.
S.pct = .8
fire("UNIT_HEALTH")
assert(holder._msufShown and not frame._msufPredictionGlowDeferred, "heal-only queue blocked the glow")
drain()
assert(holder._msufShown)
S.pct, S.absorb = .75, .05
fire("UNIT_HEAL_PREDICTION")
fire("UNIT_ABSORB_AMOUNT_CHANGED")
fire("UNIT_HEALTH")
drain()
assert(not holder._msufShown, "combined update retained the old shield")

-- If another writer enqueues this frame during the drain, its new data
-- cannot run until the next OnUpdate. Keep the current health paint visible.
local function duringDrain(secret)
    local other = w.single
    S.secret, S.absorb, S.pct = secret, .35, .50
    w:Prime(frame, unit)
    w:Prime(other, "target")
    fire("UNIT_HEALTH")
    if secret then
        holder._msufOverAbsorbAnchor = nil
    else
        assert(not holder._msufShown)
    end
    local bar = other.absorbBar
    local setter = bar.SetValue
    local nested
    bar.SetValue = function(self, ...)
        setter(self, ...)
        S.pct = .8
        fire("UNIT_ABSORB_AMOUNT_CHANGED")
        fire("UNIT_HEALTH")
        nested = true
    end
    S.absorb = .45
    w:Fire(other, "target", "UNIT_ABSORB_AMOUNT_CHANGED")
    update(widget, 1 / 60)
    bar.SetValue = setter
    assert(nested and frame._msufPredictionQueued and holder._msufShown,
        "an update enqueued from inside the writer delayed the current glow")
    assert(holder._msufOverAbsorbAnchor == frame.hpBar, "misplaced glow waited for the next update")
    drain()
    assert(holder._msufShown)
end
duringDrain(false)
duringDrain(true)

-- A protected glow may still have the alpha condition from the last
-- shield. Release it on the first plain overflow, even if a rebind will
-- hide the holder again before the queued data event paints.
S.secret, S.absorb, S.pct = true, .4, .75
w:Prime(frame, unit)
assert(holder._msufOverAbsorbGlowGated)
S.secret, S.absorb, S.pct = false, .35, .50
w:Prime(frame, unit)
fire("UNIT_HEALTH")
assert(not holder._msufShown and holder._msufOverAbsorbGlowGated)
S.pct, S.absorb = .8, .45
fire("UNIT_ABSORB_AMOUNT_CHANGED")
fire("UNIT_HEALTH")
assert(frame._msufPredictionQueued and holder._msufShown and not holder._msufOverAbsorbGlowGated,
    "the first plain overflow did not release the protected alpha")
S.pct, S.absorb = .5, .01
w.UF.OnUnitChanged(frame, unit, "raid4")
if frame._msufPredictionQueued then drain() end
assert(frame.MSUFUnitKey == "raid4" and not holder._msufShown and not holder._msufOverAbsorbGlowGated,
    "the new unit kept the previous protected alpha condition")
w.UF.OnUnitChanged(frame, "raid4", unit)

-- A nested mixed layout can clamp the displayed bar to zero. The glow
-- must still use the full shield amount after SetValue returns.
local function mixedLayout()
    S.secret, S.absorb, S.pct = false, .2, .75
    w:Prime(frame, unit)
    local shield = frame.absorbBar
    local previous = shield.SetValue
    local mixed = frame._msufPredictionMixedFollowClamp
    local changed
    shield.SetValue = function(self, ...)
        previous(self, ...)
        changed = true
        frame._msufPredictionMixedFollowClamp = true
        frame._msufPredictionAbsorb = 0
    end
    S.absorb = .6
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    drain()
    shield.SetValue = previous
    frame._msufPredictionMixedFollowClamp = mixed
    assert(changed and holder._msufShown, "a nested layout hid the unclamped shield")
end
mixedLayout()

-- On a cold maximum read the shield may be replaced by a protected sample.
-- Both the value and the classification must come from the same sample.
local bar = frame.absorbBar
S.secret, S.absorb, S.pct = false, .6, .75
w:Prime(frame, unit)
bar._msufMaxReady = nil
frame._msufPredictionHealthMaxUnit, frame.hpBar._msufHealthMaxUnit = nil, nil
local setter, protectedWrite = bar.SetValue
bar.SetValue = function(self, value, ...)
    protectedWrite = w.env.issecretvalue(value)
    return setter(self, value, ...)
end
onReadMax = function(token)
    onReadMax = nil
    assert(token == unit)
    S.secret = true
    frame._msufPredictionAbsorb = w.env.UnitGetTotalAbsorbs(unit)
    frame._msufPredictionAbsorbSecret = true
end
S.absorb = .5
fire("UNIT_ABSORB_AMOUNT_CHANGED")
drain()
bar.SetValue = setter
assert(not onReadMax and protectedWrite, "cold max discarded the newer protected shield")

local function measureShield(secret)
    S.secret, S.absorb = secret, .6
    w:Prime(frame, unit)
    local function batch()
        for i = 1, 20 do
            S.pct = .61 + (i % 20) / 100
            fire("UNIT_ABSORB_AMOUNT_CHANGED")
            fire("UNIT_HEALTH")
            drain()
            assert(holder._msufShown)
        end
    end
    batch()
    w:StartCounting()
    local cost = instructions(batch)
    local calls = w:StopCounting()
    assert(calls.UnitGetTotalAbsorbs == 20)
    if secret then
        assert(calls.UnitGetDetailedHealPrediction == 20 and calls.SetAlphaFromBoolean == 20,
            "protected glow must be painted once per drain")
    end
    return cost
end
local plain, protected = measureShield(false), measureShield(true)

-- The compiled unit route must forward payloads and still resolve a missing
-- token for each recipient if an earlier callback changed the frame binding.
local compile = w.UF.RouteCompiler.CompileEventPath
local function checkRoute(mixed, target, supplied, expectedFirst, expectedLast, skipHint)
    local received = {}
    local mock = { MSUFUnitKey = "raid1", _msufFrameUnitEventTargets = { TEST_COMBAT = target } }
    local function record(self, event, token, arg1, arg2)
        assert(self._msufDispatchActive and event == "TEST_COMBAT" and arg1 == 8 and arg2 == "payload")
        received[#received + 1] = token
        self.MSUFUnitKey = "raid3"
    end
    local hint = mixed
    if skipHint then hint = nil end
    local route = compile(mock, "TEST_COMBAT", { record, false, record, mixed == true }, hint)
    route(mock, "TEST_COMBAT", supplied, 8, "payload")
    assert(not mock._msufDispatchActive and received[1] == expectedFirst and received[2] == expectedLast)
end
checkRoute(false, nil, "raid2", "raid2", "raid2")
checkRoute(false, nil, nil, "raid1", "raid3")
checkRoute(true, nil, "raid2", "raid2", "raid3")
checkRoute(true, nil, "raid2", "raid2", "raid3", true)
checkRoute(true, "raid4", "raid2", "raid4", "raid3")
checkRoute(false, "raid4", "raid2", "raid4", "raid4")

fire("UNIT_FLAGS")
local flags = instructions(function() for _ = 1, 100 do fire("UNIT_FLAGS") end end)
S.secret, S.absorb, S.pct = false, .6, .75
w:Prime(frame, unit)
assert(not holder._msufOverAbsorbGlowGated)
S.absorb, S.pct = .55, .8
fire("UNIT_ABSORB_AMOUNT_CHANGED")
fire("UNIT_HEALTH")
assert(frame._msufPredictionQueued and frame._msufPredictionGlowDeferred, "missing deferred glow")
w.h:LeaveCombat()
w.UF.elements.Prediction.Disable(frame)
assert(not frame._msufPredictionQueued and not frame._msufPredictionDirtyMask
    and not frame._msufPredictionGlowDeferred and not holder._msufShown,
    "disabled prediction left pending shield work")
assert(#w.h.violations == 0, "protected write in combat")
print(("combat refresh %s: plain %d protected %d flags %d"):format(flavor, plain, protected, flags))
-- Lua 5.1 before combining the updates: 19800 / 13020 / 99700.
assert(plain <= 14940, "duplicate plain shield work")
assert(protected <= 12490, "protected shield budget exceeded")
assert(flags <= 99000, "unit-only route budget exceeded")
