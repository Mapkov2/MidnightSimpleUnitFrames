-- Layout state owner; dependencies bind once when the page module loads.
local _, MSUF = ...
local M = MSUF.MSUF2
M.UnitSectionFactories = M.UnitSectionFactories or {}

local function RequireFields(domain, values, fields)
    assert(type(values) == "table", domain .. " interface is required")
    for key in fields:gmatch("%S+") do
        assert(values[key] ~= nil, domain .. "." .. key .. " is required")
    end
end

M.UnitSectionFactories.Layout = function(profile, controls, layout, healthColors, runtime)
    RequireFields("Layout.Profile", profile, "EnsureDB GetConf GetGeneral ReadBool ReadNumber NormalizeBossLayoutMode UpdateLoadActive")
    RequireFields("Layout.Controls", controls, "Widgets Theme Schema SetControlEnabled SettingMeta RegisterControl UnitOptions TooltipOptions Shared")
    RequireFields("Layout.Layout", layout, "PixelLayoutRegion LoadConditions BossLayouts Separators AnchorSectionHeight")
    RequireFields("Layout.HealthColors", healthColors, "Global Labels Aliases Options")
    RequireFields("Layout.Runtime", runtime, "Core RequestUnitApply")
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_UnitSections_Layout.lua"
local VT, UP = M.ValueTextList, M.UnitPage
local EnsureDB, GetConf, GetGeneral = profile.EnsureDB, profile.GetConf, profile.GetGeneral
local ReadBool, ReadNumber = profile.ReadBool, profile.ReadNumber
local NormalizeBossLayoutMode, UpdateLoadActive = profile.NormalizeBossLayoutMode, profile.UpdateLoadActive
local SettingMeta, RegisterControl = controls.SettingMeta, controls.RegisterControl
local UnitSectionShared = controls.Shared
local BOSS_LAYOUT_OPTIONS, SEPARATORS = layout.BossLayouts, layout.Separators
local HEALTH_COLOR_GLOBAL, HEALTH_COLOR_LABELS = healthColors.Global, healthColors.Labels
local HEALTH_COLOR_ALIASES, HEALTH_COLOR_OPTIONS = healthColors.Aliases, healthColors.Options
local Core, RequestUnitRuntimeApply = runtime.Core, runtime.RequestUnitApply

local TOT_INLINE_CUSTOM_SEPARATOR = "__CUSTOM__"
local TOT_INLINE_CUSTOM_SEPARATOR_MAX = 5
local TOT_INLINE_COLOR_AUTO = "AUTO"
local TOT_INLINE_COLOR_TOT_NAME = "TOT_NAME"
local TOT_INLINE_COLOR_TARGET_NAME = "TARGET_NAME"
local TOT_INLINE_COLOR_NPC = "NPC"
local TOT_INLINE_COLOR_DEFAULT = "DEFAULT"
local TOT_INLINE_COLOR_VALUES = M.KeySet(TOT_INLINE_COLOR_AUTO, TOT_INLINE_COLOR_TOT_NAME, TOT_INLINE_COLOR_TARGET_NAME,
    TOT_INLINE_COLOR_NPC, TOT_INLINE_COLOR_DEFAULT)
local AutomaticCooldownProvider = Core.AutomaticProvider
--- The Integrations module answers whether the switch is on.
local function CooldownAnchorEnabled()
    return Core.CooldownEnabled(GetGeneral and GetGeneral() or nil) == true
end
--- Hides the anchor switch on clients that can never host a Cooldown Manager.
local CooldownAnchorSupported = MSUF.Require("MSUF_CooldownAnchorSupported", FILE)

local TOT_INLINE_SEPARATOR_VALUES = {}
local TOT_INLINE_SEPARATOR_OPTIONS = {}
for i = 1, #SEPARATORS do
    local item = SEPARATORS[i]
    local value = item and item.value
    TOT_INLINE_SEPARATOR_OPTIONS[#TOT_INLINE_SEPARATOR_OPTIONS + 1] = item
    if value ~= nil then TOT_INLINE_SEPARATOR_VALUES[value == "" and " " or value] = true end
end
TOT_INLINE_SEPARATOR_OPTIONS[#TOT_INLINE_SEPARATOR_OPTIONS + 1] = { value = TOT_INLINE_CUSTOM_SEPARATOR, text = "Custom" }
local function CleanToTInlineCustomSeparator(value) return M.CleanToTInlineCustomSeparator(value, TOT_INLINE_CUSTOM_SEPARATOR_MAX) end
local function ToTInlineSeparatorDropdownValue(conf)
    local token = conf and conf.totInlineSeparator
    if token == TOT_INLINE_CUSTOM_SEPARATOR then return TOT_INLINE_CUSTOM_SEPARATOR end
    if type(token) == "string" and token ~= "" then return TOT_INLINE_SEPARATOR_VALUES[token] and (token == " " and "" or token)
        or TOT_INLINE_CUSTOM_SEPARATOR end
    return "|"
end
local function NormalizeToTInlineColorMode(value)
    value = tostring(value or "")
    if TOT_INLINE_COLOR_VALUES[value] then return value end
    return TOT_INLINE_COLOR_AUTO
end
-- The stored choice, also while NPC colours are off (the option is then disabled, so NPC cannot be newly
-- picked): the runtime, the colour picker and the preview keep using it, and the page never rewrites it.
local function ToTInlineColorDropdownValue(conf)
    return NormalizeToTInlineColorMode(conf and conf.totInlineColorMode)
end
local function NormalizeHealthColorMode(value)
    if value == nil or value == HEALTH_COLOR_GLOBAL then return nil end
    if type(value) ~= "string" then return nil end
    return HEALTH_COLOR_ALIASES[value] or HEALTH_COLOR_ALIASES[value:lower()]
end
local function GlobalHealthColorMode()
    local g = GetGeneral()
    local mode = g and g.barMode
    if type(mode) == "string" then mode = mode:lower() end
    if not HEALTH_COLOR_LABELS[mode] then
        mode = g and g.useClassColors == true and "class" or "dark"
    end
    if mode == "gradient" and g and g.enableHealthGradient == false then mode = "class" end
    return mode
end
local function HealthColorModeLabel(mode)
    return HEALTH_COLOR_LABELS[mode] or HEALTH_COLOR_LABELS.dark
end
local function HealthColorModeOptions()
    HEALTH_COLOR_OPTIONS[1].text = M.Format("All frames (%s)", M.Tr(HealthColorModeLabel(GlobalHealthColorMode())))
    return HEALTH_COLOR_OPTIONS
end
local function ToTInlineNPCColorAvailable()
    local db = EnsureDB()
    local gen = db and db.general
    local wantNpc = gen and gen.npcNameRed
    local conf = GetConf("targettarget")
    if conf and conf.fontOverride and conf.npcNameRed ~= nil then wantNpc = conf.npcNameRed end
    if wantNpc ~= true then return false end
    if not gen then return false end
    if gen.npcColorMode ~= "type" then return false end
    if gen.npcTypeColorText == false then return false end
    if gen.npcTypeToT == false then return false end
    return true
end
local function ToTInlineColorOptions()
    local npcAvailable = ToTInlineNPCColorAvailable()
    return {
        { value = TOT_INLINE_COLOR_AUTO, text = "Auto" },
        { value = TOT_INLINE_COLOR_TOT_NAME, text = "ToT Name Color" },
        { value = TOT_INLINE_COLOR_TARGET_NAME, text = "Target Name Color" },
        { value = TOT_INLINE_COLOR_NPC, text = "NPC / Type Color", disabled = not npcAvailable },
        { value = TOT_INLINE_COLOR_DEFAULT, text = "Default (Font Color)" },
    }
end
local UnitAnchor = {
    choices = VT("GLOBAL", "Global anchor", "EssentialCooldownViewer", "Essential cooldown viewer",
        "UtilityCooldownViewer", "Utility cooldown viewer", "BuffIconCooldownViewer", "Tracked buffs viewer",
        "player", "Player frame", "target", "Target frame", "targettarget", "Target of Target frame",
        "focustarget", "Focus Target frame", "focus", "Focus frame", "pet", "Pet frame"),
    points = VT("TOPLEFT", "TOPLEFT", "TOP", "TOP", "TOPRIGHT", "TOPRIGHT", "LEFT", "LEFT", "CENTER", "CENTER",
        "RIGHT", "RIGHT", "BOTTOMLEFT", "BOTTOMLEFT", "BOTTOM", "BOTTOM", "BOTTOMRIGHT", "BOTTOMRIGHT"),
    standard = M.KeySetFromWords("GLOBAL global FREE EssentialCooldownViewer UtilityCooldownViewer BuffIconCooldownViewer player target targettarget " ..
        "focustarget focus pet"),
    listed = M.KeySetFromWords "player target targettarget focustarget focus pet EssentialCooldownViewer UtilityCooldownViewer BuffIconCooldownViewer",
}
function UnitAnchor.CustomName(conf)
    local custom = (type(conf.anchorFrameName) == "string" and conf.anchorFrameName) or ""
    if custom ~= "" then return custom end
    local raw = conf.anchorToUnitframe
    if type(raw) == "string" and raw ~= "" and UnitAnchor.standard[raw] ~= true then return raw end
    return ""
end
-- The closures below are built once per section for its unit, so every dropdown read and
-- every refresh is a single call, as the per-build locals they replace were.
function UnitAnchor.ValuesFor(unit)
    return function()
        local values = {}
        local conf = GetConf(unit)
        local custom = UnitAnchor.CustomName(conf)
        local _, automaticProviderLabel = AutomaticCooldownProvider()
        local cooldownAnchorEnabled = CooldownAnchorEnabled()
        if custom ~= "" then
            local text = custom
            if #text > 24 then text = text:sub(1, 21) .. "..." end
            values[#values + 1] = { value = "__CUSTOM", text = M.Format("Custom: %s", text) }
        end
        local available = M.AnchorTargetValues(UnitAnchor.choices, conf.anchorToUnitframe, unit)
        for i = 1, #available do
            local item = available[i]
            if item.value == "GLOBAL" or item.value ~= unit then
                if item.value == "GLOBAL" and automaticProviderLabel and cooldownAnchorEnabled then
                    values[#values + 1] = {
                        value = "GLOBAL",
                        text = M.Format("Global anchor (%s Anchor)", automaticProviderLabel),
                    }
                else
                    values[#values + 1] = item
                end
            end
        end
        return values
    end
end
function UnitAnchor.ValueFor(unit)
    return function()
        local conf = GetConf(unit)
        if UnitAnchor.CustomName(conf) ~= "" then return "__CUSTOM" end
        local v = conf.anchorToUnitframe
        if UnitAnchor.listed[v] then return v end
        return "GLOBAL"
    end
end
function UnitAnchor.PointValueFor(unit)
    return function()
        local point = GetConf(unit).point or "CENTER"
        local points = UnitAnchor.points
        for i = 1, #points do
            if points[i].value == point then return point end
        end
        return "CENTER"
    end
end
function UnitAnchor.Apply(unit)
    M.RequestUnitDomains(unit, "MSUF2_ANCHORING", { preview = true })
end
-- The rows of the Anchor section that save a value: the two dropdowns and the Cooldown Manager switch, without their card
-- position and focus hooks. The page places them; the editor lists the same rows (Specs/MSUF_Menu2_Specs_Anchor.lua).
function UnitAnchor.Rows(ctx, unit, width)
    local _, provider = AutomaticCooldownProvider()
    return {
        anchorTo = { "dropdown", "anchorToUnitframe", "GLOBAL", { "Anchor To", UnitAnchor.ValuesFor(unit), width },
            get = UnitAnchor.ValueFor(unit),
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".anchorFrameName" },
            set = function(v)
                if v == "__CUSTOM" then return end
                local conf = GetConf(unit)
                conf.anchorToUnitframe = v or "GLOBAL"
                conf.anchorFrameName = nil
                UnitAnchor.Apply(unit)
            end,
            -- Changing the anchor target also clears any custom anchor frame name (same unit root).
            meta = SettingMeta(ctx, "anchoring.anchor_to", unit, "anchorToUnitframe"), scope = unit,
        },
        point = { "dropdown", "point", "CENTER", { "Anchor Point", UnitAnchor.points, width },
            get = UnitAnchor.PointValueFor(unit),
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".relativePoint" },
            set = function(v)
                local conf = GetConf(unit)
                v = v or "CENTER"
                conf.point = v
                conf.relativePoint = v
                UnitAnchor.Apply(unit)
            end,
            -- The anchor point writes point and relativePoint together (same unit root).
            meta = SettingMeta(ctx, "anchoring.anchor_point", unit, "point"), scope = unit,
        },
        cooldown = { "switch", "anchorToCooldown", false, { provider and (provider .. " Anchor") or "Follow Blizzard's Essential Cooldowns" },
            get = CooldownAnchorEnabled,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.", set = function(enabled)
                Core.SetCooldownEnabled(enabled, true)
                M.RequestOrRefresh(ctx, "unit-anchoring-cooldown-manager")
            end,
            meta = SettingMeta(ctx, "anchoring.cooldown_manager", "general", "anchorToCooldown"), scope = unit,
        },
    }
end
UP.AnchorRows = UnitAnchor.Rows
UP.CooldownAnchorSupported = CooldownAnchorSupported
-- The Inline Text rows of the Target page, without their card position (the page places them). They save on the Target of
-- Target record; `Refresh` repaints the page's gates after a write. The editor lists the same rows
-- (Specs/MSUF_Menu2_Specs_Text.lua); the page also takes the colour mode's read and write for its colour shortcut.
local function InlineTextRows(ctx, unit, rightW, Refresh)
    local applyFlags = { text = true, preview = true }
    local function ApplyToTInline(reason, forceToT, skipRefresh)
        RequestUnitRuntimeApply("target", reason, applyFlags)
        RequestUnitRuntimeApply("targettarget", reason, applyFlags, forceToT == true)
        if not skipRefresh and Refresh then Refresh() end
    end
    local function ColorMode()
        return ToTInlineColorDropdownValue(GetConf("targettarget"))
    end
    local function SetColorMode(value)
        GetConf("targettarget").totInlineColorMode = NormalizeToTInlineColorMode(value)
        ApplyToTInline("MSUF2_TOT_INLINE_COLOR", true)
    end
    return {
        show = { "flowToggle", "showToTInTargetName", false, { "Show Target of Target text inline" },
            get = function() return GetConf("targettarget").showToTInTargetName == true end,
            write = { source = function() return GetConf("targettarget") end, boolean = true,
                after = function() ApplyToTInline("MSUF2_TOT_INLINE") end }, --[[schema setter: UnitSections.12]]
            meta = SettingMeta(ctx, "inline_text.show_target_of_target", "targettarget", "showToTInTargetName"), scope = unit,
        },
        color = { "dropdown", "totInlineColorMode", TOT_INLINE_COLOR_AUTO, { "Inline color", ToTInlineColorOptions, rightW },
            get = ColorMode,
            customSetReason = "Applies the inline-name color mode and refreshes its dependent target text.", set = SetColorMode,
            meta = SettingMeta(ctx, "inline_text.color", "targettarget", "totInlineColorMode"), scope = unit,
        },
        separator = { "dropdown", "totInlineSeparator", "|", { "Inline separator", TOT_INLINE_SEPARATOR_OPTIONS, 170 },
            get = function() return ToTInlineSeparatorDropdownValue(GetConf("targettarget")) end,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { "targettarget.totInlineCustomSeparator" },
            set = function(v)
                local conf = GetConf("targettarget")
                if v == TOT_INLINE_CUSTOM_SEPARATOR then
                    conf.totInlineSeparator = TOT_INLINE_CUSTOM_SEPARATOR
                    conf.totInlineCustomSeparator = CleanToTInlineCustomSeparator(conf.totInlineCustomSeparator)
                else
                    conf.totInlineSeparator = (v ~= nil and tostring(v) ~= "") and tostring(v) or " "
                end
                ApplyToTInline("MSUF2_TOT_INLINE_SEPARATOR", true)
            end,
            meta = SettingMeta(ctx, "inline_text.separator", "targettarget", "totInlineSeparator"), scope = unit,
        },
        custom = { "textinput", "totInlineCustomSeparator", "", { "Custom separator", rightW },
            beforeBind = function(widget)
                if widget.SetMaxLetters then widget:SetMaxLetters(TOT_INLINE_CUSTOM_SEPARATOR_MAX) end
            end,
            get = function()
                local conf = GetConf("targettarget")
                local token = conf and conf.totInlineSeparator
                if token ~= TOT_INLINE_CUSTOM_SEPARATOR and type(token) == "string" and token ~= ""
                    and not TOT_INLINE_SEPARATOR_VALUES[token] then return CleanToTInlineCustomSeparator(token) end
                return CleanToTInlineCustomSeparator(conf and conf.totInlineCustomSeparator)
            end,
            customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { "targettarget.totInlineSeparator" },
            set = function(v)
                local conf = GetConf("targettarget")
                local token = conf and conf.totInlineSeparator
                local isCustom = token == TOT_INLINE_CUSTOM_SEPARATOR
                    or (type(token) == "string" and token ~= "" and not TOT_INLINE_SEPARATOR_VALUES[token])
                conf.totInlineCustomSeparator = CleanToTInlineCustomSeparator(v)
                if isCustom then
                    conf.totInlineSeparator = TOT_INLINE_CUSTOM_SEPARATOR
                    ApplyToTInline("MSUF2_TOT_INLINE_CUSTOM_SEPARATOR", true, true)
                end
            end,
            commitOnBlur = true,
            meta = SettingMeta(ctx, "inline_text.custom_separator", "targettarget", "totInlineCustomSeparator"), scope = unit,
        },
    }, ColorMode, SetColorMode
end
-- The gates of the rows, for the page's refresh and the editor's specs: the colour and separator need the switch, the
-- custom text also the Custom separator choice.
local function InlineTextState()
    local conf = GetConf("targettarget")
    return conf.showToTInTargetName == true, ToTInlineSeparatorDropdownValue(conf) == TOT_INLINE_CUSTOM_SEPARATOR
end
UP.InlineTextRows, UP.InlineTextState = InlineTextRows, InlineTextState
-- Boss and Arena stack their frames with the same model: a spacing slider and a layout tile picker.
local STACKED_LAYOUTS = {
    boss = { id = "boss_layout", title = "Boss Layout", height = 150,
        spacingLabel = "Boss spacing", spacingDefault = -36, spacingReason = "MSUF2_BOSS_SPACING",
        modeReason = "MSUF2_BOSS_LAYOUT_MODE", legacyInvert = true },
    arena = { id = "arena_layout", title = "Arena Layout", height = 160,
        spacingLabel = "Arena spacing", spacingDefault = -96, spacingReason = "MSUF2_ARENA_SPACING",
        modeReason = "MSUF2_ARENA_LAYOUT_MODE", tilesTitle = "Arena frame layout" },
}
-- What the tile picker of a stacked layout binds: its id, read and write. The editor lists the same setting as a plain
-- segment (Specs/MSUF_Menu2_Specs_Health.lua) from this declaration.
local function StackedLayoutModeSpec(ctx, unit, def)
    local meta = SettingMeta(ctx, def.id .. ".mode", unit, "bossLayoutMode")
    return {
        id = meta.controlId, kind = "segment", labelKey = def.tilesTitle or "Boss frame layout", meta = meta, scope = unit,
        applyDomain = "layout",
        get = function()
            local conf = GetConf(unit)
            return NormalizeBossLayoutMode(conf.bossLayoutMode, def.legacyInvert and conf.invertBossOrder)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { unit .. ".invertBossOrder" },
            set = function(v)
            local conf = GetConf(unit)
            conf.bossLayoutMode = NormalizeBossLayoutMode(v)
            if def.legacyInvert then conf.invertBossOrder = nil end
            M.RequestUnitDomains(unit, def.modeReason, { preview = true })
        end,
    }
end
-- The spacing slider of a stacked layout; the editor lists the same row (Specs/MSUF_Menu2_Specs_Health.lua) with no card position.
local function StackedSpacingRow(ctx, unit, def, width, place)
    return { "slider", "spacing", def.spacingDefault, { def.spacingLabel, -400, 0, 1, width }, place,
        meta = SettingMeta(ctx, def.id .. ".spacing", unit, "spacing"),
        scope = unit, unit = unit, domain = "layout", reason = def.spacingReason, roundStep = true }
end
UP.StackedLayouts, UP.StackedLayoutModeSpec, UP.BossLayoutOptions = STACKED_LAYOUTS, StackedLayoutModeSpec, BOSS_LAYOUT_OPTIONS
UP.StackedSpacingRow = StackedSpacingRow
-- The Boss target highlight rows: the style dropdown first, then the marker rows, and the multiple-only switch as the
-- second return. `sec` places the dropdowns on the page's section; the editor spec
-- (Specs/MSUF_Menu2_Specs_Health.lua) passes none.
local function BossTargetHighlightRows(ctx, unit, sec)
    local function Apply()
        M.RequestUnitDomains("boss", "MSUF2_BOSS_TARGET_HIGHLIGHT", { preview = true })
    end
    local styles = VT("OFF", "Off", "BORDER", "Border", "ARROW", "Arrow", "DOUBLE_ARROW", "Double arrow",
        "TRIPLE_ARROW", "Triple arrow", "DIAMOND", "Diamond", "CROSS", "Cross", "BORDER_ARROW", "Border and arrow")
    local anchors = VT("LEFT", "Left", "RIGHT", "Right", "TOP", "Top", "BOTTOM", "Bottom", "CENTER", "Center",
        "TOPLEFT", "Top left", "TOPRIGHT", "Top right", "BOTTOMLEFT", "Bottom left", "BOTTOMRIGHT", "Bottom right")
    local directions = VT("RIGHT", "Right", "LEFT", "Left", "UP", "Up", "DOWN", "Down")
    local layouts = VT("SINGLE", "Single marker", "BOTH_IN", "Both sides: > frame <", "BOTH_OUT", "Both sides: < frame >")
    local function Row(kind, label, key, default, x, y, arguments)
        local native = { label }
        for _, value in ipairs(arguments) do native[#native + 1] = value end
        native[#native + 1] = 270
        return { kind, key, default, native,
            kind == "slider" and { x, y, 270, "CENTER" } or nil,
            beforeBind = kind == "dropdown" and sec and function(widget) UnitSectionShared.PlaceDropdown(sec, widget, x, y, 270) end or nil,
            meta = SettingMeta(ctx, "boss_target_highlight." .. key, unit, key), scope = unit,
            domain = "bossHighlight", roundStep = kind == "slider",
            get = function() return kind == "slider" and ReadNumber(unit, key, default) or GetConf(unit)[key] or default end,
            write = { source = function() return GetConf(unit) end, after = Apply } --[[schema setter: UnitSections.17]] }
    end
    local rows = {
        Row("dropdown", "Marker anchor", "bossTargetIndicatorAnchor", "LEFT", 350, -42, { anchors }),
        Row("dropdown", "Arrow direction", "bossTargetIndicatorDirection", "RIGHT", 14, -112, { directions }),
        Row("slider", "Marker size", "bossTargetIndicatorSize", 24, 350, -112, { 8, 96, 1 }),
        Row("slider", "Marker X offset", "bossTargetIndicatorOffsetX", -28, 14, -188, { -500, 500, 1 }),
        Row("slider", "Marker Y offset", "bossTargetIndicatorOffsetY", 0, 350, -188, { -500, 500, 1 }),
        Row("dropdown", "Marker layout", "bossTargetIndicatorLayout", "SINGLE", 14, -264, { layouts }),
    }
    local styleMeta = SettingMeta(ctx, "boss_target_highlight.style", "general", "bossTargetHighlightStyle")
    table.insert(rows, 1, { "dropdown", "bossTargetHighlightStyle", nil, { "Highlight style", styles, 270 },
        beforeBind = sec and function(widget) UnitSectionShared.PlaceDropdown(sec, widget, 14, -42, 270) end or nil,
        meta = styleMeta, scope = unit, domain = "bossHighlight",
        get = function()
            local g = GetGeneral()
            local conf = GetConf(unit)
            local mode = conf.hlOverride == true and conf.bossTargetOutlineMode or nil
            if mode == nil then mode = g.bossTargetOutlineMode end
            if mode == 0 or (mode == nil and g.bossTargetHighlightEnabled == false) then return "OFF" end
            return MSUF.BossTargetIndicator.Style(g)
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
            companionWrites = { "general.bossTargetHighlightEnabled", "general.bossTargetOutlineMode", unit .. ".bossTargetOutlineMode" },
            set = function(v)
            local g = GetGeneral()
            g.bossTargetHighlightEnabled = v ~= "OFF"
            g.bossTargetOutlineMode = v ~= "OFF" and 1 or 0
            GetConf(unit).bossTargetOutlineMode = nil
            if v ~= "OFF" then g.bossTargetHighlightStyle = v end
            Apply()
        end })
    local multipleOnly = { "toggle", "bossTargetMultipleOnly", false, { "Only highlight with multiple boss frames", 14, -390, 500 },
        meta = SettingMeta(ctx, "boss_target_highlight.multiple_only", unit, "bossTargetMultipleOnly"),
        scope = unit, domain = "bossHighlight",
        get = function() return GetConf(unit).bossTargetMultipleOnly == true end,
        write = { source = function() return GetConf(unit) end, strictBoolean = true, after = Apply }, --[[schema setter: UnitSections.19]]
        tip = { "Only highlight with multiple boss frames",
            "Requires at least two existing boss units, not two bosses taking damage. Updates during combat. Previews remain visible." } }
    return rows, multipleOnly
end
UP.BossHighlightRows = BossTargetHighlightRows

return NormalizeHealthColorMode, GlobalHealthColorMode, HealthColorModeOptions
end
