-- Colors model: Frames responsibility. The bar gradient, dark tone, bar mode, bar color, castbar text color and
-- castbar resets the Colors page's frame sections and the editor's rows share.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AdvancedColorsParts
local ApiCall = Parts.ApiCall
local ApiRGB = Parts.ApiRGB
local ApplyBossTargetHighlightColor = Parts.ApplyBossTargetHighlightColor
local ApplyCastbarColors = Parts.ApplyCastbarColors
local ApplyGlobalOutlineColor = Parts.ApplyGlobalOutlineColor
local ApplyUnitframeColorWithReload = Parts.ApplyUnitframeColorWithReload
local CP = Parts.CP
local ClearRGB = Parts.ClearRGB
local ClearRGBAs = Parts.ClearRGBAs
local ClearRGBs = Parts.ClearRGBs
local CurrentApplyService = Parts.CurrentApplyService
local CurrentBarsScope = Parts.CurrentBarsScope
local DB = Parts.DB
local FILE = Parts.FILE
local G = Parts.G
local GradientScopeGet = Parts.GradientScopeGet
local GradientScopeSet = Parts.GradientScopeSet
local Opt = Parts.Opt
local RequestGeneral = Parts.RequestGeneral
local floor = Parts.floor
local max = Parts.max
local min = Parts.min

local function ApplyScopedBarGradientColors(reason)
    local apply = CurrentApplyService()
    local scope = CurrentBarsScope()
    if apply and type(apply.RequestBarGradients) == "function" then
        return apply.RequestBarGradients(reason or "MSUF2_BAR_GRADIENT_COLORS", scope)
    end
    return RequestGeneral(reason or "MSUF2_BAR_GRADIENT_COLORS", {
        preview = true,
        applyAll = false,
        notify = false,
        barGradients = true,
        barsScope = scope,
    })
end

local function GradientRGB(prefix)
    return tonumber(GradientScopeGet(prefix .. "R", 0)) or 0,
        tonumber(GradientScopeGet(prefix .. "G", 0)) or 0, tonumber(GradientScopeGet(prefix .. "B", 0)) or 0
end
local function SetGradientRGB(prefix, r, g, bcol, reason)
    GradientScopeSet(prefix .. "R", r)
    GradientScopeSet(prefix .. "G", g)
    GradientScopeSet(prefix .. "B", bcol)
    ApplyScopedBarGradientColors(reason)
end
-- The two gradient colors and their reset: the Colors page and the unit editor bind these same definitions.
local GRADIENT_COLORS = {
    health = { label = "Health gradient color", prefix = "healthBarGradientColor", reason = "MSUF2_HP_GRADIENT_COLOR",
        path = "bar_gradient.health.color" },
    power = { label = "Power gradient color", prefix = "powerBarGradientColor", reason = "MSUF2_POWER_GRADIENT_COLOR",
        path = "bar_gradient.power.color" },
}
local GRADIENT_RESET = { label = "Reset gradient colors", path = "bar_gradient.reset" }
-- position places the swatch on the page; the editor's row has none.
local function GradientColorRow(kind, position)
    local def = GRADIENT_COLORS[kind]
    return { "color", kind, { 0, 0, 0 }, { def.label }, domain = "barGradients", position = position, path = def.path,
        get = function() return GradientRGB(def.prefix) end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
        set = function(r, g, bcol) SetGradientRGB(def.prefix, r, g, bcol, def.reason) end }
end
local function ResetGradientColors()
    for _, def in pairs(GRADIENT_COLORS) do
        for _, channel in ipairs({ "R", "G", "B" }) do GradientScopeSet(def.prefix .. channel, 0) end
    end
    ApplyScopedBarGradientColors("MSUF2_RESET_GRADIENT_COLORS")
end
-- The boss target highlight swatch of the Highlight Colors section.
local function BossHighlightRow(position)
    return { "color", "bossTargetHighlightColor", { 1, 0.82, 0 }, { "Boss target highlight color" }, position = position,
        path = "table.bossTargetHighlightColor", source = G, apply = ApplyBossTargetHighlightColor }
end
Parts.BossHighlightRow, Parts.GRADIENT_RESET = BossHighlightRow, GRADIENT_RESET
Parts.GradientColorRow, Parts.ResetGradientColors = GradientColorRow, ResetGradientColors

-- The dark tone slider reads and writes through the engine's own dark color
-- rule. A profile can store a tinted darkBarR/G/B (the Suite factory profiles
-- do), which the engine paints over darkBarGray; the slider then shows that
-- painted brightness and scales the tint instead of leaving it in place.
-- At 0 the tint keeps a peak of 1/40 of one 8-bit level: black on screen,
-- and a drag back up still has the hue to scale.
local DARK_TINT_FLOOR = 0.0001
local darkToneColor = {}
local function ResolveDarkTone(g)
    local c = darkToneColor
    c.r, c.g, c.b = nil, nil, nil -- a fresh table, as the engine's settings cache uses
    MSUF.UF.Config.ResolveDarkColor(g, c)
    return c
end
local function DarkToneValue()
    local c = ResolveDarkTone(G())
    return min(100, max(0, floor(max(c.r, c.g, c.b) * 100 + 0.5)))
end
local function SetDarkTone(v)
    local g = G()
    local gray = (tonumber(v) or 0) / 100
    if g.darkBarR ~= nil or g.darkBarG ~= nil or g.darkBarB ~= nil then
        local c = ResolveDarkTone(g)
        local peak = max(c.r, c.g, c.b)
        if peak > 0 then
            local scale = max(gray, DARK_TINT_FLOOR) / peak
            g.darkBarR, g.darkBarG, g.darkBarB = c.r * scale, c.g * scale, c.b * scale
        else
            g.darkBarR, g.darkBarG, g.darkBarB = nil, nil, nil
        end
    end
    g.darkBarGray = gray
    g.darkBarTone = nil
    ApplyUnitframeColorWithReload()
end
-- An explicit global choice supersedes the individual modes carried by presets.
-- Individual frame controls can opt out again after this user action.
local function SetGlobalBarMode(mode, keepFrameOverrides)
    local db = DB()
    local g = db.general
    g.barMode = mode
    g.darkMode = (mode == "dark")
    g.useClassColors = (mode == "class")
    if keepFrameOverrides then return end
    for unit in pairs(M.UNIT_KEYS) do
        local conf = db[unit]
        if conf then conf.healthColorMode = nil end
    end
end

local function CurrentBarMode()
    local g = G()
    local mode = g.barMode
    if mode ~= "dark" and mode ~= "class" and mode ~= "unified" and mode ~= "gradient" then mode = (g.useClassColors and "class") or "dark" end
    return mode
end
local BAR_MODE_CARDS = {
    { mode = "dark", title = "Dark Mode", desc = "Dark, neutral bars for every frame." },
    { mode = "class", title = "Class Colors", desc = "Health bars use Blizzard class colors." },
    { mode = "unified", title = "Unified", desc = "One custom color for all health bars." },
    { mode = "gradient", title = "Gradient", desc = "Bar color follows health percent (low / mid / high)." },
}
local function ResetHealthGradientStops()
    local g = G()
    g.healthGradientLowR, g.healthGradientLowG, g.healthGradientLowB = 1, 0, 0
    g.healthGradientMidR, g.healthGradientMidG, g.healthGradientMidB = 1, 1, 0
    g.healthGradientHighR, g.healthGradientHighG, g.healthGradientHighB = 0, 1, 0
    ApplyUnitframeColorWithReload()
end

-- Health change style colours (MSUF_UF_Elements_LossFx.lua): label, general key
-- prefix, default, column, row and meta path (MSUF_Menu2_Model_Colors_Meta.lua).
local HEALTH_FX_COLOR_ROWS = {
    { "Ember", "healthFxEmberColor", { 1, 0.55, 0.08 }, 1, 1, "health_fx.ember_color" },
    { "Sparks", "healthFxSparkColor", { 1, 0.78, 0.38 }, 1, 2, "health_fx.spark_color" },
    { "Flare", "healthFxFlareColor", { 1, 0.95, 0.8 }, 1, 3, "health_fx.flare_color" },
    { "Splash", "healthFxSplashColor", { 1, 0.96, 0.9 }, 1, 4, "health_fx.splash_color" },
    { "Golden glow", "healthFxGlowColor", { 1, 0.86, 0.45 }, 2, 1, "health_fx.glow_color" },
    { "Green flash", "healthFxFlashColor", { 0.55, 1, 0.55 }, 2, 2, "health_fx.flash_color" },
    { "Light sweep", "healthFxSweepColor", { 1, 1, 0.85 }, 2, 3, "health_fx.sweep_color" },
    { "Heal preview", "healthFxGhostColor", { 0.8, 1, 0.8 }, 2, 4, "health_fx.ghost_color" },
}
local function ResetBarColors()
    local g = G()
    ClearRGBAs(g, "absorbBarColor", "healAbsorbBarColor", "powerBarBgColor", "aggroBorder", "purgeBorderColor", "barOutlineColor")
    ClearRGB(g, "healPredictionColor")
    ClearRGB(g, "healthLossColor")
    ClearRGB(g, "powerLossColor")
    for _, row in ipairs(HEALTH_FX_COLOR_ROWS) do ClearRGB(g, row[2]) end
    g.barOutlineColorMode = nil
    ClearRGBs(g, "hlAggroColor", "hlPurgeColor", "aggroBorderColor")
    g.powerBarBgMatchBarColor = nil
    ApplyGlobalOutlineColor()
end

-- The Castbar Text Colors card edits one castbar at a time (its "Editing:" selector, M._colorsCastbarDetailUnit), so four units
-- stay three swatches instead of twelve. An unset detail shows the shared castbar text color it inherits; the follow button
-- restores that. The editor's castbar part reads and writes the same colors through these.
function Parts.CastDetailUnit()
    local value = tostring(M._colorsCastbarDetailUnit or "player")
    if value == "target" or value == "focus" or value == "boss" or value == "arena" then return value end
    return "player"
end
function Parts.CastDetailRGB(suffix)
    local read = Opt.MSUF_GetCastbarDetailTextColor
    if type(read) == "function" then
        local r, g, bcol, custom = read(Parts.CastDetailUnit(), suffix)
        if custom == true then return r, g, bcol end
    end
    return ApiRGB("GetCastbarTextColor", 1, 1, 1)
end
function Parts.SetCastDetailRGB(suffix, r, g, bcol)
    local write = Opt.MSUF_SetCastbarDetailTextColor
    if type(write) == "function" then write(Parts.CastDetailUnit(), suffix, r, g, bcol) end
    ApplyCastbarColors()
end
function Parts.ResetCastDetailRGB()
    local reset = MSUF.Require("MSUF_ResetCastbarDetailTextColor", FILE)
    local castUnit = Parts.CastDetailUnit()
    reset(castUnit, "SpellName")
    reset(castUnit, "Time")
    reset(castUnit, "TargetName")
    ApplyCastbarColors()
end

local function ResetCastbarColors()
    local apiOwnsRefresh = ApiCall("ResetCastbarTextColorToGlobal")
    apiOwnsRefresh = ApiCall("ResetCastbarTargetNameColor") or apiOwnsRefresh
    apiOwnsRefresh = ApiCall("ResetCastbarBorderColor") or apiOwnsRefresh
    apiOwnsRefresh = ApiCall("ResetCastbarBackgroundColor") or apiOwnsRefresh
    local g = G()
    ClearRGBs(g, "castbarInterruptible", "castbarNonInterruptible", "castbarInterruptFeedback", "castbarInterruptUnavailable")
    ClearRGB(g, "castbarTargetName")
    g.castbarInterruptUnavailableColor = nil
    g.focusCastbarOverrideEnabled = false
    g.focusCastbarOverrideColor = nil
    g.playerCastbarOverrideEnabled = false
    g.playerCastbarOverrideMode = "CLASS"
    ClearRGB(g, "playerCastbarOverride")
    g.kickReadyColor, g.kickNotReadyColor = nil, nil
    if not apiOwnsRefresh then ApplyCastbarColors() end
end

-- Explicit load-time exports for the following responsibility modules.
Parts.ApplyScopedBarGradientColors = ApplyScopedBarGradientColors
-- The editor's All frames rows (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) bind these same readers, writers and resets.
Parts.CurrentBarMode, Parts.SetGlobalBarMode, Parts.DarkToneValue, Parts.SetDarkTone =
    CurrentBarMode, SetGlobalBarMode, DarkToneValue, SetDarkTone
Parts.ResetHealthGradientStops, Parts.ResetBarColors, Parts.ResetCastbarColors =
    ResetHealthGradientStops, ResetBarColors, ResetCastbarColors
Parts.HEALTH_FX_COLOR_ROWS, Parts.BAR_MODE_CARDS = HEALTH_FX_COLOR_ROWS, BAR_MODE_CARDS
-- The context-color registry (Model/MSUF_Menu2_Model_Colors_Context.lua) picks this apply from M.ColorsPage.
CP.ApplyScopedBarGradientColors = ApplyScopedBarGradientColors
