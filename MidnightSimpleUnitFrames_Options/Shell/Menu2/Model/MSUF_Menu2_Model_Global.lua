local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Headless search-index builds skip MSUF_UF_Metadata.lua; provide the same per-field ownership check when absent.
MSUF.UF = MSUF.UF or {}
if not MSUF.UF.BarKeyOwned then
    function MSUF.UF.BarKeyOwned(conf, key)
        if not conf then return false end
        local style = conf.barStyle
        if style and style[key] ~= nil then return style[key] == true end
        return conf.hlOverride == true
    end
end
if not MSUF.UF.FontKeyOwned then
    function MSUF.UF.FontKeyOwned(conf, key)
        if not conf then return false end
        local style = conf.fontStyle
        if style and style[key] ~= nil then return style[key] == true end
        return conf.fontOverride == true
    end
end
-- Core functions this page calls by their global names: required here at
-- load, resolved through MSUF.Require on first use (see Core below).
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Global.lua"
M.RequireGlobals(FILE, {
    "MSUF_SetDispelBorderTestMode",
    "MSUF_SetAggroBorderTestMode",
    "MSUF_SetPurgeBorderTestMode",
})
-- Core functions resolve through MSUF.Require on their first use and are read from
-- this table afterwards, so a value path (slider drag, refresh) never calls Require.
local Core = setmetatable({}, { __index = function(core, name)
    local fn = MSUF.Require(name, FILE)
    core[name] = fn
    return fn
end })

-- GlobalPage helper module.
-- Provides DB readers/writers, scope override helpers, and apply fanout used by the global
-- fonts/bars/castbars/misc pages. Page files should reuse these helpers for consistent state.
local VTP = M.ValueTextPairs

local ControlMeta = M.ControlMeta
local RegisterControl = M.RegisterControlMetadata

local function DB()
    return M.EnsureDB()
end
local function G()
    return M.GetGeneralDB()
end
local function Bars()
    local db = DB()
    db.bars = db.bars or {}
    return db.bars
end
local function ReadG(key, default)
    local value = G()[key]
    if value == nil then return default end
    return value
end
local function Targeted(opts)
    opts = opts or { preview = true }
    opts.applyAll = false
    return opts
end
local function SetG(key, value, reason, opts)
    M.SetGeneralValue(key, value, reason, Targeted(opts))
end
local function ReadGBool(key, default)
    local value = ReadG(key, default and true or false)
    return value and true or false
end
local function SetGBool(key, value, reason, opts)
    SetG(key, value and true or false, reason, opts)
end
local function ReadB(key, default)
    local value = Bars()[key]
    if value == nil then return default end
    return value
end
local UNIT_SCOPE_KEYS = M.KeySetFromWords "player target targettarget focustarget focus pet pettarget boss arena"
local TEXT_SCOPE_KEYS = M.KeySetFromWords [[
    hpTextMode textLeft textCenter textRight hpTextLeftHidePercentSymbol hpTextCenterHidePercentSymbol
    hpTextRightHidePercentSymbol hpTextReverse hpTextSeparator powerTextMode powerTextLeft powerTextCenter
    powerTextRight powerTextLeftHidePercentSymbol powerTextCenterHidePercentSymbol powerTextRightHidePercentSymbol
    powerTextSeparator
]]
local groupEditorScopes = { gf_party = { "gf_party" }, gf_raid = { "gf_raid" }, gf_mythicraid = { "gf_mythicraid" } }
local function NormalizeScopeKey(scope)
    scope = tostring(scope or "shared"):lower()
    scope = scope:gsub("%s+", "")
    scope = scope:gsub("%-", "_")
    if (scope == M.editorBarsScope or scope == M.editorFontScope) and groupEditorScopes[scope] then return scope end
    if scope == "party" or scope == "groupparty" or scope == "group_party" or scope == "gfparty" then return "gf_party" end
    if scope == "focus_target" or scope == "focustargettarget" then return "focustarget" end
    if scope == "raid" or scope == "mythic" or scope == "mythicraid"
        or scope == "groupraid" or scope == "group_raid" or scope == "gfraid" or scope == "gf_mythicraid" then
        return "gf_raid"
    end
    if scope == "" then return "shared" end
    return scope
end
local function ScopeDBKeys(scope)
    if (scope == M.editorBarsScope or scope == M.editorFontScope) and groupEditorScopes[scope] then return groupEditorScopes[scope] end
    scope = NormalizeScopeKey(scope)
    if scope == "gf_party" then return { "gf_party" } end
    if scope == "gf_raid" then return { "gf_raid", "gf_mythicraid" } end
    if UNIT_SCOPE_KEYS[scope] or scope == "nameplates" then return { scope } end
    return nil
end
local function IsGFScope(scope)
    scope = NormalizeScopeKey(scope)
    return scope == "gf_party" or scope == "gf_raid" or scope == "gf_mythicraid"
end
local function IsFrameScope(scope)
    scope = NormalizeScopeKey(scope)
    return UNIT_SCOPE_KEYS[scope] == true or IsGFScope(scope)
end
local function ScopeHasOverride(scope, flag)
    local keys = ScopeDBKeys(scope)
    if not keys then return false end
    local db = DB()
    for i = 1, #keys do
        local entry = db[keys[i]]
        if entry and entry[flag] == true then return true end
    end
    return false
end
local function ScopeSetOverride(scope, flag, enabled)
    local keys = ScopeDBKeys(scope)
    if not keys then return end
    local db = DB()
    for i = 1, #keys do
        local key = keys[i]
        db[key] = db[key] or {}
        db[key][flag] = enabled and true or false
    end
end
local function SetBarKeyOwner(entry, key, own)
    local overrides = entry.barStyle
    if type(overrides) ~= "table" then
        if own == nil then return end
        overrides = {}
        entry.barStyle = overrides
    end
    overrides[key] = own
    if own == nil and not next(overrides) then entry.barStyle = nil end
end
local function SetFontKeyOwner(entry, key, own)
    local overrides = entry.fontStyle
    if type(overrides) ~= "table" then
        if own == nil then return end
        overrides = {}
        entry.fontStyle = overrides
    end
    overrides[key] = own
    if own == nil and not next(overrides) then entry.fontStyle = nil end
end
-- A color picker may stay open while other rows change. Cancel restores only its own channels.
local function CaptureBarOwners(entry, fields)
    local result, keys = {}, entry and entry.barStyle
    if type(keys) == "table" then
        for _, field in ipairs(fields) do result[field] = keys[field] end
    end
    return result
end
local function RestoreBarOwners(entry, fields, captured)
    if not captured then return end
    for _, field in ipairs(fields) do SetBarKeyOwner(entry, field, captured[field]) end
end
local function CaptureFontOwners(entry, fields)
    local result, keys = {}, entry and entry.fontStyle
    if type(keys) == "table" then
        for _, field in ipairs(fields) do result[field] = keys[field] end
    end
    return result
end
local function RestoreFontOwners(entry, fields, captured)
    if not captured then return end
    for _, field in ipairs(fields) do SetFontKeyOwner(entry, field, captured[field]) end
end
local function ScopeRead(scope, flag, sharedTable, key, default)
    scope = NormalizeScopeKey(scope)
    if IsFrameScope(scope) and (flag == "hlOverride" or flag == "fontOverride") then
        local db, keys = DB(), ScopeDBKeys(scope)
        local owned = flag == "hlOverride" and MSUF.UF.BarKeyOwned or MSUF.UF.FontKeyOwned
        for i = 1, #(keys or {}) do
            local entry = db[keys[i]]
            if entry and owned(entry, key) and entry[key] ~= nil then return entry[key] end
        end
        local value = sharedTable and sharedTable[key]
        if value == nil then return default end
        return value
    end
    if scope ~= "shared" and ScopeHasOverride(scope, flag) then
        local db = DB()
        local keys = ScopeDBKeys(scope)
        for i = 1, #(keys or {}) do
            local entry = db[keys[i]]
            if entry and entry[key] ~= nil then return entry[key] end
        end
    end
    local value = sharedTable and sharedTable[key]
    if value == nil then return default end
    return value
end
local function ScopeWrite(scope, flag, sharedTable, key, value)
    scope = NormalizeScopeKey(scope)
    if scope == "shared" then
        sharedTable[key] = value
        return
    end
    local db, keys = DB(), ScopeDBKeys(scope)
    if IsFrameScope(scope) and flag == "hlOverride" then
        for i = 1, #(keys or {}) do
            local entryKey = keys[i]
            db[entryKey] = db[entryKey] or {}
            SetBarKeyOwner(db[entryKey], key, true)
            db[entryKey][key] = value
        end
        return
    end
    if IsFrameScope(scope) and flag == "fontOverride" and M.editorFontScope then
        for i = 1, #(keys or {}) do
            local entryKey = keys[i]
            db[entryKey] = db[entryKey] or {}
            SetFontKeyOwner(db[entryKey], key, true)
            db[entryKey][key] = value
        end
        return
    end
    ScopeSetOverride(scope, flag, true)
    for i = 1, #(keys or {}) do
        local entry = db[keys[i]]
        if flag == "fontOverride" and type(entry.fontStyle) == "table" and entry.fontStyle[key] == false then
            SetFontKeyOwner(entry, key, true)
        end
        entry[key] = value
    end
end
local CurrentBarsScope
local function GradientKeyActive(entry, key, legacyOnly)
    return MSUF.UF.GradientKeyActive(entry, key, legacyOnly)
end
local function MarkGradientKey(entry, key)
    if not entry then return end
    entry.hlOverride, entry.gradientOverride, entry.gradientOverrideVersion = true, true, 2
    if type(entry.gradientOverrideKeys) ~= "table" then entry.gradientOverrideKeys = {} end
    entry.gradientOverrideKeys[key] = true
end
local function GradientScopeEntryValue(scope, key, legacyOnly)
    if scope == "shared" then return nil, false end
    local db, keys = DB(), ScopeDBKeys(scope)
    for i = 1, #(keys or {}) do
        local entry = db[keys[i]]
        local barStyle = entry and entry.barStyle
        if type(barStyle) == "table" and barStyle[key] == false then return nil, false end
        if not UNIT_SCOPE_KEYS[scope] and entry and entry.hlOverride == true
            and entry[key] ~= nil and not GradientKeyActive(entry, key)
            and entry[key] ~= G()[key]
        then
            MarkGradientKey(entry, key)
        end
        if GradientKeyActive(entry, key, legacyOnly) and entry[key] ~= nil then return entry[key], true end
    end
    return nil, false
end
local function GradientScopeGet(key, defaultValue, legacyKey)
    local scope = CurrentBarsScope()
    if UNIT_SCOPE_KEYS[scope] then
        local keys = ScopeDBKeys(scope)
        return MSUF.UF.GradientScopedValue(keys and DB()[keys[1]], G(), key, defaultValue, legacyKey)
    end
    local value, found = GradientScopeEntryValue(scope, key)
    if found then return value end
    if legacyKey then
        value, found = GradientScopeEntryValue(scope, legacyKey, true)
        if found then return value end
    end
    value = G()[key]
    if value ~= nil then return value end
    if legacyKey then
        value = G()[legacyKey]
        if value ~= nil then return value end
    end
    return defaultValue
end
local function GradientScopeHasExplicit(key, legacyOnly)
    local scope = CurrentBarsScope()
    if scope == "shared" then return G()[key] ~= nil end
    local _, found = GradientScopeEntryValue(scope, key, legacyOnly)
    return found
end
local function GradientScopeSet(key, value)
    local scope = CurrentBarsScope()
    if scope == "shared" then
        G()[key] = value
        return
    end
    local db, keys = DB(), ScopeDBKeys(scope)
    for i = 1, #(keys or {}) do
        local entryKey = keys[i]
        db[entryKey] = db[entryKey] or {}
        if IsFrameScope(entryKey) then SetBarKeyOwner(db[entryKey], key, true)
        else MarkGradientKey(db[entryKey], key) end
        db[entryKey][key] = value
    end
end
local function CurrentFontScope()
    if M.editorFontScope then return M.editorFontScope end
    local g = G()
    local raw = g._fontScopeKey
    local scope = NormalizeScopeKey(raw or "shared")
    if scope == "nameplates" and not MSUF.SuiteLink.HasNameplateFonts() then return "shared" end
    if raw ~= scope then g._fontScopeKey = scope end
    return scope
end
CurrentBarsScope = function()
    if M.editorBarsScope then return M.editorBarsScope end
    local g = G()
    local raw = g.hpPowerTextSelectedKey
    local scope = NormalizeScopeKey(raw or "shared")
    if raw ~= scope then g.hpPowerTextSelectedKey = scope end
    return scope
end
local function IsTextScopeKey(key)
    return TEXT_SCOPE_KEYS[key] == true
end
local function BarsFlagForKey(scope, key)
    if IsTextScopeKey(key) and not IsGFScope(scope) then return "hpPowerTextOverride" end
    return "hlOverride"
end
-- Group texture ownership, read the way GF.ResolveBarTexture does
-- (GroupFrames/MSUF_GroupFrames_DB_Textures.lua): a per-field barStyle entry wins,
-- then an explicit barTextureOverride, then the legacy Custom settings switch (hlOverride).
local GROUP_TEXTURE_KEYS = M.KeySetFromWords "barTexture barBackgroundTexture barBgTexture"
-- ScopeDBKeys of the group scopes, kept static: page refreshes ask per scope value,
-- and the selector and current-scope values are already canonical.
local GROUP_TEXTURE_SCOPES = { gf_party = { "gf_party" }, gf_raid = { "gf_raid", "gf_mythicraid" } }
local function GroupTextureScopeKeys(scope)
    if (scope == M.editorBarsScope or scope == M.editorFontScope) and groupEditorScopes[scope] then return groupEditorScopes[scope] end
    local keys = GROUP_TEXTURE_SCOPES[scope]
    if keys or scope == "shared" or UNIT_SCOPE_KEYS[scope] then return keys end
    return GROUP_TEXTURE_SCOPES[NormalizeScopeKey(scope)]
end
local function GroupEntryOwnsTextures(entry, key)
    if not entry then return false end
    local keys = key and entry.barStyle
    if type(keys) == "table" and keys[key] ~= nil then return keys[key] == true end
    if entry.barTextureOverride ~= nil then return entry.barTextureOverride == true end
    return entry.hlOverride == true
end
local function GroupTexturesOwned(scope, key)
    local keys = GroupTextureScopeKeys(scope)
    if not keys then return false end
    local db = DB()
    for i = 1, #keys do
        if GroupEntryOwnsTextures(db[keys[i]], key) then return true end
    end
    return false
end
-- The texture key a group scope's frames draw; nil when they draw the shared one.
local function GroupTextureRead(scope, key)
    local keys = GroupTextureScopeKeys(scope)
    if not keys then return nil end
    local db = DB()
    for i = 1, #keys do
        local entry = db[keys[i]]
        if GroupEntryOwnsTextures(entry, key) and entry[key] ~= nil then return entry[key] end
    end
    return nil
end
-- A Bars page texture pick owns the group textures (true); Custom settings on, off
-- or Reset hands them back to that switch (nil).
local function SetGroupTextureOwner(scope, owned)
    local keys = GroupTextureScopeKeys(scope)
    if not keys then return end
    local db = DB()
    for i = 1, #keys do
        local entry = db[keys[i]]
        if owned and not entry then
            entry = {}
            db[keys[i]] = entry
        end
        if entry then entry.barTextureOverride = owned and true or nil end
    end
end
local function ApplyFontsFor(scope, reason)
    scope = NormalizeScopeKey(scope)
    M.RequestGeneralDomains(reason or "MSUF2_FONTS", {
        preview = true,
        applyAll = false,
        fonts = true,
        fontScope = scope,
    })
end
local function FontScopeGetFor(scope, key, default, rootKey)
    local shared = rootKey and DB() or G()
    return ScopeRead(NormalizeScopeKey(scope), "fontOverride", shared, rootKey or key, default)
end
local function FontScopeSetFor(scope, key, value, reason, rootKey, suppressApply)
    scope = NormalizeScopeKey(scope)
    local shared = rootKey and DB() or G()
    ScopeWrite(scope, "fontOverride", shared, rootKey or key, value)
    if suppressApply ~= true then ApplyFontsFor(scope, reason or "MSUF2_FONTS_SCOPE") end
end
local function FontOverrideGetFor(scope)
    scope = NormalizeScopeKey(scope)
    return scope ~= "shared" and ScopeHasOverride(scope, "fontOverride")
end
local function SeedGFFontOverride(scope)
    if not IsGFScope(scope) then return end
    local db, general = DB(), G()
    local enabled = db.shortenNames == true
    local side = general.shortenNameClipSide or "LEFT"
    local maxChars = tonumber(general.shortenNameMaxChars) or 6
    local noEllipsis = general.shortenNameShowDots == false
    local keys = ScopeDBKeys(scope)
    for i = 1, #(keys or {}) do
        local scopeKey = keys[i]
        db[scopeKey] = db[scopeKey] or {}
        local entry = db[scopeKey]
        if entry.nameShortenEnabled == nil then entry.nameShortenEnabled = enabled end
        if entry.nameClipSide == nil then entry.nameClipSide = side end
        if entry.nameNoEllipsis == nil then entry.nameNoEllipsis = noEllipsis end
        if (tonumber(entry.nameMaxChars) or 0) <= 0 then entry.nameMaxChars = maxChars end
        entry.nameShortenOverride = nil
        entry._msufGFNameTruncationOverride = nil
    end
end
local function FontOverrideSetFor(scope, enabled, reason)
    scope = NormalizeScopeKey(scope)
    if scope == "shared" then return false end
    enabled = enabled and true or false
    ScopeSetOverride(scope, "fontOverride", enabled)
    if enabled then SeedGFFontOverride(scope) end
    ApplyFontsFor(scope, reason or "MSUF2_FONT_OVERRIDE")
    return enabled
end
local function FontOutlineGetFor(scope)
    scope = NormalizeScopeKey(scope)
    if IsGFScope(scope) then
        local db, keys = DB(), ScopeDBKeys(scope)
        for i = 1, #(keys or {}) do
            local entry = db[keys[i]]
            if entry and MSUF.UF.FontKeyOwned(entry, "fontOutline") and entry.fontOutline ~= nil then
                local value = entry.fontOutline
                if value == "" then return "NONE" end
                if value == "NONE" or value == "THICKOUTLINE" then return value end
                return "OUTLINE"
            end
        end
        if G().noOutline == true then return "NONE" end
        if G().boldText == true then return "THICKOUTLINE" end
        return "OUTLINE"
    end
    if FontScopeGetFor(scope, "noOutline", false) then return "NONE" end
    if FontScopeGetFor(scope, "boldText", false) then return "THICKOUTLINE" end
    return "OUTLINE"
end
local function FontOutlineSetFor(scope, value, reason)
    scope = NormalizeScopeKey(scope)
    value = tostring(value or "OUTLINE"):upper()
    if value ~= "NONE" and value ~= "THICKOUTLINE" then value = "OUTLINE" end
    if value == "THICKOUTLINE" and FontScopeGetFor(scope, "fontSlug", false) == true then
        value = "OUTLINE"
    end
    if IsGFScope(scope) then
        ScopeWrite(scope, "fontOverride", G(), "fontOutline", value)
        ApplyFontsFor(scope, reason or "MSUF2_GF_FONT_OUTLINE")
        return value
    end
    ScopeWrite(scope, "fontOverride", G(), "boldText", value == "THICKOUTLINE")
    ScopeWrite(scope, "fontOverride", G(), "noOutline", value == "NONE")
    ApplyFontsFor(scope, reason or "MSUF2_FONT_OUTLINE")
    return value
end
local function FontShadowMetricsFor(scope)
    scope = NormalizeScopeKey(scope)
    local opacity = FontScopeGetFor(scope, "fontShadowOpacity", nil)
    local distance = FontScopeGetFor(scope, "fontShadowDistance", nil)
    local strength = FontScopeGetFor(scope, "fontShadowStrength", nil)
    return Core.MSUF_ResolveFontShadowMetrics(opacity, distance, strength)
end
local function NormalizeFontTextColorKind(scope, kind)
    kind = tostring(kind or "name"):lower():gsub("[%s%-]+", "_")
    if kind == "group" or kind == "group_name" then return "group" end
    if kind == "name" or kind == "player" or kind == "player_name" then
        return IsGFScope(scope) and "group" or "player"
    end
    if kind == "npc" or kind == "npc_name" or kind == "boss" or kind == "boss_name" then return "npc" end
    if kind == "hp" or kind == "health" or kind == "health_text" then return "hp" end
    if kind == "power" or kind == "resource" or kind == "power_text" then return "power" end
    return nil
end
local function FontTextColorModeGetFor(scope, kind)
    scope = NormalizeScopeKey(scope)
    kind = NormalizeFontTextColorKind(scope, kind)
    if kind == "group" then
        local db, keys = DB(), ScopeDBKeys(scope)
        for i = 1, #(keys or {}) do
            local entry = db[keys[i]]
            if entry and MSUF.UF.FontKeyOwned(entry, "nameColorMode") then
                local value = tostring(entry.nameColorMode or "DEFAULT"):upper()
                if value == "CLASS" or value == "CUSTOM" then return value end
                return "DEFAULT"
            end
        end
        if tostring(G().nameColorMode or ""):upper() == "CUSTOM" then return "CUSTOM" end
        return G().nameClassColor == true and "CLASS" or "DEFAULT"
    elseif kind == "player" then
        -- CUSTOM is stored in nameColorMode, the same key group frames use. The
        -- legacy nameClassColor boolean stays in sync on write, so the engine's
        -- fallback and older profiles keep resolving CLASS/DEFAULT correctly.
        if tostring(FontScopeGetFor(scope, "nameColorMode", "") or ""):upper() == "CUSTOM" then return "CUSTOM" end
        return FontScopeGetFor(scope, "nameClassColor", false) and "CLASS" or "DEFAULT"
    elseif kind == "npc" then
        if FontScopeGetFor(scope, "nameNpcClassColor", false) then return "CLASS" end
        return FontScopeGetFor(scope, "npcNameRed", false) and "NPC" or "DEFAULT"
    elseif kind == "hp" then
        local value = FontScopeGetFor(scope, "colorHealthTextByHealth", false)
        if value == "CLASS" then return "CLASS" end
        return (value == true or value == "HEALTH") and "HEALTH" or "DEFAULT"
    elseif kind == "power" then
        return FontScopeGetFor(scope, "colorPowerTextByType", false) and "RESOURCE" or "DEFAULT"
    end
    return "DEFAULT"
end
local function FontTextColorModeSetFor(scope, kind, value, reason)
    scope = NormalizeScopeKey(scope)
    kind = NormalizeFontTextColorKind(scope, kind)
    value = tostring(value or "DEFAULT"):upper()
    if kind == "group" then
        if value ~= "CLASS" and value ~= "CUSTOM" then value = "DEFAULT" end
        ScopeWrite(scope, "fontOverride", G(), "nameColorMode", value)
        ApplyFontsFor(scope, reason or "MSUF2_GF_NAME_COLOR")
    elseif kind == "player" then
        if value ~= "CLASS" and value ~= "CUSTOM" then value = "DEFAULT" end
        ScopeWrite(scope, "fontOverride", G(), "nameColorMode", value)
        ScopeWrite(scope, "fontOverride", G(), "nameClassColor", value == "CLASS")
        ApplyFontsFor(scope, reason or "MSUF2_NAME_CLASS_COLOR")
    elseif kind == "npc" then
        if value ~= "CLASS" and value ~= "NPC" then value = "DEFAULT" end
        ScopeWrite(scope, "fontOverride", G(), "nameNpcClassColor", value == "CLASS")
        ScopeWrite(scope, "fontOverride", G(), "npcNameRed", value == "NPC")
        ApplyFontsFor(scope, reason or "MSUF2_NPC_NAME_COLOR")
    elseif kind == "hp" then
        if value ~= "CLASS" and value ~= "HEALTH" then value = "DEFAULT" end
        ScopeWrite(scope, "fontOverride", G(), "colorHealthTextByHealth",
            value == "CLASS" and "CLASS" or (value == "HEALTH"))
        ApplyFontsFor(scope, reason or "MSUF2_HP_TEXT_COLOR")
    elseif kind == "power" then
        value = value == "RESOURCE" and "RESOURCE" or "DEFAULT"
        ScopeWrite(scope, "fontOverride", G(), "colorPowerTextByType", value == "RESOURCE")
        ApplyFontsFor(scope, reason or "MSUF2_POWER_TEXT_COLOR")
    else
        return nil
    end
    return value
end
local function FontScopeGet(key, default, rootKey)
    return FontScopeGetFor(CurrentFontScope(), key, default, rootKey)
end
local function FontScopeSet(key, value, reason, rootKey)
    FontScopeSetFor(CurrentFontScope(), key, value, reason, rootKey)
end
local function BarScopeGet(key, default)
    local scope = CurrentBarsScope()
    return ScopeRead(scope, BarsFlagForKey(scope, key), G(), key, default)
end
local function BarScopeSet(key, value, reason, suppressApply)
    local scope = CurrentBarsScope()
    if GROUP_TEXTURE_KEYS[key] and not M.editorBarsScope then SetGroupTextureOwner(scope, true) end
    ScopeWrite(scope, BarsFlagForKey(scope, key), G(), key, value)
    if suppressApply ~= true then
        M.RequestGeneralDomains(reason or "MSUF2_BARS_SCOPE_VALUE", { preview = true, applyAll = false, bars = true, barsScope = scope })
    end
end
local function BarScopeGetBars(key, default)
    return ScopeRead(CurrentBarsScope(), "hlOverride", Bars(), key, default)
end
local function BarScopeSetBars(key, value, reason, suppressApply)
    local scope = CurrentBarsScope()
    ScopeWrite(scope, "hlOverride", Bars(), key, value)
    if suppressApply ~= true then
        M.RequestGeneralDomains(reason or "MSUF2_BARS_SCOPE_BAR_VALUE", { preview = true, applyAll = false, bars = true, barsScope = scope })
    end
end
-- The font catalog the font dropdown reads on every refresh, resolved once on first use.
local fontCatalog
local fontCatalogResolved
local function ResolveFontCatalog()
    fontCatalog = MSUF.Optional("MSUF_FONT_LIST") or FONT_LIST
    fontCatalogResolved = true
end
local function NormalizeFontKey(key)
    return Core.MSUF_NormalizeFontKey(key)
end
local function FontSelectionValue(key, path)
    key = NormalizeFontKey(key)
    local normalizePath = Core.MSUF_NormalizeFontPath
    path = normalizePath(path)
    local direct = normalizePath(key)
    if type(direct) == "string" and direct ~= "" and direct:find("\\", 1, true) then return direct end
    if type(path) == "string" and path ~= "" then return path end
    if type(key) == "string" and key ~= "" then
        local resolved = Core.MSUF_ResolveFontKeyPath(key, 14, "")
        if type(resolved) == "string" and resolved ~= "" then return resolved end
    end
    return key
end
local function BuildFontValues(includeGlobalDefault, LSM, names)
    local out, used = {}, {}
    if includeGlobalDefault then
        out[#out + 1] = { value = "", text = "(Global Default)" }
        used[""] = true
    end
    local usedKeys = {}
    if not fontCatalogResolved then ResolveFontCatalog() end
    for _, info in ipairs(fontCatalog or {}) do
        local key = NormalizeFontKey(info.key)
        local value = FontSelectionValue(key, info.path)
        if value and not used[value] then
            out[#out + 1] = { value = value, text = info.name or key, fontKey = key, fontPath = value }
            used[value] = true
            if key then usedKeys[key] = true end
        end
    end
    if type(names) == "table" then
        local hash = type(LSM.HashTable) == "function" and LSM:HashTable("font") or nil
        table.sort(names)
        for i = 1, #names do
            local name = names[i]
            local key = NormalizeFontKey(name)
            local path = type(hash) == "table" and hash[name] or nil
            local value = FontSelectionValue(key, path)
            if value and not used[value] and not usedKeys[key] then
                out[#out + 1] = { value = value, text = name, fontKey = key, fontPath = value }
                used[value] = true
                if key then usedKeys[key] = true end
            end
        end
    end
    if #out == 0 then
        local value = FontSelectionValue("FRIZQT", "Fonts\\FRIZQT___CYR.TTF")
        out[1] = { value = value or "FRIZQT", text = "Friz Quadrata", fontKey = "FRIZQT", fontPath = value }
    end
    return out
end
-- The built items per includeGlobalDefault. The catalog is static and LibSharedMedia only adds fonts (no unregister,
-- no overwrite), so a changed font count is the only way a list goes stale. Callers get a fresh array of the items.
local fontItems, fontItemCounts = {}, {}
local function FontValues(includeGlobalDefault)
    local LSM = MSUF.LSM or MSUF.Require("MSUF_LSM", FILE)
    local names = type(LSM.List) == "function" and LSM:List("font") or nil
    local count = type(names) == "table" and #names or 0
    local key = includeGlobalDefault and true or false
    local items = fontItems[key]
    if not items or fontItemCounts[key] ~= count then
        items = BuildFontValues(includeGlobalDefault, LSM, names)
        fontItems[key], fontItemCounts[key] = items, count
    end
    local out = {}
    for i = 1, #items do out[i] = items[i] end
    if includeGlobalDefault then
        out[1] = { value = "", text = "(Global Default)", fontPath = FontSelectionValue(ReadG("fontKey", "FRIZQT")) }
    end
    return out
end
local function ClearUFFontKeyOverrides()
    local db = DB()
    for key in pairs(UNIT_SCOPE_KEYS) do
        if type(db[key]) == "table" then db[key].fontKey = nil end
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        if type(db[key]) == "table" then db[key].fontKey = nil end
    end
end
local function FontKeyGet()
    if CurrentFontScope() == "nameplates" then
        return FontSelectionValue(FontScopeGetFor("nameplates", "fontKey", "FRIZQT"))
    end
    return FontSelectionValue(ReadG("fontKey", "FRIZQT"))
end
local function FontKeySet(value)
    value = FontSelectionValue(value)
    if CurrentFontScope() == "nameplates" then
        if ScopeHasOverride("nameplates", "fontOverride") then
            FontScopeSetFor("nameplates", "fontKey", value, "MSUF2_FONT_KEY", nil, true)
        end
        return
    end
    G().fontKey = value or FontSelectionValue("FRIZQT", "Fonts\\FRIZQT___CYR.TTF")
    ClearUFFontKeyOverrides()
    if G().menuFontKey == "GLOBAL" then M.Theme.RefreshMenuFonts() end
end
local function MenuFontValues()
    local out = {
        { value = "", text = "Blizzard default" },
        { value = "GLOBAL", text = "Same as All frames", fontPath = FontSelectionValue(ReadG("fontKey", "FRIZQT")) },
    }
    local fonts = FontValues(false)
    for i = 1, #(fonts or {}) do
        out[#out + 1] = fonts[i]
    end
    return out
end
local function MenuFontKeyGet()
    local value = ReadG("menuFontKey", "")
    if value == nil or value == "" then return "" end
    if value == "GLOBAL" then return value end
    return FontSelectionValue(value)
end
local function MenuFontKeySet(value)
    if value == nil or value == "" or value == "GLOBAL" then
        G().menuFontKey = value or ""
        return
    end
    G().menuFontKey = FontSelectionValue(value) or ""
end
local TextureValues = M.StatusBarTextureItems
local GLOBAL_SCOPE_VALUES = M.FilterSupportedUnitValues(VTP("shared=All frames|player=Player|target=Target|targettarget=Target of Target|"
    .. "focustarget=Focus Target|focus=Focus|pet=Pet|pettarget=Pet Target|boss=Boss|arena=Arena|gf_party=Party|gf_raid=Raid"))
-- The strip wraps to more rows, so it can show the full name the unit tabs use;
-- the bar's built-in chip for this key is only wide enough for "ToT".
for _, item in ipairs(GLOBAL_SCOPE_VALUES) do
    if item.value == "targettarget" then item.width = 108 end
end
local NormalizeHpMode = M.NormalizeHpMode
local NormalizePowerMode = M.NormalizePowerMode
local GRADIENT_DIR_KEYS = {
    RIGHT = "gradientDirRight",
    LEFT = "gradientDirLeft",
    UP = "gradientDirUp",
    DOWN = "gradientDirDown",
}
local PRIORITY_SINGLE = { "dispel", "aggro", "purge", "bossTarget" }
local DISPEL_TYPE_PRIORITY_ALLOWED = M.KeySetFromWords "magic curse disease poison bleed"
local PRIORITY_LABELS, PRIORITY_COLORS = {}, {}
for _, row in ipairs({
    { "dispel", "Dispel", 0.25, 0.75, 1.00 },
    { "aggro", "Aggro", 1.00, 0.50, 0.00 },
    { "purge", "Purge", 1.00, 0.85, 0.00 },
    { "bossTarget", "Boss Target", 1.00, 0.82, 0.00 },
    { "magic", "Magic", 0.20, 0.60, 1.00 },
    { "curse", "Curse", 0.60, 0.00, 1.00 },
    { "disease", "Disease", 0.60, 0.40, 0.00 },
    { "poison", "Poison", 0.00, 0.60, 0.00 },
    { "bleed", "Bleed", 0.80, 0.10, 0.10 },
}) do
    PRIORITY_LABELS[row[1]] = row[2]
    PRIORITY_COLORS[row[1]] = { row[3], row[4], row[5] }
end
local PRIORITY_ALLOWED = M.KeySetFromWords "dispel aggro purge bossTarget"
-- Capitalised and upper-case spellings of every single-word key, plus the Boss Target spellings.
local PRIORITY_KEY_ALIAS = { ["Boss Target"] = "bossTarget", ["boss target"] = "bossTarget" }
for _, spelling in ipairs(M.WordList "BossTarget Boss_Target boss_target bosstarget BOSS_TARGET") do
    PRIORITY_KEY_ALIAS[spelling] = "bossTarget"
end
for _, word in ipairs(M.WordList "dispel magic curse disease poison bleed aggro purge") do
    PRIORITY_KEY_ALIAS[word:sub(1, 1):upper() .. word:sub(2)] = word
    PRIORITY_KEY_ALIAS[word:upper()] = word
end
local function NormalizePriorityKey(key)
    if type(key) ~= "string" then return nil end
    return PRIORITY_KEY_ALIAS[key] or key
end
local function PriorityOrder()
    local defaults = PRIORITY_SINGLE
    local raw = BarScopeGet("hlPrioOrder", nil)
    if type(raw) ~= "table" then raw = BarScopeGet("highlightPrioOrder", nil) end
    if type(raw) ~= "table" and CurrentBarsScope() == "shared" then raw = G().highlightPrioOrder end
    local order = {}
    if type(raw) == "table" then
        local rawUsed = {}
        for i = 1, #raw do
            local value = NormalizePriorityKey(raw[i])
            if DISPEL_TYPE_PRIORITY_ALLOWED[value] then value = "dispel" end
            if PRIORITY_ALLOWED[value] and not rawUsed[value] then
                order[#order + 1] = value
                rawUsed[value] = true
            end
        end
    end
    local used = {}
    for i = 1, #order do used[order[i]] = true end
    for i = 1, #defaults do
        local value = defaults[i]
        if not used[value] then order[#order + 1] = value end
    end
    while #order > #defaults do order[#order] = nil end
    return order
end
local function PriorityColor(key)
    local fallback = PRIORITY_COLORS[key] or { 1, 1, 1 }
    local r, g, b = fallback[1], fallback[2], fallback[3]
    if key == "aggro" then
        r = ReadG("hlAggroColorR", ReadG("aggroBorderColorR", ReadG("aggroBorderR", r)))
        g = ReadG("hlAggroColorG", ReadG("aggroBorderColorG", ReadG("aggroBorderG", g)))
        b = ReadG("hlAggroColorB", ReadG("aggroBorderColorB", ReadG("aggroBorderB", b)))
    elseif key == "purge" then
        r = ReadG("hlPurgeColorR", ReadG("purgeBorderColorR", r))
        g = ReadG("hlPurgeColorG", ReadG("purgeBorderColorG", g))
        b = ReadG("hlPurgeColorB", ReadG("purgeBorderColorB", b))
    end
    return tonumber(r) or fallback[1], tonumber(g) or fallback[2], tonumber(b) or fallback[3]
end
local function ApplyFonts(reason)
    ApplyFontsFor(CurrentFontScope(), reason)
end
local function ApplyBars(reason)
    M.RequestGeneralDomains(reason or "MSUF2_BARS", { preview = true, applyAll = false, bars = true, barsScope = CurrentBarsScope() })
end
local GlobalPage = M.GlobalPage or {}
M.GlobalPage = GlobalPage
M.Assign(GlobalPage, {
    UNIT_SCOPE_KEYS = UNIT_SCOPE_KEYS, GRADIENT_DIR_KEYS = GRADIENT_DIR_KEYS, PRIORITY_LABELS = PRIORITY_LABELS,
    DB = DB, G = G, Bars = Bars,
    ReadG = ReadG, Targeted = Targeted, SetG = SetG, ReadGBool = ReadGBool, SetGBool = SetGBool,
    ReadB = ReadB, NormalizeScopeKey = NormalizeScopeKey, ScopeDBKeys = ScopeDBKeys,
    SetBarKeyOwner = SetBarKeyOwner, CaptureBarOwners = CaptureBarOwners, RestoreBarOwners = RestoreBarOwners,
    SetFontKeyOwner = SetFontKeyOwner, CaptureFontOwners = CaptureFontOwners, RestoreFontOwners = RestoreFontOwners,
    ScopeHasOverride = ScopeHasOverride, ScopeSetOverride = ScopeSetOverride, ScopeRead = ScopeRead, ScopeWrite = ScopeWrite,
    GradientKeyActive = GradientKeyActive, MarkGradientKey = MarkGradientKey,
    GradientScopeGet = GradientScopeGet, GradientScopeSet = GradientScopeSet, GradientScopeHasExplicit = GradientScopeHasExplicit,
    CurrentFontScope = CurrentFontScope, CurrentBarsScope = CurrentBarsScope, IsGFScope = IsGFScope, IsFrameScope = IsFrameScope,
    BarsFlagForKey = BarsFlagForKey,
    GroupEntryOwnsTextures = GroupEntryOwnsTextures, GroupTexturesOwned = GroupTexturesOwned, GroupTextureRead = GroupTextureRead,
    SetGroupTextureOwner = SetGroupTextureOwner,
    ApplyFontsFor = ApplyFontsFor, FontScopeGetFor = FontScopeGetFor, FontScopeSetFor = FontScopeSetFor,
    FontOverrideGetFor = FontOverrideGetFor, FontOverrideSetFor = FontOverrideSetFor,
    FontOutlineGetFor = FontOutlineGetFor, FontOutlineSetFor = FontOutlineSetFor,
    FontShadowMetricsFor = FontShadowMetricsFor,
    FontTextColorModeGetFor = FontTextColorModeGetFor, FontTextColorModeSetFor = FontTextColorModeSetFor,
    FontScopeGet = FontScopeGet, FontScopeSet = FontScopeSet, BarScopeGet = BarScopeGet, BarScopeSet = BarScopeSet,
    BarScopeGetBars = BarScopeGetBars, BarScopeSetBars = BarScopeSetBars, NormalizeFontKey = NormalizeFontKey,
    FontValues = FontValues, FontKeyGet = FontKeyGet, FontKeySet = FontKeySet,
    MenuFontValues = MenuFontValues, MenuFontKeyGet = MenuFontKeyGet, MenuFontKeySet = MenuFontKeySet,
    TextureValues = TextureValues,
    ControlMeta = ControlMeta, RegisterControl = RegisterControl,
    SCOPE_VALUES = GLOBAL_SCOPE_VALUES,
    NormalizeHpMode = NormalizeHpMode, NormalizePowerMode = NormalizePowerMode,
    PriorityOrder = PriorityOrder, PriorityColor = PriorityColor,
    ApplyFonts = ApplyFonts, ApplyBars = ApplyBars,
})
