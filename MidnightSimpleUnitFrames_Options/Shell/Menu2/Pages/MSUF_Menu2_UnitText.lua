local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local UP = M.UnitPage or {}
local GetGeneral, UnitTopLabel, ReadBool, SetBool, ReadNumber = UP.GetGeneral, UP.UnitTopLabel, UP.ReadBool, UP.SetBool, UP.ReadNumber
-- The slots of each value text: the saved text, its percent-sign switch and their apply reasons. The unit editor rows read them too.
local VALUE_TEXT_SLOTS = {
    hp = {
        left = { key = "textLeft", default = "NONE", reason = "MSUF2_HP_LEFT", hidePercentKey = "hpTextLeftHidePercentSymbol",
            hidePercentReason = "MSUF2_HP_LEFT_HIDE_PERCENT_SYMBOL", absorbIconKey = "hpTextLeftAbsorbIcon" },
        center = { key = "textCenter", default = "NONE", reason = "MSUF2_HP_CENTER", hidePercentKey = "hpTextCenterHidePercentSymbol",
            hidePercentReason = "MSUF2_HP_CENTER_HIDE_PERCENT_SYMBOL", absorbIconKey = "hpTextCenterAbsorbIcon" },
        right = { key = "textRight", default = "CURPERCENT", reason = "MSUF2_HP_RIGHT", hidePercentKey = "hpTextRightHidePercentSymbol",
            hidePercentReason = "MSUF2_HP_RIGHT_HIDE_PERCENT_SYMBOL", absorbIconKey = "hpTextRightAbsorbIcon" },
    },
    power = {
        left = { key = "powerTextLeft", default = "NONE", reason = "MSUF2_POWER_TEXT_LEFT", hidePercentKey = "powerTextLeftHidePercentSymbol",
            hidePercentReason = "MSUF2_POWER_TEXT_LEFT_HIDE_PERCENT_SYMBOL" },
        center = { key = "powerTextCenter", default = "NONE", reason = "MSUF2_POWER_TEXT_CENTER", hidePercentKey = "powerTextCenterHidePercentSymbol",
            hidePercentReason = "MSUF2_POWER_TEXT_CENTER_HIDE_PERCENT_SYMBOL" },
        right = { key = "powerTextRight", default = "CURPERCENT", reason = "MSUF2_POWER_TEXT_RIGHT", hidePercentKey = "powerTextRightHidePercentSymbol",
            hidePercentReason = "MSUF2_POWER_TEXT_RIGHT_HIDE_PERCENT_SYMBOL" },
    },
}
UP.VALUE_TEXT_SLOTS = VALUE_TEXT_SLOTS
function UP.PowerTextDefault(unit)
    return ReadBool(unit, "showPower", unit ~= "pet" and unit ~= "targettarget" and unit ~= "focustarget" and unit ~= "pettarget")
end
