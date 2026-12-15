local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema

-- The Opacity part (7.0 page: Pages/MSUF_Menu2_UnitAlpha.lua). Each row is the Schema row that page binds, minus
-- its card position; spec_equivalence (tools/tests/menu_editor_spec_equiv.lua) holds both to the same control.
local ROWS = {
    { key = "fadeInOnShow", path = "transparency.fade_in_on_show", kind = "toggle", labelKey = "Fade in when shown",
        domain = "alpha", reason = "MSUF2_ALPHA_APPEARANCE" },
    { key = "hpBarAlpha", path = "transparency.hpBarAlpha", kind = "slider", labelKey = "Foreground",
        domain = "alpha", reason = "MSUF2_ALPHA_HP" },
    { key = "hpBgAlpha", path = "transparency.hpBgAlpha", kind = "slider", labelKey = "Background",
        domain = "background", reason = "MSUF2_ALPHA_BG" },
    { key = "powerBarAlpha", path = "transparency.powerBarAlpha", kind = "slider", labelKey = "Foreground",
        domain = "powerAlpha", reason = "MSUF2_ALPHA_POWER" },
    { key = "powerBarBgAlpha", path = "transparency.powerBarBgAlpha", kind = "slider", labelKey = "Background",
        domain = "powerAlpha", reason = "MSUF2_ALPHA_POWER_BG" },
    { key = "alphaExcludeTextPortrait", path = "transparency.alpha_exclude_text_portrait", kind = "toggle",
        labelKey = "Keep text and portrait visible", domain = "alpha", reason = "MSUF2_ALPHA_EXCLUDE" },
    { key = "alphaExcludePredictionBars", path = "transparency.alpha_exclude_prediction_bars", kind = "toggle",
        labelKey = "Keep absorbs and prediction visible", domain = "alpha", reason = "MSUF2_ALPHA_EXCLUDE_PREDICTION" },
    { key = "oocFadeEnabled", path = "transparency.ooc_fade_enabled", kind = "toggle", labelKey = "Fade frame out of combat",
        domain = "oocAlpha", reason = "MSUF2_ALPHA_OOC_FADE", dependents = true },
    { key = "oocFadeAlpha", path = "transparency.ooc_fade_alpha", kind = "slider", labelKey = "Out of combat opacity",
        domain = "oocAlpha", reason = "MSUF2_ALPHA_OOC_ALPHA", needs = "oocFadeEnabled" },
}

local function Meta(ctx, def, unit)
    local meta = M.UnitPage.SettingMeta(ctx, def.path, unit, def.key)
    local tab = (def.key == "oocFadeEnabled" or def.key == "oocFadeAlpha") and "ooc" or "combat"
    meta.searchPrepareKind, meta.searchPrepareValue = "unitAlphaTab", tab
    meta.prepareExactSearchTarget = function(_, target)
        return target.prepareKind == "unitAlphaTab" and target.prepareValue == tab
    end
    return meta
end

local function Row(ctx, unit, def, width)
    local UP = M.UnitPage
    local slider = def.kind == "slider"
    local read = slider and UP.ReadNumber or UP.ReadBool
    local function Default() return Schema.Default(unit, def.key) end
    return { slider and "slider" or "flowToggle", def.key, Default(),
        slider and { def.labelKey, 0, 1, 0.01, width } or { def.labelKey },
        meta = Meta(ctx, def, unit), scope = unit, domain = def.domain,
        get = function() return read(unit, def.key, Default()) end,
        write = { unitDomain = def.domain, reason = def.reason } --[[schema setter: UnitAlpha.1]] }
end

for _, def in ipairs(ROWS) do
    local needs = def.needs
    Specs.AddRow(("unit.transparency." .. def.path:match("[^.]+$")):lower(), function(env)
        local decl = { kind = def.kind, row = Row(env.ctx, env.unit, def, env.width), dependents = def.dependents }
        if def.kind == "slider" then decl.beforeBind = M.UsePercentInput end
        if needs then
            local enabled = function(unit) return M.UnitPage.ReadBool(unit, needs, Schema.Default(unit, needs)) end
            decl.enabled = enabled
            decl.reason = M.Widgets.TurnOnReason("Fade frame out of combat", function() return enabled(env.unit) end)
        end
        return decl
    end)
end

-- The Opacity switch itself: the list switch of the part (the row spec serves it; the inspector never lists it).
Specs.AddRow("unit.transparency.enabled", function(env)
    local UP, unit = M.UnitPage, env.unit
    return { kind = "toggle", row = { "flowToggle", "opacityEnabled", true, { "Opacity" },
        scope = unit, domain = "alpha", meta = UP.SettingMeta(env.ctx, "transparency.enabled", unit, "opacityEnabled"),
        get = function() return UP.ReadBool(unit, "opacityEnabled", true) end,
        write = { call = UP.SetBool, args = { "MSUF2_UNIT_OPACITY", { alpha = true, power = true, preview = true } } } } }
end)
