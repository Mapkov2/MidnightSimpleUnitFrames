-- The unit frame gates and the frame size summary the unit editor reads: whether a frame is on, the hover reason of
-- the controls a turned-off frame locks, and its width x height line.
local _, MSUF = ...
local M = MSUF.MSUF2
local UP = M.UnitPage
local ReadBool, UnitTopLabel = UP.ReadBool, UP.UnitTopLabel

local function UnitFrameEnabled(unit)
    return ReadBool(unit, "enabled", true)
        and (unit ~= "focustarget" or ReadBool("focus", "enabled", true))
end
UP.FrameEnabled = UnitFrameEnabled
-- Hover reason for every control a turned-off frame locks (the notice wording).
function UP.FrameDisabledReason(unit)
    if unit == "focustarget" and not ReadBool("focus", "enabled", true) then
        return M.Tr("Focus Target follows the Focus frame. Enable Focus to show it.")
    end
    return M.Format("%s frame is disabled and will not appear.", UnitTopLabel(unit))
        .. "\n" .. M.Format("Turn on \"%s\" to change this.", M.Tr("Enable"))
end
local function SectionNumber(value, fallback)
    return tostring(math.floor((tonumber(value) or fallback or 0) + 0.5))
end
function UP.FrameSizeSummary(c)
    return SectionNumber(c.width, 220) .. " x " .. SectionNumber(c.height, 40) .. " px"
end
