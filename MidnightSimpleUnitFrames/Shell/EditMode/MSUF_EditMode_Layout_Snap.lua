--- EditMode/MSUF_EditMode_Layout_Snap.lua - Edit Mode snapping and alignment guides
--- Full 9+9 edge-pair snap: for each axis, 3 edges (min, center, max) against
--- 3 edges on the target = 9 pairs. Snaps independently per axis and shows
--- 1px guide lines at snap points.

local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/EditMode/MSUF_EditMode_Layout_Snap.lua")
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local floor = math.floor
local max   = math.max
local min   = math.min
local abs   = math.abs
local ThemeColor = (EM2.Util or {}).ThemeColor

local Snap = {}
EM2.Snap = Snap

local enabled = false
local THRESH  = 8

--- Snap persists per profile via general.editModeSnapEnabled; the session
--- local only covers reads before SavedVariables exist.
local SnapGeneral = MSUF.Require("MSUF_GetGeneralDB", "Shell/EditMode/MSUF_EditMode_Layout_Snap.lua")

function Snap.IsEnabled()
    local g = SnapGeneral()
    if g and g.editModeSnapEnabled ~= nil then return g.editModeSnapEnabled == true end
    return enabled
end
function Snap.SetEnabled(v)
    enabled = v and true or false
    if not enabled then Snap.ClearBlockedGuides(true, true) end
    local g = SnapGeneral()
    if g then g.editModeSnapEnabled = enabled end
end
function Snap.GetThreshold() return THRESH end
function Snap.SetThreshold(v) THRESH = max(2, min(20, tonumber(v) or 8)) end

--- --- Guide line pool ---
local guidePool = {}
local activeGuides = {}
local fadingGuides = {}
local guideParent
local guideFadeFrame

--- Snap.Apply runs every drag frame: the guide colour reuses one fallback
--- table and the edge lists below are scratch arrays refilled per call.
local guideAccentFallback = { 1.00, 0.82, 0.00, 1 }
local LegacyTheme = MSUF.Optional("MSUF_THEME")
local snapDragX, snapDragY, snapTargetX, snapTargetY = {}, {}, {}, {}

local function GuideAccent()
    local legacy = LegacyTheme
    guideAccentFallback[1] = legacy and legacy.titleR or 1.00
    guideAccentFallback[2] = legacy and legacy.titleG or 0.82
    guideAccentFallback[3] = legacy and legacy.titleB or 0.00
    return ThemeColor("accent", guideAccentFallback)
end

local function GetGuide(axis)
    if not guideParent then
        guideParent = PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_SnapGuides", UIParent))
        guideParent:SetAllPoints(UIParent)
        guideParent:SetFrameStrata("FULLSCREEN")
        guideParent:SetFrameLevel(512)
    end
    local g = table.remove(guidePool)
    if not g then
        g = PixelLayoutRegion(guideParent:CreateTexture(nil, "OVERLAY"))
    end
    local accent = GuideAccent()
    g:SetColorTexture(accent[1], accent[2], accent[3], 0.72)
    g:SetAlpha(1)
    g._msufGuideFade = nil
    g:Show()
    activeGuides[axis] = g
    return g
end

local function StartGuideFade()
    if guideFadeFrame then
        guideFadeFrame:Show()
        return
    end
    guideFadeFrame = PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_SnapGuideFade", UIParent))
    guideFadeFrame:SetScript("OnUpdate", function(self, elapsed)
        local alive = false
        for i = #fadingGuides, 1, -1 do
            local g = fadingGuides[i]
            if not g then
                table.remove(fadingGuides, i)
            else
                g._msufGuideFade = (g._msufGuideFade or 0.12) - (elapsed or 0)
                local a = max(0, min(1, g._msufGuideFade / 0.12))
                g:SetAlpha(a)
                if a <= 0 then
                    g:Hide()
                    g:ClearAllPoints()
                    g:SetAlpha(1)
                    g._msufGuideFade = nil
                    guidePool[#guidePool + 1] = g
                    table.remove(fadingGuides, i)
                else
                    alive = true
                end
            end
        end
        if not alive then self:Hide() end
    end)
end

local function ReleaseGuide(g, fade)
    if not g then return end
    g.position, g.span = nil, nil
    if g.target then
        g.marker:Hide()
        g.marker:ClearAllPoints()
        g.target, g.edge = nil, nil
    end
    if fade then
        g._msufGuideFade = 0.12
        fadingGuides[#fadingGuides + 1] = g
        StartGuideFade()
    else
        g:Hide()
        g:ClearAllPoints()
        g:SetAlpha(1)
        g._msufGuideFade = nil
        guidePool[#guidePool + 1] = g
    end
end

local function ClearActiveGuides(fade)
    for i = 1, 2 do
        local g = activeGuides[i]
        ReleaseGuide(g, fade == true)
        activeGuides[i] = nil
    end
end

--- --- Distance to the next element ---
--- A drag measures everything that stands still once (BeginGaps); each move
--- then compares plain numbers and draws the nearest gap per direction.
local gapLeft, gapRight, gapBottom, gapTop, gapCount = {}, {}, {}, {}, 0
local dragLeft, dragRight, dragBottom, dragTop
local gapDX, gapDY
local gapAcross, gapDown
local riderKeys = {}

local function HideGaps()
    gapCount, gapDX, gapDY = 0, nil, nil
    for key in pairs(riderKeys) do riderKeys[key] = nil end
    if gapAcross then
        gapAcross:Hide()
        gapDown:Hide()
    end
end

--- Also forgets what rides along, so a drag calls it after its last Snap.Apply.
function Snap.HideGuides(immediate)
    HideGaps()
    ClearActiveGuides(immediate ~= true)
    if immediate then
        for i = #fadingGuides, 1, -1 do
            local guide = fadingGuides[i]
            fadingGuides[i] = nil
            ReleaseGuide(guide, false)
        end
        if guideFadeFrame then guideFadeFrame:Hide() end
    end
end

-- Each axis has its own winner. Attach a short gold stroke to its exact
-- edge (or centre) without measuring the target a second time.
local verticalStart = { "TOPLEFT", "TOP", "TOPRIGHT" }
local verticalEnd = { "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
local horizontalStart = { "BOTTOMLEFT", "LEFT", "TOPLEFT" }
local horizontalEnd = { "BOTTOMRIGHT", "RIGHT", "TOPRIGHT" }

local function UpdateGuide(axis, position, span, target, edge)
    local g = activeGuides[axis]
    if not position then
        if g then
            ReleaseGuide(g, false)
            activeGuides[axis] = nil
        end
        return
    end
    if not g then g = GetGuide(axis) end
    local vertical = axis == 1
    if g.position ~= position or g.span ~= span then
        g.position, g.span = position, span
        g:ClearAllPoints()
        g:SetSize(vertical and 1 or span, vertical and span or 1)
        g:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", vertical and position or 0, vertical and 0 or position)
    end
    if g.target == target and g.edge == edge then return end
    g.target, g.edge = target, edge
    local marker = g.marker
    if not marker then
        marker = PixelLayoutRegion(guideParent:CreateTexture(nil, "OVERLAY", nil, 1))
        marker:SetColorTexture(1, 0.79, 0.27, 1)
        g.marker = marker
    end
    marker:ClearAllPoints()
    if not target then
        marker:Hide()
        return
    end
    if vertical then
        marker:SetWidth(3)
        marker:SetPoint("TOP", target, verticalStart[edge])
        marker:SetPoint("BOTTOM", target, verticalEnd[edge])
    else
        marker:SetHeight(3)
        marker:SetPoint("LEFT", target, horizontalStart[edge])
        marker:SetPoint("RIGHT", target, horizontalEnd[edge])
    end
    marker:Show()
end

-- A screen boundary can stop one axis while the other remains aligned.
function Snap.ClearBlockedGuides(blockedX, blockedY)
    if blockedX and activeGuides[1] then UpdateGuide(1) end
    if blockedY and activeGuides[2] then UpdateGuide(2) end
end

local GetFrameEdgesUI = MSUF.Geometry.Edges
--- The drag ticker measures movers with the same edges.
Snap.GetFrameEdgesUI = GetFrameEdgesUI

--- A frame moves with the regions its points are set relative to; its parent
--- alone does not move it. Suite also places bars at a frame's measured edges.
local function RidesOn(region, target, depth)
    if depth > 10 or not region then return false end
    local forbidden = region.IsForbidden and region:IsForbidden()
    if issecretvalue and issecretvalue(forbidden) or forbidden == true then return false end
    if not MSUF.UF.Factory.AnchorRegionReadable(region) then return false end
    if not region.GetNumPoints then return false end
    local followed = region._msufFollows
    if not (issecretvalue and issecretvalue(followed)) and type(followed) == "table"
        and (followed == target or RidesOn(followed, target, depth + 1)) then return true end
    local count = region:GetNumPoints()
    if issecretvalue and issecretvalue(count) then return false end
    for i = 1, count do
        local _, relativeTo = region:GetPoint(i)
        if issecretvalue and issecretvalue(relativeTo) then return false end
        if relativeTo == target or (relativeTo and RidesOn(relativeTo, target, depth + 1)) then return true end
    end
    return false
end
Snap.RidesOn = RidesOn

--- A thin resource bar's mover is taller than the bar it stands for.
local function GapRegion(cfg, mover, frame)
    return cfg and cfg.popupType == "resource" and frame or mover
end

local function AddGapRect(region)
    local left, _, right, bottom, _, top = GetFrameEdgesUI(region)
    if not left then return end
    gapCount = gapCount + 1
    gapLeft[gapCount], gapRight[gapCount], gapBottom[gapCount], gapTop[gapCount] = left, right, bottom, top
end

--- Boss 2-5 and the other arena frames are not anchored to the first one.
local function RidesOnDrag(frame, item)
    if RidesOn(frame, item.bar, 1) then return true end
    -- Castbars can drag a preview while followers track the real bar.
    if item.liveBar and RidesOn(frame, item.liveBar, 1) then return true end
    local family = item.isBossLayout and "boss" or item.isArenaLayout and "arena"
    for i = 2, family and 5 or 0 do
        local other = MSUF.UF.frames[family .. i]
        if other and RidesOn(frame, other, 1) then return true end
    end
    return false
end

Snap.RidesOnDrag = RidesOnDrag

local function MovesWith(d, key, frame)
    local members = d.members
    if key == d.key or frame == d.bar or members and members.keys[key] or RidesOnDrag(frame, d) then return true end
    for i = 2, members and #members or 0 do
        if RidesOnDrag(frame, members[i]) then return true end
    end
    return false
end

--- Once per drag, before its first move. d: mover, bar (the element itself),
--- key, and for an element cfg and members (what else moves).
function Snap.BeginGaps(d)
    HideGaps()
    local left, _, right, bottom, _, top = GetFrameEdgesUI(GapRegion(d.cfg, d.mover, d.bar))
    if not left then return end
    -- Boss 2-5 and the other arena frames move with the first one.
    -- Hollow movers already describe the whole grid. Their input strips
    -- are not visible neighbours or additional layout rectangles.
    local regions = not d.mover._msufOutlineOnly and d.mover._msufSupplementalRegions
    for i = 1, regions and #regions or 0 do
        local region = regions[i]
        local l, _, r, b, _, t = GetFrameEdgesUI(region)
        if l and region:IsShown() then
            left, right, bottom, top = min(left, l), max(right, r), min(bottom, b), max(top, t)
        end
    end
    dragLeft, dragRight, dragBottom, dragTop = left, right, bottom, top
    for key, mover in pairs(EM2.Movers.All()) do
        local cfg = mover:IsShown() and EM2.Registry.Get(key)
        local frame = cfg and cfg.getFrame and cfg.getFrame()
        if frame then
            if MovesWith(d, key, frame) then
                riderKeys[key] = true
            else
                AddGapRect(GapRegion(cfg, mover, frame))
                local extras = not mover._msufOutlineOnly and mover._msufSupplementalRegions
                for i = 1, extras and #extras or 0 do
                    local region = extras[i]
                    if region:IsShown() then AddGapRect(region) end
                end
            end
        end
    end
    local auras = EM2.Movers.GetAuraGroupAdapter()
    if auras then
        auras.Each(function(key, group)
            if group:IsShown() and not MovesWith(d, key, group) then AddGapRect(group) end
        end)
    end
end

--- A thin line with its length: beside it (down) or above it (across).
local function CreateGap(point, relativePoint, x, y)
    local gap = PixelLayoutRegion(CreateFrame("Frame", nil, UIParent))
    gap:SetFrameStrata("FULLSCREEN")
    gap:SetFrameLevel(1100)
    local line = PixelLayoutRegion(gap:CreateTexture(nil, "ARTWORK"))
    line:SetAllPoints()
    line:SetColorTexture(1, 1, 1, 0.90)
    local label = EM2.HUDKit.MakeFS(gap, "caption", 1, 1, 1, 1)
    label:SetPoint(point, gap, relativePoint, x, y)
    local plate = PixelLayoutRegion(gap:CreateTexture(nil, "BACKGROUND"))
    plate:SetPoint("TOPLEFT", label, "TOPLEFT", -4, 2)
    plate:SetPoint("BOTTOMRIGHT", label, "BOTTOMRIGHT", 4, -2)
    plate:SetColorTexture(0.025, 0.035, 0.045, 0.85)
    gap._gapLabel = label
    return gap
end

local function PaintGap(gap, size, x, y, width, height)
    if not size then
        gap:Hide()
        return
    end
    size = floor(size + 0.5)
    if gap._gapSize ~= size then
        gap._gapSize = size
        gap._gapLabel:SetFormattedText("%d px", size)
    end
    gap:ClearAllPoints()
    gap:SetSize(max(1, width), max(1, height))
    gap:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    gap:Show()
end

--- Free space between two spans; nil where they overlap. Half a pixel of
--- rounding still counts as touching.
local function Between(low, high, otherLow, otherHigh)
    if otherLow - high > -0.5 then return max(0, otherLow - high), high end
    if low - otherHigh > -0.5 then return max(0, low - otherHigh), otherHigh end
end

--- dx, dy: how far the dragged element is from where BeginGaps measured it.
function Snap.ShowGaps(dx, dy)
    if gapCount == 0 or dx == gapDX and dy == gapDY then return end
    gapDX, gapDY = dx, dy
    local left, right, bottom, top = dragLeft + dx, dragRight + dx, dragBottom + dy, dragTop + dy
    local across, acrossX, acrossY, down, downX, downY
    for i = 1, gapCount do
        local l, r, b, t = gapLeft[i], gapRight[i], gapBottom[i], gapTop[i]
        local low, high = max(bottom, b), min(top, t)
        if high - low > 0.5 then
            local size, from = Between(left, right, l, r)
            if size and (not across or size < across) then across, acrossX, acrossY = size, from, (low + high) / 2 end
        end
        low, high = max(left, l), min(right, r)
        if high - low > 0.5 then
            local size, from = Between(bottom, top, b, t)
            -- Near the right end: the X/Y readout sits under the middle.
            if size and (not down or size < down) then down, downX, downY = size, max((low + high) / 2, high - 8), from end
        end
    end
    if not gapAcross then
        gapAcross = CreateGap("BOTTOM", "TOP", 0, 5)
        gapDown = CreateGap("LEFT", "RIGHT", 7, 0)
    end
    PaintGap(gapAcross, across, acrossX, acrossY, across or 0, 1)
    PaintGap(gapDown, down, downX, downY, 1, down or 0)
end

--- --- Core snap logic ---
--- cx, cy = center of dragged mover (screen space)
--- hw, hh = half width/height of dragged mover
--- dragKey = registry key of dragged element (excluded from targets)
--- moving = optional set of keys that move with it (excluded too)
function Snap.Apply(cx, cy, hw, hh, dragKey, moving)
    if not Snap.IsEnabled() then return cx, cy end

    local movers = EM2.Movers and EM2.Movers.All()
    if not movers then return cx, cy end

    --- Dragged mover edges
    local dL = cx - hw
    local dR = cx + hw
    local dB = cy - hh
    local dT = cy + hh
    local dCX = cx
    local dCY = cy

    local bestDX, bestDistX = nil, THRESH + 1
    local bestDY, bestDistY = nil, THRESH + 1
    local snapEdgeX, snapEdgeY
    local targetX, targetY, edgeX, edgeY

    --- Also snap to screen center
    local uiW = UIParent:GetWidth() or 1
    local uiH = UIParent:GetHeight() or 1
    local screenCX = uiW * 0.5
    local screenCY = uiH * 0.5

    --- Check screen center
    local dxEdges, dyEdges = snapDragX, snapDragY
    dxEdges[1], dxEdges[2], dxEdges[3] = dL, dCX, dR
    dyEdges[1], dyEdges[2], dyEdges[3] = dB, dCY, dT
    for _, de in ipairs(dxEdges) do
        local d = abs(de - screenCX)
        if d < bestDistX then
            bestDistX = d
            bestDX = screenCX - de
            snapEdgeX = screenCX
        end
    end
    for _, de in ipairs(dyEdges) do
        local d = abs(de - screenCY)
        if d < bestDistY then
            bestDistY = d
            bestDY = screenCY - de
            snapEdgeY = screenCY
        end
    end

    --- Check all other movers
    for key, mover in pairs(movers) do
        if key ~= dragKey and not (moving and moving[key]) and not riderKeys[key] and mover:IsShown() then
            local tL, tCX, tR, tB, tCY, tT = GetFrameEdgesUI(mover)

            --- 3?3 X edge pairs
            if tL then
                local targetXEdges, targetYEdges = snapTargetX, snapTargetY
                targetXEdges[1], targetXEdges[2], targetXEdges[3] = tL, tCX, tR
                targetYEdges[1], targetYEdges[2], targetYEdges[3] = tB, tCY, tT
                for _, de in ipairs(dxEdges) do
                    for j, te in ipairs(targetXEdges) do
                        local d = abs(de - te)
                        if d < bestDistX then
                            bestDistX = d
                            bestDX = te - de
                            snapEdgeX = te
                            targetX, edgeX = mover, j
                        end
                    end
                end

                --- 3?3 Y edge pairs
                for _, de in ipairs(dyEdges) do
                    for j, te in ipairs(targetYEdges) do
                        local d = abs(de - te)
                        if d < bestDistY then
                            bestDistY = d
                            bestDY = te - de
                            snapEdgeY = te
                            targetY, edgeY = mover, j
                        end
                    end
                end
            end
        end
    end

    if not bestDX and not bestDY then
        if activeGuides[1] or activeGuides[2] then ClearActiveGuides(false) end
        return cx, cy
    end
    if bestDistX > THRESH then bestDX, snapEdgeX = nil, nil end
    if bestDistY > THRESH then bestDY, snapEdgeY = nil, nil end
    UpdateGuide(1, snapEdgeX and max(0, min(uiW, floor(snapEdgeX + 0.5))), uiH, targetX, edgeX)
    UpdateGuide(2, snapEdgeY and max(0, min(uiH, floor(snapEdgeY + 0.5))), uiW, targetY, edgeY)
    return cx + (bestDX or 0), cy + (bestDY or 0)
end
