--- UnitFrames/Engine/Group/MSUF_UF_Group_Config.lua
--- Compiles group-frame SavedVariables into unit-frame specs.
---
--- The compiled spec is the contract consumed by UF.ApplySpec. Keep expensive
--- DB/default/media decisions here so Adapter/Runtime/Visual elements can run
--- from cached spec data during roster and unit events.

local addonName, MSUF = ...

local UF = MSUF.UF
local Shared = UF.Shared
local GF = MSUF.GF or {}
MSUF.GF = GF

local tonumber = tonumber
local tostring = tostring
local type = type
local pairs = pairs
local floor = math.floor
local GetNumGroupMembers = GetNumGroupMembers
local wipe = wipe or table.wipe
local Clamp01 = UF.Clamp01
local Num = UF.NumberWithFallback
local NormalizeDispelDetectTrigger = UF.NormalizeDispelDetectTrigger
local NormalizeDispelOverlayTrigger = UF.NormalizeDispelOverlayTrigger
local NormalizeDispelOverlayStyle = UF.NormalizeDispelOverlayStyle
local DISPEL_OVERLAY_121_PTR_DISABLED = false
local NormalizeRangeFadeLayerMode = UF.NormalizeRangeFadeLayerMode

local AbsorbTextureTestEnabledForScope = UF.AbsorbTextureTestEnabledForScope
local ScopedValue = UF.ConfigScopedValue
local BarKeyOwned = UF.BarKeyOwned
local FontKeyOwned = UF.FontKeyOwned
local CompileBorderPriority = UF.CompileBorderPriority
-- The UF metadata owner precedes both compilers in the real TOC.
local CompileBarMaterials = UF.CompileBarMaterials
local FillPredictionColors = UF.FillPredictionColors

local WHITE = "Interface\\Buttons\\WHITE8x8"
local EMPTY_EVENTS = {}
local PREDICTION_ANCHOR = GF.PREDICTION_ANCHOR_MODES
local ABSORB_DISPLAY = GF.ABSORB_DISPLAY_MODES

local function PVPIndicatorContextActive()
  return UF and UF.PVPIndicatorContextActive() == true
end
-- Flag-based clients keep PvP textures ready for an in-combat flag change.
local IS_FOREVER = MSUF.Client.IsForever == true
local PVP_CONTEXT_GATED = (MSUF.Client.Family == "Classic" or MSUF.Client.IsForever == true)

local function Layer(value, fallback)
  value = floor((tonumber(value) or fallback or 5) + 0.5)
  if value < 0 then return 0 end
  if value > 30 then return 30 end
  return value
end

local NormalizeFrameOutlineStrata = Shared.NormalizeFrameOutlineStrata

local function DynamicAuraScale(root, sampleCount)
  if type(root) ~= "table" or root.dynamicScale ~= true then return 1 end
  local n = sampleCount or GetNumGroupMembers and GetNumGroupMembers() or 0
  if n <= 15 then return 1 end
  if n <= 25 then return 0.85 end
  return 0.70
end

local function ScaleAuraValue(value, scale, minValue)
  value = tonumber(value) or 0
  if scale ~= 1 then
    value = value * scale
  end
  if value >= 0 then
    value = floor(value + 0.5)
  else
    value = -floor((-value) + 0.5)
  end
  if minValue ~= nil and value < minValue then value = minValue end
  return value
end

local function AuraIconScale(value)
  value = tonumber(value) or 100
  if value < 20 then value = 20 elseif value > 300 then value = 300 end
  return value / 100
end

local function ResolveTexture(resolver, kind, conf, general)
  local texture = resolver(kind, conf, general)
  if type(texture) == "string" and texture ~= "" then
    return texture
  end
  return WHITE
end

local ResolveStatusbarTextureKey = Shared.ResolveStatusbarTextureKey

-- The active profile's shared sections; MSUF_DB is rebound on profile switches. The compilers below take `general` or
-- `bars` as their last argument for a profile that is not applied, and read the active one without it.
local function ProfileSection(key)
  local db = MSUF_DB
  return db and db[key]
end

local function ResolveHighlightRGB(general)
  local color = general and general.highlightColor
  if type(color) == "table" then
    return Num(color[1], 1), Num(color[2], 1), Num(color[3], 1)
  end
  local key = type(color) == "string" and color:lower() or "white"
  local colors = MSUF.Optional("MSUF_FONT_COLORS")
  local c = type(colors) == "table" and (colors[key] or colors.white)
  if type(c) == "table" then
    return Num(c[1], 1), Num(c[2], 1), Num(c[3], 1)
  end
  return 1, 1, 1
end

--- Hard dependencies on exports of files that load before this one: the UF
--- settings cache (UnitFrames/Engine/MSUF_UF_Config.lua) and the statusbar
--- texture resolver (Castbars/MSUF_Castbars_Core.lua). Resolved once, on first
--- use, so a fixture that never compiles those parts need not stub them.
local CONFIG_FILE = "UnitFrames/Engine/Group/MSUF_UF_Group_Config.lua"
local GetSettingsCache, ResolveTextureKeyExport, AuraFilterExport

--- The group aura filter helpers: MSUF_GF_AuraFilter, owned by
--- Auras3/MenuModel/MSUF_Auras3_Menu_GroupFilters.lua, which loads before the
--- group files on every client. GF carries no copy of it.
local function AuraFilter()
  AuraFilterExport = AuraFilterExport or MSUF.Require("MSUF_GF_AuraFilter", CONFIG_FILE)
  return AuraFilterExport
end

local function SettingsCache()
  GetSettingsCache = GetSettingsCache or MSUF.Require("MSUF_UFCore_GetSettingsCache", CONFIG_FILE)
  local cache = GetSettingsCache()
  if type(cache) == "table" then
    return cache
  end
  return nil
end

-- Kernel/MSUF_Util.lua and Auras3/MSUF_Auras3_Core.lua load before the group files.
local GeneralDB = MSUF.Require("MSUF_GetGeneralDB", CONFIG_FILE)
local NormalizeLegacyDispelBorderMode = MSUF.Require("MSUF_NormalizeLegacyDispelBorderMode", CONFIG_FILE)

local HEALTH_MODE_ALIASES = {
  GRADIENT = "gradient", gradient = "gradient",
  HEALTHCLASSIC = "healthclassic", healthclassic = "healthclassic",
  CLASSRED = "classred", classred = "classred",
  CUSTOM = "custom", custom = "custom",
  DARK = "dark", dark = "dark",
  UNIFIED = "unified", unified = "unified",
  CLASS = "class", class = "class",
}

local function NormalizeHealthMode(value)
  return value ~= "GLOBAL" and HEALTH_MODE_ALIASES[value] or nil
end

local function GlobalHealthMode(cache, general)
  local mode = NormalizeHealthMode(cache and cache.barMode) or NormalizeHealthMode(general and general.barMode)
  if mode == "gradient" then
    local enabled = cache and cache.healthGradientEnabled
    if enabled == nil then enabled = general and general.enableHealthGradient ~= false end
    if enabled == false then mode = "class" end
  end
  return mode
end

local function BackgroundColorMode(conf, cache, general)
  local mode = conf.barBgColorMode or cache and cache.barBgColorMode or general and general.barBgColorMode
  if mode == "custom" or mode == "match_health" or mode == "class" or mode == "health_gradient" then
    return mode
  end
  if (cache and cache.barBgClassColor == true) or (general and general.barBgClassColor == true) then
    return "class"
  end
  if (cache and cache.barBgMatchHPColor == true) or (general and general.barBgMatchHPColor == true) then
    return "match_health"
  end
  return "custom"
end

local INHERITED_BAR = {}
local function ApplyFixedBarColor(out, conf, cache, general, mode)
  if mode == "dark" then
    local gray = Num(general and (general.darkBarGray or general.darkBgBrightness), 0.07)
    out.r = Num(conf.gfDarkR, cache and cache.darkBarR or general and general.darkBarR or gray)
    out.g = Num(conf.gfDarkG, cache and cache.darkBarG or general and general.darkBarG or gray)
    out.b = Num(conf.gfDarkB, cache and cache.darkBarB or general and general.darkBarB or gray)
  elseif mode == "unified" then
    out.r = Num(conf.gfUnifiedR, cache and cache.unifiedBarR or general and general.unifiedBarR or 0.10)
    out.g = Num(conf.gfUnifiedG, cache and cache.unifiedBarG or general and general.unifiedBarG or 0.60)
    out.b = Num(conf.gfUnifiedB, cache and cache.unifiedBarB or general and general.unifiedBarB or 0.90)
  end
end

--- Resolve the effective health-color model once per compile. Runtime visual
--- code receives concrete mode/color fields instead of profile fallback logic.
local function ResolveHealthVisual(conf, out, draft)
  conf = conf or {}
  local cache = not draft and SettingsCache() or nil
  local general = draft or GeneralDB()
  local mode = NormalizeHealthMode(conf.gfBarMode)
  local fixed = conf
  if not mode then
    mode = GlobalHealthMode(cache, general)
    -- Keep local swatches for switching back, but inherit the color along with the shared mode.
    if mode then fixed = INHERITED_BAR else mode = NormalizeHealthMode(conf.healthColorMode) or "class" end
  end
  local gradient = cache or general or conf
  local fillMode = conf.barBgFillMode or cache and cache.barBgFillMode or general and general.barBgFillMode
  local backgroundFillMode = fillMode == "missing" and "missing" or "full"
  local backgroundColorMode = BackgroundColorMode(conf, cache, general)

  out = out or {}
  out.gradientPreset = (mode == "healthclassic" or mode == "classred") and mode or nil
  out.mode = out.gradientPreset and "gradient" or mode == "custom" and "unified" or mode
  out.r = Num(conf.healthCustomR, 0.2)
  out.g = Num(conf.healthCustomG, 0.8)
  out.b = Num(conf.healthCustomB, 0.2)
  out.lossR = Clamp01(general and general.healthLossColorR, 1)
  out.lossG = Clamp01(general and general.healthLossColorG, 0.55)
  out.lossB = Clamp01(general and general.healthLossColorB, 0.08)
  out.backgroundFillMode = backgroundFillMode
  out.backgroundColorMode = backgroundColorMode
  out.backgroundMatchHealth = backgroundColorMode == "match_health"
  out.backgroundClassColor = backgroundColorMode == "class"
  out.npcClassColorBar = (cache and cache.npcClassColorBar == true) or (general and general.npcClassColorBar == true) or false
  out.gradientLowR = Num(conf.healthGradientLowR or gradient.healthGradientLowR, 1)
  out.gradientLowG = Num(conf.healthGradientLowG or gradient.healthGradientLowG, 0)
  out.gradientLowB = Num(conf.healthGradientLowB or gradient.healthGradientLowB, 0)
  out.gradientMidR = Num(conf.healthGradientMidR or gradient.healthGradientMidR, 1)
  out.gradientMidG = Num(conf.healthGradientMidG or gradient.healthGradientMidG, 1)
  out.gradientMidB = Num(conf.healthGradientMidB or gradient.healthGradientMidB, 0)
  out.gradientHighR = Num(conf.healthGradientHighR or gradient.healthGradientHighR, 0)
  out.gradientHighG = Num(conf.healthGradientHighG or gradient.healthGradientHighG, 1)
  out.gradientHighB = Num(conf.healthGradientHighB or gradient.healthGradientHighB, 0)
  if mode == "dark" or mode == "unified" then
    ApplyFixedBarColor(out, fixed, cache, general, mode)
  elseif out.mode == "gradient" or mode == "class" then
    out.r = Num(cache and cache.unifiedBarR or general and general.unifiedBarR, out.r)
    out.g = Num(cache and cache.unifiedBarG or general and general.unifiedBarG, out.g)
    out.b = Num(cache and cache.unifiedBarB or general and general.unifiedBarB, out.b)
  end
  return out
end

local POWER_MODE_ALIASES = {
  type = "type", power = "type", class = "class",
  static = "static", custom = "static", dark = "dark", unified = "unified",
}

local function NormalizePowerMode(value)
  return type(value) == "string" and POWER_MODE_ALIASES[value:lower()] or nil
end

--- Resolve the effective power-colour model once per compile, mirroring
--- CompileUnitPower. `static`/`dark`/`unified` publish concrete r/g/b so the
--- element's SetColor takes its constant-colour branch and never samples the
--- unit's power type; `type`/`class` deliberately leave them nil so the dynamic
--- per-token lookup stays in charge. The mode itself is global/legacy-profile
--- driven - the group page mirrors the unit page, which configures bar art and
--- colour once on Bars rather than per scope.
local function ResolvePowerVisual(conf, general)
  local ownMode = NormalizePowerMode(conf.powerColorMode)
  local mode = ownMode or UF.Config.ResolvePowerMode(general)
  if mode == "power" then mode = "type" end
  local out = {
    mode = mode,
    lossR = Clamp01(general and general.powerLossColorR, 0.70),
    lossG = Clamp01(general and general.powerLossColorG, 0.90),
    lossB = Clamp01(general and general.powerLossColorB, 1),
    -- No engine consumer reads this yet (the live behaviour comes from the
    -- global bar-background runtime); keep it truthful instead of hardcoded.
    backgroundMatchHealth = (general and general.powerBarBgMatchBarColor == true) or false,
  }
  if mode == "dark" and not ownMode then
    UF.Config.ResolveDarkColor(general, out)
  elseif mode == "dark" or mode == "unified" then
    ApplyFixedBarColor(out, ownMode and conf or INHERITED_BAR, ownMode and SettingsCache(), general, mode)
  elseif mode == "static" then
    out.r = Num(general and general.powerBarColorR, 0.10)
    out.g = Num(general and general.powerBarColorG, 0.35)
    out.b = Num(general and general.powerBarColorB, 0.95)
  end
  return out
end

--- Use the same profile as the visual mode, including private setup drafts.
local function CompilePowerColorOverrides(dst, general)
  dst = type(dst) == "table" and dst or {}
  wipe(dst)
  -- UnitFrames/Engine/MSUF_UF_Config.lua owns the copy rule for both frame types.
  local copyOverrides = UF.Config.CopyPowerColorOverrides
  copyOverrides(dst, general.powerColorOverrides)
  -- Ordinary Mana samples must never inherit the separate Alternative Mana setting.
  local mana = dst.MANA
  copyOverrides(dst, general.classPowerColorOverrides, true)
  return dst, mana
end

--- Rectangular power-bar border. Thickness is clamped to the same 0..10 band
--- the unit compiler uses; the colour follows the shared bar outline colour so
--- the power edge matches the frame outline without a second colour picker.
local function CompilePowerBorder(power, conf, general)
  local thickness = Num(conf.powerBarBorderThickness, 1)
  if thickness < 0 then thickness = 0 elseif thickness > 10 then thickness = 10 end
  power.borderEnabled = conf.powerBarBorderEnabled == true and thickness > 0
  power.borderThickness = thickness
  power.borderR = Num(ScopedValue(conf, general, "barOutlineColorR", conf.borderR or general and general.barBorderR), 0)
  power.borderG = Num(ScopedValue(conf, general, "barOutlineColorG", conf.borderG or general and general.barBorderG), 0)
  power.borderB = Num(ScopedValue(conf, general, "barOutlineColorB", conf.borderB or general and general.barBorderB), 0)
  power.borderA = Num(ScopedValue(conf, general, "barOutlineColorA", conf.borderA or general and general.barBorderA), 1)
end

local function NameColorFlag(conf, general, key)
  if FontKeyOwned(conf, key) and conf[key] ~= nil then return conf[key] == true end
  return general and general[key] == true
end

local function ResolveNameTextOptions(kind, conf, draft, profile)
  conf = conf or {}
  local text = {}
  local general = draft or GeneralDB()
  if FontKeyOwned(conf, "nameColorMode") then
    local mode = conf.nameColorMode or "DEFAULT"
    if mode == "CUSTOM" then
      text.nameColor = {
        r = Num(conf.nameColorR, 1),
        g = Num(conf.nameColorG, 1),
        b = Num(conf.nameColorB, 1),
        a = 1,
      }
    else
      text.nameClassColor = mode == "CLASS"
    end
  elseif general and general.nameColorMode == "CUSTOM" then
    -- Shared Fonts scope custom name color. Mirrored here so one shared choice
    -- does not colour unit frames while leaving group names on the font color.
    text.nameColor = {
      r = Num(general.nameColorR, 1),
      g = Num(general.nameColorG, 1),
      b = Num(general.nameColorB, 1),
      a = 1,
    }
  else
    text.nameClassColor = general and general.nameClassColor == true
  end
  if not text.nameColor then
    -- A scope can explicitly turn off either shared NPC colour rule.
    text.nameNpcColor = NameColorFlag(conf, general, "npcNameRed")
    text.nameNpcClassColor = NameColorFlag(conf, general, "nameNpcClassColor")
  end
  local healthTextColorMode = general and general.colorHealthTextByHealth
  if FontKeyOwned(conf, "colorHealthTextByHealth") and conf.colorHealthTextByHealth ~= nil then
    healthTextColorMode = conf.colorHealthTextByHealth
  end
  text.healthColorByHealth = healthTextColorMode == true or healthTextColorMode == "HEALTH"
  text.healthColorByClass = healthTextColorMode == "CLASS"

  local maxChars, noEllipsis, side
  if GF.ResolveNameTruncation then
    maxChars, noEllipsis, side = GF.ResolveNameTruncation(kind, conf, profile, draft)
  else
    maxChars, noEllipsis, side = Num(conf.nameMaxChars, 0), conf.nameNoEllipsis == true, conf.nameClipSide or "RIGHT"
  end
  maxChars = floor((tonumber(maxChars) or 0) + 0.5)
  if maxChars < 0 then maxChars = 0 end
  text.nameShorten = maxChars > 0
  text.nameShortenMax = maxChars
  text.nameShortenSide = side == "LEFT" and "LEFT" or "RIGHT"
  text.nameShortenDots = noEllipsis ~= true
  text.hideNameOnDeadOffline = conf.hideNameOnDeadOffline == true
  return text
end

local function TextSlots(conf)
  -- Raw configured slots only. The engine's ResolveHealthTextModes applies the
  -- reverse-order mirror exactly once at apply time; routing through
  -- GF.ResolveHealthTextSlots pre-swapped the modes here, so the engine's own
  -- swap undid the reversal while the hide-%/absorb flags stayed mirrored.
  if conf and conf.showHPText == false then
    return "NONE", "NONE", "NONE"
  end
  return (conf and conf.textLeft) or "NONE", (conf and conf.textCenter) or "NONE", (conf and conf.textRight) or "NONE"
end

local function IsPowerTextEnabled(kind, conf)
  if GF.IsPowerTextEnabled then
    return GF.IsPowerTextEnabled(kind, conf)
  end
  return conf.showPowerText == true or conf.showPower == true
end

local ResolvePowerTextColorByType = Shared.ResolvePowerTextColorByType
local ResolveTextSlotHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol

local GetRole = GF.GetUnitGroupRole

local function EffectivePowerHeight(kind, unit, role, conf, sampleCount)
  if conf.powerBarEnabled == false then
    return 0
  end
  if GF.GetEffectivePowerHeight then
    return GF.GetEffectivePowerHeight(kind, unit, role, conf, sampleCount)
  end
  return Num(conf.powerHeight, 4)
end

local AddEvent = Shared.AddEvent

local function CompileStatusRuntimeEvents(leader, assist, readyCheck, summon, phase, raidMarker, raidGroup, statusTextFlags,
    statusTextPlayerFlags, incomingRes, pvp, level, levelColored)
  local events, unitlessEvents
  if level then
    events = AddEvent(events, "UNIT_LEVEL")
  end
  -- A graded level color is relative to the player, so it also follows the
  -- player's own level-up. Both events are rare; neither fires in steady state.
  if levelColored then
    unitlessEvents = AddEvent(unitlessEvents, "PLAYER_LEVEL_UP")
    unitlessEvents = AddEvent(unitlessEvents, "PLAYER_LEVEL_CHANGED")
  end
  if phase then
    events = AddEvent(events, "UNIT_PHASE")
    events = AddEvent(events, "UNIT_OTHER_PARTY_CHANGED")
  end
  if statusTextFlags then
    events = AddEvent(events, "UNIT_FLAGS")
  end
  -- Health forwards UNIT_CONNECTION directly, and Core's shared group
  -- lifecycle plan owns PARTY_MEMBER_ENABLE/DISABLE. Keeping them here would
  -- run the same status transition twice on the fused health/lifecycle paths.
  if statusTextPlayerFlags then
    unitlessEvents = AddEvent(unitlessEvents, "PLAYER_FLAGS_CHANGED")
  end
  if incomingRes then
    events = AddEvent(events, "INCOMING_RESURRECT_CHANGED")
  end
  if pvp then
    events = AddEvent(events, "UNIT_FACTION")
  end
  if raidMarker then
    unitlessEvents = AddEvent(unitlessEvents, "RAID_TARGET_UPDATE")
  end
  if leader or assist then
    unitlessEvents = AddEvent(unitlessEvents, "PARTY_LEADER_CHANGED")
  end
  if leader or assist or raidGroup then
    unitlessEvents = AddEvent(unitlessEvents, "GROUP_ROSTER_UPDATE")
  end
  if readyCheck then
    unitlessEvents = AddEvent(unitlessEvents, "READY_CHECK")
    unitlessEvents = AddEvent(unitlessEvents, "READY_CHECK_CONFIRM")
    unitlessEvents = AddEvent(unitlessEvents, "READY_CHECK_FINISHED")
  end
  if summon then
    unitlessEvents = AddEvent(unitlessEvents, "INCOMING_SUMMON_CHANGED")
  end
  return events or EMPTY_EVENTS, unitlessEvents or EMPTY_EVENTS
end

local function StatusRegion(conf, enabled, resize, sizeKey, sizeFallback, anchorKey, anchorFallback, xKey, xFallback, yKey, yFallback, layerKey, layerFallback)
  return {
    enabled = enabled,
    size = math.max(1, floor(Num(conf[sizeKey], sizeFallback) * resize + .5)),
    anchor = conf[anchorKey] or anchorFallback,
    x = Num(conf[xKey], xFallback) * resize,
    y = Num(conf[yKey], yFallback) * resize,
    layer = Layer(conf[layerKey], layerFallback),
  }
end

local GROUP_STATUS_REGIONS = {
  role = { "roleIconSize", 12, "roleIconAnchor", "TOPLEFT", "roleIconX", 0, "roleIconY", 0, "roleIconLayer", 1 },
  raidMarker = { "raidMarkerSize", 14, "raidMarkerAnchor", "CENTER", "raidMarkerX", 0, "raidMarkerY", 0, "raidMarkerLayer", 3 },
  leader = { "leaderIconSize", 12, "leaderIconAnchor", "TOPRIGHT", "leaderIconX", 0, "leaderIconY", 0, "leaderIconLayer", 2 },
  assist = { "assistIconSize", 12, "assistIconAnchor", "TOPRIGHT", "assistIconX", 14, "assistIconY", 0, "assistIconLayer", 2 },
  readyCheck = { "readyCheckSize", 16, "readyCheckAnchor", "CENTER", "readyCheckX", 0, "readyCheckY", 0, "readyCheckLayer", 4 },
  summon = { "summonIconSize", 16, "summonAnchor", "CENTER", "summonX", 0, "summonY", 0, "summonLayer", 4 },
  incomingRes = { "resurrectIconSize", 16, "resurrectAnchor", "CENTER", "resurrectX", 0, "resurrectY", 0, "resurrectLayer", 4 },
  pvp = { "pvpIconSize", 14, "pvpIconAnchor", "TOPLEFT", "pvpIconX", 14, "pvpIconY", 0, "pvpIconLayer", 3 },
  phase = { "phaseIconSize", 14, "phaseAnchor", "TOPLEFT", "phaseX", 0, "phaseY", 0, "phaseLayer", 3 },
  statusText = { "statusTextSize", 14, "statusTextAnchor", "CENTER", "statusOffsetX", 0, "statusOffsetY", 0, "statusTextLayer", 7 },
  statusGhost = { "statusGhostTextSize", 14, "statusGhostTextAnchor", "CENTER", "statusGhostOffsetX", 0, "statusGhostOffsetY", 0, "statusGhostTextLayer", 7 },
  statusAFK = { "statusAFKTextSize", 14, "statusAFKTextAnchor", "CENTER", "statusAFKOffsetX", 0, "statusAFKOffsetY", 0, "statusAFKTextLayer", 7 },
  statusAFKTimer = { "statusAFKTimerTextSize", 10, "statusAFKTimerTextAnchor", "CENTER", "statusAFKTimerOffsetX", 0, "statusAFKTimerOffsetY",
      -10, "statusAFKTimerTextLayer", 7 },
  statusDND = { "statusDNDTextSize", 14, "statusDNDTextAnchor", "CENTER", "statusDNDOffsetX", 0, "statusDNDOffsetY", 0, "statusDNDTextLayer", 7 },
  consumption = { "statusConsumptionTextSize", 14, "statusConsumptionTextAnchor", "CENTER",
      "statusConsumptionOffsetX", 0, "statusConsumptionOffsetY", 0, "statusConsumptionTextLayer", 7 },
  raidGroup = { "groupNumberSize", 10, "groupNumberAnchor", "BOTTOMRIGHT", "groupNumberX", -2, "groupNumberY", 2, "groupNumberLayer", 7 },
  layerStatus = { "layerStatusTextSize", 10, "layerStatusTextAnchor", "TOP", "layerStatusTextX", 0,
      "layerStatusTextY", -2, "layerStatusTextLayer", 7 },
  level = { "levelTextSize", 10, "levelTextAnchor", "BOTTOMLEFT", "levelTextX", 2, "levelTextY", 2, "levelTextLayer", 7 },
  threat = { "threatTextSize", 9, "threatTextAnchor", "TOP", "threatTextX", 0, "threatTextY", -1, "threatTextLayer", 7 },
}

--- `resize` is the scope's indicator resize ratio, resolved once per compile.
local function StatusRegionDef(conf, enabled, key, resize)
  local d = GROUP_STATUS_REGIONS[key]
  return StatusRegion(conf, enabled, resize, d[1], d[2], d[3], d[4], d[5], d[6], d[7], d[8], d[9], d[10])
end

--- The one status line of a group frame and the place of each state it can show.
local function CompileStatusText(conf, enabled, consumptionEnabled, resize)
  local statusText = StatusRegionDef(conf, enabled, "statusText", resize)
  statusText.showDead = conf.statusText == true
  statusText.deadSkull = conf.deadSkull == true
  statusText.showGhost = conf.statusGhostText == true
  statusText.showAFK = conf.statusAFKText == true
  statusText.showDND = conf.statusDNDText == true
  if IS_FOREVER then
    statusText.showConsumption = consumptionEnabled
    statusText.consumption = StatusRegionDef(conf, consumptionEnabled, "consumption", resize)
  end
  statusText.dead = StatusRegionDef(conf, conf.statusText == true, "statusText", resize)
  statusText.ghost = StatusRegionDef(conf, conf.statusGhostText == true, "statusGhost", resize)
  statusText.afk = StatusRegionDef(conf, conf.statusAFKText == true, "statusAFK", resize)
  statusText.dnd = StatusRegionDef(conf, conf.statusDNDText == true, "statusDND", resize)
  statusText.afkTimer = StatusRegionDef(conf, conf.statusAFKTimerText == true, "statusAFKTimer", resize)
  return statusText
end

local function CompileStatus(kind, conf, sampleCount, general)
  local resize = conf.autoScaleIndicatorsOnResize == true and GF.GetResizeScale(conf, kind, sampleCount) or 1
  local roleEnabled = conf.roleIcon == true
  local raidMarkerEnabled = conf.raidMarker == true
  local leaderEnabled = conf.leaderIcon == true
  local assistEnabled = conf.assistIcon == true
  local readyCheckEnabled = conf.readyCheckIcon == true
  local summonEnabled = conf.summonIcon == true
  local incomingResEnabled = conf.resurrectIcon == true
  local pvpEnabled = conf.pvpIcon == true and (PVP_CONTEXT_GATED or PVPIndicatorContextActive())
  local phaseEnabled = conf.phaseIcon == true
  local layerEnabled = IS_FOREVER and conf.layerStatusText == true
  local statusDeadGhostTextEnabled = conf.statusText == true or conf.statusGhostText == true
  local statusConnectionTextEnabled = conf.statusText == true
  local statusPlayerFlagTextEnabled = conf.statusAFKText == true or conf.statusAFKTimerText == true or conf.statusDNDText == true
  local statusFlagTextEnabled = statusDeadGhostTextEnabled or statusPlayerFlagTextEnabled
  local consumptionEnabled = IS_FOREVER and conf.statusConsumptionText == true
  local statusTextEnabled = statusConnectionTextEnabled or statusFlagTextEnabled or consumptionEnabled
  local raidGroupEnabled = conf.showGroupNumber == true
  local levelEnabled = conf.levelText == true
  local levelColored = levelEnabled and conf.levelTextDifficultyColor ~= false
  local runtimeEvents, runtimeUnitlessEvents = CompileStatusRuntimeEvents(
    leaderEnabled, assistEnabled, readyCheckEnabled, summonEnabled, phaseEnabled or layerEnabled,
    raidMarkerEnabled, raidGroupEnabled, statusFlagTextEnabled, statusPlayerFlagTextEnabled, incomingResEnabled, pvpEnabled,
    levelEnabled, levelColored
  )
  if consumptionEnabled then
    -- AddEvent appends in place; the shared empty list must stay empty.
    if runtimeEvents == EMPTY_EVENTS then runtimeEvents = nil end
    runtimeEvents = AddEvent(runtimeEvents, "UNIT_AURA")
  end
  if layerEnabled then
    if runtimeEvents == EMPTY_EVENTS then runtimeEvents = nil end
    if runtimeUnitlessEvents == EMPTY_EVENTS then runtimeUnitlessEvents = nil end
    runtimeEvents = AddEvent(runtimeEvents, "UNIT_FLAGS")
    runtimeEvents = AddEvent(runtimeEvents, "UNIT_CTR_OPTIONS")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ZONE_CHANGED_NEW_AREA", "SHARD_TRANSFER" }) do
      runtimeUnitlessEvents = AddEvent(runtimeUnitlessEvents, event)
    end
  end
  local runtimeEnabled = roleEnabled or leaderEnabled or assistEnabled
    or readyCheckEnabled or summonEnabled or phaseEnabled or layerEnabled
    or raidMarkerEnabled or raidGroupEnabled or statusTextEnabled or incomingResEnabled or pvpEnabled
    or levelEnabled

  local role = StatusRegionDef(conf, roleEnabled, "role", resize)
  role.style = conf.roleIconStyle
  role.customIcon = conf.roleIconCustomIcon
  role.showTank = conf.roleIconShowTank ~= false
  role.showHealer = conf.roleIconShowHealer ~= false
  role.showDPS = conf.roleIconShowDPS ~= false
  local leader = StatusRegionDef(conf, leaderEnabled, "leader", resize)
  leader.style = conf.leaderIconStyle
  leader.customIcon = conf.leaderIconCustomIcon
  local assist = StatusRegionDef(conf, assistEnabled, "assist", resize)
  assist.style = conf.assistIconStyle
  assist.customIcon = conf.assistIconCustomIcon
  local statusText = CompileStatusText(conf, statusTextEnabled, consumptionEnabled, resize)
  local raidGroup = StatusRegionDef(conf, raidGroupEnabled, "raidGroup", resize)
  raidGroup.style = conf.groupNumberStyle or "PAREN"
  local level = StatusRegionDef(conf, levelEnabled, "level", resize)
  level.difficultyColor = levelColored
  level.difficultyColors = levelColored
    and Shared.ResolveLevelDifficultyColors(general) or nil
  -- Threat % text: each member's threat on the player's target. Its runtime lives in
  -- Game/Shared/UnitFrames/MSUF_UF_ThreatText.lua; only the clients offering it
  -- compile an entry, so Midnight and Mists specs stay as they were.
  local threat
  if MSUF.Client.SupportsThreatText == true then
    threat = StatusRegionDef(conf, conf.threatText == true, "threat", resize)
    threat.colorCurve = conf.threatTextColorCurve ~= false
    threat.background = conf.threatTextBackground == true
  end
  --- Every icon carries its own style now, so the non-role indicators stop falling back to the
  --- retired scope-wide default. The value may carry the "@MIDNIGHT" suffix; the DB resolvers
  --- split it, so it is forwarded untouched.
  local raidMarker = StatusRegionDef(conf, raidMarkerEnabled, "raidMarker", resize)
  raidMarker.style = conf.raidMarkerStyle
  raidMarker.customIcon = conf.raidMarkerCustomIcon
  local readyCheck = StatusRegionDef(conf, readyCheckEnabled, "readyCheck", resize)
  readyCheck.style = conf.readyCheckIconStyle
  readyCheck.customIcon = conf.readyCheckIconCustomIcon
  local summon = StatusRegionDef(conf, summonEnabled, "summon", resize)
  summon.style = conf.summonIconStyle
  summon.customIcon = conf.summonIconCustomIcon
  local incomingRes = StatusRegionDef(conf, incomingResEnabled, "incomingRes", resize)
  incomingRes.style = conf.resurrectIconStyle
  incomingRes.customIcon = conf.resurrectIconCustomIcon
  local pvp = StatusRegionDef(conf, pvpEnabled, "pvp", resize)
  pvp.style = conf.pvpIconStyle
  pvp.customIcon = conf.pvpIconCustomIcon
  pvp.contextGated = PVP_CONTEXT_GATED and pvpEnabled or nil
  pvp.configuredEnabled = conf.pvpIcon == true
  local phase = StatusRegionDef(conf, phaseEnabled, "phase", resize)
  phase.style = conf.phaseIconStyle
  phase.customIcon = conf.phaseIconCustomIcon

  return {
    enabled = roleEnabled or raidMarkerEnabled or leaderEnabled or assistEnabled
      or readyCheckEnabled or summonEnabled or incomingResEnabled
      or pvpEnabled or phaseEnabled or layerEnabled or statusTextEnabled or raidGroupEnabled or levelEnabled,
    group = true,
    groupRuntimeEnabled = runtimeEnabled,
    groupRuntimeEvents = runtimeEvents,
    groupRuntimeUnitlessEvents = runtimeUnitlessEvents,
    runtimeLeaderPair = leaderEnabled or assistEnabled,
    runtimeReadyCheck = readyCheckEnabled,
    runtimeSummon = summonEnabled,
    runtimePhase = phaseEnabled or layerEnabled,
    runtimeLayerStatus = layerEnabled,
    runtimeRaidMarker = raidMarkerEnabled,
    runtimeRaidGroup = raidGroupEnabled,
    runtimeLevel = levelEnabled,
    runtimeStatusText = statusTextEnabled,
    runtimeIncomingRes = incomingResEnabled,
    runtimePVP = pvpEnabled,
    kind = kind,
    alpha = 1,
    -- The factor on every size and offset above; a preview drag divides it out again, as it does the aura config's.
    dynamicScaleValue = resize,
    iconStyle = conf.iconStyle or "BLIZZARD",
    useMidnight = conf.useMidnightIcons == true,
    role = role,
    raidMarker = raidMarker,
    leader = leader,
    assist = assist,
    readyCheck = readyCheck,
    summon = summon,
    incomingRes = incomingRes,
    pvp = pvp,
    phase = phase,
    layerStatus = IS_FOREVER and StatusRegionDef(conf, layerEnabled, "layerStatus", resize) or nil,
    statusText = statusText,
    raidGroup = raidGroup,
    level = level,
    threat = threat,
  }
end

local function CompilePrediction(kind, conf, texture, out, general)
  general = general or ProfileSection("general") or {}
  local absorbEnabled = ScopedValue(conf, general, "enableAbsorbBar", nil)
  if absorbEnabled == nil and conf and BarKeyOwned(conf, "absorbEnabled") and conf.absorbEnabled ~= nil then
    absorbEnabled = conf.absorbEnabled
  end
  if absorbEnabled == nil then
    local absorbMode = Num(ScopedValue(conf, general, "absorbTextMode", nil), nil)
    absorbEnabled = absorbMode == nil or absorbMode == ABSORB_DISPLAY.BAR or absorbMode == ABSORB_DISPLAY.LEGACY_BAR_AND_TEXT
  end
  local absorb = absorbEnabled ~= false
  local heal = GF.IsHealPredictionEnabled(kind, conf, general)
  local healAbsorb = ScopedValue(conf, general, "healAbsorbEnabled", true) ~= false
  local healTest = AbsorbTextureTestEnabledForScope(kind, "heal")
  local absorbTest = AbsorbTextureTestEnabledForScope(kind, "absorb")
  local healAbsorbTest = AbsorbTextureTestEnabledForScope(kind, "healAbsorb")
  local test = healTest == true or absorbTest == true or healAbsorbTest == true
  if healTest == true then heal = true end
  if absorbTest == true then absorb = true end
  if healAbsorbTest == true then healAbsorb = true end
  local function Geometry(key, fallback, low, high)
    local value = Num(ScopedValue(conf, general, key, fallback), fallback)
    if value < low then return low end
    if value > high then return high end
    return value
  end
  out = out and wipe(out) or {}
  out.enabled = heal == true or absorb == true or healAbsorb == true
  out.heal = heal == true
  out.healAllHealers = ScopedValue(conf, general, "healPredAllHealers", false) == true
  out.absorb = absorb == true
  out.healAbsorb = healAbsorb == true
  out.test = test == true
  out.healTest = healTest == true
  out.absorbTest = absorbTest == true
  out.healAbsorbTest = healAbsorbTest == true
  out.healAnchorMode = Num(ScopedValue(conf, general, "healPredAnchorMode", PREDICTION_ANCHOR.FOLLOW_HEALTH), PREDICTION_ANCHOR.FOLLOW_HEALTH)
  out.absorbAnchorMode = Num(ScopedValue(conf, general, "absorbAnchorMode", PREDICTION_ANCHOR.RIGHT), PREDICTION_ANCHOR.RIGHT)
  out.healAbsorbAnchorMode = Num(ScopedValue(conf, general, "healAbsorbAnchorMode", PREDICTION_ANCHOR.FOLLOW_HEALTH), PREDICTION_ANCHOR.FOLLOW_HEALTH)
  out.healHeight = Geometry("healPredictionBarHeight", 0, 0, 100)
  out.healOffsetY = Geometry("healPredictionBarOffsetY", 0, -100, 100)
  out.absorbHeight = Geometry("absorbBarHeight", 0, 0, 100)
  out.absorbOffsetY = Geometry("absorbBarOffsetY", 0, -100, 100)
  out.healAbsorbHeight = Geometry("healAbsorbBarHeight", 0, 0, 100)
  out.healAbsorbOffsetY = Geometry("healAbsorbBarOffsetY", 0, -100, 100)
  out.overAbsorbOverlay = ScopedValue(conf, general, "overAbsorbOverlay", false) == true
  out.fullHealthAbsorbStripe = ScopedValue(conf, general, "fullHealthAbsorbStripe", false) == true
  out.texture = ScopedValue(conf, general, "healPredictionBarTexture", texture)
  out.absorbTexture = ScopedValue(conf, general, "absorbBarTexture", nil)
  out.healAbsorbTexture = ScopedValue(conf, general, "healAbsorbBarTexture", nil)
  FillPredictionColors(out, general, conf, ScopedValue, Num)
  return out
end

local ResolveTextSlotFontSize = Shared.ResolveTextSlotFontSize

local function CompileTempMaxHealth(kind, conf, texture, general)
  general = general or ProfileSection("general") or {}
  local textureKey = ScopedValue(conf, general, "tempMaxHealthTexture", "")
  local resolvedTexture = texture
  if type(textureKey) == "string" and textureKey ~= "" then
    ResolveTextureKeyExport = ResolveTextureKeyExport
      or MSUF.Require("MSUF_ResolveStatusbarTextureKey", CONFIG_FILE)
    local candidate = ResolveTextureKeyExport(textureKey) or textureKey
    if type(candidate) == "string" and candidate ~= "" then resolvedTexture = candidate end
  end
  local test = AbsorbTextureTestEnabledForScope(kind, "tempMaxHealth")
  return {
    enabled = ScopedValue(conf, general, "tempMaxHealthEnabled", false) == true or test == true,
    test = test == true,
    texture = resolvedTexture,
    r = Clamp01(ScopedValue(conf, general, "tempMaxHealthColorR", 0.70), 0.70),
    g = Clamp01(ScopedValue(conf, general, "tempMaxHealthColorG", 0.10), 0.10),
    b = Clamp01(ScopedValue(conf, general, "tempMaxHealthColorB", 0.10), 0.10),
    a = Clamp01(ScopedValue(conf, general, "tempMaxHealthOpacity", 1), 1),
    backgroundAlpha = Clamp01(ScopedValue(conf, general, "tempMaxHealthBackgroundOpacity", 0.65), 0.65),
  }
end

--- Dispel-type symbol indicator. Auras3 normalizes/clamps every field, so this
--- only forwards the raw values; the shape must stay identical to the unit-frame
--- table in MSUF_UF_Config.lua so one compiler serves both scopes.
local function CompileDispelSymbol(conf, out)
  conf = conf or {}
  out = out or {}
  out.enabled = conf.dispelSymbolEnabled == true
  out.style = conf.dispelSymbolStyle or "BLIZZARD"
  out.mode = conf.dispelSymbolMode or "ALL"
  out.trigger = conf.dispelSymbolTrigger or "BORDER"
  out.size = Num(conf.dispelSymbolSize, 12)
  out.spacing = Num(conf.dispelSymbolSpacing, 2)
  out.growth = conf.dispelSymbolGrowth or "RIGHT"
  out.anchor = conf.dispelSymbolAnchor or "TOPRIGHT"
  out.x = Num(conf.dispelSymbolX, 0)
  out.y = Num(conf.dispelSymbolY, 0)
  out.alpha = Clamp01(conf.dispelSymbolAlpha, 1)
  out.layer = Layer(conf.dispelSymbolLayer, 8)
  out.strata = NormalizeFrameOutlineStrata(conf.dispelSymbolStrata)
  -- Auras3 caches its compiled group config against this. The table retains
  -- its identity across a visual-domain refresh, so identity alone
  -- cannot detect an edit -- and Auras3 resolves per frame per identity event,
  -- which is far too hot to rebuild a 13-part string on. Stamp it once here,
  -- where the settings are actually read.
  out.signature = table.concat({
    tostring(out.enabled), out.style, out.mode, out.trigger,
    tostring(out.size), tostring(out.spacing), out.growth, out.anchor,
    tostring(out.x), tostring(out.y), tostring(out.alpha),
    tostring(out.layer), tostring(out.strata),
  }, "\031")
  return out
end

local function NameBarHeight(kind, conf, sampleCount)
  if conf.nameBarEnabled ~= true then return 0 end
  local _, height = GF.GetScaledFrameMetrics(kind, sampleCount, sampleCount ~= nil, conf)
  return math.max(1, math.min(Num(conf.nameBarHeight, 14), math.max(1, height - 5)))
end

local function GroupBackgroundAlpha(conf)
  return conf.opacityEnabled == false and 1 or Clamp01(conf.hpBgAlpha, 0.85)
end

local function FillGroupColors(group, conf, general)
  local hoverR, hoverG, hoverB = ResolveHighlightRGB(general)
  local frameHighlightEnabled = not (general and general.highlightEnabled == false)
  if general and general.highlightEnabled == nil and general.enableHighlightOnHover ~= nil then
    frameHighlightEnabled = general.enableHighlightOnHover == true
  end
  group.deadBgEnabled = conf.deadBgEnabled == true
  group.deadBgOffline = conf.deadBgOffline ~= false
  group.deadBgR = Num(conf.deadBgR, 0.60)
  group.deadBgG = Num(conf.deadBgG, 0.05)
  group.deadBgB = Num(conf.deadBgB, 0.05)
  group.deadBgA = Clamp01(conf.deadBgA, 0.90)
  local opacityEnabled = conf.opacityEnabled ~= false
  group.hpBarAlpha = opacityEnabled and Clamp01(conf.hpBarAlpha, 1) or 1
  group.hpBgAlpha = GroupBackgroundAlpha(conf)
  group.offlineAlpha = opacityEnabled and Clamp01(conf.offlineAlpha, 0.5) or 1
  group.offlineFadeEnabled = opacityEnabled and conf.offlineFadeEnabled == true
  group.healthFadeEnabled = opacityEnabled and conf.healthFadeEnabled == true
  group.hoverHighlightEnabled = frameHighlightEnabled
  group.hoverHighlightR = hoverR
  group.hoverHighlightG = hoverG
  group.hoverHighlightB = hoverB
  group.targetR = Num(conf.targetR, 1)
  group.targetG = Num(conf.targetG, 1)
  group.targetB = Num(conf.targetB, 1)
  group.focusR = Num(conf.hlFocusColorR, 0.5)
  group.focusG = Num(conf.hlFocusColorG, 0.5)
  group.focusB = Num(conf.hlFocusColorB, 1)
  group.dispelOverlayAlpha = Clamp01(conf.dispelOverlayAlpha, 0.35)
  group.debuffStripeAlpha = Clamp01(conf.debuffStripeAlpha, 0.6)
  group.debuffStripeColorR = Num(conf.debuffStripeColorR, 0.8)
  group.debuffStripeColorG = Num(conf.debuffStripeColorG, 0.2)
  group.debuffStripeColorB = Num(conf.debuffStripeColorB, 0.2)
end

local function CompileGroupVisuals(kind, conf, sampleCount, general)
  local hoverSize = general.highlightThickness
  if hoverSize == nil then
    hoverSize = GF.GetHighlightVal and GF.GetHighlightVal(kind, "hlHoverSize", conf, general) or conf.hlHoverSize
  end
  local targetGradient = conf.targetIndicatorStyle == "GRADIENT"
  local targetSize = math.max(1, math.min(8, floor(Num(conf.targetIndicatorSize, 2) + 0.5)))
  local group = {
    kind = kind,
    nameBarEnabled = conf.nameBarEnabled == true,
    nameBarHeight = NameBarHeight(kind, conf, sampleCount),
    nameBarR = Num(conf.nameBarR, .05), nameBarG = Num(conf.nameBarG, .05), nameBarB = Num(conf.nameBarB, .05),
    nameBarAlpha = Clamp01(conf.nameBarAlpha, .95),
    rangeFadeEnabled = conf.rangeFadeEnabled == true,
    rangeFadeAlpha = Clamp01(conf.rangeFadeAlpha, 0.4),
    rangeFadeLayerMode = NormalizeRangeFadeLayerMode(conf.rangeFadeLayerMode),
    hideOfflineEnabled = conf.hideOfflineEnabled == true,
    hideOfflineInCombat = conf.hideOfflineInCombat == true,
    hideOfflineDelay = Num(conf.hideOfflineDelay, 0),
    healthFadeThreshold = Num(conf.healthFadeThreshold, 95),
    healthFadeAlpha = Clamp01(conf.healthFadeAlpha, 0.45),
    hoverHighlightSize = Num(hoverSize, 1),
    targetIndicator = conf.targetIndicator ~= false,
    targetIndicatorGradient = targetGradient,
    -- A gradient fades to nothing: at twice the width it is as visible as the solid border.
    targetIndicatorSize = targetGradient and targetSize * 2 or targetSize,
    targetIndicatorLayer = Layer(conf.targetIndicatorLayer, 0),
    focusIndicator = conf.hlFocusEnabled ~= false,
    focusSize = Num(conf.hlFocusSize, 2),
    focusOffset = Num(conf.hlFocusOffset, 0),
    dispelOverlayEnabled = (not DISPEL_OVERLAY_121_PTR_DISABLED) and conf.dispelOverlayEnabled == true,
    dispelOverlayStyle = NormalizeDispelOverlayStyle(conf.dispelOverlayStyle),
    dispelOverlayTrigger = NormalizeDispelOverlayTrigger(conf.dispelOverlayTrigger),
    dispelOverlayOnHealth = conf.dispelOverlayOnHealth ~= false,
    dispelOverlayLayer = Layer(conf.dispelOverlayLayer, 0),
    dispelOverlayStrata = NormalizeFrameOutlineStrata(conf.dispelOverlayStrata),
    debuffStripeEnabled = conf.debuffStripeEnabled == true,
    debuffStripeEdge = conf.debuffStripeEdge or "BOTTOM",
    debuffStripeHeight = Num(conf.debuffStripeHeight, 3),
  }
  FillGroupColors(group, conf, general)
  return group
end

local function SplitAuraGrowth(value, fallback)
  value = value or fallback or "RIGHTDOWN"
  if value == "LEFTUP" then
    return "LEFT", "UP"
  elseif value == "LEFTDOWN" then
    return "LEFT", "DOWN"
  elseif value == "RIGHTUP" then
    return "RIGHT", "UP"
  elseif value == "UP" then
    return "UP", "UP"
  elseif value == "DOWN" then
    return "DOWN", "DOWN"
  end
  return "RIGHT", "DOWN"
end

local function IsBlizzardAuraTypeEnabled(confOrRoot, nativeKey)
  local root = type(confOrRoot) == "table" and (confOrRoot.auras or confOrRoot) or nil
  if not root or root.enabled == false then return false end
  local types = type(root.blizzardTypes) == "table" and root.blizzardTypes or nil
  local value = types and types[nativeKey]
  if value ~= nil then return value == true end
  return true
end

local NATIVE_AURA_BLACKLIST_HASHES_ENABLED = true

-- A missing highlight catalog must never degrade the semantic filter to plain
-- HELPFUL. Spell ID 0 cannot identify an aura, so this shared map keeps the
-- lane closed if its versioned data module is unavailable or invalid.
local GROUP_HIGHLIGHTS_NEVER_MATCH_HASH = { [0] = true }
local GROUP_HIGHLIGHTS_NEVER_MATCH_SIGNATURE = "groupHighlights:unavailable"

local function AuraBlacklistHash(kind, groupKey, group)
  -- PTR 12.1 CustomAuraContainer candidateFilters can consume SpellID maps.
  -- Keep the expensive category expansion cached in the AuraFilter helper and
  -- pass only the resolved hash into the compiled spec.
  if not NATIVE_AURA_BLACKLIST_HASHES_ENABLED then return nil end

  local filter = AuraFilter()
  if filter and filter.GetBlacklistHashForGroup then
    return filter.GetBlacklistHashForGroup(kind, groupKey)
  end
  if filter and filter.BuildBlacklistHash and type(group) == "table" then
    return filter.BuildBlacklistHash(group)
  end
  return nil
end

local function AuraFilterString(groupKey, group)
  local filter = AuraFilter()
  local token = group and group.filterToken
  if groupKey == "buff" or groupKey == "trackedBuff" then
    return filter and filter.ResolveBuffFilter and filter.ResolveBuffFilter(token) or "HELPFUL"
  elseif groupKey == "externals" then
    -- Match Blizzard's 12.1 ExternalDefensivesFrame. EXTERNAL_DEFENSIVE already
    -- identifies defensives received from other players; !PLAYER only adds an
    -- avoidable caster-identity restriction for group units.
    return filter and filter.EXTERNALS_TOKEN or "HELPFUL|EXTERNAL_DEFENSIVE"
  end
  return filter and filter.ResolveDebuffFilter and filter.ResolveDebuffFilter(token) or "HARMFUL"
end

local function AuraIncludeHash(groupKey, group)
  -- Clients with ownership-only filters treat an imported Highlights token as All buffs.
  if groupKey ~= "buff" or MSUF.Client.IsClassic then return nil, nil, false end

  local filter = AuraFilter()
  local token = group and group.filterToken
  local isGroupHighlights
  if filter and type(filter.IsGroupHighlightsFilter) == "function" then
    isGroupHighlights = filter.IsGroupHighlightsFilter(token) == true
  else
    isGroupHighlights = tostring(token or ""):upper():gsub("[^A-Z0-9]", "") == "MSUFGROUPHIGHLIGHTSV1"
  end
  if not isGroupHighlights then return nil, nil, false end

  if filter and type(filter.ResolveBuffIncludeHash) == "function" then
    local hash, signature = filter.ResolveBuffIncludeHash(token)
    if type(hash) == "table" and next(hash) ~= nil
      and type(signature) == "string" and signature ~= "" then
      return hash, signature, true
    end
  end
  return GROUP_HIGHLIGHTS_NEVER_MATCH_HASH, GROUP_HIGHLIGHTS_NEVER_MATCH_SIGNATURE, true
end

local function ExcludeAuraFilterToken(filterString, token)
  filterString = tostring(filterString or "")
  token = tostring(token or "")
  if token == "" then return filterString end
  local exclusion = "!" .. token
  if filterString:find(exclusion, 1, true) then return filterString end
  if filterString == "" then return exclusion end
  return filterString .. "|" .. exclusion
end

local function AuraTextAnchor(value, fallback)
  if value == "TOPLEFT" or value == "TOP" or value == "TOPRIGHT"
    or value == "LEFT" or value == "CENTER" or value == "RIGHT"
    or value == "BOTTOMLEFT" or value == "BOTTOM" or value == "BOTTOMRIGHT" then
    return value
  end
  return fallback or "CENTER"
end

local function AuraDurationBarPosition(value)
  value = tostring(value or "BOTTOM"):upper()
  if value == "TOP" then return "TOP" end
  return "BOTTOM"
end

local function AuraDurationBarDirection(value)
  value = tostring(value or "REMAINING"):upper()
  if value == "ELAPSED" or value == "ELAPSED_TIME" then return "ELAPSED" end
  return "REMAINING"
end

local function AuraDurationBarDisplay(value)
  value = tostring(value or "BAR_ONLY"):upper()
  if value == "ICON" or value == "ICONS" or value == "ICON_BAR" or value == "ICON+BAR" or value == "OVERLAY" then return "OVERLAY" end
  return "BAR_ONLY"
end

local function LaneAlpha(group)
  return Clamp01(Num(group and group.behindBarAlpha, 85) / 100, 0.85)
end

local AURA_LANE_DEFAULTS = {
  buff = { "maxBuffs", 4, "BOTTOMRIGHT", 5, 8, 10 },
  trackedBuff = { "maxTrackedBuffs", 4, "TOPLEFT", 9, 8, 10, true, false },
  debuff = { "maxDebuffs", 3, "TOPLEFT", 6, 8, 10 },
  external = { "maxExternals", 3, "CENTER", 7, 10, 10, false, false },
}

local function ApplyAuraLane(out, prefix, groupKey, group, defaults, maxCount, iconSize, growthX, growthY, scale, kind)
  out[defaults[1]] = Num(group.max, maxCount)
  local iconScale = AuraIconScale(group.iconScale)
  out[prefix .. "IconScale"] = iconScale
  local iconZoom = group.iconZoom
  if iconZoom == nil and (prefix == "trackedBuff" or prefix == "external") then
    iconZoom = out.buffIconZoom
  end
  out[prefix .. "IconZoom"] = Num(iconZoom, Num(out.iconZoom, 100))
  local iconShape = group.iconShape
  if iconShape == nil and (prefix == "trackedBuff" or prefix == "external") then
    iconShape = out.buffIconShape
  end
  out[prefix .. "IconShape"] = type(iconShape) == "string" and iconShape or "RECTANGLE"
  out[prefix .. "IconSize"] = scale(Num(group.size, iconSize) * iconScale, iconSize, 1)
  out[prefix .. "Spacing"] = scale(group.spacing, 1, 0)
  out[prefix .. "PerRow"] = Num(group.perRow, defaults[2])
  out[prefix .. "GrowthX"] = growthX
  out[prefix .. "GrowthY"] = growthY
  out[prefix .. "Anchor"] = group.anchor or defaults[3]
  out[prefix .. "OffsetX"] = scale(group.x, 0)
  out[prefix .. "OffsetY"] = scale(group.y, 0)
  out[prefix .. "Layer"] = Layer(group.layer, defaults[4])
  out[prefix .. "Strata"] = NormalizeFrameOutlineStrata(group.strata)
  out[prefix .. "Alpha"] = group.behindBar == true and LaneAlpha(group) or 1
  out[prefix .. "Filter"] = AuraFilterString(groupKey, group)
  local allowDurationless = false
  if prefix == "buff" then
    out.buffIncludeHash, out.buffIncludeSignature, allowDurationless = AuraIncludeHash(groupKey, group)
  end
  local blacklist = type(group.blacklist) == "table" and group.blacklist or nil
  if allowDurationless then
    -- The exact Highlights catalog is the complete membership policy. Shroud's
    -- recipient aura (115834) is temporary but can be reported with duration 0;
    -- Blizzard rejects every duration-0 aura when maxDuration is present. Keep
    -- duration filters out of this one native AuraGroup so every curated state
    -- can render, without changing the saved settings used by other filters.
    out[prefix .. "HidePermanent"] = false
    out[prefix .. "MaxDuration"] = 0
  else
    out[prefix .. "HidePermanent"] = group.hidePermanent == true or (blacklist and blacklist.hidePermanent == true) or false
    out[prefix .. "MaxDuration"] = Num(blacklist and blacklist.maxDuration, 0)
  end
  if prefix == "debuff" then
    local filter = AuraFilter()
    local nonPlayer = tostring(group.filterToken or ""):upper():gsub("[^A-Z0-9]", "") == "NONPLAYER"
    if filter and filter.IsNonPlayerDebuffFilter then
      nonPlayer = filter.IsNonPlayerDebuffFilter(group.filterToken) == true
    end
    out.debuffNonPlayer = nonPlayer
    -- Older clients' aura containers do not know the hideOnPartyFrames field, so it is never sent to them.
    out.debuffHideBlizzardHidden = MSUF.Client.SupportsPartyFrameDebuffFilter and group.hideBlizzardHidden == true
  end
  if group.showTooltip ~= nil then
    out[prefix .. "ShowTooltip"] = group.showTooltip == true
  end
  out[prefix .. "ShowCooldownSwipe"] = group.showCooldownSwipe ~= false
  out[prefix .. "CooldownSwipeReverse"] = group.cooldownSwipeReverse == true
  out[prefix .. "SortMethod"] = group.sortMethod or "DEFAULT"
  out[prefix .. "SortReverse"] = group.sortReverse == true
  out[prefix .. "ShowDurationBar"] = group.showDurationBar == true
  out[prefix .. "DurationBarHeight"] = scale(group.durationBarHeight, 2, 1)
  out[prefix .. "DurationBarDisplay"] = AuraDurationBarDisplay(group.durationBarDisplay)
  out[prefix .. "DurationBarPosition"] = AuraDurationBarPosition(group.durationBarPosition)
  out[prefix .. "DurationBarDirection"] = AuraDurationBarDirection(group.durationBarDirection)
  if (prefix == "buff" or prefix == "debuff") and group.showAuraBars == true and MSUF.Client.IsRetail then
    out[prefix .. "ShowAuraBars"] = true
    out[prefix .. "AuraBarFill"] = MSUF.AuraConfig.NormalizeAuraBarFill(group.auraBarFill)
    out[prefix .. "AuraBarStyle"] = group.auraBarStyle
  end
  out[prefix .. "ShowCooldown"] = group.showCooldown ~= false
  out[prefix .. "ShowStacks"] = defaults[7] ~= false and group.showStacks ~= false or group.showStacks == true
  out[prefix .. "CooldownSize"] = scale(group.cooldownSize, defaults[5], 6)
  out[prefix .. "CooldownAnchor"] = AuraTextAnchor(group.cooldownAnchor, "CENTER")
  out[prefix .. "CooldownX"] = scale(group.cooldownX, 0)
  out[prefix .. "CooldownY"] = scale(group.cooldownY, 0)
  out[prefix .. "CooldownDecimalSeconds"] = Num(group.cooldownDecimalSeconds, 3)
  out[prefix .. "StackSize"] = scale(group.stackSize, defaults[6], 6)
  out[prefix .. "StackAnchor"] = AuraTextAnchor(group.stackAnchor, "BOTTOMRIGHT")
  out[prefix .. "StackX"] = scale(group.stackX, 0)
  out[prefix .. "StackY"] = scale(group.stackY, 0)
  if defaults[8] ~= false then
    out[prefix .. "BlacklistHash"] = AuraBlacklistHash(kind, groupKey, group)
    local classicFeatures = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.ClassicFeatures
    out[prefix .. "BlacklistNames"] = classicFeatures and classicFeatures.ActiveRankFamilyNames
      and classicFeatures.ActiveRankFamilyNames(blacklist) or nil
  end
end

local function SpellIndicatorModule()
  return GF.SpellIndicators or MSUF.Require("MSUF_GF_SpellIndicators", CONFIG_FILE)
end

--- Spell indicator aura IDs come from the indicator compiler (Group_Config_Indicators,
--- which loads first): one resolver for both. The aura compile reads an entry's
--- `spells` string for custom entries only, as it always did.
local function AddSpellIDsForAura(hash, si, specKey, auraName, entry)
  return GF.AddSpellIndicatorAuraSpellIDs(hash, nil, si, specKey, auraName, entry, true)
end

local function CollectSpellIndicatorSpecs(siCfg, si)
  local out, seen = {}, {}
  local selected = siCfg and siCfg.spec or "auto"
  local function Add(specKey)
    if specKey and si and si.SpecInfo and si.SpecInfo[specKey] and not seen[specKey] then
      seen[specKey] = true
      out[#out + 1] = specKey
    end
  end
  if selected == "multi" then
    local allSpecsKey = si and si.ALL_SPECS_KEY
    local allSpecsConfig = allSpecsKey and type(siCfg and siCfg.specs) == "table" and siCfg.specs[allSpecsKey]
    if type(allSpecsConfig) == "table" and next(allSpecsConfig) ~= nil then
      Add(allSpecsKey)
    end
    local multi = type(siCfg and siCfg.multiSpecs) == "table" and siCfg.multiSpecs or nil
    if multi then
      for specKey, enabled in pairs(multi) do
        if enabled and specKey ~= allSpecsKey then Add(specKey) end
      end
    end
  elseif selected ~= "auto" then
    Add(selected)
  end
  if #out == 0 and si and type(si.GetPlayerSpec) == "function" then
    Add(si.GetPlayerSpec())
  end
  return out
end

local function BuildSpellIndicatorAuraHashes(conf)
  local si = SpellIndicatorModule()
  local siCfg = type(conf and conf.spellIndicators) == "table" and conf.spellIndicators or nil
  if not siCfg then return nil, 0, nil end
  siCfg.specs = siCfg.specs or {}
  local specs = CollectSpellIndicatorSpecs(siCfg, si)
  local hash, count, autoBlacklistHash, autoBlacklistCount = {}, 0, nil, 0
  local autoBlacklistEnabled = siCfg.enabled == true
  local auraRoot = type(conf and conf.auras) == "table" and conf.auras or nil
  local externals = auraRoot and type(auraRoot.externals) == "table" and auraRoot.externals or {}
  local externalLaneActive = (auraRoot == nil or auraRoot.enabled ~= false)
    and externals.enabled ~= false and Num(externals.max, 2) > 0
  local externalAutoBlacklistActive = externalLaneActive
    and externals.autoBlacklistBuffs ~= false
  for i = 1, #specs do
    local specKey = specs[i]
    local specCfg = siCfg.specs and siCfg.specs[specKey]
    if type(specCfg) ~= "table" then specCfg = nil end
    local defaults = si.SpecDefaults and si.SpecDefaults[specKey]
    if type(defaults) == "table" then
      for auraName, def in pairs(defaults) do
        local entry = specCfg and specCfg[auraName]
        if entry == nil then entry = def end
        if type(entry) == "table" and entry.enabled ~= false then
          count = count + AddSpellIDsForAura(hash, si, specKey, auraName, entry)
        end
      end
    end
    if specCfg then
      for auraName, entry in pairs(specCfg) do
        if type(entry) == "table" and entry.enabled ~= false then
          if not (type(defaults) == "table" and defaults[auraName] ~= nil) then
            count = count + AddSpellIDsForAura(hash, si, specKey, auraName, entry)
          end
          local externalDefensive = type(si.IsExternalDefensiveAura) == "function"
            and si.IsExternalDefensiveAura(specKey, auraName, entry) == true
          -- The native !EXTERNAL_DEFENSIVE filter already owns this case and
          -- is both broader and cheaper than duplicating every external ID.
          -- Without the External lane, an own-cast-only Spell Icon must not
          -- blacklist the ID globally: that would also erase another player's
          -- Ironbark (or equivalent) from Buffs with nowhere else to show it.
          local safeToBlacklist = not externalDefensive
            or (not externalAutoBlacklistActive
              and (externalLaneActive or entry.onlyOwn == false))
          if autoBlacklistEnabled and entry.autoBlacklist == true and safeToBlacklist
            and not GF.SpellIndicatorUsesWeakenedSoulFilter(specKey, auraName, entry) then
            autoBlacklistHash = autoBlacklistHash or {}
            autoBlacklistCount = autoBlacklistCount + AddSpellIDsForAura(autoBlacklistHash, si, specKey, auraName, entry)
          end
        end
      end
    end
  end
  if count <= 0 then hash = nil end
  if autoBlacklistCount <= 0 then autoBlacklistHash = nil end
  return hash, count, autoBlacklistHash
end

local function MergeSpellIDHashes(primary, extra)
  if type(extra) ~= "table" then return primary end
  if type(primary) == "table" then
    -- `extra` is a fresh compile-local hash. Merge the cached manual entries
    -- into it so the cached table stays immutable without allocating a third
    -- result table.
    for spellID, enabled in pairs(primary) do
      if enabled == true then extra[spellID] = true end
    end
  end
  return extra
end

local function CompileCoreAuras(kind, conf, sampleCount)
  local root = type(conf.auras) == "table" and conf.auras or nil
  local buff = root and type(root.buff) == "table" and root.buff or {}
  local debuff = root and type(root.debuff) == "table" and root.debuff or {}
  local externals = root and type(root.externals) == "table" and root.externals or {}
  local rootEnabled = root == nil or root.enabled ~= false
  local showBuffs = rootEnabled and buff.enabled ~= false
  local showDebuffs = rootEnabled and debuff.enabled ~= false
  local showExternals = rootEnabled and externals.enabled ~= false
  local trackedBuffIncludeHash, trackedBuffCount, spellIndicatorAutoBlacklistHash = BuildSpellIndicatorAuraHashes(conf)
  local trackedBuffMax = Num(buff.trackedMax, Num(conf.trackedBuffMax, trackedBuffCount > 0 and trackedBuffCount or 8))
  local trackedBuffsEnabled = false
  local debuffDispelBorderMode = NormalizeLegacyDispelBorderMode(debuff.dispelBorderMode, debuff.showDispelBorder == true)
  local buffGrowthX, buffGrowthY = SplitAuraGrowth(buff.growth, "LEFTUP")
  local trackedBuffGrowthX, trackedBuffGrowthY = SplitAuraGrowth(buff.trackedGrowth or buff.growth, "RIGHTDOWN")
  local debuffGrowthX, debuffGrowthY = SplitAuraGrowth(debuff.growth, "RIGHTDOWN")
  local externalGrowthX, externalGrowthY = SplitAuraGrowth(externals.growth, "RIGHTDOWN")
  local resizeScale = GF.GetResizeScale and GF.GetResizeScale(conf, kind, sampleCount) or 1
  local dynamicScale = DynamicAuraScale(root, sampleCount)
  local auraScale = dynamicScale * (conf.autoScaleAurasOnResize == true and resizeScale or 1)
  local trackedScale = dynamicScale * (conf.autoScaleTrackedOnResize == true and resizeScale or 1)
  local defaultBuffSize = (kind == "raid" or kind == "mythicraid") and 16 or 22
  local defaultTrackedBuffSize = (kind == "raid" or kind == "mythicraid") and 16 or 22
  local defaultDebuffSize = (kind == "raid" or kind == "mythicraid") and 16 or 20
  local defaultExternalSize = (kind == "raid" or kind == "mythicraid") and 22 or 28
  local function S(value, fallback, minValue)
    return ScaleAuraValue(Num(value, fallback), auraScale, minValue)
  end
  local out = {
    enabled = showBuffs == true or showDebuffs == true or showExternals == true
      or trackedBuffsEnabled == true
      or conf.dispelEnabled == true
      or conf.dispelOverlayEnabled == true
      or conf.dispelSymbolEnabled == true
      or conf.debuffStripeEnabled == true,
    group = true,
    kind = kind,
    renderer = "NATIVE_12_1",
    blizzard = {
      buffs = IsBlizzardAuraTypeEnabled(root or {}, "buffs"),
      debuffs = IsBlizzardAuraTypeEnabled(root or {}, "debuffs"),
      dispels = IsBlizzardAuraTypeEnabled(root or {}, "dispels"),
      externals = IsBlizzardAuraTypeEnabled(root or {}, "externals"),
      iconSize = S(root and root.blizzardIconSize, 20, 1),
      organizationType = root and root.blizzardOrganizationType or "default",
      strata = root and root.blizzardContainerStrata or "AUTO",
      frameLevelOffset = Layer(root and root.blizzardContainerFrameLevel, 1),
      showCooldownText = not (root and root.blizzardShowCooldownText == false),
      dispelBorder = root and root.blizzardDispelBorder == true,
    },
    showBuffs = showBuffs,
    showTrackedBuffs = trackedBuffsEnabled == true,
    showDebuffs = showDebuffs,
    showExternals = showExternals,
    showTooltip = root == nil or root.showTooltip ~= false,
    showSwipe = true,
    showStacks = true,
    stackAnchor = "BOTTOMRIGHT",
    dynamicScale = root and root.dynamicScale == true,
    dynamicScaleValue = auraScale,
    rosterStep = dynamicScale,
    iconZoom = Num(root and root.iconZoom, 100),
    iconSize = S(conf.auraIconSize, 20, 1),
    spacing = 1,
    perRow = 4,
    growth = "RIGHT",
    rowWrap = "DOWN",
    debuffDispelBorderMode = debuffDispelBorderMode,
    debuffShowDispelBorder = debuffDispelBorderMode ~= "OFF",
    debuffShowDispelSymbol = debuffDispelBorderMode == "SYMBOL",
    showStealableBuffs = false,
  }
  ApplyAuraLane(out, "buff", "buff", buff, AURA_LANE_DEFAULTS.buff, Num(conf.auraMaxIcons, 4), defaultBuffSize, buffGrowthX, buffGrowthY, S, kind)
  -- 12.1 filter components are natively negatable. Keep external defensives
  -- out of the normal Buff lane only while their dedicated lane is actually
  -- active; disabling that lane immediately restores them to Buffs.
  -- An explicit External Defensive selection must not produce EXTERNAL_DEFENSIVE|!EXTERNAL_DEFENSIVE.
  if showExternals == true and Num(externals.max, 2) > 0 and externals.autoBlacklistBuffs ~= false
    and not out.buffFilter:find("|EXTERNAL_DEFENSIVE", 1, true) then
    out.buffFilter = ExcludeAuraFilterToken(out.buffFilter, "EXTERNAL_DEFENSIVE")
  end
  out.buffBlacklistHash = MergeSpellIDHashes(out.buffBlacklistHash, spellIndicatorAutoBlacklistHash)
  local classicFeatures = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3.ClassicFeatures
  out.buffAutoBlacklistNames = classicFeatures and classicFeatures.NameHash
    and classicFeatures.NameHash(spellIndicatorAutoBlacklistHash) or nil
  local trackedBuff = {
    max = trackedBuffMax,
    size = Num(buff.trackedSize, Num(buff.size, defaultTrackedBuffSize)),
    iconScale = Num(buff.trackedIconScale, Num(buff.iconScale, 100)),
    spacing = Num(buff.trackedSpacing, Num(buff.spacing, 1)),
    perRow = Num(buff.trackedPerRow, Num(buff.perRow, 4)),
    growth = buff.trackedGrowth or buff.growth or "RIGHTDOWN",
    anchor = buff.trackedAnchor or "TOPLEFT",
    x = Num(buff.trackedX, 0),
    y = Num(buff.trackedY, 0),
    layer = Layer(buff.trackedLayer, Layer(conf.spellIndicators and conf.spellIndicators.layer, 9)),
    strata = buff.trackedStrata or buff.trackedFrameStrata or (conf.spellIndicators and conf.spellIndicators.strata),
    filterToken = buff.trackedOnlyOwn ~= false and "PLAYER" or "ALL",
    -- The tracked lane is a SpellID whitelist derived from the same Buff
    -- settings. A permanent-aura exclusion must win over that whitelist too.
    hidePermanent = buff.hidePermanent == true
      or (type(buff.blacklist) == "table" and buff.blacklist.hidePermanent == true),
    showTooltip = buff.trackedShowTooltip,
    showCooldownSwipe = buff.trackedShowCooldownSwipe,
    cooldownSwipeReverse = buff.trackedCooldownSwipeReverse,
    -- Tracked Buffs are their own native AuraGroup. Keep their ordering local
    -- instead of silently inheriting the normal Buff container's comparator.
    sortMethod = buff.trackedSortMethod,
    sortReverse = buff.trackedSortReverse == true,
    showDurationBar = buff.trackedShowDurationBar,
    durationBarHeight = buff.trackedDurationBarHeight,
    durationBarDisplay = buff.trackedDurationBarDisplay,
    durationBarPosition = buff.trackedDurationBarPosition,
    durationBarDirection = buff.trackedDurationBarDirection,
    showCooldown = buff.trackedShowCooldown,
    showStacks = buff.trackedShowStacks,
    cooldownSize = buff.trackedCooldownSize,
    cooldownAnchor = buff.trackedCooldownAnchor,
    cooldownX = buff.trackedCooldownX,
    cooldownY = buff.trackedCooldownY,
    cooldownDecimalSeconds = buff.trackedCooldownDecimalSeconds,
    stackSize = buff.trackedStackSize,
    stackAnchor = buff.trackedStackAnchor,
    stackX = buff.trackedStackX,
    stackY = buff.trackedStackY,
  }
  local function T(value, fallback, minValue) return ScaleAuraValue(Num(value, fallback), trackedScale, minValue) end
  ApplyAuraLane(out, "trackedBuff", "trackedBuff", trackedBuff, AURA_LANE_DEFAULTS.trackedBuff, 8, defaultTrackedBuffSize, trackedBuffGrowthX,
      trackedBuffGrowthY, T, kind)
  out.trackedBuffIncludeHash = trackedBuffIncludeHash
  out.trackedBuffTrackedCount = trackedBuffCount or 0
  ApplyAuraLane(out, "debuff", "debuff", debuff, AURA_LANE_DEFAULTS.debuff, Num(conf.auraMaxIcons, 4), defaultDebuffSize,
    debuffGrowthX, debuffGrowthY, S, kind)
  ApplyAuraLane(out, "external", "externals", externals, AURA_LANE_DEFAULTS.external, 2, defaultExternalSize, externalGrowthX, externalGrowthY, S, kind)
  return out
end

local function CompileBarBackground(conf)
  return {
    override = conf.barBgColorOverride == true,
    r = Num(conf.bgR, 0.1),
    g = Num(conf.bgG, 0.1),
    b = Num(conf.bgB, 0.1),
    a = GroupBackgroundAlpha(conf),
  }
end

--- Group portraits never offer the BLIZZARD ring (a unit-frame feature), so
--- the shape set stays local; every other portrait normalizer is shared.
local PORTRAIT_SHAPES = { CIRCLE = true, ROUNDED = true, DIAMOND = true }

--- Party is the only GroupFrames scope that owns portrait settings. Returning
--- an explicit disabled spec for every other kind keeps stale/imported keys
--- from allocating a Portrait holder on recycled raid buttons.
local function CompilePortrait(kind, conf, frameHeight)
  if kind ~= "party" then return { enabled = false } end
  conf = conf or {}
  local mode = Shared.NormalizePortraitMode(conf)
  local override = Num(conf.portraitSizeOverride, Num(conf.portraitSize, 0))
  local autoSize = math.max(16, Num(frameHeight, 40) - 4)
  -- `0` deliberately means automatic sizing. Every positive slider value is
  -- an explicit override and must therefore reach the portrait layout intact.
  local size = override > 0 and math.max(1, override) or autoSize
  local width = Num(conf.portraitWidth, 0)
  local height = Num(conf.portraitHeight, 0)
  local sizeMode = conf.portraitSizeMode
  if sizeMode ~= "UNIFORM" and sizeMode ~= "SEPARATE" then
    -- Legacy Party portraits always let either positive axis override Size.
    sizeMode = (width > 0 or height > 0) and "SEPARATE" or "UNIFORM"
  end
  if sizeMode == "UNIFORM" then
    width, height = size, size
  else
    -- Retain Size as the zero-axis fallback so toggling to independent axes
    -- never changes the visible portrait before either axis is edited.
    width = width > 0 and math.max(8, width) or size
    height = height > 0 and math.max(8, height) or size
  end
  local shape = PORTRAIT_SHAPES[conf.portraitShape] and conf.portraitShape or "SQUARE"
  local borderStyle = Shared.NormalizePortraitBorder(conf.portraitBorderStyle)
  local placement = Shared.NormalizePortraitPlacement(conf.portraitPlacement)
  local point = Shared.NormalizePortraitAnchorPoint(conf.portraitDetachedPoint, "RIGHT")
  local relPoint = Shared.NormalizePortraitAnchorPoint(conf.portraitDetachedTo, "LEFT")
  local overlayAlign = Shared.NormalizePortraitOverlayAlign(conf.portraitOverlayAlign)
  local direction = Shared.NormalizePortraitBorderDirection(conf.portraitBorderDirection)
  local edgeSoftnessLevel = floor((Num(conf.portraitEdgeSoftness, 0) / 2) + 0.5)
  if edgeSoftnessLevel < 0 then edgeSoftnessLevel = 0 elseif edgeSoftnessLevel > 15 then edgeSoftnessLevel = 15 end
  if shape == "BLIZZARD" or borderStyle ~= "NONE" then edgeSoftnessLevel = 0 end
  local portrait = {
    enabled = mode ~= "OFF",
    side = mode == "RIGHT" and "RIGHT" or "LEFT",
    -- Only party reaches this table (raid kinds return early above), so a 3D
    -- value builds at most one native model per party button.
    render = Shared.NormalizePortraitRender(conf.portraitRender),
    -- Party members are never identity-restricted, so the party may keep its
    -- models through instanced combat (player and pet unit frames always do).
    modelInstanceCombat = conf.portraitModelInstanceCombat == true,
    classStyle = Shared.NormalizePortraitClassStyle(conf.portraitClassStyle),
    castSpellIcon = conf.portraitCastSpellIcon == true,
    clickable = conf.portraitClickable == true,
    shape = shape,
    blizzardCorner = conf.portraitBlizzardCorner == true,
    size = size,
    sizeMode = sizeMode,
    width = width,
    height = height,
    x = Num(conf.portraitOffsetX, 0),
    y = Num(conf.portraitOffsetY, 0),
    placement = placement,
    point = point,
    relPoint = relPoint,
    levelOffset = Shared.NormalizePortraitLevelOffset(conf.portraitLevelOffset),
    overlayAlign = overlayAlign,
    alpha = Clamp01(Num(conf.portraitAlpha, 100) / 100, 1),
    edgeSoftnessLevel = edgeSoftnessLevel,
    border = {
      style = borderStyle,
      thickness = math.max(1, Num(conf.portraitBorderThickness, 2)),
      fill = conf.portraitFillBorder == true,
      art = Shared.NormalizePortraitBorderArt(conf.portraitBorderArt),
      direction = direction,
      r = Num(conf.portraitBorderColorR, 1),
      g = Num(conf.portraitBorderColorG, 1),
      b = Num(conf.portraitBorderColorB, 1),
      a = Num(conf.portraitBorderColorA, 1),
    },
    bg = {
      enabled = conf.portraitBgEnabled == true,
      r = Num(conf.portraitBgColorR, 0.05),
      g = Num(conf.portraitBgColorG, 0.05),
      b = Num(conf.portraitBgColorB, 0.05),
      a = Num(conf.portraitBgColorA, 0.85),
      mode = Shared.NormalizePortraitBgColorMode(conf.portraitBgColorMode),
    },
  }
  -- Class and reaction tints follow the unit, so portrait events repaint them.
  portrait.bg.dynamic = portrait.bg.enabled and portrait.bg.mode ~= "CUSTOM"
  local portraitDetails = MSUF.PortraitDetails
  if portraitDetails then portraitDetails.Compile(portrait, conf) end
  Shared.CompilePortraitTexCoords(portrait, conf.portraitZoom, width, height, conf.portraitPanX, conf.portraitPanY)
  Shared.CompilePortraitModel(portrait, conf.portraitZoom, conf.portraitPanX, conf.portraitPanY,
    conf.portraitModelRotation)
  return portrait
end

--- Single writer for every colour-domain power field. CompileSpecUncached and
--- RefreshColorDomain both go through this, so the cheap in-place DIRTY_COLOR
--- lane can never leave a power field stale against a full recompile.
local function FillPowerVisualDomain(power, conf, general, texture, bgTexture, bars)
  local visual = ResolvePowerVisual(conf, general)
  -- The Bars page owns shared power art. Resolve it once in the cached group
  -- spec; an empty/invalid key preserves the scope's effective Health texture.
  -- Runtime power events therefore only consume a finished path.
  bars = bars or ProfileSection("bars")
  local powerTexture = conf.powerBarTexture
  local powerBackground = conf.powerBarBgTexture
  if powerTexture == nil then powerTexture = bars and bars.powerBarTexture end
  if powerBackground == nil then powerBackground = bars and bars.powerBarBgTexture end
  power.texture = ResolveStatusbarTextureKey(powerTexture, texture)
  power.backgroundTexture = ResolveStatusbarTextureKey(powerBackground, bgTexture)
  power.powerTenths = conf.powerTenths
  power.background = CompileBarBackground(conf)
  power.backgroundMatchHealth = visual.backgroundMatchHealth
  power.mode = visual.mode
  power.r, power.g, power.b = visual.r, visual.g, visual.b
  power.lossR, power.lossG, power.lossB = visual.lossR, visual.lossG, visual.lossB
  power.colors, power.manaColor = CompilePowerColorOverrides(power.colors, general)
  CompileBarMaterials(power, conf, general, "power")
  Shared.ResolvePowerFill(power, conf.powerFillDirection, conf.verticalFillBars, conf.reverseFill)
  CompilePowerBorder(power, conf, general)
  return power
end

--- Embed/detach geometry, mirroring the unit compiler. This is deliberately not
--- part of the colour domain: it changes layout, so it only recompiles on the
--- geometry path where the header can re-lay out outside combat.
local function FillPowerGeometry(power, conf, frameWidth)
  power.embed = conf.embedPowerBarIntoHealth ~= false
  power.detached = conf.powerBarDetached == true
  power.detachedX = Num(conf.detachedPowerBarOffsetX, 0)
  power.detachedY = Num(conf.detachedPowerBarOffsetY, -4)
  -- 0 is the group default for "never configured": fall back to the frame width
  -- and leave detachedWidthExplicit nil so nothing treats it as a chosen value.
  local width = Num(conf.detachedPowerBarWidth, 0)
  power.detachedWidthExplicit = width > 0 and width or nil
  power.detachedWidth = width > 0 and width or Num(frameWidth, 80)
  power.detachedHeight = Num(conf.detachedPowerBarHeight, 6)
  power.detachedAnchorMode = "CENTER"
  power.detachedLevel = Layer(conf.detachedPowerBarFrameLevelOffset, 6)
  power.textOnDetached = conf.detachedPowerBarTextOnBar == true
  -- Class Resource sync/anchor and the ROUND/CRYSTAL/ORB shapes are Player-only
  -- on the unit page; group members get the same plain bar every other unit does.
  power.shape = "BAR"
  power.detachedSyncClass = false
  power.detachedAnchorClass = false
  return power
end

local function ReplaceTableContents(dst, src)
  dst = type(dst) == "table" and dst or {}
  wipe(dst)
  if type(src) == "table" then
    for key, value in pairs(src) do
      dst[key] = value
    end
  end
  return dst
end

local function CompileTextSpec(kind, conf, general, baselineOffset, nameTextOptions, sampleCount)
  local format = general and general.nameFormat
  if FontKeyOwned(conf, "nameFormat") and conf.nameFormat ~= nil then format = conf.nameFormat end
  format = format and MSUF.UFText.ResolveNameFormat(format) or nil
  local formatMax
  local nameSide, nameDots = nameTextOptions.nameShortenSide, nameTextOptions.nameShortenDots
  if format == "CUT" or format == "ABBREV_CUT" then
    local ownMax = FontKeyOwned(conf, "nameMaxChars") or FontKeyOwned(conf, "nameFormat")
    local ownSide = FontKeyOwned(conf, "nameClipSide") or FontKeyOwned(conf, "nameFormat")
    local ownDots = FontKeyOwned(conf, "nameNoEllipsis") or FontKeyOwned(conf, "nameFormat")
    formatMax = ownMax and conf.nameMaxChars ~= nil and Num(conf.nameMaxChars, 6) or Num(general.shortenNameMaxChars, 6)
    nameSide = ownSide and conf.nameClipSide ~= nil and conf.nameClipSide or (general.shortenNameClipSide or "LEFT")
    if ownDots and conf.nameNoEllipsis ~= nil then nameDots = conf.nameNoEllipsis ~= true
    else nameDots = general.shortenNameShowDots ~= false end
  elseif not format and nameTextOptions.nameShorten == true and conf._msufLegacyNameAnchorToFrame ~= true then
    -- Shortening switched on before there were name formats: the menu shows it as "Cut to length". The unit frames' clip
    -- window does not fit a group name, which hangs between two points.
    format = "CUT"
  end
  local healthLeft, healthCenter, healthRight = TextSlots(conf)
  local nameRightInset = Num(conf.nameRightInset, 0)
  local rightHealthMode = conf.hpTextReverse == true and healthLeft or healthRight
  local hpX = Num(conf.hpOffsetX, 0)
  local hpY = Num(conf.hpOffsetY, 0) + baselineOffset
  local powerX = Num(conf.powerOffsetX, 0)
  local powerY = Num(conf.powerOffsetY, 0) + baselineOffset
  local hpFontSize = Num(conf.hpFontSize, 10)
  local powerFontSize = Num(conf.powerFontSize, 9)
  return {
    anchorToBars = true,
    nameAnchorToFrame = conf.nameBarEnabled == true or conf._msufLegacyNameAnchorToFrame == true,
    nameLegacyTruncation = conf._msufLegacyNameAnchorToFrame == true,
    nameClassColor = nameTextOptions.nameClassColor == true,
    nameNpcColor = nameTextOptions.nameNpcColor == true,
    nameNpcClassColor = nameTextOptions.nameNpcClassColor == true,
    nameColor = nameTextOptions.nameColor,
    nameAnchor = conf.nameBarEnabled == true and "TOP" or conf.nameAnchor or "LEFT",
    -- The name bar centres the name in its strip: like nameY below, the free
    -- offsets (default X 28 for the LEFT anchor) do not apply to it.
    nameX = conf.nameBarEnabled == true and 0 or Num(conf.nameOffsetX, 0),
    nameY = conf.nameBarEnabled == true and (-math.max(0, NameBarHeight(kind, conf, sampleCount) - Num(conf.nameFontSize,
        12)) / 2 + baselineOffset) or Num(conf.nameOffsetY, 0) + baselineOffset,
    nameRightInset = nameRightInset > 0 and rightHealthMode ~= "NONE" and nameRightInset or nil,
    nameLayer = Layer(conf.nameTextLayer, 5),
    nameFormat = format,
    nameShorten = nameTextOptions.nameShorten == true and format == nil,
    nameShortenMax = formatMax or nameTextOptions.nameShortenMax,
    nameShortenSide = nameSide,
    nameShortenDots = nameDots,
    hideNameOnDeadOffline = nameTextOptions.hideNameOnDeadOffline == true,
    healthColorByHealth = nameTextOptions.healthColorByHealth == true,
    healthColorByClass = nameTextOptions.healthColorByClass == true,
    healthLeft = healthLeft,
    healthCenter = healthCenter,
    healthRight = healthRight,
    healthLeftFontSize = ResolveTextSlotFontSize(conf, nil, "hpTextLeftFontSize", hpFontSize),
    healthCenterFontSize = ResolveTextSlotFontSize(conf, nil, "hpTextCenterFontSize", hpFontSize),
    healthRightFontSize = ResolveTextSlotFontSize(conf, nil, "hpTextRightFontSize", hpFontSize),
    healthLeftCustom = conf.textLeftCustom,
    healthCenterCustom = conf.textCenterCustom,
    healthRightCustom = conf.textRightCustom,
    healthLeftHidePercentSymbol = ResolveTextSlotHidePercentSymbol(conf, general, "hpTextLeftHidePercentSymbol"),
    healthCenterHidePercentSymbol = ResolveTextSlotHidePercentSymbol(conf, general, "hpTextCenterHidePercentSymbol"),
    healthRightHidePercentSymbol = ResolveTextSlotHidePercentSymbol(conf, general, "hpTextRightHidePercentSymbol"),
    healthDelimiter = conf.textDelimiter or " / ",
    healthPercentDecimals = (conf.healthTextDecimals == true or conf.hpTextDecimals == true) and 1 or 0,
    healthShortNumbers = conf.hpFullValueShort ~= false,
    healthAbsorbIcon = conf.hpAbsorbIcon == true,
    healthLeftAbsorbIcon = conf.hpTextLeftAbsorbIcon,
    healthCenterAbsorbIcon = conf.hpTextCenterAbsorbIcon,
    healthRightAbsorbIcon = conf.hpTextRightAbsorbIcon,
    healthReverse = conf.hpTextReverse == true,
    healthLayer = Layer(conf.textLayer, 5),
    healthX = hpX,
    healthY = hpY,
    healthLeftX = hpX + Num(conf.hpTextLeftOffsetX, 0),
    healthLeftY = hpY + Num(conf.hpTextLeftOffsetY, 0),
    healthCenterX = hpX + Num(conf.hpTextCenterOffsetX, 0),
    healthCenterY = hpY + Num(conf.hpTextCenterOffsetY, 0),
    healthRightX = hpX + Num(conf.hpTextRightOffsetX, 0),
    healthRightY = hpY + Num(conf.hpTextRightOffsetY, 0),
    powerLeft = conf.powerTextLeft or "NONE",
    powerCenter = conf.powerTextCenter or "NONE",
    powerRight = conf.powerTextRight or "NONE",
    powerLeftFontSize = ResolveTextSlotFontSize(conf, nil, "powerTextLeftFontSize", powerFontSize),
    powerCenterFontSize = ResolveTextSlotFontSize(conf, nil, "powerTextCenterFontSize", powerFontSize),
    powerRightFontSize = ResolveTextSlotFontSize(conf, nil, "powerTextRightFontSize", powerFontSize),
    powerLeftCustom = conf.powerTextLeftCustom,
    powerCenterCustom = conf.powerTextCenterCustom,
    powerRightCustom = conf.powerTextRightCustom,
    powerLeftHidePercentSymbol = ResolveTextSlotHidePercentSymbol(conf, general, "powerTextLeftHidePercentSymbol"),
    powerCenterHidePercentSymbol = ResolveTextSlotHidePercentSymbol(conf, general, "powerTextCenterHidePercentSymbol"),
    powerRightHidePercentSymbol = ResolveTextSlotHidePercentSymbol(conf, general, "powerTextRightHidePercentSymbol"),
    powerDelimiter = conf.powerTextDelimiter or " / ",
    -- The power text stands on the power bar: a detached bar lifts it at least to its own Layer, or the fill covers it.
    powerLayer = math.max(Layer(conf.powerTextLayer, 2), conf.powerBarDetached == true and Layer(conf.detachedPowerBarFrameLevelOffset, 6) or 0),
    powerLeftX = powerX + Num(conf.powerTextLeftOffsetX, 0),
    powerLeftY = powerY + Num(conf.powerTextLeftOffsetY, 0),
    powerCenterX = powerX + Num(conf.powerTextCenterOffsetX, 0),
    powerCenterY = powerY + Num(conf.powerTextCenterOffsetY, 0),
    powerRightX = powerX + Num(conf.powerTextRightOffsetX, 0),
    powerRightY = powerY + Num(conf.powerTextRightOffsetY, 0),
    powerColorByType = ResolvePowerTextColorByType(general, conf),
    shortNumbers = conf.powerFullValueShort ~= false,
  }
end

local function CompileBorderSpec(kind, conf, general, bars)
  local dispelBorderEnabled = GF.GetHighlightVal and GF.GetHighlightVal(kind, "hlDispelEnabled", conf, general)
  if dispelBorderEnabled == nil then
    dispelBorderEnabled = conf.dispelEnabled == true
  end
  local aggroBorderMode = GF.GetHighlightVal and GF.GetHighlightVal(kind, "hlAggroEnabled", conf, general)
  if aggroBorderMode == nil and GF.GetHighlightVal then
    aggroBorderMode = GF.GetHighlightVal(kind, "aggroOutlineMode", conf, general)
  end
  if aggroBorderMode == nil then
    aggroBorderMode = ScopedValue(conf, general, "aggroOutlineMode", nil)
  end
  local aggroBorderEnabled
  if aggroBorderMode == nil then
    aggroBorderEnabled = conf.aggroEnabled == true
  else
    aggroBorderEnabled = tonumber(aggroBorderMode) == 1 or aggroBorderMode == true
  end
  local highlightThickness = GF.GetHighlightVal and GF.GetHighlightVal(kind, "highlightBorderThickness", conf, general)
  if highlightThickness == nil and GF.GetHighlightVal then
    highlightThickness = GF.GetHighlightVal(kind, "hlAggroSize", conf, general)
  end
  if highlightThickness == nil then
    highlightThickness = ScopedValue(conf, general, "highlightBorderThickness", nil)
      or ScopedValue(conf, general, "hlAggroSize", nil)
  end
  local dispelBorderTrigger = ScopedValue(conf, general, "dispelBorderTrigger", "DISPEL_TYPE")
  local dispelShowOn = ScopedValue(conf, general, "dispelBorderShowOn", "BOTH")
  local prioEnabled, prioOrder = CompileBorderPriority(conf, general)
  bars = bars or ProfileSection("bars")
  local borderThickness = GF.GetBarOutlineThickness and GF.GetBarOutlineThickness(kind, conf, bars)
    or Num(conf.borderSize, 1)
  local borderStrata = NormalizeFrameOutlineStrata(ScopedValue(conf, bars, "barOutlineStrata", nil))
  local borderLayer = Layer(ScopedValue(conf, bars, "barOutlineLayer", nil), 0)
  -- Optional typed outline media, same scope rails as thickness/layer. True
  -- borders use edgeFile geometry; textures use the historic stretched edges.
  local borderTextureMode, borderTextureKeyResolved, borderTexture
  local borderTextureKey = ScopedValue(conf, bars, "barOutlineTexture", nil)
  local styles = MSUF.BorderStyles or MSUF.Require("MSUF_BorderStyles", CONFIG_FILE)
  if type(borderTextureKey) == "string" and borderTextureKey ~= "" then
    borderTextureMode, borderTextureKeyResolved, borderTexture = styles.ResolveFrame(borderTextureKey)
  end
  return {
    enabled = conf.borderEnabled ~= false,
    thickness = borderThickness,
    textureKey = borderTextureKeyResolved,
    texture = borderTexture,
    textureMode = borderTextureMode,
    textureInside = borderTextureMode == styles.FRAME_BORDER and ScopedValue(conf, bars, "barOutlineInside", false) == true,
    layer = borderLayer,
    strata = borderStrata,
    r = Num(ScopedValue(conf, general, "barOutlineColorR", conf.borderR or general and general.barBorderR), 0),
    g = Num(ScopedValue(conf, general, "barOutlineColorG", conf.borderG or general and general.barBorderG), 0),
    b = Num(ScopedValue(conf, general, "barOutlineColorB", conf.borderB or general and general.barBorderB), 0),
    a = Num(ScopedValue(conf, general, "barOutlineColorA", conf.borderA or general and general.barBorderA), 1),
    classColor = ScopedValue(conf, bars, "barOutlineClassColor", false) == true,
    highlightThickness = Num(highlightThickness, borderThickness),
    aggro = aggroBorderEnabled == true,
    aggroMode = ScopedValue(conf, general, "aggroMode", "ALL"),
    aggroR = Num(general.hlAggroColorR or general.aggroBorderColorR or general.aggroBorderR, 1.00),
    aggroG = Num(general.hlAggroColorG or general.aggroBorderColorG or general.aggroBorderG, 0.55),
    aggroB = Num(general.hlAggroColorB or general.aggroBorderColorB or general.aggroBorderB, 0.00),
    purgeR = Num(general.hlPurgeColorR or general.purgeBorderColorR, 1.00),
    purgeG = Num(general.hlPurgeColorG or general.purgeBorderColorG, 0.85),
    purgeB = Num(general.hlPurgeColorB or general.purgeBorderColorB, 0.00),
    dispel = dispelBorderEnabled == true,
    dispelTrigger = NormalizeDispelDetectTrigger(dispelBorderTrigger),
    dispelShowOn = (dispelShowOn == "FRIENDLY" or dispelShowOn == "ENEMY") and dispelShowOn or "BOTH",
    prioEnabled = prioEnabled,
    prioOrder = prioOrder,
  }
end

local compiledSpecCache = GF._compiledSpec or {}
GF._compiledSpec = compiledSpecCache
GF._compiledSpecSerial = GF._compiledSpecSerial or 1
local compiledSpecKey = GF._compiledSpecKey or {}
GF._compiledSpecKey = compiledSpecKey
local compiledSpecSerialByKind = GF._compiledSpecSerialByKind or {}
GF._compiledSpecSerialByKind = compiledSpecSerialByKind
local compiledSpecSettingsGenByKind = GF._compiledSpecSettingsGenByKind or {}
GF._compiledSpecSettingsGenByKind = compiledSpecSettingsGenByKind
local compiledSpecSettingsGenAll = GF._compiledSpecSettingsGenAll or 1
GF._compiledSpecSettingsGenAll = compiledSpecSettingsGenAll
GF._compiledSpecRevision = GF._compiledSpecRevision or 1
local compiledSpecRevisionByKind = GF._compiledSpecRevisionByKind or {}
GF._compiledSpecRevisionByKind = compiledSpecRevisionByKind
local specDomainSerials = GF._compiledSpecDomainSerials or {}
GF._compiledSpecDomainSerials = specDomainSerials

local function NextSpecDomainRevision(key)
  local revision = (tonumber(specDomainSerials[key]) or 0) + 1
  specDomainSerials[key] = revision
  return revision
end

local function BumpCompiledSpecRevision(kind)
  GF._compiledSpecRevision = (GF._compiledSpecRevision or 1) + 1
  if kind then
    compiledSpecRevisionByKind[kind] = (compiledSpecRevisionByKind[kind] or 1) + 1
  end
end

--- `draft`: the general settings of a profile that is not applied; nil reads the active one.
local function ResolveFontDomain(kind, conf, draft)
  local font = GF.ResolveFontPath and GF.ResolveFontPath(kind, conf, draft) or "Fonts\\FRIZQT__.TTF"
  local fontFlags = GF.ResolveFontFlags and GF.ResolveFontFlags(kind, conf, draft) or "OUTLINE"
  local tr, tg, tb = 1, 1, 1
  if GF.ResolveFontColor then
    tr, tg, tb = GF.ResolveFontColor(kind, conf, draft)
  end
  local textAlpha = GF.ResolveFontTextAlpha and GF.ResolveFontTextAlpha(kind, conf, draft) or 1
  local baselineOffset = GF.ResolveFontBaselineOffset and GF.ResolveFontBaselineOffset(kind, conf, draft) or 0
  local fontShadow, fontShadowAlpha, fontShadowX, fontShadowY = true, 1, 1, -1
  if GF.ResolveFontShadow then
    fontShadow, fontShadowAlpha, fontShadowX, fontShadowY = GF.ResolveFontShadow(kind, conf, draft)
  end
  return font, fontFlags, tr, tg, tb, textAlpha, baselineOffset, fontShadow, fontShadowAlpha, fontShadowX, fontShadowY
end

--- `sampleCount`: compile for a sample of that many members instead of the live group.
local function CompileSpecUncached(kind, frame, unit, conf, sampleCount, draft, profile)
  kind = kind or "party"
  if not conf then
    if GF.EnsureDB then
      GF.EnsureDB()
    end
    conf = GF.GetConf and GF.GetConf(kind) or {}
  end
  unit = unit or (frame and frame.MSUFUnitKey)

  local w, h, _, frameScale = 80, 32
  if GF.GetScaledFrameMetrics then
    w, h, _, frameScale = GF.GetScaledFrameMetrics(kind, sampleCount, sampleCount ~= nil, conf)
  else
    w, h = Num(conf.width, w), Num(conf.height, h)
  end

  local role = GetRole(unit)
  local powerHeight = EffectivePowerHeight(kind, unit, role, conf, sampleCount)
  local texture = ResolveTexture(GF.ResolveBarTexture, kind, conf, draft)
  local bgTexture = ResolveTexture(GF.ResolveBarBgTexture, kind, conf, draft)
  local font, fontFlags, tr, tg, tb, textAlpha, baselineOffset, fontShadow, fontShadowAlpha, fontShadowX, fontShadowY = ResolveFontDomain(kind, conf, draft)

  local general = draft or GeneralDB() or {}
  local bars = profile and (profile.bars or {}) or nil
  local healthVisual = ResolveHealthVisual(conf, nil, draft)
  local nameTextOptions = ResolveNameTextOptions(kind, conf, draft, profile)
  if type(nameTextOptions.nameColor) == "table" then
    nameTextOptions.nameColor.a = textAlpha
  end
  local textSpec = CompileTextSpec(kind, conf, general, baselineOffset, nameTextOptions, sampleCount)
  local status = CompileStatus(kind, conf, sampleCount, general)
  local group = CompileGroupVisuals(kind, conf, sampleCount, general)
  local alpha = Shared.CompileAlpha({}, conf, true)
  local portrait = CompilePortrait(kind, conf, h)
  local nameFontSize = Num(conf.nameFontSize, 12)

  return {
    _msufGFCompileSerial = GF._compiledSpecSerial or 1,
    _msufGFSampleCount = sampleCount,
    _msufGFFrameScale = frameScale,
    _msufTextLayoutRevision = NextSpecDomainRevision("_msufTextLayoutRevision"),
    _msufTextColorRevision = NextSpecDomainRevision("_msufTextColorRevision"),
    _msufPowerVisualRevision = NextSpecDomainRevision("_msufPowerVisualRevision"),
    _msufBorderVisualRevision = NextSpecDomainRevision("_msufBorderVisualRevision"),
    scope = "group",
    key = "gf_" .. kind,
    unit = unit,
    groupKind = kind,
    width = w,
    height = h,
    texture = texture,
    backgroundTexture = bgTexture,
    backgroundAlpha = GroupBackgroundAlpha(conf),
    font = font,
    fontFlags = fontFlags,
    fontSize = nameFontSize,
    nameFontSize = nameFontSize,
    healthFontSize = Num(conf.hpFontSize, 10),
    powerFontSize = Num(conf.powerFontSize, 9),
    fontShadow = fontShadow == true,
    fontShadowAlpha = fontShadowAlpha,
    fontShadowX = fontShadowX,
    fontShadowY = fontShadowY,
    textColor = { r = tr or 1, g = tg or 1, b = tb or 1, a = textAlpha },
    showName = conf.showName ~= false,
    showHealthText = conf.showHPText ~= false,
    showPowerText = IsPowerTextEnabled(kind, conf),
    -- Loss, heal and edge style with the legacy fill switches as fallback, and the
    -- style colours (MSUF_UF_Elements_LossFx.lua).
    health = MSUF.UFBarTextCommon.ResolveHealthChange(conf, CompileBarMaterials({
      topInset = group.nameBarEnabled and group.nameBarHeight or 0,
      mode = healthVisual.mode,
      gradientPreset = healthVisual.gradientPreset,
      r = healthVisual.r,
      g = healthVisual.g,
      b = healthVisual.b,
      gradientLowR = healthVisual.gradientLowR,
      gradientLowG = healthVisual.gradientLowG,
      gradientLowB = healthVisual.gradientLowB,
      gradientMidR = healthVisual.gradientMidR,
      gradientMidG = healthVisual.gradientMidG,
      gradientMidB = healthVisual.gradientMidB,
      gradientHighR = healthVisual.gradientHighR,
      gradientHighG = healthVisual.gradientHighG,
      gradientHighB = healthVisual.gradientHighB,
      lossR = healthVisual.lossR,
      lossG = healthVisual.lossG,
      lossB = healthVisual.lossB,
      texture = texture,
      backgroundTexture = bgTexture,
      background = CompileBarBackground(conf),
      backgroundFillMode = healthVisual.backgroundFillMode,
      backgroundColorMode = healthVisual.backgroundColorMode,
      backgroundMatchHealth = healthVisual.backgroundMatchHealth == true,
      backgroundClassColor = healthVisual.backgroundClassColor == true,
      npcClassColorBar = healthVisual.npcClassColorBar == true,
      reverse = conf.reverseFill == true,
      vertical = conf.verticalFillBars == true,
      healthTenths = conf.healthTenths,
    }, conf, general, "health"), general),
    power = FillPowerGeometry(FillPowerVisualDomain({
      enabled = powerHeight > 0,
      height = powerHeight,
      chunked = conf.powerChunkedFill == true,
      smooth = conf.powerSmoothFill == true and conf.powerChunkedFill ~= true,
    }, conf, general, texture, bgTexture, bars), conf, w),
    text = textSpec,
    tempMaxHealth = CompileTempMaxHealth(kind, conf, texture, general),
    prediction = CompilePrediction(kind, conf, texture, nil, general),
    dispel = { r = 0.25, g = 0.75, b = 1, a = 1 },
    status = status,
    border = CompileBorderSpec(kind, conf, general, bars),
    alpha = alpha,
    portrait = portrait,
    auras = CompileCoreAuras(kind, conf, sampleCount),
    group = group,
    groupLayout = {
      clickCastEnabled = conf.clickCastEnabled ~= false,
      hideInClientScene = conf.hideInClientScene ~= false,
      hideInHousing = conf.hideInHousing == true,
    },
    cornerIndicators = GF.CompileCornerIndicators and GF.CompileCornerIndicators(conf, kind, sampleCount, general)
      or { enabled = false },
    dispelSymbol = CompileDispelSymbol(conf),
    spellIndicators = GF.CompileSpellIndicators and GF.CompileSpellIndicators(conf, kind, sampleCount) or { enabled = false, items = {} },
  }
end

local function BumpSpecDomain(base, key)
  base[key] = NextSpecDomainRevision(key)
  return base[key]
end

local function RefreshFontDomain(kind, base, conf)
  local font, fontFlags, tr, tg, tb, textAlpha, baselineOffset, fontShadow, fontShadowAlpha, fontShadowX, fontShadowY = ResolveFontDomain(kind)
  local general = GeneralDB() or {}
  local nameTextOptions = ResolveNameTextOptions(kind, conf)
  if type(nameTextOptions.nameColor) == "table" then
    nameTextOptions.nameColor.a = textAlpha
  end

  local nameFontSize = Num(conf.nameFontSize, 12)
  base.font = font
  base.fontFlags = fontFlags
  base.fontSize = nameFontSize
  base.nameFontSize = nameFontSize
  base.healthFontSize = Num(conf.hpFontSize, 10)
  base.powerFontSize = Num(conf.powerFontSize, 9)
  base.fontShadow = fontShadow == true
  base.fontShadowAlpha = fontShadowAlpha
  base.fontShadowX = fontShadowX
  base.fontShadowY = fontShadowY
  base.textColor = ReplaceTableContents(base.textColor, { r = tr or 1, g = tg or 1, b = tb or 1, a = textAlpha })
  base.showName = conf.showName ~= false
  base.showHealthText = conf.showHPText ~= false
  base.showPowerText = IsPowerTextEnabled(kind, conf)
  local sampleCount = base._msufGFSampleCount
  base.text = ReplaceTableContents(base.text, CompileTextSpec(kind, conf, general, baselineOffset, nameTextOptions, sampleCount))
  -- RaidGroupIndicator is part of the font apply mask, but its font size lives
  -- below status instead of the regular text domain. Keep the shared compiled
  -- table in place so existing frame specs and the menu preview see the new
  -- value without invalidating/recompiling the full group spec on slider drag.
  local resize = conf.autoScaleIndicatorsOnResize == true and GF.GetResizeScale(conf, kind, sampleCount) or 1
  local raidGroup = base.status and base.status.raidGroup
  if raidGroup then raidGroup.size = math.max(1, floor(Num(conf.groupNumberSize, 10) * resize + .5)) end
  local levelText = base.status and base.status.level
  if levelText then levelText.size = math.max(1, floor(Num(conf.levelTextSize, 10) * resize + .5)) end
  local threatText = base.status and base.status.threat
  if threatText then threatText.size = math.max(1, floor(Num(conf.threatTextSize, 9) * resize + .5)) end
  BumpSpecDomain(base, "_msufTextLayoutRevision")
  BumpSpecDomain(base, "_msufTextColorRevision")
end

local function RefreshColorDomain(kind, base, conf)
  local general = GeneralDB() or {}
  local texture = ResolveTexture(GF.ResolveBarTexture, kind)
  local backgroundTexture = ResolveTexture(GF.ResolveBarBgTexture, kind)
  base.texture = texture
  base.backgroundTexture = backgroundTexture
  base.backgroundAlpha = GroupBackgroundAlpha(conf)
  local health = ResolveHealthVisual(conf, base.health)
  base.health = health
  health.topInset = conf.nameBarEnabled == true and math.min(Num(conf.nameBarHeight, 14), math.max(1, base.height - 5)) or 0
  health.texture = texture
  health.backgroundTexture = backgroundTexture
  health.vertical, health.reverse = conf.verticalFillBars == true, conf.reverseFill == true
  health.healthTenths = conf.healthTenths
  health.background = CompileBarBackground(conf)
  CompileBarMaterials(health, conf, general, "health")
  MSUF.UFBarTextCommon.ResolveHealthChange(conf, health, general)

  local power = base.power or {}
  base.power = power
  FillPowerVisualDomain(power, conf, general, texture, backgroundTexture)

  local tr, tg, tb = 1, 1, 1
  if GF.ResolveFontColor then
    tr, tg, tb = GF.ResolveFontColor(kind)
  end
  local textAlpha = GF.ResolveFontTextAlpha and GF.ResolveFontTextAlpha(kind) or 1
  base.textColor = ReplaceTableContents(base.textColor, { r = tr or 1, g = tg or 1, b = tb or 1, a = textAlpha })
  -- The level difficulty palette is a Colors-page setting, so it has to follow
  -- the in-place color refresh instead of waiting for a full recompile.
  local levelText = base.status and base.status.level
  if levelText and levelText.difficultyColor == true then
    levelText.difficultyColors = Shared.ResolveLevelDifficultyColors(general)
  end
  local text = base.text or {}
  base.text = text
  local oldHealthColorByHealth = text.healthColorByHealth == true
  local oldHealthColorByClass = text.healthColorByClass == true
  local oldPowerColorByType = text.powerColorByType == true
  local nameTextOptions = ResolveNameTextOptions(kind, conf)
  if type(nameTextOptions.nameColor) == "table" then
    nameTextOptions.nameColor.a = textAlpha
  end
  text.nameClassColor = nameTextOptions.nameClassColor == true
  text.nameNpcColor = nameTextOptions.nameNpcColor == true
  text.nameNpcClassColor = nameTextOptions.nameNpcClassColor == true
  text.nameColor = nameTextOptions.nameColor
  text.healthColorByHealth = nameTextOptions.healthColorByHealth == true
  text.healthColorByClass = nameTextOptions.healthColorByClass == true
  text.powerColorByType = ResolvePowerTextColorByType(general, conf)
  if oldHealthColorByHealth ~= (text.healthColorByHealth == true)
    or oldHealthColorByClass ~= (text.healthColorByClass == true)
    or oldPowerColorByType ~= (text.powerColorByType == true) then
    BumpSpecDomain(base, "_msufTextLayoutRevision")
  end

  base.tempMaxHealth = ReplaceTableContents(base.tempMaxHealth, CompileTempMaxHealth(kind, conf, texture))
  base.prediction = CompilePrediction(kind, conf, texture, base.prediction)
  base.border = ReplaceTableContents(base.border, CompileBorderSpec(kind, conf, general))
  base.alpha = Shared.CompileAlpha(base.alpha and wipe(base.alpha) or {}, conf, true)

  local group = base.group or {}
  base.group = group
  FillGroupColors(group, conf, general)

  if GF.CompileCornerIndicators then
    base.cornerIndicators = ReplaceTableContents(base.cornerIndicators, GF.CompileCornerIndicators(conf, kind, base._msufGFSampleCount))
  end
  base.dispelSymbol = CompileDispelSymbol(conf, base.dispelSymbol)
  BumpSpecDomain(base, "_msufTextColorRevision")
  BumpSpecDomain(base, "_msufPowerVisualRevision")
  BumpSpecDomain(base, "_msufBorderVisualRevision")
end

local function RefreshBorderDomain(kind, base, conf)
  local general = GeneralDB() or {}
  base.border = ReplaceTableContents(base.border, CompileBorderSpec(kind, conf, general))
  -- The power bar border takes the outline colour too (CompilePowerBorder).
  if base.power then
    CompilePowerBorder(base.power, conf, general)
    BumpSpecDomain(base, "_msufPowerVisualRevision")
  end
  BumpSpecDomain(base, "_msufBorderVisualRevision")
end

local function RefreshAggroDomain(kind, base, conf)
  local general = GeneralDB() or {}
  base.border = ReplaceTableContents(base.border, CompileBorderSpec(kind, conf, general))
  if GF.CompileCornerIndicators then
    base.cornerIndicators = ReplaceTableContents(base.cornerIndicators, GF.CompileCornerIndicators(conf, kind, base._msufGFSampleCount))
  end
  BumpSpecDomain(base, "_msufBorderVisualRevision")
end

-- The base spec an on-screen sample uses while its group size compiles differently from the live one, by live base.
local sampleBases = setmetatable({}, { __mode = "k" })

local function DomainMaskHas(mask, flag)
  mask = tonumber(mask) or 0
  flag = tonumber(flag) or 0
  return flag > 0 and mask % (flag * 2) >= flag
end

--- Refresh targeted visual values in-place. Callers keep the compiled base and
--- per-frame specs instead of dropping the cache; UF.ApplySpec validates the
--- dynamic event routes after applying the selected element owners.
function GF.RefreshCompiledSpecDomains(kind, mask)
  if type(mask) ~= "number" then return false end
  local font = DomainMaskHas(mask, GF.DIRTY_FONT)
  local color = DomainMaskHas(mask, GF.DIRTY_COLOR)
  local border = DomainMaskHas(mask, GF.DIRTY_BORDER)
  local aggro = DomainMaskHas(mask, GF.DIRTY_AGGRO)
  if not (font or color or border or aggro) then return false end

  local remainder = mask
  if font then remainder = remainder - GF.DIRTY_FONT end
  if color then remainder = remainder - GF.DIRTY_COLOR end
  if border then remainder = remainder - GF.DIRTY_BORDER end
  if aggro then remainder = remainder - GF.DIRTY_AGGRO end
  if remainder ~= 0 then return false end

  local function RefreshOne(refreshKind, base)
    if not base then return end
    local conf = base._msufGFConf or (GF.GetConf and GF.GetConf(refreshKind)) or {}
    base._msufGFConf = conf
    if font then RefreshFontDomain(refreshKind, base, conf) end
    if color then
      RefreshColorDomain(refreshKind, base, conf)
    elseif aggro then
      RefreshAggroDomain(refreshKind, base, conf)
    elseif border then
      RefreshBorderDomain(refreshKind, base, conf)
    end
    GF.RefreshFrameOverlayScope(base)
    RefreshOne(refreshKind, sampleBases[base])
  end

  local function RefreshLive(refreshKind)
    -- A live header keeps its base in step with the roster. One left behind by a former group is compiled anew.
    local header = GF.headers[refreshKind == "party" and "party" or "raid"]
    if not (header and header._msufGFKind == refreshKind) then GF.DropOutgrownSpec(refreshKind) end
    RefreshOne(refreshKind, compiledSpecCache[refreshKind])
  end

  if kind then
    RefreshLive(kind)
  else
    for refreshKind in pairs(compiledSpecCache) do RefreshLive(refreshKind) end
  end
  return true
end

function GF.InvalidateCompiledSpecs(kind)
  BumpCompiledSpecRevision(kind)
  if kind then
    compiledSpecSettingsGenByKind[kind] = (compiledSpecSettingsGenByKind[kind] or 1) + 1
  else
    compiledSpecSettingsGenAll = compiledSpecSettingsGenAll + 1
    GF._compiledSpecSettingsGenAll = compiledSpecSettingsGenAll
  end
  if kind then
    compiledSpecCache[kind] = nil
  else
    wipe(compiledSpecCache)
  end
end

function GF.GetCompiledSpecRevision(kind)
  kind = kind or "party"
  local base = compiledSpecCache[kind]
  return tostring(GF._compiledSpecRevision or 1)
    .. ":" .. tostring(compiledSpecRevisionByKind[kind] or 1)
    .. ":" .. tostring(GF._compiledSpecSerial or 1)
    .. ":" .. tostring(compiledSpecSerialByKind[kind] or 1)
    .. ":" .. tostring(base and base._msufTextLayoutRevision or 0)
    .. ":" .. tostring(base and base._msufTextColorRevision or 0)
    .. ":" .. tostring(base and base._msufPowerVisualRevision or 0)
    .. ":" .. tostring(base and base._msufBorderVisualRevision or 0)
end

local function CompiledSpecSettingsToken(kind)
  return tostring(compiledSpecSettingsGenAll) .. ":" .. tostring(compiledSpecSettingsGenByKind[kind] or 1)
end

local function CompiledSpecContentKey(kind, base)
  local auras = base and base.auras
  local status = base and base.status
  return table.concat({
    tostring(kind or ""),
    tostring(base and base.width or ""),
    tostring(base and base.height or ""),
    tostring(auras and auras.dynamicScaleValue or 1),
    tostring(status and status.runtimePVP == true and 1 or 0),
    CompiledSpecSettingsToken(kind),
  }, "|")
end

local function StampCompiledSpec(kind, base)
  if not (kind and base) then
    return
  end
  local key = CompiledSpecContentKey(kind, base)
  if compiledSpecKey[kind] ~= key then
    compiledSpecKey[kind] = key
    GF._compiledSpecSerial = (GF._compiledSpecSerial or 1) + 1
    compiledSpecSerialByKind[kind] = GF._compiledSpecSerial
  end
  base._msufGFCompileSerial = compiledSpecSerialByKind[kind] or GF._compiledSpecSerial or 1
end

--- The live base itself while the live group is in the size step of a sample of `count` members.
local function SampleBase(kind, live, conf, count)
  -- Party samples beside the live raid inherit the raid's scale and aura size.
  if kind == "party" and GF.WantsLiveGroupHeader(kind) then return live end
  local w, h, _, scale = GF.GetScaledFrameMetrics(kind, count, true)
  local rosterStep = DynamicAuraScale(conf.auras, count)
  if live.width == w and live.height == h and live._msufGFFrameScale == scale
    and live.auras.rosterStep == rosterStep then
    return live
  end
  local sample = sampleBases[live]
  if not sample or sample.width ~= w or sample.height ~= h or sample._msufGFFrameScale ~= scale
    or sample.auras.rosterStep ~= rosterStep then
    sample = CompileSpecUncached(kind, nil, nil, conf, count)
    GF._compiledSpecSerial = GF._compiledSpecSerial + 1
    sample._msufGFCompileSerial, sample._msufGFConf = GF._compiledSpecSerial, conf
    sampleBases[live] = sample
  end
  return sample
end

--- Changes whenever a sample of `count` members needs its settings applied again, also if its frames keep their size.
function GF.GetSampleSizeStep(kind, count)
  if kind == "party" and GF.WantsLiveGroupHeader(kind) then count = nil end
  return GF.ResolveFrameScale(kind, count) .. ":" .. DynamicAuraScale(GF.GetConf(kind).auras, count)
end

--- The base spec of the on-screen samples of `kind` while `count` of them show.
function GF.GetSampleBaseSpec(kind, count)
  local live = GF.CompileSpec(kind)
  return SampleBase(kind, live, live._msufGFConf, count)
end

local function PatchFrameSpec(base, kind, frame, unit, conf, choice)
  local metrics = frame._msufGFOverlayMetrics
  if not metrics then metrics = {} frame._msufGFOverlayMetrics = metrics end
  metrics.base, metrics.conf = base, conf
  metrics.preview = frame._msufGFIsPreviewFrame == true
  local shell = frame._msufSecureShell or frame
  local previewCount = (frame._msufGFIsPreviewFrame or shell._msufGFIsPreviewFrame) and GF.GetActivePreviewCount
    and GF.GetActivePreviewCount(kind, frame) or nil
  local priority, sample = shell._msufGFPriorityFrame
  if not priority then
    local scene = frame._msufPreviewScene
    if scene then
      priority, sample = scene.priorityAppearance, scene.priorityChoice
    else
      local header = shell.GetParent and shell:GetParent()
      priority = header and header._msufGFPriorityHeader
    end
  end
  metrics.priority = priority and (sample or GF.GetPriorityConf()) or nil
  if metrics.priority and GF.GetPriorityFrameMetrics then
    metrics.width, metrics.height = GF.GetPriorityFrameMetrics(kind)
  elseif choice and frame._msufGFPreviewWidth then
    metrics.width, metrics.height = frame._msufGFPreviewWidth, frame._msufGFPreviewHeight
  elseif previewCount and not frame._msufPreviewScope and frame._msufGFPreviewWidth then
    -- The on-screen grid has already resolved scaling, tier overrides and pixel rounding for the whole sample.
    metrics.width, metrics.height = frame._msufGFPreviewWidth, frame._msufGFPreviewHeight
    base = SampleBase(kind, base, conf, previewCount)
    metrics.base = base
  elseif previewCount and GF.GetLayoutTier and GF.GetLayoutTier(kind, previewCount) then
    metrics.width, metrics.height = GF.GetScaledFrameMetrics(kind, previewCount)
  else
    metrics.width, metrics.height = base.width, base.height
  end
  local spec = GF.ComputeFrameOverlay(kind, unit, metrics)
  frame._msufGFSpec, frame._msufGFSpecBase = spec, base
  return spec
end

--- Main compile entry. It turns the current GF config plus frame/unit context
--- into a generic unit-frame spec for the shared UF engine.
function GF.CompileSpec(kind, frame, unit, scene)
  if scene and scene.choiceSpec then
    return PatchFrameSpec(scene.choiceSpec, kind, frame, unit, scene.choiceConf, true)
  end
  kind = kind or "party"
  local base = compiledSpecCache[kind]
  local conf = base and base._msufGFConf
  if not base then
    if GF.EnsureDB then
      GF.EnsureDB()
    end
    conf = GF.GetConf and GF.GetConf(kind) or {}
    base = CompileSpecUncached(kind, nil, nil, conf)
    StampCompiledSpec(kind, base)
    base._msufGFConf = conf
    compiledSpecCache[kind] = base
  elseif not conf then
    if GF.EnsureDB then
      GF.EnsureDB()
    end
    conf = GF.GetConf and GF.GetConf(kind) or {}
    base._msufGFConf = conf
  end
  unit = unit or (frame and frame.MSUFUnitKey)
  if frame then
    return PatchFrameSpec(base, kind, frame, unit, conf)
  end
  return base
end

--- True when the roster crossed a Scale Icons for Large Groups step since kind's base was compiled.
function GF.DynamicAuraScaleStale(kind)
  local base = compiledSpecCache[kind]
  return base ~= nil and base.auras.rosterStep ~= DynamicAuraScale(base._msufGFConf.auras)
end

--- Drop kind's base when the live roster is in another size step than the one it was compiled for. A preview compiles
--- this base too, also outside the group, so its own size decides, not the size a live header last had.
function GF.DropOutgrownSpec(kind)
  local base = compiledSpecCache[kind]
  if not base then return end
  local w, h, _, scale = GF.GetScaledFrameMetrics(kind)
  if base.width ~= w or base.height ~= h or base._msufGFFrameScale ~= scale or GF.DynamicAuraScaleStale(kind) then
    GF.InvalidateCompiledSpecs(kind)
  end
end

--- The base spec of kind compiled now from conf, uncached (the menu's picture of a profile that is not applied).
function GF.CompileSpecFromConf(kind, conf, sampleCount, draft, profile)
  return CompileSpecUncached(kind, nil, nil, conf, sampleCount, draft, profile)
end

function GF.GetCompiledSpec(kind, frame, unit)
  return GF.CompileSpec(kind, frame, unit)
end
