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

-- A MAXHEALTH paint must not consume the queued payload. A restriction
-- can change between the immediate paint and the native driver.
local function maximumRefresh(secret)
    S.secret, S.absorb, S.incoming, S.pct = secret, .35, .1, .7
    w:Prime(frame, unit)
    fire("UNIT_HEAL_PREDICTION")
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    fire("UNIT_HEAL_ABSORB_AMOUNT_CHANGED")
    w:StartCounting()
    fire("UNIT_MAXHEALTH")
    S.secret = not secret
    drain()
    local calls = w:StopCounting()
    assert(calls.UnitGetTotalAbsorbs == 2 and calls.UnitGetTotalHealAbsorbs == 2,
        "max-health paint consumed a pending prediction")
    assert((frame._msufPredictionAbsorbSecret == true) == S.secret,
        "pending display missed the restriction transition")
    S.secret = secret
    w:Prime(frame, unit)

    local function batch()
        for i = 1, 20 do
            fire("UNIT_ABSORB_AMOUNT_CHANGED")
            fire("UNIT_MAXHEALTH")
            drain()
        end
    end
    batch()
    w:StartCounting()
    local cost = instructions(batch)
    local counts = w:StopCounting()
    print(("max shield %s secret=%s vm=%d detailed=%d shields=%d"):format(flavor, tostring(secret), cost,
        counts.UnitGetDetailedHealPrediction or 0, counts.UnitGetTotalAbsorbs or 0))
    assert(counts.UnitGetTotalAbsorbs == 40, "max or the restriction-sensitive drain lost its shield")
    if secret then
        assert(counts.UnitGetDetailedHealPrediction == 20 and counts.SetAlphaFromBoolean == 20,
            "queued shield and maximum duplicated the protected glow")
    end
    -- 32,900 plain / 27,660 protected with the repeated plan lookup.
    assert(cost <= (secret and 27450 or 32700), "max-health plan budget exceeded")

    local shield = frame.absorbBar
    local previous, nested = shield.SetValue
    shield.SetValue = function(self, ...)
        previous(self, ...)
        if nested then return end
        nested = true
        S.absorb = .23
        fire("UNIT_ABSORB_AMOUNT_CHANGED")
    end
    S.absorb = .45
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    fire("UNIT_MAXHEALTH")
    shield.SetValue = previous
    assert(nested and frame._msufPredictionDirtyMask == 2, "lost same-bit update during max refresh")
    w:StartCounting()
    drain()
    assert(w:StopCounting().UnitGetTotalAbsorbs == 1, "later shield was not applied")
end
maximumRefresh(false)
maximumRefresh(true)

-- Interrupt each native write before the overflow alpha is committed.
for _, failHolder in ipairs({ false, true }) do
    S.secret, S.absorb, S.pct = true, 0, .7
    w:Prime(frame, unit)
    local shield = frame.absorbBar
    local old, put, writes, fills = shield.SetValue, holder.SetValue, 0, 0
    holder.SetValue = function(self, ...)
        fills = fills + 1
        if failHolder and fills == 2 then error("interrupted payload") end
        return put(self, ...)
    end
    S.absorb = .5
    w:StartCounting()
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    fire("UNIT_MAXHEALTH")
    shield.SetValue = function(self, ...)
        writes = writes + 1
        if not failHolder then error("interrupted payload") end
        return old(self, ...)
    end
    local ok, err = pcall(update, widget, 1 / 60)
    assert(not ok and err:find("interrupted payload", 1, true) and widget:IsShown())
    update(widget, 1 / 60)
    shield.SetValue, holder.SetValue = old, put
    local counts = w:StopCounting()
    assert(writes == 1 and fills == (failHolder and 2 or 1) and not widget:IsShown() and not frame._msufPredictionGlowDeferred
        and counts.UnitGetDetailedHealPrediction == 1 and counts.SetAlphaFromBoolean == 1,
        "an interrupted drain lost the maximum glow or replayed the failed writer")
end

-- The old shield notification remains a dependency if a later heal changes
-- the side-anchored overflow before the native batch drains.
for _, incoming in ipairs({ 0, .25 }) do
    S.secret, S.absorb, S.incoming, S.pct = false, .1, incoming, .6
    w:Prime(frame, unit)
    S.absorb = .2
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    fire("UNIT_MAXHEALTH")
    S.incoming = .25 - incoming
    fire("UNIT_HEAL_PREDICTION")
    assert(frame._msufPredictionDirtyMask == 3, "new heal dropped the pending shield dependency")
    drain()
    assert((holder._msufShown == true) == (incoming == 0), "stale overflow after max then heal")
end

-- A nested max writer may finish first. Its result can still be
-- overwritten by the outer widget call, so the drain must settle the view.
for _, repeatPayload in ipairs({ false, true }) do
    S.secret, S.absorb, S.incoming, S.pct = false, .1, 0, .6
    w:Prime(frame, unit)
    local shield = frame.absorbBar
    local old, entered = shield.SetMinMaxValues
    shield.SetMinMaxValues = function(self, ...)
        old(self, ...)
        if entered then return end
        entered = true
        S.absorb = .5
        if repeatPayload then fire("UNIT_ABSORB_AMOUNT_CHANGED") end
        fire("UNIT_MAXHEALTH")
    end
    S.absorb = .2
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    fire("UNIT_MAXHEALTH")
    shield.SetMinMaxValues = old
    assert(entered and frame._msufPredictionDirtyMask == 2, "nested maximum retired a live batch")
    drain()
    assert(holder._msufShown, "nested maximum left the earlier shield visible")
end

-- An explicit health seed may predate a nested UNIT_HEALTH. Mixed
-- follow layouts may also need to reclamp inside a setter.
do
    S.secret, S.absorb, S.incoming, S.pct = false, .2, 0, .6
    w:Prime(frame, unit)
    local maximum = w.env.UnitHealthMax(unit)
    local updateMax = w.UF.elements.Prediction.Update
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    updateMax(frame, "UNIT_MAXHEALTH", unit, w.env.UnitHealth(unit), maximum)
    assert(frame._msufPredictionDirtyMask == 2, "seeded glow lost its corrective drain")
    drain()
    local mixed = frame._msufPredictionMixedFollowClamp
    frame._msufPredictionMixedFollowClamp = true
    fire("UNIT_ABSORB_AMOUNT_CHANGED")
    updateMax(frame, "UNIT_MAXHEALTH", unit)
    assert(frame._msufPredictionDirtyMask == 2, "mixed layout lost its corrective drain")
    frame._msufPredictionMixedFollowClamp = mixed
    drain()
end

-- Failed native writes leave the original batch recoverable.
S.secret, S.absorb, S.incoming, S.pct = false, .3, 0, .8
w:Prime(frame, unit)
local shieldSetter = frame.absorbBar.SetValue
frame.absorbBar.SetValue = function() error("interrupted shield update") end
S.absorb = .5
fire("UNIT_ABSORB_AMOUNT_CHANGED")
assert(not pcall(fire, "UNIT_MAXHEALTH"))
frame.absorbBar.SetValue = shieldSetter
w:StartCounting()
drain()
assert(w:StopCounting().UnitGetTotalAbsorbs == 1, "failed max update lost the batch")

local function measureShield(secret, duplicate)
    S.secret, S.absorb = secret, .6
    w:Prime(frame, unit)
    local function batch()
        for i = 1, 20 do
            S.pct = .61 + (i % 20) / 100
            fire("UNIT_ABSORB_AMOUNT_CHANGED")
            if duplicate then fire("UNIT_ABSORB_AMOUNT_CHANGED") end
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
local duplicate = measureShield(true, true)
print(("duplicate shield %s vm=%d"):format(flavor, duplicate))
assert(duplicate <= 11650, "duplicate shield event route budget exceeded")

-- A protected heal with a live overflow edge needs one native clamp per drain.
-- Keep the independent bar budget for heal absorbs and a known empty shield.
for _, case in ipairs({
    { "UNIT_HEAL_PREDICTION", "UnitGetIncomingHeals", "incomingHealBar", edge = true },
    { "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UnitGetTotalHealAbsorbs", "healAbsorbBar" },
    { "UNIT_HEAL_PREDICTION", "UnitGetIncomingHeals", "incomingHealBar", empty = true },
}) do
    S.secret, S.incoming = not case.empty, .2
    if case.empty then S.absorb = 0 end
    w:Prime(frame, unit)
    S.secret = true
    assert(not frame._msufPredictionFollowAbsorb and frame[case[3]]._msufMaxReady)
    local function batch()
        for i = 1, 20 do
            frame._msufGlowTickBucket, frame._msufGlowTickUnit = 70, unit
            fire(case[1])
            drain()
            assert(not frame._msufGlowTickBucket and not frame._msufGlowTickUnit)
        end
    end
    batch()
    w:StartCounting()
    local cost = instructions(batch)
    local calls = w:StopCounting()
    print(("single prediction %s %s edge=%s vm=%d"):format(flavor, case[1], tostring(case.edge == true), cost))
    assert(calls[case[2]] == 20 and calls.SetValue == 20 and not calls.UnitHealthMax
        and not calls.UnitGetTotalAbsorbs, "unexpected single-bar work")
    if case.edge then
        assert(calls.UnitGetDetailedHealPrediction == 20 and calls["calc:GetDamageAbsorbs"] == 20
            and calls.SetAlphaFromBoolean == 20, "protected heal must resolve the edge exactly once")
        assert(cost <= 5700, "protected heal and edge budget exceeded")
    else
        assert(not calls.UnitGetDetailedHealPrediction and not calls.SetAlphaFromBoolean, "unnecessary clamp")
        assert(cost <= 3900, "single prediction plan budget exceeded")
    end
    if case.empty then S.absorb = .6 end
end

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
-- Lua 5.1, including the queued shield drain: 14320 / 11800 / 94200.
assert(plain <= 14450, "duplicate plain shield work")
assert(protected <= 11930, "protected shield budget exceeded")
assert(flags <= 99000, "unit-only route budget exceeded")
