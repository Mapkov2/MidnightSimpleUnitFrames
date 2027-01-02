--- UnitFrames/Engine/Group/MSUF_UF_Group_EM2.lua
--- EditMode v2 integration for group frames.
---
--- This file owns mover containers, edit-mode preview visibility, drag-to-save
--- position updates, quick popup controls, and hooks that keep EM2 in sync after
--- runtime header changes. It should not implement live group-frame rendering.

local addonName, MSUF = ...
local EM2_FILE = "UnitFrames/Engine/Group/MSUF_UF_Group_EM2.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "GroupFrames")

local ExportPublic = MSUF.ExportPublic

-- Shell/EditMode/MSUF_EditMode.xml loads before the group files.
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 or not EM2.Registry then return end

local Reg = EM2.Registry
local C_Timer = C_Timer
local CreateFrame = CreateFrame
local GetTime = GetTime
local UIParent = UIParent
local floor, max, min = math.floor, math.max, math.min
local type, tonumber, tostring = type, tonumber, tostring

local SharedUI = MSUF.UI or MSUF.Require("MSUF_UI", EM2_FILE)
local function FontSize(role)
  return SharedUI.FontSize and SharedUI.FontSize(role) or (role == "caption" and 11 or 13)
end

local KIND_TO_KEY = {
  party = "gf_party",
  raid = "gf_raid",
  mythicraid = "gf_mythicraid",
  priority = "gf_priority",
}

local KEY_TO_KIND = {
  gf_party = "party",
  gf_raid = "raid",
  gf_mythicraid = "mythicraid",
  gf_priority = "priority",
}

--- English keys: the Edit Mode HUD translates registry labels when it paints
--- them; text this file paints itself goes through Translate at paint time.
local LABELS = {
  party = "Group: Party",
  raid = "Group: Raid",
  mythicraid = "Group: Mythic Raid",
  priority = "Priority Frames",
}

local function Translate(text)
  local translate = MSUF.Translate
  return translate and translate(text) or text
end

local GROUP_KINDS = { "party", "raid", "mythicraid" }
local MOVER_KINDS = { "party", "raid", "mythicraid", "priority" }
local function SupportedGroupKind(kind)
  return not MSUF.Client.SupportsGroupKind or MSUF.Client.SupportsGroupKind(kind)
end
for _, kinds in ipairs({ GROUP_KINDS, MOVER_KINDS }) do
  for i = #kinds, 1, -1 do
    if not SupportedGroupKind(kinds[i]) then table.remove(kinds, i) end
  end
end
local _containers = {}
local _previewAnchors = {}
local _popups = {}
local _em2Active = false
local SyncCombatHooks
local _previewShownByEM2 = true
local _activePreviewKind
local _gfButton
local DRAG_WIRE_VERSION = 3
local _childScratch = {}
local _childScratchCount = 0
local _syncMoversSoonPending = {}

-- The group DB (first group file in every load graph) owns the saved modes.
local STABLE_GRID_POSITION_MODE = MSUF.GF.GRID_POSITION_MODES.STABLE
local PRIORITY_ANCHOR = MSUF.GF.PRIORITY_ANCHOR_MODES

local function GF()
  return MSUF and MSUF.GF
end

local function NormalizeKind(kind)
  if not SupportedGroupKind(KEY_TO_KIND[kind] or kind) then return "raid" end
  if kind == "party" or kind == "raid" or kind == "mythicraid" or kind == "priority" then return kind end
  return KEY_TO_KIND[kind]
end

local function GetConf(kind)
  local gf = GF()
  if kind == "priority" then return gf.GetPriorityConf() end
  return gf.GetConf(kind)
end

--- Group Frames off this session: no group block exists that Edit Mode could place.
local function KindEnabled(kind)
  local conf = GetConf(kind)
  return conf and conf.enabled == true and not MSUF.Lifecycle.SystemOff("groupframes")
end

--- Hard dependencies on exports of files that load before this one (Kernel Util,
--- the UF factory, the Edit Mode core, layout and HUD). Resolved per call: Edit
--- Mode is a cold path, and a fixture that never reaches one need not stub it.
local function Dep(name)
  return MSUF.Require(name, "UnitFrames/Engine/Group/MSUF_UF_Group_EM2.lua")
end

local function ConfigLocked()
  return Dep("MSUF_IsConfigCombatLocked")() and true or false
end

local function RefreshGroupGeometry(gf, kind)
  if not gf or ConfigLocked() then return false end
  gf.InvalidateCompiledSpecs(kind)
  return gf.RefreshGeometry(kind)
end

local RefreshGroupBounds = RefreshGroupGeometry

local function BlockConfigLocked()
  return Dep("MSUF_BlockConfigCombatLocked")() and true or false
end

local function GetDefaultCenter(kind)
  if kind == "priority" then return -120, 0 end
  if kind == "raid" or kind == "mythicraid" then return -500, 0 end
  return -400, 0
end

local function GetLiveGroupKind()
  return NormalizeKind(GF().GetLiveGroupKind())
end

local function RuntimeHeaderKey(kind)
  if kind == "party" then return "party" end
  if kind == "raid" or kind == "mythicraid" then return "raid" end
  if kind == "priority" then return "priority" end
  return nil
end

local function MatchesLiveGroup(kind)
  kind = NormalizeKind(kind)
  local gf = GF()
  if kind == "priority" then
    local anchor = gf and gf.anchors and gf.anchors.priority
    return anchor and anchor.IsShown and anchor:IsShown() and anchor.GetLeft and anchor:GetLeft() ~= nil or false
  end
  -- Not only the kind of the group: Show while solo and Show Party Frames in Raid keep a block live as well.
  return kind ~= nil and gf.WantsLiveGroupKind(kind)
end

local function HeaderShown(header)
  return header:IsShown()
end

local function RuntimeAnchor(kind)
  kind = NormalizeKind(kind)
  if not (kind and MatchesLiveGroup(kind)) then return nil end
  local gf = GF()
  local headerKey = RuntimeHeaderKey(kind)
  local anchor = gf and gf.anchors and headerKey and gf.anchors[headerKey]
  -- Party/Raid anchors deliberately survive secure-header retirement so saved
  -- geometry remains stable.  The retained anchor alone therefore cannot prove
  -- that live frames currently own the Edit Mode visual; require the matching
  -- shown header before suppressing the logical preview.
  local headerShown = gf and gf.ForEachHeader and gf.ForEachHeader(headerKey, HeaderShown)
  if headerShown
    and anchor and anchor.IsShown and anchor:IsShown()
    and anchor.GetLeft and anchor:GetLeft() then
    return anchor
  end
  return nil
end

--- When the active group kind is live, prefer the runtime secure header anchor
--- instead of a fake preview anchor so dragging edits the actual saved position.
local function EnsureRuntimeAnchor(kind)
  kind = NormalizeKind(kind)
  if not (kind and MatchesLiveGroup(kind)) then return nil end
  local anchor = RuntimeAnchor(kind)
  if anchor then return anchor end

  -- Priority's secure header is selection-driven. Edit Mode must not create a
  -- protected header merely to obtain a drag target; its logical placeholder
  -- handles the empty/no-raid case instead.
  if kind == "priority" then return nil end

  local gf = GF()
  -- A subgroup filter can leave every physical header hidden. The
  -- runtime owns that layout. Rebuilding it here cannot make it visible.
  local header = gf and gf.headers and gf.headers[RuntimeHeaderKey(kind)]
  if header and header._msufRaidGroupIndex then return nil end
  if gf and not ConfigLocked() then
    -- A menu preview may have retired the header. The runtime pass also shows it; its setup alone leaves it hidden.
    gf.RefreshHeaderLayout(kind)
    return RuntimeAnchor(kind)
  end
  return nil
end

local function EnsurePreviewAnchor(kind)
  kind = NormalizeKind(kind)
  if not kind then return nil end
  local anchor = _previewAnchors[kind]
  if not anchor then
    anchor = ExportPublic("MSUF_GF_EM2PreviewAnchor_" .. kind, PixelLayoutRegion(CreateFrame("Frame", nil, UIParent)))
    anchor:EnableMouse(false)
    anchor._msufIsGroupFrame = true
    anchor._msufGFKind = kind
    anchor._msufGFLogicalPreviewAnchor = true
    _previewAnchors[kind] = anchor
  end
  return anchor
end

local function GetRuntimePreviewCount(kind, hasLiveAnchor)
  kind = NormalizeKind(kind)
  if kind == "priority" then
    -- Runtime bounds come from the live header children below. Avoid rescanning
    -- the raid roster merely to size an EditMode proxy.
    return nil
  end
  if kind == "party" then
    if not MatchesLiveGroup(kind) then return nil end
  elseif hasLiveAnchor == false or (hasLiveAnchor == nil and not RuntimeAnchor(kind)) then
    return nil
  end
  local gf = GF()
  local n = gf and gf.GetLiveLayoutCount and gf.GetLiveLayoutCount(kind) or 0
  return n > 0 and n or nil
end

local raidPreviewCount = 40
local GroupView = {
  labels = { party = "Party", raid = "Raid", mythicraid = "Mythic" },
  sizes = { 10, 20, 25, 40 },
}
EM2.GroupPreview = GroupView

local function GetRequestedPreviewCount(kind, hasLiveAnchor)
  local liveCount = GetRuntimePreviewCount(kind, hasLiveAnchor)
  if liveCount then return liveCount end
  if kind == "priority" then
    local conf = GetConf(kind)
    return min(5, max(1, floor((tonumber(conf and conf.maxFrames) or 5) + 0.5)))
  end
  if kind == "mythicraid" then return 20 end
  if kind == "raid" then return raidPreviewCount end
  if kind == "party" and GetConf(kind).showPlayer == false then return 4 end
  return 5
end

local function PriorityMetrics(conf, count)
  local gf = GF()
  local baseKind = GetLiveGroupKind() or "party"
  local w, h = gf.GetPriorityFrameMetrics(baseKind)
  w, h = max(tonumber(w) or 80, 1), max(tonumber(h) or 32, 1)
  count = min(5, max(1, floor((tonumber(count) or 5) + 0.5)))
  local spacing = min(40, max(0, floor((tonumber(conf and conf.spacing) or 2) + 0.5)))
  local horizontal = conf and (conf.growth == "LEFT" or conf.growth == "RIGHT")
  local primary = min(count, min(5, max(1, floor((tonumber(conf and conf.unitsPerColumn) or 5) + .5))))
  local secondary = math.ceil(count / primary)
  local columns, rows = horizontal and primary or secondary, horizontal and secondary or primary
  local totalW = w * columns + spacing * (columns - 1)
  local totalH = h * rows + spacing * (rows - 1)
  return totalW, totalH
end

local function GetSelectedPreviewKind()
  local gf = GF()
  local optionsKind = gf and NormalizeKind(gf._optionsActiveKind)
  if optionsKind then return optionsKind end
  local explicitKind = NormalizeKind(_activePreviewKind)
  if explicitKind then return explicitKind end
  local stateKey = EM2.State and EM2.State.GetUnitKey and EM2.State.GetUnitKey()
  local stateKind = NormalizeKind(stateKey)
  if stateKind then return stateKind end
  return nil
end

local function NativeGroupView()
  local state = EM2.State
  return not (state and state.GetProvider and state.GetProvider() == "ellesmere")
end

local function ShouldShowPreviewKind(kind)
  -- Menu2 and the quick popup use _activePreviewKind as transient navigation
  -- focus.  Native Edit Mode owns the complete in-world Group preview set, so a
  -- delayed/cancelled menu settle must never let that focus hide Party, Raid,
  -- Mythic Raid or Priority.  External providers retain their explicit single-scope focus.
  if _em2Active and NativeGroupView() then return true end
  local selected = GetSelectedPreviewKind()
  return selected == nil or selected == kind
end

local function ResolveAnchorFrame(conf, owner)
  local frame, missing = GF().ResolveAnchorFrame(conf, owner)
  if missing then Dep("MSUF_ScheduleLateAnchorReanchor")() end
  return frame
end

--- Both sides of a group anchor come from the single visible Anchor Point; see
--- GF.ResolveAnchorPoint (MSUF_GroupFrames_DB.lua) for the legacy pair it retires.
local function ResolveAnchorPoint(kind, conf, parent)
  return GF().ResolveAnchorPoint(kind, conf, parent)
end


local function IsPreviewActive(kind)
  if not (_em2Active and _previewShownByEM2 and ShouldShowPreviewKind(kind)) or MSUF.Lifecycle.SystemOff("groupframes") then
    return false
  end
  if kind == "priority" then
    -- An explicit Menu2/EditMode focus may position the inert placeholder
    -- before enabling the feature. Never create the secure runtime header here.
    return KindEnabled(kind) or GetSelectedPreviewKind() == "priority"
  end
  if not KindEnabled(kind) then return false end
  if MatchesLiveGroup(kind) then
    return true
  end
  local gf = GF()
  if gf and not ConfigLocked() then
    return gf._previewActive and gf._previewActive[kind] == true
  end
  return true
end

local function EditDragActive()
  return EM2.Ticker and EM2.Ticker.IsDragging and EM2.Ticker.IsDragging()
end

local function EnsureContainer(kind)
  if _containers[kind] then return _containers[kind] end
  local f = PixelLayoutRegion(CreateFrame("Frame", "MSUF_GF_Container_" .. kind, UIParent, "BackdropTemplate"))
  f:SetSize(120, 40)
  f:SetPoint("CENTER", UIParent, "CENTER", GetDefaultCenter(kind))
  f:SetFrameStrata("FULLSCREEN")
  f:SetFrameLevel(320)
  if kind == "priority" then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  f:Hide()
  f.msufConfigKey = KIND_TO_KEY[kind]
  f._msufIsGroupFrame = true
  f._msufGFKind = kind

  local bg = PixelLayoutRegion(f:CreateTexture(nil, "BACKGROUND"))
  bg:SetAllPoints()
  bg:SetColorTexture(0.03, 0.06, 0.12, 0.28)
  f._msufGFEditBg = bg

  local edge = PixelLayoutRegion(CreateFrame("Frame", nil, f, "BackdropTemplate"))
  edge:SetAllPoints()
  PixelLayoutRegion(edge, "SetBackdrop", { edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
  edge:SetBackdropBorderColor(0.20, 0.65, 1.00, 0.45)
  edge:SetFrameLevel((f:GetFrameLevel() or 0) + 1)
  f._msufGFEditEdge = edge

  local fs = PixelLayoutRegion(f:CreateFontString(nil, "OVERLAY"))
  fs:SetFont(STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF", FontSize("caption"), "")
  fs:SetShadowOffset(1, -1)
  fs:SetTextColor(0.68, 0.83, 1.00, 0.88)
  fs:SetPoint("CENTER")
  fs:SetText(Translate(LABELS[kind] or "Group frame"))
  f._msufGFEditLabel = fs

  _containers[kind] = f
  return f
end

local GetPositionCount = GetRequestedPreviewCount

local FrameRectToUI = MSUF.Require("MSUF_UF_FrameRectToUI", EM2_FILE)
local PointFraction = MSUF.Require("MSUF_UF_PointFraction", EM2_FILE)

local function ExpandBounds(bounds, frame)
  local l, r, t, b = FrameRectToUI(frame)
  if not l then return bounds end
  if not bounds then
    return { l = l, r = r, t = t, b = b }
  end
  if l < bounds.l then bounds.l = l end
  if r > bounds.r then bounds.r = r end
  if t > bounds.t then bounds.t = t end
  if b < bounds.b then bounds.b = b end
  return bounds
end

local function FrameCenterToUI(frame)
  local l, r, t, b = FrameRectToUI(frame)
  if not l then return nil, nil end
  return (l + r) * 0.5, (b + t) * 0.5
end

-- A drag ending where it began has no history entry in the external shell.
-- Restore the attachment as well as the position when it crosses that point.
local function RestorePriorityAttachment(drag)
  local conf = drag.conf
  conf.anchorMode, conf.point, conf.relativePoint = drag.attachedMode, drag.attachedPoint, drag.attachedRelative
  conf.offsetX, conf.offsetY, conf.positionMode = drag.attachedX, drag.attachedY, drag.attachedPositionMode
  drag.restoreAttachment = nil
end

local function DetachPriorityForFreeMove(conf, sourceFrame, drag)
  if not conf or conf.anchorMode == PRIORITY_ANCHOR.FREE then return false end
  -- The new offsets count in the present screen height; the attached strip may still carry another one.
  MSUF.UF.Config.AdaptScreenPosition(conf)
  if drag then
    drag.attachedMode, drag.attachedPoint, drag.attachedRelative = conf.anchorMode, conf.point, conf.relativePoint
    drag.attachedX, drag.attachedY, drag.attachedPositionMode = conf.offsetX, conf.offsetY, conf.positionMode
    drag.restoreAttachment = RestorePriorityAttachment
  end
  local anchor = RuntimeAnchor("priority") or sourceFrame or _previewAnchors.priority or _containers.priority
  local cx, cy = FrameCenterToUI(anchor)
  local uiCX, uiCY = FrameCenterToUI(UIParent)
  if not uiCX then
    uiCX = ((UIParent and UIParent.GetWidth and UIParent:GetWidth()) or 0) * 0.5
    uiCY = ((UIParent and UIParent.GetHeight and UIParent:GetHeight()) or 0) * 0.5
  end
  if not cx then
    cx = uiCX + (tonumber(conf.offsetX) or -120)
    cy = uiCY + (tonumber(conf.offsetY) or 0)
  end
  conf.anchorMode = PRIORITY_ANCHOR.FREE
  conf.point = "CENTER"
  conf.relativePoint = "CENTER"
  conf.offsetX = floor((cx - uiCX) + 0.5)
  conf.offsetY = floor((cy - uiCY) + 0.5)
  conf.positionMode = STABLE_GRID_POSITION_MODE
  return true
end

local function RequestPriorityApply(gf, reason)
  if not gf then return false end
  return gf:RequestPriorityApply(reason or "edit-mode")
end

local function PreviewBounds(kind)
  local gf = GF()
  -- The grid already has its final size while member painting is still queued.
  if gf and (kind == "raid" or kind == "mythicraid") and NativeGroupView() and gf._previewActive and gf._previewActive[kind] then
    return ExpandBounds(nil, gf._previewLayoutFrame[kind])
  end
  local frames = gf and gf._previewFrames and gf._previewFrames[kind]
  local bounds
  if frames then
    for i = 1, #frames do
      bounds = ExpandBounds(bounds, frames[i])
    end
  end
  if bounds then return bounds end
  return ExpandBounds(nil, gf and gf._previewLayoutFrame and gf._previewLayoutFrame[kind])
end

local function CaptureChildren(...)
  local count = select("#", ...)
  for i = 1, count do
    _childScratch[i] = select(i, ...)
  end
  for i = count + 1, _childScratchCount do
    _childScratch[i] = nil
  end
  _childScratchCount = count
  return count
end

local function RuntimeBounds(kind, runtime)
  local gf = GF()
  local headerKey = RuntimeHeaderKey(kind)
  local bounds
  local function AddHeaderBounds(physicalHeader)
    if not (physicalHeader and physicalHeader.GetChildren) then return end
    local count = CaptureChildren(physicalHeader:GetChildren())
    for i = 1, count do
      bounds = ExpandBounds(bounds, _childScratch[i])
    end
  end
  if gf and gf.ForEachHeader then gf.ForEachHeader(headerKey, AddHeaderBounds) end
  if bounds then return bounds end
  return ExpandBounds(nil, runtime)
end

local function InspectGroupAt(kind, x, y)
  local gf = GF()
  local inspect = EM2.Movers.GroupElementAt
  if RuntimeAnchor(kind) then
    local part, slot
    gf.ForEachHeader(RuntimeHeaderKey(kind), function(header)
      if part or not header:IsShown() then return end
      for index = 1, CaptureChildren(header:GetChildren()) do
        part, slot = inspect(_childScratch[index], x, y)
        if part then return true end
      end
    end)
    return part, slot
  end
  local frames = gf._previewFrames and gf._previewFrames[kind]
  for _, frame in ipairs(frames or {}) do
    local part, slot = inspect(frame, x, y)
    if part then return part, slot end
  end
end

local function SetFrameToBounds(frame, bounds)
  if not (frame and bounds) then return false end
  local w = max((bounds.r or 0) - (bounds.l or 0), 1)
  local h = max((bounds.t or 0) - (bounds.b or 0), 1)
  frame:SetSize(w, h)
  frame:ClearAllPoints()
  -- Not rounded: a drag saves the way from this frame to the group's anchor, and every arrow key press starts a new one.
  frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", bounds.l or 0, (bounds.t or 0) - UIParent:GetHeight())
  return true
end

local function HidePreviewVisualsForCombat()
  GroupView.HideBar()
  local gf = GF()
  for _, kind in ipairs(GROUP_KINDS) do
    if gf then
      gf.HidePreview(kind)
    end
    if _containers[kind] then _containers[kind]:Hide() end
    if _previewAnchors[kind] then _previewAnchors[kind]:Hide() end
  end
  if _containers.priority then _containers.priority:Hide() end
  if _previewAnchors.priority then _previewAnchors.priority:Hide() end
end

--- The conf keys of the layout Edit Mode shows: a size tier's own position or
--- size when it sets one, else the base offsets and size (the live anchor uses
--- the same resolver, GF.ResolveGroupPositionKeys).
local function PositionKeys(kind, conf, count)
  local gf = GF()
  if kind ~= "priority" and gf then
    local xKey, yKey = gf.ResolveGroupPositionKeys(kind, conf, count or GetPositionCount(kind))
    if xKey then return xKey, yKey end
  end
  return "offsetX", "offsetY"
end

local function SizeKeys(kind, conf, count)
  local gf = GF()
  if kind ~= "priority" and gf then
    return gf.ResolveGroupSizeKeys(kind, conf, count or GetPositionCount(kind))
  end
  return "width", "height"
end

local function PositionLogicalPreviewAnchor(kind, conf, totalW, totalH, count)
  local anchor = EnsurePreviewAnchor(kind)
  if not anchor then return nil end
  anchor:SetSize(max(totalW or 1, 1), max(totalH or 1, 1))
  anchor:ClearAllPoints()
  if kind == "priority" and conf and conf.anchorMode ~= PRIORITY_ANCHOR.FREE then
    local gf = GF()
    local baseKind = GetLiveGroupKind() or "party"
    local mover = _containers[baseKind]
    local baseAnchor = mover and mover:IsShown() and mover._msufGFLogicalAnchor
      or gf and gf.anchors and gf.anchors[RuntimeHeaderKey(baseKind)]
    if baseAnchor and baseAnchor.GetLeft and baseAnchor:GetLeft() ~= nil then
      local gap = min(100, max(0, floor((tonumber(conf.attachGap) or 8) + 0.5)))
      local cross = floor((tonumber(conf.attachOffset) or 0) + 0.5)
      if conf.anchorMode == PRIORITY_ANCHOR.LEFT then
        anchor:SetPoint("TOPRIGHT", baseAnchor, "TOPLEFT", -gap, cross)
      elseif conf.anchorMode == PRIORITY_ANCHOR.TOP then
        anchor:SetPoint("BOTTOMLEFT", baseAnchor, "TOPLEFT", cross, gap)
      elseif conf.anchorMode == PRIORITY_ANCHOR.BOTTOM then
        anchor:SetPoint("TOPLEFT", baseAnchor, "BOTTOMLEFT", cross, -gap)
      else
        anchor:SetPoint("TOPLEFT", baseAnchor, "TOPRIGHT", gap, cross)
      end
      anchor:Show()
      return anchor
    end
  end
  local parent = ResolveAnchorFrame(conf, anchor)
  -- Resolving can retire a legacy relativePoint into the offsets, so read those
  -- afterwards.
  local point, relativePoint = ResolveAnchorPoint(kind, conf, parent)
  local xKey, yKey = PositionKeys(kind, conf, count)
  local gf = GF()
  if parent == UIParent and EM2.State.IsActive() then
    -- Without a screen reference of its own the strip follows the screen the way its group does.
    if kind == "priority" and conf.screenPositionMode == nil then
      conf.screenPositionMode = GetConf(GetLiveGroupKind() or "party").screenPositionMode
    end
    -- Use the same current-height reference for placement and subsequent Edit Mode writes.
    MSUF.UF.Config.AdaptScreenPosition(conf)
  end
  local cx, cy
  if kind == "priority" then
    local defX, defY = GetDefaultCenter(kind)
    cx, cy = floor((tonumber(conf[xKey]) or defX) + 0.5), floor((tonumber(conf[yKey]) or defY) + 0.5)
  else
    cx, cy = gf.ResolvePreviewPositionOffsets(kind, conf, xKey, yKey, anchor, parent)
  end
  gf.ConfigureAnchorPointScreenClamp(anchor, point, totalW, totalH)
  anchor:SetPoint(point, parent, relativePoint, cx, cy)
  anchor:SetShown(not anchor._msufGroupIsolatedOut)
  return anchor
end

--- Synchronize one EM2 mover to either live runtime bounds or preview bounds.
--- This keeps edit handles stable while the underlying group frame changes size.
local function SyncContainer(kind)
  kind = NormalizeKind(kind)
  if not kind then return nil end
  if ConfigLocked() then
    if _containers[kind] then _containers[kind]:Hide() end
    if _previewAnchors[kind] then _previewAnchors[kind]:Hide() end
    return nil
  end
  local conf = GetConf(kind)
  if not conf then return nil end
  local container = EnsureContainer(kind)
  local gf = GF()

  if not IsPreviewActive(kind) then
    container:Hide()
    return nil
  end

  local totalW, totalH = tonumber(conf.width) or 80, tonumber(conf.height) or 32
  local gridDX, gridDY = 0, 0
  local runtime = EnsureRuntimeAnchor(kind)
  local positionCount = GetPositionCount(kind, runtime ~= nil)
  if kind == "priority" then
    totalW, totalH = PriorityMetrics(conf, positionCount)
  else
    if gf then
      gf.EnsureStableGridPosition(kind, positionCount, conf)
      local layout = not runtime and gf._previewLayoutFrame[kind]
      if layout then
        totalW, totalH = layout:GetWidth(), layout:GetHeight()
      else
        local _, _, w, h = gf.GetGridMetrics(kind, positionCount)
        totalW = tonumber(w) or totalW
        totalH = tonumber(h) or totalH
      end
    end
  end

  if runtime then
    runtime.msufConfigKey = KIND_TO_KEY[kind]
    runtime._msufIsGroupFrame = true
    runtime._msufGFKind = kind
    runtime._msufGFDragCenterToGridX = gridDX
    runtime._msufGFDragCenterToGridY = gridDY
    totalW = max((runtime.GetWidth and runtime:GetWidth()) or totalW, totalW, 1)
    totalH = max((runtime.GetHeight and runtime:GetHeight()) or totalH, totalH, 1)
  end

  container._msufGFOffsetKeyX, container._msufGFOffsetKeyY = PositionKeys(kind, conf, positionCount)
  container:SetSize(max(totalW, 1), max(totalH, 1))
  container._msufGFGridWidth = max(totalW, 1)
  container._msufGFGridHeight = max(totalH, 1)
  if kind ~= "priority" and gf then
    gf.ConfigureAnchorPointScreenClamp(container, "CENTER", totalW, totalH)
  end
  container:ClearAllPoints()
  if runtime then
    container:SetPoint("CENTER", runtime, "CENTER", 0, 0)
    container._msufGFLiveAnchor = runtime
    container._msufGFLogicalAnchor = nil
  else
    container._msufGFLiveAnchor = nil
    container._msufGFLogicalAnchor = PositionLogicalPreviewAnchor(kind, conf, totalW, totalH, positionCount)
    if container._msufGFLogicalAnchor then
      container:SetPoint("CENTER", container._msufGFLogicalAnchor, "CENTER", 0, 0)
    else
      local parent = ResolveAnchorFrame(conf, container)
      local point, relativePoint = ResolveAnchorPoint(kind, conf, parent)
      local defX, defY = GetDefaultCenter(kind)
      local xKey, yKey = container._msufGFOffsetKeyX, container._msufGFOffsetKeyY
      local cx = tonumber(conf[xKey])
      local cy = tonumber(conf[yKey])
      if cx == nil then cx = defX end
      if cy == nil then cy = defY end
      container:SetPoint(point, parent, relativePoint, floor(cx + 0.5), floor(cy + 0.5))
    end
  end
  local nativeActive = kind ~= "priority" and gf
    and not ConfigLocked()
    and gf._previewActive
    and gf._previewActive[kind] == true
  local fallbackVisuals = not (nativeActive or runtime)
  if container._msufGFEditBg then container._msufGFEditBg:SetShown(fallbackVisuals) end
  if container._msufGFEditEdge then container._msufGFEditEdge:SetShown(fallbackVisuals) end
  if container._msufGFEditLabel then container._msufGFEditLabel:SetShown(fallbackVisuals) end
  local bounds = runtime and RuntimeBounds(kind, runtime) or PreviewBounds(kind)
  local centerToGridX, centerToGridY = gridDX, gridDY
  if bounds then
    local anchor = runtime or container._msufGFLogicalAnchor
    local anchorCX, anchorCY = FrameCenterToUI(anchor)
    if anchorCX and anchorCY then
      local mx = anchorCX - ((bounds.l + bounds.r) * 0.5)
      local my = anchorCY - ((bounds.b + bounds.t) * 0.5)
      local limX = max(totalW, 1)
      local limY = max(totalH, 1)
      if (mx - gridDX) <= limX and (gridDX - mx) <= limX
        and (my - gridDY) <= limY and (gridDY - my) <= limY then
        centerToGridX = mx
        centerToGridY = my
      end
    end
    if SetFrameToBounds(container, bounds) then
      container._msufGFGridWidth = max((bounds.r or 0) - (bounds.l or 0), 1)
      container._msufGFGridHeight = max((bounds.t or 0) - (bounds.b or 0), 1)
    end
  end
  container._msufGFDragCenterToGridX = centerToGridX
  container._msufGFDragCenterToGridY = centerToGridY
  if runtime then
    runtime._msufGFDragCenterToGridX = centerToGridX
    runtime._msufGFDragCenterToGridY = centerToGridY
  end
  container:Show()
  if not fallbackVisuals then
    local layout = gf and gf._previewLayoutFrame and gf._previewLayoutFrame[kind]
    if layout and layout.IsShown and layout:IsShown() then
      layout.msufConfigKey = KIND_TO_KEY[kind]
      layout._msufIsGroupFrame = true
      layout._msufGFKind = kind
    end
  end
  return container, runtime, positionCount
end

local function SyncAllContainers()
  for _, kind in ipairs(MOVER_KINDS) do
    SyncContainer(kind)
  end
end

local function SyncMoversSoon(delay)
  if not C_Timer then return end
  delay = tonumber(delay) or 0
  local bucket = delay <= 0 and "now" or (delay <= 0.06 and "settle" or "late")
  if _syncMoversSoonPending[bucket] then return end
  _syncMoversSoonPending[bucket] = true
  C_Timer.After(delay, function()
    _syncMoversSoonPending[bucket] = nil
    if not _em2Active then return end
    if ConfigLocked() then return end
    SyncAllContainers()
    if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
  end)
end

local SyncGFPopups -- defined below, beside its public export

local function RefreshGFPositionUI(kind)
  local gf = GF()
  if gf and gf._RequestOptionsResync then gf._RequestOptionsResync() end
  SyncGFPopups()
  if EM2.HUD and EM2.HUD.RefreshUnitSelector then EM2.HUD.RefreshUnitSelector() end
end

-- Dragging writes bounds-relative offsets, so a still-legacy conf must be
-- converted before the first drag tick stamps GRID_BOUNDS_V2 onto legacy
-- numbers and locks EnsureStableGridPosition out for good. Ahead of the undo
-- snapshot on purpose: the conversion is a lossless representation change,
-- not a user edit, and undo must restore a self-consistent conf. A Shift-click
-- group's ticker runs it for the members it drags along (prepareDrag).
local function PrepareGroupDrag(kind)
  local dragConf = GetConf(kind)
  local dragGF = GF()
  if dragConf and dragGF and type(dragGF.EnsureStableGridPosition) == "function" then
    dragGF.EnsureStableGridPosition(kind, GetPositionCount(kind), dragConf)
  end
end

--- Drag writes are blocked by combat lock rules and saved at drag end so mouse
--- movement does not spam profile writes.
local function BeginGroupDrag(frame, kind, source)
  kind = NormalizeKind(kind)
  local key = kind and KIND_TO_KEY[kind]
  local cfg = key and Reg.Get and Reg.Get(key)
  local mover = key and EM2.Movers and EM2.Movers.Get and EM2.Movers.Get(key)
  if not (key and cfg and mover and EM2.Ticker) then return end
  if frame._msufGFEM2Dragging then return true end
  if BlockConfigLocked() then return end
  EM2.QuickPopup.CommitFocusedEdits()
  if source == "group-grip" and EM2.Popups.IsAnyOpen() and EM2.Focus.GetPopupKey() ~= key then
    EM2.Popups.CloseAll()
  end
  if kind ~= "priority" then PrepareGroupDrag(kind) end
  EM2.Movers.GroupPress(key)
  EM2.Movers.SelectDragged(key, cfg)
  if EM2.Focus and EM2.Focus.SetSelection then
    EM2.Focus.SetSelection(key, kind == "priority" and "placement" or nil, nil, { source = source or "group-drag" })
  end
  if not EM2.Ticker.BeginDrag(mover, key, cfg) then return false end
  frame._msufGFEM2Dragging = true
  mover._msufGFEM2DragSourceFrame = frame
  return true
end

local function EndGroupDrag(frame, button, sampleCursor)
  if button and button ~= "LeftButton" then return end
  if not (frame and frame._msufGFEM2Dragging) then return end
  frame._msufGFEM2Dragging = nil
  local moved = false
  if EM2.Ticker then moved = EM2.Ticker.EndDrag(sampleCursor) == true end
  if moved then frame._msufGFEM2LastDragEnd = GetTime and GetTime() or 0 end
  if EM2.Snap and EM2.Snap.HideGuides then EM2.Snap.HideGuides() end
  return moved
end

local function HideGroupDrag(frame)
  EndGroupDrag(frame, nil, false)
end

local function OpenGroupFramePopup(frame, kind, key, source)
  if EM2.State then EM2.State.SetUnitKey(key) end
  if EM2.Focus and EM2.Focus.SetSelection then
    EM2.Focus.SetSelection(key, kind == "priority" and "placement" or nil, nil, { source = source or "group-preview" })
  end
  if EM2.Popups and EM2.Popups.Open then
    EM2.Popups.Open(key, frame)
  end
end

local function ClickGroupFrame(frame, kind, button, source)
  if button ~= "LeftButton" and button ~= "RightButton" then return end
  if frame and frame._msufGFEM2Dragging then return end
  local now = GetTime and GetTime() or 0
  if frame and frame._msufGFEM2LastDragEnd and (now - frame._msufGFEM2LastDragEnd) < 0.12 then return end
  kind = NormalizeKind(kind)
  local key = kind and KIND_TO_KEY[kind]
  if not key then return end
  if button == "LeftButton" and EM2.Movers.GroupClick(key) then return end
  local picker, movers = EM2.OverlapPicker, EM2.Movers
  local mover = movers and movers.Get(key)
  if picker and mover and picker.TryOpen(mover, frame, function(anchor)
    OpenGroupFramePopup(anchor, kind, key, source)
  end) then return end
  OpenGroupFramePopup(frame, kind, key, source)
end

local function WireDragFrame(frame, kind, source)
  if not frame or frame._msufGFEM2DragWired == DRAG_WIRE_VERSION then return end
  frame._msufGFEM2DragWired = DRAG_WIRE_VERSION
  frame._msufGFEM2Kind = kind
  if frame.RegisterForDrag then frame:RegisterForDrag("LeftButton") end
  frame:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    BeginGroupDrag(self, self._msufGFEM2Kind or kind, source)
  end)
  frame:SetScript("OnDragStart", function(self)
    BeginGroupDrag(self, self._msufGFEM2Kind or kind, source)
  end)
  frame._msufGFEM2EndDrag = EndGroupDrag
  frame:SetScript("OnDragStop", EndGroupDrag)
  frame:SetScript("OnMouseUp", function(self, button)
    local moved = EndGroupDrag(self, button)
    if source == "group-grip" then
      if not moved and button == "LeftButton" then EM2.Movers.GroupClick(KIND_TO_KEY[kind]) end
    elseif not moved then
      ClickGroupFrame(self, self._msufGFEM2Kind or kind, button, source)
    end
  end)
  frame:SetScript("OnHide", HideGroupDrag)
end

-- Grips belong to the edit proxies, outside the measured grid. A click selects
-- without opening Size. Dragging uses the same nudge, history and snap path as the body.
function GroupView.Grip(block, kind)
  local grip = PixelLayoutRegion(CreateFrame("Frame", nil, block, "BackdropTemplate"))
  grip:SetPoint("BOTTOMLEFT", block, "TOPLEFT", 0, 1)
  grip:SetSize(96, 22)
  grip:SetClampedToScreen(true)
  grip:EnableMouse(true)
  PixelLayoutRegion(grip, "SetBackdrop", { bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
  grip.text = EM2.HUDKit.MakeFS(grip, "caption")
  grip.text:SetPoint("CENTER", grip, "CENTER", 4, 0)
  local mark = PixelLayoutRegion(grip:CreateTexture(nil, "ARTWORK"))
  mark:SetPoint("LEFT", grip, "LEFT", 6, 0)
  mark:SetSize(2, 10)
  mark:SetColorTexture(0.42, 0.81, 1, 0.85)
  WireDragFrame(grip, kind, "group-grip")
  block._msufGroupGrip = grip
  return grip
end

-- Only the logical anchor parents the sample scene. Never change the alpha,
-- strata or input of a live header, or walk its members when focus changes.
function GroupView.Paint(kind, selected, isolated)
  local block, anchor = _containers[kind], _previewAnchors[kind]
  if not block then return end
  local gf = GF()
  local sample = anchor and gf._previewActive[kind] == true and gf._previewAnchorFrame[kind] == anchor
  local active = sample and kind == selected or false
  local hidden = isolated and kind ~= selected and not EM2.Movers.GroupOf(KIND_TO_KEY[kind]) or false
  local grip = block._msufGroupGrip
  if block._msufGroupFront ~= active then
    block._msufGroupFront = active
    block:SetFrameLevel(active and 360 or 320)
  end
  if block._msufGroupIsolatedOut ~= hidden then
    block._msufGroupIsolatedOut = hidden
    block:EnableMouse(not hidden)
  end
  if anchor then
    local dim = sample and selected and not active or false
    if anchor._msufGroupDim ~= dim then
      anchor._msufGroupDim = dim
      anchor:SetAlpha(dim and 0.60 or 1)
    end
    if anchor._msufGroupFront ~= active then
      anchor._msufGroupFront = active
      anchor:SetFrameStrata(active and "HIGH" or "MEDIUM")
    end
    anchor._msufGroupIsolatedOut = hidden
    if sample then
      anchor:SetShown(not hidden)
      local motion = MSUF.PreviewAnimation
      if not hidden and motion and motion.ResumeEditMotion then motion.ResumeEditMotion() end
    end
  end
  if not sample or hidden then
    if grip then grip:Hide() end
    return
  end
  grip = grip or GroupView.Grip(block, kind)
  local count = #gf._previewFrames[kind]
  if grip.count ~= count then
    grip.count = count
    grip.text:SetText(Translate(GroupView.labels[kind]) .. "  " .. count)
    grip:SetWidth(max(68, grip.text:GetStringWidth() + 26))
  end
  if grip.active ~= active then
    grip.active = active
    if active then
      grip:SetBackdropColor(0.09, 0.19, 0.30, 0.98)
      grip:SetBackdropBorderColor(0.42, 0.81, 1, 1)
    else
      grip:SetBackdropColor(0.06, 0.08, 0.12, 0.94)
      grip:SetBackdropBorderColor(0.36, 0.43, 0.52, 0.9)
    end
  end
  grip:Show()
end

local function WirePreviewMouse(kind)
  local gf = GF()
  local frames = gf and gf._previewFrames and gf._previewFrames[kind]
  if not frames then return end
  for i = 1, #frames do
    local f = frames[i]
    if f and not f._msufGFEM2MouseWired then
      f._msufGFEM2MouseWired = true
      f._msufGFEM2Kind = kind
      if f.RegisterForClicks then f:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
      if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
      if f.EnableMouse then f:EnableMouse(true) end
      f:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        BeginGroupDrag(self, self._msufGFEM2Kind or kind, "group-preview")
      end)
      f:SetScript("OnMouseUp", EndGroupDrag)
      f:SetScript("OnEnter", function(self)
        local key = KIND_TO_KEY[self._msufGFEM2Kind or kind]
        if EM2.Focus and EM2.Focus.SetHover then EM2.Focus.SetHover(key, nil, nil, { source = "group-preview" }) end
      end)
      f:SetScript("OnLeave", function()
        if EM2.Focus and EM2.Focus.ClearHover then EM2.Focus.ClearHover("group-preview") end
      end)
      f:SetScript("OnDragStart", function(self)
        BeginGroupDrag(self, self._msufGFEM2Kind or kind, "group-preview")
      end)
      f._msufGFEM2EndDrag = EndGroupDrag
      f:SetScript("OnDragStop", EndGroupDrag)
      f:SetScript("OnHide", HideGroupDrag)
      f:SetScript("OnClick", function(self, button)
        ClickGroupFrame(self, self._msufGFEM2Kind or kind, button, "group-preview")
      end)
    elseif f then
      f._msufGFEM2Kind = kind
      if f.EnableMouse then f:EnableMouse(true) end
    end
  end
end

local function CanResizeRaidPreview(hasLiveAnchor)
  if ConfigLocked() or not IsPreviewActive("raid") then return false end
  if hasLiveAnchor ~= nil then return not hasLiveAnchor end
  return not RuntimeAnchor("raid")
end

local function SyncRaidSlider(hasLiveAnchor)
  local slider = _popups.raid and _popups.raid.previewSlider
  if not slider then return end
  local enabled = CanResizeRaidPreview(hasLiveAnchor)
  slider:EnableMouse(enabled)
  slider:SetAlpha(enabled and 1 or 0.45)
  slider:SetValue(raidPreviewCount)
  local visible = GF().GetVisibleLayoutCount("raid", raidPreviewCount)
  slider.valueText:SetText(visible < raidPreviewCount and (visible .. "/" .. raidPreviewCount) or raidPreviewCount)
end

local keepAdditionalOptions = { keepAdditional = true }
-- Edit Mode keeps the samples visible until a live block takes their place.
local function SyncSampleMembers(gf, kind, liveAnchor, keepAdditional)
  if liveAnchor then
    local motion = MSUF.PreviewAnimation
    if motion and motion.ResumeEditMotion then motion.ResumeEditMotion() end
    gf.SetPreviewAnchor(kind, nil)
    gf.HidePreview(kind, keepAdditional)
    if gf.ShowAdditionalGroupPreview then
      gf.ShowAdditionalGroupPreview(kind, GetRequestedPreviewCount(kind, true), keepAdditional)
    end
  else
    gf.SetPreviewAnchor(kind, EnsurePreviewAnchor(kind) or EnsureContainer(kind))
    gf.ShowPreview(kind, GetRequestedPreviewCount(kind, false), keepAdditional and keepAdditionalOptions)
    WirePreviewMouse(kind)
  end
end

local function SyncPreviewKind(gf, kind, keepAdditional)
  if not KindEnabled(kind) or not ShouldShowPreviewKind(kind) then
    gf.SetPreviewAnchor(kind, nil)
    gf.HidePreview(kind)
    return
  end
  local liveAnchor = EnsureRuntimeAnchor(kind)
  SyncSampleMembers(gf, kind, liveAnchor, keepAdditional)
  return liveAnchor
end

--- EM2 preview mode shows logical group previews without subscribing them to
--- roster or secure header events.
local function ShowPreviewOnly()
  local gf = GF()
  if not gf then return end
  _previewShownByEM2 = true
  if ConfigLocked() then
    HidePreviewVisualsForCombat()
    return
  end

  local nativeAllowed = gf and not ConfigLocked()
  local needsLiveVisibility = false
  if nativeAllowed then
    for _, kind in ipairs(GROUP_KINDS) do
      if SyncPreviewKind(gf, kind) then needsLiveVisibility = true end
    end
    if needsLiveVisibility and gf.UpdateGroupVisibility then
      gf.UpdateGroupVisibility()
    end
  else
    RefreshGroupGeometry(gf)
  end

  if not nativeAllowed and gf.ShowAdditionalGroupPreview then
    for _, kind in ipairs(GROUP_KINDS) do
      if KindEnabled(kind) and ShouldShowPreviewKind(kind) then gf.ShowAdditionalGroupPreview(kind, GetRequestedPreviewCount(kind))
      elseif gf.HideAdditionalGroupPreview then gf.HideAdditionalGroupPreview(kind) end
    end
  end
  SyncRaidSlider()
  SyncAllContainers()
  GroupView.Refresh()
  for _, kind in ipairs(MOVER_KINDS) do
    if _containers[kind] then WireDragFrame(_containers[kind], kind, "group-container") end
  end
  SyncMoversSoon(0.05)
end

-- Detach and hide every group preview, then the mover containers and preview
-- anchors (and the quick popups when Edit Mode exits).
local function HideGroupPreviewsAndMovers(gf, hidePopups)
  GroupView.HideBar()
  if gf then
    for _, kind in ipairs(GROUP_KINDS) do
      gf.SetPreviewAnchor(kind, nil)
      gf.HidePreview(kind)
    end
  end

  for _, kind in ipairs(MOVER_KINDS) do
    if _containers[kind] then _containers[kind]:Hide() end
    if _previewAnchors[kind] then _previewAnchors[kind]:Hide() end
    if hidePopups and _popups[kind] then _popups[kind]:Hide() end
  end
end

-- Group Frames turned off while Edit Mode is open: its group blocks leave with the frames.
MSUF.Lifecycle.OnSystemStop("groupframes", function()
  if not _em2Active then return end
  HideGroupPreviewsAndMovers(GF(), true)
  EM2.Movers.SyncAll()
end)

local function HidePreviewOnly()
  local gf = GF()
  _previewShownByEM2 = false
  if gf and gf.HideAdditionalGroupPreview then
    for _, kind in ipairs(GROUP_KINDS) do gf.HideAdditionalGroupPreview(kind) end
  end
  if ConfigLocked() then
    HidePreviewVisualsForCombat()
    return
  end

  HideGroupPreviewsAndMovers(gf, false)
  SyncRaidSlider()
  if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
end

local function RefreshEditModePreviewAfterRuntimeChange()
  if not _em2Active then return end
  if EditDragActive() then return end
  if ConfigLocked() then
    HidePreviewVisualsForCombat()
    return
  end
  local gf = GF()
  if _previewShownByEM2 and gf then
    ShowPreviewOnly()
  else
    SyncAllContainers()
    if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
  end
end

local function NudgePreviewKind(kind, dx, dy)
  kind = NormalizeKind(kind)
  local key = kind and KIND_TO_KEY[kind]
  if not key then return false end
  if not IsPreviewActive(kind) then return false end
  if ConfigLocked() then return true end

  local conf = GetConf(kind)
  if not conf then return false end
  local gf = GF()
  if kind ~= "priority" and gf then
    gf.EnsureStableGridPosition(kind, GetPositionCount(kind), conf)
  end
  Dep("MSUF_EM_UndoBeforeChange")("gf", kind, true)

  if kind == "priority" then
    DetachPriorityForFreeMove(conf, RuntimeAnchor(kind) or _containers[kind])
  end

  local defX, defY = GetDefaultCenter(kind)
  local xKey, yKey = PositionKeys(kind, conf)
  -- Match the popup's steps and leave the other axis at its exact saved offset.
  if dx ~= 0 then conf[xKey] = (tonumber(conf[xKey]) or defX) + dx end
  if dy ~= 0 then conf[yKey] = (tonumber(conf[yKey]) or defY) + dy end
  conf.positionMode = STABLE_GRID_POSITION_MODE

  SyncContainer(kind)
  if kind == "priority" then
    RequestPriorityApply(gf, "edit-mode-nudge")
  elseif gf then
    if RuntimeAnchor(kind) then gf.RefreshGeometry(kind) end
    gf.RefreshPreviewLayout(kind)
  end
  if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
  RefreshGFPositionUI(kind)
  return true
end

local function GF_EM2_NudgePreview(kind, dx, dy)
  return NudgePreviewKind(kind, dx, dy)
end
ExportPublic("MSUF_GF_EM2_NudgePreview", GF_EM2_NudgePreview)

local function GF_EM2_SetPreviewNudgeTarget(kind, source)
  kind = NormalizeKind(kind)
  local key = kind and KIND_TO_KEY[kind]
  if not key then return end
  if EM2.State then EM2.State.SetUnitKey(key) end
  Dep("MSUF_EM2_SetPreviewNudgeTarget")({
    key = key,
    frame = EnsureContainer(kind),
    sourceFrame = source,
    IsActive = function()
      return IsPreviewActive(kind)
    end,
    Nudge = function(_, dx, dy)
      NudgePreviewKind(kind, dx, dy)
    end,
  })
end
ExportPublic("MSUF_GF_EM2_SetPreviewNudgeTarget", GF_EM2_SetPreviewNudgeTarget)

local function GF_EM2_SetActivePreviewKind(kind)
  local normalized = NormalizeKind(kind)
  if normalized == _activePreviewKind then return end
  _activePreviewKind = normalized
  if _em2Active and _previewShownByEM2 then
    ShowPreviewOnly()
  end
end
ExportPublic("MSUF_GF_EM2_SetActivePreviewKind", GF_EM2_SetActivePreviewKind)

local function EnterEditMode()
  if _em2Active then return end
  _em2Active = true
  local gf = GF()
  if gf then gf._groupEditActive = true end
  if SyncCombatHooks then SyncCombatHooks(true) end
  _previewShownByEM2 = true
  ShowPreviewOnly()
end

local function ExitEditMode()
  if not _em2Active then return end
  _em2Active = false
  GroupView.key, GroupView.isolated = nil, nil
  raidPreviewCount = 40
  if SyncCombatHooks then SyncCombatHooks(false) end
  _previewShownByEM2 = false

  local gf = GF()
  if gf then gf._groupEditActive = nil end
  HideGroupPreviewsAndMovers(gf, true)

  -- Combat closes Edit Mode and refuses the refresh: the layout alone runs before the lockdown, else after the fight.
  if gf and not RefreshGroupGeometry(gf) then gf.RefreshHeaderLayout() end
end

-- Independent extra blocks use the existing public mover adapter: drag, nudge,
-- history and numeric dimensions share its combat and session guarantees. All
-- of them are registered in one batch (one history sync and one refresh).
local ADDITIONAL_BLOCK_NAMES = {
  pets = "Pet frames", targets = "Member targets",
  friendlyBoss = "Allied boss frames", healerMana = "Healer mana bars",
}
local function RegisterAdditionalMovers()
  local api = MSUF.EditModeAPI or MSUF.Require("MSUF_EditModeAPI", EM2_FILE)
  local gf = GF()
  if not gf or not (api.RegisterElements or api.RegisterElement) then return end
  local blocks = gf.ADDITIONAL_BLOCKS or { "pets", "targets", "friendlyBoss", "healerMana" }
  local defaultX, defaultY = gf.ADDITIONAL_DEFAULT_X or {}, gf.ADDITIONAL_DEFAULT_Y or {}
  local elements = {}
  for _, scope in ipairs(GROUP_KINDS) do
    for _, extra in ipairs(blocks) do
      if (extra ~= "targets" or scope == "party") and (extra ~= "friendlyBoss" or gf.ADDITIONAL_HAS_BOSS_UNITS ~= false) then
        local kind, prefix = scope, extra
        local function Capture()
          local conf = GetConf(kind)
          if not conf then return nil end
          return { x = tonumber(conf[prefix .. "X"]) or defaultX[prefix] or 0, y = tonumber(conf[prefix .. "Y"]) or defaultY[prefix] or 0,
            width = tonumber(conf[prefix .. "Width"]) or 100, height = tonumber(conf[prefix .. "Height"]) or 24 }
        end
        local function Restore(state)
          if ConfigLocked() or type(state) ~= "table" then return false end
          local conf = GetConf(kind)
          if not conf then return false end
          local x, y, width, height = tonumber(state.x), tonumber(state.y), tonumber(state.width), tonumber(state.height)
          if not x or not y or not width or not height then return false end
          if x ~= x or y ~= y or width ~= width or height ~= height then return false end
          conf[prefix .. "X"], conf[prefix .. "Y"] = max(-2000, min(2000, x)), max(-2000, min(2000, y))
          conf[prefix .. "Width"], conf[prefix .. "Height"] = max(20, min(500, width)), max(10, min(200, height))
          local live = GF()
          if live and live.RefreshAdditionalGroups then live.RefreshAdditionalGroups() end
          return true
        end
        local function Dimension(field, label, low, high)
          return { id = field, kind = "number", label = label, min = low, max = high, step = 1,
            get = function()
              local state = Capture()
              return state and state[field]
            end,
            set = function(value)
              local state = Capture()
              if not state then return false end
              state[field] = value
              return Restore(state)
            end }
        end
        elements[#elements + 1] = {
          -- Public Edit Mode elements show their labels as given: translate the
          -- pieces, then compose them with a translated format.
          id = kind .. "_" .. prefix,
          label = string.format(Translate("%s: %s"), Translate(LABELS[kind]), Translate(ADDITIONAL_BLOCK_NAMES[prefix] or prefix)),
          group = Translate(LABELS[kind]), order = 80,
          getFrame = function()
            local live = GF()
            return live and live.GetAdditionalEditPreviewFrame and live.GetAdditionalEditPreviewFrame(kind, prefix)
          end,
          isEnabled = function()
            return KindEnabled(kind) and GetConf(kind)[prefix .. "Enabled"] == true
          end,
          getPosition = Capture, setPosition = Restore,
          extraControls = { Dimension("width", Translate("Width"), 20, 500), Dimension("height", Translate("Height"), 10, 200) },
        }
      end
    end
  end
  if #elements == 0 then return end
  if api.RegisterElements then
    api.RegisterElements("msuf_group_extras", elements)
  else
    for i = 1, #elements do api.RegisterElement("msuf_group_extras", elements[i]) end
  end
end

local function RegisterGF()
  RegisterAdditionalMovers()
  for i, kind in ipairs(GROUP_KINDS) do
    local regKind = kind
    local key = KIND_TO_KEY[regKind]
    Reg.Register({
      key       = key,
      label     = LABELS[regKind],
      order     = 69 + i,
      popupType = key,
      canResize = false,
      canNudge  = true,
      getFrame  = function() return (SyncContainer(regKind)) end,
      peekFrame = function() return _containers[regKind] end,
      inspectAt = function(x, y) return InspectGroupAt(regKind, x, y) end,
      getConf   = function() return GetConf(regKind) end,
      prepareDrag = function() PrepareGroupDrag(regKind) end,
      isEnabled = function() return KindEnabled(regKind) end,
      onEnter   = EnterEditMode,
      onExit    = ExitEditMode,
    })
  end
  Reg.Register({
    key       = KIND_TO_KEY.priority,
    label     = LABELS.priority,
    order     = 73,
    popupType = KIND_TO_KEY.priority,
    canResize = false,
    canNudge  = true,
    getFrame  = function() return (SyncContainer("priority")) end,
    peekFrame = function() return _containers.priority end,
    prepareGroupMove = DetachPriorityForFreeMove,
    getConf   = function() return GetConf("priority") end,
    isEnabled = function()
      return KindEnabled("priority") or GetSelectedPreviewKind() == "priority"
    end,
    onEnter   = EnterEditMode,
    onExit    = ExitEditMode,
  })

  if EM2.State and EM2.State.IsActive and EM2.State.IsActive() then
    EnterEditMode()
    local provider = EM2.State.GetProvider and EM2.State.GetProvider() or "msuf"
    if provider ~= "ellesmere" and EM2.Movers and EM2.Movers.Show then EM2.Movers.Show() end
  end
end

local function InstallStateHooks()
  Dep("MSUF_RegisterAnyEditModeListener")(function(active)
    if active then EnterEditMode() else ExitEditMode() end
  end)
end

local function UpdateGFButton()
  if not _gfButton or not _gfButton._label then return end
  if _gfButton.SetActive then _gfButton:SetActive(_previewShownByEM2) end
  if _previewShownByEM2 then
    _gfButton._label:SetTextColor(0.78, 0.82, 0.92, 1)
    if _gfButton._dot then
      if _gfButton.SetActive then _gfButton._dot:Hide() else _gfButton._dot:Show() end
    end
  else
    _gfButton._label:SetTextColor(0.40, 0.42, 0.50, 0.85)
    if _gfButton._dot then _gfButton._dot:Hide() end
  end
end

local function InstallHUDToggle()
  local HUD = EM2.HUD
  if not HUD or type(HUD.Show) ~= "function" or HUD._msufGFBridgeWrapped then return end
  HUD._msufGFBridgeWrapped = true
  local origShow = HUD.Show
  HUD.Show = function(...)
    local shown = origShow(...)
    if not _gfButton then
      local hf = MSUF.Optional("MSUF_EM2_HUD")
      if not hf then return shown end
      local slot = MSUF.Optional("MSUF_EM2_HUD_PreviewAddonSlot")
      local parent = slot or hf
      if type(SharedUI.Button) == "function" then
        _gfButton = SharedUI.Button(parent, "Group preview", 104, 36, {
          align = "CENTER",
          skipHistory = true,
        })
      else
        _gfButton = PixelLayoutRegion(CreateFrame("Button", nil, parent))
        _gfButton:SetSize(104, 36)
      end
      if slot then
        _gfButton:SetAllPoints(slot)
      else
        _gfButton:SetPoint("LEFT", hf, "CENTER", -198, 0)
      end

      if not _gfButton._msuf2Label and not _gfButton._label then
        local hl = PixelLayoutRegion(_gfButton:CreateTexture(nil, "HIGHLIGHT"))
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.05)
      end

      local label = _gfButton._msuf2Label or _gfButton._label
      if not label then
        label = PixelLayoutRegion(_gfButton:CreateFontString(nil, "OVERLAY"))
        label:SetFont(STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF", FontSize("body"), "")
        label:SetShadowOffset(1, -1)
        label:SetPoint("CENTER")
        label:SetText(Translate("Group preview"))
      end
      _gfButton._label = label

      local dot = PixelLayoutRegion(_gfButton:CreateTexture(nil, "OVERLAY"))
      dot:SetSize(56, 2)
      dot:SetPoint("BOTTOM", _gfButton, "BOTTOM", 0, 2)
      dot:SetColorTexture(0.38, 0.65, 1.00, 0.90)
      _gfButton._dot = dot

      _gfButton:SetScript("OnClick", function()
        if _previewShownByEM2 then HidePreviewOnly() else ShowPreviewOnly() end
        UpdateGFButton()
        SyncMoversSoon(0.05)
      end)
      _gfButton:SetScript("OnEnter", function(self)
        if GameTooltip and not GameTooltip:IsForbidden() then
          local own = EM2.HUDDock and EM2.HUDDock.OwnTooltip
          if own then own(self, "ANCHOR_BOTTOM", 0, -6) else GameTooltip:SetOwner(self, "ANCHOR_BOTTOM", 0, -6) end
          GameTooltip:SetText(Translate("Toggle Group Frames preview"), 1, 1, 1, 1, true)
          GameTooltip:Show()
        end
      end)
      _gfButton:SetScript("OnLeave", function()
        if GameTooltip and not GameTooltip:IsForbidden() then GameTooltip:Hide() end
      end)
      if EM2.HUDDock then EM2.HUDDock.AttachDockHover(_gfButton) end
    end
    UpdateGFButton()
    return shown
  end

  if EM2.State and EM2.State.IsActive and EM2.State.IsActive() then
    HUD.Show()
  end
end

-- A size change can land between a new press and its release. The ticker
-- then owns the next hit-area update, for both members and independent pets.
local function SyncPopupMover(key)
  if not EM2.Ticker.DeferPopupMoverSync(key) then EM2.Movers.SyncKey(key) end
end

local function SyncRaidPetMover(kind, queuedKeys)
  if kind == "party" or GetConf(kind).petsEnabled ~= true then return end
  local key = "external:msuf_group_extras:" .. kind .. "_pets"
  if not (queuedKeys and queuedKeys[key]) then SyncPopupMover(key) end
end

function GroupView.Select(kind)
  if not (_em2Active and _previewShownByEM2) or ConfigLocked() or EditDragActive() or not KindEnabled(kind) then return end
  EM2.QuickPopup.CommitFocusedEdits()
  EM2.Movers.ClearGroup()
  if EM2.Popups.IsAnyOpen() then EM2.Popups.CloseAll() end
  EM2.State.SetUnitKey(KIND_TO_KEY[kind])
end

function GroupView.Layout()
  local bar = EM2.HUDDock.groupPreviewBar
  if not bar then return end
  local parent = bar:GetParent()
  local above = parent:GetPoint(1) == "BOTTOM"
  bar:ClearAllPoints()
  -- Keep the tabs under the pointer when the raid size controls appear.
  if above then bar:SetPoint("BOTTOMLEFT", parent, "TOPLEFT", 0, 3)
  else bar:SetPoint("TOPLEFT", parent, "BOTTOMLEFT", 0, -3) end
end

function GroupView.CreateBar(parent)
  local kit, dock = EM2.HUDKit, EM2.HUDDock
  local bar = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
  bar:SetSize(300, 34)
  bar:SetClampedToScreen(true)
  bar:EnableMouse(true)
  PixelLayoutRegion(bar, "SetBackdrop", { bgFile = kit.W8, edgeFile = kit.W8, edgeSize = 1 })
  bar:SetBackdropColor(unpack(kit.TH.r2Bg))
  bar:SetBackdropBorderColor(unpack(kit.TH.edge))
  dock.AttachDockHover(bar)
  dock.groupPreviewBar = bar
  bar.tabs, bar.sizes = {}, {}
  for _, kind in ipairs(GROUP_KINDS) do
    local tab = kit.MakeBtn(bar, GroupView.labels[kind], 90, 26, "caption", function() GroupView.Select(kind) end)
    dock.AttachDockHover(tab)
    bar.tabs[kind] = tab
  end
  bar.caption = kit.MakeFS(bar, "caption", 0.74, 0.81, 0.91, 1)
  bar.caption:SetText(Translate("Preview size"))
  for _, n in ipairs(GroupView.sizes) do
    local size = kit.MakeBtn(bar, tostring(n), 34, 26, "caption", function() GroupView.SetCount(n) end)
    dock.AttachDockHover(size)
    bar.sizes[n] = size
  end
  GroupView.Layout()
  return bar
end

function GroupView.HideBar()
  local bar = EM2.HUDDock and EM2.HUDDock.groupPreviewBar
  if bar then bar:Hide() end
end

function GroupView.Place(widget, bar, x)
  if widget._msufGroupX == x then return end
  widget._msufGroupX = x
  widget:ClearAllPoints()
  widget:SetPoint("LEFT", bar, "LEFT", x, 0)
end

function GroupView.RefreshBar(selected)
  local dock, kit, gf = EM2.HUDDock, EM2.HUDKit, GF()
  if not (selected and dock and dock.inspectorSelection and KindEnabled(selected)) then
    GroupView.HideBar()
    return
  end
  local bar = dock.groupPreviewBar or GroupView.CreateBar(dock.inspectorSelection:GetParent())
  local x = 4
  for _, kind in ipairs(GROUP_KINDS) do
    local tab = bar.tabs[kind]
    local shown = KindEnabled(kind)
    tab:SetShown(shown)
    if shown then
      local count = gf._previewActive[kind] and #gf._previewFrames[kind] or Translate("Live")
      if tab.count ~= count then
        tab.count = count
        tab._label:SetText(Translate(GroupView.labels[kind]) .. "  " .. count)
        tab:SetWidth(max(66, tab._label:GetStringWidth() + 24))
        tab._dot:SetWidth(tab:GetWidth() - 8)
      end
      GroupView.Place(tab, bar, x)
      kit.SetActive(tab, kind == selected)
      x = x + tab:GetWidth() + 4
    end
  end
  local resize = selected == "raid" and gf._previewActive.raid == true
  bar.caption:SetShown(resize)
  if resize then
    GroupView.Place(bar.caption, bar, x + 8)
    x = x + 16 + bar.caption:GetStringWidth()
  end
  for _, n in ipairs(GroupView.sizes) do
    local button = bar.sizes[n]
    button:SetShown(resize)
    if resize then
      GroupView.Place(button, bar, x)
      kit.SetActive(button, raidPreviewCount == n)
      x = x + 38
    end
  end
  bar:SetWidth(x)
  bar:Show()
end

function GroupView.Refresh()
  if not (_em2Active and _previewShownByEM2) or ConfigLocked() or MSUF.Lifecycle.SystemOff("groupframes")
    or not NativeGroupView() then return end
  local selected = KEY_TO_KIND[GroupView.key]
  if selected == "priority" or not (selected and KindEnabled(selected)) then selected = nil end
  for _, kind in ipairs(GROUP_KINDS) do
    GroupView.Paint(kind, selected, GroupView.isolated)
  end
  GroupView.RefreshBar(selected)
end

function GroupView.Focus(key, isolated)
  local previous = GroupView.key
  local wasIsolated = GroupView.isolated
  if previous == key and not (isolated or wasIsolated) then return end
  GroupView.key, GroupView.isolated = key, isolated
  if KEY_TO_KIND[key] or KEY_TO_KIND[previous] or isolated or wasIsolated then GroupView.Refresh() end
end

-- A selected sample already won the hit test. Keep unrelated frames in the
-- overlap picker, but don't ask again which of the stacked samples to edit.
function GroupView.Covers(key, otherKey)
  if key ~= GroupView.key then return false end
  local front, back = _containers[KEY_TO_KIND[key]], _containers[KEY_TO_KIND[otherKey]]
  return front and front._msufGroupFront and back and back._msufGroupGrip and back._msufGroupGrip:IsShown()
end

-- A roster can cross the small-raid threshold mid-drag. Resolve the final
-- owners on release, before the next click, without rebuilding other samples.
local function SyncRosterAfterDrag(syncAll, queuedKeys)
  if not (_em2Active and _previewShownByEM2) or ConfigLocked() or MSUF.Lifecycle.SystemOff("groupframes") then return end
  local gf = GF()
  for _, kind in ipairs(GROUP_KINDS) do
    if KindEnabled(kind) and ShouldShowPreviewKind(kind) then
      local live = RuntimeAnchor(kind)
      local changed = (gf._previewActive[kind] == true) ~= (not live)
      local key = KIND_TO_KEY[kind]
      local container = _containers[kind]
      local queued = queuedKeys and queuedKeys[key]
      if changed or live or queued or (container and container._msufGFLiveAnchor) then
        if changed then
          SyncSampleMembers(gf, kind, live, true)
        elseif kind ~= "party" and gf.ShowAdditionalGroupPreview then
          gf.ShowAdditionalGroupPreview(kind, GetRequestedPreviewCount(kind, live ~= nil), true)
        end
        if not syncAll then
          if not queued then EM2.Movers.SyncKey(key) end
          SyncRaidPetMover(kind, queuedKeys)
        end
      end
    end
  end
  GroupView.Refresh()
  SyncGFPopups()
end

--- Runtime notifications refresh EM2 movers after GF rebuild/refresh paths mutate
--- header anchors without replacing the runtime's public functions.
local function OnGroupRuntimeMutation(operation)
  if operation == "headerLayout" and _em2Active and EM2.Ticker.DeferGroupPreviewSync(SyncRosterAfterDrag) then return end
  RefreshEditModePreviewAfterRuntimeChange()
  -- Another group size can bring another size layout, and the popup writes its boxes into the one that is shown.
  if operation == "headerLayout" then SyncGFPopups() end
  if operation == "rebuildAll" and _em2Active and C_Timer then
    C_Timer.After(0.06, RefreshEditModePreviewAfterRuntimeChange)
    C_Timer.After(0.25, RefreshEditModePreviewAfterRuntimeChange)
  end
end

local function InstallRuntimeObserver()
  local gf = GF()
  if not gf or gf._msufEM2BridgeHooked then return end
  gf._msufEM2BridgeHooked = true
  gf.RegisterRuntimeObserver("em2", OnGroupRuntimeMutation)
end

local combatHookFrame
SyncCombatHooks = function(enabled)
  if not combatHookFrame then
    combatHookFrame = CreateFrame("Frame")
    combatHookFrame:SetScript("OnEvent", function(_, event)
      if event == "PLAYER_REGEN_DISABLED" then
        HidePreviewVisualsForCombat()
      elseif _previewShownByEM2 then
        ShowPreviewOnly()
      end
    end)
  end
  if combatHookFrame.UnregisterAllEvents then
    combatHookFrame:UnregisterAllEvents()
  elseif combatHookFrame.UnregisterEvent then
    combatHookFrame:UnregisterEvent("PLAYER_REGEN_DISABLED")
    combatHookFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
  end
  if enabled ~= true then return end
  local state = EM2 and EM2.State
  if state and state.GetProvider and state.GetProvider() == "ellesmere" then
    return -- Core owns the external shell's single suspend/resume lifecycle.
  end
  combatHookFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
  combatHookFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function InstallCombatHooks()
  SyncCombatHooks(_em2Active)
end

local GroupPopup = {}
GroupPopup.copyTargets = {
  { "party", "Party" },
  { "raid", "Raid" },
  { "mythicraid", "Mythic Raid" },
}
for i = #GroupPopup.copyTargets, 1, -1 do
  if not SupportedGroupKind(GroupPopup.copyTargets[i][1]) then table.remove(GroupPopup.copyTargets, i) end
end
GroupPopup.pageComponents = { gf_bars = "dispel", gf_auras = "auras", gf_indicators = "status" }
GroupPopup.pageSections = { gf_auras = "buffs", gf_indicators = "sicons" }
--- The group's own page (gf_layout) is the primary "Open <group> settings" button.
GroupPopup.pageButtons = {
  { "Dispel", "gf_bars", "dispel" },
  { "Auras", "gf_auras", "auras" },
  { "Status", "gf_indicators", "status" },
}

-- The edit popup style table (Shell/UI/MSUF_EditPopupUI.lua), read where it is used.
local function Menu2Style()
  return MSUF.Optional("MSUF_EM2_Menu2Style")
end

local function Menu2QuickPopup()
  local style = Menu2Style()
  return EM2.QuickPopup or (style and style.QuickPopup)
end

function GroupPopup.QuickPopup()
  return Menu2QuickPopup() or {}
end

function GroupPopup.Tr(text)
  local fn = GroupPopup.QuickPopup().Tr
  return fn and fn(text) or text
end

function GroupPopup.RefreshAfterPopupApply(mode)
  local gf = GF()
  if not gf then return end

  if mode == "priority" then
    RequestPriorityApply(gf, "edit-mode-placement")
    if _em2Active then
      SyncContainer(mode)
      GF_EM2_SetPreviewNudgeTarget(mode)
    end
    C_Timer.After(0.05, function()
      if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
    end)
    return
  end

  -- Group popups edit bounds only. Route them through the geometry dirty path
  -- so Auras3 config and text/color-only runtime work are not swept every time.
  RefreshGroupBounds(gf, mode)

  if _em2Active then
    -- Only the edited block changed. RefreshGroupBounds has already
    -- updated its live header. Keep unrelated samples and pets intact.
    if _previewShownByEM2 then
      if ConfigLocked() then
        HidePreviewVisualsForCombat()
        return
      end
      SyncPreviewKind(gf, mode, true)
      if mode == "raid" then SyncRaidSlider() end
    end
    SyncContainer(mode)
    GF_EM2_SetPreviewNudgeTarget(mode)
    GroupView.Refresh()
  end

  C_Timer.After(0.05, function()
    local popup = _popups[mode]
    if popup and popup.IsShown and popup:IsShown() and popup.Sync then popup.Sync() end
    if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
  end)
end

function GroupPopup.SetHUDStatus(text, kind)
  Dep("MSUF_EM2_SetHUDStatus")(GroupPopup.Tr(text), kind)
end

function GroupPopup.GroupComponentForPage(pageKey)
  return GroupPopup.pageComponents[pageKey] or "layout"
end

function GroupPopup.GroupSectionForPage(pageKey, component)
  if pageKey == "gf_bars" then
    if component == "stripe" or component == "dstripe" then return "dstripe" end
    return "dispel"
  end
  if pageKey == "gf_layout" then
    if component == "power" then return "power" end
    if component == "name" or component == "hp" or component == "text" then return "text" end
    if component == "range" then return "range" end
    if component == "bars" then return "general" end
    if component == "border" or component == "alpha" or component == "transparency" then return "transparency" end
    if component == "layout" then return "layout_advanced" end
  end
  return GroupPopup.pageSections[pageKey] or "layout"
end

--- The screen offsets of a fresh profile's place, counted from this group's own Anchor and Attach to instead.
local function OffsetsFromOwnAnchor(kind, conf, x, y)
  local gf, block = GF(), RuntimeAnchor(kind)
  local parent = ResolveAnchorFrame(conf, block or _previewAnchors[kind])
  if parent ~= UIParent then
    local factory = MSUF.UF and MSUF.UF.Factory
    local forbidden = parent and parent.IsForbidden and parent:IsForbidden()
    if forbidden or not factory or not factory.AnchorRegionReadable or not factory.AnchorRegionReadable(parent) then
      parent = UIParent
    end
  end
  -- x and y belong to today's screen; bring the saved places there first, or the next refresh scales these two as well.
  if parent == UIParent then MSUF.UF.Config.AdaptScreenPosition(conf) end
  local layout = block or gf._previewLayoutFrame[kind]
  local w, h
  if layout then
    w, h = layout:GetWidth(), layout:GetHeight()
  else
    local _, _, width, height = gf.GetGridMetrics(kind, GetPositionCount(kind), nil, nil, true)
    w, h = width, height
  end
  -- Not FrameRectToUI: the group also hangs on a frame that is hidden just now.
  local ul, ur, ut, ub = MSUF.Geometry.EditRect(UIParent)
  local l, r, t, b = MSUF.Geometry.EditRect(parent)
  if not l then l, r, t, b = ul, ur, ut, ub end
  local fx, fy = PointFraction(gf.GetProfileDefault(kind, "anchorPoint") or gf.GetProfileDefault(kind, "point"))
  local ox, oy = PointFraction(gf.GetAnchorPoint(conf))
  x = x + ul + (ur - ul - w) * fx - l - (r - l - w) * ox
  y = y + ub + (ut - ub - h) * fy - b - (t - b - h) * oy
  return floor(x + 0.5), floor(y + 0.5)
end

local function GF_EM2_ResetPosition(kind)
  kind = NormalizeKind(kind)
  if not kind then return false end
  if BlockConfigLocked() then return true end
  local conf = GetConf(kind)
  if not conf then return false end
  Dep("MSUF_EM_UndoBeforeChange")("gf", kind)
  -- A fresh profile's values for the shown keys; the stable grid mode keeps them as they are.
  local gf, key = GF(), KIND_TO_KEY[kind]
  local xKey, yKey = PositionKeys(kind, conf)
  if kind == "priority" then
    conf[xKey], conf[yKey] = gf.PRIORITY_DEFAULTS[xKey], gf.PRIORITY_DEFAULTS[yKey]
  elseif xKey == "offsetX" then
    local place = Dep("MSUF_ResetFramePlace")(key, {})
    local x, y = place.offsetX, place.offsetY
    if MSUF.Defaults.Get(key, "positionMode") ~= STABLE_GRID_POSITION_MODE then
      -- Mythic Raid: its factory offsets are these defaults, shifted by the old grid mode.
      x, y = gf.GetDefault(kind, "offsetX"), gf.GetDefault(kind, "offsetY")
    end
    -- These offsets are a place only together with the Attach to and the Anchor they were made for.
    conf.relativePoint = nil
    if kind ~= "party" and (conf.tier10Position or conf.tier20Position or conf.tier25Position or conf.tier40Position) then
      -- The raid sizes with their own place count from both as well: those stay, and this place is given in their terms.
      conf.offsetX, conf.offsetY = OffsetsFromOwnAnchor(kind, conf, x, y)
    else
      conf.offsetX, conf.offsetY, conf.screenPositionMode, conf.screenPositionHeight = x, y, place.screenPositionMode, place.screenPositionHeight
      conf.screenPositionWidth = place.screenPositionWidth
      conf.anchorFrame, conf.relativeTo, conf.anchorTo = nil, nil, nil
      conf.anchorToFrame = gf.GetProfileDefault(kind, "anchorToFrame")
      conf.point, conf.anchorPoint = gf.GetProfileDefault(kind, "point"), gf.GetProfileDefault(kind, "anchorPoint")
    end
  else
    -- A size tier's own place counts from the Anchor all sizes share, which stays.
    conf[xKey], conf[yKey] = gf.GetDefault(kind, xKey), gf.GetDefault(kind, yKey)
  end
  conf.positionMode = STABLE_GRID_POSITION_MODE
  if kind == "priority" then
    conf.anchorMode = PRIORITY_ANCHOR.RIGHT
    conf.attachGap = 8
    conf.attachOffset = 0
    conf.point = "CENTER"
    conf.relativePoint = "CENTER"
  end
  GroupPopup.RefreshAfterPopupApply(kind)
  RefreshGFPositionUI(kind)
  GroupPopup.SetHUDStatus("Reset group position", "ok")
  if key and EM2.Focus and EM2.Focus.Pulse then
    EM2.Focus.Pulse(key, kind == "priority" and "placement" or "layout", nil, { source = "group-reset", duration = 0.32 })
  end
  return true
end
ExportPublic("MSUF_GF_EM2_ResetPosition", GF_EM2_ResetPosition)

--- Group quick popup. One popup per scope; it carries its scope in
--- popup._msufGFMode, and GroupPopup holds what the popup does, grouped by
--- concern: writing position and size, repainting the boxes, the ratio lock,
--- the size copy, the position reset and the Menu2 page jump.

function GroupPopup.ClampWidth(key, value)
  return floor(max(key == "width" and 40 or 20, min(key == "width" and 400 or 500, value)) + 0.5)
end

function GroupPopup.ClampHeight(key, value)
  return floor(max(key == "height" and 16 or 10, min(200, value)) + 0.5)
end

function GroupPopup.NotifyMoved(mode)
  local key = KIND_TO_KEY[mode]
  if key and EM2.Focus and EM2.Focus.NotifyPositionChanged then
    EM2.Focus.NotifyPositionChanged(key, true)
  end
end

--- Position edits target the shown tier's saved anchor offset. Size edits
--- keep both offsets intact and use the shown tier's own size keys.
function GroupPopup.Apply(popup, positionBox, step)
  if BlockConfigLocked() then return false end
  local mode = popup._msufGFMode
  local conf = GetConf(mode)
  if not conf then return false end

  local positionKey, isX
  if positionBox then
    local xKey, yKey = PositionKeys(mode, conf)
    isX = positionBox == popup.xBox
    positionKey = isX and xKey or yKey
    if not step and positionBox._msufGFOffsetKey ~= positionKey then
      GroupPopup.Sync(popup)
      return false
    end
  end

  -- Keep the existing grid conversion ahead of any position writes.
  if mode ~= "priority" then
    local applyGF = GF()
    if applyGF and type(applyGF.EnsureStableGridPosition) == "function" then
      applyGF.EnsureStableGridPosition(mode, GetPositionCount(mode), conf)
    end
  end

  local value
  if positionKey then
    local defaultX, defaultY = GetDefaultCenter(mode)
    local current = tonumber(conf[positionKey]) or (isX and defaultX or defaultY)
    value = step and (current + step) or tonumber(positionBox:GetText())
    local valid = value and value > -math.huge and value < math.huge
    if valid and not step then
      -- Accept any on-screen offset and the existing magnitude of a saved
      -- position, while keeping arbitrary out-of-range typed values out.
      local span = isX and UIParent:GetWidth() or UIParent:GetHeight()
      valid = math.abs(value) <= max(4096, span or 0, math.abs(current))
    end
    if not valid then
      GroupPopup.SyncOffsetBox(GroupPopup.QuickPopup(), positionBox, positionKey, current, true)
      return false
    end
  end

  Dep("MSUF_EM_UndoBeforeChange")("gf", mode)
  conf.positionMode = STABLE_GRID_POSITION_MODE
  if positionKey then
    conf[positionKey] = value
    GroupPopup.SyncOffsetBox(GroupPopup.QuickPopup(), positionBox, positionKey, value, true)
  else
    local widthKey, heightKey = SizeKeys(mode, conf)
    local w = popup.wBox and tonumber(popup.wBox:GetText())
    if w then conf[widthKey] = GroupPopup.ClampWidth(widthKey, w) end
    local h = popup.hBox and tonumber(popup.hBox:GetText())
    if h then conf[heightKey] = GroupPopup.ClampHeight(heightKey, h) end
  end

  GroupPopup.RefreshAfterPopupApply(mode)
  GroupPopup.NotifyMoved(mode)
  return true
end

-- Only the idle readout is rounded. Keep the shown-text baseline in sync with each focus change.
function GroupPopup.SyncOffsetBox(quick, box, key, value, committed)
  local changedKey = box._msufGFOffsetKey ~= key
  local text = tostring(value)
  if box._msufGFOffsetText ~= text then
    box._msufGFOffsetText = text
    box._msufGFCompactText = #text > 8 and value % 1 ~= 0 and string.format("%.2f", value) or nil
  elseif not changedKey and not quick.IsBoxEdited(box) then
    return
  end
  box._msufGFOffsetKey = key
  quick.SetBoxText(box, text, committed or changedKey, box._msufGFCompactText)
end

function GroupPopup.BeginOffsetEdit(box)
  if box._msufGFCompactText then
    GroupPopup.QuickPopup().SetBoxText(box, box._msufGFOffsetText, true)
    box:HighlightText()
  end
end

function GroupPopup.EndOffsetEdit(box)
  -- HasFocus can still be true during a mouse transfer.
  local text = box._msufGFCompactText
  if text and box._msufShownText ~= text then
    GroupPopup.QuickPopup().SetBoxText(box, text, true)
  end
end

local function GroupPixelFrame(mode, runtime)
  if runtime or not IsPreviewActive(mode) then return nil end
  local gf = GF()
  if not (gf and gf._previewActive and gf._previewActive[mode]) then return nil end
  local frames = gf._previewFrames and gf._previewFrames[mode]
  local frame = frames and frames[1]
  if frame and frame.IsShown and frame:IsShown() and frame.GetEffectiveScale then return frame end
end

--- Repaints the boxes from the shown frame and the shown tier's keys.
function GroupPopup.Sync(popup)
  local mode = popup._msufGFMode
  local conf = GetConf(mode)
  if not conf then return end
  local quick = GroupPopup.QuickPopup()

  -- Share the container's live header and tier for this paint only.
  local container, runtime, count = SyncContainer(mode)
  if not container then
    runtime = RuntimeAnchor(mode)
    count = GetPositionCount(mode, runtime ~= nil)
  end
  if mode == "raid" then SyncRaidSlider(runtime ~= nil) end
  local defaultX, defaultY = GetDefaultCenter(mode)
  local isRaid = mode == "raid" or mode == "mythicraid"
  local xKey, yKey = PositionKeys(mode, conf, count)
  local widthKey, heightKey = SizeKeys(mode, conf, count)
  GroupPopup.SyncOffsetBox(quick, popup.xBox, xKey, tonumber(conf[xKey]) or defaultX)
  GroupPopup.SyncOffsetBox(quick, popup.yBox, yKey, tonumber(conf[yKey]) or defaultY)
  local shownWidth = conf[widthKey] or (isRaid and 80 or 120)
  local shownHeight = conf[heightKey] or (isRaid and 32 or 40)
  quick.SetBoxText(popup.wBox, shownWidth)
  quick.SetBoxText(popup.hBox, shownHeight)
  local member = GroupPixelFrame(mode, runtime)
  local memberWidth, memberHeight
  if member then memberWidth, memberHeight = member:GetWidth(), member:GetHeight() end
  if not (memberWidth and memberWidth > 0 and memberHeight and memberHeight > 0) then
    local width, height = GF().GetScaledFrameMetrics(mode, count, true, conf)
    memberWidth, memberHeight, member = width or shownWidth, height or shownHeight, UIParent
  end
  quick.PaintScreenSize(popup, member, memberWidth, memberHeight)
end

--- Applies, selects the matching component and opens its Menu2 page and section.
function GroupPopup.OpenMenu2Page(popup, pageKey)
  local mode = popup._msufGFMode
  GroupPopup.QuickPopup().CommitFocusedEdits()
  local M = MSUF.Optional("MSUF2") or MSUF.MSUF2
  local key = KIND_TO_KEY[mode]
  pageKey = pageKey or "gf_layout"
  local component = GroupPopup.GroupComponentForPage(pageKey)
  local sectionId = GroupPopup.GroupSectionForPage(pageKey, component)
  if EM2.Focus and EM2.Focus.SetSelection then
    EM2.Focus.SetSelection(key, component, nil, { source = "group-popup", menu = false })
  end
  ExportPublic("MSUF_EM2_MenuFocusRequest", {
    key = key,
    component = component,
    pageKey = pageKey,
    sectionId = sectionId,
    source = "group-popup",
    explicit = true,
    changedAt = GetTime and GetTime() or 0,
  })
  if M then
    M.gfScope = mode
    -- The Options addon may not be loaded yet; keep the scope on its facade
    -- and let OpenPage below load the menu even without the persistence method.
    if type(M.PersistMenuStateValue) == "function" then
      M.PersistMenuStateValue("gfScope", mode)
    end
  end
  GF_EM2_SetActivePreviewKind(mode)
  GroupPopup.QuickPopup().OpenPage(pageKey, popup)
end

--- Copies the source group's size only. Position stays untouched so a size
--- copy cannot unexpectedly move another group block. The size shown on each
--- side is the one that counts: a size tier's own override when it has one.
function GroupPopup.CopySizeTo(popup, targetMode)
  local mode = popup._msufGFMode
  targetMode = NormalizeKind(targetMode)
  if not targetMode or targetMode == mode then return end
  GroupPopup.QuickPopup().CommitFocusedEdits()
  GroupPopup.Apply(popup)
  local src = GetConf(mode)
  local dst = GetConf(targetMode)
  if not src or not dst then return end
  Dep("MSUF_EM_UndoBeforeChange")("gf", targetMode)
  local srcW, srcH = SizeKeys(mode, src)
  local dstW, dstH = SizeKeys(targetMode, dst)
  if src[srcW] ~= nil then
    dst[dstW] = GroupPopup.ClampWidth(dstW, tonumber(src[srcW]) or 120)
  end
  if src[srcH] ~= nil then
    dst[dstH] = GroupPopup.ClampHeight(dstH, tonumber(src[srcH]) or 40)
  end
  GroupPopup.RefreshAfterPopupApply(targetMode)
  local targetKey = KIND_TO_KEY[targetMode]
  if targetKey and EM2.Focus and EM2.Focus.Pulse then
    EM2.Focus.Pulse(targetKey, "layout", nil, { source = "group-copy", duration = 0.32 })
  end
  GroupPopup.SetHUDStatus("Copied group size", "ok")
  if popup and popup:IsShown() then GroupPopup.Sync(popup) end
end

--- The footer reset: the same profile default the toolbar's Reset writes.
function GroupPopup.ResetPosition(popup)
  local mode = popup._msufGFMode
  if BlockConfigLocked() or not GF_EM2_ResetPosition(mode) then return end
  GroupPopup.NotifyMoved(mode)
  if popup and popup:IsShown() then GroupPopup.Sync(popup) end
end

--- Size edits: with the ratio locked, the other box follows before the apply.
function GroupPopup.ApplySize(popup, changed)
  local conf = GetConf(popup._msufGFMode)
  local widthKey, heightKey = SizeKeys(popup._msufGFMode, conf)
  local ClampWidth, ClampHeight = GroupPopup.ClampWidth, GroupPopup.ClampHeight
  GroupPopup.QuickPopup().EnforceSizeRatio(popup, changed, conf[widthKey], conf[heightKey], ClampWidth(widthKey, 0),
    ClampWidth(widthKey, math.huge), ClampHeight(heightKey, 0), ClampHeight(heightKey, math.huge))
  GroupPopup.Apply(popup)
end

--- Hovering a page button lights the component it opens.
function GroupPopup.WireFocus(btn, mode, component)
  if not (btn and btn.HookScript) then return btn end
  btn:HookScript("OnEnter", function()
    local key = KIND_TO_KEY[mode]
    if key and EM2.Focus and EM2.Focus.SetHover then
      EM2.Focus.SetHover(key, component, nil, { source = "group-popup" })
    end
  end)
  btn:HookScript("OnLeave", function()
    if EM2.Focus and EM2.Focus.ClearHover then EM2.Focus.ClearHover("group-popup") end
  end)
  return btn
end

-- Keep the sample size local to this Edit Mode session. A live header owns its own count.
function GroupView.ResizeRaid()
  if not CanResizeRaidPreview() then return end
  GF().ShowPreview("raid", raidPreviewCount, keepAdditionalOptions)
  WirePreviewMouse("raid")
  local popup = _popups.raid
  if popup and popup:IsShown() then GroupPopup.Sync(popup) end
  SyncPopupMover(KIND_TO_KEY.raid)
  SyncRaidPetMover("raid")
  GroupView.Refresh()
end

function GroupView.SetCount(count)
  if count == raidPreviewCount or not CanResizeRaidPreview() then return end
  raidPreviewCount = count
  MSUF.Require("MSUF_Scheduler", EM2_FILE).RunNextFrame(GroupView.ResizeRaid)
end

function GroupPopup.AddRaidPreviewSlider(popup, Q)
  local colors = Q.RefreshPalette()
  local slider = CreateFrame("Slider", nil, popup)
  popup.previewSlider = slider
  slider:SetPoint("TOPLEFT", popup, "TOPLEFT", 242, -173)
  slider:SetSize(250, 28)
  slider:SetOrientation("HORIZONTAL")
  slider:SetMinMaxValues(10, 40)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  local track = PixelLayoutRegion(slider:CreateTexture(nil, "BACKGROUND"))
  track:SetPoint("LEFT")
  track:SetPoint("RIGHT")
  track:SetHeight(4)
  track:SetColorTexture(colors.inputEdge[1], colors.inputEdge[2], colors.inputEdge[3], 1)
  local thumb = PixelLayoutRegion(slider:CreateTexture(nil, "ARTWORK"))
  thumb:SetSize(12, 20)
  thumb:SetColorTexture(colors.title[1], colors.title[2], colors.title[3], 1)
  PixelLayoutRegion(slider, "SetThumbTexture", thumb)

  local label = Q.FS(slider, "body", colors.white)
  label:SetPoint("LEFT", popup, "TOPLEFT", 20, -187)
  label:SetWidth(140)
  label:SetJustifyH("LEFT")
  label:SetText(Q.Tr("Preview size"))
  local low = Q.FS(slider, "caption", colors.muted)
  low:SetPoint("RIGHT", slider, "LEFT", -8, 0)
  low:SetText("10")
  local high = Q.FS(slider, "caption", colors.muted)
  high:SetPoint("LEFT", slider, "RIGHT", 8, 0)
  high:SetText("40")
  slider.valueText = Q.FS(slider, "body", colors.title)
  slider.valueText:SetPoint("RIGHT", slider, "LEFT", -46, 0)

  slider:SetScript("OnValueChanged", function(_, value)
    GroupView.SetCount(max(10, min(40, floor(value + 0.5))))
  end)
end

--- The popup body: position and size cards, the page buttons, the detail and
--- copy buttons and the shared footer.
function GroupPopup.BuildControls(popup)
  local mode = popup._msufGFMode
  local function ApplyX(step) return GroupPopup.Apply(popup, popup.xBox, step) end
  local function ApplyY(step) return GroupPopup.Apply(popup, popup.yBox, step) end
  local Q = GroupPopup.QuickPopup()
  local cardTop = mode == "raid" and -50 or -58
  local cardHeight = mode == "raid" and 120 or 132
  Q.ValueCard(popup, popup, 20, cardTop, 208, "Position", {
    { label = "X", key = "xBox", onChanged = ApplyX, onStep = ApplyX },
    { label = "Y", key = "yBox", onChanged = ApplyY, onStep = ApplyY },
  }, { height = cardHeight, boxWidth = 64, maxLetters = 24, hoverWash = true })
  popup.xBox:HookScript("OnEditFocusGained", GroupPopup.BeginOffsetEdit)
  popup.yBox:HookScript("OnEditFocusGained", GroupPopup.BeginOffsetEdit)
  popup.xBox:HookScript("OnEditFocusLost", GroupPopup.EndOffsetEdit)
  popup.yBox:HookScript("OnEditFocusLost", GroupPopup.EndOffsetEdit)
  local sizeCard = Q.ValueCard(popup, popup, 240, cardTop, 300, "Size", {
    { label = "Width", key = "wBox", onChanged = function() GroupPopup.ApplySize(popup, "width") end },
    { label = "Height", key = "hBox", onChanged = function() GroupPopup.ApplySize(popup, "height") end },
  }, { height = cardHeight, boxWidth = 64, controlsRightInset = 88, hoverWash = true })
  Q.AddScreenSizeReadout(popup, sizeCard)
  popup.ratioBtn = Q.ToggleAt(sizeCard, "Lock ratio", 208, -80, 80, 32,
    function(checked) Q.LockSizeRatio(popup, checked) end, { hoverWash = true })

  for i = 1, #GroupPopup.pageButtons do
    local def = GroupPopup.pageButtons[i]
    local pageKey, component = def[2], def[3]
    GroupPopup.WireFocus(Q.ButtonAt(popup, def[1], 20 + (i - 1) * 176, -204, 168, 34,
      function() GroupPopup.OpenMenu2Page(popup, pageKey) end, { hoverWash = true }), mode, component)
  end

  local settingsBtn = GroupPopup.WireFocus(Q.ButtonAt(popup, "Open settings", 20, -250, 334, 36,
    function() GroupPopup.OpenMenu2Page(popup, "gf_layout") end, { variant = "primary", hoverWash = true }), mode, "layout")
  Q.SetButtonText(settingsBtn, GroupPopup.Tr("Open %s settings"):format(GroupPopup.Tr(popup._msufGFTitle)))
  Q.MenuButtonAt(popup, "Copy size to…", 366, -250, 174, 36, function()
    local entries = {}
    for _, target in ipairs(GroupPopup.copyTargets) do
      if target[1] ~= mode then entries[#entries + 1] = { key = target[1], label = target[2] } end
    end
    return entries
  end, function(entry)
    if entry.key ~= mode then GroupPopup.CopySizeTo(popup, entry.key) end
  end, { palette = Q.RefreshPalette() })

  if mode == "raid" then GroupPopup.AddRaidPreviewSlider(popup, Q) end
  local Quick = Menu2QuickPopup()
  if Quick and Quick.AddFooterControls then
    Quick.AddFooterControls(popup, { anchor = "BOTTOM", bottomGap = 12,
      onResetPosition = function() GroupPopup.ResetPosition(popup) end })
  end
end

local function BuildGFPopup(mode)
  local gf = GF()
  if not gf then return nil end

  local isRaid = (mode == "raid" or mode == "mythicraid")
  local title = (mode == "mythicraid") and "Mythic Raid Frames" or (isRaid and "Raid Frames" or "Party Frames")
  local popup = GroupPopup.QuickPopup().CreateShell("MSUF_EM2_GFPopup_" .. mode, {
    width = 560,
    height = 350,
    x = 250,
    y = 0,
    title = title,
    liveStatus = true,
    blocker = BlockConfigLocked,
    hoverSource = "group-popup",
  })
  if not popup then return nil end

  popup._msufGFMode, popup._msufGFTitle = mode, title
  popup.Sync = function() GroupPopup.Sync(popup) end
  popup.Apply = function() GroupPopup.Apply(popup) end
  GroupPopup.BuildControls(popup)

  if EM2.AttachPopupScaleGrip then
    EM2.AttachPopupScaleGrip(popup, function() return _containers[mode] end)
  end
  popup:Hide()
  return popup
end

local function ShowGFPopup(mode)
  mode = NormalizeKind(mode)
  if not mode then return end
  if not _popups[mode] then _popups[mode] = BuildGFPopup(mode) end
  local popup = _popups[mode]
  if not popup then return end
  GF_EM2_SetPreviewNudgeTarget(mode)
  popup.Sync()
  popup:Show()
  local S = Menu2Style()
  if S and S.FadeIn then S.FadeIn(popup, 0.12, 0.86, 1) end
  if EM2.State and EM2.State.SetPopupOpen then EM2.State.SetPopupOpen(true) end
  if EM2.Focus and EM2.Focus.SetPopupFocus then EM2.Focus.SetPopupFocus(KIND_TO_KEY[mode], popup) end
end

local function RefreshFocus()
  if EM2.Focus and EM2.Focus.RefreshPopupFocus then EM2.Focus.RefreshPopupFocus() end
end

local function HideGFPopup(mode, keepGroup)
  -- Forever normalizes the unsupported Mythic slot to the ordinary raid.
  mode = NormalizeKind(mode)
  if not mode or (keepGroup and KIND_TO_KEY[mode] == keepGroup) then return end
  if _popups[mode] then _popups[mode]:Hide() end
  -- Edit Mode exit cancels the pending refresh and resets the popup focus itself.
  if EM2.State and EM2.State.IsActive() then EM2.State.After(RefreshFocus, 0, RefreshFocus) end
end

SyncGFPopups = function()
  if EM2.PositionPopup then EM2.PositionPopup.Sync() end
  for _, popup in pairs(_popups) do
    if popup and popup.IsShown and popup:IsShown() and popup.Sync then
      popup.Sync()
    end
  end
end

local function RefreshGFHistoryControls()
  for _, popup in pairs(_popups) do
    if popup and popup.IsShown and popup:IsShown() and popup._refreshUndoRedo then
      popup._refreshUndoRedo()
    end
  end
end

local function GFPopupIsOpen()
  for _, popup in pairs(_popups) do
    if popup and popup.IsShown and popup:IsShown() then return true end
  end
  return false
end

local function IsPreviewShown()
  return _previewShownByEM2 == true
end

ExportPublic("MSUF_EM2_ShowGFPopup", ShowGFPopup)
ExportPublic("MSUF_EM2_HideGFPopup", HideGFPopup)
ExportPublic("MSUF_EM2_SyncGFPopups", SyncGFPopups)
ExportPublic("MSUF_EM2_RefreshGFHistoryControls", RefreshGFHistoryControls)
ExportPublic("MSUF_EM2_GFPopupIsOpen", GFPopupIsOpen)
ExportPublic("MSUF_GF_EM2_ShowPreview", ShowPreviewOnly)
ExportPublic("MSUF_GF_EM2_HidePreview", HidePreviewOnly)
ExportPublic("MSUF_GF_EM2_IsPreviewShown", IsPreviewShown)

local init = CreateFrame("Frame")
init:RegisterEvent("PLAYER_LOGIN")
init:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_LOGIN")
  C_Timer.After(0.1, function()
    RegisterGF()
    InstallStateHooks()
    InstallHUDToggle()
    InstallRuntimeObserver()
    InstallCombatHooks()
  end)
end)
