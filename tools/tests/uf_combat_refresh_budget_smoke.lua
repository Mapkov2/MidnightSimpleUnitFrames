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

local function CheckHealthPair(world, report)
    local function Up(fn, key)
        for i = 1, 60 do
            local name, value = debug.getupvalue(fn, i)
            if name == key then return value, i end
            if not name then break end
        end
        error("missing health queue callback " .. key)
    end
    local mark = world.UF.elements.HealthText.MarkValueDirty
    local flush = Up(Up(Up(mark, "MarkDirtyText"), "ArmDirtyTextTimer"), "FlushDirtyText")
    local compile = world.core.UFText.CompileTextRuntime
    local secret = world.Secrets.IsSecret
    world.h:EnterCombat()
    flush()
    local missed = 0
    for _, group in ipairs({ false, true }) do
        local f = group and world.group or world.single
        local bar, token = f.hpBar, f.MSUFUnitKey
        local spec = { scope = group and "group" or "single", showHealthText = true, showPowerText = false }
        local text = { healthLeft = group and "PERCENT" or "CURPERCENT", healthRight = "PERCENT", healthCenter = "NONE" }
        local paints, mirrors, expected = 0, 0, nil
        f._msufActiveElements.HealthText = true
        f._msufHealthTextMirror = function() mirrors = mirrors + 1 end
        for _, name in ipairs({ "hpTextLeft", "hpTextRight" }) do
            local fs = f[name] or f:CreateFontString(nil, "OVERLAY")
            f[name] = fs
            fs:Show()
            fs.SetFormattedText = function(self, pattern, ...)
                local pct = select(select("#", ...), ...)
                assert(self == (paints % 2 == 0 and f.hpTextLeft or f.hpTextRight), "health slot write order")
                if expected then assert(not secret(pct) and pct == expected, "wrong cached percent")
                else assert(secret(pct), "lost protected percent") end
                paints = paints + 1
            end
        end
        local rt = compile(f, spec, text)
        assert(rt.healthValueSlotCount == 2 and rt.healthNeedsPercent and not rt.healthNeedsMax)
        if not rt.healthDrain then missed = missed + 1 end
        world.S.secret = true
        bar._msufHealthPercentUnit, bar._msufHealthValueUnit = "other", "other"
        local n, vm, generic = report and (group and 30 or 64) or 2, 0, 0
        local calls = world.calls
        calls.UnitHealth, calls.UnitHealthMax, calls.UnitHealthPercent = 0, 0, 0
        local function Observe(kind)
            local info = debug.getinfo(2, "Sf")
            if kind == "call" and info.func == rt.healthHot then generic = generic + 1 end
            if kind == "count" and info.source:find("MSUF_UF_Text_", 1, true) then vm = vm + 1 end
        end
        world.counting = true
        if report then debug.sethook(Observe, "c", 1) end
        local ok, err = pcall(function()
            for i = 1, n do mark(f); assert(paints == 2 * (i - 1)); flush() end
        end)
        if report then debug.sethook() end
        world.counting = false
        assert(ok, err)
        if report then
            print(("health pair %s: %d drains, %d generic, %d VM, %d writes, %d mirrors, HP/max/pct %d/%d/%d")
                :format(spec.scope, n, generic, vm, paints, mirrors, calls.UnitHealth, calls.UnitHealthMax, calls.UnitHealthPercent))
        end
        assert(paints == n * 2 and mirrors == n and calls.UnitHealthPercent == n and calls.UnitHealthMax == 0)
        assert(calls.UnitHealth == (group and 0 or n))
        expected = 42
        bar._msufHealthPercentValue, bar._msufHealthPercentUnit = expected, token
        bar._msufHealthValue, bar._msufHealthValueUnit = 123, token
        rt._msufGFHotHealthHP, f._msufGroupPercentCurrent = 99, true
        mark(f); mark(f); flush()
        assert(paints == n * 2 + 2 and mirrors == n + 1 and not f._msufGroupPercentCurrent and not rt._msufGFHotHealthHP)
        if not group then
            -- The two classifications are independent, including when a
            -- public percentage comes from the bar and HP is a native read.
            local slot, checked, opaqueHP = rt.healthSlots[1], 0, true
            local write = slot.secretWriter
            slot.secretWriter = function(s, hp, maximum, pct, known, state, hpSecret, maxSecret, pctSecret)
                assert(secret(hp) == opaqueHP and hpSecret == opaqueHP, "wrong HP classification")
                if not opaqueHP then assert(not secret(hp) and hp == 123, "discarded public HP") end
                assert(secret(pct) == (expected == nil) and pctSecret == (expected == nil), "wrong percent classification")
                checked = checked + 1
                return write(s, hp, maximum, pct, known, state, hpSecret, maxSecret, pctSecret)
            end
            bar._msufHealthValueUnit = "other"
            mark(f); flush()
            opaqueHP, expected = false, nil
            bar._msufHealthValueUnit, bar._msufHealthPercentUnit = token, "other"
            mark(f); flush()
            -- Preserve the generic writer's retry after a transient nil.
            local read = world.core.UFText.HealthPercent
            local native, index = Up(read, "UnitHealthPercent")
            local reads = 0
            debug.setupvalue(read, index, function(...)
                reads = reads + 1
                if reads == 1 then return nil end
                return native(...)
            end)
            local success, failure = pcall(function() mark(f); flush() end)
            debug.setupvalue(read, index, native)
            slot.secretWriter = write
            assert(success, failure)
            assert(reads == 2 and checked == 3, "missing or repeated percentage retry")
            assert(paints == n * 2 + 8 and mirrors == n + 4, "mixed health pair dropped or duplicated an output")
        end
        text.healthRight = "CURMAX"
        assert(not compile(f, spec, text).healthDrain, "maximum mode retained a percent-only drain")
        text.healthRight, text.healthColorByHealth = "PERCENT", true
        assert(not compile(f, spec, text).healthDrain, "health color resolver bypassed")
    end
    assert(missed == 0, "eligible health pairs used the full health dispatcher")
end
if arg[3] == "health-pair" then return CheckHealthPair(w, true) end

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

local function driver(world)
    for _, widget in ipairs(world.h.widgets.frames) do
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
local widget, update = driver(w)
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

-- 12.2 sends the health step as Scalar, while alpha requires Color. Exercise
-- the real queued and direct writers with separate, opaque sink arguments.
if flavor == "Mainline" then
    local conversions, allowToggle, allowScalar = 0, true, true
    local step, observed, curve
    local ptr = World.New(root, flavor, { beforeFile = function(path, env)
        if path:find("Game/Shared/Initialize.lua", 1, true) then
            env.GetBuildInfo = function() return "12.2.0", "71601", "", 120200 end
            env.Enum = setmetatable({ SecretCapability = {
                Scalar = 2, Index = 4, Format = 8, Toggle = 16, Color = 32, Asset = 64,
            } }, { __index = env.Enum })
            env.hasallsecretcaps = function(value, cap)
                if cap == 16 then return allowToggle end
                if cap == 2 then return allowScalar end
                return true
            end
            env.C_CurveUtil.CreateColorCurve = function()
                local c = World.NewCurve()
                function c:Evaluate(value)
                    if rawequal(value, step) then conversions = conversions + 1 end
                    return { r = value, g = value, b = value, a = value }
                end
                return c
            end
        elseif path:find("MSUF_UF_Elements_Prediction.lua", 1, true) then
            local health = env.UnitHealthPercent
            env.UnitHealthPercent = function(token, predicted, ramp)
                local result = health(token, predicted, ramp)
                if ramp and ramp.kind == 1 then step, curve = result, ramp end
                return result
            end
        end
    end })
    local raid, state = ptr.group, ptr.S
    assert(ptr.core.Client.SecretCaps, "missing 12.2 capabilities")
    state.secret, state.pct, state.absorb = true, .75, .4
    ptr:Prime(raid, "raid1")
    local edge = assert(raid.overAbsorbGlowBar)
    local glow, set = edge._msufOverAbsorbGlowTexture, edge.SetValue
    edge.SetValue = function(self, value)
        observed = value
        return set(self, value)
    end
    local stop = ptr.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua")
    conversions = 0
    ptr:Fire(raid, "raid1", "UNIT_HEALTH")
    assert(conversions == 0, "protected partial glow allocated a color")
    assert(curve and curve:Evaluate(.99999) == 1 and curve:Evaluate(1) == 0)
    assert(ptr.Secrets.IsSecret(step) and rawequal(observed, step), "health step did not reach the status bar")
    assert(ptr.Secrets.IsSecret(glow.alphaBoolean) and glow.alphaIfTrue == 1 and glow.alphaIfFalse == 0)
    allowToggle = false
    ptr:Fire(raid, "raid1", "UNIT_HEALTH")
    assert(not edge._msufShown, "denied toggle kept the glow")
    allowToggle, allowScalar = true, false
    ptr:Fire(raid, "raid1", "UNIT_HEALTH")
    assert(not edge._msufShown, "denied scalar kept the glow")
    allowScalar = true
    ptr:Prime(raid, "raid1")
    assert(edge._msufShown and rawequal(observed, step) and conversions == 0, "shield writer lost the health step")
    ptr:Fire(raid, "raid1", "UNIT_ABSORB_AMOUNT_CHANGED")
    local queue, flush = driver(ptr)
    ptr:Fire(raid, "raid1", "UNIT_HEALTH")
    assert(raid._msufPredictionQueued and raid._msufPredictionGlowDeferred)
    ptr:Fire(raid, "raid1", "UNIT_MAXHEALTH")
    assert(rawequal(observed, step), "queued maximum wrote shield size over the health step")
    flush(queue, 1 / 60)
    assert(not raid._msufPredictionQueued and rawequal(observed, step) and conversions == 0)
    raid._msufPredictionFullHealthStripe = true
    ptr:Fire(raid, "raid1", "UNIT_HEAL_PREDICTION")
    flush(queue, 1 / 60)
    assert(edge._msufShown and not edge._msufOverAbsorbHealthGate and not rawequal(observed, step),
        "stripe retained the partial-health fill")
    raid._msufPredictionFullHealthStripe = false
    ptr:Fire(raid, "raid1", "UNIT_HEALTH")
    assert(rawequal(observed, step), "partial edge did not recover from a stripe")
    state.secret, state.pct, state.absorb = false, .8, .35
    ptr:Prime(raid, "raid1")
    assert(edge._msufShown and not edge._msufOverAbsorbGlowGated and observed == .35 * World.MAX_HEALTH,
        "plain overflow did not restore the shield fill")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "; "))
    assert(#ptr.h.violations == 0)
end

if flavor == "Mainline" then CheckHealthPair(World.New(root, flavor), false) end
