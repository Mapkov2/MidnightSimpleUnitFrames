local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 Unit status helpers.
-- Status indicator data and rules the unit editor reads: preview entries, enabled state, reset and text options.
-- Runtime status event handling is owned by MSUF_UF_Elements_Status.lua.
local UP = M.UnitPage or {}
local SupportsPVPFactionBadge = MSUF.UF.Config.Status.SupportsPVPFactionBadge
local SupportsPVPCountdown = MSUF.UF.Config.Status.SupportsPVPCountdown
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
local STATUS_RESET_FIELDS = M.WordList "x y anchor layer size symbol iconStyle customIcon width"
-- Reset selected (the button and its editor row): the indicator's saved placement, look and options go back to the unit's profile
-- defaults. A field the defaults leave out is cleared; clearing the others too would show the runtime's fallbacks, which are other
-- sizes and places than a new profile has.
local function ClearStatusSettings(unit, spec)
    local conf = GetConf(unit)
    local function Reset(key) conf[key] = MSUF.Defaults.Get(unit, key) end
    for _, field in ipairs(STATUS_RESET_FIELDS) do
        if spec[field] then Reset(spec[field]) end
    end
    if spec.inlineName then Reset("raidGroupNameStyle") end
    if spec.value == "level" then
        Reset("levelIndicatorDifficultyColor")
        Reset("levelIndicatorForeverBadge")
    end
    if spec.value == "statusThreat" then
        Reset("threatIndicatorColorCurve")
        Reset("threatIndicatorBackground")
    elseif spec.value == "statusPvp" then
        if SupportsPVPFactionBadge(unit) then Reset("pvpIndicatorShowOpenWorldFaction") end
        if SupportsPVPCountdown(unit) then Reset("pvpIndicatorCountdownEnabled") end
    end
    if spec.colorPrefix then
        for _, channel in ipairs({ "R", "G", "B" }) do Reset(spec.colorPrefix .. "Color" .. channel) end
    end
end
UP.ClearStatusSettings = ClearStatusSettings
-- Native status rows keep their original input metadata and binding lifecycle.
-- The physical family is declared before binding and follows the selected icon.
function UP.ReadStatusSize(unit, spec)
    local fallback = spec.defaultSize
    -- An unset text is drawn at the size of the frame's name, the four state texts two points above it (Config.Status).
    if spec.textIndicator or spec.inlineName then fallback = ReadStatusNumber(unit, "nameFontSize", fallback or 14)
    elseif spec.nameSizeOffset then fallback = ReadStatusNumber(unit, "nameFontSize", 14) + spec.nameSizeOffset end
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

-- The text quick settings of the selected status indicator (its header palette in the editor).
function UP.EditorStatusTextOptions(unit, indicator)
    return {
        title = "Status text settings",
        historyLabel = "Status text color",
        historySource = "menu:unit-status-text-color",
        textSettings = {
            scope = unit,
            unit = unit,
            kind = "status",
            subtitle = "Font style follows this frame's text settings; each indicator can have its own color.",
            colorTitle = "Status text color",
            -- Resolves to the selected indicator's own color, falling back to
            -- the frame font color while that indicator has none.
            -- A difficulty-graded Level Text ignores its own static color, so
            -- the picker lists the five global level bands it is painted with
            -- instead of a color the frame is not currently using.
            colorReferences = function()
                local spec = indicator or CurrentStatusSpec(unit)
                if spec and spec.value == "level" and ReadStatusBool(unit, "levelIndicatorDifficultyColor")
                    and M._levelDifficultyColorReferences then
                    return M._levelDifficultyColorReferences
                end
                if spec and spec.value == "statusThreat" and ReadStatusBool(unit, "threatIndicatorColorCurve")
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
