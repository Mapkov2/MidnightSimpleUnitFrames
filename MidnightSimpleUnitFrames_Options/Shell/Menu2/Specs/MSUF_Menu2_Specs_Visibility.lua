local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema

-- The Visibility part: load conditions (7.0 page: Model/MSUF_Menu2_Model_UnitSections_Layout.lua BuildLoadConditions) and
-- Range Fade (Model/MSUF_Menu2_Model_UnitRangeFade.lua). Rows are the Schema rows those pages bind, minus their card
-- position; tools/tests/menu_editor_spec_equiv.lua holds both builds to the same control.

local function LoadCondition(ctx, unit, key, label, tip)
    local UP = M.UnitPage
    return { "toggle", key, false, { label },
        meta = UP.SettingMeta(ctx, "load_condition." .. tostring(key), unit, key), tip = tip,
        scope = unit, domain = "loadCondition", companionWrites = { unit .. ".loadCondActive" },
        get = function() return UP.ReadBool(unit, key, false) end,
        write = { source = function() return UP.GetConf(unit) end, boolean = true, after = function()
            UP.UpdateLoadActive(unit)
            M.RequestUnitDomains(unit, "MSUF2_LOAD_CONDITION", { preview = true })
        end } --[[schema setter: UnitSections.15]] }
end
local function AddLoadCondition(key, label, tip)
    Specs.AddRow(("unit.load_condition." .. key):lower(), function(env)
        return { kind = "toggle", row = LoadCondition(env.ctx, env.unit, key, label, tip) }
    end)
end
-- The conditions are the page's own list (UnitPage owns it, so the rows register on first lookup); the injured
-- rule is its one extra row.
Specs.Late(function()
    for _, condition in ipairs(M.UnitPage.LOAD_CONDITIONS) do AddLoadCondition(condition.key, condition.label) end
    local label = "Show only below 100% health"
    AddLoadCondition("loadCondShowWhenInjured", label, Specs.Tip(label,
        "Show this frame only when its unit is below full health. At full health it is transparent, even in combat or with a target. Replaces the "
            .. "Out of combat, No target, and Out of combat and no target rules; other hide conditions still apply. Edit Mode keeps the frame visible "
            .. "for editing. The transparent frame can still receive mouse clicks.", Specs.TipOpts.right))
end, { rows = { "unit.load_condition" } })

local function RangeRow(ctx, unit, path, key, kind, args, domain, reason)
    local UP = M.UnitPage
    local row = { kind, key, Schema.Default(unit, key), args,
        meta = UP.SettingMeta(ctx, path, unit, key), scope = unit, domain = "range" }
    row.write = { unitDomain = domain, reason = reason } --[[schema setter: UnitRangeFade.1, UnitRangeFade.2, H4.UnitRangeFade.1]]
    return row
end
local function RangeOn(unit) return M.UnitPage.ReadBool(unit, "rangeFadeEnabled", Schema.Default(unit, "rangeFadeEnabled")) end
-- The rows below the switch wait for it and name it.
local function RangeReason(unit) return M.Widgets.TurnOnReason("Enable Range Fade", function() return RangeOn(unit) end) end

Specs.AddRow("unit.range_fade.enabled", function(env)
    local UP = M.UnitPage
    local row = RangeRow(env.ctx, env.unit, "range_fade.enabled", "rangeFadeEnabled", "flowToggle", { "Enable Range Fade" }, "range", "MSUF2_RANGE_FADE")
    row.get = function() return UP.ReadBool(env.unit, row[2], row[3]) end
    return { kind = "toggle", row = row, dependents = true }
end)
Specs.AddRow("unit.range_fade.alpha", function(env)
    local UP = M.UnitPage
    local row = RangeRow(env.ctx, env.unit, "range_fade.alpha", "rangeFadeAlpha", "slider", { "", 0, 1, 0.05, env.width }, "range", "MSUF2_RANGE_FADE_ALPHA")
    row.meta.label = "Out of range"
    row.get = function() return UP.ReadNumber(env.unit, row[2], row[3]) end
    return { kind = "slider", row = row, beforeBind = M.UsePercentInput, enabled = RangeOn, reason = RangeReason(env.unit) }
end)
Specs.AddRow("unit.range_fade.layer_mode", function(env)
    local UP = M.UnitPage
    local row = RangeRow(env.ctx, env.unit, "range_fade.layer_mode", "rangeFadeLayerMode", "segment",
        { "Affects", M.ValueTextList("frame", "Whole", "health", "HP"), env.width }, "range", "MSUF2_RANGE_FADE_LAYER")
    row.get = function() return UP.GetConf(env.unit).rangeFadeLayerMode == "health" and "health" or row[3] end
    row.customSetReason = "Executes the existing composite command, conversion or selection-dependent policy."
    row.write.convert = function(value) return value == "health" and "health" or row[3] end
    return { kind = "segment", row = row, enabled = RangeOn, reason = RangeReason(env.unit) }
end)
-- Boss only: how often its range is checked. The row, the value display and the hover text are the page's own
-- (UnitPage.BossUpdateRate); the row keeps the bound slider, which holds the performance warning back while a drag is on.
Specs.AddRow("unit.range_fade.update_rate", function(env)
    local rate = M.UnitPage.BossUpdateRate
    local row = rate.Row(env.ctx, env.unit, env.width)
    row.tip = rate.Tip
    return { kind = "slider", row = row, enabled = RangeOn, reason = RangeReason(env.unit),
        beforeBind = function(control) rate.Style(control, env.unit) end }
end)
