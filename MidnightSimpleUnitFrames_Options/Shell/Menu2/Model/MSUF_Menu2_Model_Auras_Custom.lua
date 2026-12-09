local _, MSUF = ...
local M = MSUF.MSUF2

-- Menu2 Auras: the custom aura container model the unit editor's container rows (Specs/MSUF_Menu2_Specs_AurasCustom.lua) and
-- the aura list tool read: the filter switch sets (the editor's filter check reads them too) and the record's field defaults.
local AuraCatalogToken = M.AuraControls.AuraCatalogToken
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
-- Reminder is the container's operating mode, not a styling detail: it turns
-- a compacting list into one fixed slot per whitelisted entry. It belongs
-- next to Aura type, where the other structural decision already lives.
local REMINDERS_AVAILABLE = not MSUF.Client.IsClassic
Parts.REMINDERS_AVAILABLE = REMINDERS_AVAILABLE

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

-- The filter switches of a harmful and of a helpful container: Specs_AurasCustom lists them and EditorFilterAvailable (below) checks them.
Parts.FILTER_SPECS = { harmful = harmfulFilters, helpful = helpfulFilters }

function Parts.EditorFilterAvailable(key, auraType)
    local function Contains(rows)
        for _, spec in ipairs(rows) do if AuraCatalogToken(spec[2]) == key then return true end end
        return false
    end
    if Contains(auraType == "DEBUFF" and harmfulFilters or helpfulFilters) then return true end
    return not Contains(auraType == "DEBUFF" and helpfulFilters or harmfulFilters)
end

function M.CustomAuraWorkspaceParts.EnsureItemFields(item)
    item.filters = type(item.filters) == "table" and item.filters or {}
    item.placed = type(item.placed) == "table" and item.placed or {}
    item.frame = type(item.frame) == "table" and item.frame or { type = "none", color = { 0.69, 0.50, 0.88, 0.8 }, priority = 5, thickness = 2, layer = 0,
        strata = "AUTO" }
    if type(item.frame.color) ~= "table" then item.frame.color = { 0.69, 0.50, 0.88, 0.8 } end
end
