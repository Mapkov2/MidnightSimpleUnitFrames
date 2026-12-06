local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 Unit status section.
-- Builds per-unit status icon, status text, level/raid-marker, and raid-group-name controls.
-- Runtime status event handling is owned by MSUF_UF_Elements_Status.lua.
local W = M.Widgets
local T = M.Theme
local Schema = M.ControlSchema
local UP = M.UnitPage or {}
local SupportsPVPFactionBadge = MSUF.UF.Config.Status.SupportsPVPFactionBadge
local SupportsPVPCountdown = MSUF.UF.Config.Status.SupportsPVPCountdown
if not (W and T) then return end
local RestingFlipbook = MSUF.UFRestingFlipbook or {}
local StopRestingFlipbook = RestingFlipbook.Stop
local min = math.min
-- Classic clients name each Pet Happiness preview icon in a tooltip and skip
-- preview atlases their client does not ship (BuildPreviewCard).
local IS_CLASSIC_FAMILY = MSUF.Client.Family == "Classic"
local STATUS_ANCHORS, DEFAULT_SYMBOLS, StatusIconPackValues, GetConf = UP.STATUS_ANCHORS, UP.DEFAULT_SYMBOLS, UP.StatusIconPackValues, UP.GetConf
local GetGeneral, UnitTopLabel, ReadBool, SetBool, SetNumber = UP.GetGeneral, UP.UnitTopLabel, UP.ReadBool, UP.SetBool, UP.SetNumber
local SetString, ReadGeneralBool, SetGeneralBool, ClampStatusLayer = UP.SetString, UP.ReadGeneralBool, UP.SetGeneralBool, UP.ClampStatusLayer
local StatusValues, FindStatusSpec, CurrentStatusSpec, ReadStatusBool = UP.StatusValues, UP.FindStatusSpec, UP.CurrentStatusSpec, UP.ReadStatusBool
local ReadStatusNumber, ReadStatusString, RefreshStatusRuntime = UP.ReadStatusNumber, UP.ReadStatusString, UP.RefreshStatusRuntime
DEFAULT_SYMBOLS = DEFAULT_SYMBOLS or {}
StatusIconPackValues = StatusIconPackValues or function() return {} end
local STATUS_TEXT_COLOR_REFERENCES = { "status.text.current" }
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_UnitStatusSection.lua"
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
-- The section is assembled by StatusSection.Build from one stage per card or
-- helper group. Stages share one per-build `state` table and run in the order
-- the controls used to be created inline; RefreshStatusSectionState is a
-- RefreshProxy so callbacks bound in earlier stages reach the body wired last.
local StatusSection = {}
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
function StatusSection.PrepareIconResolvers(state, unit)
    -- The runtime owns the output; this page supplies only the selected scalar settings.
    local supports = MSUF.Require("MSUF_StatusIconPackSupports", FILE)
    local runtime = MSUF.UFStatusRuntime
    local sampleConfig, sampleStatus = {}, {}
    local function CurrentStatusSymbolValues()
        local spec = CurrentStatusSpec(unit)
        return (spec and spec.symbols) or DEFAULT_SYMBOLS
    end
    local function IconPackValuesForCurrentStatus()
        local values = StatusIconPackValues()
        local spec = CurrentStatusSpec(unit)
        local entries = StatusPreviewEntries(spec)
        if type(entries) ~= "table" then return values end
        local out = {}
        local useMidnight = ReadGeneralBool("statusIconsUseMidnightStyle", false)
        for i = 1, #values do
            local item = values[i]
            local value = item and (item.value or item.key)
            local keep = value == "DEFAULT"
            for j = 1, #entries do
                local entry = entries[j]
                if supports(value, entry[1], entry[2], useMidnight) then
                    keep = true
                    break
                end
            end
            if keep then out[#out + 1] = item end
        end
        return out
    end
    local function IconAssetValuesForCurrentStatus()
        return UP.StatusIconAssetValues(StatusPreviewEntries(CurrentStatusSpec(unit)))
    end
    local function PaintPreviewStatusIcon(tex, spec, entry)
        if not entry then return false end
        runtime.ResolveUnitIconSampleConfig(sampleConfig, sampleStatus, GetConf(unit), GetGeneral(), entry[1])
        return runtime.PaintIconSample(tex, sampleConfig, sampleStatus, entry[1], entry[2])
    end
    state.CurrentStatusSymbolValues, state.IconPackValuesForCurrentStatus = CurrentStatusSymbolValues, IconPackValuesForCurrentStatus
    state.IconAssetValuesForCurrentStatus, state.PaintPreviewStatusIcon = IconAssetValuesForCurrentStatus, PaintPreviewStatusIcon
end
function StatusSection.BuildPreviewCard(state, unit)
    local previewCard, previewControlW, BindStatusTestToggle = state.previewCard, state.previewControlW, state.BindStatusTestToggle
    local StatusPreviewButton, PaintPreviewStatusIcon = state.StatusPreviewButton, state.PaintPreviewStatusIcon
    local test = BindStatusTestToggle(previewCard, "Test mode", 16, -120, previewControlW, "MSUF2_STATUS_TEST", "Status indicator test mode", {
        "test mode", "preview level", "test level", "status preview",
    })
    local current = StatusPreviewButton(previewCard, "Preview current", 16, -54, min(142, previewControlW), "current", "Preview current status indicator", {
        "preview current", "current indicator", "preview level",
    }, "status.preview.basic.current")
    local all = StatusPreviewButton(previewCard, "Show all", min(166, previewControlW - 112), -54, min(112, previewControlW), "all",
        "Show all status indicators", {
        "show all", "all indicators", "preview all", "all status icons",
    }, "status.preview.basic.all")
    local iconPreviewLabel = Schema.Build(state.ctx, previewCard, {{ "font", "status.icon_preview_label", nil,
        { "GameFontNormalSmall", "Icon preview", T.colors.accent }, anchor = { "TOPLEFT", previewCard, "TOPLEFT", 16, -146 },
        scope = unit, beforeBind = function(label)
            W._Shared.SetSearchText(label, "Icon preview")
            W.RegisterSearchObject(label, "Icon preview", "text")
            label:SetWidth(previewControlW)
            label:SetJustifyH("LEFT")
        end }})["status.icon_preview_label"]
    local iconPreviewStrip, iconPreviewTextures = UP.CreateStatusIconStrip(previewCard, -158, previewControlW)
    Schema.Custom(iconPreviewStrip, { id = "status.icon_preview_strip", kind = "statusPreview", scope = unit,
        applyDomain = "preview", owner = iconPreviewStrip })
    for i = 1, #iconPreviewTextures do
        local holder = iconPreviewTextures[i]
        if IS_CLASSIC_FAMILY then
            holder:EnableMouse(true)
            holder:SetScript("OnEnter", function(self)
                if not (self._msufStatusPreviewLabel and GameTooltip) then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(self._msufStatusPreviewLabel, 1, 1, 1)
                GameTooltip:Show()
            end)
            holder:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
    end
    local function StopIconPreviewAnimations(resetAtlas)
        if not StopRestingFlipbook then return end
        resetAtlas = resetAtlas == true
        for i = 1, #iconPreviewTextures do StopRestingFlipbook(iconPreviewTextures[i].tex, resetAtlas) end
    end
    iconPreviewStrip:SetScript("OnHide", StopIconPreviewAnimations)
    local function RefreshIconPreviewStrip(spec, enabled)
        local entries = StatusPreviewEntries(spec)
        iconPreviewLabel:SetShown(entries and true or false)
        iconPreviewStrip:SetShown(entries and true or false)
        StopIconPreviewAnimations(true)
        if not entries then return end
        iconPreviewStrip:SetAlpha(enabled and 1 or 0.46)
        for i = 1, #iconPreviewTextures do
            local holder = iconPreviewTextures[i]
            if IS_CLASSIC_FAMILY then holder._msufStatusPreviewLabel = entries[i] and entries[i][4] or nil end
            if PaintPreviewStatusIcon(holder.tex, spec, entries[i]) then
                holder.tex:SetVertexColor(1, 1, 1, 1)
                holder:Show()
            else
                holder:Hide()
            end
        end
    end
    state.test, state.current, state.all, state.iconPreviewLabel, state.RefreshIconPreviewStrip =
        test, current, all, iconPreviewLabel, RefreshIconPreviewStrip
end
