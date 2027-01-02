local _, MSUF = ...

local ExportPublic = MSUF.ExportPublic
local CONFIG_FILE = "UnitFrames/Engine/MSUF_UF_Config.lua"

--- UnitFrames/Engine/MSUF_UF_Config.lua
---
--- Cold config compiler for unit frames. It reads MSUF_DB, resolves legacy
--- aliases/defaults, and produces per-unit specs consumed by Factory, Core, and
--- hot Dispatch code. Keep DB walking and schema interpretation here; runtime
--- event handlers should read compiled frame.MSUFSpec fields instead.

local UF = MSUF.UF
UF.Config = UF.Config or {}
local Config = UF.Config
local Shared = UF.Shared

local type = type
local tonumber = tonumber
local tostring = tostring
local pairs = pairs
local byte, sub = string.byte, string.sub
local max, min, abs, floor = math.max, math.min, math.abs, math.floor
local InCombatLockdown = InCombatLockdown
local wipe = wipe or table.wipe
local Clamp01 = UF.Clamp01
local Number = UF.NumberWithFallback
local NormalizeDispelDetectTrigger = UF.NormalizeDispelDetectTrigger
local NormalizeDispelOverlayTrigger = UF.NormalizeDispelOverlayTrigger
local NormalizeDispelOverlayStyle = UF.NormalizeDispelOverlayStyle
local NormalizeRangeFadeLayerMode = UF.NormalizeRangeFadeLayerMode
local NormalizeAbsorbTestScope = UF.NormalizeAbsorbTestScope
local AbsorbTextureTestEnabledForScope = UF.AbsorbTextureTestEnabledForScope
local ScopedValue = UF.ConfigScopedValue
local FontKeyOwned = UF.FontKeyOwned
local CompileBorderPriority = UF.CompileBorderPriority
local CompileBarMaterials = UF.CompileBarMaterials
local FillPredictionColors = UF.FillPredictionColors

local WHITE = "Interface\\Buttons\\WHITE8x8"
local DEFAULT_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local CDM_WIDTH_FRAMES = {
  cooldown = "EssentialCooldownViewer",
  utility = "UtilityCooldownViewer",
  tracked_buffs = "BuffIconCooldownViewer",
}
local COOLDOWN_VIEWER_FRAMES = {
  EssentialCooldownViewer = true,
  UtilityCooldownViewer = true,
  BuffIconCooldownViewer = true,
}
local LEGACY_UNIT_NAME_ANCHORS = {
  LEFT = "TOPLEFT",
  CENTER = "TOP",
  RIGHT = "TOPRIGHT",
}
local function NormalizeUnitNameAnchor(value)
  value = tostring(value or "TOPLEFT"):upper()
  return LEGACY_UNIT_NAME_ANCHORS[value] or value
end
local ECV_ANCHORS = {
  player = { "RIGHT", "LEFT", -20, 0 },
  target = { "LEFT", "RIGHT", 20, 0 },
  focus = { "TOP", "LEFT", 0, 0 },
  targettarget = { "TOP", "RIGHT", 0, -40 },
  focustarget = { "TOP", "RIGHT", 0, 40 },
}


local DEFAULTS = {
  player = { width = 275, height = 40, x = -256, y = -180, showName = false, showPower = true },
  target = { width = 275, height = 40, x = 320, y = -180, showName = true, showPower = true },
  focus = { width = 180, height = 30, x = -260, y = -300, showName = true, showPower = false },
  targettarget = { width = 180, height = 30, x = 220, y = -300, showName = false, showPower = false },
  focustarget = { width = 180, height = 30, x = 260, y = 180, showName = true, showPower = false },
  pettarget = { width = 180, height = 30, x = -275, y = -290, showName = true, showPower = false },
  pet = { width = 220, height = 30, x = -275, y = -250, showName = true, showPower = true },
  boss = { width = 180, height = 30, x = 500, y = 180, showName = true, showPower = false },
  arena = { width = 180, height = 30, x = 360, y = -40, showName = true, showPower = true },
}

-- Explicit popup choices translate the whole global layout around its main
-- row. Legacy CDM/per-unit coordinates keep their original edge rules.
local ECV_POSITION_RULES = {}
for key in pairs(DEFAULTS) do ECV_POSITION_RULES[key] = { "CENTER", "CENTER", 0, 0 } end
local ECV_TOP_EDGES = { player = { "TOPRIGHT", "TOPLEFT", -20, 0 }, target = { "TOPLEFT", "TOPRIGHT", 20, 0 } }
local function CooldownRowEdge(general, selected)
  if selected == "CENTER" then return 0 end
  local db = Config.GetDB()
  local player, target = db.player or {}, db.target or {}
  local playerHalf = Number(player.height or player.frameHeight, 40) / 2
  local targetHalf = Number(target.height or target.frameHeight, 40) / 2
  local playerY = Number(general.cooldownAnchorLayoutPlayerY, 0)
  local targetY = Number(general.cooldownAnchorLayoutTargetY, 0)
  if selected == "TOP" then return 8 - min(playerY - playerHalf, targetY - targetHalf) end
  return -8 - max(playerY + playerHalf, targetY + targetHalf)
end
function Config.CooldownAnchorRule(key, conf, general)
  local selected = general and general.cooldownAnchorPosition
  local named = conf and conf.anchorFrameName
  -- Opt-in layouts follow the first cooldown row, independent of how many
  -- additional rows the viewer currently needs for this class/spec.
  if named == "EssentialCooldownViewer" and conf.cooldownAnchorFrameTop == true then
    return ECV_TOP_EDGES[key] or ECV_ANCHORS[key]
  end
  local target = conf and conf.anchorToUnitframe
  local followsGlobal = not named or named == ""
  followsGlobal = followsGlobal and (not target or target == "" or target == "GLOBAL" or target == "global" or target == "FREE")
  if followsGlobal and general and general.anchorToCooldown == true
      and (selected == "TOP" or selected == "CENTER" or selected == "BOTTOM") then
    local rule = ECV_POSITION_RULES[key]
    if rule then
      rule[2] = selected
      rule[4] = -Number(general.cooldownAnchorLayoutY, -180) + CooldownRowEdge(general, selected)
      return rule
    end
  end
  return ECV_ANCHORS[key]
end

local POWER_KEYS = {
  player = "showPlayerPowerBar",
  target = "showTargetPowerBar",
  focus = "showFocusPowerBar",
  boss = "showBossPowerBar",
  arena = "showArenaPowerBar",
}

local function IsCooldownViewerFrameName(frameName)
  return COOLDOWN_VIEWER_FRAMES[frameName] == true
end

local RANGE_KEYS = {
  target = true,
  targettarget = true,
  focus = true,
  focustarget = true,
  pettarget = true,
  pet = true,
  boss = true,
  arena = true,
}

local CLASS_TOKENS = {
  "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN",
  "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER",
}

local playerClassToken
local function PlayerClassToken()
  if playerClassToken == nil and type(UnitClass) == "function" then
    local _, token = UnitClass("player")
    if type(token) == "string" and token ~= "" then playerClassToken = token end
  end
  return playerClassToken
end

-- Runtime/MSUF_Colors.lua loads after this compiler; compiles read its palette.
local function FontColorPalette()
  return MSUF.MSUF_FONT_COLORS or MSUF.Optional("MSUF_FONT_COLORS")
end

local function ResolveClassColor(db, token)
  local classColors = type(db.classColors) == "table" and db.classColors or nil
  local src = classColors and token and classColors[token]
  if type(src) == "table" and tonumber(src.r or src[1]) and tonumber(src.g or src[2]) and tonumber(src.b or src[3]) then
    return Number(src.r or src[1], 1), Number(src.g or src[2], 1), Number(src.b or src[3], 1)
  end
  local palette = FontColorPalette()
  if type(src) == "string" and palette and palette[src] then
    local color = palette[src]
    return Number(color.r or color[1], 1), Number(color.g or color[2], 1), Number(color.b or color[3], 1)
  end
  local color = token and RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
  if color then return color.r or 0.12, color.g or 0.62, color.b or 0.95 end
  return Shared.FallbackClassColor()
end

Config.ResolveClassColor = ResolveClassColor

local NPC_COLOR_DEFAULTS = {
  friendly = { 0, 1, 0 },
  neutral = { 1, 1, 0 },
  enemy = { 0.85, 0.10, 0.10 },
  dead = { 0.4, 0.4, 0.4 },
  npcBoss = { 0.74, 0.11, 0 },
  npcMiniboss = { 0.56, 0, 0.74 },
  npcCaster = { 0, 0.45, 0.74 },
  npcMelee = { 0.99, 0.99, 0.99 },
  npcRegular = { 0.70, 0.56, 0.33 },
  -- A mob another player tagged first: no loot or experience for you.
  tapped = { 0.50, 0.50, 0.50 },
}

local function NPCColorComponents(src, fallback)
  if type(src) ~= "table" then return fallback[1], fallback[2], fallback[3] end
  return Number(src.r or src[1], fallback[1]), Number(src.g or src[2], fallback[2]), Number(src.b or src[3], fallback[3])
end

function Config.ResolveNPCColor(db, kind)
  local colors = db.npcColors
  return NPCColorComponents(type(colors) == "table" and colors[kind], NPC_COLOR_DEFAULTS[kind] or NPC_COLOR_DEFAULTS.enemy)
end

local dbInitialized = false

--- The real client binds at ADDON_LOADED. Standalone config fixtures still
--- bootstrap through State when they host this module without the lifecycle.
local function EnsureDB()
  local db = MSUF_DB
  if dbInitialized and type(db) == "table" then return db end
  if not MSUF.Lifecycle or not MSUF.Lifecycle.Bound then
    MSUF.Require("MSUF_InitProfiles", CONFIG_FILE)()
  end
  MSUF.Require("MSUF_EnsureDB", CONFIG_FILE)()
  dbInitialized = true
  if type(MSUF_DB) ~= "table" then
    ExportPublic("MSUF_DB", {})
  end
  return MSUF_DB
end

local Bool = UF.BoolWithFallback

--- Fallback for a profile with no stored aggroOutlineMode. Bars, menu search
--- manifest and the group frames all declare this border ON, so a profile that
--- never recorded a decision follows that. Only the retired indicator key can
--- turn it off without an explicit mode, and Defaults seeds the real key from
--- the same predicate - keep the two in step.
local function AggroBorderDefault(general)
  if general == nil then return true end
  if general.aggroIndicatorMode == "border" then return true end
  --- enableAggroHighlight == false is the only explicit off the retired
  --- indicator could record. Defaults coerces aggroIndicatorMode to "off" for
  --- every profile that never carried it, so that value alone proves nothing
  --- and must not disable the shared key - group frames read it too.
  return general.enableAggroHighlight ~= false
end

local OutlineModeEnabled = MSUF.Require("MSUF_UF_OutlineModeEnabled", CONFIG_FILE)

function Config.AggroBorderEnabled(general, mode)
  return OutlineModeEnabled(mode, AggroBorderDefault(general))
end

local function CopyColor(dst, r, g, b, a)
  dst.r = Number(r, dst.r or 1)
  dst.g = Number(g, dst.g or 1)
  dst.b = Number(b, dst.b or 1)
  dst.a = Number(a, dst.a or 1)
end

local function CopyConfigColor(src)
  if type(src) ~= "table" then
    return nil
  end
  local r = tonumber(src.r or src[1])
  local g = tonumber(src.g or src[2])
  local b = tonumber(src.b or src[3])
  local a = src.a
  if a == nil then a = src[4] end
  a = tonumber(a)
  if r == nil or g == nil or b == nil then
    return nil
  end
  return { r = r, g = g, b = b, a = a or 1 }
end

local function ApplyNpcTypeFlags(dst, general, colorKey, unitKey)
  dst.npcColorMode = general.npcColorMode == "type" and "type" or "reaction"
  -- Tagged-mob graying exists only where the client has tagging; Midnight never
  -- compiles it. The player and pet frames can never show a tagged mob.
  dst.tapDeniedGray = unitKey ~= "player" and unitKey ~= "pet"
    and MSUF.Client.SupportsTapDenied == true
    and general.tapDeniedGray ~= false
  dst[colorKey] = general[colorKey] ~= false
  dst.npcTypeTarget = general.npcTypeTarget ~= false
  dst.npcTypeFocus = general.npcTypeFocus ~= false
  dst.npcTypeBoss = general.npcTypeBoss ~= false
  dst.npcTypeToT = general.npcTypeToT ~= false
end

local function NPCTypeTextColorEnabled(text)
  return text and text.npcColorMode == "type" and text.npcTypeColorText ~= false
end

local function CopyPowerColorOverrides(dst, src, onlyMissing)
  if type(src) ~= "table" then
    return
  end
  for token, color in pairs(src) do
    if (not onlyMissing or dst[token] == nil) and type(color) == "table" then
      local r = tonumber(color.r or color[1])
      local g = tonumber(color.g or color[2])
      local b = tonumber(color.b or color[3])
      if r and g and b then
        dst[token] = { r = r, g = g, b = b }
      end
    end
  end
end
-- Group frames compile the same account-wide power colour overrides.
Config.CopyPowerColorOverrides = CopyPowerColorOverrides

local DIRECT_TEXT_LAYOUTS = {
  "Name", "HealthLeft", "HealthCenter", "HealthRight",
  "PowerLeft", "PowerCenter", "PowerRight",
}

local function CopyDirectTextLayout(text, conf)
  for i = 1, #DIRECT_TEXT_LAYOUTS do
    local suffix = DIRECT_TEXT_LAYOUTS[i]
    local key = "direct" .. suffix
    text[key .. "Point"] = conf[key .. "Point"]
    text[key .. "RelativePoint"] = conf[key .. "RelativePoint"]
    text[key .. "X"] = Number(conf[key .. "OffsetX"], 0)
    text[key .. "Y"] = Number(conf[key .. "OffsetY"], 0)
    text[key .. "Color"] = CopyConfigColor(conf[key .. "Color"])
  end
end

local function ClearDirectTextLayout(text)
  for i = 1, #DIRECT_TEXT_LAYOUTS do
    local key = "direct" .. DIRECT_TEXT_LAYOUTS[i]
    text[key .. "Point"] = nil
    text[key .. "RelativePoint"] = nil
    text[key .. "X"] = nil
    text[key .. "Y"] = nil
    text[key .. "Color"] = nil
  end
end

local TEXT_SIDES = { "Left", "Center", "Right" }

local function ApplySideTextOffsets(text, outPrefix, confPrefix, legacyPrefix, baseX, baseY, conf, general)
  for i = 1, #TEXT_SIDES do
    local side = TEXT_SIDES[i]
    local outKey = outPrefix .. side
    text[outKey .. "X"] = baseX + Number(conf[confPrefix .. side .. "OffsetX"] or conf[legacyPrefix .. side .. "OffsetX"]
      or general[confPrefix .. side .. "OffsetX"] or general[legacyPrefix .. side .. "OffsetX"], 0)
    text[outKey .. "Y"] = baseY + Number(conf[confPrefix .. side .. "OffsetY"] or conf[legacyPrefix .. side .. "OffsetY"]
      or general[confPrefix .. side .. "OffsetY"] or general[legacyPrefix .. side .. "OffsetY"], 0)
  end
end

local function ResolveBarMode(general)
  local mode = general and general.barMode
  if type(mode) == "string" then
    mode = mode:lower()
  end
  if mode ~= "dark" and mode ~= "class" and mode ~= "unified" and mode ~= "gradient"
      and mode ~= "healthclassic" and mode ~= "classred" then
    if general and general.useClassColors == true then
      mode = "class"
    elseif general and general.darkMode == true then
      mode = "dark"
    else
      mode = "dark"
    end
  end
  if mode == "gradient" and general and general.enableHealthGradient == false then
    mode = "class"
  end
  return mode
end

local HEALTH_MODE_ALIASES = {
  CLASS = "class", class = "class",
  GRADIENT = "gradient", gradient = "gradient",
  HEALTHCLASSIC = "healthclassic", healthclassic = "healthclassic",
  CLASSRED = "classred", classred = "classred",
  DARK = "dark", dark = "dark",
  UNIFIED = "unified", unified = "unified",
}

local function ResolveUnitBarMode(conf, general)
  local mode = conf and conf.healthColorMode
  if type(mode) == "string" then
    mode = HEALTH_MODE_ALIASES[mode] or HEALTH_MODE_ALIASES[mode:lower()]
  end
  return mode or ResolveBarMode(general)
end

local function ResolvePowerMode(general)
  local mode = general and (general.powerColorMode or general.powerBarColorMode)
  if type(mode) == "string" then
    mode = mode:lower()
  end
  if mode == "class" or mode == "static" or mode == "unified" or mode == "dark" then
    return mode
  end
  return "power"
end
Config.ResolvePowerMode = ResolvePowerMode

local function ResolveDarkColor(general, dst)
  local gray = Number(general and (general.darkBarGray or general.darkBgBrightness), 0.07)
  if gray > 1 then
    gray = gray / 100
  end
  CopyColor(dst, general and general.darkBarR or gray, general and general.darkBarG or gray, general and general.darkBarB or gray, 1)
end
--- Engine rule for previews: the dark-mode bar color of `general` into dst.r/g/b/a.
Config.ResolveDarkColor = ResolveDarkColor

local function ResolveTextColor(general, dst)
  dst = dst or {}
  local getColor = MSUF.Optional("MSUF_GetConfiguredFontColor") or MSUF.MSUF_GetConfiguredFontColor
  if type(getColor) == "function" then
    local r, g, b = getColor(general)
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
      CopyColor(dst, r, g, b, 1)
      return dst
    end
  end
  if general and general.useCustomFontColor == true
    and type(general.fontColorCustomR) == "number"
    and type(general.fontColorCustomG) == "number"
    and type(general.fontColorCustomB) == "number" then
    CopyColor(dst, general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB, 1)
    return dst
  end
  local palette = FontColorPalette()
  local key = general and general.fontColor
  if type(key) == "string" and palette then
    local c = palette[key:lower()]
    if c then
      CopyColor(dst, c.r or c[1], c.g or c[2], c.b or c[3], c.a or c[4] or 1)
      return dst
    end
  end
  CopyColor(dst, 1, 1, 1, 1)
  return dst
end

local function ResolveBgAlpha(general, bars, conf)
  if conf and conf.opacityEnabled == false then return 1 end
  local perUnit = conf and conf.hpBgAlpha
  if type(perUnit) == "number" then
    return Clamp01(perUnit, 0.85)
  end
  local alpha = bars and bars.barBackgroundAlpha
  if type(alpha) == "number" then
    return Clamp01(alpha / 100, 0.9)
  end
  return Clamp01(general and general.barBackgroundAlpha, 0.9)
end

local function ResolvePowerBgAlpha(general, bars, conf)
  if conf and conf.opacityEnabled == false then return 1 end
  local perUnit = conf and conf.powerBarBgAlpha
  if type(perUnit) == "number" then
    return Clamp01(perUnit, 0.85)
  end
  return ResolveBgAlpha(general, bars, conf)
end

local function DarkTint(general, r, g, b)
  if general and general.darkMode == true and general.darkBgCustomColor ~= true then
    local brightness = Clamp01(general.darkBgBrightness, 0.25)
    return (r or 0) * brightness, (g or 0) * brightness, (b or 0) * brightness
  end
  return r or 0, g or 0, b or 0
end

Config.DarkTint = DarkTint

local function ResolveBarBackgroundFillMode(general)
  return general and general.barBgFillMode == "missing" and "missing" or "full"
end

local function ResolveBarBackgroundColorMode(general)
  local mode = general and general.barBgColorMode
  if mode == "custom" or mode == "match_health" or mode == "class" or mode == "health_gradient" then
    return mode
  end
  if general and general.barBgClassColor == true then return "class" end
  if general and general.barBgMatchHPColor == true then return "match_health" end
  return "custom"
end

-- Previews also carry compiled health fields. Project that schema once per
-- call into the canonical config rule; live config needs no adapter work.
local backgroundColorProjection = {}
function Config.ResolveBarBackgroundColorMode(general, health)
  if not health then return ResolveBarBackgroundColorMode(general) end
  backgroundColorProjection.barBgColorMode = health.backgroundColorMode or general and general.barBgColorMode
  backgroundColorProjection.barBgClassColor = health.backgroundClassColor == true or general and general.barBgClassColor == true
  backgroundColorProjection.barBgMatchHPColor = health.backgroundMatchHealth == true or general and general.barBgMatchHPColor == true
  return ResolveBarBackgroundColorMode(backgroundColorProjection)
end

local function ResolveHealthBackground(general, bars, health, dst, conf)
  dst = dst or {}
  local r, g, b, tintAlpha = MSUF.Require("MSUF_GetBarBackgroundTintRGBA", CONFIG_FILE)(general)
  if ResolveBarBackgroundColorMode(general) == "match_health" and health then
    r, g, b = DarkTint(general, health.r, health.g, health.b)
  end
  -- Color opacity is an explicit user-controlled multiplier whose neutral
  -- default is 1.0. This replaces the old hidden 0.9 tint alpha, so setting
  -- both the tint and per-unit Background controls to 100% is truly opaque.
  CopyColor(dst, r, g, b, ResolveBgAlpha(general, bars, conf) * Clamp01(tintAlpha, 1))
  dst.override = conf and conf.barBgColorOverride == true and ResolveBarBackgroundColorMode(general) == "custom"
  if dst.override then
    dst.r, dst.g, dst.b = Clamp01(conf.bgR, r), Clamp01(conf.bgG, g), Clamp01(conf.bgB, b)
  end
  return dst
end

local function ResolvePowerBackground(general, bars, health, dst, conf)
  dst = dst or {}
  local r, g, b, tintAlpha = MSUF.Require("MSUF_GetPowerBarBackgroundTintRGBA", CONFIG_FILE)(general)
  if (general and general.powerBarBgMatchBarColor == true) or (bars and bars.powerBarBgMatchBarColor == true) then
    r, g, b = DarkTint(general, health and health.r or r, health and health.g or g, health and health.b or b)
  end
  CopyColor(dst, r, g, b, ResolvePowerBgAlpha(general, bars, conf) * Clamp01(tintAlpha, 1))
  return dst
end

local NormalizePredictionTestCategory = UF.NormalizePredictionTestCategory
local function PredictionTestModesAny(modes)
  if type(modes) ~= "table" then return false end
  for _, bucket in pairs(modes) do
    if type(bucket) == "table" and (bucket.heal == true or bucket.absorb == true
      or bucket.healAbsorb == true or bucket.tempMaxHealth == true) then
      return true
    end
  end
  return false
end

local SetAbsorbTextureTestMode = function(enabled, scope, category)
  local normalizedScope = NormalizeAbsorbTestScope(scope)
  local normalizedCategory = NormalizePredictionTestCategory(category)
  local modes = MSUF.Optional("MSUF_PredictionTestModes")
  if type(modes) ~= "table" then modes = {} end
  local bucket = modes[normalizedScope]
  if type(bucket) ~= "table" then
    bucket = {}
    modes[normalizedScope] = bucket
  end
  if normalizedCategory then
    bucket[normalizedCategory] = enabled == true or nil
  else
    bucket.heal = enabled == true or nil
    bucket.absorb = enabled == true or nil
    bucket.healAbsorb = enabled == true or nil
  end
  if not (bucket.heal or bucket.absorb or bucket.healAbsorb or bucket.tempMaxHealth) then modes[normalizedScope] = nil end
  local anyEnabled = PredictionTestModesAny(modes)
  ExportPublic("MSUF_PredictionTestModes", anyEnabled and modes or nil)
  ExportPublic("MSUF_AbsorbTextureTestMode", anyEnabled)
  ExportPublic("MSUF_AbsorbTextureTestScope", enabled and normalizedScope or nil)
end
ExportPublic("MSUF_SetAbsorbTextureTestMode", SetAbsorbTextureTestMode)

local ClearAbsorbTextureTestMode = function()
  ExportPublic("MSUF_PredictionTestModes", nil)
  ExportPublic("MSUF_AbsorbTextureTestMode", false)
  ExportPublic("MSUF_AbsorbTextureTestScope", nil)
end
ExportPublic("MSUF_ClearAbsorbTextureTestMode", ClearAbsorbTextureTestMode)

local ShouldShowAbsorbTextureTest = function(frame, scope, category)
  local key = scope
    or frame and (frame.configKey or frame.MSUFUnitKey or frame._msufGFKind or frame.unitKey)
    or nil
  return AbsorbTextureTestEnabledForScope(key, category)
end
ExportPublic("MSUF_ShouldShowAbsorbTextureTest", ShouldShowAbsorbTextureTest)

local HEALTH_TEXT_MODE_ALIASES = {
  FULL_ONLY = "CURRENT",
  PERCENT_ONLY = "PERCENT",
  FULL_SLASH_MAX = "CURMAX",
  FULL_PLUS_PERCENT = "CURPERCENT",
  PERCENT_PLUS_FULL = "PERCENTCUR",
}
local POWER_TEXT_MODE_ALIASES = {
  FULL_ONLY = "CURRENT",
  PERCENT_ONLY = "PERCENT",
  FULL_SLASH_MAX = "CURMAX",
  FULL_PLUS_PERCENT = "CURPERCENT",
  PERCENT_PLUS_FULL = "CURPERCENT",
}

local function NormalizeHealthTextMode(mode, fallback)
  return mode == nil and fallback or HEALTH_TEXT_MODE_ALIASES[mode] or mode
end

local function NormalizePowerTextMode(mode, fallback)
  return mode == nil and fallback or POWER_TEXT_MODE_ALIASES[mode] or mode
end

local function PowerTextModeNeedsValueTicks(mode)
  return mode ~= nil and mode ~= "NONE" and mode ~= "MAX" and not MSUF.UFText.IsLabel(mode)
end

local function ResolveNameShortening(db, general, conf, unit, text)
  local shorten = db and db.shortenNames == true
  local maxChars = Number(general and general.shortenNameMaxChars, 6)
  local side = tostring(general and general.shortenNameClipSide or "LEFT"):upper()
  local maskPx = Number(general and general.shortenNameFrontMaskPx, 0)
  local dots = general and general.shortenNameShowDots
  dots = dots == nil or dots == true

  if conf then
    if FontKeyOwned(conf, "shortenNames") and conf.shortenNames ~= nil then
      shorten = conf.shortenNames == true
    elseif FontKeyOwned(conf, "nameShortenEnabled") and conf.nameShortenEnabled ~= nil then
      shorten = conf.nameShortenEnabled == true
    end
    if FontKeyOwned(conf, "shortenNameMaxChars") and conf.shortenNameMaxChars ~= nil then
      maxChars = Number(conf.shortenNameMaxChars, maxChars)
    elseif FontKeyOwned(conf, "nameMaxChars") and conf.nameMaxChars ~= nil then
      maxChars = Number(conf.nameMaxChars, maxChars)
    end
    if FontKeyOwned(conf, "shortenNameClipSide") and conf.shortenNameClipSide ~= nil then
      side = tostring(conf.shortenNameClipSide):upper()
    elseif FontKeyOwned(conf, "nameClipSide") and conf.nameClipSide ~= nil then
      side = tostring(conf.nameClipSide):upper()
    end
    if FontKeyOwned(conf, "shortenNameFrontMaskPx") and conf.shortenNameFrontMaskPx ~= nil then
      maskPx = Number(conf.shortenNameFrontMaskPx, maskPx)
    end
    if FontKeyOwned(conf, "shortenNameShowDots") and conf.shortenNameShowDots ~= nil then
      dots = conf.shortenNameShowDots == true
    elseif FontKeyOwned(conf, "nameNoEllipsis") and conf.nameNoEllipsis ~= nil then
      dots = conf.nameNoEllipsis ~= true
    end
  end

  if side ~= "RIGHT" then
    side = "LEFT"
  end

  maxChars = floor((tonumber(maxChars) or 6) + 0.5)
  if maxChars < 4 then
    maxChars = 4
  elseif maxChars > 40 then
    maxChars = 40
  end
  maskPx = floor((tonumber(maskPx) or 0) + 0.5)
  if maskPx < 0 then
    maskPx = 0
  elseif maskPx > 80 then
    maskPx = 80
  end

  local format = general and general.nameFormat
  if conf and FontKeyOwned(conf, "nameFormat") and conf.nameFormat ~= nil then format = conf.nameFormat end
  text.nameFormat = format and MSUF.UFText.ResolveNameFormat(format) or nil
  text.nameShorten = shorten == true and text.nameFormat == nil
  text.nameShortenMax = maxChars
  text.nameShortenSide = side
  text.nameShortenDots = dots == true
  text.nameShortenMaskPx = maskPx
end
--- Engine rule for previews: writes nameShorten, nameShortenMax,
--- nameShortenSide, nameShortenDots and nameShortenMaskPx into `text` for one
--- unit config, exactly as a compiled unit spec carries them.
Config.ResolveNameShortening = ResolveNameShortening

local function ResolveNameColorFlags(general, conf)
  local classColor = general and general.nameClassColor == true
  local npcColor = general and general.npcNameRed == true
  local npcClassColor = general and general.nameNpcClassColor == true
  local ownPlayerColor = conf and (FontKeyOwned(conf, "nameColorMode") or FontKeyOwned(conf, "nameClassColor"))
  if ownPlayerColor then
    -- A CUSTOM name color is a full replacement, resolved exactly as group
    -- frames resolve theirs: the runtime's nameColor override short-circuits
    -- every class/NPC rule, so no flag may survive next to it. Components are
    -- returned loose; the caller owns the reusable color table.
    if FontKeyOwned(conf, "nameColorMode") and conf.nameColorMode == "CUSTOM" then
      return false, false, false,
        Clamp01(conf.nameColorR, 1), Clamp01(conf.nameColorG, 1), Clamp01(conf.nameColorB, 1)
    end
    if FontKeyOwned(conf, "nameClassColor") and conf.nameClassColor ~= nil then
      classColor = conf.nameClassColor == true
    end
  elseif general and general.nameColorMode == "CUSTOM" then
    -- The shared Fonts scope stores its mode on general. A frame with its own
    -- player-name color override never reaches here, so an explicit per-frame
    -- DEFAULT still beats a shared CUSTOM instead of being overridden by it.
    return false, false, false,
      Clamp01(general.nameColorR, 1), Clamp01(general.nameColorG, 1), Clamp01(general.nameColorB, 1)
  end
  if conf then
    if FontKeyOwned(conf, "npcNameRed") and conf.npcNameRed ~= nil then
      npcColor = conf.npcNameRed == true
    end
    if FontKeyOwned(conf, "nameNpcClassColor") and conf.nameNpcClassColor ~= nil then
      npcClassColor = conf.nameNpcClassColor == true
    end
  end
  return classColor, npcColor, npcClassColor
end

Config.ResolveNameColorFlags = ResolveNameColorFlags

local function Utf8Prefix(value, maxChars)
  value = tostring(value or "")
  maxChars = tonumber(maxChars) or 0
  if value == "" or maxChars <= 0 then
    return ""
  end
  local pos, len, chars = 1, #value, 0
  while pos <= len and chars < maxChars do
    local b = byte(value, pos)
    if not b then
      break
    elseif b < 128 then
      pos = pos + 1
    elseif b < 224 then
      pos = pos + 2
    elseif b < 240 then
      pos = pos + 3
    else
      pos = pos + 4
    end
    chars = chars + 1
  end
  return sub(value, 1, pos - 1)
end

local function ResolveToTInlineSeparator(conf)
  local token = conf and conf.totInlineSeparator
  if token == "__CUSTOM__" then
    token = tostring(conf and conf.totInlineCustomSeparator or ""):gsub("[%c]", " ")
    token = Utf8Prefix(token, 5)
    if token == "" then
      token = " "
    end
  elseif token == nil then
    token = "|"
  else
    token = tostring(token)
  end
  if token == "" then
    token = " "
  end
  return " " .. token .. " "
end

local function ResolveToTInlineColorMode(value)
  value = tostring(value or "AUTO"):upper()
  if value == "TOT_NAME" or value == "TARGET_NAME" or value == "NPC" or value == "DEFAULT" then
    return value
  end
  return "AUTO"
end

local function ResolveToTInline(db, general, unit, targetText)
  if unit ~= "target" then
    targetText.inlineToT = nil
    return
  end

  local tot = type(db and db.targettarget) == "table" and db.targettarget or type(db and db.tot) == "table" and db.tot or nil
  if not (tot and tot.showToTInTargetName == true) then
    targetText.inlineToT = nil
    return
  end

  local inline = targetText.inlineToT
  if type(inline) ~= "table" then
    inline = {}
    targetText.inlineToT = inline
  end
  ResolveNameShortening(db, general, tot, "targettarget", inline)
  inline.enabled = true
  inline.unit = "targettarget"
  inline.separator = ResolveToTInlineSeparator(tot)
  inline.colorMode = ResolveToTInlineColorMode(tot.totInlineColorMode)
  local targetNpcTypeColor = NPCTypeTextColorEnabled(targetText)
  inline.targetNameClassColor = targetText.nameClassColor == true
  inline.targetNameNpcColor = targetText.nameNpcColor == true or targetNpcTypeColor
  inline.targetNameNpcClassColor = targetText.nameNpcClassColor == true
  inline.targetNameNpcTint = targetText.nameNpcTint
  local totClassColor, totNpcColor, totNpcClassColor, customR, customG, customB = ResolveNameColorFlags(general, tot)
  inline.totNameClassColor, inline.totNameNpcColor, inline.totNameNpcClassColor = totClassColor, totNpcColor, totNpcClassColor
  inline.totNameNpcColor = inline.totNameNpcColor == true or targetNpcTypeColor
  inline.totNameNpcTint = not customR and Shared.ResolveNPCNameTint(general, tot) or nil
  if customR ~= nil then
    inline.totNameColorR, inline.totNameColorG, inline.totNameColorB = customR, customG, customB
  else
    inline.totNameColorR, inline.totNameColorG, inline.totNameColorB = nil, nil, nil
  end
end

local function CompileRange(out, conf, general, key)
  local range = out.range or {}
  out.range = range
  local supported = RANGE_KEYS[key] == true
  range.enabled = supported and conf.rangeFadeEnabled ~= false
  range.active = out.enabled ~= false and range.enabled == true
  range.alpha = Clamp01(conf.rangeFadeAlpha or general.rangeFadeAlpha, 0.4)
  range.layerMode = NormalizeRangeFadeLayerMode(conf.rangeFadeLayerMode or general.rangeFadeLayerMode)
  local updateRate = math.floor(Number(conf.rangeFadeUpdateRate, 0) + 0.5)
  if key ~= "boss" or updateRate < 1 then
    updateRate = 0
  elseif updateRate > 20 then
    updateRate = 20
  end
  range.updateRate = updateRate
end

local ConfigStatus = Config.Status
if type(ConfigStatus) ~= "table" then
  error("UnitFrames/Engine/MSUF_UF_Config_Status.lua must load before UnitFrames/Engine/MSUF_UF_Config.lua")
end
local ClampStatusLayer = ConfigStatus.ClampLayer
local CompileUnitStatus = ConfigStatus.CompileUnit
--- Classic flavors (Vanilla, TBC, Mists) compile through this file too. Their few
--- differences are gated on this fact, read once at load; Mainline never enters them.
local IS_CLASSIC_FAMILY = MSUF.Client.Family == "Classic"

local function ResetList(list)
  list = list or {}
  wipe(list)
  return list
end

local LOAD_CONDITION_KEYS = {
  { "hideInHousing", "HideInHousing" },
  { "hideInCombat", "HideInCombat" },
  { "hideInGroup", "HideInGroup" },
  { "hideInInstance", "HideInInstance" },
  { "hideInVehicle", "HideInVehicle" },
  { "hideMounted", "HideMounted" },
  { "hideNoTarget", "HideNoTarget" },
  { "hideOutOfCombat", "HideOutOfCombat" },
  { "hideOutOfCombatNoTarget", "HideOutOfCombatNoTarget" },
  { "hideResting", "HideResting" },
  { "hideSolo", "HideSolo" },
  { "hideStealthed", "HideStealthed" },
}

local function CompileLoadConditions(out, conf)
  local load = out.load or {}
  out.load = load
  local active = false
  for i = 1, #LOAD_CONDITION_KEYS do
    local def = LOAD_CONDITION_KEYS[i]
    local enabled = Bool(conf["loadCond" .. def[2]], false)
    load[def[1]] = enabled
    active = active or enabled
  end
  load.showWhenInjured = Bool(conf.loadCondShowWhenInjured, false)
  load.active = active or load.showWhenInjured

  load.unitlessEvents = ResetList(load.unitlessEvents)
  if load.active then
    Shared.AddEvent(load.unitlessEvents, "PLAYER_REGEN_ENABLED")
  end
  -- Instance and housing boundaries reach LoadConditions' shared zone driver,
  -- not the frame: a frame those conditions hide has its own events suspended.
end

local function TextureFromGlobal()
  return MSUF.Require("MSUF_GetBarTexture", CONFIG_FILE)() or WHITE
end

local function BackgroundTextureFromGlobal()
  return MSUF.Require("MSUF_GetBarBackgroundTexture", CONFIG_FILE)() or WHITE
end

local function TextureFromScope(conf, general)
  -- Power and Prediction can also inherit this common artwork.
  local key = general and general.barTexture
  if key ~= nil then
    return Shared.ResolveStatusbarTextureKey(key, TextureFromGlobal())
  end
  return TextureFromGlobal()
end

local function BackgroundTextureFromScope(conf, general, foregroundTexture)
  local key
  if general then
    key = general.barBackgroundTexture
    if key == nil then key = general.barBgTexture end
  end
  if key ~= nil then
    if key == "" then
      return foregroundTexture or TextureFromScope(conf, general)
    end
    return Shared.ResolveStatusbarTextureKey(key, foregroundTexture or WHITE)
  end
  return BackgroundTextureFromGlobal()
end

-- Power bars may carry their own art instead of inheriting the unit's shared
-- bar texture. Resolution is scope-aware and happens once here in the compile
-- (cold) path, so the runtime only ever reads the finished spec value:
--   global bars.powerBarTexture -> per-unit conf.powerBarTexture
-- The same two layers cover the detached Player bar; there is no separate
-- Class Resources texture anymore, so the unit page owns the bar's appearance
-- whether it is detached or not. An empty value at every level keeps the
-- historical behavior (power follows the unit bar texture).
local function PowerTextureFromScope(conf, bars, fallback)
  local key = conf and conf.powerBarTexture
  if type(key) ~= "string" or key == "" then
    key = bars and bars.powerBarTexture
  end
  if type(key) == "string" and key ~= "" then
    return Shared.ResolveStatusbarTextureKey(key, fallback or TextureFromGlobal())
  end
  return fallback
end

local function PowerBackgroundTextureFromScope(conf, bars, fallback)
  local key = conf and conf.powerBarBgTexture
  if type(key) ~= "string" or key == "" then
    key = bars and bars.powerBarBgTexture
  end
  if type(key) == "string" and key ~= "" then
    return Shared.ResolveStatusbarTextureKey(key, fallback or WHITE)
  end
  return fallback
end

local function ClassPowerFallbackWidth(out, bars)
  local widthMode = bars and bars.classPowerWidthMode or "player"
  if widthMode == "auto_pips" then
    local shape = tostring((bars and bars.classPowerShape) or "BAR"):upper()
    if shape == "CIRCLE" or shape == "DIAMOND" or shape == "HEX" then
      local container = MSUF.Optional("MSUF_ClassPowerContainer")
      local liveW = container and container.GetWidth and container:GetWidth() or nil
      if liveW and liveW >= 20 then
        return liveW
      end
    end
  end
  if widthMode == "custom" then
    local custom = Number(bars and bars.classPowerWidth, 0)
    if custom >= 30 then
      return custom
    end
  end
  local inset = Shared.ClassPowerFrameInsets(widthMode)
  return max(1, Number(out and out.width, 275) - inset)
end

local function CooldownWidthFrameName(mode)
  return CDM_WIDTH_FRAMES[mode]
end

local NormalizeClassPowerShape = MSUF.Require("MSUF_UF_NormalizeClassPowerShape", CONFIG_FILE)

local function ResolveDetachedPowerShape(conf, bars)
  local value = tostring((conf and conf.detachedPowerBarShape) or "BAR"):upper()
  if value == "BAR" or value == "ROUND" or value == "CRYSTAL" or value == "ORB" then return value end
  --- Compatibility for an unmigrated legacy FOLLOW_CLASS value only. New
  --- profiles always store a direct, independent Powerbar shape.
  local classShape = NormalizeClassPowerShape(bars and bars.classPowerShape)
  if classShape == "CIRCLE" then return "ROUND" end
  if classShape == "DIAMOND" or classShape == "HEX" then return "CRYSTAL" end
  return "BAR"
end

-- Runtime/MSUF_Fonts.lua loads before this compiler.
local GetFontPath = MSUF.Require("MSUF_GetFontPath", CONFIG_FILE)
local function FontFromGlobal(general)
  if general and general.fontKey ~= nil then
    return MSUF.MSUF_GetFontPathForKey(general.fontKey) or DEFAULT_FONT
  end
  return GetFontPath(general) or DEFAULT_FONT
end

local ComposeFontFlags = MSUF.Require("MSUF_ComposeFontFlags", CONFIG_FILE)

local function ResolveFontFlags(general, conf)
  local outline = "OUTLINE"
  local monochrome = general and general.fontMonochrome == true
  local slug = general and general.fontSlug == true
  if general and general.noOutline then
    outline = "NONE"
  elseif general and general.boldText then
    outline = "THICKOUTLINE"
  end
  local ownOutline = conf and (FontKeyOwned(conf, "noOutline") or FontKeyOwned(conf, "boldText"))
  local ownMonochrome = conf and FontKeyOwned(conf, "fontMonochrome")
  local ownSlug = conf and FontKeyOwned(conf, "fontSlug")
  if ownOutline and (conf.noOutline ~= nil or conf.boldText ~= nil) then
    if conf.noOutline then outline = "NONE"
    elseif conf.boldText then outline = "THICKOUTLINE"
    else outline = "OUTLINE" end
  end
  if ownMonochrome and conf.fontMonochrome ~= nil then
    monochrome = conf.fontMonochrome == true
  end
  if ownSlug and conf.fontSlug ~= nil then
    slug = conf.fontSlug == true
  end
  if slug then monochrome = false end
  return ComposeFontFlags(outline, monochrome, slug)
end

local function ResolveFontTextAlpha(general, conf)
  local value = general and general.fontTextAlpha
  if conf and FontKeyOwned(conf, "fontTextAlpha") and conf.fontTextAlpha ~= nil then
    value = conf.fontTextAlpha
  end
  value = tonumber(value) or 1
  if value < 0.7 then return 0.7 end
  if value > 1 then return 1 end
  return value
end

local function ResolveFontBaselineOffset(general, conf)
  local value = general and general.fontBaselineOffset
  if conf and FontKeyOwned(conf, "fontBaselineOffset") and conf.fontBaselineOffset ~= nil then
    value = conf.fontBaselineOffset
  end
  value = tonumber(value) or 0
  if value < -4 then return -4 end
  if value > 4 then return 4 end
  return value
end

local ResolveFontShadowMetrics = MSUF.Require("MSUF_ResolveFontShadowMetrics", CONFIG_FILE)

local function ResolveFontShadow(general, conf, flags)
  local enabled = not (general and general.textBackdrop == false)
  local alpha, x, y = ResolveFontShadowMetrics(general and general.fontShadowOpacity,
    general and general.fontShadowDistance, general and general.fontShadowStrength)
  if conf then
    if FontKeyOwned(conf, "textBackdrop") and conf.textBackdrop ~= nil then enabled = conf.textBackdrop == true end
    local ownOpacity = FontKeyOwned(conf, "fontShadowOpacity") and conf.fontShadowOpacity or nil
    local ownDistance = FontKeyOwned(conf, "fontShadowDistance") and conf.fontShadowDistance or nil
    local ownStrength = FontKeyOwned(conf, "fontShadowStrength") and conf.fontShadowStrength or nil
    if ownOpacity ~= nil or ownDistance ~= nil or ownStrength ~= nil then
      alpha, x, y = ResolveFontShadowMetrics(ownOpacity, ownDistance, ownStrength, alpha, x)
    end
  end
  if tostring(flags or ""):upper():find("SLUG", 1, true) then enabled = false end
  return enabled, alpha, x, y
end

local function BossLayoutDelta(conf, index, def)
  conf = conf or {}
  def = def or DEFAULTS.boss
  index = Number(index, 1)
  local step = index - 1
  if step <= 0 then
    return 0, 0
  end
  local spacing = Number(conf.spacing, -42)
  local mode = conf.bossLayoutMode or "VERTICAL_DOWN"
  if mode == "VERTICAL_UP" then
    return 0, step * -spacing
  elseif mode == "HORIZONTAL_RIGHT" or mode == "HORIZONTAL_LEFT" then
    local width = Number(conf.width or conf.frameWidth, def.width)
    local height = Number(conf.height or conf.frameHeight, def.height)
    local visualGap = abs(spacing) - height
    local delta = step * (width + max(0, visualGap))
    if mode == "HORIZONTAL_LEFT" then
      delta = -delta
    end
    return delta, 0
  end
  return 0, step * spacing
end

local function BossOffset(conf, index, def)
  local x = Number(conf.offsetX or conf.x, def.x)
  local y = Number(conf.offsetY or conf.y, def.y)
  local dx, dy = BossLayoutDelta(conf, index, def)
  return x + dx, y + dy
end

local function PowerEnabled(unit, key, conf, bars)
  if conf.showPowerBar ~= nil then
    return conf.showPowerBar ~= false
  end
  local powerKey = POWER_KEYS[key]
  if powerKey and bars and bars[powerKey] ~= nil then
    return bars[powerKey] ~= false
  end
  if conf.showPowerText == nil and conf.showPower ~= nil then
    return conf.showPower ~= false
  end
  return DEFAULTS[key] and DEFAULTS[key].showPower ~= false
end

local function CastbarEnabled(unit, general)
  return MSUF.Require("MSUF_ShouldUseMSUFCastbar", CONFIG_FILE)(unit, general) == true
end

--- A client that cannot host a Cooldown Manager anchor must also ignore a
--- stored one: imported profiles carry the viewer name, and resolving it would
--- otherwise apply cooldown-space offsets against UIParent. Treating it as
--- unconfigured routes the frame through the ordinary global anchor instead.
local CooldownAnchorSupported = MSUF.Require("MSUF_CooldownAnchorSupported", CONFIG_FILE)

local IsGlobalCooldownAnchorEnabled = MSUF.Require("MSUF_GlobalCooldownAnchorEnabled", CONFIG_FILE)

local function ResolveAnchorSettings(conf, general)
  local cooldownSupported = CooldownAnchorSupported()
  local anchorFrameName = conf and conf.anchorFrameName
  if anchorFrameName == "UI_Parent" then anchorFrameName = "UIParent" end
  if type(anchorFrameName) == "string" and anchorFrameName ~= "" then
    local isCooldownAnchor = IsCooldownViewerFrameName(anchorFrameName)
    if not isCooldownAnchor or cooldownSupported then
      return anchorFrameName, conf.anchorToUnitframe, isCooldownAnchor
    end
  end

  local anchorToUnitframe = conf and conf.anchorToUnitframe
  if type(anchorToUnitframe) == "string"
    and anchorToUnitframe ~= ""
    and anchorToUnitframe ~= "GLOBAL"
    and anchorToUnitframe ~= "global"
    and anchorToUnitframe ~= "FREE" then
    if IsCooldownViewerFrameName(anchorToUnitframe) then
      if cooldownSupported then
        return anchorToUnitframe, "GLOBAL", true
      end
      anchorToUnitframe = nil
    else
      return nil, anchorToUnitframe, false
    end
  end

  if IsGlobalCooldownAnchorEnabled(general) then
    return "EssentialCooldownViewer", "GLOBAL", true
  end

  local globalAnchor = general and general.anchorName
  if globalAnchor == "UI_Parent" then globalAnchor = "UIParent" end
  if IsCooldownViewerFrameName(globalAnchor) then
    if cooldownSupported then
      return globalAnchor, "GLOBAL", true
    end
    globalAnchor = nil
  end
  if type(globalAnchor) == "string"
    and globalAnchor ~= ""
    and globalAnchor ~= "UIParent"
    and globalAnchor ~= "WorldFrame"
    and globalAnchor ~= "EssentialCooldownViewer" then
    return globalAnchor, "GLOBAL", false
  end

  return nil, anchorToUnitframe, false
end
Config.ResolveAnchorSettings = ResolveAnchorSettings

local function CompileUnitPortrait(out, conf, general)
  out.portrait = out.portrait or {}
  local portraitMode = Shared.NormalizePortraitMode(conf)
  local portraitOverride = Number(conf.portraitSizeOverride, Number(conf.portraitSize, 0))
  local portraitAutoSize = max(16, Number(out.height, 30) - 4)
  local portraitSize = portraitOverride > 0 and max(1, portraitOverride) or portraitAutoSize
  local portraitSizeMode = conf.portraitSizeMode
  if portraitSizeMode ~= "UNIFORM" and portraitSizeMode ~= "SEPARATE" then
    -- Legacy UnitFrames gave a positive uniform override priority. With Auto
    -- size, positive axis values were the only signal for non-square geometry.
    portraitSizeMode = portraitOverride > 0 and "UNIFORM"
      or ((Number(conf.portraitWidth, 0) > 0 or Number(conf.portraitHeight, 0) > 0) and "SEPARATE" or "UNIFORM")
  end
  out.portrait.enabled = portraitMode ~= "OFF"
  out.portrait.side = portraitMode == "RIGHT" and "RIGHT" or "LEFT"
  out.portrait.render = Shared.NormalizePortraitRender(conf.portraitRender)
  -- Instanced combat: player and pet keep 3D; target, ToT, focus, focus target,
  -- pet target, boss and arena fall back to 2D.
  out.portrait.modelInstanceCombat = out.key == "player" or out.key == "pet"
  out.portrait.classStyle = Shared.NormalizePortraitClassStyle(conf.portraitClassStyle)
  out.portrait.castSpellIcon = conf.portraitCastSpellIcon == true
  out.portrait.crowdControl = conf.portraitCrowdControl == true
  out.portrait.clickable = conf.portraitClickable == true
  out.portrait.shape = Shared.NormalizePortraitShape(conf.portraitShape)
  out.portrait.blizzardElite = conf.portraitBlizzardElite == true
  out.portrait.blizzardCorner = conf.portraitBlizzardCorner == true
  out.portrait.blizzardStandaloneRing = conf.portraitBlizzardStandaloneRing ~= false
  out.portrait.size = portraitSize
  out.portrait.sizeMode = portraitSizeMode
  out.portrait.x = Number(conf.portraitOffsetX, 0)
  out.portrait.y = Number(conf.portraitOffsetY, 0)
  --- The explicit mode keeps both value sets intact while making their
  --- precedence unambiguous. This also lets users return to their previous
  --- uniform or non-square geometry without destructive slider resets.
  local portraitWidth = Number(conf.portraitWidth, 0)
  local portraitHeight = Number(conf.portraitHeight, 0)
  if portraitSizeMode == "UNIFORM" then
    out.portrait.width = portraitSize
    out.portrait.height = portraitSize
  else
    -- A zero axis inherits the retained uniform value. Switching modes is
    -- therefore visually stable, while Size = 0 still resolves to Auto.
    out.portrait.width = portraitWidth > 0 and max(8, portraitWidth) or portraitSize
    out.portrait.height = portraitHeight > 0 and max(8, portraitHeight) or portraitSize
  end
  out.portrait.placement = Shared.NormalizePortraitPlacement(conf.portraitPlacement)
  out.portrait.point = Shared.NormalizePortraitAnchorPoint(conf.portraitDetachedPoint, "RIGHT")
  out.portrait.relPoint = Shared.NormalizePortraitAnchorPoint(conf.portraitDetachedTo, "LEFT")
  out.portrait.levelOffset = Shared.NormalizePortraitLevelOffset(conf.portraitLevelOffset, 7)
  out.portrait.overlayAlign = Shared.NormalizePortraitOverlayAlign(conf.portraitOverlayAlign)
  out.portrait.alpha = Clamp01(Number(conf.portraitAlpha, 100) / 100, 1)
  -- Optional module (MSUF_UF_PortraitDetails.lua): a load without it must not
  -- break every compile.
  local portraitDetails = MSUF.PortraitDetails
  if portraitDetails then portraitDetails.Compile(out.portrait, conf) end
  Shared.CompilePortraitTexCoords(out.portrait, conf.portraitZoom, out.portrait.width, out.portrait.height,
    conf.portraitPanX, conf.portraitPanY)
  Shared.CompilePortraitModel(out.portrait, conf.portraitZoom, conf.portraitPanX, conf.portraitPanY,
    conf.portraitModelRotation)
  out.portrait.border = out.portrait.border or {}
  out.portrait.border.style = Shared.NormalizePortraitBorder(conf.portraitBorderStyle)
  out.portrait.border.thickness = max(1, Number(conf.portraitBorderThickness, 2))
  out.portrait.border.fill = conf.portraitFillBorder == true
  out.portrait.border.art = Shared.NormalizePortraitBorderArt(conf.portraitBorderArt)
  out.portrait.border.direction = Shared.NormalizePortraitBorderDirection(conf.portraitBorderDirection)
  out.portrait.border.r = Number(general.portraitBorderColorR, 1)
  out.portrait.border.g = Number(general.portraitBorderColorG, 1)
  out.portrait.border.b = Number(general.portraitBorderColorB, 1)
  out.portrait.border.a = Number(general.portraitBorderColorA, 1)
  local portraitEdgeSoftnessLevel = min(15, max(0,
    floor((Number(conf.portraitEdgeSoftness, 0) / 2) + 0.5)))
  if out.portrait.shape == "BLIZZARD" or out.portrait.border.style ~= "NONE" then
    portraitEdgeSoftnessLevel = 0
  end
  out.portrait.edgeSoftnessLevel = portraitEdgeSoftnessLevel
  out.portrait.bg = out.portrait.bg or {}
  out.portrait.bg.enabled = conf.portraitBgEnabled == true
  out.portrait.bg.r = Number(general.portraitBgColorR, 0.05)
  out.portrait.bg.g = Number(general.portraitBgColorG, 0.05)
  out.portrait.bg.b = Number(general.portraitBgColorB, 0.05)
  out.portrait.bg.a = Shared.PortraitBgAlpha(conf.portraitBgAlpha, general.portraitBgColorA)
  out.portrait.bg.mode = Shared.NormalizePortraitBgColorMode(conf.portraitBgColorMode)
  -- Class and reaction tints follow the unit, so portrait events repaint them.
  out.portrait.bg.dynamic = out.portrait.bg.enabled and out.portrait.bg.mode ~= "CUSTOM"
end

local function ResolveUnitContext(db, unit)
  local key = UF.ConfigKeyForUnit(unit)
  local def = DEFAULTS[key] or DEFAULTS.player
  local conf = type(db[key]) == "table" and db[key] or {}
  if key == "targettarget" and type(db.targettarget) ~= "table" and type(db.tot) == "table" then
    conf = db.tot
  end
  local general = type(db.general) == "table" and db.general or {}
  local bars = type(db.bars) == "table" and db.bars or {}
  -- Arena frames reuse the boss stacked-layout model (same spacing/layout-mode
  -- keys), so both families resolve to the same container index here.
  local bossIndex = unit and (unit:match("^boss(%d+)$") or unit:match("^arena(%d+)$"))
  return key, def, conf, general, bars, bossIndex
end

--- Unit frames canonically store HP-text visibility in showHP. Older imports
--- may only carry showHPText, so use that alias strictly when the canonical
--- field is absent. Never let a stale alias override an explicit current value.
local function UnitHealthTextEnabled(conf)
  local enabled = conf.showHP
  if enabled == nil then enabled = conf.showHPText end
  return enabled ~= false
end

local function AdaptScreenPosition(conf, anchorFrameName, anchorToUnitframe, unitScale, dimensions)
  -- Only factory and explicitly tagged imports may adapt their positions.
  -- Existing MSUF profiles keep their saved offsets on scale changes.
  if type(conf) ~= "table" or conf.screenPositionMode ~= "relativeHeight" then return end
  if anchorFrameName and anchorFrameName ~= "" then
    if anchorFrameName ~= "UIParent" then return end
  elseif anchorToUnitframe and anchorToUnitframe ~= "" and anchorToUnitframe ~= "GLOBAL"
      and anchorToUnitframe ~= "global" and anchorToUnitframe ~= "FREE"
      and anchorToUnitframe ~= "UIParent" and anchorToUnitframe ~= "UI_Parent" then return end
  local height = UIParent and UIParent.GetHeight and UIParent:GetHeight()
  if MSUF.Util.IsSecret(height) or type(height) ~= "number" or height < 400 or height > 10000 then return end
  local previous = tonumber(conf.screenPositionHeight)
  if not (previous and previous >= 400 and previous <= 10000) then
    local settled = Config.ScreenPositionScaleSettled
    if settled == nil or not settled() then return end
  end
  local oldWidth = tonumber(conf.screenPositionWidth)
  local width = oldWidth and MSUF.ProfileFields.ScreenWidth()
  if oldWidth and not width then return end -- Never replace half the reference during a display transition.
  if previous and previous >= 400 and previous <= 10000 then
    -- Old strings measured height alone. Preserve their historical scaling
    -- unless it would move a side frame through the center. In that case the
    -- old height ratio implies the same aspect for this first conversion.
    if not oldWidth and unitScale and previous > height and (not conf.point or conf.point == "CENTER")
        and (not conf.relativePoint or conf.relativePoint == "CENTER") then
      local size = dimensions and dimensions.width or tonumber(conf.width or conf.frameWidth)
      local x = math.abs(tonumber(conf.offsetX or conf.x) or 0)
      if size and size > 0 and x >= size / 2 and x * height / previous <= size / 2 then
        width = MSUF.ProfileFields.ScreenWidth()
        if not width then return end
        oldWidth = width * previous / height
        conf.screenPositionWidth = oldWidth
      end
    end
    if math.abs(previous - height) > 0.01 or (width and math.abs(oldWidth - width) > 0.01) then
      MSUF.ProfileFields.ScaleScreenPlace(conf, height / previous, width, unitScale, dimensions)
    end
  end
  if oldWidth then conf.screenPositionWidth = width end
  conf.screenPositionHeight = height
end
Config.AdaptScreenPosition = AdaptScreenPosition

-- Adopt a local upgrade's reference only after its effective UI scale settles.
-- Nil already means no previous reference; no offsets or anchor choices change.
local function ClearUpgradeReference(owner)
  local height = type(owner) == "table" and tonumber(owner.screenPositionHeight)
  if height and height >= 400 and height <= 10000 then owner.screenPositionHeight, owner.screenPositionWidth = nil, nil end
end

function Config.PreserveUpgradePositions(profile)
  for key in pairs(DEFAULTS) do ClearUpgradeReference(profile[key]) end
  for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do ClearUpgradeReference(profile[key]) end
  local variants = type(profile.profileVariants) == "table" and profile.profileVariants.entries
  for _, entry in ipairs(type(variants) == "table" and variants or {}) do
    local patch = type(entry) == "table" and entry.patch
    if type(patch) == "table" and MSUF.ProfileFields.ValidatePatch(patch) then
      for _, field in ipairs(patch) do
        local path = field.path
        local scope = path[1]
        if DEFAULTS[scope] or scope == "gf_party" or scope == "gf_raid" or scope == "gf_mythicraid" then
          if #path == 2 and field.remove ~= true then
            local height = path[2] == "screenPositionHeight" and tonumber(field.value)
            if path[2] == "screenPositionWidth" or (height and height >= 400 and height <= 10000) then
              field.value, field.remove = nil, true
            end
          end
        end
      end
    end
  end
end

local function CompileUnitBase(out, unit, key, def, conf, general, bars, bossIndex)
  out.unit = unit
  out.key = key
  out.enabled = conf.enabled ~= false
  -- Classic: units the running client cannot produce (Era focus/boss/arena, TBC
  -- boss) compile disabled so no frame, castbar or preview is ever built for them.
  if IS_CLASSIC_FAMILY and out.enabled and not MSUF.Client.SupportsUnit(key) then
    out.enabled = false
  end
  out.width = Number(conf.width or conf.frameWidth, def.width)
  out.height = Number(conf.height or conf.frameHeight, def.height)
  local cooldownViewerAnchor
  out.anchorFrameName, out.anchorToUnitframe, cooldownViewerAnchor = ResolveAnchorSettings(conf, general)
  AdaptScreenPosition(conf, out.anchorFrameName, out.anchorToUnitframe, tonumber(general.msufUiScale) or 1, out)
  -- 5.77 stored Utility/Buff viewer positions as CENTER-to-CENTER offsets.
  -- Only EssentialCooldownViewer owns the specialized edge-anchor rules.
  -- Keep this distinction in the cold config compile so legacy coordinates
  -- retain their exact screen geometry without adding runtime event work.
  local essentialCooldownAnchor = cooldownViewerAnchor
    and out.anchorFrameName == "EssentialCooldownViewer"
  local ecvRule = essentialCooldownAnchor and Config.CooldownAnchorRule(key, conf, general) or nil
  if ecvRule then
    out.point = ecvRule[1]
    out.relativePoint = ecvRule[2]
  else
    out.point = conf.point or "CENTER"
    out.relativePoint = conf.relativePoint or out.point
  end
  local x, y = Number(conf.offsetX or conf.x, def.x), Number(conf.offsetY or conf.y, def.y)
  out.offsetX, out.offsetY = x, y
  if bossIndex then
    local dx, dy = BossLayoutDelta(conf, tonumber(bossIndex) or 1, def)
    x, y = x + dx, y + dy
  end
  if ecvRule then
    x = x + Number(ecvRule[3], 0)
    y = y + Number(ecvRule[4], 0)
  end
  out.x, out.y = x, y

  out.texture = TextureFromScope(conf, general)
  out.backgroundTexture = BackgroundTextureFromScope(conf, general, out.texture)
  out.backgroundAlpha = ResolveBgAlpha(general, bars, conf)
  if conf.showName ~= nil then
    out.showName = conf.showName == true
  else
    out.showName = def.showName ~= false
  end
  out.showHealthText = UnitHealthTextEnabled(conf)
  if conf.showPowerText ~= nil then
    out.showPowerText = conf.showPowerText ~= false
  elseif conf.showPower ~= nil then
    out.showPowerText = conf.showPower ~= false
  else
    out.showPowerText = true
  end
  -- Resolve the shared unit style at config compile time. Never use a legacy frame fontKey.
  local base = general.unitFrameText
  if type(base) ~= "table" or base.enabled ~= true then base = general end
  local family = conf.fontFamily
  out.font = type(family) == "string" and family ~= "" and FontKeyOwned(conf, "fontFamily")
    and MSUF.MSUF_GetFontPathForKey(family) or FontFromGlobal(base)
  out.fontFlags = ResolveFontFlags(base, conf)
  out.fontSize = Number(conf.fontSize or general.fontSize, 12)
  out.nameFontSize = Number(conf.nameFontSize or general.nameFontSize, out.fontSize)
  out.healthFontSize = Number(conf.hpFontSize or general.hpFontSize, out.fontSize)
  out.powerFontSize = Number(conf.powerFontSize or general.powerFontSize, out.fontSize)
  out.textColor = out.textColor or {}
  ResolveTextColor(base.useCustomFontColor and base or general, out.textColor)
  out.textColor.a = ResolveFontTextAlpha(base, conf)
  do
    local shadowEnabled, shadowAlpha, shadowX, shadowY = ResolveFontShadow(base, conf, out.fontFlags)
    out.fontShadow = shadowEnabled
    out.fontShadowAlpha = shadowAlpha
    out.fontShadowX = shadowX
    out.fontShadowY = shadowY
  end
end

local function CompileUnitText(out, db, unit, key, conf, general, bars)
  local text = out.text or {}
  out.text = text
  text.nameMouseover = conf.nameTextMouseover == true
  text.healthMouseover = conf.hpTextMouseover == true
  text.powerMouseover = conf.powerTextMouseover == true
  text.nameMouseoverFadeIn = math.min(2, math.max(0, Number(conf.nameTextMouseoverFadeIn, 0)))
  text.nameMouseoverFadeOut = math.min(2, math.max(0, Number(conf.nameTextMouseoverFadeOut, 0)))
  text.healthMouseoverFadeIn = math.min(2, math.max(0, Number(conf.hpTextMouseoverFadeIn, 0)))
  text.healthMouseoverFadeOut = math.min(2, math.max(0, Number(conf.hpTextMouseoverFadeOut, 0)))
  text.powerMouseoverFadeIn = math.min(2, math.max(0, Number(conf.powerTextMouseoverFadeIn, 0)))
  text.powerMouseoverFadeOut = math.min(2, math.max(0, Number(conf.powerTextMouseoverFadeOut, 0)))
  text.healthLeft = NormalizeHealthTextMode(conf.textLeft, "NONE")
  text.healthCenter = NormalizeHealthTextMode(conf.textCenter, "NONE")
  text.healthRight = NormalizeHealthTextMode(conf.textRight or conf.hpTextMode or general.hpTextMode, "CURPERCENT")
  text.healthLeftCustom = conf.textLeftCustom
  text.healthCenterCustom = conf.textCenterCustom
  text.healthRightCustom = conf.textRightCustom
  text.healthLeftHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol(conf, general, "hpTextLeftHidePercentSymbol")
  text.healthCenterHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol(conf, general, "hpTextCenterHidePercentSymbol")
  text.healthRightHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol(conf, general, "hpTextRightHidePercentSymbol")
  text.healthLeftFontSize = Shared.ResolveTextSlotFontSize(conf, general, "hpTextLeftFontSize", out.healthFontSize)
  text.healthCenterFontSize = Shared.ResolveTextSlotFontSize(conf, general, "hpTextCenterFontSize", out.healthFontSize)
  text.healthRightFontSize = Shared.ResolveTextSlotFontSize(conf, general, "hpTextRightFontSize", out.healthFontSize)
  if conf.hpTextReverse ~= nil then
    text.healthReverse = conf.hpTextReverse == true
  else
    text.healthReverse = general.hpTextReverse == true
  end
  text.healthDelimiter = conf.hpTextSeparator or general.hpTextSeparator or " - "
  text.healthPercentDecimals = (conf.healthTextDecimals == true or conf.hpTextDecimals == true) and 1 or 0
  text.healthAbsorbIcon = conf.hpAbsorbIcon == true
  text.healthLeftAbsorbIcon = conf.hpTextLeftAbsorbIcon
  text.healthCenterAbsorbIcon = conf.hpTextCenterAbsorbIcon
  text.healthRightAbsorbIcon = conf.hpTextRightAbsorbIcon
  if conf.hpFullValueShort ~= nil then
    text.healthShortNumbers = conf.hpFullValueShort == true
  else
    text.healthShortNumbers = general.useShortNumbers ~= false
  end
  text.nameAnchor = NormalizeUnitNameAnchor(conf.nameTextAnchor or conf.nameAnchor or general.nameTextAnchor or general.nameAnchor)
  text.nameX = Number(conf.nameOffsetX or conf.nameTextOffsetX or general.nameOffsetX or general.nameTextOffsetX, 4)
  local base = general.unitFrameText
  local fontBaselineOffset = ResolveFontBaselineOffset(type(base) == "table" and base.enabled == true and base or general, conf)
  text.nameY = Number(conf.nameOffsetY or conf.nameTextOffsetY or general.nameOffsetY or general.nameTextOffsetY, -4) + fontBaselineOffset
  text.healthX = Number(conf.hpOffsetX or conf.hpTextOffsetX or general.hpOffsetX or general.hpTextOffsetX, -4)
  text.healthY = Number(conf.hpOffsetY or conf.hpTextOffsetY or general.hpOffsetY or general.hpTextOffsetY, -4) + fontBaselineOffset
  ApplySideTextOffsets(text, "health", "hpText", "hp", text.healthX, text.healthY, conf, general)
  text.powerLeft = NormalizePowerTextMode(conf.powerTextLeft, "NONE")
  text.powerCenter = NormalizePowerTextMode(conf.powerTextCenter, "NONE")
  text.powerRight = NormalizePowerTextMode(conf.powerTextRight or conf.powerTextMode or general.powerTextMode, "CURPERCENT")
  -- Augmentation Evoker hands the Player Power bar to Ebon Might, whose remaining
  -- duration is written by Blizzard's native duration binding. Power value slots
  -- would keep whatever the last Mana update left behind, so drop them entirely
  -- and let the native text own the bar.
  if key == "player" and MSUF.ClassPowerOwnership and MSUF.ClassPowerOwnership.augEvoker == true then
    text.powerLeft, text.powerCenter, text.powerRight = "NONE", "NONE", "NONE"
  end
  text.powerLeftCustom = conf.powerTextLeftCustom
  text.powerCenterCustom = conf.powerTextCenterCustom
  text.powerRightCustom = conf.powerTextRightCustom
  text.powerLeftHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol(conf, general, "powerTextLeftHidePercentSymbol")
  text.powerCenterHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol(conf, general, "powerTextCenterHidePercentSymbol")
  text.powerRightHidePercentSymbol = Shared.ResolveTextSlotHidePercentSymbol(conf, general, "powerTextRightHidePercentSymbol")
  text.powerLeftFontSize = Shared.ResolveTextSlotFontSize(conf, general, "powerTextLeftFontSize", out.powerFontSize)
  text.powerCenterFontSize = Shared.ResolveTextSlotFontSize(conf, general, "powerTextCenterFontSize", out.powerFontSize)
  text.powerRightFontSize = Shared.ResolveTextSlotFontSize(conf, general, "powerTextRightFontSize", out.powerFontSize)
  text.powerDelimiter = conf.powerTextSeparator or general.powerTextSeparator or text.healthDelimiter
  text.powerX = Number(conf.powerOffsetX or conf.powerTextOffsetX or general.powerOffsetX or general.powerTextOffsetX, -4)
  text.powerY = Number(conf.powerOffsetY or conf.powerTextOffsetY or general.powerOffsetY or general.powerTextOffsetY, 4) + fontBaselineOffset
  ApplySideTextOffsets(text, "power", "powerText", "power", text.powerX, text.powerY, conf, general)
  text.nameLayer = ClampStatusLayer(conf.nameTextLayer or general.nameTextLayer, 5)
  text.healthLayer = ClampStatusLayer(conf.hpTextLayer or conf.textLayer or general.hpTextLayer or general.textLayer, 5)
  text.powerLayer = ClampStatusLayer(conf.powerTextLayer or general.powerTextLayer, 2)
  ResolveNameShortening(db, general, conf, unit, text)
  local customR, customG, customB
  text.nameClassColor, text.nameNpcColor, text.nameNpcClassColor, customR, customG, customB =
    ResolveNameColorFlags(general, conf)
  ApplyNpcTypeFlags(text, general, "npcTypeColorText", unit)
  local nameCustomColor
  if customR then
    -- ResolveUnit wipes the spec table before every compile, which nils out.text
    -- as well, so `text` is a fresh table here and this color table really is
    -- allocated again on each compile. The nil-check is a correctness guard for
    -- a caller that compiles into a table nobody wiped, not a no-allocation
    -- guarantee. Compiling a unit spec is a cold path (profile/option changes).
    nameCustomColor = text.nameCustomColor
    if not nameCustomColor then
      nameCustomColor = {}
      text.nameCustomColor = nameCustomColor
    end
    nameCustomColor.r, nameCustomColor.g, nameCustomColor.b, nameCustomColor.a = customR, customG, customB, out.textColor.a
    -- An explicit per-frame color has to beat the global NPC-type name rule,
    -- which NameTextColor checks before it honors the override. Only this
    -- frame's text flag is cleared; the global setting stays untouched.
    text.npcTypeColorText = false
  end
  text.nameNpcTint = not nameCustomColor and Shared.ResolveNPCNameTint(general, conf) or nil
  ResolveToTInline(db, general, unit, text)
  Shared.ResolveValueTextColors(text, general, conf, out.textColor.a)
  text.directLayout = conf.directTextLayout == true
  if text.directLayout == true then
    CopyDirectTextLayout(text, conf)
    text.directNameWidth = max(0, min(out.width, Number(conf.directNameWidth, 0)))
    local npcTypeNameColor = NPCTypeTextColorEnabled(text)
    if text.nameClassColor ~= true and text.nameNpcColor ~= true and text.nameNpcClassColor ~= true and not npcTypeNameColor then
      text.nameColor = nameCustomColor or text.directNameColor
    else
      text.nameColor = nil
    end
  else
    text.nameColor = nameCustomColor
    ClearDirectTextLayout(text)
    text.directNameWidth = nil
  end
  if text.inlineToT then
    local color = text.nameColor
    text.inlineToT.targetNameColorR = color and color.r
    text.inlineToT.targetNameColorG = color and color.g
    text.inlineToT.targetNameColorB = color and color.b
  end
  if conf.powerFullValueShort ~= nil then
    text.shortNumbers = conf.powerFullValueShort == true
  else
    text.shortNumbers = general.useShortNumbers ~= false
  end
  text.hidePercentSymbol = general.hidePercentSymbol == true
end

local function PetFrameColorEnabled(general)
  -- The color picker has no separate enable toggle. As in the legacy runtime,
  -- a complete stored RGB tuple is the opt-in signal for the pet override.
  return type(general.petFrameColorR) == "number"
    and type(general.petFrameColorG) == "number"
    and type(general.petFrameColorB) == "number"
end

-- A frame's own One color: all three channels set. Unset, the frame follows the All frames color (general.unifiedBar*).
local function OwnHealthColor(conf)
  return type(conf.healthBarColorR) == "number" and type(conf.healthBarColorG) == "number"
    and type(conf.healthBarColorB) == "number"
end

local function CompileUnitHealth(out, db, conf, general, bars, gloss)
  local health = out.health or {}
  out.health = health
  -- A unit health texture is independent of the shared art used by its other bars.
  health.texture = Shared.ResolveUnitHealthTexture(conf, out.texture)
  local backgroundKey = general.barBackgroundTexture or general.barBgTexture
  local fallback = conf.healthBarTexture and (backgroundKey == nil or backgroundKey == "") and health.texture or out.backgroundTexture
  health.backgroundTexture = conf.healthBarBackgroundTexture and MSUF.Media.ResolveTextureCandidate(conf.healthBarBackgroundTexture) or fallback
  health.reverse = conf.reverseFillBars == true
  health.vertical = conf.verticalFillBars == true
  -- Loss, heal and edge style with the legacy fill switches as fallback, and
  -- the style colours (MSUF_UF_Elements_LossFx.lua); sets health.smooth and
  -- health.chunked too.
  MSUF.UFBarTextCommon.ResolveHealthChange(conf, health, general)
  health.lossR = Clamp01(general.healthLossColorR, 1)
  health.lossG = Clamp01(general.healthLossColorG, 0.55)
  health.lossB = Clamp01(general.healthLossColorB, 0.08)
  local mode = ResolveUnitBarMode(conf, general)
  health.gradientPreset = (mode == "healthclassic" or mode == "classred") and mode or nil
  health.mode = health.gradientPreset and "gradient" or mode
  health.gradient = general.enableHealthGradient ~= false
  health.gradientLowR = Number(general.healthGradientLowR, 1)
  health.gradientLowG = Number(general.healthGradientLowG, 0)
  health.gradientLowB = Number(general.healthGradientLowB, 0)
  health.gradientMidR = Number(general.healthGradientMidR, 1)
  health.gradientMidG = Number(general.healthGradientMidG, 1)
  health.gradientMidB = Number(general.healthGradientMidB, 0)
  health.gradientHighR = Number(general.healthGradientHighR, 0)
  health.gradientHighG = Number(general.healthGradientHighG, 1)
  health.gradientHighB = Number(general.healthGradientHighB, 0)
  CompileBarMaterials(health, conf, general, "health", gloss)
  ApplyNpcTypeFlags(health, general, "npcTypeColorBar", out.key)
  -- Boss frames keep reaction coloring (hostile red / friendly green). The
  -- optional NPC class-color override only applies to non-boss NPC frames.
  health.npcClassColorBar = general.npcClassColorBar == true and out.key ~= "boss"
  health.petColorEnabled = PetFrameColorEnabled(general)
  health.petR = Number(general.petFrameColorR, 0)
  health.petG = Number(general.petFrameColorG, 0.8)
  health.petB = Number(general.petFrameColorB, 0)
  health.petUsePlayerClassColor = out.key == "pet" and general.petFrameUsePlayerClassColor == true or false
  if health.petUsePlayerClassColor then
    health.petPlayerClassR, health.petPlayerClassG, health.petPlayerClassB = ResolveClassColor(db, PlayerClassToken())
  else
    health.petPlayerClassR, health.petPlayerClassG, health.petPlayerClassB = nil, nil, nil
  end
  if health.mode == "unified" and OwnHealthColor(conf) then
    CopyColor(health, conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB, 1)
  elseif health.mode == "unified" then
    CopyColor(health, general.unifiedBarR or 0.1, general.unifiedBarG or 0.6, general.unifiedBarB or 0.9, 1)
  elseif health.mode == "dark" then
    ResolveDarkColor(general, health)
  else
    CopyColor(health, general.unifiedBarR or 0.1, general.unifiedBarG or 0.6, general.unifiedBarB or 0.9, 1)
  end
  health.background = ResolveHealthBackground(general, bars, health, health.background or {}, conf)
  health.backgroundFillMode = ResolveBarBackgroundFillMode(general)
  health.backgroundColorMode = ResolveBarBackgroundColorMode(general)
  health.backgroundMatchHealth = health.backgroundColorMode == "match_health"
  health.backgroundClassColor = health.backgroundColorMode == "class"
  return health
end

local function CompileUnitTempMaxHealth(out, conf, general, key)
  local cfg = out.tempMaxHealth or {}
  out.tempMaxHealth = cfg
  local test = AbsorbTextureTestEnabledForScope(key, "tempMaxHealth")
  cfg.test = test == true
  cfg.enabled = ScopedValue(conf, general, "tempMaxHealthEnabled", false) == true or cfg.test
  cfg.texture = Shared.ResolveStatusbarTextureKey(
    ScopedValue(conf, general, "tempMaxHealthTexture", ""), out.texture)
  cfg.r = Clamp01(ScopedValue(conf, general, "tempMaxHealthColorR", 0.70), 0.70)
  cfg.g = Clamp01(ScopedValue(conf, general, "tempMaxHealthColorG", 0.10), 0.10)
  cfg.b = Clamp01(ScopedValue(conf, general, "tempMaxHealthColorB", 0.10), 0.10)
  cfg.a = Clamp01(ScopedValue(conf, general, "tempMaxHealthOpacity", 1), 1)
  cfg.backgroundAlpha = Clamp01(ScopedValue(conf, general, "tempMaxHealthBackgroundOpacity", 0.65), 0.65)
end

local function CompileUnitPower(out, unit, key, conf, general, bars, health, gloss, colors)
  local power = out.power or {}
  out.power = power
  power.enabled = PowerEnabled(unit, key, conf, bars)
  power.hideMissingResource = conf.powerHideMissingResource == true
  power.height = Number(conf.powerBarHeight or bars.powerBarHeight, 3)
  power.texture = PowerTextureFromScope(conf, bars, out.texture)
  power.backgroundTexture = PowerBackgroundTextureFromScope(conf, bars, out.backgroundTexture)
  local text = out.text
  power.realtimeText = unit == "player"
    and out.enabled ~= false
    and out.showPowerText == true
    and bars.realtimePowerText == true
    and text ~= nil
    and (PowerTextModeNeedsValueTicks(text.powerLeft)
      or PowerTextModeNeedsValueTicks(text.powerCenter)
      or PowerTextModeNeedsValueTicks(text.powerRight))
    or false
  power.alpha = conf.opacityEnabled == false and 1 or Clamp01(conf.powerBarAlpha, 1)
  power.mode = ResolvePowerMode(general)
  -- All units in this refresh use the same read-only profile palette.
  power.colors = colors or {}
  if not colors then
    CopyPowerColorOverrides(power.colors, general.powerColorOverrides)
    CopyPowerColorOverrides(power.colors, general.classPowerColorOverrides, true)
  end
  if conf.embedPowerBarIntoHealth ~= nil then
    power.embed = conf.embedPowerBarIntoHealth == true
  elseif bars.embedPowerBarIntoHealth ~= nil then
    power.embed = bars.embedPowerBarIntoHealth == true
  else
    power.embed = true
  end
  power.detached = conf.powerBarDetached == true
  power.detachedWidth = Number(conf.detachedPowerBarWidth, out.width)
  -- Same value without the frame-width fallback: nil means the Detached width
  -- was never configured. Class Resource width sync consults it so a width the
  -- user actually set stays authoritative when no Class Resource bar exists.
  power.detachedWidthExplicit = Number(conf.detachedPowerBarWidth, nil)
  power.detachedHeight = Number(conf.detachedPowerBarHeight, power.height)
  power.orbSize = Number(conf.detachedPowerOrbSize, 54)
  if power.orbSize < 20 then
    power.orbSize = 20
  elseif power.orbSize > 160 then
    power.orbSize = 160
  end
  power.detachedX = Number(conf.detachedPowerBarOffsetX, 0)
  power.detachedY = Number(conf.detachedPowerBarOffsetY, -4)
  power.detachedAnchorMode = tostring(conf.detachedPowerBarAnchorMode or "CENTER"):upper()
  power.detachedLevel = ClampStatusLayer(conf.detachedPowerBarFrameLevelOffset, 6)
  power.textOnDetached = conf.detachedPowerBarTextOnBar == true
  -- Text that stands on the detached bar shares at least the Layer of that bar, or the fill covers it.
  if power.enabled and power.detached and power.textOnDetached then
    text.powerLayer = max(text.powerLayer, power.detachedLevel)
  end
  power.detachedSyncClass = key == "player" and conf.detachedPowerBarSyncClassPower ~= false
  power.detachedAnchorClass = key == "player" and conf.detachedPowerBarAnchorToClassPower == true
  power.detachedScreen = key == "player" and power.detached and not power.detachedAnchorClass
  power.detachedOriginX = power.detachedScreen and Number(conf.detachedPowerBarOriginX, nil) or nil
  power.detachedOriginY = power.detachedScreen and Number(conf.detachedPowerBarOriginY, nil) or nil
  power.detachedClassWidth = ClassPowerFallbackWidth(out, bars)
  power.detachedClassWidthFrameName = CooldownWidthFrameName(bars.classPowerWidthMode)
  power.detachedWidthFrameName = CooldownWidthFrameName(Shared.DetachedPowerWidthMode(key, conf, bars))
  power.shape = (key == "player" and power.detached == true) and ResolveDetachedPowerShape(conf, bars) or "BAR"
  power.borderEnabled = Bool(conf.powerBarBorderEnabled, bars.powerBarBorderEnabled == true)
  power.borderThickness = Number(conf.powerBarBorderThickness or bars.powerBarBorderThickness or bars.powerBarBorderSize, 1)
  if power.borderThickness < 0 then
    power.borderThickness = 0
  elseif power.borderThickness > 10 then
    power.borderThickness = 10
  end
  -- Class Resources owns the outline of every detached Player power shape,
  -- including BAR. Other units keep their per-unit power border controls.
  power.detachedOutline = key == "player"
    and Number(bars.detachedPowerBarOutline, power.borderThickness)
    or nil
  if power.detachedOutline ~= nil then
    if power.detachedOutline < 0 then
      power.detachedOutline = 0
    elseif power.detachedOutline > 8 then
      power.detachedOutline = 8
    end
  end
  -- The unit's own power border colour wins; unset, it follows the frame outline colour.
  power.borderR = Number(conf.powerBarBorderColorR, Number(ScopedValue(conf, general, "barOutlineColorR", general.barBorderR), 0))
  power.borderG = Number(conf.powerBarBorderColorG, Number(ScopedValue(conf, general, "barOutlineColorG", general.barBorderG), 0))
  power.borderB = Number(conf.powerBarBorderColorB, Number(ScopedValue(conf, general, "barOutlineColorB", general.barBorderB), 0))
  power.borderA = Number(ScopedValue(conf, general, "barOutlineColorA", general.barBorderA), 1)
  if power.mode == "unified" then
    CopyColor(power, general.unifiedBarR or 0.1, general.unifiedBarG or 0.6, general.unifiedBarB or 0.9, 1)
  elseif power.mode == "dark" then
    ResolveDarkColor(general, power)
  elseif power.mode == "static" then
    CopyColor(power, general.powerBarColorR or 0.1, general.powerBarColorG or 0.35, general.powerBarColorB or 0.95, 1)
  else
    CopyColor(power, 0.1, 0.35, 0.95, 1)
  end
  power.background = ResolvePowerBackground(general, bars, health, power.background or {}, conf)
  power.backgroundMatchHealth = general.powerBarBgMatchBarColor == true or bars.powerBarBgMatchBarColor == true
  CompileBarMaterials(power, conf, general, "power", gloss)
  Shared.ResolvePowerFill(power, conf.powerFillDirection, health.vertical, health.reverse)
  power.lossR = Clamp01(general.powerLossColorR, 0.70)
  power.lossG = Clamp01(general.powerLossColorG, 0.90)
  power.lossB = Clamp01(general.powerLossColorB, 1)
  if conf.powerChunkedFill ~= nil then
    power.chunked = conf.powerChunkedFill == true
  else
    power.chunked = unit == "player" and bars.chunkedPowerBar == true or false
  end
  if conf.powerSmoothFill ~= nil then
    power.smooth = conf.powerSmoothFill == true and power.chunked ~= true
  else
    power.smooth = unit == "player" and bars.smoothPowerBar == true and power.chunked ~= true or false
  end
  power.frequent = power.realtimeText or (unit == "player" and out.enabled ~= false and power.enabled and power.smooth)
end

local function CompileUnitPrediction(out, conf, general, key)
  local pred = out.prediction or {}
  out.prediction = pred
  local absorbEnabled = ScopedValue(conf, general, "enableAbsorbBar", nil)
  if absorbEnabled == nil then
    local absorbMode = Number(ScopedValue(conf, general, "absorbTextMode", nil), nil)
    absorbEnabled = absorbMode == nil or absorbMode == 2 or absorbMode == 3
  end
  pred.absorb = absorbEnabled ~= false
  local legacyHealEnabled = general.showSelfHealPrediction == true or general.enableHealPrediction == true
  pred.heal = ScopedValue(conf, general, "healPredEnabled", legacyHealEnabled) == true
  pred.healAllHealers = ScopedValue(conf, general, "healPredAllHealers", false) == true
  pred.healAbsorb = ScopedValue(conf, general, "healAbsorbEnabled", true) ~= false
  pred.healTest = AbsorbTextureTestEnabledForScope(key, "heal")
  pred.absorbTest = AbsorbTextureTestEnabledForScope(key, "absorb")
  pred.healAbsorbTest = AbsorbTextureTestEnabledForScope(key, "healAbsorb")
  pred.test = pred.healTest == true or pred.absorbTest == true or pred.healAbsorbTest == true
  if pred.healTest == true then pred.heal = true end
  if pred.absorbTest == true then pred.absorb = true end
  if pred.healAbsorbTest == true then pred.healAbsorb = true end
  pred.enabled = pred.heal == true or pred.absorb == true or pred.healAbsorb == true
  pred.texture = out.texture
  local follow, right = Shared.ABSORB_ANCHOR.FOLLOW_HP, Shared.ABSORB_ANCHOR.RIGHT
  pred.healAnchorMode = Number(ScopedValue(conf, general, "healPredAnchorMode", follow), follow)
  pred.absorbAnchorMode = Number(ScopedValue(conf, general, "absorbAnchorMode", right), right)
  pred.healAbsorbAnchorMode = Number(ScopedValue(conf, general, "healAbsorbAnchorMode", follow), follow)
  pred.healHeight = max(0, min(100, Number(ScopedValue(conf, general, "healPredictionBarHeight", 0), 0)))
  pred.healOffsetY = max(-100, min(100, Number(ScopedValue(conf, general, "healPredictionBarOffsetY", 0), 0)))
  pred.absorbHeight = max(0, min(100, Number(ScopedValue(conf, general, "absorbBarHeight", 0), 0)))
  pred.absorbOffsetY = max(-100, min(100, Number(ScopedValue(conf, general, "absorbBarOffsetY", 0), 0)))
  pred.healAbsorbHeight = max(0, min(100, Number(ScopedValue(conf, general, "healAbsorbBarHeight", 0), 0)))
  pred.healAbsorbOffsetY = max(-100, min(100, Number(ScopedValue(conf, general, "healAbsorbBarOffsetY", 0), 0)))
  pred.overAbsorbOverlay = ScopedValue(conf, general, "overAbsorbOverlay", false) == true
  pred.fullHealthAbsorbStripe = ScopedValue(conf, general, "fullHealthAbsorbStripe", false) == true
  pred.texture = ScopedValue(conf, general, "healPredictionBarTexture", out.texture)
  pred.absorbTexture = ScopedValue(conf, general, "absorbBarTexture", nil)
  pred.healAbsorbTexture = ScopedValue(conf, general, "healAbsorbBarTexture", nil)
  FillPredictionColors(pred, general, conf, ScopedValue, Number)
end

local function CompileUnitDispel(out, conf, general)
  -- These controls live on the individual Player/Target/Focus/Boss pages and
  -- are independent of the Bars override gate.  general.* is retained only as
  -- a compatibility fallback for profiles predating per-unit ownership.
  local function UnitDispelValue(key, fallback)
    if conf and conf[key] ~= nil then return conf[key] end
    if general and general[key] ~= nil then return general[key] end
    return fallback
  end
  local dispel = out.dispel or {}
  out.dispel = dispel
  dispel.r = 0.25
  dispel.g = 0.75
  dispel.b = 1
  dispel.a = 1
  local overlay = out.dispelOverlay or {}
  out.dispelOverlay = overlay
  overlay.enabled = UnitDispelValue("unitDispelOverlayEnabled", false) == true
  overlay.trigger = NormalizeDispelOverlayTrigger(UnitDispelValue("unitDispelOverlayTrigger", "BORDER"))
  overlay.style = NormalizeDispelOverlayStyle(UnitDispelValue("unitDispelOverlayStyle", "FULL"))
  overlay.onHealth = UnitDispelValue("unitDispelOverlayOnHealth", true) ~= false
  overlay.alpha = Clamp01(UnitDispelValue("unitDispelOverlayAlpha", 0.35), 0.35)
  -- Dispel-type symbol indicator. Auras3 normalizes/clamps every field, so this
  -- only has to forward the raw scoped values.
  local symbol = out.dispelSymbol or {}
  out.dispelSymbol = symbol
  symbol.enabled = UnitDispelValue("unitDispelSymbolEnabled", false) == true
  symbol.style = UnitDispelValue("unitDispelSymbolStyle", "BLIZZARD")
  symbol.mode = UnitDispelValue("unitDispelSymbolMode", "ALL")
  symbol.trigger = UnitDispelValue("unitDispelSymbolTrigger", "BORDER")
  symbol.size = UnitDispelValue("unitDispelSymbolSize", 14)
  symbol.spacing = UnitDispelValue("unitDispelSymbolSpacing", 2)
  symbol.growth = UnitDispelValue("unitDispelSymbolGrowth", "RIGHT")
  symbol.anchor = UnitDispelValue("unitDispelSymbolAnchor", "TOPRIGHT")
  symbol.x = UnitDispelValue("unitDispelSymbolX", 0)
  symbol.y = UnitDispelValue("unitDispelSymbolY", 0)
  symbol.alpha = Clamp01(UnitDispelValue("unitDispelSymbolAlpha", 1), 1)
  symbol.layer = UnitDispelValue("unitDispelSymbolLayer", 8)
  symbol.strata = UnitDispelValue("unitDispelSymbolStrata", "AUTO")
end

local function CompileUnitBorder(out, conf, general, bars)
  local border = out.border or {}
  out.border = border
  local outlineThickness = ScopedValue(conf, bars, "barOutlineThickness")
  if outlineThickness == nil then
    outlineThickness = general.useBarBorder == false and 0 or 1
  end
  border.thickness = Number(outlineThickness, 1)
  border.enabled = bars.showBarBorder ~= false and border.thickness > 0
  local outlineLayer = ScopedValue(conf, bars, "barOutlineLayer")
  border.layer = max(0, min(30, floor((tonumber(outlineLayer) or 0) + 0.5)))
  border.strata = Shared.NormalizeFrameOutlineStrata(
    ScopedValue(conf, bars, "barOutlineStrata"))
  -- Optional typed outline media. True borders use eight-piece edgeFile
  -- geometry; statusbar textures keep the historic four stretched edges.
  -- Rounded and slanted frames draw both as masked rings along their shape.
  border.textureMode, border.textureKey, border.texture = nil, nil, nil
  local outlineTextureKey = ScopedValue(conf, bars, "barOutlineTexture")
  local styles = MSUF.BorderStyles or MSUF.Require("MSUF_BorderStyles", CONFIG_FILE)
  if type(outlineTextureKey) == "string" and outlineTextureKey ~= "" then
    border.textureMode, border.textureKey, border.texture = styles.ResolveFrame(outlineTextureKey)
  end
  border.textureInside = border.textureMode == styles.FRAME_BORDER and ScopedValue(conf, bars, "barOutlineInside", false) == true
  border.r = Number(ScopedValue(conf, general, "barOutlineColorR", general.barBorderR), 0)
  border.g = Number(ScopedValue(conf, general, "barOutlineColorG", general.barBorderG), 0)
  border.b = Number(ScopedValue(conf, general, "barOutlineColorB", general.barBorderB), 0)
  border.a = Number(ScopedValue(conf, general, "barOutlineColorA", general.barBorderA), 1)
  border.classColor = ScopedValue(conf, bars, "barOutlineClassColor", false) == true
  border.highlightThickness = Number(
    ScopedValue(conf, general, "highlightBorderThickness",
      bars.highlightBorderThickness or general.highlightBorderThickness),
    border.thickness)
  border.aggroR = Number(general.hlAggroColorR or general.aggroBorderColorR or general.aggroBorderR, 1.00)
  border.aggroG = Number(general.hlAggroColorG or general.aggroBorderColorG or general.aggroBorderG, 0.55)
  border.aggroB = Number(general.hlAggroColorB or general.aggroBorderColorB or general.aggroBorderB, 0.00)
  border.purgeR = Number(general.hlPurgeColorR or general.purgeBorderColorR, 1.00)
  border.purgeG = Number(general.hlPurgeColorG or general.purgeBorderColorG, 0.85)
  border.purgeB = Number(general.hlPurgeColorB or general.purgeBorderColorB, 0.00)
  local bossColor = general.bossTargetHighlightColor
  border.bossTargetR = Number(type(bossColor) == "table" and bossColor[1], 1.00)
  border.bossTargetG = Number(type(bossColor) == "table" and bossColor[2], 0.82)
  border.bossTargetB = Number(type(bossColor) == "table" and bossColor[3], 0.00)
  border.prioEnabled, border.prioOrder = CompileBorderPriority(conf, general)
  local legacyDispelBorder = general.dispelBorderEnabled == true or general.hlDispelBorderEnabled == true
  if general.dispelBorderEnabled == nil and general.hlDispelBorderEnabled == nil then
    legacyDispelBorder = true
  end
  border.aggro = Config.AggroBorderEnabled(general, ScopedValue(conf, general, "aggroOutlineMode", nil))
  border.dispel = OutlineModeEnabled(ScopedValue(conf, general, "dispelOutlineMode", nil),
    legacyDispelBorder)
  border.dispelTrigger = NormalizeDispelDetectTrigger(ScopedValue(conf, general, "dispelBorderTrigger", "DISPEL_TYPE"))
  local dispelShowOn = ScopedValue(conf, general, "dispelBorderShowOn", "BOTH")
  border.dispelShowOn = (dispelShowOn == "FRIENDLY" or dispelShowOn == "ENEMY") and dispelShowOn or "BOTH"
  border.purge = OutlineModeEnabled(ScopedValue(conf, general, "purgeOutlineMode", nil),
    general.purgeBorderEnabled == true or general.hlPurgeBorderEnabled == true)
  border.bossTarget = OutlineModeEnabled(ScopedValue(conf, general, "bossTargetOutlineMode", nil),
    general.bossTargetHighlightEnabled ~= false)
  border.bossTargetStyle = MSUF.BossTargetIndicator and MSUF.BossTargetIndicator.Style(general) or "BORDER"
  border.bossTargetSize = max(8, min(96, Number(conf.bossTargetIndicatorSize, 24)))
  border.bossTargetAnchor = conf.bossTargetIndicatorAnchor or "LEFT"
  border.bossTargetDirection = conf.bossTargetIndicatorDirection or "RIGHT"
  border.bossTargetLayout = conf.bossTargetIndicatorLayout or "SINGLE"
  border.bossTargetMultipleOnly = conf.bossTargetMultipleOnly == true
  border.bossTargetX = Number(conf.bossTargetIndicatorOffsetX, -28)
  border.bossTargetY = Number(conf.bossTargetIndicatorOffsetY, 0)
end

local function CompileUnitBindings(out, unit, key, general, bars, barOnly)
  out.auras = out.auras or {}
  local A3 = MSUF.MSUF_Auras3
  out.auras.enabled = (not barOnly and A3 and A3.UnitFrameAuraEnabled and A3.UnitFrameAuraEnabled(unit, out) == true)
    or (out.border and out.border.dispel == true)
    or (out.border and out.border.purge == true and (unit == "target" or unit == "focus"))
    or (out.dispelOverlay and out.dispelOverlay.enabled == true)
    or (out.dispelSymbol and out.dispelSymbol.enabled == true)
    or false

  out.castbar = out.castbar or {}
  out.castbar.enabled = CastbarEnabled(unit, general)

  out.classPower = out.classPower or {}
  out.classPower.enabled = key == "player" and bars.showClassPower ~= false or key == "target" and bars.showTargetClassPower == true
end

--- ResolveUnit is the main DB-to-runtime-spec compiler for one unit token.
--- Keep it deterministic and side-effect-light: frame creation, region updates,
--- and event registration happen in Factory/Core after this spec exists.
local function ResolveUnit(db, unit, out, barOnly, previous)
  out = out or {}
  local key, def, conf, general, bars, bossIndex = ResolveUnitContext(db, unit)
  local healthGloss = out.health and out.health.barGloss
  -- A stacked slot may still share its old power gloss with untouched siblings.
  local powerGloss = not bossIndex and out.power and out.power.barGloss or nil
  wipe(out)
  CompileUnitBase(out, unit, key, def, conf, general, bars, bossIndex)
  local health = CompileUnitHealth(out, db, conf, general, bars, healthGloss)

  -- Only a full refresh passes its preceding, freshly compiled spec. Boss and
  -- arena siblings use one set of presentation settings per stack. Position,
  -- bindings, health gradient caches and the writable status role stay private.
  if bossIndex and previous and previous.key == key then
    out.text, out.power = previous.text, previous.power
    out.tempMaxHealth, out.prediction = previous.tempMaxHealth, previous.prediction
    out.dispel, out.dispelOverlay, out.dispelSymbol = previous.dispel, previous.dispelOverlay, previous.dispelSymbol
    out.border, out.portrait = previous.border, previous.portrait
    out.status = {}
    for field, value in pairs(previous.status) do out.status[field] = value end
  else
    CompileUnitText(out, db, unit, key, conf, general, bars)
    CompileUnitTempMaxHealth(out, conf, general, key)
    CompileUnitPower(out, unit, key, conf, general, bars, health, powerGloss, previous and previous.power.colors)
    CompileUnitPrediction(out, conf, general, key)
    CompileUnitDispel(out, conf, general)
    CompileUnitBorder(out, conf, general, bars)
    CompileUnitPortrait(out, conf, general)
    if key == "boss" and out.border and MSUF.BossTargetIndicator then
      out.border.bossTargetLeftExtent, out.border.bossTargetRightExtent = MSUF.BossTargetIndicator.PortraitExtents(out)
    end
    CompileUnitStatus(out, conf, general, key)
  end
  out.alpha = Shared.CompileAlpha({}, conf)
  CompileRange(out, conf, general, key)
  CompileLoadConditions(out, conf)
  CompileUnitBindings(out, unit, key, general, bars, barOnly)

  return out
end

Config.specs = Config.specs or {}

local function ConfigInCombat()
  return InCombatLockdown and InCombatLockdown()
end

-- Shared typography for optional text consumers; use the unit compiler's
-- getters so font flags, shadow metrics and legacy name formats stay identical.
function Config.ResolveSharedFont(out, scope)
  local db = EnsureDB()
  local general = db.general or {}
  local conf = scope == "nameplates" and db.nameplates or nil
  out.font = conf and FontKeyOwned(conf, "fontKey") and conf.fontKey
    and MSUF.MSUF_GetFontPathForKey(conf.fontKey) or FontFromGlobal()
  out.fontFlags = ResolveFontFlags(general, conf)
  out.characterNameParts = general.characterNameParts
  out.fontBaselineOffset = Number(conf and FontKeyOwned(conf, "fontBaselineOffset") and conf.fontBaselineOffset, Number(general.fontBaselineOffset, 0))
  out.fontSize = Number(conf and FontKeyOwned(conf, "fontSize") and conf.fontSize, Number(general.fontSize, 12))
  out.nameFontSize = Number(conf and FontKeyOwned(conf, "nameFontSize") and conf.nameFontSize, Number(general.nameFontSize, out.fontSize))
  out.fontTextAlpha = ResolveFontTextAlpha(general, conf)
  out.fontShadow, out.fontShadowAlpha, out.fontShadowX, out.fontShadowY = ResolveFontShadow(general, conf, out.fontFlags)
  ResolveNameShortening(db, general, conf, "nameplates", out)
  local mode = out.nameFormat or (out.nameShorten and "CUT" or "FULL")
  out.nameDisplayFormat, out.nameDisplayMax, out.nameDisplayDots, out.nameDisplaySide =
    MSUF.UFText.DescribeNameFormat(mode, out.nameShortenMax, out.nameShortenDots, out.nameShortenSide)
  out.textColor = out.textColor or {}
  ResolveTextColor(general, out.textColor)
  if conf and FontKeyOwned(conf, "fontColorR") and conf.fontColorR ~= nil then
    CopyColor(out.textColor, Number(conf.fontColorR, 1), Number(conf.fontColorG, 1), Number(conf.fontColorB, 1), 1)
  end
  out.textColor.a = out.fontTextAlpha
  out.text = out.text or {}
  local text = out.text
  ApplyNpcTypeFlags(text, general, "npcTypeColorText", "nameplates")
  out.key, out.health = "nameplates", out.health or {}
  local r, g, b
  text.nameClassColor, text.nameNpcColor, text.nameNpcClassColor, r, g, b = ResolveNameColorFlags(general, conf)
  if r then
    text.nameCustomColor = text.nameCustomColor or {}
    CopyColor(text.nameCustomColor, r, g, b, out.fontTextAlpha)
    text.nameColor = text.nameCustomColor
    text.npcTypeColorText = false
  else
    text.nameCustomColor, text.nameColor = nil, nil
  end
  return out
end

function Config.ResolveNameplateFont(out)
  return Config.ResolveSharedFont(out, "nameplates")
end

function Config.BossLayoutDelta(conf, index)
  return BossLayoutDelta(conf, index, DEFAULTS.boss)
end

function Config.BossLayoutOffset(conf, index)
  return BossOffset(conf, index, DEFAULTS.boss)
end

--- Full refresh recompiles every managed unit spec. This is a cold/warm
--- operation for profile changes, option edits, and explicit rebuild requests;
--- do not call it from UNIT_HEALTH/POWER/AURA style gameplay events.
function Config.Refresh()
  if ConfigInCombat() then
    Config.dirty = true
    return Config.specs
  end
  local db = EnsureDB()
  local previous
  for i = 1, #UF.unitOrder do
    local unit = UF.unitOrder[i]
    previous = ResolveUnit(db, unit, Config.specs[unit], nil, previous)
    Config.specs[unit] = previous
  end
  Config.serial = (Config.serial or 0) + 1
  Config.dirty = nil
  return Config.specs
end

ExportPublic("MSUF_SetCurrentProfileScreenReferenceHeight", function(height)
  height = tonumber(height)
  if ConfigInCombat() or not height or height < 400 or height > 10000 then return false end
  local db = EnsureDB()
  for i = 1, #UF.unitOrder do
    local conf = db[UF.ConfigKeyForUnit(UF.unitOrder[i])]
    if type(conf) == "table" and (conf.offsetX ~= nil or conf.offsetY ~= nil or conf.x ~= nil or conf.y ~= nil) then
      conf.screenPositionHeight, conf.screenPositionWidth = height, nil
      conf.screenPositionMode = "relativeHeight"
    end
  end
  for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }) do
    local conf = db[key]
    if type(conf) == "table" and (conf.offsetX ~= nil or conf.offsetY ~= nil) then
      conf.screenPositionHeight, conf.screenPositionWidth = height, nil
      conf.screenPositionMode = "relativeHeight"
    end
  end
  Config.Refresh()
  local success = true
  if UF.spawned and UF.Factory and UF.Factory.ForceReanchor then success = UF.Factory.ForceReanchor() ~= false end
  if MSUF.GF and MSUF.GF.RefreshHeaderLayout then
    local _, applied = MSUF.GF.RefreshHeaderLayout()
    if applied == false then success = false end
  end
  return success
end)

local function MSUF_GetBossLayoutDelta(index, conf)
  local db = EnsureDB()
  conf = conf or (db and db.boss) or {}
  return BossLayoutDelta(conf, index, DEFAULTS.boss)
end
ExportPublic("MSUF_GetBossLayoutDelta", MSUF_GetBossLayoutDelta)

ExportPublic("MSUF_GetArenaLayoutDelta", function(index, conf)
  local db = EnsureDB()
  conf = conf or (db and db.arena) or {}
  return BossLayoutDelta(conf, index, DEFAULTS.arena)
end)

--- The edge that frames above or below the cooldown row keep from it, nil with every other alignment. The Player and Target
--- height is part of it, and it is part of the compiled place of every frame that follows the row.
function Config.SharedRowEdge()
  local general = Config.GetDB().general
  local selected = IsGlobalCooldownAnchorEnabled(general) and general.cooldownAnchorPosition
  return (selected == "TOP" or selected == "BOTTOM") and CooldownRowEdge(general, selected) or nil
end

function Config.RefreshUnit(unit)
  if not (unit and UF.IsManagedUnit and UF.IsManagedUnit(unit)) then
    return nil
  end
  if ConfigInCombat() then
    Config.dirty = true
    return Config.specs[unit]
  end
  local db = EnsureDB()
  Config.specs[unit] = ResolveUnit(db, unit, Config.specs[unit])
  Config.serial = (Config.serial or 0) + 1
  return Config.specs[unit]
end

--- The saved settings of one unit resolved now into the caller's own table (a preview scene's private spec).
function Config.CompileSpec(unit, out, barOnly, profile)
  if not (unit and UF.IsManagedUnit and UF.IsManagedUnit(unit)) then return nil end
  return ResolveUnit(profile or EnsureDB(), unit, out, barOnly)
end

function Config.GetSpec(unit)
  if Config.dirty == true and not ConfigInCombat() then
    Config.Refresh()
  end
  -- Refresh compiles only the client's units: a unit it lacks (boss on TBC,
  -- arena on Era) must not recompile every spec on each call.
  if not Config.specs[unit] and UF.IsManagedUnit and UF.IsManagedUnit(unit) then
    Config.Refresh()
  end
  return Config.specs[unit]
end

function Config.GetDB()
  return EnsureDB()
end

function Config.GetUnitDB(unit)
  local db = EnsureDB()
  return db[UF.ConfigKeyForUnit(unit)]
end

Config.settingsCache = Config.settingsCache or {}

--- Small read-mostly cache for runtime color/font decisions that are shared by
--- many frames. Hot code reads this cache instead of walking MSUF_DB.general.
local function BuildSettingsCache(db)
  local cache = Config.settingsCache
  local general = type(db.general) == "table" and db.general or {}
  local bars = type(db.bars) == "table" and db.bars or {}
  local dr, dg, dbb
  local dark = {}
  ResolveDarkColor(general, dark)
  dr, dg, dbb = dark.r, dark.g, dark.b
  local healthBg = ResolveHealthBackground(general, bars, nil, cache._healthBg or {})
  cache._healthBg = healthBg
  local powerBg = ResolvePowerBackground(general, bars, nil, cache._powerBg or {})
  cache._powerBg = powerBg

  cache.dbRef = db
  cache.generalRef = general
  cache.barsRef = bars
  cache.settingsSerial = Config.serial or 0
  cache.barMode = ResolveBarMode(general)
  cache.darkMode = general.darkMode == true
  cache.darkBgBrightness = Clamp01(general.darkBgBrightness, 0.25)
  cache.darkBarR, cache.darkBarG, cache.darkBarB = dr, dg, dbb
  cache.unifiedBarR = Number(general.unifiedBarR, 0.1)
  cache.unifiedBarG = Number(general.unifiedBarG, 0.6)
  cache.unifiedBarB = Number(general.unifiedBarB, 0.9)
  cache.healthGradientEnabled = general.enableHealthGradient ~= false
  cache.healthGradientLowR = Number(general.healthGradientLowR, 1)
  cache.healthGradientLowG = Number(general.healthGradientLowG, 0)
  cache.healthGradientLowB = Number(general.healthGradientLowB, 0)
  cache.healthGradientMidR = Number(general.healthGradientMidR, 1)
  cache.healthGradientMidG = Number(general.healthGradientMidG, 1)
  cache.healthGradientMidB = Number(general.healthGradientMidB, 0)
  cache.healthGradientHighR = Number(general.healthGradientHighR, 0)
  cache.healthGradientHighG = Number(general.healthGradientHighG, 1)
  cache.healthGradientHighB = Number(general.healthGradientHighB, 0)
  cache.barBackgroundAlpha = ResolveBgAlpha(general, bars)
  cache.barBgTintR, cache.barBgTintG, cache.barBgTintB, cache.barBgTintA = healthBg.r, healthBg.g, healthBg.b, healthBg.a
  cache.powerBgTintR, cache.powerBgTintG, cache.powerBgTintB, cache.powerBgTintA = powerBg.r, powerBg.g, powerBg.b, powerBg.a
  cache.barBgFillMode = ResolveBarBackgroundFillMode(general)
  cache.barBgColorMode = ResolveBarBackgroundColorMode(general)
  cache.barBgClassColor = cache.barBgColorMode == "class"
  cache.barBgMatchHPColor = cache.barBgColorMode == "match_health"
  cache.powerBarBgMatchHPColor = general.powerBarBgMatchBarColor == true or bars.powerBarBgMatchBarColor == true
  cache.petFrameColorEnabled = PetFrameColorEnabled(general)
  cache.petFrameColorR = Number(general.petFrameColorR, 0)
  cache.petFrameColorG = Number(general.petFrameColorG, 0.8)
  cache.petFrameColorB = Number(general.petFrameColorB, 0)
  cache.petFrameUsePlayerClassColor = general.petFrameUsePlayerClassColor == true
  ApplyNpcTypeFlags(cache, general, "npcTypeColorBar")
  ApplyNpcTypeFlags(cache, general, "npcTypeColorText")
  cache.npcClassColorBar = general.npcClassColorBar == true
  cache.classColors = cache.classColors or {}
  local classColors = type(db.classColors) == "table" and db.classColors or nil
  local palette = FontColorPalette()
  for i = 1, #CLASS_TOKENS do
    local token = CLASS_TOKENS[i]
    local dst = cache.classColors[token] or {}
    cache.classColors[token] = dst
    local src = classColors and classColors[token]
    if type(src) == "table" and tonumber(src.r or src[1]) and tonumber(src.g or src[2]) and tonumber(src.b or src[3]) then
      dst.r, dst.g, dst.b = Number(src.r or src[1], 1), Number(src.g or src[2], 1), Number(src.b or src[3], 1)
    elseif type(src) == "string" and palette and palette[src] then
      local c = palette[src]
      dst.r, dst.g, dst.b = Number(c.r or c[1], 1), Number(c.g or c[2], 1), Number(c.b or c[3], 1)
    else
      local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
      dst.r, dst.g, dst.b = c and c.r or 0.12, c and c.g or 0.62, c and c.b or 0.95
    end
  end
  if cache.petFrameUsePlayerClassColor then
    cache.playerClassToken = PlayerClassToken()
    local color = cache.playerClassToken and cache.classColors[cache.playerClassToken]
    cache.petPlayerClassR = color and color.r or 0.12
    cache.petPlayerClassG = color and color.g or 0.62
    cache.petPlayerClassB = color and color.b or 0.95
  else
    cache.playerClassToken = nil
    cache.petPlayerClassR, cache.petPlayerClassG, cache.petPlayerClassB = nil, nil, nil
  end
  cache.npcColors = cache.npcColors or {}
  local npcColors = type(db.npcColors) == "table" and db.npcColors or nil
  for kind, fallback in pairs(NPC_COLOR_DEFAULTS) do
    local dst = cache.npcColors[kind] or {}
    cache.npcColors[kind] = dst
    dst.r, dst.g, dst.b = NPCColorComponents(npcColors and npcColors[kind], fallback)
  end
  cache.nameColorRevision = (cache.nameColorRevision or 0) + 1
  Config.settingsCacheDirty = nil
  return cache
end

function Config.GetSettingsCache()
  local cache, db = Config.settingsCache, MSUF_DB
  -- BuildSettingsCache only binds a validated profile. A rebind may bootstrap the host.
  if not dbInitialized or db == nil or cache.dbRef ~= db then
    db = EnsureDB()
    cache = Config.settingsCache
  end
  if Config.dirty == true and ConfigInCombat() and cache.dbRef ~= nil then
    return cache
  end
  if Config.settingsCacheDirty == true then
    return BuildSettingsCache(db)
  end
  if cache.dbRef == db and cache.settingsSerial == (Config.serial or 0) then
    return cache
  end
  return BuildSettingsCache(db)
end

ExportPublic("MSUF_UFCore_GetSettingsCache", Config.GetSettingsCache)

function Config.RefreshSettingsCache()
  Config.settingsCacheDirty = true
  if ConfigInCombat() then
    Config.dirty = true
    return Config.settingsCache
  end
  local cache = Config.GetSettingsCache()
  MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_UFCore_RefreshSettingsCache")
  return cache
end

ExportPublic("MSUF_UFCore_RefreshSettingsCache", Config.RefreshSettingsCache)

local function MSUF_UFCore_GetClassBarColorFast(classToken)
  local cache = Config.GetSettingsCache()
  local c = cache and cache.classColors and cache.classColors[classToken]
  if c then
    return c.r, c.g, c.b
  end
  c = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
  if c then
    return c.r, c.g, c.b
  end
  return 0.12, 0.62, 0.95 -- per-event path: literal stays inline (LOADK); mirrors Shared.FallbackClassColor()
end
Config.ClassColor = MSUF_UFCore_GetClassBarColorFast
ExportPublic("MSUF_UFCore_GetClassBarColorFast", MSUF_UFCore_GetClassBarColorFast)

local function MSUF_UFCore_GetNPCReactionColorFast(kind)
  local cache = Config.GetSettingsCache()
  local c = cache and cache.npcColors and cache.npcColors[kind]
  if c then
    return c.r, c.g, c.b
  end
  local fallback = NPC_COLOR_DEFAULTS[kind] or NPC_COLOR_DEFAULTS.enemy
  return fallback[1], fallback[2], fallback[3]
end
ExportPublic("MSUF_UFCore_GetNPCReactionColorFast", MSUF_UFCore_GetNPCReactionColorFast)
