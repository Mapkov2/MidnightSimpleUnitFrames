-- Reuse the native health-tick harness with the queue's new source location.
-- The frozen harness identifies its OnUpdate by source path; without this
-- adapter queued cases silently omit the drain and undercount all its work.
-- Same arguments and budgets: <repoRoot> <flavor> [print].
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local path = root .. "/tools/tests/health_tick_native_budget_smoke.lua"
local file = assert(io.open(path, "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local count
source, count = source:gsub(
    'local PREDICTION_SOURCE = "UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua"',
    'local PREDICTION_SOURCE = "UnitFrames/Engine/Elements/MSUF_UF_Prediction_Queue.lua"')
assert(count == 1, "native budget harness queue locator changed")
source, count = source:gsub("\nend\nlocal function QueuedFrames", '\n    error("prediction queue driver missing")\nend\nlocal function QueuedFrames')
assert(count == 1, "native budget harness drain changed")
local env = setmetatable({}, { __index = _G })
env.dofile = function(target)
    local result = dofile(target)
    if target == root .. "/tools/tests/health_tick_world.lua" then
        for _, name in ipairs({ "Layout", "Plans", "Queue" }) do
            result.OWNED[#result.OWNED + 1] =
                "MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Prediction_" .. name .. ".lua"
        end
    end
    return result
end
-- The frozen harness also runs without its queue adapter. Pin the complete
-- drain here, including the health event and the native payload write.
local chunk = assert(loadstring(source .. "\nreturn results, PRINT", "@" .. path))
setfenv(chunk, env)
local results, measure = chunk()
if not measure then
    local limits = { ["group protected queued"] = 574, ["unit protected queued"] = 537,
        ["group plain overflow"] = 448, ["unit plain overflow"] = 485 }
    for _, result in ipairs(results) do
        local limit = limits[result.label]
        if limit then assert(result.k <= limit, result.label .. " budget exceeded: " .. result.k) end
    end
end

-- Check the sample and the glow's field reread after the bar setter.
-- A warm range with no maximum input must not add another check.
if arg[2] == "Mainline" then
    local World = dofile(root .. "/tools/tests/health_tick_world.lua")
    local w = World.New(root, arg[2])
    w.S.secret, w.S.absorb, w.S.incoming = true, 0.6, 0.3
    for _, frame in ipairs({ w.group, w.single }) do
        local unit = frame.MSUFUnitKey
        w:Prime(frame, unit)
        w.core.ExportPublic("MSUF_GF_PredictionSync", true)
        w:StartCounting()
        w:Fire(frame, unit, "UNIT_ABSORB_AMOUNT_CHANGED")
        local calls = w:StopCounting()
        assert(calls.UnitGetTotalAbsorbs == 1 and calls.SetValue == 2, "absorb payload lost")
        assert(calls.issecretvalue == 2, "warm absorb checks: " .. tostring(calls.issecretvalue))
        w.core.ExportPublic("MSUF_GF_PredictionSync", nil)
    end

    -- A nested update can replace a public absorb with an opaque one in SetValue.
    local function NestedAbsorb(frame)
        local unit = frame.MSUFUnitKey
        w.S.secret, w.S.absorb = false, 0.2
        w:Prime(frame, unit)
        w.core.ExportPublic("MSUF_GF_PredictionSync", true)
        local bar, changed = frame.absorbBar, false
        local set = bar.SetValue
        bar.SetValue = function(self, value, ...)
            set(self, value, ...)
            changed = true
            frame._msufPredictionAbsorb = w.Secrets.New("number")
            frame._msufPredictionAbsorbSecret = true
        end
        w.S.absorb = 0.4
        w:StartCounting()
        local stop = w.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua")
        w:Fire(frame, unit, "UNIT_ABSORB_AMOUNT_CHANGED")
        local violations, calls = stop(), w:StopCounting()
        bar.SetValue = set
        w.core.ExportPublic("MSUF_GF_PredictionSync", nil)
        assert(changed and calls.UnitGetDetailedHealPrediction == 1, "glow missed the new protected absorb")
        assert(#violations == 0, table.concat(violations, "\n"))
    end
    NestedAbsorb(w.group)
    local spec = w.group.MSUFSpec
    spec.prediction.heal, spec.prediction.healAbsorb = false, false
    w.core.UF.elements.Prediction.Apply(w.group, spec)
    assert(w.group._msufPredictionMask == 2, "absorb-only test did not select its writer")
    NestedAbsorb(w.group)
end

-- An offline unit keeps its bars hidden whichever event or writer asks, until it is back.
-- A repeated event then reads only the connection: no amount, no bar write.
do
    local World = dofile(root .. "/tools/tests/health_tick_world.lua")
    local state, w = {}, nil
    w = World.New(root, arg[2], { beforeFile = function(_, env)
        env.UnitCanAttack = function() return false end
        env.UnitGetTotalHealAbsorbs = function()
            if state.w and state.w.S.secret then return state.w.Secrets.New("number") end
            return 0.05 * World.MAX_HEALTH
        end
    end })
    state.w = w
    local S, BARS = w.S, { heal = "incomingHealBar", absorb = "absorbBar", healAbsorb = "healAbsorbBar" }
    local DATA = { "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_PREDICTION", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_MAXHEALTH" }
    w.core.ExportPublic("MSUF_GF_PredictionSync", true)
    local function Case(frame, name, want)
        local unit, cfg = frame.MSUFUnitKey, frame.MSUFSpec.prediction
        for key, value in pairs(want) do cfg[key] = value end
        w.core.UF.elements.Prediction.Apply(frame, frame.MSUFSpec)
        local function Shown(expected, step)
            for key, field in pairs(BARS) do
                local bar = frame[field]
                assert((bar and bar:IsShown() or false) == (expected and cfg[key] == true),
                    ("%s %s%s: %s is %s"):format(arg[2], name, S.secret and " protected" or "", field, step))
            end
            local glow = frame.overAbsorbGlowBar
            assert(expected or not (glow and glow:IsShown()), name .. ": the overflow edge is " .. step)
        end
        local function Connect(online)
            S.connected = online
            w:Fire(frame, unit, "UNIT_CONNECTION", online)
        end
        S.pct, S.absorb, S.incoming = 0.5, 0.2, 0.1
        Connect(true)
        w:Prime(frame, unit)
        w.core.ExportPublic("MSUF_GF_PredictionSync", true)
        Shown(true, "hidden on an online unit")
        for _, event in ipairs(DATA) do
            Connect(false)
            Shown(false, "shown after the disconnect")
            S.absorb = S.absorb + 0.01
            w:Fire(frame, unit, event)
            Shown(false, "back on an offline unit after " .. event)
            w:Fire(frame, unit, "UNIT_HEALTH")
            w:StartCounting()
            w:Fire(frame, unit, event)
            local calls = w:StopCounting()
            Shown(false, "back on an offline unit after another " .. event)
            if event ~= "UNIT_MAXHEALTH" then
                assert((calls.UnitIsConnected or 0) <= 1 and not calls.SetValue and not calls.SetShown
                    and not calls.UnitGetTotalAbsorbs and not calls.UnitGetIncomingHeals, name .. ": offline " .. event .. " is not idle")
            end
            Connect(true)
            Shown(true, "missing after the reconnect")
        end
        if unit == "target" then
            S.connected = false
            w:Fire(frame, nil, "PLAYER_TARGET_CHANGED")
            Shown(false, "shown on an offline target")
            w:Fire(frame, unit, "UNIT_ABSORB_AMOUNT_CHANGED")
            Shown(false, "back on an offline target")
            S.connected = true
            w:Fire(frame, nil, "PLAYER_TARGET_CHANGED")
            Shown(true, "missing on an online target")
            w:Fire(frame, unit, "UNIT_ABSORB_AMOUNT_CHANGED")
            Shown(true, "missing on an online target after its next shield")
        end
        -- The menu's test bars do not depend on the unit.
        Connect(false)
        cfg.test, cfg.healTest, cfg.absorbTest, cfg.healAbsorbTest = true, cfg.heal, cfg.absorb, cfg.healAbsorb
        w.core.UF.elements.Prediction.Apply(frame, frame.MSUFSpec)
        w.core.UF.elements.Prediction.Update(frame, "MSUF_APPLY", unit)
        Shown(true, "missing in the test mode")
        cfg.test, cfg.healTest, cfg.absorbTest, cfg.healAbsorbTest = false, nil, nil, nil
        S.connected = true
    end
    for _, secret in ipairs(arg[2] == "Mainline" and { false, true } or { false }) do
        S.secret = secret
        for _, frame in ipairs({ w.single, w.group }) do
            Case(frame, "all bars", { heal = true, absorb = true, healAbsorb = true, overAbsorbOverlay = true })
            Case(frame, "plain bars", { heal = true, absorb = true, healAbsorb = true, overAbsorbOverlay = false })
            Case(frame, "shield only", { heal = false, absorb = true, healAbsorb = false, overAbsorbOverlay = true })
        end
    end
end
print("PASS uf_prediction_native_budget offline: " .. arg[2])
