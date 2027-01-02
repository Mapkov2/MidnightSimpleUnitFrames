--- UnitFrames/Range/MSUF_UF_RangeFade.lua
--- Unitframe range/offline alpha runtime.
---
--- Range checks are expensive and client-version-dependent, so spell probes,
--- event bitmasks, and settle timers are cached instead of rescanned per event.
--- Runtime output is alpha only; geometry and secure ownership are handled by
--- the unitframe apply layer. Do not widen event masks without profiling.

local addonName, MSUF = ...

local ExportPublic = MSUF.ExportPublic

local UF = MSUF.UF
if not (UF and UF.RegisterElement) then return end

local Range = UF.Range or {}
UF.Range = Range

-- The poll heartbeat is one keyed deadline on the shared scheduler
-- (Kernel/MSUF_Scheduler.lua): a re-arm reschedules that key. It used to create
-- a new C_Timer.NewTimer object on every re-arm.
local Scheduler = MSUF.Scheduler
local UnitCanAssist = UnitCanAssist
local UnitCanAttack = UnitCanAttack
local UnitIsDeadOrGhost = UnitIsDeadOrGhost
local UnitInRange = UnitInRange
local UnitClass = UnitClass
local InCombatLockdown = InCombatLockdown
local CheckInteractDistance = CheckInteractDistance
local GetUnitSpeed = GetUnitSpeed
local GetTime = GetTime
local wipe = wipe or table.wipe
local tonumber = tonumber
-- The shared scheduler and the alpha element's public export load before this file.
local ScheduleOnce = MSUF.Require("MSUF_ScheduleOnce", "UnitFrames/Range/MSUF_UF_RangeFade.lua")
local ApplyRangeModifierExport = MSUF.Require("MSUF_UF_ApplyRangeModifier", "UnitFrames/Range/MSUF_UF_RangeFade.lua")

local C_Spell = C_Spell
local C_SpellBook = C_SpellBook
-- Classic clients (Vanilla, TBC, Mists): no Classic-loaded Blizzard code arms
-- C_Spell.EnableSpellRangeCheck or listens for SPELL_RANGE_CHECK_UPDATE, and no
-- in-game check has shown that event firing there. Classic therefore never arms
-- target spells: the target stays blind like every other unit, so the poll keeps
-- sampling it, and TargetRange/TargetRefresh query it directly through
-- DirectRange (spell range first, then CheckInteractDistance out of combat), as
-- ElvUI does. Retail keeps its event-owned target path unchanged.
local CLASSIC_TARGET_SAMPLING = MSUF.Client.IsClassic == true
local IS_FOREVER = MSUF.Client.IsForever == true
-- No _G.IsSpellInRange fallback: the legacy global takes a spell name or a
-- spellbook slot, never a spell ID, so SpellRange's numeric IDs would be read
-- as book slots and return wrong answers instead of failing visibly.
local IsSpellInRange = C_Spell and C_Spell.IsSpellInRange
local EnableSpellRangeCheck = not CLASSIC_TARGET_SAMPLING and C_Spell and C_Spell.EnableSpellRangeCheck or nil
local GetSpellIDForSpellIdentifier = C_Spell and C_Spell.GetSpellIDForSpellIdentifier or GetSpellIDForSpellIdentifier
local GetOverrideSpell = C_Spell and C_Spell.GetOverrideSpell
local IsPlayerSpell = IsPlayerSpell
local Enum = Enum
local SPELL_BANK_PLAYER = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player

local issecretvalue = issecretvalue
local UnitExistsPlain = UF.UnitExistsSafe

local Driver = Range.Driver
if type(Driver) ~= "table" then
  error("UnitFrames/Range/MSUF_UF_RangeFade_Driver.lua must load before UnitFrames/Range/MSUF_UF_RangeFade.lua")
end
-- Unit catalog and driver subscriptions live in MSUF_UF_RangeFade_Driver.lua.
local SUPPORTED_UNITS, RANGE_UNITS = Driver.SUPPORTED_UNITS, Driver.RANGE_UNITS
local BOSS_UNITS, BOSS_UNIT_SET, ARENA_UNITS = Driver.BOSS_UNITS, Driver.BOSS_UNIT_SET, Driver.ARENA_UNITS
local RegisterDriver, UnregisterDriver = Driver.Register, Driver.Unregister

local ENEMY_SPELLS = {
  DEATHKNIGHT = { 49576, 47541 },
  DEMONHUNTER = { 278326, 185123, 183752, 204021 },
  DRUID = { 8921, 5176, 339, 6795, 33786, 22568 },
  EVOKER = { 362969 },
  HUNTER = { 75 },
  MAGE = { 2139, 44614, 118, 116, 133, 44425 },
  MONK = { 115546, 117952, 115078, 100780 },
  PALADIN = { 20271, 20473, 853, 35395, 62124, 183218 },
  PRIEST = { 589, 8092, 585 },
  ROGUE = { 36554, 185565, 185763, 2094, 921 },
  SHAMAN = { 8042, 188196, 370, 117014, 73899 },
  WARLOCK = { 234153, 198590, 232670, 686, 5782 },
  WARRIOR = { 355, 100, 5246 },
}

local Forever = {}
if IS_FOREVER then
  Forever.swingRange = C_SwingTimer and C_SwingTimer.IsTargetWithinSwingRange
  Forever.swingEvents = Forever.swingRange ~= nil and C_SwingTimer.EnableRangeCheck ~= nil
  Forever.mainHand = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.MainHand
  Forever.ranged = Enum and Enum.PlayerSwingType and Enum.PlayerSwingType.Ranged
  Forever.setChecks = MSUF.SwingTimer.SetTargetRangeChecks
  Forever.restoreChecks = MSUF.SwingTimer.RestoreTargetRangeChecks
  Forever.warlock = {
    25307, 11661, 11660, 11659, 7641, 1106, 1088, 705, 695, 686, -- Shadow Bolt, highest rank first
    11700, 11699, 7651, 709, 699, 689, -- Shorter-range Drain Life fallback
  }

  -- Only spells that actually test distance. Next-swing attacks can report
  -- true at any distance, and Scare Beast depends on the creature type.
  Forever.rogue = { 2094, 1752 } -- Blind, Sinister Strike
  Forever.shaman = { 8042, 403, 370 } -- Earth Shock, Lightning Bolt, Purge
  Forever.charge = { 11578, 6178, 100 }
  Forever.warriorClose = { 5246, 355, 1715, 772 } -- Shout reaches across Charge's minimum, then melee.
  Forever.hunterClose = {
    19503, -- Scatter Shot
    14268, 14267, 2974, -- Wing Clip
  }
end

local FRIENDLY_SPELLS = {
  DRUID = { 774, 8936 },
  EVOKER = { 360823, 361469 },
  HUNTER = { 34477 },
  MAGE = { 475 },
  MONK = { 116670, 115546 },
  PALADIN = { 19750, 85673 },
  PRIEST = { 17, 2061 },
  ROGUE = { 57934 },
  SHAMAN = { 8004, 188070 },
  WARLOCK = { 20707 },
  WARRIOR = { 3411 },
}

local RES_SPELLS = {
  DEATHKNIGHT = { 61999 },
  DRUID = { 50769, 20484 },
  EVOKER = { 361227 },
  MONK = { 115178 },
  PALADIN = { 7328, 391054 },
  PRIEST = { 2006, 212036 },
  SHAMAN = { 2008 },
  WARLOCK = { 20707 },
}

local TARGET_FRIENDLY_SPELLS = {
  DEATHKNIGHT = { 47541 },
  DRUID = { 8936, 774, 88423, 2782 },
  EVOKER = { 355913, 361469, 360823 },
  MAGE = { 1459, 475 },
  MONK = { 116670, 115450, 115546 },
  PALADIN = { 85673, 19750, 4987, 213644 },
  PRIEST = { 17, 2061, 21562, 527 },
  ROGUE = { 36554, 921, 57934 },
  SHAMAN = { 8004, 188070, 546 },
  WARLOCK = { 5697, 20707 },
  WARRIOR = { 3411 },
}

local activeUnits = {}
local pollUnits = {}
local pollCovered = {}
local pollBossUnits = {}
local targetRegistered = {}
local targetWanted = {}
local targetStates = {}
local targetFriendlySpells = {}
local unitEventUnits = Driver.unitEventUnits

local enemySpell, friendlySpell, resSpell, targetFriendlySpell, targetEnemySpell
local activeCount = 0
local pollCount = 0
local pollBlindCount = 0
local pollBossCount = 0
local pollBossInterval
local pollQueued = false
local pollNextAt
local pollFallbackNextAt
local pollBossNextAt
local POLL_SCHEDULE_KEY = "MSUF_UF_RangeFade_Poll"
local TARGET_RETRY_KEY = "MSUF_UF_RangeFade_TargetRetry"
local TARGET_RETRY_DELAYS = { 0.15, 0.50, 1.00 }
local targetRetryStep -- Set only while a retry is scheduled.
local targetShowPending
local pollSetDirty = true
local targetChecked = 0
local targetInRange = 0
local targetSpellSyncDirty = true
local spellsBuilt = false

local function MarkTargetSpellSyncDirty()
  targetSpellSyncDirty = true
end

local function WipeTable(t)
  if wipe then
    wipe(t)
    return
  end
  for k in pairs(t) do
    t[k] = nil
  end
end

local PlainBool = MSUF.Secrets.PlainBool

local spellOverrideCache = {}
local function SpellOverrideID(spellID)
  if not (spellID and GetOverrideSpell) then return nil end
  local cached = spellOverrideCache[spellID]
  if cached ~= nil then
    return cached or nil
  end
  local overrideID = GetOverrideSpell(spellID)
  if issecretvalue(overrideID) ~= true and type(overrideID) == "number" and overrideID > 0 and overrideID ~= spellID then
    spellOverrideCache[spellID] = overrideID
    return overrideID
  end
  spellOverrideCache[spellID] = false
  return nil
end

local function SpellRange(spellID, ...)
  if not (spellID and IsSpellInRange) then return nil end
  local overrideID = SpellOverrideID(spellID)
  if overrideID then
    local overrideResult = PlainBool(IsSpellInRange(overrideID, ...))
    if overrideResult ~= nil then return overrideResult end
  end
  return PlainBool(IsSpellInRange(spellID, ...))
end

local function AddTargetWantedSpell(spellID)
  if not spellID then return end
  targetWanted[spellID] = true
  local overrideID = SpellOverrideID(spellID)
  if overrideID then targetWanted[overrideID] = true end
end

local function IsKnownSpell(spellID)
  if not spellID then return false end
  if C_SpellBook then
    if C_SpellBook.IsSpellKnownOrInSpellBook and C_SpellBook.IsSpellKnownOrInSpellBook(spellID, SPELL_BANK_PLAYER, true) == true then return true end
    if C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(spellID, SPELL_BANK_PLAYER) == true then return true end
    if C_SpellBook.IsSpellInSpellBook and C_SpellBook.IsSpellInSpellBook(spellID, SPELL_BANK_PLAYER, true) == true then return true end
  end
  if IsPlayerSpell then
    return IsPlayerSpell(spellID) == true
  end
  return false
end

local function PickFirstKnown(list)
  if not list then return nil end
  for i = 1, #list do
    if IsKnownSpell(list[i]) then return list[i] end
  end
  return nil
end

function Forever.PickTargetSpell(class, defaultSpell)
  Forever.hunter = class == "HUNTER"
  Forever.close, Forever.overlap, Forever.minimum = nil, nil, nil
  if class == "WARLOCK" then
    return PickFirstKnown(Forever.warlock) or defaultSpell
  elseif class == "ROGUE" then
    return PickFirstKnown(Forever.rogue)
  elseif class == "SHAMAN" then
    return PickFirstKnown(Forever.shaman) or defaultSpell
  end
  local ranged, close
  if class == "WARRIOR" then
    ranged = PickFirstKnown(Forever.charge)
    close = PickFirstKnown(Forever.warriorClose)
    if not ranged then return close end
  elseif Forever.hunter then
    ranged = defaultSpell
    close = PickFirstKnown(Forever.hunterClose)
  else
    return defaultSpell
  end
  Forever.minimum = true
  -- Only these spells extend past melee and across the minimum range.
  Forever.overlap = close == 5246 or close == 19503
  Forever.close = SpellOverrideID(close) or close
  return ranged
end

local function PickKnownSet(list, dest)
  WipeTable(dest)
  local first
  if not list then return nil end
  for i = 1, #list do
    local spellID = list[i]
    if IsKnownSpell(spellID) then
      dest[spellID] = true
      if not first then first = spellID end
    end
  end
  return first
end

local SyncTargetSpells
local TargetRefresh
local RebuildSpells = (function()
  local prevFriendlySet, prevOverrides = {}, {}
  local function SameSpellSet(a, b)
    for k in pairs(a) do if not b[k] then return false end end
    for k in pairs(b) do if not a[k] then return false end end
    return true
  end
  local function OverrideChanged(spellID)
    return spellID and (SpellOverrideID(spellID) or false) ~= (prevOverrides[spellID] or false)
  end
  return function()
    local prevBuilt = spellsBuilt
    local prevEnemy, prevTargetEnemy = enemySpell, targetEnemySpell
    local prevClose = Forever.close
    local prevFriendly, prevRes, prevTargetFriendly = friendlySpell, resSpell, targetFriendlySpell
    WipeTable(prevFriendlySet)
    for spellID in pairs(targetFriendlySpells) do prevFriendlySet[spellID] = true end
    WipeTable(prevOverrides)
    for spellID, overrideID in pairs(spellOverrideCache) do prevOverrides[spellID] = overrideID end
    WipeTable(spellOverrideCache)
    local class
    if UnitClass then
      local _
      _, class = UnitClass("player")
    end
    enemySpell = PickFirstKnown(ENEMY_SPELLS[class])
    targetEnemySpell = enemySpell
    if IS_FOREVER then
      local chosen = Forever.PickTargetSpell(class, enemySpell)
      targetEnemySpell = SpellOverrideID(chosen) or chosen
    end
    friendlySpell = PickFirstKnown(FRIENDLY_SPELLS[class])
    resSpell = PickFirstKnown(RES_SPELLS[class])
    targetFriendlySpell = PickKnownSet(TARGET_FRIENDLY_SPELLS[class], targetFriendlySpells) or friendlySpell
    spellsBuilt = true
    local changed = prevBuilt ~= true
      or enemySpell ~= prevEnemy
      or targetEnemySpell ~= prevTargetEnemy
      or Forever.close ~= prevClose
      or friendlySpell ~= prevFriendly
      or resSpell ~= prevRes
      or targetFriendlySpell ~= prevTargetFriendly
      or not SameSpellSet(prevFriendlySet, targetFriendlySpells)
    if GetOverrideSpell then
      if OverrideChanged(enemySpell) then changed = true end
      if OverrideChanged(targetEnemySpell) or OverrideChanged(Forever.close) then changed = true end
      if OverrideChanged(friendlySpell) then changed = true end
      if OverrideChanged(resSpell) then changed = true end
      if OverrideChanged(targetFriendlySpell) then changed = true end
      for spellID in pairs(targetFriendlySpells) do
        if OverrideChanged(spellID) then changed = true end
      end
    end
    if changed or targetSpellSyncDirty == true then
      MarkTargetSpellSyncDirty()
      if SyncTargetSpells then SyncTargetSpells() end
    end
    return changed
  end
end)()

local function FrameForUnit(unit)
  return UF.frames and UF.frames[unit] or nil
end

local function FrameVisible(frame)
  if not frame then return true end
  if frame.IsVisible then return frame:IsVisible() end
  return not frame.IsShown or frame:IsShown()
end

local function FrameRangeActive(frame)
  return frame
    and frame._msufRangeActiveCfg == true
    and frame._msufRangeUnitSupported == true
    and MSUF_UnitEditModeActive ~= true
end

local function ApplyMul(frame, inRange, force, checkedRange, fallbackInRange)
  if not frame then return false end
  if issecretvalue(inRange) == true or issecretvalue(checkedRange) == true then
    -- Keep protected range values out of the numeric multiplier/cache path.
    frame._msufRangeInRange = nil
    frame._msufRangeMulApplied = nil
    if UF.ApplyRangeBoolean then
      return UF.ApplyRangeBoolean(frame, inRange, checkedRange, force, fallbackInRange)
    end
    return false
  end
  local mul = inRange == false and frame._msufRangeOutAlpha or 1
  if force ~= true and frame._msufRangeInRange == inRange and frame._msufRangeMulApplied == mul then
    return true
  end
  frame._msufRangeInRange = inRange
  frame._msufRangeMulApplied = mul
  local apply = UF.ApplyRangeModifier or ApplyRangeModifierExport
  return apply(frame, mul, force)
end

local function ClearUnit(unit, force)
  local frame = FrameForUnit(unit)
  if frame then
    ApplyMul(frame, nil, force)
  end
end

-- Both results can be protected. The native alpha writer takes them unread and
-- also handles checkedRange=false without Lua branching on its protected value.
local function UnitRangePair(unit)
  if not UnitInRange then return nil, false end
  local inRange, checked = UnitInRange(unit)
  if issecretvalue(checked) == true then return inRange, checked end
  if checked == true or checked == 1 then
    if issecretvalue(inRange) ~= true then inRange = inRange == true or inRange == 1 end
    return inRange, true
  end
  return nil, false
end

-- CheckInteractDistance is restricted in combat. In combat a unit with no
-- usable spell therefore resolves to nil, which is full alpha -- the same as
-- ElvUI. It fades again once PLAYER_REGEN_ENABLED re-evaluates it.
local function CanUseInteractDistance()
  if IS_FOREVER then return CheckInteractDistance and not MSUF.Util.InCombat() end
  return CheckInteractDistance and not (InCombatLockdown and InCombatLockdown())
end

local function FriendlyFallback(unit)
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)
  if IS_FOREVER then dead = PlainBool(dead) end
  if dead then
    local deadResult = SpellRange(resSpell, unit)
    if deadResult ~= nil then return deadResult end
  end

  local spellResult = SpellRange(friendlySpell, unit)
  if spellResult ~= nil then return spellResult end

  if CanUseInteractDistance() then
    return PlainBool(CheckInteractDistance(unit, 4))
  end
  return nil
end

local function CheckFriendly(unit)
  local inRange, checked = UnitRangePair(unit)
  if issecretvalue(checked) == true then return inRange, checked, FriendlyFallback(unit) end
  if checked then return inRange, checked end
  return FriendlyFallback(unit)
end

-- Swing queries have no unit argument. A focus, chained target or boss must
-- always be measured independently, including while it shares the target GUID.
function Forever.CloseEnough(unit)
  return CanUseInteractDistance() and PlainBool(CheckInteractDistance(unit, 3)) == true
end

function Forever.UnitSpellRange(unit)
  local result = SpellRange(targetEnemySpell, unit)
  if result ~= false or not Forever.minimum then return result end
  return SpellRange(Forever.close, unit) == true or Forever.CloseEnough(unit)
end

local function CheckEnemy(unit)
  local dead = UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit)
  if IS_FOREVER then dead = PlainBool(dead) end
  if dead then
    local deadResult = SpellRange(resSpell, unit)
    if deadResult ~= nil then return deadResult end
    return nil
  end

  local spellResult
  if IS_FOREVER then
    spellResult = Forever.UnitSpellRange(unit)
  else
    spellResult = SpellRange(enemySpell, unit)
  end
  if spellResult ~= nil then return spellResult end

  if CanUseInteractDistance() then
    return PlainBool(CheckInteractDistance(unit, 4))
  end
  return nil
end

local function DirectRange(unit)
  if not (unit and unit ~= "") then return nil end
  if unit == "player" then
    return true
  end

  local canAssist = UnitCanAssist and PlainBool(UnitCanAssist("player", unit))
  if canAssist == true then
    return CheckFriendly(unit)
  end

  local canAttack = UnitCanAttack and PlainBool(UnitCanAttack("player", unit))
  if canAttack == true then
    return CheckEnemy(unit)
  end

  return UnitRangePair(unit)
end

function Forever.Disposition()
  if PlainBool(UnitIsDeadOrGhost("target")) == true then
    return false, PlainBool(UnitCanAssist("player", "target")) ~= true
  end
  return PlainBool(UnitCanAttack("player", "target")) == true, false
end

function Forever.SetHostile(hostile, dead)
  Forever.dead = dead
  if Forever.hostile == hostile then return end
  Forever.hostile = hostile
  Forever.setChecks(hostile, hostile and Forever.hunter)
end

-- Weapon reach is target-only. Ranged is Auto Shot for a Hunter, not a
-- replacement for Charge, Blind, a caster's spell or a healer's group range.
function Forever.HostileResult()
  local primary = targetStates[targetEnemySpell]
  local melee, ranged
  if Forever.hunter and Forever.swingRange and Forever.ranged then
    ranged = PlainBool(Forever.swingRange(Forever.ranged))
    if ranged ~= nil then primary = ranged end
  end
  if primary == true then return true, ranged ~= nil end
  if Forever.swingRange and Forever.mainHand then
    melee = PlainBool(Forever.swingRange(Forever.mainHand))
    if melee == true then return true, ranged ~= nil end
  end
  if not targetEnemySpell and not Forever.hunter then return melee end
  if Forever.minimum and primary == false then
    if (melee == nil or Forever.overlap) and targetStates[Forever.close] then
      primary = true
    else
      primary = Forever.CloseEnough("target") == true
    end
  end
  return primary, ranged ~= nil
end

local function TargetSpellResult()
  if Forever.hostile then return Forever.HostileResult() ~= false end
  return targetInRange > 0 or targetChecked == 0
end

local function TargetRange(existsKnown)
  if existsKnown ~= true and not UnitExistsPlain("target") then return nil end
  local inRange, checked = UnitRangePair("target")
  if issecretvalue(checked) == true then
    return inRange, checked, TargetSpellResult()
  end
  if checked then return inRange, checked end
  if Forever.hostile or targetChecked > 0 then return TargetSpellResult() end
  if Forever.minimum then return nil end
  if CLASSIC_TARGET_SAMPLING then return DirectRange("target") end
  local frame = FrameForUnit("target")
  return frame and frame._msufRangeInRange
end

local function UnitRange(unit, existsKnown)
  if unit == "target" then
    return TargetRange(existsKnown)
  end
  if IS_FOREVER and not existsKnown and not UnitExistsPlain(unit) then return nil end
  return DirectRange(unit)
end

local function EvaluateUnit(unit, force, existsKnown)
  local frame = FrameForUnit(unit)
  if not FrameRangeActive(frame) then
    ClearUnit(unit, force)
    return false
  end
  local inRange, checked, fallback = UnitRange(unit, existsKnown)
  ApplyMul(frame, inRange, force, checked, fallback)
  return true
end

local function ApplyUnitInRangeEvent(unit, inRange, force)
  if unit == "target" then return false end
  local direct = PlainBool(inRange)
  if direct == nil then return false end
  local frame = FrameForUnit(unit)
  if not FrameRangeActive(frame) then return false end
  local canAssist = UnitCanAssist and PlainBool(UnitCanAssist("player", unit))
  if canAssist ~= true then return false end
  ApplyMul(frame, direct, force)
  return true
end

local function EvaluateAll(force, reseedTarget)
  for i = 1, #RANGE_UNITS do
    local unit = RANGE_UNITS[i]
    if activeUnits[unit] then
      if reseedTarget and unit == "target" and targetChecked == 0 then
        TargetRefresh(force)
      else
        EvaluateUnit(unit, force)
      end
    end
  end
end

local function EvaluateIfActive(unit, force)
  if activeUnits[unit] then
    return EvaluateUnit(unit, force)
  end
  return false
end

local function EvaluateFocusUnits(force)
  EvaluateIfActive("focus", force)
end

local function EvaluateBossUnits(force)
  for i = 1, #BOSS_UNITS do
    EvaluateIfActive(BOSS_UNITS[i], force)
  end
end

local function EvaluateArenaUnits(force)
  for i = 1, #ARENA_UNITS do
    EvaluateIfActive(ARENA_UNITS[i], force)
  end
end

local function TargetClearStates()
  if targetChecked <= 0 and targetInRange <= 0 then
    return
  end
  WipeTable(targetStates)
  targetChecked = 0
  targetInRange = 0
end

local function CancelTargetRetry()
  targetRetryStep = nil
  Scheduler.CancelScheduled(TARGET_RETRY_KEY)
end

local function TargetSetState(spellID, newState)
  local old = targetStates[spellID]
  if old == nil then
    targetStates[spellID] = newState
    targetChecked = targetChecked + 1
    if newState then targetInRange = targetInRange + 1 end
    if targetRetryStep and spellID == targetEnemySpell then CancelTargetRetry() end
  elseif old ~= newState then
    targetStates[spellID] = newState
    targetInRange = targetInRange + (newState and 1 or -1)
    if targetInRange < 0 then targetInRange = 0 end
  end
end

local function TargetRemoveState(spellID)
  local old = targetStates[spellID]
  if old == nil then return end
  targetStates[spellID] = nil
  targetChecked = targetChecked - 1
  if old == true then targetInRange = targetInRange - 1 end
  if targetChecked < 0 then targetChecked = 0 end
  if targetInRange < 0 then targetInRange = 0 end
end

local function ActiveTargetFrame()
  if not activeUnits.target then return nil end
  local frame = FrameForUnit("target")
  if FrameRangeActive(frame) and FrameVisible(frame) then return frame end
end

local function TargetUnregisterSpells()
  if IS_FOREVER then Forever.SetHostile(false) end
  if targetRetryStep then CancelTargetRetry() end
  if EnableSpellRangeCheck then
    for spellID in pairs(targetRegistered) do
      EnableSpellRangeCheck(spellID, false)
    end
  end
  WipeTable(targetRegistered)
  TargetClearStates()
  targetSpellSyncDirty = nil
end

SyncTargetSpells = function()
  if targetSpellSyncDirty ~= true then
    return
  end
  targetSpellSyncDirty = nil
  if not (EnableSpellRangeCheck and ActiveTargetFrame()) then
    TargetUnregisterSpells()
    return
  end

  WipeTable(targetWanted)
  if next(targetFriendlySpells) then
    for spellID in pairs(targetFriendlySpells) do
      AddTargetWantedSpell(spellID)
    end
  else
    AddTargetWantedSpell(targetFriendlySpell)
  end
  if IS_FOREVER then
    if targetEnemySpell then targetWanted[targetEnemySpell] = true end
    if Forever.close then targetWanted[Forever.close] = "near" end
  else
    AddTargetWantedSpell(targetEnemySpell)
  end
  AddTargetWantedSpell(resSpell)

  local changed = false
  for spellID in pairs(targetRegistered) do
    if not targetWanted[spellID] then
      EnableSpellRangeCheck(spellID, false)
      targetRegistered[spellID] = nil
      TargetRemoveState(spellID)
      changed = true
    end
  end
  for spellID, kind in pairs(targetWanted) do
    if not targetRegistered[spellID] then
      targetRegistered[spellID] = kind
      EnableSpellRangeCheck(spellID, true)
      changed = true
    end
  end
  -- A surviving melee result must not prevent seeding a newly learned rank.
  if changed and Forever.minimum then
    TargetClearStates()
    if targetRetryStep then CancelTargetRetry() end
  end
end

local function RetryTargetRange()
  local step = targetRetryStep
  targetRetryStep = nil
  if not step or targetStates[targetEnemySpell] ~= nil then return end
  local frame = ActiveTargetFrame()
  if frame then TargetRefresh(false, frame, step + 1) end
end

function Forever.QueueRetry(step)
  local delay = TARGET_RETRY_DELAYS[step]
  if delay and not targetRetryStep and targetRegistered[targetEnemySpell]
    and UnitCanAttack and PlainBool(UnitCanAttack("player", "target")) == true then
    targetRetryStep = step
    Scheduler.ScheduleAfter(TARGET_RETRY_KEY, delay, RetryTargetRange)
  end
end

TargetRefresh = function(force, activeFrame, retryStep)
  targetShowPending = nil
  if targetRetryStep then CancelTargetRetry() end
  if targetSpellSyncDirty then SyncTargetSpells() end
  TargetClearStates()
  local frame = activeFrame or FrameForUnit("target")
  if not activeFrame and not FrameRangeActive(frame) then
    ClearUnit("target", force)
    return false
  end
  if not UnitExistsPlain("target") then
    if IS_FOREVER then Forever.SetHostile(false) end
    ApplyMul(frame, nil, force)
    return false
  end

  local inRange, checked = UnitRangePair("target")
  local checkedSecret = issecretvalue(checked) == true
  if IS_FOREVER then
    Forever.SetHostile(Forever.Disposition())
    if Forever.dead then
      ApplyMul(frame, nil, force)
      return true
    end
  end
  if not checkedSecret and checked then
    ApplyMul(frame, inRange, force, checked)
    return true
  end

  if IsSpellInRange then
    for spellID, kind in pairs(targetRegistered) do
      local result
      if IS_FOREVER then
        -- A friendly or resurrection result must never cancel an enemy retry.
        if not Forever.hostile or spellID == targetEnemySpell or kind == "near" then
          result = SpellRange(spellID)
        end
      else
        result = SpellRange(spellID, "target")
      end
      -- A miss from a short spell cannot resolve an unknown ranged check.
      if result ~= nil and (result or kind ~= "near") then
        TargetSetState(spellID, result)
      end
    end
  end
  -- An armed spell can return nil as the target becomes available. Retry
  -- an unresolved enemy briefly, then leave further updates to range events.
  if Forever.hostile then
    local result, checkedShot = Forever.HostileResult()
    if not checkedShot and targetStates[targetEnemySpell] == nil then Forever.QueueRetry(retryStep or 1) end
    if checkedSecret then
      ApplyMul(frame, inRange, force, checked, result ~= false)
    else
      ApplyMul(frame, result, force)
    end
    return true
  end
  if checkedSecret then
    ApplyMul(frame, inRange, force, checked, TargetSpellResult())
    return true
  end
  if targetChecked > 0 then
    ApplyMul(frame, TargetSpellResult(), force)
    return true
  end
  if CLASSIC_TARGET_SAMPLING then
    ApplyMul(frame, DirectRange("target"), force)
    return true
  end
  ApplyMul(frame, nil, force)
  return true
end

local function ApplyTargetRegisteredRange(force)
  local frame = FrameForUnit("target")
  if not FrameRangeActive(frame) then
    ClearUnit("target", force)
    return false
  end
  if not UnitExistsPlain("target") then
    if IS_FOREVER then Forever.SetHostile(false) end
    TargetClearStates()
    ApplyMul(frame, nil, force)
    return false
  end
  -- Native checkedRange selects group range or the spell fallback. Only
  -- update the fallback here, preserving the native group result.
  if frame._msufRangeBooleanActive == true and UF.UpdateRangeBooleanFallback then
    return UF.UpdateRangeBooleanFallback(frame, TargetSpellResult(), force)
  end
  if targetChecked > 0 and (not IS_FOREVER or Forever.hostile) then
    ApplyMul(frame, TargetSpellResult(), force)
    return true
  end
  EvaluateUnit("target", force, true)
  return true
end

local function OnTargetSpellRange(spellIdentifier, isInRange, checksRange)
  if issecretvalue(spellIdentifier) or issecretvalue(checksRange) or issecretvalue(isInRange) then return end
  local spellID = tonumber(spellIdentifier)
  if not spellID and GetSpellIDForSpellIdentifier then
    spellID = GetSpellIDForSpellIdentifier(spellIdentifier)
    if issecretvalue(spellID) then return end
  end
  local kind = spellID and targetRegistered[spellID]
  if not kind or not activeUnits.target then return end
  -- Duplicate spell events cannot change the aggregate. Avoid repeating
  -- both the native distance probes and the alpha application.
  if checksRange and targetStates[spellID] == isInRange then return end
  if Forever.dead or (Forever.hostile and spellID ~= targetEnemySpell and kind ~= "near") then return end
  if checksRange and (isInRange or kind ~= "near") then
    TargetSetState(spellID, isInRange == true)
  else
    local lostCheck = Forever.hostile and targetStates[spellID] ~= nil
    TargetRemoveState(spellID)
    if lostCheck and targetStates[targetEnemySpell] == nil then Forever.QueueRetry(1) end
  end
  ApplyTargetRegisteredRange()
end

local function UnitNeedsPoll(unit)
  local frame = FrameForUnit(unit)
  if not FrameRangeActive(frame) or not FrameVisible(frame) or not UnitExistsPlain(unit) then return false end

  local canAssist = UnitCanAssist and PlainBool(UnitCanAssist("player", unit))
  if canAssist == true then
    local _, checked = UnitRangePair(unit)
    local protected = issecretvalue(checked) == true
    -- UNIT_IN_RANGE_UPDATE is emitted for the group token backing a friendly
    -- target/focus on some transitions, not necessarily for that alias. Keep
    -- those alias frames in the movement-only fallback set even when
    -- UnitInRange itself is currently available.
    if protected or checked then
      if unit == "target" or unit == "focus"
        or unit == "targettarget" or unit == "focustarget" or unit == "pettarget" then return true end
      if not protected then return false end
    end
    return friendlySpell ~= nil or CanUseInteractDistance()
  end

  local canAttack = UnitCanAttack and PlainBool(UnitCanAttack("player", unit))
  if canAttack == true then
    if IS_FOREVER and (targetEnemySpell or (unit == "target" and Forever.swingRange)) then return true end
    return enemySpell ~= nil or resSpell ~= nil or CanUseInteractDistance()
  end

  return CanUseInteractDistance()
end

local PollNow

local pollSettlePending = false -- run one final eval after movement stops

-- Range fade output is alpha only (see UF.ApplyRangeModifier); nothing on this
-- path is protected, so the poll must NOT be disabled in combat. Bosses have no
-- range event source at all -- SPELL_RANGE_CHECK_UPDATE is documented as
-- "in range with the current target", and UNIT_IN_RANGE_UPDATE/UnitInRange are
-- group-only APIs -- so a combat-blocked poller froze every boss frame at the
-- alpha it happened to have when the encounter engaged.
-- Cost is bounded by scope instead of by combat: only units MSUF has to sample
-- keep a timer alive at all (see UnitRangeIsBlind), so every state without such
-- a unit stays at exactly zero idle work.
local POLL_INTERVAL_MOVING = 0.75
local POLL_INTERVAL_IDLE = 2.00
local MAX_BOSS_UPDATE_RATE = 20

-- "Blind" = MSUF has no event telling it this unit's range changed, so the only
-- way to notice is to sample. The current target is the one exception: the
-- client fires SPELL_RANGE_CHECK_UPDATE for every armed spell whenever its range
-- to the target changes, including range changes the target itself caused. With
-- no armed spell there is nothing to hear and the target falls back to sampling.
-- That Retail event model is unproven on Classic, so Classic clients
-- (CLASSIC_TARGET_SAMPLING) never arm a spell: EnableSpellRangeCheck is nil there,
-- the target is always blind, and TargetRange/TargetRefresh query it directly
-- through DirectRange, so a poll re-samples it instead of replaying the cache.
local function UnitRangeIsBlind(unit)
  if unit ~= "target" then return true end
  if Forever.hostile and Forever.swingEvents then return false end
  if not EnableSpellRangeCheck then return true end
  return next(targetRegistered) == nil
end

local function MarkPollSetDirty()
  pollSetDirty = true
end

local function UnitMoving(unit)
  if not GetUnitSpeed then return true end
  local speed = GetUnitSpeed(unit)
  if issecretvalue(speed) == true then return true end
  return type(speed) == "number" and speed > 0
end

local function RangeCanChange()
  if not GetUnitSpeed then return true end
  if UnitMoving("player") then return true end
  -- Blind units are stored first, so this stops before the covered tail.
  for i = 1, pollBlindCount do
    if UnitMoving(pollUnits[i]) then return true end
  end
  return false
end

local function CancelPollTimer()
  if pollQueued then
    Scheduler.CancelScheduled(POLL_SCHEDULE_KEY)
  end
  pollQueued = false
  pollNextAt = nil
end

local function StopPollScheduler()
  CancelPollTimer()
  pollFallbackNextAt = nil
  pollBossNextAt = nil
end

local function PollClock()
  return GetTime and GetTime() or 0
end

local function NextPollDeadline()
  local nextAt = pollFallbackNextAt
  if pollBossNextAt and (not nextAt or pollBossNextAt < nextAt) then
    nextAt = pollBossNextAt
  end
  return nextAt
end

local PollTimerCallback
local function ArmPollTimer()
  local nextAt = NextPollDeadline()
  if not nextAt then
    CancelPollTimer()
    return
  end
  -- Keep an earlier wake-up when movement postpones the logical deadline.
  -- The callback checks that deadline before sampling, so bursts need no
  -- cancel/recreate pair per edge and never move a range evaluation forward.
  if pollQueued and pollNextAt <= nextAt then return end
  local delay = nextAt - PollClock()
  if delay < 0 then delay = 0 end
  pollQueued = true
  pollNextAt = nextAt
  -- Replaces a pending earlier deadline of the same key in place.
  Scheduler.ScheduleAfter(POLL_SCHEDULE_KEY, delay, PollTimerCallback)
end

PollTimerCallback = function()
  if not pollQueued then return end
  local now = PollClock()
  local nextAt = NextPollDeadline()
  if nextAt and now < nextAt then
    pollNextAt = nextAt
    Scheduler.ScheduleAfter(POLL_SCHEDULE_KEY, nextAt - now, PollTimerCallback)
    return
  end
  pollQueued = false
  pollNextAt = nil
  PollNow(now)
end

-- A blind unit can leave range without the player moving -- a boss walking away
-- is the common case -- so the heartbeat stays armed for as long as the poll set
-- holds one, instead of retiring on PLAYER_STOPPED_MOVING. With no blind unit
-- there is nothing a wake-up could discover that an event will not deliver, so
-- the timer retires completely and idle cost returns to zero.
-- The fast cadence exists for sampling too: when every poll unit is covered the
-- sweep is only a fallback and does not need to run four times as often.
-- A deadline that is already nearer stays: rebuilding the set for one unit must not postpone the others.
local function RearmPoll(moving)
  local now = PollClock()
  if pollCount <= 0 or (not moving and pollBlindCount <= 0) then
    pollFallbackNextAt = nil
  else
    local nextAt = now + ((moving and pollBlindCount > 0) and POLL_INTERVAL_MOVING or POLL_INTERVAL_IDLE)
    if not pollFallbackNextAt or nextAt < pollFallbackNextAt then pollFallbackNextAt = nextAt end
  end
  if pollBossCount <= 0 or not pollBossInterval then
    pollBossNextAt = nil
  else
    local nextAt = now + pollBossInterval
    if not pollBossNextAt or nextAt < pollBossNextAt then pollBossNextAt = nextAt end
  end
  ArmPollTimer()
end

local function RebuildPollSet(deferScheduler)
  pollSetDirty = false
  -- Blind units land in pollUnits[1..pollBlindCount], covered ones after them.
  -- A covered unit stays in the set so a movement edge still runs its full
  -- check -- including the CheckInteractDistance fallback that only the poll
  -- reaches -- it just never keeps the timer alive on its own.
  local coveredCount = 0
  pollBlindCount = 0
  pollBossCount = 0
  pollBossInterval = nil
  for unit in pairs(activeUnits) do
    if UnitNeedsPoll(unit) then
      local frame = FrameForUnit(unit)
      local updateRate = BOSS_UNIT_SET[unit] and frame and tonumber(frame._msufRangeUpdateRate)
      if updateRate and updateRate > 0 then
        if updateRate > MAX_BOSS_UPDATE_RATE then updateRate = MAX_BOSS_UPDATE_RATE end
        pollBossCount = pollBossCount + 1
        pollBossUnits[pollBossCount] = unit
        local interval = 1 / updateRate
        if not pollBossInterval or interval < pollBossInterval then pollBossInterval = interval end
      elseif UnitRangeIsBlind(unit) then
        pollBlindCount = pollBlindCount + 1
        pollUnits[pollBlindCount] = unit
      else
        coveredCount = coveredCount + 1
        pollCovered[coveredCount] = unit
      end
    end
  end
  pollCount = pollBlindCount
  for i = 1, coveredCount do
    pollCount = pollCount + 1
    pollUnits[pollCount] = pollCovered[i]
    pollCovered[i] = nil
  end
  for i = pollCount + 1, #pollUnits do
    pollUnits[i] = nil
  end
  for i = pollBossCount + 1, #pollBossUnits do
    pollBossUnits[i] = nil
  end
  if not deferScheduler then
    RearmPoll(pollSettlePending)
  end
end

local SyncRuntime
local visibilitySyncQueued = false
local function FlushVisibilityRuntime()
  visibilitySyncQueued = false
  if SyncRuntime then SyncRuntime() end
  if targetShowPending then
    targetShowPending = nil
    local frame = ActiveTargetFrame()
    -- OnShow already forced every layer. Reseed spell checks and apply the
    -- fresh range sample without forcing unchanged fill and text opacity.
    if frame then TargetRefresh(false, frame) end
  end
end

local function QueueVisibilityRuntime()
  if visibilitySyncQueued then return end
  visibilitySyncQueued = true
  ScheduleOnce("MSUF_RANGE_VISIBILITY_SYNC", FlushVisibilityRuntime)
end

local function SetFrameDriverActive(frame, active)
  local unit = frame and (frame._msufRangeUnit or frame.MSUFUnitKey)
  if not unit then return false end
  active = active == true
    and FrameRangeActive(frame)
    and FrameVisible(frame)
  local wasActive = activeUnits[unit] == true
  if wasActive == active then return false end
  if unit == "target" then
    MarkTargetSpellSyncDirty()
    if not active then
      targetShowPending = nil
      if targetRetryStep then CancelTargetRetry() end
    end
  end
  activeUnits[unit] = active and true or nil
  activeCount = activeCount + (active and 1 or -1)
  if activeCount < 0 then activeCount = 0 end
  MarkPollSetDirty()
  return true
end

local function RangeUnitScheduled(unit)
  if not activeUnits[unit] then
    return false
  end
  local frame = FrameForUnit(unit)
  return FrameRangeActive(frame) and FrameVisible(frame)
end

local function ScheduleTargetRange()
  if not activeUnits.target then
    return false
  end
  local frame = FrameForUnit("target")
  if not (FrameRangeActive(frame) and FrameVisible(frame)) then
    return false
  end
  TargetRefresh(false, frame)
  return true
end

local function ScheduleFocusRange()
  if not RangeUnitScheduled("focus") then
    return false
  end
  EvaluateFocusUnits(false)
  RebuildPollSet()
  return true
end

local function ScheduleTargetTargetRange(deferPollRebuild)
  if not RangeUnitScheduled("targettarget") then
    return false
  end
  EvaluateIfActive("targettarget", false)
  if not deferPollRebuild then RebuildPollSet() end
  return true
end

local function ScheduleFocusTargetRange()
  if not RangeUnitScheduled("focustarget") then
    return false
  end
  EvaluateIfActive("focustarget", false)
  RebuildPollSet()
  return true
end

local function SchedulePetTargetRange()
  if not RangeUnitScheduled("pettarget") then return false end
  EvaluateIfActive("pettarget", false)
  RebuildPollSet()
  return true
end

local function RangeFrameOnShow(self)
  -- HookScript cannot be removed after a frame has used RangeFade. Keep the
  -- permanent hook inert once the element is disabled; otherwise every later
  -- parent visibility transition rebuilds the player's spell cache and wakes
  -- the shared runtime despite having no active range consumer.
  if not FrameRangeActive(self) then return end
  SetFrameDriverActive(self, true)
  if not spellsBuilt then
    RebuildSpells()
  end
  local unit = self._msufRangeUnit or self.MSUFUnitKey
  if EnableSpellRangeCheck and unit == "target" and activeUnits.target then
    -- Range events only report changes, so a shown target is read once.
    -- Reuse the visibility flush when a target-change event has not seeded
    -- this frame by then. A direct refresh clears the pending read.
    targetShowPending = true
  end
  EvaluateIfActive(unit, true)
  -- RegisterUnitWatch can reveal all boss frames in one event. Evaluate each
  -- frame immediately, but coalesce their shared-driver mask rebuild so five
  -- OnShow hooks produce one authoritative subscription pass before rendering
  -- the next frame.
  QueueVisibilityRuntime()
end

local function RangeFrameOnHide(self)
  if SetFrameDriverActive(self, false) then
    -- Its castbar stays on the screen and would keep the fade of a unit that is long gone.
    ApplyMul(self, nil)
    QueueVisibilityRuntime()
  end
end

local function HookFrameVisibility(frame)
  if not (frame and frame.HookScript) or frame._msufRangeVisibilityHooked == true then
    return
  end
  frame._msufRangeVisibilityHooked = true
  frame:HookScript("OnShow", RangeFrameOnShow)
  frame:HookScript("OnHide", RangeFrameOnHide)
end

-- Boss-unit lifecycle notifications can arrive as a same-frame burst while
-- RegisterUnitWatch is also showing or hiding several frames. OnShow already
-- seeds a newly visible frame immediately, so collapse the event followers into
-- one next-frame reconciliation instead of stacking five range probes and poll
-- scheduler rebuilds on top of the encounter-reset frame.
local bossLifecycleRangeQueued = false
local function FlushBossLifecycleRange()
  bossLifecycleRangeQueued = false
  if activeCount <= 0 then return end
  MarkPollSetDirty()
  EvaluateBossUnits(false)
  RebuildPollSet()
end

local function QueueBossLifecycleRange()
  if bossLifecycleRangeQueued then return end
  bossLifecycleRangeQueued = true
  ScheduleOnce("MSUF_RANGE_BOSS_LIFECYCLE", FlushBossLifecycleRange)
end

-- The set can still name a unit whose frame hid since the last rebuild; it follows at the end.
PollNow = function(now)
  now = now or PollClock()
  local fallbackDue = pollFallbackNextAt and now >= pollFallbackNextAt
  local bossDue = pollBossNextAt and now >= pollBossNextAt
  local moving = pollSettlePending
  if fallbackDue then
    pollFallbackNextAt = nil
    moving = RangeCanChange()
    -- A blind unit can cross the range and stop between two samples: standing still proves nothing.
    for i = 1, (moving or pollSettlePending) and pollCount or pollBlindCount do
      EvaluateIfActive(pollUnits[i])
    end
    pollSettlePending = moving
  end
  if bossDue then
    pollBossNextAt = nil
    for i = 1, pollBossCount do
      EvaluateIfActive(pollBossUnits[i])
    end
  end
  if pollSetDirty then
    RebuildPollSet()
    return
  end
  if fallbackDue then
    if pollCount <= 0 or (not moving and pollBlindCount <= 0) then
      pollFallbackNextAt = nil
    else
      local delay = (moving and pollBlindCount > 0) and POLL_INTERVAL_MOVING or POLL_INTERVAL_IDLE
      pollFallbackNextAt = now + delay
    end
  end
  if bossDue and pollBossCount > 0 and pollBossInterval then
    pollBossNextAt = now + pollBossInterval
  end
  ArmPollTimer()
end

local function EvaluateDriverUnitChunk(source, force)
  local first = source and source._msufRangeUnitFirst
  local last = source and source._msufRangeUnitLast
  if not (first and last) then
    EvaluateAll(force)
    return
  end
  for i = first, last do
    local scheduledUnit = unitEventUnits[i]
    if scheduledUnit then
      EvaluateIfActive(scheduledUnit, force)
    end
  end
end

function Forever.RestoreAfterBars()
  if Forever.hostile and Forever.swingEvents and activeUnits.target then
    ScheduleOnce("MSUF_RANGE_WEAPON_SYNC", Forever.restoreChecks)
  end
end

function Forever.OnTargetEvent(event, unit)
  if event == "PLAYER_SWING_RANGE_UPDATE" then
    -- Treat events as invalidations. Only fresh reads for the current target
    -- can change reach, including when a hand stops supplying a result.
    if Forever.hostile and activeUnits.target and not issecretvalue(unit)
      and (unit == Forever.mainHand or (Forever.hunter and unit == Forever.ranged)) then
      ApplyTargetRegisteredRange()
    end
  elseif event == "CVAR_UPDATE" then
    if not issecretvalue(unit) and unit == "showSwingTimer" then Forever.RestoreAfterBars() end
  elseif event == "PLAYER_EQUIPMENT_CHANGED" or event == "WEAPON_SLOT_CHANGED" then
    Forever.RestoreAfterBars()
    ScheduleTargetRange()
  elseif event == "UNIT_FACTION" or event == "UNIT_FLAGS" then
    local hostile, dead = Forever.Disposition()
    if hostile ~= Forever.hostile or dead ~= Forever.dead then
      ScheduleTargetRange()
      RebuildPollSet()
    end
  else
    return false
  end
  return true
end

local function HandleMovement(event)
  -- Movement changes cadence. Rebuild dirty membership only, then arm
  -- once after the immediate evaluations below.
  local pollSetRebuilt = false
  if pollSetDirty then
    RebuildPollSet(true)
    pollSetRebuilt = true
  end
  if pollCount <= 0 then
    if pollSetRebuilt then RearmPoll(pollSettlePending) end
    return
  end

  -- Evaluate immediately at both edges, then re-arm at the cadence that
  -- matches the new state. Stopping is the player's final settled value but
  -- not the unit's, so the heartbeat stays armed at the idle interval.
  if pollCount == 1 and pollUnits[1] == "target" and pollBossCount == 0 and not Forever.hostile then
    local frame = FrameForUnit("target")
    if FrameRangeActive(frame) and MSUF_UnitEditModeActive ~= true
      and UnitInRange and UF.ApplyRangeBoolean and UnitExistsPlain("target") then
      local inRange, checked = UnitInRange("target")
      if issecretvalue(checked) == true then
        local fallback = targetInRange > 0 or targetChecked == 0
        frame._msufRangeInRange = nil
        frame._msufRangeMulApplied = nil
        UF.ApplyRangeBoolean(frame, inRange, checked, false, fallback)
      elseif checked == true or checked == 1 then
        if issecretvalue(inRange) == true then
          frame._msufRangeInRange = nil
          frame._msufRangeMulApplied = nil
          UF.ApplyRangeBoolean(frame, inRange, true, false)
        else
          ApplyMul(frame, inRange == true or inRange == 1, false, true)
        end
      else
        local fallback, fallbackChecked
        if targetChecked > 0 then
          fallback = TargetSpellResult()
        elseif Forever.minimum then
          fallback = nil
        elseif CLASSIC_TARGET_SAMPLING then
          fallback, fallbackChecked = DirectRange("target")
        else
          fallback = frame._msufRangeInRange
        end
        ApplyMul(frame, fallback, false, fallbackChecked)
      end
    else
      EvaluateUnit("target")
    end
  else
    for i = 1, pollCount do
      local token = pollUnits[i]
      if token == "target" and Forever.hostile and event == "PLAYER_STOPPED_MOVING" and not targetRetryStep then
        TargetRefresh(false)
      else
        EvaluateUnit(token)
      end
    end
    for i = 1, pollBossCount do
      EvaluateUnit(pollBossUnits[i])
    end
  end
  pollFallbackNextAt, pollBossNextAt = nil, nil
  if event == "PLAYER_STARTED_MOVING" then
    pollSettlePending = true
    RearmPoll(true)
  else
    pollSettlePending = false
    -- Both deadlines were cleared after the settled samples. With every
    -- unit event-covered and no boss cadence, only the old wake remains.
    if pollBlindCount <= 0 and pollBossCount <= 0 then return CancelPollTimer() end
    RearmPoll(false)
  end
end

local function DriverOnEvent(source, event, unit, a, b, c)
  if event == "SPELL_RANGE_CHECK_UPDATE" then
    OnTargetSpellRange(unit, a, b)
    return
  elseif IS_FOREVER and Forever.OnTargetEvent(event, unit) then
    return
  elseif event == "UNIT_IN_RANGE_UPDATE" then
    -- RegisterUnitEvent already matched this driver's small unit block. Its
    -- payload may name the backing party/raid token, or be entirely secret.
    -- The target-only route does not rebuild poll/spell registrations. Keep
    -- the existing reconciliation for other units sharing a driver block.
    if issecretvalue(unit) == true then
      if activeUnits.target and source and source._msufRangeUnitFirst == 1
        and source._msufRangeUnitLast == 1 then
        EvaluateUnit("target", false)
        return
      end
      MarkPollSetDirty()
      EvaluateDriverUnitChunk(source, true)
      RebuildPollSet()
      return
    end
    -- Target is first in BuildDriverUnitLists when active. Re-query its plain
    -- alias even when Blizzard reports a backing group token in the payload.
    if activeUnits.target and source and source._msufRangeUnitFirst == 1 then
      EvaluateUnit("target", false)
    end
    if unit and unit ~= "target" and activeUnits[unit] then
      MarkPollSetDirty()
      if not ApplyUnitInRangeEvent(unit, a) then
        EvaluateUnit(unit, true)
        RebuildPollSet()
      end
    end
    return
  elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
    QueueBossLifecycleRange()
    return
  elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE"
    or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
    local previousTargetSpell = targetEnemySpell
    if not RebuildSpells() and event == "SPELLS_CHANGED"
      and not (IS_FOREVER and activeUnits.target and targetChecked == 0 and not targetRetryStep) then return end
    MarkPollSetDirty()
    -- What the other armed spells answered says nothing about a new enemy spell.
    if targetEnemySpell ~= previousTargetSpell then TargetClearStates() end
    EvaluateAll(true, EnableSpellRangeCheck and (not targetRetryStep or targetEnemySpell ~= previousTargetSpell))
    RebuildPollSet()
    return
  end

  if issecretvalue(unit) == true then
    -- Restricted encounters can make UNIT_IN_RANGE_UPDATE's unit payload
    -- secret. RegisterUnitEvent already filtered the event to this driver's
    -- small unit block, so re-evaluate only that block with plain unit tokens.
    -- This preserves live boss fading in combat without restoring a poller.
    MarkPollSetDirty()
    EvaluateDriverUnitChunk(source, true)
    RebuildPollSet()
    return
  end

  if event == "PLAYER_STARTED_MOVING" or event == "PLAYER_STOPPED_MOVING" then
    HandleMovement(event)
    return
  end

  if event == "PLAYER_TARGET_CHANGED" then
    if not (activeUnits.target or activeUnits.targettarget) then
      -- Target identity still changes while Edit Mode suspends range writes.
      -- Drop old answers so the next live apply cannot reuse them.
      MarkTargetSpellSyncDirty()
      TargetClearStates()
      return
    end
    -- The new identity can switch UnitNeedsPoll between friendly, hostile, and
    -- neutral coverage even though the visible target frame itself stayed
    -- active. Evaluate target and targettarget in their established order, then
    -- rebuild membership once so neither scheduler work nor timer arms double.
    MarkPollSetDirty()
    local targetScheduled = ScheduleTargetRange()
    if not targetScheduled then
      MarkTargetSpellSyncDirty()
      TargetClearStates()
    end
    ScheduleTargetTargetRange(true)
    RebuildPollSet()
    return
  elseif event == "PLAYER_FOCUS_CHANGED" then
    ScheduleFocusRange()
    ScheduleFocusTargetRange()
    return
  elseif event == "UNIT_TARGET" then
    if unit == "target" then
      ScheduleTargetTargetRange()
    elseif unit == "focus" then
      ScheduleFocusTargetRange()
    elseif unit == "pet" then
      SchedulePetTargetRange()
    end
    return
  end

  MarkPollSetDirty()

  if event == "UNIT_PET" then
    if unit == "player" then
      EvaluateIfActive("pet", false)
      EvaluateIfActive("pettarget", false)
    end
  elseif event == "ARENA_OPPONENT_UPDATE" then
    EvaluateArenaUnits(false)
  elseif event == "PLAYER_ENTERING_WORLD"
    or event == "PLAYER_REGEN_DISABLED"
    or event == "PLAYER_REGEN_ENABLED" then
    if event == "PLAYER_ENTERING_WORLD" then
      RebuildSpells()
    elseif IS_FOREVER then
      MSUF.Util.InCombat(event)
      Forever.RestoreAfterBars()
    end
    EvaluateAll(true, EnableSpellRangeCheck and event == "PLAYER_ENTERING_WORLD")
  elseif unit and activeUnits[unit] then
    if unit == "target" then
      -- Unit-range/phase/connection edges do not imply a new target identity.
      -- Keep the event-owned spell state and only re-evaluate its composition.
      EvaluateUnit("target", false, true)
    elseif event == "UNIT_IN_RANGE_UPDATE" and ApplyUnitInRangeEvent(unit, a) then
      return
    else
      EvaluateUnit(unit, true)
    end
  end
  RebuildPollSet()
end
Driver.SetEventHandler(DriverOnEvent)

SyncRuntime = function()
  if activeCount > 0 then
    RegisterDriver(activeUnits, activeCount, EnableSpellRangeCheck ~= nil, Forever.swingEvents)
    SyncTargetSpells()
    if pollSetDirty == true then
      RebuildPollSet()
    elseif not pollQueued then
      RearmPoll(pollSettlePending)
    end
    return
  end
  TargetUnregisterSpells()
  WipeTable(activeUnits)
  activeCount = 0
  -- The spell/talent events live on the range driver. Once the last visible
  -- consumer is gone the driver is intentionally unregistered, so force a
  -- fresh known-spell selection when a consumer becomes visible again.
  spellsBuilt = false
  MarkTargetSpellSyncDirty()
  pollCount = 0
  pollBlindCount = 0
  pollBossCount = 0
  pollBossInterval = nil
  StopPollScheduler()
  pollSettlePending = false
  UnregisterDriver()
end

-- A configured frame is in the driver and evaluated while it is live. One that is not live
-- (hidden, or Edit Mode is open) leaves the driver and keeps no fade.
function Range.SyncFrame(frame, unit)
  local changed = SetFrameDriverActive(frame, true)
  if activeUnits[unit] ~= true then
    if changed then ClearUnit(unit, true) end
    return
  end
  if not spellsBuilt then
    RebuildSpells()
  elseif unit == "target" and targetSpellSyncDirty == true then
    SyncTargetSpells()
  end
  if EnableSpellRangeCheck and unit == "target" and (changed or (targetChecked == 0 and not targetRetryStep)) then
    TargetRefresh(true, frame)
  else
    EvaluateUnit(unit, true)
  end
end

function Range.RegisterFrame(frame, spec)
  if not frame then return false end
  HookFrameVisibility(frame)
  if UF.CompileAlphaRuntime then
    UF.CompileAlphaRuntime(frame, spec)
  end
  local unit = frame.MSUFUnitKey
  if frame._msufRangeUnit and frame._msufRangeUnit ~= unit and activeUnits[frame._msufRangeUnit] then
    if frame._msufRangeUnit == "target" then
      MarkTargetSpellSyncDirty()
    end
    activeUnits[frame._msufRangeUnit] = nil
    activeCount = activeCount - 1
    MarkPollSetDirty()
  end

  frame._msufRangeUnit = unit
  local range = spec and spec.range
  local supported = SUPPORTED_UNITS[unit] == true
  local active = range and range.active == true and supported
  frame._msufRangeUnitSupported = supported or nil
  frame._msufRangeActiveCfg = active == true or nil
  frame._msufRangeOutAlpha = active and (tonumber(range.alpha) or 1) or nil
  local oldUpdateRate = frame._msufRangeUpdateRate
  local updateRate = active and BOSS_UNIT_SET[unit] and tonumber(range.updateRate) or nil
  if not updateRate or updateRate < 1 then
    updateRate = nil
  elseif updateRate > MAX_BOSS_UPDATE_RATE then
    updateRate = MAX_BOSS_UPDATE_RATE
  end
  frame._msufRangeUpdateRate = updateRate
  if oldUpdateRate ~= updateRate then MarkPollSetDirty() end
  if not active then
    if activeUnits[unit] then
      if unit == "target" then
        MarkTargetSpellSyncDirty()
      end
      activeUnits[unit] = nil
      activeCount = activeCount - 1
      MarkPollSetDirty()
    end
    ClearUnit(unit, true)
    SyncRuntime()
    return false
  end

  Range.SyncFrame(frame, unit)
  SyncRuntime()
  return true
end

function Range.UnregisterFrame(frame)
  local unit = frame and (frame._msufRangeUnit or frame.MSUFUnitKey)
  if unit and activeUnits[unit] then
    if unit == "target" then
      MarkTargetSpellSyncDirty()
    end
    activeUnits[unit] = nil
    activeCount = activeCount - 1
    MarkPollSetDirty()
  end
  if frame then
    frame._msufRangeUnit = nil
    frame._msufRangeUnitSupported = nil
    frame._msufRangeActiveCfg = nil
    frame._msufRangeOutAlpha = nil
    frame._msufRangeUpdateRate = nil
    ApplyMul(frame, nil, true)
  end
  SyncRuntime()
end

function Range.Refresh(unit)
  if unit then
    EvaluateUnit(unit, true)
  else
    EvaluateAll(true)
  end
  MarkPollSetDirty()
  RebuildPollSet()
end

ExportPublic("MSUF_UF_RangeFade_Refresh", Range.Refresh)

-- FrameRangeActive and the poll set read the Edit Mode flag. No apply follows its flip when combat closes
-- Edit Mode, and this driver may have handled that combat edge with the flag still up.
MSUF.Require("MSUF_RegisterAnyEditModeListener", "UnitFrames/Range/MSUF_UF_RangeFade.lua")(function()
  for i = 1, #RANGE_UNITS do
    local unit = RANGE_UNITS[i]
    local frame = FrameForUnit(unit)
    if frame and frame._msufRangeActiveCfg == true then Range.SyncFrame(frame, unit) end
  end
  MarkPollSetDirty()
  SyncRuntime()
end)

local RangeFade = {}

function RangeFade.IsEnabled(frame, spec)
  return spec and spec.range and spec.range.active == true and SUPPORTED_UNITS[frame and frame.MSUFUnitKey] == true
end

function RangeFade.Apply(frame, spec)
  Range.RegisterFrame(frame, spec)
end

function RangeFade.Update(frame)
  -- UF.ApplyElementToFrame runs Apply (Range.RegisterFrame) right before this
  -- update, so registering again repeated the whole pass: alpha compile, range
  -- evaluation and driver sync. Only a frame whose registration no longer
  -- matches its unit still needs one.
  if frame and frame._msufRangeUnit ~= frame.MSUFUnitKey then
    Range.RegisterFrame(frame, frame.MSUFSpec)
  end
end

function RangeFade.Disable(frame)
  Range.UnregisterFrame(frame)
end

UF.RegisterElement("RangeFade", RangeFade)
