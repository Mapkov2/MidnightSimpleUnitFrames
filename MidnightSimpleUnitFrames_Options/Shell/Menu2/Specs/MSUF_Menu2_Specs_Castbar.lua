local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The Castbar parts of a unit (Castbar, Castbar icon, Castbar text, Castbar time, Cast target text). 7.0 page:
-- Model/MSUF_Menu2_Model_UnitVisual_Castbar.lua. Every row is the Schema row that page binds, minus its card position; the
-- value lists, the size defaults and the provider state are the page's own (M.UnitPage.CastbarSpecKit).
-- tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control. The page refreshes its gate group
-- after a write (RefreshCastbarEnabled); the editor does that through `dependents` (the selection re-reads its rows).
local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."

local function Kit() return M.UnitPage.CastbarSpecKit end
local function General() return M.UnitPage.GetGeneral() end

-- The provider state of a unit's castbar reads the live profile, so one per unit serves every row.
local states = {}
local function State(unit)
    local state = states[unit]
    if not state then
        state = Kit().NewBackendState(unit)
        states[unit] = state
    end
    return state
end
-- The castbar rows apply while the MSUF castbar is the provider.
local function MsufOn(unit) return State(unit).read() == "MSUF" end
local function ProviderMemoryKey(fields) return fields.providerMemory or (fields.backend .. "BeforeHide") end

local function ReadValue(key, default)
    local value = General()[key]
    if value == nil or value == "" then return default end
    return value
end
local function ReadNumber(key, default)
    local value = tonumber(General()[key])
    if value == nil then value = default or 0 end
    return value
end
local GENERAL_OPTS = { castbar = true, preview = true, applyAll = false }
local function SetValue(key, value, reason) M.SetGeneralValue(key, value, reason, GENERAL_OPTS) end
local function SetNumber(key, value, reason)
    value = tonumber(value)
    if value == nil then return end
    if math.abs(value - math.floor(value + 0.5)) < 0.001 then value = math.floor(value + 0.5) end
    SetValue(key, value, reason)
end

local function DetailKey(unit, suffix)
    local prefix = Kit().prefix[unit]
    return prefix and (prefix .. suffix) or suffix
end
local function WidthKey(unit)
    if unit == "boss" then return "bossCastbarWidth" end
    if unit == "arena" then return "arenaCastbarWidth" end
    return DetailKey(unit, "BarWidth")
end
local function HeightKey(unit)
    if unit == "boss" then return "bossCastbarHeight" end
    if unit == "arena" then return "arenaCastbarHeight" end
    return DetailKey(unit, "BarHeight")
end
local function WidthSourceKey(unit)
    return M.GlobalPage.Provider("MSUF_GetCastbarWidthSourceKey")(unit) or Kit().matchWidthKey[unit]
end
local function NormalizeWidthSource(value) return M.GlobalPage.Provider("MSUF_NormalizeCastbarWidthSource")(value) end
local function ReadWidthSource(unit)
    local key = WidthSourceKey(unit)
    return NormalizeWidthSource(key and General()[key]) or "manual"
end
local function DefaultSize(unit)
    local sizes = Kit().defaultSize
    return sizes[unit] or sizes.target
end

-- Spell text width: Auto fit, a manual width (Manual width) or no limit.
local function ReadSpellTextWidthMode(unit)
    local value = tostring(ReadValue(DetailKey(unit, "SpellNameTruncate"), "AUTO") or "AUTO"):upper()
    if value == "CLIP" or value == "NONE" then return value end
    return "AUTO"
end
local function DefaultSpellTextManualWidth(unit)
    local value = ReadNumber(WidthKey(unit), DefaultSize(unit).width) - 64
    return math.max(40, math.min(260, math.floor(value + 0.5)))
end

-- Whether the icon, spell text, time or cast target text is switched on (the rows of that part apply only then).
local function FeatureOn(unit, which)
    local UP = M.UnitPage
    local fields = UP.CASTBAR_FIELDS[unit]
    if which == "targetName" then return fields.targetName and UP.ReadGeneralBool(fields.targetName, false) end
    return UP.ReadGeneralBool(fields[which], true)
end
local function Gate(which)
    return function(unit) return MsufOn(unit) and not not FeatureOn(unit, which) end
end
local TextOn = Gate("text")
-- The hover reason of a row the MSUF provider switches on: the page's BindGateGroup `reason = BackendReason`, the section
-- notice wording (nil while the MSUF castbar is the provider, so a row a part switch greys says nothing, as on the page).
local function BackendReason(unit)
    return function() return (M.UnitPage.EditorCastbarNotice(unit)) end
end

-- General: Show interrupt, Show interrupter name, the provider, the size rows.
local function ToggleRow(path, id, key, default, label, reason, enabled)
    Specs.AddRow("unit.castbar." .. path, function(env)
        local unit, UP = env.unit, M.UnitPage
        return { kind = "toggle", enabled = enabled, reason = enabled and BackendReason(unit) or nil, row = { "toggle", id, default, { label },
            get = function() return UP.ReadBool(unit, key, default) end,
            write = { call = UP.SetBool, args = { reason, { castbar = true, preview = true } } }, --[[schema setter: UnitFrameVisuals.19, UnitFrameVisuals.20]]
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar." .. path, unit, key) } }
    end)
end
ToggleRow("show_interrupt", "interrupt", "showInterrupt", true, "Show interrupt", "MSUF2_CASTBAR_INTERRUPT", MsufOn)
-- Show interrupter name is the one general row the castbar provider does not lock.
ToggleRow("show_interrupt_source", "interruptSource", "showInterruptSource", false, "Show interrupter name", "MSUF2_CASTBAR_INTERRUPT_SOURCE")

Specs.AddRow("unit.castbar.provider", function(env)
    local unit, UP, values = env.unit, M.UnitPage, Kit().values.backend
    local fields = UP.CASTBAR_FIELDS[unit]
    local memory = ProviderMemoryKey(fields)
    local state = State(unit)
    -- The provider stays reachable with the frame turned off: it is what hands the castbar to Blizzard.
    return { kind = "dropdown", alwaysOn = true, outsideFrame = true, dependents = true, values = values,
        row = { "dropdown", "provider", "MSUF", { "Castbar provider", values, env.width },
            get = state.readProvider,
            companionWrites = { "general." .. fields.enable, "general." .. memory },
            customSetReason = "Coordinates the selected castbar provider, enabled state and dependent backend settings.",
            set = state.setProvider, scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.provider", "general", fields.backend) } }
end)

Specs.AddRow("unit.castbar.width_mode", function(env)
    local unit, UP, values = env.unit, M.UnitPage, Kit().values.widthSource
    return { kind = "dropdown", enabled = MsufOn, reason = BackendReason(unit), dependents = true, values = values,
        row = { "dropdown", "widthMode", "manual", { "Width mode", values, env.width },
            get = function() return ReadWidthSource(unit) end,
            customSetReason = COMPOSITE,
            write = { call = SetValue, keyOnly = true, convert = NormalizeWidthSource,
                accept = function() return WidthSourceKey(unit) ~= nil end, args = { "MSUF2_CASTBAR_WIDTH_MODE" } }, --[[schema setter: H4.UnitFrameVisuals.21]]
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.width_mode", "general", WidthSourceKey(unit)) } }
end)

-- Below the utility cooldown viewer (Mainline player): switching it on resets the castbar offset.
Specs.AddRow("unit.castbar.utility_anchor", function(env)
    local unit, UP = env.unit, M.UnitPage
    local key = "castbarPlayerAnchorToUtility"
    local label = M.Format("%s · %s", M.Tr("Below"), M.Tr("Utility cooldown viewer"))
    return { kind = "toggle", enabled = MsufOn, reason = BackendReason(unit), row = { "toggle", "utilityAnchor", false, { label },
        get = function() return UP.ReadGeneralBool(key, false) end,
        companionWrites = { "general.castbarPlayerOffsetX", "general.castbarPlayerOffsetY" },
        write = { call = SetValue, keyOnly = true, args = { "MSUF2_CASTBAR_UTILITY_ANCHOR" },
            before = function(value)
                local g = General()
                if value == true and g[key] ~= true then g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 0, 0 end
            end },
        scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.utility_anchor", "general", key) } }
end)

-- A numeric general row of the castbar (size and layer rows): the saved number, or the default.
local function SliderRow(path, id, label, low, high, reason, keyOf, defaultOf, enabled, value)
    Specs.AddRow("unit.castbar." .. path, function(env)
        local unit, UP = env.unit, M.UnitPage
        local key, default = keyOf(unit), defaultOf(unit)
        return { kind = "slider", enabled = enabled, value = value, reason = BackendReason(unit),
            row = { "slider", id, default, { label, low, high, 1, env.width },
            get = function() return ReadNumber(key, default) end,
            write = { call = SetNumber, keyOnly = true, args = { reason } }, --[[schema setter: UnitFrameVisuals.22, UnitFrameVisuals.27, UnitFrameVisuals.28]]
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar." .. path, "general", key), roundStep = true } }
    end)
end
SliderRow("manual_width", "manualWidth", "Manual width", 40, 900, "MSUF2_CASTBAR_WIDTH", WidthKey,
    function(unit) return DefaultSize(unit).width end,
    function(unit) return MsufOn(unit) and ReadWidthSource(unit) == "manual" end)
SliderRow("height", "height", "Height", 6, 80, "MSUF2_CASTBAR_HEIGHT", HeightKey,
    function(unit) return DefaultSize(unit).height end, MsufOn)
SliderRow("frame_layer", "castbarLayer", "Layer (0-30)", 0, 30, "MSUF2_CASTBAR_LAYER",
    function(unit) return DetailKey(unit, "FrameLevelOffset") end, function() return 6 end, MsufOn)

-- The Enable switch of the icon, spell text, time and cast target text: the saved bool of the unit's field. These
-- are the list switches of their parts too (presence below), so the Schema row is built apart from the row spec.
local FEATURES = {
    { path = "feature.msuf2_castbar_icon", field = "icon", default = true, reason = "MSUF2_CASTBAR_ICON", presence = "icon" },
    { path = "feature.msuf2_castbar_text", field = "text", default = true, reason = "MSUF2_CASTBAR_TEXT", presence = "spell" },
    { path = "feature.msuf2_castbar_time", field = "time", default = true, reason = "MSUF2_CASTBAR_TIME", presence = "time" },
    { path = "show_target_name", id = "targetNameToggle", field = "targetName", default = false, reason = "MSUF2_CASTBAR_TARGET_NAME",
        presence = "spell" },
}
local function FeatureSchema(ctx, unit, feature)
    local UP = M.UnitPage
    local key = UP.CASTBAR_FIELDS[unit][feature.field]
    local default = feature.default
    return { "switch", feature.id or key, default, { "Enable" },
        get = function() return UP.ReadGeneralBool(key, default) end,
        write = { call = UP.SetGeneralBool, keyOnly = true, args = { feature.reason, { castbar = true, preview = true } } },
        --[[schema setter: UnitFrameVisuals.23, UnitFrameVisuals.25]]
        scope = unit, meta = UP.SettingMeta(ctx, "castbar." .. feature.path, "general", key) }
end
for _, feature in ipairs(FEATURES) do
    Specs.AddRow("unit.castbar." .. feature.path, function(env)
        return { kind = "toggle", switch = true, dependents = true, enabled = MsufOn, reason = BackendReason(env.unit),
            row = FeatureSchema(env.ctx, env.unit, feature) }
    end)
end

-- The detail rows of the icon, spell text, cast target text and time: one general key per row, saved as a value
-- (dropdown) or a number (slider), gated by the feature switch of their part. def: reason, suffix (or field, a name in
-- the unit's castbar fields), kind, default, label, values (a name in the kit's value lists) or slider = { low, high,
-- step }, gate (the feature), before (a slider's hook ahead of the write), after (a dropdown's hook after it),
-- companion (the key suffix the row also writes), dependents.
local DETAILS = {
    { reason = "MSUF2_CASTBAR_ICON_POSITION", suffix = "IconPosition", kind = "dropdown", default = "LEFT", label = "Position",
        values = "iconPosition", gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_SIZE", suffix = "IconSize", kind = "slider", default = 0, label = "Size", slider = { 0, 128, 1 }, gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_ZOOM", suffix = "IconZoom", kind = "slider", default = 100, label = "Icon Zoom (%)", slider = { 100, 200, 1 },
        gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_SPACING", suffix = "IconSpacing", kind = "slider", default = 1, label = "Spacing", slider = { 0, 40, 1 }, gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_BORDER_THICKNESS", suffix = "IconBorderThickness", kind = "slider", default = 0, label = "Border thickness",
        slider = { 0, 8, 1 }, gate = "icon", companion = "IconBorderStyle",
        -- A visible border cannot stay on style None: the first non-zero thickness upgrades it to Dark (once, never per tick).
        before = function(env, unit)
            local styleKey = DetailKey(unit, "IconBorderStyle")
            return function(value)
                if tonumber(value) and tonumber(value) > 0 and tostring(ReadValue(styleKey, "DARK")):upper() == "NONE" then
                    General()[styleKey] = "DARK"
                    M.RequestRefresh(env.ctx, "castbar-icon-border-style-upgrade")
                end
            end
        end },
    { reason = "MSUF2_CASTBAR_ICON_BORDER_STYLE", suffix = "IconBorderStyle", kind = "dropdown", default = "DARK", label = "Border Style",
        values = "iconBorderStyle", gate = "icon", dependents = true,
        after = function(env) return function() M.RequestRefresh(env.ctx, "castbar-icon-border-style") end end },
    { reason = "MSUF2_CASTBAR_ICON_LAYER", suffix = "IconFrameLevelOffset", kind = "slider", default = 0, label = "Layer (0-30)",
        slider = { 0, 30, 1 }, gate = "icon" },
    { reason = "MSUF2_CASTBAR_SPELL_POSITION", suffix = "SpellNamePosition", kind = "dropdown", default = "LEFT", label = "Position preset",
        values = "textPosition", gate = "text" },
    { reason = "MSUF2_CASTBAR_SPELL_SIZE", suffix = "SpellNameFontSize", kind = "slider", default = 0, label = "Size", slider = { 0, 48, 1 }, gate = "text" },
    { reason = "MSUF2_CASTBAR_TARGET_NAME_POSITION", suffix = "TargetNamePosition", kind = "dropdown", default = "BELOW", label = "Position preset",
        values = "textPosition", gate = "targetName" },
    { reason = "MSUF2_CASTBAR_TARGET_NAME_SIZE", suffix = "TargetNameFontSize", kind = "slider", default = 10, label = "Size", slider = { 6, 48, 1 },
        gate = "targetName" },
    { reason = "MSUF2_CASTBAR_TARGET_NAME_ALIGN", suffix = "TargetNameAlign", kind = "dropdown", default = "RIGHT", label = "Alignment",
        values = "textAlign", gate = "targetName" },
    { reason = "MSUF2_CASTBAR_TIME_FORMAT", field = "timeFormat", kind = "dropdown", default = "CURRENT", label = "Format",
        values = "timeFormat", gate = "time" },
    { reason = "MSUF2_CASTBAR_TIME_POSITION", suffix = "TimePosition", kind = "dropdown", default = "RIGHT", label = "Position preset",
        values = "textPosition", gate = "time" },
    { reason = "MSUF2_CASTBAR_TIME_SIZE", suffix = "TimeFontSize", kind = "slider", default = 0, label = "Size", slider = { 0, 48, 1 }, gate = "time" },
}
for _, def in ipairs(DETAILS) do
    local gate = Gate(def.gate)
    local slider = def.slider ~= nil
    Specs.AddRow(("unit.castbar.detail." .. def.reason):lower(), function(env)
        local unit, UP = env.unit, M.UnitPage
        local key = def.suffix and DetailKey(unit, def.suffix) or UP.CASTBAR_FIELDS[unit][def.field]
        local values = def.values and Kit().values[def.values]
        local row = { def.kind, key, def.default,
            slider and { def.label, def.slider[1], def.slider[2], def.slider[3], env.width } or { def.label, values, env.width },
            reason = def.reason, scope = unit, roundStep = slider,
            meta = UP.SettingMeta(env.ctx, "castbar.detail." .. def.reason, "general", key) }
        row.get = function()
            if slider then return ReadNumber(key, def.default) end
            return ReadValue(key, def.default)
        end
        if def.before then
            row.customSetReason = "Adjusts coupled text-width or truncation settings before the numeric write."
            row.write = { call = SetNumber, keyOnly = true, args = { def.reason }, before = def.before(env, unit) } --[[schema setter: H4.UnitFrameVisuals.15]]
        else
            row.write = { call = slider and SetNumber or SetValue, keyOnly = true, args = { def.reason },
                after = def.after and def.after(env) or nil, fallback = not slider and def.default or nil } --[[schema setter: UnitFrameVisuals.DetailRows]]
        end
        if def.companion then row.companionWrites = { "general." .. DetailKey(unit, def.companion) } end
        return { kind = def.kind, row = row, values = values, dependents = def.dependents, enabled = gate, reason = BackendReason(unit) }
    end)
end

-- Spell text width: the behavior dropdown can initialize the paired manual width.
Specs.AddRow("unit.castbar.spell_text_width_mode", function(env)
    local unit, UP, values = env.unit, M.UnitPage, Kit().values.truncate
    local maxWidth = DetailKey(unit, "SpellNameMaxWidth")
    return { kind = "dropdown", enabled = TextOn, reason = BackendReason(unit), dependents = true, values = values,
        row = { "dropdown", "spellTextWidthMode", "AUTO", { "Width behavior", values, env.width },
            get = function() return ReadSpellTextWidthMode(unit) end,
            customSetReason = COMPOSITE, companionWrites = { "general." .. maxWidth },
            set = function(value)
                local nextValue = tostring(value or "AUTO"):upper()
                if nextValue ~= "CLIP" and nextValue ~= "NONE" then nextValue = "AUTO" end
                SetValue(DetailKey(unit, "SpellNameTruncate"), nextValue, "MSUF2_CASTBAR_SPELL_TRUNCATE")
                if nextValue == "CLIP" and ReadNumber(maxWidth, 0) <= 0 then
                    SetNumber(maxWidth, DefaultSpellTextManualWidth(unit), "MSUF2_CASTBAR_SPELL_MAX_WIDTH")
                end
            end,
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.spell_text_width_mode", "general", DetailKey(unit, "SpellNameTruncate")) } }
end)
SliderRow("spell_text_manual_width", "spellTextManualWidth", "Manual text width", 20, 500, "MSUF2_CASTBAR_SPELL_MAX_WIDTH",
    function(unit) return DetailKey(unit, "SpellNameMaxWidth") end, function() return 0 end,
    function(unit) return TextOn(unit) and ReadSpellTextWidthMode(unit) == "CLIP" end, { "Width behavior", "Manual width" })

-- Player: the spell rank (Classic clients).
Specs.AddRow("unit.castbar.show_spell_rank", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "toggle", enabled = MsufOn, reason = BackendReason(unit), row = { "toggle", "spellRank", false, { "Show spell rank" },
        get = function() return UP.ReadGeneralBool("castbarPlayerShowSpellRank", false) end,
        write = { call = UP.SetGeneralBool, keyOnly = true, args = { "MSUF2_CASTBAR_SPELL_RANK", { castbar = true, preview = true } } },
        scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.show_spell_rank", "general", "castbarPlayerShowSpellRank") } }
end)

-- The player and focus castbar color overrides of the Colors page (Pages/MSUF_Menu2_AdvancedColors_Frames.lua, Castbar
-- Colors): the switches, the player's mode and the swatches. A write re-reads the rows that follow the switch (dependents).
local COLORS = "menu2.opt.colors.advanced."
local function PlayerOverrideSaved() return M.AdvancedColorsParts.G().playerCastbarOverrideEnabled == true end
local function PlayerOverrideModeSaved() return M.AdvancedColorsParts.G().playerCastbarOverrideMode or "CLASS" end
local function FocusOverrideSaved() return M.AdvancedColorsParts.G().focusCastbarOverrideEnabled == true end
local function PlayerOverrideOn() return M.AdvancedColorsParts.ApiValue("GetPlayerCastbarOverrideEnabled", PlayerOverrideSaved) end
local function PlayerOverrideMode() return M.AdvancedColorsParts.ApiValue("GetPlayerCastbarOverrideMode", PlayerOverrideModeSaved) end
local function OverrideEnabledSpec(env, meta, label, get, set, owned)
    return function()
        local C = M.AdvancedColorsParts
        local spec = { id = meta.controlId, kind = "toggle", labelKey = label, settingPath = meta.settingKey,
            scope = owned and "colors" or env.ctx.key, applyDomain = owned and "castbar" or "menuState", meta = meta,
            get = get, write = { source = C.G, call = set }, defaultSource = function() end }
        if owned then
            spec.setting, spec.customSetReason = M.ControlSchema.FromMeta(meta), "Dispatches the composite widget's existing command owner."
        end
        return spec
    end
end
Specs.AddRow(COLORS .. "castbar.player.override.enabled", function(env)
    local C = M.AdvancedColorsParts
    local meta = C.Meta("castbar.player_override.enabled")
    return { kind = "toggle", switch = true, dependents = true, row = { "switch", meta.controlId, nil, { "Player override" } },
        spec = OverrideEnabledSpec(env, meta, "Player override", PlayerOverrideOn,
            function(record, key, value)
                if not C.ApiCall("SetPlayerCastbarOverrideEnabled", value) then
                    record[key] = value and true or false
                    C.ApplyCastbarColors()
                end
            end) }
end)
Specs.AddRow(COLORS .. "castbar.focus.override.enabled", function(env)
    local C = M.AdvancedColorsParts
    local meta = C.Meta("castbar.focus_override.enabled")
    return { kind = "toggle", switch = true, dependents = true, row = { "switch", meta.controlId, nil, { "Focus override" } },
        spec = OverrideEnabledSpec(env, meta, "Focus override", FocusOverrideSaved,
            function(record, key, value)
                record[key] = value and true or false
                C.ApplyCastbarColors()
            end, true) }
end)
Specs.AddRow(COLORS .. "castbar.player.override.mode", function(env)
    local C = M.AdvancedColorsParts
    local meta = C.Meta("castbar.player_override.mode")
    local values = C.ValueTextPairs "CLASS=Class color|CUSTOM=Custom color"
    return { kind = "dropdown", values = values, row = { "dropdown", meta.controlId, nil, { "Mode", values, 190 } },
        -- The mode applies while the player override is on.
        enabled = function() return not not PlayerOverrideOn() end,
        spec = function()
            return { id = meta.controlId, kind = "dropdown", labelKey = "Mode", settingPath = meta.settingKey, scope = env.ctx.key,
                applyDomain = "menuState", meta = meta, defaultSource = function() end,
                get = PlayerOverrideMode,
                write = { source = C.G, call = function(record, key, value)
                    if not C.ApiCall("SetPlayerCastbarOverrideMode", value) then record[key] = value C.ApplyCastbarColors() end
                end } }
        end }
end)

-- The castbar swatches of that page. The declaration is what the page leaves on its swatch (a text-color detail carries no
-- label key), and state() names the provider the picker captures and restores (the row's undo state, which the part's colors
-- palette reads through the spec). Each swatch gates as the page's refresh does.
local function CastColor(id, label, path, get, set, state, enabled, detail, reason, value)
    Specs.AddRow(COLORS .. id, function()
        local meta = M.AdvancedColorsParts.Meta(path)
        return { kind = "color", enabled = enabled, reason = reason, value = value, state = state, row = { "color", meta.controlId, nil, { label } },
            spec = function()
                return { id = meta.controlId, kind = "color", labelKey = not detail and label or nil, settingPath = meta.settingKey,
                    scope = "colors", applyDomain = "castbar", meta = meta, get = get, set = set,
                    customSetReason = "Writes the RGB/opacity channels and dependent color-mode state together." }
            end }
    end)
end
CastColor("castbar.player.override.custom.color", "Custom color", "castbar.player_override.custom_color",
    function() return M.AdvancedColorsParts.ApiRGB("GetPlayerCastbarOverrideColor", 0, 0.6, 1) end,
    function(r, g, b)
        local C = M.AdvancedColorsParts
        if not C.ApiSetRGB("SetPlayerCastbarOverrideColor", r, g, b) then C.ApplyCastbarColors() end
    end, Specs.ContextState("cast.player_override"), function() return not not PlayerOverrideOn() and PlayerOverrideMode() == "CUSTOM" end,
    nil, M.Widgets.TurnOnReason("Player override", PlayerOverrideOn), { "Mode", "Custom color" })
CastColor("castbar.focus.override.custom.color", "Focus interruptible cast color", "castbar.focus_override.custom_color",
    function() return M.AdvancedColorsParts.TableRGB(M.AdvancedColorsParts.G(), "focusCastbarOverrideColor", 0.58, 0.52, 1) end,
    function(r, g, b)
        local C = M.AdvancedColorsParts
        C.SetTableRGB(C.G(), "focusCastbarOverrideColor", r, g, b)
        C.ApplyCastbarColors()
    end, Specs.ContextState("cast.focus_override"), FocusOverrideSaved, nil, M.Widgets.TurnOnReason("Focus override", FocusOverrideSaved))
CastColor("api.set.castbar.target.name.color", "Cast Target Name Color", "api.SetCastbarTargetNameColor",
    function() return M.AdvancedColorsParts.ApiRGB("GetCastbarTargetNameColor", 1, 1, 1) end,
    function(r, g, b, a)
        local C = M.AdvancedColorsParts
        if not C.ApiSetRGB("SetCastbarTargetNameColor", r, g, b, a) then C.ApplyCastbarColors() end
    end, Specs.ContextState("cast.target_text"))
-- The three text colors of the castbar the page's "Editing:" selector names; the target text exists beside the player's own.
for _, detail in ipairs({ { "castbar.text.color.spell.name", "Spell text color", "spell_name", "SpellName" },
    { "castbar.text.color.time", "Cast time color", "time", "Time" },
    { "castbar.text.color.target.name", "Target text color", "target_name", "TargetName" } }) do
    local suffix = detail[4]
    CastColor(detail[1], detail[2], "castbar.text_color." .. detail[3],
        function() return M.AdvancedColorsParts.CastDetailRGB(suffix) end,
        function(r, g, b) M.AdvancedColorsParts.SetCastDetailRGB(suffix, r, g, b) end,
        function() return M.ColorsPage.CastDetailState(M.AdvancedColorsParts.CastDetailUnit(), suffix) end,
        suffix == "TargetName" and function() return M.AdvancedColorsParts.CastDetailUnit() ~= "player" end or nil, true)
end

-- Follow shared color: this button returns the spell, time and target text colors of the castbar the page's selector names to
-- the shared one.
Specs.AddRow(COLORS .. "castbar.text.color.reset", function(env)
    local C = M.AdvancedColorsParts
    local meta = C.Meta("castbar.text_color.reset", "ephemeral")
    meta.searchIndexed = true
    return { kind = "button", row = { "button", meta.controlId, nil, { "Follow shared color" } },
        spec = function()
            return { id = meta.controlId, kind = "button", labelKey = "Follow shared color", scope = "colors", applyDomain = "castbar",
                meta = meta, actionKey = meta.actionKey, setting = M.ControlSchema.FromMeta(meta), settingPath = meta.settingKey,
                ephemeralReason = "Menu selection, disclosure or preview state; no addon profile setting is written." }
        end,
        action = function()
            C.ResetCastDetailRGB()
            M.RequestRefresh(nil, "advanced-colors-button")
        end }
end)

-- The Castbar section switch (Enable Castbar): the part's list switch. It coordinates the provider, the enable key and
-- the remembered provider, and stays reachable with the player's castbar forced off only through the provider row.
local function EnabledSchema(ctx, unit)
    local UP = M.UnitPage
    local fields, state = UP.CASTBAR_FIELDS[unit], State(unit)
    local memory = ProviderMemoryKey(fields)
    -- tip: the title tooltip a section header's switch (W.SectionSwitch) puts on the control; the editor builds no header.
    return { "sectionSwitch", "enabled", true, { "Enable Castbar" }, tip = { "Enable Castbar", nil, { hook = true } },
        get = function() return state.read() ~= "HIDE" end,
        customSetReason = "Coordinates the selected castbar provider, enabled state and dependent backend settings.", set = state.setEnabled,
        scope = unit, setting = M.ControlSchema.Family({ "general." .. fields.backend, "general." .. fields.enable, "general." .. memory }),
        meta = UP.CastbarSpecKit.EnabledMeta(ctx, fields) }
end
local function NotForceOff(unit) return not State(unit).isForceOff() end
Specs.AddRow("unit.castbar.enabled", function(env)
    return { kind = "toggle", switch = true, dependents = true, enabled = NotForceOff, row = EnabledSchema(env.ctx, env.unit) }
end)

-- Use MSUF: the button of the castbar notice while the unit's castbar is off or on Blizzard (EditorCastbarNotice). It hands the
-- castbar back to MSUF and repaints the selection, as the 7.0 page's notice button did; its declaration is the page's.
Specs.AddRow("unit.castbar.use_msuf", function(env)
    local UP, unit, label = M.UnitPage, env.unit, "Use MSUF"
    local fields, state = UP.CASTBAR_FIELDS[unit], State(unit)
    return { kind = "button", row = { "button", "use_msuf", nil, { label } },
        enabled = function() return select(2, UP.EditorCastbarNotice(unit)) == true end,
        spec = function(ctx)
            local meta = UP.ControlMeta(ctx, "castbar.use_msuf", "setting")
            meta.label, meta.kind, meta.settingKey = label, "button", "general." .. tostring(fields.enable)
            meta.command = { kind = "toggle", valueKind = "boolean",
                get = function() return state.read() ~= "HIDE" end,
                companionWrites = { "general." .. fields.backend, "general." .. ProviderMemoryKey(fields) },
                customSetReason = COMPOSITE,
                set = function(value) state.setEnabled(value == true) end }
            return { id = meta.controlId, kind = "button", labelKey = label, settingPath = meta.settingKey, scope = unit,
                applyDomain = "castbar", meta = meta, setting = M.ControlSchema.FromMeta(meta),
                get = meta.command.get, customSetReason = COMPOSITE }
        end,
        action = function()
            state.set("MSUF")
            env.ui:RefreshSelection()
        end }
end)

-- The list switches of the Castbar parts answer their writes from the same Schema rows (the presence specs of
-- Specs/MSUF_Menu2_Specs_Presence.lua carry no row of their own), so a click builds no hidden page.
Specs.Late(function()
    local presence = Specs.presence
    local enabled = presence["unit.castbar.enabled"]
    if enabled then
        enabled.row = function(ctx, unit) return EnabledSchema(ctx, unit), "toggle" end
        enabled.enabled = function(unit) return M.UnitPage.FrameEnabled(unit) and NotForceOff(unit) end
    end
    for _, feature in ipairs(FEATURES) do
        local spec = presence["unit.castbar." .. feature.path .. "\031" .. feature.presence]
        if spec then
            spec.row = function(ctx, unit) return FeatureSchema(ctx, unit, feature), "toggle" end
            spec.enabled = function(unit) return M.UnitPage.FrameEnabled(unit) and MsufOn(unit) end
        end
    end
end, { presence = { "unit.castbar" } })

-- The Portrait section's cast-icon toggle, shown next to the castbar icon rows: the same per-unit key, gated by the portrait.
-- A second surface carries no setting key of its own (the Portrait control owns that Search target), so the generators
-- cannot project it from the row: it binds as `spec` and the page keeps its record.
Specs.AddRow("unit.castbar.portrait_cast_icon", function(env)
    local unit, UP = env.unit, M.UnitPage
    local row = { "toggle", "portraitCastIcon", false, { "Show cast spell icon in portrait" },
        get = function() return UP.ReadBool(unit, "portraitCastSpellIcon", false) end,
        write = { call = UP.SetPortraitValue, boolean = true, args = { "MSUF2_PORTRAIT_CAST_ICON" },
            after = function() M.RequestRefresh(env.ctx, "portrait-cast-icon-mirror") end }, --[[schema setter: UnitFrameVisuals.24]]
        scope = unit, setting = unit .. ".portraitCastSpellIcon",
        meta = UP.ReviewedMeta(env.ctx, "castbar.portrait_cast_icon", "setting", "duplicate",
            "Second surface for the Portrait section cast-icon toggle; that control owns the Search target for portraitCastSpellIcon.") }
    local function PortraitOn() return UP.NormalizePortrait(unit) ~= "OFF" end
    return { kind = "toggle", dependents = true, enabled = PortraitOn, reason = M.Widgets.TurnOnReason("Portrait", PortraitOn), row = row,
        spec = function(ctx) return M.ControlSchema.UnitSpec(ctx, row, "toggle") end }
end)
