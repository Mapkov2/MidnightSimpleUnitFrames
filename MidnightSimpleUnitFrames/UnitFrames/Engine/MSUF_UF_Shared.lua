local _, MSUF = ...

local ExportPublic = MSUF.ExportPublic
local Optional = MSUF.Optional

--- UnitFrames/Engine/MSUF_UF_Shared.lua
---
--- Cold helpers shared by the unit spec compiler (MSUF_UF_Config.lua), the
--- group spec compiler (Group/MSUF_UF_Group_Config.lua) and the element
--- runtimes (Status, Text). Loads before every consumer so each of them can
--- take file-level aliases at load time. Nothing here runs per unit event:
--- callers bake the results into compiled specs or apply-time region state.

local UF = MSUF.UF
if not UF then return end
local Shared = UF.Shared or {}
UF.Shared = Shared

local type = type
local tostring = tostring
local tonumber = tonumber
local floor = math.floor

-- The embedded UF metadata owner loads before this shared compiler module.
local Number = UF.NumberWithFallback
local Clamp01 = UF.Clamp01

local WHITE = "Interface\\Buttons\\WHITE8x8"
Shared.WHITE = WHITE

-- Kernel, Libs, Scheduler and Defaults load before this file; the media
-- registry loads later and is resolved where it is used.
local NormalizeFrameStrata = MSUF.Require("MSUF_NormalizeFrameStrata", "UnitFrames/Engine/MSUF_UF_Shared.lua")
local NormalizePortraitClassStyleValue = MSUF.Require("MSUF_NormalizePortraitClassStyleValue", "UnitFrames/Engine/MSUF_UF_Shared.lua")
local FontApplicationMatches = MSUF.Require("MSUF_FontApplicationMatches", "UnitFrames/Engine/MSUF_UF_Shared.lua")
local SetFontChecked = MSUF.Require("MSUF_SetFontChecked", "UnitFrames/Engine/MSUF_UF_Shared.lua")
local ScheduleOnce = MSUF.Require("MSUF_ScheduleOnce", "UnitFrames/Engine/MSUF_UF_Shared.lua")

--- Overlay anchor modes of the absorb, heal-absorb and heal prediction bars
--- (general.absorbAnchorMode, healAbsorbAnchorMode, healPredAnchorMode; the
--- values are saved, so they never change). The menu's labels: anchor to the
--- left or right side, follow the HP bar (with overflow), reverse from max.
Shared.ABSORB_ANCHOR = { LEFT = 1, RIGHT = 2, FOLLOW_HP = 3, FOLLOW_HP_OVERFLOW = 4, REVERSE_FROM_MAX = 5 }

--- Fallback class colour used when neither the profile palette nor
--- RAID_CLASS_COLORS resolves a class token. Cold compile sites call this.
--- Per-event colour paths (BarsCommon, Text_Common, GetClassBarColorFast)
--- keep the same triple inline as literals - three LOADKs beat a call there -
--- and point at this function in a comment so the two never drift apart.
function Shared.FallbackClassColor()
  return 0.12, 0.62, 0.95
end

--- Frame strata for bar outlines and dispel layers. AUTO follows the frame.
function Shared.NormalizeFrameOutlineStrata(value)
  return NormalizeFrameStrata(value, "AUTO")
end

--- Resolves a statusbar texture key through the media registry. An unknown or
--- empty key keeps the caller's fallback (or the plain white texture).
function Shared.ResolveStatusbarTextureKey(key, fallback)
  if type(key) == "string" and key ~= "" then
    local resolve = Optional("MSUF_ResolveStatusbarTextureKey")
    local texture = type(resolve) == "function" and resolve(key) or nil
    if type(texture) == "string" and texture ~= "" then
      return texture
    end
  end
  return fallback or WHITE
end

-- Keep the shared art when a profile refers to media that is unavailable on this client.
function Shared.ResolveUnitHealthTexture(conf, fallback)
  local key = conf and conf.healthBarTexture
  return key and MSUF.Media.ResolveTextureCandidate(key) or fallback
end

-- An unset or unknown override follows both axes of the health bar.
function Shared.ResolvePowerFill(power, direction, vertical, reverse)
  power.fillOverride = direction == "lr" or direction == "rl" or direction == "bt" or direction == "tb"
  if power.fillOverride then
    power.vertical = direction == "bt" or direction == "tb"
    power.reverse = direction == "rl" or direction == "tb"
  else
    power.vertical, power.reverse = vertical == true, reverse == true
  end
end

function Shared.ResolveTextSlotHidePercentSymbol(conf, general, key)
  if conf and conf[key] ~= nil then
    return conf[key] == true
  end
  return general and general.hidePercentSymbol == true
end

--- Per-slot font size: the slot key on conf, then on general, then the
--- caller's fallback. Unit frames pass their general table; group frames
--- pass nil because their slot sizes never inherit from general. Zero and
--- negative sizes fall back as well.
function Shared.ResolveTextSlotFontSize(conf, general, key, fallback)
  local value = Number((conf and conf[key]) or (general and general[key]), fallback)
  if value <= 0 then return fallback end
  return value
end

local function FontMode(general, conf, key)
  if conf and conf[key] ~= nil and UF.FontKeyOwned(conf, key) then return conf[key], conf end
  return general and general[key], general
end

-- Some imported profiles still own the old power key. Its mode and RGB live together.
local function PowerTextMode(general, conf)
  if conf and conf.powerTextColorByType ~= nil and UF.FontKeyOwned(conf, "powerTextColorByType") then
    return conf.powerTextColorByType, conf
  end
  return FontMode(general, conf, "colorPowerTextByType")
end

function Shared.ResolvePowerTextColorByType(general, conf)
  return PowerTextMode(general, conf) == true
end

local function TextTint(owner, r, g, b, alpha)
  return { r = Clamp01(owner[r], 1), g = Clamp01(owner[g], 1), b = Clamp01(owner[b], 1), a = alpha }
end

function Shared.ResolveNPCNameTint(general, conf)
  local mode, owner = FontMode(general, conf, "nameNpcClassColor")
  if mode == "CUSTOM" then return TextTint(owner, "npcNameColorR", "npcNameColorG", "npcNameColorB") end
end

-- Compile static colors only when a scope requests one. Value events continue to use the
-- existing static path, with no profile reads or extra unit queries.
function Shared.ResolveValueTextColors(text, general, conf, alpha)
  local hp, healthOwner = FontMode(general, conf, "colorHealthTextByHealth")
  local power, powerOwner = PowerTextMode(general, conf)
  text.healthColorByHealth = hp == true or hp == "HEALTH"
  text.healthColorByClass = hp == "CLASS"
  text.powerColorByType = power == true
  text.healthTextColor = hp == "CUSTOM" and TextTint(healthOwner, "healthTextColorR", "healthTextColorG", "healthTextColorB", alpha) or nil
  text.powerTextColor = power == "CUSTOM" and TextTint(powerOwner, "powerTextColorR", "powerTextColorG", "powerTextColorB", alpha) or nil
end

--- Appends an event to a list, allocating the list on first use. Unit specs
--- pass a pre-reset list and ignore the return; group specs build their
--- sparse lists lazily and keep the returned table.
function Shared.AddEvent(list, event)
  if not list then
    list = {}
  end
  list[#list + 1] = event
  return list
end

--- Level difficulty colors. One flat RGB table per palette for unit and group
--- level text: tier 1 impossible ("??" and 5+ above), 2 very difficult,
--- 3 standard (also every non-attackable unit), 4 easy, 5 trivial. The keys are
--- global on purpose - the bands mean the same thing on every frame - and an
--- unset triple keeps the built-in default, so nothing has to be seeded.
Shared.LEVEL_DIFFICULTY_TIERS = {
  { "levelColorImpossible", 1.00, 0.10, 0.10 },
  { "levelColorVeryDifficult", 1.00, 0.50, 0.25 },
  { "levelColorStandard", 1.00, 1.00, 1.00 },
  { "levelColorEasy", 0.25, 0.75, 0.25 },
  { "levelColorTrivial", 0.50, 0.50, 0.50 },
}

local levelDifficultyColors = {}

function Shared.ResolveLevelDifficultyColors(general)
  local tiers = Shared.LEVEL_DIFFICULTY_TIERS
  local previous, colors = levelDifficultyColors
  for i = 1, #tiers do
    local tier = tiers[i]
    local prefix = tier[1]
    local r = general and tonumber(general[prefix .. "R"])
    local g = general and tonumber(general[prefix .. "G"])
    local b = general and tonumber(general[prefix .. "B"])
    if r and g and b then
      r, g, b = Clamp01(r, tier[2]), Clamp01(g, tier[3]), Clamp01(b, tier[4])
    else
      r, g, b = tier[2], tier[3], tier[4]
    end
    local base = (i - 1) * 3
    if not colors and (previous[base + 1] ~= r or previous[base + 2] ~= g or previous[base + 3] ~= b) then
      -- Live specs and private pictures can still be using the previous palette.
      colors = {}
      for j = 1, base do colors[j] = previous[j] end
    end
    if colors then colors[base + 1], colors[base + 2], colors[base + 3] = r, g, b end
  end
  if colors then levelDifficultyColors = colors end
  return levelDifficultyColors
end

--- Frame alpha lane. `alpha` is the table to fill: unit specs reuse the table
--- from the previous compile, group specs pass a fresh one. externalOoc marks
--- the group lane - group frames compose the out-of-combat fade in
--- GroupRangeFade (CoreAlpha) rather than in the shared Alpha element, so the
--- element must leave their frame lane untouched. Unit specs never set the
--- flag and the key stays absent for them.
function Shared.CompileAlpha(alpha, conf, externalOoc)
  if conf and conf.opacityEnabled == false then conf = nil end
  local hpAlpha = Clamp01(conf and conf.hpBarAlpha, 1)
  local oocAlpha = Clamp01(conf and conf.oocFadeAlpha, 0.5)
  alpha.active = hpAlpha < 1
  alpha.hpAlpha = hpAlpha
  alpha.fadeIn = conf ~= nil and conf.fadeInOnShow == true
  alpha.excludeTextPortrait = conf and conf.alphaExcludeTextPortrait == true
  alpha.excludePredictionBars = conf and conf.alphaExcludePredictionBars == true
  -- Out-of-combat fade: whole-frame multiplier applied only while out of
  -- combat; min-composed with the range fade so the strongest single fade
  -- wins. oocFade with an alpha of 1 is inert.
  alpha.oocFade = conf ~= nil and conf.oocFadeEnabled == true and oocAlpha < 1
  alpha.oocAlpha = oocAlpha
  if externalOoc == true then
    alpha.externalOoc = true
  end
  return alpha
end

-- ---------------------------------------------------------------- portraits

function Shared.NormalizePortraitMode(conf)
  local mode = conf and conf.portraitMode
  if mode == "LEFT" or mode == "RIGHT" then
    return mode
  end
  if conf and conf.showPortrait == true then
    return "LEFT"
  end
  return "OFF"
end

--- 2D portrait art, class art or the 3D model. Unknown values fall back to 2D.
function Shared.NormalizePortraitRender(mode)
  if mode == "CLASS" or mode == "3D" then
    return mode
  end
  return "2D"
end

--- Portrait background tint: the configured colour, the unit's class colour
--- (players only) or its reaction colour. Unknown values fall back to CUSTOM.
function Shared.NormalizePortraitBgColorMode(mode)
  if mode == "CLASS" or mode == "REACTION" then
    return mode
  end
  return "CUSTOM"
end

--- Background opacity: a unit's own 0..100 % value, else the shared 0..1 alpha.
function Shared.PortraitBgAlpha(percent, sharedAlpha)
  local value = tonumber(percent)
  if value then
    if value < 0 then value = 0 elseif value > 100 then value = 100 end
    return value / 100
  end
  value = tonumber(sharedAlpha) or 0.85
  if value < 0 then return 0 elseif value > 1 then return 1 end
  return value
end

function Shared.NormalizePortraitClassStyle(value)
  return NormalizePortraitClassStyleValue(value)
end

--- BLIZZARD is the stock player-frame dressing: the client's own circular
--- portrait mask plus the untinted gold ring cut from Blizzard's frame atlas.
--- Unit frames only; the group compiler keeps its own shape set without it.
function Shared.NormalizePortraitShape(shape)
  if shape == "CIRCLE" or shape == "ROUNDED" or shape == "DIAMOND" or shape == "SHIELD" or shape == "BLIZZARD" then
    return shape
  end
  return "SQUARE"
end

function Shared.NormalizePortraitBorder(style)
  if style == "SOLID" or style == "CLASS_COLOR" or style == "REACTION" or style == "CUSTOM" then
    return style
  end
  return "NONE"
end

--- Border renderer: FLAT is the geometric edge/ring pair, RELIEF swaps in the
--- beveled ring art. The art is greyscale, so the border colour still tints it.
function Shared.NormalizePortraitBorderArt(value)
  return value == "RELIEF" and "RELIEF" or "FLAT"
end

local PORTRAIT_BORDER_DIRECTIONS = { UP = true, RIGHT = true, DOWN = true, LEFT = true }
function Shared.NormalizePortraitBorderDirection(value)
  return PORTRAIT_BORDER_DIRECTIONS[value] == true and value or "UP"
end

--- Zoom is stored as a percentage (100..300); a legacy 1..2 multiplier is
--- scaled up before clamping.
function Shared.NormalizePortraitZoom(value)
  value = Number(value, 100)
  if value > 1 and value <= 2 then
    value = value * 100
  end
  if value < 100 then
    return 100
  elseif value > 300 then
    return 300
  end
  return value
end

local PORTRAIT_PLACEMENTS = { ATTACHED = true, DETACHED = true, OVERLAY = true }
local PORTRAIT_ANCHOR_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}
local PORTRAIT_OVERLAY_ALIGNMENTS = { LEFT = true, CENTER = true, RIGHT = true, FULL = true }

function Shared.NormalizePortraitPlacement(value)
  return PORTRAIT_PLACEMENTS[value] == true and value or "ATTACHED"
end

function Shared.NormalizePortraitAnchorPoint(value, fallback)
  return PORTRAIT_ANCHOR_POINTS[value] == true and value or fallback
end

function Shared.NormalizePortraitOverlayAlign(value)
  return PORTRAIT_OVERLAY_ALIGNMENTS[value] == true and value or "LEFT"
end

--- Portrait layer rides the shared 0..30 unit-frame scale, measured from the
--- frame itself. The health bar sits at frame+1, so layer 0 parks an overlay
--- portrait behind the bars while the default 7 reproduces the pre-6.0 stacking.
function Shared.NormalizePortraitLevelOffset(value, fallback)
  value = floor(Number(value, fallback or 7) + 0.5)
  if value < 0 then
    return 0
  elseif value > 30 then
    return 30
  end
  return value
end

function Shared.NormalizePortraitPan(value)
  value = Number(value, 0)
  if value < -100 then
    return -100
  elseif value > 100 then
    return 100
  end
  return value
end

--- 2D portrait art is square. Baking zoom, the holder aspect ratio and the pan
--- offset into the tex coords here keeps the whole thing free at event time --
--- the element only ever replays four numbers it never has to recompute.
--- A square holder at zoom 100 with no pan reproduces the classic 0.08..0.92.
--- The BLIZZARD shape starts from the full texture instead: the stock player
--- frame renders its circular portrait without any crop, so zoom 100 must be
--- pixel-identical to Blizzard before the zoom/pan sliders take over.
--- Zoom (100..300) and pan (-100..100) are normalized here. The unit compiler
--- used to normalize both at its call site and the group compiler inside its
--- own copy, so both paths still produce exactly the coords they always did;
--- normalizing an already-normalized value is a no-op. Group portraits never
--- carry the BLIZZARD shape, so the shape-aware base span is 0.84 for them.
function Shared.CompilePortraitTexCoords(p, zoom, width, height, panX, panY)
  zoom = Shared.NormalizePortraitZoom(zoom)
  local baseSpan = p.shape == "BLIZZARD" and 1 or 0.84
  local span = baseSpan * (100 / zoom)
  local spanX, spanY = span, span
  width = Number(width, 0)
  height = Number(height, 0)
  if width > 0 and height > 0 and width ~= height then
    if width > height then
      spanY = span * (height / width)
    else
      spanX = span * (width / height)
    end
  end
  local slackX = (1 - spanX) * 0.5
  local slackY = (1 - spanY) * 0.5
  local normalizedPanX = Shared.NormalizePortraitPan(panX) / 100
  local normalizedPanY = Shared.NormalizePortraitPan(panY) / 100
  local centerX = 0.5 + normalizedPanX * slackX
  local centerY = 0.5 - normalizedPanY * slackY
  -- The unmasked Blizzard bust uses the full image at 100%, leaving no UV
  -- margin to pan. Move only the image for the missing part of the familiar
  -- 8% travel; the holder, mask, background, click area and rim stay fixed.
  -- Keep UVs in 0..1 so moving the image cannot smear edge pixels.
  p.panOffsetX = p.shape == "BLIZZARD" and -normalizedPanX * math.max(0, 0.08 - slackX) / spanX or 0
  p.panOffsetY = p.shape == "BLIZZARD" and -normalizedPanY * math.max(0, 0.08 - slackY) / spanY or 0
  p.zoom = zoom
  p.texL = centerX - spanX * 0.5
  p.texR = centerX + spanX * 0.5
  p.texT = centerY - spanY * 0.5
  p.texB = centerY + spanY * 0.5
  if p.flip then
    p.texL, p.texR = p.texR, p.texL
    -- The image offset is screen space: mirror it with the UVs, so a mirrored
    -- portrait is the exact mirror image and the zoom centre keeps its spot.
    if p.panOffsetX ~= 0 then p.panOffsetX = -p.panOffsetX end
  end
end

--- The largest centred square inside each portrait mask, measured from the
--- shipped mask art (circle_mask, rounded_mask, diamond_mask and the Blizzard
--- contour). A PlayerModel cannot be masked, so a shaped 3D portrait keeps its
--- model inside this square while background, ring and border keep the shape.
local PORTRAIT_MODEL_INSETS = { SQUARE = 1, CIRCLE = 0.70, ROUNDED = 0.90, DIAMOND = 0.49, SHIELD = 0.76, BLIZZARD = 0.66 }
--- Facing in radians for the Flip option: a model cannot be mirrored, so Flip
--- turns it a quarter towards the viewer's right instead.
local PORTRAIT_MODEL_FLIP_FACING = 0.5
local PORTRAIT_DEGREES_TO_RADIANS = math.pi / 180

--- 3D head rotation in whole degrees, -180..180; unknown values are 0.
function Shared.NormalizePortraitModelRotation(degrees)
  degrees = tonumber(degrees)
  if not degrees or degrees ~= degrees then return 0 end
  if degrees < -180 then return -180 elseif degrees > 180 then return 180 end
  return math.floor(degrees + 0.5)
end

--- 3D portraits read the same zoom, pan, flip and shape settings as 2D art.
--- Everything the model needs is baked here, so a portrait event only replays
--- these numbers. Zoom 100..300 % maps to a camera distance of 1..0.5 with the
--- portrait camera; pan stays a -1..1 fraction that layout turns into pixels.
--- Rotation turns the head by -180..180 degrees (positive towards the viewer's
--- right) on top of Flip's quarter turn.
--- Run after the portrait details compile, which owns `flip`.
function Shared.CompilePortraitModel(p, zoom, panX, panY, rotation)
  if p.render ~= "3D" then
    p.modelCamScale, p.modelPanX, p.modelPanY, p.modelFacing, p.modelInset = nil, nil, nil, nil, nil
    return
  end
  zoom = Shared.NormalizePortraitZoom(zoom)
  p.modelCamScale = 1 - ((zoom - 100) / 400)
  -- CompilePortraitTexCoords mirrors the pan through texL/texR for a flipped
  -- image; the model turns instead, so it reads the configured pan as is.
  p.modelPanX = Shared.NormalizePortraitPan(panX) / 100
  p.modelPanY = Shared.NormalizePortraitPan(panY) / 100
  p.modelFacing = (p.flip == true and PORTRAIT_MODEL_FLIP_FACING or 0)
    + Shared.NormalizePortraitModelRotation(rotation) * PORTRAIT_DEGREES_TO_RADIANS
  p.modelInset = PORTRAIT_MODEL_INSETS[p.shape] or 1
end

-- Called only while applying layout, shared by live and menu portraits.
function Shared.LayoutPortraitImage(texture, holder, p, width, height)
  if not (texture and holder) then return end
  local x = (p and p.panOffsetX or 0) * width
  local y = (p and p.panOffsetY or 0) * height
  if texture._msufImageX == x and texture._msufImageY == y then return end
  texture:ClearAllPoints()
  if x == 0 and y == 0 then
    texture:SetAllPoints(holder)
  else
    texture:SetPoint("TOPLEFT", holder, "TOPLEFT", x, y)
    texture:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", x, y)
  end
  texture._msufImageX, texture._msufImageY = x, y
end

-- ---------------------------------------------------------------- fonts

--- Font sizes reaching SetFont are clamped to the 6..128 range the client
--- accepts. A missing or non-positive size takes the caller's default: 12 for
--- bar text, 14 for status indicator text.
function Shared.ClampFontSize(size, default)
  default = default or 12
  size = tonumber(size) or default
  if size <= 0 then size = default end
  if size < 6 then size = 6 elseif size > 128 then size = 128 end
  return size
end

--- Confirms a font request really landed; the Kernel matcher decides.
local function FontApplied(fs, requested, requestedSize)
  return FontApplicationMatches(fs, requested, requestedSize) == true
end
Shared.FontApplied = FontApplied

--- Checked SetFont: clamps the size, routes through the Kernel-owned
--- MSUF_SetFontChecked and verifies the result with FontApplied. Returns false
--- when the request was refused or did not stick, so callers can fall back
--- and mark the apply as pending for the font coordinator's next epoch.
function Shared.ApplyFontChecked(fs, requested, size, flags, default)
  if not (fs and type(fs.SetFont) == "function" and requested) then return false end
  size = Shared.ClampFontSize(size, default)
  return SetFontChecked(fs, requested, size, flags) and FontApplied(fs, requested, size)
end

-- UI anchor coordinates: shared by live group headers, edit mode and previews.
local function PointFraction(point)
  local fx, fy
  if point == "LEFT" or point == "TOPLEFT" or point == "BOTTOMLEFT" then
    fx = 0
  elseif point == "RIGHT" or point == "TOPRIGHT" or point == "BOTTOMRIGHT" then
    fx = 1
  else
    fx = 0.5
  end
  if point == "BOTTOM" or point == "BOTTOMLEFT" or point == "BOTTOMRIGHT" then
    fy = 0
  elseif point == "TOP" or point == "TOPLEFT" or point == "TOPRIGHT" then
    fy = 1
  else
    fy = 0.5
  end
  return fx, fy
end
Shared.PointFraction = PointFraction
ExportPublic("MSUF_UF_PointFraction", PointFraction)

local function ClampBoxAxis(minEdge, maxEdge, screenMax)
  local size = (maxEdge or 0) - (minEdge or 0)
  if size <= 0 or not (screenMax and screenMax > 0) then
    return 0
  end
  if size <= screenMax then
    if minEdge < 0 then return -minEdge end
    if maxEdge > screenMax then return screenMax - maxEdge end
    return 0
  end
  if minEdge > 0 then return -minEdge end
  if maxEdge < screenMax then return screenMax - maxEdge end
  return 0
end

local function ClampAnchorOffsetOnScreen(point, relativePoint, parent, offsetX, offsetY, totalW, totalH)
  if not (parent and parent.GetLeft and UIParent and UIParent.GetWidth) then
    return offsetX, offsetY
  end
  local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
  if not (screenW and screenH and screenW > 0 and screenH > 0) then
    return offsetX, offsetY
  end
  local pLeft, pRight = parent:GetLeft(), parent:GetRight()
  local pBottom, pTop = parent:GetBottom(), parent:GetTop()
  if not (pLeft and pRight and pBottom and pTop) then
    return offsetX, offsetY
  end
  local fx, fy = PointFraction(point)
  local rfx, rfy = PointFraction(relativePoint)
  -- The parent reports its edges in its own scale; box and offsets are in UIParent units.
  local toUI = parent == UIParent and 1 or MSUF.Geometry.ScaleRatio(parent, "edit")
  local px = (pLeft + (pRight - pLeft) * rfx) * toUI + (offsetX or 0)
  local py = (pBottom + (pTop - pBottom) * rfy) * toUI + (offsetY or 0)
  local boxW, boxH = totalW or 0, totalH or 0
  local left = px - boxW * fx
  local bottom = py - boxH * fy
  local dx = ClampBoxAxis(left, left + boxW, screenW)
  local dy = ClampBoxAxis(bottom, bottom + boxH, screenH)
  -- The third result tells anchor owners whether the box had to move at all.
  if dx == 0 and dy == 0 then return offsetX, offsetY, false end
  return (offsetX or 0) + dx, (offsetY or 0) + dy, true
end
Shared.ClampAnchorOffsetOnScreen = ClampAnchorOffsetOnScreen
ExportPublic("MSUF_UF_ClampAnchorOffsetOnScreen", ClampAnchorOffsetOnScreen)

local function NormalizeShapeAlign(value)
    value = tostring(value or "CENTER"):upper()
    if value == "LEFT" or value == "RIGHT" then return value end
    return "CENTER"
end
Shared.NormalizeShapeAlign = NormalizeShapeAlign
ExportPublic("MSUF_UF_NormalizeShapeAlign", NormalizeShapeAlign)

local function ShapeOutlineAlpha(value)
    value = tonumber(value) or 0
    if value <= 0 then return 0 end
    if value >= 8 then return 1 end
    return 0.49 + (value * 0.065)
end
Shared.ShapeOutlineAlpha = ShapeOutlineAlpha
ExportPublic("MSUF_UF_ShapeOutlineAlpha", ShapeOutlineAlpha)

local function OutlineModeEnabled(value, fallback)
  if value == nil then value = fallback end
  if value == true or value == false then return value end
  value = tonumber(value)
  if value == nil then return fallback == true end
  return value == 1
end
Shared.OutlineModeEnabled = OutlineModeEnabled
ExportPublic("MSUF_UF_OutlineModeEnabled", OutlineModeEnabled)

local function NormalizeClassPowerShape(value)
    value = tostring(value or "BAR"):upper()
    if value == "CIRCLE" or value == "DIAMOND" or value == "HEX" then return value end
    return "BAR"
end
Shared.NormalizeClassPowerShape = NormalizeClassPowerShape
ExportPublic("MSUF_UF_NormalizeClassPowerShape", NormalizeClassPowerShape)

--- Width of a class resource bar in the "auto_pips" width mode: `count` pips
--- of `slot` pixels (at least 1) with `gap` pixels (0..8) between them. With a
--- `snap(region, value)` function, slot and gap are snapped to `region`'s pixel
--- grid first, as the live bar's layout does; a preview passes no snap.
function Shared.ClassPowerAutoFitWidth(count, slot, gap, snap, region)
  count = tonumber(count) or 1
  local autoGap = tonumber(gap) or 0
  if autoGap < 0 then autoGap = 0 elseif autoGap > 8 then autoGap = 8 end
  if autoGap > 0 and type(snap) == "function" then autoGap = snap(region, autoGap) or autoGap end
  local size = tonumber(slot) or 1
  if size < 1 then size = 1 end
  if type(snap) == "function" then size = snap(region, size) or size end
  if size < 1 then size = 1 end
  return (size * count) + ((count - 1) * autoGap)
end

--- How a class resource container sits on the player frame for a width mode:
--- the pixels it is narrower than the frame, then the pixels its left edge is
--- inset. "player" spans the frame exactly; every other mode (custom width,
--- pip auto-fit, cooldown viewer fallbacks) is 4 px narrower and 2 px inset.
--- ClassPower's Layout.ResolveWidth/Position apply the same rule; the compiled
--- spec (UF_Config ClassPowerFallbackWidth) and the previews call this one.
function Shared.ClassPowerFrameInsets(widthMode)
  if widthMode == nil or widthMode == "player" then return 0, 0 end
  return 4, 2
end

-- Class Resources and setup profiles store Player's source in bars. Other
-- units own their source alongside their width, including when it is unset.
function Shared.DetachedPowerWidthMode(key, conf, bars)
  local owner = key == "player" and bars or conf
  return owner and owner.detachedPowerBarWidthMode or "manual"
end

local function MaskHas(mask, flag)
  mask = tonumber(mask) or 0
  flag = tonumber(flag) or 0
  if flag <= 0 then return false end
  return mask % (flag * 2) >= flag
end
Shared.MaskHas = MaskHas
ExportPublic("MSUF_UF_MaskHas", MaskHas)

Shared.ClampBoxAxis = ClampBoxAxis
ExportPublic("MSUF_UF_ClampBoxAxis", ClampBoxAxis)

local function ApplyDirtyCommit()
    local UF = MSUF and MSUF.UF
    local commit = UF and UF.ApplyDirty
    if type(commit) == "function" then commit(UF) end
end

local function ScheduleApplyCommit()
    local UF = MSUF and MSUF.UF
    local commit = UF and UF.ApplyDirty
    if type(commit) ~= "function" then return end
    ScheduleOnce("UF_APPLY_COMMIT", ApplyDirtyCommit)
end
Shared.ScheduleApplyCommit = ScheduleApplyCommit
ExportPublic("MSUF_UF_ScheduleApplyCommit", ScheduleApplyCommit)

local function NormalizePlayerHPShape(value)
    value = tostring(value or "BAR"):upper()
    if value == "FOLLOW_POWER" or value == "BAR" or value == "ROUND" or value == "CRYSTAL" or value == "ORB" then return value end
    return "BAR"
end
Shared.NormalizePlayerHPShape = NormalizePlayerHPShape
ExportPublic("MSUF_UF_NormalizePlayerHPShape", NormalizePlayerHPShape)

local function NormalizeDetachedPowerShape(value)
    value = tostring(value or "BAR"):upper()
    if value == "BAR" or value == "ROUND" or value == "CRYSTAL" or value == "ORB" then return value end
    return "BAR"
end
Shared.NormalizeDetachedPowerShape = NormalizeDetachedPowerShape
ExportPublic("MSUF_UF_NormalizeDetachedPowerShape", NormalizeDetachedPowerShape)

-- Route adapters for owners outside the unit element layer. Their native
-- implementations keep their own events and traits; the dispatcher sees only
-- the same descriptor contract as every unit element.
UF.elementRoutes = UF.elementRoutes or {}
for name in ("Auras GroupCornerIndicators GroupStatusRuntime GroupVisuals GroupRangeFade"):gmatch("%S+") do
  UF.elementRoutes[name] = { events = true }
end
