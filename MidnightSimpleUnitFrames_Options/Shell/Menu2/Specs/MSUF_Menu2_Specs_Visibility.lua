local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema

-- The Visibility part: load conditions and Range Fade. Rows are the Schema rows the 7.0 page bound, minus their card
-- position; tools/tests/menu_editor_spec_equiv.lua holds each to its control.

local function LoadCondition(ctx, unit, key, label, tip, read)
    local UP = M.UnitPage
    return { "toggle", key, false, { label },
        meta = UP.SettingMeta(ctx, "load_condition." .. tostring(key), unit, key), tip = tip,
        scope = unit, domain = "loadCondition", companionWrites = { unit .. ".loadCondActive" },
        get = read,
        write = { source = function() return UP.GetConf(unit) end, boolean = true, after = function()
            UP.UpdateLoadActive(unit)
            M.RequestUnitDomains(unit, "MSUF2_LOAD_CONDITION", { preview = true })
        end } --[[schema setter: UnitSections.15]] }
end
local function AddLoadCondition(key, label, tip)
    Specs.AddRow(("unit.load_condition." .. key):lower(), function(env)
        local unit = env.unit
        local function Read() return M.UnitPage.ReadBool(unit, key, false) end
        if env.summary then return { kind = "toggle", reader = Read } end
        return { kind = "toggle", condition = true, row = LoadCondition(env.ctx, unit, key, label, tip, Read) }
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
    return { kind = "toggle", condition = true, row = row, dependents = true }
end)
Specs.AddRow("unit.range_fade.alpha", function(env)
    local UP = M.UnitPage
    local row = RangeRow(env.ctx, env.unit, "range_fade.alpha", "rangeFadeAlpha", "slider",
        { "Out of range", 0, 1, 0.05, env.width }, "range", "MSUF2_RANGE_FADE_ALPHA")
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
-- Boss only: how often its range is checked. The value display and the once-per-session performance warning are
-- Tools/MSUF_Menu2_Tools_UnitRangeFade.lua (UnitPage.BossUpdateRate); the row keeps the bound slider, which holds the
-- performance warning back while a drag is on (the mouse-up hook shows it).
Specs.AddRow("unit.range_fade.update_rate", function(env)
    local UP, unit, updateRate = M.UnitPage, env.unit, nil
    local rateRow = { "slider", "rangeFadeUpdateRate", Schema.Default(unit, "rangeFadeUpdateRate"), { "Updates per second", 0, 20, 1, env.width },
        meta = UP.SettingMeta(env.ctx, "range_fade.update_rate", unit, "rangeFadeUpdateRate"), scope = unit, domain = "range",
        tip = Specs.Tip("Updates per second", "0 = Standard: a check every 0.75 to 2 seconds. Higher values check the visible boss "
            .. "frames that many times per second and cost more CPU.", Specs.TipOpts.right) }
    rateRow.meta.step, rateRow.meta.roundStep = 1, true
    rateRow.get = function() return UP.ReadNumber(unit, rateRow[2], rateRow[3]) end
    rateRow.beforeBind = function(control) updateRate = control end
    rateRow.customSetReason = "Executes the existing composite command, conversion or selection-dependent policy."
    rateRow.write = {
        unitDomain = "range", reason = "MSUF2_BOSS_RANGE_UPDATE_RATE",
        numberDefault = 0, round = true, clamp = true, after = function(rate)
            if updateRate and updateRate._msuf2SliderActive then
                updateRate._msuf2BossRateWarningPending = rate > 0 and rate or nil
            else UP.BossUpdateRate.Warn(rate) end
        end
    } --[[schema setter: H4.UnitRangeFade.2]]
    return { kind = "slider", row = rateRow, enabled = RangeOn, reason = RangeReason(unit),
        beforeBind = function(control) rateRow.beforeBind(control) UP.BossUpdateRate.Style(control, unit) end }
end)
