local _, MSUF = ...
local shared = MSUF.CPFactoryShared.Core
local builders = shared.builders
local type = shared.type
local math_floor = shared.math_floor
local tonumber = shared.tonumber
local GetGlobalFontSettings = shared.GetGlobalFontSettings
local OverrideRGB = shared.OverrideRGB
local CP_ShapeTextures = shared.CP_ShapeTextures
local CP_UseNativeShapeFill = shared.CP_UseNativeShapeFill
local ClearShapeEdge = shared.ClearShapeEdge
local CP_ResolveBarPaths = shared.CP_ResolveBarPaths
local CP_ApplyRoundedSurface = shared.CP_ApplyRoundedSurface
local CP_LayoutBackground = shared.CP_LayoutBackground
local FILE = "ClassPower/MSUF_CP_Presentation.lua"
local ApplyResolvedFont = MSUF.Require("MSUF_ApplyResolvedFont", FILE)
local ResolveFontShadowMetrics = MSUF.Require("MSUF_ResolveFontShadowMetrics", FILE)
local PublicGlobals = MSUF.PublicGlobals

-- The main count, rune timers and native aura count share a single placement rule.
function shared.TextPlacement(bars)
    if not bars then return "CENTER", 0, 0 end
    local point = bars.classPowerTextAlign
    if point ~= "LEFT" and point ~= "RIGHT" then point = "CENTER" end
    return point, tonumber(bars.classPowerTextOffsetX) or 0, tonumber(bars.classPowerTextOffsetY) or 0
end

local ComposeFontFlags = MSUF.Require("MSUF_ComposeFontFlags", FILE)
local FontPathForKey = MSUF.Require("MSUF_GetFontPathForKey", FILE)
local ResolveSafeFontPath = MSUF.Require("MSUF_ResolveSafeFontPath", FILE)

-- Sparse presentation overrides belong to bars. The three existing size fields and
-- RESOURCE_TEXT remain authoritative for old profiles and the Colors page.
function shared.ResourceTextOptions(bars, kind)
    local styles = bars and bars.classPowerTextStyles
    if type(styles) == "table" and type(styles[kind]) == "table" then return styles[kind] end
end

function shared.ResourceTextSource(bars, kind)
    local own = shared.ResourceTextOptions(bars, kind)
    local parent = kind ~= "shared" and shared.ResourceTextOptions(bars, "shared")
    if not parent and (not own or own.Own ~= false) then return own end
    return MSUF.FontLayers.Source(own, "", parent, "")
end

-- Class count, rune timers and native aura count share the resource style.
-- Resolve only on setup/refresh. No value event inspects the profile or builds a style.
function shared.TextStyle(db, kind)
    kind = kind or "resource"
    local bars, general = db and db.bars, db and db.general
    local mirror = kind == "health" and bars and bars.playerHPBarUsePlayerText ~= false
    local config = mirror and MSUF.UF and MSUF.UF.Config
    local player = config and config.specs and config.specs.player
    if player and player.text and player.textColor and player.font then
        local color = player.text.healthTextColor or player.textColor
        return player.font, player.fontFlags, player.healthFontSize, color.r, color.g, color.b, color.a,
            player.fontShadow, player.fontShadowAlpha, player.fontShadowX, player.fontShadowY
    end
    local style = not mirror and shared.ResourceTextSource(bars, kind)
    local path, flags, r, g, b, size, shadow = GetGlobalFontSettings()
    path, flags, size = path or "Fonts\\FRIZQT__.TTF", flags or "OUTLINE", size or 14
    local alpha, opacity, x, y = 1, 1, 1, -1
    if general then
        alpha = math.max(0.7, math.min(1, tonumber(general.fontTextAlpha) or 1))
        opacity, x, y = ResolveFontShadowMetrics(general.fontShadowOpacity, general.fontShadowDistance, general.fontShadowStrength)
    end
    if kind == "pain" or kind == "arcane" then size = tonumber(bars and bars.classPowerFontSize) or 14 end
    if kind == "resource" then
        local cr, cg, cb = OverrideRGB(db and db.colorOverrides or general and general.classPowerColorOverrides, "RESOURCE_TEXT")
        if cr then r, g, b = cr, cg, cb end
    else
        -- The independent mana, HP and duration captions were white before they had color controls.
        r, g, b = 1, 1, 1
    end
    local key = general and general.fontKey
    if style then
        local face, render, outline = style.Font, style.Rendering, style.Outline
        if type(face) == "string" and face ~= "" and face ~= "GLOBAL" then
            key, path = face, FontPathForKey(face) or path
        end
        if render or outline then
            if outline ~= "OUTLINE" and outline ~= "THICKOUTLINE" and outline ~= "NONE" then
                outline = flags:find("THICKOUTLINE", 1, true) and "THICKOUTLINE"
                    or flags:find("OUTLINE", 1, true) and "OUTLINE" or "NONE"
            end
            local inherit = render ~= "SMOOTH" and render ~= "SHARP" and render ~= "SLUG"
            local sharp = render == "SHARP" or inherit and flags:find("MONOCHROME", 1, true) ~= nil
            local slug = render == "SLUG" or inherit and flags:find("SLUG", 1, true) ~= nil
            flags = ComposeFontFlags(outline, sharp, slug)
            shadow = not general or general.textBackdrop ~= false
        end
        if type(style.Shadow) == "boolean" then shadow = style.Shadow end
        if style.ShadowOpacity or style.ShadowDistance then
            opacity, x, y = ResolveFontShadowMetrics(style.ShadowOpacity, style.ShadowDistance, nil, opacity, x)
        end
        shadow = shadow and not flags:find("SLUG", 1, true)
        local localStyle = shared.ResourceTextOptions(bars, kind)
        local tint = localStyle and localStyle.Color
        if kind ~= "resource" and type(tint) == "table" then
            r, g, b = tonumber(tint[1]), tonumber(tint[2]), tonumber(tint[3])
        end
        if kind == "pain" or kind == "arcane" then size = math.max(6, math.min(48, tonumber(localStyle and localStyle.Size) or size)) end
    end
    return path, flags, size, r or 1, g or 1, b or 1, alpha, shadow == true, opacity, x, y, key
end

-- Setup only. Keep the bounded font attempt and include the actual shadow and tint
-- in the stamp so a color-only change invalidates already visible labels.
function shared.ApplyResourceCaption(db, kind, size, owner, first, center, last)
    local path, flags, _, r, g, b, a, shadow, opacity, x, y, key = shared.TextStyle(db, kind)
    if not shadow then opacity, x, y = 0, 0, 0 end
    path = ResolveSafeFontPath(path, size, flags, key)
    local stamp = table.concat({ path, size, flags, tonumber(MSUF_FontApplyEpoch) or 0, r, g, b, a, opacity, x, y,
        kind == "health" and db.bars.playerHPBarUsePlayerText ~= false and 1 or 0 }, ":")
    if owner._textFontStamp == stamp then return end
    local function Paint(fs)
        ApplyResolvedFont(fs, path, size, flags, key)
        fs:SetTextColor(r, g, b, a)
        fs:SetShadowColor(0, 0, 0, opacity)
        fs:SetShadowOffset(x, y)
        if kind == "health" then
            fs._phpTextR, fs._phpTextG, fs._phpTextB, fs._phpTextA = nil, nil, nil, nil
        end
    end
    Paint(first)
    if center then Paint(center) end
    if last then Paint(last) end
    owner._textFontStamp = stamp
    owner._captionR, owner._captionG, owner._captionB, owner._captionA = r, g, b, a
end

local function ApplyTextPlacement(region, anchor, point, ox, oy)
    if not (region and anchor) then return end
    if region._msufCPTextAnchor == anchor and region._msufCPTextPoint == point
        and region._msufCPTextOffsetX == ox and region._msufCPTextOffsetY == oy then return end
    region._msufCPTextAnchor, region._msufCPTextPoint = anchor, point
    region._msufCPTextOffsetX, region._msufCPTextOffsetY = ox, oy
    region:ClearAllPoints()
    region:SetPoint(point, anchor, point, ox, oy)
end

builders.PRESENTATION = function(E)
    local ApplyRoundedSurface = E.ApplyRoundedSurface or CP_ApplyRoundedSurface
    --- Bound once by PRESENTATION at controller load. RunActiveUpdate is the
    --- controller's active-mode dispatch (CP_RunActiveUpdate): Stagger, runes,
    --- aura, continuous and native modes each repaint with their own painter,
    --- never the segmented one.
    local CP, _cpDB, PT, CP_ResolveTexture, RunActiveUpdate

    local _cpFontRev

    local function CDM_GetScaledWidth(cdmFrame, targetFrame)
        local width = MSUF.Require("MSUF_GetCooldownAnchorScaledWidth", FILE)(cdmFrame, targetFrame)
        return width and math_floor(width + 0.5) or nil
    end

    local function CP_ApplyTextOffset()
        local point, ox, oy = shared.TextPlacement(_cpDB.bars)
        ApplyTextPlacement(CP.text, CP.textFrame, point, ox, oy)
        for i = 1, (CP.maxBars or 0) do
            local bar = CP.bars[i]
            ApplyTextPlacement(bar and bar._runeText, bar, point, ox, oy)
        end
    end

    local function ApplyClassPowerTextStyle(region, r, g, b, a, useShadow, shadowAlpha, shadowX, shadowY)
        if not region then return end
        region._msufCPBaseR, region._msufCPBaseG, region._msufCPBaseB, region._msufCPBaseA = r, g, b, a
        if region._msufCPTextColorR ~= r or region._msufCPTextColorG ~= g
            or region._msufCPTextColorB ~= b or region._msufCPTextColorA ~= a then
            region._msufCPTextColorR, region._msufCPTextColorG = r, g
            region._msufCPTextColorB, region._msufCPTextColorA = b, a
            region:SetTextColor(r, g, b, a)
        end
        local targetShadowAlpha = useShadow and shadowAlpha or 0
        local targetShadowX = useShadow and shadowX or 0
        local targetShadowY = useShadow and shadowY or 0
        if region._msufCPShadowAlpha ~= targetShadowAlpha then
            region:SetShadowColor(0, 0, 0, targetShadowAlpha)
        end
        if region._msufCPShadowX ~= targetShadowX or region._msufCPShadowY ~= targetShadowY then
            region:SetShadowOffset(targetShadowX, targetShadowY)
        end
        region._msufCPShadowAlpha = targetShadowAlpha
        region._msufCPShadowX, region._msufCPShadowY = targetShadowX, targetShadowY
    end

    local function ApplyClassPowerFont(region, fontPath, size, fontFlags)
        if not (region and region.SetFont) then return false end
        local ok, _, source = ApplyResolvedFont(region, fontPath, size, fontFlags)
        return ok == true and source ~= "fallback"
    end

    --- Font refresh is driven by global font serials and ClassPower options.
    --- Keep it stamped so profile/font changes repaint once instead of during
    --- every class-resource event.
    local function CP_ApplyFont()
        local fs = CP.text
        local path, flags, baseSize, tr, tg, tb, textAlpha, useShadow, shadowAlpha, shadowX, shadowY = shared.TextStyle(_cpDB)

        local fontSize = _cpDB.bars and _cpDB.fontSize or baseSize
        if fontSize < 6 then fontSize = 6 end

        local rev = (PublicGlobals.MSUF_FontPathSerial or 0) + fontSize * 1000003
        local fontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
        local changed = fs and (fs._msufCPFontPath ~= path or fs._msufCPFontFlags ~= flags)
        if fs and (changed or _cpFontRev ~= rev or fs._msufCPFontEpoch ~= fontEpoch) then
            ApplyClassPowerFont(fs, path, fontSize, flags)
            -- Stamp the bounded attempt, including fallback. Epoch transition
            -- owns the next retry and prevents class-resource hotpath retries.
            _cpFontRev = rev
            fs._msufCPFontEpoch, fs._msufCPFontPath, fs._msufCPFontFlags = fontEpoch, path, flags
        end

        local runeSize = fontSize - 2
        if runeSize < 6 then runeSize = 6 end
        for i = 1, (CP.maxBars or 0) do
            local bar = CP.bars[i]
            local rfs = bar and bar._runeText
            if rfs and (rfs._msufCPFontRev ~= rev or rfs._msufCPFontEpoch ~= fontEpoch
                or rfs._msufCPFontPath ~= path or rfs._msufCPFontFlags ~= flags) then
                ApplyClassPowerFont(rfs, path, runeSize, flags)
                rfs._msufCPFontRev = rev
                rfs._msufCPFontEpoch, rfs._msufCPFontPath, rfs._msufCPFontFlags = fontEpoch, path, flags
            end
        end

        ApplyClassPowerTextStyle(fs, tr, tg, tb, textAlpha, useShadow, shadowAlpha, shadowX, shadowY)
        for i = 1, (CP.maxBars or 0) do
            local bar = CP.bars[i]
            ApplyClassPowerTextStyle(bar and bar._runeText, tr, tg, tb, textAlpha,
                useShadow, shadowAlpha, shadowX, shadowY)
        end
        CP_ApplyTextOffset()
    end

    local function CP_ApplyColors(powerType)
        if RunActiveUpdate then RunActiveUpdate(powerType, CP.currentMax) end
    end

    --- Texture refresh is shared by bar and shape modes. Layout decides sizes;
    --- this function only replaces media, colour and native reverse-fill state.
    local function CP_RefreshTexture()
        local b = _cpDB.bars or {}
        local fgPath, bgPath = CP_ResolveBarPaths(b, CP_ResolveTexture)
        local native = CP.powerType == "WHIRLWIND" or CP.powerType == "SWEEPING_STRIKES"
        local shapeInfo = not native and CP_ShapeTextures(b.classPowerShape) or nil
        local activeFgPath = (shapeInfo and shapeInfo.fill) or fgPath
        local activeBgPath = (shapeInfo and shapeInfo.bg) or bgPath

        for i = 1, CP.maxBars do
            local bar = CP.bars[i]
            if bar then
                local textureChanged = bar._msufCPTexturePath ~= activeFgPath
                if textureChanged then
                    bar:SetStatusBarTexture(activeFgPath)
                    bar._msufCPTexturePath = activeFgPath
                    CP_UseNativeShapeFill(bar, b.classPowerFillReverse == true)
                end
                if bar._bg and bar._bg._msufCPTexturePath ~= activeBgPath then
                    bar._bg:SetTexture(activeBgPath)
                    bar._bg._msufCPTexturePath = activeBgPath
                end
                ClearShapeEdge(bar)
            end
        end
        if CP.bgTex and CP._msufCPBgTexturePath ~= activeBgPath then
            CP.bgTex:SetTexture(activeBgPath)
            CP._msufCPBgTexturePath = activeBgPath
        end
        local bgR, bgG, bgB = E.ResolveClassPowerBgColor(CP.powerType)
        local bgA = tonumber(b.classPowerBgAlpha) or 0.3
        CP.bgTex:SetVertexColor(bgR, bgG, bgB, shapeInfo and 0 or bgA)
        -- No mode painter colours the pip background behind a native aura bar.
        if native then CP_LayoutBackground(CP.bars[1]._bg, bgR, bgG, bgB, bgA) end
        ApplyRoundedSurface()
    end

    local API = {
        CDM_GetScaledWidth = CDM_GetScaledWidth,
        CP_ApplyTextOffset = CP_ApplyTextOffset,
        CP_ApplyFont = CP_ApplyFont,
        CP_ApplyColors = CP_ApplyColors,
        CP_RefreshTexture = CP_RefreshTexture,
    }

        CP, _cpDB, PT = E.CP, E._cpDB, E.PT
        CP_ResolveTexture, RunActiveUpdate = E.CP_ResolveTexture, E.RunActiveUpdate
        _cpFontRev = 0
    return API
end
