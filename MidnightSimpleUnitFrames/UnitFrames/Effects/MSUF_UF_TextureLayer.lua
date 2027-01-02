-- Unitframe decorative texture layers (3 slots per frame).
-- Spawns up to three optional textures per unit frame (Blizzard name-bar style
-- decoration): a SharedMedia texture, a bundled MSUF texture or a custom file.
-- Every client (Mainline, Vanilla, TBC, Mists) runs this one runtime. Settings
-- changes and frame applies re-stamp the layers. A plain texture registers no
-- event, no per-frame script and no health callback, so it costs nothing in
-- combat.
-- Conditional visibility/class colors use lazily registered lifecycle
-- events; HP gradient colors reuse the owning Health element's existing update
-- and only while a layer requests them. An unused feature costs no event work.
-- Each layer is a child frame of the unit frame, so range fade / out-of-combat
-- fade / load conditions are inherited for free; "own alpha" multiplies on top,
-- and the follow toggle maps to SetIgnoreParentAlpha.
local addonName, MSUF = ...

local TEXTURE_LAYER_FILE = "UnitFrames/Effects/MSUF_UF_TextureLayer.lua"
local ExportPublic = MSUF.ExportPublic
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", TEXTURE_LAYER_FILE)
local UF = MSUF.UF
local Surface = UF.Surface
-- Every media and colour provider below loads before this file in every core TOC.
local ResolveStatusbarTextureKey = MSUF.Optional("MSUF_ResolveStatusbarTextureKey")
local GetBarTexture = MSUF.Require("MSUF_GetBarTexture", TEXTURE_LAYER_FILE)
local GetClassBarColorFast = MSUF.Require("MSUF_UFCore_GetClassBarColorFast", TEXTURE_LAYER_FILE)

local CreateFrame = CreateFrame
local CreateColor = CreateColor
local InCombatLockdown = InCombatLockdown
-- COMBAT/OOC layers ask the one combat-state source (Kernel/MSUF_Util.lua).
local InCombat = MSUF.Util.InCombat
local UnitIsUnit = UnitIsUnit
local UnitHealth = UnitHealth
local UnitHealthMax = UnitHealthMax
local UnitHealthPercent = UnitHealthPercent
local CurveAPI = C_CurveUtil
local LuaCurveType = Enum and Enum.LuaCurveType
local GradientColor = MSUF.UFBarTextCommon and MSUF.UFBarTextCommon.GradientColor
local HealthGradientColorFromValues = MSUF.UFBarTextCommon and MSUF.UFBarTextCommon.HealthGradientColorFromValues
local PreviewHealthGradientColor = MSUF.UFBarTextCommon and MSUF.UFBarTextCommon.PreviewHealthGradientColor
local type = type
local tonumber = tonumber
local tostring = tostring
local pairs = pairs
local floor = math.floor
local max = math.max
local issecretvalue = issecretvalue
if not issecretvalue then
  issecretvalue = function() return false end
end

local WHITE8 = "Interface\\Buttons\\WHITE8x8"
local UNIT_FRAME_TEXTURE = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\UnitFrame.tga"
local UNIT_FRAME_PATHS = {
  ["msuf_suite/media/blizzardframes/unitframe"] = true,
  ["midnightsimpleunitframes/media/texturelayers/unitframe"] = true,
}
local EDGE_SOFTNESS_MASK_ROOT = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\texture_layer_edge_softness_"
local EDGE_SOFTNESS_STEP = 0.02
local EDGE_SOFTNESS_MAX = 0.30
local EDGE_SOFTNESS_MASKS = {}
for level = 1, 15 do
  EDGE_SOFTNESS_MASKS[level] = EDGE_SOFTNESS_MASK_ROOT .. (level < 10 and "0" or "") .. tostring(level) .. ".png"
end

local TextureLayer = {}
MSUF.TextureLayer = TextureLayer
local Layers = MSUF.UF and MSUF.UF.Layers or {}

local SLOT_PREFIXES = { "texLayer", "texLayer2", "texLayer3" }
TextureLayer.SLOT_PREFIXES = SLOT_PREFIXES
local function BuildSlotKeys(prefix)
  return {
    prefix = prefix,
    Enabled = prefix .. "Enabled",
    Motion = prefix .. "Motion",
    Transition = prefix .. "Transition",
    TransitionSpeed = prefix .. "TransitionSpeed",
    MotionSpeed = prefix .. "MotionSpeed",
    MotionStrength = prefix .. "MotionStrength",
    MotionReverse = prefix .. "MotionReverse",
    MotionClip = prefix .. "MotionClip",
    Atlas = prefix .. "Atlas",
    CustomTexturePath = prefix .. "CustomTexturePath",
    SourceMode = prefix .. "SourceMode",
    Texture = prefix .. "Texture",
    ColorTreatment = prefix .. "ColorTreatment",
    Visibility = prefix .. "Visibility",
    TargetOnly = prefix .. "TargetOnly",
    HealthCondition = prefix .. "HealthCondition",
    HealthThreshold = prefix .. "HealthThreshold",
    HealthLowAlphaEnabled = prefix .. "HealthLowAlphaEnabled",
    HealthLowAlpha = prefix .. "HealthLowAlpha",
    ColorMode = prefix .. "ColorMode",
    HealthAboveMode = prefix .. "HealthAboveMode",
    RoundedClip = prefix .. "RoundedClip",
    Strata = prefix .. "Strata",
    Level = prefix .. "Level",
    FollowFrameAlpha = prefix .. "FollowFrameAlpha",
    Alpha = prefix .. "Alpha",
    AnchorTarget = prefix .. "AnchorTarget",
    IncludePower = prefix .. "IncludePower",
    Anchor = prefix .. "Anchor",
    SizeMode = prefix .. "SizeMode",
    ResponsiveSize = prefix .. "ResponsiveSize",
    EdgeAttach = prefix .. "EdgeAttach",
    Width = prefix .. "Width",
    Height = prefix .. "Height",
    OffsetX = prefix .. "OffsetX",
    OffsetY = prefix .. "OffsetY",
    BlendMode = prefix .. "BlendMode",
    CropMode = prefix .. "CropMode",
    MirrorH = prefix .. "MirrorH",
    MirrorV = prefix .. "MirrorV",
    ColorR = prefix .. "ColorR",
    ColorG = prefix .. "ColorG",
    ColorB = prefix .. "ColorB",
    GradientEnabled = prefix .. "GradientEnabled",
    Gradient2R = prefix .. "Gradient2R",
    Gradient2G = prefix .. "Gradient2G",
    Gradient2B = prefix .. "Gradient2B",
    GradientDirRight = prefix .. "GradientDirRight",
    GradientDirLeft = prefix .. "GradientDirLeft",
    GradientDirUp = prefix .. "GradientDirUp",
    GradientDirDown = prefix .. "GradientDirDown",
    EdgeSoftness = prefix .. "EdgeSoftness",
  }
end
local SLOT_KEYS = {
  BuildSlotKeys(SLOT_PREFIXES[1]),
  BuildSlotKeys(SLOT_PREFIXES[2]),
  BuildSlotKeys(SLOT_PREFIXES[3]),
}
local SLOT_BITS = { 1, 2, 4 }

local VALID_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local GRADIENT_DIR_SUFFIXES = {
  right = "GradientDirRight",
  left = "GradientDirLeft",
  up = "GradientDirUp",
  down = "GradientDirDown",
}

local function Clamp01(value, fallback)
  value = tonumber(value)
  if value == nil then return fallback end
  if value < 0 then return 0 end
  if value > 1 then return 1 end
  return value
end

local function ConfForUnitKey(unitKey)
  local db = MSUF_DB
  if not db or type(unitKey) ~= "string" then return nil end
  if unitKey:match("^boss%d+$") then unitKey = "boss" end
  if unitKey:match("^arena%d+$") then unitKey = "arena" end
  local conf = db[unitKey]
  return type(conf) == "table" and conf or nil
end

--- A slot draws exactly one source. SourceMode records the last source the
--- user picked (PACK = bundled MSUF texture, CUSTOM = file path, SHAREDMEDIA),
--- so an older custom path never silently overrides a SharedMedia pick.
--- Profiles without SourceMode keep the original rule: a custom path wins.
local function ResolveLayerTexture(conf, prefix, keys)
  local custom = conf[keys and keys.CustomTexturePath or (prefix .. "CustomTexturePath")]
  local sourceMode = conf[keys and keys.SourceMode or (prefix .. "SourceMode")]
  if sourceMode ~= "SHAREDMEDIA" and type(custom) == "string" and custom ~= "" then
    local path = custom:lower():gsub("\\", "/"):gsub("^interface/addons/", ""):gsub("%.tga$", "")
    return UNIT_FRAME_PATHS[path] and UNIT_FRAME_TEXTURE or custom
  end
  if sourceMode == "PACK" or sourceMode == "CUSTOM" then return WHITE8 end
  local key = conf[keys and keys.Texture or (prefix .. "Texture")]
  if type(key) == "string" and key ~= "" then
    local resolve = ResolveStatusbarTextureKey
    local texture = type(resolve) == "function" and resolve(key) or nil
    if type(texture) == "string" and texture ~= "" then
      return texture
    end
  end
  local texture = GetBarTexture()
  if type(texture) == "string" and texture ~= "" then
    return texture
  end
  return WHITE8
end

--- Blizzard frame art is distributed as atlases rather than standalone files.
--- Keep it as an explicit source mode so an atlas name can never be mistaken
--- for a file path by SetTexture. Unsupported atlases fail closed to the
--- ordinary texture resolver, which keeps imported profiles usable on older
--- clients without drawing a white missing-texture rectangle.
local function ResolveLayerAtlas(conf, prefix, keys)
  if conf[keys and keys.SourceMode or (prefix .. "SourceMode")] ~= "ATLAS" then return nil end
  local atlas = conf[keys and keys.Atlas or (prefix .. "Atlas")]
  if type(atlas) ~= "string" or atlas == "" then return nil end
  local textureAPI = C_Texture
  local getAtlasInfo = textureAPI and textureAPI.GetAtlasInfo
  if type(getAtlasInfo) == "function" and getAtlasInfo(atlas) == nil then return nil end
  return atlas
end

local function ApplyColorTreatment(tex, conf, prefix, keys)
  local monochrome = conf
    and conf[keys and keys.ColorTreatment or (prefix .. "ColorTreatment")] == "MONOCHROME"
  if conf and conf[keys and keys.ColorMode or (prefix .. "ColorMode")] == "HEALTH"
    and conf[keys and keys.HealthAboveMode or (prefix .. "HealthAboveMode")] == "CUSTOM" then
    monochrome = true
  end
  if tex and tex.SetDesaturated then
    -- Always stamp both states because texture regions are reused across
    -- profile changes and Menu2 edits.
    tex:SetDesaturated(monochrome)
  end
  return monochrome
end
TextureLayer.ApplyColorTreatment = ApplyColorTreatment

local function ResolveAnchorTarget(frame, mode)
  if mode == "HEALTH" or mode == "HEALTH_FIT" then
    return frame.hpBar or frame.Health or frame
  end
  -- A switched-off element keeps its hidden region until a reload, so ask the setting, not the region.
  local spec = frame.MSUFSpec
  if mode == "POWER" then
    return spec and spec.power and spec.power.enabled == true and frame.powerBar or frame
  elseif mode == "PORTRAIT" then
    return spec and spec.portrait and spec.portrait.enabled == true and frame.MSUFPortraitHolder or frame
  end
  return frame
end
TextureLayer.ResolveAnchorTarget = ResolveAnchorTarget

local function RegionDimension(region, method, fallback)
  local fn = region and region[method]
  local value = type(fn) == "function" and fn(region) or nil
  if issecretvalue(value) == true or type(value) ~= "number" or value < 1 then return fallback end
  return value
end

--- FRAME fits bundled frame art around the anchor target, HEIGHT keeps a square
--- ornament (medallion) on the target height, MANUAL uses Width/Height.
--- Profiles without SizeMode are MANUAL unless the legacy ResponsiveSize is set.
local function ResolveSizeMode(conf, prefix, keys)
  local mode = conf[keys and keys.SizeMode or (prefix .. "SizeMode")]
  if mode == "FRAME" or mode == "HEIGHT" or mode == "MANUAL" then return mode end
  return conf[keys and keys.ResponsiveSize or (prefix .. "ResponsiveSize")] == true and "FRAME" or "MANUAL"
end
TextureLayer.ResolveSizeMode = ResolveSizeMode

--- One geometry contract for live frames (scale 1) and the Menu2 preview (its
--- viewport scale). MSUF frame art leaves an 82% x 30% window for the frame, so
--- FRAME and HEIGHT grow the texture until that window fits the target. MANUAL
--- keeps Width 0 = target width and Height 0 = target height. Runs only when a
--- layer is stamped, never per frame.
local function ResolveLayerSize(target, frame, conf, prefix, fallbackW, fallbackH, scale, keys)
  scale = tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  local frameW = RegionDimension(frame, "GetWidth", tonumber(fallbackW) or (100 * scale))
  local frameH = RegionDimension(frame, "GetHeight", tonumber(fallbackH) or (16 * scale))
  local targetW = RegionDimension(target, "GetWidth", frameW)
  local targetH = RegionDimension(target, "GetHeight", frameH)
  local mode = ResolveSizeMode(conf, prefix, keys)
  if mode == "FRAME" then
    return max(72 * scale, (targetW + 20 * scale) / 0.82), max(48 * scale, (targetH + 10 * scale) / 0.30)
  elseif mode == "HEIGHT" then
    local size = max(48 * scale, (targetH + 10 * scale) / 0.30)
    return size, size
  end
  local width = tonumber(conf[keys and keys.Width or (prefix .. "Width")]) or 0
  if width > 0 then width = width * scale else width = targetW end
  local height = tonumber(conf[keys and keys.Height or (prefix .. "Height")])
  if height == nil then height = 16 end
  if height > 0 then height = height * scale else height = targetH end
  return width, height
end
TextureLayer.ResolveLayerSize = ResolveLayerSize

--- FREE uses the anchor as-is. LEFT/RIGHT add half the target width, so a
--- medallion stays on the frame edge when the frame changes width.
local function ResolveLayerOffsets(target, frame, conf, prefix, fallbackW, scale, keys)
  scale = tonumber(scale) or 1
  if scale <= 0 then scale = 1 end
  local x = (tonumber(conf[keys and keys.OffsetX or (prefix .. "OffsetX")]) or 0) * scale
  local y = (tonumber(conf[keys and keys.OffsetY or (prefix .. "OffsetY")]) or 0) * scale
  local edge = conf[keys and keys.EdgeAttach or (prefix .. "EdgeAttach")]
  if edge == "LEFT" or edge == "RIGHT" then
    local targetW = RegionDimension(target, "GetWidth",
      RegionDimension(frame, "GetWidth", tonumber(fallbackW) or (100 * scale)))
    if edge == "LEFT" then x = x - targetW * 0.5 else x = x + targetW * 0.5 end
  end
  return x, y
end
TextureLayer.ResolveLayerOffsets = ResolveLayerOffsets

--- Class color for the unit a frame currently shows. 12.x can hand back
--- secret class tokens for hostile units; those fall back to the custom color.
local function ResolveClassRGB(unitKey)
  local UnitClass = UnitClass
  if type(UnitClass) ~= "function" then return nil end
  local unit = unitKey == "boss" and "boss1" or unitKey
  if unit == "arena" then unit = "arena1" end
  local exists = UnitExists
  if type(exists) == "function" and exists(unit) ~= true then return nil end
  local _, token = UnitClass(unit)
  if issecretvalue(token) == true or type(token) ~= "string" or token == "" then return nil end
  -- Keep texture accents on the same effective class palette as health bars,
  -- including MSUF's user-configured class colors. Resolve at apply time so a
  -- settings-cache refresh is reflected without any recurring work.
  local r, g, b = GetClassBarColorFast(token)
  if issecretvalue(r) ~= true and issecretvalue(g) ~= true and issecretvalue(b) ~= true
    and type(r) == "number" and type(g) == "number" and type(b) == "number" then
    return r, g, b
  end
  local colors = CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
  local color = colors and colors[token]
  if not color then return nil end
  return color.r or 1, color.g or 1, color.b or 1
end

--- The regen/retarget driver exists only while some applied layer needs it.
local wantRegenEvents = false
local Artwork = {}
local pendingFit
local wantTargetEvents = false
local wantFocusEvents = false
local wantUnitTargetTarget = false
local wantUnitTargetFocus = false
local wantUnitTargetPet = false
local wantBossEvents = false
local wantArenaEvents = false
local RefreshUnitTextureLayers
local RefreshDynamicTextureLayers, RefreshDynamicMask
local ApplyHealthStateFrame, ApplyHealthStateSlot
local DYNAMIC_MASK_FIELDS = {
  "_msufTexLayerRegenMask",
  "_msufTexLayerTargetMask",
  "_msufTexLayerTargetColorMask",
  "_msufTexLayerFocusMask",
  "_msufTexLayerFocusColorMask",
  "_msufTexLayerUnitTargetTargetMask",
  "_msufTexLayerUnitTargetTargetColorMask",
  "_msufTexLayerUnitTargetFocusMask",
  "_msufTexLayerUnitTargetFocusColorMask",
  "_msufTexLayerUnitTargetPetMask",
  "_msufTexLayerUnitTargetPetColorMask",
  "_msufTexLayerPetColorMask",
  "_msufTexLayerBossMask",
  "_msufTexLayerBossColorMask",
  "_msufTexLayerArenaMask",
  "_msufTexLayerArenaColorMask",
  "_msufTexLayerEditModeMask",
}
local dynamicFrameLists, dynamicFrameCounts = {}, {}
for i = 1, #DYNAMIC_MASK_FIELDS do
  local field = DYNAMIC_MASK_FIELDS[i]
  dynamicFrameLists[field] = {}
  dynamicFrameCounts[field] = 0
end

local function DriverOnEvent(_, event, unit)
  if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    if pendingFit and event == "PLAYER_REGEN_ENABLED" then Artwork.FlushTrackMasks() end
    -- The lockdown lags both edges; the event carries the new combat state.
    RefreshDynamicTextureLayers("_msufTexLayerRegenMask", nil, event)
  elseif event == "PLAYER_TARGET_CHANGED" then
    RefreshDynamicTextureLayers("_msufTexLayerTargetMask", "_msufTexLayerTargetColorMask")
  elseif event == "PLAYER_FOCUS_CHANGED" then
    RefreshDynamicTextureLayers("_msufTexLayerFocusMask", "_msufTexLayerFocusColorMask")
  elseif event == "UNIT_TARGET" then
    if unit == "target" then
      RefreshDynamicTextureLayers("_msufTexLayerUnitTargetTargetMask",
        "_msufTexLayerUnitTargetTargetColorMask")
    elseif unit == "focus" then
      RefreshDynamicTextureLayers("_msufTexLayerUnitTargetFocusMask",
        "_msufTexLayerUnitTargetFocusColorMask")
    elseif unit == "pet" then
      RefreshDynamicTextureLayers("_msufTexLayerUnitTargetPetMask",
        "_msufTexLayerUnitTargetPetColorMask")
    end
  elseif event == "UNIT_PET" then
    RefreshDynamicTextureLayers("_msufTexLayerUnitTargetPetMask",
      "_msufTexLayerUnitTargetPetColorMask")
    RefreshDynamicMask("_msufTexLayerPetColorMask", true)
  elseif event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" then
    RefreshDynamicTextureLayers("_msufTexLayerBossMask", "_msufTexLayerBossColorMask")
  elseif event == "ARENA_OPPONENT_UPDATE" then
    RefreshDynamicTextureLayers("_msufTexLayerArenaMask", "_msufTexLayerArenaColorMask")
  end
end

local function SyncDriverEvents()
  Surface.SetEvent("TextureLayer", "identity", "PLAYER_REGEN_DISABLED", wantRegenEvents)
  Surface.SetEvent("TextureLayer", "identity", "PLAYER_REGEN_ENABLED", wantRegenEvents or pendingFit ~= nil)
  Surface.SetEvent("TextureLayer", "identity", "PLAYER_TARGET_CHANGED", wantTargetEvents)
  Surface.SetEvent("TextureLayer", "identity", "PLAYER_FOCUS_CHANGED", wantFocusEvents)
  Surface.SetEvent("TextureLayer", "identity", "UNIT_TARGET", wantUnitTargetTarget or wantUnitTargetFocus,
    wantUnitTargetTarget and "target" or "focus", wantUnitTargetTarget and wantUnitTargetFocus and "focus" or nil)
  Surface.SetEvent("TextureLayer", "pet", "UNIT_TARGET", wantUnitTargetPet, "pet")
  Surface.SetEvent("TextureLayer", "identity", "UNIT_PET",
    wantUnitTargetPet or dynamicFrameCounts._msufTexLayerPetColorMask > 0, "player")
  Surface.SetEvent("TextureLayer", "identity", "INSTANCE_ENCOUNTER_ENGAGE_UNIT", wantBossEvents)
  Surface.SetEvent("TextureLayer", "identity", "ARENA_OPPONENT_UPDATE", wantArenaEvents)
end

local function AddMaskBit(mask, bit)
  return mask % (bit + bit) >= bit and mask or (mask + bit)
end

local function SetHealthDemand(frame, healthMask, healthColorMask, healthDirectGradientMask)
  frame._msufTexLayerHealthMask = healthMask > 0 and healthMask or nil
  frame._msufTexLayerHealthColorMask = healthColorMask > 0 and healthColorMask or nil
  frame._msufTexLayerHealthDirectGradientMask = healthDirectGradientMask > 0 and healthDirectGradientMask or nil
  frame._msufTexLayerHealthUpdate = healthMask > 0 and ApplyHealthStateFrame or nil
  frame._msufSurfaceHealthUpdate = frame._msufTexLayerHealthUpdate
  frame._msufSurfaceHealthColor = frame._msufTexLayerHealthColorMask
end

local function SelectHealthDemand(frame, demand, event)
  -- Edit mode closes on combat entry. Its listener may run after this one.
  -- Menu samples never register live demand or install the fade parent.
  if InCombat(event) then
    SetHealthDemand(frame, demand.live, demand.liveColor, demand.liveDirect)
  else
    SetHealthDemand(frame, demand.full, demand.color, demand.direct)
  end
end

-- Compile the exact slot set each dynamic event can affect. The masks are
-- rebuilt only by the cold visual-refresh path; combat/target events merely
-- consume them and never rescan configuration or restamp unrelated slots.
local function CompileDynamicMasks(frame, unitKey, conf)
  local regenMask, targetMask, focusMask = 0, 0, 0
  local unitTargetTargetMask, unitTargetFocusMask, unitTargetPetMask, bossMask = 0, 0, 0, 0
  local targetColorMask, focusColorMask = 0, 0
  local unitTargetTargetColorMask, unitTargetFocusColorMask, unitTargetPetColorMask, bossColorMask = 0, 0, 0, 0
  local arenaMask, arenaColorMask, petColorMask, editModeMask = 0, 0, 0, 0
  local healthMask, healthColorMask, healthDirectGradientMask = 0, 0, 0
  local fadeMask, fadeColor, fadeDirect = 0, 0, 0
  local enterMask, enterColor, enterDirect = 0, 0, 0
  local bossUnit = unitKey:match("^boss") ~= nil
  local arenaUnit = unitKey:match("^arena") ~= nil
  for slot = 1, #SLOT_KEYS do
    local keys = SLOT_KEYS[slot]
    if conf[keys.Enabled] == true then
      local bit = SLOT_BITS[slot]
      local visibility = conf[keys.Visibility]
      local targetOnly = conf[keys.TargetOnly] == true or visibility == "TARGET"
      local colorMode = conf[keys.ColorMode]
      local classColor = colorMode == "CLASS"
        or (colorMode == "HEALTH" and conf[keys.HealthAboveMode] == "CLASS")
      if colorMode == "HEALTH" or conf[keys.HealthCondition] == "BELOW"
        or conf[keys.HealthLowAlphaEnabled] == true then
        healthMask = AddMaskBit(healthMask, bit)
        if visibility == "FADE_OOC" then fadeMask = fadeMask + bit end
        if visibility == "FADE_COMBAT" then enterMask = enterMask + bit end
      end
      if colorMode == "HEALTH" then
        healthColorMask = AddMaskBit(healthColorMask, bit)
        if visibility == "FADE_OOC" then fadeColor = fadeColor + bit end
        if visibility == "FADE_COMBAT" then enterColor = enterColor + bit end
        local aboveMode = conf[keys.HealthAboveMode]
        if aboveMode ~= "CLASS" and aboveMode ~= "CUSTOM" then
          healthDirectGradientMask = AddMaskBit(healthDirectGradientMask, bit)
          if visibility == "FADE_OOC" then fadeDirect = fadeDirect + bit end
          if visibility == "FADE_COMBAT" then enterDirect = enterDirect + bit end
        end
      end
      if visibility == "COMBAT" or visibility == "OOC" or visibility == "FADE_OOC" or visibility == "FADE_COMBAT" then
        regenMask = AddMaskBit(regenMask, bit)
      end
      -- Edit Mode shows these in full, whatever their condition says.
      if targetOnly or visibility == "COMBAT" or visibility == "OOC" or visibility == "FADE_COMBAT"
        or conf[keys.HealthCondition] == "BELOW" or conf[keys.HealthLowAlphaEnabled] == true then
        editModeMask = AddMaskBit(editModeMask, bit)
      end
      -- A Current Target layer can belong to any displayed single unit; both
      -- the previous and new match must repaint on PLAYER_TARGET_CHANGED.
      if targetOnly then
        targetMask = AddMaskBit(targetMask, bit)
      end
      if unitKey == "target" or unitKey == "targettarget" then
        if classColor then
          if targetOnly then
            targetMask = AddMaskBit(targetMask, bit)
          else
            targetColorMask = AddMaskBit(targetColorMask, bit)
          end
        end
      end
      if unitKey == "focus" or unitKey == "focustarget" then
        if targetOnly then
          focusMask = AddMaskBit(focusMask, bit)
        elseif classColor then
          focusColorMask = AddMaskBit(focusColorMask, bit)
        end
      end
      if unitKey == "targettarget" and (targetOnly or classColor) then
        if targetOnly then
          unitTargetTargetMask = AddMaskBit(unitTargetTargetMask, bit)
        else
          unitTargetTargetColorMask = AddMaskBit(unitTargetTargetColorMask, bit)
        end
      end
      if unitKey == "focustarget" and (targetOnly or classColor) then
        if targetOnly then
          unitTargetFocusMask = AddMaskBit(unitTargetFocusMask, bit)
        else
          unitTargetFocusColorMask = AddMaskBit(unitTargetFocusColorMask, bit)
        end
      end
      if unitKey == "pettarget" and (targetOnly or classColor) then
        if targetOnly then
          unitTargetPetMask = AddMaskBit(unitTargetPetMask, bit)
        else
          unitTargetPetColorMask = AddMaskBit(unitTargetPetColorMask, bit)
        end
      end
      if unitKey == "pet" and colorMode == "CLASS" and not targetOnly then
        petColorMask = AddMaskBit(petColorMask, bit)
      end
      -- Target visibility alone never requests boss or arena lifecycle events.
      if bossUnit and (targetOnly or classColor) then
        if classColor then wantBossEvents = true end
        if targetOnly then
          bossMask = AddMaskBit(bossMask, bit)
        else
          bossColorMask = AddMaskBit(bossColorMask, bit)
        end
      end
      if arenaUnit and (targetOnly or classColor) then
        if classColor then wantArenaEvents = true end
        if targetOnly then
          arenaMask = AddMaskBit(arenaMask, bit)
        else
          arenaColorMask = AddMaskBit(arenaColorMask, bit)
        end
      end
    end
  end
  frame._msufTexLayerRegenMask = regenMask > 0 and regenMask or nil
  frame._msufTexLayerTargetMask = targetMask > 0 and targetMask or nil
  frame._msufTexLayerTargetColorMask = targetColorMask > 0 and targetColorMask or nil
  frame._msufTexLayerFocusMask = focusMask > 0 and focusMask or nil
  frame._msufTexLayerFocusColorMask = focusColorMask > 0 and focusColorMask or nil
  frame._msufTexLayerUnitTargetTargetMask = unitTargetTargetMask > 0 and unitTargetTargetMask or nil
  frame._msufTexLayerUnitTargetTargetColorMask = unitTargetTargetColorMask > 0
    and unitTargetTargetColorMask or nil
  frame._msufTexLayerUnitTargetFocusMask = unitTargetFocusMask > 0 and unitTargetFocusMask or nil
  frame._msufTexLayerUnitTargetFocusColorMask = unitTargetFocusColorMask > 0
    and unitTargetFocusColorMask or nil
  frame._msufTexLayerUnitTargetPetMask = unitTargetPetMask > 0 and unitTargetPetMask or nil
  frame._msufTexLayerUnitTargetPetColorMask = unitTargetPetColorMask > 0
    and unitTargetPetColorMask or nil
  frame._msufTexLayerPetColorMask = petColorMask > 0 and petColorMask or nil
  frame._msufTexLayerBossMask = bossMask > 0 and bossMask or nil
  frame._msufTexLayerBossColorMask = bossColorMask > 0 and bossColorMask or nil
  frame._msufTexLayerArenaMask = arenaMask > 0 and arenaMask or nil
  frame._msufTexLayerArenaColorMask = arenaColorMask > 0 and arenaColorMask or nil
  frame._msufTexLayerEditModeMask = editModeMask > 0 and editModeMask or nil
  if fadeMask ~= 0 or enterMask ~= 0 then
    -- Store both demand sets only for health-dependent fading layers.
    -- Regen swaps them once, keeping the health tick itself unchanged.
    local demand = frame._msufFadeHealth or {}
    frame._msufFadeHealth = demand
    demand.full, demand.color, demand.direct = healthMask-enterMask, healthColorMask-enterColor, healthDirectGradientMask-enterDirect
    demand.live, demand.liveColor, demand.liveDirect = healthMask-fadeMask, healthColorMask-fadeColor, healthDirectGradientMask-fadeDirect
    SelectHealthDemand(frame, demand)
  else
    frame._msufFadeHealth = nil
    SetHealthDemand(frame, healthMask, healthColorMask, healthDirectGradientMask)
  end
  if regenMask > 0 then wantRegenEvents = true end
  if targetMask > 0 or targetColorMask > 0 then wantTargetEvents = true end
  if focusMask > 0 or focusColorMask > 0 then wantFocusEvents = true end
  if unitTargetTargetMask > 0 or unitTargetTargetColorMask > 0 then wantUnitTargetTarget = true end
  if unitTargetFocusMask > 0 or unitTargetFocusColorMask > 0 then wantUnitTargetFocus = true end
  if unitTargetPetMask > 0 or unitTargetPetColorMask > 0 then wantUnitTargetPet = true end
end

local function NewLayerTexture(holder, sublevel)
  local tex = PixelLayoutRegion(holder:CreateTexture(nil, "ARTWORK", nil, sublevel or 0))
  tex:SetAllPoints(holder)
  return tex
end

--- Edge softness is stored as a normalized fraction (0..0.30). Fifteen tiny
--- standalone masks contain the exact 2%, 4%, ... 30% feather profiles. Mask
--- textures deliberately cannot share an atlas: WoW ignores SetTexCoord on a
--- MaskTexture and would otherwise sample the complete atlas.
local function ResolveEdgeSoftness(value)
  value = tonumber(value) or 0
  if value <= 0 then return 0, 0 end
  if value > EDGE_SOFTNESS_MAX then value = EDGE_SOFTNESS_MAX end
  local level = floor((value / EDGE_SOFTNESS_STEP) + 0.5)
  if level < 1 then return 0, 0 end
  if level > 15 then level = 15 end
  return level * EDGE_SOFTNESS_STEP, level
end
TextureLayer.ResolveEdgeSoftness = ResolveEdgeSoftness
TextureLayer.EDGE_SOFTNESS_MAX = EDGE_SOFTNESS_MAX

local function EnsureSoftEdgeMask(holder, level)
  if level <= 0 or type(holder.CreateMaskTexture) ~= "function" then return nil end
  local mask = holder.softEdgeMask
  if not mask then
    mask = holder:CreateMaskTexture(nil, "ARTWORK")
    if not mask then return nil end
    mask:SetAllPoints(holder)
    holder.softEdgeMask = mask
  end
  if holder.softEdgeMaskLevel ~= level then
    mask:SetTexture(EDGE_SOFTNESS_MASKS[level], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    holder.softEdgeMaskLevel = level
  end
  if mask.Show then mask:Show() end
  return mask
end

local function ClearSoftEdgeMask(holder)
  local tracked = holder.softEdgeMaskedTextures
  if tracked then
    for tex, mask in pairs(tracked) do
      if tex and mask and type(tex.RemoveMaskTexture) == "function" then
        tex:RemoveMaskTexture(mask)
      end
      tracked[tex] = nil
    end
  end
  if holder.softEdgeMask and holder.softEdgeMask.Hide then holder.softEdgeMask:Hide() end
end

local function ApplySoftEdgeMask(holder, textures, rawSoftness)
  local _, level = ResolveEdgeSoftness(rawSoftness)
  if level <= 0 then
    ClearSoftEdgeMask(holder)
    return false
  end
  local mask = EnsureSoftEdgeMask(holder, level)
  if not mask then
    ClearSoftEdgeMask(holder)
    return false
  end
  local active = holder.softEdgeActiveTextures
  if not active then
    active = {}
    holder.softEdgeActiveTextures = active
  else
    for tex in pairs(active) do active[tex] = nil end
  end
  for i = 1, #textures do
    local tex = textures[i]
    if tex then active[tex] = true end
  end
  local tracked = holder.softEdgeMaskedTextures
  if not tracked then
    tracked = {}
    holder.softEdgeMaskedTextures = tracked
  end
  for tex, oldMask in pairs(tracked) do
    if not active[tex] or oldMask ~= mask then
      if tex and oldMask and type(tex.RemoveMaskTexture) == "function" then
        tex:RemoveMaskTexture(oldMask)
      end
      tracked[tex] = nil
    end
  end
  for tex in pairs(active) do
    if tracked[tex] ~= mask and type(tex.AddMaskTexture) == "function" then
      tex:AddMaskTexture(mask)
      tracked[tex] = mask
    end
  end
  return true
end
TextureLayer.ApplySoftEdgeMask = ApplySoftEdgeMask

local function EnsureBaseTexture(holder, clipWanted)
  local tex = holder.tex
  if not tex then
    tex = NewLayerTexture(holder, 0)
    holder.tex = tex
    holder.clipApplied = nil
  end
  return tex
end

local function EnsureOverlayTexture(holder, direction, clipWanted)
  local grads = holder.grads
  if not grads then
    grads = {}
    holder.grads = grads
  end
  local tex = grads[direction]
  if not tex then
    tex = NewLayerTexture(holder, 1)
    tex:SetTexture(WHITE8)
    if tex.SetBlendMode then tex:SetBlendMode("BLEND") end
    grads[direction] = tex
  end
  return tex
end

-- Clipping borrows the dispel-overlay hook, which RoundedFrames answers only
-- while a shape is active. Until then the wish waits for the pass that activates one.
local function ApplyClip(frame, tex, clipWanted, dormant)
  if dormant then
    MSUF.RoundedSurfaceKit.ClipRequests(frame)[tex] = true
    tex._msufTextureLayerRoundedClip = true
  elseif clipWanted or tex._msufTextureLayerRoundedClip then
    -- Retiring the last shape also retires its callback. Drop the
    -- request here so a later shape cannot adopt an unclipped layer.
    if not clipWanted and frame._msufRUF_ClipRequests then frame._msufRUF_ClipRequests[tex] = nil end
    Surface.OnVisualChanged(frame, "MSUF_RoundedUF_OnDispelOverlayChanged", tex, clipWanted == true)
    tex._msufTextureLayerRoundedClip = clipWanted == true or nil
  end
end

-- `event` is the PLAYER_REGEN_* edge being dispatched, nil everywhere else.
local function LayerVisible(conf, prefix, frame, unitKey, keys, event)
  if MSUF_UnitEditModeActive == true then return true end
  local visibility = conf[keys and keys.Visibility or (prefix .. "Visibility")]
  local targetOnly = conf[keys and keys.TargetOnly or (prefix .. "TargetOnly")] == true
    or visibility == "TARGET"
  local unit = frame and frame.MSUFUnitKey or unitKey
  -- Menu previews have no live unit token. Treat every non-health condition as
  -- matched there so the configured art remains editable.
  if type(unit) ~= "string" or unit == "" then return true end
  if targetOnly then
    if type(UnitIsUnit) ~= "function" then return false end
    local isTarget = UnitIsUnit("target", unit)
    if issecretvalue(isTarget) == true then return false end
    if isTarget ~= true and isTarget ~= 1 then return false end
  end
  if visibility == "TARGET" then visibility = "ALWAYS" end
  if visibility ~= "COMBAT" and visibility ~= "OOC" then return true end
  local inCombat = InCombat(event) == true
  if visibility == "COMBAT" then return inCombat end
  return not inCombat
end
TextureLayer.LayerVisible = LayerVisible
TextureLayer.ResolveLayerTexture = ResolveLayerTexture
TextureLayer.ResolveLayerAtlas = ResolveLayerAtlas
TextureLayer.ResolveClassRGB = ResolveClassRGB

local function ResolveTexCoords(conf, prefix, keys)
  local left, right, top, bottom = 0, 1, 0, 1
  local cropMode = conf[keys and keys.CropMode or (prefix .. "CropMode")]
  if cropMode == "TOP_HALF" then
    bottom = 0.5
  elseif cropMode == "BOTTOM_HALF" then
    top = 0.5
  end
  if conf[keys and keys.MirrorH or (prefix .. "MirrorH")] == true then left, right = right, left end
  if conf[keys and keys.MirrorV or (prefix .. "MirrorV")] == true then top, bottom = bottom, top end
  return left, right, top, bottom
end
TextureLayer.ResolveTexCoords = ResolveTexCoords

local function ApplyLayerStrata(frame, holder, strata)
  if not (holder and holder.SetFrameStrata) then return end
  -- Legacy per-texture strata must not bypass the addon-wide 0..30 order.
  strata = frame.GetFrameStrata and frame:GetFrameStrata() or nil
  if issecretvalue(strata) == true or strata == nil or strata == "" then return end
  if holder._msufTexLayerStrata ~= strata then
    holder:SetFrameStrata(strata)
    holder._msufTexLayerStrata = strata
  end
end
TextureLayer.ApplyLayerStrata = ApplyLayerStrata

local function ApplyBaseColor(holder, tex, r, g, b)
  local effect = holder.fillEffect
  if effect and effect.active then effect.tex:SetVertexColor(r, g, b, 1) end
  if tex.SetGradient and CreateColor then
    -- One SetGradient call with equal ends keeps the base texture solid and
    -- doubles as the "clear gradient" path after profile/copy changes. Reuse
    -- the ColorMixin so recurring dynamic-unit events allocate nothing.
    local solid = holder._msufTexLayerSolidColor
    if not solid then
      solid = CreateColor(r, g, b, 1)
      holder._msufTexLayerSolidColor = solid
    elseif solid.SetRGBA then
      solid:SetRGBA(r, g, b, 1)
    else
      solid.r, solid.g, solid.b, solid.a = r, g, b, 1
    end
    tex:SetGradient("HORIZONTAL", solid, solid)
  elseif tex.SetVertexColor then
    tex:SetVertexColor(r, g, b, 1)
  end
  holder._msufTexLayerBaseR = r
  holder._msufTexLayerBaseG = g
  holder._msufTexLayerBaseB = b
end

-- Dynamic HP colors may be secret in combat. SetVertexColor explicitly accepts
-- those values in 12.x, while SetGradient does not in tainted execution. Plain
-- values retain the same no-op cache used by the class-color warm path.
local function ApplyHealthBaseColor(holder, tex, r, g, b)
  local effect = holder.fillEffect
  if effect and effect.active then effect.tex:SetVertexColor(r, g, b, 1) end
  local secret = issecretvalue(r) == true or issecretvalue(g) == true or issecretvalue(b) == true
  if not secret
    and holder._msufTexLayerBaseR == r
    and holder._msufTexLayerBaseG == g
    and holder._msufTexLayerBaseB == b then return end
  if tex.SetVertexColor then
    tex:SetVertexColor(r, g, b, 1)
  else
    ApplyBaseColor(holder, tex, r, g, b)
    return
  end
  if secret then
    holder._msufTexLayerBaseR = nil
    holder._msufTexLayerBaseG = nil
    holder._msufTexLayerBaseB = nil
  else
    holder._msufTexLayerBaseR = r
    holder._msufTexLayerBaseG = g
    holder._msufTexLayerBaseB = b
  end
end

local function HealthThreshold(conf, keys)
  local threshold = Clamp01(conf[keys.HealthThreshold], 0.35)
  if threshold < 0.01 then threshold = 0.01 end
  return threshold
end

--- A cold stamp reads health once, only for a slot with an HP rule. Plain
--- values (every Classic client, and Mainline outside secret contexts) take the
--- direct threshold path; secret values keep the curve path below.
local function ColdHealthValues(unit)
  if type(unit) ~= "string" or unit == "" or not (UnitHealth and UnitHealthMax) then return nil, nil end
  local hp, maxHP = UnitHealth(unit), UnitHealthMax(unit)
  if issecretvalue(hp) == true or issecretvalue(maxHP) == true then return nil, nil end
  return hp, maxHP
end

local function PlainHealthPercent(hp, maxHP)
  if issecretvalue(hp) == true or issecretvalue(maxHP) == true then return nil end
  hp, maxHP = tonumber(hp), tonumber(maxHP)
  if not hp or not maxHP or maxHP <= 0 then return nil end
  local pct = hp / maxHP
  if pct < 0 then return 0 end
  if pct > 1 then return 1 end
  return pct
end

local function SetHolderAlpha(holder, alpha)
  if not holder then return end
  local secret = issecretvalue(alpha) == true
  if not secret and alpha == nil then return end
  local cachedAlpha = holder._msufTexLayerOwnAlpha
  -- A secret curve result is valid input for Region:SetAlpha, but it must
  -- never be cached: reading/comparing that value later from tainted Lua is
  -- forbidden. Also tolerate holders contaminated by the previous ternary
  -- assignment so the fix takes effect without requiring a fresh frame.
  if not secret and issecretvalue(cachedAlpha) ~= true and cachedAlpha == alpha then return end
  holder:SetAlpha(alpha)
  if secret then
    holder._msufTexLayerOwnAlpha = nil
  else
    holder._msufTexLayerOwnAlpha = alpha
  end
end

local function EnsureHealthAlphaCurve(holder, threshold, belowAlpha, aboveAlpha)
  if not (holder and CurveAPI and CurveAPI.CreateCurve) then return nil end
  if holder._msufTexLayerHealthAlphaCurve
    and holder._msufTexLayerHealthAlphaThreshold == threshold
    and holder._msufTexLayerHealthAlphaBelow == belowAlpha
    and holder._msufTexLayerHealthAlphaAbove == aboveAlpha then
    return holder._msufTexLayerHealthAlphaCurve
  end
  local curve = CurveAPI.CreateCurve()
  if not curve then return nil end
  if curve.SetType then curve:SetType(LuaCurveType and LuaCurveType.Step or 1) end
  curve:AddPoint(0, belowAlpha)
  curve:AddPoint(threshold, aboveAlpha)
  holder._msufTexLayerHealthAlphaCurve = curve
  holder._msufTexLayerHealthAlphaThreshold = threshold
  holder._msufTexLayerHealthAlphaBelow = belowAlpha
  holder._msufTexLayerHealthAlphaAbove = aboveAlpha
  return curve
end

local function EvaluateUnitCurve(unit, curve, color)
  if issecretvalue(unit) then return nil end
  if not (UnitHealthPercent and type(unit) == "string" and unit ~= "" and curve) then return nil end
  if unit == "boss" then unit = "boss1" end
  if color and MSUF.Client.SecretCaps then return curve:Evaluate(UnitHealthPercent(unit, true)) end
  return UnitHealthPercent(unit, true, curve)
end

local function ApplyHealthVisibility(holder, conf, keys, unit, hp, maxHP)
  local baseAlpha = Clamp01(conf[keys.Alpha], 1)
  local lowAlphaEnabled = conf[keys.HealthLowAlphaEnabled] == true
  local belowOnly = conf[keys.HealthCondition] == "BELOW"
  if MSUF_UnitEditModeActive == true or (not lowAlphaEnabled and not belowOnly) then
    SetHolderAlpha(holder, baseAlpha)
    return
  end
  local belowAlpha = lowAlphaEnabled and Clamp01(conf[keys.HealthLowAlpha], 1) or baseAlpha
  local aboveAlpha = belowOnly and 0 or baseAlpha
  local threshold = HealthThreshold(conf, keys)
  local pct = PlainHealthPercent(hp, maxHP)
  if pct ~= nil then
    SetHolderAlpha(holder, pct < threshold and belowAlpha or aboveAlpha)
    return
  end
  local curve = EnsureHealthAlphaCurve(holder, threshold, belowAlpha, aboveAlpha)
  local evaluated = EvaluateUnitCurve(unit, curve)
  if MSUF.Client.ScalarColor then evaluated = MSUF.Client.ScalarColor(evaluated) end
  if issecretvalue(evaluated) == true or type(evaluated) == "number" then
    SetHolderAlpha(holder, evaluated)
  else
    SetHolderAlpha(holder, baseAlpha)
  end
end

local function ResolveAboveThresholdRGB(conf, keys, unit, frame)
  if conf[keys.HealthAboveMode] == "CLASS" then
    local r, g, b
    if frame and frame._msufSceneClass then r, g, b = MSUF.UF.Config.ClassColor(frame._msufSceneClass)
    else r, g, b = ResolveClassRGB(unit) end
    if r then return r, g, b end
  end
  return Clamp01(conf[keys.ColorR], 1), Clamp01(conf[keys.ColorG], 1), Clamp01(conf[keys.ColorB], 1)
end

local function EnsureThresholdColorCurve(holder, frame, conf, keys, unit)
  if not (holder and CurveAPI and CurveAPI.CreateColorCurve and CreateColor and PreviewHealthGradientColor) then return nil end
  local health = frame.MSUFSpec and frame.MSUFSpec.health
  local threshold = HealthThreshold(conf, keys)
  local aboveMode = conf[keys.HealthAboveMode]
  if aboveMode ~= "CLASS" and aboveMode ~= "CUSTOM" then return nil end
  local fr, fg, fb = ResolveAboveThresholdRGB(conf, keys, unit, frame)
  if holder._msufTexLayerHealthColorCurve
    and holder._msufTexLayerHealthColorSpec == health
    and holder._msufTexLayerHealthColorThreshold == threshold
    and holder._msufTexLayerHealthAboveMode == aboveMode
    and holder._msufTexLayerHealthFallbackR == fr
    and holder._msufTexLayerHealthFallbackG == fg
    and holder._msufTexLayerHealthFallbackB == fb then
    return holder._msufTexLayerHealthColorCurve
  end

  local edge = threshold - 0.0001
  if edge < 0 then edge = 0 end
  local lr, lg, lb = PreviewHealthGradientColor(health, 0)
  local er, eg, eb = PreviewHealthGradientColor(health, edge)
  local curve = CurveAPI.CreateColorCurve()
  if not curve then return nil end
  curve:AddPoint(0, CreateColor(lr, lg, lb, 1))
  if edge > 0.5 then
    local mr, mg, mb = PreviewHealthGradientColor(health, 0.5)
    curve:AddPoint(0.5, CreateColor(mr, mg, mb, 1))
  end
  if edge > 0 then curve:AddPoint(edge, CreateColor(er, eg, eb, 1)) end
  curve:AddPoint(threshold, CreateColor(fr, fg, fb, 1))
  if threshold < 1 then curve:AddPoint(1, CreateColor(fr, fg, fb, 1)) end
  holder._msufTexLayerHealthColorCurve = curve
  holder._msufTexLayerHealthColorSpec = health
  holder._msufTexLayerHealthColorThreshold = threshold
  holder._msufTexLayerHealthAboveMode = aboveMode
  holder._msufTexLayerHealthFallbackR = fr
  holder._msufTexLayerHealthFallbackG = fg
  holder._msufTexLayerHealthFallbackB = fb
  return curve
end

local function ResolveHealthRGB(holder, frame, conf, keys, unit, hp, maxHP, r, g, b)
  local health = frame.MSUFSpec and frame.MSUFSpec.health
  local aboveMode = conf[keys.HealthAboveMode]
  if aboveMode ~= "CLASS" and aboveMode ~= "CUSTOM" then
    if issecretvalue(r) == true or r ~= nil then return r, g, b end
    -- The gradient helper (BarsCommon GradientFromValues) answers nil for a
    -- secret or missing value, so the health values reach it uncompared.
    if HealthGradientColorFromValues then
      r, g, b = HealthGradientColorFromValues(health, hp, maxHP)
      if issecretvalue(r) == true or r ~= nil then return r, g, b end
    end
    if GradientColor then return GradientColor(unit, nil, frame) end
    return nil
  end

  local pct = PlainHealthPercent(hp, maxHP)
  if pct ~= nil then
    if pct >= HealthThreshold(conf, keys) then return ResolveAboveThresholdRGB(conf, keys, unit, frame) end
    if issecretvalue(r) == true or r ~= nil then return r, g, b end
    if hp ~= nil and maxHP ~= nil and HealthGradientColorFromValues then
      r, g, b = HealthGradientColorFromValues(health, hp, maxHP)
      if r ~= nil then return r, g, b end
    end
  end
  local curve = EnsureThresholdColorCurve(holder, frame, conf, keys, unit)
  local color = EvaluateUnitCurve(unit, curve, true)
  if color and color.GetRGB then return color:GetRGB() end
  if GradientColor then return GradientColor(unit, nil, frame) end
  return ResolveAboveThresholdRGB(conf, keys, unit, frame)
end

-- One active gradient edge of a layer: a WHITE8 overlay fading from transparent
-- to the gradient end color toward that edge. Entered only while the layer's
-- gradient is enabled, so layers without one pay no extra call.
local function ApplyGradientOverlay(frame, holder, direction, clipWanted, dormant, r2, g2, b2)
  local overlay = EnsureOverlayTexture(holder, direction, clipWanted)
  local orientation = (direction == "up" or direction == "down") and "VERTICAL" or "HORIZONTAL"
  local minA, maxA = 0, 1
  if direction == "left" or direction == "down" then minA, maxA = 1, 0 end
  if overlay.SetGradient and CreateColor then
    local minColor = overlay._msufTexLayerMinColor
    if not minColor then
      minColor = CreateColor(r2, g2, b2, minA)
      overlay._msufTexLayerMinColor = minColor
    elseif minColor.SetRGBA then
      minColor:SetRGBA(r2, g2, b2, minA)
    else
      minColor.r, minColor.g, minColor.b, minColor.a = r2, g2, b2, minA
    end
    local maxColor = overlay._msufTexLayerMaxColor
    if not maxColor then
      maxColor = CreateColor(r2, g2, b2, maxA)
      overlay._msufTexLayerMaxColor = maxColor
    elseif maxColor.SetRGBA then
      maxColor:SetRGBA(r2, g2, b2, maxA)
    else
      maxColor.r, maxColor.g, maxColor.b, maxColor.a = r2, g2, b2, maxA
    end
    overlay:SetGradient(orientation, minColor, maxColor)
  elseif overlay.SetVertexColor then
    overlay:SetVertexColor(r2, g2, b2, 0.5)
  end
  overlay._msufStaticDecoration = true
  ApplyClip(frame, overlay, clipWanted, dormant)
  overlay:Show()
  return overlay
end

-- A fill-only slot uses a native flipbook. With explicit artwork the same
-- flipbook has its own surface, leaving the frame and aperture stationary.
local MOTION_ROOT = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\msuf_motion_"
local MOTION = {
  SWEEP = { "sweep", 256, 4 }, FLOW = { "flow", 256, 6 },
  SHIMMER = { "shimmer", 256, 5 }, PULSE = { "pulse", 128, 3 },
  EDGE_PULSE = { "pulse", 128, 3 },
  WAVE = { "wave", 128, 4 }, MOLTEN = { "molten", 128, 5 }, EMBERS = { "embers", 128, 4 },
}
for _, style in pairs(MOTION) do style[1] = MOTION_ROOT .. style[1] .. ".png" end

local function PlayMotion(holder)
  local m = holder.motion
  if m and m.style and not m.muted and not m.group:IsPlaying() then
    m.group:Play(m.reverse)
    m.playing = true
  end
  local glow = holder.frameGlow
  if glow and glow.active and not glow.group:IsPlaying() then glow.group:Play() end
  local rail = holder.rail
  if rail and rail.active and not rail.group:IsPlaying() then rail.group:Play(rail.reverse) end
end

local function StopMotion(holder)
  local m = holder.motion
  if m and m.playing then
    m.group:Stop()
    m.playing = nil
  end
  local glow = holder.frameGlow
  if glow and glow.group:IsPlaying() then glow.group:Stop() end
  local rail = holder.rail
  if rail and rail.group:IsPlaying() then rail.group:Stop() end
end

-- Only the existing animated health texture changes intensity. Leave holder
-- alpha (including secret health curves), clipping and flipbook phase intact.
local healthMotionFactor = 1
local function UpdateMotionFactor(frame)
  local layers = frame and frame._msufTexLayers
  if not layers then return end
  for slot = 1, #SLOT_PREFIXES do
    local holder = layers[slot]
    -- A hidden parent can show again without rebinding. A new match always runs BindMotion.
    if holder and holder.matched then
      if holder.fillEffect and holder.fillEffect.active then holder = holder.fillEffect end
      local m = holder.motion
      if m and m.style and not m.muted then
        holder.tex:SetAlpha(m.strength * healthMotionFactor)
      end
    end
  end
end

function TextureLayer.SetHealthMotionFactor(factor)
  factor = Clamp01(factor, 1)
  if healthMotionFactor == factor then return end
  healthMotionFactor = factor
  local frames = UF.frames
  if frames then
    UpdateMotionFactor(frames.player)
    UpdateMotionFactor(frames.target)
  end
end

local function InvisibleMotion(conf, keys)
  return Clamp01(conf[keys.Alpha], 1) == 0
    and (conf[keys.HealthLowAlphaEnabled] ~= true or Clamp01(conf[keys.HealthLowAlpha], 1) == 0)
end

local function BindMotion(holder, tex, bar, style, def, conf, keys, unitKey)
  local m = holder.motion
  if not m then
    local group = tex:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local flip = group:CreateAnimation("FlipBook")
    flip:SetSmoothing("NONE")
    flip:SetFlipBookColumns(1)
    m = { group = group, flip = flip }
    holder.motion = m
    holder:SetScript("OnHide", StopMotion)
    holder:SetScript("OnShow", PlayMotion)
  end
  local reverse = conf[keys.MotionReverse] == true and style ~= "PULSE" and style ~= "EDGE_PULSE"
  local speed = tonumber(conf[keys.MotionSpeed]) or 1
  if speed < 0.25 then speed = 0.25 elseif speed > 2 then speed = 2 end
  local region = conf[keys.MotionClip] ~= false and bar:GetStatusBarTexture() or bar
  if m.region ~= region or (style == "EDGE_PULSE") ~= (m.style == "EDGE_PULSE") then
    tex:ClearAllPoints()
    if style == "EDGE_PULSE" then
      tex:SetPoint("TOPLEFT", region, "TOPLEFT", 0, -1)
      tex:SetPoint("TOPRIGHT", region, "TOPRIGHT", 0, -1)
      tex:SetHeight(3)
    else
      tex:SetAllPoints(region)
    end
    m.region = region
  end
  if m.style ~= style or m.speed ~= speed or m.reverse ~= reverse then
    StopMotion(holder)
    if m.style ~= style then
      tex:SetTexture(def[1])
      tex._msufTexLayerAtlas = nil
      tex:SetTexCoord(0, 1, 0, 1)
      m.flip:SetFlipBookRows(def[2])
      m.flip:SetFlipBookFrames(def[2])
    end
    m.flip:SetDuration(def[3] / speed)
    m.style, m.speed, m.reverse = style, speed, reverse
  end
  local strength = Clamp01(conf[keys.MotionStrength], 0.35)
  m.muted = strength == 0 or InvisibleMotion(conf, keys)
  if m.muted then StopMotion(holder) end
  m.strength = strength
  local scaled = unitKey == "player" or unitKey == "target"
  tex:SetAlpha(scaled and strength * healthMotionFactor or strength)
end

local function RestoreStatic(holder, tex)
  if not holder.preparedParent then StopMotion(holder) end
  holder.motion.style, holder.motion.region = nil, nil
  tex:ClearAllPoints()
  tex:SetAllPoints(holder)
  tex:SetAlpha(1)
end

-- BEGIN generated frame apertures
-- tools/texture_layer_fit.py --write   (image width, height, left, top, right, bottom)
local ART = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\"
local FRAME_APERTURES = {
  [ART .. "msuf_texlayer_midnight_rail.png"] = { 768, 256, 82, 101, 699, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_midnight_vector.png"] = { 768, 256, 82, 100, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_voidglass_horizon.png"] = { 768, 256, 82, 92, 699, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_titanweave.png"] = { 768, 256, 84, 98, 698, 159, "0123", "0123", true },
  [ART .. "msuf_texlayer_runeblade.png"] = { 768, 256, 82, 101, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_emberforge.png"] = { 768, 256, 84, 98, 698, 158, "0123", "0123", true },
  [ART .. "msuf_texlayer_frostward.png"] = { 768, 256, 83, 100, 698, 159, "0123", "0123", true },
  [ART .. "msuf_texlayer_wildwood_night.png"] = { 768, 256, 82, 101, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_dawnsteel.png"] = { 768, 256, 83, 96, 698, 157, "0123", "0123", true },
  [ART .. "msuf_texlayer_bloodstone_edge.png"] = { 768, 256, 82, 100, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_astral_circuit.png"] = { 768, 256, 82, 96, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_grimthorn.png"] = { 768, 256, 82, 100, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_nightforged.png"] = { 768, 256, 74, 90, 698, 166, "0123", "0123", true },
  [ART .. "msuf_texlayer_obsidian_vanguard.png"] = { 768, 256, 75, 90, 698, 167, "0123", "0123", true },
  [ART .. "msuf_texlayer_astral_rune.png"] = { 768, 256, 83, 92, 698, 164, "0123", "0123", true },
  [ART .. "msuf_texlayer_dragonbone.png"] = { 768, 256, 84, 100, 698, 158, "0123", "0123", true },
  [ART .. "msuf_texlayer_verdant_thorn.png"] = { 768, 256, 75, 89, 698, 166, "0123", "0123", true },
  [ART .. "msuf_texlayer_minimal_eclipse.png"] = { 768, 256, 82, 101, 698, 156, "0123", "0123", true },
  [ART .. "msuf_texlayer_min_base_hairline.png"] = { 768, 256, 83, 91, 698, 165, "0123", "0123", true },
  [ART .. "msuf_texlayer_min_base_double_rail.png"] = { 768, 256, 100, 90, 668, 167, "0123", "0123" },
  [ART .. "msuf_texlayer_min_base_open_bracket.png"] = { 768, 256, 71, 60, 694, 196, "0123", "0123" },
  [ART .. "msuf_texlayer_min_base_center_notch.png"] = { 768, 256, 78, 91, 691, 167, "0123", "0123" },
  [ART .. "msuf_texlayer_min_base_stepped_tech.png"] = { 768, 256, 84, 96, 698, 160, "0123", "0123", true },
  [ART .. "msuf_texlayer_min_base_arcane_capsule.png"] = { 768, 256, 166, 79, 602, 179, "0123", "0123" },
  [ART .. "msuf_texlayer_min_base_split_horizon.png"] = { 768, 256, 69, 85, 699, 172, nil, "0123" },
  [ART .. "msuf_texlayer_min_base_asym_vector.png"] = { 768, 256, 70, 101, 686, 163, "0123", "0123" },
  [ART .. "msuf_texlayer_min_base_shard_corners.png"] = { 768, 256, 111, 65, 657, 191, "0123", "0123" },
  [ART .. "msuf_texlayer_min_base_eclipse_arc.png"] = { 768, 256, 120, 67, 647, 189, "0123", "0123" },
  [ART .. "msuf_texlayer_mod_safe_core.png"] = { 768, 256, 83, 94, 698, 163, "0123", "0123", true },
}
-- END generated frame apertures

-- One placement pass for the scene and the live frame. Coordinates describe
-- the inner window, measured from the top left. The HP track is independent
-- of its changing fill. Unknown files and atlases use their full rectangle.
-- The outer rectangle is stable when a unit temporarily has no resource:
-- HP then occupies the same rectangle. Keep the hidden fill masked for its
-- return, without registering for power events or doing work on HP writes.
function Artwork.FitAnchor(frame, includePower)
  if includePower == true and (frame.targetPowerBar or frame.powerBar) then
    local power = frame.MSUFSpec and frame.MSUFSpec.power
    if power and power.enabled == true and power.embed ~= false and power.detached ~= true then return frame._msufBarLayoutAnchor or frame end
  end
  return frame.hpBar or frame.Health or frame
end

function Artwork.PlaceStatic(holder, frame, conf, prefix, keys, source)
  local mode = conf[keys.AnchorTarget]
  holder.healthFit = mode == "HEALTH_FIT"
  local target = holder.healthFit and Artwork.FitAnchor(frame, conf[keys.IncludePower]) or ResolveAnchorTarget(frame, mode)
  local point, width, height, x, y
  if holder.healthFit then
    point, x, y = "CENTER", 0, 0
    width = RegionDimension(target, "GetWidth", 100)
    height = RegionDimension(target, "GetHeight", 16)
    local a = FRAME_APERTURES[source]
    if a then
      local sx, sy = width / (a[5] - a[3]), height / (a[6] - a[4])
      width, height = a[1] * sx, a[2] * sy
      x = (a[1] - a[3] - a[5]) * sx * 0.5
      y = (a[4] + a[6] - a[2]) * sy * 0.5
      if conf[keys.MirrorH] == true then x = -x end
      if conf[keys.MirrorV] == true then y = -y end
      local crop = conf[keys.CropMode]
      if crop == "TOP_HALF" or crop == "BOTTOM_HALF" then
        height = height * 0.5
        y = y + ((crop == "TOP_HALF") ~= (conf[keys.MirrorV] == true) and height or -height) * 0.5
      end
    end
  else
    point = conf[keys.Anchor]
    if not VALID_POINTS[point] then point = "TOP" end
    width, height = ResolveLayerSize(target, frame, conf, prefix, 100, 16, 1, keys)
    x, y = ResolveLayerOffsets(target, frame, conf, prefix, 100, 1, keys)
  end
  holder:SetSize(width, height)
  holder:ClearAllPoints()
  holder:SetPoint(point, target, point, x, y)
end

function Artwork.SetArtwork(tex, atlas, source, conf, prefix, keys)
  if atlas then
    tex:SetAtlas(atlas, false)
  else
    tex:SetTexture(source)
    if tex.SetTexCoord then tex:SetTexCoord(ResolveTexCoords(conf, prefix, keys)) end
  end
  tex._msufTexLayerAtlas = atlas
  ApplyColorTreatment(tex, conf, prefix, keys)
end

-- A native alpha animation on an additive copy preserves the actual artwork,
-- including the accent rails. No per-frame Lua, HP sampling or replacement fill.
function Artwork.BindFrameGlow(holder, atlas, source, conf, prefix, keys)
  local glow = holder.frameGlow
  if not glow then
    local tex = NewLayerTexture(holder, 1)
    tex:SetBlendMode("ADD")
    local group = tex:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(0)
    fade:SetSmoothing("IN_OUT")
    glow = { tex = tex, group = group, fade = fade }
    holder.frameGlow = glow
    if not holder.motion then
      holder:SetScript("OnHide", StopMotion)
      holder:SetScript("OnShow", PlayMotion)
    end
  end
  Artwork.SetArtwork(glow.tex, atlas, source, conf, prefix, keys)
  local strength = Clamp01(conf[keys.MotionStrength], 0.35)
  local speed = tonumber(conf[keys.MotionSpeed]) or 1
  if speed < 0.25 then speed = 0.25 elseif speed > 2 then speed = 2 end
  local muted = strength == 0 or InvisibleMotion(conf, keys)
  if muted or strength ~= glow.strength or speed ~= glow.speed then
    if glow.group:IsPlaying() then glow.group:Stop() end
    glow.fade:SetToAlpha(strength)
    glow.fade:SetDuration(1.5 / speed)
    glow.strength, glow.speed = strength, speed
  end
  glow.active = not muted
  glow.tex:SetShown(glow.active)
  if glow.active then return glow.tex end
end

local RAIL = ART .. "Rail\\"

function Artwork.DeferFit(frame, layout)
  if not frame.MSUFUnitKey then return end
  if not pendingFit then
    pendingFit = {}
    Surface.SetEvent("TextureLayer", "identity", "PLAYER_REGEN_ENABLED", true)
  end
  pendingFit[frame] = layout or pendingFit[frame] or true
end

function Artwork.RetireGlow(frame, glow)
  if glow.active then
    glow.active = false
    glow.group:Stop()
    glow.tex:Hide()
  end
  if glow.tex._msufTextureLayerRoundedClip then ApplyClip(frame, glow.tex, false, false) end
end

-- The mask is a full-size coverage map of the inlay. A native flipbook
-- moves the intensity across it without translating the artwork or reading HP.
function Artwork.NewRail(holder)
  local tex = NewLayerTexture(holder, 1)
  tex:SetBlendMode("ADD")
  local mask = holder:CreateMaskTexture(nil, "ARTWORK")
  mask:SetAllPoints(holder)
  tex:AddMaskTexture(mask)
  local rail = { tex = tex, mask = mask }
  holder.rail = rail
  if not holder.motion and not holder.frameGlow then
    holder:SetScript("OnHide", StopMotion)
    holder:SetScript("OnShow", PlayMotion)
  end
  return rail
end

function Artwork.RailAnimation(rail, scan)
  if scan then
    if not rail.scan then
      local group = rail.tex:CreateAnimationGroup()
      group:SetLooping("REPEAT")
      local flip = group:CreateAnimation("FlipBook")
      flip:SetSmoothing("NONE")
      flip:SetFlipBookColumns(1)
      flip:SetFlipBookRows(128)
      flip:SetFlipBookFrames(128)
      rail.scan, rail.flip = group, flip
    end
    rail.tex:SetTexture(RAIL .. "scan.png")
    rail.tex:SetVertexColor(1, 1, 1)
    rail.group = rail.scan
  else
    if not rail.pulse then
      local group = rail.tex:CreateAnimationGroup()
      group:SetLooping("BOUNCE")
      local fade = group:CreateAnimation("Alpha")
      fade:SetFromAlpha(0)
      fade:SetSmoothing("IN_OUT")
      rail.pulse, rail.fade = group, fade
    end
    rail.tex:SetTexture(WHITE8)
    rail.tex:SetTexCoord(0, 1, 0, 1)
    rail.tex:SetVertexColor(.32, .75, 1)
    rail.tex:SetAlpha(1)
    rail.group = rail.pulse
  end
end

function Artwork.BindRail(frame, holder, source, variants, conf, keys, scan)
  local flip = 1 + (conf[keys.MirrorH] == true and 1 or 0) + (conf[keys.MirrorV] == true and 2 or 0)
  local rail = holder.rail
  local reverse = scan and conf[keys.MotionReverse] == true
  local speed = math.max(.25, math.min(2, tonumber(conf[keys.MotionSpeed]) or 1))
  local strength = Clamp01(conf[keys.MotionStrength], .35)
  local changed = not rail or rail.source ~= source or rail.orientation ~= flip or rail.scanning ~= scan
  if changed and InCombatLockdown and InCombatLockdown() then
    if rail then Artwork.RetireGlow(frame, rail) end
    Artwork.DeferFit(frame, "layout")
    return
  end
  if not rail then rail = Artwork.NewRail(holder) end
  if changed or rail.speed ~= speed or rail.strength ~= strength or rail.reverse ~= reverse then
    if rail.group and rail.group:IsPlaying() then rail.group:Stop() end
    if rail.source ~= source or rail.orientation ~= flip then
      local map = RAIL .. source:sub(#ART + 1, -5) .. "_" .. variants:sub(flip, flip) .. ".png"
      rail.mask:SetTexture(map, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      rail.source, rail.orientation = source, flip
    end
    if rail.scanning ~= scan then Artwork.RailAnimation(rail, scan) end
    if scan then
      rail.flip:SetDuration(2.4 / speed)
      rail.tex:SetAlpha(strength)
    else
      rail.fade:SetToAlpha(strength)
      rail.fade:SetDuration(1 / speed)
    end
    rail.speed, rail.strength, rail.reverse, rail.scanning = speed, strength, reverse, scan
  end
  if strength == 0 or InvisibleMotion(conf, keys) then
    if rail.active then Artwork.RetireGlow(frame, rail) else rail.tex:Hide() end
    return
  end
  rail.active = true
  rail.tex:Show()
  return rail.tex
end

function Artwork.ApplyArtwork(holder, tex, frame, conf, prefix, keys, style)
  if holder.motion and holder.motion.style then RestoreStatic(holder, tex) end
  local atlas = ResolveLayerAtlas(conf, prefix, keys)
  if not tex.SetAtlas then atlas = nil end
  local source
  if not atlas then source = ResolveLayerTexture(conf, prefix, keys) end
  Artwork.PlaceStatic(holder, frame, conf, prefix, keys, source)
  Artwork.SetArtwork(tex, atlas, source, conf, prefix, keys)
  if tex.SetBlendMode then
    tex:SetBlendMode(conf[keys.BlendMode] == "ADD" and "ADD" or "BLEND")
  end
  local directed = style == "FRAME_SCAN" or style == "FRAME_BEACON"
  local crop = conf[keys.CropMode]
  local data = FRAME_APERTURES[source]
  if holder.healthFit and data and data[9] and crop ~= "TOP_HALF" and crop ~= "BOTTOM_HALF" then
    local joint = holder.joint
    if not joint then
      joint = NewLayerTexture(holder, -1)
      joint:SetVertexColor(.072, .082, .108)
      holder.joint = joint
    end
    if joint._source ~= source then
      joint:SetTexture(ART .. "Fit\\" .. source:sub(#ART + 1, -5) .. "_joint.png")
      joint._source = source
    end
    local mh, mv = conf[keys.MirrorH] == true, conf[keys.MirrorV] == true
    if joint._mirrorH ~= mh or joint._mirrorV ~= mv then
      joint:SetTexCoord(mh and 1 or 0, mh and 0 or 1, mv and 1 or 0, mv and 0 or 1)
      joint._mirrorH, joint._mirrorV = mh, mv
    end
    if not joint._active then joint:Show() joint._active = true end
  elseif holder.joint and holder.joint._active then
    holder.joint:Hide()
    holder.joint._active = nil
  end
  if directed and data and data[8] and crop ~= "TOP_HALF" and crop ~= "BOTTOM_HALF" then
    if holder.frameGlow then Artwork.RetireGlow(frame, holder.frameGlow) end
    return Artwork.BindRail(frame, holder, source, data[8], conf, keys, style == "FRAME_SCAN")
  end
  if holder.rail then Artwork.RetireGlow(frame, holder.rail) end
  if style == "FRAME_GLOW" or directed then return Artwork.BindFrameGlow(holder, atlas, source, conf, prefix, keys) end
  if holder.frameGlow then Artwork.RetireGlow(frame, holder.frameGlow) end
end


-- The first full frame with stable geometry owns the track, including during a fade.
-- Conditional layers and half-frames must never leave a hidden cutout behind.
function Artwork.TrackMask(conf)
  for i = 1, #SLOT_KEYS do
    local k = SLOT_KEYS[i]
    if conf[k.Enabled] == true and conf[k.AnchorTarget] == "HEALTH_FIT"
      and conf[k.SourceMode] ~= "SHAREDMEDIA" and conf[k.SourceMode] ~= "ATLAS"
      and conf[k.CropMode] ~= "TOP_HALF" and conf[k.CropMode] ~= "BOTTOM_HALF"
      and conf[k.TargetOnly] ~= true and (not conf[k.Visibility] or conf[k.Visibility] == "ALWAYS"
        or conf[k.Visibility] == "FADE_OOC" or conf[k.Visibility] == "FADE_COMBAT")
      and conf[k.HealthCondition] ~= "BELOW" and conf[k.HealthLowAlphaEnabled] ~= true
      and (tonumber(conf[k.Alpha]) or 1) > 0 then
      local path = conf[k.CustomTexturePath]
      local a = FRAME_APERTURES[path]
      if a then
        if not a[7] then return end
        local flip = 1 + (conf[k.MirrorH] == true and 1 or 0) + (conf[k.MirrorV] == true and 2 or 0)
        return ART .. "Fit\\" .. path:sub(#ART + 1, -5) .. "_" .. a[7]:sub(flip, flip) .. ".png", conf[k.IncludePower]
      end
    end
  end
end

local MASK, BOUND = "_msufArtMask", "_msufArtBound"

-- Compare the actual fill textures. A status bar can replace its fill in
-- place, so caching only the anchor or the artwork would leave stale masks.
function Artwork.AddFill(list, bar)
  if bar and bar.GetStatusBarTexture and bar._msufPredictionMode ~= 4 then
    list[#list + 1] = bar:GetStatusBarTexture()
    list[#list + 1] = bar._msufFillOverlay
  end
end

function Artwork.AddSurface(list, gloss, gradients)
  if gloss then
    list[#list + 1] = gloss.upper
    list[#list + 1] = gloss.lower
  end
  if gradients then
    for direction in pairs(GRADIENT_DIR_SUFFIXES) do list[#list + 1] = gradients[direction] end
  end
end

function Artwork.AddTrail(list, trail)
  if not trail then return end
  local pool = trail._msufLossTrailPool
  if not pool then return Artwork.AddFill(list, trail) end
  for i = 1, #pool do Artwork.AddFill(list, pool[i]) end
end

function Artwork.CollectTrackRegions(f, list, anchor, conf)
  for i = #list, 1, -1 do list[i] = nil end
  Artwork.AddFill(list, f.hpBar)
  Artwork.AddFill(list, f.healthBackgroundBar)
  list[#list + 1] = f.hpBarBG
  list[#list + 1] = f.hpBar._msufTenths
  if f._msufCombatArt then
    list[#list + 1] = f._msufCombatArt.line
    list[#list + 1] = f._msufCombatArt.lock
    list[#list + 1] = f.hpBar._msufImpactLight
  end
  Artwork.AddFill(list, f.tempMaxHealthBar)
  Artwork.AddFill(list, f.absorbBar)
  Artwork.AddFill(list, f.healAbsorbBar)
  Artwork.AddFill(list, f.overAbsorbGlowBar)
  Artwork.AddFill(list, f.incomingHealBar)
  if f.selfHealPredBar ~= f.incomingHealBar then Artwork.AddFill(list, f.selfHealPredBar) end
  Artwork.AddSurface(list, f.hpGloss, f.hpGradients)
  Artwork.AddTrail(list, f.healthLossTrail)
  list[#list + 1] = f.tempMaxHealthBackground
  local parts = f._msufHealthFxRegions
  for i = 1, parts and #parts or 0 do
    if not parts[i]._msufFxFree then list[#list + 1] = parts[i] end
  end
  -- A flipbook follows the size of the fill, not its mask stack. Apply
  -- the same outer silhouette to it, independently of the ten HP gaps.
  local layers = f._msufTexLayers
  if layers then
    for i = 1, #SLOT_KEYS do
      local layer, k = layers[i], SLOT_KEYS[i]
      if layer and layer.fillEffect and layer.fillEffect.active then layer = layer.fillEffect end
      if layer and layer.motion and layer.motion.style and conf[k.Enabled] == true and MOTION[conf[k.Motion]] then
        list[#list + 1] = layer.tex
      end
    end
  end
  if anchor == (f._msufBarLayoutAnchor or f) then
    local power = f.targetPowerBar or f.powerBar
    Artwork.AddFill(list, power)
    list[#list + 1] = power and power._msufTenths
    list[#list + 1] = f.powerBarBG
    Artwork.AddSurface(list, f.powerGloss, f.powerGradients)
    Artwork.AddTrail(list, f.powerLossTrail)
  end
end

function Artwork.SameTrack(f, list, path, anchor)
  if f._msufArtPath ~= path or f._msufArtAnchor ~= anchor or f._msufArtCount ~= #list then return false end
  local bound = f[BOUND]
  if not bound then return false end
  for i = 1, #list do
    if not bound[list[i]] then return false end
  end
  return true
end

function Artwork.FitTrack(f, conf)
  if not f.hpBar then return end
  local path, includePower, anchor
  if conf then path, includePower = Artwork.TrackMask(conf) end
  local list = f._msufArtRegions
  if path then
    if not list then list = {} f._msufArtRegions = list end
    anchor = Artwork.FitAnchor(f, includePower)
    Artwork.CollectTrackRegions(f, list, anchor, conf)
    if f._msufArtHover then list[#list + 1] = f.hpBar._msufFitHover end
    if Artwork.SameTrack(f, list, path, anchor) then return end
  elseif not f[BOUND] then
    return
  end
  if InCombatLockdown and InCombatLockdown() then
    Artwork.DeferFit(f)
    return
  end
  local kit = MSUF.RoundedSurfaceKit
  local changed = (f._msufArtPath ~= nil) ~= (path ~= nil)
  local previous = f._msufArtHover
  local hovered = previous and previous:IsShown()
  if hovered then previous:Hide() end
  f._msufArtHover = nil
  if path then
    -- Hover is functional feedback. Keep it on the masked HP surface even
    -- when the decorative artwork is invisible in combat.
    local bar = f.hpBar
    local hover = bar._msufFitHover
    if not hover then
      hover = PixelLayoutRegion(bar:CreateTexture(nil, "OVERLAY", nil, 7))
      hover:SetAllPoints(bar)
      hover:SetColorTexture(1, 1, 1, 1)
      hover:SetBlendMode("ADD")
      hover:Hide()
      bar._msufFitHover = hover
    end
    if list[#list] ~= hover then list[#list + 1] = hover end
    f._msufArtHover = hover
    if f._msufHL and f._msufHL:IsShown() then
      f._msufHL:Hide()
      hovered = true
    end
    kit.BeginMaskRefresh(f, BOUND)
    for i = 1, #list do kit.MaskTextureWith(f, list[i], MASK, BOUND, anchor, path) end
    kit.EndMaskRefresh(f, MASK, BOUND)
    f._msufArtPath, f._msufArtAnchor, f._msufArtCount = path, anchor, #list
  else
    kit.ClearMasks(f, MASK, BOUND)
    f._msufArtPath, f._msufArtAnchor, f._msufArtCount = nil, nil, nil
    if list then for i = #list, 1, -1 do list[i] = nil end end
  end
  if changed and f.MSUFBorderEdges then UF.elements.Borders.SyncFittedOutline(f) end
  if hovered then MSUF.Highlight.UnitEnter(f) end
end

function Artwork.FlushTrackMasks()
  if InCombatLockdown and InCombatLockdown() then return end
  local pending = pendingFit
  pendingFit = nil
  for f, kind in pairs(pending) do
    if kind == "layout" then
      -- The full layout runs before the dynamic slots. Keep the return
      -- transition on this first pass, before it consumes the combat state.
      TextureLayer.ApplyToUnitFrame(f, "PLAYER_REGEN_ENABLED")
    else
      Artwork.FitTrack(f, ConfForUnitKey(f.MSUFUnitKey))
    end
  end
  Surface.SetEvent("TextureLayer", "identity", "PLAYER_REGEN_ENABLED", wantRegenEvents)
end

-- Animate a separate alpha lane. The holder may carry a secret health
-- curve. Never read or replace that alpha, and never move the HP track.
local function SettleFade(fade)
  fade:SetAlpha(fade.goal)
  if fade.goal == 0 and fade:IsShown() then fade:Hide() end
end

local function NewFade(parent)
  local fade = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
  fade.goal = 1
  fade:EnableMouse(false)
  fade:SetAllPoints(parent)
  fade.group = fade:CreateAnimationGroup()
  if fade.group.SetToFinalAlpha then fade.group:SetToFinalAlpha(true) end
  fade.blend = fade.group:CreateAnimation("Alpha")
  fade.blend:SetSmoothing("NONE")
  fade.group:SetScript("OnFinished", function() SettleFade(fade) end)
  fade:SetScript("OnHide", function()
    if fade.group:IsPlaying() then fade.group:Stop() end
    SettleFade(fade)
  end)
  return fade
end

local function AttachFade(holder, parent)
  local fade = holder._msufIdleFade
  if fade then
    holder._msufIdleFade = nil
    if fade:GetParent() ~= parent then
      fade:SetParent(parent)
      fade:SetAllPoints(parent)
    end
  else
    fade = NewFade(parent)
  end
  holder:SetParent(fade)
  holder._msufTexLayerLevel = nil
  holder._msufFade = fade
  return fade
end

-- Only the decoration moves. A short native placement step puts the returning
-- art at its previous position, including when a combat transition reverses.
local travel = { LEFT = { -18, 0 }, RIGHT = { 18, 0 }, UP = { 0, 9 }, DOWN = { 0, -9 } }
local function ConfigureTransition(fade, conf, keys)
  local move = travel[conf[keys.Transition]]
  local speed = math.max(.25, math.min(2, tonumber(conf[keys.TransitionSpeed]) or 1))
  if fade.move == move and fade.speed == speed then return false end
  if fade.group:IsPlaying() then fade.group:Stop() SettleFade(fade) end
  if move and not fade.slide then
    fade.origin = fade.group:CreateAnimation("Translation")
    fade.origin:SetOrder(1)
    fade.origin:SetDuration(.001)
    fade.slide = fade.group:CreateAnimation("Translation")
    fade.slide:SetOrder(2)
    fade.slide:SetSmoothing("NONE")
    fade.blend:SetOrder(2)
  end
  fade.move, fade.speed = move, speed
  return true
end

local function CombatFade(fade, active, event)
  -- Never suppress a combat-only layer on the editable out-of-combat frame.
  -- A real regen edge still owns the transition while edit mode shuts down.
  local editing = fade.combatOnly and not event and MSUF_UnitEditModeActive == true
  -- Synthetic preview edges must never update Util.InCombat's live combat latch.
  local goal = 1
  if active and not editing then
    local fighting = event == "PREVIEW_IN" or (event ~= "PREVIEW_OUT" and InCombat(event) == true)
    if fighting ~= fade.combatOnly then goal = 0 end
  end
  if fade.goal == goal and event then return end
  local start = fade.goal
  if fade.group:IsPlaying() then
    if active and start == goal then return end
    start = fade.start + (start - fade.start) * fade.blend:GetProgress()
    fade.group:Stop()
  end
  fade.goal = goal
  if goal == 1 then fade:Show() end
  if not event or not start or start == goal or not fade:IsVisible() then
    SettleFade(fade)
    return
  end
  fade.start = start
  fade.blend:SetFromAlpha(start)
  fade.blend:SetToAlpha(goal)
  local duration = (goal == 0 and .20 or .36) * math.abs(goal - start) / fade.speed
  fade.blend:SetDuration(duration)
  if fade.slide then
    local move = fade.move
    local x, y = move and move[1] or 0, move and move[2] or 0
    fade.origin:SetOffset(x * (1 - start), y * (1 - start))
    fade.slide:SetOffset(x * (start - goal), y * (start - goal))
    fade.slide:SetDuration(duration)
  end
  fade:SetAlpha(start)
  fade.group:Play()
end

local function SyncHolderParent(frame, holder, visualParent)
  if not frame._msufHealthVisualRoot or not holder then return true end
  local root = holder._msufFade or holder
  if (holder.preparedParent or root:GetParent()) == visualParent then return true end
  if InCombatLockdown and InCombatLockdown() then return false end
  root:SetParent(visualParent)
  if holder.preparedParent then holder.preparedParent = visualParent end
  if root ~= holder then root:SetAllPoints(visualParent) end
  holder._msufTexLayerLevel = nil
  return true
end

-- Old effect-only slots intentionally have no artwork. If a source is
-- selected, keep it and give the flipbook its own reusable, masked surface.
function Artwork.SelectedArtwork(conf, keys)
  local mode = conf[keys.SourceMode]
  local source = conf[keys.CustomTexturePath]
  if mode == "ATLAS" then source = conf[keys.Atlas] elseif mode == "SHAREDMEDIA" then source = conf[keys.Texture] end
  if not mode and (not source or source == "") then source = conf[keys.Texture] end
  return type(source) == "string" and source ~= ""
end

function Artwork.RetireFillEffect(frame, child)
  if not child or not child.active then return end
  child:Hide()
  ApplyClip(frame, child.tex, false)
  child.active = nil
end

function Artwork.SyncFillEffect(holder, frame, bar, style, def, conf, keys, unitKey)
  local child = holder.fillEffect
  if not def or not Artwork.SelectedArtwork(conf, keys) then
    Artwork.RetireFillEffect(frame, child)
    return def
  end
  if not child then
    if InCombatLockdown and InCombatLockdown() then
      Artwork.DeferFit(frame, "layout")
      return
    end
    child = PixelLayoutRegion(CreateFrame("Frame", nil, holder))
    child:EnableMouse(false)
    child.tex = NewLayerTexture(child, 0)
    holder.fillEffect = child
  end
  if child.bar ~= bar then
    child:ClearAllPoints()
    child:SetAllPoints(bar)
    child.bar = bar
  end
  child.tex:SetBlendMode(conf[keys.BlendMode] == "ADD" and "ADD" or "BLEND")
  ApplyColorTreatment(child.tex, conf, keys.prefix, keys)
  BindMotion(child, child.tex, bar, style, def, conf, keys, unitKey)
  ApplyClip(frame, child.tex, true, not Surface.IsDecoratorActive("RoundedFrames"))
  child.active = true
  child:Show()
  if child:IsVisible() then PlayMotion(child) end
end

local function SyncFade(holder, parent, fade, fading, conf, keys, event, preview)
  if fading and not fade then fade = AttachFade(holder, parent) end
  if not fade then return end
  local combatOnly = conf[keys.Visibility] == "FADE_COMBAT"
  local changed = ConfigureTransition(fade, conf, keys) or fade.combatOnly ~= combatOnly
  fade.combatOnly = combatOnly
  if preview and not fade:IsShown() then
    fade.goal = 1
    fade:SetAlpha(1)
    fade:Show()
    changed = true
  end
  if preview and changed and fade:IsVisible() then
    fade.goal = 0
    CombatFade(fade, false, "preview")
  elseif not preview then
    CombatFade(fade, fading, event)
  end
  return fade
end

-- Visual changes only. The secure unit button, anchors and HP geometry never move.
function Artwork.NewCombatLight(bar, height, red, green, blue)
  local light = PixelLayoutRegion(bar:CreateTexture(nil, "OVERLAY", nil, 5))
  light:SetColorTexture(red, green, blue, 1)
  light:SetBlendMode("ADD")
  light:SetAlpha(0)
  light:SetHeight(height)
  local group = light:CreateAnimationGroup()
  local flash = group:CreateAnimation("Alpha")
  flash:SetFromAlpha(.82)
  flash:SetToAlpha(0)
  flash:SetDuration(.26)
  flash:SetSmoothing("OUT")
  light.pulse, light.flash = group, flash
  return light
end

function Artwork.NewCombatArt(bar)
  local line = Artwork.NewCombatLight(bar, 1, .19, .62, 1)
  line:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 12, 1)
  line:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -12, 1)
  local lock = Artwork.NewCombatLight(bar, 2, .38, .79, 1)
  lock:SetPoint("BOTTOMLEFT", line)
  lock:SetPoint("BOTTOMRIGHT", line)
  lock.flash:SetStartDelay(.28)
  return { line = line, lock = lock }
end

local function SyncCombatArt(frame, conf, event, live, preparing)
  local bar = frame.hpBar
  local art = frame._msufCombatArt
  local fit = conf.texLayerEnabled and conf.texLayerAnchorTarget == "HEALTH_FIT"
  local compact = fit and conf.texLayerVisibility == "FADE_OOC"
  local active = compact and (conf.texLayerCombatRail or conf.texLayerCombatPortrait or conf.texLayerCombatLevel or conf.texLayerReturnFlash)
  local feedback = fit and (conf.texLayerShieldPulse or conf.texLayerImpact)
  if not bar or not (art or active or feedback) then return end
  if not art then
    if InCombatLockdown and InCombatLockdown() then return Artwork.DeferFit(frame, "layout") end
    art = Artwork.NewCombatArt(bar)
    frame._msufCombatArt = art
  end
  local combat = compact and ((live and InCombat(event) == true) or (not live and frame._msufPreviewCombat == true)) or false
  if not event or preparing then
    bar._msufImpactThreshold = fit and conf.texLayerImpact and .10 or nil
    frame._msufShieldPulse = fit and conf.texLayerShieldPulse or nil
    if bar._msufImpactThreshold and not bar._msufImpactLight then
      local light = Artwork.NewCombatLight(bar, 1, 1, .73, .45)
      bar._msufImpactLight = light
    elseif not bar._msufImpactThreshold and bar._msufImpactLight then
      bar._msufImpactLight.pulse:Stop()
    end
    if bar._msufImpactThreshold then MSUF.UFBarTextCommon.AnchorImpactLight(bar, bar._msufImpactLight) end
    if not frame._msufShieldPulse and frame._msufShieldIntro then frame._msufShieldIntro:Stop() end
  end
  local holder = frame.MSUFPortraitHolder
  local reduce = combat and conf.texLayerCombatPortrait == true and not conf.portraitClickable
  if holder and reduce ~= (art.reduced == true) then
    -- The edge chooses the look. A new lockdown can already block the restore.
    local locked = combat or InCombatLockdown and InCombatLockdown()
    local protected = locked and holder.IsProtected and holder:IsProtected()
    if issecretvalue(protected) or protected then
      if art.reduced then Artwork.DeferFit(frame, "layout") end
    elseif reduce then
      local scale = holder:GetScale()
      if not issecretvalue(scale) and type(scale) == "number" then
        art.baseScale, art.reduced = scale, true
        holder:SetScale(scale * .7)
      end
    else
      holder:SetScale(art.baseScale)
      art.reduced = nil
    end
  end
  local hide = combat and conf.texLayerCombatLevel == true or false
  if hide ~= (frame._msufCompactLevel == true) then
    frame._msufCompactLevel = hide or nil
    if live and frame.levelText and frame.MSUFSpec then UF.RefreshCompactLevel(frame) end

  end
  if combat ~= art.inCombat or not event or preparing then
    art.lock.pulse:Stop()
    art.line:SetAlpha(combat and conf.texLayerCombatRail and .75 or 0)
    if (event == "PLAYER_REGEN_ENABLED" or event == "PREVIEW_OUT") and art.inCombat and compact and conf.texLayerReturnFlash and bar:IsVisible() then
      art.lock.pulse:Play()
    end
    art.inCombat = combat
  end
end

-- Only prepared slots reach the painter. Combat-only transitions return in ApplySlot.
local function PaintSlot(frame, holder, conf, unitKey, keys, style, fade, visible)
  local prefix = keys.prefix
  ApplyLayerStrata(frame, holder, conf[keys.Strata])
  if holder.SetFrameLevel and frame.GetFrameLevel then
    local offset = tonumber(conf[keys.Level]) or 1
    if offset < 0 then offset = 0 elseif offset > 30 then offset = 30 end
    local level = Layers.FrameElementLevel and Layers.FrameElementLevel(frame, offset, 1, 0)
      or ((frame:GetFrameLevel() or 0) + offset)
    if holder._msufTexLayerLevel ~= level then
      holder:SetFrameLevel(level)
      holder._msufTexLayerLevel = level
    end
  end

  -- Alpha: the frame lane (range fade, ooc fade) is inherited from the parent
  -- unless the user detaches the layer from it; the layer's own alpha always
  -- applies on top.
  if holder.SetIgnoreParentAlpha then
    local ignore = not frame._msufHealthVisualRoot and conf[keys.FollowFrameAlpha] == false
    if fade then fade:SetIgnoreParentAlpha(ignore) end
    holder:SetIgnoreParentAlpha(not fade and ignore)
  end
  -- Placement: anchor to the frame or one of its elements.
  local bar = frame.hpBar or frame.Health
  local def = bar and bar.GetStatusBarTexture and MOTION[style]
  if def or holder.fillEffect then def = Artwork.SyncFillEffect(holder, frame, bar, style, def, conf, keys, unitKey) end
  local clipWanted = (def and true) or conf[keys.RoundedClip] == true
  local dormant = clipWanted and not Surface.IsDecoratorActive("RoundedFrames")
  local tex = EnsureBaseTexture(holder, clipWanted)
  local accent
  if def then
    if holder.joint and holder.joint._active then holder.joint:Hide() holder.joint._active = nil end
    if holder.frameGlow then Artwork.RetireGlow(frame, holder.frameGlow) end
    if holder.rail then Artwork.RetireGlow(frame, holder.rail) end
    holder:ClearAllPoints()
    holder:SetAllPoints(bar)
    BindMotion(holder, tex, bar, style, def, conf, keys, unitKey)
    ApplyColorTreatment(tex, conf, prefix, keys)
    tex:SetBlendMode(conf[keys.BlendMode] == "ADD" and "ADD" or "BLEND")
  else
    accent = Artwork.ApplyArtwork(holder, tex, frame, conf, prefix, keys, style)
  end

  local colorMode = conf[keys.ColorMode]
  local hp, maxHP
  if colorMode == "HEALTH" or conf[keys.HealthCondition] == "BELOW" or conf[keys.HealthLowAlphaEnabled] == true then
    if frame._msufSceneHP then hp, maxHP = frame._msufSceneHP, frame._msufSceneHPMax else hp, maxHP = ColdHealthValues(unitKey) end
  end
  local r, g, b
  if colorMode == "CLASS" then
    if frame._msufSceneClass then r, g, b = MSUF.UF.Config.ClassColor(frame._msufSceneClass) else r, g, b = ResolveClassRGB(unitKey) end
  elseif colorMode == "HEALTH" then
    r, g, b = ResolveHealthRGB(holder, frame, conf, keys, unitKey, hp, maxHP)
  end
  if issecretvalue(r) ~= true and not r then
    r = Clamp01(conf[keys.ColorR], 1)
    g = Clamp01(conf[keys.ColorG], 1)
    b = Clamp01(conf[keys.ColorB], 1)
  end
  if colorMode == "HEALTH" then
    ApplyHealthBaseColor(holder, tex, r, g, b)
  else
    ApplyBaseColor(holder, tex, r, g, b)
  end
  tex._msufStaticDecoration = not def or nil
  ApplyClip(frame, tex, clipWanted, dormant)
  local featherTextures = holder._msufTexLayerFeatherTextures
  if not featherTextures then
    featherTextures = {}
    holder._msufTexLayerFeatherTextures = featherTextures
  end
  featherTextures[1] = tex
  local featherCount = 1
  if accent then
    accent._msufStaticDecoration = true
    ApplyClip(frame, accent, clipWanted, dormant)
    featherTextures[2], featherCount = accent, 2
  end

  local joint = holder.joint
  if joint then
    if joint._active then
      joint._msufStaticDecoration = true
      if clipWanted or joint._msufTextureLayerRoundedClip then ApplyClip(frame, joint, clipWanted, dormant) end
      featherCount = featherCount + 1
      featherTextures[featherCount] = joint
    elseif joint._msufTextureLayerRoundedClip then
      ApplyClip(frame, joint, false)
    end
  end

  -- Bars-style multi-direction gradient: one WHITE8 overlay per active edge,
  -- fading from transparent to the gradient end color toward that edge.
  if not def and conf[keys.GradientEnabled] == true then
    local r2 = Clamp01(conf[keys.Gradient2R], 0)
    local g2 = Clamp01(conf[keys.Gradient2G], 0)
    local b2 = Clamp01(conf[keys.Gradient2B], 0)
    for direction, suffix in pairs(GRADIENT_DIR_SUFFIXES) do
      local value = conf[keys[suffix]]
      if (direction == "right" and value ~= false) or value == true then
        featherCount = featherCount + 1
        featherTextures[featherCount] = ApplyGradientOverlay(frame, holder, direction, clipWanted, dormant, r2, g2, b2)
      else
        local overlay = holder.grads and holder.grads[direction]
        if overlay then overlay:Hide() end
      end
    end
  elseif holder.grads then
    for _, overlay in pairs(holder.grads) do overlay:Hide() end
  end
  for i = featherCount + 1, #featherTextures do featherTextures[i] = nil end
  ApplySoftEdgeMask(holder, featherTextures, conf[keys.EdgeSoftness])
  holder.clipApplied = clipWanted or nil
  if visible then
    holder:Show()
    if (def or accent) and holder:IsVisible() then PlayMotion(holder) end
  end
  ApplyHealthVisibility(holder, conf, keys, unitKey, hp, maxHP)
end

local function ApplySlot(frame, conf, unitKey, slot, event, preparing)
  if slot == 1 then SyncCombatArt(frame, conf, event, unitKey ~= nil, preparing) end
  local keys = SLOT_KEYS[slot]
  local prefix = keys.prefix
  local holders = frame._msufTexLayers
  local holder = holders and holders[slot]
  local enabled = conf[keys.Enabled]
  if not enabled then
    if not holder then return end
    if holder.fillEffect then Artwork.RetireFillEffect(frame, holder.fillEffect) end
  end
  local fading = enabled and (conf[keys.Visibility] == "FADE_OOC" or conf[keys.Visibility] == "FADE_COMBAT")
  local fade = holder and holder._msufFade
  if fade and not fading then
    -- Restore the ordinary hierarchy before follow-alpha and hidden-slot
    -- preparation run. Keep one dormant native group for the next opt-in.
    if InCombatLockdown and InCombatLockdown() then
      holder:Hide()
      Artwork.DeferFit(frame, "layout")
      return
    end
    if fade.group:IsPlaying() then fade.group:Stop() end
    holder:SetParent(fade:GetParent())
    holder._msufTexLayerLevel = nil
    holder._msufFade, holder._msufIdleFade = nil, fade
    fade:Hide()
    fade = nil
  end
  if event and fading and fade and not preparing then
    CombatFade(fade, true, event)
    if fade.goal == 1 and frame._msufFadeHealth and (conf[keys.ColorMode] == "HEALTH"
      or conf[keys.HealthCondition] == "BELOW" or conf[keys.HealthLowAlphaEnabled] == true) then
      ApplyHealthStateSlot(frame, conf, unitKey, slot, ColdHealthValues(unitKey))
    end
    return
  end
  local style = conf[keys.Motion]
  local visible = enabled == true and LayerVisible(conf, prefix, frame, unitKey, keys, event)
  if not visible then
    if holder then
      if fade then CombatFade(fade, false) end
      if holder.rail and (not enabled or (style ~= "FRAME_SCAN" and style ~= "FRAME_BEACON")) then
        Artwork.RetireGlow(frame, holder.rail)
      end
      if holder.frameGlow and (not enabled or style ~= "FRAME_GLOW") then Artwork.RetireGlow(frame, holder.frameGlow) end
      if not holder.preparedParent then
        if holder.motion or holder.frameGlow or holder.rail then StopMotion(holder) end
        ClearSoftEdgeMask(holder)
        holder:Hide()
        holder.matched = nil
      end
    end
    if not (preparing and enabled) then return enabled end
    -- Lockdown freezes shape masks. Prepare the surface that will carry the motion before combat.
    local motion = MOTION[style]
    local ownFill = motion and Artwork.SelectedArtwork(conf, keys) or nil
    local direct = motion and not ownFill or nil
    local active = holder and holder.fillEffect and holder.fillEffect.active
    local clipWanted = conf[keys.RoundedClip] == true or direct
    if not ((fading and not fade) or (not holder and conf[keys.AnchorTarget] == "HEALTH_FIT")
      or (style == "FRAME_GLOW" and not (holder and holder.frameGlow))
      or style == "FRAME_SCAN" or style == "FRAME_BEACON"
      or ownFill ~= active
      -- Direct motion follows the split health track, static artwork the outline.
      or (holder and (holder.clipApplied ~= clipWanted or holder.tex._msufStaticDecoration == direct))
      or (motion and (conf.texLayerAnchorTarget == "HEALTH_FIT"
        or conf.texLayer2AnchorTarget == "HEALTH_FIT" or conf.texLayer3AnchorTarget == "HEALTH_FIT")))
      then return enabled end
    if InCombatLockdown and InCombatLockdown() then
      Artwork.DeferFit(frame, "layout")
      return enabled
    end
  end

  local visualParent = frame._msufHealthVisualRoot or frame
  if frame._msufHealthVisualRoot and conf[keys.FollowFrameAlpha] == false then
    visualParent = MSUF.UF.EnsureHealthVisualRoot(frame, true, not visible)
    if not visualParent then return end
  end
  if fading and not fade and InCombatLockdown and InCombatLockdown() then
    if holder then holder:Hide() end
    Artwork.DeferFit(frame, "layout")
    return
  end
  if not SyncHolderParent(frame, holder, visualParent) then return end
  if not holder then
    if not holders then
      holders = {}
      frame._msufTexLayers = holders
    end
    holder = PixelLayoutRegion(CreateFrame("Frame", nil, visualParent))
    holder:EnableMouse(false)
    if not visible then holder:Hide() end
    holders[slot] = holder
  end

  fade = SyncFade(holder, visualParent, fade, fading, conf, keys, event, not unitKey)
  if not unitKey and fade and frame._msufPreviewCombat then CombatFade(fade, true, "PREVIEW_IN") end
  -- A prepainted layer stays hidden on this parent until its first match.
  holder.preparedParent = not visible and visualParent
  holder.matched = visible
  PaintSlot(frame, holder, conf, unitKey, keys, style, fade, visible)
end

-- Nine boundaries, one static texture. Anchor to the whole track, so
-- the marks never move when the fill changes or the bar is resized.
local TENTHS = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Effects\\msuf_tenths"
local function PaintTenths(bar, enabled, vertical, slant)
  if not bar then return end
  local grid = bar._msufTenths
  if not enabled then
    if grid and grid._axis then
      grid:Hide()
      grid._axis = nil
    end
    return
  end
  local axis = vertical and "VERTICAL" or slant or "HORIZONTAL"
  if not grid then
    grid = PixelLayoutRegion(bar:CreateTexture(nil, "OVERLAY", nil, 1))
    grid:SetAllPoints(bar)
    bar._msufTenths = grid
  elseif grid._axis == axis then return grid end
  grid._axis = axis
  if vertical then
    grid:SetTexture(TENTHS .. ".png")
    grid:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
  elseif slant == "BOTH_UP" or slant == "BOTH_DOWN" then
    grid:SetTexture(TENTHS .. "_both.png")
    local flip = slant == "BOTH_DOWN"
    grid:SetTexCoord(0, 1, flip and 1 or 0, flip and 0 or 1)
  else
    grid:SetTexture(TENTHS .. (slant and "_slant.png" or ".png"))
    local mirror = slant == "LEFT_UP" or slant == "RIGHT_DOWN"
    grid:SetTexCoord(mirror and 1 or 0, mirror and 0 or 1, 0, 1)
  end
  grid:Show()
  return grid
end

-- Group bars are compiled per scope and do not enter the unit texture-layer driver.
function TextureLayer.PaintGroupTenths(frame, bar, enabled, vertical)
  local kit = MSUF.RoundedSurfaceKit
  local shaped = enabled and kit.RoundedFrameEnabled(frame) and (bar ~= frame.targetPowerBar or kit.RoundedPowerBarsEnabled(frame))
  local direction = shaped and kit.SlantedDirection(frame)
  local slant = direction and kit.SurfaceMaskPath(frame) == kit.SLANTED_MASK_PATHS[direction] and direction
  PaintTenths(bar, enabled, vertical, slant)
end

-- The name and its contrast surface remain in the information lane even
-- while the decorative layer is fading. Never move or duplicate live text.
local function PaintNameBanner(frame, conf)
  local banner = frame._msufNameBanner
  if not (conf.showName ~= false and conf.texLayerNameBanner and conf.texLayerEnabled and conf.texLayerAnchorTarget == "HEALTH_FIT") then
    if banner then banner:Hide() end
    return
  end
  if InCombatLockdown and InCombatLockdown() then
    Artwork.DeferFit(frame, "layout")
    return
  end
  local parent = frame._msufHealthVisualRoot or frame
  if not banner then
    banner = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    banner:EnableMouse(false)
    banner:SetAllPoints(frame)
    local strip = PixelLayoutRegion(banner:CreateTexture(nil, "BACKGROUND"))
    strip:SetTexture(ART .. "name_banner.png")
    local stripe = PixelLayoutRegion(banner:CreateTexture(nil, "ARTWORK"))
    stripe:SetTexture(ART .. "name_accent.png")
    stripe:SetWidth(16)
    banner.strip, banner.stripe = strip, stripe
    frame._msufNameBanner = banner
  end
  if banner:GetParent() ~= parent then banner:SetParent(parent) end
  local right = conf.portraitMode == "RIGHT"
  if banner.right ~= right then
    local stripe = banner.stripe
    stripe:ClearAllPoints()
    stripe:SetPoint(right and "TOPLEFT" or "TOPRIGHT", frame, right and "TOPRIGHT" or "TOPLEFT", right and -3 or 3, 1)
    stripe:SetPoint(right and "BOTTOMLEFT" or "BOTTOMRIGHT", frame, right and "BOTTOMRIGHT" or "BOTTOMLEFT", right and -5 or 5, -1)
    banner.right = right
  end
  local clip = frame._msufNameClipFrame
  local label = clip and clip:IsShown() and clip or frame.nameText
  local strip = banner.strip
  -- Use the profile's resolved custom colour, never live class or reaction colours.
  local spec = frame.MSUFSpec
  local text = spec and spec.text
  local r, g, b
  if text then
    local color = text.nameCustomColor
    if color then r, g, b = color.r, color.g, color.b end
  else
    r, g, b = select(4, UF.Config.ResolveNameColorFlags(MSUF_DB and MSUF_DB.general, conf))
  end
  local dark = not r or .213 * r + .715 * g + .072 * b > .47
  if dark ~= banner.dark then
    if dark then strip:SetVertexColor(.054, .081, .127, .87)
    else strip:SetVertexColor(1, 1, 1, 1) end
    banner.dark = dark
  end
  local level = (frame.hpBar or parent):GetFrameLevel() + 1
  if banner:GetFrameLevel() ~= level then banner:SetFrameLevel(level) end
  strip:ClearAllPoints()
  if label then
    strip:SetPoint("TOPLEFT", label, "TOPLEFT", -12, 4)
    strip:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 12, -4)
  else
    strip:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 8, 39)
    strip:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 3, 39)
    strip:SetHeight(30)
  end
  banner:Show()
end

-- Reuse the surface owner's anchors and mask lifecycle. Detached power
-- shapes have their own silhouette even on otherwise square unit frames.
local function PaintBarTenths(frame, conf, fromShape)
  if not conf then return end
  local hp, power = frame.hpBar, frame.targetPowerBar
  local hpOn, powerOn = conf.healthTenths == true, conf.powerTenths == true
  local kit = MSUF.RoundedSurfaceKit
  if not fromShape and kit and (conf.healthTenths == "split" or conf.healthTenths == "wide" or conf.healthTenths == "angled" or frame._msufHealthGap) then
    local path = kit.HealthGapPath(frame, conf)
    if path ~= frame._msufHealthGap or (path and kit.HealthGapAnchor(frame) ~= frame._msufHealthGapAnchor) then
      if InCombat() then kit.DeferApply() return end
      kit.ApplyUnitShape(frame)
      return
    end
  end
  if not (hpOn or powerOn or (hp and hp._msufTenths) or (power and power._msufTenths)) then return end
  local shaped = kit and kit.RoundedFrameEnabled(frame)
  local shape = power and power._msufGlossMaskPath
  local shapedPower = shaped and not shape and kit.RoundedPowerBarsEnabled(frame)
  local shared = shapedPower and kit.PowerIsEmbedded(frame) and frame
  local direction = shaped and kit.SlantedDirection(frame)
  local slant = direction and kit.SurfaceMaskPath(frame) == kit.SLANTED_MASK_PATHS[direction] and direction
  local healthGrid = PaintTenths(hp, hpOn, hp and hp._msufOrientation == "VERTICAL", slant)
  local powerGrid = PaintTenths(power, powerOn, power and power._msufPowerOrientation == "VERTICAL", shapedPower and slant)
  if healthGrid and shaped then
    kit.MaskTexture(frame, healthGrid, shared or hp)
  elseif kit and hp and hp._msufTenths then
    kit.ClearMaskForTexture(frame, "_msufRUF_MaskedTextures", hp._msufTenths)
  end
  if powerGrid and kit and (shape or shapedPower) then
    kit.MaskTexture(frame, powerGrid, shared or power, shape)
  elseif kit and power and power._msufTenths then
    kit.ClearMaskForTexture(frame, "_msufRUF_MaskedTextures", power._msufTenths)
  end
end

function TextureLayer.RefreshTenths(frame, fromShape)
  local conf = ConfForUnitKey(frame.MSUFUnitKey or frame.configKey or frame.unit)
  PaintBarTenths(frame, conf, fromShape)
  local bound = frame[BOUND]
  if not bound then return end
  local grid = frame.hpBar and frame.hpBar._msufTenths
  local power = frame._msufArtAnchor == (frame._msufBarLayoutAnchor or frame) and (frame.targetPowerBar or frame.powerBar)
  local marks = power and power._msufTenths
  if (grid and not bound[grid]) or (marks and not bound[marks]) then Artwork.FitTrack(frame, conf) end
end

-- Don't subdivide pips, runes, timers or Devourer's fragment notches.
-- A resource change can reuse the same first bar in a different mode.
function TextureLayer.PaintResourceTenths(cp, direction)
  local bar = cp.bars and cp.bars[1]
  if not bar then return end
  local player = MSUF_DB and MSUF_DB.player
  local key = cp.modeDescriptor and cp.modeDescriptor.updateKey
  local enabled = not cp._msufNoTenths and player and player.resourceTenths == true
    and (key == "Continuous" or key == "SignedContinuous" or key == "Stagger")
  if not enabled and not bar._msufTenths then return end
  if enabled and not MSUF.RoundedSurfaceKit.CanCreateRoundedRegion(bar._msufTenths) then return end
  return PaintTenths(bar, enabled, false, direction)
end

-- Preview operates exclusively on the editor scene. No profile writes, events or live-unit changes.
function TextureLayer.PreviewCombat(frame, active)
  local conf = frame._msufTexturePreviewConf
  if not conf or (InCombatLockdown and InCombatLockdown()) then return end
  local event = active and "PREVIEW_IN" or "PREVIEW_OUT"
  frame._msufPreviewCombat = active or nil
  SyncCombatArt(frame, conf, event, false)
  local holders = frame._msufTexLayers
  for i = 1, #SLOT_KEYS do
    local holder = holders and holders[i]
    if holder and holder._msufFade then CombatFade(holder._msufFade, true, event) end
  end
end

function TextureLayer.PaintSample(frame, unit, hp, hpMax, class, previewConf, layout)
  local conf = previewConf or ConfForUnitKey(unit)
  local dataOnly = layout == false and frame._msufTexturePreviewConf == conf and frame._msufSceneClass == class
  frame._msufSceneHP, frame._msufSceneHPMax, frame._msufSceneClass = hp, hpMax, class
  if frame._msufPreviewCombat and frame._msufTexturePreviewUnit ~= unit then frame._msufPreviewCombat = nil end
  frame._msufTexturePreviewUnit = unit
  frame._msufTexturePreviewConf = conf
  if dataOnly then
    for slot = 1, #SLOT_KEYS do
      local k = SLOT_KEYS[slot]
      if conf[k.Enabled] == true and (conf[k.ColorMode] == "HEALTH" or conf[k.HealthCondition] == "BELOW"
        or conf[k.HealthLowAlphaEnabled] == true) then
        ApplyHealthStateSlot(frame, conf, nil, slot, hp, hpMax)
      end
    end
    return
  end
  PaintBarTenths(frame, conf)
  if conf.texLayerNameBanner or frame._msufNameBanner then PaintNameBanner(frame, conf) end
  for slot = 1, #SLOT_PREFIXES do ApplySlot(frame, conf, nil, slot) end
  if frame[BOUND] or conf.texLayerAnchorTarget == "HEALTH_FIT" or conf.texLayer2AnchorTarget == "HEALTH_FIT"
    or conf.texLayer3AnchorTarget == "HEALTH_FIT" then Artwork.FitTrack(frame, conf) end
end

local function ApplyToUnitFrame(frame, event)
  if not frame or frame._msufIsGroupFrame == true then return end
  local unitKey = frame.MSUFUnitKey
  if not unitKey then return end
  local conf = ConfForUnitKey(unitKey)
  if not conf then return end
  PaintBarTenths(frame, conf)
  if conf.texLayerNameBanner or frame._msufNameBanner then PaintNameBanner(frame, conf) end
  for slot = 1, #SLOT_PREFIXES do
    -- Only enabled but hidden slots can first need a different parent during lockdown.
    local layers = frame._msufTexLayers
    if (conf[SLOT_KEYS[slot].Enabled] or (layers and layers[slot]))
      and ApplySlot(frame, conf, unitKey, slot, event, true) == true and frame._msufHealthVisualRoot then
      local parent = frame._msufHealthIndependentVisualRoot or frame._msufPreparedIndependentRoot
      if conf[SLOT_KEYS[slot].FollowFrameAlpha] == false then
        parent = parent or UF.EnsureHealthVisualRoot(frame, true, true)
      elseif parent then
        parent = frame._msufHealthVisualRoot
      end
      if parent and frame._msufTexLayers then SyncHolderParent(frame, frame._msufTexLayers[slot], parent) end
    end
  end
  if frame[BOUND] or conf.texLayerAnchorTarget == "HEALTH_FIT" or conf.texLayer2AnchorTarget == "HEALTH_FIT"
    or conf.texLayer3AnchorTarget == "HEALTH_FIT" then Artwork.FitTrack(frame, conf) end
end
TextureLayer.ApplyToUnitFrame = ApplyToUnitFrame

local function ApplyMask(frame, conf, unitKey, mask, apply, event)
  if mask == 1 then
    apply(frame, conf, unitKey, 1, event)
  elseif mask == 2 then
    apply(frame, conf, unitKey, 2, event)
  elseif mask == 3 then
    apply(frame, conf, unitKey, 1, event)
    apply(frame, conf, unitKey, 2, event)
  elseif mask == 4 then
    apply(frame, conf, unitKey, 3, event)
  elseif mask == 5 then
    apply(frame, conf, unitKey, 1, event)
    apply(frame, conf, unitKey, 3, event)
  elseif mask == 6 then
    apply(frame, conf, unitKey, 2, event)
    apply(frame, conf, unitKey, 3, event)
  elseif mask == 7 then
    apply(frame, conf, unitKey, 1, event)
    apply(frame, conf, unitKey, 2, event)
    apply(frame, conf, unitKey, 3, event)
  end
end

-- Dynamic-unit class changes do not alter layout, texture, masks, visibility,
-- alpha, or gradients. Keep those events on a color-only path after the cold
-- apply has created the holder; a hidden/uncreated layer will be fully applied
-- by its own visibility event later.
local function ApplyClassColorSlot(frame, conf, unitKey, slot)
  local keys = SLOT_KEYS[slot]
  if conf[keys.Enabled] ~= true then return end
  local colorMode = conf[keys.ColorMode]
  if colorMode == "HEALTH" and conf[keys.HealthAboveMode] == "CLASS" then
    -- A retarget can change the fallback class. Rebuild this single slot on the
    -- rare identity event; health ticks continue through the compiled callback.
    ApplySlot(frame, conf, unitKey, slot)
    return
  end
  if colorMode ~= "CLASS" then return end
  local holders = frame._msufTexLayers
  local holder = holders and holders[slot]
  local tex = holder and holder.tex
  if not tex or holder.preparedParent or holder:IsShown() ~= true then return end
  local r, g, b = ResolveClassRGB(unitKey)
  if not r then
    r = Clamp01(conf[keys.ColorR], 1)
    g = Clamp01(conf[keys.ColorG], 1)
    b = Clamp01(conf[keys.ColorB], 1)
  end
  if holder._msufTexLayerBaseR == r
    and holder._msufTexLayerBaseG == g
    and holder._msufTexLayerBaseB == b then return end
  ApplyBaseColor(holder, tex, r, g, b)
end

ApplyHealthStateSlot = function(frame, conf, unit, slot, hp, maxHP, r, g, b)
  local keys = SLOT_KEYS[slot]
  if conf[keys.Enabled] ~= true then return end
  local holders = frame._msufTexLayers
  local holder = holders and holders[slot]
  local tex = holder and holder.tex
  if not tex or holder.preparedParent or holder:IsShown() ~= true then return end
  if conf[keys.ColorMode] == "HEALTH" then
    local cr, cg, cb = ResolveHealthRGB(holder, frame, conf, keys, unit, hp, maxHP, r, g, b)
    if issecretvalue(cr) == true or cr ~= nil then ApplyHealthBaseColor(holder, tex, cr, cg, cb) end
  end
  ApplyHealthVisibility(holder, conf, keys, unit, hp, maxHP)
end

ApplyHealthStateFrame = function(frame, unit, hp, maxHP, r, g, b)
  local mask = frame and frame._msufTexLayerHealthMask
  if not mask then return end
  local unitKey = frame.MSUFUnitKey
  local conf = unitKey and ConfForUnitKey(unitKey)
  if not conf then return end
  unit = unit or unitKey
  if frame._msufTexLayerHealthColorMask and issecretvalue(r) ~= true and r == nil
    and HealthGradientColorFromValues then
    r, g, b = HealthGradientColorFromValues(frame.MSUFSpec and frame.MSUFSpec.health, hp, maxHP)
  end
  if frame._msufTexLayerHealthDirectGradientMask and issecretvalue(r) ~= true and r == nil and GradientColor then
    r, g, b = GradientColor(unit, nil, frame)
  end
  if mask == 1 then
    ApplyHealthStateSlot(frame, conf, unit, 1, hp, maxHP, r, g, b)
  elseif mask == 2 then
    ApplyHealthStateSlot(frame, conf, unit, 2, hp, maxHP, r, g, b)
  elseif mask == 3 then
    ApplyHealthStateSlot(frame, conf, unit, 1, hp, maxHP, r, g, b)
    ApplyHealthStateSlot(frame, conf, unit, 2, hp, maxHP, r, g, b)
  elseif mask == 4 then
    ApplyHealthStateSlot(frame, conf, unit, 3, hp, maxHP, r, g, b)
  elseif mask == 5 then
    ApplyHealthStateSlot(frame, conf, unit, 1, hp, maxHP, r, g, b)
    ApplyHealthStateSlot(frame, conf, unit, 3, hp, maxHP, r, g, b)
  elseif mask == 6 then
    ApplyHealthStateSlot(frame, conf, unit, 2, hp, maxHP, r, g, b)
    ApplyHealthStateSlot(frame, conf, unit, 3, hp, maxHP, r, g, b)
  elseif mask == 7 then
    ApplyHealthStateSlot(frame, conf, unit, 1, hp, maxHP, r, g, b)
    ApplyHealthStateSlot(frame, conf, unit, 2, hp, maxHP, r, g, b)
    ApplyHealthStateSlot(frame, conf, unit, 3, hp, maxHP, r, g, b)
  end
end

local function FrameMatchesUnitScope(frame, unit)
  if unit == nil then return true end
  local unitKey = frame and frame.MSUFUnitKey
  if not unitKey then return false end
  if unitKey == unit then return true end
  if unit == "boss" and unitKey:match("^boss%d+$") then return true end
  if unit == "arena" and unitKey:match("^arena%d+$") then return true end
  local UF = MSUF and MSUF.UF
  local units = UF and UF.UnitsForConfigKey(unit) or nil
  for i = 1, #(units or {}) do
    if units[i] == unitKey then return true end
  end
  return false
end

local function RecomputeDriverNeeds(frames)
  wantRegenEvents, wantTargetEvents, wantFocusEvents = false, false, false
  wantUnitTargetTarget, wantUnitTargetFocus, wantUnitTargetPet, wantBossEvents = false, false, false, false
  wantArenaEvents = false
  for i = 1, #DYNAMIC_MASK_FIELDS do
    local field = DYNAMIC_MASK_FIELDS[i]
    local list = dynamicFrameLists[field]
    for index = 1, dynamicFrameCounts[field] do list[index] = nil end
    dynamicFrameCounts[field] = 0
  end
  for _, frame in pairs(frames) do
    if frame and frame._msufIsGroupFrame ~= true then
      local unitKey = frame.MSUFUnitKey
      local conf = unitKey and ConfForUnitKey(unitKey)
      if conf then
        CompileDynamicMasks(frame, unitKey, conf)
        for i = 1, #DYNAMIC_MASK_FIELDS do
          local field = DYNAMIC_MASK_FIELDS[i]
          if frame[field] then
            local count = dynamicFrameCounts[field] + 1
            dynamicFrameCounts[field] = count
            dynamicFrameLists[field][count] = frame
          end
        end
      else
        for i = 1, #DYNAMIC_MASK_FIELDS do frame[DYNAMIC_MASK_FIELDS[i]] = nil end
        frame._msufFadeHealth = nil
        frame._msufTexLayerHealthMask = nil
        frame._msufTexLayerHealthColorMask = nil
        frame._msufTexLayerHealthDirectGradientMask = nil
        frame._msufTexLayerHealthUpdate = nil
        frame._msufSurfaceHealthUpdate = nil
        frame._msufSurfaceHealthColor = nil
      end
    end
  end
  SyncDriverEvents()
end

RefreshDynamicMask = function(maskField, colorOnly, event)
  local frames = dynamicFrameLists[maskField]
  local count = dynamicFrameCounts[maskField] or 0
  if not frames or count == 0 then return false end
  for i = 1, count do
    local frame = frames[i]
    local mask = frame[maskField]
    if mask then
      local unitKey = frame.MSUFUnitKey
      local conf = unitKey and ConfForUnitKey(unitKey)
      if conf then
        if event and frame._msufFadeHealth then SelectHealthDemand(frame, frame._msufFadeHealth, event) end
        if colorOnly then
          ApplyMask(frame, conf, unitKey, mask, ApplyClassColorSlot)
        else
          ApplyMask(frame, conf, unitKey, mask, ApplySlot, event)
        end
      end
    end
  end
  return true
end

RefreshDynamicTextureLayers = function(maskField, colorMaskField, event)
  local refreshed = RefreshDynamicMask(maskField, false, event)
  if colorMaskField and RefreshDynamicMask(colorMaskField, true) then refreshed = true end
  return refreshed
end

RefreshUnitTextureLayers = function(unit)
  if unit ~= nil then
    unit = tostring(unit)
    if unit == "" or unit == "*" then unit = nil end
    if unit == "tot" or unit == "targetoftarget" then unit = "targettarget" end
  end
  local UF = MSUF and MSUF.UF
  local frames = UF and UF.frames
  if type(frames) ~= "table" then return false end
  for _, frame in pairs(frames) do
    if frame and FrameMatchesUnitScope(frame, unit) then
      ApplyToUnitFrame(frame)
    end
  end
  -- Recompute from every applied frame even after a scoped refresh. This both
  -- registers a newly-enabled conditional layer immediately and unregisters
  -- the last such layer without waiting for a later full visual refresh.
  RecomputeDriverNeeds(frames)
  return true
end
TextureLayer.Refresh = RefreshUnitTextureLayers

local function RefreshClassColors(unit)
  for _, frame in pairs(UF.frames) do
    if frame._msufIsGroupFrame ~= true and FrameMatchesUnitScope(frame, unit) then
      local unitKey = frame.MSUFUnitKey
      local conf = unitKey and ConfForUnitKey(unitKey)
      if conf then
        for slot = 1, #SLOT_KEYS do ApplyClassColorSlot(frame, conf, unitKey, slot) end
      end
    end
  end
end

-- Surface commits and visual callbacks retain the internal painter's original
-- path. Only the owned public settings entry point publishes a config change.
function TextureLayer.RefreshPublic(unit)
  local result = RefreshUnitTextureLayers(unit)
  MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_RefreshUnitTextureLayers")
  return result
end
ExportPublic("MSUF_RefreshUnitTextureLayers", TextureLayer.RefreshPublic)

-- Preserve the factory and explicit visual-refresh triggers. Element-only
-- transactions and OnShow do not restamp these decorative surfaces.
local function ApplyDecorator(frame)
  if not frame or frame._msufIsGroupFrame == true then return end
  return ApplyToUnitFrame(frame)
end

UF.RegisterDecorator("TextureLayer", {
  Apply = ApplyDecorator,
  OnEvent = DriverOnEvent,
  OnVisualChanged = function(frame, event, unit)
    if event == "commit" then return RefreshUnitTextureLayers(unit) end
    if event == "layout" or event == "barAnchor" then return ApplyDecorator(frame) end
    if (event == "healthFx" or event == "barGloss" or event == "tempMaxHealth" or event == "prediction") and frame and frame[BOUND] then
      return Artwork.FitTrack(frame, ConfForUnitKey(frame.MSUFUnitKey))
    end
    if event == "MSUF_COLOR_CHANGE" then RefreshClassColors(unit) end
    return false
  end,
})
UF.RegisterVisualRefreshCallback("TextureLayer", RefreshUnitTextureLayers)
-- Combat closes Edit Mode without an apply, and DriverOnEvent may have handled that edge with the flag still up.
MSUF.Require("MSUF_RegisterAnyEditModeListener", TEXTURE_LAYER_FILE)(function()
  RefreshDynamicMask("_msufTexLayerEditModeMask")
end)
