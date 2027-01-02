--- UnitFrames/Engine/Elements/MSUF_UF_Elements_Prediction.lua
--- Heal/absorb prediction element for unitframes.

local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_UF_Elements_Prediction.lua")

local UF = MSUF.UF
-- Cold lifecycle and texture providers, kept in one table (main-chunk local ceiling).
local Providers = {
  EventBusRegister = MSUF.Require("MSUF_EventBus_Register", "MSUF_UF_Elements_Prediction.lua"),
  EventBusUnregister = MSUF.Require("MSUF_EventBus_Unregister", "MSUF_UF_Elements_Prediction.lua"),
  ScheduleOnce = MSUF.Require("MSUF_ScheduleOnce", "MSUF_UF_Elements_Prediction.lua"),
  ResolveStatusbarTextureKey = MSUF.Optional("MSUF_ResolveStatusbarTextureKey"),
}

-- Bind mandatory factories once; report both the consumer and received shape.
function Providers.RequireFactory(key)
  local factories = MSUF.UFModuleFactories
  local factory = factories[key]
  local kind = type(factory)
  assert(kind == "function", "Elements/MSUF_UF_Elements_Prediction.lua: required UF provider " .. key .. " (expected function, got " .. kind .. ")")
  return factory
end
local CreateFrame = CreateFrame
local UnitExists = UnitExists
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local HealthStep = MSUF.Client.SecretCaps and UnitHealthPercent
local UnitHealthPercent = MSUF.Client.HealthAlpha or UnitHealthPercent
local caps, hasCaps = MSUF.Client.SecretCaps, MSUF.Client.HasSecretCaps
local function NoPrediction() return nil end
local UnitGetIncomingHeals = UnitGetIncomingHeals or NoPrediction
local UnitGetTotalAbsorbs = UnitGetTotalAbsorbs
local UnitGetTotalHealAbsorbs = UnitGetTotalHealAbsorbs
local CreateUnitHealPredictionCalculator = CreateUnitHealPredictionCalculator
local UnitGetDetailedHealPrediction = UnitGetDetailedHealPrediction
local UnitCanAttack = UnitCanAttack
local InCombatLockdown = InCombatLockdown
local tonumber = tonumber
local type = type
local CurveAPI = C_CurveUtil
local LuaCurveType = Enum and Enum.LuaCurveType
local ReadUnitExistsCached = UF.ReadUnitExistsCached
local ReadConnectedCached = UF.ReadConnectedCached
-- The saved overlay anchor modes (MSUF_UF_Shared.lua). The layout, clip and update
-- paths compare the follow modes per event, so those two are plain upvalues.
local ABSORB_ANCHOR = UF.Shared.ABSORB_ANCHOR
local FOLLOW_HP, FOLLOW_HP_OVERFLOW = ABSORB_ANCHOR.FOLLOW_HP, ABSORB_ANCHOR.FOLLOW_HP_OVERFLOW
local Layout = Providers.RequireFactory("PredictionLayout")(PixelLayoutRegion)
local NormalizeAnchorMode = Layout.NormalizeAnchorMode
local ReverseForMode = Layout.ReverseForMode
local StatusTexture = Layout.StatusTexture
local VisibleFollowBar = Layout.VisibleFollowBar
local InvalidateHpGeometry = Layout.InvalidateHpGeometry
local EnsureHpGeometryHook = Layout.EnsureHpGeometryHook
local LayoutBar = Layout.LayoutBar
local PredictionLayoutCurrent = Layout.PredictionLayoutCurrent
local LayoutBarIfNeeded = Layout.LayoutBarIfNeeded
local LayoutHealAbsorbBar = Layout.LayoutHealAbsorbBar
local Plans = Providers.RequireFactory("PredictionPlans")(NormalizeAnchorMode)
local EMPTY_EVENTS = Plans.EMPTY_EVENTS
local PREDICTION_DATA_EVENT_BITS = Plans.PREDICTION_DATA_EVENT_BITS
local PREDICTION_DIRTY_PLAN_KEYS = Plans.PREDICTION_DIRTY_PLAN_KEYS
local PREDICTION_EVENTS = Plans.PREDICTION_EVENTS
local PREDICTION_HEALTH_EVENTS = Plans.PREDICTION_HEALTH_EVENTS
local PREDICTION_EVENTS_PLAYER = Plans.PREDICTION_EVENTS_PLAYER
local PREDICTION_HEALTH_EVENTS_PLAYER = Plans.PREDICTION_HEALTH_EVENTS_PLAYER
local PREDICTION_EVENTS_DEPENDENT = Plans.PREDICTION_EVENTS_DEPENDENT
local PREDICTION_HEALTH_EVENTS_DEPENDENT = Plans.PREDICTION_HEALTH_EVENTS_DEPENDENT
local GROUP_LIFECYCLE_EVENTS = Plans.GROUP_LIFECYCLE_EVENTS
local PLAN_REFRESH_HEAL = Plans.PLAN_REFRESH_HEAL
local PLAN_REFRESH_ABSORB = Plans.PLAN_REFRESH_ABSORB
local PLAN_REFRESH_HEAL_ABSORB = Plans.PLAN_REFRESH_HEAL_ABSORB
local PLAN_SHOW_HEAL = Plans.PLAN_SHOW_HEAL
local PLAN_SHOW_ABSORB = Plans.PLAN_SHOW_ABSORB
local PLAN_SHOW_HEAL_ABSORB = Plans.PLAN_SHOW_HEAL_ABSORB
local PLAN_FORCE_MAX = Plans.PLAN_FORCE_MAX
local MixedFollowNeedsClamp = Plans.MixedFollowNeedsClamp
local NeedsHealthEvent = Plans.NeedsHealthEvent
local PredictionMask = Plans.PredictionMask
local CompilePredictionPlans = Plans.CompilePredictionPlans

local UnitMissing
do
  local issv = issecretvalue
  UnitMissing = function(frame, unit, unitSecret)
    if unitSecret == true then
      return false
    end
    local state = frame and frame._msufUnitState
    if state
      and state.ready == true
      and issv(state.unit) ~= true
      and state.unit == unit
      and state.existsKnown == true then
      return state.exists == false
    end
    if ReadUnitExistsCached then
      local exists, known = ReadUnitExistsCached(frame, unit)
      return known == true and exists == false
    end
    if not UnitExists then return false end
    local exists = UnitExists(unit)
    if issv(exists) == true then
      return false
    end
    return exists == false or exists == 0
  end
end
local issecretvalue = issecretvalue

-- Heal/absorb prediction element.
local WHITE = "Interface\\Buttons\\WHITE8x8"
local UnitDamageAbsorbClampMode = Enum and Enum.UnitDamageAbsorbClampMode
local ABSORB_MISSING = UnitDamageAbsorbClampMode
  and UnitDamageAbsorbClampMode.MissingHealthWithoutIncomingHeals or 1
local TEST_MAX = 100
local TEST_INCOMING = 20
local TEST_ABSORB = 25
local TEST_HEAL_ABSORB = 15
local PREVIEW_INCOMING = 14
local PREVIEW_ABSORB = 10
local PREVIEW_HEAL_ABSORB = 7
local OVER_ABSORB_TEXTURE = "Interface\\RaidFrame\\Shield-Overshield"
local OVER_ABSORB_GLOW_W = 16
local OVER_ABSORB_GLOW_OFFSET = 7
local overAbsorbFullHealthCurve
local PREDICTION_HEALER_UNIT = "player"
local GATED_PREDICTION_EVENTS = {
  UNIT_HEAL_PREDICTION = true,
  UNIT_ABSORB_AMOUNT_CHANGED = true,
  UNIT_HEAL_ABSORB_AMOUNT_CHANGED = true,
  UNIT_HEALTH = true,
}

local BAR_VALUE_CACHE_FIELDS = { "_msufMaxReady", "_msufMaxPlain", "_msufValuePlain" }
local PREDICTION_DISABLE_FIELDS = {
  "_msufPredictionNeedsHealth",
  "_msufPredictionHealActive",
  "_msufPredictionHealerUnit",
  "_msufPredictionAbsorbActive",
  "_msufPredictionHealAbsorbActive",
  "_msufPredictionEventPlans",
  "_msufPredictionFullPlan",
  "_msufPredictionConnectionUnit",
  "_msufPredictionConnectionOnline",
  "_msufPredictionRuntimeCfg",
  "_msufPredictionFrameWidth",
  "_msufPredictionHpReverse",
  "_msufPredictionVertical",
  "_msufPredictionHealMode",
  "_msufPredictionAbsorbMode",
  "_msufPredictionHealAbsorbMode",
  "_msufPredictionHealHeight",
  "_msufPredictionHealOffsetY",
  "_msufPredictionAbsorbHeight",
  "_msufPredictionAbsorbOffsetY",
  "_msufPredictionHealAbsorbHeight",
  "_msufPredictionHealAbsorbOffsetY",
  "_msufPredictionHealReverse",
  "_msufPredictionAbsorbReverse",
  "_msufPredictionFollowAbsorb",
  "_msufPredictionMixedFollowClamp",
  "_msufPredictionOverAbsorbOverlay",
  "_msufPredictionFullHealthStripe",
  "_msufPredictionFullHealthAlphaReady",
  "_msufPredictionFullHealthAlphaDirty",
  "_msufPredictionFullHealthAlphaUnit",
  "_msufPredictionFlushData",
  "_msufUpdatePredictionHealthValue",
  "_msufUpdatePredictionConnectionState",
}

local function SetTextureCached(bar, texture)
  texture = texture or WHITE
  if bar and (bar._msufTexture ~= texture or bar.MSUF_cachedStatusbarTexture ~= texture) then
    bar:SetStatusBarTexture(texture)
    bar._msufTexture = texture
    bar.MSUF_cachedStatusbarTexture = texture
    bar._msufPredictionStatusTexture = nil
    bar._msufAlphaStatusTextureObject = nil
    bar._msufGFStatusBarTextureWidget = nil
  end
end

-- Blizzard draws its shield as Shield-Fill under a tiled stripe layer
-- (Blizzard_NamePlateUnitFrame.lua). The layer covers the fill's own rect, so
-- it never reads the absorb value; the alpha writers fade it with the fill.
local SHIELD_FILL = "Interface\\RaidFrame\\Shield-Fill"

local function CreateShieldStripes(bar)
  local stripes = bar:CreateTexture(nil, "OVERLAY")
  stripes:SetTexture("Interface\\RaidFrame\\Shield-Overlay", "REPEAT", "REPEAT")
  stripes:SetHorizTile(true)
  stripes:SetVertTile(true)
  stripes:Hide()
  bar._msufFillOverlay = stripes
end

local function ApplyShieldStripes(bar)
  local stripes = bar and bar._msufFillOverlay
  if not stripes then return end
  local shown = bar._msufTexture == SHIELD_FILL
  if shown then
    stripes:ClearAllPoints()
    stripes:SetAllPoints(bar:GetStatusBarTexture())
  end
  stripes:SetShown(shown)
end

local function SetColorCached(bar, r, g, b, a)
  r, g, b, a = r or 1, g or 1, b or 1, a or 1
  if not bar then return end
  if bar._msufR ~= r or bar._msufG ~= g or bar._msufB ~= b then
    -- The colour carries the opacity the Alpha element or the range fade set. Never read it back: it can be protected.
    MSUF.UFBarTextCommon.SetFillColor(bar, r, g, b)
    bar._msufR, bar._msufG, bar._msufB = r, g, b
    -- A group range the client keeps to itself has no number a colour could carry: its owner writes it again.
    local frame = bar._msufPredictionFrame
    if frame and frame._msufGFRangeHealthBoolOut then UF.elements.GroupRangeFade.RepeatPredictionFill(frame, bar) end
  end
  if bar._msufA ~= a then
    bar:SetAlpha(a)
    bar._msufA = a
  end
end

local function HideBar(bar)
  if not bar then
    return
  end
  if bar._msufValuePlain ~= true or bar._msufValue ~= 0 then
    -- A new shield delivered by the setter must stay visible.
    bar._msufValuePlain = false
    bar:SetValue(0)
    if bar._msufValuePlain ~= false then return end
    bar._msufValue, bar._msufValuePlain = 0, true
  end
  if bar._msufShown ~= false then
    bar:SetShown(false)
    bar._msufShown = false
    Layout.SyncClipHost(bar, false)
  end
end

local function CachedHealthMax(frame, unit)
  local hpBar = frame and (frame.hpBar or frame.Health)
  local cachedUnit = hpBar and hpBar._msufHealthMaxUnit
  if hpBar
    and hpBar._msufHealthMaxReady == true
    and cachedUnit == unit then
    return hpBar._msufHealthMax
  end
  return nil
end

local function CachedHealthPercent(frame, unit)
  local hpBar = frame and (frame.hpBar or frame.Health)
  if hpBar and hpBar._msufHealthPercentUnit == unit then
    return hpBar._msufHealthPercentValue
  end
  return nil
end

local function ReadHealthMax(frame, unit, refresh)
  local maxHP, secret = nil, false
  if refresh ~= true then
    if frame._msufPredictionHealthMaxUnit == unit then
      maxHP = frame._msufPredictionHealthMax
      secret = issecretvalue(maxHP) == true
      if not secret and maxHP ~= nil then return maxHP, false end
    end
    if not secret then
      maxHP = CachedHealthMax(frame, unit)
      secret = issecretvalue(maxHP) == true
    end
  end
  if not secret and maxHP == nil and UnitHealthMax then
    maxHP = UnitHealthMax(unit)
    secret = issecretvalue(maxHP) == true
  end
  if secret or maxHP == nil then
    frame._msufPredictionHealthMax = nil
    frame._msufPredictionHealthMaxUnit = nil
  else
    frame._msufPredictionHealthMax = maxHP
    frame._msufPredictionHealthMaxUnit = unit
  end
  return maxHP, secret
end

local function SetBarRange(bar, maxValue, maxSecret)
  if not bar then return end
  if maxSecret then
    bar._msufMaxPlain = nil
  else
    maxValue = maxValue or 1
    bar._msufMax, bar._msufMaxPlain = maxValue, true
  end
  bar:SetMinMaxValues(0, maxValue)
  bar._msufMaxReady = true
  -- The client clamps a drawn value to the new range; 0 fits every range.
  if bar._msufValue ~= 0 then bar._msufValuePlain = nil end
end

-- Flags belong to the exact local samples. Reclassify any newly read field.
local function ShieldPulse(frame, bar, value)
  if not bar or issecretvalue(value) or type(value) ~= "number" or value <= 0 then return end
  local previous = bar._msufValue
  if issecretvalue(previous) or bar._msufValuePlain ~= true or type(previous) ~= "number" or value <= previous then return end
  local fill = bar:GetStatusBarTexture()
  if not fill then return end
  local group = frame._msufShieldIntro
  if frame._msufShieldFill ~= fill then
    if group then group:Stop() end
    group = fill:CreateAnimationGroup()
    local pulse = group:CreateAnimation("Alpha")
    pulse:SetDuration(.24)
    frame._msufShieldFade = pulse
    pulse:SetSmoothing("OUT")
    frame._msufShieldIntro, frame._msufShieldFill = group, fill
  end
  local alpha = fill:GetAlpha()
  if issecretvalue(alpha) or type(alpha) ~= "number" then return end
  group:Stop()
  frame._msufShieldFade:SetFromAlpha(.35 * alpha)
  frame._msufShieldFade:SetToAlpha(alpha)
  group:Play()
end

local function ShowValue(bar, maxValue, value, maxSecret, valueSecret)
  if not bar then return end
  if valueSecret == nil then valueSecret = issecretvalue(value) == true end
  if not valueSecret then
    if value == nil or value == 0 then HideBar(bar) return end
    if type(value) == "number" then
      if value <= 0 then
        HideBar(bar)
        return
      end
    elseif (tonumber(value) or 0) <= 0 then
      HideBar(bar)
      return
    end
  end

  if maxSecret == nil then maxSecret = issecretvalue(maxValue) == true end
  -- UNIT_MAXHEALTH and initial seeding own the native maximum. Secret max
  -- values may be forwarded but never compared, so ordinary health ticks
  -- retain the already-seeded StatusBar range without repeating the setter.
  if bar._msufMaxReady ~= true
    or (not maxSecret and maxValue ~= nil and (bar._msufMaxPlain ~= true or bar._msufMax ~= maxValue)) then
    SetBarRange(bar, maxValue, maxSecret)
  end

  if valueSecret then
    bar._msufValue, bar._msufValuePlain = nil, nil
    bar:SetValue(value)
  elseif bar._msufValuePlain ~= true or bar._msufValue ~= value then
    -- A nested writer owns its newer value. Only a successful, uninterrupted
    -- write may turn the pending stamp into a deduplication key.
    bar._msufValuePlain = false
    bar:SetValue(value)
    if bar._msufValuePlain ~= false then return end
    bar._msufValue, bar._msufValuePlain = value, true
  end

  -- A nested clear during an opaque write owns the zero and the hidden state.
  if bar._msufShown ~= true and bar._msufValue ~= 0 then
    bar:SetShown(true)
    bar._msufShown = true
    Layout.SyncClipHost(bar, true)
  end
end

-- Prediction values are event payloads, not health-tick state. Follow modes
-- anchor their full raw amount to the live HP texture; the HP StatusBar clips
-- mode 3 natively, while mode 4 deliberately parents to the frame to overflow.
-- Keep these reads as direct returns so protected payloads are never inspected
-- by Lua before StatusBar:SetValue consumes them.
local function ReadIncomingHeals(frame, unit)
  local healer = frame._msufPredictionHealerUnit
  if healer then return UnitGetIncomingHeals(unit, healer) end
  return UnitGetIncomingHeals(unit)
end

-- The flat and side-anchored layouts can use the native functions directly.
local ReadAbsorb = UnitGetTotalAbsorbs or NoPrediction
local ReadHealAbsorbs = UnitGetTotalHealAbsorbs or NoPrediction

-- Only the mixed legacy layout (absorb follows HP while an incoming-heal bar
-- is anchored independently to a side/max) cannot be clipped correctly by the
-- existing geometry. Keep Blizzard's MissingHealthWithoutIncomingHeals clamp
-- solely for that compiled exception; the common follow/follow path never
-- creates or updates a calculator.
local sharedMixedClampCalc
local sharedOverAbsorbCalc

local function ReadMixedFollowAbsorbs(frame, unit)
  local calc = sharedMixedClampCalc
  if not calc and CreateUnitHealPredictionCalculator and UnitGetDetailedHealPrediction then
    calc = CreateUnitHealPredictionCalculator()
    if calc then
      if calc.SetDamageAbsorbClampMode then
        calc:SetDamageAbsorbClampMode(ABSORB_MISSING)
      end
      sharedMixedClampCalc = calc
    end
  end
  if not (calc and UnitGetDetailedHealPrediction) then
    return ReadAbsorb(unit)
  end
  UnitGetDetailedHealPrediction(unit, frame._msufPredictionHealerUnit, calc)
  local getAbsorb = calc.GetDamageAbsorbs or calc.GetTotalDamageAbsorbs
  if getAbsorb then
    local amount = getAbsorb(calc)
    if not caps or not issecretvalue(amount) or hasCaps(amount, caps.Scalar) then return amount end
    -- The flat clamped tuple can be opaque. The total is a documented Scalar.
    return calc:GetTotalDamageAbsorbs()
  end
  return ReadAbsorb(unit)
end

local function ResolveTexture(key, fallback)
  if type(key) == "string" and key ~= "" then
    local resolve = Providers.ResolveStatusbarTextureKey
    if type(resolve) == "function" then
      return resolve(key) or fallback
    end
    return key
  end
  return fallback
end

local function EnsureBar(frame, key, levelOffset)
  local bar = frame[key]
  local hpBar = frame.hpBar or frame.Health
  if bar then
    return bar
  end
  bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar._msufMax = 1
  bar._msufMaxPlain = true
  bar._msufMaxReady = true
  bar._msufValue = 0
  bar._msufValuePlain = true
  bar:SetStatusBarTexture(WHITE)
  bar:SetAllPoints(hpBar or frame)
  if bar.SetFrameLevel and hpBar and (hpBar.GetFrameLevel or frame.GetFrameLevel) then
    local baseLevel = hpBar.GetFrameLevel and hpBar:GetFrameLevel() or nil
    if baseLevel == nil and frame.GetFrameLevel then
      baseLevel = frame:GetFrameLevel()
    end
    if issecretvalue(baseLevel) ~= true then
      local level = (baseLevel or 1) + levelOffset
      bar:SetFrameLevel(level)
      bar._msufFrameLevel = level
    end
  end
  -- Created with the bar so the rounded/slanted mask pass finds it.
  if key == "absorbBar" then CreateShieldStripes(bar) end
  if hpBar and hpBar._msufFillAlpha then UF.StartPredictionFillAlpha(frame, bar) end
  bar:Hide()
  bar._msufPredictionFrame = frame
  frame[key] = bar
  return bar
end

local function EnsureFullHealthCurve()
  if not (CurveAPI and CurveAPI.CreateCurve) then return nil end
  local curve = overAbsorbFullHealthCurve
  if not curve then
    curve = CurveAPI.CreateCurve()
    if not curve then return nil end
    if curve.SetType then curve:SetType(LuaCurveType and LuaCurveType.Step or 1) end
    -- Prediction calculator health percentages use 0..1. Step interpolation
    -- keeps every partial-health value at zero and promotes exact max health.
    curve:AddPoint(0, 0)
    curve:AddPoint(1, 1)
    overAbsorbFullHealthCurve = curve
  end
  return curve
end

local function FullHealthAlpha(unit)
  if not (UnitHealthPercent and unit) then return nil end
  -- Apply prewarms this immutable curve. Keep the health-event route on the
  -- direct upvalue and retain lazy creation only for defensive standalone use.
  local curve = overAbsorbFullHealthCurve
  if not curve then curve = EnsureFullHealthCurve() end
  if not curve then return nil end
  return UnitHealthPercent(unit, true, curve)
end

local PositionOverAbsorbGlow = Providers.RequireFactory("PredictionGlow")(
  CreateFrame, PixelLayoutRegion, OVER_ABSORB_TEXTURE, OVER_ABSORB_GLOW_W, OVER_ABSORB_GLOW_OFFSET, issecretvalue
)

local function HideOverAbsorbGlow(frame)
  local holder = frame and frame.overAbsorbGlowBar
  if holder and holder._msufShown ~= false then
    holder:SetShown(false)
    holder._msufShown = false
  end
end

-- Owner decision 2026-11-11: a single frame showing a unit the player can
-- attack draws no over-absorb glow, so neither its health ticks nor its absorb
-- events fill the heal prediction calculator (raid trace 2026-11-11: boss1 and
-- target ran one calculator read per UNIT_HEALTH, about 1.8 ms/s). The glow's
-- overflow flag depends on missing health, so it cannot stay exact without that
-- per-tick read; the absorb bar is unchanged. Decided on unit change and
-- UNIT_FACTION through the full plan; UnitCanAttack is not secret-returning
-- (UnitDocumentation.lua; Blizzard TargetFrame.lua tests it directly), a secret
-- or unknown answer keeps the configured glow. Group frames keep it always.
local function ResolveOverAbsorbOverlay(frame, cfg, unit, unitSecret)
  local overlay = cfg.absorb == true and cfg.overAbsorbOverlay == true
  if overlay and unitSecret ~= true and frame._msufCoreScope ~= "group"
    and frame._msufIsGroupFrame ~= true and UnitCanAttack then
    local hostile = UnitCanAttack("player", unit)
    if issecretvalue(hostile) ~= true and (hostile == true or hostile == 1) then overlay = false end
  end
  if overlay == false and frame._msufPredictionOverAbsorbOverlay == true
    and frame._msufPredictionFullHealthStripe ~= true then
    HideOverAbsorbGlow(frame)
  end
  frame._msufPredictionOverAbsorbOverlay = overlay
end

local function SetOverAbsorbAlpha(holder, alpha, secret)
  -- Every caller owns the value it passes and already knows whether it came
  -- from a secret-capable native source. Carry that classification into this
  -- sink instead of repeating issecretvalue for every health follower write.
  if not secret
    and holder._msufOverAbsorbAlphaPlain == true
    and holder._msufOverAbsorbAlpha == alpha then
    return
  end
  holder:SetAlpha(alpha)
  if secret then
    holder._msufOverAbsorbAlpha = nil
    holder._msufOverAbsorbAlphaPlain = nil
  else
    holder._msufOverAbsorbAlpha = alpha
    holder._msufOverAbsorbAlphaPlain = true
  end
end

local function ReadHealthForOverAbsorb(frame, unit, hp, maxHP, bothPlain)
  local hpSecret = not bothPlain and issecretvalue(hp) == true
  if not hpSecret and (type(hp) ~= "number" or hp <= 0) then
    local hpBar = frame and (frame.hpBar or frame.Health)
    if hpBar and hpBar._msufHealthValueUnit == unit then
      hp = hpBar._msufHealthValue
    else
      hp = nil
    end
    hpSecret = issecretvalue(hp) == true
  end
  local maxSecret = not bothPlain and issecretvalue(maxHP) == true
  if not maxSecret and (type(maxHP) ~= "number" or maxHP <= 0) then
    maxHP, maxSecret = ReadHealthMax(frame, unit)
  end
  if not hpSecret and (type(hp) ~= "number" or hp <= 0) then
    local pct = CachedHealthPercent(frame, unit)
    if issecretvalue(pct) ~= true
      and type(pct) == "number"
      and not maxSecret
      and type(maxHP) == "number"
      and maxHP > 0 then
      -- The percent bar and prediction threshold describe the same current
      -- health. Reconstruct the plain value from their already-owned inputs
      -- instead of issuing UnitHealth after UnitHealthPercent in this dispatch.
      hp = (pct * maxHP) / 100
    elseif UnitHealth then
      hp = UnitHealth(unit)
      hpSecret = issecretvalue(hp) == true
    end
  end
  return hp, maxHP, hpSecret, maxSecret
end

-- ReadHealthForOverAbsorb rationale: docs/uf-responsibility-notes.md.
local overAbsorbPartialCurve
local function UngateOverAbsorbGlow(holder)
  if holder._msufOverAbsorbGlowGated == true then
    local glow = holder._msufOverAbsorbGlowTexture
    if glow then glow:SetAlpha(1) end
    holder._msufOverAbsorbGlowGated = nil
  end
end

-- unitPublic: the caller already rejected a secret unit in this call
-- (UpdateGlowHealthFast), so the token is not probed a second time.
local function ShowProtectedOverAbsorb(frame, holder, unit, stripeEnabled, unitPublic)
  if unitPublic ~= true and issecretvalue(unit) == true then return false end
  local calc = sharedOverAbsorbCalc
  if not calc then
    if not UnitGetDetailedHealPrediction then return false end
    calc = CreateUnitHealPredictionCalculator and CreateUnitHealPredictionCalculator()
    if not (calc and calc.SetDamageAbsorbClampMode and calc.GetDamageAbsorbs) then return false end
    calc:SetDamageAbsorbClampMode(UnitDamageAbsorbClampMode and UnitDamageAbsorbClampMode.MissingHealth or 0)
    sharedOverAbsorbCalc = calc
  end
  local glow = holder._msufOverAbsorbGlowTexture
  if not (glow and glow.SetAlphaFromBoolean) then return false end
  local curve
  if not stripeEnabled then
    curve = overAbsorbPartialCurve
    if not curve then
      if not (CurveAPI and CurveAPI.CreateCurve and UnitHealthPercent) then return false end
      curve = CurveAPI.CreateCurve()
      if not curve then return false end
      if curve.SetType then curve:SetType(LuaCurveType and LuaCurveType.Step or 1) end
      -- Step: every partial health keeps 1, exact max health drops to 0.
      curve:AddPoint(0, 1)
      curve:AddPoint(1, 0)
      overAbsorbPartialCurve = curve
    end
  end
  UnitGetDetailedHealPrediction(unit, frame._msufPredictionHealerUnit, calc)
  local _, clamped = calc:GetDamageAbsorbs()
  if caps then
    if issecretvalue(clamped) and not hasCaps(clamped, caps.Toggle) then return false end
    if curve then
      -- The edge is already a 0..1 StatusBar. Overflow implies a positive
      -- shield, so its fill can gate partial health and the texture can gate
      -- overflow. Each sink takes its native capability without a Color table.
      local partial = HealthStep(unit, true, curve)
      if issecretvalue(partial) and not hasCaps(partial, caps.Scalar) then return false end
      if not holder._msufOverAbsorbHealthGate then
        holder._msufOverAbsorbHealthGate = true
        holder._msufOverAbsorbValue, holder._msufOverAbsorbValuePlain = nil, nil
      end
      holder:SetValue(partial)
    end
    glow:SetAlphaFromBoolean(clamped, 1, 0)
  elseif curve then
    glow:SetAlphaFromBoolean(clamped, UnitHealthPercent(unit, true, curve), 0)
  else
    glow:SetAlphaFromBoolean(clamped, 1, 0)
  end
  holder._msufOverAbsorbGlowGated = true
  -- Restore the holder's opacity after the full-health stripe. A steady tick finds the
  -- plain 1 already cached: SetOverAbsorbAlpha's own skip, without its call.
  if holder._msufOverAbsorbAlphaPlain ~= true or holder._msufOverAbsorbAlpha ~= 1 then
    SetOverAbsorbAlpha(holder, 1, false)
  end
  frame._msufPredictionFullHealthAlphaReady = nil
  if holder._msufShown ~= true then
    holder:SetShown(true)
    holder._msufShown = true
  end
  return true
end

-- Replaces the shortcut's existing ungate call, including its alpha cache and shown sink.
local function ShowFullHealthStripe(frame, holder, unit)
  if frame._msufPredictionFullHealthAlphaReady ~= true
    or frame._msufPredictionFullHealthAlphaDirty == true
    or frame._msufPredictionFullHealthAlphaUnit ~= unit then
    -- Inline the reader too: its nil/error path never paid an ungate call.
    local alpha
    if UnitHealthPercent and unit then
      local curve = overAbsorbFullHealthCurve
      if not curve then curve = EnsureFullHealthCurve() end
      if curve then alpha = UnitHealthPercent(unit, true, curve) end
    end
    local alphaSecret = issecretvalue(alpha) == true
    if not alphaSecret and alpha == nil then HideOverAbsorbGlow(frame) return end
    SetOverAbsorbAlpha(holder, alpha, alphaSecret)
    frame._msufPredictionFullHealthAlphaReady = true
    frame._msufPredictionFullHealthAlphaDirty = nil
    frame._msufPredictionFullHealthAlphaUnit = unit
  end
  if holder._msufOverAbsorbGlowGated == true then
    local glow = holder._msufOverAbsorbGlowTexture
    if glow then glow:SetAlpha(1) end
    holder._msufOverAbsorbGlowGated = nil
  end
  if holder._msufShown ~= true then
    holder:SetShown(true)
    holder._msufShown = true
  end
end

-- Existing budget-sensitive painter: no extra phase dispatch on exported Update.
-- hot path: kept whole (perf rule)
local function UpdateOverAbsorbGlow(frame, cfg, unit, hp, maxHP, absorb, refreshFullHealthAlpha,
  writeAbsorbValue, absorbSecret, unitPublic)
  if refreshFullHealthAlpha == true then frame._msufPredictionFullHealthAlphaDirty = true end
  local overAbsorbEnabled = frame._msufPredictionOverAbsorbOverlay
  local fullHealthStripeEnabled = frame._msufPredictionFullHealthStripe
  if not (overAbsorbEnabled or fullHealthStripeEnabled) then return HideOverAbsorbGlow(frame) end
  if absorbSecret == nil then absorbSecret = issecretvalue(absorb) == true end
  local reverse = frame._msufPredictionHpReverse
  local hpBar = frame.hpBar or frame.Health
  local holder = frame.overAbsorbGlowBar
  -- A protected partial edge writes its own fill below. When returning to
  -- a stripe or a public shield, restore presence even on a health-only tick.
  if HealthStep then
    if absorbSecret and not fullHealthStripeEnabled then
      writeAbsorbValue = false
    elseif holder and holder._msufOverAbsorbHealthGate then
      holder._msufOverAbsorbHealthGate = nil
      writeAbsorbValue = true
    end
  end
  if writeAbsorbValue == true then
    if not holder then holder = PositionOverAbsorbGlow(frame, reverse) end
    if holder and absorbSecret then
      holder:SetValue(absorb)
      holder._msufOverAbsorbValue, holder._msufOverAbsorbValuePlain = nil, nil
    elseif holder then
      local payload = absorb
      if type(payload) ~= "number" or payload <= 0 then payload = 0 end
      if refreshFullHealthAlpha == true or holder._msufOverAbsorbValuePlain ~= true or holder._msufOverAbsorbValue ~= payload then
        holder:SetValue(payload)
        holder._msufOverAbsorbValue, holder._msufOverAbsorbValuePlain = payload, true
      end
    end
  end
  if not fullHealthStripeEnabled then
    if not absorbSecret and (type(absorb) ~= "number" or absorb <= 0) then HideOverAbsorbGlow(frame) return end
    if absorbSecret or issecretvalue(hp) == true or issecretvalue(maxHP) == true then
      if not (holder and hpBar
          and holder._msufOverAbsorbReverse == reverse
          and holder._msufOverAbsorbAnchor == hpBar) then
        holder = PositionOverAbsorbGlow(frame, reverse)
      end
      if holder and ShowProtectedOverAbsorb(frame, holder, unit, false, unitPublic) then return end
      return HideOverAbsorbGlow(frame)
    end
  else
    local knownZero = writeAbsorbValue == true
      and not absorbSecret
      and (type(absorb) ~= "number" or absorb <= 0)
    if not knownZero and writeAbsorbValue ~= true
      and holder and holder._msufOverAbsorbValuePlain == true then
      local gateValue = holder._msufOverAbsorbValue
      knownZero = type(gateValue) ~= "number" or gateValue <= 0
    end
    if knownZero then HideOverAbsorbGlow(frame) return end

    if writeAbsorbValue == true
      and absorbSecret
      and not overAbsorbEnabled
      and holder and hpBar
      and holder._msufOverAbsorbReverse == reverse
      and holder._msufOverAbsorbAnchor == hpBar
      and frame._msufPredictionFullHealthAlphaReady == true
      and frame._msufPredictionFullHealthAlphaDirty ~= true
      and frame._msufPredictionFullHealthAlphaUnit == unit then
      UngateOverAbsorbGlow(holder)
      if holder._msufShown ~= true then
        holder:SetShown(true)
        holder._msufShown = true
      end
      return
    end
  end

  if fullHealthStripeEnabled and cfg and cfg.test ~= true
    and not overAbsorbEnabled
    and issecretvalue(unit) ~= true
    and (issecretvalue(hp) == true or issecretvalue(maxHP) == true)
    and holder and hpBar
    and holder._msufOverAbsorbReverse == reverse
    and holder._msufOverAbsorbAnchor == hpBar then
    ShowFullHealthStripe(frame, holder, unit)
    return
  end
  if absorbSecret and overAbsorbEnabled then
    if not (holder and hpBar
        and holder._msufOverAbsorbReverse == reverse
        and holder._msufOverAbsorbAnchor == hpBar) then
      holder = PositionOverAbsorbGlow(frame, reverse)
    end
    if holder and ShowProtectedOverAbsorb(frame, holder, unit, fullHealthStripeEnabled, unitPublic) then
      return
    end
  end
  local hpSecret, maxSecret
  -- Without a stripe the protected branch above already returned.
  hp, maxHP, hpSecret, maxSecret = ReadHealthForOverAbsorb(frame, unit, hp, maxHP, not fullHealthStripeEnabled)
  if not (holder and hpBar
      and holder._msufOverAbsorbReverse == reverse
      and holder._msufOverAbsorbAnchor == hpBar) then
    holder = PositionOverAbsorbGlow(frame, reverse)
  end
  if not holder then return end

  -- A heal can become secret before the next health or shield event.
  local incoming = frame._msufPredictionIncoming
  if absorbSecret or hpSecret or maxSecret or (overAbsorbEnabled and issecretvalue(incoming)) then
    -- A protected shield already requested the native decision above, even if Toggle was denied.
    if not absorbSecret and overAbsorbEnabled and ShowProtectedOverAbsorb(frame, holder, unit, fullHealthStripeEnabled, unitPublic) then
      return
    end
    if not fullHealthStripeEnabled then HideOverAbsorbGlow(frame) return end
    local alphaReady = frame._msufPredictionFullHealthAlphaReady == true
      and frame._msufPredictionFullHealthAlphaDirty ~= true
      and issecretvalue(unit) ~= true
      and frame._msufPredictionFullHealthAlphaUnit == unit
    if not alphaReady then
      local alpha, alphaSecret
      if not hpSecret and not maxSecret and type(hp) == "number" and type(maxHP) == "number" and maxHP > 0 then
        alpha = hp >= maxHP and 1 or 0
        alphaSecret = false
      else
        alpha = FullHealthAlpha(unit)
        alphaSecret = issecretvalue(alpha) == true
      end
      if not alphaSecret and alpha == nil then HideOverAbsorbGlow(frame) return end
      SetOverAbsorbAlpha(holder, alpha, alphaSecret)
      frame._msufPredictionFullHealthAlphaReady = true
      frame._msufPredictionFullHealthAlphaDirty = nil
      frame._msufPredictionFullHealthAlphaUnit = issecretvalue(unit) ~= true and unit or nil
    end
  else
    if type(hp) ~= "number" or type(maxHP) ~= "number" or maxHP <= 0 then HideOverAbsorbGlow(frame) return end
    if not overAbsorbEnabled or type(incoming) ~= "number" or incoming < 0 then incoming = 0 end
    local atFullHealth = hp >= maxHP
    local show = fullHealthStripeEnabled and atFullHealth
    if not show and not atFullHealth and overAbsorbEnabled then
      show = (hp + incoming + absorb) >= maxHP or (hp + absorb) >= maxHP
    end
    if not show then HideOverAbsorbGlow(frame) return end
    SetOverAbsorbAlpha(holder, 1, false)
  end
  UngateOverAbsorbGlow(holder)
  if holder._msufShown ~= true then
    holder:SetShown(true)
    holder._msufShown = true
  end
end

local Prediction = { UpdateOnApply = true }
local ActivatePredictionLifecycle
local DeactivatePredictionLifecycle
local CancelQueuedPrediction
local QueuePredictionDataEvent
local CanDeferAbsorbGlow
local UpdateFull
local UpdateBoundPredictionData
local absorbDataWriters
local UpdateGlowHealthFast
local UpdateFullHealthStripeFast
local UpdateMixedFollowHealthFast
local PREDICTION_BAR_DEFS = {
  { "heal", "incomingHealBar", 1, "healPredictionBar" },
  { "absorb", "absorbBar", 2 },
  { "healAbsorb", "healAbsorbBar", 3 },
}

local function ClearBarValueCache(bar)
  if not bar then return end
  for i = 1, #BAR_VALUE_CACHE_FIELDS do
    bar[BAR_VALUE_CACHE_FIELDS[i]] = nil
  end
end

-- Preview writes and restores the native bars outside the live render cache.
function Prediction.SyncPreviewBarShown(bar, shown)
  if not bar then return end
  local flag = shown == true
  bar._msufShown = flag
  Layout.SyncClipHost(bar, flag)
end

function Prediction.InvalidatePreviewBarValues(frame)
  for i = 1, #PREDICTION_BAR_DEFS do
    local bar = frame[PREDICTION_BAR_DEFS[i][2]]
    if bar then
      ClearBarValueCache(bar)
      bar._msufShown = bar:IsShown() == true
      Layout.SyncClipHost(bar, bar._msufShown)
    end
  end
end

local function ClearPredictionCache(frame)
  if not frame then
    return
  end
  -- Invalidate queued data from the previous unit/configuration. Apply and
  -- Disable are cold paths, so remove the pending entry outright instead of
  -- waking the shared render driver for a known no-op.
  if CancelQueuedPrediction then
    CancelQueuedPrediction(frame)
  end
  frame._msufPredictionDirtyMask = nil
  frame._msufPredictionGlowDeferred = nil
  frame._msufPredictionCacheReady = nil
  frame._msufPredictionCacheUnit = nil
  frame._msufPredictionCacheCfg = nil
  frame._msufPredictionIncoming = nil
  frame._msufPredictionAbsorb = nil
  frame._msufPredictionAbsorbSecret = nil
  frame._msufPredictionHealAbsorb = nil
  frame._msufPredictionHealthVisualActive = nil
  frame._msufPredictionHealthMax = nil
  frame._msufPredictionHealthMaxUnit = nil
  ClearBarValueCache(frame.incomingHealBar)
  ClearBarValueCache(frame.absorbBar)
  ClearBarValueCache(frame.healAbsorbBar)
end

-- An offline unit shows no prediction until it is back, whichever event asks for a paint.
local function HideOfflinePrediction(frame, unit)
  if frame._msufPredictionConnectionUnit == unit
    and frame._msufPredictionConnectionOnline == false
    and (not frame.incomingHealBar or frame.incomingHealBar._msufShown == false)
    and (not frame.absorbBar or frame.absorbBar._msufShown == false)
    and (not frame.healAbsorbBar or frame.healAbsorbBar._msufShown == false) then
    return
  end
  frame._msufPredictionConnectionUnit = unit
  frame._msufPredictionConnectionOnline = false
  HideBar(frame.incomingHealBar)
  HideBar(frame.absorbBar)
  HideBar(frame.healAbsorbBar)
  HideOverAbsorbGlow(frame)
  ClearPredictionCache(frame)
end

-- ClearPredictionCache rationale: docs/uf-responsibility-notes.md.
local function FlushFlatPrediction(frame, mask)
  if type(mask) ~= "number" then mask = 7 end
  local unit = frame.MSUFUnitKey
  -- This writer paints without a cache test, so an offline unit takes the path that asks for its connection.
  if frame._msufPredictionConnectionOnline == false then return UpdateFull(frame, nil, unit, nil, nil, true) end
  -- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
  local doHeal = (mask % 2) >= 1 and frame._msufPredictionHealActive == true and frame.incomingHealBar
  local doAbsorb = (mask % 4) >= 2 and frame._msufPredictionAbsorbActive == true and frame.absorbBar
  local doHealAbsorb = mask >= 4 and frame._msufPredictionHealAbsorbActive == true and frame.healAbsorbBar
  if doHeal or doAbsorb or doHealAbsorb then
    local maxHP, maxSecret
    local hpBar = frame.hpBar
    if hpBar and hpBar._msufHealthMaxReady == true and hpBar._msufHealthMaxUnit == unit then
      -- UpdateAbsoluteValues sets ready only after storing a sanitized or opaque range.
      maxHP = hpBar._msufHealthMax
      maxSecret = issecretvalue(maxHP) == true
    else
      maxHP, maxSecret = ReadHealthMax(frame, unit)
    end
    if doHeal then
      local incoming = ReadIncomingHeals(frame, unit)
      frame._msufPredictionIncoming = incoming
      ShowValue(frame.incomingHealBar, maxHP, incoming, maxSecret)
    end
    if doAbsorb then
      -- The mixed clamp never selects this writer.
      local absorb = ReadAbsorb(unit)
      frame._msufPredictionAbsorb = absorb
      if frame._msufShieldPulse then ShieldPulse(frame, frame.absorbBar, absorb) end
      ShowValue(frame.absorbBar, maxHP, absorb, maxSecret)
      if mask == 2 then return absorb, true end
    end
    if doHealAbsorb then
      local healAbsorb = ReadHealAbsorbs(unit)
      frame._msufPredictionHealAbsorb = healAbsorb
      ShowValue(frame.healAbsorbBar, maxHP, healAbsorb, maxSecret)
    end
  end
  -- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
end

-- Plain-bar archetype: static anchors (no absorb follow), no over-absorb
-- overlay/stripe, no mixed follow-clamp. Heal / absorb / heal-absorb bars in
-- any combination are fine -- none of them layout on a data event.
local function IsFlatPredictionArchetype(cfg, followAbsorb, mixedFollowClamp)
  return cfg.overAbsorbOverlay ~= true
    and cfg.fullHealthAbsorbStripe ~= true
    and followAbsorb ~= true
    and mixedFollowClamp ~= true
end

local function CompilePredictionRuntime(frame, cfg, spec)
  if not frame then
    return
  end
  cfg = cfg or {}
  local hpReverse = spec and spec.health and spec.health.reverse == true
  local healMode = NormalizeAnchorMode(cfg.healAnchorMode, FOLLOW_HP)
  local absorbMode = NormalizeAnchorMode(cfg.absorbAnchorMode, ABSORB_ANCHOR.RIGHT)
  local healAbsorbMode = NormalizeAnchorMode(cfg.healAbsorbAnchorMode, FOLLOW_HP)
  local followAbsorb = cfg.absorb == true and (absorbMode == FOLLOW_HP or absorbMode == FOLLOW_HP_OVERFLOW)
  local mixedFollowClamp = MixedFollowNeedsClamp(cfg, healMode, absorbMode)
  frame._msufPredictionRuntimeCfg = cfg
  frame._msufPredictionFrameWidth = tonumber(spec and spec.width) or nil
  frame._msufPredictionHpReverse = hpReverse or false
  -- Fill axis for HP: overlays anchor along the same axis (see LayoutBar /
  -- LayoutHealAbsorbBar / PositionOverAbsorbGlow). reverse still flips direction
  -- within the axis; vertical only swaps which axis is the fill axis.
  frame._msufPredictionVertical = spec and spec.health and spec.health.vertical == true
  frame._msufPredictionHealMode = healMode
  frame._msufPredictionAbsorbMode = absorbMode
  frame._msufPredictionHealAbsorbMode = healAbsorbMode
  frame._msufPredictionHealHeight = tonumber(cfg.healHeight) or 0
  frame._msufPredictionHealOffsetY = tonumber(cfg.healOffsetY) or 0
  frame._msufPredictionAbsorbHeight = tonumber(cfg.absorbHeight) or 0
  frame._msufPredictionAbsorbOffsetY = tonumber(cfg.absorbOffsetY) or 0
  frame._msufPredictionHealAbsorbHeight = tonumber(cfg.healAbsorbHeight) or 0
  frame._msufPredictionHealAbsorbOffsetY = tonumber(cfg.healAbsorbOffsetY) or 0
  frame._msufPredictionHealReverse = ReverseForMode(healMode, hpReverse)
  frame._msufPredictionAbsorbReverse = ReverseForMode(absorbMode, hpReverse)
  frame._msufPredictionMask = PredictionMask(cfg)
  frame._msufPredictionHealActive = cfg.heal == true
  -- Select the optional player filter once for the incoming-heal
  -- reader and both calculators. The all-healers setting omits it.
  frame._msufPredictionHealerUnit = cfg.healAllHealers ~= true and PREDICTION_HEALER_UNIT or nil
  frame._msufPredictionAbsorbActive = cfg.absorb == true
  frame._msufPredictionHealAbsorbActive = cfg.healAbsorb == true
  frame._msufPredictionNeedsHealth = NeedsHealthEvent(cfg)
  frame._msufPredictionFollowAbsorb = followAbsorb
  frame._msufPredictionMixedFollowClamp = mixedFollowClamp
  frame._msufPredictionOverAbsorbOverlay = cfg.absorb == true and cfg.overAbsorbOverlay == true
  frame._msufPredictionFullHealthStripe = cfg.absorb == true and cfg.fullHealthAbsorbStripe == true
  frame._msufPredictionFullHealthAlphaDirty = true
  frame._msufPredictionEventPlans, frame._msufPredictionFullPlan = CompilePredictionPlans(cfg, followAbsorb)
  if frame._msufPredictionNeedsHealth == true and cfg.test ~= true then
    if mixedFollowClamp then
      frame._msufUpdatePredictionHealthValue = UpdateMixedFollowHealthFast
    elseif frame._msufPredictionFullHealthStripe == true then
      frame._msufUpdatePredictionHealthValue = UpdateFullHealthStripeFast
    else
      frame._msufUpdatePredictionHealthValue = UpdateGlowHealthFast
    end
  else
    frame._msufUpdatePredictionHealthValue = Prediction.UpdateHealthValue
  end
  frame._msufUpdatePredictionConnectionState = Prediction.UpdateConnectionState
  if frame._msufPredictionMask ~= 0 and cfg.test ~= true then
    if IsFlatPredictionArchetype(cfg, followAbsorb, mixedFollowClamp) then
      frame._msufPredictionFlushData = FlushFlatPrediction
      frame._msufPredictionSimpleAbsorb = true
    elseif frame._msufPredictionMask == 2 then
      -- Absorb-only configurations cannot use the mixed heal/follow clamp.
      -- Bind shared writers; no per-frame closure or per-event plan expansion.
      local glow = frame._msufPredictionOverAbsorbOverlay or frame._msufPredictionFullHealthStripe
      local key = (followAbsorb and 1 or 0) + (glow and 2 or 0)
        + (frame._msufPredictionFullHealthStripe and 4 or 0)
      frame._msufPredictionFlushData = absorbDataWriters[key]
      frame._msufPredictionSimpleAbsorb = nil
    else
      frame._msufPredictionFlushData = UpdateBoundPredictionData
      frame._msufPredictionSimpleAbsorb = nil
    end
  else
    frame._msufPredictionFlushData = nil
    frame._msufPredictionSimpleAbsorb = nil
  end
end

function Prediction.IsEnabled(frame, spec)
  local cfg = spec and spec.prediction
  if not (cfg and cfg.enabled == true) then
    return false
  end
  if cfg.test == true then
    return true
  end
  return PredictionMask(cfg) ~= 0
end

local function PredictionEventsForConfig(cfg, healthAware, unit, group)
  local mask = PredictionMask(cfg)
  if mask == 0 then
    return EMPTY_EVENTS
  end
  local plainUnit = issecretvalue(unit) ~= true and unit or nil
  local player = plainUnit == "player"
  local dependent = plainUnit == "targettarget" or plainUnit == "focustarget" or plainUnit == "pettarget"
  local eventTable
  if healthAware ~= false and NeedsHealthEvent(cfg) then
    eventTable = player and PREDICTION_HEALTH_EVENTS_PLAYER
      or dependent and PREDICTION_HEALTH_EVENTS_DEPENDENT
      or (group ~= true and cfg.overAbsorbOverlay == true and Plans.PREDICTION_HEALTH_EVENTS_FACTION)
      or PREDICTION_HEALTH_EVENTS
  else
    eventTable = player and PREDICTION_EVENTS_PLAYER
      or dependent and PREDICTION_EVENTS_DEPENDENT
      or PREDICTION_EVENTS
  end
  return eventTable[mask] or EMPTY_EVENTS
end

function Prediction.GetEvents(frame, spec)
  return PredictionEventsForConfig(
    spec and spec.prediction,
    true,
    (frame and frame.MSUFUnitKey) or (spec and spec.key),
    (spec and spec.scope == "group")
      or (frame and (frame._msufCoreScope == "group" or frame._msufIsGroupFrame == true))
  )
end

function Prediction.GetUnitlessEvents(frame, spec)
  local cfg = spec and spec.prediction
  if PredictionMask(cfg) == 0 then
    return EMPTY_EVENTS
  end
  if spec and spec.scope == "group" then
    return GROUP_LIFECYCLE_EVENTS
  end
  return EMPTY_EVENTS
end

function Prediction.Create(frame, spec)
  local cfg = spec and spec.prediction or {}
  for i = 1, #PREDICTION_BAR_DEFS do
    local def = PREDICTION_BAR_DEFS[i]
    if cfg[def[1]] == true then
      local bar = EnsureBar(frame, def[2], def[3])
      frame[def[2]] = bar
      if def[4] then
        frame[def[4]] = bar
      end
    end
  end
end

local function ApplyPredictionBar(frame, cfg, spec, bar, active, level, mode, reverse, textureKey, rKey, gKey, bKey, aKey, follow, height, offsetY)
  if not bar then return end
  LayoutBar(frame, bar, level, mode, reverse, follow, height, offsetY)
  SetTextureCached(bar, ResolveTexture(cfg[textureKey], spec and spec.texture or WHITE))
  SetColorCached(bar, cfg[rKey], cfg[gKey], cfg[bKey], cfg[aKey])
  if active ~= true then HideBar(bar) end
end

local function ApplyHealAbsorbBar(frame, cfg, spec, bar)
  if not bar then return end
  LayoutHealAbsorbBar(frame, bar, 3, frame._msufPredictionHpReverse == true,
    frame._msufPredictionHealAbsorbMode,
    frame._msufPredictionHealAbsorbHeight, frame._msufPredictionHealAbsorbOffsetY)
  SetTextureCached(bar, ResolveTexture(cfg.healAbsorbTexture, spec and spec.texture or WHITE))
  SetColorCached(bar, cfg.healAbsorbR, cfg.healAbsorbG, cfg.healAbsorbB, cfg.healAbsorbA)
  if cfg.healAbsorb ~= true then HideBar(bar) end
end

-- A new bar has no shape yet, and a bar that changes to or from "Follow HP (overflow)" needs the other one: it draws past the
-- frame on purpose and stays unmasked. Refreshing this element alone ends in no shape pass, so the change is announced. Only
-- the login's own batch shapes the bars after it. changed: this apply made the over-absorb glow, which needs its shape too.
local function AnnounceShape(frame, changed)
  if not changed and not frame._msufPredictionShapeChanged then return end
  frame._msufPredictionShapeChanged = nil
  if UF.spawned or not UF.Surface.batch then
    -- A group apply that ends in the frame's shape pass needs no second one. It sends this on if it fails before that pass.
    if frame._msufShapePassFollows == true then
      frame._msufShapePassFollows = "prediction"
    else
      UF.Surface.OnVisualChanged(frame, "prediction")
    end
  end
end

function Prediction.Apply(frame, spec)
  local cfg = spec and spec.prediction or {}
  Prediction.Create(frame, spec)
  frame._msufPredictionDisabled = nil
  ClearPredictionCache(frame)
  frame._msufPredictionConnectionUnit = nil
  frame._msufPredictionConnectionOnline = nil
  -- Apply is the authoritative geometry boundary: drop the cached HP-bar
  -- measurement and make sure the bar reports later resizes itself, so the
  -- per-event layout guard never has to measure.
  do
    local hpBar = frame.hpBar or frame.Health
    InvalidateHpGeometry(hpBar)
    EnsureHpGeometryHook(hpBar, frame)
  end
  CompilePredictionRuntime(frame, cfg, spec)
  if frame._msufPredictionFullHealthStripe == true then
    -- Curve construction is immutable feature setup. Do it with Apply/layout
    -- work rather than on the first protected combat health event.
    EnsureFullHealthCurve()
  end
  local healMode = frame._msufPredictionHealMode or NormalizeAnchorMode(cfg.healAnchorMode, FOLLOW_HP)
  local absorbMode = frame._msufPredictionAbsorbMode or NormalizeAnchorMode(cfg.absorbAnchorMode, ABSORB_ANCHOR.RIGHT)

  Layout.PreparePredictionClip(frame, healMode, absorbMode, MSUF.Client.IsRetail)

  ApplyPredictionBar(frame, cfg, spec, frame.incomingHealBar, cfg.heal,
    1, healMode, frame._msufPredictionHealReverse,
    "texture", "healR", "healG", "healB", "healA", nil,
    frame._msufPredictionHealHeight, frame._msufPredictionHealOffsetY)
  ApplyPredictionBar(frame, cfg, spec, frame.absorbBar, cfg.absorb,
    2, absorbMode, frame._msufPredictionAbsorbReverse,
    "absorbTexture", "absorbR", "absorbG", "absorbB", "absorbA",
    VisibleFollowBar(cfg, frame.incomingHealBar, healMode),
    frame._msufPredictionAbsorbHeight, frame._msufPredictionAbsorbOffsetY)
  ApplyShieldStripes(frame.absorbBar)
  local newGlow
  if cfg.absorb == true and (cfg.overAbsorbOverlay == true or cfg.fullHealthAbsorbStripe == true) then
    newGlow = not frame.overAbsorbGlowBar
    PositionOverAbsorbGlow(frame, frame._msufPredictionHpReverse == true)
  else
    HideOverAbsorbGlow(frame)
  end
  ApplyHealAbsorbBar(frame, cfg, spec, frame.healAbsorbBar)
  AnnounceShape(frame, newGlow)
end

local function SuspendPrediction(frame, preserveRuntime)
  if not frame then return end
  if frame._msufPredictionDisabled == true
    and (preserveRuntime == true or frame._msufPredictionRuntimeCfg == nil) then
    return
  end
  for i = 1, #PREDICTION_BAR_DEFS do
    HideBar(frame[PREDICTION_BAR_DEFS[i][2]])
  end
  HideOverAbsorbGlow(frame)
  ClearPredictionCache(frame)
  if preserveRuntime == true then
    -- The unit token (for example "target") can reappear with a different
    -- identity. Keep immutable compiled routes, but invalidate unit-owned state.
    frame._msufPredictionConnectionUnit = nil
    frame._msufPredictionConnectionOnline = nil
    frame._msufPredictionFullHealthAlphaReady = nil
    frame._msufPredictionFullHealthAlphaDirty = true
    frame._msufPredictionFullHealthAlphaUnit = nil
  else
    for i = 1, #PREDICTION_DISABLE_FIELDS do
      frame[PREDICTION_DISABLE_FIELDS[i]] = nil
    end
    frame._msufPredictionMask = 0
  end
  frame._msufPredictionDisabled = true
end

function Prediction.Enable(frame)
  if not frame then return false end
  if ActivatePredictionLifecycle then ActivatePredictionLifecycle(frame) end
  return true
end

function Prediction.Disable(frame)
  if not frame then return end
  SuspendPrediction(frame)
  if DeactivatePredictionLifecycle then DeactivatePredictionLifecycle(frame) end
end

function Prediction.ClearPreview(frame)
  SuspendPrediction(frame, true)
end
UF.ClearPredictionPreview = Prediction.ClearPreview

-- Rare compatibility path for absorb-follow combined with an independently
-- anchored incoming-heal bar. It refreshes only the one calculator-clamped
-- absorb value; incoming heals and heal absorbs remain prediction-event-only.
local function UpdateMixedFollowHealthValue(frame, unit, cfg, seedHP, seedMaxHP)
  local bar = frame and frame.absorbBar
  if not bar then return end
  local absorb = ReadMixedFollowAbsorbs(frame, unit)
  frame._msufPredictionAbsorb = absorb
  frame._msufPredictionCacheReady = true
  frame._msufPredictionCacheUnit = issecretvalue(unit) ~= true and unit or nil
  frame._msufPredictionCacheCfg = cfg

  local healMode = frame._msufPredictionHealMode
  local follow = cfg.heal == true and (healMode == FOLLOW_HP or healMode == FOLLOW_HP_OVERFLOW)
    and frame.incomingHealBar and frame.incomingHealBar._msufShown == true and frame.incomingHealBar or nil
  LayoutBarIfNeeded(frame, bar, 2, FOLLOW_HP, frame._msufPredictionAbsorbReverse, follow,
    frame._msufPredictionAbsorbHeight, frame._msufPredictionAbsorbOffsetY)
  local maxHP, maxSecret = seedMaxHP, issecretvalue(seedMaxHP) == true
  if bar._msufMaxReady ~= true and not maxSecret and maxHP == nil then
    maxHP, maxSecret = ReadHealthMax(frame, unit)
  end
  ShowValue(bar, maxHP, absorb, maxSecret)
  if frame._msufPredictionOverAbsorbOverlay == true
    or frame._msufPredictionFullHealthStripe == true then
    UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, maxHP, absorb, true)
  end
end

-- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
function Prediction.UpdateHealthValue(frame, event, unit, seedHP, seedMaxHP)
  if not frame then return end
  if unit and issecretvalue(unit) == true then
    unit = frame.MSUFUnitKey
    seedHP, seedMaxHP = nil, nil
  elseif unit and unit ~= frame.MSUFUnitKey then
    return
  end
  unit = unit or frame.MSUFUnitKey
  local cfg = frame._msufPredictionRuntimeCfg
  if not cfg then
    local spec = frame.MSUFSpec
    cfg = spec and spec.prediction
    if cfg and cfg.enabled == true then CompilePredictionRuntime(frame, cfg, spec) end
  end
  if not (cfg and cfg.enabled == true)
    or cfg.test == true
    or frame._msufPredictionNeedsHealth ~= true
    or frame._msufPredictionMask == 0 then
    return
  end
  if UnitMissing(frame, unit, issecretvalue(unit) == true) then
    SuspendPrediction(frame, true)
    return
  end
  if frame._msufPredictionCacheReady ~= true
    or frame._msufPredictionCacheUnit ~= unit
    or frame._msufPredictionCacheCfg ~= cfg then
    HideOverAbsorbGlow(frame)
    return
  end
  frame._msufPredictionDisabled = nil
  if frame._msufPredictionMixedFollowClamp == true then
    return UpdateMixedFollowHealthValue(frame, unit, cfg, seedHP, seedMaxHP)
  end
  return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP,
    frame._msufPredictionAbsorb, true, nil,
    frame._msufPredictionAbsorbSecret == true)
end

-- Bound full-health-stripe follower. CompilePredictionRuntime installs this
-- only for the non-mixed stripe archetype, so its UNIT_HEALTH path never pays
-- the generic glow wrapper's feature tests or partial-overlay bucket branch.
-- It consumes only the absorb payload cached by the data-event owner.
-- hot path: kept whole (perf rule)
UpdateFullHealthStripeFast = function(frame, event, unit, seedHP, seedMaxHP)
  if not frame then return end
  if frame._msufPredictionHealthVisualActive ~= true then return end
  unit = unit or frame.MSUFUnitKey
  local cfg = frame._msufPredictionRuntimeCfg
  if issecretvalue(unit) == true
    or unit ~= frame.MSUFUnitKey
    or frame._msufPredictionDisabled == true
    or not cfg
    or frame._msufPredictionCacheReady ~= true
    or frame._msufPredictionCacheUnit ~= unit
    or frame._msufPredictionCacheCfg ~= cfg then
    return Prediction.UpdateHealthValue(frame, event, unit, seedHP, seedMaxHP)
  end

  local absorb = frame._msufPredictionAbsorb
  local absorbSecret = frame._msufPredictionAbsorbSecret == true
  -- The data-event owner opens _msufPredictionHealthVisualActive only for a
  -- plain positive absorb or, for this stripe archetype, a secret absorb. The
  -- validated warm cache therefore makes another type/value test redundant.

  local holder = frame.overAbsorbGlowBar
  local hpBar = frame.hpBar or frame.Health
  local reverse = frame._msufPredictionHpReverse == true
  if not (holder and hpBar
    and holder._msufOverAbsorbReverse == reverse
    and holder._msufOverAbsorbAnchor == hpBar) then
    return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, absorb, true,
      nil, absorbSecret)
  end

  -- A plain percent is already owned by Health. It is enough to resolve the
  -- full-health edge and, when partial over-absorb is enabled, lets the general
  -- threshold path reconstruct current health without another UnitHealth read.
  local pct = CachedHealthPercent(frame, unit)
  -- Health publishes only plain percentages into this comparison cache and
  -- clears both fields for protected values, so type is the complete gate.
  if type(pct) == "number" then
    if pct < 100 then
      if frame._msufPredictionOverAbsorbOverlay == true then
        return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, absorb, true,
          nil, absorbSecret)
      end
      HideOverAbsorbGlow(frame)
      return
    end
    SetOverAbsorbAlpha(holder, 1, false)
  else
    -- With the partial overlay on, protected health renders through the
    -- calculator flag in the general path.
    if frame._msufPredictionOverAbsorbOverlay == true then
      return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, absorb, true,
        nil, absorbSecret)
    end
    -- A protected percentage cannot be passed into LuaCurve:Evaluate from
    -- addon code: that call is tainted even though the value itself came from
    -- UnitHealthPercent. Re-enter the native API with the curve so Blizzard
    -- performs the secret evaluation in untainted execution.
    local alpha = FullHealthAlpha(unit)
    local alphaSecret = issecretvalue(alpha) == true
    if not alphaSecret then
      if type(alpha) ~= "number" then
        return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, absorb, true,
          nil, absorbSecret)
      end
      if alpha <= 0 then
        if frame._msufPredictionOverAbsorbOverlay == true then
          return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, absorb, true,
            nil, absorbSecret)
        end
        HideOverAbsorbGlow(frame)
        return
      end
    end
    SetOverAbsorbAlpha(holder, alpha, alphaSecret)
  end

  frame._msufPredictionFullHealthAlphaReady = true
  frame._msufPredictionFullHealthAlphaDirty = nil
  frame._msufPredictionFullHealthAlphaUnit = unit
  UngateOverAbsorbGlow(holder)
  if holder._msufShown ~= true then
    holder:SetShown(true)
    holder._msufShown = true
  end
end

-- hot path: kept whole (perf rule)
UpdateGlowHealthFast = function(frame, event, unit, seedHP, seedMaxHP)
  if not frame then return end
  -- The absorb-data event owns this gate. Most group members have no absorb,
  -- so reject their health ticks before unit/config/cache/secret inspection.
  if frame._msufPredictionHealthVisualActive ~= true then return end
  unit = unit or frame.MSUFUnitKey
  local cfg = frame._msufPredictionRuntimeCfg
  if issecretvalue(unit) == true
    or unit ~= frame.MSUFUnitKey
    or frame._msufPredictionDisabled == true
    or not cfg
    or frame._msufPredictionCacheReady ~= true
    or frame._msufPredictionCacheUnit ~= unit
    or frame._msufPredictionCacheCfg ~= cfg then
    return Prediction.UpdateHealthValue(frame, event, unit, seedHP, seedMaxHP)
  end
  if frame._msufPredictionAbsorbSecret == true then
    local holder = frame.overAbsorbGlowBar
    if holder and frame._msufPredictionOverAbsorbOverlay == true
      and holder._msufOverAbsorbReverse == frame._msufPredictionHpReverse
      and holder._msufOverAbsorbAnchor == (frame.hpBar or frame.Health) then
      frame._msufPredictionFullHealthAlphaDirty = true
      -- Only a correctly positioned holder can leave its protected glow
      -- to the queued writer. The drain retries if its plan paints no glow.
      if frame._msufPredictionQueued == true then
        frame._msufPredictionGlowDeferred = true
        return
      end
      if not ShowProtectedOverAbsorb(frame, holder, unit, false, true) then HideOverAbsorbGlow(frame) end
      return
    end
    return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, frame._msufPredictionAbsorb, true, nil, true)
  end
  -- UpdateHealthValue rationale: docs/uf-responsibility-notes.md.
  local absorb = frame._msufPredictionAbsorb
  local bar = frame.hpBar
  local pct = bar and bar._msufHealthPercentValue
  if type(pct) == "number"
    and bar._msufHealthPercentUnit == unit then
    local bucket = pct
    if frame._msufGlowTickBucket == bucket
      and frame._msufGlowTickAbsorb == absorb
      and frame._msufGlowTickUnit == unit then
      return
    end
    -- Only a new shield (bit 2 in Prediction_Plans) supersedes a plain
    -- health tick. A heal-only batch can change the overflow threshold.
    if frame._msufPredictionQueued == true and (frame._msufPredictionDirtyMask or 0) % 4 >= 2
      and CanDeferAbsorbGlow() then
      -- A previous protected alpha must be released by the plain health
      -- paint before a rebind can hide the glow for the new unit.
      local holder = frame.overAbsorbGlowBar
      if holder and not holder._msufOverAbsorbGlowGated then
        frame._msufPredictionGlowDeferred = true
        return
      end
    end
    frame._msufGlowTickBucket = bucket
    frame._msufGlowTickAbsorb = absorb
    frame._msufGlowTickUnit = unit
  else
    frame._msufGlowTickBucket = nil
    frame._msufGlowTickUnit = nil
  end
  return UpdateOverAbsorbGlow(frame, cfg, unit, seedHP, seedMaxHP, absorb, true,
    nil, false)
end

UpdateMixedFollowHealthFast = function(frame, event, unit, seedHP, seedMaxHP)
  if not frame then return end
  unit = unit or frame.MSUFUnitKey
  local cfg = frame._msufPredictionRuntimeCfg
  if issecretvalue(unit) == true
    or unit ~= frame.MSUFUnitKey
    or frame._msufPredictionDisabled == true
    or frame._msufPredictionMixedFollowClamp ~= true
    or not cfg
    or frame._msufPredictionCacheReady ~= true
    or frame._msufPredictionCacheUnit ~= unit
    or frame._msufPredictionCacheCfg ~= cfg then
    return Prediction.UpdateHealthValue(frame, event, unit, seedHP, seedMaxHP)
  end
  local holder = frame.overAbsorbGlowBar
  -- Only trust the glow holder's zero while overlay or stripe actually owns its payload.
  if (frame._msufPredictionOverAbsorbOverlay == true
      or frame._msufPredictionFullHealthStripe == true)
    and holder and holder._msufOverAbsorbValuePlain == true then
    local gateValue = holder._msufOverAbsorbValue
    if type(gateValue) ~= "number" or gateValue <= 0 then return end
  end
  return UpdateMixedFollowHealthValue(frame, unit, cfg, seedHP, seedMaxHP)
end

function Prediction.UpdateConnectionState(frame, event, unit, seedHP, seedMaxHP)
  if unit and issecretvalue(unit) == true then
    unit = frame and frame.MSUFUnitKey or nil
    seedHP, seedMaxHP = nil, nil
  elseif unit and frame and unit ~= frame.MSUFUnitKey then
    return UpdateFull(frame, event, unit, seedHP, seedMaxHP)
  end
  unit = unit or frame.MSUFUnitKey
  local cfg = frame._msufPredictionRuntimeCfg
  if not (cfg and cfg.enabled == true)
    or cfg.test == true
    or frame._msufPredictionMask == 0 then
    return UpdateFull(frame, event, unit, seedHP, seedMaxHP)
  end

  local connected, known
  if issecretvalue(unit) ~= true then connected, known = ReadConnectedCached(frame, unit) end
  if known ~= true then
    connected = nil
  elseif connected == false then
    return HideOfflinePrediction(frame, unit)
  end

  local connectionUnit = frame._msufPredictionConnectionUnit
  local cacheUnit = frame._msufPredictionCacheUnit
  if connected == true
    and issecretvalue(unit) ~= true
    and connectionUnit == unit
    and frame._msufPredictionConnectionOnline == true
    and frame._msufPredictionCacheReady == true
    and cacheUnit == unit
    and frame._msufPredictionCacheCfg == cfg then
    return
  end

  local result = UpdateFull(frame, event, unit, seedHP, seedMaxHP)
  if connected == true then
    frame._msufPredictionConnectionUnit = issecretvalue(unit) ~= true and unit or nil
    frame._msufPredictionConnectionOnline = true
  else
    frame._msufPredictionConnectionUnit = nil
    frame._msufPredictionConnectionOnline = nil
  end
  return result
end

-- A fixed shield keeps its geometry and amount. Only its overflow edge depends on healing.
local function UpdateHealEdge(frame, cfg, unit)
  if frame._msufPredictionCacheUnit ~= unit or frame._msufPredictionCacheCfg ~= cfg
    or frame._msufPredictionDisabled then return end
  if frame._msufPredictionAbsorbSecret == true
    and frame._msufPredictionOverAbsorbOverlay == true
    and not frame._msufPredictionFullHealthStripe then
    local holder = frame.overAbsorbGlowBar
    if holder and holder._msufOverAbsorbReverse == frame._msufPredictionHpReverse
      and holder._msufOverAbsorbAnchor == (frame.hpBar or frame.Health) then
      if not ShowProtectedOverAbsorb(frame, holder, unit, false, true) then HideOverAbsorbGlow(frame) end
      if not frame._msufPredictionQueued then frame._msufPredictionGlowDeferred = nil end
      return
    end
  end
  UpdateOverAbsorbGlow(frame, cfg, unit, nil, nil, frame._msufPredictionAbsorb, false, false,
    frame._msufPredictionAbsorbSecret == true, true)
  if not frame._msufPredictionQueued then frame._msufPredictionGlowDeferred = nil end
end

local function ApplyPredictionValues(frame, cfg, unit, cacheUnit, event, hp, maxHP,
    refreshHeal, refreshAbsorb, refreshHealAbsorb,
    showHeal, showAbsorb, showHealAbsorb, forceMax, maxSecret)
  -- Preserve the phase order and secret gates; see docs/uf-responsibility-notes.md.
  if forceMax == true then
    InvalidateHpGeometry(frame.hpBar or frame.Health)
    -- A bar without an amount is only hidden below, so every bar takes the new maximum here. The glow reads the
    -- cached one, which still belongs to the previous unit when the health element handed its reading over.
    frame._msufPredictionHealthMax = nil
    if not maxSecret and maxHP == nil then maxHP, maxSecret = ReadHealthMax(frame, unit, true) end
    SetBarRange(frame.incomingHealBar, maxHP, maxSecret)
    SetBarRange(frame.absorbBar, maxHP, maxSecret)
    SetBarRange(frame.healAbsorbBar, maxHP, maxSecret)
  end
  if refreshHeal then
    frame._msufPredictionIncoming = ReadIncomingHeals(frame, unit)
  end
  -- Keep the local sample until a reader or widget can change the frame.
  local absorb, absorbSecret
  if refreshAbsorb then
    if frame._msufPredictionMixedFollowClamp then
      absorb = ReadMixedFollowAbsorbs(frame, unit)
    else
      absorb = ReadAbsorb(unit)
    end
    frame._msufPredictionAbsorb = absorb
    absorbSecret = issecretvalue(absorb) == true
    if absorbSecret then
      frame._msufPredictionAbsorbSecret = true
      frame._msufPredictionHealthVisualActive = frame._msufPredictionFullHealthStripe or frame._msufPredictionOverAbsorbOverlay or nil
    else
      frame._msufPredictionAbsorbSecret = nil
      frame._msufPredictionHealthVisualActive = type(absorb) == "number" and absorb > 0 or nil
    end
  end
  if refreshHealAbsorb then
    frame._msufPredictionHealAbsorb = ReadHealAbsorbs(unit)
    absorbSecret = nil
  end
  if refreshHeal or refreshAbsorb or refreshHealAbsorb then
    frame._msufPredictionCacheReady = true
    frame._msufPredictionCacheUnit = cacheUnit
    frame._msufPredictionCacheCfg = cfg
    -- A prediction data event (absorb/heal/max) can change the overshield
    -- verdict at an unchanged health-percent bucket. Clear the steady-tick
    -- glow key so the next UNIT_HEALTH re-syncs through UpdateOverAbsorbGlow.
    frame._msufGlowTickBucket = nil
    frame._msufGlowTickUnit = nil
  end

  if showHeal and frame.incomingHealBar then
    local incoming = frame._msufPredictionIncoming
    if frame.incomingHealBar._msufMaxReady ~= true and not maxSecret and maxHP == nil then
      maxHP, maxSecret = ReadHealthMax(frame, unit)
    end
    ShowValue(frame.incomingHealBar, maxHP, incoming, maxSecret)
    absorbSecret = nil
  end

  if showAbsorb and frame.absorbBar then
    local absorbMode = frame._msufPredictionAbsorbMode
    if absorbMode == FOLLOW_HP or absorbMode == FOLLOW_HP_OVERFLOW then
      local healMode = frame._msufPredictionHealMode
      local follow = frame._msufPredictionHealActive == true
        and (healMode == FOLLOW_HP or healMode == FOLLOW_HP_OVERFLOW)
        and frame.incomingHealBar and frame.incomingHealBar._msufShown == true
        and frame.incomingHealBar or nil
      LayoutBarIfNeeded(frame, frame.absorbBar, 2, absorbMode,
        frame._msufPredictionAbsorbReverse, follow,
        frame._msufPredictionAbsorbHeight, frame._msufPredictionAbsorbOffsetY, forceMax ~= true)
      absorbSecret = nil
    end
    if frame.absorbBar._msufMaxReady ~= true and not maxSecret and maxHP == nil then
      maxHP, maxSecret = ReadHealthMax(frame, unit)
      absorbSecret = nil
    end
    if absorbSecret == nil then absorb = frame._msufPredictionAbsorb end
    if frame._msufShieldPulse and refreshAbsorb and not forceMax and cacheUnit and frame._msufPredictionCacheUnit == cacheUnit then
      ShieldPulse(frame, frame.absorbBar, absorb)
    end
    ShowValue(frame.absorbBar, maxHP, absorb, maxSecret, absorbSecret)
    if frame._msufPredictionOverAbsorbOverlay == true
      or frame._msufPredictionFullHealthStripe == true then
      local glowAbsorb = frame._msufPredictionAbsorb
      if refreshAbsorb == true and frame._msufPredictionMixedFollowClamp == true then
        glowAbsorb = ReadAbsorb(unit)
      end
      -- SetValue can dispatch another update before the glow reads its input.
      local glowAbsorbSecret = issecretvalue(glowAbsorb) == true
      local holder = frame.overAbsorbGlowBar
      local knownInactive = not glowAbsorbSecret and refreshAbsorb == true
        and frame._msufPredictionFullHealthStripe ~= true
        and (type(glowAbsorb) ~= "number" or glowAbsorb <= 0)
        and (holder == nil or (holder._msufShown == false
          and holder._msufOverAbsorbValuePlain == true
          and (type(holder._msufOverAbsorbValue) ~= "number"
            or holder._msufOverAbsorbValue <= 0)))
      -- The actual bars already have their new maximum and amounts. Only
      -- the protected edge may share this frame's pending shield paint.
      -- Keep the queued reads: restrictions can change before the drain.
      if glowAbsorbSecret and frame._msufPredictionQueued and event == "UNIT_MAXHEALTH" and not HealthStep
          and holder and holder._msufOverAbsorbGlowGated and (frame._msufPredictionDirtyMask or 0) % 4 >= 2
          and holder._msufOverAbsorbAnchor == (frame.hpBar or frame.Health)
          and holder._msufOverAbsorbReverse == frame._msufPredictionHpReverse
          and not frame._msufPredictionMixedFollowClamp and not frame._msufPredictionFullHealthStripe
          and frame._msufPredictionOverAbsorbOverlay and CanDeferAbsorbGlow() then
        -- Keep the native presence gate current even if the queued writer
        -- fails before reaching the edge. Only the alpha follows the queue.
        frame._msufPredictionGlowDeferred = true
        frame._msufPredictionFullHealthAlphaDirty = true
        holder:SetValue(glowAbsorb)
        holder._msufOverAbsorbValue, holder._msufOverAbsorbValuePlain = nil, nil
      elseif not knownInactive then
        UpdateOverAbsorbGlow(frame, cfg, unit, hp, maxHP, glowAbsorb,
          event == "UNIT_MAXHEALTH" or event == "UNIT_CONNECTION", refreshAbsorb == true, glowAbsorbSecret,
          cacheUnit ~= nil)
      end
      -- Commit only after native writes return. A reentrant enqueue owns
      -- its own pending edge, even if it arrived inside SetValue.
      if not frame._msufPredictionQueued then frame._msufPredictionGlowDeferred = nil end
    end
  elseif refreshHeal and cacheUnit and frame._msufPredictionOverAbsorbOverlay and frame._msufPredictionHealthVisualActive then
    UpdateHealEdge(frame, cfg, cacheUnit)
  end

  if showHealAbsorb and frame.healAbsorbBar then
    -- Prediction data changes only the bar value. Static geometry is owned by
    -- Apply; authoritative full/max refreshes retain the defensive repair.
    if forceMax == true then
      LayoutHealAbsorbBar(frame, frame.healAbsorbBar, 3, frame._msufPredictionHpReverse == true,
        frame._msufPredictionHealAbsorbMode,
        frame._msufPredictionHealAbsorbHeight, frame._msufPredictionHealAbsorbOffsetY)
    end
    if frame.healAbsorbBar._msufMaxReady ~= true and not maxSecret and maxHP == nil then
      maxHP, maxSecret = ReadHealthMax(frame, unit)
    end
    ShowValue(frame.healAbsorbBar, maxHP, frame._msufPredictionHealAbsorb, maxSecret)
  end
  -- Keep the public first result empty. Only a fresh range can feed
  -- immediate maximum text on the same percent-bar dispatch.
  if event == "UNIT_MAXHEALTH" then return nil, maxHP end
end

local function ApplyPreviewValues(frame, cfg, unit, showHeal, showAbsorb, showHealAbsorb,
  healthValue, incomingValue, absorbValue, healAbsorbValue)
  healthValue = healthValue or TEST_MAX
  incomingValue = incomingValue or TEST_INCOMING
  absorbValue = absorbValue or TEST_ABSORB
  healAbsorbValue = healAbsorbValue or TEST_HEAL_ABSORB
  local healMode = frame._msufPredictionHealMode or NormalizeAnchorMode(cfg.healAnchorMode, FOLLOW_HP)
  local absorbMode = frame._msufPredictionAbsorbMode or NormalizeAnchorMode(cfg.absorbAnchorMode, ABSORB_ANCHOR.RIGHT)
  if showHeal and frame.incomingHealBar then
    LayoutBar(frame, frame.incomingHealBar, 1, healMode, frame._msufPredictionHealReverse, nil,
      frame._msufPredictionHealHeight, frame._msufPredictionHealOffsetY)
    ShowValue(frame.incomingHealBar, TEST_MAX, incomingValue)
  elseif frame.incomingHealBar then
    HideBar(frame.incomingHealBar)
  end
  if showAbsorb and frame.absorbBar then
    if absorbMode == FOLLOW_HP or absorbMode == FOLLOW_HP_OVERFLOW then
      local follow = VisibleFollowBar(cfg, frame.incomingHealBar, healMode)
      LayoutBar(frame, frame.absorbBar, 2, absorbMode, frame._msufPredictionAbsorbReverse, follow,
        frame._msufPredictionAbsorbHeight, frame._msufPredictionAbsorbOffsetY)
    end
    ShowValue(frame.absorbBar, TEST_MAX, absorbValue)
    UpdateOverAbsorbGlow(frame, cfg, unit, healthValue, TEST_MAX, absorbValue, true, true)
  elseif frame.absorbBar then
    HideBar(frame.absorbBar)
    HideOverAbsorbGlow(frame)
  end
  if showHealAbsorb and frame.healAbsorbBar then
    LayoutHealAbsorbBar(frame, frame.healAbsorbBar, 3, frame._msufPredictionHpReverse == true,
      frame._msufPredictionHealAbsorbMode,
      frame._msufPredictionHealAbsorbHeight, frame._msufPredictionHealAbsorbOffsetY)
    ShowValue(frame.healAbsorbBar, TEST_MAX, healAbsorbValue)
  elseif frame.healAbsorbBar then
    HideBar(frame.healAbsorbBar)
  end
end

--- The optional values are percentages of the bar (0..100); a preview that owns its sample passes them.
function Prediction.ApplyPreview(frame, healthValue, incoming, absorb, healAbsorb)
  local cfg = frame and frame._msufPredictionRuntimeCfg
  if not (cfg and cfg.enabled == true) then return false end
  if cfg.test == true then
    UpdateFull(frame, "MSUF_PREDICTION_PREVIEW", frame.MSUFUnitKey)
    return true
  end
  frame._msufPredictionDisabled = nil
  ApplyPreviewValues(frame, cfg, frame.MSUFUnitKey,
    cfg.heal == true, cfg.absorb == true, cfg.healAbsorb == true,
    healthValue, incoming or PREVIEW_INCOMING, absorb or PREVIEW_ABSORB, healAbsorb or PREVIEW_HEAL_ABSORB)
  return true
end
UF.ApplyPredictionPreview = Prediction.ApplyPreview

--- Scene form: incoming heal, absorb and heal absorb from a sample, as percents of the health maximum.
function Prediction.PaintSample(frame, healthValue, incoming, absorb, healAbsorb)
  local cfg = frame and frame._msufPredictionRuntimeCfg
  if not (cfg and cfg.enabled == true) then return false end
  frame._msufPredictionDisabled = nil
  ApplyPreviewValues(frame, cfg, frame.MSUFUnitKey, cfg.heal == true, cfg.absorb == true, cfg.healAbsorb == true,
    healthValue, incoming, absorb, healAbsorb)
  return true
end

-- Values-only companion for an owner's animation clock. Native follow anchors track the health texture themselves.
function Prediction.PaintSampleData(frame, healthValue, incoming, absorb, healAbsorb)
  local cfg = frame._msufPredictionRuntimeCfg
  if not (cfg and cfg.enabled) then return false end
  if cfg.heal and frame.incomingHealBar then ShowValue(frame.incomingHealBar, TEST_MAX, incoming) end
  if cfg.absorb and frame.absorbBar then
    ShowValue(frame.absorbBar, TEST_MAX, absorb)
    UpdateOverAbsorbGlow(frame, cfg, frame.MSUFUnitKey, healthValue, TEST_MAX, absorb, true, true)
  end
  if cfg.healAbsorb and frame.healAbsorbBar then ShowValue(frame.healAbsorbBar, TEST_MAX, healAbsorb) end
  return true
end

UpdateFull = function(frame, event, unit, seedHP, seedMaxHP, boundUnit, trustedActive)
  local unitSecret = false
  if boundUnit == true then
    unit = frame.MSUFUnitKey
  elseif issecretvalue(unit) == true or (unit and frame and unit ~= frame.MSUFUnitKey) then
    unit = frame and frame.MSUFUnitKey or nil
    unitSecret = issecretvalue(unit) == true
    seedHP, seedMaxHP = nil, nil
  elseif not unit then
    unit = frame.MSUFUnitKey
    unitSecret = issecretvalue(unit) == true
  end
  local cfg = frame._msufPredictionRuntimeCfg
  if trustedActive ~= true then
    local spec
    if not cfg then
      spec = frame.MSUFSpec
      cfg = spec and spec.prediction
    end
    if not (cfg and cfg.enabled == true) then
      SuspendPrediction(frame)
      return
    end
    if frame._msufPredictionRuntimeCfg ~= cfg then
      CompilePredictionRuntime(frame, cfg, spec or frame.MSUFSpec)
    end
    if cfg.test ~= true and frame._msufPredictionMask == 0 then
      SuspendPrediction(frame)
      return
    end
    if cfg.test ~= true then
      if event == "UNIT_HEAL_PREDICTION" and frame._msufPredictionHealActive ~= true then
        return
      elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" and frame._msufPredictionAbsorbActive ~= true then
        return
      elseif event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" and frame._msufPredictionHealAbsorbActive ~= true then
        return
      elseif event == "UNIT_HEALTH" and frame._msufPredictionNeedsHealth ~= true then
        return
      end
    end

    if cfg.test ~= true and UnitMissing(frame, unit, unitSecret) then
      SuspendPrediction(frame, true)
      return
    end
  end
  frame._msufPredictionDisabled = nil

  if trustedActive ~= true and cfg.test == true then
    local explicitTests = cfg.healTest ~= nil or cfg.absorbTest ~= nil or cfg.healAbsorbTest ~= nil
    ApplyPreviewValues(frame, cfg, unit,
      cfg.healTest == true or not explicitTests,
      cfg.absorbTest == true or not explicitTests,
      cfg.healAbsorbTest == true or not explicitTests)
    return
  end

  local cacheUnit = frame._msufPredictionCacheUnit
  local cacheReady = frame._msufPredictionCacheReady == true
    and unitSecret ~= true
    and cacheUnit == unit
    and frame._msufPredictionCacheCfg == cfg
  local plans = frame._msufPredictionEventPlans
  local plan = event and plans and plans[event]
  local pendingMask = frame._msufPredictionDirtyMask
  if pendingMask then
    local eventBit = PREDICTION_DATA_EVENT_BITS[event]
    if eventBit then
      if (pendingMask % (eventBit * 2)) < eventBit then
        pendingMask = pendingMask + eventBit
      end
      frame._msufPredictionDirtyMask = nil
      event = PREDICTION_DIRTY_PLAN_KEYS[pendingMask]
      plan = plans and plans[event]
    elseif not plan then
      -- A full refresh already covers every queued prediction component.
      frame._msufPredictionDirtyMask = nil
    end
  end
  -- Compiled event plans always have work. Only a full plan may be
  -- empty. Keep the queued read after MAXHEALTH: restrictions or values
  -- can change before the native driver runs.
  if plan and cacheReady and plan ~= frame._msufPredictionFullPlan then
    return ApplyPredictionValues(frame, cfg, unit, unit, event, seedHP, seedMaxHP,
      plan[PLAN_REFRESH_HEAL], plan[PLAN_REFRESH_ABSORB], plan[PLAN_REFRESH_HEAL_ABSORB],
      plan[PLAN_SHOW_HEAL], plan[PLAN_SHOW_ABSORB], plan[PLAN_SHOW_HEAL_ABSORB],
      plan[PLAN_FORCE_MAX], issecretvalue(seedMaxHP) == true)
  end
  if not plan and event and GATED_PREDICTION_EVENTS[event] then return end
  plan = frame._msufPredictionFullPlan
  if not plan then return end
  if unitSecret ~= true then
    local connected, known = ReadConnectedCached(frame, unit)
    if known == true and connected == false then return HideOfflinePrediction(frame, unit) end
  end
  if frame._msufPredictionConnectionOnline == false then frame._msufPredictionConnectionOnline = nil end
  -- Unit change, faction change or a cold cache: the one hostility decision.
  ResolveOverAbsorbOverlay(frame, cfg, unit, unitSecret)
  -- The token stays the same when the unit behind it changes, so its alpha is stale.
  frame._msufPredictionFullHealthAlphaDirty = true
  local refreshHeal = plan[PLAN_REFRESH_HEAL]
  local refreshAbsorb = plan[PLAN_REFRESH_ABSORB]
  local refreshHealAbsorb = plan[PLAN_REFRESH_HEAL_ABSORB]
  local showHeal = plan[PLAN_SHOW_HEAL]
  local showAbsorb = plan[PLAN_SHOW_ABSORB]
  local showHealAbsorb = plan[PLAN_SHOW_HEAL_ABSORB]
  local forceMax = plan[PLAN_FORCE_MAX]

  if not (refreshHeal or refreshAbsorb or refreshHealAbsorb or showHeal or showAbsorb or showHealAbsorb) then
    return
  end

  return ApplyPredictionValues(frame, cfg, unit, unitSecret ~= true and unit or nil,
    event, seedHP, seedMaxHP, refreshHeal, refreshAbsorb, refreshHealAbsorb,
    showHeal, showAbsorb, showHealAbsorb, forceMax, issecretvalue(seedMaxHP) == true)
end

-- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
-- hot path: kept whole (perf rule)
UpdateBoundPredictionData = function(frame, mask)
  -- Mask 2 updates only the shield. The side-anchored glow writer (key 2)
  -- has no healing layout or mixed clamp, even in a multi-bar profile.
  if mask == 2 and frame._msufPredictionOverAbsorbOverlay == true
    and not frame._msufPredictionFollowAbsorb and not frame._msufPredictionFullHealthStripe then
    return absorbDataWriters[2](frame, mask)
  end
  local unit = frame.MSUFUnitKey
  local cfg = frame._msufPredictionRuntimeCfg
  local plans = frame._msufPredictionEventPlans
  local event = PREDICTION_DIRTY_PLAN_KEYS[mask]
  local plan = event and plans and plans[mask]
  if not plan
    or not cfg
    or frame._msufPredictionDisabled == true
    or frame._msufPredictionCacheReady ~= true
    or frame._msufPredictionCacheUnit ~= unit
    or frame._msufPredictionCacheCfg ~= cfg then
    return UpdateFull(frame, event or mask, unit, nil, nil, true)
  end

  -- Only a seeded, independent bar can skip the multi-bar plan. A shield
  -- following an incoming heal still needs its layout and glow updated.
  local bar
  if mask == 1 and not plan[PLAN_SHOW_ABSORB] then
    bar = frame.incomingHealBar
  elseif mask == 4 then
    bar = frame.healAbsorbBar
  end
  if bar and bar._msufMaxReady == true then
    frame._msufGlowTickBucket, frame._msufGlowTickUnit = nil, nil
    if mask == 4 then
      local value = ReadHealAbsorbs(unit)
      frame._msufPredictionHealAbsorb = value
      return ShowValue(bar, nil, value, false)
    end
    local value = ReadIncomingHeals(frame, unit)
    local secret = issecretvalue(value) == true
    local updateEdge = frame._msufPredictionOverAbsorbOverlay and frame._msufPredictionHealthVisualActive
      and (secret or not bar._msufValuePlain or bar._msufValue ~= value or frame._msufPredictionGlowDeferred)
    frame._msufPredictionIncoming = value
    ShowValue(bar, nil, value, false, secret)
    if updateEdge then UpdateHealEdge(frame, cfg, unit) end
    return
  end

  return ApplyPredictionValues(frame, cfg, unit, unit, nil, nil, nil,
    plan[PLAN_REFRESH_HEAL], plan[PLAN_REFRESH_ABSORB], plan[PLAN_REFRESH_HEAL_ABSORB],
    plan[PLAN_SHOW_HEAL], plan[PLAN_SHOW_ABSORB], plan[PLAN_SHOW_HEAL_ABSORB], false, false)
end

-- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
local function CreateAbsorbDataWriter(followAbsorb, withGlow, fullStripe)
  -- hot path: kept whole (perf rule)
  return function(frame, mask)
    local unit = frame.MSUFUnitKey
    local cfg = frame._msufPredictionRuntimeCfg
    local plans = frame._msufPredictionEventPlans
    -- The writer is already bound. Only check that this mask has a plan.
    local event = PREDICTION_DIRTY_PLAN_KEYS[mask]
    if not event or not plans or not plans[mask]
      or not cfg
      or frame._msufPredictionDisabled == true
      or frame._msufPredictionCacheReady ~= true
      or frame._msufPredictionCacheUnit ~= unit
      or frame._msufPredictionCacheCfg ~= cfg then
      return UpdateFull(frame, event or mask, unit, nil, nil, true)
    end

    local absorb = ReadAbsorb(unit)
    frame._msufPredictionAbsorb = absorb
    local absorbSecret = issecretvalue(absorb) == true
    if absorbSecret then
      frame._msufPredictionAbsorbSecret = true
      frame._msufPredictionHealthVisualActive = fullStripe or frame._msufPredictionOverAbsorbOverlay or nil
    else
      frame._msufPredictionAbsorbSecret = nil
      frame._msufPredictionHealthVisualActive = type(absorb) == "number" and absorb > 0 or nil
    end
    -- The guard already established CacheReady/Unit/Cfg. Only the glow's
    -- health-tick dedupe becomes stale when its absorb payload changes.
    frame._msufGlowTickBucket, frame._msufGlowTickUnit = nil, nil

    local bar = frame.absorbBar
    if not bar then return end
    if followAbsorb then
      LayoutBarIfNeeded(frame, bar, 2, frame._msufPredictionAbsorbMode,
        frame._msufPredictionAbsorbReverse, nil,
        frame._msufPredictionAbsorbHeight, frame._msufPredictionAbsorbOffsetY, true)
    end
    local maxHP, maxSecret = nil, false
    if bar._msufMaxReady ~= true then
      maxHP, maxSecret = ReadHealthMax(frame, unit, false)
      -- A nested update can replace both the value and its classification.
      absorb, absorbSecret = frame._msufPredictionAbsorb, nil
    end
    if frame._msufShieldPulse then ShieldPulse(frame, bar, absorb) end
    ShowValue(bar, maxHP, absorb, maxSecret, absorbSecret)
    if withGlow then
      -- SetValue can switch layouts. A mixed layout clamps the bar, but
      -- the glow still uses the entire shield, as in ApplyPredictionValues.
      if frame._msufPredictionMixedFollowClamp then
        absorb = ReadAbsorb(unit)
      else
        absorb = frame._msufPredictionAbsorb
      end
      absorbSecret = issecretvalue(absorb) == true
      local holder = frame.overAbsorbGlowBar
      -- Protected side-anchored edge with HealthStep skips UpdateOverAbsorbGlow.
      if HealthStep and absorbSecret and not fullStripe
        and not frame._msufPredictionFullHealthStripe
        and frame._msufPredictionOverAbsorbOverlay == true
        and holder and holder._msufOverAbsorbReverse == frame._msufPredictionHpReverse
        and holder._msufOverAbsorbAnchor == (frame.hpBar or frame.Health) then
        if not ShowProtectedOverAbsorb(frame, holder, unit, false, true) then HideOverAbsorbGlow(frame) end
      -- Only a known zero on an already empty, hidden edge can skip the paint.
      elseif absorbSecret or frame._msufPredictionFullHealthStripe
        or not ((type(absorb) ~= "number" or absorb <= 0)
          and (holder == nil or (holder._msufShown == false
            and holder._msufOverAbsorbValuePlain == true
            and (type(holder._msufOverAbsorbValue) ~= "number" or holder._msufOverAbsorbValue <= 0)))) then
        UpdateOverAbsorbGlow(frame, cfg, unit, nil, maxHP, absorb, false, true, absorbSecret, true)
      end
      if not frame._msufPredictionQueued then frame._msufPredictionGlowDeferred = nil end
    end
  end
end

absorbDataWriters = {
  [1] = CreateAbsorbDataWriter(true, false, false),
  [2] = CreateAbsorbDataWriter(false, true, false),
  [3] = CreateAbsorbDataWriter(true, true, false),
  [6] = CreateAbsorbDataWriter(false, true, true),
  [7] = CreateAbsorbDataWriter(true, true, true),
}

QueuePredictionDataEvent, CancelQueuedPrediction, CanDeferAbsorbGlow = Providers.RequireFactory("PredictionQueue")(
  PREDICTION_DATA_EVENT_BITS, PREDICTION_DIRTY_PLAN_KEYS, UpdateFull, UpdateGlowHealthFast
)

function Prediction.Update(frame, event, unit, seedHP, seedMaxHP)
  if event == "UNIT_HEALTH" then
    return Prediction.UpdateHealthValue(frame, event, unit, seedHP, seedMaxHP)
  end
  if event == "UNIT_CONNECTION" then
    return Prediction.UpdateConnectionState(frame, event, unit, seedHP, seedMaxHP)
  end
  return UpdateFull(frame, event, unit, seedHP, seedMaxHP)
end

function Prediction.SelectEventUpdate(frame, _spec, event)
  if PREDICTION_DATA_EVENT_BITS[event] then
    return QueuePredictionDataEvent
  elseif event == "UNIT_HEALTH" then
    return frame and frame._msufUpdatePredictionHealthValue or Prediction.UpdateHealthValue
  elseif event == "UNIT_CONNECTION" then
    return Prediction.UpdateConnectionState
  end
  return UpdateFull
end
Prediction.NoDispatchUpdates = { [QueuePredictionDataEvent] = true }
Prediction.UpdateFull = UpdateFull
Prediction.QueuePredictionDataEvent = QueuePredictionDataEvent
Prediction.UpdateGlowHealthFast = UpdateGlowHealthFast
Prediction.UpdateFullHealthStripeFast = UpdateFullHealthStripeFast
Prediction.UpdateMixedFollowHealthFast = UpdateMixedFollowHealthFast
-- Core may omit this follower entirely while the absorb-data owner says there
-- is no health-dependent glow/stripe to render.
Prediction.HealthVisualGateUpdates = {
  [UpdateGlowHealthFast] = true,
  [UpdateFullHealthStripeFast] = true,
}

--- Reseed live prediction values after Blizzard has finalized world/unit data.
function Prediction.RefreshVisible(reason)
  if InCombatLockdown and InCombatLockdown() then return false end
  local frames = UF and UF.attachedFrameList
  if type(frames) ~= "table" then return false end

  local did = false
  local PublicGlobals = MSUF.PublicGlobals
  reason = reason or "MSUF_PREDICTION_WORLD_ENTRY"
  for i = 1, #frames do
    local frame = frames[i]
    local active = frame and frame._msufActiveElements
    local update = frame and frame._msufUpdatePrediction
    local visible = frame and frame._msufCoreVisible
    if frame
      and frame._msufCoreSpecEnabled ~= false
      and (not UF.IsUnitToken or UF.IsUnitToken(frame.MSUFUnitKey))
      and active and active.Prediction == true
      and type(update) == "function"
      and (visible == true
        or PublicGlobals.MSUF_PreviewTestMode == true
        or PublicGlobals.MSUF_BossTestMode == true
        or PublicGlobals.MSUF2_BossUnitframePreviewActive == true
        or (visible == nil and (not frame.IsVisible or frame:IsVisible()))) then
      -- Direct element refreshes do not pass through BeginFrameEvent. Invalidate
      -- a possibly pre-world UnitExists snapshot so UnitMissing reads live state.
      local state = frame._msufUnitState
      if state then state.ready = false end
      update(frame, reason, frame.MSUFUnitKey)
      did = true
    end
  end
  return did
end

UF.RefreshVisiblePredictions = Prediction.RefreshVisible

local function FlushWorldEntryPredictionSeed()
  Prediction.RefreshVisible("MSUF_PREDICTION_WORLD_ENTRY")
end

local function OnPredictionWorldEntry()
  if not ActivatePredictionLifecycle or not Prediction._msufActiveLifecycleCount
    or Prediction._msufActiveLifecycleCount <= 0 then return end
  Providers.ScheduleOnce("UF_PREDICTION_WORLD_ENTRY", FlushWorldEntryPredictionSeed)
end

local predictionWorldEventRegistered
local PREDICTION_WORLD_EVENT_KEY = "MSUF_UF_PREDICTION_WORLD_ENTRY"

local function SyncPredictionWorldEvent()
  local shouldRegister = (Prediction._msufActiveLifecycleCount or 0) > 0
  if shouldRegister then
    if predictionWorldEventRegistered == true then return end
    if Providers.EventBusRegister("PLAYER_ENTERING_WORLD", PREDICTION_WORLD_EVENT_KEY, OnPredictionWorldEntry) ~= false then
      predictionWorldEventRegistered = true
    end
    return
  end
  if predictionWorldEventRegistered == true then
    Providers.EventBusUnregister("PLAYER_ENTERING_WORLD", PREDICTION_WORLD_EVENT_KEY)
    predictionWorldEventRegistered = nil
  end
end

ActivatePredictionLifecycle = function(frame)
  if frame._msufPredictionLifecycleActive == true then
    SyncPredictionWorldEvent()
    return
  end
  frame._msufPredictionLifecycleActive = true
  Prediction._msufActiveLifecycleCount = (Prediction._msufActiveLifecycleCount or 0) + 1
  SyncPredictionWorldEvent()
end

DeactivatePredictionLifecycle = function(frame)
  if frame._msufPredictionLifecycleActive ~= true then return end
  frame._msufPredictionLifecycleActive = nil
  local count = (Prediction._msufActiveLifecycleCount or 1) - 1
  if count < 0 then count = 0 end
  Prediction._msufActiveLifecycleCount = count
  SyncPredictionWorldEvent()
end

-- A sole prediction listener consumes only the frame and event. Its writer
-- resolves the bound unit when it runs, so it needs no unit-routing wrapper.
if UF.RouteCompiler then
  local compiler = UF.RouteCompiler
  local BeginFrameEvent, EndFrameEvent = compiler.BeginFrameEvent, compiler.EndFrameEvent
  local function UpdateShieldAndText(frame, event, unit)
    BeginFrameEvent(frame, event)
    local token, source = frame._msufDispatchToken, frame.MSUFUnitKey
    -- Only a synchronous, unclamped shield is the same sample as its text.
    local absorb, sampled
    if frame._msufPredictionFlushData == FlushFlatPrediction then
      absorb, sampled = FlushFlatPrediction(frame, 2)
    else
      QueuePredictionDataEvent(frame, event)
    end
    -- Rebinding retires this dispatch. A nested update on the same unit
    -- invalidates its sample, so let the text owner read the latest value.
    local bound = frame.MSUFUnitKey
    if issecretvalue(source) or issecretvalue(bound) or bound ~= source then
      return EndFrameEvent(frame)
    end
    if sampled and token == frame._msufDispatchToken and issecretvalue(unit) ~= true
        and (unit == nil or unit == bound) and frame._msufPredictionFlushData == FlushFlatPrediction then
      MSUF.UFText.UpdateAbsorb(frame, event, bound, false, absorb, true)
    else
      if issecretvalue(unit) or unit == nil then unit = bound end
      MSUF.UFText.UpdateAbsorb(frame, event, unit)
    end
    EndFrameEvent(frame)
  end
  local function CompileDataRoute(_, event, list, target)
    if list[1] ~= QueuePredictionDataEvent then return end
    if #list == 2 then return QueuePredictionDataEvent end
    if event == "UNIT_ABSORB_AMOUNT_CHANGED" and #list == 4 and not target and not list[2] and not list[4]
        and UnitGetTotalAbsorbs and MSUF.UFText and MSUF.UFText.UnitGetTotalAbsorbs == UnitGetTotalAbsorbs
        and list[3] == MSUF.UFText.UpdateAbsorb then
      return UpdateShieldAndText
    end
  end
  compiler.Cache.sharedRoutes[UpdateShieldAndText] = true
  compiler.Cache.sharedRoutes[QueuePredictionDataEvent] = true
  UF.RegisterRoute("prediction", CompileDataRoute, 20, PREDICTION_DATA_EVENT_BITS)
end

Prediction.Routes = { events = true, identity = true }
UF.RegisterElement("Prediction", Prediction)
