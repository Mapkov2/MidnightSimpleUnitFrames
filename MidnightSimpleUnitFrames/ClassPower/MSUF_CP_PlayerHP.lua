--- PlayerHP native painters, bound to state owned by UF.PlayerHP.
local _, MSUF = ...
local FILE = "ClassPower/MSUF_CP_PlayerHP.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

local builders = MSUF.Require("MSUF_CP_CONST", FILE).BuilderRegistry("MSUF_CP_CORE_BUILDERS")

local GetFontPath = MSUF.Require("MSUF_GetFontPath", FILE)
local GetFontFlags = MSUF.Require("MSUF_GetFontFlags", FILE)
local ApplyResolvedFont = MSUF.Require("MSUF_ApplyResolvedFont", FILE)
local ResolveSafeFontPath = MSUF.Require("MSUF_ResolveSafeFontPath", FILE)

local NUM_OPTS, formatQuantity
do
    local NumberFormat = MSUF.NumberFormat
    if NumberFormat and NumberFormat.Register then
        NumberFormat.Register(function(options, formatter) NUM_OPTS, formatQuantity = options, formatter end)
    end
end

local function InjectedAPI(api, name)
    if type(api) == "function" then return api end
    -- Preserve callable-table injection in existing whole-client fixtures.
    -- Missing and wrong-shaped providers still fail at binding readiness.
    local mt = getmetatable(api)
    if mt and type(mt.__call) == "function" then return api end
    error("MSUF: missing required dependency '" .. name .. "' required by " .. FILE, 2)
end
builders.PLAYER_HP_API = InjectedAPI


local NormalizeClassShape = MSUF.Require("MSUF_UF_NormalizeClassPowerShape", FILE)
local function ResolvePowerShape(value, classShape)
    value = tostring(value or "BAR"):upper()
    if value == "ROUND" or value == "CRYSTAL" or value == "ORB" or value == "BAR" then return value end
    classShape = NormalizeClassShape(classShape)
    if classShape == "CIRCLE" then return "ROUND" end
    if classShape == "DIAMOND" or classShape == "HEX" then return "CRYSTAL" end
    return "BAR"
end
MSUF.ClassPowerShapes = { ResolvePower = ResolvePowerShape }

builders.PLAYER_HP_VISUAL = function(E)
local Common = assert(E.Common or MSUF.UFBarTextCommon, "PlayerHP visual provider requires UFBarTextCommon")
local SetBarMinMaxKnown = InjectedAPI(Common.SetBarMinMaxKnown, "UFBarTextCommon.SetBarMinMaxKnown")
local SetBarValueKnown = InjectedAPI(Common.SetBarValueKnown, "UFBarTextCommon.SetBarValueKnown")
local SetBarSmoothing = InjectedAPI(Common.SetBarSmoothing, "UFBarTextCommon.SetBarSmoothing")
local ClassColor = InjectedAPI(Common.ClassColor, "UFBarTextCommon.ClassColor")
local HealthGradientColor = InjectedAPI(Common.GradientColor, "UFBarTextCommon.GradientColor")
local ApplyHealthStatusColor = InjectedAPI(Common.ApplyHealthStatusColor, "UFBarTextCommon.ApplyHealthStatusColor")
local PHP, CP, _cpDB
local UnitHealth, UnitHealthMax, UnitClass, RAID_CLASS_COLORS
local CreateFrame, GetPlayerFrame, ResolveTexture
local tonumber, type, tostring, pairs = tonumber, type, tostring, pairs
local math_floor, string_format = math.floor, string.format
local IsSecretValue, UnitHealthPercentAPI, UnitHealthMissingAPI, SCALE_100
local POWER_SHAPE_MEDIA = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\ClassPower\\"
--- shape -> media art name; each art has a fill, a background and an edge image.
local POWER_SHAPE_ART = { ROUND = "power_round", CRYSTAL = "power_crystal", ORB = "pip_circle" }
local POWER_SHAPE_TEXTURES = {}
for shape, art in pairs(POWER_SHAPE_ART) do
    POWER_SHAPE_TEXTURES[shape] = {
        fill = POWER_SHAPE_MEDIA .. art .. "_fill.tga",
        bg = POWER_SHAPE_MEDIA .. art .. "_bg.tga",
        edge = POWER_SHAPE_MEDIA .. art .. "_edge.tga",
        axis = shape == "ORB" and "VERTICAL" or nil,
    }
end

local HP_TEXT_REVERSE = {
    CURMAX = "MAXCUR",
    MAXCUR = "CURMAX",
    CURPERCENT = "PERCENTCUR",
    PERCENTCUR = "CURPERCENT",
    MAXPERCENT = "PERCENTMAX",
    PERCENTMAX = "MAXPERCENT",
    CURMAXPERCENT = "PERCENTCURMAX",
    PERCENTCURMAX = "CURMAXPERCENT",
    PERCENTMAXCUR = "CURMAXPERCENT",
}

--- A delimiter symbol is shown spaced on both sides; no symbol is one space.
local HP_TEXT_DELIMITERS = { [""] = " " }
for _, symbol in ipairs({ "-", "/", "\\", "|", "<", ">", "~", ":" }) do
    HP_TEXT_DELIMITERS[symbol] = " " .. symbol .. " "
end

local function UsePlayerText(b)
    return b and b.playerHPBarUsePlayerText ~= false
end

local function NativePlayerConfig()
    local db = MSUF_DB
    return db and db.player or nil, db and db.general or nil
end

local PlayerConfig = E.PlayerConfig or NativePlayerConfig

local function PlayerHealthTextEnabled(player)
    if not player then return true end
    local enabled = player.showHP
    if enabled == nil then enabled = player.showHPText end
    return enabled ~= false
end

local function TextEnabled(b)
    if not b or b.playerHPBarTextEnabled == false then return false end
    if UsePlayerText(b) then
        local player = PlayerConfig()
        return PlayerHealthTextEnabled(player)
    end
    return true
end

local function ColorMode(b)
    local mode = tostring(b and b.playerHPBarColorMode or "GLOBAL"):upper()
    if mode == "CLASS" or mode == "DARK" or mode == "GRADIENT" then return mode end
    return "GLOBAL"
end

local NormalizeClassPowerShape = MSUF.Require("MSUF_UF_NormalizeClassPowerShape", FILE)

local function NormalizePowerShape(value)
    value = tostring(value or "BAR"):upper()
    if value == "ROUND" or value == "CRYSTAL" or value == "ORB" then return value end
    return "BAR"
end

local NormalizeHPShape = MSUF.Require("MSUF_UF_NormalizePlayerHPShape", FILE)

local function ResolveFollowPowerShape(b)
    local db = MSUF_DB
    local player = db and db.player or nil
    if not (player and player.powerBarDetached == true) then return "BAR" end
    return ResolvePowerShape(player.detachedPowerBarShape, b and b.classPowerShape)
end

local function ResolveHPShape(b)
    local value = NormalizeHPShape(b and b.playerHPBarShape)
    if value == "FOLLOW_POWER" then return ResolveFollowPowerShape(b) end
    return NormalizePowerShape(value)
end

local function ShapeTextures(shape)
    return POWER_SHAPE_TEXTURES[NormalizePowerShape(shape)]
end

local ShapeOutlineAlpha = MSUF.Require("MSUF_UF_ShapeOutlineAlpha", FILE)

local function Clamp(value, fallback, minValue, maxValue)
    value = tonumber(value) or fallback
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end

local function ResolveOrbSize(b)
    if NormalizeHPShape(b and b.playerHPBarShape) == "FOLLOW_POWER" then
        local db = MSUF_DB
        local player = db and db.player or nil
        return Clamp(player and player.detachedPowerOrbSize, 54, 20, 160)
    end
    return Clamp(b and b.playerHPBarOrbSize, 54, 20, 160)
end

local function ClearShapeFill(bar)
    if not bar then return end
    local wasVertical = bar._msufPHPShapeAxis == "VERTICAL"
    bar._msufPHPShapeAxis = nil
    local tex = bar.GetStatusBarTexture and bar:GetStatusBarTexture() or nil
    if tex and tex.SetTexCoord then
        tex:SetTexCoord(0, 1, 0, 1)
    end
    if wasVertical and bar.SetOrientation then
        bar:SetOrientation("HORIZONTAL")
    end
end

local function ApplyShapeFill(bar, axis)
    ClearShapeFill(bar)
    if bar and bar.SetOrientation then
        bar:SetOrientation(axis == "VERTICAL" and "VERTICAL" or "HORIZONTAL")
    end
    if bar then
        bar._msufPHPShapeAxis = axis == "VERTICAL" and "VERTICAL" or nil
    end
end

local function ShortValue(value)
    value = tonumber(value) or 0
    local abbrev = formatQuantity or AbbreviateShortNumber or AbbreviateLargeNumbers
    if type(abbrev) == "function" then
        local text = abbrev(value, NUM_OPTS)
        if text ~= nil then return text end
    end
    local absValue = value < 0 and -value or value
    local sign = value < 0 and "-" or ""
    if absValue >= 1000000 then
        local n = math_floor((absValue / 100000) + 0.5) / 10
        if n >= 10 or n == math_floor(n) then
            return sign .. string_format("%dM", math_floor(n + 0.5))
        end
        return sign .. string_format("%.1fM", n)
    elseif absValue >= 1000 then
        local n = math_floor((absValue / 100) + 0.5) / 10
        if n >= 10 or n == math_floor(n) then
            return sign .. string_format("%dK", math_floor(n + 0.5))
        end
        return sign .. string_format("%.1fK", n)
    end
    return string_format("%d", value)
end

local function Delimiter(delimiter)
    if delimiter == nil then return " " end
    return HP_TEXT_DELIMITERS[delimiter] or delimiter
end

local function Percent(hp, maxHP)
    if type(hp) ~= "number" or type(maxHP) ~= "number" or maxHP <= 0 then return 0 end
    local pct = math_floor((hp / maxHP) * 100 + 0.5)
    if pct < 0 then return 0 end
    if pct > 100 then return 100 end
    return pct
end

local function GlobalHidePercentSymbol()
    -- Per health text update: read the profile inline, not through PlayerConfig.
    local db = MSUF_DB
    local g = db and db.general
    return g and g.hidePercentSymbol == true
end

local function ReadHidePercentSymbol(conf, key)
    if conf and conf[key] ~= nil then return conf[key] == true end
    return GlobalHidePercentSymbol()
end

local function PercentText(pct, hidePercentSymbol)
    if pct == nil then return "" end
    return string_format("%d%s", pct, hidePercentSymbol and "" or "%")
end

local function UnitPercent()
    if not UnitHealthPercentAPI then return nil end
    local pct
    if SCALE_100 then
        pct = UnitHealthPercentAPI("player", true, SCALE_100)
    else
        pct = UnitHealthPercentAPI("player", true)
    end
    if IsSecretValue(pct) == true then
        if SCALE_100 then return nil, pct end
        return nil
    end
    pct = tonumber(pct)
    if not pct then return nil end
    if pct <= 1 then pct = pct * 100 end
    if pct < 0 then return 0 end
    if pct > 100 then return 100 end
    return math_floor(pct + 0.5)
end

local function DarkColor()
    local cache = MSUF.UF and MSUF.UF.Config and MSUF.UF.Config.settingsCache
    if cache and type(cache.darkBarR) == "number" and type(cache.darkBarG) == "number" and type(cache.darkBarB) == "number" then
        return cache.darkBarR, cache.darkBarG, cache.darkBarB
    end
    local g = MSUF_DB and MSUF_DB.general or nil
    local gray = tonumber(g and (g.darkBarGray or g.darkBgBrightness)) or 0.07
    if gray > 1 then gray = gray / 100 end
    return tonumber(g and g.darkBarR) or gray, tonumber(g and g.darkBarG) or gray, tonumber(g and g.darkBarB) or gray
end

local function GradientColor(hp, maxHP)
    local r, g, b = HealthGradientColor("player", nil)
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then
        return r, g, b
    end
    local pct
    if IsSecretValue(hp) == true or IsSecretValue(maxHP) == true then
        pct = UnitPercent()
        if pct == nil then return 1, 1, 0 end
    else
        pct = Percent(hp, maxHP)
    end
    pct = pct / 100
    if pct <= 0.5 then return 1, pct * 2, 0 end
    return (1 - pct) * 2, 1, 0
end

local function ApplyCachedColor(bar, r, g, b)
    if not bar then return end
    if bar._phpR == r and bar._phpG == g and bar._phpB == b then return end
    bar:SetStatusBarColor(r, g, b, 1)
    bar._phpR, bar._phpG, bar._phpB = r, g, b
    bar._msufStatusR, bar._msufStatusG, bar._msufStatusB, bar._msufStatusA = r, g, b, 1
end

local UPPER_MODES = {
    NONE = "NONE", CURRENT = "CURRENT", MAX = "MAX", DEFICIT = "DEFICIT", PERCENT = "PERCENT",
    CURMAX = "CURMAX", MAXCUR = "MAXCUR", CURPERCENT = "CURPERCENT", PERCENTCUR = "PERCENTCUR",
    MAXPERCENT = "MAXPERCENT", PERCENTMAX = "PERCENTMAX", CURMAXPERCENT = "CURMAXPERCENT",
    PERCENTCURMAX = "PERCENTCURMAX", PERCENTMAXCUR = "PERCENTMAXCUR",
}
local function UpperMode(value, fallback)
    if not value then return fallback end
    local cached = UPPER_MODES[value]
    if cached then return cached end
    local upper = tostring(value):upper()
    if type(value) == "string" then UPPER_MODES[value] = upper end
    return upper
end

local function ClearUFTextCache(fs)
    fs._aText, fs._aTextPlain, fs._aFmtP = nil, nil, nil
end

local function SetText(fs, text)
    if not fs then return end
    fs._msufPHPMode = nil
    if IsSecretValue(text) == true then
        fs._msufPHPText = nil
        ClearUFTextCache(fs)
        fs:SetText(text)
        return
    end
    text = text or ""
    if fs._msufPHPText == text then return end
    fs._msufPHPText = text
    ClearUFTextCache(fs)
    fs:SetText(text)
end

local function SetFormatted2(fs, mode, pattern, a, b, c)
    if fs._msufPHPMode == mode and fs._msufPHPA == a and fs._msufPHPB == b and fs._msufPHPC == c then return end
    fs._msufPHPText = nil
    ClearUFTextCache(fs)
    fs._msufPHPMode, fs._msufPHPA, fs._msufPHPB, fs._msufPHPC, fs._msufPHPD = mode, a, b, c, nil
    if c ~= nil then fs:SetFormattedText(pattern, a, b, c)
    elseif b ~= nil then fs:SetFormattedText(pattern, a, b)
    else fs:SetFormattedText(pattern, a) end
end

local function SetFormatted5(fs, mode, a, b, c, d, e)
    if fs._msufPHPMode == mode and fs._msufPHPA == a and fs._msufPHPB == c and fs._msufPHPC == e and fs._msufPHPD == b then return end
    fs._msufPHPText = nil
    ClearUFTextCache(fs)
    fs._msufPHPMode, fs._msufPHPA, fs._msufPHPB, fs._msufPHPC, fs._msufPHPD = mode, a, c, e, b
    fs:SetFormattedText("%s%s%s%s%s", a, b, c, d, e)
end

local function WriteModeText(fs, mode, hp, maxHP, delimiter, hidePercentSymbol)
    if not fs then return end
    mode = UpperMode(mode, "NONE")
    if mode == "HEALTHLABEL" or mode == "CUSTOMTEXT" then return end
    if mode == "NONE" then SetText(fs, "") return end
    if mode == "CURRENT" then SetText(fs, ShortValue(hp)) return end
    if mode == "MAX" then SetText(fs, ShortValue(maxHP)) return end
    if mode == "PERCENT" then SetText(fs, PercentText(Percent(hp, maxHP), hidePercentSymbol == true)) return end
    if mode == "DEFICIT" then
        local missing = (tonumber(maxHP) or 0) - (tonumber(hp) or 0)
        if missing <= 0 then SetText(fs, "") return end
        local text = ShortValue(missing)
        if fs.SetFormattedText then SetFormatted2(fs, "DEFICIT", "-%s", text) else SetText(fs, "-" .. text) end
        return
    end
    local sep = Delimiter(delimiter)
    local useFmt = fs.SetFormattedText ~= nil
    if mode == "CURMAX" then
        local c, m = ShortValue(hp), ShortValue(maxHP)
        if useFmt then SetFormatted2(fs, mode, "%s%s%s", c, sep, m) else SetText(fs, c .. sep .. m) end
    elseif mode == "MAXCUR" then
        local m, c = ShortValue(maxHP), ShortValue(hp)
        if useFmt then SetFormatted2(fs, mode, "%s%s%s", m, sep, c) else SetText(fs, m .. sep .. c) end
    elseif mode == "CURPERCENT" then
        local c, p = ShortValue(hp), PercentText(Percent(hp, maxHP), hidePercentSymbol == true)
        if useFmt then SetFormatted2(fs, mode, "%s%s%s", c, sep, p) else SetText(fs, c .. sep .. p) end
    elseif mode == "PERCENTCUR" then
        local p, c = PercentText(Percent(hp, maxHP), hidePercentSymbol == true), ShortValue(hp)
        if useFmt then SetFormatted2(fs, mode, "%s%s%s", p, sep, c) else SetText(fs, p .. sep .. c) end
    elseif mode == "MAXPERCENT" then
        local m, p = ShortValue(maxHP), PercentText(Percent(hp, maxHP), hidePercentSymbol == true)
        if useFmt then SetFormatted2(fs, mode, "%s%s%s", m, sep, p) else SetText(fs, m .. sep .. p) end
    elseif mode == "PERCENTMAX" then
        local p, m = PercentText(Percent(hp, maxHP), hidePercentSymbol == true), ShortValue(maxHP)
        if useFmt then SetFormatted2(fs, mode, "%s%s%s", p, sep, m) else SetText(fs, p .. sep .. m) end
    elseif mode == "CURMAXPERCENT" then
        local c, m, p = ShortValue(hp), ShortValue(maxHP), PercentText(Percent(hp, maxHP), hidePercentSymbol == true)
        if useFmt then SetFormatted5(fs, mode, c, sep, m, sep, p) else SetText(fs, c .. sep .. m .. sep .. p) end
    elseif mode == "PERCENTCURMAX" then
        local p, c, m = PercentText(Percent(hp, maxHP), hidePercentSymbol == true), ShortValue(hp), ShortValue(maxHP)
        if useFmt then SetFormatted5(fs, mode, p, sep, c, sep, m) else SetText(fs, p .. sep .. c .. sep .. m) end
    elseif mode == "PERCENTMAXCUR" then
        local p, m, c = PercentText(Percent(hp, maxHP), hidePercentSymbol == true), ShortValue(maxHP), ShortValue(hp)
        if useFmt then SetFormatted5(fs, mode, p, sep, m, sep, c) else SetText(fs, p .. sep .. m .. sep .. c) end
    else
        local c, m = ShortValue(hp), ShortValue(maxHP)
        if useFmt then SetFormatted2(fs, "CURMAX", "%s%s%s", c, sep, m) else SetText(fs, c .. sep .. m) end
    end
end

local function SetPercentText(fs, pct, secretPct, hidePercentSymbol)
    if IsSecretValue(secretPct) == true then
        if not fs then return end
        fs._msufPHPText = nil
        fs._msufPHPMode = nil
        fs:SetFormattedText(hidePercentSymbol and "%.0f" or "%.0f%%", secretPct)
        return
    end
    SetText(fs, PercentText(pct, hidePercentSymbol))
end

local function ApplyCopiedTextColor(dst, r, g, b, a, secretColor)
    if not (dst and dst.SetTextColor) then return end
    if secretColor then
        dst:SetTextColor(r, g, b, a)
        dst._phpTextR, dst._phpTextG, dst._phpTextB, dst._phpTextA = nil, nil, nil, nil
        return
    end
    if r == nil then return end
    a = a or 1
    if dst._phpTextR == r and dst._phpTextG == g and dst._phpTextB == b and dst._phpTextA == a then return end
    dst:SetTextColor(r, g, b, a)
    dst._phpTextR, dst._phpTextG, dst._phpTextB, dst._phpTextA = r, g, b, a
end

local function ReadTextSlot(src)
    local text = ""
    local r, g, b, a
    if src then
        if not (src.IsShown and not src:IsShown()) then
            text = src._aText
            if text == nil and src.GetText then text = src:GetText() end
        end
        if IsSecretValue(text) ~= true and text == nil then text = "" end
        r, g, b, a = src._msufTextR, src._msufTextG, src._msufTextB, src._msufTextA
        if r == nil and src.GetTextColor then
            r, g, b, a = src:GetTextColor()
            if MSUF.Client.CanUseColor and not MSUF.Client.CanUseColor(r, g, b, a) then return text, 1, 1, 1, 1 end
            if IsSecretValue(r) or IsSecretValue(g) or IsSecretValue(b) or IsSecretValue(a) then return text, r, g, b, a, true end
        end
    end
    return text, r, g, b, a
end

local function CopyTextSlot(src, dst)
    if not dst then return false end
    local text, r, g, b, a, secretColor = ReadTextSlot(src)
    ApplyCopiedTextColor(dst, r, g, b, a, secretColor)
    SetText(dst, text)
    return true
end

local function CopyCompactText(playerFrame)
    if not (PHP.center and playerFrame) then return false end
    local source = playerFrame.hpTextCenter
    local text, r, g, b, a, secretColor = ReadTextSlot(source)
    if IsSecretValue(text) ~= true and text == "" then
        source = playerFrame.hpTextRight
        text, r, g, b, a, secretColor = ReadTextSlot(source)
        if IsSecretValue(text) ~= true and text == "" then
            source = playerFrame.hpTextLeft
            text, r, g, b, a, secretColor = ReadTextSlot(source)
        end
    end
    ApplyCopiedTextColor(PHP.center, r, g, b, a, secretColor)
    SetText(PHP.left, "")
    SetText(PHP.right, "")
    SetText(PHP.center, text)
    return true
end

local function CopyPlayerTextSlots(playerFrame)
    if PHP._compactText == true then
        return CopyCompactText(playerFrame)
    end
    local copied = false
    copied = CopyTextSlot(playerFrame and playerFrame.hpTextLeft, PHP.left) or copied
    copied = CopyTextSlot(playerFrame and playerFrame.hpTextCenter, PHP.center) or copied
    copied = CopyTextSlot(playerFrame and playerFrame.hpTextRight, PHP.right) or copied
    return copied
end

--- The player frame writes its health text up to 0.25 s after the event and then calls the bound copy.
local function BindPlayerText(playerFrame)
    local source = PHP._textSource
    if source == playerFrame then return end
    if source then source._msufHealthTextMirror = nil end
    if playerFrame then
        local overlay = playerFrame._msufHoverHealth
        if overlay and overlay._msufHoverPending then MSUF.UFText.ResumeHoverText(overlay) end
        playerFrame._msufHealthTextMirror = CopyPlayerTextSlots
    end
    PHP._textSource = playerFrame
end

--- The player frame if its health text is the one to show, and whether that frame is hidden and skips its own events.
local function PlayerTextSource()
    local source = PHP._textSource
    if not source then return end
    local active, rt = source._msufActiveElements, source._msufTextRuntime
    if not (active and active.HealthText == true and rt and (rt.healthHasLabel or (rt.healthSlotCount or 0) > 0)) then return end
    return source, not MSUF.UF.FrameVisibleForEvent(source)
end

local function ApplyFont()
    if not PHP.left then return end
    local b = _cpDB.bars or {}
    local size = b.playerHPBarTextSize
    local player, general = PlayerConfig()
    if UsePlayerText(b) then
        size = player and player.hpFontSize or nil
        if size == nil then size = general and general.hpFontSize or nil end
    end
    size = Clamp(size, 14, 6, 48)
    local fontPath = GetFontPath() or STANDARD_TEXT_FONT
    local fontFlags = GetFontFlags() or "OUTLINE"
    if not fontPath or fontPath == "" then fontPath = "Fonts\\FRIZQT__.TTF" end
    if not fontFlags or fontFlags == "" then fontFlags = "OUTLINE" end
    fontPath = ResolveSafeFontPath(fontPath, size, fontFlags, general and general.fontKey)
    local fontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
    local stamp = tostring(fontPath) .. ":" .. tostring(size) .. ":" .. tostring(fontFlags)
        .. ":" .. tostring(fontEpoch) .. ":" .. tostring(UsePlayerText(b))
    if PHP._fontStamp == stamp then return end
    for _, fs in pairs({ PHP.left, PHP.center, PHP.right }) do
        if fs.SetFont then
            ApplyResolvedFont(fs, fontPath, size, fontFlags, general and general.fontKey)
        end
        fs._phpTextR, fs._phpTextG, fs._phpTextB, fs._phpTextA = nil, nil, nil, nil
        if fs.SetTextColor then fs:SetTextColor(1, 1, 1, 1) end
        local useShadow = not tostring(fontFlags or ""):upper():find("SLUG", 1, true)
        if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, useShadow and 1 or 0) end
        if fs.SetShadowOffset then fs:SetShadowOffset(useShadow and 1 or 0, useShadow and -1 or 0) end
    end
    -- Cache the attempt after all three strings have been processed. A
    -- failed requested font remains readable and retries on the next epoch.
    PHP._textSize = size
    PHP._fontStamp = stamp
end

local function Ensure(playerFrame)
    if PHP.frame then return true end
    if not playerFrame then return false end

    local f = PixelLayoutRegion(CreateFrame("Frame", "MSUF_ClassPowerPlayerHealthBar", playerFrame._msufHealthVisualRoot or playerFrame))
    f:Hide()
    PHP.frame = f

    local bg = PixelLayoutRegion(f:CreateTexture(nil, "BACKGROUND", nil, -1))
    bg:SetAllPoints(f)
    bg:SetColorTexture(0, 0, 0, 0.35)
    PHP.bg = bg

    local bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, f))
    bar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    bar:SetStatusBarTexture(ResolveTexture(nil))
    PHP.bar = bar

    local tf = PixelLayoutRegion(CreateFrame("Frame", nil, f))
    tf:SetAllPoints(f)
    PHP.textFrame = tf

    local left = PixelLayoutRegion(tf:CreateFontString(nil, "OVERLAY"))
    left:SetJustifyH("LEFT")
    if left.SetJustifyV then left:SetJustifyV("MIDDLE") end
    PHP.left = left

    local center = PixelLayoutRegion(tf:CreateFontString(nil, "OVERLAY"))
    center:SetJustifyH("CENTER")
    if center.SetJustifyV then center:SetJustifyV("MIDDLE") end
    PHP.center = center

    local right = PixelLayoutRegion(tf:CreateFontString(nil, "OVERLAY"))
    right:SetJustifyH("RIGHT")
    if right.SetJustifyV then right:SetJustifyV("MIDDLE") end
    PHP.right = right

    ApplyFont()
    return true
end

local function EnsureShapeEdge()
    if PHP.shapeEdge then return PHP.shapeEdge end
    if not PHP.bar then return nil end
    local edge = PixelLayoutRegion(PHP.bar:CreateTexture(nil, "OVERLAY", nil, 7))
    edge:SetVertexColor(0, 0, 0, 1)
    edge:Hide()
    PHP.shapeEdge = edge
    return edge
end

local function HideShapeEdge()
    if PHP.shapeEdge then PHP.shapeEdge:Hide() end
end

local function HideLegacyEdge()
    if PHP.edge then
        PHP.edge:Hide()
        if PHP.edge.ClearAllPoints then PHP.edge:ClearAllPoints() end
    end
end

local function EnsureBarEdges()
    if not PHP.frame then return nil end
    local parent = PHP.frame.GetParent and PHP.frame:GetParent()
    if not parent then return nil end
    if not PHP.borderHost then
        PHP.borderHost = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
        PHP.borderHost:EnableMouse(false)
    elseif PHP.borderHost.GetParent and PHP.borderHost:GetParent() ~= parent then
        PHP.borderHost:SetParent(parent)
        PHP.borderEdges = nil
        PHP._barOutlineThickness = nil
    end
    if PHP.borderEdges and PHP.borderEdges._host == PHP.borderHost then return PHP.borderEdges, PHP.borderHost end
    local edges = {}
    for i = 1, 4 do
        local edge = PixelLayoutRegion(PHP.borderHost:CreateTexture(nil, "OVERLAY", nil, 6))
        edge:SetColorTexture(0, 0, 0, 1)
        edge:Hide()
        edges[i] = edge
    end
    edges._host = PHP.borderHost
    PHP.borderEdges = edges
    PHP._barOutlineThickness = nil
    return edges, PHP.borderHost
end

local function HideBarEdges()
    local edges = PHP.borderEdges
    if edges then
        for i = 1, 4 do
            if edges[i] then edges[i]:Hide() end
        end
    end
    if PHP.borderHost then PHP.borderHost:Hide() end
end

local function ApplyBarOutline(outline)
    outline = math_floor((tonumber(outline) or 0) + 0.5)
    if outline <= 0 then
        HideBarEdges()
        return
    end
    if outline > 8 then outline = 8 end
    local edges, host = EnsureBarEdges()
    if not edges then return end
    host:ClearAllPoints()
    host:SetPoint("TOPLEFT", PHP.frame, "TOPLEFT", -outline, outline)
    host:SetPoint("BOTTOMRIGHT", PHP.frame, "BOTTOMRIGHT", outline, -outline)
    if host.SetFrameLevel and PHP.frame.GetFrameLevel then
        host:SetFrameLevel((PHP.frame:GetFrameLevel() or 1) + 2)
    end
    host:Show()
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    if PHP._barOutlineThickness ~= outline then
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        top:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
        top:SetHeight(outline)

        bottom:ClearAllPoints()
        bottom:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
        bottom:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        bottom:SetHeight(outline)

        left:ClearAllPoints()
        left:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        left:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
        left:SetWidth(outline)

        right:ClearAllPoints()
        right:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
        right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
        right:SetWidth(outline)
        PHP._barOutlineThickness = outline
    end
    for i = 1, 4 do
        edges[i]:SetColorTexture(0, 0, 0, 1)
        edges[i]:Show()
    end
end

local function ClassBar()
    if CP and not CP.placeOnly then return CP.container end
end

local function ResolveAnchor(playerFrame, mode)
    mode = tostring(mode or "CLASS_TOP"):upper()
    local power = playerFrame and playerFrame.targetPowerBar
    local powerVisible = power and power.IsShown and power:IsShown()
    if (mode == "POWER_TOP" or mode == "POWER_BOTTOM") and powerVisible then
        return power, mode
    end
    local classAnchor = ClassBar()
    if classAnchor and classAnchor.GetWidth and classAnchor:GetWidth() > 0 then
        if mode == "CLASS_BOTTOM" then return classAnchor, "CLASS_BOTTOM" end
        return classAnchor, "CLASS_TOP"
    end
    if mode == "CLASS_BOTTOM" then return playerFrame, "CLASS_BOTTOM" end
    return playerFrame, "CLASS_TOP"
end

local function ResolveWidth(playerFrame, mode, manualWidth)
    mode = tostring(mode or "class"):lower()
    local width
    if mode == "custom" then
        width = tonumber(manualWidth)
    elseif mode == "power" then
        local power = playerFrame and playerFrame.targetPowerBar
        width = power and power.GetWidth and power:GetWidth() or nil
    elseif mode == "player" then
        width = playerFrame and playerFrame.GetWidth and playerFrame:GetWidth() or nil
    else
        local classBar = ClassBar()
        width = classBar and classBar.GetWidth and classBar:GetWidth() or nil
    end
    if not width or width < 20 then
        width = playerFrame and playerFrame.GetWidth and playerFrame:GetWidth() or 160
    end
    if width < 20 then width = 20 elseif width > 1200 then width = 1200 end
    return width
end

-- Resolve independent captions once per layout. Only value slots join health updates.
local function ApplyCaption(fs, mode, custom, tint)
    local label = mode == "HEALTHLABEL" or mode == "CUSTOMTEXT"
    if label then
        SetText(fs, mode == "HEALTHLABEL" and "HP" or MSUF.UFText.CleanLabel(custom))
    elseif mode == "NONE" then
        SetText(fs, "")
    end
    if label and tint then
        ApplyCopiedTextColor(fs, PHP._darkR, PHP._darkG, PHP._darkB, 1)
    elseif label or fs._phpCaption or fs._phpTextR then
        ApplyCopiedTextColor(fs, 1, 1, 1, 1)
    end
    fs._phpCaption = label
    return label or mode == "NONE"
end

local function ApplyCaptions(b, compact, offset)
    local mirror = UsePlayerText(b)
    local left, center, right, a, mid, z, reverse
    if mirror then
        local player = PlayerConfig() or {}
        left = UpperMode(player.textLeft, "NONE")
        center = UpperMode(player.textCenter, "NONE")
        right = UpperMode(player.textRight or player.hpTextMode, "CURPERCENT")
        a, mid, z = player.textLeftCustom, player.textCenterCustom, player.textRightCustom
        reverse = player.hpTextReverse == true
    else
        left = UpperMode(b.playerHPBarTextLeft, "NONE")
        center = UpperMode(b.playerHPBarTextCenter, "NONE")
        right = UpperMode(b.playerHPBarTextRight, "CURPERCENT")
        a, mid, z = b.playerHPBarTextLeftCustom, b.playerHPBarTextCenterCustom, b.playerHPBarTextRightCustom
        reverse = b.playerHPBarTextReverse == true
    end
    if reverse then left, right, a, z = right, left, z, a end
    if compact then
        if center == "NONE" then center, mid = right, z end
        if center == "NONE" then center, mid = left, a end
        left, right = "NONE", "NONE"
    end
    -- Keep normal white text over dark fills. Only an external caption can take a bright bar's tint.
    local tint = not mirror and not compact and PHP._colorMode == "DARK"
        and (PHP._darkR * 0.2126 + PHP._darkG * 0.7152 + PHP._darkB * 0.0722) >= 0.55
    local fixedLeft = ApplyCaption(PHP.left, left, a, tint and offset < 0)
    local fixedCenter = ApplyCaption(PHP.center, center, mid)
    local fixedRight = ApplyCaption(PHP.right, right, z, tint and offset > 0)
    PHP._fixedText = not mirror and fixedLeft and fixedCenter and fixedRight
end

local function ApplyTextLayout(b)
    if not PHP.left then return end
    local x = Clamp(b.playerHPBarTextOffsetX, 0, -300, 300)
    local y = Clamp(b.playerHPBarTextOffsetY, 0, -300, 300)
    local enabled = TextEnabled(b)
    local width = PHP._layoutWidth or (PHP.frame and PHP.frame.GetWidth and PHP.frame:GetWidth()) or 160
    local height = PHP._layoutHeight or (PHP.frame and PHP.frame.GetHeight and PHP.frame:GetHeight()) or 8
    local compact = PHP._compactText == true
    local margin = compact and 2 or 4
    if height > 12 and not compact then margin = 6 end
    local innerW = width - (margin * 2)
    if innerW < 1 then innerW = 1 end
    local sideW = math_floor(innerW * 0.34)
    if sideW < 1 then sideW = 1 end
    local centerW = innerW
    local textH = height + 8
    if textH < 12 then textH = 12 end
    local lineHeight = (PHP._textSize or 0) + 2
    if textH < lineHeight then textH = lineHeight end
    local stamp = tostring(enabled) .. ":" .. tostring(compact) .. ":" .. x .. ":" .. y .. ":" .. width .. ":" .. height .. ":" .. textH
    if PHP._textLayoutStamp ~= stamp then
        PHP._textLayoutStamp = stamp
        PHP.left:ClearAllPoints()
        PHP.left:SetPoint("LEFT", PHP.frame, "LEFT", margin + x, y)
        PHP.center:ClearAllPoints()
        PHP.center:SetPoint("CENTER", PHP.frame, "CENTER", x, y)
        PHP.right:ClearAllPoints()
        PHP.right:SetPoint("RIGHT", PHP.frame, "RIGHT", -margin + x, y)
        PHP.left:SetWidth(sideW)
        PHP.center:SetWidth(centerW)
        PHP.right:SetWidth(sideW)
        PHP.left:SetHeight(textH)
        PHP.center:SetHeight(textH)
        PHP.right:SetHeight(textH)
        if PHP.left.SetWordWrap then PHP.left:SetWordWrap(false) end
        if PHP.center.SetWordWrap then PHP.center:SetWordWrap(false) end
        if PHP.right.SetWordWrap then PHP.right:SetWordWrap(false) end
        if PHP.left.SetNonSpaceWrap then PHP.left:SetNonSpaceWrap(false) end
        if PHP.center.SetNonSpaceWrap then PHP.center:SetNonSpaceWrap(false) end
        if PHP.right.SetNonSpaceWrap then PHP.right:SetNonSpaceWrap(false) end
        if PHP.left.SetMaxLines then PHP.left:SetMaxLines(1) end
        if PHP.center.SetMaxLines then PHP.center:SetMaxLines(1) end
        if PHP.right.SetMaxLines then PHP.right:SetMaxLines(1) end
    end
    PHP._fixedText = false
    if enabled then ApplyCaptions(b, compact, x) end
    PHP.left:SetShown(enabled and not compact)
    PHP.center:SetShown(enabled)
    PHP.right:SetShown(enabled and not compact)
end

local function Hide()
    BindPlayerText(nil)
    if MSUF.ResourceVisibility then
        MSUF.ResourceVisibility.Unbind(PHP.frame)
        MSUF.ResourceVisibility.Unbind(PHP.borderHost)
    end
    if PHP.frame then PHP.frame:Hide() end
    HideBarEdges()
    HideShapeEdge()
    PHP._edgeStamp = nil
    PHP.visible = false
end

local function ApplyLayout(playerFrame)
    local b = _cpDB.bars or {}

    local shape = ResolveHPShape(b)
    local shapeInfo = ShapeTextures(shape)
    local h = Clamp(b.playerHPBarHeight, 6, 2, 80)
    local gap = Clamp(b.playerHPBarGap, 2, 0, 60)
    local x = Clamp(b.playerHPBarOffsetX, 0, -1000, 1000)
    local y = Clamp(b.playerHPBarOffsetY, 0, -1000, 1000)
    local width = ResolveWidth(playerFrame, b.playerHPBarWidthMode, b.playerHPBarWidth)
    if shape == "ORB" then
        h = ResolveOrbSize(b)
        width = h
    end
    local anchor, anchorMode = ResolveAnchor(playerFrame, b.playerHPBarAnchor)
    local levelOffset = math_floor(Clamp(b.playerHPBarFrameLevelOffset, 7, 0, 30) + 0.5)
    local baseLevel = playerFrame and playerFrame.GetFrameLevel and (playerFrame:GetFrameLevel() or 1) or 1
    local outline = Clamp(b.playerHPBarOutline, 1, 0, 8)
    local compactText = shape == "ORB" or (shapeInfo ~= nil and width <= (h * 3))
    PHP._shape = shape
    PHP._shapeInfo = shapeInfo
    PHP._layoutWidth = width
    PHP._layoutHeight = h
    PHP._compactText = compactText
    local layoutStamp = tostring(anchor) .. ":" .. anchorMode .. ":" .. shape .. ":" .. width .. ":" .. h
        .. ":" .. gap .. ":" .. x .. ":" .. y .. ":" .. levelOffset .. ":" .. baseLevel
    if PHP._layoutStamp ~= layoutStamp then
        PHP._layoutStamp = layoutStamp
        PHP.frame:ClearAllPoints()
        if anchorMode == "CLASS_BOTTOM" or anchorMode == "POWER_BOTTOM" then
            PHP.frame:SetPoint("TOP", anchor, "BOTTOM", x, y - gap)
        else
            PHP.frame:SetPoint("BOTTOM", anchor, "TOP", x, y + gap)
        end
        PHP.frame:SetSize(width, h)
        local layers = MSUF.UF and MSUF.UF.Layers
        PHP.frame:SetFrameLevel(layers and layers.FrameElementLevel and layers.FrameElementLevel(playerFrame, levelOffset, 7, 0)
            or (baseLevel + levelOffset))
        if PHP.textFrame then PHP.textFrame:SetFrameLevel(PHP.frame:GetFrameLevel() + 5) end
    end

    -- A plain bar takes the class resources' shape, outline included
    -- (UnitFrames/Effects/MSUF_UF_RoundedResources.lua, which loads after this file).
    local rounded = MSUF.RoundedSurface
    local classShaped, classShapeKey = false, false
    if rounded and rounded.ApplyPlayerHP then
        classShaped, classShapeKey = rounded.ApplyPlayerHP(PHP, shapeInfo == nil, outline)
    end
    PHP._classShapeKey = classShapeKey
    local edgeStamp = tostring(outline) .. ":" .. shape .. ":" .. tostring(classShaped)
        .. ":" .. tostring(PHP.frame.GetFrameLevel and PHP.frame:GetFrameLevel() or 0)
    if PHP._edgeStamp ~= edgeStamp then
        PHP._edgeStamp = edgeStamp
        HideLegacyEdge()
        if outline > 0 then
            if shapeInfo then
                HideBarEdges()
                local shapeEdge = EnsureShapeEdge()
                if shapeEdge then
                    shapeEdge:ClearAllPoints()
                    shapeEdge:SetAllPoints(PHP.bar)
                    shapeEdge:SetTexture(shapeInfo.edge)
                    shapeEdge:SetVertexColor(0, 0, 0, ShapeOutlineAlpha(outline))
                    shapeEdge:Show()
                end
            else
                HideShapeEdge()
                if classShaped then HideBarEdges() else ApplyBarOutline(outline) end
            end
        else
            HideShapeEdge()
            HideBarEdges()
        end
    end

    local fg = ResolveTexture(b.playerHPBarTexture)
    local bgKey = b.playerHPBarBgTexture
    local bg = ResolveTexture((bgKey and bgKey ~= "") and bgKey or b.playerHPBarTexture)
    local bgAlpha = tonumber(b.playerHPBarBgAlpha) or 0.35
    if bgAlpha < 0 then bgAlpha = 0 elseif bgAlpha > 1 then bgAlpha = bgAlpha / 100 end
    local texStamp = tostring(fg) .. ":" .. tostring(bg) .. ":" .. tostring(bgAlpha) .. ":" .. shape
    if PHP._textureStamp ~= texStamp then
        PHP._textureStamp = texStamp
        if shapeInfo then
            PHP.bar:SetStatusBarTexture(shapeInfo.fill)
            ApplyShapeFill(PHP.bar, shapeInfo.axis)
            PHP.bg:SetTexture(shapeInfo.bg)
            if PHP.shapeEdge then
                PHP.shapeEdge:SetTexture(shapeInfo.edge)
                PHP.shapeEdge:SetVertexColor(0, 0, 0, ShapeOutlineAlpha(outline))
            end
        else
            ClearShapeFill(PHP.bar)
            HideShapeEdge()
            PHP.bar:SetStatusBarTexture(fg)
            PHP.bg:SetTexture(bg)
            HideLegacyEdge()
        end
        PHP.bg:SetVertexColor(0, 0, 0, bgAlpha)
        PHP.bar._phpR, PHP.bar._phpG, PHP.bar._phpB = nil, nil, nil
        PHP.bar._msufStatusR, PHP.bar._msufStatusG, PHP.bar._msufStatusB, PHP.bar._msufStatusA = nil, nil, nil, nil
    end

    local smooth = b.playerHPBarSmoothFill == true
    if PHP._smoothFill ~= smooth then
        PHP._smoothFill = smooth
        SetBarSmoothing(PHP.bar, smooth)
    end

    local colorMode = ColorMode(b)
    local dr, dg, db = 0, 0, 0
    if colorMode == "DARK" then dr, dg, db = DarkColor() end
    local colorStamp = colorMode .. ":" .. dr .. ":" .. dg .. ":" .. db
    if PHP._colorModeStamp ~= colorStamp then
        PHP._colorModeStamp = colorStamp
        PHP._colorMode = colorMode
        PHP._darkR, PHP._darkG, PHP._darkB = dr, dg, db
        PHP.bar._phpR, PHP.bar._phpG, PHP.bar._phpB = nil, nil, nil
        PHP.bar._msufStatusR, PHP.bar._msufStatusG, PHP.bar._msufStatusB, PHP.bar._msufStatusA = nil, nil, nil, nil
    end

    ApplyFont()
    ApplyTextLayout(b)
    if not E.sample then
        BindPlayerText(b.playerHPBarTextEnabled ~= false and UsePlayerText(b) and playerFrame or nil)
    end
    PHP.frame:Show()
    PHP.visible = true
    return true
end

local function ApplyColor(hp, maxHP, event)
    local bar = PHP.bar
    if not bar then return end
    local colorMode = PHP._colorMode or "GLOBAL"
    if colorMode == "CLASS" then
        local r, g, b = ClassColor("player")
        if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
            local _, class = UnitClass("player")
            local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
            r, g, b = c and c.r or 0.1, c and c.g or 0.8, c and c.b or 0.1
        end
        ApplyCachedColor(bar, r, g, b)
        return
    elseif colorMode == "DARK" then
        ApplyCachedColor(bar, PHP._darkR or 0.07, PHP._darkG or 0.07, PHP._darkB or 0.07)
        return
    elseif colorMode == "GRADIENT" then
        local r, g, b = GradientColor(hp, maxHP)
        --- The shared helper evaluates UnitHealthPercent with a colour curve, which is
        --- SecretReturns while health is secret: such a colour goes to the C sink unread
        --- and leaves no change stamp behind.
        if IsSecretValue(r) == true or IsSecretValue(g) == true or IsSecretValue(b) == true then
            bar:SetStatusBarColor(r, g, b, 1)
            bar._phpR, bar._phpG, bar._phpB = nil, nil, nil
            bar._msufStatusR, bar._msufStatusG, bar._msufStatusB, bar._msufStatusA = nil, nil, nil, nil
            return
        end
        ApplyCachedColor(bar, r, g, b)
        return
    end
    local playerFrame = GetPlayerFrame()
    PHP.frame.unit = "player"
    PHP.frame.MSUFSpec = playerFrame and playerFrame.MSUFSpec or PHP.frame.MSUFSpec
    ApplyHealthStatusColor(bar, PHP.frame, "player", hp, maxHP, nil, event or "UNIT_HEALTH")
end

local function EnsureSecretSlots(compact, left, center, right, hideLeft, hideCenter, hideRight, delimiter)
    local textAPI = MSUF.UFText
    local addSlot = textAPI and textAPI.AddTextSlot
    local trimSlots = textAPI and textAPI.TrimTextSlots
    if not (addSlot and trimSlots and textAPI.UpdateTextSlotsSecret) then return false end
    local sep = Delimiter(delimiter)
    if PHP._scCompact == compact and PHP._scSep == sep
        and PHP._scL == left and PHP._scC == center and PHP._scR == right
        and PHP._scHL == hideLeft and PHP._scHC == hideCenter and PHP._scHR == hideRight then
        return true
    end
    local slots = PHP._secretSlots
    if not slots then
        slots = {}
        PHP._secretSlots = slots
    end
    local nextIndex, needsPercent, needsMissing = 1, false, false
    local slotPct, slotMiss
    if compact then
        if center ~= "NONE" and not PHP.center._phpCaption then
            nextIndex, slotPct, slotMiss = addSlot(slots, nextIndex, PHP.center, center, sep, true, hideCenter, 0)
            needsPercent, needsMissing = slotPct, slotMiss
        end
    else
        if left ~= "NONE" and not PHP.left._phpCaption then
            nextIndex, slotPct, slotMiss = addSlot(slots, nextIndex, PHP.left, left, sep, true, hideLeft, 0)
            needsPercent = needsPercent or slotPct
            needsMissing = needsMissing or slotMiss
        end
        if center ~= "NONE" and not PHP.center._phpCaption then
            nextIndex, slotPct, slotMiss = addSlot(slots, nextIndex, PHP.center, center, sep, true, hideCenter, 0)
            needsPercent = needsPercent or slotPct
            needsMissing = needsMissing or slotMiss
        end
        if right ~= "NONE" and not PHP.right._phpCaption then
            nextIndex, slotPct, slotMiss = addSlot(slots, nextIndex, PHP.right, right, sep, true, hideRight, 0)
            needsPercent = needsPercent or slotPct
            needsMissing = needsMissing or slotMiss
        end
    end
    trimSlots(slots, nextIndex)
    PHP._secretSlotCount = nextIndex - 1
    PHP._secretNeedsPercent = needsPercent
    PHP._secretNeedsMissing = needsMissing
    PHP._scCompact, PHP._scSep = compact, sep
    PHP._scL, PHP._scC, PHP._scR = left, center, right
    PHP._scHL, PHP._scHC, PHP._scHR = hideLeft, hideCenter, hideRight
    return true
end

local function WriteSecretSlots(hp, maxHP, hpSecret, maxSecret, compact, left, center, right, hideLeft, hideCenter, hideRight, delimiter)
    if not EnsureSecretSlots(compact, left, center, right, hideLeft, hideCenter, hideRight, delimiter) then
        return false
    end
    if compact then
        SetText(PHP.left, "")
        SetText(PHP.right, "")
        if center == "NONE" then SetText(PHP.center, "") return true end
    else
        if left == "NONE" then SetText(PHP.left, "") end
        if center == "NONE" then SetText(PHP.center, "") end
        if right == "NONE" then SetText(PHP.right, "") end
    end
    local count = PHP._secretSlotCount or 0
    if count <= 0 then return true end
    local slots = PHP._secretSlots
    for i = 1, count do
        local fs = slots[i].fs
        if fs then fs._msufPHPText, fs._msufPHPMode = nil, nil end
    end
    local pct, pctSecret = nil, false
    if PHP._secretNeedsPercent == true then
        local plainPct, rawSecretPct = UnitPercent()
        if IsSecretValue(rawSecretPct) == true then
            pct, pctSecret = rawSecretPct, true
        else
            pct = plainPct
        end
    end
    local rt = PHP._secretRT
    if not rt then
        rt = {}
        PHP._secretRT = rt
    end
    if PHP._secretNeedsMissing == true and UnitHealthMissingAPI then
        local missing = UnitHealthMissingAPI("player", true)
        if IsSecretValue(missing) == true then
            rt.healthMissing = missing
        elseif missing ~= nil and (tonumber(missing) or 0) > 0 then
            rt.healthMissing = missing
        else
            rt.healthMissing = nil
        end
    end
    MSUF.UFText.UpdateTextSlotsSecret(
        slots, count, hp, maxHP, "player", UnitPercent, PHP._secretNeedsPercent == true, rt,
        pct, true, hpSecret, maxSecret, pctSecret
    )
    rt.healthMissing = nil
    return true
end

local function UpdateText(hp, maxHP, event)
    if not PHP.left then return end
    local source, hidden = PlayerTextSource()
    if source and event == "UNIT_HEALTH" and not hidden then return end
    local b = _cpDB.bars or {}
    if not TextEnabled(b) then
        SetText(PHP.left, "")
        SetText(PHP.center, "")
        SetText(PHP.right, "")
        return
    end
    if source then
        -- A hidden player frame's text is written from here; its painter then calls the bound copy itself.
        if hidden then MSUF.UF.elements.HealthText.Update(source, event, "player", hp, maxHP)
        else CopyPlayerTextSlots(source) end
        return
    end
    local hpSecret = IsSecretValue(hp) == true
    local maxSecret = IsSecretValue(maxHP) == true

    local left, center, right, delimiter, reverse
    local hideLeft, hideCenter, hideRight
    if UsePlayerText(b) then
        local player = PlayerConfig()
        player = player or {}
        left = UpperMode(player.textLeft, "NONE")
        center = UpperMode(player.textCenter, "NONE")
        right = UpperMode(player.textRight or player.hpTextMode, "CURPERCENT")
        delimiter = player.hpTextSeparator or ""
        reverse = player.hpTextReverse == true
        hideLeft = ReadHidePercentSymbol(player, "hpTextLeftHidePercentSymbol")
        hideCenter = ReadHidePercentSymbol(player, "hpTextCenterHidePercentSymbol")
        hideRight = ReadHidePercentSymbol(player, "hpTextRightHidePercentSymbol")
    else
        left = UpperMode(b.playerHPBarTextLeft, "NONE")
        center = UpperMode(b.playerHPBarTextCenter, "NONE")
        right = UpperMode(b.playerHPBarTextRight, "CURPERCENT")
        delimiter = b.playerHPBarTextSeparator or ""
        reverse = b.playerHPBarTextReverse == true
        hideLeft = ReadHidePercentSymbol(b, "playerHPBarTextLeftHidePercentSymbol")
        hideCenter = ReadHidePercentSymbol(b, "playerHPBarTextCenterHidePercentSymbol")
        hideRight = ReadHidePercentSymbol(b, "playerHPBarTextRightHidePercentSymbol")
    end
    if reverse then
        left, right = HP_TEXT_REVERSE[right] or right, HP_TEXT_REVERSE[left] or left
        center = HP_TEXT_REVERSE[center] or center
        hideLeft, hideRight = hideRight, hideLeft
    end
    if PHP._compactText == true then
        local compactMode, compactHide = center, hideCenter
        if compactMode == "NONE" then compactMode, compactHide = right, hideRight end
        if compactMode == "NONE" then compactMode, compactHide = left, hideLeft end
        SetText(PHP.left, "")
        SetText(PHP.right, "")
        if compactMode == "NONE" then
            SetText(PHP.center, "")
        elseif hpSecret or maxSecret then
            if not WriteSecretSlots(hp, maxHP, hpSecret, maxSecret, true, "NONE", compactMode, "NONE", false, compactHide, false, delimiter) then
                local pct, secretPct = UnitPercent()
                SetPercentText(PHP.center, pct, secretPct, compactHide)
            end
        else
            WriteModeText(PHP.center, compactMode, hp, maxHP, delimiter, compactHide)
        end
        return
    end
    if hpSecret or maxSecret then
        if WriteSecretSlots(hp, maxHP, hpSecret, maxSecret, false, left, center, right, hideLeft, hideCenter, hideRight, delimiter) then
            return
        end
        local pct, secretPct = UnitPercent()
        if left:find("PERCENT", 1, true) then
            SetPercentText(PHP.left, pct, secretPct, hideLeft)
        else
            SetText(PHP.left, "")
        end
        if center:find("PERCENT", 1, true) then
            SetPercentText(PHP.center, pct, secretPct, hideCenter)
        else
            SetText(PHP.center, "")
        end
        if right:find("PERCENT", 1, true) then
            SetPercentText(PHP.right, pct, secretPct, hideRight)
        else
            SetText(PHP.right, "")
        end
        return
    end
    WriteModeText(PHP.left, left, hp, maxHP, delimiter, hideLeft)
    WriteModeText(PHP.center, center, hp, maxHP, delimiter, hideCenter)
    WriteModeText(PHP.right, right, hp, maxHP, delimiter, hideRight)
end

local function Update(event)
    if not PHP.visible then return end
    local hp = UnitHealth("player")
    local hpSecret = IsSecretValue(hp) == true
    local maxHP, maxSecret = PHP._maxHP, false
    -- Only a health-only event may reuse a plain maximum. All max/identity/
    -- reshow/force events refresh it; secret health retains both native reads.
    if hpSecret or event ~= "UNIT_HEALTH" or maxHP == nil
        or PHP._maxHPOwner ~= PHP.owner or PHP._maxHPUnit ~= PHP.frame.unit then
        maxHP = UnitHealthMax("player")
        maxSecret = IsSecretValue(maxHP) == true
        if not maxSecret then
            maxHP = tonumber(maxHP) or 1
            if maxHP < 1 then maxHP = 1 end
        end
        PHP._maxHPOwner, PHP._maxHPUnit = PHP.owner, PHP.frame.unit
    end
    if not hpSecret then hp = tonumber(hp) or 0 end
    if maxSecret or PHP._maxHP ~= maxHP then
        SetBarMinMaxKnown(PHP.bar, maxHP, maxSecret)
        if maxSecret then PHP._maxHP = nil else PHP._maxHP = maxHP end
    end
    if hpSecret or PHP._hp ~= hp then
        SetBarValueKnown(PHP.bar, hp, hpSecret, true)
        if hpSecret then PHP._hp = nil else PHP._hp = hp end
        if not PHP._fixedText then UpdateText(hp, maxHP, event) end
    elseif maxSecret or PHP._textMaxHP ~= maxHP then
        if not PHP._fixedText then UpdateText(hp, maxHP, event) end
    end
    if maxSecret then PHP._textMaxHP = nil else PHP._textMaxHP = maxHP end
    ApplyColor(hp, maxHP, event)
end

local function ApplyResource(playerFrame)
    if ApplyLayout(playerFrame or GetPlayerFrame()) then
        PHP._hp = nil
        PHP._maxHP = nil
        PHP._textMaxHP = nil
        Update("FULL_REFRESH")
        if MSUF.ResourceVisibility then
            local owner = playerFrame or GetPlayerFrame()
            owner = owner._msufHealthVisualRoot or owner
            MSUF.ResourceVisibility.Bind(PHP.frame, owner, _cpDB.bars, "playerHPBar", "health")
            MSUF.ResourceVisibility.Bind(PHP.borderHost, owner, _cpDB.bars, "playerHPBar", "health")
        end
    end
end

    PHP = assert(E.PHP, "PlayerHP visual provider requires UF-owned state")
    CP, _cpDB = E.CP, E._cpDB
    UnitHealth, UnitHealthMax, UnitClass = E.UnitHealth, E.UnitHealthMax, E.UnitClass
    UnitHealth = InjectedAPI(UnitHealth, "PlayerHP injected UnitHealth")
    UnitHealthMax = InjectedAPI(UnitHealthMax, "PlayerHP injected UnitHealthMax")
    RAID_CLASS_COLORS = E.RAID_CLASS_COLORS
    CreateFrame, GetPlayerFrame, ResolveTexture = E.CreateFrame, E.GetPlayerFrame, E.ResolveTexture
    tonumber, type, tostring, pairs = E.tonumber or tonumber, E.type or type, E.tostring or tostring, E.pairs or pairs
    math_floor, string_format = E.math_floor or math_floor, E.string_format or string_format
    IsSecretValue = issecretvalue
    UnitHealthPercentAPI = E.UnitHealthPercent or UnitHealthPercent
    UnitHealthMissingAPI = E.UnitHealthMissing or UnitHealthMissing
    SCALE_100 = CurveConstants and CurveConstants.ScaleTo100
    return {
        PHP = PHP,
        Apply = ApplyResource,
        Layout = ApplyLayout,
        Create = Ensure,
        Update = Update,
        ApplyFont = ApplyFont,
        CopyPlayerTextSlots = CopyPlayerTextSlots,
        Hide = Hide,
    }
end
