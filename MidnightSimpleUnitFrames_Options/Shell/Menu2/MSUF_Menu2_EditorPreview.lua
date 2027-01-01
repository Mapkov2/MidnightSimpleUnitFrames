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
    if owner and (owner ~= box or scope ~= tab) then owner._msuf2EnabledUI, owner._msuf2EnabledPart = nil, nil end
    owner, scope, onSelect = box, tab, selectPart
end

-- Back can show a cached scene whose renderer is still active after the
-- previous editor relinquished the inspection callback.
function EditorPreview.Attached(box, tab)
    return owner == box and scope == tab and onSelect ~= nil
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
    if not part then return false end
    if source == "click" or source == "selectionbar" then return M.NavigateMenu(onSelect, tab, part, handle, source) ~= false end
    return onSelect(tab, part, handle, source) ~= false
end

-- Resolve the painted regions only on a press. Moving effects can pass the
-- cursor before release. These are inspector destinations, never drag handles.
local function Detail(part, field, label, shared, offer)
    return { part = part, field = field, label = label, shared = shared, offer = offer }
end
local portraitBorder = Detail("Portrait", "portraitBorderStyle", "Border")
local portraitArt = Detail("Portrait", "portraitBorderArt", "Border art")
local portraitShape = Detail("Portrait", "portraitShape", "Shape")
local castSpark = Detail("Castbar", "castbarShowSpark", "Spark (leading edge highlight)", true)
local castLatency = Detail("Interrupt and latency", "castbarShowLatency", "Latency indicator", true)
local castMS = Detail("Interrupt and latency", "castbarShowLatencyText", "Network latency in milliseconds", true)
local castArt = Detail("Castbar", "castbarArtworkEnabled", "Castbar artwork", true)
local castOutline = Detail("Castbar", "castbarOutlineThickness", "Outline thickness", true)
local castFill = Detail("Castbar", "castbarTexture", "Castbar texture", true, true)
local castBackground = Detail("Castbar", "castbarBackgroundTexture", "Castbar background texture", true, true)
local castIcon = Detail("Castbar", "castIcon", "Show icon", true)
local castName = Detail("Castbar", "castName", "Spell name", true)
local castTime = Detail("Castbar", "castTime", "Cast time", true)
local iconBorder = Detail("Castbar icon", "castbarIconBorderStyle", "Border Style")
local function Inside(region, x, y)
    local l, b, r, t = M.PreviewHelpers.PreviewRect(region, true)
    if l and x >= l and x <= r and y >= b and y <= t then return l, b, r, t end
end
local function Edge(region, x, y, shape, thickness)
    local l, b, r, t = Inside(region, x, y)
    if not l then return false end
    local w, h = (r - l) / 2, (t - b) / 2
    local dx, dy = math.abs(x - l - w), math.abs(y - b - h)
    local pad = math.min(math.min(w, h) * .45, math.max(3, (thickness or 2) * region:GetEffectiveScale() + 1))
    if shape == "CIRCLE" or shape == "BLIZZARD" or shape == "DIAMOND" then
        local u, v = dx / w, dy / h
        local radius = shape == "DIAMOND" and u + v or math.sqrt(u * u + v * v)
        return math.abs(1 - radius) * math.min(w, h) <= pad
    elseif shape == "ROUNDED" then
        local radius = math.min(w, h) * .4
        local u, v = math.max(0, dx - w + radius), math.max(0, dy - h + radius)
        if u > 0 and v > 0 then return math.abs(math.sqrt(u * u + v * v) - radius) <= pad end
    end
    return math.min(w - dx, h - dy) <= pad
end

local function PortraitDetail(frame, x, y)
    local holder = frame and frame.MSUFPortraitHolder
    local p = frame and frame.MSUFSpec and frame.MSUFSpec.portrait
    if not (holder and p and p.enabled) then return end
    local border = p.border
    if not Edge(holder, x, y, p.shape, border and border.thickness) then return end
    if p.shape == "BLIZZARD" then return portraitShape end
    if holder.artBorder and holder.artBorder:IsVisible() then return portraitArt end
    if holder.ring and holder.ring:IsVisible() then return portraitBorder end
    for _, side in ipairs(holder.edges or {}) do
        if side:IsVisible() then return portraitBorder end
    end
end

function EditorPreview.PortraitBorderAt(frame, x, y)
    return PortraitDetail(frame, x, y) ~= nil
end

local function CastDetail(frame, x, y, defaults)
    if not (frame and frame:IsVisible()) then return end
    local bar = frame.statusBar
    if Inside(frame.spark, x, y) then return castSpark end
    if M.PreviewHelpers.TextAt(frame.latencyText, x, y) then return castMS end
    if Inside(frame.latencyBar, x, y) then return castLatency end
    if defaults then
        if Inside(frame.icon, x, y) then return castIcon end
        if M.PreviewHelpers.TextAt(frame.timeText, x, y) then return castTime end
        if M.PreviewHelpers.TextAt(frame.castText, x, y) then return castName end
    end
    local art = frame._msufCastbarArtwork
    if art and art.enabled and Edge(art.border, x, y) then return castArt end
    local rounded, outline = frame._msufRoundedCastbarOutlineHost, frame._msufOutlineHost
    if (rounded and rounded:IsVisible() or outline and outline:IsVisible()) and Edge(bar, x, y) then return castOutline end
    if Inside(bar, x, y) then
        if Inside(bar:GetStatusBarTexture(), x, y) then return castFill end
        return castBackground
    end
end

-- Colors uses the same scene geometry. The label is the owner registered
-- by the castbar palette, including when a brush is armed.
function EditorPreview.CastColorAt(frame, x, y)
    local detail = CastDetail(frame, x, y)
    if detail == castLatency or detail == castMS then return "Latency zone color" end
    if detail == castOutline then return "Castbar border color" end
    if detail == castBackground then return "Castbar background color" end
    return "Interruptible cast color"
end

local auraParts = { buff = "Buffs", debuff = "Debuffs" }
local sharedStack = Detail("Auras", "stackTextSize", "Stack count", true)
local sharedTimer = Detail("Cooldown text", "cooldownTextSize", "Cooldown text size", true)
local sharedShape = Detail("Portrait", "portraitShape", "Shape", true)
-- The type tiles save portraitMode; the row of portraitRender is their hidden twin.
local sharedPortrait = Detail("Portrait", "portraitMode", "Portrait type", true)

local function AuraDetail(frame, kind, group, x, y)
    local part = auraParts[kind]
    local pool = frame and frame._msufGFFrameAuraPreviews
    if not (part and pool) then return end
    for _, icon in ipairs(pool) do
        if icon._sceneAuraKind == kind and icon:IsVisible() then
            if M.PreviewHelpers.TextAt(icon._stack, x, y) then
                return Detail(part, group and "stackSize" or kind .. "StackTextSize", "Stack count")
            elseif M.PreviewHelpers.TextAt(icon._timer, x, y) then
                return Detail(part, group and "cooldownSize" or kind .. "CooldownTextSize", "Cooldown text size")
            elseif Inside(icon._durationBar, x, y) then
                return Detail(part, group and "showDurationBar" or kind .. "ShowDurationBar", "Duration bar")
            end
        end
    end
end

local hpFill = Detail("Health", "barTexture", "Bar textures (SharedMedia)", true, true)
local hpBackground = Detail("Health", "barBackgroundTexture", "Background texture", true, true)
local powerFill = Detail("Health", "powerBarTexture", "Power bar texture", true, true)
local powerBackground = Detail("Health", "powerBarBgTexture", "Power background texture", true, true)
local function SampleDetail(box, handle, x, y)
    local bar = handle.visual
    if (handle.part == "Health" or handle.part == "Power") and bar and bar.GetStatusBarTexture
        and bar:GetObjectType() == "StatusBar" and Inside(bar, x, y) then
        local filled = Inside(bar:GetStatusBarTexture(), x, y)
        if handle.part == "Power" then return filled and powerFill or powerBackground end
        return filled and hpFill or hpBackground
    end
    if handle.part == "Castbar" and box.cast then return CastDetail(box.cast:Frame(), x, y, true) end
    if handle.part == "Portrait" then
        local spec = box.unit:Frame().MSUFSpec or {}
        return Edge(handle.visual, x, y, spec.portrait and spec.portrait.shape) and sharedShape or sharedPortrait
    end
    if handle.part == "Auras" then
        for _, aura in ipairs(box.auras) do
            if aura.host == handle.visual then
                for _, icon in ipairs(aura.bench.buttons) do
                    if M.PreviewHelpers.TextAt(icon.Count, x, y) then return sharedStack end
                    if M.PreviewHelpers.TextAt(icon.Text, x, y) then return sharedTimer end
                end
            end
        end
    end
end

function EditorPreview.DetailAt(box, handle, x, y)
    if box.links and box.auras then return SampleDetail(box, handle, x, y) end
    if box ~= owner then return end
    local frame = box._unitScene and box._unitScene.frame or box._mock and box._mock._cell
    if handle._key == "portrait" then return PortraitDetail(frame, x, y) end
    if handle == box.handleCastbar then return CastDetail(box._castScene and box._castScene:Frame(), x, y) end
    if handle == box.handleCastbarIcon and box._castScene then
        local cast = box._castScene:Frame()
        local border = cast and cast._msufDetailIconBorder
        if border and border:IsVisible() and Edge(cast.icon, x, y) then return iconBorder end
    end
    local kind = handle._fields and handle._fields.auraPreviewKind or handle._key
    if auraParts[kind] then return AuraDetail(frame, kind, not handle._fields, x, y) end
end

-- The dedicated cast examples have no draggable handles. Only bind these
-- buttons to frames owned by the editor scene, never to a live castbar.
local function PressCast(button, mouse)
    local x, y = GetCursorPosition()
    local secret = MSUF.Util and MSUF.Util.IsSecret
    button.detail = nil
    if mouse and mouse ~= "LeftButton" or (secret and (secret(x) or secret(y))) or not x or not y then return end
    button.detail = CastDetail(button:GetParent(), x, y, true)
end
local function ClickCast(button, _, down)
    if down then return end
    if not button.detail then PressCast(button) end
    local detail = button.detail
    button.detail = nil
    EditorPreview.OpenSharedDetail(detail)
end
local function LeaveCast(button) button.detail = nil end

function EditorPreview.BindCastDetails(frame)
    if not frame or frame._msuf2DetailButton then return end
    local button = CreateFrame("Button", nil, frame)
    frame._msuf2DetailButton = button
    button:SetAllPoints(frame)
    button:SetScript("OnMouseDown", PressCast)
    button:SetScript("OnClick", ClickCast)
    button:SetScript("OnHide", LeaveCast)
end

local function SharedDetail(detail)
    local ui = M.EditorPilot.Open("all frames", detail.part)
    if not ui then return false end
    local setting = M.UnitEditorRows.PartField(ui.partByKey[detail.part], detail.field)
    return setting and ui:Reveal("all frames", detail.part, setting) or false
end

function EditorPreview.OpenSharedDetail(detail)
    if not detail or not detail.shared or M.IsConfigCombatLocked() then return false end
    return M.NavigateMenu(SharedDetail, detail) ~= false
end

function EditorPreview.OpenCastbarTexture()
    return EditorPreview.OpenSharedDetail(castFill)
end

-- The preview and Edit Mode shortcuts both open the size control of the picked text slot.
function EditorPreview.TextSlotSetting(part, slot)
    if not (part and slot) then return end
    for _, row in ipairs(part.settings) do
        if row.textSlot == slot and row.control:match("%.slot%.size$") then return row end
    end
end

-- The size next to X/Y edits the very same row as the inspector, including its enabled rule and undo path.
local resourceSizeField = { classPowerText = "classPowerFontSize", extraHealthText = "playerHPBarTextSize", altManaText = "altManaTextSize" }
local castSizeField = { castbarText = "SpellNameFontSize", castbarTime = "TimeFontSize", castbarTarget = "TargetNameFontSize" }
function EditorPreview.FontSizeSetting(ui, handle)
    local fields, key = handle._fields, handle._key
    local kind, slot = handle._cfgTextKind, handle._cfgTextSlot
    if fields then kind, slot = MSUF.UFPreviewViewHandles.PreviewTextKindSlotForKey(key) end
    local timer = fields and fields.timerPart
    local cast = castSizeField[key]
    if not (kind or cast or timer or resourceSizeField[key]) then return end
    local tab, partKey = EditorPreview.PartForHandle(handle)
    local part = tab == ui.scope and ui.partByKey[partKey]
    if not part then return end
    if kind == "name" then
        -- Raid names already have a size and anchor pair.
        if handle._cfgTextKind and (tab == "raid" or tab == "mythicraid") then return end
        return M.UnitEditorRows.PartField(part, "nameFontSize")
    elseif kind == "hp" or kind == "power" then
        -- When the texts move together only a picked slot has an unambiguous font size.
        if not slot and ui.inspectedKey == partKey and ui.inspectedSetting then slot = ui.inspectedSetting.textSlot end
        return EditorPreview.TextSlotSetting(part, slot)
    elseif resourceSizeField[key] then
        return M.UnitEditorRows.PartField(part, resourceSizeField[key])
    elseif timer == "label" or timer == "time" then
        return M.UnitEditorRows.PartField(part, timer .. "Size")
    elseif cast then
        for _, row in ipairs(part.settings) do
            if row.savedKey and row.savedKey:sub(-#cast) == cast then return row end
        end
    end
end

-- A zero spell or timer size follows the castbar painter. Step from its displayed font, including a timer override.
function EditorPreview.PaintedFontSize(box, handle)
    local fields = handle._fields
    local timer = fields and fields.timerPart
    local sample = timer and box._msuf2TimerSample
    local frame = sample and sample.id == fields.timerId and sample.frame
    if not timer and box._castScene then frame = box._castScene:Frame() end
    if not frame then return end
    local time = timer == "time" or handle._key == "castbarTime"
    local text = time and frame.timeText or frame.castText
    if not text then return end
    local _, size = text:GetFont()
    if not MSUF.Util.IsSecret(size) and size and size > 0 then return math.floor(size + .5) end
end

-- Preview clicks retain their handle and sync the same sample as a list selection.
local function SyncPickedSample(ui, part)
    local sync = ui.mod.adapter.SyncSample
    if sync then return sync(ui, ui.partByKey[part]) end
    EditorPreview.SyncSampleLayers(owner, part)
end

-- Keep the preview's current drag selection while the inspector shows its text size.
function EditorPreview.InspectPart(ui, part, handle, source)
    local detail = handle._msuf2PickedDetail
    if detail and detail.part == part then
        local setting = M.UnitEditorRows.PartField(ui.partByKey[part], detail.field)
        if detail == iconBorder and not setting then
            for _, row in ipairs(ui.partByKey[part].settings) do
                if row.savedKey and row.savedKey:match("IconBorderStyle$") then setting = row break end
            end
        end
        if setting and ui:Reveal(ui.scope, part, setting, true) then
            SyncPickedSample(ui, part)
            return true
        end
    end
    local kind, slot, sizeRow
    if handle._cfgTextKind then
        kind, slot = handle._cfgTextKind, handle._cfgTextSlot
    elseif handle._fields then
        kind, slot = MSUF.UFPreviewViewHandles.PreviewTextKindSlotForKey(handle._key)
    end
    if (part == "Name" or part == "Name and texts") and source == "click" then
        sizeRow = M.UnitEditorRows.PartField(ui.partByKey[part], "nameFontSize")
    elseif kind == "hp" or kind == "power" then
        if not slot and source == "click" and handle._slotRegions then
            slot = handle._msuf2PickedSlot
            if slot == nil then slot = M.PreviewHelpers.TextSlotAtCursor(handle._slotRegions) end
        end
        sizeRow = EditorPreview.TextSlotSetting(ui.partByKey[part], slot)
    end
    if sizeRow then ui.inspectorPanel:SetVerticalScroll(0) end
    local selected = ui:SelectPart(part, false, sizeRow, sizeRow and "basics")
    if selected then SyncPickedSample(ui, part) end
    return selected
end

local function FindHandle(box, group, key)
    if group then return box._handles[key] end
    return MSUF.UFPreviewSelection.FindHandle(box, key)
end

-- Picking a handle also selects its spell. Read the current inspection once before looking for a handle.
local function InspectedSpell(tab, part)
    local spec = part == "Spell indicators" and M.gfSpellInspectSpec and M.gfSpellInspectSpec[tab]
    if spec then
        local picks = M.gfSpellIndicatorSelection
        return spec, picks and picks[M.GroupPage.SpellSelectionKey(tab, spec)]
    end
end

local function Matches(tab, part, handle, spec, aura)
    if not handle or handle._msufPlaced == false or handle:IsShown() == false then return false end
    if spec then
        local item = handle._cfgSpellItem or handle._msufGFSelectedFallbackItem
        if not item or item.specKey ~= spec or item.auraName ~= aura then return false end
    end
    local handleTab, handlePart = EditorPreview.PartForHandle(handle)
    return tab == handleTab and part == handlePart
end

-- Editors start at Fit, which can be too small to judge an effect on a bar. A part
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
        -- A large portrait or bar may already fill the view at Fit.
        if (target == box.handlePortrait or target == box.handleCastbar) and side * MSUF.UFPreviewZoomPan.Clamp(zoom) > fit then return end
    end
    return MSUF.UFPreviewZoomPan.Clamp(zoom)
end

-- The frames of the view at the zoom PartZoom chose: k times the scale of the layout the last render drew.
local function SetViewZoom(ov, zoom)
    ov.zoom, ov.k = zoom, zoom * ov.base
    for i = 1, ov.n do ov.zscale[i] = ov.scale[i] * ov.k end
end

local function PortraitAnchor(box, side)
    local placement = box._runtimePortraitPlacement
    if placement == "OVERLAY" then return placement, box._runtimePortraitOverlayAlign end
    if placement == "DETACHED" then return placement, box._runtimePortraitPoint, box._runtimePortraitRelPoint end
    return placement, side
end

-- Draws the zoomed frames held in ov and sets the zoom state a render would draw the same view from.
local function DrawView(box, ov, target, panX, panY)
    ov.target, ov.panX, ov.panY, ov.followSelection = target, panX, panY, nil
    if target == box.handlePortrait then
        ov.placement, ov.anchor, ov.relative = PortraitAnchor(box, box._msufPreviewScene.mode)
    end
    box._manualZoom, box._zoomPanX, box._zoomPanY = ov.zoom, panX, panY
    box._msuf2ZoomLockDefaultPending, box._msuf2ZoomLockIsDefault, box._msuf2ZoomLockDefaultDropped = nil, nil, nil
    box._msuf2PartZoom, box._msuf2Overlay = true, true
    for i = 1, ov.n do
        ov.item[i]:SetScale(ov.zscale[i])
        if ov.rel[i] then PlaceViewFrame(ov, i) end
    end
end

-- Keep both ends of a castbar in view when selecting its text, time or icon.
-- Only the camera uses the combined bounds. The detail remains the drag target.
local CAST_VIEW_LIMIT = 0.92
local function CastDetailView(box, target, x, y)
    local bar, canvas = box.handleCastbar, box.canvas
    if not (bar and bar:IsShown() and bar._msufPlaced ~= false) then return end
    local bx, by = CentreFromCanvas(bar, canvas)
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    if not bx or width <= 0 or height <= 0 then return end
    local half = 0.5 / canvas:GetEffectiveScale()
    local b, t = bar:GetEffectiveScale() * half, target:GetEffectiveScale() * half
    local bw, bh = bar:GetWidth() * b, bar:GetHeight() * b
    local tw, th = target:GetWidth() * t, target:GetHeight() * t
    local left, right = math.min(bx - bw, x - tw), max(bx + bw, x + tw)
    local bottom, top = math.min(by - bh, y - th), max(by + bh, y + th)
    local side = max((right - left) / width, (top - bottom) / height)
    if side <= 0 or side >= CAST_VIEW_LIMIT then return end
    local factor = math.min(CAST_VIEW_LIMIT / side, max(PART_STEP, PART_SHARE / side))
    return MSUF.UFPreviewZoomPan.Clamp(box._mockScale * factor), (left + right) / 2, (bottom + top) / 2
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
    local zoom
    if target == box.handleCastbarText or target == box.handleCastbarTime
        or target == box.handleCastbarIcon or target == box.handleCastbarTarget then
        zoom, cx, cy = CastDetailView(box, target, cx, cy)
    else
        zoom = PartZoom(box, target)
    end
    if not zoom then return false end
    if not (ov and ov.valid) then ov = MeasureView(box) end
    SetViewZoom(ov, zoom)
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
function EditorPreview.Materialize(box, handlePress)
    local ov = box._msuf2OverlayData
    if not ov then return end
    -- A click can pick a different bar without moving the camera. Follow that
    -- selection on the next anchor edit until the user actually drags or pans.
    ov.followSelection = handlePress and box._msuf2PartZoom and (ov.target ~= nil or ov.followSelection)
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

-- A different visible slot has its own anchor, even when both labels stay on.
local function ChangedTextSlot(target, scene)
    local kind, side = MSUF.UFPreviewViewHandles.PreviewTextKindSlotForKey(target._key)
    if not side then return end
    for slot, setting in pairs(M.UnitPage.VALUE_TEXT_SLOTS[kind]) do
        if scene.reason == setting.reason then return slot ~= side and scene.conf[setting.key] ~= "NONE" end
    end
end

-- An automatic close-up belongs to the old anchor. Use the edit's own render
-- to show the new position. A drag or a deliberate pan has released ov.target.
function EditorPreview.CheckPartView(box, scene)
    local ov = box._msuf2OverlayData
    local target = ov.target or (ov.followSelection and box._selectedHandle)
    if target and target._fields and target._fields.text then
        -- The scene has already updated its text visibility. Resolve Fit in
        -- this render, before the disappearing handle loses its selection.
        local regions = box._msufTextHandleRegionLists and box._msufTextHandleRegionLists[target._key]
        local hidden = regions and regions[1] and not regions[1]:IsShown() and not target._slotRegions
        if hidden or ChangedTextSlot(target, scene) then
            EditorPreview.Fit(box, nil, true)
        end
        return
    end
    if not ov.target or ov.target ~= box.handlePortrait then return end
    local placement, anchor, relative = PortraitAnchor(box, scene.mode)
    local scale = box._manualZoom * box._mockRuntimeScale
    if not scene.hasPortrait or placement ~= ov.placement or anchor ~= ov.anchor or relative ~= ov.relative
        or box._runtimePortraitW * scale > scene.cw or box._runtimePortraitH * scale > scene.ch then
        EditorPreview.Fit(box, nil, true)
    end
end

-- A numeric position edit can move text beyond the automatic close-up. Reuse the edit's render for Fit.
function EditorPreview.FitForMove(box, handle, dx, dy)
    local view, canvas = box._msuf2OverlayData, box.canvas
    if box._zoomPanX ~= view.panX or box._zoomPanY ~= view.panY then return end
    local x, y = CentreFromCanvas(handle, canvas)
    if not x then return end
    local scale = box._manualZoom * box._mockRuntimeScale
    local half = 0.5 * handle:GetEffectiveScale() / canvas:GetEffectiveScale()
    if (dx ~= 0 and math.abs(x + dx * scale) + handle:GetWidth() * half > canvas:GetWidth() / 2)
        or (dy ~= 0 and math.abs(y + dy * scale) + handle:GetHeight() * half > canvas:GetHeight() / 2) then
        EditorPreview.Fit(box, nil, true)
    end
end

-- A new scope draws its own frame in the render that follows: only the state goes back to Fit.
function EditorPreview.Release(box)
    box._releasedView = nil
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
    if box._handles or box._msuf2NoZoom or box._msuf2KeepFit or M.IsConfigCombatLocked() or not box._mockScale then return target end
    if not Placed(target) then
        EditorPreview.Fit(box)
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
    -- Keep the whole frame and its cast visible when selecting an aura lane, and the frame beside a timer bar (TimerBarPreview).
    if target._fields and (target._fields.auraPreviewKind or target._fields.timerBar) then return target end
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
    if bar then bar.partName, bar.partOff = nil, nil end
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
    -- Keep the title outside the scaled region so it cannot cover names, values or icons.
    M.PreviewSelectionBar.NamePart(box, part, off)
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
local function SelectRegion(box, part, refreshFollows)
    -- The unit editor refreshes the bar after fitting the preview. That refresh places the mark at its final size.
    if not refreshFollows then M.PreviewSelectionBar.NamePart(box, part) end
    if box._selectedHandle then M.PreviewSelectionBar.Deselect(box) end
    if REGION_PARTS[part] then
        box._msuf2MarkedPart = part
        if not refreshFollows then MarkPart(box, part) end
    end
end

-- A part switch can show its handle one paint after the list selected it.
-- Resolve it once, using that paint, and never replace a more recent pick.
function EditorPreview.AfterEnable(ui, part)
    if not owner or (owner ~= ui.unitBox and owner ~= ui.groupBox) or scope ~= ui.scope
        or owner._selectedHandle or part.companion or part.key == ui.mod.spec.global then return end
    if ui.search and ui.search:HasFocus() then ui.search:ClearFocus() end
    if owner._msuf2PartZoom and owner._refreshQueued then EditorPreview.Fit(owner, nil, true) end
    owner._msuf2EnabledUI, owner._msuf2EnabledPart = ui, part
end
function EditorPreview.EnabledHandleReady(box)
    local ui, part = box._msuf2EnabledUI, box._msuf2EnabledPart
    box._msuf2EnabledUI, box._msuf2EnabledPart = nil, nil
    if owner ~= box or box._selectedHandle or ui.inspectedKey ~= part.key or ui.inspectedSetting or ui.scope ~= scope
        or M.activeKey ~= ui.ctx.key or M.IsConfigCombatLocked() or M.previewHandleDriver
        or not EditorPreview.Shown(box) or GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then return end
    if box == ui.groupBox then
        ui.mod.adapter.Select(ui, part)
    else
        -- Never start another render from inside this one.
        local quiet = box._msuf2NoZoom
        box._msuf2NoZoom = quiet or box._msuf2PartZoom or box._refreshQueued
        EditorPreview.SelectPart(scope, part.key)
        box._msuf2NoZoom = quiet
    end
    EditorPreview.PreferPart(ui, part)
end

function EditorPreview.PreferPart(ui, part)
    if owner and (owner == ui.unitBox or owner == ui.groupBox) and scope == ui.scope
        and Matches(scope, part.key, owner._selectedHandle, InspectedSpell(scope, part.key)) then
        M.PreviewHelpers.PreferPreviewHandle(owner, owner._selectedHandle, M.Tr(part.label or part.key))
    end
end

function EditorPreview.SelectPart(tab, part, setting, refreshFollows)
    local box = owner or MSUF.UFPreview.active
    -- Before the combat check: a pick in combat leaves no mark of the part before.
    if box then ClearMark(box) end
    if M.IsConfigCombatLocked() then return nil end
    if not box or not EditorPreview.Shown(box) then return nil end
    local group = box._handles ~= nil
    local routes = (group and Routes.group or Routes.unit)[tab]
    if not routes then return nil end
    -- These regions have no movable handle. Group health text has separate routes.
    if part == "Whole frame" or part == "Whole group" or part == "Opacity" or not group and (part == "Health" or part == "Visibility") then
        return SelectRegion(box, part, refreshFollows)
    end
    if setting and setting.textSlot then
        local kind = setting.control:match("%.text%.(%a+)%.slot%.")
        if groupTextPart[kind] then
            local key = kind .. (group and "Text" or "") .. setting.textSlot:gsub("^%l", string.upper)
            local exact = FindHandle(box, group, key)
            if Matches(tab, part, exact) then
                M.PreviewSelectionBar.SelectHandle(box, exact)
                return EditorPreview.Focus(box, exact)
            end
            -- A disabled slot has no visible handle. Never offer a different slot for dragging or reset.
            return SelectRegion(box, part, refreshFollows)
        end
    end
    -- The element is selected already (a click in the preview, or this part before Esc): a pick from the list still zooms onto it.
    local spec, aura = InspectedSpell(tab, part)
    if Matches(tab, part, box._selectedHandle, spec, aura) then
        -- Revealing another field of the same element keeps its current view.
        if setting then return box._selectedHandle end
        return EditorPreview.Focus(box, box._selectedHandle)
    end
    for _, route in ipairs(routes) do
        if route[3] == part and route[4] ~= "" then
            local handle = FindHandle(box, group, route[4])
            if Matches(tab, part, handle, spec, aura) and M.PreviewSelectionBar.SelectHandle(box, handle) then return EditorPreview.Focus(box, handle) end
        end
    end
    for _, handle in ipairs((group and box._handleList or box.handles) or {}) do
        if Matches(tab, part, handle, spec, aura) and M.PreviewSelectionBar.SelectHandle(box, handle) then return EditorPreview.Focus(box, handle) end
    end
    SelectRegion(box, part, refreshFollows)
end

-- The handle SelectPart would pick, without picking it.
local function PartHandle(box, tab, part)
    local group = box._handles ~= nil
    if part == "Whole frame" or part == "Whole group" or part == "Opacity"
        or not group and (part == "Health" or part == "Visibility") then return nil end
    local routes = (group and Routes.group or Routes.unit)[tab]
    if not routes then return nil end
    local spec, aura = InspectedSpell(tab, part)
    if Matches(tab, part, box._selectedHandle, spec, aura) then return box._selectedHandle end
    for _, route in ipairs(routes) do
        if route[3] == part and route[4] ~= "" then
            local handle = FindHandle(box, group, route[4])
            if Matches(tab, part, handle, spec, aura) then return handle end
        end
    end
    for _, handle in ipairs((group and box._handleList or box.handles) or {}) do
        if Matches(tab, part, handle, spec, aura) then return handle end
    end
end

-- A part row's hover gives the part's handle the look the pointer gives it in the preview. Nothing is selected or
-- zoomed; a part drawn as a region (Health, Whole frame) has no handle and shows nothing.
local hoverHandle, hoverBox
local function RepaintHover(box, a, b)
    if not box then return end
    if box._msuf2PaintHoverHandles then
        box._msuf2PaintHoverHandles(a, b)
    elseif box._msuf2RefreshSelectionVisuals then
        box._msuf2RefreshSelectionVisuals()
    end
end
-- Gives handle (nil: none) that look, taking it from the handle the list lit before.
function EditorPreview.HoverHandle(box, handle)
    local before, beforeBox = hoverHandle, hoverBox
    if before == handle and beforeBox == box and (not handle or handle._hovering) then return end
    if before then before._hovering, hoverHandle, hoverBox = nil, nil, nil end
    if handle and box and not handle._hovering then
        handle._hovering, hoverHandle, hoverBox = true, handle, box
    end
    if hoverBox and hoverBox == beforeBox then
        RepaintHover(hoverBox, before, hoverHandle)
    else
        if hoverBox then RepaintHover(hoverBox, hoverHandle) end
        if beforeBox then RepaintHover(beforeBox, before) end
    end
end
function EditorPreview.HoverPart(tab, part, entering)
    local box = owner or MSUF.UFPreview.active
    local shown = entering and box and EditorPreview.Shown(box)
    EditorPreview.HoverHandle(box, shown and PartHandle(box, tab, part) or nil)
end
