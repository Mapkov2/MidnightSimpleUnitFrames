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
    local value = w.Secrets.New("number")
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
            return Opaque(math.min(w.S.absorb * MAX, missing)), w.Secrets.New("boolean")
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
print("PASS uf_prediction_shield_smoke " .. flavor)
