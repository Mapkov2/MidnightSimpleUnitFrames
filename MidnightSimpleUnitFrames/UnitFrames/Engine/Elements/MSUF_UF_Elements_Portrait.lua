local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_UF_Elements_Portrait.lua")
local EventBusRegister = MSUF.Require("MSUF_EventBus_Register", "MSUF_UF_Elements_Portrait.lua")
local EventBusUnregister = MSUF.Require("MSUF_EventBus_Unregister", "MSUF_UF_Elements_Portrait.lua")
local PublicGlobals = MSUF.PublicGlobals
local RunNextFrame = MSUF.Require("MSUF_RunNextFrame", "MSUF_UF_Elements_Portrait.lua")

-- Era's legacy PlayerFrame does not use the modern HUD portrait atlases.
-- Do not select them merely because GetAtlasInfo exposes an atlas entry.
-- The client model owns the answer: WoW Forever runs the Mainline PlayerFrame
-- whatever project ID it reports, so the raw project is never asked here.
local LEGACY_BLIZZARD_PORTRAIT = MSUF.Client.IsVanilla == true
local IS_FOREVER = MSUF.Client.IsForever == true

local Visuals = MSUF.UFVisuals or {}
local UF = Visuals.UF or MSUF.UF
local Layers = UF and UF.Layers or {}

-- Unitframe portrait element.
-- Handles 2D/class portraits, shape masks, dynamic border colors, and portrait busts.
-- It bridges identity events into cached visual updates without owning unitframe layout.
local CreateFrame = Visuals.CreateFrame or CreateFrame
local UnitClass = Visuals.UnitClass or UnitClass
local UnitReaction = Visuals.UnitReaction or UnitReaction
local UnitGUID = Visuals.UnitGUID or UnitGUID
local UnitExists = Visuals.UnitExists or UnitExists
local UnitIsConnected = Visuals.UnitIsConnected or UnitIsConnected
local UnitIsVisible = Visuals.UnitIsVisible or UnitIsVisible
local UnitIsPlayer = UnitIsPlayer
local UnitCastingInfo = Visuals.UnitCastingInfo or UnitCastingInfo
local UnitChannelInfo = Visuals.UnitChannelInfo or UnitChannelInfo
local SetPortraitTexture = Visuals.SetPortraitTexture or SetPortraitTexture
local tonumber = Visuals.tonumber or tonumber
local type = Visuals.type or type
local tostring = Visuals.tostring or tostring
local max = Visuals.max or math.max
local EMPTY_EVENTS = Visuals.EMPTY_EVENTS or {}
local PORTRAIT_2D_EVENTS = Visuals.PORTRAIT_2D_EVENTS or { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED", "UNIT_CONNECTION" }
local PORTRAIT_CLASS_EVENTS = Visuals.PORTRAIT_CLASS_EVENTS or { "UNIT_PORTRAIT_UPDATE" }
local GROUP_PORTRAIT_2D_EVENTS = {
  "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED", "UNIT_CONNECTION",
  "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
}
local PORTRAIT_2D_PLAYER_EVENTS = Visuals.PORTRAIT_2D_PLAYER_EVENTS
  or { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }
local PORTRAIT_2D_DEPENDENT_EVENTS = Visuals.PORTRAIT_2D_DEPENDENT_EVENTS or { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED", "UNIT_CONNECTION" }
local PORTRAIT_CAST_EVENTS = {
  "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
  "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
  "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_STOP",
}
local PORTRAIT_CAST_EVENT = (function()
  local set = {}
  for i = 1, #PORTRAIT_CAST_EVENTS do set[PORTRAIT_CAST_EVENTS[i]] = true end
  return set
end)()
local function WithPortraitCastEvents(events)
  local combined = {}
  for i = 1, #events do combined[#combined + 1] = events[i] end
  for i = 1, #PORTRAIT_CAST_EVENTS do combined[#combined + 1] = PORTRAIT_CAST_EVENTS[i] end
  return combined
end
local PORTRAIT_CLASS_CAST_EVENTS = WithPortraitCastEvents(PORTRAIT_CLASS_EVENTS)
local PORTRAIT_2D_CAST_EVENTS = WithPortraitCastEvents(PORTRAIT_2D_EVENTS)
local GROUP_PORTRAIT_2D_CAST_EVENTS = WithPortraitCastEvents(GROUP_PORTRAIT_2D_EVENTS)
local PORTRAIT_2D_PLAYER_CAST_EVENTS = WithPortraitCastEvents(PORTRAIT_2D_PLAYER_EVENTS)
local PORTRAIT_2D_DEPENDENT_CAST_EVENTS = WithPortraitCastEvents(PORTRAIT_2D_DEPENDENT_EVENTS)
local PORTRAIT_CLASSIFICATION_EVENTS = {}
local function WithPortraitClassificationEvent(events)
  local combined = PORTRAIT_CLASSIFICATION_EVENTS[events]
  if not combined then
    combined = {}
    for i = 1, #events do combined[i] = events[i] end
    combined[#combined + 1] = "UNIT_CLASSIFICATION_CHANGED"
    PORTRAIT_CLASSIFICATION_EVENTS[events] = combined
  end
  return combined
end
local PORTRAIT_REACTION_EVENTS = {}
local function WithPortraitReactionEvent(events)
  local combined = PORTRAIT_REACTION_EVENTS[events]
  if not combined then
    combined = {}
    for i = 1, #events do combined[i] = events[i] end
    combined[#combined + 1] = "UNIT_FACTION"
    PORTRAIT_REACTION_EVENTS[events] = combined
  end
  return combined
end
local WHITE = Visuals.WHITE or "Interface\\Buttons\\WHITE8x8"
local BOSS_PREVIEW_PORTRAIT = Visuals.BOSS_PREVIEW_PORTRAIT or "Interface\\ICONS\\Achievement_Boss_LichKing"
local BOSS_PREVIEW_CLASS = Visuals.BOSS_PREVIEW_CLASS or "DEATHKNIGHT"
local ADDON_PATH = Visuals.ADDON_PATH or ("Interface\\AddOns\\" .. (addonName or "MidnightSimpleUnitFrames"))
local PORTRAIT_MASKS = Visuals.PORTRAIT_MASKS or {
  SQUARE = WHITE,
  CIRCLE = ADDON_PATH .. "\\Media\\Masks\\circle_mask.tga",
  ROUNDED = ADDON_PATH .. "\\Media\\Masks\\rounded_mask.tga",
  DIAMOND = ADDON_PATH .. "\\Media\\Masks\\diamond_mask.tga",
  SHIELD = ADDON_PATH .. "\\Media\\Masks\\shield_mask.png",
}
--- Shape-aware feather masks are resolved once at addon load. Portrait.Apply
--- only indexes these tables when a compiled spec changes; gameplay events
--- never build paths, calculate gradients, or revisit the mask selection.
local PORTRAIT_SOFT_EDGE_MASKS = Visuals.PORTRAIT_SOFT_EDGE_MASKS
if not PORTRAIT_SOFT_EDGE_MASKS then
  PORTRAIT_SOFT_EDGE_MASKS = { SQUARE = {}, CIRCLE = {}, ROUNDED = {}, DIAMOND = {}, SHIELD = {} }
  local squareRoot = ADDON_PATH .. "\\Media\\Masks\\texture_layer_edge_softness_"
  local portraitRoot = ADDON_PATH .. "\\Media\\Masks\\portrait_edge_softness_"
  for level = 1, 15 do
    local suffix = (level < 10 and "0" or "") .. tostring(level) .. ".png"
    PORTRAIT_SOFT_EDGE_MASKS.SQUARE[level] = squareRoot .. suffix
    PORTRAIT_SOFT_EDGE_MASKS.CIRCLE[level] = portraitRoot .. "circle_" .. suffix
    PORTRAIT_SOFT_EDGE_MASKS.ROUNDED[level] = portraitRoot .. "rounded_" .. suffix
    PORTRAIT_SOFT_EDGE_MASKS.DIAMOND[level] = portraitRoot .. "diamond_" .. suffix
    PORTRAIT_SOFT_EDGE_MASKS.SHIELD[level] = portraitRoot .. "shield_" .. suffix
  end
end
Visuals.PORTRAIT_SOFT_EDGE_MASKS = PORTRAIT_SOFT_EDGE_MASKS
local DYNAMIC_PORTRAIT_BORDER = Visuals.DYNAMIC_PORTRAIT_BORDER or {
  CLASS_COLOR = true,
  REACTION = true,
}
local ANCHOR_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}
--- Shapes whose mask does not line up with the four straight border edges.
--- These get the ring renderer instead so the outline follows the silhouette.
local SHAPED_PORTRAIT_BORDER = {
  CIRCLE = true,
  ROUNDED = true,
  DIAMOND = true,
  SHIELD = true,
}
--- Beveled ring art for the default light. The art is greyscale so the
--- configured border colour tints it: white reads as steel, a warm colour gives
--- the classic gold look, and Class/Reaction colour keep working unchanged.
local PORTRAIT_RING_ART = Visuals.PORTRAIT_RING_ART or {
  SQUARE = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_square.tga",
  CIRCLE = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_circle.tga",
  ROUNDED = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_rounded.tga",
  DIAMOND = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_diamond.tga",
  SHIELD = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_shield.png",
}
-- The asymmetric shield opening must stay upright as the light moves.
local SHIELD_RING_LIGHT = {
  RIGHT = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_shield_right.tga",
  DOWN = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_shield_down.tga",
  LEFT = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_shield_left.tga",
}
--- Pre-baked 90 degree rotations for the 8-argument SetTexCoord form
--- (ULx,ULy, LLx,LLy, URx,URy, LRx,LRy). The art is lit from the top, so these
--- move the highlight to the named edge. Constant tables: applying a direction
--- never allocates and never computes anything at runtime.
local PORTRAIT_RING_ROTATION = {
  UP    = { 0, 0, 0, 1, 1, 0, 1, 1 },
  RIGHT = { 0, 1, 1, 1, 0, 0, 1, 0 },
  DOWN  = { 1, 1, 1, 0, 0, 1, 0, 0 },
  LEFT  = { 1, 0, 0, 0, 1, 1, 0, 1 },
}
Visuals.PORTRAIT_RING_ART = PORTRAIT_RING_ART
Visuals.PORTRAIT_RING_ROTATION = PORTRAIT_RING_ROTATION
--- Standalone portrait contour: three round quadrants and a small rounded
--- lower-right corner. The paired assets share a distance field and bounds.
--- Blizzard's full PlayerFrame atlas also contains bar housing, so cannot be
--- used as a freestanding rim. Raw portrait rendering still follows
--- upstream/forever Blizzard_UnitFrame/Mainline/PlayerFrame.xml.
local BLIZZARD_PORTRAIT_RING = ADDON_PATH .. "\\Media\\Borders\\msuf_portrait_ring_blizzard.tga"
local BLIZZARD_PORTRAIT_CORNER_ATLAS = "UI-HUD-UnitFrame-Player-PortraitOn-CornerEmbellishment"
local QUEUED_2D_PORTRAIT_EVENTS = Visuals.QUEUED_2D_PORTRAIT_EVENTS or {
  UNIT_PORTRAIT_UPDATE = true,
  UNIT_MODEL_CHANGED = true,
  UNIT_CONNECTION = true,
  UNIT_ENTERED_VEHICLE = true,
  UNIT_EXITED_VEHICLE = true,
  PARTY_MEMBER_ENABLE = true,
  PARTY_MEMBER_DISABLE = true,
  MSUF_UNIT_IDENTITY_VISUAL = true,
  MSUF_UNIT_IDENTITY_SOFT = true,
  MSUF_UNIT_IDENTITY_SOFT_VISUAL = true,
}
local PORTRAIT_GUID_BUST_EVENTS = {
  -- The core OnShow seed can consume the following target/focus event.
  -- Rebind once even when a restricted GUID left the old cache key unchanged.
  MSUF_UF_ONSHOW = true,
  -- A hidden group frame missed its model events, and the same member keeps the same cache key.
  MSUF_GF_ONSHOW = true,
  UNIT_PORTRAIT_UPDATE = true,
  UNIT_MODEL_CHANGED = true,
  UNIT_CONNECTION = true,
  UNIT_ENTERED_VEHICLE = true,
  UNIT_EXITED_VEHICLE = true,
  PORTRAITS_UPDATED = true,
  PARTY_MEMBER_ENABLE = true,
  PARTY_MEMBER_DISABLE = true,
}
-- 2026-10-26 raid trace: repeated model invalidations each resolve a native portrait.
-- Only model refreshes may wait one frame; identity and cast transitions stay immediate.
local PORTRAIT_MODEL_REFRESH_EVENTS = {
  UNIT_PORTRAIT_UPDATE = true,
  UNIT_MODEL_CHANGED = true,
  PORTRAITS_UPDATED = true,
}
local PORTRAIT_UNIT_STATE_EVENTS = {
  PLAYER_TARGET_CHANGED = true,
  PLAYER_FOCUS_CHANGED = true,
  UNIT_TARGET = true,
  PORTRAITS_UPDATED = true,
  PARTY_MEMBER_ENABLE = true,
  PARTY_MEMBER_DISABLE = true,
}
local PORTRAIT_DIRECT_IDENTITY_EVENTS = {
  PLAYER_TARGET_CHANGED = true,
  PLAYER_FOCUS_CHANGED = true,
  UNIT_TARGET = true,
}
local PORTRAIT_UNITLESS_EVENTS = { "PORTRAITS_UPDATED" }
local TARGET_PORTRAIT_EXTRA_EVENTS = { "PORTRAITS_UPDATED", "PARTY_MEMBER_ENABLE", "PARTY_MEMBER_DISABLE" }
local SetShown = Visuals.SetShown
local issecretvalue = issecretvalue

local Portrait = {}
local Details = MSUF.PortraitDetails
-- Optional 3D render (MSUF_UF_PortraitModel.lua); without it "3D" draws as 2D.
local Model = MSUF.PortraitModel
local ApplyUnitPortrait
local ApplyClassPortrait
local UpdateCastPortrait
local ResolvePortraitBorderColor
local PortraitBorderNeedsUpdate
local LayoutPortraitBorder
local portraitUnitGeneration = {
  target = 0,
  focus = 0,
  targettarget = 0,
  focustarget = 0,
  pettarget = 0,
}
local portraitGenerationEventStamp = {}

local function ClearClassPortraitCache(texture)
  if not texture or texture._msufPortraitClassReady ~= true then return end
  texture._msufPortraitClassReady = nil
  texture._msufPortraitClassUnit = nil
  texture._msufPortraitClassFrameUnit = nil
  texture._msufPortraitClassToken = nil
  texture._msufPortraitClassStyle = nil
end

local function BumpPortraitUnitGeneration(unit)
  if portraitUnitGeneration[unit] ~= nil then
    portraitUnitGeneration[unit] = portraitUnitGeneration[unit] + 1
  end
end

local function BumpPortraitGenerationForEvent(event, unit)
  local now = (GetTime and GetTime()) or 0
  local stampKey = event
  if event == "UNIT_TARGET" then
    stampKey = event .. "|" .. (unit ~= nil and tostring(unit) or "")
  end
  if portraitGenerationEventStamp[stampKey] == now then
    return
  end
  portraitGenerationEventStamp[stampKey] = now
  if event == "PLAYER_TARGET_CHANGED" then
    BumpPortraitUnitGeneration("target")
    BumpPortraitUnitGeneration("targettarget")
  elseif event == "PLAYER_FOCUS_CHANGED" then
    BumpPortraitUnitGeneration("focus")
    BumpPortraitUnitGeneration("focustarget")
  elseif event == "UNIT_TARGET" then
    BumpPortraitUnitGeneration(unit)
    if unit == "pet" then BumpPortraitUnitGeneration("pettarget") end
  elseif event == "PORTRAITS_UPDATED" then
    BumpPortraitUnitGeneration("target")
    BumpPortraitUnitGeneration("focus")
    BumpPortraitUnitGeneration("targettarget")
    BumpPortraitUnitGeneration("focustarget")
    BumpPortraitUnitGeneration("pettarget")
  end
end

local function SetTextureCached(texture, value)
  if texture and texture._msufTexture ~= value then
    texture:SetTexture(value)
    texture._msufTexture = value
    texture._msufAtlas = nil
    texture._msufPortraitGUID = nil
    texture._msufPortraitKey = nil
    ClearClassPortraitCache(texture)
  end
end

local function SetTexCoordCached(texture, l, r, t, b)
  if texture and (texture._msufL ~= l or texture._msufR ~= r or texture._msufT ~= t or texture._msufB ~= b) then
    texture:SetTexCoord(l, r, t, b)
    texture._msufL, texture._msufR, texture._msufT, texture._msufB = l, r, t, b
  end
end

local function SetAtlasCached(texture, atlas)
  if texture and texture.SetAtlas and texture._msufAtlas ~= atlas then
    texture:SetAtlas(atlas)
    texture._msufAtlas = atlas
    texture._msufTexture = nil
    texture._msufPortraitGUID = nil
    texture._msufPortraitKey = nil
    ClearClassPortraitCache(texture)
    texture._msufL, texture._msufR, texture._msufT, texture._msufB = nil, nil, nil, nil
  end
end

--- Masks clamp-to-black outside their own quad, matching how Blizzard's own
--- unit-frame XML declares every portrait mask. The engine default CLAMP
--- would smear the mask's edge pixels outward instead.
local function SetMaskTextureCached(mask, value)
  if mask and mask._msufTexture ~= value then
    mask:SetTexture(value, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask._msufTexture = value
    mask._msufAtlas = nil
  end
end

local function Get2DPortraitTexCoords(p)
  if p then
    return p.texL or 0.08, p.texR or 0.92, p.texT or 0.08, p.texB or 0.92
  end
  return 0.08, 0.92, 0.08, 0.92
end

local function ClearPortraitGUID(texture)
  if texture then
    texture._msufPortraitGUID = nil
    texture._msufPortraitKey = nil
    ClearClassPortraitCache(texture)
  end
end

local function SetVertexColorCached(texture, r, g, b, a)
  if texture and (texture._msufVertexR ~= r or texture._msufVertexG ~= g or texture._msufVertexB ~= b or texture._msufVertexA ~= a) then
    texture:SetVertexColor(r, g, b, a)
    texture._msufVertexR, texture._msufVertexG, texture._msufVertexB, texture._msufVertexA = r, g, b, a
  end
end

local function PortraitFrameVisible(frame)
  if not frame then
    return false
  end
  if frame._msufCoreVisible == false then return false end
  local holder = frame.MSUFPortraitHolder
  if holder and frame._msufCoreVisible == true and holder._msufShown == true then
    return true
  end
  if frame.IsShown and not frame:IsShown() then
    return false
  end
  if holder and holder.IsShown and not holder:IsShown() then
    return false
  end
  return holder ~= nil
end

local PLAYER_PORTRAIT_WORLD_EVENT_KEY = "MSUF_UF_PLAYER_PORTRAIT_WORLD_ENTRY"
local playerPortraitWorldFrame
local playerPortraitWorldEventRegistered

local function OnPlayerPortraitWorldEntry()
  local frame = playerPortraitWorldFrame
  local p = frame and (frame._msufPortraitRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.portrait))
  if not (p and p.enabled == true and p.render ~= "CLASS") then
    return
  end

  -- PLAYER_LOGIN can seed the native render target before the world and a
  -- secure visibility driver have settled. Blizzard re-runs its player
  -- portrait on PLAYER_ENTERING_WORLD; mirror that cold-path contract here.
  frame._msufPortraitForceRefresh = true
  if PortraitFrameVisible(frame) then
    Portrait.Update(frame, "PLAYER_ENTERING_WORLD", frame.MSUFUnitKey)
  else
    -- The frame-local event set is suspended while LoadConditions hides the
    -- frame. Retain the one-shot force until the existing OnShow repair runs.
    frame._msufPortraitNeedsVisibleRefresh = true
  end
end

local function SyncPlayerPortraitWorldEvent(frame, spec, p)
  local ownsPlayerPortrait = frame and spec and spec.key == "player"
    and frame.MSUFUnitKey == "player"
    and p and p.enabled == true and p.render ~= "CLASS"

  if ownsPlayerPortrait then
    playerPortraitWorldFrame = frame
    if playerPortraitWorldEventRegistered == true then return end
    if EventBusRegister("PLAYER_ENTERING_WORLD", PLAYER_PORTRAIT_WORLD_EVENT_KEY, OnPlayerPortraitWorldEntry) ~= false then
      playerPortraitWorldEventRegistered = true
    end
    return
  end

  if frame ~= playerPortraitWorldFrame then return end
  playerPortraitWorldFrame = nil
  if playerPortraitWorldEventRegistered == true then
    EventBusUnregister("PLAYER_ENTERING_WORLD", PLAYER_PORTRAIT_WORLD_EVENT_KEY)
    playerPortraitWorldEventRegistered = nil
  end
end

local function ApplyPortraitUpdate(frame, castAlreadyChecked,
    keyPrepared, preparedKey, preparedGuid, preparedExists)
  if not frame then
    return
  end
  local p = frame._msufPortraitRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.portrait)
  local texture = frame.portrait
  if p and p.enabled == true and texture and PortraitFrameVisible(frame) then
    local force = frame._msufPortraitForceRefresh == true
    frame._msufPortraitNeedsVisibleRefresh = nil
    local showingCast = false
    if castAlreadyChecked ~= true and p.castSpellIcon == true then
      showingCast = UpdateCastPortrait(frame, p)
    end
    if not showingCast then
      frame._msufPortraitForceRefresh = nil
      if p.render == "CLASS" then
        ApplyClassPortrait(texture, frame.MSUFUnitKey, p, nil, frame, force)
      else
        ApplyUnitPortrait(texture, frame.MSUFUnitKey, frame, p, force,
          keyPrepared, preparedKey, preparedGuid, preparedExists)
      end
    end
  elseif p and p.enabled == true and texture and not PortraitFrameVisible(frame) then
    frame._msufPortraitNeedsVisibleRefresh = true
  end
end

local function ShouldRefresh2DPortraitForEvent(event, identityVisual)
  return identityVisual == true
    or event == "MSUF_PORTRAIT_ONSHOW"
    or QUEUED_2D_PORTRAIT_EVENTS[event] == true
    or PORTRAIT_UNIT_STATE_EVENTS[event] == true
end

local function UnitExistsPlain(unit)
  if not unit or not UnitExists then
    return false
  end
  local exists = UnitExists(unit)
  if issecretvalue(exists) == true then
    return true
  end
  return exists == true or exists == 1
end

local function PlainUnitBool(fn, unit, fallback)
  if not (fn and unit) then
    return fallback == true
  end
  local value = fn(unit)
  if issecretvalue(value) == true then
    return fallback == true
  end
  return value == true or value == 1
end

local function PortraitUnitAvailable(unit, exists)
  if exists ~= true then
    return false
  end
  return PlainUnitBool(UnitIsConnected, unit, true) and PlainUnitBool(UnitIsVisible, unit, true)
end

local function PortraitKeyPart(value)
  if value == nil then
    return ""
  end
  return tostring(value)
end

-- hot path: kept whole (perf rule)
local function BuildUnitPortraitKey(unit, frame, p, guid)
  local exists = UnitExistsPlain(unit)
  local available = PortraitUnitAvailable(unit, exists)
  if exists and guid == nil then
    local generation = portraitUnitGeneration[unit]
    if generation == nil then
      return nil, exists, available
    end
    -- The trailing flag separates the two native render modes: the BLIZZARD
    -- shape resolves an unmasked bust, so its cached assets must never be
    -- replayed onto a legacy-masked portrait or vice versa.
    return "2D_PENDING|"
      .. PortraitKeyPart(unit) .. "|"
      .. PortraitKeyPart(frame and frame.MSUFUnitKey) .. "|"
      .. PortraitKeyPart(generation) .. "|"
      .. (available and "1" or "0") .. "|"
      .. PortraitKeyPart(p and p.render) .. "|"
      .. PortraitKeyPart(p and p.texL) .. "|"
      .. PortraitKeyPart(p and p.texR) .. "|"
      .. PortraitKeyPart(p and p.texT) .. "|"
      .. PortraitKeyPart(p and p.texB)
      .. ((p and p.shape == "BLIZZARD") and "|B" or "|-"), exists, available
  end
  return "2D|"
    .. PortraitKeyPart(unit) .. "|"
    .. PortraitKeyPart(frame and frame.MSUFUnitKey) .. "|"
    .. PortraitKeyPart(guid) .. "|"
    .. (exists and "1" or "0") .. "|"
    .. (available and "1" or "0") .. "|"
    .. PortraitKeyPart(p and p.render) .. "|"
    .. PortraitKeyPart(p and p.texL) .. "|"
    .. PortraitKeyPart(p and p.texR) .. "|"
    .. PortraitKeyPart(p and p.texT) .. "|"
    .. PortraitKeyPart(p and p.texB)
    .. ((p and p.shape == "BLIZZARD") and "|B" or "|-"), exists, available
end

local function UnitPortraitKeyChanged(texture, unit, frame, p)
  if not texture then
    return false
  end
  local guid
  if unit then
    guid = UnitGUID(unit)
    if issecretvalue(guid) == true then
      guid = nil
    end
  end
  local key, exists = BuildUnitPortraitKey(unit, frame, p, guid)
  if key == nil then
    return true, true, key, guid, exists
  end
  return texture._msufPortraitKey ~= key, true, key, guid, exists
end

local function BuildClassPortraitKey(unit, frame, p, class)
  return "CLASS|"
    .. PortraitKeyPart(unit) .. "|"
    .. PortraitKeyPart(frame and frame.MSUFUnitKey) .. "|"
    .. PortraitKeyPart(class) .. "|"
    .. PortraitKeyPart(p and p.classStyle)
end

local function EnsurePortrait(frame)
  local holder = frame.MSUFPortraitHolder
  if holder then
    return holder, frame.portrait
  end

  frame._msufPortraitRefresh = function()
    local revision = frame._msufPortraitQueuedRevision
    frame._msufPortraitQueuedRevision = nil
    if revision ~= nil and revision ~= frame._msufPortraitAppliedRevision
      and frame._msufPortraitCastIconActive ~= true then
      ApplyPortraitUpdate(frame, true)
    end
  end
  holder = PixelLayoutRegion(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
  holder._msufUnitFrameOwner = frame
  holder:EnableMouse(false)
  frame.MSUFPortraitHolder = holder
  if frame.HookScript and not frame._msufPortraitOnShowHooked then
    frame._msufPortraitOnShowHooked = true
    frame:HookScript("OnShow", function(self)
      if self._msufPortraitNeedsVisibleRefresh == true and Portrait.Update then
        self._msufPortraitNeedsVisibleRefresh = nil
        Portrait.Update(self, "MSUF_PORTRAIT_ONSHOW", self.MSUFUnitKey)
      end
    end)
  end

  local bg = PixelLayoutRegion(holder:CreateTexture(nil, "BACKGROUND"))
  bg:SetTexture(WHITE)
  bg:SetAllPoints(holder)
  bg:Hide()
  holder.bg = bg
  frame.MSUFPortraitBG = bg

  local tex = PixelLayoutRegion(holder:CreateTexture(nil, "ARTWORK"))
  tex:SetAllPoints(holder)
  holder.tex = tex
  frame.portrait = tex
  frame.Portrait = tex

  local border = PixelLayoutRegion(CreateFrame("Frame", nil, holder))
  border:EnableMouse(false)
  border:SetAllPoints(holder)
  holder.border = border
  frame.MSUFPortraitBorder = border

  local edges = {}
  for i = 1, 4 do
    local edge = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    edge:SetTexture(WHITE)
    edge:Hide()
    edges[i] = edge
  end
  holder.edges = edges
  return holder, tex
end

-- A separate secure child keeps the visual holder and its aura overlays under
-- their existing owners. Blizzard's SecureButton_GetModifiedAttribute inherits
-- unit/actions through useparent*, including secure group-header unit changes.
-- Never copy a roster token or dispatch a protected click from insecure Lua.
local function PortraitMouseEnter(button)
  button._msufPortraitHovered = true
  local callback = button._msufPortraitEnter
  if callback then callback(button._msufUnitFrameOwner) end
end

local function PortraitMouseLeave(button)
  if not button._msufPortraitHovered then return end
  button._msufPortraitHovered = nil
  local callback = button._msufPortraitLeave
  if callback then callback(button._msufUnitFrameOwner) end
end

-- Group visuals and their secure click targets use the same anchor recipe.
-- Anchoring the button to the holder would protect a recycled portrait's Show.
local function SetPortraitBounds(region, anchor, point, relPoint, x, y, width, height, locked)
  -- FULL overlay derives its size from its two anchors.
  local resize = point ~= "FULL" and (region._msufWidth ~= width or region._msufHeight ~= height)
  local reanchor = region._msufPoint ~= point or region._msufRelPoint ~= relPoint
    or region._msufX ~= x or region._msufY ~= y or region._msufAnchor ~= anchor
  if locked and (resize or reanchor) then return false end
  if resize then
    region:SetSize(width, height)
    region._msufWidth, region._msufHeight = width, height
  end
  if reanchor then
    region:ClearAllPoints()
    if point == "FULL" then
      region:SetPoint("TOPLEFT", anchor, "TOPLEFT", x, -y)
      region:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -x, y)
      region._msufWidth, region._msufHeight = nil, nil
    else
      region:SetPoint(point, anchor, relPoint, x, y)
    end
    region._msufPoint, region._msufRelPoint = point, relPoint
    region._msufX, region._msufY, region._msufAnchor = x, y, anchor
  end
  return true
end

local pendingPortraitClicks = setmetatable({}, { __mode = "k" })
local portraitClickReplay
local function ApplyPortraitClickTarget(frame, p)
  if InCombatLockdown and InCombatLockdown() then
    pendingPortraitClicks[frame] = true
    if not portraitClickReplay then
      portraitClickReplay = CreateFrame("Frame")
      portraitClickReplay:SetScript("OnEvent", function(self)
        if InCombatLockdown and InCombatLockdown() then return end
        local frames = {}
        for pending in pairs(pendingPortraitClicks) do frames[#frames + 1] = pending end
        for i = 1, #frames do
          local pending = frames[i]
          ApplyPortraitClickTarget(pending, pending._msufPortraitRuntimeCfg)
        end
        if next(pendingPortraitClicks) == nil then self:UnregisterEvent("PLAYER_REGEN_ENABLED") end
      end)
    end
    portraitClickReplay:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  local button, holder = frame.MSUFPortraitClickTarget, frame.MSUFPortraitHolder
  local group = frame._msufIsGroupFrame
  local enabled = p and p.enabled == true and p.clickable == true and holder
    and (not group or holder._msufPoint) and frame._msufGFIsPreviewFrame ~= true
  if not enabled then
    if button then
      button:Hide()
      if button._msufAnchor then
        button:ClearAllPoints()
        button._msufAnchor = nil
      end
    end
    pendingPortraitClicks[frame] = nil
    return
  end
  if not button then
    button = PixelLayoutRegion(CreateFrame("Button", nil, frame, "SecureUnitButtonTemplate"))
    button._msufUnitFrameOwner = frame
    button:SetAttribute("useparent*", true)
    button:SetAttribute("useparent-unit", true)
    button:RegisterForClicks("AnyUp")
    button:EnableMouse(true)
    if not group then button:SetAllPoints(holder) end
    local hoverOwner = frame._msufIsGroupFrame and MSUF.GF or UF
    button._msufPortraitEnter = hoverOwner and hoverOwner.PortraitMouseEnter
    button._msufPortraitLeave = hoverOwner and hoverOwner.PortraitMouseLeave
    button:HookScript("OnEnter", PortraitMouseEnter)
    button:HookScript("OnLeave", PortraitMouseLeave)
    button:HookScript("OnHide", PortraitMouseLeave)
    frame.MSUFPortraitClickTarget = button
  end
  local clickOwner = frame._msufIsGroupFrame and MSUF.GF or UF
  local groupLayout = frame.MSUFSpec and frame.MSUFSpec.groupLayout
  if frame._msufIsGroupFrame and groupLayout and groupLayout.clickCastEnabled == false then
    if clickOwner and clickOwner.UnregisterClickCastFrame then clickOwner.UnregisterClickCastFrame(button) end
  elseif clickOwner and clickOwner.RegisterClickCastFrame then
    clickOwner.RegisterClickCastFrame(button)
  end
  if group then
    SetPortraitBounds(button, holder._msufAnchor, holder._msufPoint, holder._msufRelPoint,
      holder._msufX, holder._msufY, holder._msufWidth, holder._msufHeight)
  end
  button:SetFrameLevel(holder:GetFrameLevel() + 1)
  button:Show()
  pendingPortraitClicks[frame] = nil
end

-- The cast spell icon must not overwrite frame.portrait. SetPortraitTexture is
-- a comparatively expensive native call, and sharing one Texture forced every
-- cast/channel stop to rebuild an otherwise unchanged unit portrait. Create the
-- overlay only for frames whose compiled spec enables the feature, keep it
-- under the same mask, and switch visibility without touching the base image.
local function EnsureCastPortraitIcon(frame)
  local texture = frame and frame.MSUFPortraitCastIcon
  if texture then
    return texture
  end
  local holder = frame and frame.MSUFPortraitHolder
  if not holder then
    return nil
  end
  texture = PixelLayoutRegion(holder:CreateTexture(nil, "ARTWORK", nil, 1))
  texture:SetAllPoints(holder)
  holder.castIcon = texture
  if holder._msufMaskActive == true and holder.mask and texture.AddMaskTexture then
    texture:AddMaskTexture(holder.mask)
  end
  SetShown(texture, false)
  frame.MSUFPortraitCastIcon = texture
  return texture
end

local ApplyBlizzardPortraitMask

local function SyncPortraitMaskAttachment(holder, attach)
  local mask = holder.mask
  if not mask or holder._msufMaskActive == attach then
    return
  end
  holder._msufMaskActive = attach
  local tex = holder.tex
  local bg = holder.bg
  local castIcon = holder.castIcon
  local overlays = holder._msufMaskOverlayIcons
  if attach then
    if tex and tex.AddMaskTexture then tex:AddMaskTexture(mask) end
    if bg and bg.AddMaskTexture then bg:AddMaskTexture(mask) end
    if castIcon and castIcon.AddMaskTexture then castIcon:AddMaskTexture(mask) end
    if overlays then
      for icon in pairs(overlays) do
        if icon._msufA3PortraitMask ~= mask then
          if icon._msufA3PortraitMask and icon.RemoveMaskTexture then icon:RemoveMaskTexture(icon._msufA3PortraitMask) end
          if icon.AddMaskTexture then icon:AddMaskTexture(mask) end
          icon._msufA3PortraitMask = mask
        end
      end
    end
  else
    if tex and tex.RemoveMaskTexture then tex:RemoveMaskTexture(mask) end
    if bg and bg.RemoveMaskTexture then bg:RemoveMaskTexture(mask) end
    if castIcon and castIcon.RemoveMaskTexture then castIcon:RemoveMaskTexture(mask) end
    if overlays then
      for icon in pairs(overlays) do
        local prev = icon._msufA3PortraitMask
        if prev then
          if icon.RemoveMaskTexture then icon:RemoveMaskTexture(prev) end
          icon._msufA3PortraitMask = nil
        end
      end
    end
    SetMaskTextureCached(mask, WHITE)
  end
end

local function ApplyPortraitMask(holder, p)
  if not holder then
    return
  end
  local shape = p and p.shape or "SQUARE"
  local blizzard = shape == "BLIZZARD"
  local softMasks = PORTRAIT_SOFT_EDGE_MASKS[shape]
  local softMask = softMasks and softMasks[p and p.edgeSoftnessLevel]
  local needMask = blizzard or softMask ~= nil or (shape ~= "SQUARE" and PORTRAIT_MASKS[shape] ~= nil)
  if not needMask then
    SyncPortraitMaskAttachment(holder, false)
    return
  end
  local mask = holder.mask
  if not mask then
    if not holder.CreateMaskTexture then return end
    mask = holder:CreateMaskTexture()
    mask:SetAllPoints(holder)
    holder.mask = mask
  end
  SyncPortraitMaskAttachment(holder, true)
  if blizzard and ApplyBlizzardPortraitMask(mask, p) then
    return
  end
  SetMaskTextureCached(mask, softMask or PORTRAIT_MASKS[shape] or WHITE)
end

--- Placement resolves to (ownPoint, relativePoint) pairs. ATTACHED keeps the
--- historic "hug the health bar edge" contract, DETACHED lets the user pick both
--- points freely, OVERLAY parks the portrait inside the frame.
local function ResolvePortraitAnchor(frame, p, placement)
  if placement == "DETACHED" then
    local anchor = frame
    local point = ANCHOR_POINTS[p and p.point] and p.point or "RIGHT"
    local relPoint = ANCHOR_POINTS[p and p.relPoint] and p.relPoint or "LEFT"
    return anchor, point, relPoint
  end

  local anchor = frame.Health or frame.hpBar or frame
  if placement == "OVERLAY" then
    local align = p and p.overlayAlign
    if align == "CENTER" then
      return anchor, "CENTER", "CENTER"
    elseif align == "RIGHT" then
      return anchor, "RIGHT", "RIGHT"
    elseif align == "FULL" then
      return anchor, "FULL", "FULL"
    end
    return anchor, "LEFT", "LEFT"
  end

  if frame._msufPowerBarReserved then
    anchor = frame
  end
  if p and p.side == "RIGHT" then
    return anchor, "LEFT", "RIGHT"
  end
  return anchor, "RIGHT", "LEFT"
end

--- Cache the effective portrait extents while layout already owns the anchor
--- geometry. FULL overlays have no configured size: their two points stretch to
--- the health bar, with x/y acting as insets. Keeping these values on the holder
--- lets identity-driven border colour updates reuse them without GetWidth calls.
--- Before the anchor has a usable size, fall back to the compiled portrait extent.
local function CachePortraitLayoutExtents(holder, anchor, frame, point, p, width, height, x, y)
  local scaledDressing = p and ((p.border and p.border.art == "RELIEF") or p.shape == "BLIZZARD")
  if point ~= "FULL" or not scaledDressing then
    if holder._msufLayoutWidth ~= nil then holder._msufLayoutWidth = nil end
    if holder._msufLayoutHeight ~= nil then holder._msufLayoutHeight = nil end
    return
  end
  local effectiveWidth, effectiveHeight = width, height
  local anchorWidth = anchor and anchor.GetWidth and tonumber(anchor:GetWidth()) or 0
  local anchorHeight = anchor and anchor.GetHeight and tonumber(anchor:GetHeight()) or 0
  if anchorWidth <= 0 then
    anchorWidth = tonumber(frame and frame.MSUFSpec and frame.MSUFSpec.width)
      or (frame and frame.GetWidth and tonumber(frame:GetWidth())) or 0
  end
  if anchorHeight <= 0 then
    anchorHeight = tonumber(frame and frame.MSUFSpec and frame.MSUFSpec.height)
      or (frame and frame.GetHeight and tonumber(frame:GetHeight())) or 0
  end
  local fullWidth = anchorWidth - (2 * x)
  local fullHeight = anchorHeight - (2 * y)
  if fullWidth > 0 then
    effectiveWidth = fullWidth
  end
  if fullHeight > 0 then
    effectiveHeight = fullHeight
  end
  if holder._msufLayoutWidth ~= effectiveWidth then
    holder._msufLayoutWidth = effectiveWidth
  end
  if holder._msufLayoutHeight ~= effectiveHeight then
    holder._msufLayoutHeight = effectiveHeight
  end
end

local function LayoutPortrait(frame, p)
  local holder = frame.MSUFPortraitHolder
  if not holder then
    return
  end

  local fallbackSize = tonumber(frame._msufPortraitFrameHeight) or tonumber(frame.MSUFSpec and frame.MSUFSpec.height) or 30
  local width = tonumber(p and p.width) or tonumber(p and p.size) or fallbackSize
  local height = tonumber(p and p.height) or tonumber(p and p.size) or fallbackSize
  if width < 1 then width = 1 end
  if height < 1 then height = 1 end
  local x = tonumber(p and p.x) or 0
  local y = tonumber(p and p.y) or 0
  local placement = p and p.placement or "ATTACHED"
  local anchor, point, relPoint = ResolvePortraitAnchor(frame, p, placement)

  -- Layer rides the shared 0..30 unit-frame scale measured from the frame, not
  -- from the health bar: the health bar itself sits at frame + HEALTH_OFFSET, so
  -- layer 0 renders an overlay portrait behind the bars while the default 7
  -- reproduces the pre-6.0 "health bar + PORTRAIT_OFFSET" stacking.
  local defaultLevel = (Layers.HEALTH_OFFSET or 1) + (Layers.PORTRAIT_OFFSET or 6)
  local levelOffset = tonumber(p and p.levelOffset) or defaultLevel
  if levelOffset < 0 then
    levelOffset = 0
  elseif levelOffset > 30 then
    levelOffset = 30
  end
  local portraitLevel = Layers.PortraitLevel and Layers.PortraitLevel(frame.Health or frame.hpBar or frame, levelOffset, defaultLevel, frame)
    or (Layers.FrameElementLevel and Layers.FrameElementLevel(frame, levelOffset, defaultLevel, 0))
    or ((frame:GetFrameLevel() or 1) + levelOffset)
  if portraitLevel < 0 then
    portraitLevel = 0
  end
  if holder._msufLevel ~= portraitLevel then
    holder:SetFrameLevel(portraitLevel)
    holder._msufLevel = portraitLevel
  end
  local borderGap = (Layers.PORTRAIT_BORDER_OFFSET or 7) - (Layers.PORTRAIT_OFFSET or 6)
  if borderGap < 1 then
    borderGap = 1
  end
  local borderLevel = portraitLevel + borderGap
  if holder.border and holder.border._msufLevel ~= borderLevel then
    holder.border:SetFrameLevel(borderLevel)
    holder.border._msufLevel = borderLevel
  end

  local alpha = (tonumber(p and p.alpha) or 1) * (frame._msufPortraitForegroundAlpha or 1)
  if holder._msufHolderAlpha ~= alpha then
    holder:SetAlpha(alpha)
    holder._msufHolderAlpha = alpha
  end

  -- An armed group hit target cannot move during combat. Keep the art aligned
  -- with it and let the normal group refresh apply the current spec on regen.
  local button = frame._msufGFKind and frame.MSUFPortraitClickTarget
  local locked = button and button._msufAnchor and InCombatLockdown()
  if not SetPortraitBounds(holder, anchor, point, relPoint, x, y, width, height, locked) then
    MSUF.GF.DeferGroupRuntime("refresh", frame._msufGFKind, MSUF.GF.DIRTY_GEOMETRY)
    return
  end
  CachePortraitLayoutExtents(holder, anchor, frame, point, p, width, height, x, y)
  if UF.Shared and UF.Shared.LayoutPortraitImage then
    UF.Shared.LayoutPortraitImage(frame.portrait, holder, p and p.render ~= "CLASS" and p or nil,
      holder._msufLayoutWidth or width, holder._msufLayoutHeight or height)
  end
  if Model and holder.model3D then
    local modelWidth, modelHeight = holder._msufLayoutWidth or width, holder._msufLayoutHeight or height
    if point == "FULL" and holder._msufLayoutWidth == nil then
      -- A fill-the-bar portrait takes its size from the bar; read it here once
      -- so the model inset and pan use the real extent, not the size slider.
      local barWidth = anchor and anchor.GetWidth and tonumber(anchor:GetWidth()) or 0
      local barHeight = anchor and anchor.GetHeight and tonumber(anchor:GetHeight()) or 0
      if barWidth > 2 * x then modelWidth = barWidth - (2 * x) end
      if barHeight > 2 * y then modelHeight = barHeight - (2 * y) end
    end
    holder._msufModelWidth, holder._msufModelHeight = modelWidth, modelHeight
    Model.Layout(holder, p, modelWidth, modelHeight)
  end
end

local function UnitClassToken(unit)
  if UnitClass then
    local _, token = UnitClass(unit)
    if issecretvalue(token) ~= true and type(token) == "string" then
      return token
    end
  end
  return nil
end

local function BossPreviewActive(unit, frame)
  if type(unit) ~= "string" or not unit:match("^boss[1-5]$") then
    return false
  end
  if UnitExistsPlain(unit) then
    return false
  end
  return (frame and frame._msufBossPreviewForced == true)
    or PublicGlobals.MSUF2_BossUnitframePreviewActive == true
    or PublicGlobals.MSUF_BossTestMode == true
    or PublicGlobals.MSUF_PreviewTestMode == true
end

local function BossPreviewClassToken(unit, frame)
  if BossPreviewActive(unit, frame) then
    return BOSS_PREVIEW_CLASS
  end
  return nil
end

--- Arena previews seed a class identity into the synthetic unit state; use it
--- so class portraits render for opponents that do not exist yet.
local function ArenaPreviewClassToken(unit, frame)
  if type(unit) ~= "string" or not unit:match("^arena[1-5]$") then
    return nil
  end
  -- An opponent that arrives while the preview is open keeps its own class.
  if frame and frame._msufArenaPreviewForced == true and not UnitExistsPlain(unit) then
    local state = frame._msufUnitState
    local token = type(state) == "table" and state.classToken or nil
    if type(token) == "string" and token ~= "" then return token end
  end
  return nil
end

-- 3D render helpers; forward-declared so ApplyClassPortrait can drop a model
-- when configured opacity is 0%, while keeping the main chunk under local cap.
local ModelPath = {}

-- Configured 0% portrait opacity keeps the holder, click target and aura
-- anchors intact, but skips PlayerModel rendering, 2D and CLASS binds.
local function PortraitConfiguredVisible(p)
  local alpha = p and tonumber(p.alpha)
  return alpha == nil or alpha > 0
end

ApplyClassPortrait = function(texture, unit, p, class, frame, force, classProbed)
  if p and not PortraitConfiguredVisible(p) then
    if frame then ModelPath.Drop(frame) end
    if texture then
      ClearClassPortraitCache(texture)
      texture._msufPortraitKey = nil
      texture._msufPortraitGUID = nil
      SetShown(texture, false)
    end
    return
  end
  if not class then
    class = BossPreviewClassToken(unit, frame) or ArenaPreviewClassToken(unit, frame)
      or (classProbed ~= true and UnitClassToken(unit) or nil)
  end
  local frameUnit = frame and frame.MSUFUnitKey
  local classStyle = p and p.classStyle or "BLIZZARD"
  if texture
    and texture._msufPortraitClassReady == true
    and texture._msufPortraitClassUnit == unit
    and texture._msufPortraitClassFrameUnit == frameUnit
    and texture._msufPortraitClassToken == class
    and texture._msufPortraitClassStyle == classStyle
    and texture._msufPortraitClassFlip == (p and p.flip == true) then
    return
  end
  local PM = MSUF and MSUF.PortraitMedia
  local visual
  if class and PM and PM.ResolveClassPortrait then
    visual = PM.ResolveClassPortrait(class, classStyle)
  end
  if type(visual) == "table" then
    if visual.atlas and texture and texture.SetAtlas then
      SetAtlasCached(texture, visual.atlas)
      -- SetAtlas owns the sheet crop; texcoords set after it are local to the
      -- atlas. Sheet coordinates here would crop into a corner of the icon.
      local flip = p and p.flip == true
      SetTexCoordCached(texture, flip and 1 or 0, flip and 0 or 1, 0, 1)
    elseif visual.texture then
      SetTextureCached(texture, visual.texture)
      local left, right = visual.left or 0, visual.right or 1
      SetTexCoordCached(texture, p and p.flip and right or left, p and p.flip and left or right,
        visual.top or 0, visual.bottom or 1)
    else
      visual = nil
    end
  end
  if visual then
    if texture then
      texture._msufPortraitKey = BuildClassPortraitKey(unit, frame, p, class)
      texture._msufPortraitClassReady = true
      texture._msufPortraitClassUnit = unit
      texture._msufPortraitClassFrameUnit = frameUnit
      texture._msufPortraitClassToken = class
      texture._msufPortraitClassStyle = classStyle
      texture._msufPortraitClassFlip = p and p.flip == true
    end
    return
  end

  -- Match Blizzard's UnitFramePortrait_Update contract: a missing/transient
  -- class token falls back to the actual unit portrait and gets another chance
  -- when portrait data arrives. Never cache a question-mark as valid identity.
  ApplyUnitPortrait(texture, unit, frame, p, force)
end

local function BindUnitPortraitTexture(texture, unit, p)
  texture._msufTexture = nil
  texture._msufAtlas = nil
  -- The native renderer binds its render target to this region. The BLIZZARD
  -- shape requests the modern bust without the baked mask.
  SetPortraitTexture(texture, unit, (p and p.shape == "BLIZZARD") or nil)
  -- The native renderer can reset UVs even when the configured crop is unchanged.
  texture._msufL, texture._msufR, texture._msufT, texture._msufB = nil, nil, nil, nil
  SetTexCoordCached(texture, Get2DPortraitTexCoords(p))
end

-- 3D render helpers (declared above ApplyClassPortrait).
-- The base image hides under an active cast icon and for the invisible anchor.
function ModelPath.ImageVisible(frame)
  return frame._msufPortraitCastIconActive ~= true and frame._msufPortraitPositionAnchorOnly ~= true
end

--- Hands the portrait back from the 3D model to the 2D image. The texture
--- still holds whatever it showed before the model took over, so its key is
--- cleared and the next 2D bind resolves the native portrait again.
function ModelPath.Drop(frame)
  if frame._msufPortraitModelActive ~= true then return false end
  frame._msufPortraitModelActive = nil
  if Model then Model.Hide(frame.MSUFPortraitHolder) end
  local texture = frame.portrait
  if texture then
    texture._msufPortraitKey = nil
    texture._msufPortraitGUID = nil
    SetShown(texture, ModelPath.ImageVisible(frame))
  end
  return true
end

--- 3D half of ApplyUnitPortrait; false keeps the native 2D path. A visible
--- frame without its unit is either a preview (Edit Mode,
--- boss/arena test), where the player model stands in, or a live frame about to
--- be hidden by its unit watch, which simply keeps the model it shows.
function ModelPath.Apply(texture, unit, frame, p, force, guid, exists)
  local holder = frame.MSUFPortraitHolder
  if not (holder and unit) then return false end
  if exists == nil then exists = UnitExistsPlain(unit) end
  local bindUnit = unit
  if not exists then
    if frame._msufPortraitModelActive == true and holder.model3D and holder.model3D._msufUnit ~= nil then
      SetShown(texture, false)
      return true
    end
    bindUnit, guid = "player", nil
  end
  if not Model.Bind(frame, holder, bindUnit, p, guid, force, ModelPath.ImageVisible(frame),
    portraitUnitGeneration[bindUnit]) then
    return false
  end
  frame._msufPortraitModelActive = true
  SetShown(texture, false)
  return true
end

ApplyUnitPortrait = function(texture, unit, frame, p, force,
    keyPrepared, preparedKey, preparedGuid, preparedExists)
  if frame then
    frame._msufPortraitQueuedRevision = nil
    frame._msufPortraitAppliedRevision = frame._msufPortraitModelRevision
  end
  ClearClassPortraitCache(texture)
  if p and not PortraitConfiguredVisible(p) then
    if frame then ModelPath.Drop(frame) end
    if texture then
      texture._msufPortraitKey = nil
      texture._msufPortraitGUID = nil
      SetShown(texture, false)
    end
    return
  end
  local key, guid, exists
  if keyPrepared == true then
    key, guid, exists = preparedKey, preparedGuid, preparedExists
  end
  if Model and frame and p and p.render == "3D" then
    if ModelPath.Apply(texture, unit, frame, p, force, guid, exists) then
      -- The prepared key lets the next unchanged identity event stop early.
      texture._msufPortraitKey = key
      texture._msufPortraitGUID = nil
      return
    end
  end
  if frame and ModelPath.Drop(frame) then
    force = true
  end
  if BossPreviewActive(unit, frame) then
    SetTextureCached(texture, BOSS_PREVIEW_PORTRAIT)
    SetTexCoordCached(texture, Get2DPortraitTexCoords(p))
    SetVertexColorCached(texture, 1, 1, 1, 1)
    texture._msufPortraitKey = "BOSS_PREVIEW|" .. PortraitKeyPart(unit)
    return
  end
  if keyPrepared ~= true then
    if unit then
      guid = UnitGUID(unit)
      if issecretvalue(guid) == true then
        guid = nil
      end
    end
    key, exists = BuildUnitPortraitKey(unit, frame, p, guid)
  end

  if force ~= true and key ~= nil and texture._msufPortraitKey == key then
    return
  end

  BindUnitPortraitTexture(texture, unit, p)
  local selectedValue1
  if not (exists) then selectedValue1 = false end
  texture._msufPortraitGUID = guid or (selectedValue1)
  texture._msufPortraitKey = key
end

--- 12.1 turns hostile cast names into secrets, and comparing a secret throws.
--- A secret name still proves a cast exists, so check secrecy first and hand
--- the icon through; ApplyCastPortraitIcon already renders secret icons.
local function CastingIcon(unit)
  if UnitCastingInfo then
    local name, _, icon = UnitCastingInfo(unit)
    if issecretvalue(name) == true or name ~= nil then return icon end
  end
  return nil
end

local function ChannelIcon(unit)
  if UnitChannelInfo then
    local name, _, icon = UnitChannelInfo(unit)
    if issecretvalue(name) == true or name ~= nil then return icon end
  end
  return nil
end

local function ActiveCastIcon(unit, event)
  if not unit then return nil end
  if event == "UNIT_SPELLCAST_START" then
    return CastingIcon(unit)
  end
  if event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_EMPOWER_START" then
    return ChannelIcon(unit)
  end
  -- No `or` chain: branching on a secret icon value throws on 12.1.
  local icon = CastingIcon(unit)
  if issecretvalue(icon) == true or icon ~= nil then
    return icon
  end
  return ChannelIcon(unit)
end

local function ApplyCastPortraitIcon(frame, icon)
  local texture = EnsureCastPortraitIcon(frame)
  if not texture then
    return false
  end
  if issecretvalue(icon) == true then
    texture:SetTexture(icon)
    texture._msufTexture = nil
    texture._msufAtlas = nil
  else
    SetTextureCached(texture, icon)
  end
  SetTexCoordCached(texture, 0.08, 0.92, 0.08, 0.92)
  SetVertexColorCached(texture, 1, 1, 1, 1)
  SetShown(frame.portrait, false)
  -- The model is a child frame and would draw over this holder texture.
  if Model and frame._msufPortraitModelActive == true then
    Model.SetVisible(frame.MSUFPortraitHolder, false)
  end
  -- The native defensive AuraButton lives on the next absolute frame level.
  -- Keep normal cast state independent underneath it; Blizzard's secret
  -- button visibility reveals this texture automatically when no defensive is
  -- assigned, without an OnShow/OnHide hook on the restricted AuraButton.
  SetShown(texture, true)
  frame._msufPortraitCastIconActive = true
  return true
end

local function RestoreCastPortraitIcon(frame, forceHideIcon)
  if not frame then
    return
  end
  local texture = frame.MSUFPortraitCastIcon
  local active = frame._msufPortraitCastIconActive == true
    or (texture and texture._msufShown == true)
  frame._msufPortraitCastIconActive = nil
  if active then
    SetShown(texture, false)
    local imageVisible = frame._msufPortraitPositionAnchorOnly ~= true
    if Model and frame._msufPortraitModelActive == true then
      Model.SetVisible(frame.MSUFPortraitHolder, imageVisible)
      imageVisible = false
    end
    SetShown(frame.portrait, imageVisible)
  elseif forceHideIcon == true and texture then
    -- The active flag and the cached shown state can both go stale when the
    -- option is switched off while a cast overlay is up (deferred applies,
    -- combat lockdown). SetShown is a cached noop when already hidden, so
    -- hiding unconditionally here costs nothing and guarantees a disabled
    -- option can never leave a cast icon stuck next to the portrait.
    SetShown(texture, false)
  end
end

UpdateCastPortrait = function(frame, p, event)
  if not (frame and p and p.castSpellIcon == true) then
    RestoreCastPortraitIcon(frame, true)
    return false
  end
  local icon = ActiveCastIcon(frame.MSUFUnitKey, event)
  if issecretvalue(icon) == true or icon ~= nil then
    return ApplyCastPortraitIcon(frame, icon)
  end
  RestoreCastPortraitIcon(frame)
  return false
end

--- The colour of a portrait border style: stock class colour, reaction red /
--- orange / green, or the configured RGBA. `class` is a class token and
--- `reaction` the unit's reaction toward the player. The menu previews call
--- this too (Portrait.BorderColor), so they cannot drift from the live border.
local function BorderStyleColor(border, class, reaction)
  local style = border and border.style or "NONE"
  if style == "NONE" then
    return nil
  end
  if style == "CLASS_COLOR" then
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then
      return c.r or 1, c.g or 1, c.b or 1, 1
    end
    return 1, 1, 1, 1
  elseif style == "REACTION" then
    -- 12.1 can hand back a secret reaction for hostile units; any compare or
    -- coercion on it throws, so fall back to the neutral white tint instead.
    if issecretvalue(reaction) == true then
      reaction = nil
    else
      reaction = tonumber(reaction)
    end
    if reaction then
      if reaction <= 2 then return 1, 0, 0, 1 end
      if reaction <= 4 then return 1, 0.6, 0, 1 end
      return 0, 1, 0, 1
    end
    return 1, 1, 1, 1
  end
  return border.r or 1, border.g or 1, border.b or 1, border.a or 1
end
Portrait.BorderColor = BorderStyleColor

ResolvePortraitBorderColor = function(frame, p, class)
  local border = p and p.border
  local style = border and border.style or "NONE"
  local reaction
  if style == "CLASS_COLOR" then
    local unit = frame.MSUFUnitKey
    class = class or BossPreviewClassToken(unit, frame) or ArenaPreviewClassToken(unit, frame) or UnitClassToken(unit)
  elseif style == "REACTION" then
    reaction = UnitReaction and UnitReaction(frame.MSUFUnitKey, "player")
  end
  return BorderStyleColor(border, class, reaction)
end

PortraitBorderNeedsUpdate = function(event, p)
  if event == "MSUF_APPLY" or event == "MSUF_FORCE_UPDATE" then
    return true
  end
  -- The stock Blizzard dressing never tints, so no gameplay event can change
  -- it; class/reaction border colours are inert for this shape by design.
  if p and p.shape == "BLIZZARD" then
    return false
  end
  local style = p and p.border and p.border.style
  return DYNAMIC_PORTRAIT_BORDER[style] == true
end

--- Ring renderer for masked portrait shapes.
---
--- A straight four-edge border cannot follow a circle or diamond silhouette, so
--- shaped portraits get a single quad that is inflated by the border thickness
--- and clipped by the *same* mask shape at the *inflated* size. The portrait art
--- (masked at holder size) then covers the middle, leaving exactly a `thick`
--- wide outline that traces the shape. One texture plus one mask, both created
--- lazily and only ever touched from Apply -- there is no per-event cost.
---
--- The ring sits below the art on purpose. With a 2D portrait the art is opaque,
--- so only the outline stays visible; a class icon with a transparent glyph
--- margin will show the ring colour through it, which is what the portrait
--- background option is there for.
local function EnsurePortraitRing(holder)
  local ring = holder.ring
  if ring then
    return ring
  end
  if not holder.CreateTexture then
    return nil
  end
  ring = PixelLayoutRegion(holder:CreateTexture(nil, "BACKGROUND", nil, -2))
  ring:SetTexture(WHITE)
  ring._msufTexture = WHITE
  if holder.CreateMaskTexture and ring.AddMaskTexture then
    local mask = holder:CreateMaskTexture()
    ring:AddMaskTexture(mask)
    holder.ringMask = mask
  end
  holder.ring = ring
  return ring
end

local function LayoutPortraitRing(holder, shape, thick, r, g, b, a, p)
  local ring = EnsurePortraitRing(holder)
  if not ring then
    return
  end
  -- A 3D portrait cuts its shape out of the ring (MSUF_UF_PortraitModel.lua).
  local holeTexture = Model and p and p.render == "3D" and Model.RingHoleTexture(shape) or nil
  local holeWidth, holeHeight = 0, 0
  if holeTexture then
    -- LayoutPortrait already resolved the model extents (including fill-the-bar).
    holeWidth = tonumber(holder._msufModelWidth) or tonumber(holder._msufLayoutWidth) or tonumber(p.width) or tonumber(p.size) or 36
    holeHeight = tonumber(holder._msufModelHeight) or tonumber(holder._msufLayoutHeight) or tonumber(p.height) or tonumber(p.size) or 36
  end
  local key = shape .. "|" .. thick .. (holeTexture and ("|" .. holeWidth .. "x" .. holeHeight) or "")
  if holder._msufRingKey ~= key then
    local mask = holder.ringMask
    ring:ClearAllPoints()
    ring:SetPoint("TOPLEFT", holder, "TOPLEFT", -thick, thick)
    ring:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", thick, -thick)
    if mask then
      mask:ClearAllPoints()
      mask:SetPoint("TOPLEFT", holder, "TOPLEFT", -thick, thick)
      mask:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", thick, -thick)
      SetTextureCached(mask, PORTRAIT_MASKS[shape] or WHITE)
    end
    if Model then Model.LayoutRingHole(holder, ring, holeTexture, holeWidth, holeHeight) end
    holder._msufRingKey = key
  end
  SetVertexColorCached(ring, r, g, b, a)
  SetShown(ring, true)
end

--- Art border renderer: one texture, no mask, drawn on the border frame so it
--- sits on the portrait rim the way Blizzard's own portrait rings do. Because it
--- is above the art it also stays correct for class icons with a transparent
--- glyph margin, which the solid ring cannot do.
---
--- Everything here runs from Apply only, and re-running with an unchanged
--- shape/thickness/direction short-circuits on _msufArtKey, so a portrait with a
--- static border colour costs exactly nothing once the frame is built.
local function EnsurePortraitArtBorder(holder)
  local art = holder.artBorder
  if art then
    return art
  end
  local border = holder.border
  if not (border and border.CreateTexture) then
    return nil
  end
  art = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY", nil, 2))
  holder.artBorder = art
  return art
end

--- The ring art has a fixed proportion: its opening is PORTRAIT_RING_OPENING of
--- the texture. So the quad cannot pin both the opening and an absolute band
--- width -- inflating by a raw pixel thickness would make a *thin* border eat
--- further into the portrait, which is backwards. Instead the inflation is
--- derived from the portrait size so the opening lands on the portrait rim at
--- the default thickness, and the slider scales the whole ring from there:
--- thicker really does mean a bigger, chunkier ring sitting further out.
local PORTRAIT_RING_OPENING = 0.84
local PORTRAIT_RING_REFERENCE_THICKNESS = 2

--- Per axis: a non-square portrait needs a different inflation on each axis or
--- the ring opening only meets the rim on the shorter side and cuts into (or
--- floats off) the longer one. The mask stretches with the holder, and the ring
--- quad stretches the same way, so matching each axis keeps the two silhouettes
--- congruent at any aspect ratio.
local function PortraitRingAxisInflation(extent, thick)
  local inflation = extent
    * ((1 - PORTRAIT_RING_OPENING) / (2 * PORTRAIT_RING_OPENING))
    * (thick / PORTRAIT_RING_REFERENCE_THICKNESS)
  if inflation < 1 then
    inflation = 1
  end
  return math.floor(inflation + 0.5)
end

local function PortraitRingInflation(holder, p, thick)
  local width = tonumber(holder._msufLayoutWidth) or tonumber(p and p.width) or tonumber(holder._msufWidth) or 0
  local height = tonumber(holder._msufLayoutHeight) or tonumber(p and p.height) or tonumber(holder._msufHeight) or 0
  if width <= 0 then
    width = tonumber(p and p.size) or 36
  end
  if height <= 0 then
    height = tonumber(p and p.size) or 36
  end
  return PortraitRingAxisInflation(width, thick), PortraitRingAxisInflation(height, thick)
end

local function LayoutPortraitArtBorder(holder, p, shape, thick, direction, r, g, b, a)
  local art = EnsurePortraitArtBorder(holder)
  if not art then
    return false
  end
  local inflateX, inflateY = PortraitRingInflation(holder, p, thick)
  local key = shape .. "|" .. inflateX .. "|" .. inflateY .. "|" .. direction
  if holder._msufArtKey ~= key then
    art:ClearAllPoints()
    art:SetPoint("TOPLEFT", holder, "TOPLEFT", -inflateX, inflateY)
    art:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", inflateX, -inflateY)
    local texture = PORTRAIT_RING_ART[shape] or PORTRAIT_RING_ART.SQUARE
    local rotation = PORTRAIT_RING_ROTATION.UP
    if shape == "SHIELD" then
      texture = SHIELD_RING_LIGHT[direction] or texture
    else
      rotation = PORTRAIT_RING_ROTATION[direction] or rotation
    end
    SetTextureCached(art, texture)
    art:SetTexCoord(rotation[1], rotation[2], rotation[3], rotation[4],
      rotation[5], rotation[6], rotation[7], rotation[8])
    -- SetTextureCached tracks the 4-argument coords; the 8-argument rotation
    -- lives on _msufArtKey instead, so clear the stale 4-argument memo.
    art._msufL, art._msufR, art._msufT, art._msufB = nil, nil, nil, nil
    holder._msufArtKey = key
  end
  SetVertexColorCached(art, r, g, b, a)
  SetShown(art, true)
  return true
end

ApplyBlizzardPortraitMask = function(mask, p)
  SetMaskTextureCached(mask, LEGACY_BLIZZARD_PORTRAIT and PORTRAIT_MASKS.CIRCLE or Details.GetBlizzardMask(p))
  return true
end

local function EnsureBlizzardPortraitRing(holder)
  local ring = holder.blizzRing
  if ring then
    return ring
  end
  local border = holder.border
  if not (border and border.CreateTexture) then
    return nil
  end
  -- Match the portrait mask's bounds without independently rounding the rim.
  ring = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY", nil, 2), true)
  ring:SetSnapToPixelGrid(false)
  ring:SetTexelSnappingBias(0)
  holder.blizzRing = ring
  return ring
end

local function EnsureBlizzardPortraitCorner(holder)
  local corner = holder.blizzCorner
  if corner then return corner end
  local border = holder.border
  if not (border and border.CreateTexture) then return nil end
  corner = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY", nil, 3), true)
  corner:SetSnapToPixelGrid(false)
  corner:SetTexelSnappingBias(0)
  holder.blizzCorner = corner
  return corner
end

local function LayoutBlizzardPortraitCorner(holder, p)
  local corner = holder.blizzCorner
  if not (p and p.blizzardCorner == true) then
    SetShown(corner, false)
    return
  end
  -- Mock surfaces pass the session's atlas capability, without querying a
  -- live region or repeating the native probe on each menu repaint.
  local available = p.blizzardCornerAvailable
  if available == nil then
    local getAtlasInfo = C_Texture and C_Texture.GetAtlasInfo
    available = MSUF.Client.IsForever == true
      or (getAtlasInfo and getAtlasInfo(BLIZZARD_PORTRAIT_CORNER_ATLAS))
  end
  if not available then
    SetShown(corner, false)
    return
  end
  corner = EnsureBlizzardPortraitCorner(holder)
  if not corner then return end
  local width = tonumber(holder._msufLayoutWidth) or tonumber(p.width) or tonumber(p.size) or 36
  local height = tonumber(holder._msufLayoutHeight) or tonumber(p.height) or tonumber(p.size) or 36
  SetAtlasCached(corner, BLIZZARD_PORTRAIT_CORNER_ATLAS)
  Details.LayoutBlizzardCorner(corner, holder, width, height, p)
  SetVertexColorCached(corner, 1, 1, 1, 1)
  SetShown(corner, true)
end

--- Mask and rim use identical bounds; the mask edge lies under the gold.
local function LayoutBlizzardPortraitRing(holder, p)
  if LEGACY_BLIZZARD_PORTRAIT then
    return LayoutPortraitArtBorder(holder, p, "CIRCLE", 2, "UP", 1, 0.82, 0.3, 1)
  end
  local ring = EnsureBlizzardPortraitRing(holder)
  if not ring then return false end
  -- A full native Blizzard frame atlas already contains this exact gold rim.
  -- Profiles that use that atlas keep the native corner embellishment but can
  -- suppress MSUF's standalone copy so the rim is not drawn twice.
  if p and p.blizzardStandaloneRing == false then
    SetShown(ring, false)
    if holder.blizzRingMirror then SetShown(holder.blizzRingMirror, false) end
    LayoutBlizzardPortraitCorner(holder, p)
    return true
  end
  if not holder._msufBlizzRingKey then
    ring:ClearAllPoints()
    ring:SetAllPoints(holder)
    holder._msufBlizzRingKey = true
  end
  SetTextureCached(ring, BLIZZARD_PORTRAIT_RING)
  Details.PaintBlizzardDirection(ring, p)
  SetVertexColorCached(ring, 1, 1, 1, 1)
  SetShown(ring, true)
  if holder.blizzRingMirror then SetShown(holder.blizzRingMirror, false) end
  LayoutBlizzardPortraitCorner(holder, p)
  return true
end

-- Hides everything drawn around the portrait texture: backdrop, rings, dragon, edges.
local function HidePortraitDecor(holder)
  if holder.bg then SetShown(holder.bg, false) end
  if holder.ring then SetShown(holder.ring, false) end
  if holder.artBorder then SetShown(holder.artBorder, false) end
  if holder.blizzRing then SetShown(holder.blizzRing, false) end
  if holder.blizzRingMirror then SetShown(holder.blizzRingMirror, false) end
  if holder.blizzCorner then SetShown(holder.blizzCorner, false) end
  if holder.blizzElite then SetShown(holder.blizzElite, false) end
  if holder.edges then
    for i = 1, 4 do SetShown(holder.edges[i], false) end
  end
end

-- The four edge strips, the ring and the dragon art border: every border
-- renderer LayoutPortraitBorder can leave idle.
local function HideBorderRenderers(holder, edges)
  for i = 1, 4 do
    SetShown(edges[i], false)
  end
  if holder.ring then
    SetShown(holder.ring, false)
  end
  if holder.artBorder then
    SetShown(holder.artBorder, false)
  end
end

LayoutPortraitBorder = function(holder, p, r, g, b, a)
  local border = holder and holder.border
  local edges = holder and holder.edges
  if not (border and edges) then
    return
  end
  -- The BLIZZARD shape carries its own stock dressing: the gold ring always
  -- shows and replaces every MSUF border renderer, so the border style and
  -- colour settings are deliberately inert here.
  if p and p.shape == "BLIZZARD" then
    HideBorderRenderers(holder, edges)
    LayoutBlizzardPortraitRing(holder, p)
    return
  end
  if holder.blizzRing then
    SetShown(holder.blizzRing, false)
  end
  if holder.blizzRingMirror then
    SetShown(holder.blizzRingMirror, false)
  end
  if holder.blizzCorner then
    SetShown(holder.blizzCorner, false)
  end
  if not r then
    HideBorderRenderers(holder, edges)
    return
  end

  local cfg = p and p.border
  local thick = max(1, tonumber(cfg and cfg.thickness) or 2)
  local shape = p and p.shape or "SQUARE"

  -- Relief art replaces both geometric renderers for every shape.
  if cfg and cfg.art == "RELIEF" then
    local direction = cfg.direction or "UP"
    if LayoutPortraitArtBorder(holder, p, shape, thick, direction, r, g, b, a) then
      for i = 1, 4 do
        SetShown(edges[i], false)
      end
      if holder.ring then
        SetShown(holder.ring, false)
      end
      return
    end
  elseif holder.artBorder then
    SetShown(holder.artBorder, false)
  end

  if SHAPED_PORTRAIT_BORDER[shape] == true then
    for i = 1, 4 do
      SetShown(edges[i], false)
    end
    LayoutPortraitRing(holder, shape, thick, r, g, b, a, p)
    return
  end
  if holder.ring then
    SetShown(holder.ring, false)
  end

  local fill = cfg and cfg.fill == true
  local key = thick .. "|" .. (fill and "1" or "0")
  local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
  if holder._msufBorderKey ~= key then
    top:ClearAllPoints()
    bottom:ClearAllPoints()
    left:ClearAllPoints()
    right:ClearAllPoints()
    if fill then
      top:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
      top:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
      bottom:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
      bottom:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
      left:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
      left:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", 0, 0)
      right:SetPoint("TOPRIGHT", holder, "TOPRIGHT", 0, 0)
      right:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", 0, 0)
    else
      top:SetPoint("TOPLEFT", holder, "TOPLEFT", -thick, thick)
      top:SetPoint("TOPRIGHT", holder, "TOPRIGHT", thick, thick)
      bottom:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", -thick, -thick)
      bottom:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", thick, -thick)
      left:SetPoint("TOPLEFT", holder, "TOPLEFT", -thick, thick)
      left:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", -thick, -thick)
      right:SetPoint("TOPRIGHT", holder, "TOPRIGHT", thick, thick)
      right:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", thick, -thick)
    end
    top:SetHeight(thick)
    bottom:SetHeight(thick)
    left:SetWidth(thick)
    right:SetWidth(thick)
    holder._msufBorderKey = key
  end
  for i = 1, 4 do
    SetVertexColorCached(edges[i], r, g, b, a)
    SetShown(edges[i], true)
  end
end

-- Explicit paint entry points take a region surface and plain compiled inputs.
-- They neither resolve a unit nor register the surface with the live engine.
Portrait.PaintBorder = LayoutPortraitBorder
Portrait.PaintBlizzardBorder = LayoutBlizzardPortraitRing
Portrait.PaintMask = ApplyPortraitMask
Portrait.RingInflation = PortraitRingInflation

--- The backdrop behind the portrait image; a 3D model draws over it. CLASS
--- tints players in their class colour and REACTION any unit in its reaction
--- colour; an NPC in CLASS, an unknown class or a secret reaction keeps the
--- configured colour. Cached setters make an unchanged repaint free.
local function PaintPortraitBackground(holder, p, class, reaction)
  local bg = holder and holder.bg
  local cfg = p and p.bg
  if not bg then
    return
  end
  if not (cfg and cfg.enabled == true) then
    SetShown(bg, false)
    return
  end
  local r, g, b = cfg.r or 0.05, cfg.g or 0.05, cfg.b or 0.05
  if cfg.mode == "CLASS" then
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then r, g, b = color.r or r, color.g or g, color.b or b end
  elseif cfg.mode == "REACTION" then
    if issecretvalue(reaction) == true then reaction = nil else reaction = tonumber(reaction) end
    if reaction then
      if reaction <= 2 then
        r, g, b = 1, 0, 0
      elseif reaction <= 4 then
        r, g, b = 1, 0.6, 0
      else
        r, g, b = 0, 1, 0
      end
    end
  end
  SetVertexColorCached(bg, r, g, b, cfg.a or 0.85)
  SetShown(bg, true)
end
Portrait.BackgroundColor = PaintPortraitBackground

--- Live frames: reads the class or reaction only when the tint needs it.
local function ApplyPortraitBackground(frame, p)
  local cfg = p and p.bg
  local class, reaction
  if cfg and cfg.enabled == true then
    local unit = frame.MSUFUnitKey
    if cfg.mode == "CLASS" then
      class = BossPreviewClassToken(unit, frame) or ArenaPreviewClassToken(unit, frame)
      if not class and PlainUnitBool(UnitIsPlayer, unit, false) then class = UnitClassToken(unit) end
    elseif cfg.mode == "REACTION" and unit and UnitReaction then
      reaction = UnitReaction(unit, "player")
    end
  end
  PaintPortraitBackground(frame.MSUFPortraitHolder, p, class, reaction)
end

-- Blizzard separates its dragon from the base ring. Geometry follows
-- upstream/live and upstream/forever TargetFrame.xml: the 58px portrait is
-- TOPRIGHT -26,-19, the dragon -11,-8 (winged boss: 8,-8).
local CLASSIFICATION_DRAGONS = {
  elite = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold", x = 15 },
  rareelite = { atlas = "ui-hud-unitframe-target-portraiton-boss-rare-silver", x = 15 },
  rare = { atlas = "ui-hud-unitframe-target-portraiton-boss-rare-silver", x = 15 },
  worldboss = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", x = 34 },
}

function Portrait.PaintClassification(holder, enabled, classification, width, height, renderParent, p, unit)
  if not holder then return end
  local dragon = holder.blizzElite
  if p and p.dragonArtwork == true then
    enabled, classification = p.enabled == true, "elite"
  end
  -- Classification may be restricted on Retail; never index a secret value.
  if issecretvalue and issecretvalue(classification) then classification = nil end
  local style = enabled and classification and CLASSIFICATION_DRAGONS[classification]
  if not style then
    if dragon then SetShown(dragon, false) end
    return
  end
  local atlasInfo = style.info
  if not atlasInfo then
    local getInfo = C_Texture and C_Texture.GetAtlasInfo
    atlasInfo = getInfo and getInfo(style.atlas)
    if not atlasInfo then
      if dragon then SetShown(dragon, false) end
      return
    end
    style.info = atlasInfo
  end
  local parent = Details.DragonParent(holder, p, renderParent)
  if not dragon then
    local border = parent
    dragon = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY", nil, 3), true)
    dragon:SetSnapToPixelGrid(false)
    dragon:SetTexelSnappingBias(0)
    dragon._msufDragonParent = parent
    holder.blizzElite = dragon
  elseif dragon._msufDragonParent ~= parent then
    dragon:SetParent(parent)
    dragon._msufDragonParent = parent
  end
  if dragon._msufDragonAtlas ~= style.atlas then
    dragon:SetAtlas(style.atlas)
    dragon:SetVertexColor(1, 1, 1, 1)
    dragon._msufDragonAtlas = style.atlas
    dragon._msufDragonFlip, dragon._msufDragonR = nil, nil
  end
  width = width or holder._msufLayoutWidth or holder:GetWidth()
  height = height or holder._msufLayoutHeight or holder:GetHeight()
  local scale, x, y = p and p.dragonScale or 1, p and p.dragonX or 0, p and p.dragonY or 0
  local flip = p and p.dragonFlip == true
  if dragon._msufDragonWidth ~= width or dragon._msufDragonHeight ~= height
    or dragon._msufDragonLayoutAtlas ~= style.atlas or dragon._msufDragonScale ~= scale
    or dragon._msufDragonX ~= x or dragon._msufDragonY ~= y or dragon._msufDragonAnchorFlip ~= flip then
    dragon:ClearAllPoints()
    local anchor = flip and "TOPLEFT" or "TOPRIGHT"
    dragon:SetPoint(anchor, holder, anchor, (flip and -1 or 1) * style.x * width / 58 * scale + x, 11 * height / 58 * scale + y)
    dragon:SetSize(atlasInfo.width * width / 58 * scale, atlasInfo.height * height / 58 * scale)
    dragon._msufDragonScale, dragon._msufDragonX, dragon._msufDragonY = scale, x, y
    dragon._msufDragonAnchorFlip = flip
    dragon._msufDragonWidth, dragon._msufDragonHeight = width, height
    dragon._msufDragonLayoutAtlas = style.atlas
  end
  Details.StyleDragon(dragon, p, unit)
  SetShown(dragon, true)
end

-- Session-only decoration preview; the saved portrait settings remain authoritative.
local classificationPreview = {}
function Portrait.GetClassificationPreview(scope)
  if classificationPreview.scope == scope then return classificationPreview.classification end
end

local function UpdatePortraitClassification(frame, p)
  p = p or (frame.MSUFSpec and frame.MSUFSpec.portrait)
  local classification
  local enabled = p and p.enabled == true
  local unit = frame.MSUFUnitKey
  if enabled and p.dragonArtwork ~= true then
    enabled = p.shape == "BLIZZARD" and p.blizzardElite == true and Details.DragonAllowed(p, unit)
  end
  if enabled and p.dragonArtwork ~= true and unit then
    classification = Portrait.GetClassificationPreview(frame.MSUFSpec and frame.MSUFSpec.key or unit)
    if not classification and BossPreviewActive(unit, frame) then classification = "worldboss" end
    if not classification and UnitClassification then
      local skipClassification = IS_FOREVER and (unit == "player" or PlainUnitBool(UnitIsPlayer, unit, true))
      if not skipClassification then classification = UnitClassification(unit) end
    end
  end
  Portrait.PaintClassification(frame.MSUFPortraitHolder, enabled, classification, nil, nil, nil, p, unit)
end

local function StopClassificationPreview()
  Portrait.SetClassificationPreview(nil)
end

function Portrait.SetClassificationPreview(scope, classification)
  local active = type(scope) == "string" and type(classification) == "string"
    and CLASSIFICATION_DRAGONS[classification] ~= nil
  if active and InCombatLockdown and InCombatLockdown() then active = false end
  classificationPreview.scope = active and scope or nil
  classificationPreview.classification = active and classification or nil
  local driver = classificationPreview.driver
  if active and not driver then
    driver = PixelLayoutRegion(CreateFrame("Frame"))
    driver:SetScript("OnEvent", StopClassificationPreview)
    classificationPreview.driver = driver
  end
  if driver then
    if active then driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    else driver:UnregisterEvent("PLAYER_REGEN_DISABLED") end
  end
  -- Repaint both the previous scope and the new one without reapplying layouts
  -- or resolving portrait images. Hidden unit frames keep their normal visibility.
  if UF and UF.ForEachFrame then UF.ForEachFrame(UpdatePortraitClassification) end
  return active
end

function Portrait.GetEvents(frame, spec)
  local p = spec and spec.portrait
  if p and p.enabled == true then
    local unit = frame and frame.MSUFUnitKey or spec and spec.unit
    local castSpellIcon = p.castSpellIcon == true
    local events
    if p.render == "CLASS" then
      events = castSpellIcon and PORTRAIT_CLASS_CAST_EVENTS or PORTRAIT_CLASS_EVENTS
    elseif unit == "player" or (spec and spec.key == "player") then
      events = castSpellIcon and PORTRAIT_2D_PLAYER_CAST_EVENTS or PORTRAIT_2D_PLAYER_EVENTS
    elseif unit == "targettarget" or unit == "focustarget" or unit == "pettarget" then
      events = castSpellIcon and PORTRAIT_2D_DEPENDENT_CAST_EVENTS or PORTRAIT_2D_DEPENDENT_EVENTS
    elseif spec and spec.scope == "group" then
      events = castSpellIcon and GROUP_PORTRAIT_2D_CAST_EVENTS or GROUP_PORTRAIT_2D_EVENTS
    else
      events = castSpellIcon and PORTRAIT_2D_CAST_EVENTS or PORTRAIT_2D_EVENTS
    end
    -- A reaction border or background and the dragon's instance rule follow UNIT_FACTION.
    if (p.border and p.border.style == "REACTION")
      or (p.bg and p.bg.enabled == true and p.bg.mode == "REACTION")
      or Details.DragonFollowsReaction(p) then
      events = WithPortraitReactionEvent(events)
    end
    if p.dragonArtwork ~= true and p.shape == "BLIZZARD" and p.blizzardElite == true then
      return WithPortraitClassificationEvent(events)
    end
    return events
  end
  return EMPTY_EVENTS
end

function Portrait.GetUnitlessEvents(frame, spec)
  local p = spec and spec.portrait
  if not (p and p.enabled == true) then
    return EMPTY_EVENTS
  end
  local unit = frame and frame.MSUFUnitKey or spec and spec.unit
  -- Portrait details only extend the per-unit set (MSUF_UF_PortraitDetails.lua).
  if p.render == "CLASS" then
    return Details.UnitlessEvents(PORTRAIT_UNITLESS_EVENTS, p)
  end
  if spec and spec.scope == "group" then
    return Details.UnitlessEvents(PORTRAIT_UNITLESS_EVENTS, p)
  end
  if unit == "target" then
    return Details.UnitlessEvents(TARGET_PORTRAIT_EXTRA_EVENTS, p)
  elseif unit == "targettarget" then
    return Details.UnitlessEvents(TARGET_PORTRAIT_EXTRA_EVENTS, p)
  end
  return Details.UnitlessEvents(PORTRAIT_UNITLESS_EVENTS, p)
end

function Portrait.IsEnabled(frame, spec)
  return spec and spec.portrait and spec.portrait.enabled == true
end

function Portrait.Create(frame)
  EnsurePortrait(frame)
end

--- Keeps the configured portrait geometry available as an invisible anchor for
--- another portrait-plane element. Defensive auras use this only on the player
--- frame when the portrait itself is disabled. It is a config-apply cold path:
--- no events, timers, portrait texture reads, or per-frame updates are added.
function Portrait.AcquirePositionAnchor(frame, p)
  if not frame then
    return nil
  end
  p = p or (frame.MSUFSpec and frame.MSUFSpec.portrait)
  if not p then
    return nil
  end
  local holder = EnsurePortrait(frame)
  ApplyPortraitClickTarget(frame, nil)
  frame._msufPortraitFrameHeight = frame.MSUFSpec and frame.MSUFSpec.height or nil
  LayoutPortrait(frame, p)
  ApplyPortraitMask(holder, p)
  frame._msufPortraitPositionAnchorOnly = true
  ModelPath.Drop(frame)
  if Model then Model.Untrack(frame) end
  if holder.innerShadow then holder.innerShadow:Hide() end
  SetShown(frame.portrait, false)
  if frame.MSUFPortraitCastIcon then SetShown(frame.MSUFPortraitCastIcon, false) end
  HidePortraitDecor(holder)
  SetShown(holder, true)
  return holder
end

--- The holder an aura lane on the portrait hangs on. A lane that keeps the portrait's place brings the holder of a
--- switched-off portrait back as that anchor.
function Portrait.LaneHolder(frame, lane)
  local p = lane.portraitPositionWhenDisabled == true and frame.MSUFSpec and frame.MSUFSpec.portrait
  if p and p.enabled ~= true then Portrait.AcquirePositionAnchor(frame, p) end
  return frame.MSUFPortraitHolder
end

function Portrait.ReleasePositionAnchor(frame)
  if not (frame and frame._msufPortraitPositionAnchorOnly == true) then
    return false
  end
  frame._msufPortraitPositionAnchorOnly = nil
  local p = frame.MSUFSpec and frame.MSUFSpec.portrait
  if p and p.enabled == true then
    return true
  end
  local holder = frame.MSUFPortraitHolder
  if holder then SetShown(holder, false) end
  if frame.portrait then SetShown(frame.portrait, false) end
  return true
end

function Portrait.Apply(frame, spec)
  if frame._msufGFIsPreviewFrame and not frame._msufPreviewScope then
    frame._msufPeerPortraitClass = frame._msufPortraitSampleClass
    if frame._msufPeerPortraitClass then
      if Model then Model.Untrack(frame) end
      return Portrait.SceneApply(frame, spec, true)
    end
  end
  frame._msufPortraitQueuedRevision = nil
  local p = spec and spec.portrait
  local holder = EnsurePortrait(frame)
  if frame then
    frame._msufPortraitRuntimeCfg = p
    frame._msufPortraitFrameHeight = spec and spec.height or nil
  end
  if not (p and p.enabled == true) then
    Portrait.Disable(frame)
    return
  end
  SyncPlayerPortraitWorldEvent(frame, spec, p)
  frame._msufPortraitPositionAnchorOnly = nil
  frame._msufUpdatePortraitConnection = Portrait.UpdateConnectionState
  if p.castSpellIcon == true then
    EnsureCastPortraitIcon(frame)
  else
    RestoreCastPortraitIcon(frame, true)
  end
  -- The model exists before layout so LayoutPortrait sizes and frames it.
  local configuredVisible = PortraitConfiguredVisible(p)
  if Model and p.render == "3D" and configuredVisible then
    Model.Ensure(holder)
    Model.Track(frame)
  else
    ModelPath.Drop(frame)
    if Model then Model.Untrack(frame) end
  end
  LayoutPortrait(frame, p)
  ApplyPortraitMask(holder, p)
  ApplyPortraitBackground(frame, p)
  Details.ApplyShadow(holder, p)
  LayoutPortraitBorder(holder, p, ResolvePortraitBorderColor(frame, p))
  UpdatePortraitClassification(frame, p)
  SetShown(holder, true)
  ApplyPortraitClickTarget(frame, p)
  -- Base portrait and optional cast texture remain normal background regions.
  -- A visible native defensive AuraButton covers both from the next frame
  -- level; when Blizzard hides it, no MSUF visibility transition is required.
  SetShown(frame.portrait, configuredVisible and frame._msufPortraitModelActive ~= true)
  if frame.portrait then
    if not configuredVisible then
      frame._msufPortraitNeedsVisibleRefresh = nil
      frame._msufPortraitForceRefresh = nil
      frame.portrait._msufPortraitKey = nil
      frame.portrait._msufPortraitGUID = nil
      ClearClassPortraitCache(frame.portrait)
    elseif PortraitFrameVisible(frame) then
      local force = frame._msufPortraitForceRefresh == true
      frame._msufPortraitNeedsVisibleRefresh = nil
      local showingCast = p.castSpellIcon == true and UpdateCastPortrait(frame, p) or false
      if not showingCast then
        frame._msufPortraitForceRefresh = nil
        if p.render == "CLASS" then
          ApplyClassPortrait(frame.portrait, frame.MSUFUnitKey, p, nil, frame, force)
        else
          ApplyUnitPortrait(frame.portrait, frame.MSUFUnitKey, frame, p, force)
        end
      end
    else
      frame._msufPortraitNeedsVisibleRefresh = true
      if p.render ~= "CLASS" then
        SetTexCoordCached(frame.portrait, Get2DPortraitTexCoords(p))
      end
    end
  end
end

--- Paint the sample's portrait and border without consulting the frame's unit.
--- Edit Mode requests a class portrait when the player is hidden.
function Portrait.SceneApply(frame, spec, classOnly)
  frame._msufPortraitQueuedRevision = nil
  local p = spec and spec.portrait
  local holder = EnsurePortrait(frame)
  frame._msufPortraitRuntimeCfg = p
  frame._msufPortraitFrameHeight = spec and spec.height or nil
  if not (p and p.enabled == true) then
    Portrait.Disable(frame)
    return
  end
  frame._msufPortraitPositionAnchorOnly = nil
  frame._msufUpdatePortraitConnection = nil
  frame._msufPortraitNeedsVisibleRefresh = nil
  frame._msufPortraitForceRefresh = nil
  RestoreCastPortraitIcon(frame, true)
  local configuredVisible = PortraitConfiguredVisible(p)
  local useModel = Model and p.render == "3D" and not classOnly and configuredVisible
  if useModel then
    Model.Ensure(holder)
  else
    ModelPath.Drop(frame)
  end
  LayoutPortrait(frame, p)
  ApplyPortraitMask(holder, p)
  local class = frame._msufPortraitSampleClass
  PaintPortraitBackground(holder, p, class, frame._msufSampleReaction or 5)
  Details.ApplyShadow(holder, p)
  LayoutPortraitBorder(holder, p, BorderStyleColor(p.border, class, frame._msufSampleReaction or 5))
  UpdatePortraitClassification(frame, p)
  SetShown(holder, true)
  local texture = frame.portrait
  -- Live preview: the sample's live unit, otherwise the player stands in. The
  -- model is bound again only when that unit or its GUID changes, so slider
  -- drags replay the camera without reloading the model.
  if not configuredVisible then
    ModelPath.Drop(frame)
    ClearClassPortraitCache(texture)
    if texture then
      texture._msufPortraitKey = nil
      texture._msufPortraitGUID = nil
    end
    SetShown(texture, false)
    return
  end
  if useModel and Model.BindScene(holder, frame._msufSamplePortraitUnit, p) then
    frame._msufPortraitModelActive = true
    ClearClassPortraitCache(texture)
    SetShown(texture, false)
    return
  end
  ModelPath.Drop(frame)
  SetShown(texture, true)
  local unit = SetPortraitTexture and frame._msufSamplePortraitUnit
  local art = frame._msufSamplePortraitArt
  if p.render ~= "CLASS" and (unit or art) then
    ClearClassPortraitCache(texture)
    if unit then
      BindUnitPortraitTexture(texture, unit, p)
    else
      SetTextureCached(texture, art)
      SetTexCoordCached(texture, Get2DPortraitTexCoords(p))
    end
    SetVertexColorCached(texture, 1, 1, 1, 1)
  elseif type(class) == "string" then
    ApplyClassPortrait(texture, nil, p, class, frame)
  end
end

--- Scene form: the dragon / elite dressing from the sample's classification.
function Portrait.PaintSample(frame, sample)
  local p = frame._msufPortraitRuntimeCfg
  if not (p and p.enabled == true and frame.MSUFPortraitHolder) then return end
  local unit = frame.MSUFUnitKey
  local enabled = true
  if p.dragonArtwork ~= true then
    enabled = p.shape == "BLIZZARD" and p.blizzardElite == true and Details.DragonAllowed(p, unit)
  end
  local classification = enabled and p.dragonArtwork ~= true and unit and sample.classification or nil
  Portrait.PaintClassification(frame.MSUFPortraitHolder, enabled, classification, nil, nil, nil, p, unit)
end

function Portrait.Disable(frame)
  frame._msufPortraitQueuedRevision = nil
  ApplyPortraitClickTarget(frame, nil)
  SyncPlayerPortraitWorldEvent(frame, frame and frame.MSUFSpec, nil)
  ModelPath.Drop(frame)
  if Model then Model.Untrack(frame) end
  local holder = frame.MSUFPortraitHolder
  frame._msufPortraitNeedsVisibleRefresh = nil
  frame._msufPortraitForceRefresh = nil
  frame._msufUpdatePortraitConnection = nil
  frame._msufPortraitRuntimeCfg = nil
  frame._msufPortraitFrameHeight = nil
  frame._msufPortraitPositionAnchorOnly = nil
  frame._msufPortraitCastIconActive = nil
  if frame.MSUFPortraitCastIcon then
    SetShown(frame.MSUFPortraitCastIcon, false)
  end
  if frame.portrait then
    ClearPortraitGUID(frame.portrait)
  end
  if holder then
    SetShown(holder, false)
    HidePortraitDecor(holder)
  elseif frame.portrait then
    SetShown(frame.portrait, false)
  end
end

function Portrait.UpdateConnectionState(frame, event, unit)
  local p = frame._msufPortraitRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.portrait)
  local texture = frame.portrait
  if not (p and p.enabled == true and texture and frame.MSUFPortraitHolder) then
    return
  end
  frame._msufPortraitForceRefresh = true
  if not PortraitFrameVisible(frame) then
    frame._msufPortraitNeedsVisibleRefresh = true
    return
  end
  unit = unit or frame.MSUFUnitKey
  if frame._msufPortraitForceRefresh == true or UnitPortraitKeyChanged(texture, unit, frame, p) then
    ApplyPortraitUpdate(frame)
  else
    frame._msufPortraitNeedsVisibleRefresh = nil
    frame._msufPortraitForceRefresh = nil
  end
  if PortraitBorderNeedsUpdate(event, p) then
    LayoutPortraitBorder(frame.MSUFPortraitHolder, p, ResolvePortraitBorderColor(frame, p))
  end
  if p.bg and p.bg.dynamic == true then ApplyPortraitBackground(frame, p) end
end

function Portrait.Update(frame, event, unit)
  if frame._msufPeerPortraitClass then return end
  local p = frame._msufPortraitRuntimeCfg or (frame.MSUFSpec and frame.MSUFSpec.portrait)
  local texture = frame.portrait
  if not (p and p.enabled == true and texture and frame.MSUFPortraitHolder) then
    return
  end
  unit = unit or frame.MSUFUnitKey
  if p.render ~= "CLASS" and PORTRAIT_UNIT_STATE_EVENTS[event] == true then
    BumpPortraitGenerationForEvent(event, unit)
  end
  local identityVisual = event == "MSUF_UNIT_IDENTITY_VISUAL"
    or event == "MSUF_UNIT_IDENTITY_SOFT"
    or event == "MSUF_UNIT_IDENTITY_SOFT_VISUAL"
  local forceRefresh = PORTRAIT_GUID_BUST_EVENTS[event] == true
  if forceRefresh then
    frame._msufPortraitForceRefresh = true
  end
  if p.render ~= "CLASS" and PORTRAIT_MODEL_REFRESH_EVENTS[event] then
    frame._msufPortraitModelRevision = (frame._msufPortraitModelRevision or 0) + 1
  end
  if not PortraitFrameVisible(frame) then
    frame._msufPortraitNeedsVisibleRefresh = true
    return
  end

  -- A cast never changes the unit, so it never changes the dragon or a class or reaction tint.
  local castEvent = PORTRAIT_CAST_EVENT[event] == true
  local dynamicBg = p.bg and p.bg.dynamic == true and not castEvent
  if event == "UNIT_FACTION" then
    if Details.DragonFollowsReaction(p) then UpdatePortraitClassification(frame, p) end
    if PortraitBorderNeedsUpdate(event, p) then
      LayoutPortraitBorder(frame.MSUFPortraitHolder, p, ResolvePortraitBorderColor(frame, p))
    end
    if dynamicBg then ApplyPortraitBackground(frame, p) end
    return
  end
  if (p.dragonArtwork == true or p.blizzardElite == true) and not castEvent then
    UpdatePortraitClassification(frame, p)
  end
  if event == "UNIT_CLASSIFICATION_CHANGED" then return end

  local showingCast = p.castSpellIcon == true and UpdateCastPortrait(frame, p, event) or false
  if showingCast then
    if PortraitBorderNeedsUpdate(event, p) then
      LayoutPortraitBorder(frame.MSUFPortraitHolder, p, ResolvePortraitBorderColor(frame, p))
    end
    if dynamicBg then ApplyPortraitBackground(frame, p) end
    return
  end

  local class
  if p.render ~= "CLASS" and PORTRAIT_MODEL_REFRESH_EVENTS[event] then
    frame._msufPortraitQueuedRevision = frame._msufPortraitModelRevision
    RunNextFrame(frame._msufPortraitRefresh)
  elseif p.render == "CLASS" then
    local force = forceRefresh == true or frame._msufPortraitForceRefresh == true
    frame._msufPortraitNeedsVisibleRefresh = nil
    frame._msufPortraitForceRefresh = nil
    class = UnitClassToken(unit)
    ApplyClassPortrait(texture, unit, p, class, frame, force, true)
  else
    if ShouldRefresh2DPortraitForEvent(event, identityVisual) then
      local changed, keyPrepared, preparedKey, preparedGuid, preparedExists
      if forceRefresh == true or frame._msufPortraitForceRefresh == true then
        changed = true
      elseif PORTRAIT_DIRECT_IDENTITY_EVENTS[event] == true then
        -- These events guarantee that the bound identity changed. Resolve the
        -- native portrait directly; building a GUID/availability/render key
        -- first can only confirm what the event already told us. A nil prepared
        -- key intentionally leaves the next soft identity event free to seed a
        -- normal stable key without repeating work in this swap.
        changed, keyPrepared = true, true
      else
        changed, keyPrepared, preparedKey, preparedGuid, preparedExists =
          UnitPortraitKeyChanged(texture, unit, frame, p)
      end
      if changed then
        -- The identity predicate already paid for the complete 2D key. Reuse
        -- that exact snapshot in ApplyUnitPortrait instead of repeating GUID,
        -- availability and sixteen key-part conversions in the same event.
        local force = frame._msufPortraitForceRefresh == true
        frame._msufPortraitNeedsVisibleRefresh = nil
        frame._msufPortraitForceRefresh = nil
        -- Portrait.Update already resolved config, texture, visibility and the
        -- optional cast overlay. Stay in this stack frame instead of entering
        -- ApplyPortraitUpdate, which would repeat those guards and visibility.
        ApplyUnitPortrait(texture, unit, frame, p, force,
          keyPrepared, preparedKey, preparedGuid, preparedExists)
      else
        frame._msufPortraitNeedsVisibleRefresh = nil
        frame._msufPortraitForceRefresh = nil
      end
    else
      local force = frame._msufPortraitForceRefresh == true
      frame._msufPortraitNeedsVisibleRefresh = nil
      frame._msufPortraitForceRefresh = nil
      ApplyUnitPortrait(texture, unit, frame, p, force)
    end
  end
  if PortraitBorderNeedsUpdate(event, p) then
    LayoutPortraitBorder(frame.MSUFPortraitHolder, p, ResolvePortraitBorderColor(frame, p, class))
  end
  if dynamicBg then ApplyPortraitBackground(frame, p) end
end

--- Exposed because it is a load-bearing performance contract, not an internal
--- detail: a portrait whose border colour is static must answer false here for
--- every gameplay event, which is what keeps an art border free in combat.
Portrait.BorderNeedsUpdate = function(event, p) return PortraitBorderNeedsUpdate(event, p) end

--- The 3D model's instanced-combat rule asks for a re-decision here: no forced
--- SetUnit, the same GUID simply shows its kept model again.
if Model then
  Model.SetRefreshHandler(function(frame)
    local p = frame._msufPortraitRuntimeCfg
    if not (p and p.enabled == true and p.render == "3D" and frame.portrait and frame.MSUFPortraitHolder) then
      return
    end
    if PortraitFrameVisible(frame) then
      ApplyPortraitUpdate(frame)
    else
      frame._msufPortraitNeedsVisibleRefresh = true
    end
  end)
end

-- Target of target, focus target and pet target never receive unit events of
-- their own, so the core registers their two model events for every unit and
-- hands the frame's own token to the update. Without a filter each model or
-- portrait change of any unit (party, raid, nameplates) re-resolved all three
-- portraits; a 3D one reloaded its model. This route drops a payload that is
-- plainly another unit. A secret or unreadable answer still refreshes.
(function()
  if not (UF.RegisterRoute and UF.RouteCompiler and UF.dependentUnitParents) then return end
  local Compiler = UF.RouteCompiler
  local BeginFrameEvent, EndFrameEvent = Compiler.BeginFrameEvent, Compiler.EndFrameEvent
  local UnitIsUnit = UnitIsUnit
  local function CompileDependentModelRoute(_, _, list, target)
    if not (target and UF.dependentUnitParents[target] and UnitIsUnit and BeginFrameEvent and EndFrameEvent) then
      return nil
    end
    local count = #list
    return function(self, ev, payload, ...)
      if type(payload) == "string" and issecretvalue(payload) ~= true then
        local same = UnitIsUnit(payload, target)
        if issecretvalue(same) ~= true and same == false then return end
      end
      BeginFrameEvent(self, ev)
      for i = 1, count, 2 do
        list[i](self, ev, list[i + 1] == true and self.MSUFUnitKey or target, ...)
      end
      EndFrameEvent(self)
    end
  end
  UF.RegisterRoute("portrait-dependent-model", CompileDependentModelRoute, 15,
    { UNIT_PORTRAIT_UPDATE = true, UNIT_MODEL_CHANGED = true })
end)()

Portrait.Routes = { events = true, identity = true }
UF.RegisterElement("Portrait", Portrait)
