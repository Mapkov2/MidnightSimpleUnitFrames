-- The power bar border of a unit. The detached Player power bar keeps its border in the shared bars table, where Class
-- Resources reads it. The editor's border rows (Specs/MSUF_Menu2_Specs_Health.lua) read and write through the same functions.
local _, MSUF = ...
local M = MSUF.MSUF2
local UP = M.UnitPage
local floor, max, min = math.floor, math.max, math.min
local GetConf, GetBars = UP.GetConf, UP.GetBars

local function RefreshClassPowerDetachedState()
    -- Detached player power is influenced by both unitframe and class-resource controls, so
    -- ask the ClassPower page/runtime to recompute enabled state after relevant edits.
    if type(M.RefreshClassPowerDetachedState) == "function" then M.RefreshClassPowerDetachedState() end
end

local POWER_OPTS = { power = true, preview = true }
local PowerBorder = {}
local function ReadSyncedPlayerPowerOutline(unit)
    if unit ~= "player" or GetConf(unit).powerBarDetached ~= true then return nil end
    local outline = tonumber(GetBars().detachedPowerBarOutline)
    if outline == nil then return nil end
    return max(0, min(8, floor(outline + 0.5)))
end
function PowerBorder.Enabled(unit)
    local outline = ReadSyncedPlayerPowerOutline(unit)
    if outline ~= nil then return outline > 0 end
    local conf = GetConf(unit)
    if conf.powerBarBorderEnabled ~= nil then return conf.powerBarBorderEnabled == true end
    return GetBars().powerBarBorderEnabled == true
end
function PowerBorder.Thickness(unit)
    local outline = ReadSyncedPlayerPowerOutline(unit)
    if outline ~= nil then return outline end
    local conf = GetConf(unit)
    return tonumber(conf.powerBarBorderThickness) or tonumber(GetBars().powerBarBorderThickness or GetBars().powerBarBorderSize) or 1
end
function PowerBorder.SetSynced(unit, outline, reason)
    outline = max(0, min(8, floor((tonumber(outline) or 0) + 0.5)))
    local function Write()
        local conf, bars = GetConf(unit), GetBars()
        local enabled, changed = outline > 0, false
        if conf.powerBarBorderEnabled ~= enabled then conf.powerBarBorderEnabled, changed = enabled, true end
        if enabled and conf.powerBarBorderThickness ~= outline then conf.powerBarBorderThickness, changed = outline, true end
        if bars.detachedPowerBarOutline ~= outline then bars.detachedPowerBarOutline, changed = outline, true end
        if not changed then return false end
        M.RequestUnitDomains(unit, reason, POWER_OPTS)
        RefreshClassPowerDetachedState()
        return true
    end
    if type(M.RunWithHistory) == "function" then
        return M.RunWithHistory("Power bar border", "unit:player:powerBarBorder", Write)
    end
    return Write()
end
UP.PowerBorder = PowerBorder
