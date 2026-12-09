local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_UnitDispel.lua"

local UP = M.UnitPage or {}
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil
local GetConf = UP.GetConf
local GetGeneral = UP.GetGeneral

local SUPPORTED_UNITS = { player = true, target = true, focus = true, boss = true, arena = true }
local UNIT_APPLY_OPTS = { history = false, preview = true, auras = true, notify = false }

-- Read once: the apply request below runs for every slider step.
local ApplyService = MSUF.Require("MSUF_Menu2_ApplyService", FILE)

local function ReadValue(unit, key, defaultValue)
    local conf = GetConf and GetConf(unit)
    local value = conf and conf[key]
    if value == nil then
        local general = GetGeneral and GetGeneral()
        value = general and general[key]
    end
    if value == nil then return defaultValue end
    return value
end

local function StoreValue(unit, key, value)
    local owner = GetConf and GetConf(unit)
    if not owner or owner[key] == value then return false end
    owner[key] = value
    return true
end

local function RequestRuntime(unit, reason)
    reason = reason or "MSUF2_UF_DISPEL"
    if type(M.RequestUnitDomains) == "function" then
        return M.RequestUnitDomains(unit, reason, UNIT_APPLY_OPTS)
    end
    return ApplyService.RequestUnitDomains(unit, reason, UNIT_APPLY_OPTS)
end

local function SymbolOffset(value)
    value = tonumber(value) or 0
    value = value >= 0 and floor(value + 0.5) or ceil(value - 0.5)
    return min(128, max(-128, value))
end

function UP.ReadDispelSymbolOffsets(unit)
    if not SUPPORTED_UNITS[unit] then return nil end
    return SymbolOffset(ReadValue(unit, "unitDispelSymbolX", 0)),
        SymbolOffset(ReadValue(unit, "unitDispelSymbolY", 0)),
        "unitDispelSymbolX", "unitDispelSymbolY"
end

function UP.WriteDispelSymbolOffsets(unit, x, y, reason, applyRuntime)
    if not SUPPORTED_UNITS[unit] then return false end
    local changed = StoreValue(unit, "unitDispelSymbolX", SymbolOffset(x))
    changed = StoreValue(unit, "unitDispelSymbolY", SymbolOffset(y)) or changed
    if changed and applyRuntime ~= false then RequestRuntime(unit, reason) end
    return true
end

function UP.ApplyDispelSymbolOffsets(unit, reason)
    if not SUPPORTED_UNITS[unit] then return false end
    return RequestRuntime(unit, reason)
end

local function UnitAuraEnabled(unit)
    local a3 = MSUF and MSUF.MSUF_Auras3
    local model = a3 and a3.MenuModel
    if not (model and type(model.UnitEnabled) == "function") then return true end
    return model.UnitEnabled(unit) == true
end

local function SetDispelMasterValue(unit, key, enabled, reason)
    enabled = enabled and true or false
    local changed = StoreValue(unit, key, enabled)
    local sensorChanged = false
    if enabled and not UnitAuraEnabled(unit) then
        local a3 = MSUF and MSUF.MSUF_Auras3
        local model = a3 and a3.MenuModel
        if model and type(model.SetUnitEnabled) == "function" then
            model.SetUnitEnabled(unit, true)
            sensorChanged = true
            if type(M.ShowStatusFeedback) == "function" then
                M.ShowStatusFeedback("Aura sensor enabled for Dispel. Buff and Debuff icon caps may stay at 0.", "info", 3.0)
            end
        end
    end
    if changed or sensorChanged then RequestRuntime(unit, reason) end
    return changed or sensorChanged
end
-- The two master switches of the unit editor's spec rows (Specs/MSUF_Menu2_Specs_Dispel.lua).
UP.SetDispelMasterValue = SetDispelMasterValue

