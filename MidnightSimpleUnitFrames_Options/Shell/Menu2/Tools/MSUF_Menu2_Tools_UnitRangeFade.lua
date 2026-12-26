-- Unit editor tools with UI: the Boss update-rate slider's value display and its once-per-session performance warning.
local _, MSUF = ...
local M = MSUF.MSUF2
local UP = M.UnitPage
local T = M.Theme or {}
local floor = math.floor
local Schema = M.ControlSchema
local function BossUpdateRateValue(value)
    local rate = floor((tonumber(value) or 0) + 0.5)
    if rate <= 0 then return M.Tr("Standard") end
    return M.Format("%d / sec", rate)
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
local function StyleBossUpdateRate(updateRate, unit)
    if updateRate.SetValueBoxWidth then updateRate:SetValueBoxWidth(T.MeasureTabWidth(M.Tr("Standard"), 76)) end
    if updateRate.SetValueFormatter then updateRate:SetValueFormatter(BossUpdateRateValue) end
    if updateRate.SetValueParser then
        updateRate:SetValueParser(function(value)
            local Fold = M.Search.Text.FoldSearchCase
            value = Fold(value):match("^%s*(.-)%s*$")
            if value == "standard" or value == Fold(M.Tr("Standard")) then return 0 end
            return tonumber((value:gsub("%s*/%D*$", "")))
        end)
    end
    local function PaintBossRateValue(value)
        local editBox = updateRate.editBox
        local target = editBox and (editBox.SetTextColor and editBox or editBox.GetFontString and editBox:GetFontString())
        local colors = T.colors
        local color = colors and ((tonumber(value) or 0) > 0 and (colors.warning or colors.accent2) or colors.text)
        if target and color and target.SetTextColor then target:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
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
UP.BossUpdateRate = { Style = StyleBossUpdateRate, Warn = MaybeShowBossUpdateRateWarning }
