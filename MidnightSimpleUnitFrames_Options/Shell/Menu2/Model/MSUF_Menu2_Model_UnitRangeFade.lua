local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local UP = M.UnitPage or {}
local SettingMeta = UP.SettingMeta
local Schema = M.ControlSchema
-- The Boss update-rate slider: its row and its hover text here, its value display and performance warning in
-- Tools/MSUF_Menu2_Tools_UnitRangeFade.lua. The editor's row spec (Specs/MSUF_Menu2_Specs_Visibility.lua) uses all
-- three; the row keeps the bound control, which holds the warning back while a drag is on (the mouse-up hook shows it).
local BOSS_UPDATE_RATE_TIP = { "Boss range update rate",
    "Standard keeps the adaptive 0.75 / 2 second checks. Higher values continuously check visible Boss Frames at the selected rate; 20 " ..
        "per second is a 50 ms interval.", { hook = true, owner = "ANCHOR_RIGHT" } }
local function BossUpdateRateRow(ctx, unit, width)
    local updateRate
    local rateRow = { "slider", "rangeFadeUpdateRate", Schema.Default(unit, "rangeFadeUpdateRate"), { "Updates per second", 0, 20, 1, width },
        meta = SettingMeta(ctx, "range_fade.update_rate", unit, "rangeFadeUpdateRate"), scope = unit, domain = "range" }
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
    return rateRow
end
UP.BossUpdateRate = { Row = BossUpdateRateRow, Tip = BOSS_UPDATE_RATE_TIP }
