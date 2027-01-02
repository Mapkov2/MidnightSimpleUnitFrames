--- UnitFrames/Engine/Elements/MSUF_UF_Text_Runtime.lua
--- Runtime dispatcher for unitframe text slots.

local _, MSUF = ...
local Text = MSUF and MSUF.UFText
local UF = MSUF and MSUF.UF
if not (Text and UF) then return end

-- Bind mandatory factories once; report both the consumer and received shape.
local function RequireFactory(key)
  local factories = MSUF.UFModuleFactories
  local factory = factories[key]
  local kind = type(factory)
  assert(kind == "function", "Elements/MSUF_UF_Text_Runtime.lua: required UF provider " .. key .. " (expected function, got " .. kind .. ")")
  return factory
end

local UnitHealth = Text.UnitHealth
local UnitHealthMax = Text.UnitHealthMax
local UnitHealthMissing = UnitHealthMissing
local UnitGetTotalAbsorbs = Text.UnitGetTotalAbsorbs
local ABSORB_HEALTH_MODE_BASE = Text.ABSORB_HEALTH_MODE_BASE or {}
local DISPATCH_KEY = Text.DISPATCH_KEY
local UnitPower = Text.UnitPower
local UnitPowerMax = Text.UnitPowerMax
local UnitPowerType = Text.UnitPowerType
local ResolveDisplayedPowerIdentity = Text.ResolveDisplayedPowerIdentity

local UnitName = Text.UnitName

local C_Timer = C_Timer
local PowerColor = Text.PowerColor
local SetShownCached = Text.SetShownCached
local SetTextCached = Text.SetTextCached
local ApplyNameTextColor = Text.ApplyNameTextColor
local NPCTypeTextColorEnabled = Text.NPCTypeTextColorEnabled
local ApplyInlineTextColor = Text.ApplyInlineTextColor
local SetPowerTextColor = Text.SetPowerTextColor
local UpdateHealthTextColor = Text.UpdateHealthTextColor
local HealthPercent = Text.HealthPercent
local HealthPercentAvailable = Text.UnitHealthPercent ~= nil and Text.SCALE_100 ~= nil
local PowerPercent = Text.PowerPercent
local PowerPercentAvailable = Text.UnitPowerPercent ~= nil
local floor = Text.floor or math.floor
-- Read per dispatch (DirtyTextFrameState, the percent cache key, the legacy
-- name truncator's per-byte walk); keep them off the global table.
local type = type
local tonumber = tonumber
local string_byte = string.byte
local string_sub = string.sub
local Secrets = MSUF.Secrets or {}
local nativeSecrets = issecretvalue ~= nil
local issecretvalue = issecretvalue
local UnitMissing = Secrets.UnitMissing

local ReadConnectedCached = UF.ReadConnectedCached
local ReadDeadCached = UF.ReadDeadCached
local UpdateTextSlots = Text.UpdateTextSlots
local UpdateTextSlotsPlain = Text.UpdateTextSlotsPlain or UpdateTextSlots
local UpdateTextSlotsSecret = Text.UpdateTextSlotsSecret or UpdateTextSlots
local ResolveHealthTextModes = Text.ResolveHealthTextModes
local AnchorInlineToName = Text.AnchorInlineToName
local RefreshNameCenterClipFit = Text.RefreshNameCenterClipFit
local EMPTY_EVENTS = Text.EMPTY_EVENTS
local POWER_EVENTS = Text.POWER_EVENTS
local POWER_EVENTS_FREQUENT = Text.POWER_EVENTS_FREQUENT
-- Event lists the text elements hand to the route compiler (GetEvents, cold).
-- One table instead of 33 file-scope locals; identities are stable, so the
-- compiler's event-list interning sees the same tables as before.
local EventLists = {
  POWER_TEXT_MAX_EVENTS = { "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" },
  POWER_TEXT_VALUE_META_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" },
  POWER_TEXT_VALUE_META_EVENTS_FREQUENT = { "UNIT_POWER_FREQUENT", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" },
  GROUP_LIFECYCLE_EVENTS = { "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE" },
  NAME_EVENTS = { "UNIT_NAME_UPDATE" },
  NAME_COLOR_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED" },
  NAME_STATUS_COLOR_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_CLASSIFICATION_CHANGED" },
  NAME_STATUS_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_FLAGS", "UNIT_CONNECTION" },
  NAME_STATUS_PLAYER_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_FLAGS" },
  HEALTH_TEXT_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION" },
  HEALTH_TEXT_PLAYER_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" },
  HEALTH_TEXT_VALUE_EVENTS = { "UNIT_HEALTH", "UNIT_CONNECTION" },
  HEALTH_TEXT_VALUE_PLAYER_EVENTS = { "UNIT_HEALTH" },
  HEALTH_TEXT_MAX_EVENTS = { "UNIT_MAXHEALTH" },
  HEALTH_TEXT_CLASS_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_NAME_UPDATE" },
  HEALTH_TEXT_CLASS_VALUE_EVENTS = { "UNIT_HEALTH", "UNIT_CONNECTION", "UNIT_NAME_UPDATE" },
  HEALTH_TEXT_CLASS_MAX_EVENTS = { "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE" },
  ABSORB_TEXT_EVENTS = { "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_CONNECTION" },
  ABSORB_TEXT_PLAYER_EVENTS = { "UNIT_ABSORB_AMOUNT_CHANGED" },
  ABSORB_TEXT_CLASS_EVENTS = { "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_CONNECTION", "UNIT_NAME_UPDATE" },
  HEALTH_TEXT_EVENTS_ABSORB = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_PLAYER_EVENTS_ABSORB = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_VALUE_EVENTS_ABSORB = { "UNIT_HEALTH", "UNIT_CONNECTION", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_VALUE_PLAYER_EVENTS_ABSORB = { "UNIT_HEALTH", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_MAX_EVENTS_ABSORB = { "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_MAX_PLAYER_EVENTS_ABSORB = { "UNIT_MAXHEALTH", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_CLASS_EVENTS_ABSORB = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_NAME_UPDATE", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_CLASS_VALUE_EVENTS_ABSORB = { "UNIT_HEALTH", "UNIT_CONNECTION", "UNIT_NAME_UPDATE", "UNIT_ABSORB_AMOUNT_CHANGED" },
  HEALTH_TEXT_CLASS_MAX_EVENTS_ABSORB = { "UNIT_MAXHEALTH", "UNIT_CONNECTION", "UNIT_NAME_UPDATE", "UNIT_ABSORB_AMOUNT_CHANGED" },
  INLINE_TARGET_EVENTS = { "UNIT_TARGET" },
  INLINE_NAME_UNITLESS_EVENTS = { "UNIT_NAME_UPDATE" },
  INLINE_COLOR_UNITLESS_EVENTS = { "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_CLASSIFICATION_CHANGED" },
}
EventLists.NAME_STATUS_COLD_EVENTS = EventLists.NAME_STATUS_EVENTS
local POWER_IDENTITY_EVENTS = {
  MSUF_DEPENDENT_TARGET_POLL = true,
  PARTY_MEMBER_ENABLE = true,
  PARTY_MEMBER_DISABLE = true,
  MSUF_UNIT_IDENTITY = true,
  MSUF_UNIT_IDENTITY_FAST = true,
  MSUF_UNIT_IDENTITY_SOFT = true,
  MSUF_UNIT_IDENTITY_SOFT_FAST = true,
  MSUF_GF_UNIT_IDENTITY = true,
  MSUF_GF_UNIT_STRUCTURE = true,
  -- Single-unit frames never see the synthetic MSUF_UNIT_IDENTITY reasons:
  PLAYER_ENTERING_WORLD = true,
  PLAYER_TARGET_CHANGED = true,
  PLAYER_FOCUS_CHANGED = true,
  UNIT_PET = true,
  UNIT_TARGET = true,
  INSTANCE_ENCOUNTER_ENGAGE_UNIT = true,
  -- Arena slots rebind to another opponent under the same token (every Solo
  -- Shuffle round); the lifecycle handler forwards the raw event name.
  ARENA_OPPONENT_UPDATE = true,
  MSUF_DEPENDENT_IDENTITY = true,
  -- A hidden frame drops its power events, single and group frames alike.
  MSUF_UF_ONSHOW = true,
  MSUF_GF_ONSHOW = true,
  -- The displayed resource itself changed. A frame with a power bar re-seeds
  -- from the bar payload here, but a text-only frame is handed no metadata at
  -- all, so without these it would keep painting the previous resource.
  UNIT_DISPLAYPOWER = true,
  UNIT_POWER_BAR_SHOW = true,
  UNIT_POWER_BAR_HIDE = true,
}

local POWER_TEXT_COLOR_EVENTS = {
  UNIT_DISPLAYPOWER = true,
  MSUF_APPLY = true,
  MSUF_FORCE_UPDATE = true,
  MSUF_POWER_LAYOUT = true,
  MSUF_POWER_TEXT_COLORS = true,
}

-- Match oUF's 250 ms text cadence with one shared, combat-window ticker. The
-- queue retains frames only; restricted event payloads are always reread when
-- the batch drains, while latest plain values already owned by a bar may be
-- reused.
local function DirtyTextFrameVisible(frame)
  return UF.FrameVisibleForEvent(frame)
end

local CancelDirtyTextFrame, DirtyTextFrameState, MarkGroupHealthTextDirty, MarkHealthTextDirty, MarkPowerTextDirty, TEXT_DIRTY_HEALTH,
  TEXT_DIRTY_POWER, BindTextDrain
local UpdateHealthTextValues
local UpdatePowerTextValues
CancelDirtyTextFrame, DirtyTextFrameState, MarkGroupHealthTextDirty, MarkHealthTextDirty, MarkPowerTextDirty, TEXT_DIRTY_HEALTH,
  TEXT_DIRTY_POWER, BindTextDrain = RequireFactory("TextDrain")(
  C_Timer, HealthPercent, HealthPercentAvailable, UF, nil, nil, issecretvalue, type, DirtyTextFrameVisible
)

local function MissingHealthFromValues(hp, hpMax, compatibility)
  -- Missing health is derived from API values that may become secret. Return nil in that case
  -- so callers can keep the previous safe display instead of doing math on protected values.
  if issecretvalue(hp) == true or issecretvalue(hpMax) == true then
    return nil
  end
  if not (type(hp) == "number" and hp == hp and (hp - hp) == 0
    and type(hpMax) == "number" and hpMax == hpMax and (hpMax - hpMax) == 0) then
    -- Return-value group previews retain their unbounded numeric input policy.
    if compatibility == "GROUP" then return hpMax - hp end
    return nil
  end
  local missing = hpMax - hp
  return missing > 0 and missing or 0
end
Text.MissingHealthFromValues = MissingHealthFromValues

local function ReadMissingHealth(unit, hp, hpMax)
  local missing = MissingHealthFromValues(hp, hpMax)
  if missing ~= nil then return missing end
  if UnitHealthMissing then return UnitHealthMissing(unit, true) end
  return nil
end

local function PercentCacheKeyFromValue(pct, decimals)
  if type(pct) ~= "number" then
    return pct or false
  end
  if pct ~= pct or (pct - pct) ~= 0 then return false end
  -- Slot compilation already normalized the precision to zero or one.
  if decimals == 1 then
    return floor(pct * 10 + 0.5)
  end
  -- The zero-decimal writers use Lua's %d conversion, which truncates toward
  -- zero. The dedupe key must use the same quantization or a 49.6 -> 50.0
  -- transition can be skipped while the FontString still displays 49.
  return pct >= 0 and floor(pct) or -floor(-pct)
end

-- Call only with this delivery's already classified public pair.
local function PercentFromPlainValues(cur, maxValue, compatibility)
  if type(cur) == "number" and cur == cur and (cur - cur) == 0
    and type(maxValue) == "number" and maxValue == maxValue and (maxValue - maxValue) == 0 and maxValue > 0 then
    return (cur / maxValue) * 100
  end
  if compatibility == "GROUP" and maxValue > 0 then return (cur / maxValue) * 100 end
  return nil
end
function Text.PercentFromValues(cur, maxValue, compatibility)
  if issecretvalue(cur) == true or issecretvalue(maxValue) == true then return nil end
  return PercentFromPlainValues(cur, maxValue, compatibility)
end

local function ConsumeDispatchPercent(rt, valueKey, readyKey)
  if rt and rt[readyKey] == true then
    local pct = rt[valueKey]
    rt[valueKey] = nil
    rt[readyKey] = nil
    return pct, true
  end
  return nil, false
end

local function ClearGFHotHealthKeys(rt)
  if not rt then return end
  rt._msufGFHotHealthHP = nil
  rt._msufGFHotHealthMax = nil
  rt._msufGFHotHealthPercent = nil
  rt._msufGFHotHealthMissing = nil
end

local function ClearGFHotPowerKeys(rt)
  if not rt then return end
  rt._msufGFHotPower = nil
  rt._msufGFHotPowerMax = nil
  rt._msufGFHotPowerPercent = nil
end

-- The group reader classifies each input before choosing the cache key.
-- Carry the flags only to this synchronous write, never across a reread.
local function WriteGFHotSlot(slot, cur, maxValue, pct, pctKnown, rt, curSecret, maxSecret, pctSecret, missingSecret)
  if curSecret or maxSecret or pctSecret or missingSecret then
    local writer = slot.secretWriter or slot.writer
    if writer then writer(slot, cur, maxValue, pct, true, rt, curSecret, maxSecret, pctSecret) end
  else
    local writer = slot.plainWriter or slot.writer
    if writer then writer(slot, cur, maxValue, pct, pctKnown, rt) end
  end
end

local function GFHotHealthNeedsUpdate(rt, unit, hp, hpMax, secret, partial)
  local pct, pctKnown, pctSecret = nil, false, false
  local missing, keyMissing, keyPercent = nil, false, false
  if not secret and rt.healthNeedsMissing == true then
    missing = ReadMissingHealth(unit, hp, hpMax)
    if issecretvalue(missing) == true then
      ClearGFHotHealthKeys(rt)
      return true, nil, false, false, missing, true
    end
    keyMissing = missing or false
  end
  if rt.healthNeedsPercent == true then
    if partial then
      pct, pctKnown = ConsumeDispatchPercent(rt, "_dispatchHealthPercent", "_dispatchHealthPercentReady")
    elseif not secret then
      pct = PercentFromPlainValues(hp, hpMax)
      pctKnown = pct ~= nil
    end
    if not pctKnown then pct = HealthPercent(unit) end
    if partial or not pctKnown then
      pctSecret = issecretvalue(pct) == true
      pctKnown = pctKnown or pctSecret or pct ~= nil
    end
    if not pctSecret and not secret then keyPercent = PercentCacheKeyFromValue(pct, rt.healthPercentDecimals) end
  end
  if secret or pctSecret or (rt.healthNeedsPercent and keyPercent == false) then
    ClearGFHotHealthKeys(rt)
    return true, pct, pctKnown, pctSecret, missing
  end
  local keyHP = rt.healthNeedsCurrent == true and hp or false
  local keyMax = rt.healthNeedsMax == true and hpMax or false
  if rt._msufGFHotHealthHP == keyHP and rt._msufGFHotHealthMax == keyMax
    and rt._msufGFHotHealthPercent == keyPercent and rt._msufGFHotHealthMissing == keyMissing then
    return false
  end
  rt._msufGFHotHealthHP, rt._msufGFHotHealthMax = keyHP, keyMax
  rt._msufGFHotHealthPercent, rt._msufGFHotHealthMissing = keyPercent, keyMissing
  return true, pct, pctKnown, false, missing
end

local function GFHotPowerNeedsUpdate(rt, unit, power, powerMax, secret, partial)
  local pct, pctKnown, pctSecret = nil, false, false
  local keyPercent = false
  if rt.powerNeedsPercent == true then
    if partial then
      pct, pctKnown = ConsumeDispatchPercent(rt, "_dispatchPowerPercent", "_dispatchPowerPercentReady")
    elseif not secret then
      pct = PercentFromPlainValues(power, powerMax)
      pctKnown = pct ~= nil
    end
    if not pctKnown then pct = PowerPercent(unit) end
    if partial or not pctKnown then
      pctSecret = issecretvalue(pct) == true
      pctKnown = pctKnown or pctSecret or pct ~= nil
    end
    if not pctSecret and not secret then keyPercent = PercentCacheKeyFromValue(pct, 0) end
  end
  if secret or pctSecret or (rt.powerNeedsPercent and keyPercent == false) then
    ClearGFHotPowerKeys(rt)
    return true, pct, pctKnown, pctSecret
  end
  local keyPower = rt.powerNeedsCurrent == true and power or false
  local keyMax = rt.powerNeedsMax == true and powerMax or false
  if rt._msufGFHotPower == keyPower and rt._msufGFHotPowerMax == keyMax
    and rt._msufGFHotPowerPercent == keyPercent then
    return false
  end
  rt._msufGFHotPower, rt._msufGFHotPowerMax, rt._msufGFHotPowerPercent = keyPower, keyMax, keyPercent
  return true, pct, pctKnown, false
end

local function RegionShown(region)
  if not region then
    return false
  end
  if region._msufShown ~= nil then
    return region._msufShown == true
  end
  return region.IsShown and region:IsShown() or false
end

local function PaintPowerLabels(frame, id, token)
  local rt = frame._msufTextRuntime
  local labels = rt and rt.powerLabels
  if not labels then return end
  for fs, short in pairs(labels) do
    Text.SetTextCached(fs, Text.PowerLabel(id, token, short))
  end
end

Text.PaintPowerLabels = PaintPowerLabels

-- Sample scenes paint their own identity. The group text layer can blank every string without recompiling.
function Text.PaintSampleLabels(frame, rt, id, token)
  if rt.sampleLabelsHidden then
    if rt.previewCaptions then
      for fs, caption in pairs(rt.previewCaptions) do Text.SetTextCached(fs, caption) end
    end
    rt.sampleLabelsHidden = nil
    rt.sampleLabelType, rt.sampleLabelToken = nil, nil
  end
  if rt.powerLabels and (rt.sampleLabelType ~= id or rt.sampleLabelToken ~= token) then
    PaintPowerLabels(frame, id, token)
    rt.sampleLabelType, rt.sampleLabelToken = id, token
  end
end

local function StorePowerIdentity(frame, cacheUnit, powerType, powerToken, displayMana, changed)
  frame._msufTextPowerType = powerType
  frame._msufTextPowerToken = powerToken
  frame._msufTextPowerTypeKnown = true
  frame._msufTextPowerTypeUnit = cacheUnit
  frame._msufTextPowerDisplayMana = displayMana
  if changed then PaintPowerLabels(frame, powerType, powerToken) end
  return changed
end

-- hot path: kept whole (perf rule)
local function RefreshCachedPowerType(frame, unit)
  -- Power type changes less often than power values. Cache token/type per frame so frequent
  -- UNIT_POWER_UPDATE events do not repeatedly ask the client for display metadata.
  local cacheUnit = unit
  local powerType, powerToken, displayMana
  if unit == "player" and ResolveDisplayedPowerIdentity then
    powerType, powerToken, displayMana = ResolveDisplayedPowerIdentity(unit)
  end
  displayMana = displayMana == true
  if not displayMana and not UnitPowerType then
    frame._msufTextPowerType = nil
    frame._msufTextPowerToken = nil
    frame._msufTextPowerTypeKnown = true
    frame._msufTextPowerTypeUnit = cacheUnit
    frame._msufTextPowerDisplayMana = false
    return false
  end
  if not displayMana then
    powerType, powerToken = UnitPowerType(unit)
  end
  if issecretvalue(powerType) == true then powerType = nil end
  if issecretvalue(powerToken) == true then powerToken = nil end
  local oldUnit = frame._msufTextPowerTypeUnit
  local sameUnit = cacheUnit ~= nil and oldUnit == cacheUnit
  local sameDisplayMana = frame._msufTextPowerDisplayMana == displayMana
  if powerType == nil
    and powerToken == nil
    and frame._msufTextPowerTypeKnown == true
    and sameUnit
    and sameDisplayMana
    and not (frame._msufTextRuntime and frame._msufTextRuntime.powerLabels) then
    return false
  end
  local changed = powerType ~= frame._msufTextPowerType
    or powerToken ~= frame._msufTextPowerToken
    or not sameUnit
    or not sameDisplayMana
  return StorePowerIdentity(frame, cacheUnit, powerType, powerToken, displayMana, changed)
end

-- hot path: kept whole (perf rule)
local function SeedCachedPowerType(frame, unit, powerType, powerToken)
  if not frame then
    return false
  end
  if issecretvalue(powerType) == true or issecretvalue(powerToken) == true then
    return false
  end
  if powerType == nil and powerToken == nil then
    return false
  end
  local cacheUnit = unit
  local sameUnit = cacheUnit ~= nil and frame._msufTextPowerTypeUnit == cacheUnit
  local displayMana = false
  if unit == "player" and ResolveDisplayedPowerIdentity then
    local _, _, resolvedDisplayMana = ResolveDisplayedPowerIdentity(unit)
    displayMana = resolvedDisplayMana == true
  end
  local changed = frame._msufTextPowerTypeKnown ~= true
    or not sameUnit
    or frame._msufTextPowerDisplayMana ~= displayMana
    or powerType ~= frame._msufTextPowerType
    or powerToken ~= frame._msufTextPowerToken
  if not changed then return false end
  return StorePowerIdentity(frame, cacheUnit, powerType, powerToken, displayMana, changed)
end

local function SeedCachedPowerMax(frame, unit, powerMax, powerMaxSecret)
  if not frame then
    return false
  end
  if powerMaxSecret == true then
    frame._msufTextPowerMax = nil
    frame._msufTextPowerMaxUnit = nil
    return false
  end
  if powerMax == nil then
    return false
  end
  frame._msufTextPowerMax = powerMax
  frame._msufTextPowerMaxUnit = unit
  return true
end

local function ReadPowerValuesPlain(frame, unit, event, needPower, needMax, powerTick)
  local powerType
  if frame._msufTextPowerNeedsType == true then
    powerType = frame._msufTextPowerType
    local displayMana = false
    if unit == "player" and ResolveDisplayedPowerIdentity then
      local _, _, resolvedDisplayMana = ResolveDisplayedPowerIdentity(unit)
      displayMana = resolvedDisplayMana == true
    end
    local typeUnit = frame._msufTextPowerTypeUnit
    local typeUnitMatches = typeUnit == unit
    if frame._msufTextPowerTypeKnown ~= true
      or not typeUnitMatches
      or frame._msufTextPowerDisplayMana ~= displayMana
      or (not powerTick
        and (POWER_IDENTITY_EVENTS[event] == true
          or event == "UNIT_DISPLAYPOWER"
          or event == "UNIT_POWER_BAR_SHOW"
          or event == "UNIT_POWER_BAR_HIDE"
          or event == "MSUF_APPLY"
          or event == "MSUF_FORCE_UPDATE")) then
      if RefreshCachedPowerType(frame, unit) then
        -- A cached maximum belongs to the resolved resource identity too. Drop
        -- it only on the rare identity transition; steady value ticks retain
        -- the existing one-read max cache.
        frame._msufTextPowerMax = nil
        frame._msufTextPowerMaxUnit = nil
      end
      powerType = frame._msufTextPowerType
    end
  end

  local power
  if needPower ~= false then
    if powerType ~= nil then
      power = UnitPower(unit, powerType)
    else
      power = UnitPower(unit)
    end
  end

  local maxPower = frame._msufTextPowerMax
  if issecretvalue(maxPower) == true then
    maxPower = nil
    frame._msufTextPowerMax = nil
    frame._msufTextPowerMaxUnit = nil
  end
  if needMax ~= false then
    local cacheUnit = unit
    local maxUnit = frame._msufTextPowerMaxUnit
    local maxUnitMatches = cacheUnit ~= nil
      and maxUnit == cacheUnit
    if maxPower == nil
      or not maxUnitMatches
      or (not powerTick
        and (POWER_IDENTITY_EVENTS[event] == true
          or event == "UNIT_MAXPOWER"
          or event == "UNIT_DISPLAYPOWER"
          or event == "UNIT_POWER_BAR_SHOW"
          or event == "UNIT_POWER_BAR_HIDE"
          or event == "MSUF_APPLY"
          or event == "MSUF_FORCE_UPDATE")) then
      if powerType ~= nil then
        maxPower = UnitPowerMax(unit, powerType)
      else
        maxPower = UnitPowerMax(unit)
      end
      if issecretvalue(maxPower) == true then
        frame._msufTextPowerMax = nil
        frame._msufTextPowerMaxUnit = nil
      else
        if maxPower == nil then maxPower = 1 end
        frame._msufTextPowerMax = maxPower
        frame._msufTextPowerMaxUnit = cacheUnit
      end
    end
  else
    maxPower = nil
  end

  if needPower ~= false and issecretvalue(power) ~= true and power == nil then power = 0 end
  return power, maxPower
end

local function ReadHealthValuesCached(frame, unit)
  local bar = frame and (frame.hpBar or frame.Health)
  if not bar then
    return nil, nil
  end
  local cacheUnit = unit
  local hpUnit = bar._msufHealthValueUnit
  local maxUnit = bar._msufHealthMaxUnit
  local hp
  if cacheUnit ~= nil and hpUnit == cacheUnit then hp = bar._msufHealthValue end
  local hpMax
  if bar._msufHealthMaxReady == true
    and cacheUnit ~= nil
    and maxUnit == cacheUnit then
    hpMax = bar._msufHealthMax
  end
  return hp, hpMax
end

local function SeedCachedHealthMax(frame, unit, hpMax, secret)
  if not frame or (not secret and hpMax == nil) then return end
  frame._msufTextHealthMax = hpMax
  frame._msufTextHealthMaxUnit = unit
  frame._msufTextHealthMaxReady = true
end

local function ReadHealthMaxCached(frame, unit, event)
  local sameUnit = frame and unit ~= nil and frame._msufTextHealthMaxUnit == unit
  if not frame or frame._msufTextHealthMaxReady ~= true or not sameUnit or event ~= "UNIT_HEALTH" then
    local hpMax = UnitHealthMax(unit)
    local secret = issecretvalue(hpMax) == true
    SeedCachedHealthMax(frame, unit, hpMax, secret)
    return hpMax, secret
  end
  -- This may be a secret value. It is an opaque native payload owned by the
  -- last UNIT_MAXHEALTH/identity refresh and must not be inspected here.
  local hpMax = frame._msufTextHealthMax
  return hpMax, issecretvalue(hpMax) == true
end

local function UpdateRuntimeHealthTextColor(frame, rt, unit, hp, hpMax, pct, pctReady)
  if not (rt and rt.healthColorByHealth == true and UpdateHealthTextColor) then return end
  local hpMissing = issecretvalue(hp) ~= true and hp == nil
  local maxMissing = issecretvalue(hpMax) ~= true and hpMax == nil
  if (hpMissing or maxMissing) and pctReady == true then
    hp, hpMax = pct, 100
  end
  UpdateHealthTextColor(frame, rt, unit, hp, hpMax)
end

local BuildTextName = RequireFactory("TextName")
local ReadDisplayName = UnitName
local displayNameResolverUsesFrame = false

function Text.SetDisplayNameResolver(resolver)
  if type(resolver) == "function" then
    ReadDisplayName = resolver
    displayNameResolverUsesFrame = true
  else
    ReadDisplayName = UnitName
    displayNameResolverUsesFrame = false
  end
end

-- The name the engine frames show (character-name and nickname resolvers
-- included), for name surfaces outside the engine such as the extra group blocks.
function Text.ReadDisplayName(unit)
  return ReadDisplayName(unit)
end

if type(Text._pendingDisplayNameResolver) == "function" then
  Text.SetDisplayNameResolver(Text._pendingDisplayNameResolver)
  Text._pendingDisplayNameResolver = nil
end

local SetNameTextCached, TruncateName = BuildTextName(
  ApplyNameTextColor, RefreshNameCenterClipFit, RegionShown, SetTextCached, Text, floor, issecretvalue, string_byte, string_sub, tonumber
)

local function HideInline(frame)
  SetShownCached(frame.totInlineSep, false)
  SetShownCached(frame.totInlineText, false)
  SetShownCached(frame._msufInlineDotsFS, false)
  if AnchorInlineToName then AnchorInlineToName(frame, false) end
  frame._msufInlineRaw, frame._msufInlineText, frame._msufInlineStamp = nil, nil, nil
end

local function SetInlineName(frame, name)
  SetTextCached(frame.totInlineText, name)
  if frame._msufDirectInlineRight then
    SetTextCached(frame._msufInlineRightGlyph, name)
  end
  if AnchorInlineToName then AnchorInlineToName(frame) end
  SetShownCached(frame.totInlineSep, true)
  SetShownCached(frame.totInlineText, true)
  if frame._msufInlineActiveDots then SetShownCached(frame._msufInlineActiveDots, true) end
end

function Text.UpdateInline(frame, event, unit)
  local rt = frame and frame._msufTextRuntime
  local inline = rt and rt.inlineToT
  if frame and frame.IsShown and not frame:IsShown() then return end
  if not inline then
    if frame and (frame.totInlineSep or frame.totInlineText) then
      HideInline(frame)
    end
    return
  end

  local inlineUnit = inline.unit or "targettarget"
  if (event == "UNIT_NAME_UPDATE" or event == "UNIT_CLASSIFICATION_CHANGED") and unit and unit ~= inlineUnit then
    return
  end
  if not (frame.totInlineSep and frame.totInlineText) then
    return
  end

  if UnitMissing(inlineUnit) then
    HideInline(frame)
    return
  end

  local stamp = inline.stamp
  if frame._msufInlineStamp ~= stamp then
    SetTextCached(frame.totInlineSep, inline.separator)
    frame._msufInlineStamp = stamp
  end
  local name
  if displayNameResolverUsesFrame then
    name = ReadDisplayName(inlineUnit, frame)
  else
    name = ReadDisplayName(inlineUnit)
  end
  if inline.nameFormat then
    name = Text.FormatName(frame.totInlineText, name, inline.nameFormat,
      inline.nameFormatMax, inline.nameFormatDots, inline.nameShortenSide)
  end
  SetInlineName(frame, name)
  ApplyInlineTextColor(frame, inlineUnit, inline)
end

--- The class or NPC colour a draft profile gives a sample name; nil leaves it to the live rule.
local function DraftNameColor(frame, profile, class, npcUnit, classNames, npcNames, npcClassNames, key)
  if class and ((npcUnit and npcClassNames) or (not npcUnit and classNames)) then
    return UF.Config.ResolveClassColor(profile, class)
  elseif npcUnit and (npcNames or npcClassNames) then
    return UF.Config.ResolveNPCColor(profile, Text.UnitNPCKind(frame, npcUnit, frame.MSUFSpec, true, key))
  end
end

local function DraftInlineColor(frame, profile, inline)
  local mode, state = inline.colorMode, frame._msufUnitState
  local classNames, npcNames, npcClassNames = inline.targetNameClassColor, inline.targetNameNpcColor, inline.targetNameNpcClassColor
  local npcTint = inline.targetNameNpcTint
  if mode == "DEFAULT" or (mode == "TOT_NAME" and inline.totNameColorR ~= nil) then
    return nil
  elseif mode == "TOT_NAME" then
    classNames, npcNames, npcClassNames = inline.totNameClassColor, inline.totNameNpcColor, inline.totNameNpcClassColor
    npcTint = inline.totNameNpcTint
  elseif mode == "NPC" then
    classNames, npcNames, npcClassNames, npcTint = false, true, false, nil
  end
  -- An NPC tint is compiled from the draft already, the live rule returns it.
  if npcTint and not state.isPlayer then return nil end
  return DraftNameColor(frame, profile, state.classToken, not state.isPlayer and state.unit or nil,
    classNames, npcNames, npcClassNames, mode ~= "TARGET_NAME" and "targettarget" or nil)
end

--- Scene form: the inline target-of-target text from a sample name, coloured by the live rule from the open paint window.
function Text.PaintSampleInline(frame, name, profile)
  local rt = frame and frame._msufTextRuntime
  local inline = rt and rt.inlineToT
  if not (inline and frame.totInlineSep and frame.totInlineText) then return end
  if type(name) ~= "string" or name == "" then
    HideInline(frame)
    return
  end
  SetTextCached(frame.totInlineSep, inline.separator)
  frame._msufInlineStamp = inline.stamp
  if inline.nameFormat then
    name = Text.FormatName(frame.totInlineText, name, inline.nameFormat,
      inline.nameFormatMax, inline.nameFormatDots, inline.nameShortenSide)
  end
  SetInlineName(frame, name)
  if profile then
    local r, g, b = DraftInlineColor(frame, profile, inline)
    if r then
      Text.SetInlineTextColor(frame, r, g, b, frame.MSUFSpec.textColor.a)
      return
    end
  end
  ApplyInlineTextColor(frame, frame.MSUFUnitKey, inline)
end

-- The older shortening dots are a region of their own: they go and come back with the name.
local function SetNameShown(frame, shown)
  if frame._msufArenaPrepLabel then return end
  frame.nameText._msufShown = nil
  SetShownCached(frame.nameText, shown)
  local dots = frame._msufNameDotsFS
  if dots and dots._msufShown == not shown then SetShownCached(dots, shown) end
end

function Text.UpdateName(frame, event, unit)
  local frameUnit = frame and frame.MSUFUnitKey
  unit = unit or frameUnit
  if frameUnit and unit ~= frameUnit then
    Text.UpdateInline(frame, event, unit)
    return
  end
  local rt = frame and frame._msufTextRuntime
  if not (frame and frame.nameText) then
    return
  end
  -- Missing-unit and configured-hidden names share one original cleanup.
  if not (not frameUnit or frameUnit == "") then
    unit = frameUnit
    local previewName = frame._msufPreviewNameText
    if type(previewName) == "string" and previewName ~= "" then
      frame._msufNameStatusUnit = nil
      frame._msufNameStatusHidden = nil
      SetNameShown(frame, true)
      if rt and rt.nameLegacyTruncation == true then
        previewName = rt.nameFormatter(previewName, rt.nameLegacyShortenMax, rt.nameLegacyShortenDots,
            rt.nameShortenSide, frame, rt.nameFormat)
      end
      SetNameTextCached(frame, previewName)
      frame._msufNameTextUnit = unit
      Text.UpdateNameColor(frame, event, unit)
      return
    end
    if not (rt and rt.showName == false) then
      if rt and rt.hideNameOnDeadOffline == true then
        local connected, connectedKnown = ReadConnectedCached(frame, unit)
        local hidden = false
        if connectedKnown == true and connected == false then
          hidden = true
        else
          local dead, deadKnown = ReadDeadCached(frame, unit)
          if deadKnown == true and dead == true then
            hidden = true
          end
        end
        local statusUnchanged = frame._msufNameStatusUnit == unit
          and frame._msufNameStatusHidden == hidden
        if statusUnchanged then
          if event == "UNIT_HEALTH" then
            return
          elseif event == "UNIT_CONNECTION" or event == "UNIT_FLAGS" then
            if hidden then
              if frame.nameText._msufShown == false then
                return
              end
            elseif frame.nameText._msufShown == true then
              return
            end
          end
        end
        frame._msufNameStatusUnit = unit
        frame._msufNameStatusHidden = hidden
        if hidden then
          frame._msufNameTextUnit = nil
          SetNameTextCached(frame, "")
          SetNameShown(frame, false)
          return
        end
      else
        frame._msufNameStatusUnit = nil
        frame._msufNameStatusHidden = nil
      end
      SetNameShown(frame, true)
      if frame._msufNameTextUnit == unit
        and frame.nameText._msufShown == true
        and (event == "UNIT_CONNECTION"
          or event == "UNIT_FLAGS"
          or event == "UNIT_FACTION"
          or event == "UNIT_CLASSIFICATION_CHANGED") then
        Text.UpdateNameColor(frame, event, unit)
        return
      end
      local displayName
      if displayNameResolverUsesFrame then
        displayName = ReadDisplayName(unit, frame)
      else
        displayName = ReadDisplayName(unit)
      end
      if rt and rt.nameLegacyTruncation == true then
        displayName = rt.nameFormatter(displayName, rt.nameLegacyShortenMax, rt.nameLegacyShortenDots,
            rt.nameShortenSide, frame, rt.nameFormat)
      end
      SetNameTextCached(frame, displayName)
      frame._msufNameTextUnit = unit
      Text.UpdateNameColor(frame, event, unit)
      return
    end
  end
  frame._msufNameStatusUnit = nil
  frame._msufNameStatusHidden = nil
  frame._msufNameTextUnit = nil
  SetNameTextCached(frame, "")
  SetNameShown(frame, false)
end

--- Only NPC samples need the scene unit to resolve the cached reaction or creature type.
function Text.PaintSampleName(frame, previewName, profile, class, npcUnit)
  local nameText = frame.nameText
  if not nameText then return end
  local rt = frame._msufTextRuntime
  frame._msufPreviewNameText = previewName
  frame._msufNameStatusUnit = nil
  frame._msufNameStatusHidden = nil
  frame._msufNameTextUnit = nil
  SetNameShown(frame, true)
  if rt and rt.nameLegacyTruncation == true then
    previewName = rt.nameFormatter(previewName, rt.nameLegacyShortenMax, rt.nameLegacyShortenDots,
            rt.nameShortenSide, frame, rt.nameFormat)
  end
  SetNameTextCached(frame, previewName)
  if profile then
    local spec = frame.MSUFSpec
    local text = spec.text
    local tint = npcUnit and text.nameNpcTint
    local r, g, b
    if tint then
      r, g, b = tint.r, tint.g, tint.b
    else
      r, g, b = DraftNameColor(frame, profile, class, npcUnit, text.nameClassColor,
        text.nameNpcColor or NPCTypeTextColorEnabled(text), text.nameNpcClassColor)
    end
    if r then
      Text.SetNameTextColor(frame, r, g, b, spec.textColor.a)
      return
    end
  end
  ApplyNameTextColor(frame, npcUnit)
end

-- hot path: kept whole (perf rule)
local function UpdateHealthRuntime(frame, event, unit, hp, hpMax)
  unit = unit or frame.MSUFUnitKey
  local rt = frame._msufTextRuntime
  if not rt or not rt.healthSlotCount or rt.healthSlotCount <= 0 then
    if rt and rt.healthHasLabel and rt.healthColorByHealth then
      -- A label has no value writer. Consume the same fresh bar sample as numeric text, or
      -- read the unit once at drain time on frames without a bar.
      if rt._dispatchHealthPercentReady == true then
        hp, hpMax = rt._dispatchHealthPercent, 100
        rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil
      else
        if not issecretvalue(hp) and hp == nil then hp = UnitHealth(unit) end
        if not issecretvalue(hpMax) and hpMax == nil then hpMax = UnitHealthMax(unit) end
      end
      UpdateHealthTextColor(frame, rt, unit, hp, hpMax)
    end
    return
  end

  local healthTick = event == "UNIT_HEALTH"
  local needsPercent = rt.healthNeedsPercent == true
  local needHPValue, needMaxValue = rt.healthNeedsCurrent == true, rt.healthNeedsMax == true
  local hpSecret, hpMaxSecret = issecretvalue(hp) == true, issecretvalue(hpMax) == true
  local colorNeedsPercent = rt.healthColorByHealth == true
    and ((not hpSecret and hp == nil) or (not hpMaxSecret and hpMax == nil))
  local pctOverride, pctOverrideSet
  if needsPercent or colorNeedsPercent then
    -- A fallback read or unit change also bypasses the percent-only writer.
    rt._msufGFHotHealthHP = nil
    pctOverrideSet = rt._dispatchHealthPercentReady == true
    if pctOverrideSet then
      pctOverride = rt._dispatchHealthPercent
      rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil
    end
  end
  if not healthTick or frame._msufTextHealthMaxReady ~= true or frame._msufTextHealthMaxUnit ~= unit then
    SeedCachedHealthMax(frame, unit, hpMax, hpMaxSecret)
  end
  -- Share the read path. Only replacements from the bar or the client need
  -- a new secret check, and none of these flags survive the current event.
  local hpMissing = needHPValue and not hpSecret and hp == nil
  local maxMissing = needMaxValue and not hpMaxSecret and hpMax == nil
  if hpMissing or maxMissing then
    local cachedHP, cachedMax = ReadHealthValuesCached(frame, unit)
    if hpMissing then
      hp = cachedHP
      hpSecret = issecretvalue(hp) == true
      if not hpSecret and hp == nil then
        hp = UnitHealth(unit)
        hpSecret = issecretvalue(hp) == true
      end
    end
    if maxMissing then
      hpMax = cachedMax
      hpMaxSecret = issecretvalue(hpMax) == true
      if not hpMaxSecret and hpMax == nil then
        hpMax, hpMaxSecret = ReadHealthMaxCached(frame, unit, event)
      end
    end
  end
  if rt.healthPlain == true then
    if rt.healthNeedsMissing == true then
      if healthTick and rt._dispatchHealthMissingReady == true then
        rt.healthMissing = rt._dispatchHealthMissing
      else
        rt.healthMissing = ReadMissingHealth(unit, hp, hpMax)
      end
    else
      rt.healthMissing = nil
    end
    rt._dispatchHealthMissingReady, rt._dispatchHealthMissing = nil, nil
    if hpMissing and not hpSecret and hp == nil then hp = 0 end
    if maxMissing and not hpMaxSecret and hpMax == nil then hpMax = 1 end
    local secretValues = nativeSecrets and (hpSecret or hpMaxSecret or issecretvalue(rt.healthMissing) == true)
    if not secretValues and (needsPercent or colorNeedsPercent) and pctOverrideSet ~= true then
      pctOverride = PercentFromPlainValues(hp, hpMax)
      pctOverrideSet = pctOverride ~= nil
      if pctOverrideSet ~= true and HealthPercentAvailable then
        pctOverride = HealthPercent(unit)
        pctOverrideSet = issecretvalue(pctOverride) == true or pctOverride ~= nil
      end
    end
    if secretValues or (nativeSecrets and pctOverrideSet == true and issecretvalue(pctOverride) == true) then
      rt._lastHealthTextHP, rt._lastHealthTextMax, rt._lastHealthTextMissing = nil, nil, nil
      rt._dispatchHealthTextHP, rt._dispatchHealthTextMax, rt._dispatchHealthTextMissing = nil, nil, nil
      UpdateTextSlotsSecret(rt.healthSlots, rt.healthValueSlotCount or rt.healthSlotCount, hp, hpMax, unit, HealthPercent, rt.healthNeedsPercent,
        rt, pctOverride, pctOverrideSet)
      return
    end
    local keyHP, keyMax = false, false
    local canCompareText = true
    local mode = rt.healthDispatchKeyMode or DISPATCH_KEY.NONE
    if mode == DISPATCH_KEY.CURRENT then
      keyHP = hp
    elseif mode == DISPATCH_KEY.MAX then
      keyMax = hpMax
    elseif mode == DISPATCH_KEY.CURRENT_MAX then
      keyHP, keyMax = hp, hpMax
    elseif mode == DISPATCH_KEY.PERCENT or mode == DISPATCH_KEY.PERCENT_MAX then
      if pctOverrideSet and issecretvalue(pctOverride) ~= true then
        keyHP = PercentCacheKeyFromValue(pctOverride, rt.healthPercentDecimals)
      else
        canCompareText = false
      end
      if keyHP == nil or keyHP == false then
        canCompareText = false
        keyHP = false
      end
      keyMax = canCompareText and mode == DISPATCH_KEY.PERCENT_MAX and hpMax or false
    end
    local valueRefreshEvent = healthTick or event == "UNIT_CONNECTION" or event == "UNIT_MAXHEALTH"
    if valueRefreshEvent
      and canCompareText
      and rt._lastHealthTextHP == keyHP
      and rt._lastHealthTextMax == keyMax
      and rt._lastHealthTextMissing == rt.healthMissing then
      return
    end
    if canCompareText then
      rt._lastHealthTextHP, rt._lastHealthTextMax, rt._lastHealthTextMissing = keyHP, keyMax, rt.healthMissing
    else
      rt._lastHealthTextHP, rt._lastHealthTextMax, rt._lastHealthTextMissing = nil, nil, nil
    end
    UpdateRuntimeHealthTextColor(frame, rt, unit, hp, hpMax, pctOverride, pctOverrideSet)
    UpdateTextSlotsPlain(rt.healthSlots, rt.healthValueSlotCount or rt.healthSlotCount, hp, hpMax, unit, HealthPercent, rt.healthNeedsPercent, rt,
      pctOverride, pctOverrideSet)
    return
  end

  rt._lastHpRaw, rt._lastHpMaxRaw = hp, hpMax
  if rt.healthNeedsMissing == true then
    rt.healthMissing = ReadMissingHealth(unit, hp, hpMax)
  else
    rt.healthMissing = nil
  end
  local pctSecret
  if (needsPercent or colorNeedsPercent) and pctOverrideSet ~= true then
    if not hpSecret and not hpMaxSecret then pctOverride = PercentFromPlainValues(hp, hpMax) end
    if pctOverride ~= nil then
      pctOverrideSet, pctSecret = true, false
    elseif HealthPercentAvailable then
      pctOverride = HealthPercent(unit)
      pctSecret = issecretvalue(pctOverride) == true
      pctOverrideSet = pctSecret or pctOverride ~= nil
    end
  end
  UpdateRuntimeHealthTextColor(frame, rt, unit, hp, hpMax, pctOverride, pctOverrideSet)
  UpdateTextSlotsSecret(rt.healthSlots, rt.healthValueSlotCount or rt.healthSlotCount, hp, hpMax, unit, HealthPercent, rt.healthNeedsPercent, rt,
    pctOverride, pctOverrideSet, hpSecret, hpMaxSecret, pctSecret)
end

local function UpdateAbsorbRuntime(frame, event, unit, skipCombinedRefresh, absorb, sampled)
  unit = unit or frame.MSUFUnitKey
  local rt = frame._msufTextRuntime
  if not rt then return end
  local count = rt.healthAbsorbSlotCount or 0
  local combinedCount = rt.healthCombinedAbsorbSlotCount or 0
  if count + combinedCount <= 0 then return end

  if sampled ~= true then
    if UnitGetTotalAbsorbs then absorb = UnitGetTotalAbsorbs(unit) else absorb = 0 end
  end
  local secret = nativeSecrets and issecretvalue(absorb) == true
  if not secret and rt._lastAbsorbTextValue == absorb then return end
  if secret then rt._lastAbsorbTextValue = nil else rt._lastAbsorbTextValue = absorb end
  rt.healthAbsorb = absorb
  if count > 0 then
    if secret then
      UpdateTextSlotsSecret(rt.healthAbsorbSlots, count, nil, nil, unit, nil, false, rt)
    else
      UpdateTextSlotsPlain(rt.healthAbsorbSlots, count, nil, nil, unit, nil, false, rt)
    end
  end
  if combinedCount > 0 and skipCombinedRefresh ~= true then
    rt._lastHealthTextHP = nil
    rt._lastHealthTextMax = nil
    rt._lastHealthTextMissing = nil
    UpdateHealthRuntime(frame, event, unit)
  elseif combinedCount <= 0 then
    rt.healthAbsorb = nil
  end
  if not skipCombinedRefresh then
    local mirror = frame._msufHealthTextMirror
    if mirror then mirror(frame) end
  end
end

-- Same delivery as Text.UpdateTextSlotsSecret for the power slots, inlined so each power event
-- pays no extra call; keep both in step.
local function WritePowerValueSlots(frame, event, unit, rt, power, powerMax, needsPercent,
  needPowerValue, needMaxValue, animate, powerMaxSecret, percentFn)
  local powerSecret = issecretvalue(power) == true
  -- powerMaxSecret was established before seeding the maximum cache. Neither
  -- metadata nor text-color updates replace this value.
  if not powerSecret and not powerMaxSecret
    and ((needPowerValue and power == nil) or (needMaxValue and powerMax == nil)) then
    local currentPower, currentMax = ReadPowerValuesPlain(frame, unit, event, needPowerValue and power == nil, needMaxValue and powerMax == nil, animate)
    if needPowerValue and power == nil then
      power = currentPower
      powerSecret = issecretvalue(power) == true
    end
    if needMaxValue and powerMax == nil then
      powerMax = currentMax
      powerMaxSecret = issecretvalue(powerMax) == true
    end
  end
  rt.healthMissing = nil

  rt._lastPowerRaw, rt._lastPowerMaxRaw = power, powerMax

  local slots, count = rt.powerSlots, rt.powerSlotCount
  if not slots or not count or count <= 0 then return end
  local powerPercent, powerPercentSecret, powerPercentKnown = nil, false, false
  if needsPercent and percentFn then
    local ready
    powerPercent, ready = ConsumeDispatchPercent(rt, "_dispatchPowerPercent", "_dispatchPowerPercentReady")
    if ready then
      powerPercentSecret = issecretvalue(powerPercent) == true
    else
      if not powerSecret and not powerMaxSecret then powerPercent = PercentFromPlainValues(power, powerMax) end
      if powerPercent == nil then
        powerPercent = percentFn(unit)
        powerPercentSecret = issecretvalue(powerPercent) == true
        -- A rejected native sample gets the same retry as the general writer.
        if PowerPercentAvailable and not powerPercentSecret and powerPercent == nil then
          powerPercent = percentFn(unit)
          powerPercentSecret = issecretvalue(powerPercent) == true
        end
      end
    end
    powerPercentKnown = powerPercentSecret or powerPercent ~= nil
    -- A fallback paint replaces the same slot as the direct percent writer.
    if rt.powerHotFromPercent and rt._msufGFHotPower ~= nil then
      rt._msufGFHotPower = not powerPercentSecret and PercentCacheKeyFromValue(powerPercent, 0) or nil
    end
  end
  for i = 1, count do
    local slot = slots[i]
    if slot then
      local writer = slot.secretWriter
      if writer then
        writer(slot, power, powerMax, powerPercent, true, rt, powerSecret, powerMaxSecret, powerPercentSecret)
      else
        writer = slot.writer
        if writer then
          writer(slot, power, powerMax, powerPercent, powerPercentKnown, rt)
        end
      end
    end
  end
end

local function UpdateLabelIdentity(frame, unit, powerType, powerToken)
  if issecretvalue(powerType) or issecretvalue(powerToken) or (powerType == nil and powerToken == nil) then
    RefreshCachedPowerType(frame, unit)
  else
    SeedCachedPowerType(frame, unit, powerType, powerToken)
  end
end

local function RefreshPowerIdentityEvent(frame, rt, unit, powerType, powerToken)
  frame._msufTextPowerMax, frame._msufTextPowerMaxUnit = nil, nil
  if issecretvalue(powerType) ~= true and issecretvalue(powerToken) ~= true
    and (powerType ~= nil or powerToken ~= nil) then
    SeedCachedPowerType(frame, unit, powerType, powerToken)
    return false
  end
  frame._msufTextPowerType = nil
  frame._msufTextPowerToken = nil
  frame._msufTextPowerTypeKnown = nil
  frame._msufTextPowerTypeUnit = nil
  frame._msufTextPowerDisplayMana = nil
  if rt.powerColorByType ~= true and not rt.powerLabels then return false end
  RefreshCachedPowerType(frame, unit)
  return true
end

-- hot path: kept whole (perf rule)
local function UpdatePowerRuntime(frame, event, unit, power, powerMax, powerType, powerToken, powerMetaChanged)
  unit = unit or frame.MSUFUnitKey
  local rt = frame._msufTextRuntime
  if not rt or not rt.powerSlotCount or rt.powerSlotCount <= 0 then
    if rt and (rt.powerLabels or (rt.powerHasCustom and rt.powerColorByType == true))
      -- A font, layout or color pass leaves the base color and clears the flag, on the value path as well.
      and (POWER_IDENTITY_EVENTS[event] or POWER_TEXT_COLOR_EVENTS[event]
        or (rt.powerColorByType == true and frame._msufPowerTextColorInitialized ~= true)) then
      UpdateLabelIdentity(frame, unit, powerType, powerToken)
      if rt.powerColorByType == true then
        local cachedType, cachedToken = frame._msufTextPowerType, frame._msufTextPowerToken
        local r, g, b = PowerColor(frame, unit, cachedType, cachedToken, true)
        SetPowerTextColor(frame, r, g, b, rt.textColorA or 1)
        frame._msufPowerTextColorInitialized = true
        frame._msufPowerTextColorType, frame._msufPowerTextColorToken = cachedType, cachedToken
      end
    end
    return
  end
  local animate = event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
  local powerTypeReread = false
  if not animate and POWER_IDENTITY_EVENTS[event] == true then
    powerTypeReread = RefreshPowerIdentityEvent(frame, rt, unit, powerType, powerToken)
  elseif not (powerMetaChanged == false
      and animate
      and frame._msufTextPowerTypeKnown == true
      and frame._msufTextPowerTypeUnit == unit
      and issecretvalue(powerType) ~= true
      and issecretvalue(powerToken) ~= true
      and (powerType ~= nil or powerToken ~= nil)
      and frame._msufTextPowerType == powerType
      and frame._msufTextPowerToken == powerToken) then
    SeedCachedPowerType(frame, unit, powerType, powerToken)
  end
  local powerMaxSecret = issecretvalue(powerMax) == true
  if powerMaxSecret or powerMax ~= nil then SeedCachedPowerMax(frame, unit, powerMax, powerMaxSecret) end
  if rt.powerColorByType == true and animate and rt.powerRefreshTypeOnTick == true then
    local typeUnitMatches = frame._msufTextPowerTypeUnit == unit
    if frame._msufTextPowerTypeKnown ~= true or not typeUnitMatches then
      RefreshCachedPowerType(frame, unit)
      powerTypeReread = true
    end
  end
  local typeUnitMatches = frame._msufTextPowerTypeUnit == unit
  local powerTextColorEvent = not animate and (event == "UNIT_DISPLAYPOWER" or POWER_TEXT_COLOR_EVENTS[event] == true)
  local displayManaChanged = false
  if powerTextColorEvent and unit == "player" and ResolveDisplayedPowerIdentity then
    local _, _, displayMana = ResolveDisplayedPowerIdentity(unit)
    displayManaChanged = frame._msufTextPowerDisplayMana ~= (displayMana == true)
  end
  if rt.powerColorByType == true and (powerTextColorEvent
      or frame._msufPowerTextColorInitialized ~= true
      or not typeUnitMatches
      or displayManaChanged
      or frame._msufPowerTextColorType ~= frame._msufTextPowerType
      or frame._msufPowerTextColorToken ~= frame._msufTextPowerToken) then
    if not powerTypeReread
      and (frame._msufTextPowerTypeKnown ~= true
        or not typeUnitMatches
        or displayManaChanged
        or (frame._msufTextPowerType == nil and frame._msufTextPowerToken == nil)) then
      RefreshCachedPowerType(frame, unit)
      typeUnitMatches = frame._msufTextPowerTypeUnit == unit
    end
    local cachedType, cachedToken = frame._msufTextPowerType, frame._msufTextPowerToken
    local metaKnown = frame._msufTextPowerTypeKnown == true
      and typeUnitMatches and (cachedType ~= nil or cachedToken ~= nil)
    if metaKnown then
      local r, g, b = PowerColor(frame, unit, cachedType, cachedToken, true)
      SetPowerTextColor(frame, r, g, b, rt.textColorA or 1)
    else
      SetPowerTextColor(frame, rt.textColorR or 1, rt.textColorG or 1, rt.textColorB or 1, rt.textColorA or 1)
    end
    frame._msufPowerTextColorInitialized = true
    frame._msufPowerTextColorType, frame._msufPowerTextColorToken = cachedType, cachedToken
  elseif rt.powerColorByType == false and (powerTextColorEvent
      or frame._msufPowerTextColorInitialized ~= true
      or frame._msufPowerTextColorType ~= false) then
    SetPowerTextColor(frame, rt.textColorR or 1, rt.textColorG or 1, rt.textColorB or 1, rt.textColorA or 1)
    frame._msufPowerTextColorInitialized, frame._msufPowerTextColorType, frame._msufPowerTextColorToken = true, false, nil
  end
  local needsPercent, needPowerValue, needsMax = rt.powerNeedsPercent == true, rt.powerNeedsCurrent == true, rt.powerNeedsMax == true
  if rt.powerPlain == true then
    if (needPowerValue and power == nil) or (needsMax and powerMax == nil) then
      local currentPower, currentMax = ReadPowerValuesPlain(frame, unit, event, needPowerValue and power == nil, needsMax and powerMax == nil, animate)
      if needPowerValue and power == nil then power = currentPower end
      if needsMax and powerMax == nil then powerMax = currentMax end
    end
    rt.healthMissing = nil
    if needPowerValue and power == nil then power = 0 end
    if needsMax and powerMax == nil then powerMax = 1 end
    local pctOverride, pctOverrideSet
    if needsPercent then
      if rt.powerHotFromPercent then rt._msufGFHotPower = nil end
      pctOverride, pctOverrideSet = ConsumeDispatchPercent(rt, "_dispatchPowerPercent", "_dispatchPowerPercentReady")
    end
    if nativeSecrets and (issecretvalue(power) == true or issecretvalue(powerMax) == true) then
      rt._lastPowerTextPower, rt._lastPowerTextMax = nil, nil
      rt._dispatchPowerTextPower, rt._dispatchPowerTextMax = nil, nil
      UpdateTextSlotsSecret(rt.powerSlots, rt.powerSlotCount, power, powerMax, unit, PowerPercent, rt.powerNeedsPercent, rt, pctOverride, pctOverrideSet)
      return
    end
    if needsPercent and pctOverrideSet ~= true then
      pctOverride = PercentFromPlainValues(power, powerMax)
      pctOverrideSet = pctOverride ~= nil
      if pctOverrideSet ~= true and PowerPercentAvailable then
        pctOverride = PowerPercent(unit)
        pctOverrideSet = issecretvalue(pctOverride) == true or pctOverride ~= nil
      end
    end
    local keyPower, keyMax = false, false
    local canCompareText = true
    local mode = rt.powerDispatchKeyMode or DISPATCH_KEY.NONE
    if mode == DISPATCH_KEY.CURRENT then keyPower = power
    elseif mode == DISPATCH_KEY.MAX then keyMax = powerMax
    elseif mode == DISPATCH_KEY.CURRENT_MAX then keyPower, keyMax = power, powerMax
    elseif mode == DISPATCH_KEY.PERCENT or mode == DISPATCH_KEY.PERCENT_MAX then
      if pctOverrideSet and issecretvalue(pctOverride) ~= true then
        keyPower = PercentCacheKeyFromValue(pctOverride, 0)
        if keyPower == false then
          canCompareText = false
        end
      else
        canCompareText = false
      end
      keyMax = mode == DISPATCH_KEY.PERCENT_MAX and powerMax or false
    end
    local powerValueRefreshEvent = animate
      or event == "UNIT_MAXPOWER"
      or event == "UNIT_DISPLAYPOWER"
      or event == "UNIT_POWER_BAR_SHOW"
      or event == "UNIT_POWER_BAR_HIDE"
    if powerValueRefreshEvent
      and canCompareText
      and mode ~= 0
      and rt._lastPowerTextPower == keyPower
      and rt._lastPowerTextMax == keyMax then
      return
    end
    if canCompareText then
      rt._lastPowerTextPower, rt._lastPowerTextMax = keyPower, keyMax
    else
      rt._lastPowerTextPower, rt._lastPowerTextMax = nil, nil
    end
    UpdateTextSlotsPlain(rt.powerSlots, rt.powerSlotCount, power, powerMax, unit, PowerPercent, rt.powerNeedsPercent, rt, pctOverride, pctOverrideSet)
    return
  end
  return WritePowerValueSlots(frame, event, unit, rt, power, powerMax, needsPercent,
    needPowerValue, needsMax, animate, powerMaxSecret, PowerPercent)
end

-- The deferred queue has already checked attachment, visibility and active
-- slots. CURRENT and CURRENT+PERCENT need neither a maximum, missing/absorb
-- state nor a color resolver. Keep their drain on the compiled native writer;
-- ordinary/cold updates still use the complete value pipeline above.
local function DrainHealthCurrentText(frame, unit, pct, percentReady)
  local rt = frame._msufTextRuntime
  local bar = frame.hpBar or frame.Health
  local hp, hpSecret
  if bar and bar._msufHealthValueUnit == unit then
    hp = bar._msufHealthValue
    hpSecret = issecretvalue(hp) == true
  end
  if not hpSecret and hp == nil then
    hp = UnitHealth(unit)
    hpSecret = issecretvalue(hp) == true
  end
  rt._lastHpRaw, rt._lastHpMaxRaw = hp, nil
  rt.healthMissing = nil

  local pctSecret = false
  if rt.healthNeedsPercent == true then
    -- A deferred update needs the current unit state. Only the drain's latest
    -- public bar cache can replace this read; no opaque event value is retained.
    if percentReady ~= true then pct = HealthPercent(unit) end
    pctSecret = issecretvalue(pct) == true
    if percentReady ~= true and not pctSecret and pct == nil then
      -- Preserve the general writer's retry when an invalid native sample was
      -- sanitized to nil.
      pct = HealthPercent(unit)
      pctSecret = issecretvalue(pct) == true
    end
  else
    pct = nil
  end
  local slot = rt.healthSlots[1]
  slot.secretWriter(slot, hp, nil, pct, true, rt, hpSecret, false, pctSecret)
end

-- Two native slots sharing a percent sample need no max, missing-health
-- or dynamic-color resolution. Keep the existing slot writer for ordering,
-- per-slot formats and its retry if the first native percent was invalid.
local function DrainHealthPercentPair(frame, unit, pct, percentReady)
  local rt = frame._msufTextRuntime
  if frame._msufGroupPercentCurrent then frame._msufGroupPercentCurrent = nil end
  rt._msufGFHotHealthHP = nil
  local hp, hpSecret = nil, false
  if rt.healthNeedsCurrent then
    hp = ReadHealthValuesCached(frame, unit)
    hpSecret = issecretvalue(hp) == true
    if not hpSecret and hp == nil then
      hp = UnitHealth(unit)
      hpSecret = issecretvalue(hp) == true
    end
  end
  rt._lastHpRaw, rt._lastHpMaxRaw, rt.healthMissing = hp, nil, nil
  local pctSecret
  if percentReady ~= true then
    pct = HealthPercent(unit)
    pctSecret = issecretvalue(pct) == true
    percentReady = pctSecret or pct ~= nil
  else
    pctSecret = issecretvalue(pct) == true
  end
  local slots = rt.healthSlots
  local s1, s2 = slots and slots[1], slots and slots[2]
  if percentReady == true and s1 and s2 and s1.secretWriter and s2.secretWriter and rt.healthValueSlotCount == 2 then
    s1.secretWriter(s1, hp, nil, pct, true, rt, hpSecret, false, pctSecret)
    s2.secretWriter(s2, hp, nil, pct, true, rt, hpSecret, false, pctSecret)
    return
  end
  UpdateTextSlotsSecret(slots, rt.healthValueSlotCount, hp, nil, unit,
    HealthPercent, true, rt, pct, percentReady, hpSecret, false, pctSecret)
end

local function SelectHealthTextDrain(rt)
  if nativeSecrets and HealthPercentAvailable and rt.healthPlain ~= true
    and rt.healthHot == UpdateHealthRuntime and rt.healthValueSlotCount == 2
    and rt.healthNeedsPercent == true and rt.healthNeedsMax ~= true
    and rt.healthNeedsMissing ~= true and rt.healthUsesAbsorb ~= true
    and rt.healthColorByHealth ~= true
    and rt.healthSlots[1].secretWriter and rt.healthSlots[2].secretWriter then
    return DrainHealthPercentPair
  end
  if nativeSecrets and rt.healthPlain ~= true and rt.healthValueSlotCount == 1
    and rt.healthNeedsCurrent == true and rt.healthNeedsMax ~= true
    and rt.healthNeedsMissing ~= true and rt.healthUsesAbsorb ~= true
    and rt.healthColorByHealth ~= true
    and (rt.healthNeedsPercent ~= true or HealthPercentAvailable)
    and rt.healthSlots[1].secretWriter then
    return DrainHealthCurrentText
  end
end

local function DrainPowerCurrentText(frame, unit, power)
  local rt = frame._msufTextRuntime
  -- Static text still needs its initial color after a spec/region replacement.
  if rt.powerColorByType == false and (frame._msufPowerTextColorInitialized ~= true
    or frame._msufPowerTextColorType ~= false) then
    SetPowerTextColor(frame, rt.textColorR or 1, rt.textColorG or 1, rt.textColorB or 1, rt.textColorA or 1)
    frame._msufPowerTextColorInitialized = true
    frame._msufPowerTextColorType = false
    frame._msufPowerTextColorToken = nil
  end
  local secret = issecretvalue(power) == true
  if not secret and power == nil then
    power = ReadPowerValuesPlain(frame, unit, "UNIT_POWER_UPDATE", true, false, true)
    secret = issecretvalue(power) == true
  end
  rt.healthMissing = nil
  rt._lastPowerRaw, rt._lastPowerMaxRaw = power, nil
  local slot = rt.powerSlots[1]
  slot.secretWriter(slot, power, nil, nil, true, rt, secret, false, false)
end

local function SelectPowerTextDrain(rt, group)
  -- Bind the shared single-value shape once per slot compilation. Only the
  -- bar-fed realtime route has a type/token to validate a dynamic color.
  rt.powerFrequentCurrent = nil
  if not group and nativeSecrets and rt.powerPlain ~= true and rt.powerSlotCount == 1
    and rt.powerNeedsCurrent == true and rt.powerNeedsMax ~= true
    and rt.powerNeedsPercent ~= true and rt.powerSlots[1].secretWriter then
    if not rt.powerLabels then rt.powerFrequentCurrent = true end
    if rt.powerColorByType ~= true then return DrainPowerCurrentText end
  end
end

Text.RuntimeHotFunctions = {
  healthHot = UpdateHealthRuntime,
  healthDrain = SelectHealthTextDrain,
  healthDirty = MarkHealthTextDirty,
  groupHealthDirty = MarkGroupHealthTextDirty,
  absorbHot = UpdateAbsorbRuntime,
  powerHot = UpdatePowerRuntime,
  seedLabels = RefreshCachedPowerType,
  powerDrain = SelectPowerTextDrain,
  powerDirty = MarkPowerTextDirty,
}

Text.UpdateHealth = UpdateHealthRuntime
Text.UpdateAbsorb = UpdateAbsorbRuntime
Text.UpdatePower = UpdatePowerRuntime

local function NameNeedsNPCColorEvents(text)
  if not text then
    return false
  end
  if NPCTypeTextColorEnabled and NPCTypeTextColorEnabled(text) then
    return true
  end
  -- A tag change arrives as UNIT_FACTION, so a graying name needs the color
  -- route even when the name itself is statically colored.
  if text.tapDeniedGray == true then
    return true
  end
  return type(text.nameColor) ~= "table"
    and (text.nameNpcColor == true or text.nameNpcClassColor == true)
end

local function ModeEnabled(mode)
  return mode ~= nil and mode ~= "NONE"
end

local function PowerModeNeedsValueTicks(mode)
  if not ModeEnabled(mode) then
    return false
  end
  return mode ~= "MAX" and not Text.IsLabel(mode)
end

local TEXT_MAX_EVENT_MODES = {
  DEFICIT = true,
  MAX = true,
  CURMAX = true,
  MAXCUR = true,
  PERCENT = true,
  CURPERCENT = true,
  PERCENTCUR = true,
  CURMAXPERCENT = true,
  PERCENTMAXCUR = true,
  MAXPERCENT = true,
  PERCENTMAX = true,
  PERCENTCURMAX = true,
}

local function PowerModeNeedsMaxEvents(mode)
  return TEXT_MAX_EVENT_MODES[mode] == true
end

local function HealthModeNeedsValueTicks(mode)
  if not ModeEnabled(mode) then
    return false
  end
  mode = ABSORB_HEALTH_MODE_BASE[mode] or mode
  return mode ~= "MAX" and mode ~= "ABSORB" and not Text.IsLabel(mode)
end

local function HealthModeNeedsMaxEvents(mode)
  mode = ABSORB_HEALTH_MODE_BASE[mode] or mode
  if mode == "ABSORB" then return false end
  return TEXT_MAX_EVENT_MODES[mode] == true
end

local function HealthTextNeedsAbsorbEvents(spec)
  local left, center, right = ResolveHealthTextModes(spec and spec.text)
  return left == "ABSORB" or center == "ABSORB" or right == "ABSORB"
    or ABSORB_HEALTH_MODE_BASE[left] ~= nil
    or ABSORB_HEALTH_MODE_BASE[center] ~= nil
    or ABSORB_HEALTH_MODE_BASE[right] ~= nil
end

local function HealthTextEnabled(spec)
  if not (spec and spec.showHealthText ~= false) then
    return false
  end
  local left, center, right = ResolveHealthTextModes(spec.text)
  return ModeEnabled(left) or ModeEnabled(center) or ModeEnabled(right)
end

local function HealthTextNeedsValueTicks(spec)
  local text = spec and spec.text
  if text and text.healthColorByHealth == true then
    return true
  end
  local left, center, right = ResolveHealthTextModes(text)
  return HealthModeNeedsValueTicks(left)
    or HealthModeNeedsValueTicks(center)
    or HealthModeNeedsValueTicks(right)
end

local function HealthTextNeedsMaxEvents(spec)
  local text = spec and spec.text
  if text and text.healthColorByHealth == true then
    return true
  end
  local left, center, right = ResolveHealthTextModes(text)
  return HealthModeNeedsMaxEvents(left)
    or HealthModeNeedsMaxEvents(center)
    or HealthModeNeedsMaxEvents(right)
end

local function PowerTextEnabled(spec)
  if not (spec and spec.showPowerText ~= false) then
    return false
  end
  local text = spec.text or {}
  return ModeEnabled(text.powerLeft) or ModeEnabled(text.powerCenter) or ModeEnabled(text.powerRight)
end

local function PowerTextNeedsValueTicks(spec)
  local text = spec and spec.text
  return PowerModeNeedsValueTicks(text and text.powerLeft)
    or PowerModeNeedsValueTicks(text and text.powerCenter)
    or PowerModeNeedsValueTicks(text and text.powerRight)
end

local function PowerTextNeedsMaxEvents(spec)
  local text = spec and spec.text
  return PowerModeNeedsMaxEvents(text and text.powerLeft)
    or PowerModeNeedsMaxEvents(text and text.powerCenter)
    or PowerModeNeedsMaxEvents(text and text.powerRight)
end

local function InlineEnabled(frame, spec)
  local text = spec and spec.text
  local inline = text and text.inlineToT
  return frame and frame.MSUFUnitKey == "target" and spec and spec.showName ~= false and inline and inline.enabled == true
end

local function BuildGFHotHealthTextFromPercent(frame, rt)
  if rt then
    rt.healthSecretPctFS = nil
    rt.healthSecretPctPattern = nil
  end
  if not (rt
    and (rt.healthCombinedAbsorbSlotCount or 0) == 0
    and rt.healthValueSlotCount == 1
    and rt.healthColorByHealth ~= true
    and rt.healthDispatchKeyMode == DISPATCH_KEY.PERCENT
    and rt.healthNeedsCurrent ~= true
    and rt.healthNeedsMax ~= true
    and rt.healthNeedsMissing ~= true) then
    return nil
  end
  local slot = rt.healthSlots and rt.healthSlots[1]
  if not (slot and (slot.plainWriter or slot.secretWriter or slot.writer)) then
    return nil
  end
  local secretFS, secretPattern
  if slot.secretCode == 5 and slot.secretWriter and slot.fs then
    secretPattern = slot.secretBakedPattern or slot.secretPattern
    if secretPattern then
      secretFS = slot.fs
      if rt.healthUsesAbsorb ~= true and (rt.healthPercentDecimals or 0) < 1 then
        rt.healthSecretPctFS = secretFS
        rt.healthSecretPctPattern = secretPattern
      end
    end
  end
  ClearGFHotHealthKeys(rt)
  return function(frame, event, unit, pct, pctSecret)
    if pctSecret == nil then pctSecret = issecretvalue(pct) == true end
    -- All public matches require a non-nil HP key, including the general
    -- writer. Invalidate it just as the decimal-only writer does.
    if pctSecret then
      rt._msufGFHotHealthHP = nil
      rt.healthMissing = nil
      rt._lastHpRaw = nil
      rt._lastHpMaxRaw = nil
      if secretFS then
        secretFS._aText = nil
        secretFS._aTextPlain = nil
        secretFS._aFmtP = nil
        secretFS:SetFormattedText(secretPattern, pct)
      else
        local writer = slot.secretWriter or slot.writer
        if writer then writer(slot, nil, nil, pct, true, rt, false, false, true) end
      end
      return
    end
    local key = PercentCacheKeyFromValue(pct, rt.healthPercentDecimals)
    if key == false then
      ClearGFHotHealthKeys(rt)
    elseif rt._msufGFHotHealthHP == key and rt._msufGFHotHealthMax == false then
      return
    else
      rt._msufGFHotHealthHP = key
      rt._msufGFHotHealthMax, rt._msufGFHotHealthMissing = false, false
    end
    rt.healthMissing = nil
    rt._lastHpRaw, rt._lastHpMaxRaw = nil, nil
    local writer = slot.plainWriter or slot.writer
    if writer then writer(slot, nil, nil, pct, pct ~= nil, rt) end
  end
end

local function BuildGFHotHealthText(frame, rt)
  if not (rt and (rt.healthCombinedAbsorbSlotCount or 0) == 0
    and rt.healthValueSlotCount == 1 and rt.healthColorByHealth ~= true) then
    return nil
  end
  local slot = rt.healthSlots and rt.healthSlots[1]
  if not (slot and (slot.plainWriter or slot.secretWriter or slot.writer)) then
    return nil
  end
  local partialCurrent = rt.healthNeedsCurrent == true
    and rt.healthNeedsMax ~= true
    and rt.healthNeedsMissing ~= true
  ClearGFHotHealthKeys(rt)
  return function(frame, event, unit, hp, hpMax)
    local hpSecret = issecretvalue(hp) == true
    local maxSecret = issecretvalue(hpMax) == true
    local partial = not maxSecret and hpMax == nil
    if (partial and not partialCurrent) or (not hpSecret and hp == nil) then
      return UpdateHealthRuntime(frame, event, unit, hp, hpMax)
    end
    local update, pct, known, pctSecret, missing, missingSecret =
      GFHotHealthNeedsUpdate(rt, unit, hp, hpMax, hpSecret or maxSecret, partial)
    if not update then return end
    rt._lastHpRaw, rt._lastHpMaxRaw, rt.healthMissing = hp, hpMax, missing
    WriteGFHotSlot(slot, hp, hpMax, pct, known, rt, hpSecret, maxSecret, pctSecret, missingSecret)
  end
end

local function BuildGFHotPowerText(frame, rt)
  if not (rt and rt.powerSlotCount == 1 and rt.powerColorByType ~= true) then
    return nil
  end
  local slot = rt.powerSlots and rt.powerSlots[1]
  if not (slot and (slot.plainWriter or slot.secretWriter or slot.writer)) then
    return nil
  end
  local partialCurrent = rt.powerNeedsCurrent == true and rt.powerNeedsMax ~= true
  ClearGFHotPowerKeys(rt)
  return function(frame, event, unit, power, powerMax, powerType, powerToken, powerMetaChanged)
    local powerSecret = issecretvalue(power) == true
    local maxSecret = issecretvalue(powerMax) == true
    local partial = not maxSecret and powerMax == nil
    if (partial and not partialCurrent) or (not powerSecret and power == nil) then
      return UpdatePowerRuntime(frame, event, unit, power, powerMax, powerType, powerToken, powerMetaChanged)
    end
    local update, pct, known, pctSecret = GFHotPowerNeedsUpdate(rt, unit, power, powerMax, powerSecret or maxSecret, partial)
    if not update then return end
    rt._lastPowerRaw, rt._lastPowerMaxRaw = power, powerMax
    WriteGFHotSlot(slot, power, powerMax, pct, known, rt, powerSecret, maxSecret, pctSecret)
  end
end

local function BuildGFHotPowerTextFromPercent(frame, rt)
  if not (rt
    and rt.powerSlotCount == 1
    and rt.powerColorByType ~= true
    and rt.powerDispatchKeyMode == DISPATCH_KEY.PERCENT
    and rt.powerNeedsCurrent ~= true
    and rt.powerNeedsMax ~= true) then
    return nil
  end
  local slot = rt.powerSlots and rt.powerSlots[1]
  if not (slot and (slot.plainWriter or slot.secretWriter or slot.writer)) then
    return nil
  end
  ClearGFHotPowerKeys(rt)
  return function(frame, event, unit, pct, pctSecret)
    if pctSecret == nil then pctSecret = issecretvalue(pct) == true end
    local key = not pctSecret and PercentCacheKeyFromValue(pct, 0)
    if key == false then
      ClearGFHotPowerKeys(rt)
    elseif rt._msufGFHotPower == key and rt._msufGFHotPowerMax == false then
      return
    else
      rt._msufGFHotPower = key
      rt._msufGFHotPowerMax = false
    end
    -- The plain value writer must not reuse its key after this paint.
    rt._lastPowerRaw, rt._lastPowerMaxRaw, rt._lastPowerTextPower = nil, nil, nil
    WriteGFHotSlot(slot, nil, nil, pct, pctSecret or pct ~= nil, rt, false, false, pctSecret)
  end
end

if Text.RuntimeHotFunctions then
  Text.RuntimeHotFunctions.healthFromPercent = BuildGFHotHealthTextFromPercent
  Text.RuntimeHotFunctions.healthFromValues = BuildGFHotHealthText
  Text.RuntimeHotFunctions.powerFromPercent = BuildGFHotPowerTextFromPercent
  Text.RuntimeHotFunctions.powerFromValues = BuildGFHotPowerText
end

function Text.IsEnabled(frame, spec)
  return (spec and spec.showName ~= false)
    or HealthTextEnabled(spec)
    or PowerTextEnabled(spec)
    or InlineEnabled(frame, spec)
    or (frame and frame._msufArenaPrepLabel ~= nil)
end
local Runtime = {
  EMPTY_EVENTS = EMPTY_EVENTS,
  NAME_EVENTS = EventLists.NAME_EVENTS,
  NAME_COLOR_EVENTS = EventLists.NAME_COLOR_EVENTS,
  NAME_STATUS_EVENTS = EventLists.NAME_STATUS_EVENTS,
  NAME_STATUS_COLD_EVENTS = EventLists.NAME_STATUS_COLD_EVENTS,
  HEALTH_TEXT_EVENTS = EventLists.HEALTH_TEXT_EVENTS,
  INLINE_TARGET_EVENTS = EventLists.INLINE_TARGET_EVENTS,
  INLINE_NAME_UNITLESS_EVENTS = EventLists.INLINE_NAME_UNITLESS_EVENTS,
  INLINE_COLOR_UNITLESS_EVENTS = EventLists.INLINE_COLOR_UNITLESS_EVENTS,
  POWER_EVENTS = POWER_EVENTS,
  POWER_EVENTS_FREQUENT = POWER_EVENTS_FREQUENT,
  HealthTextEnabled = HealthTextEnabled,
  PowerTextEnabled = PowerTextEnabled,
  InlineEnabled = InlineEnabled,
  SetShownCached = SetShownCached,
  UpdateName = Text.UpdateName,
  UpdateHealth = Text.UpdateHealth,
  UpdatePower = Text.UpdatePower,
  UpdateInline = Text.UpdateInline,
}

MSUF.UFTextRuntime = Runtime

local TextStructure = {}
TextStructure.GetEvents = Text.GetEvents
TextStructure.GetUnitlessEvents = Text.GetUnitlessEvents
TextStructure.Create = Text.Create
TextStructure.Apply = Text.Apply
TextStructure.IsEnabled = Text.IsEnabled
-- Numeric owners hide their slots on disable. Recheck visibility on reuse just like a released group button.
function TextStructure.Disable(frame)
  if not frame then return end
  frame._msufTextLayoutRevision = false
  frame._msufTextApplySignature = nil
  SetShownCached(frame._msufNameDotsFS, false)
  SetShownCached(frame._msufInlineDotsFS, false)
end
local HEALTH_PLAN_PERCENT = 1
local HEALTH_PLAN_CURRENT = 2
local HEALTH_PLAN_ABSOLUTE = 3

local function CompileHealthNeeds(frame)
  local rt = frame._msufTextRuntime
  local signature = frame._msufTextApplySignature
  if frame._msufHealthNeedsReady == true and frame._msufHealthSample == rt
    and frame._msufHealthNeedsSignature == signature then return end
  frame._msufHealthNeedsReady = false
  local slots = rt and (rt.healthSlotCount or 0) > 0
  local current = rt and rt.healthNeedsCurrent == true
  local maximum = rt and rt.healthNeedsMax == true
  local percent = rt and (rt.healthNeedsPercent == true or rt.healthColorByHealth == true)
  local plan = HEALTH_PLAN_PERCENT
  if slots and current and maximum then
    plan = HEALTH_PLAN_ABSOLUTE
  elseif slots and current and not percent then
    plan = HEALTH_PLAN_CURRENT
  end
  frame._msufHealthValuePlan = plan
  frame._msufHealthConsumers = slots or percent
  frame._msufHealthSyncPercent = rt and rt.healthHotFromPercent and rt.healthUsesAbsorb ~= true
  -- A dispatch sample is a shared handoff contract, never a retained cache.
  frame._msufHealthSample = rt
  frame._msufHealthPublishPercent = percent
  frame._msufHealthDeferPercent = rt and rt.healthDefersUnitHealthText == true
  if rt then rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil end
  frame._msufHealthNeedsSignature = signature
  frame._msufHealthNeedsReady = true
end

TextStructure.Routes = { basic = true, CompileNeeds = CompileHealthNeeds }
UF.RegisterElement("Text", TextStructure)

local NameText = {}

function NameText.IsEnabled(frame, spec)
  return spec and spec.showName ~= false
end

function NameText.GetEvents(frame, spec)
  if spec and spec.scope == "group" then
    -- A bound roster slot can receive its native name after the first paint.
    -- Keep recovery unit-filtered and independent of UnitExists.
    -- Health forwards its own dead and offline edges (NotifyHealthState).
    return spec.text and spec.text.hideNameOnDeadOffline == true and EventLists.NAME_STATUS_PLAYER_EVENTS or EventLists.NAME_EVENTS
  end
  local text = spec and spec.text
  if text and text.hideNameOnDeadOffline == true then
    if (frame and frame.MSUFUnitKey == "player") or (spec and spec.key == "player") then
      return EventLists.NAME_STATUS_PLAYER_EVENTS
    end
    return NameNeedsNPCColorEvents(text) and EventLists.NAME_STATUS_COLOR_EVENTS or EventLists.NAME_STATUS_EVENTS
  end
  if (frame and frame.MSUFUnitKey == "player") or (spec and spec.key == "player") then
    return EventLists.NAME_EVENTS
  end
  return NameNeedsNPCColorEvents(text) and EventLists.NAME_COLOR_EVENTS or EventLists.NAME_EVENTS
end

function NameText.Update(frame, event, unit)
  Text.UpdateName(frame, event, unit or frame.MSUFUnitKey)
end

function NameText.Disable(frame)
  -- Health would bring a name that is hidden on death back with the resurrection.
  if frame then frame._msufNameStatusHidden = nil end
  if frame and frame.nameText then
    -- Aura name overlays copy this text, and nobody updates it while the name is off.
    frame._msufNameTextUnit = nil
    SetNameTextCached(frame, "")
  end
  SetShownCached(frame and frame.nameText, false)
  SetShownCached(frame and frame._msufNameDotsFS, false)
end

NameText.Routes = { basic = true, identity = true }
UF.RegisterElement("NameText", NameText)

local HealthText = {}

function HealthText.IsEnabled(frame, spec)
  return HealthTextEnabled(spec)
end

function HealthText.GetEvents(frame, spec)
  if not HealthTextEnabled(spec) then
    return EMPTY_EVENTS
  end
  local classColor = spec and spec.text and spec.text.healthColorByClass == true
  local absorb = HealthTextNeedsAbsorbEvents(spec)
  local needsValue = HealthTextNeedsValueTicks(spec)
  local needsMax = HealthTextNeedsMaxEvents(spec)
  local player = (frame and frame.MSUFUnitKey == "player") or (spec and spec.key == "player")
  if not needsValue then
    if not needsMax then
      if not absorb then return classColor and not player and EventLists.NAME_EVENTS or EMPTY_EVENTS end
      if player then return EventLists.ABSORB_TEXT_PLAYER_EVENTS end
      return classColor and EventLists.ABSORB_TEXT_CLASS_EVENTS or EventLists.ABSORB_TEXT_EVENTS
    end
    if absorb then
      if player then return EventLists.HEALTH_TEXT_MAX_PLAYER_EVENTS_ABSORB end
      return classColor and EventLists.HEALTH_TEXT_CLASS_MAX_EVENTS_ABSORB or EventLists.HEALTH_TEXT_MAX_EVENTS_ABSORB
    end
    return classColor and EventLists.HEALTH_TEXT_CLASS_MAX_EVENTS or EventLists.HEALTH_TEXT_MAX_EVENTS
  end
  if player then
    if not needsMax then
      return absorb and EventLists.HEALTH_TEXT_VALUE_PLAYER_EVENTS_ABSORB or EventLists.HEALTH_TEXT_VALUE_PLAYER_EVENTS
    end
    return absorb and EventLists.HEALTH_TEXT_PLAYER_EVENTS_ABSORB or EventLists.HEALTH_TEXT_PLAYER_EVENTS
  end
  if not needsMax then
    if absorb then
      return classColor and EventLists.HEALTH_TEXT_CLASS_VALUE_EVENTS_ABSORB or EventLists.HEALTH_TEXT_VALUE_EVENTS_ABSORB
    end
    return classColor and EventLists.HEALTH_TEXT_CLASS_VALUE_EVENTS or EventLists.HEALTH_TEXT_VALUE_EVENTS
  end
  if absorb then return classColor and EventLists.HEALTH_TEXT_CLASS_EVENTS_ABSORB or EventLists.HEALTH_TEXT_EVENTS_ABSORB end
  return classColor and EventLists.HEALTH_TEXT_CLASS_EVENTS or EventLists.HEALTH_TEXT_EVENTS
end

function HealthText.GetUnitlessEvents(frame, spec)
  return HealthTextEnabled(spec) and spec and spec.scope == "group" and EventLists.GROUP_LIFECYCLE_EVENTS or EMPTY_EVENTS
end

UpdateHealthTextValues = function(frame, event, unit, hp, hpMax)
  local rt = frame and frame._msufTextRuntime
  local mirror = frame and frame._msufHealthTextMirror
  if rt and rt.healthColorByClass == true and event ~= "UNIT_HEALTH" and event ~= "MSUF_DEPENDENT_TARGET_POLL" then
    UpdateHealthTextColor(frame, rt, unit or frame.MSUFUnitKey)
    if event == "UNIT_NAME_UPDATE" then
      if mirror then mirror(frame) end
      return
    end
  end
  -- Only a value refresh supersedes queued health text or an outer group sample.
  if frame and frame._msufGroupPercentCurrent then frame._msufGroupPercentCurrent = nil end
  local mask = frame and frame._msufTextDirtyMask
  if mask and mask ~= TEXT_DIRTY_POWER then
    CancelDirtyTextFrame(frame, TEXT_DIRTY_HEALTH, true)
  end
  local percentFn = rt and rt.healthHotFromPercent
  if percentFn then
    local secret = issecretvalue(hp) == true
    if (secret or hp ~= nil) and issecretvalue(hpMax) ~= true and hpMax == nil then
      percentFn(frame, event, unit or frame.MSUFUnitKey, hp, secret)
      if mirror then mirror(frame) end
      return
    end
    if rt._dispatchHealthPercentReady == true then
      local pct = rt._dispatchHealthPercent
      rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil
      percentFn(frame, event, unit or frame.MSUFUnitKey, pct)
      if mirror then mirror(frame) end
      return
    end
  end
  local fn = rt and rt.healthHot
  if fn then
    fn(frame, event, unit or frame.MSUFUnitKey, hp, hpMax)
  else
    Text.UpdateHealth(frame, event, unit or frame.MSUFUnitKey, hp, hpMax)
  end
  if mirror then mirror(frame) end
end

local function UpdateHealthTextAll(frame, event, unit, hp, hpMax)
  UpdateAbsorbRuntime(frame, event, unit or frame.MSUFUnitKey, true)
  return UpdateHealthTextValues(frame, event, unit, hp, hpMax)
end

function HealthText.SelectUpdate(frame)
  local rt = frame and frame._msufTextRuntime
  if rt and rt.healthUsesAbsorb == true then
    -- Class and health color belong to the unit, so an absorb slot on its own needs the value writer for them.
    return (rt.healthValueSlotCount > 0 or rt.healthColorByClass or rt.healthColorByHealth)
      and UpdateHealthTextAll or UpdateAbsorbRuntime
  end
  return UpdateHealthTextValues
end

-- Dependent fallback data has no absorb or identity event payload.
function HealthText.SelectVitalsUpdate(frame)
  local rt = frame._msufTextRuntime
  if rt and ((rt.healthValueSlotCount or 0) > 0 or rt.healthColorByHealth) then return UpdateHealthTextValues end
end

local function UpdateGroupHealthPercentDecimal(frame, event, unit, hp, hpMax)
  local mask = frame and frame._msufTextDirtyMask
  if mask and mask ~= TEXT_DIRTY_POWER then
    CancelDirtyTextFrame(frame, TEXT_DIRTY_HEALTH, true)
  end
  unit = unit or frame.MSUFUnitKey
  local rt = frame._msufTextRuntime
  -- The compiler admits one percent slot without value, missing or color
  -- consumers. Keep the native decimal writer even for readable samples.
  if rt and rt._dispatchHealthPercentReady == true and rt.healthHotFromPercent
    and rt.healthUsesAbsorb ~= true and rt.healthPlain ~= true and event == "UNIT_HEALTH" then
    local slot = rt.healthSlots[1]
    local writer = slot.secretWriter
    if writer then
      local pct = rt._dispatchHealthPercent
      rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = nil, nil
      if frame._msufTextHealthMaxReady ~= true or frame._msufTextHealthMaxUnit ~= unit then
        SeedCachedHealthMax(frame, unit, hpMax, issecretvalue(hpMax) == true)
      end
      -- This writer bypasses the public percent cache. Its next reader
      -- must repaint even when the new value matches the old key.
      rt._msufGFHotHealthHP = nil
      rt._lastHpRaw, rt._lastHpMaxRaw, rt.healthMissing = hp, hpMax, nil
      writer(slot, hp, hpMax, pct, true, rt)
      return
    end
  end
  return UpdateHealthRuntime(frame, event, unit, hp, hpMax)
end

function HealthText.SelectEventUpdate(frame, spec, event, update)
  if event == "UNIT_ABSORB_AMOUNT_CHANGED" then return UpdateAbsorbRuntime end
  if event == "UNIT_HEALTH" then
    local rt = frame and frame._msufTextRuntime
    -- Flat inline write for a group frame with a single percent-only health
    -- slot: write in the same route pass as the bar (which published the plain
    -- percent), skipping the deferred dirty-text queue/ticker/drain. Any other
    -- text shape (absorb-combined, value/missing modes) keeps the coalescer.
    if spec and spec.scope == "group" and rt and rt.healthHotFromPercent
      and rt.healthUsesAbsorb ~= true then
      if (rt.healthPercentDecimals or 0) >= 1 then return UpdateGroupHealthPercentDecimal end
      return UpdateHealthTextValues
    end
    return rt and rt.healthDirty or MarkHealthTextDirty
  end
  if event == "UNIT_MAXHEALTH" or event == "UNIT_NAME_UPDATE" then
    return UpdateHealthTextValues
  end
  return update
end

HealthText.Update = UpdateHealthTextAll
HealthText.UpdateHealthTextValues = UpdateHealthTextValues
-- Core may share this static event route across identical group frames.
HealthText.UpdateGroupPercentDecimal = UpdateGroupHealthPercentDecimal

function HealthText.Disable(frame)
  CancelDirtyTextFrame(frame, TEXT_DIRTY_HEALTH)
  SetShownCached(frame and frame.hpTextLeft, false)
  SetShownCached(frame and frame.hpTextCenter, false)
  SetShownCached(frame and frame.hpTextRight, false)
end

HealthText.Routes = { basic = true, identity = true }
UF.RegisterElement("HealthText", HealthText)

local PowerText = {}

function PowerText.IsEnabled(frame, spec)
  -- Ebon Might writes its own native duration text on this bar, and the config
  -- compiler already drops every power slot for that case. Keep the runtime
  -- guard too: it survives a stale spec between the flag flip and the recompile.
  if frame and frame._msufPowerEbonMight == true then return false end
  return PowerTextEnabled(spec)
end

local function FixedPowerText(mode) return not ModeEnabled(mode) or mode == "CUSTOMTEXT" end

function PowerText.GetEvents(frame, spec)
  if frame and frame._msufPowerEbonMight == true then
    return EMPTY_EVENTS
  end
  if not PowerTextEnabled(spec) then
    return EMPTY_EVENTS
  end
  if not PowerTextNeedsValueTicks(spec) then
    local text = spec.text
    if not PowerTextNeedsMaxEvents(spec) and text.powerColorByType ~= true then
      if FixedPowerText(text.powerLeft) and FixedPowerText(text.powerCenter) and FixedPowerText(text.powerRight) then return EMPTY_EVENTS end
    end
    return EventLists.POWER_TEXT_MAX_EVENTS
  end
  local power = spec and spec.power
  local needsPresence = power and power.enabled == true and power.hideMissingResource == true
  if not needsPresence and not PowerTextNeedsMaxEvents(spec) then
    return power and power.frequent == true and EventLists.POWER_TEXT_VALUE_META_EVENTS_FREQUENT or EventLists.POWER_TEXT_VALUE_META_EVENTS
  end
  return spec and spec.power and spec.power.frequent == true and POWER_EVENTS_FREQUENT or POWER_EVENTS
end

UpdatePowerTextValues = function(frame, event, unit, power, powerMax, powerType, powerToken, powerMetaChanged)
  local mask = frame and frame._msufTextDirtyMask
  if mask and mask ~= TEXT_DIRTY_HEALTH then
    CancelDirtyTextFrame(frame, TEXT_DIRTY_POWER, true)
  end
  local rt = frame and frame._msufTextRuntime
  local percentFn = rt and rt.powerHotFromPercent
  if percentFn then
    local secret = issecretvalue(power) == true
    if (secret or power ~= nil) and issecretvalue(powerMax) ~= true and powerMax == nil then
      return percentFn(frame, event, unit or frame.MSUFUnitKey, power, secret)
    end
    if rt._dispatchPowerPercentReady == true then
      local pct = rt._dispatchPowerPercent
      rt._dispatchPowerPercent, rt._dispatchPowerPercentReady = nil, nil
      return percentFn(frame, event, unit or frame.MSUFUnitKey, pct)
    end
  end
  local fn = rt and rt.powerHot
  if fn then
    return fn(frame, event, unit or frame.MSUFUnitKey, power, powerMax, powerType, powerToken, powerMetaChanged)
  end
  return Text.UpdatePower(frame, event, unit or frame.MSUFUnitKey, power, powerMax, powerType, powerToken, powerMetaChanged)
end
PowerText.Update = UpdatePowerTextValues

local function UpdatePresentPowerText(frame, ...)
  if frame._msufPowerResourceMissing ~= true then return UpdatePowerTextValues(frame, ...) end
end

-- Group value and direct percent writers already own the numeric payload. Only the identity
-- route must refresh a neighbouring caption. Steady value events keep their original writers.
local function UpdateMixedPower(frame, event, unit, power, powerMax, id, token, changed)
  local rt = frame._msufTextRuntime
  if frame.MSUFSpec and frame.MSUFSpec.power and frame.MSUFSpec.power.hideMissingResource
    and frame._msufPowerResourceMissing == true then return end
  if POWER_IDENTITY_EVENTS[event] and (rt._dispatchPowerPercentReady or issecretvalue(power) or power ~= nil) then
    UpdateLabelIdentity(frame, unit or frame.MSUFUnitKey, id, token)
  end
  return UpdatePowerTextValues(frame, event, unit, power, powerMax, id, token, changed)
end

PowerText.UpdateMixed = UpdateMixedPower

function PowerText.SelectUpdate(frame, spec)
  local rt = frame and frame._msufTextRuntime
  if rt and rt.powerLabels and (rt.powerHotFromPercent or (rt.powerHot and rt.powerHot ~= UpdatePowerRuntime)) then
    return UpdateMixedPower
  end
  if spec and spec.power and spec.power.hideMissingResource == true then return UpdatePresentPowerText end
  return UpdatePowerTextValues
end

-- The compiled route may outlive a slot rebuild. Check the live binding,
-- then consume the bar's current value only while both caches still agree.
-- Any invalidation, pending power drain or incomplete payload stays with
-- UpdatePowerTextValues, including its type/maximum and color repairs.
PowerText._hotRuntime = UpdatePowerRuntime
PowerText._dirtyHealthMask = TEXT_DIRTY_HEALTH

function PowerText.UpdateFrequentCurrent(frame, event, unit, power, powerMax, powerType, powerToken, powerMetaChanged, powerSecret)
  local rt, mask = frame._msufTextRuntime, frame._msufTextDirtyMask
  if rt and rt.powerHot == UpdatePowerRuntime and rt.powerFrequentCurrent
    and (not mask or mask == TEXT_DIRTY_HEALTH)
    and event == "UNIT_POWER_FREQUENT" and powerMetaChanged == false and unit ~= nil
    and issecretvalue(powerMax) ~= true and powerMax == nil
    and frame._msufTextPowerTypeKnown == true and frame._msufTextPowerTypeUnit == unit
    and issecretvalue(powerType) ~= true and issecretvalue(powerToken) ~= true
    and (powerType ~= nil or powerToken ~= nil)
    and frame._msufTextPowerType == powerType and frame._msufTextPowerToken == powerToken then
    local byType = rt.powerColorByType
    if byType == "STATIC" or (frame._msufPowerTextColorInitialized == true
      and ((byType == false and frame._msufPowerTextColorType == false)
        or (byType == true and frame._msufPowerTextColorType == powerType
          and frame._msufPowerTextColorToken == powerToken))) then
      local secret = powerSecret
      if secret == nil then secret = issecretvalue(power) == true end
      if secret or power ~= nil then
        local slot = rt.powerSlots[1]
        rt.healthMissing = nil
        rt._lastPowerRaw, rt._lastPowerMaxRaw = power, nil
        slot.secretWriter(slot, power, nil, nil, true, rt, secret, false, false)
        return
      end
    end
  end
  return UpdatePowerTextValues(frame, event, unit, power, powerMax, powerType, powerToken, powerMetaChanged)
end

function PowerText.SelectEventUpdate(frame, spec, event, update)
  -- The explicit realtime player option promises event-accurate text. Keep
  -- UNIT_POWER_FREQUENT on the direct compiled Power -> PowerText route so the
  -- text consumes the value the bar already resolved in this event. Ordinary
  -- power text remains on the shared 250 ms coalescer.
  if event == "UNIT_POWER_FREQUENT"
    and spec and spec.power and spec.power.frequent == true and spec.power.realtimeText ~= false then
    local rt = frame and frame._msufTextRuntime
    if rt and rt.powerHot == UpdatePowerRuntime and rt.powerFrequentCurrent then return PowerText.UpdateFrequentCurrent end
    return UpdatePowerTextValues
  end
  if event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT" then
    local rt = frame and frame._msufTextRuntime
    -- SelectEventUpdate rationale: docs/uf-responsibility-notes.md.
    if spec and spec.scope == "group" and rt and rt.powerHotFromPercent then
      return UpdatePowerTextValues
    end
    return rt and rt.powerDirty or MarkPowerTextDirty
  end
  return update
end

function PowerText.Disable(frame)
  CancelDirtyTextFrame(frame, TEXT_DIRTY_POWER)
  SetShownCached(frame and frame.powerTextLeft, false)
  SetShownCached(frame and frame.powerTextCenter, false)
  SetShownCached(frame and frame.powerTextRight, false)
end

HealthText.MarkValueDirty = MarkHealthTextDirty
HealthText.MarkGroupValueDirty = MarkGroupHealthTextDirty
PowerText.MarkValueDirty = MarkPowerTextDirty
HealthText.NoDispatchUpdates = {
  [MarkHealthTextDirty] = true,
  [MarkGroupHealthTextDirty] = true,
}
-- Core may omit a repeated UNIT_HEALTH marker while either mask containing the
-- health bit is already pending. The deferred writer rereads the latest unit
-- values at drain time, so repeated markers carry no event payload or state.
HealthText.DirtyGateUpdates = {
  [MarkHealthTextDirty] = true,
  [MarkGroupHealthTextDirty] = true,
}
PowerText.NoDispatchUpdates = { [MarkPowerTextDirty] = true }

PowerText.Routes = { basic = true, identity = true }
UF.RegisterElement("PowerText", PowerText)

local InlineToT = {}

local inlineToTDriver
local inlineToTOwner
local inlineToTUnit
local inlineToTEvents

local function InlineToTNeedsColorEvents(inline)
  return inline and ((inline.colorMode and inline.colorMode ~= "DEFAULT")
    or inline.targetNameClassColor == true
    or inline.targetNameNpcColor == true
    or inline.targetNameNpcClassColor == true
    or inline.totNameClassColor == true
    or inline.totNameNpcColor == true
    or inline.totNameNpcClassColor == true)
end

local function UnbindInlineToTDriver()
  if inlineToTDriver and inlineToTDriver.UnregisterAllEvents then
    inlineToTDriver:UnregisterAllEvents()
  end
end

local function BindInlineToTDriver()
  if not (inlineToTDriver and inlineToTOwner and inlineToTUnit and inlineToTEvents) then return end
  inlineToTDriver:UnregisterAllEvents()
  local checkRegistered = inlineToTDriver.IsEventRegistered
  for i = 1, #inlineToTEvents do
    local ev = inlineToTEvents[i]
    inlineToTDriver:RegisterUnitEvent(ev, inlineToTUnit)
    if checkRegistered then
      local reg, filter = checkRegistered(inlineToTDriver, ev)
      if not (reg and issecretvalue(filter) ~= true and filter == inlineToTUnit) then
        inlineToTDriver:UnregisterEvent(ev)
      end
    end
  end
end

local function OnInlineToTOwnerHide(self)
  if inlineToTOwner == self then
    UnbindInlineToTDriver()
  end
end

local function OnInlineToTOwnerShow(self)
  if inlineToTOwner ~= self then return end
  local active = self._msufActiveElements
  if active and active.InlineToT == true then
    BindInlineToTDriver()
  end
end

local function ClearInlineToTDriver(owner)
  if owner ~= nil and inlineToTOwner ~= owner then return end
  UnbindInlineToTDriver()
  inlineToTOwner = nil
  inlineToTUnit = nil
  inlineToTEvents = nil
end

local function ConfigureInlineToTDriver(frame, spec)
  local inline = spec and spec.text and spec.text.inlineToT
  if not InlineEnabled(frame, spec) then
    ClearInlineToTDriver(frame)
    return false
  end
  if not inlineToTDriver then
    if type(CreateFrame) ~= "function" then return false end
    inlineToTDriver = CreateFrame("Frame")
    inlineToTDriver:SetScript("OnEvent", function(_, event, unit)
      local owner = inlineToTOwner
      local active = owner and owner._msufActiveElements
      if not (owner and active and active.InlineToT == true) then return end
      if owner.IsShown and not owner:IsShown() then return end
      if issecretvalue(unit) == true or (unit ~= nil and unit ~= inlineToTUnit) then return end
      InlineToT.Update(owner, event, unit or inlineToTUnit)
    end)
  end
  if not frame._msufInlineToTLifecycleHooked and frame.HookScript then
    frame._msufInlineToTLifecycleHooked = true
    frame:HookScript("OnHide", OnInlineToTOwnerHide)
    frame:HookScript("OnShow", OnInlineToTOwnerShow)
  end

  inlineToTOwner = frame
  inlineToTUnit = inline.unit or "targettarget"
  inlineToTEvents = InlineToTNeedsColorEvents(inline) and EventLists.INLINE_COLOR_UNITLESS_EVENTS or EventLists.INLINE_NAME_UNITLESS_EVENTS
  if frame.IsShown and not frame:IsShown() then
    UnbindInlineToTDriver()
  else
    BindInlineToTDriver()
  end
  return true
end

function InlineToT.IsEnabled(frame, spec)
  return InlineEnabled(frame, spec) == true
end

function InlineToT.GetEvents()
  return EventLists.INLINE_TARGET_EVENTS
end

function InlineToT.GetUnitlessEvents()
  return EMPTY_EVENTS
end

function InlineToT.Apply(frame, spec)
  return ConfigureInlineToTDriver(frame, spec)
end

function InlineToT.Update(frame, event, unit)
  Text.UpdateInline(frame, event, unit)
end
InlineToT.NoDispatchUpdates = { [InlineToT.Update] = true }

function InlineToT.Disable(frame)
  ClearInlineToTDriver(frame)
  SetShownCached(frame and frame.totInlineSep, false)
  SetShownCached(frame and frame.totInlineText, false)
  SetShownCached(frame and frame._msufInlineDotsFS, false)
  if frame then
    local rt = frame._msufTextRuntime
    if rt then rt.inlineToT = nil end
    frame._msufInlineRaw, frame._msufInlineText, frame._msufInlineStamp = nil, nil, nil
    frame._msufInlineActiveDots = nil
  end
end

InlineToT.Routes = { basic = true, identity = true }
UF.RegisterElement("InlineToT", InlineToT)

BindTextDrain({
  UpdateHealthTextValues = UpdateHealthTextValues,
  UpdatePowerTextValues = UpdatePowerTextValues,
})
