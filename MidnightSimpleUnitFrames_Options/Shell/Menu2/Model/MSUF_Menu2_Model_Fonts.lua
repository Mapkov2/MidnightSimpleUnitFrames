local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this model calls by their global names: required here at
-- load, resolved through MSUF.Require on first use (see Core below).
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Fonts.lua"
M.RequireGlobals(FILE, {
    "MSUF_GetClassBarColor",
    "MSUF_GetNPCReactionColor",
    "MSUF_NormalizeStoredFontKeys",
})
-- Core functions resolve through MSUF.Require on their first use and are read from
-- this table afterwards, so a value path (slider drag, preview refresh) never calls Require.
local Core = setmetatable({}, { __index = function(core, name)
    local fn = MSUF.Require(name, FILE)
    core[name] = fn
    return fn
end })

-- Menu2 global Fonts model.
-- The scoped font family, outline, shadow, alpha, baseline, name-shortening and text-color settings that the Fonts page
-- (Public/MSUF_Menu2_Fonts.lua) and the unit editor rows (Specs/MSUF_Menu2_Specs_Text.lua) both read and write.
-- Runtime font resolution and live font-string updates remain in the font runtime registry.
local Schema = M.ControlSchema
local GP = M.GlobalPage or {}
local VT = M.ValueTextList
local floor = math.floor
local SHADOW_OPACITY_APPLY_DELAY = 0.18
local UNIT_SCOPE_KEYS = GP.UNIT_SCOPE_KEYS or {}
local DB, G, NormalizeScopeKey, ScopeDBKeys = GP.DB, GP.G, GP.NormalizeScopeKey, GP.ScopeDBKeys
local ScopeHasOverride, ScopeSetOverride, ScopeWrite = GP.ScopeHasOverride, GP.ScopeSetOverride, GP.ScopeWrite
local CurrentFontScope, IsGFScope, FontScopeGet = GP.CurrentFontScope, GP.IsGFScope, GP.FontScopeGet
local FontScopeSet, FontOutlineGetFor = GP.FontScopeSet, GP.FontOutlineGetFor
local FontShadowMetricsFor, ApplyFonts, ControlMeta = GP.FontShadowMetricsFor, GP.ApplyFonts, GP.ControlMeta
local FONT_DYNAMIC_SETTING_KEYS_BY_PATH = {
    ["name_shortening.format"] = { "gf_party.nameFormat", "gf_raid.nameFormat", "gf_mythicraid.nameFormat" },
    ["name_shortening.enabled"] = { "gf_party.nameShortenEnabled", "gf_raid.nameShortenEnabled" },
    ["name_shortening.style"] = { "gf_party.nameClipSide", "gf_raid.nameClipSide" },
    ["name_shortening.max_length"] = { "gf_party.nameMaxChars", "gf_raid.nameMaxChars" },
    ["name_shortening.no_ellipsis"] = { "gf_party.nameNoEllipsis", "gf_raid.nameNoEllipsis" },
}
local FONT_DYNAMIC_SETTING_SUFFIXES_BY_PATH = {
    ["name_shortening.format"] = { "nameFormat" },
    ["scope.override.enabled"] = { "override" },
    ["text_style.outline"] = { "outline" },
    ["text_style.rendering"] = { "fontMonochrome", "fontSlug" },
    ["text_style.shadow.enabled"] = { "textBackdrop" },
    ["text_style.shadow.opacity"] = { "fontShadowOpacity" },
    ["text_style.shadow.distance"] = { "fontShadowDistance" },
    ["text_style.opacity"] = { "fontTextAlpha" },
    ["text_style.baseline"] = { "fontBaselineOffset" },
    ["colors.player_name"] = { "nameColorMode" },
    ["colors.npc_name"] = { "npcNameRed", "nameNpcClassColor" },
    ["colors.colorHealthTextByHealth"] = { "colorHealthTextByHealth" },
    ["colors.colorPowerTextByType"] = { "colorPowerTextByType" },
    ["name_shortening.enabled"] = { "shortenNames" },
    ["name_shortening.style"] = { "shortenNameClipSide" },
    ["name_shortening.max_length"] = { "shortenNameMaxChars" },
    ["name_shortening.no_ellipsis"] = { "shortenNameNoEllipsis" },
}
local FONT_EXTRA_SCOPES = { "nameplates" }
local FONT_STORAGE_FIELDS = {
    ["name_shortening.format"] = { { "nameFormat", "shortenNameClipSide", "shortenNameMaxChars", "shortenNameShowDots" },
        "general", "fontOverride", { "nameFormat", "nameClipSide", "nameMaxChars", "nameNoEllipsis",
            "nameShortenOverride", "_msufGFNameTruncationOverride" } },
    ["scope.override.enabled"] = { { "fontOverride" }, false, nil,
        { "fontOverride", "nameShortenEnabled", "nameClipSide", "nameNoEllipsis", "nameMaxChars",
            "nameShortenOverride", "_msufGFNameTruncationOverride" } },
    ["text_style.outline"] = { { "boldText", "noOutline" }, "general", "fontOverride", { "fontOutline" } },
    ["text_style.rendering"] = { { "fontMonochrome", "fontSlug", "boldText", "noOutline" }, "general", "fontOverride",
        { "fontMonochrome", "fontSlug", "fontOutline" } },
    ["text_style.shadow.enabled"] = { { "textBackdrop", "fontMonochrome", "fontSlug" }, "general", "fontOverride" },
    ["text_style.shadow.opacity"] = { { "fontShadowOpacity", "fontShadowStrength" }, "general", "fontOverride" },
    ["text_style.shadow.distance"] = { { "fontShadowDistance", "fontShadowStrength" }, "general", "fontOverride" },
    ["colors.player_name"] = { { "nameColorMode", "nameClassColor" }, "general", "fontOverride", { "nameColorMode" } },
    ["name_shortening.enabled"] = { { "shortenNames" }, "", "fontOverride",
        { "nameShortenEnabled", "nameMaxChars", "nameShortenOverride", "_msufGFNameTruncationOverride" } },
    ["name_shortening.style"] = { { "nameFormat", "shortenNameClipSide", "shortenNameMaxChars", "shortenNameShowDots" },
        "general", "fontOverride", { "nameFormat", "nameClipSide", "nameMaxChars", "nameNoEllipsis",
            "nameShortenOverride", "_msufGFNameTruncationOverride" } },
    ["name_shortening.max_length"] = { { "nameFormat", "shortenNameClipSide", "shortenNameMaxChars", "shortenNameShowDots" },
        "general", "fontOverride", { "nameFormat", "nameClipSide", "nameMaxChars", "nameNoEllipsis",
            "nameShortenOverride", "_msufGFNameTruncationOverride" } },
    ["name_shortening.no_ellipsis"] = { { "nameFormat", "shortenNameClipSide", "shortenNameMaxChars", "shortenNameShowDots" },
        "general", "fontOverride", { "nameFormat", "nameClipSide", "nameMaxChars", "nameNoEllipsis",
            "nameShortenOverride", "_msufGFNameTruncationOverride" } },
}
local function Meta(path, classification, exact)
    local resolved = {}
    if type(exact) == "table" then
        for key, value in pairs(exact) do resolved[key] = value end
    end
    if path == "font.family" then
        local frame = GP.FrameFontScope()
        resolved.settingKey = resolved.settingKey or (frame and frame .. ".fontFamily"
            or CurrentFontScope() == "nameplates" and "nameplates.fontKey" or "general.fontKey")
    elseif path == "name_shortening.character_name_parts" then
        resolved.settingKey = resolved.settingKey or "general.characterNameParts"
    elseif path == "scope.overrides.reset" then
        resolved.actionKey = resolved.actionKey or "reset_all_scoped_global_font_overrides"
    elseif (classification or "setting") == "setting" then
        resolved.searchSettingKeys = resolved.searchSettingKeys or FONT_DYNAMIC_SETTING_KEYS_BY_PATH[path]
        local suffixes = FONT_DYNAMIC_SETTING_SUFFIXES_BY_PATH[path]
        if suffixes and not resolved.searchSettingKeyPatterns then
            resolved.searchSettingKeyPatterns = {}
            for i = 1, #suffixes do
                resolved.searchSettingKeyPatterns[i] = "^fontScope%.[%w_]+%." .. suffixes[i] .. "$"
            end
        end
    end
    if path == "scope.override.enabled" then
        -- Restoring a saved style projects color ownership and may keep old
        -- group cut aliases inactive. These are writes, not search targets.
        local colors = { "fontStyle.nameColorMode", "fontStyle.nameClassColor", "fontStyle.npcNameRed", "fontStyle.nameNpcClassColor" }
        local groups = { "fontStyle.shortenNames", "fontStyle.shortenNameMaxChars", "fontStyle.shortenNameClipSide", "fontStyle.shortenNameShowDots" }
        for _, name in ipairs(colors) do groups[#groups + 1] = name end
        resolved.companionWrites = Schema.ScopedFields(colors, false, nil, groups, FONT_EXTRA_SCOPES).keys
        local style = { "savedFontStyle", "fontFamily", "fontMonochrome", "fontSlug", "textBackdrop",
            "fontShadowOpacity", "fontShadowDistance", "fontTextAlpha", "fontBaselineOffset" }
        local groupStyle = { "fontOutline" }
        for _, name in ipairs(style) do groupStyle[#groupStyle + 1] = name end
        style[#style + 1], style[#style + 2] = "boldText", "noOutline"
        for _, name in ipairs(Schema.ScopedFields(style, false, "fontOverride", groupStyle).keys) do
            resolved.companionWrites[#resolved.companionWrites + 1] = name
        end
    end
    if path == "scope.override.enabled" or path == "font.family" or path:match("^text_style%.") then
        -- The first direct edit materializes the parent snapshot as one record.
        local writes = resolved.companionWrites or {}
        writes[#writes + 1], writes[#writes + 2] = "general.unitFrameText", "general.groupFrameText"
        resolved.companionWrites = writes
    end
    if (classification or "setting") == "setting" then
        local storage = FONT_STORAGE_FIELDS[path]
        if storage then resolved.setting = Schema.ScopedFields(storage[1], storage[2], storage[3], storage[4], FONT_EXTRA_SCOPES)
        elseif path == "font.family" and GP.FrameFontScope() then
            resolved.setting = Schema.ScopedFields({ "fontFamily" }, false, "fontOverride")
        elseif path == "font.family" then
            local flag = CurrentFontScope() == "nameplates" and "fontOverride" or nil
            resolved.setting = Schema.ScopedFields({ "fontKey" }, "general", flag, nil, FONT_EXTRA_SCOPES)
        elseif FONT_DYNAMIC_SETTING_SUFFIXES_BY_PATH[path] then
            resolved.setting = Schema.ScopedFields(FONT_DYNAMIC_SETTING_SUFFIXES_BY_PATH[path], "general", "fontOverride", nil, FONT_EXTRA_SCOPES)
        end
    end
    return ControlMeta("opt_fonts", "global", path, classification, resolved)
end
-- WoW Forever characters carry a surname. One choice covers every unit and group
-- frame; a client without surnames gets no control and no extra section height.
local CharacterNameParts
if MSUF.Client.HasCharacterSurnames == true then
    CharacterNameParts = {
        rowHeight = 48,
        values = VT("FULL", "Full name", "FIRST", "First name", "SURNAME", "Surname"),
        Get = function()
            local mode = G().characterNameParts
            if mode == "FIRST" or mode == "SURNAME" then return mode end
            return "FULL"
        end,
        Set = function(value)
            -- The full name is the default and stores nothing.
            G().characterNameParts = (value == "FIRST" or value == "SURNAME") and value or nil
            local names = MSUF.CharacterNames
            if names and type(names.Refresh) == "function" then names.Refresh() end
            MSUF.SuiteLink.ApplyFonts(true)
        end,
    }
end
local function RGB(r, g, b, a)
    return { r or 1, g or 1, b or 1, a or 1 }
end
local function ShadowMetrics()
    return FontShadowMetricsFor(CurrentFontScope())
end
local function NormalizeShadowOpacity(value)
    local alpha = Core.MSUF_ResolveFontShadowMetrics(value, 1)
    return floor(alpha * 20 + 0.5) / 20
end
local function NormalizeShadowDistance(value)
    local _, distance = Core.MSUF_ResolveFontShadowMetrics(1, value)
    return distance
end
local function ClearLegacyShadowStrength()
    local scope = CurrentFontScope()
    if scope == "shared" then
        G().fontShadowStrength = nil
        return
    end
    local db, keys = DB(), ScopeDBKeys(scope)
    for i = 1, #(keys or {}) do
        local entry = db[keys[i]]
        if entry then entry.fontShadowStrength = nil end
    end
end
local function SetShadowAndApply(key, value, reason)
    ClearLegacyShadowStrength()
    FontScopeSet(key, value, reason)
end
local function SetShadowValueWithoutApply(key, value)
    ClearLegacyShadowStrength()
    ScopeWrite(CurrentFontScope(), "fontOverride", G(), key, value)
end
local function NormalizeTextAlpha(value)
    value = tonumber(value) or 1
    if value <= 0.75 then return 0.70 end
    if value <= 0.925 then return 0.85 end
    return 1
end
local function NormalizeBaselineOffset(value)
    value = floor((tonumber(value) or 0) + 0.5)
    if value < -4 then return -4 end
    if value > 4 then return 4 end
    return value
end
-- The optional collaborators of the preview, looked up once on first use (nil stays nil).
local previewFns
local function ResolvePreviewFns()
    previewFns = {
        configuredColor = MSUF.Optional("MSUF_GetConfiguredFontColor") or MSUF.MSUF_GetConfiguredFontColor,
        fontColors = MSUF.MSUF_FONT_COLORS or MSUF.Optional("MSUF_FONT_COLORS"),
    }
    return previewFns
end
-- The group's own fixed font color, nil while it follows the global one. As in GF.ResolveFontColor, the group that owns the
-- choice gives all three channels: a look marks only the choice as its own.
function GP.GroupFontRGB(scope, keys)
    keys = keys or GP.GroupScopeKeys(scope)
    if not keys then return end
    local db = DB()
    for _, key in ipairs(keys) do
        local entry = db[key]
        if entry and entry.useGlobalFontColor ~= nil and MSUF.UF.FontKeyOwned(entry, "useGlobalFontColor") then
            if entry.useGlobalFontColor ~= false then return end
            return tonumber(entry.fontR) or 1, tonumber(entry.fontG) or 1, tonumber(entry.fontB) or 1
        end
    end
end
local nameplateFontScratch = {}
local function ConfiguredFontColorPreview(scope, keys)
    scope = scope or CurrentFontScope()
    if scope == "nameplates" then
        local color = MSUF.UF.Config.ResolveNameplateFont(nameplateFontScratch).textColor
        return RGB(color.r, color.g, color.b)
    end
    local groupR, groupG, groupB = GP.GroupFontRGB(scope, keys)
    if groupR then return RGB(groupR, groupG, groupB) end
    local base = GP.TextBase(scope)
    if base.useCustomFontColor and type(base.fontColorCustomR) == "number"
        and type(base.fontColorCustomG) == "number" and type(base.fontColorCustomB) == "number" then
        return RGB(base.fontColorCustomR, base.fontColorCustomG, base.fontColorCustomB)
    end
    local fns = previewFns or ResolvePreviewFns()
    local fn = fns.configuredColor
    if type(fn) == "function" then
        local r, g, b = fn()
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then return RGB(r, g, b) end
    end
    local general = G()
    local colors = fns.fontColors
    local key = tostring(general.fontColor or "white"):lower()
    local color = colors and (colors[key] or colors.white)
    return RGB((color and color[1]) or 1, (color and color[2]) or 1, (color and color[3]) or 1)
end
local function PlayerClassColorPreview()
    local classToken = type(UnitClass) == "function" and select(2, UnitClass("player"))
    if MSUF.Util.IsSecret(classToken) then classToken = nil end
    classToken = classToken or "WARRIOR"
    do
        local r, g, b = Core.MSUF_GetClassBarColor(classToken)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then return RGB(r, g, b) end
    end
    local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
    return RGB((color and color.r) or 0.78, (color and color.g) or 0.61, (color and color.b) or 0.43)
end
-- A restricted unit answers a secret value: read it as unknown.
local function PlainUnitValue(value)
    if MSUF.Util.IsSecret(value) then return nil end
    return value
end
local function NPCReactionColorPreview()
    local kind = "enemy"
    if type(UnitExists) == "function" and UnitExists("target")
        and not (type(UnitIsPlayer) == "function" and PlainUnitValue(UnitIsPlayer("target"))) then
        if type(UnitIsDeadOrGhost) == "function" and PlainUnitValue(UnitIsDeadOrGhost("target")) then
            kind = "dead"
        elseif type(UnitReaction) == "function" then
            local reaction = PlainUnitValue(UnitReaction("player", "target"))
            if reaction and reaction >= 5 then
                kind = "friendly"
            elseif reaction == 4 then
                kind = "neutral"
            end
        end
    end
    do
        local r, g, b = Core.MSUF_GetNPCReactionColor(kind)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then return RGB(r, g, b) end
    end
    return RGB(0.85, 0.10, 0.10)
end
local function CurrentPowerColorPreview()
    local powerType, powerToken
    if type(UnitPowerType) == "function" then powerType, powerToken = UnitPowerType("player") end
    local ownership = MSUF.ClassPowerOwnership
    if ownership and ownership.displayMana then
        powerType, powerToken = 0, "MANA"
    end
    if powerType == nil and (powerToken == nil or powerToken == "") then powerType, powerToken = 0, "MANA" end
    local r, g, b = Core.MSUF_GetResolvedPowerColor(powerType, powerToken)
    if type(r) == "number" and type(g) == "number" and type(b) == "number" then return RGB(r, g, b) end
    local pbc = PowerBarColor
    local color = pbc and ((powerToken and pbc[powerToken]) or (powerType and pbc[powerType]) or pbc.MANA or pbc[0])
    return RGB((color and (color.r or color[1])) or 0.00, (color and (color.g or color[2])) or 0.44, (color and (color.b or color[3])) or 0.87)
end
local function CurrentHealthGradientPreview()
    return RGB(1, 0.7, 0)
end
-- Both renderers take all three channels from the record that owns the mode.
-- An absent local channel is white, even when Frame Defaults has a tint.
local function CustomNameColorRGB(scope, keys)
    local entry = GP.FontNameColorOwner(scope, keys) or G()
    return tonumber(entry.nameColorR) or 1, tonumber(entry.nameColorG) or 1, tonumber(entry.nameColorB) or 1
end
-- Combined Raid can use Mythic's color. Keep the scope binding after the
-- editor returns, but resolve the live profile on every swatch paint.
local raidKeys = GP.GroupScopeKeys("gf_raid")
local function CombinedRaidColor() return RGB(CustomNameColorRGB("gf_raid", raidKeys)) end
-- Resolve the entire RGB triple from the record that owns the mode, including sparse overrides.
local customColors = {
    name = { "nameColorMode", "nameColorR", "nameColorG", "nameColorB", "Custom name color" },
    npc = { "nameNpcClassColor", "npcNameColorR", "npcNameColorG", "npcNameColorB", "NPC / boss name color" },
    hp = { "colorHealthTextByHealth", "healthTextColorR", "healthTextColorG", "healthTextColorB", "Health text color" },
    power = { "colorPowerTextByType", "powerTextColorR", "powerTextColorG", "powerTextColorB", "Power text color" },
}
local function CustomTextColorRGB(scope, kind, keys)
    if kind == "name" then return CustomNameColorRGB(scope, keys) end
    local fields = customColors[kind]
    local entry = GP.FontColorOwner(scope, keys or GP.GroupScopeKeys(scope), fields[1]) or G()
    return tonumber(entry[fields[2]]) or 1, tonumber(entry[fields[3]]) or 1, tonumber(entry[fields[4]]) or 1
end
local function CustomColorChoice(scope, kind)
    local keys = GP.GroupScopeKeys(scope)
    return { value = "CUSTOM", text = "Custom color", swatchColor = function()
        return RGB(CustomTextColorRGB(scope, kind, keys))
    end }
end
-- Dropdown swatches can be repainted after the Raid / Mythic editor invoker returns.
local function DefaultColorChoice(scope)
    local keys = GP.GroupScopeKeys(scope)
    return { value = "DEFAULT", text = "Default font color", swatchColor = function()
        return ConfiguredFontColorPreview(scope, keys)
    end }
end
local function NameColorValues(scope)
    scope = NormalizeScopeKey(scope or CurrentFontScope())
    local combined = scope == "gf_raid" and GP.GroupScopeKeys(scope) == raidKeys
    return {
        DefaultColorChoice(scope),
        { value = "CLASS", text = "Class color", swatchColor = PlayerClassColorPreview },
        { value = "CUSTOM", text = "Custom color", swatchColor = combined and CombinedRaidColor or function() return RGB(CustomNameColorRGB(scope)) end },
    }
end
local function NPCColorValues(scope)
    scope = NormalizeScopeKey(scope or CurrentFontScope())
    local choices = {
        DefaultColorChoice(scope),
        { value = "NPC", text = "NPC / Reaction Color", swatchColor = NPCReactionColorPreview },
        { value = "CLASS", text = "Class Color (Reaction fallback)", swatchColor = PlayerClassColorPreview },
    }
    if scope ~= "nameplates" then choices[#choices + 1] = CustomColorChoice(scope, "npc") end
    return choices
end
local function HealthColorValues(scope)
    scope = NormalizeScopeKey(scope or CurrentFontScope())
    return {
        DefaultColorChoice(scope),
        { value = "CLASS", text = "Class color", swatchColor = PlayerClassColorPreview },
        { value = "HEALTH", text = "Health Gradient", swatchColor = CurrentHealthGradientPreview },
        CustomColorChoice(scope, "hp"),
    }
end
local function PowerColorValues(scope)
    scope = NormalizeScopeKey(scope or CurrentFontScope())
    return {
        DefaultColorChoice(scope),
        { value = "RESOURCE", text = "By Power Type", swatchColor = CurrentPowerColorPreview },
        CustomColorChoice(scope, "power"),
    }
end
local function FontTextColorValuesFor(scope, kind)
    scope = NormalizeScopeKey(scope or CurrentFontScope())
    kind = tostring(kind or "name"):lower():gsub("[%s%-]+", "_")
    if kind == "npc" or kind == "npc_name" or kind == "boss" or kind == "boss_name" then
        return NPCColorValues(scope)
    elseif kind == "hp" or kind == "health" or kind == "health_text" then
        return HealthColorValues(scope)
    elseif kind == "power" or kind == "resource" or kind == "power_text" then
        return PowerColorValues(scope)
    end
    return NameColorValues(scope)
end
-- Shared UI source for the Fonts page and the contextual Text popup. Keeping
-- the value factories here also keeps their live swatch previews identical.
GP.FontTextColorValuesFor = FontTextColorValuesFor
local function ApplyNameShortening(reason)
    ApplyFonts(reason)
    local scope = CurrentFontScope()
    if IsGFScope(scope) then return end
    if scope == "shared" then
        for _, unit in ipairs({ "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }) do
            M.RequestUnitDomains(unit, reason or "MSUF2_SHORTEN_NAMES", { text = true, preview = true })
        end
    elseif UNIT_SCOPE_KEYS[scope] then
        M.RequestUnitDomains(scope, reason or "MSUF2_SHORTEN_NAMES", { text = true, preview = true })
    end
end
local function CurrentFontScopeCanEdit()
    local scope = CurrentFontScope()
    if GP.FontCategories[scope] then return true end
    if scope == "nameplates" then return MSUF.SuiteLink.HasNameplateFonts() end
    if M.editorFontScope and GP.IsFrameScope(scope) then return true end
    return scope == "shared" or ScopeHasOverride(scope, "fontOverride")
end
local function HasGroupNames(entry)
    local owned = MSUF.UF.FontKeyOwned
    return owned(entry, "nameFormat") or owned(entry, "nameShortenEnabled")
        or owned(entry, "nameMaxChars") or owned(entry, "nameClipSide") or owned(entry, "nameNoEllipsis")
end
local function GFNameSource(key)
    local scope = CurrentFontScope()
    if not IsGFScope(scope) then return end
    local db, keys, owned = DB(), ScopeDBKeys(scope), MSUF.UF.FontKeyOwned
    local source
    for i = 1, #keys do
        local entry = db[keys[i]]
        -- Match ScopeRead's first stored format before considering a legacy or detail-only owner.
        if entry and entry.nameFormat ~= nil and owned(entry, "nameFormat") then
            source = entry
            break
        end
        if not source and entry and HasGroupNames(entry) then source = entry end
    end
    if not source or not key or owned(source, key) then return source end
    local format = owned(source, "nameFormat") and source.nameFormat or G().nameFormat
    if format == "FULL" or format == "ABBREV" then return end
    if owned(source, "nameFormat") or (not format or format == "LEGACY") and owned(source, "nameShortenEnabled") then
        return source
    end
end
local function GFNameScopeSet(key, value)
    local db = DB()
    local keys = ScopeDBKeys(CurrentFontScope())
    for i = 1, #(keys or {}) do
        local scopeKey = keys[i]
        db[scopeKey] = db[scopeKey] or {}
        GP.SetFontKeyOwner(db[scopeKey], key, true)
        db[scopeKey][key] = value
        db[scopeKey].nameShortenOverride = nil
        db[scopeKey]._msufGFNameTruncationOverride = nil
    end
end
local NAME_LENGTH_PRESETS = { VERYSHORT = 4, SHORT = 10, MEDIUM = 15,
    ABBREV_VERYSHORT = 4, ABBREV_SHORT = 10, ABBREV_MEDIUM = 15 }
local function SharedNameShorteningEnabled()
    return DB().shortenNames == true
end
local function SharedNameShorteningSide()
    local g = G()
    return NAME_LENGTH_PRESETS[g.nameFormat] and "RIGHT" or g.shortenNameClipSide or "LEFT"
end
local function SharedNameShorteningMax()
    local g = G()
    return NAME_LENGTH_PRESETS[g.nameFormat] or tonumber(g.shortenNameMaxChars) or 6
end
local function SharedNameShorteningNoEllipsis()
    local g = G()
    return NAME_LENGTH_PRESETS[g.nameFormat] ~= nil or g.shortenNameShowDots == false
end
local function NameFormatSelection(legacyEnabled)
    local mode = FontScopeGet("nameFormat", "LEGACY")
    if mode == "FULL" or mode == "CUT" or mode == "ABBREV" or mode == "ABBREV_CUT" then return mode end
    if NAME_LENGTH_PRESETS[mode] then return mode:sub(1, 7) == "ABBREV_" and "ABBREV_CUT" or "CUT" end
    return legacyEnabled and "CUT" or "FULL"
end
local function NameFormatHasLimit(legacyEnabled)
    local mode = NameFormatSelection(legacyEnabled)
    return mode == "CUT" or mode == "ABBREV_CUT"
end
local function NameFormatLimitReason()
    return M.Tr("Select a name format with a length limit to change this setting.")
end
local function FontRenderingMode()
    if FontScopeGet("fontSlug", false) == true then return "SLUG" end
    if FontScopeGet("fontMonochrome", false) == true then return "SHARP" end
    return "SMOOTH"
end
-- Slug suppresses the shadow and reduces thick outlines at paint time.
-- Keep both saved choices intact when the rendering changes.
local function WriteRendering(value)
    local scope = CurrentFontScope()
    ScopeWrite(scope, "fontOverride", G(), "fontMonochrome", value == "SHARP")
    ScopeWrite(scope, "fontOverride", G(), "fontSlug", value == "SLUG")
end
local function SetFontRenderingMode(value)
    WriteRendering(value)
    ApplyFonts("MSUF2_FONT_RENDERING")
end
local function OutlineChoice()
    local choice = FontOutlineGetFor(CurrentFontScope())
    return choice == "THICKOUTLINE" and FontRenderingMode() == "SLUG" and "OUTLINE" or choice
end

-- Shared with the Suite adapters. A selection menu closes after dispatching
-- its callback, so let it finish before opening the compatibility choices.
local W = M.Widgets
function W.ChooseShadowRendering(anchor, onChoose)
    if M.BlockCombatAction() then return false end
    local page, profile = M.activeKey, MSUF.ProfileRuntime.Identity()
    local field = anchor.field
    local id, row = field and field.id, anchor.row
    local function Active()
        if field and (not anchor.field or anchor.field.id ~= id or anchor.row ~= row) then return false end
        return anchor:IsVisible() and M.activeKey == page and MSUF.ProfileRuntime.IsCurrentIdentity(profile)
            and not M.IsConfigCombatLocked() and anchor._msuf2AppliedEnabled ~= false
    end
    local function Open()
        if not Active() then return false end
        local from = M.Tr("Slug") .. " > "
        return W.OpenDropdown(anchor, {
            { value = "SMOOTH", text = from .. M.Tr("Smooth") },
            { value = "SHARP", text = from .. M.Tr("Sharp / Pixel") },
        }, nil, function(value)
            if (value == "SMOOTH" or value == "SHARP") and Active() then
                onChoose(value)
                -- The pooled slot committed before the menu opened. Re-read its
                -- source, preview and conditional rows after the actual choice.
                if field and anchor.ctx and row and not row.mod then M.RequestRefresh(anchor.ctx, "font-module") end
            end
        end)
    end
    if anchor._msuf2DropdownField and W.IsDropdownOpen(anchor) and not anchor._msuf2DropdownListSelect then
        M.MenuTimer.After(0, Open)
        return true
    end
    return Open()
end
-- Write the mode and the requested value through the same scoped binding,
-- with one undo snapshot and a single font refresh.
local function ChooseCompatible(control, anchor, invoke, enabled, shadow)
    local scope, command = invoke(CurrentFontScope), control._msuf2CommandAction
    W.ChooseShadowRendering(anchor, function(mode)
        if not enabled() or command ~= control._msuf2CommandAction or invoke(CurrentFontScope) ~= scope
            or invoke(FontRenderingMode) ~= "SLUG" then return end
        M.RunWithHistory(M.Tr(shadow and "Text shadow" or "Thick Outline"), "menu:font-rendering:" .. scope, function()
            invoke(WriteRendering, mode)
            -- The mode change can reveal an already stored shadow or thick outline.
            -- It still needs the binding's one apply and preview refresh.
            command.set(shadow and true or "THICKOUTLINE", true)
        end)
        if shadow then control:SetChecked(command.get()) else control:SetValue(command.get()) end
    end)
end
local function BindShadowSwitch(control, invoke, enabled)
    local click = control:GetScript("OnClick")
    control:SetScript("OnClick", function(self, ...)
        if invoke(FontRenderingMode) ~= "SLUG" then return click(self, ...) end
        self:SetChecked(false)
        if enabled() then ChooseCompatible(control, self, invoke, enabled, true) end
    end)
end
local function BindThickOutline(control, invoke, enabled)
    for _, button in ipairs(control.buttons or {}) do
        if button._msuf2Value == "THICKOUTLINE" then
            -- GetScript on a themed button returns the proxy that dispatches to our new handler.
            local click = button._msuf2OnClickHandler or button:GetScript("OnClick")
            button:SetScript("OnClick", function(self, ...)
                if invoke(FontRenderingMode) ~= "SLUG" then return click(self, ...) end
                local anchor = self:IsVisible() and self or control._msuf2DropdownFace
                if anchor and enabled() then ChooseCompatible(control, anchor, invoke, enabled, false) end
            end)
        end
    end
end
-- What a group scope shows for its names: its own fields while it has custom font settings, else Shared's. The Fonts page
-- and the editor rows (Specs/MSUF_Menu2_Specs_Text.lua) read them here; the length starts at MIN.
local GroupName = { MIN = 1 }
function GroupName.Enabled()
    local entry = GFNameSource("nameShortenEnabled")
    if not entry then return SharedNameShorteningEnabled() end
    if entry.nameShortenEnabled ~= nil then return entry.nameShortenEnabled == true end
    return (tonumber(entry.nameMaxChars) or 0) > 0
end
local function CustomGroupCut()
    local format = FontScopeGet("nameFormat")
    return format == "CUT" or format == "ABBREV_CUT"
end
local function PreserveGroupCut(scope)
    if not IsGFScope(scope) or not CustomGroupCut() then return false end
    local entry = DB()[scope]
    if entry then GP.PreserveGroupCutDetails(entry) end
    return true
end
function GroupName.Side()
    local entry = GFNameSource("nameClipSide")
    if not entry then return SharedNameShorteningSide() end
    if entry.nameClipSide then return entry.nameClipSide end
    local owned = MSUF.UF.FontKeyOwned
    if CustomGroupCut() or (not owned(entry, "nameFormat") and not owned(entry, "nameShortenEnabled")) then
        return G().shortenNameClipSide or "LEFT"
    end
    return "RIGHT"
end
function GroupName.Chars()
    local entry = GFNameSource("nameMaxChars")
    local chars
    if not entry then chars = SharedNameShorteningMax()
    elseif entry.nameMaxChars == nil and CustomGroupCut() then chars = tonumber(G().shortenNameMaxChars) or 6
    else chars = tonumber(entry.nameMaxChars) or 6 end
    return chars > 0 and chars or 6
end
function GroupName.NoEllipsis()
    local entry = GFNameSource("nameNoEllipsis")
    if not entry then return SharedNameShorteningNoEllipsis() end
    if entry.nameNoEllipsis == nil and CustomGroupCut() then return G().shortenNameShowDots == false end
    return entry.nameNoEllipsis == true
end
function GroupName.Format(v) return tostring(floor((tonumber(v) or 6) + 0.5)) end

local function FontScopeValues()
    local scopeValues = {}
    for i, item in ipairs(GP.SCOPE_VALUES) do scopeValues[i] = item end
    if MSUF.SuiteLink.HasNameplateFonts() then
        scopeValues[#scopeValues + 1] = { value = "nameplates", text = "Nameplates" }
    end
    return scopeValues
end
-- Reset: every unit and group scope follows Shared again. The Fonts page's Reset button and the editor's row
-- (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) both run it; `ctx` is the one to repaint, `scopeValues` the scopes to reset.
local function ResetFontOverrides(ctx, scopeValues)
    local db = DB()
    for _, key in pairs(GP.FontCategories) do G()[key] = nil end
    for i = 1, #scopeValues do
        local key = scopeValues[i].value
        if key ~= "shared" then
            ScopeSetOverride(key, "fontOverride", false)
            local keys = ScopeDBKeys(key)
            for j = 1, #(keys or {}) do
                local entry = db[keys[j]]
                if entry then
                    entry.fontStyle, entry.savedFontStyle = nil, nil
                    if GP.IsFrameScope(key) then entry.fontFamily = nil end
                end
            end
        end
    end
    GP.ApplyFontsFor("shared", "MSUF2_FONT_RESET_OVERRIDES")
    M.RequestRefresh(ctx, "fonts-reset-overrides")
end

function GP.HasFontNamesFor(key)
    local entry = DB()[key]
    return entry and GP.IsFrameScope(key) and M.UnitEditorOverrides.HasNameFormat(key, entry)
end
function GP.ResetFontNamesFor(scope)
    if not GP.IsFrameScope(scope) then return false end
    local db, keys = DB(), ScopeDBKeys(scope)
    return M.RunWithHistory("Use All frames", "fonts:reset-names:" .. scope, function()
        local changed = false
        for i = 1, #keys do
            local key, entry = keys[i], db[keys[i]]
            if M.UnitEditorOverrides.HasNameFormat(key, entry) then
                M.UnitEditorOverrides.UseAllFrames(key, "font", "nameFormat")
                changed = true
            end
        end
        return changed
    end, #keys == 1 and keys[1] or nil) == true
end

local function NameplateFontEditable()
    return CurrentFontScope() == "nameplates" and CurrentFontScopeCanEdit()
end

-- Four methods share one length/side/ellipsis editor; old presets remain readable.
local function NameFormatEditor(getEnabled, getSide, getChars, getNoEllipsis)
    local editor = {}
    function editor.GetMode() return NameFormatSelection(getEnabled()) end
    function editor.GetMax()
        local value = NAME_LENGTH_PRESETS[FontScopeGet("nameFormat", "LEGACY")] or tonumber(getChars()) or 6
        return value > 0 and value or 6
    end
    function editor.GetSide()
        return NAME_LENGTH_PRESETS[FontScopeGet("nameFormat", "LEGACY")] and "RIGHT" or getSide()
    end
    function editor.GetNoEllipsis()
        if NAME_LENGTH_PRESETS[FontScopeGet("nameFormat", "LEGACY")] then return true end
        return getNoEllipsis()
    end
    local function Write(key, value, groupKey)
        if IsGFScope(CurrentFontScope()) then GFNameScopeSet(groupKey or key, value)
        else ScopeWrite(CurrentFontScope(), "fontOverride", G(), key, value) end
    end
    local function WriteSelection(mode, detail, value, single)
        if single and not NAME_LENGTH_PRESETS[FontScopeGet("nameFormat")] then
            GFNameScopeSet(detail, value)
            return
        end
        mode = mode or editor.GetMode()
        -- Switching between custom cuts leaves inherited details sparse and existing masks intact.
        if (mode == "CUT" or mode == "ABBREV_CUT") and (detail or not PreserveGroupCut(CurrentFontScope())) then
            local chars = detail == "nameMaxChars" and value or editor.GetMax()
            local side = detail == "nameClipSide" and value or editor.GetSide()
            local noEllipsis = value
            if detail ~= "nameNoEllipsis" then noEllipsis = editor.GetNoEllipsis() end
            Write("shortenNameMaxChars", chars, "nameMaxChars")
            Write("shortenNameClipSide", side, "nameClipSide")
            if IsGFScope(CurrentFontScope()) then GFNameScopeSet("nameNoEllipsis", noEllipsis)
            else Write("shortenNameShowDots", not noEllipsis) end
        end
        Write("nameFormat", mode)
    end
    local function Commit(mode, detail, value)
        if not CurrentFontScopeCanEdit() then return end
        local scope = CurrentFontScope()
        local keys = IsGFScope(scope) and ScopeDBKeys(scope)
        local single = detail and keys
        if keys and #keys > 1 then
            -- A combined edit shares the chosen field, not the other group's length, side or dots.
            for i = 1, #keys do
                M.UnitEditorRows.ScopedInvoker("editorFontScope", keys[i])(WriteSelection, mode, detail, value, single)
            end
        else
            WriteSelection(mode, detail, value, single)
        end
        ApplyNameShortening("MSUF2_NAME_FORMAT")
        if editor.Refresh then editor.Refresh() end
        if editor.RefreshControls then editor.RefreshControls() end
    end
    function editor.SetMode(mode) Commit(mode) end
    function editor.SetMax(value) Commit(nil, "nameMaxChars", value) end
    function editor.SetSide(value) Commit(nil, "nameClipSide", value) end
    function editor.SetNoEllipsis(value) Commit(nil, "nameNoEllipsis", value) end
    return editor
end
-- Read the same value and legacy aliases as the unit renderer, including false masks.
local UnitName = { MIN = 4 }
local unitSample = {}
local function UnitDetails()
    local db, scope = DB(), CurrentFontScope()
    MSUF.UF.Config.ResolveNameShortening(db, db.general, UNIT_SCOPE_KEYS[scope] and db[scope], scope, unitSample)
    return unitSample
end
-- The list paints all four values at once. Keep the saved cap when a full name hides it.
function UnitName.Snapshot()
    local state = UnitDetails()
    local mode = state.nameFormat or (state.nameShorten and "CUT" or "FULL")
    if NAME_LENGTH_PRESETS[mode] then return MSUF.UFText.DescribeNameFormat(mode) end
    return mode, state.nameShortenMax, state.nameShortenDots, state.nameShortenSide
end
function UnitName.Enabled() return UnitDetails().nameShorten end
function UnitName.Side() return UnitDetails().nameShortenSide end
function UnitName.Chars() return UnitDetails().nameShortenMax end
function UnitName.NoEllipsis() return not UnitDetails().nameShortenDots end
-- The rows below the name format wait for a format with a length limit; `names` is UnitName or GroupName.
local function NameLimitReason(names)
    return not NameFormatHasLimit(names.Enabled()) and NameFormatLimitReason() or nil
end
local function NameLimitEditable(names)
    return CurrentFontScopeCanEdit() and NameFormatHasLimit(names.Enabled())
end
local function ScopeOverrideOn()
    return GP.OwnTextStyle(CurrentFontScope())
end
-- Only the active renderer can display shadow metrics.
local function ShadowEditable()
    return CurrentFontScopeCanEdit() and FontRenderingMode() ~= "SLUG" and FontScopeGet("textBackdrop", true) == true
end
local textShadowReason
local function ShadowWaitReason(control)
    if FontRenderingMode() == "SLUG" then return nil end
    textShadowReason = textShadowReason or M.Widgets.TurnOnReason("Text shadow", function() return FontScopeGet("textBackdrop", true) == true end)
    return textShadowReason(control)
end
-- Shadow opacity: a drag moves the sample only; the runtime refresh is committed once on mouse up (or after a short pause),
-- never once per tick. Each built slider gets its own; the builder sets `control` and hooks Flush to its mouse up and hide.
local function ShadowOpacityApply()
    local apply, timers, pending, timer, scope = {}, M.MenuTimer or C_Timer, nil, nil, nil
    local function Cancel()
        if timer and timer.Cancel then timer:Cancel() end
        timer = nil
    end
    function apply.Flush()
        if not pending then return end
        pending = nil
        Cancel()
        M.RequestGeneralDomains("MSUF2_FONT_SHADOW_OPACITY", { history = false, preview = true, applyAll = false, fonts = true,
            fontScope = GP.FontCategories[scope or CurrentFontScope()] and "shared" or scope or CurrentFontScope() })
        scope = nil
    end
    function apply.Queue()
        pending, scope = true, CurrentFontScope()
        Cancel()
        if apply.control and apply.control._msuf2SliderActive then return end
        if timers and timers.NewTimer then timer = timers.NewTimer(SHADOW_OPACITY_APPLY_DELAY, apply.Flush) else apply.Flush() end
    end
    return apply
end

-- One definition per Fonts setting, read by the Fonts page (Public/MSUF_Menu2_Fonts.lua) and the unit editor rows
-- (Specs/MSUF_Menu2_Specs_Text.lua): kind, saved path, label, values or range and width, default, read, write, write
-- reason, gate and help. A name row reads and writes through a name editor (`method` names its Get/Set pair). The page
-- adds its layout and its sample refresh, the editor its font scope, hover reasons and tooltip placement.
local FONT_PREVIEW = "Changes preview or editor selection state through its existing owner."
local FONT_COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."
local FONT_NAMES = "Updates per-scope font overrides and their matching legacy alias fields."
local Rows = {
    family = { kind = "dropdown", path = "font.family", label = "Font", width = 340,
        values = function() return GP.FontValues(GP.FrameFontScope() ~= nil) end, get = function() return GP.FontKeyGet() end, reason = FONT_PREVIEW,
        set = function(v)
            GP.FontKeySet(v)
            if CurrentFontScope() == "shared" then Core.MSUF_NormalizeStoredFontKeys() end
            ApplyFonts("MSUF2_FONT_KEY")
        end,
        enabled = CurrentFontScopeCanEdit,
        help = "All frames share this font. SharedMedia fonts appear here too. For your own fonts, run local_media.py "
            .. "from the MSUF GitHub page, extract MSUF_LocalMedia into Interface/AddOns and restart WoW." },
    outline = { kind = "segment", path = "text_style.outline", label = "Outline", width = 420,
        values = VT("OUTLINE", "Outline", "THICKOUTLINE", "Thick Outline", "NONE", "None"),
        get = OutlineChoice, set = function(v) GP.FontOutlineSetFor(CurrentFontScope(), v) end,
        reason = FONT_PREVIEW, enabled = CurrentFontScopeCanEdit,
        help = "Draws a dark edge around each letter for readability. Thick Outline helps on bright or busy bars; "
            .. "Slug rendering allows only None or Outline." },
    rendering = { kind = "segment", path = "text_style.rendering", label = "Rendering", width = 420,
        values = VT("SMOOTH", "Smooth", "SHARP", "Sharp / Pixel", "SLUG", "Slug"), get = FontRenderingMode, set = SetFontRenderingMode,
        reason = FONT_PREVIEW, enabled = CurrentFontScopeCanEdit, helpTitle = "Font rendering",
        help = "Slug uses WoW's crisp vector font renderer. Slug supports None or normal "
            .. "Outline; Thick Outline and text shadow are unavailable while it is active." },
    shadow = { kind = "toggle", path = "text_style.shadow.enabled", label = "Text shadow", width = 260, default = true,
        get = function() return FontRenderingMode() ~= "SLUG" and FontScopeGet("textBackdrop", true) == true end,
        set = function(v)
            if FontRenderingMode() ~= "SLUG" then FontScopeSet("textBackdrop", v == true or v == "ON", "MSUF2_FONT_SHADOW") end
        end, reason = FONT_PREVIEW, enabled = CurrentFontScopeCanEdit,
        help = "Adds a black drop shadow below and to the right of the text so it stands out from the bar. "
            .. "Unavailable while Slug rendering is active." },
    -- The write only stores the value; ShadowOpacityApply commits it.
    shadowOpacity = { kind = "slider", path = "text_style.shadow.opacity", label = "Shadow opacity (%)", default = 1, range = { 0.20, 1, 0.05 },
        width = 300, metaClass = "setting", metaExact = { step = 0.05 }, get = function() return (ShadowMetrics()) end,
        set = function(v) SetShadowValueWithoutApply("fontShadowOpacity", NormalizeShadowOpacity(v)) end, reason = FONT_PREVIEW,
        enabled = ShadowEditable },
    shadowDistance = { kind = "segment", path = "text_style.shadow.distance", label = "Shadow distance", width = 260,
        values = VT(1, "1", 2, "2"), get = function() local _, distance = ShadowMetrics() return distance end,
        set = function(v) SetShadowAndApply("fontShadowDistance", NormalizeShadowDistance(v), "MSUF2_FONT_SHADOW_DISTANCE") end,
        reason = FONT_PREVIEW, enabled = ShadowEditable },
    opacity = { kind = "segment", path = "text_style.opacity", label = "Text opacity", width = 320,
        values = VT(1, "100%", 0.85, "85%", 0.70, "70%"), get = function() return NormalizeTextAlpha(FontScopeGet("fontTextAlpha", 1)) end,
        set = function(v) FontScopeSet("fontTextAlpha", NormalizeTextAlpha(v), "MSUF2_FONT_TEXT_ALPHA") end,
        reason = FONT_PREVIEW, enabled = CurrentFontScopeCanEdit },
    baseline = { kind = "slider", path = "text_style.baseline", label = "Baseline", default = 0, range = { -4, 4, 1 }, width = 300,
        metaClass = "setting", metaExact = { step = 1, roundStep = true },
        get = function() return NormalizeBaselineOffset(FontScopeGet("fontBaselineOffset", 0)) end,
        set = function(v) FontScopeSet("fontBaselineOffset", NormalizeBaselineOffset(v), "MSUF2_FONT_BASELINE") end,
        reason = FONT_COMPOSITE, enabled = CurrentFontScopeCanEdit,
        format = function(v)
            v = NormalizeBaselineOffset(v)
            if v > 0 then return "+" .. tostring(v) end
            return tostring(v)
        end,
        help = "Shifts name, health and power text up (+) or down (-) by up to 4 px on top of their own offsets. "
            .. "Handy when a font sits too high or low." },
    format = { kind = "dropdown", path = "name_shortening.format", label = "Name format", width = 430, method = "Mode",
        values = VT("FULL", "Full name", "CUT", "Shorten to length", "ABBREV", "Abbreviate words", "ABBREV_CUT", "Abbreviate and shorten"),
        reason = "Updates the name format and its length, clipping and ellipsis settings together.", enabled = CurrentFontScopeCanEdit,
        help = "Choose a method, then use Max name length for limited names. Abbreviated words keep the last word. "
            .. "The preview follows every change." },
    style = { kind = "segment", path = "name_shortening.style", label = "Truncation style", width = 430, method = "Side",
        values = VT("LEFT", "Keep end (last letters)", "RIGHT", "Keep start (first letters)"), reason = FONT_NAMES,
        help = "Chooses which side of a long name is cut. Keep end drops the front, which helps when many names start the same way." },
    -- The shortest length is the scope's (UnitName.MIN, GroupName.MIN).
    maxLength = { kind = "slider", path = "name_shortening.max_length", label = "Max name length", range = { nil, 30, 1 }, width = 300,
        method = "Max", metaClass = "setting", metaExact = { step = 1, roundStep = true }, reason = FONT_NAMES,
        help = "About how many letters of a name stay visible before it is cut. Names with wide letters may show a little less." },
    noEllipsis = { kind = "flowToggle", path = "name_shortening.no_ellipsis", label = "No Ellipsis (truncate without ..)",
        method = "NoEllipsis", reason = FONT_NAMES,
        help = "Shortened names end at the cut without the .. marker. Only names that are actually too long are affected." },
    -- A client whose characters carry a surname only.
    characterNameParts = CharacterNameParts and { kind = "segment", path = "name_shortening.character_name_parts",
        label = "Character names (all frames)", values = CharacterNameParts.values, width = 430, get = CharacterNameParts.Get,
        set = CharacterNameParts.Set, reason = FONT_NAMES } or nil,
    colors = {},
}
-- The text colour modes: saved path, label, value list, kind of text, help.
for i, info in ipairs({
    { "colors.player_name", "Player name color", NameColorValues, "name",
        "Class color tints player character names only; NPC names follow NPC / boss name color. Custom color gives every name one color." },
    { "colors.npc_name", "NPC / boss name color", NPCColorValues, "npc",
        "Colors names of non-player units. NPC / Reaction uses hostile, neutral and "
            .. "friendly colors; Class color uses the NPC's class and falls back to reaction." },
    { "colors.colorHealthTextByHealth", "Health text color", HealthColorValues, "hp",
        "Health Gradient colors the health text by current health, using the health bar's gradient colors. Class color uses the unit's class color." },
    { "colors.colorPowerTextByType", "Power text color", PowerColorValues, "power" },
}) do
    local kind = info[4]
    Rows.colors[i] = { kind = "dropdown", colorKind = kind, path = info[1], label = info[2], values = info[3], width = 280, help = info[5],
        get = function() return GP.FontTextColorModeGetFor(CurrentFontScope(), kind) end,
        set = function(v) GP.FontTextColorModeSetFor(CurrentFontScope(), kind, v) end, reason = FONT_COMPOSITE,
        enabled = function()
            if not CurrentFontScopeCanEdit() then return false end
            if kind == "npc" then return GP.FontTextColorModeGetFor(CurrentFontScope(), "name") ~= "CUSTOM" end
            return true
        end }
    if kind == "npc" then
        Rows.colors[i].reason = "Custom color gives every name one color."
        Rows.colors[i].help = info[5] .. " Custom player name color overrides this setting."
    end
    if kind == "power" then
        Rows.colors[i].metaExact = { companionWrites = Schema.ScopedFields({ "powerTextColorByType" }, false).keys }
    end
end
-- The Schema row of one definition. `Meta` is the caller's (the editor runs it inside the unit's font scope); a name row
-- reads and writes through `editor`; `min` is the shortest length of a name length row.
local function FontRow(def, Meta, editor, min)
    local get, set, args = def.get, def.set, { def.label }
    if def.method then get, set = editor["Get" .. def.method], editor["Set" .. def.method] end
    if def.range then
        args[2], args[3], args[4], args[5] = min or def.range[1], def.range[2], def.range[3], def.width
    elseif def.values then
        args[2], args[3] = def.values, def.width
    end
    return { def.kind, def.path, min or def.default, args, get = get, set = set, customSetReason = def.reason,
        meta = Meta(def.path, def.metaClass, def.metaExact), domain = "global" }
end

-- The Fonts page (Public/MSUF_Menu2_Fonts.lua), the unit editor's text rows (Specs/MSUF_Menu2_Specs_Text.lua) and the
-- Fonts reset row (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) use these; nothing else.
M.GlobalFontsParts = {
    Meta = Meta, Core = Core, Rows = Rows, FontRow = FontRow, CurrentFontScopeCanEdit = CurrentFontScopeCanEdit,
    NameplateFontEditable = NameplateFontEditable, NormalizeTextAlpha = NormalizeTextAlpha, ShadowMetrics = ShadowMetrics,
    FontRenderingMode = FontRenderingMode, ShadowEditable = ShadowEditable, ShadowWaitReason = ShadowWaitReason,
    ShadowOpacityApply = ShadowOpacityApply, ScopeOverrideOn = ScopeOverrideOn,
    BindShadowSwitch = BindShadowSwitch, BindThickOutline = BindThickOutline, ChooseCompatible = ChooseCompatible,
    NameFormatEditor = NameFormatEditor, NameLimitReason = NameLimitReason,
    NameLimitEditable = NameLimitEditable, UnitName = UnitName, GroupName = GroupName,
    ApplyNameShortening = ApplyNameShortening, ConfiguredFontColorPreview = ConfiguredFontColorPreview, CustomNameColorRGB = CustomNameColorRGB,
    CustomTextColors = customColors, CustomTextColorRGB = CustomTextColorRGB,
    PlayerClassColorPreview = PlayerClassColorPreview, NPCReactionColorPreview = NPCReactionColorPreview,
    FontScopeValues = FontScopeValues, ResetFontOverrides = ResetFontOverrides, SetFontOverride = GP.SetTextStyleOwner,
}
