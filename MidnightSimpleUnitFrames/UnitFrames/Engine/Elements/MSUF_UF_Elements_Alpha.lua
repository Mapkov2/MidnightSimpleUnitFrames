-- UF alpha element: applies frame opacity, range fade handoff, and visibility alpha rules.
-- Keep live alpha updates cheap; range and combat deferral belong to dedicated runtime modules.
local _, MSUF = ...

local ExportPublic = MSUF.ExportPublic

local Visuals = MSUF.UFVisuals or {}
local UF = Visuals.UF or MSUF.UF

-- Unitframe alpha element.
-- Combines configured opacity, range fade, combat/target modifiers, and linked castbar alpha.
-- Keep this as a visual-only layer; load conditions decide whether frames exist/show.
local tonumber = Visuals.tonumber or tonumber
local EMPTY_EVENTS = Visuals.EMPTY_EVENTS or {}
local Clamp01 = Visuals.Clamp01
local SetFrameAlpha = Visuals.SetFrameAlpha
local SetAlphaCached = Visuals.SetAlphaCached
local Appearance = UF.Appearance
local CreateFrame = CreateFrame
-- The one combat-state source (Kernel/MSUF_Util.lua). Asking it with the
-- regen event also marks the combat edge for the group pokes below.
local InCombat = MSUF.Util.InCombat
local issecretvalue = issecretvalue
local EvaluateColorValueFromBoolean = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean
local ScheduleOnce = MSUF.Require("MSUF_ScheduleOnce", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Alpha.lua")
local RefreshAllUnitAlphas = MSUF.Require("MSUF_RefreshAllUnitAlphas", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Alpha.lua")

-- Token providers are captured once from the owned namespace after Kernel/Util.
-- Standalone fixtures load the same real Bootstrap/Util provider graph.
local GetBossIndexFromToken = MSUF.Require("GetBossIndexFromToken", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Alpha.lua", MSUF.Public)
local GetArenaIndexFromToken = MSUF.Require("GetArenaIndexFromToken", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Alpha.lua", MSUF.Public)

-- Retail live SimpleFrame/CurveUtil APIs accept protected booleans and alpha
-- components. Select both conditions natively, retaining the ordinary spell
-- fallback for unchecked units. Never compare/cache the selected alpha.
local function SetRangeBooleanAlpha(obj, frame, inAlpha, outAlpha, field, hasShared, sharedAlpha)
  if not (obj and obj.SetAlphaFromBoolean) then return nil, false end
  local inRange = frame._msufRangeBooleanValue
  if frame._msufRangeBooleanCheckedSecret == true then
    local fallbackAlpha = frame._msufRangeBooleanFallback == false and outAlpha or inAlpha
    if obj._msufAppearance then
      Appearance.WriteBoolean(obj, inRange, inAlpha, outAlpha, frame._msufRangeBooleanChecked, fallbackAlpha, true)
    else
      local rangeAlpha
      if hasShared == true then
        rangeAlpha = sharedAlpha
      else
        rangeAlpha = EvaluateColorValueFromBoolean(inRange, inAlpha, outAlpha)
      end
      obj:SetAlphaFromBoolean(frame._msufRangeBooleanChecked, rangeAlpha, fallbackAlpha)
      if field then obj[field] = nil end
      return rangeAlpha, true
    end
  elseif obj._msufAppearance then
    Appearance.WriteBoolean(obj, inRange, inAlpha, outAlpha)
  else
    obj:SetAlphaFromBoolean(inRange, inAlpha, outAlpha)
  end
  if field then obj[field] = nil end -- the ordinary numeric writer must restore this lane later
  return nil, false
end


local Alpha = {}
Appearance.EvaluateBoolean = EvaluateColorValueFromBoolean

-- Out-of-combat fade driver. The regen pair is registered only while at least
-- one frame's compiled spec carries oocFade, so a profile without the feature
-- pays nothing. In combat oocInCombat short-circuits OocMul to 1, which makes
-- the composition byte-identical to the pre-feature values; the only work a
-- combat transition costs is one coalesced RequestRefresh pass.
local oocInCombat = false
local oocFrames = {}
local oocFrameCount = 0
local oocDriver
local editModeAlphaFrames = setmetatable({}, { __mode = "k" })

-- Stateless per-apply resolve: no per-frame ooc state can race the range
-- writer, so refresh ordering across regen/range events cannot matter.
local function OocMul(cfg)
  if oocInCombat
    or not cfg
    or cfg.oocFade ~= true
    or MSUF_UnitEditModeActive == true then
    return 1
  end
  return Clamp01(cfg.oocAlpha, 0.5)
end
-- Group frames own their whole-frame alpha in the GroupRangeFade element
-- (cfg.externalOoc); it composes this mul itself via CoreAlpha.
UF.OocFadeMul = OocMul

local function RefreshOocFrames(includeEditModeAlpha)
  for frame in pairs(oocFrames) do
    local poke = frame._msufUpdateGroupRangeConnection
    if poke then
      poke(frame, "MSUF_OOC")
      if includeEditModeAlpha == true and editModeAlphaFrames[frame] then
        Alpha.Update(frame, "MSUF_EDIT_MODE_ALPHA")
      end
    else
      Alpha.Update(frame, "MSUF_OOC")
    end
  end
  if includeEditModeAlpha == true then
    for frame in pairs(editModeAlphaFrames) do
      if not oocFrames[frame] then
        local poke = frame._msufUpdateGroupRangeConnection
        if poke then poke(frame, "MSUF_EDIT_MODE_ALPHA")
        else Alpha.Update(frame, "MSUF_EDIT_MODE_ALPHA") end
        -- GroupRangeFade owns the frame and range alpha, while this element
        -- owns the configured health fill alpha. Refresh both lanes on entry.
        if poke then Alpha.Update(frame, "MSUF_EDIT_MODE_ALPHA") end
      end
    end
  end
end
UF.RefreshOocFadeFrames = RefreshOocFrames

local function OocCombatFlip(entering)
  if oocInCombat == entering then
    return
  end
  oocInCombat = entering
  -- Write the tracked frames directly instead of Alpha.RequestRefresh():
  -- that path funnels into UF.RefreshElements, which DEFERS entirely while
  -- InCombat() (menu combat quiescence), so the un-fade on combat start
  -- would queue until regen and never show in combat. Alpha writes are not
  -- protected, so the direct per-frame update is combat-safe, cheaper (only
  -- tracked frames), and lands in the same frame as the regen event.
  RefreshOocFrames()
end

local function OocSyncDriver()
  local want = oocFrameCount > 0
  if want and not oocDriver then
    oocDriver = CreateFrame("Frame")
    oocDriver:SetScript("OnEvent", function(_, event)
      -- InCombat(event) also marks PLAYER_REGEN_DISABLED for the pokes:
      -- a group member's offline fade asks InCombat("MSUF_OOC") before the
      -- lockdown starts.
      OocCombatFlip(InCombat(event) == true)
    end)
  end
  if not oocDriver or (oocDriver._msufActive == true) == want then
    return
  end
  oocDriver._msufActive = want or nil
  if want then
    -- Event-tracked from here on; seed from the lockdown state because a
    -- /reload or profile swap can happen mid-combat.
    oocInCombat = InCombat() == true
    oocDriver:RegisterEvent("PLAYER_REGEN_DISABLED")
    oocDriver:RegisterEvent("PLAYER_REGEN_ENABLED")
  else
    oocDriver:UnregisterEvent("PLAYER_REGEN_DISABLED")
    oocDriver:UnregisterEvent("PLAYER_REGEN_ENABLED")
  end
end

local function OocTrackFrame(frame, hasOoc)
  local hadOoc = oocFrames[frame] == true
  if hasOoc == hadOoc then
    return
  end
  oocFrames[frame] = hasOoc or nil
  oocFrameCount = oocFrameCount + (hasOoc and 1 or -1)
  if oocFrameCount < 0 then oocFrameCount = 0 end
  OocSyncDriver()
end

-- Resolved castbar per unit key, so the global reads and the "MSUF_BossCastbar"
-- concat happen once per unit instead of on every alpha/range update.
--   * A resolved MSUF-owned handle is terminal: MSUF_CreateCastBar only runs
--     while the global is still nil, EnsureBossCastbars returns the existing
--     pool, and nothing ever clears _msufCastbarDriver -- so no invalidation
--     point exists or is needed for a positive hit.
--   * `false` marks a unit that structurally cannot own a castbar (anything
--     that is not target/focus/bossN/arenaN). That verdict is pure, so it is cached.
--   * A *missing* target/focus/boss/arena castbar is never cached: those frames are
--     built lazily when the feature is switched on, so that leg stays
--     late-bound and re-resolves until the driver has published its global.
local castbarCache = {}
-- Castbars publish the boss pool only through ExportPublic (Castbars.PublicAPI.Publish),
-- so the Public mirror is live and the miss path below makes no lookup call.
local PublicAPI = MSUF.Public

local function CastbarForUnit(unit)
  if not unit then
    return nil
  end
  local cached = castbarCache[unit]
  if cached ~= nil then
    return cached or nil
  end

  if unit == "target" then
    local castbar = MSUF.Castbars.Frames.Get("target")
    if castbar then
      castbarCache[unit] = castbar
      return castbar
    end
    return nil
  elseif unit == "focus" then
    local castbar = MSUF.Castbars.Frames.Get("focus")
    if castbar then
      castbarCache[unit] = castbar
      return castbar
    end
    return nil
  end

  local index = GetBossIndexFromToken(unit)
  if not index then
    local arenaIndex = GetArenaIndexFromToken(unit)
    if not arenaIndex then
      castbarCache[unit] = false
      return nil
    end
    -- Castbars/MSUF_ArenaCastbars.lua loads after the elements; its pool
    -- builds the arenaN bars when the feature is on (UIParent children).
    local pools = MSUF.Castbars and MSUF.Castbars.Pools
    local arenaPool = pools and pools.kinds and pools.kinds.arena
    local castbar = arenaPool and arenaPool.Bar(arenaIndex)
    if castbar then
      castbarCache[unit] = castbar
    end
    return castbar
  end

  local bossCastbars = PublicAPI.BossCastbars
  local castbar = (bossCastbars and bossCastbars[index])
    or _G["MSUF_BossCastbar" .. index]
  if castbar then
    castbarCache[unit] = castbar
  end
  return castbar
end

local function CastbarRangeAlpha(frame, mul)
  if not frame then
    return 1
  end
  local rangeActive = frame._msufAlphaRangeActive
  local rangeHealthLayer = frame._msufAlphaRangeHealthLayer
  if rangeActive ~= nil or rangeHealthLayer ~= nil then
    if rangeActive ~= true or rangeHealthLayer == true then
      return 1
    end
    return Clamp01(mul, 1)
  end
  local spec = frame.MSUFSpec
  local range = spec and spec.range
  if not (range and range.active == true) or range.layerMode == "health" then
    return 1
  end
  return Clamp01(mul, 1)
end

local function ApplyCastbarRangeAlpha(frame, mul, force, sharedIn, sharedOut, hasShared, sharedAlpha)
  local unit = frame and frame.MSUFUnitKey
  local castbar = CastbarForUnit(unit)
  if not (castbar and castbar.SetAlpha) then
    return false
  end
  if castbar._msufFocusKickSuppressed == true then
    return false
  end

  if frame._msufRangeBooleanActive == true
    and CastbarRangeAlpha(frame, frame._msufRangeBooleanOutAlpha) ~= 1 then
    local fade = castbar._msufCastbarFadeAlpha or 1
    local out = frame._msufRangeBooleanOutAlpha * fade
    local reuse = hasShared == true and fade == sharedIn and out == sharedOut
    SetRangeBooleanAlpha(castbar, frame, fade, out, "_msufRangeCastbarAlpha", reuse, sharedAlpha)
    return true
  end

  local alpha = CastbarRangeAlpha(frame, mul)
  if castbar._msufCastbarFadeAlpha then alpha = alpha * castbar._msufCastbarFadeAlpha end
  SetAlphaCached(castbar, alpha, "_msufRangeCastbarAlpha", force)
  return true
end

local TEXT_ALPHA_FIELDS = {
  "nameText",
  "levelText",
  "bossNumberText",
  "hpTextLeft",
  "hpTextCenter",
  "hpTextRight",
  "powerTextLeft",
  "powerTextCenter",
  "powerTextRight",
  "totInlineSep",
  "totInlineText",
  -- The dots behind a shortened name are strings of their own beside it.
  "_msufNameDotsFS",
  "_msufInlineDotsFS",
  "raidGroupNameText",
  "statusIndicatorText",
  "statusAFKTimerText",
  -- Status texts laid out like the level text, the level badge behind it,
  -- and the threat holder (its number and plate keep their own alpha).
  "raceText",
  "classStatusText",
  "stanceIndicatorText",
  "levelBackdrop",
  "levelBackdropRing",
  "threatIndicatorHolder",
}
local HEALTH_GRADIENT_FIELDS = { "left", "right", "up", "down" }

local function StatusBarTexture(bar)
  if not (bar and bar.GetStatusBarTexture) then
    return nil
  end
  local texture = bar._msufAlphaStatusTextureObject
  if not texture then
    texture = bar:GetStatusBarTexture()
    bar._msufAlphaStatusTextureObject = texture
  end
  return texture
end

local function SetStatusBarFillAlpha(bar, alpha, field, force)
  if not bar then
    return
  end
  local texture = StatusBarTexture(bar)
  if texture then SetAlphaCached(texture, alpha, field, force) end
  -- The shield stripes may be created by the fill write. Read them afterwards.
  local overlay = bar._msufFillOverlay
  if overlay then SetAlphaCached(overlay, alpha, field, force) end
end

local function SetTextLayerAlpha(frame, alpha, force)
  if not frame then return end
  local fields = TEXT_ALPHA_FIELDS
  for i = 1, #fields do
    local region = frame[fields[i]]
    if region then
      -- A status text keeps the status opacity its layout wrote (_msufStatusAlpha).
      SetAlphaCached(region, alpha * (region._msufStatusAlpha or 1), "_msufAlphaText", force)
    end
  end
end

local function SetPortraitLayerAlpha(frame, alpha, force)
  if frame then frame._msufPortraitForegroundAlpha = alpha end
  local portrait = frame and (frame._msufPortraitRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.portrait))
  local opacity = Clamp01(portrait and portrait.alpha, 1)
  -- Portrait.Apply and range/opacity updates share one cache and compose both
  -- settings. Excluding text/portraits from bar opacity never cancels their own opacity.
  SetAlphaCached(frame and frame.MSUFPortraitHolder, alpha * opacity, "_msufHolderAlpha", force)
  SetAlphaCached(frame and frame.portrait, 1, "_msufAlphaPortraitTexture", force)
end

-- Every health loss copy (the Player keeps a pool) and every health change
-- style part (MSUF_UF_Elements_LossFx.lua lists them) follow the fill opacity.
local function SetHealthChangeFxAlpha(frame, alpha, force)
  local trail = frame.healthLossTrail
  local pool = trail and trail._msufLossTrailPool
  for i = 1, pool and #pool or 1 do
    SetStatusBarFillAlpha(pool and pool[i] or trail, alpha, "_msufAlphaHealthLoss", force)
  end
  local parts = frame._msufHealthFxRegions
  if parts and not frame._msufGFRangeHealthBoolOut then
    for i = 1, #parts do
      local region = parts[i]
      SetAlphaCached(region, alpha * (tonumber(region._msufFxStrength) or 1), "_msufAlphaHealthFx", force)
    end
  end
end

local function ApplyCoreHealthFillAlpha(frame, alpha, force)
  local bar = frame.hpBar or frame.Health
  -- Every later colour write carries this opacity along (SetFillColor in MSUF_UF_Elements_BarsCommon.lua).
  if bar then bar._msufFillAlpha, bar._msufFillRangeFrame = alpha, nil end
  SetStatusBarFillAlpha(bar, alpha, "_msufAlphaHealth", force)
  SetHealthChangeFxAlpha(frame, alpha, force)
  local gloss = frame.hpGloss
  if gloss then
    SetAlphaCached(gloss.upper, alpha, "_msufGlossAlpha", force)
    SetAlphaCached(gloss.lower, alpha, "_msufGlossAlpha", force)
  end
  local gradients = frame.hpGradients
  if gradients then
    for i = 1, #HEALTH_GRADIENT_FIELDS do
      local gradient = gradients[HEALTH_GRADIENT_FIELDS[i]]
      if gradient then SetAlphaCached(gradient, alpha, "_msufAlphaHealthGradient", force) end
    end
  end
end

-- Like the health fill, each bar keeps the opacity set last: a later colour write carries it along.
local function SetPredictionFillAlpha(bar, alpha, force)
  if not bar then return end
  bar._msufFillAlpha, bar._msufFillRangeFrame = alpha, nil
  SetStatusBarFillAlpha(bar, alpha, "_msufAlphaPrediction", force)
end

local function ApplyPredictionFillAlpha(frame, alpha, force, hpAlpha)
  -- A color refresh paints these layers without running the group range element again.
  if hpAlpha and frame._msufGFRangeHealthBoolOut then
    return UF.elements.GroupRangeFade.RecomposePredictionAlpha(frame, hpAlpha, alpha)
  end
  SetPredictionFillAlpha(frame.incomingHealBar, alpha, force)
  SetPredictionFillAlpha(frame.absorbBar, alpha, force)
  SetPredictionFillAlpha(frame.healAbsorbBar, alpha, force)
  SetAlphaCached(frame._msufOverAbsorbFade, alpha, "_msufAlphaPrediction", force)
end

local function RangeMul(frame)
  local mul = tonumber(frame and frame._msufRangeMul)
  if mul == nil then
    return 1
  elseif mul < 0 then
    return 0
  elseif mul > 1 then
    return 1
  end
  return mul
end

local function RangeFadesWholeFrame(frame)
  local rangeHealthLayer = frame and frame._msufAlphaRangeHealthLayer
  if rangeHealthLayer ~= nil then
    return rangeHealthLayer ~= true
  end
  local spec = frame and frame.MSUFSpec
  local range = spec and spec.range
  return not (range and range.layerMode == "health")
end

local function CompileAlphaRuntime(frame, spec)
  if not frame then return end
  local range = spec and spec.range
  local cfg = spec and spec.alpha or nil
  frame._msufAlphaRuntimeCfg = cfg
  Appearance.Configure(frame, cfg)
  frame._msufAlphaRangeActive = range and range.active == true
  local healthLayer = range and range.layerMode == "health"
  -- Without own opacity settings only the range fade writes the bars, and a whole-frame fade leaves them alone.
  if frame._msufAlphaRangeHealthLayer and not healthLayer and frame._msufAlphaActive ~= true then
    ApplyCoreHealthFillAlpha(frame, 1)
    ApplyPredictionFillAlpha(frame, 1)
  end
  frame._msufAlphaRangeHealthLayer = healthLayer
  frame._msufRangeBooleanFastWhole = nil
  OocTrackFrame(frame, cfg ~= nil and cfg.oocFade == true)
  editModeAlphaFrames[frame] = cfg and Clamp01(cfg.hpAlpha, 1) < 0.35 or nil
end
UF.CompileAlphaRuntime = CompileAlphaRuntime

local function ApplyRangeOnly(frame, mul, force)
  if RangeFadesWholeFrame(frame) then
    SetFrameAlpha(frame, mul)
    ApplyCastbarRangeAlpha(frame, mul, force)
    return true
  end
  SetFrameAlpha(frame, 1)
  ApplyCastbarRangeAlpha(frame, 1, force)
  ApplyCoreHealthFillAlpha(frame, mul, force)
  ApplyPredictionFillAlpha(frame, mul, force)
  return true
end

local function SetStatusBarFillRangeBoolean(bar, frame, alpha, field)
  local outAlpha = alpha * frame._msufRangeBooleanOutAlpha
  SetRangeBooleanAlpha(StatusBarTexture(bar), frame, alpha, outAlpha, field)
  SetRangeBooleanAlpha(bar and bar._msufFillOverlay, frame, alpha, outAlpha, field)
end

-- A range the client keeps to itself has no number a colour write could carry: the fill asks for it again after each one.
function UF.RepeatHealthFillRange(frame, bar)
  SetStatusBarFillRangeBoolean(bar, frame, bar._msufFillAlpha, "_msufAlphaHealth")
end

local function SetHealthChangeFxRangeBoolean(frame, alpha)
  local trail = frame.healthLossTrail
  local pool = trail and trail._msufLossTrailPool
  local outAlpha = alpha * frame._msufRangeBooleanOutAlpha
  for i = 1, pool and #pool or 1 do
    SetStatusBarFillRangeBoolean(pool and pool[i] or trail, frame, alpha, "_msufAlphaHealthLoss")
  end
  local parts = frame._msufHealthFxRegions
  for i = 1, parts and #parts or 0 do
    local strength = tonumber(parts[i]._msufFxStrength) or 1
    SetRangeBooleanAlpha(parts[i], frame, alpha * strength, outAlpha * strength, "_msufAlphaHealthFx")
  end
end

-- The colours Health.Apply paints replace the opacity of every loss copy and style part: it asks for it again after them.
function UF.RepeatHealthFxAlpha(frame)
  local bar = frame.hpBar
  if bar._msufFillRangeFrame then return SetHealthChangeFxRangeBoolean(frame, bar._msufFillAlpha) end
  SetHealthChangeFxAlpha(frame, bar._msufFillAlpha or 1, true)
  if frame._msufUpdateGroupRangeConnection then UF.elements.GroupRangeFade.RepeatHealthFxAlpha(frame) end
end

local function SetPredictionFillRangeBoolean(bar, frame, alpha)
  if not bar then return end
  bar._msufFillAlpha, bar._msufFillRangeFrame = alpha, frame
  SetStatusBarFillRangeBoolean(bar, frame, alpha, "_msufAlphaPrediction")
end

local function ApplyPredictionFillRangeBoolean(frame, alpha)
  SetPredictionFillRangeBoolean(frame.incomingHealBar, frame, alpha)
  SetPredictionFillRangeBoolean(frame.absorbBar, frame, alpha)
  SetPredictionFillRangeBoolean(frame.healAbsorbBar, frame, alpha)
  SetRangeBooleanAlpha(frame._msufOverAbsorbFade, frame, alpha, alpha * frame._msufRangeBooleanOutAlpha, "_msufAlphaPrediction")
end

local function ConfiguredHPAlpha(cfg)
  local hp = Clamp01(cfg and cfg.hpAlpha, 1)
  if MSUF_UnitEditModeActive == true and hp < 0.35 then
    hp = 0.35
  end
  return hp
end
Alpha.ConfiguredHPAlpha = ConfiguredHPAlpha

-- A bar or glow made after the last range change starts with the opacity its neighbours have: the range will not write again.
function UF.StartPredictionFillAlpha(frame, bar, glow)
  local cfg = frame._msufAlphaRuntimeCfg
  local alpha = cfg and cfg.excludePredictionBars == true and 1 or ConfiguredHPAlpha(cfg)
  if not RangeFadesWholeFrame(frame) then
    if frame._msufRangeBooleanActive == true then
      SetPredictionFillRangeBoolean(bar, frame, alpha)
      SetRangeBooleanAlpha(glow, frame, alpha, alpha * frame._msufRangeBooleanOutAlpha, "_msufAlphaPrediction")
      return
    end
    alpha = alpha * RangeMul(frame)
  end
  SetPredictionFillAlpha(bar, alpha)
  SetAlphaCached(glow, alpha, "_msufAlphaPrediction")
end

local function ResetFrameLayers(frame, force)
  if not frame then
    return
  end
  -- GroupRangeFade composes a group member's frame opacity (range, offline, out of combat). A color
  -- refresh runs this element without it, so a write from here would replace the fade.
  if not frame._msufUpdateGroupRangeConnection then SetFrameAlpha(frame, 1) end
  ApplyCastbarRangeAlpha(frame, 1, force)
  ApplyCoreHealthFillAlpha(frame, 1, force)
  ApplyPredictionFillAlpha(frame, 1, force, 1)
  SetTextLayerAlpha(frame, 1, force)
  SetPortraitLayerAlpha(frame, 1, force)
  frame._msufAlphaActive = nil
  frame._msufAlphaEffective = nil
  frame._msufAlphaLastFrame = nil
  frame._msufAlphaLastHP = nil
  frame._msufAlphaLastPrediction = nil
  frame._msufAlphaLastFG = nil
  frame._msufRangeBooleanFastWhole = nil
end

local function ApplyRangeBooleanAlpha(frame, cfg, force)
  local forceLayers = force == true
  local outAlpha = frame._msufRangeBooleanOutAlpha
  local oocMul = 1
  if cfg and cfg.oocFade == true and cfg.externalOoc ~= true then oocMul = OocMul(cfg) end
  local hp = ConfiguredHPAlpha(cfg)
  local predictionAlpha = cfg and cfg.excludePredictionBars == true and 1 or hp
  local foregroundAlpha = cfg and cfg.excludeTextPortrait == true and 1 or hp
  local wholeFrame = RangeFadesWholeFrame(frame)
  local sharedAlpha, hasShared, sharedIn, sharedOut
  if wholeFrame then
    local frameOut = outAlpha
    if oocMul < frameOut then frameOut = oocMul end
    sharedAlpha, hasShared = SetRangeBooleanAlpha(frame, frame, oocMul, frameOut, "_msufLastAlpha")
    if hasShared == true then
      sharedIn, sharedOut = oocMul, frameOut
    end
    if forceLayers or frame._msufAlphaLastHP ~= hp then
      ApplyCoreHealthFillAlpha(frame, hp, forceLayers)
      frame._msufAlphaLastHP = hp
    end
    if forceLayers or frame._msufAlphaLastPrediction ~= predictionAlpha then
      ApplyPredictionFillAlpha(frame, predictionAlpha, forceLayers)
      frame._msufAlphaLastPrediction = predictionAlpha
    end
  else
    frame._msufRangeBooleanFastWhole = nil
    SetFrameAlpha(frame, oocMul)
    local bar = frame.hpBar or frame.Health
    if bar then
      bar._msufFillAlpha, bar._msufFillRangeFrame = hp, frame
      UF.RepeatHealthFillRange(frame, bar)
    end
    SetHealthChangeFxRangeBoolean(frame, hp)
    local gloss = frame.hpGloss
    if gloss then
      SetRangeBooleanAlpha(gloss.upper, frame, hp, hp * outAlpha, "_msufGlossAlpha")
      SetRangeBooleanAlpha(gloss.lower, frame, hp, hp * outAlpha, "_msufGlossAlpha")
    end
    local gradients = frame.hpGradients
    if gradients then
      for i = 1, #HEALTH_GRADIENT_FIELDS do
        SetRangeBooleanAlpha(gradients[HEALTH_GRADIENT_FIELDS[i]], frame, hp,
          hp * outAlpha, "_msufAlphaHealthGradient")
      end
    end
    ApplyPredictionFillRangeBoolean(frame, predictionAlpha)
    frame._msufAlphaLastHP = nil
    frame._msufAlphaLastPrediction = nil
  end
  ApplyCastbarRangeAlpha(frame, 1, forceLayers, sharedIn, sharedOut, hasShared, sharedAlpha)
  if forceLayers or frame._msufAlphaLastFG ~= foregroundAlpha then
    SetTextLayerAlpha(frame, foregroundAlpha, forceLayers)
    SetPortraitLayerAlpha(frame, foregroundAlpha, forceLayers)
    frame._msufAlphaLastFG = foregroundAlpha
  end
  frame._msufAlphaActive = true
  frame._msufAlphaEffective = nil
  frame._msufAlphaLastFrame = nil
  if wholeFrame and oocMul == 1 and not frame._msufAppearance
    and MSUF_UnitEditModeActive ~= true
    and frame._msufAlphaLastHP == hp
    and frame._msufAlphaLastPrediction == predictionAlpha
    and frame._msufAlphaLastFG == foregroundAlpha then
    frame._msufRangeBooleanFastWhole = true
  else
    frame._msufRangeBooleanFastWhole = nil
  end
end

local function ApplyAlpha(frame, cfg, force)
  if not frame then
    return
  end
  if frame._msufRangeBooleanActive == true then
    ApplyRangeBooleanAlpha(frame, cfg, force)
    return
  end
  frame._msufRangeBooleanFastWhole = nil

  local mul = RangeMul(frame)
  local wholeFrame = RangeFadesWholeFrame(frame)
  -- Group frames (cfg.externalOoc): GroupRangeFade composes the ooc mul via
  -- CoreAlpha/UF.OocFadeMul; this element must not bake it into the frame
  -- lane, or a combat flip would read a stale composed value.
  -- Gated on the compiled flag first so a frame without the feature (and
  -- every call while it is off) pays one field test, never a call.
  local oocMul = 1
  if cfg ~= nil and cfg.oocFade == true and cfg.externalOoc ~= true then
    oocMul = OocMul(cfg)
  end

  if not (cfg and cfg.active == true) and mul == 1 and oocMul == 1 then
    if frame._msufAlphaActive == true then
      ResetFrameLayers(frame, force)
    end
    return
  end

  local hp = ConfiguredHPAlpha(cfg)
  local excludeTextPortrait = cfg and cfg.excludeTextPortrait == true

  local foregroundAlpha = excludeTextPortrait and 1 or hp

  -- min-composed: the strongest whole-frame fade wins, values never compound.
  local frameAlpha = wholeFrame and mul or 1
  if oocMul < frameAlpha then frameAlpha = oocMul end
  local healthLayerMul = wholeFrame and 1 or mul
  local hpAlpha = hp * healthLayerMul
  local predictionBase = cfg and cfg.excludePredictionBars == true and 1 or hp
  local predictionAlpha = predictionBase * healthLayerMul
  frame._msufAlphaEffective = frameAlpha

  -- The castbar follows raw range; min-composing with OOC fade can hide a range flip from frameAlpha.
  ApplyCastbarRangeAlpha(frame, mul, force)

  if not force
    and frame._msufAlphaLastHP == hpAlpha
    and frame._msufAlphaLastPrediction == predictionAlpha
    and frame._msufAlphaLastFG == foregroundAlpha then
    local last = frame._msufAlphaLastFrame
    if last == frameAlpha then return end
    -- A public whole-frame fade can change independently of all child layers.
    -- A nil stamp still requires the full pass after a reset or boolean fade.
    if wholeFrame and last ~= nil and not frame._msufUpdateGroupRangeConnection then
      SetFrameAlpha(frame, frameAlpha)
      frame._msufAlphaLastFrame = frameAlpha
      return
    end
  end

  if not frame._msufUpdateGroupRangeConnection then SetFrameAlpha(frame, frameAlpha) end
  ApplyCoreHealthFillAlpha(frame, hpAlpha, force)
  ApplyPredictionFillAlpha(frame, predictionAlpha, force, hpAlpha)
  SetTextLayerAlpha(frame, foregroundAlpha, force)
  SetPortraitLayerAlpha(frame, foregroundAlpha, force)

  frame._msufAlphaActive = true
  frame._msufAlphaLastFrame = frameAlpha
  frame._msufAlphaLastHP = hpAlpha
  frame._msufAlphaLastPrediction = predictionAlpha
  frame._msufAlphaLastFG = foregroundAlpha
end

-- GroupRangeFade owns every group-frame/core lane. Prediction-only refreshes
-- still need Alpha to stamp a newly-created fill and pick up the current
-- exclusion toggle, but must not reset frame, health, text, portrait, castbar,
-- range, offline, or ooc alpha state.
function Alpha.ApplyPredictionFills(frame, spec, force)
  if not frame then
    return false
  end
  spec = spec or frame.MSUFSpec
  CompileAlphaRuntime(frame, spec)
  local cfg = frame._msufAlphaRuntimeCfg
  local hp = ConfiguredHPAlpha(cfg)
  local predictionAlpha = cfg and cfg.excludePredictionBars == true and 1 or hp
  if frame._msufRangeBooleanActive == true and RangeFadesWholeFrame(frame) ~= true then
    ApplyPredictionFillRangeBoolean(frame, predictionAlpha)
    frame._msufAlphaLastPrediction = nil
    return true
  end
  ApplyPredictionFillAlpha(frame, predictionAlpha, force == true)
  frame._msufAlphaLastPrediction = predictionAlpha
  return true
end

UF.ApplyPredictionAlphaFills = function(frame, spec, force)
  return Alpha.ApplyPredictionFills(frame, spec, force)
end

function Alpha.IsEnabled(frame, spec)
  local cfg = spec and spec.alpha
  return cfg and (cfg.active == true or cfg.oocFade == true or cfg.fadeIn == true)
end

function Alpha.GetEvents(frame, spec)
  return EMPTY_EVENTS
end

function Alpha.GetUnitlessEvents(frame, spec)
  return EMPTY_EVENTS
end

function Alpha.Apply(frame, spec)
  CompileAlphaRuntime(frame, spec)
  ApplyAlpha(frame, frame and frame._msufAlphaRuntimeCfg, true)
end

--- Scene form: the layers' opacity without the out-of-combat fade, its registry and the range lane.
function Alpha.SceneApply(frame, spec)
  local cfg = spec and spec.alpha or nil
  frame._msufAlphaRuntimeCfg = cfg
  Appearance.Configure(frame, cfg)
  frame._msufAlphaRangeActive, frame._msufAlphaRangeHealthLayer = false, false
  local held = cfg and cfg.externalOoc
  if cfg then cfg.externalOoc = true end
  ApplyAlpha(frame, cfg, true)
  if cfg then cfg.externalOoc = held end
end

function Alpha.Update(frame, event)
  local force = event == "MSUF_APPLY" or event == "MSUF_FORCE_UPDATE"
    or event == "MSUF_VISUALS" or event == "MSUF_ALPHA" or event == "MSUF_RANGE_FORCE"
  local cfg = frame and frame._msufAlphaRuntimeCfg
  if cfg == nil and frame and frame.MSUFSpec then
    cfg = frame.MSUFSpec.alpha
  end
  ApplyAlpha(frame, cfg, force)
end

function Alpha.Disable(frame)
  if not frame then
    return
  end
  Appearance.Configure(frame, nil)
  OocTrackFrame(frame, false)
  editModeAlphaFrames[frame] = nil
  frame._msufAlphaLastFrame = nil
  frame._msufAlphaLastHP = nil
  frame._msufAlphaLastPrediction = nil
  frame._msufAlphaLastFG = nil
  frame._msufAlphaEffective = nil
  frame._msufAlphaRuntimeCfg = nil
  frame._msufAlphaRangeActive = nil
  frame._msufAlphaRangeHealthLayer = nil
  frame._msufRangeBooleanFastWhole = nil
  if frame._msufRangeBooleanActive == true or RangeMul(frame) ~= 1 then
    ApplyAlpha(frame, frame.MSUFSpec and frame.MSUFSpec.alpha, true)
    return
  end
  ResetFrameLayers(frame, true)
end

UF.ApplyRangeModifier = function(frame, mul, force)
  if not frame then
    return false
  end
  if frame._msufRangeBooleanActive == true then
    frame._msufRangeBooleanActive = nil
    frame._msufRangeBooleanFastWhole = nil
    frame._msufRangeBooleanValue = nil
    frame._msufRangeBooleanChecked = nil
    frame._msufRangeBooleanCheckedSecret = nil
    frame._msufRangeBooleanOutAlpha = nil
    frame._msufRangeBooleanFallback = nil
    force = true
  end
  mul = Clamp01(mul, 1)
  if force ~= true and frame._msufRangeMul == mul then
    return true
  end
  frame._msufRangeMul = mul
  local cfg = frame._msufAlphaRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.alpha)
  if (cfg and (cfg.active == true or cfg.oocFade == true)) or frame._msufAlphaActive == true then
    ApplyAlpha(frame, cfg, force == true)
  elseif mul ~= 1 then
    ApplyRangeOnly(frame, mul, force == true)
  else
    ApplyRangeOnly(frame, 1, force == true)
  end
  return true
end
ExportPublic("MSUF_UF_ApplyRangeModifier", UF.ApplyRangeModifier)

UF.ApplyRangeBoolean = function(frame, inRange, checkedRange, force, fallbackInRange)
  if not (frame and frame.SetAlphaFromBoolean) then return false end
  local checkedSecret = issecretvalue(checkedRange) == true
  if checkedSecret and not EvaluateColorValueFromBoolean then return false end
  local rawOut = frame._msufRangeOutAlpha
  local outAlpha = rawOut
  if type(outAlpha) ~= "number" or not (outAlpha >= 0 and outAlpha <= 1) then outAlpha = Clamp01(rawOut, 1) end
  frame._msufRangeBooleanActive = true
  frame._msufRangeBooleanValue = inRange
  frame._msufRangeBooleanChecked = checkedRange
  frame._msufRangeBooleanCheckedSecret = checkedSecret
  frame._msufRangeBooleanOutAlpha = outAlpha
  frame._msufRangeBooleanFallback = fallbackInRange
  frame._msufRangeMul = 1
  local cfg = frame._msufAlphaRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.alpha)
  local hp = cfg and cfg.hpAlpha or 1
  if force ~= true
    and frame._msufRangeBooleanFastWhole == true
    and frame._msufAlphaLastHP == hp
    and frame._msufAlphaLastPrediction == (cfg and cfg.excludePredictionBars == true and 1 or hp)
    and frame._msufAlphaLastFG == (cfg and cfg.excludeTextPortrait == true and 1 or hp)
    and not frame._msufAppearance
    and MSUF_UnitEditModeActive ~= true
    and (oocInCombat == true or not cfg or cfg.oocFade ~= true or cfg.externalOoc == true) then
    local sharedAlpha, hasShared
    if checkedSecret then
      local fallbackAlpha = fallbackInRange == false and outAlpha or 1
      sharedAlpha = EvaluateColorValueFromBoolean(inRange, 1, outAlpha)
      hasShared = true
      frame:SetAlphaFromBoolean(checkedRange, sharedAlpha, fallbackAlpha)
    else
      frame:SetAlphaFromBoolean(inRange, 1, outAlpha)
    end
    frame._msufLastAlpha = nil
    local unit = frame.MSUFUnitKey
    local castbar = unit and castbarCache[unit]
    if castbar == nil and unit then castbar = CastbarForUnit(unit) end
    if castbar and castbar.SetAlpha and castbar._msufFocusKickSuppressed ~= true then
      local rangeActive = frame._msufAlphaRangeActive
      local rangeHealthLayer = frame._msufAlphaRangeHealthLayer
      local rawFade = castbar._msufCastbarFadeAlpha
      local fade = rawFade == nil and 1 or rawFade
      if rangeActive == true and rangeHealthLayer ~= true and outAlpha ~= 1
        and type(fade) == "number" and fade >= 0 and fade <= 1
        and castbar.SetAlphaFromBoolean then
        local cbOut = outAlpha * fade
        if castbar._msufAppearance then
          if checkedSecret then
            Appearance.WriteBoolean(castbar, inRange, fade, cbOut, checkedRange,
              fallbackInRange == false and cbOut or fade, true)
          else
            Appearance.WriteBoolean(castbar, inRange, fade, cbOut)
          end
        elseif checkedSecret then
          local cbAlpha
          if fade == 1 and hasShared == true then
            cbAlpha = sharedAlpha
          else
            cbAlpha = EvaluateColorValueFromBoolean(inRange, fade, cbOut)
          end
          castbar:SetAlphaFromBoolean(checkedRange, cbAlpha, fallbackInRange == false and cbOut or fade)
        else
          castbar:SetAlphaFromBoolean(inRange, fade, cbOut)
        end
        castbar._msufRangeCastbarAlpha = nil
      else
        ApplyCastbarRangeAlpha(frame, 1, false, 1, outAlpha, hasShared, sharedAlpha)
      end
    end
    frame._msufAlphaEffective = nil
    frame._msufAlphaLastFrame = nil
    return true
  end
  ApplyRangeBooleanAlpha(frame, cfg, force)
  return true
end

UF.UpdateRangeBooleanFallback = function(frame, inRange, force)
  if frame._msufRangeBooleanCheckedSecret ~= true then return true end
  if not force and frame._msufRangeBooleanFallback == inRange then return true end
  frame._msufRangeBooleanFallback = inRange
  local cfg = frame._msufAlphaRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.alpha)
  ApplyRangeBooleanAlpha(frame, cfg, force == true)
  return true
end

local function ApplyCastbarRangeAlphaExport(castbarOrUnit, mul, force)
  local unit = type(castbarOrUnit) == "string" and castbarOrUnit
    or castbarOrUnit and castbarOrUnit.unit
  if not unit then
    return false
  end
  local frame = UF.frames and UF.frames[unit]
  if not frame and tostring(unit):match("^boss%d+$") then
    frame = UF.frames and UF.frames.boss
  end
  if not frame and tostring(unit):match("^arena%d+$") then
    frame = UF.frames and UF.frames.arena
  end
  if not frame then
    return false
  end
  return ApplyCastbarRangeAlpha(frame, mul or RangeMul(frame), force == true)
end
ExportPublic("MSUF_UF_ApplyCastbarRangeAlpha", ApplyCastbarRangeAlphaExport)

UF.ApplyAlphaFrame = function(frame, event)
  if not frame then
    return false
  end
  Alpha.Update(frame, event or "MSUF_ALPHA")
  return true
end

UF.RegisterElement("Alpha", Alpha)

do
  local pendingAll
  local pendingUnits = {}
  local requestSerial = 0

  local function Flush()
    if pendingAll then
      local serial = requestSerial
      local result = RefreshAllUnitAlphas()
      if result ~= false and requestSerial == serial then
        pendingAll = nil
        for unit in pairs(pendingUnits) do pendingUnits[unit] = nil end
      end
      return result
    end
    local units = {}
    for unit in pairs(pendingUnits) do units[#units + 1] = unit end
    local did
    for i = 1, #units do
      local unit = units[i]
      local serial = pendingUnits[unit]
      local result = RefreshAllUnitAlphas(unit)
      if result == false then did = false
      else
        if pendingUnits[unit] == serial then pendingUnits[unit] = nil end
        if did == nil then did = result end
      end
    end
    return did
  end

  function Alpha.RequestRefresh(unit)
    if unit ~= nil then
      unit = tostring(unit or "")
      if unit == "" or unit == "*" then unit = nil end
    end
    requestSerial = requestSerial + 1
    if unit then
      pendingUnits[unit] = requestSerial
    else
      pendingAll = true
    end
    ScheduleOnce("UF_ALPHA_FLUSH", Flush)
    return true
  end
end

local function RequestAlphaRefresh(unit)
  local result = Alpha.RequestRefresh(unit)
  MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_RequestAlphaRefresh")
  return result
end
ExportPublic("MSUF_RequestAlphaRefresh", RequestAlphaRefresh)
