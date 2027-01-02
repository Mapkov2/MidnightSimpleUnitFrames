local _, MSUF = ...
local FILE = "Features/Gameplay/MSUF_Feature_GameplayConfig.lua"
local Require, Optional = MSUF.Require, MSUF.Optional

-- Gameplay configuration defaults.
-- Initializes and clamps DB fields for optional gameplay features. Runtime modules consume
-- these values later; this file should not create frames or register gameplay events.
local type, rawget, tonumber = type, rawget, tonumber
local LibStub = LibStub
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
local ResolveFontPath = Require("MSUF_ResolveFontPath", FILE)

local Tr = MSUF.Translate

local L_GAMEPLAY_COLORS_TIP
local function RefreshLocaleText()
    L_GAMEPLAY_COLORS_TIP = Tr("Tip: Gameplay colors are in Colors > Gameplay")
end
RefreshLocaleText()
MSUF.RegisterLocaleCallback("MSUF_GameplayConfig", RefreshLocaleText)

local function Default(g, key, value)
    if g[key] == nil then g[key] = value end
end

local function DefaultText(g, key, value)
    if type(g[key]) ~= "string" or g[key] == "" then g[key] = value end
end

local function DefaultRGB(g, key, r, gCol, b)
    if type(g[key]) ~= "table" then g[key] = { r, gCol, b } end
end

local function ClampPositive(g, key, default, minValue, maxValue)
    local v = tonumber(g[key])
    if not v or v <= 0 then v = default end
    if v < minValue then v = minValue elseif v > maxValue then v = maxValue end
    g[key] = v
end
local gameplayDBCache

local function EnsureGameplayDefaults(profile)
    -- Comparisons and page resets fill a detached copy. Only a live lookup may bind a profile or publish the cache.
    local db = profile
    if db == nil then
        db = MSUF_DB
        if (not MSUF.Lifecycle or not MSUF.Lifecycle.Bound)
            and (type(db) ~= "table" or type(MSUF_ActiveProfile) ~= "string") then
            Require("MSUF_InitProfiles", FILE)()
            db = MSUF_DB
        end
        if type(db) ~= "table" then
            -- Run the Defaults bootstrap instead of assigning a bare table here: a
            -- hand-rolled MSUF_DB would carry neither the defaults nor the profile binding.
            Require("MSUF_EnsureDB", FILE)()
            db = MSUF_DB
        end
    end
    if type(db.gameplay) ~= "table" then
        db.gameplay = {}
    end

    local g = db.gameplay

    Default(g, "nameplateMeleeSpellID", 0)
    Default(g, "combatOffsetX", 0)
    Default(g, "combatOffsetY", -200)
    Default(g, "enableCombatTimer", false)
    Default(g, "cooldownIcons", false)
    Default(g, "lockCombatTimer", false)
    Default(g, "combatTimerClickThrough", true)
    Default(g, "combatTimerAnchor", "none")
    DefaultRGB(g, "combatTimerColor", 1, 1, 1)
    ClampPositive(g, "combatFontSize", 24, 10, 64)

    DefaultText(g, "combatStateAnchor", "none")
    Default(g, "combatStateOffsetX", 0)
    Default(g, "combatStateOffsetY", 80)
    Default(g, "lockCombatState", false)
    Default(g, "combatStateDuration", 1.5)
    Default(g, "enableCombatStateText", false)
    Default(g, "combatStateColorSync", false)
    Default(g, "combatStateEnterText", "+Combat")
    Default(g, "combatStateLeaveText", "-Combat")
    if g.combatStateEnterColor == nil then g.combatStateEnterColor = { 1, 1, 1 } end
    if g.combatStateLeaveColor == nil then g.combatStateLeaveColor = { 0.7, 0.7, 0.7 } end
    ClampPositive(g, "combatStateFontSize", 24, 10, 64)

    Default(g, "enableCombatCrosshair", false)
    Default(g, "crosshairThickness", 2)
    Default(g, "crosshairSize", 40)
    Default(g, "enableCombatCrosshairMeleeRangeColor", false)
    DefaultRGB(g, "crosshairInRangeColor", 0, 1, 0)
    DefaultRGB(g, "crosshairOutRangeColor", 1, 0, 0)
    Default(g, "meleeSpellPerClass", false)
    Default(g, "meleeSpellPerSpec", false)
    if type(g.nameplateMeleeSpellIDByClass) ~= "table" then g.nameplateMeleeSpellIDByClass = {} end
    if type(g.nameplateMeleeSpellIDBySpec) ~= "table" then g.nameplateMeleeSpellIDBySpec = {} end

    -- Blizzard's TotemFrame is class-agnostic and parented to PlayerFrame, which MSUF hides, so
    -- this helper is what makes an occupied totem slot visible at all. Seeded on for every class
    -- instead of just Shaman/Monk; profiles that already stored a value keep it.
    Default(g, "enablePlayerTotems", true)
    ClampPositive(g, "playerTotemsIconSize", 24, 8, 64)
    Default(g, "playerTotemsOffsetX", 0)
    Default(g, "playerTotemsOffsetY", -6)
    DefaultText(g, "playerTotemsAnchor", "player")
    DefaultText(g, "playerTotemsAnchorFrom", "TOPLEFT")
    DefaultText(g, "playerTotemsAnchorTo", "BOTTOMLEFT")

    g.playerTotemsShowText = nil
    g.playerTotemsScaleTextByIconSize = nil
    g.playerTotemsSpacing = nil
    g.playerTotemsGrowthDirection = nil
    g.playerTotemsFontSize = nil
    g.playerTotemsTextColor = nil

    Default(g, "shownGameplayColorsTip", false)

    if profile == nil then gameplayDBCache = g end
    return g
end

local function GetGameplayDBFast()
    local db = MSUF_DB
    local activeGameplay = type(db) == "table" and db.gameplay or nil
    if type(gameplayDBCache) == "table" and gameplayDBCache == activeGameplay then
        return gameplayDBCache
    end
    return EnsureGameplayDefaults()
end

do
    local POPUP_KEY = "MSUF_GAMEPLAY_COLORS_TIP"

    -- One button: an MSUF-owned prompt (Shell/UI/MSUF_Widgets.lua); Escape closes it.
    function MSUF.MSUF_MaybeShowGameplayColorsTip()
        local g = EnsureGameplayDefaults()
        if g and g.shownGameplayColorsTip then return end
        if g then g.shownGameplayColorsTip = true end
        MSUF.UI.ShowPrompt(POPUP_KEY, { text = L_GAMEPLAY_COLORS_TIP, accept = OKAY, single = true })
    end
end

-- Enter/leave text follows the combat timer even when the timer is hidden.
-- Earlier profiles have no owner flag. An explicit shadow Off is a local style.
local Layers = MSUF.FontLayers
local GameplayText = { Own = Layers.Own }
MSUF.GameplayText = GameplayText
function GameplayText.Source(g, base)
    if base == "combatState" then return Layers.Source(g, base, g, "combatTimer") end
    return Layers.Source(g, base)
end

local function ResolveHUDTextStyle(record, prefix, general, defaultShadow)
    local outline = record[prefix .. "Outline"]
    if not outline or outline == "" or outline == "GLOBAL" then
        outline = general.noOutline and "NONE" or general.boldText and "THICKOUTLINE" or "OUTLINE"
    end
    local rendering = record[prefix .. "Rendering"]
    local inherit = not rendering or rendering == "" or rendering == "GLOBAL"
    local slug = rendering == "SLUG" or inherit and general.fontSlug == true
    local flags = Require("MSUF_ComposeFontFlags", FILE)(outline,
        rendering == "SHARP" or inherit and general.fontMonochrome == true, slug)
    local enabled = record[prefix .. "Shadow"]
    if enabled == nil then enabled = defaultShadow end
    if enabled == nil then enabled = general.textBackdrop ~= false end
    local metrics = Require("MSUF_ResolveFontShadowMetrics", FILE)
    local opacity, distance = metrics(general.fontShadowOpacity, general.fontShadowDistance, general.fontShadowStrength)
    local alpha, offset = record[prefix .. "ShadowOpacity"], record[prefix .. "ShadowDistance"]
    if alpha or offset then opacity, distance = metrics(alpha, offset, nil, opacity, distance) end
    return flags, enabled == true and not slug, opacity, distance
end
-- The detached GCD and the focus tracker have their own FontStrings too.
-- Reads are side-effect free so the font overview never seeds a disabled HUD.
function MSUF.MSUF_ResolveHUDTextStyle(record, prefix, general, defaultShadow)
    if prefix == "combatState" or prefix == "combatTimer" then
        record, prefix = GameplayText.Source(record, prefix)
    else
        local visuals = MSUF.Castbars and MSUF.Castbars.Visuals
        if visuals and visuals.TextStyleSource then
            local source, base = visuals.TextStyleSource(record, prefix)
            -- Only untouched legacy GCD and focus text keeps its native shadow default.
            if base ~= prefix or record[prefix .. "Own"] ~= nil then defaultShadow = nil end
            record, prefix = source, base
        end
    end
    return ResolveHUDTextStyle(record, prefix, general, defaultShadow)
end

local function GetGameplayFontSettings(kind)
    local gGameplay = EnsureGameplayDefaults()

    local db = MSUF_DB
    local general = (db and db.general) or {}

    local fontPath

    local source, prefix = GameplayText.Source(gGameplay, kind == "timer" and "combatTimer" or kind == "state" and "combatState" or "")
    local fontKey = source[prefix .. "Font"]
    if not fontKey or fontKey == "" or fontKey == "GLOBAL" then fontKey = general.fontKey end
    if fontKey and fontKey ~= "" then
        fontPath = Require("MSUF_GetFontPathForKey", FILE)(fontKey)
    end
    if (not fontPath or fontPath == "") and LSM and fontKey and fontKey ~= "" then
        local fetched = Require("MSUF_GetRawLSMFontPath", FILE)(LSM, fontKey)
        if not fetched and type(LSM.HashTable) == "function" then
            local fonts = LSM:HashTable("font")
            fetched = fonts and fonts[fontKey]
        end
        if fetched then
            fontPath = ResolveFontPath(fetched, general.fontSize or 14, "")
        end
    end

    if not fontPath or fontPath == "" then
        fontPath = ResolveFontPath("Fonts/FRIZQT__.TTF", general.fontSize or 14, "")
    end

    local flags, useShadow, opacity, distance = ResolveHUDTextStyle(source, prefix, general)

    local colorKey = (general.fontColor or "white"):lower()
    local colors = Optional("MSUF_FONT_COLORS")
    local colorTbl = (colors and colors[colorKey]) or (colors and colors.white) or {1, 1, 1}
    local fr, fg, fb = colorTbl[1], colorTbl[2], colorTbl[3]

    local baseSize  = general.fontSize or 14
    local override

    if kind == "timer" then
        override = gGameplay.combatFontSize or 0
    elseif kind == "state" then
        override = gGameplay.combatStateFontSize
        if not override or override == 0 then
            override = gGameplay.combatFontSize or 0
        end
    else
        override = gGameplay.fontSize or 0
    end
    local effSize
    if override > 0 then
        effSize = override
    else
        effSize = math.floor(baseSize * 1.6 + 0.5)
    end

    return fontPath, flags, fr, fg, fb, effSize, useShadow, opacity, distance
end

local function _MSUF_NormalizeRGB(tbl, dr, dg, db)
    if type(tbl) == "table" then
        local r = tonumber(tbl[1])
        local g = tonumber(tbl[2])
        local b = tonumber(tbl[3])
        if r and g and b then
            if r < 0 then r = 0 elseif r > 1 then r = 1 end
            if g < 0 then g = 0 elseif g > 1 then g = 1 end
            if b < 0 then b = 0 elseif b > 1 then b = 1 end
            return r, g, b
        end
    end
    return dr or 1, dg or 1, db or 1
end

local function MSUF_GetCombatStateColors(g)
    local er, eg, eb = _MSUF_NormalizeRGB(g and g.combatStateEnterColor, 1, 1, 1)
    local lr, lg, lb = _MSUF_NormalizeRGB(g and g.combatStateLeaveColor, 0.7, 0.7, 0.7)

    if g and g.combatStateColorSync then
        lr, lg, lb = er, eg, eb
    end
    return er, eg, eb, lr, lg, lb
end

MSUF.MSUF_EnsureGameplayDefaults = EnsureGameplayDefaults
MSUF.MSUF_GetGameplayDBFast = GetGameplayDBFast
MSUF.MSUF_GetGameplayFontSettings = GetGameplayFontSettings
MSUF.MSUF_NormalizeRGB = _MSUF_NormalizeRGB
MSUF.MSUF_GetCombatStateColors = MSUF_GetCombatStateColors
