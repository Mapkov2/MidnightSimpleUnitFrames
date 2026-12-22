-- The shield of a unit whose health and absorb are protected values, read back
-- through opaque numbers that only this test can resolve.
-- Usage: lua uf_prediction_shield_smoke.lua <repoRoot> <flavor>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local MAX, SHIELD = World.MAX_HEALTH, 30000

local w
local payload, alphaReads, hostile = {}, 0, false
local function Opaque(number)
    local value = w.Secrets.New(type(number))
    payload[value] = number
    return value
end

w = World.New(root, flavor, { beforeFile = function(path, env)
    if not path:find("MSUF_UF_Elements_Prediction.lua", 1, true) then return end
    env.UnitCanAttack = function() return hostile end
    env.Enum.PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } -- a hostile target checks its range on Forever
    -- The client clamps the shield to the missing health.
    local newCalculator = env.CreateUnitHealPredictionCalculator
    env.CreateUnitHealPredictionCalculator = function()
        local calculator = newCalculator()
        local read = calculator.GetDamageAbsorbs
        function calculator:GetDamageAbsorbs()
            if not (w and w.S.secret) then return read(self) end
            local missing = math.floor((1 - w.S.pct) * MAX + 0.5)
            return Opaque(math.min(w.S.absorb * MAX, missing)), Opaque(w.S.absorb * MAX > missing)
        end
        return calculator
    end
    local percent = env.UnitHealthPercent
    env.UnitHealthPercent = function(unit, predicted, curve)
        if not (w and w.S.secret and curve) then return percent(unit, predicted, curve) end
        alphaReads = alphaReads + 1
        return Opaque(curve:Evaluate(w.S.pct))
    end
end })
local UF, S, frame = w.UF, w.S, w.single
local ANCHOR = UF.Shared.ABSORB_ANCHOR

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

-- The bright edge of a shield larger than the missing health has the opacity of its shield, also after a health change.
-- What the player sees is the product up to the unit frame; the client resolves what the addon may not read.
local shown, methods = {}, w.h.widgets.Methods
local function Resolve(value) if w.Secrets.IsSecret(value) then return payload[value] end return value end
function methods:SetAlpha(alpha) self.alpha, shown[self] = alpha, Resolve(alpha) end
function methods:SetAlphaFromBoolean(value, whenTrue, whenFalse)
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
print("PASS uf_prediction_shield_smoke " .. flavor)
