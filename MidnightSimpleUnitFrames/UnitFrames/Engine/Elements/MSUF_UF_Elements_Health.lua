local _, MSUF = ...
local PreparePixelLayoutLeaf = MSUF.Util.PreparePixelLayoutLeaf

local C = MSUF.UFBarTextCommon
local UF = C.UF
if not UF then return end

local CreateFrame = C.CreateFrame or CreateFrame
local InCombatLockdown = C.InCombatLockdown or InCombatLockdown
local UnitHealth = C.UnitHealth or UnitHealth
local UnitHealthMax = C.UnitHealthMax or UnitHealthMax
local UnitHealthPercent = C.UnitHealthPercent or UnitHealthPercent
local WHITE = C.WHITE or "Interface\\Buttons\\WHITE8X8"
local SCALE_100 = C.SCALE_100
local REVERSE_TO_100 = CurveConstants and CurveConstants.ReverseTo100
local CreateLossTrailPool = C.CreateLossTrailPool
-- Player health keeps one loss copy per hit in a burst; every other frame
-- collects a burst into one copy (cheap on group frames).
local PLAYER_HEALTH_TRAIL_COPIES = 4
local SnapBarInterpolation = C.SnapBarInterpolation
local SetBarSmoothing = C.SetBarSmoothing
local ApplyHealthStatusColor = C.ApplyHealthStatusColor
local SetFillColor = C.SetFillColor
local ApplyBackgrounds = C.ApplyBackgrounds
local ApplyBarGradient = C.ApplyBarGradient
local PrepareHealthGradientCurve = C.PrepareHealthGradientCurve
local RefreshHealthBarBackgroundColor = MSUF.Require("MSUF_RefreshHealthBarBackgroundColor", "MSUF_UF_Elements_Health.lua")
local RefreshHealthGradientBackground = MSUF.Bars and MSUF.Bars.RefreshHealthGradientBackground
local RefreshPowerBarBackgroundColor = MSUF.Bars and MSUF.Bars.RefreshPowerBarBackgroundColor
local issecretvalue = issecretvalue
-- UpdateSingle/UpdateGroupPercentLean run per UNIT_HEALTH; keep the finite
-- checks off the global table (Prediction/Group_Visuals do the same).
local type = type
local math_max = math.max
local ExportPublic = MSUF.ExportPublic

local Health = {}
local EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION" }
local STATUS_COLOR_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_FLAGS" }
local IDENTITY_STATUS_COLOR_EVENTS = {
  "UNIT_HEALTH",
  "UNIT_MAXHEALTH",
  "UNIT_CONNECTION",
  "UNIT_FLAGS",
  "UNIT_NAME_UPDATE",
  "UNIT_FACTION",
  "UNIT_CLASSIFICATION_CHANGED",
  "UNIT_LEVEL",
}
local COLOR_ONLY_EVENTS = {
  UNIT_FLAGS = true,
  UNIT_NAME_UPDATE = true,
  UNIT_FACTION = true,
  UNIT_CLASSIFICATION_CHANGED = true,
  UNIT_LEVEL = true,
}
local PLAYER_STATUS_COLOR_EVENTS = { "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }
local GROUP_LIFECYCLE_EVENTS = { "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE" }
local function IsFiniteNumber(value)
  return type(value) == "number" and value == value and (value - value) == 0
end

local function SetTexture(bar, texture)
  if not bar then return end
  if bar._msufTexture ~= texture then
    bar:SetStatusBarTexture(texture or WHITE)
    bar._msufTexture = texture or WHITE
  end
end

local function SetColor(frame, force)
  local bar = frame and frame.hpBar
  if not bar then return end
  local health = frame.MSUFSpec and frame.MSUFSpec.health or nil
  local r = health and health.r or 0.1
  local g = health and health.g or 0.75
  local b = health and health.b or 0.1
  if force or bar._msufR ~= r or bar._msufG ~= g or bar._msufB ~= b then
    SetFillColor(bar, r, g, b)
    bar._msufR, bar._msufG, bar._msufB = r, g, b
    bar._msufStatusR = nil
  end
  frame._msufHealthStatusGone = nil
end

local function BackgroundColorMode(health)
  local mode = health and health.backgroundColorMode
  if mode == "custom" or mode == "match_health" or mode == "class" or mode == "health_gradient" then
    return mode
  end
  if health and health.backgroundClassColor == true then return "class" end
  if health and health.backgroundMatchHealth == true then return "match_health" end
  return "custom"
end

local function BackgroundRuntimeColorEnabledForSpec(spec)
  local mode = BackgroundColorMode(spec and spec.health)
  return mode == "match_health" or mode == "health_gradient"
end

local function RuntimeColorEnabled(frame)
  local health = frame and frame.MSUFSpec and frame.MSUFSpec.health
  local mode = health and health.mode
  return mode ~= "dark" and mode ~= "unified"
end

local function RuntimeColorEnabledForSpec(spec)
  local health = spec and spec.health
  local mode = health and health.mode
  return mode ~= "dark" and mode ~= "unified"
    or BackgroundRuntimeColorEnabledForSpec(spec)
end

local RuntimeColorNeedsIdentityForSpec = MSUF.UFBarTextCommon.HealthModeNeedsIdentity

local function RuntimeColorOnHealthEvent(frame, value, valueSecret, event, backgroundApplied)
  local gradient = frame._msufHealthRuntimeGradient
  if gradient == nil then
    local health = frame.MSUFSpec and frame.MSUFSpec.health
    gradient = health and health.mode == "gradient" or false
  end
  if gradient == true or (backgroundApplied ~= true and frame._msufHealthBackgroundGradient == true) then
    return true
  end
  if frame._msufHealthStatusGone == true then
    return true
  end
  if valueSecret == nil then valueSecret = issecretvalue(value) == true end
  -- A compound unit may have no flags event to carry a death transition.
  if valueSecret == true then return event == "MSUF_DEPENDENT_TARGET_POLL" end
  return type(value) == "number" and value <= 0
end

local function ApplyRuntimeColor(frame, event, unit, hp, maxHP, backgroundForce, backgroundApplied, percentReady)
  local bar = frame and frame.hpBar
  local runtimeEnabled = frame and frame._msufHealthRuntimeColorEnabled
  if runtimeEnabled == nil and frame then
    runtimeEnabled = RuntimeColorEnabled(frame)
  end
  local foregroundApplied = false
  if bar and ApplyHealthStatusColor and runtimeEnabled == true then
    if frame._msufHealthRuntimeGradient == true
      and frame._msufHealthBackgroundGradient == true then
      -- ApplyHealthStatusColor sets a plain freshness sentinel alongside its
      -- potentially secret RGB result. Clear only that sentinel first so the
      -- background cannot reuse a stale alive gradient on a gone-state pass.
      frame._msufGradStashAt = nil
    end
    if issecretvalue(maxHP) ~= true
      and maxHP == nil
      and issecretvalue(hp) ~= true
      and type(hp) == "number" then
      maxHP = 100
    end
    ApplyHealthStatusColor(bar, frame, unit or frame.MSUFUnitKey, hp, maxHP, nil, event, percentReady)
    foregroundApplied = true
  end

  if frame and frame._msufPowerBgDynamic == true and RefreshPowerBarBackgroundColor
    and (foregroundApplied or backgroundForce == true) then
    RefreshPowerBarBackgroundColor(frame, backgroundForce)
  end

  if not backgroundApplied and frame and frame._msufHealthBackgroundColorDynamic == true then
    local refresh = frame._msufHealthBackgroundRefresh or RefreshHealthBarBackgroundColor
    backgroundApplied = refresh(frame, event, unit or frame.MSUFUnitKey, hp, maxHP, nil, backgroundForce, percentReady) == true
  end
  return foregroundApplied or backgroundApplied
end

local function SetHealthBackgroundValue(frame, unit, percent, percentSecret, animate)
  local backgroundBar = frame and frame.healthBackgroundBar
  if not backgroundBar then return false end

  local missing, secret
  if percentSecret == false then
    -- Reuse the sanitized public sample from the foreground update.
    missing = 100 - percent
  elseif UnitHealthPercent and REVERSE_TO_100 and unit then
    missing = UnitHealthPercent(unit, true, REVERSE_TO_100)
    -- An opaque input keeps its inverse opaque: no Lua comparison or caching.
    secret = percentSecret == true or issecretvalue(missing) == true
    if not secret and not IsFiniteNumber(missing) then missing = 0 end
  else
    missing = 0
  end

  if not secret then
    if missing < 0 then missing = 0 elseif missing > 100 then missing = 100 end
  end
  if backgroundBar._msufHealthMissingMinMax ~= 100 then
    backgroundBar:SetMinMaxValues(0, 100)
    backgroundBar._msufHealthMissingMinMax = 100
  end
  if secret
    or backgroundBar._msufHealthMissingValue ~= missing
    or backgroundBar._msufHealthMissingUnit ~= unit then
    local fill = frame.hpBar
    local interp = animate == true and fill and fill._msufSmoothInterp or nil
    -- The heal highlight alone only borrows the animate signal; follow the fill's real glide.
    if interp and fill._msufLossFx and fill._msufChunkedLoss ~= true then interp = fill._msufLiveGlide end
    if interp then backgroundBar:SetValue(missing, interp) else backgroundBar:SetValue(missing) end
    if secret then
      backgroundBar._msufHealthMissingValue = nil
      backgroundBar._msufHealthMissingUnit = nil
    else
      backgroundBar._msufHealthMissingValue = missing
      backgroundBar._msufHealthMissingUnit = unit
    end
  end
  return true
end

local function LayoutBackgroundFill(backgroundBar, bar, owner, missing, orientation, reverse, topInset)
  backgroundBar:ClearAllPoints()
  if backgroundBar._msufSplitTrack then
    backgroundBar:SetAllPoints(bar)
  elseif topInset and not missing and topInset > 0 then
    backgroundBar:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, -topInset)
    backgroundBar:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
  else
    backgroundBar:SetAllPoints(missing and bar or owner)
  end
  if backgroundBar.SetOrientation and backgroundBar._msufOrientation ~= orientation then
    backgroundBar:SetOrientation(orientation)
    backgroundBar._msufOrientation = orientation
    backgroundBar._msufReverseFill = nil
  end
  if missing then reverse = not reverse end
  if backgroundBar.SetReverseFill and backgroundBar._msufReverseFill ~= reverse then
    backgroundBar:SetReverseFill(reverse)
    backgroundBar._msufReverseFill = reverse
  end
end
Health.LayoutBackgroundFill = LayoutBackgroundFill

local function ApplyHealthBackgroundFillMode(frame, health)
  local backgroundBar = frame and frame.healthBackgroundBar
  local bar = backgroundBar and frame.hpBar
  if not bar then return false end
  local missing = (health and health.backgroundFillMode) == "missing"
  frame._msufHealthBackgroundFillMissing = missing
  local bgHidden = frame._msufHealthBackgroundAlphaZero == true and frame._msufGFDeadBgState ~= true
  frame._msufHealthBackgroundNeedsValue = missing and not bgHidden
  LayoutBackgroundFill(backgroundBar, bar, frame._msufBarLayoutAnchor or frame, missing,
    bar._msufOrientation or "HORIZONTAL", bar._msufReverseFill == true)

  if bgHidden then
    backgroundBar._msufHealthMissingValue = nil
    backgroundBar._msufHealthMissingUnit = nil
    backgroundBar:SetMinMaxValues(0, 100)
    backgroundBar._msufHealthMissingMinMax = 100
    backgroundBar:SetValue(100)
    if backgroundBar.Hide then backgroundBar:Hide() end
    return true
  end

  if missing then
    -- The inverse native bar avoids clipping against a moving texture edge.
    if frame._msufIsGroupFrame == true and SnapBarInterpolation then
      -- A settings/cold apply can arrive while the foreground is still easing.
      -- Finish that old target before the inverse bar is seeded so both native
      -- StatusBars start from one coherent visual state.
      SnapBarInterpolation(bar)
    end
    backgroundBar._msufHealthMissingValue = nil
    backgroundBar._msufHealthMissingUnit = nil
    SetHealthBackgroundValue(frame, frame.MSUFUnitKey, nil, nil, false)
  else
    backgroundBar._msufHealthMissingValue = nil
    backgroundBar._msufHealthMissingUnit = nil
    backgroundBar:SetMinMaxValues(0, 100)
    backgroundBar._msufHealthMissingMinMax = 100
    backgroundBar:SetValue(100)
  end
  if backgroundBar.Show then backgroundBar:Show() end
  return true
end

local HEALTH_POWER_LAYOUT = { "Health", "Power" }

local function HealthAnchorsLocked(bar)
  if bar.CanChangeProtectedState then
    local writable = bar:CanChangeProtectedState()
    return issecretvalue(writable) or writable ~= true
  end
  local protected = bar.IsProtected and bar:IsProtected()
  return issecretvalue(protected) or protected
end

function Health.Layout(frame, spec, powerEnabled)
  local bar = frame and frame.hpBar
  if not bar then return end
  spec = spec or frame.MSUFSpec
  local power = spec and spec.power
  if powerEnabled == nil then
    powerEnabled = power and power.enabled == true and frame._msufPowerResourceMissing ~= true
  end
  local powerInset = 0
  if powerEnabled == true and power and power.embed ~= false and power.detached ~= true then
    powerInset = tonumber(power.height) or 3
    if not IsFiniteNumber(powerInset) or powerInset < 0 then powerInset = 0 end
  end
  local topInset = tonumber(spec and spec.health and spec.health.topInset) or 0
  if not IsFiniteNumber(topInset) or topInset < 0 then topInset = 0 end
  if spec and type(spec.height) == "number" then topInset = math.max(0, math.min(topInset, spec.height - powerInset - 1)) end
  local anchor = frame._msufBarLayoutAnchor or frame
  if bar._msufHealthPowerInset == powerInset and bar._msufHealthTopInset == topInset and bar._msufHealthLayoutFrame == anchor then return end
  -- A secure click target can protect an otherwise ordinary status bar.
  -- Keep the last committed anchors while the current unit and its art bind.
  if InCombatLockdown and InCombatLockdown() and HealthAnchorsLocked(bar) then
    if frame._msufGFKind then
      local group = MSUF.GF
      group.DeferGroupRuntime("refresh", frame._msufGFKind, group.DIRTY_GEOMETRY)
    elseif frame.MSUFUnitKey then
      UF.RefreshElements(frame.MSUFUnitKey, HEALTH_POWER_LAYOUT, "MSUF_POWER_LAYOUT")
    end
    return
  end
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -topInset)
  bar:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, powerInset)
  bar._msufHealthTopInset = topInset
  bar._msufHealthPowerInset = powerInset
  bar._msufHealthLayoutFrame = anchor
end

function Health.SetLayoutAnchor(frame, anchor)
  if not frame.hpBar or frame._msufBarLayoutAnchor == anchor then return false end
  frame._msufBarLayoutAnchor = anchor
  Health.Layout(frame)
  local background = frame.healthBackgroundBar
  if background and not frame._msufHealthBackgroundFillMissing then
    background:ClearAllPoints()
    background:SetAllPoints(background._msufSplitTrack or anchor or frame)
  end
  return true
end

function Health.Create(frame, spec)
  if frame.hpBar then return end
  local backgroundBar = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  backgroundBar:SetAllPoints(frame)
  backgroundBar:SetMinMaxValues(0, 100)
  backgroundBar:SetValue(100)
  backgroundBar:SetStatusBarTexture((spec and spec.health and spec.health.backgroundTexture)
    or (spec and spec.backgroundTexture) or WHITE)
  if backgroundBar.EnableMouse then backgroundBar:EnableMouse(false) end
  if backgroundBar.SetFrameLevel and frame.GetFrameLevel then
    backgroundBar:SetFrameLevel(frame:GetFrameLevel() or 0)
  end
  local bg = backgroundBar:GetStatusBarTexture()
  bg._msufHealthBackground = true
  if bg.SetDrawLayer then bg:SetDrawLayer("BACKGROUND", -7) end
  bg:SetColorTexture(0.02, 0.02, 0.025, spec and spec.backgroundAlpha or 0.72)
  frame.healthBackgroundBar = backgroundBar
  frame.bg = bg
  frame.hpBarBG = bg
  frame.healthBg = bg

  -- Create copy 1 on spawn; extra Player overlap copies expand lazily when chunked loss is enabled.
  local texture = (spec and spec.health and spec.health.texture) or (spec and spec.texture) or WHITE
  local trail = CreateLossTrailPool and CreateLossTrailPool(frame, texture, 100, 1) or nil
  local bar = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  bar:SetMinMaxValues(0, 100)
  bar:SetValue(100)
  bar:SetStatusBarTexture(texture)
  frame.hpBar = bar
  frame.Health = bar
  frame.health = bar
  if trail then
    local level = math_max(0, (bar:GetFrameLevel() or 1) - 1)
    trail:SetAllPoints(bar)
    trail:SetStatusBarColor(1, 0.55, 0.08, 1)
    trail:SetFrameLevel(level)
    -- Style parts (MSUF_UF_Elements_LossFx.lua) are created by the first Apply that needs them.
    frame.healthLossTrail = trail
  end
  Health.Layout(frame, spec)
end

-- Every loss copy (the Player keeps a pool) follows the bar's texture, fill
-- axis and direction and wears the loss color. Cold path, once per Apply.
local function ApplyLossTrailVisuals(trail, bar, texture, h)
  if not trail then return end
  local pool = trail._msufLossTrailPool
  local orientation = bar._msufOrientation or "HORIZONTAL"
  local reverse = bar._msufReverseFill == true
  local r, g, b = h and h.lossR or 1, h and h.lossG or 0.55, h and h.lossB or 0.08
  for i = 1, pool and #pool or 1 do
    local snapshot = pool and pool[i] or trail
    SetTexture(snapshot, texture)
    if snapshot._msufOrientation ~= orientation then
      snapshot:SetOrientation(orientation)
      snapshot._msufOrientation = orientation
      snapshot._msufReverseFill = nil
    end
    if snapshot._msufReverseFill ~= reverse then
      snapshot:SetReverseFill(reverse)
      snapshot._msufReverseFill = reverse
    end
    snapshot:SetStatusBarColor(r, g, b, 1)
  end
end

-- The frame's reusable health change style table for SetBarSmoothing.
local function HealthLossFx(frame, h, texture)
  local fx = frame._msufHealthLossFx
  if not fx then
    fx = { frame = frame }
    frame._msufHealthLossFx = fx
  end
  fx.loss = h and h.lossStyle or "instant"
  fx.gain = h and h.gainStyle or "none"
  fx.edge = h and h.edgeStyle or "none"
  fx.texture = texture
  fx.lossR, fx.lossG, fx.lossB = h and h.lossR or 1, h and h.lossG or 0.55, h and h.lossB or 0.08
  fx.colors = h and h.fxColors
  return fx
end

function Health.Apply(frame, spec)
  if not frame.hpBar then Health.Create(frame, spec) end
  frame.Health = frame.hpBar
  frame.health = frame.hpBar
  frame.healthBg = frame.hpBarBG or frame.bg
  if frame.healthBackgroundBar and frame.healthBackgroundBar.SetFrameLevel and frame.GetFrameLevel then
    local level = frame:GetFrameLevel() or 0
    if frame.healthBackgroundBar._msufFrameLevel ~= level then
      frame.healthBackgroundBar:SetFrameLevel(level)
      frame.healthBackgroundBar._msufFrameLevel = level
    end
  end
  Health.Layout(frame, spec)
  local trail = frame.healthLossTrail
  frame._msufIsGroupFrame = spec and spec.scope == "group" or nil
  local h = spec and spec.health or nil
  local mode = h and h.mode
  local bgAlpha = h and h.background and type(h.background.a) == "number" and h.background.a
    or (spec and type(spec.backgroundAlpha) == "number" and spec.backgroundAlpha) or 0.9
  local bgHidden = bgAlpha <= 0
  frame._msufHealthBackgroundAlphaZero = bgHidden or nil
  local backgroundColorMode = BackgroundColorMode(h)
  local backgroundGradient = not bgHidden and backgroundColorMode == "health_gradient"
  local backgroundDynamic = not bgHidden and (backgroundGradient or backgroundColorMode == "match_health")
  if (mode == "gradient" or backgroundGradient) and PrepareHealthGradientCurve then
    frame._msufHealthGradientCurve, frame._msufHealthGradientChannels = PrepareHealthGradientCurve(h)
  else
    -- A text-only health gradient lazily seeds this on its next update. Clear
    -- the frame cache on every spec apply so changed colour stops are visible
    -- immediately without rechecking all nine values in the event hot path.
    frame._msufHealthGradientCurve = nil
    frame._msufHealthGradientChannels = nil
  end
  local channels = frame._msufHealthGradientChannels
  frame._msufHealthGradientReadPercent = backgroundGradient and channels and channels.ReadHealthPercent or nil
  frame._msufHealthGradientReadOpaque = backgroundGradient and channels and channels.ReadUnit or nil
  frame._msufHealthRuntimeColorEnabled = mode ~= "dark" and mode ~= "unified"
  frame._msufHealthRuntimeGradient = mode == "gradient"
  frame._msufHealthBackgroundColorMode = backgroundColorMode
  frame._msufHealthBackgroundColorDynamic = backgroundDynamic
  frame._msufHealthBackgroundGradient = backgroundGradient
  frame._msufGroupPercentCurrent = nil
  frame._msufHealthHasGradient = mode == "gradient" or backgroundGradient
  frame._msufHealthBackgroundRefresh = backgroundGradient and RefreshHealthGradientBackground
    or RefreshHealthBarBackgroundColor
  frame._msufHealthBackgroundRefreshValue = frame._msufHealthBackgroundRefresh
  frame._msufHealthBgDynamic = backgroundDynamic
  frame._msufHealthRuntimeColorUpdateEnabled = frame._msufHealthRuntimeColorEnabled or backgroundDynamic
  local texture = h and h.texture or spec and spec.texture or WHITE
  SetTexture(frame.hpBar, texture)
  if frame.hpBar.SetOrientation then
    -- Native fill axis; set-once per Apply, no hot-path cost. VERTICAL combines
    -- with SetReverseFill below (reverse flips the direction within the axis).
    local orientation = (h and h.vertical == true) and "VERTICAL" or "HORIZONTAL"
    if frame.hpBar._msufOrientation ~= orientation then
      frame.hpBar:SetOrientation(orientation)
      frame.hpBar._msufOrientation = orientation
      -- Force the reverse-fill block below to re-apply after an axis flip.
      frame.hpBar._msufReverseFill = nil
    end
  end
  if frame.hpBar.SetReverseFill then
    local reverse = h and h.reverse == true
    if frame.hpBar._msufReverseFill ~= reverse then
      frame.hpBar:SetReverseFill(reverse)
      frame.hpBar._msufReverseFill = reverse
    end
  end
  if h and h.chunked == true and trail and not trail._msufLossTrailPool
    and frame.MSUFUnitKey == "player" and frame._msufIsGroupFrame ~= true
    and not (spec and spec.scope == "group") and C.ExpandLossTrailPool then
    C.ExpandLossTrailPool(trail, frame, texture, 100, PLAYER_HEALTH_TRAIL_COPIES)
    local pool = trail._msufLossTrailPool
    if pool then
      local level = math_max(0, (frame.hpBar:GetFrameLevel() or 1) - 1)
      for i = 1, #pool do
        local snapshot = pool[i]
        snapshot:SetAllPoints(frame.hpBar)
        snapshot:SetFrameLevel(level)
        snapshot._msufLossBlendMode = "BLEND"
      end
    end
  end
  if frame._msufIsGroupFrame and (h and h.healthTenths == true or frame.hpBar._msufTenths) then
    MSUF.TextureLayer.PaintGroupTenths(frame, frame.hpBar, h and h.healthTenths == true, h and h.vertical)
  end
  ApplyLossTrailVisuals(trail, frame.hpBar, texture, h)
  ApplyHealthBackgroundFillMode(frame, h)
  local bar = frame.hpBar
  bar._msufMinMax = nil
  bar._msufHealthValue = nil
  bar._msufHealthMax = nil
  bar._msufHealthValueUnit = nil
  bar._msufHealthMaxUnit = nil
  bar._msufHealthMaxReady = nil
  bar._msufHealthPercentValue = nil
  bar._msufHealthPercentUnit = nil
  if SetBarSmoothing then
    SetBarSmoothing(frame.hpBar, h and h.smooth == true, h and h.chunked == true, trail, HealthLossFx(frame, h, texture))
  end
  -- The colour of a loss copy writes full opacity: without own opacity, style parts and range fade there is nothing to repeat.
  if bar._msufFillAlpha or frame._msufHealthFxRegions or frame._msufGFRangeHealthBoolOut then UF.RepeatHealthFxAlpha(frame) end
  if ApplyBarGradient then ApplyBarGradient(frame, frame.hpBar, h and h.barGradient, "hpGradients") end
  local gloss = h and h.barGloss
  if frame.hpGloss or (gloss and gloss.enabled) then C.ApplyBarGloss(frame, frame.hpBar, gloss, "hpGloss") end
  SetColor(frame, true)
  -- Apply is the authoritative cold path. A secure show/startup transition can
  -- reset the live texture while leaving our last-value cache intact, so never
  -- let that cache suppress the saved background opacity here.
  if ApplyBackgrounds then ApplyBackgrounds(frame, true, false, true) end
  ApplyRuntimeColor(frame, "MSUF_COLOR_CHANGE", frame.MSUFUnitKey, nil, nil, true)
  -- UnitFrames/Engine/MSUF_UF_Factory.lua owns the boss bar geometry and loads
  -- after the elements; a spec applies only once the core has loaded.
  MSUF.Require("ApplyBossPhysicalBarGeometry", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Health.lua", MSUF.UF.Factory)(frame)
end

function Health.GetEvents(frame, spec)
  if not RuntimeColorEnabledForSpec(spec) then return EVENTS end
  return RuntimeColorNeedsIdentityForSpec(spec) and IDENTITY_STATUS_COLOR_EVENTS or STATUS_COLOR_EVENTS
end

function Health.GetUnitlessEvents(frame, spec)
  if spec and spec.scope == "group" then
    return GROUP_LIFECYCLE_EVENTS
  end
  if frame and frame.MSUFUnitKey == "player" and RuntimeColorEnabledForSpec(spec) then
    return PLAYER_STATUS_COLOR_EVENTS
  end
  return nil
end

-- poll: a dependent-target poll tick. Secret values cannot be deduplicated, so
-- such a tick only moves a styled bar (bar._msufQuietSetValue) and starts no
-- health change parts; plain values reach the style only when they changed.
local function UpdateAbsoluteValues(frame, unit, hp, maxHP, refreshMax, animate, poll)
  local hpSecret = issecretvalue(hp) == true
  local maxSecret = issecretvalue(maxHP) == true
  if not hpSecret then
    hp = hp or 0
    if not IsFiniteNumber(hp) then hp = 0 end
  end
  if not maxSecret then
    maxHP = maxHP or 1
    if not IsFiniteNumber(maxHP) or maxHP <= 0 then maxHP = 1 end
  end
  local bar = frame.hpBar
  local maxNeedsRefresh = refreshMax == true
    or bar._msufHealthMaxReady ~= true
    or bar._msufHealthMaxUnit ~= unit
  local maxChanged = false
  if maxSecret then
    if maxNeedsRefresh then
      bar:SetMinMaxValues(0, maxHP)
      bar._msufMinMax = nil
    end
  else
    maxChanged = bar._msufMinMax ~= maxHP
    if maxChanged then
      bar:SetMinMaxValues(0, maxHP)
      bar._msufMinMax = maxHP
    end
  end
  if maxSecret then
    -- Secret values are opaque payloads: retain them only for native
    -- forwarding between UNIT_MAXHEALTH boundaries, never for comparison.
    if maxNeedsRefresh then
      bar._msufHealthMax = maxHP
      bar._msufHealthMaxUnit = unit
      bar._msufHealthMaxReady = true
    end
  else
    if maxNeedsRefresh or maxChanged then
      bar._msufHealthMax = maxHP
      bar._msufHealthMaxUnit = unit
      bar._msufHealthMaxReady = true
    end
  end
  if hpSecret
    or bar._msufHealthValue ~= hp
    or bar._msufHealthValueUnit ~= unit then
    local interp = animate == true and bar._msufSmoothInterp or nil
    local quiet = poll and hpSecret and bar._msufQuietSetValue
    if quiet then
      quiet(bar, hp)
      bar._msufInterpolating = bar._msufLiveGlide and true or nil
    elseif interp then
      bar:SetValue(hp, interp)
      bar._msufInterpolating = true
    else
      bar:SetValue(hp)
      bar._msufInterpolating = nil
    end
  end
  if hpSecret then
    bar._msufHealthValue = nil
    bar._msufHealthValueUnit = nil
  else
    bar._msufHealthValue = hp
    bar._msufHealthValueUnit = unit
  end
  bar._msufHealthPercentValue = nil
  bar._msufHealthPercentUnit = nil
  return hp, maxHP, false, hpSecret, maxSecret
end

local HEALTH_PLAN_PERCENT = 1
local HEALTH_PLAN_CURRENT = 2
local HEALTH_PLAN_ABSOLUTE = 3

local UNIT_SWAP_EVENT = C.UNIT_SWAP_EVENT
-- The new unit may have the same health: only a written value ends the previous unit's glide and effects.
local function ForgetPreviousUnit(frame, bar)
  bar._msufHealthValueUnit = nil
  local background = frame.healthBackgroundBar
  if background then background._msufHealthMissingUnit = nil end
  return true
end

local function UpdateAbsolute(frame, event, unit)
  -- UnitHealth/UnitHealthMax may return secret values. Keep these reads as
  -- pure pass-throughs; boolean fallback expressions would inspect the
  -- returned value before UpdateAbsoluteValues can handle it safely.
  local hp = UnitHealth(unit)
  local bar = frame.hpBar
  local refreshMax = event ~= "UNIT_HEALTH"
    or bar._msufHealthMaxReady ~= true
    or bar._msufHealthMaxUnit ~= unit
  local maxHP, poll
  if refreshMax then
    maxHP = UnitHealthMax(unit)
    if event == "MSUF_DEPENDENT_TARGET_POLL" then
      poll = true
    elseif bar._msufInterpolating and UNIT_SWAP_EVENT[event] then
      ForgetPreviousUnit(frame, bar)
    end
  else
    maxHP = bar._msufHealthMax
  end
  local animate = event == "UNIT_HEALTH" or poll
  local value, maximum, percentReady, hpSecret, maxSecret =
    UpdateAbsoluteValues(frame, unit, hp, maxHP, refreshMax, animate, poll)
  if frame._msufHealthBackgroundNeedsValue == true then
    if hpSecret or maxSecret then
      SetHealthBackgroundValue(frame, unit, nil, nil, animate)
    else
      SetHealthBackgroundValue(frame, unit, value / maximum * 100, false, animate)
    end
  end
  return value, maximum, percentReady, hpSecret, maxSecret
end

local function NotifyHealthState(frame, event, unit, hp, hpSecret)
  local group = frame._msufIsGroupFrame == true
  if group ~= true then
    -- Single-frame status owns UNIT_CONNECTION directly. Its health handoff is
    -- only the missing DEAD/GHOST boundary, so reject every other event before
    -- doing secret/type work on the steady-state route.
    if event ~= "UNIT_HEALTH" or not frame._msufUpdateStatusTextIndicator then return end
  elseif event ~= "UNIT_HEALTH" and event ~= "UNIT_CONNECTION" then
    -- UNIT_MAXHEALTH repainted the health colours, the gradient background
    -- included: a gone (dead or offline) background goes back over them.
    if event == "UNIT_MAXHEALTH" and frame._msufGFDeadBgState == true then
      local updateGoneState = frame._msufUpdateGroupVisualsGoneState
      if updateGoneState then
        if hpSecret == nil then hpSecret = issecretvalue(hp) == true end
        updateGoneState(frame, event, unit, hpSecret ~= true and type(hp) == "number" and hp or nil)
      end
    end
    return
  end
  if hpSecret == nil then hpSecret = issecretvalue(hp) == true end
  local seedHP = hpSecret ~= true and type(hp) == "number" and hp or nil
  local transitionNeeded = false
  if frame._msufStatusTextHealthRefresh ~= true then
    local value = frame._msufStatusTextValue
    if value == "DEAD" or value == "GHOST" or value == "OFFLINE" then
      -- Secret health still rechecks a visible gone label so resurrection and
      -- reconnect transitions remain authoritative.
      transitionNeeded = hpSecret == true or seedHP == nil or seedHP > 0
    elseif hpSecret ~= true and seedHP ~= nil and seedHP <= 0 then
      transitionNeeded = true
    end
  end
  local updateStatus
  if group then
    local groupStatus = frame._msufUpdateGroupStatusState
    if groupStatus and (event == "UNIT_CONNECTION" or transitionNeeded) then
      updateStatus = groupStatus
    end
    -- "Hide name on dead/offline" follows the same edges; the state is nil while the option is off.
    local nameHidden = frame._msufNameStatusHidden
    if nameHidden or nameHidden == false and (event == "UNIT_CONNECTION" or seedHP and seedHP <= 0) then
      UF.elements.NameText.Update(frame, event, unit)
    end
  elseif transitionNeeded then
    updateStatus = frame._msufUpdateStatusTextIndicator
  end
  if updateStatus then
    frame._msufHealthStateNotify = true
    updateStatus(frame, event, unit, seedHP)
    frame._msufHealthStateNotify = nil
  end
  local updateGoneState = group and frame._msufUpdateGroupVisualsGoneState or nil
  if updateGoneState then
    updateGoneState(frame, event, unit, seedHP)
  end
end

local function UpdateTextureLayerHealthState(update, frame, unit, hp, maxHP)
  if frame._msufSurfaceHealthColor
    and frame._msufHealthRuntimeGradient == true and frame._msufHealthStatusGone ~= true
    and frame._msufGradStashAt ~= nil then
    return update(frame, unit, hp, maxHP,
      frame._msufGradStashR, frame._msufGradStashG, frame._msufGradStashB)
  end
  return update(frame, unit, hp, maxHP)
end

-- Client capabilities do not change after these local API references are
-- loaded. Select once instead of carrying the absolute path through every
-- native-percent update. Both variants keep the public handoff contract.
local UpdateSingle
if UnitHealthPercent and SCALE_100 then
  -- hot path: kept whole (perf rule)
  UpdateSingle = function(frame, event, unit, group)
    if not frame then return end
    unit = unit or frame.MSUFUnitKey
    local rt, bar = frame._msufHealthSample, frame.hpBar
    if rt and rt._dispatchHealthPercentReady == true then
      rt._dispatchHealthPercent = nil
      rt._dispatchHealthPercentReady = nil
    end
    if not (bar and unit) then return end
    -- Keep the native percent write and its consumers in one pass. The group
    -- lane below owns its deferred-text contract; this lane must still hand
    -- the very same payload to immediate single-frame text consumers.
    local pct = UnitHealthPercent(unit, true, SCALE_100)
    local pctSecret = issecretvalue(pct)
    if not pctSecret and (type(pct) ~= "number" or pct ~= pct or (pct - pct) ~= 0) then pct = 0 end
    local healthTick = event == "UNIT_HEALTH"
    local animate = healthTick or event == "MSUF_DEPENDENT_TARGET_POLL"
    if bar._msufMinMax ~= 100 then
      bar:SetMinMaxValues(0, 100)
      bar._msufMinMax = 100
    end
    if pctSecret or bar._msufHealthPercentValue ~= pct or bar._msufHealthPercentUnit ~= unit
      or not animate and bar._msufInterpolating and UNIT_SWAP_EVENT[event] and ForgetPreviousUnit(frame, bar) then
      local interp = animate and bar._msufSmoothInterp
      if not healthTick and animate and pctSecret and bar._msufQuietSetValue then
        bar._msufQuietSetValue(bar, pct)
        bar._msufInterpolating = bar._msufLiveGlide and true or nil
      elseif interp then
        bar:SetValue(pct, interp)
        bar._msufInterpolating = true
      else
        bar:SetValue(pct)
        bar._msufInterpolating = nil
      end
      if pctSecret then
        if bar._msufHealthPercentValue ~= nil then
          bar._msufHealthPercentValue, bar._msufHealthPercentUnit = nil, nil
        end
      else
        bar._msufHealthPercentValue, bar._msufHealthPercentUnit = pct, unit
      end
    end
    if frame._msufHealthBackgroundNeedsValue == true then
      local bgBar = frame.healthBackgroundBar
      if bgBar and pctSecret and REVERSE_TO_100 and bgBar._msufHealthMissingMinMax == 100 then
        local missing = UnitHealthPercent(unit, true, REVERSE_TO_100)
        local bgInterp = animate and bar._msufSmoothInterp
        if bgInterp then
          if bar._msufLossFx and bar._msufChunkedLoss ~= true then bgInterp = bar._msufLiveGlide end
          if bgInterp then bgBar:SetValue(missing, bgInterp) else bgBar:SetValue(missing) end
        else
          bgBar:SetValue(missing)
        end
        if bgBar._msufHealthMissingValue ~= nil then
          bgBar._msufHealthMissingValue, bgBar._msufHealthMissingUnit = nil, nil
        end
      else
        SetHealthBackgroundValue(frame, unit, pct, pctSecret, animate)
      end
    end
    if rt and (not healthTick or frame._msufHealthDeferPercent ~= true)
      and frame._msufHealthPublishPercent == true then
      rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = pct, true
    end

    -- Static foreground + independent gradient background needs one painter,
    -- without the generic foreground/status resolver's intermediate calls.
    -- Apply already makes a gradient background dynamic and enables its color
    -- updates. These two flags fully select this route; do not recheck their
    -- derived flags on every value event.
    if animate and frame._msufHealthRuntimeColorEnabled == false
      and frame._msufHealthBackgroundGradient == true then
      local refresh = frame._msufHealthBackgroundRefreshValue or RefreshHealthBarBackgroundColor
      if refresh(frame, event, unit, pct, 100, nil, nil, true, pctSecret) ~= true then SetColor(frame) end
    elseif frame._msufHealthRuntimeColorUpdateEnabled ~= false
      and (not animate or RuntimeColorOnHealthEvent(frame, pct, pctSecret, event)) then
      if not ApplyRuntimeColor(frame, event, unit, pct, 100, nil, nil, true) then SetColor(frame) end
    end
    if group then
      NotifyHealthState(frame, event, unit, pct, pctSecret)
    else
      local updateTextureState = frame._msufSurfaceHealthUpdate
      if updateTextureState then
        UpdateTextureLayerHealthState(updateTextureState, frame, unit, pct, 100)
      end
      -- Reject ordinary alive/opaque ticks before the single-frame notifier.
      -- Visible gone labels and health-refresh owners retain every transition.
      if frame._msufUpdateStatusTextIndicator and (healthTick or frame._msufIsGroupFrame == true) then
        local statusVal = frame._msufStatusTextValue
        if frame._msufIsGroupFrame == true or frame._msufStatusTextHealthRefresh == true
          or (statusVal ~= nil and (statusVal == "DEAD" or statusVal == "GHOST" or statusVal == "OFFLINE"))
          or (not pctSecret and pct <= 0) then
          NotifyHealthState(frame, event, unit, pct, pctSecret)
        end
      end
    end
    return pct, nil, true
  end
else
  -- hot path: kept whole (perf rule)
  UpdateSingle = function(frame, event, unit, group)
    unit = unit or frame.MSUFUnitKey
    local rt = frame and frame._msufHealthSample
    if rt and rt._dispatchHealthPercentReady == true then
      rt._dispatchHealthPercent = nil
      rt._dispatchHealthPercentReady = nil
    end
    if not (frame and frame.hpBar and unit) then return end
    local hp, maxHP, absolutePercentReady, hpSecret = UpdateAbsolute(frame, event, unit)
    if frame._msufHealthRuntimeColorUpdateEnabled ~= false
      and ((event ~= "UNIT_HEALTH" and event ~= "MSUF_DEPENDENT_TARGET_POLL")
        or RuntimeColorOnHealthEvent(frame, hp, hpSecret, event)) then
      if not ApplyRuntimeColor(frame, event, unit, hp, maxHP) then SetColor(frame) end
    end
    if group then
      NotifyHealthState(frame, event, unit, hp, hpSecret)
    else
      local updateTextureState = frame._msufSurfaceHealthUpdate
      if updateTextureState then
        UpdateTextureLayerHealthState(updateTextureState, frame, unit, hp, maxHP)
      end
      if frame._msufUpdateStatusTextIndicator then
        NotifyHealthState(frame, event, unit, hp, hpSecret)
      end
    end
    return hp, maxHP, absolutePercentReady
  end
end

-- hot path: kept whole (perf rule)
local function UpdateSingleAbsolute(frame, event, unit)
  if not frame then return end
  unit = unit or frame.MSUFUnitKey
  local rt = frame._msufHealthSample
  if rt and rt._dispatchHealthPercentReady == true then
    rt._dispatchHealthPercent = nil
    rt._dispatchHealthPercentReady = nil
  end
  if not (frame.hpBar and unit) then return end

  local hp, maxHP, percentReady, hpSecret = UpdateAbsolute(frame, event, unit)
  if frame._msufHealthRuntimeColorUpdateEnabled ~= false
    and ((event ~= "UNIT_HEALTH" and event ~= "MSUF_DEPENDENT_TARGET_POLL")
        or RuntimeColorOnHealthEvent(frame, hp, hpSecret, event)) then
    if not ApplyRuntimeColor(frame, event, unit, hp, maxHP) then SetColor(frame) end
  end
  local updateTextureState = frame._msufSurfaceHealthUpdate
  if updateTextureState then
    UpdateTextureLayerHealthState(updateTextureState, frame, unit, hp, maxHP)
  end
  if frame._msufUpdateStatusTextIndicator then
    NotifyHealthState(frame, event, unit, hp, hpSecret)
  end
  return hp, maxHP, percentReady
end

-- hot path: kept whole (perf rule)
local function UpdateSingleCurrent(frame, event, unit)
  unit = unit or frame.MSUFUnitKey
  local rt = frame and frame._msufHealthSample
  if rt and rt._dispatchHealthPercentReady == true then
    rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil
  end
  if not (frame and frame.hpBar and unit) then return end

  -- CURRENT-only text can share UnitHealth with the bar. UnitHealthMax is
  -- retained by the absolute bar path between its own invalidation events, so
  -- steady health ticks avoid the extra UnitHealthPercent call entirely.
  local hp, maxHP, _, hpSecret = UpdateAbsolute(frame, event, unit)
  if frame._msufHealthRuntimeColorUpdateEnabled ~= false
    and ((event ~= "UNIT_HEALTH" and event ~= "MSUF_DEPENDENT_TARGET_POLL")
        or RuntimeColorOnHealthEvent(frame, hp, hpSecret, event)) then
    if not ApplyRuntimeColor(frame, event, unit, hp, maxHP) then SetColor(frame) end
  end
  local updateTextureState = frame._msufSurfaceHealthUpdate
  if updateTextureState then
    UpdateTextureLayerHealthState(updateTextureState, frame, unit, hp, maxHP)
  end
  if frame._msufUpdateStatusTextIndicator then
    NotifyHealthState(frame, event, unit, hp, hpSecret)
  end
  return hp, nil, false
end
local function UpdateGroup(frame, event, unit)
  -- Cold/explicit group updates share the generic immediate text handoff.
  -- UNIT_HEALTH selects one of the folded lanes below at route compilation.
  return UpdateSingle(frame, event, unit, true)
end

-- In combat this upvalue is the original sampler (or legacy group updater).
-- Switching it at the boundary leaves compiled UNIT_HEALTH routes unchanged.
local readGroupHealth = UnitHealthPercent

local function FinishGroupPercentTail(frame, event, unit, pct, secret, healthTick, backgroundApplied)
  if (not backgroundApplied or frame._msufHealthRuntimeColorEnabled ~= false)
    and frame._msufHealthRuntimeColorUpdateEnabled ~= false
    and (not healthTick or RuntimeColorOnHealthEvent(frame, pct, secret, event, backgroundApplied)) then
    -- A gone/status consumer can prevent the early return above. Its color
    -- handoff must retain the background-only result without evaluating it twice.
    if not ApplyRuntimeColor(frame, event, unit, pct, 100, nil, backgroundApplied, true) then SetColor(frame) end
  end

  -- A steady alive or secret tick with no visible gone label feeds the
  -- gone-state sink directly. Secret values keep the same nil seed that the
  -- full notifier would produce; every visible status transition retains that
  -- notifier contract.
  if healthTick
    and frame._msufStatusTextValue == nil
    and frame._msufNameStatusHidden ~= true
    and (secret or pct > 0) then
    local goneState = frame._msufUpdateGroupVisualsGoneState
    if goneState then
      local seedHP
      if not secret then seedHP = pct end
      goneState(frame, event, unit, seedHP)
    end
  else
    NotifyHealthState(frame, event, unit, pct, secret)
  end
end

local function FinishGroupSecretPostBar(frame, event, unit, pct)
  local backgroundApplied = false
  if frame._msufHealthBackgroundGradient == true and frame._msufHealthRuntimeGradient ~= true then
    local refresh = frame._msufHealthBackgroundRefreshValue or RefreshHealthBarBackgroundColor
    backgroundApplied = refresh(frame, event, unit, pct, 100, nil, nil, true, true) == true
  end
  if frame._msufHealthRuntimeGradient ~= true and frame._msufHealthStatusGone ~= true
    and frame._msufStatusTextValue == nil and frame._msufNameStatusHidden ~= true then
    local goneState = frame._msufUpdateGroupVisualsGoneState
    if goneState then goneState(frame, event, unit, nil) end
    return
  end
  FinishGroupPercentTail(frame, event, unit, pct, true, true, backgroundApplied)
end

-- Fold the group percent write, runtime-color gate, and steady status update
-- into one pass. Text-free/deferred routes use it directly; the immediate
-- percent-text wrapper below publishes its result only to that consumer.
-- hot path: kept whole (perf rule)
local function UpdateGroupPercentSample(frame, event, unit, seeded, pct, secret)
  unit = unit or frame.MSUFUnitKey
  local bar = frame and frame.hpBar
  if not (bar and unit) then return end
  local healthTick = event == "UNIT_HEALTH"
  if not seeded then
    pct = readGroupHealth(unit, true, SCALE_100)
    secret = issecretvalue(pct)
  end
  if not secret and (type(pct) ~= "number" or pct ~= pct or (pct - pct) ~= 0) then pct = 0 end
  if bar._msufMinMax ~= 100 then
    bar:SetMinMaxValues(0, 100)
    bar._msufMinMax = 100
  end
  if secret
    or bar._msufHealthPercentValue ~= pct
    or bar._msufHealthPercentUnit ~= unit then
    local interp = healthTick and bar._msufSmoothInterp
    if interp then
      bar:SetValue(pct, interp)
      bar._msufInterpolating = true
    else
      bar:SetValue(pct)
      bar._msufInterpolating = nil
    end
    if secret then
      if bar._msufHealthPercentValue ~= nil then
        bar._msufHealthPercentValue, bar._msufHealthPercentUnit = nil, nil
      end
    else
      bar._msufHealthPercentValue = pct
      bar._msufHealthPercentUnit = unit
    end
  end
  if frame._msufHealthBackgroundNeedsValue == true then
    local bgBar = frame.healthBackgroundBar
    if bgBar then
      if secret and REVERSE_TO_100 then
        local missing = UnitHealthPercent(unit, true, REVERSE_TO_100)
        if bgBar._msufHealthMissingMinMax ~= 100 then
          bgBar:SetMinMaxValues(0, 100)
          bgBar._msufHealthMissingMinMax = 100
        end
        local bgInterp = healthTick and bar._msufSmoothInterp
        if bgInterp then
          if bar._msufLossFx and bar._msufChunkedLoss ~= true then bgInterp = bar._msufLiveGlide end
          if bgInterp then bgBar:SetValue(missing, bgInterp) else bgBar:SetValue(missing) end
        else
          bgBar:SetValue(missing)
        end
        if bgBar._msufHealthMissingValue ~= nil then
          bgBar._msufHealthMissingValue, bgBar._msufHealthMissingUnit = nil, nil
        end
      else
        local missing = not secret and (100 - pct) or 0
        if missing < 0 then missing = 0 elseif missing > 100 then missing = 100 end
        if bgBar._msufHealthMissingMinMax ~= 100 then
          bgBar:SetMinMaxValues(0, 100)
          bgBar._msufHealthMissingMinMax = 100
        end
        if bgBar._msufHealthMissingValue ~= missing or bgBar._msufHealthMissingUnit ~= unit then
          local bgInterp = healthTick and bar._msufSmoothInterp
          if bgInterp then
            if bar._msufLossFx and bar._msufChunkedLoss ~= true then bgInterp = bar._msufLiveGlide end
            if bgInterp then bgBar:SetValue(missing, bgInterp) else bgBar:SetValue(missing) end
          else
            bgBar:SetValue(missing)
          end
          bgBar._msufHealthMissingValue, bgBar._msufHealthMissingUnit = missing, unit
        end
      end
    end
  end

  local backgroundApplied
  if healthTick
    and frame._msufHealthBackgroundGradient == true
    and frame._msufHealthRuntimeGradient ~= true then
    local refresh = frame._msufHealthBackgroundRefreshValue or RefreshHealthBarBackgroundColor
    backgroundApplied = refresh(frame, event, unit, pct, 100, nil, nil, true, secret) == true
  end

  if healthTick
    and frame._msufHealthRuntimeGradient ~= true
    and frame._msufHealthStatusGone ~= true
    and frame._msufStatusTextValue == nil
    and frame._msufNameStatusHidden ~= true
    and (secret or pct > 0) then
    local goneState = frame._msufUpdateGroupVisualsGoneState
    if goneState then
      if not secret and frame._msufGFDeadBgState == false and frame._msufGFDeadBgOffline ~= true then
        return pct, nil, true, secret
      end
      local seedHP
      if not secret then seedHP = pct end
      goneState(frame, event, unit, seedHP)
    end
    return pct, nil, true, secret
  end

  FinishGroupPercentTail(frame, event, unit, pct, secret, healthTick, backgroundApplied or false)
  return pct, nil, true, secret
end

-- Public event handlers may be called with arbitrary event payloads.
local function UpdateGroupPercentLean(frame, event, unit)
  return UpdateGroupPercentSample(frame, event, unit)
end

-- Native API and curve availability are fixed when this module loads. Bind
-- the supported updater once; a legacy client retains its guarded absolute
-- route without a capability decision on every update.
local groupHealthByPhase, retryGroupHealth
if UnitHealthPercent and SCALE_100 then
  local function ReadGroupHealthOutOfCombat(unit, predicted, curve)
    C.RetryGroupRezzUnit(unit)
    return UnitHealthPercent(unit, predicted, curve)
  end
  groupHealthByPhase = { [false] = UnitHealthPercent, [true] = UnitHealthPercent }
  retryGroupHealth = ReadGroupHealthOutOfCombat
else
  local function UpdateGroupHealthOutOfCombat(frame, event, unit)
    if event == "UNIT_HEALTH" then C.RetryGroupRezzUnit(unit) end
    return UpdateGroup(frame, event, unit)
  end
  readGroupHealth = UpdateGroup
  groupHealthByPhase = { [false] = UpdateGroup, [true] = UpdateGroup }
  retryGroupHealth = UpdateGroupHealthOutOfCombat
  UpdateGroupPercentLean = function(frame, event, unit)
    unit = unit or frame.MSUFUnitKey
    if not (frame and frame.hpBar and unit) then return end
    return readGroupHealth(frame, event, unit)
  end
end

-- Healthy groups keep the original native health reader until a resurrection
-- leaves a class color unresolved. Combat always uses the direct reader.
function C.WatchGroupRezzHealth(watch)
  local update = watch and retryGroupHealth or groupHealthByPhase[false]
  groupHealthByPhase[true] = update
  if C.groupRezzOutOfCombat then readGroupHealth = update end
end

function C.SetGroupRezzOutOfCombat(outOfCombat)
  readGroupHealth = groupHealthByPhase[outOfCombat]
  C.groupRezzOutOfCombat = outOfCombat
end

-- Only the synchronous percent-text route consumes this sample. Its selector
-- mirrors HealthText.SelectEventUpdate; deferred/value/absorb writers keep the
-- lean updater and never retain a restricted value across events. Publishing
-- through the existing dispatch slot also preserves Core's absolute-HP
-- contract for prediction and visual followers.
local function UpdateGroupPercentText(frame, event, unit)
  local pct, maxHP, percentReady = UpdateGroupPercentLean(frame, event, unit)
  if percentReady == true then
    local rt = frame._msufHealthSample
    if rt then
      rt._dispatchHealthPercent = pct
      rt._dispatchHealthPercentReady = true
    end
  end
  return pct, maxHP, percentReady
end

local function HealthValuePlan(frame)
  return frame and frame._msufHealthValuePlan or HEALTH_PLAN_PERCENT
end

local function UpdateColorOnly(frame, event, unit)
  if not (frame and frame.hpBar) then return end
  local frameUnit = frame.MSUFUnitKey
  if unit ~= nil and issecretvalue(unit) ~= true and unit ~= frameUnit then return end
  if not ApplyRuntimeColor(frame, event, frameUnit) then
    SetColor(frame)
  end
end

local function UpdateIdentityBackground(frame)
  -- A nickname refresh must not paint the class color over the group's death or offline tint.
  if frame and frame._msufGFDeadBgState then return false end
  local health = frame and frame.MSUFSpec and frame.MSUFSpec.health
  if not (health and BackgroundColorMode(health) == "class" and ApplyBackgrounds) then return false end
  ApplyBackgrounds(frame, true, false)
  return true
end

function Health.Update(frame, event, unit)
  if frame and frame._msufIsGroupFrame == true then
    return UpdateGroup(frame, event, unit)
  end
  -- A live sample can precede both the opponent event and protected frame cleanup.
  if frame and frame._msufArenaPrepLabel and not UF.ReadUnitExistsCached(frame, frame.MSUFUnitKey) then return end
  local plan = HealthValuePlan(frame)
  if plan == HEALTH_PLAN_ABSOLUTE then return UpdateSingleAbsolute(frame, event, unit) end
  if plan == HEALTH_PLAN_CURRENT then return UpdateSingleCurrent(frame, event, unit) end
  return UpdateSingle(frame, event, unit)
end

-- Distinct writers let a text-only plan change invalidate the previous bar sample.
local function ArenaWriter(update)
  return function(frame, event, unit)
    if frame._msufArenaPrepLabel and not UF.ReadUnitExistsCached(frame, frame.MSUFUnitKey) then return end
    return update(frame, event, unit)
  end
end

Health.UpdateArenaPercent = ArenaWriter(UpdateSingle)
Health.UpdateArenaCurrent = ArenaWriter(UpdateSingleCurrent)
Health.UpdateArenaAbsolute = ArenaWriter(UpdateSingleAbsolute)

function Health.SelectUpdate(frame, spec)
  if (spec and spec.scope == "group") or (frame and frame._msufIsGroupFrame == true) then
    -- No health-text consumers -> the folded single-pass lane. Any text slot,
    -- percent need, or health-driven text color keeps the generic group path
    -- that owns the text-runtime percent handshake.
    if frame._msufHealthConsumers ~= true then
      return UpdateGroupPercentLean
    end
    return UpdateGroup
  end
  local plan = HealthValuePlan(frame)
  local arena = spec and spec.key == "arena"
  -- Identity and maximum changes refresh the absolute range even for
  -- CURRENT-only text. Forward it to prediction in the same dispatch.
  if plan == HEALTH_PLAN_ABSOLUTE or plan == HEALTH_PLAN_CURRENT then
    return arena and Health.UpdateArenaAbsolute or UpdateSingleAbsolute
  end
  return arena and Health.UpdateArenaPercent or UpdateSingle
end

function Health.SelectEventUpdate(frame, spec, event)
  -- Compile the handoff only for the matching immediate percent-text consumer.
  -- All deferred and text-free routes keep the folded bar-only path; cold
  -- max/connection/identity events retain the full updater.
  if event == "UNIT_HEALTH" and spec and spec.scope == "group" then
    if frame._msufHealthSyncPercent then
      return UpdateGroupPercentText
    end
    return UpdateGroupPercentLean
  end
  if event == "UNIT_HEALTH" and frame and frame._msufIsGroupFrame ~= true
      and frame._msufHealthValuePlan == HEALTH_PLAN_CURRENT then
    -- The warm bar's retained maximum is not a new sample.
    return spec and spec.key == "arena" and Health.UpdateArenaCurrent or UpdateSingleCurrent
  end
  -- UNIT_FLAGS changes dead/ghost/AFK/DND status, not the health value. The
  -- color resolver performs the exact status and (for gradient mode) native
  -- curve reads it needs, so a second UnitHealthPercent + StatusBar write is
  -- redundant here.
  if COLOR_ONLY_EVENTS[event] == true then
    return UpdateColorOnly
  end
  return nil
end

Health.UpdateValue = Health.Update
Health.UpdateValuePlain = Health.Update
Health.UpdateValueStatic = Health.Update
Health.UpdateValueStaticPlain = Health.Update
Health.UpdateValueGroupStatic = UpdateGroup
Health.UpdateValueGroupPercent = UpdateGroup
Health.UpdateValueGroupPercentLean = UpdateGroupPercentLean
Health.UpdateValueGroupPercentText = UpdateGroupPercentText
-- Static implementations are exposed on the element descriptor so Core can
-- safely intern direct route prototypes without retaining frame-owned closures.
Health.UpdateColorOnly = UpdateColorOnly
Health.UpdateValueSinglePercent = UpdateSingle
Health.UpdateValueSingleCurrent = UpdateSingleCurrent
Health.UpdateValueSingleAbsolute = UpdateSingleAbsolute
Health.UpdateValuePercent = Health.Update
Health.UpdateMaxValue = Health.Update
Health.UpdateMaxValuePlain = Health.Update
Health.UpdateMaxValueStatic = Health.Update
Health.UpdateMaxValueStaticPlain = Health.Update
Health.UpdateConnectionState = Health.Update
Health.UpdateIdentityColor = Health.Update
Health.UpdateIdentityBackground = UpdateIdentityBackground
function Health.SelectGroupHealthUpdater(frame)
  if not frame then return nil end
  local update = Health.SelectUpdate(frame, frame.MSUFSpec)
  local updateKey = UF._updateKeys and UF._updateKeys.Health
  if updateKey and frame._msufActiveElements and frame._msufActiveElements.Health == true then
    if frame[updateKey] ~= update then
      local bar = frame.hpBar
      if bar then
        bar._msufHealthValue = nil
        bar._msufHealthValueUnit = nil
        bar._msufHealthMax = nil
        bar._msufHealthMaxUnit = nil
        bar._msufHealthMaxReady = nil
        bar._msufHealthPercentValue = nil
        bar._msufHealthPercentUnit = nil
      end
    end
    frame[updateKey] = update
  end
  return update
end

function Health.RefreshColor(frameOrUnit, event)
  local frame = frameOrUnit
  if type(frameOrUnit) == "string" then
    frame = UF.frames and UF.frames[frameOrUnit]
  end
  if not (frame and frame.hpBar) then return false end
  local foregroundDynamic = frame._msufHealthRuntimeColorEnabled
  if foregroundDynamic == nil then foregroundDynamic = RuntimeColorEnabled(frame) end
  if foregroundDynamic ~= true then SetColor(frame, true) end
  if ApplyRuntimeColor(frame, event or "MSUF_COLOR_CHANGE", frame.MSUFUnitKey, nil, nil, true) then
    return true
  end
  SetColor(frame, true)
  return true
end

ExportPublic("MSUF_UFCore_RefreshHealthBarColor", Health.RefreshColor)

-- Preview painters supply synthetic health instead of the unit's live value.
function Health.PaintSampleBackgroundValue(frame, fraction, animate)
  if frame._msufHealthBackgroundNeedsValue ~= true then return end
  local animateBackground = animate == true and frame.hpBar._msufChunkedLoss ~= true
  SetHealthBackgroundValue(frame, nil, fraction * 100, false, animateBackground)
end

--- Scene form of the dynamic health background (health gradient, match health): the colour of the health the sample
--- bar shows. The live refreshers read the unit's own health percent, or paint a fixed fallback tint when the frame
--- holds no unit; a scene frame stands for a sample and asks the client nothing.
function Health.PaintSampleBackground(frame, fraction)
  local spec = frame and frame.MSUFSpec
  local health = spec and spec.health
  if not health then return false end
  local mode = BackgroundColorMode(health)
  if mode == "match_health" then
    return RefreshHealthBarBackgroundColor(frame, "MSUF_SAMPLE", nil, nil, nil, nil, true) == true
  end
  if mode ~= "health_gradient" then return false end
  local texture = frame.hpBarBG or frame.healthBg or frame.bg
  if not texture then return false end
  local r, g, b = C.PreviewHealthGradientColor(health, fraction)
  local background = health.background
  local a = background and background.a
  if type(a) ~= "number" then a = spec.backgroundAlpha or 0.9 end
  if a < 0 then a = 0 elseif a > 1 then a = 1 end
  texture:SetVertexColor(r, g, b, a)
  frame._msufHPBgR, frame._msufHPBgG, frame._msufHPBgB, frame._msufHPBgA = r, g, b, a
  return true
end

--- Scene form: the health values, background and colours from a sample, with no client query.
function Health.PaintSample(frame, unit, hp, hpMax, animate)
  local bar = frame and frame.hpBar
  if not bar then return false end
  local animateValue = animate == true
  -- A synthetic gain must not claim the loss copy before real damage. Sample
  -- values are plain, so a heal style still plays its heal and edge parts.
  local play = bar._msufTrailPlay
  if animateValue and bar._msufChunkedLoss == true then
    local previous = bar._msufHealthValue
    local sameUnit = bar._msufHealthValueUnit == unit and previous ~= nil
    if not sameUnit then
      animateValue = false
    elseif hp >= previous then
      if bar._msufLossFx then bar._msufTrailPlay = nil else animateValue = false end
    end
  end
  UpdateAbsoluteValues(frame, unit, hp, hpMax, true, animateValue)
  bar._msufTrailPlay = play
  if animate ~= true and bar._msufChunkedLoss then bar:SetValue(hp) end
  Health.PaintSampleBackgroundValue(frame, hp / hpMax, animateValue)
  local health = frame.MSUFSpec and frame.MSUFSpec.health
  if frame._msufHealthRuntimeGradient == true and health then
    local state = frame._msufUnitState
    local class = state and state.isPlayer and state.classToken
    local r, g, b = C.PreviewHealthGradientColor(health, hp / hpMax, health.gradientPreset, class)
    C.ApplyStatusColor(bar, r, g, b)
    frame._msufGradStashR, frame._msufGradStashG, frame._msufGradStashB = r, g, b
    if health.gradientPreset then frame._msufGradStashAt = nil
    else frame._msufGradStashAt = GetTime and GetTime() or 0 end
  else
    local scene, state = frame._msufPreviewScene, frame._msufUnitState
    if scene and scene.choiceProfile and health and health.mode == "class" and state and state.isPlayer and state.classToken then
      C.ApplyStatusColor(bar, UF.Config.ResolveClassColor(scene.choiceProfile, state.classToken))
    else
      -- The background is painted from the sample below: its live refresh reads the unit's own health.
      ApplyRuntimeColor(frame, "MSUF_SAMPLE", unit, hp, hpMax, true, true, true)
    end
  end
  if ApplyBackgrounds then
    local dynamic = frame._msufHealthBgDynamic
    frame._msufHealthBgDynamic = false
    ApplyBackgrounds(frame, true, false, true)
    frame._msufHealthBgDynamic = dynamic
  end
  Health.PaintSampleBackground(frame, hp / hpMax)
  return true
end

Health.Routes = { basic = true, identityBar = true }
Health.Routes.SelectNeeds = Health.SelectGroupHealthUpdater
UF.RegisterElement("Health", Health)

if UF.RouteCompiler then
  local Compiler = UF.RouteCompiler
  local RouteCache = setmetatable({ directHealth = {}, directGroupHealth = {} }, { __index = Compiler.Cache })
  local IsRegisteredElementFunction = Compiler.IsRegisteredFunction
  local RouteCacheLeaf = Compiler.RouteCacheLeaf
  local SharedDirectRoute = Compiler.SharedDirectRoute
  local BeginFrameEvent, EndFrameEvent = Compiler.BeginFrameEvent, Compiler.EndFrameEvent
  local GetUpdateKey = Compiler.GetUpdateKey
  local SelectElementEventUpdate = Compiler.SelectEventUpdate
  local HEALTH_EVENTS = {
    UNIT_HEALTH = true,
    UNIT_MAXHEALTH = true,
    UNIT_CONNECTION = true,
    PARTY_MEMBER_ENABLE = true,
    PARTY_MEMBER_DISABLE = true,
  }
  -- Route-closure contract for BuildHealthRoute and BuildGroupHealthRoute.
  -- `self._msufTextDirtyMask` is the deferred text drain's pending mask owned by
  -- MSUF_UF_Text_Runtime: bit 1 (value 1) = a HealthText repaint is already
  -- queued, bit 2 (value 2) = a PowerText repaint is queued, 3 = both. The test
  -- `dirty ~= 1 and dirty ~= 3` means "health bit clear" (mask nil or 2) spelled
  -- without a bit library, so the queued drain, not this tick, repaints text.
  -- `self._msufPredictionHealthVisualActive` is the flag Prediction publishes
  -- while a health-dependent absorb visual exists; false skips that follower.
  -- The ten near-identical closures below are intentional unrolling: every
  -- archetype (target-bound vs unit-bound, gated vs plain prediction, gated vs
  -- plain text, with or without visuals, dispatch-free vs Begin/EndFrameEvent)
  -- is one straight-line function whose captured nils were decided once at
  -- compile time, so the dominant UNIT_HEALTH tick pays no per-event branching.
  -- Do not fold them into a generic closure or a shared helper. BuildHealthRoute
  -- only selects the archetype builder below; each builder returns its closures
  -- unchanged.
  local function BuildDispatchFreeGatedRoute(barFn, textFn, predictionFn, routeUnitless, target)
    -- This exact UNIT_HEALTH archetype has no shared state consumer: Health
    -- owns the bar payload, Prediction is a frame-local gate/follower, and the
    -- deferred text marker retains no event payload. Group UNIT_HEALTH already
    -- uses the same dispatch-free contract; single frames can avoid the token
    -- churn too while connection/max/visual routes keep coherent dispatch.
    if target then
      -- hot path: kept whole (perf rule)
      return function(self, ev, _unit)
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, target) end
        if self._msufPredictionHealthVisualActive == true then
          if percentReady == true then
            predictionFn(self, ev, target)
          else
            predictionFn(self, ev, target, hp, hpMax)
          end
        end
        local dirty = self._msufTextDirtyMask
        if dirty ~= 1 and dirty ~= 3 then
          if percentReady == true then textFn(self, ev, target) else textFn(self, ev, target, hp, hpMax) end
        end
      end
    end
    -- hot path: kept whole (perf rule)
    return function(self, ev, unit)
      local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
      if self._msufPredictionHealthVisualActive == true then
        if percentReady == true then
          predictionFn(self, ev, u)
        else
          predictionFn(self, ev, u, hp, hpMax)
        end
      end
      local dirty = self._msufTextDirtyMask
      if dirty ~= 1 and dirty ~= 3 then
        if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
      end
    end
  end

  -- hot path: kept whole (perf rule)
  local function BuildGatedRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target)
    if target then
      -- hot path: kept whole (perf rule)
      return function(self, ev, _unit)
        BeginFrameEvent(self, ev)
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, target) end
        if self._msufPredictionHealthVisualActive == true then
          if percentReady == true then
            predictionFn(self, ev, target)
          else
            predictionFn(self, ev, target, hp, hpMax)
          end
        end
        local dirty = self._msufTextDirtyMask
        if dirty ~= 1 and dirty ~= 3 then
          if percentReady == true then textFn(self, ev, target) else textFn(self, ev, target, hp, hpMax) end
        end
        if visualsFn then visualsFn(self, ev, target, hp, hpMax, percentReady) end
        EndFrameEvent(self)
      end
    end
    -- hot path: kept whole (perf rule)
    return function(self, ev, unit)
      BeginFrameEvent(self, ev)
      local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
      if self._msufPredictionHealthVisualActive == true then
        if percentReady == true then
          predictionFn(self, ev, u)
        else
          predictionFn(self, ev, u, hp, hpMax)
        end
      end
      local dirty = self._msufTextDirtyMask
      if dirty ~= 1 and dirty ~= 3 then
        if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
      end
      if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
      EndFrameEvent(self)
    end
  end

  -- hot path: kept whole (perf rule)
  local function BuildPredictionGatedRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target)
    if target then
      -- hot path: kept whole (perf rule)
      return function(self, ev, _unit)
        BeginFrameEvent(self, ev)
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, target) end
        if self._msufPredictionHealthVisualActive == true then
          if percentReady == true then
            predictionFn(self, ev, target)
          else
            predictionFn(self, ev, target, hp, hpMax)
          end
        end
        if textFn then
          if percentReady == true then textFn(self, ev, target) else textFn(self, ev, target, hp, hpMax) end
        end
        if visualsFn then visualsFn(self, ev, target, hp, hpMax, percentReady) end
        EndFrameEvent(self)
      end
    end
    -- hot path: kept whole (perf rule)
    return function(self, ev, unit)
      BeginFrameEvent(self, ev)
      local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
      if self._msufPredictionHealthVisualActive == true then
        if percentReady == true then
          predictionFn(self, ev, u)
        else
          predictionFn(self, ev, u, hp, hpMax)
        end
      end
      if textFn then
        if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
      end
      if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
      EndFrameEvent(self)
    end
  end

  -- hot path: kept whole (perf rule)
  local function BuildTextGatedRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target)
    if target then
      return function(self, ev, _unit)
        BeginFrameEvent(self, ev)
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, target) end
        if predictionFn then
          if percentReady == true then predictionFn(self, ev, target) else predictionFn(self, ev, target, hp, hpMax) end
        end
        local dirty = self._msufTextDirtyMask
        if dirty ~= 1 and dirty ~= 3 then
          if percentReady == true then textFn(self, ev, target) else textFn(self, ev, target, hp, hpMax) end
        end
        if visualsFn then visualsFn(self, ev, target, hp, hpMax, percentReady) end
        EndFrameEvent(self)
      end
    end
    return function(self, ev, unit)
      BeginFrameEvent(self, ev)
      local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
      if predictionFn then
        if percentReady == true then predictionFn(self, ev, u) else predictionFn(self, ev, u, hp, hpMax) end
      end
      local dirty = self._msufTextDirtyMask
      if dirty ~= 1 and dirty ~= 3 then
        if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
      end
      if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
      EndFrameEvent(self)
    end
  end

  local function BuildTargetRoute(barFn, textFn, predictionFn, visualsFn, target)
    if not predictionFn then
      return function(self, ev, _unit)
        BeginFrameEvent(self, ev)
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, target) end
        if textFn then
          if percentReady == true then textFn(self, ev, target) else textFn(self, ev, target, hp, hpMax) end
        end
        if visualsFn then visualsFn(self, ev, target, hp, hpMax, percentReady) end
        EndFrameEvent(self)
      end
    end
    -- hot path: kept whole (perf rule)
    return function(self, ev, _unit)
      BeginFrameEvent(self, ev)
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, target) end
      if percentReady == true then
        predictionFn(self, ev, target)
      else
        predictionFn(self, ev, target, hp, hpMax)
      end
      if textFn then
        if percentReady == true then textFn(self, ev, target) else textFn(self, ev, target, hp, hpMax) end
      end
      if visualsFn then visualsFn(self, ev, target, hp, hpMax, percentReady) end
      EndFrameEvent(self)
    end
  end

  -- hot path: kept whole (perf rule)
  local function BuildUnitRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless)
    if not predictionFn then
      return function(self, ev, unit)
        BeginFrameEvent(self, ev)
        local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
        if textFn then
          if ev == "UNIT_MAXHEALTH" then
            local bound = self.MSUFUnitKey
            if issecretvalue(u) or issecretvalue(bound) or u ~= bound then return EndFrameEvent(self) end
          end
          if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
        end
        if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
        EndFrameEvent(self)
      end
    end
    -- hot path: kept whole (perf rule)
    return function(self, ev, unit)
      BeginFrameEvent(self, ev)
      local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
      local token = self._msufDispatchToken
      local _, maximum
      if percentReady == true then
        _, maximum = predictionFn(self, ev, u)
      else
        predictionFn(self, ev, u, hp, hpMax)
      end
      if textFn then
        if ev == "UNIT_MAXHEALTH" then
          local bound = self.MSUFUnitKey
          if issecretvalue(u) or issecretvalue(bound) or u ~= bound then return EndFrameEvent(self) end
        end
        if percentReady == true then
          local rt = self._msufHealthSample
          if ev == "UNIT_MAXHEALTH" and rt and rt.healthNeedsMax and token == self._msufDispatchToken then
            textFn(self, ev, u, nil, maximum)
          else
            textFn(self, ev, u)
          end
        else
          textFn(self, ev, u, hp, hpMax)
        end
      end
      if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
      EndFrameEvent(self)
    end
  end

  local function BuildHealthRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target,
      predictionGated, textDirtyGated)
    -- UNIT_HEALTH can compile two followers whose common state is already known
    -- on the frame: the prediction owner publishes whether a health-dependent
    -- absorb visual exists, while the text coalescer publishes its pending bit.
    -- Keep those gates in this route so the overwhelmingly common no-op tick
    -- never crosses either follower function boundary.
    if predictionGated == true and textDirtyGated == true and predictionFn and textFn then
      if not visualsFn then
        return BuildDispatchFreeGatedRoute(barFn, textFn, predictionFn, routeUnitless, target)
      end
      return BuildGatedRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target)
    end
    if predictionGated == true and predictionFn then
      return BuildPredictionGatedRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target)
    end
    if textDirtyGated == true and textFn then
      return BuildTextGatedRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless, target)
    end
    if target then
      return BuildTargetRoute(barFn, textFn, predictionFn, visualsFn, target)
    end
    return BuildUnitRoute(barFn, textFn, predictionFn, visualsFn, routeUnitless)
  end

  -- A nested update, rebinding or in-place text compilation retires the
  -- outer sample.
  local function BuildGroupSyncPercentRoute(predictionFn, textFn)
    return function(self, ev, unit)
      local u = unit or self.MSUFUnitKey
      local bar = self.hpBar
      if not (bar and u) then
        if self._msufPredictionHealthVisualActive == true then predictionFn(self, ev, u) end
        return textFn(self, ev, u)
      end
      local rt = self._msufHealthSample
      self._msufGroupPercentCurrent = true
      local pct = readGroupHealth(u, true, SCALE_100)
      local secret = issecretvalue(pct)
      if secret and ev == "UNIT_HEALTH" and not bar._msufSmoothInterp then
        if bar._msufMinMax ~= 100 then
          bar:SetMinMaxValues(0, 100)
          bar._msufMinMax = 100
        end
        bar:SetValue(pct)
        bar._msufInterpolating = nil
        if bar._msufHealthPercentValue ~= nil then
          bar._msufHealthPercentValue, bar._msufHealthPercentUnit = nil, nil
        end
        if self._msufHealthBackgroundNeedsValue == true then
          local bgBar = self.healthBackgroundBar
          if bgBar then
            if bar._msufSmoothInterp then
              SetHealthBackgroundValue(self, u, pct, true, true)
            else
              local missing = UnitHealthPercent(u, true, REVERSE_TO_100)
              if bgBar._msufHealthMissingMinMax ~= 100 then
                bgBar:SetMinMaxValues(0, 100)
                bgBar._msufHealthMissingMinMax = 100
              end
              bgBar:SetValue(missing)
              if bgBar._msufHealthMissingValue ~= nil then
                bgBar._msufHealthMissingValue, bgBar._msufHealthMissingUnit = nil, nil
              end
            end
          end
        end
        if self._msufHealthHasGradient == true
          or self._msufHealthStatusGone == true
          or self._msufStatusTextValue ~= nil
          or self._msufNameStatusHidden == true
          or self._msufUpdateGroupVisualsGoneState then
          FinishGroupSecretPostBar(self, ev, u, pct)
        end
      else
        local skippedMax, skippedReady
        pct, skippedMax, skippedReady, secret = UpdateGroupPercentSample(self, ev, u, true, pct, secret)
      end
      if self._msufPredictionHealthVisualActive == true then predictionFn(self, ev, u) end
      if not self._msufGroupPercentCurrent then return end
      self._msufGroupPercentCurrent = nil
      if issecretvalue(u) or u ~= self.MSUFUnitKey then return end
      if rt ~= self._msufHealthSample then return textFn(self, ev, u) end
      if rt and rt == self._msufTextRuntime then
        -- A bar-only repaint (dead tint, status label) leaves a sample no text read. This pass read the unit itself.
        if rt._dispatchHealthPercentReady then
          rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil
        end
        if self._msufTextDirtyMask == nil then
          local fs = secret and rt.healthSecretPctFS
          if fs then
            rt._msufGFHotHealthHP = nil
            rt.healthMissing = nil
            rt._lastHpRaw = nil
            rt._lastHpMaxRaw = nil
            fs._aText = nil
            fs._aTextPlain = nil
            fs._aFmtP = nil
            fs:SetFormattedText(rt.healthSecretPctPattern, pct)
            local mirror = self._msufHealthTextMirror
            if mirror then mirror(self) end
            return
          end
          local hotPct = rt.healthHotFromPercent
          if hotPct then
            hotPct(self, ev, u, pct, secret)
            local mirror = self._msufHealthTextMirror
            if mirror then mirror(self) end
            return
          end
        elseif rt.healthHotFromPercent then
          rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = pct, true
        end
      end
      textFn(self, ev, u)
    end
  end

  -- UNIT_HEALTH is the dominant group-frame event. Health passes every value
  -- needed by its text/prediction/visual followers, so the steady route has no
  -- shared unit-state consumer and must not enter the generic dispatch protocol.
  -- Rare connection/max-health/lifecycle paths retain BuildHealthRoute and its
  -- coherent state snapshot.
  local function BuildGroupHealthRoute(barFn, textFn, predictionFn, visualsFn, predictionGated,
      textDirtyGated)
    -- Compiled routes pass exactly three arguments. Only public handlers
    -- need the wrapper that keeps event payloads out of the sample slots.
    if barFn == UpdateGroupPercentLean and UnitHealthPercent and SCALE_100 then
      barFn = UpdateGroupPercentSample
    end
    -- Bar-only gated archetype (group percent bar, no text, no extra visuals):
    -- the steady no-absorb UNIT_HEALTH tick is exactly one updater call.
    if predictionGated == true and barFn and not textFn and not visualsFn then
      return function(self, ev, unit)
        local u = unit or self.MSUFUnitKey
        local hp, hpMax, percentReady = barFn(self, ev, u)
        if self._msufPredictionHealthVisualActive == true then
          if percentReady == true then
            predictionFn(self, ev, u)
          else
            predictionFn(self, ev, u, hp, hpMax)
          end
        end
      end
    end
    if not predictionFn then
      return function(self, ev, unit)
        local u = unit or self.MSUFUnitKey
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
        if textFn then
          local dirty = self._msufTextDirtyMask
          if textDirtyGated ~= true or (dirty ~= 1 and dirty ~= 3) then
            if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
          end
        end
        if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
      end
    end

    -- The standard percent writer consumes its sample on this stack.
    -- Decimal and custom writers retain their existing dispatch contract.
    if predictionGated and barFn == UpdateGroupPercentText and UnitHealthPercent
      and SCALE_100 and textFn and not textDirtyGated and not visualsFn then
      local element = UF.elements.HealthText
      if REVERSE_TO_100 and element and textFn == element.UpdateHealthTextValues then
        return BuildGroupSyncPercentRoute(predictionFn, textFn)
      end
      return function(self, ev, unit)
        local u = unit or self.MSUFUnitKey
        local pct, _, ready = UpdateGroupPercentLean(self, ev, u)
        if ready then
          local rt = self._msufHealthSample
          if rt then
            rt._dispatchHealthPercent = pct
            rt._dispatchHealthPercentReady = true
          end
          if self._msufPredictionHealthVisualActive == true then predictionFn(self, ev, u) end
          textFn(self, ev, u)
        else
          if self._msufPredictionHealthVisualActive == true then predictionFn(self, ev, u, nil, nil) end
          textFn(self, ev, u, nil, nil)
        end
      end
    end

    if predictionGated == true then
      -- hot path: kept whole (perf rule)
      return function(self, ev, unit)
        local u = unit or self.MSUFUnitKey
        local hp, hpMax, percentReady
        if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
        -- Absorb-data events own this plain gate. The common no-absorb member
        -- therefore pays no Prediction call at all on UNIT_HEALTH.
        if self._msufPredictionHealthVisualActive == true then
          if percentReady == true then
            predictionFn(self, ev, u)
          else
            predictionFn(self, ev, u, hp, hpMax)
          end
        end
        if textFn then
          local dirty = self._msufTextDirtyMask
          if textDirtyGated ~= true or (dirty ~= 1 and dirty ~= 3) then
            if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
          end
        end
        if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
      end
    end

    -- hot path: kept whole (perf rule)
    return function(self, ev, unit)
      local u = unit or self.MSUFUnitKey
      local hp, hpMax, percentReady
      if barFn then hp, hpMax, percentReady = barFn(self, ev, u) end
      if percentReady == true then
        predictionFn(self, ev, u)
      else
        predictionFn(self, ev, u, hp, hpMax)
      end
      if textFn then
        local dirty = self._msufTextDirtyMask
        if textDirtyGated ~= true or (dirty ~= 1 and dirty ~= 3) then
          if percentReady == true then textFn(self, ev, u) else textFn(self, ev, u, hp, hpMax) end
        end
      end
      if visualsFn then visualsFn(self, ev, u, hp, hpMax, percentReady) end
    end
  end

  local function SharedGroupHealthRoute(barFn, textFn, predictionFn, visualsFn, predictionGated,
      textDirtyGated)
    if (barFn and not IsRegisteredElementFunction(barFn))
      or (textFn and not IsRegisteredElementFunction(textFn))
      or (predictionFn and not IsRegisteredElementFunction(predictionFn))
      or (visualsFn and not IsRegisteredElementFunction(visualsFn)) then
      return BuildGroupHealthRoute(barFn, textFn, predictionFn, visualsFn,
        predictionGated, textDirtyGated)
    end
    local mode = predictionGated == true and "prediction-gated" or "direct"
    if textDirtyGated == true then mode = mode .. ":text-dirty-gated" end
    local leaf, key = RouteCacheLeaf(RouteCache.directGroupHealth,
      barFn, textFn, predictionFn, visualsFn, mode, nil)
    local route = leaf[key]
    if not route then
      route = BuildGroupHealthRoute(barFn, textFn, predictionFn, visualsFn,
        predictionGated, textDirtyGated)
      leaf[key] = route
    end
    RouteCache.sharedRoutes[route] = true
    return route
  end

  -- UNIT_CONNECTION carries isConnected in the slot where its followers take the health handoff. The direct routes
  -- never forward it; this is the same for a frame with a listener they do not know (portrait, status text, fade).
  local function BuildMixedConnectionRoute(list, target)
    local count = #list
    return function(self, ev, unit)
      BeginFrameEvent(self, ev)
      local u = target or unit or self.MSUFUnitKey
      for i = 1, count, 2 do
        list[i](self, ev, list[i + 1] == true and self.MSUFUnitKey or u)
      end
      EndFrameEvent(self)
    end
  end

  local function Compile(frame, event, list, target)
    local count = #list
    local barElement = Health
    local barBase = frame[GetUpdateKey("Health")]
    local barUpdate = barBase
      and SelectElementEventUpdate(barElement, frame, event, barBase) or barBase
    local textElement = UF.elements.HealthText
    local textBase = frame[GetUpdateKey("HealthText")]
    local textUpdate = textBase and SelectElementEventUpdate(textElement, frame, event, textBase) or nil
    local predictionUpdate
    local visualsUpdate
    local predictionBase = frame[GetUpdateKey("Prediction")]
    if predictionBase then
      predictionUpdate = SelectElementEventUpdate(UF.elements.Prediction, frame, event, predictionBase)
    end
    local visualsBase = frame[GetUpdateKey("GroupVisuals")]
    if visualsBase then
      visualsUpdate = SelectElementEventUpdate(UF.elements.GroupVisuals, frame, event, visualsBase)
    end
    local barFn, textFn, predictionFn, visualsFn
    local routeUnitless
    local direct = true
    for i = 1, count, 2 do
      local update = list[i]
      local unitless = list[i + 1] == true
      if routeUnitless == nil then
        routeUnitless = unitless
      elseif routeUnitless ~= unitless then
        direct = false
        break
      end
      if update == barUpdate then
        barFn = update
      elseif update == textUpdate then
        textFn = update
      elseif predictionUpdate and update == predictionUpdate then
        predictionFn = update
      elseif visualsUpdate and update == visualsUpdate then
        visualsFn = update
      else
        direct = false
        break
      end
    end
    if direct == true and (barFn or textFn or predictionFn or visualsFn) then
      local prediction = event == "UNIT_HEALTH" and UF.elements.Prediction or nil
      local predictionGated = predictionFn and prediction
        and prediction.HealthVisualGateUpdates
        and prediction.HealthVisualGateUpdates[predictionFn] == true
      local healthText = event == "UNIT_HEALTH" and UF.elements.HealthText or nil
      local textDirtyGated = textFn and healthText
        and healthText.DirtyGateUpdates
        and healthText.DirtyGateUpdates[textFn] == true
      if frame._msufCoreScope == "group" and event == "UNIT_HEALTH"
        and target == nil and routeUnitless ~= true then
        return SharedGroupHealthRoute(
          barFn, textFn, predictionFn, visualsFn,
          predictionGated == true, textDirtyGated == true)
      end
      return SharedDirectRoute(RouteCache.directHealth, BuildHealthRoute,
        barFn, textFn, predictionFn, visualsFn, routeUnitless, target,
        predictionGated == true, textDirtyGated == true)
    end
    if event == "UNIT_CONNECTION" and count > 2 then return BuildMixedConnectionRoute(list, target) end
  end
  UF.RegisterRoute("health", Compile, 20, HEALTH_EVENTS)
end
