-- Per-field bar and text overrides shared by Unitframes and Party/Raid Frames.
-- Every customizable bar or text setting is edited directly on the frame; only changed
-- fields detach from Frame Defaults and expose Use frame default, Copy to…, and Apply to all.
local _, MSUF = ...
local M = MSUF.MSUF2
local Overrides = {}
M.UnitEditorOverrides = Overrides
local TIP = { hook = true, labelHit = true }
local families = {
    { control = "menu2.opt.fonts.global.scope.override.enabled", flag = "fontOverride", label = "Custom text style",
        legacyLabel = "Use saved text style",
        legacyTip = "Use this frame's older text settings for values you have not edited individually.",
        own = "This frame keeps its own text style", ownMany = "These frames keep their own text style",
        tip = { "Custom text style", "Set a text style for this frame. The font comes from Frame Defaults.", TIP } },
    { control = "menu2.opt.bars.global.scope.override.enabled", flag = "hlOverride", label = "Custom bar style",
        legacyLabel = "Use saved bar style",
        legacyTip = "Use this frame's older bar settings for values you have not edited individually.",
        own = "This frame keeps its own bar style", ownMany = "These frames keep their own bar style",
        tip = { "Custom bar style", "Use a separate bar style for these group frames. Turn this off to follow Frame Defaults.", TIP } },
}
local byFlag = { fontOverride = families[1], hlOverride = families[2] }
Overrides.MASTER_CONTROLS = { [families[1].control] = true, [families[2].control] = true }
Overrides.SOURCE = "Greyed settings are set in Frame Defaults ›"

function Overrides.Line(flag, scope, own)
    if not own then return Overrides.SOURCE end
    local family = byFlag[flag]
    return (scope == "boss" or scope == "arena" or scope:sub(1, 3) == "gf_") and family.ownMany or family.own
end

function Overrides.Switch(setting, flag)
    local family = byFlag[flag]
    setting.overrideSwitch, setting.label, setting.tip = flag, family.label, family.tip
    setting.basics, setting.basicRank, setting.detailGroup = true, 0, nil
    return setting
end

function Overrides.Copy(master, part)
    local clone = {}
    for k, v in pairs(master) do clone[k] = v end
    clone.key, clone.ownLookCopy = master.key .. "/" .. part.key, true
    table.insert(part.settings, 1, clone)
end

function Overrides.Locked(setting)
    local family = byFlag[setting.ownerFlag or setting.page == "opt_fonts" and "fontOverride" or "hlOverride"]
    return M.Format("Set in Frame Defaults. Turn on \"%s\" to change it here.", M.Tr(family.label))
end

local NON_STYLE_CONTROLS = {
    ["menu2.opt.bars.global.scope.override.enabled"] = true,
    ["menu2.opt.bars.global.scope.selector"] = true,
    ["menu2.opt.bars.global.scope.overrides.reset"] = true,
    ["menu2.opt.fonts.global.scope.override.enabled"] = true,
    ["menu2.opt.fonts.global.scope.selector"] = true,
    ["menu2.opt.fonts.global.scope.overrides.reset"] = true,
    ["menu2.opt.fonts.global.font.family"] = true,
    ["menu2.opt.fonts.global.name.shortening.character.name.parts"] = true,
}

local function MarkLegacyMaster(setting, family)
    setting.ownerFlag = nil
    setting.overrideSwitch = nil
    setting.label = family.legacyLabel
    setting.basics, setting.basicRank = false, nil
    setting.detailGroup = "Frame Defaults"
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
            for _, family in ipairs(families) do
                if setting.control == family.control then
                    MarkLegacyMaster(setting, family)
                    break
                end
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

function Overrides.OpenShared(ui)
    local part = ui.partByKey[ui.inspectedKey]
    if ui.mod.adapter.OpenShared then return ui.mod.adapter.OpenShared(ui, part) end
    local owner = M.EditorPilot.Open("all frames")
    if not owner then return false end
    local index = SharedIndex(ui)
    local selected = ui.inspectedSetting
    local dest = selected and index[selected.control]
    if dest then return owner:Reveal("all frames", dest.part, dest.setting) end
    return owner:Reveal("all frames", part and part.key or "Health")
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
local OUTLINE_FONT_FIELDS = { boldText = true, noOutline = true, fontOutline = true }
local NAME_FORMAT_FIELDS = {
    nameFormat = true, shortenNames = true, shortenNameMaxChars = true, shortenNameClipSide = true, shortenNameShowDots = true,
    nameShortenEnabled = true, nameMaxChars = true, nameClipSide = true, nameNoEllipsis = true,
}
local UNIT_NAME_KEYS = { "nameFormat", "shortenNames", "shortenNameMaxChars", "shortenNameClipSide", "shortenNameShowDots" }
local GROUP_NAME_KEYS = { "nameFormat", "nameShortenEnabled", "nameMaxChars", "nameClipSide", "nameNoEllipsis" }
local FONT_COMPANIONS = {
    fontMonochrome = { "fontMonochrome", "fontSlug" },
    fontSlug = { "fontMonochrome", "fontSlug" },
    fontShadowOpacity = { "fontShadowOpacity", "fontShadowStrength" },
    fontShadowDistance = { "fontShadowDistance", "fontShadowStrength" },
    nameColorMode = { "nameColorMode", "nameClassColor", "nameColorR", "nameColorG", "nameColorB" },
    nameClassColor = { "nameColorMode", "nameClassColor", "nameColorR", "nameColorG", "nameColorB" },
    npcNameRed = { "npcNameRed", "nameNpcClassColor" },
    nameNpcClassColor = { "npcNameRed", "nameNpcClassColor" },
    colorPowerTextByType = { "colorPowerTextByType", "powerTextColorByType" },
}

local function IsGroupScope(scope) return type(scope) == "string" and scope:sub(1, 3) == "gf_" end
local function ScopeConf(scope)
    if IsGroupScope(scope) then return M.GroupPage.Conf(scope:sub(4)) end
    return M.UnitPage.GetConf(scope)
end
local function NaturalBarKey(key) return key == "healthBarTexture" or key == "slantedBarDirection" end
local function BarTextureField(field) return field == "healthBarTexture" or field == "barTexture" end

local function OwnsBarKey(conf, key)
    local value = conf[key]
    if value == nil then return false end
    if NaturalBarKey(key) then
        return type(value) == "string" and value ~= "" and (key ~= "slantedBarDirection" or value ~= "DEFAULT")
    end
    if key == "barTexture" or key == "barBackgroundTexture" or key == "barBgTexture" then
        return M.GlobalPage.GroupEntryOwnsTextures(conf, key)
    end
    if key:lower():find("gradient", 1, true) then return MSUF.UF.GradientKeyActive(conf, key) end
    return MSUF.UF.BarKeyOwned(conf, key)
end

local function OwnsFontKey(conf, key)
    return conf[key] ~= nil and MSUF.UF.FontKeyOwned(conf, key)
end

local function FontKeysForScope(scope, field)
    if OUTLINE_FONT_FIELDS[field] then
        return IsGroupScope(scope) and { "fontOutline" } or { "boldText", "noOutline" }
    end
    if NAME_FORMAT_FIELDS[field] then
        return IsGroupScope(scope) and GROUP_NAME_KEYS or UNIT_NAME_KEYS
    end
    return FONT_COMPANIONS[field] or { field }
end

local function Customized(scope, conf, kind, field)
    if not conf then return false end
    if kind == "font" then
        for _, key in ipairs(FontKeysForScope(scope, field)) do
            if OwnsFontKey(conf, key) then return true end
        end
        return false
    end
    local keys = BAR_COMPANIONS[field]
    if not keys then return OwnsBarKey(conf, field) end
    for _, key in ipairs(keys) do if OwnsBarKey(conf, key) then return true end end
    return false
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
    M.RequestUnitDomains(scope, "MSUF2_UNIT_BAR_STYLE", { applyUnit = true, preview = true })
    if field == "dispelOutlineMode" or field == "dispelBorderTrigger" or field == "dispelBorderShowOn" or field == "purgeOutlineMode" then
        M.RequestGeneralDomains("MSUF2_UNIT_BAR_STYLE", { barsScope = scope, dispelPurgeBorder = true })
    elseif field == "slantedBarDirection" then
        M.RequestGeneralDomains("MSUF2_UNIT_BAR_STYLE", { barsScope = scope, roundedBars = true })
    end
end

local function ResetBarField(dest, key)
    if NaturalBarKey(key) then
        dest[key] = nil
    elseif key == "barTexture" or key == "barBackgroundTexture" or key == "barBgTexture" then
        M.GlobalPage.SetBarKeyOwner(dest, key, false)
        if not dest.hlOverride then
            local style = type(dest.barStyle) == "table" and dest.barStyle
            local other = key == "barTexture" and "barBackgroundTexture" or "barTexture"
            if not (style and style[other] == true) then dest.barTextureOverride = nil end
        end
    elseif key == "powerGradientDirection" or OwnsBarKey(dest, key) or type(dest.barStyle) == "table" and dest.barStyle[key] then
        M.GlobalPage.SetBarKeyOwner(dest, key, false)
    end
end

local function TransferBarKey(dest, source, key)
    local own = source and OwnsBarKey(source, key)
    if NaturalBarKey(key) then
        dest[key] = own and source[key] or nil
    elseif own then
        dest[key] = M.DeepCopy(source[key])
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

local function ReadNameFormatBundle(scope, conf)
    local g = M.GlobalPage.G()
    if IsGroupScope(scope) then
        local mode = conf.nameFormat or (conf.nameShortenEnabled and "CUT" or "FULL")
        return mode, tonumber(conf.nameMaxChars) or tonumber(g.shortenNameMaxChars) or 6,
            conf.nameClipSide or g.shortenNameClipSide or "RIGHT",
            conf.nameNoEllipsis == true
    end
    local mode = conf.nameFormat or (conf.shortenNames and "CUT" or "FULL")
    return mode, tonumber(conf.shortenNameMaxChars) or tonumber(g.shortenNameMaxChars) or 6,
        conf.shortenNameClipSide or g.shortenNameClipSide or "LEFT",
        conf.shortenNameShowDots == false
end

local function WriteNameFormatBundle(scope, dest, mode, maxChars, clipSide, noEllipsis)
    if IsGroupScope(scope) then
        dest.nameFormat = mode
        dest.nameShortenEnabled = mode == "CUT" or mode == "ABBREV_CUT"
        dest.nameMaxChars = maxChars
        dest.nameClipSide = clipSide
        dest.nameNoEllipsis = noEllipsis
        for _, k in ipairs(GROUP_NAME_KEYS) do M.GlobalPage.SetFontKeyOwner(dest, k, true) end
    else
        dest.nameFormat = mode
        dest.shortenNames = mode == "CUT" or mode == "ABBREV_CUT"
        dest.shortenNameMaxChars = maxChars
        dest.shortenNameClipSide = clipSide
        dest.shortenNameShowDots = not noEllipsis
        for _, k in ipairs(UNIT_NAME_KEYS) do M.GlobalPage.SetFontKeyOwner(dest, k, true) end
    end
end

local function ResetFontField(scope, dest, field)
    for _, key in ipairs(FontKeysForScope(scope, field)) do
        if OwnsFontKey(dest, key) or type(dest.fontStyle) == "table" and dest.fontStyle[key] then
            M.GlobalPage.SetFontKeyOwner(dest, key, false)
        end
    end
end

local function TransferFont(destScope, sourceScope, source, field)
    local dest = ScopeConf(destScope)
    if not source then
        ResetFontField(destScope, dest, field)
        RefreshTargetScope(destScope, "font", field)
        return
    end
    if OUTLINE_FONT_FIELDS[field] then
        WriteOutlineValue(destScope, dest, ReadOutlineValue(sourceScope, source))
    elseif NAME_FORMAT_FIELDS[field] then
        WriteNameFormatBundle(destScope, dest, ReadNameFormatBundle(sourceScope, source))
    elseif field == "nameColorMode" or field == "nameClassColor" then
        local mode = M.GlobalPage.FontTextColorModeGetFor(sourceScope, "name")
        dest.nameColorMode = mode
        M.GlobalPage.SetFontKeyOwner(dest, "nameColorMode", true)
        if not IsGroupScope(destScope) then
            dest.nameClassColor = mode == "CLASS"
            M.GlobalPage.SetFontKeyOwner(dest, "nameClassColor", true)
        end
        if mode == "CUSTOM" then
            for _, ch in ipairs({ "nameColorR", "nameColorG", "nameColorB" }) do
                if source[ch] ~= nil then
                    dest[ch] = source[ch]
                    M.GlobalPage.SetFontKeyOwner(dest, ch, true)
                end
            end
        end
    else
        for _, key in ipairs(FontKeysForScope(destScope, field)) do
            if OwnsFontKey(source, key) then
                dest[key] = M.DeepCopy(source[key])
                M.GlobalPage.SetFontKeyOwner(dest, key, true)
            else
                M.GlobalPage.SetFontKeyOwner(dest, key, false)
            end
        end
    end
    RefreshTargetScope(destScope, "font", field)
end

local function Transfer(destScope, sourceScope, source, kind, field)
    if kind == "font" then return TransferFont(destScope, sourceScope, source, field) end
    local dest = ScopeConf(destScope)
    if BarTextureField(field) then
        TransferBarTexture(destScope, dest, sourceScope, source)
        RefreshTargetScope(destScope, "bar", field)
        return
    end
    if field == "gradientStrength" or field == "gradientDirUp" then
        M.EditorSpecs.Bars.Invoker(destScope)(M.GlobalBarsParts.FreezePowerGradientScope, field == "gradientStrength" and "strength" or "direction")
    end
    local keys = BAR_COMPANIONS[field]
    if keys then
        for _, key in ipairs(keys) do TransferBarKey(dest, source, key) end
    else
        TransferBarKey(dest, source, field)
    end
    RefreshTargetScope(destScope, "bar", field)
end

-- Promotes one frame's customized bar or text setting directly into Frame Defaults
-- and clears that frame's local override so it inherits the new default cleanly.
local function PromoteToDefault(sourceScope, kind, field)
    local source = ScopeConf(sourceScope)
    if not source then return end
    local GP = M.GlobalPage
    local g, bars = GP.G(), GP.Bars()
    if kind == "font" then
        if OUTLINE_FONT_FIELDS[field] then
            local val = ReadOutlineValue(sourceScope, source)
            g.boldText = val == "THICKOUTLINE"
            g.noOutline = val == "NONE"
        elseif NAME_FORMAT_FIELDS[field] then
            local mode, maxChars, clipSide, noEllipsis = ReadNameFormatBundle(sourceScope, source)
            g.nameFormat = mode
            GP.DB().shortenNames = mode == "CUT" or mode == "ABBREV_CUT"
            g.shortenNameMaxChars = maxChars
            g.shortenNameClipSide = clipSide
            g.shortenNameShowDots = not noEllipsis
        elseif field == "nameColorMode" or field == "nameClassColor" then
            local mode = GP.FontTextColorModeGetFor(sourceScope, "name")
            g.nameColorMode = mode
            g.nameClassColor = mode == "CLASS"
            if mode == "CUSTOM" then
                for _, ch in ipairs({ "nameColorR", "nameColorG", "nameColorB" }) do
                    if source[ch] ~= nil then g[ch] = source[ch] end
                end
            end
        else
            for _, key in ipairs(FontKeysForScope(sourceScope, field)) do
                if OwnsFontKey(source, key) then g[key] = M.DeepCopy(source[key]) end
            end
        end
        ResetFontField(sourceScope, source, field)
        GP.ApplyFontsFor("shared", "MSUF2_APPLY_DEFAULT_FONT")
        if NAME_FORMAT_FIELDS[field] then
            M.UnitEditorRows.ScopedInvoker("editorFontScope", "shared")(M.GlobalFontsParts.ApplyNameShortening, "MSUF2_APPLY_DEFAULT_FONT")
        end
        M.GroupPage.QueueGF(nil, "font")
        M.GroupPage.RefreshGFPreview()
        return
    end
    if BarTextureField(field) then
        local srcKey = IsGroupScope(sourceScope) and "barTexture" or "healthBarTexture"
        if OwnsBarKey(source, srcKey) then g.barTexture = source[srcKey] end
        ResetBarField(source, srcKey)
    else
        local keys = BAR_COMPANIONS[field] or { field }
        for _, key in ipairs(keys) do
            if OwnsBarKey(source, key) then
                local shared = BARS_TABLE_FIELDS[key] and bars or g
                shared[key] = M.DeepCopy(source[key])
            end
        end
        for _, key in ipairs(keys) do ResetBarField(source, key) end
    end
    M.RequestGeneralDomains("MSUF2_APPLY_DEFAULT_BAR", {
        preview = true, applyAll = false, bars = true, barOutline = true,
        roundedBars = field == "slantedBarDirection",
        dispelPurgeBorder = field == "dispelOutlineMode" or field == "dispelBorderTrigger" or field == "dispelBorderShowOn" or field == "purgeOutlineMode",
        barsScope = "shared",
    })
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

local function CreateStyleCopy(ui)
    local state = { selected = {}, categories = BuildCopyCategories(), declarations = {} }
    local function Available(target)
        if target == state.scope or not M.EditorSpecs.FrameOn(target) then return false end
        local field = state.field
        if BarTextureField(field) then return true end
        if field == "barBackgroundTexture" then return IsGroupScope(target) end
        if field == "purgeOutlineMode" then return target == "target" or target == "focus" end
        if field == "npcNameRed" or field == "nameNpcClassColor" then return not IsGroupScope(target) end
        if state.kind == "font" and (OUTLINE_FONT_FIELDS[field] or NAME_FORMAT_FIELDS[field]
            or field == "nameColorMode" or field == "nameClassColor") then return true end
        local decl = state.declarations[target]
        if decl == nil then
            local resolve = M.EditorSpecs.Row(state.setting, target)
            decl = resolve and M.EditorSpecs.Resolve(resolve, { ctx = { key = state.setting.page, refreshers = {} },
                unit = target, scope = target, setting = state.setting, width = 280 }) or false
            state.declarations[target] = decl
        end
        return decl and M.EditorSpecs.Gate(decl, target)
    end
    local rows = math.ceil(#state.categories / 2)
    local height = math.max(220, 108 + rows * 22)
    state.popup = M.UnitSectionsShared.MakeScopeCopyPopup(nil, {
        scopes = state.selected, categories = state.categories, isCategoryAvailable = Available,
        sourceLabel = function() return M.Tr(state.setting.label) end, titleFormat = "Copy %s to…",
        categoryLabel = "Destination", categoryLabelY = -40, categoryY = -64, height = height,
        width = 338, categoryColumnWidth = 153, categoryWidth = 145, runLabel = "Copy", onlyCategories = true,
        onRun = function(api)
            if M.BlockCombatAction() or not state.allowed() or ScopeConf(state.scope) ~= state.source then
                api.Hide()
                return
            end
            local targets = {}
            for _, item in ipairs(state.categories) do
                if state.selected[item.key] and Available(item.key) then targets[#targets + 1] = item.key end
            end
            if #targets == 0 then return end
            M.RunWithHistory(M.Format("Copy %s to…", M.Tr(state.setting.label)), "style-copy:" .. state.kind .. ":" .. state.field, function()
                for _, target in ipairs(targets) do Transfer(target, state.scope, state.source, state.kind, state.field) end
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
    state.popup.Show(anchor)
end

local function MeasureButton(button, maxW)
    return math.min(maxW, (button._msuf2Label:GetStringWidth() or 0) + 22)
end

-- Actions appear directly below any customized bar or text setting. Inherited rows keep ordinary height.
function Overrides.StyleActions(holder, widget, ui, setting, scope, enabled)
    local kind = setting.barField and "bar" or setting.fontField and "font" or nil
    local field = setting.barField or setting.fontField
    if not kind or not field or field == "bossTargetHighlightEnabled" or field == "aggroMode" or holder:GetHeight() <= 1 then return end
    local height = holder:GetHeight()
    local function Available() return Customized(scope, ScopeConf(scope), kind, field) and enabled() end
    local function LayoutButtons()
        local w = holder:GetWidth() or 300
        local rw = MeasureButton(holder.styleDefault, w * 0.56)
        local cw = MeasureButton(holder.styleCopy, w * 0.38)
        local aw = MeasureButton(holder.styleApplyAll, w * 0.44)
        holder.styleDefault:SetWidth(rw)
        holder.styleCopy:SetWidth(cw)
        holder.styleApplyAll:SetWidth(aw)
        holder.styleDefault:ClearAllPoints()
        holder.styleDefault:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -height)
        holder.styleCopy:ClearAllPoints()
        holder.styleCopy:SetPoint("LEFT", holder.styleDefault, "RIGHT", 4, 0)
        holder.styleApplyAll:ClearAllPoints()
        if rw + 4 + cw + 4 + aw <= w then
            holder.styleApplyAll:SetPoint("LEFT", holder.styleCopy, "RIGHT", 4, 0)
            return 24
        end
        holder.styleApplyAll:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -(height + 24))
        return 46
    end
    local function Build()
        local T = M.Theme
        local reset = T.Button(holder, "Use frame default", 120, 20, { history = false, noSearch = true })
        local copy = T.Button(holder, "Copy to…", 80, 20, { history = false, noSearch = true })
        local applyAll = T.Button(holder, "Apply to all", 88, 20, { history = false, noSearch = true })
        M.AddTooltip(applyAll, "Apply to all",
            "Promotes this value to Frame Defaults for all frames that follow defaults. Press Undo to revert.", { hook = true })
        local mark = holder.CreateTexture and holder:CreateTexture(nil, "OVERLAY")
        if mark then
            mark:SetColorTexture(0.98, 0.74, 0.26, 0.95)
            mark:SetWidth(2)
            mark:SetPoint("TOPLEFT", holder, "TOPLEFT", -6, -2)
            mark:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", -6, 2)
        end
        M.MarkRuntimeControlComponent(reset, widget)
        M.MarkRuntimeControlComponent(copy, widget)
        M.MarkRuntimeControlComponent(applyAll, widget)
        reset:SetScript("OnClick", function()
            if M.BlockCombatAction() or not Available() then return end
            M.RunWithHistory(M.Tr("Use frame default"), "style-default:" .. scope .. ":" .. field, function()
                Transfer(scope, nil, nil, kind, field)
            end, scope)
            ui:RefreshSelection()
        end)
        copy:SetScript("OnClick", function()
            if Available() and not M.BlockCombatAction() then OpenStyleCopy(ui, copy, setting, scope, kind, field, Available) end
        end)
        applyAll:SetScript("OnClick", function()
            if M.BlockCombatAction() or not Available() then return end
            M.RunWithHistory(M.Format("Apply %s to all", M.Tr(setting.label)), "style-apply-all:" .. scope .. ":" .. field, function()
                PromoteToDefault(scope, kind, field)
            end)
            if M.ShowStatusFeedback then
                M.ShowStatusFeedback(M.Format("Saved %s as Frame Default (Undo available)", M.Tr(setting.label)), "ok", 2.0, true)
            end
            ui:RefreshSelection()
        end)
        copy:HookScript("OnHide", function()
            if ui.styleCopy and ui.styleCopy.anchor == copy then ui.styleCopy.popup.Hide() end
        end)
        holder.styleDefault, holder.styleCopy, holder.styleApplyAll, holder.styleCustomMark = reset, copy, applyAll, mark
    end
    function holder.RefreshStyleActions()
        local show = Available() == true
        if show == (holder.styleActionsShown == true) then return false end
        if show and not holder.styleCopy then Build() end
        holder.styleActionsShown = show
        holder.styleDefault:SetShown(show)
        holder.styleCopy:SetShown(show)
        holder.styleApplyAll:SetShown(show)
        if holder.styleCustomMark then holder.styleCustomMark:SetShown(show) end
        local extra = show and LayoutButtons() or 0
        holder:SetHeight(height + extra)
        return true
    end
    function holder.NotifyStyleEdit()
        if holder.RefreshStyleActions() then ui:RefreshSelection() end
    end
end
