-- Health change styles: how the health fill answers a loss, a heal and any change.
--
-- Nothing here reads, compares or calculates a health value in Lua. Values only
-- pass from one StatusBar to another, masks follow native fill geometry and all
-- motion is native animation. Loss parts draw on copies of the old value
-- (MSUF_UF_Elements_BarsCommon.lua) clipped at the live fill edge, so a heal
-- leaves them empty. Heal parts are clipped past the old edge, so a loss leaves
-- them empty. Lua never tells a hit from a heal; the geometry does.
--
-- Loss styles (health.lossStyle): instant and smooth need no parts. chunked: the
-- lost part holds, then fades. smoothtrail: the same behind a gliding fill.
-- slide: the lost part holds, then slides after the fill. ember: a gliding fill
-- with a glowing lost part that slides and burns out. drop: the lost part breaks
-- off, hops and falls out of the bar. flash: the lost part flashes bright and
-- fades fast. sparks: chunked with sparks flying out of the lost part.
-- Heal styles (health.gainStyle): glow (gold) and flash (green, short) light the
-- healed part; sweep runs a light band through it; ghost shows the new health
-- pale past the fill edge while the fill glides into it.
-- Edge styles (health.edgeStyle): flare lights the fill edge on a change; splash
-- sends a liquid wave along the edge that settles.
--
-- Every WHITE mask clamps to black (NewMask): past its rect nothing shows. A
-- mask set with SetTexture(WHITE) alone clamps to white and hides nothing
-- outside its rect.
--
-- Cost: Apply (cold) creates the parts a style needs once per frame and binds
-- them. A value write starts a few native animation groups: no OnUpdate, no
-- timer and no allocation. Every part texture is listed in
-- frame._msufHealthFxRegions, so health opacity and range fade cover each one,
-- and shape masks (MSUF_UF_RoundedFrames.lua) every one that stays on the bar;
-- parts that leave the bar (the falling piece, sparks) are marked _msufFxFree.
local ADDON, MSUF = ...
local FILE = "UnitFrames/Engine/Elements/MSUF_UF_Elements_LossFx.lua"
local PreparePixelLayoutLeaf = MSUF.Util.PreparePixelLayoutLeaf
local Common = MSUF.UFBarTextCommon

local CreateFrame = CreateFrame
local CreateColor = CreateColor
local issecretvalue = issecretvalue
local taggedSecrets = MSUF.Client.TaggedSecrets
local SMOOTH = Common.SMOOTH_INTERP
local WHITE = Common.WHITE
local StopSingleSnapshot = Common.StopSingleLossTrailAnimation
local StopTrail = Common.StopLossTrailAnimation
local AcquireSnapshot = Common.AcquireLossTrailSnapshot
local SetTrailValue = Common.SetLossTrailValue
local AnchorMaskPastFill = Common.AnchorMaskPastFill

local FLARE_TEXTURE = "Interface\\CastingBar\\UI-CastingBar-Spark"
-- Built by tools/build-health-fx-textures.py.
local MEDIA = "Interface\\AddOns\\" .. (ADDON or "MidnightSimpleUnitFrames") .. "\\Media\\Effects\\"
local SPARK_TEXTURE = MEDIA .. "msuf_fx_spark.tga"
local WAVE_BODY_TEXTURE = MEDIA .. "msuf_fx_wave_body.tga"
local WAVE_RIM_TEXTURE = MEDIA .. "msuf_fx_wave_rim.tga"
local MASK_WRAP = "CLAMPTOBLACKADDITIVE"

-- trail: the lost part's timeline; glide: the live fill glides.
local LOSS = {
  instant = {},
  smooth = { glide = true },
  chunked = { trail = "chunk" },
  smoothtrail = { trail = "chunk", glide = true },
  slide = { trail = "slide" },
  ember = { trail = "slide", glide = true, glow = true },
  liquid = { trail = "slide", glide = true, liquid = true },
  drop = { trail = "drop" },
  flash = { trail = "flash" },
  sparks = { trail = "chunk", sparks = true },
}
-- color: the style colour (FX_COLORS) a heal part wears; a is its strength.
local GAIN = {
  none = {},
  glow = { light = true, color = "glow", a = 0.75, hold = 0.12, fade = 0.5 },
  flash = { light = true, color = "flash", a = 0.85, hold = 0.05, fade = 0.3 },
  sweep = { band = true, color = "sweep", a = 0.9, hold = 0.45, fade = 0.12 },
  ghost = { ghost = true },
}
local EDGE = { none = {}, flare = { flare = true }, splash = { splash = true } }

-- Style colours, shared by unit and group frames (Colors > Bar & Prediction
-- Colors; the Options menu keeps the same list): name, the general key prefix
-- holding R, G and B, and the default. Unset keys read the default.
local FX_COLORS = {
  { "ember", "healthFxEmberColor", 1, 0.55, 0.08 },
  { "spark", "healthFxSparkColor", 1, 0.78, 0.38 },
  { "glow", "healthFxGlowColor", 1, 0.86, 0.45 },
  { "flash", "healthFxFlashColor", 0.55, 1, 0.55 },
  { "sweep", "healthFxSweepColor", 1, 1, 0.85 },
  { "ghost", "healthFxGhostColor", 0.8, 1, 0.8 },
  { "flare", "healthFxFlareColor", 1, 0.95, 0.8 },
  { "splash", "healthFxSplashColor", 1, 0.96, 0.9 },
}
-- Field names, built once: colors[name .. "R"] and general[prefix .. "R"].
for i = 1, #FX_COLORS do
  local row = FX_COLORS[i]
  row.out = { row[1] .. "R", row[1] .. "G", row[1] .. "B" }
  row.keys = { row[2] .. "R", row[2] .. "G", row[2] .. "B" }
end
for _, style in pairs(GAIN) do
  if style.color then style.r, style.g, style.b = style.color .. "R", style.color .. "G", style.color .. "B" end
end

local function Channel(value, default)
  if type(value) ~= "number" then return default end
  if value < 0 then return 0 end
  if value > 1 then return 1 end
  return value
end

-- Compile (cold): the style colours from the general settings into out.
local function ResolveFxColors(general, out)
  out = out or {}
  for i = 1, #FX_COLORS do
    local row = FX_COLORS[i]
    local names, keys = row.out, row.keys
    for c = 1, 3 do out[names[c]] = Channel(general and general[keys[c]], row[c + 2]) end
  end
  return out
end
local DEFAULT_FX_COLORS = ResolveFxColors(nil, {})

-- Timelines (seconds). Ember: fade in, hold, slide, burn out.
local EMBER_IN, EMBER_HOLD, EMBER_SLIDE, EMBER_FADE = 0.06, 0.44, 0.35, 0.45
local FLASH_HOLD, FLASH_FADE = 0.05, 0.3
-- Drop: the lost part flashes in place while the piece hops, falls and fades.
-- The copy's timeline covers the whole fall, so a pool never reuses a copy
-- whose piece is still in the air.
local DROP_FLASH_HOLD, DROP_FLASH_FADE, DROP_REST = 0.04, 0.14, 0.44
local DROP_HOP, DROP_FALL, DROP_FADE_AT, DROP_FADE = 0.08, 0.5, 0.3, 0.2
local DROP_LIFT, DROP_DRIFT = 3, 9
local GLOW_DEPTH = 14
local BAND_WIDTH = 28
local GHOST_A = 0.4
-- Sparks: start (along into the lost part, across), drift along, travel across
-- (negative falls) in pixels, and seconds. Up to SPARK_REACH past the bar.
local SPARK_SIZE, SPARK_REACH = 7, 44
local SPARKS = {
  { 1, 2, 1, 17, 0.42 }, { 3, -2, 2, -13, 0.36 }, { 5, 1, -1, 23, 0.5 },
  { 8, -1, 2, 19, 0.46 }, { 11, 2, 0, -15, 0.4 }, { 15, 0, 1, 27, 0.55 },
  { 19, -2, -1, 15, 0.38 }, { 24, 1, 2, -19, 0.44 }, { 30, -1, 0, 21, 0.5 },
  { 37, 2, 1, 25, 0.52 },
}
-- Splash: the wave reaches WAVE_HALF past the edge, grows in WAVE_GROW, travels
-- one bar thickness along the edge in WAVE_TIME while it settles.
local WAVE_HALF, WAVE_GROW, WAVE_TIME = 5, 0.06, 0.7
local WAVE_HOLD, WAVE_FADE = 0.45, 0.25
local RIM_A = 0.9
-- Liquid: the drained part's surface keeps rolling through hold and slide.
local LIQUID_TIME = 1.1
-- Texture corners (UL, LL, UR, LR) that turn the wave's outer half past the
-- edge of each growing side.
local WAVE_COORDS = {
  RIGHT = { 0, 0, 0, 1, 1, 0, 1, 1 },
  LEFT = { 1, 0, 1, 1, 0, 0, 0, 1 },
  TOP = { 1, 0, 0, 0, 1, 1, 0, 1 },
  BOTTOM = { 0, 0, 1, 0, 0, 1, 1, 1 },
}

-- Two points on a fill texture for each growing side: the edge strip the ember
-- glow covers, and where edge parts sit.
local GLOW_ANCHORS = {
  RIGHT = { "TOPRIGHT", "BOTTOMRIGHT" },
  LEFT = { "TOPLEFT", "BOTTOMLEFT" },
  TOP = { "TOPLEFT", "TOPRIGHT" },
  BOTTOM = { "BOTTOMLEFT", "BOTTOMRIGHT" },
}
local EDGE_POINT = { RIGHT = "RIGHT", LEFT = "LEFT", TOP = "TOP", BOTTOM = "BOTTOM" }
-- The bar end a heal band starts from, and the sign of its run.
local BAND_START = { RIGHT = "LEFT", LEFT = "RIGHT", TOP = "BOTTOM", BOTTOM = "TOP" }
local SIDE_SIGN = { RIGHT = 1, LEFT = -1, TOP = 1, BOTTOM = -1 }

-- Compile (cold): style names with the legacy switches as fallback, and the
-- flags the health element and the previews read.
local function LossStyleOf(conf)
  local style = conf.healthLossStyle
  if LOSS[style] then return style end
  if conf.emberFill == true then return "ember" end
  if conf.chunkedFill == true then return "chunked" end
  if conf.smoothFill == true then return "smooth" end
  return "instant"
end

local function GainStyleOf(conf)
  local style = conf.healthGainStyle
  if GAIN[style] then return style end
  return conf.healFlash == true and "glow" or "none"
end

-- general (optional): the general settings the style colours come from; a
-- caller without them keeps the colours health already carries.
local function ResolveHealthChange(conf, health, general)
  conf = conf or {}
  local loss, gain = LossStyleOf(conf), GainStyleOf(conf)
  local edge = EDGE[conf.healthEdgeStyle] and conf.healthEdgeStyle or "none"
  health.lossStyle, health.gainStyle, health.edgeStyle = loss, gain, edge
  health.chunked = LOSS[loss].trail ~= nil
  health.smooth = loss == "smooth"
  health.stepped = health.chunked or gain ~= "none" or edge ~= "none"
  if general then
    -- Plain fills have no effect regions. Their palette becomes relevant when a style is selected.
    if not health.stepped then
      health.fxColors = DEFAULT_FX_COLORS
    else
      local colors = health.fxColors
      health.fxColors = ResolveFxColors(general, colors ~= DEFAULT_FX_COLORS and colors or nil)
    end
  end
  return health
end

-- SetBarSmoothing (cold): whether the effect writer is needed, and whether the
-- live fill glides. Plain instant, smooth and chunked keep their own writers.
local function Active(fx)
  local loss = LOSS[fx.loss] or LOSS.instant
  local gain = GAIN[fx.gain] or GAIN.none
  fx.glide = loss.glide == true or gain.ghost == true
  fx.active = (loss.trail ~= nil and fx.loss ~= "chunked") or gain ~= GAIN.none
    or (EDGE[fx.edge] or EDGE.none) ~= EDGE.none
  return fx.active
end

local function AlphaStep(group, from, to, duration, order)
  local step = group:CreateAnimation("Alpha")
  step:SetFromAlpha(from)
  step:SetToAlpha(to)
  step:SetDuration(duration)
  step:SetOrder(order)
  return step
end

local function MoveStep(group, duration, order, smoothing)
  local step = group:CreateAnimation("Translation")
  step:SetDuration(duration)
  step:SetOrder(order)
  if smoothing then step:SetSmoothing(smoothing) end
  return step
end

local function ScaleStep(group, fromX, fromY, toX, toY, duration, order, delay, smoothing)
  local step = group:CreateAnimation("Scale")
  if step.SetScaleFrom then
    step:SetScaleFrom(fromX, fromY)
    step:SetScaleTo(toX, toY)
  else
    step:SetScale(toX / fromX, toY / fromY)
  end
  step:SetDuration(duration)
  step:SetOrder(order)
  if delay then step:SetStartDelay(delay) end
  if smoothing then step:SetSmoothing(smoothing) end
  return step
end

-- Every part texture follows the fill's opacity and range fade; all but free
-- ones (they leave the bar) also its shape mask.
local CanUseColor = MSUF.Client.CanUseColor
-- A hit paints a part in the bar's current colour. That also writes the region's one opacity: it keeps the one it had,
-- and where the client refuses a secret there, its owners write it again.
local function PaintBarColor(bar, target, setColor, region)
  local r, g, b = bar:GetStatusBarColor()
  if CanUseColor and not CanUseColor(r, g, b) then r, g, b = 1, 1, 1 end
  local alpha = region:GetAlpha()
  if not CanUseColor or CanUseColor(alpha) then return setColor(target, r, g, b, alpha) end
  setColor(target, r, g, b, 1)
  Common.UF.RepeatHealthFxAlpha(bar._msufLossFx.frame)
end

local function Register(frame, region, free)
  local list = frame._msufHealthFxRegions
  if not list then
    list = {}
    frame._msufHealthFxRegions = list
  end
  list[#list + 1] = region
  region._msufFxFree = free or nil
  local fill = frame.hpBar and frame.hpBar:GetStatusBarTexture()
  if fill then
    local alpha = fill:GetAlpha()
    if not CanUseColor or CanUseColor(alpha) then region:SetAlpha(alpha) end
  end
  frame._msufHealthFxCreated = true
  return region
end

local function SetStrengthVertexColor(region, r, g, b, strength)
  region._msufFxStrength = strength
  region:SetVertexColor(r, g, b, 1)
  region:SetAlpha(strength)
end

local function SetStrengthStatusBarColor(bar, r, g, b, strength)
  local fill = bar:GetStatusBarTexture()
  if fill then fill._msufFxStrength = strength end
  bar:SetStatusBarColor(r, g, b, 1)
  if fill then fill:SetAlpha(strength) end
end

local function NewTexture(owner, frame, layer, sublevel, texture, blend, free)
  local region = PreparePixelLayoutLeaf(owner:CreateTexture(nil, layer, nil, sublevel))
  region:SetTexture(texture)
  if blend then region:SetBlendMode(blend) end
  region:Hide()
  return Register(frame, region, free)
end

local function NewMask(owner)
  local mask = owner:CreateMaskTexture()
  mask:SetTexture(WHITE, MASK_WRAP, MASK_WRAP)
  return mask
end

local function AddGroup(snapshot, group)
  local groups = snapshot._msufFxGroups
  if not groups then
    groups = {}
    snapshot._msufFxGroups = groups
  end
  groups[#groups + 1] = group
  return group
end

-- A copy's timeline ended: its other groups (a sinking fill, rising sparks)
-- stop with it, so none waits on a hidden copy for the next hit.
local function StopCopyGroups(snapshot)
  local groups = snapshot._msufFxGroups
  for i = 1, groups and #groups or 0 do groups[i]:Stop() end
end

local function FinishCopy(group)
  local snapshot = group._msufLossSnapshot
  StopCopyGroups(snapshot)
  snapshot._msufEmberPhase = nil
  snapshot._msufLossAnimating = nil
  snapshot:Hide()
  snapshot:SetAlpha(1)
end

-- Slide hold done: the copy slides to the bar's current value, then burns out.
-- That value is the one the bar was last handed (_msufShownValue): on 12.2
-- owner:GetValue() answers an untagged secret that SetValue refuses.
local function OnSlideHoldFinished(group)
  local snapshot = group._msufLossSnapshot
  local owner = snapshot._msufLossOwner
  if owner then snapshot:SetValue(owner._msufShownValue, SMOOTH) end
  snapshot._msufEmberPhase = 2
  snapshot._msufEmberFade:Play()
end

local function MatchFillAxis(copy, bar)
  local orientation = (bar._msufOrientation == "VERTICAL") and "VERTICAL" or "HORIZONTAL"
  if copy._msufOrientation ~= orientation then
    copy:SetOrientation(orientation)
    copy._msufOrientation = orientation
    copy._msufReverseFill = nil
  end
  local reverse = bar._msufReverseFill == true
  if copy._msufReverseFill ~= reverse then
    copy:SetReverseFill(reverse)
    copy._msufReverseFill = reverse
  end
end

local function SetLevel(region, level)
  if region._msufFrameLevel ~= level then
    region:SetFrameLevel(level)
    region._msufFrameLevel = level
  end
end

local function CopyGroup(snapshot, onFinished)
  local group = snapshot:CreateAnimationGroup()
  group._msufLossSnapshot = snapshot
  if onFinished then group:SetScript("OnFinished", onFinished) end
  return group
end

local function PrepareSlide(snapshot)
  if snapshot._msufEmberHold then return end
  local hold = CopyGroup(snapshot, OnSlideHoldFinished)
  AlphaStep(hold, 0, 1, EMBER_IN, 1)
  AlphaStep(hold, 1, 1, EMBER_HOLD, 2)
  local fade = CopyGroup(snapshot, FinishCopy)
  AlphaStep(fade, 1, 1, EMBER_SLIDE, 1)
  AlphaStep(fade, 1, 0, EMBER_FADE, 2)
  snapshot._msufEmberHold, snapshot._msufEmberFade = hold, fade
end

local function PrepareFlash(snapshot)
  if snapshot._msufFxFlash then return end
  local flash = AddGroup(snapshot, CopyGroup(snapshot, FinishCopy))
  AlphaStep(flash, 1, 1, FLASH_HOLD, 1)
  AlphaStep(flash, 1, 0, FLASH_FADE, 2)
  snapshot._msufFxFlash = flash
end

-- Drop, in place: the copy flashes the lost part and stays busy (invisible)
-- until its piece has fallen.
local function PrepareDrop(snapshot)
  if snapshot._msufFxDrop then return end
  local drop = AddGroup(snapshot, CopyGroup(snapshot, FinishCopy))
  AlphaStep(drop, 1, 1, DROP_FLASH_HOLD, 1)
  AlphaStep(drop, 1, 0, DROP_FLASH_FADE, 2)
  AlphaStep(drop, 0, 0, DROP_REST, 3)
  snapshot._msufFxDrop = drop
end

local function HideChunk(group)
  group._msufFxChunk:Hide()
end

-- Drop, falling: a piece of its own above the bar. One bar holds the old value,
-- a second, invisible one the new value, and a mask on the first starts past
-- the second's edge. Bars and mask move together, so the piece keeps its shape
-- while it falls, and after a heal (new past old) it holds nothing anywhere.
local function PrepareChunk(snapshot, frame)
  local chunk = snapshot._msufFxChunk
  if chunk then return chunk end
  chunk = PreparePixelLayoutLeaf(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
  local piece = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, chunk))
  piece:SetAllPoints(chunk)
  piece:SetStatusBarTexture(WHITE)
  local cutBar = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, chunk))
  cutBar:SetAllPoints(chunk)
  cutBar:SetStatusBarTexture(WHITE)
  cutBar:SetStatusBarColor(0, 0, 0, 0)
  if piece.EnableMouse then
    piece:EnableMouse(false)
    cutBar:EnableMouse(false)
  end
  local cut = NewMask(piece)
  -- A light top and a dark bottom line make the piece read as a solid bar.
  local lit = NewTexture(piece, frame, "OVERLAY", 1, WHITE, nil, true)
  local shade = NewTexture(piece, frame, "OVERLAY", 1, WHITE, nil, true)
  SetStrengthVertexColor(lit, 1, 1, 1, 0.45)
  SetStrengthVertexColor(shade, 0, 0, 0, 0.55)
  lit:AddMaskTexture(cut)
  shade:AddMaskTexture(cut)
  local fall = AddGroup(snapshot, chunk:CreateAnimationGroup())
  fall._msufFxChunk = chunk
  fall:SetScript("OnFinished", HideChunk)
  fall:SetScript("OnStop", HideChunk)
  chunk._msufFxHopMove = MoveStep(fall, DROP_HOP, 1, "OUT")
  chunk._msufFxFallMove = MoveStep(fall, DROP_FALL, 2, "IN")
  AlphaStep(fall, 1, 0, DROP_FADE, 2):SetStartDelay(DROP_FADE_AT)
  chunk._msufFxFall, chunk._msufFxPiece, chunk._msufFxCutBar, chunk._msufFxCut = fall, piece, cutBar, cut
  chunk._msufFxLit, chunk._msufFxShade = lit, shade
  chunk:Hide()
  snapshot._msufFxChunk = chunk
  return chunk
end

-- Sparks fly out of the lost part. Two masks gate them: the copy's fill (old
-- value) and the part past the live edge, both stretched SPARK_REACH across the
-- bar, so sparks leave the bar up or down but only over the lost part; after a
-- heal the masks do not meet and no spark shows. Their own frame lifts them
-- above the bars around the health bar.
local function PrepareSparks(snapshot, frame)
  local host = snapshot._msufFxSparkHost
  if host then return host end
  host = PreparePixelLayoutLeaf(CreateFrame("Frame", nil, snapshot))
  host:SetAllPoints(snapshot)
  local inner, past = NewMask(host), NewMask(host)
  local sparks = {}
  for i = 1, #SPARKS do
    local at = SPARKS[i]
    local spark = NewTexture(host, frame, "OVERLAY", 1, SPARK_TEXTURE, "ADD", true)
    spark:SetSize(SPARK_SIZE, SPARK_SIZE)
    spark:AddMaskTexture(inner)
    spark:AddMaskTexture(past)
    local fly = AddGroup(snapshot, spark:CreateAnimationGroup())
    spark._msufFxRise = fly
    spark._msufFxMove = MoveStep(fly, at[5], 1, at[4] < 0 and "IN" or "OUT")
    ScaleStep(fly, 1, 1, 0.45, 0.45, at[5], 1)
    AlphaStep(fly, 1, 0, at[5] * 0.55, 1):SetStartDelay(at[5] * 0.45)
    sparks[i] = spark
  end
  host._msufFxInner, host._msufFxPast = inner, past
  host:Hide()
  snapshot._msufFxSparkHost, snapshot._msufFxSparks = host, sparks
  return host
end

local function PrepareGlow(snapshot, frame)
  local glow = snapshot._msufEmberGlow
  if glow then return glow end
  glow = NewTexture(snapshot, frame, "OVERLAY", 0, WHITE, "ADD")
  snapshot._msufEmberGlow = glow
  return glow
end

local function GrowingSide(bar)
  local reverse = bar._msufReverseFill == true
  if (bar._msufPowerOrientation or bar._msufOrientation) == "VERTICAL" then
    return reverse and "BOTTOM" or "TOP", true
  end
  return reverse and "LEFT" or "RIGHT", false
end

function Common.AnchorImpactLight(bar, light)
  local side, vertical = GrowingSide(bar)
  local fill = bar:GetStatusBarTexture()
  if light.impactSide == side and light.impactFill == fill then return end
  local points = GLOW_ANCHORS[side]
  light:ClearAllPoints()
  light:SetPoint(points[1], fill, points[1], 0, 0)
  light:SetPoint(points[2], fill, points[2], 0, 0)
  if vertical then light:SetHeight(4) else light:SetWidth(4) end
  light.impactSide, light.impactFill = side, fill
end

local function AnchorGlow(glow, fill, side, vertical)
  local points = GLOW_ANCHORS[side]
  glow:ClearAllPoints()
  glow:SetPoint(points[1], fill, points[1], 0, 0)
  glow:SetPoint(points[2], fill, points[2], 0, 0)
  if vertical then glow:SetHeight(GLOW_DEPTH) else glow:SetWidth(GLOW_DEPTH) end
end

-- Bright at the edge, clear inside. Gradients run min to max along the axis,
-- so the edge sits at max for RIGHT and TOP and at min otherwise.
local function TintGlow(snapshot, side, vertical, r, g, b)
  if snapshot._msufEmberTintSide == side and snapshot._msufEmberR == r
    and snapshot._msufEmberG == g and snapshot._msufEmberB == b then return end
  local br, bg, bb = r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35
  local bright, clear = CreateColor(br, bg, bb, 0.9), CreateColor(br, bg, bb, 0)
  local edgeAtMax = side == "RIGHT" or side == "TOP"
  snapshot._msufEmberGlow:SetGradient(vertical and "VERTICAL" or "HORIZONTAL",
    edgeAtMax and clear or bright, edgeAtMax and bright or clear)
  snapshot._msufEmberTintSide = side
  snapshot._msufEmberR, snapshot._msufEmberG, snapshot._msufEmberB = r, g, b
end

local function ClipToLostPart(snapshot, region)
  local clip = snapshot._msufLossClipMask
  if clip and region._msufFxClip ~= clip then
    region:AddMaskTexture(clip)
    region._msufFxClip = clip
  end
end

local function BindGlow(snapshot, frame, show, side, vertical, fx)
  local glow = snapshot._msufEmberGlow
  if not show then
    if glow then glow:Hide() end
    return
  end
  glow = PrepareGlow(snapshot, frame)
  local fill = snapshot:GetStatusBarTexture()
  if snapshot._msufEmberSide ~= side or snapshot._msufEmberFill ~= fill then
    AnchorGlow(glow, fill, side, vertical)
    snapshot._msufEmberSide, snapshot._msufEmberFill = side, fill
  end
  local colors = fx.colors or DEFAULT_FX_COLORS
  TintGlow(snapshot, side, vertical, colors.emberR, colors.emberG, colors.emberB)
  ClipToLostPart(snapshot, glow)
  glow:Show()
end

-- The spark gate: the copy's fill and the part past the live edge, each
-- stretched SPARK_REACH across the bar (see PrepareSparks).
local function AnchorSparkGate(host, bar, live, fill, side)
  local inner, past, reach = host._msufFxInner, host._msufFxPast, SPARK_REACH
  inner:ClearAllPoints()
  past:ClearAllPoints()
  if side == "RIGHT" or side == "LEFT" then
    inner:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, reach)
    inner:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, -reach)
    if side == "RIGHT" then
      past:SetPoint("TOPLEFT", live, "TOPRIGHT", 0, reach)
      past:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -reach)
    else
      past:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, reach)
      past:SetPoint("BOTTOMRIGHT", live, "BOTTOMLEFT", 0, -reach)
    end
  else
    inner:SetPoint("TOPLEFT", fill, "TOPLEFT", -reach, 0)
    inner:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", reach, 0)
    if side == "TOP" then
      past:SetPoint("BOTTOMLEFT", live, "TOPLEFT", -reach, 0)
      past:SetPoint("TOPRIGHT", bar, "TOPRIGHT", reach, 0)
    else
      past:SetPoint("TOPRIGHT", live, "BOTTOMRIGHT", reach, 0)
      past:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", -reach, 0)
    end
  end
end

local function BindSparks(snapshot, bar, frame, show, side, vertical, colors)
  local host = snapshot._msufFxSparkHost
  if not show then
    if host then host:Hide() end
    return
  end
  host = PrepareSparks(snapshot, frame)
  SetLevel(host, (bar:GetFrameLevel() or 0) + 4)
  local live = bar:GetStatusBarTexture()
  AnchorSparkGate(host, bar, live, snapshot:GetStatusBarTexture(), side)
  local sign, point, sparks = SIDE_SIGN[side], EDGE_POINT[side], snapshot._msufFxSparks
  local r, g, b = colors.sparkR, colors.sparkG, colors.sparkB
  for i = 1, #sparks do
    local spark, at = sparks[i], SPARKS[i]
    local dx, dy
    spark:ClearAllPoints()
    if vertical then
      spark:SetPoint("CENTER", live, point, at[2], sign * at[1])
      dx, dy = at[4], sign * at[3]
    else
      spark:SetPoint("CENTER", live, point, sign * at[1], at[2])
      dx, dy = sign * at[3], at[4]
    end
    spark._msufFxMove:SetOffset(dx, dy)
    -- The streak points up; turn it along its flight.
    if spark.SetRotation then spark:SetRotation(math.atan2(dy, dx) - math.pi / 2) end
    spark:SetVertexColor(r, g, b, 1)
    spark:Show()
  end
  host:Show()
end

-- The fall follows the bar's cross size, read on Apply and on a resize.
local function AimChunk(chunk, bar, side, vertical)
  local depth = vertical and bar:GetWidth() or bar:GetHeight()
  if type(depth) ~= "number" or depth < 8 then depth = 12 end
  local fall = depth * 2.4
  if fall < 26 then fall = 26 end
  local drift = vertical and DROP_DRIFT or SIDE_SIGN[side] * DROP_DRIFT
  chunk._msufFxHopMove:SetOffset(drift * 0.2, DROP_LIFT)
  chunk._msufFxFallMove:SetOffset(drift, -(fall + DROP_LIFT))
end

-- The piece's fill texture can be a new object after SetStatusBarTexture; the
-- cut, the edge lines and the opacity list follow it.
local function BindChunkFill(chunk, frame)
  local fill = chunk._msufFxPiece:GetStatusBarTexture()
  if chunk._msufFxFill == fill then return fill end
  fill:AddMaskTexture(chunk._msufFxCut)
  Register(frame, fill, true)
  chunk._msufFxFill = fill
  local lit, shade = chunk._msufFxLit, chunk._msufFxShade
  lit:ClearAllPoints()
  shade:ClearAllPoints()
  chunk._msufFxLineAxis = nil
  return fill
end

local function BindChunk(snapshot, bar, side, vertical, fx)
  local frame = fx.frame
  local chunk = PrepareChunk(snapshot, frame)
  chunk:ClearAllPoints()
  chunk:SetAllPoints(bar)
  SetLevel(chunk, (bar:GetFrameLevel() or 0) + 4)
  local piece, cutBar = chunk._msufFxPiece, chunk._msufFxCutBar
  MatchFillAxis(piece, bar)
  MatchFillAxis(cutBar, bar)
  local texture = fx.texture or WHITE
  if piece._msufFxTexture ~= texture then
    piece:SetStatusBarTexture(texture)
    piece._msufFxTexture = texture
  end
  Common.CopyBarRange(piece, bar)
  Common.CopyBarRange(cutBar, bar)
  local fill = BindChunkFill(chunk, frame)
  AnchorMaskPastFill(chunk._msufFxCut, piece, cutBar:GetStatusBarTexture())
  local lit, shade = chunk._msufFxLit, chunk._msufFxShade
  if chunk._msufFxLineAxis ~= vertical then
    lit:ClearAllPoints()
    shade:ClearAllPoints()
    if vertical then
      lit:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
      lit:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
      lit:SetWidth(1)
      shade:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
      shade:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
      shade:SetWidth(1)
    else
      lit:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
      lit:SetPoint("TOPRIGHT", fill, "TOPRIGHT", 0, 0)
      lit:SetHeight(1)
      shade:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
      shade:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT", 0, 0)
      shade:SetHeight(1)
    end
    chunk._msufFxLineAxis = vertical
  end
  lit:Show()
  shade:Show()
  AimChunk(chunk, bar, side, vertical)
end

-- The wave grows past the edge, travels one bar thickness along it in time
-- seconds and sinks back: one group per region and axis.
local function WaveMotion(region, vertical, time)
  local key = vertical and "_msufEdgeMotionV" or "_msufEdgeMotionH"
  local motion = region[key]
  if motion then return motion end
  motion = region:CreateAnimationGroup()
  motion._msufWaveMove = MoveStep(motion, time, 1)
  if vertical then
    ScaleStep(motion, 1, 0.1, 1, 1, WAVE_GROW, 1)
    ScaleStep(motion, 1, 1, 1, 0.05, time - WAVE_GROW, 1, WAVE_GROW, "OUT")
  else
    ScaleStep(motion, 0.1, 1, 1, 1, WAVE_GROW, 1)
    ScaleStep(motion, 1, 1, 0.05, 1, time - WAVE_GROW, 1, WAVE_GROW, "OUT")
  end
  region[key] = motion
  return motion
end

-- A wave region spans two bar thicknesses along the edge of fill (the bar and
-- one more ahead) and WAVE_HALF on each side of it; it travels back by one.
local function AimWaveRegion(region, live, side, vertical, thick, time)
  region:ClearAllPoints()
  if side == "RIGHT" then
    region:SetPoint("BOTTOMLEFT", live, "BOTTOMRIGHT", -WAVE_HALF, 0)
    region:SetPoint("TOPRIGHT", live, "TOPRIGHT", WAVE_HALF, thick)
  elseif side == "LEFT" then
    region:SetPoint("BOTTOMRIGHT", live, "BOTTOMLEFT", WAVE_HALF, 0)
    region:SetPoint("TOPLEFT", live, "TOPLEFT", -WAVE_HALF, thick)
  elseif side == "TOP" then
    region:SetPoint("BOTTOMLEFT", live, "TOPLEFT", 0, -WAVE_HALF)
    region:SetPoint("TOPRIGHT", live, "TOPRIGHT", thick, WAVE_HALF)
  else
    region:SetPoint("TOPLEFT", live, "BOTTOMLEFT", 0, WAVE_HALF)
    region:SetPoint("BOTTOMRIGHT", live, "BOTTOMRIGHT", thick, -WAVE_HALF)
  end
  local c = WAVE_COORDS[side]
  region:SetTexCoord(c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
  local motion = WaveMotion(region, vertical, time)
  if region._msufEdgeMotion and region._msufEdgeMotion ~= motion then region._msufEdgeMotion:Stop() end
  region._msufEdgeMotion = motion
  if vertical then motion._msufWaveMove:SetOffset(-thick, 0) else motion._msufWaveMove:SetOffset(0, -thick) end
  region:Show()
end

local function HideChunkNow(snapshot)
  local chunk = snapshot._msufFxChunk
  if not chunk then return end
  chunk._msufFxFall:Stop()
  chunk:Hide()
end

-- Liquid: the drained part's surface rolls past its own edge. A mask past
-- the copy's edge keeps the wave off the copy (no double light), the copy's
-- live-edge clip keeps it on the lost part, so after a heal it shows nothing.
local function PrepareLiquid(snapshot, frame)
  local body = snapshot._msufFxLiquid
  if body then return body end
  local past = NewMask(snapshot)
  body = NewTexture(snapshot, frame, "OVERLAY", 1, WAVE_BODY_TEXTURE)
  local rim = NewTexture(snapshot, frame, "OVERLAY", 2, WAVE_RIM_TEXTURE)
  body:AddMaskTexture(past)
  rim:AddMaskTexture(past)
  body._msufEdgeRim = rim
  snapshot._msufFxLiquid, snapshot._msufFxLiquidPast = body, past
  return body
end

local function HideLiquid(snapshot)
  local body = snapshot._msufFxLiquid
  if not body then return end
  body:Hide()
  body._msufEdgeRim:Hide()
end

-- The wave's motion stops with the copy's timeline.
local function OwnMotion(snapshot, region)
  local motion = region._msufEdgeMotion
  if motion._msufFxOwner == snapshot then return end
  motion._msufFxOwner = snapshot
  AddGroup(snapshot, motion)
end

local function AimLiquid(snapshot, bar, side, vertical)
  local body = snapshot._msufFxLiquid
  local thick = vertical and bar:GetWidth() or bar:GetHeight()
  if type(thick) ~= "number" or thick < 4 then thick = 12 end
  local fill = snapshot:GetStatusBarTexture()
  AimWaveRegion(body, fill, side, vertical, thick, LIQUID_TIME)
  AimWaveRegion(body._msufEdgeRim, fill, side, vertical, thick, LIQUID_TIME)
  OwnMotion(snapshot, body)
  OwnMotion(snapshot, body._msufEdgeRim)
end

local function BindLiquid(snapshot, bar, frame, show, side, vertical, fx)
  if not show then return HideLiquid(snapshot) end
  local body = PrepareLiquid(snapshot, frame)
  local rim = body._msufEdgeRim
  AnchorMaskPastFill(snapshot._msufFxLiquidPast, bar, snapshot:GetStatusBarTexture())
  ClipToLostPart(snapshot, body)
  ClipToLostPart(snapshot, rim)
  AimLiquid(snapshot, bar, side, vertical)
  local colors = fx.colors or DEFAULT_FX_COLORS
  body:SetVertexColor(fx.lossR or 1, fx.lossG or 0.55, fx.lossB or 0.08, 1)
  SetStrengthVertexColor(rim, colors.splashR, colors.splashG, colors.splashB, RIM_A)
end

local function BindCopy(snapshot, bar, style, side, vertical, fx)
  snapshot._msufLossOwner = bar
  local frame, mode = fx.frame, style.trail
  local colors = fx.colors or DEFAULT_FX_COLORS
  if mode == "slide" then PrepareSlide(snapshot) end
  if mode == "flash" then PrepareFlash(snapshot) end
  if mode == "drop" then
    PrepareDrop(snapshot)
    BindChunk(snapshot, bar, side, vertical, fx)
  else
    HideChunkNow(snapshot)
  end
  BindGlow(snapshot, frame, style.glow == true, side, vertical, fx)
  BindSparks(snapshot, bar, frame, style.sparks == true, side, vertical, colors)
  BindLiquid(snapshot, bar, frame, style.liquid == true, side, vertical, fx)
  -- The copy wears the loss colour (Health.Apply); Ember its own, Flash a
  -- brighter one.
  if style.glow then
    snapshot:SetStatusBarColor(colors.emberR, colors.emberG, colors.emberB, 1)
  elseif mode == "flash" then
    local r, g, b = fx.lossR or 1, fx.lossG or 0.55, fx.lossB or 0.08
    snapshot:SetStatusBarColor(r + (1 - r) * 0.65, g + (1 - g) * 0.65, b + (1 - b) * 0.65, 1)
  end
end

local function PlayChunk(snapshot) snapshot._msufLossAnimation:Play() end
local function PlaySlide(snapshot)
  snapshot._msufEmberPhase = 1
  snapshot._msufEmberHold:Play()
end
local function PlayFlash(snapshot) snapshot._msufFxFlash:Play() end
-- value: the new health, old: the value the copy took; both pass through.
local function PlayDrop(snapshot, value, old)
  snapshot._msufFxDrop:Play()
  local chunk = snapshot._msufFxChunk
  local piece = chunk._msufFxPiece
  piece:SetValue(old)
  chunk._msufFxCutBar:SetValue(value)
  PaintBarColor(snapshot._msufLossOwner, piece, piece.SetStatusBarColor, chunk._msufFxFill)
  chunk:Show()
  chunk._msufFxFall:Play()
end
local function PlaySparks(snapshot)
  snapshot._msufLossAnimation:Play()
  local sparks = snapshot._msufFxSparks
  for i = 1, #sparks do sparks[i]._msufFxRise:Play() end
end
local function PlayLiquid(snapshot)
  PlaySlide(snapshot)
  local body = snapshot._msufFxLiquid
  body._msufEdgeMotion:Play()
  body._msufEdgeRim._msufEdgeMotion:Play()
end
local PLAY = { chunk = PlayChunk, slide = PlaySlide, flash = PlayFlash, drop = PlayDrop }

local function OnGainFinished(group)
  local gain = group._msufGainBar
  gain:Hide()
  gain:SetAlpha(1)
end

-- Heal parts: an invisible copy of the shown value carries the old edge; light
-- over the live fill is masked past it, so only the healed part lights.
local function EnsureGain(frame, bar)
  local gain = frame.healthGainFlash
  if gain then return gain end
  gain = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  gain:SetAllPoints(bar)
  gain:SetMinMaxValues(0, 100)
  gain:SetValue(100)
  gain:SetStatusBarTexture(WHITE)
  gain:SetStatusBarColor(0, 0, 0, 0)
  if gain.EnableMouse then gain:EnableMouse(false) end
  local light = NewTexture(gain, frame, "ARTWORK", 3, WHITE, "ADD")
  local mask = NewMask(gain)
  light:AddMaskTexture(mask)
  local flash = gain:CreateAnimationGroup()
  gain._msufGainHold = AlphaStep(flash, 1, 1, GAIN.glow.hold, 1)
  gain._msufGainFade = AlphaStep(flash, 1, 0, GAIN.glow.fade, 2)
  flash._msufGainBar = gain
  flash:SetScript("OnFinished", OnGainFinished)
  gain._msufGainLight, gain._msufGainMask, gain._msufGainFlash = light, mask, flash
  gain:Hide()
  frame.healthGainFlash, frame.healthGainHighlight = gain, light
  return gain
end

-- The sweep band runs the whole bar; two masks keep it inside the healed part.
local function EnsureBand(gain, frame)
  local band = gain._msufGainBand
  if band then return band end
  band = NewTexture(gain, frame, "ARTWORK", 4, WHITE, "ADD")
  local fillMask = NewMask(gain)
  band:AddMaskTexture(gain._msufGainMask)
  band:AddMaskTexture(fillMask)
  -- The group lives on the band: an animation moves its group's owner.
  local run = band:CreateAnimationGroup()
  band._msufFxMove = MoveStep(run, GAIN.sweep.hold, 1, "IN_OUT")
  gain._msufGainBand, gain._msufGainFillMask, gain._msufGainRun = band, fillMask, run
  return band
end

local function StopGain(gain)
  gain._msufGainFlash:Stop()
  local run = gain._msufGainRun
  if run then run:Stop() end
  gain:Hide()
  gain:SetAlpha(1)
end

-- The band runs the bar's whole length; read again whenever the bar resizes.
local function AimBand(band, bar, side, vertical)
  local extent = vertical and bar:GetHeight() or bar:GetWidth()
  if type(extent) ~= "number" or extent < 1 then extent = 200 end
  local run = (extent + BAND_WIDTH) * SIDE_SIGN[side]
  if vertical then band._msufFxMove:SetOffset(0, run) else band._msufFxMove:SetOffset(run, 0) end
end

local function BindBand(gain, bar, frame, side, vertical, style, colors)
  local band = EnsureBand(gain, frame)
  local live = bar:GetStatusBarTexture()
  gain._msufGainFillMask:ClearAllPoints()
  gain._msufGainFillMask:SetAllPoints(live)
  local start = BAND_START[side]
  band:ClearAllPoints()
  if vertical then
    band:SetPoint(start == "BOTTOM" and "TOPLEFT" or "BOTTOMLEFT", bar, start .. "LEFT", 0, 0)
    band:SetPoint(start == "BOTTOM" and "TOPRIGHT" or "BOTTOMRIGHT", bar, start .. "RIGHT", 0, 0)
    band:SetHeight(BAND_WIDTH)
  else
    band:SetPoint(start == "LEFT" and "TOPRIGHT" or "TOPLEFT", bar, "TOP" .. start, 0, 0)
    band:SetPoint(start == "LEFT" and "BOTTOMRIGHT" or "BOTTOMLEFT", bar, "BOTTOM" .. start, 0, 0)
    band:SetWidth(BAND_WIDTH)
  end
  AimBand(band, bar, side, vertical)
  SetStrengthVertexColor(band, colors[style.r], colors[style.g], colors[style.b], style.a)
  band:Show()
end

local function BindGain(bar, frame, style, side, vertical, colors)
  local gain = EnsureGain(frame, bar)
  MatchFillAxis(gain, bar)
  SetLevel(gain, (bar:GetFrameLevel() or 0) + 1)
  Common.CopyBarRange(gain, bar)
  Common.CopyBarValue(gain, bar)
  local light = gain._msufGainLight
  light:ClearAllPoints()
  light:SetAllPoints(bar:GetStatusBarTexture())
  AnchorMaskPastFill(gain._msufGainMask, bar, gain:GetStatusBarTexture())
  gain._msufGainHold:SetDuration(style.hold)
  gain._msufGainFade:SetDuration(style.fade)
  if style.light then
    SetStrengthVertexColor(light, colors[style.r], colors[style.g], colors[style.b], style.a)
    light:Show()
  else
    light:Hide()
  end
  if style.band then
    BindBand(gain, bar, frame, side, vertical, style, colors)
    gain._msufGainSweep = gain._msufGainRun
  else
    if gain._msufGainBand then gain._msufGainBand:Hide() end
    gain._msufGainSweep = nil
  end
  return gain
end

-- The ghost sits behind the fill at the newest value, masked past the live
-- edge: a gliding fill grows into it after a heal and nothing of it shows at
-- rest or after a loss, whatever the fill's own opacity.
local function BindGhost(bar, frame, texture, colors)
  local ghost = frame.healthGhostBar
  if not ghost then
    ghost = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
    ghost:SetAllPoints(bar)
    if ghost.EnableMouse then ghost:EnableMouse(false) end
    ghost:SetStatusBarTexture(WHITE)
    ghost._msufFxPastMask = NewMask(ghost)
    frame.healthGhostBar = ghost
  end
  if texture and ghost._msufFxTexture ~= texture then
    ghost:SetStatusBarTexture(texture)
    ghost._msufFxTexture = texture
  end
  local fill = ghost:GetStatusBarTexture()
  if ghost._msufFxFill ~= fill then
    fill:AddMaskTexture(ghost._msufFxPastMask)
    Register(frame, fill)
    ghost._msufFxFill = fill
  end
  AnchorMaskPastFill(ghost._msufFxPastMask, bar, bar:GetStatusBarTexture())
  SetStrengthStatusBarColor(ghost, colors.ghostR, colors.ghostG, colors.ghostB, GHOST_A)
  MatchFillAxis(ghost, bar)
  SetLevel(ghost, math.max(0, (bar:GetFrameLevel() or 1) - 1))
  Common.CopyBarRange(ghost, bar)
  Common.CopyBarValue(ghost, bar)
  ghost:Show()
  return ghost
end

-- Edge parts sit in one host clipped to the bar; the host carries the fade.
local function EnsureEdge(frame, bar)
  local host = frame.healthEdgeFx
  if host then return host end
  host = PreparePixelLayoutLeaf(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
  host:SetAllPoints(bar)
  local clip = NewMask(host)
  clip:SetAllPoints(bar)
  host._msufEdgeClip, host._msufEdgePast = clip, NewMask(host)
  host:Hide()
  frame.healthEdgeFx = host
  return host
end

local function HideHost(group)
  local host = group._msufEdgeHost
  host:Hide()
  host:SetAlpha(1)
end

-- The flare: a light streak across the edge. The wave: a body in the fill
-- colour and a light rim on top, both only past the edge.
local function EnsureEdgePart(host, frame, kind)
  local part = host[kind]
  if part then return part end
  local flare = kind == "_msufEdgeFlare"
  local fade = host:CreateAnimationGroup()
  fade._msufEdgeHost = host
  fade:SetScript("OnFinished", HideHost)
  if flare then
    part = NewTexture(host, frame, "OVERLAY", 2, FLARE_TEXTURE, "ADD")
    part:AddMaskTexture(host._msufEdgeClip)
    AlphaStep(fade, 0, 1, 0.04, 1)
    AlphaStep(fade, 1, 0, 0.3, 2)
  else
    part = NewTexture(host, frame, "OVERLAY", 1, WAVE_BODY_TEXTURE)
    local rim = NewTexture(host, frame, "OVERLAY", 2, WAVE_RIM_TEXTURE)
    part:AddMaskTexture(host._msufEdgeClip)
    part:AddMaskTexture(host._msufEdgePast)
    rim:AddMaskTexture(host._msufEdgeClip)
    rim:AddMaskTexture(host._msufEdgePast)
    part._msufEdgeRim = rim
    AlphaStep(fade, 1, 1, WAVE_HOLD, 1)
    AlphaStep(fade, 1, 0, WAVE_FADE, 2)
  end
  part._msufEdgeFade, part._msufEdgeIsFlare = fade, flare
  host[kind] = part
  return part
end

-- The flare stretches along the fill axis: one motion group per axis, built
-- the first time a bar of that axis binds it.
local function EdgeMotion(part, vertical)
  local key = vertical and "_msufEdgeMotionV" or "_msufEdgeMotionH"
  local motion = part[key]
  if motion then return motion end
  motion = part:CreateAnimationGroup()
  if vertical then ScaleStep(motion, 1, 0.6, 1, 1.4, 0.34, 1)
  else ScaleStep(motion, 0.6, 1, 1.4, 1, 0.34, 1) end
  part[key] = motion
  return motion
end

-- Read on Apply and on a resize.
local function AimWave(part, bar, side, vertical)
  local thick = vertical and bar:GetWidth() or bar:GetHeight()
  if type(thick) ~= "number" or thick < 4 then thick = 12 end
  local live = bar:GetStatusBarTexture()
  AimWaveRegion(part, live, side, vertical, thick, WAVE_TIME)
  AimWaveRegion(part._msufEdgeRim, live, side, vertical, thick, WAVE_TIME)
end

local function HideEdgePart(part)
  if not part then return end
  part:Hide()
  local rim = part._msufEdgeRim
  if rim then rim:Hide() end
end

local function BindEdge(bar, frame, style, side, vertical, colors)
  local host = EnsureEdge(frame, bar)
  SetLevel(host, (bar:GetFrameLevel() or 0) + 2)
  local live = bar:GetStatusBarTexture()
  local active = style.flare and "_msufEdgeFlare" or "_msufEdgeWave"
  HideEdgePart(host[style.flare and "_msufEdgeWave" or "_msufEdgeFlare"])
  local part = EnsureEdgePart(host, frame, active)
  if style.flare then
    -- A box across the fill edge: half its length on each side, a little over
    -- the bar's thickness (the host's mask trims that back to the bar).
    local points = GLOW_ANCHORS[side]
    local half, over = 10, 6
    part:ClearAllPoints()
    if vertical then
      part:SetPoint("TOPLEFT", live, points[1], -over, half)
      part:SetPoint("BOTTOMRIGHT", live, points[2], over, -half)
    else
      part:SetPoint("TOPLEFT", live, points[1], -half, over)
      part:SetPoint("BOTTOMRIGHT", live, points[2], half, -over)
    end
    local motion = EdgeMotion(part, vertical)
    if part._msufEdgeMotion and part._msufEdgeMotion ~= motion then part._msufEdgeMotion:Stop() end
    part._msufEdgeMotion = motion
    if part.SetRotation then part:SetRotation(vertical and math.pi / 2 or 0) end
    SetStrengthVertexColor(part, colors.flareR, colors.flareG, colors.flareB, 1)
    part:Show()
  else
    AnchorMaskPastFill(host._msufEdgePast, bar, live)
    AimWave(part, bar, side, vertical)
    SetStrengthVertexColor(part._msufEdgeRim, colors.splashR, colors.splashG, colors.splashB, RIM_A)
  end
  host._msufEdgePart = part
  return host
end

local function StopEdge(host)
  local part = host._msufEdgePart
  if part then
    part._msufEdgeFade:Stop()
    part._msufEdgeMotion:Stop()
    local rim = part._msufEdgeRim
    if rim then rim._msufEdgeMotion:Stop() end
  end
  host:Hide()
  host:SetAlpha(1)
end

local function HideCopyParts(trail)
  local pool = trail._msufLossTrailPool
  for i = 1, pool and #pool or 1 do
    local snapshot = pool and pool[i] or trail
    if snapshot._msufEmberGlow then snapshot._msufEmberGlow:Hide() end
    local sparks = snapshot._msufFxSparkHost
    if sparks then sparks:Hide() end
    HideChunkNow(snapshot)
    HideLiquid(snapshot)
  end
end

-- A resized bar (edit mode, group reflow) re-aims the parts that travel a
-- distance: the heal band's run, the falling pieces and the splash wave. Fires
-- only on a real size change.
local function OnStyledBarSized(bar)
  local side, vertical = bar._msufFxSide, bar._msufFxVertical
  if not side then return end
  local gain = bar._msufGainFx
  if gain and gain._msufGainSweep then AimBand(gain._msufGainBand, bar, side, vertical) end
  local trail = bar._msufLossTrail
  if trail and bar._msufTrailPlay == PlayDrop then
    local pool = trail._msufLossTrailPool
    for i = 1, pool and #pool or 1 do AimChunk((pool and pool[i] or trail)._msufFxChunk, bar, side, vertical) end
  elseif trail and bar._msufTrailPlay == PlayLiquid then
    local pool = trail._msufLossTrailPool
    for i = 1, pool and #pool or 1 do AimLiquid(pool and pool[i] or trail, bar, side, vertical) end
  end
  local edge = bar._msufEdgeFx
  local part = edge and edge._msufEdgePart
  if part and part._msufEdgeRim then AimWave(part, bar, side, vertical) end
end

-- Cold path (Health.Apply through SetBarSmoothing): every switch and every
-- geometry read. SetBarSmoothing releases the previous style first.
local function Bind(bar, trail, fx)
  local frame = fx.frame
  local loss = LOSS[fx.loss] or LOSS.instant
  local gainStyle = GAIN[fx.gain] or GAIN.none
  local edgeStyle = EDGE[fx.edge] or EDGE.none
  local side, vertical = GrowingSide(bar)
  local mode = trail and loss.trail or nil
  if mode then
    local pool = trail._msufLossTrailPool
    for i = 1, pool and #pool or 1 do BindCopy(pool and pool[i] or trail, bar, loss, side, vertical, fx) end
  elseif trail then
    HideCopyParts(trail)
  end
  bar._msufTrailPlay = mode and (loss.sparks and PlaySparks or loss.liquid and PlayLiquid or PLAY[mode]) or nil
  local oldGain = bar._msufGainFx
  local colors = fx.colors or DEFAULT_FX_COLORS
  local gain = (gainStyle.light or gainStyle.band) and frame
    and BindGain(bar, frame, gainStyle, side, vertical, colors) or nil
  if oldGain and oldGain ~= gain then StopGain(oldGain) end
  bar._msufGainFx = gain
  local ghost = gainStyle.ghost and frame and BindGhost(bar, frame, fx.texture, colors) or nil
  if not ghost and frame and frame.healthGhostBar then frame.healthGhostBar:Hide() end
  bar._msufGhostBar = ghost
  local edge = (edgeStyle.flare or edgeStyle.splash) and frame
    and BindEdge(bar, frame, edgeStyle, side, vertical, colors) or nil
  if not edge and frame and frame.healthEdgeFx then StopEdge(frame.healthEdgeFx) end
  bar._msufEdgeFx = edge
  bar._msufGainRead = bar._msufLiveGlide and bar.GetInterpolatedValue or nil
  bar._msufFxSide, bar._msufFxVertical = side, vertical
  if (gainStyle.band or mode == "drop" or loss.liquid or edgeStyle.splash)
    and not bar._msufFxSizeHooked and bar.HookScript then
    bar:HookScript("OnSizeChanged", OnStyledBarSized)
    bar._msufFxSizeHooked = true
  end
  if frame and frame._msufHealthFxCreated then
    frame._msufHealthFxCreated = nil
    local surface = Common.UF and Common.UF.Surface
    if surface and surface.OnVisualChanged then surface.OnVisualChanged(frame, "healthFx") end
  end
end

local function Release(bar)
  local gain = bar._msufGainFx
  if gain then StopGain(gain) end
  local trail = bar._msufLossTrail
  if trail then HideCopyParts(trail) end
  local ghost = bar._msufGhostBar
  if ghost then ghost:Hide() end
  local edge = bar._msufEdgeFx
  if edge then StopEdge(edge) end
  bar._msufGainFx, bar._msufGhostBar, bar._msufEdgeFx, bar._msufTrailPlay = nil, nil, nil, nil
end

-- One copy collects every hit while it holds; a slide already under way
-- restarts. A pool gives each hit its own copy. value (the new health) and
-- old (the value the bar held before it, as the writer was handed it) only
-- pass through to native setters.
local function StartTrail(bar, root, play, value, old)
  local snapshot = root
  if root._msufLossTrailPool then
    snapshot = AcquireSnapshot(root)
  elseif root._msufLossAnimating then
    if root._msufEmberPhase ~= 2 then return end
    StopSingleSnapshot(root)
  end
  snapshot:SetValue(old)
  snapshot._msufLossAnimating = true
  snapshot:SetAlpha(1)
  snapshot:Show()
  play(snapshot, value, old)
end

-- The heal edge is the value the player sees: a heal during a downward glide
-- starts at the shown edge, so a bar that keeps falling lights nothing. A fill
-- that does not glide shows old, the value the bar held before. A gliding bar
-- that holds a secret answers its shown value untagged and SetValue refuses it
-- on 12.2: the heal then starts at old as well. Before 12.2 SetValue takes it.
local function StartGain(bar, gain, old)
  local edge = old
  local read = bar._msufGainRead
  if read then
    edge = read(bar)
    if taggedSecrets and issecretvalue(edge) then edge = old end
  end
  gain:SetValue(edge)
  local flash = gain._msufGainFlash
  flash:Stop()
  gain:Show()
  flash:Play()
  local sweep = gain._msufGainSweep
  if sweep then
    sweep:Stop()
    sweep:Play()
  end
end

-- The wave body takes the bar's current colour (a native pass-through; health
-- colours the fill with SetStatusBarColor).
local function PlayEdge(bar, host)
  local part = host._msufEdgePart
  host:Show()
  local fade, motion = part._msufEdgeFade, part._msufEdgeMotion
  fade:Stop()
  motion:Stop()
  fade:Play()
  motion:Play()
  local rim = part._msufEdgeRim
  if rim then
    PaintBarColor(bar, part, part.SetVertexColor, part)
    local wave = rim._msufEdgeMotion
    wave:Stop()
    wave:Play()
  end
end

local function ResetParts(bar, value)
  local trail = bar._msufLossTrail
  if trail then
    StopTrail(trail)
    SetTrailValue(trail, value)
  end
  local gain = bar._msufGainFx
  if gain then
    StopGain(gain)
    gain:SetValue(value)
  end
  local ghost = bar._msufGhostBar
  if ghost then ghost:SetValue(value) end
  local edge = bar._msufEdgeFx
  if edge then StopEdge(edge) end
end

-- Hot path: the health bar's SetValue while a style needs parts. interpolation
-- is the caller's animate signal (the bar's smooth enum), never a health value;
-- without it the write is a snap (unit change, first paint) and resets the parts.
-- So is the first write after a rebind on a bar that held a secret: it has no
-- old value to start from (SetBarSmoothing marks it with _msufShownUnknown, a
-- plain flag, since a secret old value is never compared).
-- old is the value the bar was last handed (_msufShownValue), kept for
-- forwarding: on 12.2 bar:GetValue() answers an untagged secret that SetValue
-- refuses while tainted.
-- The normal trail remains available when the health delta is private.
local function ImpactThreshold(bar, previous, current)
  if issecretvalue(previous) or issecretvalue(current) or type(previous) ~= "number" or type(current) ~= "number" then return end
  if current >= previous then return end
  local _, maximum = bar:GetMinMaxValues()
  if issecretvalue(maximum) or type(maximum) ~= "number" or maximum <= 0 then return end
  if previous - current >= maximum * bar._msufImpactThreshold then
    local pulse = bar._msufImpactLight.pulse
    pulse:Stop()
    pulse:Play()
  end
end

local function LossFxSetValue(bar, value, interpolation)
  local native = bar._msufNativeSetValue
  local old = bar._msufShownValue
  bar._msufShownValue = value
  if interpolation ~= SMOOTH or bar._msufShownUnknown then
    bar._msufShownUnknown = nil
    native(bar, value)
    ResetParts(bar, value)
    return
  end
  -- A plain value the bar already holds (a preview repaint, a repeated event)
  -- is no change: nothing starts. Secret values are never compared.
  if not issecretvalue(value) and not issecretvalue(old) and old == value then return end
  if bar._msufImpactThreshold then ImpactThreshold(bar, old, value) end
  local gain = bar._msufGainFx
  if gain then StartGain(bar, gain, old) end
  local play = bar._msufTrailPlay
  if play then StartTrail(bar, bar._msufLossTrail, play, value, old) end
  local glide = bar._msufLiveGlide
  if glide then native(bar, value, glide) else native(bar, value) end
  local ghost = bar._msufGhostBar
  if ghost then ghost:SetValue(value) end
  local edge = bar._msufEdgeFx
  if edge then PlayEdge(bar, edge) end
end

-- A write that cannot tell a change from a repeat (a dependent-target poll tick
-- with a secret value): the fill moves as the style moves it, no part starts.
local function LossFxQuietSetValue(bar, value)
  local native, glide = bar._msufNativeSetValue, bar._msufLiveGlide
  bar._msufShownValue = value
  bar._msufShownUnknown = nil
  if glide then native(bar, value, glide) else native(bar, value) end
  local ghost = bar._msufGhostBar
  if ghost then ghost:SetValue(value) end
end

local function LossFxSetMinMaxValues(bar, minValue, maxValue)
  bar._msufNativeSetMinMaxValues(bar, minValue, maxValue)
  local trail = bar._msufLossTrail
  if trail then
    local pool = trail._msufLossTrailPool
    for i = 1, pool and #pool or 1 do
      local snapshot = pool and pool[i] or trail
      snapshot:SetMinMaxValues(minValue, maxValue)
      local chunk = snapshot._msufFxChunk
      if chunk then
        chunk._msufFxPiece:SetMinMaxValues(minValue, maxValue)
        chunk._msufFxCutBar:SetMinMaxValues(minValue, maxValue)
      end
    end
  end
  local gain = bar._msufGainFx
  if gain then gain:SetMinMaxValues(minValue, maxValue) end
  local ghost = bar._msufGhostBar
  if ghost then ghost:SetMinMaxValues(minValue, maxValue) end
end

Common.ResolveHealthChange = ResolveHealthChange
function Common.CanFlashImpact(conf)
  local loss = LossStyleOf(conf)
  return (LOSS[loss].trail ~= nil and loss ~= "chunked") or GainStyleOf(conf) ~= "none"
    or (EDGE[conf.healthEdgeStyle] or EDGE.none) ~= EDGE.none
end
Common.LossFxActive = Active
Common.LossFxBind = Bind
Common.LossFxRelease = Release
Common.LossFxSetValue = LossFxSetValue
Common.LossFxQuietSetValue = LossFxQuietSetValue
Common.LossFxSetMinMaxValues = LossFxSetMinMaxValues
