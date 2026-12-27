--- ============================================================================
--- MSUF_Widgets.lua
--- Minimal widget helpers for Midnight Simple Unit Frames.
--- Phase 7: Legacy dropdown factory (MSUF_DD_*) and modern dropdown system
--- removed - zero external callers after Widget SDK migration.
--- ============================================================================
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/UI/MSUF_Widgets.lua")
local ExportPublic = MSUF.ExportPublic

--- Shared UI primitives used by Menu2 and Edit Mode.
--- Keep this layer independent from Menu2 load order: Edit Mode loads first.
local UI = MSUF.UI or {}
MSUF.UI = UI
ExportPublic("MSUF_UI", UI)

local W8 = "Interface\\Buttons\\WHITE8X8"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local EXPRESSWAY_REGULAR = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway Regular.ttf"
local EXPRESSWAY_SEMIBOLD = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway SemiBold.ttf"
local max = math.max
local SetFontChecked = MSUF.Require("MSUF_SetFontChecked", "Shell/UI/MSUF_Widgets.lua")
local SkinButton = MSUF.Require("MSUF_SkinButton", "Shell/UI/MSUF_Widgets.lua")

-- One shared type scale for Menu2 and Edit Mode. Preview content may use the
-- micro token, but configurable unit-frame text remains outside this system.
UI.fontSizes = {
    micro = 9,
    caption = 11,
    supporting = 11,
    body = 13,
    control = 13,
    card = 13,
    accordion = 15,
    section = 15,
    heading = 17,
    hero = 21,
}
UI.fontWeights = UI.fontWeights or {
    micro = "regular",
    caption = "regular",
    supporting = "regular",
    body = "regular",
    control = "regular",
    card = "semibold",
    accordion = "regular",
    section = "semibold",
    heading = "semibold",
    hero = "semibold",
}
UI.spacing = {
    hairline = 1,
    optical = 2,
    xs = 4,
    sm = 8,
    md = 12,
    lg = 16,
    xl = 24,
    xxl = 32,
}
function UI.Space(role, fallback)
    local value = type(role) == "string" and UI.spacing[role] or tonumber(role)
    return tonumber(value) or tonumber(fallback) or UI.spacing.sm
end
ExportPublic("MSUF_SPACING", UI.spacing)
ExportPublic("MSUF_Space", UI.Space)
local FONT_SIZE_ORDER = { 9, 11, 13, 15, 17, 21 }
function UI.FontSize(role, fallback)
    local size = type(role) == "string" and UI.fontSizes[role] or tonumber(role)
    return tonumber(size) or tonumber(fallback) or UI.fontSizes.body
end
function UI.NormalizeFontSize(size)
    size = tonumber(size) or UI.fontSizes.body
    local best, bestDistance = FONT_SIZE_ORDER[1], math.huge
    for i = 1, #FONT_SIZE_ORDER do
        local candidate = FONT_SIZE_ORDER[i]
        local distance = math.abs(size - candidate)
        -- Prefer the larger token on an exact tie so 10/12/16/20 do not
        -- become less readable while the old Blizzard font objects migrate.
        if distance < bestDistance or (distance == bestDistance and candidate > best) then
            best, bestDistance = candidate, distance
        end
    end
    return best
end
function UI.ApplyFontSize(fs, roleOrSize, fontPath, flags)
    if not (fs and fs.SetFont) then return fs end
    local currentFont, _, currentFlags
    if fs.GetFont then currentFont, _, currentFlags = fs:GetFont() end
    fs:SetFont(fontPath or currentFont or FONT, UI.FontSize(roleOrSize), flags or currentFlags or "")
    return fs
end

local function NormalizeFontPath(path)
    return type(path) == "string" and path:gsub("/", "\\"):lower() or ""
end

function UI.ResolveRoleFontPath(fontPath, role)
    if type(fontPath) ~= "string" or fontPath == "" then return fontPath end
    if UI.fontWeights[role] ~= "semibold" then return fontPath end
    local normalized = NormalizeFontPath(fontPath)
    if normalized == NormalizeFontPath(EXPRESSWAY_REGULAR)
        or normalized:match("\\expressway regular%.ttf$") then
        return EXPRESSWAY_SEMIBOLD
    end
    return fontPath
end

function UI.ResolveConfiguredFontPath(role, fallback, size, flags)
    local db = MSUF_DB
    local general = type(db) == "table" and db.general or nil
    local key = type(general) == "table" and general.menuFontKey or nil
    local path = type(key) == "string" and key ~= "" and key or fallback or FONT
    if type(path) == "string" and not (path:find("\\", 1, true) or path:find("/", 1, true)) then
        path = MSUF.Require("MSUF_ResolveFontKeyPath", "Shell/UI/MSUF_Widgets.lua")(path, size, flags) or path
    end
    path = MSUF.Require("MSUF_ResolveSafeFontPath", "Shell/UI/MSUF_Widgets.lua")(path, size, flags, key) or path
    return UI.ResolveRoleFontPath(path, role)
end

function UI.ApplyFontRole(fs, role, fallback, flags)
    if not (fs and fs.SetFont) then return fs end
    role = type(role) == "string" and role or "body"
    local currentFont, _, currentFlags
    if fs.GetFont then currentFont, _, currentFlags = fs:GetFont() end
    local size = UI.FontSize(role)
    local fontPath = UI.ResolveConfiguredFontPath(role, fallback or currentFont or FONT, size, flags or currentFlags or "")
    local applied = SetFontChecked(fs, fontPath or fallback or currentFont or FONT, size, flags or currentFlags or "")
    if not applied and fontPath ~= fallback and fallback then
        SetFontChecked(fs, fallback, size, flags or currentFlags or "")
    end
    return fs
end

UI.colors = UI.colors or {
    bg = { 0.030, 0.040, 0.075, 0.965 },
    popup = { 0.008, 0.012, 0.022, 0.950 },
    card = { 0.038, 0.046, 0.072, 0.955 },
    border = { 0.105, 0.130, 0.220, 0.620 },
    borderSoft = { 0.105, 0.130, 0.220, 0.320 },
    text = { 0.880, 0.910, 1.000, 1.000 },
    muted = { 0.690, 0.735, 0.840, 0.900 },
    dim = { 0.500, 0.580, 0.720, 0.860 },
    accent = { 0.180, 0.720, 0.900, 1.000 },
    checkActive = { 0.055, 0.145, 0.350, 1.000 },
    checkActiveEdge = { 0.255, 0.455, 0.835, 0.900 },
    accent2 = { 0.965, 0.760, 0.150, 1.000 },
    danger = { 0.880, 0.280, 0.280, 1.000 },
    ok = { 0.240, 0.820, 0.460, 1.000 },
    pillBase = { 0.050, 0.062, 0.105, 0.880 },
    pillHover = { 0.068, 0.084, 0.140, 0.950 },
    pillActive = { 0.120, 0.185, 0.430, 0.950 },
    pillEdge = { 0.130, 0.165, 0.290, 0.520 },
    pillEdgeHover = { 0.150, 0.280, 0.540, 0.660 },
    pillEdgeActive = { 0.210, 0.420, 0.860, 0.760 },
    navHeaderHover = { 0.357, 0.608, 1.000, 1.000 },
}

function UI.BindMenu2Theme(theme)
    if type(theme) == "table" then UI._menu2Theme = theme end
    return UI
end

function UI.GetMenu2Theme()
    if type(UI._menu2Theme) == "table" then return UI._menu2Theme end
    local m2 = MSUF.MSUF2
    local theme = type(m2) == "table" and m2.Theme
    return type(theme) == "table" and theme or nil
end

local function Tr(text)
    return MSUF.Translate(text)
end
UI.Tr = UI.Tr or Tr

-- MSUF's layer symbol, drawn by every layer shortcut (Menu2's layer sliders,
-- the Edit Mode popups, the host API): two stacked squares, the back one muted
-- and the front one in the accent colour of Menu2's theme when it is loaded.
-- Colour textures, so every font and client draws it the same.
local LAYER_SQUARES = { { "BORDER", -2, 2, "muted", 0.9 }, { "ARTWORK", 2, -2, "accent", 1 } }
local LAYER_COLORS = { muted = { 0.62, 0.70, 0.82 }, accent = { 0.42, 0.78, 1.00 } }
function UI.AddLayerSymbol(button)
    local theme = UI.GetMenu2Theme()
    local colors = theme and theme.colors or LAYER_COLORS
    local squares = {}
    for i, spec in ipairs(LAYER_SQUARES) do
        local color = colors[spec[4]] or LAYER_COLORS[spec[4]]
        local square = PixelLayoutRegion(button:CreateTexture(nil, spec[1], nil, 4), true)
        square:SetSize(9, 9)
        square:SetPoint("CENTER", button, "CENTER", spec[2], spec[3])
        square:SetColorTexture(color[1], color[2], color[3], spec[5])
        squares[i] = square
    end
    button._msuf2LayerSquares = squares
    return squares
end

function UI.Color(key, fallback)
    local theme = UI.GetMenu2Theme()
    local c = theme and theme.colors and theme.colors[key]
    return c or UI.colors[key] or fallback
end

function UI.ApplyGradient(frame, material, opts)
    if MSUF.MenuSkin and MSUF.MenuSkin.Surface(frame, material, UI.ApplyGradient, material, opts, 2) then return frame end
    local theme = UI.GetMenu2Theme()
    if theme and theme.ApplyGradient then return theme.ApplyGradient(frame, material or "card", opts) end
    if not (frame and frame.CreateTexture) then return frame end
    opts = opts or {}
    local bgKey = material == "popup" and "popup" or "card"
    local bg = UI.Color(bgKey, UI.colors[bgKey])
    local tex = frame._msufUIGradient
    if not tex then
        tex = PixelLayoutRegion(frame:CreateTexture(nil, opts.layer or "BACKGROUND", nil, opts.subLevel or 1))
        frame._msufUIGradient = tex
    end
    tex:ClearAllPoints()
    local inset = tonumber(opts.inset) or 2
    tex:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    tex:SetColorTexture(bg[1], bg[2], bg[3], (bg[4] or 1) * 0.56)
    if tex.SetBlendMode then tex:SetBlendMode("BLEND") end
    if tex.Show then tex:Show() end
    return frame
end

local function SetBackdrop(frame, bg, edge)
    if not frame then return frame end
    if frame.SetBackdrop then
        PixelLayoutRegion(frame, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
        bg = bg or UI.Color("card", UI.colors.card)
        edge = edge or UI.Color("borderSoft", UI.colors.borderSoft)
        frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
        frame:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 1)
    end
    return frame
end

function UI.ApplyMaterial(frame, material)
    if MSUF.MenuSkin and MSUF.MenuSkin.Surface(frame, material, UI.ApplyMaterial, material, nil, 5) then return frame end
    local theme = UI.GetMenu2Theme()
    if theme and theme.ApplyMaterial then return theme.ApplyMaterial(frame, material or "card") end
    local bgKey = material == "popup" and "popup" or "card"
    SetBackdrop(frame, UI.Color(bgKey, UI.colors[bgKey]), UI.Color("borderSoft", UI.colors.borderSoft))
    UI.ApplyGradient(frame, material or "card")
    return frame
end

function UI.Font(parent, template, text, color, role)
    local theme = UI.GetMenu2Theme()
    if theme and theme.Font then return theme.Font(parent, template or "GameFontHighlight", text or "", color or UI.Color("text", UI.colors.text), role) end
    local fs = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight"))
    local _, inheritedSize
    if fs.GetFont then _, inheritedSize = fs:GetFont() end
    if role then
        UI.ApplyFontRole(fs, role)
    else
        UI.ApplyFontSize(fs, UI.NormalizeFontSize(inheritedSize or UI.fontSizes.body))
    end
    fs:SetText(Tr(text or ""))
    local c = color or UI.Color("text", UI.colors.text)
    if MSUF.MenuSkin then MSUF.MenuSkin.TrackText(fs, c) end
    fs:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
    if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, 0.35) end
    return fs
end

local function CenterLabel(btn)
    local label = btn and (btn._msuf2Label or btn._label)
    if not label then return end
    label:ClearAllPoints()
    label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    if label.SetJustifyH then label:SetJustifyH("CENTER") end
end

local function FallbackButtonVisual(btn, active, hover)
    if btn._msufUIWindowAction then
        if MSUF.MenuSkin and MSUF.MenuSkin.WindowAction(btn, btn._msufUIWindowAction, FallbackButtonVisual, active, hover) then return end
    elseif MSUF.MenuSkin and MSUF.MenuSkin.Button(btn, active, hover, FallbackButtonVisual) then return end
    local fill, edge, label = btn._msufUIFill, btn._msufUIEdge, btn._label
    if not fill or not edge then return end
    local enabled = not (btn.IsEnabled and not btn:IsEnabled())
    -- Mirrors the themed painter: opt-in text-only hover leaves the pill at rest
    -- so the label is the sole hover affordance.
    local textOnlyHover = hover and btn._msuf2HoverTextAccent
    local pillHover = hover and not textOnlyHover
    local bg = active and UI.Color("pillActive", UI.colors.pillActive)
        or (pillHover and UI.Color("pillHover", UI.colors.pillHover) or UI.Color("pillBase", UI.colors.pillBase))
    local br = active and UI.Color("pillEdgeActive", UI.colors.pillEdgeActive)
        or (pillHover and UI.Color("pillEdgeHover", UI.colors.pillEdgeHover) or UI.Color("pillEdge", UI.colors.pillEdge))
    if btn._msufUIDanger then bg, br = { 0.145, 0.032, 0.050, 0.940 }, UI.Color("danger", UI.colors.danger) end
    if btn._msufUIPrimary then bg, br = { 0.160, 0.560, 0.720, 0.970 }, UI.Color("accent", UI.colors.accent) end
    if btn._msufUISuccess then bg, br = { 0.040, 0.280, 0.130, 0.950 }, UI.Color("ok", UI.colors.ok) end
    local alpha = enabled and 1 or 0.45
    fill:SetTexture(W8)
    fill:SetColorTexture(bg[1], bg[2], bg[3], (bg[4] or 1) * alpha)
    if edge.SetBackdropBorderColor then edge:SetBackdropBorderColor(br[1], br[2], br[3], (br[4] or 1) * alpha) end
    if label then
        local tc = enabled and UI.Color("text", UI.colors.text) or UI.Color("dim", UI.colors.dim)
        if enabled and textOnlyHover then
            tc = UI.Color("navHeaderHover", UI.colors.navHeaderHover)
        end
        label:SetTextColor(tc[1], tc[2], tc[3], tc[4] or 1)
    end
end

function UI.Button(parent, text, width, height, opts)
    if type(opts) == "function" then opts = { onClick = opts } end
    opts = opts or {}
    local theme = UI.GetMenu2Theme()
    local btn
    if theme and theme.Button and not opts.forceFallback then
        local btnOpts = {
            role = opts.variant,
            history = opts.skipHistory == true and false or nil,
            active = opts.active == true or nil,
        }
        btn = theme.Button(parent, text or "", width or 120, height or 24, btnOpts)
        if opts.solid then btn._msuf2SolidPill = true end
        if opts.skipHistory == true then btn._msuf2SkipHistoryCheckpoint = true end
        if opts.align == "CENTER" or opts.align == nil then CenterLabel(btn) end
        if opts.onClick then btn:SetScript("OnClick", opts.onClick) end
        if opts.solid and btn.RefreshVisual then btn:RefreshVisual() end
        return btn
    end

    btn = PixelLayoutRegion(CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil))
    btn:SetSize(width or 120, height or 24)
    if btn.SetHitRectInsets then btn:SetHitRectInsets(-2, -2, -2, -2) end
    local fill = PixelLayoutRegion(btn:CreateTexture(nil, "BACKGROUND"))
    fill:SetAllPoints()
    local edge = PixelLayoutRegion(CreateFrame("Frame", nil, btn, BackdropTemplateMixin and "BackdropTemplate" or nil))
    edge:SetAllPoints()
    edge:SetFrameLevel(max(0, (btn.GetFrameLevel and btn:GetFrameLevel() or 1) - 1))
    if edge.SetBackdrop then PixelLayoutRegion(edge, "SetBackdrop", { edgeFile = W8, edgeSize = 1 }) end
    btn._msufUIFill = fill
    btn._msufUIEdge = edge
    btn._label = UI.Font(btn, "GameFontHighlightSmall", text or "", UI.Color("text", UI.colors.text))
    btn._label:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn._msufUIDanger = opts.variant == "danger"
    btn._msufUIPrimary = opts.variant == "primary"
    btn._msufUISuccess = opts.variant == "success"
    btn._msufUIWindowAction = opts.windowAction
    if opts.windowAction then btn._msufUICloseLabel = btn._label end
    function btn:SetText(value)
        self._label:SetText(Tr(value or ""))
    end
    function btn:GetText()
        return self._label:GetText()
    end
    function btn:SetActive(active)
        self._msufUIActive = active and true or false
        FallbackButtonVisual(self, self._msufUIActive, self._msufUIHover)
    end
    btn:SetScript("OnEnter", function(self)
        self._msufUIHover = true
        FallbackButtonVisual(self, self._msufUIActive, true)
    end)
    btn:SetScript("OnLeave", function(self)
        self._msufUIHover = nil
        FallbackButtonVisual(self, self._msufUIActive, false)
    end)
    if opts.onClick then btn:SetScript("OnClick", opts.onClick) end
    FallbackButtonVisual(btn, opts.active, false)
    return btn
end

function UI.SetButtonText(btn, text)
    if not btn then return end
    if btn.SetText then
        btn:SetText(text or "")
        return
    end
    local label = btn._msuf2Label or btn._label
    if label and label.SetText then label:SetText(Tr(text or "")) end
end

function UI.StepperButton(parent, text, width, height)
    return UI.Button(parent, text or "-", width or 20, height or 22, { skipHistory = true, align = "CENTER" })
end

function UI.EditBox(editBox)
    local theme = UI.GetMenu2Theme()
    if theme and theme.CreateSuperellipseLayers and not editBox._msuf2RoundedEditFill then
        local fill, edge = theme.CreateSuperellipseLayers(editBox, "_msuf2RoundedEdit", 1, "BACKGROUND", "BORDER")
        editBox._msuf2RoundedEditFill = fill
        editBox._msuf2RoundedEditEdge = edge
        editBox._msuf2RoundedEditColor = { 0.018, 0.024, 0.050, 0.980 }
    end
    if theme and theme.SkinEditBox then return theme.SkinEditBox(editBox) end
    if MSUF.MenuSkin and MSUF.MenuSkin.Surface(editBox, "input", UI.EditBox, nil, nil, 7) then return editBox end
    return SetBackdrop(editBox, { 0.018, 0.024, 0.050, 0.980 }, UI.Color("borderSoft", UI.colors.borderSoft))
end

function UI.CloseButton(parent, onClick)
    local theme = UI.GetMenu2Theme()
    if theme and theme.CloseButton then
        local btn = theme.CloseButton(parent)
        if onClick then btn:SetScript("OnClick", onClick) end
        return btn
    end
    local btn = UI.Button(parent, "x", 24, 24, { skipHistory = true, align = "CENTER", variant = "danger", windowAction = "close", onClick = onClick })
    return btn
end

function UI.FadeIn(frame, duration, fromAlpha, toAlpha)
    local theme = UI.GetMenu2Theme()
    if theme and theme.PlayMotion then
        return theme.PlayMotion(frame, "popupIn", {
            duration = duration or 0.12,
            fromAlpha = fromAlpha or 0.84,
            toAlpha = toAlpha or 1,
        })
    end
    if not (frame and frame.CreateAnimationGroup and frame.SetAlpha) then return end
    duration = duration or 0.12
    fromAlpha = fromAlpha or 0.84
    toAlpha = toAlpha or 1
    if not frame._msufUIFadeIn then
        local ag = frame:CreateAnimationGroup()
        local anim = ag:CreateAnimation("Alpha")
        anim:SetOrder(1)
        frame._msufUIFadeIn = ag
        frame._msufUIFadeInAnim = anim
        ag:SetScript("OnFinished", function()
            if frame and frame.SetAlpha then frame:SetAlpha(toAlpha) end
        end)
        ag:SetScript("OnStop", function()
            if frame and frame.SetAlpha then frame:SetAlpha(toAlpha) end
        end)
    end
    if frame._msufUIFadeIn:IsPlaying() then frame._msufUIFadeIn:Stop() end
    frame:SetAlpha(fromAlpha)
    frame._msufUIFadeInAnim:SetFromAlpha(fromAlpha)
    frame._msufUIFadeInAnim:SetToAlpha(toAlpha)
    frame._msufUIFadeInAnim:SetDuration(duration)
    if frame._msufUIFadeInAnim.SetSmoothing then frame._msufUIFadeInAnim:SetSmoothing("OUT") end
    frame._msufUIFadeIn:Play()
end

--- Prompts for the core and the menu (the Options addon's M.ShowPrompt calls
--- these with the menu's look). Nothing here writes Blizzard's
--- StaticPopupDialogs. Outside the Gamepad UI, two-button questions that
--- Escape may cancel use Blizzard's generic dialogs (Blizzard_StaticPopup GENERIC_CONFIRMATION and
--- GENERIC_INPUT_BOX, the same on live, forever, classic, classic_era and
--- classic_anniversary): they read the text, the button labels and the
--- callbacks from a data table. Escape and the second button both run the
--- cancel callback there, and so does a dialog that finds no free frame or is
--- replaced. A prompt with one button, one Escape must not answer, or one whose
--- answer is stored (owned = true) is therefore an MSUF-owned frame, where only
--- a click or Escape answers. One data table and one frame per key keep one
--- question per key: showing a key again replaces its question, and the
--- replaced one runs no callback. The caller translates and formats the text
--- when it shows the prompt; nothing times out.
---
--- spec: text, accept / cancel (default YES / NO, DONE / CANCEL for input),
--- onAccept(text), onCancel(), showAlert, single (one button),
--- hideOnEscape (false: Escape does not answer), owned (always the owned
--- frame), input = { maxLetters = n }, canAnswer(field) (optional answer gate
--- of the owned frame; field: "onAccept" or "onCancel").
--- reload uses an owned frame with a dedicated ReloadUI accept click; in combat
--- that click prints the combat refusal and leaves the prompt open.
--- Only one reload is pending across Core and Options. A profileReload takes precedence.
--- An owned prompt with keepOpenOnAccept lets its accept handler close it.
--- style (optional): panel(parent) builds the owned frame, text(fontString)
--- styles its message, priority(frame) sets its strata and level on every
--- show, raise(dialog) lifts a generic dialog.
local promptData, promptFrames = {}, {}
local function PromptHandler(owner, field)
    return function(text)
        local handler = owner.spec[field]
        if handler then return handler(text) end
    end
end
local function GenericPromptData(key)
    local data = promptData[key]
    if data then return data end
    data = { text = "%s", referenceKey = key, spec = {} }
    data.callback = PromptHandler(data, "onAccept")
    data.cancelCallback = PromptHandler(data, "onCancel")
    promptData[key] = data
    return data
end
local function ShowGenericPrompt(key, spec, style)
    local data = GenericPromptData(key)
    data.which = spec.input and "GENERIC_INPUT_BOX" or "GENERIC_CONFIRMATION"
    data.spec, data.text_arg1 = spec, spec.text
    data.acceptText, data.cancelText, data.showAlert = spec.accept, spec.cancel, spec.showAlert
    data.maxLetters = spec.input and spec.input.maxLetters
    if spec.input then StaticPopup_ShowCustomGenericInputBox(data) else StaticPopup_ShowCustomGenericConfirmation(data) end
    local dialog = StaticPopup_FindVisible(data.which, data)
    if style and style.raise then style.raise(dialog) end
    return dialog
end
local function PromptInputText(box)
    local text = box:GetText()
    if not MSUF.Util.IsSecret(text) and text:find("%S") then return text end
end
local function PromptButtonClick(button)
    local frame = button:GetParent()
    local box, text = frame._msufPromptInput
    if box and box:IsShown() and button == frame._msufPromptButtons[1] then
        text = PromptInputText(box)
        if not text then return end
    end
    local spec = frame._msufPromptSpec
    local field = button._msufPromptField
    if spec.canAnswer and not spec.canAnswer(field) then return end
    if field ~= "onAccept" or not spec.keepOpenOnAccept then frame:Hide() end
    local handler = spec[field]
    if handler then handler(text) end
end
local function PromptBack(frame)
    if frame._msufPromptSpec.hideOnEscape ~= false then PromptButtonClick(frame._msufPromptButtons[2]) end
end
local function PromptReloadClick()
    -- Forever can block ReloadUI if the click has already closed the dialog
    -- or applied settings. Keep this click dedicated to the reload.
    if InCombatLockdown() then
        MSUF.Chat("warn", MSUF.COMBAT_REFUSAL)
        return
    end
    ReloadUI()
end
local function PromptKeyDown(frame, key)
    if InCombatLockdown() then return end
    local escape = key == "ESCAPE"
    frame:SetPropagateKeyboardInput(not escape)
    if escape then PromptBack(frame) end
end
local function DefaultPromptPanel(parent)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil))
    UI.ApplyMaterial(frame, "popup")
    frame:EnableMouse(true)
    return frame
end
-- The menu sits on DIALOG and can open after the question: a prompt stays above it.
local function DefaultPromptPriority(frame)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
end
local function BuildPromptFrame(style)
    local frame = (style and style.panel or DefaultPromptPanel)(UIParent)
    frame:SetClampedToScreen(true)
    local alert = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    alert:SetTexture("Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew")
    alert:SetSize(36, 36)
    alert:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -14)
    local text = PixelLayoutRegion(frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
    text:SetJustifyH("CENTER")
    if style and style.text then style.text(text) end
    local buttons = {}
    for index, field in ipairs({ "onAccept", "onCancel" }) do
        local button = PixelLayoutRegion(CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"))
        button:SetSize(128, 22)
        button._msufPromptField = field
        button:RegisterForClicks("LeftButtonUp")
        button:SetScript("OnClick", PromptButtonClick)
        SkinButton(button)
        buttons[index] = button
    end
    frame:SetScript("OnKeyDown", PromptKeyDown)
    frame._msufPromptAlert, frame._msufPromptText, frame._msufPromptButtons = alert, text, buttons
    frame._msufPromptPriority = style and style.priority or DefaultPromptPriority
    frame:Hide()
    local pad = MSUF.PadNavigation
    if pad then pad.Track(frame, PromptBack) end
    return frame
end
local function PaintPromptChoices(frame)
    local spec = frame._msufPromptSpec
    for index, button in ipairs(frame._msufPromptChoices or {}) do
        local choice = spec.choices and spec.choices[index]
        button:SetShown(choice ~= nil)
        if choice then
            button:SetText(choice.label)
            button:SetAlpha(spec.selectedChoice == choice.value and 1 or 0.55)
        end
    end
end
local function PromptChoiceClick(button)
    local frame = button:GetParent()
    local spec = frame._msufPromptSpec
    spec.selectedChoice = button._msufChoiceValue
    if spec.onChoice then spec.onChoice(spec.selectedChoice) end
    PaintPromptChoices(frame)
end
local function LayoutPromptChoices(frame, spec)
    if spec.choices then
        frame._msufPromptChoices = frame._msufPromptChoices or {}
        local width = (frame:GetWidth() - 36 - (#spec.choices - 1) * 8) / #spec.choices
        for index, choice in ipairs(spec.choices) do
            local button = frame._msufPromptChoices[index]
            if not button then
                button = PixelLayoutRegion(CreateFrame("Button", nil, frame, "UIPanelButtonTemplate"))
                button:SetScript("OnClick", PromptChoiceClick)
                SkinButton(button)
                frame._msufPromptChoices[index] = button
            end
            button._msufChoiceValue = choice.value
            button:SetSize(width, 22)
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 18 + (index - 1) * (width + 8), 54)
        end
    end
    PaintPromptChoices(frame)
    return spec.choices and 38 or 0
end
local function LayoutPromptInput(frame, input, offset)
    local box, accept = frame._msufPromptInput, frame._msufPromptButtons[1]
    if not input then
        if box then
            box:Hide()
            accept:SetEnabled(true)
        end
        return 0
    end
    if not box then
        box = PixelLayoutRegion(CreateFrame("EditBox", nil, frame, "BackdropTemplate"))
        frame._msufPromptInput = box
        box:EnableMouse(true)
        box:SetAutoFocus(false)
        box:SetTextInsets(8, 8, 0, 0)
        UI.ApplyFontRole(box, "body", FONT, "")
        UI.EditBox(box)
        box:SetScript("OnTextChanged", function(self) accept:SetEnabled(PromptInputText(self) ~= nil) end)
        box:SetScript("OnEnterPressed", function() PromptButtonClick(accept) end)
        box:SetScript("OnEscapePressed", function() PromptBack(frame) end)
    end
    box:ClearAllPoints()
    box:SetPoint("BOTTOM", frame, "BOTTOM", 0, 54 + offset)
    box:SetSize(frame:GetWidth() - 36, 24)
    box:SetMaxLetters(input.maxLetters or 24)
    box:SetText("")
    box:Show()
    accept:SetEnabled(false)
    return 38
end
local function LayoutPromptFrame(frame, spec)
    local text, accept, cancel = frame._msufPromptText, frame._msufPromptButtons[1], frame._msufPromptButtons[2]
    -- An explicit text width, so the string height is known before the frame
    -- has a resolved rect.
    local width, inset = spec.choices and 440 or spec.showAlert and 360 or 320, spec.showAlert and 58 or 18
    frame:SetWidth(width)
    frame._msufPromptAlert:SetShown(spec.showAlert == true)
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -18)
    text:SetWidth(width - inset - 18)
    text:SetText(spec.text)
    accept:SetText(spec.accept or (spec.input and DONE or YES))
    accept:SetScript("OnClick", spec.reload and PromptReloadClick or PromptButtonClick)
    cancel:SetText(spec.cancel or (spec.input and CANCEL or NO))
    cancel:SetShown(not spec.single)
    accept:ClearAllPoints()
    cancel:ClearAllPoints()
    if spec.single then
        accept:SetPoint("BOTTOM", frame, "BOTTOM", 0, 16)
    else
        accept:SetPoint("BOTTOMRIGHT", frame, "BOTTOM", -6, 16)
        cancel:SetPoint("BOTTOMLEFT", frame, "BOTTOM", 6, 16)
    end
    local extra = LayoutPromptChoices(frame, spec)
    extra = extra + LayoutPromptInput(frame, spec.input, extra)
    frame:SetHeight(max(spec.showAlert and 64 or 0, text:GetStringHeight() or 0) + 18 + 16 + 22 + 16 + extra)
end
local pendingReload
local function ShowFramePrompt(key, spec, style)
    local frame = promptFrames[key]
    if spec.reload and pendingReload and pendingReload ~= frame and pendingReload:IsShown() then
        if pendingReload._msufPromptSpec.profileReload and not spec.profileReload then return pendingReload end
        pendingReload:Hide()
    end
    frame = frame or BuildPromptFrame(style)
    promptFrames[key] = frame
    if spec.reload then
        pendingReload = frame
    elseif pendingReload == frame then
        pendingReload = nil
    end
    frame._msufPromptSpec = spec
    LayoutPromptFrame(frame, spec)
    frame._msufPromptPriority(frame)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", 0, -135)
    local escape = spec.hideOnEscape ~= false and not InCombatLockdown()
    frame:EnableKeyboard(escape)
    if escape then frame:SetPropagateKeyboardInput(true) end
    frame:Show()
    frame:Raise()
    return frame
end
--- Shows the prompt for `key` (see the spec above) and returns its frame.
function UI.ShowPrompt(key, spec, style)
    local data, frame = promptData[key], promptFrames[key]
    if data and data.which then StaticPopup_Hide(data.which, data) end
    -- Blizzard's generic dialogs hide SmartNavigation, so our menu would still take the pad.
    local pad = MSUF.PadNavigation
    if spec.reload or spec.single or spec.hideOnEscape == false or spec.owned or (pad and pad.IsGamepadUI()) then
        return ShowFramePrompt(key, spec, style)
    end
    if frame then frame:Hide() end
    return ShowGenericPrompt(key, spec, style)
end
--- Hides the prompt for `key` without answering it.
function UI.HidePrompt(key)
    local data, frame = promptData[key], promptFrames[key]
    if data and data.which then StaticPopup_Hide(data.which, data) end
    if frame then frame:Hide() end
end
function UI.IsPromptShown(key)
    local data, frame = promptData[key], promptFrames[key]
    if frame and frame:IsShown() then return true end
    return data ~= nil and data.which ~= nil and StaticPopup_FindVisible(data.which, data) ~= nil
end
function UI.HasOpenPrompt()
    for _, frame in pairs(promptFrames) do
        if frame and frame.IsShown and frame:IsShown() then return true end
    end
    for _, data in pairs(promptData) do
        if data and data.which and StaticPopup_FindVisible and StaticPopup_FindVisible(data.which, data) ~= nil then
            return true
        end
    end
    return false
end
