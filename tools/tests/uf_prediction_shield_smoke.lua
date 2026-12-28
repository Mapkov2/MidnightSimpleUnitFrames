-- The shield of a unit whose health and absorb are protected values, read back
-- through opaque numbers that only this test can resolve.
-- Usage: lua uf_prediction_shield_smoke.lua <repoRoot> <flavor> [legacy]
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local MAX, SHIELD = World.MAX_HEALTH, 30000

local w, directHealer, detailHealer
local payload, alphaReads, hostile = {}, 0, false
-- PTR 12.2 build 71601. Only the simulator can resolve these values.
local caps = flavor == "Mainline" and arg[3] ~= "legacy" and { Scalar = 2, Toggle = 16, Color = 32 }
local tags, allowToggle, allowPercent = {}, true, true
local function Opaque(number, cap)
    local value = w.Secrets.New(type(number))
    payload[value], tags[value] = number, cap
    return value
end

w = World.New(root, flavor, { beforeFile = function(path, env)
    if caps and path:find("Game/Shared/Initialize.lua", 1, true) then
        env.GetBuildInfo = function() return "12.2.0", "71601", "", 120200 end
        env.Enum.SecretCapability = caps
        env.hasallsecretcaps = function(value, cap) return tags[value] == cap end
        local readPercent = env.UnitHealthPercent
        env.UnitHealthPercent = function(unit, predicted, curve)
            local value = readPercent(unit, predicted, curve)
            if w and w.S.secret then
                local sample = w.S.predicted or w.S.pct
                payload[value] = curve and curve:Evaluate(sample) or sample
                if allowPercent or curve ~= env.CurveConstants.ScaleTo100 then tags[value] = caps.Scalar end
            end
            return value
        end
        -- Use separate numeric curves for the RGB channels. The shared
        -- client converts a scalar to an alpha through its linear ramp.
        env.C_CurveUtil.CreateColorCurve = function()
            local r, g, b = World.NewCurve(), World.NewCurve(), World.NewCurve()
            return {
                AddPoint = function(_, x, c)
                    r:AddPoint(x, c.r); g:AddPoint(x, c.g); b:AddPoint(x, c.b)
                end,
                Evaluate = function(_, x)
                    if not env.issecretvalue(x) then return env.CreateColor(r:Evaluate(x), g:Evaluate(x), b:Evaluate(x), 1) end
                    local sample = payload[x] or w.S.pct
                    return { r = Opaque(r:Evaluate(sample), caps.Color), g = Opaque(g:Evaluate(sample), caps.Color),
                        b = Opaque(b:Evaluate(sample), caps.Color) }
                end,
            }
        end
    end
    if not path:find("MSUF_UF_Elements_Prediction.lua", 1, true) then return end
    env.UnitCanAttack = function() return hostile end
    env.Enum.PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } -- a hostile target checks its range on Forever
    local incoming, detailed = env.UnitGetIncomingHeals, env.UnitGetDetailedHealPrediction
    env.UnitGetIncomingHeals = function(unit, ...)
        directHealer = select(1, ...)
        return incoming(unit, ...)
    end
    env.UnitGetDetailedHealPrediction = function(unit, healer, calc)
        detailHealer = healer
        return detailed(unit, healer, calc)
    end
    -- The client clamps the shield to the missing health.
    local newCalculator = env.CreateUnitHealPredictionCalculator
    env.CreateUnitHealPredictionCalculator = function()
        local calculator = newCalculator()
        local read = calculator.GetDamageAbsorbs
        function calculator:GetDamageAbsorbs()
            if not (w and w.S.secret) then return read(self) end
            local missing = math.floor((1 - w.S.pct) * MAX + 0.5)
            if self.mode == env.Enum.UnitDamageAbsorbClampMode.MissingHealth then
                missing = math.max(0, missing - w.S.incoming * MAX)
            end
            return Opaque(math.min(w.S.absorb * MAX, missing), caps and caps.Scalar),
                Opaque(w.S.absorb * MAX > missing, caps and allowToggle and caps.Toggle)
        end
        return calculator
    end
    local percent = env.UnitHealthPercent
    env.UnitHealthPercent = function(unit, predicted, curve)
        if not (w and w.S.secret and curve) then return percent(unit, predicted, curve) end
        alphaReads = alphaReads + 1
        return Opaque(curve:Evaluate(w.S.pct), caps and caps.Scalar)
    end
end })
local UF, S, frame = w.UF, w.S, w.single
local ANCHOR = UF.Shared.ABSORB_ANCHOR
if caps then assert(w.core.Client.SecretCaps == caps, "missing 12.2 capability client") end

local function Check(condition, message) if not condition then error(flavor .. ": " .. message, 2) end end

local function Configure(settings, percent)
    local general = UF.Config.GetDB().general
    general.enableAbsorbBar, general.healPredEnabled = true, true
    for key, value in pairs(settings) do general[key] = value end
    S.secret, S.absorb, S.incoming, S.pct = true, SHIELD / MAX, 0.1, percent
    UF.Config.Refresh()
    UF.ApplySpec(frame, UF.Config.GetSpec("target"), "MSUF_APPLY", true)
    w:Prime(frame, "target")
end

local shield = frame.absorbBar
local shieldAmount, shieldWrites = nil, 0
local setShield = shield.SetValue
shield.SetValue = function(self, value, ...)
    shieldAmount, shieldWrites = payload[value], shieldWrites + 1
    return setShield(self, value, ...)
end

-- Frame reuse, protected values and disabled settings must not start a new flash.
do
    Configure({ absorbAnchorMode = ANCHOR.LEFT, fullHealthAbsorbStripe = false, overAbsorbOverlay = false }, .5)
    local fill = shield:GetStatusBarTexture()
    local create, alpha = fill.CreateAnimationGroup, fill.GetAlpha
    local plays, impact = 0, 0
    fill.GetAlpha = function() return .8 end
    fill.CreateAnimationGroup = function()
        local fade = {}
        function fade:SetDuration(value) assert(value == .24) end
        function fade:SetSmoothing(value) assert(value == "OUT") end
        function fade:SetFromAlpha(value) assert(math.abs(value - .28) < .001) end
        function fade:SetToAlpha(value) assert(value == .8) end
        return { CreateAnimation = function() return fade end, Stop = function() end,
            Play = function() plays = plays + 1 end }
    end
    local function Shield(value, secret)
        S.absorb, S.secret = value, secret
        w:Fire(frame, "target", "UNIT_ABSORB_AMOUNT_CHANGED")
    end
    frame._msufShieldPulse = true
    Shield(.1, false)
    Shield(.25, false)
    Check(plays == 1, "readable shield gain did not pulse exactly once: " .. plays)
    Shield(.25, false)
    Shield(.5, true)
    Shield(.6, false)
    Check(plays == 1, "repeat or protected shield retriggered a flash")
    S.absorb = .8
    w:Fire(frame, nil, "PLAYER_TARGET_CHANGED")
    Check(plays == 1, "new target inherited the previous shield amount")
    frame._msufShieldPulse = nil
    Shield(.9, false)
    Check(plays == 1, "disabled shield pulse played")
    fill.CreateAnimationGroup, fill.GetAlpha = create, alpha
    frame._msufShieldIntro, frame._msufShieldFade, frame._msufShieldFill = nil, nil, nil

    local common, maximum = w.core.UFBarTextCommon, 100
    local bar = { _msufImpactThreshold = .1, _msufShownValue = 100, _msufNativeSetValue = function() end,
        GetMinMaxValues = function() return 0, maximum end,
        _msufImpactLight = { pulse = { Stop = function() end, Play = function() impact = impact + 1 end } } }
    local function Paint(v) common.LossFxSetValue(bar, v, common.SMOOTH_INTERP) end
    Paint(91)
    Check(impact == 0, "minor damage started an impact")
    Paint(81)
    Check(impact == 1, "threshold did not start an impact")
    Paint(81)
    Paint(Opaque(50))
    Paint(40)
    maximum = Opaque(100)
    Paint(20)
    maximum, bar._msufShownUnknown = 100, true
    Paint(10)
    bar._msufImpactThreshold = nil
    Paint(0)
    Check(impact == 1, "repeated, protected, rebound or disabled impact played")
end


-- Reapply the same frame across both healer scopes, including the mixed clamp.
for _, all in ipairs({ false, true, false }) do
    directHealer, detailHealer = "unread", "unread"
    Configure({ healPredAllHealers = all, healPredAnchorMode = ANCHOR.LEFT, absorbAnchorMode = ANCHOR.FOLLOW_HP,
        fullHealthAbsorbStripe = false, overAbsorbOverlay = true }, .8)
    local expected = not all and "player" or nil
    Check(directHealer == expected and detailHealer == expected, "different healer scopes on shield refresh")
    detailHealer = "unread"
    w:Fire(frame, "target", "UNIT_HEALTH")
    Check(detailHealer == expected, "health update retained the previous healer scope")
end

-- A new target keeps the token "target": the full-health stripe must follow the new unit's health.
Configure({ healPredAnchorMode = ANCHOR.RIGHT, absorbAnchorMode = ANCHOR.RIGHT,
    fullHealthAbsorbStripe = true, overAbsorbOverlay = false }, 1)
local stripe = frame.overAbsorbGlowBar
local stripeAlpha
local setAlpha = stripe.SetAlpha
stripe.SetAlpha = function(self, value, ...) stripeAlpha = payload[value] return setAlpha(self, value, ...) end
for _, percent in ipairs({ 0.5, 1 }) do
    S.pct = percent
    w:Fire(frame, nil, "PLAYER_TARGET_CHANGED")
    Check(stripeAlpha == (percent == 1 and 1 or 0),
        "the stripe of the previous target stayed on a new one at " .. percent * 100 .. " % health")
end
w.core.ExportPublic("MSUF_GF_PredictionSync", true)
alphaReads, shieldWrites = 0, 0
w:Fire(frame, "target", "UNIT_ABSORB_AMOUNT_CHANGED")
w.core.ExportPublic("MSUF_GF_PredictionSync", nil)
Check(shieldWrites == 1 and alphaReads == 0, "a shield change on the same target read the stripe opacity again")

-- A new shield anchor changes which function a health change runs, but not the frame's events.
for _, anchor in ipairs({ ANCHOR.RIGHT, ANCHOR.FOLLOW_HP }) do
    Configure({ healPredAnchorMode = ANCHOR.LEFT, absorbAnchorMode = anchor,
        fullHealthAbsorbStripe = false, overAbsorbOverlay = true }, 1)
end
Check(shieldAmount == 0, "a full unit has no room for a shield that follows health")
S.pct = 0.5
w:Fire(frame, "target", "UNIT_HEALTH")
Check(shieldAmount == SHIELD, "the shield ignored health after its anchor changed")

-- A hostile first target never writes the overlay holder, so its initial zero must not gate Follow HP.
hostile = true
frame.overAbsorbGlowBar._msufOverAbsorbValue = 0
frame.overAbsorbGlowBar._msufOverAbsorbValuePlain = true
Configure({ healPredAnchorMode = ANCHOR.LEFT, absorbAnchorMode = ANCHOR.FOLLOW_HP,
    fullHealthAbsorbStripe = false, overAbsorbOverlay = true }, 1)
Check(shieldAmount == 0 and not frame.overAbsorbGlowBar:IsShown(), "hostile full target did not start at zero shield without glow")
S.pct = 0.5
w:Fire(frame, "target", "UNIT_HEALTH")
Check(shieldAmount == SHIELD and not frame.overAbsorbGlowBar:IsShown(),
    "hostile target kept empty shield after health drop: " .. tostring(shieldAmount))
hostile = false

-- Follow HP shields chain to incoming heals only when incoming heals also follow HP.
local hpTex = frame.hpBar:GetStatusBarTexture()
local healTex = frame.incomingHealBar:GetStatusBarTexture()
for _, healMode in ipairs({ ANCHOR.RIGHT, ANCHOR.LEFT }) do
    for _, absorbMode in ipairs({ ANCHOR.FOLLOW_HP, ANCHOR.FOLLOW_HP_OVERFLOW }) do
        Configure({ healPredAnchorMode = healMode, absorbAnchorMode = absorbMode,
            fullHealthAbsorbStripe = false, overAbsorbOverlay = false }, 0.5)
        local _, rel = shield:GetPoint(1)
        Check(rel == hpTex, "independent heal mode " .. healMode .. " displaced Follow HP shield on full update")
        w:Fire(frame, "target", "UNIT_HEALTH")
        _, rel = shield:GetPoint(1)
        Check(rel == hpTex, "independent heal mode " .. healMode .. " displaced Follow HP shield on health tick")
    end
end
Configure({ healPredAnchorMode = ANCHOR.FOLLOW_HP, absorbAnchorMode = ANCHOR.FOLLOW_HP,
    fullHealthAbsorbStripe = false, overAbsorbOverlay = false }, 0.5)
local _, followRel = shield:GetPoint(1)
Check(followRel == healTex, "follow/follow shield did not chain to incoming heal bar")
w.core.ExportPublic("MSUF_GF_PredictionSync", true)
S.secret = false
for _, amount in ipairs({ 0, .1 }) do
    S.incoming = amount
    w:Fire(frame, "target", "UNIT_HEAL_PREDICTION")
    local _, anchor = shield:GetPoint(1)
    Check(anchor == (amount == 0 and hpTex or healTex), "a heal-only update lost the shield anchor")
end
-- Offline hides every bar at once, also when the health colour has read the connection first, and reads no amounts.
local general = UF.Config.GetDB().general
local barMode = general.barMode
for _, mode in ipairs({ "class", "unified" }) do
    general.barMode = mode
    Configure({ absorbAnchorMode = ANCHOR.RIGHT }, S.pct)
    S.secret, S.connected = false, true
    w:Prime(frame, "target")
    Check(shield:IsShown() and frame.incomingHealBar:IsShown(), mode .. ": an online unit shows no shield or heal")
    S.connected = false
    w:StartCounting()
    w:Fire(frame, "target", "UNIT_CONNECTION", false)
    local calls = w:StopCounting()
    Check(not shield:IsShown() and not frame.incomingHealBar:IsShown() and not frame.overAbsorbGlowBar:IsShown(),
        mode .. ": an offline unit kept its shield or heal")
    Check(not calls.UnitGetTotalAbsorbs and not calls.UnitGetIncomingHeals, mode .. ": an offline unit's amounts were read")
    S.connected = true
    w:Fire(frame, "target", "UNIT_CONNECTION", true)
    Check(shield:IsShown() and frame.incomingHealBar:IsShown(), mode .. ": the shield or heal did not return")
end
general.barMode = barMode
w.core.ExportPublic("MSUF_GF_PredictionSync", nil)

-- The bright edge of a shield larger than the missing health has the opacity of its shield, also after a health change.
-- What the player sees is the product up to the unit frame; the client resolves what the addon may not read.
local shown, methods = {}, w.h.widgets.Methods
local function Resolve(value) if w.Secrets.IsSecret(value) then return payload[value] end return value end
function methods:SetAlpha(alpha) self.alpha, shown[self] = alpha, Resolve(alpha) end
function methods:SetAlphaFromBoolean(value, whenTrue, whenFalse)
    if caps and (self == frame.overAbsorbGlow or self == w.group.overAbsorbGlow) then
        assert(not w.Secrets.IsSecret(value) or tags[value] == caps.Toggle, "untagged secret boolean reached glow")
        assert(not w.Secrets.IsSecret(whenTrue) or tags[whenTrue] == caps.Color, "secret scalar reached glow alpha")
    end
    if Resolve(value) then shown[self] = Resolve(whenTrue) else shown[self] = Resolve(whenFalse) end
end
stripe.SetAlpha = nil
local function Seen(region)
    local alpha = 1
    while region ~= frame do
        if not region:IsShown() then return 0 end
        alpha, region = alpha * (shown[region] or 1), region:GetParent()
    end
    return alpha
end
local function DrainPrediction()
    for _, widget in ipairs(w.h.widgets.frames) do
        local update = widget.scripts and widget.scripts.OnUpdate
        if update and debug.getinfo(update, "S").source:find("MSUF_UF_Prediction_Queue.lua", 1, true) then
            assert(widget:IsShown())
            update(widget, 1 / 60)
            return widget
        end
    end
    error("missing prediction driver")
end

-- At 60% health and 30% shield, the heal alone crosses the overflow threshold.
-- Only the new heal is secret. A later shield event with identical amounts is the control.
for _, case in ipairs({
    { combat = true, heal = .05, edge = 0 },
    { combat = true, heal = .2, edge = 1 },
    { combat = false, heal = .2, edge = 1 },
}) do
    Configure({ healPredAnchorMode = ANCHOR.FOLLOW_HP, absorbAnchorMode = ANCHOR.RIGHT,
        healAbsorbEnabled = true, fullHealthAbsorbStripe = false, overAbsorbOverlay = true }, .6)
    S.secret, S.incoming = false, 0
    w:Prime(frame, "target")
    w:Fire(frame, "target", "UNIT_HEALTH")
    Check(Seen(frame.overAbsorbGlow) == 0, "edge lit before the restriction change")
    if case.combat then w.h:EnterCombat() end
    local stop = w.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua",
        { strict = true })
    S.secret, S.incoming, shieldWrites = true, case.heal, 0
    w:StartCounting()
    w:Fire(frame, "target", "UNIT_HEAL_PREDICTION")
    DrainPrediction()
    local calls = w:StopCounting()
    local edge = Seen(frame.overAbsorbGlow)
    Check(w.Secrets.IsSecret(frame._msufPredictionIncoming) and not w.Secrets.IsSecret(frame._msufPredictionAbsorb),
        "expected a protected heal with a previously public shield")
    Check(shieldWrites == 0, "heal rewrote the cached shield")
    w:Fire(frame, "target", "UNIT_ABSORB_AMOUNT_CHANGED")
    DrainPrediction()
    Check(Seen(frame.overAbsorbGlow) == case.edge, "same amounts failed the shield control")
    local violations = stop()
    Check(#violations == 0, table.concat(violations, "\n"))
    if case.combat then w.h:LeaveCombat() end
    local label = "protected heal " .. case.heal .. " with public caches, combat=" .. tostring(case.combat)
    Check(edge == case.edge, "wrong edge on " .. label)
    Check(calls.UnitGetDetailedHealPrediction == 1 and not calls.UnitGetTotalAbsorbs, "wrong clamp count on " .. label)
end

for _, secret in ipairs({ false, true }) do
    for _, anchor in ipairs({ ANCHOR.FOLLOW_HP, ANCHOR.RIGHT, ANCHOR.LEFT, ANCHOR.REVERSE_FROM_MAX }) do
        Configure({ healPredAnchorMode = ANCHOR.FOLLOW_HP, absorbAnchorMode = anchor,
            healAbsorbEnabled = true, fullHealthAbsorbStripe = false, overAbsorbOverlay = true }, .6)
        S.secret, S.incoming = secret, 0
        w:Prime(frame, "target")
        w:Fire(frame, "target", "UNIT_HEALTH")
        Check(Seen(frame.overAbsorbGlow) == 0, "edge lit before the heal")
        local stop
        if secret then
            w.h:EnterCombat()
            stop = w.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua",
                { strict = true })
        end
        for step, mask in ipairs({ 1, 1, 3, 5, 1, 5 }) do
            S.incoming = .2 - S.incoming
            shieldWrites = 0
            w:StartCounting()
            w:Fire(frame, "target", "UNIT_HEAL_PREDICTION")
            if mask == 3 then w:Fire(frame, "target", "UNIT_ABSORB_AMOUNT_CHANGED") end
            if secret and step == 6 then
                w:Fire(frame, "target", "UNIT_HEALTH")
                Check(frame._msufPredictionGlowDeferred, "missing deferred edge")
            end
            if mask == 5 then w:Fire(frame, "target", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED") end
            Check(frame._msufPredictionDirtyMask == mask, "wrong prediction mask")
            local driver = DrainPrediction()
            local calls = w:StopCounting()
            local label = "anchor " .. anchor .. ", mask " .. mask .. ", heal " .. S.incoming
            Check(Seen(frame.overAbsorbGlow) == (S.incoming > 0 and 1 or 0), "stale edge on " .. label)
            Check(not driver:IsShown() and not frame._msufPredictionGlowDeferred, "unfinished " .. label)
            Check((calls.UnitGetDetailedHealPrediction or 0) == (secret and 1 or 0), "wrong clamp count on " .. label)
            if mask ~= 3 and anchor ~= ANCHOR.FOLLOW_HP then
                Check(not calls.UnitGetTotalAbsorbs and shieldWrites == 0, "fixed shield repainted on " .. label)
            end
        end
        if stop then
            local violations = stop()
            Check(#violations == 0, table.concat(violations, "\n"))
            w.h:LeaveCombat()
        end
    end
end

Check(#w.h.violations == 0, "protected write during a heal")
for _, enemy in ipairs({ true, false }) do
    hostile = enemy
    Configure({ absorbAnchorMode = ANCHOR.RIGHT, overAbsorbOverlay = enemy, fullHealthAbsorbStripe = not enemy }, .6)
    S.incoming, shieldWrites = .2, 0
    w:StartCounting()
    w:Fire(frame, "target", "UNIT_HEAL_PREDICTION")
    DrainPrediction()
    local calls = w:StopCounting()
    Check(not calls.UnitGetDetailedHealPrediction and shieldWrites == 0 and Seen(frame.overAbsorbGlow) == 0,
        "an inactive overlay reacted to a heal")
end

local conf = UF.Config.GetUnitDB("target")
conf.rangeFadeEnabled, conf.rangeFadeLayerMode = true, "health"
frame._msufRangeOutAlpha = 0.4
local function Glow(label, want)
    for _, percent in ipairs({ false, S.pct == 1 and 1 or 0.85 }) do
        if percent then
            S.pct = percent
            w:Fire(frame, "target", "UNIT_HEALTH")
        end
        local glow, fill = Seen(frame.overAbsorbGlow), Seen(shield:GetStatusBarTexture())
        Check(math.abs(glow - want) < 1e-6 and math.abs(fill - want) < 1e-6, ("%s%s: shield edge %g and shield %g, not %g"):format(
            label, percent and ", health change" or "", glow, fill, want))
    end
end
for _, case in ipairs({ { overlay = true, percent = 0.9 }, { overlay = false, percent = 1 } }) do
    local name = case.overlay and "overflow edge" or "full health stripe"
    local function Opacity(health, visible)
        conf.hpBarAlpha, conf.alphaExcludePredictionBars = health, visible
        Configure({ healPredAnchorMode = ANCHOR.RIGHT, absorbAnchorMode = ANCHOR.RIGHT,
            fullHealthAbsorbStripe = not case.overlay, overAbsorbOverlay = case.overlay }, case.percent)
    end
    Opacity(1, false)
    Glow(name .. " at 100 %", 1)
    Opacity(0.5, false)
    Glow(name .. " at 50 %", 0.5)
    UF.ApplyRangeModifier(frame, 0.4)
    Glow(name .. " at 50 % out of range", 0.2)
    UF.ApplyRangeModifier(frame, 1)
    Glow(name .. " back in range", 0.5)
    for _, inside in ipairs({ false, true }) do
        UF.ApplyRangeBoolean(frame, Opaque(inside), true, true)
        Glow(name .. " protected range " .. tostring(inside), inside and 0.5 or 0.2)
    end
    UF.ApplyRangeModifier(frame, 1)
    Opacity(0.5, true)
    Glow(name .. " with absorbs kept visible", 1)
end
if caps then
    local stop = w.Secrets.Watch({
        root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua",
        root .. "/MidnightSimpleUnitFrames/Runtime/MSUF_BarBackgroundRuntime.lua",
    }, { strict = true })
    Configure({ healPredAnchorMode = ANCHOR.RIGHT, absorbAnchorMode = ANCHOR.RIGHT,
        overAbsorbOverlay = true, fullHealthAbsorbStripe = false }, .5)
    Check(Seen(frame.overAbsorbGlow) == 0, "ordinary shield lit the overflow edge")
    S.pct = .9
    for _, allowed in ipairs({ true, false, true }) do
        allowToggle = allowed
        w:Fire(frame, "target", "UNIT_HEALTH")
        Check(Seen(frame.overAbsorbGlow) == (allowed and 1 or 0), "12.2 overflow permission transition")
    end
    Configure({ healPredAnchorMode = ANCHOR.RIGHT, absorbAnchorMode = ANCHOR.RIGHT,
        healAbsorbEnabled = true, overAbsorbOverlay = true, fullHealthAbsorbStripe = true }, .9)
    for _, mask in ipairs({ 1, 5 }) do
        for _, allowed in ipairs({ false, true }) do
            allowToggle, shieldWrites = allowed, 0
            w:StartCounting()
            for _, value in ipairs({ 0, .05, .2 }) do
                S.incoming = value
                w:Fire(frame, "target", "UNIT_HEAL_PREDICTION")
            end
            if mask == 5 then w:Fire(frame, "target", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED") end
            Check(frame._msufPredictionDirtyMask == mask, "wrong combined edge mask")
            DrainPrediction()
            local calls = w:StopCounting()
            Check(calls.UnitGetDetailedHealPrediction == 1, "expected one native decision with both edges, mask " .. mask
                .. ", Toggle " .. tostring(allowed) .. ", got " .. tostring(calls.UnitGetDetailedHealPrediction))
            Check(Seen(frame.overAbsorbGlow) == (allowed and 1 or 0), "12.2 combined edge permission transition")
            Check(not calls.UnitGetTotalAbsorbs and shieldWrites == 0, "combined edge repainted a fixed shield")
        end
    end
    -- Actual raid routing, with MAXHEALTH between enqueue and the native drain.
    local raid = w.group
    w.h:EnterCombat()
    w:Prime(raid, "raid1")
    -- The bar and its gradient use predicted health. The calculator can see
    -- a different value. Losing Scalar must fall back to the unit reader.
    for _, allowed in ipairs({ true, false, true }) do
        allowPercent = allowed
        for _, percent in ipairs({ 0, .17, .5, .82, 1 }) do
            S.predicted = percent
            w:StartCounting()
            w:Fire(raid, "raid1", "UNIT_HEALTH")
            local calls = w:StopCounting()
            local r, g, b = raid._msufHealthGradientChannels.ReadUnit("raid1")
            local bg = raid.hpBarBG
            Check(tags[bg.vr] == caps.Color and tags[bg.vg] == caps.Color and tags[bg.vb] == caps.Color,
                "gradient lost its native color capabilities")
            Check(math.abs(payload[bg.vr] - payload[r]) < 1e-8 and math.abs(payload[bg.vg] - payload[g]) < 1e-8
                and math.abs(payload[bg.vb] - payload[b]) < 1e-8, "protected gradient changed at " .. percent)
            -- This fixture counts the glow's separate step through alphaReads.
            Check(calls.UnitHealthPercent == (allowed and 2 or 3), "unexpected gradient health reads: " .. tostring(calls.UnitHealthPercent))
        end
    end
    S.predicted = nil
    for _, allowed in ipairs({ true, false, true }) do
        allowToggle = allowed
        w:StartCounting()
        w:Fire(raid, "raid1", "UNIT_ABSORB_AMOUNT_CHANGED")
        w:Fire(raid, "raid1", "UNIT_MAXHEALTH")
        local driver = DrainPrediction()
        local calls = w:StopCounting()
        Check(calls.UnitGetTotalAbsorbs == 2 and calls.UnitGetDetailedHealPrediction == 1, "wrong 12.2 raid refresh count")
        Check(raid.overAbsorbGlowBar:IsShown() == allowed and raid.absorbBar:IsShown()
            and not raid._msufPredictionGlowDeferred and not driver:IsShown(), "stale raid glow or missing shield")
    end
    w.h:LeaveCombat()
    Check(#w.h.violations == 0, "protected write")
    local violations = stop()
    Check(#violations == 0, table.concat(violations, "\n"))
end
print("PASS uf_prediction_shield_smoke " .. flavor)
