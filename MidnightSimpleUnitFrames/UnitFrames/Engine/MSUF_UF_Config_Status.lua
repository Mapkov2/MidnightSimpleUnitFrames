local _, MSUF = ...

--- UnitFrames/Engine/MSUF_UF_Config_Status.lua
---
--- Status part of the cold unit-frame config compiler: the indicator entries
--- (leader, raid marker, level, PvP, resting, ...), the dead/ghost/AFK/DND
--- status texts with the AFK timer, and the PvP indicator context with its
--- drivers. UnitFrames/Engine/MSUF_UF_Config.lua compiles every other part of
--- a unit spec, loads right after this file and calls Config.Status.

local UF = MSUF.UF
UF.Config = UF.Config or {}
local Config = UF.Config
local Shared = UF.Shared

local type = type
local tonumber = tonumber
local tostring = tostring
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsInInstance = IsInInstance
local GetInstanceInfo = GetInstanceInfo
local wipe = wipe or table.wipe
local Clamp01 = UF.Clamp01
local Number = UF.NumberWithFallback
local Bool = UF.BoolWithFallback

local function ClampStatusLayer(value, fallback)
  value = Number(value, fallback or 7)
  value = math.floor(value + 0.5)
  if value < 0 then
    return 0
  elseif value > 30 then
    return 30
  end
  return value
end

--- The stored status value: the unit's key, then its legacy key, then the
--- same pair on general. StatusBool and StatusNumber apply their fallback.
local function StatusBool(conf, general, key, fallback, legacyKey)
  local value = conf and conf[key]
  if value ~= nil then return value == true end
  if legacyKey and conf then
    value = conf[legacyKey]
    if value ~= nil then return value == true end
  end
  if general then
    value = general[key]
    if value ~= nil then return value == true end
    if legacyKey then
      value = general[legacyKey]
      if value ~= nil then return value == true end
    end
  end
  return fallback
end

local Secrets = MSUF.Secrets or {}
local PlainTrue = Secrets.PlainTrue

local function APIBool(fn, ...)
  if type(fn) ~= "function" then
    return false
  end
  return PlainTrue(fn(...)) == true
end

local function CurrentInstanceType()
  if IsInInstance then
    local _, instanceType = IsInInstance()
    if type(instanceType) == "string" and instanceType ~= "" then
      return instanceType
    end
  end
  if GetInstanceInfo then
    local _, instanceType = GetInstanceInfo()
    if type(instanceType) == "string" and instanceType ~= "" then
      return instanceType
    end
  end
  return nil
end

local _pvpContextKnown, _pvpContextActive = false, false

local function UnitFramePVPContextualDisabled()
  local gameRules = C_GameRules
  local enum = Enum
  local rule = enum and enum.GameRule and enum.GameRule.UnitFramePvPContextualDisabled
  return gameRules and type(gameRules.IsGameRuleActive) == "function" and rule ~= nil
    and APIBool(gameRules.IsGameRuleActive, rule)
end

local function SupportsPVPFactionBadge(unit)
  return MSUF.Client.IsRetail and (unit == "target" or unit == "focus")
end

local targetPVPAllowed, targetPVPOpenWorld
local TARGET_PVP_SCOPE_EVENTS = { PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, ACTIVE_GAME_MODE_UPDATED = true }

local function ReadTargetPVPScope()
  local allowed = not UnitFramePVPContextualDisabled()
  return allowed, allowed and CurrentInstanceType() == "none"
end

function UF.TargetPVPScope()
  if targetPVPAllowed == nil then
    targetPVPAllowed, targetPVPOpenWorld = ReadTargetPVPScope()
  end
  return targetPVPAllowed, targetPVPOpenWorld
end

local function RepaintTargetPVP(frame, allowedChanged)
  local status = frame and frame._msufStatusIndicatorStatus
  local pvp = status and status.pvp
  if pvp and pvp.enabled and pvp.followsTarget and (allowedChanged or pvp.showOpenWorldFaction) then
    MSUF.UFStatusRuntime.UpdatePVP(frame, status)
  end
end

local function RefreshTargetPVPScope()
  if targetPVPAllowed == nil then return end
  local allowed, openWorld = ReadTargetPVPScope()
  local allowedChanged = allowed ~= targetPVPAllowed
  if not allowedChanged and openWorld == targetPVPOpenWorld then return end
  targetPVPAllowed, targetPVPOpenWorld = allowed, openWorld
  RepaintTargetPVP(UF.frames.target, allowedChanged)
  RepaintTargetPVP(UF.frames.focus, allowedChanged)
end

local function ComputePVPIndicatorContextActive(warModeOverride)
  if UnitFramePVPContextualDisabled() then return false end
  local instanceType = CurrentInstanceType()
  if instanceType == "pvp" or instanceType == "arena" then
    return true
  elseif instanceType == "party" or instanceType == "raid" then
    return false
  end

  -- WAR_MODE_STATUS_UPDATE carries the new desired state. Treat it as the
  -- authoritative boundary so a still-active deactivation timer cannot keep
  -- the compiled UF/GF PvP paths warm after War Mode was switched off.
  if warModeOverride ~= nil then
    return warModeOverride == true
  end

  local cpvp = C_PvP
  if not cpvp then return false end
  -- Outside PvP instances the Retail badge follows the War Mode setting.
  if type(cpvp.IsWarModeDesired) == "function" then
    return APIBool(cpvp.IsWarModeDesired)
  end
  return APIBool(cpvp.IsWarModeActive)
end

function UF.InvalidatePVPIndicatorContext()
  _pvpContextKnown = false
end

function UF.PVPIndicatorContextActive()
  if not _pvpContextKnown then
    _pvpContextActive = ComputePVPIndicatorContextActive() == true
    _pvpContextKnown = true
  end
  return _pvpContextActive == true
end

local PVP_CONTEXT_REFRESH_ELEMENTS = { "StatusIndicators", "PVPIndicator", "GroupStatusRuntime" }
-- Assigned on clients that repaint the context-gated indicators in place.
local RepaintPVPIndicators
local PVP_CONTEXT_FORCE_EVENTS = {
  ACTIVE_GAME_MODE_UPDATED = true,
  PLAYER_ENTERING_WORLD = true,
  WAR_MODE_STATUS_UPDATE = true,
}

--- startupEntry: the PLAYER_ENTERING_WORLD of a login or UI reload. Every spec
--- reads the context through this cache and only this function invalidates it
--- (uf_engine_client_gates_smoke pins that), so an unread context is in no spec
--- and an unchanged one needs no recompile.
function UF.RefreshPVPIndicatorContext(reason, force, warModeOverride, startupEntry)
  local oldKnown, oldActive = _pvpContextKnown, _pvpContextActive
  local active
  if warModeOverride ~= nil then
    active = ComputePVPIndicatorContextActive(warModeOverride == true) == true
    _pvpContextActive = active
    _pvpContextKnown = true
  else
    UF.InvalidatePVPIndicatorContext()
    active = UF.PVPIndicatorContextActive()
  end
  if startupEntry == true and (not oldKnown or oldActive == active) then
    return false
  end
  if force ~= true and oldKnown and oldActive == active then
    return false
  end
  -- A flag-based context flip only repaints the prepared textures, even in combat.
  if RepaintPVPIndicators then
    RepaintPVPIndicators()
    return true
  end
  local success = true
  if UF.RefreshElements then
    success = UF.RefreshElements(nil, PVP_CONTEXT_REFRESH_ELEMENTS, reason or "MSUF_PVP_CONTEXT") ~= false
  end
  local gf = MSUF.GF
  if gf then
    if gf.RefreshVisuals then
      local _, applied = gf.RefreshVisuals(nil, gf.DIRTY_VISUAL)
      if applied == false then success = false end
    elseif gf.RefreshAll then
      local _, applied = gf.RefreshAll()
      if applied == false then success = false end
    end
  end
  return success
end

local function RegisterPVPContextEvent(frame, event)
  frame:RegisterEvent(event)
end

local IS_FOREVER = MSUF.Client.IsForever == true
local PVP_CONTEXT_GATED = IS_FOREVER or MSUF.Client.Family == "Classic"

local function SupportsPVPCountdown(unit)
  return IS_FOREVER and unit == "player"
end

-- Classic and Forever follow the player's PvP flag. Keep configured indicators
-- ready so a flag change in combat only updates textures.
if PVP_CONTEXT_GATED then
  RepaintPVPIndicators = function()
    local runtime = MSUF.UFStatusRuntime
    local update = runtime and runtime.UpdatePVP
    if type(update) ~= "function" then return end
    local frames = UF.attachedFrameList
    for i = 1, #frames do
      local frame = frames[i]
      local status = frame._msufStatusIndicatorStatus or frame._msufGFStatusRuntimeStatus
      local pvp = status and status.pvp
      if pvp and pvp.enabled == true and pvp.contextGated == true then
        update(frame, status)
      end
    end
  end
  local UnitIsPVP, UnitIsPVPFreeForAll, IsPVPTimerRunning = UnitIsPVP, UnitIsPVPFreeForAll, IsPVPTimerRunning
  ComputePVPIndicatorContextActive = function()
    if IS_FOREVER and UnitFramePVPContextualDisabled() then return false end
    local instanceType = CurrentInstanceType()
    if instanceType == "pvp" or instanceType == "arena" then
      return true
    elseif instanceType == "party" or instanceType == "raid" then
      return false
    end
    local cpvp = C_PvP
    if cpvp and (APIBool(cpvp.IsWarModeActive) or APIBool(cpvp.IsWarModeDesired)) then
      return true
    end
    return APIBool(UnitIsPVPFreeForAll, "player")
      or APIBool(UnitIsPVP, "player")
      or APIBool(IsPVPTimerRunning)
  end
  if not UF.pvpIndicatorContextDriver then
    local pvpDriver = MSUF.Lifecycle.OwnSystemFrame("frames", CreateFrame("Frame"))
    pvpDriver:SetScript("OnEvent", function(_, event, unit)
      local forced = PVP_CONTEXT_FORCE_EVENTS[event] == true
      -- The native flag event carries a boolean, independently of the unit events.
      if not forced and event ~= "PLAYER_PVP_FLAG_CHANGED" and unit and unit ~= "player" then return end
      if TARGET_PVP_SCOPE_EVENTS[event] then RefreshTargetPVPScope() end
      UF.RefreshPVPIndicatorContext(nil, forced)
    end)
    local supportsEvent = MSUF.Client.SupportsEvent
    local function RegisterFlagContextEvent(event, unit)
      if not supportsEvent(event) then return end
      if unit then
        pvpDriver:RegisterUnitEvent(event, unit)
      else
        pvpDriver:RegisterEvent(event)
      end
    end
    RegisterFlagContextEvent("PLAYER_ENTERING_WORLD")
    RegisterFlagContextEvent("ZONE_CHANGED_NEW_AREA")
    RegisterFlagContextEvent("PVP_TIMER_UPDATE")
    if IS_FOREVER then
      RegisterFlagContextEvent("ACTIVE_GAME_MODE_UPDATED")
      RegisterFlagContextEvent("PLAYER_PVP_FLAG_CHANGED")
      RegisterFlagContextEvent("WAR_MODE_STATUS_UPDATE")
    else
      RegisterFlagContextEvent("PLAYER_FLAGS_CHANGED")
    end
    RegisterFlagContextEvent("UNIT_FACTION", "player")
    UF.pvpIndicatorContextDriver = pvpDriver
  end
end

if not UF.pvpIndicatorContextDriver then
  local pvpDriver = MSUF.Lifecycle.OwnSystemFrame("frames", CreateFrame("Frame"))
  pvpDriver:SetScript("OnEvent", function(self, event, arg1, arg2)
    if TARGET_PVP_SCOPE_EVENTS[event] then RefreshTargetPVPScope() end
    -- This driver owns cold recompilation only. PvP textures already have their
    -- native per-frame event routing, so never query context or rebuild UF/GF
    -- specs in combat. One combat end catches up with a context that changed.
    if InCombatLockdown and InCombatLockdown() then
      self:RegisterEvent("PLAYER_REGEN_ENABLED")
      return
    end
    if event == "PLAYER_REGEN_ENABLED" then
      self:UnregisterEvent("PLAYER_REGEN_ENABLED")
      UF.RefreshPVPIndicatorContext()
      return
    end
    if event == "PLAYER_FLAGS_CHANGED" then
      if arg1 == "player" then UF.RefreshPVPIndicatorContext() end
      return
    end
    local force = PVP_CONTEXT_FORCE_EVENTS[event] == true
    local warModeOverride
    if event == "WAR_MODE_STATUS_UPDATE" then
      warModeOverride = PlainTrue(arg1) == true
    end
    -- A login or UI reload (isInitialLogin, isReloadingUi) enters the world
    -- right after the PLAYER_LOGIN build compiled every spec against the cached
    -- context: recompile only for a changed context. Zone transitions still force.
    local startupEntry = event == "PLAYER_ENTERING_WORLD" and (arg1 == true or arg2 == true)
    -- This is a compile boundary, not just a repaint: false disables the
    -- cached UF status path and the GF runtime/event path before both refresh.
    UF.RefreshPVPIndicatorContext(
      "MSUF_PVP_CONTEXT_" .. tostring(event),
      force,
      warModeOverride,
      startupEntry
    )
  end)
  RegisterPVPContextEvent(pvpDriver, "ACTIVE_GAME_MODE_UPDATED")
  RegisterPVPContextEvent(pvpDriver, "PLAYER_ENTERING_WORLD")
  RegisterPVPContextEvent(pvpDriver, "ZONE_CHANGED_NEW_AREA")
  RegisterPVPContextEvent(pvpDriver, "WAR_MODE_STATUS_UPDATE")
  pvpDriver:RegisterUnitEvent("PLAYER_FLAGS_CHANGED", "player")
  UF.pvpIndicatorContextDriver = pvpDriver
end

local function StatusNumber(conf, general, key, fallback, legacyKey)
  local value = conf and conf[key]
  if value == nil then
    if legacyKey and conf then value = conf[legacyKey] end
    if value == nil and general then
      value = general[key]
      if value == nil and legacyKey then value = general[legacyKey] end
    end
  end
  if value == nil then return fallback or nil end
  if type(value) == "number" then return value end
  return tonumber(value) or fallback or nil
end

local function StatusString(conf, general, key, fallback, legacyKey)
  if conf then
    local value = conf[key]
    if type(value) == "string" and value ~= "" then return value end
    if legacyKey then
      value = conf[legacyKey]
      if type(value) == "string" and value ~= "" then return value end
    end
  end
  if general then
    local value = general[key]
    if type(value) == "string" and value ~= "" then return value end
    if legacyKey then
      value = general[legacyKey]
      if type(value) == "string" and value ~= "" then return value end
    end
  end
  return fallback or ""
end

local function StatusAllowed(key, id)
  if id == "leader" or id == "assist" or id == "combat" or id == "incomingRes" then
    return key == "player" or key == "target"
  elseif id == "pvp" then
    return key == "player" or key == "target" or key == "focus" or key == "targettarget" or key == "focustarget" or key == "pettarget"
      or key == "arena"
  elseif id == "resting" or id == "stance" then
    return key == "player"
  elseif id == "raidGroup" then
    return key == "player" or key == "target" or key == "targettarget" or key == "focustarget" or key == "pettarget" or key == "focus"
  elseif id == "elite" then
    return key == "target" or key == "focus" or key == "targettarget" or key == "focustarget" or key == "pettarget" or key == "boss"
  elseif id == "petHappiness" or id == "petXP" then
    return key == "pet"
  elseif id == "threat" then
    return key == "target" or key == "focus" or key == "boss"
  end
  return true
end

local function CompileStatusEntry(status, id, conf, general, key, showKey, fallbackShow, sizeKey, fallbackSize,
    anchorKey, fallbackAnchor, xKey, fallbackX, yKey, fallbackY, layerKey, fallbackLayer, legacyLayerKey)
  local entry = status[id] or {}
  status[id] = entry
  entry.enabled = StatusAllowed(key, id) and StatusBool(conf, general, showKey, fallbackShow) or false
  entry.size = StatusNumber(conf, general, sizeKey, fallbackSize)
  entry.anchor = StatusString(conf, general, anchorKey, fallbackAnchor)
  entry.x = StatusNumber(conf, general, xKey, fallbackX)
  entry.y = StatusNumber(conf, general, yKey, fallbackY)
  entry.layer = ClampStatusLayer(StatusNumber(conf, general, layerKey, fallbackLayer, legacyLayerKey), fallbackLayer)
  return entry
end

--- Indicator text colors are stored as a complete R/G/B triple or not at all.
--- Unlike StatusNumber this read is nil-preserving on purpose: an unset triple
--- has to keep inheriting the frame's resolved font color, so profiles that
--- never picked a color are not silently pinned to white.
local function StatusColorKeys(prefix)
  return { prefix .. "ColorR", prefix .. "ColorG", prefix .. "ColorB" }
end

local function ApplyStatusColor(entry, conf, general, colorKeys)
  local r, g, b
  if colorKeys then
    local rk, gk, bk = colorKeys[1], colorKeys[2], colorKeys[3]
    r, g, b = conf[rk], conf[gk], conf[bk]
    if r == nil then r = general[rk] end
    if g == nil then g = general[gk] end
    if b == nil then b = general[bk] end
    r, g, b = tonumber(r), tonumber(g), tonumber(b)
  end
  if r and g and b then
    entry.colorR, entry.colorG, entry.colorB = Clamp01(r, 1), Clamp01(g, 1), Clamp01(b, 1)
  else
    entry.colorR, entry.colorG, entry.colorB = nil, nil, nil
  end
  return entry
end

local function StatusEntryDef(id, showKey, showDefault, sizeKey, sizeDefault, anchorKey, anchorDefault, xKey,
    xDefault, yKey, yDefault, layerKey, layerDefault, style, symbol, customIcon, legacyLayerKey, colorPrefix)
  return {
    id, showKey, showDefault, sizeKey, sizeDefault, anchorKey, anchorDefault, xKey, xDefault, yKey, yDefault,
    layerKey, layerDefault,
    style = style, symbol = symbol, customIcon = customIcon, legacyLayerKey = legacyLayerKey,
    colorKeys = colorPrefix and StatusColorKeys(colorPrefix),
  }
end

local function PrefixedStatusDef(id, showKey, showDefault, prefix, sizeDefault, anchorDefault, xDefault, yDefault, layerDefault, style, symbol, customIcon)
  return StatusEntryDef(id, showKey, showDefault,
    prefix .. "Size", sizeDefault, prefix .. "Anchor", anchorDefault,
    prefix .. "OffsetX", xDefault, prefix .. "OffsetY", yDefault,
    prefix .. "Layer", layerDefault, style, symbol, customIcon, nil, prefix)
end

local UNIT_STATUS_ENTRY_DEFS = {
  PrefixedStatusDef("leader", "showLeaderIcon", true, "leaderIcon", 14, "TOPLEFT", 0, 3, 7,
    { "leaderIconStyle", "BLIZZARD" }, nil, { "leaderIconCustomIcon", "" }),
  PrefixedStatusDef("assist", "showLeaderIcon", true, "leaderIcon", 14, "TOPLEFT", 0, 3, 7,
    { "assistIconStyle", "BLIZZARD", "leaderIconStyle" }, nil, { "assistIconCustomIcon", "" }),
  PrefixedStatusDef("raidMarker", "showRaidMarker", true, "raidMarker", 18, "TOPLEFT", 16, 3, 7, nil, nil, { "raidMarkerCustomIcon", "" }),
  PrefixedStatusDef("level", "showLevelIndicator", true, "levelIndicator", 14, "NAMERIGHT", 0, 0, 7),
  PrefixedStatusDef("bossNumber", "showBossNumberIndicator", false, "bossNumberIndicator", 14, "TOPLEFT", 4, -4, 7),
  PrefixedStatusDef("race", "showRaceIndicator", false, "raceIndicator", 14, "NAMERIGHT", 0, 0, 7),
  PrefixedStatusDef("classText", "showClassTextIndicator", false, "classTextIndicator", 14, "NAMERIGHT", 0, 0, 7),
  StatusEntryDef("raidGroup", "showRaidGroupInName", false, "raidGroupNameSize", 12, "raidGroupNameAnchor",
    "NAMERIGHT", "raidGroupNameOffsetX", 3, "raidGroupNameOffsetY", 0, "raidGroupNameLayer", 5,
    { "raidGroupNameStyle", "PAREN" }, nil, nil, "nameTextLayer", "raidGroupName"),
  PrefixedStatusDef("elite", "showEliteIcon", true, "eliteIcon", 20, "TOPRIGHT", 2, 2, 7, nil, nil, { "eliteIconCustomIcon", "" }),
  PrefixedStatusDef("combat", "showCombatStateIndicator", true, "combatStateIndicator", 18, "TOPLEFT", 0, 0, 7,
    nil, { "combatStateIndicatorSymbol", "DEFAULT" }, { "combatStateIndicatorCustomIcon", "" }),
  PrefixedStatusDef("resting", "showRestingIndicator", true, "restedStateIndicator", 39, "TOPLEFT", -40, 50, 25,
    { "restedStateIndicatorIconStyle", "BLIZZARD" },
    { "restedStateIndicatorSymbol", "rested_blizzard_animated", "restingStateIndicatorSymbol" },
    { "restedStateIndicatorCustomIcon", "" }),
  PrefixedStatusDef("incomingRes", "showIncomingResIndicator", true, "incomingResIndicator", 18, "TOPRIGHT", 0, 0, 7,
    nil, { "incomingResIndicatorSymbol", "DEFAULT" }, { "incomingResIndicatorCustomIcon", "" }),
  PrefixedStatusDef("pvp", "showPvpIndicator", true, "pvpIndicator", 18, "TOPRIGHT", 0, 0, 7, nil, nil, { "pvpIndicatorCustomIcon", "" }),
  PrefixedStatusDef("stance", "showStanceIndicator", false, "stanceIndicator", 12, "TOP", 0, -2, 7),
}
-- Hunter pet happiness exists on WoW Forever, Classic Era and TBC, which all
-- compile here. Midnight and Mists get no entry at all.
if MSUF.Client.SupportsPetHappiness == true then
  UNIT_STATUS_ENTRY_DEFS[#UNIT_STATUS_ENTRY_DEFS + 1] =
    PrefixedStatusDef("petHappiness", "showPetHappinessIndicator", true, "petHappinessIndicator", 24, "RIGHT", -7, -4, 7)
end
-- The threat percentage text exists on WoW Forever, Classic Era and TBC (see
-- Game/Shared/UnitFrames/MSUF_UF_ThreatText.lua). Default on, in the bottom-left
-- corner that no other status element uses; Midnight and Mists get no entry.
if MSUF.Client.SupportsThreatText == true then
  UNIT_STATUS_ENTRY_DEFS[#UNIT_STATUS_ENTRY_DEFS + 1] =
    PrefixedStatusDef("threat", "showThreatIndicator", true, "threatIndicator", 11, "BOTTOMLEFT", 6, 2, 7)
end

if MSUF.Client.IsClassic == true then
  UNIT_STATUS_ENTRY_DEFS[#UNIT_STATUS_ENTRY_DEFS + 1] =
    PrefixedStatusDef("petXP", "showPetXPBar", true, "petXPBar", 8, "BOTTOM", 0, -5, 7)
end

local UNIT_STATUS_TEXT_STATE_DEFS = {
  { "statusDeadText", "statusDeadTextEnabled", "showDead", true, "statusText" },
  { "statusGhostText", "statusGhostTextEnabled", "showGhost", true, "statusGhostText" },
  { "statusAFKText", "statusAFKTextEnabled", "showAFK", false, "statusAFKText" },
  { "statusDNDText", "statusDNDTextEnabled", "showDND", false, "statusDNDText" },
}

for i = 1, #UNIT_STATUS_TEXT_STATE_DEFS do
  local def = UNIT_STATUS_TEXT_STATE_DEFS[i]
  def.colorKeys = StatusColorKeys(def[5])
end
local AFK_TIMER_COLOR_KEYS = StatusColorKeys("statusAFKTimer")
local CONSUMPTION_TEXT_DEF = { "statusConsumptionText", "statusConsumptionTextEnabled", nil, false, "statusConsumptionText" }
CONSUMPTION_TEXT_DEF.colorKeys = StatusColorKeys(CONSUMPTION_TEXT_DEF[5])

local function CompileUnitStatusTextState(status, conf, general, def, fallbackSize)
  local id, showKey, legacyStateKey, defaultShow, prefix = def[1], def[2], def[3], def[4], def[5]
  local entry = status[id] or {}
  status[id] = entry
  local explicit = conf and conf[showKey]
  if explicit == nil then explicit = general and general[showKey] end
  if explicit == nil then
    local states = general and type(general.statusIndicators) == "table" and general.statusIndicators or nil
    local legacyState = states and states[legacyStateKey]
    if legacyState == nil then legacyState = defaultShow end
    entry.enabled = StatusBool(conf, general, "statusTextEnabled", true) and legacyState == true
  else
    entry.enabled = Bool(explicit, defaultShow)
  end
  local legacyPrefix = legacyStateKey and prefix ~= "statusText" and "statusText" or nil
  entry.size = StatusNumber(conf, general, prefix .. "Size", fallbackSize, legacyPrefix and (legacyPrefix .. "Size"))
  entry.anchor = StatusString(conf, general, prefix .. "Anchor", "CENTER", legacyPrefix and (legacyPrefix .. "Anchor"))
  entry.x = StatusNumber(conf, general, prefix .. "OffsetX", 0, legacyPrefix and (legacyPrefix .. "OffsetX"))
  entry.y = StatusNumber(conf, general, prefix .. "OffsetY", 0, legacyPrefix and (legacyPrefix .. "OffsetY"))
  entry.layer = ClampStatusLayer(StatusNumber(conf, general, prefix .. "Layer", 7, legacyPrefix and (legacyPrefix .. "Layer")), 7)
  ApplyStatusColor(entry, conf, general, def.colorKeys)
  return entry
end

local function CompileStatusEntryDef(status, conf, general, key, def, fallbackSize)
  local entry = CompileStatusEntry(status, def[1], conf, general, key,
    def[2], def[3], def[4], fallbackSize or def[5], def[6], def[7],
    def[8], def[9], def[10], def[11], def[12], def[13], def.legacyLayerKey)
  local style = def.style
  if style then
    entry.style = StatusString(conf, general, style[1], style[2])
  end
  local symbol = def.symbol
  if symbol then
    entry.symbol = StatusString(conf, general, symbol[1], symbol[2], symbol[3])
  end
  local customIcon = def.customIcon
  if customIcon then
    entry.customIcon = StatusString(conf, general, customIcon[1], customIcon[2])
  end
  ApplyStatusColor(entry, conf, general, def.colorKeys)
  return entry
end

local function CompileUnitStatus(out, conf, general, key)
  out.status = out.status or {}
  local status = out.status
  status.key = key
  local statusAlpha = StatusNumber(conf, general, "stateIconsAlpha", 1, "statusIconsAlpha")
  if statusAlpha > 1 then
    statusAlpha = statusAlpha / 100
  end
  status.alpha = Clamp01(statusAlpha, 1)
  status.testMode = StatusBool(conf, general, "stateIconsTestMode", false, "statusIconsTestMode")
  if status.testMode then
    local menu = MSUF.MSUF2
    status.testMode = menu and menu.frame and menu.frame:IsShown() or false
  end
  status.useMidnight = StatusBool(conf, general, "statusIconsUseMidnightStyle", false)

  local levelSize = Number(conf.nameFontSize or general.nameFontSize, out.nameFontSize)
  -- raidGroupNameSize ships unseeded on purpose: an untouched profile keeps
  -- the inline group number at the frame's name font size, exactly as it looked
  -- while the two shared one key.
  local raidGroupSize = out.nameFontSize
  local statusTextSize = out.nameFontSize + 2
  for i = 1, #UNIT_STATUS_ENTRY_DEFS do
    local def = UNIT_STATUS_ENTRY_DEFS[i]
    local id = def[1]
    -- Icons, the threat text and the pet XP bar keep their def's own size; only the name-like texts follow the name.
    local fallbackSize
    if id == "level" or id == "bossNumber" or id == "race" or id == "classText" or id == "stance" then
      fallbackSize = levelSize
    elseif id == "raidGroup" then
      fallbackSize = raidGroupSize
    end
    CompileStatusEntryDef(status, conf, general, key, def, fallbackSize)
  end
  if status.petXP then
    local width = StatusNumber(conf, general, "petXPBarWidth", 80)
    if width < 8 then width = 8 elseif width > 400 then width = 400 end
    status.petXP.width = width
  end

  -- Level difficulty coloring defaults on, but a profile that already picked a
  -- level text color keeps that color until the toggle is set explicitly.
  local level = status.level
  if level then
    level.difficultyColor = StatusBool(conf, general, "levelIndicatorDifficultyColor", level.colorR == nil)
    level.difficultyColors = level.difficultyColor and Shared.ResolveLevelDifficultyColors(general) or nil
    -- WoW Forever's Camelot unitframes center the level over the stock
    -- UI-HUD-UnitFrame-SmallCircle atlas. Keep it opt-in so every existing
    -- profile remains plain text, while the same status anchor/size/layer still
    -- owns both the number and its badge.
    level.foreverBadge = StatusBool(conf, general, "levelIndicatorForeverBadge", false)
  end
  -- The threat color curve follows the same rule: on, unless the frame already
  -- picked its own threat text color. The palette is global and resolved by the
  -- threat module (Game/Shared/UnitFrames/MSUF_UF_ThreatText.lua).
  local threat = status.threat
  if threat then
    threat.colorCurve = StatusBool(conf, general, "threatIndicatorColorCurve", threat.colorR == nil)
    -- A dark plate behind the number keeps it readable on red enemy bars.
    threat.background = StatusBool(conf, general, "threatIndicatorBackground", true)
  end

  local statusTextStates = {}
  for i = 1, #UNIT_STATUS_TEXT_STATE_DEFS do
    statusTextStates[i] = CompileUnitStatusTextState(status, conf, general, UNIT_STATUS_TEXT_STATE_DEFS[i], statusTextSize)
  end
  local deadText, ghostText, afkText, dndText = statusTextStates[1], statusTextStates[2], statusTextStates[3], statusTextStates[4]
  local baseText = deadText.enabled and deadText or ghostText.enabled and ghostText
    or afkText.enabled and afkText or dndText.enabled and dndText or deadText
  local statusText = status.statusText or {}
  status.statusText = statusText
  statusText.enabled = deadText.enabled or ghostText.enabled or afkText.enabled or dndText.enabled
  statusText.size, statusText.anchor = baseText.size, baseText.anchor
  statusText.x, statusText.y, statusText.layer = baseText.x, baseText.y, baseText.layer
  statusText.colorR, statusText.colorG, statusText.colorB = baseText.colorR, baseText.colorG, baseText.colorB
  statusText.showDead, statusText.showGhost = deadText.enabled, ghostText.enabled
  statusText.showAFK, statusText.showDND = afkText.enabled, dndText.enabled
  statusText.dead, statusText.ghost, statusText.afk, statusText.dnd = deadText, ghostText, afkText, dndText
  if IS_FOREVER and (key == "player" or key == "target" or key == "focus") then
    local consumption = CompileUnitStatusTextState(status, conf, general, CONSUMPTION_TEXT_DEF, 16)
    statusText.consumption = consumption
    statusText.showConsumption = consumption.enabled
    statusText.enabled = statusText.enabled or consumption.enabled
  end

  -- AFK duration has independent visibility and placement.
  local afkTimer = statusText.afkTimer or {}
  statusText.afkTimer = afkTimer
  local afkTimerShow = conf and conf.statusAFKTimerEnabled
  if afkTimerShow == nil then afkTimerShow = general and general.statusAFKTimerEnabled end
  afkTimer.enabled = afkTimerShow == true
  statusText.enabled = statusText.enabled or afkTimer.enabled
  afkTimer.size = StatusNumber(conf, general, "statusAFKTimerSize", 12)
  afkTimer.anchor = StatusString(conf, general, "statusAFKTimerAnchor", "CENTER")
  afkTimer.x = StatusNumber(conf, general, "statusAFKTimerOffsetX", 0)
  afkTimer.y = StatusNumber(conf, general, "statusAFKTimerOffsetY", -14)
  afkTimer.layer = ClampStatusLayer(StatusNumber(conf, general, "statusAFKTimerLayer", 7), 7)
  ApplyStatusColor(afkTimer, conf, general, AFK_TIMER_COLOR_KEYS)
  if afkTimer.colorR == nil then
    afkTimer.colorR, afkTimer.colorG, afkTimer.colorB = afkText.colorR, afkText.colorG, afkText.colorB
  end

  local pvp = status.pvp
  pvp.configuredEnabled = pvp.enabled
  pvp.countdownEnabled = SupportsPVPCountdown(key) and StatusBool(conf, nil, "pvpIndicatorCountdownEnabled", true)
  if SupportsPVPFactionBadge(key) then
    pvp.followsTarget = true
    pvp.showOpenWorldFaction = conf and conf.pvpIndicatorShowOpenWorldFaction == true
  elseif PVP_CONTEXT_GATED then
    pvp.contextGated = pvp.enabled == true or nil
  elseif pvp.enabled and not UF.PVPIndicatorContextActive() then
    pvp.enabled = false
    pvp.contextDisabled = true
  end

  status.enabled = true
  if statusText.enabled then return end
  for i = 1, #UNIT_STATUS_ENTRY_DEFS do
    local entry = status[UNIT_STATUS_ENTRY_DEFS[i][1]]
    if entry and entry.enabled == true then return end
  end
  status.enabled = false
end

--- The status compiler and the one layer clamp the text and power compilers
--- share with it.
Config.Status = {
  ClampLayer = ClampStatusLayer,
  CompileUnit = CompileUnitStatus,
  SupportsPVPFactionBadge = SupportsPVPFactionBadge,
  SupportsPVPCountdown = SupportsPVPCountdown,
}
