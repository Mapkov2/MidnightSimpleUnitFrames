-- statusbar_secret_tag_smoke.lua <root> <flavor>
-- WoW 12.2 StatusBar secret rules, on the real single and group health drivers.
--
-- 12.2.0 (71269) changed StatusBar:SetValue and SetMinMaxValues from
-- SecretArguments = "AllowedWhenTainted" to "AllowedWhenTaintedIfTagged" with
-- SecretArgumentsRequiredTags = { Enum.SecretTag.Quantity }
-- (Blizzard_APIDocumentationGenerated/SimpleStatusBarAPIDocumentation.lua): while
-- addon code runs, a secret argument is taken only when it carries the Quantity
-- tag (UnitHealth, UnitHealthMax, UnitPower, ... return one:
-- SecretReturnTags). A bar that took a secret holds the BarValue secret aspect
-- (SecretArgumentsAddAspect), and its getters (GetValue, GetMinMaxValues,
-- GetInterpolatedValue: SecretReturnsForAspect = BarValue) answer secrets
-- without the tag. So addon code can no longer copy one bar into another with
-- `part:SetMinMaxValues(bar:GetMinMaxValues())` / `part:SetValue(bar:GetValue())`:
-- 'bad argument #1 to SetMinMaxValues ... Only secret quantities (such as unit
-- health or power) are allowed during tainted execution for this argument.'
-- Plain numbers are never refused.
--
-- This smoke models exactly that on the shared widget stub and drives every
-- health change style (loss copies, heal parts, preview ghost, falling piece)
-- and the Edit Mode preview restore across an apply, a style switch and
-- combat-time hits on bars that hold secrets. Out-of-combat (plain) bars still
-- copy their range and value into the parts, as before.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "client flavor required")

local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local world
local function AddInterpolation(_, env)
    -- The health world models no power. Its unit power turns secret together with its health.
    local function Power(plain)
        return function() if world and world.S.secret then return world.Secrets.New("number") end return plain end
    end
    env.UnitPower, env.UnitPowerMax, env.UnitPowerPercent = Power(50), Power(100), Power(50)
    env.UnitPowerType = function() return 0, "MANA" end
    env.UnitHasPowerType = function() return true end
    -- The rules below are 12.2's: Midnight runs as 12.2.0 (the one client flag, MSUF.Client.TaggedSecrets).
    if flavor == "Mainline" then env.GetBuildInfo = function() return "12.2.0", "71269", "Dec 3 2026", 120200 end end
    if rawget(env.Enum, "StatusBarInterpolation") == nil then
        rawset(env.Enum, "StatusBarInterpolation", { Immediate = 0, ExponentialEaseOut = 1 })
    end
end
world = World.New(root, flavor, { beforeFile = AddInterpolation })
local UF, GF, env, Secrets = world.UF, world.GF, world.env, world.Secrets
local Common = world.core.UFBarTextCommon
local SMOOTH = assert(Common.SMOOTH_INTERP, flavor .. ": smooth interpolation missing")

local checks = 0
local failures = {}
local function Check(ok, message)
    checks = checks + 1
    if not ok and #failures > 0 then message = message .. "\n  " .. table.concat(failures, "\n  ") end
    assert(ok, flavor .. ": " .. message)
end

-- The 12.2 StatusBar. The unit APIs of the world hand out Quantity-tagged
-- secrets; every secret a getter answers is a new one without the tag.
local Methods = world.h.widgets.Methods
local untagged = setmetatable({}, { __mode = "k" })
local aspect = setmetatable({}, { __mode = "k" })
local current = setmetatable({}, { __mode = "k" })
local previous = setmetatable({}, { __mode = "k" })
local rawSetValue, rawSetMinMax = Methods.SetValue, Methods.SetMinMaxValues
local rawGetValue, rawGetMinMax = Methods.GetValue, Methods.GetMinMaxValues
local function Untagged()
    local secret = Secrets.New("number")
    untagged[secret] = true
    return secret
end
local function Take(bar, method, index, value)
    if not Secrets.IsSecret(value) then return end
    if untagged[value] and world.core.Client.TaggedSecrets then
        error(("bad argument #%d to '%s' (Usage: self:%s(...). Only secret quantities (such as unit health or power) are allowed during tainted execution for this argument.)")
            :format(index, method, method), 3)
    end
    aspect[bar] = true
end
Methods.SetMinMaxValues = function(self, minValue, maxValue, ...)
    Take(self, "SetMinMaxValues", 1, minValue)
    Take(self, "SetMinMaxValues", 2, maxValue)
    return rawSetMinMax(self, minValue, maxValue, ...)
end
local watched, motion
Methods.SetValue = function(self, value, ...)
    if watched and (self == watched.hpBar or self == watched.healthBackgroundBar) then
        assert(motion[self] == nil, "duplicate health write")
        motion[self] = (...) or false
    end
    Take(self, "SetValue", 1, value)
    previous[self], current[self] = current[self], value
    return rawSetValue(self, value, ...)
end
Methods.GetValue = function(self)
    if aspect[self] then return Untagged() end
    return rawGetValue(self)
end
Methods.GetInterpolatedValue = Methods.GetValue
Methods.GetMinMaxValues = function(self)
    if aspect[self] then return Untagged(), Untagged() end
    return rawGetMinMax(self)
end

-- What the bar itself holds, past the aspect.
local function Held(bar) return rawGetValue(bar) end
local function HeldRange(bar) return rawGetMinMax(bar) end

local db = UF.Config.GetDB()
local target, raid = db.target, GF.GetConf("raid")
local function Configure(conf, loss, gain, edge)
    conf.smoothFill, conf.chunkedFill, conf.emberFill, conf.healFlash = nil, nil, nil, nil
    conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle = loss, gain, edge
end
local function Apply()
    UF.Config.Refresh()
    GF.InvalidateCompiledSpecs("raid")
    local single = UF.ApplySpec(world.single, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
    local group = UF.ApplySpec(world.group, GF.CompileSpec("raid", world.group, "raid1"), "MSUF_APPLY", true)
    assert(single and group, "apply failed")
end
local function Tick(frame, unit, fraction)
    world.S.pct = fraction
    world:Fire(frame, unit, "UNIT_HEALTH")
end
local function Soft(ok, message)
    checks = checks + 1
    if not ok then failures[#failures + 1] = message end
end
local function Finish(group)
    if group and group:IsPlaying() then
        group:Finish()
        local finished = group:GetScript("OnFinished")
        if finished then finished(group) end
    end
end
local function FinishTrail(trail)
    Finish(trail._msufLossAnimation)
    Finish(trail._msufEmberHold)
    Finish(trail._msufEmberFade)
    Finish(trail._msufFxFlash)
    Finish(trail._msufFxDrop)
end

-- Run one step. A refusal (raised, or reported by the apply boundary that
-- catches it: world.reported) is recorded once per place in the addon and
-- method, with the first combination that met it, so a run lists every broken
-- site.
local reported = world.h.world.reported
local seen = {}
local function Record(label, message)
    message = tostring(message)
    local place = message:match("([%w_%.]+%.lua:%d+):") or message
    local method = message:match("to '(%w+)'") or ""
    if not seen[place .. method] then
        seen[place .. method] = true
        failures[#failures + 1] = label .. ": " .. message
    end
end
local function Step(label, fn, ...)
    local first = #reported + 1
    local ok, message = pcall(fn, ...)
    for index = first, #reported do Record(label, reported[index]) end
    if not ok and not (#reported >= first and tostring(message):find("assertion failed", 1, true)) then
        Record(label, message)
    end
end

local COMBOS = {
    { "chunked", "none", "none" },
    { "smoothtrail", "glow", "none" },
    { "ember", "sweep", "flare" },
    { "drop", "ghost", "splash" },
    { "sparks", "flash", "none" },
    { "slide", "none", "none" },
    { "instant", "glow", "none" },
}
local FRAMES = { { "single", "target" }, { "group", "raid1" } }

-- Compare native interpolation after the effect writers have consumed the animation request.
do
    local oldMode, oldColor = db.general.barBgFillMode, db.general.barBgColorMode
    db.general.barBgFillMode, db.general.barBgColorMode = "missing", "custom"
    local function Match(frame, expected, label, fn, ...)
        watched, motion = frame, {}
        fn(...)
        watched = nil
        Check(motion[frame.hpBar] == expected, label .. " fill interpolation")
        Soft(motion[frame.healthBackgroundBar] == expected, label .. " missing interpolation")
    end
    for _, case in ipairs({
        { "chunked", false }, { "slide", false }, { "smoothtrail", SMOOTH }, { "flash", false },
        { "drop", false }, { "sparks", false }, { "ember", SMOOTH }, { "liquid", SMOOTH },
        { "instant", false }, { "smooth", SMOOTH }, { "flash", SMOOTH, "ghost" },
    }) do
        local style, expected, gain = case[1], case[2], case[3] or "none"
        Configure(target, style, gain, "none")
        Configure(raid, style, gain, "none")
        world.S.secret, world.S.pct = false, 1
        Apply()
        for _, pair in ipairs(FRAMES) do
            local frame, unit = world[pair[1]], pair[2]
            local label = style .. "/" .. gain .. " " .. unit
            world.S.secret, world.S.pct = false, 1
            world:Prime(frame, unit)
            Match(frame, expected, label, Tick, frame, unit, 0.6)
            if frame == world.single and expected then
                Match(frame, false, label .. " swap", UF.elements.Health.Update, frame, "PLAYER_TARGET_CHANGED", unit)
            end
            world.S.secret = true
            Match(frame, expected, label .. " opaque", Tick, frame, unit, 0.8)
        end
        world.S.secret = false
        local frame, sample = world.single, UF.elements.Health.PaintSample
        sample(frame, "target", 90, 100, false)
        Match(frame, expected, style .. " loss", sample, frame, "target", 40, 100, true)
        Match(frame, expected, style .. " gain", sample, frame, "target", 80, 100, true)
        if frame.hpBar._msufChunkedLoss then
            Match(frame, false, style .. " new sample", sample, frame, "focus", 70, 100, true)
        end
    end
    db.general.barBgFillMode, db.general.barBgColorMode = oldMode, oldColor
    Check(#failures == 0, "missing health motion")
end

-- 1) Combat: Quantity-tagged secrets reach the bars (UNIT_MAXHEALTH, then hits),
-- then the profile is applied again (a font or profile change in combat or
-- right after it) and the style is switched, on bars that hold the aspect.
for index, combo in ipairs(COMBOS) do
    local label = ("%s/%s/%s"):format(combo[1], combo[2], combo[3])
    Configure(target, combo[1], combo[2], combo[3])
    Configure(raid, combo[1], combo[2], combo[3])
    Step(label .. " first apply", Apply)
    world.S.secret = true
    for _, pair in ipairs(FRAMES) do
        local frame, unit = world[pair[1]], pair[2]
        Step(label .. " prime " .. unit, world.Prime, world, frame, unit)
        Step(label .. " hit " .. unit, Tick, frame, unit, 0.7)
        Step(label .. " second hit " .. unit, Tick, frame, unit, 0.3)
        FinishTrail(frame.healthLossTrail)
        Step(label .. " heal " .. unit, Tick, frame, unit, 0.9)
        Check(aspect[frame.hpBar] == true, label .. ": the bar took no secret, the model is idle")
    end
    -- An apply with the same style rebinds the heal and preview parts, a switch
    -- rebinds the loss copies: both copy the range of a bar that holds the aspect.
    Step(label .. " reapply", Apply)
    local other = COMBOS[index % #COMBOS + 1]
    Configure(target, other[1], other[2], other[3])
    Configure(raid, other[1], other[2], other[3])
    Step(label .. " switch to " .. other[1] .. "/" .. other[2], Apply)
    for _, pair in ipairs(FRAMES) do
        local frame, unit = world[pair[1]], pair[2]
        Step(label .. " refresh " .. unit, Tick, frame, unit, 0.5)
        Step(label .. " hit after switch " .. unit, Tick, frame, unit, 0.2)
        FinishTrail(frame.healthLossTrail)
    end
    world.S.secret = false
end

-- 2) The parts follow the values the bar was handed. The old value of a hit is
-- the previous tagged value (kept in Lua), and the range reaches every part.
Configure(target, "ember", "glow", "none")
Configure(raid, "ember", "glow", "none")
Step("values first apply", Apply)
world.S.secret = true
do
    local frame = world.single
    local bar, trail = frame.hpBar, frame.healthLossTrail
    Step("values prime", world.Prime, world, frame, "target")
    Step("values first", Tick, frame, "target", 0.8)
    FinishTrail(trail)
    local before = current[bar]
    Step("values second", Tick, frame, "target", 0.4)
    Soft(rawequal(Held(trail), before), "the lost part did not take the previous value the bar was handed")
    local _, maxValue = HeldRange(bar)
    local _, trailMax = HeldRange(trail)
    Soft(rawequal(trailMax, maxValue), "the lost part did not take the range the bar was handed")
    local _, gainMax = HeldRange(frame.healthGainFlash)
    Soft(rawequal(gainMax, maxValue), "the heal part did not take the range the bar was handed")
    -- From 12.2 the shown edge is refused, so the heal starts at the value the bar was last handed; before it the
    -- heal starts at the shown edge (LossFx StartGain).
    if world.core.Client.TaggedSecrets then
        Soft(rawequal(Held(frame.healthGainFlash), before), "the heal part did not start at the previous value")
    else
        Soft(Secrets.IsSecret(Held(frame.healthGainFlash)), "the heal part did not start at the shown edge")
    end
    FinishTrail(trail)
end
world.S.secret = false

-- 3) Out of combat a plain bar still seeds every part with its range and value.
for _, combo in ipairs({ { "chunked", "none", "none" }, { "drop", "ghost", "none" }, { "ember", "glow", "none" } }) do
    -- A bar that never held a secret: a new frame, plain values set while it
    -- has no style, then the style that binds the parts to it.
    Configure(target, "instant", "none", "none")
    UF.Config.Refresh()
    local fresh = env.CreateFrame("Button", "MSUF_target_plain_" .. combo[1], env.UIParent)
    fresh.MSUFUnitKey = "target"
    UF.AttachFrame(fresh, { scope = "single" })
    assert(UF.ApplySpec(fresh, UF.Config.GetSpec("target"), "MSUF_APPLY", true))
    local bar = fresh.hpBar
    Check(aspect[bar] == nil, "the fresh bar already holds the aspect")
    bar:SetMinMaxValues(0, 5000)
    bar:SetValue(3000)
    Configure(target, combo[1], combo[2], combo[3])
    UF.Config.Refresh()
    assert(UF.ApplySpec(fresh, UF.Config.GetSpec("target"), "MSUF_APPLY", true))
    local label = combo[1] .. "/" .. combo[2] .. " plain"
    local lo, hi = HeldRange(bar)
    local value = Held(bar)
    local function Seeded(part, name)
        if not part then return end
        local partLo, partHi = HeldRange(part)
        Check(partLo == lo and partHi == hi, label .. ": " .. name .. " did not take the plain range")
        Check(Held(part) == value, label .. ": " .. name .. " did not take the plain value")
    end
    Seeded(fresh.healthLossTrail, "the lost part")
    Seeded(fresh.healthGainFlash, "the heal part")
    Seeded(fresh.healthGhostBar, "the heal preview")
    local trail = fresh.healthLossTrail
    local chunk = trail and trail._msufFxChunk
    if chunk then
        local pieceLo, pieceHi = HeldRange(chunk._msufFxPiece)
        Check(pieceLo == lo and pieceHi == hi, label .. ": the falling piece did not take the plain range")
    end
    -- A hit on the plain bar keeps the plain old value in the lost part.
    bar:SetValue(3000)
    bar:SetValue(1000, SMOOTH)
    Check(Held(trail) == 3000, label .. ": the lost part lost the plain old value")
    FinishTrail(trail)
end

-- 3b) The Player power bar keeps a pool of loss copies (Power.Create); it shares
-- the chunked writers. Range and values reach every copy as handed.
do
    local player = env.CreateFrame("Button", "MSUF_player", env.UIParent)
    player.MSUFUnitKey = "player"
    local conf = db.player
    local function ApplyPlayer()
        UF.Config.Refresh()
        assert(UF.ApplySpec(player, UF.Config.GetSpec("player"), "MSUF_APPLY", true), "player apply failed")
    end
    conf.powerChunkedFill = true
    UF.AttachFrame(player, { scope = "single" })
    Step("power apply", ApplyPlayer)
    local bar = player.targetPowerBar
    local trail = bar._msufLossTrail
    local pool = trail and trail._msufLossTrailPool
    Check(pool and #pool > 1 and bar._msufChunkedLoss == true, "the Player power bar has no chunked pool")
    local maxPower, first, second = Secrets.New("number"), Secrets.New("number"), Secrets.New("number")
    Step("power range", bar.SetMinMaxValues, bar, 0, maxPower)
    Step("power first tick", bar.SetValue, bar, first, SMOOTH)
    Step("power second tick", bar.SetValue, bar, second, SMOOTH)
    Check(aspect[bar] == true, "the power bar took no secret, the model is idle")
    -- Every dense tick takes the next copy of the pool: the second tick's copy holds the first value.
    Soft(rawequal(Held(pool[2]), first), "a power loss copy did not take the previous value the bar was handed")
    for index = 1, #pool do
        local _, copyMax = HeldRange(pool[index])
        Soft(rawequal(copyMax, maxPower), "a power loss copy did not take the range the bar was handed")
    end
    conf.powerChunkedFill = false
    Step("power switch off", ApplyPlayer)
    conf.powerChunkedFill = true
    Step("power switch on", ApplyPlayer)
    Step("power tick after switch", bar.SetValue, bar, Secrets.New("number"), SMOOTH)
    conf.powerChunkedFill = nil

    -- Switched on after the bar was laid out, the new copies still sit right below it.
    for _, unit in ipairs({ "player", "target" }) do
        for _, detachedFirst in ipairs({ false, true }) do
            local frame = env.CreateFrame("Button", "MSUF_" .. unit .. "_late_" .. tostring(detachedFirst), env.UIParent)
            frame.MSUFUnitKey = unit
            frame:SetFrameLevel(20)
            UF.AttachFrame(frame, { scope = "single" })
            local function Layout(chunked, detached)
                local unitConf = db[unit]
                unitConf.powerChunkedFill, unitConf.powerBarDetached = chunked, detached
                UF.Config.Refresh()
                assert(UF.ApplySpec(frame, UF.Config.GetSpec(unit), "MSUF_APPLY", true), unit .. " apply failed")
            end
            local function BelowBar(when)
                local level = frame.targetPowerBar:GetFrameLevel()
                local late = frame.powerLossTrail
                for index, copy in ipairs(late._msufLossTrailPool or { late }) do
                    Check(copy:GetFrameLevel() == math.max(0, level - 1), ("%s: loss copy %d at level %s, the %s bar at %s")
                        :format(unit, index, copy:GetFrameLevel(), when, level))
                end
            end
            Layout(false, detachedFirst)
            Check(frame.powerLossTrail == nil, unit .. ": a bar without chunked loss built its copies")
            Layout(true, detachedFirst)
            BelowBar(detachedFirst and "detached" or "inline")
            Layout(true, not detachedFirst)
            BelowBar(detachedFirst and "attached again" or "newly detached")
            Layout(nil, nil)
        end
    end
end

-- 4) Edit Mode preview animation: the bars are stored on entry and restored on
-- exit; a bar that holds the aspect must restore without a refusal.
Configure(target, "chunked", "none", "none")
Step("preview apply", Apply)
world.S.secret = true
do
    local frame = world.single
    Step("preview prime", world.Prime, world, frame, "target")
    Step("preview hit", Tick, frame, "target", 0.6)
    world.S.secret = false
    Check(aspect[frame.hpBar] == true, "the preview bar took no secret, the model is idle")
    local PA = world.core.PreviewAnimation
    PA.enabled = true
    for tick = 1, 8 do
        PA.elapsed = tick * 0.05
        Step("preview animate", PA.ApplyUnitFrame, frame, 1, "target")
    end
    Check(frame._msufPreviewAnimUnitRestore ~= nil, "the preview kept no restore state")
    Step("preview restore", PA.SetEnabled, false)
    Check(frame._msufPreviewAnimUnitRestore == nil, "the preview did not restore the frame")
end

-- 5) Motion writes its sample range past the value writers' caches. However it ends, the bars of a live unit
-- with secret values get their own range and value back, not a small value in the sample's range.
do
    local PA = world.core.PreviewAnimation
    raid.powerBarEnabled, raid.powerHeight = true, 6
    raid.powerShowDamager = true
    Step("Motion apply", Apply)
    local BARS = { "hpBar", "targetPowerBar", "incomingHealBar", "absorbBar", "healAbsorbBar", "healthBackgroundBar" }
    local function Maximum(bar)
        local _, maximum = HeldRange(bar)
        return Secrets.IsSecret(maximum) and "secret" or maximum
    end
    world.S.secret, world.S.absorb, world.S.incoming = true, 0.2, 0.1
    local function MotionEnds(text)
        for _, pair in ipairs(FRAMES) do
            local frame, unit = world[pair[1]], pair[2]
            Step("Motion prime " .. unit, world.Prime, world, frame, unit)
            Step("Motion hit " .. unit, Tick, frame, unit, 0.6)
            Step("Motion power " .. unit, world.Fire, world, frame, unit, "UNIT_MAXPOWER", "MANA")
            local live = {}
            for _, field in ipairs(BARS) do
                Check(frame[field] ~= nil, unit .. ": no " .. field)
                live[field] = Maximum(frame[field])
            end
            for _, how in ipairs({ "by hand", "by combat" }) do
                local label = ("Motion ended %s, %s with %s text"):format(how, unit, text)
                Check(PA.SetEnabled(true, "page"), label .. ": Motion did not start")
                Step(label .. " animate", PA.ApplyUnitFrame, frame, 1, pair[1] == "group" and "raid" or unit)
                Check(Maximum(frame.hpBar) ~= live.hpBar and Maximum(frame.targetPowerBar) ~= live.targetPowerBar,
                    label .. ": Motion painted no sample range, the model is idle")
                local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua", { strict = true })
                if how == "by hand" then Step(label, PA.SetEnabled, false) else Step(label, world.h.world.EnterCombat, world.h.world) end
                for _, misuse in ipairs(stop()) do Soft(false, label .. ": secret tested or compared at " .. misuse) end
                for _, field in ipairs(BARS) do
                    local bar = frame[field]
                    Soft(Maximum(bar) == live[field], ("%s: %s holds the range 0 to %s, live it was 0 to %s"):format(
                        label, field, tostring(Maximum(bar)), tostring(live[field])))
                    Soft(Secrets.IsSecret(Held(bar)), label .. ": " .. field .. " keeps the sample's value")
                end
                if how == "by combat" then world.h.world:LeaveCombat() end
            end
        end
    end
    MotionEnds("percent")
    -- Current and maximum as text put both bars on absolute values: the writers keep the secret maximum.
    for _, conf in ipairs({ target, raid }) do
        conf.showHP, conf.showHPText, conf.showPower, conf.showPowerText = true, true, true, true
        conf.textRight, conf.powerTextRight = "CURMAX", "CURMAX"
    end
    Step("Motion absolute apply", Apply)
    MotionEnds("current and maximum")
    Check(Secrets.IsSecret(world.single.hpBar._msufHealthMax) and Secrets.IsSecret(world.single.targetPowerBar._msufPowerMax),
        "the target kept no secret maximum, the model is idle")
    world.S.secret, world.S.absorb, world.S.incoming = false, 0, 0
end

Check(#failures == 0, #failures .. " refused or failed site(s):\n  " .. table.concat(failures, "\n  "))
print(("statusbar_secret_tag_smoke: %s %d checks passed"):format(flavor, checks))
