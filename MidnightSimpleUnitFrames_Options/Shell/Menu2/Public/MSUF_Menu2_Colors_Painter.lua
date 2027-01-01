local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Public/MSUF_Menu2_Colors_Painter.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local C_Timer = M.MenuTimer or C_Timer

-- The Color Painter deliberately owns no renderer. It embeds the same unit and
-- group preview objects used by their normal pages, then adds menu-only click
-- targets for colors. Keeping one renderer per frame type prevents the Colors
-- page from drifting away from live frame geometry, textures, auras or bars.
local W = M.Widgets
local T = M.Theme
local P = M.ColorPainter or {}
M.ColorPainter = P
local ControlMeta, RegisterControl = (M.AdvancedPage or {}).ControlMeta, (M.AdvancedPage or {}).RegisterControl
local floor, max, min = math.floor, math.max, math.min
local Tr = M.TranslateText or M.Tr

-- The Resources tab renders a menu-only strip that reads colors straight out of
-- the DB, so nothing repaints it when a color setter writes. Those setters live
-- in the Colors page and cannot reach the Build-local strip, so they poke this
-- instead. Strips register once at creation; hidden ones (other tabs, hidden
-- builds) short-circuit on IsShown, so the call stays free away from this tab.
local resourceStrips = {}
function P.RefreshResourcesStrip()
    for i = 1, #resourceStrips do
        local strip = resourceStrips[i]
        if strip.IsShown and strip:IsShown() and type(strip.Update) == "function" then strip.Update() end
    end
end

local function Label(parent, text, x, y, width, color, template)
    local fs = T.Font(parent, template or "GameFontHighlightSmall", text, color or T.colors.text)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then
        fs:SetWidth(width)
        fs:SetJustifyH("LEFT")
    end
    return fs
end

local function RequestPreview(box, reason)
    if not (box and box.IsShown and box:IsShown()) then return end
    if type(box.RequestRefresh) == "function" then box:RequestRefresh(reason or "MSUF2_COLOR_PAINTER")
    elseif type(box.Refresh) == "function" then box:Refresh(reason or "MSUF2_COLOR_PAINTER") end
end

local function HidePreviewEditorChrome(box, surface, sidebar, zoomBar, animationButton)
    if box then
        box._msuf2ColorPainterHideSelectionChrome = true
        if M.PreviewSelectionBar and M.PreviewSelectionBar.SetShown then
            M.PreviewSelectionBar.SetShown(box, false)
        end
    end
    if sidebar and (not sidebar.IsShown or sidebar:IsShown()) then sidebar:Hide() end
    if box and box._msuf2LayersButton and (not box._msuf2LayersButton.IsShown or box._msuf2LayersButton:IsShown()) then
        box._msuf2LayersButton:Hide()
    end
    -- Color previews use the normal UF/GF renderer, so keep its existing zoom
    -- controls available here as well. Only editing chrome (layers, handles,
    -- animation and help hints) is suppressed on this color-only surface.
    if zoomBar and (not zoomBar.IsShown or not zoomBar:IsShown()) then zoomBar:Show() end
    if animationButton and (not animationButton.IsShown or animationButton:IsShown()) then animationButton:Hide() end
    if box and box._msuf2PreviewControlsHint and (not box._msuf2PreviewControlsHint.IsShown or box._msuf2PreviewControlsHint:IsShown()) then
        box._msuf2PreviewControlsHint:Hide()
    end
    if surface and (not box or box._msuf2ColorChromeAnchored ~= surface) then
        if box then box._msuf2ColorChromeAnchored = surface end
        surface:ClearAllPoints()
        surface:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -30)
        surface:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -12, 12)
    end
end

-- Keep every preview-only mouse surface well below Menu2 popup level 120.
-- Element specificity only needs a few local levels; using the raw 0..90
-- priority here previously placed invisible hit targets over the color picker.
local COLOR_SHIELD_LEVEL = 40
local COLOR_TARGET_LEVEL = 50
-- The zoom bar starts 8 px below the canvas top, is 24 px high, and its
-- background selector hangs another 4 + 20 px below it. Keep the shield below
-- that complete 56 px cluster after the canvas' 30 px Color Painter inset.
local COLOR_SHIELD_TOP_INSET = 90

local function ForwardMenuScrollWheel(frame)
    if not (frame and frame.EnableMouseWheel and frame.SetScript) then return end
    frame:EnableMouseWheel(true)
    if frame.SetPropagateMouseWheel then frame:SetPropagateMouseWheel(false) end
    frame:SetScript("OnMouseWheel", function(_, delta)
        if type(M.ForwardMenuScrollWheel) == "function" then M.ForwardMenuScrollWheel(delta) end
    end)
end

local function InstallColorOnlyShield(parent)
    local shield = PixelLayoutLeaf(CreateFrame("Button", nil, parent))
    -- Leave the top strip of every preview panel uncovered: that is where the
    -- zoom clusters live, and the shield must never eat their clicks. All
    -- other interactive preview surfaces up there are explicitly disabled.
    shield:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -COLOR_SHIELD_TOP_INSET)
    shield:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
    shield:EnableMouse(true)
    shield:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonDown", "RightButtonUp")
    local popupLevel = tonumber(M.MENU_POPUP_FRAME_LEVEL) or 120
    shield:SetFrameLevel(min((parent:GetFrameLevel() or 0) + COLOR_SHIELD_LEVEL, popupLevel - 20))
    ForwardMenuScrollWheel(shield)
    shield:SetScript("OnClick", function() end)
    return shield
end

local function HideGroupPreviewIcons(box)
    if not box then return end
    box._selectedHandle = nil
    if box.EnableKeyboard then box:EnableKeyboard(false) end
    for _, surface in ipairs({ box._stage, box._mock or box.mock, box._dragFrame }) do
        if surface then
            if surface.EnableMouse then surface:EnableMouse(false) end
            if surface.EnableMouseWheel then surface:EnableMouseWheel(false) end
        end
    end
    for _, handle in pairs(box._handles or {}) do
        if handle then
            handle:Hide()
            if handle.EnableMouse then handle:EnableMouse(false) end
        end
    end
end

local function DisableUnitPreviewEditing(box)
    if not box then return end
    local handles = box.handles
    local handleCount = handles and #handles or 0
    if box._msuf2ColorEditingBaseDone and box._selectedHandle == nil
        and box._msuf2ColorEditingDisabledHandles == handleCount then
        return
    end
    box._selectedHandle = nil
    if not box._msuf2ColorEditingBaseDone then
        box._msuf2ColorEditingBaseDone = true
        if box.EnableKeyboard then box:EnableKeyboard(false) end
        if box.canvas then
            if box.canvas.EnableMouse then box.canvas:EnableMouse(false) end
            if box.canvas.EnableMouseWheel then box.canvas:EnableMouseWheel(false) end
        end
        if box.dragFrame then
            box.dragFrame:Hide()
            if box.dragFrame.EnableMouse then box.dragFrame:EnableMouse(false) end
        end
        if box.mock and box.mock.cast and box.mock.cast.EnableMouse then box.mock.cast:EnableMouse(false) end
    end
    for i = (box._msuf2ColorEditingDisabledHandles or 0) + 1, handleCount do
        local handle = handles[i]
        if handle then
            if handle.EnableMouse then handle:EnableMouse(false) end
            if handle.EnableKeyboard then handle:EnableKeyboard(false) end
        end
    end
    box._msuf2ColorEditingDisabledHandles = handleCount
end

-- Both preview kinds are compact, bound to the Colors page host and drop the guides/bounds layers.
local function HostShownFn(parent, ctx)
    return function()
        return (not M.activeKey or not ctx or not ctx.key or M.activeKey == ctx.key)
            and parent:IsShown()
    end
end
local function CompactColorPreview(box, title, hint, text, width)
    if type(box.ApplyCompactPreviewPresentation) == "function" then box:ApplyCompactPreviewPresentation(true) end
    box:SetHeight(132)
    if title then title:Hide() end
    if hint then hint:Hide() end
    box._msuf2ColorPainterTitle = Label(box, text, 12, -8, width - 24, T.colors.title or T.colors.text, "GameFontNormal")
    if type(box.layerVisibility) == "table" then
        box.layerVisibility.guides = false
        box.layerVisibility.bounds = false
    end
end
local function UnitPreviewBoxCreator()
    return MSUF.MSUF_Menu2_CreateUnitPreviewBox or MSUF.Require("MSUF_Menu2_CreateUnitPreviewBox", FILE)
end

local function MakeUnitPreview(parent, ctx, width, unitKey, displayName)
    local create = UnitPreviewBoxCreator()
    unitKey = unitKey or "player"
    displayName = displayName or unitKey
    local panel = PixelLayoutLeaf(CreateFrame("Frame", nil, parent))
    panel._msufLastApplyKey = unitKey
    panel._msufGetCurrentKey = function() return unitKey end
    panel._msufIsFramesTab = function() return true end
    panel._msufAPI = {
        ApplySettingsForKey = function()
            local service = M.ApplyService
            if service and type(service.RequestUnitDomains) == "function" then
                service.RequestUnitDomains(unitKey, "MSUF2_COLOR_PAINTER", { preview = true })
            end
        end,
    }
    -- The player box owns the page's registered preview controls. Target
    -- and cast samples only need their own scene, zoom and aura anchors.
    local box = create(parent, panel, width, 132, unitKey == "target" and { readOnly = true } or nil)
    if not box then return nil end
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    box._msufPanel = panel
    box._msuf2ColorPainterUnitKey = unitKey
    box._msuf2ColorPainterUnitLabel = displayName
    box._msuf2PinnedPreviewPageKey = ctx and ctx.key
    box._msuf2PinnedPreviewWrapper = ctx and ctx.wrapper
    box._msuf2UnitPageHostShown = HostShownFn(parent, ctx)
    CompactColorPreview(box, box.title, box.hint, displayName, width)
    HidePreviewEditorChrome(box, box.canvas, box.sidebar, box.zoomBar, box.animateCombatButton)
    DisableUnitPreviewEditing(box)
    return box
end

local function MakeGroupPreview(parent, ctx, width)
    local groupPreview = M.GroupPreview
    local create = groupPreview and groupPreview.CreateNative
    if type(create) ~= "function" then return nil end
    local previewCtx = { width = width + 28, key = ctx and ctx.key, wrapper = ctx and ctx.wrapper }
    local box = create(parent, previewCtx, groupPreview.OpenSection)
    if not box then return nil end
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    box._msufGFNativePreviewPageKey = ctx and ctx.key
    box._msufGFNativePreviewWrapper = ctx and ctx.wrapper
    box._msufGFPreviewHostShown = HostShownFn(parent, ctx)
    CompactColorPreview(box, box._title, box._hint, "Group", width)
    HidePreviewEditorChrome(box, box._stage, box._layers, box._zoomBar, box._previewAnimationButton)
    local baseRefresh = box.Refresh
    if type(baseRefresh) == "function" then
        box.Refresh = function(self, ...)
            local result = baseRefresh(self, ...)
            HideGroupPreviewIcons(self)
            return result
        end
    end
    HideGroupPreviewIcons(box)
    return box
end

local UNIT_FOCUS = {
    unit = { body = true, nameText = true, hpText = true, powerText = true, portrait = true, power = true, texLayer = true },
    cast = { castbar = true },
    auras = { auras = true, buff = true, debuff = true },
    resources = { power = true, classPower = true },
}
local COLOR_FIT_CATEGORIES = { cast = true, auras = true }
local function SwitchColorPreviewCamera(box, category)
    if not box or box._msuf2ColorPainterCameraCategory == category then return end
    local states = box._msuf2ColorPainterCameraStates
    if type(states) ~= "table" then
        states = {}
        box._msuf2ColorPainterCameraStates = states
    end
    local previous = box._msuf2ColorPainterCameraCategory
    if previous then
        states[previous] = {
            initialized = true,
            manualZoom = tonumber(box._manualZoom),
            panX = tonumber(box._zoomPanX) or 0,
            panY = tonumber(box._zoomPanY) or 0,
            defaultLockPending = box._msuf2ZoomLockDefaultPending == true,
        }
    end
    local nextState = states[category]
    if nextState and nextState.initialized then
        box._manualZoom = nextState.manualZoom
        box._zoomPanX, box._zoomPanY = nextState.panX or 0, nextState.panY or 0
        box._msuf2ZoomLockDefaultPending = nextState.defaultLockPending and true or nil
    elseif COLOR_FIT_CATEGORIES[category] then
        -- Castbars and aura lanes can sit outside the unit-frame rectangle.
        -- Start those color-only views in Fit so the renderer centers and
        -- scales their complete footprint inside the clipped 132px host.
        box._manualZoom = nil
        box._zoomPanX, box._zoomPanY = 0, 0
        box._msuf2ZoomLockDefaultPending = nil
    end
    box._msuf2ColorPainterCameraCategory = category
end
local CATEGORY_SECTION = {
    unit = "colors_appearance",
    group = "colors_group_frames",
    cast = "colors_castbar",
    auras = "colors_auras",
    resources = "colors_power",
}
-- Sections whose colors depend on a selector (text-color modes, Power type,
-- Class Resource type): preview clicks NAVIGATE to the section instead of
-- opening the paint picker, because the picker cannot show which token or
-- mode the painted color would actually edit. An armed palette brush still
-- paints the section's primary color directly.
local NAVIGATE_ONLY_SECTIONS = {
    colors_font = "Opens the shared Text Colors settings below - color modes for name, HP and power text.",
    colors_power = "Opens the Resources colors below - pick the power type there, then set its color.",
    colors_class_power = "Opens the Resources colors below - pick the Class Resource there, then set its colors.",
}

local function FocusUnitPreview(box, category)
    if not (box and type(box.layerVisibility) == "table") then return end
    SwitchColorPreviewCamera(box, category)
    -- A color sample must remain inspectable even when the corresponding live
    -- feature is disabled or has no configured lanes. These flags are read by
    -- the menu-only renderer and never reach runtime frames or SavedVariables.
    box._msuf2ColorPainterForceCastbar = category == "cast" or nil
    box._msuf2ColorPainterForceAuras = category == "auras" or nil
    local wanted = UNIT_FOCUS[category] or UNIT_FOCUS.unit
    for key in pairs(box.layerVisibility) do
        box.layerVisibility[key] = wanted[key] == true
    end
    box.layerVisibility.guides = false
    box.layerVisibility.bounds = false
    if box.sidebar and box.sidebar.IsShown and box.sidebar:IsShown() then
        for i = 1, #(box.layerButtons or {}) do
            local button = box.layerButtons[i]
            if button and type(button.refresh) == "function" then button:refresh() end
        end
    end
    RequestPreview(box, "MSUF2_COLOR_PAINTER_FOCUS")
end

-- Use the scene's individual border pieces, never an invisible button
-- spanning the middle of the frame. The overlap picker groups equal labels.
local function AddOutline(add, frame, group, prefix)
    if not frame or not frame._msufBorderShown then return end
    local source = frame._msufBorderVisualSource
    local label = group and "Group Border Color" or "Frame outline color"
    local section = group and "colors_group_frames_highlights" or "colors_bar_colors"
    if source == "aggro" then label, section = "Aggro Border Color", "colors_bar_colors"
    elseif source == "purge" then label, section = "Purge Border Color", "colors_bar_colors"
    elseif source == "highlight" and not group then label, section = "Mouseover highlight color", "colors_highlight"
    elseif source ~= "normal" then return end
    local function Piece(piece)
        if piece and piece:IsVisible() then add(piece, section, prefix .. Tr(label), 70, label) end
    end
    local edges = frame.MSUFBorderEdges
    if edges then
        Piece(edges.top)
        Piece(edges.right)
        Piece(edges.bottom)
        Piece(edges.left)
    end
    local pieces = frame.MSUFBorderTexturePieces
    if pieces then for i = 1, #pieces do Piece(pieces[i]) end end
end

-- Named like the rows of TextureLayerColorRows: only the later slots carry translated text.
local function LayerColorName(key, suffix) return suffix == "" and key or Tr(key) .. suffix end

local function ResolveCategoryAnchors(unitBoxes, groupBox, categoryKey, result)
    local function FillAnchor(bar)
        if bar and bar.GetStatusBarTexture then return bar:GetStatusBarTexture() or bar end
        return bar
    end
    local count, changed = 0, false
    local function Add(anchor, sectionId, label, priority, ownerLabel, frame, suffix, textMode)
        if not anchor then return end
        count = count + 1
        local spec = result[count]
        if not spec then spec = {} result[count] = spec end
        priority = priority or 0
        if spec.anchor == anchor and spec.sectionId == sectionId and spec.label == label and spec.priority == priority
            and spec.ownerLabel == ownerLabel and spec.frame == frame and spec.suffix == suffix and spec.textMode == textMode
        then return end
        changed = true
        spec.anchor, spec.sectionId, spec.label = anchor, sectionId, label
        spec.priority, spec.ownerLabel = priority, ownerLabel
        spec.frame, spec.suffix, spec.textMode = frame, suffix, textMode
    end
    local function Finish()
        if #result ~= count then changed = true end
        for i = #result, count + 1, -1 do result[i] = nil end
        return result, changed
    end
    -- One text target per named element of a preview mock, in order.
    local function AddTexts(mock, label, priority, mode, ...)
        for i = 1, select("#", ...) do
            local anchor = mock and mock[(select(i, ...))]
            if anchor then
                Add(anchor, "colors_font", label, priority, "Default font color", nil, nil, mode)
            end
        end
    end
    if categoryKey == "group" then
        local groupMock = groupBox and (groupBox._mock or groupBox.mock)
        local cell = groupMock and groupMock._cell
        Add(groupMock, "colors_group_frames", "Group frame colors", 0, "Health bar color", cell)
        AddOutline(Add, cell, true, "")
        Add(groupMock and groupMock._power, "colors_power", "Power Bar Colors", 20, "Color")
        Add(groupMock and FillAnchor(groupMock._healPred), "colors_bar_colors", "Positive Heal Prediction", 40, "Positive Heal Prediction")
        Add(groupMock and FillAnchor(groupMock._absorb), "colors_bar_colors", "Absorb Overlay", 50, "Absorb Bar Color")
        Add(groupMock and FillAnchor(groupMock._healAbsorb), "colors_bar_colors", "Heal-Absorb (Negative)", 60, "Heal-Absorb / Negative Heal")
        AddTexts(groupMock, "Name text color", 80, "player", "_nameFS")
        AddTexts(groupMock, "Health text color", 90, "health", "_hpLeftFS", "_hpCenterFS", "_hpRightFS")
        AddTexts(groupMock, "Power text color", 90, "power", "_powerLeftFS", "_powerCenterFS", "_powerRightFS")
        return Finish()
    end
    for i = 1, #unitBoxes do
        local unitBox = unitBoxes[i]
        local mock = unitBox and unitBox.mock
        if mock then
            local unitLabel = unitBox._msuf2ColorPainterUnitLabel
            local function LabelFor(label)
                return unitLabel and (unitLabel .. ": " .. label) or label
            end
            if categoryKey == "unit" then
                Add(mock.hpBG or mock, "colors_appearance", LabelFor("Unit frame coloring"), 0, "Unified bar color", mock._body)
                AddOutline(Add, mock._body, false, LabelFor(""))
                for slot = 1, 3 do
                    local layer = mock.texLayers and mock.texLayers[slot]
                    if layer and layer:IsVisible() then
                        local suffix = slot == 1 and "" or " " .. slot
                        local color = LayerColorName("Texture layer color", suffix)
                        Add(layer, "colors_texture_layer", LabelFor(Tr(color)), 35, color, nil, suffix)
                    end
                end
                Add(mock.powerBG or mock.power, "colors_power", LabelFor("Power Bar Colors"), 20, "Color")
                Add(mock.detachedPower, "colors_power", LabelFor("Detached Power Bar Colors"), 25, "Color")
                Add(mock.portrait, "colors_portrait", LabelFor("Portrait Colors"), 30, "Border custom color", mock._body)
                Add(FillAnchor(mock.healPred), "colors_bar_colors", LabelFor("Positive Heal Prediction"), 40, "Positive Heal Prediction")
                Add(FillAnchor(mock.absorb), "colors_bar_colors", LabelFor("Absorb Overlay"), 50, "Absorb Bar Color")
                Add(FillAnchor(mock.healAbsorb), "colors_bar_colors", LabelFor("Heal-Absorb (Negative)"), 60, "Heal-Absorb / Negative Heal")
                local nameMode = unitBox._msuf2ColorPainterUnitKey == "target" and "npc" or "player"
                AddTexts(mock, LabelFor("Name text color"), 80, nameMode, "nameText", "raidGroupNameText", "totInlineText")
                AddTexts(mock, LabelFor("Health text color"), 90, "health", "hpTextLeft", "hpTextCenter", "hpText", "hpTextPct")
                AddTexts(mock, LabelFor("Power text color"), 90, "power", "powerTextLeft", "powerTextCenter", "powerText", "powerTextPct")
            elseif categoryKey == "cast" then
                Add(mock.cast, "colors_castbar", LabelFor("Castbar Colors"), 30, "Interruptible cast color")
                local cast = unitBox._castScene and unitBox._castScene:Frame()
                if cast then
                    Add(cast.castText, "colors_castbar", LabelFor("Castbar text color"), 80, "Castbar text color")
                    Add(cast.timeText, "colors_castbar", LabelFor("Castbar text color"), 80, "Castbar text color")
                    Add(cast.castTargetText, "colors_castbar", LabelFor("Cast Target Name Color"), 80, "Cast Target Name Color")
                end
            elseif categoryKey == "auras" then
                Add(unitBox.handleAuraBuffs, "colors_auras", LabelFor("Aura Colors"), 30, "Magic color")
                Add(unitBox.handleAuraDebuffs, "colors_auras", LabelFor("Aura Colors"), 30, "Magic color")
            elseif categoryKey == "resources" then
                Add(mock.powerBG or mock.power, "colors_power", LabelFor("Power Bar Colors"), 20, "Color")
                Add(mock.detachedPower, "colors_power", LabelFor("Detached Power Bar Colors"), 25, "Color")
                Add(mock.classPower, "colors_class_power", LabelFor("Class Resource Colors"), 30, "Color")
            end
        end
    end
    return Finish()
end

-- Click targets are rebuilt on every category show and WoW can never destroy
-- frames, so released targets cycle through this pool instead of leaking a
-- fresh Button plus highlight texture per rebuild.
local clickTargetPool = {}
local function ReleaseClickTargets(targets)
    for i = 1, #targets do
        local target = targets[i]
        target:Hide()
        target._paintSpec = nil
        target._paintPicker, target._paintOpen, target._paintAnchor = nil, nil, nil
        target._panDelegate, target._paintRightClick = nil, nil
        clickTargetPool[#clickTargetPool + 1] = target
    end
end
-- Buttons are pooled and anchored to the mock. An anchor can be hidden or
-- contain a full-width text field even when its button still covers the bar.
local function Contains(region, x, y)
    local l, b, r, t = M.PreviewHelpers.PreviewRect(region, true)
    return l and x >= l and x <= r and y >= b and y <= t
end

-- Resolve details at press time. The pointer will be over the dropdown by
-- the time the choice comes back, and the sample may already have advanced.
local function ColorDetail(spec, x, y, l, b, r, t)
    local frame, section, color = spec.frame, spec.sectionId
    if section == "colors_texture_layer" then
        local edges = spec.anchor.grads
        if edges then
            local u, v = (x - l) / (r - l), (y - b) / (t - b)
            local function End(key, distance)
                return distance <= .3 and edges[key] and edges[key]:IsVisible()
            end
            if End("right", 1-u) or End("left", u) or End("up", 1-v) or End("down", v) then
                color = LayerColorName("Texture layer gradient end", spec.suffix)
            end
        end
    elseif section == "colors_portrait" then
        color = M.EditorPreview.PortraitBorderAt(frame, x, y) and "Border custom color" or "Background color"
    elseif frame and frame.hpBar and Contains(frame.hpBar, x, y) then
        local fill = frame.hpBar:GetStatusBarTexture()
        if fill and not Contains(fill, x, y) and Contains(frame.hpBarBG, x, y) then
            if section == "colors_group_frames" then section, color = "colors_group_frames_background", "Background Color"
            else section, color = "colors_background", "Bar background tint" end
        end
    end
    if color then
        local prefix = spec.label:match("^.-: ") or ""
        return { label = prefix .. Tr(color), ownerLabel = color, sectionId = section }
    end
end

local function PaintClick(button)
    local picker = button._paintPicker
    if not picker or M.IsConfigCombatLocked() then return end
    local x, y = GetCursorPosition()
    local secret = MSUF.Util and MSUF.Util.IsSecret
    if (secret and (secret(x) or secret(y))) or not x or not y then return end
    local hits, first, details = {}, nil, {}
    local textHit, textCount = nil, 0
    local H = M.PreviewHelpers
    for _, target in ipairs(picker.targets) do
        local region = target._paintAnchor
        local l, b, r, t = H.PreviewRect(region, true)
        if l and target:IsVisible() and x >= l and x <= r and y >= b and y <= t
            and (region:GetObjectType() ~= "FontString" or H.TextAt(region, x, y)) then
            hits[#hits + 1] = target
            if target._paintSpec.textMode then
                textHit, textCount = target, textCount + 1
            end
            details[target] = ColorDetail(target._paintSpec, x, y, l, b, r, t)
            if target == button or not first or first ~= button and first:GetFrameLevel() < target:GetFrameLevel() then
                first = target
            end
        end
    end
    if not first then return end
    local brush, token = M.colorsBrushHex, picker.key
    local scene = picker.castPanel and picker.castPanel._castScene
    local castColor = scene and M.EditorPreview.CastColorAt(scene:Frame(), x, y)
    local function Open(target)
        if target._paintPicker ~= picker or picker.key ~= token or brush ~= M.colorsBrushHex
            or not target._paintAnchor:IsVisible() or M.IsConfigCombatLocked() then return end
        target._paintOpen(castColor, details[target])
    end
    local function Label(target) return details[target] and details[target].label or target._label end
    -- A single visible text label owns its ink. Keep the chooser for two
    -- overlapping labels, painting from a palette, and other kinds of layers.
    if textCount == 1 and not brush then return Open(textHit) end
    if #hits > 1 and H.PickPreviewOverlap(picker, first, hits, Label, Open) then return end
    Open(first)
end

local CLICK_TARGET_TOOLTIP_OPTS = { owner = "ANCHOR_CURSOR" }
local CLICK_TARGET_SCRIPTS = {
    OnHide = function(self)
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end,
    OnMouseWheel = function(self, delta)
        -- Paint hit targets cover the native preview canvas. Delegate first so
        -- Ctrl+wheel retains preview zoom; the canvas routes a plain tick to the
        -- page scroller itself. A non-preview target falls back centrally.
        local delegate = self._panDelegate
        if delegate and delegate("OnMouseWheel", delta) then return end
        if type(M.ForwardMenuScrollWheel) == "function" then M.ForwardMenuScrollWheel(delta) end
    end,
    OnMouseDown = function(self, mouseButton)
        local delegate = self._panDelegate
        if not delegate then return end
        if (mouseButton == "LeftButton" and IsControlKeyDown and IsControlKeyDown())
            or mouseButton == "MiddleButton" then
            delegate("OnMouseDown", mouseButton)
        end
    end,
    OnMouseUp = function(self, mouseButton)
        local delegate = self._panDelegate
        if delegate then delegate("OnMouseUp", mouseButton) end
    end,
    OnClick = function(self, mouseButton)
        if mouseButton == "LeftButton" and IsControlKeyDown and IsControlKeyDown() then return end
        local onRightClick = self._paintRightClick
        if mouseButton == "RightButton" and onRightClick then
            onRightClick(self)
            return
        end
        PaintClick(self)
    end,
}

local function AddClickTarget(host, anchor, onClick, onRightClick, label, priority, panDelegate, tooltipText, levelAnchor)
    if not (host and anchor and type(onClick) == "function") then return nil end
    local button = table.remove(clickTargetPool)
    if button then
        button:SetParent(host)
        button:ClearAllPoints()
        button:SetAllPoints(anchor)
        button:Show()
    else
        button = PixelLayoutRegion(CreateFrame("Button", nil, host))
        button:SetAllPoints(anchor)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    if button.SetFrameLevel and host.GetFrameLevel then
        local localPriority = floor((tonumber(priority) or 0) / 10)
        local targetBase
        if levelAnchor and levelAnchor.GetFrameLevel then
            -- Anchor to the shield: pinning reparents the host and lifts the
            -- whole subtree, so absolute caps would strand rebuilt targets
            -- BELOW the shield (first click works, every later one is eaten).
            targetBase = (levelAnchor:GetFrameLevel() or 0) + 11
        else
            local popupLevel = tonumber(M.MENU_POPUP_FRAME_LEVEL) or 120
            targetBase = min((host:GetFrameLevel() or 0) + COLOR_TARGET_LEVEL, popupLevel - 19)
        end
        button:SetFrameLevel(targetBase + localPriority)
    end
    if not button._msuf2ClickTargetWired then
        button._msuf2ClickTargetWired = true
        button:EnableMouseWheel(true)
        if button.SetPropagateMouseWheel then button:SetPropagateMouseWheel(false) end
        button:SetScript("OnHide", CLICK_TARGET_SCRIPTS.OnHide)
        button:SetScript("OnMouseWheel", CLICK_TARGET_SCRIPTS.OnMouseWheel)
        button:SetScript("OnMouseDown", CLICK_TARGET_SCRIPTS.OnMouseDown)
        button:SetScript("OnMouseUp", CLICK_TARGET_SCRIPTS.OnMouseUp)
        button:SetScript("OnClick", CLICK_TARGET_SCRIPTS.OnClick)
        local hover = PixelLayoutRegion(button:CreateTexture(nil, "HIGHLIGHT"))
        hover:SetAllPoints()
        hover:SetColorTexture(0.18, 0.66, 1, 0.18)
    end
    if M.AddTooltip then
        M.AddTooltip(button, label,
            tooltipText or Tr("Click to edit these colors. Right-click opens the matching section below."),
            CLICK_TARGET_TOOLTIP_OPTS)
    end
    button._panDelegate = type(panDelegate) == "function" and panDelegate or nil
    button._paintRightClick = type(onRightClick) == "function" and onRightClick or nil
    button._paintOpen, button._paintAnchor, button._label, button.part = onClick, anchor, label, label
    return button
end

-- P.Build runs these stages once, in order, over one per-call state table. Values
-- a later stage assigns (ShowCategory, the lazily built preview boxes, the
-- resources strip, the click-target list) are read through the table so the
-- closures of earlier stages see them at call time.
local PainterBuild = {}
local function NormalizeCategory(key, valid, fallback)
    if type(key) == "string" and key:sub(1, 13) == "colors_suite_" and valid.suite then
        return "suite"
    end
    return valid[key] and key or fallback
end
local function SelectorChoices(categories)
    local values, valid = {}, {}
    for _, category in ipairs(categories) do
        valid[category.key] = category
        values[#values + 1] = { value = category.key, text = category.shortTitle or category.title }
    end
    return values, valid
end
function PainterBuild.Selector(state)
    local ctx, builder, categories = state.ctx, state.builder, state.categories
    local selectorValues, valid = SelectorChoices(categories)
    local function Current()
        return NormalizeCategory(M.colorsPainterCategory, valid, categories[1].key)
    end

    -- Category choice is page navigation, not preview chrome.  Keep it outside
    -- the collapsible preview so the active settings remain reachable even
    -- when the preview is closed or temporarily pinned.
    local pageW = tonumber(builder.width) or tonumber(ctx.width) or 720
    local selectorOpts = {
        values = selectorValues,
        history = false,
        width = pageW,
        label = "Editing",
        labelWidth = 64,
        centerY = -27,
        getValue = Current,
        setValue = function(value)
            local ShowCategory = state.ShowCategory
            if ShowCategory then
                local changed = value ~= Current()
                ShowCategory(value)
                if changed and M.scrollFrame then T.ScrollToTop(M.scrollFrame) end
            end
        end,
    }
    local selectorMetrics = W.MeasureScopeOverrideBar and W.MeasureScopeOverrideBar(selectorValues, selectorOpts)
    local selectorH = max(54, math.abs((selectorMetrics and selectorMetrics.bottomY) or -39) + 14)
    local selector = (T.Panel and T.Panel(builder.parent, nil, T.colors.glassStatus or T.colors.header, T.colors.borderSoft))
        or PixelLayoutRegion(CreateFrame("Frame", nil, builder.parent))
    if T.ApplySurface then T.ApplySurface(selector, "status") end
    selector:SetPoint("TOPLEFT", builder.parent, "TOPLEFT", builder.x, builder.y)
    selector:SetSize(pageW, selectorH)
    selector._msuf2Width = pageW
    builder.y = builder.y - selectorH - 8
    if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(builder.y) + 28) end
    local categoryBar = W.ScopeOverrideBar and W.ScopeOverrideBar(ctx, selector, selectorOpts)
    RegisterControl(categoryBar,
        ControlMeta("opt_colors", "advanced", "preview.scope.selector", "ephemeral"),
        "Editing", "segment", selectorValues)
    if categoryBar and categoryBar._msuf2RuntimeControlRecord then M.ControlSchema.ScopeOwner(categoryBar, "colors") end
    if categoryBar and categoryBar.buttons and M.AddTooltip then
        for i, item in ipairs(selectorValues) do
            local category, button = valid[item.value], categoryBar.buttons[i]
            if category and button then
                M.AddTooltip(button, Tr(category.title or category.shortTitle or ""), Tr(category.subtitle or ""), { hook = true })
            end
        end
    end
    if W.AttachStickyPageHeader then
        local sticky = { gap = 4, flowGap = 8, builder = builder, ctx = ctx }
        sticky.pageKey, sticky.wrapper = ctx and ctx.key, ctx and ctx.wrapper
        W.AttachStickyPageHeader(selector, sticky)
    end
    state.valid, state.Current, state.categoryBar = valid, Current, categoryBar
end
function PainterBuild.PreviewShell(state)
    local ctx, builder = state.ctx, state.builder

    local section, _, fixedPreview = W.FixedPreviewSection(ctx, builder, {
        title = "Color preview",
        height = 180,
        -- A cached Suite page needs its preview back before it can paint a tab picked at another size.
        shouldShow = function() return not state.compactSuitePreview or state.Current() ~= "suite" end,
    })
    -- Palette and usage guidance belong to the settings flow. Keeping them out
    -- of the fixed shell leaves that slot exclusively to the compact preview.
    if not builder._collapsibleStartY then builder._collapsibleStartY = builder.y end
    local paletteSection = builder:Section("Quick Palette", 82)
    local width = section._msuf2Width or ctx.width or 720
    local innerW = width - 32

    local host = PixelLayoutRegion(CreateFrame("Frame", nil, section))
    host:SetPoint("TOPLEFT", section, "TOPLEFT", 16, -38)
    host:SetSize(innerW, 132)
    -- Native preview elements can extend beyond their canvas while zoomed or
    -- panned. The paint buttons mirror those element bounds at a high frame
    -- level, so without a hard owner boundary an invisible target can reach
    -- into the navigation rail and intercept its hover/clicks.
    if host.SetClipsChildren then host:SetClipsChildren(true) end
    local shield = InstallColorOnlyShield(host)

    -- Zoom chrome is noise for a color task: keep the controls functional but
    -- fade them in only while the pointer is over the preview.
    local zoomBars = {}
    -- Keep the zoom clusters strictly above the shield and the paint click
    -- targets. Levels are taken relative to the shield itself (no host math,
    -- no popup caps) and re-asserted on every tab switch, because preview
    -- internals may re-level their chrome during refreshes.
    local function RaiseZoomBar(bar)
        if bar and bar.SetFrameLevel and shield and shield.GetFrameLevel then
            local level = (shield:GetFrameLevel() or 0) + 30
            bar:SetFrameLevel(level)
            -- The preview background selector hangs below the zoom bar. The
            -- bar is re-leveled after construction on this paint surface, so
            -- explicitly carry its child above the mouse-catching shield too.
            local backgroundButton = bar._msuf2PreviewBackgroundButton
            if backgroundButton and backgroundButton.SetFrameLevel then
                backgroundButton:SetFrameLevel(level + 1)
            end
        end
    end
    local function RaiseZoomBars()
        for i = 1, #zoomBars do RaiseZoomBar(zoomBars[i]) end
    end
    local function CollectZoomBar(bar)
        if not bar then return end
        zoomBars[#zoomBars + 1] = bar
        RaiseZoomBar(bar)
        local backgroundButton = bar._msuf2PreviewBackgroundButton
        if backgroundButton and backgroundButton.HookScript and not backgroundButton._msuf2ColorPainterRevealHooked then
            backgroundButton._msuf2ColorPainterRevealHooked = true
            backgroundButton:HookScript("OnEnter", function()
                if bar.SetAlpha then bar:SetAlpha(1) end
            end)
        end
    end
    local function SetZoomChromeShown(shown)
        for i = 1, #zoomBars do
            local bar = zoomBars[i]
            if bar.SetAlpha then bar:SetAlpha(shown and 1 or 0) end
        end
    end
    if shield and shield.HookScript then
        shield:HookScript("OnEnter", function() SetZoomChromeShown(true) end)
        shield:HookScript("OnLeave", function()
            if C_Timer and C_Timer.After then
                C_Timer.After(0.30, function()
                    if not (host.IsMouseOver and host:IsMouseOver()) then SetZoomChromeShown(false) end
                end)
            end
        end)
    end

    -- The Player/Target boxes are the default tab's content, but their host is
    -- a fixed 132px frame, so creating them one deferred refresh later (see
    -- EnsureUnitBoxes below) never moves layout. Only when no deferred refresh
    -- can follow do they build synchronously.
    local unitBoxes = {}
    -- The group tab shows one full-width native preview. Like the castbar
    -- panel it is built lazily on first activation of its tab; the default
    -- unit tab must not pay for the native group frame preview. The box lands
    -- in state.groupBox once EnsureGroupBox runs.
    SetZoomChromeShown(false)
    state.section, state.fixedPreview, state.paletteSection, state.innerW = section, fixedPreview, paletteSection, innerW
    state.host, state.shield = host, shield
    state.RaiseZoomBars, state.CollectZoomBar = RaiseZoomBars, CollectZoomBar
    state.SetZoomChromeShown = SetZoomChromeShown
    state.unitBoxes = unitBoxes
end
function PainterBuild.PreviewBoxes(state)
    local ctx, host, unitBoxes, CollectZoomBar = state.ctx, state.host, state.unitBoxes, state.CollectZoomBar
    local Current = state.Current

    -- The color preview keeps zoom/pan but intentionally no layout editing,
    -- so the "?" help must describe this surface instead of the full editor.
    local PAINTER_HELP_LINES = {
        "Click a colored element to edit exactly its colors.",
        "Right-click an element to open its section below.",
        "Ctrl + mouse wheel zooms. Ctrl + drag pans. Fit recenters.",
        "Right-click any color swatch below to reset it to default.",
        "Layout editing lives on the Unit Frames and Group Frames pages.",
    }
    local function RewirePreviewHelp(helpButton)
        local helpers = M.PreviewHelpers
        if not (helpButton and helpers and type(helpers.ShowPreviewControlsHelp) == "function") then return end
        helpButton:SetScript("OnClick", function(self)
            local lines = {}
            for i = 1, #PAINTER_HELP_LINES do lines[i] = Tr(PAINTER_HELP_LINES[i]) end
            helpers.ShowPreviewControlsHelp(self, { M = M, T = T, W = W, Tr = Tr, lines = lines })
        end)
    end
    -- Zoom chrome stays collected for the reveal-on-hover fade and its help re-wired.
    local function WireZoomChrome(zoomBar, helpButton)
        CollectZoomBar(zoomBar)
        if zoomBar and zoomBar.SetAlpha then zoomBar:SetAlpha(0) end
        RewirePreviewHelp(helpButton)
    end
    -- The castbar tab shows one full-width panel instead of two half panels;
    -- built lazily on first activation of the tab.
    local function EnsureCastBox()
        if state.castBox == nil then
            local castBox = MakeUnitPreview(host, ctx, host:GetWidth(), "target", "Target") or false
            state.castBox = castBox
            if castBox then
                -- The first refresh creates the spell and time FontStrings after
                -- the page built its click targets. Attach once when they exist.
                castBox._msuf2CastSceneReady = function()
                    if state.Current() == "cast" and castBox:IsVisible() then
                        state.RebuildClickTargets(state.valid.cast, castBox)
                    end
                end
                castBox:ClearAllPoints()
                castBox:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
                WireZoomChrome(castBox.zoomBar, castBox.zoomHelpButton)
                castBox:Hide()
            end
        end
        return state.castBox or nil
    end

    local function PaintReady(box)
        local key = state.Current()
        if box:IsVisible() and (key == "unit" and box ~= state.groupBox or key == "group" and box == state.groupBox) then
            state.RebuildClickTargets(state.valid[key])
        end
    end
    local function EnsureGroupBox()
        if state.groupBox == nil then
            local groupBox = MakeGroupPreview(host, ctx, host:GetWidth()) or false
            state.groupBox = groupBox
            if groupBox then
                groupBox._msuf2PaintReady = PaintReady
                WireZoomChrome(groupBox._zoomBar, groupBox._zoomHelpButton)
                groupBox:Hide()
            end
        end
        return state.groupBox or nil
    end

    -- Player and Target share the host's width as it is when each is built, and again on every resize.
    local unitGap = 8
    local function MakeUnitBox(index, unitKey, displayName)
        local width = max(1, floor((host:GetWidth() - unitGap) * 0.5))
        local box = MakeUnitPreview(host, ctx, width, unitKey, displayName)
        if not box then return end
        box:ClearAllPoints()
        box:SetPoint("TOPLEFT", host, "TOPLEFT", (index - 1) * (width + unitGap), 0)
        box._msuf2ResizeColumn = { left = 0, right = 0, gap = unitGap, count = 2, index = index, y = 0 }
        unitBoxes[#unitBoxes + 1] = box
        box._msuf2PaintReady = PaintReady
        WireZoomChrome(box.zoomBar, box.zoomHelpButton)
        return box
    end
    -- Each preview box costs a comparable slice of the entry frame, so the
    -- Target box builds one short tick after Player instead of in the same
    -- frame. The late box re-runs the category pass to pick up its
    -- shown-state, click targets, and first render; a hidden page skips that
    -- sync and the next visible refresh covers it. targetBoxPending stays the
    -- resume marker: if combat quiescence cancels the tracked timer, the next
    -- EnsureUnitBoxes call finishes the pair synchronously.
    local targetBoxPending = false
    local unitBoxesBuilt = false
    -- inCategoryPass: ShowCategory finishes the pair and then shows, focuses
    -- and requests the render of both boxes itself, so its own pass is not
    -- repeated here.
    local function AddTargetBox(inCategoryPass)
        -- Keep the pending marker until this page and its unit surface return.
        if state.wantsUnitBoxes == false
            or (ctx and ctx.wrapper and ctx.wrapper.IsVisible and not ctx.wrapper:IsVisible())
            or (ctx and ctx.key and M.activeKey and M.activeKey ~= ctx.key) then return end
        targetBoxPending = false
        local targetBox = MakeUnitBox(2, "target", "Target")
        if not targetBox then return end
        if not inCategoryPass and not (ctx and ctx.wrapper and ctx.wrapper.IsShown and not ctx.wrapper:IsShown()) then
            state.ShowCategory(Current())
            RequestPreview(targetBox, "MSUF2_COLOR_PAINTER_TARGET_BOX")
        end
    end
    state.EnsureUnitBoxes = function(inCategoryPass)
        if unitBoxesBuilt then
            if targetBoxPending then AddTargetBox(inCategoryPass) end
            return
        end
        -- During the synchronous page-build frame a deferred visible refresh is
        -- already queued, so creation moves to that later frame. Hidden search
        -- index builds never pass the visible-refresh guards and skip the
        -- Player/Target boxes entirely. Without a timer (test harnesses,
        -- degraded clients) creation stays synchronous.
        if ctx and ctx._msuf2Building and C_Timer and C_Timer.After then return end
        unitBoxesBuilt = true
        MakeUnitBox(1, "player", "Player")
        if C_Timer and C_Timer.After then
            targetBoxPending = true
            C_Timer.After(0.02, function()
                if targetBoxPending then AddTargetBox() end
            end)
        else
            AddTargetBox()
        end
    end
    state.EnsureCastBox, state.EnsureGroupBox = EnsureCastBox, EnsureGroupBox
end
function PainterBuild.Delegation(state)
    local shield, unitBoxes = state.shield, state.unitBoxes

    -- Zoom and pan gestures pass through the shield to the hovered preview's
    -- own canvas handlers. Direct canvas mouse input stays disabled on this
    -- color-only surface, but the canvas scripts remain installed and expect
    -- (surface, ...) arguments, so delegation is safe.
    local function HoveredPreviewSurface()
        local function SurfaceOf(box)
            if box and box.IsShown and box:IsShown() and box.IsMouseOver and box:IsMouseOver() then
                return box.canvas or box._stage
            end
        end
        for i = 1, #unitBoxes do
            local surface = SurfaceOf(unitBoxes[i])
            if surface then return surface end
        end
        return SurfaceOf(state.castBox or nil) or SurfaceOf(state.groupBox)
    end
    local function DelegateSurfaceScript(scriptName, ...)
        local surface = HoveredPreviewSurface()
        local handler = surface and surface.GetScript and surface:GetScript(scriptName)
        if type(handler) == "function" then
            handler(surface, ...)
            return true
        end
        return false
    end
    if shield then
        shield:SetScript("OnMouseWheel", function(_, delta)
            -- The canvas wheel handler zooms on Ctrl and forwards plain wheel
            -- input to the menu scroll on its own.
            if DelegateSurfaceScript("OnMouseWheel", delta) then return end
            if type(M.ForwardMenuScrollWheel) == "function" then M.ForwardMenuScrollWheel(delta) end
        end)
        shield:SetScript("OnMouseDown", function(_, mouseButton)
            if (mouseButton == "LeftButton" and IsControlKeyDown and IsControlKeyDown())
                or mouseButton == "MiddleButton" then
                DelegateSurfaceScript("OnMouseDown", mouseButton)
            end
        end)
        shield:SetScript("OnMouseUp", function(_, mouseButton)
            DelegateSurfaceScript("OnMouseUp", mouseButton)
        end)
    end

    local function RefreshPreviews(reason)
        local groupBox, castBox = state.groupBox, state.castBox
        for i = 1, #unitBoxes do RequestPreview(unitBoxes[i], reason) end
        if groupBox then RequestPreview(groupBox, reason) end
        if castBox then RequestPreview(castBox, reason) end
        P.RefreshResourcesStrip()
    end
    state.DelegateSurfaceScript, state.RefreshPreviews = DelegateSurfaceScript, RefreshPreviews
end
function PainterBuild.Palette(state)
    local ctx, paletteSection, innerW = state.ctx, state.paletteSection, state.innerW

    -- Hint line: makes the clickable preview discoverable and doubles as the
    -- status line for the palette brush.
    local HINT_BASE = "Click an element in the preview to edit its colors. Right-click a color swatch to reset it to default."
    local hintLine = Label(paletteSection, HINT_BASE, 16, -36, innerW, T.colors.muted)
    local hintResetSerial = 0
    local function DefaultHintText()
        if M.colorsBrushHex then
            return M.Format("Brush active (%s): click preview to paint. Click the swatch again to disarm.", tostring(M.colorsBrushHex))
        end
        return Tr(HINT_BASE)
    end
    local function SetHintStatus(text, holdSeconds)
        hintResetSerial = hintResetSerial + 1
        local serial = hintResetSerial
        T.SetTranslatedText(hintLine, text or DefaultHintText())
        if text and holdSeconds and C_Timer and C_Timer.After then
            C_Timer.After(holdSeconds, function()
                if serial == hintResetSerial then T.SetTranslatedText(hintLine, DefaultHintText()) end
            end)
        end
    end

    -- Palette row: saved + recent colors from the shared picker store. A click
    -- arms the swatch as a brush; the next preview click paints with it.
    local function PaletteStore()
        local db = type(M.EnsureDB) == "function" and M.EnsureDB() or MSUF_DB
        local store = type(db) == "table" and db.menu2ColorPicker or nil
        return type(store) == "table" and store or nil
    end
    local function PaletteHexToRGB(value)
        local hex = tostring(value or ""):match("^%s*#?(%x%x%x%x%x%x)%s*$")
        if not hex then return nil end
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    end
    local PALETTE_SLOTS = 14
    local paletteSlots = {}
    local paletteEmptyHint
    local function RefreshPaletteBrushVisuals()
        for i = 1, #paletteSlots do
            local slot = paletteSlots[i]
            if slot._msuf2Edge then
                if slot._msuf2Hex and slot._msuf2Hex == M.colorsBrushHex then
                    slot._msuf2Edge:SetVertexColor(1.00, 0.82, 0.20, 1)
                else
                    slot._msuf2Edge:SetVertexColor(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.9)
                end
            end
        end
    end
    local function SetBrush(hex)
        M.colorsBrushHex = hex
        RefreshPaletteBrushVisuals()
        if hex then
            SetHintStatus(Tr("Brush armed: click a preview element to paint it. Right-click the swatch to disarm."))
        else
            SetHintStatus(nil)
        end
    end
    local paletteLabel = Label(paletteSection, "My colors", 16, -62, 96, T.colors.dim, "GameFontNormalSmall")
    paletteLabel:SetJustifyH("LEFT")
    local paletteX = 96
    local function NewSlot(i)
        local slot = PixelLayoutRegion(CreateFrame("Button", nil, paletteSection))
        slot:SetSize(26, 16)
        slot:SetPoint("TOPLEFT", paletteSection, "TOPLEFT", paletteX + 16 + (i - 1) * 32, -60)
        slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        slot._msuf2Fill, slot._msuf2Edge = T.CreateSuperellipseLayers(slot, "_msuf2PaletteSwatch", 1, "ARTWORK", "OVERLAY")
        local hover = PixelLayoutRegion(slot:CreateTexture(nil, "HIGHLIGHT"))
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.10)
        slot:SetScript("OnClick", function(self, mouseButton)
            if not self._msuf2Hex then return end
            if mouseButton == "RightButton" or M.colorsBrushHex == self._msuf2Hex then
                SetBrush(nil)
            else
                SetBrush(self._msuf2Hex)
            end
        end)
        if M.AddTooltip then
            M.AddTooltip(slot, "Palette color", Tr("Click to arm this color as a brush, then click a preview element to paint it."), { hook = true })
        end
        RegisterControl(slot,
            ControlMeta("opt_colors", "advanced", "preview.palette.slot." .. tostring(i), "ephemeral"),
            "Palette color", "button")
        if slot._msuf2RuntimeControlRecord then M.ControlSchema.Owned(slot, "colors", "menuState") end
        slot:Hide()
        paletteSlots[i] = slot
        return slot
    end
    -- Hidden catalog builds enumerate every possible slot. Live pages only need the occupied ones.
    if ctx.hiddenBuild or (ctx.entry and ctx.entry.hiddenBuild) then
        for i = 1, PALETTE_SLOTS do NewSlot(i) end
    end
    local seen = {}
    local function AddSwatches(list, shown)
        if type(list) ~= "table" then return shown end
        for i = 1, #list do
            if shown >= PALETTE_SLOTS then break end
            local hex = list[i]
            local r, g, b = PaletteHexToRGB(hex)
            if r and not seen[hex] then
                seen[hex] = true
                shown = shown + 1
                local slot = paletteSlots[shown] or NewSlot(shown)
                slot._msuf2Hex = hex
                if slot._msuf2Fill.SetColorTexture then slot._msuf2Fill:SetColorTexture(r, g, b, 1)
                else slot._msuf2Fill:SetVertexColor(r, g, b, 1) end
                slot:Show()
            end
        end
        return shown
    end
    local function RefreshPaletteSlots()
        local store = PaletteStore()
        for hex in pairs(seen) do seen[hex] = nil end
        local shown = AddSwatches(store and store.saved, 0)
        shown = AddSwatches(store and store.recent, shown)
        for i = shown + 1, #paletteSlots do
            paletteSlots[i]._msuf2Hex = nil
            paletteSlots[i]:Hide()
        end
        if not paletteEmptyHint then
            paletteEmptyHint = Label(paletteSection, "Save or pick colors in the color picker to reuse them here.",
                paletteX + 16, -62, innerW - paletteX - 16, T.colors.dim, "GameFontNormalSmall")
        end
        paletteEmptyHint:SetShown(shown == 0)
        if M.colorsBrushHex and not seen[M.colorsBrushHex] then
            SetBrush(nil)
        else
            RefreshPaletteBrushVisuals()
        end
    end
    RefreshPaletteSlots()
    M.TrackRefresh(ctx, RefreshPaletteSlots)
    state.paletteHint = hintLine
    state.SetHintStatus, state.PaletteHexToRGB = SetHintStatus, PaletteHexToRGB
end
function PainterBuild.PaintTargets(state)
    local ctx, section, innerW, host, shield, unitBoxes = state.ctx, state.section, state.innerW, state.host, state.shield, state.unitBoxes
    local Current, RefreshPreviews, DelegateSurfaceScript = state.Current, state.RefreshPreviews, state.DelegateSurfaceScript
    local SetHintStatus, PaletteHexToRGB = state.SetHintStatus, state.PaletteHexToRGB

    -- Click-to-paint: resolve the section that owns the clicked element and
    -- open the shared context picker on its real bound color controls.
    local function EnsureSectionForPaint(sectionId)
        if not sectionId then return nil end
        local pageKey = (ctx and ctx.key) or M.activeKey or "opt_colors"
        local cache = M.cache and M.cache[pageKey]
        if not cache then return nil end
        local sections = cache.sections
        local target = sections and sections[sectionId]
        if not target and type(M.ColorsEnsureCategoryBuilt) == "function" then
            M.ColorsEnsureCategoryBuilt(sectionId)
            sections = cache.sections
            target = sections and sections[sectionId]
        end
        -- A lazy body not built yet builds now, so the first paint click finds its color owners.
        W.EnsureSectionContent(target)
        return target
    end
    local function SectionPaintOwners(sectionId)
        local target = EnsureSectionForPaint(sectionId)
        local entry = target and target._msuf2CollapsibleEntry
        if not entry then return nil end
        local root = entry
        while root.ancestorEntry do root = root.ancestorEntry end
        local owners = root._msuf2ColorContextOwners
        if type(owners) == "table" and #owners > 0 then return owners end
        return nil
    end
    local function FindOwnerByLabel(owners, label)
        if not (owners and label) then return nil end
        local translated = Tr(label)
        for i = 1, #owners do
            local name = owners[i]._msuf2ColorLabel
            if name == label or name == translated then return owners[i] end
        end
    end
    local function ApplyBrushToOwner(owner, ownerLabel)
        local r, g, b = PaletteHexToRGB(M.colorsBrushHex)
        if not (r and owner) then return false end
        if owner.SetRGB then owner:SetRGB(r, g, b) end
        if type(owner._msuf2OnColorChanged) == "function" then owner._msuf2OnColorChanged(r, g, b) end
        SetHintStatus(Tr("Painted:") .. " " .. Tr(tostring(ownerLabel or owner._msuf2ColorLabel or "color")), 2.5)
        return true
    end
    local function OpenPaintTarget(spec, category, ownerLabel)
        local sectionId = spec.sectionId or CATEGORY_SECTION[category.key]
        local owners = SectionPaintOwners(sectionId)
        if not owners then return false end
        local requested = ownerLabel or spec.ownerLabel
        local initialOwner = FindOwnerByLabel(owners, requested)
        if requested and not initialOwner and M.colorsBrushHex then return false end
        initialOwner = initialOwner or owners[1]
        if initialOwner and initialOwner.IsEnabled and not initialOwner:IsEnabled() then return false end
        if M.colorsBrushHex then
            if ApplyBrushToOwner(initialOwner, spec.label) then return true end
        end
        if type(W.OpenColorContextPicker) ~= "function" then return false end
        W.OpenColorContextPicker(
            spec.label or category.title,
            owners,
            category.pickerNote,
            initialOwner,
            nil,
            nil,
            function() RefreshPreviews("MSUF2_COLOR_PAINTER_LIVE") end)
        return true
    end
    -- The external Editing navigator filters preview AND section list.  Keep a
    -- concise description in the preview card so its current content remains
    -- clear without duplicating the selector.
    local tabDescription = Label(section, "", 144, -14, innerW - 144, T.colors.muted)
    ctx:AddResizeCallback(function() tabDescription:SetWidth(section._msuf2Width - 32 - 144) end)

    state.clickTargets = {}
    local picker = { host = host }
    local targetAnchors, castTargets = {}, {}
    local targetCategory, targetLevel
    local function FocusColorSection(sectionId, source)
        sectionId = sectionId or CATEGORY_SECTION[Current()]
        local target = EnsureSectionForPaint(sectionId)
        if target and type(W.FocusCollapsibleSection) == "function" then
            local spec = source and source._paintSpec
            local row = spec and target.textModes and target.textModes[spec.textMode]
            if not row then return W.FocusCollapsibleSection(target, { persist = true, flash = true }) end
            return W.FocusCollapsibleSection(target, { persist = true, flash = false, onFocus = function()
                if source._paintSpec ~= spec or not source:IsVisible() or not row:IsVisible() then return end
                if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(source) then GameTooltip:Hide() end
                state.SetZoomChromeShown(false)
                T.PlayNeonFlash(source, "info", { beacon = true })
                T.PlayNeonFlash(row, "info", { beacon = true })
                if row:GetValue() == "DEFAULT" then
                    T.PlayNeonFlash(target.textModes.default, "info", { beacon = true })
                end
            end })
        end
        return false
    end
    local function RebuildClickTargets(category, castPanel)
        castTargets[1] = castPanel
        local anchors, changed = ResolveCategoryAnchors(castPanel and castTargets or unitBoxes, state.groupBox, category.key, targetAnchors)
        local level = shield:GetFrameLevel()
        -- Anchors follow their regions without a new binding. Rebuild when an
        -- actual target, category or shield level changes, including late mocks.
        if not changed and targetCategory == category and targetLevel == level and #state.clickTargets == #anchors then return end
        targetCategory, targetLevel = category, level
        ReleaseClickTargets(state.clickTargets)
        local clickTargets = state.clickTargets
        picker.targets, picker.key, picker.castPanel = clickTargets, {}, castPanel
        for i = #clickTargets, 1, -1 do clickTargets[i] = nil end
        for i = 1, #anchors do
            local spec = anchors[i]
            local navigateTooltip = NAVIGATE_ONLY_SECTIONS[spec.sectionId or ""]
            local target
            target = AddClickTarget(host, spec.anchor, function(castColor, detail)
                if navigateTooltip and not M.colorsBrushHex then
                    FocusColorSection(spec.sectionId, target)
                    return
                end
                local ownerLabel = castPanel and spec.anchor == castPanel.mock.cast and castColor
                local paint = detail or spec
                if not OpenPaintTarget(paint, category, ownerLabel) then
                    FocusColorSection(paint.sectionId or CATEGORY_SECTION[category.key])
                end
            end, function()
                FocusColorSection(spec.sectionId or CATEGORY_SECTION[category.key], target)
            end, spec.label or category.title, spec.priority, DelegateSurfaceScript,
            navigateTooltip and Tr(navigateTooltip) or nil,
            shield)
            if target then
                target._paintPicker, target._paintSpec = picker, spec
                clickTargets[#clickTargets + 1] = target
            end
        end
    end
    state.tabDescription, state.FocusColorSection = tabDescription, FocusColorSection
    state.OpenPaintTarget, state.RebuildClickTargets = OpenPaintTarget, RebuildClickTargets
end
function PainterBuild.ResourcesStrip(state)
    local ctx, host, shield = state.ctx, state.host, state.shield
    local FocusColorSection, OpenPaintTarget = state.FocusColorSection, state.OpenPaintTarget
    -- Resources tab: menu-only preview strip that follows the Power type /
    -- Resource type dropdowns. The live unit frames can only render the
    -- player's own class resources, so they cannot preview foreign selections.
    -- The strip lands in state.resourcesStrip (false once known unavailable).
    local function EnsureResourcesStrip(category)
        if state.resourcesStrip ~= nil then return state.resourcesStrip or nil end
        local preview = category and category.preview
        if type(preview) ~= "table" then
            state.resourcesStrip = false
            return nil
        end
        local strip = PixelLayoutRegion(CreateFrame("Frame", nil, host))
        strip:SetPoint("TOPLEFT", host, "TOPLEFT", 24, 0)
        strip:SetPoint("TOPRIGHT", host, "TOPRIGHT", -24, 0)
        strip:SetHeight(132)
        if strip.SetFrameLevel and host.GetFrameLevel then
            local base = (shield and shield.GetFrameLevel and shield:GetFrameLevel())
                or ((host:GetFrameLevel() or 0) + COLOR_SHIELD_LEVEL)
            strip:SetFrameLevel(base + 11)
        end
        local barW = 340
        local function StripButton(y, height, label, sectionId, ownerLabel)
            local button = PixelLayoutRegion(CreateFrame("Button", nil, strip))
            button:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, y)
            button:SetSize(barW + 24, height)
            button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            local hover = PixelLayoutRegion(button:CreateTexture(nil, "HIGHLIGHT"))
            hover:SetAllPoints()
            hover:SetColorTexture(0.18, 0.66, 1, 0.12)
            if M.AddTooltip then
                M.AddTooltip(button, label,
                    Tr("Click to open the matching section below. With a brush active, left-click paints it."),
                    { owner = "ANCHOR_CURSOR" })
            end
            ForwardMenuScrollWheel(button)
            button:SetScript("OnClick", function(_, mouseButton)
                if mouseButton == "RightButton" or not M.colorsBrushHex then
                    FocusColorSection(sectionId)
                    return
                end
                if not OpenPaintTarget({ sectionId = sectionId, label = label, ownerLabel = ownerLabel }, category) then
                    FocusColorSection(sectionId)
                end
            end)
            return button
        end

        local powerRow = StripButton(-2, 50, "Power Bar Colors", "colors_power", "Color")
        local powerLabel = Label(powerRow, "", 12, -4, barW, T.colors.text)
        local powerHost = PixelLayoutRegion(CreateFrame("Frame", nil, powerRow))
        powerHost:SetPoint("TOPLEFT", powerRow, "TOPLEFT", 12, -24)
        powerHost:SetSize(barW, 18)
        local powerSurface = M.PreviewHelpers.NewRuntimeUnitSurface(powerHost, "player", { power = .62 }, function(spec)
            spec.width, spec.height = barW, 18
            spec.power.enabled, spec.power.detached, spec.power.embed, spec.power.height = true, false, true, 18
            spec.prediction.enabled = false
        end, true)
        local resourceRow = StripButton(-66, 56, "Class Resource Colors", "colors_class_power", "Color")
        local resourceLabel = Label(resourceRow, "", 12, -4, barW, T.colors.text)
        local resourceHost = PixelLayoutRegion(CreateFrame("Frame", nil, resourceRow))
        resourceHost:SetPoint("TOPLEFT", resourceRow, "TOPLEFT", 12, -28)
        resourceHost:SetSize(barW, 22)
        local roots, samples = {}, { {}, {} }
        local function ResourceScene(index, spec, value)
            local root = roots[index]
            if not root then root = MSUF.GF.NewPreviewScene(resourceHost) roots[index] = root end
            root:Activate()
            local sample = samples[index]
            M.ClassPowerPreview.SceneStatic(sample, spec, M.ClassPowerPreview.ClassForSpec(spec))
            M.ClassPowerPreview.SceneValues(sample, spec, value)
            local scene = root:ClassPower({ sample = sample, playerWidth = barW, playerHeight = 22 })
            local function FitResource()
                local container = scene.CP.container
                local split = preview.fullEnabled() and .5 or 1
                container:SetScale(min(1, barW * split / max(1, container:GetWidth()), 22 / max(1, container:GetHeight())))
                container:ClearAllPoints()
                container:SetPoint("CENTER", resourceHost, "CENTER",
                    split == .5 and (index == 1 and -barW * .25 or barW * .25) or 0, 0)
            end
            if not scene._msufStripViewport then
                local refresh = scene.Refresh
                function scene:Refresh()
                    local result = refresh(self)
                    if self.frame then FitResource() end
                    return result
                end
                scene._msufStripViewport = true
            end
            FitResource()
        end
        strip:HookScript("OnHide", function()
            powerSurface.root:Deactivate()
            for _, root in pairs(roots) do root:Deactivate() end
        end)
        powerSurface.layerVisible = { health = false, border = false, nameText = false, hpText = false, powerText = false,
            portrait = false, status = false, buff = false, debuff = false, auras = false,
            dispelOverlay = false, dispelSymbol = false, texLayer = false }
        function strip.Update()
            if not strip:IsVisible() then return end
            T.SetTranslatedText(powerLabel, Tr("Power") .. " - " .. Tr(preview.powerLabel() or ""))
            T.SetTranslatedText(resourceLabel, Tr("Class Resource") .. " - " .. Tr(preview.resourceLabel() or ""))
            local powerToken = M.colorsPowerToken or "MANA"
            local powerType = 0
            local constants = MSUF.Require("MSUF_CP_CONST", FILE)
            for key, token in pairs(constants.POWER_TYPE_TOKENS) do if token == powerToken then powerType = key break end end
            powerSurface:Refresh({ power = .62, powerType = powerType, powerToken = powerToken })
            local selected = M.colorsCPToken or "COMBO_POINTS"
            local stagger = constants.STAGGER
            local spec, value
            -- All three tints share one Brewmaster sample. The fill selects the painted tier.
            if selected == stagger.TOKENS[1] or selected == stagger.TOKENS[2] or selected == stagger.TOKENS[3] then
                spec = M.ClassPowerPreviewSpecs.monk_brewmaster
                if spec then
                    if selected == stagger.TOKENS[1] then value = stagger.YELLOW_TRANSITION * .5
                    elseif selected == stagger.TOKENS[3] then value = (1 + stagger.RED_TRANSITION) * .5
                    elseif spec.value < stagger.YELLOW_TRANSITION or spec.value >= stagger.RED_TRANSITION then
                        value = (stagger.YELLOW_TRANSITION + stagger.RED_TRANSITION) * .5
                    end
                end
            else
                for _, candidate in pairs(M.ClassPowerPreviewSpecs) do
                    if candidate.token == selected and (not spec or candidate.key < spec.key) then spec = candidate end
                end
            end
            if not spec then
                -- A spec without a class bar has no sample of its own: the default one stands in.
                local own = M.GetClassPowerPreviewSpec()
                spec = own.mode ~= "none" and own or M.ClassPowerPreviewSpecs[M.GetClassPowerPreviewSpecKey()]
            end
            ResourceScene(1, spec, value or spec.value)
            if preview.fullEnabled() then ResourceScene(2, spec, spec.segments)
            elseif roots[2] then roots[2]:Deactivate() end
        end
        strip:Hide()
        state.resourcesStrip = strip
        resourceStrips[#resourceStrips + 1] = strip
        return strip
    end
    M.TrackRefresh(ctx, function()
        local resourcesStrip = state.resourcesStrip
        if resourcesStrip and resourcesStrip ~= false and resourcesStrip:IsShown() and resourcesStrip.Update then
            resourcesStrip.Update()
        end
    end)
    state.EnsureResourcesStrip = EnsureResourcesStrip
end
-- Suite colors live in their own hub and live module editors. Hide both the
-- Color Preview header and the preview-only Quick Palette while Suite is active.
function PainterBuild.SuitePreview(state, category)
    local hideChrome = category.key == "suite"
    if hideChrome == (state.compactSuitePreview == true) then return end
    state.compactSuitePreview = hideChrome
    state.host:SetShown(not hideChrome)
    if state.paletteHint then state.paletteHint:SetShown(not hideChrome) end
    local paletteSection = state.paletteSection
    if paletteSection then
        paletteSection._msuf2FlowHidden = hideChrome or nil
        paletteSection:SetShown(not hideChrome)
    end
    if state.fixedPreview and state.fixedPreview.active and M.RelayoutPageHeaderHost then
        M.RelayoutPageHeaderHost()
    end
    if state.builder and state.builder.RequestRelayoutCollapsibles then
        state.builder:RequestRelayoutCollapsibles()
    end
end
function PainterBuild.Category(state)
    local valid, unitBoxes, categoryBar = state.valid, state.unitBoxes, state.categoryBar
    local EnsureCastBox, EnsureGroupBox, EnsureResourcesStrip = state.EnsureCastBox, state.EnsureGroupBox, state.EnsureResourcesStrip
    local tabDescription, RebuildClickTargets, RaiseZoomBars = state.tabDescription, state.RebuildClickTargets, state.RaiseZoomBars
    local function BoxCount()
        return #unitBoxes + (state.castBox and 1 or 0) + (state.groupBox and 1 or 0)
    end
    state.BoxCount = BoxCount
    -- reassertOnly: the visible refresh's next-frame pass, after a pass that
    -- already requested the renders. It requests none again, unless it had to
    -- create a box, which still needs its first render.
    local function ShowCategory(key, reassertOnly)
        key = NormalizeCategory(key, valid, state.categories[1].key)
        local category = valid[key]
        local boxes = BoxCount()
        local changed = key ~= M.colorsPainterCategory
        if M.SetMenuStateValue then M.SetMenuStateValue("colorsPainterCategory", key) else M.colorsPainterCategory = key end
        local suiteColors = key == "suite"
        PainterBuild.SuitePreview(state, category)
        local castPanel = key == "cast" and EnsureCastBox() or nil
        local strip = key == "resources" and EnsureResourcesStrip(category) or nil
        if key == "group" then EnsureGroupBox() end
        local castBox, resourcesStrip, groupBox = state.castBox, state.resourcesStrip, state.groupBox
        local useUnitBoxes = key ~= "group" and not suiteColors and not castPanel and not strip
        state.wantsUnitBoxes = useUnitBoxes
        if useUnitBoxes then state.EnsureUnitBoxes(true) end
        local noRender = reassertOnly and BoxCount() == boxes
        for i = 1, #unitBoxes do unitBoxes[i]:SetShown(useUnitBoxes) end
        if castBox then castBox:SetShown(castPanel and true or false) end
        if resourcesStrip and resourcesStrip ~= false then resourcesStrip:SetShown(strip and true or false) end
        if groupBox then groupBox:SetShown(key == "group") end
        if key ~= "group" and not suiteColors and not strip then
            local boxes = castPanel and { castPanel } or unitBoxes
            for i = 1, #boxes do
                local unitBox = boxes[i]
                HidePreviewEditorChrome(unitBox, unitBox.canvas, unitBox.sidebar, unitBox.zoomBar, unitBox.animateCombatButton)
                DisableUnitPreviewEditing(unitBox)
                if not noRender then FocusUnitPreview(unitBox, key) end
            end
        end
        if groupBox and key == "group" then
            HidePreviewEditorChrome(groupBox, groupBox._stage, groupBox._layers, groupBox._zoomBar, groupBox._previewAnimationButton)
            if not noRender then RequestPreview(groupBox, "MSUF2_COLOR_PAINTER_GROUP") end
            HideGroupPreviewIcons(groupBox)
        end
        if categoryBar and categoryBar.Refresh then categoryBar:Refresh() end
        if category then
            tabDescription:SetText(category.subtitle or "")
            if strip or suiteColors then
                ReleaseClickTargets(state.clickTargets)
                state.clickTargets = {}
                if strip then strip.Update() end
            else
                RebuildClickTargets(category, castPanel)
            end
        end
        RaiseZoomBars()
        -- One taxonomy: the same tab drives which section category the page
        -- shows below the preview.
        if state.OnCategory then state.OnCategory(key) end
        -- History actions refresh on completion. A manual tab change can expose or hide a visit on its own.
        if changed and not M._msuf2Navigating and M.activeKey == "opt_colors"
            and state.ctx.wrapper:IsVisible() and not M.IsConfigCombatLocked() then
            M.RefreshPageHistoryNav()
        end
    end
    state.ShowCategory = ShowCategory
    M.ColorsSetPainterCategory = ShowCategory
end
function PainterBuild.Lifecycle(state)
    local ctx, section, host, fixedPreview, unitBoxes = state.ctx, state.section, state.host, state.fixedPreview, state.unitBoxes
    local Current, ShowCategory, RefreshPreviews = state.Current, state.ShowCategory, state.RefreshPreviews
    local function EnsurePreviewAttachment()
        if not W.AttachPinnedPreview then return end
        local pageKey = ctx and ctx.key
        local wrapper = ctx and ctx.wrapper
        local record = host._msuf2PinnedPreviewRecord
        if not record or record.pageKey ~= pageKey or record.pageWrapper ~= wrapper then
            W.AttachPinnedPreview(section, host, {
                stateKey = "colorPreview",
                shouldShow = function() return not state.compactSuitePreview end,
                pageKey = pageKey,
                wrapper = wrapper,
            })
        end
    end
    local initialRefreshSerial = 0
    local lastSyncTime, lastSyncCategory, lastSyncBoxCount
    local function RefreshVisiblePreview(reason, skipRender, layout, settle)
        if ctx and ctx.key and M.activeKey and M.activeKey ~= ctx.key then return end
        if ctx and ctx.wrapper and ctx.wrapper.IsVisible and not ctx.wrapper:IsVisible() then return end
        if section.IsVisible and not section:IsVisible() then return end
        -- Page changes release pinned previews and explicitly Hide() their box,
        -- while Menu2 keeps the Colors page itself cached. Reassert both the
        -- host's local shown state and its pin record before touching children.
        -- Showing only Player/Target here cannot make them visible below a
        -- released (hidden) host.
        if not state.compactSuitePreview and host.Show then host:Show() end
        EnsurePreviewAttachment()
        local category = Current()
        local width, height, scale = host:GetWidth(), host:GetHeight(), host:GetEffectiveScale()
        local level, parent = host:GetFrameLevel(), section:GetParent()
        local attachment = host._msuf2PinnedPreviewRecord
        local fixedHeight = section._msuf2FixedPreviewActiveHeight or section._msuf2FixedPreviewHeight
        local locked = M.IsConfigCombatLocked and M.IsConfigCombatLocked()
        if settle then
            skipRender = layout.width and layout.width > 0 and layout.height and layout.height > 0 and not locked
                and layout.width == width and layout.height == height and layout.scale == scale and layout.level == level
                and layout.category == category and layout.parent == parent and layout.attachment == attachment
                and layout.fixedHeight == fixedHeight and layout.boxCount == state.BoxCount() and layout.resources == state.resourcesStrip
        end
        ShowCategory(category, skipRender)
        if not skipRender then
            layout.width, layout.height, layout.scale, layout.level = not locked and width or nil, height, scale, level
            layout.category, layout.parent, layout.attachment, layout.fixedHeight = category, parent, attachment, fixedHeight
            layout.boxCount, layout.resources = state.BoxCount(), state.resourcesStrip
        end
        return true
    end
    local function QueueVisiblePreviewRefresh(reason)
        local now = GetTime and GetTime() or 0
        local cat = Current()
        local boxes = state.BoxCount()
        if reason ~= "MSUF2_COLOR_PAINTER_REFRESH" and now > 0 and lastSyncTime == now
            and lastSyncCategory == cat and lastSyncBoxCount == boxes
            and (state.compactSuitePreview or (host.IsShown and host:IsShown())) then
            return
        end
        initialRefreshSerial = initialRefreshSerial + 1
        local serial = initialRefreshSerial
        local layout = {}
        local rendered = RefreshVisiblePreview(reason, false, layout)
        if rendered then
            lastSyncTime, lastSyncCategory, lastSyncBoxCount = now, Current(), state.BoxCount()
        end
        local timer = C_Timer
        if timer and timer.After then
            timer.After(0, function()
                if serial == initialRefreshSerial then RefreshVisiblePreview(reason, rendered, layout) end
            end)
            timer.After(0.05, function()
                -- Reassert the attachment even when the earlier render request still applies.
                if serial == initialRefreshSerial then RefreshVisiblePreview(reason, false, layout, true) end
            end)
        end
    end
    if section.HookScript then
        section:HookScript("OnShow", function() QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_SHOW") end)
        section:HookScript("OnHide", function()
            initialRefreshSerial = initialRefreshSerial + 1
            lastSyncTime = nil
            local groupBox, castBox = state.groupBox, state.castBox
            for i = 1, #unitBoxes do unitBoxes[i]:Hide() end
            if groupBox then groupBox:Hide() end
            if castBox then castBox:Hide() end
        end)
    end
    if ctx and ctx.wrapper and ctx.wrapper.HookScript then
        ctx.wrapper:HookScript("OnShow", function()
            QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_PAGE_SHOW")
        end)
    end
    M.TrackRefresh(ctx, function()
        if not section:IsShown() then return end
        QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_REFRESH")
    end)
    EnsurePreviewAttachment()
    if ctx and ctx.hiddenBuild then
        if fixedPreview then
            fixedPreview.onActivate = function() QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_FIXED_SHOW") end
        end
        return section
    end
    if section:IsShown()
        and (not ctx or not ctx.key or not M.activeKey or M.activeKey == ctx.key)
        and (not ctx or not ctx.wrapper or not ctx.wrapper.IsVisible or ctx.wrapper:IsVisible()) then
        QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_INITIAL")
    elseif ctx and ctx._msuf2Building and C_Timer and C_Timer.After then
        -- Wait for OnShow / deferred refresh instead of painting hidden boxes twice during build.
        QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_INITIAL")
    else
        ShowCategory(Current())
        if not section:IsShown() then
            local groupBox, castBox = state.groupBox, state.castBox
            for i = 1, #unitBoxes do unitBoxes[i]:Hide() end
            if groupBox then groupBox:Hide() end
            if castBox then castBox:Hide() end
        end
        QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_INITIAL")
    end
    -- Fixed below the color category selector. Internal shield/click-target
    -- levels remain page-native while all settings scroll below the shell.
    if fixedPreview then
        fixedPreview.onActivate = function() QueueVisiblePreviewRefresh("MSUF2_COLOR_PAINTER_FIXED_SHOW") end
    end
    return section
end
function P.Build(ctx, builder, categories)
    if not (ctx and builder and type(categories) == "table" and #categories > 0) then return nil end
    local state = { ctx = ctx, builder = builder, categories = categories }
    PainterBuild.Selector(state)
    PainterBuild.PreviewShell(state)
    PainterBuild.PreviewBoxes(state)
    PainterBuild.Delegation(state)
    PainterBuild.Palette(state)
    PainterBuild.PaintTargets(state)
    PainterBuild.ResourcesStrip(state)
    PainterBuild.Category(state)
    return PainterBuild.Lifecycle(state), state
end
