-- UF border element: applies border, outline, and dispel visuals from compiled specs.
-- Live updates must avoid secret payload comparisons and keep expensive scans outside hotpaths.
local _, MSUF = ...
local PreparePixelLayoutLeaf = MSUF.Util.PreparePixelLayoutLeaf
local ExportPublic = MSUF.ExportPublic
local PublicGlobals = MSUF.PublicGlobals
local MODERN_OUTLINE = MSUF.Client.IsRetail == true
local SetRoundLayout = MSUF.Require("MSUF_SetRoundLayoutToNearestPixel", "MSUF_UF_Elements_Borders.lua")
local GetPhysicalScreenSize, GetScreenHeight = GetPhysicalScreenSize, GetScreenHeight
local InCombat = MSUF.Util.InCombat
local IS_CLASSIC = MSUF.Client.IsClassic == true

local Visuals = MSUF.UFVisuals or {}
local UF = Visuals.UF or MSUF.UF
local Layers = UF and UF.Layers or {}

-- Unitframe border overlay element.
-- Owns highlight, aggro, purge/dispel, and boss-target border layers for unitframes. Runtime
-- updates are event-driven and secret-safe; page code only changes DB/style inputs.
local CreateFrame = Visuals.CreateFrame or CreateFrame
local UnitIsUnit = Visuals.UnitIsUnit or UnitIsUnit
local UnitThreatSituation = Visuals.UnitThreatSituation or UnitThreatSituation
local tonumber = Visuals.tonumber or tonumber
local tostring = Visuals.tostring or tostring
local type = Visuals.type or type
local IsNil = Visuals.IsNil
local NotSecretValue = Visuals.NotSecretValue
local IsSecretValue = issecretvalue
local floor, max = math.floor, math.max
local EMPTY_EVENTS = Visuals.EMPTY_EVENTS or {}
local BORDER_THREAT_EVENTS = Visuals.BORDER_THREAT_EVENTS or { "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE" }
local GROUP_THREAT_EVENTS = UF.Metadata.GroupThreatEvents
local GROUP_THREAT_EVENT = UF.Metadata.GroupThreatEvent
local CLASS_COLOR_EVENT = "UNIT_NAME_UPDATE"
local CLASS_COLOR_EVENTS = { CLASS_COLOR_EVENT }
local CLASS_COLOR_THREAT_EVENTS = { CLASS_COLOR_EVENT, unpack(BORDER_THREAT_EVENTS) }
local GROUP_CLASS_COLOR_THREAT_EVENTS = { CLASS_COLOR_EVENT, unpack(GROUP_THREAT_EVENTS) }
local ClassColors = MSUF.UFBarTextCommon
local ReadUnitIsPlayerCached = UF.ReadUnitIsPlayerCached
local TARGET_CHANGE_EVENTS = { "PLAYER_TARGET_CHANGED" }
local SetShown = Visuals.SetShown
local ResolveGroupAggroThreat = Visuals.ResolveGroupAggroThreat
local BorderStyles = MSUF.BorderStyles or MSUF.Require("MSUF_BorderStyles", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Borders.lua")
local SetRegionPhysicalScreenRect = MSUF.Require("MSUF_SetRegionPhysicalScreenRect", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Borders.lua")

local Borders = {}
local BossIndicator = MSUF.BossTargetIndicator
local IsAggroBorderUnit
local IsBossUnit
local roundedVisualCallback
local UnitExists = UnitExists
local bossPresenceFrames = {}
local bossPresenceDriver
local multipleBossesPresent = false
local BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }

local function ReadMultipleBossesPresent()
  if not UnitExists then return false end
  local count = 0
  for i = 1, #BOSS_UNITS do
    local exists = UnitExists(BOSS_UNITS[i])
    -- Do not use UnitExistsSafe here: its conservative unknown=true fallback
    -- keeps frames alive, but cannot establish a confirmed count.
    if not IsSecretValue(exists) and (exists == true or exists == 1) then
      count = count + 1
      if count == 2 then return true end
    end
  end
  return false
end

local function RefreshBossPresence(_, event, unit)
  if event == "UNIT_TARGETABLE_CHANGED" and (IsSecretValue(unit) or not IsBossUnit(unit)) then return end
  local multiple = ReadMultipleBossesPresent()
  if multiple == multipleBossesPresent then return end
  multipleBossesPresent = multiple
  for frame in pairs(bossPresenceFrames) do
    Borders.Update(frame, "MSUF_BOSS_PRESENCE")
  end
end

local function ConfigureBossPresence(frame, cfg)
  local enabled = cfg and cfg.bossTarget == true and cfg.bossTargetMultipleOnly == true
    and IsBossUnit(frame.MSUFUnitKey)
  if enabled then
    local wasEmpty = next(bossPresenceFrames) == nil
    bossPresenceFrames[frame] = true
    if not bossPresenceDriver then
      bossPresenceDriver = CreateFrame("Frame")
      bossPresenceDriver:SetScript("OnEvent", RefreshBossPresence)
    end
    if wasEmpty then
      bossPresenceDriver:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
      bossPresenceDriver:RegisterEvent("PLAYER_ENTERING_WORLD")
      bossPresenceDriver:RegisterEvent("UNIT_TARGETABLE_CHANGED")
    end
    RefreshBossPresence()
  elseif bossPresenceFrames[frame] then
    bossPresenceFrames[frame] = nil
    if not next(bossPresenceFrames) then
      bossPresenceDriver:UnregisterAllEvents()
      multipleBossesPresent = false
    end
  end
end

function UF.SetRoundedBorderVisualCallback(callback)
  roundedVisualCallback = type(callback) == "function" and callback or nil
end

function Borders.GetEvents(frame, spec)
  local cfg = spec and spec.border
  if not cfg then
    return EMPTY_EVENTS
  end
  local classColor = frame._msufBorderRuntimeClassColor == true
  if cfg.aggro == true and IsAggroBorderUnit(frame) then
    if spec.scope == "group" then
      return classColor and GROUP_CLASS_COLOR_THREAT_EVENTS or GROUP_THREAT_EVENTS
    end
    return classColor and CLASS_COLOR_THREAT_EVENTS or BORDER_THREAT_EVENTS
  end
  return classColor and CLASS_COLOR_EVENTS or EMPTY_EVENTS
end

function Borders.GetUnitlessEvents(frame, spec)
  local cfg = spec and spec.border
  local unit = frame and frame.MSUFUnitKey
  -- The player-frame aggro query compares player against the current target.
  -- A target swap can therefore change the answer without producing a threat
  -- event for player; seed it explicitly from the target lifecycle event.
  if cfg and cfg.aggro == true and unit == "player" then
    return TARGET_CHANGE_EVENTS
  end
  if cfg and cfg.bossTarget == true and IsBossUnit(unit) then
    return TARGET_CHANGE_EVENTS
  end
  return EMPTY_EVENTS
end

local EDGE_KEYS = { "top", "bottom", "left", "right" }
local DEFAULT_HIGHLIGHT_PRIORITY = { "dispel", "aggro", "purge", "bossTarget" }
local BORDER_LEVEL_NORMAL = Layers.FRAME_BORDER_NORMAL_OFFSET or 35
local BORDER_LEVEL_DEFAULT = Layers.FRAME_BORDER_DEFAULT_OFFSET or 40
local BORDER_LEVEL_OVER_NATIVE_DISPEL = Layers.FRAME_BORDER_OVER_NATIVE_DISPEL_OFFSET or 50

local function EnsureBorderOverlay(parent)
  local overlay = parent.MSUFBorderOverlay
  if not overlay then
    -- The carrier needs the fractional offset that cancels the owner's screen phase.
    overlay = PreparePixelLayoutLeaf(CreateFrame("Frame", nil, parent._msufHealthVisualRoot or parent), MODERN_OUTLINE)
    if MODERN_OUTLINE then SetRoundLayout(overlay, false) end
    overlay:SetAllPoints(parent)
    overlay:EnableMouse(false)
    parent.MSUFBorderOverlay = overlay
  end
  if parent.GetFrameLevel and overlay.SetFrameLevel then
    local level = (parent:GetFrameLevel() or 1) + (parent._msufBorderLevelOffset or BORDER_LEVEL_DEFAULT)
    if overlay._msufBorderLevel ~= level then
      overlay:SetFrameLevel(level)
      overlay._msufBorderLevel = level
    end
  end
  return overlay
end

local function SetBorderOverlayStrata(frame, overlay, strata)
  if not (frame and overlay and overlay.SetFrameStrata) then return end
  -- Outlines participate in the same 0..30 order as every other element;
  -- retained legacy strata values are no longer allowed to jump that order.
  strata = frame.GetFrameStrata and frame:GetFrameStrata() or nil
  if IsSecretValue(strata) or strata == nil or strata == "" then return end
  local cachedStrata = overlay._msufBorderStrata
  local currentStrata
  if overlay.GetFrameStrata then currentStrata = overlay:GetFrameStrata() end
  if IsSecretValue(cachedStrata) or IsSecretValue(currentStrata) or cachedStrata ~= strata or currentStrata ~= strata then
    if IsSecretValue(currentStrata) or currentStrata ~= strata then
      overlay:SetFrameStrata(strata)
    end
    overlay._msufBorderStrata = strata
  end
end

-- Group frames seat the outline in the shared foreground band so its Layer is
-- relational to text and icons; unit frames keep the legacy band. Cold path.
local BorderLevelOffset = Layers.BorderOffset

local function SetBorderOverlayLevel(frame, offset, strata, layer)
  if not frame then return end
  -- `layer` is clamped by the cold config compiler. Runtime event updates only
  -- add the already-compiled value and never touch SavedVariables.
  offset = BorderLevelOffset(frame, offset or BORDER_LEVEL_DEFAULT, layer or 0)
  if frame._msufBorderLevelOffset ~= offset then
    frame._msufBorderLevelOffset = offset
    if frame.MSUFBorderOverlay then
      frame.MSUFBorderOverlay._msufBorderLevel = nil
    end
  end
  SetBorderOverlayStrata(frame, EnsureBorderOverlay(frame), strata)
end

local function EnsureEdge(parent, overlay, key)
  parent.MSUFBorderEdges = parent.MSUFBorderEdges or {}
  local edge = parent.MSUFBorderEdges[key]
  if edge and edge.GetParent and edge:GetParent() ~= overlay then
    edge:Hide()
    edge = nil
    parent.MSUFBorderEdges[key] = nil
  end
  if edge then
    return edge
  end
  edge = PreparePixelLayoutLeaf(overlay:CreateTexture(nil, "OVERLAY"), MODERN_OUTLINE)
  if MODERN_OUTLINE then SetRoundLayout(edge, false) end
  edge:SetColorTexture(0, 0, 0, 1)
  -- A rebuilt edge starts as a plain color texture; drop the applied-texture
  -- cache so the next SetBorder pass restores the configured outline texture.
  parent._msufBorderTexPath = nil
  -- Rounded Frames owns the visible border once this flag is set. Boss frames
  -- can rebuild their physical-pixel edges after that handoff; newly-created
  -- textures are shown by default, so suppress them at the creation boundary
  -- instead of relying on a later highlight event to hide the square border.
  if parent._msufRUFModernBorderSuppressed == true then edge:Hide() end
  parent.MSUFBorderEdges[key] = edge
  return edge
end

local function SetPhysicalEdgeRect(region, owner, left, bottom, right, top)
  return SetRegionPhysicalScreenRect(region, left, bottom, right, top, owner)
end

local function EnsureTexturedBorderPieces(frame, texture)
  if not frame then return nil end
  local pieces = frame.MSUFBorderTexturePieces
  if not pieces then
    pieces = BorderStyles.Create(EnsureBorderOverlay(frame), "OVERLAY", 0, texture, MODERN_OUTLINE)
    frame.MSUFBorderTexturePieces = pieces
    if pieces then BorderStyles.Hide(pieces) end
  elseif texture and frame._msufBorderPiecesTexture ~= texture then
    BorderStyles.SetTexture(pieces, texture)
  end
  if pieces and texture then frame._msufBorderPiecesTexture = texture end
  return pieces
end

local function LayoutPhysicalBossBorder(frame, overlay, thickness)
  if not (frame and frame._msufBossPhysicalGeometryApplied == true) then return false end
  local left = frame._msufBossPhysicalLeft
  local bottom = frame._msufBossPhysicalBottom
  local right = frame._msufBossPhysicalRight
  local top = frame._msufBossPhysicalTop
  local pixel = frame._msufBossPhysicalPixel
  if type(left) ~= "number" or type(bottom) ~= "number"
    or type(right) ~= "number" or type(top) ~= "number"
    or type(pixel) ~= "number" or pixel <= 0
  then
    return false
  end

  -- Every other frame draws the configured thickness in unitframe units, so it
  -- grows with the frame's effective scale. Convert the setting into that same
  -- on-screen size first and only then snap it to whole physical pixels;
  -- treating it as a raw pixel count made the boss outline visibly thinner than
  -- target/focus/group at any UI scale other than the pixel-perfect one.
  local scale = (frame.GetEffectiveScale and frame:GetEffectiveScale()) or 1
  if type(scale) ~= "number" or scale <= 0 then scale = 1 end
  local pixelCount = math.floor(((tonumber(thickness) or 1) * scale) / pixel + 0.5)
  if pixelCount < 1 then pixelCount = 1 end
  local edgeSize = pixel * pixelCount
  local edges = frame.MSUFBorderEdges
  if frame._msufBorderPhysicalLayout == true
    and frame._msufBorderPhysicalLeft == left
    and frame._msufBorderPhysicalBottom == bottom
    and frame._msufBorderPhysicalRight == right
    and frame._msufBorderPhysicalTop == top
    and frame._msufBorderPhysicalEdgeSize == edgeSize
    and edges and edges.top and edges.bottom and edges.left and edges.right
  then
    return true
  end

  local topEdge = EnsureEdge(frame, overlay, "top")
  local bottomEdge = EnsureEdge(frame, overlay, "bottom")
  local leftEdge = EnsureEdge(frame, overlay, "left")
  local rightEdge = EnsureEdge(frame, overlay, "right")
  if frame._msufRUFModernBorderSuppressed == true then
    topEdge:Hide()
    bottomEdge:Hide()
    leftEdge:Hide()
    rightEdge:Hide()
  end
  if not SetPhysicalEdgeRect(topEdge, frame, left - edgeSize, top, right + edgeSize, top + edgeSize)
    or not SetPhysicalEdgeRect(bottomEdge, frame, left - edgeSize, bottom - edgeSize, right + edgeSize, bottom)
    or not SetPhysicalEdgeRect(leftEdge, frame, left - edgeSize, bottom, left, top)
    or not SetPhysicalEdgeRect(rightEdge, frame, right, bottom, right + edgeSize, top)
  then
    return false
  end

  frame._msufBorderThickness = thickness
  frame._msufBorderLayoutReady = true
  frame._msufBorderPhysicalLayout = true
  frame._msufBorderPhysicalLeft = left
  frame._msufBorderPhysicalBottom = bottom
  frame._msufBorderPhysicalRight = right
  frame._msufBorderPhysicalTop = top
  frame._msufBorderPhysicalEdgeSize = edgeSize
  return true
end

local function LayoutBorder(frame, thickness)
  local overlay = frame.MSUFBorderOverlay or EnsureBorderOverlay(frame)
  thickness = tonumber(thickness) or 1
  if thickness < 1 then
    thickness = 1
  end
  if not MODERN_OUTLINE and LayoutPhysicalBossBorder(frame, overlay, thickness) then
    return
  end
  local edges = frame.MSUFBorderEdges
  if frame._msufBorderThickness == thickness
    and frame._msufBorderLayoutReady == true
    and frame._msufBorderPhysicalLayout ~= true
    and edges and edges.top and edges.bottom and edges.left and edges.right then
    return
  end
  local top = EnsureEdge(frame, overlay, "top")
  local bottom = EnsureEdge(frame, overlay, "bottom")
  local left = EnsureEdge(frame, overlay, "left")
  local right = EnsureEdge(frame, overlay, "right")
  top:ClearAllPoints()
  bottom:ClearAllPoints()
  left:ClearAllPoints()
  right:ClearAllPoints()
  if MODERN_OUTLINE then
    -- Both directions use the same positive, whole-pixel band. The carrier
    -- absorbs the fractional screen phase without moving the unit button.
    local band = overlay._msufBorderBands and overlay._msufBorderBands[thickness] or thickness
    top:SetPoint("TOPLEFT", overlay, "TOPLEFT", -band, band)
    top:SetPoint("BOTTOMRIGHT", overlay, "TOPRIGHT", band, 0)
    bottom:SetPoint("TOPLEFT", overlay, "BOTTOMLEFT", -band, 0)
    bottom:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", band, -band)
    left:SetPoint("TOPLEFT", overlay, "TOPLEFT", -band, 0)
    left:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMLEFT", 0, 0)
    right:SetPoint("TOPLEFT", overlay, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", overlay, "BOTTOMRIGHT", band, 0)
  else
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", -thickness, thickness)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", thickness, thickness)
    top:SetHeight(thickness)
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -thickness, -thickness)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", thickness, -thickness)
    bottom:SetHeight(thickness)
    left:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT", 0, 0)
    left:SetWidth(thickness)
    right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT", 0, 0)
    right:SetWidth(thickness)
  end
  frame._msufBorderThickness = thickness
  frame._msufBorderLayoutReady = true
  frame._msufBorderPhysicalLayout = nil
end

-- Called by placement/scale owners after layout. Threat, health, aura and
-- sample animation painters never read screen coordinates.
local function PixelBand(size, step, zoom)
  if not step then return size end
  local pixels = math.max(1, math.floor(size / (step * zoom) + 0.5))
  return math.max(1, math.floor(pixels * zoom + 0.5)) * step
end

local function NotifyCastbarOutline(frame)
  if not frame or frame._msufPreviewScene then return end
  local unit = frame.MSUFUnitKey
  if unit ~= "player" and unit ~= "target" and unit ~= "focus" then return end
  local anchors = MSUF.Castbars and MSUF.Castbars.Anchors
  if anchors and anchors.OnUnitframeOutlineChanged then anchors.OnUnitframeOutlineChanged(frame) end
end

local function UpdateBandSizes(frame, overlay, step)
  local cfg = frame.MSUFSpec and frame.MSUFSpec.border
  local normal = math.max(1, tonumber(cfg and cfg.thickness) or 1)
  local highlight = math.max(1, tonumber(cfg and cfg.highlightThickness) or 3)
  local zoom = frame._msufBorderPreviewZoom or 1
  local textureKey = cfg and cfg.textureMode == BorderStyles.FRAME_BORDER and cfg.textureKey
  local inside = cfg and cfg.textureInside == true
  if overlay._msufBorderPixel == step and overlay._msufBorderNormal == normal and overlay._msufBorderZoom == zoom
    and overlay._msufBorderHighlight == highlight and overlay._msufBorderMedia == textureKey
    and overlay._msufBorderInside == inside then return end
  local bands = overlay._msufBorderBands or {}
  local oldOutset = overlay._msufNormalOutset
  local normalOutset = normal
  wipe(bands)
  bands[1], bands[normal], bands[highlight] = PixelBand(1, step, zoom), PixelBand(normal, step, zoom), PixelBand(highlight, step, zoom)
  if textureKey then
    local normalEdge = BorderStyles.EdgeSize(textureKey, normal)
    local highlightEdge = BorderStyles.EdgeSize(textureKey, highlight)
    bands[normalEdge], bands[highlightEdge] = PixelBand(normalEdge, step, zoom), PixelBand(highlightEdge, step, zoom)
    normalOutset = inside and 0 or normalEdge * 0.5
    if not inside then
      bands[normalOutset] = PixelBand(normalOutset, step, zoom)
      bands[highlightEdge * 0.5] = PixelBand(highlightEdge * 0.5, step, zoom)
    end
  end
  overlay._msufBorderZoom, overlay._msufBorderMedia, overlay._msufBorderInside = zoom, textureKey, inside
  overlay._msufBorderBands = bands
  overlay._msufNormalOutset = normalOutset == 0 and 0 or bands[normalOutset]
  overlay._msufRuntimeNormalOutset = normalOutset > 0 and step and zoom ~= 1 and PixelBand(normalOutset, step * zoom, 1)
    or overlay._msufNormalOutset
  if oldOutset and oldOutset ~= overlay._msufNormalOutset then NotifyCastbarOutline(frame) end
  overlay._msufBorderPixel, overlay._msufBorderNormal, overlay._msufBorderHighlight = step, normal, highlight
  frame._msufBorderLayoutReady = nil
  if frame._msufBorderThickness then LayoutBorder(frame, frame._msufBorderThickness) end
  if textureKey and frame._msufBorderAppliedEdge and frame.MSUFBorderTexturePieces then
    local edge = frame._msufBorderAppliedEdge
    local out = frame._msufBorderAppliedInside and 0 or edge * 0.5
    local snappedEdge = frame._msufBorderAppliedInside and PixelBand(edge, step, zoom) or nil
    BorderStyles.AnchorFramePieces(frame.MSUFBorderTexturePieces, overlay, edge, out, snappedEdge)
  end
end

local function PixelOffset(coord, step)
  return math.floor(coord / step + 0.5) * step - coord
end

local function PublicRect(region)
  local x, y, w, h = region:GetRect()
  if IsSecretValue(x) or IsSecretValue(y) or IsSecretValue(w) or IsSecretValue(h) then return end
  if x and y and w and h and w > 0 and h > 0 then return x, y, w, h end
end

local function BossPaintedRect(frame, scale)
  -- Boss/Arena HP and embedded power are placed individually by the factory.
  -- Read the resulting bar edges, including any native rounding of its offsets.
  local hp = frame.hpBar
  local l, b, w, h = PublicRect(hp)
  local s = hp:GetEffectiveScale()
  if not l or IsSecretValue(s) or not s or s <= 0 then return end
  s = s / scale
  local bottom = b * s
  local power = frame.MSUFSpec and frame.MSUFSpec.power
  if power and power.enabled and not power.detached and power.embed ~= false
    and not frame._msufPowerResourceMissing and frame.targetPowerBar then
    local pl, pb = PublicRect(frame.targetPowerBar)
    local ps = frame.targetPowerBar:GetEffectiveScale()
    if not pl or IsSecretValue(ps) or not ps or ps <= 0 then return end
    bottom = pb * ps / scale
  end
  return l * s, bottom, (l + w) * s, (b + h) * s
end

-- GetRect and GetScreenHeight share the UI coordinate space. Convert its
-- full height to pixels only when laying out the border, including scaled windows.
local function ScreenPixelSize()
  if not GetPhysicalScreenSize or not UIParent then return end
  local _, height = GetPhysicalScreenSize()
  if IsSecretValue(height) or type(height) ~= "number" or height <= 0 then return end
  local rootScale = UIParent:GetEffectiveScale()
  if IsSecretValue(rootScale) or not rootScale or rootScale <= 0 then return end
  local logicalHeight = GetScreenHeight and GetScreenHeight()
  if IsSecretValue(logicalHeight) or type(logicalHeight) ~= "number" or logicalHeight <= 0 then return 768 / height end
  local rootHeight = UIParent:GetHeight()
  if IsSecretValue(rootHeight) or not rootHeight or math.abs(rootHeight - logicalHeight) > 0.01 then
    -- UIParent can be inset for a display notch or a debugging bar. Its
    -- reduced viewport must never change the scale of an existing profile.
    return 768 / height
  end
  local screenUnits = logicalHeight * rootScale
  if math.abs(screenUnits - 768) < 0.01 then screenUnits = 768 end
  return screenUnits / height
end

-- Optional host service for attached Suite bars. Scale-1 UI units per pixel.
if MODERN_OUTLINE then UF.GetScreenPixelSize = ScreenPixelSize end

local function BorderNormalEnabled(cfg)
  return cfg and cfg.enabled == true and (tonumber(cfg.thickness) or 0) > 0
end

-- Consumers watch this stable rectangle. Health, threat and transient highlights
-- never change it. Only owners with a docked element need the extra frame.
local function SyncNormalBounds(frame, step, width, height, left, bottom, right, top, runtimeOutset, scale)
  local bounds = frame.MSUFNormalOutlineBounds
  if not bounds then return end
  if bounds.pixelSize == step and bounds.effectiveScale == scale and bounds.frameWidth == width and bounds.frameHeight == height
    and bounds.leftOffset == left and bounds.bottomOffset == bottom
    and bounds.rightOffset == right and bounds.topOffset == top and bounds.runtimeOutset == runtimeOutset then return end
  bounds.revision = (bounds.revision or 0) + 1
  bounds.pixelSize, bounds.frameWidth, bounds.frameHeight = step, width, height
  bounds.runtimeOutset, bounds.effectiveScale = runtimeOutset, scale
  bounds.leftOffset, bounds.bottomOffset = left, bottom
  bounds.rightOffset, bounds.topOffset = right, top
  bounds:ClearAllPoints()
  if step then
    bounds:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", left, bottom)
    bounds:SetPoint("TOPRIGHT", frame, "TOPRIGHT", right, top)
  else
    bounds:SetAllPoints(frame)
  end
  local auras = MSUF.MSUF_Auras3
  if auras and auras.RefreshOutlineLaneAnchors then auras.RefreshOutlineLaneAnchors(frame) end
end

-- Reuse the outline's snapped inner rectangle for ordinary unit bars and
-- group previews. Live secure group children paint on their own native rect.
local function SyncBarLayout(frame, overlay)
  local spec = frame.MSUFSpec
  if not (spec and spec.scope == "group") and UF.Factory.IsBossFrame(frame) then return end
  if overlay and (not spec or (spec.scope == "group" or frame._msufIsGroupFrameShell) and not frame._msufGFPreviewScene
    or frame._msufRUFModernBorderSuppressed or not Borders.IsEnabled(frame, spec)) then
    overlay = nil
  end
  if not UF.elements.Health.SetLayoutAnchor(frame, overlay) then return end
  local power = spec and spec.power
  if frame.targetPowerBar and power and not power.detached then
    UF.elements.Power.LayoutInline(frame, frame.targetPowerBar, power, tonumber(power.height) or 3)
  end
  -- Snap changes can happen without a spec commit (e.g. moving the frame).
  if frame._msufArtPath and frame.MSUFUnitKey then
    UF.Surface.OnVisualChanged(frame, "barAnchor")
  end
end

local function RememberScreenFallback(frame, left, bottom, width, height, step, disabled)
  frame._msufFallbackOutlineX, frame._msufFallbackOutlineY = left, bottom
  frame._msufFallbackOutlineW, frame._msufFallbackOutlineH = width, height
  frame._msufFallbackOutlineStep = step
  frame._msufFallbackOutlineSpec = frame.MSUFSpec
  frame._msufFallbackOutlineSuppressed = frame._msufRUFModernBorderSuppressed
  frame._msufFallbackOutlinePowerMissing = frame._msufPowerResourceMissing
  frame._msufFallbackOutlineDisabled = disabled
end

function Borders.RefreshPixelGeometry(frame, disabled, viewportPixel, fallbackScale, deferBarLayout)
  local overlay = frame.MSUFBorderOverlay
  if not MODERN_OUTLINE or not (overlay or frame.MSUFNormalOutlineBounds) or InCombat() then return end
  local scale, step, pixel
  if fallbackScale and viewportPixel then
    scale, step, pixel = fallbackScale, viewportPixel / fallbackScale, viewportPixel
  else
    scale = fallbackScale or frame:GetEffectiveScale()
    if not IsSecretValue(scale) and type(scale) == "number" and scale > 0 and GetPhysicalScreenSize then
      pixel = viewportPixel or ScreenPixelSize()
      if pixel then step = pixel / scale end
    end
  end
  local liveGroup = frame._msufIsGroupFrameShell and not frame._msufGFPreviewScene
  -- Secure group children always paint on their native rectangle. Read it only
  -- when a docked aura or castbar actually consumes the physical bounds.
  if liveGroup and not frame.MSUFNormalOutlineBounds then
    if overlay then
      UpdateBandSizes(frame, overlay, step)
      overlay._msufGroupPixel = pixel
      overlay._msufGroupScale = not IsSecretValue(scale) and scale or nil
      if overlay._msufBorderLeft ~= nil then
        overlay:ClearAllPoints()
        overlay:SetAllPoints(frame)
        overlay._msufBorderLeft = nil
      end
    end
    return
  end
  local left, bottom, width, height = PublicRect(frame)
  if fallbackScale and step and left and frame._msufFallbackOutlineStep == step
    and frame._msufFallbackOutlineX == left and frame._msufFallbackOutlineY == bottom
    and frame._msufFallbackOutlineW == width and frame._msufFallbackOutlineH == height
    and frame._msufFallbackOutlineSpec == frame.MSUFSpec
    and frame._msufFallbackOutlineSuppressed == frame._msufRUFModernBorderSuppressed
    and frame._msufFallbackOutlinePowerMissing == frame._msufPowerResourceMissing
    and frame._msufFallbackOutlineDisabled == disabled then return end
  if overlay then UpdateBandSizes(frame, overlay, step) end
  if not step or not left then
    frame._msufFallbackOutlineX = nil
    if not deferBarLayout then SyncBarLayout(frame) end
    SyncNormalBounds(frame)
    if overlay and overlay._msufBorderLeft ~= nil then
      overlay:ClearAllPoints()
      overlay:SetAllPoints(frame)
      overlay._msufBorderLeft = nil
    end
    if deferBarLayout then return false end
    return
  end
  local right, top = left + width, bottom + height
  -- A live secure header can recenter or reflow its child in lockdown.
  -- Keep the painted bar and whole-pixel bands on the same native anchors.
  local x, y, dx, dy = 0, 0, 0, 0
  if not liveGroup then
    x, y = PixelOffset(left, step), PixelOffset(bottom, step)
    dx, dy = PixelOffset(right, step), PixelOffset(top, step)
  end
  if not liveGroup and frame._msufBossPhysicalGeometryApplied then
    local l, b, r, t = BossPaintedRect(frame, scale)
    if l then
      x, y = l - left + PixelOffset(l, step), b - bottom + PixelOffset(b, step)
      dx, dy = r - right + PixelOffset(r, step), t - top + PixelOffset(t, step)
    else
      -- Bars without a resolved rect still follow the factory's rounded size.
      dx, dy = x + PixelOffset(width, step), y + PixelOffset(height, step)
    end
  end
  if frame.MSUFNormalOutlineBounds then
    local cfg = frame.MSUFSpec and frame.MSUFSpec.border
    local band, runtimeBand = 0, 0
    if overlay and disabled ~= true and not frame._msufRUFModernBorderSuppressed and BorderNormalEnabled(cfg) and cfg.a ~= 0 then
      band = overlay._msufNormalOutset or 0
      runtimeBand = overlay._msufRuntimeNormalOutset or band
    end
    SyncNormalBounds(frame, step, width, height, x - band, y - band, dx + band, dy + band, runtimeBand, scale)
  end
  if overlay and (overlay._msufBorderLeft ~= x or overlay._msufBorderBottom ~= y
    or overlay._msufBorderRight ~= dx or overlay._msufBorderTop ~= dy) then
    overlay:ClearAllPoints()
    overlay:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", x, y)
    overlay:SetPoint("TOPRIGHT", frame, "TOPRIGHT", dx, dy)
    overlay._msufBorderLeft, overlay._msufBorderBottom = x, y
    overlay._msufBorderRight, overlay._msufBorderTop = dx, dy
  end
  if overlay and not deferBarLayout then SyncBarLayout(frame, disabled ~= true and overlay or nil) end
  if frame._msufLoadedFromScreenCache then
    RememberScreenFallback(frame, left, bottom, width, height, step, disabled)
  else
    frame._msufFallbackOutlineX = nil
  end
  if deferBarLayout then return (disabled ~= true and overlay) or false end
end

-- Live group outlines follow the secure header through native anchors. A roster
-- reflow needs fresh numerical bounds only for consumers, or a new scale/pixel size.
Borders.ScreenPixelSize = ScreenPixelSize
function Borders.RefreshMovedGroup(frame, _, _, pixel)
  local overlay = frame.MSUFBorderOverlay
  if not frame.MSUFNormalOutlineBounds then
    if not overlay then return end
    local scale = frame:GetEffectiveScale()
    if not IsSecretValue(scale) and overlay._msufGroupScale == scale and overlay._msufGroupPixel == pixel then return end
  end
  Borders.RefreshPixelGeometry(frame, nil, pixel)
end

-- Moving a parent can move Target of Target (or another user-anchored unit)
-- without applying its spec. Read the final rectangles after the layout batch.
function Borders.RefreshAttachedUnits(viewportPixel)
  if not MODERN_OUTLINE then return end
  for i = 1, #UF.unitOrder do
    local frame = UF.frames[UF.unitOrder[i]]
    if frame and (frame.MSUFBorderOverlay or frame.MSUFNormalOutlineBounds) and frame._msufAnchor and frame._msufAnchor ~= UIParent then
      viewportPixel = viewportPixel or ScreenPixelSize()
      Borders.RefreshPixelGeometry(frame, nil, viewportPixel)
    end
  end
end

function UF.GetNormalOutlineBounds(frame)
  if not MODERN_OUTLINE or not (frame and frame.MSUFSpec) then return nil end
  local bounds = frame.MSUFNormalOutlineBounds
  if bounds or InCombat() then return bounds end
  bounds = CreateFrame("Frame", nil, frame)
  SetRoundLayout(bounds, false)
  bounds:SetAllPoints(frame)
  frame.MSUFNormalOutlineBounds = bounds
  Borders.RefreshPixelGeometry(frame)
  return bounds
end

IsBossUnit = UF.IsBossUnit

function IsAggroBorderUnit(frame, sampleUnit)
  local unit = sampleUnit or frame and frame.MSUFUnitKey
  if unit == "player" or unit == "target" or unit == "focus" or unit == "pet" or unit == "pettarget" then return true end
  return IsBossUnit(unit)
    or (frame and (frame._msufBorderRuntimeGroup == true
      or frame._msufIsGroupFrame == true
      or frame._msufCoreScope == "group"))
end

local function IsPurgeBorderUnit(frame)
  local unit = frame and frame.MSUFUnitKey
  return unit == "target" or unit == "focus"
end

local function TestScopeApplies(frame, scope)
  if not frame then return false end
  scope = scope or "shared"
  if scope == "shared" then return true end
  local spec = frame.MSUFSpec
  local groupKind = frame._msufGFKind or spec and spec.groupKind
  if scope == "party" or scope == "gf_party" then
    return groupKind == "party"
  elseif scope == "raid" or scope == "gf_raid" then
    return groupKind == "raid" or groupKind == "mythicraid"
  elseif scope == "mythicraid" or scope == "gf_mythicraid" then
    return groupKind == "mythicraid"
  elseif groupKind then
    return false
  elseif scope == "boss" then
    return IsBossUnit(frame.MSUFUnitKey or frame._msufSceneUnit)
  end
  return frame.MSUFUnitKey == scope or frame.configKey == scope or frame.unitKey == scope
end

local function RefreshBorderTestFrames()
  if UF and UF.RefreshBorders then
    -- A test mode is a runtime flag this element reads at apply: no saved setting moved, so no spec is recompiled.
    UF.RefreshBorders(nil, true)
  end
  local gf = MSUF and MSUF.GF
  if gf then
    if gf.RefreshBorder then
      gf.RefreshBorder()
    elseif gf.RefreshVisuals then
      gf.RefreshVisuals(nil, gf.DIRTY_BORDER or gf.DIRTY_VISUAL)
    elseif gf.MarkAllDirty then
      gf.MarkAllDirty(gf.DIRTY_BORDER or gf.DIRTY_VISUAL or 2)
    end
    -- The menu/edit-mode group preview pool is intentionally detached from
    -- GF.frameList, so the live-frame refresh above cannot reach it. Route the
    -- same border-only apply through the preview owner; the preview apply then
    -- re-enters the normal Rounded Frames callback for the refreshed frame.
    if gf.RefreshPreviewLayout then
      gf.RefreshPreviewLayout(nil, {
        reason = "MSUF_BORDER_TEST_PREVIEW",
        dirtyMask = gf.DIRTY_BORDER or gf.DIRTY_VISUAL,
        immediate = true,
      })
    end
  end
  -- Rounded frames reuse their normal outline edge for the resolved Border
  -- element. The UF/GF refreshes above can therefore be followed by a normal
  -- rounded layout pass that repaints that shared edge with its base colour.
  -- Finish this explicit preview transaction in the rounded owner so the
  -- already-resolved test colour/thickness is the final visible state.
  UF.Surface.OnVisualChanged(nil, "MSUF_RoundedUF_OnApplyAll")
end

local function RefreshBorderTestModesActive()
  ExportPublic("MSUF_BorderTestModesActive", MSUF_AggroBorderTestMode == true
    or MSUF_DispelBorderTestMode == true
    or MSUF_PurgeBorderTestMode == true
    or MSUF_BossTargetBorderTestMode == true)
end

local function SetBorderTestMode(flag, scopeFlag, active, scope)
  ExportPublic(flag, active == true)
  if scopeFlag then ExportPublic(scopeFlag, scope or "shared") end
  RefreshBorderTestModesActive()
  RefreshBorderTestFrames()
  return true
end

local SetAggroBorderTestMode = function(active, scope)
  return SetBorderTestMode("MSUF_AggroBorderTestMode", "MSUF_AggroBorderTestScope", active, scope)
end
ExportPublic("MSUF_SetAggroBorderTestMode", SetAggroBorderTestMode)

local SetDispelBorderTestMode = function(active, scope)
  return SetBorderTestMode("MSUF_DispelBorderTestMode", "MSUF_DispelBorderTestScope", active, scope)
end
ExportPublic("MSUF_SetDispelBorderTestMode", SetDispelBorderTestMode)

local SetPurgeBorderTestMode = function(active, scope)
  return SetBorderTestMode("MSUF_PurgeBorderTestMode", "MSUF_PurgeBorderTestScope", active, scope)
end
ExportPublic("MSUF_SetPurgeBorderTestMode", SetPurgeBorderTestMode)

local SetBossTargetBorderTestMode = function(active)
  return SetBorderTestMode("MSUF_BossTargetBorderTestMode", nil, active, "boss")
end
ExportPublic("MSUF_SetBossTargetBorderTestMode", SetBossTargetBorderTestMode)

local function AggroTestApplies(frame)
  return PublicGlobals.MSUF_BorderTestModesActive == true
    and MSUF_AggroBorderTestMode == true
    -- A detached editor scene has no live unit during border layout. Only the test can use its sample identity.
    and IsAggroBorderUnit(frame, frame and frame._msufSceneUnit)
    and TestScopeApplies(frame, MSUF_AggroBorderTestScope)
end

local function DispelTestApplies(frame)
  return PublicGlobals.MSUF_BorderTestModesActive == true
    and MSUF_DispelBorderTestMode == true
    and TestScopeApplies(frame, MSUF_DispelBorderTestScope)
end

local function PurgeTestApplies(frame)
  return PublicGlobals.MSUF_BorderTestModesActive == true
    and MSUF_PurgeBorderTestMode == true
    and (IsPurgeBorderUnit(frame) or frame and not frame._msufRUFScopeGroup
      and (frame._msufSceneUnit == "target" or frame._msufSceneUnit == "focus"))
    and TestScopeApplies(frame, MSUF_PurgeBorderTestScope)
end

local function BossTargetTestApplies(frame)
  return PublicGlobals.MSUF_BorderTestModesActive == true
    and MSUF_BossTargetBorderTestMode == true
    and IsBossUnit(frame and frame.MSUFUnitKey)
end

local function BossTargetState(frame, cfg)
  local bossUnit = frame and frame._msufBorderRuntimeBossUnit
  if bossUnit == nil then bossUnit = IsBossUnit(frame and frame.MSUFUnitKey) end
  if not (cfg and cfg.bossTarget == true and UnitIsUnit and frame and bossUnit) then
    return false
  end
  if frame._msufBossPreviewForced == true then return frame.MSUFUnitKey == "boss1" end
  if cfg.bossTargetMultipleOnly == true and not multipleBossesPresent then return false end
  local isTarget = UnitIsUnit(frame.MSUFUnitKey, "target")
  if IsNil(isTarget) or not NotSecretValue(isTarget) then
    return false
  end
  return isTarget == true or isTarget == 1
end

local function BorderHighlightEnabled(frame, cfg)
  if cfg and cfg.aggro == true then
    return true
  end
  if cfg and (cfg.dispel == true or (IS_CLASSIC and cfg.purge == true)) then
    return true
  end
  local bossUnit = frame and frame._msufBorderRuntimeBossUnit
  if bossUnit == nil then bossUnit = IsBossUnit(frame and frame.MSUFUnitKey) end
  if cfg and cfg.bossTarget == true and bossUnit then
    return true
  end
  if PublicGlobals.MSUF_BorderTestModesActive ~= true then
    return false
  end
  return AggroTestApplies(frame)
    or DispelTestApplies(frame)
    or PurgeTestApplies(frame)
    or BossTargetTestApplies(frame)
end

local function BorderNormalThickness(cfg)
  local thickness = cfg and tonumber(cfg.thickness) or nil
  if not thickness or thickness < 1 then
    return 1
  end
  return thickness
end

local function BorderHighlightThickness(cfg)
  local thickness = cfg and tonumber(cfg.highlightThickness) or nil
  if not thickness or thickness < 1 then
    thickness = cfg and tonumber(cfg.thickness) or nil
  end
  if not thickness or thickness < 1 then
    return 1
  end
  return thickness
end

local function NormalizeAggroMode(mode)
  mode = tostring(mode or "ALL"):upper()
  if mode == "TANK_ONLY" then return "TANK" end
  if mode == "HEALER_ONLY" then return "HEALER" end
  return mode
end

local function SetBorder(frame, show, r, g, b, a)
  if not frame.MSUFBorderEdges then
    return
  end
  r, g, b, a = r or 0, g or 0, b or 0, a or 1
  local texture = frame._msufBorderRuntimeTexture
  local textureMode = frame._msufBorderRuntimeTextureMode
  local textureChanged = frame._msufBorderTexPath ~= texture
  local textureModeChanged = frame._msufBorderTextureMode ~= textureMode
  local textureKey = frame._msufBorderRuntimeTextureKey
  local textureKeyChanged = frame._msufBorderTextureKey ~= textureKey
  local textureThickness = frame._msufBorderVisualThickness or frame._msufBorderRuntimeNormalThickness or 1
  local trueOutline = texture and textureMode == BorderStyles.FRAME_BORDER
  local stretchedTexture = textureMode == BorderStyles.FRAME_TEXTURE
  local inside = frame._msufBorderRuntimeCfg and frame._msufBorderRuntimeCfg.textureInside == true or false
  local outlineWidth, outlineHeight
  if trueOutline then
    outlineWidth = frame.GetWidth and frame:GetWidth() or 0
    outlineHeight = frame.GetHeight and frame:GetHeight() or 0
    if NotSecretValue(outlineWidth) ~= true then outlineWidth = 0 end
    if NotSecretValue(outlineHeight) ~= true then outlineHeight = 0 end
  end
  local texturedLayoutChanged = texture and trueOutline
    and (textureKeyChanged
      or frame._msufBorderTextureThickness ~= textureThickness
      or frame._msufBorderAppliedInside ~= inside
      or frame._msufBorderTrueOutlineWidth ~= outlineWidth
      or frame._msufBorderTrueOutlineHeight ~= outlineHeight)
  local secretColor = IsSecretValue(r) or IsSecretValue(g) or IsSecretValue(b) or IsSecretValue(a)
  local showChanged = frame._msufBorderShown ~= show
  local colorChanged = secretColor == true or textureChanged or textureModeChanged
  if not colorChanged then
    if frame._msufBorderSecretColor == true then
      colorChanged = true
    else
      colorChanged = frame._msufBorderR ~= r
        or frame._msufBorderG ~= g
        or frame._msufBorderB ~= b
        or frame._msufBorderA ~= a
    end
  end
  if not (showChanged or colorChanged or texturedLayoutChanged) then
    return
  end
  frame._msufBorderShown = show
  frame._msufBorderTexPath = texture
  frame._msufBorderTextureMode = textureMode
  frame._msufBorderTextureKey = textureKey
  if secretColor then
    frame._msufBorderSecretColor = true
    frame._msufBorderR, frame._msufBorderG, frame._msufBorderB, frame._msufBorderA = nil, nil, nil, nil
    -- Never compared; only handed back to a renderer that repaints the
    -- active border outside a Borders update (square refresh, Rounded Frames).
    frame._msufBorderSecretR, frame._msufBorderSecretG = r, g
    frame._msufBorderSecretB, frame._msufBorderSecretA = b, a
  else
    frame._msufBorderSecretColor = nil
    frame._msufBorderSecretR, frame._msufBorderSecretG = nil, nil
    frame._msufBorderSecretB, frame._msufBorderSecretA = nil, nil
    frame._msufBorderR, frame._msufBorderG, frame._msufBorderB, frame._msufBorderA = r, g, b, a
  end
  local visible = show and frame._msufRUFModernBorderSuppressed ~= true
    and not (frame._msufArtPath and frame._msufBorderVisualSource == "normal")
  local pieces
  if trueOutline and visible then
    pieces = EnsureTexturedBorderPieces(frame, texture)
    if pieces then
      local edgeSize = BorderStyles.EdgeSize(textureKey, textureThickness) or textureThickness
      local anchor = MODERN_OUTLINE and frame.MSUFBorderOverlay or frame
      local inset, snappedEdge
      if inside then
        edgeSize = BorderStyles.FitFrameEdge(edgeSize, outlineWidth, outlineHeight)
        inset = edgeSize * 0.5
        if MODERN_OUTLINE then snappedEdge = PixelBand(edgeSize, anchor._msufBorderPixel, anchor._msufBorderZoom or 1) end
      end
      BorderStyles.Apply(pieces, anchor, edgeSize, outlineWidth, outlineHeight, r, g, b, a, inset, MODERN_OUTLINE, snappedEdge)
      frame._msufBorderAppliedEdge, frame._msufBorderAppliedInside = edgeSize, inside
      frame._msufBorderTextureThickness = textureThickness
      frame._msufBorderTrueOutlineWidth = outlineWidth
      frame._msufBorderTrueOutlineHeight = outlineHeight
    end
  else
    if frame.MSUFBorderTexturePieces then
      BorderStyles.Hide(frame.MSUFBorderTexturePieces)
    end
    frame._msufBorderTextureThickness, frame._msufBorderAppliedEdge = nil, nil
    frame._msufBorderAppliedInside = nil
    frame._msufBorderTrueOutlineWidth = nil
    frame._msufBorderTrueOutlineHeight = nil
  end
  local vertexTinted = frame._msufBorderVertexTinted == true
  for i = 1, #EDGE_KEYS do
    local edge = frame.MSUFBorderEdges[EDGE_KEYS[i]]
    if edge then
      if pieces then
        -- After a raw Hide the edge would still count as shown, and SetShown would never bring the plain outline back.
        if edge._msufShown ~= false then SetShown(edge, false) end
      else
        if colorChanged then
          if texture and stretchedTexture then
            if textureChanged or textureModeChanged then edge:SetTexture(texture) end
            -- Keep the selected media and tint it with the resolved outline
            -- or highlight colour, matching the shaped renderer and preview.
            edge:SetVertexColor(r, g, b, a)
          else
            if vertexTinted then edge:SetVertexColor(1, 1, 1, 1) end
            edge:SetColorTexture(r, g, b, a)
          end
        end
        if showChanged or textureChanged or textureModeChanged or texturedLayoutChanged then
          SetShown(edge, visible)
        end
      end
    end
  end
  if not pieces and colorChanged then
    frame._msufBorderVertexTinted = (texture and stretchedTexture) and true or nil
  end
end

--- The colour the border shows now. A secret highlight colour comes back as
--- its stored secret values, which a caller only passes on to a renderer.
local function CurrentBorderColor(frame)
  if frame._msufBorderSecretColor == true then
    return frame._msufBorderSecretR, frame._msufBorderSecretG,
      frame._msufBorderSecretB, frame._msufBorderSecretA
  end
  return frame._msufBorderR, frame._msufBorderG, frame._msufBorderB, frame._msufBorderA
end
ExportPublic("MSUF_CurrentFrameBorderColor", CurrentBorderColor)

local function RefreshSquareBorderVisual(frame)
  if not frame then return end
  local shown = frame._msufBorderShown == true
  -- Force the visibility branch: Rounded Frames can transfer ownership while
  -- the selected texture/color itself remains unchanged.
  frame._msufBorderShown = nil
  frame._msufBorderTextureThickness = nil
  SetBorder(frame, shown, CurrentBorderColor(frame))
end
ExportPublic("MSUF_RefreshSquareFrameBorderVisual", RefreshSquareBorderVisual)

-- Ownership changes do not change the resolved colour, thickness or strata.
-- Only a textured nine-slice needs a full repaint to restore its pieces.
function Borders.SyncFittedOutline(frame)
  if frame._msufBorderVisualSource ~= "normal" or not frame._msufBorderShown
    or frame._msufRUFModernBorderSuppressed then return end
  if frame._msufBorderRuntimeTexture and frame._msufBorderRuntimeTextureMode == BorderStyles.FRAME_BORDER then
    return RefreshSquareBorderVisual(frame)
  end
  local edges = frame.MSUFBorderEdges
  local visible = not frame._msufArtPath
  for i = 1, #EDGE_KEYS do
    local edge = edges[EDGE_KEYS[i]]
    if edge then SetShown(edge, visible) end
  end
end

local function NotifyRoundedBorder(frame, shown, source, thickness, r, g, b, a, prepare)
  if roundedVisualCallback then
    roundedVisualCallback(frame, shown, source, thickness, r, g, b, a, prepare)
  end
end

local function ThreatState(frame)
  if not (UnitThreatSituation and frame and frame.MSUFUnitKey) then
    return false
  end
  local unit = frame.MSUFUnitKey
  if frame._msufBorderRuntimeGroup == true
    or frame._msufIsGroupFrame == true
    or frame._msufCoreScope == "group" then
    local mode = frame._msufBorderRuntimeAggroMode
    if mode == nil then
      local spec = frame.MSUFSpec
      local cfg = spec and spec.border
      mode = NormalizeAggroMode(cfg and cfg.aggroMode)
    end
    return ResolveGroupAggroThreat and ResolveGroupAggroThreat(frame, unit, mode) or false
  end

  local status
  if unit == "player" then
    status = UnitThreatSituation("player", "target")
    if IsNil(status) then
      status = UnitThreatSituation("player")
    end
  elseif unit == "pet" then
    -- The pet is the threat actor; querying player against a friendly pet
    -- cannot report the pet's own aggro.
    status = UnitThreatSituation("pet")
  else
    status = UnitThreatSituation("player", unit)
  end
  if IsNil(status) or not NotSecretValue(status) then
    return false
  end
  status = tonumber(status)
  return status ~= nil and status >= 2
end

local function GeneralDB()
  local db = MSUF_DB
  return db and db.general or nil
end

local function DispelTestColor(frame)
  local A3 = MSUF and MSUF.MSUF_Auras3
  if A3 and type(A3.GetDispelTypeColor) == "function" then
    local r, g, b = A3.GetDispelTypeColor(A3.GetDispelColorPreviewType())
    return r, g, b, 1
  end
  local dispel = frame and frame.MSUFSpec and frame.MSUFSpec.dispel
  return dispel and dispel.r or 0.25, dispel and dispel.g or 0.75, dispel and dispel.b or 1, 1
end

local function AggroColor(cfg)
  return cfg and cfg.aggroR or 1.00,
    cfg and cfg.aggroG or 0.55,
    cfg and cfg.aggroB or 0.00,
    1
end

local function PurgeColor(cfg)
  local general = GeneralDB()
  return cfg and cfg.purgeR or tonumber(general and (general.hlPurgeColorR or general.purgeBorderColorR)) or 1.00,
    cfg and cfg.purgeG or tonumber(general and (general.hlPurgeColorG or general.purgeBorderColorG)) or 0.85,
    cfg and cfg.purgeB or tonumber(general and (general.hlPurgeColorB or general.purgeBorderColorB)) or 0.00,
    1
end

local function BossTargetColor(cfg)
  if cfg and cfg.bossTargetR then
    return cfg.bossTargetR or 1, cfg.bossTargetG or 0.82, cfg.bossTargetB or 0, 1
  end
  local general = GeneralDB()
  local color = general and general.bossTargetHighlightColor
  if type(color) == "table" then
    return tonumber(color[1]) or 1, tonumber(color[2]) or 0.82, tonumber(color[3]) or 0, tonumber(color[4]) or 1
  end
  return 1, 0.82, 0, 1
end

local function ResolveOutlineClassColor(frame)
  if frame._msufGFIsPreviewFrame == true then
    return ClassColors.ClassColorForToken(frame._msufGFPreviewClass or frame._msufPortraitSampleClass)
  end
  local scene = frame._msufPreviewScene
  if scene then
    local sample = scene.sample
    if sample and sample.player == true then return ClassColors.ClassColorForToken(sample.class) end
    return
  end
  local unit = frame.MSUFUnitKey
  if unit and (unit == "player" or ReadUnitIsPlayerCached(frame, unit) == true) then
    return ClassColors.DispatchClassColor(frame, unit, false, true)
  end
  -- The sample opponent of an arena preview has no unit to ask.
  if frame._msufArenaPreviewForced == true and not MSUF.Secrets.UnitExistsPlain(unit) then
    local state = frame._msufUnitState
    return ClassColors.ClassColorForToken(state and state.classToken)
  end
end

local function RefreshNormalBorderColor(frame, cfg)
  local r, g, b
  if frame._msufBorderRuntimeClassColor then r, g, b = ResolveOutlineClassColor(frame) end
  frame._msufBorderNormalR = r or cfg and cfg.r or 0
  frame._msufBorderNormalG = g or cfg and cfg.g or 0
  frame._msufBorderNormalB = b or cfg and cfg.b or 0
  frame._msufBorderNormalReadyCfg = nil
end

local function HighlightPriorityOrder(cfg)
  local order = cfg and cfg.prioEnabled == true and cfg.prioOrder
  if type(order) == "table" then
    return order
  end
  return DEFAULT_HIGHLIGHT_PRIORITY
end

local function PriorityIndex(cfg, key)
  local order = HighlightPriorityOrder(cfg)
  for i = 1, #order do
    if order[i] == key then
      return i
    end
  end
  return nil
end

local function HighlightBorderLevel(cfg, key)
  if key == "dispel" then
    return BORDER_LEVEL_OVER_NATIVE_DISPEL
  end
  if cfg and key then
    local keyIndex = PriorityIndex(cfg, key)
    if keyIndex then
      local dispelIndex = cfg.dispel == true and PriorityIndex(cfg, "dispel") or nil
      if dispelIndex and dispelIndex < keyIndex then return BORDER_LEVEL_NORMAL end
      local purgeIndex = cfg.purge == true and PriorityIndex(cfg, "purge") or nil
      if purgeIndex and purgeIndex < keyIndex then return BORDER_LEVEL_NORMAL end
    end
  end
  return BORDER_LEVEL_OVER_NATIVE_DISPEL
end

local function RuntimeHighlightBorderLevel(frame, cfg, key)
  if key == "dispel" then return frame._msufBorderRuntimeLevelDispel or BORDER_LEVEL_OVER_NATIVE_DISPEL end
  if key == "aggro" then return frame._msufBorderRuntimeLevelAggro or HighlightBorderLevel(cfg, key) end
  if key == "purge" then return frame._msufBorderRuntimeLevelPurge or HighlightBorderLevel(cfg, key) end
  return BORDER_LEVEL_OVER_NATIVE_DISPEL
end

local function ApplyResolvedBorder(frame, cfg, source, level, thickness, r, g, b, a)
  r, g, b, a = r or 0, g or 0, b or 0, a or 1
  thickness = thickness or 1
  -- At the same user layer, the target indicator sits between the normal and aggro outlines.
  if frame._msufBorderRuntimeGroup and source == "aggro" and level == BORDER_LEVEL_NORMAL then
    level = Layers.FRAME_BORDER_GROUP_HIGHLIGHT_OFFSET
  end
  local layer = cfg and cfg.layer or 0
  local offset = BorderLevelOffset(frame, level or BORDER_LEVEL_DEFAULT, layer)
  local strata = cfg and cfg.strata or nil
  local secret = IsSecretValue(r) or IsSecretValue(g) or IsSecretValue(b) or IsSecretValue(a)
    or IsSecretValue(strata)
  if not secret
    and frame._msufBorderVisualCfg == cfg
    and frame._msufBorderVisualSource == source
    and frame._msufBorderVisualOffset == offset
    and frame._msufBorderVisualStrata == strata
    and frame._msufBorderVisualThickness == thickness
    and frame._msufBorderVisualR == r
    and frame._msufBorderVisualG == g
    and frame._msufBorderVisualB == b
    and frame._msufBorderVisualA == a
  then
    return true
  end
  frame._msufBorderVisualCfg = cfg
  if frame._msufArtPath and frame._msufBorderVisualSource ~= source then frame._msufBorderShown = nil end
  frame._msufBorderVisualSource = source
  frame._msufBorderNormalReadyCfg = (source == "normal" and not secret) and cfg or nil
  frame._msufBorderAggroReadyCfg = (source == "aggro" and not secret) and cfg or nil
  frame._msufBorderVisualOffset = offset
  local selectedValue1
  if not (secret) then selectedValue1 = strata end
  frame._msufBorderVisualStrata = selectedValue1
  frame._msufBorderVisualThickness = thickness
  if secret then
    frame._msufBorderVisualR, frame._msufBorderVisualG = nil, nil
    frame._msufBorderVisualB, frame._msufBorderVisualA = nil, nil
  else
    frame._msufBorderVisualR, frame._msufBorderVisualG = r, g
    frame._msufBorderVisualB, frame._msufBorderVisualA = b, a
  end
  SetBorderOverlayLevel(frame, level, strata, layer)
  LayoutBorder(frame, thickness)
  SetBorder(frame, true, r, g, b, a)
  NotifyRoundedBorder(frame, true, source, thickness, r, g, b, a)
  return true
end

local function HideResolvedBorder(frame)
  if frame._msufBorderVisualSource == "hidden" and frame._msufBorderShown == false then return end
  frame._msufBorderVisualCfg = frame._msufBorderRuntimeCfg
  frame._msufBorderVisualSource = "hidden"
  frame._msufBorderNormalReadyCfg = nil
  frame._msufBorderAggroReadyCfg = nil
  SetBorder(frame, false)
  NotifyRoundedBorder(frame, false, "hidden", 0, 0, 0, 0, 0)
end

local function ApplyNormalBorder(frame, cfg)
  if frame and frame._msufBorderRuntimeNormal == true then
    if frame._msufBorderVisualSource == "normal" and frame._msufBorderNormalReadyCfg == cfg then
      return true
    end
    return ApplyResolvedBorder(frame, cfg, "normal", BORDER_LEVEL_NORMAL,
      frame._msufBorderRuntimeNormalThickness,
      frame._msufBorderNormalR, frame._msufBorderNormalG, frame._msufBorderNormalB, cfg and cfg.a or 1)
  end
  HideResolvedBorder(frame)
end

local function ApplyBossTargetBorder(frame, cfg)
  return ApplyResolvedBorder(frame, cfg, "bossTarget", frame._msufBorderRuntimeLevelBossTarget or HighlightBorderLevel(cfg, "bossTarget"),
    frame._msufBorderRuntimeHighlightThickness, BossTargetColor(cfg))
end

local function ApplyHighlightBorder(frame, cfg, key, testActive, threatKnown, threat)
  if key == "dispel" then
    if testActive and (testActive == "sample" or DispelTestApplies(frame)) then
      local r, g, b, a = DispelTestColor(frame)
      return ApplyResolvedBorder(frame, cfg, key, RuntimeHighlightBorderLevel(frame, cfg, key),
        frame._msufBorderRuntimeHighlightThickness, r, g, b, a)
    end
    if cfg.dispel == true and frame._msufA3DispelActive == true then
      return ApplyResolvedBorder(frame, cfg, key, RuntimeHighlightBorderLevel(frame, cfg, key),
        frame._msufBorderRuntimeHighlightThickness,
        frame._msufA3DispelR or 0.25,
        frame._msufA3DispelG or 0.75,
        frame._msufA3DispelB or 1,
        frame._msufA3DispelA or 1)
    end
  elseif key == "aggro" then
    local active = testActive and (testActive == "sample" or AggroTestApplies(frame))
    if not active and cfg.aggro then
      if threatKnown == true then
        -- The compiled group-threat route has already proved scope/event
        -- ownership and resolved the configured role filter.
        active = threat == true
      elseif IsAggroBorderUnit(frame) then
        active = ThreatState(frame)
      end
    end
    if active then
      return ApplyResolvedBorder(frame, cfg, key, RuntimeHighlightBorderLevel(frame, cfg, key),
        frame._msufBorderRuntimeHighlightThickness, AggroColor(cfg))
    end
  elseif key == "purge" then
    if (testActive and (testActive == "sample" or PurgeTestApplies(frame)))
      or (IS_CLASSIC and cfg.purge == true and frame._msufA3PurgeActive == true) then
      return ApplyResolvedBorder(frame, cfg, key, RuntimeHighlightBorderLevel(frame, cfg, key),
        frame._msufBorderRuntimeHighlightThickness, PurgeColor(cfg))
    end
  elseif key == "bossTarget" then
    if BossIndicator and not BossIndicator.HasBorder(cfg) then return false end
    if (testActive and (testActive == "sample" or BossTargetTestApplies(frame))) or BossTargetState(frame, cfg) then
      return ApplyBossTargetBorder(frame, cfg)
    end
  end
  return false
end

-- All frames has one example for every unit. While editing priority, compare
-- enabled borders. Otherwise show the latest explicit test, then any remaining tests.
local function SharedTestActive(frame, key)
  if key == "aggro" then return AggroTestApplies(frame) end
  if key == "dispel" then return DispelTestApplies(frame) end
  if key == "purge" then return MSUF_PurgeBorderTestMode and MSUF_PurgeBorderTestScope == "shared" end
  return key == "bossTarget" and MSUF_BossTargetBorderTestMode
end
local function PaintSharedBorders(frame, cfg, scene)
  local testing = PublicGlobals.MSUF_BorderTestModesActive == true
  local demo = scene.highlightFocus == "priority" and cfg.prioEnabled
  local boss = demo and cfg.bossTarget or testing and MSUF_BossTargetBorderTestMode
  if boss and BossIndicator then
    local marker = BossIndicator.Apply(frame, cfg, 1)
    if marker then marker:Show() end
  end
  -- Trying a second border must show that border even if an earlier test is still checked.
  local focus = scene.highlightFocus
  if testing and focus and SharedTestActive(frame, focus) and ApplyHighlightBorder(frame, cfg, focus, "sample") then return end
  local priority = HighlightPriorityOrder(cfg)
  for i = 1, #priority do
    local key = priority[i]
    if testing and SharedTestActive(frame, key) or demo and cfg[key] then
      if ApplyHighlightBorder(frame, cfg, key, "sample") then return end
    end
  end
  ApplyNormalBorder(frame, cfg)
end

-- A menu's boss-target sample paints the configured highlight through the live border/marker painters.
function Borders.PaintScene(frame, unit)
  local cfg = frame.MSUFSpec and frame.MSUFSpec.border
  local boss = IsBossUnit(unit)
  if BossIndicator then
    local marker = BossIndicator.Apply(frame, boss and cfg or nil, 1)
    if marker then marker:Show() end
    if boss and BossIndicator.HasBorder(cfg) and not AggroTestApplies(frame) then ApplyBossTargetBorder(frame, cfg) end
  end
end

function Borders.Create(frame)
  LayoutBorder(frame, 1)
  EnsureTexturedBorderPieces(frame)
end

local UpdateResolved
function Borders.Apply(frame, spec)
  -- UnitFrames/Engine/MSUF_UF_Factory.lua owns the boss bar geometry and loads
  -- after the elements; a spec applies only once the core has loaded.
  local group = spec and spec.scope == "group"
  if not group then UF.Factory.ApplyBossPhysicalBarGeometry(frame) end
  local wasSuppressed = frame._msufRUFModernBorderSuppressed
  local barLayout
  if MODERN_OUTLINE then barLayout = Borders.RefreshPixelGeometry(frame, nil, nil, nil, true) end
  local cfg = spec and spec.border
  local bossSample
  if frame then
    local scene = frame._msufPreviewScene
    bossSample = scene and BossIndicator and IsBossUnit(frame._msufSceneUnit) and not scene.barOnly and scene.sample.bossTargetPreview
    local customPriority = cfg and cfg.prioEnabled == true and type(cfg.prioOrder) == "table"
    frame._msufBorderRuntimeCfg = cfg
    frame._msufBorderRuntimeGroup = group or nil
    frame._msufBorderRuntimeBossUnit = not group and IsBossUnit(frame.MSUFUnitKey) == true
    frame._msufBorderRuntimeAggroMode = cfg and NormalizeAggroMode(cfg.aggroMode) or nil
    frame._msufBorderRuntimeHighlightThickness = BorderHighlightThickness(cfg)
    frame._msufBorderRuntimeNormalThickness = BorderNormalThickness(cfg)
    frame._msufBorderRuntimeTextureKey = cfg and cfg.textureKey or nil
    frame._msufBorderRuntimeTexture = cfg and cfg.texture or nil
    frame._msufBorderRuntimeTextureMode = cfg and cfg.textureMode or nil
    frame._msufBorderRuntimePriority = customPriority and cfg.prioOrder or nil
    frame._msufBorderRuntimeCustomPriority = customPriority and true or nil
    frame._msufBorderRuntimeLevelDispel = cfg and HighlightBorderLevel(cfg, "dispel") or nil
    frame._msufBorderRuntimeLevelAggro = cfg and HighlightBorderLevel(cfg, "aggro") or nil
    frame._msufBorderRuntimeLevelPurge = cfg and HighlightBorderLevel(cfg, "purge") or nil
    frame._msufBorderRuntimeLevelBossTarget = cfg and HighlightBorderLevel(cfg, "bossTarget") or nil
    frame._msufBorderRuntimeNormal = BorderNormalEnabled(cfg) or nil
    frame._msufBorderRuntimeClassColor = frame._msufBorderRuntimeNormal and cfg.classColor == true or nil
    RefreshNormalBorderColor(frame, cfg)
    frame._msufBorderRuntimeHighlight = BorderHighlightEnabled(frame, cfg) or nil
    frame._msufBorderVisualCfg = nil
    frame._msufBorderNormalReadyCfg = nil
    frame._msufBorderAggroReadyCfg = nil
    if not bossSample and BossIndicator and (frame._msufBorderRuntimeBossUnit or frame._msufBossTargetIndicator) then
      BossIndicator.Apply(frame, frame._msufBorderRuntimeBossUnit and cfg or nil)
    end
    if frame._msufBorderRuntimeBossUnit or bossPresenceFrames[frame] then ConfigureBossPresence(frame, cfg) end
  end
  -- PaintScene owns the sample after auras. Only shaped bands need its color during preparation.
  if frame._msufPreviewScene and frame._msufPreviewScene.sharedBorderPreview and cfg then
    PaintSharedBorders(frame, cfg, frame._msufPreviewScene)
  elseif bossSample and BossIndicator.HasBorder(cfg) and not AggroTestApplies(frame) then
    if roundedVisualCallback then ApplyBossTargetBorder(frame, cfg) end
  elseif not (frame and (frame._msufBorderRuntimeNormal or frame._msufBorderRuntimeHighlight)) then
    LayoutBorder(frame, 1)
    HideResolvedBorder(frame)
  elseif frame._msufBorderRuntimeHighlight == true then
    -- Native/Classic aura state or a Bars test highlight that applies here,
    -- even when the frame's own normal border is off.
    LayoutBorder(frame, frame._msufBorderRuntimeHighlightThickness)
    if bossSample then
      UpdateResolved(frame, false, false)
    else
      Borders.Update(frame, "MSUF_BORDER_APPLY", frame.MSUFUnitKey)
    end
  else
    ApplyNormalBorder(frame, cfg)
  end
  -- Prepare future shaped highlight/normal bands at the cold element boundary.
  -- A border-only group refresh or a unit with Power disabled has no wider
  -- Rounded apply to do this; event updates remain painter-only.
  if roundedVisualCallback then
    local r, g, b, a = CurrentBorderColor(frame)
    NotifyRoundedBorder(frame, frame._msufBorderShown == true, frame._msufBorderVisualSource,
      frame._msufBorderVisualThickness, r, g, b, a, true)
  end
  if MODERN_OUTLINE and wasSuppressed ~= frame._msufRUFModernBorderSuppressed then
    Borders.RefreshPixelGeometry(frame)
  elseif barLayout ~= nil then
    SyncBarLayout(frame, barLayout or nil)
  end
  if not group then NotifyCastbarOutline(frame) end
end

function Borders.IsEnabled(frame, spec)
  local cfg = spec and spec.border
  return BorderNormalEnabled(cfg) or BorderHighlightEnabled(frame, cfg)
    or frame and frame._msufPreviewScene and frame._msufPreviewScene.sharedBorderPreview or false
end

function Borders.GetActiveVisual(frame)
  if not frame or frame._msufBorderShown ~= true then return nil end
  local cfg = frame._msufBorderRuntimeCfg
  if cfg == nil and frame.MSUFSpec then cfg = frame.MSUFSpec.border end
  local source = "normal"
  if frame._msufPreviewScene and frame._msufPreviewScene.sharedBorderPreview then
    source = frame._msufBorderVisualSource
  elseif cfg then
    local testActive = PublicGlobals.MSUF_BorderTestModesActive == true
    local priority = HighlightPriorityOrder(cfg)
    for i = 1, #priority do
      local key = priority[i]
      local active = false
      if key == "dispel" then
        active = (testActive and DispelTestApplies(frame))
          or (cfg.dispel == true and frame._msufA3DispelActive == true)
      elseif key == "aggro" then
        active = (testActive and AggroTestApplies(frame))
          or (cfg.aggro == true and IsAggroBorderUnit(frame) and ThreatState(frame))
      elseif key == "purge" then
        active = (testActive and PurgeTestApplies(frame))
          or (IS_CLASSIC and cfg.purge == true and frame._msufA3PurgeActive == true)
      elseif key == "bossTarget" then
        active = (not BossIndicator or BossIndicator.HasBorder(cfg))
          and ((testActive and BossTargetTestApplies(frame)) or BossTargetState(frame, cfg))
      end
      if active then source = key break end
    end
  end
  return {
    source = source,
    r = frame._msufBorderR,
    g = frame._msufBorderG,
    b = frame._msufBorderB,
    a = frame._msufBorderA,
    secret = frame._msufBorderSecretColor == true,
  }
end

if UF then
  function UF.GetActiveBorderVisual(frame)
    return Borders.GetActiveVisual(frame)
  end
end

function Borders.Disable(frame)
  if frame then ConfigureBossPresence(frame, nil) end
  if frame and frame._msufBossTargetIndicator then frame._msufBossTargetIndicator:Hide() end
  if frame and frame.MSUFUnitDispelOverlay then
    frame.MSUFUnitDispelOverlay:Hide()
  end
  if frame then
    frame._msufBorderRuntimeCfg = nil
    frame._msufBorderRuntimeGroup = nil
    frame._msufBorderRuntimeBossUnit = nil
    frame._msufBorderRuntimeAggroMode = nil
    frame._msufBorderRuntimeHighlightThickness = nil
    frame._msufBorderRuntimeNormalThickness = nil
    frame._msufBorderRuntimeTexture = nil
    frame._msufBorderRuntimePriority = nil
    frame._msufBorderRuntimeCustomPriority = nil
    frame._msufBorderRuntimeLevelDispel = nil
    frame._msufBorderRuntimeLevelAggro = nil
    frame._msufBorderRuntimeLevelPurge = nil
    frame._msufBorderRuntimeLevelBossTarget = nil
    frame._msufBorderRuntimeNormal = nil
    frame._msufBorderRuntimeClassColor = nil
    frame._msufBorderNormalR, frame._msufBorderNormalG, frame._msufBorderNormalB = nil, nil, nil
    frame._msufBorderRuntimeHighlight = nil
    frame._msufBorderVisualCfg = nil
    frame._msufBorderVisualSource = nil
    frame._msufBorderNormalReadyCfg = nil
    frame._msufBorderAggroReadyCfg = nil
  end
  SetBorder(frame, false)
  NotifyRoundedBorder(frame, false, "hidden", 0, 0, 0, 0, 0)
  if frame and (frame.MSUFNormalOutlineBounds or frame._msufBarLayoutAnchor) then
    Borders.RefreshPixelGeometry(frame, true)
  end
  NotifyCastbarOutline(frame)
end

UpdateResolved = function(frame, threatKnown, threat)
  local cfg = frame and frame._msufBorderRuntimeCfg
  if cfg == nil and frame and frame.MSUFSpec then
    cfg = frame.MSUFSpec.border
  end
  local normalEnabled = frame and frame._msufBorderRuntimeNormal == true
  local highlightEnabled = frame and frame._msufBorderRuntimeHighlight == true
  if PublicGlobals.MSUF_BorderTestModesActive == true then
    highlightEnabled = BorderHighlightEnabled(frame, cfg)
  end
  if not cfg or not (normalEnabled or highlightEnabled) then
    HideResolvedBorder(frame)
    return
  end
  local testActive = PublicGlobals.MSUF_BorderTestModesActive == true
  if testActive or frame._msufBorderRuntimeCustomPriority == true then
    local priority = frame._msufBorderRuntimePriority or HighlightPriorityOrder(cfg)
    for i = 1, #priority do
      if ApplyHighlightBorder(frame, cfg, priority[i], testActive, threatKnown, threat) then
        return
      end
    end
  else
    -- The default order is fixed. Avoid the four-key generic loop and do not
    -- call disabled highlight resolvers on every threat/dispel event.
    if cfg.dispel == true and ApplyHighlightBorder(frame, cfg, "dispel", false, threatKnown, threat) then return end
    if cfg.aggro == true and ApplyHighlightBorder(frame, cfg, "aggro", false, threatKnown, threat) then return end
    if IS_CLASSIC and cfg.purge == true and ApplyHighlightBorder(frame, cfg, "purge", false, threatKnown, threat) then return end
    if cfg.bossTarget == true and ApplyHighlightBorder(frame, cfg, "bossTarget", false, threatKnown, threat) then return end
  end
  if not normalEnabled then
    HideResolvedBorder(frame)
    return
  end
  ApplyNormalBorder(frame, cfg)
end

function Borders.Update(frame, event)
  -- Threat/dispel refreshes do not affect the target marker. Reuse the existing
  -- target subscription and full-apply lifecycle; no extra event frame/ticker.
  local marker = frame and frame._msufBossTargetIndicator
  if marker and event ~= "UNIT_THREAT_SITUATION_UPDATE" and event ~= "UNIT_THREAT_LIST_UPDATE"
    and event ~= "MSUF_A3_DISPEL_SENSOR" then
    local cfg = frame._msufBorderRuntimeCfg
    marker:SetShown(BossIndicator.HasMarker(cfg) and
      (BossTargetTestApplies(frame) or BossTargetState(frame, cfg)))
  end
  return UpdateResolved(frame, false, false)
end

function UF.RefreshBossTargetPreview(frame)
  if BossIndicator then BossIndicator.SetPreviewInteractive(frame, frame._msufBossPreviewForced == true) end
  return Borders.Update(frame, "MSUF_BOSS_PREVIEW")
end

-- Mixed event routes resolve threat on demand. The paired route supplies it
-- directly when border and corner are the only consumers.
function Borders.UpdateGroupThreat(frame, event, unit, threat)
  if threat == nil then
    threat = ResolveGroupAggroThreat
      and ResolveGroupAggroThreat(frame, unit or (frame and frame.MSUFUnitKey),
        frame and frame._msufBorderRuntimeAggroMode)
      or false
  end
  local cfg = frame and frame._msufBorderRuntimeCfg
  if not cfg
    or PublicGlobals.MSUF_BorderTestModesActive == true
    or frame._msufBorderRuntimeCustomPriority == true
    or frame._msufA3DispelActive == true
    or cfg.bossTarget == true then
    return UpdateResolved(frame, true, threat == true)
  end
  if threat == true and frame._msufBorderRuntimeHighlight == true then
    if frame._msufBorderVisualSource == "aggro" and frame._msufBorderAggroReadyCfg == cfg then
      return true
    end
    return ApplyResolvedBorder(frame, cfg, "aggro",
      frame._msufBorderRuntimeLevelAggro or BORDER_LEVEL_DEFAULT,
      frame._msufBorderRuntimeHighlightThickness, AggroColor(cfg))
  end
  return ApplyNormalBorder(frame, cfg)
end

function Borders.RefreshClassColor(frame)
  RefreshNormalBorderColor(frame, frame._msufBorderRuntimeCfg)
  -- A highlight keeps ownership until its ordinary update restores the outline.
  if frame._msufBorderVisualSource == "normal" then
    ApplyNormalBorder(frame, frame._msufBorderRuntimeCfg)
  end
end

local function UpdateIdentityColor(frame, event)
  RefreshNormalBorderColor(frame, frame._msufBorderRuntimeCfg)
  return Borders.Update(frame, event)
end

function Borders.SelectUpdate(frame)
  return frame._msufBorderRuntimeClassColor and UpdateIdentityColor or Borders.Update
end

function Borders.SelectEventUpdate(_, spec, event, update)
  if event == CLASS_COLOR_EVENT then return Borders.RefreshClassColor end
  if spec and spec.scope == "group" and GROUP_THREAT_EVENT[event] == true then
    return Borders.UpdateGroupThreat
  end
  return update == UpdateIdentityColor and Borders.Update or update
end

Borders.NoDispatchUpdates = {
  [Borders.Update] = true,
  [Borders.UpdateGroupThreat] = true,
}

Borders.Routes = { events = true, identity = true }
UF.RegisterElement("Borders", Borders)

local function RefreshUnitDispelFrame(frame)
  if frame then
    Borders.Update(frame, "MSUF_A3_DISPEL_SENSOR", frame.MSUFUnitKey)
    return true
  end
  if UF and UF.RefreshBorders then
    UF.RefreshBorders()
  end
  return true
end

ExportPublic("MSUF_RefreshUnitDispelOverlays", RefreshUnitDispelFrame)
--- Deprecated compatibility alias of MSUF_RefreshUnitDispelOverlays.
ExportPublic("MSUF_RefreshUnitDispelOverlay", RefreshUnitDispelFrame)
MSUF.Compat = MSUF.Compat or {}
MSUF.Compat.DeprecatedAliases = MSUF.Compat.DeprecatedAliases or {}
MSUF.Compat.DeprecatedAliases.MSUF_RefreshUnitDispelOverlay = "MSUF_RefreshUnitDispelOverlays"

if UF.RouteCompiler then
  local Compiler = UF.RouteCompiler
  local RouteCache = setmetatable({ directGroupThreat = {} }, { __index = Compiler.Cache })
  local RouteCacheLeaf = Compiler.RouteCacheLeaf
  local function BuildGroupThreatRoute(borderFn, cornerFn, resolvePair)
    return function(self, ev, unit)
      local u = unit or self.MSUFUnitKey
      local borderThreat, cornerThreat = resolvePair(
        self,
        u,
        borderFn and self._msufBorderRuntimeAggroMode or nil,
        cornerFn and self._msufGFCornerPreparedCfg
          and self._msufGFCornerPreparedCfg.runtimeAggroMode or nil)
      if borderFn then borderFn(self, ev, u, borderThreat) end
      if cornerFn then cornerFn(self, ev, u, cornerThreat) end
    end
  end

  local function SharedGroupThreatRoute(borderFn, cornerFn, resolvePair)
    local leaf, key = RouteCacheLeaf(RouteCache.directGroupThreat,
      borderFn, cornerFn, resolvePair, nil, "unit", nil)
    local route = leaf[key]
    if not route then
      route = BuildGroupThreatRoute(borderFn, cornerFn, resolvePair)
      leaf[key] = route
    end
    RouteCache.sharedRoutes[route] = true
    return route
  end

  local function Compile(frame, event, list, target)
    local count = #list
    if frame._msufCoreScope == "group" and GROUP_THREAT_EVENT[event] == true then
      local borders = UF.elements.Borders
      local corners = UF.elements.GroupCornerIndicators
      local borderUpdate = borders and borders.UpdateGroupThreat
      local cornerUpdate = corners and corners.UpdateGroupThreat
      local visuals = MSUF.UFVisuals
      local resolvePair = visuals and visuals.ResolveGroupAggroPair
      local borderFn, cornerFn
      local direct = target == nil and resolvePair ~= nil
      for i = 1, count, 2 do
        local update = list[i]
        if list[i + 1] == true then
          direct = false
          break
        end
        if update == borderUpdate then
          borderFn = update
        elseif update == cornerUpdate then
          cornerFn = update
        else
          direct = false
          break
        end
      end
      if direct == true and (borderFn or cornerFn) then
        return SharedGroupThreatRoute(borderFn, cornerFn, resolvePair)
      end
    end
  end
  UF.RegisterRoute("threat", Compile, 20, GROUP_THREAT_EVENT)
end
