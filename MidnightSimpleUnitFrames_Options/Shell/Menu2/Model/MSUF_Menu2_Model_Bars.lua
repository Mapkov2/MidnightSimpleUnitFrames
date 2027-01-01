local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
-- Load-time dependency handoff; runtime callbacks retain their original local bindings.
local Parts = {}
M.GlobalBarsParts = Parts
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Bars.lua"
-- Core functions the Bars model calls by their global names: required here at load.
M.RequireGlobals(FILE, { "MSUF_ApplyRoundedUnitframes" })
local RefreshTempMaxHealthBars = MSUF.Require("MSUF_RefreshTempMaxHealth", FILE)
local RequestPreviewRefresh = MSUF.UFPreview.RequestRefresh

-- Bars model: the scope rules, saved-key routes, shared row declaration, gradient and outline writes behind the editor's
-- Bars rows. It updates DB through GlobalPage helpers and lets runtime refreshers repaint live frames.
local GP = M.GlobalPage or {}
local VT = M.ValueTextList
local floor = math.floor
local max = math.max
local min = math.min
local UNITFRAME_DISPEL_AURA_UNITS = { "player", "target", "focus", "pet", "boss", "arena" }
-- The shape writes the menu shares with the host API (Runtime/MSUF_FrameShapes.lua in the core).
local FrameShapes = MSUF.FrameShapes
local SLANTED_PRESET_UNITS, SLANTED_PRESET_GROUPS = FrameShapes.UNIT_KEYS, FrameShapes.GROUP_KEYS
local SLANTED_DIRECTION_VALUES = VT(
    "RIGHT_DOWN", "Right edge: lower corner", "RIGHT_UP", "Right edge: upper corner",
    "LEFT_DOWN", "Left edge: lower corner", "LEFT_UP", "Left edge: upper corner",
    "BOTH_DOWN", "Both edges: lower corners", "BOTH_UP", "Both edges: upper corners")
local SLANTED_SCOPED_DIRECTION_VALUES = VT("DEFAULT", "Same as All frames")
for i = 1, #SLANTED_DIRECTION_VALUES do
    SLANTED_SCOPED_DIRECTION_VALUES[#SLANTED_SCOPED_DIRECTION_VALUES + 1] = SLANTED_DIRECTION_VALUES[i]
end
-- A frame that follows shows the All frames direction, as All frames reads it (an unknown one cuts the right edge low).
SLANTED_SCOPED_DIRECTION_VALUES[1].shown = function()
    local shared = GP.Bars().slantedBarDirection
    for i = 1, #SLANTED_DIRECTION_VALUES do
        if SLANTED_DIRECTION_VALUES[i].value == shared then return SLANTED_DIRECTION_VALUES[i].text end
    end
    return SLANTED_DIRECTION_VALUES[1].text
end
local GRADIENT_DIR_KEYS, PRIORITY_LABELS = GP.GRADIENT_DIR_KEYS or {}, GP.PRIORITY_LABELS or {}
local DISPEL_TRIGGERS = VT("BY_ME", "Dispellable by me", "BY_RAID", "Dispellable by group",
    "DISPEL_TYPE", "Any dispel type")
local DISPEL_SHOW_ON = VT("FRIENDLY", "Friendly", "ENEMY", "Enemy", "BOTH", "Both")
local DB, G, Bars, ReadG, ReadGBool, ReadB = GP.DB, GP.G, GP.Bars, GP.ReadG, GP.ReadGBool, GP.ReadB
local ScopeDBKeys, ScopeHasOverride, ScopeSetOverride, CurrentBarsScope = GP.ScopeDBKeys, GP.ScopeHasOverride, GP.ScopeSetOverride, GP.CurrentBarsScope
local IsGFScope, BarScopeGet, BarScopeSet, BarScopeGetBars = GP.IsGFScope, GP.BarScopeGet, GP.BarScopeSet, GP.BarScopeGetBars
local BarScopeSetBars, GradientScopeGet, GradientScopeSet = GP.BarScopeSetBars, GP.GradientScopeGet, GP.GradientScopeSet
local GradientScopeHasExplicit, TextureValues = GP.GradientScopeHasExplicit, GP.TextureValues
local PriorityOrder, PriorityColor = GP.PriorityOrder, GP.PriorityColor
local ApplyBars, ControlMeta = GP.ApplyBars, GP.ControlMeta
local BAR_SETTING_BY_PATH = {
    ["highlight.boss_target.mode"] = "general.bossTargetOutlineMode",
    ["rounded.roundedFramesEnabled"] = "bars.roundedFramesEnabled",
    ["rounded.roundedUnitFrames"] = "bars.roundedUnitFrames",
    ["rounded.roundedGroupFrames"] = "bars.roundedGroupFrames",
    ["rounded.roundedPowerBars"] = "bars.roundedPowerBars",
    ["rounded.roundedCastbars"] = "bars.roundedCastbars",
    ["rounded.roundedClassResources"] = "bars.roundedClassResources",
    ["rounded.roundedMouseover"] = "bars.roundedMouseover",
    ["rounded.roundedCornerStrength"] = "bars.roundedCornerStrength",
    ["slanted.enabled"] = "bars.slantedBarsEnabled",
    ["slanted.units"] = "bars.slantedUnitFrames",
    ["slanted.groups"] = "bars.slantedGroupFrames",
    ["slanted.power"] = "bars.slantedPowerBars",
    ["slanted.mouseover"] = "bars.slantedMouseover",
    ["slanted.castbars"] = "bars.slantedCastbars",
    ["slanted.class_resources"] = "bars.slantedClassResources",
    ["slanted.direction"] = "bars.slantedBarDirection",
    ["power.realtime_text"] = "bars.realtimePowerText",
    ["textures.power_foreground"] = "bars.powerBarTexture",
    ["textures.power_background"] = "bars.powerBarBgTexture",
}
local BAR_ACTION_BY_PATH = {
    ["scope.overrides.reset"] = "reset_all_scoped_global_bars_overrides",
}
local BAR_DYNAMIC_SETTING_SUFFIX_BY_PATH = {
    ["scope.override.enabled"] = "override",
    ["textures.foreground"] = "barTexture",
    ["textures.background"] = "barBackgroundTexture",
    ["gloss.health.enabled"] = "healthGlossEnabled",
    ["gloss.health.strength"] = "healthGlossStrength",
    ["gloss.power.enabled"] = "powerGlossEnabled",
    ["gloss.power.strength"] = "powerGlossStrength",
    ["gradient.enableGradient"] = "enableGradient",
    ["gradient.enablePowerGradient"] = "enablePowerGradient",
    ["gradient.health.strength"] = "gradientStrength",
    ["gradient.power.strength"] = "powerGradientStrength",
    ["temp_max_health.enabled"] = "tempMaxHealthEnabled",
    ["temp_max_health.texture"] = "tempMaxHealthTexture",
    ["temp_max_health.color"] = "tempMaxHealthColorR",
    ["temp_max_health.opacity"] = "tempMaxHealthOpacity",
    ["temp_max_health.background_opacity"] = "tempMaxHealthBackgroundOpacity",
    ["absorb.display_mode"] = "absorbTextMode",
    ["absorb.absorbAnchorMode"] = "absorbAnchorMode",
    ["absorb.absorbBarOpacity"] = "absorbBarOpacity",
    ["absorb.absorbBarTexture"] = "absorbBarTexture",
    ["absorb.healAbsorbBarOpacity"] = "healAbsorbBarOpacity",
    ["absorb.healAbsorbBarTexture"] = "healAbsorbBarTexture",
    ["absorb.healPredAnchorMode"] = "healPredAnchorMode",
    ["absorb.heal_prediction.enabled"] = "healPredEnabled",
    ["absorb.heal_prediction.all_healers"] = "healPredAllHealers",
    ["absorb.healPredEnabled"] = "healPredEnabled",
    ["absorb.positive.enabled"] = "enableAbsorbBar",
    ["absorb.positive.anchor"] = "absorbAnchorMode",
    ["absorb.positive.height"] = "absorbBarHeight",
    ["absorb.positive.offset_y"] = "absorbBarOffsetY",
    ["absorb.positive.texture"] = "absorbBarTexture",
    ["absorb.positive.opacity"] = "absorbBarOpacity",
    ["absorb.positive.over_absorb"] = "overAbsorbOverlay",
    ["absorb.positive.full_health_stripe"] = "fullHealthAbsorbStripe",
    ["absorb.negative.enabled"] = "healAbsorbEnabled",
    ["absorb.negative.anchor"] = "healAbsorbAnchorMode",
    ["absorb.negative.height"] = "healAbsorbBarHeight",
    ["absorb.negative.offset_y"] = "healAbsorbBarOffsetY",
    ["absorb.negative.texture"] = "healAbsorbBarTexture",
    ["absorb.negative.opacity"] = "healAbsorbBarOpacity",
    ["absorb.heal_prediction.anchor"] = "healPredAnchorMode",
    ["absorb.heal_prediction.height"] = "healPredictionBarHeight",
    ["absorb.heal_prediction.offset_y"] = "healPredictionBarOffsetY",
    ["absorb.heal_prediction.texture"] = "healPredictionBarTexture",
    ["absorb.heal_prediction.opacity"] = "healPredictionBarOpacity",
    ["absorb.over_absorb_overlay"] = "overAbsorbOverlay",
    ["absorb.full_health_stripe"] = "fullHealthAbsorbStripe",
    ["outline.thickness"] = "barOutlineThickness",
    ["outline.layer"] = "barOutlineLayer",
    ["outline.texture"] = "barOutlineTexture",
    ["outline.class_color"] = "barOutlineClassColor",
    ["outline.inside"] = "barOutlineInside",
    ["outline.color"] = "barOutlineColor",
    ["highlight.border_thickness"] = "highlightBorderThickness",
    ["highlight.border_mode.aggroOutlineMode"] = "aggroOutlineMode",
    ["highlight.aggro.roles"] = "aggroMode",
    ["highlight.border_mode.dispelOutlineMode"] = "dispelOutlineMode",
    ["highlight.dispel.trigger"] = "dispelBorderTrigger",
    ["highlight.dispel.show_on"] = "dispelBorderShowOn",
    ["highlight.border_mode.purgeOutlineMode"] = "purgeOutlineMode",
    ["highlight.priority.enabled"] = "hlPrioEnabled",
}
-- Most scope routes share their general key and suffix. Keep only the
-- multi-key and bars-table routes explicit, so both metadata views agree.
local Rows = { Schema = M.ControlSchema, keys = (function()
    local keys = {
        ["slanted.direction"] = { "bars.slantedBarDirection", "player.slantedBarDirection", "target.slantedBarDirection",
            "targettarget.slantedBarDirection", "focus.slantedBarDirection", "focustarget.slantedBarDirection",
            "pet.slantedBarDirection", "pettarget.slantedBarDirection", "boss.slantedBarDirection", "arena.slantedBarDirection",
            "gf_party.slantedBarDirection", "gf_raid.slantedBarDirection", "gf_mythicraid.slantedBarDirection" },
        ["temp_max_health.color"] = {
            "general.tempMaxHealthColor", "general.tempMaxHealthColorR", "general.tempMaxHealthColorG", "general.tempMaxHealthColorB",
        },
        ["absorb.heal_prediction.enabled"] = { "general.healPredEnabled", "general.showSelfHealPrediction" },
        ["absorb.healPredEnabled"] = { "general.healPredEnabled", "general.showSelfHealPrediction" },
        ["absorb.positive.enabled"] = { "general.enableAbsorbBar", "general.absorbTextMode" },
        ["outline.thickness"] = { "bars.barOutlineThickness" },
        ["outline.layer"] = { "bars.barOutlineLayer" },
        ["outline.texture"] = { "bars.barOutlineTexture" },
        ["outline.class_color"] = { "bars.barOutlineClassColor" },
        ["outline.inside"] = { "bars.barOutlineInside" },
        ["power.smooth_fill"] = { "bars.smoothPowerBar" },
        ["power.chunked_fill"] = { "bars.chunkedPowerBar" },
    }
    for path, suffix in pairs(BAR_DYNAMIC_SETTING_SUFFIX_BY_PATH) do
        if path ~= "scope.override.enabled" and not keys[path] then
            keys[path] = { "general." .. suffix }
        end
    end
    return keys
end)() }
local BAR_DYNAMIC_SETTING_PATTERNS_BY_PATH = {
    ["absorb.positive.enabled"] = {
        "^barScope%.[%w_]+%.enableAbsorbBar$",
        "^barScope%.[%w_]+%.absorbTextMode$",
    },
    ["temp_max_health.color"] = {
        "^barScope%.[%w_]+%.tempMaxHealthColor$",
        "^barScope%.[%w_]+%.tempMaxHealthColor[RGB]$",
    },
}
local function IsDynamicBarPath(path)
    path = tostring(path or "")
    return path == "scope.override.enabled"
        or path == "power.smooth_fill"
        or path == "power.chunked_fill"
        or path:find("^textures%.") ~= nil
        or path:find("^gradient%.") ~= nil
        or path:find("^gloss%.") ~= nil
        or path:find("^temp_max_health%.") ~= nil
        or path:find("^absorb%.") ~= nil
        or path:find("^outline%.") ~= nil
        or (path:find("^highlight%.") ~= nil and path ~= "highlight.boss_target.mode")
end
local function Meta(path, classification, exact)
    local resolved = {}
    if type(exact) == "table" then
        for key, value in pairs(exact) do resolved[key] = value end
    end
    resolved.settingKey = resolved.settingKey or BAR_SETTING_BY_PATH[path]
    resolved.actionKey = resolved.actionKey or BAR_ACTION_BY_PATH[path]
    -- Release links open these scope-dependent controls in the shared scope (the
    -- route selects it, the hook confirms it); there they edit exactly this key.
    local linkKey = path == "absorb.heal_prediction.all_healers" and "general.healPredAllHealers"
        or path == "outline.texture" and "bars.barOutlineTexture" or nil
    if linkKey then
        resolved.searchPrepareKind, resolved.searchPrepareValue, resolved.searchPrepareSettingKey = "barsScope", "shared", linkKey
        resolved.prepareExactSearchTarget = function(_, target)
            return target.prepareValue == "shared" and CurrentBarsScope() == "shared"
        end
    end
    if path == "slanted.direction" then
        resolved.searchSettingKeys = Rows.keys[path]
    end
    local kind = classification or "setting"
    if (kind == "setting" or kind == "action") and not resolved.settingKey and not resolved.actionKey
        and IsDynamicBarPath(path)
    then
        resolved.searchSettingKeys = resolved.searchSettingKeys or Rows.keys[path]
        resolved.searchSettingKeyPatterns = resolved.searchSettingKeyPatterns
            or BAR_DYNAMIC_SETTING_PATTERNS_BY_PATH[path]
        local suffix = BAR_DYNAMIC_SETTING_SUFFIX_BY_PATH[path]
        if suffix and not resolved.searchSettingKeyPatterns then
            resolved.searchSettingKeyPatterns = { "^barScope%.[%w_]+%." .. suffix .. "$" }
        end
    end
    if kind == "setting" then
        local suffix = BAR_DYNAMIC_SETTING_SUFFIX_BY_PATH[path]
        local fields, shared, groups = suffix and { suffix }, "general"
        if path == "scope.override.enabled" then fields, shared, groups = { "hlOverride" }, nil, { "hlOverride", "barTextureOverride" }
        elseif path == "gradient.enableGradient" then fields = { "enableGradient", "gradientStrength" }
        elseif path == "gradient.enablePowerGradient" then fields = { "enablePowerGradient", "powerGradientStrength" }
        elseif path == "gradient.health.strength" then
            fields = { "gradientStrength", "powerGradientStrength", "powerGradientDirUp", "powerGradientDirDown",
                "powerGradientDirLeft", "powerGradientDirRight" }
        elseif path == "outline.color" then fields = { "barOutlineColorMode", "barOutlineColorR", "barOutlineColorG", "barOutlineColorB", "barOutlineColorA" }
        elseif path == "textures.background" then
            resolved.setting = Rows.Schema.Family({ "general.barBackgroundTexture", "gf_party.barBackgroundTexture", "gf_raid.barBackgroundTexture",
                "gf_mythicraid.barBackgroundTexture", "gf_party.barBgTexture", "gf_raid.barBgTexture", "gf_mythicraid.barBgTexture",
                "gf_party.barTextureOverride", "gf_raid.barTextureOverride", "gf_mythicraid.barTextureOverride",
                "gf_party.hlOverride", "gf_raid.hlOverride", "gf_mythicraid.hlOverride" })
        elseif path == "textures.foreground" then groups = { "barTexture", "barTextureOverride" }
        elseif path == "power.smooth_fill" or path == "power.chunked_fill" then
            resolved.setting = Rows.Schema.ScopedFields({ "powerSmoothFill", "powerChunkedFill" }, nil)
            resolved.setting.keys[#resolved.setting.keys + 1] = "bars.smoothPowerBar"
            resolved.setting.keys[#resolved.setting.keys + 1] = "bars.chunkedPowerBar"
        elseif path:match("^outline%.") and Rows.keys[path] then
            fields, shared = { Rows.keys[path][1]:match("%.(.+)$") }, "bars"
            -- The slider edits the current bar scope's own key: the layer shortcut selects that row.
            resolved.setting = Rows.Schema.ScopedFields(fields, shared, "hlOverride", groups)
            resolved.setting.resolve = function()
                local scope = CurrentBarsScope()
                return (scope == "shared" and "bars" or scope) .. "." .. fields[1]
            end
        elseif path == "highlight.boss_target.mode" then fields = { "bossTargetOutlineMode", "bossTargetHighlightEnabled" }
        elseif path == "highlight.priority.enabled" then fields = { "hlPrioEnabled", "highlightPrioEnabled" }
        elseif Rows.keys[path] then
            fields = {}
            for _, key in ipairs(Rows.keys[path]) do fields[#fields + 1] = key:match("%.(.+)$") end
        end
        if fields and not resolved.setting then resolved.setting = Rows.Schema.ScopedFields(fields, shared, "hlOverride", groups) end
    end
    return ControlMeta("opt_bars", "global", path, classification, resolved)
end
-- Field policies translate into the shared typed binders; input, history,
-- refusal and refresh remain with those native bindings. A `direct` row set passes
-- its plain reader, setter and apply functions instead of wrappers: they are
-- called as read(key, fallback, row.legacyKey), write(key, value, row.reason,
-- true) and changed(row.reason, row.gradientKind), so a slider drag step makes
-- no wrapper hop. A constant default is used as is, without a default call.
-- The declaration one row binds to its control: options is { read, write, changed, raw, direct }. The editor's Bars rows
-- (Specs/MSUF_Menu2_Specs_Bars.lua) read and write through it.
function Rows.Reader(options, row, kind)
    local read, direct = options.read, options.direct
    local fallback = row[3]
    local defaultIsFunction = type(fallback) == "function"
    local readArg = row
    if direct then readArg = row.legacyKey end
    -- Scalar row policy is fixed when the control is built; profile and
    -- scope values still resolve through the live reader on every refresh.
    local get, key = row.get, row[2]
    if not get and not defaultIsFunction then
        if row.readValue then
            local convert = row.readValue
            get = function() return convert(read(key, fallback, readArg), fallback) end
        elseif kind == "toggle" then
            if row.defaultOn and fallback then get = function() return read(key, fallback, readArg) ~= false end
            else get = function() return read(key, fallback, readArg) == true end end
        elseif kind == "slider" or row.numeric then
            get = function() return tonumber(read(key, fallback, readArg)) or fallback end
        else get = function() return read(key, fallback, readArg) end end
    elseif not get and not row.readValue and kind == "dropdown" and not row.numeric then
        -- Texture defaults read the current general profile on every call.
        get = function() return read(key, fallback() or fallback, readArg) end
    end
    return get
end
function Rows.Declaration(options, row, kind)
    local write, changed, raw, direct = options.write, options.changed, options.raw, options.direct
    local fallback = row[3]
    local defaultIsFunction = type(fallback) == "function"
    local get = Rows.Reader(options, row, kind)
    local function Default()
        return defaultIsFunction and fallback() or fallback
    end
    local function Set(value)
        local default = fallback
        if defaultIsFunction then default = fallback() or fallback end
        if row.writeValue then value = row.writeValue(value, default)
        elseif kind == "toggle" then value = value and true or false
        elseif kind == "slider" or row.numeric then value = tonumber(value) or default
        else value = value or (row.writeDefault ~= nil and row.writeDefault or default) end
        if row.skipEqual and raw(row[2]) == value then return end
        if row.beforeWrite then row.beforeWrite(value) end
        -- The default lets a value written back to what the frame inherits hand the key back to All frames.
        if direct then write(row[2], value, row.reason, true, default) else write(row[2], value, row, default) end
        if row.afterWrite then row.afterWrite(value) end
        if changed then
            if direct then changed(row.reason, row.gradientKind) else changed(row, value) end
        end
    end
    local meta = row.meta or Meta(row.path or row[2], row.classification, row.exact)
    local spec = { id = meta.controlId, kind = kind, key = row[2], labelKey = row[4][1],
        scope = "bars", applyDomain = row.domain or "bars", meta = meta,
        get = get, set = not row.write and (row.set or Set) or nil, write = row.write,
        writeTargets = row.writeTargets,
        companionWrites = row.companionWrites,
        customSetReason = row.customSetReason or "Writes scoped bar ownership markers, companion fields or preview commands." }
    if kind == "slider" then
        spec.range, spec.defaultSource = { row[4][2], row[4][3], row[4][4] }, Default
    end
    return spec
end
-- The options of a row that reads and writes through its own accessors: none of read, write, changed, raw or direct.
Rows.Commands = {}
-- A string `tip` on a row is the standard tooltip: the row label as title, with the
-- options named by `tipOpts` ("label" by default, or "plain" / "power"). Specs_Bars builds it.
Rows.tipOpts = {
    label = { hook = true, labelHit = true },
    plain = { hook = true },
    power = { hook = true, labelHit = true, labelHitWhenDisabled = true },
}
local HIGHLIGHT_ORDER_KEYS = { "dispel", "aggro", "purge", "bossTarget" }
local HIGHLIGHT_ORDER_ALLOWED = { dispel = true, aggro = true, purge = true, bossTarget = true }
local HIGHLIGHT_ORDER_VALUES = {}
local function BuildHighlightOrderValues(prefix, used)
    if #prefix == #HIGHLIGHT_ORDER_KEYS then
        local value = table.concat(prefix, ",")
        HIGHLIGHT_ORDER_VALUES[#HIGHLIGHT_ORDER_VALUES + 1] = { value = value, text = value }
        return
    end
    for i = 1, #HIGHLIGHT_ORDER_KEYS do
        local key = HIGHLIGHT_ORDER_KEYS[i]
        if not used[key] then
            used[key], prefix[#prefix + 1] = true, key
            BuildHighlightOrderValues(prefix, used)
            prefix[#prefix], used[key] = nil, nil
        end
    end
end
BuildHighlightOrderValues({}, {})
local function ParseHighlightOrder(value)
    if type(value) ~= "string" then return nil end
    local order, used = {}, {}
    for token in value:gmatch("[^,]+") do
        token = token:match("^%s*(.-)%s*$")
        if token:lower() == "bosstarget" or token:lower() == "boss target" then token = "bossTarget"
        else token = token:lower() end
        if not HIGHLIGHT_ORDER_ALLOWED[token] or used[token] then return nil end
        used[token], order[#order + 1] = true, token
    end
    if #order ~= #HIGHLIGHT_ORDER_KEYS then return nil end
    return order
end
local function PreviewHighlightPriority(active)
    local page = M.cache[M.activeKey]
    local sample = page and page.editorUI and page.editorUI.sharedSample
    if sample and (active or sample.unit.highlightFocus == "priority") then
        sample.unit.highlightFocus = active and "priority" or nil
        sample:RequestRefresh()
    end
end
local HIGHLIGHT_ORDER_COMMAND = {
    kind = "dragrow",
    source = "global/highlight/priority/order",
    valueKind = "enum",
    values = HIGHLIGHT_ORDER_VALUES,
    get = function() return table.concat(PriorityOrder(), ",") end,
    customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { "general.highlightPrioOrder" },
            set = function(value)
        local order = ParseHighlightOrder(value)
        if not order then return false end
        BarScopeSet("hlPrioOrder", order, "MSUF2_HIGHLIGHT_PRIORITY_ORDER")
        if CurrentBarsScope() == "shared" then
            G().hlPrioOrder = order
            G().highlightPrioOrder = order
            PreviewHighlightPriority(true)
        end
        return true
    end,
    canExecute = function() return true end,
}
--- A client without focus, boss or arena units has no page and no frame for
--- those sensors, so they can never report enabled. Counting them left the
--- shared scope permanently "missing a sensor" and made the auto-enable write
--- aura config for units that do not exist on this client. Client support is
--- fixed for the session, so resolve the list once.
local supportedUnitFrameAuraUnits
local function SupportedUnitFrameAuraUnits()
    if supportedUnitFrameAuraUnits then return supportedUnitFrameAuraUnits end
    if type(M.SupportsUnitPage) ~= "function" then
        supportedUnitFrameAuraUnits = UNITFRAME_DISPEL_AURA_UNITS
        return supportedUnitFrameAuraUnits
    end
    local supported = {}
    for i = 1, #UNITFRAME_DISPEL_AURA_UNITS do
        local unit = UNITFRAME_DISPEL_AURA_UNITS[i]
        if M.SupportsUnitPage("uf_" .. unit) then supported[#supported + 1] = unit end
    end
    supportedUnitFrameAuraUnits = supported
    return supported
end
local function UnitFrameAuraScopeUnits(scope)
    scope = scope or CurrentBarsScope()
    local units = SupportedUnitFrameAuraUnits()
    if scope == "shared" then return #units > 0 and units or nil end
    for i = 1, #units do
        if units[i] == scope then return { scope } end
    end
    return nil
end
-- A Dispel border turned on (its row, All frames, a reset or a copy) gives each unit of scope (nil: the Bars scope; "shared":
-- every unit) that now shows a Dispel display its Aura sensor (Model_Auras EnsureUnitAuraSensor). db: the Copy window's
-- private profile instead of the saved one.
local function EnsureUnitFrameAuraSensorsForScope(scope, db)
    local units, changed = UnitFrameAuraScopeUnits(scope), false
    if not (units and M.AurasParts) then return false end
    for i = 1, #units do
        changed = M.AurasParts.EnsureUnitAuraSensor(units[i], db) or changed
    end
    if changed and not db and type(M.ShowStatusFeedback) == "function" then
        M.ShowStatusFeedback("Aura sensor enabled for Dispel. Buff and Debuff icon caps may stay at 0.", "info", 3.0)
    end
    return changed
end
-- Scope rules every Bars row shares.
local function SharedScope() return CurrentBarsScope() == "shared" end

local function GroupScope()
    local scope = CurrentBarsScope()
    return type(IsGFScope) == "function" and IsGFScope(scope)
        or scope == "gf_party" or scope == "gf_raid"
end
local function PurgeScopeSupported()
    local scope = CurrentBarsScope()
    return scope == "shared" or scope == "target" or scope == "focus"
end
local function ScopedControls()
    local scope = CurrentBarsScope()
    return scope == "shared" or GP.UNIT_SCOPE_KEYS[scope] or (M.editorBarsScope ~= nil and IsGFScope(scope))
        or ScopeHasOverride(scope, "hlOverride")
end
local function HighlightControls() return CurrentBarsScope() ~= nil end
local function HighlightPriorityEnabled()
    local scope = CurrentBarsScope()
    if GP.IsFrameScope(scope) and MSUF.UF.CompileBorderPriority then
        local enabled = MSUF.UF.CompileBorderPriority(DB()[scope], G())
        return enabled
    end
    local value = BarScopeGet("hlPrioEnabled", nil)
    if value == nil then value = BarScopeGet("highlightPrioEnabled", false) end
    return value == true or value == 1 or value == "1"
end
local function BorderTestScope()
    local scope = CurrentBarsScope()
    return scope == "gf_party" and "party" or scope == "gf_raid" and "raid" or scope
end

-- ApplyService owns batching, combat deferral and compatibility fallbacks.
Rows.applyService = MSUF.Require("MSUF_Menu2_ApplyService", FILE)
local function RequestApply(method, reason, scope)
    return Rows.applyService[method](reason, scope)
end
local function RequestOutlineRuntime()
    if SharedScope() then PreviewHighlightPriority(false) end
    return RequestApply("RequestBarOutline", "MSUF2_BAR_OUTLINE", CurrentBarsScope())
end
local function RequestAggroBorderRuntime() return RequestApply("RequestAggroBorder", "MSUF2_AGGRO_BORDER_RUNTIME", CurrentBarsScope()) end
local function RequestGroupAggroRoleRuntime() return RequestApply("RequestGroupAggroRole", "MSUF2_GROUP_AGGRO_ROLE_RUNTIME", CurrentBarsScope()) end
local function RequestBossTargetBorderRuntime() return RequestApply("RequestBossTargetBorder", "MSUF2_BOSS_TARGET_BORDER_RUNTIME", "boss") end
local function RequestHighlightPriorityRuntime(reason)
    if SharedScope() then PreviewHighlightPriority(true) end
    return RequestApply("RequestHighlightPriority", reason or "MSUF2_HIGHLIGHT_PRIORITY_RUNTIME", CurrentBarsScope())
end
local function RequestAllHighlightBorderRuntime()
    return RequestApply("RequestHighlightBorders", "MSUF2_ALL_HIGHLIGHT_BORDER_RUNTIME", CurrentBarsScope())
end
-- Border test modes. The owner assigns each runtime flag directly, so every mode reads its flag
-- by the bare global name inside its own closures: `flag()` answers a boolean and `stop(keep)`
-- turns a running test off unless `keep` (its border mode is still on). The setter is an
-- optional provider that resolves once, the first time a running test needs it.
Rows.testModes = {
    aggro = { setter = "MSUF_SetAggroBorderTestMode",
        flag = function() return MSUF_AggroBorderTestMode and true or false end,
        stop = function(keep) if not keep and MSUF_AggroBorderTestMode then Rows.StopRunning("aggro") end end },
    dispel = { setter = "MSUF_SetDispelBorderTestMode",
        flag = function() return MSUF_DispelBorderTestMode and true or false end,
        stop = function(keep) if not keep and MSUF_DispelBorderTestMode then Rows.StopRunning("dispel") end end },
    purge = { setter = "MSUF_SetPurgeBorderTestMode",
        flag = function() return MSUF_PurgeBorderTestMode and true or false end,
        stop = function(keep) if not keep and MSUF_PurgeBorderTestMode then Rows.StopRunning("purge") end end },
    bossTarget = { setter = "MSUF_SetBossTargetBorderTestMode",
        flag = function() return MSUF_BossTargetBorderTestMode and true or false end,
        stop = function(keep) if not keep and MSUF_BossTargetBorderTestMode then Rows.StopRunning("bossTarget") end end },
}
function Rows.TestSetter(kind)
    local mode = Rows.testModes[kind]
    local setter = mode.resolved
    if setter == nil then
        setter = MSUF.Optional(mode.setter) or false
        mode.resolved = setter
    end
    return setter
end
-- A test changes no profile value. The detached unit sample gets no config event, including when a hidden row stops it.
function Rows.SetTest(kind, active, scope)
    local setter = Rows.TestSetter(kind)
    if not setter then return end
    setter(active, scope)
    local page = M.cache[M.activeKey]
    local ui = page and page.editorUI
    if ui and ui.scope == "all frames" and ui.sharedSample then
        local scene = ui.sharedSample.unit
        if active or scene.highlightFocus == kind then scene.highlightFocus = active and kind or nil end
        ui.sharedSample:RequestRefresh()
    elseif ui and ui.unitBox then ui.unitBox:RequestRefresh("MSUF2_BORDER_PREVIEW") end
end
function Rows.StopRunning(kind) Rows.SetTest(kind, false) end
function Rows.RetargetTest(kind)
    local setter = Rows.TestSetter(kind)
    if type(setter) == "function" then setter(true, BorderTestScope()) end
end
local function RequestDispelPurgeBorderRuntime()
    local result = RequestApply("RequestDispelPurgeBorder", "MSUF2_DISPEL_PURGE_BORDER_RUNTIME", CurrentBarsScope())
    if MSUF_DispelBorderTestMode then Rows.RetargetTest("dispel") end
    if MSUF_PurgeBorderTestMode then Rows.RetargetTest("purge") end
    return result
end
local function ApplyRoundedRuntime()
    local apply = MSUF.Optional and MSUF.Optional("MSUF_ApplyRoundedUnitframes")
    if apply then apply() end
    local result = RequestApply("RequestRoundedBars", "MSUF2_ROUNDED", CurrentBarsScope())
    local defaults = M.cache and M.cache.frame_defaults
    local sample = defaults and defaults.editorUI and defaults.editorUI.sharedSample
    if sample then sample:RequestRefresh() end
    return result
end

-- The rounded switches redraw live, the master too: the apply builds and clears the masks out of combat.
local function SetRoundedBool(key, value)
    local changed, switchStyle = FrameShapes.WriteRounded(Bars(), key, value and true or false)
    if not changed then return end
    ApplyRoundedRuntime()
    if M.RequestRefresh then M.RequestRefresh(nil, switchStyle and "rounded-style-selected" or "rounded-style-changed") end
end

local NormalizeDispelTrigger = MSUF.Require("MSUF_NormalizeDispelBorderTrigger", FILE)
local function NormalizeAggroMode(value)
    value = tostring(value or "ALL"):upper()
    if value == "TANK_ONLY" then return "TANK" end
    if value == "HEALER_ONLY" then return "HEALER" end
    return (value == "NON_TANK" or value == "HEALER" or value == "TANK") and value or "ALL"
end

local function GradientControlsActive() return ScopedControls() end
local function TextureControlsActive() return SharedScope() or GroupScope() and ScopedControls() end
local POWER_GRADIENT_DIR_KEYS = {
    LEFT = "powerGradientDirLeft",
    RIGHT = "powerGradientDirRight",
    UP = "powerGradientDirUp",
    DOWN = "powerGradientDirDown",
}
local function GradientDirectionKeys(kind)
    return kind == "power" and POWER_GRADIENT_DIR_KEYS or GRADIENT_DIR_KEYS
end
local function CurrentGradientDirectionsForScope(kind)
    local keys = GradientDirectionKeys(kind)
    local scope = CurrentBarsScope()
    local scopeKeys = GP.IsFrameScope(scope) and ScopeDBKeys(scope)
    local conf = scopeKeys and DB()[scopeKeys[1]]
    if GP.UNIT_SCOPE_KEYS[scope] or kind == "power" and conf then
        local gradient = MSUF.UF.ResolveBarGradient(conf, G(), kind == "power" and "enablePowerGradient" or "enableGradient")
        return { LEFT = gradient.left, RIGHT = gradient.right, UP = gradient.up, DOWN = gradient.down }
    end
    if kind == "power" then
        local hasPower, hasLegacy = false, false
        for direction, key in pairs(POWER_GRADIENT_DIR_KEYS) do
            hasPower = hasPower or GradientScopeHasExplicit(key)
            hasLegacy = hasLegacy or GradientScopeHasExplicit(GRADIENT_DIR_KEYS[direction])
        end
        if not hasPower and hasLegacy then keys = GRADIENT_DIR_KEYS end
    end
    local directions, any = {}, false
    for direction, key in pairs(keys) do
        directions[direction] = GradientScopeGet(key, false) == true
        any = any or directions[direction]
    end
    if not any then
        local directionKey = kind == "power" and "powerGradientDirection" or "gradientDirection"
        local legacyKey = kind == "power" and "gradientDirection" or nil
        local legacy = GradientScopeGet(directionKey, "RIGHT", legacyKey)
        directions[keys[legacy] and legacy or "RIGHT"] = true
    end
    return directions
end
local function SetGradientDirections(kind, directions, last)
    local keys = GradientDirectionKeys(kind)
    local key = kind == "power" and "powerGradientDirection" or "gradientDirection"
    if GP.IsFrameScope(CurrentBarsScope()) then
        local values = { [key] = last }
        for direction, field in pairs(keys) do values[field] = directions[direction] == true end
        return GradientScopeSet(key, values)
    end
    for direction, field in pairs(keys) do GradientScopeSet(field, directions[direction] == true) end
    if last then GradientScopeSet(key, last) end
end
local function FreezePowerGradientScope(part)
    local scope = CurrentBarsScope()
    if GP.IsFrameScope(scope) then
        local keys = ScopeDBKeys(scope)
        local conf = keys and DB()[keys[1]]
        if not conf or not conf.hlOverride then return end
        -- Older styles could use local Health values for Power. Detach just
        -- that previously linked value when Health is edited or reset.
        if part == "strength" then
            if GradientScopeHasExplicit("gradientStrength", true) and not GradientScopeHasExplicit("powerGradientStrength")
                and not (type(conf.barStyle) == "table" and conf.barStyle.powerGradientStrength == false) then
                GradientScopeSet("powerGradientStrength", GradientScopeGet("powerGradientStrength", 0.45, "gradientStrength"))
            end
        else
            local _, _, linked = MSUF.UF.PowerDirectionSource(conf, G())
            if linked then
                local current = CurrentGradientDirectionsForScope("power")
                SetGradientDirections("power", current)
            end
        end
        return
    end
    local current = CurrentGradientDirectionsForScope("power")
    for direction, key in pairs(POWER_GRADIENT_DIR_KEYS) do
        if not GradientScopeHasExplicit(key) then GradientScopeSet(key, current[direction] == true) end
    end
    if not GradientScopeHasExplicit("powerGradientStrength") then
        GradientScopeSet("powerGradientStrength", GradientScopeGet("powerGradientStrength", 0.45, "gradientStrength"))
    end
end
local function ToggleGradientDirectionForScope(kind, direction)
    direction = GRADIENT_DIR_KEYS[direction] and direction or "RIGHT"
    if kind == "health" then FreezePowerGradientScope("direction") end
    local directions = CurrentGradientDirectionsForScope(kind)
    directions[direction] = not directions[direction]
    local any = false
    for candidate in pairs(GRADIENT_DIR_KEYS) do any = any or directions[candidate] == true end
    if not any then directions[direction] = true end
    SetGradientDirections(kind, directions, direction)
end
-- The saved fields a gradient arrow of either pad edits: every direction and strength of the health and power gradients.
-- The key list is the same on every call; each caller still gets a family of its own to hold.
local gradientDirectionKeys
local function GradientDirectionSetting()
    if not gradientDirectionKeys then
        gradientDirectionKeys = Rows.Schema.ScopedFields(M.WordList [[
            gradientDirUp gradientDirDown gradientDirLeft gradientDirRight gradientDirection gradientStrength
            powerGradientDirUp powerGradientDirDown powerGradientDirLeft powerGradientDirRight powerGradientDirection powerGradientStrength
        ]], "general", "hlOverride").keys
    end
    local keys = {}
    for i = 1, #gradientDirectionKeys do keys[i] = gradientDirectionKeys[i] end
    return Rows.Schema.Family(keys)
end
local function ApplyGradientRuntime(reason, kind)
    local enabledKey = kind == "power" and "enablePowerGradient" or "enableGradient"
    local strengthKey = kind == "power" and "powerGradientStrength" or "gradientStrength"
    local legacyStrengthKey = kind == "power" and "gradientStrength" or nil
    local scope = CurrentBarsScope()
    if not GP.IsFrameScope(scope) and GradientScopeGet(enabledKey, false) == true then
        local strength = tonumber(GradientScopeGet(strengthKey, 0.45, legacyStrengthKey))
        if not (strength and strength > 0) then GradientScopeSet(strengthKey, 0.45) end
    end
    return RequestApply("RequestBarGradients", reason or "MSUF2_GRADIENT", scope)
end

-- Color targets are built only when the quiet three-dot shortcut is clicked,
-- so no hidden swatch widgets or gameplay/runtime hooks are needed.
-- A shortcut is defined once (TempMaxHealthColor and OutlineColor below: title, note, painter label, history source, read,
-- write, capture, restore): the editor's row opens the painter with the options built from it.
local function BarsColorOptions(def)
    local targets = { { label = def.label, getRGB = def.get, setRGB = def.set, captureState = def.capture,
        restoreState = def.restore, historyLabel = def.label .. " color" } }
    return { title = def.title, note = def.note, getTargets = function() return targets end, historySource = def.source,
        maxTargets = 1 }
end

local function CaptureBarsScopeFields(fields)
    local scope = CurrentBarsScope()
    local keys = scope ~= "shared" and ScopeDBKeys(scope) or nil
    local state = { scope = scope, fields = fields }
    if not keys then
        state.shared = {}
        local general = G()
        for i = 1, #fields do
            local field = fields[i]
            state.shared[field] = general[field]
        end
        return state
    end

    state.entries = {}
    local db = DB()
    for i = 1, #keys do
        local key, entry = keys[i], db[keys[i]]
        local saved = { key = key, existed = type(entry) == "table", values = {} }
        if GP.IsFrameScope(key) then saved.owners = GP.CaptureBarOwners(entry, fields) end
        for j = 1, #fields do
            local field = fields[j]
            if saved.existed then saved.values[field] = entry[field] end
        end
        state.entries[i] = saved
    end
    return state
end

local function RestoreBarsScopeFields(state)
    if type(state) ~= "table" or type(state.fields) ~= "table" then return end
    if state.shared then
        local general = G()
        for i = 1, #state.fields do
            local field = state.fields[i]
            general[field] = state.shared[field]
        end
        return
    end

    local db = DB()
    for i = 1, #(state.entries or {}) do
        local saved = state.entries[i]
        local entry = db[saved.key]
        if saved.existed then
            if type(entry) ~= "table" then
                entry = {}
                db[saved.key] = entry
            end
            GP.RestoreBarOwners(entry, state.fields, saved.owners)
            for j = 1, #state.fields do
                local field = state.fields[j]
                entry[field] = saved.values[field]
            end
        elseif type(entry) == "table" then
            GP.RestoreBarOwners(entry, state.fields, saved.owners)
            for j = 1, #state.fields do entry[state.fields[j]] = nil end
            if next(entry) == nil then db[saved.key] = nil end
        end
    end
end

local TEMP_MAX_HEALTH_COLOR_STATE_FIELDS = {
    "hlOverride", "tempMaxHealthColorR", "tempMaxHealthColorG", "tempMaxHealthColorB",
}
local OUTLINE_RGB_FIELDS = { "barOutlineColorMode", "barOutlineColorR", "barOutlineColorG", "barOutlineColorB" }
local OUTLINE_COLOR_STATE_FIELDS = {
    "hlOverride", "barOutlineColorMode", "barOutlineColorR", "barOutlineColorG", "barOutlineColorB", "barOutlineColorA",
}

local function SetOutlineColorForScope(r, g, b, scope)
    r, g, b = tonumber(r) or 0, tonumber(g) or 0, tonumber(b) or 0
    scope = scope or CurrentBarsScope()
    local general = G()
    -- Compare the whole color before claiming any channel. The opacity has its own row: a colour pick keeps it and seeds only
    -- a missing shared one.
    if GP.ScopeRead(scope, "hlOverride", general, "barOutlineColorR", general.barBorderR or 0) == r
        and GP.ScopeRead(scope, "hlOverride", general, "barOutlineColorG", general.barBorderG or 0) == g
        and GP.ScopeRead(scope, "hlOverride", general, "barOutlineColorB", general.barBorderB or 0) == b
        and GP.ScopeRead(scope, "hlOverride", general, "barOutlineColorMode", nil) == nil then return false end
    GP.ScopeWrite(scope, "hlOverride", general, "barOutlineColorMode", nil)
    GP.ScopeWrite(scope, "hlOverride", general, "barOutlineColorR", r)
    GP.ScopeWrite(scope, "hlOverride", general, "barOutlineColorG", g)
    GP.ScopeWrite(scope, "hlOverride", general, "barOutlineColorB", b)
    if (scope == "shared" or not ScopeDBKeys(scope)) and general.barOutlineColorA == nil then general.barOutlineColorA = 1 end
    return true
end
-- The temp-max-health rows refresh the bar of the bars scope and the previews after each of their writes.
local function RefreshTempMaxHealth(reason)
    reason = reason or "MSUF2_TEMP_MAX_HEALTH"
    RefreshTempMaxHealthBars(CurrentBarsScope(), reason)
    RequestPreviewRefresh(reason)
    if M.RefreshGFNativePreviews then M.RefreshGFNativePreviews(reason) end
end
-- The color of a trio of bars-scope fields (prefix R, G, B), each read in the scope with the shared value as its fallback.
local function BarsChannel(key, default) return tonumber(BarScopeGet(key, ReadG(key, default))) or default end
local function BarsRGB(prefix, r, g, b)
    return BarsChannel(prefix .. "R", r), BarsChannel(prefix .. "G", g), BarsChannel(prefix .. "B", b)
end
-- The two color shortcuts of the Bars rows. refresh(reason) is what a write of the temp-max-health color runs afterwards:
-- the editor's row passes RefreshTempMaxHealth, which refreshes the bar and previews.
local function TempMaxHealthColor(refresh)
    return { path = "temp_max_health.color", title = "Maximum health loss color", note = "Loss color for the selected Bars scope.",
        label = "Loss color", source = "menu:bars-temp-max-health-color",
        get = function() return BarsRGB("tempMaxHealthColor", 0.70, 0.10, 0.10) end,
        set = function(r, g, b)
            GP.WriteBarRGB(BarScopeSet, "tempMaxHealthColor", tonumber(r) or .7, tonumber(g) or .1, tonumber(b) or .1, .7, .1, .1)
            refresh("MSUF2_TEMP_MAX_HEALTH_COLOR")
        end,
        capture = function() return CaptureBarsScopeFields(TEMP_MAX_HEALTH_COLOR_STATE_FIELDS) end,
        restore = function(state)
            RestoreBarsScopeFields(state)
            refresh("MSUF2_TEMP_MAX_HEALTH_COLOR_CANCEL")
        end }
end
local function OutlineColor()
    return { paletteKey = "general." .. OUTLINE_COLOR_STATE_FIELDS[2],
        path = "outline.color", title = "Frame outline color", note = "Outline color for the selected Bars scope.",
        label = "Outline color", source = "menu:bars-outline-color",
        get = function() return BarsRGB("barOutlineColor", 0, 0, 0) end,
        set = function(r, g, b) if SetOutlineColorForScope(r, g, b) then RequestOutlineRuntime() end end,
        capture = function()
            return CaptureBarsScopeFields(GP.IsFrameScope(CurrentBarsScope()) and OUTLINE_RGB_FIELDS or OUTLINE_COLOR_STATE_FIELDS)
        end,
        restore = function(state)
            RestoreBarsScopeFields(state)
            RequestOutlineRuntime()
        end }
end
local function CollectFrameOutlines(rows)
    local function Add(scope, label)
        local function GetWidth()
            return GP.ScopeRead(scope, "hlOverride", Bars(), "barOutlineThickness", G().useBarBorder == false and 0 or 1)
        end
        local row = {
            id = "core.frame." .. scope, group = "Unit Frames", label = label, min = 0, max = 8,
            batch = function()
                if not GP.IsFrameScope(scope) then return scope == "shared" or ScopeHasOverride(scope, "hlOverride") end
                local keys = ScopeDBKeys(scope)
                local conf = keys and DB()[keys[1]]
                return MSUF.UF.BarKeyOwned(conf, "barOutlineThickness") and conf.barOutlineThickness ~= nil
            end,
            getWidth = GetWidth,
            setWidth = function(width)
                if GetWidth() == width then return true end
                GP.ScopeWrite(scope, "hlOverride", Bars(), "barOutlineThickness", width, G().useBarBorder == false and 0 or 1)
                RequestApply("RequestBarOutline", "MSUF2_BAR_OUTLINE", scope)
                return true
            end,
            getColor = function()
                return GP.ScopeRead(scope, "hlOverride", G(), "barOutlineColorR", 0),
                    GP.ScopeRead(scope, "hlOverride", G(), "barOutlineColorG", 0),
                    GP.ScopeRead(scope, "hlOverride", G(), "barOutlineColorB", 0)
            end,
            setColor = function(r, g, b)
                if SetOutlineColorForScope(r, g, b, scope) then RequestApply("RequestBarOutline", "MSUF2_BAR_OUTLINE", scope) end
                return true
            end,
        }
        -- Raid and Mythic Raid have a row each: without the editor scope a read or write takes both.
        local invoke = M.UnitEditorRows.ScopedInvoker("editorBarsScope", scope)
        for field, fn in pairs(row) do
            if type(fn) == "function" then row[field] = function(...) return invoke(fn, ...) end end
        end
        rows[#rows + 1] = row
    end
    for _, item in ipairs(GP.SCOPE_VALUES) do Add(item.value, item.text) end
    if MSUF.Client.SupportsGroupKind("mythicraid") then Add("gf_mythicraid", "Mythic Raid") end
end
M.RegisterOutlineOverviewProvider("core.frames", CollectFrameOutlines)

local function GeneralBarBackgroundTextureKey()
    local general = G()
    return general.barBackgroundTexture == nil and (general.barBgTexture or "") or general.barBackgroundTexture
end
local function BarTextureForScope()
    -- Unit scopes use the shared texture; a group scope shows what its frames draw.
    return GroupScope() and GP.GroupTextureRead(CurrentBarsScope(), "barTexture") or ReadG("barTexture", "Blizzard")
end
local function SetBarTextureForScope(value)
    value = value or "Blizzard"
    if not SharedScope() and not GroupScope() or BarTextureForScope() == value then return false end
    BarScopeSet("barTexture", value, "MSUF2_BAR_TEXTURE")
    return true
end
local function BarBackgroundTextureForScope()
    local scope = CurrentBarsScope()
    if scope ~= "shared" and not GroupScope() then return GeneralBarBackgroundTextureKey() end
    if scope ~= "shared" then
        -- Show what the group frames draw (GF.ResolveBarBgTexture's ownership rule).
        local db, keys = DB(), ScopeDBKeys(scope)
        for i = 1, #(keys or {}) do
            local entry = db[keys[i]]
            if GP.GroupEntryOwnsTextures(entry, "barBackgroundTexture") then
                if entry.barBackgroundTexture ~= nil then return entry.barBackgroundTexture end
                if entry.barBgTexture ~= nil then return entry.barBgTexture end
            end
        end
    end
    return GeneralBarBackgroundTextureKey()
end
local function SetBarBackgroundTextureForScope(value)
    value = value or ""
    local scope, keys = CurrentBarsScope(), ScopeDBKeys(CurrentBarsScope())
    if scope ~= "shared" and not GroupScope() then return false end
    if scope == "shared" or not keys then
        local general = G()
        if general.barBackgroundTexture == value then return false end
        general.barBackgroundTexture = value
        return true
    end
    if M.editorBarsScope then
        if BarBackgroundTextureForScope() == value then return false end
        GP.ScopeWrite(scope, "hlOverride", G(), "barBackgroundTexture", value)
        GP.ScopeWrite(scope, "hlOverride", G(), "barBgTexture", value)
        return true
    end
    local db, changed = DB(), not GP.GroupTexturesOwned(scope, "barBackgroundTexture")
    GP.SetGroupTextureOwner(scope, true)
    ScopeSetOverride(scope, "hlOverride", true)
    for i = 1, #keys do
        db[keys[i]] = db[keys[i]] or {}
        local entry = db[keys[i]]
        changed = entry.barBackgroundTexture ~= value or entry.barBgTexture ~= value or changed
        entry.barBackgroundTexture, entry.barBgTexture = value, value
    end
    return changed
end

-- Explicit load-time exports for the editor specs, the sibling Bars model files and the Bars tools.
Parts.ApplyBars = ApplyBars
Parts.ApplyGradientRuntime = ApplyGradientRuntime
Parts.ApplyRoundedRuntime = ApplyRoundedRuntime
Parts.BarBackgroundTextureForScope = BarBackgroundTextureForScope
Parts.BarScopeGet = BarScopeGet
Parts.BarScopeGetBars = BarScopeGetBars
Parts.BarScopeSet = BarScopeSet
Parts.BarScopeSetBars = BarScopeSetBars
Parts.BarTextureForScope = BarTextureForScope
Parts.Bars = Bars
Parts.BarsColorOptions = BarsColorOptions
Parts.BorderTestScope = BorderTestScope
Parts.CurrentBarsScope = CurrentBarsScope
Parts.CurrentGradientDirectionsForScope = CurrentGradientDirectionsForScope
Parts.DB = DB
Parts.DISPEL_SHOW_ON = DISPEL_SHOW_ON
Parts.DISPEL_TRIGGERS = DISPEL_TRIGGERS
Parts.EnsureUnitFrameAuraSensorsForScope = EnsureUnitFrameAuraSensorsForScope
Parts.FILE = FILE
Parts.FreezePowerGradientScope = FreezePowerGradientScope
Parts.G = G
Parts.GP = GP
Parts.GradientControlsActive = GradientControlsActive
Parts.GradientDirectionSetting = GradientDirectionSetting
Parts.GradientScopeGet = GradientScopeGet
Parts.GradientScopeSet = GradientScopeSet
Parts.GroupScope = GroupScope
Parts.HighlightControls = HighlightControls
Parts.HighlightOrderCommand = HIGHLIGHT_ORDER_COMMAND
Parts.HighlightPriorityEnabled = HighlightPriorityEnabled
Parts.IsGFScope = IsGFScope
Parts.Meta = Meta
Parts.NormalizeAggroMode = NormalizeAggroMode
Parts.NormalizeDispelTrigger = NormalizeDispelTrigger
Parts.OutlineColor = OutlineColor
Parts.PRIORITY_LABELS = PRIORITY_LABELS
Parts.PriorityColor = PriorityColor
Parts.PriorityOrder = PriorityOrder
Parts.PurgeScopeSupported = PurgeScopeSupported
Parts.ReadB = ReadB
Parts.ReadG = ReadG
Parts.ReadGBool = ReadGBool
Parts.RefreshTempMaxHealth = RefreshTempMaxHealth
Parts.RequestAggroBorderRuntime = RequestAggroBorderRuntime
Parts.RequestAllHighlightBorderRuntime = RequestAllHighlightBorderRuntime
Parts.RequestApply = RequestApply
Parts.RequestBossTargetBorderRuntime = RequestBossTargetBorderRuntime
Parts.RequestDispelPurgeBorderRuntime = RequestDispelPurgeBorderRuntime
Parts.RequestGroupAggroRoleRuntime = RequestGroupAggroRoleRuntime
Parts.RequestHighlightPriorityRuntime = RequestHighlightPriorityRuntime
Parts.RequestOutlineRuntime = RequestOutlineRuntime
Parts.Rows = Rows
Parts.SLANTED_DIRECTION_VALUES = SLANTED_DIRECTION_VALUES
Parts.SLANTED_PRESET_GROUPS = SLANTED_PRESET_GROUPS
Parts.SLANTED_PRESET_UNITS = SLANTED_PRESET_UNITS
Parts.SLANTED_SCOPED_DIRECTION_VALUES = SLANTED_SCOPED_DIRECTION_VALUES
Parts.ScopeDBKeys = ScopeDBKeys
Parts.ScopeHasOverride = ScopeHasOverride
Parts.ScopeSetOverride = ScopeSetOverride
Parts.ScopedControls = ScopedControls
Parts.SetBarBackgroundTextureForScope = SetBarBackgroundTextureForScope
Parts.SetBarTextureForScope = SetBarTextureForScope
Parts.SetRoundedBool = SetRoundedBool
Parts.SharedScope = SharedScope
Parts.TempMaxHealthColor = TempMaxHealthColor
Parts.TextureControlsActive = TextureControlsActive
Parts.TextureValues = TextureValues
Parts.ToggleGradientDirectionForScope = ToggleGradientDirectionForScope
Parts.UnitFrameAuraScopeUnits = UnitFrameAuraScopeUnits
Parts.VT = VT
Parts.floor = floor
Parts.max = max
Parts.min = min
