-- Colors model: Text responsibility. The font text color modes, the status text, level, threat, aura timer and portrait color
-- rows and their resets: one definition each, which the Colors page's Text sections lay out and the editor's rows list.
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
        { value = "DEFAULT", text = "Default font color", swatchColor = FontColorSwatch },
        { value = "CLASS", text = "Class color", swatchColor = PlayerClassSwatch },
        { value = "CUSTOM", text = "Custom color", swatchColor = ReadNameColor },
    },
    npc = {
        { value = "DEFAULT", text = "Default font color", swatchColor = FontColorSwatch },
        { value = "NPC", text = "NPC / Reaction Color", swatchColor = function()
            local r, g, b = ApiRGB("GetNPCColor", 0.85, 0.10, 0.10, "enemy")
            return { r, g, b }
        end },
        { value = "CLASS", text = "Class Color (Reaction fallback)", swatchColor = PlayerClassSwatch },
    },
    health = {
        { value = "DEFAULT", text = "Default font color", swatchColor = FontColorSwatch },
        { value = "CLASS", text = "Class color", swatchColor = PlayerClassSwatch },
        { value = "HEALTH", text = "Health Gradient", swatchColor = function() return { 1, 0.7, 0 } end },
    },
    power = {
        { value = "DEFAULT", text = "Default font color", swatchColor = FontColorSwatch },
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

-- ---- Row definitions (Model/MSUF_Menu2_Model_Colors.lua): the Text sections of the Colors page and the editor's rows ----
local ColorRow, TableColorRow = Parts.ColorRow, Parts.TableColorRow
local ApplyAuraColors, GeneralRGB = Parts.ApplyAuraColors, Parts.GeneralRGB
local min, max = Parts.min, Parts.max
local GLOBAL_FONT_COLOR = Parts.ApiColorRows("fontColors", ApplyColors,
    { { "Default font color", "GetGlobalFontColor", "SetGlobalFontColor", 1, 1, 1, "fontColorCustom" } })[1]
local SetFontColor = GLOBAL_FONT_COLOR.set
function GLOBAL_FONT_COLOR.set(r, g, b)
    local colors = Parts.Opt.MSUF_FONT_COLORS
    local color = colors and colors[(G().fontColor or "white"):lower()]
    if r == (color and color[1] or 1) and g == (color and color[2] or 1) and b == (color and color[3] or 1) then
        UseFontPalette()
    else
        SetFontColor(r, g, b)
    end
end
local FONT_PALETTE = { path = "font.use_palette", label = "Use font palette", domain = "fontColors", action = UseFontPalette }
-- The HP and Power text color modes of the shared font scope (HP reads the older true as Health Gradient).
local HP_TEXT_MODE = { path = "font.text_mode.hp_text", kind = "dropdown", label = "Health text color", classification = "ephemeral",
    values = FONT_TEXT_MODE_VALUES.health, tip = "Health text color mode for all frames that follow the shared text settings.",
    get = function()
        local value = G().colorHealthTextByHealth
        if value == "CLASS" then return "CLASS" end
        return (value == true or value == "HEALTH") and "HEALTH" or "DEFAULT"
    end,
    write = { source = G,
        convert = function(v) return (v == "CLASS") and "CLASS" or (v == "HEALTH") end,
        after = function() ApplySharedFontTextColors("MSUF2_HP_TEXT_COLOR") end
    } --[[schema setter: J5.Colors.HealthText]] }
local POWER_TEXT_MODE = { path = "font.text_mode.power_text", kind = "dropdown", label = "Power text color",
    classification = "ephemeral", values = FONT_TEXT_MODE_VALUES.power,
    tip = "Power text color mode for all frames that follow the shared text settings.",
    get = function() return G().colorPowerTextByType and "RESOURCE" or "DEFAULT" end,
    write = { source = G, convert = function(v) return v == "RESOURCE" end,
        after = function() ApplySharedFontTextColors("MSUF2_POWER_TEXT_COLOR") end
    } --[[schema setter: J5.Colors.PowerText]] }

-- The aura cooldown timer colors: Safe follows the font color until it is set; Warning and Urgent replace it by time.
local AURA_TIMER_COLORS = {
    ColorRow("auras.color.aurasCooldownTextSafeColor", "Safe", "auras",
        { 1, 1, 1, root = "general", key = "aurasCooldownTextSafeColor", current = M._ContextConfiguredGlobalFontRGB, reset = function()
            G().aurasCooldownTextSafeColor = nil
            ApplyAuraColors()
        end }, M._ContextGetAuraSafeRGB, M._ContextSetAuraSafeRGB),
    TableColorRow("auras.color.aurasCooldownTextWarningColor", "Warning", "auras", "aurasCooldownTextWarningColor",
        { 1, 0.85, 0.20 }, ApplyAuraColors),
    TableColorRow("auras.color.aurasCooldownTextUrgentColor", "Urgent", "auras", "aurasCooldownTextUrgentColor",
        { 1, 0.55, 0.10 }, ApplyAuraColors),
}
-- The switch that colors the timer by time (the page repaints its samples after the write, so it keeps its own table).
local COLOR_BY_TIME = { path = "auras.cooldown.color_by_time", kind = "toggle", label = "Color by time", switch = true,
    get = function() return G().aurasCooldownTextUseBuckets == true end,
    write = { source = G, boolean = true, after = ApplyAuraColors } }
-- The three thresholds in whole seconds, each clamped to its slider.
local function SecondsRow(path, label, top, key, default)
    local function Write(v)
        G()[key] = min(top, max(0, tonumber(v) or 0))
        ApplyAuraColors()
    end
    return { path = "auras.cooldown." .. path, kind = "slider", label = label, range = { 0, top, 1 }, set = Write,
        get = function() return min(top, max(0, tonumber(G()[key]) or default)) end }
end
local AURA_THRESHOLDS = {
    SecondsRow("safe_seconds", "Safe seconds", 600, "aurasCooldownTextSafeSeconds", 60),
    SecondsRow("warning_seconds", "Warning <= sec", 60, "aurasCooldownTextWarningSeconds", 15),
    SecondsRow("urgent_seconds", "Urgent <= sec", 30, "aurasCooldownTextUrgentSeconds", 5),
}
local AURA_RESET = { path = "auras.reset", label = "Reset aura colors", domain = "auras", action = Parts.ResetAuraColorSettings }

-- The portrait colors write general and every unit frame (SetAllPortraitRGB): whole-profile undo.
local function PortraitColor(path, label, prefix, default)
    local dr, dg, db = default[1], default[2], default[3]
    local row = ColorRow(path, label, "unitColors", Parts.SavedDefault("general", prefix, dr, dg, db),
        function() return GeneralRGB(prefix, dr, dg, db) end,
        function(r, g, b, a)
            -- The picker's opacity is the general alpha the portraits read; stored before the colour applies.
            if type(a) == "number" then G()[prefix .. "A"] = a end
            SetAllPortraitRGB(prefix, r, g, b)
        end)
    row.wholeProfile = true
    return row
end
local PORTRAIT_COLORS = {
    PortraitColor("portrait.border_color", "Border custom color", "portraitBorderColor", { 1, 1, 1 }),
    PortraitColor("portrait.background_color", "Background color", "portraitBgColor", { 0.05, 0.05, 0.05 }),
}
local PORTRAIT_RESET = { path = "portrait.reset", label = "Reset portrait colors", domain = "unitColors", action = ResetPortraitColors }

-- Explicit load-time exports for the following responsibility modules.
-- The editor's All frames rows (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) bind these same lists, writers and resets.
Parts.FONT_TEXT_MODE_VALUES, Parts.ApplySharedFontTextColors = FONT_TEXT_MODE_VALUES, ApplySharedFontTextColors
Parts.GLOBAL_FONT_COLOR, Parts.FONT_PALETTE, Parts.HP_TEXT_MODE, Parts.POWER_TEXT_MODE =
    GLOBAL_FONT_COLOR, FONT_PALETTE, HP_TEXT_MODE, POWER_TEXT_MODE
Parts.AURA_TIMER_COLORS, Parts.COLOR_BY_TIME, Parts.AURA_THRESHOLDS, Parts.AURA_RESET =
    AURA_TIMER_COLORS, COLOR_BY_TIME, AURA_THRESHOLDS, AURA_RESET
Parts.PORTRAIT_COLORS, Parts.PORTRAIT_RESET = PORTRAIT_COLORS, PORTRAIT_RESET
