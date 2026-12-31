local addonName, MSUF = ...

local UF = MSUF.UF
if not UF then return end

-- AFK duration ledger for the status-indicator AFK timer text.
--
-- Stamps the moment a unit's AFK flag turns on, keyed by GUID so every frame
-- observing the same character (party slot, target, focus) reads one shared
-- start time. Strictly out-of-combat: entering combat cancels the refresh
-- ticker, unregisters the flags listener and hides every visible timer text,
-- so the in-combat cost is exactly zero and no restricted-identity read can
-- happen while lockdown rules are in force. Without a frame that shows the
-- timer the flags listener stays off as well. Durations whose start edge was
-- never observed (unit was already AFK when first seen, or toggled during
-- combat) stay unknown on purpose: the timer text simply does not show.
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UnitGUID = UnitGUID
local UnitIsAFK = UnitIsAFK
local UnitExists = UnitExists
local GetTime = GetTime
local C_Timer = C_Timer
local IsInRaid = IsInRaid
local type = type
local pairs = pairs
local floor = math.floor

local issecretvalue = issecretvalue
-- The status runtime shows and hides the timer text through the shared shown
-- cache (region._msufShown); a hide here has to go through it too.
local ApplyShown = MSUF.Apply.ShownPlain

local afkSince = {}        -- guid -> GetTime() stamp of the observed AFK-on edge
local attached = {}        -- frame -> true while its AFK timer text is visible
local attachedCount = 0
local waitingForStart = {} -- frame -> GUID when its AFK text paints before the start is known
local suspended = {}       -- frames hidden by combat entry, re-poked on combat end
local consumers = {}       -- frame -> true while its settings show the AFK timer
local combatActive = false
local ticker = nil
local listener, ledgerEventsOn
local flagsEventOn = false

local TICK_SECONDS = 10
local SAMPLE_TEXT = "5m"

local function Now()
  if type(GetTime) == "function" then
    return GetTime()
  end
  return 0
end

--- Secret-safe GUID read: a restricted identity must neither raise on the
--- table access below nor poison the ledger with a secret key.
local function PlainGUID(unit)
  if type(unit) ~= "string" or unit == "" then return nil end
  if type(UnitGUID) ~= "function" then return nil end
  local guid = UnitGUID(unit)
  if issecretvalue(guid) == true then return nil end
  if type(guid) ~= "string" or guid == "" then return nil end
  return guid
end

--- Secret-safe AFK read collapsed to a plain tri-state: true / false / nil
--- (nil = unknown, never touch the ledger from an unknown).
local function PlainAFK(unit)
  if type(UnitIsAFK) ~= "function" then return nil end
  local afk = UnitIsAFK(unit)
  if issecretvalue(afk) == true then return nil end
  if afk == true or afk == 1 then return true end
  return false
end

local function FormatDuration(seconds)
  if type(seconds) ~= "number" or seconds < 0 then return nil end
  if seconds < 60 then return "<1m" end
  local minutes = floor(seconds / 60)
  if minutes < 60 then return minutes .. "m" end
  local hours = floor(minutes / 60)
  return hours .. "h " .. (minutes % 60) .. "m"
end

local function StopTicker()
  if ticker then
    if ticker.Cancel then ticker:Cancel() end
    ticker = nil
  end
end

local function PokeFrame(frame)
  local runtime = MSUF.UFStatusRuntime
  local update = runtime and runtime.UpdateStatusText
  if type(update) ~= "function" or not frame then return end
  -- Unit frames carry the status via the child element apply; group frames
  -- have no StatusTextIndicator child (noGroup), so fall back to the spec.
  local status = frame._msufStatusIndicatorStatus
  if not status then
    local spec = frame.MSUFSpec
    status = spec and spec.status or nil
  end
  if status then
    update(frame, status, "MSUF_AFK_TIMER_TICK")
  end
end

local function OnTick()
  if combatActive or attachedCount <= 0 then
    StopTicker()
    return
  end
  for frame in pairs(attached) do
    PokeFrame(frame)
  end
end

local function EnsureTicker()
  if ticker or combatActive or attachedCount <= 0 then return end
  if not (C_Timer and type(C_Timer.NewTicker) == "function") then return end
  ticker = C_Timer.NewTicker(TICK_SECONDS, OnTick)
end

local AFKTimer = {}
local dependentStarts = {} -- token -> GUID held only by a dependent frame
local ReleaseDependentStart

local function EnsureHideHook(frame)
  if not frame._msufAFKHideHook then
    frame:HookScript("OnHide", AFKTimer.Detach)
    frame._msufAFKHideHook = true
  end
end

function AFKTimer.Attach(frame)
  if not frame or attached[frame] or frame._msufCoreVisible == false then return end
  EnsureHideHook(frame)
  if waitingForStart[frame] then waitingForStart[frame] = nil end
  attached[frame] = true
  attachedCount = attachedCount + 1
  EnsureTicker()
end

function AFKTimer.Detach(frame, waitingGUID)
  if not frame then return end
  -- A blocked read waits for combat exit without inspecting the unit identity.
  if waitingGUID == false then
    suspended[frame], waitingGUID = true, nil
  elseif suspended[frame] then
    suspended[frame] = nil
  end
  if waitingForStart[frame] ~= waitingGUID then waitingForStart[frame] = waitingGUID end
  -- A higher-priority status can hide the timer before this unit changes.
  if ledgerEventsOn then
    local unit = frame.MSUFUnitKey
    local previous = dependentStarts[unit]
    if previous then
      if not frame._msufCoreVisible or PlainGUID(unit) ~= previous then
        ReleaseDependentStart(unit, previous)
      elseif PlainAFK(unit) == false then
        ReleaseDependentStart(unit, previous, true)
      end
    end
  end
  if not attached[frame] then return end
  attached[frame] = nil
  attachedCount = attachedCount - 1
  if attachedCount <= 0 then
    attachedCount = 0
    StopTicker()
  end
end

--- Duration text for the frame's unit, or nil when it must not show:
--- in combat, unresolvable identity, or no observed AFK-on edge.
--- Return the observed GUID separately so a newly recorded start can wake its frame.
function AFKTimer.ResolveText(unit)
  if combatActive then return nil, false end
  local guid = PlainGUID(unit)
  -- Switching between two AFK players can replace the duration without detaching.
  local previous = dependentStarts[unit]
  if previous and previous ~= guid then ReleaseDependentStart(unit, previous) end
  local stamp = guid and afkSince[guid]
  if not stamp then return nil, guid end
  return FormatDuration(Now() - stamp)
end

function AFKTimer.SampleText()
  return SAMPLE_TEXT
end

MSUF.UFAFKTimer = AFKTimer

local ObserveDependentIdentity
local function SetDependentStart(unit, guid)
  if dependentStarts[unit] == guid then return end
  dependentStarts[unit] = guid
  local frame = UF.frames[unit]
  if frame then
    frame._msufDependentIdentityObserver = guid and ObserveDependentIdentity or nil
    if guid then EnsureHideHook(frame) end
  end
end

local canFocus = MSUF.Client.SupportsUnit("focus")
local function ObservesAFK(unit, guid)
  return PlainGUID(unit) == guid and UnitExists(unit) == true and PlainAFK(unit) == true
end

local function TakeDependentStart(unit, guid)
  if dependentStarts[unit] then return false end
  local frame = UF.frames[unit]
  if not consumers[frame] or not frame._msufCoreVisible then return false end
  if not ObservesAFK(unit, guid) then return false end
  SetDependentStart(unit, guid)
  return true
end

function ObserveDependentIdentity(frame, event)
  if combatActive or (event ~= "UNIT_TARGET" and event ~= "UNIT_PET") then return end
  local unit = frame.MSUFUnitKey
  local previous = dependentStarts[unit]
  if previous and PlainGUID(unit) ~= previous then ReleaseDependentStart(unit, previous) end
end

local function UpdateLedgerEvents()
  local enabled = not combatActive and next(afkSince) ~= nil
  if not listener or enabled == ledgerEventsOn then return end
  ledgerEventsOn = enabled
  if not enabled then
    for unit in pairs(dependentStarts) do SetDependentStart(unit, nil) end
  end
  local method = enabled and listener.RegisterEvent or listener.UnregisterEvent
  method(listener, "GROUP_ROSTER_UPDATE")
  method(listener, "PLAYER_TARGET_CHANGED")
  method(listener, "PLAYER_FOCUS_CHANGED")
end

--- Without a consumer the AFK edges go unheard, so no stamp may stay behind.
local function UpdateFlagsEvent()
  local wanted = next(consumers) ~= nil
  if not wanted then
    for guid in pairs(afkSince) do afkSince[guid] = nil end
    UpdateLedgerEvents()
  end
  local enabled = wanted and not combatActive
  if not listener or enabled == flagsEventOn then return end
  flagsEventOn = enabled
  local method = enabled and listener.RegisterEvent or listener.UnregisterEvent
  method(listener, "PLAYER_FLAGS_CHANGED")
end

--- A header rebuild can briefly release all group frames. Only a dependent owner needs a handoff.
function AFKTimer.SetConsumer(frame, shown)
  if (consumers[frame] == true) == shown then return end
  consumers[frame] = shown or nil
  if shown then
    UpdateFlagsEvent()
  elseif ledgerEventsOn then
    local unit = frame.MSUFUnitKey
    local previous = dependentStarts[unit]
    if previous then ReleaseDependentStart(unit, previous) end
  end
end

local function StampUnit(unit)
  local guid = PlainGUID(unit)
  if not guid then return end
  local afk = PlainAFK(unit)
  if afk == true then
    if afkSince[guid] == nil then
      afkSince[guid] = Now()
      -- The frame's flag handler may have painted AFK before this listener ran.
      for frame, waitingGUID in pairs(waitingForStart) do
        if waitingGUID == guid then
          waitingForStart[frame] = nil
          if PlainGUID(frame.MSUFUnitKey) == guid then PokeFrame(frame) end
        end
      end
    end
  elseif afk == false then
    afkSince[guid] = nil
  end
  UpdateLedgerEvents()
end

--- Post-combat resync: AFK edges during combat were deliberately not observed.
--- Drop stamps for every observable unit that is no longer AFK; a unit still
--- AFK keeps its pre-combat stamp (a mid-combat off/on double toggle is not
--- detectable and accepted as stale-but-rare).
local observedGUIDs = {}
local function CheckObservedUnit(unit)
  if UnitExists(unit) ~= true then return end
  local guid = PlainGUID(unit)
  if guid and afkSince[guid] then
    if PlainAFK(unit) == false then afkSince[guid] = nil
    elseif not observedGUIDs[guid] then
      observedGUIDs[guid] = true
      return guid
    end
  end
end

local function CheckDependentUnit(unit, changed)
  if unit == changed then return end
  local frame = UF.frames[unit]
  local guid = consumers[frame] and frame._msufCoreVisible and CheckObservedUnit(unit) or nil
  SetDependentStart(unit, guid)
end

local function PruneLedger(changed)
  if next(afkSince) == nil then return end
  if type(UnitExists) ~= "function" then return end
  CheckObservedUnit("player")
  CheckObservedUnit("target")
  CheckObservedUnit("focus")
  if type(IsInRaid) == "function" and IsInRaid() == true then
    for i = 1, 40 do CheckObservedUnit("raid" .. i) end
  else
    for i = 1, 4 do CheckObservedUnit("party" .. i) end
  end
  -- Keep an existing observer ahead of the unit that just changed targets.
  CheckDependentUnit("focustarget", changed)
  CheckDependentUnit("targettarget", changed)
  CheckDependentUnit("pettarget", changed)
  if changed then CheckDependentUnit(changed) end
  for guid in pairs(afkSince) do
    if not observedGUIDs[guid] then afkSince[guid] = nil end
  end
  for guid in pairs(observedGUIDs) do observedGUIDs[guid] = nil end
  UpdateLedgerEvents()
end

function ReleaseDependentStart(unit, previous, ended)
  if ended then afkSince[previous] = nil end
  if not afkSince[previous] then
    SetDependentStart(unit, nil)
    UpdateLedgerEvents()
    return
  end
  -- Keep the departing token occupied until a different observer takes over.
  if TakeDependentStart("focustarget", previous) or TakeDependentStart("targettarget", previous)
      or TakeDependentStart("pettarget", previous) or (canFocus and ObservesAFK("focus", previous))
      or ObservesAFK("target", previous) or ObservesAFK("player", previous) then
    SetDependentStart(unit, nil)
    return
  end
  PruneLedger(unit)
end

local function HideTimerRegion(frame)
  local fs = frame and frame.statusAFKTimerText
  if fs and fs._msufShown ~= false then
    -- A raw Hide would leave the shared cache believing the text was still shown,
    -- so the re-show after combat would write nothing and the timer never come back.
    ApplyShown(fs, false)
  end
end

local function OnCombatStart()
  combatActive = true
  UpdateLedgerEvents()
  StopTicker()
  UpdateFlagsEvent()
  for frame in pairs(attached) do
    suspended[frame] = true
    HideTimerRegion(frame)
    attached[frame] = nil
  end
  attachedCount = 0
end

local function OnCombatEnd()
  combatActive = false
  UpdateFlagsEvent()
  PruneLedger()
  for frame in pairs(suspended) do
    suspended[frame] = nil
    if frame._msufCoreVisible ~= false then PokeFrame(frame) end
  end
end

local function OnListenerEvent(_, event, unit)
  if event == "PLAYER_REGEN_DISABLED" then
    OnCombatStart()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then
    OnCombatEnd()
    return
  end
  -- PLAYER_FLAGS_CHANGED: a unit event despite the prefix; fires for every
  -- observable unit whose AFK/DND flags toggle. Rare by nature, so this
  -- handler is the entire out-of-combat cost of the ledger.
  if combatActive then return end
  if next(consumers) == nil then
    UpdateFlagsEvent()
    return
  end
  if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
    PruneLedger()
    return
  end
  if type(unit) ~= "string" or issecretvalue(unit) == true then return end
  StampUnit(unit)
end

if type(CreateFrame) == "function" then
  listener = MSUF.Lifecycle.OwnSystemFrame("frames", CreateFrame("Frame"))
  listener:RegisterEvent("PLAYER_REGEN_DISABLED")
  listener:RegisterEvent("PLAYER_REGEN_ENABLED")
  combatActive = type(InCombatLockdown) == "function" and InCombatLockdown() == true
  listener:SetScript("OnEvent", OnListenerEvent)
end
