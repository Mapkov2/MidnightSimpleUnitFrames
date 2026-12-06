local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 Unit status helpers.
-- Status indicator data and rules the unit editor reads: preview entries, enabled state, reset and text options.
-- Runtime status event handling is owned by MSUF_UF_Elements_Status.lua.
local W = M.Widgets
local T = M.Theme
local UP = M.UnitPage or {}
local SupportsPVPFactionBadge = MSUF.UF.Config.Status.SupportsPVPFactionBadge
local SupportsPVPCountdown = MSUF.UF.Config.Status.SupportsPVPCountdown
if not (W and T) then return end
-- Classic clients label each Pet Happiness preview entry (its fourth field).
local IS_CLASSIC_FAMILY = MSUF.Client.Family == "Classic"
local GetConf, GetGeneral, CurrentStatusSpec = UP.GetConf, UP.GetGeneral, UP.CurrentStatusSpec
local ReadStatusBool, ReadStatusNumber = UP.ReadStatusBool, UP.ReadStatusNumber
local STATUS_TEXT_COLOR_REFERENCES = { "status.text.current" }
-- Preview entries per indicator: { icon kind, variant, symbol setting key, hover label }.
local STATUS_PREVIEW_ENTRIES = {
    leader = { { "leader" } },
    assist = { { "assist" } },
    raidmarker = { { "raidMarker", 8 } },
    eliteicon = { { "elite", "ELITE" }, { "elite", "RAREELITE" }, { "elite", "RARE" }, { "elite", "BOSS" } },
    statusCombat = { { "combat", "combat", "combatStateIndicatorSymbol" } },
    statusResting = { { "resting", "resting", "restedStateIndicatorSymbol" } },
    statusIncomingRes = { { "incomingRes", "resurrect", "incomingResIndicatorSymbol" } },
    statusPvp = { { "pvp", "Alliance" }, { "pvp", "Horde" }, { "pvp", "FFA" } },
    -- Unhappy (75% damage), Content (100%) and Happy (125%).
    statusPetHappiness = IS_CLASSIC_FAMILY and {
        { "petHappiness", 1, nil, "Unhappy - 75% damage" },
        { "petHappiness", 2, nil, "Content - 100% damage" },
        { "petHappiness", 3, nil, "Happy - 125% damage" },
    } or { { "petHappiness", 1 }, { "petHappiness", 2 }, { "petHappiness", 3 } },
}
local function StatusPreviewEntries(spec)
    return STATUS_PREVIEW_ENTRIES[spec and spec.value]
end
UP.StatusPreviewEntries = StatusPreviewEntries
-- Clears the selected indicator's saved placement, look and options: the Reset selected button and its editor row.
local function ClearStatusSettings(unit, spec)
    local conf = GetConf(unit)
    if spec.inlineName then
        conf[spec.x], conf[spec.y], conf[spec.anchor], conf[spec.layer] = nil, nil, nil, nil
        conf[spec.size], conf.raidGroupNameStyle = nil, nil
    else
        conf[spec.x], conf[spec.y], conf[spec.anchor], conf[spec.size], conf[spec.layer] = nil, nil, nil, nil, nil
        if spec.symbol then conf[spec.symbol] = nil end
        if spec.iconStyle then conf[spec.iconStyle] = nil end
        if spec.customIcon then conf[spec.customIcon] = nil end
        if spec.width then conf[spec.width] = nil end
    end
    if spec.value == "level" then
        conf.levelIndicatorDifficultyColor = nil
        conf.levelIndicatorForeverBadge = nil
    end
    if spec.value == "statusThreat" then
        conf.threatIndicatorColorCurve, conf.threatIndicatorBackground = nil, nil
    elseif spec.value == "statusPvp" then
        if SupportsPVPFactionBadge(unit) then conf.pvpIndicatorShowOpenWorldFaction = nil end
        if SupportsPVPCountdown(unit) then conf.pvpIndicatorCountdownEnabled = nil end
    end
    if spec.colorPrefix then
        conf[spec.colorPrefix .. "ColorR"] = nil
        conf[spec.colorPrefix .. "ColorG"] = nil
        conf[spec.colorPrefix .. "ColorB"] = nil
    end
end
UP.ClearStatusSettings = ClearStatusSettings
-- Native status rows keep their original input metadata and binding lifecycle.
-- The physical family is declared before binding and follows the selected icon.
function UP.ReadStatusSize(unit, spec)
    local fallback = spec.defaultSize
    if spec.textIndicator or spec.inlineName then fallback = ReadStatusNumber(unit, "nameFontSize", fallback or 14) end
    return ReadStatusNumber(unit, spec.size, fallback, spec.legacySize)
end

function UP.StatusEnabled(unit, spec)
    if not spec then return false end
    local conf = GetConf(unit)
    local g = GetGeneral()
    local value = conf and conf[spec.show]
    if value == nil then value = g and g[spec.show] end
    if value ~= nil then return value and true or false end
    if spec.legacyShow and spec.legacyState then
        local master = ReadStatusBool(unit, spec.legacyShow, true)
        local states = g and type(g.statusIndicators) == "table" and g.statusIndicators or nil
        local state = states and states[spec.legacyState]
        if state == nil then state = spec.defaultShow end
        return master and state and true or false
    end
    return spec.defaultShow and true or false
end

-- Level Text and Threat % color by a curve unless the frame carries its own color (the compile default in MSUF_UF_Config).
local function ColorCurveEnabled(unit, key, colorKey)
    local conf, g = GetConf(unit), GetGeneral()
    local custom = conf and conf[colorKey]
    if custom == nil then custom = g and g[colorKey] end
    return ReadStatusBool(unit, key, custom == nil)
end

-- The text quick settings of the selected status indicator (its header palette in the editor).
function UP.EditorStatusTextOptions(unit, indicator)
    return {
        title = "Selected Status Text Settings",
        historyLabel = "Status text color",
        historySource = "menu:unit-status-text-color",
        textSettings = {
            scope = unit,
            unit = unit,
            kind = "status",
            subtitle = "Font style follows the Fonts menu for this frame; the color can be set per indicator.",
            colorTitle = "Status text color",
            -- Resolves to the selected indicator's own color, falling back to
            -- the frame font color while that indicator has none.
            -- A difficulty-graded Level Text ignores its own static color, so
            -- the picker lists the five global level bands it is painted with
            -- instead of a color the frame is not currently using.
            colorReferences = function()
                local spec = indicator or CurrentStatusSpec(unit)
                if spec and spec.value == "level" and ColorCurveEnabled(unit, "levelIndicatorDifficultyColor", "levelIndicatorColorR")
                    and M._levelDifficultyColorReferences then
                    return M._levelDifficultyColorReferences
                end
                if spec and spec.value == "statusThreat" and ColorCurveEnabled(unit, "threatIndicatorColorCurve", "threatIndicatorColorR")
                    and M._threatCurveColorReferences and #M._threatCurveColorReferences > 0 then
                    return M._threatCurveColorReferences
                end
                return STATUS_TEXT_COLOR_REFERENCES
            end,
            maxColorTargets = 5,
            colorContext = function()
                local spec = indicator or CurrentStatusSpec(unit)
                return {
                    unit = unit,
                    colorPrefix = spec and spec.colorPrefix or nil,
                    colorLabel = spec and spec.text or nil,
                }
            end,
            capabilities = { baseline = false },
        },
    }
end

local VIRTUAL_INDICATORS = {
    { "statusPetHappiness", "status.indicator.pet_happiness" },
    { "statusPetXP", "status.indicator.pet_xp", { "pet xp", "pet experience", "pet experience bar" } },
    { "statusThreat", "status.indicator.threat", { "threat", "threat percent", "aggro", "aggro percent" } },
}
function UP.StatusIndicatorPath(value)
    for _, item in ipairs(VIRTUAL_INDICATORS) do
        if item[1] == value then return item[2], item end
    end
    return "status.indicator." .. value:lower()
end
