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
-- with a glowing lost part that slides and burns out. drop: the lost part sinks
-- out of the bar. flash: the lost part flashes bright and fades fast. sparks:
-- chunked with sparks rising inside the lost part.
-- Heal styles (health.gainStyle): glow (gold) and flash (green, short) light the
-- healed part; sweep runs a light band through it; ghost shows the new health
-- pale at once while the fill glides into it.
-- Edge styles (health.edgeStyle): flare lights the fill edge on a change; splash
-- makes the edge bulge and settle like liquid.
--
-- Cost: Apply (cold) creates the parts a style needs once per frame and binds
-- them. A value write starts a few native animation groups: no OnUpdate, no
-- timer and no allocation. Every part texture is listed in
-- frame._msufHealthFxRegions, so shape masks (MSUF_UF_RoundedFrames.lua), health
-- opacity and range fade cover each one.
local _, MSUF = ...
local FILE = "UnitFrames/Engine/Elements/MSUF_UF_Elements_LossFx.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local Common = MSUF.UFBarTextCommon

local CreateFrame = CreateFrame
local CreateColor = CreateColor
local SMOOTH = Common.SMOOTH_INTERP
local WHITE = Common.WHITE
local StopSingleSnapshot = Common.StopSingleLossTrailAnimation
local StopTrail = Common.StopLossTrailAnimation
local AcquireSnapshot = Common.AcquireLossTrailSnapshot
local SetTrailValue = Common.SetLossTrailValue
local AnchorMaskPastFill = Common.AnchorMaskPastFill

local FLARE_TEXTURE = "Interface\\CastingBar\\UI-CastingBar-Spark"
local CREST_TEXTURE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

-- trail: the lost part's timeline; glide: the live fill glides.
local LOSS = {
  instant = {},
  smooth = { glide = true },
  chunked = { trail = "chunk" },
  smoothtrail = { trail = "chunk", glide = true },
  slide = { trail = "slide" },
  ember = { trail = "slide", glide = true, glow = true },
  drop = { trail = "drop" },
  flash = { trail = "flash" },
  sparks = { trail = "chunk", sparks = true },
}
local GAIN = {
  none = {},
  glow = { light = true, r = 1, g = 0.86, b = 0.45, a = 0.75, hold = 0.12, fade = 0.5 },
  flash = { light = true, r = 0.55, g = 1, b = 0.55, a = 0.85, hold = 0.05, fade = 0.3 },
  sweep = { band = true, r = 1, g = 1, b = 0.85, a = 0.9, hold = 0.45, fade = 0.12 },
  ghost = { ghost = true },
}
local EDGE = { none = {}, flare = { flare = true }, splash = { splash = true } }

-- Timelines (seconds). Ember: fade in, hold, slide, burn out.
local EMBER_IN, EMBER_HOLD, EMBER_SLIDE, EMBER_FADE = 0.06, 0.44, 0.35, 0.45
local FLASH_HOLD, FLASH_FADE = 0.05, 0.3
local DROP_HOLD, DROP_FALL = 0.06, 0.45
local SPARK_RISE, SPARK_REST = 0.45, 0.2
local GLOW_DEPTH = 14
local BAND_WIDTH = 28
local GHOST_R, GHOST_G, GHOST_B, GHOST_A = 0.8, 1, 0.8, 0.4
-- Spark start offsets (along, across the fill) and rise (along, across) in pixels.
local SPARKS = {
  { 2, -3, 8, 10 }, { 5, 2, 12, 14 }, { 9, -1, 6, 16 },
  { 13, 3, 10, 9 }, { 17, 0, 14, 12 }, { 22, -2, 7, 15 },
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

local function ResolveHealthChange(conf, health)
  conf = conf or {}
  local loss, gain = LossStyleOf(conf), GainStyleOf(conf)
  local edge = EDGE[conf.healthEdgeStyle] and conf.healthEdgeStyle or "none"
  health.lossStyle, health.gainStyle, health.edgeStyle = loss, gain, edge
  health.chunked = LOSS[loss].trail ~= nil
  health.smooth = loss == "smooth"
  health.stepped = health.chunked or gain ~= "none" or edge ~= "none"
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

local function ScaleStep(group, fromX, fromY, toX, toY, duration, order)
  local step = group:CreateAnimation("Scale")
  if step.SetScaleFrom then
    step:SetScaleFrom(fromX, fromY)
    step:SetScaleTo(toX, toY)
  else
    step:SetScale(toX / fromX, toY / fromY)
  end
  step:SetDuration(duration)
  step:SetOrder(order)
end

-- Every part texture follows the fill's shape mask, opacity and range fade.
local function Register(frame, region)
  local list = frame._msufHealthFxRegions
  if not list then
    list = {}
    frame._msufHealthFxRegions = list
  end
  list[#list + 1] = region
  local fill = frame.hpBar and frame.hpBar:GetStatusBarTexture()
  if fill then region:SetAlpha(fill:GetAlpha()) end
  frame._msufHealthFxCreated = true
  return region
end

local function NewTexture(owner, frame, layer, sublevel, texture, blend)
  local region = PixelLayoutRegion(owner:CreateTexture(nil, layer, nil, sublevel))
  region:SetTexture(texture)
  if blend then region:SetBlendMode(blend) end
  region:Hide()
  return Register(frame, region)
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
local function OnSlideHoldFinished(group)
  local snapshot = group._msufLossSnapshot
  local owner = snapshot._msufLossOwner
  if owner then snapshot:SetValue(owner:GetValue(), SMOOTH) end
  snapshot._msufEmberPhase = 2
  snapshot._msufEmberFade:Play()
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

-- The sinking fill moves inside the copy's live-edge mask, which ends at the
-- bar's own edges, so the part leaves the bar instead of crossing other bars.
local function PrepareDrop(snapshot)
  if not snapshot._msufFxDrop then
    local drop = AddGroup(snapshot, CopyGroup(snapshot, FinishCopy))
    AlphaStep(drop, 1, 1, DROP_HOLD, 1)
    AlphaStep(drop, 1, 0, DROP_FALL, 2)
    snapshot._msufFxDrop = drop
  end
  local fill = snapshot:GetStatusBarTexture()
  if snapshot._msufFxFallFill == fill then return end
  local fall = AddGroup(snapshot, fill:CreateAnimationGroup())
  MoveStep(fall, DROP_HOLD, 1)
  fall._msufFxMove = MoveStep(fall, DROP_FALL, 2, "IN")
  snapshot._msufFxFall, snapshot._msufFxFallFill = fall, fill
end

local function PrepareGlow(snapshot, frame)
  local glow = snapshot._msufEmberGlow
  if glow then return glow end
  glow = NewTexture(snapshot, frame, "OVERLAY", 0, WHITE, "ADD")
  snapshot._msufEmberGlow = glow
  return glow
end

-- Sparks rise inside the lost part: one mask clips them at the live edge, one
-- at the copy's own (old) edge, so after a heal there is nothing to show.
local function PrepareSparks(snapshot, frame)
  local sparks = snapshot._msufFxSparks
  if sparks then return sparks end
  sparks = {}
  local inner = snapshot:CreateMaskTexture()
  inner:SetTexture(WHITE)
  snapshot._msufFxInnerMask = inner
  for i = 1, #SPARKS do
    local spark = NewTexture(snapshot, frame, "OVERLAY", 1, WHITE, "ADD")
    spark:SetSize(3, 3)
    spark:AddMaskTexture(inner)
    local rise = AddGroup(snapshot, spark:CreateAnimationGroup())
    spark._msufFxRise = rise
    spark._msufFxMove = MoveStep(rise, SPARK_RISE, 1, "OUT")
    MoveStep(rise, SPARK_REST, 2)
    sparks[i] = spark
  end
  snapshot._msufFxSparks = sparks
  return sparks
end

local function GrowingSide(bar)
  local reverse = bar._msufReverseFill == true
  if (bar._msufPowerOrientation or bar._msufOrientation) == "VERTICAL" then
    return reverse and "BOTTOM" or "TOP", true
  end
  return reverse and "LEFT" or "RIGHT", false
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
  TintGlow(snapshot, side, vertical, fx.lossR or 1, fx.lossG or 0.55, fx.lossB or 0.08)
  ClipToLostPart(snapshot, glow)
  glow:Show()
end

local function BindSparks(snapshot, bar, frame, show, side, vertical, fx)
  local sparks = snapshot._msufFxSparks
  if not show then
    for i = 1, sparks and #sparks or 0 do sparks[i]:Hide() end
    return
  end
  sparks = PrepareSparks(snapshot, frame)
  local live, fill = bar:GetStatusBarTexture(), snapshot:GetStatusBarTexture()
  snapshot._msufFxInnerMask:ClearAllPoints()
  snapshot._msufFxInnerMask:SetAllPoints(fill)
  local sign, point = SIDE_SIGN[side], EDGE_POINT[side]
  local r, g, b = fx.lossR or 1, fx.lossG or 0.55, fx.lossB or 0.08
  for i = 1, #sparks do
    local spark, at = sparks[i], SPARKS[i]
    spark:ClearAllPoints()
    if vertical then
      spark:SetPoint("CENTER", live, point, at[2], sign * at[1])
      spark._msufFxMove:SetOffset(at[4] * (i % 2 == 0 and 1 or -1), sign * at[3])
    else
      spark:SetPoint("CENTER", live, point, sign * at[1], at[2])
      spark._msufFxMove:SetOffset(sign * at[3], at[4])
    end
    spark:SetVertexColor(r + (1 - r) * 0.6, g + (1 - g) * 0.6, b + (1 - b) * 0.6, 1)
    ClipToLostPart(snapshot, spark)
    spark:Show()
  end
end

-- The sink distance follows the bar's cross size, read once per Apply.
local function AimDrop(snapshot, bar, vertical)
  local depth = vertical and bar:GetWidth() or bar:GetHeight()
  if type(depth) ~= "number" or depth < 12 then depth = 30 end
  if vertical then snapshot._msufFxFall._msufFxMove:SetOffset(depth, 0)
  else snapshot._msufFxFall._msufFxMove:SetOffset(0, -depth) end
end

local function BindCopy(snapshot, bar, style, side, vertical, fx)
  snapshot._msufLossOwner = bar
  local frame, mode = fx.frame, style.trail
  if mode == "slide" then PrepareSlide(snapshot) end
  if mode == "flash" then PrepareFlash(snapshot) end
  if mode == "drop" then
    PrepareDrop(snapshot)
    AimDrop(snapshot, bar, vertical)
  end
  BindGlow(snapshot, frame, style.glow == true, side, vertical, fx)
  BindSparks(snapshot, bar, frame, style.sparks == true, side, vertical, fx)
  if mode == "flash" then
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
local function PlayDrop(snapshot)
  snapshot._msufFxDrop:Play()
  snapshot._msufFxFall:Play()
end
local function PlaySparks(snapshot)
  snapshot._msufLossAnimation:Play()
  local sparks = snapshot._msufFxSparks
  for i = 1, #sparks do sparks[i]._msufFxRise:Play() end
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
  gain = PixelLayoutRegion(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  gain:SetAllPoints(bar)
  gain:SetMinMaxValues(0, 100)
  gain:SetValue(100)
  gain:SetStatusBarTexture(WHITE)
  gain:SetStatusBarColor(0, 0, 0, 0)
  if gain.EnableMouse then gain:EnableMouse(false) end
  local light = NewTexture(gain, frame, "ARTWORK", 3, WHITE, "ADD")
  local mask = gain:CreateMaskTexture()
  mask:SetTexture(WHITE)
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
  local fillMask = gain:CreateMaskTexture()
  fillMask:SetTexture(WHITE)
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

-- The band runs the bar's whole length; read again whenever the bar resizes.
local function AimBand(band, bar, side, vertical)
  local extent = vertical and bar:GetHeight() or bar:GetWidth()
  if type(extent) ~= "number" or extent < 1 then extent = 200 end
  local run = (extent + BAND_WIDTH) * SIDE_SIGN[side]
  if vertical then band._msufFxMove:SetOffset(0, run) else band._msufFxMove:SetOffset(run, 0) end
end

local function BindBand(gain, bar, frame, side, vertical, style)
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
  band:SetVertexColor(style.r, style.g, style.b, style.a)
  band:Show()
end

local function BindGain(bar, frame, style, side, vertical)
  local gain = EnsureGain(frame, bar)
  MatchFillAxis(gain, bar)
  SetLevel(gain, (bar:GetFrameLevel() or 0) + 1)
  gain:SetMinMaxValues(bar:GetMinMaxValues())
  gain:SetValue(bar:GetValue())
  local light = gain._msufGainLight
  light:ClearAllPoints()
  light:SetAllPoints(bar:GetStatusBarTexture())
  AnchorMaskPastFill(gain._msufGainMask, bar, gain:GetStatusBarTexture())
  gain._msufGainHold:SetDuration(style.hold)
  gain._msufGainFade:SetDuration(style.fade)
  if style.light then
    light:SetVertexColor(style.r, style.g, style.b, style.a)
    light:Show()
  else
    light:Hide()
  end
  if style.band then
    BindBand(gain, bar, frame, side, vertical, style)
    gain._msufGainSweep = gain._msufGainRun
  else
    if gain._msufGainBand then gain._msufGainBand:Hide() end
    gain._msufGainSweep = nil
  end
  return gain
end

-- The ghost sits behind the fill at the newest value; a gliding fill grows
-- into it after a heal and covers it after a loss.
local function BindGhost(bar, frame, texture)
  local ghost = frame.healthGhostBar
  if not ghost then
    ghost = PixelLayoutRegion(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
    ghost:SetAllPoints(bar)
    if ghost.EnableMouse then ghost:EnableMouse(false) end
    ghost:SetStatusBarTexture(WHITE)
    ghost:SetStatusBarColor(GHOST_R, GHOST_G, GHOST_B, GHOST_A)
    Register(frame, ghost:GetStatusBarTexture())
    frame.healthGhostBar = ghost
  end
  if texture and ghost._msufFxTexture ~= texture then
    ghost:SetStatusBarTexture(texture)
    ghost:SetStatusBarColor(GHOST_R, GHOST_G, GHOST_B, GHOST_A)
    ghost._msufFxTexture = texture
  end
  MatchFillAxis(ghost, bar)
  SetLevel(ghost, math.max(0, (bar:GetFrameLevel() or 1) - 1))
  ghost:SetMinMaxValues(bar:GetMinMaxValues())
  ghost:SetValue(bar:GetValue())
  ghost:Show()
  return ghost
end

-- Edge parts sit in one host clipped to the bar; the host carries the fade.
local function EnsureEdge(frame, bar)
  local host = frame.healthEdgeFx
  if host then return host end
  host = PixelLayoutRegion(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
  host:SetAllPoints(bar)
  local clip = host:CreateMaskTexture()
  clip:SetTexture(WHITE)
  clip:SetAllPoints(bar)
  host._msufEdgeClip = clip
  host:Hide()
  frame.healthEdgeFx = host
  return host
end

local function HideHost(group)
  local host = group._msufEdgeHost
  host:Hide()
  host:SetAlpha(1)
end

local function EnsureEdgePart(host, frame, kind)
  local part = host[kind]
  if part then return part end
  local flare = kind == "_msufEdgeFlare"
  part = NewTexture(host, frame, "OVERLAY", 2, flare and FLARE_TEXTURE or CREST_TEXTURE, flare and "ADD" or nil)
  part:AddMaskTexture(host._msufEdgeClip)
  local fade = host:CreateAnimationGroup()
  fade._msufEdgeHost = host
  fade:SetScript("OnFinished", HideHost)
  if flare then
    AlphaStep(fade, 0, 1, 0.04, 1)
    AlphaStep(fade, 1, 0, 0.3, 2)
  else
    AlphaStep(fade, 1, 1, 0.5, 1)
    AlphaStep(fade, 1, 0, 0.12, 2)
  end
  part._msufEdgeFade, part._msufEdgeIsFlare = fade, flare
  host[kind] = part
  return part
end

-- The flare stretches and the crest bulges along the fill axis: one motion
-- group per axis, built the first time a bar of that axis binds the part.
local FLARE_SCALE = { { 0.6, 1.4, 0.34 } }
local CREST_SCALE = { { 1, 1.6, 0.08 }, { 1.6, 0.8, 0.12 }, { 0.8, 1.2, 0.14 }, { 1.2, 1, 0.16 } }
local function EdgeMotion(part, vertical)
  local key = vertical and "_msufEdgeMotionV" or "_msufEdgeMotionH"
  local motion = part[key]
  if motion then return motion end
  motion = part:CreateAnimationGroup()
  for order, step in ipairs(part._msufEdgeIsFlare and FLARE_SCALE or CREST_SCALE) do
    if vertical then ScaleStep(motion, 1, step[1], 1, step[2], step[3], order)
    else ScaleStep(motion, step[1], 1, step[2], 1, step[3], order) end
  end
  part[key] = motion
  return motion
end

local function BindEdge(bar, frame, style, side, vertical)
  local host = EnsureEdge(frame, bar)
  SetLevel(host, (bar:GetFrameLevel() or 0) + 2)
  local live = bar:GetStatusBarTexture()
  local active = style.flare and "_msufEdgeFlare" or "_msufEdgeCrest"
  local other = host[style.flare and "_msufEdgeCrest" or "_msufEdgeFlare"]
  if other then other:Hide() end
  local part = EnsureEdgePart(host, frame, active)
  -- A box across the fill edge: half its length on each side, a little over
  -- the bar's thickness (the host's mask trims that back to the bar).
  local points = GLOW_ANCHORS[side]
  local half, over = style.flare and 10 or 6, style.flare and 6 or 0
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
  if style.flare and part.SetRotation then part:SetRotation(vertical and math.pi / 2 or 0) end
  if style.flare then part:SetVertexColor(1, 0.95, 0.8, 1) end
  part:Show()
  host._msufEdgePart = part
  host._msufEdgeTint = style.splash == true or nil
  return host
end

local function StopEdge(host)
  local part = host._msufEdgePart
  if part then
    part._msufEdgeFade:Stop()
    part._msufEdgeMotion:Stop()
  end
  host:Hide()
  host:SetAlpha(1)
end

local function HideCopyParts(trail)
  local pool = trail._msufLossTrailPool
  for i = 1, pool and #pool or 1 do
    local snapshot = pool and pool[i] or trail
    if snapshot._msufEmberGlow then snapshot._msufEmberGlow:Hide() end
    local sparks = snapshot._msufFxSparks
    for s = 1, sparks and #sparks or 0 do sparks[s]:Hide() end
  end
end

-- A resized bar (edit mode, group reflow) re-aims the parts that travel a
-- distance: the heal band's run and the sinking copies' depth. Fires only on a
-- real size change.
local function OnStyledBarSized(bar)
  local side, vertical = bar._msufFxSide, bar._msufFxVertical
  if not side then return end
  local gain = bar._msufGainFx
  if gain and gain._msufGainSweep then AimBand(gain._msufGainBand, bar, side, vertical) end
  local trail = bar._msufLossTrail
  if trail and bar._msufTrailPlay == PlayDrop then
    local pool = trail._msufLossTrailPool
    for i = 1, pool and #pool or 1 do AimDrop(pool and pool[i] or trail, bar, vertical) end
  end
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
  bar._msufTrailPlay = mode and (loss.sparks and PlaySparks or PLAY[mode]) or nil
  local oldGain = bar._msufGainFx
  local gain = (gainStyle.light or gainStyle.band) and frame and BindGain(bar, frame, gainStyle, side, vertical) or nil
  if oldGain and oldGain ~= gain then StopGain(oldGain) end
  bar._msufGainFx = gain
  local ghost = gainStyle.ghost and frame and BindGhost(bar, frame, fx.texture) or nil
  if not ghost and frame and frame.healthGhostBar then frame.healthGhostBar:Hide() end
  bar._msufGhostBar = ghost
  local edge = (edgeStyle.flare or edgeStyle.splash) and frame and BindEdge(bar, frame, edgeStyle, side, vertical) or nil
  if not edge and frame and frame.healthEdgeFx then StopEdge(frame.healthEdgeFx) end
  bar._msufEdgeFx = edge
  bar._msufGainRead = bar._msufLiveGlide and bar.GetInterpolatedValue or bar.GetValue
  bar._msufFxSide, bar._msufFxVertical = side, vertical
  if (gainStyle.band or mode == "drop") and not bar._msufFxSizeHooked and bar.HookScript then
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
-- restarts. A pool gives each hit its own copy.
local function StartTrail(bar, root, play)
  local snapshot = root
  if root._msufLossTrailPool then
    snapshot = AcquireSnapshot(root)
  elseif root._msufLossAnimating then
    if root._msufEmberPhase ~= 2 then return end
    StopSingleSnapshot(root)
  end
  snapshot:SetValue(bar:GetValue())
  snapshot._msufLossAnimating = true
  snapshot:SetAlpha(1)
  snapshot:Show()
  play(snapshot)
end

-- The heal edge is the value the player sees: a heal during a downward glide
-- starts at the shown edge, so a bar that keeps falling lights nothing.
local function StartGain(bar, gain)
  gain:SetValue(bar._msufGainRead(bar))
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

local function PlayEdge(bar, host)
  local part = host._msufEdgePart
  if host._msufEdgeTint then part:SetVertexColor(bar:GetStatusBarColor()) end
  host:Show()
  local fade, motion = part._msufEdgeFade, part._msufEdgeMotion
  fade:Stop()
  motion:Stop()
  fade:Play()
  motion:Play()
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
local function LossFxSetValue(bar, value, interpolation)
  local native = bar._msufNativeSetValue
  if interpolation ~= SMOOTH then
    native(bar, value)
    ResetParts(bar, value)
    return
  end
  local gain = bar._msufGainFx
  if gain then StartGain(bar, gain) end
  local play = bar._msufTrailPlay
  if play then StartTrail(bar, bar._msufLossTrail, play) end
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
    end
  end
  local gain = bar._msufGainFx
  if gain then gain:SetMinMaxValues(minValue, maxValue) end
  local ghost = bar._msufGhostBar
  if ghost then ghost:SetMinMaxValues(minValue, maxValue) end
end

Common.ResolveHealthChange = ResolveHealthChange
Common.LossFxActive = Active
Common.LossFxBind = Bind
Common.LossFxRelease = Release
Common.LossFxSetValue = LossFxSetValue
Common.LossFxQuietSetValue = LossFxQuietSetValue
Common.LossFxSetMinMaxValues = LossFxSetMinMaxValues
