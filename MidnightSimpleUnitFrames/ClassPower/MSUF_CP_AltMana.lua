--- ClassPower/MSUF_CP_AltMana.lua
--- Alt Mana class-power module. Loaded before the controller, which binds it
--- once (ALT_MANA) instead of carrying the AltMana implementation inline.

local _, MSUF = ...
local FILE = "ClassPower/MSUF_CP_AltMana.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

local builders = MSUF.Require("MSUF_CP_CONST", FILE).BuilderRegistry("MSUF_CP_CORE_BUILDERS")

--- Bound once by ALT_MANA at controller load: the controller's AltMana state,
--- its cached profile, the class facts and the APIs it injects.
builders.ALT_MANA = function(E)
local AM, _cpDB, PT, PLAYER_CLASS, GetSpec, NotSecret, Ownership
local UnitPowerType, UnitPower, UnitPowerMax, UnitPowerPercent, SCALE_100
local SMOOTH_INTERP
local tonumber = tonumber
local CreateFrame, ResolveClassPowerColor, ResolveClassPowerBgColor, GetBarTexture
local SetModeText, ModeNeedsPercent
local GetFontPath = MSUF.Require("MSUF_GetFontPath", FILE)
local GetFontFlags = MSUF.Require("MSUF_GetFontFlags", FILE)
local ApplyResolvedFont = MSUF.Require("MSUF_ApplyResolvedFont", FILE)
local ResolveSafeFontPath = MSUF.Require("MSUF_ResolveSafeFontPath", FILE)

local function ApplyRoundedSurface()
    local rounded = MSUF.RoundedSurface
    local apply = rounded and rounded.ApplyAltMana
    if type(apply) == "function" then apply(AM) end
end

local function NeedsAltManaBar()
    --- The Player surface already represents Mana -> no duplicate alt bar.
    local ownership = Ownership
    if ownership.playerManaOverride then return false end
    if ownership.eleMaelstrom then return false end
    if ownership.augEvoker then return true end
    if ownership.shadowMana then return false end
    local pType = UnitPowerType("player")
    local knownType = NotSecret(pType)
    if knownType and (pType == nil or pType == PT.Mana) then return false end
    local maxMana = UnitPowerMax("player", PT.Mana)
    if NotSecret(maxMana) and maxMana ~= nil and maxMana <= 0 then
        return false
    end
    if not knownType then
        local SPECS_NEED_ALT = {
            PRIEST  = { [3] = true },
            SHAMAN  = { [1] = true, [2] = true },
            DRUID   = { [1] = true, [2] = true, [3] = true },
            PALADIN = { [3] = true },
            MONK    = { [3] = true },
        }
        local specs = SPECS_NEED_ALT[PLAYER_CLASS]
        if not specs then return false end
        local si = GetSpec and GetSpec()
        return si and specs[si] or false
    end
    return true
end

local function AM_Create(playerFrame)
    if AM.container then return end

    local c = PixelLayoutRegion(CreateFrame("Frame", "MSUF_AltManaContainer", playerFrame._msufHealthVisualRoot or playerFrame))
    local layers = MSUF.UF and MSUF.UF.Layers
    local layer = _cpDB.bars and _cpDB.bars.classPowerFrameLevelOffset
    c:SetFrameLevel(layers and layers.ElementLevel and layers.ElementLevel(layer, 5, 0)
        or (playerFrame:GetFrameLevel() + 2))
    c:Hide()
    AM.container = c

    local bg = PixelLayoutRegion(c:CreateTexture(nil, "BACKGROUND"))
    bg:SetTexture("Interface\\Buttons\\WHITE8x8")
    bg:SetAllPoints(c)
    AM.bgTex = bg

    local border = PixelLayoutRegion(CreateFrame("Frame", nil, c))
    border:EnableMouse(false)
    border:SetPoint("TOPLEFT", c, "TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 1, -1)
    local top = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    local bottom = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    local left = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    local right = PixelLayoutRegion(border:CreateTexture(nil, "OVERLAY"))
    top:SetColorTexture(0, 0, 0, 1)
    bottom:SetColorTexture(0, 0, 0, 1)
    left:SetColorTexture(0, 0, 0, 1)
    right:SetColorTexture(0, 0, 0, 1)
    top:SetPoint("TOPLEFT", border, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 0)
    top:SetHeight(1)
    bottom:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(1)
    left:SetPoint("TOPLEFT", border, "TOPLEFT", 0, -1)
    left:SetPoint("BOTTOMLEFT", border, "BOTTOMLEFT", 0, 1)
    left:SetWidth(1)
    right:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, -1)
    right:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", 0, 1)
    right:SetWidth(1)
    border._edges = { top, bottom, left, right }
    border:SetFrameLevel(c:GetFrameLevel() + 1)
    AM._border = border

    local bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, c))
    bar:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", 0, 0)
    bar:SetMinMaxValues(0, 100)
    bar:SetValue(0)
    bar:SetFrameLevel(c:GetFrameLevel() + 1)
    AM.bar = bar
end

--- Optional Power Text (bars.altManaText*, off by default: a profile without
--- these keys keeps its bar unchanged and no text frame is created). One
--- FontString on a child of the container, so it moves, fades and hides with
--- the bar. AM_UpdateValue hands it the same UnitPower/UnitPowerMax(Mana) read
--- the fill uses, so it shows Mana while Energy, Rage or Fury is primary. The
--- shared unit-frame writer formats it; a restricted value reaches only the
--- client's formatters and is never compared, cached or used in arithmetic.
local TEXT_MODES = { CURRENT = true, CURMAX = true, PERCENT = true, CURPERCENT = true, CURMAXPERCENT = true }
local TEXT_POINTS = { left = "LEFT", center = "CENTER", right = "RIGHT" }
local TEXT_INSET = { LEFT = 2, CENTER = 0, RIGHT = -2 }

local function Clamp(value, fallback, low, high)
    value = tonumber(value) or fallback
    if value < low then return low elseif value > high then return high end
    return value
end

--- Shared font face and outline, this bar's size, the fixed white text of the
--- Class Resources HP text (MSUF_CP_PlayerHP.lua).
local function ApplyTextFont(b)
    local fs = AM.text
    local general = MSUF_DB and MSUF_DB.general
    local size = Clamp(b.altManaTextSize, 12, 6, 48)
    local fontPath = GetFontPath() or STANDARD_TEXT_FONT
    local fontFlags = GetFontFlags() or "OUTLINE"
    if not fontPath or fontPath == "" then fontPath = "Fonts\\FRIZQT__.TTF" end
    if not fontFlags or fontFlags == "" then fontFlags = "OUTLINE" end
    fontPath = ResolveSafeFontPath(fontPath, size, fontFlags, general and general.fontKey)
    local stamp = tostring(fontPath) .. ":" .. size .. ":" .. tostring(fontFlags) .. ":" .. (tonumber(MSUF_FontApplyEpoch) or 0)
    if AM._textFontStamp == stamp then return end
    ApplyResolvedFont(fs, fontPath, size, fontFlags, general and general.fontKey)
    fs:SetTextColor(1, 1, 1, 1)
    local shadow = not tostring(fontFlags):upper():find("SLUG", 1, true)
    fs:SetShadowColor(0, 0, 0, shadow and 1 or 0)
    fs:SetShadowOffset(shadow and 1 or 0, shadow and -1 or 0)
    AM._textFontStamp = stamp
end

--- Cold path (layout, settings, fonts): resolves the saved text settings once.
local function AM_ApplyText()
    local c = AM.container
    if not c then return end
    local b = _cpDB.bars or {}
    local mode = b.altManaTextEnabled == true and SetModeText and tostring(b.altManaTextMode or "PERCENT"):upper() or nil
    if not mode then
        AM._textMode = nil
        if AM.textFrame then AM.textFrame:Hide() end
        return
    end
    if not TEXT_MODES[mode] then mode = "PERCENT" end
    local tf, fs = AM.textFrame, AM.text
    if not tf then
        tf = PixelLayoutRegion(CreateFrame("Frame", nil, c))
        tf:SetAllPoints(c)
        fs = PixelLayoutRegion(tf:CreateFontString(nil, "OVERLAY"))
        fs:SetJustifyV("MIDDLE")
        fs:SetWordWrap(false)
        AM.textFrame, AM.text = tf, fs
    end
    tf:SetFrameLevel((c:GetFrameLevel() or 0) + 3)
    ApplyTextFont(b)
    local point = TEXT_POINTS[tostring(b.altManaTextAnchor or "center"):lower()] or "CENTER"
    fs:ClearAllPoints()
    fs:SetPoint(point, c, point, TEXT_INSET[point] + Clamp(b.altManaTextOffsetX, 0, -300, 300),
        Clamp(b.altManaTextOffsetY, 0, -300, 300))
    fs:SetJustifyH(point)
    local general = MSUF_DB and MSUF_DB.general
    AM._textMode, AM._textNeedsPercent = mode, ModeNeedsPercent(mode)
    AM._textDelimiter = b.altManaTextSeparator or "/"
    --- Unset follows the global % sign choice, as the menu toggle shows it.
    local hide = b.altManaTextHidePercentSymbol
    if hide == nil then hide = general and general.hidePercentSymbol end
    AM._textHidePercent = hide == true
    AM._textShort = not (general and general.useShortNumbers == false)
    AM._textStale = true
    tf:Show()
end

--- The Mana percent: the client's own (restricted values stay opaque), or
--- one derived from the plain values read for this update.
local function ManaPercent(cur, mx, secret)
    if UnitPowerPercent and SCALE_100 then
        local pct = UnitPowerPercent("player", PT.Mana, false, SCALE_100)
        if not NotSecret(pct) or pct ~= nil then return pct end
    end
    if secret or type(cur) ~= "number" or type(mx) ~= "number" or mx <= 0 then return nil end
    return cur * 100 / mx
end

local function WriteText(cur, mx, curSecret, maxSecret)
    local pct
    if AM._textNeedsPercent then pct = ManaPercent(cur, mx, curSecret or maxSecret) end
    SetModeText(AM.text, AM._textMode, cur, mx, AM._textDelimiter, nil, nil, AM._textShort, AM._textHidePercent, pct, true)
end

--- Part of every layout: the shared texture may have changed with the profile
--- or while the bar was hidden. An unchanged texture is not set again.
local function AM_RefreshTexture()
    if not AM.bar then return end
    local texture = GetBarTexture and GetBarTexture() or "Interface\\Buttons\\WHITE8x8"
    if AM._texture ~= texture then
        AM._texture = texture
        AM.bar:SetStatusBarTexture(texture)
    end
    ApplyRoundedSurface()
end

local function AM_Layout(playerFrame)
    if not AM.container then return end
    local b = _cpDB.bars or {}

    local h = tonumber(b.altManaHeight) or 4
    if h < 2 then h = 2 elseif h > 30 then h = 30 end
    local oX = tonumber(b.altManaOffsetX) or 0
    if oX < -1000 then oX = -1000 elseif oX > 1000 then oX = 1000 end
    local oY = tonumber(b.altManaOffsetY) or -2
    local customW
    if b.altManaWidthMode == "custom" then
        customW = tonumber(b.altManaWidth)
        if customW and customW < 20 then customW = nil end
        if customW and customW > 1200 then customW = 1200 end
    end
    local layers = MSUF.UF and MSUF.UF.Layers
    if AM.container.SetFrameLevel then
        local level = layers and layers.FrameElementLevel and layers.FrameElementLevel(playerFrame, b.classPowerFrameLevelOffset, 5, 0)
            or ((playerFrame:GetFrameLevel() or 0) + 2)
        AM.container:SetFrameLevel(level)
        if AM.bar then AM.bar:SetFrameLevel(level + 1) end
        if AM._border then AM._border:SetFrameLevel(level + 2) end
    end

    AM.container:ClearAllPoints()
    if customW then
        AM.container:SetPoint("TOP", playerFrame, "BOTTOM", oX, oY)
        AM.container:SetWidth(customW)
    else
        --- Legacy/default mode remains live-linked to Player width. Applying
        --- the same X delta to both edge anchors moves without resizing.
        AM.container:SetPoint("TOPLEFT",  playerFrame, "BOTTOMLEFT",   2 + oX, oY)
        AM.container:SetPoint("TOPRIGHT", playerFrame, "BOTTOMRIGHT", -2 + oX, oY)
    end
    AM.container:SetHeight(h)
    AM_RefreshTexture()
    AM_ApplyText()
end

local function AM_ApplyColor()
    if not AM.bar then return end
    local b = _cpDB.bars or {}
    local r = tonumber(b.altManaColorR) or 0.0
    local g = tonumber(b.altManaColorG) or 0.0
    local bl = tonumber(b.altManaColorB) or 0.8

    local mr, mg, mb = ResolveClassPowerColor(PT.Mana)
    if mr then r, g, bl = mr, mg, mb end

    AM.bar:SetStatusBarColor(r, g, bl, 1)
    r, g, bl = ResolveClassPowerBgColor(PT.Mana)
    AM.bgTex:SetVertexColor(r, g, bl, 0.4)
end

local function AM_UpdateValue()
    if not AM.bar then return end

    local cur = UnitPower("player", PT.Mana)
    local mx  = UnitPowerMax("player", PT.Mana)
    local curSecret = not NotSecret(cur)
    local maxSecret = not NotSecret(mx)
    if not curSecret and cur == nil then cur = 0 end
    if not maxSecret and mx == nil then mx = 100 end

    --- Decided before the plain-value stamps below move; a restricted value
    --- always rewrites without being compared.
    local textDue = AM._textMode ~= nil and (AM._textStale or curSecret or maxSecret
        or AM._currentValue ~= cur or AM._maxValue ~= mx)
    local rangeInterp = _cpDB.altManaSmooth and SMOOTH_INTERP or nil
    local valueInterp = rangeInterp
    if maxSecret or AM._maxValue ~= mx then
        if rangeInterp then AM.bar:SetMinMaxValues(0, mx, rangeInterp) else AM.bar:SetMinMaxValues(0, mx) end
        if maxSecret then AM._maxValue = nil else AM._maxValue = mx end
    end
    if curSecret or AM._currentValue ~= cur then
        if valueInterp then AM.bar:SetValue(cur, valueInterp) else AM.bar:SetValue(cur) end
        if curSecret then AM._currentValue = nil else AM._currentValue = cur end
    end
    if textDue then
        AM._textStale = nil
        WriteText(cur, mx, curSecret, maxSecret)
    end
end

    Ownership = E.Ownership or MSUF.ClassPowerOwnership
    AM, _cpDB, PT = E.AM, E._cpDB, E.PT
    PLAYER_CLASS, GetSpec, NotSecret = E.PLAYER_CLASS, E.GetSpec, E.NotSecret
    UnitPowerType, UnitPower, UnitPowerMax = E.UnitPowerType, E.UnitPower, E.UnitPowerMax
    --- The shared unit-frame text owner (UnitFrames/Engine/Elements/MSUF_UF_Text_Format.lua).
    local UFText = MSUF.UFText
    SetModeText, ModeNeedsPercent = UFText and UFText.SetModeText, UFText and UFText.ModeNeedsPercent
    UnitPowerPercent = E.UnitPowerPercent or (UFText and UFText.UnitPowerPercent)
    SCALE_100 = UFText and UFText.SCALE_100
    local Enum = E.Enum
    local StatusBarInterpolation = Enum and Enum.StatusBarInterpolation
    SMOOTH_INTERP = StatusBarInterpolation and StatusBarInterpolation.ExponentialEaseOut or nil
    tonumber = E.tonumber or tonumber
    CreateFrame = E.CreateFrame
    ResolveClassPowerColor, ResolveClassPowerBgColor = E.ResolveClassPowerColor, E.ResolveClassPowerBgColor
    GetBarTexture = E.GetBarTexture
    return {
        NeedsAltManaBar = NeedsAltManaBar,
        AM_Create = AM_Create,
        AM_Layout = AM_Layout,
        AM_ApplyColor = AM_ApplyColor,
        AM_UpdateValue = AM_UpdateValue,
        AM_RefreshTexture = AM_RefreshTexture,
        AM_ApplyText = AM_ApplyText,
    }
end
