-- The timer sample is the same bar the game paints. Only these three mouse
-- surfaces and the projection from screen offsets into the editor are menu-owned.
local _, MSUF = ...
local M, Bars = MSUF.MSUF2, MSUF.TimerBars
local Preview = M.TimerBarPreview
local fields = { x = "bar", y = "bar", labelX = "label", labelY = "label", timeX = "time", timeY = "time" }
local textLabels = { label = "Timer label position", time = "Timer time position" }

local function PlacementKey(key)
    if type(key) ~= "string" then return end
    if key == "general.gcdBarX" or key == "general.gcdBarY" then return "bar", "gcd" end
    if key == "general.kickReadyOffsetX" or key == "general.kickReadyOffsetY" then return "bar", "kick" end
    local id, field = key:match("^general%.castbarTimers%.([^.]+)%.([^.]+)$")
    if id and Bars.States[id] then return fields[field], id end
end
function Preview.IsPlacementKey(key)
    return PlacementKey(key) ~= nil
end
function Preview.EditorHandle(preview, key)
    local part, id = PlacementKey(key)
    if id == "gcd" or id == "kick" then
        local p = preview and preview[id .. "Placement"]
        return p and p.spec.enabled() and p.bar or nil
    end
    if part and preview and preview.layoutUnit == "timers" and preview.timerKind == id and preview.timerPlacement then
        return preview.timerPlacement[part]
    end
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

local function AlignTextGrip(grip, fs)
    local justify = fs._msufCastbarAnchorJustify or (grip.part == "time" and "RIGHT" or "LEFT")
    grip:ClearAllPoints()
    grip:SetPoint(justify, fs, justify)
    -- The name's FontString spans most of the bar to support truncation. Grab
    -- its painted text only, leaving the rest of the bar available to drag.
    grip:SetSize(math.max(10, math.min(fs:GetStringWidth(), math.max(10, fs:GetWidth()))), math.max(10, fs:GetStringHeight()))
end

local function Cancel(p)
    local grip = p and p.drag
    if not grip then return end
    grip:SetScript("OnUpdate", nil)
    grip:UnregisterEvent("PLAYER_REGEN_DISABLED")
    grip.db, grip.general, p.drag = nil, nil, nil
end

local function Active(p)
    if p.spec then return p.spec.enabled() end
    return p.preview.layoutUnit == "timers" and p.preview.timerKind == p.id
end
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
    Cancel(p)
    if p.selected then p.selected.mark:Hide() p.selected = nil end
    if not MSUF.Util.InCombat() then
        p.canvas:SetPropagateKeyboardInput(true)
        p.canvas:EnableKeyboard(false)
    end
    p.canvas.placement = nil
    SyncStrip(p.preview)
end
function Preview.RefreshPlacement(preview)
    local p = preview.timerCanvas.placement
    if not p then return end
    if Active(p) then Cancel(p) else Release(p) end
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
-- A bar moves inside its placement's range; a timer's label and time inside the renderer's text range.
local function Bounds(grip)
    local p = grip.placement
    if grip.part == "bar" then return p.xMax, p.yMax end
    return 300, 300
end
local function Title(grip)
    local p = grip.placement
    return p.spec and p.spec.title or textLabels[grip.part] or Bars.Labels[p.id]
end

local function Move(grip)
    if not SameSelection(grip) then Restore(grip) return end
    local preview, part = grip.preview, grip.part
    local sample, p = preview.timerSample, grip.placement
    local cx, cy = GetCursorPosition()
    local dx, dy = (cx - grip.cx) / grip.scale, (cy - grip.cy) / grip.scale
    local bar = part == "bar"
    local xMax, yMax = Bounds(grip)
    local x = Offset(grip.startX, dx / (bar and p.ratioX or 1), xMax)
    local y = Offset(grip.startY, dy / (bar and p.ratioY or 1), yMax)
    if x == grip.x and y == grip.y then return end
    grip.x, grip.y = x, y
    if bar then
        SetBarPoint(p, x, y)
    else
        sample[part .. "Position"], sample[part .. "X"], sample[part .. "Y"] = grip.position, x, y
        Bars.RefreshMenuPreviewText(sample)
        Preview.Animate(preview)
        AlignTextGrip(p.label, sample.frame.castText)
        AlignTextGrip(p.time, sample.frame.timeText)
    end
end

local function ReadPosition(grip)
    local preview, part = grip.preview, grip.part
    if grip.placement.spec then return grip.placement.spec.read() end
    local sample = preview.timerSample
    if part == "bar" then return sample.x, sample.y end
    local time = part == "time"
    local fs = time and sample.frame.timeText or sample.frame.castText
    local position = fs._msufCastbarAnchorPosition or (time and "RIGHT" or "LEFT")
    if sample[part .. "Position"] ~= "" then return sample[part .. "X"], sample[part .. "Y"], position end
    -- Own time offsets are relative to the renderer's two-pixel inset.
    local g = sample.textSource
    local x = time and ((tonumber(g.castbarPlayerTimeOffsetX) or -2) + 2) or (tonumber(g.castbarPlayerTextOffsetX) or 0)
    return x, tonumber(g[time and "castbarPlayerTimeOffsetY" or "castbarPlayerTextOffsetY"]) or 0, position
end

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
    grip.startX, grip.startY, grip.position = ReadPosition(grip)
    grip.x, grip.y, p.drag = grip.startX, grip.startY, grip
    grip:RegisterEvent("PLAYER_REGEN_DISABLED")
    grip:SetScript("OnUpdate", Move)
end

local function Save(grip, x, y, position)
    local p, part = grip.placement, grip.part
    local id, spec = p.id, p.spec
    return M.RunWithHistory(M.TranslatedHistoryLabel(M.Tr(Title(grip))), "menu:timer-position:" .. id .. ":" .. part, function()
        if spec then return spec.save(x, y) end
        if part == "bar" then return Bars.SavePosition(id, x, y, true) end
        return Bars.SaveTextPosition(id, part, position, x, y)
    end)
end
-- A typed, stepped or nudged position of the picked grip: kept in its range, saved as a drag is (one undo step).
local function Write(grip, x, y)
    local p = grip.placement
    if p.selected ~= grip or p.drag or not Active(p) or M.IsConfigCombatLocked() or MSUF.Util.InCombat() then return false end
    local _, _, position = ReadPosition(grip)
    local xMax, yMax = Bounds(grip)
    Save(grip, Clamp(x, xMax), Clamp(y, yMax), position)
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
        Save(grip, grip.x, grip.y, grip.position)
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
    elseif key == "TAB" and p.label and not p.drag then
        local nextPart = p.selected == p.bar and "label" or p.selected == p.label and "time" or "bar"
        Pick(p[nextPart])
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
local function CreateGrip(p, part)
    local frame = p.frame
    local grip = CreateFrame("Button", nil, frame)
    grip.placement, grip.preview, grip.part = p, p.preview, part
    grip:SetFrameLevel(frame:GetFrameLevel() + (part == "bar" and 8 or 9))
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

-- A label can be 300 px outside its bar on an upgraded profile. Reserve its
-- actual extent on both sides so even the outermost bar offsets stay editable.
local function Extents(grip, fs, halfW, halfH)
    local _, _, relative, x, y = fs:GetPoint(1)
    if not relative then return halfW, halfH end
    local w, h = grip:GetWidth(), grip:GetHeight()
    local farX = math.abs(x or 0) + w / 2
    if relative == "LEFT" then farX = math.abs(-halfW + (x or 0) + w / 2) + w / 2 end
    if relative == "RIGHT" then farX = math.abs(halfW + (x or 0) - w / 2) + w / 2 end
    local farY = math.abs(y or 0) + h / 2
    if relative == "TOP" then farY = math.abs(halfH + (y or 0) + h / 2) + h / 2 end
    if relative == "BOTTOM" then farY = math.abs(-halfH + (y or 0) - h / 2) + h / 2 end
    return farX, farY
end

local function CreatePlacement(preview, frame, canvas, xMax, yMax, spec)
    local p = { preview = preview, frame = frame, canvas = canvas, xMax = xMax, yMax = yMax, spec = spec }
    p.bar = CreateGrip(p, "bar")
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
    -- The canvas is centered on the normal cast slot. Each timer's own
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
        preview.kickPlacement, preview.castRow.placement = p, p
    end
    SyncStrip(preview)
end
function Preview.LayoutEditorTimer(preview)
    local sample = preview.timerSample
    local frame, p = sample.frame, preview.timerPlacement
    if not p then
        p = CreatePlacement(preview, frame, preview.timerCanvas, 2000, 1200)
        p.label, p.time = CreateGrip(p, "label"), CreateGrip(p, "time")
        preview.timerPlacement = p
    end
    p.id = sample.id
    p.defaultX, p.defaultY = Bars.Default(p.id, "x"), Bars.Default(p.id, "y")
    AlignTextGrip(p.label, frame.castText)
    AlignTextGrip(p.time, frame.timeText)
    local halfW, halfH = frame:GetWidth() / 2, frame:GetHeight() / 2
    local lx, ly = Extents(p.label, frame.castText, halfW, halfH)
    local tx, ty = Extents(p.time, frame.timeText, halfW, halfH)
    Layout(p, math.max(1, halfW, lx, tx) * 2, math.max(1, halfH, ly, ty) * 2, sample.x, sample.y)
end
