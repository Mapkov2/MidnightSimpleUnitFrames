local _, MSUF = ...
local M = MSUF.MSUF2
local Routes = M.EditorPreviewRoutes
local EditorPreview = {}
M.EditorPreview = EditorPreview

local owner, scope, onSelect
local groupTextPart = { hp = "Health text", power = "Power text" }
local function UnitScope(key)
    if not key then return end
    return key:match("^(boss)%d+$") or key:match("^(arena)%d+$") or key
end

local function Rule(routes, section, key)
    local default
    for _, route in ipairs(routes or {}) do
        if route[1] == section then
            if route[2] == key then return route[3] end
            if route[2] == "" then default = route[3] end
        end
    end
    return default
end

function EditorPreview.Attach(box, tab, selectPart)
    assert(not box or type(selectPart) == "function", "editor preview requires a selection callback")
    owner, scope, onSelect = box, tab, selectPart
end

function EditorPreview.Detach(box)
    if owner == box then EditorPreview.Attach(nil) end
end

function EditorPreview.PartForHandle(handle)
    if not handle then return end
    local preview = MSUF.UFPreview
    if handle._fields then
        local box = handle._preview or preview.active
        local tab = box == owner and scope or UnitScope(box and box.key)
        -- A handle's part depends on its own fields and the tab only; the part picks scan every shown handle.
        if handle._msuf2PartTab == tab then
            if handle._msuf2Part then return tab, handle._msuf2Part end
            return
        end
        local section = preview.ResolveUnitHandleSection(handle, box and box.key)
        local part = Rule(Routes.unit[tab], section, handle._key)
        if M.UnitEditorSections then part = M.UnitEditorSections.HandlePart(tab, part, section, handle._key) end
        handle._msuf2PartTab, handle._msuf2Part = tab, part or false
        if part then return tab, part end
    elseif handle._sectionKey then
        local tab = M.GroupPreviewModel.CurrentScope()
        local part = groupTextPart[handle._cfgTextKind] or Rule(Routes.group[tab], handle._sectionKey, handle._key)
        if part then return tab, part end
    end
end

function EditorPreview.Open(box, handle, source)
    if not (owner and owner == box and onSelect) then return false end
    local tab, part = EditorPreview.PartForHandle(handle)
    return part ~= nil and onSelect(tab, part, handle, source) ~= false
end

-- The preview and Edit Mode shortcuts both open the size control of the picked text slot.
function EditorPreview.TextSlotSetting(part, slot)
    if not (part and slot) then return end
    for _, row in ipairs(part.settings) do
        if row.textSlot == slot and row.control:match("%.slot%.size$") then return row end
    end
end

-- Keep the preview's current drag selection while the inspector shows its text size.
function EditorPreview.InspectPart(ui, part, handle, source)
    local kind, slot, sizeRow
    if handle._cfgTextKind then
        kind, slot = handle._cfgTextKind, handle._cfgTextSlot
    elseif handle._fields then
        kind, slot = MSUF.UFPreviewViewHandles.PreviewTextKindSlotForKey(handle._key)
    end
    if kind == "hp" or kind == "power" then
        if not slot and source == "click" and handle._slotRegions then
            slot = M.PreviewHelpers.TextSlotAtCursor(handle._slotRegions)
        end
        sizeRow = EditorPreview.TextSlotSetting(ui.partByKey[part], slot)
        if sizeRow then ui.inspectorPanel:SetVerticalScroll(0) end
    end
    local selected = ui:SelectPart(part, false, sizeRow, sizeRow and "basics")
    -- A pick from the preview does not go through adapter.Select: the sample layers follow the inspected part here.
    if selected then EditorPreview.SyncSampleLayers(owner, part) end
    return selected
end

local function FindHandle(box, group, key)
    if group then return box._handles[key] end
    return MSUF.UFPreviewSelection.FindHandle(box, key)
end

local function Matches(tab, part, handle)
    if not handle or handle._msufPlaced == false or handle:IsShown() == false then return false end
    local handleTab, handlePart = EditorPreview.PartForHandle(handle)
    return tab == handleTab and part == handlePart
end

-- The editors hide the zoom bar and show the frame at Fit, which can be too small to judge an effect on a bar. A part
-- picked from the list is shown zoomed in, centred on its element: the element's larger side fills PART_SHARE of the canvas,
-- at least PART_STEP times what Fit shows, and never past the zoom bar's end (PartZoom). So a wide bar, a text and a row of
-- icons are all clearly readable whatever the size of the preview or its Fit. That view is a transform of what is already
-- drawn, because the zoom call renders the whole frame again (about 450k VM instructions): the frame, castbar, class power and
-- the shown handles are scaled around the canvas centre and moved. The zoom state (_manualZoom, pan) is set too, so the next
-- real render draws the same view; every render puts the frames back first (ClearView), and a handle drag or canvas drag
-- renders first (Materialize). Fit comes back through EditorPreview.Fit. A zoom the player set is left alone.
-- The frames and their zoomed values stay in box._msuf2OverlayData while no render changed them, so Whole frame and back to a
-- part measures nothing again (ov.valid).
local PART_SHARE, PART_STEP, ZOOM_REASON = 0.55, 1.5, "EDITOR_PART_ZOOM"
local floor, max = math.floor, math.max
local ANCHOR_X = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local ANCHOR_Y = { BOTTOM = 0, BOTTOMLEFT = 0, BOTTOMRIGHT = 0, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, TOP = 1, TOPLEFT = 1, TOPRIGHT = 1 }

-- One frame of the view. A frame anchored to the canvas needs its offset moved as well as its scale (its position is
-- measured from the canvas, which does not scale); a frame anchored to something drawn follows that frame.
local function AddViewFrame(ov, frame, canvas, checkAnchor)
    local n = ov.n + 1
    ov.n, ov.item[n], ov.rel[n] = n, frame, false
    ov.scale[n] = frame:GetScale()
    if checkAnchor and frame:GetNumPoints() == 1 then
        local point, rel, relPoint, x, y = frame:GetPoint(1)
        if rel == canvas then
            ov.rel[n], ov.point[n], ov.relPoint[n], ov.x[n], ov.y[n] = rel, point, relPoint, x or 0, y or 0
            ov.ax[n], ov.ay[n] = (ANCHOR_X[relPoint] or 0.5) * ov.cw, (ANCHOR_Y[relPoint] or 0.5) * ov.ch
        end
    end
end

-- The offset a canvas-anchored frame needs for the view panned by (panX, panY): the point (ax, ay) of the canvas stays, the
-- frame's own distance from the frame centre (mx, my) grows by k, and the frame centre sits at the canvas centre plus the pan.
local function OffsetViewFrame(ov, i, panX, panY)
    local scale, grow = ov.scale[i], 1 / ov.k - 1
    ov.zx[i] = ov.x[i] + ((ov.cw / 2 - ov.ax[i]) * grow + panX / ov.k - ov.mx) / scale
    ov.zy[i] = ov.y[i] + ((ov.ch / 2 - ov.ay[i]) * grow + panY / ov.k - ov.my) / scale
end

local function PlaceViewFrame(ov, i)
    local frame = ov.item[i]
    frame:ClearAllPoints()
    frame:SetPoint(ov.point[i], ov.rel[i], ov.relPoint[i], ov.zx[i], ov.zy[i])
end

-- The centre of a frame or region, measured from the canvas centre in canvas units.
local function CentreFromCanvas(target, canvas)
    local tx, ty = target:GetCenter()
    local vx, vy = canvas:GetCenter()
    if not (tx and ty and vx and vy) then return end
    local ratio = target:GetEffectiveScale() / canvas:GetEffectiveScale()
    return tx * ratio - vx, ty * ratio - vy
end

-- The frames the view moves, as the last render drew them.
local function MeasureView(box)
    local canvas, mock = box.canvas, box.mock
    local ov = box._msuf2OverlayData
    if not ov then
        ov = { item = {}, rel = {}, scale = {}, zscale = {}, point = {}, relPoint = {}, x = {}, y = {}, ax = {}, ay = {}, zx = {}, zy = {} }
        box._msuf2OverlayData = ov
    end
    local _, _, _, mx, my = mock:GetPoint(1)
    ov.n, ov.base, ov.cw, ov.ch, ov.mx, ov.my, ov.target = 0, 1 / box._mockScale, canvas:GetWidth(), canvas:GetHeight(), mx or 0, my or 0, nil
    AddViewFrame(ov, mock, canvas, true)
    AddViewFrame(ov, mock.cast, canvas, false)
    AddViewFrame(ov, mock.classPower, canvas, false)
    local samples = mock.cast._featureSamples
    local gcd = samples and samples.gcd
    if gcd and gcd:IsShown() then AddViewFrame(ov, gcd, canvas, not gcd._msufDetachedGCD) end
    local handles = box.handles
    for i = 1, #handles do
        local handle = handles[i]
        if handle:IsShown() then AddViewFrame(ov, handle, canvas, handle._msufPreviewPanFollower == true) end
    end
    ov.valid = true
    return ov
end

-- The zoom that shows target clearly: its larger side takes PART_SHARE of the canvas, but at least PART_STEP times Fit, and
-- not past the zoom bar's end. The size is read from the layout the last render drew, which is Fit.
local function PartZoom(box, target)
    local canvas, fit = box.canvas, box._mockScale
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    local zoom = fit * PART_STEP
    if width > 0 and height > 0 then
        local ratio = target:GetEffectiveScale() / canvas:GetEffectiveScale()
        local side = max(target:GetWidth() * ratio / width, target:GetHeight() * ratio / height)
        if side > 0 then zoom = max(zoom, fit * PART_SHARE / side) end
    end
    return MSUF.UFPreviewZoomPan.Clamp(zoom)
end

-- The frames of the view at the zoom PartZoom chose: k times the scale of the layout the last render drew.
local function SetViewZoom(ov, zoom)
    ov.zoom, ov.k = zoom, zoom * ov.base
    for i = 1, ov.n do ov.zscale[i] = ov.scale[i] * ov.k end
end

-- Draws the zoomed frames held in ov and sets the zoom state a render would draw the same view from.
local function DrawView(box, ov, target, panX, panY)
    ov.target, ov.panX, ov.panY = target, panX, panY
    box._manualZoom, box._zoomPanX, box._zoomPanY = ov.zoom, panX, panY
    box._msuf2ZoomLockDefaultPending, box._msuf2ZoomLockIsDefault, box._msuf2ZoomLockDefaultDropped = nil, nil, nil
    box._msuf2PartZoom, box._msuf2Overlay = true, true
    for i = 1, ov.n do
        ov.item[i]:SetScale(ov.zscale[i])
        if ov.rel[i] then PlaceViewFrame(ov, i) end
    end
end

-- Zooms onto target from the layout the last render drew (Fit).
local function ViewIn(box, target)
    local ov = box._msuf2OverlayData
    if ov and ov.valid and ov.target == target then
        DrawView(box, ov, target, ov.panX, ov.panY)
        return true
    end
    local cx, cy = CentreFromCanvas(target, box.canvas)
    if not cx then return false end
    if not (ov and ov.valid) then ov = MeasureView(box) end
    SetViewZoom(ov, PartZoom(box, target))
    local panX, panY = floor(ov.k * (ov.mx - cx) + 0.5), floor(ov.k * (ov.my - cy) + 0.5)
    for i = 1, ov.n do
        if ov.rel[i] then OffsetViewFrame(ov, i, panX, panY) end
    end
    DrawView(box, ov, target, panX, panY)
    return true
end

-- Back to the layout the last render drew (what Fit shows) without drawing anything.
local function RestoreView(box, ov)
    for i = 1, ov.n do
        local frame = ov.item[i]
        frame:SetScale(ov.scale[i])
        if ov.rel[i] then
            frame:ClearAllPoints()
            frame:SetPoint(ov.point[i], ov.rel[i], ov.relPoint[i], ov.x[i], ov.y[i])
        end
    end
    box._msuf2Overlay = nil
end

-- A render is about to change what the frames show: the view does not hold any more. The render draws the zoom state, which
-- still looks at ov.target, so the part picked again needs no Fit render first (Focus).
function EditorPreview.ClearView(box)
    local ov = box._msuf2OverlayData
    if box._msuf2Overlay then RestoreView(box, ov) end
    ov.valid = nil
end

-- A render, handle drag or canvas drag needs the real layout: draw the zoom state the transform stands for.
function EditorPreview.Materialize(box)
    local ov = box._msuf2OverlayData
    if not ov then return end
    ov.valid, ov.target = nil, nil
    if box._msuf2Overlay then MSUF.UFPreview.Refresh(box, ZOOM_REASON) end
end

-- A part change leaves the view alone in combat (the selection is frozen then); Esc, the player's own key, passes force.
-- renderFollows: the caller renders at once (Focus with a queued render), so a zoom the last render drew only sets Fit's state.
function EditorPreview.Fit(box, force, renderFollows)
    if not (box and box._msuf2PartZoom) or not (force or not M.IsConfigCombatLocked()) then return end
    local overlay = box._msuf2Overlay
    if not (overlay or renderFollows) then return MSUF.UFPreviewZoomPan.SetZoom(box, nil, ZOOM_REASON) end
    if overlay then
        RestoreView(box, box._msuf2OverlayData)
    else
        -- The rest of the state SetZoom sets for Fit; the render that follows updates the zoom bar.
        box._msuf2ZoomLockDefaultPending, box._msuf2ZoomLockIsDefault, box._msuf2ZoomLockDefaultDropped = nil, nil, nil
    end
    box._manualZoom, box._zoomPanX, box._zoomPanY, box._msuf2PartZoom = nil, 0, 0, nil
end

-- A new scope draws its own frame in the render that follows: only the state goes back to Fit.
function EditorPreview.Release(box)
    EditorPreview.ClearMark(box)
    if not box._msuf2PartZoom then return end
    if box._msuf2Overlay then RestoreView(box, box._msuf2OverlayData) end
    box._manualZoom, box._zoomPanX, box._zoomPanY, box._msuf2PartZoom = nil, 0, 0, nil
end

-- Group previews keep their Fit: their zoom starts above 100 % and their layouts are not the unit frame's.
-- Every part has its own zoom, so a part picked while another one is zoomed goes back to Fit first (no render while the view is
-- a transform), then zooms onto its own element.
local function Placed(target) return target.IsShown and target:IsShown() and target._msufPlaced ~= false end
function EditorPreview.Focus(box, target)
    if box._handles or box._msuf2NoZoom or M.IsConfigCombatLocked() or not box._mockScale or not Placed(target) then
        return target
    end
    if box._msuf2PartZoom then
        if box._msuf2OverlayData.target == target then return target end
        EditorPreview.Fit(box, nil, box._refreshQueued)
    elseif box._manualZoom ~= nil then
        return target
    end
    -- A render this pick queued (aura samples, class resource extras) would draw the zoom state, with a scene refresh the Fit
    -- layout does not need: it runs now, at Fit, and the zoom is a transform of it. It is also the Fit render above.
    if box._refreshQueued then
        MSUF.UFPreview.RequestRefreshForBox(box, "OPTIONS_APPLY_DB_IMMEDIATE")
        if not Placed(target) then return target end
    end
    ViewIn(box, target)
    return target
end

-- Shown by state: the frame and every parent hold their Shown flag. The client's IsVisible trails a parent's Show by a frame, so a
-- check made inside that Show (the preview column coming back from a list tool) would call a shown preview hidden. A frame that is
-- visible is shown whatever the lag, so only a frame that is not visible needs the walk.
function EditorPreview.Shown(frame)
    if frame and frame:IsVisible() then return true end
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end

-- A part without a position of its own (the bars, prediction, the frame itself) draws on a region of the frame. Picking it marks
-- that region, with the part's name, where a part with a handle shows the handle. "" is the frame.
local PREDICTION = { "healPredictionBar", "incomingHealBar", "absorbBar", "healAbsorbBar", "hpBar" }
local WHOLE, BORDER = { "" }, { "MSUFBorderOverlay", "" }
local REGION_PARTS = {
    ["Whole frame"] = WHOLE, ["Whole group"] = WHOLE, ["Member frame"] = WHOLE, Highlights = WHOLE, ["Focus Highlight"] = WHOLE,
    ["Target Highlight"] = WHOLE, ["Boss target border"] = WHOLE, ["Range fade"] = WHOLE, ["Corner indicators"] = WHOLE,
    ["Debuff Stripe"] = WHOLE, ["Spell indicators"] = WHOLE, ["Name bar"] = WHOLE,
    ["Borders and highlights"] = BORDER, ["Frame Outline"] = BORDER, ["Group Border"] = BORDER,
    Health = { "hpBar" }, Textures = { "hpBar" }, Power = { "powerBar" }, ["Healer mana bars"] = { "powerBar" },
    ["Show power bar border"] = { "powerBar" },
    ["Absorb and heal prediction"] = PREDICTION, ["Heal Prediction"] = PREDICTION,
    ["Absorb (negative)"] = { "healAbsorbBar", "hpBar" }, ["Absorb (positive)"] = { "absorbBar", "overAbsorbGlow", "hpBar" },
    Dispel = { "_msufSceneDispelOverlay", "hpBar" }, ["Dispel Overlay"] = { "_msufSceneDispelOverlay", "hpBar" },
    ["Dispel Symbol"] = { "_msufSceneDispelSymbol", "hpBar" },
    -- Drawn by the resource extras painter (ResourceExtrasPreview PaintBars) while the profile has them on.
    ["Extra health bar"] = { "_msufSceneExtraHealth" }, ["Alt mana bar"] = { "_msufSceneAltMana" },
}
local MARK_COLOR = { 0.35, 0.78, 1 }
local function BuildMark(host)
    local mark = CreateFrame("Frame", nil, host)
    mark:EnableMouse(false)
    local r, g, b = MARK_COLOR[1], MARK_COLOR[2], MARK_COLOR[3]
    mark.fill = mark:CreateTexture(nil, "ARTWORK")
    mark.fill:SetAllPoints(mark)
    mark.fill:SetColorTexture(r, g, b, 0.18)
    local top, bottom = mark:CreateTexture(nil, "OVERLAY"), mark:CreateTexture(nil, "OVERLAY")
    local left, right = mark:CreateTexture(nil, "OVERLAY"), mark:CreateTexture(nil, "OVERLAY")
    for _, edge in ipairs({ top, bottom, left, right }) do edge:SetColorTexture(r, g, b, 0.95) end
    top:SetPoint("TOPLEFT", mark, "TOPLEFT") top:SetPoint("TOPRIGHT", mark, "TOPRIGHT") top:SetHeight(2)
    bottom:SetPoint("BOTTOMLEFT", mark, "BOTTOMLEFT") bottom:SetPoint("BOTTOMRIGHT", mark, "BOTTOMRIGHT") bottom:SetHeight(2)
    left:SetPoint("TOPLEFT", mark, "TOPLEFT") left:SetPoint("BOTTOMLEFT", mark, "BOTTOMLEFT") left:SetWidth(2)
    right:SetPoint("TOPRIGHT", mark, "TOPRIGHT") right:SetPoint("BOTTOMRIGHT", mark, "BOTTOMRIGHT") right:SetWidth(2)
    mark.label = mark:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mark.label:SetPoint("TOPLEFT", mark, "TOPLEFT", 4, -4)
    mark.label:SetTextColor(r, g, b)
    mark:Hide()
    return mark
end
local function HideMark(box)
    local mark = box._msuf2RegionMark
    if mark and mark:IsShown() then mark:Hide() end
end
-- A new pick, a handle selection or a new scope: the mark and the part it follows both go, and so does the part the bar names.
local function ClearMark(box)
    box._msuf2MarkedPart = nil
    HideMark(box)
    local bar = box._msuf2SelectionBar
    if bar then bar.partName = nil end
end
EditorPreview.ClearMark = ClearMark
-- The first region of the list that is on show; a prediction or absorb bar is marked where it fills (its bar texture). The last
-- entry, hpBar, is what is left when the part draws nothing now (it is off): the mark says so.
local WHOLE_BAR = { hpBar = true, powerBar = true }
local function MarkRegion(frame, names)
    for index, name in ipairs(names) do
        local region = name == "" and frame or frame[name]
        if region and region:IsShown() and (region:GetWidth() or 0) > 0 and (region:GetHeight() or 0) > 0 then
            local fill = not WHOLE_BAR[name] and region.GetStatusBarTexture and region:GetStatusBarTexture()
            if fill and fill:IsShown() and (fill:GetWidth() or 0) > 0 then return region, fill, false end
            return region, region, index > 1 and index == #names and name == "hpBar"
        end
    end
end
-- box._msuf2MarkedPart is the part that is inspected with no handle to select: its region takes the mark. A mark is a child of the
-- frame it marks, so it goes with it (concealed in combat, pooled); RefreshMark places it again after each repaint, which may
-- draw the region later than the pick (the concealed body, the dispel sample).
local function MarkFrame(box)
    return box._handles ~= nil and box._mock and box._mock._cell or box.mock and box.mock._body
end
local function ShowMark(box, frame, part, region, target, off)
    local mark = box._msuf2RegionMark or BuildMark(frame)
    box._msuf2RegionMark = mark
    if mark:GetParent() ~= frame then
        mark:SetParent(frame)
        mark._target = nil
    end
    if mark._target ~= target then
        local host = region.GetFrameLevel and region or region:GetParent()
        mark._target = target
        mark:SetFrameLevel((host:GetFrameLevel() or 0) + 40)
        mark:ClearAllPoints()
        mark:SetAllPoints(target)
    end
    if mark._part ~= part or mark._off ~= off then
        mark._part, mark._off = part, off
        mark.label:SetText(off and M.Tr(part) .. " (off)" or M.Tr(part))
    end
    if not mark:IsShown() then mark:Show() end
end
local function MarkPart(box, part)
    if box._msuf2HideSelectionHighlight then return HideMark(box) end
    local names = REGION_PARTS[part]
    local frame = MarkFrame(box)
    local region, target, off = nil, nil, nil
    if names and frame then region, target, off = MarkRegion(frame, names) end
    if not region then return HideMark(box) end
    ShowMark(box, frame, part, region, target, off == true)
end
-- A handle took the selection since (a click in the preview, another part): the mark goes.
function EditorPreview.RefreshMark(box)
    local part = box._msuf2MarkedPart
    if not part then return end
    if box._selectedHandle or box._msuf2SelectionBar and box._msuf2SelectionBar.inspectedStatus then return ClearMark(box) end
    MarkPart(box, part)
end

-- The sample-effect layers (dispel wash and symbols) paint while the part that owns them is inspected, as the classic settings
-- sections painted them while open. The preview's sample sync reads these flags (box._msuf2SampleSections) like an open section.
local SAMPLE_PARTS = { Dispel = "dispelOverlay", ["Dispel Overlay"] = "dispelOverlay", ["Dispel Symbol"] = "dispelSymbol" }
local SAMPLE_SECTIONS = {
    unit = { dispelOverlay = "uf_editor:unit_dispel_overlay", dispelSymbol = "uf_editor:unit_dispel_symbol" },
    group = { dispelOverlay = "gf_editor:dispel", dispelSymbol = "gf_editor:dispelSymbol" },
}
function EditorPreview.SyncSampleLayers(box, part)
    if not box then return end
    -- The layer the last pick opened: a pick that opens the same one (or none) leaves the flags as they are.
    local current = part ~= nil and SAMPLE_PARTS[part] or false
    if box._msuf2SampleLayer == current then return end
    box._msuf2SampleLayer = current
    local sections = box._msuf2SampleSections
    if not sections then
        sections = {}
        box._msuf2SampleSections = sections
    end
    local changed = false
    for layer, key in pairs(SAMPLE_SECTIONS[box._handles and "group" or "unit"]) do
        local open = current == layer
        if (sections[key] == true) ~= open then
            sections[key], changed = open, true
        end
    end
    if changed then box:RequestRefresh("MSUF2_EDITOR_SAMPLE_LAYER") end
end

-- A bar part has no handle of its own: the zoom centres on the bar in the unit preview's scene.
local BAR_REGION = { Health = "hpBar", ["Absorb and heal prediction"] = "hpBar", Power = "powerBar" }
function EditorPreview.FocusBar(box, part)
    local body = box.mock and box.mock._body
    local region = body and body[BAR_REGION[part]]
    return region ~= nil and EditorPreview.Focus(box, region) ~= nil
end
function EditorPreview.SelectPart(tab, part, setting)
    local box = owner or MSUF.UFPreview.active
    -- Before the combat check: a pick in combat leaves no mark of the part before.
    if box then ClearMark(box) end
    if M.IsConfigCombatLocked() then return nil end
    if not box or not EditorPreview.Shown(box) then return nil end
    local group = box._handles ~= nil
    local routes = (group and Routes.group or Routes.unit)[tab]
    if not routes then return nil end
    if setting and setting.textSlot then
        local kind = setting.control:match("%.text%.(%a+)%.slot%.")
        if groupTextPart[kind] then
            local key = kind .. (group and "Text" or "") .. setting.textSlot:gsub("^%l", string.upper)
            local exact = FindHandle(box, group, key)
            if Matches(tab, part, exact) then
                M.PreviewSelectionBar.SelectHandle(box, exact)
                return EditorPreview.Focus(box, exact)
            end
        end
    end
    -- The element is selected already (a click in the preview, or this part before Esc): a pick from the list still zooms onto it.
    if Matches(tab, part, box._selectedHandle) then return EditorPreview.Focus(box, box._selectedHandle) end
    for _, route in ipairs(routes) do
        if route[3] == part and route[4] ~= "" then
            local handle = FindHandle(box, group, route[4])
            if Matches(tab, part, handle) and M.PreviewSelectionBar.SelectHandle(box, handle) then return EditorPreview.Focus(box, handle) end
        end
    end
    for _, handle in ipairs((group and box._handleList or box.handles) or {}) do
        if Matches(tab, part, handle) and M.PreviewSelectionBar.SelectHandle(box, handle) then return EditorPreview.Focus(box, handle) end
    end
    -- No handle of its own: the bar names the part, the selection a previous pick left goes (it would still mark another element; its
    -- repaint shows the name, so the bar paints once), and the region takes the mark.
    M.PreviewSelectionBar.NamePart(box, part)
    if box._selectedHandle then M.PreviewSelectionBar.Deselect(box) end
    if REGION_PARTS[part] then
        box._msuf2MarkedPart = part
        MarkPart(box, part)
    end
end
