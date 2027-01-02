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
local GlobalPage = M.GlobalPage or {}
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
    textLeftCustom textCenterCustom textRightCustom powerTextLeftCustom powerTextCenterCustom powerTextRightCustom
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
-- The two catalog rows are virtual scopes. Keep their saved styles separate
-- from the per-frame records and from the actual global font.
local categories = { unittext = "unitFrameText", grouptext = "groupFrameText" }
local function CategoryKey(scope)
    return categories[scope] or UNIT_SCOPE_KEYS[scope] and "unitFrameText" or groupEditorScopes[scope] and "groupFrameText"
end
local function TextBase(scope)
    local general = G()
    local base = general[CategoryKey(scope)]
    if type(base) == "table" and base.enabled == true then return base end
    return general
end
local function StyleSnapshot(general)
    local opacity, distance = Core.MSUF_ResolveFontShadowMetrics(general.fontShadowOpacity,
        general.fontShadowDistance, general.fontShadowStrength)
    return {
        fontKey = general.fontKey or "FRIZQT", noOutline = general.noOutline == true, boldText = general.boldText == true,
        fontMonochrome = general.fontMonochrome == true, fontSlug = general.fontSlug == true,
        fontTextAlpha = general.fontTextAlpha or 1, fontBaselineOffset = general.fontBaselineOffset or 0,
        textBackdrop = general.textBackdrop ~= false, fontShadowOpacity = opacity, fontShadowDistance = distance,
    }
end
local function EditCategory(scope, restore)
    local general, key = G(), categories[scope]
    local base = general[key]
    if type(base) ~= "table" or (not base.enabled and not restore) then
        base = StyleSnapshot(general)
        general[key] = base
    end
    base.enabled = true
    return base
end
GlobalPage.TextBase, GlobalPage.FontCategories = TextBase, categories
function GlobalPage.FontCategory(scope)
    if categories[scope] then return scope end
    local base = TextBase(scope)
    if base ~= G() and base.useCustomFontColor then return IsGFScope(scope) and "grouptext" or "unittext" end
end
GlobalPage.EditFontCategory = EditCategory
local function ScopeHasOverride(scope, flag)
    if flag == "fontOverride" and categories[scope] then return TextBase(scope) ~= G() end
    local keys = ScopeDBKeys(scope)
    if not keys then return false end
    local db = DB()
    for i = 1, #keys do
        local entry = db[keys[i]]
        if entry and entry[flag] == true then return true end
    end
    return false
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
function GlobalPage.CaptureFontOwners(entry, fields)
    local result, keys = {}, entry and entry.fontStyle
    if type(keys) == "table" then
        for _, field in ipairs(fields) do result[field] = keys[field] end
    end
    return result
end
function GlobalPage.RestoreFontOwners(entry, fields, captured)
    if not captured then return end
    for _, field in ipairs(fields) do SetFontKeyOwner(entry, field, captured[field]) end
end
local function ScopeRead(scope, flag, sharedTable, key, default)
    scope = NormalizeScopeKey(scope)
    if flag == "fontOverride" and (categories[scope] or IsFrameScope(scope)) then
        local base = TextBase(scope)
        if base ~= sharedTable and base[key] ~= nil and sharedTable == G() then sharedTable = base end
    end
    if IsFrameScope(scope) and (flag == "hlOverride" or flag == "fontOverride")
        or scope == "nameplates" and flag == "fontOverride" then
        local db, keys = DB(), ScopeDBKeys(scope)
        local owned = flag == "hlOverride" and MSUF.UF.BarKeyOwned or MSUF.UF.FontKeyOwned
        for i = 1, #(keys or {}) do
            local entry = db[keys[i]]
            -- The frame compiler gives an owned legacy power color priority over the current key.
            if key == "colorPowerTextByType" and entry and entry.powerTextColorByType ~= nil and owned(entry, "powerTextColorByType") then
                if entry.powerTextColorByType == "CUSTOM" then return "CUSTOM" end
                return entry.powerTextColorByType == true
            end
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
-- Group texture ownership, read the way GF.ResolveBarTexture does
-- (GroupFrames/MSUF_GroupFrames_DB_Textures.lua): a per-field barStyle entry wins,
-- then an explicit barTextureOverride, then the legacy Custom settings switch (hlOverride).
local GROUP_TEXTURE_KEYS = M.KeySetFromWords "barTexture barBackgroundTexture barBgTexture"
local function GroupEntryOwnsTextures(entry, key)
    if not entry then return false end
    local keys = key and entry.barStyle
    if type(keys) == "table" and keys[key] ~= nil then return keys[key] == true end
    if entry.barTextureOverride ~= nil then return entry.barTextureOverride == true end
    return entry.hlOverride == true
end
-- Only a group override created by this edit can return to inheritance. A saved override
-- stays local even if its new value happens to match the shared setting.
local barEdits = setmetatable({}, { __mode = "k" })
local function WriteBarField(entry, key, value, inherited)
    local style = entry.barStyle
    local edits = barEdits[style]
    local edit = edits and edits[key]
    if edit and (style[key] ~= true or entry[key] ~= edit.last or entry.hlOverride) then
        edits[key], edit = nil, nil
    end
    if edit and value == edit.initial and value == inherited then
        edits[key], entry[key] = nil, edit.saved
        SetBarKeyOwner(entry, key, edit.owner)
        return
    end
    -- RGB pickers compare the whole color before writing any channel.
    local owns = GROUP_TEXTURE_KEYS[key] and GroupEntryOwnsTextures or MSUF.UF.BarKeyOwned
    if not edit and not entry.hlOverride and not owns(entry, key) and not key:find("%l[RGB]$") then
        if value == inherited then return end
        edit = { initial = inherited, saved = entry[key], owner = style and style[key] }
    end
    SetBarKeyOwner(entry, key, true)
    entry[key] = value
    if edit then
        if not edits then edits = {} barEdits[entry.barStyle] = edits end
        edit.last, edits[key] = value, edit
    end
end
-- Only edits that began on an inherited result may give it back. The records travel with undo, never with a profile.
local borrowedBarKeys = setmetatable({}, { __mode = "k" })
local weakValues = { __mode = "v" }
local function BarBorrows(entry)
    local record = borrowedBarKeys[entry]
    if record then
        if entry.barStyle == record.style and MSUF.ProfileRuntime.IsCurrentIdentity(record.profile) then return record.keys end
        borrowedBarKeys[entry] = nil
    end
end
local function TrackBarBorrows(entry, keys)
    if not keys or not next(keys) then borrowedBarKeys[entry] = nil return end
    -- A strong identity.db would keep the weak frame key alive through its profile.
    local profile = setmetatable(MSUF.ProfileRuntime.Identity(), weakValues)
    borrowedBarKeys[entry] = { style = entry.barStyle, profile = profile, keys = keys }
end
local DIRECTION_FIELDS = {
    gradientDirection = M.WordList "gradientDirLeft gradientDirRight gradientDirUp gradientDirDown gradientDirection",
    powerGradientDirection = M.WordList "powerGradientDirLeft powerGradientDirRight powerGradientDirUp powerGradientDirDown powerGradientDirection",
}
local BAR_GROUP = { highlightPrioOrder = "hlPrioOrder", highlightPrioEnabled = "hlPrioEnabled" }
for key, fields in pairs(DIRECTION_FIELDS) do
    for _, field in ipairs(fields) do BAR_GROUP[field] = key end
end
local function SameBarValue(a, b)
    return a == b or type(a) == "number" and type(b) == "number" and math.abs(a - b) < 0.0001
end
local UF = MSUF.UF
-- Return the drawn value and whether a frame choice supplied it, even when that choice equals the shared value.
local function CompileBar(entry, shared, key, default)
    if key == "hlPrioOrder" or key == "hlPrioEnabled" then
        local enabled, order = UF.CompileBorderPriority(entry, shared)
        local alias = key == "hlPrioOrder" and "highlightPrioOrder" or "highlightPrioEnabled"
        local own = UF.ConfigScopedValue(entry, nil, key) ~= nil or UF.ConfigScopedValue(entry, nil, alias) ~= nil
        if key == "hlPrioOrder" then return table.concat(order, ","), own end
        return enabled, own
    end
    local fields = DIRECTION_FIELDS[key]
    if fields then
        local power = key == "powerGradientDirection"
        local gradient = UF.ResolveBarGradient(entry, shared, power and "enablePowerGradient" or "enableGradient")
        local mask = (gradient.left and 1 or 0) + (gradient.right and 2 or 0) + (gradient.up and 4 or 0) + (gradient.down and 8 or 0)
        for _, field in ipairs(fields) do
            if UF.GradientScopedValue(entry, nil, field) ~= nil then return mask, true end
        end
        if power then
            local _, _, linked = UF.PowerDirectionSource(entry, shared)
            return mask, linked == true
        end
        return mask, false
    end
    if key:find("[gG]radient") then
        local legacy = key == "powerGradientStrength" and "gradientStrength" or nil
        local own = UF.GradientScopedValue(entry, nil, key, nil, legacy) ~= nil
        if key == "gradientStrength" or legacy then
            return UF.ResolveBarGradient(entry, shared, legacy and "enablePowerGradient" or "enableGradient").strength, own
        end
        return UF.GradientScopedValue(entry, shared, key, default), own
    end
    local value = UF.ConfigScopedValue(entry, nil, key)
    local own = value ~= nil
    if key == "purgeOutlineMode" then
        local fallback = shared.purgeBorderEnabled == true or shared.hlPurgeBorderEnabled == true
        return UF.Shared.OutlineModeEnabled(UF.ConfigScopedValue(entry, shared, key), fallback) and 1 or 0, own
    end
    if key == "highlightBorderThickness" or key == "hlAggroSize" then
        -- Both slider writes inherit the same highlight thickness, including the frame's own outline.
        local bars = Bars()
        local outline = UF.ConfigScopedValue(entry, bars, "barOutlineThickness", shared.useBarBorder == false and 0 or 1)
        local thickness = value or shared.highlightBorderThickness or bars.highlightBorderThickness
        return math.max(1, UF.NumberWithFallback(thickness, UF.NumberWithFallback(outline, 1))), own
    end
    if key == "absorbBarTexture" or key == "healAbsorbBarTexture" or key == "healPredictionBarTexture" then
        -- An absent texture and the empty selection both follow the foreground.
        return UF.ConfigScopedValue(entry, shared, key, ""), own
    end
    if key:find("Gloss") then
        local gloss = UF.ResolveBarGloss(entry, shared, key:find("^power") and "power" or "health")
        if key:find("Enabled$") then return gloss.enabled, own end
        return gloss.strength, own
    end
    if key:find("BarHeight$") or key:find("BarOffsetY$") then
        local value = UF.NumberWithFallback(UF.ConfigScopedValue(entry, shared, key, 0), 0)
        return math.max(key:find("Height$") and 0 or -100, math.min(100, value)), own
    end
    return UF.ConfigScopedValue(entry, shared, key, default), own
end
local function RestoreBarEdit(entry, key, mark)
    local fields = DIRECTION_FIELDS[key]
    if not fields then
        entry[key] = mark.raw
        SetBarKeyOwner(entry, key, mark.owner)
        return
    end
    for _, field in ipairs(fields) do
        entry[field] = mark.raw[field]
        SetBarKeyOwner(entry, field, mark.owner[field])
    end
end
-- Recompile with the original fields in today's style. A saved style can expose a dormant choice in that view.
local function ResolveBarEdit(entry, key, mark, shared)
    local current, own = CompileBar(entry, shared, key, mark.default)
    if not own then return false end
    -- Keep neighbouring fields when the fallback depends on them.
    local prior = { hlOverride = entry.hlOverride }
    if key == "hlPrioOrder" or key == "hlPrioEnabled" or key:find("[gG]radient")
        or key == "highlightBorderThickness" or key == "hlAggroSize" then
        M.Assign(prior, entry)
        prior.barStyle = M.Assign({}, entry.barStyle)
    end
    RestoreBarEdit(prior, key, mark)
    local without, explicit = CompileBar(prior, shared, key, mark.default)
    return not explicit, not explicit and SameBarValue(current, without) and SameBarValue(without, mark.inherited)
end
local function ResumeBarEdits(entry, keys)
    if keys then
        for key, mark in pairs(keys) do
            if not ResolveBarEdit(entry, key, mark, mark.bars and Bars() or G()) then keys[key] = nil end
        end
    end
    TrackBarBorrows(entry, keys)
end
-- A copy without Frame size puts these fields and their owner marks back before the runtime refresh.
local function KeepBarGeometry(entry, geometric)
    local keys = BarBorrows(entry)
    if not keys then return end
    local kept = {}
    for key, mark in pairs(keys) do if geometric(key) then kept[key] = mark end end
    return kept
end
local function RestoreBarGeometry(entry, kept)
    if not kept then return end
    local keys = BarBorrows(entry) or {}
    ResumeBarEdits(entry, M.Assign(keys, kept))
end
local barEditScopes = M.Assign(M.Assign({}, UNIT_SCOPE_KEYS), groupEditorScopes)
MSUF.History.RegisterHistoryProvider("menu:barKeys", function()
    local saved = {}
    if next(borrowedBarKeys) then
        local db = DB()
        for scope in pairs(barEditScopes) do
            local keys = BarBorrows(db[scope])
            if keys and next(keys) then saved[scope] = keys end
        end
    end
    return saved
end, function(saved)
    local db = DB()
    for scope in pairs(barEditScopes) do
        local entry = db[scope]
        if entry then
            ResumeBarEdits(entry, saved[scope])
        end
    end
    return true
end)
local function ScopeSetOverride(scope, flag, enabled)
    local keys = ScopeDBKeys(scope)
    if not keys then return end
    local db = DB()
    -- A unit frame reads only an own bar switch that is on: turned off, it stores nothing, as before it was turned on.
    local off = false
    if flag == "hlOverride" and UNIT_SCOPE_KEYS[NormalizeScopeKey(scope)] then off = nil end
    for i = 1, #keys do
        local key = keys[i]
        db[key] = db[key] or {}
        db[key][flag] = enabled and true or off
        if flag == "hlOverride" and barEditScopes[key] then ResumeBarEdits(db[key], BarBorrows(db[key])) end
    end
end
-- A row reset or copy replaces just its setting, including aliases and every arrow on a pad.
local function ReplaceBarKeyOwner(entry, key, own)
    local keys = BarBorrows(entry)
    if keys then
        keys[BAR_GROUP[key] or key] = nil
        if not next(keys) then borrowedBarKeys[entry] = nil end
    end
    SetBarKeyOwner(entry, key, own)
end
local function WriteFrameBarKey(scope, shared, field, value, default)
    local db = DB()
    local entry = db[scope]
    if not entry then entry = {} db[scope] = entry end
    local key = BAR_GROUP[field] or field
    local fields = DIRECTION_FIELDS[key]
    local keys = BarBorrows(entry)
    local mark = keys and keys[key]
    -- Colour channels stay together. The picker owns all channels, including unchanged ones.
    if not mark and not (groupEditorScopes[scope] and entry.hlOverride) and not key:find("%l[RGBA]$") then
        local inherited, explicit = CompileBar(entry, shared, key, default)
        if not explicit then
            mark = { inherited = inherited, default = default, bars = shared == db.bars }
            if fields then
                mark.raw, mark.owner = {}, CaptureBarOwners(entry, fields)
                for _, name in ipairs(fields) do mark.raw[name] = entry[name] end
            else
                mark.raw = entry[key]
                if entry.barStyle then mark.owner = entry.barStyle[key] end
            end
        end
    end
    if fields and type(value) == "table" then
        for name, state in pairs(value) do
            SetBarKeyOwner(entry, name, true)
            entry[name] = state
        end
    else
        local name = fields and field or key
        SetBarKeyOwner(entry, name, true)
        entry[name] = value
    end
    if not mark then return end
    local active, release = ResolveBarEdit(entry, key, mark, shared)
    if release then RestoreBarEdit(entry, key, mark) end
    if not active or release then
        if keys then
            keys[key] = nil
            if not next(keys) then borrowedBarKeys[entry] = nil end
        end
    elseif not keys then
        TrackBarBorrows(entry, { [key] = mark })
    else
        keys[key] = mark
    end
end
-- A direct edit starts with the visible, inherited plate. Only the explicit
-- saved-style switch may reactivate a dormant style. Include legacy spellings
-- consumed by ResolveNameplateFont, and nothing owned by another module.
local PLATE_FONT_FIELDS = M.WordList [[
    fontOverride fontStyle fontKey fontSize nameFontSize noOutline boldText fontMonochrome fontSlug
    textBackdrop fontShadowOpacity fontShadowDistance fontShadowStrength fontTextAlpha fontBaselineOffset
    nameFormat shortenNames shortenNameClipSide shortenNameMaxChars shortenNameShowDots shortenNameFrontMaskPx
    nameShortenEnabled nameClipSide nameMaxChars nameNoEllipsis nameColorMode nameClassColor npcNameRed
    nameNpcClassColor nameColorR nameColorG nameColorB fontColorR fontColorG fontColorB
]]
function GlobalPage.NameplateEditFields(fields)
    return ScopeHasOverride("nameplates", "fontOverride") and fields or PLATE_FONT_FIELDS
end
local function StartPlateEdit(db)
    local entry = db.nameplates
    if entry and entry.fontOverride == true then return end
    if not entry then entry = {} db.nameplates = entry end
    -- A locally owned name color can already be live without a master.
    -- Keep its three channels together and leave a shared Custom color shared.
    local owners = { nameColorMode = false, nameClassColor = false, npcNameRed = false, nameNpcClassColor = false }
    if type(entry.fontStyle) == "table" then
        for key, own in pairs(entry.fontStyle) do owners[key] = own end
    end
    for i = 3, #PLATE_FONT_FIELDS do
        local field = PLATE_FONT_FIELDS[i]
        if entry[field] ~= nil and not owners[field] then
            local pair = (field == "noOutline" or field == "boldText") and (owners.noOutline or owners.boldText)
            local rgb = (field == "nameColorR" or field == "nameColorG" or field == "nameColorB") and owners.nameColorMode
                or (field == "fontColorG" or field == "fontColorB") and owners.fontColorR
            if not (pair or rgb) then entry[field] = nil end
        end
    end
    entry.fontStyle = owners
end
local function ScopeWrite(scope, flag, sharedTable, key, value, default)
    scope = NormalizeScopeKey(scope)
    if flag == "fontOverride" and categories[scope] then
        EditCategory(scope)[key] = value
        return
    end
    if scope == "shared" then
        -- A new positive width supersedes the legacy outline switch.
        if key == "barOutlineThickness" and sharedTable.showBarBorder == false
            and type(value) == "number" and value > 0 and value ~= sharedTable[key] then
            sharedTable.showBarBorder = true
        end
        sharedTable[key] = value
        return
    end
    if flag == "hlOverride" and UNIT_SCOPE_KEYS[scope] then return WriteFrameBarKey(scope, sharedTable, key, value, default) end
    local db, keys = DB(), ScopeDBKeys(scope)
    if flag == "hlOverride" and IsGFScope(scope) then
        local inherited = sharedTable[key]
        -- Match ScopeRead when All frames leaves a setting at the row default, including false.
        if inherited == nil then inherited = default end
        if inherited == nil and (key == "absorbBarTexture" or key == "healAbsorbBarTexture") then inherited = "" end
        -- A direction is a set. Compare the rendered result as a whole, including legacy Power fallbacks.
        -- Compare priority by its effective switch and ordered keys, including legacy names and numeric flags.
        local visual = key == "hlPrioEnabled" or key == "hlPrioOrder"
            or key:find("Gloss") or DIRECTION_FIELDS[key] or key == "enableGradient" or key == "enablePowerGradient"
            or key == "gradientStrength" or key == "powerGradientStrength"
        for i = 1, #(keys or {}) do
            local entryKey = keys[i]
            db[entryKey] = db[entryKey] or {}
            if visual then WriteFrameBarKey(entryKey, sharedTable, key, value, default)
            else WriteBarField(db[entryKey], key, value, inherited) end
        end
        return
    end
    -- A frame without the whole Own text style takes over just the key, from the Fonts page as well.
    if IsFrameScope(scope) and flag == "fontOverride" then
        for i = 1, #(keys or {}) do
            local entryKey = keys[i]
            db[entryKey] = db[entryKey] or {}
            SetFontKeyOwner(db[entryKey], key, true)
            db[entryKey][key] = value
        end
        return
    end
    if scope == "nameplates" and flag == "fontOverride" then StartPlateEdit(db) end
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
-- The writer arguments of BarScopeSet; the gradient runtime is applied by the caller.
local function GradientScopeSet(key, value, _, _, default)
    local scope = CurrentBarsScope()
    if scope == "shared" or IsFrameScope(scope) then return ScopeWrite(scope, "hlOverride", G(), key, value, default) end
    local db, keys = DB(), ScopeDBKeys(scope)
    for i = 1, #(keys or {}) do
        local entryKey = keys[i]
        db[entryKey] = db[entryKey] or {}
        MarkGradientKey(db[entryKey], key)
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
-- ScopeDBKeys of the group scopes, kept static: page refreshes ask per scope value,
-- and the selector and current-scope values are already canonical.
local GROUP_SCOPES = { gf_party = { "gf_party" }, gf_raid = { "gf_raid", "gf_mythicraid" } }
local function GroupScopeKeys(scope)
    if (scope == M.editorBarsScope or scope == M.editorFontScope) and groupEditorScopes[scope] then return groupEditorScopes[scope] end
    local keys = GROUP_SCOPES[scope]
    if keys or scope == "shared" or UNIT_SCOPE_KEYS[scope] then return keys end
    return GROUP_SCOPES[NormalizeScopeKey(scope)]
end
local function GroupTexturesOwned(scope, key)
    local keys = GroupScopeKeys(scope)
    if not keys then return false end
    local db = DB()
    for i = 1, #keys do
        if GroupEntryOwnsTextures(db[keys[i]], key) then return true end
    end
    return false
end
-- The texture key a group scope's frames draw; nil when they draw the shared one.
local function GroupTextureRead(scope, key)
    local keys = GroupScopeKeys(scope)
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
    local keys = GroupScopeKeys(scope)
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
    if categories[scope] then scope = "shared" end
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
function GlobalPage.FontOverrideGetFor(scope)
    scope = NormalizeScopeKey(scope)
    return scope ~= "shared" and ScopeHasOverride(scope, "fontOverride")
end
-- Presence alone cannot tell whether an owned field affects the renderer.
-- A group format can own raw details. Only unit names read the class flag.
local colorModeByChannel = {}
for prefix, mode in pairs({ npcNameColor = "nameNpcClassColor", healthTextColor = "colorHealthTextByHealth",
    powerTextColor = "colorPowerTextByType", nameColor = "nameColorMode" }) do
    for _, suffix in ipairs({ "R", "G", "B" }) do colorModeByChannel[prefix .. suffix] = mode end
end
local function FontFieldActive(scope, entry, key)
    local mode = colorModeByChannel[key]
    if mode == "colorPowerTextByType" and entry.powerTextColorByType ~= nil and MSUF.UF.FontKeyOwned(entry, "powerTextColorByType") then
        return entry.powerTextColorByType == "CUSTOM"
    end
    if mode then return entry[mode] == "CUSTOM" and MSUF.UF.FontKeyOwned(entry, mode) end
    if key == "nameClassColor" then return not IsGFScope(scope) end
    if entry[key] ~= nil or key == "nameColorMode" then return true end
    if key == "nameFormat" then return IsGFScope(scope) end
    if key == "nameShortenEnabled" and IsGFScope(scope) then
        local format = MSUF.UF.FontKeyOwned(entry, "nameFormat") and entry.nameFormat or G().nameFormat
        return MSUF.UFText.ResolveNameFormat(format) == nil
    end
    return false
end
function GlobalPage.FontScopeHasCustom(scope)
    if categories[scope] then return ScopeHasOverride(scope, "fontOverride") end
    local keys = ScopeDBKeys(scope)
    if not keys then return false end
    local db = DB()
    for i = 1, #keys do
        local entry = db[keys[i]]
        if entry and entry.fontOverride == true then
            if not entry.savedFontStyle then return true end
            for key in pairs(M.FontScopeKeys) do
                if entry[key] ~= nil and MSUF.UF.FontKeyOwned(entry, key) and FontFieldActive(scope, entry, key) then return true end
            end
        end
        local style = entry and entry.fontStyle
        if type(style) == "table" then
            for key, own in pairs(style) do
                if own == true and M.FontScopeKeys[key] and FontFieldActive(scope, entry, key) then return true end
            end
        end
    end
    return false
end
local GROUP_NAME_ALIASES = {
    nameShortenEnabled = "shortenNames", nameMaxChars = "shortenNameMaxChars",
    nameClipSide = "shortenNameClipSide", nameNoEllipsis = "shortenNameShowDots",
}
local function KeepGroupAliasInactive(entry, key)
    local alias = GROUP_NAME_ALIASES[key]
    local owners = entry.fontStyle
    if entry[alias] ~= nil and (type(owners) ~= "table" or owners[alias] == nil) then
        SetFontKeyOwner(entry, alias, false)
    end
end
-- Owning a cut makes all raw details visible to the renderer. A value lent by
-- the style switch is still inherited unless the player edited that field.
function GlobalPage.PreserveGroupCutDetails(entry)
    local owns = MSUF.UF.FontKeyOwned
    local hasFormat = owns(entry, "nameFormat")
    local owners = type(entry.fontStyle) == "table" and entry.fontStyle
    for key in pairs(GROUP_NAME_ALIASES) do
        if key ~= "nameShortenEnabled" and entry[key] ~= nil and not (owners and owners[key] == true) then
            local _, temporary = M.ControlSchema.OriginalValue(entry, key)
            if temporary or not hasFormat and not owns(entry, key) then
                M.ControlSchema.Companion(entry, key, true, nil)
                KeepGroupAliasInactive(entry, key)
            end
        end
    end
end
local function SeedGFFontOverride(entry, enabled)
    local owners = type(entry.fontStyle) == "table" and entry.fontStyle
    if enabled and entry.fontOverride ~= true and owners then
        -- A separately owned format or detail can have a deliberate gap.
        -- Do not let the master reactivate a dormant spelling on the next import.
        for key in pairs(GROUP_NAME_ALIASES) do
            if (owners.nameFormat == true or owners[key] == true) and entry[key] == nil then
                KeepGroupAliasInactive(entry, key)
            end
        end
    end
    if owners and owners.nameFormat == true then return end
    -- A saved cut owns even zero and false. Older styles used the shortening
    -- switch without a format. On disable still release any temporary seeds.
    if enabled then
        local format = entry.nameFormat
        if owners and owners.nameFormat == false then format = nil end
        if format == "CUT" or format == "ABBREV_CUT" then return end
        if (format == nil or format == "LEGACY") and (entry.nameShortenEnabled == true
            or entry.nameShortenEnabled == nil and (tonumber(entry.nameMaxChars) or 0) > 0) then return end
    end
    local general = G()
    local function Detail(key, value, inherited)
        if not enabled and owners and owners[key] == true then
            M.ControlSchema.ForgetProjection(entry, key)
            return
        end
        if not enabled or (inherited or entry[key] == nil) and not MSUF.UF.FontKeyOwned(entry, key) then
            M.ControlSchema.Companion(entry, key, enabled, value)
        end
    end
    -- Group defaults materialize zero and false even while the name follows the shared format.
    local inherited = (tonumber(entry.nameMaxChars) or 0) <= 0
    Detail("nameShortenEnabled", DB().shortenNames == true)
    Detail("nameClipSide", general.shortenNameClipSide or "LEFT")
    Detail("nameNoEllipsis", general.shortenNameShowDots == false, inherited and entry.nameNoEllipsis == false)
    Detail("nameMaxChars", tonumber(general.shortenNameMaxChars) or 6, inherited)
end
local FONT_NAME_COLOR_KEYS = { "nameColorMode", "nameClassColor", "npcNameRed", "nameNpcClassColor" }
function GlobalPage.FontOverrideSetFor(scope, enabled, reason)
    scope = NormalizeScopeKey(scope)
    if scope == "shared" then return false end
    enabled = enabled and true or false
    if categories[scope] then
        if enabled then EditCategory(scope, true)
        elseif ScopeHasOverride(scope, "fontOverride") then TextBase(scope).enabled = false end
        ApplyFontsFor(scope, reason or "MSUF2_FONT_OVERRIDE")
        return enabled
    end
    local db = DB()
    for _, key in ipairs(ScopeDBKeys(scope) or {}) do
        db[key] = db[key] or {}
        local entry = db[key]
        if IsGFScope(scope) then SeedGFFontOverride(entry, enabled) end
        if enabled and entry.fontOverride ~= true then
            local owners = entry.fontStyle
            if type(owners) ~= "table" then owners = {} entry.fontStyle = owners end
            for _, colorKey in ipairs(FONT_NAME_COLOR_KEYS) do
                if owners[colorKey] == nil then
                    local value = entry[colorKey]
                    -- Nameplates store an explicit Default as false flags and mark inherited copies separately.
                    local explicit = value ~= nil and (scope == "nameplates"
                        or value ~= false and not (colorKey == "nameColorMode" and value == "DEFAULT"))
                    M.ControlSchema.Companion(owners, colorKey, true, explicit)
                end
            end
        elseif not enabled and entry.fontOverride == true then
            local owners = entry.fontStyle
            if type(owners) == "table" then
                for _, colorKey in ipairs(FONT_NAME_COLOR_KEYS) do
                    if scope == "nameplates" and owners[colorKey] == false and entry[colorKey] ~= nil then
                        -- A dormant copy must remain inherited when the scope is enabled again.
                        M.ControlSchema.ForgetProjection(owners, colorKey)
                    else
                        M.ControlSchema.Companion(owners, colorKey, false)
                        if scope == "nameplates" and owners[colorKey] == true then owners[colorKey] = nil end
                    end
                end
                if not next(owners) then entry.fontStyle = nil end
            end
        end
        entry.fontOverride = M.ControlSchema.ProjectedValue(entry, "fontOverride", enabled, enabled, entry.fontOverride ~= nil)
    end
    ApplyFontsFor(scope, reason or "MSUF2_FONT_OVERRIDE")
    return enabled
end
function GlobalPage.FontOutlineGetFor(scope)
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
        local base = TextBase(scope)
        if base.noOutline == true then return "NONE" end
        if base.boldText == true then return "THICKOUTLINE" end
        return "OUTLINE"
    end
    -- Resolve the pair together, as ResolveFontFlags does. A missing half
    -- of a local outline must not pick up a second choice from All frames.
    local entry = scope ~= "shared" and DB()[scope]
    local owned = MSUF.UF.FontKeyOwned
    if not (entry and (entry.noOutline ~= nil or entry.boldText ~= nil)
        and (owned(entry, "noOutline") or owned(entry, "boldText"))) then entry = TextBase(scope) end
    if entry.noOutline then return "NONE" end
    if entry.boldText then return "THICKOUTLINE" end
    return "OUTLINE"
end
-- The legacy master also owns names and colors. A typography switch must
-- suspend just the active style fields and restore the exact ownership mask.
local styleKeys = { "fontFamily", "fontOutline", "boldText", "noOutline", "fontMonochrome", "fontSlug", "textBackdrop",
    "fontShadowOpacity", "fontShadowDistance", "fontShadowStrength", "fontTextAlpha", "fontBaselineOffset" }
function GlobalPage.OwnTextStyle(scope)
    if not IsFrameScope(scope) then return GlobalPage.FontOverrideGetFor(scope) end
    local entry = DB()[scope]
    if not entry then return false end
    if entry.fontOverride == true and not entry.savedFontStyle then return true end
    local owners = entry.fontStyle
    if type(owners) == "table" then
        for _, key in ipairs(styleKeys) do if owners[key] == true and entry[key] ~= nil then return true end end
    end
    return false
end
function GlobalPage.SetTextStyleOwner(scope, custom)
    if GlobalPage.OwnTextStyle(scope) == custom then return end
    if not IsFrameScope(scope) then return GlobalPage.FontOverrideSetFor(scope, custom) end
    local db = DB()
    local entry = db[scope] or {}
    db[scope] = entry
    if not custom then
        entry.savedFontStyle = GlobalPage.CaptureFontOwners(entry, styleKeys)
        for _, key in ipairs(styleKeys) do
            if MSUF.UF.FontKeyOwned(entry, key) then SetFontKeyOwner(entry, key, false) end
        end
    elseif type(entry.savedFontStyle) == "table" then
        GlobalPage.RestoreFontOwners(entry, styleKeys, entry.savedFontStyle)
        entry.savedFontStyle = nil
    else
        local style = StyleSnapshot(TextBase(scope))
        style.fontFamily, style.fontKey = style.fontKey, nil
        if IsGFScope(scope) then
            style.fontOutline = GlobalPage.FontOutlineGetFor(scope)
            style.noOutline, style.boldText = nil, nil
        end
        for key, value in pairs(style) do
            -- Only a suspended owner above may restore a previous value.
            -- Reset fields keep dormant data, so start from the visible parent.
            entry[key] = value
            SetFontKeyOwner(entry, key, true)
        end
    end
    ApplyFontsFor(scope, "MSUF2_FONT_OVERRIDE")
end
function GlobalPage.FontOutlineSetFor(scope, value, reason)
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
function GlobalPage.FontShadowMetricsFor(scope)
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
local function FontColorOwner(scope, keys, field)
    local db = DB()
    for i = 1, keys and #keys or 1 do
        local entry = db[keys and keys[i] or scope]
        if field == "colorPowerTextByType" and entry and entry.powerTextColorByType ~= nil
            and MSUF.UF.FontKeyOwned(entry, "powerTextColorByType") then return entry end
        if MSUF.UF.FontKeyOwned(entry, field) and (field == "nameColorMode" or entry[field] ~= nil) then return entry end
    end
end
local function FontNameColorOwner(scope, keys)
    return FontColorOwner(scope, keys, "nameColorMode")
end
function GlobalPage.FontTextColorModeGetFor(scope, kind)
    scope = NormalizeScopeKey(scope)
    kind = NormalizeFontTextColorKind(scope, kind)
    if kind == "group" then
        local entry = FontNameColorOwner(scope, GroupScopeKeys(scope))
        if entry then
            local value = tostring(entry.nameColorMode or "DEFAULT"):upper()
            if value == "CLASS" or value == "CUSTOM" then return value end
            return "DEFAULT"
        end
        if tostring(G().nameColorMode or ""):upper() == "CUSTOM" then return "CUSTOM" end
        return G().nameClassColor == true and "CLASS" or "DEFAULT"
    elseif kind == "player" then
        local class, _, _, custom = MSUF.UF.Config.ResolveNameColorFlags(G(), scope ~= "shared" and DB()[scope])
        if custom ~= nil then return "CUSTOM" end
        return class and "CLASS" or "DEFAULT"
    elseif kind == "npc" then
        local value = FontScopeGetFor(scope, "nameNpcClassColor", false)
        if value == "CUSTOM" and scope ~= "nameplates" then return value end
        if value == true then return "CLASS" end
        return FontScopeGetFor(scope, "npcNameRed", false) and "NPC" or "DEFAULT"
    elseif kind == "hp" then
        local value = FontScopeGetFor(scope, "colorHealthTextByHealth", false)
        if value == "CLASS" or value == "CUSTOM" then return value end
        return (value == true or value == "HEALTH") and "HEALTH" or "DEFAULT"
    elseif kind == "power" then
        local value = FontScopeGetFor(scope, "colorPowerTextByType", false)
        if value == "CUSTOM" then return value end
        return value and "RESOURCE" or "DEFAULT"
    end
    return "DEFAULT"
end
function GlobalPage.FontTextColorModeSetFor(scope, kind, value, reason)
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
        if value == "CUSTOM" and scope == "nameplates" then return end
        if value ~= "CLASS" and value ~= "NPC" and value ~= "CUSTOM" then value = "DEFAULT" end
        ScopeWrite(scope, "fontOverride", G(), "nameNpcClassColor", value == "CUSTOM" and value or value == "CLASS")
        ScopeWrite(scope, "fontOverride", G(), "npcNameRed", value == "NPC")
        ApplyFontsFor(scope, reason or "MSUF2_NPC_NAME_COLOR")
    elseif kind == "hp" then
        if value ~= "CLASS" and value ~= "HEALTH" and value ~= "CUSTOM" then value = "DEFAULT" end
        ScopeWrite(scope, "fontOverride", G(), "colorHealthTextByHealth",
            (value == "CLASS" or value == "CUSTOM") and value or value == "HEALTH")
        ApplyFontsFor(scope, reason or "MSUF2_HP_TEXT_COLOR")
    elseif kind == "power" then
        if value ~= "RESOURCE" and value ~= "CUSTOM" then value = "DEFAULT" end
        local on = value == "CUSTOM" and value or value == "RESOURCE"
        ScopeWrite(scope, "fontOverride", G(), "colorPowerTextByType", on)
        if IsFrameScope(scope) then
            local db, keys = DB(), ScopeDBKeys(scope)
            for i = 1, #keys do
                local entry = db[keys[i]]
                if entry.powerTextColorByType ~= nil and UF.FontKeyOwned(entry, "powerTextColorByType") then
                    entry.powerTextColorByType = on
                end
            end
        end
        ApplyFontsFor(scope, reason or "MSUF2_POWER_TEXT_COLOR")
    else
        return nil
    end
    return value
end
function GlobalPage.FontScopeGet(key, default, rootKey)
    return FontScopeGetFor(CurrentFontScope(), key, default, rootKey)
end
function GlobalPage.FontScopeSet(key, value, reason, rootKey)
    FontScopeSetFor(CurrentFontScope(), key, value, reason, rootKey)
end
local function BarScopeGet(key, default)
    local scope = CurrentBarsScope()
    if UNIT_SCOPE_KEYS[scope] and (key == "highlightBorderThickness" or key == "purgeOutlineMode") and UF.ConfigScopedValue then
        return (CompileBar(DB()[scope], G(), key, default))
    end
    return ScopeRead(scope, BarsFlagForKey(scope, key), G(), key, default)
end
-- default: what the row reads while neither the frame nor All frames stores the key.
local function BarScopeSet(key, value, reason, suppressApply, default)
    local scope = CurrentBarsScope()
    if GROUP_TEXTURE_KEYS[key] and not M.editorBarsScope then SetGroupTextureOwner(scope, true) end
    ScopeWrite(scope, BarsFlagForKey(scope, key), G(), key, value, default)
    if suppressApply ~= true then
        M.RequestGeneralDomains(reason or "MSUF2_BARS_SCOPE_VALUE", { preview = true, applyAll = false, bars = true, barsScope = scope })
    end
end
-- A group can inherit an unwritten default. Compare all channels before claiming the pick, including matching channels.
local function WriteBarRGB(write, prefix, r, g, b, dr, dg, db)
    local scope = CurrentBarsScope()
    local red, green, blue = prefix .. "R", prefix .. "G", prefix .. "B"
    if not IsGFScope(scope) then
        write(red, r, nil, true)
        write(green, g, nil, true)
        write(blue, b, nil, true)
        return
    end
    local general, entries, keys = G(), DB(), ScopeDBKeys(scope)
    local changed = (general[red] or dr) ~= r or (general[green] or dg) ~= g or (general[blue] or db) ~= b
    local owns = UF.BarKeyOwned
    for i = 1, #keys do
        local entry = entries[keys[i]]
        if changed or owns(entry, red) or owns(entry, green) or owns(entry, blue) then
            if not entry then entry = {} entries[keys[i]] = entry end
            WriteBarField(entry, red, r)
            WriteBarField(entry, green, g)
            WriteBarField(entry, blue, b)
        end
    end
end
local function BarScopeGetBars(key, default)
    return ScopeRead(CurrentBarsScope(), "hlOverride", Bars(), key, default)
end
local function BarScopeSetBars(key, value, reason, suppressApply, default)
    local scope = CurrentBarsScope()
    ScopeWrite(scope, "hlOverride", Bars(), key, value, default)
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
        local scope = M.editorFontScope
        local frame = scope and IsFrameScope(scope)
        local label = frame and (IsGFScope(scope) and "Group Frames" or "Unit Frames") or "(Global Default)"
        local base = frame and TextBase(scope) or G()
        out[1] = { value = "", text = label, fontPath = FontSelectionValue(base.fontKey or "FRIZQT") }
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
-- Existing profiles discarded local fontKey on load. A scoped choice has its own
-- field so a stale key can never turn into an override during an upgrade.
function GlobalPage.FrameFontScope()
    local scope = M.editorFontScope
    if scope and IsFrameScope(scope) then return scope end
end
function GlobalPage.SharedFontValue()
    return FontSelectionValue(ReadG("fontKey", "FRIZQT"))
end
function GlobalPage.FontKeyGet()
    local key = CurrentFontScope()
    if categories[key] then return FontSelectionValue(TextBase(key).fontKey or "FRIZQT") end
    local scope = GlobalPage.FrameFontScope()
    if scope then
        local entry = DB()[scope]
        local value = entry and entry.fontFamily
        if type(value) == "string" and value ~= "" and MSUF.UF.FontKeyOwned(entry, "fontFamily") then
            return FontSelectionValue(value)
        end
        return ""
    end
    if CurrentFontScope() == "nameplates" then
        return FontSelectionValue(FontScopeGetFor("nameplates", "fontKey", "FRIZQT"))
    end
    return GlobalPage.SharedFontValue()
end
function GlobalPage.FontKeySet(value)
    local key = CurrentFontScope()
    if categories[key] then
        EditCategory(key).fontKey = FontSelectionValue(value)
        return
    end
    local scope = GlobalPage.FrameFontScope()
    if scope then
        if value == "" then
            local entry = DB()[scope]
            if entry then
                entry.fontFamily = nil
                SetFontKeyOwner(entry, "fontFamily", nil)
            end
        else
            FontScopeSetFor(scope, "fontFamily", FontSelectionValue(value), "MSUF2_FONT_KEY", nil, true)
        end
        return
    end
    value = FontSelectionValue(value)
    if CurrentFontScope() == "nameplates" then
        if MSUF.SuiteLink.HasNameplateFonts() then
            FontScopeSetFor("nameplates", "fontKey", value, "MSUF2_FONT_KEY", nil, true)
        end
        return
    end
    G().fontKey = value or FontSelectionValue("FRIZQT", "Fonts\\FRIZQT___CYR.TTF")
    ClearUFFontKeyOverrides()
    if G().menuFontKey == "GLOBAL" then M.Theme.RefreshMenuFonts() end
end
function GlobalPage.MenuFontValues()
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
function GlobalPage.MenuFontKeyGet()
    local value = ReadG("menuFontKey", "")
    if value == nil or value == "" then return "" end
    if value == "GLOBAL" then return value end
    return FontSelectionValue(value)
end
function GlobalPage.MenuFontKeySet(value)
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
    { "aggro", "Aggro", 1.00, 0.55, 0.00 },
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
    local scope = CurrentBarsScope()
    if IsFrameScope(scope) and UF.CompileBorderPriority then
        local _, order = UF.CompileBorderPriority(DB()[scope], G())
        return order
    end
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
    elseif key == "bossTarget" then
        local color = ReadG("bossTargetHighlightColor", fallback)
        if type(color) == "table" then r, g, b = color[1], color[2], color[3] end
    end
    return tonumber(r) or fallback[1], tonumber(g) or fallback[2], tonumber(b) or fallback[3]
end
function GlobalPage.ApplyFonts(reason)
    ApplyFontsFor(CurrentFontScope(), reason)
end
local function ApplyBars(reason)
    M.RequestGeneralDomains(reason or "MSUF2_BARS", { preview = true, applyAll = false, bars = true, barsScope = CurrentBarsScope() })
end
M.GlobalPage = GlobalPage
M.Assign(GlobalPage, {
    UNIT_SCOPE_KEYS = UNIT_SCOPE_KEYS, GRADIENT_DIR_KEYS = GRADIENT_DIR_KEYS, PRIORITY_LABELS = PRIORITY_LABELS,
    DB = DB, G = G, Bars = Bars,
    ReadG = ReadG, Targeted = Targeted, SetG = SetG, ReadGBool = ReadGBool, SetGBool = SetGBool,
    ReadB = ReadB, NormalizeScopeKey = NormalizeScopeKey, ScopeDBKeys = ScopeDBKeys, GroupScopeKeys = GroupScopeKeys,
    KeepBarGeometry = KeepBarGeometry, RestoreBarGeometry = RestoreBarGeometry,
    SetBarKeyOwner = ReplaceBarKeyOwner, CaptureBarOwners = CaptureBarOwners, RestoreBarOwners = RestoreBarOwners,
    SetFontKeyOwner = SetFontKeyOwner,
    ScopeHasOverride = ScopeHasOverride, ScopeSetOverride = ScopeSetOverride, ScopeRead = ScopeRead, ScopeWrite = ScopeWrite,
    GradientKeyActive = GradientKeyActive, MarkGradientKey = MarkGradientKey,
    GradientScopeGet = GradientScopeGet, GradientScopeSet = GradientScopeSet, GradientScopeHasExplicit = GradientScopeHasExplicit,
    CurrentFontScope = CurrentFontScope, CurrentBarsScope = CurrentBarsScope, IsGFScope = IsGFScope, IsFrameScope = IsFrameScope,
    BarsFlagForKey = BarsFlagForKey, WriteBarRGB = WriteBarRGB,
    GroupEntryOwnsTextures = GroupEntryOwnsTextures, GroupTexturesOwned = GroupTexturesOwned, GroupTextureRead = GroupTextureRead,
    SetGroupTextureOwner = SetGroupTextureOwner,
    ApplyFontsFor = ApplyFontsFor, FontScopeGetFor = FontScopeGetFor, FontScopeSetFor = FontScopeSetFor,
    FontFieldActive = FontFieldActive,
    FontNameColorOwner = FontNameColorOwner, FontColorOwner = FontColorOwner,
    BarScopeGet = BarScopeGet, BarScopeSet = BarScopeSet,
    BarScopeGetBars = BarScopeGetBars, BarScopeSetBars = BarScopeSetBars, NormalizeFontKey = NormalizeFontKey,
    FontValues = FontValues,
    TextureValues = TextureValues,
    ControlMeta = ControlMeta, RegisterControl = RegisterControl,
    SCOPE_VALUES = GLOBAL_SCOPE_VALUES,
    NormalizeHpMode = NormalizeHpMode, NormalizePowerMode = NormalizePowerMode,
    PriorityOrder = PriorityOrder, PriorityColor = PriorityColor,
    ApplyBars = ApplyBars,
})
