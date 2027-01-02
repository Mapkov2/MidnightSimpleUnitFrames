-- Profile-driven icon/text layout and per-unit font overrides; event ownership stays in Driver.

local _, MSUF = ...
local Castbars = MSUF.Require("MSUF", "Castbars/MSUF_CastbarVisuals.lua").Castbars
local Anchors = Castbars.Anchors
local Config = Castbars.Config
local Core = Castbars.Core
local Driver = Castbars.Driver
local Frames = Castbars.Frames
local KickReady = Castbars.KickReady
local PublicAPI = Castbars.PublicAPI
local Rounded = Castbars.Rounded
local Runtime = Castbars.Runtime
local Style = Castbars.Style
local Utils = Castbars.Utils
local Visuals = Castbars.Visuals
local Publish = PublicAPI.Publish
MSUF.Castbars = MSUF.Castbars or {}
local Visuals = MSUF.Castbars.Visuals or {}
MSUF.Castbars.Visuals = Visuals

local issecretvalue = issecretvalue

local IsSecretValue = issecretvalue

--- Providers that load before this file in every client TOC (State defaults,
--- Kernel, the Runtime colours and font registry, the castbar Core, Style and
--- Utils). A missing one is a load-order bug, so it fails here, loudly.
local FILE = "Castbars/MSUF_CastbarVisuals.lua"
local Require = MSUF.Require
local EnsureDB = Require("MSUF_EnsureDB", FILE)
local SetTextIfChangedFn = Require("MSUF_SetTextIfChanged", FILE)
local GetCastbarTextColor = Require("MSUF_GetCastbarTextColor", FILE)
local GetCastbarTargetNameColor = Require("MSUF_GetCastbarTargetNameColor", FILE)
local GetCastbarBackgroundColor = Require("MSUF_GetCastbarBackgroundColor", FILE)
local PixelLayoutRegion = Require("MSUF_PixelLayoutRegion", FILE)
local SnapToPixel = Require("MSUF_Snap", FILE)
local ResolveFontShadowMetrics = Require("MSUF_ResolveFontShadowMetrics", FILE)
local ApplyResolvedFont = Require("MSUF_ApplyResolvedFont", FILE)
local ResolveFontKeyPath = Require("MSUF_ResolveFontKeyPath", FILE)
local NormalizeCastbarTimeFormat = Require("MSUF_NormalizeCastbarTimeFormat", FILE)
local GetFontPath = Core.GetFontPath
local GetFontFlags = Core.GetFontFlags
local RefreshCastbarStyleCache = Core.RefreshCastbarStyleCache
local ApplyCastbarOutline = Style.ApplyCastbarOutline
local GetSpellNameShorteningConfig = Utils.GetCastbarSpellNameShorteningConfig
local RefreshCastbarSpellNameText = Utils.RefreshCastbarSpellNameText
local MeasureCastTimeShape = Utils.MeasureCastTimeShape

--- Providers that load after this file (Driver, InterruptReady, Rounded),
--- resolved when a castbar is laid out: every layout runs after the core
--- finished loading.
local function GeneralDB()
    return Config.EnsureSource().general
end

local function NormalizeUnit(unit)
    unit = tostring(unit or ""):lower()
    if unit:match("^boss") then return "boss" end
    if unit:match("^arena") then return "arena" end
    if unit == "player" or unit == "target" or unit == "focus" then return unit end
    return nil
end

local function UnitFromFrame(frame)
    if not frame then return nil end
    local fromCore = Core.GetCastbarUnitFromFrame
    local unit = type(fromCore) == "function" and fromCore(frame) or nil
    unit = NormalizeUnit(unit)
    if unit then return unit end
    if frame._msufIsBossCastbar then return "boss" end
    if frame._msufIsArenaCastbar then return "arena" end
    unit = NormalizeUnit(frame.unit or frame.MSUF_unit or frame._msufUnit)
    if unit then return unit end
    if frame == Frames.Get("bossPreview", 1) then return "boss" end
    -- MSUF_ArenaCastbarPreview1 is registered there; its name also answers "arena" below.
    if frame == Frames.Get("arenaPreview", 1) then return "arena" end
    local name = frame.GetName and frame:GetName() or nil
    if type(name) == "string" then
        if name:find("Boss", 1, true) or name:find("boss", 1, true) then return "boss" end
        if name:find("Arena", 1, true) or name:find("arena", 1, true) then return "arena" end
        if name:find("Player", 1, true) then return "player" end
        if name:find("Target", 1, true) then return "target" end
        if name:find("Focus", 1, true) then return "focus" end
    end
    return nil
end

local function PrefixForUnit(unit)
    if unit == "player" then return "castbarPlayer" end
    if unit == "target" then return "castbarTarget" end
    if unit == "focus" then return "castbarFocus" end
    if unit == "boss" then return "bossCast" end
    if unit == "arena" then return "arenaCast" end
    return nil
end

local CastbarFrameInset = Anchors.CastbarFrameInset

local function Num(value, fallback)
    value = tonumber(value)
    if value == nil then return fallback end
    return value
end

local function KeyPart(value)
    if value == nil then return "" end
    return tostring(value)
end

local function BoolKey(value)
    return value and "1" or "0"
end

--- Width/height reads can be secret/protected on some clients. Treat those as
--- "unknown" and keep the caller's fallback instead of propagating wrappers.
local function RegionNumber(region, method, fallback)
    if not (region and method and region[method]) then return fallback end
    local value = region[method](region)
    if IsSecretValue(value) then return fallback end
    return Num(value, fallback)
end

local function DetailNum(g, prefix, suffix, globalKey, fallback)
    local value = prefix and g[prefix .. suffix] or nil
    if value == nil and globalKey then value = g[globalKey] end
    return Num(value, fallback)
end

local function DetailString(g, prefix, suffix, globalKey, fallback)
    local value = prefix and g[prefix .. suffix] or nil
    if (value == nil or value == "") and globalKey then value = g[globalKey] end
    if value == nil or value == "" then value = fallback end
    return tostring(value or fallback or "")
end

Visuals.DetailNum = DetailNum
Visuals.DetailString = DetailString
Visuals.PrefixForUnit = PrefixForUnit

--- Boss and arena castbars keep their show toggles in flat keys (the Unit
--- page castbar keys and Defaults_Bars.lua), not in the per-prefix
--- <prefix>ShowIcon / <prefix>ShowSpellName family the other units use.
local POOL_SHOW_KEYS = {
    boss = { icon = "showBossCastIcon", name = "showBossCastName", time = "showBossCastTime" },
    arena = { icon = "showArenaCastIcon", name = "showArenaCastName", time = "showArenaCastTime" },
}

local function ShowIconForUnit(g, unit, prefix)
    local show = g.castbarShowIcon ~= false
    local poolKeys = POOL_SHOW_KEYS[unit]
    if poolKeys then
        if g[poolKeys.icon] ~= nil then show = g[poolKeys.icon] ~= false end
    elseif prefix and g[prefix .. "ShowIcon"] ~= nil then
        show = g[prefix .. "ShowIcon"] ~= false
    end
    return show
end

local function ShowSpellForUnit(g, unit, prefix)
    local show = g.castbarShowSpellName ~= false
    local poolKeys = POOL_SHOW_KEYS[unit]
    if poolKeys then
        if g[poolKeys.name] ~= nil then show = g[poolKeys.name] ~= false end
    elseif prefix and g[prefix .. "ShowSpellName"] ~= nil then
        show = g[prefix .. "ShowSpellName"] ~= false
    end
    return show
end

local function ShowTimeForUnit(g, unit)
    if unit == "player" then return g.showPlayerCastTime ~= false end
    if unit == "target" then return g.showTargetCastTime ~= false end
    if unit == "focus" then return g.showFocusCastTime ~= false end
    local poolKeys = POOL_SHOW_KEYS[unit]
    if poolKeys then return g[poolKeys.time] ~= false end
    return true
end

Visuals.ShowIconForUnit = ShowIconForUnit
Visuals.ShowSpellForUnit = ShowSpellForUnit
Visuals.ShowTimeForUnit = ShowTimeForUnit

local function NormalizeIconPosition(value)
    value = tostring(value or "LEFT"):upper():gsub("%s+", "_"):gsub("-", "_")
    if value == "INSIDELEFT" then value = "INSIDE_LEFT" end
    if value == "INSIDERIGHT" then value = "INSIDE_RIGHT" end
    if value == "RIGHT" or value == "INSIDE_LEFT" or value == "INSIDE_RIGHT" then return value end
    return "LEFT"
end
Visuals.NormalizeCastbarIconPosition = NormalizeIconPosition
Publish("MSUF_NormalizeCastbarIconPosition", Visuals.NormalizeCastbarIconPosition)

local function NormalizeTextPosition(value, fallback)
    value = tostring(value or fallback or "LEFT"):upper():gsub("%s+", "_"):gsub("-", "_")
    if value == "CENTER" or value == "RIGHT" or value == "ABOVE" or value == "BELOW" then return value end
    return "LEFT"
end

local function JustifyForTextPosition(position)
    if position == "LEFT" or position == "RIGHT" then return position end
    return "CENTER"
end

Visuals.JustifyForTextPosition = JustifyForTextPosition

local function NormalizeJustify(value, fallback)
    value = tostring(value or fallback or "LEFT"):upper()
    if value == "CENTER" or value == "RIGHT" then return value end
    return "LEFT"
end

local function NormalizeSpellNameTruncate(value)
    value = tostring(value or "AUTO"):upper()
    if value == "CLIP" or value == "NONE" then return value end
    return "AUTO"
end

local function Clamp(value, minValue, maxValue)
    value = tonumber(value) or minValue
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

local function ApplyIconZoom(texture, zoom)
    if not (texture and texture.SetTexCoord) then return end
    zoom = Clamp(zoom, 100, 200)
    local visible = 100 / zoom
    local inset = (1 - visible) * 0.5
    texture:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
end

Visuals.ApplyIconZoom = ApplyIconZoom

local function CastbarTextColor(g, prefix, suffix)
    local r = prefix and g[prefix .. suffix .. "ColorR"] or nil
    local green = prefix and g[prefix .. suffix .. "ColorG"] or nil
    local b = prefix and g[prefix .. suffix .. "ColorB"] or nil
    if r ~= nil or green ~= nil or b ~= nil then
        return Num(r, 1), Num(green, 1), Num(b, 1)
    end
    if suffix == "TargetName" then return GetCastbarTargetNameColor() end
    local cr, cg, cb = GetCastbarTextColor()
    return cr or 1, cg or 1, cb or 1
end

local function MonochromeFromFlags(flags)
    return tostring(flags or ""):upper():find("MONOCHROME", 1, true) ~= nil
end

local function SlugFromFlags(flags)
    return tostring(flags or ""):upper():find("SLUG", 1, true) ~= nil
end

local function ComposeFontFlags(outline, rendering, globalFlags)
    local inherited = rendering ~= "SLUG" and rendering ~= "SHARP" and rendering ~= "SMOOTH"
    outline = tostring(outline or "GLOBAL"):upper()
    if outline == "GLOBAL" or outline == "" then
        if inherited then return globalFlags end
        outline = globalFlags:find("THICKOUTLINE", 1, true) and "THICKOUTLINE"
            or globalFlags:find("OUTLINE", 1, true) and "OUTLINE" or "NONE"
    end
    local slug = rendering == "SLUG" or inherited and SlugFromFlags(globalFlags)
    local flags = ""
    if outline == "THICKOUTLINE" and not slug then
        flags = "THICKOUTLINE"
    elseif outline ~= "NONE" then
        flags = "OUTLINE"
    end
    if slug then
        flags = flags ~= "" and (flags .. ",SLUG") or "SLUG"
    elseif rendering == "SHARP" or inherited and MonochromeFromFlags(globalFlags) then
        flags = flags ~= "" and (flags .. ",MONOCHROME") or "MONOCHROME"
    end
    return flags
end

local function FontPathForSelection(value, globalPath)
    value = tostring(value or "GLOBAL")
    if value == "" or value == "GLOBAL" then return globalPath, nil end
    if value:find("\\", 1, true) or value:find("/", 1, true) then return value, value end
    local path = ResolveFontKeyPath(value)
    if type(path) == "string" and path ~= "" then return path, value end
    return value, value
end

--- The Fonts page writes its text shadow into the shared general table, but the
--- same controls also write a per-unit scope (Config.Read().player/target/focus/boss
--- with fontOverride). MSUF_FontRuntime refreshes exactly this unit's castbar
--- when that scope changes, so the castbar has to resolve the override too --
--- otherwise the refresh runs and the text keeps the shared value. Precedence
--- matches ResolveFontShadow in UnitFrames/Engine/MSUF_UF_Config.lua.
local function ResolveFontShadow(g, unit)
    local enabled = g.textBackdrop ~= false
    local alpha, x, y = ResolveFontShadowMetrics(
        g.fontShadowOpacity, g.fontShadowDistance, g.fontShadowStrength)
    local conf = unit and Config.Read()[unit]
    if type(conf) == "table" then
        local own = MSUF.UF and MSUF.UF.FontKeyOwned
        local function Owned(key) return own and own(conf, key) or not own and conf.fontOverride == true end
        if Owned("textBackdrop") and conf.textBackdrop ~= nil then enabled = conf.textBackdrop == true end
        local ownOpacity = Owned("fontShadowOpacity") and conf.fontShadowOpacity or nil
        local ownDistance = Owned("fontShadowDistance") and conf.fontShadowDistance or nil
        local ownStrength = Owned("fontShadowStrength") and conf.fontShadowStrength or nil
        if ownOpacity ~= nil or ownDistance ~= nil or ownStrength ~= nil then
            alpha, x, y = ResolveFontShadowMetrics(ownOpacity, ownDistance, ownStrength, alpha, x)
        end
    end
    return enabled, alpha, x, y
end

-- The player time painter also draws timers. Their own style has already
-- been resolved against the timer family by TimerBarVisuals.
local function TextStyleSource(g, base)
    local timer = g._msufTimerText
    if timer and (base == "castbarPlayerTime" or base == "castbarPlayerSpellName" and timer.styleLabel) then
        return timer, "time"
    end
    if base == "castbarText" or base == "castbarTimerText" then return MSUF.FontLayers.Source(g, base) end
    if g.castbarTextOwn == nil and g[base .. "Own"] ~= false then return g, base end
    return MSUF.FontLayers.Source(g, base, g, "castbarText")
end
Visuals.TextStyleSource = TextStyleSource

--- Castbar details can use global font settings or per-unit overrides. The
--- helper keeps all font-path, outline, color, alpha, and shadow rules in one
--- place so text layout functions only choose geometry.
local function ResolveTextStyle(g, unit, suffix, prefix)
    prefix = prefix or PrefixForUnit(unit)
    local requested = prefix .. suffix
    local style, base = TextStyleSource(g, requested)
    local flags = ComposeFontFlags(style[base .. "Outline"], style[base .. "Rendering"], GetFontFlags() or "OUTLINE")
    -- An old custom role still owns its unit shadow when its siblings start
    -- using the family. An unconfigured timer follows that same player clock.
    local shadowUnit = unit
    if base == "time" then
        if not style.usePlayerShadow then shadowUnit = nil end
    elseif g.castbarTextOwn ~= nil and (base ~= requested or g[requested .. "Own"] ~= nil) then shadowUnit = nil end
    local enabled, opacity, distance = ResolveFontShadow(g, shadowUnit)
    local shadow = style[base .. "Shadow"]
    if shadow ~= nil then enabled = shadow == true end
    local alpha, offset = style[base .. "ShadowOpacity"], style[base .. "ShadowDistance"]
    if alpha or offset then opacity, distance = ResolveFontShadowMetrics(alpha, offset, nil, opacity, distance) end
    local r, green, b = CastbarTextColor(g, prefix, suffix)
    return flags, enabled and not SlugFromFlags(flags), opacity, distance, r, green, b, Clamp(g.fontTextAlpha or 1, 0.7, 1), style[base .. "Font"]
end
Visuals.ResolveTextStyle = ResolveTextStyle

local function ApplyFont(fontString, g, unit, prefix, suffix, size)
    if not fontString then return true end
    local globalPath = GetFontPath() or (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
    local flags, shadowEnabled, shadowAlpha, shadowX, r, green, b, alpha, selected = ResolveTextStyle(g, unit, suffix, prefix)
    local fontPath, fontKey = FontPathForSelection(selected, globalPath)
    size = Clamp(size, 6, 128)
    -- The target-class writer later forwards secret RGB values directly with
    -- the native three-argument SetTextColor path. Keep opacity on the region
    -- for this one FontString so those safe recolors cannot reset it to 100%.
    local targetTextAlpha = suffix == "TargetName"
    local shadow = shadowEnabled and (KeyPart(shadowAlpha) .. ":" .. KeyPart(shadowX)) or "NONE"
    local fontCacheKey = fontPath .. "|"
        .. KeyPart(size) .. "|"
        .. KeyPart(flags) .. "|"
        .. KeyPart(r) .. "|"
        .. KeyPart(green) .. "|"
        .. KeyPart(b) .. "|"
        .. KeyPart(alpha) .. "|"
        .. shadow
    local fontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
    if fontString._msufCastbarFontKey == fontCacheKey
        and fontString._msufCastbarFontEpoch == fontEpoch
    then
        return fontString._msufCastbarFontReady == true
    end

    local requestedReady = false
    if fontString.SetFont then
        local ok, _, source = ApplyResolvedFont(fontString, fontPath, size, flags, fontKey)
        requestedReady = ok == true and source ~= "fallback"
    end
    -- Cache the bounded attempt, including readable fallback, for this epoch.
    -- The coordinator owns retries by advancing the epoch.
    fontString._msufCastbarFontKey = fontCacheKey
    fontString._msufCastbarFontEpoch = fontEpoch
    fontString._msufCastbarFontReady = requestedReady

    if fontString.SetTextColor then fontString:SetTextColor(r, green, b, targetTextAlpha and 1 or alpha) end
    if targetTextAlpha then
        -- This write replaced the colour the cast target writer
        -- (CastbarDriver ApplyCastTargetTextColor) remembers per cast, so its
        -- repaint after this pass (MSUF_RefreshCastTargetText) must write again.
        fontString._msufCastTargetColorPlain = false
        fontString._msufCastTargetClassSequence = false
        if fontString.SetAlpha then fontString:SetAlpha(alpha) end
    end

    if shadowEnabled then
        if fontString.SetShadowColor then fontString:SetShadowColor(0, 0, 0, shadowAlpha) end
        if fontString.SetShadowOffset then fontString:SetShadowOffset(shadowX, -shadowX) end
    elseif fontString.SetShadowOffset then
        fontString:SetShadowOffset(0, 0)
    end
    return requestedReady
end

local function IconTexture(frame)
    return frame and (frame.icon or frame.Icon
        or (frame.IconFrame and (frame.IconFrame.Icon or frame.IconFrame.icon))
        or frame.iconTexture or frame.IconTexture)
end

local function EnsureIconHost(frame)
    if frame._msufDetailIconHost then return frame._msufDetailIconHost end
    local host = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
    host:EnableMouse(false)
    frame._msufDetailIconHost = host
    return host
end

local function IconBorderEdge(host, thickness)
    local scale = host and host.GetEffectiveScale and host:GetEffectiveScale() or 1
    if scale <= 0 then scale = 1 end
    if PixelUtil and type(PixelUtil.GetNearestPixelSize) == "function" then
        local edge = PixelUtil.GetNearestPixelSize(thickness, scale, 1)
        if edge and edge > 0 then return edge end
    end
    return thickness
end

local function EnsureIconBorderEdges(border)
    if border.top then return end
    local top = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    local bottom = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    local left = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    local right = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    top:SetPoint("TOPLEFT", border, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 0)
    bottom:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 0)
    border.top, border.bottom, border.left, border.right = top, bottom, left, right
end

local function EnsureIconBorder(frame, iconHost)
    local border = frame._msufDetailIconBorder
    if not border then
        border = PixelLayoutRegion(CreateFrame("Frame", nil, frame))
        border:EnableMouse(false)
        frame._msufDetailIconBorder = border
    end
    EnsureIconBorderEdges(border)
    border:ClearAllPoints()
    border:SetAllPoints(iconHost)
    if border.SetFrameLevel and iconHost.GetFrameLevel then
        border:SetFrameLevel((iconHost:GetFrameLevel() or 0) + 2)
    end
    return border
end

local function HideIconBorder(frame)
    local border = frame and frame._msufDetailIconBorder
    if not border then return end
    frame._msufDetailIconBorderKey = nil
    border._msufIconBorderKey = nil
    border:Hide()
end

local function PaintIconBorder(border, host, style, thickness, g, edge, keepShown)
    style = tostring(style or "NONE"):upper()
    thickness = Num(thickness, 0)
    if style == "NONE" or style == "" or thickness <= 0 then
        if border.top then
            border.top:Hide()
            border.bottom:Hide()
            border.left:Hide()
            border.right:Hide()
        end
        if not keepShown then border:Hide() end
        border._msufIconBorderKey = nil
        border._msufIconBorderEdge = nil
        return
    end
    EnsureIconBorderEdges(border)
    local r, green, b, a = 0, 0, 0, 0.95
    if style == "CASTBAR" then
        r, green, b, a = Num(g.castbarBorderR, 0), Num(g.castbarBorderG, 0), Num(g.castbarBorderB, 0), Num(g.castbarBorderA, 1)
    end
    edge = edge or IconBorderEdge(host, thickness)
    if border._msufIconBorderEdge ~= edge then
        border.top:SetHeight(edge)
        border.bottom:SetHeight(edge)
        border.left:ClearAllPoints()
        border.left:SetPoint("TOPLEFT", border, "TOPLEFT", 0, -edge)
        border.left:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, edge)
        border.left:SetWidth(edge)
        border.right:ClearAllPoints()
        border.right:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, -edge)
        border.right:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, edge)
        border.right:SetWidth(edge)
        border._msufIconBorderEdge = edge
    end
    local key = edge .. "|" .. r .. "|" .. green .. "|" .. b .. "|" .. a
    if border._msufIconBorderKey ~= key then
        border.top:SetColorTexture(r, green, b, a)
        border.bottom:SetColorTexture(r, green, b, a)
        border.left:SetColorTexture(r, green, b, a)
        border.right:SetColorTexture(r, green, b, a)
        border._msufIconBorderKey = key
    end
    border.top:Show()
    border.bottom:Show()
    border.left:Show()
    border.right:Show()
    if not keepShown then border:Show() end
end
Visuals.PaintIconBorder = PaintIconBorder

-- Castbar icons take the aura icon shapes (Auras3/MSUF_Auras3_IconShape.lua).
local function IconShapes()
    local auras = MSUF.MSUF_Auras3
    return auras and auras.IconShape
end

--- The castbar icon shape a stored value draws (unset: rectangular). A castbar
--- has no portrait of its own to follow, so Shape.Resolve reads Follow Portrait
--- as rectangular.
function Visuals.ResolveIconShape(value)
    local shapes = IconShapes()
    if not shapes then return "RECTANGLE" end
    return (shapes.Resolve(value))
end

--- The icon shape of the castbar whose details use `prefix`.
function Visuals.IconShape(g, prefix)
    return Visuals.ResolveIconShape(DetailString(g, prefix, "IconShape", nil, "RECTANGLE"))
end

--- Masks `texture` (on `owner`) with the castbar icon shape and draws the shared
--- shaped ring in the border style's colour and thickness; a rectangular icon
--- keeps the square border its caller paints. The runtime and both menu
--- previews call this, so they agree. A never-shaped owner is left untouched.
function Visuals.ApplyIconShape(owner, texture, shape, style, thickness, g, size)
    local shapes = IconShapes()
    if not (shapes and owner) then return end
    shapes.ApplyIconShape(owner, shape, nil, true, texture)
    local shaped = shape ~= shapes.RECTANGLE
    if not (shaped or owner._msufA3ShapedStyleBorders) then return end
    style = tostring(style or "NONE"):upper()
    local ring
    if shaped and style ~= "NONE" and style ~= "" and (tonumber(thickness) or 0) > 0 then
        local r, green, b, a = 0, 0, 0, 0.95
        if style == "CASTBAR" then
            r, green, b, a = Num(g.castbarBorderR, 0), Num(g.castbarBorderG, 0), Num(g.castbarBorderB, 0), Num(g.castbarBorderA, 1)
        end
        ring = { borderEnabled = true, borderThickness = thickness, borderR = r, borderG = green, borderB = b, borderA = a }
    end
    shapes.ApplyIconBorder(owner, ring, size, shape)
end

local function ApplyIconBorder(frame, host, g, prefix, shape, size, icon)
    local style = DetailString(g, prefix, "IconBorderStyle", nil, "NONE"):upper()
    local thickness = Clamp(DetailNum(g, prefix, "IconBorderThickness", nil, 0), 0, 8)
    Visuals.ApplyIconShape(host, icon, shape, style, thickness, g, size)
    if shape ~= "RECTANGLE" or style == "NONE" or style == "" or thickness <= 0 then
        HideIconBorder(frame)
        return
    end
    local key = style .. "|" .. KeyPart(thickness) .. "|"
        .. KeyPart(g.castbarBorderR) .. "|" .. KeyPart(g.castbarBorderG) .. "|"
        .. KeyPart(g.castbarBorderB) .. "|" .. KeyPart(g.castbarBorderA)
    if frame._msufDetailIconBorderKey == key then return end
    frame._msufDetailIconBorderKey = key
    PaintIconBorder(EnsureIconBorder(frame, host), host, style, thickness, g)
end

--- Applies icon visibility and reserves statusbar space when the icon is outside
--- the bar. Inside-icon modes must not shrink the statusbar because text layout
--- still needs the full bar width.
local function ApplyIconLayout(frame, g, unit, prefix)
    local statusBar = frame and frame.statusBar
    if not statusBar then return end
    local icon = IconTexture(frame)
    local showIcon = ShowIconForUnit(g, unit, prefix)
    local barW = RegionNumber(frame, "GetWidth", nil) or RegionNumber(statusBar, "GetWidth", 250)
    local barH = RegionNumber(frame, "GetHeight", nil) or RegionNumber(statusBar, "GetHeight", 18)
    local size = DetailNum(g, prefix, "IconSize", "castbarIconSize", barH)
    if size == nil or size <= 0 then size = barH end
    size = Clamp(size, 6, 128)
    local zoom = Clamp(DetailNum(g, prefix, "IconZoom", "castbarIconZoom", 100), 100, 200)
    local spacing = Clamp(DetailNum(g, prefix, "IconSpacing", nil, 1), 0, 40)
    local x = DetailNum(g, prefix, "IconOffsetX", "castbarIconOffsetX", 0)
    local y = DetailNum(g, prefix, "IconOffsetY", "castbarIconOffsetY", 0)
    local position = NormalizeIconPosition(DetailString(g, prefix, "IconPosition", "castbarIconPosition", "LEFT"))
    local frameInset = CastbarFrameInset(frame, g)
    -- Shaped outlines extend out from the fill and need their own clearance.
    local fillExtension = frame._msufRoundedCastbarActive ~= true and frameInset or 0
    -- A square icon follows the bar's shape (Castbars/MSUF_CastbarRounded.lua).
    local shape = Rounded.RoundedCastbar_IconShape(frame, Visuals.IconShape(g, prefix))
    local flatPixelLayout = frame._msufPixelLayoutEnabled and frame._msufRoundedCastbarActive ~= true
    if flatPixelLayout then
        barW, barH = SnapToPixel(frame, barW), SnapToPixel(frame, barH)
        size, spacing = SnapToPixel(frame, size), SnapToPixel(frame, spacing)
        x, y = SnapToPixel(frame, x), SnapToPixel(frame, y)
    end
    local layoutKey = KeyPart(unit) .. "|" .. shape .. "|"
        .. BoolKey(icon ~= nil) .. "|"
        .. BoolKey(showIcon) .. "|"
        .. KeyPart(barW) .. "|"
        .. KeyPart(barH) .. "|"
        .. KeyPart(size) .. "|"
        .. KeyPart(zoom) .. "|"
        .. KeyPart(spacing) .. "|"
        .. KeyPart(x) .. "|"
        .. KeyPart(y) .. "|"
        .. position .. "|"
        .. KeyPart(frameInset) .. "|"
        .. KeyPart(fillExtension) .. "|"
        .. BoolKey(flatPixelLayout) .. "|"
        .. KeyPart(DetailString(g, prefix, "IconBorderStyle", nil, "NONE")) .. "|"
        .. KeyPart(DetailNum(g, prefix, "IconBorderThickness", nil, 0)) .. "|"
        .. KeyPart(g.castbarBorderR) .. "|"
        .. KeyPart(g.castbarBorderG) .. "|"
        .. KeyPart(g.castbarBorderB) .. "|"
        .. KeyPart(g.castbarBorderA)
    if frame._msufDetailIconLayoutKey == layoutKey then
        return
    end
    frame._msufDetailIconLayoutKey = layoutKey

    if icon then
        if showIcon then
            local host = EnsureIconHost(frame)
            host:SetSize(size, size)
            host:ClearAllPoints()
            if flatPixelLayout then
                local edge = (position == "RIGHT" or position == "INSIDE_RIGHT") and "BOTTOMRIGHT" or "BOTTOMLEFT"
                local inset = position == "INSIDE_LEFT" and spacing or position == "INSIDE_RIGHT" and -spacing or 0
                host:SetPoint(edge, frame, edge, x + inset, SnapToPixel(frame, (barH - size) * 0.5) + y)
            elseif position == "RIGHT" then
                host:SetPoint("RIGHT", frame, "RIGHT", x, y)
            elseif position == "INSIDE_RIGHT" then
                host:SetPoint("RIGHT", frame, "RIGHT", x - spacing, y)
            elseif position == "INSIDE_LEFT" then
                host:SetPoint("LEFT", frame, "LEFT", x + spacing, y)
            else
                host:SetPoint("LEFT", frame, "LEFT", x, y)
            end
            local resolveIconLevel = Core.ResolveCastbarIconFrameLevel
            local manualIconLevel = type(resolveIconLevel) == "function" and resolveIconLevel(unit, g) or nil
            if host.SetFrameLevel and statusBar.GetFrameLevel then host:SetFrameLevel(manualIconLevel or ((statusBar:GetFrameLevel() or 0) + 6)) end
            host:Show()
            if icon.SetParent and ((not icon.GetParent) or icon:GetParent() ~= host) then icon:SetParent(host) end
            icon:ClearAllPoints()
            icon:SetAllPoints(host)
            ApplyIconZoom(icon, zoom)
            if icon.SetDrawLayer then icon:SetDrawLayer("OVERLAY", 7) end
            if icon.SetShown then icon:SetShown(true) else icon:Show() end
            ApplyIconBorder(frame, host, g, prefix, shape, size, icon)
        else
            if icon.SetShown then icon:SetShown(false) else icon:Hide() end
            if frame._msufDetailIconHost then frame._msufDetailIconHost:Hide() end
            HideIconBorder(frame)
        end
    else
        if frame._msufDetailIconHost then frame._msufDetailIconHost:Hide() end
        HideIconBorder(frame)
    end

    local leftInset, rightInset = 0, 0
    if showIcon and icon then
        if position == "LEFT" then
            leftInset = size + spacing
        elseif position == "RIGHT" then
            rightInset = size + spacing
        end
    end
    -- Extend the adjacent fill within the reserved slot. Keep the icon's original anchor.
    if leftInset + rightInset > barW - 8 then
        leftInset, rightInset = 0, 0
    elseif leftInset > 0 then
        leftInset = Clamp(leftInset + x - fillExtension, 0, leftInset)
    elseif rightInset > 0 then
        rightInset = Clamp(rightInset - x - fillExtension, 0, rightInset)
    end
    statusBar:ClearAllPoints()
    statusBar:SetPoint("TOPLEFT", frame, "TOPLEFT", leftInset + frameInset, -frameInset)
    statusBar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(rightInset + frameInset), frameInset)
    if statusBar.SetSize then
        statusBar:SetSize(math.max(1, barW - leftInset - rightInset - (frameInset * 2)), math.max(1, barH - (frameInset * 2)))
    end
    if frame.backgroundBar and frame.backgroundBar.SetAllPoints then
        frame.backgroundBar:ClearAllPoints()
        frame.backgroundBar:SetAllPoints(statusBar)
    end
end

-- Rounded transitions can change the clearance beside an outside icon and its shape.
function Visuals.RefreshIconLayout(frame)
    local unit = frame._msufCastbarDetailLayoutUnit
    if unit then ApplyIconLayout(frame, GeneralDB(), unit, PrefixForUnit(unit)) end
end

local function SetTextIfChanged(fontString, text)
    SetTextIfChangedFn(fontString, text or "")
end

local function AnchorFontString(fs, relativeTo, position, x, y, defaultJustify, scaleFn)
    if not (fs and relativeTo) then return end
    local justify
    if position == "CENTER" then
        justify = defaultJustify or "CENTER"
    elseif position == "RIGHT" then
        justify = defaultJustify or "RIGHT"
    elseif position == "ABOVE" or position == "BELOW" then
        justify = defaultJustify or "CENTER"
    else
        justify = defaultJustify or "LEFT"
    end
    if fs._msufCastbarAnchorRelativeTo == relativeTo
        and fs._msufCastbarAnchorPosition == position
        and fs._msufCastbarAnchorX == x
        and fs._msufCastbarAnchorY == y
        and fs._msufCastbarAnchorJustify == justify
        and fs._msufCastbarAnchorScale == scaleFn
    then
        return
    end
    fs._msufCastbarAnchorRelativeTo = relativeTo
    fs._msufCastbarAnchorPosition = position
    fs._msufCastbarAnchorX = x
    fs._msufCastbarAnchorY = y
    fs._msufCastbarAnchorJustify = justify
    fs._msufCastbarAnchorScale = scaleFn
    fs:ClearAllPoints()
    local point, relativePoint = "LEFT", "LEFT"
    if position == "CENTER" or position == "RIGHT" then
        point, relativePoint = position, position
    elseif position == "ABOVE" then
        point, relativePoint, y = "BOTTOM", "TOP", y + 2
    elseif position == "BELOW" then
        point, relativePoint, y = "TOP", "BOTTOM", y - 2
    else
        x = 2 + x
    end
    if scaleFn then x, y = scaleFn(x), scaleFn(y) end
    fs:SetPoint(point, relativeTo, relativePoint, x, y)
    -- SetJustifyH on a rect that is still unresolved after an anchor change
    -- leaves the FontString stuck on its previous alignment, so the Alignment
    -- setting stayed invisible until a later width/font change re-laid the
    -- string out. Blizzard resolves the rect first for the same reason (see
    -- EncounterTimelineTimerEventMixin:UpdateNameTextLayout). This runs on the
    -- cold path only: the cache above already returned for unchanged anchors.
    if fs.GetRect then fs:GetRect() end
    fs:SetJustifyH(justify)
end

--- A size of 0 follows: the unit's spell name the shared castbar text size, that one the global font size.
local function ResolveSpellTextFontSize(g, prefix)
    local baseSize = Num(g.castbarSpellNameFontSize, 0)
    if baseSize <= 0 then baseSize = Num(g.fontSize, 14) end
    local size = DetailNum(g, prefix, "SpellNameFontSize", nil, baseSize)
    if not size or size <= 0 then size = baseSize end
    return size
end

local function ResolveTimeTextFontSize(g, prefix)
    local baseSize = Num(g.castbarTimeFontSize, 0)
    if baseSize <= 0 then baseSize = ResolveSpellTextFontSize(g, prefix) end
    local size = DetailNum(g, prefix, "TimeFontSize", nil, baseSize)
    if not size or size <= 0 then size = baseSize end
    return Clamp(size, 6, 128)
end

Visuals.ResolveTimeTextFontSize = ResolveTimeTextFontSize
Visuals.ResolveSpellTextFontSize = ResolveSpellTextFontSize

local TEXT_GAP = 8

--- Measured once per font and shape, a repeated layout only compares.
local function TimeShapeWidth(fs, shape)
    local font, epoch = fs._msufCastbarFontKey, fs._msufCastbarFontEpoch
    if fs._msufTimeShape == shape and fs._msufTimeShapeFont == font and fs._msufTimeShapeEpoch == epoch then
        return fs._msufTimeShapeWidth
    end
    local width = MeasureCastTimeShape(fs, shape)
    -- A font that is not ready yet is measured again.
    fs._msufTimeShape = fs._msufCastbarFontReady == true and width > 0 and shape or nil
    fs._msufTimeShapeFont, fs._msufTimeShapeEpoch, fs._msufTimeShapeWidth = font, epoch, width
    return width
end

local function TimeTextReserve(frame, g, prefix, statusW)
    local size = ResolveTimeTextFontSize(g, prefix)
    local format = tostring(DetailString(g, prefix, "TimeFormat", nil, "CURRENT")
        or (frame and frame._msufCastTimeFormat) or "CURRENT"):upper()
    local widthFactor = (format == "CURRENT" or format == "") and 3.2 or 6.8
    local reserve = math.floor(size * widthFactor + 8.5)
    local cap = math.floor((tonumber(statusW) or 250) * 0.45 + 0.5)
    if cap > 0 and reserve > cap then reserve = cap end
    reserve = math.max(44, reserve)
    -- The layout outlives the cast it was made in: measure the longest time in this format, never the one shown now.
    -- Only the remaining time stops at ">300" when casts over 300 s are shown.
    format = NormalizeCastbarTimeFormat(format)
    local total = g.castbarHideLongCasts == false and "0000.0" or "000.0"
    local shape = format:find("ELAPSED", 1, true) and total or "000.0"
    if format:find("_", 1, true) then shape = shape .. " / " .. total end
    local extra = math.max(0, TimeShapeWidth(frame.timeText, shape) - reserve)
    -- What it needs beyond the estimate comes out of the cosmetic gap first.
    return reserve + extra, math.max(0, TEXT_GAP - extra)
end

local function TimeTextAnchor(g, unit, prefix)
    local pool = POOL_SHOW_KEYS[unit] ~= nil
    local x = DetailNum(g, prefix, "TimeOffsetX", not pool and "castbarPlayerTimeOffsetX" or nil, pool and 0 or -2)
    local position = NormalizeTextPosition(DetailString(g, prefix, "TimePosition", nil, "RIGHT"), "RIGHT")
    return position, pool and x - 2 or x
end

local function TextBand(position)
    return (position == "ABOVE" or position == "BELOW") and position or "INSIDE"
end

local function SpellTextSpace(frame, g, unit, prefix, statusW, position, x)
    local left, right = 0, statusW
    local timerCentered, gap = false, TEXT_GAP
    if frame.timeText and ShowTimeForUnit(g, unit) then
        local timePosition, timeX = TimeTextAnchor(g, unit, prefix)
        if TextBand(position) == TextBand(timePosition) then
            local reserve
            reserve, gap = TimeTextReserve(frame, g, prefix, statusW)
            if timePosition == "LEFT" then
                left = Clamp(2 + timeX + reserve, 0, statusW - 1)
            elseif timePosition == "RIGHT" then
                right = Clamp(statusW + timeX - reserve, 1, statusW)
            else
                timerCentered = true
                local timerLeft = Clamp(statusW / 2 + timeX - reserve / 2, 0, statusW)
                local timerRight = Clamp(statusW / 2 + timeX + reserve / 2, 0, statusW)
                local preferRight = position == "RIGHT" or (position ~= "LEFT" and statusW - timerRight > timerLeft)
                if preferRight then left = math.min(statusW - 1, timerRight)
                else right = math.max(1, timerLeft) end
            end
        end
    end
    if position == "LEFT" then
        local edge = Clamp(left + 2 + x, left, right - 1)
        return edge - 2, right - edge, gap
    elseif position == "RIGHT" then
        local edge = Clamp(right + x, left + 1, right)
        return edge - statusW, edge - left, gap
    end
    -- Center on the bar unless the timer takes the middle slot in this band.
    local center = statusW / 2 + x
    if position ~= "CENTER" or timerCentered then
        center = Clamp((left + right) / 2 + x, left + .5, right - .5)
        x = center - statusW / 2
    end
    return x, math.max(0, 2 * math.min(center - left, right - center)), gap
end

--- Spell text width is derived from remaining statusbar space after reserving
--- time text. This prevents the two font strings from fighting over the same
--- pixels when users increase font size.
local function ApplySpellTextLayout(frame, g, unit, prefix)
    local fs = frame and frame.castText
    local statusBar = frame and frame.statusBar
    if not (fs and statusBar) then return true end
    local show = ShowSpellForUnit(g, unit, prefix)
    fs:Show()
    fs:SetAlpha(show and 1 or 0)
    if not show then
        SetTextIfChanged(fs, "")
        return true
    end

    local size = ResolveSpellTextFontSize(g, prefix)
    local fontReady = ApplyFont(fs, g, unit, prefix, "SpellName", size)

    if fs.SetMaxLines then fs:SetMaxLines(1) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end

    local x = DetailNum(g, prefix, "TextOffsetX", nil, 0)
    local y = DetailNum(g, prefix, "TextOffsetY", nil, 0)
    local position = NormalizeTextPosition(DetailString(g, prefix, "SpellNamePosition", nil, "LEFT"), "LEFT")

    local statusW = math.max(1, RegionNumber(statusBar, "GetWidth", nil) or RegionNumber(frame, "GetWidth", 250))
    local maxWidth = DetailNum(g, prefix, "SpellNameMaxWidth", nil, 0)
    local truncate = NormalizeSpellNameTruncate(DetailString(g, prefix, "SpellNameTruncate", nil, "AUTO"))
    local shortening, shorteningMaxLen, shorteningReserved = GetSpellNameShorteningConfig(frame)
    local width, autoHardMax
    if truncate == "NONE" then
        width = math.max(statusW, 1000)
    else
        local room, gap
        x, room, gap = SpellTextSpace(frame, g, unit, prefix, statusW, position, x)
        local reserved = shortening and (tonumber(shorteningReserved) or 0) or 0
        local hardMax = math.max(1, room - reserved)
        if truncate == "CLIP" and maxWidth and maxWidth > 0 then
            width = math.min(maxWidth, hardMax)
        else
            width, autoHardMax = math.max(math.min(20, hardMax), hardMax - gap), hardMax
        end
    end
    AnchorFontString(fs, statusBar, position, x, y, JustifyForTextPosition(position))
    if shortening then
        -- "Max name length" is a character budget, but restricted unit cast
        -- names can be secret in combat and therefore cannot legally pass
        -- through Lua substring/concatenation. Translating the budget into
        -- pixels gives those values the same truncation contract from WoW's
        -- one-line FontString renderer, on this cold layout path only.
        local shorteningWidth = math.floor(((tonumber(shorteningMaxLen) or 30) * size * 0.60) + 6.5)
        shorteningWidth = math.max(40, math.min(800, shorteningWidth))
        if autoHardMax and shorteningWidth > width then
            -- The budget wants more room than the comfortable auto width left.
            -- Hand back the cosmetic padding up to the timer's own pixels;
            -- clamping to the comfortable width instead made the renderer cut
            -- names well below the configured character count (GitHub #121).
            width = math.min(shorteningWidth, autoHardMax)
        else
            width = math.min(width, shorteningWidth)
        end
    end
    if fs.SetWidth then fs:SetWidth(width) end

    -- Hand the box to the warm shortener so it can cut the real string to fit
    -- instead of leaving that to the renderer. NONE opts out of length-driven
    -- truncation entirely, so it opts out of the fit as well. This must land
    -- before the refresh below, which is what consumes it.
    frame._msufSpellTextFitWidth = (shortening and truncate ~= "NONE") and width or nil

    RefreshCastbarSpellNameText(frame)
    return fontReady
end

Visuals.AnchorText = AnchorFontString

local function ApplyTimeTextLayout(frame, g, unit, prefix)
    local fs = frame and frame.timeText
    local statusBar = frame and frame.statusBar
    if not (fs and statusBar) then return true end
    local show = ShowTimeForUnit(g, unit)
    local size = ResolveTimeTextFontSize(g, prefix)
    local fontReady = ApplyFont(fs, g, unit, prefix, "Time", size)
    fs:Show()
    fs:SetAlpha(show and 1 or 0)
    if not show then
        SetTextIfChanged(fs, "")
        return fontReady
    end

    if fs.SetMaxLines then fs:SetMaxLines(1) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    local position, x = TimeTextAnchor(g, unit, prefix)
    local y = DetailNum(g, prefix, "TimeOffsetY", not POOL_SHOW_KEYS[unit] and "castbarPlayerTimeOffsetY" or nil, 0)
    AnchorFontString(fs, statusBar, position, x, y, JustifyForTextPosition(position))
    return fontReady
end

local function ApplyCastTargetTextLayout(frame, g, unit, prefix)
    local fs = frame and frame.castTargetText
    local statusBar = frame and frame.statusBar
    if not (fs and statusBar) then return true end

    local size = DetailNum(g, prefix, "TargetNameFontSize", nil, 10)
    if not size or size <= 0 then size = 10 end
    local fontReady = ApplyFont(fs, g, unit, prefix, "TargetName", size)

    if fs.SetMaxLines then fs:SetMaxLines(1) end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end

    local x = DetailNum(g, prefix, "TargetNameOffsetX", nil, 0)
    local y = DetailNum(g, prefix, "TargetNameOffsetY", nil, 1)
    local position = NormalizeTextPosition(DetailString(g, prefix, "TargetNamePosition", nil, "BELOW"), "BELOW")
    local justify = NormalizeJustify(DetailString(g, prefix, "TargetNameAlign", nil, "RIGHT"), "RIGHT")
    local statusW = RegionNumber(statusBar, "GetWidth", 250)
    if fs.SetWidth then fs:SetWidth(math.max(20, statusW - 4)) end
    AnchorFontString(fs, statusBar, position, x, y, justify)
    return fontReady
end

--- Public visual entry for one frame. Call this after frame creation, anchoring,
--- profile changes, or castbar size changes.
local function ApplyCastbarDetailLayout(frame, forcedUnit, general)
    if not (frame and frame.statusBar) then return end
    local unit = NormalizeUnit(forcedUnit) or UnitFromFrame(frame)
    local prefix = PrefixForUnit(unit)
    if not prefix then return end
    local g = general or GeneralDB()
    if frame.latencyBar then
        frame.latencyBar:SetColorTexture(tonumber(g.castbarLatencyR) or 1, tonumber(g.castbarLatencyG) or 0,
            tonumber(g.castbarLatencyB) or 0, tonumber(g.castbarLatencyA) or 0.25)
    end
    ApplyIconLayout(frame, g, unit, prefix)
    local timeFontReady = ApplyTimeTextLayout(frame, g, unit, prefix)
    local spellFontReady = ApplySpellTextLayout(frame, g, unit, prefix)
    local targetFontReady = ApplyCastTargetTextLayout(frame, g, unit, prefix)
    if g.castbarArtworkEnabled or frame._msufCastbarArtwork then
        MSUF.MSUF_CastbarStyle:ApplyCastbarArtwork(frame, frame.statusBar, frame.castText,
            ShowSpellForUnit(g, unit, prefix) and g[prefix .. "SpellNamePosition"] == "BELOW", g)
    end
    frame._msufCastbarDetailLayoutUnit = unit
    frame._msufCastbarDetailLayoutFontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
    frame._msufCastbarDetailLayoutVisualRev = tonumber(Config.styleRevision) or 1
    frame._msufCastbarDetailFontsReady = timeFontReady ~= false
        and spellFontReady ~= false
        and targetFontReady ~= false
    if frame._msufIsPreview ~= true then
        Driver.RefreshCastTargetText(frame)
    end
end

Visuals.ApplyCastbarDetailLayout = ApplyCastbarDetailLayout
Visuals.ApplyDetailLayout = ApplyCastbarDetailLayout

--- Refreshes one existing frame without touching cast state. This is used by the
--- global visual refresh and by profile/style changes.
local function RefreshCastbarFrame(frame, forcedUnit, general)
    if not (frame and frame.statusBar) then
        return
    end

    ApplyCastbarOutline(frame, false)

    KickReady.KickReady_ApplyLayout(frame)

    if frame.MSUF_castActive then
        KickReady.KickReady_RefreshFrame(frame, nil)
    end

    if frame.backgroundBar then
        local red, green, blue, alpha = GetCastbarBackgroundColor()
        frame.backgroundBar:SetVertexColor(red or 0.176, green or 0.176, blue or 0.176, alpha or 1)
    end

    if frame.statusBar then
        RefreshCastbarStyleCache(frame)

        if frame.MSUF_cachedCastbarTexture then
            frame.statusBar:SetStatusBarTexture(frame.MSUF_cachedCastbarTexture)
        end

        if frame.backgroundBar and frame.MSUF_cachedCastbarBackgroundTexture then
            frame.backgroundBar:SetTexture(frame.MSUF_cachedCastbarBackgroundTexture)
        end

        -- A real cast brings its fill direction along; a preview only has the settings.
        if frame._msufIsPreview or frame.MSUF_testMode then
            Runtime.ApplyCastbarTimerDirection(frame.statusBar, nil, Utils.GetCastbarReverseFillForFrame(frame, false))
        end
    end

    Rounded.RoundedCastbar_RefreshFrame(frame)

    ApplyCastbarDetailLayout(frame, forcedUnit, general)
end
Visuals.RefreshCastbarFrame = RefreshCastbarFrame
Visuals.RefreshFrame = RefreshCastbarFrame

Visuals.NormalizeCastbarTextPosition = NormalizeTextPosition
Publish("MSUF_NormalizeCastbarTextPosition", Visuals.NormalizeCastbarTextPosition)

Visuals.NormalizeCastbarTextJustify = NormalizeJustify
Publish("MSUF_NormalizeCastbarTextJustify", Visuals.NormalizeCastbarTextJustify)

Visuals.NormalizeCastbarTruncate = NormalizeSpellNameTruncate
Publish("MSUF_NormalizeCastbarTruncate", Visuals.NormalizeCastbarTruncate)
