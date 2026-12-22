local _, MSUF = ...
local M = MSUF.MSUF2
local H = M.PreviewHelpers
local FILE = "Shell/Menu2/MSUF_Menu2_Preview_Input.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local C_Timer, min = M.MenuTimer or C_Timer, math.min
local EDGE_ANCHORS = H._Shared.EDGE_ANCHORS

function H.IsTextInputFocused()
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    return focus and focus.IsObjectType and focus:IsObjectType("EditBox")
end
-- A picker can receive a key after a canvas or its override binding. Keep
-- preview edits suspended until the picker has returned the keyboard.
function H.PreviewPopupOpen()
    local widgets = M.Widgets
    return widgets.IsDropdownOpen() or widgets.IsColorContextPickerOpen() or (ColorPickerFrame and ColorPickerFrame:IsShown() == true)
end
function H.KeyDelta(key)
    if key == "LEFT" then return -1, 0 end
    if key == "RIGHT" then return 1, 0 end
    if key == "UP" then return 0, 1 end
    if key == "DOWN" then return 0, -1 end
    return nil, nil
end
function H.NudgeStep(opts)
    opts = opts or {}
    if IsControlKeyDown and IsControlKeyDown() then return tonumber(opts.ctrlStep) or 10 end
    if IsShiftKeyDown and IsShiftKeyDown() then return tonumber(opts.shiftStep) or 5 end
    return tonumber(opts.step) or 1
end
function H.ShouldSkipDuplicateNudge(owner, dx, dy, opts)
    if not owner then return false end
    opts = opts or {}
    local now = GetTime and GetTime() or 0
    if now <= 0 then return false end
    local sigKey = opts.sigKey or "_msufLastNudgeSig"
    local atKey = opts.atKey or "_msufLastNudgeAt"
    local sig = tostring(dx or 0) .. ":" .. tostring(dy or 0)
    if owner[sigKey] == sig and (now - (owner[atKey] or 0)) < (tonumber(opts.window) or 0.02) then return true end
    owner[sigKey] = sig
    owner[atKey] = now
    return false
end
local function InCombatLocked()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end
local function Propagate(frame, propagate, force)
    if not (frame and frame.SetPropagateKeyboardInput) then return end
    local want = propagate == true
    if want and not force and frame._msuf2PropagateKeyboard == true then return end
    frame._msuf2PropagateKeyboard = want
    frame:SetPropagateKeyboardInput(want)
end
-- Every preview key path (arrows, Tab, Esc) sets the propagation through here: addon code may not call it in combat.
local function SetKeyboardPropagate(frame, propagate)
    if not InCombatLocked() then Propagate(frame, propagate) end
end
H.SetKeyboardPropagate = SetKeyboardPropagate
-- Reuse the set between releases. A hooked keyboard setter can enter this path
-- again while an outer release is still visiting its handles.
local idleKeyboardSet
local function ReleaseHandles(handles, seen, force)
    if type(handles) ~= "table" then return end
    for i = 1, #handles do
        local frame = handles[i]
        if frame and not seen[frame] then
            seen[frame] = true
            if force or frame._msuf2PropagateKeyboard ~= true then Propagate(frame, true, force) end
        end
    end
end
local function ReleaseKeyboardCapture(owner, force)
    -- One combat check for the whole release: it makes a call per handle.
    if not owner or InCombatLocked() then return end
    local seen = idleKeyboardSet or {}
    idleKeyboardSet = nil
    seen[owner] = true
    Propagate(owner, true, force)
    ReleaseHandles(owner.handles, seen, force)
    ReleaseHandles(owner._handleList, seen, force)
    wipe(seen)
    idleKeyboardSet = seen
end
-- Another keyboard owner can have claimed a handle since the last cached
-- value. Always release it on exit. Focus changes may reuse our cached state.
function H.ReleaseKeyboardCapture(owner)
    ReleaseKeyboardCapture(owner, true)
end
function H.FocusKeyboardTarget(owner, handle, defer, opts)
    if not owner then return end
    opts = opts or {}
    local selectedField = opts.selectedField or "_selectedHandle"
    handle = handle or (selectedField and owner[selectedField])
    ReleaseKeyboardCapture(owner, false)
    if InCombatLocked() then return end
    if owner.EnableKeyboard then owner:EnableKeyboard(true) end
    Propagate(owner, handle and false or true)
    if handle and handle.EnableKeyboard then handle:EnableKeyboard(true) end
    Propagate(handle, false)
    if handle and handle.SetFocus then
        handle:SetFocus()
    elseif owner.SetFocus then
        owner:SetFocus()
    end
    if defer then
        local selected = handle
        C_Timer.After(0, function()
            if not (owner and owner.IsShown and owner:IsShown()) then return end
            if selected and selected.IsShown and not selected:IsShown() then return end
            if selected and selectedField and owner[selectedField] ~= selected then return end
            H.FocusKeyboardTarget(owner, selected, false, opts)
        end)
    end
end
-- A native preview button can be reused by the next tab before mouse-up.
-- The shell releases the original gesture while it still owns the settings. A press belongs to the profile it began in: once
-- another profile is active it writes nothing more, before its first move as well.
function H.BeginHandlePress(driver, scope, stop)
    driver._pressScope, driver._stopPress, driver._pressProfile = scope, stop, MSUF_DB
    M.previewHandleDriver = driver
end
function H.EndHandlePress(driver)
    driver._pressScope, driver._stopPress, driver._pressProfile = nil, nil, nil
    if M.previewHandleDriver == driver then M.previewHandleDriver = nil end
end
function H.HandlePressChanged(driver, scope, token)
    return driver._pressScope ~= scope or driver._pressProfile ~= MSUF_DB or token and not M.IsHistoryTransactionActive(token)
end
function H.ConsumeHandleKey(frame, key)
    if M.previewHandleDriver and (key == "TAB" or key == "ESCAPE" or H.KeyDelta(key)) then
        SetKeyboardPropagate(frame, false)
        return true
    end
end
function H.ArrowKeyDown(self, keyName, opts)
    opts = opts or {}
    local owner = (opts.owner and opts.owner(self)) or (self and self._preview) or self or (opts.active and opts.active())
    if InCombatLocked() then
        H.ReleaseKeyboardCapture(owner)
        SetKeyboardPropagate(self, true)
        return false
    end
    local dx, dy = H.KeyDelta(keyName)
    if not dx then
        SetKeyboardPropagate(self, true)
        SetKeyboardPropagate(owner, true)
        return false
    end
    if H.IsTextInputFocused() then
        H.ReleaseKeyboardCapture(owner)
        SetKeyboardPropagate(self, true)
        return false
    end
    SetKeyboardPropagate(self, false)
    SetKeyboardPropagate(owner, false)
    if opts.nudge and opts.nudge(owner, dx, dy) then
        local selectedField = opts.selectedField or "_selectedHandle"
        local selected = (opts.selected and opts.selected(owner)) or (owner and selectedField and owner[selectedField])
        H.FocusKeyboardTarget(owner, selected, true, opts)
        return true
    end
    SetKeyboardPropagate(self, true)
    SetKeyboardPropagate(owner, true)
    return false
end
function H.RegisterEditModeNudgeTarget(owner, opts)
    if not owner then return end
    local fn = MSUF.Require("MSUF_EM2_SetPreviewNudgeTarget", FILE)
    opts = opts or {}
    local targetField = opts.targetField or "_msufPreviewNudgeTarget"
    local selectedField = opts.selectedField or "_selectedHandle"
    local function Selected() return opts.selected and opts.selected(owner) or (selectedField and owner[selectedField]) end
    owner[targetField] = owner[targetField] or {
        frame = owner,
        IsActive = function()
            if M.previewHandleDriver or InCombatLocked() then return false end
            if not (owner and owner.IsShown and owner:IsShown()) then return false end
            local selected = Selected()
            if opts.canNudge and not opts.canNudge(selected, owner) then return false end
            return selected ~= nil and not H.IsTextInputFocused() and not H.PreviewPopupOpen()
        end,
        Nudge = function(_, dx, dy)
            local ok = opts.nudgeDelta and opts.nudgeDelta(owner, dx, dy)
            if ok then H.FocusKeyboardTarget(owner, Selected(), true, opts) end
            return ok
        end,
    }
    fn(owner[targetField])
end
local TEXT_FOCUS_SIDES = { "top", "bottom", "left", "right" }
function H.NormalizeTextFocusKind(kind)
    if kind == "name" or kind == "hp" or kind == "power" then return kind end
    return nil
end
function H.NormalizeTextFocusSlot(slot)
    if slot == "left" or slot == "center" or slot == "right" then return slot end
    return nil
end
-- Read-only defaults: a focus ring repainted on every repaint or animation
-- tick reuses them instead of a new colour table per call.
local TEXT_FOCUS_DEFAULT_COLORS = {
    hp = { 0.28, 0.86, 0.45 },
    power = { 0.95, 0.72, 0.18 },
    name = { 0.30, 0.66, 1.00 },
}
function H.TextFocusColor(kind, colors)
    if kind == "hp" then return colors and colors.hp or TEXT_FOCUS_DEFAULT_COLORS.hp end
    if kind == "power" then return colors and colors.power or TEXT_FOCUS_DEFAULT_COLORS.power end
    return colors and colors.name or TEXT_FOCUS_DEFAULT_COLORS.name
end
function H.EnsureTextFocusFrame(box, parent)
    if not (box and parent) then return nil end
    local f = box._msufMenuTextFocusFrame
    if not f then
        f = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
        f:EnableMouse(false)
        f.fill = PixelLayoutRegion(f:CreateTexture(nil, "BACKGROUND"))
        f.fill:SetAllPoints()
        f.lines = {}
        for i = 1, #TEXT_FOCUS_SIDES do
            local side = TEXT_FOCUS_SIDES[i]
            local line = PixelLayoutRegion(f:CreateTexture(nil, "OVERLAY"))
            line:SetPoint(EDGE_ANCHORS[side][1])
            line:SetPoint(EDGE_ANCHORS[side][2])
            f.lines[side] = line
        end
        box._msufMenuTextFocusFrame = f
    elseif f.SetParent then
        f:SetParent(parent)
    end
    if f.SetFrameLevel and parent.GetFrameLevel then f:SetFrameLevel((parent:GetFrameLevel() or 0) + 85) end
    return f
end
function H.PaintTextFocusFrame(frame, color, active)
    if not (frame and color) then return end
    local lineAlpha = active and 0.92 or 0.74
    local fillAlpha = active and 0.10 or 0.065
    local thickness = active and 2 or 1
    if frame.fill then frame.fill:SetColorTexture(color[1], color[2], color[3], fillAlpha) end
    if frame.lines then
        for side, line in pairs(frame.lines) do
            line[EDGE_ANCHORS[side][3]](line, thickness)
            line:SetColorTexture(color[1], color[2], color[3], lineAlpha)
        end
    end
end
-- A region's effective scale relative to its parent's (1 when it reports none).
local function RegionScaleRatio(region, parentScale)
    local regionScale = region.GetEffectiveScale and tonumber(region:GetEffectiveScale()) or parentScale
    if not regionScale or regionScale <= 0 then regionScale = parentScale end
    return regionScale / parentScale
end
local function FitTextBounds(region, l, r, t, b, scaleRatio)
    local regionW = r - l
    if region.GetStringWidth and regionW > 0 then
        local textW = (tonumber(region:GetStringWidth()) or 0) * scaleRatio
        if textW > 0 and textW < regionW then
            local justify = (region.GetJustifyH and region:GetJustifyH()) or region._msufPreviewJustifyH or "LEFT"
            if justify == "RIGHT" then
                l = r - textW
            elseif justify == "CENTER" then
                local cx = (l + r) * 0.5
                l, r = cx - (textW * 0.5), cx + (textW * 0.5)
            else
                r = l + textW
            end
        end
    end
    local regionH = t - b
    if region.GetStringHeight and regionH > 0 then
        local textH = (tonumber(region:GetStringHeight()) or 0) * scaleRatio
        if textH > 0 and textH < regionH then
            local cy = (t + b) * 0.5
            t, b = cy + (textH * 0.5), cy - (textH * 0.5)
        end
    end
    return l, r, t, b
end

local function TextScreenBounds(region)
    local scale = RegionScaleRatio(region, 1)
    if region.GetScaledRect then
        local left, bottom, width, height = region:GetScaledRect()
        if left and bottom and width and height then
            return FitTextBounds(region, left, left + width, bottom + height, bottom, scale)
        end
    end
    local left, right, top, bottom = region:GetLeft(), region:GetRight(), region:GetTop(), region:GetBottom()
    if left and right and top and bottom then
        return FitTextBounds(region, left * scale, right * scale, top * scale, bottom * scale, scale)
    end
end
local slotNames = { "left", "center", "right" }
function H.TextSlotAtCursor(regions)
    local x, y = GetCursorPosition()
    for i, slot in ipairs(slotNames) do
        local region = regions[i]
        if region and region:IsVisible() and region:GetStringWidth() > 0 then
            local left, right, top, bottom = TextScreenBounds(region)
            if left and x >= left and x <= right and y >= bottom and y <= top then return slot end
        end
    end
end
function H.PlaceHandleAroundRegions(handle, parent, regions, pad, opts)
    if not (handle and parent and parent.GetLeft and regions) then return false end
    handle._msufPreviewSnapInsetX, handle._msufPreviewSnapInsetY = nil, nil
    opts = opts or {}
    pad = tonumber(pad) or 3
    local min, max = math.min, math.max
    local parentScale = parent.GetEffectiveScale and tonumber(parent:GetEffectiveScale()) or 1
    if not parentScale or parentScale <= 0 then parentScale = 1 end
    local pLeft, pBottom = parent:GetLeft(), parent:GetBottom()
    if not (pLeft and pBottom) then return false end
    local parentScaledLeft, parentScaledBottom
    if opts.useScaledRect and parent.GetScaledRect then
        parentScaledLeft, parentScaledBottom = parent:GetScaledRect()
    end
    local left, right, top, bottom
    for i = 1, #regions do
        local region = regions[i]
        if region and region.IsShown and region:IsShown() and region.GetLeft then
            local l, r, t, b, scaleRatio
            if parentScaledLeft and parentScaledBottom and region.GetScaledRect then
                local scaledLeft, scaledBottom, scaledWidth, scaledHeight = region:GetScaledRect()
                if scaledLeft and scaledBottom and scaledWidth and scaledHeight then
                    -- GetScaledRect is already the final on-screen rectangle.
                    -- Convert it directly into the unscaled handle parent's
                    -- coordinate space instead of inferring the scaled origin.
                    l = (scaledLeft - parentScaledLeft) / parentScale
                    r = (scaledLeft + scaledWidth - parentScaledLeft) / parentScale
                    b = (scaledBottom - parentScaledBottom) / parentScale
                    t = (scaledBottom + scaledHeight - parentScaledBottom) / parentScale
                    scaleRatio = RegionScaleRatio(region, parentScale)
                end
            end
            if not (l and r and t and b) then
                l, r, t, b = region:GetLeft(), region:GetRight(), region:GetTop(), region:GetBottom()
                scaleRatio = tonumber(opts.coordinateScale)
                if not scaleRatio or scaleRatio <= 0 then
                    scaleRatio = RegionScaleRatio(region, parentScale)
                end
                if l and r and t and b then
                    l, r = l * scaleRatio - pLeft, r * scaleRatio - pLeft
                    t, b = t * scaleRatio - pBottom, b * scaleRatio - pBottom
                end
            end
            if l and r and t and b then
                if opts.fitText then
                    l, r, t, b = FitTextBounds(region, l, r, t, b, scaleRatio)
                end
                left = left and min(left, l) or l
                right = right and max(right, r) or r
                top = top and max(top, t) or t
                bottom = bottom and min(bottom, b) or b
            end
        end
    end
    if not (left and right and top and bottom) then return false end
    local naturalWidth = right - left + pad * 2
    local naturalHeight = top - bottom + pad * 2
    local handleWidth = max(18, naturalWidth)
    local handleHeight = max(18, naturalHeight)
    handle._msufPreviewSnapInsetX = (handleWidth - (right - left)) / 2
    handle._msufPreviewSnapInsetY = (handleHeight - (top - bottom)) / 2
    handle:ClearAllPoints()
    handle:SetSize(handleWidth, handleHeight)
    -- A minimum hit area must grow equally around the rendered region. Growing
    -- only towards the top/right moves handle:GetCenter() away from the visual
    -- center, which in turn biases the shared X/Y readout at small Fit scales.
    handle:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT",
        left - pad - ((handleWidth - naturalWidth) * 0.5),
        bottom - pad - ((handleHeight - naturalHeight) * 0.5))
    handle._msufPreviewPanFollower = true
    handle:Show()
    return true
end
function H.ApplyTextFocus(box, parent, mock, opts)
    opts = opts or {}
    local focus = box and box._msufMenuTextFocus
    local frame = box and box._msufMenuTextFocusFrame
    if not (focus and parent and mock) then
        if frame and frame.Hide then frame:Hide() end
        return
    end
    local regions = opts.Regions and opts.Regions(mock, focus.kind, focus.slot)
    if not regions then
        if frame and frame.Hide then frame:Hide() end
        return
    end
    frame = H.EnsureTextFocusFrame(box, parent)
    if not frame then return end
    local color = (opts.Color and opts.Color(focus.kind)) or H.TextFocusColor(focus.kind, opts.colors)
    H.PaintTextFocusFrame(frame, color, focus.active == true)
    if not (opts.Place and opts.Place(frame, parent, regions, focus.active and 5 or 4, focus.kind, focus.slot)) then frame:Hide() end
end


-- Alignment uses cursor-space bounds so the tolerance stays constant as the preview zooms.
local SNAP_TOLERANCE = 8
local abs = math.abs
local Secret = MSUF.Util and MSUF.Util.IsSecret

function H.PreviewSnapEnabled()
    return M.GetPersistentMenuStateTable("previewSnap").off ~= true
end

function H.TogglePreviewSnap()
    local state = M.GetPersistentMenuStateTable("previewSnap")
    state.off = not state.off or nil
end

local function SnapRect(region, hit)
    if not (region and region.GetRect and region:IsVisible()) then return end
    local x, y, width, height = region:GetRect()
    local scale = region:GetEffectiveScale()
    if Secret and (Secret(x) or Secret(y) or Secret(width) or Secret(height) or Secret(scale)) then return end
    if not (x and y and width and height and scale and width > 0 and height > 0 and scale > 0) then return end
    if hit then return x * scale, y * scale, (x + width) * scale, (y + height) * scale end
    local insetX, insetY = region._msufPreviewSnapInsetX or 0, region._msufPreviewSnapInsetY or 0
    -- A refresh can resize a text handle before its inset is recalculated.
    -- Never invert its bounds, even for a very short name.
    if insetX * 2 >= width then insetX = 0 end
    if insetY * 2 >= height then insetY = 0 end
    return (x + insetX) * scale, (y + insetY) * scale, (x + width - insetX) * scale, (y + height - insetY) * scale
end

-- A status label can occupy a full-width text field. For contrast and
-- collision guides use only its ink. The generous click target stays intact.
function H.PreviewRect(handle, hit)
    local l, b, r, t = SnapRect(handle, hit)
    local visual = handle and handle._msufEngineVisual
    if not hit and l and visual and visual.GetStringWidth then
        l, r, t, b = FitTextBounds(visual, l, r, t, b, RegionScaleRatio(visual, 1))
    end
    return l, b, r, t
end

function H.TextAt(region, x, y)
    local l, b, r, t = SnapRect(region, true)
    if not l or not region.GetText or x < l or x > r or y < b or y > t then return false end
    local text = region:GetText()
    if (Secret and Secret(text)) or not text or text == "" then return false end
    l, r, t, b = FitTextBounds(region, l, r, t, b, region:GetEffectiveScale())
    return x >= l and x <= r and y >= b and y <= t
end

local function AddEdges(axis, low, high)
    local n = #axis
    axis[n + 1], axis[n + 2], axis[n + 3] = low, (low + high) / 2, high
end

local function AddTarget(snap, region)
    local left, bottom, right, top = SnapRect(region)
    if not left then return end
    AddEdges(snap.x, left, right)
    AddEdges(snap.y, bottom, top)
end

local function MakeGuides(surface)
    local overlay = CreateFrame("Frame", nil, surface)
    overlay:SetAllPoints(surface)
    local vertical = PixelLayoutRegion(overlay:CreateTexture(nil, "OVERLAY"))
    local horizontal = PixelLayoutRegion(overlay:CreateTexture(nil, "OVERLAY"))
    vertical:Hide()
    horizontal:Hide()
    return { x = {}, y = {}, overlay = overlay, vertical = vertical, horizontal = horizontal }
end

function H.EndPreviewSnap(box)
    local snap = box._msufPreviewSnap
    if snap and snap.active then
        snap.active = nil
        snap.vertical:Hide()
        snap.horizontal:Hide()
        snap.guideX, snap.guideY = nil, nil
    end
end

function H.BeginPreviewSnap(box, handle, surface, mock, handles, movesWith)
    H.EndPreviewSnap(box)
    if H.ClosePreviewLayers then H.ClosePreviewLayers(box) end
    if not (surface and H.PreviewSnapEnabled()) or box._msuf2ColorPainterHideSelectionChrome then return end
    local left, bottom, right, top = SnapRect(handle)
    local originX, originY = SnapRect(surface)
    if not (left and originX) then return end
    local snap = box._msufPreviewSnap or MakeGuides(surface)
    box._msufPreviewSnap = snap
    snap.left, snap.bottom, snap.right, snap.top = left, bottom, right, top
    snap.originX, snap.originY = originX, originY
    snap.scale = surface:GetEffectiveScale()
    snap.pixel = MSUF.Require("MSUF_GetPhysicalPixelSize", FILE)(snap.overlay)
    snap.overlay:SetFrameLevel(surface:GetFrameLevel() + 95)
    local accent = M.Theme.colors.accent or M.Theme.colors.text
    snap.vertical:SetColorTexture(accent[1], accent[2], accent[3], 0.9)
    snap.horizontal:SetColorTexture(accent[1], accent[2], accent[3], 0.9)
    wipe(snap.x)
    wipe(snap.y)
    AddTarget(snap, mock)
    local smart = H.SmartPreview
    snap.text = smart and smart.Text(handle) and smart.Enabled(box)
    for i = 1, #(handles or {}) do
        local other = handles[i]
        local sameDispelRow = handle._cfgDispelSymbol and other._cfgDispelSymbol
        if other ~= handle and not sameDispelRow and not (movesWith and movesWith(box, handle, other))
            and (not snap.text or smart.Text(other)) then
            AddTarget(snap, other)
        end
    end
    snap.lastDX, snap.lastDY, snap.started = nil, nil, nil
    snap.active = true
end

-- Text aligns like edges and centres. A label's left edge should not stick
-- to the middle of another label. Single guide lines still accept any edge.
local function NearestEdge(axis, low, high, text)
    local center = (low + high) / 2
    local labels = text and #axis % 3 == 0
    local best, shift, line = (labels and 2 or SNAP_TOLERANCE) + 0.001, 0, nil
    for i = 1, #axis do
        local target = axis[i]
        local edge = labels and i % 3
        local delta = target - low
        if (not edge or edge == 1) and abs(delta) < best then best, shift, line = abs(delta), delta, target end
        delta = target - center
        if (not edge or edge == 2) and abs(delta) < best then best, shift, line = abs(delta), delta, target end
        delta = target - high
        if (not edge or edge == 0) and abs(delta) < best then best, shift, line = abs(delta), delta, target end
    end
    return shift, line
end

local function ShowGuide(snap, line, vertical)
    local guide = vertical and snap.vertical or snap.horizontal
    if not line then
        guide:Hide()
        return
    end
    guide:ClearAllPoints()
    if vertical then
        local x = (line - snap.originX) / snap.scale
        guide:SetPoint("TOPLEFT", snap.overlay, "TOPLEFT", x, 0)
        guide:SetPoint("BOTTOMLEFT", snap.overlay, "BOTTOMLEFT", x, 0)
        guide:SetWidth(snap.pixel)
    else
        local y = (line - snap.originY) / snap.scale
        guide:SetPoint("BOTTOMLEFT", snap.overlay, "BOTTOMLEFT", 0, y)
        guide:SetPoint("BOTTOMRIGHT", snap.overlay, "BOTTOMRIGHT", 0, y)
        guide:SetHeight(snap.pixel)
    end
    guide:Show()
end

function H.ApplyPreviewSnap(box, dx, dy)
    local snap = box._msufPreviewSnap
    if not (snap and snap.active) then return dx, dy end
    if not snap.started then
        if dx * dx + dy * dy < 9 then return dx, dy end
        snap.started = true
    end
    local shiftX, shiftY, lineX, lineY = 0, 0
    if not (IsAltKeyDown and IsAltKeyDown()) then
        if dx ~= snap.lastDX then
            snap.lastDX = dx
            if dx == 0 then snap.shiftX, snap.lineX = 0, nil
            else snap.shiftX, snap.lineX = NearestEdge(snap.x, snap.left + dx, snap.right + dx, snap.text) end
        end
        if dy ~= snap.lastDY then
            snap.lastDY = dy
            if dy == 0 then snap.shiftY, snap.lineY = 0, nil
            else snap.shiftY, snap.lineY = NearestEdge(snap.y, snap.bottom + dy, snap.top + dy, snap.text) end
        end
        shiftX, shiftY, lineX, lineY = snap.shiftX, snap.shiftY, snap.lineX, snap.lineY
    end
    if snap.guideX ~= lineX then ShowGuide(snap, lineX, true) end
    if snap.guideY ~= lineY then ShowGuide(snap, lineY, false) end
    snap.guideX, snap.guideY = lineX, lineY
    return dx + shiftX, dy + shiftY
end

-- Resolve a stack on release only. Keep the original text slot: the cursor
-- will be over the choice list by the time the editor opens the picked part.
local function EnabledTarget(handle)
    return handle._msufPlaced ~= false and handle:IsVisible()
        and (not handle.IsMouseEnabled or handle:IsMouseEnabled() ~= false)
        and (not handle.IsEnabled or handle:IsEnabled() ~= false)
end

local function Choices(handles, clicked, x, y, label)
    local rows, seen = {}, {}
    for _, handle in pairs(handles) do
        if EnabledTarget(handle) then
            local l, b, r, t = SnapRect(handle, true)
            if l and x >= l and x <= r and y >= b and y <= t then
                local id = handle.part or handle
                local text = label and label(handle) or handle._label
                if type(text) == "string" and text ~= "" and (not seen[id] or handle == clicked) then
                    local i = seen[id] or #rows + 1
                    seen[id] = i
                    rows[i] = { text = M.Tr(text), value = handle, level = handle:GetFrameLevel(),
                        slot = handle._slotRegions and H.TextSlotAtCursor(handle._slotRegions) }
                end
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.value == clicked or b.value == clicked then return a.value == clicked and b.value ~= clicked end
        if a.level ~= b.level then return a.level > b.level end
        return a.text < b.text
    end)
    return rows, seen[clicked.part or clicked]
end

local function PickAnchor(box, parent, x, y)
    local owner = box._msuf2PickAnchor
    if not owner then
        owner = CreateFrame("Frame", nil, parent)
        owner:SetSize(1, 1)
        owner._msuf2DropdownPreferredWidth = 248
        owner:SetScript("OnHide", function(self)
            if M.Widgets.IsDropdownOpen(self) then M.Widgets.CloseDropdown() end
        end)
        box._msuf2PickAnchor = owner
    end
    local scale = owner:GetEffectiveScale()
    owner:ClearAllPoints()
    owner:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
    return owner
end

local function PickScope(box)
    return box.pickScope and box.pickScope() or box.key or box.ui and box.ui.scope or M.GroupPreviewModel.CurrentScope()
end

-- Shift multi-select, only on a preview that shows its hint (SB.ShowFrameOnly). The lead stays
-- box._selectedHandle and drives the selection bar and inspector; each member carries _msuf2Grouped
-- for its outline. A group belongs to the profile, part and lead it was built for.
local function GroupHolds(box, group)
    if M.IsConfigCombatLocked() or group.profile ~= MSUF_DB or group.scope ~= PickScope(box)
        or not group.members[box._selectedHandle] then return false end
    for handle in pairs(group.members) do
        if not EnabledTarget(handle) then return false end
    end
    return true
end
function H.ClearPreviewGroup(box)
    local group = box._msuf2Group
    if not group or box._msuf2GroupKeep then return end
    box._msuf2Group = nil
    for handle in pairs(group.members) do
        handle._msuf2Grouped = nil
        box._msuf2PaintHoverHandles(handle)
    end
end
-- The members of a group that still holds; a group that does not is dropped.
function H.PreviewGroup(box)
    local group = box._msuf2Group
    if not group then return nil end
    if GroupHolds(box, group) then return group.members end
    H.ClearPreviewGroup(box)
end
-- Fellow members move with the dragged one: no snap or smart-preview target among them.
function H.MovesWithGroup(_, dragged, candidate)
    return dragged._msuf2Grouped == true and candidate._msuf2Grouped == true
end
-- Selects a handle; a member keeps its group and becomes the lead.
function H.SelectInPreviewGroup(box, handle, select)
    box._msuf2GroupKeep = handle._msuf2Grouped
    select(handle)
    box._msuf2GroupKeep = nil
end
-- A press that can build or carry a group selects nothing until it moves or is released.
function H.PreviewGroupPress(box, handle)
    if not box._msuf2GroupHint then return false end
    local members, lead = H.PreviewGroup(box), box._selectedHandle
    if IsShiftKeyDown() then return members ~= nil or lead ~= nil and lead ~= handle end
    return members ~= nil and members[handle] == true
end
-- Shift-click: the selection becomes the first member and the clicked handle the lead. A member
-- clicked again leaves; with one left it is a plain selection. A fixed part never joins.
function H.TogglePreviewGroup(box, handle, select)
    local lead, members = box._selectedHandle, H.PreviewGroup(box)
    if handle._locked then return false end
    if not members then
        if not box._msuf2GroupHint or M.IsConfigCombatLocked() or not lead or lead == handle or lead._locked
            or not EnabledTarget(lead) then return false end
        members = { [lead] = true }
        box._msuf2Group, lead._msuf2Grouped = { members = members, profile = MSUF_DB, scope = PickScope(box) }, true
    end
    if members[handle] then
        members[handle], handle._msuf2Grouped = nil, nil
        if handle == lead then lead = next(members) end
    else
        members[handle], handle._msuf2Grouped, lead = true, true, handle
    end
    H.SelectInPreviewGroup(box, lead, select)
    if next(members, (next(members))) == nil then H.ClearPreviewGroup(box) end
    box._msuf2PaintHoverHandles(handle)
    return true
end

-- A deliberate choice in the parts list has the same one-drag priority as a picker choice.
function H.PreferPreviewHandle(box, handle, label)
    if handle and box._selectedHandle == handle then
        box._msuf2PickedDrag, box._msuf2PickedScope, box._msuf2PickedLabel = handle, PickScope(box), label
    end
end

-- WoW delivers press, drag and release to the top button even when the
-- chooser selected a smaller control underneath. Only borrow the pointer
-- inside the intersection. Never promote a frame or change its layer.
function H.PreviewPressTarget(box, source)
    local picked = box._msuf2PickedDrag
    if not picked then return source end
    if box._selectedHandle ~= picked or box._msuf2PickedScope ~= PickScope(box)
        or not EnabledTarget(picked) then
        box._msuf2PickedDrag = nil
        return source
    end
    local x, y = GetCursorPosition()
    if Secret and (Secret(x) or Secret(y)) then return source end
    local l, b, r, t = SnapRect(picked, true)
    if l and x and y and x >= l and x <= r and y >= b and y <= t then return picked end
    box._msuf2PickedDrag = nil
    return source
end

-- Small painted features are destinations within an existing part. The
-- option carries its own identity so the original drag item remains usable.
local function AddDetails(box, rows, x, y, press)
    local editor = M.EditorPreview
    if not (editor and editor.DetailAt) then return end
    for i = 1, #rows do
        local row = rows[i]
        local handle = row.value
        local detail
        if press and press[handle] then detail = press[handle]
        else detail = editor.DetailAt(box, handle, x, y) end
        if detail then
            if #rows == 1 and not detail.offer then
                row.detail = detail
                return row
            end
            rows[#rows + 1] = { text = M.Tr(detail.label), value = detail, handle = handle, detail = detail }
        end
    end
end

-- Preserve click and level priority inside each family. Detail rows such as
-- the fill texture belong beside their parent even when collected last.
local function GroupCastChoices(rows)
    local related, others = {}, {}
    for _, row in ipairs(rows) do
        local handle = row.handle or row.value
        local key = handle._key or handle.part
        local cast = type(key) == "string" and key:lower():find("^castbar")
        local list = cast and related or others
        list[#list + 1] = row
    end
    if #related < 2 or not others[1] or related[1] ~= rows[1] then return rows end
    related[#related + 1] = { header = true, text = M.Tr("Other elements") }
    for _, row in ipairs(others) do related[#related + 1] = row end
    return related
end

local function OpenChoice(box, row, scope, open)
    local handle = row.handle or row.value
    if M.IsConfigCombatLocked() or scope ~= PickScope(box) or not EnabledTarget(handle) then return false end
    if row.detail and row.detail.shared then
        if box.links then box.picked = handle end
        if M.EditorPreview.OpenSharedDetail(row.detail) then return true end
    end
    handle._msuf2PickedSlot, handle._msuf2PickedDetail = row.slot or false, row.detail
    open(handle)
    handle._msuf2PickedSlot, handle._msuf2PickedDetail = nil, nil
    H.PreferPreviewHandle(box, handle, row.text)
    return true
end

function H.PickPreviewOverlap(box, clicked, handles, label, open, capture)
    local press = box._msuf2DetailPress
    if capture or open then box._msuf2DetailPress = nil end
    if M.IsConfigCombatLocked() or not handles or not M.Widgets.OpenDropdown then return false end
    if (IsModifierKeyDown and IsModifierKeyDown()) or IsControlKeyDown() or IsShiftKeyDown() then return false end
    local x, y = GetCursorPosition()
    if Secret and (Secret(x) or Secret(y)) then return false end
    if type(x) ~= "number" or type(y) ~= "number" then return false end
    local rows, hit = Choices(handles, clicked, x, y, label)
    if not hit then return false end
    local direct = AddDetails(box, rows, x, y, open and press)
    if capture then
        for _, row in ipairs(rows) do
            if row.detail then
                box._msuf2DetailPress = box._msuf2DetailPress or {}
                box._msuf2DetailPress[row.handle or row.value] = row.detail
            end
        end
    end
    if not direct and #rows < 2 then return false end
    if not open then return true end
    box._msuf2PickedDrag = nil
    local scope = PickScope(box)
    if direct then return OpenChoice(box, direct, scope, open) end
    rows = GroupCastChoices(rows)
    local owner = PickAnchor(box, box.host or box, x, y)
    local hover
    owner._msuf2DropdownFocus = function(row)
        local prev = hover
        if prev then prev._hovering = nil end
        hover = row and (row.handle or row.value)
        if hover then hover._hovering = true end
        if box.links then box.pickHover = hover end
        if box.pickFocus then box.pickFocus(hover) end
        if box._msuf2PaintHoverHandles then
            box._msuf2PaintHoverHandles(prev, hover)
        elseif box._msuf2RefreshSelectionVisuals then
            box._msuf2RefreshSelectionVisuals()
        end
    end
    return M.Widgets.OpenDropdown(owner, rows, box._selectedHandle or box.picked, function(value)
        for _, row in ipairs(rows) do
            if row.value == value then return OpenChoice(box, row, scope, open) end
        end
    end)
end
