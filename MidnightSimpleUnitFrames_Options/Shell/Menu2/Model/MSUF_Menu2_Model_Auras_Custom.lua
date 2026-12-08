local _, MSUF = ...
local M = MSUF.MSUF2

-- Menu2 Auras: the custom aura container model the unit editor's container rows (Specs/MSUF_Menu2_Specs_Auras.lua) and
-- the aura list tool read: the container types and display modes, the filter switch sets, the Setup rows of Defensive
-- Buffs and Dots on target, and the record's field defaults.
local VTP, AuraCatalogToken = M.ValueTextPairs, M.AuraControls.AuraCatalogToken
local Settings, Controls = M.AuraSettings, M.AuraControls
local Parts = {
    AURA_SORT_DIRECTION_VALUES = Settings.AURA_SORT_DIRECTION_VALUES, AuraSortMethodValues = Settings.AuraSortMethodValues,
    NormalizeAuraSortMethodForLane = Settings.NormalizeAuraSortMethodForLane,
    COOLDOWN_SWIPE_DIRECTION_VALUES = Settings.COOLDOWN_SWIPE_DIRECTION_VALUES, CUSTOM_FRAME_EFFECTS = Settings.CUSTOM_FRAME_EFFECTS,
    DEBUFF_TYPE_BORDER_MODE_VALUES = Settings.DEBUFF_TYPE_BORDER_MODE_VALUES,
    DURATION_BAR_DIRECTION_VALUES = Settings.DURATION_BAR_DIRECTION_VALUES, DURATION_BAR_DISPLAY_VALUES = Settings.DURATION_BAR_DISPLAY_VALUES,
    DURATION_BAR_POSITION_VALUES = Settings.DURATION_BAR_POSITION_VALUES,
    QueueAurasPageRefresh = Controls.QueueAurasPageRefresh, Rebuild = Controls.Rebuild, Repaint = Controls.Repaint,
}
M.CustomAuraWorkspaceParts = Parts
local CUSTOM_AURA_TYPES = VTP "BUFF=Buff|DEBUFF=Debuff"
-- Reminder is the container's operating mode, not a styling detail: it turns
-- a compacting list into one fixed slot per whitelisted entry. It belongs
-- next to Aura type, where the other structural decision already lives.
local REMINDERS_AVAILABLE = not MSUF.Client.IsClassic
local CUSTOM_DISPLAY_MODES = VTP "active=Only active auras|reminder=Fixed slots (reminder)"
Parts.CUSTOM_AURA_TYPES, Parts.REMINDERS_AVAILABLE, Parts.CUSTOM_DISPLAY_MODES = CUSTOM_AURA_TYPES, REMINDERS_AVAILABLE, CUSTOM_DISPLAY_MODES

local harmfulFilters = {
    { "Only mine", "onlyMine" }, { "Raid", "raid" }, { "Raid combat", "raidInCombat" }, { "Nameplate-only", "includeNameplateOnly" },
    { "Removable by group", "includeDispellable" }, { "Any removable type", "dispellableAny" },
    { "Important", "onlyImportant" }, { "Crowd control", "crowdControl" },
}
local helpfulFilters = {
    { "Only mine", "onlyMine" }, { "Important", "onlyImportant" }, { "Raid", "raid" }, { "Raid combat", "raidInCombat" }, { "Nameplate-only",
        "includeNameplateOnly" },
    { "Removable by group", "includeDispellable" }, { "Any removable type", "dispellableAny" },
    { "Cancelable", "cancelable", { "notCancelable" } }, { "Not cancelable", "notCancelable", { "cancelable" } },
    { "External defensive", "externalDefensive" }, { "Big defensive", "bigDefensive" },
}

-- The filter switches of a harmful and of a helpful container (the unit editor's spec rows, Specs/MSUF_Menu2_Specs_Auras.lua).
Parts.FILTER_SPECS = { harmful = harmfulFilters, helpful = helpfulFilters }

function Parts.EditorFilterAvailable(key, auraType)
    local function Contains(rows)
        for _, spec in ipairs(rows) do if AuraCatalogToken(spec[2]) == key then return true end end
        return false
    end
    if Contains(auraType == "DEBUFF" and harmfulFilters or helpfulFilters) then return true end
    return not Contains(auraType == "DEBUFF" and helpfulFilters or harmfulFilters)
end

-- Player Defensives and Dots on target share one Setup layout: the same
-- switches and the portrait icon cap in the same places. A row is { label,
-- record key, y, width, apply reason, control path, tooltip title, tooltip
-- body, on }: an "on" switch reads as enabled until it is turned off, the others
-- only once set. The portrait icon cap is a slider across the full width.
local PORTRAIT_SETUP = {
    defensives = {
        title = "Defensive Buffs Setup", height = 390, resetReason = "AURAS3_PLAYER_DEFENSIVES_RESET",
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
        title = "Dots on target Setup", height = 410, resetReason = "AURAS3_TARGET_DOTS_RESET",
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

-- The Setup rows of Defensive Buffs and Dots on target (the unit editor's spec rows, Specs/MSUF_Menu2_Specs_Auras.lua).
Parts.PORTRAIT_SETUP = PORTRAIT_SETUP

function M.CustomAuraWorkspaceParts.EnsureItemFields(item)
    item.filters = type(item.filters) == "table" and item.filters or {}
    item.placed = type(item.placed) == "table" and item.placed or {}
    item.frame = type(item.frame) == "table" and item.frame or { type = "none", color = { 0.69, 0.50, 0.88, 0.8 }, priority = 5, thickness = 2, layer = 0,
        strata = "AUTO" }
    if type(item.frame.color) ~= "table" then item.frame.color = { 0.69, 0.50, 0.88, 0.8 } end
end
