local _, MSUF = ...

-- Owns native bar geometry and its frame/bar caches, never payload or queue state.
-- Runtime binds these exact functions once; crossing the module adds no hot-path call.
-- Inputs: runtime's frame width, vertical/reverse flags and normalized anchor modes.
-- Writes: bar layout/layer/parent/orientation caches and the frame overflow host;
-- hpBar geometry is invalidated by apply or its single OnSizeChanged hook.
-- Runtime owns config/value invalidation and calls these painters with the same widgets.
MSUF.UFModuleFactories.PredictionLayout = function(PixelLayoutRegion)
local CreateFrame = CreateFrame
local issecretvalue = issecretvalue
local tonumber = tonumber
local ABSORB_ANCHOR = MSUF.UF.Shared.ABSORB_ANCHOR
local FOLLOW_HP, FOLLOW_HP_OVERFLOW = ABSORB_ANCHOR.FOLLOW_HP, ABSORB_ANCHOR.FOLLOW_HP_OVERFLOW

local function NormalizeAnchorMode(mode, fallback)
  mode = tonumber(mode) or fallback or ABSORB_ANCHOR.RIGHT
  if mode < ABSORB_ANCHOR.LEFT or mode > ABSORB_ANCHOR.REVERSE_FROM_MAX then
    return fallback or ABSORB_ANCHOR.RIGHT
  end
  return mode
end

local function ReverseForMode(mode, hpReverse)
  if mode == FOLLOW_HP or mode == FOLLOW_HP_OVERFLOW then
    return hpReverse == true
  elseif mode == ABSORB_ANCHOR.LEFT then
    return false
  elseif mode == ABSORB_ANCHOR.REVERSE_FROM_MAX then
    return hpReverse ~= true
  end
  return true
end

-- SetParent resets a frame's strata and level to the new parent's, so this must
-- run AFTER any re-parenting and re-apply unconditionally when the parent just
-- changed -- otherwise the cached level below still reports the wanted layer
-- while the widget sits one level lower, and the layout guard never repairs it.
local function SyncBarLayer(frame, hpBar, bar, levelOffset, force)
  if not (frame and hpBar and bar) then
    return
  end
  if bar.SetFrameStrata and frame.GetFrameStrata then
    local strata = frame:GetFrameStrata()
    local cachedStrata = bar._msufFrameStrata
    if issecretvalue(strata) ~= true and strata
      and (force == true or issecretvalue(cachedStrata) == true or cachedStrata ~= strata) then
      bar:SetFrameStrata(strata)
      bar._msufFrameStrata = strata
    end
  end
  if bar.SetFrameLevel and (hpBar.GetFrameLevel or frame.GetFrameLevel) then
    local baseLevel = hpBar.GetFrameLevel and hpBar:GetFrameLevel() or nil
    if baseLevel == nil and frame.GetFrameLevel then
      baseLevel = frame:GetFrameLevel()
    end
    if issecretvalue(baseLevel) ~= true then
      local level = (baseLevel or 1) + levelOffset
      if force == true or bar._msufFrameLevel ~= level then
        bar:SetFrameLevel(level)
        bar._msufFrameLevel = level
      end
    end
  end
end

local function PredictionLayerCurrent(frame, hpBar, bar, levelOffset)
  if bar.SetFrameStrata and frame.GetFrameStrata then
    local strata = frame:GetFrameStrata()
    local cachedStrata = bar._msufFrameStrata
    if issecretvalue(strata) ~= true and strata
      and (issecretvalue(cachedStrata) == true or cachedStrata ~= strata) then
      return false
    end
  end
  if bar.SetFrameLevel and (hpBar.GetFrameLevel or frame.GetFrameLevel) then
    local baseLevel = hpBar.GetFrameLevel and hpBar:GetFrameLevel() or nil
    if baseLevel == nil and frame.GetFrameLevel then
      baseLevel = frame:GetFrameLevel()
    end
    if issecretvalue(baseLevel) ~= true
      and bar._msufFrameLevel ~= (baseLevel or 1) + levelOffset then
      return false
    end
  end
  return true
end

local function StatusTexture(bar)
  if not (bar and bar.GetStatusBarTexture) then
    return nil
  end
  local tex = bar._msufPredictionStatusTexture
  if not tex then
    tex = bar:GetStatusBarTexture()
    bar._msufPredictionStatusTexture = tex
  end
  return tex
end

local function VisibleFollowBar(cfg, bar, healMode)
  if not (cfg and cfg.heal == true and bar and bar._msufShown == true) then return nil end
  local mode = healMode or NormalizeAnchorMode(cfg.healAnchorMode, FOLLOW_HP)
  if mode ~= FOLLOW_HP and mode ~= FOLLOW_HP_OVERFLOW then return nil end
  return bar
end

local function SyncClipHost(bar, shown)
  local oldHost = bar._msufClipHost
  local newHost = shown and bar._msufCurrentParent or nil
  if newHost and not newHost._msufIsClipHost then
    newHost = nil
  end
  if oldHost == newHost then
    return
  end
  if oldHost then
    local n = (oldHost._msufClipActiveCount or 1) - 1
    if n <= 0 then
      oldHost._msufClipActiveCount = 0
      if oldHost.Hide then oldHost:Hide() end
    else
      oldHost._msufClipActiveCount = n
    end
  end
  bar._msufClipHost = newHost
  if newHost then
    local n = (newHost._msufClipActiveCount or 0) + 1
    newHost._msufClipActiveCount = n
    if n == 1 and newHost.Show then newHost:Show() end
  end
end

local function SetParentCached(bar, parent)
  if not (bar and parent and bar.GetParent) then
    return false
  end
  bar._msufCurrentParent = parent
  if bar:GetParent() == parent then
    if bar._msufShown == true then SyncClipHost(bar, true) end
    return false
  end
  bar:SetParent(parent)
  if bar._msufShown == true then SyncClipHost(bar, true) end
  return true
end

-- The HP bar's own size changes only on layout/apply -- never on a combat
-- event -- so measuring it inside the per-event layout guard is pure overhead.
local function InvalidateHpGeometry(hpBar)
  if hpBar then hpBar._msufPredGeomReady = nil end
end

local EnsureOverflowClip

-- A bar that starts at the fill edge has no second anchor on the fill axis, so it carries the HP bar's own length.
-- Returns whether the shared overflow clip has to follow.
local function ResizeFollowBar(bar, width, height)
  if not bar then return end
  local mode, key, vertical = bar._msufHealAbsorbMode, "_msufHealAbsorbWidth", bar._msufHealAbsorbVertical
  if not mode then mode, key, vertical = bar._msufPredictionMode, "_msufPredictionWidth", bar._msufPredictionVertical end
  if mode ~= FOLLOW_HP and mode ~= FOLLOW_HP_OVERFLOW then return end
  local along = vertical and height or width
  if along <= 0 or bar[key] == along then return end
  bar[key] = along
  if vertical then bar:SetHeight(along) else bar:SetWidth(along) end
  return mode == FOLLOW_HP_OVERFLOW
end

local function OnHpGeometryChanged(hpBar, width, height)
  hpBar._msufPredGeomReady = nil
  local frame = hpBar._msufPredOwner
  if frame and (frame.hpBar or frame.Health) == hpBar
    and not (issecretvalue(width) or issecretvalue(height)) and width and height then
    -- A switched-off bar gets its length from the apply that switches it on.
    local overflow
    if frame._msufPredictionHealActive then overflow = ResizeFollowBar(frame.incomingHealBar, width, height) end
    if frame._msufPredictionAbsorbActive then overflow = ResizeFollowBar(frame.absorbBar, width, height) or overflow end
    if frame._msufPredictionHealAbsorbActive then overflow = ResizeFollowBar(frame.healAbsorbBar, width, height) or overflow end
    if overflow then
      local vertical = frame._msufPredictionVertical == true
      EnsureOverflowClip(frame, hpBar, vertical, frame._msufPredictionHpReverse == true, vertical and height or width)
    end
  end
  frame = hpBar._msufPredShieldOwner
  if not frame or (frame.hpBar or frame.Health) ~= hpBar then return end
  local shield, heal = frame.absorbBar, frame.incomingHealBar
  if not shield or not shield._msufShown or not heal or not heal._msufShown
    or shield._msufPredictionFollowBar ~= heal then return end
  if not issecretvalue or issecretvalue(width) or issecretvalue(height) or not width or not height then return end
  hpBar._msufPredGeomW = width > 0 and width or nil
  hpBar._msufPredGeomH = height > 0 and height or nil
  hpBar._msufPredGeomReady = true
  -- An embedded power inset can change without another prediction event.
  local vertical = shield._msufPredictionVertical
  local cross = vertical and width or height
  if cross <= 0 or shield._msufPredictionHeight == cross then return end
  shield._msufPredictionHeight = cross
  if vertical then shield:SetWidth(cross) else shield:SetHeight(cross) end
end

local function EnsureHpGeometryHook(hpBar, frame)
  if not hpBar then return end
  hpBar._msufPredOwner = frame
  if hpBar._msufPredGeomHooked == true or not hpBar.HookScript then return end
  hpBar._msufPredGeomHooked = true
  hpBar:HookScript("OnSizeChanged", OnHpGeometryChanged)
end

-- Native child clipping can cut off the health bar's own fill at fractional
-- screen coordinates. Clip the prediction children at the same bounds instead.
local function PreparePredictionClip(frame, healMode, absorbMode, isolateHealth)
  local hpBar = frame.hpBar or frame.Health
  if not hpBar or not hpBar.SetClipsChildren then return end
  if not ((frame.incomingHealBar and healMode == FOLLOW_HP)
    or (frame.absorbBar and absorbMode == FOLLOW_HP)
    or (frame.healAbsorbBar and frame._msufPredictionHealAbsorbMode == FOLLOW_HP)) then return end
  if isolateHealth then
    if frame._msufPredictionClip then return end
    local clip = PixelLayoutRegion(CreateFrame("Frame", nil, hpBar))
    clip:EnableMouse(false)
    clip:SetAllPoints(hpBar)
    clip:SetClipsChildren(true)
    clip._msufIsClipHost = true
    clip._msufClipActiveCount = 0
    if clip.Hide then clip:Hide() end
    frame._msufPredictionClip = clip
  elseif not hpBar._msufPredictionClipsChildren then
    hpBar:SetClipsChildren(true)
    hpBar._msufPredictionClipsChildren = true
  end
end

-- Overlay StatusBars fill along the same axis as the HP bar. Orientation is a
-- set-once native flag; the swipe below re-applies reverse fill after any axis
-- flip because SetOrientation can reset it on some clients.
local function ApplyOverlayOrientation(bar, vertical)
  if not bar.SetOrientation then return end
  local orientation = vertical and "VERTICAL" or "HORIZONTAL"
  if bar._msufPredictionBarOrientation ~= orientation then
    bar:SetOrientation(orientation)
    bar._msufPredictionBarOrientation = orientation
    bar._msufReverseFill = nil
  end
end

-- ApplyOverlayOrientation rationale: docs/uf-responsibility-notes.md.
local OVERFLOW_ALLOWANCE = 0.05
local OVERFLOW_CROSS_MARGIN = 250

EnsureOverflowClip = function(frame, hpBar, vertical, reverse, alongSize)
  local clip = frame._msufPredictionOverflowClip
  if not clip then
    if not CreateFrame or frame._msufPredictionOverflowUnsupported == true then return nil end
    local created = PixelLayoutRegion(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
    -- Without native clipping the host cannot bound anything, so keep the
    -- previous behaviour (parent straight to the frame) instead of adding an
    -- inert layer, and stop rebuilding a host that can never work.
    if not (created and created.SetClipsChildren) then
      frame._msufPredictionOverflowUnsupported = true
      return nil
    end
    if created.EnableMouse then created:EnableMouse(false) end
    created:SetClipsChildren(true)
    created._msufIsClipHost = true
    created._msufClipActiveCount = 0
    if created.Hide then created:Hide() end
    clip = created
    frame._msufPredictionOverflowClip = clip
  end

  if clip.SetFrameLevel and hpBar.GetFrameLevel then
    local baseLevel = hpBar:GetFrameLevel()
    if issecretvalue(baseLevel) ~= true and clip._msufOverflowLevel ~= baseLevel then
      clip:SetFrameLevel(baseLevel or 1)
      clip._msufOverflowLevel = baseLevel
    end
  end

  local allowance = (tonumber(alongSize) or 0) * OVERFLOW_ALLOWANCE
  if clip._msufOverflowAnchor == hpBar
    and clip._msufOverflowVertical == vertical
    and clip._msufOverflowReverse == reverse
    and clip._msufOverflowAllowance == allowance then
    return clip
  end
  clip._msufOverflowAnchor = hpBar
  clip._msufOverflowVertical = vertical
  clip._msufOverflowReverse = reverse
  clip._msufOverflowAllowance = allowance

  clip:ClearAllPoints()
  local margin = OVERFLOW_CROSS_MARGIN
  if vertical then
    -- Fill axis is vertical: the allowance sits at the fill end (top for a
    -- bottom->top HP bar, bottom when reversed).
    if reverse then
      clip:SetPoint("TOPLEFT", hpBar, "TOPLEFT", -margin, 0)
      clip:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", margin, -allowance)
    else
      clip:SetPoint("TOPLEFT", hpBar, "TOPLEFT", -margin, allowance)
      clip:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", margin, 0)
    end
  elseif reverse then
    clip:SetPoint("TOPLEFT", hpBar, "TOPLEFT", -allowance, margin)
    clip:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", 0, -margin)
  else
    clip:SetPoint("TOPLEFT", hpBar, "TOPLEFT", 0, margin)
    clip:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", allowance, -margin)
  end
  return clip
end

-- Hot-path guards read the host without building or moving it; a still missing
-- host simply reports a stale layout and lets LayoutBar create it.
local function OverflowParent(frame)
  return frame._msufPredictionOverflowClip or frame._msufHealthVisualRoot or frame
end

-- Share the cached HP extent and follow geometry between the painter and its guard.
local function BarGeometry(frame, hpBar, mode, followBar, height, offsetY)
  if hpBar._msufPredGeomReady ~= true then
    local w = hpBar.GetWidth and hpBar:GetWidth()
    local h = hpBar.GetHeight and hpBar:GetHeight()
    if not w or w <= 0 then w = nil end
    if not h or h <= 0 then h = nil end
    hpBar._msufPredGeomW = w
    hpBar._msufPredGeomH = h
    hpBar._msufPredGeomReady = true
  end
  local vertical = frame._msufPredictionVertical == true
  local width
  if vertical then
    width = hpBar._msufPredGeomH or 1
  else
    width = hpBar._msufPredGeomW or frame._msufPredictionFrameWidth or 1
  end
  height = height or 0
  offsetY = offsetY or 0
  if mode ~= FOLLOW_HP and mode ~= FOLLOW_HP_OVERFLOW then
    return width, vertical, nil, nil, height, offsetY
  end
  if not followBar then
    local texture = hpBar._msufPredictionStatusTexture or StatusTexture(hpBar)
    return width, vertical, texture, nil, height, offsetY
  end

  -- Only the fill endpoint follows the heal. Keep the cross axis relative to HP.
  local texture = followBar._msufPredictionStatusTexture or StatusTexture(followBar)
  if not texture then
    hpBar._msufPredShieldOwner = nil
    return width, vertical, StatusTexture(hpBar), followBar, height, offsetY
  end
  -- A fixed shield can match HP exactly, so update ownership even on a cache hit.
  if height == 0 and (followBar._msufPredictionHeight or 0) > 0 then
    if hpBar._msufPredShieldOwner ~= frame then hpBar._msufPredShieldOwner = frame end
    if vertical then height = hpBar._msufPredGeomW or 1
    else height = hpBar._msufPredGeomH or 1 end
  elseif hpBar._msufPredShieldOwner then
    hpBar._msufPredShieldOwner = nil
  end
  return width, vertical, texture, followBar, height, offsetY - (followBar._msufPredictionOffsetY or 0)
end

-- "Follow HP (overflow)" draws past the frame on purpose and stays unmasked, every other bar takes the frame's shape. Runs only where
-- a bar is laid out anew; the element's apply announces it.
local function NoteShape(frame, bar, free)
  if bar._msufPredictionShapeFree ~= free then
    bar._msufPredictionShapeFree, frame._msufPredictionShapeChanged = free, true
  end
end

-- hot path: kept whole (perf rule)
local function LayoutBar(frame, bar, levelOffset, mode, reverse, followBar, height, offsetY)
  local hpBar = frame.hpBar or frame.Health
  if not (bar and hpBar) then
    return
  end
  local width, vertical, follow, followBar, height, offsetY =
    BarGeometry(frame, hpBar, mode, followBar, height, offsetY)
  local anchorTarget = follow or hpBar
  local parent = frame._msufPredictionClip or hpBar
  if mode == FOLLOW_HP_OVERFLOW then
    parent = EnsureOverflowClip(frame, hpBar, vertical,
      frame._msufPredictionHpReverse == true, width) or frame._msufHealthVisualRoot or frame
  end
  local parentCurrent = not bar.GetParent or bar:GetParent() == parent

  local layoutCurrent = bar._msufPredictionMode == mode
    and bar._msufPredictionReverse == reverse
    and bar._msufPredictionFollowBar == followBar
    and bar._msufPredictionAnchorTarget == anchorTarget
    and bar._msufPredictionWidth == width
    and bar._msufPredictionParent == parent
    and bar._msufPredictionLevelOffset == levelOffset
    and bar._msufPredictionHeight == height
    and bar._msufPredictionOffsetY == offsetY
    and bar._msufPredictionVertical == vertical
    and bar._msufReverseFill == reverse
    and parentCurrent
  if layoutCurrent and PredictionLayerCurrent(frame, hpBar, bar, levelOffset) then
    return
  end

  local parentChanged = SetParentCached(bar, parent)
  SyncBarLayer(frame, hpBar, bar, levelOffset, parentChanged)
  if bar._msufPredictionMode ~= mode
    or bar._msufPredictionReverse ~= reverse
    or bar._msufPredictionFollowBar ~= followBar
    or bar._msufPredictionAnchorTarget ~= anchorTarget
    or bar._msufPredictionWidth ~= width
    or bar._msufPredictionParent ~= parent
    or bar._msufPredictionLevelOffset ~= levelOffset
    or bar._msufPredictionHeight ~= height
    or bar._msufPredictionOffsetY ~= offsetY
    or bar._msufPredictionVertical ~= vertical
    or parentChanged then
    bar:ClearAllPoints()
    if vertical then
      -- Vertical fill rotates the horizontal layout 90 degrees. Along-axis is
      -- height (fills bottom->top, or top->bottom when reverse); cross-axis is
      -- width. The `height` param (stripe thickness) maps to width and `offsetY`
      -- becomes a horizontal (cross-axis) nudge.
      if follow then
        bar:SetHeight(width)
        if height > 0 then
          bar:SetWidth(height)
          if reverse then
            bar:SetPoint("TOP", follow, "BOTTOM", offsetY, 0)
          else
            bar:SetPoint("BOTTOM", follow, "TOP", offsetY, 0)
          end
        elseif reverse then
          bar:SetPoint("TOPLEFT", follow, "BOTTOMLEFT", offsetY, 0)
          bar:SetPoint("TOPRIGHT", follow, "BOTTOMRIGHT", offsetY, 0)
        else
          bar:SetPoint("BOTTOMLEFT", follow, "TOPLEFT", offsetY, 0)
          bar:SetPoint("BOTTOMRIGHT", follow, "TOPRIGHT", offsetY, 0)
        end
      elseif height > 0 then
        bar:SetWidth(height)
        bar:SetPoint("BOTTOM", hpBar, "BOTTOM", offsetY, 0)
        bar:SetPoint("TOP", hpBar, "TOP", offsetY, 0)
      elseif offsetY ~= 0 then
        bar:SetPoint("TOPLEFT", hpBar, "TOPLEFT", offsetY, 0)
        bar:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", offsetY, 0)
      else
        bar:SetAllPoints(hpBar)
      end
    elseif follow then
      bar:SetWidth(width)
      if height > 0 then
        bar:SetHeight(height)
        if reverse then
          bar:SetPoint("RIGHT", follow, "LEFT", 0, offsetY)
        else
          bar:SetPoint("LEFT", follow, "RIGHT", 0, offsetY)
        end
      elseif reverse then
        bar:SetPoint("TOPRIGHT", follow, "TOPLEFT", 0, offsetY)
        bar:SetPoint("BOTTOMRIGHT", follow, "BOTTOMLEFT", 0, offsetY)
      else
        bar:SetPoint("TOPLEFT", follow, "TOPRIGHT", 0, offsetY)
        bar:SetPoint("BOTTOMLEFT", follow, "BOTTOMRIGHT", 0, offsetY)
      end
    elseif height > 0 then
      bar:SetHeight(height)
      bar:SetPoint("LEFT", hpBar, "LEFT", 0, offsetY)
      bar:SetPoint("RIGHT", hpBar, "RIGHT", 0, offsetY)
    elseif offsetY ~= 0 then
      bar:SetPoint("TOPLEFT", hpBar, "TOPLEFT", 0, offsetY)
      bar:SetPoint("BOTTOMRIGHT", hpBar, "BOTTOMRIGHT", 0, offsetY)
    else
      bar:SetAllPoints(hpBar)
    end
    NoteShape(frame, bar, mode == FOLLOW_HP_OVERFLOW)
    bar._msufPredictionMode = mode
    bar._msufPredictionReverse = reverse
    if bar._msufPredictionFollowBar and not followBar then hpBar._msufPredShieldOwner = nil end
    bar._msufPredictionFollowBar = followBar
    bar._msufPredictionAnchorTarget = anchorTarget
    bar._msufPredictionWidth = width
    bar._msufPredictionParent = parent
    bar._msufPredictionLevelOffset = levelOffset
    bar._msufPredictionHeight = height
    bar._msufPredictionOffsetY = offsetY
    bar._msufPredictionVertical = vertical
  end
  ApplyOverlayOrientation(bar, vertical)
  if bar.SetReverseFill and bar._msufReverseFill ~= reverse then
    bar:SetReverseFill(reverse)
    bar._msufReverseFill = reverse
  end
end

-- Keep cache hits in the event entry point. On a miss, pass the original
-- settings to the painter so the heal offset is subtracted only once.
local function LayoutBarIfNeeded(frame, bar, levelOffset, mode, reverse, followBar, height, offsetY, skipLayerCheck, checkOnly)
  local hpBar = frame and (frame.hpBar or frame.Health)
  if not (bar and hpBar) then
    if checkOnly then return false end
    return
  end
  local width, vertical, follow, source, thickness, shift =
    BarGeometry(frame, hpBar, mode, followBar, height, offsetY)
  local anchorTarget = follow or hpBar
  local parent = (mode == FOLLOW_HP_OVERFLOW) and OverflowParent(frame) or frame._msufPredictionClip or hpBar
  local current
  if bar._msufPredictionMode ~= mode
    or bar._msufPredictionReverse ~= reverse
    or bar._msufPredictionFollowBar ~= source
    or bar._msufPredictionAnchorTarget ~= anchorTarget
    or bar._msufPredictionWidth ~= width
    or bar._msufPredictionParent ~= parent
    or bar._msufPredictionLevelOffset ~= levelOffset
    or bar._msufPredictionHeight ~= thickness
    or bar._msufPredictionOffsetY ~= shift
    or bar._msufPredictionVertical ~= vertical
    or bar._msufReverseFill ~= reverse then
    current = false
  elseif skipLayerCheck == true and bar._msufFrameLevel ~= nil then
    current = true
  else
    current = (not bar.GetParent or bar:GetParent() == parent)
      and PredictionLayerCurrent(frame, hpBar, bar, levelOffset)
  end
  if checkOnly then return current end
  if not current then
    LayoutBar(frame, bar, levelOffset, mode, reverse, followBar, height, offsetY)
  end
end

local function PredictionLayoutCurrent(frame, bar, levelOffset, mode, reverse, followBar, height, offsetY, skipLayerCheck)
  return LayoutBarIfNeeded(frame, bar, levelOffset, mode, reverse, followBar, height, offsetY, skipLayerCheck, true)
end

local function LayoutHealAbsorbBar(frame, bar, levelOffset, hpReverse, mode, height, offsetY)
  local hpBar = frame and (frame.hpBar or frame.Health)
  if not (bar and hpBar) then
    return
  end
  mode = mode or FOLLOW_HP
  height = height or 0
  offsetY = offsetY or 0
  if mode ~= FOLLOW_HP then
    bar._msufHealAbsorbMode = nil
    return LayoutBar(frame, bar, levelOffset, mode, ReverseForMode(mode, hpReverse), nil, height, offsetY)
  end
  local parent = frame._msufPredictionClip or hpBar
  local hpTexture = hpBar._msufPredictionStatusTexture or StatusTexture(hpBar) or hpBar
  local width, vertical = BarGeometry(frame, hpBar)
  local reverse = hpReverse ~= true

  local layoutCurrent = bar._msufHealAbsorbAnchorTarget == hpTexture
    and bar._msufHealAbsorbMode == mode
    and bar._msufHealAbsorbWidth == width
    and bar._msufHealAbsorbHpReverse == hpReverse
    and bar._msufHealAbsorbParent == parent
    and bar._msufHealAbsorbLevelOffset == levelOffset
    and bar._msufHealAbsorbHeight == height
    and bar._msufHealAbsorbOffsetY == offsetY
    and bar._msufHealAbsorbVertical == vertical
    and bar._msufReverseFill == reverse
  if layoutCurrent and bar.GetParent and bar:GetParent() ~= parent then
    layoutCurrent = false
  end
  if layoutCurrent and not PredictionLayerCurrent(frame, hpBar, bar, levelOffset) then
    layoutCurrent = false
  end
  if layoutCurrent then
    return
  end

  local parentChanged = SetParentCached(bar, parent)
  SyncBarLayer(frame, hpBar, bar, levelOffset, parentChanged)

  if bar._msufHealAbsorbAnchorTarget ~= hpTexture
    or bar._msufHealAbsorbMode ~= mode
    or bar._msufHealAbsorbWidth ~= width
    or bar._msufHealAbsorbHpReverse ~= hpReverse
    or bar._msufHealAbsorbParent ~= parent
    or bar._msufHealAbsorbHeight ~= height
    or bar._msufHealAbsorbOffsetY ~= offsetY
    or bar._msufHealAbsorbVertical ~= vertical
    or parentChanged then
    bar:ClearAllPoints()
    if vertical then
      -- Vertical mirror: the heal-absorb overlay tracks the HP fill edge on the
      -- fill axis (bottom for bottom->top HP, top for top->bottom HP). `height`
      -- (thickness) becomes width and `offsetY` a horizontal nudge.
      bar:SetHeight(width)
      if height > 0 then
        bar:SetWidth(height)
        if hpReverse == true then
          bar:SetPoint("BOTTOM", hpTexture, "BOTTOM", offsetY, 0)
        else
          bar:SetPoint("TOP", hpTexture, "TOP", offsetY, 0)
        end
      elseif hpReverse == true then
        bar:SetPoint("BOTTOMLEFT", hpTexture, "BOTTOMLEFT", offsetY, 0)
        bar:SetPoint("BOTTOMRIGHT", hpTexture, "BOTTOMRIGHT", offsetY, 0)
      else
        bar:SetPoint("TOPLEFT", hpTexture, "TOPLEFT", offsetY, 0)
        bar:SetPoint("TOPRIGHT", hpTexture, "TOPRIGHT", offsetY, 0)
      end
    else
      bar:SetWidth(width)
      if height > 0 then
        bar:SetHeight(height)
        if hpReverse == true then
          bar:SetPoint("LEFT", hpTexture, "LEFT", 0, offsetY)
        else
          bar:SetPoint("RIGHT", hpTexture, "RIGHT", 0, offsetY)
        end
      elseif hpReverse == true then
        bar:SetPoint("TOPLEFT", hpTexture, "TOPLEFT", 0, offsetY)
        bar:SetPoint("BOTTOMLEFT", hpTexture, "BOTTOMLEFT", 0, offsetY)
      else
        bar:SetPoint("TOPRIGHT", hpTexture, "TOPRIGHT", 0, offsetY)
        bar:SetPoint("BOTTOMRIGHT", hpTexture, "BOTTOMRIGHT", 0, offsetY)
      end
    end
    NoteShape(frame, bar, false)
    bar._msufPredictionMode = nil
    bar._msufHealAbsorbAnchorTarget = hpTexture
    bar._msufHealAbsorbMode = mode
    bar._msufHealAbsorbWidth = width
    bar._msufHealAbsorbHpReverse = hpReverse
    bar._msufHealAbsorbParent = parent
    bar._msufHealAbsorbHeight = height
    bar._msufHealAbsorbOffsetY = offsetY
    bar._msufHealAbsorbVertical = vertical
  end
  bar._msufHealAbsorbLevelOffset = levelOffset

  ApplyOverlayOrientation(bar, vertical)
  if bar.SetReverseFill and bar._msufReverseFill ~= reverse then
    bar:SetReverseFill(reverse)
    bar._msufReverseFill = reverse
  end
end

return {
  NormalizeAnchorMode = NormalizeAnchorMode,
  ReverseForMode = ReverseForMode,
  StatusTexture = StatusTexture,
  VisibleFollowBar = VisibleFollowBar,
  InvalidateHpGeometry = InvalidateHpGeometry,
  EnsureHpGeometryHook = EnsureHpGeometryHook,
  PreparePredictionClip = PreparePredictionClip,
  SyncClipHost = SyncClipHost,
  LayoutBar = LayoutBar,
  PredictionLayoutCurrent = PredictionLayoutCurrent,
  LayoutBarIfNeeded = LayoutBarIfNeeded,
  LayoutHealAbsorbBar = LayoutHealAbsorbBar,
}
end
