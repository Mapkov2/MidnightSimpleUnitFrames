--- MSUF_EditMode_PopupScale.lua - shared bottom-right scale grip for EM2 popups
-- Keep the selected frame visible when a size popup opens. Only a user
-- drag changes its saved position; automatic placement is local to the popup.

local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/EditMode/MSUF_EditMode_PopupScale.lua")
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local abs = math.abs
local floor = math.floor
local format = string.format
local max, min = math.max, math.min
local pairs = pairs

local MIN_SCALE = 0.75
local MAX_SCALE = 1.50
local DEFAULT_SCALE = 1.00

local scaledFrames = {}

local function ClampScale(value)
    value = tonumber(value) or DEFAULT_SCALE
    return max(MIN_SCALE, min(MAX_SCALE, value))
end

local function General(create)
    local db = MSUF_DB
    if not db then return nil end
    if create then db.general = db.general or {} end
    return db.general
end

local function ReadScale()
    local g = General(false)
    return ClampScale(g and g.editModePopupScale)
end

local function WriteScale(value)
    local g = General(true)
    if g then g.editModePopupScale = ClampScale(value) end
end

--- Per-popup saved positions (TOPLEFT offsets in the popup's own frame space).
--- Keyed by frame name so each popup reopens where the user left it.
local function PopupName(frame)
    return frame and frame.GetName and frame:GetName() or nil
end

local function ReadPopupPos(frame)
    local g = General(false)
    local name = PopupName(frame)
    local store = g and g.editModePopupPos
    local pos = name and store and store[name]
    if type(pos) == "table" then return tonumber(pos.left), tonumber(pos.top) end
    return nil, nil
end

local function WritePopupPos(frame, left, top)
    local name = PopupName(frame)
    if not (name and left and top) then return end
    local g = General(true)
    if not g then return end
    g.editModePopupPos = g.editModePopupPos or {}
    g.editModePopupPos[name] = { left = left, top = top }
end

local function CursorPositionInUIParent()
    if not (UIParent and GetCursorPosition) then return nil, nil end
    local scale = UIParent.GetEffectiveScale and (UIParent:GetEffectiveScale() or 1) or 1
    if scale <= 0 then scale = 1 end
    local x, y = GetCursorPosition()
    return (x or 0) / scale, (y or 0) / scale
end

local function FrameScaleToUIParent(frame)
    local ratio = MSUF.Geometry.ScaleRatio(frame, "popup")
    return ratio
end

local FrameRectToUIParent = MSUF.Geometry.PopupRect

-- Use the explicit shell size. Fitting the pixel-rounded rectangle can feed each
-- scale change back into OnSizeChanged.
-- Hidden shells have no placement yet. Fit to the viewport until their first layout.
local function FitScale(frame, requested)
    local w, h = frame:GetWidth(true), frame:GetHeight(true)
    local scale = requested
    if w and w > 0 then scale = min(scale, UIParent:GetWidth() / w) end
    if h and h > 0 then scale = min(scale, UIParent:GetHeight() / h) end
    if scale > 0 and frame:GetScale() ~= scale then frame:SetScale(scale) end
end

-- Keep a unit clear of clickable toolbar edges for pixel rounding.
local function ToolbarRect(region)
    if not (region and region:IsVisible()) then return end
    local l, r, t, b = MSUF.Geometry.VisibleRect(region)
    if l and r > l and t > b then return l - 1, r + 1, t + 1, b - 1 end
end

-- A popup must fit entirely on one side of each toolbar rectangle.
local function Outside(visit, left, right, top, bottom, l, r, t, b)
    if not l or l >= right or r <= left or t <= bottom or b >= top then
        visit(left, right, top, bottom)
        return
    end
    if b > bottom then visit(left, right, b, bottom) end
    if t < top then visit(left, right, top, t) end
    if l > left then visit(left, l, top, bottom) end
    if r < right then visit(r, right, top, bottom) end
end

-- Preview and release use the same placement. Sample the layout on open, reflow and
-- grip press so moving the pointer needs neither frame queries nor temporary tables.
local function CreatePlacement(frame, selection)
    local layout = scaledFrames[frame]
    local hudL, hudR, hudT, hudB
    local screenW, screenH, baseW, baseH, requested, left, top
    local l, r, t, b, rowL, rowR, rowT, rowB
    local bestScale, bestArea, bestDistance, bestX, bestY
    local x1, x2, y2, y1, scale, w, h, x, y

    local function Try(cx, cy)
        cx, cy = max(x1, min(cx, x2 - w)), min(y2, max(cy, y1 + h))
        local area = l and max(0, min(cx + w, r) - max(cx, l)) * max(0, min(cy, t) - max(cy - h, b)) or 0
        local dx, dy = cx - x, cy - y
        local distance = dx * dx + dy * dy
        if not bestScale or scale > bestScale or area < bestArea or area == bestArea and distance < bestDistance then
            bestScale, bestArea, bestDistance, bestX, bestY = scale, area, distance, cx, cy
        end
        return area
    end

    local function Room(lowX, highX, highY, lowY)
        scale = min(requested, (highX - lowX) / baseW, (highY - lowY) / baseH)
        if bestScale and scale < bestScale then return end
        x1, x2, y2, y1 = lowX, highX, highY, lowY
        w, h = baseW * scale, baseH * scale
        x = left or ((l and l + r or screenW) - w) / 2
        y = top or ((l and t + b or screenH) + h) / 2
        -- Within a usable region, keep the selected mover clear where possible.
        if Try(x, y) == 0 then return end
        local gap = 12
        Try(l - gap - w, y)
        Try(r + gap, y)
        Try(x, t + gap + h)
        Try(x, b - gap)
        if bestArea > 0 then
            Try(x1, y2)
            Try(x2 - w, y2)
            Try(x1, y1 + h)
            Try(x2 - w, y1 + h)
        end
    end

    local function ClearRow(lowX, highX, highY, lowY)
        Outside(Room, lowX, highX, highY, lowY, rowL, rowR, rowT, rowB)
    end

    function layout.Measure()
        screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
        baseW, baseH = frame:GetWidth(true), frame:GetHeight(true)
        if baseW <= 0 or baseH <= 0 or screenW <= 0 or screenH <= 0 then return end
        local target = selection and not frame._msufEM2CenterOnShow and selection(frame)
        l, r, t, b = MSUF.Geometry.VisibleRect(target ~= UIParent and target or nil)
        if l and (r <= l or t <= b) then l = nil end
        hudL, hudR, hudT, hudB = ToolbarRect(MSUF.Optional("MSUF_EM2_HUD"))
        rowL, rowR, rowT, rowB = ToolbarRect(MSUF.Optional("MSUF_EM2_HUD_Row2"))
        return baseW, baseH
    end

    function layout.Project(zoom, uiLeft, uiTop)
        if frame._msufEM2CenterOnShow then uiLeft, uiTop = nil, nil end
        if uiLeft and uiTop then
            local right, bottom = uiLeft + baseW * zoom, uiTop - baseH * zoom
            if uiLeft >= 0 and right <= screenW and bottom >= 0 and uiTop <= screenH
                and (not l or right <= l or uiLeft >= r or uiTop <= b or bottom >= t)
                and (not hudL or right <= hudL or uiLeft >= hudR or uiTop <= hudB or bottom >= hudT)
                and (not rowL or right <= rowL or uiLeft >= rowR or uiTop <= rowB or bottom >= rowT) then
                return uiLeft, uiTop, zoom
            end
        end
        left, top, requested, bestScale = uiLeft, uiTop, zoom, nil
        Outside(ClearRow, 0, screenW, screenH, 0, hudL, hudR, hudT, hudB)
        if not bestScale then Room(0, screenW, screenH, 0) end
        return bestX, bestY, bestScale
    end

    return function()
        if not layout.Measure() then return end
        local zoom = ReadScale()
        local centered, drag = frame._msufEM2CenterOnShow, frame._msufEM2ScaleDrag
        local uiLeft, uiTop
        if drag then
            uiLeft, uiTop = drag.uiLeft, drag.uiTop
            drag.lastX, drag.lastY = nil, nil
            drag.baseW, drag.baseH = baseW, baseH
        elseif not centered then
            uiLeft, uiTop = ReadPopupPos(frame)
            if uiLeft and uiTop then
                uiLeft, uiTop = uiLeft * zoom, uiTop * zoom
            else
                local currentLeft, _, currentTop = FrameRectToUIParent(frame)
                uiLeft, uiTop = currentLeft, currentTop
            end
        end
        local px, py, fitted = layout.Project(zoom, uiLeft, uiTop)
        if frame:GetScale() ~= fitted then frame:SetScale(fitted) end
        local actual = FrameScaleToUIParent(frame)
        local anchor, relative, dx, dy = "TOPLEFT", "BOTTOMLEFT", px / actual, py / actual
        if centered and px == (screenW - baseW * fitted) / 2 and py == (screenH + baseH * fitted) / 2 then
            anchor, relative, dx, dy = "CENTER", "CENTER", 0, 0
        end
        local point, parent, rel, offX, offY = frame:GetPoint(1)
        if point ~= anchor or parent ~= UIParent or rel ~= relative or offX ~= dx or offY ~= dy then
            frame:ClearAllPoints()
            frame:SetPoint(anchor, UIParent, relative, dx, dy)
        end
        return l ~= nil
    end
end

local function ApplyProxyPriority(proxy, owner)
    if not proxy then return end
    local strata = owner and owner.GetFrameStrata and owner:GetFrameStrata() or "DIALOG"
    local level = owner and owner.GetFrameLevel and owner:GetFrameLevel() or 200
    if proxy.SetFrameStrata then proxy:SetFrameStrata(strata) end
    if proxy.SetFrameLevel then proxy:SetFrameLevel(level + 80) end
    if proxy.SetToplevel then proxy:SetToplevel(false) end
end

local function EnsureScaleProxy(frame)
    if frame._msufEM2ScaleProxy then return frame._msufEM2ScaleProxy end
    local proxy = PixelLayoutRegion(CreateFrame("Frame", nil, UIParent), true)
    proxy:Hide()

    local fill = PixelLayoutRegion(proxy:CreateTexture(nil, "BACKGROUND"))
    fill:SetAllPoints()
    fill:SetColorTexture(0.02, 0.06, 0.09, 0.18)
    proxy.fill = fill

    --- A two-pixel accent edge from one proxy corner to another.
    local function Edge(fromCorner, toCorner, width, height)
        local tex = PixelLayoutRegion(proxy:CreateTexture(nil, "BORDER"))
        tex:SetColorTexture(0.00, 0.72, 1.00, 0.72)
        tex:SetPoint(fromCorner, proxy, fromCorner, 0, 0)
        tex:SetPoint(toCorner, proxy, toCorner, 0, 0)
        if width then tex:SetWidth(width) end
        if height then tex:SetHeight(height) end
        return tex
    end
    Edge("TOPLEFT", "TOPRIGHT", nil, 2)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    Edge("TOPLEFT", "BOTTOMLEFT", 2, nil)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil)

    local label = PixelLayoutRegion(proxy:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    local ui = MSUF.UI
    if ui and ui.ApplyFontSize then ui.ApplyFontSize(label, "caption") end
    label:SetPoint("BOTTOMRIGHT", proxy, "TOPRIGHT", 0, 4)
    label:SetJustifyH("RIGHT")
    if label.SetTextColor then label:SetTextColor(0.22, 0.78, 0.94, 1) end
    proxy.sizeLabel = label

    frame._msufEM2ScaleProxy = proxy
    return proxy
end

local function ShowScaleProxy(frame, state, scale)
    local proxy = frame._msufEM2ScaleProxy
    local left, top, fitted = scaledFrames[frame].Project(scale, state.uiLeft, state.uiTop)
    local visualW, visualH = state.baseW * fitted, state.baseH * fitted
    proxy:ClearAllPoints()
    proxy:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    proxy:SetSize(visualW, visualH)
    if proxy.sizeLabel then
        proxy.sizeLabel:SetText(format("%d%%  %d x %d", floor(scale * 100 + 0.5), floor(visualW + 0.5), floor(visualH + 0.5)))
    end
    proxy:Show()
end

local function HideScaleProxy(frame)
    local proxy = frame and frame._msufEM2ScaleProxy
    if proxy then
        proxy:SetScript("OnUpdate", nil)
        proxy:Hide()
    end
end

function EM2.RefitPopups(scale)
    for frame, layout in pairs(scaledFrames) do
        if frame:IsShown() then layout.Refit()
        elseif scale then FitScale(frame, scale) end
    end
end

function EM2.GetPopupScale()
    return ReadScale()
end

function EM2.SetPopupScale(scale)
    scale = ClampScale(scale)
    local oldScale = ReadScale()
    if oldScale > 0 and scale ~= oldScale then
        local g = General(true)
        local positions = g and g.editModePopupPos
        if type(positions) == "table" then
            local factor = oldScale / scale
            for _, position in pairs(positions) do
                if type(position) == "table" then
                    local left, top = tonumber(position.left), tonumber(position.top)
                    if left then position.left = left * factor end
                    if top then position.top = top * factor end
                end
            end
        end
    end
    WriteScale(scale)
    EM2.RefitPopups(scale)
    return scale
end

local function AttachPopupPlacement(frame, selection, finish)
    local Place = CreatePlacement(frame, selection)
    local refitting
    local function Refit()
        if refitting or not frame:IsShown() then return end
        refitting = true
        local placed = Place()
        refitting = nil
        return placed
    end
    scaledFrames[frame].Refit = Refit
    frame:HookScript("OnSizeChanged", Refit)
    frame:HookScript("OnDragStop", function()
        if frame._msufEM2CenterOnShow then return end
        local left, _, top = FrameRectToUIParent(frame)
        if left and top then
            local requested = ReadScale()
            WritePopupPos(frame, left / requested, top / requested)
            Refit()
        end
    end)
    frame:HookScript("OnShow", function()
        -- A mover not yet laid out on the first show can have bounds next frame.
        if not Refit() and selection and not frame._msufEM2CenterOnShow then C_Timer.After(0, Refit) end
    end)
    frame:HookScript("OnHide", function() finish(false) end)
end

function EM2.AttachPopupScaleGrip(frame, selection)
    if not (frame and frame.CreateTexture and frame.SetScale) or frame._msufEM2ScaleGrip then return frame end

    scaledFrames[frame] = {}
    FitScale(frame, ReadScale())

    local grip = PixelLayoutRegion(CreateFrame("Button", nil, frame))
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
    if frame.GetFrameLevel and grip.SetFrameLevel then grip:SetFrameLevel((frame:GetFrameLevel() or 0) + 30) end
    if grip.RegisterForClicks then grip:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp") end
    PixelLayoutRegion(grip, "SetNormalTexture", "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    PixelLayoutRegion(grip, "SetHighlightTexture", "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    PixelLayoutRegion(grip, "SetPushedTexture", "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnEnter", function(self)
        if not (GameTooltip and not GameTooltip:IsForbidden()) then return end
        local own = EM2.HUDDock and EM2.HUDDock.OwnTooltip
        if own then own(self, "ANCHOR_TOP", 0, 6) else GameTooltip:SetOwner(self, "ANCHOR_TOP", 0, 6) end
        local L = MSUF.L
        local function Tr(s) return (L and L[s]) or s end
        GameTooltip:SetText(Tr("Resize popups"), 1, 1, 1)
        GameTooltip:AddLine(Tr("Drag to resize Edit Mode popups. Right-click resets to 100%."), 0.72, 0.78, 0.90, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function()
        if GameTooltip and not GameTooltip:IsForbidden() then GameTooltip:Hide() end
    end)

    local finish
    local function update()
        local state = frame._msufEM2ScaleDrag
        if not state then return end
        if not frame._msufEM2FinishingScale and IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            if finish then finish(true) end
            return
        end
        local x, y = CursorPositionInUIParent()
        if not x then return end
        if x == state.lastX and y == state.lastY then return end
        local firstSample = state.lastX == nil
        state.lastX, state.lastY = x, y
        local dw, dh = (x - state.cursorX) / state.baseW, (state.cursorY - y) / state.baseH
        local delta = abs(dw) >= abs(dh) and dw or dh
        -- Enlarging a fitted popup must never lower its preferred zoom.
        local nextScale = ClampScale(state.startScale + delta)
        if delta == 0 or delta > 0 and nextScale <= state.preferred then nextScale = state.preferred end
        local pending = nextScale ~= state.preferred and nextScale or nil
        if not firstSample and pending == state.pending then return end
        state.pending = pending
        ShowScaleProxy(frame, state, nextScale)
    end

    local function begin(button)
        if button == "RightButton" then
            EM2.SetPopupScale(DEFAULT_SCALE)
            return
        end
        if button ~= "LeftButton" then return end
        local x, y = CursorPositionInUIParent()
        if not x then return end
        local uiLeft, _, uiTop = FrameRectToUIParent(frame)
        if not (uiLeft and uiTop) then return end
        local baseW, baseH = scaledFrames[frame].Measure()
        if not baseW then return end
        ApplyProxyPriority(EnsureScaleProxy(frame), frame)
        frame._msufEM2ScaleDrag = {
            cursorX = x,
            cursorY = y,
            startScale = frame:GetScale(),
            preferred = ReadScale(),
            baseW = baseW,
            baseH = baseH,
            uiLeft = uiLeft,
            uiTop = uiTop,
        }
        MSUF.EditModeKinds.Attach("subframe", grip, update)
        update()
    end

    finish = function(apply)
        local state = frame._msufEM2ScaleDrag
        frame._msufEM2FinishingScale = true
        if apply and state then update() end
        MSUF.EditModeKinds.Detach(grip)
        HideScaleProxy(frame)
        if apply and state and state.pending then EM2.SetPopupScale(state.pending) end
        frame._msufEM2ScaleDrag = nil
        frame._msufEM2FinishingScale = nil
    end

    grip:SetScript("OnMouseDown", function(_, button) begin(button) end)
    grip:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then return end
        finish(true)
    end)
    grip:SetScript("OnHide", function() finish(false) end)
    if MSUF.MenuSkin and MSUF.MenuSkin.TrackWindowGrip then MSUF.MenuSkin.TrackWindowGrip(grip) end

    AttachPopupPlacement(frame, selection, finish)
    frame._msufEM2ScaleGrip = grip
    return frame
end
