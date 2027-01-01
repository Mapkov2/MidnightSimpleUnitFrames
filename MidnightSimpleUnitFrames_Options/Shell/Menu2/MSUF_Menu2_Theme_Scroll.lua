local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme
local FILE = "Shell/Menu2/MSUF_Menu2_Theme_Scroll.lua"
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local canaccessvalue = type(canaccessvalue) == "function" and canaccessvalue
local issecretvalue = type(issecretvalue) == "function" and issecretvalue
local ApplyTextureGradient = T.ApplyTextureGradient
local SetTextureColorCached = T._Surface.SetTextureColorCached

local function AccessibleNumber(value, fallback)
    if (canaccessvalue and canaccessvalue(value) ~= true) or (issecretvalue and issecretvalue(value) == true) then
        return tonumber(fallback) or 0
    end
    return tonumber(value) or tonumber(fallback) or 0
end
M.AccessibleNumber = AccessibleNumber
local function PixelBarTexture(texture)
    if not texture then return texture end
    texture:SetTexture("Interface\\Buttons\\WHITE8X8")
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(true) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return texture
end
-- Styled ScrollFrame machinery. Each helper takes the ScrollFrame; the bar, its
-- parts and the original SetVerticalScroll hang off the frame (scroll._msuf2ScrollBar,
-- bar._msuf2Track/_msuf2TrackEdge/_msuf2Thumb, scroll._msuf2RawSetVerticalScroll).
local Scroll = { SPEED = 14, MAX_ELAPSED = 0.050, EPSILON = 0.45 }
local function ClampNumber(value, maxValue)
    if value < 0 then return 0 end
    if value > maxValue then return maxValue end
    return value
end
function Scroll.Clamp(value, maxValue)
    return ClampNumber(AccessibleNumber(value, 0), AccessibleNumber(maxValue, 0))
end
function Scroll.CurrentMax(scroll)
    local maxScroll = scroll._msuf2MaxScroll
    if maxScroll == nil then
        local child = scroll.GetScrollChild and scroll:GetScrollChild()
        local childH = (child and child.GetHeight and child:GetHeight()) or 0
        local frameH = (scroll.GetHeight and scroll:GetHeight()) or 0
        maxScroll = math.max(0, childH - frameH)
    end
    return maxScroll
end
-- ApplyTextureGradient reads all eight channels before it calls a texture method.
-- Reuse the two input arrays even when a hover or a theme edit changes the colors.
local from, to = {}, {}
local function Gradient(texture, alpha, r1, g1, b1, r2, g2, b2)
    from[1], from[2], from[3], from[4] = r1, g1, b1, alpha
    to[1], to[2], to[3], to[4] = r2, g2, b2, alpha
    ApplyTextureGradient(texture, "VERTICAL", from, to, true)
end
function Scroll.PaintTrack(track, alpha)
    local surface, shadow = T.colors.coreSurface, T.colors.coreShadow
    Gradient(track, alpha, surface[1], surface[2], surface[3], shadow[1], shadow[2], shadow[3])
end
function Scroll.PaintBar(bar, hover)
    local alpha = (bar.IsShown and bar:IsShown()) and 1 or 0
    Scroll.PaintTrack(bar._msuf2Track, (hover and 0.98 or 0.82) * alpha)
    local soft = T.colors.borderSoft
    SetTextureColorCached(bar._msuf2TrackEdge, soft[1], soft[2], soft[3], (hover and 0.62 or 0.38) * alpha)
    local thumb = bar._msuf2Thumb
    if thumb.SetColorTexture then
        local c = hover and bar._msuf2ThumbHover or bar._msuf2ThumbBase
        local a = (hover and 0.90 or 0.68) * alpha
        Gradient(thumb, a,
            math.min(c[1] * 1.22, 1), math.min(c[2] * 1.18, 1), math.min(c[3] * 1.12, 1),
            c[1] * 0.72, c[2] * 0.78, c[3] * 0.86)
    end
end
-- Both callers supply a clamped, accessible offset and a nonnegative range.
function Scroll.UpdateThumb(bar, offset, maxScroll)
    local thumb = bar._msuf2Thumb
    local y = 0
    if offset > 0 and maxScroll > 0 then
        local barH = (bar.GetHeight and bar:GetHeight()) or 0
        local thumbH = (thumb.GetHeight and thumb:GetHeight()) or 0
        y = -(offset / maxScroll) * math.max(0, barH - thumbH)
    end
    if thumb._msuf2LastY ~= y then
        thumb._msuf2LastY = y
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", bar, "TOP", 0, y)
    end
end
function Scroll.SetRaw(scroll, offset, current, maxScroll)
    local bar = scroll._msuf2ScrollBar
    local rawSet = scroll._msuf2RawSetVerticalScroll
    if maxScroll == nil then maxScroll = Scroll.CurrentMax(scroll) end
    maxScroll = math.max(0, AccessibleNumber(maxScroll, 0))
    offset = ClampNumber(AccessibleNumber(offset, 0), maxScroll)
    if current == nil and scroll.GetVerticalScroll then current = scroll:GetVerticalScroll() end
    current = AccessibleNumber(current, 0)
    if rawSet and math.abs(offset - current) > 0.01 then rawSet(scroll, offset) end
    bar._msuf2LastScrollValue = offset
    Scroll.UpdateThumb(bar, offset, maxScroll)
    return offset
end
function Scroll.StopSmooth(scroll)
    scroll._msuf2SmoothScrollTarget = nil
    local driver = scroll._msuf2SmoothScrollDriver
    if driver then driver:Hide() end
end
function Scroll.SmoothOnUpdate(driver, elapsed)
    local scroll = driver._msuf2ScrollOwner
    local target = scroll._msuf2SmoothScrollTarget
    if target == nil then
        Scroll.StopSmooth(scroll)
        return
    end
    local maxScroll = Scroll.CurrentMax(scroll)
    target = Scroll.Clamp(target, maxScroll)
    scroll._msuf2SmoothScrollTarget = target
    local current = AccessibleNumber(scroll.GetVerticalScroll and scroll:GetVerticalScroll(), 0)
    local delta = target - current
    if (T.ReducedMotionEnabled(true)) or math.abs(delta) <= Scroll.EPSILON then
        Scroll.SetRaw(scroll, target, current, maxScroll)
        Scroll.StopSmooth(scroll)
        return
    end
    elapsed = tonumber(elapsed) or 0
    if elapsed > Scroll.MAX_ELAPSED then elapsed = Scroll.MAX_ELAPSED end
    local blend = math.min(1, elapsed * Scroll.SPEED)
    if blend <= 0 then return end
    Scroll.SetRaw(scroll, current + delta * blend, current, maxScroll)
end
function Scroll.EnsureDriver(scroll)
    local driver = scroll._msuf2SmoothScrollDriver
    if driver then return driver end
    driver = PixelLayoutLeaf(CreateFrame("Frame", nil, scroll))
    driver:Hide()
    driver._msuf2ScrollOwner = scroll
    driver:SetScript("OnUpdate", Scroll.SmoothOnUpdate)
    scroll._msuf2SmoothScrollDriver = driver
    return driver
end
function Scroll.SmoothTo(scroll, offset)
    local maxScroll = Scroll.CurrentMax(scroll)
    local target = Scroll.Clamp(offset, maxScroll)
    if T.ReducedMotionEnabled(true) then
        Scroll.SetRaw(scroll, target, nil, maxScroll)
        Scroll.StopSmooth(scroll)
        return
    end
    local current = AccessibleNumber(scroll.GetVerticalScroll and scroll:GetVerticalScroll(), 0)
    if math.abs(target - current) <= Scroll.EPSILON then
        Scroll.SetRaw(scroll, target, current, maxScroll)
        Scroll.StopSmooth(scroll)
        return
    end
    scroll._msuf2SmoothScrollTarget = target
    Scroll.EnsureDriver(scroll):Show()
end
function Scroll.Refresh(scroll)
    local bar = scroll._msuf2ScrollBar
    local thumb = bar._msuf2Thumb
    local rawSet = scroll._msuf2RawSetVerticalScroll
    if scroll.IsShown and not scroll:IsShown() then
        Scroll.StopSmooth(scroll)
        if bar.Hide and bar:IsShown() then bar:Hide() end
        return
    end
    local child = scroll.GetScrollChild and scroll:GetScrollChild()
    local childH = (child and child.GetHeight and child:GetHeight()) or 0
    local frameH = (scroll.GetHeight and scroll:GetHeight()) or 0
    local maxScroll = math.max(0, childH - frameH)
    scroll._msuf2MaxScroll = maxScroll
    if scroll._msuf2SmoothScrollTarget ~= nil then scroll._msuf2SmoothScrollTarget = Scroll.Clamp(scroll._msuf2SmoothScrollTarget, maxScroll) end
    if maxScroll <= 1 or frameH <= 0 then
        Scroll.StopSmooth(scroll)
        local current = AccessibleNumber(scroll:GetVerticalScroll(), 0)
        if rawSet and current ~= 0 then rawSet(scroll, 0) end
        bar._msuf2LastScrollValue = 0
        Scroll.UpdateThumb(bar, 0, 0)
        if bar.Hide and bar:IsShown() then bar:Hide() end
        return
    end
    if bar.Show and not bar:IsShown() then bar:Show() end
    bar._msuf2LastMaxScroll = maxScroll
    local visibleRatio = frameH / math.max(childH, 1)
    local barH = (bar.GetHeight and bar:GetHeight()) or frameH
    local thumbH = math.floor(math.max(34, math.min(barH, barH * visibleRatio)) + 0.5)
    if thumb.SetHeight and thumb._msuf2LastHeight ~= thumbH then
        thumb._msuf2LastHeight = thumbH
        thumb:SetHeight(thumbH)
        thumb._msuf2LastY = nil
    end
    local current = AccessibleNumber(scroll:GetVerticalScroll(), 0)
    local offset = ClampNumber(current, maxScroll)
    if offset ~= current and rawSet then rawSet(scroll, offset) end
    bar._msuf2LastScrollValue = offset
    Scroll.UpdateThumb(bar, offset, maxScroll)
    Scroll.PaintBar(bar, bar._msuf2Hover)
end
function Scroll.SetVerticalScroll(self, offset)
    Scroll.StopSmooth(self)
    local maxScroll = self._msuf2MaxScroll
    if maxScroll == nil then
        local child = self.GetScrollChild and self:GetScrollChild()
        local childH = (child and child.GetHeight and child:GetHeight()) or 0
        local frameH = (self.GetHeight and self:GetHeight()) or 0
        maxScroll = math.max(0, childH - frameH)
    end
    local clamped = Scroll.Clamp(offset, maxScroll)
    local current = AccessibleNumber(self.GetVerticalScroll and self:GetVerticalScroll(), 0)
    if math.abs(clamped - current) > 0.01 then self._msuf2RawSetVerticalScroll(self, clamped) end
    if self._msuf2RefreshScrollBar then self:_msuf2RefreshScrollBar() end
end
-- The wheel step of one styled ScrollFrame, built once when it is styled, so
-- the wheel forwarder and the OnMouseWheel scripts reach it in a single hop.
function Scroll.WheelStepper(scroll)
    return function(delta)
        if not delta or delta == 0 then return end
        local current = AccessibleNumber(scroll:GetVerticalScroll(), 0)
        -- A nested editor column owns a notch while it can move. Let a settled edge (including a
        -- column with no overflow) hand the whole notch to the page, without moving both together.
        local pending = scroll._msuf2SmoothScrollTarget
        if scroll._msuf2WheelToPage and not pending then
            -- Refresh hides the bar and resets the offset for rounding differences of up to one unit.
            local limit = Scroll.CurrentMax(scroll)
            if limit <= 1 or delta > 0 and current <= 0.01 or delta < 0 and current >= limit - 0.01 then
                return M.ForwardMenuScrollWheel(delta)
            end
        end
        local step = 64
        if IsShiftKeyDown and IsShiftKeyDown() then step = 180 end
        if IsControlKeyDown and IsControlKeyDown() then step = math.max(step, (scroll.GetHeight and scroll:GetHeight()) or step) end
        local target = (pending or current) - delta * step
        -- A scroll frame whose rows have a fixed top (the editor inspector) lands a step on one.
        local snap = scroll._msuf2SnapScroll
        Scroll.SmoothTo(scroll, snap and snap(target, delta) or target)
    end
end
function Scroll.CursorY(bar)
    if type(GetCursorPosition) ~= "function" then return nil end
    local _, y = GetCursorPosition()
    local scale = (bar.GetEffectiveScale and bar:GetEffectiveScale()) or 1
    scale = AccessibleNumber(scale, 1)
    if scale <= 0 then scale = 1 end
    return AccessibleNumber(y, 0) / scale
end
function Scroll.StopDrag(bar)
    bar._msuf2DragStartY = nil
    bar._msuf2DragStartOffset = nil
    bar:SetScript("OnUpdate", nil)
end
function Scroll.Drag(bar)
    if type(IsMouseButtonDown) == "function" and not IsMouseButtonDown("LeftButton") then
        Scroll.StopDrag(bar)
        return
    end
    local startY = bar._msuf2DragStartY
    local cursorY = Scroll.CursorY(bar)
    if startY == nil or cursorY == nil then return end
    local scroll = bar._msuf2ScrollOwner
    local maxScroll = Scroll.CurrentMax(scroll)
    local thumb = bar._msuf2Thumb
    local barH = (bar.GetHeight and bar:GetHeight()) or 0
    local thumbH = (thumb.GetHeight and thumb:GetHeight()) or 0
    local travel = math.max(1, barH - thumbH)
    local startOffset = Scroll.Clamp(bar._msuf2DragStartOffset, maxScroll)
    Scroll.SetRaw(scroll, startOffset - (cursorY - startY) * (maxScroll / travel), nil, maxScroll)
end
function Scroll.BarMouseDown(bar, button)
    if button and button ~= "LeftButton" then return end
    local scroll = bar._msuf2ScrollOwner
    Scroll.StopSmooth(scroll)
    bar._msuf2DragStartY = Scroll.CursorY(bar)
    bar._msuf2DragStartOffset = AccessibleNumber(scroll.GetVerticalScroll and scroll:GetVerticalScroll(), 0)
    if bar._msuf2DragStartY ~= nil then bar:SetScript("OnUpdate", Scroll.Drag) end
end
function Scroll.BarEnter(bar)
    bar._msuf2Hover = true
    Scroll.PaintBar(bar, true)
end
function Scroll.BarLeave(bar)
    bar._msuf2Hover = nil
    Scroll.PaintBar(bar, false)
end
function Scroll.BarShow(bar)
    Scroll.PaintBar(bar, bar._msuf2Hover)
end
function Scroll.OnHide(scroll)
    local bar = scroll._msuf2ScrollBar
    Scroll.StopSmooth(scroll)
    Scroll.StopDrag(bar)
    if bar.Hide then bar:Hide() end
end
-- barX of a scroll frame that ends 12 units before its panel's edge: the bar stands centred in those 12, inside the
-- panel (the default of 5 suits a frame with a wider lane and put a clipping panel's edge through the thumb).
T.SCROLLBAR_IN_LANE = -1
function T.StyleScrollFrame(scroll, anchor, barX)
    if not scroll or scroll._msuf2ScrollStyled then return scroll and scroll._msuf2ScrollBar end
    scroll._msuf2ScrollStyled = true
    local parent = anchor or (scroll.GetParent and scroll:GetParent()) or scroll
    local bar = PixelLayoutLeaf(CreateFrame("Frame", nil, parent))
    -- Keep a generous mouse target while the visible rail stays compact.
    bar:SetWidth(14)
    barX = barX or 5
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", barX, -8)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", barX, 8)
    if bar.EnableMouse then bar:EnableMouse(true) end
    if bar.SetFrameLevel and scroll.GetFrameLevel then bar:SetFrameLevel(scroll:GetFrameLevel() + 8) end
    local track = PixelBarTexture(PixelLayoutLeaf(bar:CreateTexture(nil, "BACKGROUND")))
    track:SetPoint("TOP", bar, "TOP", 0, 0)
    track:SetPoint("BOTTOM", bar, "BOTTOM", 0, 0)
    track:SetWidth(2)
    Scroll.PaintTrack(track, 0.82)
    bar._msuf2Track = track
    local trackEdge = PixelBarTexture(PixelLayoutLeaf(bar:CreateTexture(nil, "BORDER")))
    trackEdge:SetPoint("TOPLEFT", track, "TOPRIGHT", 1, 0)
    trackEdge:SetPoint("BOTTOMLEFT", track, "BOTTOMRIGHT", 1, 0)
    trackEdge:SetWidth(1)
    SetTextureColorCached(trackEdge, T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.38)
    bar._msuf2TrackEdge = trackEdge
    local thumbBase = T.colors.coreRim
    local thumb = PixelBarTexture(PixelLayoutLeaf(bar:CreateTexture(nil, "OVERLAY")))
    thumb:SetSize(5, 42)
    Gradient(thumb, 0.72,
        thumbBase[1] * 1.22, thumbBase[2] * 1.18, thumbBase[3] * 1.12,
        thumbBase[1] * 0.72, thumbBase[2] * 0.78, thumbBase[3] * 0.86)
    bar._msuf2Thumb = thumb
    bar._msuf2ThumbBase, bar._msuf2ThumbHover = thumbBase, T.colors.coreRaised
    bar._msuf2ScrollOwner = scroll
    scroll._msuf2ScrollBar = bar
    scroll._msuf2RawSetVerticalScroll = scroll.SetVerticalScroll
    scroll._msuf2RefreshScrollBar = Scroll.Refresh
    scroll.SetVerticalScroll = Scroll.SetVerticalScroll
    -- Fixed page headers are siblings of this ScrollFrame. Expose the exact
    -- styled wheel path so their chrome and interactive preview shells can
    -- forward ordinary wheel input without depending on frame propagation.
    local scrollBy = Scroll.WheelStepper(scroll)
    scroll._msuf2ScrollByWheel = scrollBy
    local onWheel = function(_, delta) scrollBy(delta) end
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", onWheel)
    local wheelChild = scroll.GetScrollChild and scroll:GetScrollChild()
    if wheelChild and wheelChild.EnableMouseWheel then
        wheelChild:EnableMouseWheel(true)
        wheelChild:SetScript("OnMouseWheel", onWheel)
    end
    bar:EnableMouseWheel(true)
    bar:SetScript("OnMouseWheel", onWheel)
    bar:SetScript("OnEnter", Scroll.BarEnter)
    bar:SetScript("OnLeave", Scroll.BarLeave)
    bar:SetScript("OnMouseDown", Scroll.BarMouseDown)
    bar:SetScript("OnMouseUp", Scroll.StopDrag)
    scroll:HookScript("OnScrollRangeChanged", Scroll.Refresh)
    scroll:HookScript("OnSizeChanged", Scroll.Refresh)
    scroll:HookScript("OnHide", Scroll.OnHide)
    scroll:HookScript("OnShow", Scroll.Refresh)
    if bar.HookScript then
        bar:HookScript("OnHide", Scroll.StopDrag)
        bar:HookScript("OnShow", Scroll.BarShow)
    end
    Scroll.Refresh(scroll)
    return bar
end

-- Back to the top. A frame that is there already, with no smooth scroll under way, has nothing to move or repaint.
function T.ScrollToTop(scroll)
    if scroll._msuf2SmoothScrollTarget == nil and (scroll:GetVerticalScroll() or 0) == 0 then return end
    scroll:SetVerticalScroll(0)
end

T.PixelBarTexture = PixelBarTexture
