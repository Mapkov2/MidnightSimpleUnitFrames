local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/MSUF_Menu2_Dropdowns.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local IS_FOREVER = MSUF.Client.IsForever == true
local T = M.Theme
local W = M.Widgets or {}
M.Widgets = W

-- Menu2 dropdown implementation.
-- Owns the shared popup frame, searchable row rendering, and search registration for dropdown
-- controls. Page modules should create dropdowns here rather than duplicating popup logic.
local floor = math.floor
local max = math.max
local min = math.min
local SetFontChecked = MSUF.Require("MSUF_SetFontChecked", FILE)
local SetIconTexture = MSUF.Require("MSUF_SetIconTexture", FILE)
local ResolveStatusbarTextureKey = MSUF.Optional("MSUF_ResolveStatusbarTextureKey")
local ResolveSafeFontPath = MSUF.Require("MSUF_ResolveSafeFontPath", FILE)
local ResolveFontKeyPath = MSUF.Require("MSUF_ResolveFontKeyPath", FILE)
local Tr = M.TranslateText

local function SetSearchText(object, text)
    if object and text ~= nil then object._msuf2SearchText = text end
    return object
end
local RegisterSearchObject = W.RegisterSearchObject
local function NextRow(section, height)
    local x = section._msuf2ContentX or 14
    local y = section._msuf2CursorY or -38
    section._msuf2CursorY = y - (height or 46)
    return x, y
end
local dropdownFrame, dropdownScroll, dropdownChild, dropdownOwner, dropdownSlider
local dropdownRows = {}
local dropdownSearch
-- Forever's Gamepad UI: the open list takes the pad from the menu window
-- (Game/Forever/PadNavigation.lua) and starts on the chosen row; B closes it
-- through SmartNavigationCloseHandler and the window gets its selection back.
local function ShowForeverDropdown(selectedRow)
    local navigation = IS_FOREVER and MSUF.PadNavigation
    if not (navigation and dropdownFrame) then return end
    navigation.Attach(dropdownFrame)
    navigation.Activate(dropdownFrame, selectedRow)
end
-- One popup instance is reused for all dropdowns. This keeps strata/focus behavior predictable
-- and avoids leaking row frames as pages are rebuilt.
-- Field and choice text use the "control" type role, the same size as checkbox
-- labels. Keep the two-unit gap at the end of the reserved 48-unit row.
local DROPDOWN_FIELD_H = T.controlHeights.input
local DROPDOWN_FIELD_OFFSET = 20
local DROPDOWN_FIELD_TEXT_LEFT = 12
local DROPDOWN_FIELD_TEXT_RIGHT = -32
local DROPDOWN_CHEVRON_RIGHT = -10
local DROPDOWN_ROW_H = 26
local DROPDOWN_SEARCH_H = 36
local DROPDOWN_ICON_SIZE = 20
local DROPDOWN_ICON_LEFT = 12
local DROPDOWN_ICON_TEXT_LEFT = 40
local DROPDOWN_SWATCH_TEXT_LEFT = 36
local DROPDOWN_TEXTURE_PREVIEW_W = 72
local DROPDOWN_TEXTURE_PREVIEW_H = 12
local DROPDOWN_TEXTURE_TEXT_LEFT = 94
W.DROPDOWN_FIELD_H = DROPDOWN_FIELD_H
W.DROPDOWN_FIELD_OFFSET = DROPDOWN_FIELD_OFFSET
local DROPDOWN_BAR_PREVIEW_W = 132
local DROPDOWN_BAR_PREVIEW_H = 8
local DROPDOWN_BAR_PREVIEW_RIGHT = 24
local DROPDOWN_BAR_PREVIEW_LABEL_GAP = 22
local DROPDOWN_BAR_PREVIEW_ROW_H = 38
local DROPDOWN_SCROLLBAR_W = 12
local DROPDOWN_POSITION_INTERVAL = 0.10
local DROPDOWN_SMOOTH_SCROLL_SPEED = 14
local DROPDOWN_SMOOTH_SCROLL_MAX_ELAPSED = 0.050
local DROPDOWN_SMOOTH_SCROLL_EPSILON = 0.45
local dropdownActiveRowHeight = DROPDOWN_ROW_H
local CloseDropdown, HideDropdownItemTooltip, FocusDropdownRow, DropdownKeyDown
local IsDescendantOf
local PixelBarTexture = T.PixelBarTexture
local function PaintDropdownScrollbar(hover)
    local bar = dropdownSlider
    if not bar then return end
    local shown = bar.IsShown and bar:IsShown()
    local alpha = shown and 1 or 0
    local track = bar._msuf2Track
    local edge = bar._msuf2TrackEdge
    local thumb = bar._msuf2Thumb
    local soft = T.colors.borderSoft or T.colors.border or { 0.12, 0.14, 0.26 }
    local thumbBase = bar._msuf2ThumbBase or T.colors.coreRim or { 0.043, 0.096, 0.150 }
    local thumbHover = bar._msuf2ThumbHover or T.colors.coreRaised or { 0.026, 0.070, 0.110 }
    if track then
        local a = (hover and 0.98 or 0.82) * alpha
        if T.ApplyTextureGradient then
            local top = T.colors.coreSurface or { 0.014, 0.038, 0.072 }
            local bottom = T.colors.coreShadow or { 0.006, 0.016, 0.032 }
            T.ApplyTextureGradient(track, "VERTICAL", { top[1], top[2], top[3], a }, { bottom[1], bottom[2], bottom[3], a }, true)
        elseif track.SetColorTexture then
            local c = T.colors.coreShadow or { 0.006, 0.016, 0.032 }
            track:SetColorTexture(c[1], c[2], c[3], a)
        end
    end
    if edge and edge.SetColorTexture then edge:SetColorTexture(soft[1], soft[2], soft[3], (hover and 0.62 or 0.38) * alpha) end
    if thumb then
        local c = hover and thumbHover or thumbBase
        local a = (hover and 0.90 or 0.68) * alpha
        if T.ApplyTextureGradient then
            T.ApplyTextureGradient(thumb, "VERTICAL", { min(c[1] * 1.22, 1), min(c[2] * 1.18, 1), min(c[3] * 1.12, 1), a },
                { c[1] * 0.72, c[2] * 0.78, c[3] * 0.86, a }, true)
        elseif thumb.SetColorTexture then
            thumb:SetColorTexture(c[1], c[2], c[3], a)
        end
    end
end
local function SetDropdownOwnerMouseWheel(owner, enabled)
    if owner and owner._msuf2DropdownField and owner.EnableMouseWheel then owner:EnableMouseWheel(enabled and true or false) end
end
local function DropdownMaxScroll()
    if not (dropdownScroll and dropdownChild) then return 0 end
    return math.max(0, (dropdownChild:GetHeight() or 0) - (dropdownScroll:GetHeight() or 0))
end
local function ClampDropdownScroll(value)
    local maxScroll = DropdownMaxScroll()
    value = tonumber(value) or 0
    if value < 0 then value = 0 elseif value > maxScroll then value = maxScroll end
    return value, maxScroll
end
local function ApplyDropdownScroll(value)
    if not dropdownScroll then return end
    local maxScroll
    value, maxScroll = ClampDropdownScroll(value)
    dropdownScroll:SetVerticalScroll(value)
    if dropdownSlider then
        dropdownSlider._msuf2Refreshing = true
        dropdownSlider:SetMinMaxValues(0, maxScroll)
        dropdownSlider:SetValue(value)
        dropdownSlider._msuf2Refreshing = nil
    end
    return value
end
local function StopDropdownSmoothScroll()
    if dropdownScroll then dropdownScroll._msuf2SmoothScrollTarget = nil end
    local driver = dropdownFrame and dropdownFrame._msuf2SmoothScrollDriver
    if driver then driver:Hide() end
end
local function DropdownSmoothScrollOnUpdate(_, elapsed)
    if not (dropdownFrame and dropdownFrame.IsShown and dropdownFrame:IsShown() and dropdownScroll) then
        StopDropdownSmoothScroll()
        return
    end
    local target = dropdownScroll._msuf2SmoothScrollTarget
    if target == nil then
        StopDropdownSmoothScroll()
        return
    end
    target = ClampDropdownScroll(target)
    dropdownScroll._msuf2SmoothScrollTarget = target
    local current = (dropdownScroll.GetVerticalScroll and dropdownScroll:GetVerticalScroll()) or 0
    local delta = target - current
    if (T.ReducedMotionEnabled and T.ReducedMotionEnabled(true)) or math.abs(delta) <= DROPDOWN_SMOOTH_SCROLL_EPSILON then
        ApplyDropdownScroll(target)
        StopDropdownSmoothScroll()
        return
    end
    elapsed = tonumber(elapsed) or 0
    if elapsed > DROPDOWN_SMOOTH_SCROLL_MAX_ELAPSED then elapsed = DROPDOWN_SMOOTH_SCROLL_MAX_ELAPSED end
    local blend = min(1, elapsed * DROPDOWN_SMOOTH_SCROLL_SPEED)
    if blend <= 0 then return end
    ApplyDropdownScroll(current + delta * blend)
end
local function EnsureDropdownSmoothScrollDriver()
    if not dropdownFrame then return nil end
    local driver = dropdownFrame._msuf2SmoothScrollDriver
    if driver then return driver end
    driver = PixelLayoutRegion(CreateFrame("Frame", nil, dropdownFrame))
    driver:Hide()
    driver:SetScript("OnUpdate", DropdownSmoothScrollOnUpdate)
    dropdownFrame._msuf2SmoothScrollDriver = driver
    return driver
end
local function SmoothDropdownScrollTo(value)
    if not dropdownScroll then return end
    local target = ClampDropdownScroll(value)
    if T.ReducedMotionEnabled and T.ReducedMotionEnabled(true) then
        ApplyDropdownScroll(target)
        StopDropdownSmoothScroll()
        return
    end
    local current = (dropdownScroll.GetVerticalScroll and dropdownScroll:GetVerticalScroll()) or 0
    if math.abs(target - current) <= DROPDOWN_SMOOTH_SCROLL_EPSILON then
        ApplyDropdownScroll(target)
        StopDropdownSmoothScroll()
        return
    end
    dropdownScroll._msuf2SmoothScrollTarget = target
    local driver = EnsureDropdownSmoothScrollDriver()
    if driver then driver:Show() end
end
local function DropdownWheel(delta)
    if not (dropdownScroll and delta and delta ~= 0) then return end
    local current = dropdownScroll._msuf2SmoothScrollTarget or (dropdownScroll:GetVerticalScroll() or 0)
    SmoothDropdownScrollTo(current - (delta or 0) * dropdownActiveRowHeight * 3)
end
local function SetDropdownScroll(value)
    if not dropdownScroll then return end
    StopDropdownSmoothScroll()
    ApplyDropdownScroll(value)
end
IsDescendantOf = function(frame, ancestor)
    local current = frame
    while current do
        if current == ancestor then return true end
        current = current.GetParent and current:GetParent()
    end
    return false
end
local function Rect(frame)
    if not frame then return nil end
    local left = frame.GetLeft and frame:GetLeft()
    local right = frame.GetRight and frame:GetRight()
    local top = frame.GetTop and frame:GetTop()
    local bottom = frame.GetBottom and frame:GetBottom()
    if not (left and right and top and bottom) then return nil end
    return left, right, top, bottom
end
local function DropdownBounds(owner)
    local clampFrame = owner and owner._msuf2DropdownClampFrame
    local left, right, top, bottom = Rect(clampFrame)
    if left then return left, right, top, bottom end
    return Rect(UIParent)
end
-- A scroll child starts at the top of the viewport. If its reported
-- rectangle still starts there after scrolling, its descendants need the
-- same offset for hit visibility, available space and popup placement.
local function DropdownOwnerRect(owner)
    local left, right, top, bottom = Rect(owner)
    if not left then return end
    local scroll = M.scrollFrame
    local child = M.scrollChild
    if scroll and child and IsDescendantOf(owner, child) then
        local sLeft, sRight, sTop, sBottom = Rect(scroll)
        if not sLeft or right < sLeft or left > sRight then return end
        local offset = scroll:GetVerticalScroll() or 0
        local childTop = child:GetTop()
        local adjust = offset > 0.5 and childTop and math.abs(childTop - sTop) < 0.5
        if adjust then top, bottom = top + offset, bottom + offset end
        if top < sBottom or bottom > sTop then return end
        if adjust then return left, right, top, bottom, scroll, sLeft, sTop end
    end
    return left, right, top, bottom
end
local function DropdownAvailableSpace(owner)
    local _, _, ownerTop, ownerBottom = DropdownOwnerRect(owner)
    local _, _, boundaryTop, boundaryBottom = DropdownBounds(owner)
    if not (ownerTop and ownerBottom and boundaryTop and boundaryBottom) then return nil, nil end
    return max(0, ownerBottom - boundaryBottom - 10), max(0, boundaryTop - ownerTop - 10)
end
local function DropdownVisibleRows(owner, rowCount, preferred, rowHeight, chromeHeight)
    preferred = min(rowCount or 0, preferred or 12)
    rowHeight = tonumber(rowHeight) or DROPDOWN_ROW_H
    local below, above = DropdownAvailableSpace(owner)
    if not below then return preferred, false end
    local preferredH = preferred * rowHeight + chromeHeight
    local openAbove = below < preferredH and above > below
    local maxSpace = openAbove and above or below
    local fit = floor((maxSpace - chromeHeight) / rowHeight)
    return max(1, min(preferred, fit)), openAbove
end
local function DropdownAnchorCoord(v)
    return floor((tonumber(v) or 0) + 0.5)
end
local function PositionDropdown(owner)
    if not (dropdownFrame and owner) then return false end
    local ownerLeft, ownerRight, ownerTop, ownerBottom, viewport, vx, vy = DropdownOwnerRect(owner)
    if not ownerLeft or (owner.IsVisible and not owner:IsVisible()) then
        CloseDropdown()
        return false
    end
    local frameH = dropdownFrame:GetHeight() or 0
    local frameW = dropdownFrame:GetWidth() or 0
    local boundaryLeft, boundaryRight, boundaryTop, boundaryBottom = DropdownBounds(owner)
    boundaryBottom = boundaryBottom or 0
    local openAbove = owner._msuf2DropdownOpenAbove
    if openAbove == nil then openAbove = ownerBottom and ownerBottom - frameH - 2 < boundaryBottom + 8 end
    local anchorRight = ownerLeft and boundaryRight and ownerLeft + frameW > boundaryRight - 8
    local point, relPoint, xOff, yOff
    if openAbove and anchorRight then
        point, relPoint, xOff, yOff = "BOTTOMRIGHT", "TOPRIGHT", 0, 2
    elseif openAbove then
        point, relPoint, xOff, yOff = "BOTTOMLEFT", "TOPLEFT", 0, 2
    elseif anchorRight then
        point, relPoint, xOff, yOff = "TOPRIGHT", "BOTTOMRIGHT", 0, -2
    else
        point, relPoint, xOff, yOff = "TOPLEFT", "BOTTOMLEFT", 0, -2
    end
    -- SetClampedToScreen protects the physical screen. These offsets also keep
    -- specialized dropdowns inside their owning options window.
    if ownerLeft and ownerRight and boundaryLeft and boundaryRight then
        local expectedLeft = anchorRight and (ownerRight - frameW) or ownerLeft
        local expectedRight = expectedLeft + frameW
        if expectedLeft < boundaryLeft + 8 then
            xOff = xOff + (boundaryLeft + 8 - expectedLeft)
        elseif expectedRight > boundaryRight - 8 then
            xOff = xOff - (expectedRight - (boundaryRight - 8))
        end
    end
    if viewport then
        xOff = xOff + (anchorRight and ownerRight or ownerLeft) - vx
        yOff = yOff + (openAbove and ownerTop or ownerBottom) - vy
        relPoint = "TOPLEFT"
    end
    local anchorKey = point .. ":" .. relPoint .. ":" ..
        DropdownAnchorCoord(ownerLeft) .. ":" .. DropdownAnchorCoord(ownerRight) .. ":" ..
        DropdownAnchorCoord(ownerTop) .. ":" .. DropdownAnchorCoord(ownerBottom) .. ":" ..
        DropdownAnchorCoord(frameW) .. ":" .. DropdownAnchorCoord(frameH) .. ":" ..
        DropdownAnchorCoord(boundaryLeft) .. ":" .. DropdownAnchorCoord(boundaryRight) .. ":" ..
        DropdownAnchorCoord(boundaryTop) .. ":" .. DropdownAnchorCoord(boundaryBottom) .. ":" ..
        DropdownAnchorCoord(xOff) .. ":" .. DropdownAnchorCoord(yOff)
    if dropdownFrame._msuf2AnchorKey ~= anchorKey then
        dropdownFrame._msuf2AnchorKey = anchorKey
        dropdownFrame:ClearAllPoints()
        dropdownFrame:SetPoint(point, viewport or owner, relPoint, xOff, yOff)
    end
    return true
end
local function ResetDropdownSearch(hide)
    if not (dropdownSearch and dropdownSearch:IsShown()) then return end
    if dropdownSearch._msuf2Values then
        dropdownSearch._msuf2Values = nil
        dropdownSearch._msuf2PathMode = nil
        dropdownSearch._msuf2EditingPath = nil
        dropdownFrame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        dropdownSearch:ClearFocus()
        dropdownSearch:EnableMouse(false)
    end
    if hide then
        dropdownSearch:Hide()
        dropdownSearch._msuf2Empty:Hide()
        dropdownSearch:SetText("")
    end
end
-- The list and the underlying menu stay opaque. A new owner can reuse the popup in the same click.
function CloseDropdown()
    if HideDropdownItemTooltip then HideDropdownItemTooltip() end
    if FocusDropdownRow then FocusDropdownRow(nil) end
    local owner = dropdownOwner
    dropdownOwner = nil
    ResetDropdownSearch(true)
    if dropdownFrame then
        dropdownFrame._msuf2AnchorKey = nil
        dropdownFrame:Hide()
    end
    if owner then
        SetDropdownOwnerMouseWheel(owner, false)
        owner._msuf2DropdownListSelect = nil
        owner._msuf2DropdownListValue = nil
        owner._msuf2DropdownOpenAbove = nil
    end
end
W.CloseDropdown = CloseDropdown
local function EnsureDropdownFrame()
    if dropdownFrame then return dropdownFrame end
    dropdownFrame = PixelLayoutRegion(CreateFrame("Frame", "MSUF2NativeDropdownList", UIParent, T.Template and T.Template() or nil))
    dropdownFrame:Hide()
    dropdownFrame._msuf2DropdownList = true
    dropdownFrame:SetFrameStrata("TOOLTIP")
    if dropdownFrame.SetFrameLevel then dropdownFrame:SetFrameLevel((M.MENU_POPUP_FRAME_LEVEL or 120) + 20) end
    dropdownFrame:SetToplevel(true)
    dropdownFrame:EnableMouse(true)
    dropdownFrame:EnableKeyboard(true)
    if dropdownFrame.SetPropagateKeyboardInput then dropdownFrame:SetPropagateKeyboardInput(true) end
    dropdownFrame:SetScript("OnKeyDown", function(self, key) DropdownKeyDown(self, key) end)
    if dropdownFrame.SetClampedToScreen then dropdownFrame:SetClampedToScreen(true) end
    -- Both glass skins and the native bitmap can be translucent. Put one
    -- opaque base beneath the material, inset to leave its rim intact.
    local backing = PixelLayoutRegion(dropdownFrame:CreateTexture(nil, "BACKGROUND", nil, -8))
    backing:SetPoint("TOPLEFT", dropdownFrame, "TOPLEFT", 2, -2)
    backing:SetPoint("BOTTOMRIGHT", dropdownFrame, "BOTTOMRIGHT", -2, 2)
    dropdownFrame._msuf2DropdownBacking = backing
    if T.ApplyMaterial then
        T.ApplyMaterial(dropdownFrame, "popup")
    else
        T.ApplyBackdrop(dropdownFrame, T.colors.glassPopup or { 0.006, 0.016, 0.032, 0.985 }, T.colors.borderSoft or { 0.026, 0.070, 0.110, 0.88 })
        if T.ApplyGlass then T.ApplyGlass(dropdownFrame, "popup") end
    end
    dropdownScroll = PixelLayoutRegion(CreateFrame("ScrollFrame", "MSUF2NativeDropdownScroll", dropdownFrame))
    dropdownScroll:SetPoint("TOPLEFT", dropdownFrame, "TOPLEFT", 2, -2)
    dropdownScroll:SetPoint("BOTTOMRIGHT", dropdownFrame, "BOTTOMRIGHT", -20, 2)
    dropdownScroll:EnableMouseWheel(true)
    dropdownScroll:SetScript("OnMouseWheel", function(_, delta) DropdownWheel(delta) end)
    -- The Forever gamepad navigation glides the list with this, like the wheel.
    dropdownScroll._msuf2ScrollTo = SmoothDropdownScrollTo
    dropdownChild = PixelLayoutRegion(CreateFrame("Frame", nil, dropdownScroll))
    dropdownScroll:SetScrollChild(dropdownChild)
    dropdownSlider = PixelLayoutRegion(CreateFrame("Slider", nil, dropdownFrame))
    dropdownSlider:SetOrientation("VERTICAL")
    dropdownSlider:SetWidth(DROPDOWN_SCROLLBAR_W)
    dropdownSlider:SetMinMaxValues(0, 1)
    dropdownSlider:SetValueStep(1)
    if dropdownSlider.SetObeyStepOnDrag then dropdownSlider:SetObeyStepOnDrag(false) end
    if dropdownSlider.EnableMouse then dropdownSlider:EnableMouse(true) end
    dropdownSlider:SetPoint("TOPRIGHT", dropdownFrame, "TOPRIGHT", -8, -8)
    dropdownSlider:SetPoint("BOTTOMRIGHT", dropdownFrame, "BOTTOMRIGHT", -8, 8)
    local track = PixelBarTexture(PixelLayoutRegion(dropdownSlider:CreateTexture(nil, "BACKGROUND")))
    track:SetPoint("TOP", dropdownSlider, "TOP", 0, 0)
    track:SetPoint("BOTTOM", dropdownSlider, "BOTTOM", 0, 0)
    track:SetWidth(2)
    dropdownSlider._msuf2Track = track
    local trackEdge = PixelBarTexture(PixelLayoutRegion(dropdownSlider:CreateTexture(nil, "BORDER")))
    trackEdge:SetPoint("TOPLEFT", track, "TOPRIGHT", 1, 0)
    trackEdge:SetPoint("BOTTOMLEFT", track, "BOTTOMRIGHT", 1, 0)
    trackEdge:SetWidth(1)
    dropdownSlider._msuf2TrackEdge = trackEdge
    local thumb = PixelBarTexture(PixelLayoutRegion(dropdownSlider:CreateTexture(nil, "OVERLAY")))
    thumb:SetSize(4, 36)
    PixelLayoutRegion(dropdownSlider, "SetThumbTexture", thumb)
    dropdownSlider._msuf2Thumb = thumb
    dropdownSlider._msuf2ThumbBase = T.colors.coreRim or { 0.043, 0.096, 0.150 }
    dropdownSlider._msuf2ThumbHover = T.colors.coreRaised or { 0.026, 0.070, 0.110 }
    dropdownSlider:SetScript("OnValueChanged", function(self, value)
        if self._msuf2Refreshing then return end
        StopDropdownSmoothScroll()
        if dropdownScroll then
            local nextValue = ClampDropdownScroll(value or 0)
            dropdownScroll:SetVerticalScroll(nextValue)
        end
        PaintDropdownScrollbar(self._msuf2Hover)
    end)
    dropdownSlider:SetScript("OnEnter", function(self)
        self._msuf2Hover = true
        PaintDropdownScrollbar(true)
    end)
    dropdownSlider:SetScript("OnLeave", function(self)
        self._msuf2Hover = nil
        PaintDropdownScrollbar(false)
    end)
    dropdownSlider:EnableMouseWheel(true)
    dropdownSlider:SetScript("OnMouseWheel", function(_, delta) DropdownWheel(delta) end)
    dropdownSlider:Hide()
    PaintDropdownScrollbar(false)
    dropdownFrame:EnableMouseWheel(true)
    dropdownFrame:SetScript("OnMouseWheel", function(_, delta) DropdownWheel(delta) end)
    dropdownFrame:SetScript("OnHide", function()
        StopDropdownSmoothScroll()
        if dropdownOwner then
            HideDropdownItemTooltip()
            FocusDropdownRow(nil)
        end
        SetDropdownOwnerMouseWheel(dropdownOwner, false)
        dropdownOwner = nil
        ResetDropdownSearch(true)
        if dropdownFrame.EnableMouse then dropdownFrame:EnableMouse(true) end
        if dropdownFrame.SetAlpha then dropdownFrame:SetAlpha(1) end
    end)
    if IS_FOREVER then
        dropdownFrame.SmartNavigationCloseHandler = function()
            CloseDropdown(true)
            return true
        end
    end
    dropdownFrame:SetScript("OnUpdate", function(self, elapsed)
        if not dropdownOwner then return end
        self._msuf2PositionElapsed = (self._msuf2PositionElapsed or 0) + (elapsed or 0)
        if self._msuf2PositionElapsed < DROPDOWN_POSITION_INTERVAL then return end
        self._msuf2PositionElapsed = 0
        PositionDropdown(dropdownOwner)
    end)
    return dropdownFrame
end
local function RefreshDropdownMenuFonts()
    if not (dropdownFrame) then return end
    local db = MSUF_DB
    local general = type(db) == "table" and db.general or nil
    local stamp = tostring(type(general) == "table" and general.menuFontKey or "")
        .. "\030" .. tostring(tonumber(MSUF_FontApplyEpoch) or 0)
    if dropdownFrame._msuf2MenuFontStamp == stamp then return end
    T.RefreshMenuFonts(dropdownFrame, true)
    dropdownFrame._msuf2MenuFontStamp = stamp
end
local function DropdownItemValue(item)
    if type(item) ~= "table" then return item end
    if item.value ~= nil then return item.value end
    if item.key ~= nil then return item.key end
    if item[2] ~= nil then return item[2] end
    return item[1]
end
local function DropdownItemText(item)
    if type(item) ~= "table" then return Tr(tostring(item or "")) end
    if item.translate == false then return tostring(item.text or item.label or DropdownItemValue(item) or "") end
    if item.text ~= nil then return Tr(item.text) end
    if item.label ~= nil then return Tr(item.label) end
    if item[1] ~= nil and item[2] ~= nil then return Tr(tostring(item[1])) end
    return Tr(tostring(DropdownItemValue(item) or ""))
end
-- A choice that follows All frames names the value it follows once chosen (shown: a text, or a function that reads it); the list
-- keeps its own words.
local function DropdownChosenText(item)
    local shown = type(item) == "table" and item.shown
    if type(shown) == "function" then shown = shown() end
    if shown == nil then return DropdownItemText(item) end
    return Tr(tostring(shown))
end
local function DropdownItemTooltipField(item, key, fallbackKey)
    if type(item) ~= "table" then return nil end
    local value = item[key]
    if value == nil and fallbackKey then value = item[fallbackKey] end
    if type(value) == "function" then
        local resolved = value(item)
        value = resolved or nil
    end
    if value == nil or value == "" then return nil end
    return Tr(tostring(value))
end
-- A disabled row can show help without receiving keyboard focus.
local dropdownTooltipRow
HideDropdownItemTooltip = function(owner)
    owner = owner or dropdownTooltipRow
    if not owner then return end
    if owner == dropdownTooltipRow then dropdownTooltipRow = nil end
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
end
-- Long translated labels end in an ellipsis; the tooltip then carries the full text.
local function TruncatedText(fs)
    if not (fs and fs.IsTruncated and fs:IsShown() and fs:IsTruncated()) then return nil end
    local text = fs:GetText()
    if text == nil or text == "" then return nil end
    return text
end
-- The list draws above GameTooltip, so a row's tooltip that the screen edge
-- pushed back over the list would sit hidden behind it (a menu docked at the
-- right edge). It opens beside the list, on the side with room, level with
-- its row. Hover only; sizes are read after Show.
local TOOLTIP_GAP = 6
local function PlaceDropdownItemTooltip(owner)
    local list = dropdownFrame
    local listLeft, listRight = list and list:GetLeft(), list and list:GetRight()
    local rowLeft, rowRight = owner:GetLeft(), owner:GetRight()
    local screenRight = UIParent and UIParent:GetRight()
    GameTooltip:ClearAllPoints()
    if not (listLeft and listRight and rowLeft and rowRight and screenRight) then
        GameTooltip:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 0, 0)
        return
    end
    local listScale, rowScale = list:GetEffectiveScale(), owner:GetEffectiveScale()
    local tipScale = GameTooltip:GetEffectiveScale()
    local width = (GameTooltip:GetWidth() or 0) * tipScale
    local roomRight = screenRight * UIParent:GetEffectiveScale() - listRight * listScale
    if roomRight >= width + TOOLTIP_GAP * tipScale then
        local reach = (listRight * listScale - rowRight * rowScale) / tipScale
        GameTooltip:SetPoint("TOPLEFT", owner, "TOPRIGHT", reach + TOOLTIP_GAP, 0)
    else
        local reach = (rowLeft * rowScale - listLeft * listScale) / tipScale
        GameTooltip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -(reach + TOOLTIP_GAP), 0)
    end
end
local function ShowDropdownItemTooltip(owner)
    local item = owner and owner._msuf2Item
    local body = DropdownItemTooltipField(item, "tooltip", "description")
    if not GameTooltip or not (body or TruncatedText(owner and owner._msuf2Text)) then return end
    local title = body and DropdownItemTooltipField(item, "tooltipTitle") or DropdownItemText(item)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    dropdownTooltipRow = owner
    GameTooltip:SetText(title, 1, 1, 1, 1, true)
    if body then GameTooltip:AddLine(body, 0.80, 0.86, 1.00, true) end
    GameTooltip:Show()
    PlaceDropdownItemTooltip(owner)
end
--- Full title and selected-value text of a dropdown field whose label had to be
--- cut short (nil when it fits). Page tooltips on the field append the value.
function W.DropdownOverflowText(owner)
    if not (owner and owner._msuf2ControlKind == "dropdown") then return nil, nil end
    return TruncatedText(owner._msuf2Title), TruncatedText(owner._msuf2Label)
end
local function DropdownItemIcon(item)
    if type(item) ~= "table" then return nil end
    if item.previewKind == "statusbar" or item.statusbarPreview == true then return nil end
    if item.icon or item.texture then return item.icon or item.texture end
    return (type(item.swatch) == "string") and item.swatch or nil
end
local function DropdownItemStatusbarTexture(item)
    if type(item) ~= "table" then return nil end
    if item.previewKind ~= "statusbar" and item.statusbarPreview ~= true then return nil end
    local texture = item.texturePreview or item.statusbarTexture or item.texture
    if type(texture) == "string" and texture ~= "" then return texture end
    local value = DropdownItemValue(item)
    if type(value) == "string" and value ~= "" and ResolveStatusbarTextureKey then
        return ResolveStatusbarTextureKey(value)
    end
    return nil
end
local function DropdownItemBarPreview(item)
    if type(item) ~= "table" or item.previewKind ~= "barOverlay" then return nil end
    local preview = item.barPreview or item.overlayPreview or item.preview
    if type(preview) == "function" then
        local resolved = preview(item)
        preview = resolved or nil
    end
    return type(preview) == "table" and preview or nil
end
local function DropdownColorTuple(color)
    if type(color) == "function" then
        local resolved = color()
        color = resolved or nil
    end
    if type(color) ~= "table" then return nil end
    local r = color.r or color[1]
    local g = color.g or color[2]
    local b = color.b or color[3]
    local a = color.a or color[4] or 1
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b, a end
    return nil
end
local function DropdownItemSwatch(item)
    if type(item) ~= "table" then return nil end
    return DropdownColorTuple(item.swatchColor or item.color or item.colorPreview or item.swatch)
end
local function DropdownItemHeader(item)
    return type(item) == "table" and (item.header == true or item.categoryHeader == true)
end
local function DropdownItemDisabled(item)
    if type(item) ~= "table" then return false end
    if DropdownItemHeader(item) then return true end
    local disabled = item.disabled
    if type(disabled) == "function" then
        local resolved = disabled(item)
        disabled = resolved ~= false
    end
    if disabled ~= nil then return disabled and true or false end
    local enabled = item.enabled
    if type(enabled) == "function" then
        local resolved = enabled(item)
        enabled = resolved or false
    end
    return enabled == false
end
local function StoreDropdownDefaultFont(fs)
    if not (fs and fs.GetFont) then return end
    local font, size, flags = fs:GetFont()
    if font and size then fs._msuf2DropdownDefaultFont = { font, size, flags or "" } end
end
local function RestoreDropdownDefaultFont(fs)
    local d = fs and fs._msuf2DropdownDefaultFont
    if d and fs.SetFont then
        SetFontChecked(fs, d[1], d[2], d[3] or "")
    elseif fs and fs.SetFontObject then
        fs:SetFontObject(GameFontHighlight)
    end
end
local function ApplyDropdownItemFont(fs, item)
    if not fs then return end
    if type(item) ~= "table" then
        RestoreDropdownDefaultFont(fs)
        return
    end
    local d = fs._msuf2DropdownDefaultFont
    -- Font previews can use third-party faces with unusually tall glyphs.
    local size = max(8, ((d and d[2]) or T.FontSize("control")) - 1)
    local fontKey = item.fontKey or item.fontPreviewKey
    local fontPath = item.fontPath or item.font
    if (type(fontPath) ~= "string" or fontPath == "") and type(fontKey) == "string" and fontKey ~= "" then
        fontPath = ResolveFontKeyPath(fontKey)
    end
    local fontObject = item.fontObject or item.fontPreviewObject
    if fontObject and fs.SetFontObject then
        fs:SetFontObject(fontObject)
        return
    end
    if type(fontPath) == "string" and fontPath ~= "" and fs.SetFont then
        fontPath = ResolveSafeFontPath(fontPath, size, "", fontKey)
        if SetFontChecked(fs, fontPath, size, "") then return end
    end
    RestoreDropdownDefaultFont(fs)
end
local function DropdownItemHasFontPreview(item)
    return type(item) == "table" and (
        item.fontKey ~= nil
        or item.fontPreviewKey ~= nil
        or item.fontPath ~= nil
        or item.font ~= nil
        or item.fontObject ~= nil
        or item.fontPreviewObject ~= nil
    )
end
-- Use the same sample on fields, including inherited font links, and their list rows.
local function FontSample(frame, label, item, inset)
    local sample = frame._msuf2FontSample
    local preview = DropdownItemHasFontPreview(item)
    if preview then ApplyDropdownItemFont(label, item) end
    if not preview or frame:GetWidth() + inset < 125 then
        if sample then sample:Hide() end
        return inset
    end
    if not sample then
        sample = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        sample:SetJustifyH("RIGHT")
        sample:SetWordWrap(false)
        sample:SetText(Tr("Aa 123"))
        frame._msuf2FontSample = sample
    end
    local face, size, flags = label:GetFont()
    if face then SetFontChecked(sample, face, size, flags or "") end
    local width = math.ceil(sample.GetUnboundedStringWidth and sample:GetUnboundedStringWidth() or sample:GetStringWidth()) + 2
    if frame:GetWidth() + inset - width < 78 then sample:Hide() return inset end
    sample:SetWidth(width)
    sample:SetPoint("RIGHT", frame, "RIGHT", inset, 0)
    sample:Show()
    return inset - width - 10
end

-- The same health/power formats appear on unit, group and default pages. Show their order
-- with one example. Keep the localized name first, even on a narrow field or a reused list row.
local textExamples = {
    HEALTHLABEL = function() return "HP" end,
    POWERLABEL = function()
        local id, token = UnitPowerType("player")
        return MSUF.UFText.PowerLabel(id, token)
    end,
    SHORTLABEL = function()
        local id, token = UnitPowerType("player")
        return MSUF.UFText.PowerLabel(id, token, true)
    end,
    CURPERCENT = function(d, p) return "900" .. d .. p end,
    PERCENTCUR = function(d, p) return p .. d .. "900" end,
    CURMAX = function(d) return "900" .. d .. "1200" end,
    MAXCUR = function(d) return "1200" .. d .. "900" end,
    CURMAXPERCENT = function(d, p) return "900" .. d .. "1200" .. d .. p end,
    PERCENTCURMAX = function(d, p) return p .. d .. "900" .. d .. "1200" end,
    PERCENTMAXCUR = function(d, p) return p .. d .. "1200" .. d .. "900" end,
    MAXPERCENT = function(d, p) return "1200" .. d .. p end,
    PERCENTMAX = function(d, p) return p .. d .. "1200" end,
}
local function FitValueSample(frame, sample)
    local label, inset = sample.caption, sample.inset
    local width = math.ceil(sample:GetStringWidth()) + 10
    local nameWidth = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
    local fits = nameWidth + width + 18 <= frame:GetWidth() + inset
    sample:SetShown(fits)
    return fits and inset - width or inset
end
local function ResizeValueSample(frame)
    local sample = frame._msuf2ValueSample
    if sample.inset then
        local right = FitValueSample(frame, sample)
        sample.caption:SetPoint("RIGHT", frame, "RIGHT", right, 0)
    end
end
local function ChoiceSample(frame, label, item, inset)
    local sample = frame._msuf2ValueSample
    local mode = item and DropdownItemValue(item)
    if not textExamples[mode] or DropdownItemHasFontPreview(item) then
        if sample then sample.inset = nil sample:Hide() end
        return FontSample(frame, label, item, inset)
    end
    if not sample then
        sample = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sample:SetJustifyH("RIGHT")
        sample:SetWordWrap(false)
        sample:SetTextColor(.79, .84, .92)
        frame._msuf2ValueSample = sample
        frame:HookScript("OnSizeChanged", ResizeValueSample)
    end
    if frame._msuf2FontSample then frame._msuf2FontSample:Hide() end
    sample.caption, sample.inset = label, inset
    local format = (frame._msuf2Owner or frame)._msuf2TextFormat
    local delimiter, percent = " / ", "75%"
    if format then mode, delimiter, percent = format(mode) end
    sample:SetText(textExamples[mode](delimiter, percent))
    sample:SetPoint("RIGHT", frame, "RIGHT", inset, 0)
    return FitValueSample(frame, sample)
end

local function TintChoice(label, item, r, g, b)
    if r then
        label:SetTextColor(.69 + .31 * r, .69 + .31 * g, .69 + .31 * b, 1)
    else
        local tint = T.ColorModeTint(item)
        if tint then label:SetTextColor(tint[1], tint[2], tint[3], 1) end
    end
end

local function SetDropdownIconTexture(texture, icon)
    SetIconTexture(texture, icon, "")
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetVertexColor(1, 1, 1, 1)
    texture:Show()
end
-- Health change lanes the preview driver steps (rows of an open list only).
local healthPreviewLanes = {}
local function HideDropdownBarPreview(frame)
    local preview = frame and frame._msuf2BarPreview
    if not preview then return end
    for i = 1, #preview do
        preview[i].host:Hide()
        healthPreviewLanes[preview[i]] = nil
    end
end

local DEFAULT_OVERLAY_COLOR = { 1, 1, 1, .82 }
-- Health change style previews (Unit and Group Basics): a taller sample bar
-- that a hit, a second hit and two heals move while the list is open.
local HEALTH_PREVIEW_H = 12
local HEALTH_PREVIEW_STEPS = { .9, .55, .38, .72, .9 }
local HEALTH_PREVIEW_PERIOD = .85
local healthPreviewDriver
local function ConfigureHealthChangePreview(spec, lane)
    local style = lane.config.healthChange
    spec.width, spec.height = lane.width, HEALTH_PREVIEW_H
    local health = spec.health
    -- Each row replaces just its own effect, keeping the other picks and the edited bar's fill direction.
    local loss, gain, edge, reverse, vertical
    if style.read then loss, gain, edge, reverse, vertical = style.read() end
    health.reverse, health.vertical, health.topInset = reverse == true, vertical == true, 0
    -- The core resolver sets the same flags a saved style would.
    local common = MSUF.UFBarTextCommon
    local conf = lane.styleConf or {}
    lane.styleConf = conf
    conf.healthLossStyle = style.loss or loss or "smooth"
    conf.healthGainStyle = style.gain or gain or "none"
    conf.healthEdgeStyle = style.edge or edge or "none"
    local database = MSUF_DB
    local general = database and database.general
    if common and common.ResolveHealthChange then common.ResolveHealthChange(conf, health, general) end
    spec.power.enabled = false
    spec.border = nil
    if spec.prediction then spec.prediction.enabled = false end
end
-- A closed list forgets its lanes: pooled rows show other lists next.
local function StopHealthPreviewLanes()
    for lane in pairs(healthPreviewLanes) do healthPreviewLanes[lane] = nil end
    if healthPreviewDriver then healthPreviewDriver:Stop() end
end
local function StepHealthPreviewLanes(driver)
    if not (dropdownFrame and dropdownFrame:IsShown()) then return StopHealthPreviewLanes() end
    for lane in pairs(healthPreviewLanes) do
        local scene = lane.surface and lane.surface.scene
        if lane.host:IsVisible() and scene and scene.StepHealth then
            lane.healthStep = (lane.healthStep or 1) % #HEALTH_PREVIEW_STEPS + 1
            scene:StepHealth(HEALTH_PREVIEW_STEPS[lane.healthStep])
        else
            healthPreviewLanes[lane] = nil
        end
    end
    if not next(healthPreviewLanes) then driver:Stop() end
end
-- One looping native group on a child of the list steps every visible lane;
-- it stops with the last lane and never runs while the list is closed.
local function WatchHealthPreviewLane(lane)
    healthPreviewLanes[lane] = true
    local driver = healthPreviewDriver
    if not driver then
        local host = CreateFrame("Frame", nil, dropdownFrame)
        host:SetSize(1, 1)
        host:SetScript("OnHide", StopHealthPreviewLanes)
        driver = host:CreateAnimationGroup()
        driver:SetLooping("REPEAT")
        local tick = driver:CreateAnimation("Alpha")
        tick:SetFromAlpha(1)
        tick:SetToAlpha(1)
        tick:SetDuration(HEALTH_PREVIEW_PERIOD)
        driver:SetScript("OnLoop", StepHealthPreviewLanes)
        healthPreviewDriver = driver
    end
    if not driver:IsPlaying() then driver:Play() end
end
local function ConfigureBarPreview(spec, lane)
    local config = lane.config
    if config.healthChange then return ConfigureHealthChangePreview(spec, lane) end
    spec.width, spec.height = lane.width, DROPDOWN_BAR_PREVIEW_H
    spec.health.reverse, spec.health.vertical, spec.health.topInset = lane.reverse, false, 0
    spec.health.texture, spec.health.backgroundTexture = config.healthTexture, config.backgroundTexture
    spec.power.enabled = false
    spec.border = nil
    local p, c = spec.prediction, config.overlayColor or DEFAULT_OVERLAY_COLOR
    p.enabled, p.test = true, false
    p.heal, p.absorb, p.healAbsorb = config.category == "heal", config.category == "absorb", config.category == "negative"
    p.healAnchorMode, p.absorbAnchorMode, p.healAbsorbAnchorMode = config.mode, config.mode, config.mode
    p.texture, p.absorbTexture, p.healAbsorbTexture = config.overlayTexture, config.overlayTexture, config.overlayTexture
    p.healHeight, p.absorbHeight, p.healAbsorbHeight = 0, 0, 0
    p.healOffsetY, p.absorbOffsetY, p.healAbsorbOffsetY = 0, 0, 0
    p.healR, p.healG, p.healB, p.healA = c[1], c[2], c[3], c[4]
    p.absorbR, p.absorbG, p.absorbB, p.absorbA = c[1], c[2], c[3], c[4]
    p.healAbsorbR, p.healAbsorbG, p.healAbsorbB, p.healAbsorbA = c[1], c[2], c[3], c[4]
    p.fullHealthAbsorbStripe = config.showAbsorbEdgeGlow == true
end

local function PaintDropdownBarPreviewLane(frame, index, config, sample, width, reverse, y)
    local preview = frame._msuf2BarPreview
    local lane = preview[index]
    if not lane then
        -- Sparks and falling pieces leave their bar; the row keeps them.
        local clip = frame._msuf2BarPreviewClip
        if not clip then
            clip = CreateFrame("Frame", nil, frame)
            clip:SetAllPoints(frame)
            clip:SetClipsChildren(true)
            frame._msuf2BarPreviewClip = clip
        end
        local host = PixelLayoutRegion(CreateFrame("Frame", nil, clip))
        host:Hide()
        lane = { host = host }
        lane.surface = M.PreviewHelpers.NewRuntimeUnitSurface(host, "player", nil,
            function(spec) ConfigureBarPreview(spec, lane) end, true)
        lane.surface.fit = false
        preview[index] = lane
    end
    local host = lane.host
    if lane.y ~= y then
        lane.y = y
        host:ClearAllPoints()
        host:SetPoint("RIGHT", frame, "RIGHT", -DROPDOWN_BAR_PREVIEW_RIGHT, y)
    end
    local height = config.healthChange and HEALTH_PREVIEW_H or DROPDOWN_BAR_PREVIEW_H
    if lane.width ~= width or lane.height ~= height then
        lane.width, lane.height = width, height
        host:SetSize(width, height)
    end
    lane.config, lane.reverse, lane.surface.sample = config, reverse, sample
    if host:IsShown() then
        lane.surface:Refresh()
    else
        host:Show()
    end
end

local function PaintDropdownBarPreview(frame, config, width)
    if not frame._msuf2BarPreview then frame._msuf2BarPreview = {} end
    if config.healthChange then
        local sample = config.sample or { hp = HEALTH_PREVIEW_STEPS[1], reducedMax = 0, incoming = 0, absorb = 0, healAbsorb = 0 }
        config.sample = sample
        PaintDropdownBarPreviewLane(frame, 1, config, sample, width, false, 0)
        if frame._msuf2BarPreview[2] then frame._msuf2BarPreview[2].host:Hide() end
        -- List rows play the style; the closed field keeps a still bar.
        if frame._msuf2Index then WatchHealthPreviewLane(frame._msuf2BarPreview[1]) end
        return
    end
    -- A pooled row that played a health change style now shows another kind of bar.
    for i = 1, #frame._msuf2BarPreview do healthPreviewLanes[frame._msuf2BarPreview[i]] = nil end
    local amount = tonumber(config.overlayFraction) or .2
    local sample = { hp = tonumber(config.healthFraction) or .68, reducedMax = 0,
        incoming = config.category == "heal" and amount or 0,
        absorb = config.category == "absorb" and amount or 0,
        healAbsorb = config.category == "negative" and amount or 0 }
    local dualDirection = config.dualDirection == true and frame:GetHeight() >= 30
    PaintDropdownBarPreviewLane(frame, 1, config, sample, width, false, dualDirection and 7 or 0)
    if dualDirection then
        PaintDropdownBarPreviewLane(frame, 2, config, sample, width, true, -7)
    elseif frame._msuf2BarPreview[2] then
        frame._msuf2BarPreview[2].host:Hide()
    end
end
-- Plain choices need no art. A pooled row or field creates each preview
-- region only when it first displays that kind of value.
local function EnsureDropdownChoiceArt(frame, kind, width, height)
    local preview = frame[kind]
    local borderKey = kind .. "Border"
    if preview then return preview, frame[borderKey] end
    local border = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    border:SetPoint("LEFT", frame, "LEFT", frame._msuf2ChoiceBorderLeft, 0)
    local padding = kind == "_msuf2Swatch" and 4 or 2
    border:SetSize(width + padding, height + padding)
    border:SetColorTexture(0, 0, 0, frame._msuf2ChoiceBorderAlpha)
    frame[borderKey] = border
    preview = PixelLayoutRegion(frame:CreateTexture(nil, "OVERLAY"))
    preview:SetPoint("CENTER", border, "CENTER", 0, 0)
    preview:SetSize(width, height)
    frame[kind] = preview
    return preview, border
end
local function EnsureDropdownIcon(frame)
    local texture = frame._msuf2Icon
    if not texture then
        texture = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
        texture:SetPoint("LEFT", frame, "LEFT", DROPDOWN_ICON_LEFT, 0)
        texture:SetSize(DROPDOWN_ICON_SIZE, DROPDOWN_ICON_SIZE)
        frame._msuf2Icon = texture
    end
    return texture
end
local function HideDropdownChoiceArt(frame, except)
    local previous = frame._msuf2ChoiceArt
    if not previous or previous == except then return end
    frame[previous]:Hide()
    local border = frame[previous .. "Border"]
    if border then border:Hide() end
end
local function PaintDropdownChoice(frame, label, icon, sr, sg, sb, sa, rightInset, statusbarTexture, barPreview)
    local left = frame._msuf2CompactValueInsets and 6 or DROPDOWN_FIELD_TEXT_LEFT
    local art
    if barPreview then
        local inset = DROPDOWN_BAR_PREVIEW_RIGHT + DROPDOWN_BAR_PREVIEW_LABEL_GAP
        local textWidth = label.GetUnboundedStringWidth and label:GetUnboundedStringWidth() or label:GetStringWidth()
        local available = floor(frame:GetWidth() - left - inset - textWidth)
        local width = min(DROPDOWN_BAR_PREVIEW_W, available)
        if width >= 48 then
            PaintDropdownBarPreview(frame, barPreview, width)
            rightInset = min(rightInset or -8, -inset - width)
        else
            HideDropdownBarPreview(frame)
        end
    else
        if frame._msuf2BarPreview then HideDropdownBarPreview(frame) end
        if statusbarTexture then
            art = "_msuf2TexturePreview"
            local texture, border = EnsureDropdownChoiceArt(frame, art, DROPDOWN_TEXTURE_PREVIEW_W, DROPDOWN_TEXTURE_PREVIEW_H)
            texture:SetTexture(statusbarTexture)
            texture:SetVertexColor(1, 1, 1, 1)
            texture:Show()
            border:Show()
            left = DROPDOWN_TEXTURE_TEXT_LEFT
        elseif icon then
            art = "_msuf2Icon"
            SetDropdownIconTexture(EnsureDropdownIcon(frame), icon)
            left = DROPDOWN_ICON_TEXT_LEFT
        elseif sr then
            art = "_msuf2Swatch"
            local swatch, border = EnsureDropdownChoiceArt(frame, art, 12, 12)
            swatch:SetColorTexture(sr, sg, sb, sa or 1)
            swatch:Show()
            border:Show()
            left = DROPDOWN_SWATCH_TEXT_LEFT
        end
    end
    HideDropdownChoiceArt(frame, art)
    frame._msuf2ChoiceArt = art
    label:ClearAllPoints()
    label:SetPoint("LEFT", frame, "LEFT", left, 0)
    label:SetPoint("RIGHT", frame, "RIGHT", rightInset or -8, 0)
end
-- Use the same art for a committed option and a transient sample. Neither the
-- provider nor the field's search registration participates in a hover.
local function PaintFieldArt(owner, item)
    -- The font overview has a dedicated preview column. Only its popup rows
    -- sample the typeface here. A recycled field must keep its menu font.
    if owner._msuf2ExternalFontPreview then return end
    local label = owner._msuf2Label
    local inset = owner._msuf2CompactValueInsets and -24 or DROPDOWN_FIELD_TEXT_RIGHT
    RestoreDropdownDefaultFont(label)
    inset = ChoiceSample(owner, label, item, inset)
    local r, g, b, a = DropdownItemSwatch(item)
    PaintDropdownChoice(owner, label, DropdownItemIcon(item), r, g, b, a, inset,
        DropdownItemStatusbarTexture(item), DropdownItemBarPreview(item))
end

-- There is one popup. Share one pending tick across fields, keyboard navigation
-- and registered scene painters. Only a click goes through the value binding.
local trial = {}
local function SampleField(owner, item)
    local label = owner._msuf2Label
    if item ~= nil then
        trial.caption = trial.caption or label:GetText() or ""
        T.SetTranslatedText(label, DropdownChosenText(item))
        PaintFieldArt(owner, item)
    elseif trial.caption then
        T.SetTranslatedText(label, trial.caption)
        PaintFieldArt(owner, owner._msuf2FieldItem)
        trial.caption = nil
    end
end

-- A composite choice can replace an override even when it has the field's current value.
local function ReapplySelection(owner)
    local options = owner._msuf2CommandAction and owner._msuf2CommandAction.bindingOptions
    return options and options.reapplySelection
end

local function DrawDropdownSample()
    local owner, item = dropdownOwner, trial.pending
    trial.task, trial.pending = nil, nil
    if not owner then return end
    local current = owner._msuf2DropdownListValue
    if current == nil then current = owner.value end
    local value = DropdownItemValue(item)
    if (value == current and not ReapplySelection(owner)) or (value ~= nil and (not owner:IsVisible() or M.IsConfigCombatLocked())) then
        item, value = nil, nil
    end
    if value == trial.shown then return end
    trial.shown, trial.item = value, item
    if owner._msuf2DropdownField then
        SampleField(owner, item)
    elseif trial.buttonText then
        T.SetTranslatedText(owner._msuf2Label, item ~= nil and DropdownChosenText(item) or trial.buttonText)
    end
    if owner._msuf2DropdownPaint then owner._msuf2DropdownPaint(value) end
end

-- Filtering and closing cancel synchronously. Crossing a disabled or already
-- selected row is just another mouse move and can be superseded this tick.
local function PreviewDropdownFocus(item, leaving, automatic, reset)
    local owner = dropdownOwner
    if not owner then return end
    if owner._msuf2DropdownFocus then return owner._msuf2DropdownFocus(item, leaving, automatic) end
    if not owner._msuf2DropdownPaint and not owner._msuf2DropdownField and not trial.buttonText then return end
    if reset or automatic then
        if trial.task then trial.task:Cancel() end
        trial.pending = nil
        DrawDropdownSample()
        if reset then trial.buttonText = nil end
    elseif trial.task or DropdownItemValue(item) ~= trial.shown then
        trial.pending = item
        if not trial.task then trial.task = M.MenuTimer.After(0, DrawDropdownSample) end
    end
end

-- Keyboard focus is separate from the saved selection. Moving through a list
-- never writes a setting; Enter uses the same guarded action as a mouse click.
FocusDropdownRow = function(index, scroll, automatic)
    local previous = dropdownFrame and dropdownRows[dropdownFrame._msuf2KeyboardIndex or 0]
    if previous then previous._msuf2KeyboardCue:Hide() end
    if not dropdownFrame then return end
    local reset = index == nil and not automatic
    local row = index and dropdownRows[index]
    if not row or row._msuf2DropdownDisabled or not row:IsShown() then index, row = nil, nil end
    dropdownFrame._msuf2KeyboardIndex = index
    local item = row and row._msuf2Item
    if type(item) == "table" and item.destructive then item = nil end
    PreviewDropdownFocus(item, nil, automatic, reset)
    if not row then return end
    row._msuf2KeyboardCue:Show()
    if scroll then
        local top = (index - 1) * dropdownActiveRowHeight
        local offset = dropdownScroll:GetVerticalScroll() or 0
        local visible = dropdownFrame._msuf2ListHeight
        if top < offset then SetDropdownScroll(top)
        elseif top + dropdownActiveRowHeight > offset + visible then
            SetDropdownScroll(top + dropdownActiveRowHeight - visible)
        end
        HideDropdownItemTooltip()
        ShowDropdownItemTooltip(row)
    end
end
local function ActivateDropdownRow()
    local row = dropdownRows[dropdownFrame._msuf2KeyboardIndex or 0]
    if row then row:GetScript("OnClick")(row) end
end
local function MoveDropdownSelection(self, key)
    local count = self._msuf2RowCount or 0
    local backwards = key == "UP" or key == "LEFT" or key == "END" or (key == "TAB" and IsShiftKeyDown())
    local step = backwards and -1 or 1
    local index = self._msuf2KeyboardIndex or (step == 1 and 0 or count + 1)
    if key == "HOME" then index = 0 elseif key == "END" then index = count + 1 end
    -- Only Tab wraps. A list made entirely of disabled rows still stops after one pass.
    for _ = 1, count do
        index = index + step
        if index < 1 or index > count then
            if key ~= "TAB" then return end
            index = backwards and count or 1
        end
        local row = dropdownRows[index]
        if row and not row._msuf2DropdownDisabled then
            FocusDropdownRow(index, true)
            return
        end
    end
end
DropdownKeyDown = function(self, key)
    if InCombatLockdown and InCombatLockdown() then CloseDropdown(true) return end
    local handled = dropdownOwner and (key == "ESCAPE" or key == "UP" or key == "DOWN"
        or key == "LEFT" or key == "RIGHT" or key == "TAB"
        or key == "HOME" or key == "END" or key == "ENTER" or key == "SPACE")
    if handled and (key == "ENTER" or key == "SPACE") then
        -- Opening the next list resets propagation, so consume this press after the selection.
        ActivateDropdownRow()
        if self.SetPropagateKeyboardInput and not (InCombatLockdown and InCombatLockdown()) then self:SetPropagateKeyboardInput(false) end
        return
    end
    if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(not handled) end
    if not handled then return end
    if key == "ESCAPE" then
        CloseDropdown(true)
    else
        MoveDropdownSelection(self, key)
    end
end
-- Rows and the owning button hand their wheel input to the list's own handler.
local function ForwardDropdownWheel(_, delta)
    if not dropdownScroll then return end
    local handler = dropdownScroll:GetScript("OnMouseWheel")
    if handler then handler(dropdownScroll, delta) end
end
-- Combat refuses every dropdown action centrally; the open list closes instead.
local function CloseIfCombatBlocked()
    if not (M.BlockCombatAction and M.BlockCombatAction()) then return false end
    CloseDropdown()
    return true
end
local function DropdownRow(index)
    local row = dropdownRows[index]
    if row then return row end
    row = PixelLayoutRegion(CreateFrame("Button", nil, dropdownChild))
    row:SetHeight(DROPDOWN_ROW_H)
    row._msuf2Index = index
    local cue = PixelLayoutRegion(row:CreateTexture(nil, "BORDER"))
    cue:SetAllPoints()
    cue:SetColorTexture(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0.18)
    cue:Hide()
    row._msuf2KeyboardCue = cue
    row:EnableMouse(true)
    row:RegisterForClicks("AnyUp")
    local hover = PixelLayoutRegion(row:CreateTexture(nil, "HIGHLIGHT"))
    hover:SetAllPoints()
    if T.ApplyTextureGradient then
        T.ApplyTextureGradient(hover, "HORIZONTAL",
            { T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0.18 },
            { T.colors.accent[1] * 0.55, T.colors.accent[2] * 0.60, T.colors.accent[3] * 0.75, 0.08 },
            false)
    else
        hover:SetColorTexture(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0.18)
    end
    local selected = PixelLayoutRegion(row:CreateTexture(nil, "OVERLAY"))
    selected:SetPoint("LEFT", row, "LEFT", 2, 0)
    selected:SetSize(2, DROPDOWN_ROW_H - 4)
    selected:SetColorTexture(T.colors.accent2[1], T.colors.accent2[2], T.colors.accent2[3], 0.95)
    selected:Hide()
    row._msuf2Selected = selected
    row._msuf2ChoiceBorderLeft, row._msuf2ChoiceBorderAlpha = 10, 0.85
    local text = T.Font(row, "GameFontHighlight", "", T.colors.text, "control")
    text:SetPoint("LEFT", row, "LEFT", 12, 0)
    text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
    text:SetJustifyH("LEFT")
    if text.SetWordWrap then text:SetWordWrap(false) end
    if text.SetNonSpaceWrap then text:SetNonSpaceWrap(false) end
    StoreDropdownDefaultFont(text)
    row._msuf2Text = text
    row:SetScript("OnEnter", function(self)
        FocusDropdownRow(self._msuf2Index)
        ShowDropdownItemTooltip(self)
    end)
    row:SetScript("OnLeave", function(self)
        HideDropdownItemTooltip(self)
        -- A row leave can be followed by another row enter in the same frame. Closing clears focus immediately.
        PreviewDropdownFocus(nil, true)
    end)
    row:SetScript("OnClick", function(self)
        local owner = self._msuf2Owner
        if not dropdownOwner or owner ~= dropdownOwner or self._msuf2DropdownDisabled or CloseIfCombatBlocked() then return end
        W.PlayMenuClickSound()
        local value = self._msuf2Value
        local pick = owner._msuf2DropdownListSelect
        if pick then
            if trial.buttonText then PreviewDropdownFocus(nil, nil, nil, true) end
            -- Consume this list before the callback can open another, but keep its hover preview until the choice is saved.
            owner._msuf2DropdownListSelect = nil
            pick(value, self._msuf2Item)
            if dropdownOwner ~= owner or owner._msuf2DropdownListSelect then return end
        elseif owner._msuf2DropdownField then
            owner:SetValue(value)
            if owner._msuf2OnValueChanged then owner._msuf2OnValueChanged(value) end
        end
        HideDropdownItemTooltip(self)
        CloseDropdown()
        if owner and owner._msuf2OnOptionSelected then
            owner._msuf2OnOptionSelected(value)
        end
    end)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", ForwardDropdownWheel)
    dropdownRows[index] = row
    return row
end
local function RefreshDropdownScrollbar(count)
    local visibleHeight = dropdownFrame._msuf2ListHeight
    local totalHeight = count * dropdownActiveRowHeight
    dropdownChild:SetHeight(max(1, totalHeight))
    dropdownSlider:SetShown(totalHeight > visibleHeight)
    local visibleRatio = visibleHeight / max(1, totalHeight)
    local thumb = dropdownSlider._msuf2Thumb
    if thumb then thumb:SetHeight(floor(max(34, min(visibleHeight - 12, visibleHeight * visibleRatio)) + 0.5)) end
    PaintDropdownScrollbar(dropdownSlider._msuf2Hover)
end

-- A divider belongs to the following choice. Pooled rows keep their normal hit area and
-- keyboard index, and lose the rule when the next dropdown uses the row for another item.
local function PaintDropdownDivider(row, item)
    local rule = row._msuf2DropdownDivider
    if type(item) ~= "table" or not item.dividerBefore then
        if rule then rule:Hide() end
        return
    end
    if not rule then
        rule = PixelLayoutRegion(row:CreateTexture(nil, "OVERLAY"))
        row._msuf2DropdownDivider = rule
        rule:SetPoint("TOPLEFT", row, "TOPLEFT", 10, 0)
        rule:SetPoint("TOPRIGHT", row, "TOPRIGHT", -10, 0)
        rule:SetHeight(1)
    end
    local color = T.colors.text
    rule:SetColorTexture(color[1], color[2], color[3], 0.22)
    rule:Show()
end

local function PaintDropdownRows(owner, valuesTable)
    local selectedIndex, firstEnabled
    local selectedValue = owner._msuf2DropdownListValue
    if selectedValue == nil then selectedValue = owner.value end
    local rowHeight, rowWidth = dropdownActiveRowHeight, dropdownChild:GetWidth()
    dropdownFrame._msuf2RowCount = #valuesTable
    for i = 1, #valuesTable do
        local item = valuesTable[i]
        local row = DropdownRow(i)
        local value = DropdownItemValue(item)
        local icon = DropdownItemIcon(item)
        local statusbarTexture = DropdownItemStatusbarTexture(item)
        local barPreview = DropdownItemBarPreview(item)
        local isHeader = DropdownItemHeader(item)
        local disabled = DropdownItemDisabled(item)
        row._msuf2Owner = owner
        row._msuf2Value = value
        row._msuf2Item = item
        row._msuf2DropdownDisabled = disabled
        row._msuf2KeyboardCue:Hide()
        row:SetHeight(rowHeight)
        row._msuf2Selected:SetHeight(rowHeight - 4)
        if row.SetAlpha then row:SetAlpha(isHeader and 1 or (disabled and 0.62 or 1)) end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", dropdownChild, "TOPLEFT", 0, -((i - 1) * rowHeight))
        row:SetWidth(rowWidth)
        PaintDropdownDivider(row, item)
        T.SetDangerButtonSurface(row, not disabled and type(item) == "table" and item.destructive == true)
        row._msuf2Selected:SetShown((not isHeader) and value == selectedValue)
        if (not isHeader) and value == selectedValue then selectedIndex = i end
        if not disabled and not firstEnabled then firstEnabled = i end
        RestoreDropdownDefaultFont(row._msuf2Text)
        -- DropdownItemText already translated the entry (or kept it raw).
        T.SetTranslatedText(row._msuf2Text, DropdownItemText(item))
        if row._msuf2Text.SetTextColor then
            local c = isHeader and (T.colors.accent2 or T.colors.accent or T.colors.text)
                or (disabled and (T.colors.disabled or T.colors.dim or T.colors.muted) or T.colors.text)
            row._msuf2Text:SetTextColor(c[1], c[2], c[3], c[4] or 1)
        end
        local inset = ChoiceSample(row, row._msuf2Text, item, -10)
        local sr, sg, sb, sa = DropdownItemSwatch(item)
        if not disabled and not isHeader then TintChoice(row._msuf2Text, item, sr, sg, sb) end
        -- A header row never shows a bar preview, texture, swatch or icon.
        if isHeader then barPreview, statusbarTexture, sr, icon = nil, nil, nil, nil end
        PaintDropdownChoice(row, row._msuf2Text, icon, sr, sg, sb, sa, inset, statusbarTexture, barPreview)
        row:Show()
    end
    for i = #valuesTable + 1, #dropdownRows do
        dropdownRows[i]:Hide()
    end
    -- A button listing commands keeps its title. Only sample a raw picker
    -- whose caption actually names the selected option.
    if selectedIndex and owner._msuf2DropdownListValue ~= nil and owner._msuf2Label
        and not owner._msuf2DropdownFocus and not owner._msuf2DropdownPaint then
        local text = owner._msuf2Label:GetText()
        if text and text ~= "" and text == dropdownRows[selectedIndex]._msuf2Text:GetText() then trial.buttonText = text end
    end
    return selectedIndex, firstEnabled
end

local function ScrollToDropdownRow(index)
    local offset = (index or 1) * dropdownActiveRowHeight - dropdownFrame._msuf2ListHeight
    SetDropdownScroll(max(0, offset))
    FocusDropdownRow(index, false, true)
end

local function FilterDropdownItems(values, query)
    local normalize = M.Search.Text.NormalizeSearchText
    local words = {}
    for word in normalize(query):gmatch("%S+") do words[#words + 1] = word end
    if #words == 0 then return values end
    local matches = {}
    for _, item in ipairs(values) do
        if not DropdownItemHeader(item) then
            local text = DropdownItemText(item)
            local label = normalize(text)
            local alias = type(item) == "table" and (item.searchText or item.text)
            if alias and alias ~= text then label = label .. " " .. normalize(alias) end
            local matched = true
            for i = 1, #words do
                if not label:find(words[i], 1, true) then
                    matched = false
                    break
                end
            end
            if matched then matches[#matches + 1] = item end
        end
    end
    return matches
end

-- A path is a temporary choice in the open picker. Only the normal click / Enter
-- route commits it, so preview, disabled controls and undo keep a single owner.
local PATH_ROOT = "Interface\\AddOns\\"
local IMAGE_TYPES = { tga = true, blp = true, png = true, jpg = true, jpeg = true }
local function TexturePathInput(query, relative)
    if not query:find("[/\\]") then return nil end
    local path = query:match("^%s*(.-)%s*$"):gsub('^"(.*)"$', "%1"):gsub("[/\\]+", "\\")
    local lower = path:lower()
    -- Explorer's Copy as path includes the local drive and quotes. Never persist that prefix.
    local start = lower:find("\\interface\\", 1, true)
    if lower:sub(1, 10) == "interface\\" then
        path = "Interface\\" .. path:sub(11)
    elseif lower:sub(1, 7) == "addons\\" then
        path = PATH_ROOT .. path:sub(8)
    elseif start and (lower:match("^%a:\\") or lower:sub(1, 1) == "\\") then
        path = "Interface\\" .. path:sub(start + 11)
    elseif relative and path:sub(1, 1) ~= "\\" then
        path = PATH_ROOT .. path
    else
        return nil
    end
    local file = path:match("([^\\]+)$")
    if not file or #path > 260 or path:find('[%c|:"<>?*]') or path:find("[. ]\\") or file:find("[. ]$") then return false end
    local ext = file:match("%.([^.]+)$")
    if ext and not IMAGE_TYPES[ext:lower()] then return false end
    return path, file
end
local function FrameEdgeValue(value)
    if type(value) == "string" then return value:match("^" .. MSUF.BorderStyles.FRAME_BORDER_PREFIX .. "(.+)$") end
end
local function TexturePathChoices(search, query, owner)
    if query == "" then search._msuf2EditingPath = nil return end
    local mode = search._msuf2PathMode
    local path, file = TexturePathInput(query, search._msuf2EditingPath)
    if path == nil and not search._msuf2EditingPath then return end
    if not path or (mode == "absorbIcon" and MSUF.UFText.ResolveAbsorbIcon(path) ~= path) then return {} end
    local label = mode == "frame" and "Texture" or mode == "edge" and "Border" or "Apply"
    local item = { value = path, text = Tr(label) .. "  ·  " .. file,
        translate = false, tooltip = path, tooltipTitle = Tr("Custom texture path") }
    if mode == "frame" then
        local edge = { value = MSUF.BorderStyles.FRAME_BORDER_PREFIX .. path, text = Tr("Border") .. "  ·  " .. file,
            translate = false, tooltip = path, tooltipTitle = Tr("Outline style") }
        if FrameEdgeValue(owner._msuf2DropdownListValue or owner.value) then return { edge, item } end
        return { item, edge }
    end
    return { item }
end

local function DropdownSearchChanged(self)
    local query = self:GetText() or ""
    self._msuf2Placeholder:SetShown(query == "")
    self._msuf2Clear:SetShown(query ~= "")
    local values = self._msuf2Values
    local owner = dropdownOwner
    if not (owner and values) or self._msuf2Query == query then return end
    self._msuf2Query = query
    local paths = self._msuf2PathMode and TexturePathChoices(self, query, owner)
    local matches = paths or FilterDropdownItems(values, query)
    local height = min(self._msuf2PageHeight, max(1, #matches) * dropdownActiveRowHeight)
    if height ~= dropdownFrame._msuf2ListHeight then
        dropdownFrame._msuf2ListHeight = height
        dropdownFrame:SetHeight(height + DROPDOWN_SEARCH_H + 4)
    end
    local empty = self._msuf2Empty
    if #matches == 0 then
        local hint = paths and (PATH_ROOT .. "MyArt\\Image.tga") or M.Format("No results for \"%s\".", (query:gsub("|", "||")))
        T.SetTranslatedText(empty, hint)
    end
    empty:SetShown(#matches == 0)
    HideDropdownItemTooltip()
    FocusDropdownRow(nil, false, true)
    local selectedIndex, firstEnabled = PaintDropdownRows(owner, matches)
    RefreshDropdownScrollbar(#matches)
    local index = firstEnabled
    if matches == values and selectedIndex and not dropdownRows[selectedIndex]._msuf2DropdownDisabled then index = selectedIndex end
    ScrollToDropdownRow(index)
end

local function EditTexturePath(self)
    local search = dropdownSearch
    if not (dropdownOwner and search._msuf2PathMode) or CloseIfCombatBlocked() then return end
    M.HideOwnedTooltip(self)
    local value = dropdownOwner._msuf2DropdownListValue or dropdownOwner.value
    if search._msuf2PathMode == "frame" then value = FrameEdgeValue(value) or value end
    local current = type(value) == "string" and value:find("Interface\\", 1, true) == 1
    search._msuf2EditingPath = true
    search:SetText(current and value or PATH_ROOT)
    search:SetFocus()
    search:HighlightText()
end

local function SetTexturePathMode(search, mode)
    local button = search._msuf2PathButton
    if not mode and not button then return end
    if mode and not button then
        button = T.Button(search, "Path", 64, 26, { history = false })
        search._msuf2PathButton = button
        button:SetPoint("LEFT", search, "RIGHT", 4, 0)
        button:SetScript("OnClick", EditTexturePath)
        M.AddTooltip(button, "Custom texture path",
            "Paste a path under Interface/AddOns. Press Enter to apply or Esc to cancel. MSUF cannot check the file.", { hook = true })
        button:HookScript("OnHide", M.HideOwnedTooltip)
    end
    search._msuf2PathMode = mode
    search:SetMaxLetters(mode and 1024 or 80)
    if button then button:SetShown(mode ~= nil) end
end

local function EnsureDropdownSearch()
    if dropdownSearch then return dropdownSearch end
    local search = PixelLayoutRegion(CreateFrame("EditBox", nil, dropdownFrame, "InputBoxScriptTemplate"))
    dropdownSearch = search
    dropdownFrame._msuf2SearchBox = search
    search:SetHeight(26)
    search:SetFontObject(GameFontHighlightSmall)
    search:SetAutoFocus(false)
    search:SetAltArrowKeyMode(false)
    search:SetMaxLetters(80)
    search:SetTextInsets(8, 26, 0, 0)
    search:EnableMouse(true)
    search:EnableMouseWheel(true)
    search:SetScript("OnMouseWheel", ForwardDropdownWheel)
    T.SkinEditBox(search)
    T.StyleFontString(search, T.colors.text, 0, "control")

    local placeholder = T.Font(search, "GameFontDisableSmall", "Search", T.colors.searchPlaceholder or T.colors.muted, "control")
    placeholder:SetPoint("LEFT", search, "LEFT", 8, 0)
    placeholder:SetPoint("RIGHT", search, "RIGHT", -26, 0)
    placeholder:SetJustifyH("LEFT")
    placeholder:SetWordWrap(false)
    search._msuf2Placeholder = placeholder

    local clear = T.Button(search, "", 20, 20, { history = false })
    clear:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    clear:SetText("×", true)
    clear:SetScript("OnClick", function()
        if not search._msuf2Values then return end
        search:SetText("")
        search:SetFocus()
    end)
    clear:Hide()
    search._msuf2Clear = clear

    local empty = T.Font(dropdownScroll, "GameFontDisableSmall", "", T.colors.muted, "control")
    empty:SetPoint("TOPLEFT", dropdownScroll, "TOPLEFT", 12, -5)
    empty:SetPoint("TOPRIGHT", dropdownScroll, "TOPRIGHT", -8, -5)
    empty:SetJustifyH("LEFT")
    empty:SetWordWrap(false)
    empty:Hide()
    search._msuf2Empty = empty

    -- Keep horizontal arrows for the caret. Tab and vertical arrows move the list focus.
    search:HookScript("OnEditFocusGained", function() dropdownFrame:EnableKeyboard(false) end)
    search:HookScript("OnEditFocusLost", function() dropdownFrame:EnableKeyboard(true) end)
    search:SetScript("OnTextChanged", DropdownSearchChanged)
    search:SetScript("OnTabPressed", function() MoveDropdownSelection(dropdownFrame, "TAB") end)
    search:SetScript("OnArrowPressed", function(_, key)
        if key == "UP" or key == "DOWN" then MoveDropdownSelection(dropdownFrame, key) end
    end)
    search:SetScript("OnEnterPressed", ActivateDropdownRow)
    search:SetScript("OnEscapePressed", function() CloseDropdown(true) end)
    dropdownFrame:SetScript("OnEvent", function(self)
        if dropdownOwner and not (self:IsMouseOver() or dropdownOwner:IsMouseOver()) then CloseDropdown(true) end
    end)
    return search
end

local function OpenDropdown(owner, valuesTable)
    HideDropdownItemTooltip(owner)
    EnsureDropdownFrame()
    valuesTable = (type(valuesTable) == "table") and valuesTable or {}
    if #valuesTable == 0 then return end
    -- The popup is parented to UIParent, while its owner is inside the scaled
    -- options window. Match their coordinate spaces before measuring edges.
    local menu = M.frame
    if menu and menu.GetScale and dropdownFrame.SetScale then
        dropdownFrame:SetScale(menu:GetScale())
    end
    local hasIcons, hasStatusbarPreviews, hasBarPreviews, hasFonts = false, false, false, false
    local pathMode
    for i = 1, #valuesTable do
        if not pathMode and type(valuesTable[i]) == "table" then pathMode = valuesTable[i].texturePath end
        if DropdownItemBarPreview(valuesTable[i]) then
            hasBarPreviews = true
        elseif DropdownItemStatusbarTexture(valuesTable[i]) then
            hasStatusbarPreviews = true
        elseif DropdownItemIcon(valuesTable[i]) then
            hasIcons = true
        elseif not hasFonts and DropdownItemHasFontPreview(valuesTable[i]) then
            hasFonts = true
        end
    end
    local ownerWidth = (owner.GetWidth and owner:GetWidth()) or 240
    local rowHeight = hasBarPreviews and DROPDOWN_BAR_PREVIEW_ROW_H or DROPDOWN_ROW_H
    dropdownActiveRowHeight = rowHeight
    -- Fields own their outer width, including the scroll gutter. Standalone icon buttons supply a menu width.
    local width = owner._msuf2ControlKind == "dropdown" and ownerWidth
        or max(ownerWidth, tonumber(owner._msuf2DropdownPreferredWidth) or 180)
    ResetDropdownSearch(true)
    local pageRows = (hasIcons or hasStatusbarPreviews or hasBarPreviews) and 12 or 14
    local searchable = owner._msuf2DropdownSearchable
    if searchable == nil then searchable = (hasStatusbarPreviews or hasFonts) and #valuesTable > pageRows end
    local search = (pathMode or searchable) and EnsureDropdownSearch()
    if pathMode then width = max(width, 260) end
    local headerHeight = search and DROPDOWN_SEARCH_H or 0
    local chromeHeight = headerHeight + 4
    local visible, openAbove = DropdownVisibleRows(owner, #valuesTable, pageRows, rowHeight, chromeHeight)
    owner._msuf2DropdownOpenAbove = openAbove
    local listHeight = visible * rowHeight
    local needsScroll = #valuesTable > visible
    local listGutter = needsScroll and 20 or 4
    local boundaryLeft, boundaryRight = DropdownBounds(owner)
    if boundaryLeft then
        width = min(width, max(1, floor(boundaryRight - boundaryLeft - 16)))
    end
    dropdownFrame._msuf2ListHeight = listHeight
    dropdownFrame:SetSize(width, listHeight + chromeHeight)
    dropdownChild:SetWidth(max(1, width - listGutter))
    -- Filtering changes the height away from the owner, leaving the search field still.
    local top, bottom = openAbove and 0 or headerHeight, openAbove and headerHeight or 0
    if search then
        SetTexturePathMode(search, pathMode)
        search._msuf2PageHeight = listHeight
        local left, right = openAbove and "BOTTOMLEFT" or "TOPLEFT", openAbove and "BOTTOMRIGHT" or "TOPRIGHT"
        search:ClearAllPoints()
        search:SetPoint(left, dropdownFrame, left, 8, openAbove and 5 or -5)
        search:SetPoint(right, dropdownFrame, right, pathMode and -76 or -8, openAbove and 5 or -5)
    end
    dropdownScroll:ClearAllPoints()
    dropdownScroll:SetPoint("TOPLEFT", dropdownFrame, "TOPLEFT", 2, -2 - top)
    dropdownScroll:SetPoint("BOTTOMRIGHT", dropdownFrame, "BOTTOMRIGHT", needsScroll and -16 or -2, 2 + bottom)
    dropdownSlider:ClearAllPoints()
    dropdownSlider:SetPoint("TOPRIGHT", dropdownFrame, "TOPRIGHT", -8, -8 - top)
    dropdownSlider:SetPoint("BOTTOMRIGHT", dropdownFrame, "BOTTOMRIGHT", -8, 8 + bottom)
    RefreshDropdownScrollbar(#valuesTable)
    RefreshDropdownMenuFonts()
    local selectedIndex, firstEnabled = PaintDropdownRows(owner, valuesTable)
    local index = selectedIndex or (search and firstEnabled) or 1
    if search then
        if dropdownRows[index]._msuf2DropdownDisabled then index = firstEnabled end
        search._msuf2Query = ""
        search._msuf2Placeholder:Show()
        search._msuf2Clear:Hide()
        search._msuf2Values = valuesTable
        search:EnableMouse(true)
        search:Show()
    end
    dropdownOwner = owner
    dropdownFrame:EnableKeyboard(true)
    if dropdownFrame.SetPropagateKeyboardInput then dropdownFrame:SetPropagateKeyboardInput(true) end
    SetDropdownOwnerMouseWheel(owner, true)
    if dropdownFrame.EnableMouse then dropdownFrame:EnableMouse(true) end
    -- Settle the reused list before OnShow can observe its previous owner.
    local bg = T.colors.glassPopup or T.colors.popup
    dropdownFrame._msuf2DropdownBacking:SetColorTexture(bg[1], bg[2], bg[3], 1)
    dropdownFrame:SetAlpha(1)
    dropdownFrame._msuf2AnchorKey = nil
    if not PositionDropdown(owner) then
        CloseDropdown(true)
        return
    end
    dropdownFrame:Show()
    ScrollToDropdownRow(index)
    ShowForeverDropdown(index and dropdownRows[index])
    if search then
        dropdownFrame:RegisterEvent("GLOBAL_MOUSE_DOWN")
        if not (IS_FOREVER and MSUF.PadNavigation and MSUF.PadNavigation.IsGamepadUI()) then search:SetFocus() end
    end
end
function W.IsDropdownOpen(owner)
    return dropdownOwner ~= nil and (not owner or dropdownOwner == owner)
end
local function CloseOwnerDropdown(owner)
    HideDropdownItemTooltip(owner)
    if dropdownOwner == owner then CloseDropdown() end
end
function W.BindDropdownPreview(owner, paint)
    if not owner._msuf2DropdownPaint and not owner._msuf2DropdownField then
        owner:HookScript("OnHide", CloseOwnerDropdown)
    end
    owner._msuf2DropdownPaint = paint
end
function W.OpenDropdown(owner, values, currentValue, onSelect)
    if not owner or CloseIfCombatBlocked() then return false end
    if dropdownOwner == owner and owner._msuf2DropdownListSelect and dropdownFrame and dropdownFrame:IsShown() then
        CloseDropdown()
        return false
    end
    CloseDropdown()
    owner._msuf2DropdownListValue = currentValue
    owner._msuf2DropdownListSelect = function(value, item)
        if type(onSelect) == "function" then onSelect(value, item) end
    end
    OpenDropdown(owner, values)
    return true
end
local function ResolveDropdownValues(owner)
    local valuesTable = owner.values
    local dynamic = type(valuesTable) == "function"
    if dynamic then
        local resolved = valuesTable()
        valuesTable = resolved or nil
    end
    if type(valuesTable) ~= "table" then valuesTable = {} end
    return valuesTable, dynamic
end
local function FindDropdownItem(owner, value)
    -- A dynamic default can display its current label without building the entire media list on every paint.
    if value == "" and owner._msuf2EmptyChoice then return owner._msuf2EmptyChoice(), true end
    local valuesTable, dynamic = ResolveDropdownValues(owner)
    for i = 1, #valuesTable do
        local item = valuesTable[i]
        if DropdownItemValue(item) == value then return item, dynamic end
    end
    if type(value) == "string" and value:find("Interface\\", 1, true) then
        for _, item in ipairs(valuesTable) do
            if type(item) == "table" and item.texturePath then
                local edge = item.texturePath == "frame" and FrameEdgeValue(value)
                local path = edge or value
                if path:find("Interface\\", 1, true) ~= 1 then break end
                local file = path:match("[^\\]+$") or path
                if item.texturePath == "icon" or item.texturePath == "absorbIcon" then
                    return { value = value, text = file, translate = false, previewKind = "icon", texture = path }, dynamic
                end
                return { value = value, text = edge and Tr("Border") .. "  ·  " .. file or file, translate = false,
                    previewKind = "statusbar", texturePreview = path }, dynamic
            end
        end
    end
    return nil, dynamic
end
function W.Dropdown(section, label, values, width, opts)
    local x, y = NextRow(section, 48)
    local title = T.Font(section, "GameFontHighlightSmall", label or "", T.colors.text, "control")
    SetSearchText(title, label)
    title:SetPoint("TOPLEFT", x, y)
    -- The title starts at the field's left edge. A label wider than the field
    -- is cut with an ellipsis instead of wrapping onto the field below it.
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    local btn = T.Button(section, "", width or 240, DROPDOWN_FIELD_H, { history = false })
    RegisterSearchObject(btn, label, "dropdown", { anchor = title, values = values })
    btn._msuf2Title = title
    btn._msuf2ControlKind = "dropdown"
    btn._msuf2DropdownField = true
    btn._msuf2DropdownSearchable = opts and opts.searchable
    btn._msuf2ExternalFontPreview = opts and opts.externalFontPreview
    btn:SetPoint("TOPLEFT", x, y - (section._msuf2FieldTop or DROPDOWN_FIELD_OFFSET))
    btn.values = values or {}
    T.ApplyMenuFont(btn._msuf2Label, 0, "control")
    btn._msuf2Label:ClearAllPoints()
    btn._msuf2Label:SetPoint("LEFT", btn, "LEFT", DROPDOWN_FIELD_TEXT_LEFT, 0)
    btn._msuf2Label:SetPoint("RIGHT", btn, "RIGHT", DROPDOWN_FIELD_TEXT_RIGHT, 0)
    btn._msuf2Label:SetJustifyH("LEFT")
    if btn._msuf2Label.SetWordWrap then btn._msuf2Label:SetWordWrap(false) end
    StoreDropdownDefaultFont(btn._msuf2Label)
    btn._msuf2Chevron = PixelLayoutRegion(btn:CreateTexture(nil, "OVERLAY"))
    btn._msuf2Chevron:SetTexture(T.media.dropdownChevron)
    btn._msuf2Chevron:SetPoint("RIGHT", btn, "RIGHT", DROPDOWN_CHEVRON_RIGHT, 0)
    btn._msuf2Chevron:SetSize(12, 12)
    btn._msuf2Chevron:SetVertexColor(T.colors.muted[1], T.colors.muted[2], T.colors.muted[3], 0.95)
    btn._msuf2ChoiceBorderLeft, btn._msuf2ChoiceBorderAlpha = 9, 0.90
    function btn:SetValues(nextValues)
        if self.values ~= nextValues then self._msuf2EmptyChoice = nil end
        self.values = nextValues or {}
        if type(M.RegisterSearchWidget) == "function" then
            local meta = self._msuf2SearchMeta or { label = self._msuf2SearchText,
                kind = "dropdown", anchor = self._msuf2Title }
            meta.values = self.values
            M.RegisterSearchWidget(self, meta)
        end
        self:SetValue(self.value)
    end
    function btn:SetValue(value)
        self.value = value
        local selectedItem, dynamic = FindDropdownItem(self, value)
        self._msuf2FieldItem = selectedItem
        if selectedItem ~= nil then self:SetText(DropdownChosenText(selectedItem), true)
        else self:SetText(tostring(value or "")) end
        -- A refresh can arrive while a choice is still under the pointer.
        -- Save the new committed caption without tearing down the scene.
        local sampling = self == dropdownOwner and trial.shown ~= nil
        if sampling then trial.caption = nil end
        if sampling and (value ~= trial.shown or ReapplySelection(self)) then
            SampleField(self, trial.item)
        else
            PaintFieldArt(self, selectedItem)
            if sampling and not trial.task then PreviewDropdownFocus(nil, true) end
        end
        if self._msuf2SlotEditor then self:_msuf2SlotEditor(value) end
        local meta = self._msuf2SearchMeta
        if meta and dynamic then M.RegisterSearchWidget(self, meta) end
    end
    -- The text the field shows for a value (an undo step names a pick with it); nil for a value it does not list.
    function btn:TextFor(value)
        local item = FindDropdownItem(self, value)
        return item and DropdownItemText(item) or nil
    end
    function btn:UseCompactValueInsets()
        self._msuf2CompactValueInsets = true
        self._msuf2Chevron:SetPoint("RIGHT", self, "RIGHT", -8, 0)
        if self.value ~= nil then self:SetValue(self.value) end
    end
    function btn:GetValue()
        return self.value
    end
    function btn:RefreshPreview()
        self:SetValue(self.value)
    end
    function btn:SetOnValueChanged(fn)
        self._msuf2OnValueChanged = fn
    end
    -- Row activation includes picking the current value.
    function btn:SetOnOptionSelected(fn)
        self._msuf2OnOptionSelected = fn
    end
    btn:EnableMouseWheel(false)
    btn:SetScript("OnClick", function(self)
        if CloseIfCombatBlocked() then return end
        if dropdownOwner == self and dropdownFrame and dropdownFrame:IsShown() then
            CloseDropdown()
            return
        end
        CloseDropdown()
        self._msuf2DropdownListSelect = nil
        self._msuf2DropdownListValue = nil
        OpenDropdown(self, ResolveDropdownValues(self))
    end)
    btn:HookScript("OnHide", CloseOwnerDropdown)
    -- A field without a page tooltip shows its cut-short title or value here;
    -- M.AddTooltip owners (_msuf2TooltipTarget) append the value themselves.
    -- A disabled reason hooked later is added to this same tooltip.
    btn:HookScript("OnEnter", function(self)
        if self._msuf2TooltipTarget or dropdownOwner == self or not GameTooltip then return end
        local titleText, valueText = W.DropdownOverflowText(self)
        if not (titleText or valueText) then return end
        local heading = titleText or (self._msuf2Title and self._msuf2Title:GetText())
        if heading == nil or heading == "" then heading, valueText = valueText, nil end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(heading, 1, 1, 1, 1, true)
        if valueText then GameTooltip:AddLine(valueText, 0.80, 0.86, 1.00, true) end
        GameTooltip:Show()
    end)
    btn:HookScript("OnLeave", function(self)
        if not self._msuf2TooltipTarget then HideDropdownItemTooltip(self) end
    end)
    btn:SetScript("OnMouseWheel", function(self, delta)
        if dropdownOwner ~= self or not (dropdownFrame and dropdownFrame:IsShown()) then return end
        -- ForwardDropdownWheel inline: one hop less per wheel step.
        if not dropdownScroll then return end
        local handler = dropdownScroll:GetScript("OnMouseWheel")
        if handler then handler(dropdownScroll, delta) end
    end)
    return btn
end
