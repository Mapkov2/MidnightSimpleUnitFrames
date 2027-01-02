-- UF bars common element helpers: shared statusbar setup, textures, and geometry utilities.
-- Keep live unit-event code allocation-light; cold spec/application work belongs in callers.
local _, MSUF = ...
local PreparePixelLayoutLeaf = MSUF.Util.PreparePixelLayoutLeaf
local ExportPublic = MSUF.ExportPublic

local UF = MSUF.UF
-- Published as MSUF.UFBarTextCommon at the end of this file. Data only other
-- elements read (text event sets, health text mode maps) and client
-- references this file never calls itself go straight into it instead of
-- through a main-chunk local of their own.
local Common = {}
local CreateFrame = CreateFrame
local UnitClass = UnitClass
local UnitExists = UnitExists
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local UnitPowerType = UnitPowerType
local UnitHealthPercent = UnitHealthPercent
local UnitName = UnitName
local UnitIsPlayer = UnitIsPlayer
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitIsConnected = UnitIsConnected
local UnitCanAttack = UnitCanAttack
local UnitIsTapDenied = UnitIsTapDenied
local UnitPlayerControlled = UnitPlayerControlled
local UnitCanAssist = UnitCanAssist
local UnitReaction = UnitReaction
local UnitSelectionType = UnitSelectionType
local UnitSelectionColor = UnitSelectionColor
local UnitClassification = UnitClassification or GetUnitClassification
local UnitIsBossMob = UnitIsBossMob
local UnitIsLieutenant = UnitIsLieutenant
local UnitEffectiveLevel = UnitEffectiveLevel
local UnitHasPowerType = UnitHasPowerType
local IsInInstance = IsInInstance
local GetMaxLevelForExpansionLevel = GetMaxLevelForExpansionLevel
local GetMaximumExpansionLevel = GetMaximumExpansionLevel
local PowerBarColor = PowerBarColor
local RAID_CLASS_COLORS = RAID_CLASS_COLORS
local type = type
local tonumber = tonumber
local floor = math.floor
local Clamp01 = UF.Clamp01
local FreshUnitState = UF.FreshUnitState
local ReadUnitExistsCached = UF.ReadUnitExistsCached
local ReadUnitIsPlayerCached = UF.ReadUnitIsPlayerCached
local ReadUnitClassCached = UF.ReadUnitClassCached
local ReadConnectedCached = UF.ReadConnectedCached
local ReadDeadCached = UF.ReadDeadCached
local GetTime = GetTime
local Enum = Enum
local StatusBarInterpolation = Enum and Enum.StatusBarInterpolation
local SMOOTH_INTERP = StatusBarInterpolation and StatusBarInterpolation.ExponentialEaseOut or nil
local C_CurveUtil = C_CurveUtil
local CreateColor = CreateColor
local C_ClassColor_GetClassColor = C_ClassColor and C_ClassColor.GetClassColor
local Secrets = MSUF.Secrets or {}
local issecretvalue = issecretvalue
-- Per-event color paths read these providers (loaded before the elements) through upvalues.
local GetClassBarColorFast = MSUF.Require("MSUF_UFCore_GetClassBarColorFast", "UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua")
local GetNPCReactionColorFast = MSUF.Require("MSUF_UFCore_GetNPCReactionColorFast", "UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua")
local GetResolvedPowerColor = MSUF.Require("MSUF_GetResolvedPowerColor", "UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua")
local RefreshHealthBarBackgroundColor = MSUF.Require("MSUF_RefreshHealthBarBackgroundColor", "UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua")
local SafeNumber = Secrets.SafeNumber or tonumber
local POWER_TYPE_MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0
local SECRET_NATIVE_CLASS_COLOR = 2

-- Power bars, text, percentages and colours share this displayed identity.
local function ResolveDisplayedPowerIdentity(unit, powerType, powerToken)
  if unit ~= "player" then return powerType, powerToken, false end
  local displayMana = MSUF.ClassPowerOwnership.displayMana
  if displayMana == true then
    return POWER_TYPE_MANA, "MANA", true
  end
  return powerType, powerToken, false
end

local npcTypeReferenceLevel
local npcTypeReferenceInstanceType
local npcTypeLieutenantLevel

local IsUnitToken = UF.IsUnitToken

local ARENA_OPPONENT_UNITS = {
  arena1 = true,
  arena2 = true,
  arena3 = true,
  arena4 = true,
  arena5 = true,
}

local function IsArenaOpponentUnit(unit)
  return ARENA_OPPONENT_UNITS[unit] == true
end

-- Shared bar/text primitives for unitframe elements.
-- Health, power, text, color, and smoothing helpers live here so element files can share the
-- same secret-value handling and cached mutation rules instead of diverging per unit type.
local WHITE = "Interface\\Buttons\\WHITE8x8"
Common.ABSORB_HEALTH_MODE_BASE = {
  CURRENTABSORB = "CURRENT",
  FULLVALUEABSORB = "FULLVALUE",
  MAXABSORB = "MAX",
  DEFICITABSORB = "DEFICIT",
  CURMAXABSORB = "CURMAX",
  PERCENTABSORB = "PERCENT",
  CURPERCENTABSORB = "CURPERCENT",
  CURMAXPERCENTABSORB = "CURMAXPERCENT",
  MAXPERCENTABSORB = "MAXPERCENT",
  PERCENTCURABSORB = "PERCENTCUR",
  PERCENTMAXABSORB = "PERCENTMAX",
  PERCENTCURMAXABSORB = "PERCENTCURMAX",
  MAXCURABSORB = "MAXCUR",
  PERCENTMAXCURABSORB = "PERCENTMAXCUR",
}
Common.REVERSE_HEALTH_MODE = {
  CURPERCENT = "PERCENTCUR",
  PERCENTCUR = "CURPERCENT",
  CURMAX = "MAXCUR",
  MAXCUR = "CURMAX",
  CURMAXPERCENT = "PERCENTMAXCUR",
  PERCENTMAXCUR = "CURMAXPERCENT",
  MAXPERCENT = "PERCENTMAX",
  PERCENTMAX = "MAXPERCENT",
  PERCENTCURMAX = "CURMAXPERCENT",
  CURPERCENTABSORB = "PERCENTCURABSORB",
  PERCENTCURABSORB = "CURPERCENTABSORB",
  CURMAXABSORB = "MAXCURABSORB",
  MAXCURABSORB = "CURMAXABSORB",
  CURMAXPERCENTABSORB = "PERCENTMAXCURABSORB",
  PERCENTMAXCURABSORB = "CURMAXPERCENTABSORB",
  MAXPERCENTABSORB = "PERCENTMAXABSORB",
  PERCENTMAXABSORB = "MAXPERCENTABSORB",
  PERCENTCURMAXABSORB = "CURMAXPERCENTABSORB",
}
local EMPTY_EVENTS = {}
Common.POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" }
Common.POWER_EVENTS_FREQUENT = { "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" }
Common.TEXT_EVENT_SETS = {
  -- Event sets are deliberately prebuilt tables. The dispatcher stores references to these
  -- tables and should not allocate new event arrays every time a text mode changes.
  [0] = EMPTY_EVENTS,
  [1] = { "UNIT_NAME_UPDATE" },
  [2] = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_CLASSIFICATION_CHANGED" },
  [3] = { "UNIT_NAME_UPDATE", "UNIT_TARGET" },
  [4] = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_CLASSIFICATION_CHANGED", "UNIT_TARGET" },
}
Common.TEXT_EVENT_SETS_ABSORB = {
  [0] = { "UNIT_ABSORB_AMOUNT_CHANGED" },
  [1] = { "UNIT_NAME_UPDATE", "UNIT_ABSORB_AMOUNT_CHANGED" },
  [2] = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_CLASSIFICATION_CHANGED", "UNIT_ABSORB_AMOUNT_CHANGED" },
  [3] = { "UNIT_NAME_UPDATE", "UNIT_TARGET", "UNIT_ABSORB_AMOUNT_CHANGED" },
  [4] = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_CLASSIFICATION_CHANGED", "UNIT_TARGET", "UNIT_ABSORB_AMOUNT_CHANGED" },
}

local function ClampFrameLayer(layer, fallback)
  layer = floor((tonumber(layer) or fallback or 5) + 0.5)
  if layer < 0 then
    return 0
  elseif layer > 30 then
    return 30
  end
  return layer
end

local function DrawSubLayer(layer, fallback)
  layer = ClampFrameLayer(layer, fallback)
  if layer > 7 then
    return 7
  end
  return layer
end

local GetLayerBaseLevel = UF.Layers.BaseFrameLevel

local function SetStatusTexture(bar, texture)
  if bar and texture and bar.MSUFTexture ~= texture then
    bar:SetStatusBarTexture(texture)
    bar.MSUFTexture = texture
  end
end

-- A texture has one opacity and the colour writes it too: the fill's colour carries the one the Alpha element set.
function Common.SetFillColor(bar, r, g, b)
  bar:SetStatusBarColor(r, g, b, bar._msufFillAlpha or 1)
  local frame = bar._msufFillRangeFrame
  if frame then UF.RepeatHealthFillRange(frame, bar) end
end

local function ApplyStatusColor(bar, r, g, b)
  if bar then
    r, g, b = r or 1, g or 1, b or 1
    if bar._msufStatusR ~= r or bar._msufStatusG ~= g or bar._msufStatusB ~= b then
      Common.SetFillColor(bar, r, g, b)
      bar._msufStatusR, bar._msufStatusG, bar._msufStatusB = r, g, b
    end
  end
end

-- hot path: kept whole (perf rule)
local function SetBarMinMaxKnown(bar, maxValue, maxSecret)
  if maxSecret == nil then
    maxSecret = issecretvalue(maxValue) == true
  end
  if not maxSecret and bar._msufDirectMaxValuePlain == true and bar._msufDirectMaxValue == maxValue then
    return false
  end
  bar:SetMinMaxValues(0, maxValue)
  if maxSecret then
    bar._msufDirectMaxValue = nil
    bar._msufDirectMaxValuePlain = nil
  else
    bar._msufDirectMaxValue = maxValue
    bar._msufDirectMaxValuePlain = true
  end
  bar._msufMaxValue = nil
  bar._msufMaxValuePlain = nil
  return true
end
local SetBarMinMaxPlain = SetBarMinMaxKnown

-- hot path: kept whole (perf rule)
local function SetBarMinMax(bar, maxValue, directValue)
  if directValue then
    -- Direct mode passes Blizzard values straight to StatusBar APIs. When a value is secret,
    -- clear Lua comparison caches and let the C-side widget own the payload.
    -- Kept inline (not delegated to SetBarMinMaxKnown): this runs per UNIT_HEALTH/UNIT_POWER.
    local maxSecret = issecretvalue(maxValue) == true
    if not maxSecret and bar._msufDirectMaxValuePlain == true and bar._msufDirectMaxValue == maxValue then
      return false
    end
    bar:SetMinMaxValues(0, maxValue)
    if maxSecret then
      bar._msufDirectMaxValue = nil
      bar._msufDirectMaxValuePlain = nil
    else
      bar._msufDirectMaxValue = maxValue
      bar._msufDirectMaxValuePlain = true
    end
    bar._msufMaxValue = nil
    bar._msufMaxValuePlain = nil
    return true
  end
  bar._msufDirectMaxValue = nil
  bar._msufDirectMaxValuePlain = nil
  maxValue = SafeNumber(maxValue) or 0
  if bar._msufMaxValuePlain ~= true or bar._msufMaxValue ~= maxValue then
    bar:SetMinMaxValues(0, maxValue)
    bar._msufMaxValue = maxValue
    bar._msufMaxValuePlain = true
    return true
  end
  return false
end

-- hot path: kept whole (perf rule)
local function SetBarValueKnown(bar, value, valueSecret, animate)
  if valueSecret == nil then
    valueSecret = issecretvalue(value) == true
  end
  local interp = animate and bar._msufSmoothInterp or nil
  if not valueSecret and bar._msufDirectValuePlain == true and bar._msufDirectValue == value then
    return false
  end
  if interp then
    bar:SetValue(value, interp)
    bar._msufInterpolating = true
  else
    bar:SetValue(value)
    bar._msufInterpolating = nil
  end
  if valueSecret then
    bar._msufDirectValue = nil
    bar._msufDirectValuePlain = nil
  else
    bar._msufDirectValue = value
    bar._msufDirectValuePlain = true
  end
  bar._msufValue = nil
  bar._msufValuePlain = nil
  return true
end

-- hot path: kept whole (perf rule)
local function SetBarValue(bar, value, directValue, animate)
  if directValue then
    -- Kept inline (not delegated to SetBarValueKnown): this runs per bar value write.
    local valueSecret = issecretvalue(value) == true
    local interp = animate and bar._msufSmoothInterp or nil
    if not valueSecret and bar._msufDirectValuePlain == true and bar._msufDirectValue == value then
      return false
    end
    if interp then
      bar:SetValue(value, interp)
      bar._msufInterpolating = true
    else
      bar:SetValue(value)
      bar._msufInterpolating = nil
    end
    if valueSecret then
      bar._msufDirectValue = nil
      bar._msufDirectValuePlain = nil
    else
      bar._msufDirectValue = value
      bar._msufDirectValuePlain = true
    end
    bar._msufValue = nil
    bar._msufValuePlain = nil
    return true
  end
  bar._msufDirectValue = nil
  bar._msufDirectValuePlain = nil
  value = SafeNumber(value) or 0
  if bar._msufValuePlain ~= true or bar._msufValue ~= value then
    local interp = animate and bar._msufSmoothInterp or nil
    if interp then
      bar:SetValue(value, interp)
      bar._msufInterpolating = true
    else
      bar:SetValue(value)
      bar._msufInterpolating = nil
    end
    bar._msufValue = value
    bar._msufValuePlain = true
    return true
  end
  return false
end

-- hot path: kept whole (perf rule)
local function SetBarValuePlain(bar, value, animate)
  -- Kept inline (not delegated to SetBarValueKnown): this runs per bar value write.
  local valueSecret = issecretvalue(value) == true
  if not valueSecret and bar._msufDirectValuePlain == true and bar._msufDirectValue == value then
    return false
  end
  local interp = animate and bar._msufSmoothInterp or nil
  if interp then
    bar:SetValue(value, interp)
    bar._msufInterpolating = true
  else
    bar:SetValue(value)
    bar._msufInterpolating = nil
  end
  if valueSecret then
    bar._msufDirectValue = nil
    bar._msufDirectValuePlain = nil
  else
    bar._msufDirectValue = value
    bar._msufDirectValuePlain = true
  end
  bar._msufValue = nil
  bar._msufValuePlain = nil
  return true
end

local function SnapBarInterpolation(bar)
  if not (bar and bar._msufInterpolating == true) then
    return false
  end
  if bar.SetToTargetValue then
    bar:SetToTargetValue()
  end
  bar._msufInterpolating = nil
  return true
end

-- WoW 12.2 (SimpleStatusBarAPIDocumentation.lua): SetValue and SetMinMaxValues
-- are AllowedWhenTaintedIfTagged. While addon code runs they take a secret only
-- with the Quantity tag the unit APIs put on theirs. A bar that ever took a
-- secret (BarValue aspect) answers GetValue/GetMinMaxValues with secrets that
-- lack the tag, so a bar is never copied into another part through its getters:
-- a part takes the original values the writers below are handed. These cold
-- helpers read or seed only while the bar answers plain; a secret range or
-- value reaches the part with the next write (Apply clears the element caches).
function Common.PlainBarRange(bar)
  local minValue, maxValue = bar:GetMinMaxValues()
  if not (issecretvalue(minValue) or issecretvalue(maxValue)) then return minValue, maxValue end
end

function Common.CopyBarRange(part, bar)
  local minValue, maxValue = Common.PlainBarRange(bar)
  if minValue ~= nil then part:SetMinMaxValues(minValue, maxValue) end
end

function Common.PlainBarValue(bar)
  local value = bar:GetValue()
  if not issecretvalue(value) then return value end
end

function Common.CopyBarValue(part, bar)
  local value = Common.PlainBarValue(bar)
  if value ~= nil then part:SetValue(value) end
end

Common._OnLossTrailFinished = function(animation)
  local trail = animation and animation.GetParent and animation:GetParent()
  if not trail then return end
  -- Style groups riding on this timeline (rising sparks) end with it.
  local groups = trail._msufFxGroups
  if groups then
    for i = 1, #groups do groups[i]:Stop() end
  end
  trail._msufLossAnimating = nil
  trail:Hide()
  trail:SetAlpha(1)
end

local function CreateLossTrail(parent, texture, initialValue)
  if not parent then return nil end
  local trail = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, parent._msufHealthVisualRoot or parent))
  trail:SetMinMaxValues(0, 100)
  trail:SetValue(initialValue or 0)
  trail:SetStatusBarTexture(texture or WHITE)
  if trail.EnableMouse then trail:EnableMouse(false) end
  trail:Hide()
  if trail.CreateAnimationGroup then
    local animation = trail:CreateAnimationGroup()
    local hold = animation:CreateAnimation("Alpha")
    hold:SetFromAlpha(1)
    hold:SetToAlpha(1)
    hold:SetDuration(0.4)
    hold:SetOrder(1)
    local fade = animation:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.2)
    fade:SetOrder(2)
    animation:SetScript("OnFinished", Common._OnLossTrailFinished)
    trail._msufLossAnimation = animation
  end
  return trail
end

Common.ExpandLossTrailPool = function(root, parent, texture, initialValue, count)
  count = tonumber(count) or 1
  if not root or count <= 1 then return root end
  local pool = root._msufLossTrailPool
  if not pool then
    pool = { root }
    root._msufLossTrailPool = pool
  end
  for i = #pool + 1, count do
    local trail = CreateLossTrail(parent, texture, initialValue)
    if not trail then break end
    trail._msufLossTrailRoot = root
    pool[i] = trail
  end
  return root
end

local function CreateLossTrailPool(parent, texture, initialValue, count)
  count = tonumber(count) or 1
  if count < 1 then count = 1 end
  local root = CreateLossTrail(parent, texture, initialValue)
  if not root or count == 1 then return root end
  return Common.ExpandLossTrailPool(root, parent, texture, initialValue, count)
end

local function StopSingleLossTrailAnimation(trail)
  if not trail then return end
  local animation = trail._msufLossAnimation
  if animation and animation.Stop then animation:Stop() end
  -- Health change styles (MSUF_UF_Elements_LossFx.lua) add native groups.
  local emberHold = trail._msufEmberHold
  if emberHold then
    emberHold:Stop()
    trail._msufEmberFade:Stop()
    trail._msufEmberPhase = nil
  end
  local groups = trail._msufFxGroups
  if groups then
    for i = 1, #groups do groups[i]:Stop() end
  end
  trail._msufLossAnimating = nil
  trail:SetAlpha(1)
  trail:Hide()
end

local function StopLossTrailAnimation(trail)
  if not trail then return end
  local pool = trail._msufLossTrailPool
  if pool then
    for i = 1, #pool do StopSingleLossTrailAnimation(pool[i]) end
    trail._msufLossTrailNext = nil
    return
  end
  StopSingleLossTrailAnimation(trail)
end

local function PlaySingleLossTrailAnimation(trail)
  if not trail then return end
  trail:SetAlpha(1)
  trail:Show()
  trail._msufLossAnimating = true
  local animation = trail._msufLossAnimation
  if animation and animation.Play then animation:Play() end
end

local function SetSingleLossTrailValue(trail, value)
  if not trail then return end
  trail:SetValue(value)
end

local function SetLossTrailValue(trail, value)
  if not trail then return end
  local pool = trail._msufLossTrailPool
  if pool then
    for i = 1, #pool do SetSingleLossTrailValue(pool[i], value) end
    return
  end
  SetSingleLossTrailValue(trail, value)
end

-- Anchor a mask over the part of the bar past a fill texture's growing edge.
-- The edge is native StatusBar geometry, so no opaque value is read in Lua.
local function AnchorMaskPastFill(mask, bar, fill)
  mask:ClearAllPoints()
  local orientation = bar._msufPowerOrientation or bar._msufOrientation or "HORIZONTAL"
  local reverse = bar._msufReverseFill == true
  if orientation == "VERTICAL" then
    if reverse then
      mask:SetPoint("TOPRIGHT", fill, "BOTTOMRIGHT", 0, 0)
      mask:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    else
      mask:SetPoint("BOTTOMLEFT", fill, "TOPLEFT", 0, 0)
      mask:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    end
  elseif reverse then
    mask:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    mask:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", 0, 0)
  else
    mask:SetPoint("TOPLEFT", fill, "TOPRIGHT", 0, 0)
    mask:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0)
  end
end

-- Clip the old-value StatusBar at the live fill edge. The mask follows the
-- native StatusBar texture geometry, so the visible region is exactly the
-- old/new delta without reading or doing arithmetic on opaque combat values.
local function AnchorSingleLossTrailMask(bar, trail)
  if not (bar and trail and bar.GetStatusBarTexture and trail.GetStatusBarTexture) then return end
  local liveFill = bar:GetStatusBarTexture()
  local trailFill = trail:GetStatusBarTexture()
  if not (liveFill and trailFill and trailFill.AddMaskTexture) then return end
  if trailFill.SetBlendMode then trailFill:SetBlendMode(trail._msufLossBlendMode or "ADD") end

  local mask = trail._msufLossClipMask
  if not mask and trail.CreateMaskTexture then
    mask = trail:CreateMaskTexture()
    -- Clamp to black: a WHITE mask clamped to white hides nothing outside its
    -- rect, and the copy would show from the bar start to the old value.
    mask:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    trail._msufLossClipMask = mask
  end
  if not mask then return end

  local maskedFill = trail._msufLossMaskedFill
  if maskedFill ~= trailFill then
    if maskedFill and maskedFill.RemoveMaskTexture then maskedFill:RemoveMaskTexture(mask) end
    trailFill:AddMaskTexture(mask)
    trail._msufLossMaskedFill = trailFill
  end
  AnchorMaskPastFill(mask, bar, liveFill)
end

local function AnchorLossTrailMask(bar, trail)
  if not trail then return end
  local pool = trail._msufLossTrailPool
  if pool then
    for i = 1, #pool do AnchorSingleLossTrailMask(bar, pool[i]) end
    return
  end
  AnchorSingleLossTrailMask(bar, trail)
end

local function AcquireLossTrailSnapshot(root)
  local pool = root and root._msufLossTrailPool
  if not pool then return root end
  local count = #pool
  local start = root._msufLossTrailNext or 1
  local selected
  for offset = 0, count - 1 do
    local index = ((start + offset - 1) % count) + 1
    local candidate = pool[index]
    if candidate._msufLossAnimating ~= true then
      selected = candidate
      root._msufLossTrailNext = (index % count) + 1
      break
    end
  end
  if selected then return selected end
  selected = pool[start]
  root._msufLossTrailNext = (start % count) + 1
  StopSingleLossTrailAnimation(selected)
  return selected
end

-- This mirrors the loss-bar portion of Blizzard's BuilderSpender feedback:
-- keep the old/new delta for 0.4s, then fade it by 0.6s while the real bar
-- snaps immediately. Native StatusBar geometry and the mask above avoid
-- inspecting, comparing, or subtracting opaque Midnight values in Lua.
-- The old value is the one the bar was last handed (kept for forwarding only,
-- never compared): on 12.2 bar:GetValue() answers an untagged secret that
-- SetValue refuses while tainted.
local function ChunkedSetValue(bar, value, interpolation)
  local nativeSetValue = bar._msufNativeSetValue
  local trail = bar._msufLossTrail
  local shown = bar._msufShownValue
  bar._msufShownValue = value
  if bar._msufShownUnknown then
    -- The first write after a rebind on a bar that held a secret has no old
    -- value to trail from: it snaps (a plain flag, a secret is never compared).
    bar._msufShownUnknown = nil
    interpolation = nil
  end
  if interpolation == SMOOTH_INTERP and trail then
    local snapshot = AcquireLossTrailSnapshot(trail)
    local startTrail = trail._msufLossTrailPool ~= nil or snapshot._msufLossAnimating ~= true
    if startTrail then SetSingleLossTrailValue(snapshot, shown) end
    nativeSetValue(bar, value)
    -- A Player power pool gives every dense Energy tick its own native
    -- snapshot. Gain snapshots stay clipped away while a subsequent spend
    -- remains visible for its complete hold/fade window.
    if startTrail then PlaySingleLossTrailAnimation(snapshot) end
    return
  end
  nativeSetValue(bar, value, interpolation)
  if trail then
    StopLossTrailAnimation(trail)
    SetLossTrailValue(trail, value)
  end
end

local function ChunkedSetMinMaxValues(bar, minValue, maxValue)
  bar._msufNativeSetMinMaxValues(bar, minValue, maxValue)
  local trail = bar._msufLossTrail
  if trail then
    trail:SetMinMaxValues(minValue, maxValue)
  end
end

-- The Player power trail is a snapshot pool (Power.Create): every snapshot
-- draws against the bar's range, not only the root. A single trail keeps the
-- writer above, so health ticks pay nothing for the pool.
local function ChunkedSetPooledMinMaxValues(bar, minValue, maxValue)
  bar._msufNativeSetMinMaxValues(bar, minValue, maxValue)
  local pool = bar._msufLossTrail._msufLossTrailPool
  for i = 1, #pool do pool[i]:SetMinMaxValues(minValue, maxValue) end
end

local function RestoreNativeBarMethods(bar)
  if bar._msufNativeSetValue then
    bar.SetValue = bar._msufNativeSetValue
    bar._msufNativeSetValue = nil
  end
  if bar._msufNativeSetMinMaxValues then
    bar.SetMinMaxValues = bar._msufNativeSetMinMaxValues
    bar._msufNativeSetMinMaxValues = nil
  end
end

-- fx (optional, health only): the frame's reusable health change style table
-- (loss, gain and edge style). MSUF_UF_Elements_LossFx.lua publishes its writer;
-- plain instant, smooth and chunked keep the writers below. Any style change
-- releases every part and rebinds from scratch.
local function SetBarSmoothing(bar, enabled, chunked, lossTrail, fx)
  if not bar then
    return
  end
  local fxSetValue, fxActive = Common.LossFxSetValue, Common.LossFxActive
  local effects = fx and fxSetValue and fxActive and SMOOTH_INTERP ~= nil and fxActive(fx) and fx or nil
  local useChunked = chunked == true and lossTrail ~= nil and SMOOTH_INTERP ~= nil
  local interp = (enabled == true or useChunked or effects ~= nil) and SMOOTH_INTERP or nil
  local fxLoss, fxGain, fxEdge = effects and effects.loss, effects and effects.gain, effects and effects.edge
  if useChunked then AnchorLossTrailMask(bar, lossTrail) end
  if bar._msufSmoothInterp ~= interp
    or bar._msufChunkedLoss ~= useChunked
    or bar._msufLossFx ~= effects
    or bar._msufFxLoss ~= fxLoss or bar._msufFxGain ~= fxGain or bar._msufFxEdge ~= fxEdge
    or (useChunked and bar._msufLossTrail ~= lossTrail) then
    SnapBarInterpolation(bar)
    local oldTrail = bar._msufLossTrail
    StopLossTrailAnimation(oldTrail)
    if bar._msufLossFx then Common.LossFxRelease(bar) end
    RestoreNativeBarMethods(bar)
    if oldTrail and oldTrail ~= lossTrail then oldTrail:Hide() end
    bar._msufLossTrail = useChunked and lossTrail or nil
    bar._msufChunkedLoss = useChunked
    bar._msufSmoothInterp = interp
    bar._msufLossFx = effects
    bar._msufFxLoss, bar._msufFxGain, bar._msufFxEdge = fxLoss, fxGain, fxEdge
    -- Seed the copies from a plain bar; one that holds a secret reaches them
    -- through the writers below with its next write (see Common.CopyBarRange).
    -- Its shown value stays nil and _msufShownUnknown is set until then: that write
    -- is a snap, no gain, no trail. shown is plain here, so the flag compares it freely.
    local shown = (useChunked or effects) and Common.PlainBarValue(bar) or nil
    if useChunked then
      local pool = lossTrail._msufLossTrailPool
      for i = 1, pool and #pool or 1 do
        Common.CopyBarRange(pool and pool[i] or lossTrail, bar)
      end
      if shown ~= nil then SetLossTrailValue(lossTrail, shown) end
    end
    if useChunked or effects then
      local pool = useChunked and lossTrail._msufLossTrailPool
      bar._msufShownValue = shown
      bar._msufShownUnknown = shown == nil or nil
      bar._msufNativeSetValue = bar.SetValue
      bar._msufNativeSetMinMaxValues = bar.SetMinMaxValues
      bar.SetValue = effects and fxSetValue or ChunkedSetValue
      bar.SetMinMaxValues = effects and Common.LossFxSetMinMaxValues
        or (pool and ChunkedSetPooledMinMaxValues or ChunkedSetMinMaxValues)
    end
  end
  -- Whether the live fill really glides: Smooth fill, or a style that glides.
  -- Chunked snaps the fill, so a missing-health background and the effects
  -- follow this rather than the animate signal above.
  local glide
  if effects then glide = effects.glide == true else glide = enabled == true and not useChunked end
  bar._msufLiveGlide = glide and SMOOTH_INTERP or nil
  bar._msufQuietSetValue = effects and Common.LossFxQuietSetValue or nil
  if effects then Common.LossFxBind(bar, useChunked and lossTrail or nil, effects) end
  if lossTrail and not useChunked then StopLossTrailAnimation(lossTrail) end
end

local function ApplyTextureColor(region, texture, r, g, b, a, forceColor, forceTexture)
  if not region then
    return
  end
  r, g, b, a = r or 0, g or 0, b or 0, a or 1
  if texture then
    -- Dynamic dead/offline tint can overwrite live color without rebinding its art.
    if forceTexture == true or region._msufBgTexture ~= texture or region._msufBgColorTexture == true then
      MSUF.Bars.BindBackgroundTexture(region, texture)
      forceColor = true
    end
    if forceColor == true or region._msufBgR ~= r or region._msufBgG ~= g or region._msufBgB ~= b or region._msufBgA ~= a then
      region:SetVertexColor(r, g, b, a)
      region._msufBgR, region._msufBgG, region._msufBgB, region._msufBgA = r, g, b, a
    end
  elseif forceColor == true or region._msufBgColorTexture ~= true or region._msufBgR ~= r or region._msufBgG ~= g
      or region._msufBgB ~= b or region._msufBgA ~= a then
    region:SetColorTexture(r, g, b, a)
    region._msufBgColorTexture = true
    region._msufBgTexture = nil
    region._msufBgR, region._msufBgG, region._msufBgB, region._msufBgA = r, g, b, a
  end
end

local function SetShownCached(obj, show)
  if obj and obj._msufShown ~= show then
    obj:SetShown(show)
    obj._msufShown = show
  end
end

local GRADIENT_DIRS = { "left", "right", "up", "down" }

local function GradientActive(spec)
  if not (spec and spec.enabled == true) then
    return false
  end
  if (tonumber(spec.strength) or 0) <= 0 then
    return false
  end
  return spec.left == true or spec.right == true or spec.up == true or spec.down == true
end

local function HideBarGradient(grads)
  if type(grads) ~= "table" then
    return
  end
  for i = 1, #GRADIENT_DIRS do
    SetShownCached(grads[GRADIENT_DIRS[i]], false)
  end
end

local function GradientTarget(bar)
  if bar and bar.GetStatusBarTexture then
    local fill = bar:GetStatusBarTexture()
    if fill then
      return fill
    end
  end
  return bar
end

local function AnchorGradientTexture(tex, target)
  if not (tex and target) or tex._msufGradientTarget == target then
    return
  end
  tex:ClearAllPoints()
  tex:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
  tex:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
  tex._msufGradientTarget = target
end

local function ConfigureGradientTexture(tex, direction, alpha, r, g, b)
  if not tex then
    return
  end
  alpha = Clamp01(alpha, 0.45)
  r, g, b = Clamp01(r, 0), Clamp01(g, 0), Clamp01(b, 0)
  local orientation = (direction == "up" or direction == "down") and "VERTICAL" or "HORIZONTAL"
  local minA, maxA
  if direction == "left" or direction == "down" then
    minA, maxA = alpha, 0
  else
    minA, maxA = 0, alpha
  end
  if tex._msufGradientDirection == direction
    and tex._msufGradientAlpha == alpha
    and tex._msufGradientR == r
    and tex._msufGradientG == g
    and tex._msufGradientB == b
    and tex._msufGradientReady == true then
    return
  end
  tex:SetTexture(WHITE)
  if tex.SetBlendMode then
    tex:SetBlendMode("BLEND")
  end
  if tex.SetGradient and CreateColor then
    tex:SetGradient(orientation, CreateColor(r, g, b, minA), CreateColor(r, g, b, maxA))
    tex._msufGradientReady = true
    tex._msufGradientDirection = direction
    tex._msufGradientAlpha = alpha
    tex._msufGradientR, tex._msufGradientG, tex._msufGradientB = r, g, b
    return
  end
  if tex.SetGradientAlpha then
    tex:SetGradientAlpha(orientation, r, g, b, minA, r, g, b, maxA)
    tex._msufGradientReady = true
    tex._msufGradientDirection = direction
    tex._msufGradientAlpha = alpha
    tex._msufGradientR, tex._msufGradientG, tex._msufGradientB = r, g, b
    return
  end
  tex:SetColorTexture(r, g, b, alpha)
  tex._msufGradientReady = true
  tex._msufGradientDirection = direction
  tex._msufGradientAlpha = alpha
  tex._msufGradientR, tex._msufGradientG, tex._msufGradientB = r, g, b
end

local function EnsureGradientTexture(textureOwner, grads, direction)
  local tex = grads and grads[direction]
  if tex then
    return tex
  end
  if not (textureOwner and textureOwner.CreateTexture) then
    return nil
  end
  tex = PreparePixelLayoutLeaf(textureOwner:CreateTexture(nil, "OVERLAY", nil, 0))
  tex:SetTexture(WHITE)
  tex:SetBlendMode("BLEND")
  grads[direction] = tex
  return tex
end

--- Applies the exact runtime gradient composition to an arbitrary fill Texture.
--- StatusBars use ApplyBarGradient below; preview-only texture bars use this
--- lower-level form so both surfaces share direction/color/caching semantics.
local function ApplyBarGradientToTarget(frame, textureOwner, target, spec, storeKey)
  if not (frame and textureOwner and storeKey) then
    return nil
  end
  local grads = frame[storeKey]
  if not grads then
    grads = {}
    frame[storeKey] = grads
  end
  if not GradientActive(spec) then
    HideBarGradient(grads)
    return grads
  end
  if not target then
    HideBarGradient(grads)
    return grads
  end
  local alpha = Clamp01(spec.strength, 0.45)
  local r, g, b = Clamp01(spec.r, 0), Clamp01(spec.g, 0), Clamp01(spec.b, 0)
  local created
  for i = 1, #GRADIENT_DIRS do
    local direction = GRADIENT_DIRS[i]
    local tex = grads[direction]
    if spec[direction] == true then
      created = created or not tex
      tex = EnsureGradientTexture(textureOwner, grads, direction)
      AnchorGradientTexture(tex, target)
      ConfigureGradientTexture(tex, direction, alpha, r, g, b)
      SetShownCached(tex, true)
    else
      SetShownCached(tex, false)
    end
  end
  return grads, created
end

local function ApplyBarGradient(frame, bar, spec, storeKey)
  if not (frame and bar) then
    return nil
  end
  local grads, created = ApplyBarGradientToTarget(frame, bar, GradientTarget(bar), spec, storeKey)
  if frame._msufIsGroupFrame == true then
    bar._msufGFGrads = grads
  elseif created and (UF.spawned or not UF.Surface.batch) then
    -- A new texture needs the frame's shape, as new gloss does. Group applies and the login's batch end in a shape pass anyway.
    UF.Surface.OnVisualChanged(frame, "barGloss")
  end
  return grads
end

-- Health/Power own gradient creation and retargeting. Alpha must run after
-- both so a newly-created overlay immediately inherits the configured fill
-- opacity instead of remaining at its default alpha until the next full apply.
local BAR_GRADIENT_ELEMENTS = { "Health", "Power", "Alpha" }

local function NormalizeGradientScope(scope)
  scope = tostring(scope or ""):lower()
  if scope == "" or scope == "*" or scope == "shared" or scope == "global" or scope == "all" then return nil end
  if scope == "tot" or scope == "targetoftarget" then return "targettarget" end
  if scope == "focus_target" or scope == "focustargettarget" then return "focustarget" end
  return scope
end

local function GradientGroupKinds(scope)
  scope = NormalizeGradientScope(scope)
  if scope == "gf_party" or scope == "party" then return "party" end
  if scope == "gf_raid" or scope == "raid" then return "raid", "mythicraid" end
  if scope == "gf_mythicraid" or scope == "mythicraid" then return "mythicraid" end
  return nil
end

local function UpdateAllBarGradients(unit, skipUnitFrames)
  local refreshed, success = false, true
  local kindA, kindB = GradientGroupKinds(unit)
  local unitScope = NormalizeGradientScope(unit)
  if skipUnitFrames ~= true and UF then
    if not kindA then
      local result = UF.RefreshElements(unitScope, BAR_GRADIENT_ELEMENTS, "MSUF2_GRADIENT")
      if result == false then success = false else refreshed = result or refreshed end
    end
  end
  local GF = MSUF and MSUF.GF
  if GF then
    if kindA then
      local result, applied = GF.RefreshVisuals(kindA, GF.DIRTY_VISUAL)
      refreshed, success = result or refreshed, success and applied ~= false
      if kindB then
        result, applied = GF.RefreshVisuals(kindB, GF.DIRTY_VISUAL)
        refreshed, success = result or refreshed, success and applied ~= false
      end
    elseif not unitScope then
      local result, applied = GF.RefreshVisuals(nil, GF.DIRTY_VISUAL)
      refreshed, success = result or refreshed, success and applied ~= false
    end
  end
  -- RoundedFrames exports its apply hook only while the module is active.
  if not unitScope then UF.Surface.OnVisualChanged(nil, "MSUF_RoundedUF_OnApplyAll") end
  if not success then return false end
  return refreshed
end

ExportPublic("MSUF_UpdateAllBarGradients", MSUF.Optional("MSUF_UpdateAllBarGradients") or UpdateAllBarGradients)
MSUF.MSUF_UpdateAllBarGradients = MSUF.MSUF_UpdateAllBarGradients or UpdateAllBarGradients

local function SetFrameLevelCached(frame, level)
  if frame and frame.SetFrameLevel and frame._msufFrameLevel ~= level then
    frame:SetFrameLevel(level)
    frame._msufFrameLevel = level
  end
end

-- Runtime/MSUF_BarBackgroundRuntime.lua resolves the cooldown frame a layout
-- addon may stand in for and loads before this file. The ClassPower controller
-- loads after it, so its width helper is resolved on first use.
local GetEffectiveCooldownFrame = MSUF.Require("MSUF_GetEffectiveCooldownFrame", "UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua")
local CDMScaledWidth

local function ExternalFrameWidth(frameName, relativeTo)
  if not frameName then
    return nil
  end
  -- The Blizzard frame is the fallback the resolver returns nil for.
  local frame = GetEffectiveCooldownFrame(frameName)
    or _G[frameName]
  local scaledWidth = CDMScaledWidth
  if not scaledWidth then
    scaledWidth = MSUF.Require("MSUF_CDM_GetScaledWidth", "UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua")
    CDMScaledWidth = scaledWidth
  end
  local width = scaledWidth(frame, relativeTo)
  if issecretvalue(width) == true then return nil end
  width = tonumber(width)
  if width and width >= 20 then
    return width
  end
  return nil
end

local function ClassColorForToken(class, classIsKnownPlain)
  if classIsKnownPlain ~= true and issecretvalue(class) == true then
    class = nil
  end
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if not c then
    return nil
  end
  local r, g, b = GetClassBarColorFast(class)
  if type(r) == "number" and type(g) == "number" and type(b) == "number" then
    return r, g, b
  end
  return c.r, c.g, c.b
end

local function ClassColor(unit)
  if IsUnitToken(unit) then
    local _, class = UnitClass(unit)
    local r, g, b = ClassColorForToken(class)
    if r ~= nil then
      return r, g, b
    end
  end
  return 0.12, 0.62, 0.95 -- per-event path: literal stays inline (LOADK); mirrors UF.Shared.FallbackClassColor()
end

local function DispatchClassColor(frame, unit, allowSecretPassThrough, requireClass)
  local _, class = ReadUnitClassCached(frame, unit)
  local classIsKnownPlain
  if allowSecretPassThrough == true then
    if issecretvalue(class) == true then
      return class, nil, nil, SECRET_NATIVE_CLASS_COLOR
    end
    classIsKnownPlain = true
  end
  local r, g, b = ClassColorForToken(class, classIsKnownPlain)
  if r ~= nil then return r, g, b end
  if requireClass then return nil end
  return 0.12, 0.62, 0.95 -- per-event path: literal stays inline (LOADK); mirrors UF.Shared.FallbackClassColor()
end

local function FriendlyNPCClassToken(state, frame, unit)
  if not state then
    return nil
  end
  if state.npcClassRead ~= true then
    state.npcClassRead = true
    local reaction = IsUnitToken(unit) and UnitReaction and SafeNumber(UnitReaction(unit, "player")) or nil
    if reaction and reaction >= 5 then
      state.npcClassEligible = true
      local _, class = ReadUnitClassCached(frame, unit)
      state.npcClassSecret = issecretvalue(class) == true
      state.npcClass = class
    else
      state.npcClassEligible = nil
      state.npcClassSecret = nil
    end
  end
  return state.npcClass, state.npcClassSecret == true
end

local function PlainTrue(value)
  return issecretvalue(value) ~= true and (value == true or value == 1)
end

-- UnitNPCKind validates the unchanged token before calling these private type helpers.
local function UnitIsNeutralForNPCType(unit)
  if UnitSelectionType then
    local selection = SafeNumber(UnitSelectionType(unit))
    if selection ~= nil then
      return selection == 2
    end
  end
  if UnitReaction then
    return SafeNumber(UnitReaction(unit, "player")) == 4
  end
  return false
end

local function UnitHasMana(unit)
  if UnitHasPowerType then
    return PlainTrue(UnitHasPowerType(unit, POWER_TYPE_MANA))
  end
  if UnitPowerType then
    local powerType = UnitPowerType(unit)
    return issecretvalue(powerType) ~= true and powerType == POWER_TYPE_MANA
  end
  return false
end

local function NPCTypeReferenceLevel()
  local instanceType
  if IsInInstance then
    local inInstance
    inInstance, instanceType = IsInInstance()
    if not PlainTrue(inInstance) or issecretvalue(instanceType) == true then
      instanceType = nil
    end
  end

  local referenceLevel
  if instanceType == "party" and GetMaxLevelForExpansionLevel and GetMaximumExpansionLevel then
    referenceLevel = SafeNumber(GetMaxLevelForExpansionLevel(GetMaximumExpansionLevel()))
  end
  if not referenceLevel and UnitEffectiveLevel then
    referenceLevel = SafeNumber(UnitEffectiveLevel("player"))
  end
  if referenceLevel ~= npcTypeReferenceLevel or instanceType ~= npcTypeReferenceInstanceType then
    npcTypeReferenceLevel = referenceLevel
    npcTypeReferenceInstanceType = instanceType
    npcTypeLieutenantLevel = nil
  end
  return referenceLevel
end

local function NPCEliteKind(unit)
  if UnitIsBossMob and PlainTrue(UnitIsBossMob(unit)) then
    return "npcBoss"
  end
  local level = UnitEffectiveLevel and SafeNumber(UnitEffectiveLevel(unit)) or nil
  -- Forever may hide the effective level of a higher-level elite with a readable real level.
  if level == -1 and MSUF.Client.IsForever and UnitLevel then
    local actual = SafeNumber(UnitLevel(unit))
    if actual and actual > 0 then level = actual end
  end
  if level == -1 then
    return "npcBoss"
  end

  local referenceLevel = NPCTypeReferenceLevel()
  if UnitIsLieutenant and PlainTrue(UnitIsLieutenant(unit)) then
    npcTypeLieutenantLevel = level
    return "npcMiniboss"
  end
  if level and referenceLevel then
    if level == referenceLevel + 1 then
      npcTypeLieutenantLevel = level
      return "npcMiniboss"
    elseif level == referenceLevel + 2 or (npcTypeLieutenantLevel and level == npcTypeLieutenantLevel + 1) then
      return "npcBoss"
    end
  end
  return UnitHasMana(unit) and "npcCaster" or "npcMelee"
end

local function UnitNPCClassificationKind(unit)
  if not UnitClassification then
    return nil
  end
  local classification = UnitClassification(unit)
  if issecretvalue(classification) == true then
    return nil
  elseif classification == "worldboss" then
    return "npcBoss"
  elseif classification == "elite" then
    return NPCEliteKind(unit)
  elseif classification == "normal" or classification == "trivial" or classification == "minus" then
    return "npcRegular"
  end
  return nil
end

local function BossDisposition(unitState, unit)
  if unitState and unitState._bossDispositionReady == true then
    return unitState._bossDisposition
  end

  local disposition = "unknown"
  if UnitCanAttack then
    local attackable = UnitCanAttack("player", unit)
    if issecretvalue(attackable) ~= true and (attackable == true or attackable == 1) then
      disposition = "hostile"
    end
  end
  if disposition == "unknown" and UnitCanAssist then
    local assistable = UnitCanAssist("player", unit)
    if issecretvalue(assistable) ~= true and (assistable == true or assistable == 1) then
      disposition = "friendly"
    end
  end

  if unitState then
    unitState._bossDisposition = disposition
    unitState._bossDispositionReady = true
  end
  return disposition
end

--- A mob another player tagged first (Blizzard's TargetFrame CheckFaction
--- rule: tap denied and not player controlled). One read per dispatch, cached
--- on the unit state next to the NPC kind; a tag change arrives as
--- UNIT_FACTION, which already rebuilds that state.
local function UnitTapDenied(frame, unit, unitState)
  if unitState == nil and FreshUnitState then
    unitState = FreshUnitState(frame, unit)
  end
  if unitState and unitState._tapDeniedReady == true then
    return unitState._tapDenied
  end
  local denied = false
  if UnitIsTapDenied and IsUnitToken(unit) then
    local value = UnitIsTapDenied(unit)
    if issecretvalue(value) ~= true and (value == true or value == 1) then
      local controlled = UnitPlayerControlled and UnitPlayerControlled(unit)
      denied = issecretvalue(controlled) ~= true and controlled ~= true and controlled ~= 1
    end
  end
  if unitState then
    unitState._tapDeniedReady = true
    unitState._tapDenied = denied
  end
  return denied
end

Common._emptySpec = {}

local function UnitNPCKind(frame, unit, spec, forText, keyOverride, unitState)
  if not IsUnitToken(unit) then
    return nil
  end
  local health = spec and spec.health or Common._emptySpec
  local text = spec and spec.text or Common._emptySpec
  local typeColorEnabled, colorMode
  if forText then
    typeColorEnabled = text.npcTypeColorText
    colorMode = text.npcColorMode or health.npcColorMode
  else
    typeColorEnabled = health.npcTypeColorBar
    colorMode = health.npcColorMode
  end
  local key = keyOverride or spec and spec.key or frame.configKey
  local useType = false
  if colorMode == "type" and typeColorEnabled ~= false then
    local allowed = true
    if key == "target" then
      if forText then allowed = text.npcTypeTarget ~= false else allowed = health.npcTypeTarget ~= false end
    elseif key == "focus" then
      if forText then allowed = text.npcTypeFocus ~= false else allowed = health.npcTypeFocus ~= false end
    elseif key == "boss" then
      if forText then allowed = text.npcTypeBoss ~= false else allowed = health.npcTypeBoss ~= false end
    elseif key == "targettarget" or key == "focustarget" or key == "pettarget" then
      if forText then allowed = text.npcTypeToT ~= false else allowed = health.npcTypeToT ~= false end
    end
    useType = allowed
  end

  unitState = unitState or (FreshUnitState and FreshUnitState(frame, unit))
  local readyKey = useType and "_npcKindTypeReady" or "_npcKindReactionReady"
  local valueKey = useType and "_npcKindType" or "_npcKindReaction"
  if unitState and unitState[readyKey] == true then
    return unitState[valueKey]
  end

  local kind
  local tapFlags = forText and text or health
  if tapFlags.tapDeniedGray == true and UnitTapDenied(frame, unit, unitState) then
    kind = "tapped"
  end
  local bossDisposition = key == "boss" and BossDisposition(unitState, unit) or nil
  if not kind and useType and bossDisposition ~= "friendly" and not UnitIsNeutralForNPCType(unit) then
    kind = UnitNPCClassificationKind(unit)
  end
  if not kind then
    if unitState and unitState.deadKnown == true then
      if unitState.dead == true then
        kind = "dead"
      end
    else
      local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)
      if issecretvalue(dead) ~= true and dead then
        kind = "dead"
      end
    end
    if not kind then
      if bossDisposition == "friendly" then
        kind = "friendly"
      elseif bossDisposition == "hostile" then
        kind = "enemy"
      elseif UnitReaction then
        local reaction = SafeNumber(UnitReaction(unit, "player"))
        if reaction and reaction >= 5 then
          kind = "friendly"
        elseif reaction and reaction == 4 then
          kind = "neutral"
        end
      end
    end
  end
  kind = kind or "enemy"
  if unitState then
    unitState[readyKey] = true
    unitState[valueKey] = kind
  end
  return kind
end

local function ReadKnownUnitBool(api, unit, defaultValue)
  if not api then
    return defaultValue, false
  end
  local value = api(unit)
  if issecretvalue(value) == true or value == nil then
    return defaultValue, false
  end
  return value == true or value == 1, true
end

local function RefreshDeath(state, frame, unit, spec)
  state.dead, state.deadKnown = ReadKnownUnitBool(IsUnitToken(unit) and UnitIsDeadOrGhost, unit, false)
  if not state.dead and state.deadKnown and state.npcKind == "dead" then
    -- A health or flags update can revive an NPC without a fresh identity dispatch.
    state._npcKindTypeReady, state._npcKindReactionReady = nil, nil
    state._tapDeniedReady, state._bossDispositionReady = nil, nil
    state.npcKind = UnitNPCKind(frame, unit, spec, false, nil, state)
  end
end

local function HealthModeNeedsIdentity(spec)
  local health = spec and spec.health
  local mode = health and health.mode
  return mode ~= "dark" and mode ~= "unified" and (mode ~= "gradient" or health.gradientPreset == "classred")
end

local IDENTITY_STABLE_HEALTH_EVENTS = {
  UNIT_HEALTH = true,
  UNIT_MAXHEALTH = true,
  UNIT_MAX_HEALTH_MODIFIERS_CHANGED = true,
}

function Common._RefreshUnitIdentity(state, frame, unit, spec, validUnit, boundMatch, needsIdentity)
  local cachedIsPlayer, cachedIsPlayerKnown
  if boundMatch and state.identityIsPlayerRead == true then
    cachedIsPlayer, cachedIsPlayerKnown = state.isPlayer, state.isPlayerKnown == true
  end
  state.isPlayer, state.isPlayerKnown = false, false
  state.npcKind, state.npcKindKnown = nil, false
  state.npcClass, state.npcClassRead, state.npcClassEligible, state.npcClassSecret = nil, nil, nil, nil
  state._npcKindTypeReady, state._npcKindType = nil, nil
  state._npcKindReactionReady, state._npcKindReaction = nil, nil
  state._tapDeniedReady, state._tapDenied = nil, nil
  state._bossDispositionReady, state._bossDisposition = nil, nil
  state.identityReady = nil
  if not needsIdentity then
    if cachedIsPlayerKnown ~= nil then
      state.isPlayer, state.isPlayerKnown = cachedIsPlayer, cachedIsPlayerKnown
    else
      state.identityIsPlayerRead = nil
    end
    return
  end
  if validUnit then
    local isPlayer, isPlayerKnown
    if cachedIsPlayerKnown ~= nil then
      isPlayer, isPlayerKnown = cachedIsPlayer, cachedIsPlayerKnown
    elseif UnitIsPlayer then
      local raw = UnitIsPlayer(unit)
      if issecretvalue(raw) ~= true then
        isPlayer, isPlayerKnown = raw == true or raw == 1, true
      end
      if boundMatch then state.identityIsPlayerRead = true end
    end
    -- Arena unit tokens always identify opponent players. In Midnight the
    -- UnitIsPlayer result can itself be identity-restricted, so retain that
    -- token contract instead of misclassifying the opponent as an NPC.
    if isPlayerKnown ~= true and IsArenaOpponentUnit(unit) then
      isPlayer, isPlayerKnown = true, true
    end
    state.isPlayerKnown = isPlayerKnown == true
    state.isPlayer = isPlayer == true
  end
  if state.isPlayerKnown and not state.isPlayer then
    state.npcKind = UnitNPCKind(frame, unit, spec)
    state.npcKindKnown = state.npcKind ~= nil
    local health = spec and spec.health
    if health and health.npcClassColorBar == true and spec.key ~= "pet" and spec.key ~= "boss" then
      FriendlyNPCClassToken(state, frame, unit)
    end
  end
  state.identityReady = true
end

-- hp: the health value the caller already read for this UNIT_HEALTH, if any.
local function RefreshUnitState(frame, unit, spec, event, hp)
  if not frame then
    return nil
  end
  unit = unit or frame.MSUFUnitKey
  local needsIdentity = HealthModeNeedsIdentity(spec)
  local state = frame._msufUnitState
  if not state then
    state = {}
    frame._msufUnitState = state
  elseif state.unit == unit and state.ready == true then
    local dispatchToken = frame._msufDispatchActive == true and frame._msufDispatchToken or nil
    local needsIdentityRefresh = needsIdentity == true and state.identityReady ~= true
    if dispatchToken and state.dispatchToken == dispatchToken and not needsIdentityRefresh then
      return state
    end
    if not needsIdentityRefresh and event == "UNIT_CONNECTION" then
      state.dispatchToken = dispatchToken
      if not (dispatchToken and state.identityDispatchToken == dispatchToken
        and state.identityUnit == unit and state.identityConnectedRead == true) then
        state.connected, state.connectedKnown = ReadKnownUnitBool(IsUnitToken(unit) and UnitIsConnected, unit, true)
      end
      return state
    elseif not needsIdentityRefresh and event == "UNIT_FLAGS" then
      state.dispatchToken = dispatchToken
      if not (dispatchToken and state.identityDispatchToken == dispatchToken
        and state.identityUnit == unit and state.identityDeadRead == true) then
        RefreshDeath(state, frame, unit, spec)
      end
      return state
    elseif not needsIdentityRefresh and (event == "UNIT_MAXHEALTH" or event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED") then
      state.dispatchToken = dispatchToken
      return state
    end
    if event ~= "UNIT_HEALTH"
      and event ~= "UNIT_POWER_FREQUENT"
      and event ~= "UNIT_POWER_UPDATE" then
    elseif needsIdentityRefresh then
    else
      -- The dispatch-free UNIT_HEALTH routes (UF_Core BuildHealthRoute) skip
      -- BeginFrameEvent, so the state is still the previous dispatch's. Health
      -- can flip death: re-read it when the unit may just have died (no plain
      -- positive health) or come back (it was dead); a plain alive tick stays
      -- read-free.
      if event == "UNIT_HEALTH" and dispatchToken == nil
        and (state.deadKnown ~= true or state.dead == true
          or issecretvalue(hp) == true or type(hp) ~= "number" or hp <= 0) then
        RefreshDeath(state, frame, unit, spec)
      end
      return state
    end
  end

  local preserveIdentity = needsIdentity == true
    and IDENTITY_STABLE_HEALTH_EVENTS[event] == true
    and state.unit == unit
    and state.identityReady == true
    and state.isPlayerKnown == true
    and (state.isPlayer == true or state.npcKindKnown == true)
    and (state.npcClassEligible ~= true or state.npcClassSecret == true or state.npcClass ~= nil)
  -- Only a retained identity needs a previous volatile state for comparison.
  local oldExists, oldExistsKnown, oldDead, oldDeadKnown, oldConnected, oldConnectedKnown
  if preserveIdentity then
    oldExists = state.exists
    oldExistsKnown = state.existsKnown
    oldDead = state.dead
    oldDeadKnown = state.deadKnown
    oldConnected = state.connected
    oldConnectedKnown = state.connectedKnown
  end
  local dispatchToken = frame._msufDispatchActive == true and frame._msufDispatchToken or nil
  state.unit = unit
  state.dispatchToken = dispatchToken
  -- Publish the state only after the volatile tuple has been refreshed. This
  -- prevents the dispatch cache from mistaking the prior event's values for a
  -- fresh state while RefreshUnitState itself is rebuilding the table.
  state.ready = false
  local validUnit = IsUnitToken(unit)
  local boundMatch = validUnit and dispatchToken ~= nil and unit == (frame.MSUFUnitKey or frame.unit)
  if boundMatch and (state.identityDispatchToken ~= dispatchToken or state.identityUnit ~= unit) then
    state.identityDispatchToken, state.identityUnit = dispatchToken, unit
    state.identityExistsRead, state.identityIsPlayerRead, state.identityClassRead = nil, nil, nil
    state.identityConnectedRead, state.identityDeadRead = nil, nil
  end
  if validUnit then
    if not (boundMatch and state.identityExistsRead == true) then
      if not UnitExists then
        state.exists, state.existsKnown = true, true
      else
        local raw = UnitExists(unit)
        if issecretvalue(raw) == true then state.exists, state.existsKnown = true, false
        else state.exists, state.existsKnown = raw == true or raw == 1, true end
      end
      if boundMatch then state.identityExistsRead = true end
    end
    if not (boundMatch and state.identityDeadRead == true) then
      local dead, deadKnown = ReadKnownUnitBool(UnitIsDeadOrGhost, unit, false)
      if not deadKnown and UnitIsDead then dead, deadKnown = ReadKnownUnitBool(UnitIsDead, unit, false) end
      state.dead, state.deadKnown = dead, deadKnown
      if boundMatch then state.identityDeadRead = true end
    end
    if not (boundMatch and state.identityConnectedRead == true) then
      state.connected, state.connectedKnown = ReadKnownUnitBool(UnitIsConnected, unit, true)
      if boundMatch then state.identityConnectedRead = true end
    end
  else
    state.exists, state.existsKnown = true, false
    state.dead, state.deadKnown = false, false
    state.connected, state.connectedKnown = true, false
  end
  state.ready = true

  if not preserveIdentity
      or oldExistsKnown ~= state.existsKnown
      or (oldExistsKnown == true and oldExists ~= state.exists)
      or oldDeadKnown ~= state.deadKnown
      or (oldDeadKnown == true and oldDead ~= state.dead)
      or oldConnectedKnown ~= state.connectedKnown
      or (oldConnectedKnown == true and oldConnected ~= state.connected) then
    Common._RefreshUnitIdentity(state, frame, unit, spec, validUnit, boundMatch, needsIdentity)
  else
    state.identityReady = true
  end
  return state
end

local function NPCColor(kind)
  local r, g, b = GetNPCReactionColorFast(kind)
  if type(r) == "number" and type(g) == "number" and type(b) == "number" then
    return r, g, b
  end
  if kind == "friendly" then return 0, 1, 0 end
  if kind == "neutral" then return 1, 1, 0 end
  if kind == "dead" then return 0.4, 0.4, 0.4 end
  if kind == "npcBoss" then return 0.74, 0.11, 0 end
  if kind == "npcMiniboss" then return 0.56, 0, 0.74 end
  if kind == "npcCaster" then return 0, 0.45, 0.74 end
  if kind == "npcMelee" then return 0.99, 0.99, 0.99 end
  if kind == "npcRegular" then return 0.70, 0.56, 0.33 end
  if kind == "tapped" then return 0.50, 0.50, 0.50 end
  return 0.85, 0.10, 0.10
end

local healthGradientCurve
local healthGradientChannels
local HEALTH_GRADIENT_CURVE_CACHE_LIMIT = 8
local healthGradientCurveCache = {}
local healthGradientCurveCacheCount = 0
local healthGradientCurveCacheNext = 1
local function GradientStops(health)
  if type(health) == "table" then
    return tonumber(health.gradientLowR) or 1, tonumber(health.gradientLowG) or 0, tonumber(health.gradientLowB) or 0,
      tonumber(health.gradientMidR) or 1, tonumber(health.gradientMidG) or 1, tonumber(health.gradientMidB) or 0,
      tonumber(health.gradientHighR) or 0, tonumber(health.gradientHighG) or 1, tonumber(health.gradientHighB) or 0
  end
  return 1, 0, 0, 1, 1, 0, 0, 1, 0
end

local function CreateGradientChannel(low, mid, high, curveType)
  if low == mid and mid == high then return nil end
  local curve = C_CurveUtil.CreateCurve()
  if curveType and curve.SetType then curve:SetType(curveType) end
  curve:AddPoint(0, low)
  curve:AddPoint(0.5, mid)
  curve:AddPoint(1, high)
  return curve
end

local function CompileGradientReaders(channels)
  -- These are immutable configuration values. Bind them once per cached curve,
  -- rather than looking up the channel plan for every unit event. Native results
  -- remain opaque: only the ordinary configuration chooses which reads run.
  local r, g, b = channels.r, channels.g, channels.b
  local rc, gc, bc = channels.rCurve, channels.gCurve, channels.bCurve
  local gr, br, bg = channels.gFromR, channels.bFromR, channels.bFromG
  if not rc and not gc and not bc then
    local function ConstantColor() return r, g, b, true end
    channels.ReadUnit, channels.ReadCalculator = ConstantColor, ConstantColor
    return
  elseif rc and gc and bc and not gr and not br and not bg then
    channels.ReadUnit = function(unit)
      return UnitHealthPercent(unit, true, rc), UnitHealthPercent(unit, true, gc), UnitHealthPercent(unit, true, bc), true
    end
    channels.ReadCalculator = function(calc)
      return calc:EvaluateCurrentHealthPercent(rc), calc:EvaluateCurrentHealthPercent(gc), calc:EvaluateCurrentHealthPercent(bc), true
    end
    return
  elseif rc and gc and not bc and not gr then
    -- Default red/yellow/green gradient: two independent channels, fixed blue.
    channels.ReadUnit = function(unit)
      return UnitHealthPercent(unit, true, rc), UnitHealthPercent(unit, true, gc), b, true
    end
    channels.ReadCalculator = function(calc)
      return calc:EvaluateCurrentHealthPercent(rc), calc:EvaluateCurrentHealthPercent(gc), b, true
    end
    return
  end
  channels.ReadUnit = function(unit)
    local rr, gg, bb = r, g, b
    if rc then rr = UnitHealthPercent(unit, true, rc) end
    if gr then gg = rr elseif gc then gg = UnitHealthPercent(unit, true, gc) end
    if br then bb = rr elseif bg then bb = gg elseif bc then bb = UnitHealthPercent(unit, true, bc) end
    return rr, gg, bb, true
  end
  channels.ReadCalculator = function(calc)
    local rr, gg, bb = r, g, b
    if rc then rr = calc:EvaluateCurrentHealthPercent(rc) end
    if gr then gg = rr elseif gc then gg = calc:EvaluateCurrentHealthPercent(gc) end
    if br then bb = rr elseif bg then bb = gg elseif bc then bb = calc:EvaluateCurrentHealthPercent(bc) end
    return rr, gg, bb, true
  end
end

local function CompileHealthPercentGradientReader(channels)
  if not channels.linear then return channels.ReadUnit end
  local r, g, b = channels.r, channels.g, channels.b
  local mr, mg, mb = channels.mr, channels.mg, channels.mb
  local dr1, dg1, db1 = channels.dr1, channels.dg1, channels.db1
  local dr2, dg2, db2 = channels.dr2, channels.dg2, channels.db2
  -- Private Health-owner contract: unit has just succeeded in the native
  -- percent read, and Health has already classified/sanitized its 0..100
  -- sample. Bind the immutable stops once; do not repeat generic API guards,
  -- frame/spec resolution or secret probes for the same event payload.
  -- The owner selects ReadUnit for opaque inputs before entering this reader.
  local lastPercent, rr, gg, bb
  return function(unit, percent)
    -- Identical public samples share the immutable gradient's last color.
    -- Opaque samples still use the native ReadUnit path above.
    if percent == lastPercent then return rr, gg, bb, true end
    local pct = percent / 100
    if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
    if pct <= 0.5 then
      local t = pct * 2
      rr, gg, bb = r + dr1 * t, g + dg1 * t, b + db1 * t
    else
      local t = (pct - 0.5) * 2
      rr, gg, bb = mr + dr2 * t, mg + dg2 * t, mb + db2 * t
    end
    lastPercent = percent
    return rr, gg, bb, true
  end
end

local function CreateHealthGradientCurve(lr, lg, lb, mr, mg, mb, hr, hg, hb)
  if C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor then
    -- Unit/group specs normally share the same global gradient stops. Reuse
    -- their immutable native curve instead of creating three ColorMixins and
    -- one curve per frame/spec. Keep the cache bounded so live colour-slider
    -- previews cannot retain an unbounded number of intermediate curves.
    for i = 1, healthGradientCurveCacheCount do
      local cached = healthGradientCurveCache[i]
      if cached[1] == lr and cached[2] == lg and cached[3] == lb
        and cached[4] == mr and cached[5] == mg and cached[6] == mb
        and cached[7] == hr and cached[8] == hg and cached[9] == hb then
        return cached[10], cached[11]
      end
    end

    local curve = C_CurveUtil.CreateColorCurve()
    local low, mid, high = CreateColor(lr, lg, lb, 1), CreateColor(mr, mg, mb, 1), CreateColor(hr, hg, hb, 1)
    curve:AddPoint(0, low)
    curve:AddPoint(0.5, mid)
    curve:AddPoint(1, high)

    -- Numeric curves return native scalar values instead of allocating a
    -- ColorMixin on every health event. Only configured (non-secret) stops are
    -- inspected here. Constant channels need no native evaluation at all.
    local channels
    if C_CurveUtil.CreateCurve then
      local curveType = curve.GetType and curve:GetType()
      channels = { r = lr, g = lg, b = lb }
      if MSUF.Client.SecretCaps then
        -- Reuse the same color stops for Health's 0..100 value. Unit and
        -- calculator readers still supply a fraction to the original curve.
        local percentCurve = C_CurveUtil.CreateColorCurve()
        percentCurve:AddPoint(0, low)
        percentCurve:AddPoint(50, mid)
        percentCurve:AddPoint(100, high)
        channels.percentCurve = percentCurve
        channels.ReadUnit = function(unit)
          local color = curve:Evaluate(UnitHealthPercent(unit, true))
          return color.r, color.g, color.b, true
        end
        channels.ReadCalculator = function(calc)
          local color = curve:Evaluate(calc:GetCurrentHealthPercent())
          return color.r, color.g, color.b, true
        end
      else
        channels.rCurve = CreateGradientChannel(lr, mr, hr, curveType)
        channels.gCurve = CreateGradientChannel(lg, mg, hg, curveType)
        channels.bCurve = CreateGradientChannel(lb, mb, hb, curveType)
        channels.gFromR = channels.gCurve ~= nil and lr == lg and mr == mg and hr == hg
        channels.bFromR = channels.bCurve ~= nil and lr == lb and mr == mb and hr == hb
        channels.bFromG = not channels.bFromR and channels.bCurve ~= nil
          and lg == lb and mg == mb and hg == hb
        CompileGradientReaders(channels)
      end
      if curveType == 0 then -- Enum.LuaCurveType.Linear
        channels.linear = true
        channels.mr, channels.mg, channels.mb = mr, mg, mb
        channels.dr1, channels.dg1, channels.db1 = mr - lr, mg - lg, mb - lb
        channels.dr2, channels.dg2, channels.db2 = hr - mr, hg - mg, hb - mb
      end
      channels.ReadHealthPercent = CompileHealthPercentGradientReader(channels)
    end
    local entry = { lr, lg, lb, mr, mg, mb, hr, hg, hb, curve, channels }
    if healthGradientCurveCacheCount < HEALTH_GRADIENT_CURVE_CACHE_LIMIT then
      healthGradientCurveCacheCount = healthGradientCurveCacheCount + 1
      healthGradientCurveCache[healthGradientCurveCacheCount] = entry
    else
      healthGradientCurveCache[healthGradientCurveCacheNext] = entry
      healthGradientCurveCacheNext = healthGradientCurveCacheNext + 1
      if healthGradientCurveCacheNext > HEALTH_GRADIENT_CURVE_CACHE_LIMIT then
        healthGradientCurveCacheNext = 1
      end
    end
    return curve, channels
  end
  return false
end

local function HealthGradientCurve(health)
  local lr, lg, lb, mr, mg, mb, hr, hg, hb = GradientStops(health)
  if type(health) == "table" then
    if health._msufGradientCurve ~= nil
      and health._msufGradientLowR == lr and health._msufGradientLowG == lg and health._msufGradientLowB == lb
      and health._msufGradientMidR == mr and health._msufGradientMidG == mg and health._msufGradientMidB == mb
      and health._msufGradientHighR == hr and health._msufGradientHighG == hg and health._msufGradientHighB == hb then
      return health._msufGradientCurve, health._msufGradientChannels
    end
    local curve, channels = CreateHealthGradientCurve(lr, lg, lb, mr, mg, mb, hr, hg, hb)
    health._msufGradientCurve = curve
    health._msufGradientChannels = channels
    health._msufGradientLowR, health._msufGradientLowG, health._msufGradientLowB = lr, lg, lb
    health._msufGradientMidR, health._msufGradientMidG, health._msufGradientMidB = mr, mg, mb
    health._msufGradientHighR, health._msufGradientHighG, health._msufGradientHighB = hr, hg, hb
    return curve, channels
  end
  if healthGradientCurve ~= nil then
    return healthGradientCurve, healthGradientChannels
  end
  healthGradientCurve, healthGradientChannels = CreateHealthGradientCurve(lr, lg, lb, mr, mg, mb, hr, hg, hb)
  return healthGradientCurve, healthGradientChannels
end

-- Foreground presets have independent curves. Never write class stops to a shared
-- raid spec or replace the configured gradient used by text and backgrounds.
local healthPalettes = {
  classic = { gradientLowR = 1, gradientLowG = 0, gradientLowB = 0, gradientMidR = 1, gradientMidG = 1, gradientMidB = 0,
    gradientHighR = 0, gradientHighG = 1, gradientHighB = 0 },
}
function Common.HealthBarPalette(preset, class)
  if preset == "classred" and issecretvalue(class) ~= true then
    local r, g, b = ClassColorForToken(class, true)
    if r then
      local palette = healthPalettes[class]
      if not palette then
        palette = { gradientLowR = 1, gradientLowG = 0, gradientLowB = 0 }
        healthPalettes[class] = palette
      end
      if palette.gradientHighR ~= r or palette.gradientHighG ~= g or palette.gradientHighB ~= b then
        -- A red class (including custom colors) would barely change on a straight fade.
        if r > g * 2 and r > b * 2 then
          palette.gradientMidR, palette.gradientMidG, palette.gradientMidB = 1, 1, 0
        else
          palette.gradientMidR, palette.gradientMidG, palette.gradientMidB = (1 + r) * .5, g * .5, b * .5
        end
        palette.gradientHighR, palette.gradientHighG, palette.gradientHighB = r, g, b
        HealthGradientCurve(palette)
      end
      return palette
    end
  end
  local classicHealth = healthPalettes.classic
  if classicHealth._msufGradientCurve == nil then HealthGradientCurve(classicHealth) end
  return classicHealth
end

local function GradientFromValues(health, hp, maxHP)
  if issecretvalue(hp) == true or issecretvalue(maxHP) == true then
    return nil
  end
  hp = tonumber(hp)
  maxHP = tonumber(maxHP)
  if not hp or not maxHP or maxHP <= 0 then
    return nil
  end
  local pct = hp / maxHP
  if pct < 0 then
    pct = 0
  elseif pct > 1 then
    pct = 1
  end
  local lr, lg, lb, mr, mg, mb, hr, hg, hb = GradientStops(health)
  if pct <= 0.5 then
    local t = pct * 2
    return lr + (mr - lr) * t, lg + (mg - lg) * t, lb + (mb - lb) * t, true
  end
  local t = (pct - 0.5) * 2
  return mr + (hr - mr) * t, mg + (hg - mg) * t, mb + (hb - mb) * t, true
end

local function GradientColor(unit, calc, frame, hp, maxHP, event, percentReady, palette)
  -- Health.Apply seeds this for health-gradient frames. Text-only gradient
  -- consumers seed it on their first update. The spec apply path clears or
  -- replaces it, so the hot event path does not need nine stop comparisons.
  local curve = frame and frame._msufHealthGradientCurve
  local channels = frame and frame._msufHealthGradientChannels
  if palette then
    curve, channels = palette._msufGradientCurve, palette._msufGradientChannels
  elseif curve == nil then
    local spec = frame and frame.MSUFSpec
    curve, channels = HealthGradientCurve(spec and spec.health)
    if frame then
      frame._msufHealthGradientCurve, frame._msufHealthGradientChannels = curve, channels
    end
  end
  if channels then
    if calc and calc.EvaluateCurrentHealthPercent then
      return channels.ReadCalculator(calc)
    elseif issecretvalue(unit) ~= true and type(unit) == "string" and unit ~= ""
      and UnitHealthPercent then
      -- Keep the exact unit-token guard inline on this native hot path.
      -- The API evaluates each curve in Blizzard's permitted native context.
      -- Never compare, calculate with, or feed the returned secret components
      -- into another curve from Lua; forward them straight to the color sink.
      if percentReady == true and channels.linear
        and issecretvalue(hp) ~= true and type(hp) == "number" and (hp - hp) == 0
        and issecretvalue(maxHP) ~= true and type(maxHP) == "number" and maxHP > 0 and (maxHP - maxHP) == 0 then
        -- Only the Health owner's fresh percent sample can replace a unit
        -- query. Absolute hp/max arguments may contain an event-cached maximum
        -- and are deliberately not used. Calculators retain their own sample.
        local pct = hp / maxHP
        if pct == pct and (pct - pct) == 0 then
          if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
          if pct <= 0.5 then
            local t = pct * 2
            return channels.r + channels.dr1 * t, channels.g + channels.dg1 * t, channels.b + channels.db1 * t, true
          end
          local t = (pct - 0.5) * 2
          return channels.mr + channels.dr2 * t, channels.mg + channels.dg2 * t,
            channels.mb + channels.db2 * t, true
        end
      end
      return channels.ReadUnit(unit)
    end
  end
  if calc and curve and calc.EvaluateCurrentHealthPercent then
    -- EvaluateCurrentHealthPercent owns the secret percentage evaluation.
    -- Passing GetCurrentHealthPercent() into curve:EvaluateUnpacked() is only
    -- allowed during untainted execution and breaks addon text updates.
    local color = calc:EvaluateCurrentHealthPercent(curve)
    if color and color.GetRGB then
      local r, g, b = color:GetRGB()
      return r, g, b, true
    end
  end
  if IsUnitToken(unit) and UnitHealthPercent and curve then
    -- Keep the curve inside UnitHealthPercent so Blizzard evaluates secret
    -- health in the permitted native context before exposing RGB components.
    local color = UnitHealthPercent(unit, true, curve)
    if color and color.GetRGB then
      local r, g, b = color:GetRGB()
      return r, g, b, true
    end
  end
  if palette then
    if issecretvalue(hp) ~= true and hp == nil and IsUnitToken(unit) and UnitHealth and UnitHealthMax then
      hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)
    end
    local r, g, b, raw = GradientFromValues(palette, hp, maxHP)
    if raw then return r, g, b, raw end
  end
  return 0.2, 0.8, 0.2, false
end

local function PreviewHealthGradientColor(health, pct, preset, class)
  pct = Clamp01(pct, 1)
  if preset then return GradientFromValues(Common.HealthBarPalette(preset, class), pct, 1) end
  local curve = HealthGradientCurve(health)
  if curve and curve.EvaluateUnpacked then
    local r, g, b = curve:EvaluateUnpacked(pct)
    if r ~= nil then
      return r, g, b, true
    end
  elseif curve and curve.Evaluate then
    local color = curve:Evaluate(pct)
    if color and color.GetRGB then
      local r, g, b = color:GetRGB()
      return r, g, b, true
    end
  end
  local r, g, b, raw = GradientFromValues(health, pct * 100, 100)
  if raw == true then
    return r, g, b, true
  end
  return 0.2, 0.8, 0.2, false
end

-- Only the out-of-combat group health sampler consumes these tokens. Multiple
-- visuals of the same member share the token and keep their own binding state.
local Rezz = { pendingUnits = {} }

function Rezz.RetryFrame(frame, unit)
  local state = frame._msufUnitState
  if not state or state.rezzClassUnit ~= unit or not state.rezzHealthPending then return end
  if state.rezzHealthPending == "native" and frame.hpBar and frame.hpBar._msufStatusR == nil then
    -- A successful native class paint clears the plain RGB cache. A failed
    -- lookup writes a plain fallback and still needs the next health event.
    state.rezzHealthPending = nil
    if state.rezzBindingChanged then state.rezzClassUnit = nil end
    return
  end
  state.rezzHealthPending = nil
  local spec = frame.MSUFSpec
  local active = frame._msufActiveElements
  if not (active and active.Health and spec and spec.scope == "group" and spec.health.mode == "class") then return end
  if not frame:IsVisible() then return end
  state.identityReady = nil
  UF.elements.Health.RefreshColor(frame, "MSUF_GF_REZZ_HEALTH")
end

function Common.RetryGroupRezzUnit(unit)
  if issecretvalue(unit) ~= true and Rezz.pendingUnits[unit] then
    Rezz.pendingUnits[unit] = nil
    MSUF.GF.ForEachFrameForUnit(unit, Rezz.RetryFrame)
    if not next(Rezz.pendingUnits) then Common.WatchGroupRezzHealth(false) end
  end
end

function Rezz.MarkPending(state, unit, reason)
  state.rezzHealthPending = reason
  Rezz.pendingUnits[unit] = true
  Common.WatchGroupRezzHealth(true)
end

-- Use only readable identity to recognize roster churn after a death. A
-- match allows another identity check; it never supplies the color to paint.
function Rezz.ReadMemberIdentity(unit)
  local guid = UnitGUID(unit)
  if issecretvalue(guid) == true then guid = nil end
  local name, realm = UnitName(unit)
  if issecretvalue(name) == true or issecretvalue(realm) == true then return guid end
  if type(name) ~= "string" or name == "" then return guid end
  if realm == "" then realm = nil end
  return guid, name, realm
end

function Rezz.ResumeFrame(frame, unit)
  local state = frame._msufUnitState
  if not state or not state.rezzClassUnit or state.rezzClassUnit ~= unit then return end
  if not IsUnitToken(unit) or not (unit:match("^party%d+$") or unit:match("^raid%d+$")) then return end
  if not state.rezzClassRosterRevision then
    -- The existing death observation identified a player during combat. Read
    -- the occupant only now; a former player's class is never copied.
    state.rezzClassUntil = false
    state.rezzClassRosterRevision = MSUF.GF.healthClassRosterRevision or 0
    state.rezzMemberGUID, state.rezzMemberName, state.rezzMemberRealm = Rezz.ReadMemberIdentity(unit)
    state.rezzBindingChanged = nil
    state.rezzHealthPending = true
  elseif not state.rezzHealthPending then
    if state.isPlayerKnown and state.isPlayer then return end
    state.rezzHealthPending = true
  end
  -- At full health there may be no further HP event after the pull.
  Rezz.RetryFrame(frame, unit)
end

function Common.ResumeGroupRezzColors()
  -- Rebuild from the current bindings. A unit may have left before its next
  -- health event, or the cold replay may resolve its last pending paint.
  if next(Rezz.pendingUnits) then
    wipe(Rezz.pendingUnits)
    Common.WatchGroupRezzHealth(false)
  end
  MSUF.GF.ForEachFrame(Rezz.ResumeFrame, false)
end

-- Only the observed member can use the short class override. On a settled
-- roster replacement, give the current occupant one fresh HP check.
local function GroupRezzClassColor(unit, state, event)
  local group = MSUF.GF
  if not group or state.rezzClassUnit ~= unit then return false end
  if event == "MSUF_GF_REZZ_HEALTH" and state.rezzClassUntil == false and state.rezzBindingChanged == true
    and state.isPlayerKnown and not state.isPlayer then
    state.rezzClassUnit, state.rezzHealthPending = nil, nil
    return false
  end
  local revision = group.healthClassRosterRevision or 0
  if state.rezzClassRosterRevision ~= revision then
    state.rezzClassUntil = false
    if event == "MSUF_GF_UNIT_IDENTITY" then
      local guid, name, realm = Rezz.ReadMemberIdentity(unit)
      if guid and state.rezzMemberGUID then
        state.rezzBindingChanged = guid ~= state.rezzMemberGUID
      elseif name and state.rezzMemberName then
        state.rezzBindingChanged = name ~= state.rezzMemberName
          or (realm and state.rezzMemberRealm and realm ~= state.rezzMemberRealm)
      end
      state.rezzClassRosterRevision = revision
    end
  end
  if state.rezzBindingChanged and event == "MSUF_GF_REZZ_HEALTH" and state.isPlayerKnown and not state.isPlayer then
    state.rezzClassUnit = nil
    return false
  end
  if state.rezzClassUntil == false then return false end
  if MSUF.PublicGlobals.MSUF_InCombat == true or MSUF.Util.InCombat() then
    state.rezzClassUntil = false
    return false
  end
  if state.deadKnown ~= true then return false end
  local now = GetTime()
  if state.rezzClassUntil == nil then
    state.rezzClassUntil = now + 1
    state.rezzClassRetried = nil
  elseif now > state.rezzClassUntil then
    state.rezzClassUntil = false
    return false
  end
  return not (state.isPlayerKnown and state.isPlayer)
end

local function QueueRezzClassRetry(frame, unit, state)
  if state.rezzClassRetried then return end
  local deadline = state.rezzClassUntil
  state.rezzClassRetried = true
  MSUF.Scheduler.RunNextFrame(function()
    if not Common.groupRezzOutOfCombat then return end
    local active = frame._msufActiveElements
    if frame._msufUnitState ~= state or frame.MSUFUnitKey ~= unit
      or not (active and active.Health == true) or not frame:IsVisible() then return end
    local spec = frame.MSUFSpec
    if spec and spec.scope == "group" and spec.health and spec.health.mode == "class" and state.rezzClassUntil == deadline
      and GroupRezzClassColor(unit, state) then
      UF.elements.Health.RefreshColor(frame, "MSUF_GF_REZZ_COLOR")
    end
  end)
end

local function HealthColor(frame, unit, hp, maxHP, calc, event, percentReady)
  local spec = frame and frame.MSUFSpec
  local health = spec and spec.health or Common._emptySpec
  local state = RefreshUnitState(frame, unit, spec, event or "UNIT_HEALTH", hp)
  if state and state.existsKnown and state.exists == false then
    state.rezzClassUnit, state.rezzClassUntil = nil, nil
    frame._msufHealthStatusGone = true
    return 0.28, 0.28, 0.28
  end
  if state and state.connectedKnown and state.connected == false then
    state.rezzClassUnit, state.rezzClassUntil = nil, nil
    frame._msufHealthStatusGone = true
    return 0.35, 0.35, 0.35
  end
  if state and state.deadKnown and state.dead == true then
    if not Common.groupRezzOutOfCombat then
      if state.rezzClassUnit == unit then
        -- Validate the current occupant on regen, even if this token was already marked.
        state.rezzClassRosterRevision = nil
      elseif state.isPlayer and spec and spec.scope == "group" and health.mode == "class" and not frame._msufGFIsPreviewFrame then
        state.rezzClassUnit, state.rezzClassRosterRevision = unit, nil
      end
    else
      local revision = MSUF.GF and MSUF.GF.healthClassRosterRevision or 0
      if state.rezzClassUntil ~= nil or state.rezzClassUnit ~= unit or state.rezzClassRosterRevision ~= revision then
        state.rezzClassUnit, state.rezzClassUntil = nil, nil
        if state.isPlayer and spec and spec.scope == "group" and health.mode == "class"
          and not frame._msufGFIsPreviewFrame and MSUF.GF and IsUnitToken(unit) and (unit:match("^party%d+$") or unit:match("^raid%d+$")) then
          state.rezzClassUnit, state.rezzClassUntil, state.rezzClassRosterRevision = unit, nil, revision
          state.rezzMemberGUID, state.rezzMemberName, state.rezzMemberRealm = Rezz.ReadMemberIdentity(unit)
          state.rezzBindingChanged, state.rezzHealthPending = nil, nil
        end
      end
    end
    frame._msufHealthStatusGone = true
    return 0.35, 0.35, 0.35
  end
  if frame then
    frame._msufHealthStatusGone = nil
  end

  if health.mode == "dark" or health.mode == "unified" then
    return health.r or 1, health.g or 1, health.b or 1
  elseif health.mode == "gradient" then
    if health.gradientPreset then
      local class
      if health.gradientPreset == "classred" and state and state.isPlayer then
        local _, token = ReadUnitClassCached(frame, unit)
        class = token
      end
      return GradientColor(unit, calc, frame, hp, maxHP, event, percentReady, Common.HealthBarPalette(health.gradientPreset, class))
    end
    return GradientColor(unit, calc, frame, hp, maxHP, event, percentReady)
  end

  if spec and spec.key == "pet" then
    if health.petUsePlayerClassColor == true then
      return health.petPlayerClassR or 0.12, health.petPlayerClassG or 0.62, health.petPlayerClassB or 0.95
    elseif health.petColorEnabled == true then
      return health.petR or 0, health.petG or 0.8, health.petB or 0
    end
  end

  -- The short window may paint by class before the client recognizes the
  -- player. After it closes, only a fresh identity may restore class color.
  -- Keep an unresolved paint eligible for the next HP event on this binding.
  if Common.groupRezzOutOfCombat and state and state.rezzClassUnit and state.rezzClassUnit == unit
    and spec.scope == "group" and health.mode == "class" then
    state.rezzHealthPending = nil
    local useRezzClass = GroupRezzClassColor(unit, state, event)
    if useRezzClass or (state.isPlayerKnown and state.isPlayer) then
      local r, g, b, native = DispatchClassColor(frame, unit, true, true)
      if native == SECRET_NATIVE_CLASS_COLOR then
        Rezz.MarkPending(state, unit, "native")
        return r, g, b, native
      end
      if r ~= nil then
        if state.rezzBindingChanged then state.rezzClassUnit = nil end
        -- Settled by another event than health: give the token back, or every group sample keeps checking it.
        if Rezz.pendingUnits[unit] then Common.RetryGroupRezzUnit(unit) end
        return r, g, b
      end
      Rezz.MarkPending(state, unit, true)
      if useRezzClass then
        QueueRezzClassRetry(frame, unit, state)
        return 0.28, 0.28, 0.28
      end
      return 0.12, 0.62, 0.95
    end
    if state.rezzClassUnit then Rezz.MarkPending(state, unit, true) end
  end
  if state and state.isPlayerKnown and state.isPlayer then
    return DispatchClassColor(frame, unit, true)
  end

  if health.npcClassColorBar == true and spec and spec.key ~= "pet" and spec.key ~= "boss"
      and state and state.isPlayerKnown and not state.isPlayer then
    local class, secretClass = FriendlyNPCClassToken(state, frame, unit)
    if secretClass == true then
      if unit == "targettarget" or unit == "focustarget" or unit == "pettarget" then
        return class, nil, nil, SECRET_NATIVE_CLASS_COLOR
      end
      class = nil
    end
    local r, g, b = ClassColorForToken(class)
    if r ~= nil then
      return r, g, b
    end
  end

  if state and state.npcKindKnown then return NPCColor(state.npcKind) end
  -- Scenes seed both kinds and let each painter choose reaction or type.
  local kind = UnitNPCKind(frame, unit, spec)
  if kind then
    local scene = frame._msufPreviewScene
    if scene and scene.choiceProfile then return UF.Config.ResolveNPCColor(scene.choiceProfile, kind) end
    return NPCColor(kind)
  elseif UnitSelectionColor and IsUnitToken(unit) then
    local r, g, b = UnitSelectionColor(unit)
    if issecretvalue(r) ~= true and issecretvalue(g) ~= true and issecretvalue(b) ~= true and r ~= nil then
      return r, g, b
    end
  end
  return health.r or 0.1, health.g or 0.6, health.b or 0.9
end

local function ApplyHealthStatusColor(bar, frame, unit, hp, maxHP, calc, event, percentReady)
  local spec = frame and frame.MSUFSpec
  local health = spec and spec.health or {}
  local r, g, b, raw = HealthColor(frame, unit, hp, maxHP, calc, event, percentReady)
  if raw == SECRET_NATIVE_CLASS_COLOR then
    -- UnitClass can return an identity-restricted token for player units.
    -- C_ClassColor and SetStatusBarColor explicitly accept this secret
    -- pipeline; never inspect or retain the resulting RGB values.
    local classColor = C_ClassColor_GetClassColor and C_ClassColor_GetClassColor(r)
    if classColor then
      Common.SetFillColor(bar, classColor:GetRGB())
      bar._msufStatusR = nil
      return true
    end
    r, g, b, raw = 0.12, 0.62, 0.95, nil -- per-event path: literal stays inline (LOADK); mirrors UF.Shared.FallbackClassColor()
  end
  if health.mode == "gradient" and raw == true then
    if issecretvalue(r) == true or issecretvalue(g) == true or issecretvalue(b) == true then
      -- Restricted curve results cannot participate in Lua comparisons. Pass
      -- them straight through and invalidate the plain-value cache.
      Common.SetFillColor(bar, r, g, b)
      bar._msufStatusR = nil
    else
      -- Native curve APIs also return ordinary RGB outside restricted combat.
      -- Those values are safe to dedupe just like every other status color.
      ApplyStatusColor(bar, r, g, b)
    end
    frame._msufGradStashR, frame._msufGradStashG, frame._msufGradStashB = r, g, b
    -- Only the custom foreground shares its result with independent gradient consumers.
    if health.gradientPreset then frame._msufGradStashAt = nil
    else frame._msufGradStashAt = GetTime and GetTime() or 0 end
    return true
  end
  ApplyStatusColor(bar, r, g, b)
  return false
end

local function ApplyBackgrounds(frame, health, power, force)
  local spec = frame and frame.MSUFSpec
  if not spec then
    return
  end
  if health == nil then health = true end
  if power == nil then power = true end
  -- Full/color/texture applies publish immutable inputs to the Health value
  -- route before it can consume another event, including shared group specs.
  if health and MSUF.Bars and MSUF.Bars.CompileHealthBackgroundPlan then
    MSUF.Bars.CompileHealthBackgroundPlan(frame)
  end
  local hb = spec.health and spec.health.background
  if health and frame.bg and hb then
    local r, g, b = hb.r, hb.g, hb.b
    if spec.health.backgroundColorMode == "class" or spec.health.backgroundClassColor == true then
      local bars = MSUF.Bars
      local resolveClass = bars and bars._ClassBackgroundColor
      if type(resolveClass) == "function" then
        r, g, b = resolveClass(frame, r, g, b)
      end
    end
    ApplyTextureColor(frame.bg, spec.health.backgroundTexture, r, g, b, hb.a or spec.backgroundAlpha or 0.9, force, force)
    if frame._msufHealthBgDynamic == true then
      -- ApplyTextureColor owns the cold texture/fallback pass and has its own
      -- cache. Force the dynamic runtime owner afterwards so a matching old
      -- runtime cache cannot leave that fallback tint visible.
      RefreshHealthBarBackgroundColor(
        frame, "MSUF_BACKGROUND_APPLY", frame.MSUFUnitKey or frame.unit, nil, nil, nil, true)
    end
  end
  local pb = spec.power and spec.power.background
  if power and frame.powerBarBG and pb then
    local pa = pb.a
    if type(pa) ~= "number" then pa = spec.power.backgroundAlpha or spec.backgroundAlpha or 0.9 end
    local pHidden = pa <= 0
    frame._msufPowerBgAlphaZero = pHidden or nil
    ApplyTextureColor(frame.powerBarBG, spec.power.backgroundTexture, pb.r, pb.g, pb.b, pa, force, force)
    if pHidden then
      frame.powerBarBG:Hide()
    elseif frame.targetPowerBar and frame.targetPowerBar._msufShown ~= false
      and frame._msufClassPowerOocHidden ~= true then
      frame.powerBarBG:Show()
    end
    if frame._msufPowerBgDynamic == true and not pHidden then
      local refreshPower = MSUF.Bars and MSUF.Bars.RefreshPowerBarBackgroundColor
      if refreshPower then refreshPower(frame, true) end
    end
  end
end

local function PowerColor(frame, unit, powerType, token, metaKnown)
  local spec = frame and frame.MSUFSpec
  local powerSpec = spec and spec.power or {}
  if powerSpec.mode == "dark" or powerSpec.mode == "unified" or powerSpec.mode == "static" then
    return powerSpec.r or 0.1, powerSpec.g or 0.35, powerSpec.b or 0.95
  elseif powerSpec.mode == "class" then
    return DispatchClassColor(frame, unit)
  end

  local tokenKey, powerTypeKey
  if metaKnown == true then
    tokenKey = token
    powerTypeKey = powerType
  elseif IsUnitToken(unit) then
    local displayMana
    if unit == "player" then
      powerType, token, displayMana = ResolveDisplayedPowerIdentity(unit)
    end
    if displayMana ~= true and UnitPowerType then
      powerType, token = UnitPowerType(unit)
    end
    tokenKey = issecretvalue(token) ~= true and token or nil
    powerTypeKey = issecretvalue(powerType) ~= true and powerType or nil
  end
  local r, g, b = GetResolvedPowerColor(powerTypeKey, tokenKey)
  if type(r) == "number" and type(g) == "number" and type(b) == "number" then
    return r, g, b
  end
  local override = powerSpec.colors and tokenKey ~= nil and powerSpec.colors[tokenKey] or nil
  if override then
    return override.r, override.g, override.b
  end
  local c = tokenKey ~= nil and PowerBarColor and PowerBarColor[tokenKey]
  if not c and powerTypeKey ~= nil then
    c = PowerBarColor and PowerBarColor[powerTypeKey]
  end
  if not c then
    c = PowerBarColor and PowerBarColor["MANA"]
  end
  return c and c.r or 0.2, c and c.g or 0.45, c and c.b or 1
end

Common.UF = UF
Common.CreateFrame = CreateFrame
Common.UnitClass = UnitClass
Common.UnitExists = UnitExists
Common.UnitHealth = UnitHealth
Common.UnitHealthMax = UnitHealthMax
Common.UnitGetTotalAbsorbs = UnitGetTotalAbsorbs
Common.UnitPower = UnitPower
Common.UnitPowerMax = UnitPowerMax
Common.UnitPowerType = UnitPowerType
Common.ResolveDisplayedPowerIdentity = ResolveDisplayedPowerIdentity
Common.UnitHealthPercent = UnitHealthPercent
Common.UnitPowerPercent = UnitPowerPercent
Common.AbbreviateNumbers = AbbreviateNumbers
Common.BreakUpLargeNumbers = BreakUpLargeNumbers
Common.AbbreviateLargeNumbers = AbbreviateLargeNumbers or ShortenNumber
Common.InCombatLockdown = InCombatLockdown
Common.UnitName = UnitName
Common.UnitIsPlayer = UnitIsPlayer
Common.UnitIsDeadOrGhost = UnitIsDeadOrGhost
Common.UnitIsConnected = UnitIsConnected
Common.UnitReaction = UnitReaction
Common.UnitSelectionColor = UnitSelectionColor
Common.PowerBarColor = PowerBarColor
Common.RAID_CLASS_COLORS = RAID_CLASS_COLORS
Common.type = type
Common.tonumber = tonumber
Common.format = string.format
Common.byte = string.byte
Common.sub = string.sub
Common.abs = math.abs
Common.floor = floor
Common.max = math.max
Common.GetTime = GetTime
Common.C_Timer = C_Timer
Common.StatusBarInterpolation = StatusBarInterpolation
Common.SMOOTH_INTERP = SMOOTH_INTERP
Common.WHITE = WHITE
Common.SCALE_100 = CurveConstants and CurveConstants.ScaleTo100
Common.EMPTY_EVENTS = EMPTY_EVENTS
Common.ClampFrameLayer = ClampFrameLayer
Common.DrawSubLayer = DrawSubLayer
Common.GetLayerBaseLevel = GetLayerBaseLevel
Common.IsSecret = Secrets.IsSecret
Common.IsNil = Secrets.IsNil
Common.IsArenaOpponentUnit = IsArenaOpponentUnit
Common.RefreshUnitState = RefreshUnitState
Common.SetStatusTexture = SetStatusTexture
Common.ApplyStatusColor = ApplyStatusColor
Common.SetBarMinMax = SetBarMinMax
Common.SetBarMinMaxKnown = SetBarMinMaxKnown
Common.SetBarMinMaxPlain = SetBarMinMaxPlain
Common.SetBarValue = SetBarValue
Common.SetBarValueKnown = SetBarValueKnown
Common.SetBarValuePlain = SetBarValuePlain
Common.SnapBarInterpolation = SnapBarInterpolation
Common.StopLossTrailAnimation = StopLossTrailAnimation
Common.CreateLossTrail = CreateLossTrail
Common.CreateLossTrailPool = CreateLossTrailPool
-- Loss and heal effects (MSUF_UF_Elements_LossFx.lua) build on the trail parts.
Common.StopSingleLossTrailAnimation = StopSingleLossTrailAnimation
Common.AcquireLossTrailSnapshot = AcquireLossTrailSnapshot
Common.SetLossTrailValue = SetLossTrailValue
Common.AnchorMaskPastFill = AnchorMaskPastFill
Common.ChunkedSetValue = ChunkedSetValue
Common.SetBarSmoothing = SetBarSmoothing
Common.ApplyTextureColor = ApplyTextureColor
Common.SetShownCached = SetShownCached
Common.ApplyBarGradient = ApplyBarGradient
Common.ApplyBarGradientToTarget = ApplyBarGradientToTarget
Common.HideBarGradient = HideBarGradient
Common.UpdateAllBarGradients = UpdateAllBarGradients
Common.SetFrameLevelCached = SetFrameLevelCached
Common.ExternalFrameWidth = ExternalFrameWidth
Common.HealthModeNeedsIdentity = HealthModeNeedsIdentity
Common.ClassColorForToken = ClassColorForToken
Common.DispatchClassColor = DispatchClassColor
Common.ClassColor = ClassColor
Common.UnitNPCKind = UnitNPCKind
Common.UnitTapDenied = UnitTapDenied
Common.NPCColor = NPCColor
Common.PrepareHealthGradientCurve = HealthGradientCurve
Common.GradientColor = GradientColor
Common.HealthGradientColorFromValues = GradientFromValues
Common.PreviewHealthGradientColor = PreviewHealthGradientColor
Common.HealthColor = HealthColor
Common.ApplyHealthStatusColor = ApplyHealthStatusColor
Common.ApplyBackgrounds = ApplyBackgrounds
Common.PowerColor = PowerColor
-- Identity events after which another unit may stand behind a frame's token. The boss event also fires for unchanged units.
Common.UNIT_SWAP_EVENT = {
  PLAYER_TARGET_CHANGED = true, PLAYER_FOCUS_CHANGED = true, UNIT_TARGET = true, UNIT_PET = true, MSUF_UF_ONSHOW = true,
}
MSUF.UFBarTextCommon = Common
