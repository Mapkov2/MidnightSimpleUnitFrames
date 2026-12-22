local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "UnitFrames/Effects/MSUF_UF_RoundedResources.lua")

-- Rounded and slanted class resources: the segmented class power bar and the
-- alternative mana bar, published as RoundedSurface.ApplyClassPower and
-- RoundedSurface.ApplyAltMana for the ClassPower runtime. Built on the surface
-- layer of MSUF_UF_RoundedSurface.lua, which loads right before this file.
local Kit = MSUF.RoundedSurfaceKit
if type(Kit) ~= "table" then
  error("UnitFrames/Effects/MSUF_UF_RoundedSurface.lua must load before UnitFrames/Effects/MSUF_UF_RoundedResources.lua")
end
local RoundedSurface = MSUF.RoundedSurface
local CreateFrame = CreateFrame
local SLANTED_MASK_PATHS, SLANTED_EDGE_PATHS = Kit.SLANTED_MASK_PATHS, Kit.SLANTED_EDGE_PATHS
local IsCombatLocked, DeferApply, CanCreateRoundedRegion = Kit.IsCombatLocked, Kit.DeferApply, Kit.CanCreateRoundedRegion
local BarsDB, ReadRoundedBool, IsEnabled = Kit.BarsDB, Kit.ReadRoundedBool, Kit.IsEnabled
local UpdateRoundedMediaState, CurrentRoundedMedia = Kit.UpdateRoundedMediaState, Kit.CurrentRoundedMedia
local SlantedBarsEnabled, SlantedPowerBarsEnabled = Kit.SlantedBarsEnabled, Kit.SlantedPowerBarsEnabled
local SlantedScopeEnabled, SlantedDirection = Kit.SlantedScopeEnabled, Kit.SlantedDirection
local ClampEdgeSize, LayoutRoundedEdge, SE_SnapOff = Kit.ClampEdgeSize, Kit.LayoutRoundedEdge, Kit.SE_SnapOff
local ClearMasks, BeginMaskRefresh, EndMaskRefresh = Kit.ClearMasks, Kit.BeginMaskRefresh, Kit.EndMaskRefresh
local MaskTextureWith, SetRoundedEdgeTexture = Kit.MaskTextureWith, Kit.SetRoundedEdgeTexture
local HideRoundedEdgeStack, SetRoundedEdgeStackColor = Kit.HideRoundedEdgeStack, Kit.SetRoundedEdgeStackColor
local ApplyRoundedEdgeStack = Kit.ApplyRoundedEdgeStack

local function RestoreClassPowerOutline(CP, shape)
  if not CP then return end
  CP._msufRoundedOutlineSuppressed = nil
  local host = CP._msufRCPOutlineHost
  local edge = CP._msufRCPOutlineEdge
  if host then host:Hide() end
  HideRoundedEdgeStack(CP, edge, "_msufRCPOutlineEdgeStack")

  local outline = CP._outline
  if outline then
    local bars = BarsDB()
    local thickness = tonumber(bars and bars.classPowerOutline) or 1
    if shape == "BAR" and thickness > 0 then outline:Show() else outline:Hide() end
  end
end

local function EnsureClassPowerRoundedOutline(CP)
  local container = CP and CP.container
  if not container then return nil, nil end
  local host = CP._msufRCPOutlineHost
  if not host then
    if not (CreateFrame and CanCreateRoundedRegion(host)) then return nil, nil end
    host = PixelLayoutRegion(CreateFrame("Frame", nil, CP.druidVisual or container))
    host:SetAllPoints(container)
    if host.EnableMouse then host:EnableMouse(false) end
    CP._msufRCPOutlineHost = host
  end
  local hostLevel = container:GetFrameLevel() + 3
  if CP._msufRCPOutlineHostLevel ~= hostLevel then
    CP._msufRCPOutlineHostLevel = hostLevel
    host:SetFrameLevel(hostLevel)
  end

  local edge = CP._msufRCPOutlineEdge
  if not edge then
    if not CanCreateRoundedRegion(edge) then return host, nil end
    edge = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY", nil, 0), true)
    SE_SnapOff(edge)
    CP._msufRCPOutlineEdge = edge
  end
  return host, edge
end

--- The class resources' shape: "ROUNDED" or "SLANTED" with its mask and edge
--- paths (and the slant direction), or nil while they stay square.
local function ClassResourceShape(masterEnabled)
  local master = masterEnabled
  if master == nil then master = IsEnabled() end
  if master ~= true then return nil end
  if SlantedBarsEnabled() and ReadRoundedBool("slantedClassResources", false) then
    local direction = SlantedDirection("player")
    return "SLANTED", SLANTED_MASK_PATHS[direction], SLANTED_EDGE_PATHS[direction], direction
  end
  if not (ReadRoundedBool("roundedFramesEnabled", false) and ReadRoundedBool("roundedClassResources", false)) then return nil end
  UpdateRoundedMediaState()
  local maskPath, edgePath = CurrentRoundedMedia()
  return "ROUNDED", maskPath, edgePath
end

local function ClassPowerBoundaryRefs(bar)
  if not bar then return nil, nil end
  local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture() or nil
  return fill, bar._bg
end

local MASK_KEY, MASKED_KEY = "_msufRCPMask", "_msufRCPMaskedTextures"
local EMPTY = {}
local LEAD_MASK_KEY, LEAD_MASKED_KEY = "_msufRCPLeadMask", "_msufRCPLeadMaskedTextures"

local function MaskClassPowerBoundary(container, bar, maskPath, anchor, maskKey, maskedKey)
  maskKey, maskedKey, anchor = maskKey or MASK_KEY, maskedKey or MASKED_KEY, anchor or container
  local fill, bg = ClassPowerBoundaryRefs(bar)
  local fillApplied = MaskTextureWith(container, fill, maskKey, maskedKey, anchor, maskPath)
  local bgApplied = MaskTextureWith(container, bg, maskKey, maskedKey, anchor, maskPath)
  return fillApplied == true and bgApplied == true
end

-- Shaped pips (two or more segments) each wear the class resources' shape.
-- Rounded pips take the rounded mask on their own rect. A slanted pip's mask
-- is as wide as the bar and lies against one pip edge, so every pip end gets
-- the bar end's own slant: the row keeps the bar's contour and the gaps run
-- parallel to its ends. `lead` cuts a pip's left edge, `finish` its right
-- edge; leftEnd/rightEnd say whether the bar's own end on that side is cut.
local PIP_CUTS = {
  RIGHT_DOWN = { lead = "LEFT_UP", finish = "RIGHT_DOWN", leftEnd = false, rightEnd = true },
  RIGHT_UP = { lead = "LEFT_DOWN", finish = "RIGHT_UP", leftEnd = false, rightEnd = true },
  LEFT_DOWN = { lead = "LEFT_DOWN", finish = "RIGHT_UP", leftEnd = true, rightEnd = false },
  LEFT_UP = { lead = "LEFT_UP", finish = "RIGHT_DOWN", leftEnd = true, rightEnd = false },
  BOTH_DOWN = { lead = "LEFT_DOWN", finish = "RIGHT_DOWN", leftEnd = true, rightEnd = true },
  BOTH_UP = { lead = "LEFT_UP", finish = "RIGHT_UP", leftEnd = true, rightEnd = true },
}

-- An empty region as wide and high as the bar, laid against one pip edge.
local function PipCutAnchor(bar, key, point, width, height)
  local anchor = bar[key]
  if not anchor then
    if not CanCreateRoundedRegion(anchor) then return nil end
    anchor = bar:CreateTexture(nil, "BACKGROUND")
    anchor:SetPoint(point, bar, point)
    bar[key] = anchor
  end
  anchor:SetSize(width, height)
  return anchor
end

local function MaskShapedPips(CP, count, direction, maskPath, reverse)
  local container, cpBars, cuts = CP.container, CP.bars, direction and PIP_CUTS[direction]
  local width, height = CP.layoutWidth, CP.height
  local applied = true
  for i = 1, count do
    local bar = cpBars[i]
    if not cuts then
      applied = MaskClassPowerBoundary(container, bar, maskPath, bar) and applied
    else
      local leftmost, rightmost = i == (reverse and count or 1), i == (reverse and 1 or count)
      if cuts.rightEnd or not rightmost then
        local anchor = PipCutAnchor(bar, "_msufRCPFinishAnchor", "TOPRIGHT", width, height)
        applied = anchor ~= nil and MaskClassPowerBoundary(container, bar, SLANTED_MASK_PATHS[cuts.finish], anchor)
          and applied
      end
      if cuts.leftEnd or not leftmost then
        local anchor = PipCutAnchor(bar, "_msufRCPLeadAnchor", "TOPLEFT", width, height)
        applied = anchor ~= nil and MaskClassPowerBoundary(container, bar, SLANTED_MASK_PATHS[cuts.lead], anchor,
          LEAD_MASK_KEY, LEAD_MASKED_KEY) and applied
      end
    end
  end
  return applied
end

-- Straight ticks cannot follow a curve or a slant: while the pips are shaped,
-- the shaped gaps separate them and the ticks turn invisible. The layout keeps
-- owning their visibility; only their alpha is ours. The stamp is the number of
-- ticks hidden, so a warm layout costs one compare and new ticks get hidden.
local function SetTicksHidden(CP, hidden)
  local ticks = CP.ticks
  if not ticks then return end
  local stamp = hidden and #ticks or nil
  if CP._msufRCPTicksHidden == stamp then return end
  CP._msufRCPTicksHidden = stamp
  for i = 1, #ticks do
    if ticks[i] then ticks[i]:SetAlpha(hidden and 0 or 1) end
  end
end

local function PipStampMatches(stamp, pips, width, height, reverse)
  return stamp ~= nil and stamp.pips == pips
    and (not pips or stamp.width == width and stamp.height == height and stamp.reverse == reverse)
end

local function StampPips(CP, pips, width, height, reverse)
  local stamp = CP._msufRCPApplyStamp
  stamp.pips, stamp.width, stamp.height, stamp.reverse = pips, width, height, reverse
end

local function ClassPowerRoundedStampMatches(stamp, active, shape, thickness, count, level,
    maskPath, edgePath, bgTex, firstFill, firstBg, lastFill, lastBg)
  if not stamp or stamp.active ~= active or stamp.shape ~= shape or stamp.thickness ~= thickness then
    return false
  end
  if not active then return true end
  return stamp.count == count and stamp.level == level
    and stamp.maskPath == maskPath and stamp.edgePath == edgePath
    and stamp.bgTex == bgTex and stamp.firstFill == firstFill and stamp.firstBg == firstBg
    and stamp.lastFill == lastFill and stamp.lastBg == lastBg
end

local function StampClassPowerRounded(CP, active, shape, thickness, count, level,
    maskPath, edgePath, bgTex, firstFill, firstBg, lastFill, lastBg)
  local stamp = CP._msufRCPApplyStamp
  if not stamp then
    stamp = {}
    CP._msufRCPApplyStamp = stamp
  end
  stamp.active, stamp.shape, stamp.thickness = active, shape, thickness
  stamp.count, stamp.level = count, level
  stamp.maskPath, stamp.edgePath = active and maskPath or nil, active and edgePath or nil
  stamp.bgTex = active and bgTex or nil
  stamp.firstFill, stamp.firstBg = active and firstFill or nil, active and firstBg or nil
  stamp.lastFill, stamp.lastBg = active and lastFill or nil, active and lastBg or nil
end

-- A resource mode can change while all geometry and mask inputs stay
-- identical. Also retry a deferred first mask on the post-combat cache hit.
local function ApplyDivisions(CP, path, direction)
  local layer = MSUF.TextureLayer
  if not (layer and layer.PaintResourceTenths) then return end
  local grid = layer.PaintResourceTenths(CP, direction)
  if grid and path and not MaskTextureWith(CP.container, grid, "_msufRCPMask",
      "_msufRCPMaskedTextures", CP.container, path) then
    grid:Hide()
    grid._axis = nil
  end
end

-- Class resources are segmented StatusBars, not unit-frame bars. Rectangular
-- BAR mode takes the shape: the shared background keeps the bar's contour, and
-- two or more segments become shaped pips (above); a single segment takes the
-- contour on its own. The CIRCLE/DIAMOND/HEX pip shapes stay native. The
-- second result is the class resources' mask path, so callers read it once.
local function ApplyClassPowerRounded(CP, masterEnabled)
  local style, maskPath, edgePath, direction = ClassResourceShape(masterEnabled)
  local container = CP and CP.container
  if not container then return false, maskPath end
  local bars = BarsDB()
  local shape = tostring(bars and bars.classPowerShape or "BAR"):upper()
  if shape ~= "CIRCLE" and shape ~= "DIAMOND" and shape ~= "HEX" then shape = "BAR" end
  local active = style ~= nil and shape == "BAR"
  local thickness = ClampEdgeSize(bars and bars.classPowerOutline, 1, 4)

  local cpBars = CP.bars
  local available = type(cpBars) == "table" and #cpBars or 0
  local count = math.floor((tonumber(CP.currentMax) or 0) + 0.5)
  if count < 1 then count = available > 0 and 1 or 0 end
  if count > available then count = available end
  local first = count > 0 and cpBars[1] or nil
  local last = count > 0 and cpBars[count] or nil
  local firstFill, firstBg = ClassPowerBoundaryRefs(first)
  local lastFill, lastBg = ClassPowerBoundaryRefs(last)
  local level = container.GetFrameLevel and container:GetFrameLevel() or 0
  local width, height = CP.layoutWidth, CP.height
  local pips = active and count >= 2 and width ~= nil and height ~= nil
  local reverse = bars and bars.classPowerFillReverse == true

  if ClassPowerRoundedStampMatches(CP._msufRCPApplyStamp, active, shape, thickness, count, level,
      maskPath, edgePath, CP.bgTex, firstFill, firstBg, lastFill, lastBg)
      and PipStampMatches(CP._msufRCPApplyStamp, pips, width, height, reverse)
      and (not active or CP._msufRoundedClassResourcesActive == true
        and CP._msufRoundedOutlineSuppressed == true) then
    -- CP_Layout owns the legacy rectangular outline and may run independently
    -- of this stamped surface pass. Reassert the rounded ownership invariant
    -- before taking the cache hit so a square outline can never sit on top of
    -- the rounded edge after a later layout refresh.
    if active and CP._outline
        and (type(CP._outline.IsShown) ~= "function" or CP._outline:IsShown()) then
      CP._outline:Hide()
    end
    -- Ticks a larger segment count just built start visible.
    if pips then SetTicksHidden(CP, true) end
    ApplyDivisions(CP, active and maskPath, active and direction)
    return active, maskPath
  end

  if IsCombatLocked() then
    -- A reused bar may now be a pip. Never retain the previous mode's grid.
    local grid = first and first._msufTenths
    if grid and grid._axis then
      grid:Hide()
      grid._axis = nil
    end
    DeferApply()
    return CP._msufRoundedClassResourcesActive == true, maskPath
  end

  if not active then
    ClearMasks(container, MASK_KEY, MASKED_KEY)
    ClearMasks(container, LEAD_MASK_KEY, LEAD_MASKED_KEY)
    SetTicksHidden(CP, false)
    CP._msufRoundedClassResourcesActive = nil
    ApplyDivisions(CP)
    RestoreClassPowerOutline(CP, shape)
    StampClassPowerRounded(CP, false, shape, thickness, count, level)
    StampPips(CP, false)
    return false, maskPath
  end

  BeginMaskRefresh(container, MASKED_KEY)
  BeginMaskRefresh(container, LEAD_MASKED_KEY)
  local masksApplied = MaskTextureWith(container, CP.bgTex, MASK_KEY, MASKED_KEY, container, maskPath) == true
  for region in pairs(CP._msufRCPClips or EMPTY) do
    masksApplied = MaskTextureWith(container, region, MASK_KEY, MASKED_KEY, container, maskPath) == true and masksApplied
  end
  if pips then
    masksApplied = MaskShapedPips(CP, count, direction, maskPath, reverse) and masksApplied
  else
    masksApplied = MaskClassPowerBoundary(container, first, maskPath) and masksApplied
    if last ~= first then masksApplied = MaskClassPowerBoundary(container, last, maskPath) and masksApplied end
  end
  SetTicksHidden(CP, pips)
  ApplyDivisions(CP, maskPath, direction)
  EndMaskRefresh(container, LEAD_MASK_KEY, LEAD_MASKED_KEY)
  EndMaskRefresh(container, MASK_KEY, MASKED_KEY)

  local outlineApplied = thickness <= 0
  if thickness > 0 then
    local host, edge = EnsureClassPowerRoundedOutline(CP)
    if host and edge and ApplyRoundedEdgeStack(CP, host, edge, container, thickness,
        "_msufRCPOutlineEdgeStack", "_msufRCPOutlineMaskedTextures", "OVERLAY", 0, edgePath) then
      SetRoundedEdgeStackColor(CP, edge, "_msufRCPOutlineEdgeStack", 0, 0, 0, 1)
      host:Show()
      outlineApplied = true
    end
  else
    local host = CP._msufRCPOutlineHost
    if host then host:Hide() end
    HideRoundedEdgeStack(CP, CP._msufRCPOutlineEdge, "_msufRCPOutlineEdgeStack")
  end

  CP._msufRoundedClassResourcesActive = true
  CP._msufRoundedOutlineSuppressed = true
  if CP._outline then CP._outline:Hide() end
  if masksApplied and outlineApplied then
    StampClassPowerRounded(CP, true, shape, thickness, count, level,
      maskPath, edgePath, CP.bgTex, firstFill, firstBg, lastFill, lastBg)
    StampPips(CP, pips, width, height, reverse)
  end
  return true, maskPath
end

-- Overlays the class power runtime draws on its bars (the Ironfur hash lines,
-- ClassPower/MSUF_CP_Ironfur.lua) clip to the bar's contour. One built in
-- combat waits for the post-combat pass.
local function ClipClassPowerOverlay(CP, region)
  if not (CP and region) then return end
  local clips = CP._msufRCPClips
  if not clips then
    clips = setmetatable({}, { __mode = "k" })
    CP._msufRCPClips = clips
  end
  if clips[region] then return end
  clips[region] = true
  CP._msufRCPApplyStamp = nil
  if IsCombatLocked() then
    DeferApply()
    return
  end
  ApplyClassPowerRounded(CP)
end

RoundedSurface.ApplyClassPower = ApplyClassPowerRounded
RoundedSurface.ClipClassPowerOverlay = ClipClassPowerOverlay
RoundedSurface.ClassResourceShape = ClassResourceShape

local function SetAltManaBorderEdgesShown(border, shown)
  local edges = border and border._edges
  if edges then
    for i = 1, 4 do
      if shown then edges[i]:Show() else edges[i]:Hide() end
    end
  elseif border and border.SetBackdropBorderColor then
    border:SetBackdropBorderColor(0, 0, 0, shown and 1 or 0)
  end
end

local function ClearAltManaRounded(AM)
  local container = AM and AM.container
  if not container then return end
  ClearMasks(container, "_msufRAMMask", "_msufRAMMaskedTextures")
  local edge = AM._msufRAMOutlineEdge
  if edge and edge._msufRAMActive then
    edge._msufRAMActive = nil
    edge:Hide()
    SetAltManaBorderEdgesShown(AM._border, true)
    AM._border:Show()
  end
end

-- Alternative Mana follows the effective Player power-bar surface.
local function ApplyAltManaRounded(AM, masterEnabled)
  local container = AM and AM.container
  if not container then return false end
  local master = masterEnabled
  if master == nil then master = IsEnabled() end
  local db = MSUF_DB
  local explicit = db and db.player and db.player.frameBarShape
  local selectedSlanted = explicit == "SLANTED" and SlantedScopeEnabled(false)
  local slanted = selectedSlanted and SlantedPowerBarsEnabled()
  local rounded = explicit == "ROUNDED" or ((explicit == nil or explicit == "SLANTED" and not selectedSlanted)
    and ReadRoundedBool("roundedFramesEnabled", false) and ReadRoundedBool("roundedUnitFrames", true))
  local active = master == true and (slanted or (rounded and ReadRoundedBool("roundedPowerBars", true)))
  if IsCombatLocked() then
    DeferApply()
    local edge = AM._msufRAMOutlineEdge
    return edge and edge._msufRAMActive == true or false
  end
  if not active then
    ClearAltManaRounded(AM)
    return false
  end

  if not slanted then UpdateRoundedMediaState() end
  local roundedMaskPath, roundedEdgePath = CurrentRoundedMedia()
  local direction = slanted and SlantedDirection("player")
  local maskPath = direction and SLANTED_MASK_PATHS[direction] or roundedMaskPath
  local edgePath = direction and SLANTED_EDGE_PATHS[direction] or roundedEdgePath
  local bar = AM.bar
  local fill = bar and bar.GetStatusBarTexture and bar:GetStatusBarTexture() or nil
  BeginMaskRefresh(container, "_msufRAMMaskedTextures")
  local bgApplied = MaskTextureWith(container, AM.bgTex, "_msufRAMMask",
    "_msufRAMMaskedTextures", container, maskPath) == true
  local fillApplied = MaskTextureWith(container, fill, "_msufRAMMask",
    "_msufRAMMaskedTextures", container, maskPath) == true
  EndMaskRefresh(container, "_msufRAMMask", "_msufRAMMaskedTextures")

  local border = AM._border
  local edge = AM._msufRAMOutlineEdge
  if bgApplied and fillApplied and border then
    if not edge and CanCreateRoundedRegion(edge) then
      edge = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY", nil, 0), true)
      SE_SnapOff(edge)
      AM._msufRAMOutlineEdge = edge
    end
    if edge then
      SetRoundedEdgeTexture(edge, edgePath)
      if LayoutRoundedEdge(edge, container, 1, 1) then
        if edge._msufRAMActive ~= true then
          edge._msufRAMActive = true
          edge:SetVertexColor(0, 0, 0, 1)
          edge:Show()
          SetAltManaBorderEdgesShown(border, false)
          border:Show()
        end
        return true
      end
    end
  end
  ClearAltManaRounded(AM)
  return false
end

RoundedSurface.ApplyAltMana = ApplyAltManaRounded

-- The Player health bar beside the class resources (ClassPower/MSUF_CP_PlayerHP.lua)
-- takes their shape while it draws as a plain bar (`plain`); its ROUND, CRYSTAL
-- and ORB art stay. `outline` is its outline thickness. Returns true while the
-- shaped outline replaces the square edges, and the shape key PlayerHP stamps.
local PHP_MASK_KEY, PHP_MASKED_KEY = "_msufRPHPMask", "_msufRPHPMaskedTextures"

local function HidePlayerHPOutline(PHP)
  HideRoundedEdgeStack(PHP, PHP._msufRPHPEdge, "_msufRPHPEdgeStack")
  if PHP._msufRPHPHost then PHP._msufRPHPHost:Hide() end
end

local function EnsurePlayerHPOutline(PHP, frame)
  local host, edge = PHP._msufRPHPHost, PHP._msufRPHPEdge
  if not host and CanCreateRoundedRegion(host) then
    host = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    host:SetAllPoints(frame)
    host:EnableMouse(false)
    PHP._msufRPHPHost = host
  end
  if host and not edge and CanCreateRoundedRegion(edge) then
    edge = PixelLayoutRegion(host:CreateTexture(nil, "OVERLAY", nil, 0), true)
    SE_SnapOff(edge)
    PHP._msufRPHPEdge = edge
  end
  return host, edge
end

-- A warm layout with the same inputs keeps what the last full pass drew.
local function PlayerHPStampMatches(stamp, plain, outline, maskPath, level, bg, fill)
  return stamp ~= nil and stamp.plain == plain and stamp.outline == outline and stamp.maskPath == maskPath
    and stamp.level == level and stamp.bg == bg and stamp.fill == fill
end

local function StampPlayerHP(PHP, shaped, plain, outline, maskPath, level, bg, fill)
  local stamp = PHP._msufRPHPStamp
  if not stamp then
    stamp = {}
    PHP._msufRPHPStamp = stamp
  end
  stamp.shaped, stamp.plain, stamp.outline, stamp.maskPath = shaped, plain, outline, maskPath
  stamp.level, stamp.bg, stamp.fill = level, bg, fill
end

local function ApplyPlayerHPShape(PHP, plain, outline)
  local frame, bar = PHP.frame, PHP.bar
  local _, maskPath, edgePath = ClassResourceShape()
  local key = maskPath or false
  local level = frame and frame:GetFrameLevel()
  local fill = bar and bar:GetStatusBarTexture()
  local stamp = PHP._msufRPHPStamp
  if PlayerHPStampMatches(stamp, plain, outline, maskPath, level, PHP.bg, fill) then return stamp.shaped, key end
  local shaped = frame and bar and plain and maskPath
  local locked = shaped and IsCombatLocked()
  if not shaped or locked then
    if frame then ClearMasks(frame, PHP_MASK_KEY, PHP_MASKED_KEY) end
    HidePlayerHPOutline(PHP)
    if locked then
      -- Combat draws square and queues one redraw: the shape pass after combat
      -- (MSUF_UF_RoundedFrames.lua ApplyDeferredSurfaces) refreshes this bar once.
      PHP._msufRPHPStamp, PHP._msufRPHPPending = nil, true
      DeferApply()
    else
      PHP._msufRPHPPending = nil
      StampPlayerHP(PHP, false, plain, outline, maskPath, level, PHP.bg, fill)
    end
    return false, key
  end
  PHP._msufRPHPPending = nil
  BeginMaskRefresh(frame, PHP_MASKED_KEY)
  local applied = MaskTextureWith(frame, PHP.bg, PHP_MASK_KEY, PHP_MASKED_KEY, frame, maskPath) == true
  applied = MaskTextureWith(frame, fill, PHP_MASK_KEY, PHP_MASKED_KEY, frame, maskPath) == true and applied
  EndMaskRefresh(frame, PHP_MASK_KEY, PHP_MASKED_KEY)
  local host, edge = nil, nil
  if outline > 0 then host, edge = EnsurePlayerHPOutline(PHP, frame) end
  if host and edge and ApplyRoundedEdgeStack(PHP, host, edge, frame, outline,
      "_msufRPHPEdgeStack", "_msufRPHPEdgeMasked", "OVERLAY", 0, edgePath) then
    host:SetFrameLevel(level + 2)
    SetRoundedEdgeStackColor(PHP, edge, "_msufRPHPEdgeStack", 0, 0, 0, 1)
    host:Show()
  else
    applied = applied and outline <= 0
    HidePlayerHPOutline(PHP)
  end
  if applied then StampPlayerHP(PHP, true, plain, outline, maskPath, level, PHP.bg, fill) else PHP._msufRPHPStamp = nil end
  return true, key
end

RoundedSurface.ApplyPlayerHP = ApplyPlayerHPShape

