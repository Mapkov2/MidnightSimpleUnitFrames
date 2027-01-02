--- UnitFrames/Range/MSUF_UF_Group_RangeFade.lua
--- Group-frame range/offline fade runtime.
---
--- Runs across many secure header children, so it uses chunked settle passes
--- and cached unit state; it must never change secure attributes in combat.
--- Runtime output is alpha only. Layout, click-cast ownership, and secure
--- header visibility stay in the group runtime/header modules.
--- Keep scan expansion budgeted; raid-sized groups multiply every range probe.

local addonName, MSUF = ...

local UF = MSUF.UF
local Appearance = UF.Appearance
local GF = MSUF.GF or {}
MSUF.GF = GF

if not (UF and UF.RegisterElement) then return end

local CreateFrame = CreateFrame
local tonumber = tonumber
local type = type
local UnitGUID = UnitGUID
local UnitInRange = UnitInRange
local UnitIsVisible = UnitIsVisible
local UnitPhaseReason = UnitPhaseReason
-- One combat-state source (Kernel/MSUF_Util.lua). Pass the event when the
-- caller runs for PLAYER_REGEN_DISABLED/ENABLED: the lockdown lags both edges.
local InCombat = MSUF.Util.InCombat
local IsInInstance = IsInInstance
local NewTimer = C_Timer.NewTimer
local GetTime = GetTime
local Scheduler = MSUF.Scheduler


local issecretvalue = issecretvalue
local caps, hasCaps = MSUF.Client.SecretCaps, MSUF.Client.HasSecretCaps
-- Lazily resolved from the shared Alpha element (load-order safe); only
-- consulted for members whose compiled spec carries oocFade.
local OocFadeMul
local IsUnitToken = UF.IsUnitToken
local FreshUnitState = UF.FreshUnitState
local ReadConnectedCached = UF.ReadConnectedCached
local ReadUnitExistsCached = UF.ReadUnitExistsCached

local RANGE_EVENTS = {
  "UNIT_IN_RANGE_UPDATE", "UNIT_PHASE",
  "UNIT_CTR_OPTIONS", "UNIT_OTHER_PARTY_CHANGED",
}
local OFFLINE_EVENTS = { "UNIT_CONNECTION" }
local RANGE_OFFLINE_EVENTS = {
  "UNIT_IN_RANGE_UPDATE", "UNIT_PHASE",
  "UNIT_CTR_OPTIONS", "UNIT_OTHER_PARTY_CHANGED",
  "UNIT_CONNECTION",
}
local RANGE_SETTLE_EVENTS = {
  "PLAYER_ENTERING_WORLD",
  "ZONE_CHANGED_NEW_AREA",
  "ENTERED_DIFFERENT_INSTANCE_FROM_PARTY",
  "PLAYER_DIFFICULTY_CHANGED",
  "PLAYER_REGEN_ENABLED",
}
local RANGE_SETTLE_EVENT = {
  PLAYER_ENTERING_WORLD = true,
  ZONE_CHANGED_NEW_AREA = true,
  ENTERED_DIFFERENT_INSTANCE_FROM_PARTY = true,
  PLAYER_DIFFICULTY_CHANGED = true,
  PLAYER_REGEN_ENABLED = true,
}
local PVP_RANGE_CONTEXT_EVENT = {
  PLAYER_ENTERING_WORLD = true,
  ZONE_CHANGED_NEW_AREA = true,
}
local EMPTY_EVENTS = {}
local RANGE_SETTLE_CHUNK_SIZE = 12
-- When each offline member dropped, by GUID: a roster change can move the player to another token or frame.
local offlineSince, offlineGUIDByFrame = {}, {}

local GroupRangeFade = {}

function GroupRangeFade.IsEnabled(frame, spec)
  return spec and spec.scope == "group" and spec.group
    and (spec.group.rangeFadeEnabled == true or spec.group.hideOfflineEnabled == true
      or spec.group.offlineFadeEnabled == true
      -- Out-of-combat fade needs this element as the member-frame alpha
      -- writer even when every range/offline feature is off.
      or (spec.alpha and spec.alpha.oocFade == true))
end

function GroupRangeFade.GetUnitlessEvents(frame, spec)
  return EMPTY_EVENTS
end

local SafeBool = MSUF.Secrets.PlainBool

-- Blizzard treats UNIT_IN_RANGE_UPDATE as a wake-up and re-reads the bound
-- unit. Issue #128 reports a PvP-instance stale member result, so mirror that
-- native refresh only in Arena/Battleground instances. PvE keeps its
-- existing precompiled direct-event callback with no additional hotpath work.
local pvpRangeEventRequery = false
local function RefreshPVPRangeEventMode()
  local active = false
  if not IsInInstance then
    if pvpRangeEventRequery == active then return false end
    pvpRangeEventRequery = active
    return true
  end
  local _, instanceType = IsInInstance()
  if issecretvalue(instanceType) ~= true and type(instanceType) == "string" then
    active = instanceType == "pvp" or instanceType == "arena"
  end
  if pvpRangeEventRequery == active then return false end
  pvpRangeEventRequery = active
  return true
end

local function UnitEventMatchesFrame(frame, unit)
  if unit == nil then return true end
  if issecretvalue(unit) == true then return false end
  if type(unit) ~= "string" then return false end
  if unit == "" then return true end
  local frameUnit = frame and frame.MSUFUnitKey
  return type(frameUnit) == "string"
    and frameUnit ~= ""
    and frameUnit == unit
end

local function FrameVisible(frame)
  return not (frame and frame.IsVisible) or frame:IsVisible()
end

local function ClearRange(frame)
  if not frame then return end
  frame._msufGFRangeUnit = frame.MSUFUnitKey
  frame._msufGFRangeKnown = nil
  frame._msufGFInRangeRaw = nil
  frame._msufGFRangeSecret = nil
  frame._msufGFRangeCacheable = nil
  frame._msufGFRangePlayerUnit = nil
  frame._msufGFRangeIsPlayerUnit = nil
  frame._msufGFRangePresenceUnit = nil
  frame._msufGFRangePresenceKnown = nil
  frame._msufGFRangeNotPresent = nil
  frame._msufGFRangePhaseNotPresent = nil
  frame._msufGFRangeVisibilityNotPresent = nil
  frame._msufGFOfflineUnit = nil
  frame._msufGFOfflineGone = nil
end

local RemoveOfflineDelayFrame

local function ClearOfflineDelay(frame, rebind)
  if not frame then return end
  if frame._msufGFOfflineDelayPending ~= true
    and frame._msufGFOfflineDelayReady ~= true
    and frame._msufGFOfflineDelayUnit == nil then
    return
  end
  if RemoveOfflineDelayFrame then
    RemoveOfflineDelayFrame(frame)
  end
  local guid = offlineGUIDByFrame[frame]
  if guid then
    offlineGUIDByFrame[frame] = nil
    if not rebind then offlineSince[guid] = nil end
  end
  frame._msufGFOfflineDelayUnit = nil
  frame._msufGFOfflineSince = nil
  frame._msufGFOfflineDelayPending = nil
  frame._msufGFOfflineDelayReady = nil
  frame._msufGFOfflineDelayReadyAt = nil
end

local function StoreRange(frame, inRange)
  if not frame then return false end
  local unit = frame.MSUFUnitKey
  if not IsUnitToken(unit) then
    local oldUnit = frame._msufGFRangeUnit
    local oldKnown = frame._msufGFRangeKnown
    local oldRaw = frame._msufGFInRangeRaw
    local hadState = oldUnit ~= nil
      or oldKnown ~= nil
      or issecretvalue(oldRaw) == true or oldRaw ~= nil
    frame._msufGFRangeUnit = nil
    frame._msufGFRangeKnown = nil
    frame._msufGFInRangeRaw = nil
    frame._msufGFRangeSecret = nil
    frame._msufGFRangeCacheable = nil
    return hadState
  end
  local oldUnit = frame._msufGFRangeUnit
  local unitChanged = oldUnit ~= unit
  frame._msufGFRangeUnit = unit

  local inRangeSecret = issecretvalue(inRange) == true
  if inRangeSecret then
    frame._msufGFRangeKnown = true
    frame._msufGFInRangeRaw = inRange
    frame._msufGFRangeSecret = true
    frame._msufGFRangeCacheable = nil
    return true, inRange, true
  end
  if inRange == nil then
    if not unitChanged and frame._msufGFRangeKnown == nil and frame._msufGFInRangeRaw == nil then
      return false
    end
    frame._msufGFRangeKnown = nil
    frame._msufGFInRangeRaw = nil
    frame._msufGFRangeSecret = nil
    frame._msufGFRangeCacheable = nil
    return true
  end

  if not unitChanged and frame._msufGFRangeCacheable == true
    and frame._msufGFRangeKnown == true and frame._msufGFInRangeRaw == inRange then
    return false
  end

  frame._msufGFRangeKnown = true
  frame._msufGFInRangeRaw = inRange
  frame._msufGFRangeSecret = nil
  frame._msufGFRangeCacheable = true
  return true
end

local UnitIsPlayer = MSUF.Util.CreatePlayerUnitCheck(IsUnitToken, issecretvalue, true)

local function FrameIsPlayerUnit(frame)
  local unit = frame and frame.MSUFUnitKey
  if not IsUnitToken(unit) then
    return false
  end
  local cachedUnit = frame._msufGFRangePlayerUnit
  if cachedUnit == unit and frame._msufGFRangeIsPlayerUnit ~= nil then
    return frame._msufGFRangeIsPlayerUnit == true
  end
  local isPlayer = UnitIsPlayer(unit) == true
  frame._msufGFRangePlayerUnit = unit
  frame._msufGFRangeIsPlayerUnit = isPlayer
  return isPlayer
end

local function CompileRangeRuntime(frame, spec)
  if not frame then return end
  local cfg = spec and spec.group
  local enabled = cfg and (cfg.rangeFadeEnabled == true or cfg.hideOfflineEnabled == true
    or cfg.offlineFadeEnabled == true)
  frame._msufGFRangeRuntimeEnabled = enabled == true or nil
  frame._msufGFRangeFadeEnabled = cfg and cfg.rangeFadeEnabled == true or nil
  frame._msufGFRangeLayerHealth = cfg and cfg.rangeFadeLayerMode == "health" or nil
  frame._msufGFRangeFadeAlphaValue = cfg and (tonumber(cfg.rangeFadeAlpha) or 0.4) or 0.4
  frame._msufGFHideOfflineEnabled = cfg and cfg.hideOfflineEnabled == true or nil
  frame._msufGFOfflineFadeEnabled = cfg and cfg.offlineFadeEnabled == true or nil
  frame._msufGFHideOfflineInCombat = cfg and cfg.hideOfflineInCombat == true or nil
  frame._msufGFOfflineAlphaValue = cfg and (tonumber(cfg.offlineAlpha) or 0.5) or 0.5
  frame._msufGFOfflineDelayValue = cfg and (tonumber(cfg.hideOfflineDelay) or 0) or 0
end

local function ClearRangeRuntime(frame)
  if not frame then return end
  frame._msufGFRangeRuntimeEnabled = nil
  frame._msufGFRangeFadeEnabled = nil
  frame._msufGFRangeLayerHealth = nil
  frame._msufGFRangeFadeAlphaValue = nil
  frame._msufGFHideOfflineEnabled = nil
  frame._msufGFOfflineFadeEnabled = nil
  frame._msufGFHideOfflineInCombat = nil
  frame._msufGFOfflineAlphaValue = nil
  frame._msufGFOfflineDelayValue = nil
end

function GroupRangeFade.GetEvents(frame, spec)
  local cfg = spec and spec.group
  local range = cfg and cfg.rangeFadeEnabled == true
  local offline = cfg and (cfg.hideOfflineEnabled == true or cfg.offlineFadeEnabled == true)
  if range and offline then
    return RANGE_OFFLINE_EVENTS
  elseif range then
    return RANGE_EVENTS
  elseif offline then
    return OFFLINE_EVENTS
  end
  return EMPTY_EVENTS
end

-- RegisterUnitEvent filters these events to the frame's bound unit before the
-- handler runs. Ignore the event unit itself: UNIT_IN_RANGE_UPDATE can carry a
-- secret unit payload in restricted content, while its inRange payload is safe
-- to forward into the secret-aware alpha path.
local function FilteredRangeEventUpdate(frame, event, _unit, inRange)
  return GroupRangeFade.Update(frame, event, nil, inRange)
end

local FilteredPVPRangeEventUpdate

local function FilteredUnitEventUpdate(frame, event)
  return GroupRangeFade.Update(frame, event, nil)
end

function GroupRangeFade.SelectEventUpdate(frame, _spec, event)
  if event == "UNIT_IN_RANGE_UPDATE" then
    local pvp = pvpRangeEventRequery == true and FilteredPVPRangeEventUpdate ~= nil
    if frame then frame._msufGFRangeEventHandlerPVP = pvp or nil end
    if pvp then return FilteredPVPRangeEventUpdate end
    return FilteredRangeEventUpdate
  end
  return FilteredUnitEventUpdate
end
GroupRangeFade.NoDispatchUpdates = {
  [FilteredRangeEventUpdate] = true,
  [FilteredUnitEventUpdate] = true,
}

local ApplyAlpha
local rangeSettleQueued
local rangeSettleCursor
local rangeSettleAfterCombat
local rangeSettleTimer
local offlineCombatRegistrationCount = 0
local offlineCombatDriverRegistered
local rangeSettleFrames = {}
local rangeSettleIndex = {}
local settleDriver
local FlushRangeSettle

local function SettleFlushOnUpdate(self)
  if self then
    self:SetScript("OnUpdate", nil)
  end
  FlushRangeSettle()
end

local function QueueRangeSettleNextFrame()
  if settleDriver and settleDriver.SetScript then
    settleDriver:SetScript("OnUpdate", SettleFlushOnUpdate)
    return true
  end
  return false
end

local function PollCurrentRange(unit)
  if not (UnitInRange and IsUnitToken(unit)) then
    return nil, false
  end
  local inRange, checked = UnitInRange(unit)
  if issecretvalue(checked) == true then
    return inRange, true
  end
  if checked == true or checked == 1 then
    return inRange, true
  end
  return nil, false
end

-- UnitInRange can briefly retain a positive result across an instance portal.
-- Blizzard treats a known UnitPhaseReason as its separate "not present" state,
-- so keep that rare identity signal ahead of the geometric range result. The
-- reason itself may be secret in restricted content; never compare or cache it
-- in that case and keep using the native secret-safe range path instead.
local function ReadRangePresence(unit)
  if not IsUnitToken(unit) then
    return nil, false
  end

  local notVisible
  if UnitIsVisible then
    local visible = UnitIsVisible(unit)
    if issecretvalue(visible) ~= true and type(visible) == "boolean" then
      notVisible = visible == false
    end
  end

  local phaseNotPresent
  if UnitPhaseReason then
    local reason = UnitPhaseReason(unit)
    if issecretvalue(reason) == true then
      return notVisible == true and true or nil, notVisible == true,
        nil, notVisible == true and true or nil
    end
    phaseNotPresent = reason ~= nil
    return notVisible == true or phaseNotPresent, true,
      phaseNotPresent and true or nil, notVisible == true and true or nil
  end
  if notVisible ~= nil then
    return notVisible, true, nil, notVisible == true and true or nil
  end
  return nil, false, nil, nil
end

local function RefreshRangePresence(frame)
  local unit = frame and frame.MSUFUnitKey
  if not IsUnitToken(unit) then
    return false, nil, false
  end

  local notPresent, known, phaseNotPresent, visibilityNotPresent
  if FrameIsPlayerUnit(frame) then
    notPresent, known = false, true
  else
    notPresent, known, phaseNotPresent, visibilityNotPresent = ReadRangePresence(unit)
  end

  local changed = frame._msufGFRangePresenceUnit ~= unit
    or (frame._msufGFRangePresenceKnown == true) ~= (known == true)
    or (known == true and frame._msufGFRangeNotPresent ~= notPresent)
  frame._msufGFRangePresenceUnit = unit
  frame._msufGFRangePresenceKnown = known == true or nil
  frame._msufGFRangePhaseNotPresent = phaseNotPresent == true or nil
  frame._msufGFRangeVisibilityNotPresent = visibilityNotPresent == true or nil
  if known == true then
    frame._msufGFRangeNotPresent = notPresent == true
  else
    frame._msufGFRangeNotPresent = nil
  end
  return changed, notPresent, known
end

local function PresenceForcesOutOfRange(frame)
  return frame and frame._msufGFRangePresenceUnit == frame.MSUFUnitKey
    and frame._msufGFRangePresenceKnown == true
    and frame._msufGFRangeNotPresent == true
end

local function RefreshRangeVisibilityEdge(frame)
  if not (frame and frame._msufGFRangePresenceUnit == frame.MSUFUnitKey
      and frame._msufGFRangeVisibilityNotPresent == true and UnitIsVisible) then
    return false
  end
  local visible = UnitIsVisible(frame.MSUFUnitKey)
  if issecretvalue(visible) == true or visible ~= true then return false end
  -- This is the one recovery edge that is allowed to leave the normal range
  -- hotpath: refresh both presence signals once so a stale phase reason cannot
  -- keep the frame faded after visibility returns.
  local phaseNotPresent
  local phaseKnown = UnitPhaseReason == nil
  if UnitPhaseReason then
    local reason = UnitPhaseReason(frame.MSUFUnitKey)
    if issecretvalue(reason) ~= true then
      phaseNotPresent = reason ~= nil
      phaseKnown = true
    end
  end
  frame._msufGFRangeVisibilityNotPresent = nil
  frame._msufGFRangePhaseNotPresent = phaseKnown and phaseNotPresent == true and true or nil
  if phaseKnown then
    frame._msufGFRangePresenceKnown = true
    frame._msufGFRangeNotPresent = phaseNotPresent == true
  else
    frame._msufGFRangePresenceKnown = nil
    frame._msufGFRangeNotPresent = nil
  end
  return true
end

-- PvP-only compiled event route. Retail's CompactUnitFrame ignores the event
-- boolean and refreshes UnitInRange(displayedUnit); use the same wake-up model
-- for the bound secure-header token without inspecting protected returns.
FilteredPVPRangeEventUpdate = function(frame, event, _unit, inRange)
  local playerUnit = FrameIsPlayerUnit(frame)
  local value = playerUnit and true or inRange
  local presenceBlocksRange = false
  if not playerUnit and PresenceForcesOutOfRange(frame) then
    RefreshRangeVisibilityEdge(frame)
    if PresenceForcesOutOfRange(frame) then
      value = false
      presenceBlocksRange = true
    end
  end
  if not playerUnit and not presenceBlocksRange then
    local refreshed, checked = PollCurrentRange(frame and frame.MSUFUnitKey)
    if checked or (caps and issecretvalue(value) and not hasCaps(value, caps.Toggle)) then value = refreshed end
  end
  local changed, rangeValue, rangeSecret = StoreRange(frame, value)
  if changed then ApplyAlpha(frame, event, rangeValue, rangeSecret) end
  return changed
end
GroupRangeFade.NoDispatchUpdates[FilteredPVPRangeEventUpdate] = true

local function RefreshSettledRange(frame)
  if not (frame and frame._msufGFRangeRuntimeEnabled == true) then
    return
  end
  if frame._msufGFRangeFadeEnabled ~= true then
    ApplyAlpha(frame, "MSUF_GF_RANGE_SETTLE")
    return
  end
  RefreshRangePresence(frame)
  local value, checked
  if FrameIsPlayerUnit(frame) then
    value, checked = true, true
  elseif PresenceForcesOutOfRange(frame) then
    value, checked = false, true
  else
    value, checked = PollCurrentRange(frame.MSUFUnitKey)
    if not checked then
      value = nil
    end
  end
  local changed, rangeValue, rangeSecret = StoreRange(frame, value)
  if changed then
    ApplyAlpha(frame, nil, rangeValue, rangeSecret)
  end
end

local function RefreshPresenceEventRange(frame)
  local presenceChanged, notPresent, presenceKnown = RefreshRangePresence(frame)
  if presenceKnown == true and notPresent == true then
    return StoreRange(frame, false)
  end
  -- A known, unchanged present state cannot alter the cached range. Unknown
  -- (including secret) presence conservatively reuses the native range probe.
  if presenceChanged ~= true and presenceKnown == true then
    return false
  end
  local value, checked = PollCurrentRange(frame and frame.MSUFUnitKey)
  if not checked then value = nil end
  return StoreRange(frame, value)
end

function UF.FlushDeferredGroupRangeSettle(frame)
  if not (frame and frame._msufGFRangeSettleDeferred == true) then return false end
  RefreshSettledRange(frame)
  frame._msufGFRangeSettleDeferred = nil
  return true
end

function UF.DiscardDeferredGroupRangeSettle(frame)
  if not frame then return false end
  local deferred = frame._msufGFRangeSettleDeferred == true
  frame._msufGFRangeSettleDeferred = nil
  return deferred
end

FlushRangeSettle = function()
  rangeSettleTimer = nil
  if InCombat() then
    rangeSettleQueued = nil
    rangeSettleCursor = nil
    rangeSettleAfterCombat = true
    return
  end
  rangeSettleAfterCombat = nil

  local list = rangeSettleFrames
  local last = #list
  if last > 0 then
    local i = rangeSettleCursor or 1
    local processed = 0
    local live = GF and GF.frames
    while i <= last and processed < RANGE_SETTLE_CHUNK_SIZE do
      local frame = list[i]
      if frame and (not live or live[frame] == true) then
        RefreshSettledRange(frame)
        processed = processed + 1
      end
      i = i + 1
    end
    if i <= last then
      rangeSettleCursor = i
      if QueueRangeSettleNextFrame() then
        return
      end
      FlushRangeSettle()
      return
    end
    rangeSettleQueued = nil
    rangeSettleCursor = nil
    return
  end
  rangeSettleQueued = nil
  rangeSettleCursor = nil
end

local function CancelRangeSettle()
  if rangeSettleTimer then
    rangeSettleTimer:Cancel()
  end
  rangeSettleTimer = nil
  rangeSettleQueued = nil
  rangeSettleCursor = nil
  rangeSettleAfterCombat = nil
  if settleDriver and settleDriver.SetScript then
    settleDriver:SetScript("OnUpdate", nil)
  end
end

local function QueueRangeSettle(delay)
  if InCombat() then
    rangeSettleAfterCombat = true
    return
  end
  if rangeSettleQueued then
    return
  end
  rangeSettleQueued = true
  rangeSettleCursor = 1
  delay = delay or 0
  if delay <= 0 and QueueRangeSettleNextFrame() then
    return
  end
  if delay <= 0 then
    FlushRangeSettle()
    return
  end
  rangeSettleTimer = NewTimer(delay, FlushRangeSettle)
end

local settleDriverRegistered
local settleRegistrationCount = 0

local function PVPRangeEventRouteStale(frame)
  return frame and frame._msufGFRangeFadeEnabled == true and FrameVisible(frame)
    and frame._msufCoreRangeEventConfigured == true
    and (frame._msufGFRangeEventHandlerPVP == true) ~= (pvpRangeEventRequery == true)
end

local function RefreshPVPRangeEventRoute(frame)
  if not PVPRangeEventRouteStale(frame) then return false end
  local refresh = UF and UF.RefreshFrameUnitEventRouting
  if type(refresh) ~= "function" then return false end
  refresh(frame)
  return true
end

local function RefreshPVPRangeEventRoutes()
  local live = GF and GF.frames
  local needed = false
  for i = 1, #rangeSettleFrames do
    local frame = rangeSettleFrames[i]
    if frame and (not live or live[frame] == true) and PVPRangeEventRouteStale(frame) then
      needed = true
      break
    end
  end
  if not needed then return false end

  local beginBatch = UF and UF.BeginEventRegistrationBatch
  local endBatch = UF and UF.EndEventRegistrationBatch
  local batched = type(beginBatch) == "function" and type(endBatch) == "function"
  if batched then beginBatch() end
  local changed = false
  for i = 1, #rangeSettleFrames do
    local frame = rangeSettleFrames[i]
    if frame and (not live or live[frame] == true) then
      changed = RefreshPVPRangeEventRoute(frame) or changed
    end
  end
  if batched then endBatch() end
  return changed
end

local function RefreshOfflineCombatVisibility(event)
  if offlineCombatRegistrationCount <= 0 then
    return
  end
  local live = GF and GF.frames
  for i = 1, #rangeSettleFrames do
    local frame = rangeSettleFrames[i]
    if frame
      and frame._msufGFOfflineCombatRegistered == true
      and (not live or live[frame] == true) then
      ApplyAlpha(frame, event)
    end
  end
end

local function SettleDriverOnEvent(_, event)
  if settleRegistrationCount > 0 and PVP_RANGE_CONTEXT_EVENT[event] then
    if RefreshPVPRangeEventMode() then RefreshPVPRangeEventRoutes() end
  end
  if event == "PLAYER_REGEN_DISABLED" then
    RefreshOfflineCombatVisibility(event)
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then
    RefreshOfflineCombatVisibility(event)
  end
  if event ~= "PLAYER_REGEN_ENABLED" or rangeSettleAfterCombat == true then
    QueueRangeSettle(event == "PLAYER_ENTERING_WORLD" and 0.2 or 0)
  end
end

local function EnsureSettleDriver()
  if settleDriver or not CreateFrame then
    return settleDriver
  end
  settleDriver = CreateFrame("Frame")
  settleDriver:SetScript("OnEvent", SettleDriverOnEvent)
  return settleDriver
end

local function RefreshSettleDriver()
  if not settleDriver and settleRegistrationCount <= 0 then
    return
  end
  local driver = EnsureSettleDriver()
  if not driver then
    return
  end
  local want = settleRegistrationCount > 0
  if want ~= settleDriverRegistered then
    if want then
      RefreshPVPRangeEventMode()
      for i = 1, #RANGE_SETTLE_EVENTS do
        driver:RegisterEvent(RANGE_SETTLE_EVENTS[i])
      end
    else
      for i = 1, #RANGE_SETTLE_EVENTS do
        driver:UnregisterEvent(RANGE_SETTLE_EVENTS[i])
      end
      for k in pairs(offlineSince) do offlineSince[k] = nil end
      pvpRangeEventRequery = false
    end
    settleDriverRegistered = want
  end
  local wantCombat = offlineCombatRegistrationCount > 0
  if wantCombat ~= offlineCombatDriverRegistered then
    if wantCombat then
      driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    else
      driver:UnregisterEvent("PLAYER_REGEN_DISABLED")
    end
    offlineCombatDriverRegistered = wantCombat
  end
end

local function AddSettleFrame(frame)
  if not frame or rangeSettleIndex[frame] then
    return
  end
  local n = #rangeSettleFrames + 1
  rangeSettleFrames[n] = frame
  rangeSettleIndex[frame] = n
end

local function RemoveSettleFrame(frame)
  local i = frame and rangeSettleIndex[frame]
  if not i then
    return
  end
  local last = #rangeSettleFrames
  local tail = rangeSettleFrames[last]
  rangeSettleFrames[i] = tail
  rangeSettleFrames[last] = nil
  rangeSettleIndex[frame] = nil
  if tail and tail ~= frame then
    rangeSettleIndex[tail] = i
  end
end

local function SetSettleRegistration(frame, active)
  if not frame then
    return
  end
  active = active == true
  local combatActive = active
    and frame._msufGFHideOfflineEnabled == true
    and frame._msufGFHideOfflineInCombat ~= true
  local wasCombatActive = frame._msufGFOfflineCombatRegistered == true
  if wasCombatActive ~= combatActive then
    offlineCombatRegistrationCount = offlineCombatRegistrationCount + (combatActive and 1 or -1)
    if offlineCombatRegistrationCount < 0 then
      offlineCombatRegistrationCount = 0
    end
    frame._msufGFOfflineCombatRegistered = combatActive or nil
  end
  local wasActive = frame._msufGFRangeSettleRegistered == true
  if wasActive == active then
    if wasCombatActive ~= combatActive then
      RefreshSettleDriver()
    end
    return
  end
  settleRegistrationCount = settleRegistrationCount + (active and 1 or -1)
  if settleRegistrationCount < 0 then
    settleRegistrationCount = 0
  end
  frame._msufGFRangeSettleRegistered = active or nil
  if active then
    AddSettleFrame(frame)
  else
    RemoveSettleFrame(frame)
  end
  if settleRegistrationCount <= 0 then
    CancelRangeSettle()
  end
  RefreshSettleDriver()
end

local function RangeSettleOnShow(self)
  -- HookScript persists for the frame lifetime. Once both range fade and
  -- offline handling are disabled, leave this hook as a single guard instead
  -- of entering header-rebind detection and settled-range evaluation.
  if not self or self._msufGFRangeRuntimeEnabled ~= true then return end
  SetSettleRegistration(self, self and self._msufGFRangeRuntimeEnabled == true)
  RefreshPVPRangeEventRoute(self)
  local isRebinding = GF and GF.IsHeaderLayoutRebindActive
  if type(isRebinding) == "function" and isRebinding(self) == true then
    self._msufGFRangeSettleDeferred = true
    return
  end
  self._msufGFRangeSettleDeferred = nil
  RefreshSettledRange(self)
end

local function RangeSettleOnHide(self)
  SetSettleRegistration(self, false)
end

local function HookRangeSettleVisibility(frame)
  if not (frame and frame.HookScript) or frame._msufGFRangeSettleVisibilityHooked == true then
    return
  end
  frame._msufGFRangeSettleVisibilityHooked = true
  frame:HookScript("OnShow", RangeSettleOnShow)
  frame:HookScript("OnHide", RangeSettleOnHide)
end

local function SetAlphaCached(region, alpha, key, force)
  if region and region.SetAlpha and (force == true or region[key] ~= alpha) then
    region:SetAlpha(alpha)
    region[key] = alpha
  end
end

local function SetFrameAlphaCached(frame, alpha)
  if not frame then return end
  if frame._msufAppearance then
    Appearance.WriteNumber(frame, alpha, "_msufGFRangeFrameAlpha")
  elseif frame._msufGFRangeFrameAlpha ~= alpha then
    frame:SetAlpha(alpha)
    frame._msufGFRangeFrameAlpha = alpha
  end
end

local function ClearAlphaCaches(frame)
  if not frame then return end
  frame._msufGFRangeFrameAlpha = nil
  frame._msufGFRangeFrameBool = nil
  frame._msufGFRangeFrameBoolIn = nil
  frame._msufGFRangeFrameBoolOut = nil
  frame._msufGFRangeHealthAlpha = nil
  frame._msufGFRangeHealthBool = nil
  frame._msufGFRangeHealthBoolSecret = nil
  -- _msufGFRangeHealthBoolIn stays: it tells ApplyHealthRangeAlpha that the layers hold a boolean write.
  frame._msufGFRangeHealthBoolOut = nil
end

local function StatusTexture(bar)
  if not (bar and bar.GetStatusBarTexture) then
    return nil
  end
  local tex = bar._msufGFStatusBarTextureWidget
  if tex == nil then
    tex = bar:GetStatusBarTexture()
    bar._msufGFStatusBarTextureWidget = tex or false
  end
  return tex ~= false and tex or nil
end

local function SetTextureAlpha(tex, alpha, key, force)
  SetAlphaCached(tex, alpha, key, force)
end

local function SetTextureAlphaFromBoolean(tex, value, inAlpha, outAlpha)
  if tex and tex.SetAlphaFromBoolean then
    tex:SetAlphaFromBoolean(value, inAlpha, outAlpha)
    return true
  end
  return false
end

local function RefreshHealthVisual(frame)
  local active = frame and frame._msufActiveElements
  if active and active.GroupVisuals == true then
    local cfg
    if frame._msufGFRangeApplying == true then
      cfg = frame.MSUFSpec and frame.MSUFSpec.group
    else
      cfg = frame._msufGFVisualRuntimeGroup or (frame.MSUFSpec and frame.MSUFSpec.group)
    end
    local fn = cfg and cfg.runtimeOnRangeAlpha
    if fn then
      fn(frame, cfg)
      return true
    end
  end
  if frame and frame._msufGFRangeHealthAlpha ~= nil then
    frame._msufGFVisualHealthAlpha = nil
  end
  return false
end

-- Health change style parts (MSUF_UF_Elements_LossFx.lua) sit beside the bar.
local function ApplyHealthFxRangeAlpha(frame, alpha, force)
  local parts = frame._msufHealthFxRegions
  if parts then
    alpha = alpha * (frame._msufAlphaLastHP or 1)
    for i = 1, #parts do
      SetTextureAlpha(parts[i], alpha * (tonumber(parts[i]._msufFxStrength) or 1), "_msufGFRangeHealthFx", force)
    end
  end
end

local function ApplyHealthFxRangeBoolean(frame, value, inAlpha, outAlpha, hpAlpha)
  local applied = false
  local parts = frame._msufHealthFxRegions
  if parts then
    for i = 1, #parts do
      local strength = tonumber(parts[i]._msufFxStrength) or 1
      applied = SetTextureAlphaFromBoolean(parts[i], value,
        hpAlpha * inAlpha * strength, hpAlpha * outAlpha * strength) or applied
    end
  end
  return SetTextureAlphaFromBoolean(StatusTexture(frame.healthLossTrail), value,
    hpAlpha * inAlpha, hpAlpha * outAlpha) or applied
end

-- A color refresh paints these layers without running this element: they keep the cached range.
function GroupRangeFade.RepeatHealthFxAlpha(frame)
  local outAlpha = frame._msufGFRangeHealthBoolOut
  if outAlpha then
    ApplyHealthFxRangeBoolean(frame, frame._msufGFRangeHealthBool, frame._msufGFRangeHealthBoolIn, outAlpha, frame._msufAlphaLastHP or 1)
  elseif frame._msufGFRangeHealthAlpha then
    ApplyHealthFxRangeAlpha(frame, frame._msufGFRangeHealthAlpha, true)
  end
end

-- The fill texture keeps the HP opacity the Alpha element wrote; it fades with its bar.
local function ApplyDirectHealthRangeAlpha(frame, alpha, force)
  if not frame then
    return
  end
  local bar = frame.hpBar or frame.Health
  frame._msufGFVisualHealthAlpha = alpha
  -- The health fade (GroupVisuals) caches the same bar alpha under its own key.
  if force and bar then bar._msufGFVisualHealthAlpha = nil end
  SetAlphaCached(bar, alpha, "_msufGFRangeHealth", force)
  -- The background's colour already writes the one opacity its texture has, so its own bar fades.
  SetAlphaCached(frame.healthBackgroundBar, alpha, "_msufGFRangeHealthBg", force)
  -- The chunked/smooth loss trail is a sibling StatusBar, outside the group
  -- health fill and FX texture list. It must compose with both HP and range.
  SetAlphaCached(frame.healthLossTrail, alpha, "_msufGFRangeHealthLoss", force)
  SetTextureAlpha(StatusTexture(frame.healthLossTrail), tonumber(frame._msufAlphaLastHP) or 1,
    "_msufGFRangeHealthLossFill", force)
  if frame._msufHealthFxRegions then ApplyHealthFxRangeAlpha(frame, alpha, force) end
end

-- The shield stripes drawn over the absorb fill fade with it.
local function AbsorbStripes(frame)
  local bar = frame.absorbBar
  return bar and bar._msufFillOverlay
end

local function PredictionBaseAlpha(frame)
  return tonumber(frame and frame._msufAlphaLastPrediction) or 1
end

local function SetPredictionRangeFill(bar, alpha, force)
  if not bar then return end
  -- A later colour write carries this opacity along (SetFillColor in MSUF_UF_Elements_BarsCommon.lua).
  bar._msufFillAlpha = alpha
  SetTextureAlpha(StatusTexture(bar), alpha, "_msufGFRangePredict", force)
end

local function ApplyPredictionRangeAlpha(frame, alpha, force)
  alpha = PredictionBaseAlpha(frame) * (tonumber(alpha) or 1)
  SetPredictionRangeFill(frame.incomingHealBar, alpha, force)
  SetPredictionRangeFill(frame.absorbBar, alpha, force)
  SetTextureAlpha(AbsorbStripes(frame), alpha, "_msufGFRangePredict", force)
  SetPredictionRangeFill(frame.healAbsorbBar, alpha, force)
  SetAlphaCached(frame._msufOverAbsorbFade, alpha, "_msufGFRangePredict", force)
end

local function ApplyHealthRangeAlpha(frame, alpha)
  alpha = tonumber(alpha) or 1
  if frame._msufGFRangeHealthAlpha == alpha and frame._msufGFRangeHealthBool == nil then
    return true
  end
  -- A boolean write leaves the number caches stale: bring every layer back once, then the health fade composes.
  local force = frame._msufGFRangeHealthBoolIn ~= nil
  frame._msufGFRangeHealthAlpha = alpha
  frame._msufGFRangeHealthBool = nil
  frame._msufGFRangeHealthBoolSecret = nil
  frame._msufGFRangeHealthBoolIn = nil
  frame._msufGFRangeHealthBoolOut = nil
  if force then ApplyDirectHealthRangeAlpha(frame, alpha, true) end
  if not RefreshHealthVisual(frame) then
    ApplyDirectHealthRangeAlpha(frame, alpha)
  end
  local loss = frame._msufGFRangeTempMaxBar
  if loss then SetAlphaCached(loss, alpha, "_msufGFRangeTempMax") end
  ApplyPredictionRangeAlpha(frame, alpha, force)
  return true
end

local function ApplyOverlayRangeAlpha(frame, value, inAlpha, outAlpha, hpAlpha, predictionAlpha)
  local applied = false
  if hpAlpha then
    applied = ApplyHealthFxRangeBoolean(frame, value, inAlpha, outAlpha, hpAlpha)
    SetAlphaCached(frame.healthLossTrail, 1, "_msufGFRangeHealthLoss")
  end
  local predictionIn = predictionAlpha * inAlpha
  local predictionOut = predictionAlpha * outAlpha
  applied = SetTextureAlphaFromBoolean(StatusTexture(frame.incomingHealBar), value, predictionIn, predictionOut) or applied
  applied = SetTextureAlphaFromBoolean(StatusTexture(frame.absorbBar), value, predictionIn, predictionOut) or applied
  applied = SetTextureAlphaFromBoolean(AbsorbStripes(frame), value, predictionIn, predictionOut) or applied
  applied = SetTextureAlphaFromBoolean(StatusTexture(frame.healAbsorbBar), value, predictionIn, predictionOut) or applied
  applied = SetTextureAlphaFromBoolean(frame._msufOverAbsorbFade, value, predictionIn, predictionOut) or applied
  return applied
end

local function ApplyTempMaxHealthBoolean(bar, value, inAlpha, outAlpha)
  if bar.SetAlphaFromBoolean then
    bar:SetAlphaFromBoolean(value, inAlpha, outAlpha)
    bar._msufGFRangeTempMax = nil
    return
  end
  local safe = SafeBool(value)
  SetAlphaCached(bar, safe == false and outAlpha or inAlpha, "_msufGFRangeTempMax")
end

-- Targeted enable can reuse a bar that missed range changes while disabled.
function GroupRangeFade.AttachTempMaxHealth(frame, bar, created)
  frame._msufGFRangeTempMaxBar = bar
  local outAlpha = frame._msufGFRangeHealthBoolOut
  if outAlpha then
    ApplyTempMaxHealthBoolean(bar, frame._msufGFRangeHealthBool, frame._msufGFRangeHealthBoolIn, outAlpha)
  else
    if created then bar._msufGFRangeTempMax = 1 end
    SetAlphaCached(bar, frame._msufGFRangeHealthAlpha or 1, "_msufGFRangeTempMax")
  end
end

local function ApplyHealthRangeAlphaFromBoolean(frame, value, inAlpha, outAlpha, valueSecret)
  if valueSecret == nil then
    valueSecret = issecretvalue(value) == true
  end
  local cacheable = not valueSecret
  if cacheable
    and frame._msufGFRangeHealthBoolSecret ~= true
    and issecretvalue(frame._msufGFRangeHealthBool) ~= true
    and frame._msufGFRangeHealthBool == value
    and frame._msufGFRangeHealthBoolIn == inAlpha
    and frame._msufGFRangeHealthBoolOut == outAlpha then
    return true
  end
  frame._msufGFRangeHealthAlpha = nil
  frame._msufGFRangeHealthBool = value
  frame._msufGFRangeHealthBoolSecret = valueSecret or nil
  frame._msufGFRangeHealthBoolIn = inAlpha
  frame._msufGFRangeHealthBoolOut = outAlpha
  local refreshed = RefreshHealthVisual(frame)
  local applied = refreshed == true
  if not refreshed then
    applied = SetTextureAlphaFromBoolean(frame.hpBar or frame.Health, value, inAlpha, outAlpha)
  end
  applied = SetTextureAlphaFromBoolean(frame.healthBackgroundBar, value, inAlpha, outAlpha) or applied
  applied = ApplyOverlayRangeAlpha(frame, value, inAlpha, outAlpha, frame._msufAlphaLastHP or 1, PredictionBaseAlpha(frame)) or applied
  local loss = frame._msufGFRangeTempMaxBar
  if applied and loss then
    ApplyTempMaxHealthBoolean(loss, value, inAlpha, outAlpha)
  end
  if not applied then
    frame._msufGFRangeHealthBool = nil
    frame._msufGFRangeHealthBoolSecret = nil
    frame._msufGFRangeHealthBoolIn = nil
    frame._msufGFRangeHealthBoolOut = nil
  end
  return applied
end

-- One prediction fill just got a new colour, which replaced the opacity the client chose for it.
function GroupRangeFade.RepeatPredictionFill(frame, bar)
  local value, base = frame._msufGFRangeHealthBool, PredictionBaseAlpha(frame)
  local inAlpha, outAlpha = base * frame._msufGFRangeHealthBoolIn, base * frame._msufGFRangeHealthBoolOut
  if SetTextureAlphaFromBoolean(StatusTexture(bar), value, inAlpha, outAlpha) then return end
  local safe = SafeBool(value)
  if safe ~= nil then SetPredictionRangeFill(bar, safe and inAlpha or outAlpha, true) end
end

-- Prediction replaces fills and color refreshes also repaint health change effects.
-- Reuse the cached range without sampling the unit or restarting the settle driver.
function GroupRangeFade.RecomposePredictionAlpha(frame, hpAlpha, predictionAlpha)
  if not frame then return false end
  local inAlpha = frame._msufGFRangeHealthBoolIn
  local outAlpha = frame._msufGFRangeHealthBoolOut
  if inAlpha ~= nil and outAlpha ~= nil then
    local value = frame._msufGFRangeHealthBool
    if ApplyOverlayRangeAlpha(frame, value, inAlpha, outAlpha, hpAlpha, predictionAlpha or PredictionBaseAlpha(frame)) then return true end

    local safe = SafeBool(value)
    if safe ~= nil then
      ApplyPredictionRangeAlpha(frame, safe and inAlpha or outAlpha, true)
      return true
    end
    return false
  end

  ApplyPredictionRangeAlpha(frame, frame._msufGFRangeHealthAlpha, true)
  return true
end

local function CoreAlpha(frame)
  local alpha = frame and frame._msufAlphaRuntimeCfg
  local spec
  if alpha == nil then
    spec = frame and frame.MSUFSpec
    alpha = spec and spec.alpha
  end
  local base = 1
  if alpha and alpha.active == true then
    local element = UF.elements and UF.elements.Alpha
    if frame._msufAlphaEffective == nil and element and element.Apply then
      spec = spec or frame.MSUFSpec
      element.Apply(frame, spec)
    end
    base = tonumber(frame._msufAlphaEffective) or 1
  end
  -- Out-of-combat fade: resolved statelessly per pass (never cached on the
  -- frame), min-composed so the strongest whole-frame fade wins. Gated on
  -- the compiled flag so this warm path (per member, per range event) pays
  -- a single field test unless the member actually has the feature on.
  if alpha ~= nil and alpha.oocFade == true then
    OocFadeMul = OocFadeMul or UF.OocFadeMul
    local oocMul = OocFadeMul ~= nil and OocFadeMul(alpha) or 1
    if oocMul < base then
      base = oocMul
    end
  end
  return base
end

local function ClearFrameRangeBool(frame)
  if not frame then return end
  frame._msufGFRangeFrameBool = nil
  frame._msufGFRangeFrameBoolIn = nil
  frame._msufGFRangeFrameBoolOut = nil
end

local function ApplyFrameAlphaFromBoolean(frame, value, inAlpha, outAlpha, valueSecret)
  if not (frame and frame.SetAlphaFromBoolean) then
    return false
  end
  if valueSecret == nil then
    valueSecret = issecretvalue(value) == true
  end
  if valueSecret then
    ClearFrameRangeBool(frame)
  elseif frame._msufGFRangeFrameBool == value
    and frame._msufGFRangeFrameBoolIn == inAlpha
    and frame._msufGFRangeFrameBoolOut == outAlpha then
    return true
  end
  if frame._msufAppearance then Appearance.WriteBoolean(frame, value, inAlpha, outAlpha)
  else frame:SetAlphaFromBoolean(value, inAlpha, outAlpha) end
  frame._msufGFRangeFrameAlpha = nil
  if not valueSecret then
    frame._msufGFRangeFrameBool = value
    frame._msufGFRangeFrameBoolIn = inAlpha
    frame._msufGFRangeFrameBoolOut = outAlpha
  end
  return true
end

-- One scheduler key per delayed frame (its cached expiry callback).
local OfflineDelayExpired

local function OfflineDelayKey(frame)
  local key = frame._msufGFOfflineDelayExpiry
  if not key then
    key = function() OfflineDelayExpired(frame) end
    frame._msufGFOfflineDelayExpiry = key
  end
  return key
end

RemoveOfflineDelayFrame = function(frame)
  if not (frame and frame._msufGFOfflineDelayReadyAt) then
    return
  end
  frame._msufGFOfflineDelayReadyAt = nil
  Scheduler.CancelScheduled(frame._msufGFOfflineDelayExpiry)
end

local function QueueOfflineDelayFrame(frame, delay)
  if not frame then
    return
  end
  delay = delay or 0
  frame._msufGFOfflineDelayReadyAt = (GetTime and GetTime() or 0) + delay
  local key = OfflineDelayKey(frame)
  Scheduler.ScheduleAfter(key, delay, key)
end

OfflineDelayExpired = function(frame)
  local when = frame._msufGFOfflineDelayReadyAt
  frame._msufGFOfflineDelayReadyAt = nil
  local live = GF and GF.frames
  if (live and live[frame] ~= true)
    or frame._msufGFOfflineDelayPending ~= true
    or not when then
    return
  end
  local unit = frame._msufGFOfflineDelayUnit
  frame._msufGFOfflineDelayPending = nil
  if UnitEventMatchesFrame(frame, unit) then
    frame._msufGFOfflineDelayReady = true
    if ApplyAlpha then
      ApplyAlpha(frame, "MSUF_GF_OFFLINE_DELAY")
    end
  else
    ClearOfflineDelay(frame)
  end
end

local function PlainGUID(unit)
  local guid = UnitGUID(unit)
  if issecretvalue(guid) ~= true then return guid end
end

-- Keep the old times through the entire swap, then retain only the waits still represented.
function GroupRangeFade.PruneOffline()
  if not next(offlineSince) then return end
  for guid in pairs(offlineSince) do offlineSince[guid] = nil end
  for frame, guid in pairs(offlineGUIDByFrame) do
    if frame._msufGFRangeSettleRegistered and GF.frames[frame] then
      offlineSince[guid] = frame._msufGFOfflineSince
    else
      ClearOfflineDelay(frame, true)
    end
  end
end

-- The wait counts from the disconnect: a new delay moves the deadline instead of keeping or restarting it.
local function OfflineHideReady(frame, unit)
  local delay = frame._msufGFOfflineDelayValue or 0
  local since = frame._msufGFOfflineDelayUnit == unit and frame._msufGFOfflineSince or nil
  if since and frame._msufGFOfflineDelayArmed == delay then
    return frame._msufGFOfflineDelayReady == true
  end
  local now = GetTime()
  if not since then
    local guid = PlainGUID(unit)
    offlineGUIDByFrame[frame] = guid
    since = guid and offlineSince[guid] or now
    if guid then offlineSince[guid] = since end
  end
  local left = since + delay - now
  local ready = left <= 0
  frame._msufGFOfflineDelayUnit = unit
  frame._msufGFOfflineSince = since
  frame._msufGFOfflineDelayArmed = delay
  frame._msufGFOfflineDelayPending = not ready or nil
  frame._msufGFOfflineDelayReady = ready or nil
  if ready then
    RemoveOfflineDelayFrame(frame)
  else
    QueueOfflineDelayFrame(frame, left)
  end
  return ready
end

local function OfflineGone(frame, unit, force)
  if not IsUnitToken(unit) then
    return false
  end
  if not force
    and frame._msufGFOfflineUnit == unit
    and frame._msufGFOfflineGone ~= nil then
    return frame._msufGFOfflineGone == true
  end
  frame._msufGFOfflineUnit = unit

  local offline = false
  local connected, known = ReadConnectedCached(frame, unit)
  if known == true and connected == false then
    offline = true
  else
    local exists = true
    local state = FreshUnitState(frame, unit)
    if state and state.existsKnown == true then
      exists = state.exists == true
    else
      exists = ReadUnitExistsCached(frame, unit)
    end
    offline = exists ~= true
  end
  frame._msufGFOfflineGone = offline == true
  return offline == true
end

local function BaseAlpha(frame, event)
  if not frame then return 1, false end
  local unit = frame.MSUFUnitKey
  if not IsUnitToken(unit) then
    ClearRange(frame)
    ClearOfflineDelay(frame)
    return CoreAlpha(frame), false
  end
  local rangeUnit = frame._msufGFRangeUnit
  if rangeUnit ~= unit then
    ClearRange(frame)
  end
  local base = CoreAlpha(frame)
  local hideOffline = frame._msufGFHideOfflineEnabled == true
  if not hideOffline and frame._msufGFOfflineFadeEnabled ~= true then
    if frame._msufGFOfflineDelayUnit ~= nil then ClearOfflineDelay(frame) end
    return base, false
  end
  if OfflineGone(frame, unit, event == "UNIT_CONNECTION" or event == "MSUF_APPLY") then
    -- min-composed with the ooc-aware base: the strongest whole-frame fade
    -- wins (identical to the old base * offline while base is 1).
    local offlineAlpha = frame._msufGFOfflineAlphaValue or 0.5
    if base < offlineAlpha then offlineAlpha = base end
    if not hideOffline then
      -- Fade-only: the offline state is terminal, so it needs no delay timer and
      -- no combat-transition subscription. UNIT_CONNECTION is the sole trigger.
      if frame._msufGFOfflineDelayUnit ~= nil then ClearOfflineDelay(frame) end
      return offlineAlpha, true
    end
    local hideReady = OfflineHideReady(frame, unit)
    -- PLAYER_REGEN_DISABLED re-applies every registered frame before the
    -- lockdown starts, so the event says whether combat began.
    if not InCombat(event) or frame._msufGFHideOfflineInCombat == true then
      if hideReady then
        return 0, true
      end
    end
    return offlineAlpha, true
  end
  if frame._msufGFOfflineDelayUnit ~= nil then ClearOfflineDelay(frame) end
  return base, false
end

function ApplyAlpha(frame, event, rangeValue, rangeSecret)
  local baseAlpha, baseLocked = BaseAlpha(frame, event)
  if baseLocked == true then
    if frame._msufGFRangeHealthAlpha ~= 1 or frame._msufGFRangeHealthBoolSecret == true or frame._msufGFRangeHealthBool ~= nil then
      ApplyHealthRangeAlpha(frame, 1)
    end
    ClearFrameRangeBool(frame)
    SetFrameAlphaCached(frame, baseAlpha)
    return
  end

  if frame and frame._msufGFRangeFadeEnabled == true
    and (frame._msufGFRangeKnown == true or rangeSecret == true) then
    local inRangeSecret = rangeSecret == true
    local inRange
    if inRangeSecret then
      inRange = rangeValue
    else
      inRange = frame._msufGFInRangeRaw
      inRangeSecret = frame._msufGFRangeSecret == true or issecretvalue(inRange) == true
    end
    local inRangeKnown = inRangeSecret or inRange ~= nil
    local rangeAlpha = frame._msufGFRangeFadeAlphaValue or 0.4
    if frame._msufGFRangeLayerHealth == true then
      ClearFrameRangeBool(frame)
      SetFrameAlphaCached(frame, baseAlpha)
      if inRangeKnown and ApplyHealthRangeAlphaFromBoolean(frame, inRange, 1, rangeAlpha, inRangeSecret) then
        return
      end
      local safe = SafeBool(inRange)
      if safe ~= nil then
        ApplyHealthRangeAlpha(frame, safe and 1 or rangeAlpha)
        return
      end
      if frame._msufGFRangeHealthAlpha ~= 1 or frame._msufGFRangeHealthBoolSecret == true or frame._msufGFRangeHealthBool ~= nil then
        ApplyHealthRangeAlpha(frame, 1)
      end
      return
    end
    if frame._msufGFRangeHealthAlpha ~= 1 or frame._msufGFRangeHealthBoolSecret == true or frame._msufGFRangeHealthBool ~= nil then
      ApplyHealthRangeAlpha(frame, 1)
    end
    -- min-composed out-of-range value (identical to baseAlpha * rangeAlpha
    -- while baseAlpha is 1; with an ooc-faded base the strongest fade wins).
    local outAlpha = rangeAlpha
    if baseAlpha < outAlpha then outAlpha = baseAlpha end
    if inRangeKnown and ApplyFrameAlphaFromBoolean(frame, inRange, baseAlpha, outAlpha, inRangeSecret) then
      return
    end

    local safe = SafeBool(inRange)
    if safe ~= nil then
      ClearFrameRangeBool(frame)
      SetFrameAlphaCached(frame, safe and baseAlpha or outAlpha)
      return
    end
  end

  if frame._msufGFRangeHealthAlpha ~= 1 or frame._msufGFRangeHealthBoolSecret == true or frame._msufGFRangeHealthBool ~= nil then
    ApplyHealthRangeAlpha(frame, 1)
  end
  ClearFrameRangeBool(frame)
  SetFrameAlphaCached(frame, baseAlpha)
end

function GroupRangeFade.Apply(frame)
  if frame then frame._msufGFRangeSettleDeferred = nil end
  ClearAlphaCaches(frame)
  CompileRangeRuntime(frame, frame and frame.MSUFSpec)
  HookRangeSettleVisibility(frame)
  if UF.CompileAlphaRuntime then
    UF.CompileAlphaRuntime(frame, frame and frame.MSUFSpec)
  end
  if frame then
    frame._msufUpdateGroupRangeConnection = ApplyAlpha
  end
  SetSettleRegistration(frame, frame and frame._msufGFRangeRuntimeEnabled == true and FrameVisible(frame))
  if frame then frame._msufGFRangeApplying = true end
  if FrameIsPlayerUnit(frame) then
    RefreshRangePresence(frame)
    StoreRange(frame, true)
  else
    StoreRange(frame, nil)
    RefreshSettledRange(frame)
  end
  ApplyAlpha(frame, "MSUF_APPLY")
  if frame then frame._msufGFRangeApplying = nil end
end

--- A preview scene frame (UF.ApplySceneSpec) is never out of range: no settle registration, no visibility hook, no
--- range presence. It still takes the unified alpha (health, prediction and background fills, out-of-combat fade),
--- which a frame without a unit resolves to its in-range value.
function GroupRangeFade.SceneApply(frame)
  frame._msufGFRangeSettleDeferred = nil
  ClearAlphaCaches(frame)
  CompileRangeRuntime(frame, frame.MSUFSpec)
  if UF.CompileAlphaRuntime then UF.CompileAlphaRuntime(frame, frame.MSUFSpec) end
  ApplyAlpha(frame, "MSUF_APPLY")
end

function GroupRangeFade.UpdateConnectionState(frame, event)
  ApplyAlpha(frame, event)
end

function GroupRangeFade.Update(frame, event, unit, inRange)
  local changed = false
  local rangeValue
  local rangeSecret
  if event == "UNIT_IN_RANGE_UPDATE" then
    if UnitEventMatchesFrame(frame, unit) then
      local value = inRange
      if FrameIsPlayerUnit(frame) then value = true end
      if PresenceForcesOutOfRange(frame) then
        -- The ordinary range hotpath stays unchanged. Only a currently
        -- not-present frame spends one plain visibility read to let the first
        -- valid positive range edge restore it after entering our world.
        RefreshRangeVisibilityEdge(frame)
        if PresenceForcesOutOfRange(frame) then value = false end
      end
      -- The event payload can be opaque. Re-query only that unit on its event.
      if caps and issecretvalue(value) and not hasCaps(value, caps.Toggle) then
        value = PollCurrentRange(frame.MSUFUnitKey)
      end
      changed, rangeValue, rangeSecret = StoreRange(frame, value)
    end
  elseif event == "UNIT_PHASE" or event == "UNIT_CTR_OPTIONS" or event == "UNIT_OTHER_PARTY_CHANGED" then
    if UnitEventMatchesFrame(frame, unit) then
      changed, rangeValue, rangeSecret = RefreshPresenceEventRange(frame)
    end
  elseif event == "PARTY_MEMBER_ENABLE" or event == "PARTY_MEMBER_DISABLE" then
    ClearRange(frame)
    RefreshSettledRange(frame)
    changed = true
  elseif event == "UNIT_CONNECTION" then
    changed = true
  elseif event == "MSUF_GF_UNIT_IDENTITY" then
    ClearOfflineDelay(frame, true)
    SetSettleRegistration(frame, frame and frame._msufGFRangeRuntimeEnabled == true and FrameVisible(frame))
    ClearRange(frame)
    if FrameIsPlayerUnit(frame) then
      RefreshRangePresence(frame)
      StoreRange(frame, true)
    else
      RefreshSettledRange(frame)
    end
    changed = true
  elseif event == "MSUF_GF_ONSHOW" and (frame._msufGFHideOfflineEnabled or frame._msufGFOfflineFadeEnabled) then
    -- A hidden frame gets no UNIT_CONNECTION: read the offline state again.
    frame._msufGFOfflineGone = nil
    changed = true
  elseif RANGE_SETTLE_EVENT[event] then
    if event ~= "PLAYER_REGEN_ENABLED" or rangeSettleAfterCombat == true then
      QueueRangeSettle(event == "PLAYER_ENTERING_WORLD" and 0.2 or 0)
    end
    return
  end
  if changed then
    ApplyAlpha(frame, event, rangeValue, rangeSecret)
  end
  return changed
end

function GroupRangeFade.Disable(frame)
  if frame then frame._msufGFRangeSettleDeferred = nil end
  ClearRange(frame)
  ClearOfflineDelay(frame)
  ClearAlphaCaches(frame)
  SetSettleRegistration(frame, false)
  if frame then
    frame._msufUpdateGroupRangeConnection = nil
  end
  ClearRangeRuntime(frame)
  ApplyHealthRangeAlpha(frame, 1)
  -- A released frame switches its elements off in no fixed order. Once Alpha is off, nothing takes back what is written
  -- here: composing would bring the old layout's opacity onto the next group.
  local active = frame and frame._msufActiveElements
  SetFrameAlphaCached(frame, active and active.Alpha == true and CoreAlpha(frame) or 1)
end

UF.RegisterElement("GroupRangeFade", GroupRangeFade)
