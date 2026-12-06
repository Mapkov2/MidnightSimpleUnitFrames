local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local UP = M.UnitPage or {}
local T = M.Theme or {}
local floor = math.floor
local SettingMeta = UP.SettingMeta
local Schema = M.ControlSchema
local function BossUpdateRateValue(value)
    local rate = floor((tonumber(value) or 0) + 0.5)
    if rate <= 0 then return "Standard" end
    return tostring(rate) .. " / sec"
end
local BOSS_UPDATE_RATE_WARNING = "MSUF2_BOSS_RANGE_UPDATE_RATE_WARNING"
local function MaybeShowBossUpdateRateWarning(rate)
    rate = floor((tonumber(rate) or 0) + 0.5)
    if rate <= 0 then return false end
    local session = tonumber(M._msuf2MenuSessionSerial) or 0
    if M._msuf2BossUpdateRateWarningSession == session then return false end
    M._msuf2BossUpdateRateWarningSession = session
    -- One Okay button: a menu-owned prompt (M.ShowPrompt); Escape closes it.
    M.ShowPrompt(BOSS_UPDATE_RATE_WARNING, {
        text = M.Tr("Performance warning\n\nCustom Boss update rates replace the adaptive default with continuous range checks for every visible " ..
            "Boss Frame. Higher values can increase CPU use during encounters.\n\nStandard keeps the performance-friendly adaptive rate."),
        accept = OKAY or M.Tr("Okay"), single = true, showAlert = true,
    })
    return true
end
-- The Boss update-rate slider: its row, its value display and its hover text. The editor's row spec
-- (Specs/MSUF_Menu2_Specs_Visibility.lua) uses the same three; the row keeps the bound control, which holds the
-- warning back while a drag is on (the mouse-up hook shows it).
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
            else MaybeShowBossUpdateRateWarning(rate) end
        end
    } --[[schema setter: H4.UnitRangeFade.2]]
    return rateRow
end
local function StyleBossUpdateRate(updateRate, unit)
    if updateRate.SetValueBoxWidth then updateRate:SetValueBoxWidth(76) end
    if updateRate.SetValueFormatter then updateRate:SetValueFormatter(BossUpdateRateValue) end
    if updateRate.SetValueParser then
        updateRate:SetValueParser(function(value)
            if tostring(value or ""):lower():find("standard", 1, true) then return 0 end
            return tonumber(value) or 0
        end)
    end
    local function PaintBossRateValue(value)
        local editBox = updateRate.editBox
        local text = editBox and editBox.GetFontString and editBox:GetFontString()
        local colors = T.colors
        local color = colors and ((tonumber(value) or 0) > 0 and (colors.warning or colors.accent2) or colors.text)
        if text and color and text.SetTextColor then text:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
    end
    if updateRate.HookScript then
        updateRate:HookScript("OnMouseUp", function(self)
            local pending = self._msuf2BossRateWarningPending
            self._msuf2BossRateWarningPending = nil
            if pending then MaybeShowBossUpdateRateWarning(pending) end
        end)
        updateRate:HookScript("OnValueChanged", function(_, value) PaintBossRateValue(value) end)
    end
    PaintBossRateValue(UP.ReadNumber(unit, "rangeFadeUpdateRate", Schema.Default(unit, "rangeFadeUpdateRate")))
end
UP.BossUpdateRate = { Row = BossUpdateRateRow, Style = StyleBossUpdateRate, Tip = BOSS_UPDATE_RATE_TIP }
