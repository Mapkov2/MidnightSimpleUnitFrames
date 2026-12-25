-- The All frames castbar sample's two placed bars, the detached GCD bar and the interrupt-ready box: the same surfaces the game
-- paints, with a grip each and the projection from their saved offsets into the editor. (The timer bars are Player's:
-- TimerBarPreview.)
local _, MSUF = ...
local M = MSUF.MSUF2
local Preview = M.TimerBarPreview

local PLACEMENT_KEYS = { ["general.gcdBarX"] = "gcd", ["general.gcdBarY"] = "gcd",
    ["general.kickReadyOffsetX"] = "kick", ["general.kickReadyOffsetY"] = "kick" }
function Preview.IsPlacementKey(key)
    return PLACEMENT_KEYS[key] ~= nil
end
function Preview.EditorHandle(preview, key)
    local id = PLACEMENT_KEYS[key]
    local p = id and preview and preview[id .. "Placement"]
    return p and p.spec.enabled() and p.bar or nil
end

local function SetBarPoint(p, x, y)
    if p.id == "kick" then
        -- The box keeps the castbar's own anchor; only its offsets follow the drag. The painter re-anchors it only when the saved
        -- offsets differ from the ones it last wrote, so the moving box survives the sample's animation.
        local point, relativeTo, relativePoint = p.frame:GetPoint(1)
        p.frame:SetPoint(point, relativeTo, relativePoint, x, y)
        return
    end
    p.frame:ClearAllPoints()
    p.frame:SetPoint("CENTER", p.preview.castSlot, "CENTER", (x - p.defaultX) * p.ratioX, (y - p.defaultY) * p.ratioY)
end

local function Cancel(p)
    local grip = p and p.drag
    if not grip then return end
    grip:SetScript("OnUpdate", nil)
    grip:UnregisterEvent("PLAYER_REGEN_DISABLED")
    grip.db, grip.general, p.drag = nil, nil, nil
end

local function Active(p) return p.spec.enabled() end
-- The exact X/Y strip: the unit editor's selection bar on the castbar preview (its deps below Save), made on the first pick. It
-- names the picked grip while that grip's placement is live; a release, a hidden canvas or an inactive placement takes it away.
local STRIP
local function SyncStrip(preview)
    local host = preview.editorHost
    local bar, grip = host._msuf2SelectionBar, host._selectedHandle
    if not bar then return end
    local p = grip and grip.placement
    local on = p ~= nil and p.selected == grip and p.canvas.placement == p and Active(p) and not M.IsConfigCombatLocked()
    if not on then host._selectedHandle = nil end
    bar:SetShown(on)
    if on then M.PreviewSelectionBar.Refresh(host) end
end
local function Release(p)
    local drag = p.drag
    if p.id == "kick" and drag then SetBarPoint(p, drag.startX, drag.startY) end
    Cancel(p)
    if p.selected then p.selected.mark:Hide() p.selected = nil end
    if not MSUF.Util.InCombat() then
        p.canvas:SetPropagateKeyboardInput(true)
        p.canvas:EnableKeyboard(false)
    end
    p.canvas.placement = nil
    SyncStrip(p.preview)
end
local function RefreshCanvasPlacement(canvas)
    local p = canvas and canvas.placement
    if not p then return end
    if Active(p) then
        local drag = p.drag
        if p.id == "kick" and drag then SetBarPoint(p, drag.startX, drag.startY) end
        Cancel(p)
    else
        Release(p)
    end
end
function Preview.RefreshPlacement(preview)
    RefreshCanvasPlacement(preview.timerCanvas)
    RefreshCanvasPlacement(preview.castRow)
end
local function Restore(grip)
    local p = grip.placement
    if p.drag ~= grip then return end
    Cancel(p)
    -- The box painter leaves an unchanged saved offset alone, so the cancelled box is put back here.
    if p.id == "kick" then SetBarPoint(p, grip.startX, grip.startY) end
    if Active(p) and p.canvas:IsVisible() then p.preview:Refresh() end
end

local function SameSelection(grip)
    local p = grip.placement
    return p.drag == grip and Active(p) and p.canvas.placement == p and p.canvas:IsVisible()
        and grip.db == MSUF.Castbars.Config.Source(false) and grip.db.general == grip.general
        and not M.IsConfigCombatLocked() and not MSUF.Util.InCombat()
end

local function Clamp(value, bound) return math.max(-bound, math.min(bound, value)) end
local function Offset(start, delta, bound)
    if delta == 0 then return start end
    return Clamp(start + math.floor(delta + 0.5), bound)
end
local function Title(grip) return grip.placement.spec.title end

local function Move(grip)
    if not SameSelection(grip) then Restore(grip) return end
    local p = grip.placement
    local cx, cy = GetCursorPosition()
    local dx, dy = (cx - grip.cx) / grip.scale, (cy - grip.cy) / grip.scale
    local x = Offset(grip.startX, dx / p.ratioX, p.xMax)
    local y = Offset(grip.startY, dy / p.ratioY, p.yMax)
    if x == grip.x and y == grip.y then return end
    grip.x, grip.y = x, y
    SetBarPoint(p, x, y)
end

local function ReadPosition(grip) return grip.placement.spec.read() end

local function Pick(grip)
    local p, canvas = grip.placement, grip.placement.canvas
    if M.IsConfigCombatLocked() or canvas.placement ~= p or not Active(p) then return end
    if p.selected then p.selected.mark:Hide() end
    p.selected = grip
    grip.mark:Show()
    canvas:EnableKeyboard(true)
    canvas:SetPropagateKeyboardInput(true)
    local host = p.preview.editorHost
    if not host._msuf2SelectionBar then
        local bar = M.PreviewSelectionBar.Create(host, STRIP)
        bar:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 8, 8)
        bar:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -8, 8)
        -- Above the grips, which sit over the dragged frames.
        bar:SetFrameLevel(host:GetFrameLevel() + 100)
    end
    host._selectedHandle = grip
    SyncStrip(p.preview)
end
-- A search reveal picks the grip and puts the cursor in the strip's field of the row's axis (every placement key ends in X or Y).
function Preview.FocusPlacement(grip, key)
    Pick(grip)
    local bar = key and grip.placement.selected == grip and grip.preview.editorHost._msuf2SelectionBar
    local edit = bar and (key:sub(-1):lower() == "x" and bar.editX or bar.editY)
    if edit and edit:IsVisible() and edit:IsEnabled() then edit:SetFocus() end
end

local function Start(grip)
    local p, db = grip.placement, MSUF.Castbars.Config.Source(false)
    if not db or not db.general or M.IsConfigCombatLocked() or MSUF.Util.InCombat() then return end
    if p.canvas.placement ~= p or p.drag or not Active(p) or not p.canvas:IsVisible() then return end
    Pick(grip)
    grip.db, grip.general = db, db.general
    grip.cx, grip.cy = GetCursorPosition()
    grip.scale = p.frame:GetEffectiveScale()
    grip.startX, grip.startY = ReadPosition(grip)
    grip.x, grip.y, p.drag = grip.startX, grip.startY, grip
    grip:RegisterEvent("PLAYER_REGEN_DISABLED")
    grip:SetScript("OnUpdate", Move)
end

local function Save(grip, x, y)
    local p = grip.placement
    return M.RunWithHistory(M.TranslatedHistoryLabel(M.Tr(Title(grip))), "menu:timer-position:" .. p.id .. ":bar", function()
        return p.spec.save(x, y)
    end)
end
-- A typed, stepped or nudged position of the picked grip: kept in its range, saved as a drag is (one undo step).
local function Write(grip, x, y)
    local p = grip.placement
    if p.selected ~= grip or p.drag or not Active(p) or M.IsConfigCombatLocked() or MSUF.Util.InCombat() then return false end
    Save(grip, Clamp(x, p.xMax), Clamp(y, p.yMax))
    p.preview:Refresh()
    return true
end
STRIP = {
    OpenSettings = false, ResetOffsets = false, HandleLabel = Title,
    Tr = function(value) return M.Tr(value) end,
    ReadOffsets = function(_, grip) return ReadPosition(grip) end,
    WriteOffsets = function(_, grip, x, y) return Write(grip, x, y) end,
    NudgeDelta = function(host, dx, dy)
        local grip = host._selectedHandle
        local x, y = ReadPosition(grip)
        return Write(grip, x + dx, y + dy)
    end,
}

local function Finish(grip)
    if not SameSelection(grip) then Restore(grip) return end
    Move(grip)
    local preview = grip.preview
    Cancel(grip.placement)
    if grip.x ~= grip.startX or grip.y ~= grip.startY then
        Save(grip, grip.x, grip.y)
    end
    preview:Refresh()
end

local function KeyDown(canvas, key)
    if M.IsConfigCombatLocked() or MSUF.Util.InCombat() then return end
    canvas:SetPropagateKeyboardInput(true)
    local p, h = canvas.placement, M.PreviewHelpers
    if not p or not p.selected or not Active(p) or h.IsTextInputFocused() or not canvas:IsVisible() then return end
    if M.Widgets.IsDropdownOpen() or M.Widgets.IsColorContextPickerOpen() or (ColorPickerFrame and ColorPickerFrame:IsShown()) then return end
    if key == "ESCAPE" and p.drag then
        Restore(p.drag)
    else
        local dx, dy = h.KeyDelta(key)
        if not dx or p.drag then return end
        local x, y = ReadPosition(p.selected)
        local step = h.NudgeStep()
        Write(p.selected, x + dx * step, y + dy * step)
    end
    canvas:SetPropagateKeyboardInput(false)
end

local function HideTooltip(grip)
    if GameTooltip and GameTooltip:IsOwned(grip) then GameTooltip:Hide() end
end
local function CreateGrip(p)
    local frame = p.frame
    local grip = CreateFrame("Button", nil, frame)
    grip.placement, grip.preview = p, p.preview
    grip:SetFrameLevel(frame:GetFrameLevel() + 8)
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart", Start)
    grip:SetScript("OnDragStop", Finish)
    grip:SetScript("OnEvent", Restore)
    grip:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" then Restore(self) elseif button == "LeftButton" then Pick(self) end
    end)
    grip:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(M.Tr(Title(self)))
            GameTooltip:AddLine(M.Tr("Drag to move. Arrow keys nudge."), 0.82, 0.82, 0.82, true)
            GameTooltip:Show()
        end
    end)
    grip:SetScript("OnLeave", HideTooltip)
    grip:SetScript("OnHide", HideTooltip)
    local hover = grip:CreateTexture(nil, "HIGHLIGHT")
    local c = M.Theme.colors.accent
    hover:SetColorTexture(c[1], c[2], c[3], 0.20)
    hover:SetAllPoints()
    local mark = grip:CreateTexture(nil, "OVERLAY")
    mark:SetColorTexture(c[1], c[2], c[3], 0.9)
    mark:SetPoint("BOTTOMLEFT")
    mark:SetPoint("BOTTOMRIGHT")
    mark:SetHeight(1)
    mark:Hide()
    grip.mark = mark
    return grip
end

local function CreatePlacement(preview, frame, canvas, xMax, yMax, spec)
    local p = { preview = preview, frame = frame, canvas = canvas, xMax = xMax, yMax = yMax, spec = spec }
    p.bar = CreateGrip(p)
    p.bar:SetAllPoints(frame)
    frame:SetClampedToScreen(false)
    if not canvas:GetScript("OnKeyDown") then
        canvas:SetScript("OnKeyDown", KeyDown)
        canvas:EnableKeyboard(false)
        canvas:HookScript("OnHide", function(self) if self.placement then Release(self.placement) end end)
    end
    return p
end
local function Layout(p, spanX, spanY, x, y)
    local canvas = p.canvas
    canvas.placement = p
    local w, h = math.max(1, canvas:GetWidth()), math.max(1, canvas:GetHeight())
    -- The canvas is centered on the normal cast slot. The bar's own
    -- factory position belongs in that slot. Use the farthest legal offset
    -- to fit the complete range with the same drag sensitivity on both sides.
    local scale = math.min(1, w * 0.82 / spanX, h * 0.7 / spanY)
    p.frame:SetScale(scale)
    p.ratioX = math.max(1, w / scale - spanX - 12) / (2 * (p.xMax + math.abs(p.defaultX)))
    p.ratioY = math.max(1, h / scale - spanY - 12) / (2 * (p.yMax + math.abs(p.defaultY)))
    SetBarPoint(p, x, y)
    SyncStrip(p.preview)
end
function Preview.LayoutEditorGCD(preview, frame, canvas, spec)
    local p = preview.gcdPlacement
    if not p then
        p = CreatePlacement(preview, frame, canvas, spec.xMax, spec.yMax, spec)
        p.id, preview.gcdPlacement = "gcd", p
        p.defaultX, p.defaultY = spec.defaultX, spec.defaultY
    end
    local inset = spec.insetLeft and spec.insetLeft() or 0
    Layout(p, math.max(1, frame:GetWidth() + inset * 2), math.max(1, frame:GetHeight()), spec.read())
end
-- The interrupt-ready box of the castbar sample ("box" style): its grip is made the first time the box is drawn, on that box.
-- Offsets are castbar pixels, so one cursor pixel at the box's scale is one step.
function Preview.LayoutEditorKick(preview)
    local box, spec = preview.frame and preview.frame.kickReadyBox, preview.kickPlacementSpec
    if box and box:IsShown() and spec.styled() then
        local p = box._msuf2Placement
        if not p then
            p = CreatePlacement(preview, box, preview.castRow, spec.xMax, spec.yMax, spec)
            p.id, p.ratioX, p.ratioY, box._msuf2Placement = "kick", 1, 1, p
        end
        local old = preview.castRow and preview.castRow.placement
        if old and old ~= p then Release(old) end
        preview.kickPlacement, preview.castRow.placement = p, p
    elseif preview.castRow and preview.castRow.placement then
        Release(preview.castRow.placement)
        return
    end
    SyncStrip(preview)
end
