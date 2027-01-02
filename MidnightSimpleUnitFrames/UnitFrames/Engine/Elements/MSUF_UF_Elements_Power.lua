local _, MSUF = ...
local PreparePixelLayoutLeaf = MSUF.Util.PreparePixelLayoutLeaf

local C = MSUF.UFBarTextCommon
local UF = C.UF
if not UF then return end
local Health = UF.Elements and UF.Elements.Health

local CreateFrame = C.CreateFrame or CreateFrame
local UnitPower = C.UnitPower or UnitPower
local UnitPowerMax = C.UnitPowerMax or UnitPowerMax
local UnitPowerType = C.UnitPowerType or UnitPowerType
local UnitHasPowerType = UnitHasPowerType
local UnitPowerPercent = C.UnitPowerPercent or UnitPowerPercent
local ResolveDisplayedPowerIdentity = C.ResolveDisplayedPowerIdentity
local PowerBarColor = C.PowerBarColor or PowerBarColor
local ResolvePowerColor = C.PowerColor
local WHITE = C.WHITE or "Interface\\Buttons\\WHITE8X8"
local SCALE_100 = C.SCALE_100
local CreateLossTrail = C.CreateLossTrail
local CreateLossTrailPool = C.CreateLossTrailPool
local SetBarSmoothing = C.SetBarSmoothing
local SnapBarInterpolation = C.SnapBarInterpolation
local UNIT_SWAP_EVENT = C.UNIT_SWAP_EVENT
local ApplyBackgrounds = C.ApplyBackgrounds
local ApplyBarGradient = C.ApplyBarGradient
local HideBarGradient = C.HideBarGradient
local ExternalFrameWidth = C.ExternalFrameWidth
local InCombatLockdown = C.InCombatLockdown or InCombatLockdown
local tonumber = tonumber
local tostring = tostring
local type = type
local math_floor = math.floor
local math_max = math.max
local math_min = math.min
local issecretvalue = issecretvalue
local GetEffectiveCooldownFrame = MSUF.Require("MSUF_GetEffectiveCooldownFrame", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Power.lua")

local Power = {}
local roundedBorderCallback

function UF.SetRoundedPowerBorderCallback(callback)
  roundedBorderCallback = type(callback) == "function" and callback or nil
end

local POWER_EVENTS = C.POWER_EVENTS
  or { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" }
local POWER_EVENTS_FAST = {
  "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE",
}
local POWER_METADATA_EVENTS = { "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_BAR_SHOW", "UNIT_POWER_BAR_HIDE" }
local EMPTY_EVENTS = {}
-- UnitPowerType's display token can name encounter-specific art (for example
-- POWER_TYPE_VOID_ENERGY). UNIT_POWER_* instead names the numeric resource.
-- Keep these identities separate; unfamiliar resources/events stay unfiltered.
local POWER_EVENT_TOKENS, POWER_EVENT_TYPES = {}, {}
do
  local powerTypes = Enum.PowerType
  local tokens = {
    Mana = "MANA", Rage = "RAGE", Focus = "FOCUS", Energy = "ENERGY",
    ComboPoints = "COMBO_POINTS", Runes = "RUNES", RunicPower = "RUNIC_POWER",
    SoulShards = "SOUL_SHARDS", LunarPower = "LUNAR_POWER", HolyPower = "HOLY_POWER",
    Alternate = "ALTERNATE", Maelstrom = "MAELSTROM", Chi = "CHI", Insanity = "INSANITY",
    BurningEmbers = "BURNING_EMBERS", DemonicFury = "DEMONIC_FURY",
    ArcaneCharges = "ARCANE_CHARGES", Fury = "FURY", Pain = "PAIN", Essence = "ESSENCE",
  }
  for name, token in pairs(tokens) do
    local powerType = powerTypes[name]
    if powerType ~= nil then
      POWER_EVENT_TOKENS[powerType] = token
      POWER_EVENT_TYPES[token] = powerType
    end
  end
end
-- Group power bars never show alternate power, so they skip the BAR_SHOW/HIDE
-- registrations (matches the lean per-unit tracker baseline).
local POWER_EVENTS_GROUP = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
local POWER_SHAPE_MEDIA = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\ClassPower\\"
local DETACHED_SHAPE_TEXTURES = {
  ROUND = {
    fill = POWER_SHAPE_MEDIA .. "power_round_fill.tga",
    bg = POWER_SHAPE_MEDIA .. "power_round_bg.tga",
    edge = POWER_SHAPE_MEDIA .. "power_round_edge.tga",
  },
  CRYSTAL = {
    fill = POWER_SHAPE_MEDIA .. "power_crystal_fill.tga",
    bg = POWER_SHAPE_MEDIA .. "power_crystal_bg.tga",
    edge = POWER_SHAPE_MEDIA .. "power_crystal_edge.tga",
  },
  ORB = {
    fill = POWER_SHAPE_MEDIA .. "pip_circle_fill.tga",
    bg = POWER_SHAPE_MEDIA .. "pip_circle_bg.tga",
    edge = POWER_SHAPE_MEDIA .. "pip_circle_edge.tga",
    vertical = true,
  },
}
local function IsFiniteNumber(value)
  return type(value) == "number" and value == value and (value - value) == 0
end

local function SetPowerBarValue(bar, value, animate)
  -- Opaque combat values cannot be deduplicated, but they must keep the
  -- configured native interpolation: SetValue accepts secret values with an
  -- interpolation mode, and stripping it here turned smoothing off exactly
  -- in combat, where power values are secret.
  local interp = animate == true and bar._msufSmoothInterp or nil
  if interp then
    bar:SetValue(value, interp)
    bar._msufInterpolating = true
  else
    bar:SetValue(value)
    bar._msufInterpolating = nil
  end
end

local function SpecPower(frame)
  return frame and frame.MSUFSpec and frame.MSUFSpec.power or nil
end

-- Establish the shared ownership state before the ClassPower controller loads.
local ownership = {
    playerManaOverride = false, eleMaelstrom = false, shadowMana = false, augEvoker = false,
}
MSUF.ClassPowerOwnership = ownership

function ownership:SetDisplay(playerManaOverride, eleMaelstrom, shadowMana)
    self.playerManaOverride = playerManaOverride
    self.eleMaelstrom = eleMaelstrom
    self.shadowMana = shadowMana
    self.displayMana = playerManaOverride or eleMaelstrom or shadowMana
end

function ownership:SetAug(active)
    self.augEvoker = active
end

function ownership:Subscribe(onChanged)
    self.onChanged = onChanged
end

--- Notification is explicit so Aug entry remains state -> Power -> sensor and
--- exit remains state -> sensor -> Power, including the failed-sensor fallback.
function ownership:NotifyChanged()
    if self.onChanged then self.onChanged(self) end
end

local function OnPowerOwnershipChanged()
  MSUF.Require("MSUF_RefreshPlayerPowerBar", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Power.lua")()
end

ownership:Subscribe(OnPowerOwnershipChanged)

-- Augmentation Evoker renders Ebon Might's remaining duration on the Player
-- Power bar itself: Essence stays the ordinary Class Resource and Mana moves to
-- the Alternative Mana bar. Geometry, media, border and layer therefore stay the
-- ordinary Player Power settings - only value updates, power events and power
-- text are handed to the native AuraContainer that ClassPower mounts on this
-- bar. Ownership is released when the container cannot be created, so the
-- bar falls back to an ordinary Mana bar instead of rendering nothing.
local function PowerShowsEbonMight(frame)
  return frame ~= nil
    and frame.MSUFUnitKey == "player"
    and ownership.augEvoker == true
end

local function ResolveDynamicPowerColor(frame, unit, powerType, token, metaKnown)
  if ResolvePowerColor then
    local r, g, b = ResolvePowerColor(frame, unit, powerType, token, metaKnown)
    if IsFiniteNumber(r) and IsFiniteNumber(g) and IsFiniteNumber(b) then
      return r, g, b
    end
  end
  local power = SpecPower(frame)
  local override = power and power.colors and token ~= nil and power.colors[token] or nil
  if override then
    return override.r, override.g, override.b
  end
  local c = token ~= nil and PowerBarColor and PowerBarColor[token]
  if not c and powerType ~= nil then
    c = PowerBarColor and PowerBarColor[powerType]
  end
  if not c then
    c = PowerBarColor and PowerBarColor.MANA
  end
  return c and c.r or 0.2, c and c.g or 0.45, c and c.b or 1
end

local POWER_TYPE_MANA = Enum and Enum.PowerType and Enum.PowerType.Mana or 0

local function ReadPowerTypeCached(bar, unit, force)
  local displayMana = unit == "player" and ownership.displayMana == true
  if force ~= true and bar and bar._msufPowerTypeKnown == true
    and bar._msufPowerTypeUnit == unit
    and bar._msufPowerDisplayMana == displayMana then
    return bar._msufPowerType, bar._msufPowerToken
  end
  local powerType, token
  if displayMana then
    powerType, token = POWER_TYPE_MANA, "MANA"
  else
    if not UnitPowerType then return nil, nil end
    powerType, token = UnitPowerType(unit)
  end
  local typeSecret = issecretvalue(powerType) == true
  local tokenSecret = issecretvalue(token) == true
  if typeSecret then powerType = nil end
  if tokenSecret then token = nil end
  if typeSecret or tokenSecret then
    if bar then
      bar._msufPowerType = nil
      bar._msufPowerToken, bar._msufPowerEventToken = nil, nil
      bar._msufPowerTypeKnown = nil
      bar._msufPowerTypeUnit = nil
      bar._msufPowerDisplayMana = nil
    end
    return nil, nil, powerType, token
  end
  if bar then
    bar._msufPowerType = powerType
    bar._msufPowerToken = token
    bar._msufPowerEventToken = powerType ~= nil and POWER_EVENT_TOKENS[powerType] or nil
    bar._msufPowerTypeKnown = true
    bar._msufPowerTypeUnit = unit
    bar._msufPowerDisplayMana = displayMana
  end
  return powerType, token
end

-- UNIT_POWER_* carries the resource token that changed. Preserve the cheap
-- mismatch rejection, but let one event through when Class Resources just
-- changed Player's displayed identity and a protected layout refresh is still
-- deferred. The helper is called only for an already-mismatched token.
-- A rejected tick returns true in the sixth slot: the compiled Power ->
-- PowerText route then skips the text, which shows this same resource.
local function CachedDisplayPowerIdentityIsCurrent(bar, unit, eventPowerToken)
  if POWER_EVENT_TYPES[eventPowerToken] == nil then return false end
  if unit ~= "player" then return true end
  return bar._msufPowerDisplayMana == (ownership.displayMana == true)
end

-- Runs fn(snapshot, arg) on a loss trail: every snapshot of a pooled trail, else the trail itself.
local function ForEachTrailSnapshot(trail, fn, arg)
  local pool = trail._msufLossTrailPool
  if pool then
    for i = 1, #pool do fn(pool[i], arg) end
  else
    fn(trail, arg)
  end
end

local function SetSnapshotShown(snapshot, shown)
  snapshot:SetShown(shown and snapshot._msufLossAnimating == true)
end

local function SetSnapshotFrameLevel(snapshot, level)
  snapshot:SetFrameLevel(level)
end

local function SetSnapshotTexture(snapshot, texture)
  if snapshot._msufTexture ~= texture then
    snapshot:SetStatusBarTexture(texture)
    snapshot._msufTexture = texture
  end
end

local function SetShown(frame, shown)
  local bar = frame and frame.targetPowerBar
  if not bar then return end
  if bar._msufShown ~= shown then
    bar._msufShown = shown
    if shown then bar:Show() else bar:Hide() end
  end
  local bg = frame.powerBarBG
  if bg then
    if shown and frame._msufClassPowerOocHidden ~= true and frame._msufPowerBgAlphaZero ~= true then
      bg:Show()
    else
      bg:Hide()
    end
  end
  local trail = frame.powerLossTrail
  if trail then
    ForEachTrailSnapshot(trail, SetSnapshotShown, shown)
  end
end

local function SetRegionShown(region, shown)
  if not region or region._msufShown == shown then return end
  region._msufShown = shown
  if shown then region:Show() else region:Hide() end
end

-- This alpha lane is independent of configured fill/text alpha and never
-- changes Power's enabled state or the Player frame. Bar children (shape edge,
-- gradients and rounded separator) inherit it. Background, modern border and
-- loss trails are siblings, so each receives the same gate. The one alpha of
-- a texture also holds its painted opacity: the background is shown and hidden
-- instead, and the trails return to the bar's opacity.
local function SetClassResourceOocAlpha(region, hidden)
  if not region then return end
  if hidden then
    if region._msufClassResourceOocHidden ~= true then
      region:SetAlpha(0)
      region._msufClassResourceOocHidden = true
    end
  elseif region._msufClassResourceOocHidden == true then
    region:SetAlpha(1)
    region._msufClassResourceOocHidden = nil
  end
end

local function SetClassResourceOocTrail(snapshot, hidden, alpha)
  if not snapshot then return end
  if snapshot._msufClassResourceOocHidden ~= (hidden or nil) then
    local animation = snapshot._msufLossAnimation
    if animation then animation:Stop() end
    snapshot._msufLossAnimating = nil
    snapshot:Hide()
    snapshot._msufClassResourceOocHidden = hidden or nil
  end
  -- ChunkedSetValue may start another snapshot while hidden. Its StatusBar
  -- frame alpha is animated back to 1, but this texture gate stays at zero.
  -- A color paint in Power.Apply opens it, so the gate at its end writes it again.
  local texture = snapshot.GetStatusBarTexture and snapshot:GetStatusBarTexture()
  if texture then texture:SetAlpha(hidden and 0 or alpha) end
end

function Power.SetClassResourceOocHidden(frame, hidden)
  if not frame then return end
  hidden = hidden == true
  if not hidden and frame._msufClassPowerOocHidden ~= true then return end
  local changed = (frame._msufClassPowerOocHidden == true) ~= hidden
  frame._msufClassPowerOocHidden = hidden or nil
  local bar, bg = frame.targetPowerBar, frame.powerBarBG
  SetClassResourceOocAlpha(bar, hidden)
  if bg then bg:SetShown(not hidden and bar._msufShown == true and frame._msufPowerBgAlphaZero ~= true) end
  SetClassResourceOocAlpha(bar and bar.MSUFPowerBorderHost, hidden or frame._msufPowerResourceMissing == true)
  local trail = frame.powerLossTrail
  if trail then
    -- Combat-transition path: iterate inline rather than through ForEachTrailSnapshot.
    local pool = trail._msufLossTrailPool
    local alpha = frame.MSUFSpec.power.alpha or 1
    if pool then
      for i = 1, #pool do SetClassResourceOocTrail(pool[i], hidden, alpha) end
    else
      SetClassResourceOocTrail(trail, hidden, alpha)
    end
  end
  local text = MSUF.UFText
  if text and text.SyncPlayerPowerOocHidden then
    text.SyncPlayerPowerOocHidden(frame, hidden)
  end
  -- The alpha gate leaves the bar shown. Suspend its value stream separately
  -- and let the route compiler retain any other subscribers, including text.
  local spec = frame.MSUFSpec
  if changed and spec and spec.enabled ~= false and spec.power.enabled and spec.power.smooth then
    UF.RefreshFrameUnitEventRouting(frame)
    if not hidden and not frame._msufPowerEbonMight then
      local update = Power.SelectUpdate(frame, spec)
      update(frame, "UNIT_DISPLAYPOWER", "player")
    end
  end
end
UF.SetPlayerPowerClassResourceHidden = Power.SetClassResourceOocHidden

local function HidePowerBorderEdges(bar)
  local edges = bar and bar.MSUFPowerBorderEdges
  if edges then
    for i = 1, 4 do SetRegionShown(edges[i], false) end
  end
  if bar and bar.MSUFPowerBorderHost then
    SetRegionShown(bar.MSUFPowerBorderHost, false)
  end
end

local function HidePowerBorder(bar)
  HidePowerBorderEdges(bar)
  if bar and bar._msufDetachedShapeEdge then
    SetRegionShown(bar._msufDetachedShapeEdge, false)
  end
end

local function NotifyRoundedPowerBorder(frame, enabled)
  if roundedBorderCallback then
    roundedBorderCallback(frame, enabled == true)
  end
end

local function EnsurePowerBorder(bar)
  if not bar then return nil end
  local parent = bar.GetParent and bar:GetParent()
  if not parent then return nil end
  local host = bar.MSUFPowerBorderHost
  if not host then
    host = PreparePixelLayoutLeaf(CreateFrame("Frame", nil, parent))
    if host.EnableMouse then host:EnableMouse(false) end
    bar.MSUFPowerBorderHost = host
  elseif host.GetParent and host:GetParent() ~= parent then
    host:SetParent(parent)
  end
  local edges = bar.MSUFPowerBorderEdges
  if edges and edges._host == host then return edges, host end
  edges = {}
  for i = 1, 4 do
    local edge = PreparePixelLayoutLeaf(host:CreateTexture(nil, "OVERLAY", nil, 6))
    edge:SetColorTexture(0, 0, 0, 1)
    edges[i] = edge
  end
  edges._host = host
  bar.MSUFPowerBorderEdges = edges
  bar._msufPowerBorderThickness = nil
  bar._msufPowerBorderR, bar._msufPowerBorderG, bar._msufPowerBorderB, bar._msufPowerBorderA = nil, nil, nil, nil
  return edges, host
end

local function ApplyPowerBorder(bar, power)
  if not bar then return end
  if bar._msufPowerShapeActive == true then
    HidePowerBorderEdges(bar)
    return
  end
  if bar._msufDetachedShapeEdge then SetRegionShown(bar._msufDetachedShapeEdge, false) end
  local detachedOutline = power and power.detached == true and power.detachedOutline or nil
  local classManaged = detachedOutline ~= nil
  local rawThickness = classManaged and detachedOutline or power and power.borderThickness
  local thickness = math_floor((tonumber(rawThickness) or 0) + 0.5)
  if thickness <= 0 or (not classManaged and not (power and power.borderEnabled == true)) then
    HidePowerBorderEdges(bar)
    return
  end
  if thickness > 8 then thickness = 8 end

  local edges, host = EnsurePowerBorder(bar)
  if not edges then return end
  if host.SetFrameLevel and bar.GetFrameLevel then
    local level = (bar:GetFrameLevel() or 1) + 2
    if host._msufPowerBorderLevel ~= level then
      host:SetFrameLevel(level)
      host._msufPowerBorderLevel = level
    end
  end
  SetRegionShown(host, true)

  local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
  if bar._msufPowerBorderThickness ~= thickness then
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", bar, "TOPLEFT", -thickness, thickness)
    host:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", thickness, -thickness)
    top:ClearAllPoints()
    top:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)
    bottom:ClearAllPoints()
    bottom:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    left:SetWidth(thickness)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    right:SetWidth(thickness)
    bar._msufPowerBorderThickness = thickness
  end

  local r, g, b, a = power.borderR or 0, power.borderG or 0, power.borderB or 0, power.borderA or 1
  if bar._msufPowerBorderR ~= r or bar._msufPowerBorderG ~= g
    or bar._msufPowerBorderB ~= b or bar._msufPowerBorderA ~= a then
    for i = 1, 4 do edges[i]:SetColorTexture(r, g, b, a) end
    bar._msufPowerBorderR, bar._msufPowerBorderG, bar._msufPowerBorderB, bar._msufPowerBorderA = r, g, b, a
  end
  for i = 1, 4 do SetRegionShown(edges[i], true) end
end

local ShapeOutlineAlpha = MSUF.Require("MSUF_UF_ShapeOutlineAlpha", "MSUF_UF_Elements_Power.lua")

local function NormalizeShape(shape)
  shape = tostring(shape or "BAR"):upper()
  if shape == "ROUND" or shape == "CRYSTAL" or shape == "ORB" then return shape end
  return "BAR"
end

local function Number(value, fallback)
  value = tonumber(value)
  if value ~= nil and value == value and (value - value) == 0 then return value end
  return fallback
end

local function RoundPositive(value, fallback)
  value = Number(value, fallback)
  if value < 1 then value = 1 end
  return math_floor(value + 0.5)
end

local function RoundNonNegative(value, fallback)
  value = Number(value, fallback)
  if value < 0 then value = 0 end
  return math_floor(value + 0.5)
end

local function FrameWidth(frame)
  local width = MSUF.Require("MSUF_GetUsableCooldownAnchorSize", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Power.lua")(frame)
  if width and width > 1 then return width end
  return nil
end

local function ClassPowerAnchorWidth()
  local anchor = MSUF.Optional("MSUF_ClassPowerContainer")
  if not (anchor and anchor.GetWidth) then return nil end
  if anchor._msufAnchorOnly == true or anchor._msufOocHidden == true then
    local width = Number(anchor:GetWidth(), nil)
    return width and width > 1 and width or nil
  end
  return FrameWidth(anchor)
end

local function ResolveCooldownWidthFrame(name)
  if type(name) ~= "string" or name == "" then return nil end
  return GetEffectiveCooldownFrame(name) or _G[name]
end

-- External cooldown frames may not be safe to re-measure while protected
-- layouts are locked. Keep the last scale-correct measurement on the actual
-- Power bar so differently scaled Player/Target/Focus frames cannot overwrite
-- one shared cache entry. Outside combat a hidden/unavailable source
-- intentionally falls through to the configured manual width.
local function CachedExternalFrameWidth(name, relativeTo)
  if type(name) ~= "string" or name == "" then return nil end
  local inLockdown = InCombatLockdown and InCombatLockdown() or false
  local cache = relativeTo and relativeTo._msufDetachedExternalWidths
  if inLockdown then
    local cached = cache and Number(cache[name], nil)
    return cached and cached >= 20 and cached or nil
  end
  local width = type(ExternalFrameWidth) == "function" and ExternalFrameWidth(name, relativeTo)
    or FrameWidth(ResolveCooldownWidthFrame(name))
  if relativeTo then
    if width and not cache then
      cache = {}
      relativeTo._msufDetachedExternalWidths = cache
    end
    if width then
      cache[name] = math_floor(width + 0.5)
    elseif cache then
      -- The OOC fallback will now be applied to the physical live bar. Drop
      -- the obsolete external value so a preview opened in combat resolves to
      -- that same fallback instead of resurrecting an older visible width.
      cache[name] = nil
    end
  end
  return width
end

-- Width precedence, widest-reaching source last:
--   1. the Detached width mode, once it names a Cooldown Viewer. Picking a
--      source in that dropdown is a deliberate act, and a later one than the
--      Detached width below - which is seeded automatically the moment power is
--      detached, so it can never stand for "the user chose this". "Manual", the
--      default, resolves to no frame name at all and leaves the rest of this
--      chain byte-identical to what an untouched profile already had.
--   2. a live Class Resource bar, or its controller-maintained hidden anchor,
--      while this frame opted into matching it. That is a local checkbox on the
--      same card as the width slider, so its effect is visible where configured.
--   3. a Detached width configured for this frame.
--   4. the shared Class Resources width mode (Cooldown Viewer source and the
--      predicted class width) as the sync fallback. It lives on another page and
--      silently applies to every unit, so it must not outrank the frame itself.
--   5. the frame width.
local function ResolveDetachedWidth(frame, power)
  -- A preview scene measures against its live frame's bar (Menu2 UnitPreview_Render): live units the scene then scales.
  local bar = frame and (frame._msufSceneWidthReference or frame.targetPowerBar)
  local width = CachedExternalFrameWidth(power.detachedWidthFrameName, bar)
  if width == nil and power.detachedSyncClass == true then
    width = ClassPowerAnchorWidth()
  end
  width = width or Number(power.detachedWidthExplicit, nil)
  if width == nil and power.detachedSyncClass == true then
    width = CachedExternalFrameWidth(power.detachedClassWidthFrameName, bar)
      or Number(power.detachedClassWidth, nil)
  end
  width = width or Number(power.detachedWidth, nil)
  width = width or FrameWidth(frame)
  return RoundPositive(width, 1)
end
Power.ResolveDetachedWidth = ResolveDetachedWidth

local function ResolveDetachedAnchor(frame, power, sample)
  local anchor = MSUF.Optional("MSUF_ClassPowerContainer")
  if power.detachedAnchorClass == true and ClassPowerAnchorWidth() then
    -- A preview scene hangs on its owner's stand-in for the live container, never on a live frame.
    if sample then anchor = frame._msufSceneClassPowerAnchor end
    if anchor then return anchor, "TOP", "BOTTOM" end
  end
  if power.detachedAnchorMode == "LEGACY_TOPLEFT" then
    return nil, "TOPLEFT", "BOTTOMLEFT"
  end
  return nil, "TOP", "BOTTOM"
end

local function ApplyShapeMedia(frame, power, texture)
  local bar = frame and frame.targetPowerBar
  if not bar then return texture or WHITE end
  local shape = NormalizeShape(power and power.shape)
  local media = DETACHED_SHAPE_TEXTURES[shape]
  if media then
    bar._msufPowerShapeActive = true
    bar._msufGlossMaskPath = media.fill
    if bar.SetOrientation then
      -- Preserve a shape's native axis until the user picks a power direction.
      local vertical = media.vertical
      if power.fillOverride then vertical = power.vertical end
      local orientation = vertical and "VERTICAL" or "HORIZONTAL"
      if bar._msufPowerOrientation ~= orientation then
        bar:SetOrientation(orientation)
        bar._msufPowerOrientation = orientation
        bar._msufReverseFill = nil
      end
    end
    local edge = bar._msufDetachedShapeEdge
    if not edge then
      edge = PreparePixelLayoutLeaf(bar:CreateTexture(nil, "OVERLAY", nil, 1))
      bar._msufDetachedShapeEdge = edge
    end
    if edge._msufPowerShapeAnchor ~= bar then
      edge:ClearAllPoints()
      edge:SetAllPoints(bar)
      edge._msufPowerShapeAnchor = bar
    end
    if edge._msufTexture ~= media.edge then
      edge:SetTexture(media.edge)
      edge._msufTexture = media.edge
    end
    local alpha = ShapeOutlineAlpha(power.detachedOutline)
    local r, g, b, a = power.borderR or 0, power.borderG or 0, power.borderB or 0, power.borderA or 1
    if edge._msufR ~= r or edge._msufG ~= g or edge._msufB ~= b or edge._msufA ~= a then
      edge:SetVertexColor(r, g, b, a)
      edge._msufR, edge._msufG, edge._msufB, edge._msufA = r, g, b, a
    end
    if edge._msufAlpha ~= alpha then
      edge:SetAlpha(alpha)
      edge._msufAlpha = alpha
    end
    SetRegionShown(edge, alpha > 0)
    return media.fill
  end

  bar._msufPowerShapeActive = nil
  bar._msufGlossMaskPath = nil
  local edge = bar._msufDetachedShapeEdge
  if edge then SetRegionShown(edge, false) end
  return texture or WHITE
end

local function ApplyBackgroundMedia(frame, power)
  local bg = frame and frame.powerBarBG
  if not bg then return end
  local texture = power and power.backgroundTexture
  local background = power and power.background or nil
  local r = background and background.r or 0
  local g = background and background.g or 0
  local b = background and background.b or 0
  local ba = background and background.a or power and power.backgroundAlpha
    or frame.MSUFSpec and frame.MSUFSpec.backgroundAlpha or 0.72
  local pHidden = type(ba) == "number" and ba <= 0
  frame._msufPowerBgAlphaZero = pHidden or nil
  if pHidden then
    bg:Hide()
  elseif frame.targetPowerBar and frame.targetPowerBar._msufShown ~= false and frame._msufClassPowerOocHidden ~= true then
    bg:Show()
  end
  local media = power and power.detached == true and DETACHED_SHAPE_TEXTURES[NormalizeShape(power.shape)]
  if media then
    -- The plain bar binds its art through BindBackgroundTexture, which keeps only this cache.
    if bg._msufBgTexture ~= media.bg then
      bg:SetTexture(media.bg)
      bg._msufTexture, bg._msufMode = media.bg, nil
    end
    if bg._msufMode ~= "shape" or bg._msufR ~= r or bg._msufG ~= g or bg._msufB ~= b or bg._msufA ~= ba then
      bg:SetVertexColor(r, g, b, ba)
      bg._msufMode = "shape"
      bg._msufR, bg._msufG, bg._msufB = r, g, b
      bg._msufA = ba
    end
    bg._msufBgTexture = media.bg
    bg._msufBgColorTexture = nil
    bg._msufBgR, bg._msufBgG, bg._msufBgB, bg._msufBgA = r, g, b, ba
    return
  end
  if type(texture) == "string" and texture ~= "" then
    if bg._msufTexture ~= texture then
      bg:SetTexture(texture)
      bg._msufTexture = texture
    end
    if bg._msufMode ~= "texture" or bg._msufR ~= r or bg._msufG ~= g or bg._msufB ~= b or bg._msufA ~= ba then
      bg:SetVertexColor(r, g, b, ba)
      bg._msufMode = "texture"
      bg._msufR, bg._msufG, bg._msufB = r, g, b
      bg._msufA = ba
    end
    bg._msufBgTexture = texture
    bg._msufBgColorTexture = nil
    bg._msufBgR, bg._msufBgG, bg._msufBgB, bg._msufBgA = r, g, b, ba
  elseif bg._msufMode ~= "solid" or bg._msufR ~= r or bg._msufG ~= g or bg._msufB ~= b or bg._msufA ~= ba then
    bg:SetColorTexture(r, g, b, ba)
    bg._msufTexture = nil
    bg._msufMode = "solid"
    bg._msufR, bg._msufG, bg._msufB = r, g, b
    bg._msufA = ba
    bg._msufBgTexture = nil
    bg._msufBgColorTexture = true
    bg._msufBgR, bg._msufBgG, bg._msufBgB, bg._msufBgA = r, g, b, ba
  end
end

local function SetPowerFrameLevel(bar, level)
  if not (bar and bar.SetFrameLevel) or bar._msufPowerFrameLevel == level then return end
  local trail = bar._msufPowerLossTrail
  if trail and trail.SetFrameLevel then
    ForEachTrailSnapshot(trail, SetSnapshotFrameLevel, math_max(0, level - 1))
  end
  bar:SetFrameLevel(level)
  bar._msufPowerFrameLevel = level
end

-- Preserve the old offset controls. Once a free Player bar has a real
-- position, its origin is a point in UIParent units, independent of Player.
-- Only the live frame seeds the profile. The editor projects that same point
-- into its private scene, including on deferred scene repaints.
local function FreePlayerPowerPoint(frame, power, point, sample)
  local player = UF.frames.player
  if not player or (sample and not frame._msufSceneClassPowerAnchor) or (not sample and frame ~= player) then return end
  local scale, uiScale = player:GetEffectiveScale(), UIParent:GetEffectiveScale()
  if issecretvalue(scale) or issecretvalue(uiScale) or not scale or not uiScale or scale <= 0 or uiScale <= 0 then return end
  local ratio = scale / uiScale
  local ox, oy = power.detachedOriginX, power.detachedOriginY
  if sample or not (ox and oy) then
    local cx, cy = player:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if issecretvalue(cx) or issecretvalue(cy) or issecretvalue(ux) or issecretvalue(uy)
      or not (cx and cy and ux and uy) then return end
    local dx, dy = cx * ratio - ux, cy * ratio - uy
    if sample then
      if ox and oy then return (ox - dx) / ratio, (oy - dy) / ratio end
      return
    end
    -- A place taken before the scales and Player's own anchor settle would be saved for good.
    if player._msufMissingAnchorName or not UF.Config.ScreenPositionScaleSettled(player) then return end
    local height = player:GetHeight()
    if issecretvalue(height) or not height or height <= 0 then return end
    ox, oy = dx, dy - height * ratio * 0.5
    if point == "TOPLEFT" then
      local width = player:GetWidth()
      if issecretvalue(width) or not width or width <= 0 then return end
      ox = ox - width * ratio * 0.5
    end
    local conf = UF.Config.GetUnitDB("player")
    conf.detachedPowerBarOriginX, conf.detachedPowerBarOriginY = ox, oy
    power.detachedOriginX, power.detachedOriginY = ox, oy
  end
  return ox / ratio, oy / ratio
end

-- The extra Player health bar can stand at this bar's width.
local function PowerWidthChanged(frame)
  if UF.PlayerHP then UF.PlayerHP.FollowWidth("power", frame) end
end

local function LayoutDetached(frame, bar, power, defaultHeight, sample)
  local shape = NormalizeShape(power.shape)
  local size = shape == "ORB"
    and RoundPositive(power.orbSize, power.detachedHeight or defaultHeight or 6) or nil
  local width = size or ResolveDetachedWidth(frame, power)
  local height = size or RoundPositive(power.detachedHeight, defaultHeight or 6)
  local x = math_floor(Number(power.detachedX, 0) + 0.5)
  local y = math_floor(Number(power.detachedY, -4) + 0.5)
  local anchor, point, relativePoint = ResolveDetachedAnchor(frame, power, sample)

  bar:ClearAllPoints()
  bar:SetSize(math_max(1, width), math_max(1, height))
  local lastWidth = bar._msufDetachedWidth
  bar._msufDetachedWidth = width
  local originX, originY
  if power.detachedScreen then
    originX, originY = FreePlayerPowerPoint(frame, power, point, sample)
    bar._msufFreePowerScale = originX and frame:GetScale() or nil
    bar._msufFreePowerOriginX, bar._msufFreePowerOriginY = power.detachedOriginX, power.detachedOriginY
    bar._msufFreePowerX, bar._msufFreePowerY = power.detachedX, power.detachedY
  end
  if sample then bar._msufScenePowerX, bar._msufScenePowerY = originX, originY end
  if originX then
    bar:SetPoint(point, sample and frame or UIParent, "CENTER", originX + x, originY + y)
  else
    bar:SetPoint(point, anchor or frame, relativePoint, x, y)
  end
  if bar.SetFrameLevel and frame.GetFrameLevel then
    local layer = math_min(30, RoundNonNegative(power.detachedLevel, 6))
    local layers = UF and UF.Layers
    local level = layers and layers.FrameElementLevel and layers.FrameElementLevel(frame, layer, 6, 0)
      or ((frame:GetFrameLevel() or 1) + layer)
    SetPowerFrameLevel(bar, level)
  end
  if lastWidth ~= width then PowerWidthChanged(frame) end
  bar._msufDetachedClassAnchor = anchor
  bar._msufDetached = true
  -- A texture layer on the bar carries a copy of its width. A factory batch restamps all layers itself.
  if lastWidth and lastWidth ~= width and not sample and not UF.Surface.batch then
    UF.Surface.OnVisualChanged(frame, "layout")
  end
end

-- Player was placed again: a free bar without its origin, or laid out at another scale, follows once.
-- So does one whose saved place was adapted to another screen height together with Player's.
function Power.SettleFreeLayout(frame)
  local power = frame._msufPowerBarDetached and SpecPower(frame)
  local bar = frame.targetPowerBar
  if power and power.detachedScreen and (bar._msufFreePowerScale ~= frame:GetScale()
      or bar._msufFreePowerOriginX ~= power.detachedOriginX or bar._msufFreePowerOriginY ~= power.detachedOriginY
      or bar._msufFreePowerX ~= power.detachedX or bar._msufFreePowerY ~= power.detachedY) then
    LayoutDetached(frame, bar, power, tonumber(power.height) or 3)
  end
end

-- Width source changes only affect the physical width of an already laid-out
-- detached bar. Keep this path deliberately narrower than Power.Apply: no config
-- compile, element routing, event rebinding, text/media/color work, or protected
-- anchor mutation is needed here.
--
-- Resolve even when the last width stamp matches: outside combat this also
-- clears the per-bar protected fallback cache when a source becomes hidden.
local function RefreshDetachedWidthOnly(frame, bar, power)
  local width = ResolveDetachedWidth(frame, power)
  if bar._msufDetachedWidth ~= width then
    bar:SetWidth(math_max(1, width))
    bar._msufDetachedWidth = width
    PowerWidthChanged(frame)
    NotifyRoundedPowerBorder(frame, bar._msufShown == true)
    -- A texture layer on the bar carries a copy of its width.
    UF.Surface.OnVisualChanged(frame, "layout")
  end
  return true
end

local function DetachedWidthRefreshable(frame, power)
  local bar = frame and frame.targetPowerBar
  if not (bar and power and power.enabled == true and power.detached == true) then return nil end
  if power.shape == "ORB" then return nil end
  return bar
end

function Power.RefreshDetachedExternalWidth(frame, sourceName, power)
  power = power or SpecPower(frame)
  local bar = DetachedWidthRefreshable(frame, power)
  if not bar then return false end

  -- A synced bar consumes two sources: the Detached mode owns the width, and the
  -- Class Resource mode is still its fallback once that source has none. Either
  -- one moving is a reason to re-resolve the whole chain exactly once.
  if power.detachedWidthFrameName ~= sourceName
    and not (power.detachedSyncClass == true and power.detachedClassWidthFrameName == sourceName) then
    return false
  end

  return RefreshDetachedWidthOnly(frame, bar, power)
end

-- The live Class Resource bar and its controller-maintained hidden anchor have
-- no cooldown-width observer. Class Resources calls this on its own show/hide
-- transitions so a synced bar re-resolves the correct width exactly once.
function Power.RefreshDetachedSyncedWidth(frame, power)
  power = power or SpecPower(frame)
  if not (power and power.detachedSyncClass == true) then return false end
  local bar = DetachedWidthRefreshable(frame, power)
  if not bar then return false end
  return RefreshDetachedWidthOnly(frame, bar, power)
end

local function SetColor(frame, force, resolvedPowerType, resolvedToken, resolvedMetaReady, event)
  local bar = frame and frame.targetPowerBar
  if not bar then return end
  local power = SpecPower(frame) or {}
  local mode = power.mode
  local valueSample = event == "MSUF_DEPENDENT_TARGET_POLL"
  if valueSample and not force and bar._msufR ~= nil
    and (mode == "class" or mode == "dark" or mode == "unified" or mode == "static") then
    return
  end
  local r, g, b
  if mode == "dark" or mode == "unified" or mode == "static" then
    r, g, b = power.r, power.g, power.b
  end
  if not (IsFiniteNumber(r) and IsFiniteNumber(g) and IsFiniteNumber(b)) then
    local powerType, token = resolvedPowerType, resolvedToken
    -- A dependent sample already tried to read the type. If both fields
    -- were opaque, use the fallback color without another native read.
    local metaKnown = resolvedMetaReady == true and (valueSample or powerType ~= nil or token ~= nil)
    if mode ~= "class" and resolvedMetaReady ~= true and frame.MSUFUnitKey then
      powerType, token = ReadPowerTypeCached(bar, frame.MSUFUnitKey, true)
      metaKnown = powerType ~= nil or token ~= nil
    end
    r, g, b = ResolveDynamicPowerColor(frame, frame.MSUFUnitKey, powerType, token, metaKnown)
  end
  local a = power.alpha or 1
  if force or bar._msufR ~= r or bar._msufG ~= g or bar._msufB ~= b or bar._msufA ~= a then
    bar:SetStatusBarColor(r, g, b, a)
    bar._msufR, bar._msufG, bar._msufB, bar._msufA = r, g, b, a
    if power.detached and power.textOnDetached then
      local text = MSUF.UFText
      if text and text.RefreshPowerContrast then text.RefreshPowerContrast(frame) end
    end
  end
end

function Power.IsEnabled(frame, spec)
  local power = spec and spec.power
  return power ~= nil and power.enabled == true
end

function Power.GetEvents(frame, spec)
  -- Ebon Might is driven entirely by the native AuraContainer's duration
  -- binding, so this bar needs no power stream of its own.
  if frame and frame._msufPowerEbonMight == true then
    return EMPTY_EVENTS
  end
  local power = spec and spec.power
  if frame and frame._msufClassPowerOocHidden and power and power.smooth then return POWER_METADATA_EVENTS end
  -- Smooth Player bars and realtime text share one power stream.
  if power and power.frequent == true then
    return POWER_EVENTS_FAST
  end
  -- Group members render a normal (mana/rage/energy) power bar; the
  -- alternate-power show/hide stream is a single-frame/boss concern. Dropping
  -- those two registrations per raid member trims the per-frame event set
  -- toward the lean tracker baseline without changing any displayed value.
  if spec and spec.scope == "group" then
    return POWER_EVENTS_GROUP
  end
  return POWER_EVENTS
end

local function SetMissingResource(frame, missing)
  missing = missing or nil
  if frame._msufPowerResourceMissing == missing then return false end
  frame._msufPowerResourceMissing = missing
  local text = MSUF.UFText
  if text and text.SetPowerResourceHidden then text.SetPowerResourceHidden(frame, missing) end
  return true
end

local function ReadMissingResource(frame, unit, powerType)
  if issecretvalue(unit) == true or type(unit) ~= "string" then return false end
  -- Only a sample always has a resource: an opponent that is there shows its own under an open preview too.
  local forced = UF.Preview and UF.Preview.ForcedUnits
  if forced and forced[unit] == true and not MSUF.Secrets.UnitExistsPlain(unit) then return false end
  local token, partialType
  if powerType == nil then
    powerType, token, partialType = ReadPowerTypeCached(frame.targetPowerBar, unit, true)
  end
  local presenceType = powerType or partialType
  if UnitHasPowerType and type(presenceType) == "number" then
    local present = UnitHasPowerType(unit, presenceType)
    if issecretvalue(present) ~= true and type(present) == "boolean" then
      return not present, powerType, token
    end
  end
  local maximum = UnitPowerMax(unit, presenceType)
  return issecretvalue(maximum) ~= true and maximum == 0, powerType, token
end

local function ApplyResourcePresence(frame, power, enabled, ebonMight, sample)
  if enabled and power.hideMissingResource == true and not ebonMight and not sample and not frame._msufPreviewAnimUnitRestore then
    local missing, powerType, token = ReadMissingResource(frame, frame.MSUFUnitKey)
    SetMissingResource(frame, missing)
    return not missing, powerType, token, true
  end
  SetMissingResource(frame, false)
  return enabled
end

function Power.Disable(frame)
  if MSUF.ResourceVisibility then MSUF.ResourceVisibility.Unbind(frame and frame._msufPowerVisibilityHost) end
  SetShown(frame, false)
  HidePowerBorder(frame and frame.targetPowerBar)
  if HideBarGradient and frame then HideBarGradient(frame.powerGradients) end
  if frame and frame.powerGloss then C.HideBarGloss(frame.powerGloss) end
  if frame then
    SetMissingResource(frame, false)
    frame._msufPowerEbonMight = nil
    frame._msufPowerBarDetached = nil
    frame._msufPowerBgDynamic = nil
    if Health and Health.Layout then Health.Layout(frame, frame.MSUFSpec, false) end
  end
  NotifyRoundedPowerBorder(frame, false)
end

local function EnsurePowerLossTrail(frame, bar, spec)
  local trail = frame.powerLossTrail
  if trail then return trail end
  local snapshotCount = frame.MSUFUnitKey == "player" and 12 or 1
  local createTrail = CreateLossTrailPool or CreateLossTrail
  trail = createTrail and createTrail(frame, (spec and spec.texture) or WHITE, 0, snapshotCount) or nil
  if trail then
    local pool = trail._msufLossTrailPool
    if pool then
      for i = 1, #pool do
        pool[i]._msufLossBlendMode = "BLEND"
        pool[i]:SetAllPoints(bar)
        pool[i]:SetStatusBarColor(0.70, 0.90, 1, 1)
      end
    else
      trail:SetAllPoints(bar)
      trail:SetStatusBarColor(0.70, 0.90, 1, 1)
    end
    bar._msufPowerLossTrail = trail
    -- The bar may already hold its level; the layout that follows must still level the new copies.
    bar._msufPowerFrameLevel = nil
    frame.powerLossTrail = trail
  end
  return trail
end

function Power.Create(frame, spec)
  if frame.targetPowerBar then return end
  local bar = PreparePixelLayoutLeaf(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  bar:SetMinMaxValues(0, 100)
  bar:SetValue(0)
  bar:SetStatusBarTexture((spec and spec.texture) or WHITE)
  frame.targetPowerBar = bar
  frame.powerBar = bar
  frame.Power = bar
  frame.power = bar

  -- Keep the background below the sibling loss trail. Anchoring still follows
  -- the StatusBar for embedded and detached geometry.
  local bg = PreparePixelLayoutLeaf((frame._msufHealthVisualRoot or frame):CreateTexture(nil, "BACKGROUND", nil, -1))
  bg:SetAllPoints(bar)
  bg:SetColorTexture(0, 0, 0, spec and spec.backgroundAlpha or 0.72)
  frame.powerBarBG = bg
  frame.powerBg = bg
end

local function ApplyPowerMedia(frame, bar, power, spec, detached)
  local bg = frame.powerBarBG
  if bg then
    bg:ClearAllPoints()
    bg:SetAllPoints(bar)
  end
  local texture = power.texture or spec and spec.texture or WHITE
  if detached then
    texture = ApplyShapeMedia(frame, power, texture)
  else
    ApplyShapeMedia(frame, nil, texture)
  end
  if bar._msufTexture ~= texture then
    bar:SetStatusBarTexture(texture)
    bar._msufTexture = texture
  end
  local trail = frame.powerLossTrail
  if trail then
    ForEachTrailSnapshot(trail, SetSnapshotTexture, texture)
  end
  if bar._msufPowerShapeActive == true then
    ApplyBackgroundMedia(frame, power)
    if frame._msufPowerBgDynamic == true and MSUF.Bars and MSUF.Bars.RefreshPowerBarBackgroundColor then
      MSUF.Bars.RefreshPowerBarBackgroundColor(frame, true)
    end
    if HideBarGradient then HideBarGradient(frame.powerGradients) end
  else
    if ApplyBackgrounds then
      -- As with Health.Apply, a cold spec apply must restore the live texture
      -- even when a secure lifecycle transition left the cache unchanged.
      ApplyBackgrounds(frame, false, true, true)
    else
      ApplyBackgroundMedia(frame, power)
    end
    if ApplyBarGradient then ApplyBarGradient(frame, bar, power.barGradient, "powerGradients") end
  end
  local gloss = power.barGloss
  if frame.powerGloss or (gloss and gloss.enabled) then C.ApplyBarGloss(frame, bar, gloss, "powerGloss", power.alpha) end
  return trail
end

function Power.LayoutInline(frame, bar, power, height)
  local anchor = frame._msufBarLayoutAnchor or frame
  bar:ClearAllPoints()
  if power.embed == false then
    bar:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -1)
    bar:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -1)
  else
    bar:SetPoint("BOTTOMLEFT", anchor, "BOTTOMLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", 0, 0)
  end
  bar:SetHeight(height)
end

local function ApplyPowerOrientationAndFill(frame, bar, trail, power, spec)
  -- ApplyShapeMedia already set the axis for detached shapes.
  if bar.SetOrientation and bar._msufPowerShapeActive ~= true then
    local orientation = power.vertical == true and "VERTICAL" or "HORIZONTAL"
    if bar._msufPowerOrientation ~= orientation then
      bar:SetOrientation(orientation)
      bar._msufPowerOrientation = orientation
      -- Force the reverse-fill block below to re-apply after an axis flip.
      bar._msufReverseFill = nil
    end
  end
  if trail and bar._msufPowerOrientation then
    local pool = trail._msufLossTrailPool
    local count = pool and #pool or 1
    for i = 1, count do
      local snapshot = pool and pool[i] or trail
      if snapshot._msufPowerOrientation ~= bar._msufPowerOrientation then
        snapshot:SetOrientation(bar._msufPowerOrientation)
        snapshot._msufPowerOrientation = bar._msufPowerOrientation
        snapshot._msufReverseFill = nil
      end
    end
  end
  if spec and spec.scope == "group" and (power.powerTenths or bar._msufTenths) then
    MSUF.TextureLayer.PaintGroupTenths(frame, bar, power.powerTenths, bar._msufPowerOrientation == "VERTICAL")
  end
  if bar.SetReverseFill then
    local reverse = power.reverse == true
    if bar._msufReverseFill ~= reverse then
      bar:SetReverseFill(reverse)
      bar._msufReverseFill = reverse
    end
    if trail then
      local pool = trail._msufLossTrailPool
      local count = pool and #pool or 1
      for i = 1, count do
        local snapshot = pool and pool[i] or trail
        if snapshot._msufReverseFill ~= reverse then
          snapshot:SetReverseFill(reverse)
          snapshot._msufReverseFill = reverse
        end
      end
    end
  end
end

function Power.Apply(frame, spec, sample)
  if not frame.targetPowerBar then Power.Create(frame, spec) end
  local bar = frame.targetPowerBar
  frame.Power = bar
  frame.powerBar = bar
  frame.power = bar
  local power = spec and spec.power or {}
  -- Augmentation Evoker renders Ebon Might here instead of a power value. That
  -- is a value/event/text decision only: geometry, media, border and layer stay
  -- the ordinary Player Power configuration below.
  local enabled = power.enabled == true
  local bgAlpha = power.background and type(power.background.a) == "number" and power.background.a
    or power.backgroundAlpha or (spec and spec.backgroundAlpha) or 0.72
  frame._msufPowerBgDynamic = (spec and spec.scope ~= "group" and enabled and power.backgroundMatchHealth == true
    and (type(bgAlpha) ~= "number" or bgAlpha > 0)) and true or nil
  local ebonMight = enabled and PowerShowsEbonMight(frame) or nil
  frame._msufPowerEbonMight = ebonMight
  if not ebonMight and power.chunked == true and not frame.powerLossTrail then
    EnsurePowerLossTrail(frame, bar, spec)
  end
  local h = tonumber(power.height) or 3
  local detached = power.detached == true and true or nil
  frame._msufPowerBarDetached = detached
  if detached then
    LayoutDetached(frame, bar, power, h, sample)
  else
    local wasDetached = bar._msufDetachedWidth
    bar._msufDetachedClassAnchor = nil
    bar._msufDetached = nil
    bar._msufDetachedWidth = nil
    local inlineLevel = frame.GetFrameLevel and ((frame:GetFrameLevel() or 1) + 1) or nil
    if inlineLevel then SetPowerFrameLevel(bar, inlineLevel) end
    Power.LayoutInline(frame, bar, power, h)
    -- Attached again it is as wide as the frame.
    if wasDetached then PowerWidthChanged(frame) end
  end
  local trail = ApplyPowerMedia(frame, bar, power, spec, detached)
  ApplyPowerOrientationAndFill(frame, bar, trail, power, spec)
  bar._msufMinMax = nil
  bar._msufPowerValue = nil
  bar._msufPowerMax = nil
  bar._msufPowerValueUnit = nil
  bar._msufPowerMaxUnit = nil
  bar._msufPowerMaxReady = nil
  bar._msufPowerMaxType = nil
  bar._msufPowerPercentValue = nil
  bar._msufPowerType = nil
  bar._msufPowerEventToken = nil
  bar._msufPowerToken = nil
  bar._msufPowerTypeKnown = nil
  bar._msufPowerTypeUnit = nil
  bar._msufPowerDisplayMana = nil
  if trail then
    local pool = trail._msufLossTrailPool
    local count = pool and #pool or 1
    local lossR = power.lossR or 0.70
    local lossG = power.lossG or 0.90
    local lossB = power.lossB or 1
    for i = 1, count do
      local snapshot = pool and pool[i] or trail
      snapshot:SetStatusBarColor(lossR, lossG, lossB, power.alpha or 1)
    end
  end
  if SetBarSmoothing then
    -- Ebon Might has no "power loss", and the native duration bar owns its own
    -- interpolation, so the carrier keeps neither smoothing nor a loss trail.
    SetBarSmoothing(bar, not ebonMight and power.smooth == true,
      not ebonMight and power.chunked == true, trail)
  end
  local shown, powerType, token, metaReady = ApplyResourcePresence(frame, power, enabled, ebonMight, sample)
  if Health and Health.Layout then Health.Layout(frame, spec, shown) end
  SetColor(frame, true, powerType, token, metaReady)
  SetShown(frame, shown)
  if enabled then
    ApplyPowerBorder(bar, power)
    SetClassResourceOocAlpha(bar.MSUFPowerBorderHost, not shown or frame._msufClassPowerOocHidden == true)
  else
    HidePowerBorder(bar)
    if HideBarGradient then HideBarGradient(frame.powerGradients) end
    if frame.powerGloss then C.HideBarGloss(frame.powerGloss) end
  end
  if ebonMight then
    -- Park the carrier's own fill: Power.Update no longer runs for this bar, so
    -- without this the last Mana value would stay painted underneath the native
    -- duration bar. Background, border and media above stay fully configured.
    if bar._msufMinMax ~= 1 then
      bar:SetMinMaxValues(0, 1)
      bar._msufMinMax = 1
    end
    bar:SetValue(0)
    bar._msufInterpolating = nil
    if trail then
      local pool = trail._msufLossTrailPool
      if pool then
        for i = 1, #pool do pool[i]:Hide() end
      else
        trail:Hide()
      end
    end
    MSUF.Require("MSUF_ClassPower_MountEbonMight", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Power.lua")(bar)
  end
  -- UnitFrames/Engine/MSUF_UF_Factory.lua owns the boss bar geometry and loads
  -- after the elements; a spec applies only once the core has loaded.
  MSUF.Require("ApplyBossPhysicalBarGeometry", "UnitFrames/Engine/Elements/MSUF_UF_Elements_Power.lua", MSUF.UF.Factory)(frame)
  NotifyRoundedPowerBorder(frame, shown)
  if MSUF.ResourceVisibility then MSUF.ResourceVisibility.ConfigurePower(frame) end
  if spec and spec.key == "player" then
    Power.SetClassResourceOocHidden(frame, frame._msufClassPowerOocHidden == true)
  end
end

-- A new unit with the same power still ends the loss trail of the previous unit. Ticks never bring a new unit.
local function EndsPreviousTrail(bar, event, lastUnit, unit)
  return bar._msufLossTrail and (lastUnit ~= unit or UNIT_SWAP_EVENT[event])
end

local function UpdatePercent(frame, event, unit, animate)
  if not (UnitPowerPercent and UnitPowerType and SCALE_100) then return false end
  local bar = frame.targetPowerBar
  -- SetColor used to perform the authoritative non-tick type refresh before
  -- this value read. Preserve that freshness here now that both consumers
  -- share the same result instead of calling ReadPowerTypeCached twice.
  local forceType = animate ~= true
  local powerType, token, colorType, colorToken = ReadPowerTypeCached(bar, unit, forceType)
  if event == "MSUF_DEPENDENT_TARGET_POLL" then
    SetColor(frame, false, powerType or colorType, token or colorToken, true, event)
  end
  local pct = UnitPowerPercent(unit, powerType or 0, true, SCALE_100)
  local secret = issecretvalue(pct) == true
  if not secret and pct == nil then pct = 0 end
  if not secret and not IsFiniteNumber(pct) then pct = 0 end
  if bar._msufMinMax ~= 100 then
    bar:SetMinMaxValues(0, 100)
    bar._msufMinMax = 100
    bar._msufPowerMaxReady = nil
  end
  local cachedPct = bar._msufPowerPercentValue
  if secret or cachedPct ~= pct
    or not animate and EndsPreviousTrail(bar, event, bar._msufPowerPercentUnit, unit) then
    SetPowerBarValue(bar, pct, animate or event == "MSUF_DEPENDENT_TARGET_POLL")
    bar._msufPowerValue = nil
    if secret then
      bar._msufPowerPercentValue = nil
    else
      bar._msufPowerPercentValue = pct
    end
  end
  if not animate then bar._msufPowerPercentUnit = unit end
  local rt = frame._msufTextRuntime
  if rt and rt.powerNeedsPercent == true then
    rt._dispatchPowerPercent = pct
    rt._dispatchPowerPercentReady = true
  elseif rt then
    rt._dispatchPowerPercent = nil
    rt._dispatchPowerPercentReady = nil
  end
  return true, pct, powerType, token
end

local function UpdateAbsolute(frame, event, unit, animate)
  local bar = frame.targetPowerBar
  local powerType, token, colorType, colorToken
  local displayMana = unit == "player" and ownership.displayMana == true
  if animate == true and bar and bar._msufPowerTypeKnown == true
    and bar._msufPowerTypeUnit == unit
    and bar._msufPowerDisplayMana == displayMana then
    powerType, token = bar._msufPowerType, bar._msufPowerToken
  else
    powerType, token, colorType, colorToken = ReadPowerTypeCached(bar, unit, animate ~= true)
  end
  if event == "MSUF_DEPENDENT_TARGET_POLL" then
    SetColor(frame, false, powerType or colorType, token or colorToken, true, event)
  end
  local value
  local maxValue
  local refreshMax = animate ~= true
    or bar._msufPowerMaxReady ~= true
    or bar._msufPowerMaxUnit ~= unit
    or bar._msufPowerMaxType ~= powerType
  if powerType ~= nil then
    value = UnitPower(unit, powerType)
    if refreshMax then maxValue = UnitPowerMax(unit, powerType) else maxValue = bar._msufPowerMax end
  else
    value = UnitPower(unit)
    if refreshMax then maxValue = UnitPowerMax(unit) else maxValue = bar._msufPowerMax end
  end
  local valueSecret = issecretvalue(value) == true
  local maxSecret = issecretvalue(maxValue) == true
  if not valueSecret then
    if type(value) ~= "number" or value ~= value or (value - value) ~= 0 then value = 0 end
  end
  -- The bar needs a range. The text and the cached maximum keep the 0 of a unit without a resource.
  local range = maxValue
  if not maxSecret then
    if type(maxValue) ~= "number" or maxValue ~= maxValue or (maxValue - maxValue) ~= 0 then maxValue = 1 end
    range = maxValue > 0 and maxValue or 1
  end
  local cachedMinMax = bar._msufMinMax
  local maxChanged = false
  if maxSecret then
    if refreshMax then
      bar:SetMinMaxValues(0, maxValue)
      bar._msufMinMax = nil
    end
  else
    maxChanged = cachedMinMax ~= range
    if maxChanged then
      bar:SetMinMaxValues(0, range)
      bar._msufMinMax = range
    end
  end
  local cachedValue = bar._msufPowerValue
  -- A new unit with the same power still ends the loss trail of the previous unit.
  if valueSecret or cachedValue ~= value or bar._msufPowerValueUnit ~= unit
    or not animate and bar._msufLossTrail and UNIT_SWAP_EVENT[event] then
    SetPowerBarValue(bar, value, animate or event == "MSUF_DEPENDENT_TARGET_POLL")
  end
  if valueSecret then
    bar._msufPowerValue = nil
    bar._msufPowerValueUnit = nil
  else
    bar._msufPowerValue = value
    bar._msufPowerValueUnit = unit
  end
  if refreshMax or (not maxSecret and maxChanged) then
    bar._msufPowerMax = maxValue
    bar._msufPowerMaxUnit = unit
    bar._msufPowerMaxReady = true
    bar._msufPowerMaxType = powerType
  end
  bar._msufPowerPercentValue = nil
  return value, maxValue, powerType, token
end

-- hot path: kept whole (perf rule)
local function UpdatePercentPath(frame, event, unit, eventPowerToken)
  unit = unit or (frame and frame.MSUFUnitKey)
  local rt = frame and frame._msufTextRuntime
  if rt and rt._dispatchPowerPercentReady == true then
    rt._dispatchPowerPercent = nil
    rt._dispatchPowerPercentReady = nil
  end
  local bar = frame and frame.targetPowerBar
  local animate = event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
  if not (bar and unit) then return end
  local shown = bar._msufShown
  if shown ~= true and (shown == false or (bar.IsShown and not bar:IsShown())) then return nil, nil, nil, nil, nil, frame._msufPowerResourceMissing end
  if animate and type(eventPowerToken) == "string" and eventPowerToken ~= ""
    and bar._msufPowerTypeKnown == true and bar._msufPowerEventToken ~= nil
    and bar._msufPowerEventToken ~= eventPowerToken
    and CachedDisplayPowerIdentityIsCurrent(bar, unit, eventPowerToken) then return nil, nil, nil, nil, nil, true end
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" and SnapBarInterpolation then
    SnapBarInterpolation(bar)
  end
  local ok, _, powerType, token = UpdatePercent(frame, event, unit, animate)
  if ok then
    if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" then SetColor(frame, false, powerType, token, true) end
    return nil, nil, powerType, token, event == "UNIT_DISPLAYPOWER"
  end
  local value, maxValue, absoluteType, absoluteToken = UpdateAbsolute(frame, event, unit, animate)
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" then SetColor(frame, false, absoluteType, absoluteToken, true) end
  return value, maxValue, absoluteType, absoluteToken, event == "UNIT_DISPLAYPOWER"
end

local POWER_PLAN_PERCENT = 1
local POWER_PLAN_CURRENT = 2
local POWER_PLAN_ABSOLUTE = 3
local POWER_PLAN_CURRENT_PERCENT = 4

-- hot path: kept whole (perf rule)
local function UpdateAbsolutePath(frame, event, unit, eventPowerToken)
  unit = unit or (frame and frame.MSUFUnitKey)
  local rt = frame and frame._msufTextRuntime
  if rt and rt._dispatchPowerPercentReady == true then
    rt._dispatchPowerPercent = nil
    rt._dispatchPowerPercentReady = nil
  end
  local bar = frame and frame.targetPowerBar
  local animate = event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
  if not (bar and unit) then return end
  local shown = bar._msufShown
  if shown ~= true and (shown == false or (bar.IsShown and not bar:IsShown())) then return nil, nil, nil, nil, nil, frame._msufPowerResourceMissing end
  if animate and type(eventPowerToken) == "string" and eventPowerToken ~= ""
    and bar._msufPowerTypeKnown == true and bar._msufPowerEventToken ~= nil
    and bar._msufPowerEventToken ~= eventPowerToken
    and CachedDisplayPowerIdentityIsCurrent(bar, unit, eventPowerToken) then return nil, nil, nil, nil, nil, true end
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" and SnapBarInterpolation then
    SnapBarInterpolation(bar)
  end
  local value, maxValue, powerType, token = UpdateAbsolute(frame, event, unit, animate)
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" then SetColor(frame, false, powerType, token, true) end
  return value, maxValue, powerType, token, event == "UNIT_DISPLAYPOWER"
end

-- hot path: kept whole (perf rule)
local function UpdateCurrentPath(frame, event, unit, eventPowerToken)
  unit = unit or (frame and frame.MSUFUnitKey)
  local rt = frame and frame._msufTextRuntime
  if rt and rt._dispatchPowerPercentReady == true then
    rt._dispatchPowerPercent = nil
    rt._dispatchPowerPercentReady = nil
  end
  local bar = frame and frame.targetPowerBar
  local animate = event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
  if not (bar and unit) then return end
  local shown = bar._msufShown
  if shown ~= true and (shown == false or (bar.IsShown and not bar:IsShown())) then return nil, nil, nil, nil, nil, frame._msufPowerResourceMissing end
  if animate and type(eventPowerToken) == "string" and eventPowerToken ~= ""
    and bar._msufPowerTypeKnown == true and bar._msufPowerEventToken ~= nil
    and bar._msufPowerEventToken ~= eventPowerToken
    and CachedDisplayPowerIdentityIsCurrent(bar, unit, eventPowerToken) then return nil, nil, nil, nil, nil, true end
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" and SnapBarInterpolation then
    SnapBarInterpolation(bar)
  end
  -- CURRENT-only text does not need a percent sample. Drive both the bar and
  -- text from one UnitPower read, with UnitPowerMax cached between its owned
  -- invalidation events.
  local value, _, powerType, token = UpdateAbsolute(frame, event, unit, animate)
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" then SetColor(frame, false, powerType, token, true) end
  return value, nil, powerType, token, event == "UNIT_DISPLAYPOWER"
end

-- Mixed CURRENT+PERCENT formats retain UnitPowerPercent because protected
-- values cannot be divided in Lua. Keeping this as its own compiled route also
-- leaves the overwhelmingly common CURRENT-only path free of format branches.
-- hot path: kept whole (perf rule)
local function UpdateCurrentPercentPath(frame, event, unit, eventPowerToken)
  unit = unit or (frame and frame.MSUFUnitKey)
  local rt = frame and frame._msufTextRuntime
  if rt and rt._dispatchPowerPercentReady == true then
    rt._dispatchPowerPercent = nil
    rt._dispatchPowerPercentReady = nil
  end
  local bar = frame and frame.targetPowerBar
  local animate = event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
  if not (bar and unit) then return end
  local shown = bar._msufShown
  if shown ~= true and (shown == false or (bar.IsShown and not bar:IsShown())) then return nil, nil, nil, nil, nil, frame._msufPowerResourceMissing end
  if animate and type(eventPowerToken) == "string" and eventPowerToken ~= ""
    and bar._msufPowerTypeKnown == true and bar._msufPowerEventToken ~= nil
    and bar._msufPowerEventToken ~= eventPowerToken
    and CachedDisplayPowerIdentityIsCurrent(bar, unit, eventPowerToken) then return nil, nil, nil, nil, nil, true end
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" and SnapBarInterpolation then
    SnapBarInterpolation(bar)
  end
  local ok, _, powerType, token = UpdatePercent(frame, event, unit, animate)
  if not ok then
    local value, maxValue, absoluteType, absoluteToken = UpdateAbsolute(frame, event, unit, animate)
    if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" then SetColor(frame, false, absoluteType, absoluteToken, true) end
    return value, maxValue, absoluteType, absoluteToken, event == "UNIT_DISPLAYPOWER"
  end
  local value
  if powerType ~= nil then value = UnitPower(unit, powerType) else value = UnitPower(unit) end
  if not animate and event ~= "MSUF_DEPENDENT_TARGET_POLL" then SetColor(frame, false, powerType, token, true) end
  return value, nil, powerType, token, event == "UNIT_DISPLAYPOWER"
end

-- Group percent bar with zero power-text consumers: single-pass lane folding
-- UpdatePercentPath + UpdatePercent without the text-runtime handshakes.
-- Behaviour is identical for a frame whose text runtime has no power slots;
-- SelectGroupPowerUpdater swaps back to UpdatePercentPath when slots appear.
local function UpdateGroupPercentPathLean(frame, event, unit, eventPowerToken)
  unit = unit or (frame and frame.MSUFUnitKey)
  local bar = frame and frame.targetPowerBar
  if not (bar and unit) then return end
  local shown = bar._msufShown
  if shown ~= true and (shown == false or (bar.IsShown and not bar:IsShown())) then return end
  local animate = event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT"
  if animate and type(eventPowerToken) == "string" and eventPowerToken ~= ""
    and bar._msufPowerTypeKnown == true and bar._msufPowerEventToken ~= nil
    and bar._msufPowerEventToken ~= eventPowerToken
    and CachedDisplayPowerIdentityIsCurrent(bar, unit, eventPowerToken) then return nil, nil, nil, nil, nil, true end
  if not (UnitPowerPercent and UnitPowerType and SCALE_100) then
    return UpdatePercentPath(frame, event, unit, eventPowerToken)
  end
  if not animate then
    if SnapBarInterpolation then SnapBarInterpolation(bar) end
  end

  local powerType, token = ReadPowerTypeCached(bar, unit, animate ~= true)
  local pct = UnitPowerPercent(unit, powerType or 0, true, SCALE_100)
  local secret = issecretvalue(pct) == true
  if not secret and (type(pct) ~= "number" or pct ~= pct or (pct - pct) ~= 0) then pct = 0 end
  if bar._msufMinMax ~= 100 then
    bar:SetMinMaxValues(0, 100)
    bar._msufMinMax = 100
    bar._msufPowerMaxReady = nil
  end
  if secret or bar._msufPowerPercentValue ~= pct
    or not animate and EndsPreviousTrail(bar, event, bar._msufPowerPercentUnit, unit) then
    SetPowerBarValue(bar, pct, animate)
    bar._msufPowerValue = nil
    if secret then
      bar._msufPowerPercentValue = nil
    else
      bar._msufPowerPercentValue = pct
    end
  end
  if not animate then
    bar._msufPowerPercentUnit = unit
    SetColor(frame, false, powerType, token, true)
  end
  return nil, nil, powerType, token, event == "UNIT_DISPLAYPOWER"
end

local function PowerValuePlan(frame)
  local rt = frame and frame._msufTextRuntime
  if not (rt and (rt.powerSlotCount or 0) > 0) then return POWER_PLAN_PERCENT end
  if rt.powerNeedsCurrent == true and rt.powerNeedsMax == true then return POWER_PLAN_ABSOLUTE end
  if rt.powerNeedsCurrent == true then
    return rt.powerNeedsPercent == true and POWER_PLAN_CURRENT_PERCENT or POWER_PLAN_CURRENT
  end
  return POWER_PLAN_PERCENT
end

--- Scene form: the class colour mode asks the unit's class, so the apply takes the type colours and PaintSample colours.
function Power.SceneApply(frame, spec)
  local power = spec and spec.power
  if not power or power.mode ~= "class" then return Power.Apply(frame, spec, true) end
  -- Restore only the overlay's own field so later colour changes still reach the sample.
  local ownMode = rawget(power, "mode")
  power.mode = "power"
  Power.Apply(frame, spec, true)
  power.mode = ownMode
end

--- Scene form: the bar values and the sample power type's colour, with no client query.
function Power.PaintSample(frame, unit, value, maxValue, powerType, token, animate)
  local bar = frame and frame.targetPowerBar
  if not bar then return false end
  if bar._msufMinMax ~= maxValue then
    bar:SetMinMaxValues(0, maxValue)
    bar._msufMinMax = maxValue
  end
  if animate ~= true then bar._msufDirectValuePlain = nil end
  C.SetBarValuePlain(bar, value, animate == true)
  bar._msufPowerValue = value
  bar._msufPowerValueUnit = unit
  bar._msufPowerMax = maxValue
  bar._msufPowerMaxUnit = unit
  bar._msufPowerMaxReady = true
  bar._msufPowerMaxType = powerType
  bar._msufPowerPercentValue = nil
  SetColor(frame, true, powerType, token, true)
  return true
end

function Power.Update(frame, event, unit, eventPowerToken)
  if frame and frame._msufPowerEbonMight == true then return end
  local spec = frame and frame.MSUFSpec
  if frame and (frame._msufIsGroupFrame == true or (spec and spec.scope == "group")) then
    return UpdatePercentPath(frame, event, unit, eventPowerToken)
  end
  local plan = PowerValuePlan(frame)
  if plan == POWER_PLAN_ABSOLUTE then return UpdateAbsolutePath(frame, event, unit, eventPowerToken) end
  if plan == POWER_PLAN_CURRENT_PERCENT then return UpdateCurrentPercentPath(frame, event, unit, eventPowerToken) end
  if plan == POWER_PLAN_CURRENT then return UpdateCurrentPath(frame, event, unit, eventPowerToken) end
  return UpdatePercentPath(frame, event, unit, eventPowerToken)
end

local POWER_PRESENCE_LAYOUT = { "Power" }

local function RefreshPresenceLayout(frame, spec, shown, event)
  local power = spec.power
  local util = MSUF.Util
  local combat = InCombatLockdown and InCombatLockdown()
  if power.embed ~= false and power.detached ~= true then
    if combat then
      UF.RefreshElements(frame.MSUFUnitKey, POWER_PRESENCE_LAYOUT, "MSUF_POWER_LAYOUT")
    elseif util and util.InCombat and util.InCombat(event) then
      UF.MarkDirty(frame.MSUFUnitKey)
      UF.Factory.EnsureDeferredDriver()
    else
      if Health and Health.Layout then Health.Layout(frame, spec, shown) end
      UF.Factory.ApplyBossPhysicalBarGeometry(frame)
    end
  end
  NotifyRoundedPowerBorder(frame, shown)
end

local function ShowResourcePresence(frame, missing, event)
  local shown = not missing
  local bar = frame.targetPowerBar
  if SetMissingResource(frame, missing) or bar._msufShown ~= shown then
    if missing then C.StopLossTrailAnimation(frame.powerLossTrail) end
    SetShown(frame, shown)
    SetClassResourceOocAlpha(bar.MSUFPowerBorderHost, missing or frame._msufClassPowerOocHidden == true)
    RefreshPresenceLayout(frame, frame.MSUFSpec, shown, event)
  end
end

function Power.SyncPreviewResource(frame, preview)
  local spec = frame.MSUFSpec
  local power = spec and spec.power
  local bar = frame.targetPowerBar
  if not (bar and power and power.enabled and power.hideMissingResource) or frame._msufPowerEbonMight then return end
  local missing = not preview and ReadMissingResource(frame, frame.MSUFUnitKey)
  if not preview then bar._msufShown = nil end
  ShowResourcePresence(frame, missing)
end

local function UpdateResourcePresence(frame, event, unit, eventPowerToken)
  local update = frame._msufPowerPresenceUpdate
  if frame._msufPreviewAnimUnitRestore or event == "MSUF_POWER_LAYOUT"
    or event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT" then
    return update(frame, event, unit, eventPowerToken)
  end
  -- Identity and metadata updates already resolve the numeric power type
  -- while the bar is visible. Hidden bars check presence before reseeding.
  local wasHidden = frame._msufPowerResourceMissing == true
  local value, maximum, powerType, token, metaChanged
  if not wasHidden then
    value, maximum, powerType, token, metaChanged = update(frame, event, unit, eventPowerToken)
  end
  local missing = ReadMissingResource(frame, frame.MSUFUnitKey, powerType)
  ShowResourcePresence(frame, missing, event)
  if missing then return nil, nil, nil, nil, nil, true end
  if wasHidden then
    local reseed = event == "MSUF_DEPENDENT_TARGET_POLL" and "MSUF_UNIT_IDENTITY_SOFT" or event
    return update(frame, reseed, unit, eventPowerToken)
  end
  return value, maximum, powerType, token, metaChanged
end

function Power.SelectEventUpdate(frame, _, event, update)
  if update == UpdateResourcePresence and (event == "UNIT_POWER_UPDATE" or event == "UNIT_POWER_FREQUENT") then
    return frame._msufPowerPresenceUpdate
  end
  return update
end

function Power.SelectUpdate(frame, spec)
  if frame and frame._msufPowerEbonMight == true then
    return Power.Update
  end
  if (spec and spec.scope == "group") or (frame and frame._msufIsGroupFrame == true) then
    -- No power-text consumers -> the folded single-pass lane; any power slot
    -- keeps the generic path that owns the text-runtime percent handshake.
    local rt = frame and frame._msufTextRuntime
    if rt == nil or (rt.powerSlotCount or 0) == 0 then
      return UpdateGroupPercentPathLean
    end
    return UpdatePercentPath
  end
  local plan = PowerValuePlan(frame)
  local update = UpdatePercentPath
  if plan == POWER_PLAN_ABSOLUTE then
    update = UpdateAbsolutePath
  elseif plan == POWER_PLAN_CURRENT_PERCENT then
    update = UpdateCurrentPercentPath
  elseif plan == POWER_PLAN_CURRENT then
    update = UpdateCurrentPath
  end
  if spec and spec.power and spec.power.hideMissingResource == true then
    frame._msufPowerPresenceUpdate = update
    return UpdateResourcePresence
  end
  return update
end

Power.UpdateValue = Power.Update
Power.UpdateValuePlain = Power.Update
Power.UpdateValueStatic = Power.Update
Power.UpdateValueStaticPlain = Power.Update
Power.UpdateValueGroupPercent = UpdatePercentPath
Power.UpdateValueGroupPercentLean = UpdateGroupPercentPathLean
-- Keep both compiled value-source implementations discoverable as immutable
-- element functions for shared Core route prototypes.
Power.UpdateValuePercentPath = UpdatePercentPath
Power.UpdateValueCurrentPath = UpdateCurrentPath
Power.UpdateValueCurrentPercentPath = UpdateCurrentPercentPath
Power.UpdateValueAbsolutePath = UpdateAbsolutePath
function Power.SelectGroupPowerUpdater(frame)
  if not frame then return nil end
  local update = Power.SelectUpdate(frame, frame.MSUFSpec)
  local updateKey = UF._updateKeys and UF._updateKeys.Power
  if updateKey and frame._msufActiveElements and frame._msufActiveElements.Power == true then
    frame[updateKey] = update
  end
  return update
end

Power.Routes = { basic = true, identityBar = true }
Power.Routes.SelectNeeds = Power.SelectGroupPowerUpdater
UF.RegisterElement("Power", Power)

if UF.RouteCompiler then
  local Compiler = UF.RouteCompiler
  local RouteCache = setmetatable({ directPower = {} }, { __index = Compiler.Cache })
  local SharedDirectRoute = Compiler.SharedDirectRoute
  local GetUpdateKey = Compiler.GetUpdateKey
  local SelectElementEventUpdate = Compiler.SelectEventUpdate
  local POWER_EVENTS = {
    UNIT_POWER_UPDATE = true,
    UNIT_POWER_FREQUENT = true,
    UNIT_MAXPOWER = true,
    UNIT_DISPLAYPOWER = true,
  }
  local function BuildFrequentCurrentRoute(barFn, textFn, routeUnitless, target)
    local PowerText = UF.elements.PowerText
    local hotRuntime = PowerText and PowerText._hotRuntime
    local dirtyHealthMask = PowerText and PowerText._dirtyHealthMask or 1
    return function(self, ev, unit, eventPowerToken)
      local u = target
      if not u then
        if routeUnitless == true or issecretvalue(unit) == true or not unit then
          u = self.MSUFUnitKey
        else
          u = unit
        end
      end
      if issecretvalue(eventPowerToken) == true then eventPowerToken = nil end
      local bar = self.targetPowerBar
      local rt = self._msufTextRuntime
      if bar and u and bar._msufShown == true then
        if rt and rt._dispatchPowerPercentReady == true then
          rt._dispatchPowerPercent = nil
          rt._dispatchPowerPercentReady = nil
        end
        if type(eventPowerToken) == "string" and eventPowerToken ~= ""
          and bar._msufPowerTypeKnown == true and bar._msufPowerEventToken ~= nil
          and bar._msufPowerEventToken ~= eventPowerToken
          and CachedDisplayPowerIdentityIsCurrent(bar, u, eventPowerToken) then
          return
        end
        local displayMana = u == "player" and ownership.displayMana == true
        if bar._msufPowerTypeKnown == true
          and bar._msufPowerTypeUnit == u
          and bar._msufPowerDisplayMana == displayMana
          and bar._msufPowerMaxReady == true
          and bar._msufPowerMaxUnit == u
          and bar._msufPowerMaxType == bar._msufPowerType then
          local powerType, token = bar._msufPowerType, bar._msufPowerToken
          local value
          if powerType ~= nil then value = UnitPower(u, powerType) else value = UnitPower(u) end
          local valueSecret = issecretvalue(value) == true
          if not valueSecret then
            if type(value) ~= "number" or value ~= value or (value - value) ~= 0 then value = 0 end
          end
          if valueSecret or bar._msufPowerValue ~= value or bar._msufPowerValueUnit ~= u then
            SetPowerBarValue(bar, value, true)
          end
          if valueSecret then
            bar._msufPowerValue = nil
            bar._msufPowerValueUnit = nil
          else
            bar._msufPowerValue = value
            bar._msufPowerValueUnit = u
          end
          bar._msufPowerPercentValue = nil
          local mask = self._msufTextDirtyMask
          if rt and rt.powerHot == hotRuntime and rt.powerFrequentCurrent
            and (not mask or mask == dirtyHealthMask)
            and self._msufTextPowerTypeKnown == true and self._msufTextPowerTypeUnit == u
            and issecretvalue(powerType) ~= true and issecretvalue(token) ~= true
            and (powerType ~= nil or token ~= nil)
            and self._msufTextPowerType == powerType and self._msufTextPowerToken == token then
            local byType = rt.powerColorByType
            if byType == "STATIC" or (self._msufPowerTextColorInitialized == true
              and ((byType == false and self._msufPowerTextColorType == false)
                or (byType == true and self._msufPowerTextColorType == powerType
                  and self._msufPowerTextColorToken == token))) then
              local slot = rt.powerSlots[1]
              rt.healthMissing = nil
              rt._lastPowerRaw, rt._lastPowerMaxRaw = value, nil
              slot.secretWriter(slot, value, nil, nil, true, rt, valueSecret, false, false)
              return
            end
          end
          textFn(self, ev, u, value, nil, powerType, token, false, valueSecret)
          return
        end
      end
      local power, powerMax, powerType, powerToken, metaChanged, foreign = barFn(self, ev, u, eventPowerToken)
      if foreign ~= true then
        textFn(self, ev, u, power, powerMax, powerType, powerToken, metaChanged)
      end
    end
  end

  local function BuildPowerRoute(barFn, textFn, frequentCurrent, _unusedFollower, routeUnitless, target)
    if frequentCurrent == true then
      return BuildFrequentCurrentRoute(barFn, textFn, routeUnitless, target)
    end
    if target then
      return function(self, ev, _unit, eventPowerToken)
        local power, powerMax, powerType, powerToken, metaChanged, foreign
        if barFn then
          power, powerMax, powerType, powerToken, metaChanged, foreign = barFn(self, ev, target, eventPowerToken)
        end
        if textFn and foreign ~= true then
          textFn(self, ev, target, power, powerMax, powerType, powerToken, metaChanged)
        end
      end
    end
    return function(self, ev, unit, eventPowerToken)
      local u = routeUnitless == true and self.MSUFUnitKey or (unit or self.MSUFUnitKey)
      local power, powerMax, powerType, powerToken, metaChanged, foreign
      if barFn then power, powerMax, powerType, powerToken, metaChanged, foreign = barFn(self, ev, u, eventPowerToken) end
      if textFn and foreign ~= true then textFn(self, ev, u, power, powerMax, powerType, powerToken, metaChanged) end
    end
  end

  local function Compile(frame, event, list, target)
    local barBase = frame[GetUpdateKey("Power")]
    local barUpdate = barBase and Power.SelectEventUpdate(frame, frame.MSUFSpec, event, barBase)
    local textBase = frame[GetUpdateKey("PowerText")]
    local textUpdate = textBase and SelectElementEventUpdate(UF.elements.PowerText, frame, event, textBase) or nil
    local barFn, textFn, routeUnitless
    for i = 1, #list, 2 do
      local update, unitless = list[i], list[i + 1] == true
      if routeUnitless == nil then routeUnitless = unitless elseif routeUnitless ~= unitless then return end
      if update == barUpdate then barFn = update elseif update == textUpdate then textFn = update else return end
    end
    if barFn or textFn then
      local frequentCurrent = event == "UNIT_POWER_FREQUENT"
        and barFn == UpdateCurrentPath
        and textFn == (UF.elements.PowerText and UF.elements.PowerText.UpdateFrequentCurrent)
        or nil
      return SharedDirectRoute(RouteCache.directPower, BuildPowerRoute,
        barFn, textFn, frequentCurrent, nil, routeUnitless, target)
    end
  end
  UF.RegisterRoute("power", Compile, 20, POWER_EVENTS)
end
