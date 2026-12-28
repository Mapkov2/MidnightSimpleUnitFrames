local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme
local FILE = "Shell/Menu2/MSUF_Menu2_Theme_Buttons.lua"
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local MenuSkin, Tr = MSUF.MenuSkin, M.Tr
local ApplyTextureGradient, SetFillGradient = T.ApplyTextureGradient, T.SetFillGradient
local SmoothTexture, ShadeColorInto = T._Surface.SmoothTexture, T._Surface.ShadeColorInto

local NAV_ICON_SIZE, NAV_ICON_LEFT, NAV_ICON_GAP = 20, 10, 8
local function LayoutNavButtonLabel(btn, isChild, hasIcon)
    if not (btn and btn._msuf2Label) then return end
    btn._msuf2Label:ClearAllPoints()
    btn._msuf2Label:SetPoint("LEFT", btn, "LEFT", hasIcon and (NAV_ICON_LEFT + NAV_ICON_SIZE + NAV_ICON_GAP) or 12, 0)
    btn._msuf2Label:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    btn._msuf2Label:SetJustifyH("LEFT")
end
local function PaintNavIcon(btn, r, g, b, a)
    local icon = btn and btn._msuf2NavIcon
    if icon then icon:SetVertexColor(r, g, b, a) end
end
function T.SetNavIconVisible(btn, visible)
    if not btn then return end
    visible = visible and true or false
    btn._msuf2NavIconVisible = visible
    if btn._msuf2NavIcon then
        if btn._msuf2NavIcon.SetShown then
            btn._msuf2NavIcon:SetShown(visible)
        elseif visible then
            btn._msuf2NavIcon:Show()
        else
            btn._msuf2NavIcon:Hide()
        end
    end
    LayoutNavButtonLabel(btn, btn._msuf2NavIconIsChild, visible and btn._msuf2NavIcon ~= nil)
    if btn.RefreshVisual then btn:RefreshVisual() end
end
function T.AttachNavIcon(btn, navKey, isChild, visible)
    if not (btn and btn.CreateTexture and navKey) then return end
    btn._msuf2NavIconKey = navKey
    btn._msuf2NavIconIsChild = isChild and true or false
    local grid = T.navIconGrid[navKey]
    local color = T.navIconColors[navKey]
    if not (grid and color) then
        LayoutNavButtonLabel(btn, isChild, false)
        return
    end
    local icon = btn._msuf2NavIcon
    if not icon then
        icon = PixelLayoutLeaf(btn:CreateTexture(nil, "ARTWORK", nil, 3), true)
        SmoothTexture(icon)
        icon:SetTexture(T.media.navIcons)
        btn._msuf2NavIcon = icon
    end
    icon:ClearAllPoints()
    icon:SetSize(NAV_ICON_SIZE, NAV_ICON_SIZE)
    -- An icon-only rail button (the folded rail, its menu button) centers the icon.
    if btn._msuf2NavIconCentered then
        icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    else
        icon:SetPoint("LEFT", btn, "LEFT", NAV_ICON_LEFT, 0)
    end
    local col, row = grid[1], grid[2]
    if icon.SetTexCoord then icon:SetTexCoord(col / 8, (col + 1) / 8, row / 8, (row + 1) / 8) end
    btn._msuf2NavIconColor = color
    T.SetNavIconVisible(btn, visible ~= false)
end
function T.CenterButtonLabel(btn)
    if btn and btn._msuf2Label then
        btn._msuf2Label:ClearAllPoints()
        btn._msuf2Label:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn._msuf2Label:SetJustifyH("CENTER")
    end
    return btn
end
-- Swatches are literal. A mode without a swatch gets a soft accent, never a replacement for its label.
local modeTints = {
    ["Class Colors"] = { .36, .78, 1 }, ["Unified"] = { .25, 1, .8 }, ["Gradient"] = { 1, .72, .2 },
    ["Class / Reaction"] = { .36, .78, 1 }, ["Class Color"] = { .36, .78, 1 }, ["Class color"] = { .36, .78, 1 },
    ["Reaction color"] = { .34, 1, .6 }, ["By Power Type"] = { .42, .65, 1 }, ["By Aura Type"] = { .5, .82, 1 },
    ["Health Gradient"] = { 1, .72, .2 }, ["Health gradient"] = { 1, .72, .2 }, ["HP gradient"] = { 1, .72, .2 },
    ["Unified Color"] = { .25, 1, .8 }, ["Dark Mode"] = { .45, .55, .7 },
    ["Custom color"] = { 1, .55, .86 }, ["Custom Color"] = { 1, .55, .86 }, ["Single color"] = { 1, .55, .86 },
}
for _, tint in pairs(modeTints) do
    for i = 1, 3 do tint[i] = .69 + .31 * tint[i] end
end
function T.ColorModeTint(item)
    if type(item) ~= "table" or item.translate == false then return end
    local name = item.text or item.label or item[1]
    if name == "Gradient" and item.value ~= "gradient" or name == "Unified" and item.value ~= "unified" then return end
    return modeTints[name]
end
local function SetLabelColor(label, color, alpha)
    label:SetTextColor(color[1], color[2], color[3], alpha or color[4] or 1)
end
local function PaintButtonParts(fill, edge, label, bg, br, tx, top, bottom, textAlpha)
    SetFillGradient(fill, bg, top, bottom)
    edge:SetVertexColor(br[1], br[2], br[3], br[4] or 1)
    SetLabelColor(label, tx, textAlpha)
end
local function PaintStoredNavIcon(btn, alpha)
    if btn._msuf2NavIcon and btn._msuf2NavIconColor then
        local ic = btn._msuf2NavIconColor
        PaintNavIcon(btn, ic[1], ic[2], ic[3], alpha)
    end
end
local NAV_PILL_TEX = {
    idle = "navPillIdle",
    hover = "navPillHover",
    active = "navPillActive",
}
-- Nav media is authored at its live 24 px height with 12 px circular caps.
-- Preserve those caps and stretch only the flat center so localized visual
-- widths cannot turn the active/hover silhouette into an ellipse.
local NAV_PILL_SLICE_MARGIN = 12
local NAV_PILL_SLICE_MODE = Enum and Enum.UITextureSliceMode
    and Enum.UITextureSliceMode.Stretched
local function ConfigureNavPillSlice(tex)
    if not tex then return end
    if tex.SetTextureSliceMargins then
        tex:SetTextureSliceMargins(NAV_PILL_SLICE_MARGIN, 0, NAV_PILL_SLICE_MARGIN, 0)
    end
    if NAV_PILL_SLICE_MODE ~= nil and tex.SetTextureSliceMode then
        tex:SetTextureSliceMode(NAV_PILL_SLICE_MODE)
    end
end
-- Nav pill art layers: field, draw layer, sub level, blend mode.
local NAV_PILL_LAYERS = {
    { "texture", "BORDER", 7, "BLEND" }, { "glow", "ARTWORK", 1, "ADD" },
    { "hoverWash", "ARTWORK", 0, "ADD" }, { "sheen", "ARTWORK", 2, "ADD" },
}
local function LayoutNavPillArt(btn, art)
    if not art then return end
    local h = (btn.GetHeight and btn:GetHeight()) or 20
    local buttonW = (btn.GetWidth and btn:GetWidth()) or 120
    local w = tonumber(btn._msuf2NavPillVisualWidth)
    if not w or w <= 0 then w = buttonW end
    if buttonW and buttonW > 0 and w > buttonW then w = buttonW end
    if art.width == w and art.height == h then return end
    for i = 1, #NAV_PILL_LAYERS do art[NAV_PILL_LAYERS[i][1]]:SetSize(w, h) end
    art.width, art.height = w, h
end
-- The art has a fixed size, so it follows the button (and the sliding selection) when the rail folds.
local function RelayoutNavPillArt(btn)
    LayoutNavPillArt(btn, btn._msuf2NavPillArt)
end
local function EnsureNavPillArt(btn)
    if not (btn and btn.CreateTexture) then return nil end
    if btn._msuf2NavPillArt then return btn._msuf2NavPillArt end
    local art = {}
    for i = 1, #NAV_PILL_LAYERS do
        local spec = NAV_PILL_LAYERS[i]
        local tex = PixelLayoutLeaf(btn:CreateTexture(nil, spec[2], nil, spec[3]))
        if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
        if tex.SetBlendMode then tex:SetBlendMode(spec[4]) end
        ConfigureNavPillSlice(tex)
        tex:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
        tex:Hide()
        art[spec[1]] = tex
    end
    btn._msuf2NavPillArt = art
    btn:HookScript("OnSizeChanged", RelayoutNavPillArt)
    return art
end
local function StopNavPillGlowPulse(art)
    if not art then return end
    local group = art._pulse
    if group and group.Stop then group:Stop() end
    if art.glow and art.glow.SetAlpha then art.glow:SetAlpha(1) end
    if art.sheen and art.sheen.SetAlpha then art.sheen:SetAlpha(1) end
end
local function HideNavPillArt(btn)
    local art = btn and btn._msuf2NavPillArt
    if not art then return end
    StopNavPillGlowPulse(art)
    for i = 1, #NAV_PILL_LAYERS do
        local part = art[NAV_PILL_LAYERS[i][1]]
        if part then part:Hide() end
    end
    if art.L then art.L:Hide() end
    if art.M then art.M:Hide() end
    if art.R then art.R:Hide() end
end
-- Swaps a layer's media when the path changed, then tints it with the nav accent.
local function PaintNavPillLayer(art, key, pathKey, path, orientation, blue, fromAlpha, toAlpha, desaturate)
    local part = art[key]
    if art[pathKey] ~= path then
        art[pathKey] = path
        part:SetTexture(path)
        if desaturate and part.SetDesaturated then part:SetDesaturated(true) end
        part._msuf2TextureMode = nil
        if part.SetTexCoord then part:SetTexCoord(0, 1, 0, 1) end
    end
    ApplyTextureGradient(part, orientation,
        { blue[1], blue[2], blue[3], fromAlpha }, { blue[1], blue[2], blue[3], toAlpha }, true)
    part:Show()
end
local function PaintNavPillGlowArt(art, path, state)
    if not art then return end
    local active = state == "active"
    local hover = state == "hover"
    if T.staticMaterials or not (active or hover) then
        StopNavPillGlowPulse(art)
        if art.hoverWash then art.hoverWash:Hide() end
        if art.glow then art.glow:Hide() end
        if art.sheen then art.sheen:Hide() end
        return
    end
    local c = T.colors or {}
    local blue = hover and (c.navPillEdgeHover or c.coreGlow)
        or c.navPillEdgeActive or c.coreHot or c.accent or { 0.060, 0.250, 0.390, 1 }
    if art.hoverWash then
        if hover then
            PaintNavPillLayer(art, "hoverWash", "hoverWashPath", path, "VERTICAL", blue, 0.165, 0.045)
        else
            art.hoverWash:Hide()
        end
    end
    -- The bitmap's bright rim supplies the outline: the glow layer removes its baked
    -- blue before tinting so the accent is not multiplied twice.
    if art.glow then
        PaintNavPillLayer(art, "glow", "glowPath", path, "VERTICAL", blue,
            active and 0.72 or 0.38, active and 0.56 or 0.28, true)
    end
    if art.sheen then
        PaintNavPillLayer(art, "sheen", "sheenPath", path, "HORIZONTAL", blue, 0.000, active and 0.090 or 0.040)
    end
    -- Page selection is a direct state change. Keep the active treatment
    -- static so navigation never reads as an in-progress transition.
    StopNavPillGlowPulse(art)
end
local function SetNavPillArt(btn, state, baseColor, topAmount, bottomAmount, alphaMul)
    if state == "active" and btn._msuf2SelectionMotion then
        HideNavPillArt(btn)
        return true
    end
    -- Midnight owns the authored blue paint. Non-midnight themes use the
    -- compact procedural renderer for active and hover so both states can carry
    -- their class/preset accent without multiplying against baked blue pixels.
    if T.MenuAccentActive() then return false end
    local media = T.media or {}
    local path = media[NAV_PILL_TEX[state or "idle"] or ""]
    if not path then return false end
    local art = EnsureNavPillArt(btn)
    if not art then return false end
    LayoutNavPillArt(btn, art)
    if art.path ~= path then
        art.path = path
        if art.texture then
            art.texture:SetTexture(path)
            art.texture._msuf2TextureMode = nil
            if art.texture.SetTexCoord then art.texture:SetTexCoord(0, 1, 0, 1) end
        end
    end
    if art.texture then
        local base = baseColor or T.colors.navPillBase or T.colors.pillBase
        local top = art._topColor or {}
        local bottom = art._bottomColor or {}
        art._topColor = top
        art._bottomColor = bottom
        if state == "hover" or state == "active" then
            -- Preserve the bitmap's authored dark-blue paint. Multiplying it by
            -- dark interaction tokens also crushed the authored outline. Keep
            -- both selected and hovered rims readable with a neutral tint.
            top[1], top[2], top[3], top[4] = 1.00, 1.00, 1.00, 0.98
            bottom[1], bottom[2], bottom[3], bottom[4] = 0.76, 0.84, 1.00, 0.92
        else
            ShadeColorInto(top, base, topAmount or 0.22, alphaMul)
            ShadeColorInto(bottom, base, bottomAmount or -0.18, alphaMul)
        end
        ApplyTextureGradient(art.texture, "VERTICAL", top, bottom, true)
        art.texture:Show()
        PaintNavPillGlowArt(art, path, state)
    end
    return true
end
local function SetSuperellipsePartsShown(parts, shown)
    if not parts then return end
    if shown then
        parts.L:Show()
        parts.M:Show()
        parts.R:Show()
    else
        parts.L:Hide()
        parts.M:Hide()
        parts.R:Hide()
    end
end
local function SetSuperellipsePartsBlend(parts, blend)
    if not parts then return end
    blend = blend or "BLEND"
    if parts.L.SetBlendMode then parts.L:SetBlendMode(blend) end
    if parts.M.SetBlendMode then parts.M:SetBlendMode(blend) end
    if parts.R.SetBlendMode then parts.R:SetBlendMode(blend) end
end
local function EnsureNavActiveFX(btn)
    if not (btn and btn.CreateTexture) then return nil end
    if btn._msuf2NavActiveFX then return btn._msuf2NavActiveFX end
    local glowFill, glowEdge = T.CreateSuperellipseLayers(btn, "_msuf2NavActiveGlow", 0, "ARTWORK", "OVERLAY")
    local sheenFill, sheenEdge = T.CreateSuperellipseLayers(btn, "_msuf2NavActiveSheen", 4, "ARTWORK", "ARTWORK")
    SetSuperellipsePartsBlend(glowFill, "ADD")
    SetSuperellipsePartsBlend(sheenFill, "ADD")
    local fx = {
        glowFill = glowFill,
        glowEdge = glowEdge,
        sheenFill = sheenFill,
        sheenEdge = sheenEdge,
    }
    SetSuperellipsePartsShown(glowFill, false)
    SetSuperellipsePartsShown(glowEdge, false)
    SetSuperellipsePartsShown(sheenFill, false)
    SetSuperellipsePartsShown(sheenEdge, false)
    btn._msuf2NavActiveFX = fx
    return fx
end
local function SetNavActiveFX(btn, active, hover)
    if T.staticMaterials or not active then
        local fx = btn and btn._msuf2NavActiveFX
        if not fx then return end
        SetSuperellipsePartsShown(fx.glowFill, false)
        SetSuperellipsePartsShown(fx.glowEdge, false)
        SetSuperellipsePartsShown(fx.sheenFill, false)
        SetSuperellipsePartsShown(fx.sheenEdge, false)
        return
    end
    local fx = btn and (btn._msuf2NavActiveFX or EnsureNavActiveFX(btn))
    if not fx then return end
    local c = T.colors
    local blue = c.coreBlue or c.accent
    local glow = c.coreGlow or c.accent
    local hot = c.coreHot or glow
    if fx.glowFill then T.SetFillGradient(fx.glowFill, { blue[1], blue[2], blue[3], hover and 0.30 or 0.23 }, 0.34, -0.18) end
    if fx.glowEdge then fx.glowEdge:SetVertexColor(glow[1], glow[2], glow[3], hover and 0.76 or 0.56) end
    if fx.sheenFill then T.SetFillGradient(fx.sheenFill, { hot[1], hot[2], hot[3], hover and 0.18 or 0.115 }, 0.42, -0.55) end
    SetSuperellipsePartsShown(fx.glowFill, true)
    SetSuperellipsePartsShown(fx.glowEdge, true)
    SetSuperellipsePartsShown(fx.sheenFill, true)
    SetSuperellipsePartsShown(fx.sheenEdge, false)
end
-- Role buttons (danger/primary/success) paint their fill and edge, then return the
-- resting label color.
local ROLE_PAINT = {
    danger = function(c, lit, fill, edge)
        local d = c.danger
        if lit then
            SetFillGradient(fill, { 0.180, 0.040, 0.065, 0.97 }, 0.18, -0.18)
            edge:SetVertexColor(d[1], d[2], d[3], 0.95)
        else
            SetFillGradient(fill, { 0.140, 0.030, 0.050, 0.94 }, 0.14, -0.20)
            edge:SetVertexColor(d[1], d[2], d[3], 0.82)
        end
        return c.text[1], c.text[2], c.text[3]
    end,
    primary = function(c, lit, fill, edge)
        local blue, glow = c.coreBlue, c.coreGlow
        SetFillGradient(fill, { blue[1], blue[2], blue[3], lit and 0.64 or 0.56 }, lit and 0.08 or 0.07, lit and -0.28 or -0.30)
        edge:SetVertexColor(glow[1], glow[2], glow[3], lit and 0.46 or 0.38)
        return 1, 1, 1
    end,
    success = function(_, lit, fill, edge)
        if lit then
            SetFillGradient(fill, { 0.060, 0.380, 0.180, 0.98 }, 0.18, -0.18)
            edge:SetVertexColor(0.220, 0.860, 0.420, 0.90)
        else
            SetFillGradient(fill, { 0.040, 0.280, 0.130, 0.95 }, 0.14, -0.20)
            edge:SetVertexColor(0.140, 0.660, 0.310, 0.82)
        end
        return 0.92, 1.00, 0.94
    end,
}
-- Keep the rail marker independent of icons and of the selection's owner.
local function SetNavStripe(btn, shown)
    local stripe = btn._msuf2NavStripe
    if not shown then
        if stripe then stripe:Hide() end
        return
    end
    if not stripe then
        stripe = PixelLayoutLeaf(btn:CreateTexture(nil, "ARTWORK", nil, 6))
        stripe:SetWidth(3)
        stripe:SetPoint("TOPLEFT", btn, "TOPLEFT", 1, -4)
        stripe:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 1, 4)
        btn._msuf2NavStripe = stripe
    end
    local color = T.colors.navTextActive
    stripe:SetColorTexture(color[1], color[2], color[3], 0.94)
    stripe:Show()
end

local function SetSkinnedSelectionCue(btn, active)
    local cue = btn._msuf2SkinnedSelectionCue
    if not active or btn._msuf2SelectionMotion
        or (btn._msuf2MotionSurface and not btn._msuf2SelectionSurface) then
        if cue then
            cue.wash:Hide()
            cue.line:Hide()
        end
        return
    end
    if not cue then
        local wash = PixelLayoutLeaf(btn:CreateTexture(nil, "ARTWORK", nil, 7))
        wash:SetTexture("Interface\\Buttons\\WHITE8X8")
        wash:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -2)
        wash:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", -2, 2)
        local line = PixelLayoutLeaf(btn:CreateTexture(nil, "OVERLAY", nil, 2))
        line:SetTexture("Interface\\Buttons\\WHITE8X8")
        line:SetPoint("TOPLEFT", btn, "TOPLEFT", 2, -5)
        line:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 2, 5)
        line:SetWidth(3)
        cue = { wash = wash, line = line }
        btn._msuf2SkinnedSelectionCue = cue
    end
    local contrast = T.colors.navTextActive
    cue.wash:SetColorTexture(contrast[1], contrast[2], contrast[3], 0.22)
    cue.line:SetColorTexture(contrast[1], contrast[2], contrast[3], 0.94)
    cue.wash:Show()
    cue.line:SetShown(not btn._msuf2SelectionMotion)
end
local function PaintSelectedButton(btn, fill, edge, textOnlyHover, selected)
    local c, moving = T.colors, btn._msuf2SelectionMotion or btn._msuf2Filling
    local bg = moving and (btn._msuf2SolidPill and c.pillBaseSolid or c.pillBase) or c.pillActive
    local br = moving and c.pillEdge or c.pillEdgeActive
    if btn._msuf2SegmentChoice then
        br = selected and not btn._msuf2Filling and c.navTextActive or c.pillEdge
    end
    local tx = c.pillTextActive
    if textOnlyHover and not T._menuAccentLight then tx = c.navHeaderHover or tx end
    PaintButtonParts(fill, edge, btn._msuf2Label, bg, br, tx, moving and 0.12 or 0.16, moving and -0.20 or -0.15, moving and 0.95 or 1)
    PaintStoredNavIcon(btn, 1.00)
end
local function CreateButtonParts(btn, hidden)
    local fill, edge = T.CreateSuperellipseLayers(btn, "_msuf2Btn", 2, "BACKGROUND", "BORDER")
    btn._msuf2Fill, btn._msuf2Edge = fill, edge
    if hidden then
        SetSuperellipsePartsShown(fill, false)
        SetSuperellipsePartsShown(edge, false)
    end
    return fill, edge
end
T.EnsureButtonParts = CreateButtonParts
local function ShowButtonParts(btn, fill, edge)
    if not fill then
        fill, edge = CreateButtonParts(btn)
    elseif fill.Layout then
        fill.Layout()
    end
    SetSuperellipsePartsShown(fill, true)
    SetSuperellipsePartsShown(edge, true)
    return fill, edge
end
function T.SetDangerButtonSurface(btn, shown)
    local fill, edge = btn._msuf2Fill, btn._msuf2Edge
    if shown then
        fill, edge = ShowButtonParts(btn, fill, edge)
        ROLE_PAINT.danger(T.colors, false, fill, edge)
    elseif fill then
        SetSuperellipsePartsShown(fill, false)
        SetSuperellipsePartsShown(edge, false)
    end
end
local BUTTON_ROLE_VARIANTS = { primary = "primary", destructive = "danger", danger = "danger", delete = "danger", reset = "danger",
    success = "success", confirm = "success" }
local function AssignButtonRoleFlags(btn, role)
    role = tostring(role or "normal")
    local variant = BUTTON_ROLE_VARIANTS[role]
    btn._msuf2Primary = (variant == "primary") or nil
    btn._msuf2Danger = (variant == "danger") or nil
    btn._msuf2Success = (variant == "success") or nil
    btn._msuf2Role = role
end
local function ButtonVisual(btn, active, hover)
    btn._msuf2VisualRev = (btn._msuf2VisualRev or 0) + 1
    local skinned = MenuSkin.Button(btn, active and not btn._msuf2Filling, hover, ButtonVisual)
    local enabled = not (btn.IsEnabled and not btn:IsEnabled())
    local selected = enabled and active and not btn._msuf2SelectionMotion
        and (not btn._msuf2MotionSurface or btn._msuf2SelectionSurface)
    SetNavStripe(btn, not skinned and selected and btn._msuf2NavItem)
    if skinned then
        HideNavPillArt(btn)
        SetNavActiveFX(btn, false)
        SetSkinnedSelectionCue(btn, active and btn._msuf2NavItem)
        if enabled and btn._msuf2LabelColor then SetLabelColor(btn._msuf2Label, btn._msuf2LabelColor) end
        if not enabled then SetLabelColor(btn._msuf2Label, T.colors.disabled) end
        return
    end
    SetSkinnedSelectionCue(btn, false)
    local c = T.colors
    local fill = btn._msuf2Fill
    local edge = btn._msuf2Edge
    if btn._msuf2SegmentChoice and not T.classicAtlas and not btn._msuf2TabRim then
        if not fill then fill, edge = CreateButtonParts(btn, btn._msuf2NavItem) end
        -- The outer silhouette is solid. Let the inset fill cover its center.
        edge.L:SetDrawLayer("BACKGROUND", -1)
        edge.M:SetDrawLayer("BACKGROUND", -1)
        edge.R:SetDrawLayer("BACKGROUND", -1)
        btn._msuf2TabRim = true
    end
    -- Opt-in text-only hover (Edit Mode toolbar): the label is the entire hover
    -- affordance and the pill stays at its resting paint, whatever the state.
    -- Declared up here because the role branches below return early -- a primary
    -- or danger skinned button would otherwise never reach the generic painter.
    -- Living in the painter rather than an OnEnter hook keeps it through the
    -- SetActive and RefreshVisual repaints that fire while the cursor is on it.
    local textOnlyHover = hover and btn._msuf2HoverTextAccent
    local roleLit = (active and not btn._msuf2SelectionMotion) or (hover and not textOnlyHover)
    if not enabled then
        if not fill then fill, edge = CreateButtonParts(btn, btn._msuf2NavItem) end
        HideNavPillArt(btn)
        SetNavActiveFX(btn, false)
        SetFillGradient(fill, c.disabledSurface, 0.08, -0.14)
        local rim = c.disabledEdge
        edge:SetVertexColor(rim[1], rim[2], rim[3], rim[4])
        SetLabelColor(btn._msuf2Label, c.disabled)
        return
    end
    local rolePaint = btn._msuf2Danger and ROLE_PAINT.danger or btn._msuf2Primary and ROLE_PAINT.primary
        or btn._msuf2Success and ROLE_PAINT.success
    if rolePaint then
        if not fill then fill, edge = CreateButtonParts(btn) end
        HideNavPillArt(btn)
        SetNavActiveFX(btn, false)
        local label = btn._msuf2Label
        if T.modernMSUF then
            local color = btn._msuf2Danger and c.danger or btn._msuf2Success and c.ok
            local bg = color and c.pillBase or c.pillActive
            local rim = roleLit and c.accent or color or c.pillEdgeActive
            local ink = btn._msuf2LabelColor or color or c.pillTextActive
            PaintButtonParts(fill, edge, label, bg, rim, ink, 0, 0)
            return
        end
        local tr, tg, tb = rolePaint(c, roleLit, fill, edge)
        if textOnlyHover then
            SetLabelColor(label, c.navHeaderHover)
        else
            label:SetTextColor(tr, tg, tb, 1)
        end
        return
    end
    if btn._msuf2NavItem then
        SetSuperellipsePartsShown(fill, false)
        SetSuperellipsePartsShown(edge, false)
        if active then
            -- A light selection keeps its contrasting label and fill while the rim responds to hover.
            local hoverFill = hover and not T._menuAccentLight
            local bg = hoverFill and c.navPillHover or c.navPillActive
            local br = hover and c.navPillEdgeHover or c.navPillEdgeActive
            if T.modernMSUF and not hover and not T.MenuAccentActive() then br = c.navPillEdge end
            local tx = hoverFill and c.navHeaderHover or c.navTextActive
            if SetNavPillArt(btn, "active", bg, hover and 0.20 or 0.17, -0.20) then
                SetNavActiveFX(btn, false)
                SetLabelColor(btn._msuf2Label, tx)
            else
                fill, edge = ShowButtonParts(btn, fill, edge)
                PaintButtonParts(fill, edge, btn._msuf2Label, bg, br, tx, 0.24, -0.18)
                SetNavActiveFX(btn, not hover, false)
            end
            if T.modernMSUF then PaintNavIcon(btn, tx[1], tx[2], tx[3], 1)
            else PaintNavIcon(btn, 0.82, 0.92, 1.00, 0.96) end
        elseif hover then
            local bg, br, tx = c.navPillHover, c.navPillEdgeHover, c.navHeaderHover or c.navText
            SetNavActiveFX(btn, false)
            if SetNavPillArt(btn, "hover", bg, 0.14, -0.22) then
                SetLabelColor(btn._msuf2Label, c.navHeaderHover or tx, 1)
            else
                fill, edge = ShowButtonParts(btn, fill, edge)
                PaintButtonParts(fill, edge, btn._msuf2Label, bg, br, tx, 0.14, -0.18, 1)
            end
            PaintStoredNavIcon(btn, 0.88)
        else
            local tx = c.navText
            SetNavActiveFX(btn, false)
            HideNavPillArt(btn)
            SetLabelColor(btn._msuf2Label, tx)
            PaintNavIcon(btn, tx[1], tx[2], tx[3], tx[4] or 1)
        end
        return
    end
    HideNavPillArt(btn)
    SetNavActiveFX(btn, false)
    if not fill then fill, edge = CreateButtonParts(btn) end
    if active then
        PaintSelectedButton(btn, fill, edge, textOnlyHover, selected)
    elseif hover and not textOnlyHover then
        local bg, br = c.pillHover, c.pillEdgeHover
        PaintButtonParts(fill, edge, btn._msuf2Label, bg, br, c.text, 0.14, -0.18, 1)
        PaintStoredNavIcon(btn, 0.85)
    else
        local bg, br = c.pillBase, c.pillEdge
        local tx = textOnlyHover and (c.navHeaderHover or c.text) or c.pillText
        if btn._msuf2SolidPill then bg = c.pillBaseSolid end
        PaintButtonParts(fill, edge, btn._msuf2Label, bg, br, tx, 0.12, -0.20, 0.95)
        PaintStoredNavIcon(btn, 0.50)
    end
    if btn._msuf2LabelColor then SetLabelColor(btn._msuf2Label, btn._msuf2LabelColor) end
    if (not active) and btn._msuf2Override and edge then
        edge:SetVertexColor(0.96, 0.78, 0.24, 0.92)
        btn._msuf2Label:SetTextColor(c.accent[1], c.accent[2], c.accent[3], 1)
    end
end
-- translated = true marks text the caller translated already (a selected
-- dropdown entry, a composed status label); it is shown as is.
local function ButtonSetText(self, value, translated)
    local raw = value or ""
    local text = translated == true and raw or Tr(raw)
    if self._msuf2RawText == raw and self._msuf2Label and self._msuf2Label:GetText() == text then return end
    self._msuf2RawText = raw
    if self._msuf2ControlKind ~= "dropdown" then self._msuf2SearchText = raw end
    if self._msuf2Label then self._msuf2Label._msuf2SearchText = raw end
    T.SetTranslatedText(self._msuf2Label, text)
    -- A selected value is display state. The dropdown's registration owns its
    -- semantic name, choices and exact route; repainting must not replace them.
    if self._msuf2ControlKind == "dropdown" then return end
    if value and value ~= "" then
        -- Dropdown buttons display the selected value, but selected text is not
        -- always the semantic control name. Opt-in controls keep one stable
        -- search label while their visible value continues to change normally.
        local searchLabel = self._msuf2StableSearchLabel or value
        local previous = type(self._msuf2SearchMeta) == "table" and self._msuf2SearchMeta or nil
        local meta = { label = searchLabel, kind = "button", anchor = self._msuf2Label }
        if previous then
            for key, item in pairs(previous) do meta[key] = item end
            meta.label, meta.kind, meta.anchor = searchLabel, previous.kind or "button", previous.anchor or self._msuf2Label
        end
        M.RegisterSearchWidget(self, meta)
    end
end
local function ButtonGetText(self)
    return self._msuf2Label:GetText()
end
local EDGES = { { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 },
    { "TOPLEFT", "BOTTOMLEFT", 2 }, { "TOPRIGHT", "BOTTOMRIGHT", 2 } }
function T.SelectionRing(owner, tint)
    local ring = CreateFrame("Frame", nil, owner)
    ring:SetAllPoints(owner)
    ring:SetFrameLevel(owner:GetFrameLevel() + 20)
    for i, edge in ipairs(EDGES) do
        local texture = ring:CreateTexture(nil, "OVERLAY")
        texture:SetPoint(edge[1])
        texture:SetPoint(edge[2])
        if edge[3] then texture:SetWidth(edge[3]) else texture:SetHeight(edge[4]) end
        ring[i] = texture
    end
    ring.tint = ring:CreateTexture(nil, "ARTWORK")
    ring.tint:SetAllPoints(ring)
    function ring:Paint()
        local c = T.editorAccent or T.colors.accent
        for i = 1, #EDGES do self[i]:SetColorTexture(c[1], c[2], c[3], 1) end
        self.tint:SetColorTexture(c[1], c[2], c[3], tint)
    end
    return ring
end

local function PaintRing(owner, value, done)
    local ring = owner._msuf2Ring
    local tint = ring.tint
    if done then
        tint:SetPoint("BOTTOMRIGHT", ring, "BOTTOMRIGHT", 0, 0)
        ring:SetAlpha(1)
        ring:SetShown(value == 1)
    else
        tint:SetPoint("BOTTOMRIGHT", ring, "BOTTOMLEFT", math.max(0.01, ring:GetWidth() * value), 0)
        ring:SetAlpha(value)
        ring:Show()
    end
end
-- Callers which skip an unchanged button must still seed the inactive
-- siblings. Their first click then has a starting point without a repaint.
function T.SelectTab(button, active)
    active = active and true or false
    if button._msuf2Active ~= active then button:SetActive(active)
    else button._msuf2LastSelection = active end
end
function T.SelectRing(ring, active, before)
    if active then ring:Paint() end
    if before ~= active then
        local owner = ring:GetParent()
        owner._msuf2Ring = ring
        M.Widgets.HighlightMotion(owner, before, active, PaintRing, owner.IsEnabled and not owner:IsEnabled())
    end
end
local function PaintButtonSelection(btn, value, done)
    local sweep = btn._msuf2SelectionSweep
    if done then
        if sweep then sweep:Hide() end
        if btn._msuf2Filling then
            btn._msuf2Filling = nil
            if btn._msuf2Active then btn:RefreshVisual() end
        end
        return
    end
    if not sweep then
        sweep = PixelLayoutLeaf(btn:CreateTexture(nil, "ARTWORK", nil, -8))
        sweep:SetPoint("TOPLEFT", btn, "TOPLEFT", 3, -2)
        sweep:SetPoint("BOTTOMLEFT", btn, "BOTTOMLEFT", 3, 2)
        btn._msuf2SelectionSweep = sweep
    end
    if not btn._msuf2Filling then
        local c = T.colors.pillActive
        if T.classicAtlas and not MenuSkin.IsActive() then
            -- The atlas shows the solid rim through its translucent center.
            -- Match the composite on the moving portion only.
            local rim, a = T.colors.navTextActive, c[4] or 1
            sweep:SetColorTexture(c[1] * a + rim[1] * (1 - a), c[2] * a + rim[2] * (1 - a),
                c[3] * a + rim[3] * (1 - a), 1)
        else
            sweep:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        end
        btn._msuf2Filling = true
        sweep:Show()
    end
    sweep:SetWidth(math.max(0.01, (btn:GetWidth() - 6) * value))
end
local function ButtonSetActive(self, active)
    active = active and true or false
    local before = self._msuf2LastSelection
    self._msuf2LastSelection, self._msuf2Active = active, active
    if self._msuf2Picture and not self._msuf2SelectionMotion then
        local ring = self._msuf2Ring
        if active and not ring then
            ring = T.SelectionRing(self, 0.13)
            self._msuf2Ring = ring
        end
        if ring then T.SelectRing(ring, active, before) end
    elseif before ~= nil and before ~= active and not self._msuf2SelectionMotion
        and not self._msuf2MotionSurface and self._msuf2SegmentChoice then
        M.Widgets.HighlightMotion(self, before, active, PaintButtonSelection, not self:IsEnabled())
    end
    ButtonVisual(self, active, self._msuf2Hover)
end
local function ButtonRefreshVisual(self)
    ButtonVisual(self, self._msuf2Active, self._msuf2Hover)
end
function T.ApplyButtonEnabled(btn, enabled)
    enabled = enabled and true or false
    if btn.IsEnabled then
        if (btn:IsEnabled() == true) == enabled then
            btn._msuf2Enabled = enabled
            return false
        end
    elseif btn._msuf2Enabled == enabled then
        return false
    end
    btn._msuf2Enabled = enabled
    if enabled then
        if btn.Enable then btn:Enable() end
    else
        if btn.Disable then btn:Disable() end
    end
    return true
end
local function ButtonSetEnabled(self, enabled)
    local rev = self._msuf2VisualRev or 0
    if not T.ApplyButtonEnabled(self, enabled) then return end
    if (self._msuf2VisualRev or 0) == rev then
        ButtonVisual(self, self._msuf2Active, self._msuf2Hover)
    end
end
-- Finalize the old field before a button changes the active page, bar or scope.
-- Search boxes and inputs that require an explicit Enter are left alone.
function T.CommitFocusedInput(button)
    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if focus and (focus._msuf2CommitOnPointer == true
        or (focus._msuf2ControlKind == "textinput" and focus._msuf2CommitOnBlur == true)) then
        -- Its own +/- button combines the draft and the step in a single write.
        local slider = focus._msuf2ControlPartOf
        if button and slider and slider.editBox == focus and (button == slider.minusButton or button == slider.plusButton) then return end
        focus:ClearFocus()
    end
end
-- The click checkpoint snapshots the whole profile, so it is opt-in
-- (_msuf2HistoryCheckpoint, set from T.Button's opts.history).
local function ButtonHistoryCheckpoint(self, ...)
    if self._msuf2SkipHistoryCheckpoint then return ... end
    local checkpoint = M.CheckpointHistory
    local label = self._msuf2HistoryLabel
        or (self.GetText and self:GetText())
        or "MSUF2 button"
    if label == "" then label = "MSUF2 button" end
    checkpoint(label, self._msuf2HistorySource or ("button:" .. tostring(self)))
    return ...
end
local function ButtonClickProxy(self, ...)
    if not self._msuf2AllowCombatClick then
        local blocked = M.BlockCombatAction() and true or false
        if blocked then return end
    end
    local handler = self._msuf2OnClickHandler
    T.CommitFocusedInput(self)
    if handler then
        -- Nav items play their own sound after accepting the destination.
        if not self._msuf2NavItem then M.Widgets.PlayMenuClickSound() end
        if not self._msuf2HistoryCheckpoint then return handler(self, ...) end
        -- Settle a scoped edit before the handler writes, or its undo step absorbs the click.
        if not self._msuf2SkipHistoryCheckpoint then M.SyncExternalHistoryState(false, "button", true) end
        return ButtonHistoryCheckpoint(self, handler(self, ...))
    end
end
local function ButtonSetScript(self, scriptType, handler)
    local rawSetScript = self._msuf2RawSetScript
    if scriptType == "OnClick" then
        self._msuf2OnClickHandler = type(handler) == "function" and handler or nil
        return rawSetScript(self, scriptType, self._msuf2OnClickHandler and ButtonClickProxy or handler)
    end
    return rawSetScript(self, scriptType, handler)
end
local BUTTON_STYLE_HOOKS = {
    OnMouseDown = T.CommitFocusedInput,
    OnEnter = function(self)
        self._msuf2Hover = true
        if MenuSkin.IsActive() and not self._msuf2HoverTextAccent then return end
        ButtonVisual(self, self._msuf2Active, true)
    end,
    OnLeave = function(self)
        self._msuf2Hover = nil
        if MenuSkin.IsActive() and not self._msuf2HoverTextAccent then return end
        ButtonVisual(self, self._msuf2Active, false)
    end,
    OnEnable = function(self)
        self._msuf2Enabled = true
        ButtonRefreshVisual(self)
    end,
    OnDisable = function(self)
        self._msuf2Enabled = false
        if self._msuf2HighlightMotion then self._msuf2HighlightMotion:Stop() end
        ButtonRefreshVisual(self)
    end,
}
-- A button without an explicit opts.history opts in only as page content:
-- a page handler may write settings without recording history itself. Core
-- widgets that record history (sliders, segments, dropdowns, scope bars) or
-- write nothing pass history = false; chrome outside the page scroll child
-- opts in explicitly where it writes the profile.
local function IsPageContent(parent)
    local scrollChild = M.scrollChild
    local frame = parent
    while frame and scrollChild do
        if frame == scrollChild then return true end
        frame = frame.GetParent and frame:GetParent() or nil
    end
    return false
end
local TAB_LABEL_INSET, TAB_MIN_WIDTH = 10, 56
function T.Button(parent, text, width, height, opts)
    local btn = PixelLayoutLeaf(CreateFrame("Button", nil, parent))
    btn._msuf2LabelColor = opts and opts.labelColor
    local history = opts and opts.history
    if history == nil then history = IsPageContent(parent) end
    btn._msuf2HistoryCheckpoint = history == true
    btn._msuf2Enabled = true
    btn:SetSize(width or 120, height or 24)
    if btn.SetHitRectInsets then btn:SetHitRectInsets(-2, -2, -2, -2) end
    -- Procedural superellipse parts are created lazily by ButtonVisual only
    -- when the native Menu2 painter draws (skipping 6 textures when skinned).
    if opts and opts.nav == "item" then
        btn._msuf2NavItem = true
    end
    if opts and opts.role then
        AssignButtonRoleFlags(btn, opts.role)
    end
    local isTab = opts and opts.tab == true
    local fontRole = (opts and opts.fontRole) or (isTab and "control" or nil)
    local label = T.Font(btn, "GameFontHighlightSmall", text or "", T.colors.muted, fontRole)
    if isTab then
        btn._msuf2SegmentChoice = true
        btn._msuf2TabLabelStyled = true
        label:SetPoint("LEFT", btn, "LEFT", TAB_LABEL_INSET, 0)
        label:SetPoint("RIGHT", btn, "RIGHT", -TAB_LABEL_INSET, 0)
        label:SetJustifyH("CENTER")
        label:SetWordWrap(false)
    else
        label:SetPoint("LEFT", 12, 0)
        label:SetPoint("RIGHT", -12, 0)
        label:SetJustifyH("LEFT")
    end
    btn._msuf2Label = label
    btn._msuf2SearchText = text or ""
    label._msuf2SearchText = text or ""
    -- noSearch is for component buttons (slider +/- steppers) that would be
    -- registered here only to be unregistered by MarkRuntimeControlComponent
    -- moments later.
    if text and text ~= ""
        and not (opts and opts.noSearch) then
        M.RegisterSearchWidget(btn, { label = text, kind = "button", anchor = label })
    end
    btn._msuf2RawSetScript = btn.SetScript
    btn.SetScript = ButtonSetScript
    btn.SetText, btn.GetText = ButtonSetText, ButtonGetText
    btn.SetActive, btn.RefreshVisual, btn.SetEnabled = ButtonSetActive, ButtonRefreshVisual, ButtonSetEnabled
    for script, handler in pairs(BUTTON_STYLE_HOOKS) do btn:SetScript(script, handler) end
    local initialActive = opts and opts.active == true or false
    btn._msuf2Active = initialActive
    if not (opts and opts.deferVisual) then
        ButtonVisual(btn, initialActive, false)
    end
    return btn
end
-- Selection buttons use the menu control font and keep the label inside the rim.
local tabMeasure
function T.StyleTabButton(button)
    button._msuf2SegmentChoice = true
    if button._msuf2TabLabelStyled then return button end
    local label = button._msuf2Label
    T.ApplyMenuFont(label, 0, "control")
    label:ClearAllPoints()
    label:SetPoint("LEFT", button, "LEFT", TAB_LABEL_INSET, 0)
    label:SetPoint("RIGHT", button, "RIGHT", -TAB_LABEL_INSET, 0)
    label:SetJustifyH("CENTER")
    label:SetWordWrap(false)
    button._msuf2TabLabelStyled = true
    return button
end

local function UnboundedTabTextWidth(label)
    return label.GetUnboundedStringWidth and tonumber(label:GetUnboundedStringWidth()) or 0
end

-- Prefer the visible label's metrics so font rendering uses the menu's scale.
-- Keep a probe for callers that need a width before the button exists.
function T.MeasureTabWidth(text, minimum, label)
    local width = label and UnboundedTabTextWidth(label) or 0
    if label and label:GetText() ~= text then
        local measure = label.GetUnboundedStringWidthForText
        width = measure and tonumber(measure(label, text)) or 0
    end
    if width <= 0 then
        if not tabMeasure then
            local owner = CreateFrame("Frame", nil, UIParent)
            tabMeasure = T.Font(owner, "GameFontHighlightSmall", "", T.colors.text, "control")
            tabMeasure:SetPoint("TOPLEFT")
            tabMeasure:SetAlpha(0)
            tabMeasure:SetWordWrap(false)
        end
        T.ApplyMenuFont(tabMeasure, 0, "control")
        T.SetTranslatedText(tabMeasure, text)
        width = UnboundedTabTextWidth(tabMeasure)
        if width <= 0 then width = tonumber(tabMeasure:GetStringWidth()) or 0 end
    end
    return math.max(tonumber(minimum) or TAB_MIN_WIDTH, math.ceil(width) + TAB_LABEL_INSET * 2 + 2)
end

local tabLayouts = setmetatable({}, { __mode = "k" })
local CHECKS_VISIBILITY = "checksVisibility"
function T.TrackTabLayout(owner, refresh, remeasureOnZoom)
    tabLayouts[owner] = remeasureOnZoom == true
    owner._msuf2TabLayoutRefresh = refresh
end
function T.TrackZoomTabLayout(owner, refresh, checksVisibility)
    T.TrackTabLayout(owner, refresh, true)
    if checksVisibility then tabLayouts[owner] = CHECKS_VISIBILITY end
end
function T.RefreshTabLayouts(zoomOnly)
    for owner, remeasureOnZoom in pairs(tabLayouts) do
        if not zoomOnly or remeasureOnZoom == CHECKS_VISIBILITY then
            owner:_msuf2TabLayoutRefresh()
        elseif remeasureOnZoom and owner:IsVisible() then
            owner:_msuf2TabLayoutRefresh()
        end
    end
end

function T.SkinDangerButton(btn) return T.ApplyButtonRole(btn, "danger") end
function T.SkinPrimaryButton(btn) return T.ApplyButtonRole(btn, "primary") end
function T.SkinSuccessButton(btn) return T.ApplyButtonRole(btn, "success") end
function T.ApplyButtonRole(btn, role)
    if not btn then return btn end
    AssignButtonRoleFlags(btn, role)
    if btn.RefreshVisual then btn:RefreshVisual() elseif btn.SetActive then btn:SetActive(btn._msuf2Active) end
    return btn
end
function T.RoleButton(parent, text, role, width, height)
    return T.Button(parent, text, width, height, { role = role })
end
-- T.Button pins its label to LEFT +12 / RIGHT -12, so any label wider than width-24 is silently
-- clipped. Hardcoded button widths therefore only ever fit the English string; every other locale
-- loses characters. This measures the translated label and resizes to it.
local BUTTON_LABEL_INSET = 24
function T.MeasureButtonWidth(btn, minWidth, maxWidth)
    if not btn then return tonumber(minWidth) or 0 end
    local label = btn._msuf2Label
    local width
    if label and label.GetStringWidth then
        local measure = label.GetUnboundedStringWidth or label.GetStringWidth
        local measured = measure(label)
        if type(measured) == "number" and measured > 0 then
            width = measured + BUTTON_LABEL_INSET + 1
        end
    end
    if not width then
        -- GetStringWidth answers 0 before the font is realized; fall back to the current width so
        -- callers never collapse a button to nothing.
        width = (btn.GetWidth and tonumber(btn:GetWidth())) or tonumber(minWidth) or 0
    end
    width = math.floor(width + 0.5)
    if minWidth and width < minWidth then width = minWidth end
    if maxWidth and width > maxWidth then width = maxWidth end
    return width
end
function T.FitButtonWidth(btn, minWidth, maxWidth)
    if not btn then return btn end
    btn:SetWidth(T.MeasureButtonWidth(btn, minWidth, maxWidth))
    return btn
end
local function CloseButtonVisual(btn, hover, down)
    if not btn then return end
    if MenuSkin.WindowAction(btn, "close", CloseButtonVisual, hover, down) then return end
    local fill = btn._msuf2CloseFill
    local edge = btn._msuf2CloseEdge
    local lineA = btn._msuf2CloseLineA
    local lineB = btn._msuf2CloseLineB
    local label = btn._msuf2CloseFallback
    local alpha = (btn.IsEnabled and not btn:IsEnabled()) and 0.42 or 1
    if fill and fill.SetVertexColor then
        if down then
            SetFillGradient(fill, { 0.310, 0.050, 0.070, 0.98 * alpha }, 0.16, -0.18)
        elseif hover then
            SetFillGradient(fill, { 0.230, 0.045, 0.065, 0.96 * alpha }, 0.14, -0.18)
        else
            SetFillGradient(fill, { T.colors.coreShadow[1], T.colors.coreShadow[2], T.colors.coreShadow[3], 0.92 * alpha }, 0.10, -0.20)
        end
    end
    if edge and edge.SetVertexColor then
        if hover or down then
            edge:SetVertexColor(T.colors.danger[1], T.colors.danger[2], T.colors.danger[3], 0.96 * alpha)
        else
            edge:SetVertexColor(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.78 * alpha)
        end
    end
    local lr, lg, lb = 1.00, hover and 0.88 or 0.72, hover and 0.86 or 0.78
    if lineA and lineA.SetVertexColor then lineA:SetVertexColor(lr, lg, lb, alpha) end
    if lineB and lineB.SetVertexColor then lineB:SetVertexColor(lr, lg, lb, alpha) end
    if label and label.SetTextColor then label:SetTextColor(lr, lg, lb, alpha) end
end
local CLOSE_BUTTON_HOOKS = {
    OnEnter = function(self)
        self._msuf2CloseHover = true
        CloseButtonVisual(self, true, self._msuf2CloseDown)
    end,
    OnLeave = function(self)
        self._msuf2CloseHover = nil
        self._msuf2CloseDown = nil
        CloseButtonVisual(self, false, false)
    end,
    OnMouseDown = function(self)
        self._msuf2CloseDown = true
        CloseButtonVisual(self, self._msuf2CloseHover, true)
    end,
    OnMouseUp = function(self)
        self._msuf2CloseDown = nil
        CloseButtonVisual(self, self._msuf2CloseHover, false)
    end,
    OnEnable = function(self) CloseButtonVisual(self, self._msuf2CloseHover, self._msuf2CloseDown) end,
    OnDisable = function(self) CloseButtonVisual(self, false, false) end,
}
local function SetupCloseButtonLine(line, parent)
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetSize(12, 2)
    line:SetPoint("CENTER", parent, "CENTER", 0, 0)
end
-- Use the thin title-bar close glyph without the window button's background.
function T.SearchClearButton(parent)
    local button = PixelLayoutLeaf(CreateFrame("Button", nil, parent))
    button:SetSize(20, 20)
    button:SetPoint("RIGHT", parent, "RIGHT", -1, 0)
    local glyph = button:CreateTexture(nil, "OVERLAY")
    glyph:SetTexture(T.media.captionControlIcons)
    SmoothTexture(glyph)
    glyph:SetTexCoord(0.75, 1, 0, 1)
    glyph:SetSize(16, 16)
    glyph:SetPoint("CENTER", button, "CENTER", 0, 0)
    button:SetAlpha(0.8)
    button:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
    button:SetScript("OnLeave", function(self) self:SetAlpha(0.8) end)
    return button
end

function T.CloseButton(parent)
    local btn = PixelLayoutLeaf(CreateFrame("Button", nil, parent))
    btn:SetScript("PreClick", M.Widgets.PlayMenuClickSound)
    btn:SetSize(24, 24)
    local fill, edge = T.CreateSuperellipseLayers(btn, "_msuf2Close", 2, "BACKGROUND", "BORDER")
    btn._msuf2CloseFill = fill
    btn._msuf2CloseEdge = edge
    local lineA, lineB = PixelLayoutLeaf(btn:CreateTexture(nil, "ARTWORK")), PixelLayoutLeaf(btn:CreateTexture(nil, "ARTWORK"))
    SetupCloseButtonLine(lineA, btn)
    SetupCloseButtonLine(lineB, btn)
    if lineA.SetRotation and lineB.SetRotation then
        lineA:SetRotation(math.pi * 0.25)
        lineB:SetRotation(-math.pi * 0.25)
    else
        lineA:Hide()
        lineB:Hide()
        local fallback = T.Font(btn, "GameFontHighlightSmall", "x", T.colors.danger)
        fallback:SetPoint("CENTER", btn, "CENTER", 0, 0)
        btn._msuf2CloseFallback = fallback
    end
    btn._msuf2CloseLineA = lineA
    btn._msuf2CloseLineB = lineB
    for script, handler in pairs(CLOSE_BUTTON_HOOKS) do btn:SetScript(script, handler) end
    CloseButtonVisual(btn, false, false)
    return btn
end
