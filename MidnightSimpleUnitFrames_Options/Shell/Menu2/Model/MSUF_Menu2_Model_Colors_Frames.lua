-- Colors model: Frames responsibility. The bar gradient, dark tone, bar mode, bar color, castbar and highlight rows and
-- their resets: one definition each, which the Colors page's frame sections lay out and the editor's rows list.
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
local CurrentApplyService = Parts.CurrentApplyService
local CurrentBarsScope = Parts.CurrentBarsScope
local DB = Parts.DB
local FILE = Parts.FILE
local G = Parts.G
local GradientScopeGet = Parts.GradientScopeGet
local GradientScopeSet = Parts.GradientScopeSet
local Opt = Parts.Opt
local RequestGeneral = Parts.RequestGeneral
local ResetGeneralRGBAs = Parts.ResetGeneralRGBAs
local SavedDefault = Parts.SavedDefault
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
local function SharedGradientRGB(prefix)
    local general = G()
    return tonumber(general[prefix .. "R"]) or 0, tonumber(general[prefix .. "G"]) or 0,
        tonumber(general[prefix .. "B"]) or 0
end
local function SetGradientRGB(prefix, r, g, bcol, reason)
    M.GlobalPage.WriteBarRGB(GradientScopeSet, prefix, r, g, bcol, 0, 0, 0)
    ApplyScopedBarGradientColors(reason)
end
local function ClearGradientRGB(entry, prefix)
    if type(entry) ~= "table" then return end
    local legacy = type(entry.gradientOverrideKeys) == "table" and entry.gradientOverrideKeys or nil
    local mark
    if entry.hlOverride == true then mark = false end
    for _, channel in ipairs({ "R", "G", "B" }) do
        local key = prefix .. channel
        entry[key] = nil
        if legacy then legacy[key] = nil end
        M.GlobalPage.SetBarKeyOwner(entry, key, mark)
    end
end
local function ClearScopedGradientRGB(scope, prefix)
    local db = M.EnsureDB()
    for _, entryKey in ipairs(M.GlobalPage.ScopeDBKeys(scope) or {}) do
        ClearGradientRGB(db and db[entryKey], prefix)
    end
end
local function ResetGradientRGB(prefix, reason)
    local scope = CurrentBarsScope()
    if scope == "shared" then
        SetGradientRGB(prefix, 0, 0, 0, reason)
        return
    end
    ClearScopedGradientRGB(scope, prefix)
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
    return { "color", kind, { 0, 0, 0, current = function()
            if CurrentBarsScope() == "shared" then return 0, 0, 0 end
            return SharedGradientRGB(def.prefix)
        end,
            reset = function() ResetGradientRGB(def.prefix, "MSUF2_RESET_" .. def.reason) end },
        { def.label }, domain = "barGradients", position = position, path = def.path,
        get = function() return GradientRGB(def.prefix) end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
        set = function(r, g, bcol) SetGradientRGB(def.prefix, r, g, bcol, def.reason) end }
end
local function ResetGradientColors()
    local scope = CurrentBarsScope()
    for _, def in pairs(GRADIENT_COLORS) do
        if scope == "shared" then
            M.GlobalPage.WriteBarRGB(GradientScopeSet, def.prefix, 0, 0, 0, 0, 0, 0)
        else
            ClearScopedGradientRGB(scope, def.prefix)
        end
    end
    ApplyScopedBarGradientColors("MSUF2_RESET_GRADIENT_COLORS")
end
-- The boss target highlight swatch of the Highlight Colors section.
local function BossHighlightRow(position)
    return { "color", "bossTargetHighlightColor", SavedDefault("general", "bossTargetHighlightColor", 1, 0.82, 0),
        { "Boss target highlight color" }, position = position,
        path = "table.bossTargetHighlightColor", source = G, apply = ApplyBossTargetHighlightColor }
end
Parts.BossHighlightRow, Parts.GRADIENT_RESET = BossHighlightRow, GRADIENT_RESET
Parts.GradientColorRow, Parts.ResetGradientColors = GradientColorRow, ResetGradientColors
Parts.ClearGradientRGB = ClearGradientRGB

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
    local inherited = ResolveDarkTone({ darkBgBrightness = g.darkBgBrightness }).r
    local custom = gray ~= inherited or g.darkBarR ~= nil or g.darkBarG ~= nil or g.darkBarB ~= nil
    g.darkBarGray = custom and gray or nil
    M.ControlSchema.Companion(g, "darkBarTone", custom, nil)
    ApplyUnitframeColorWithReload()
end
-- An explicit global choice, on the Colors page and in the editor alike: the frames that show the old mode follow the new one, a
-- frame with a mode of its own keeps it (FrameDefaultsOwn; a release brings it back). The pick ends a temporary projection.
local function SetGlobalBarMode(mode)
    local db = DB()
    local g = db.general
    M.FrameDefaultsOwn.Follow("general.barMode")
    local forget = M.ControlSchema.ForgetProjection
    forget(g, "enableHealthGradient")
    forget(g, "barMode")
    forget(g, "darkMode")
    forget(g, "useClassColors")
    g.barMode = mode
    g.darkMode = (mode == "dark")
    g.useClassColors = (mode == "class")
    for unit in pairs(M.UNIT_KEYS) do
        if db[unit] then forget(db[unit], "healthColorMode") end
    end
    for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
        local conf = db["gf_" .. entry.value]
        if conf then forget(conf, "gfBarMode") end
    end
    ApplyUnitframeColorWithReload()
    M.RequestRefresh(nil, "colors-bar-mode")
end

local function CurrentBarMode()
    local g = G()
    local mode = g.barMode
    if mode ~= "dark" and mode ~= "class" and mode ~= "unified" and mode ~= "gradient"
      and mode ~= "healthclassic" and mode ~= "classred" then mode = (g.useClassColors and "class") or "dark" end
    return mode
end
local BAR_MODE_CARDS = {
    { mode = "dark", title = "Dark Mode", desc = "Dark, neutral bars for every frame." },
    { mode = "class", title = "Class Colors", desc = "Health bars use Blizzard class colors." },
    { mode = "unified", title = "Unified", desc = "One custom color for all health bars." },
    { mode = "gradient", title = "Gradient", desc = "Bar color follows health percent (low / mid / high)." },
    { mode = "healthclassic", title = "Green to red", desc = "Green at full health, yellow at half, red at zero." },
    { mode = "classred", title = "Class to red", desc = "Class color fades to red. Red classes pass through yellow." },
}
local function ResetHealthGradientStops()
    ResetGeneralRGBAs("healthGradientLow", "healthGradientMid", "healthGradientHigh")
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
    ResetGeneralRGBAs("absorbBarColor", "healAbsorbBarColor", "powerBarBgColor", "aggroBorder", "purgeBorderColor", "barOutlineColor",
        "healPredictionColor", "healthLossColor", "powerLossColor", "hlAggroColor", "hlPurgeColor", "aggroBorderColor")
    for _, row in ipairs(HEALTH_FX_COLOR_ROWS) do ResetGeneralRGBAs(row[2]) end
    g.barOutlineColorMode = nil
    g.powerBarBgMatchBarColor = nil
    ApplyGlobalOutlineColor()
end

-- The Castbar Text Colors card edits one castbar at a time (its "Editing:" selector, M._colorsCastbarDetailUnit), so four units
-- stay three swatches instead of twelve. Unset spell and time details inherit the shared castbar text color; the target name
-- instead follows its shared target-name color or the class-color fallback. The follow button restores those defaults.
-- A frame's editor names its own castbar while it reads or writes (editorCastDetailUnit).
function Parts.CastDetailUnit()
    local value = tostring(M.editorCastDetailUnit or M._colorsCastbarDetailUnit or "player")
    if value == "target" or value == "focus" or value == "boss" or value == "arena" then return value end
    return "player"
end
function Parts.CastDetailRGB(suffix)
    local read = Opt.MSUF_GetCastbarDetailTextColor
    if type(read) == "function" then
        local r, g, bcol, custom = read(Parts.CastDetailUnit(), suffix)
        if custom == true then return r, g, bcol end
    end
    if suffix == "TargetName" then
        return ApiRGB("GetCastbarTargetNameColor", 1, 1, 1)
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
    return M.RunWithHistory("Reset castbar colors", "colors:reset:castbar", function()
        local g = G()
        -- No reset API of their own: written before the API resets repaint the castbars.
        ResetGeneralRGBAs("castbarLatency", "castbarInterruptible", "castbarNonInterruptible", "castbarInterruptFeedback",
            "castbarInterruptUnavailable")
        local apiOwnsRefresh = ApiCall("ResetCastbarTextColorToGlobal")
        apiOwnsRefresh = ApiCall("ResetCastbarTargetNameColor") or apiOwnsRefresh
        apiOwnsRefresh = ApiCall("ResetCastbarBorderColor") or apiOwnsRefresh
        apiOwnsRefresh = ApiCall("ResetCastbarBackgroundColor") or apiOwnsRefresh
        g.castbarInterruptUnavailableColor = nil
        g.focusCastbarOverrideEnabled = false
        g.focusCastbarOverrideColor = nil
        g.gcdBarColorEnabled, g.gcdBarColor = false, nil
        -- The player's castbar ships in the class color, so its override goes back to the shipped values, not to off.
        for _, part in ipairs({ "Enabled", "Mode", "R", "G", "B" }) do
            local key = "playerCastbarOverride" .. part
            g[key] = MSUF.Defaults.Get("general", key)
        end
        g.kickReadyColor, g.kickNotReadyColor, g.castbarLastTickColor = nil, nil, nil
        if not apiOwnsRefresh then ApplyCastbarColors() end
    end)
end

-- ---- Row definitions (Model/MSUF_Menu2_Model_Colors.lua): the frame sections of the Colors page and the editor's rows ----
local AP = M.AdvancedPage
local ApiColorRows, ColorRow, TableColorRow = Parts.ApiColorRows, Parts.ColorRow, Parts.TableColorRow
local ApiValue, ApiSetRGB, ApplyColors = Parts.ApiValue, Parts.ApiSetRGB, Parts.ApplyColors
local GeneralRGB, SetGeneralRGB = Parts.GeneralRGB, Parts.SetGeneralRGB
local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."

-- Unitframe Global Coloring. The bar mode decides which rows apply: the unified color in Unified, the dark tone in Dark Mode,
-- the Health Gradient switch in Gradient, and its stops, strength and reset while that switch is on too.
local function GradientMode() return CurrentBarMode() == "gradient" end
local function GradientOn() return GradientMode() and G().enableHealthGradient ~= false end
local GRADIENT_SWITCH = { "Health color gradient (HP%)", GradientOn }
local function GradientRow(row)
    row.enabled, row.turnOn = GradientOn, GRADIENT_SWITCH
    return row
end
local BAR_MODE_VALUES = {}
for i, card in ipairs(BAR_MODE_CARDS) do BAR_MODE_VALUES[i] = { value = card.mode, text = card.title } end
local BAR_MODE = { path = "appearance.bar_mode", kind = "segment", label = "Bar mode", scope = "colors", domain = "unitColors",
    reapplySelection = true, wholeProfile = true, values = BAR_MODE_VALUES, dependents = true, get = CurrentBarMode,
    set = SetGlobalBarMode }
-- A bar mode color under the general prefix R / G / B (and A when the picker sends one), applied with the frame reload.
local function ModeColor(label, prefix, default)
    local dr, dg, db = default[1], default[2], default[3]
    return ColorRow("general." .. prefix, label, "unitColors", SavedDefault("general", prefix, dr, dg, db),
        function() return GeneralRGB(prefix, dr, dg, db) end,
        function(r, g, b, a)
            SetGeneralRGB(prefix, r, g, b, a)
            ApplyUnitframeColorWithReload()
        end)
end
local UNIFIED_COLOR = ModeColor("Unified bar color", "unifiedBar", { 0.10, 0.60, 0.90 })
UNIFIED_COLOR.enabled, UNIFIED_COLOR.value = function() return CurrentBarMode() == "unified" end, { "Bar mode", "Unified" }
local GRADIENT_STOPS = {
    GradientRow(ModeColor("Low", "healthGradientLow", { 1, 0, 0 })),
    GradientRow(ModeColor("Mid", "healthGradientMid", { 1, 1, 0 })),
    GradientRow(ModeColor("High", "healthGradientHigh", { 0, 1, 0 })),
}
-- The dark tone stays on while the global mode or any frame's own mode is Dark Mode, on the page and in the editor alike.
local function DarkToneUsed()
    if CurrentBarMode() == "dark" then return true end
    local db = DB()
    for unit in pairs(M.UNIT_KEYS) do
        local own = db[unit] and db[unit].healthColorMode
        if type(own) == "string" and own:lower() == "dark" then return true end
    end
    for _, scope in ipairs(M.GroupSpecs.SCOPE_VALUES or {}) do
        local group = db["gf_" .. scope.value]
        local own = group and group.gfBarMode
        if type(own) == "string" and own:lower() == "dark" then return true end
    end
    return false
end
local DARK_TONE = { path = "appearance.dark_mode_tone", kind = "slider", label = "Dark mode bar color", range = { 0, 100, 1 },
    enabled = DarkToneUsed, value = { "Bar mode", "Dark Mode" }, get = DarkToneValue, set = SetDarkTone }
-- A general key the page binds as a table row (source, key, default, apply) and the editor reads the same way.
local function KeyRow(def)
    local read = def.kind == "slider" and AP.NumValue or AP.BoolValue
    def.get = function() return read(def.source(), def.key, def.default) end
    def.write = { call = AP.SetValue, source = def.source, args = { def.apply } }
    return def
end
local BAR_MODE_SETTING = { savedKey = "general.barMode" }
local function SetHealthGradientSwitch(value)
    local on = value == true
    local db, seed = DB(), M.ControlSchema.Companion
    local general = db.general
    local _, temporary = M.ControlSchema.OriginalValue(general, "barMode")
    if temporary or CurrentBarMode() ~= "gradient" then
        -- The frames that follow the bar mode take Gradient with it (and their mode back on Off); an own mode stays.
        local own = {}
        for _, frame in ipairs(M.FrameDefaultsOwn.Frames(BAR_MODE_SETTING)) do own[frame.scope] = true end
        seed(general, "enableHealthGradient", on, true)
        seed(general, "barMode", on, "gradient")
        seed(general, "darkMode", on, false)
        seed(general, "useClassColors", on, false)
        for unit in pairs(M.UNIT_KEYS) do
            if db[unit] and not own[unit] then seed(db[unit], "healthColorMode", on, nil) end
        end
        for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
            local conf = db["gf_" .. entry.value]
            if conf and not own[entry.value] then seed(conf, "gfBarMode", on, nil) end
        end
    else
        general.enableHealthGradient = M.ControlSchema.ProjectedValue(general, "enableHealthGradient", not on, on,
            general.enableHealthGradient ~= nil)
    end
    ApplyUnitframeColorWithReload()
    M.RequestRefresh(nil, "colors-health-gradient")
end
local HEALTH_GRADIENT = { path = "appearance.gradient.enabled", kind = "toggle", label = "Health color gradient (HP%)", switch = true,
    dependents = true, wholeProfile = true, reapplySelection = true, scope = "colors", domain = "unitColors",
    source = G, key = "enableHealthGradient", default = true, enabled = function() return true end,
    customSetReason = COMPOSITE, get = GradientOn, set = SetHealthGradientSwitch,
    tip = "Colors health bars by remaining HP% (Low / Mid / High). Turning this on switches Bar mode to Gradient.",
    tipLabel = true }
local GRADIENT_STRENGTH = KeyRow({ path = "appearance.gradient.strength", kind = "slider", label = "Health strength (%)",
    range = { 0, 1, 0.05 }, percent = true, source = G, key = "gradientStrength", default = 0.45, apply = ApplyUnitframeColorWithReload,
    tip = "How dark the health bar shade gets at its strongest edge. 0% shows no shade, 100% uses the full shade color.",
    tipLabel = true })
GRADIENT_STRENGTH.enabled = function() return G().enableGradient == true end
GRADIENT_STRENGTH.turnOn = { "Health gradient", function() return G().enableGradient == true end }
local GRADIENT_STOPS_RESET = GradientRow({ path = "appearance.gradient.reset", label = "Reset gradient", domain = "unitColors",
    action = ResetHealthGradientStops })

-- Bar & Prediction Colors. The power bar background color is off while the background matches the health bar (the API's
-- answer, else the saved key).
local function SavedPowerBgMatch() return G().powerBarBgMatchBarColor == true end
local function PowerBgMatch() return ApiValue("GetPowerBarBackgroundMatchHP", SavedPowerBgMatch) end
local function PowerBgOwn() return not PowerBgMatch() end
local function PowerBgDefaultRGB()
    return ApiRGB("GetClassBarBgColor", 0, 0, 0)
end
local function ResetPowerBgOverride()
    local g = G()
    g.powerBarBgColorR, g.powerBarBgColorG, g.powerBarBgColorB, g.powerBarBgColorA = nil, nil, nil, nil
    ApplyColors()
end
local BAR_OVERLAY_COLORS = ApiColorRows("unitColors", ApplyColors, {
    { "Absorb Bar Color", "GetAbsorbOverlayColor", "SetAbsorbOverlayColor", 1, 1, 1, "absorbBarColor" },
    { "Heal-Absorb / Negative Heal", "GetHealAbsorbOverlayColor", "SetHealAbsorbOverlayColor", 0.7, 0, 0, "healAbsorbBarColor" },
    { "Power Bar Background Color", "GetPowerBarBackgroundColor", "SetPowerBarBackgroundColor", 0, 0, 0, "powerBarBgColor" },
    { "Aggro Border Color", "GetAggroBorderColor", "SetAggroBorderColor", 1, 0.55, 0, "hlAggroColor" },
})
-- The absorb bars' opacity is absorbBarOpacity / healAbsorbBarOpacity (unit editor, Absorbs); these rows' alpha never reaches
-- the runtime.
BAR_OVERLAY_COLORS.SetAbsorbOverlayColor.opacityLocked = true
BAR_OVERLAY_COLORS.SetHealAbsorbOverlayColor.opacityLocked = true
-- The live frames show a dummy of these while the picker edits them (MSUF_Menu2_ContextColorPicker.lua).
BAR_OVERLAY_COLORS.SetAbsorbOverlayColor.runtimePreview = "absorb"
BAR_OVERLAY_COLORS.SetHealAbsorbOverlayColor.runtimePreview = "healAbsorb"
BAR_OVERLAY_COLORS.SetAggroBorderColor.runtimePreview = "aggro"
BAR_OVERLAY_COLORS.SetPowerBarBackgroundColor.enabled = PowerBgOwn
BAR_OVERLAY_COLORS.SetPowerBarBackgroundColor.turnOff = { "Power background matches HP", PowerBgOwn }
BAR_OVERLAY_COLORS.SetPowerBarBackgroundColor.default.current = PowerBgDefaultRGB
BAR_OVERLAY_COLORS.SetPowerBarBackgroundColor.default.reset = ResetPowerBgOverride
-- The match switch writes through the API when it answers, else the saved key and the colors apply.
local function WritePowerBgMatch(record, key, value)
    if not ApiCall("SetPowerBarBackgroundMatchHP", value) then
        record[key] = value and true or false
        ApplyColors()
    end
end
local POWER_BG_MATCH = { path = "bar.power_background_match_health", kind = "toggle", label = "Power background matches HP",
    dependents = true, get = PowerBgMatch, write = { source = G, call = WritePowerBgMatch } }
-- A bar color under the general prefix R / G / B, then the colors apply. It has no opacity, so an older saved one is not given.
local function BarColor(path, label, prefix, default)
    local dr, dg, db = default[1], default[2], default[3]
    return ColorRow(path, label, "unitColors", SavedDefault("general", prefix, dr, dg, db), function()
            local r, g, b = GeneralRGB(prefix, dr, dg, db)
            return r, g, b
        end,
        function(r, g, b)
            local general = G()
            general[prefix .. "R"], general[prefix .. "G"], general[prefix .. "B"] = r, g, b
            ApplyColors()
        end)
end
local BAR_COLORS = {
    heal = BarColor("prediction.heal_color", "Positive Heal Prediction", "healPredictionColor", { 0, 1, 0 }),
    healthLoss = BarColor("bar.health_loss_color", "Health loss glow", "healthLossColor", { 1, 0.55, 0.08 }),
    powerLoss = BarColor("bar.power_loss_color", "Power loss glow", "powerLossColor", { 0.70, 0.90, 1 }),
    purge = ColorRow("bar.purge_border_color", "Purge Border Color", "unitColors",
        SavedDefault("general", "hlPurgeColor", 1.00, 0.85, 0.00),
        function() return Parts.GeneralRGBAlias("hlPurgeColor", "purgeBorderColor", 1.00, 0.85, 0.00) end,
        function(r, g, b) Parts.SetGeneralRGBAlias("hlPurgeColor", "purgeBorderColor", r, g, b) end),
    outline = ColorRow("bar.outline_color", "Frame outline color", "unitColors", SavedDefault("general", "barOutlineColor", 0, 0, 0),
        function() return GeneralRGB("barOutlineColor", 0, 0, 0) end,
        function(r, g, b, a)
            local general = G()
            general.barOutlineColorR, general.barOutlineColorG, general.barOutlineColorB = r, g, b
            -- The picker's opacity, else the stored one; opaque only when none is stored.
            general.barOutlineColorA = type(a) == "number" and a or general.barOutlineColorA or 1
            general.barOutlineColorMode = nil
            ApplyGlobalOutlineColor()
        end),
    -- The health loss, heal and fill edge style colors, in HEALTH_FX_COLOR_ROWS order.
    fx = {},
}
for i, row in ipairs(HEALTH_FX_COLOR_ROWS) do BAR_COLORS.fx[i] = BarColor(row[6], row[1], row[2], row[3]) end
BAR_COLORS.heal.runtimePreview, BAR_COLORS.purge.runtimePreview = "heal", "purge"
local BAR_RESET = { path = "bar.reset", label = "Reset Bar Colors", domain = "unitColors", action = ResetBarColors }

-- Castbar Colors: the API swatches; the latency zone, border and background (the general key with the page's opacity when the
-- API does not answer); the kick indicator; the player and focus overrides.
local CAST_COLORS = ApiColorRows("castbar", ApplyCastbarColors, {
    { "Interruptible cast color", "GetInterruptibleCastColor", "SetInterruptibleCastColor", 0, 0.9, 0.8, "castbarInterruptible" },
    { "Non-interruptible cast color", "GetNonInterruptibleCastColor", "SetNonInterruptibleCastColor", 1, 0, 0,
        "castbarNonInterruptible" },
    { "Interrupt color (all castbars)", "GetInterruptFeedbackCastColor", "SetInterruptFeedbackCastColor", 1, 1, 0,
        "castbarInterruptFeedback" },
    { "Castbar text color", "GetCastbarTextColor", "SetCastbarTextColor", 1, 1, 1, "castbarFont" },
    { "Cast Target Name Color", "GetCastbarTargetNameColor", "SetCastbarTargetNameColor", 1, 1, 1, "castbarTargetName" },
    { "Unavailable fill color", "GetInterruptUnavailableCastColor", "SetInterruptUnavailableCastColor", 1.0, 0.494117647, 0.137254902,
        "castbarInterruptUnavailable" },
})
-- The castbar text follows the default font color until it is set.
CAST_COLORS.SetCastbarTextColor.default.current = function() return ApiRGB("GetGlobalFontColor", 1, 1, 1) end
CAST_COLORS.SetCastbarTextColor.default.reset = function() ApiCall("ResetCastbarTextColorToGlobal") end
-- Until it is set, a target name takes the class color of the cast's target. A saved white would end that.
CAST_COLORS.SetCastbarTargetNameColor.default.reset = function() ApiCall("ResetCastbarTargetNameColor") end
local function CastGeneralColor(label, getName, setName, prefix, default, alpha)
    local dr, dg, db = default[1], default[2], default[3]
    return ColorRow("general." .. prefix, label, "castbar", SavedDefault("general", prefix, dr, dg, db),
        function() return ApiRGB(getName, dr, dg, db) end,
        function(r, g, b, a)
            local nextAlpha = type(a) == "number" and a or alpha
            local ok = nextAlpha ~= nil and ApiCall(setName, r, g, b, nextAlpha) or ApiCall(setName, r, g, b)
            if not ok then
                SetGeneralRGB(prefix, r, g, b, nextAlpha)
                ApplyCastbarColors()
            end
        end)
end
local CAST_GENERAL_COLORS = {
    CastGeneralColor("Latency zone color", "GetCastbarLatencyColor", "SetCastbarLatencyColor", "castbarLatency", { 1, 0, 0 }, 0.25),
    CastGeneralColor("Castbar border color", "GetCastbarBorderColor", "SetCastbarBorderColor", "castbarBorder", { 0, 0, 0 }, 1),
    CastGeneralColor("Castbar background color", "GetCastbarBackgroundColor", "SetCastbarBackgroundColor", "castbarBg",
        { 0.10, 0.10, 0.10 }, 0.85),
}
local KICK_COLORS = {
    TableColorRow("table.kickReadyColor", "Ready color (kick available)", "castbar", "kickReadyColor", { 0, 1, 0 },
        ApplyCastbarColors),
    TableColorRow("table.kickNotReadyColor", "Not ready color (kick on cooldown)", "castbar", "kickNotReadyColor", { 1, 0, 0 },
        ApplyCastbarColors),
}
local LAST_TICK_COLOR = TableColorRow("table.castbarLastTickColor", "Last channel tick color", "castbar", "castbarLastTickColor",
    { 1, .72, .2 }, ApplyCastbarColors)
local CAST_RESET = { path = "castbar.reset", label = "Reset castbar colors", domain = "castbar", action = ResetCastbarColors }
-- The player override (API first) and the focus override (saved keys): each switch gates its color, the player's mode too.
local function PlayerOverrideSaved() return G().playerCastbarOverrideEnabled == true end
local function PlayerOverrideModeSaved() return G().playerCastbarOverrideMode or "CLASS" end
local function FocusOverrideOn() return G().focusCastbarOverrideEnabled == true end
local function PlayerOverrideOn() return ApiValue("GetPlayerCastbarOverrideEnabled", PlayerOverrideSaved) end
local function PlayerOverrideMode() return ApiValue("GetPlayerCastbarOverrideMode", PlayerOverrideModeSaved) end
local function WritePlayerOverride(record, key, value)
    if not ApiCall("SetPlayerCastbarOverrideEnabled", value) then
        record[key] = value and true or false
        ApplyCastbarColors()
    end
end
local function WritePlayerOverrideMode(record, key, value)
    if not ApiCall("SetPlayerCastbarOverrideMode", value) then
        record[key] = value
        ApplyCastbarColors()
    end
end
local function WriteCastOverride(record, key, value)
    record[key] = MSUF.ProfileFields.SwitchValue(record, key, not not value, false)
    ApplyCastbarColors()
end
local PLAYER_OVERRIDE = { path = "castbar.player_override.enabled", label = "Player override", get = PlayerOverrideOn,
    call = WritePlayerOverride }
local PLAYER_OVERRIDE_MODE = { path = "castbar.player_override.mode", label = "Mode", width = 190,
    values = Parts.ValueTextPairs "CLASS=Class color|CUSTOM=Custom color", get = PlayerOverrideMode, call = WritePlayerOverrideMode,
    enabled = function() return not not PlayerOverrideOn() end }
local function FocusColorSupported() return M.SupportsFrameScope("focus") end
local FOCUS_OVERRIDE = { path = "castbar.focus_override.enabled", label = "Focus override", get = FocusOverrideOn,
    call = WriteCastOverride, enabled = FocusColorSupported }
local function GCDColorOn() return G().gcdBarColorEnabled == true end
local function GCDColorSupported() return M.CastbarGCDBarSupported() end
Parts.GCD_OVERRIDE = { path = "castbar.gcd_override.enabled", label = "Custom GCD color", get = GCDColorOn,
    call = WriteCastOverride, enabled = GCDColorSupported }
Parts.GCD_OVERRIDE_COLOR = TableColorRow("castbar.gcd_override.custom_color", "GCD color", "castbar",
    "gcdBarColor", { .2, .75, 1 }, ApplyCastbarColors)
Parts.GCD_OVERRIDE_COLOR.enabled = function() return GCDColorSupported() and GCDColorOn() end
Parts.GCD_OVERRIDE_COLOR.turnOn = { "Custom GCD color", GCDColorOn }
local PLAYER_OVERRIDE_COLOR = ColorRow("castbar.player_override.custom_color", "Custom color", "castbar",
    SavedDefault("general", "playerCastbarOverride", 0, 0.6, 1),
    function() return ApiRGB("GetPlayerCastbarOverrideColor", 0, 0.6, 1) end,
    function(r, g, b) if not ApiSetRGB("SetPlayerCastbarOverrideColor", r, g, b) then ApplyCastbarColors() end end)
PLAYER_OVERRIDE_COLOR.enabled = function() return not not PlayerOverrideOn() and PlayerOverrideMode() == "CUSTOM" end
PLAYER_OVERRIDE_COLOR.turnOn = { "Player override", PlayerOverrideOn }
PLAYER_OVERRIDE_COLOR.value = { "Mode", "Custom color" }
local FOCUS_OVERRIDE_COLOR = TableColorRow("castbar.focus_override.custom_color", "Focus interruptible cast color", "castbar",
    "focusCastbarOverrideColor", { 0.58, 0.52, 1 }, ApplyCastbarColors)
FOCUS_OVERRIDE_COLOR.enabled = function() return FocusColorSupported() and FocusOverrideOn() end
FOCUS_OVERRIDE_COLOR.turnOn = { "Focus override", FocusOverrideOn }
-- Castbar Text Colors: one castbar's text at a time (CastDetailUnit); the target text exists beside the player's own.
local function CastDetailColor(path, label, suffix)
    local row = ColorRow("castbar.text_color." .. path, label, "castbar", nil, function() return Parts.CastDetailRGB(suffix) end,
        function(r, g, b) Parts.SetCastDetailRGB(suffix, r, g, b) end)
    row.unlabeled = true
    return row
end
local CAST_DETAIL_COLORS = {
    CastDetailColor("spell_name", "Spell text color", "SpellName"),
    CastDetailColor("time", "Cast time color", "Time"),
    CastDetailColor("target_name", "Target text color", "TargetName"),
}
CAST_DETAIL_COLORS[3].enabled = function() return Parts.CastDetailUnit() ~= "player" end
local CAST_DETAIL_RESET = { path = "castbar.text_color.reset", label = "Follow shared color", domain = "castbar",
    action = Parts.ResetCastDetailRGB }

-- Highlight and texture layer colors, as SchemaRows rows: position places the swatch on the page; the editor's row has none.
local function HighlightColorRow(position)
    return { "color", "highlight", SavedDefault("general", "highlightColor", 1, 1, 1), { "Mouseover highlight color" }, position = position,
        path = "highlight.mouseover.color", get = Parts.HighlightRGB, set = Parts.SetHighlightRGB }
end
local TEXTURE_LAYER_SLOTS = { { "texture_layer", "texLayer", "" }, { "texture_layer2", "texLayer2", " 2" },
    { "texture_layer3", "texLayer3", " 3" } }
local TEXTURE_LAYER_PARTS = { { "Color", "Texture layer color", { 1, 1, 1 }, ".color" },
    { "Gradient2", "Texture layer gradient end", { 0, 0, 0 }, ".gradient_color" } }
-- A slot part's path: the editor lists the rows by it without building them.
local function TextureLayerPath(slot, part) return slot[1] .. part[4] end
-- A slot's color and gradient end rows; y places the first on the page, the second sits one row below it.
local function TextureLayerColorRows(slot, y)
    local rows = {}
    for i, part in ipairs(TEXTURE_LAYER_PARTS) do
        local key, default = slot[2] .. part[1], part[3]
        local function Write(r, g, b) M._SetAllTextureLayerRGB(key, r, g, b) end
        -- The first slot keeps the raw locale key; later slots add the translated slot number.
        local label = slot[3] == "" and part[2] or M.Tr(part[2]) .. slot[3]
        -- 7.0's audit text: the page's row names the composite write, the editor's (no y) the generic color reason.
        rows[i] = { "color", key, SavedDefault("general", key, default[1], default[2], default[3]), { label },
            position = y and { 12, y - (i - 1) * 36 }, path = TextureLayerPath(slot, part),
            customSetReason = y and COMPOSITE or nil, set = Write }
    end
    return rows
end

-- Explicit load-time exports for the following responsibility modules.
Parts.ApplyScopedBarGradientColors = ApplyScopedBarGradientColors
-- The page's frame sections and the editor's All frames rows (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) read these rows.
Parts.HEALTH_FX_COLOR_ROWS, Parts.BAR_MODE_CARDS = HEALTH_FX_COLOR_ROWS, BAR_MODE_CARDS
Parts.BAR_MODE, Parts.UNIFIED_COLOR, Parts.GRADIENT_STOPS, Parts.DARK_TONE = BAR_MODE, UNIFIED_COLOR, GRADIENT_STOPS, DARK_TONE
Parts.HEALTH_GRADIENT, Parts.GRADIENT_STRENGTH, Parts.GRADIENT_STOPS_RESET = HEALTH_GRADIENT, GRADIENT_STRENGTH, GRADIENT_STOPS_RESET
Parts.BAR_MODE_SETTING = BAR_MODE_SETTING
Parts.BAR_OVERLAY_COLORS, Parts.POWER_BG_MATCH, Parts.BAR_COLORS, Parts.BAR_RESET =
    BAR_OVERLAY_COLORS, POWER_BG_MATCH, BAR_COLORS, BAR_RESET
Parts.CAST_COLORS, Parts.CAST_GENERAL_COLORS, Parts.KICK_COLORS, Parts.LAST_TICK_COLOR, Parts.CAST_RESET =
    CAST_COLORS, CAST_GENERAL_COLORS, KICK_COLORS, LAST_TICK_COLOR, CAST_RESET
Parts.PLAYER_OVERRIDE, Parts.PLAYER_OVERRIDE_MODE, Parts.FOCUS_OVERRIDE = PLAYER_OVERRIDE, PLAYER_OVERRIDE_MODE, FOCUS_OVERRIDE
Parts.PLAYER_OVERRIDE_COLOR, Parts.FOCUS_OVERRIDE_COLOR = PLAYER_OVERRIDE_COLOR, FOCUS_OVERRIDE_COLOR
Parts.CAST_DETAIL_COLORS, Parts.CAST_DETAIL_RESET = CAST_DETAIL_COLORS, CAST_DETAIL_RESET
Parts.HighlightColorRow, Parts.TEXTURE_LAYER_SLOTS, Parts.TEXTURE_LAYER_PARTS =
    HighlightColorRow, TEXTURE_LAYER_SLOTS, TEXTURE_LAYER_PARTS
Parts.TextureLayerPath, Parts.TextureLayerColorRows = TextureLayerPath, TextureLayerColorRows
-- The context-color registry (Model/MSUF_Menu2_Model_Colors_Context.lua) picks this apply from M.ColorsPage.
CP.ApplyScopedBarGradientColors = ApplyScopedBarGradientColors
