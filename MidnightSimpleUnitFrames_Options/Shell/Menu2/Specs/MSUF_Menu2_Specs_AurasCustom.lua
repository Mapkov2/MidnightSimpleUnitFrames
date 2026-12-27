local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- Spec family: the custom aura containers of the unit editor (Custom 1-3 and, as container 4, Defensive Buffs and Dots on target).
-- Split from Specs/MSUF_Menu2_Specs_Auras.lua by job: that file holds the Buffs and Debuffs lanes, this one the container rows
-- (7.0: Pages/MSUF_Menu2_Auras_CustomWorkspace*.lua), declared through the same Specs.AuraRows.Aura. The value lists and the Setup
-- rows only these containers offer are kept here; the filter switch sets and REMINDERS_AVAILABLE stay in the model, which the
-- editor's filter check and the aura list tool read too. tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control.
local VTP, Flagged = M.ValueTextPairs, Specs.Flagged
local AuraRows = Specs.AuraRows
local Aura, LANES, AuraTooltipTip, COOLDOWN_FORMAT_TIP = AuraRows.Aura, AuraRows.LANES, AuraRows.AuraTooltipTip, AuraRows.COOLDOWN_FORMAT_TIP
local MaxDurationFormat, MAX_DURATION_TIP = AuraRows.MaxDurationFormat, AuraRows.MAX_DURATION_TIP
local function Model() return MSUF.MSUF_Auras3.MenuModel end
local function Token(value) return M.AuraCatalogToken(value) end
local function Meta(ctx, ...) return M.AuraControls.AuraControlMeta(ctx, ...) end

local CUSTOM_AURA_TYPES = VTP "BUFF=Buff|DEBUFF=Debuff"
local CUSTOM_DISPLAY_MODES = VTP "active=Only active auras|reminder=Fixed slots (reminder)"
local PANDEMIC_STYLE_VALUES = VTP "BORDER=Border|TINT=Tint|BORDER_TINT=Border + Tint"
local PANDEMIC_BLEND_VALUES = VTP "ADD=Additive|BLEND=Normal"

-- Player Defensives and Dots on target share one Setup layout: the same
-- switches and the portrait icon cap in the same places. A row is { label,
-- record key, y, width, apply reason, control path, tooltip title, tooltip
-- body, on }: an "on" switch reads as enabled until it is turned off, the others
-- only once set. The portrait icon cap is a slider across the full width.
local PORTRAIT_SETUP = {
    defensives = {
        title = "Defensive buffs setup", height = 390, resetReason = "AURAS3_PLAYER_DEFENSIVES_RESET",
        { "Enabled", "enabled", -48, 112, "AURAS3_PLAYER_DEFENSIVES_ENABLE", "custom-container.player-defensives.enabled",
            "Enable defensive buffs",
            "Core feature enabled by default for new profiles and once for existing profiles. It works as a normal defensive buff bar without an enabled "
                .. "portrait. Turn this off to disable both bar and portrait-position display." },
        { "Show buffs at portrait position", "portraitIcon", -86, 280, "AURAS3_PLAYER_DEFENSIVE_PORTRAIT", "custom-container.player-defensives.portrait-icon",
            "Show buffs at portrait position",
            "Optional presentation mode; the Defensive Buffs feature itself does not require a portrait. With an enabled portrait, the first icon occupies "
                .. "it. When the portrait is off, enable the position option below to keep the icons there; otherwise MSUF safely falls back to the normal "
                .. "defensive bar." },
        { "Max portrait icons", "portraitMaxIcons", -128, nil, "AURAS3_PLAYER_DEFENSIVE_PORTRAIT_MAX", "custom-container.player-defensives.portrait-max-icons",
            "Max portrait icons",
            "Limits the number of simultaneous defensive icons at the portrait from 1 to 8. Existing profiles remain at 1 until this value is changed." },
        { "Show cooldown text on portrait", "portraitCooldownText", -198, 280, "AURAS3_PLAYER_DEFENSIVE_PORTRAIT_COOLDOWN",
            "custom-container.player-defensives.portrait-cooldown-text",
            "Show cooldown text on portrait",
            "Shows the active defensive buff's remaining duration over its portrait icon. Blizzard updates the text natively.", true },
        { "Use portrait position while portrait is off", "portraitPositionWhenDisabled", -236, 326, "AURAS3_PLAYER_DEFENSIVE_PORTRAIT_POSITION",
            "custom-container.player-defensives.portrait-position-when-disabled",
            "Use portrait position while portrait is off",
            "Keeps the configured portrait size and position as an invisible anchor so the defensive icon can remain there while the portrait itself is "
                .. "disabled." },
        { "Auto-blacklist from player buffs", "autoBlacklistPlayerBuffs", -274, 280, "AURAS3_PLAYER_DEFENSIVE_AUTO_BLACKLIST",
            "custom-container.player-defensives.auto-blacklist",
            "Auto-blacklist from player buffs",
            "While the defensive bar or portrait icon is enabled, hides every enabled tracked defensive from the normal player Buffs lane. Disabled defensive "
                .. "entries remain visible there.", true },
    },
    dots = {
        title = "Dots on target setup", height = 410, resetReason = "AURAS3_TARGET_DOTS_RESET",
        { "Enabled", "enabled", -48, 112, "AURAS3_TARGET_DOTS_ENABLE", "custom-container.target-dots.enabled",
            "Enable tracked DoTs",
            "Tracks your selected harmful auras on this UnitFrame's unit. Boss frames use their own boss1 through boss5 unit token." },
        { "Show DoTs at portrait position", "portraitIcon", -86, 280, "AURAS3_TARGET_DOTS_PORTRAIT", "custom-container.target-dots.portrait-icon",
            "Show DoTs at portrait position",
            "Replaces the normal DoT lane with portrait-sized icons. The first icon exactly follows this frame's portrait width, height, and shape." },
        { "Max portrait icons", "portraitMaxIcons", -128, nil, "AURAS3_TARGET_DOTS_PORTRAIT_MAX", "custom-container.target-dots.portrait-max-icons",
            "Max portrait icons",
            "Limits simultaneous DoT icons at the portrait from 1 to 8. Additional icons grow outward using this DoT lane's configured Growth direction." },
        { "Show cooldown text on portrait", "portraitCooldownText", -198, 280, "AURAS3_TARGET_DOTS_PORTRAIT_COOLDOWN",
            "custom-container.target-dots.portrait-cooldown-text",
            "Show cooldown text on portrait",
            "Shows the tracked DoT's remaining duration over its portrait icon. Blizzard updates the duration natively.", true },
        { "Use portrait position while portrait is off", "portraitPositionWhenDisabled", -236, 326, "AURAS3_TARGET_DOTS_PORTRAIT_POSITION",
            "custom-container.target-dots.portrait-position-when-disabled",
            "Use portrait position while portrait is off",
            "Keeps the configured portrait size, position, and shape as an invisible anchor for tracked DoTs while the portrait itself is disabled." },
        { "Auto-blacklist from Debuffs", "autoBlacklistDebuffs", -274, 280, "AURAS3_TARGET_DOTS_AUTO_BLACKLIST",
            "custom-container.target-dots.auto-blacklist-debuffs",
            "Auto-blacklist from Debuffs",
            "Hides this scope's selected DoT Spell IDs from the same UnitFrame's normal Debuff container while Dots on target is enabled. Blizzard's "
                .. "blacklist is SpellID-based, so the same spell cast by another player is hidden there too.", true },
    },
}

-- Custom containers: Custom 1-3 and, as container 4, Defensive Buffs (player) and Dots on target (7.0:
-- Pages/MSUF_Menu2_Auras_CustomWorkspace*.lua). One control id serves every container of a unit; the part's view
-- names the container (custom<N>_<tool>). The record is the container's item, read through the aura view's lazy proxy
-- (M.UnitEditorAuraRows.Item); a write names the container in its write contract, as the page's rows do.
local function CP() return M.CustomAuraWorkspaceParts end
local CUSTOMS, PRESET, ALL = { 1, 2, 3 }, { 4 }, { 1, 2, 3, 4 }
local function Reminding(item) return not MSUF.Client.IsClassic and item.placed.reminderEnabled == true end
local W = M.Widgets
local function ClassicReminderReason()
    if not CP().REMINDERS_AVAILABLE then return M.Tr("Fixed slots are unavailable on Classic.") end
end
local function NeedReminder(item)
    return W.ReasonChain(ClassicReminderReason,
        W.SetValueReason("Display", "Fixed slots (reminder)", function() return Reminding(item) end))
end
local function NeedActive(item)
    return W.SetValueReason("Display", "Only active auras", function() return not Reminding(item) end)
end
-- build(ctx, unit, item, C, Apply, index) returns the row; Apply is the container's apply (7.0: C.Apply).
local function Custom(tool, suffix, indices, build)
    for _, index in ipairs(indices) do
        Aura("auras.custom-container." .. suffix .. "\031custom" .. index .. "_" .. tool, function(_, ctx, unit)
            local function Apply(reason, rebuild)
                M.AuraControls.ApplyUnit(ctx, unit, reason or "AURAS3_CUSTOM_CONTAINER", rebuild == true)
                if type(ctx._auraAppearancePreviewRefresh) == "function" then ctx._auraAppearancePreviewRefresh() end
            end
            return build(ctx, unit, M.UnitEditorAuraRows.Item(unit, index), { unit = unit, index = index }, Apply, index)
        end)
    end
end
-- The set of a row that names its container: { write = contract } (Schema.ResolvePath keys the path by container).
local function Contract(C, item, write)
    write.container, write.source = C, function() return item end
    return { write = write }
end
-- A strict boolean write of a container switch: it requests the apply `reason` (and a rebuild when asked).
local function Strict(C, item, Apply, reason, rebuild)
    local write = { strictBoolean = true, after = function() Apply(reason, rebuild) end }
    --[[schema setter: J5.CustomSetup.5, J5.CustomStyle.3, J5.CustomStyle.4, J5.CustomStyle.27, J5.CustomStyle.DurationEnabled]]
    return Contract(C, item, write)
end
local function CMeta(ctx, suffix, ...) return Meta(ctx, "custom-container." .. suffix, ...) end

-- Setup
Custom("setup", "setup.enabled", CUSTOMS, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Enabled", dependents = true, get = function() return item.enabled == true end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_CONTAINER_ENABLE"),
        meta = CMeta(ctx, "setup.enabled") }
end)
Custom("setup", "setup.name", CUSTOMS, function(ctx, _, item, C, Apply, index)
    -- The model stores the factory name in English; it is shown translated, and the shown text coming back keeps the saved name.
    local factory, shown = "Custom " .. index, M.Format("Custom %d", index)
    local write = { convert = function(value) return (value == "" or value == shown) and factory or value end,
        after = function() Apply("AURAS3_CUSTOM_CONTAINER_NAME") end } --[[schema setter: J5.CustomSetup.6]]
    return { kind = "textinput", label = "Container name", commitOnBlur = false,
        get = function()
            local name = item.name or factory
            return name == factory and shown or name
        end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "setup.name") }
end)
Custom("setup", "setup.aura-type", CUSTOMS, function(ctx, _, item, _, Apply)
    return { kind = "dropdown", label = "Aura type", values = CUSTOM_AURA_TYPES, dependents = true,
        get = function() return item.auraType == "DEBUFF" and "DEBUFF" or "BUFF" end,
        set = function(value)
            local nextType = value == "DEBUFF" and "DEBUFF" or "BUFF"
            local prevType = item.auraType == "DEBUFF" and "DEBUFF" or "BUFF"
            -- A duration ceiling configured for one aura type must not survive the switch (it compiles for every lane).
            if nextType ~= prevType and type(item.filters) == "table" then item.filters.maxDuration = nil end
            item.auraType = nextType
            Apply("AURAS3_CUSTOM_CONTAINER_TYPE", true)
            CP().Rebuild(ctx)
        end,
        meta = CMeta(ctx, "setup.aura-type") }
end)
Custom("setup", "reminder.enabled", CUSTOMS, function(ctx, _, item, C, Apply)
    local write = { accept = function() return CP().REMINDERS_AVAILABLE end, convert = function(value) return value == "reminder" end,
        after = function()
            Apply("AURAS3_CUSTOM_REMINDER", true)
            CP().Repaint(ctx)
        end } --[[schema setter: J5.CustomSetup.Display]]
    return { kind = "dropdown", label = "Display", values = CUSTOM_DISPLAY_MODES, enabled = function() return CP().REMINDERS_AVAILABLE end,
        disabledReason = ClassicReminderReason,
        get = function() return item.placed.reminderEnabled == true and "reminder" or "active" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "reminder.enabled") }
end)
-- Buff Reminder: how the fixed slots look and what a click does (they follow the Display dropdown above).
Custom("setup", "reminder.opacity", CUSTOMS, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return math.max(0.1, math.min(1, (tonumber(value) or 45) / 100)) end,
        after = function() Apply("AURAS3_CUSTOM_REMINDER_ALPHA", true) end } --[[schema setter: J5.CustomSetup.4]]
    return { kind = "slider", label = "Missing aura opacity (%)", min = 10, max = 100, step = 5,
        enabled = function() return Reminding(item) end, disabledReason = NeedReminder(item),
        get = function() return math.floor(((tonumber(item.placed.reminderAlpha) or 0.45) * 100) + 0.5) end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "reminder.opacity"),
        tip = { "Missing aura opacity", "How strongly the icon of a missing aura is drawn. Lower values keep the frame calm; the running aura always " ..
                "covers it completely either way." } }
end)
-- A switch of the placed record; "on" ones read as enabled until turned off.
local function PlacedSwitch(suffix, label, key, defaultOn, reason, tip)
    Custom("setup", suffix, CUSTOMS, function(ctx, _, item, C, Apply)
        local write = { strictBoolean = true, after = function() Apply(reason, true) end } --[[schema setter: J5.CustomSetup.3]]
        return { kind = "toggle", label = label, enabled = function() return Reminding(item) end, disabledReason = NeedReminder(item), tip = tip,
            get = function() return Flagged(item.placed, key, defaultOn) end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, suffix) }
    end)
end
PlacedSwitch("reminder.desaturate", "Grey out missing auras", "reminderDesaturate", true, "AURAS3_CUSTOM_REMINDER_DESATURATE",
    { "Grey out missing auras", "Draws a missing aura's icon without color so it reads at a glance. Turn this off to keep the spell's own colors " ..
            "and separate the two states by opacity or tint alone." })
Custom("setup", "reminder.color", CUSTOMS, function(ctx, _, item, _, Apply)
    return { kind = "color", label = "Missing aura tint",
        enabled = function() return Reminding(item) end, disabledReason = NeedReminder(item),
        get = function()
            local c = type(item.placed.reminderColor) == "table" and item.placed.reminderColor or nil
            return c and c[1] or 1, c and c[2] or 1, c and c[3] or 1
        end,
        set = function(r, g, b)
            item.placed.reminderColor = { r, g, b }
            Apply("AURAS3_CUSTOM_REMINDER_COLOR", true)
        end,
        meta = CMeta(ctx, "reminder.color") }
end)
PlacedSwitch("reminder.click-cast", "Click the icon to cast the spell", "reminderClickCast", true, "AURAS3_CUSTOM_REMINDER_CLICK_CAST",
    { "Click the icon to cast the spell", "Turns every reminder slot into a cast button: clicking it casts that slot's spell at this frame's unit, " ..
            "whether the aura is missing or already running, so re-applying a poison or flask works. The binding is written once outside combat and " ..
            "never changes afterwards, so this costs no timer, no event and no aura read. Only spells work; food, flasks and other items cannot be " ..
            "triggered this way." })
PlacedSwitch("reminder.only-castable", "Only show what I can apply myself", "reminderOnlyCastable", false, "AURAS3_CUSTOM_REMINDER_SELF_ONLY",
    { "Only show what I can apply myself", "Hides every whitelisted spell this character cannot cast, without leaving a gap. One whitelist can then " ..
            "serve all your characters: the Mage keeps Arcane Intellect, the Rogue keeps the poisons. Nothing reports which class owns a Spell ID, so " ..
            "a flask buff looks exactly like a foreign class ability here - protect those with a bound item, or with Always show on the row in the " ..
            "Whitelist. MSUF re-checks this only when your spellbook or talents actually change, never during combat." })

-- Defensive Buffs and Dots on target share one Setup layout (7.0: PORTRAIT_SETUP, BuildPortraitContainerSetup).
for _, def in ipairs({ { "defensives", "player-defensives", "auto-blacklist" }, { "dots", "target-dots", "auto-blacklist-debuffs" } }) do
    local kind, prefix = def[1], def[2]
    for _, role in ipairs({ "enabled", "portrait-icon", "portrait-max-icons", "portrait-cooldown-text", "portrait-position-when-disabled", def[3] }) do
        Custom("setup", prefix .. "." .. role, PRESET, function(ctx, _, item, C, Apply)
            local path, row = "custom-container." .. prefix .. "." .. role, nil
            for _, candidate in ipairs(PORTRAIT_SETUP[kind]) do if candidate[6] == path then row = candidate end end
            local key, reason, defaultOn = row[2], row[5], row[9] == true
            local r = { label = row[1], meta = Meta(ctx, path), tip = { row[7], row[8] } }
            if key == "portraitMaxIcons" then
                r.kind, r.min, r.max, r.step = "slider", 1, 8, 1
                r.get = function() return tonumber(item.portraitMaxIcons) or 1 end
                local write = { convert = function(value) return math.max(1, math.min(8, math.floor((tonumber(value) or 1) + 0.5))) end,
                    after = function() Apply(reason, true) end } --[[schema setter: J5.CustomSetup.1]]
                r.set = Contract(C, item, write)
            else
                r.kind = "toggle"
                r.get = function() return Flagged(item, key, defaultOn) end
                local write = { strictBoolean = true, after = function() Apply(reason, true) end } --[[schema setter: J5.CustomSetup.2]]
                r.set = Contract(C, item, write)
            end
            return r
        end)
    end
end

-- The Setup Reset button (7.0: CustomWorkspace.ResetButton): the container's factory record back, as one undo step. The page's
-- frame gate greys controls only, and this plain button stays enabled while the unit frame is off.
local RESET_REASONS = { player = "AURAS3_PLAYER_DEFENSIVES_RESET", default = "AURAS3_TARGET_DOTS_RESET" }
for _, index in ipairs(ALL) do
    Custom("setup", "custom" .. index .. ".setup.reset", { index }, function(ctx, unit, _, _, Apply)
        local reason = index < 4 and "AURAS3_CUSTOM_CONTAINER_RESET" or RESET_REASONS[unit] or RESET_REASONS.default
        return { kind = "button", label = "Reset", history = true, alwaysOn = true,
            meta = Meta(ctx, "custom-container.custom" .. index .. ".setup.reset", "action",
                { actionKey = "reset_aura_custom_container", actionFixedArgs = { scope = unit, index = index } }),
            action = function()
                Model().ResetCustomContainer(unit, index)
                Apply(reason, true)
                CP().Rebuild(ctx)
            end }
    end)
end

-- Filters
Custom("filters", "filters.hide-permanent", ALL, function(ctx, _, item, C, Apply, index)
    return { kind = "toggle", label = "Hide permanent", get = function() return item.filters.hidePermanent == true end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_HIDE_PERMANENT", true),
        meta = CMeta(ctx, "filters.hide-permanent"),
        tip = { "Hide permanent auras", index == 4 and "Always excludes auras without a duration."
            or "Always excludes auras without a duration. It remains active when token filters are disabled." } }
end)
Custom("filters", "filters.max-duration", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return M.AuraSettings.Round(math.min(180, math.max(0, tonumber(value) or 0))) end,
        after = function() Apply("AURAS3_CUSTOM_MAX_DURATION", true) end } --[[schema setter: J5.CustomStyle.1]]
    return { kind = "slider", label = "Maximum duration", min = 0, max = 180, step = 1, beforeBind = MaxDurationFormat, tip = MAX_DURATION_TIP,
        get = function() return math.min(180, math.max(0, tonumber(item.filters.maxDuration) or 0)) end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "filters.max-duration", nil, {}) }
end)
Custom("filters", "filters.enabled", CUSTOMS, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Enable filters", get = function() return item.filters.enabled ~= false end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_FILTER_ENABLE", true),
        meta = CMeta(ctx, "filters.enabled") }
end)
for _, key in ipairs({ "onlyMine", "onlyImportant", "raid", "raidInCombat", "includeNameplateOnly", "includeDispellable", "dispellableAny",
    "cancelable", "notCancelable", "externalDefensive", "bigDefensive", "crowdControl" }) do
    Custom("filters", "filters." .. Token(key), CUSTOMS, function(ctx, _, item, _, Apply)
        local spec
        for _, list in ipairs({ CP().FILTER_SPECS.helpful, CP().FILTER_SPECS.harmful }) do
            for _, candidate in ipairs(list) do if candidate[2] == key then spec = spec or candidate end end
        end
        return { kind = "toggle", label = spec[1], enabled = function() return item.filters.enabled ~= false end,
            disabledReason = W.TurnOnReason("Enable filters", function() return item.filters.enabled ~= false end),
            get = function()
                if key == "raid" and item.filters.exclusive == "raid" then return true end
                return item.filters[key] == true
            end,
            set = function(value)
                if key == "raid" and item.filters.exclusive == "raid" then item.filters.exclusive = "none" end
                item.filters[key] = value == true
                if value == true and spec[3] then for j = 1, #spec[3] do item.filters[spec[3][j]] = false end end
                Apply("AURAS3_CUSTOM_FILTER")
                if spec[3] then CP().QueueAurasPageRefresh(ctx, "custom-filter-conflict") end
            end,
            meta = CMeta(ctx, "filters." .. Token(key)) }
    end)
end

-- Layout
Custom("layout", "layout.anchor", ALL, function(ctx, _, item, C, Apply)
    local write = { fallback = "TOPRIGHT", after = function() Apply("AURAS3_CUSTOM_ANCHOR") end } --[[schema setter: J5.CustomStyle.5]]
    return { kind = "dropdown", label = "Anchor", values = Model().AuraAnchorValues(), get = function() return item.placed.anchor or "TOPRIGHT" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "layout.anchor") }
end)
Custom("layout", "layout.growth", ALL, function(ctx, _, item, C, Apply)
    local write = { fallback = "LEFTDOWN", after = function() Apply("AURAS3_CUSTOM_GROWTH", true) end } --[[schema setter: J5.CustomStyle.6]]
    return { kind = "dropdown", label = "Growth", values = Model().LaneGrowthValues(), get = function() return item.placed.growth or "LEFTDOWN" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "layout.growth") }
end)
-- label, saved key, range, default.
for _, spec in ipairs({ { "Max", "max", 0, 40, 8 }, { "Size", "size", 8, 128, 24 }, { "Per row", "perRow", 1, 20, 4 },
    { "Gap", "spacing", 0, 24, 2 }, { "Layer (0-30)", "layer", 0, 30, 9 }, { "Icon height (percent)", "iconHeightPercent", 25, 200, 100 } }) do
    local key, default = spec[2], spec[5]
    Custom("layout", "layout." .. Token(key), ALL, function(ctx, unit, item, C, Apply)
        local route
        if key == "layer" then
            route = { searchSettingKeys = {} }
            for customIndex = 1, 4 do route.searchSettingKeys[customIndex] = "auras3." .. unit .. ".custom" .. customIndex .. ".layer" end
        end
        local write = { convert = function(value)
                if key == "layer" then return math.floor(tonumber(value) or default) end
                return tonumber(value) or default
            end, after = function() Apply("AURAS3_CUSTOM_" .. key:upper()) end } --[[schema setter: J5.CustomStyle.LayoutFields]]
        local enabled, disabledReason
        if key == "perRow" then
            enabled, disabledReason = AuraRows.PerRowGate(function() return item.placed.growth end)
        elseif key == "iconHeightPercent" then
            enabled = function() return not Reminding(item) end
            disabledReason = NeedActive(item)
        end
        return { kind = "slider", label = spec[1], min = spec[3], max = spec[4], step = 1,
            enabled = enabled, disabledReason = disabledReason,
            get = function() return tonumber(key == "layer" and item.layer or item.placed[key]) or default end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "layout." .. Token(key), nil, route) }
    end)
end

-- Style > Appearance (the Style tool builds the appearance and the effect sections)
local function Anchors() return Model().AuraAnchorValues() end
local function Number(suffix, label, low, high, key, fallback, enabled, reason, tip, disabledReason)
    Custom("style", "appearance." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { numberDefault = fallback, after = function() Apply(reason or "AURAS3_CUSTOM_APPEARANCE_" .. key:upper()) end }
        --[[schema setter: J5.CustomStyle.7, J5.CustomStyle.12, J5.CustomStyle.15]]
        return { kind = "slider", label = label, min = low, max = high, step = 1, tip = tip,
            enabled = enabled and function() return enabled(item) end or nil,
            disabledReason = disabledReason and disabledReason(item) or nil,
            get = function() return tonumber(item.placed[key]) or fallback end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance." .. suffix) }
    end)
end
local function Choice(suffix, label, Values, key, fallback, reason, refresh, enabled, disabledReason)
    Custom("style", "appearance." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { fallback = fallback, after = function() Apply(reason, refresh) end }
        --[[schema setter: J5.CustomStyle.8, J5.CustomStyle.16, J5.CustomStyle.18, J5.CustomStyle.21, J5.CustomStyle.DurationChoice]]
        return { kind = "dropdown", label = label, values = Values(), enabled = enabled and function() return enabled(item) end or nil,
            disabledReason = disabledReason and disabledReason(item) or nil,
            get = function() return item.placed[key] or fallback end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance." .. suffix) }
    end)
end
local function Flag(suffix, label, key, default, reason, refresh, tip)
    Custom("style", "appearance." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { strictBoolean = true, after = function() Apply(reason, refresh) end }
        --[[schema setter: J5.CustomStyle.13, J5.CustomStyle.17, J5.CustomStyle.19, J5.CustomStyle.20, J5.CustomStyle.PandemicEnabled]]
        return { kind = "toggle", label = label, tip = tip,
            get = function() return Flagged(item.placed, key, default) end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance." .. suffix) }
    end)
end
Number("icon-zoom", "Icon zoom (%)", 100, 200, "iconZoom", 100)
Flag("tooltip", "Tooltip", "showTooltip", true, "AURAS3_CUSTOM_TOOLTIP", nil, AuraTooltipTip)
Custom("style", "appearance.opacity", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return (tonumber(value) or 100) / 100 end, after = function() Apply("AURAS3_CUSTOM_ALPHA") end }
    --[[schema setter: J5.CustomStyle.14]]
    -- A fixed AuraSlot must completely cover its persistent missing-aura icon.
    return { kind = "slider", label = "Opacity", min = 10, max = 100, step = 5,
        enabled = function() return C.index == 4 or not Reminding(item) end, disabledReason = NeedActive(item),
        get = function() return math.floor(((tonumber(item.placed.alpha) or 1) * 100) + 0.5) end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "appearance.opacity") }
end)
Number("style-padding", "Space around icons", 0, 16, "stylePadding", 0,
    function(item) return not Reminding(item) end, "AURAS3_CUSTOM_STYLE_PADDING", nil, NeedActive)
Choice("dispel-type-border", "Dispel-type Border", function() return CP().DEBUFF_TYPE_BORDER_MODE_VALUES end, "debuffTypeBorderMode", "OFF",
    "AURAS3_CUSTOM_DEBUFF_TYPE_BORDER")
-- Animate new icons is a Mainline switch whose record falls back to the shared setting (7.0: AurasPage.BindAuraAnimation).
Custom("style", "appearance.animate-new-icons", ALL, function(ctx, unit, item, _, Apply, index)
    local setting = "auras3.customContainers.perUnit." .. unit .. ".items." .. index .. ".placed.animateNewIcons"
    return { kind = "toggle", label = "Animate new icons",
        get = function()
            local placed = item.placed
            if placed.animateNewIcons ~= nil then return placed.animateNewIcons == true end
            return (unit == "player" and index == 4 and placed.animateAppearance == true) or Model().ReadSharedBool("animateNewIcons", false)
        end,
        set = function(value)
            item.placed.animateNewIcons = value == true
            Apply("AURAS3_CUSTOM_AURA_ANIMATION", true)
        end,
        meta = CMeta(ctx, "appearance.animate-new-icons", nil, { settingKey = setting, setting = setting }) }
end)
-- Stack count
Flag("stack-count", "Stack count", "showStacks", true, "AURAS3_CUSTOM_STACKS", true)
local function StacksOn(item) return item.placed.showStacks ~= false end
local function StacksReason(item) return W.TurnOnReason("Stack count", function() return StacksOn(item) end) end
Number("stacksize", "Stack text size", 6, 40, "stackSize", 14, StacksOn, nil, nil, StacksReason)
Choice("stack-anchor", "Stack anchor", Anchors, "stackAnchor", "BOTTOMRIGHT", "AURAS3_CUSTOM_STACK_ANCHOR", nil, StacksOn, StacksReason)
Number("stackx", "Stack X", -40, 40, "stackX", 0, StacksOn, nil, nil, StacksReason)
Number("stacky", "Stack Y", -40, 40, "stackY", 0, StacksOn, nil, nil, StacksReason)
-- Cooldown text
local function CooldownOn(item) return item.placed.showCooldown ~= false end
local function CooldownReason(item) return W.TurnOnReason("Cooldown text", function() return CooldownOn(item) end) end
Flag("cooldown-text", "Cooldown text", "showCooldown", true, "AURAS3_CUSTOM_COOLDOWN", true)
Flag("cooldown-swipe", "Cooldown swipe", "showCooldownSwipe", true, "AURAS3_CUSTOM_SWIPE", true)
Number("cooldownsize", "Cooldown text size", 6, 40, "cooldownSize", 14, CooldownOn, nil, nil, CooldownReason)
Choice("cooldown-anchor", "Cooldown anchor", Anchors, "cooldownAnchor", "CENTER", "AURAS3_CUSTOM_COOLDOWN_ANCHOR", nil, CooldownOn, CooldownReason)
Number("cooldowndecimalseconds", "Show decimals below (seconds)", 0, 30, "cooldownDecimalSeconds", 3, CooldownOn, nil, COOLDOWN_FORMAT_TIP, CooldownReason)
Number("cooldownx", "Cooldown X", -40, 40, "cooldownX", 0, CooldownOn, nil, nil, CooldownReason)
Number("cooldowny", "Cooldown Y", -40, 40, "cooldownY", 0, CooldownOn, nil, nil, CooldownReason)
Custom("style", "appearance.swipe-direction", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return value == "REVERSE" end, after = function() Apply("AURAS3_CUSTOM_SWIPE_DIRECTION") end }
    --[[schema setter: J5.CustomStyle.22]]
    return { kind = "dropdown", label = "Swipe direction", values = CP().COOLDOWN_SWIPE_DIRECTION_VALUES,
        enabled = function() return item.placed.showCooldownSwipe ~= false end,
        disabledReason = W.TurnOnReason("Cooldown swipe", function() return item.placed.showCooldownSwipe ~= false end),
        get = function() return item.placed.cooldownSwipeReverse == true and "REVERSE" or "NORMAL" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "appearance.swipe-direction") }
end)
-- Duration bar: the fixed reminder slots draw none.
local function BarOn(item) return item.placed.showDurationBar == true and not Reminding(item) end
local function BarReason(item)
    return W.ReasonChain(NeedActive(item), W.TurnOnReason("Duration bar", function() return item.placed.showDurationBar == true end))
end
Custom("style", "appearance.duration-bar", ALL, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Duration bar", dependents = true,
        enabled = function() return not Reminding(item) end, disabledReason = NeedActive(item),
        get = function() return item.placed.showDurationBar == true end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_DURATION_BAR"),
        meta = CMeta(ctx, "appearance.duration-bar") }
end)
Number("durationbarheight", "Bar height", 1, 16, "durationBarHeight", 2, BarOn, nil, nil, BarReason)
Choice("duration-display", "Bar display", function() return CP().DURATION_BAR_DISPLAY_VALUES end, "durationBarDisplay", "BAR_ONLY",
    "AURAS3_CUSTOM_DURATION_DISPLAY", nil, BarOn, BarReason)
Choice("duration-position", "Bar position", function() return CP().DURATION_BAR_POSITION_VALUES end, "durationBarPosition", "BOTTOM",
    "AURAS3_CUSTOM_DURATION_POSITION", nil, BarOn, BarReason)
Choice("duration-direction", "Bar fill", function() return CP().DURATION_BAR_DIRECTION_VALUES end, "durationBarDirection", "REMAINING",
    "AURAS3_CUSTOM_DURATION_DIRECTION", nil, BarOn, BarReason)
-- Pandemic Warning & Style (Dots on target; the backend must publish a Pandemic applier).
local function PandemicOn(item) return item.placed.pandemicEnabled == true end
local function PandemicReason(item) return W.TurnOnReason("Show Pandemic State", function() return PandemicOn(item) end) end
Flag("pandemic.enabled", "Show Pandemic State", "pandemicEnabled", false, "AURAS3_TARGET_DOT_PANDEMIC", true,
    { "12.1 Pandemic state", "Disabled by default. On 12.1.0 Blizzard's native implementation enables a per-frame OnUpdate for each visible aura button " ..
            "as soon as that aura has a calculated pandemic window; this can begin before the warning becomes visible. 12.1.5 and WoW Forever use a " ..
            "native timer instead." })
Choice("pandemic.style", "Style", function() return PANDEMIC_STYLE_VALUES end, "pandemicStyle", "BORDER",
    "AURAS3_TARGET_DOT_PANDEMIC_STYLE", true, PandemicOn, PandemicReason)
Custom("style", "appearance.pandemic.blend", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return value == "BLEND" and "BLEND" or "ADD" end,
        after = function() Apply("AURAS3_TARGET_DOT_PANDEMIC_BLEND", true) end } --[[schema setter: J5.CustomStyle.9]]
    return { kind = "dropdown", label = "Blend", values = PANDEMIC_BLEND_VALUES, enabled = function() return PandemicOn(item) end,
        disabledReason = PandemicReason(item),
        get = function() return item.placed.pandemicBlend or "ADD" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "appearance.pandemic.blend") }
end)
Custom("style", "appearance.pandemic.color", ALL, function(ctx, _, item, _, Apply)
    return { kind = "color", label = "Color",
        enabled = function() return PandemicOn(item) end, disabledReason = PandemicReason(item),
        get = function()
            local color = item.placed.pandemicColor or { 1, 0.24, 0.08 }
            return color[1] or 1, color[2] or 0.24, color[3] or 0.08
        end,
        set = function(r, g, b)
            item.placed.pandemicColor = { r, g, b }
            Apply("AURAS3_TARGET_DOT_PANDEMIC_COLOR", true)
        end,
        meta = CMeta(ctx, "appearance.pandemic.color") }
end)
Number("pandemicthickness", "Thickness", 1, 12, "pandemicThickness", 2, PandemicOn, nil, nil, PandemicReason)
Number("pandemicpadding", "Space around", -8, 16, "pandemicPadding", 1, PandemicOn, nil, nil, PandemicReason)
for _, def in ipairs({ { "border-opacity", "Border opacity (%)", "pandemicBorderAlpha", 1, 100, "AURAS3_TARGET_DOT_PANDEMIC_BORDER_ALPHA" },
    { "tint-opacity", "Tint opacity (%)", "pandemicTintAlpha", 0.22, 22, "AURAS3_TARGET_DOT_PANDEMIC_TINT_ALPHA" } }) do
    local suffix, label, key, default, percent, reason = def[1], def[2], def[3], def[4], def[5], def[6]
    Custom("style", "appearance.pandemic." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { convert = function(value) return (tonumber(value) or percent) / 100 end, after = function() Apply(reason, true) end }
        --[[schema setter: J5.CustomStyle.10, J5.CustomStyle.11]]
        return { kind = "slider", label = label, min = 5, max = 100, step = 5, enabled = function() return PandemicOn(item) end,
            disabledReason = PandemicReason(item),
            get = function() return math.floor(((tonumber(item.placed[key]) or default) * 100) + 0.5) end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance.pandemic." .. suffix) }
    end)
end

-- Style > Full-Frame Effect
Custom("style", "effect.type", ALL, function(ctx, _, item, C, Apply)
    local write = { fallback = "none", after = function() Apply("AURAS3_CUSTOM_EFFECT") end } --[[schema setter: J5.CustomStyle.23]]
    return { kind = "dropdown", label = "Effect", values = CP().CUSTOM_FRAME_EFFECTS, get = function() return item.frame.type or "none" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "effect.type") }
end)
Custom("style", "effect.color", ALL, function(ctx, _, item, _, Apply)
    return { kind = "color", label = "Full-frame effect color", colorLabel = "Full-frame effect color",
        get = function()
            local c = item.frame.color
            return c[1] or 0.69, c[2] or 0.50, c[3] or 0.88
        end,
        set = function(r, g, b)
            local a = item.frame.color[4] or 0.8
            item.frame.color = { r, g, b, a }
            Apply("AURAS3_CUSTOM_EFFECT_COLOR")
        end,
        meta = CMeta(ctx, "effect.color") }
end)
Custom("style", "effect.opacity", ALL, function(ctx, _, item, _, Apply)
    return { kind = "slider", label = "Opacity", min = 5, max = 100, step = 5,
        get = function() return math.floor(((item.frame.color[4] or 0.8) * 100) + 0.5) end,
        set = function(value)
            item.frame.color[4] = (tonumber(value) or 80) / 100
            item.frame.tintAlpha = item.frame.color[4]
            Apply("AURAS3_CUSTOM_EFFECT_ALPHA")
        end,
        meta = CMeta(ctx, "effect.opacity") }
end)
Custom("style", "effect.layer", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return math.floor(tonumber(value) or 0) end,
        after = function() Apply("AURAS3_CUSTOM_EFFECT_LAYER") end } --[[schema setter: J5.CustomStyle.24]]
    return { kind = "slider", label = "Effect layer (0-30)", min = 0, max = 30, step = 1, get = function() return tonumber(item.frame.layer) or 0 end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "effect.layer") }
end)
-- suffix, label, range, default, apply reason.
local EFFECT_NUMBERS = {
    { "thickness", "Thickness", 1, 16, 2, "AURAS3_CUSTOM_EFFECT_THICKNESS" },
    { "priority", "Priority", 1, 10, 5, "AURAS3_CUSTOM_EFFECT_PRIORITY" },
}
for _, def in ipairs(EFFECT_NUMBERS) do
    local suffix, label, low, high, default, reason = def[1], def[2], def[3], def[4], def[5], def[6]
    Custom("style", "effect." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { numberDefault = default, after = function() Apply(reason) end } --[[schema setter: J5.CustomStyle.25, J5.CustomStyle.26]]
        return { kind = "slider", label = label, min = low, max = high, step = 1, get = function() return tonumber(item.frame[suffix]) or default end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "effect." .. suffix) }
    end)
end
Custom("style", "effect.only-during-pandemic-window", ALL, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Only during Pandemic window", get = function() return item.frame.onlyInPandemicWindow == true end,
        set = Strict(C, item, Apply, "AURAS3_TARGET_DOT_EFFECT_PANDEMIC_ONLY", true),
        meta = CMeta(ctx, "effect.only-during-pandemic-window"),
        tip = { "Pandemic-only Full-Frame effect", "Shows this effect only while a tracked DoT is in its native Pandemic window. Multiple DoTs in " ..
                "Pandemic can intensify the same effect. On 12.1.0 Blizzard runs an OnUpdate on each visible aura button while its Pandemic timing is " ..
                "available; 12.1.5 and WoW Forever use a native timer instead." } }
end)

-- Behavior > Ordering (the sort lane follows the container's aura type; Dots on target are always harmful)
for _, index in ipairs(ALL) do
    local ordering = "custom-container.custom" .. index .. ".ordering"
    local function Visible(unit)
        if index < 4 then return ordering end
        return unit == "player" and "custom-container.defensive-buffs.ordering" or "custom-container.dots-on-target.ordering"
    end
    for _, sortLane in ipairs(LANES) do
        Custom("behavior", "custom" .. index .. ".ordering." .. sortLane .. "-sort-method", { index }, function(ctx, unit, item, _, Apply)
            local P = CP()
            local priority = not (unit == "player" and index == 4)
            return { kind = "dropdown", label = "Sort by", values = P.AuraSortMethodValues(sortLane, priority),
                enabled = function() return not Reminding(item) end, disabledReason = NeedActive(item),
                get = function() return P.NormalizeAuraSortMethodForLane(sortLane, item.placed.sortMethod, priority) end,
                set = function(value)
                    if priority and value == "CUSTOM_PRIORITY" and Model().EnableCustomContainerSpellPriority then
                        Model().EnableCustomContainerSpellPriority(unit, index)
                    else
                        item.placed.sortMethod = value or "DEFAULT"
                    end
                    Apply("AURAS3_CUSTOM_SORT_METHOD", priority)
                end,
                meta = M.AuraControls.AuraControlMetaAtVisiblePath(ctx, ordering .. "." .. sortLane .. "-sort-method",
                    Visible(unit) .. "." .. sortLane .. "-sort-method"),
                tip = { "Aura sorting", priority
                    and "Custom Priority packs active tracked auras into the configured order. Inactive entries leave no gap; drag the spell rows in " ..
                            "Setup to change their priority."
                    or "Only relevant sorting methods are shown for buffs and debuffs." } }
        end)
    end
    Custom("behavior", "custom" .. index .. ".ordering.sort-direction", { index }, function(ctx, unit, item, C, Apply)
        local P = CP()
        local priority = not (unit == "player" and index == 4)
        local write = { convert = function(value) return value == "REVERSE" end, after = function() Apply("AURAS3_CUSTOM_SORT_DIRECTION") end }
        --[[schema setter: J5.CustomStyle.28]]
        local function NotCustomPriority()
            local sortLane = (unit ~= "player" and index == 4 or item.auraType == "DEBUFF") and "debuff" or "buff"
            return not priority or P.NormalizeAuraSortMethodForLane(sortLane, item.placed.sortMethod, priority) ~= "CUSTOM_PRIORITY"
        end
        return { kind = "dropdown", label = "Order", values = P.AURA_SORT_DIRECTION_VALUES,
            enabled = function() return not Reminding(item) and NotCustomPriority() end,
            disabledReason = W.ReasonChain(NeedActive(item), W.SetValueReason("Sort by", "Not Custom Priority", NotCustomPriority)),
            get = function() return item.placed.sortReverse == true and "REVERSE" or "NORMAL" end,
            set = Contract(C, item, write),
            meta = M.AuraControls.AuraControlMetaAtVisiblePath(ctx, ordering .. ".sort-direction", Visible(unit) .. ".sort-direction"),
            tip = { "Aura sort order", "Reversed flips the complete priority order." } }
    end)
end

-- Whitelist > Weapon enchants (the player's reminder slots; 7.0: BuildCustomWhitelistEnchants)
local function Tracked(item) return (item.reminderEnchantMainHand == true and 1 or 0) + (item.reminderEnchantOffHand == true and 1 or 0) end
for _, def in ipairs({ { "enchant-main-hand", "Track the Main Hand enchant", "reminderEnchantMainHand",
        "Adds a reminder slot for the temporary enchant on your main hand - a weapon oil, a stone or a weapon-applied poison. Unlike an aura this state " ..
                "is plainly readable, so the icon lights up while the enchant runs and dims when it is gone, in every kind of content." },
    { "enchant-off-hand", "Track the Off Hand enchant", "reminderEnchantOffHand",
        "Same slot for your off hand. Both hands share the consumable set below, which is what you normally want." } }) do
    local suffix, label, key, body = def[1], def[2], def[3], def[4]
    Custom("whitelist", "reminder." .. suffix, CUSTOMS, function(ctx, _, item, C, Apply)
        return { kind = "toggle", label = label, enabled = function() return Reminding(item) end,
            disabledReason = NeedReminder(item), tip = { label, body },
            get = function() return item[key] == true end,
            set = Contract(C, item, { strictBoolean = true, after = function()
                Apply("AURAS3_CUSTOM_REMINDER_ENCHANT", true)
                CP().Repaint(ctx)
            end }),
            meta = CMeta(ctx, "reminder." .. suffix) }
    end)
end
Custom("whitelist", "reminder.enchant-duration", CUSTOMS, function(ctx, _, item, C, Apply)
    return { kind = "slider", label = "Enchant duration (minutes)", min = 5, max = 240, step = 5,
        enabled = function() return Reminding(item) and Tracked(item) > 0 end,
        disabledReason = W.ReasonChain(NeedReminder(item),
            W.TurnOnReason("Track the Main Hand enchant", function() return Tracked(item) > 0 end)),
        tip = { "Weapon enchant duration", "Sets the swipe's full duration because Blizzard exposes only the remaining time. Oils normally use 60 " ..
                "minutes. Change this for stones or poisons with a different duration." },
        get = function() return tonumber(item.reminderEnchantDurationMinutes) or 60 end,
        set = Contract(C, item, { numberDefault = 60, after = function() Apply("AURAS3_CUSTOM_REMINDER_ENCHANT_DURATION", true) end }),
        meta = CMeta(ctx, "reminder.enchant-duration") }
end)

-- The Dots and Defensives list tools: their add buttons open the aura list tool on the container's list (the whitelist
-- button of Custom 1-3 does the same, Specs/MSUF_Menu2_Specs_Tools.lua).
local LIST_TOOLS = { { "dots", "custom4.dots.add" }, { "dots", "custom4.dots.custom-id.add" },
    { "defensives", "custom4.defensives.custom-id.add" } }
for _, def in ipairs(LIST_TOOLS) do
    Specs.AddRow(("auras.custom-container.%s\031custom4_%s"):format(def[2], def[1]), function()
        return { kind = "tool", open = function(ui, setting) return M.AuraLists.OpenSetting(ui, setting) or false end }
    end)
end
