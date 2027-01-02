-- Per-field bar and text overrides shared by Unitframes and Party/Raid Frames.
-- Every customizable bar or text setting is edited directly on the frame; only changed
-- fields detach from Frame Defaults and expose Use Frame Defaults, Copy to…, and Set as Frame Default.
local _, MSUF = ...
local M = MSUF.MSUF2
local Overrides = {}
M.UnitEditorOverrides = Overrides
local TIP = { hook = true, labelHit = true }
local Row, Space, Heights = M.Theme.editorRow, M.Theme.spacing, M.Theme.controlHeights
-- A line of the actions under a customized row: its buttons and the space to the next line.
local ACTION_LINE = Heights.buttonCompact + Space.xs
local families = {
    { control = "menu2.opt.fonts.global.scope.override.enabled", legacyLabel = "Use saved text style",
        legacyTip = "Use this frame's older text settings for values you have not edited individually." },
    { control = "menu2.opt.bars.global.scope.override.enabled", legacyLabel = "Use saved bar style",
        legacyTip = "Use this frame's older bar settings for values you have not edited individually." },
}
local byFlag = { fontOverride = families[1], hlOverride = families[2] }
local byControl = {}
for _, family in ipairs(families) do byControl[family.control] = family end
Overrides.MASTER_CONTROLS = { [families[1].control] = true, [families[2].control] = true }

-- Names the master switch as its Full list row reads (MarkLegacyMaster).
function Overrides.Locked(setting)
    local family = byFlag[setting.ownerFlag or setting.page == "opt_fonts" and "fontOverride" or "hlOverride"]
    return M.Format("Set in All frames. Turn on \"%s\" to change it here.", M.Tr(family.legacyLabel))
end

local NON_STYLE_CONTROLS = {
    ["menu2.opt.bars.global.scope.override.enabled"] = true,
    ["menu2.opt.bars.global.scope.selector"] = true,
    ["menu2.opt.bars.global.scope.overrides.reset"] = true,
    ["menu2.opt.fonts.global.scope.override.enabled"] = true,
    ["menu2.opt.fonts.global.scope.selector"] = true,
    ["menu2.opt.fonts.global.scope.overrides.reset"] = true,
    ["menu2.opt.fonts.global.name.shortening.character.name.parts"] = true,
}

local function MarkLegacyMaster(setting, family)
    setting.ownerFlag = nil
    setting.label = family.legacyLabel
    setting.basics, setting.basicRank = false, nil
    setting.detailGroup = "All frames"
    setting.tip = { setting.label, family.legacyTip, TIP }
end

local function FieldOf(savedKey)
    return type(savedKey) == "string" and savedKey:match("^[^.]+%.([%w_]+)$") or nil
end

-- Unifies bar and text overrides across Unitframes and Party/Raid: individual fields edit
-- directly while legacy master flags remain available under Full list > Frame Defaults.
function Overrides.Decorate(parts, scope)
    if scope == "all frames" or scope == "gf_priority" then return end
    local isGroup = scope:sub(1, 3) == "gf_"
    local prefix = scope .. "."
    for _, part in ipairs(parts) do
        for _, setting in ipairs(part.settings) do
            if setting.control == "menu2.opt.fonts.global.font.family" then
                setting.savedKey, setting.fontField = prefix .. "fontFamily", "fontFamily"
            end
            if setting.ownerFlag then
                local root, flag = setting.ownerFlag:match("^([^.]+)%.([^.]+)$")
                if root then setting.ownerFlag = root == scope and flag or nil end
                if setting.ownerFlag == "hlOverride" then
                    setting.barField = FieldOf(setting.savedKey)
                    setting.ownerFlag = nil
                elseif setting.ownerFlag == "fontOverride" then
                    if not NON_STYLE_CONTROLS[setting.control] then setting.fontField = FieldOf(setting.savedKey) end
                    setting.ownerFlag = nil
                end
            elseif isGroup and not NON_STYLE_CONTROLS[setting.control] and setting.savedKey
                and setting.savedKey:sub(1, #prefix) == prefix then
                if setting.page == "opt_bars" then
                    setting.barField = FieldOf(setting.savedKey)
                elseif setting.page == "opt_fonts" then
                    setting.fontField = FieldOf(setting.savedKey)
                end
            end
            local family = byControl[setting.control]
            if family then
                MarkLegacyMaster(setting, family)
                -- The master must stay above the reset links it reveals in the group name color section.
                if isGroup and part.key == "Name" and family == families[1] then setting.basicRank = 0 end
            end
        end
    end
end

function Overrides.CanEdit(scope, setting)
    return not setting.ownerFlag or M.GlobalPage.ScopeHasOverride(scope, setting.ownerFlag)
end

local function DefaultsModule()
    return M.EditorShell.Module("framedefaults")
end

local function SharedIndex(ui)
    local mod = DefaultsModule()
    if mod.sharedSettingLinks then return mod.sharedSettingLinks end
    local links = {}
    for _, part in ipairs(mod.adapter.Parts("all frames")) do
        for _, setting in ipairs(part.settings) do
            local dest = { part = part.key, setting = setting }
            links[setting.control] = dest
            for _, alias in ipairs(setting.aliases or {}) do links[alias] = dest end
        end
    end
    mod.sharedSettingLinks = links
    return links
end

function Overrides.SharedTarget(ui, control)
    return SharedIndex(ui)[control]
end

function Overrides.RevealShared(ui, control)
    local dest = Overrides.SharedTarget(ui, control)
    if not dest then return false end
    local owner = M.EditorPilot.Open("all frames")
    return owner and owner:Reveal("all frames", dest.part, dest.setting) or false
end

function Overrides.Actions(_, _, _, actions) return actions end

-- Multi-field settings travel, reset, and promote to Frame Defaults as one unit.
local BAR_COMPANIONS = {
    absorbTextMode = { "enableAbsorbBar", "absorbTextMode" },
    enableAbsorbBar = { "enableAbsorbBar", "absorbTextMode" },
    hlPrioOrder = { "hlPrioOrder", "highlightPrioOrder" },
    highlightPrioEnabled = { "hlPrioEnabled", "highlightPrioEnabled" },
    hlPrioEnabled = { "hlPrioEnabled", "highlightPrioEnabled" },
    highlightBorderThickness = { "highlightBorderThickness", "hlAggroSize" },
    tempMaxHealthColor = { "tempMaxHealthColorR", "tempMaxHealthColorG", "tempMaxHealthColorB" },
    healthBarColor = { "healthBarColorR", "healthBarColorG", "healthBarColorB" },
    tempMaxHealthColorR = { "tempMaxHealthColorR", "tempMaxHealthColorG", "tempMaxHealthColorB" },
    barOutlineColorA = { "barOutlineColorR", "barOutlineColorG", "barOutlineColorB", "barOutlineColorA", "barOutlineColorMode" },
    barOutlineColor = { "barOutlineColorR", "barOutlineColorG", "barOutlineColorB", "barOutlineColorA", "barOutlineColorMode" },
    barBackgroundTexture = { "barBackgroundTexture", "barBgTexture" },
    gradientDirUp = { "gradientDirUp", "gradientDirDown", "gradientDirLeft", "gradientDirRight", "gradientDirection" },
    powerGradientDirUp = { "powerGradientDirUp", "powerGradientDirDown", "powerGradientDirLeft", "powerGradientDirRight", "powerGradientDirection" },
}
local BARS_TABLE_FIELDS = {
    barOutlineThickness = true, barOutlineLayer = true, barOutlineStrata = true, barOutlineTexture = true,
    barOutlineClassColor = true, barOutlineInside = true, slantedBarDirection = true,
}
-- What the Dispel and Purge borders show: their aura containers take it only from an aura refresh.
local AURA_BORDER_FIELDS = {
    dispelOutlineMode = true, dispelBorderTrigger = true, dispelBorderShowOn = true, purgeOutlineMode = true,
    barOutlineThickness = true, barOutlineLayer = true, highlightBorderThickness = true,
    hlPrioOrder = true, hlPrioEnabled = true, highlightPrioEnabled = true,
}
local OUTLINE_FONT_FIELDS = { boldText = true, noOutline = true, fontOutline = true }
-- Profiles may retain both unit and group spellings. Read/reset the whole
-- setting, but continue writing only the destination renderer's keys.
local NAME_FORMAT_KEYS = {
    "nameFormat", "shortenNames", "shortenNameMaxChars", "shortenNameClipSide", "shortenNameShowDots",
    "nameShortenEnabled", "nameMaxChars", "nameClipSide", "nameNoEllipsis", "shortenNameFrontMaskPx",
}
local NAME_FORMAT_FIELDS = {}
for _, key in ipairs(NAME_FORMAT_KEYS) do NAME_FORMAT_FIELDS[key] = true end
local UNIT_NAME_KEYS = { "nameFormat", "shortenNames", "shortenNameMaxChars", "shortenNameClipSide", "shortenNameShowDots" }
local GROUP_NAME_KEYS = { "nameFormat", "nameShortenEnabled", "nameMaxChars", "nameClipSide", "nameNoEllipsis" }
local FONT_COMPANIONS = {
    fontMonochrome = { "fontMonochrome", "fontSlug" },
    fontSlug = { "fontMonochrome", "fontSlug" },
    fontShadowOpacity = { "fontShadowOpacity", "fontShadowStrength" },
    fontShadowDistance = { "fontShadowDistance", "fontShadowStrength" },
    nameColorMode = { "nameColorMode", "nameClassColor", "nameColorR", "nameColorG", "nameColorB" },
    nameClassColor = { "nameColorMode", "nameClassColor", "nameColorR", "nameColorG", "nameColorB" },
    nameNpcClassColor = { "npcNameRed", "nameNpcClassColor", "npcNameColorR", "npcNameColorG", "npcNameColorB" },
    colorHealthTextByHealth = { "colorHealthTextByHealth", "healthTextColorR", "healthTextColorG", "healthTextColorB" },
    colorPowerTextByType = { "colorPowerTextByType", "powerTextColorByType", "powerTextColorR", "powerTextColorG", "powerTextColorB" },
}
FONT_COMPANIONS.npcNameRed = FONT_COMPANIONS.nameNpcClassColor

local function IsGroupScope(scope) return type(scope) == "string" and scope:sub(1, 3) == "gf_" end
local function ScopeConf(scope)
    if IsGroupScope(scope) then return M.GroupPage.Conf(scope:sub(4)) end
    return M.UnitPage.GetConf(scope)
end
-- A unit's own One color (Specs_Health): plain keys, set = own, unset = the All frames color general.unifiedBar*.
local OWN_HEALTH_COLOR = { healthBarColorR = "unifiedBarR", healthBarColorG = "unifiedBarG", healthBarColorB = "unifiedBarB" }
local function NaturalBarKey(key)
    return key == "healthBarTexture" or key == "healthBarBackgroundTexture" or key == "slantedBarDirection" or OWN_HEALTH_COLOR[key] ~= nil
end
local function BarTextureField(field) return field == "healthBarTexture" or field == "barTexture" end

local function OwnsBarKey(conf, key)
    local value = conf[key]
    if value == nil then return false end
    if OWN_HEALTH_COLOR[key] then return type(value) == "number" end
    if NaturalBarKey(key) then
        return type(value) == "string" and value ~= "" and (key ~= "slantedBarDirection" or value ~= "DEFAULT")
    end
    -- The group renderer uses the legacy background only under the current key's ownership and only when that key is absent.
    if key == "barBgTexture" then
        return conf.barBackgroundTexture == nil and M.GlobalPage.GroupEntryOwnsTextures(conf, "barBackgroundTexture")
    end
    if key == "barTexture" or key == "barBackgroundTexture" then
        return M.GlobalPage.GroupEntryOwnsTextures(conf, key)
    end
    if key:lower():find("gradient", 1, true) then return MSUF.UF.GradientKeyActive(conf, key) end
    return MSUF.UF.BarKeyOwned(conf, key)
end

local function OwnsFontKey(scope, conf, key)
    return MSUF.UF.FontKeyOwned(conf, key) and M.GlobalPage.FontFieldActive(scope, conf, key)
end

local function FontKeysForScope(scope, field)
    if OUTLINE_FONT_FIELDS[field] then
        return IsGroupScope(scope) and { "fontOutline" } or { "boldText", "noOutline" }
    end
    if NAME_FORMAT_FIELDS[field] then
        return NAME_FORMAT_KEYS
    end
    return FONT_COMPANIONS[field] or { field }
end

local function Customized(scope, conf, kind, field)
    if not conf then return false end
    if kind == "font" then
        for _, key in ipairs(FontKeysForScope(scope, field)) do
            if OwnsFontKey(scope, conf, key) then return true end
        end
        return false
    end
    local keys = BAR_COMPANIONS[field]
    if not keys then return OwnsBarKey(conf, field) end
    for _, key in ipairs(keys) do if OwnsBarKey(conf, key) then return true end end
    return false
end

function Overrides.HasNameFormat(scope, conf)
    return Customized(scope, conf, "font", "nameFormat")
end

local function RefreshTargetScope(scope, kind, field)
    if IsGroupScope(scope) then
        local group = scope:sub(4)
        M.GroupPage.QueueGF(group, kind == "font" and "font" or "visual")
        if field == "barOutlineThickness" or field == "barOutlineTexture" or field == "barOutlineClassColor"
            or field == "barOutlineInside" or field == "barOutlineColorA" or field == "barOutlineLayer" then
            M.RequestGeneralDomains("MSUF2_GROUP_BAR_STYLE", { barsScope = scope, barOutline = true, preview = true, applyAll = false })
        elseif field == "dispelOutlineMode" or field == "dispelBorderTrigger" or field == "dispelBorderShowOn" then
            M.RequestGeneralDomains("MSUF2_GROUP_BAR_STYLE", { barsScope = scope, dispelPurgeBorder = true, preview = true, applyAll = false })
        elseif field == "slantedBarDirection" then
            M.RequestGeneralDomains("MSUF2_GROUP_BAR_STYLE", { barsScope = scope, roundedBars = true, preview = true, applyAll = false })
        end
        M.GroupPage.RefreshGFPreview(group)
        return
    end
    if kind == "font" then
        M.GlobalPage.ApplyFontsFor(scope, "MSUF2_UNIT_FONT_STYLE")
        M.RequestUnitDomains(scope, "MSUF2_UNIT_FONT_STYLE", { text = true, fonts = true, preview = true })
        return
    end
    -- A reset or copy that turns the Dispel border on gives the frame its Aura sensor before the refresh.
    if field == "dispelOutlineMode" then M.GlobalBarsParts.EnsureUnitFrameAuraSensorsForScope(scope) end
    M.RequestUnitDomains(scope, "MSUF2_UNIT_BAR_STYLE", { applyUnit = true, preview = true })
    if AURA_BORDER_FIELDS[field] then
        M.RequestGeneralDomains("MSUF2_UNIT_BAR_STYLE", { barsScope = scope, dispelPurgeBorder = true })
    elseif field == "slantedBarDirection" then
        M.RequestGeneralDomains("MSUF2_UNIT_BAR_STYLE", { barsScope = scope, roundedBars = true })
    end
end

-- One refresh after a copy of many settings: what RefreshTargetScope asks per field, each domain once.
local function RefreshCopied(scope, font, bar)
    if IsGroupScope(scope) then
        local group = scope:sub(4)
        if font then M.GroupPage.QueueGF(group, "font") end
        if bar then
            M.GroupPage.QueueGF(group, "visual")
            M.RequestGeneralDomains("MSUF2_GROUP_BAR_STYLE", { barsScope = scope, barOutline = true, dispelPurgeBorder = true,
                roundedBars = true, preview = true, applyAll = false })
        end
        M.GroupPage.RefreshGFPreview(group)
        return
    end
    if font then RefreshTargetScope(scope, "font") end
    if bar then
        M.RequestUnitDomains(scope, "MSUF2_UNIT_BAR_STYLE", { applyUnit = true, preview = true })
        M.RequestGeneralDomains("MSUF2_UNIT_BAR_STYLE", { barsScope = scope, dispelPurgeBorder = true, roundedBars = true })
    end
end

local function ResetBarField(dest, key)
    if NaturalBarKey(key) then
        dest[key] = nil
    elseif key == "barTexture" or key == "barBackgroundTexture" or key == "barBgTexture" then
        M.GlobalPage.SetBarKeyOwner(dest, key, false)
        if dest.barTextureOverride == true and not dest.hlOverride then
            local other = key == "barTexture" and "barBackgroundTexture" or "barTexture"
            -- A copied texture without a per-field flag still relies on the shared switch.
            if not Customized(nil, dest, "bar", other) then dest.barTextureOverride = nil end
        end
    elseif key == "powerGradientDirection" or OwnsBarKey(dest, key) or type(dest.barStyle) == "table" and dest.barStyle[key] then
        M.GlobalPage.SetBarKeyOwner(dest, key, false)
    end
end

local function TransferBarKey(dest, source, key)
    -- Copy a legacy-only background to the key whose flag the group renderer reads.
    local from = key == "barBackgroundTexture" and source and source[key] == nil and "barBgTexture" or key
    local own = source and OwnsBarKey(source, from)
    if NaturalBarKey(key) then
        dest[key] = own and source[key] or nil
    elseif own then
        dest[key] = M.DeepCopy(source[from])
        M.GlobalPage.SetBarKeyOwner(dest, key, true)
    else
        ResetBarField(dest, key)
    end
end

local function TransferBarTexture(destScope, dest, sourceScope, source)
    local srcKey = source and (IsGroupScope(sourceScope) and "barTexture" or "healthBarTexture")
    local own = source and OwnsBarKey(source, srcKey)
    if IsGroupScope(destScope) then
        if own then
            dest.barTexture = source[srcKey]
            M.GlobalPage.SetBarKeyOwner(dest, "barTexture", true)
        else
            ResetBarField(dest, "barTexture")
        end
    else
        dest.healthBarTexture = own and source[srcKey] or nil
    end
end

local function ReadOutlineValue(scope, conf)
    if IsGroupScope(scope) then
        local v = conf.fontOutline
        if v == "" or v == "NONE" then return "NONE" end
        if v == "THICKOUTLINE" then return "THICKOUTLINE" end
        return "OUTLINE"
    end
    if conf.noOutline then return "NONE" end
    if conf.boldText then return "THICKOUTLINE" end
    return "OUTLINE"
end

local function WriteOutlineValue(scope, dest, value)
    if IsGroupScope(scope) then
        dest.fontOutline = value
        M.GlobalPage.SetFontKeyOwner(dest, "fontOutline", true)
    else
        dest.boldText = value == "THICKOUTLINE"
        dest.noOutline = value == "NONE"
        M.GlobalPage.SetFontKeyOwner(dest, "boldText", true)
        M.GlobalPage.SetFontKeyOwner(dest, "noOutline", true)
    end
end

local function ReadNameFormat(names)
    local format = MSUF.UFText.ResolveNameFormat(M.GlobalPage.FontScopeGet("nameFormat"))
    return format or (names.Enabled() and "CUT" or "FULL"), names.Chars(), names.Side(), names.NoEllipsis()
end
-- Format, length, side and dots as the frame's own rows read them: what it does not own comes from All frames.
local function ReadNameFormatBundle(scope)
    local parts = M.GlobalFontsParts
    return M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)(ReadNameFormat, IsGroupScope(scope) and parts.GroupName or parts.UnitName)
end

-- A format without a limit does not use the length, side and dots: a write leaves the saved ones alone, as the format's row does.
local function NameLimit(mode) return mode ~= "FULL" and mode ~= "ABBREV" end

local function WriteNameFormatBundle(scope, dest, mode, maxChars, clipSide, noEllipsis)
    local group, limit = IsGroupScope(scope), NameLimit(mode)
    dest.nameFormat = mode
    dest[group and "nameShortenEnabled" or "shortenNames"] = mode == "CUT" or mode == "ABBREV_CUT"
    if limit and group then
        dest.nameMaxChars, dest.nameClipSide, dest.nameNoEllipsis = maxChars, clipSide, noEllipsis
    elseif limit then
        dest.shortenNameMaxChars, dest.shortenNameClipSide, dest.shortenNameShowDots = maxChars, clipSide, not noEllipsis
    end
    for i, k in ipairs(group and GROUP_NAME_KEYS or UNIT_NAME_KEYS) do
        if limit or i <= 2 then M.GlobalPage.SetFontKeyOwner(dest, k, true) end
    end
end

local function ResetFontField(scope, dest, field)
    if field == "fontFamily" then
        dest.fontFamily = nil
        M.GlobalPage.SetFontKeyOwner(dest, field, nil)
        return
    end
    for _, key in ipairs(FontKeysForScope(scope, field)) do
        if MSUF.UF.FontKeyOwned(dest, key) or type(dest.fontStyle) == "table" and dest.fontStyle[key] == true then
            M.GlobalPage.SetFontKeyOwner(dest, key, false)
        end
    end
end

-- Outside its own editor scope the font model answers for Raid when asked about Mythic Raid.
local function NameColorMode(scope)
    return M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)(M.GlobalPage.FontTextColorModeGetFor, scope, "name")
end

-- A custom mode owns the full tint, including unsaved channels (white). Copy
-- these as a unit so old destination RGB cannot bleed into a sparse profile.
local TEXT_TINT = {
    nameColorMode = "name", nameClassColor = "name",
    nameNpcClassColor = "npc", npcNameRed = "npc",
    colorHealthTextByHealth = "hp", colorPowerTextByType = "power", powerTextColorByType = "power",
}
local function OwnedTint(scope, conf, field)
    local kind = TEXT_TINT[field]
    if not kind then return end
    local keys = M.GlobalFontsParts.CustomTextColors[kind]
    if kind == "power" and conf.powerTextColorByType ~= nil and OwnsFontKey(scope, conf, "powerTextColorByType") then
        return keys, conf.powerTextColorByType, kind
    end
    if OwnsFontKey(scope, conf, keys[1]) then return keys, conf[keys[1]], kind end
end
local function CopyTint(dest, sourceScope, source, field, shared)
    local keys, mode, kind = OwnedTint(sourceScope, source, field)
    if not keys then return end
    if shared then dest[keys[1]] = mode end
    if mode ~= "CUSTOM" then return end
    local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", sourceScope)
    dest[keys[2]], dest[keys[3]], dest[keys[4]] = invoke(M.GlobalFontsParts.CustomTextColorRGB, sourceScope, kind)
    if not shared then
        for i = 2, 4 do M.GlobalPage.SetFontKeyOwner(dest, keys[i], true) end
    end
end

local function TransferFont(destScope, sourceScope, source, field, into)
    local dest = into or ScopeConf(destScope)
    -- These read the source's raw keys as a whole value; a source that inherits them gives an inheriting destination.
    local bundle = field == "fontFamily" or OUTLINE_FONT_FIELDS[field] or NAME_FORMAT_FIELDS[field]
        or field == "nameColorMode" or field == "nameClassColor"
    if not source or bundle and not Customized(sourceScope, source, "font", field) then
        ResetFontField(destScope, dest, field)
    elseif OUTLINE_FONT_FIELDS[field] then
        WriteOutlineValue(destScope, dest, ReadOutlineValue(sourceScope, source))
    elseif NAME_FORMAT_FIELDS[field] then
        WriteNameFormatBundle(destScope, dest, ReadNameFormatBundle(sourceScope))
    elseif field == "nameColorMode" or field == "nameClassColor" then
        local mode = NameColorMode(sourceScope)
        dest.nameColorMode = mode
        M.GlobalPage.SetFontKeyOwner(dest, "nameColorMode", true)
        if not IsGroupScope(destScope) then
            dest.nameClassColor = mode == "CLASS"
            M.GlobalPage.SetFontKeyOwner(dest, "nameClassColor", true)
        end
        if mode == "CUSTOM" then
            -- A channel the source never saved paints white: the whole color travels, never a tint left on the destination.
            dest.nameColorR, dest.nameColorG, dest.nameColorB = M.GlobalFontsParts.CustomNameColorRGB(sourceScope)
            for _, ch in ipairs({ "nameColorR", "nameColorG", "nameColorB" }) do M.GlobalPage.SetFontKeyOwner(dest, ch, true) end
        end
    else
        for _, key in ipairs(FontKeysForScope(destScope, field)) do
            if OwnsFontKey(sourceScope, source, key) then
                dest[key] = M.DeepCopy(source[key])
                M.GlobalPage.SetFontKeyOwner(dest, key, true)
            else
                M.GlobalPage.SetFontKeyOwner(dest, key, false)
            end
        end
        CopyTint(dest, sourceScope, source, field)
    end
    if not into then RefreshTargetScope(destScope, "font", field) end
end

-- Match the border compilers. Only groups read the legacy highlight, after the shared primary key.
local function BorderValues(scope, conf, finalOutline)
    local general, bars = M.GlobalPage.G(), M.GlobalPage.Bars()
    local scoped = MSUF.UF.ConfigScopedValue
    local group = IsGroupScope(scope)
    local outline = tonumber(scoped(conf, bars, "barOutlineThickness")) or (group and 2 or general.useBarBorder == false and 0 or 1)
    if group then outline = math.max(0, math.min(8, math.floor(outline + 0.5))) end
    local highlight = scoped(conf, general, "highlightBorderThickness")
    if highlight == nil then
        if group then highlight = scoped(conf, general, "hlAggroSize") else highlight = bars.highlightBorderThickness end
    end
    return outline, tonumber(highlight) or finalOutline or outline
end
Overrides.BorderValues = BorderValues

local function StoreThickness(dest, key, value, inherited)
    local own = value ~= inherited
    dest[key] = own and value or nil
    M.GlobalPage.SetBarKeyOwner(dest, key, own or nil)
end

-- Resolve inheritance against the final outline. A zero fallback still needs a local highlight of one.
function Overrides.SetBorders(scope, dest, outline, highlight)
    if outline then outline = math.max(0, math.min(8, math.floor(outline + 0.5))) end
    local finalOutline = outline or BorderValues(scope, dest)
    local inherited, fallback = BorderValues(scope, nil, finalOutline)
    if outline then StoreThickness(dest, "barOutlineThickness", outline, inherited) end
    if not highlight then return end
    highlight = math.max(1, math.min(30, math.floor(highlight + 0.5)))
    for _, key in ipairs(BAR_COMPANIONS.highlightBorderThickness) do
        StoreThickness(dest, key, highlight, fallback)
    end
end

-- Before scope's Health gradient strength or direction changes: Power that borrows it (an older profile) keeps what it shows.
local function FreezePowerGradient(scope, field)
    if field ~= "gradientStrength" and field ~= "gradientDirUp" then return end
    M.EditorSpecs.Bars.Invoker(scope)(M.GlobalBarsParts.FreezePowerGradientScope, field == "gradientStrength" and "strength" or "direction")
end

-- into: the destination's conf in a private profile (the Copy window's count and picture): written there, nothing refreshed.
local function Transfer(destScope, sourceScope, source, kind, field, into)
    if kind == "font" then return TransferFont(destScope, sourceScope, source, field, into) end
    local dest = into or ScopeConf(destScope)
    if BarTextureField(field) then
        TransferBarTexture(destScope, dest, sourceScope, source)
        if not into then RefreshTargetScope(destScope, "bar", field) end
        return
    end
    if not into then FreezePowerGradient(destScope, field) end
    local keys = BAR_COMPANIONS[field]
    if source and (field == "highlightBorderThickness" or field == "barOutlineThickness") then
        local outline, highlight = BorderValues(sourceScope, source)
        Overrides.SetBorders(destScope, dest, field == "barOutlineThickness" and outline, field == "highlightBorderThickness" and highlight)
    elseif keys then
        for _, key in ipairs(keys) do TransferBarKey(dest, source, key) end
    else
        TransferBarKey(dest, source, field)
    end
    if not into then RefreshTargetScope(destScope, "bar", field) end
end

--- The chip of All frames: the frame follows All frames again for this setting.
function Overrides.UseAllFrames(scope, kind, field) Transfer(scope, nil, nil, kind, field) end

local function Same(a, b)
    if a == b or type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
-- Compare and promote through the same All frames key.
local function SharedBarKey(key)
    if key == "healthBarBackgroundTexture" or key == "barBgTexture" then return "barBackgroundTexture" end
    return OWN_HEALTH_COLOR[key] or key
end
local function SharedValue(g, key)
    if BarTextureField(key) then return g.barTexture end
    local shared = BARS_TABLE_FIELDS[key] and M.GlobalPage.Bars() or g
    return shared[SharedBarKey(key)]
end
function Overrides.CompareField(scope, kind, field)
    local conf, g = ScopeConf(scope), M.GlobalPage.G()
    if not conf then return end
    if kind == "font" then
        if field == "fontFamily" then return conf.fontFamily, M.GlobalPage.SharedFontValue() end
        if OUTLINE_FONT_FIELDS[field] then return ReadOutlineValue(scope, conf), ReadOutlineValue("shared", g) end
        return conf[field], g[field]
    end
    if BarTextureField(field) then field = IsGroupScope(scope) and "barTexture" or "healthBarTexture" end
    return conf[field], SharedValue(g, field)
end
local function OwnsOther(scope, conf, g, kind, field)
    if kind == "font" then
        -- The family picker has a dedicated Global Font entry. Any named face
        -- is an explicit choice, even if it matches the current global face.
        if field == "fontFamily" then return true end
        if OUTLINE_FONT_FIELDS[field] then return ReadOutlineValue(scope, conf) ~= ReadOutlineValue("shared", g) end
        if NAME_FORMAT_FIELDS[field] then
            local mode, chars, side, noDots = ReadNameFormatBundle(scope)
            return mode ~= (MSUF.UFText.ResolveNameFormat(g.nameFormat) or (M.GlobalPage.DB().shortenNames and "CUT" or "FULL"))
                or chars ~= (tonumber(g.shortenNameMaxChars) or 6) or noDots ~= (g.shortenNameShowDots == false)
                or side ~= (g.shortenNameClipSide or (IsGroupScope(scope) and "RIGHT" or "LEFT"))
        end
        if TEXT_TINT[field] then
            local keys, mode = OwnedTint(scope, conf, field)
            if mode == "CUSTOM" then
                -- Group looks can pin the mode alone. Its RGB still belongs to this exact frame.
                if g[keys[1]] ~= "CUSTOM" then return true end
                for i = 2, 4 do
                    local key = keys[i]
                    if MSUF.UF.Clamp01(conf[key], 1) ~= MSUF.UF.Clamp01(g[key], 1) then return true end
                end
                return false
            end
        end
        for _, key in ipairs(FontKeysForScope(scope, field)) do
            if OwnsFontKey(scope, conf, key) and not Same(conf[key], g[key]) then return true end
        end
        return false
    end
    for _, key in ipairs(BAR_COMPANIONS[field] or { field }) do
        if OwnsBarKey(conf, key) and not Same(conf[key], SharedValue(g, key)) then return true end
    end
    return false
end
--- How a frame holds a bar or text setting: nil (it follows All frames), "same" (it owns the All frames value) or "own" (another
--- value). A key without an All frames counterpart counts as another value, so nothing equal-looking is ever released by mistake.
function Overrides.FrameValue(scope, kind, field)
    if BarTextureField(field) then field = IsGroupScope(scope) and "barTexture" or "healthBarTexture" end
    local conf = ScopeConf(scope)
    if not Customized(scope, conf, kind, field) then return nil end
    return OwnsOther(scope, conf, M.GlobalPage.G(), kind, field) and "own" or "same"
end
-- Whether a frame owns any bar or text value, read key by key from the keys it holds (a field is own only through one of its
-- keys): the list dots look no further on a frame that owns none. An older profile's whole-frame flag holds every key.
local UNFLAGGED_KEYS = { "healthBarTexture", "healthBarBackgroundTexture", "slantedBarDirection", "healthBarColorR",
    "healthBarColorG", "healthBarColorB", "barTexture", "barBackgroundTexture", "barBgTexture" }
local function OwnsFlagged(scope, flags, kind)
    if type(flags) ~= "table" then return false end
    for key, flag in pairs(flags) do
        if flag == true and Overrides.FrameValue(scope, kind, key) == "own" then return true end
    end
    return false
end
function Overrides.OwnsAny(scope)
    local conf = ScopeConf(scope)
    if not conf then return false end
    if conf.hlOverride == true or conf.fontOverride == true then return true end
    if OwnsFlagged(scope, conf.barStyle, "bar") or OwnsFlagged(scope, conf.fontStyle, "font") then return true end
    for _, key in ipairs(UNFLAGGED_KEYS) do
        if OwnsBarKey(conf, key) and Overrides.FrameValue(scope, "bar", key) == "own" then return true end
    end
    return false
end

-- Promotes one frame's customized bar or text setting directly into Frame Defaults
-- and clears that frame's local override so it inherits the new default cleanly.
local function PromoteToDefault(sourceScope, kind, field)
    local source = ScopeConf(sourceScope)
    if not source then return end
    local GP = M.GlobalPage
    local g, bars = GP.G(), GP.Bars()
    if kind == "font" then
        local family
        if field == "fontFamily" then
            if not OwnsFontKey(sourceScope, source, field) then return end
            family = source.fontFamily
        elseif OUTLINE_FONT_FIELDS[field] then
            local val = ReadOutlineValue(sourceScope, source)
            g.boldText = val == "THICKOUTLINE"
            g.noOutline = val == "NONE"
        elseif NAME_FORMAT_FIELDS[field] then
            local mode, maxChars, clipSide, noEllipsis = ReadNameFormatBundle(sourceScope)
            g.nameFormat = mode
            GP.DB().shortenNames = mode == "CUT" or mode == "ABBREV_CUT"
            if NameLimit(mode) then
                maxChars = math.max(maxChars, M.GlobalFontsParts.UnitName.MIN)
                g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = maxChars, clipSide, not noEllipsis
            end
        elseif field == "nameColorMode" or field == "nameClassColor" then
            local mode = NameColorMode(sourceScope)
            g.nameColorMode = mode
            g.nameClassColor = mode == "CLASS"
            if mode == "CUSTOM" then
                g.nameColorR, g.nameColorG, g.nameColorB = M.GlobalFontsParts.CustomNameColorRGB(sourceScope)
            end
        else
            for _, key in ipairs(FontKeysForScope(sourceScope, field)) do
                if key ~= "powerTextColorByType" and OwnsFontKey(sourceScope, source, key) then g[key] = M.DeepCopy(source[key]) end
            end
            CopyTint(g, sourceScope, source, field, true)
        end
        ResetFontField(sourceScope, source, field)
        if family then
            M.UnitEditorRows.ScopedInvoker("editorFontScope", "shared")(M.GlobalFontsParts.Rows.family.set, family)
        else
            GP.ApplyFontsFor("shared", "MSUF2_APPLY_DEFAULT_FONT")
        end
        if NAME_FORMAT_FIELDS[field] then
            M.UnitEditorRows.ScopedInvoker("editorFontScope", "shared")(M.GlobalFontsParts.ApplyNameShortening, "MSUF2_APPLY_DEFAULT_FONT")
        end
        M.GroupPage.QueueGF(nil, "font")
        M.GroupPage.RefreshGFPreview()
        return
    end
    if BarTextureField(field) then
        local srcKey = IsGroupScope(sourceScope) and "barTexture" or "healthBarTexture"
        if OwnsBarKey(source, srcKey) then
            M.FrameDefaultsOwn.Follow("general.barTexture")
            g.barTexture = source[srcKey]
        end
        ResetBarField(source, srcKey)
    else
        FreezePowerGradient(sourceScope, field)
        local keys = BAR_COMPANIONS[field] or { field }
        for _, key in ipairs(keys) do
            if OwnsBarKey(source, key) then
                local shared = BARS_TABLE_FIELDS[key] and bars or g
                local sharedKey = SharedBarKey(key)
                if sharedKey == "barBackgroundTexture" then M.FrameDefaultsOwn.Follow("general.barBackgroundTexture") end
                GP.ScopeWrite("shared", "hlOverride", shared, sharedKey, M.DeepCopy(source[key]))
            end
        end
        for _, key in ipairs(keys) do ResetBarField(source, key) end
    end
    -- Every frame that follows All frames and now shows the Dispel border gets its Aura sensor.
    if field == "dispelOutlineMode" then M.GlobalBarsParts.EnsureUnitFrameAuraSensorsForScope("shared") end
    -- The texture and outline work below does not paint gradient, gloss or health loss on the unit frames.
    local lower = field:lower()
    local visual = lower:find("gradient", 1, true) or lower:find("gloss", 1, true) or lower:find("tempmaxhealth", 1, true)
    M.RequestGeneralDomains("MSUF2_APPLY_DEFAULT_BAR", {
        preview = true, applyAll = false, bars = true, barOutline = true, visual = visual and true or nil,
        roundedBars = field == "slantedBarDirection",
        dispelPurgeBorder = field == "dispelOutlineMode" or field == "dispelBorderTrigger" or field == "dispelBorderShowOn" or field == "purgeOutlineMode",
        barsScope = "shared",
    })
    -- The All frames One color repaints every frame that follows it, as its own row does (ModeColor).
    if field == "healthBarColor" then M.ColorsPage.ApplyUnitframeColorWithReload() end
    M.GroupPage.QueueGF(nil, "visual")
    M.GroupPage.RefreshGFPreview()
end

-- Cross-scope Copy popup listing every supported Unitframe AND Party/Raid scope.
local function BuildCopyCategories()
    local categories = {}
    local unitMod = M.EditorShell.Module("unitframes")
    for _, tab in ipairs(unitMod and unitMod.adapter.ScopeTabs() or {}) do
        if tab.value ~= "all frames" then
            categories[#categories + 1] = { key = tab.value, label = tab.text }
        end
    end
    for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES or {}) do
        categories[#categories + 1] = { key = "gf_" .. tab.value, label = tab.text }
    end
    return categories
end

-- Whether target (a unit scope or "gf_<group>") has this bar or text setting of another frame; declarations caches the
-- resolved row per target. A frame that is off still has its settings (the single-setting copy greys it on its own).
-- hidden: the controls target never lists. The Copy window passes it and takes every other row the target has, also under a
-- switch that is off there: the switch travels in the same copy.
local function TakesSetting(setting, kind, field, target, declarations, hidden)
    if BarTextureField(field) then return true end
    if field == "barBackgroundTexture" then return IsGroupScope(target) end
    if field == "healthBarBackgroundTexture" then return not IsGroupScope(target) end
    if field == "purgeOutlineMode" then return target == "target" or target == "focus" end
    -- Group frames keep their own One color (gfUnified*).
    if field == "healthBarColor" then return not IsGroupScope(target) end
    if kind == "font" and (OUTLINE_FONT_FIELDS[field] or NAME_FORMAT_FIELDS[field]
        or field == "nameColorMode" or field == "nameClassColor") then return true end
    local decl = declarations[target]
    if decl == nil then
        local scope = IsGroupScope(target) and target:sub(4) or target
        local excluded = hidden or M.EditorSpecs.HiddenOn(scope)
        local resolve = not excluded[setting.control] and M.EditorSpecs.Row(setting, target)
        decl = resolve and M.EditorSpecs.Resolve(resolve, { ctx = { key = setting.page, refreshers = {} },
            unit = target, scope = target, setting = setting, width = 280 }) or false
        declarations[target] = decl
    end
    if hidden then return decl end
    return decl and M.EditorSpecs.Gate(decl, target, nil, true)
end

-- The Copy window between a unit frame and a group (Party, Raid, Mythic raid): the bar and text settings this file moves
-- between frames, one by one. Gradient strength and direction stay out: moving them re-links the destination's power
-- gradient in the saved profile (FreezePowerGradientScope), which a private profile cannot follow.
-- CopyPlan settles both thicknesses once, after all selected fields have moved.
local CROSS_SKIP = { gradientStrength = true, gradientDirUp = true, barOutlineThickness = true, highlightBorderThickness = true }
local crossFields = {}
--- Every bar ("bar") and text ("font") setting of scope ("player", "gf_party", ...) as { setting, kind, field }.
function Overrides.CrossFields(scope)
    local list = crossFields[scope]
    if list then return list end
    list = {}
    local group = IsGroupScope(scope)
    local mod = M.EditorShell.Module(group and "groupframes" or "unitframes")
    local seen = {}
    for _, part in ipairs(mod.adapter.Parts(group and scope:sub(4) or scope)) do
        for _, setting in ipairs(part.settings) do
            local kind = setting.barField and "bar" or setting.fontField and "font" or nil
            local field = setting.barField or setting.fontField
            if kind and not CROSS_SKIP[field] and not seen[kind .. field] then
                seen[kind .. field] = true
                list[#list + 1] = { setting = setting, kind = kind, field = field }
            end
        end
    end
    crossFields[scope] = list
    return list
end
--- Moves the settings of kinds ({ bar = true, font = true }) from sourceScope to destScope that destScope has. into: the
--- destination's conf in a private profile (nothing refreshed); nil writes the saved one. declarations: the caller's
--- cache of resolved rows (setting -> target -> row). Returns how many it moved. The saved copy refreshes the
--- destination once at the end, not per setting; settle() runs after the writes, before that refresh.
function Overrides.CrossCopy(sourceScope, destScope, kinds, into, declarations, settle)
    local source, moved = ScopeConf(sourceScope), 0
    local dest, font, bar = into or ScopeConf(destScope), false, false
    local hidden = M.EditorSpecs.HiddenOn(IsGroupScope(destScope) and destScope:sub(4) or destScope)
    for _, item in ipairs(Overrides.CrossFields(sourceScope)) do
        local known = declarations[item.setting]
        if not known then
            known = {}
            declarations[item.setting] = known
        end
        if kinds[item.kind] and TakesSetting(item.setting, item.kind, item.field, destScope, known, hidden) then
            Transfer(destScope, sourceScope, source, item.kind, item.field, dest)
            moved = moved + 1
            if item.kind == "font" then font = true else bar = true end
        end
    end
    if settle then settle() end
    if not into and moved > 0 then RefreshCopied(destScope, font, bar) end
    return moved
end

-- Slot sizes are projected All frames fields. Use their own setters, never change the projection or its default.
local function CopyValue(state, scope)
    local kind, field = state.kind, state.field
    if state.slot then return M.FrameDefaultsOwn.SlotSize(scope, state.slot, field) end
    if field == "barOutlineThickness" or field == "highlightBorderThickness" then
        local outline, highlight = BorderValues(scope, ScopeConf(scope))
        return field == "barOutlineThickness" and outline or highlight
    end
    local current, common = Overrides.CompareField(scope, kind, field)
    if Overrides.FrameValue(scope, kind, field) then return current end
    return common
end
local function CopyInto(state, dst, src)
    if not state.slot then return Transfer(dst, src, ScopeConf(src), state.kind, state.field) end
    local value = CopyValue(state, src)
    if IsGroupScope(dst) then
        M.GroupPage.Set(dst:sub(4), state.field, value, "font")
    else
        local reason = state.slot == "hp" and "MSUF2_HP_SLOT_SIZE" or "MSUF2_POWER_SLOT_SIZE"
        M.UnitPage.SetNumber(dst, state.field, value, reason, { text = true, fonts = true, preview = true })
    end
    M.FrameDefaultsOwn.Wrote(M.FrameDefaultsOwn.Of(state.setting, state.scope).pushed)
end
local function CreateStyleCopy(ui)
    local state = { selected = {}, categories = BuildCopyCategories(), declarations = {} }
    local function Takes(target) return TakesSetting(state.setting, state.kind, state.field, target, state.declarations) end
    -- Whether a destination can take the copy, and the reason it greys when it cannot (UX12 C8-29).
    local function Available(target, reverse)
        if target == state.scope then return false, M.Tr(reverse and "Destination" or "Copies from this frame.") end
        if not M.EditorSpecs.FrameOn(target) then return false, M.Tr("Frame is off") end
        if state.slot then
            if target == "gf_priority" then return false, M.Tr("Not available on this frame.") end
            return true
        end
        if Takes(target) then
            if reverse and Overrides.FrameValue(target, state.kind, state.field) ~= "own" then return false, M.Tr("All frames") end
            return true
        end
        return false, M.Tr("Not available on this frame.")
    end
    state.popup = M.CopyDialog.Fixed({
        selected = state.selected, targets = state.categories, available = Available,
        setting = function()
            local label = state.setting.localizedLabel and state.setting.label or M.Tr(state.setting.label)
            if state.slot then return M.Tr(state.slot == "hp" and "Health text" or "Power text") .. " · " .. label end
            return label
        end,
        value = function(scope) return M.FrameDefaultsOwn.DisplayValue(CopyValue(state, scope)) end,
        scope = function() return state.scope end,
        run = function(api, source)
            if M.BlockCombatAction() or not state.allowed() or ScopeConf(state.scope) ~= state.source then
                api.Hide()
                return
            end
            if source then
                if not Available(source, true) then return end
                M.RunWithHistory(M.Format("Copy from %s", M.CopyPlan.Label(source:gsub("^gf_", ""))),
                    "style-copy:" .. state.kind .. ":" .. state.field, function()
                        CopyInto(state, state.scope, source)
                    end)
                api.Hide()
                ui:RefreshSelection()
                return
            end
            local targets = {}
            for _, item in ipairs(state.categories) do
                if state.selected[item.key] and Available(item.key) then targets[#targets + 1] = item.key end
            end
            if #targets == 0 then return end
            M.RunWithHistory(M.Format("Copy %s to…", M.Tr(state.setting.label)), "style-copy:" .. state.kind .. ":" .. state.field, function()
                for _, target in ipairs(targets) do CopyInto(state, target, state.scope) end
            end)
            api.Hide()
            ui:RefreshSelection()
        end })
    return state
end

local function OpenStyleCopy(ui, anchor, setting, scope, kind, field, allowed)
    local state = ui.styleCopy or CreateStyleCopy(ui)
    ui.styleCopy = state
    local popup = state.popup.GetPopup()
    if popup and popup:IsShown() then
        state.popup.Hide()
        if state.anchor == anchor then return end
    end
    wipe(state.selected)
    wipe(state.declarations)
    state.scope, state.source, state.setting = scope, ScopeConf(scope), setting
    state.kind, state.field, state.anchor, state.allowed = kind, field, anchor, allowed
    state.slot = kind == "slot" and M.FrameDefaultsOwn.SlotKind(setting) or nil
    state.popup.Show(anchor)
end

local ORANGE = { 0.98, 0.74, 0.26, 0.95 }
local TIPS = {
    bar = "Click: this frame follows All frames again. Right-click: Set in All frames or Copy to…",
    pushed = "Click: this frame follows All frames again. Right-click: show it in All frames.",
    value = "Click: this frame follows All frames again.",
}
TIPS.font = TIPS.bar
-- The arrow of a way back with its caption, on a row's title line.
local function BackButton(parent)
    local T = M.Theme
    local link = CreateFrame("Button", nil, parent)
    link:SetHeight(Heights.buttonCompact)
    local icon = link:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(T.media.historyUndo)
    icon:SetDesaturated(true)
    icon:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3], 1)
    icon:SetSize(12, 12)
    icon:SetPoint("LEFT", link, "LEFT", 0, 0)
    local caption = T.Font(link, "GameFontHighlightSmall", "", ORANGE, "control")
    caption:SetPoint("LEFT", icon, "RIGHT", 3, 0)
    link._msuf2Label, link._msuf2IconWidth = caption, 15
    link:SetScript("OnEnter", function() caption:SetTextColor(1, 1, 1, 1) end)
    link:SetScript("OnLeave", function() caption:SetTextColor(ORANGE[1], ORANGE[2], ORANGE[3], ORANGE[4]) end)
    return link
end
-- The All frames button of a frame page's own row, or of a tile group (EditorTiles): a click takes the All frames value back,
-- a right-click runs More (nil: none).
function Overrides.AllFramesButton(parent, Back, More, tip)
    local link = BackButton(parent)
    link:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    link._msuf2Captions = { M.Tr("Use All frames"), M.Tr("All frames") }
    M.Theme.SetTranslatedText(link._msuf2Label, link._msuf2Captions[1])
    link:SetScript("OnClick", function(_, button)
        if button ~= "RightButton" then return Back() end
        if More then More() end
    end)
    M.AddTooltip(link, "Use All frames", tip, { hook = true })
    return link
end
-- The orange dot of an own value: a frame page's list row (UnitEditorHomes) and a tile group (EditorTiles).
function Overrides.OwnDot(parent)
    local dot = parent:CreateTexture(nil, "OVERLAY")
    dot:SetTexture(M.Theme.media.switchKnob)
    dot:SetVertexColor(ORANGE[1], ORANGE[2], ORANGE[3], 1)
    dot:SetSize(8, 8)
    return dot
end
-- The button's width: its caption when room has it, else the short one ("All frames"; the tooltip keeps the full sentence), else
-- the icon alone (the row keeps its height).
function Overrides.FitAllFramesButton(button, room)
    local caption, captions = button._msuf2Label, button._msuf2Captions
    local full, fits
    for i = 1, captions and #captions or 1 do
        if captions then M.Theme.SetTranslatedText(caption, captions[i]) end
        full = button._msuf2IconWidth + math.ceil(caption:GetStringWidth() or 0) + 2
        fits = room == nil or room >= full
        if fits then break end
    end
    caption:SetShown(fits)
    button:SetWidth(fits and full or button._msuf2IconWidth)
end
local function ChoiceText(values, value)
    for _, item in ipairs(values()) do
        if item.value == value then return item.text end
    end
    return tostring(value)
end
-- A list that is browsed (decl.back, the list's values: the fonts): once its choice changed, the choice the visit began with stands
-- on the row's title line, and a click returns to it as any other choice. Kept for the session and the profile, never saved.
function Overrides.WireBack(holder, widget, values, ctx, ui, setting, enabled)
    local link
    local function Refresh()
        local starts = ui.choiceStarts or {}
        ui.choiceStarts = starts
        local start, value = starts[setting.key], widget._msuf2CommandAction.get()
        if not start or start.profile ~= MSUF_DB then
            start = { profile = MSUF_DB, value = value }
            starts[setting.key] = start
        end
        local on = value ~= start.value and enabled()
        if on and not link then
            link = BackButton(holder)
            link:SetFrameLevel(holder:GetFrameLevel() + 8)
            link:SetScript("OnClick", function() widget._msuf2OnValueChanged(starts[setting.key].value) end)
            M.AddTooltip(link, "Undo", function() return starts[setting.key].text end, { hook = true })
            M.MarkRuntimeControlComponent(link, widget)
            holder.backLink = link
        end
        if not link then return end
        link:SetShown(on)
        if not on then return end
        start.text = start.text or ChoiceText(values, start.value)
        link._msuf2Label:SetText(start.text)
        Overrides.FitAllFramesButton(link, M.UnitEditorRows.TitleButton(holder, widget, link))
    end
    holder.RefreshBack = Refresh
    M.TrackRefresh(ctx, Refresh)
end
-- A frame page's row with an All frames counterpart (FrameDefaultsOwn.Of). While the frame owns the value: an orange mark at the
-- row's left and the All frames button on its title line; a bar or text row's right-click shows Set in All frames and Copy to
-- below it. A row that follows, or holds the All frames value itself, shows nothing. tile: a tile row (EditorTiles), whose
-- group carries the mark and the button; the row only keeps its state.
function Overrides.StyleActions(holder, widget, ui, setting, scope, enabled, tile)
    local Own = M.FrameDefaultsOwn
    local of = Own.Of(setting, scope)
    if not of or holder:GetHeight() <= 1 then return end
    local kind, field = of.kind, of.field
    local slot = of.pushed and Own.SlotKind(setting)
    if slot then kind, field = "slot", of.pushed.id end
    local height = holder:GetHeight()
    local function Available() return Own.Side(setting, scope) == true and enabled() end
    local function LayoutMore(room)
        local w, x, y = holder:GetWidth(), 0, 0
        for _, button in ipairs({ holder.styleCopy, holder.styleApplyAll }) do
            local label = button._msuf2Label
            -- Regular buttons have 12px insets on each side, tabs have 10.
            local width = math.min(w, M.Theme.MeasureTabWidth(label:GetText(), 0, label) + 4)
            label:SetWordWrap(false)
            button:SetWidth(width)
            button:ClearAllPoints()
            if slot and room >= holder.styleDefault:GetWidth() + width + Space.sm then
                button:SetPoint("RIGHT", holder.styleDefault, "LEFT", -Space.sm, 0)
                return 0
            end
            if x > 0 and x + width > w then x, y = 0, y + ACTION_LINE end
            button:SetPoint("TOPLEFT", holder, "TOPLEFT", x, -(height + Row.pad + y))
            x = x + width + Space.xs
        end
        return y + ACTION_LINE
    end
    local function UseDefaults()
        if Available() and Own.Back({ setting }, scope) then ui:RefreshSelection() end
    end
    local function More()
        if of.pushed then return M.NavigateMenu(Overrides.RevealShared, ui, of.pushed.control) end
        holder.styleMore = not holder.styleMore
        if holder.RefreshStyleActions(true) then ui:RefreshSelection() end
    end
    local function Build()
        local T = M.Theme
        local reset = Overrides.AllFramesButton(holder, UseDefaults, (kind or of.pushed) and More, TIPS[of.kind or of.pushed and "pushed" or "value"])
        reset:SetFrameLevel(holder:GetFrameLevel() + 8)
        local mark = holder:CreateTexture(nil, "OVERLAY")
        mark:SetColorTexture(ORANGE[1], ORANGE[2], ORANGE[3], ORANGE[4])
        mark:SetWidth(2)
        -- In the row's own left inset: further left it stood outside the list, where the scroll area cuts.
        mark:SetPoint("TOPLEFT", holder, "TOPLEFT", -Row.inset, -Row.pad)
        mark:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", -Row.inset, Row.pad)
        M.MarkRuntimeControlComponent(reset, widget)
        holder.styleDefault, holder.styleCustomMark = reset, mark
        if not kind then return end
        local copy = T.Button(holder, "Copy to…", 80, Heights.buttonCompact, { history = false, noSearch = true })
        M.MarkRuntimeControlComponent(copy, widget)
        copy:SetScript("OnClick", function()
            if Available() and not M.BlockCombatAction() then OpenStyleCopy(ui, copy, setting, scope, kind, field, Available) end
        end)
        copy:HookScript("OnHide", function()
            if ui.styleCopy and ui.styleCopy.anchor == copy then ui.styleCopy.popup.Hide() end
        end)
        holder.styleCopy = copy
        if slot then return end
        local applyAll = T.Button(holder, "Set in All frames", 120, Heights.buttonCompact, { history = false, noSearch = true })
        M.AddTooltip(applyAll, "Set in All frames",
            "Promotes this value to All frames for all frames that follow defaults. Press Undo to revert.", { hook = true })
        M.MarkRuntimeControlComponent(applyAll, widget)
        applyAll:SetScript("OnClick", function()
            if M.BlockCombatAction() or not Available() then return end
            M.RunWithHistory(M.Format("Set %s in All frames", M.Tr(setting.label)), "style-apply-all:" .. scope .. ":" .. field, function()
                PromoteToDefault(scope, kind, field)
            end)
            if M.ShowStatusFeedback then
                M.ShowStatusFeedback(M.Format("Saved %s in All frames (Undo available)", M.Tr(setting.label)), "ok", 2.0, true)
            end
            ui:RefreshSelection()
        end)
        holder.styleApplyAll = applyAll
    end
    -- relayout: the right-click on the All frames button showed or hid its two actions. True when what the row shows changed.
    -- An editor refresh with no saved setting written since (a reopen) keeps the own state the row read (the write stamp of
    -- the refresh, UnitEditorHomes.SameWrite); whether its button can act is read on every refresh.
    function holder.RefreshStyleActions(relayout)
        local own, written = holder.styleOwn == true, ui.homeWrite
        if written ~= nil and holder.styleWrite == written and holder.styleRev == M._msuf2MenuDataRevision then
            if not own then return false end
        else
            own = Own.Side(setting, scope) == true
            holder.styleWrite, holder.styleRev = written, M._msuf2MenuDataRevision
        end
        local show = own and enabled() == true
        if own and holder.ownNoted ~= ui.ownDots then
            holder.ownNoted = ui.ownDots
            M.UnitEditorHomes.NoteOwn(ui, setting)
        end
        if own == (holder.styleOwn == true) and show == (holder.styleActionsShown == true) and not (relayout and show) then return false end
        holder.styleOwn, holder.styleActionsShown = own, show
        if not own then holder.styleMore = nil end
        if tile then return true end
        if own and not holder.styleDefault then Build() end
        if not holder.styleDefault then return true end
        holder.styleCustomMark:SetShown(own)
        holder.styleDefault:SetShown(show)
        local room = show and M.UnitEditorRows.TitleButton(holder, widget, holder.styleDefault)
        if show then Overrides.FitAllFramesButton(holder.styleDefault, room) end
        local more = show and (slot or holder.styleMore) and holder.styleCopy ~= nil
        if holder.styleCopy then
            holder.styleCopy:SetShown(more)
            if holder.styleApplyAll then holder.styleApplyAll:SetShown(more) end
        end
        -- A reason link on a line of its own (UnitEditorRows) keeps the room it took.
        holder:SetHeight(height + (more and LayoutMore(room) or 0) + (holder.needsLine and holder.needsLine.grown or 0))
        return true
    end
    function holder.NotifyStyleEdit()
        holder.styleWrite = nil
        if holder.RefreshStyleActions() then ui:RefreshSelection() end
    end
end
