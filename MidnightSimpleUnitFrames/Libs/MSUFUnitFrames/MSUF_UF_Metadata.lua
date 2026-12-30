-- Instance-local runtime metadata for the embedded MSUFUnitFrames framework.
local addonName, MSUF = ...
local MAX_ARENA_FRAMES = MSUF.Require("MSUF", "Libs/MSUFUnitFrames/MSUF_UF_Metadata.lua").Client.MaxArenaOpponents

MSUF.UF = MSUF.UF or {}

local UF = MSUF.UF
local Metadata = UF.Metadata or {}
UF.Metadata = Metadata

-- UnitFrames metadata catalogue.
-- Centralizes the element apply masks and refresh groups so factory/apply code
-- can share stable names without hard-coded duplicates.
-- The unit catalogue and the apply-time spec normalizers live at the end of this
-- file (ahead of MSUF_UF_Core in the embed order) so the core carries only the
-- compiled event routes and the frame runtime.
local type = type
local tonumber = tonumber
local string_gmatch = string.gmatch
local PublicGlobals = MSUF.PublicGlobals

local function BuildNameList(names)
  if type(names) == "table" then return names end
  local list = {}
  for name in string_gmatch(names or "", "%S+") do
    list[#list + 1] = name
  end
  return list
end

local function BuildNameSet(names)
  names = BuildNameList(names)
  local set = {}
  for i = 1, #names do
    set[names[i]] = true
  end
  return set
end

Metadata.BuildNameSet = BuildNameSet
Metadata.BuildNameList = BuildNameList

-- Route registration must be available even if visual setup is incomplete.
Metadata.GroupThreatEvents = { "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_FLAGS" }
Metadata.GroupThreatEvent = BuildNameSet(Metadata.GroupThreatEvents)

Metadata.runtimeUpdateOwners = BuildNameSet(
  "Health Power Text NameText HealthText PowerText InlineToT Portrait Alpha " ..
  "StatusIndicators RaidMarkerIndicator LeaderIndicator LevelIndicator " ..
  "RaidGroupIndicator EliteIndicator StatusTextIndicator CombatIndicator " ..
  "RestingIndicator IncomingResIndicator PVPIndicator StanceIndicator " ..
  "TempMaxHealth Prediction Borders " ..
  "LoadConditions GroupStatusRuntime RangeFade GroupRangeFade GroupVisuals " ..
  "GroupCornerIndicators")

-- StatusIndicators owns region creation/layout, while the per-indicator elements
-- own initial state, event routing, and their cached status spec.  They therefore
-- form one apply transaction: applying only the structure leaves the icons inert
-- until a later status-specific settings refresh.
local STATUS_APPLY_ELEMENTS =
  "StatusIndicators RaidMarkerIndicator LeaderIndicator LevelIndicator BossNumberIndicator " ..
  "RaidGroupIndicator EliteIndicator StatusTextIndicator CombatIndicator " ..
  "RestingIndicator IncomingResIndicator PVPIndicator StanceIndicator"

Metadata.defaultApplyMask = BuildNameSet(
  "Health Power Text NameText HealthText PowerText InlineToT Portrait " .. STATUS_APPLY_ELEMENTS .. " TempMaxHealth Prediction " ..
  "Borders LoadConditions Alpha RangeFade Auras Castbars ClassPower")

-- ApplyService owns cross-module followers explicitly. Its frame apply uses this
-- mask so Auras/Castbars/ClassPower are not queued a second time by bridge
-- elements. Direct Factory/Profile applies keep defaultApplyMask above.
Metadata.coordinatedApplyMask = BuildNameSet(
  "Health Power Text NameText HealthText PowerText InlineToT Portrait " .. STATUS_APPLY_ELEMENTS .. " TempMaxHealth Prediction " ..
  "Borders LoadConditions Alpha RangeFade")

Metadata.refreshElementGroups = {
  healthTextBorder = BuildNameList("Health Text NameText HealthText InlineToT Borders"),
  visuals = BuildNameList(
    "Health Power Text NameText HealthText PowerText InlineToT Portrait " ..
    "StatusIndicators RaidMarkerIndicator LeaderIndicator TempMaxHealth Prediction LevelIndicator " ..
    "RaidGroupIndicator EliteIndicator StatusTextIndicator CombatIndicator RestingIndicator " ..
    "IncomingResIndicator PVPIndicator StanceIndicator Alpha Borders RangeFade Auras"),
  powerText = BuildNameList("Power Text PowerText"),
  colors = BuildNameList(
    "Health Power Text NameText HealthText PowerText InlineToT Portrait " ..
    "StatusIndicators LevelIndicator EliteIndicator StatusTextIndicator CombatIndicator " ..
    "RestingIndicator IncomingResIndicator PVPIndicator StanceIndicator " ..
    "TempMaxHealth Prediction Borders ThreatIndicator"),
  text = BuildNameList("Text NameText HealthText PowerText InlineToT"),
  borders = BuildNameList("Borders Power"),
  reverseFill = BuildNameList("Health Power TempMaxHealth Prediction"),
  alpha = BuildNameList("Alpha RangeFade"),
}

-- Unit catalogue. Cold lookups shared by the factory, apply and runtime
-- drivers. The frame engine core reads these through UF at call time only,
-- so they live here, ahead of it in the embed load order.
local tostring = tostring
-- Host flags (test modes, texture previews) are published through ExportPublic.

UF.unitOrder = UF.unitOrder or {
  "player", "target", "focus", "targettarget", "focustarget", "pet", "pettarget",
  "boss1", "boss2", "boss3", "boss4", "boss5",
  "arena1", "arena2", "arena3",
}
-- Arena slots 4..N follow the client arena fact (5 on TBC/Mists, 3 on
-- Mainline and in sliced harnesses). Idempotent: present tokens are skipped.
for arenaIndex = 4, tonumber(MAX_ARENA_FRAMES) or 3 do
  local token = "arena" .. arenaIndex
  local present = false
  for i = 1, #UF.unitOrder do
    if UF.unitOrder[i] == token then present = true break end
  end
  if not present then UF.unitOrder[#UF.unitOrder + 1] = token end
end

-- Prune unsupported client tokens before factories, events and edit-mode owners
-- consume the managed-unit list. Imported profiles cannot re-enable these units.
local client = MSUF.Client
if client and client.SupportsUnit then
  for i = #UF.unitOrder, 1, -1 do
    if not client.SupportsUnit(UF.unitOrder[i]) then
      table.remove(UF.unitOrder, i)
    end
  end
end
UF.unitLookup = {}
for i = 1, #UF.unitOrder do
  UF.unitLookup[UF.unitOrder[i]] = true
end

UF.configKeyUnits = UF.configKeyUnits or {
  player = { "player" },
  target = { "target" },
  focus = { "focus" },
  targettarget = { "targettarget" },
  tot = { "targettarget" },
  targetoftarget = { "targettarget" },
  focustarget = { "focustarget" },
  pet = { "pet" },
  pettarget = { "pettarget" },
  boss = { "boss1", "boss2", "boss3", "boss4", "boss5" },
  arena = { "arena1", "arena2", "arena3" },
}
UF.singleUnitLists = UF.singleUnitLists or {}

local BOSS_UNITS = {
  boss1 = true, boss2 = true, boss3 = true, boss4 = true, boss5 = true,
}

local ARENA_UNITS = {
  arena1 = true, arena2 = true, arena3 = true,
}
-- Arena slots 4..N join the arena config key and ConfigKeyForUnit (idempotent).
for arenaIndex = 4, tonumber(MAX_ARENA_FRAMES) or 3 do
  local token = "arena" .. arenaIndex
  local arenaKeyUnits = UF.configKeyUnits.arena
  local present = false
  for i = 1, #arenaKeyUnits do
    if arenaKeyUnits[i] == token then present = true break end
  end
  if not present then arenaKeyUnits[#arenaKeyUnits + 1] = token end
  ARENA_UNITS[token] = true
end

UF.dependentUnitParents = UF.dependentUnitParents or {
  targettarget = "target",
  focustarget = "focus",
  pettarget = "pet",
}

function UF.ParentUnitForDependentUnit(unit)
  return UF.dependentUnitParents and UF.dependentUnitParents[unit]
end

function UF.IsDependentUnit(unit)
  return UF.ParentUnitForDependentUnit(unit) ~= nil
end

function UF.ConfigKeyForUnit(unit)
  if BOSS_UNITS[unit] then return "boss" end
  if ARENA_UNITS[unit] then return "arena" end
  if unit == "targetoftarget" or unit == "tot" then return "targettarget" end
  return unit
end

function UF.IsManagedUnit(unit)
  return UF.unitLookup[unit] == true
end

function UF.UnitsForConfigKey(key)
  local units = UF.configKeyUnits[key]
  if units then return units end
  if UF.unitLookup[key] then
    units = UF.singleUnitLists[key]
    if not units then
      units = { key }
      UF.singleUnitLists[key] = units
    end
    return units
  end
  return nil
end

function UF.FrameName(unit)
  local prefix = UF.frameNamePrefix or "MSUF"
  return tostring(prefix) .. "_" .. tostring(unit or "unknown")
end

-- Spec normalizers and scoped-config resolvers. Apply-time helpers only:
-- Config/Group_Config resolve highlight, gradient, prediction and test-mode
-- settings through them once per apply, and element files capture the
-- exported UF.* functions at their own load time. Nothing here runs per event.
local function Clamp01(value, fallback)
  if type(value) ~= "number" then value = tonumber(value) end
  if value == nil then value = fallback end
  if value < 0 then return 0 end
  if value > 1 then return 1 end
  return value
end
UF.Clamp01 = Clamp01

local function NumberWithFallback(value, fallback)
  if value == nil then return fallback or nil end
  if type(value) == "number" then return value end
  return tonumber(value) or fallback or nil
end
UF.NumberWithFallback = NumberWithFallback

local function BoolWithFallback(value, fallback)
  if value == nil then return fallback end
  return value == true
end
UF.BoolWithFallback = BoolWithFallback

local function NormalizeDispelDetectTrigger(value)
  value = tostring(value or ""):upper()
  if value == "BY_RAID" or value == "RAID" or value == "GROUP" or value == "BY_GROUP" then
    return "BY_RAID"
  end
  if value == "DISPEL_TYPE" or value == "TYPE" or value == "ANY_DISPEL_TYPE" then
    return "DISPEL_TYPE"
  elseif value == "ANY_DEBUFF" or value == "DEBUFF" or value == "ANY" or value == "ALL_DEBUFFS" then
    return "DISPEL_TYPE"
  elseif value == "PLAYER_CAST" or value == "CAST_BY_ME" or value == "MY_DEBUFF" then
    return "PLAYER_CAST"
  end
  return "BY_ME"
end
UF.NormalizeDispelDetectTrigger = NormalizeDispelDetectTrigger

local function NormalizeDispelOverlayTrigger(value)
  value = tostring(value or ""):upper()
  if value == "BORDER" or value == "INHERIT" or value == "SAME" then return "BORDER" end
  return NormalizeDispelDetectTrigger(value)
end
UF.NormalizeDispelOverlayTrigger = NormalizeDispelOverlayTrigger

local function NormalizeDispelOverlayStyle(value)
  if value == "TOP" or value == "BOTTOM" or value == "LEFT" or value == "RIGHT" then return value end
  return "FULL"
end
UF.NormalizeDispelOverlayStyle = NormalizeDispelOverlayStyle

local function NormalizeRangeFadeLayerMode(value)
  if value == "health" or value == "hp" or value == "hpbar" or value == "HP" or value == 2 then
    return "health"
  end
  return "frame"
end
UF.NormalizeRangeFadeLayerMode = NormalizeRangeFadeLayerMode

local function NormalizeAbsorbTestScope(scope)
  scope = tostring(scope or "shared"):lower():gsub("%s+", ""):gsub("%-", "_")
  if scope == "" or scope == "all" or scope == "global" then return "shared" end
  if scope == "gf_party" or scope == "group_party" or scope == "gfparty" then return "party" end
  if scope == "gf_raid" or scope == "gf_mythicraid" or scope == "group_raid"
    or scope == "gfraid" or scope == "mythic" or scope == "mythicraid" then return "raid" end
  if scope == "focus_target" then return "focustarget" end
  if scope == "targetoftarget" or scope == "tot" then return "targettarget" end
  return scope
end
UF.NormalizeAbsorbTestScope = NormalizeAbsorbTestScope

local PREDICTION_TEST_CATEGORIES = {
  heal = true,
  absorb = true,
  healAbsorb = true,
  tempMaxHealth = true,
}

local function NormalizePredictionTestCategory(category)
  if category == "heal" or category == "prediction" or category == "healPrediction" then return "heal" end
  if category == "healAbsorb" or category == "negative" or category == "negativeAbsorb" then return "healAbsorb" end
  if category == "absorb" or category == "positive" or category == "positiveAbsorb" then return "absorb" end
  if category == "tempMaxHealth" or category == "maxHealthLoss" or category == "reducedMaxHealth" then return "tempMaxHealth" end
  return nil
end
UF.NormalizePredictionTestCategory = NormalizePredictionTestCategory

local function PredictionTestBucketEnabled(bucket, category)
  if type(bucket) ~= "table" then return false end
  category = NormalizePredictionTestCategory(category)
  if category then return bucket[category] == true end
  return bucket.heal == true or bucket.absorb == true or bucket.healAbsorb == true
end

local function AbsorbTextureTestEnabledForScope(scope, category)
  local modes = PublicGlobals.MSUF_PredictionTestModes
  if type(modes) == "table" then
    local normalized = NormalizeAbsorbTestScope(scope)
    if PredictionTestBucketEnabled(modes.shared, category) then return true end
    if normalized ~= "shared" and PredictionTestBucketEnabled(modes[normalized], category) then return true end
    return normalized == "shared" and PredictionTestBucketEnabled(modes.shared, category) or false
  end
  if PublicGlobals.MSUF_AbsorbTextureTestMode ~= true then return false end
  local wanted = NormalizeAbsorbTestScope(PublicGlobals.MSUF_AbsorbTextureTestScope)
  return wanted == "shared" or wanted == NormalizeAbsorbTestScope(scope)
end
UF.AbsorbTextureTestEnabledForScope = AbsorbTextureTestEnabledForScope
UF.PREDICTION_TEST_CATEGORIES = PREDICTION_TEST_CATEGORIES

-- Older profiles selected one style for the whole frame. An explicit choice in
-- the unit editor owns just one field, including an explicit return to defaults.
local function BarKeyOwned(conf, key)
  if not conf then return false end
  local keys = conf.barStyle
  if type(keys) == "table" and keys[key] ~= nil then return keys[key] == true end
  return conf.hlOverride == true
end
UF.BarKeyOwned = BarKeyOwned

local function ConfigScopedValue(conf, general, key, fallback)
  if conf then
    local v = conf[key]
    if v ~= nil then
      local keys = conf.barStyle
      if type(keys) == "table" then
        local own = keys[key]
        if own == true or (own == nil and conf.hlOverride == true) then return v end
      elseif conf.hlOverride == true then
        return v
      end
    end
  end
  if general then
    local gv = general[key]
    if gv ~= nil then return gv end
  end
  return fallback
end
UF.ConfigScopedValue = ConfigScopedValue

local function FontKeyOwned(conf, key)
  if not conf then return false end
  local keys = conf.fontStyle
  if type(keys) == "table" and keys[key] ~= nil then return keys[key] == true end
  return conf.fontOverride == true
end
UF.FontKeyOwned = FontKeyOwned

local function FontScopedValue(conf, general, key, fallback)
  if conf then
    local v = conf[key]
    if v ~= nil then
      local keys = conf.fontStyle
      if type(keys) == "table" then
        local own = keys[key]
        if own == true or (own == nil and conf.fontOverride == true) then return v end
      elseif conf.fontOverride == true then
        return v
      end
    end
  end
  if general then
    local gv = general[key]
    if gv ~= nil then return gv end
  end
  return fallback
end
UF.FontScopedValue = FontScopedValue

local BORDER_PRIORITY_DEFAULTS = { "dispel", "aggro", "purge", "bossTarget" }
local BORDER_PRIORITY_ALLOWED = { dispel = true, aggro = true, purge = true, bossTarget = true }
local BORDER_PRIORITY_ALIAS = {
  Dispel = "dispel", DISPEL = "dispel", Magic = "dispel", MAGIC = "dispel",
  Curse = "dispel", CURSE = "dispel", Disease = "dispel", DISEASE = "dispel",
  Poison = "dispel", POISON = "dispel", Bleed = "dispel", BLEED = "dispel",
  Aggro = "aggro", AGGRO = "aggro", Purge = "purge", PURGE = "purge",
  BossTarget = "bossTarget", Boss_Target = "bossTarget",
  ["Boss Target"] = "bossTarget", ["boss target"] = "bossTarget",
  boss_target = "bossTarget", bosstarget = "bossTarget", BOSS_TARGET = "bossTarget",
}

local function ScopedAliasValue(conf, general, key, legacyKey, fallback)
  if BarKeyOwned(conf, key) and conf[key] ~= nil then return conf[key] end
  if legacyKey and BarKeyOwned(conf, legacyKey) and conf[legacyKey] ~= nil then return conf[legacyKey] end
  if general then
    if general[key] ~= nil then return general[key] end
    if legacyKey and general[legacyKey] ~= nil then return general[legacyKey] end
  end
  return fallback
end

local function CompileBorderPriority(conf, general)
  local enabled = ScopedAliasValue(conf, general, "hlPrioEnabled", "highlightPrioEnabled", false)
  enabled = enabled == true or enabled == 1 or enabled == "1"
  local raw = ScopedAliasValue(conf, general, "hlPrioOrder", "highlightPrioOrder", nil)
  local order, used = {}, {}
  if type(raw) == "table" then
    for i = 1, #raw do
      local key = raw[i]
      if type(key) == "string" then key = BORDER_PRIORITY_ALIAS[key] or key end
      if BORDER_PRIORITY_ALLOWED[key] and not used[key] then
        used[key] = true
        order[#order + 1] = key
      end
    end
  end
  for i = 1, #BORDER_PRIORITY_DEFAULTS do
    local key = BORDER_PRIORITY_DEFAULTS[i]
    if not used[key] then
      used[key] = true
      order[#order + 1] = key
    end
  end
  return enabled, order
end
UF.CompileBorderPriority = CompileBorderPriority

local function GradientKeyActive(conf, key, legacyOnly)
  if not conf then return false end
  local keys = conf.barStyle
  if type(keys) == "table" and keys[key] ~= nil then return not legacyOnly and keys[key] == true end
  if conf.hlOverride ~= true or conf.gradientOverride ~= true then return false end
  if conf.gradientOverrideVersion ~= 2 then return conf[key] ~= nil end
  return type(conf.gradientOverrideKeys) == "table" and conf.gradientOverrideKeys[key] == true
end

UF.GradientKeyActive = GradientKeyActive

local function GradientScopedValue(conf, general, key, fallback, legacyKey, legacyOnly)
  if conf and GradientKeyActive(conf, key, legacyOnly) and conf[key] ~= nil then return conf[key] end
  local keys = conf and conf.barStyle
  if legacyKey and not (type(keys) == "table" and keys[key] == false)
    and GradientKeyActive(conf, legacyKey, true) and conf[legacyKey] ~= nil then return conf[legacyKey] end
  if general and general[key] ~= nil then return general[key] end
  if legacyKey and general and general[legacyKey] ~= nil then return general[legacyKey] end
  return fallback
end

UF.GradientScopedValue = GradientScopedValue

-- Legacy profiles could borrow Health directions for Power. A per-setting Power
-- reset follows the shared directions, including old shared profiles with just the Health direction.
local function PowerDirectionSource(conf, general)
  local scopedPower = GradientKeyActive(conf, "powerGradientDirLeft") or GradientKeyActive(conf, "powerGradientDirRight")
    or GradientKeyActive(conf, "powerGradientDirUp") or GradientKeyActive(conf, "powerGradientDirDown")
  if scopedPower then return false, conf, false end
  local generalPower = general and (general.powerGradientDirLeft ~= nil or general.powerGradientDirRight ~= nil
    or general.powerGradientDirUp ~= nil or general.powerGradientDirDown ~= nil)
  local keys = conf and conf.barStyle
  if type(keys) == "table" and keys.powerGradientDirection == false then
    -- A shared legacy profile may store just the Power direction enum.
    return not (generalPower or general and general.powerGradientDirection ~= nil), nil, false
  end
  local scopedLegacy = GradientKeyActive(conf, "gradientDirLeft", true) or GradientKeyActive(conf, "gradientDirRight", true)
    or GradientKeyActive(conf, "gradientDirUp", true) or GradientKeyActive(conf, "gradientDirDown", true)
  local legacy = scopedLegacy or not generalPower
  return legacy, conf, legacy and (scopedLegacy or GradientKeyActive(conf, "gradientDirection", true))
end
UF.PowerDirectionSource = PowerDirectionSource

local function ResolveBarGradient(conf, general, enabledKey)
  local power = enabledKey == "enablePowerGradient"
  local useLegacyDirections, dirConf = false, conf
  if power then useLegacyDirections, dirConf = PowerDirectionSource(conf, general) end
  local prefix = power and not useLegacyDirections and "powerGradientDir" or "gradientDir"
  local left = GradientScopedValue(dirConf, general, prefix .. "Left", false, nil, useLegacyDirections) == true
  local right = GradientScopedValue(dirConf, general, prefix .. "Right", false, nil, useLegacyDirections) == true
  local up = GradientScopedValue(dirConf, general, prefix .. "Up", false, nil, useLegacyDirections) == true
  local down = GradientScopedValue(dirConf, general, prefix .. "Down", false, nil, useLegacyDirections) == true
  if not (left or right or up or down) then
    local directionKey = power and not useLegacyDirections and "powerGradientDirection" or "gradientDirection"
    local legacy = GradientScopedValue(dirConf, general, directionKey, "RIGHT", nil, useLegacyDirections)
    left = legacy == "LEFT"
    up = legacy == "UP"
    down = legacy == "DOWN"
    right = not (left or up or down)
  end
  local strengthKey = power and "powerGradientStrength" or "gradientStrength"
  local colorPrefix = power and "powerBarGradientColor" or "healthBarGradientColor"
  return {
    enabled = GradientScopedValue(conf, general, enabledKey, false) == true,
    strength = Clamp01(GradientScopedValue(conf, general, strengthKey, 0.45,
      power and "gradientStrength" or nil), 0.45),
    r = Clamp01(GradientScopedValue(conf, general, colorPrefix .. "R", 0), 0),
    g = Clamp01(GradientScopedValue(conf, general, colorPrefix .. "G", 0), 0),
    b = Clamp01(GradientScopedValue(conf, general, colorPrefix .. "B", 0), 0),
    left = left, right = right, up = up, down = down,
  }
end
UF.ResolveBarGradient = ResolveBarGradient

function UF.ResolveBarGloss(conf, general, kind, out)
  local prefix = kind == "power" and "powerGloss" or "healthGloss"
  local enabled = ConfigScopedValue(conf, general, prefix .. "Enabled", false) == true
  local strength = Clamp01(ConfigScopedValue(conf, general, prefix .. "Strength", 0.5), 0.5)
  if not out then return { enabled = enabled, strength = strength } end
  out.enabled, out.strength = enabled, strength
  return out
end

function UF.CompileBarMaterials(dst, conf, general, kind, gloss)
  dst.barGradient = ResolveBarGradient(conf, general, kind == "power" and "enablePowerGradient" or "enableGradient")
  dst.barGloss = UF.ResolveBarGloss(conf, general, kind, gloss)
  return dst
end

function UF.FillPredictionColors(dst, general, conf, scopedValue, numberFn)
  scopedValue = scopedValue or ConfigScopedValue
  numberFn = numberFn or NumberWithFallback
  dst.healR = numberFn(general and general.healPredictionColorR, 0)
  dst.healG = numberFn(general and general.healPredictionColorG, 1)
  dst.healB = numberFn(general and general.healPredictionColorB, 0)
  dst.healA = Clamp01(scopedValue(conf, general, "healPredictionBarOpacity", general and general.healPredictionColorA), 0.45)
  dst.absorbR = numberFn(general and general.absorbBarColorR, 1)
  dst.absorbG = numberFn(general and general.absorbBarColorG, 1)
  dst.absorbB = numberFn(general and general.absorbBarColorB, 1)
  dst.absorbA = Clamp01(scopedValue(conf, general, "absorbBarOpacity", general and general.absorbBarColorA), 0.75)
  dst.healAbsorbR = numberFn(general and general.healAbsorbBarColorR, 0.7)
  dst.healAbsorbG = numberFn(general and general.healAbsorbBarColorG, 0)
  dst.healAbsorbB = numberFn(general and general.healAbsorbBarColorB, 0)
  dst.healAbsorbA = Clamp01(scopedValue(conf, general, "healAbsorbBarOpacity", general and general.healAbsorbBarColorA), 1)
  -- Drop purely transparent prediction sub-bars at compile time so they
  -- register no events and run no calculator/StatusBar work in combat, while
  -- preserving bars whose geometry or data feeds another visible overlay.
  if dst.heal ~= nil or dst.absorb ~= nil or dst.healAbsorb ~= nil then
    if dst.healAbsorb == true and dst.healAbsorbTest ~= true and dst.healAbsorbA <= 0 then
      dst.healAbsorb = false
    end
    if dst.absorb == true and dst.absorbTest ~= true and dst.absorbA <= 0
      and dst.overAbsorbOverlay ~= true and dst.fullHealthAbsorbStripe ~= true then
      dst.absorb = false
    end
    local anchors = UF.Shared and UF.Shared.ABSORB_ANCHOR
    local followHP = anchors and anchors.FOLLOW_HP or 3
    local followOverflow = anchors and anchors.FOLLOW_HP_OVERFLOW or 4
    local absorbFollowsHeal = dst.absorb == true
      and (dst.absorbAnchorMode == followHP or dst.absorbAnchorMode == followOverflow)
    if dst.heal == true and dst.healTest ~= true and dst.healA <= 0 and not absorbFollowsHeal then
      dst.heal = false
    end
    dst.enabled = dst.heal == true or dst.absorb == true or dst.healAbsorb == true
  end
end
