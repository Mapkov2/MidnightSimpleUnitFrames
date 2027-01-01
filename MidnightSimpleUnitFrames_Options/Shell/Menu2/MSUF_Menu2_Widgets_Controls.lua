--- Shell/Menu2/MSUF_Menu2_Widgets_Controls.lua
--- Input controls: toggles and switches, the section switch, the scope
--- override bar, sliders with their layer-overview shortcut, segments, segment
--- tabs and the text input.
---
--- Split from MSUF_Menu2_Widgets.lua; loads after the context colors.

local _, MSUF = ...
local FILE = "Shell/Menu2/MSUF_Menu2_Widgets_Controls.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local M = MSUF.MSUF2
local T = M.Theme
local W = M.Widgets
local Shared = W._Shared
local floor, max, min = math.floor, math.max, math.min
local Tr = M.TranslateText
local ThemeColor = Shared.ThemeColor
local SetSearchText = Shared.SetSearchText
local SetSearchTitle = Shared.SetSearchTitle
local RegisterSearchObject = W.RegisterSearchObject
local NextRow = W.NextRow
local AddLayerSquaresTextures = Shared.AddLayerSquaresTextures

-- A visual part of a control is no catalog record of its own.
local function MarkControlPart(part, owner)
    if M.MarkRuntimeControlComponent then M.MarkRuntimeControlComponent(part, owner)
    else part._msuf2ControlPartOf = owner end
end

local SLIDER_TEMPLATE_KEEP_KEYS, SLIDER_TEMPLATE_SUFFIXES =
    M.WordList "_msufTrack _msufTrackTop _msufTrackBottom _msufFill _msufFillGlow _msuf2Thumb _msufPeelTrack _msufPeelTrackFill",
    M.WordList "Left Middle Right Text Low High"
local IsTextureRegion = T.IsTextureRegion
-- A Blizzard template names its parts after the frame ("<name>Left"), so the
-- global is looked up by that computed name.
local function NamedChild(frame, suffix)
    local name = frame.GetName and frame:GetName()
    return name and _G[name .. suffix]
end
local function HideSliderTemplateParts(slider)
    if not slider then return end
    local thumb = slider.GetThumbTexture and slider:GetThumbTexture()
    local keep = {}
    if thumb then keep[thumb] = true end
    for i = 1, #SLIDER_TEMPLATE_KEEP_KEYS do
        local region = slider[SLIDER_TEMPLATE_KEEP_KEYS[i]]
        if region then keep[region] = true end
    end
    local regions = { slider:GetRegions() }
    for i = 1, #regions do
        local region = regions[i]
        if IsTextureRegion(region) and not keep[region] then
            if region.SetAlpha then region:SetAlpha(0) end
            if region.Hide then region:Hide() end
        end
    end
    for _, suffix in ipairs(SLIDER_TEMPLATE_SUFFIXES) do
        local region = NamedChild(slider, suffix) or slider[suffix]
        if region then
            if region.SetText then region:SetText("") end
            if region.SetAlpha then region:SetAlpha(0) end
            if region.Hide then region:Hide() end
        end
    end
end
Shared.HideSliderTemplateParts = HideSliderTemplateParts
local function PlayWidgetMotion(region, motion, opts)
    if T.PlayMotion then
        T.PlayMotion(region, motion, opts)
        return
    end
    opts = opts or {}
    if region and region.SetAlpha then region:SetAlpha(opts.toAlpha or 0) end
end
local function ClickCheckButton(button, mouseButton)
    if not button then return end
    if button.IsEnabled and not button:IsEnabled() then return end
    -- Label clicks dispatch OnClick directly, bypassing native PreClick.
    W.PlayMenuClickSound()
    T.CommitFocusedInput()
    local nextValue
    if button.SetChecked and button.GetChecked then
        nextValue = not (button:GetChecked() and true or false)
        button:SetChecked(nextValue)
    end
    local click = button.GetScript and button:GetScript("OnClick")
    if type(click) == "function" then click(button, mouseButton or "LeftButton", false) end
    if button._msuf2RefreshToggleFeedback then button:_msuf2RefreshToggleFeedback(button._msuf2ToggleHovered, button._msuf2TogglePressed) end
    if button._msuf2RefreshSwitchVisual then button:_msuf2RefreshSwitchVisual(button._msuf2SwitchHovered) end
    return nextValue
end
local function GetCheckTexture(button, getter, suffix)
    local check = button and button[getter] and button[getter](button)
    if (not check) and button and suffix then check = NamedChild(button, suffix) end
    return check
end
local function SyncCheckedTexture(button, checked, enabled, alpha)
    local check = GetCheckTexture(button, "GetCheckedTexture", "Check")
    local disabledCheck = GetCheckTexture(button, "GetDisabledCheckedTexture", "DisabledCheck")
    if not (check or disabledCheck) then return end
    checked = checked and true or false
    alpha = alpha or (enabled and 0.96 or 0.42)
    local function apply(texture)
        if not texture then return end
        if texture.SetVertexColor then texture:SetVertexColor(1, 1, 1, checked and alpha or 0) end
        if texture.SetAlpha then texture:SetAlpha(checked and alpha or 0) end
        if checked then
            if texture.Show then texture:Show() end
        elseif texture.Hide then
            texture:Hide()
        end
    end
    apply(check)
    apply(disabledCheck)
end
local function UpdateToggleProxyBounds(button)
    if not button then return end
    local label = button._msuf2Label
    local textWidth = 0
    if label and label.GetStringWidth then textWidth = tonumber(label:GetStringWidth()) or 0 end
    if textWidth <= 0 and label and label.GetText then
        local text = tostring(label:GetText() or "")
        textWidth = #text * 7
    end
    local labelWidth = label and label.GetWidth and tonumber(label:GetWidth()) or nil
    if labelWidth and labelWidth > 0 then textWidth = textWidth > 0 and min(textWidth, labelWidth) or labelWidth end
    textWidth = max(0, textWidth)
    local baseWidth = tonumber(button._msuf2ProxyBaseWidth) or 40
    local hitWidth = max(36, floor(baseWidth + textWidth + 0.5))
    local height = button._msuf2ToggleCaptionHeight or 28
    local anchor = height > 28 and "TOPLEFT" or "LEFT"
    local rowHover = button._msuf2ToggleRowHover
    if rowHover then
        rowHover:ClearAllPoints()
        rowHover:SetPoint(anchor, button, anchor, -4, 0)
        rowHover:SetSize(hitWidth, height)
        if rowHover.SetTexCoord then rowHover:SetTexCoord(0, 1, 0, 1) end
    end
    local labelHit = button._msuf2LabelHit
    if labelHit then
        labelHit:ClearAllPoints()
        labelHit:SetPoint(anchor, button, anchor, -4, 0)
        labelHit:SetSize(hitWidth, height)
    end
end
local function UseControlTexture(tex, texture)
    if not tex then return tex end
    tex:SetTexture(texture)
    tex:SetTexCoord(0, 1, 0, 1)
    if not tex._msufPixelLayoutExcluded or tex._msufPixelLayoutEnabled then PixelLayoutRegion(tex, true) end
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    return tex
end
local function ControlTexture(parent, key, layer, subLevel, texture)
    -- Excluded art from creation on: the plain wrapper would switch native
    -- rounding on only for UseControlTexture to switch it off again.
    local tex = UseControlTexture(PixelLayoutLeaf(parent:CreateTexture(nil, layer, nil, subLevel), true), texture)
    if key then parent[key] = tex end
    return tex
end
local function HideNativeCheckTexture(texture)
    if not texture then return end
    if texture.SetAlpha then texture:SetAlpha(0) end
    if texture.Hide then texture:Hide() end
end
local NATIVE_CHECK_TEXTURE_GETTERS = { "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }
local function SuppressNativeCheckChrome(self)
    for i = 1, #NATIVE_CHECK_TEXTURE_GETTERS do
        local getter = NATIVE_CHECK_TEXTURE_GETTERS[i]
        HideNativeCheckTexture(self[getter] and self[getter](self))
    end
end
--- Toggle visuals are custom-built to avoid Blizzard template art leaking into
--- Menu2 styling. State changes are still driven by CheckButton semantics.
local function RefreshToggleControl(button, hover, down)
    local refresh = button and button._msuf2RefreshToggleFeedback
    if refresh then refresh(button, hover, down) end
end
local TOGGLE_CONTROL_HOOKS = {
    PreClick = W.PlayMenuClickSound,
    OnShow = function(self)
        if T.StyleCheckmark then T.StyleCheckmark(self) end
        if self._msuf2SuppressNativeCheckChrome then self:_msuf2SuppressNativeCheckChrome() end
        if self._msuf2UpdateToggleProxyBounds then self:_msuf2UpdateToggleProxyBounds() end
        RefreshToggleControl(self)
    end,
    OnHide = function(self)
        self._msuf2ToggleHovered = nil
        self._msuf2TogglePressed = nil
        RefreshToggleControl(self)
    end,
    OnEnter = function(self)
        self._msuf2ToggleHovered = true
        RefreshToggleControl(self, true, self._msuf2TogglePressed)
    end,
    OnLeave = function(self)
        self._msuf2ToggleHovered = nil
        self._msuf2TogglePressed = nil
        RefreshToggleControl(self)
    end,
    OnMouseDown = function(self)
        T.CommitFocusedInput()
        self._msuf2TogglePressed = true
        RefreshToggleControl(self, self._msuf2ToggleHovered, true)
    end,
    OnMouseUp = function(self)
        self._msuf2TogglePressed = nil
        RefreshToggleControl(self, self._msuf2ToggleHovered)
    end,
    OnClick = function(self) RefreshToggleControl(self, self._msuf2ToggleHovered) end,
    OnEnable = function(self) RefreshToggleControl(self, self._msuf2ToggleHovered) end,
    OnDisable = function(self) RefreshToggleControl(self) end,
}
local function LabelOwner(self, key, requireEnabled)
    local btn = self and self[key]
    return (btn and not (requireEnabled and btn.IsEnabled and not btn:IsEnabled())) and btn or nil
end
-- The scripts of a label hit area act on the owning button and do nothing without
-- one (or, for clicks and presses, while the owner is disabled). Each script is
-- written out: a shared wrapper would add a call to every hover and press.
local TOGGLE_LABEL_HOOKS = {
    OnClick = function(self)
        local btn = LabelOwner(self, "_msuf2ToggleOwner", true)
        if not btn then return end
        ClickCheckButton(btn, "LeftButton")
        RefreshToggleControl(btn, true)
    end,
    OnEnter = function(self)
        local btn = LabelOwner(self, "_msuf2ToggleOwner")
        if not btn then return end
        btn._msuf2ToggleHovered = true
        RefreshToggleControl(btn, true)
    end,
    OnMouseDown = function(self)
        local btn = LabelOwner(self, "_msuf2ToggleOwner", true)
        if not btn then return end
        btn._msuf2TogglePressed = true
        RefreshToggleControl(btn, true, true)
    end,
    OnMouseUp = function(self)
        local btn = LabelOwner(self, "_msuf2ToggleOwner")
        if not btn then return end
        btn._msuf2TogglePressed = nil
        RefreshToggleControl(btn, btn._msuf2ToggleHovered)
    end,
    OnLeave = function(self)
        local btn = LabelOwner(self, "_msuf2ToggleOwner")
        if not btn then return end
        btn._msuf2ToggleHovered = nil
        btn._msuf2TogglePressed = nil
        RefreshToggleControl(btn)
    end,
}
local SWITCH_BG_ON = { 0.080, 0.280, 0.420, 0.96 }
local SWITCH_BG_OFF = { 0.014, 0.022, 0.048, 0.96 }
local SWITCH_EDGE_ON = { 0.230, 0.650, 0.880, 0.92 }
local SWITCH_EDGE_OFF = { 0.095, 0.145, 0.255, 0.82 }
local SWITCH_KNOB_ON = { 0.380, 0.760, 0.900, 1.00 }
local SWITCH_KNOB_OFF = { 0.680, 0.760, 0.940, 1.00 }
-- The literal ON family above is the tuned midnight-cyan look. With a custom
-- menu accent active, derive the ON family from the (already swapped) accent
-- token instead so switches follow the accent like every token-driven control.
local SWITCH_ACCENT_BG_ON = { 0, 0, 0, 0.96 }
local SWITCH_ACCENT_EDGE_ON = { 0, 0, 0, 0.86 }
local SWITCH_ACCENT_KNOB_ON = { 0, 0, 0, 1.00 }
local function SwitchOnColors()
    if not (T.MenuAccentActive and T.MenuAccentActive()) then
        return SWITCH_BG_ON, SWITCH_EDGE_ON, SWITCH_KNOB_ON
    end
    local a = T.colors.accent or SWITCH_EDGE_ON
    SWITCH_ACCENT_BG_ON[1], SWITCH_ACCENT_BG_ON[2], SWITCH_ACCENT_BG_ON[3] =
        a[1] * 0.16, a[2] * 0.16, a[3] * 0.16
    SWITCH_ACCENT_EDGE_ON[1], SWITCH_ACCENT_EDGE_ON[2], SWITCH_ACCENT_EDGE_ON[3] =
        a[1] * 0.78, a[2] * 0.78, a[3] * 0.78
    SWITCH_ACCENT_KNOB_ON[1], SWITCH_ACCENT_KNOB_ON[2], SWITCH_ACCENT_KNOB_ON[3] =
        min(a[1] + (1 - a[1]) * 0.35, 1), min(a[2] + (1 - a[2]) * 0.35, 1), min(a[3] + (1 - a[3]) * 0.35, 1)
    return SWITCH_ACCENT_BG_ON, SWITCH_ACCENT_EDGE_ON, SWITCH_ACCENT_KNOB_ON
end
local function PlaySwitchFeedback(button)
    if not (button and button._msuf2SwitchFlash) then return end
    local checked = button.GetChecked and button:GetChecked()
    local c = checked and T.colors.accent or (T.colors.borderSoft or T.colors.border)
    local alpha = checked and 0.28 or 0.18
    button._msuf2SwitchFlash:SetVertexColor(c[1], c[2], c[3], alpha)
    button._msuf2SwitchFlash:SetAlpha(alpha)
    PlayWidgetMotion(button._msuf2SwitchFlash, "controlFeedback", { fromAlpha = alpha, toAlpha = 0 })
end
local switchOffRehueChecked
local function RefreshSwitchVisual(button, hover)
    if not button then return end
    if MSUF.MenuSkin then MSUF.MenuSkin.TrackPaint(button, RefreshSwitchVisual) end
    if not switchOffRehueChecked then
        switchOffRehueChecked = true
        if T.MenuAccentRehueLiteral then
            T.MenuAccentRehueLiteral(SWITCH_BG_OFF)
            T.MenuAccentRehueLiteral(SWITCH_EDGE_OFF)
            T.MenuAccentRehueLiteral(SWITCH_KNOB_OFF)
        end
    end
    hover = hover or button._msuf2SwitchHovered
    local pressed = button._msuf2SwitchPressed and true or false
    local checked = button.GetChecked and button:GetChecked()
    local enabled = not button.IsEnabled or button:IsEnabled()
    T.PaintControlHover(button, button._msuf2LabelHit or button, enabled and hover)
    local motion = W.BeginSwitchMotion(button, checked)
    local onBg, onEdge, onKnob = SwitchOnColors()
    local bg = checked and onBg or SWITCH_BG_OFF
    local br = checked and onEdge or SWITCH_EDGE_OFF
    local kb = checked and onKnob or SWITCH_KNOB_OFF
    if MSUF.MenuSkin and MSUF.MenuSkin.IsActive() then
        bg = checked and T.colors.checkActive or T.colors.checkInactive
        br = checked and T.colors.checkActiveEdge or T.colors.checkInactiveEdge
        kb = checked and T.colors.title or T.colors.muted
    end
    if not enabled then bg, br, kb = T.colors.disabledSurface, T.colors.disabledEdge, T.colors.disabled end
    local mul = enabled and (pressed and 1.10 or hover and 1.08 or 1) or 1
    local alpha = enabled and 1 or 0.58
    if button._msuf2SwitchFill then button._msuf2SwitchFill:SetVertexColor(min(bg[1] * mul, 1), min(bg[2] * mul, 1), min(bg[3] * mul, 1), bg[4] * alpha) end
    if button._msuf2SwitchEdge then button._msuf2SwitchEdge:SetVertexColor(min(br[1] * mul, 1), min(br[2] * mul, 1), min(br[3] * mul, 1), br[4] * alpha) end
    local knob = button._msuf2SwitchKnob
    if knob then
        local size = button._msuf2SwitchKnobSize or 18
        local pad = button._msuf2SwitchKnobPad or 2
        knob:ClearAllPoints()
        UseControlTexture(knob, button._msuf2SwitchKnobTexture or "Interface\\Buttons\\WHITE8X8")
        knob:SetSize(size, size)
        knob:SetPoint(checked and "RIGHT" or "LEFT", button, checked and "RIGHT" or "LEFT", checked and -pad or pad, 0)
        knob:SetVertexColor(kb[1], kb[2], kb[3], kb[4] * alpha)
        if knob.SetAlpha then knob:SetAlpha(alpha) end
    end
    if button._msuf2Label and button._msuf2Label.SetTextColor then
        local tx = enabled and (hover and T.colors.title or T.colors.text) or (T.colors.disabled or T.colors.dim)
        button._msuf2Label:SetTextColor(tx[1], tx[2], tx[3], tx[4] or 1)
    end
    W.FinishSwitchMotion(motion or button._msuf2SwitchMotion, checked, not motion)
    button._msuf2SwitchPaintedChecked = checked and true or false
end
local function SetSwitchChecked(button, value)
    local checked = value and true or false
    local before = button.GetChecked and button:GetChecked()
    if button._msuf2RawSetChecked then button._msuf2RawSetChecked(button, checked) end
    if before ~= checked then PlaySwitchFeedback(button) end
    RefreshSwitchVisual(button)
end
local SWITCH_CONTROL_HOOKS = {
    PreClick = W.PlayMenuClickSound,
    OnEnter = function(self)
        self._msuf2SwitchHovered = true
        RefreshSwitchVisual(self, true)
    end,
    OnLeave = function(self)
        self._msuf2SwitchHovered = nil
        self._msuf2SwitchPressed = nil
        RefreshSwitchVisual(self)
    end,
    OnMouseDown = function(self)
        T.CommitFocusedInput()
        self._msuf2SwitchPressed = true
        RefreshSwitchVisual(self)
    end,
    OnMouseUp = function(self)
        self._msuf2SwitchPressed = nil
        RefreshSwitchVisual(self)
    end,
    OnClick = function(self) RefreshSwitchVisual(self) end,
    OnHide = function(self)
        self._msuf2SwitchHovered, self._msuf2SwitchPressed = nil, nil
        if self.UnlockHighlight then self:UnlockHighlight() end
        T.PaintControlHover(self, nil, false)
    end,
    OnEnable = RefreshSwitchVisual,
    OnDisable = function(self)
        self._msuf2SwitchHovered = nil
        self._msuf2SwitchPressed = nil
        RefreshSwitchVisual(self)
    end,
}
local SWITCH_LABEL_HOOKS = {
    OnClick = function(self)
        local btn = LabelOwner(self, "_msuf2SwitchOwner", true)
        if not btn then return end
        ClickCheckButton(btn, "LeftButton")
    end,
    OnEnter = function(self)
        local btn = LabelOwner(self, "_msuf2SwitchOwner")
        if not btn then return end
        btn._msuf2SwitchHovered = true
        RefreshSwitchVisual(btn, true)
        if btn.LockHighlight then btn:LockHighlight() end
    end,
    OnMouseDown = function(self)
        local btn = LabelOwner(self, "_msuf2SwitchOwner", true)
        if not btn then return end
        btn._msuf2SwitchPressed = true
        RefreshSwitchVisual(btn, true)
    end,
    OnMouseUp = function(self)
        local btn = LabelOwner(self, "_msuf2SwitchOwner")
        if not btn then return end
        btn._msuf2SwitchPressed = nil
        RefreshSwitchVisual(btn, btn._msuf2SwitchHovered)
    end,
    OnLeave = function(self)
        local btn = LabelOwner(self, "_msuf2SwitchOwner")
        if not btn then return end
        btn._msuf2SwitchHovered = nil
        btn._msuf2SwitchPressed = nil
        RefreshSwitchVisual(btn)
        if btn.UnlockHighlight then btn:UnlockHighlight() end
    end,
}
local function CreateControlLabelHit(section, btn, ownerKey, hooks)
    local labelHit = PixelLayoutRegion(CreateFrame("Button", nil, section))
    labelHit:EnableMouse(true)
    if labelHit.RegisterForClicks then labelHit:RegisterForClicks("LeftButtonUp") end
    labelHit:SetFrameLevel(btn:GetFrameLevel() + 2)
    labelHit[ownerKey] = btn
    for script, handler in pairs(hooks) do labelHit:SetScript(script, handler) end
    MarkControlPart(labelHit, btn)
    btn._msuf2LabelHit = labelHit
    btn._msuf2UseProxyMouse = true
    if btn.EnableMouse then btn:EnableMouse(false) end
end
local function CreateToggle(section, label, x, y, labelWidth)
    local btn = PixelLayoutRegion(CreateFrame("CheckButton", nil, section, "UICheckButtonTemplate"))
    btn._msuf2ControlKind = "toggle"
    btn._msuf2QuietCheckBox = true
    btn:SetPoint("TOPLEFT", x, y)
    btn:SetSize(28, 28)
    btn._msuf2Label = T.Font(section, "GameFontHighlightSmall", label or "", T.colors.text, "control")
    SetSearchText(btn._msuf2Label, label)
    btn._msuf2Label:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    btn._msuf2Label:SetJustifyH("LEFT")
    if not labelWidth and section and section._msuf2Width then labelWidth = max(40, (section._msuf2Width or 0) - (x or 0) - 50) end
    if labelWidth then btn._msuf2Label:SetWidth(labelWidth) end
    btn.text = btn._msuf2Label
    if T.StyleCheckmark then T.StyleCheckmark(btn) end
    btn._msuf2SuppressNativeCheckChrome = SuppressNativeCheckChrome
    btn:_msuf2SuppressNativeCheckChrome()
    local checkFillTexture = (T.media and T.media.checkBoxFill) or "Interface\\Buttons\\WHITE8X8"
    local checkEdgeTexture = (T.media and T.media.checkBoxEdge) or checkFillTexture
    local boxEdge = ControlTexture(btn, "_msuf2ToggleEdge", "BACKGROUND", -3, checkEdgeTexture)
    boxEdge:SetSize(23, 23)
    boxEdge:SetPoint("CENTER", btn, "CENTER", 0, 0)
    local boxFill = ControlTexture(btn, "_msuf2ToggleFill", "BACKGROUND", -2, checkFillTexture)
    boxFill:SetSize(21, 21)
    boxFill:SetPoint("CENTER", btn, "CENTER", 0, 0)
    local hoverFill = ControlTexture(btn, "_msuf2ToggleHoverFill", "BACKGROUND", -1, checkFillTexture)
    hoverFill:SetAllPoints(boxFill)
    hoverFill:SetVertexColor(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 1)
    hoverFill:SetAlpha(0)
    hoverFill:Hide()
    local rowHover = PixelLayoutLeaf(section:CreateTexture(nil, "BORDER", nil, 1))
    rowHover:SetTexture((T.media and T.media.superellipse) or "Interface\\Buttons\\WHITE8X8")
    if rowHover.SetTexCoord then rowHover:SetTexCoord(0, 1, 0, 1) end
    rowHover:SetVertexColor(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 1)
    rowHover:SetAlpha(0)
    rowHover:Hide()
    btn._msuf2ToggleRowHover = rowHover
    btn._msuf2UpdateToggleProxyBounds = UpdateToggleProxyBounds
    local function SetToggleHoverVisual(self, show, down)
        local tex = self._msuf2ToggleHoverFill
        local rowTex = self._msuf2ToggleRowHover
        if not tex and not rowTex then return end
        local enabled = not (self.IsEnabled and not self:IsEnabled())
        if not enabled then show = false end
        local target = show and (down and 0.160 or 0.110) or 0
        T.PaintControlHover(self, self._msuf2LabelHit or self, show)
        local rowTarget = show and (down and 0.110 or 0.075) or 0
        local c = T.colors.checkActiveEdge or T.colors.accent
        -- Both hover textures are painted inline: this runs on every hover and press.
        if tex then
            if tex.SetTexture then tex:SetTexture(checkFillTexture) end
            if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
            if tex.SetVertexColor then tex:SetVertexColor(c[1], c[2], c[3], 1) end
            tex:SetAlpha(target)
            tex:SetShown(show and true or false)
        end
        if rowTex then
            if rowTex.SetTexture then rowTex:SetTexture((T.media and T.media.superellipse) or "Interface\\Buttons\\WHITE8X8") end
            if rowTex.SetTexCoord then rowTex:SetTexCoord(0, 1, 0, 1) end
            if rowTex.SetVertexColor then rowTex:SetVertexColor(c[1], c[2], c[3], 1) end
            rowTex:SetAlpha(rowTarget)
            rowTex:SetShown(show and true or false)
        end
    end
    local function RefreshToggleFeedback(self, hover, down)
        hover = hover and true or false
        down = down and true or false
        local enabled = not (self.IsEnabled and not self:IsEnabled())
        local checked = (self.GetChecked and self:GetChecked()) and true or false
        local active = T.colors.checkActive or ThemeColor("coreSurface", { 0.014, 0.038, 0.072, 1.00 })
        local inactive = T.colors.checkInactive or ThemeColor("coreShadow", { 0.006, 0.016, 0.032, 1.00 })
        local bg = checked and active or inactive
        local br = checked
            and (T.colors.checkActiveEdge or { min(active[1] + 0.20, 1), min(active[2] + 0.31, 1), min(active[3] + 0.48, 1), 0.90 })
            or (T.colors.checkInactiveEdge or ThemeColor("coreRim", { 0.043, 0.096, 0.150, 1.00 }))
        if not enabled then bg, br = T.colors.disabledSurface, T.colors.disabledEdge end
        local bgMul = enabled and (down and 1.14 or hover and 1.08 or 1) or 1
        local borderAlpha = enabled
            and (checked and (down and 1.00 or hover and 0.96 or 0.88) or 1.00)
            or 0.30
        local alpha = enabled and 1 or 0.58
        local tx = enabled and (hover and T.colors.title or T.colors.text) or (T.colors.disabled or T.colors.dim)
        local visualKey = tostring(enabled) .. "\030" .. tostring(checked) .. "\030" .. tostring(hover) .. "\030" .. tostring(down)
            .. "\030" .. tostring(bg[1]) .. "\030" .. tostring(bg[2]) .. "\030" .. tostring(bg[3]) .. "\030" .. tostring(bg[4])
            .. "\030" .. tostring(br[1]) .. "\030" .. tostring(br[2]) .. "\030" .. tostring(br[3]) .. "\030" .. tostring(br[4])
            .. "\030" .. tostring(tx and tx[1]) .. "\030" .. tostring(tx and tx[2]) .. "\030" .. tostring(tx and tx[3]) .. "\030" .. tostring(tx and tx[4])
        if self._msuf2ToggleVisualKey == visualKey then return end
        self._msuf2ToggleVisualKey = visualKey
        if self._msuf2ToggleFill then
            local bgAlpha = checked and 0.98 or (down and 0.92 or hover and 0.86 or 0.80)
            self._msuf2ToggleFill:SetVertexColor(min(bg[1] * bgMul, 1), min(bg[2] * bgMul, 1), min(bg[3] * bgMul, 1), bgAlpha * alpha)
        end
        if self._msuf2ToggleEdge then self._msuf2ToggleEdge:SetVertexColor(br[1], br[2], br[3], borderAlpha * alpha) end
        local check = self.GetCheckedTexture and self:GetCheckedTexture()
        if check and check.SetVertexColor then check:SetVertexColor(1.000, 1.000, 1.000, enabled and 0.96 or 0.42) end
        SyncCheckedTexture(self, checked, enabled)
        SetToggleHoverVisual(self, hover and enabled, down and enabled)
        if self._msuf2Label and self._msuf2Label.SetTextColor then
            local r, g, b, a = tx[1], tx[2], tx[3], tx[4] or 1
            self._msuf2Label._msuf2TextColorR, self._msuf2Label._msuf2TextColorG = r, g
            self._msuf2Label._msuf2TextColorB, self._msuf2Label._msuf2TextColorA = b, a
            self._msuf2Label:SetTextColor(r, g, b, a)
        end
    end
    btn._msuf2RefreshToggleFeedback = RefreshToggleFeedback
    local rawSetChecked = btn.SetChecked
    btn.SetChecked = function(self, value)
        rawSetChecked(self, value and true or false)
        SyncCheckedTexture(self, value, not (self.IsEnabled and not self:IsEnabled()))
        RefreshToggleFeedback(self, self._msuf2ToggleHovered, self._msuf2TogglePressed)
    end
    for script, handler in pairs(TOGGLE_CONTROL_HOOKS) do btn:HookScript(script, handler) end
    CreateControlLabelHit(section, btn, "_msuf2ToggleOwner", TOGGLE_LABEL_HOOKS)
    btn:SetChecked(false)
    SyncCheckedTexture(btn, false, true)
    UpdateToggleProxyBounds(btn)
    RegisterSearchObject(btn, label, "toggle", { anchor = btn._msuf2Label })
    return btn
end
function W.Toggle(section, label)
    local x, y = NextRow(section, 32)
    return CreateToggle(section, label, x, y)
end
function W.ToggleAt(section, label, x, y, labelWidth)
    return CreateToggle(section, label, x or 16, y or -40, labelWidth)
end
-- literal: the label is a name the user typed and is shown as given, never looked up.
function W.SwitchAt(section, label, x, y, labelWidth, labelSide, literal)
    local switchW, switchH = 36, T.controlHeights.switchTrack
    local knobSize = 16
    local knobPad = 2
    local switchTrackTexture = (T.media and T.media.switchTrack) or (T.media and T.media.superellipse) or "Interface\\Buttons\\WHITE8X8"
    local switchKnobTexture = (T.media and T.media.switchKnob) or (T.media and T.media.sliderThumb) or (T.media and T.media.superellipse)
        or "Interface\\Buttons\\WHITE8X8"
    local btn = PixelLayoutRegion(CreateFrame("CheckButton", nil, section))
    btn._msuf2ControlKind = "toggle"
    btn:SetPoint("TOPLEFT", x or 16, y or -40)
    btn:SetSize(switchW, switchH)
    if btn.RegisterForClicks then btn:RegisterForClicks("LeftButtonUp") end
    if btn.EnableMouse then btn:EnableMouse(true) end
    local hitGrow = (T.controlHeights.switch - switchH) / 2
    if btn.SetHitRectInsets then btn:SetHitRectInsets(-2, -2, -hitGrow, -hitGrow) end
    local edge = ControlTexture(btn, "_msuf2SwitchEdge", "BACKGROUND", 0, switchTrackTexture)
    edge:SetAllPoints(btn)
    local fill = ControlTexture(btn, "_msuf2SwitchFill", "BACKGROUND", 1, switchTrackTexture)
    fill:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    local flash = ControlTexture(btn, "_msuf2SwitchFlash", "ARTWORK", 2, switchTrackTexture)
    flash:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -1)
    flash:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -1, 1)
    flash:SetVertexColor(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0)
    flash:SetAlpha(0)
    local knob = ControlTexture(btn, "_msuf2SwitchKnob", "OVERLAY", nil, switchKnobTexture)
    knob:SetSize(knobSize, knobSize)
    btn._msuf2SwitchKnobSize = knobSize
    btn._msuf2SwitchKnobPad = knobPad
    btn._msuf2SwitchKnobTexture = switchKnobTexture
    btn._msuf2ProxyBaseWidth = switchW + 12
    btn._msuf2UpdateToggleProxyBounds = UpdateToggleProxyBounds
    local side = labelSide or "RIGHT"
    local labelFS = T.Font(section, "GameFontHighlightSmall", not literal and label or "", T.colors.text, "control")
    if literal then T.SetTranslatedText(labelFS, label or "") end
    SetSearchText(labelFS, label)
    labelFS:SetJustifyH(side == "LEFT" and "RIGHT" or "LEFT")
    if not labelWidth and section and section._msuf2Width then labelWidth = max(40, (section._msuf2Width or 0) - (x or 0) - switchW - 30) end
    if labelWidth then labelFS:SetWidth(max(20, labelWidth - (side == "RIGHT" and 22 or 0))) end
    if side == "LEFT" then
        labelFS:SetPoint("RIGHT", btn, "LEFT", -8, 0)
    else
        labelFS:SetPoint("LEFT", btn, "RIGHT", 8, 0)
    end
    if side == "HIDDEN" then labelFS:Hide() end
    btn._msuf2Label = labelFS
    btn._msuf2LiteralSearchLabel = literal or nil
    btn.text = labelFS
    btn._msuf2RefreshSwitchVisual = RefreshSwitchVisual
    btn._msuf2RawSetChecked = btn.SetChecked
    btn.SetChecked = SetSwitchChecked
    for script, handler in pairs(SWITCH_CONTROL_HOOKS) do btn:HookScript(script, handler) end
    if side ~= "HIDDEN" then
        CreateControlLabelHit(section, btn, "_msuf2SwitchOwner", SWITCH_LABEL_HOOKS)
    end
    btn:SetChecked(false)
    UpdateToggleProxyBounds(btn)
    RegisterSearchObject(btn, label, "toggle", { anchor = side ~= "HIDDEN" and labelFS or btn })
    return btn
end
-- A module's master switch: the SwitchAt look at 64 x 26 with its state inside the track, on the side away from the
-- knob, and the module's name MODULE_SWITCH_GAP left of it. The caller places it by its RIGHT point.
local MODULE_SWITCH_W, MODULE_SWITCH_H, MODULE_SWITCH_KNOB, MODULE_SWITCH_PAD, MODULE_SWITCH_GAP = 64, 26, 20, 3, 10
local MODULE_SWITCH_FREE = MODULE_SWITCH_W - MODULE_SWITCH_KNOB - 2 * MODULE_SWITCH_PAD
--- The width a module switch takes, its label included.
function W.ModuleSwitchWidth(label)
    -- MeasureTabWidth pads the text by 22.
    return T.MeasureTabWidth(Tr(label), 0) - 22 + MODULE_SWITCH_GAP + MODULE_SWITCH_W
end
local function ModuleSwitchBounds(button)
    local label = button._msuf2Label
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    local textW = math.ceil(tonumber(measure(label)) or 0)
    label:SetWidth(max(1, textW + 1))
    local hit = button._msuf2LabelHit
    hit:ClearAllPoints()
    hit:SetPoint("RIGHT", button, "RIGHT", 4, 0)
    hit:SetSize(textW + MODULE_SWITCH_GAP + MODULE_SWITCH_W + 8, MODULE_SWITCH_H + 4)
end
local function PaintModuleSwitchState(button)
    local on = button:GetChecked() and true or false
    local state, c = button._msuf2ModuleState, on and T.colors.title or T.colors.muted
    T.SetTranslatedText(state, Tr(on and "On" or "Off"))
    state:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    state:ClearAllPoints()
    -- The knob sits at the right while on.
    local x = MODULE_SWITCH_PAD + MODULE_SWITCH_KNOB + MODULE_SWITCH_FREE / 2
    state:SetPoint("CENTER", button, on and "RIGHT" or "LEFT", on and -x or x, 0)
    -- A longer word ("Désactivé") would run under the knob: the knob and the track's color still tell the state.
    state:SetShown(state:GetStringWidth() <= MODULE_SWITCH_FREE - 4)
end
function W.ModuleSwitchAt(parent, label)
    local btn = W.SwitchAt(parent, label, 0, 0, 1, "LEFT")
    btn:ClearAllPoints()
    btn:SetSize(MODULE_SWITCH_W, MODULE_SWITCH_H)
    if btn.SetHitRectInsets then btn:SetHitRectInsets(-2, -2, -2, -2) end
    btn._msuf2SwitchKnobSize, btn._msuf2SwitchKnobPad = MODULE_SWITCH_KNOB, MODULE_SWITCH_PAD
    btn._msuf2Label:ClearAllPoints()
    btn._msuf2Label:SetPoint("RIGHT", btn, "LEFT", -MODULE_SWITCH_GAP, 0)
    local state = T.Font(btn, "GameFontHighlightSmall", "", T.colors.title, "control")
    btn._msuf2ModuleState = state
    local setChecked = btn.SetChecked
    btn.SetChecked = function(self, value)
        setChecked(self, value)
        PaintModuleSwitchState(self)
    end
    btn._msuf2UpdateToggleProxyBounds = ModuleSwitchBounds
    btn:SetChecked(false)
    ModuleSwitchBounds(btn)
    return btn
end
-- A section's master switch belongs to its always-visible header. Reuse the
-- same widget when lazy content builds, preserving the exact binding identity.
function W.SectionSwitch(section, label, displayLabel)
    local entry = section and section._msuf2CollapsibleEntry
    if not (entry and entry.header) then return W.SwitchAt(section, label, 16, -16) end
    if entry.featureSwitch then return entry.featureSwitch end
    local button = W.SwitchAt(entry.header, label, 0, 0, 0, "HIDDEN")
    button:ClearAllPoints()
    button:SetPoint("RIGHT", entry.header, "RIGHT", -14, 0)
    button:SetFrameLevel(entry.header:GetFrameLevel() + 3)
    local state = T.Font(entry.header, "GameFontHighlightSmall", displayLabel or "Enable", T.colors.text, "caption")
    state:SetPoint("RIGHT", button, "LEFT", -8, 0)
    local setChecked = button.SetChecked
    button.SetChecked = function(self, checked)
        checked = checked and true or false
        -- Native clicks can change GetChecked before the binding repaints.
        -- Skip settled scope refreshes only when the visual also agrees.
        if (self:GetChecked() and true or false) ~= checked or self._msuf2SwitchPaintedChecked ~= checked then
            setChecked(self, checked)
        end
    end
    button:SetChecked(false)
    entry.featureSwitch = button
    entry._msuf2FeatureSwitchLabel = state
    entry._msuf2FeatureSwitchReserve = 112
    if entry._msuf2RefreshLayout then entry._msuf2RefreshLayout() end
    if M.AddTooltip then M.AddTooltip(button, label, nil, { hook = true }) end
    return button
end
-- A scope item may carry compactText (and compactWidth). A bar built with
-- compactWhenWrapped shows those short labels for as long as the full ones
-- would need a second row, and returns to the full labels once they fit.
local function ScopeItemText(item, compact)
    return (compact and item.compactText) or item.text or item.label or tostring(item.value or "")
end
local function ScopeButtonWidth(item, overrides, compact, button)
    local text = Tr(ScopeItemText(item, compact))
    if overrides and item.value ~= "shared" then text = text .. " *" end
    local minimum = (compact and item.compactWidth) or item.width or 56
    local label = button and button._msuf2Label
    local width = T.MeasureTabWidth(text, minimum, label)
    if label and label:GetText() ~= text then
        width = math.max(width, T.MeasureTabWidth(label:GetText(), minimum, label))
    end
    return width
end
local function MeasureScopeRows(values, flow, compact, buttons)
    local startX, maxRight = flow.startX, flow.maxRight
    local x, y, rows = startX, flow.centerY, 1
    for i = 1, #values do
        local preferred = ScopeButtonWidth(values[i], flow.hasOverride, compact, buttons and buttons[i])
        if buttons then buttons[i]._msuf2FullTabWidth = preferred end
        local width = math.min(math.max(1, maxRight - startX), preferred)
        if x > startX and x + width > maxRight then
            x = startX
            y = y - flow.rowStep
            rows = rows + 1
        end
        x = x + width + flow.gap
    end
    return rows, y
end
local function MeasureScopeOverrideLayout(values, opts)
    opts = opts or {}
    values = values or opts.values or {}
    local centerY = opts.centerY or -28
    local labelX = opts.labelX or T.spacing.lg
    local labelW = opts.labelWidth or 64
    local gap = opts.gap or 8
    local buttonH = opts.buttonHeight or T.controlHeights.tab
    local rowStep = opts.rowStep or (buttonH + T.spacing.sm)
    local sectionW = opts.width or (opts.ctx and opts.ctx.width) or 720
    local maxRight = opts.maxRight or (sectionW - T.spacing.lg)
    local startX = opts.startX or (labelX + labelW + 8)
    local flow = { startX = startX, maxRight = maxRight, centerY = centerY, rowStep = rowStep, gap = gap,
        hasOverride = opts.hasOverride }
    local rows, y = MeasureScopeRows(values, flow, false)
    local compact = opts.compactWhenWrapped == true and rows > 1
    if compact then rows, y = MeasureScopeRows(values, flow, true) end
    return {
        rows = rows,
        compact = compact,
        bottomY = y - math.floor(buttonH * 0.5 + 0.5),
        centerY = centerY,
        lastRowCenterY = y,
        rowStep = rowStep,
        buttonHeight = buttonH,
        sectionWidth = sectionW,
        maxRight = maxRight,
        startX = startX,
    }
end
function W.MeasureScopeOverrideBar(values, opts)
    if type(values) == "table" and values.values and opts == nil then
        opts = values
        values = opts.values
    end
    return MeasureScopeOverrideLayout(values, opts)
end
-- Moves what a section lays out below its scope bar by dy. Only anchors on the
-- section's top edge move; a W.MoveWidget control also keeps its new offset,
-- because every page reflow places it again from that offset.
local function ShiftBelowScopeBar(section, bar, bottomY, dy)
    local skip = { [bar] = true, [bar.label] = true }
    for i = 1, #bar.buttons do skip[bar.buttons[i]] = true end
    local objects, placed, shiftedBars = { section:GetChildren() }, {}, {}
    for _, region in ipairs({ section:GetRegions() }) do objects[#objects + 1] = region end
    for i = 1, #objects do
        local object = objects[i]
        local scopeLayout = object._msuf2ScopeLayout
        if object ~= bar and scopeLayout and scopeLayout.centerY < bottomY then
            shiftedBars[#shiftedBars + 1] = object
        end
        if skip[object] then
            -- The bar's own parts are placed by the reflow.
        elseif object._msuf2ContextLayoutParent == section then
            if object._msuf2ContextLayoutY < bottomY then placed[#placed + 1] = object end
        else
            local points, below = {}, false
            for p = 1, object:GetNumPoints() do
                local point, relative, relativePoint, x, y = object:GetPoint(p)
                local top = relative == section and type(relativePoint) == "string" and relativePoint:find("^TOP") ~= nil
                if top and (y or 0) < bottomY then below = true end
                points[p] = { point, relative, relativePoint, x or 0, top and (y or 0) + dy or y or 0 }
            end
            if below then
                if object._msuf2TabY then object._msuf2TabY = nil end
                object:ClearAllPoints()
                for p = 1, #points do
                    local anchor = points[p]
                    object:SetPoint(anchor[1], anchor[2], anchor[3], anchor[4], anchor[5])
                end
            end
        end
    end
    -- After the plain anchors: MoveWidget also places each control's title.
    for i = 1, #placed do
        local widget = placed[i]
        W.MoveWidget(widget, section, widget._msuf2ContextLayoutX, widget._msuf2ContextLayoutY + dy, widget._msuf2RequestedWidth)
        if widget._msuf2HideValueBox then
            if widget.editBox then widget.editBox:Hide() end
            for _, button in ipairs(widget._msuf2StepButtons or {}) do button:Hide() end
        end
    end
    for _, shifted in ipairs(shiftedBars) do
        local layout = shifted._msuf2ScopeLayout
        local metrics = layout.metrics
        layout.centerY = layout.centerY + dy
        metrics.centerY = layout.centerY
        metrics.bottomY = metrics.bottomY + dy
        metrics.lastRowCenterY = metrics.lastRowCenterY + dy
        shifted._msuf2BottomY, shifted._msuf2LastRowCenterY = metrics.bottomY, metrics.lastRowCenterY
        shifted:SetHeight(math.abs(metrics.bottomY) + 6)
        W.RefreshSelectionMotion(shifted, true)
    end
end
-- Gives a section the height its scope bar gained or lost and lets the
-- builder that stacks it restack what follows.
local function GrowScopeSection(ctx, section, dh)
    local accordion = section._msuf2CollapsibleEntry
    if accordion and accordion.body == section then
        accordion.contentHeight = (accordion.contentHeight or section:GetHeight()) + dh
        section:SetHeight(accordion.contentHeight)
    else
        section:SetHeight(section:GetHeight() + dh)
        -- A fixed page header left the builder flow; it restores this height
        -- whenever it parks, and the header host sizes its slot from it.
        local record = section._msuf2StickyPageHeaderRecord
        if record then
            record.originalHeight = record.originalHeight + dh
            if record.active then M.RelayoutPageHeaderHost() end
            return
        end
    end
    local builders = ctx._msuf2PageBuilders or {}
    for i = 1, #builders do
        if builders[i].RequestRelayoutCollapsibles then builders[i]:RequestRelayoutCollapsibles() end
    end
end
-- Swaps a bar between its full and its short labels. Only the visible text
-- changes: the search identity of the bar keeps the full labels.
local function SetScopeBarCompact(bar, compact)
    bar._msuf2Compact = compact
    for i = 1, #bar.buttons do
        local btn = bar.buttons[i]
        btn._msuf2FullTabWidth = nil -- remeasure the new visible label at the menu scale
        local text = Tr(ScopeItemText(bar.values[i], compact))
        if btn._msuf2ScopeText then btn._msuf2ScopeText = text end
        if btn._msuf2ScopeOverride then text = text .. " *" end
        T.SetTranslatedText(btn._msuf2Label, text)
    end
end
local function PlaceScopeButtons(section, bar, startX, centerY, maxRight, rowStep, gap, hasOverride, compact, measure)
    local x, y, rows, moved = startX, centerY, 1, false
    for i = 1, #bar.buttons do
        local btn = bar.buttons[i]
        if measure then
            -- The wrapping probe just measured the full caption at this scale.
            btn._msuf2BaseWidth = not compact and btn._msuf2FullTabWidth or ScopeButtonWidth(bar.values[i], hasOverride, compact, btn)
        end
        local buttonW = math.min(math.max(1, maxRight - startX), btn._msuf2BaseWidth)
        if btn:GetWidth() ~= buttonW then
            btn:SetWidth(buttonW)
            moved = true
        end
        if x > startX and x + buttonW > maxRight then
            x = startX
            y = y - rowStep
            rows = rows + 1
        end
        if btn._msuf2TabX ~= x or btn._msuf2TabY ~= y then
            btn._msuf2TabX, btn._msuf2TabY = x, y
            btn:ClearAllPoints()
            btn:SetPoint("LEFT", section, "TOPLEFT", x, y)
            moved = true
        end
        x = x + buttonW + gap
    end
    return rows, y, moved
end
-- A retained page only reflows on a resize, so a scope bar wraps its buttons
-- again for its new width, and its section grows or shrinks by the rows it
-- gained or lost.
local function ReflowScopeBar(ctx, section, bar, layout, measure)
    local width = bar:GetWidth()
    if not measure and width == layout.width then return end
    layout.width = width
    local startX, gap, rowStep = layout.startX, layout.gap, layout.rowStep
    local maxRight = width - layout.inset
    if layout.compactWhenWrapped then
        layout.maxRight = maxRight
        local compact = MeasureScopeRows(bar.values, layout, false, bar.buttons) > 1
        if compact ~= layout.compact then
            layout.compact, measure = compact, true
            SetScopeBarCompact(bar, compact)
        end
    end
    local rows, y, moved = PlaceScopeButtons(section, bar, startX, layout.centerY, maxRight, rowStep, gap,
        layout.hasOverride, layout.compact, measure)
    local metrics, oldBottom, grow = layout.metrics, bar._msuf2BottomY, (rows - bar._msuf2Rows) * rowStep
    metrics.rows, metrics.lastRowCenterY = rows, y
    metrics.bottomY = y - math.floor(layout.buttonHeight * 0.5 + 0.5)
    metrics.sectionWidth, metrics.maxRight = width, maxRight
    bar._msuf2Rows, bar._msuf2BottomY, bar._msuf2LastRowCenterY = rows, metrics.bottomY, y
    if grow ~= 0 then bar:SetHeight(math.abs(metrics.bottomY) + 6) end
    if moved then W.RefreshSelectionMotion(bar, true) end
    if grow ~= 0 then
        ShiftBelowScopeBar(section, bar, oldBottom, -grow)
        GrowScopeSection(ctx, section, grow)
    end
end
local function RefreshScopeBarLabels(ctx, section, bar, metrics, gap, hasOverride, read)
    if type(read) ~= "function" then return false end
    local changed = false
    for i = 1, #bar.buttons do
        local item, btn = bar.values[i], bar.buttons[i]
        if item and btn then
            local nextText = Tr(read(item.value) or item.value or "")
            local prevText = item.text ~= nil and item.text or item.label
            if nextText ~= prevText or (item.label ~= nil and nextText ~= item.label) then
                item.text = nextText
                if item.label ~= nil then item.label = nextText end
                if btn._msuf2ScopeText then btn._msuf2ScopeText = nextText end
                local shown = btn._msuf2ScopeOverride and (nextText .. " *") or nextText
                if btn._msuf2Label then T.SetTranslatedText(btn._msuf2Label, shown)
                elseif btn.SetText then btn:SetText(shown) end
                changed = true
            end
        end
    end
    if changed then
        if bar._msuf2ScopeLayout then
            ReflowScopeBar(ctx, section, bar, bar._msuf2ScopeLayout, true)
        else
            local rows, y = PlaceScopeButtons(section, bar, metrics.startX, metrics.centerY, metrics.maxRight,
                metrics.rowStep, gap, hasOverride, bar._msuf2Compact, true)
            local bottomY = y - math.floor(metrics.buttonHeight * 0.5 + 0.5)
            metrics.rows, metrics.lastRowCenterY, metrics.bottomY = rows, y, bottomY
            bar._msuf2Rows, bar._msuf2BottomY, bar._msuf2LastRowCenterY = rows, bottomY, y
            bar:SetHeight(math.abs(bottomY) + 6)
            W.RefreshSelectionMotion(bar, true)
        end
    end
    return changed
end
function W.ScopeOverrideBar(ctx, section, opts)
    opts = opts or {}
    local values = opts.values or {}
    local hasOverride = type(opts.hasOverride) == "function" and opts.hasOverride or nil
    local centerY = opts.centerY or -28
    local labelX = opts.labelX or T.spacing.lg
    local labelW = opts.labelWidth or 64
    local gap = opts.gap or 8
    local buttonH = opts.buttonHeight or T.controlHeights.tab
    local sectionW = opts.width or section._msuf2Width or (ctx and ctx.width) or (section.GetWidth and section:GetWidth()) or 720
    local maxRight = opts.maxRight or (sectionW - T.spacing.lg)
    local startX = opts.startX or (labelX + labelW + 8)
    local rowStep = opts.rowStep or (buttonH + T.spacing.sm)
    local metrics = MeasureScopeOverrideLayout(values, {
        centerY = centerY,
        labelX = labelX,
        labelWidth = labelW,
        gap = gap,
        buttonHeight = buttonH,
        rowStep = rowStep,
        width = sectionW,
        maxRight = maxRight,
        startX = startX,
        hasOverride = hasOverride,
        compactWhenWrapped = opts.compactWhenWrapped,
    })
    local label = T.Font(section, opts.labelFont or "GameFontHighlightSmall", opts.label or "Editing:", opts.labelColor or T.colors.text, "control")
    SetSearchText(label, opts.label or "Editing:")
    RegisterSearchObject(label, opts.label or "Editing:", "text")
    label:SetPoint("LEFT", section, "TOPLEFT", labelX, centerY)
    label:SetWidth(labelW)
    label:SetJustifyH("LEFT")
    local bar = PixelLayoutRegion(CreateFrame("Frame", nil, section))
    SetSearchTitle(bar, opts.label or "Editing:")
    RegisterSearchObject(bar, opts.label or "Editing:", "segment", { values = values })
    bar:SetPoint("TOPLEFT", section, "TOPLEFT", 0, 0)
    bar:SetSize(sectionW, math.abs(metrics.bottomY) + 6)
    bar.buttons = {}
    bar.values = values
    bar.label = label
    bar._msuf2Rows = metrics.rows
    bar._msuf2BottomY = metrics.bottomY
    bar._msuf2LastRowCenterY = metrics.lastRowCenterY
    local x, y = startX, centerY
    for i = 1, #values do
        local item = values[i]
        local preferred = ScopeButtonWidth(item, hasOverride, metrics.compact)
        local width = math.min(math.max(1, maxRight - startX), preferred)
        if x > startX and x + width > maxRight then
            x = startX
            y = y - rowStep
        end
        local btn = T.Button(section, item.text or item.label or item.value or "", width, buttonH,
            { history = false, noSearch = true, tab = true, fontRole = "control" })
        -- The logical ScopeOverrideBar owns search/catalog identity and values.
        -- Child buttons are implementation details; registering both creates
        -- duplicate/unknown controls for one selection.
        MarkControlPart(btn, bar)
        btn:SetPoint("LEFT", section, "TOPLEFT", x, y)
        btn._msuf2Value = item.value
        btn._msuf2BaseWidth = preferred
        btn._msuf2TabX, btn._msuf2TabY = x, y
        -- A scope switch the page stores in the profile stays undoable; a
        -- click on the scope already shown records nothing.
        btn:SetScript("OnClick", function(self)
            if bar:SetValue(item.value) and opts.history ~= false then
                M.CheckpointHistory(self:GetText() or "Scope", "button:" .. tostring(self))
            end
        end)
        -- Scope bars that know per-scope overrides mark a departing scope with
        -- a " *" text cue (not color alone) and say so on hover.
        if hasOverride and item.value ~= "shared" then
            btn._msuf2ScopeText = Tr(item.text or item.label or item.value or "")
            if M.AddTooltip then M.AddTooltip(btn, item.text or item.label or item.value, W.ScopeOverrideTooltipBody, { hook = true }) end
        elseif item.compactText and item.compactText ~= item.text and M.AddTooltip then
            -- A shortened label names its scope in full on hover. The title is
            -- a callback so that this hover help adds nothing to the search index.
            M.AddTooltip(btn, function() return item.text end, nil,
                { hook = true, enabled = function() return bar._msuf2Compact == true end })
        end
        bar.buttons[i] = btn
        x = x + width + gap
    end
    if metrics.compact then SetScopeBarCompact(bar, true) end
    if ctx and ctx.AddResizeCallback then
        local layout = { width = sectionW, inset = sectionW - maxRight, startX = startX, gap = gap, rowStep = rowStep,
            centerY = centerY, buttonHeight = buttonH, metrics = metrics, hasOverride = hasOverride,
            compactWhenWrapped = opts.compactWhenWrapped == true, compact = metrics.compact }
        bar._msuf2ScopeLayout = layout
        ctx:AddResizeCallback(function() ReflowScopeBar(ctx, section, bar, layout) end)
        local function Remeasure() ReflowScopeBar(ctx, section, bar, layout, true) end
        T.TrackTabLayout(bar, Remeasure, true)
        bar:HookScript("OnShow", Remeasure)
        Remeasure()
    end
    function bar:GetValue()
        if type(opts.getValue) == "function" then return opts.getValue() end
        return opts.value
    end
    function bar:SetValue(value)
        local current = self:GetValue()
        if current == value then
            self:Refresh()
            return false
        end
        W.BeginSelectionMotion(self, value)
        if type(opts.setValue) == "function" then opts.setValue(value) end
        if type(opts.onChange) == "function" then opts.onChange(value) end
        self:Refresh()
        return self:GetValue() == value
    end
    function bar:GetLayoutMetrics()
        return metrics
    end
    function bar:RefreshLabels(getText)
        return RefreshScopeBarLabels(ctx, section, self, metrics, gap, hasOverride, getText or opts.getText)
    end
    function bar:Refresh()
        if opts.getText then self:RefreshLabels() end
        local value = self:GetValue()
        for i = 1, #self.buttons do
            local btn = self.buttons[i]
            local active = btn._msuf2Value == value
            local override = false
            if hasOverride then override = hasOverride(btn._msuf2Value) and true or false end
            local nextOverride = (not active) and override or false
            if btn._msuf2Active ~= active or btn._msuf2Override ~= nextOverride then
                btn._msuf2Override = nextOverride
                btn:SetActive(active)
            end
            if btn._msuf2ScopeText and btn._msuf2ScopeOverride ~= override then
                btn._msuf2ScopeOverride = override
                if btn._msuf2Label then T.SetTranslatedText(btn._msuf2Label, override and (btn._msuf2ScopeText .. " *") or btn._msuf2ScopeText) end
            end
        end
    end
    W.AttachSelectionMotion(bar, bar.buttons, false, opts.label or "Editing:")
    M.TrackRefresh(ctx, function() bar:Refresh() end)
    return bar
end
function W.ScopeOverrideTooltipBody(button)
    return button and button._msuf2ScopeOverride and "Has its own settings" or "Same as All frames"
end

local function IsNumericLayerControl(label, minValue, maxValue)
    if tonumber(maxValue) ~= 30 or (tonumber(minValue) ~= 1 and tonumber(minValue) ~= 0) then return false end
    local text = tostring(label or ""):lower()
    if text:find("%f[%a]layer%f[%A]") then return true end
    local translatedLayer = tostring(Tr("Layer") or ""):lower()
    if translatedLayer ~= "" and translatedLayer ~= "layer" and text:find(translatedLayer, 1, true) then return true end
    local frameLevel = tostring(Tr("Frame level") or ""):lower()
    local frameLayer = tostring(Tr("Frame layer") or ""):lower()
    return text == "frame level" or text == "frame layer"
        or (frameLevel ~= "" and text == frameLevel)
        or (frameLayer ~= "" and text == frameLayer)
end

--- The one layer shortcut of the menu: MSUF's layer symbol (two stacked
--- squares) on a quiet button that opens the addon-wide 1-30 layer overview
--- (M.ShowLayerOverview) with `focus` selected. focus is what Overview.Show
--- takes: a row id, a row descriptor (its value, setter, label and related
--- rows), { settingKeys = {...} }, or { resolve = function } returning one.
function W.LayerShortcut(parent, focus, opts)
    opts = opts or {}
    local shortcut = T.Button(parent, "", opts.width or 34, opts.height or 20, { noSearch = true })
    shortcut:SetAlpha(0.58)
    shortcut._msuf2SkipHistoryCheckpoint = true
    shortcut._msuf2LayerOverviewButton = true
    shortcut._msuf2LayerFocus = focus
    AddLayerSquaresTextures(shortcut)
    shortcut:HookScript("OnEnter", function(self) self:SetAlpha(0.96) end)
    shortcut:HookScript("OnLeave", function(self) self:SetAlpha(0.58) end)
    shortcut:SetScript("OnClick", function(self) M.ShowLayerOverview(self, self._msuf2LayerFocus) end)
    shortcut:HookScript("OnHide", function(self) M.HideLayerOverviewForAnchor(self) end)
    M.AddTooltip(shortcut, opts.title or "Layer overview",
        opts.tooltip or "Shows every configurable MSUF layer on the unified 1-30 scale.", { hook = true, owner = "ANCHOR_RIGHT" })
    return shortcut
end
M.CreateLayerShortcut = W.LayerShortcut

--- The setting paths a layer slider edits right now, for the overview to find
--- its row: the one its schema resolves (selected record, resolver, custom
--- container), else every declared path ({scope} is the current group scope).
local function SchemaLayerPaths(schema)
    local write, setting = schema.write or {}, schema.setting
    local list = type(setting) == "table" and (setting.keys or setting.recordPaths) or {}
    local selected = write.selected
    local record = selected and selected.get()
    if record and record[selected.key] then return { schema.scope .. "." .. record[selected.key] } end
    local resolve = write.resolve or (type(setting) == "table" and setting.resolve)
    local resolved = resolve and resolve()
    if resolved then return { resolved } end
    local primary = schema.settingPath or (schema.meta and schema.meta.settingKey)
    if primary and M.ControlSchema.Matches(setting, primary) then return { primary } end
    local keys, container = {}, write.container
    local prefix = container and ("auras3.customContainers.perUnit." .. container.unit .. ".items." .. container.index .. ".")
    if schema.meta and schema.meta.settingKey then keys[#keys + 1] = schema.meta.settingKey end
    if type(setting) == "string" then keys[#keys + 1] = setting end
    local scope = "gf_" .. M.GroupPage.CurrentScope()
    for _, path in ipairs(list) do
        if not prefix or path:sub(1, #prefix) == prefix then keys[#keys + 1] = path:gsub("gf_{scope}", scope) end
    end
    return keys
end
-- The click asks outside the row's scope: an editor row's resolvers answer inside the one its declaration names (spec.invoke).
local function SliderLayerFocus(slider)
    return { resolve = function()
        local schema = slider._msuf2ControlSchema
        if not schema then return end
        return { settingKeys = schema.invoke and schema.invoke(SchemaLayerPaths, schema) or SchemaLayerPaths(schema) }
    end }
end

-- The first detent of controls with automatic placement is a mode, not a
-- numeric layer. Existing 0s also keep their appearance on profile refresh.
local function LayerText(value, slider)
    if value == 0 then return slider._msuf2ManualLayer and Tr("Base") or "Auto" end
end
local function LayerInput(text, slider)
    if text:lower() == "auto" and not slider._msuf2ManualLayer then return 0 end
    local value = tonumber(text)
    if not value or value < 1 or value > 30 or value ~= floor(value) then return false end
    return value
end
local function AttachLayerOverviewButton(section, slider, title, label, minValue, maxValue)
    if not (section and slider and title and IsNumericLayerControl(label, minValue, maxValue)) then return nil end
    slider._msuf2ManualLayer = minValue == 1
    slider:SetValueFormatter(LayerText)
    slider:SetValueParser(LayerInput)
    local shortcut = W.LayerShortcut(section, SliderLayerFocus(slider))
    -- An editor row keeps room above its title (Theme.editorRow.pad): the shortcut stands in the middle of the title's line there.
    if section._msuf2FieldTop then shortcut:SetPoint("RIGHT", title, "RIGHT", 0, 0)
    else shortcut:SetPoint("TOPRIGHT", title, "TOPRIGHT", 0, 2) end
    if shortcut.SetFrameLevel and slider.GetFrameLevel then shortcut:SetFrameLevel(slider:GetFrameLevel() + 4) end
    MarkControlPart(shortcut, slider)
    slider._msuf2LayerShortcutButton = shortcut
    return shortcut
end

--- Slider wraps Blizzard's slider template but hides native art and stamps
--- callbacks so profile writes only happen when the effective value changes.
local function ParseSliderInput(slider, text)
    local parsed
    if type(slider._msuf2ValueParser) == "function" then
        parsed = slider._msuf2ValueParser(text, slider)
        if parsed == false then return nil end -- Explicit rejection. Only an unhandled input gets the numeric fallback.
    end
    if parsed == nil then
        local normalized = text:match("^%s*([+-]?%d+,%d+)%s*$")
        parsed = normalized and normalized:gsub(",", ".") or text
    end
    local value = tonumber(parsed)
    if value and value > -math.huge and value < math.huge then return value end
end
--- Title and bare slider frame of one W.Slider row. The slider is unnamed: a
--- template-free Slider has no named parts, and a name per slider would leave
--- one permanent global behind for every slider ever built.
local function CreateSliderFrames(section, label, x, y, width, trackW, minVal, maxVal, step)
    local title = T.Font(section, "GameFontHighlightSmall", label or "", T.colors.text, "control")
    SetSearchText(title, label)
    title:SetPoint("TOPLEFT", x, y)
    title:SetWidth(width)
    title:SetJustifyH("LEFT")
    local slider = PixelLayoutRegion(CreateFrame("Slider", nil, section))
    slider._msuf2Title = title
    slider._msuf2ControlKind = "slider"
    RegisterSearchObject(slider, label, "slider", { anchor = title })
    -- The track stands 2 under the top of its value cluster: 22 under the title's top on a page; an editor row names its own
    -- (Theme.editorRow.fieldTop).
    slider:SetPoint("TOPLEFT", x, y - (section._msuf2FieldTop or 22) - 2)
    slider:SetSize(trackW, 24)
    if slider.EnableMouse then slider:EnableMouse(true) end
    slider:SetMinMaxValues(minVal or 0, maxVal or 1)
    slider:SetValueStep(step or 1)
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    -- Steps-per-page 0 disables the engine's own track-click jump; the press is
    -- handled entirely by the cursor-follow drag below.
    if slider.SetStepsPerPage then slider:SetStepsPerPage(0) end
    slider._msuf2CursorDrag = true
    slider._msuf2Step = step or 1
    slider._msuf2RequestedWidth = width
    return title, slider
end
--- The "-" and "+" step buttons and the value edit box beside a slider; each
--- part belongs to the slider control. They are as high as a dropdown field
--- and their text uses the "control" role, the size of checkbox labels.
local function CreateSliderValueCluster(section, slider, editW, valueH)
    local function StepButton(text)
        local btn = T.Button(section, text, 20, valueH, { noSearch = true, history = false })
        SetSearchText(btn, text)
        MarkControlPart(btn, slider)
        T.ApplyMenuFont(btn._msuf2Label, 0, "control")
        T.CenterButtonLabel(btn)
        -- The centred label keeps the width its text had before the menu font applied, narrower than the glyph: it has its button's.
        btn._msuf2Label:SetWidth(btn:GetWidth())
        return btn
    end
    local minus = StepButton("-")
    local edit = PixelLayoutRegion(CreateFrame("EditBox", nil, section, "InputBoxTemplate"))
    edit:SetSize(editW, valueH)
    edit:SetAutoFocus(false)
    edit:SetJustifyH("CENTER")
    edit:SetNumeric(false)
    T.SkinEditBox(edit)
    T.ApplyMenuFont(edit, 0, "control")
    MarkControlPart(edit, slider)
    slider.editBox = edit
    edit._msuf2CommitOnPointer = true
    local plus = StepButton("+")
    slider.minusButton = minus
    slider.plusButton = plus
    slider._msuf2StepButtons = { minus, plus }
    return minus, edit, plus
end
--- True for an edit box that got the focus in another profile: what was typed for one profile never lands in the next.
local function TypedForOtherProfile(edit)
    local profile = edit._msuf2EditProfile
    return profile ~= nil and not MSUF.ProfileRuntime.IsCurrentIdentity(profile)
end
W.TypedForOtherProfile = TypedForOtherProfile
local function CurrentSliderEdit(edit, value)
    return not TypedForOtherProfile(edit) and (edit._msuf2EditStartValue == nil or value == edit._msuf2EditStartValue)
        and (not edit._msuf2CurrentEdit or edit:_msuf2CurrentEdit())
end
--- Value edit box of a slider: Enter and focus loss commit, Escape restores.
local function WireSliderEditBox(slider, edit, FormatValue)
    local function CommitEdit(self)
        local text = self:GetText()
        if text == self._msuf2EditStartText or (slider.IsEnabled and not slider:IsEnabled()) then return end
        if not CurrentSliderEdit(self, slider:GetValue()) then return end
        local v = ParseSliderInput(slider, text)
        if v ~= nil then slider:SetValue(v) end
        self._msuf2EditStartText = text
    end
    edit:SetScript("OnEnterPressed", function(self)
        CommitEdit(self)
        self:ClearFocus()
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self._msuf2CancelCommit = true
        self:SetText(FormatValue(slider:GetValue()))
        self:ClearFocus()
        self._msuf2CancelCommit = nil
    end)
    edit:SetScript("OnEditFocusGained", function(self)
        slider._msuf2Editing = true
        self._msuf2EditStartText = self:GetText()
        self._msuf2EditStartValue = slider:GetValue()
        self._msuf2EditProfile = MSUF.ProfileRuntime.Identity()
        if self.HighlightText then self:HighlightText() end
    end)
    edit:SetScript("OnEditFocusLost", function(self)
        if slider._msuf2Editing and not self._msuf2CancelCommit then CommitEdit(self) end
        slider._msuf2Editing = nil
        self._msuf2EditStartText = nil
        self._msuf2EditStartValue = nil
        self._msuf2EditProfile = nil
        self:SetText(FormatValue(slider:GetValue()))
        if self.HighlightText then self:HighlightText(0, 0) end
    end)
end
--- Cursor drag, mouse wheel and step buttons of a slider.
local function WireSliderPointerInput(slider, minus, plus)
    local function ClampToSlider(value)
        local minV, maxV = slider:GetMinMaxValues()
        if value < minV then value = minV elseif value > maxV then value = maxV end
        local st = tonumber(slider._msuf2Step) or 1
        if st > 0 then value = minV + (floor(((value - minV) / st) + 0.5) * st) end
        if value < minV then value = minV elseif value > maxV then value = maxV end
        return value
    end
    local function StepMultiplier()
        if IsControlKeyDown and IsControlKeyDown() then return 10 end
        if IsShiftKeyDown and IsShiftKeyDown() then return 5 end
        return 1
    end
    local function StepBy(direction, wheel)
        if slider.IsEnabled and not slider:IsEnabled() then return end
        local mult = wheel and ((IsControlKeyDown and IsControlKeyDown()) and 5 or 1) or StepMultiplier()
        local amount = (tonumber(slider._msuf2Step) or 1) * mult * direction
        local value = slider:GetValue()
        if slider._msuf2Editing then
            local edit = slider.editBox
            if not CurrentSliderEdit(edit, value) then
                -- The value changed under the draft: drop it, or every further step would stop here.
                slider._msuf2Editing = nil
                edit:ClearFocus()
                return
            end
            local text = edit:GetText()
            if text ~= edit._msuf2EditStartText then
                value = ParseSliderInput(slider, text)
                if value == nil then return end
            end
            -- The step commits the result once. Blur must not save the intermediate value.
            slider._msuf2Editing = nil
            edit:ClearFocus()
        end
        -- Inherited layers step from the parent. Keep the actual Auto
        -- value for the thumb, typed numbers, direct drags and Undo.
        if value == 0 and slider._msuf2StepBase then value = slider._msuf2StepBase() end
        slider:SetValue(ClampToSlider(value + amount))
    end
    local function SliderValueFromCursor()
        if not (GetCursorPosition and slider.GetLeft and slider.GetWidth and slider.GetMinMaxValues) then return nil end
        local left = slider:GetLeft()
        local width = slider:GetWidth()
        if not left or not width or width <= 0 then return nil end
        local cursorX = GetCursorPosition()
        local scale = (slider.GetEffectiveScale and slider:GetEffectiveScale()) or 1
        if not scale or scale == 0 then scale = 1 end
        -- The inverse of T.SliderThumbX: the thumb stays under the cursor.
        local inset = T.SLIDER_THUMB_INSET
        local pct = ((cursorX / scale) - left - inset) / max(1, width - 2 * inset)
        if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
        local minV, maxV = slider:GetMinMaxValues()
        minV = tonumber(minV) or 0
        maxV = tonumber(maxV) or minV
        return ClampToSlider(minV + ((maxV - minV) * pct))
    end
    local function SetValueFromCursor()
        if slider.IsEnabled and not slider:IsEnabled() then return end
        local value = SliderValueFromCursor()
        if value ~= nil and value ~= tonumber(slider:GetValue()) then
            slider:SetValue(value)
            if slider._msuf2UpdateFill then slider:_msuf2UpdateFill() end
        end
    end
    local function StopSliderInteraction()
        if M.stopSliderDrag == StopSliderInteraction then M.stopSliderDrag, M.cursorSlider = nil, nil end
        slider:SetScript("OnUpdate", nil)
        slider._msuf2SliderActive = nil
        if type(slider._msuf2CommitSliderHistory) == "function" then slider:_msuf2CommitSliderHistory() end
        if T.StyleSlider then T.StyleSlider(slider) end
    end
    -- The styled thumb is only a texture, so the engine never runs its own
    -- thumb drag: the press must keep following the cursor until release
    -- instead of jumping once on the down-click.
    local function FollowCursorWhileHeld()
        if not slider._msuf2SliderActive or IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            StopSliderInteraction()
            return
        end
        SetValueFromCursor()
        -- This drag already has one frame callback. Apply its latest sample
        -- here without an extra timer or a frame of cursor lag.
        if M.pendingSlider == slider then M.FlushSlider() end
    end
    slider:SetScript("OnMouseDown", function(_, button)
        if button and button ~= "LeftButton" then return end
        if slider.IsEnabled and not slider:IsEnabled() then return end
        W.PlayMenuClickSound()
        T.CommitFocusedInput()
        if type(slider._msuf2BeginSliderHistory) == "function" then slider:_msuf2BeginSliderHistory() end
        slider._msuf2SliderActive = true
        M.stopSliderDrag, M.cursorSlider = StopSliderInteraction, slider
        SetValueFromCursor()
        slider:SetScript("OnUpdate", FollowCursorWhileHeld)
    end)
    slider:SetScript("OnMouseUp", function(_, button)
        if button and button ~= "LeftButton" then return end
        StopSliderInteraction()
    end)
    slider:HookScript("OnHide", StopSliderInteraction)
    slider:EnableMouseWheel(true)
    if slider.SetPropagateMouseWheel then slider:SetPropagateMouseWheel(true) end
    slider:SetScript("OnMouseWheel", function(self, delta)
        if not delta or delta == 0 then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            if self.SetPropagateMouseWheel then self:SetPropagateMouseWheel(false) end
            StepBy(delta > 0 and 1 or -1, true)
        elseif self.SetPropagateMouseWheel then
            self:SetPropagateMouseWheel(true)
        else
            local scroll = M.scrollFrame
            local handler = scroll and scroll.GetScript and scroll:GetScript("OnMouseWheel")
            if type(handler) == "function" then handler(scroll, delta) end
        end
    end)
    minus:SetScript("OnClick", function() StepBy(-1) end)
    plus:SetScript("OnClick", function() StepBy(1) end)
end
function W.Slider(section, label, minVal, maxVal, step, width)
    local x, y = NextRow(section, 48)
    local valueGap = 8
    local buttonGap = 4
    local stepButtonW = 20
    -- Reserve room for signed decimals while keeping the full row's minimum width.
    local editW = 64
    local minTrackW = 84
    local compactMinTrackW = 48
    local sliderH = 24
    -- The value cluster has the dropdown field height. Raised by half the
    -- difference, it ends with the 24-high track instead of reaching into the
    -- next 48-unit row.
    local valueH = W.DROPDOWN_FIELD_H or 26
    local valueY = floor((valueH - sliderH) / 2 + 0.5)
    local valueClusterW = valueGap + stepButtonW + buttonGap + editW + buttonGap + stepButtonW
    local compactValueClusterW = valueGap + editW
    width = width or 280
    if section and section._msuf2Width then
        local available = section._msuf2Width - x - 14
        if available > 0 and width > available then width = max(72, available) end
    end
    local title, slider = CreateSliderFrames(section, label, x, y, width,
        max(compactMinTrackW, width - valueClusterW), minVal, maxVal, step)
    slider._msuf2MinRowWidth = compactMinTrackW
    HideSliderTemplateParts(slider)
    if T.StyleSlider then T.StyleSlider(slider) end
    local minus, edit, plus = CreateSliderValueCluster(section, slider, editW, valueH)
    local function UpdateFill()
        local fill = slider._msufFill
        if not fill then return end
        local minV, maxV = slider:GetMinMaxValues()
        local span = maxV - minV
        local pct = span > 0 and ((slider:GetValue() - minV) / span) or 0
        if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
        fill:SetWidth(max(1, T.SliderThumbX(slider, pct) - 1))
        if slider._msuf2UpdateThumb then slider:_msuf2UpdateThumb() end
    end
    slider._msuf2UpdateFill = UpdateFill
    function slider:_msuf2SetLayoutWidth(totalWidth)
        totalWidth = tonumber(totalWidth) or width or 280
        self._msuf2RowWidth = totalWidth
        local tiny = totalWidth < (compactMinTrackW + compactValueClusterW)
        local compact = tiny or totalWidth < (minTrackW + valueClusterW)
        local clusterW = tiny and 0 or (compact and compactValueClusterW or valueClusterW)
        local trackMin = compact and compactMinTrackW or minTrackW
        local trackW = max(trackMin, floor(totalWidth - clusterW + 0.5))
        if title then
            title:SetWidth(max(trackW, floor(totalWidth + 0.5)))
            if title.SetJustifyH then title:SetJustifyH(self._msuf2TitleJustify or "LEFT") end
        end
        self:SetSize(trackW, sliderH)
        minus:ClearAllPoints()
        if compact then
            minus:Hide()
        else
            minus:Show()
            minus:SetPoint("LEFT", self, "RIGHT", valueGap, valueY)
        end
        edit:ClearAllPoints()
        if tiny then
            edit:Hide()
        elseif compact then
            edit:Show()
            edit:SetPoint("LEFT", self, "RIGHT", valueGap, valueY)
        else
            edit:Show()
            edit:SetPoint("LEFT", minus, "RIGHT", buttonGap, 0)
        end
        plus:ClearAllPoints()
        if compact then
            plus:Hide()
        else
            plus:Show()
            plus:SetPoint("LEFT", edit, "RIGHT", buttonGap, 0)
        end
        UpdateFill()
    end
    slider:_msuf2SetLayoutWidth(width)
    local function FormatValue(value)
        if type(slider._msuf2ValueFormatter) == "function" then
            local text = slider._msuf2ValueFormatter(value, slider)
            if text ~= nil then return tostring(text) end
        end
        local st = step or 1
        if st < 1 then return string.format("%.2f", value) end
        return tostring(floor(value + 0.5))
    end
    slider._msuf2FormatValue = FormatValue
    function slider:SetValueFormatter(fn)
        self._msuf2ValueFormatter = (type(fn) == "function") and fn or nil
        if not self._msuf2Editing then edit:SetText(FormatValue(self:GetValue())) end
    end
    function slider:SetValueParser(fn)
        self._msuf2ValueParser = (type(fn) == "function") and fn or nil
    end
    function slider:SetValueBoxWidth(boxWidth)
        boxWidth = max(40, floor((tonumber(boxWidth) or editW) + 0.5))
        if editW == boxWidth then return end
        editW = boxWidth
        valueClusterW = valueGap + stepButtonW + buttonGap + editW + buttonGap + stepButtonW
        compactValueClusterW = valueGap + editW
        edit:SetWidth(editW)
        self:_msuf2SetLayoutWidth(self._msuf2RowWidth or width)
    end
    slider:HookScript("OnValueChanged", function(self, value)
        UpdateFill()
        if not self._msuf2Editing then edit:SetText(FormatValue(value)) end
    end)
    slider:HookScript("OnShow", function(self)
        HideSliderTemplateParts(self)
        if T.StyleSlider then T.StyleSlider(self) end
        if self._msuf2SetLayoutWidth then
            self:_msuf2SetLayoutWidth(self._msuf2RowWidth or width)
        else
            UpdateFill()
        end
    end)
    WireSliderEditBox(slider, edit, FormatValue)
    WireSliderPointerInput(slider, minus, plus)
    AttachLayerOverviewButton(section, slider, title, label, minVal, maxVal)
    return slider
end
local function LayoutWrappedSegment(holder, width, gap)
    local x, y, height = 0, 0, 26
    for _, button in ipairs(holder.buttons) do
        local buttonWidth = math.min(button._msuf2TabPreferredWidth, width)
        if x > 0 and x + buttonWidth > width then
            x, y = 0, y + height + gap
        end
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -y)
        button:SetWidth(buttonWidth)
        x = x + buttonWidth + gap
    end
    if holder:GetHeight() ~= y + height then holder:SetHeight(y + height) end
    W.RefreshSelectionMotion(holder, true)
end

-- Reflow the existing choices when a retained page or docked header changes width.
local function LayoutSegment(holder)
    local count = #holder.buttons
    if count == 0 then return end
    local width, gap = holder:GetWidth(), 8
    if holder._msuf2PlacedWidth == width then return end
    holder._msuf2PlacedWidth = width
    if holder._msuf2WrapTabs then
        LayoutWrappedSegment(holder, width, gap)
        return
    end
    local available = math.max(count, math.floor(width - gap * (count - 1)))
    local natural = holder._msuf2TabNaturalWidth
    local extra = not holder._msuf2CompactTabs and math.max(0, available - natural) or 0
    local squeeze = math.min(1, available / natural)
    local used, desired = 0, 0
    for i = 1, count do
        local button = holder.buttons[i]
        desired = desired + button._msuf2TabPreferredWidth * squeeze + extra / count
        local edge = math.max(used + 1, math.floor(desired + 0.001))
        button:SetWidth(edge - used)
        button:ClearAllPoints()
        button:SetPoint("LEFT", holder, "LEFT", used + (i - 1) * gap, 0)
        used = edge
    end
    W.RefreshSelectionMotion(holder, true)
end
local function MeasureSegmentTabs(holder)
    local total = 0
    for i, button in ipairs(holder.buttons) do
        local preferred = T.MeasureTabWidth(button:GetText(), holder.values[i].width, button._msuf2Label)
        if button._msuf2TabPreferredWidth ~= preferred then
            button._msuf2TabPreferredWidth = preferred
            holder._msuf2PlacedWidth = nil
        end
        total = total + preferred
    end
    holder._msuf2TabNaturalWidth = total
    LayoutSegment(holder)
end
local function FitSegmentTabs(segment, parent, x, requested)
    local available = parent:GetWidth() - x - 16
    if available <= 0 then return end
    local width = math.max(1, math.min(requested, available))
    if segment:GetWidth() ~= width then segment:SetWidth(width) end
end
function W.Segment(section, label, values, width, opts)
    local x, y = NextRow(section, 50)
    local title = T.Font(section, "GameFontHighlightSmall", label or "", T.colors.text, "control")
    SetSearchText(title, label)
    title:SetPoint("TOPLEFT", x, y)
    local holder = PixelLayoutRegion(CreateFrame("Frame", nil, section))
    RegisterSearchObject(holder, label, "segment", { anchor = title, values = values })
    holder:SetPoint("TOPLEFT", x, y - (section._msuf2FieldTop or 24))
    holder:SetSize(width or 360, 26)
    holder._msuf2ControlKind = "segment"
    holder._msuf2Title = title
    holder.buttons = {}
    holder.values = values or {}
    holder._msuf2CompactTabs = opts and opts.compact
    holder._msuf2WrapTabs = opts and opts.wrap
    for i, item in ipairs(holder.values) do
        local caption = item.text or tostring(item.value)
        local btn = T.Button(holder, caption, item.width, 26,
            { history = false, noSearch = true, tab = true, fontRole = "control", labelColor = T.ColorModeTint(item) })
        -- A Segment is one logical control. Its option buttons are visual
        -- parts and must not become duplicate catalog records.
        MarkControlPart(btn, holder)
        btn._msuf2Value = item.value
        holder.buttons[i] = btn
    end
    MeasureSegmentTabs(holder)
    T.TrackTabLayout(holder, MeasureSegmentTabs, true)
    holder:HookScript("OnShow", MeasureSegmentTabs)
    holder:HookScript("OnSizeChanged", LayoutSegment)
    function holder:SetValue(value)
        local first = not self._msuf2SelectionPainted
        self._msuf2SelectionPainted = true
        self.value = value
        for i = 1, #self.buttons do
            local btn = self.buttons[i]
            local active = btn._msuf2Value == value
            if first or btn._msuf2Active ~= active then btn:SetActive(active) end
        end
    end
    function holder:GetValue()
        return self.value
    end
    if not (opts and (opts.multiSelect or opts.staticSelection)) then W.AttachSelectionMotion(holder, holder.buttons, false, label) end
    return holder
end

--- Shared page-tab binder for cold Menu2 UI state; no combat/runtime path.
function W.SegmentTabs(ctx, parent, opts)
    opts = opts or {}
    local frames, allowed = opts.frames or {}, opts.allowed
    if not allowed then
        allowed = {}
        local values = opts.values or {}
        for i = 1, #values do allowed[values[i].value] = true end
    end
    local defaultTab = opts.defaultTab or opts.default or "main"
    local segment
    local function CurrentTab()
        local tab = opts.get and opts.get() or (opts.stateKey and M[opts.stateKey]) or defaultTab
        return allowed[tab] and tab or defaultTab
    end
    local function RefreshTabs(exact)
        local tab = CurrentTab()
        for key, frame in pairs(frames) do
            if frame and frame.SetShown then frame:SetShown(key == tab) end
        end
        if segment and segment.SetValue then segment:SetValue(tab) end
        if opts.afterRefresh and (not exact or not ctx or ctx.key == M.activeKey) then opts.afterRefresh(tab) end
    end
    local function SetTab(tab)
        tab = allowed[tab] and tab or defaultTab
        if opts.set then opts.set(tab)
        elseif opts.stateKey then
            M.SetMenuStateValue(opts.stateKey, tab)
        end
        RefreshTabs()
        if opts.afterSet then opts.afterSet(tab) end
    end
    local markedExactTab = false
    for key, frame in pairs(frames) do
        frame._msuf2ExactTabView = { kind = opts.stateKey or "menuTab", value = key, select = function(tab)
            if opts.set then opts.set(tab)
            elseif opts.stateKey then M.SetMenuStateValue(opts.stateKey, tab) end
            RefreshTabs(true)
        end }
        markedExactTab = true
    end
    if markedExactTab and M.RuntimeControlCatalog and M.RuntimeControlCatalog.NoteExactTabView then
        M.RuntimeControlCatalog.NoteExactTabView()
    end
    segment = W.Segment(parent, opts.label, opts.values, opts.width, opts)
    W.MoveWidget(segment, parent, opts.x or 0, opts.y or 0, opts.width, opts.titleJustify or "LEFT")
    local requested = opts.width or 360
    local function Fit() FitSegmentTabs(segment, parent, opts.x or 0, requested) end
    parent:HookScript("OnSizeChanged", Fit)
    segment:HookScript("OnShow", Fit)
    Fit()
    M.BindSegment(ctx, segment, CurrentTab, SetTab)
    M.TrackRefresh(ctx, RefreshTabs)
    return segment, RefreshTabs, CurrentTab, SetTab
end
local function TextInputEscape(self)
    self._msuf2SkipBlurCommit = true
    if self._msuf2EditStartText ~= nil then self:SetText(self._msuf2EditStartText) end
    self:ClearFocus()
    self._msuf2SkipBlurCommit = nil
end
local function TextInputEnter(self)
    self._msuf2SkipBlurCommit = true
    if self._msuf2OnCommit and not TypedForOtherProfile(self) then self._msuf2OnCommit(self:GetText() or "") end
    self:ClearFocus()
    self._msuf2SkipBlurCommit = nil
end
local function TextInputFocus(self)
    self._msuf2EditStartText = self:GetText()
    -- A draft, such as the name for a new profile, belongs to no profile and stays.
    local command = self._msuf2CommandAction
    if command and command.classification ~= "ephemeral" then self._msuf2EditProfile = MSUF.ProfileRuntime.Identity() end
end
local function TextInputBlur(self)
    if TypedForOtherProfile(self) then
        -- The refresh of the profile change left the focused box alone.
        M.RequestRefresh(nil, "profile-change")
    elseif self._msuf2CommitOnBlur and not self._msuf2SkipBlurCommit and self._msuf2OnCommit
        and self:GetText() ~= self._msuf2EditStartText then
        self._msuf2OnCommit(self:GetText() or "")
    end
    self._msuf2EditStartText, self._msuf2EditProfile = nil, nil
end
local function TextInputSetOnValueCommitted(self, fn) self._msuf2OnCommit = fn end

-- A text input's field under its title: the field ends with the 48 unit row.
W.TEXT_INPUT_OFFSET = 48 - T.controlHeights.input
--- Text inputs commit on Enter or focus loss; callers attach the actual profile
--- write through SetOnValueCommitted.
local function EditField(section)
    local edit = PixelLayoutRegion(CreateFrame("EditBox", nil, section, "InputBoxTemplate"))
    edit:SetAutoFocus(false)
    edit:SetJustifyH("LEFT")
    T.SkinEditBox(edit)
    edit.SetOnValueCommitted = TextInputSetOnValueCommitted
    edit:SetScript("OnEscapePressed", TextInputEscape)
    edit:SetScript("OnEnterPressed", TextInputEnter)
    edit:SetScript("OnEditFocusGained", TextInputFocus)
    edit:SetScript("OnEditFocusLost", TextInputBlur)
    return edit
end

-- Keep the chevron available while the selected slot is edited in place.
function W.InlineSlotText(button)
    local edit = EditField(button)
    edit:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -1)
    edit:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -28, 1)
    edit:SetMaxLetters(24)
    edit._msuf2Title = button._msuf2Title
    edit._msuf2RefreshTextOnChange = true
    local hint = T.Font(edit, "GameFontHighlightSmall", "Custom Text", T.colors.muted, "control")
    hint:SetPoint("LEFT", edit, "LEFT", 8, 0)
    local function Hint() hint:SetShown(edit:GetText() == "" and not edit:HasFocus()) end
    edit:HookScript("OnTextChanged", Hint)
    edit:HookScript("OnEditFocusGained", Hint)
    edit:HookScript("OnEditFocusLost", Hint)
    return edit
end

function W.TextInput(section, label, width, translatedLabel)
    local x, y = NextRow(section, 48)
    width = width or 260
    local title = T.Font(section, "GameFontHighlightSmall", translatedLabel and "" or (label or ""), T.colors.text, "control")
    if translatedLabel then T.SetTranslatedText(title, label or "") end
    SetSearchText(title, label)
    title:SetPoint("TOPLEFT", x, y)
    local edit = EditField(section)
    edit._msuf2Title = title
    edit._msuf2ControlKind = "textinput"
    edit:HookScript("OnHide", M.HideOwnedTooltip)
    RegisterSearchObject(edit, label, "textinput", { anchor = title })
    edit:SetPoint("TOPLEFT", x, y - (section._msuf2FieldTop or W.TEXT_INPUT_OFFSET))
    edit:SetSize(width, T.controlHeights.input)
    edit:SetMaxLetters(200000)
    return edit
end
