--- Shell/UI/MSUF_EditPopupUI.lua - shared Edit Mode popup UI helpers.
--- Defines popup styling and the quick popup controls used by Edit Mode.
--- Loads before the Edit Mode manifest: it needs only the EM2 table, which
--- it creates when Core has not yet (Core reuses an existing one), and calls
--- every other Edit Mode module lazily.
local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/UI/MSUF_EditPopupUI.lua")
local ExportPublic = MSUF.ExportPublic
local function PublishCompat(name, value)
    return ExportPublic(name, value)
end
local EM2 = MSUF.Optional("MSUF_EM2")
if type(EM2) ~= "table" then EM2 = PublishCompat("MSUF_EM2", {}) end
local Factory = {}
EM2.PopupFactory = Factory

local floor = math.floor
local W8 = "Interface/Buttons/WHITE8X8"
local FONT = STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"
local MEDIA = "Interface\\AddOns\\" .. tostring(addonName or "MidnightSimpleUnitFrames") .. "\\Media\\"

local C = {
    --- Match MSUF_THEME: bg=0.03/0.05/0.12, edge=0.10/0.20/0.45
    panelBg   = { 0.03, 0.05, 0.12, 0.95 },
    panelEdge = { 0.10, 0.20, 0.45, 0.90 },
    cardBg    = { 0.02, 0.03, 0.08, 0.40 },
    cardEdge  = { 0.10, 0.18, 0.38, 0.60 },
    divider   = { 0.10, 0.20, 0.45, 0.25 },
    gold      = { 1.00, 0.82, 0.00, 1.00 },
    orange    = { 0.90, 0.55, 0.15, 1.00 },
    title     = { 0.75, 0.88, 1.00, 1.00 },
    white     = { 0.86, 0.92, 1.00, 0.95 },
    muted     = { 0.55, 0.62, 0.78, 0.70 },
    inputBg   = { 0.02, 0.03, 0.08, 0.90 },
    inputEdge = { 0.10, 0.18, 0.38, 0.70 },
    stepBg    = { 0.09, 0.10, 0.15, 0.85 },
    stepHover = { 0.20, 0.40, 0.80, 0.15 },
    btnBg     = { 0.09, 0.10, 0.14, 0.90 },
    btnEdge   = { 0.10, 0.20, 0.42, 0.65 },
    btnHover  = { 0.20, 0.40, 0.80, 0.12 },
    checkFill = { 0.055, 0.145, 0.350, 1.00 },
    checkEdge = { 0.255, 0.455, 0.835, 0.90 },
}


local BOX_H    = 24
local STEP_W   = 20

local Tr = MSUF.Translate or tostring

local function FontSize(role)
    local ui = MSUF.UI
    if ui and type(role) == "number" and ui.NormalizeFontSize then return ui.NormalizeFontSize(role) end
    return ui and ui.FontSize and ui.FontSize(role) or 13
end
local function Space(role, fallback)
    local ui = MSUF.UI
    return ui and ui.Space and ui.Space(role, fallback) or fallback
end

local function CreateText(parent, role, color)
    local fs = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY"))
    local ui = MSUF.UI
    if ui and ui.ApplyFontRole then
        ui.ApplyFontRole(fs, role or "body", FONT, "")
    else
        fs:SetFont(FONT, FontSize(role or "body"), "")
    end
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.35)
    local c = color or C.white
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    return fs
end

-- Only explicit palette labels follow skin changes. State-owned text uses CreateText directly.
local function FS(parent, role, color)
    local fs = CreateText(parent, role, color)
    if color and MSUF.MenuSkin then MSUF.MenuSkin.TrackText(fs, color) end
    return fs
end

local function SetReadableSize(fontObject, size)
    if not (fontObject and fontObject.SetFont) then return fontObject end
    local path, _, flags
    if fontObject.GetFont then path, _, flags = fontObject:GetFont() end
    fontObject:SetFont(path or FONT, tonumber(size) or 13, flags or "")
    return fontObject
end

local function SetButtonReadableSize(button, size)
    return SetReadableSize(button and (button._msuf2Label or button._label), size)
end

local SharedUI = MSUF.UI
local Menu2Style = MSUF.Optional("MSUF_EM2_Menu2Style")
if type(Menu2Style) ~= "table" or Menu2Style == SharedUI then Menu2Style = {} end
PublishCompat("MSUF_EM2_Menu2Style", Menu2Style)

function Menu2Style.Color(key, fallback)
    return SharedUI and SharedUI.Color and SharedUI.Color(key, fallback) or fallback
end

local function RefreshPalette()
    C.panelBg = Menu2Style.Color("popup", C.panelBg)
    C.panelEdge = Menu2Style.Color("borderSoft", C.panelEdge)
    C.cardBg = Menu2Style.Color("card", C.cardBg)
    C.cardEdge = Menu2Style.Color("borderSoft", C.cardEdge)
    C.divider = Menu2Style.Color("borderSoft", C.divider)
    C.gold = Menu2Style.Color("accent2", C.gold)
    C.orange = Menu2Style.Color("accent2", C.orange)
    C.title = Menu2Style.Color("accent", C.title)
    C.white = Menu2Style.Color("text", C.white)
    C.muted = Menu2Style.Color("muted", C.muted)
    C.inputBg = Menu2Style.Color("card", C.inputBg)
    C.inputEdge = Menu2Style.Color("borderSoft", C.inputEdge)
    C.stepBg = Menu2Style.Color("pillBase", C.stepBg)
    C.btnBg = Menu2Style.Color("pillBase", C.btnBg)
    C.btnEdge = Menu2Style.Color("pillEdge", C.btnEdge)
    C.checkFill = Menu2Style.Color("checkActive", C.checkFill)
    C.checkEdge = Menu2Style.Color("checkActiveEdge", C.checkEdge)
end

function Menu2Style.SetButtonText(btn, text)
    if SharedUI and SharedUI.SetButtonText then return SharedUI.SetButtonText(btn, text) end
    local label = btn and (btn._msuf2Label or btn._label)
    if label and label.SetText then label:SetText(Tr(text or "")) end
end

function Menu2Style.Shell(frame)
    if SharedUI and SharedUI.ApplyMaterial then return SharedUI.ApplyMaterial(frame, "popup") end
    return frame
end

function Menu2Style.Card(frame)
    if SharedUI and SharedUI.ApplyMaterial then return SharedUI.ApplyMaterial(frame, "card") end
    return frame
end

local function KeepMenu2Skin(widget)
    if widget then
        widget._msufNoSlashSkin = true
    end
    return widget
end

function Menu2Style.Button(parent, text, width, height, onClick, opts)
    opts = opts or {}
    if SharedUI and SharedUI.Button then
        return KeepMenu2Skin(SharedUI.Button(parent, text, width or 66, height or 24, {
            onClick = onClick,
            align = "CENTER",
            skipHistory = true,
            variant = opts.variant,
            active = opts.active,
        }))
    end
    local b = PixelLayoutRegion(CreateFrame("Button", nil, parent, "BackdropTemplate"))
    b:SetSize(width or 68, height or 24)
    PixelLayoutRegion(b, "SetBackdrop", { bgFile=W8, edgeFile=W8, edgeSize=1 })
    b:SetBackdropColor(C.btnBg[1], C.btnBg[2], C.btnBg[3], 0.88)
    b:SetBackdropBorderColor(C.btnEdge[1], C.btnEdge[2], C.btnEdge[3], 0.82)
    local hl = PixelLayoutRegion(b:CreateTexture(nil, "HIGHLIGHT"))
    hl:SetAllPoints()
    hl:SetColorTexture(C.btnHover[1], C.btnHover[2], C.btnHover[3], 0.18)
    local fs = CreateText(b, "caption", C.white)
    fs:SetPoint("CENTER")
    fs:SetText(Tr(text or ""))
    b._label = fs
    if onClick then b:SetScript("OnClick", onClick) end
    if opts.variant == "primary" then
        b:SetBackdropColor(0.16, 0.56, 0.72, 0.97)
        b:SetBackdropBorderColor(C.title[1], C.title[2], C.title[3], 0.95)
    end
    return KeepMenu2Skin(b)
end

function Menu2Style.Step(parent, text, width, height)
    if SharedUI and SharedUI.StepperButton then return KeepMenu2Skin(SharedUI.StepperButton(parent, text, width or STEP_W, height or BOX_H)) end
    return Menu2Style.Button(parent, text, width or STEP_W, height or BOX_H)
end

function Menu2Style.EditBox(editBox)
    local box = (SharedUI and SharedUI.EditBox and SharedUI.EditBox(editBox)) or editBox
    if box then box.__msufPeelEditSkinned = true end
    return box
end

function Menu2Style.CloseButton(parent, onClick)
    if SharedUI and SharedUI.CloseButton then return KeepMenu2Skin(SharedUI.CloseButton(parent, onClick)) end
    return Menu2Style.Button(parent, "x", 24, 24, onClick)
end

function Menu2Style.FadeIn(frame, duration, fromAlpha, toAlpha)
    if SharedUI and SharedUI.FadeIn then return SharedUI.FadeIn(frame, duration, fromAlpha, toAlpha) end
end

local function GetStep()
    local s = 1
    if IsShiftKeyDown and IsShiftKeyDown() then s = 5
    elseif IsControlKeyDown and IsControlKeyDown() then s = 10
    elseif IsAltKeyDown and IsAltKeyDown() then s = (EM2.Grid and EM2.Grid.GetGridStep()) or 20 end
    return s
end

local function RefreshUFPreview(reason)
    local fn = MSUF.Optional("MSUF_UFPreview_RequestRefresh")
    if type(fn) == "function" then fn(reason or "EM2_POPUP") end
end

--- Kernel/MSUF_Util.lua owns the configuration combat refusal and its message.
local function BlockConfigCombatLocked()
    return MSUF.Require("MSUF_BlockConfigCombatLocked", "Shell/UI/MSUF_EditPopupUI.lua")() and true or false
end

--- QuickPopup helpers keep the lightweight cast/aura/unit shortcut popups on
--- the same Menu2 visual system without each popup carrying its own shell,
--- stepper, editbox, and focus-cleanup copy.
local Quick = Menu2Style.QuickPopup
if type(Quick) ~= "table" then Quick = {} end
Menu2Style.QuickPopup = Quick
EM2.QuickPopup = Quick
--- "Lock ratio" starts from the saved size: a number still being typed is saved first.
function Quick.LockSizeRatio(pf, checked)
    if checked then Quick.CommitFocusedEdits() end
    pf._lockRatio, pf._sizeRatio = checked, nil
end

local QC = {
    panelBg = { 0.03, 0.05, 0.12, 0.95 },
    panelEdge = { 0.10, 0.20, 0.45, 0.90 },
    cardBg = { 0.02, 0.03, 0.08, 0.64 },
    cardEdge = { 0.10, 0.18, 0.38, 0.72 },
    title = { 0.60, 0.80, 1.00, 1.00 },
    white = { 0.86, 0.92, 1.00, 0.95 },
    muted = { 0.55, 0.62, 0.78, 0.70 },
    inputBg = { 0.02, 0.03, 0.08, 0.90 },
    inputEdge = { 0.10, 0.18, 0.38, 0.70 },
    btnBg = { 0.09, 0.10, 0.14, 0.90 },
    btnEdge = { 0.10, 0.20, 0.42, 0.65 },
    btnHover = { 0.20, 0.40, 0.80, 0.12 },
}

function Quick.RefreshPalette()
    QC.panelBg = Menu2Style.Color("popup", QC.panelBg)
    QC.panelEdge = Menu2Style.Color("borderSoft", QC.panelEdge)
    QC.cardBg = Menu2Style.Color("card", QC.cardBg)
    QC.cardEdge = Menu2Style.Color("borderSoft", QC.cardEdge)
    QC.title = Menu2Style.Color("accent", QC.title)
    QC.white = Menu2Style.Color("text", QC.white)
    QC.muted = Menu2Style.Color("muted", QC.muted)
    QC.inputBg = Menu2Style.Color("card", QC.inputBg)
    QC.inputEdge = Menu2Style.Color("borderSoft", QC.inputEdge)
    QC.btnBg = Menu2Style.Color("pillBase", QC.btnBg)
    QC.btnEdge = Menu2Style.Color("pillEdge", QC.btnEdge)
    return QC
end

function Quick.Tr(text) return Tr(text) end
function Quick.FS(parent, role, color) return FS(parent, role, color) end
function Quick.BodyText(parent) return FS(parent, "body", QC.white) end
function Quick.AddScreenSizeReadout(owner, parent)
    local text = FS(parent, "caption", QC.title)
    text:SetPoint("LEFT", parent._titleFS, "RIGHT", 8, 0)
    text:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    text:SetJustifyH("RIGHT")
    text:SetWordWrap(false)
    owner.screenSizeText = text
    return text
end

function Quick.PaintScreenSize(owner, frame, width, height)
    local text = owner and owner.screenSizeText
    if not text then return end
    local getPixelSize = MSUF.Optional("MSUF_GetPhysicalPixelSize")
    local step = frame and getPixelSize and getPixelSize(frame, 1)
    local value = ""
    if step and step > 0 and width and height then
        local w, h = floor(width / step + 0.5), floor(height / step + 0.5)
        if w ~= tonumber(owner.wBox and owner.wBox._msufShownText) or h ~= tonumber(owner.hBox and owner.hBox._msufShownText) then
            value = Tr("Screen size: %d × %d px"):format(w, h)
        end
    end
    if text:GetText() ~= value then text:SetText(value) end
    if value ~= "" then
        if not text:IsShown() then text:Show() end
    elseif text:IsShown() then
        text:Hide()
    end
end

function Quick.GetStep() return GetStep() end

function Quick.San(value, fallback)
    value = tonumber(value) or fallback or 0
    if value ~= value or value > 4096 or value < -4096 then value = fallback or 0 end
    return floor(value + 0.5)
end

function Quick.BlockConfigCombatLocked()
    return MSUF.Require("MSUF_BlockConfigCombatLocked", "Shell/UI/MSUF_EditPopupUI.lua")()
end

function Quick.KillOverlayPiece(piece)
    if not piece then return end
    if type(piece) == "table" then
        Quick.KillOverlayPiece(piece.L)
        Quick.KillOverlayPiece(piece.M)
        Quick.KillOverlayPiece(piece.R)
        Quick.KillOverlayPiece(piece.Left)
        Quick.KillOverlayPiece(piece.Middle)
        Quick.KillOverlayPiece(piece.Right)
    end
    if piece.Hide then piece:Hide() end
    if piece.SetAlpha then piece:SetAlpha(0) end
    if piece.SetColorTexture then piece:SetColorTexture(0, 0, 0, 0) end
end

function Quick.KeepButtonSkin(btn)
    if not btn then return btn end
    btn._msufNoSlashSkin = true
    btn.__msufPeelButtonSkinned = true
    Quick.KillOverlayPiece(btn._msufBtnBG)
    Quick.KillOverlayPiece(btn._msufBtnHover)
    Quick.KillOverlayPiece(btn._msufBtnDown)
    Quick.KillOverlayPiece(btn._msufBtnDisabled)
    Quick.KillOverlayPiece(btn._msufPeelFill)
    Quick.KillOverlayPiece(btn._msufPeelBorder)
    return btn
end

function Quick.KeepEditSkin(editBox)
    if not editBox then return editBox end
    editBox.__msufPeelEditSkinned = true
    Quick.KillOverlayPiece(editBox._msufMidnightBackdrop)
    return editBox
end

function Quick.AttachHoverWash(btn, opts)
    if not (btn and btn.CreateTexture) then return btn end
    opts = opts or {}
    local key = opts.key or "_msufEM2QuickHoverWash"
    if btn[key] then return btn end
    local c = Quick.RefreshPalette()
    local hl = PixelLayoutRegion(btn:CreateTexture(nil, "HIGHLIGHT", nil, 2))
    hl:SetAllPoints()
    hl:SetColorTexture(c.btnHover[1], c.btnHover[2], c.btnHover[3], opts.alpha or 0.10)
    if hl.SetBlendMode then hl:SetBlendMode("ADD") end
    btn[key] = hl
    return btn
end

local function FinishQuickButton(btn, opts)
    opts = opts or {}
    if btn and btn.SetPropagateMouseClicks then btn:SetPropagateMouseClicks(false) end
    if opts.peelSkin then Quick.KeepButtonSkin(btn) end
    if opts.hoverWash then
        Quick.AttachHoverWash(btn, { key = opts.hoverKey, alpha = opts.hoverAlpha })
    end
    return btn
end

function Quick.Button(parent, text, w, h, onClick, opts)
    local c = Quick.RefreshPalette()
    local b
    if Menu2Style.Button then
        b = Menu2Style.Button(parent, Tr(text), w or 68, h or 32, onClick, opts)
        if Menu2Style.SetButtonText then Menu2Style.SetButtonText(b, text) end
    else
        b = PixelLayoutRegion(CreateFrame("Button", nil, parent, "BackdropTemplate"))
        b:SetSize(w or 68, h or 32)
        PixelLayoutRegion(b, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1 })
        b:SetBackdropColor(c.btnBg[1], c.btnBg[2], c.btnBg[3], c.btnBg[4])
        b:SetBackdropBorderColor(c.btnEdge[1], c.btnEdge[2], c.btnEdge[3], c.btnEdge[4])
        b._label = CreateText(b, "caption", c.white)
        b._label:SetPoint("CENTER")
    end
    if not Menu2Style.SetButtonText and b._label then b._label:SetText(Tr(text)) end
    SetButtonReadableSize(b, (opts and opts.fontSize) or ((text == "+" or text == "-") and 15 or 13))
    if onClick then b:SetScript("OnClick", onClick) end
    if opts and opts.active ~= nil and b.SetActive then b:SetActive(opts.active) end
    return FinishQuickButton(b, opts)
end

function Quick.AttachIcon(btn, texturePath, size)
    if not (btn and btn.CreateTexture and texturePath) then return nil end
    local label = btn._msuf2Label or btn._label
    if label and label.Hide then label:Hide() end
    local icon = PixelLayoutRegion(btn:CreateTexture(nil, "ARTWORK", nil, 5))
    icon:SetTexture(texturePath)
    icon:SetSize(size or 17, size or 17)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn._quickIcon = icon
    return icon
end

function Quick.ToggleButton(parent, text, w, h, onClick, opts)
    opts = opts or {}
    local b = Quick.Button(parent, text, w, h, nil, opts)
    function b:SetCheckedVisual(checked)
        local c = opts.palette or Quick.RefreshPalette()
        self._checked = checked and true or false
        if opts.plain then
            if self.SetActive then self:SetActive(false) end
            return
        end
        if self.SetActive then
            self:SetActive(self._checked)
            return
        end
        if self._checked then
            self:SetBackdropColor(0.08, 0.16, 0.28, 0.96)
            self:SetBackdropBorderColor(c.title[1], c.title[2], c.title[3], 0.95)
            if self._label then self._label:SetTextColor(c.title[1], c.title[2], c.title[3], 1) end
        else
            self:SetBackdropColor(c.btnBg[1], c.btnBg[2], c.btnBg[3], 0.88)
            self:SetBackdropBorderColor(c.btnEdge[1], c.btnEdge[2], c.btnEdge[3], 0.82)
            if self._label then self._label:SetTextColor(c.white[1], c.white[2], c.white[3], c.white[4] or 1) end
        end
    end
    b:SetScript("OnClick", function(s)
        s:SetCheckedVisual(not s._checked)
        if onClick then onClick(s._checked) end
        if opts.sync then opts.sync() end
    end)
    b:SetCheckedVisual(false)
    return b
end

function Quick.Step(parent, text, opts)
    local b = (Menu2Style.Step and Menu2Style.Step(parent, text, 20, 22)) or Quick.Button(parent, text, 20, 22, nil, opts)
    return FinishQuickButton(b, opts)
end

function Quick.Box(parent, width, opts)
    local c = Quick.RefreshPalette()
    local b = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "BackdropTemplate"))
    b:SetSize(width or 52, (opts and opts.boxHeight) or 24)
    b:SetAutoFocus(false)
    b:SetNumeric(false)
    b:SetJustifyH("CENTER")
    b:SetMaxLetters(opts and opts.maxLetters or 7)
    local ui = MSUF.UI
    if ui and ui.ApplyFontRole then
        ui.ApplyFontRole(b, "body", FONT, "")
    else
        b:SetFont(FONT, FontSize("body"), "")
    end
    SetReadableSize(b, (opts and opts.valueFontSize) or 15)
    b:SetTextColor(c.white[1], c.white[2], c.white[3], c.white[4] or 1)
    if b.SetBackdrop then
        PixelLayoutRegion(b, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1 })
        b:SetBackdropColor(c.inputBg[1], c.inputBg[2], c.inputBg[3], c.inputBg[4] or 0.90)
        b:SetBackdropBorderColor(c.inputEdge[1], c.inputEdge[2], c.inputEdge[3], c.inputEdge[4] or 0.70)
    end
    if b.SetPropagateMouseClicks then b:SetPropagateMouseClicks(false) end
    if Menu2Style.EditBox then Menu2Style.EditBox(b) end
    if opts and opts.peelSkin then Quick.KeepEditSkin(b) end
    return b
end

--- Every stepper box, for DiscardFocusedEdits. Weak keys: a popup that is
--- never built again does not keep its boxes alive.
local stepperBoxes = setmetatable({}, { __mode = "k" })
local discardingEdits = false

--- A box holds an edit when its text differs from the last value the popup
--- showed through SetBoxText. A box the popup never synced holds none.
function Quick.IsBoxEdited(box)
    local shown = box and box._msufShownText
    return shown ~= nil and box:GetText() ~= shown
end

function Quick.HasEditedBox(...)
    for i = 1, select("#", ...) do
        if Quick.IsBoxEdited((select(i, ...))) then return true end
    end
    return false
end

-- A mouse gesture owns the next position. Finish typed values before its
-- baseline is captured so a later focus loss cannot replay pre-drag text.
function Quick.CommitFocusedEdits()
    for box in pairs(stepperBoxes) do
        if box.HasFocus and box:HasFocus() then box:ClearFocus() end
    end
end

--- Drops half-typed text instead of committing it: clears focus with the
--- commit muted. Clearing focus fires OnEditFocusLost, and so does hiding a
--- popup with a focused box, which would apply the text. Cancel All and the
--- combat exit call this before they restore or close anything: the text
--- would land on the restored profile, or be applied at combat start without
--- an undo entry. The popup's next Sync replaces the dropped text.
function Quick.DiscardFocusedEdits()
    discardingEdits = true
    for box in pairs(stepperBoxes) do
        if box.HasFocus and box:HasFocus() then box:ClearFocus() end
    end
    discardingEdits = false
end

-- Replace the whole number on first focus. A second click can still place the caret.
local function SelectValue(box)
    box._selectOnRelease = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
    box:HighlightText()
end
local function FinishSelection(box, button)
    if box._selectOnRelease and button == "LeftButton" then
        box._selectOnRelease = nil
        if box:HasFocus() then box:HighlightText() end
    end
end
local function StepperTab(box)
    local link = IsShiftKeyDown() and "_previousValue" or "_nextValue"
    box:ClearFocus()
    local target = box[link]
    while target and not (target:IsVisible() and target:IsEnabled()) do target = target[link] end
    if target then target:SetFocus() end
end
-- The popup owns one tab order across cards. Availability can change each time it opens.
local function AddValueBox(owner, key, box)
    local prior = owner._lastValueBox
    if prior then prior._nextValue, box._previousValue = box, prior end
    box:SetScript("OnTabPressed", StepperTab)
    owner[key], owner._lastValueBox = box, box
end
local function SetStepButtonEnabled(btn, on)
    if not btn then return end
    if btn.SetEnabled then btn:SetEnabled(on) end
    if btn.EnableMouse then btn:EnableMouse(on) end
    if btn.SetAlpha then btn:SetAlpha(on and 1 or 0.4) end
end

function Quick.SetStepperEnabled(box, enabled, label)
    if not box then return end
    local on = enabled ~= false
    if box.SetEnabled then box:SetEnabled(on) end
    if not on and box.HasFocus and box:HasFocus() then box:ClearFocus() end
    if box.EnableMouse then box:EnableMouse(on) end
    if box.SetAlpha then box:SetAlpha(on and 1 or 0.4) end
    SetStepButtonEnabled(box._msufMinus, on)
    SetStepButtonEnabled(box._msufPlus, on)
    if label and label.SetAlpha then label:SetAlpha(on and 1 or 0.4) end
end

-- Reject a broken draft before a step can turn it into zero plus the increment.
function Quick.ReadBoxNumber(box)
    local value = tonumber(box:GetText())
    if value and value > -math.huge and value < math.huge then return value end
    if box._msufShownText ~= nil then Quick.SetBoxText(box, box._msufShownText, true) end
end

function Quick.WireStepper(minus, box, plus, cb, onStep)
    stepperBoxes[box] = true
    box._msufMinus, box._msufPlus = minus, plus
    box:SetScript("OnEditFocusGained", SelectValue)
    box:HookScript("OnMouseUp", FinishSelection)
    --- Enter and focus loss commit typed text only: a blur on an unchanged
    --- box must not open an undo entry. Enter clears focus first, so the
    --- second check also keeps it from committing the same text twice. A box
    --- no popup syncs keeps committing on every blur.
    local function commitTyped()
        if cb and not discardingEdits and (not box.IsEnabled or box:IsEnabled())
            and (box._msufShownText == nil or Quick.IsBoxEdited(box)) then
            local applied = cb()
            -- A relative step can follow a blur before the popup repaints.
            if onStep and applied ~= false then box._msufShownText = box:GetText() end
            return applied
        end
    end
    local function commit(delta)
        if box.IsEnabled and not box:IsEnabled() then return end
        --- A control with a fixed native step (box._msufStep, e.g. Blizzard
        --- Edit Mode sliders) must move by MULTIPLES of that step, or the
        --- setter rounds the value back onto the same raw and the click does
        --- nothing. Shift/Ctrl accelerate in native steps (×5/×10), exactly
        --- like the free-step boxes.
        local step = tonumber(box._msufStep)
        if step then
            if IsShiftKeyDown and IsShiftKeyDown() then step = step * 5
            elseif IsControlKeyDown and IsControlKeyDown() then step = step * 10 end
        else
            step = GetStep()
        end
        local amount = delta * step
        if onStep then
            if Quick.IsBoxEdited(box) and (not Quick.ReadBoxNumber(box) or commitTyped() == false) then return end
            return onStep(amount)
        end
        local value = Quick.ReadBoxNumber(box)
        if not value and box._msufShownText ~= nil then return end
        -- The owner clamps to its own bounds. San's out-of-range fallback would flip a large positive size to zero.
        box:SetText(tostring(floor((value or 0) + 0.5) + amount))
        -- Nobody typed this number: the next sync puts the saved one in its place, also with the cursor in the box.
        box._msufStepText = box:GetText()
        if cb then cb() end
    end
    minus:SetScript("OnClick", function() commit(-1) end)
    plus:SetScript("OnClick", function() commit(1) end)
    box:SetScript("OnEnterPressed", function(s)
        s:ClearFocus()
        commitTyped()
    end)
    box:SetScript("OnEscapePressed", function(s)
        discardingEdits = true
        if s._msufShownText ~= nil then s:SetText(s._msufShownText) end
        s:ClearFocus()
        discardingEdits = false
    end)
    box:SetScript("OnEditFocusLost", commitTyped)
end

function Quick.ValuePair(owner, parent, y, label1, key1, cb1, label2, key2, cb2, opts)
    local c = Quick.RefreshPalette()
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    row:SetSize((opts and opts.rowWidth) or 488, 32)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", (opts and opts.x) or 20, y)

    local l1 = SetReadableSize(FS(row, "caption", c.white), 13)
    l1:SetPoint("LEFT", row, "LEFT", 0, 0)
    l1:SetText(Tr(label1))
    if key1 then owner[key1 .. "Label"] = l1 end
    local m1 = Quick.Button(row, "-", 32, 32, nil, opts)
    m1:SetPoint("LEFT", l1, "RIGHT", Space("sm", 8), 0)
    local boxOpts = {}
    for key, value in pairs(opts or {}) do boxOpts[key] = value end
    boxOpts.boxHeight = 32
    local b1 = Quick.Box(row, opts and opts.boxWidth or 64, boxOpts)
    b1:SetPoint("LEFT", m1, "RIGHT", 4)
    local p1 = Quick.Button(row, "+", 32, 32, nil, opts)
    p1:SetPoint("LEFT", b1, "RIGHT", 4)
    Quick.WireStepper(m1, b1, p1, cb1, opts and opts.onStepFirst)
    AddValueBox(owner, key1, b1)

    local l2 = SetReadableSize(FS(row, "caption", c.white), 13)
    l2:SetPoint("LEFT", p1, "RIGHT", 20, 0)
    l2:SetText(Tr(label2))
    if key2 then owner[key2 .. "Label"] = l2 end
    local m2 = Quick.Button(row, "-", 32, 32, nil, opts)
    m2:SetPoint("LEFT", l2, "RIGHT", Space("sm", 8), 0)
    local b2 = Quick.Box(row, opts and opts.boxWidth or 64, boxOpts)
    b2:SetPoint("LEFT", m2, "RIGHT", 4)
    local p2 = Quick.Button(row, "+", 32, 32, nil, opts)
    p2:SetPoint("LEFT", b2, "RIGHT", 4)
    Quick.WireStepper(m2, b2, p2, cb2, opts and opts.onStepSecond)
    AddValueBox(owner, key2, b2)

    return row
end

function Quick.SingleValue(owner, parent, y, label, key, cb, opts)
    local c = Quick.RefreshPalette()
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    row:SetSize((opts and opts.rowWidth) or 488, 32)
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", (opts and opts.x) or 20, y)

    local l = SetReadableSize(FS(row, "caption", c.white), 13)
    l:SetPoint("LEFT", row, "LEFT", 0, 0)
    l:SetText(Tr(label))
    local m = Quick.Button(row, "-", 32, 32, nil, opts)
    m:SetPoint("LEFT", l, "RIGHT", Space("sm", 8), 0)
    local boxOpts = {}
    for option, value in pairs(opts or {}) do boxOpts[option] = value end
    boxOpts.boxHeight = 32
    local b = Quick.Box(row, opts and opts.boxWidth or 64, boxOpts)
    b:SetPoint("LEFT", m, "RIGHT", 4)
    local p = Quick.Button(row, "+", 32, 32, nil, opts)
    p:SetPoint("LEFT", b, "RIGHT", 4)
    Quick.WireStepper(m, b, p, cb, opts and opts.onStep)
    AddValueBox(owner, key, b)
    return row
end

--- Compact, self-contained geometry card used by the Edit Mode quick popups.
--- Rows are declarative: { label = "X", key = "xBox", onChanged = Apply }.
function Quick.ValueCard(owner, parent, x, y, width, title, rows, opts)
    opts = opts or {}
    local c = Quick.RefreshPalette()
    local card = PixelLayoutRegion(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    card:SetSize(width, opts.height or 132)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    PixelLayoutRegion(card, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    card:SetBackdropColor(c.cardBg[1], c.cardBg[2], c.cardBg[3], c.cardBg[4] or 0.64)
    card:SetBackdropBorderColor(c.cardEdge[1], c.cardEdge[2], c.cardEdge[3], c.cardEdge[4] or 0.72)
    if Menu2Style.Card then Menu2Style.Card(card) end

    local heading = SetReadableSize(FS(card, "body", c.white), 15)
    heading:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -10)
    heading:SetText(Tr(title or ""))
    card._titleFS = heading

    for i = 1, #(rows or {}) do
        local spec = rows[i]
        local row = PixelLayoutRegion(CreateFrame("Frame", nil, card))
        row:SetSize(width - 24, opts.controlHeight or 32)
        row:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -(38 + (i - 1) * 42))

        local label = SetReadableSize(FS(row, "caption", c.white), 13)
        label:SetPoint("LEFT", row, "LEFT", 0, 0)
        label:SetText(Tr(spec.label or ""))
        if spec.key then owner[spec.key .. "Label"] = label end

        local plus = Quick.Button(row, "+", opts.stepWidth or 32, opts.controlHeight or 32, nil, opts)
        plus:SetPoint("RIGHT", row, "RIGHT", -(spec.controlsRightInset or opts.controlsRightInset or 0), 0)
        local boxOpts = {}
        for key, value in pairs(opts) do boxOpts[key] = value end
        boxOpts.boxHeight = opts.controlHeight or 32
        local box = Quick.Box(row, spec.boxWidth or opts.boxWidth or 64, boxOpts)
        box:SetPoint("RIGHT", plus, "LEFT", -(opts.controlGap or 4), 0)
        local minus = Quick.Button(row, "-", opts.stepWidth or 32, opts.controlHeight or 32, nil, opts)
        minus:SetPoint("RIGHT", box, "LEFT", -(opts.controlGap or 4), 0)
        Quick.WireStepper(minus, box, plus, spec.onChanged, spec.onStep)
        AddValueBox(owner, spec.key, box)
    end

    return card
end

function Quick.AddLiveStatus(pf, text)
    if not (pf and pf._titleFS) then return nil end
    local c = Quick.RefreshPalette()
    local status = PixelLayoutRegion(CreateFrame("Frame", nil, pf, "BackdropTemplate"))
    status:SetSize(150, 22)
    status:SetPoint("LEFT", pf._titleFS, "RIGHT", 14, 0)
    PixelLayoutRegion(status, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    status:SetBackdropColor(c.cardBg[1], c.cardBg[2], c.cardBg[3], 0.72)
    status:SetBackdropBorderColor(c.cardEdge[1], c.cardEdge[2], c.cardEdge[3], 0.58)
    if Menu2Style.Card then Menu2Style.Card(status) end
    local dot = PixelLayoutRegion(status:CreateTexture(nil, "ARTWORK"))
    dot:SetTexture(MEDIA .. "msuf_switch_knob.tga")
    dot:SetVertexColor(0.30, 1.00, 0.62, 1.00)
    dot:SetSize(8, 8)
    dot:SetPoint("LEFT", status, "LEFT", 9, 0)
    local label = SetReadableSize(CreateText(status, "caption", { 0.72, 0.90, 0.82, 0.95 }), 13)
    label:SetPoint("LEFT", dot, "RIGHT", 6, 0)
    label:SetText(Tr(text or "Changes apply live"))
    status._label, status._dot = label, dot
    pf._liveStatus = status
    return status
end

function Quick.ClearFocusedBoxes(...)
    for i = 1, select("#", ...) do
        local box = select(i, ...)
        if box and box.HasFocus and box:HasFocus() then box:ClearFocus() end
    end
end

function Quick.SetBoxText(box, value, committed, idleText)
    if not (box and box.SetText) then return end
    local text = tostring(value or 0)
    -- With the cursor in the box, half-typed text stays, and so does the selection while the value is the same.
    local keep
    if box.HasFocus and box:HasFocus() then
        keep = box:GetText() == text or not committed and Quick.IsBoxEdited(box) and box:GetText() ~= box._msufStepText
    elseif idleText then
        text = idleText
        keep = box._msufShownText == text and box:GetText() == text
    end
    if not keep then box:SetText(text) end
    box._msufShownText, box._msufStepText = text, nil
end

--- Lock-ratio size boxes: once the width (or height) box changed, rewrite the
--- other box from the ratio, clamped to the popup's size bounds. The ratio
--- stays while the saved size fits it, so that rounding never shifts it. Any
--- other saved size (Undo, the menu, another frame) brings a ratio of its own.
function Quick.EnforceSizeRatio(pf, changed, width, height, minW, maxW, minH, maxH)
    width, height = tonumber(width) or 0, tonumber(height) or 0
    if not (pf and pf._lockRatio and width > 0 and height > 0) then return end
    local ratio = pf._sizeRatio
    local function WidthFor(h) return floor(math.max(minW, math.min(maxW, h * ratio)) + 0.5) end
    local function HeightFor(w) return floor(math.max(minH, math.min(maxH, w / ratio)) + 0.5) end
    if not (ratio and (HeightFor(width) == height or WidthFor(height) == width)) then
        ratio = width / height
        pf._sizeRatio = ratio
    end
    if changed == "width" then
        local w = pf.wBox and tonumber(pf.wBox:GetText())
        if w then
            local minWidth = math.max(minW, minH * ratio)
            local maxWidth = math.min(maxW, maxH * ratio)
            w = floor(math.max(minWidth, math.min(maxWidth, w)) + 0.5)
            local h = HeightFor(w)
            Quick.SetBoxText(pf.wBox, w, true)
            Quick.SetBoxText(pf.hBox, h, true)
            return w, h
        end
    elseif changed == "height" then
        local h = pf.hBox and tonumber(pf.hBox:GetText())
        if h then
            local minHeight = math.max(minH, minW / ratio)
            local maxHeight = math.min(maxH, maxW / ratio)
            h = floor(math.max(minHeight, math.min(maxHeight, h)) + 0.5)
            local w = WidthFor(h)
            Quick.SetBoxText(pf.hBox, h, true)
            Quick.SetBoxText(pf.wBox, w, true)
            return w, h
        end
    end
end

function Quick.OpenPage(pageKey, owner)
    local M = MSUF.MSUF2
    if M and type(M.MarkMenuDataDirty) == "function" then M.MarkMenuDataDirty("EDIT_MODE_ENTRY") end
    if owner then owner:Hide() end
    if MSUF.OpenOptionsFromLauncher then
        MSUF.OpenOptionsFromLauncher(pageKey)
        return
    end
    local openWindow = MSUF.Optional("MSUF_OpenStandaloneOptionsWindow")
    local openPage = MSUF.Optional("MSUF_OpenPage")
    if type(openWindow) == "function" then
        openWindow(pageKey)
    elseif type(openPage) == "function" then
        openPage(pageKey)
    elseif M and type(M.Open) == "function" then
        M.Open(pageKey)
    elseif M and type(M.SelectPage) == "function" then
        M.SelectPage(pageKey)
    end
end

function Quick.RefreshPopupFocus()
    local anyOpen = EM2.Popups and EM2.Popups.IsAnyOpen and EM2.Popups.IsAnyOpen()
    if not anyOpen then
        if EM2.State and EM2.State.SetPopupOpen then EM2.State.SetPopupOpen(false) end
        if EM2.Focus and EM2.Focus.ClearPopupFocus then EM2.Focus.ClearPopupFocus() end
    elseif EM2.Focus and EM2.Focus.RefreshPopupFocus then
        EM2.Focus.RefreshPopupFocus()
    end
    EM2.Movers.PopupsChanged()
    Quick.SyncOnlyThis()
    -- Recompute the size action, hint and Reset target after the final visibility change.
    EM2.HUD.RefreshControls()
end

--- A popup hidden by an exit listener needs no refresh: State.Exit has reset the popup and focus state.
function Quick.DeferPopupFocusRefresh()
    if EM2.State.IsActive() then EM2.State.After(Quick.RefreshPopupFocus, 0, Quick.RefreshPopupFocus) end
end

function Quick.CreateShell(name, opts)
    opts = opts or {}
    local c = Quick.RefreshPalette()
    local pf = PixelLayoutRegion(CreateFrame("Frame", name, UIParent, "BackdropTemplate"))
    pf:SetSize(opts.width or 440, opts.height or 244)
    pf:SetPoint("CENTER", UIParent, "CENTER", opts.x or 250, opts.y or 0)
    pf:SetFrameStrata(opts.strata or "FULLSCREEN_DIALOG")
    pf:SetFrameLevel(opts.frameLevel or 900)
    PixelLayoutRegion(pf, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    pf:SetBackdropColor(c.panelBg[1], c.panelBg[2], c.panelBg[3], 0.96)
    pf:SetBackdropBorderColor(c.panelEdge[1], c.panelEdge[2], c.panelEdge[3], 0.95)
    if Menu2Style.Shell then Menu2Style.Shell(pf) end
    pf:EnableMouse(true)
    if pf.SetPropagateMouseClicks then pf:SetPropagateMouseClicks(false) end
    pf:SetScript("OnMouseDown", function() end)
    pf:SetScript("OnMouseUp", function() end)
    pf:SetMovable(true)
    pf:SetClampedToScreen(true)
    pf:RegisterForDrag("LeftButton")
    local blocker = opts.blocker or Quick.BlockConfigCombatLocked
    pf:SetScript("OnDragStart", function(s) if not blocker() then s:StartMoving() end end)
    pf:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)

    pf._titleFS = SetReadableSize(FS(pf, "section", c.white), 18)
    pf._titleFS:SetPoint("TOPLEFT", pf, "TOPLEFT", 20, -20)
    if opts.title then pf._titleFS:SetText(Tr(opts.title)) end
    if opts.liveStatus then Quick.AddLiveStatus(pf, opts.liveStatus == true and "Changes apply live" or opts.liveStatus) end

    local menu = MSUF.MSUF2
    local close = menu and menu.CreateWindowControlButton and menu.CreateWindowControlButton(pf, "close")
    if close then
        close:SetScript("OnClick", function() pf:Hide() end)
        KeepMenu2Skin(close)
    else
        close = (Menu2Style.CloseButton and Menu2Style.CloseButton(pf, function() pf:Hide() end))
            or Quick.Button(pf, "x", 24, 24, function() pf:Hide() end, opts)
    end
    FinishQuickButton(close, opts)
    close:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -12, -12)

    if opts.subtitle then
        pf._subtitleFS = SetReadableSize(FS(pf, "body", c.muted), 13)
        pf._subtitleFS:SetPoint("TOPLEFT", pf._titleFS, "BOTTOMLEFT", 0, -8)
        pf._subtitleFS:SetText(Tr(opts.subtitle))
    end

    pf:EnableKeyboard(true)
    pf:SetScript("OnKeyDown", function(s, key)
        local ctrl = IsControlKeyDown and IsControlKeyDown()
        if key == "ESCAPE" then
            if s.SetPropagateKeyboardInput then s:SetPropagateKeyboardInput(false) end
            s:Hide()
        elseif ctrl and key == "Z" then
            if s.SetPropagateKeyboardInput then s:SetPropagateKeyboardInput(false) end
            if EM2.Undo then EM2.Undo.DoUndo() end
            if s._refreshUndoRedo then s._refreshUndoRedo() end
        elseif ctrl and (key == "Y" or key == "R") then
            if s.SetPropagateKeyboardInput then s:SetPropagateKeyboardInput(false) end
            if EM2.Undo then EM2.Undo.DoRedo() end
            if s._refreshUndoRedo then s._refreshUndoRedo() end
        elseif s.SetPropagateKeyboardInput then
            s:SetPropagateKeyboardInput(true)
        end
    end)
    -- Reset here, not during Hide: Escape must not also reach the game.
    pf:HookScript("OnShow", function(s)
        if s.SetPropagateKeyboardInput then s:SetPropagateKeyboardInput(true) end
        Quick.DeferPopupFocusRefresh()
    end)
    pf:HookScript("OnHide", function(s)
        if opts.hoverSource and EM2.Focus and EM2.Focus.ClearHover then EM2.Focus.ClearHover(opts.hoverSource) end
        if opts.onHide then opts.onHide(s) end
        Quick.DeferPopupFocusRefresh()
    end)
    pf:Hide()
    return pf
end

--- Small placement adapters for quick popups. They deliberately do not hide the
--- underlying Quick.Button/ValuePair behavior; they only remove repeated
--- SetPoint boilerplate from popup files.
function Quick.ButtonAt(parent, text, x, y, w, h, onClick, opts)
    local b = Quick.Button(parent, text, w, h or 32, onClick, opts)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return b
end

--- Sets an already translated caption. The plain button keeps it in _label;
--- the menu-styled one (Menu2Style.Button) in _msuf2Label, set through its own SetText.
function Quick.SetButtonText(button, text)
    if not button then return end
    if button._label then
        if button._label.SetText then button._label:SetText(text or "") end
    elseif button._msuf2Label and button.SetText then
        button:SetText(text or "", true)
    end
end

function Quick.MenuButtonAt(parent, text, x, y, w, h, entries, onSelect, opts)
    -- Compact dropdown used by quick EditMode popups. The host supplies declarative
    -- entries and the copy/apply callback; this helper owns only popup chrome and
    -- hover-close behaviour so individual popups do not rebuild small menus by hand.
    opts = opts or {}
    local btn = Quick.ButtonAt(parent, text, x, y, w, h or 32, nil, opts.buttonOpts)
    local c = opts.palette or Quick.RefreshPalette()
    local menu = PixelLayoutRegion(CreateFrame("Frame", nil, UIParent, "BackdropTemplate"))
    menu:SetFrameStrata(opts.strata or "TOOLTIP")
    menu:SetFrameLevel(opts.frameLevel or 960)
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    PixelLayoutRegion(menu, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1 })
    menu:SetBackdropColor(c.panelBg[1], c.panelBg[2], c.panelBg[3], 0.98)
    menu:SetBackdropBorderColor(c.panelEdge[1], c.panelEdge[2], c.panelEdge[3], 0.95)
    if Menu2Style.Shell then Menu2Style.Shell(menu) end
    menu:Hide()

    local itemH = opts.itemHeight or 24
    local function PaintRow(item, hovered)
        local row = item and item._row or {}
        local bg = item and item._bg
        if bg then
            local highlighted = row.highlight and true or false
            local color = (hovered or highlighted) and c.btnHover or nil
            bg:SetColorTexture(color and color[1] or 0, color and color[2] or 0, color and color[3] or 0,
                hovered and 0.22 or (highlighted and 0.08 or 0))
        end
        local fs = item and item._label
        if fs then
            local color = row.highlight and c.title or c.white
            fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
            fs:SetText(Tr(row.label))
        end
    end

    local function AcquireRow(index)
        menu._items = menu._items or {}
        local item = menu._items[index]
        if item then return item end
        item = PixelLayoutRegion(CreateFrame("Button", nil, menu))
        item:SetSize(w - 4, itemH)
        item:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -(3 + (index - 1) * itemH))
        item._bg = PixelLayoutRegion(item:CreateTexture(nil, "BACKGROUND"))
        item._bg:SetAllPoints()
        item._label = CreateText(item, "caption", c.white)
        item._label:SetPoint("LEFT", 8, 0)
        item:SetScript("OnEnter", function(self) PaintRow(self, true) end)
        item:SetScript("OnLeave", function(self) PaintRow(self, false) end)
        item:SetScript("OnClick", function(self)
            local row = self._row
            if not row then return end
            menu:Hide()
            if onSelect then onSelect(row, btn, menu) end
            if opts.flashSelection ~= false and Menu2Style.SetButtonText then
                Menu2Style.SetButtonText(btn, row.label)
                C_Timer.After(opts.flashSeconds or 1.2, function() Menu2Style.SetButtonText(btn, text) end)
            end
        end)
        menu._items[index] = item
        return item
    end

    local function BuildRows()
        -- Singleton popups can change source between openings, so resolve
        -- function-backed entries every time while reusing the row frames.
        local rows = type(entries) == "function" and entries() or entries or {}
        menu:SetSize(w, #rows * itemH + 8)
        for i = 1, #rows do
            local item = AcquireRow(i)
            item._row = rows[i]
            PaintRow(item, false)
            item:Show()
        end
        for i = #rows + 1, #(menu._items or {}) do
            local item = menu._items[i]
            item._row = nil
            item:Hide()
        end
    end
    btn:SetScript("OnClick", function()
        if menu:IsShown() then
            menu:Hide()
            return
        end
        BuildRows()
        menu._closeTimer = nil
        menu:ClearAllPoints()
        menu:SetPoint(opts.point or "TOP", btn, opts.relativePoint or "BOTTOM", opts.offsetX or 0, opts.offsetY or -3)
        menu:Show()
    end)
    menu:SetScript("OnUpdate", function(self)
        if not self:IsShown() then return end
        -- _msufPadHeld: the gamepad navigation (Game/Forever/PadNavigation.lua)
        -- is using the list, so the pointer is not on it; that ends with the Gamepad UI.
        if btn:IsMouseOver() or self:IsMouseOver()
            or (self._msufPadHeld and MSUF.PadNavigation.IsGamepadUI()) then
            self._closeTimer = nil
        else
            if not self._closeTimer then self._closeTimer = GetTime() + (opts.closeDelay or 0.35)
            elseif GetTime() >= self._closeTimer then self:Hide() end
        end
    end)
    if parent and parent.HookScript then parent:HookScript("OnHide", function() menu:Hide() end) end
    btn._menu = menu
    return btn, menu
end

function Quick.ToggleAt(parent, text, x, y, w, h, onClick, opts)
    local b = Quick.ToggleButton(parent, text, w, h or 32, onClick, opts)
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    return b
end

function Quick.ValuePairAt(owner, parent, x, y, label1, key1, cb1, label2, key2, cb2, opts)
    opts = opts or {}
    opts.x = x or opts.x or 0
    return Quick.ValuePair(owner, parent, y, label1, key1, cb1, label2, key2, cb2, opts)
end

function Quick.SingleValueAt(owner, parent, x, y, label, key, cb, opts)
    opts = opts or {}
    opts.x = x or opts.x or 0
    return Quick.SingleValue(owner, parent, y, label, key, cb, opts)
end

--- One greyed-row reason line (N12). Clickable lines ("Set in <source> ›")
--- lead to the setting; the others are plain words. Hidden without a reason.
function Quick.ReasonLine(parent, onClick)
    local c = Quick.RefreshPalette()
    local line = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    line:SetSize(380, 20)
    line._label = SetReadableSize(CreateText(line, "caption", c.muted), 13)
    line._label:SetPoint("LEFT", line, "LEFT", 0, 0)
    line._label:SetJustifyH("LEFT")
    line:SetScript("OnClick", function(self) if self._msufClickable and onClick then onClick(self) end end)
    function line:SetReason(text, clickable)
        self._msufClickable = clickable == true
        local color = self._msufClickable and c.title or c.muted
        self._label:SetTextColor(color[1], color[2], color[3], color[4] or 1)
        self._label:SetText(text or "")
        self:EnableMouse(self._msufClickable)
        self:SetShown(text ~= nil and text ~= "")
    end
    line:Hide()
    return line
end

--- Popups whose footer carries "Reset position"; the toolbar's Reset follows the shown one.
local resetPopups = {}

--- Greys the footer reset. The mouse stays on it so its tooltip can say why.
function Quick.SetResetState(pf, enabled, reason)
    local btn = pf and pf._resetPosBtn
    if not btn then return end
    btn._msufResetEnabled = enabled ~= false
    btn._msufReason = enabled == false and reason or nil
    btn:SetAlpha(enabled == false and 0.4 or 1)
end

--- The footer's "Reset position", clicked on the popup or through the toolbar's Reset.
function Quick.ResetPopupPosition(pf)
    local btn = pf and pf._resetPosBtn
    if not (btn and pf._onResetPosition) or btn._msufResetEnabled == false then return false end
    pf._onResetPosition(pf)
    if pf._refreshUndoRedo then pf._refreshUndoRedo() end
    return true
end

function Quick.ShownResetPopup()
    for i = 1, #resetPopups do
        local pf = resetPopups[i]
        if pf:IsShown() and pf._resetPosBtn:IsShown() then return pf end
    end
    return nil
end

--- Every popup footer's "Only show this", lit while just the edited frame shows,
--- switched on here or with the toolbar's "Selected only".
local onlyThisButtons = {}
--- Popups narrower than this have no room beside Redo: the toggle takes a row
--- above the footer, and the popup adds ONLY_THIS_ROW to its height for it.
local WIDE_FOOTER = 540
Quick.ONLY_THIS_ROW = 40

function Quick.SyncOnlyThis()
    local single = EM2.Movers.SelectionOnly()
    for i = 1, #onlyThisButtons do
        local btn = onlyThisButtons[i]
        if btn._checked ~= single then btn:SetCheckedVisual(single) end
    end
end

--- Shared bottom footer: compact history, "Only show this", reset, and a Close action distinct from the toolbar's Done. Keeps every quick popup
--- on the same Menu2 visual system and behavior. The host popup supplies:
---   opts.onResetPosition  -> called when "Reset position" is clicked
---   opts.onDone           -> optional callback before the popup closes
---   opts.y                -> TOPLEFT y of the footer row (negative, from top)
--- Exposes pf._refreshUndoRedo() to re-evaluate Undo/Redo enabled state, and
--- calls it after the row is built and whenever the popup is shown.
function Quick.AddFooterControls(pf, opts)
    if not pf then return end
    opts = opts or {}
    local btnOpts = opts.buttonOpts or { hoverWash = true, hoverKey = "_msufEM2FooterHoverWash" }
    local y = opts.y or -206

    local divider = PixelLayoutRegion(pf:CreateTexture(nil, "ARTWORK"))
    divider:SetColorTexture(0.18, 0.34, 0.56, 0.34)
    divider:SetHeight(1)
    divider:SetWidth(math.max(1, (pf:GetWidth() or 440) - 40))
    if opts.anchor == "BOTTOM" then
        divider:SetPoint("BOTTOM", pf, "BOTTOM", 0, (opts.bottomGap or 12) + 40)
    else
        divider:SetPoint("TOP", pf, "TOP", 0, y + 12)
    end
    pf._footerDivider = divider

    local function SetEnabled(btn, enabled)
        if not btn then return end
        btn:EnableMouse(enabled and true or false)
        btn:SetAlpha(enabled and 1 or 0.4)
    end

    local undoBtn = Quick.Button(pf, "", 38, 30, function()
        if EM2.Undo then EM2.Undo.DoUndo() end
        if pf._refreshUndoRedo then pf._refreshUndoRedo() end
    end, btnOpts)
    if opts.anchor == "BOTTOM" then
        --- Anchor to the bottom so popups with a dynamic height keep the footer
        --- pinned above the bottom edge. Leaves the bottom-right scale grip clear.
        undoBtn:SetPoint("BOTTOMLEFT", pf, "BOTTOMLEFT", 20, opts.bottomGap or 12)
    else
        undoBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", 20, y)
    end

    local redoBtn = Quick.Button(pf, "", 38, 30, function()
        if EM2.Undo then EM2.Undo.DoRedo() end
        if pf._refreshUndoRedo then pf._refreshUndoRedo() end
    end, btnOpts)
    redoBtn:SetPoint("TOPLEFT", undoBtn, "TOPRIGHT", 8, 0)
    Quick.AttachIcon(undoBtn, MEDIA .. "msuf_history_undo_red.png", 17)
    Quick.AttachIcon(redoBtn, MEDIA .. "msuf_history_redo_green.png", 17)

    local function AddTooltip(button, label)
        if not (button and button.HookScript) then return end
        button:HookScript("OnEnter", function(self)
            local text = self._msufReason or label
            if not (text and GameTooltip) then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(Tr(text), 0.86, 0.92, 1.00)
            GameTooltip:Show()
        end)
        button:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end

    local width = pf:GetWidth() or 440
    local wide = width >= WIDE_FOOTER
    local onlyBtn = Quick.ToggleButton(pf, "Only show this", wide and 146 or width - 40, 30, function(checked)
        EM2.Movers.SetSelectionOnly(checked, true)
    end, { hoverWash = true, hoverKey = btnOpts.hoverKey, sync = Quick.SyncOnlyThis })
    if wide then onlyBtn:SetPoint("LEFT", redoBtn, "RIGHT", 8, 0)
    else onlyBtn:SetPoint("BOTTOMLEFT", undoBtn, "TOPLEFT", 0, 20) end
    AddTooltip(onlyBtn, "Dims everything else while a popup is open.\nYour layout stays unchanged.")
    pf._onlyThisBtn = onlyBtn
    onlyThisButtons[#onlyThisButtons + 1] = onlyBtn

    if opts.onResetPosition then
        local resetBtn = Quick.Button(pf, "Reset position", 142, 30, function() Quick.ResetPopupPosition(pf) end, btnOpts)
        resetBtn:SetPoint("BOTTOM", pf, "BOTTOM", 0, opts.bottomGap or 12)
        if opts.anchor ~= "BOTTOM" then
            resetBtn:ClearAllPoints()
            resetBtn:SetPoint("TOP", pf, "TOP", 0, y)
        end
        pf._resetPosBtn, pf._onResetPosition = resetBtn, opts.onResetPosition
        AddTooltip(resetBtn)
        resetPopups[#resetPopups + 1] = pf
    end

    local doneBtn = Quick.Button(pf, opts.doneLabel or "Close", 118, 30, function()
        if opts.onDone then opts.onDone(pf) end
        if pf:IsShown() then pf:Hide() end
    end, { variant = "primary", hoverWash = true, hoverKey = "_msufEM2DoneHoverWash" })
    if opts.anchor == "BOTTOM" then
        doneBtn:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -20, opts.bottomGap or 12)
    else
        doneBtn:SetPoint("TOPRIGHT", pf, "TOPRIGHT", -20, y)
    end
    if wide and pf._resetPosBtn then
        pf._resetPosBtn:ClearAllPoints()
        pf._resetPosBtn:SetPoint("RIGHT", doneBtn, "LEFT", -8, 0)
    end

    pf._undoBtn, pf._redoBtn, pf._doneBtn = undoBtn, redoBtn, doneBtn

    AddTooltip(undoBtn, "Undo")
    AddTooltip(redoBtn, "Redo")
    function pf._refreshUndoRedo()
        SetEnabled(undoBtn, EM2.Undo and EM2.Undo.CanUndo())
        SetEnabled(redoBtn, EM2.Undo and EM2.Undo.CanRedo())
    end
    pf._refreshUndoRedo()
    pf:HookScript("OnShow", function() if pf._refreshUndoRedo then pf._refreshUndoRedo() end end)
    return undoBtn, redoBtn
end

Factory.Colors = C
Factory.RefreshPalette = RefreshPalette
Factory.FontString = FS
Factory.WhiteTexture = W8
Factory.Tr = Tr
Factory.BlockConfigCombatLocked = BlockConfigCombatLocked
Factory.RefreshUFPreview = RefreshUFPreview
