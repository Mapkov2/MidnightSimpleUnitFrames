-- Auras: Layout responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AurasParts
if not Parts then return end
local ApplyUnit = Parts.ApplyUnit
local AuraCatalogToken = Parts.AuraCatalogToken
local Model = Parts.Model
local UnitLaneShown = Parts.UnitLaneShown

-- What the unit editor's aura bar rows (Specs/MSUF_Menu2_Specs_AuraBars.lua) need of a lane: its read, its writer
-- and its storage contract.
local function UnitBarAdapter(ctx, unit, kind)
    local controls = M.AuraControls
    local lane = MSUF.MSUF_Auras3.LaneKeySchema.LANE_SPECS[kind]
    local fields = { showAuraBars = lane.showAuraBarsKey, auraBarFill = lane.auraBarFillKey, auraBarStyle = lane.auraBarStyleKey }
    local function Refresh()
        ApplyUnit(ctx, unit, "AURAS3_BAR_PRESENTATION", true)
    end
    return {
        scope = "auras", path = "unit-workspace.lane." .. AuraCatalogToken(kind),
        shown = function() return UnitLaneShown(unit, kind) end,
        followsBuff = kind == "debuff" and function()
            local cfg = MSUF.MSUF_Auras3.ResolveUnitFrameConfig(unit)
            return MSUF.AuraConfig.CombinedAuraBarLanes(cfg and cfg.lanes) ~= nil
        end,
        get = function(key)
            if key == "showAuraBars" then return Model.ReadLaneAuraBars(unit, kind) end
            if key == "auraBarFill" then return Model.ReadLaneAuraBarFill(unit, kind) end
            return Model.ReadLaneAuraBarStyle(unit, kind)
        end,
        write = function(key, setting)
            local path = setting.keys[1]
            return {
                call = Model.WriteValue, context = unit, boolean = key == "showAuraBars",
                convert = key == "auraBarFill" and MSUF.AuraConfig.NormalizeAuraBarFill or nil,
                resolve = function() return path end, after = Refresh,
            }
        end,
        contract = function(key, field)
            local route = { setting = controls.UnitLayoutSetting(unit, { fields[key] }) }
            if key == "auraBarStyle" then
                route.searchSettingKeys = { "auras3." .. unit .. "." .. kind .. ".auraBarStyle." .. field }
            end
            return route
        end,
    }
end
Parts.UnitBarAdapter = UnitBarAdapter

-- Native classification filters per lane: label, filter key, tooltip and the
-- keys an enabled filter clears. Read-only; the unit editor's filter rows (Specs/MSUF_Menu2_Specs_Auras.lua) iterate them.
local UNIT_AURA_FILTER_SPECS = {
    buff = {
        { "Only mine", "onlyMine", "Only auras applied by the player." },
        { "Important", "onlyImportant", "Only auras Blizzard flags as important." },
        { "Applicable by me", "raid", "Helpful auras your character can apply (Blizzard RAID token)." },
        { "Raid combat", "raidInCombat", "Blizzard's in-combat raid Buff filter." },
        { "Also include nameplate-only", "includeNameplateOnly",
            "Broadens the selected filter to also admit Buffs Blizzard marks nameplate-only; it is not a standalone only-filter." },
        { "Dispellable / stealable by group", "includeDispellable", "Helpful enemy auras someone in your group can dispel, purge, or steal." },
        { "Any dispel / steal type", "dispellableAny", "Helpful enemy auras with any dispel type, even when your group cannot remove them." },
        { "External defensive", "externalDefensive", "External defensive Buffs." },
        { "Big defensive", "bigDefensive", "MSUF's curated major-defensive Spell-ID list on friendly frames; Blizzard's safe native classification is used "
            .. "where exact identity filtering is restricted." },
        { "Cancelable", "cancelable", "Only cancelable Buffs.", { "notCancelable" } },
        { "Not cancelable", "notCancelable", "Only non-cancelable Buffs.", { "cancelable" } },
    },
    debuff = {
        { "Only mine", "onlyMine", "Only Debuffs applied by the player.", { "nonPlayer" } },
        { "Important", "onlyImportant", "Only Debuffs Blizzard flags as important." },
        { "Dispellable by me", "raid", "Harmful auras your character can dispel (Blizzard RAID token)." },
        { "Raid combat", "raidInCombat", "Blizzard's in-combat raid Debuff filter." },
        { "Also include nameplate-only", "includeNameplateOnly",
            "Broadens the selected filter to also admit Debuffs Blizzard marks nameplate-only; it is not a standalone only-filter." },
        { "Dispellable by group", "includeDispellable", "Debuffs someone in your group can dispel." },
        { "Any dispel type", "dispellableAny", "Debuffs with a dispel type, even when your group cannot remove them." },
        { "Crowd control", "crowdControl", "Crowd-control Debuffs." },
        { "Non-player auras", "nonPlayer", "Only Debuffs not caused by any player or player pet.", { "onlyMine" } },
    },
}

Parts.UNIT_AURA_FILTER_SPECS = UNIT_AURA_FILTER_SPECS
