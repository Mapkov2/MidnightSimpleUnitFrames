-- Unit and group editor helpers without UI: the factory profile, name-anchor filtering, the health change, dispel symbol
-- and portrait choice lists, the fill mode switch, the health text modes and the text slot state. The section header
-- status, the scope copy popup, the health change demo, the anchor editor and the drag rows are tools
-- (Tools/MSUF_Menu2_Tools_UnitSectionShared.lua); both files fill M.UnitSectionsShared.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_UnitSectionShared.lua"
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local Shared = M.UnitSectionsShared or {}
M.UnitSectionsShared = Shared
local pairs = pairs
local tostring = tostring
local type = type

-- The editor's Reset compares against the factory profile, a constant of the
-- session: decode it once instead of on every page build. Callers only read it.
local factoryProfile
function Shared.FactoryProfile()
    if factoryProfile then return factoryProfile end
    local create = MSUF.MSUF_CreateFactoryDefaultProfile or MSUF.Require("MSUF_CreateFactoryDefaultProfile", FILE)
    local profile = create()
    if type(profile) == "table" then factoryProfile = profile end
    return factoryProfile
end
local function IsNameRelativeAnchor(value)
    return value == "NAMERIGHT" or value == "NAMELEFT"
end
local DISABLED_NAME_ANCHOR_VALUE_CACHE = setmetatable({}, { __mode = "k" })
function Shared.DisabledNameAnchorValues(values)
    if type(values) ~= "table" then return {} end
    local cached = DISABLED_NAME_ANCHOR_VALUE_CACHE[values]
    if cached then return cached end
    local out = {}
    for i = 1, #(values or {}) do
        local item = values[i]
        if type(item) == "table" then
            local value = item.value or item.key or item[2] or item[1]
            local copy = {}
            for k, v in pairs(item) do copy[k] = v end
            copy.disabled = IsNameRelativeAnchor(value)
            out[#out + 1] = copy
        else
            out[#out + 1] = item
        end
    end
    DISABLED_NAME_ANCHOR_VALUE_CACHE[values] = out
    return out
end
-- Health change styles for the Basics dropdowns (Unit and Group): value, label,
-- tooltip. Each list row plays its style on a small sample bar while the list
-- is open (MSUF_Menu2_Dropdowns.lua); the core names the same styles
-- (MSUF_UF_Elements_LossFx.lua).
local HEALTH_CHANGE_CHOICES = {
    loss = {
        { "instant", "Instant", "Health jumps to its new value." },
        { "smooth", "Smooth", "Health glides to its new value." },
        { "chunked", "Chunked", "Health drops at once; the lost part stays lit for a moment, then fades." },
        { "smoothtrail", "Smooth with trail", "Health glides down; the lost part stays lit behind it, then fades." },
        { "slide", "Trailing", "Health drops at once; the lost part waits half a second, then slides after it." },
        { "ember", "Ember", "Health glides down; the lost part glows like embers, slides after it and burns out." },
        { "liquid", "Liquid", "Health glides down; the lost part drains after it like liquid, its surface rolling." },
        { "drop", "Falling", "Health drops at once; the lost part breaks off and falls out of the bar." },
        { "flash", "Flash", "Health drops at once; the lost part flashes bright and fades quickly." },
        { "sparks", "Sparks", "Health drops at once; sparks fly out of the lost part while it fades." },
    },
    gain = {
        { "none", "None", "Heals move the fill without an extra effect." },
        { "glow", "Golden glow", "The healed part lights up gold for a moment." },
        { "flash", "Green flash", "The healed part flashes green briefly." },
        { "sweep", "Light sweep", "A band of light runs through the healed part." },
        { "ghost", "Heal preview",
            "The new health shows pale at once and the fill glides into it. The fill always glides with this style." },
    },
    edge = {
        { "none", "None", "The fill edge stays plain." },
        { "flare", "Flare", "The fill edge flares briefly on every health change." },
        { "splash", "Splash", "A liquid wave runs along the fill edge on every health change." },
    },
}
local HEALTH_CHANGE_KEYS = { loss = "healthLossStyle", gain = "healthGainStyle", edge = "healthEdgeStyle" }
local HEALTH_CHANGE_STILL = { instant = true, none = true }
local healthChangeLists, healthChangeValid = {}, {}
for kind, rows in pairs(HEALTH_CHANGE_CHOICES) do
    local valid = {}
    for _, row in ipairs(rows) do valid[row[1]] = true end
    healthChangeValid[kind] = valid
end
--- The dropdown rows of one kind. currentConf (optional) returns the settings
--- table the dropdown edits: each row then plays its style together with the
--- frame's current picks of the other two kinds. Without it the heal and edge
--- rows play on a gliding fill.
function Shared.HealthChangeChoices(kind, currentConf, reverseKey)
    local items = not currentConf and healthChangeLists[kind]
    if items then return items end
    items = {}
    local read
    if currentConf then
        -- Pooled rows read the edited frame's direction on each paint.
        reverseKey = reverseKey or "reverseFillBars"
        read = function()
            local conf = currentConf()
            if not conf then return end
            return Shared.HealthChangeStyle(conf, "loss"), Shared.HealthChangeStyle(conf, "gain"),
                Shared.HealthChangeStyle(conf, "edge"), conf[reverseKey] == true, conf.verticalFillBars == true
        end
    end
    for i, row in ipairs(HEALTH_CHANGE_CHOICES[kind]) do
        local style = { loss = kind == "loss" and row[1] or nil, gain = kind == "gain" and row[1] or nil,
            edge = kind == "edge" and row[1] or nil, read = read }
        items[i] = { value = row[1], text = row[2], tooltip = row[3] }
        -- Instant and None have no motion: a sample bar would only look like a color setting.
        if not HEALTH_CHANGE_STILL[row[1]] then
            items[i].previewKind, items[i].barPreview = "barOverlay", { healthChange = style }
        end
    end
    if not currentConf then healthChangeLists[kind] = items end
    return items
end

-- Style colours (MSUF_UF_Elements_LossFx.lua keeps the same list): context color
-- id, label, general key prefix, default. The style a frame uses names its own.
local HEALTH_FX_COLORS = {
    { "health_fx.ember", "Ember", "healthFxEmberColor", 1, 0.55, 0.08 },
    { "health_fx.spark", "Sparks", "healthFxSparkColor", 1, 0.78, 0.38 },
    { "health_fx.glow", "Golden glow", "healthFxGlowColor", 1, 0.86, 0.45 },
    { "health_fx.flash", "Green flash", "healthFxFlashColor", 0.55, 1, 0.55 },
    { "health_fx.sweep", "Light sweep", "healthFxSweepColor", 1, 1, 0.85 },
    { "health_fx.ghost", "Heal preview", "healthFxGhostColor", 0.8, 1, 0.8 },
    { "health_fx.flare", "Flare", "healthFxFlareColor", 1, 0.95, 0.8 },
    { "health_fx.splash", "Splash", "healthFxSplashColor", 1, 0.96, 0.9 },
}
Shared.HEALTH_FX_COLORS = HEALTH_FX_COLORS
local HEALTH_FX_COLOR_OF = {
    loss = { ember = "health_fx.ember", sparks = "health_fx.spark", liquid = "health_fx.splash" },
    gain = { glow = "health_fx.glow", flash = "health_fx.flash", sweep = "health_fx.sweep", ghost = "health_fx.ghost" },
    edge = { flare = "health_fx.flare", splash = "health_fx.splash" },
}
-- Loss styles that paint the lost part in Health loss glow.
local HEALTH_LOSS_GLOW_STYLES = { chunked = true, smoothtrail = true, slide = true, liquid = true, drop = true,
    flash = true, sparks = true }
--- Appends the context color ids the frame's health change styles paint with.
function Shared.AppendHealthChangeColorRefs(conf, refs)
    local loss = Shared.HealthChangeStyle(conf, "loss")
    if HEALTH_LOSS_GLOW_STYLES[loss] then refs[#refs + 1] = "bar.health_loss" end
    local seen = {}
    for _, kind in ipairs({ "loss", "gain", "edge" }) do
        local id = HEALTH_FX_COLOR_OF[kind][Shared.HealthChangeStyle(conf, kind)]
        if id and not seen[id] then
            seen[id] = true
            refs[#refs + 1] = id
        end
    end
    return refs
end
--- The saved key of a health change dropdown ("loss", "gain" or "edge").
function Shared.HealthChangeKey(kind) return HEALTH_CHANGE_KEYS[kind] end
--- The style a frame uses now; an unset style follows the legacy fill switches the
--- same way the core compile does (MSUF_UF_Elements_LossFx.lua). Menu builds that run
--- without the unit frame engine (search index projection) read it too.
function Shared.HealthChangeStyle(conf, kind)
    conf = conf or {}
    local value = conf[HEALTH_CHANGE_KEYS[kind]]
    if healthChangeValid[kind][value] then return value end
    if kind == "loss" then
        if conf.emberFill == true then return "ember" end
        if conf.chunkedFill == true then return "chunked" end
        return conf.smoothFill == true and "smooth" or "instant"
    end
    return kind == "gain" and conf.healFlash == true and "glow" or "none"
end
-- Smooth and chunked fill exclude each other: switching one on switches its peer off.
-- family ("health" or "power") names the refresh reason and the history source.
function Shared.SetFillMode(ctx, unit, family, key, peerKey, value, reason, historyLabel, opts)
    value = value == true
    local function Write()
        local conf = M.GetUnitDB(unit)
        local changed = conf[key] ~= value
        conf[key] = value
        if value and conf[peerKey] ~= false then
            conf[peerKey] = false
            changed = true
        end
        if not changed then return false end
        M.RequestUnitDomains(unit, reason, opts)
        if M.RequestRefresh then M.RequestRefresh(ctx, "unit-" .. family .. "-fill-mode") end
        return true
    end
    return M.RunWithHistory(historyLabel, "unit:" .. tostring(unit) .. ":" .. family .. "FillMode", Write)
end
-- The Dispel Symbol style choices the Unit and Group pages offer; each caller gets its own list.
function Shared.DispelSymbolStyles()
    return M.ValueTextList(
        "BLIZZARD", "Blizzard symbol",
        "BLIZZARD_RING", "Blizzard ring + symbol",
        "BLIZZARD_BORDER", "Blizzard ring",
        "MSUF_LETTERS", "MSUF Letters",
        "MSUF_SHAPES", "MSUF Shapes",
        "MSUF_GLYPHS", "MSUF Glyphs",
        "MSUF_MINIMAL", "MSUF Minimal")
end
-- The nine points a frame or part sits on, named for the player (never the raw anchor word); each caller gets its own list.
function Shared.PointValues()
    return M.ValueTextList(
        "TOPLEFT", "Top left", "TOP", "Top", "TOPRIGHT", "Top right",
        "LEFT", "Left", "CENTER", "Center", "RIGHT", "Right",
        "BOTTOMLEFT", "Bottom left", "BOTTOM", "Bottom", "BOTTOMRIGHT", "Bottom right")
end
-- The portrait placement choices the Unit and Group pages offer; each caller gets its own lists.
function Shared.PortraitPlacementValues()
    local VT = M.ValueTextList
    return {
        modes = VT("ATTACHED", "Attached to bar", "DETACHED", "Detached", "OVERLAY", "Overlay on bar"),
        points = Shared.PointValues(),
        overlay = VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right", "FULL", "Fill bar"),
        borderArt = VT("FLAT", "Flat", "RELIEF", "Relief"),
        borderDirection = VT("UP", "Up", "RIGHT", "Right", "DOWN", "Down", "LEFT", "Left"),
    }
end
local HEALTH_ABSORB_BASE = {
    CURRENTABSORB = "CURRENT", FULLVALUEABSORB = "FULLVALUE", MAXABSORB = "MAX", DEFICITABSORB = "DEFICIT",
    CURMAXABSORB = "CURMAX", PERCENTABSORB = "PERCENT", CURPERCENTABSORB = "CURPERCENT",
    CURMAXPERCENTABSORB = "CURMAXPERCENT", MAXPERCENTABSORB = "MAXPERCENT",
    PERCENTCURABSORB = "PERCENTCUR", PERCENTMAXABSORB = "PERCENTMAX", PERCENTCURMAXABSORB = "PERCENTCURMAX",
}
local HEALTH_ABSORB_MODE = {}
for mode, base in pairs(HEALTH_ABSORB_BASE) do HEALTH_ABSORB_MODE[base] = mode end
function Shared.HealthBaseMode(mode)
    if mode == "ABSORB" then return "NONE" end
    return HEALTH_ABSORB_BASE[mode] or mode or "NONE"
end
function Shared.HealthModeHasAbsorb(mode)
    return mode == "ABSORB" or HEALTH_ABSORB_BASE[mode] ~= nil
end
function Shared.HealthModeSupportsAbsorb(mode)
    local base = Shared.HealthBaseMode(mode)
    return base == "NONE" or HEALTH_ABSORB_MODE[base] ~= nil
end
function Shared.HealthModeWithAbsorb(mode, enabled)
    local base = Shared.HealthBaseMode(mode)
    if enabled ~= true then return base end
    if base == "NONE" then return "ABSORB" end
    return HEALTH_ABSORB_MODE[base] or base
end
function Shared.HealthBaseModeValues(values)
    local filtered = {}
    for i = 1, #(values or {}) do
        local item = values[i]
        local value = item and (item.value or item.key)
        if value ~= "ABSORB" and HEALTH_ABSORB_BASE[value] == nil then filtered[#filtered + 1] = item end
    end
    return filtered
end
function Shared.MakeTextSlotState(owner, scopeKeyFn, slotTableName, moveTableName, resolveSlot)
    -- Unit and group text pages both keep transient UI state for the selected text slot
    -- and for the "move all slots together" toggle. Keep the storage names explicit so
    -- callers preserve their existing SavedVariables-free behaviour and focus routing.
    owner = owner or M
    owner[slotTableName] = owner[slotTableName] or {}
    owner[moveTableName] = owner[moveTableName] or {}
    local function ScopeKey()
        local key = scopeKeyFn and scopeKeyFn()
        return key or "default"
    end
    local state = {}
    function state.CurrentSlot(kind)
        local byScope = owner[slotTableName][ScopeKey()]
        local slot = byScope and byScope[kind] or "center"
        if slot ~= "left" and slot ~= "center" and slot ~= "right" then slot = "center" end
        return resolveSlot and resolveSlot(slot) or slot
    end
    function state.SlotFontSizeKey(kind)
        return M.TextSlotFontSizeKey(kind, state.CurrentSlot(kind))
    end
    function state.FontSize(kind, conf, general, fallback)
        return MSUF.UF.Shared.ResolveTextSlotFontSize(conf, general, state.SlotFontSizeKey(kind), fallback)
    end
    return state
end
