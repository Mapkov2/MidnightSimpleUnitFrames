local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_ContextColorPicker.lua")
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", "Shell/Menu2/MSUF_Menu2_ContextColorPicker.lua", MSUF.Util)
local W = M.Widgets or {}
local T = M.Theme
local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local Tr = M.TranslateText or M.Tr
-- A color shared by all frames carries that as a suffix of its English name; the name has the translation, not the whole.
local function OwnerLabel(owner)
    local label = owner._msuf2ColorLabel or owner._msuf2SearchText or "Color"
    local name = label:match("^(.+) %(all frames%)$")
    return name and M.Format("%s (all frames)", Tr(name)) or Tr(label)
end

-- Menu-only, progressive color editor. The compact view exposes the common
-- path; contextual targets and the large palettes stay one deliberate click
-- away. No runtime unit-frame hooks are installed.
local picker
local SIMPLE_WIDTH, SIMPLE_HEIGHT = 330, 330
local ADVANCED_WIDTH, ADVANCED_HEIGHT = 610, 420
local PICKER_PAD, PICKER_GAP = 16, 10
local LEFT_CARD_WIDTH = 216
local PICKER_REFERENCE_SCALE = 0.915
local ACTION_SIDE_PAD, ACTION_GAP = 8, 10
local SIMPLE_ACTION_WIDTHS, ADVANCED_ACTION_WIDTHS = { 102, 72, 88 }, { 110, 98, 94 }
local FLAT_BUTTON_WIDTHS = { 54, 54 }
local VALUE_HANDLE_WIDTH, VALUE_HANDLE_HEIGHT = 31, 3

local function Clamp01(value)
    value = tonumber(value) or 0
    if value < 0 then return 0 end
    if value > 1 then return 1 end
    return value
end
local function Byte(value) return floor(Clamp01(value) * 255 + 0.5) end
local function ToHex(r, g, b) return string.format("#%02X%02X%02X", Byte(r), Byte(g), Byte(b)) end
local function Byte01(value) return floor(value * 255 + 0.5) end
local FromHex = M.Widgets.ParseHexColor
local function HSV(h, s, v)
    h, s, v = (tonumber(h) or 0) % 1, Clamp01(s), Clamp01(v)
    local sector = floor(h * 6)
    local f = h * 6 - sector
    local p, q, t = v * (1 - s), v * (1 - f * s), v * (1 - (1 - f) * s)
    sector = sector % 6
    if sector == 0 then return v, t, p end
    if sector == 1 then return q, v, p end
    if sector == 2 then return p, v, t end
    if sector == 3 then return p, q, v end
    if sector == 4 then return t, p, v end
    return v, p, q
end

local Store = W.ColorPickerStore
local function AddRecent(hex)
    local store = Store(true)
    if not (store and hex) then return end
    for i = #store.recent, 1, -1 do if store.recent[i] == hex then table.remove(store.recent, i) end end
    table.insert(store.recent, 1, hex)
    while #store.recent > 9 do table.remove(store.recent) end
end

local function ApplyPickerPriority(panel, blocker)
    if not panel then return end
    if M.ApplyPopupFramePriority then
        M.ApplyPopupFramePriority(panel)
    end
    local strata = panel.GetFrameStrata and panel:GetFrameStrata() or "DIALOG"
    local level = panel.GetFrameLevel and panel:GetFrameLevel() or (M.MENU_POPUP_FRAME_LEVEL or 120)
    if blocker then
        if blocker.SetFrameStrata then blocker:SetFrameStrata(strata) end
        if blocker.SetFrameLevel then blocker:SetFrameLevel(max(0, level - 1)) end
        if blocker.SetToplevel then blocker:SetToplevel(false) end
    end
    if panel.contextList and panel.contextList.SetFrameLevel then
        panel.contextList:SetFrameLevel(level + 40)
    end
end

local function Font(parent, template, text, color)
    return T.Font(parent, template, text or "", color or T.colors.text)
end
local function FontAt(parent, template, text, color, ...)
    local fs = Font(parent, template, text, color)
    fs:SetPoint(...)
    return fs
end
local function MenuFontStamp()
    local db = MSUF_DB
    local general = type(db) == "table" and db.general or nil
    return tostring(type(general) == "table" and general.menuFontKey or "")
        .. "\030" .. tostring(tonumber(MSUF_FontApplyEpoch) or 0)
end
local function RefreshPickerFonts(panel)
    if not (panel) then return end
    local stamp = MenuFontStamp()
    if panel._msuf2MenuFontStamp == stamp then return end
    T.RefreshMenuFonts(panel, true)
    panel._msuf2MenuFontStamp = stamp
    -- The labels were measured with the old font.
    panel._layoutAdvanced = nil
end
-- A translation wider than its design width takes room the others do not need. `spare`: label inset these buttons lack.
local function FitButtonRow(buttons, widths, room, spare)
    local needs, needed, total = {}, 0, 0
    for i = 1, #buttons do
        needs[i] = T.MeasureButtonWidth(buttons[i]) - spare
        needed, total = needed + needs[i], total + max(needs[i], widths[i])
    end
    for i = 1, #buttons do
        buttons[i]:SetWidth(total <= room and max(needs[i], widths[i]) or needs[i] + (room - needed) / #buttons)
    end
end
local function PickerInfoOwnsTooltip(button)
    if not GameTooltip then return false end
    return not GameTooltip.GetOwner or GameTooltip:GetOwner() == button
end
local function ShowPickerInfo(button)
    local tooltip = GameTooltip
    if not (button and tooltip) then return end
    local title = button._msuf2PickerInfoTitle or Tr("Color context")
    local text = button._msuf2PickerInfoText or ""
    tooltip:SetOwner(button, "ANCHOR_RIGHT")
    tooltip:SetText(title, 1, 1, 1)
    if text ~= "" then tooltip:AddLine(text, 0.80, 0.86, 1.00, true) end
    tooltip:Show()
end
local function HidePickerInfo(button)
    if button then button._msuf2PickerInfoPinned = nil end
    if PickerInfoOwnsTooltip(button) then GameTooltip:Hide() end
end
local function RaisePickerInfo(panel)
    local button = panel and panel.infoButton
    if not (button and button.SetFrameLevel) then return end
    local close = panel.closeButton or panel.close
    local level = close and close.GetFrameLevel and close:GetFrameLevel()
        or ((panel.GetFrameLevel and panel:GetFrameLevel() or 0) + 16)
    button:SetFrameLevel(level + 1)
end
local function AddFlatButtonIcon(button, kind)
    local icon = PixelLayoutLeaf(CreateFrame("Frame", nil, button))
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", 5, 0)
    local function Line(x, y, width, height)
        local line = PixelLayoutLeaf(icon:CreateTexture(nil, "ARTWORK"))
        line:SetPoint("TOPLEFT", icon, "TOPLEFT", x, -y)
        line:SetSize(width, height)
        line:SetColorTexture(T.colors.muted[1], T.colors.muted[2], T.colors.muted[3], 0.94)
    end
    local function Outline(x, y, width, height)
        Line(x, y, width, 1)
        Line(x, y + height - 1, width, 1)
        Line(x, y, 1, height)
        Line(x + width - 1, y, 1, height)
    end
    if kind == "copy" then
        Outline(1, 1, 7, 7)
        Outline(4, 4, 7, 7)
    else
        Outline(1, 1, 10, 10)
        Line(3, 1, 6, 4)
        Line(3, 7, 6, 4)
    end
    button._msuf2FlatIcon = icon
end
-- Copy and Save drop their icons where both words do not fit beside them.
local function FitFlatButtons(buttons, room)
    local icons = max(FLAT_BUTTON_WIDTHS[1], T.MeasureButtonWidth(buttons[1]))
        + max(FLAT_BUTTON_WIDTHS[2], T.MeasureButtonWidth(buttons[2])) <= room
    for i = 1, #buttons do
        local label, icon = buttons[i]._msuf2Label, buttons[i]._msuf2FlatIcon
        icon:SetShown(icons)
        label:ClearAllPoints()
        label:SetPoint("LEFT", icons and 20 or 2, 0)
        label:SetPoint("RIGHT", icons and -4 or -2, 0)
    end
    FitButtonRow(buttons, FLAT_BUTTON_WIDTHS, room, icons and 0 or 20)
end
local function BrightSurface(frame, r, g, b, a)
    local wash = PixelLayoutLeaf(frame:CreateTexture(nil, "BORDER", nil, -8))
    wash:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -5)
    wash:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -5, 5)
    wash:SetColorTexture(r, g, b, a or 0.94)
    return wash
end
-- An inset card of the picker: surface, backdrop and bright wash, anchored TOPLEFT.
local function SurfaceCard(parent, x, y, width, height)
    local card = T.Panel(parent, nil, T.colors.coreSurface, T.colors.cardBorder or T.colors.borderSoft)
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(width, height)
    if T.ApplySurface then T.ApplySurface(card, "card") end
    if T.ApplyBackdrop then T.ApplyBackdrop(card, T.colors.coreSurface, T.colors.cardBorder or T.colors.borderSoft) end
    card._msuf2PickerBrightSurface = BrightSurface(card,
        T.colors.coreSurface[1], T.colors.coreSurface[2], T.colors.coreSurface[3], 0.92)
    return card
end
local TRUE_COLOR_KEYS = { "L", "M", "R" }
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function SetTrueColor(self, r, g, b, a)
    a = a or 1
    self.L:SetColorTexture(r, g, b, a)
    self.M:SetColorTexture(r, g, b, a)
    self.R:SetColorTexture(r, g, b, a)
end
local function LayoutTrueColorParts(parts, frame, inset)
    local width = (frame.GetWidth and frame:GetWidth()) or 40
    local height = (frame.GetHeight and frame:GetHeight()) or 20
    local innerW = max(1, width - inset * 2)
    local innerH = max(1, height - inset * 2)
    local cap = min(floor(innerH * 0.5 + 0.5), floor(innerW * 0.5))
    local function Place(region, key)
        region:ClearAllPoints()
        if key == "L" then
            region:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
            region:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, inset)
            region:SetWidth(cap)
        elseif key == "R" then
            region:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -inset)
            region:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
            region:SetWidth(cap)
        else
            region:SetPoint("TOPLEFT", parts.L, "TOPRIGHT", 0, 0)
            region:SetPoint("BOTTOMRIGHT", parts.R, "BOTTOMLEFT", 0, 0)
        end
    end
    Place(parts.L, "L")
    Place(parts.R, "R")
    Place(parts.M, "M")
    if parts.masks then
        local maskSize = innerH
        parts.masks.L:ClearAllPoints()
        parts.masks.L:SetSize(maskSize, maskSize)
        parts.masks.L:SetPoint("LEFT", parts.L, "LEFT", 0, 0)
        parts.masks.R:ClearAllPoints()
        parts.masks.R:SetSize(maskSize, maskSize)
        parts.masks.R:SetPoint("RIGHT", parts.R, "RIGHT", 0, 0)
    end
end
local function CreateTrueColorParts(frame, key, inset, layer, subLevel)
    local parts, masks = {}, {}
    local canMask = frame.CreateMaskTexture ~= nil
    for i = 1, #TRUE_COLOR_KEYS do
        local partKey = TRUE_COLOR_KEYS[i]
        local texture = PixelLayoutLeaf(frame:CreateTexture(nil, layer, nil, subLevel or 0))
        texture:SetColorTexture(1, 1, 1, 1)
        parts[partKey] = texture
        if canMask and partKey ~= "M" then
            local mask = frame:CreateMaskTexture(nil, layer, nil, subLevel or 0)
            mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            texture:AddMaskTexture(mask)
            masks[partKey] = mask
        end
    end
    parts.masks = canMask and masks or nil
    parts.SetColorTexture, parts.SetVertexColor = SetTrueColor, SetTrueColor
    local function Layout() LayoutTrueColorParts(parts, frame, inset or 0) end
    Layout()
    if frame.HookScript then frame:HookScript("OnSizeChanged", Layout) end
    frame[key] = parts
    return parts
end
local function CreateTrueColorPill(frame, key, inset)
    local edge = CreateTrueColorParts(frame, key .. "Edge", 0, "BACKGROUND", 0)
    local fill = CreateTrueColorParts(frame, key .. "Fill", inset or 1, "ARTWORK", 0)
    return fill, edge
end
W.CreateTrueColorPill = CreateTrueColorPill
local function Input(parent, width, numeric)
    local edit = M.Widgets.PickerInput(parent, width, numeric)
    if numeric and edit.SetTextInsets then edit:SetTextInsets(3, 12, 0, 0) end
    if T.SkinEditBox then T.SkinEditBox(edit) end
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then picker.pendingInput = self end
    end)
    edit:SetScript("OnEscapePressed", function(self)
        picker.pendingInput = nil
        self:ClearFocus()
        if picker then picker:Refresh() end
    end)
    edit:SetScript("OnEnterPressed", function(self)
        if self:_commit() ~= false then self:ClearFocus() end
    end)
    if numeric then
        local function Stepper(glyph, point, offsetY, delta)
            local button = PixelLayoutRegion(CreateFrame("Button", nil, edit))
            button:SetSize(10, 10)
            button:SetPoint(point, -2, offsetY)
            Font(button, "GameFontDisableSmall", glyph, T.colors.dim):SetPoint("CENTER", 0, offsetY)
            button:SetScript("OnClick", function()
                local value = min(255, max(0, (tonumber(edit:GetText()) or 0) + delta))
                edit:SetText(value)
                if type(edit._commit) == "function" then edit:_commit() end
            end)
            return button
        end
        edit.stepUp, edit.stepDown = Stepper("^", "TOPRIGHT", -1, 1), Stepper("v", "BOTTOMRIGHT", 1, -1)
    end
    return edit
end
local function ColorChip(parent, width, height)
    local chip = PixelLayoutLeaf(CreateFrame("Frame", nil, parent))
    chip:SetSize(width, height)
    local fill, edge = CreateTrueColorPill(chip, "_msuf2ColorChip", 1)
    fill:SetColorTexture(1, 1, 1, 1)
    edge:SetColorTexture(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.88)
    function chip:SetColorTexture(r, g, b, a) fill:SetColorTexture(r, g, b, a or 1) end
    function chip:SetActive(active)
        local color = active and (T.colors.coreHot or T.colors.accent) or T.colors.borderSoft
        edge:SetColorTexture(color[1], color[2], color[3], active and 1 or 0.88)
    end
    chip.fill, chip.edge = fill, edge
    return chip
end
local function ColorField(parent, width, height)
    local field = PixelLayoutLeaf(CreateFrame("Frame", nil, parent))
    field:SetSize(width, height)
    local fill, edge
    if T.CreateSuperellipseLayers then
        fill, edge = T.CreateSuperellipseLayers(field, "_msuf2PickerField", 2, "ARTWORK", "BORDER")
    end
    if not (fill and edge) then
        edge = PixelLayoutRegion(field:CreateTexture(nil, "BORDER"))
        edge:SetAllPoints()
        edge:SetColorTexture(1, 1, 1, 1)
        fill = PixelLayoutRegion(field:CreateTexture(nil, "ARTWORK"))
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        fill:SetColorTexture(1, 1, 1, 1)
    end
    local function LowRadius()
        if fill.L then
            fill.L:SetWidth(4)
            fill.R:SetWidth(4)
        end
        if edge.L then
            edge.L:SetWidth(5)
            edge.R:SetWidth(5)
        end
    end
    LowRadius()
    field:HookScript("OnSizeChanged", LowRadius)
    function field:SetColorTexture(r, g, b, a)
        if fill.SetVertexColor then fill:SetVertexColor(r, g, b, a or 1) else fill:SetColorTexture(r, g, b, a or 1) end
    end
    function field:SetActive(active)
        if not edge.SetVertexColor then return end
        local color = active and (T.colors.coreHot or T.colors.accent) or T.colors.borderSoft
        edge:SetVertexColor(color[1], color[2], color[3], active and 1 or (color[4] or 0.88))
    end
    field.fill, field.edge = fill, edge
    return field
end
local function RefreshSwatchVisual(button, hover)
    local edge = button and button.edge
    if not edge then return end
    local selected = button._msuf2PickerSelected == true
    local color = (selected and (T.colors.coreHot or T.colors.accent))
        or (hover and T.colors.accent) or T.colors.borderSoft
    edge:SetColorTexture(color[1], color[2], color[3], selected and 1 or (hover and 0.94 or 0.76))
end
local function CreateCircularSwatchParts(button)
    local edge = PixelLayoutLeaf(button:CreateTexture(nil, "BACKGROUND"))
    edge:SetAllPoints()
    edge:SetColorTexture(1, 1, 1, 1)
    local fill = PixelLayoutLeaf(button:CreateTexture(nil, "ARTWORK"))
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    fill:SetColorTexture(1, 1, 1, 1)
    if button.CreateMaskTexture then
        local edgeMask = button:CreateMaskTexture(nil, "ARTWORK")
        edgeMask:SetAllPoints(edge)
        edgeMask:SetAtlas("CircleMask")
        edge:AddMaskTexture(edgeMask)
        local fillMask = button:CreateMaskTexture(nil, "ARTWORK")
        fillMask:SetAllPoints(fill)
        fillMask:SetAtlas("CircleMask")
        fill:AddMaskTexture(fillMask)
    end
    return fill, edge
end
local function Swatch(parent, size, onClick)
    local button = PixelLayoutLeaf(CreateFrame("Button", nil, parent))
    button:SetSize(size, size)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local fill, edge = CreateCircularSwatchParts(button)
    edge:SetColorTexture(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.76)
    button:HookScript("OnEnter", function(self) RefreshSwatchVisual(self, true) end)
    button:HookScript("OnLeave", function(self) RefreshSwatchVisual(self, false) end)
    button.fill, button.edge = fill, edge
    function button:SetSelected(selected)
        self._msuf2PickerSelected = selected == true
        RefreshSwatchVisual(self, false)
    end
    button:SetScript("OnClick", onClick)
    return button
end
local CLASS_TOKENS = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }
-- `count` 24px swatches that share one click handler; `init` runs on each.
local function SwatchList(parent, count, onClick, init)
    local list = {}
    for i = 1, count do
        list[i] = Swatch(parent, 24, onClick)
        if init then init(list[i], i) end
    end
    return list
end
local function ApplySwatchHex(panel, hex)
    local r, g, b = FromHex(hex)
    if r then panel:Apply(r, g, b) end
end
-- Row-major swatch grid inside the advanced card, `perRow` to a row.
local function PlaceSwatches(list, perRow, top, stepX, stepY)
    for i = 1, #list do
        local slot = i - 1
        list[i]:SetPoint("TOPLEFT", 12 + (slot % perRow) * stepX, -top - floor(slot / perRow) * stepY)
    end
end

local function OpacityDisplay(parent, width)
    local frame = PixelLayoutRegion(CreateFrame("Slider", nil, parent))
    frame:SetSize(width, 20)
    -- Bare CreateFrame sliders start mouse-disabled, so the thumb cannot be
    -- dragged until mouse input is enabled explicitly (same as W.Slider).
    if frame.EnableMouse then frame:EnableMouse(true) end
    frame:SetOrientation("HORIZONTAL")
    frame:SetMinMaxValues(0, 1)
    frame:SetValueStep(0.01)
    if frame.SetObeyStepOnDrag then frame:SetObeyStepOnDrag(true) end
    if T.ApplyBackdrop then T.ApplyBackdrop(frame, T.colors.coreShadow, T.colors.borderSoft) end
    local innerWidth, innerHeight = width - 2, 18
    local atlasInfo = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("colorpicker-checkerboard")
    local checkerScale = 0.75
    local checkerWidth = ((atlasInfo and tonumber(atlasInfo.width)) or 32) * checkerScale
    local checkerHeight = ((atlasInfo and tonumber(atlasInfo.height)) or 32) * checkerScale
    checkerWidth = max(1, checkerWidth)
    local checkerCount = max(1, math.ceil(innerWidth / checkerWidth) + 1)
    local checkerHost = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    checkerHost:SetPoint("TOPLEFT", 1, -1)
    checkerHost:SetSize(innerWidth, innerHeight)
    if checkerHost.SetClipsChildren then checkerHost:SetClipsChildren(true) end
    for i = 1, checkerCount do
        local checker = PixelLayoutRegion(checkerHost:CreateTexture(nil, "BACKGROUND"))
        checker:SetAtlas("colorpicker-checkerboard", true)
        checker:SetSize(checkerWidth, checkerHeight)
        checker:SetPoint("LEFT", checkerHost, "LEFT", (i - 1) * checkerWidth, 0)
    end
    local shade = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    shade:SetPoint("TOPLEFT", 1, -1)
    shade:SetPoint("BOTTOMRIGHT", -1, 1)
    shade:SetColorTexture(1, 1, 1, 1)
    if shade.SetGradient and CreateColor then
        shade:SetGradient("HORIZONTAL", CreateColor(0.02, 0.04, 0.07, 0), CreateColor(0.02, 0.04, 0.07, 0.96))
    else
        shade:SetColorTexture(0.02, 0.04, 0.07, 0.56)
    end
    local thumb = PixelLayoutRegion(frame:CreateTexture(nil, "OVERLAY"))
    thumb:SetSize(6, 24)
    thumb:SetColorTexture(T.colors.text[1], T.colors.text[2], T.colors.text[3], 1)
    PixelLayoutRegion(frame, "SetThumbTexture", thumb)
    frame:SetValue(1)
    frame.checkerHost, frame.shade, frame.thumb = checkerHost, shade, thumb
    return frame
end
local function SetOpacityShown(panel, shown)
    panel.opacityLabel:SetShown(shown)
    panel.opacity:SetShown(shown)
    panel.opacityValue:SetShown(shown)
end
local function OwnerOpacity(owner)
    if not (owner and owner._msuf2ColorHasOpacity == true
        and type(owner._msuf2GetColorOpacity) == "function") then return nil end
    local alpha = owner:_msuf2GetColorOpacity()
    if type(alpha) ~= "number" then return nil end
    return Clamp01(alpha)
end
local function OwnerState(owner)
    if not (owner and type(owner._msuf2CaptureColorState) == "function") then return nil end
    return owner:_msuf2CaptureColorState()
end
-- First edit of a session opens the owner's history entry; every edit marks it touched. A typed command ends the entry while
-- the picker stays open: the next edit opens another one, and Cancel can no longer take all picks back with one entry
-- (historySplit). Without a history there is no token and nothing to open again.
local function BeginOwnerEdit(panel, owner)
    local previous = panel.historyOwner
    if not previous or panel.historyToken and not M.IsHistoryTransactionActive(panel.historyToken) then
        if previous and type(previous._msuf2CommitColorInteraction) == "function" then previous:_msuf2CommitColorInteraction() end
        panel.historyOwner, panel.historySplit = owner, previous ~= nil
        if type(owner._msuf2BeginColorInteraction) == "function" then owner:_msuf2BeginColorInteraction() end
        panel.historyToken = MSUF.History.OpenHistoryTransaction()
    end
    panel.touched[owner] = true
end
local function ApplyOwner(owner, r, g, b, alpha, preclamped)
    if not owner then return end
    if not preclamped then
        r, g, b = Clamp01(r), Clamp01(g), Clamp01(b)
        if alpha ~= nil then alpha = Clamp01(alpha) end
    end
    owner:SetRGB(r, g, b)
    if type(owner._msuf2OnColorChanged) == "function" then owner._msuf2OnColorChanged(r, g, b, alpha) end
end

local function PickerMenuScale()
    local menu = M.frame
    if menu and menu.GetScale then
        local scale = tonumber(menu:GetScale())
        if scale and scale > 0 then return scale * PICKER_REFERENCE_SCALE end
    end
    local general = M.GetGeneralDB and M.GetGeneralDB()
    if type(general) == "table" then
        local scale = tonumber(M.GetEffectiveMenuScale(general.slashMenuScale))
        if scale and scale > 0 then return scale * PICKER_REFERENCE_SCALE end
    end
    return PICKER_REFERENCE_SCALE
end

-- The picker singleton is assembled by Picker.Ensure from one stage builder per
-- region (title bar, target selector, preview fields, wheel card, advanced card,
-- action bar) followed by the panel method groups they wire. Every stage runs
-- once, in the order the regions used to be created inline.
local Picker = {}
function Picker.BuildTitleBar(panel)
    local close
    if M.CreateWindowControlButton then
        close = M.CreateWindowControlButton(panel, "close")
        close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -8)
        close:SetScript("OnClick", function() panel:Finish(true) end)
        panel.closeButton, panel.close = close, close
        if M.AddTooltip then
            M.AddTooltip(close, "Close", "Cancel changes and close the MSUF Color Picker.", { hook = true })
        end
        if M.RefreshWindowControls then M.RefreshWindowControls(panel) end
    else
        close = T.CloseButton and T.CloseButton(panel)
        if close then
            close:SetPoint("TOPRIGHT", -10, -10)
            close:SetScript("OnClick", function() panel:Finish(true) end)
            panel.closeButton, panel.close = close, close
        end
    end

    local drag = PixelLayoutRegion(CreateFrame("Button", nil, panel), true)
    drag:SetPoint("TOPLEFT", 1, -1)
    drag:SetPoint("TOPRIGHT", -1, -1)
    drag:SetHeight(44)
    drag:RegisterForDrag("LeftButton")
    drag:RegisterForClicks("LeftButtonUp")
    drag:SetScript("OnDragStart", function()
        panel:SetContextListShown(false)
        panel:StartMoving()
    end)
    drag:SetScript("OnDragStop", function()
        panel:StopMovingOrSizing()
        panel:SavePosition()
    end)
    drag:SetScript("OnDoubleClick", function() panel:ResetPosition() end)
    if M.AddTooltip then M.AddTooltip(drag, "Move color picker", "Drag to move. Double-click to center it again.") end

    local info = T.Button(panel, "i", 18, 18, { noSearch = true })
    info._msuf2SkipHistoryCheckpoint = true
    if T.CenterButtonLabel then T.CenterButtonLabel(info) end
    if close then
        info:SetPoint("RIGHT", close, "LEFT", -6, 0)
    else
        info:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -38, -11)
    end
    info:RegisterForClicks("LeftButtonUp")
    info:SetScript("OnClick", function(self)
        self._msuf2PickerInfoPinned = not self._msuf2PickerInfoPinned
        if self._msuf2PickerInfoPinned then ShowPickerInfo(self) else HidePickerInfo(self) end
    end)
    info:HookScript("OnEnter", function(self) ShowPickerInfo(self) end)
    info:HookScript("OnLeave", function(self)
        if not self._msuf2PickerInfoPinned and PickerInfoOwnsTooltip(self) then GameTooltip:Hide() end
    end)
    panel.infoButton = info
    RaisePickerInfo(panel)

    local title = Font(panel, "GameFontNormalLarge", "MSUF Color Picker", T.colors.title or T.colors.text)
    title:SetPoint("TOPLEFT", PICKER_PAD, -10)
    title:SetPoint("RIGHT", info, "LEFT", -8, 0)
    title:SetJustifyH("LEFT")
    if title.SetWordWrap then title:SetWordWrap(false) end
    if title.SetNonSpaceWrap then title:SetNonSpaceWrap(false) end
    panel.title = title
    local moveHint = Font(panel, "GameFontDisableSmall", "drag to move", T.colors.dim)
    moveHint:SetPoint("TOPRIGHT", close or panel,
        close and "TOPLEFT" or "TOPRIGHT", close and -10 or -16, close and -1 or -16)
    moveHint:Hide()
end

function Picker.BuildTargetSelector(panel)
    local selector = T.Button(panel, "", SIMPLE_WIDTH - PICKER_PAD * 2, 32)
    selector._msuf2SkipHistoryCheckpoint = true
    selector._msuf2ControlKind = "dropdown"
    selector:SetPoint("TOPLEFT", PICKER_PAD, -46)
    local editingLabel = Font(selector, "GameFontHighlightSmall", "Editing", T.colors.text)
    editingLabel:SetPoint("LEFT", 12, 0)
    local separator = PixelLayoutRegion(selector:CreateTexture(nil, "ARTWORK"))
    separator:SetColorTexture(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.72)
    separator:SetPoint("LEFT", editingLabel, "RIGHT", 10, 0)
    separator:SetSize(1, 18)
    local selectorColor = ColorChip(selector, 14, 14)
    selectorColor:SetPoint("LEFT", separator, "RIGHT", 9, 0)
    local selectorLabel = selector._msuf2Label
    T.ApplyMenuFont(selectorLabel, 0, "control")
    selectorLabel:ClearAllPoints()
    selectorLabel:SetPoint("LEFT", selectorColor, "RIGHT", 10, 0)
    selectorLabel:SetPoint("RIGHT", -28, 0)
    selectorLabel:SetJustifyH("LEFT")
    selectorLabel:SetWordWrap(false)
    local selectorArrow = PixelLayoutRegion(selector:CreateTexture(nil, "OVERLAY"))
    selectorArrow:SetTexture(T.media.dropdownChevron)
    selectorArrow:SetPoint("RIGHT", selector, "RIGHT", -10, 0)
    selectorArrow:SetSize(12, 12)
    selectorArrow:SetVertexColor(T.colors.muted[1], T.colors.muted[2], T.colors.muted[3], 0.95)
    selector.color, selector.label, selector.arrow = selectorColor, selectorLabel, selectorArrow
    selector.editingLabel, selector.separator = editingLabel, separator
    selector:SetScript("OnClick", function() panel:SetContextListShown(true) end)
    panel.selector = selector
end

function Picker.BuildPreviewFields(panel)
    local original = ColorField(panel, 144, 22)
    original:SetPoint("TOPLEFT", PICKER_PAD, -101)
    local current = ColorField(panel, 144, 22)
    current:SetPoint("TOPRIGHT", -PICKER_PAD, -101)
    original:SetActive(false)
    current:SetActive(true)
    panel.original, panel.current = original, current
    FontAt(panel, "GameFontDisableSmall", "Original", T.colors.dim, "BOTTOMLEFT", original, "TOPLEFT", 0, 2)
    FontAt(panel, "GameFontDisableSmall", "Current", T.colors.dim, "BOTTOMLEFT", current, "TOPLEFT", 0, 2)
end

-- A button click can clear focus before OnClick. Keep the typed value until
-- the explicit action, so Cancel and a profile change never submit an edit.
local function CommitInput(panel, useLocalTint)
    local input = panel.pendingInput
    if not input then return true end
    if input:_commit(useLocalTint) == false then return false end
    input:ClearFocus()
    return panel.owner ~= nil
end
local function HexCommitter(panel)
    return function(self, useLocalTint)
        local r, g, b = FromHex(self:GetText())
        if not r then
            self:SetFocus()
            self:HighlightText()
            M.ShowStatusFeedback(Tr("HEX color") .. "  #RRGGBB", "warning", 2)
            return false
        end
        panel:Apply(r, g, b, nil, useLocalTint)
    end
end

function Picker.BuildWheelCard(panel)
    local wheelCard = SurfaceCard(panel, PICKER_PAD, -133, SIMPLE_WIDTH - PICKER_PAD * 2, 138)
    FontAt(wheelCard, "GameFontNormalSmall", "Color & Brightness", T.colors.text, "TOPLEFT", 10, -8)

    -- Use Blizzard's native ColorSelect engine. This is the same wheel/value
    -- interaction as ColorPickerFrame, embedded in the MSUF surface so the
    -- target selector, live preview and palettes remain one compact workflow.
    local colorSelect = PixelLayoutRegion(CreateFrame("ColorSelect", nil, wheelCard))
    -- Blizzard declares its own ColorSelect with enableMouse="true"; the native
    -- wheel/value dragging is frame mouse input, so without this the wheel and
    -- the brightness bar render correctly but never respond to clicks.
    colorSelect:EnableMouse(true)
    colorSelect:SetPoint("TOPLEFT", 80, -27)
    colorSelect:SetSize(150, 112)
    local wheel = PixelLayoutRegion(colorSelect:CreateTexture(nil, "ARTWORK"))
    wheel:SetPoint("TOPLEFT", 0, -4)
    wheel:SetSize(102, 102)
    colorSelect:SetColorWheelTexture(wheel)
    colorSelect:SetColorWheelThumbTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
    local wheelThumb = colorSelect:GetColorWheelThumbTexture()
    wheelThumb:SetSize(10, 10)
    wheelThumb:SetTexCoord(0, 0.15625, 0, 0.625)
    local value = PixelLayoutRegion(colorSelect:CreateTexture(nil, "ARTWORK"))
    value:SetPoint("LEFT", wheel, "RIGHT", 10, 0)
    value:SetSize(25, 102)
    colorSelect:SetColorValueTexture(value)
    colorSelect:SetColorValueThumbTexture("Interface\\Buttons\\UI-ColorPicker-Buttons")
    -- The engine moves this thumb along the brightness bar, so the thumb itself
    -- is the visible handle. A menu backdrop (tooltip edge or rounded skin)
    -- cannot draw at handle height, which left the bar without a slider.
    local valueThumb = colorSelect:GetColorValueThumbTexture()
    valueThumb:SetDrawLayer("OVERLAY", 2)
    valueThumb:SetColorTexture(T.colors.text[1], T.colors.text[2], T.colors.text[3], 1)
    valueThumb:SetSize(VALUE_HANDLE_WIDTH, VALUE_HANDLE_HEIGHT)
    local valueHandle = PixelLayoutRegion(colorSelect:CreateTexture(nil, "OVERLAY", nil, 1))
    valueHandle:SetPoint("TOPLEFT", valueThumb, "TOPLEFT", -1, 1)
    valueHandle:SetPoint("BOTTOMRIGHT", valueThumb, "BOTTOMRIGHT", 1, -1)
    valueHandle:SetColorTexture(T.colors.coreShadow[1], T.colors.coreShadow[2], T.colors.coreShadow[3], 1)
    local valueUp = FontAt(colorSelect, "GameFontHighlightSmall", "^", T.colors.dim, "BOTTOM", value, "TOP", 0, 3)
    local valueDown = FontAt(colorSelect, "GameFontHighlightSmall", "v", T.colors.dim, "TOP", value, "BOTTOM", 0, -3)
    colorSelect:SetScript("OnColorSelect", function(_, r, g, b)
        if not panel._syncingColorSelect then panel:Apply(r, g, b, true) end
    end)
    panel.colorSelect, panel.wheelCard = colorSelect, wheelCard
    panel.colorWheel, panel.colorValue = wheel, value
    panel.colorWheelThumb, panel.colorValueThumb = wheelThumb, valueThumb
    panel.colorValueHandle, panel.colorValueUp, panel.colorValueDown = valueHandle, valueUp, valueDown

    local opacityLabel = Font(wheelCard, "GameFontNormalSmall", "Opacity", T.colors.muted)
    -- A unit-bound opacity names its frame; a long translation truncates instead of wrapping.
    opacityLabel:SetWidth(LEFT_CARD_WIDTH - 24)
    opacityLabel:SetJustifyH("LEFT")
    if opacityLabel.SetWordWrap then opacityLabel:SetWordWrap(false) end
    local opacity = OpacityDisplay(wheelCard, 160)
    local opacityValue = Font(wheelCard, "GameFontHighlightSmall", "100%", T.colors.text)
    opacityLabel:Hide()
    opacity:Hide()
    opacityValue:Hide()
    panel.opacityLabel, panel.opacity, panel.opacityValue = opacityLabel, opacity, opacityValue
    opacity:SetScript("OnValueChanged", function(_, value)
        if not panel._syncingOpacity then panel:ApplyOpacity(value) end
    end)
    if M.AddTooltip then
        M.AddTooltip(opacity, function() return panel.owner and panel.owner._msuf2ColorOpacityTitle or "Opacity" end,
            function() return panel.owner and panel.owner._msuf2ColorOpacityNote or "Adjusts the alpha channel of this color." end)
    end

    local CommitHex = HexCommitter(panel)

    local compactHexTitle = Font(wheelCard, "GameFontNormalSmall", "HEX", T.colors.muted)
    local compactHex = Input(wheelCard, 64, false)
    panel.compactHexTitle, panel.compactHex = compactHexTitle, compactHex
    compactHex:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    compactHex:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    compactHex._commit = CommitHex
    if M.AddTooltip then M.AddTooltip(compactHex, "HEX color", "Type a new value, then press Enter.") end
end

function Picker.BuildAdvancedCard(panel)
    local advancedCard = SurfaceCard(panel, PICKER_PAD + LEFT_CARD_WIDTH + PICKER_GAP, -133,
        ADVANCED_WIDTH - PICKER_PAD * 2 - LEFT_CARD_WIDTH - PICKER_GAP, 227)
    advancedCard:Hide()
    panel.advancedCard = advancedCard
    panel.paletteLookups = { quick = {}, class = {}, recent = {}, saved = {} }
    panel._advancedBuilt = false
end

function Picker.EnsureAdvancedCard(panel)
    if panel._advancedBuilt then return end
    panel._advancedBuilt = true
    local advancedCard = panel.advancedCard

    panel.paletteTitle = FontAt(advancedCard, "GameFontNormalSmall", "Palette", T.colors.text, "TOPLEFT", 12, -10)
    panel.paletteTabs = {}
    local tabSpecs = { { "quick", "Quick" }, { "class", "Class" }, { "recent", "Recent" }, { "saved", "Saved" } }
    local widths, total = {}, 0
    for i, spec in ipairs(tabSpecs) do
        widths[i] = T.MeasureTabWidth(M.Tr(spec[2]))
        total = total + widths[i]
    end
    local room = advancedCard:GetWidth() - 24
    local gap = total + 24 <= room and 8 or 3
    for i, spec in ipairs(tabSpecs) do
        local tab = T.StyleTabButton(T.Button(advancedCard, spec[2], widths[i], 24))
        if i == 1 then tab:SetPoint("TOPLEFT", 12, -35)
        else tab:SetPoint("LEFT", panel.paletteTabs[i - 1], "RIGHT", gap, 0) end
        tab._msuf2Value = spec[1]
        tab._msuf2SkipHistoryCheckpoint = true
        tab._msuf2PaletteKey = spec[1]
        tab:SetScript("OnClick", function(self) panel:SetPaletteTab(self._msuf2PaletteKey) end)
        panel.paletteTabs[i] = tab
    end
    FitButtonRow(panel.paletteTabs, widths, room - gap * 3, 5)

    W.AttachSelectionMotion(advancedCard, panel.paletteTabs, false, "color-picker.palette")

    panel.spectrum = {}
    local tones = { { 0.96, 1.00 }, { 0.78, 0.90 }, { 0.56, 0.70 }, { 0.28, 0.56 } }
    for row = 1, 4 do
        for col = 1, 10 do
            local r, g, b = HSV((col - 1) / 10, tones[row][1], tones[row][2])
            local swatch = Swatch(advancedCard, 24, function(self) panel:Apply(self.r, self.g, self.b) end)
            swatch.r, swatch.g, swatch.b, swatch.toneRow = r, g, b, row
            swatch.fill:SetColorTexture(r, g, b, 1)
            panel.spectrum[#panel.spectrum + 1] = swatch
            panel.paletteLookups.quick[ToHex(r, g, b)] = swatch
        end
    end

    panel.rgbTitle = Font(advancedCard, "GameFontNormalSmall", "RGB", T.colors.muted)
    panel.rgb, panel.rgbLabels = {}, {}
    local function Channel(index, current)
        local edit = panel.rgb[index]
        local value = tonumber(edit:GetText())
        local byte = Byte(current)
        if not value or value < 0 or value > 255 then
            value = value and min(255, max(0, value)) or byte
            edit:SetText(value)
        end
        return value == byte and current or value / 255
    end
    local function CommitRGB(_, useLocalTint)
        if not panel.owner then return end
        local r, g, b = panel.owner:GetRGB()
        panel:Apply(Channel(1, r), Channel(2, g), Channel(3, b), nil, useLocalTint)
    end
    for i, channel in ipairs({ "R", "G", "B" }) do
        local input = Input(advancedCard, 40, true)
        panel.rgbLabels[i] = Font(advancedCard, "GameFontDisableSmall", channel, T.colors.dim)
        input._commit = CommitRGB
        panel.rgb[i] = input
    end
    panel.hexTitle = Font(advancedCard, "GameFontNormalSmall", "HEX", T.colors.muted)
    local hex = Input(advancedCard, 64, false)
    panel.hex = hex
    hex._commit = panel.compactHex._commit
    local function FlatButton(text, kind, opts)
        local button = T.Button(advancedCard, text, 54, 22, opts)
        button._msuf2Label:SetJustifyH("CENTER")
        button._msuf2Label:SetWordWrap(false)
        AddFlatButtonIcon(button, kind)
        return button
    end
    local copy = FlatButton("Copy", "copy")
    panel.copy = copy
    copy:SetScript("OnClick", function()
        if not panel.owner or not CommitInput(panel) then return end
        hex:SetFocus()
        hex:HighlightText()
        if M.ShowStatusFeedback then M.ShowStatusFeedback("Press Ctrl+C to copy the HEX color.", "info", 2) end
    end)
    local save = FlatButton("Save", "save", { history = true })
    panel.save = save
    save:SetScript("OnClick", function()
        if not panel.owner or not CommitInput(panel) then return end
        local store = Store(true)
        if not store then return end
        local r, g, b = panel.owner:GetRGB()
        local value = ToHex(r, g, b)
        for i = 1, #store.saved do
            if store.saved[i] == value then
                if M.ShowStatusFeedback then M.ShowStatusFeedback("Color is already saved.", "info", 1.8) end
                panel:SetPaletteTab("saved")
                return
            end
        end
        if #store.saved >= 27 then
            if M.ShowStatusFeedback then M.ShowStatusFeedback("Saved colors full (27 max). Right-click a saved color to remove it.", "warning", 2.5) end
            panel:SetPaletteTab("saved")
            return
        end
        store.saved[#store.saved + 1] = value
        panel:SetPaletteTab("saved")
        if M.ShowStatusFeedback then M.ShowStatusFeedback("Color saved.", "ok", 1.5) end
    end)
    panel.flatButtons = { copy, save }

    panel.recent = SwatchList(advancedCard, 9, function(self) ApplySwatchHex(panel, self.hex) end)
    panel.savedHint = Font(advancedCard, "GameFontDisableSmall", "Right-click to remove", T.colors.dim)
    panel.savedHint:SetJustifyH("RIGHT")
    panel.savedHint:SetWordWrap(false)
    panel.saved = SwatchList(advancedCard, 27, function(self, button)
        local store = Store()
        if button == "RightButton" and store and type(store.saved) == "table" then
            table.remove(store.saved, self.index)
            panel:RefreshPalettes()
            return
        end
        ApplySwatchHex(panel, self.hex)
    end, function(swatch, i) swatch.index = i end)
    -- Tooltips show the client's class name; the swatch keeps the token.
    local classNames = LOCALIZED_CLASS_NAMES_MALE or {}
    panel.classes = SwatchList(advancedCard, #CLASS_TOKENS, function(self)
        local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[self.token]
        if color then panel:Apply(color.r, color.g, color.b) end
    end, function(swatch, i)
        local token = CLASS_TOKENS[i]
        swatch.token = token
        if M.AddTooltip then M.AddTooltip(swatch, classNames[token] or token, Tr("Apply this class color."), { hook = true }) end
    end)

    local emptyHint = Font(advancedCard, "GameFontDisableSmall", "No colors here yet.", T.colors.dim)
    emptyHint:SetJustifyH("CENTER")
    panel.emptyHint = emptyHint
end

function Picker.BuildActionBar(panel)
    local actionBar = T.Panel(panel, nil, T.colors.glassStatus or T.colors.header, T.colors.borderSoft)
    actionBar:SetPoint("BOTTOMLEFT", PICKER_PAD, 8)
    actionBar:SetPoint("BOTTOMRIGHT", -PICKER_PAD, 8)
    actionBar:SetHeight(42)
    if T.ApplySurface then T.ApplySurface(actionBar, "status") end
    panel.actionBar = actionBar
    local function ActionButton(text, width)
        local button = T.Button(actionBar, text, width, 26)
        local label = button._msuf2Label
        label:ClearAllPoints()
        label:SetPoint("LEFT", 6, 0)
        label:SetPoint("RIGHT", -6, 0)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
        return button
    end
    local more = ActionButton("Advanced", 110)
    panel.more = more
    more._msuf2SkipHistoryCheckpoint = true
    more:SetScript("OnClick", function() if CommitInput(panel) then panel:SetAdvanced(not panel.advanced) end end)
    if M.AddTooltip then
        M.AddTooltip(more, "Advanced color tools", "Opacity, quick colors, precise RGB and HEX values, recent colors, saved colors, and class colors.",
            { hook = true })
    end
    panel.cancel = ActionButton("Cancel", 98)
    panel.cancel:SetScript("OnClick", function() panel:Finish(true) end)
    local done = ActionButton("Apply Color", 94)
    panel.done = done
    if T.ApplyButtonRole then T.ApplyButtonRole(done, "primary") end
    done:SetScript("OnClick", function() if CommitInput(panel) then panel:Finish(false) end end)
    panel.actionButtons = { more, panel.cancel, done }
end

-- Replaces every anchor of `frame` with a single one.
local function Anchor(frame, ...)
    frame:ClearAllPoints()
    frame:SetPoint(...)
end

function Picker.DefinePositioning(panel, parent)
    function panel:SavePosition()
        local store = Store(true)
        if not store then return end
        local cx, cy = self:GetCenter()
        local px, py = parent:GetCenter()
        local scale = self:GetScale()
        -- A frame answers in its own units: the parent's center needs the panel's scale first.
        if cx and cy and px and py then store.x, store.y = floor(cx - px / scale + 0.5), floor(cy - py / scale + 0.5) end
    end
    function panel:ResetPosition()
        local store = Store()
        if store then
            store.x, store.y = nil, nil
        end
        Anchor(self, "CENTER", parent, "CENTER", 0, 0)
    end
    function panel:RestorePosition()
        local store = Store() or {}
        Anchor(self, "CENTER", parent, "CENTER", tonumber(store.x) or 0, tonumber(store.y) or 0)
    end
    function panel:ClampPosition()
        local cx, cy = self:GetCenter()
        local px, py = parent:GetCenter()
        local parentWidth, parentHeight = parent:GetWidth(), parent:GetHeight()
        if not (cx and cy and px and py and parentWidth and parentHeight) then return end
        local scale = self:GetScale()
        px, py, parentWidth, parentHeight = px / scale, py / scale, parentWidth / scale, parentHeight / scale
        local margin = 12
        local limitX = max(0, (parentWidth - self:GetWidth()) * 0.5 - margin)
        local limitY = max(0, (parentHeight - self:GetHeight()) * 0.5 - margin)
        local currentX, currentY = cx - px, cy - py
        local x = min(limitX, max(-limitX, currentX))
        local y = min(limitY, max(-limitY, currentY))
        if abs(x - currentX) < 0.01 and abs(y - currentY) < 0.01 then return end
        Anchor(self, "CENTER", parent, "CENTER", x, y)
        local store = Store()
        if store and (store.x or store.y) then store.x, store.y = floor(x + 0.5), floor(y + 0.5) end
    end
end

function Picker.DefineContextList(panel)
    function panel:SetContextListShown(shown)
        if shown ~= true then
            if W.CloseDropdown then W.CloseDropdown({ immediate = true }) end
            return
        end
        -- Submit the old target before reading its swatch or handing off to another color.
        if not CommitInput(self) then return end
        local values = self._ownerDropdownValues or {}
        self._ownerDropdownValues = values
        local owners = self.owners or {}
        for i = 1, #owners do
            local owner = owners[i]
            local item = values[i] or {}
            local color = item.color or {}
            local r, g, b = owner:GetRGB()
            color[1], color[2], color[3], color[4] = r, g, b, 1
            item.value = owner
            item.disabled = not W.CanEditContextColor(owner)
            item.text, item.translate = OwnerLabel(owner), false
            item.color = color
            values[i] = item
        end
        for i = #owners + 1, #values do values[i] = nil end
        if #values == 0 then return end
        W.OpenDropdown(self.selector, values, self.owner, function(owner) self:SetOwner(owner) end)
    end

    panel.colorMode = T.Button(panel, "", 306, 24)
    M.EditorShellPanels.SwitchButton(panel.colorMode)
    panel.colorMode:SetPoint("TOPLEFT", PICKER_PAD, -132)
    panel.colorMode._msuf2SkipHistoryCheckpoint = true
    panel.colorMode:SetScript("OnClick", function()
        local owner = panel.owner
        if not panel:IsCurrentProfile() then
            panel:Finish(false)
            return
        end
        if not W.CanEditContextColor(owner) or type(owner._msuf2SetColorMode) ~= "function" then return end
        if M.BlockCombatAction and M.BlockCombatAction() then return end
        local nextMode = not owner._msuf2GetColorMode()
        if panel.pendingInput then
            -- An explicitly entered tint wins over the previous local one even if it matches the inherited RGB.
            if not CommitInput(panel, not nextMode) or panel.owner ~= owner then return end
            -- Entering a local color can itself turn off inheritance.
            if owner._msuf2GetColorMode() == nextMode then return end
        end
        BeginOwnerEdit(panel, owner)
        owner._msuf2SetColorMode(nextMode)
        panel:NotifyLiveChange(owner)
        panel:Refresh()
    end)
end

function Picker.DefineLayout(panel)
    function panel:Layout()
        local advanced = self.advanced == true
        local hasMode = self.owner and type(self.owner._msuf2GetColorMode) == "function" or false
        local hasOpacity = self.owner and self.owner._msuf2ColorHasOpacity == true or false
        self.colorMode:SetShown(hasMode)
        if self._layoutAdvanced == advanced and self._layoutMode == hasMode and self._layoutOpacity == hasOpacity then
            self:ClampPosition()
            return
        end
        self._layoutAdvanced = advanced
        self._layoutMode = hasMode
        self._layoutOpacity = hasOpacity
        local modeHeight = hasMode and 28 or 0
        local compactOpacityH = (not advanced and hasOpacity) and 54 or 0
        local width = advanced and ADVANCED_WIDTH or SIMPLE_WIDTH
        local height = advanced and ADVANCED_HEIGHT or (SIMPLE_HEIGHT + compactOpacityH)
        local previewWidth = (width - PICKER_PAD * 2 - PICKER_GAP) * 0.5
        local selectorWidth = width - PICKER_PAD * 2
        self:SetSize(width, height + modeHeight)
        self.selector:SetWidth(selectorWidth)
        self.colorMode:SetWidth(selectorWidth)
        self.original:SetWidth(previewWidth)
        self.current:SetWidth(previewWidth)

        Anchor(self.wheelCard, "TOPLEFT", PICKER_PAD, -133 - modeHeight)
        Anchor(self.advancedCard, "TOPLEFT", PICKER_PAD + LEFT_CARD_WIDTH + PICKER_GAP, -133 - modeHeight)
        self.wheelCard:SetSize(advanced and LEFT_CARD_WIDTH or selectorWidth, advanced and 227 or (138 + compactOpacityH))
        local wheelSize = advanced and 126 or 102
        Anchor(self.colorSelect, "TOPLEFT", advanced and 28 or 80, advanced and -30 or -27)
        self.colorSelect:SetSize(advanced and 170 or 150, wheelSize + 10)
        self.colorWheel:SetSize(wheelSize, wheelSize)
        Anchor(self.colorValue, "LEFT", self.colorWheel, "RIGHT", 10, 0)
        self.colorValue:SetSize(25, wheelSize)
        self.colorValueThumb:SetSize(VALUE_HANDLE_WIDTH, VALUE_HANDLE_HEIGHT)
        self.advancedCard:SetShown(advanced)
        Anchor(self.compactHex, "TOPRIGHT", self.wheelCard, "TOPRIGHT", -6, -55)
        Anchor(self.compactHexTitle, "BOTTOMLEFT", self.compactHex, "TOPLEFT", 0, 3)
        self.compactHexTitle:SetShown(not advanced)
        self.compactHex:SetShown(not advanced)
        Anchor(self.opacityLabel, "TOPLEFT", self.wheelCard, "TOPLEFT", 12, advanced and -171 or -142)
        Anchor(self.opacity, "TOPLEFT", self.wheelCard, "TOPLEFT", 12, advanced and -190 or -160)
        Anchor(self.opacityValue, "LEFT", self.opacity, "RIGHT", 8, 0)
        if advanced then Picker.EnsureAdvancedCard(self) end
        if self._advancedBuilt and not self._advancedChildLayout then
            self._advancedChildLayout = true
            PlaceSwatches(self.spectrum, 10, 67, 33, 28)
            PlaceSwatches(self.classes, 8, 69, 40, 32)
            PlaceSwatches(self.recent, #self.recent, 69, 36, 0)
            PlaceSwatches(self.saved, 9, 69, 36, 32)
            self.emptyHint:SetPoint("TOPLEFT", 12, -90)
            self.emptyHint:SetWidth(328)
            self.savedHint:SetPoint("TOPLEFT", 12, -161)
            self.savedHint:SetPoint("TOPRIGHT", -12, -161)
            local inputY = -193
            self.rgbTitle:Hide()
            for i = 1, 3 do
                self.rgb[i]:SetPoint("TOPLEFT", 12 + (i - 1) * 44, inputY)
                self.rgbLabels[i]:SetPoint("BOTTOMLEFT", self.rgb[i], "TOPLEFT", 0, 3)
            end
            self.hex:SetPoint("TOPLEFT", 144, inputY)
            self.hexTitle:SetPoint("BOTTOMLEFT", self.hex, "TOPLEFT", 0, 3)
            self.copy:SetPoint("LEFT", self.hex, "RIGHT", 6, 0)
            self.save:SetPoint("LEFT", self.copy, "RIGHT", 6, 0)
        end
        SetOpacityShown(self, hasOpacity)
        if self._advancedBuilt then
            for i = 1, 3 do
                self.rgb[i]:SetShown(advanced)
                self.rgbLabels[i]:SetShown(advanced)
            end
            self.hexTitle:SetShown(advanced)
            self.hex:SetShown(advanced)
            self.copy:SetShown(advanced)
            self.save:SetShown(advanced)
            FitFlatButtons(self.flatButtons, 120)
        end
        self.more:SetText(Tr(advanced and "Less options" or "More options"), true)
        FitButtonRow(self.actionButtons, advanced and ADVANCED_ACTION_WIDTHS or SIMPLE_ACTION_WIDTHS,
            selectorWidth - ACTION_SIDE_PAD * 2 - ACTION_GAP * 2, 12)
        Anchor(self.more, "LEFT", ACTION_SIDE_PAD, 0)
        Anchor(self.done, "RIGHT", -ACTION_SIDE_PAD, 0)
        Anchor(self.cancel, "RIGHT", self.done, "LEFT", -ACTION_GAP, 0)
        self:ClampPosition()
    end

    function panel:SetAdvanced(advanced)
        self.advanced = advanced == true
        self._msuf2WindowState = self.advanced and "maximized" or "windowed"
        self:SetContextListShown(false)
        if self.advanced then
            Picker.EnsureAdvancedCard(self)
            self._readoutR = nil
            self:RefreshColorReadout(false)
        end
        if self.advanced and self._palettesDirty then self:RefreshPalettes() else self:RefreshSelectedSwatch() end
        self:Layout()
        if M.RefreshWindowControls then M.RefreshWindowControls(self) end
    end
    function panel:SetPaletteTab(key)
        if key ~= "quick" and key ~= "class" and key ~= "recent" and key ~= "saved" then key = "quick" end
        self.paletteTab = key
        self:RefreshPalettes()
    end
end
function Picker.DefinePaletteRefresh(panel)
    function panel:RefreshSelectedSwatch(r, g, b, hexValue)
        if not self._advancedBuilt then return end
        if not r and self.owner then r, g, b = self.owner:GetRGB() end
        local lookup = self.paletteLookups and self.paletteLookups[self.paletteTab or "quick"]
        local nextSwatch = r and lookup and lookup[hexValue or ToHex(r, g, b)] or nil
        if nextSwatch == self._selectedSwatch then return end
        if self._selectedSwatch and self._selectedSwatch.SetSelected then self._selectedSwatch:SetSelected(false) end
        self._selectedSwatch = nextSwatch
        if nextSwatch and nextSwatch.SetSelected then nextSwatch:SetSelected(true) end
    end
    function panel:RefreshPalettes()
        if not self._advancedBuilt then Picker.EnsureAdvancedCard(self) end
        local store = Store() or {}
        local recent = type(store.recent) == "table" and store.recent or {}
        local saved = type(store.saved) == "table" and store.saved or {}
        local tab = self.paletteTab or "quick"
        local lookups = self.paletteLookups
        local function ClearLookup(lookup) for key in pairs(lookup) do lookup[key] = nil end end
        ClearLookup(lookups.class)
        ClearLookup(lookups.recent)
        ClearLookup(lookups.saved)
        local function Fill(buttons, values, visible, lookup)
            for i = 1, #buttons do
                local button, value = buttons[i], values and values[i]
                button.hex = value
                button:SetShown(visible and value ~= nil)
                if value then
                    local vr, vg, vb = FromHex(value)
                    button.fill:SetColorTexture(vr or 1, vg or 1, vb or 1, 1)
                    lookup[value] = button
                end
            end
        end
        for i = 1, #self.spectrum do self.spectrum[i]:SetShown(tab == "quick") end
        for i = 1, #self.classes do
            local button = self.classes[i]
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[button.token]
            button.fill:SetColorTexture(color and color.r or 1, color and color.g or 1, color and color.b or 1, 1)
            button:SetShown(tab == "class")
            if color then lookups.class[ToHex(color.r, color.g, color.b)] = button end
        end
        Fill(self.recent, recent, tab == "recent", lookups.recent)
        Fill(self.saved, saved, tab == "saved", lookups.saved)
        self.savedHint:SetShown(tab == "saved" and #saved > 0)
        local empty = (tab == "recent" and #recent == 0) or (tab == "saved" and #saved == 0)
        self.emptyHint:SetShown(empty)
        for i = 1, #self.paletteTabs do
            local button = self.paletteTabs[i]
            if button.SetActive then button:SetActive(button._msuf2PaletteKey == tab) end
        end
        self._palettesDirty = nil
        self:RefreshSelectedSwatch()
    end
end
function Picker.DefineReadout(panel)
    -- Choosing a tint can turn off inheritance. Only re-label the button
    -- when the mode changes, not on each color wheel tick.
    function panel:RefreshColorMode()
        local owner = self.owner
        local active = owner._msuf2GetColorMode()
        if self._modeKey == owner._msuf2ColorModeLabel and self._modeActive == active then return end
        self._modeKey, self._modeActive = owner._msuf2ColorModeLabel, active
        self.colorMode:SetText(Tr(self._modeKey), true)
        self.colorMode.presence:SetChecked(active)
        M.EditorShellPanels.PaintListSwitch(self.colorMode.presence, active, true)
    end
    function panel:RefreshColorReadout(syncColorSelect, r, g, b)
        if not self.owner then return end
        if not r then r, g, b = self.owner:GetRGB() end
        self.current:SetColorTexture(r, g, b, 1)
        self.selector.color:SetColorTexture(r, g, b, 1)
        local byteR, byteG, byteB = Byte01(r), Byte01(g), Byte01(b)
        if byteR ~= self._readoutR or byteG ~= self._readoutG or byteB ~= self._readoutB then
            self._readoutR, self._readoutG, self._readoutB = byteR, byteG, byteB
            local hexValue = string.format("#%02X%02X%02X", byteR, byteG, byteB)
            self._readoutHex = hexValue
            self.compactHex:SetText(hexValue)
            if self._advancedBuilt then
                self.hex:SetText(hexValue)
                self.rgb[1]:SetText(byteR)
                self.rgb[2]:SetText(byteG)
                self.rgb[3]:SetText(byteB)
                self:RefreshSelectedSwatch(r, g, b, hexValue)
            end
        end
        if syncColorSelect and self.colorSelect then
            self._syncingColorSelect = true
            self.colorSelect:SetColorRGB(r, g, b)
            self._syncingColorSelect = nil
        end
    end
    function panel:RefreshOpacity(alpha)
        -- No stored opacity stays nil: Clamp01(nil) would show a dead 0% row.
        if alpha == nil then alpha = OwnerOpacity(self.owner) else alpha = Clamp01(alpha) end
        local hasOpacity = type(alpha) == "number"
        if hasOpacity then
            self._syncingOpacity = true
            self.opacity:SetValue(alpha)
            self._syncingOpacity = nil
            self.opacityValue:SetText(string.format("%d%%", floor(alpha * 100 + 0.5)))
        end
        -- SetOpacityShown inline: every opacity drag tick refreshes here.
        self.opacityLabel:SetShown(hasOpacity)
        self.opacity:SetShown(hasOpacity)
        self.opacityValue:SetShown(hasOpacity)
    end
    function panel:Refresh()
        if not self.owner then return end
        self.pendingInput = nil
        self:Layout()
        if self.owner._msuf2GetColorMode then self:RefreshColorMode() end
        local r, g, b = self.owner:GetRGB()
        local originalValue = self.originals and self.originals[self.owner]
        self.original:SetColorTexture(originalValue and originalValue[1] or r, originalValue and originalValue[2] or g, originalValue
            and originalValue[3] or b, 1)
        T.SetTranslatedText(self.selector.label, OwnerLabel(self.owner))
        self._readoutHex, self._readoutR, self._readoutG, self._readoutB = nil, nil, nil, nil
        self:RefreshColorReadout(true)
        T.SetTranslatedText(self.opacityLabel, self.owner._msuf2ColorOpacityLabel or Tr("Opacity"))
        self:RefreshOpacity()
        -- A locked opacity stays visible but greyed: the runtime takes this alpha from another setting.
        local locked = self.owner._msuf2ColorOpacityLocked == true
        if locked then self.opacity:Disable() else self.opacity:Enable() end
        local alpha = locked and 0.4 or 1
        self.opacityLabel:SetAlpha(alpha)
        self.opacity:SetAlpha(alpha)
        self.opacityValue:SetAlpha(alpha)
        Picker.SetRuntimePreview(self.owner._msuf2RuntimePreview)
        if self.advanced then self:RefreshPalettes() else self:RefreshSelectedSwatch(r, g, b, self._readoutHex) end
    end
    function panel:SetOwner(owner)
        if self.originals and self.originals[owner] and W.CanEditContextColor(owner) then
            self.owner = owner
            self:Refresh()
        end
    end
    function panel:NotifyLiveChange(owner)
        local callback = self._msuf2OnLiveChange
        if type(callback) == "function" then callback(owner or self.owner) end
    end
end
-- While the picker edits an element the live frames do not show on their own, the live frames show a dummy of it
-- through the runtime's own test modes. Never in combat: a start in combat refuses, the combat edge (before the
-- lockdown) ends it, and nothing is registered while no preview runs.
local PREDICTION_PREVIEWS = { heal = true, absorb = true, healAbsorb = true }
-- Aggro stays on the player frame: at the combat edge the group runtime holds a border repaint until combat ends.
local BORDER_PREVIEWS = { aggro = { "MSUF_SetAggroBorderTestMode", "player" }, purge = { "MSUF_SetPurgeBorderTestMode", "shared" } }
local RUNTIME_PREVIEW_FILE = "Shell/Menu2/MSUF_Menu2_ContextColorPicker.lua"
local runtimePreview, runtimePreviewEvents, borrowedBorder
local function RunRuntimePreview(kind, on)
    if PREDICTION_PREVIEWS[kind] then
        MSUF.Require("MSUF_SetAbsorbTextureTestMode", RUNTIME_PREVIEW_FILE)(on, "shared", kind)
        MSUF.Require("MSUF_RefreshPredictionBars", RUNTIME_PREVIEW_FILE)("shared", "MSUF2_COLOR_RUNTIME_PREVIEW")
    else
        local border = BORDER_PREVIEWS[kind]
        local rows = M.GlobalBarsParts and M.GlobalBarsParts.Rows
        -- A checked preview belongs to its row. Closing the picker must leave it running.
        if on then borrowedBorder = rows and rows.testModes[kind].flag() end
        if not borrowedBorder then
            if rows then rows.SetTest(kind, on, border[2])
            else MSUF.Require(border[1], RUNTIME_PREVIEW_FILE)(on, border[2]) end
        end
        if not on then borrowedBorder = nil end
    end
end
function Picker.SetRuntimePreview(kind)
    if kind and M.IsConfigCombatLocked() then kind = nil end
    if kind == runtimePreview then return end
    if runtimePreview then RunRuntimePreview(runtimePreview, false) end
    runtimePreview = kind
    -- The menu window ends the picker at the combat edge; this also covers a picker no menu window owns.
    if not runtimePreviewEvents then
        runtimePreviewEvents = CreateFrame("Frame")
        runtimePreviewEvents:SetScript("OnEvent", function() Picker.SetRuntimePreview(nil) end)
    end
    if kind then runtimePreviewEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
    else runtimePreviewEvents:UnregisterEvent("PLAYER_REGEN_DISABLED") end
    if kind then RunRuntimePreview(kind, true) end
end
function Picker.DefineSession(panel)
    function panel:IsCurrentProfile()
        return MSUF.ProfileRuntime.IsCurrentIdentity(self.profileIdentity)
    end
    function panel:Apply(r, g, b, fromColorSelect, useLocalTint)
        -- The new color ends a typed draft; without its readout key the refresh below writes that field again.
        if self.pendingInput then self.pendingInput, self._readoutR = nil, nil end
        if not self.owner then return end
        if not self:IsCurrentProfile() then
            self:Finish(false)
            return
        end
        if not W.CanEditContextColor(self.owner) then return end
        r, g, b = Clamp01(r), Clamp01(g), Clamp01(b)
        local currentR, currentG, currentB = self.owner:GetRGB()
        if not useLocalTint and abs(r - currentR) < 0.000001 and abs(g - currentG) < 0.000001 and abs(b - currentB) < 0.000001 then
            if not self._readoutR then self:RefreshColorReadout(false, currentR, currentG, currentB) end
            return
        end
        if not self.nativeColorTicket then self.nativeColorTicket = W.BeginNativeColorInteraction() end
        BeginOwnerEdit(self, self.owner)
        ApplyOwner(self.owner, r, g, b, nil, true)
        self:NotifyLiveChange(self.owner)
        if self.owner._msuf2GetColorMode then self:RefreshColorMode() end
        self:RefreshColorReadout(fromColorSelect ~= true, r, g, b)
    end
    function panel:ApplyOpacity(alpha)
        if not self:IsCurrentProfile() then
            self:Finish(false)
            return
        end
        if not W.CanEditContextColor(self.owner) or self.owner._msuf2ColorHasOpacity ~= true or self.owner._msuf2ColorOpacityLocked then return end
        alpha = Clamp01(alpha)
        local current = OwnerOpacity(self.owner)
        if current == nil or abs(alpha - current) < 0.000001 then
            self:RefreshOpacity(current)
            return
        end
        if not self.nativeColorTicket then self.nativeColorTicket = W.BeginNativeColorInteraction() end
        BeginOwnerEdit(self, self.owner)
        local r, g, b = self.owner:GetRGB()
        ApplyOwner(self.owner, r, g, b, alpha, true)
        self:NotifyLiveChange(self.owner)
        self:RefreshOpacity(alpha)
    end
    -- profileChange: the saved values go back, nothing else: the profile that comes next applies itself.
    function panel:Finish(cancelled, profileChange)
        if self.finishing then return end
        self.finishing = true
        self.pendingInput = nil
        local current = self:IsCurrentProfile()
        local onFinish = current and self._msuf2OnFinish or nil
        self._msuf2OnFinish = nil
        local revert = false
        if cancelled and current then
            for owner in pairs(self.touched or {}) do
                local value = self.originals and self.originals[owner]
                if value then
                    BeginOwnerEdit(self, owner)
                    if value[5] ~= nil and type(owner._msuf2RestoreColorState) == "function" then owner:_msuf2RestoreColorState(value[5])
                    else
                        -- Without a state of its own only the shown color can be written again, which saves an unset one:
                        -- the history takes the pick back below.
                        ApplyOwner(owner, value[1], value[2], value[3], value[4])
                        revert = not self.historySplit
                    end
                    self:NotifyLiveChange(owner)
                end
            end
        elseif current then
            for owner in pairs(self.touched or {}) do
                local r, g, b = owner:GetRGB()
                AddRecent(ToHex(r, g, b))
            end
            self._palettesDirty = true
        end
        if current and self.historyOwner and type(self.historyOwner._msuf2CommitColorInteraction) == "function" then
            self.historyOwner:_msuf2CommitColorInteraction(revert, profileChange)
        end
        W.EndNativeColorInteraction(self.nativeColorTicket)
        self.nativeColorTicket = nil
        Picker.SetRuntimePreview(nil)
        self:SetContextListShown(false)
        HidePickerInfo(self.infoButton)
        self._ownerDropdownValues = nil
        self._msuf2OnLiveChange = nil
        self.owner, self.owners, self.originals, self.touched, self.historyOwner, self.historyToken = nil, nil, nil, nil, nil, nil
        self.historySplit = nil
        self:Hide()
        self.finishing = nil
        if type(onFinish) == "function" then onFinish(cancelled == true) end
    end
    function panel:Open(contextTitle, owners, contextNote, initialOwner, onFinish, scopeTag, onLiveChange)
        if self:IsShown() then
            self._msuf2OnFinish = nil
            self:Finish(false)
        end
        self.profileIdentity = MSUF.ProfileRuntime.Identity()
        self:SetScale(PickerMenuScale())
        -- Cancel returns to the profile of this moment: the history takes along what was written without a step until now.
        M.SyncExternalHistoryState(false, "color_picker")
        self.owners, self.originals, self.touched = {}, {}, {}
        for i = 1, #(owners or {}) do
            local owner = owners[i]
            if owner and owner.GetRGB and owner.SetRGB and W.CanEditContextColor(owner) then
                self.owners[#self.owners + 1] = owner
                local r, g, b = owner:GetRGB()
                self.originals[owner] = { r, g, b, OwnerOpacity(owner), OwnerState(owner) }
            end
        end
        if #self.owners == 0 then return end
        self._msuf2OnFinish = type(onFinish) == "function" and onFinish or nil
        self._msuf2OnLiveChange = type(onLiveChange) == "function" and onLiveChange or nil
        local visibleScope = Tr(scopeTag or "")
        T.SetTranslatedText(self.title, Tr("MSUF Color Picker") .. (visibleScope ~= "" and (" - " .. visibleScope) or ""))
        local context = Tr(contextTitle or "Colors")
        local detail = Tr(contextNote or "Choose a target, then paint it.")
        self.infoButton._msuf2PickerInfoTitle = context
        self.infoButton._msuf2PickerInfoText = detail
        self.infoButton:SetShown(context ~= "" or detail ~= "")
        HidePickerInfo(self.infoButton)
        RefreshPickerFonts(self)
        local selected = self.owners[1]
        for i = 1, #self.owners do
            if self.owners[i] == initialOwner then
                selected = initialOwner
                break
            end
        end
        self.owner = selected
        self.advanced = false
        self.paletteTab = "quick"
        self._palettesDirty = true
        self._msuf2WindowState = "windowed"
        self:RestorePosition()
        self:SetContextListShown(false)
        self:Refresh()
        ApplyPickerPriority(self, self.blocker)
        if M.RefreshWindowControls then M.RefreshWindowControls(self) end
        RaisePickerInfo(self)
        self.blocker:Show()
        self:Show()
        self:ClampPosition()
    end
end

function Picker.Ensure()
    if picker then return picker end
    local parent = UIParent or M.frame
    if not parent then return nil end

    local blocker = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    blocker:SetAllPoints(parent)
    blocker:EnableMouse(true)
    blocker:SetScript("OnClick", function() if picker then picker:Finish(true) end end)
    blocker:Hide()

    local panel = T.Panel(parent, nil, T.colors.glassShell or T.colors.bg, T.colors.cardBorder or T.colors.borderSoft)
    picker = panel
    panel:SetSize(SIMPLE_WIDTH, SIMPLE_HEIGHT)
    panel:SetScale(PickerMenuScale())
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:EnableKeyboard(true)
    if panel.SetPropagateKeyboardInput then panel:SetPropagateKeyboardInput(true) end
    if T.ApplySurface then T.ApplySurface(panel, "popup") end
    if T.ApplyBackdrop then T.ApplyBackdrop(panel, T.colors.glassShell or T.colors.bg, T.colors.border) end
    panel._msuf2PickerBrightSurface = BrightSurface(panel,
        T.colors.coreShadow[1], T.colors.coreShadow[2], T.colors.coreShadow[3], 0.93)
    panel.blocker = blocker
    ApplyPickerPriority(panel, blocker)

    Picker.BuildTitleBar(panel)
    Picker.BuildTargetSelector(panel)
    Picker.BuildPreviewFields(panel)
    Picker.BuildWheelCard(panel)
    Picker.BuildAdvancedCard(panel)
    Picker.BuildActionBar(panel)
    Picker.DefinePositioning(panel, parent)
    Picker.DefineContextList(panel)
    Picker.DefineLayout(panel)
    Picker.DefinePaletteRefresh(panel)
    Picker.DefineReadout(panel)
    Picker.DefineSession(panel)

    panel:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            if W.IsDropdownOpen(self.selector) then self:SetContextListShown(false) else self:Finish(true) end
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
        elseif self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(true) end
    end)
    panel:HookScript("OnHide", function(self)
        HidePickerInfo(self.infoButton)
        if self.blocker then self.blocker:Hide() end
    end)
    if M.frame and M.frame.HookScript and not M.frame._msuf2ContextColorPickerHideHooked then
        M.frame._msuf2ContextColorPickerHideHooked = true
        M.frame:HookScript("OnHide", function() if picker and picker:IsShown() then picker:Finish(false) end end)
    end
    panel:Hide()
    return panel
end

function W.IsColorContextPickerOpen()
    return picker and picker:IsShown()
end
function W.OpenColorContextPicker(contextTitle, owners, contextNote, initialOwner, onFinish, scopeTag, onLiveChange)
    local panel = Picker.Ensure()
    if panel then panel:Open(contextTitle, owners, contextNote, initialOwner, onFinish, scopeTag, onLiveChange) end
    return panel
end
M.OpenColorContextPicker = W.OpenColorContextPicker
function M.CloseColorPickerForProfileChange()
    if picker and picker:IsShown() then picker:Finish(true, true) end
end
