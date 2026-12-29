local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
-- Load-time dependency handoff; runtime callbacks retain their original local bindings.
local Parts = {}
M.AdvancedColorsParts = Parts
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Colors.lua"

-- Colors model: the color API adapters, the apply routes, the general and table RGB readers and writers, the
-- dispel colors and the resets behind both the Colors page (Public/MSUF_Menu2_Colors*.lua) and the editor's color
-- rows. Color apply is coalesced because one edit may need to refresh several frame families.
local Schema = M.ControlSchema
local AP = M.AdvancedPage or {}
local GP = M.GlobalPage or {}
local floor = math.floor
local max = math.max
local min = math.min
local DB, G, Gameplay = AP.DB, AP.G, AP.Gameplay
local ApplyAuras = AP.ApplyAuras
local CurrentBarsScope, NormalizeScopeKey, ScopeHasOverride, GradientScopeGet, GradientScopeSet =
    GP.CurrentBarsScope, GP.NormalizeScopeKey, GP.ScopeHasOverride, GP.GradientScopeGet, GP.GradientScopeSet
local function ReadNameColor()
    local g = G()
    return tonumber(g.nameColorR) or 1, tonumber(g.nameColorG) or 1, tonumber(g.nameColorB) or 1
end

local CP = M.ColorsPage or {}
M.ColorsPage = CP
-- Search metadata (Meta) comes from Model/MSUF_Menu2_Model_Colors_Meta.lua, which loads right before this
-- model; the Group, Resources and Context models that load after it pick the helpers published at the bottom.
local Meta = CP.Meta
local Req, Opt = CP.Req, CP.Opt
local ColorRows, KeyLabelMap, ValueTextPairs = M.ColorRows, M.KeyLabelMap, M.ValueTextPairs

local function CurrentApplyService()
    return M.ApplyService or Opt.MSUF_Menu2_ApplyService
end

local function RequestGeneral(reason, opts)
    if type(M.RequestGeneralDomains) == "function" then
        return M.RequestGeneralDomains(reason, opts)
    end
    local apply = CurrentApplyService()
    if apply and type(apply.RequestGeneral) == "function" then
        return apply.RequestGeneralDomains(reason, opts)
    end
    return false
end

local function ApplyColors()
    -- The painter's Resources strip paints straight from these DB values and
    -- has no writer of its own, so both apply paths poke it.
    local painter = M.ColorPainter
    if painter and type(painter.RefreshResourcesStrip) == "function" then painter.RefreshResourcesStrip() end
    local apply = CurrentApplyService()
    if apply and type(apply.RequestColors) == "function" then
        return apply.RequestColors("MSUF2_COLORS")
    end
    local api = MSUF and MSUF._colorsAPI
    if api and type(api.PushVisualUpdates) == "function" then
        api.PushVisualUpdates()
        return true
    end
    return RequestGeneral("MSUF2_COLORS", { preview = true, applyAll = false, colors = true })
end
-- The threat colors live in the threat module's own curve, which only its element
-- apply re-reads, so a curve edit also re-applies that one element on every frame.
function M._ApplyThreatCurveColors()
    ApplyColors()
    local refresh = Opt.MSUF_RequestThreatIndicatorRefresh
    if type(refresh) == "function" then refresh(nil, "MSUF2_THREAT_CURVE_COLORS") end
end

function M.RefreshActiveHealthBackgroundInlinePreview()
    if M.activeKey ~= "opt_colors" then return false end
    local entry = M.cache and M.cache.opt_colors
    if not entry or entry._msuf2Invalidated == true then return false end
    if entry.wrapper and entry.wrapper.IsShown and not entry.wrapper:IsShown() then return false end
    local refresh = entry and entry._msuf2HealthBackgroundInlinePreviewRefresh
    if type(refresh) ~= "function" then return false end
    refresh()
    return true
end
local function ApplyUnitframeColorWithReload()
    ApplyColors()
    M.RefreshActiveHealthBackgroundInlinePreview()
end
local function ApplyCastbarColors()
    M.RequestGeneralDomains("MSUF2_CASTBAR_COLORS", { castbar = true, castbarTextures = true, preview = true, applyAll = false })
end
local function ApplyBossTargetHighlightColor()
    local reason = "MSUF2_BOSS_TARGET_HIGHLIGHT_COLOR"
    local apply = CurrentApplyService()
    if apply and type(apply.RequestBossTargetBorder) == "function" then
        return apply.RequestBossTargetBorder(reason, "boss")
    end
    Req.MSUF_UFCore_RefreshSettingsCache(reason)
    if apply and type(apply.RequestUnit) == "function" then
        return apply.RequestUnitDomains("boss", reason, { preview = true })
    end
    return true, Req.MSUF_UFCore_NotifyConfigChanged("boss", true, true, reason)
end
local function ApplyGameplayColors()
    ApplyColors()
end
local function ApplyAuraColors()
    ApplyColors()
    local apply = CurrentApplyService()
    if apply and type(apply.RequestAuraFonts) == "function" then
        apply.RequestAuraFonts("shared", "MSUF2_AURA_COLORS")
    else
        ApplyAuras()
    end
    Req.MSUF_GF_ForceAuraTextColorRefresh()
end

function M._DispelTypeColorSpec(dispelType)
    for i = 1, #M.DISPEL_COLOR_SPECS do
        local spec = M.DISPEL_COLOR_SPECS[i]
        if spec.key == dispelType then return spec end
    end
end

function M._SetDispelColorPreviewType(dispelType)
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 and type(a3.SetDispelColorPreviewType) == "function" then
        a3.SetDispelColorPreviewType(dispelType)
    end
end

function M._GetDispelTypeRGB(dispelType, useOverride)
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 and type(a3.GetDispelTypeColor) == "function" then
        return a3.GetDispelTypeColor(dispelType, useOverride)
    end
    if useOverride ~= false and M._DispelTypeColorSpec(dispelType) then
        local general = DB().general
        local overrides = general and general.dispelTypeColorOverrides
        local r, g, b = CP.TableRGB(type(overrides) == "table" and overrides or nil, dispelType)
        if r then return max(0, min(1, r)), max(0, min(1, g)), max(0, min(1, b)) end
    end
    if dispelType == "Curse" then return 0.60, 0.00, 1.00 end
    if dispelType == "Disease" then return 0.60, 0.40, 0.00 end
    if dispelType == "Poison" then return 0.00, 0.60, 0.00 end
    if dispelType == "Bleed" then return 0.80, 0.10, 0.10 end
    return 0.20, 0.60, 1.00
end

function M._HasDispelTypeColorOverride(dispelType)
    local overrides = G().dispelTypeColorOverrides
    return type(overrides) == "table" and type(overrides[dispelType]) == "table"
end

function M._SetDispelTypeRGB(dispelType, r, g, b)
    if not M._DispelTypeColorSpec(dispelType) then return false end
    local general = G()
    general.dispelTypeColorOverrides = type(general.dispelTypeColorOverrides) == "table"
        and general.dispelTypeColorOverrides or {}
    general.dispelTypeColorOverrides[dispelType] = {
        max(0, min(1, tonumber(r) or 0)),
        max(0, min(1, tonumber(g) or 0)),
        max(0, min(1, tonumber(b) or 0)),
    }
    M._SetDispelColorPreviewType(dispelType)
    ApplyAuraColors()
    return true
end

function M._SetDispelTypeColorEnabled(dispelType, enabled)
    if not M._DispelTypeColorSpec(dispelType) then return false end
    local general = G()
    if enabled == true then
        if not M._HasDispelTypeColorOverride(dispelType) then
            local r, g, b = M._GetDispelTypeRGB(dispelType, false)
            general.dispelTypeColorOverrides = type(general.dispelTypeColorOverrides) == "table"
                and general.dispelTypeColorOverrides or {}
            general.dispelTypeColorOverrides[dispelType] = { r, g, b }
        end
    elseif type(general.dispelTypeColorOverrides) == "table" then
        general.dispelTypeColorOverrides[dispelType] = nil
        if next(general.dispelTypeColorOverrides) == nil then general.dispelTypeColorOverrides = nil end
    end
    M._SetDispelColorPreviewType(dispelType)
    ApplyAuraColors()
    return true
end
local function ApplyPortraitColors(reason)
    reason = reason or "PORTRAIT_COLORS"
    local apply = CurrentApplyService()
    if apply and type(apply.RequestGeneral) == "function" then
        return apply.RequestGeneralDomains(reason, { preview = true, applyAll = true, colors = true })
    end
    Req.MSUF_UFCore_NotifyConfigChanged(nil, true, true, reason)
    MSUF.UFPreview.RequestRefresh(reason)
end
-- Resource editors list only what this client can show; Mists adds three resources of its own.
local function ClientResourceTokens(tokens)
    local client = MSUF.Client
    if not (client and client.SupportsClassResource) then return tokens end
    if client.IsMists then
        for _, item in ipairs(ValueTextPairs "SHADOW_ORBS=Shadow Orbs|BURNING_EMBERS=Burning Embers|DEMONIC_FURY=Demonic Fury") do
            tokens[#tokens + 1] = item
        end
    end
    local supported = {}
    for _, item in ipairs(tokens) do
        if client.SupportsClassResource(item.value) then supported[#supported + 1] = item end
    end
    return supported
end
local COLOR_DATA = {
    CLASS_TOKENS = M.WordList [[WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK MONK DRUID DEMONHUNTER EVOKER]],
    CLASS_LABELS = KeyLabelMap("WARRIOR=Warrior|PALADIN=Paladin|HUNTER=Hunter|ROGUE=Rogue|PRIEST=Priest|DEATHKNIGHT=Death Knight|SHAMAN=Shaman|MAGE=Mage|"
        .. "WARLOCK=Warlock|MONK=Monk|DRUID=Druid|DEMONHUNTER=Demon Hunter|EVOKER=Evoker"),
    NPC_ROWS = ColorRows("friendly|Friendly NPC Color|0|1|0;neutral|Neutral NPC Color|1|1|0;enemy|Enemy NPC Color|0.85|0.10|0.10;"
        .. "dead|Dead NPC Color|0.40|0.40|0.40"),
    NPC_TYPE_ROWS = ColorRows("npcBoss|Boss|0.74|0.11|0;npcMiniboss|Miniboss / Lieutenant|0.56|0|0.74;npcCaster|Caster|0|0.45|0.74;"
        .. "npcMelee|Melee|0.99|0.99|0.99;npcRegular|Regular|0.70|0.56|0.33"),
    POWER_TOKENS = ValueTextPairs("MANA=Mana|RAGE=Rage|ENERGY=Energy|FOCUS=Focus|RUNIC_POWER=Runic Power|INSANITY=Insanity|FURY=Fury|PAIN=Pain|"
        .. "ESSENCE=Essence|LUNAR_POWER=Astral Power|MAELSTROM=Maelstrom"),
    CP_TOKENS = ClientResourceTokens(ValueTextPairs("COMBO_POINTS=Combo Points|HOLY_POWER=Holy Power|SOUL_SHARDS=Soul Shards|CHI=Chi|"
        .. "ARCANE_CHARGES=Arcane Charges|RUNES=Runes|ESSENCE=Essence|MANA=Alternative Mana|CHARGED=Empowered / Charged|SOUL_FRAGMENTS=Soul Fragments|"
        .. "SOUL_FRAGMENTS_META=Soul Fragments (Void Meta)|MAELSTROM=Maelstrom Weapon|MAELSTROM_ABOVE_5=Maelstrom Weapon 5+|"
        .. "AP_PREDICTION=Astral Prediction|ECLIPSE_SOLAR=Eclipse Solar|ECLIPSE_LUNAR=Eclipse Lunar|ECLIPSE_CA=Celestial Alignment|"
        .. "STAGGER_GREEN=Stagger Light|STAGGER_YELLOW=Stagger Moderate|STAGGER_RED=Stagger Heavy|SOUL_FRAGMENTS_VENG=Soul Fragments (Vengeance)|"
        .. "INSANITY=Insanity|MAELSTROM_POWER=Maelstrom Power|WHIRLWIND=Whirlwind|TIP_OF_THE_SPEAR=Tip of the Spear|ICICLES=Icicles|EBON_MIGHT=Ebon Might|"
        .. "RESOURCE_TEXT=Resource Text")),
}
local function ColorAPI()
    return (MSUF and MSUF._colorsAPI) or {}
end
local function ApiCall(name, ...)
    local fn = ColorAPI()[name]
    if type(fn) == "function" then
        fn(...)
        return true
    end
    return false
end
local function ApiValue(name, fallback, ...)
    local fn = ColorAPI()[name]
    if type(fn) == "function" then
        local value = fn(...)
        if value ~= nil then return value end
    end
    if type(fallback) == "function" then return fallback() end
    return fallback
end
M.ColorsBackgroundMode = M.ColorsBackgroundMode or {}
function M.ColorsBackgroundMode.GetFill()
    local value = ApiValue("GetBarBgFillMode", function() return G().barBgFillMode end)
    value = type(value) == "string" and value:lower() or nil
    return value == "missing" and "missing" or "full"
end
function M.ColorsBackgroundMode.SetFill(value)
    value = type(value) == "string" and value:lower() or nil
    value = value == "missing" and "missing" or "full"
    if not ApiCall("SetBarBgFillMode", value) then
        G().barBgFillMode = value
        ApplyUnitframeColorWithReload()
    end
end
function M.ColorsBackgroundMode.GetColor()
    local general = G()
    local value = ApiValue("GetBarBgColorMode", function() return general.barBgColorMode end)
    value = type(value) == "string" and value:lower() or nil
    if value == "custom" or value == "match_health" or value == "class" or value == "health_gradient" then
        return value
    end
    if general.barBgClassColor == true then return "class" end
    if general.barBgMatchHPColor == true then return "match_health" end
    return "custom"
end
function M.ColorsBackgroundMode.SetColor(value)
    value = type(value) == "string" and value:lower() or nil
    if value ~= "match_health" and value ~= "class" and value ~= "health_gradient" then value = "custom" end
    if not ApiCall("SetBarBgColorMode", value) then
        local general = G()
        general.barBgColorMode = value
        general.barBgMatchHPColor = value == "match_health"
        general.barBgClassColor = value == "class"
        ApplyUnitframeColorWithReload()
    end
end

local function ApiRGB(name, dr, dg, db, ...)
    local fn = ColorAPI()[name]
    if type(fn) == "function" then
        local r, g, b, a = fn(...)
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b, a end
    end
    return dr, dg, db
end
function M._ContextConfiguredGlobalFontRGB()
    local getter = Opt.MSUF_GetConfiguredFontColor or MSUF.MSUF_GetConfiguredFontColor
    if type(getter) == "function" then
        local r, g, b = getter()
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return r, g, b
        end
    end
    return ApiRGB("GetGlobalFontColor", 1, 1, 1)
end
local function ApiSetRGB(name, r, g, b, a)
    return ApiCall(name, r, g, b, a)
end
local function GeneralRGB(prefix, dr, dg, db)
    local g = G()
    return tonumber(g[prefix .. "R"]) or dr, tonumber(g[prefix .. "G"]) or dg,
        tonumber(g[prefix .. "B"]) or db, tonumber(g[prefix .. "A"])
end
local function SetGeneralRGB(prefix, r, gCol, b, a)
    local g = G()
    g[prefix .. "R"], g[prefix .. "G"], g[prefix .. "B"] = r, gCol, b
    if type(a) == "number" then g[prefix .. "A"] = a end
end
local function GeneralRGBAlias(primaryPrefix, legacyPrefix, dr, dg, db)
    local g = G()
    return tonumber(g[primaryPrefix .. "R"]) or tonumber(g[legacyPrefix .. "R"]) or dr,
           tonumber(g[primaryPrefix .. "G"]) or tonumber(g[legacyPrefix .. "G"]) or dg,
           tonumber(g[primaryPrefix .. "B"]) or tonumber(g[legacyPrefix .. "B"]) or db
end
local function SetGeneralRGBAlias(primaryPrefix, legacyPrefix, r, gCol, b)
    local g = G()
    g[primaryPrefix .. "R"], g[primaryPrefix .. "G"], g[primaryPrefix .. "B"] = r, gCol, b
    g[legacyPrefix .. "R"], g[legacyPrefix .. "G"], g[legacyPrefix .. "B"] = r, gCol, b
    ApplyColors()
end
local function ApplyGlobalOutlineColor()
    ApplyColors()
end
local function TableRGB(tbl, key, dr, dg, db)
    local t = type(tbl) == "table" and tbl[key]
    if type(t) == "table" then
        local r = tonumber(t[1] or t.r or t["1"])
        local g = tonumber(t[2] or t.g or t["2"])
        local b = tonumber(t[3] or t.b or t["3"])
        if r and g and b then return r, g, b end
    end
    return dr, dg, db
end
local function SetTableRGB(tbl, key, r, g, b)
    if not tbl then return end
    local old = tbl[key]
    if type(old) == "table" and old["1"] ~= nil and old[1] == nil then
        tbl[key] = { ["1"] = r, ["2"] = g, ["3"] = b }
    else
        tbl[key] = { r, g, b }
    end
end
-- The color a new profile starts with; nil where the factory profile leaves it unset. A row's default names where its color is
-- saved: root and key (key .. "R", "G", "B", or one table under key). Its own { r, g, b } is only what the reader shows for an
-- unset color, which the factory profile may override.
local function FactoryRGB(default)
    local root, key = default.root, default.key
    if not root then return nil end
    local read = MSUF.Defaults.Get
    local color = read(root, key)
    if type(color) == "table" then return TableRGB({ [key] = color }, key) end
    local r, g, b = tonumber(read(root, key .. "R")), tonumber(read(root, key .. "G")), tonumber(read(root, key .. "B"))
    if r and g and b then return r, g, b end
end
-- Whether the profile saves a color at a default's place, in either of the two forms.
local function IsColorSaved(default)
    local owner = DB()[default.root]
    return type(owner) == "table" and (owner[default.key] ~= nil or owner[default.key .. "R"] ~= nil)
end
local function SavedDefault(root, key, r, g, b) return { r, g, b, root = root, key = key } end
-- A section's reset: the factory profile's channels of these general colors, or none.
local function ResetGeneralRGBAs(...)
    local g, read = G(), MSUF.Defaults.Get
    for i = 1, select("#", ...) do
        local prefix = select(i, ...)
        for _, channel in ipairs({ "R", "G", "B", "A" }) do g[prefix .. channel] = read("general", prefix .. channel) end
    end
end
local function ClearRGB(tbl, prefix)
    if tbl then tbl[prefix .. "R"], tbl[prefix .. "G"], tbl[prefix .. "B"] = nil, nil, nil end
end
local function HighlightRGB()
    local g = G()
    if type(g.highlightColor) == "table" then return TableRGB(g, "highlightColor", 1, 1, 1) end
    -- A named entry of the font color palette (white by default).
    local key, colors = g.highlightColor or "white", Opt.MSUF_FONT_COLORS
    local c = type(colors) == "table" and type(key) == "string" and colors[key:lower()]
    if c then return c[1] or 1, c[2] or 1, c[3] or 1 end
    return 1, 1, 1
end
local function SetHighlightRGB(r, g, b)
    local general = G()
    local colors = Opt.MSUF_FONT_COLORS
    local white = colors and colors.white
    if r == (white and white[1] or 1) and g == (white and white[2] or 1) and b == (white and white[3] or 1) then
        general.highlightColor = "white"
    else
        general.highlightColor = { r, g, b }
    end
    ApplyColors()
end
local function ResetNPCColors(apiName)
    if ApiCall(apiName) then return end
    DB().npcColors = nil
    ApplyUnitframeColorWithReload()
end
local function ResetUnitframeColors()
    local db = DB()
    local g = G()
    -- The NPC type colors share this table and have a reset of their own.
    local npc = db.npcColors
    if type(npc) == "table" then
        for _, row in ipairs(COLOR_DATA.NPC_ROWS) do npc[row.key] = nil end
        npc.tapped = nil
        if next(npc) == nil then db.npcColors = nil end
    end
    g.tapDeniedGray = nil
    ClearRGB(g, "petFrameColor")
    g.petFrameUsePlayerClassColor = nil
    g.npcClassColorBar = nil
    ApplyUnitframeColorWithReload()
end
-- The closed section badge and the bound swatch read the same color.
function Parts.ReadSchemaColor(row)
    if row.get then return row.get() end
    local key, default = row[2], row[3]
    if row.apiGet then
        if row.arg then return ApiRGB(row.apiGet, default[1], default[2], default[3], row.arg) end
        return ApiRGB(row.apiGet, default[1], default[2], default[3])
    end
    if row.source then return TableRGB(row.source(), key, default[1], default[2], default[3]) end
    return GeneralRGB(key, default[1], default[2], default[3])
end
-- The declaration of one row of SchemaRows; the editor binds the same one for a row it serves from its own spec.
local function SchemaRowSpec(row, kind)
    local key, default = row[2], row[3]
    local meta = Meta(row.path or "general." .. key)
    local spec = { id = meta.controlId, kind = kind, key = key, labelKey = row[4][1], meta = meta,
        settingPath = meta.settingKey, scope = "colors", applyDomain = row.domain or "unitColors",
        get = row.get, set = row.set, write = row.write,
        writeTargets = row.writeTargets, companionWrites = row.companionWrites,
            customSetReason = row.customSetReason or "Writes color channels and coordinates dependent color modes and runtime state.",
                source = row.source, apply = row.apply, defaultSource = function() return default end }
    if kind == "color" then
        if not spec.get then
            spec.get = function() return Parts.ReadSchemaColor(row) end
        end
        if not spec.set then
            spec.customSetReason = "Executes the existing composite command, conversion or selection-dependent policy."
            spec.set = function(r, g, b)
                if row.source then SetTableRGB(row.source(), key, r, g, b) else SetGeneralRGB(key, r, g, b) end
                if row.apply then row.apply() else ApplyColors() end
            end
        end
    end
    return spec
end

-- ---- Row definitions: one per setting -------------------------------------------------------------------------------
-- The Colors page (Public/MSUF_Menu2_Colors*.lua) lays each row out; the editor's row specs
-- (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) list the same table. A color row: path (its Meta), label, domain (apply domain),
-- default { r, g, b, root, key } (SavedDefault: the page's mark and right-click reset; nil: none), get and set. A row may carry
-- its editor gate too (enabled, value, turnOn / turnOff: { label, test } of the switch whose "Turn on/off" line greys the row,
-- dependents: re-read the rows after a write), scope (an owner scope other than "colors"), meta (a function giving the row's own
-- meta, for a row outside the opt_colors ids: Model/MSUF_Menu2_Model_ResourceExtras.lua ColorRows and MarkColorRow), unlabeled
-- (no label key), wholeProfile (the whole-profile undo of a row that writes every frame) and reapplySelection.
local function ColorRow(path, label, domain, default, get, set)
    return { path = path, label = label, domain = domain, default = default, get = get, set = set }
end
-- A row's search meta. Meta completes the table it is given, so every call builds its own.
local function RowMeta(row)
    local exact
    if row.wholeProfile or row.reapplySelection then
        exact = { reapplySelection = row.reapplySelection }
        if row.wholeProfile then exact.historyScope = false end
    end
    return Meta(row.path, row.classification, exact)
end
-- Rows over the color API from { label, getter, setter, default r, g, b, general key prefix }: a write the API refuses takes
-- apply. Listed in order and by setter name.
local function ApiColorRows(domain, apply, defs)
    local rows = {}
    for i, def in ipairs(defs) do
        local getName, setName, dr, dg, db = def[2], def[3], def[4], def[5], def[6]
        rows[i] = ColorRow("api." .. setName, def[1], domain, SavedDefault("general", def[7], dr, dg, db),
            function() return ApiRGB(getName, dr, dg, db) end,
            function(r, g, b, a) if not ApiSetRGB(setName, r, g, b, a) then apply() end end)
        rows[setName] = rows[i]
    end
    return rows
end
-- A color saved as { r, g, b } under general[key]; apply follows the write.
local function TableColorRow(path, label, domain, key, default, apply)
    local dr, dg, db = default[1], default[2], default[3]
    return ColorRow(path, label, domain, SavedDefault("general", key, dr, dg, db), function() return TableRGB(G(), key, dr, dg, db) end,
        function(r, g, b)
            SetTableRGB(G(), key, r, g, b)
            apply()
        end)
end
-- A dispel type's custom switch and color: the switch adds or removes the override the color edits, and writing the color
-- turns the switch on, so the editor re-reads both after either write.
local function DispelRows(spec)
    local dispelType, path = spec.key, "auras.dispel." .. spec.path
    local function SetCustom(value) M._SetDispelTypeColorEnabled(dispelType, value) end
    local color = ColorRow(path .. ".color", dispelType .. " color", "auras", nil,
        function() return M._GetDispelTypeRGB(dispelType, true) end,
        function(r, g, b) M._SetDispelTypeRGB(dispelType, r, g, b) end)
    color.scope, color.unlabeled, color.dependents = "general", true, true
    return { color = color, switch = { path = path .. ".enabled", kind = "toggle", label = dispelType .. " custom", switch = true,
        scope = "general", domain = "auras", dependents = true, set = SetCustom,
        get = function() return M._HasDispelTypeColorOverride(dispelType) end } }
end
local DISPEL_ROWS = {}
for i, spec in ipairs(M.DISPEL_COLOR_SPECS) do DISPEL_ROWS[i] = DispelRows(spec) end
local function ClassDefaultRGB(token)
    local rc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if rc then return rc.r, rc.g, rc.b end
    return 1, 1, 1
end
local function ClassColorRGB(token)
    local r, g, b = ClassDefaultRGB(token)
    return ApiRGB("GetClassColor", r, g, b, token)
end
function M._ContextGetAuraSafeRGB()
    local color = G().aurasCooldownTextSafeColor
    if type(color) == "table" then
        return TableRGB(G(), "aurasCooldownTextSafeColor", 1, 1, 1)
    end
    return M._ContextConfiguredGlobalFontRGB()
end
function M._ContextSetAuraSafeRGB(r, g, b)
    G().aurasCooldownTextSafeColor = { r, g, b }
    ApplyAuraColors()
end
local function ResetAuraColorSettings()
    local g = G()
    g.aurasCooldownTextUseBuckets = false
    g.aurasCooldownTextSafeColor = nil
    g.aurasCooldownTextWarningColor = { 1.00, 0.85, 0.20 }
    g.aurasCooldownTextUrgentColor = { 1.00, 0.55, 0.10 }
    g.aurasCooldownTextSafeSeconds = 60
    g.aurasCooldownTextWarningSeconds = 15
    g.aurasCooldownTextUrgentSeconds = 5
    g.dispelTypeColorOverrides = nil
    ApplyAuraColors()
end
-- Writes one color prefix to the general baseline and to every unit frame copy.
local function SetGeneralAndUnitRGB(prefix, r, g, b)
    local db = DB()
    for _, key in ipairs(Schema.ALL_UNIT_COLOR_ROWS) do
        db[key] = db[key] or {}
        db[key][prefix .. "R"], db[key][prefix .. "G"], db[key][prefix .. "B"] = r, g, b
    end
end
local function SetAllPortraitRGB(prefix, r, g, b)
    SetGeneralAndUnitRGB(prefix, r, g, b)
    ApplyPortraitColors(prefix)
end
--- Texture layer colors mirror the portrait pattern: the Colors page writes the
--- general baseline plus every unit's copy, while the unit accordion edits only
--- its own frame. Refreshes are cold path (one re-stamp per frame).
function M._ApplyTextureLayerColors()
    Req.MSUF_RefreshUnitTextureLayers()
    MSUF.UFPreview.RequestRefresh("MSUF2_TEXLAYER")
end
function M._SetAllTextureLayerRGB(prefix, r, g, b)
    SetGeneralAndUnitRGB(prefix, r, g, b)
    M._ApplyTextureLayerColors()
end
-- The Power Bar Colors switch (a row definition, as above) and the context-color registry's power mode.
M.PowerBarColorByClass = { path = "power.color_by_class", kind = "toggle", label = "Power bar color by class", scope = "colors",
    domain = "powerColors",
    get = function()
        local g = G()
        return tostring(g.powerColorMode or g.powerBarColorMode or "power"):lower() == "class"
    end,
    write = { source = G, convert = function(enabled) return enabled and "class" or "power" end,
        after = ApplyColors } --[[schema setter: J5.Colors.PowerMode]]
}
-- Set, not set: a row's set would turn the editor's declaration into a custom setter; only the registry calls this one.
M.PowerBarColorByClass.Set = Schema.Setter({ id = "colors.powerColorMode", kind = "toggle",
    setting = "general.powerColorMode", write = M.PowerBarColorByClass.write })

-- Explicit load-time exports for the following responsibility modules.
Parts.ApiCall = ApiCall
Parts.ApiRGB = ApiRGB
Parts.ApiSetRGB = ApiSetRGB
Parts.ApiValue = ApiValue
Parts.ApplyAuraColors = ApplyAuraColors
Parts.ApplyBossTargetHighlightColor = ApplyBossTargetHighlightColor
Parts.ApplyCastbarColors = ApplyCastbarColors
Parts.ApplyColors = ApplyColors
Parts.ApplyGameplayColors = ApplyGameplayColors
Parts.ApplyGlobalOutlineColor = ApplyGlobalOutlineColor
Parts.ApplyPortraitColors = ApplyPortraitColors
Parts.ApplyUnitframeColorWithReload = ApplyUnitframeColorWithReload
Parts.COLOR_DATA = COLOR_DATA
Parts.ApiColorRows, Parts.ColorRow, Parts.RowMeta, Parts.TableColorRow = ApiColorRows, ColorRow, RowMeta, TableColorRow
Parts.DISPEL_ROWS = DISPEL_ROWS
Parts.CP = CP
Parts.ClassColorRGB = ClassColorRGB
Parts.FactoryRGB, Parts.IsColorSaved, Parts.SavedDefault = FactoryRGB, IsColorSaved, SavedDefault
Parts.ResetGeneralRGBAs = ResetGeneralRGBAs
Parts.ClassDefaultRGB = ClassDefaultRGB
Parts.ClearRGB = ClearRGB
Parts.ColorAPI = ColorAPI
Parts.CurrentApplyService = CurrentApplyService
Parts.CurrentBarsScope = CurrentBarsScope
Parts.DB = DB
Parts.FILE = FILE
Parts.G = G
Parts.GP = GP
Parts.Gameplay = Gameplay
Parts.GeneralRGB = GeneralRGB
Parts.GeneralRGBAlias = GeneralRGBAlias
Parts.GradientScopeGet = GradientScopeGet
Parts.GradientScopeSet = GradientScopeSet
Parts.HighlightRGB = HighlightRGB
Parts.Meta = Meta
Parts.NormalizeScopeKey = NormalizeScopeKey
Parts.Opt = Opt
Parts.ReadNameColor = ReadNameColor
Parts.RequestGeneral = RequestGeneral
Parts.ResetAuraColorSettings = ResetAuraColorSettings
Parts.ResetNPCColors = ResetNPCColors
Parts.ResetUnitframeColors = ResetUnitframeColors
Parts.SchemaRowSpec = SchemaRowSpec
Parts.ScopeHasOverride = ScopeHasOverride
Parts.SetAllPortraitRGB = SetAllPortraitRGB
Parts.SetGeneralRGB = SetGeneralRGB
Parts.SetGeneralRGBAlias = SetGeneralRGBAlias
Parts.SetHighlightRGB = SetHighlightRGB
Parts.SetTableRGB = SetTableRGB
Parts.TableRGB = TableRGB
Parts.ValueTextPairs = ValueTextPairs
Parts.floor = floor
Parts.max = max
Parts.min = min
-- Helpers the Group, Resources and Context models pick from M.ColorsPage when they load.
CP.CurrentApplyService = CurrentApplyService
CP.RequestGeneral = RequestGeneral
CP.ApplyColors = ApplyColors
CP.ApplyUnitframeColorWithReload = ApplyUnitframeColorWithReload
CP.ApplyCastbarColors = ApplyCastbarColors
CP.ApplyBossTargetHighlightColor = ApplyBossTargetHighlightColor
CP.ApplyGameplayColors = ApplyGameplayColors
CP.ApplyAuraColors = ApplyAuraColors
CP.ApplyGlobalOutlineColor = ApplyGlobalOutlineColor
CP.ColorAPI = ColorAPI
CP.ApiCall = ApiCall
CP.ApiRGB = ApiRGB
CP.ApiSetRGB = ApiSetRGB
CP.GeneralRGB = GeneralRGB
-- A unit frame's own One color (healthBarColorR/G/B) once all three channels are set, else the All frames color.
function CP.OwnHealthRGB(unitKey)
    local conf = DB()[unitKey]
    if type(conf) == "table" and type(conf.healthBarColorR) == "number" and type(conf.healthBarColorG) == "number"
        and type(conf.healthBarColorB) == "number" then
        return conf.healthBarColorR, conf.healthBarColorG, conf.healthBarColorB
    end
    return GeneralRGB("unifiedBar", 0.10, 0.60, 0.90)
end
CP.SetGeneralRGB = SetGeneralRGB
CP.GeneralRGBAlias = GeneralRGBAlias
CP.SetGeneralRGBAlias = SetGeneralRGBAlias
CP.TableRGB = TableRGB
CP.SetTableRGB = SetTableRGB
CP.HighlightRGB = HighlightRGB
CP.SetHighlightRGB = SetHighlightRGB
CP.ClassDefaultRGB = ClassDefaultRGB
CP.ClassColorRGB = ClassColorRGB
CP.SetAllPortraitRGB = SetAllPortraitRGB
CP.COLOR_DATA = COLOR_DATA
CP.COLOR_POWER_TOKENS = COLOR_DATA.POWER_TOKENS
CP.COLOR_CP_TOKENS = COLOR_DATA.CP_TOKENS
