-- Colors model: Text responsibility. The font text color modes, the status text, level and threat color rows and
-- the portrait and font resets the Colors page's Text sections and the editor's All frames rows share.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AdvancedColorsParts
local ApiCall = Parts.ApiCall
local ApiRGB = Parts.ApiRGB
local ApplyColors = Parts.ApplyColors
local ApplyPortraitColors = Parts.ApplyPortraitColors
local CP = Parts.CP
local ClassColorRGB = Parts.ClassColorRGB
local ClearRGB = Parts.ClearRGB
local CurrentApplyService = Parts.CurrentApplyService
local G = Parts.G
local ReadNameColor = Parts.ReadNameColor
local RequestGeneral = Parts.RequestGeneral
local SetAllPortraitRGB = Parts.SetAllPortraitRGB
local ValueTextPairs = Parts.ValueTextPairs

local function ResetPortraitColors()
    SetAllPortraitRGB("portraitBorderColor", 1, 1, 1)
    SetAllPortraitRGB("portraitBgColor", 0.05, 0.05, 0.05)
    G().portraitBorderColorA = 1
    G().portraitBgColorA = 0.85
    ApplyPortraitColors("PORTRAIT_COLOR_RESET")
end
-- Text-color MODES mirrored from Fonts > Text Colors, pinned to the SHARED
-- font scope so edits here are deterministic no matter which scope the Fonts
-- page currently targets. Same storage keys, same apply route - one source of
-- truth; per-frame and group overrides stay on the Fonts page.
local function FontColorSwatch()
    local r, g, b = M._ContextConfiguredGlobalFontRGB()
    return { r, g, b }
end
local function PlayerClassSwatch()
    local classToken
    if type(UnitClass) == "function" then
        local _, token = UnitClass("player")
        classToken = token
    end
    local r, g, b = ClassColorRGB(classToken or "WARRIOR")
    return { r, g, b }
end
-- Frame and indicator choices for the canonical status text color surface. The
-- indicator value IS the DB key prefix, which keeps this list and the engine's
-- PrefixedStatusDef naming in one piece. Parked on M: the context-color registry
-- and the Status Text Colors section read it.
M._levelDifficultyColor = {
    -- key prefix, label, default RGB, semantic path. Order and defaults mirror
    -- Shared.LEVEL_DIFFICULTY_TIERS in MSUF_UF_Shared.lua.
    { "levelColorImpossible", "Far above / ??", 1.00, 0.10, 0.10, "level_difficulty.impossible" },
    { "levelColorVeryDifficult", "Above your level", 1.00, 0.50, 0.25, "level_difficulty.very_difficult" },
    { "levelColorStandard", "Your level", 1.00, 1.00, 1.00, "level_difficulty.standard" },
    { "levelColorEasy", "Below your level", 0.25, 0.75, 0.25, "level_difficulty.easy" },
    { "levelColorTrivial", "Trivial", 0.50, 0.50, 0.50, "level_difficulty.trivial" },
}
-- Threat % color curve, low to high threat, in the same row shape. Keys and
-- defaults mirror CURVE_STOPS in Game/Shared/UnitFrames/MSUF_UF_ThreatText.lua
-- (threat_text_smoke.lua pins both). Only the clients offering the text list it.
if MSUF.Client.SupportsThreatText == true then
    M._threatCurveColor = {
        { "threatColorLow", "Low threat", 0.30, 0.85, 0.30, "threat.curve.low" },
        { "threatColorMid", "Medium threat", 1.00, 0.82, 0.10, "threat.curve.mid" },
        { "threatColorHigh", "High threat", 1.00, 0.60, 0.60, "threat.curve.high" },
    }
end
M._statusTextColor = {
    units = M.FilterSupportedUnitValues(ValueTextPairs("player=Player|target=Target|focus=Focus|"
        .. "targettarget=Target of Target|focustarget=Focus Target|pet=Pet|pettarget=Pet Target|boss=Boss Frames|arena=Arena Frames")),
    indicators = ValueTextPairs("levelIndicator=Level Text|raceIndicator=Race Text|classTextIndicator=Class Text|raidGroupName=Raid Group|"
        .. "statusText=Dead / Offline Text|statusGhostText=Ghost Text|statusAFKText=AFK Text|statusDNDText=DND Text"),
    unitKeys = {},
    prefixKeys = {},
}
-- The threat text's own color, used while it does not follow the threat colors.
if M._threatCurveColor then
    local indicators = M._statusTextColor.indicators
    indicators[#indicators + 1] = { value = "threatIndicator", text = "Threat %" }
end
for i = 1, #M._statusTextColor.units do M._statusTextColor.unitKeys[M._statusTextColor.units[i].value] = true end
for i = 1, #M._statusTextColor.indicators do M._statusTextColor.prefixKeys[M._statusTextColor.indicators[i].value] = true end
local FONT_TEXT_MODE_VALUES = {
    name = {
        { value = "DEFAULT", text = "Default (Font Color)", swatchColor = FontColorSwatch },
        { value = "CLASS", text = "Class Color", swatchColor = PlayerClassSwatch },
        { value = "CUSTOM", text = "Custom Color", swatchColor = ReadNameColor },
    },
    npc = {
        { value = "DEFAULT", text = "Default (Font Color)", swatchColor = FontColorSwatch },
        { value = "NPC", text = "NPC / Reaction Color", swatchColor = function()
            local r, g, b = ApiRGB("GetNPCColor", 0.85, 0.10, 0.10, "enemy")
            return { r, g, b }
        end },
        { value = "CLASS", text = "Class Color (Reaction fallback)", swatchColor = PlayerClassSwatch },
    },
    health = {
        { value = "DEFAULT", text = "Default (Font Color)", swatchColor = FontColorSwatch },
        { value = "CLASS", text = "Class Color", swatchColor = PlayerClassSwatch },
        { value = "HEALTH", text = "Health Gradient", swatchColor = function() return { 1, 0.7, 0 } end },
    },
    power = {
        { value = "DEFAULT", text = "Default (Font Color)", swatchColor = FontColorSwatch },
        { value = "RESOURCE", text = "By Power Type", swatchColor = function()
            local token
            if type(UnitPowerType) == "function" then
                local _, powerToken = UnitPowerType("player")
                token = powerToken
            end
            local r, g, b = CP.GetPowerOverrideRGB(token and token ~= "" and token or "MANA")
            return { r, g, b }
        end },
    },
}
local function ApplySharedFontTextColors(reason)
    local apply = CurrentApplyService()
    if apply and type(apply.RequestFonts) == "function" then
        return apply.RequestFonts(reason or "MSUF2_COLORS_TEXT_MODES", "shared")
    end
    return RequestGeneral(reason or "MSUF2_COLORS_TEXT_MODES", { preview = true, applyAll = true })
end
local function UseFontPalette()
    if not ApiCall("ResetGlobalFontToPalette") then
        G().useCustomFontColor = false
        ClearRGB(G(), "fontColorCustom")
        ApplyColors()
    end
end

-- Explicit load-time exports for the following responsibility modules.
-- The editor's All frames rows (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) bind these same lists, writers and resets.
Parts.FONT_TEXT_MODE_VALUES, Parts.ApplySharedFontTextColors = FONT_TEXT_MODE_VALUES, ApplySharedFontTextColors
Parts.ResetPortraitColors, Parts.UseFontPalette = ResetPortraitColors, UseFontPalette
