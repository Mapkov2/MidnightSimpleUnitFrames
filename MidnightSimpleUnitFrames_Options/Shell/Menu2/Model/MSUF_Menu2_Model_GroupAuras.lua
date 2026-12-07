-- Group auras model: the lane gates, the write targets of the aura rows, the layout fallbacks and the aura bar
-- adapter the editor rows share.
local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Schema = M.ControlSchema
local GP = M.GroupPage or {}

local RefreshGFPreview = GP.RefreshGFPreview
local CurrentScope, AuraGroup = GP.CurrentScope, GP.AuraGroup
local AurasRoot, QueueGroupApply = GP.AurasRoot, GP.QueueGF
local function QueueGF(scope, mode)
    AurasRoot(scope, true)
    if QueueGroupApply then QueueGroupApply(scope, mode) end
end
local AuraCatalogToken = M.AuraCatalogToken
local function NativeAuraKey(groupKey)
    if groupKey == "buff" then return "buffs" end
    if groupKey == "externals" then return "externals" end
    return "debuffs"
end
local GroupAuraSettingKeys = M.GroupAuraSettingKeys
local function AllGroupAuraSettingKeys(suffix)
    suffix = tostring(suffix or "")
    return { "gf_party" .. suffix, "gf_raid" .. suffix, "gf_mythicraid" .. suffix }
end
local function LaneBackendEnabled(scope, groupKey)
    local root = AurasRoot and AurasRoot(scope)
    local group = AuraGroup(scope, groupKey)
    if not root then return group.enabled ~= false end
    return root.enabled ~= false and group.enabled ~= false
end
GP.AuraLaneEnabled = LaneBackendEnabled
-- These controls keep their live preview/release setters. The shared binder
-- owns their typed declarations, native input, history and combat refusal.
local function AuraWriteTargets(meta)
    local setting, paths = Schema.FromMeta(meta), {}
    local keys = type(setting) == "string" and { setting } or (setting and (setting.keys or setting.recordPaths)) or {}
    for _, path in ipairs(keys) do
        local suffix = path:match("^gf_[^.]+(%.auras%..+)$")
        if suffix then
            for _, key in ipairs(AllGroupAuraSettingKeys(suffix)) do paths[#paths + 1] = key end
            local lane = suffix:match("^%.auras%.([^.]+)%.enabled$")
            if lane == "buff" or lane == "debuff" or lane == "externals" then
                for _, field in ipairs({ ".auras.enabled", ".auras.blizzardTypes." .. NativeAuraKey(lane) }) do
                    for _, key in ipairs(AllGroupAuraSettingKeys(field)) do paths[#paths + 1] = key end
                end
            end
        else paths[#paths + 1] = path end
    end
    local targets = Schema.Record(paths)
    if type(setting) == "table" then
        for _, pattern in ipairs(setting.patterns or {}) do targets.patterns[#targets.patterns + 1] = pattern end
    end
    return targets
end
GP.AuraWriteTargets = AuraWriteTargets

-- Fixed, read-only UI layout fallbacks; saved aura values keep their own owner.
local AURA_LAYOUT_DEFAULTS = {
    buff = { anchor = "BOTTOMRIGHT", growth = "LEFTUP", size = 22, perRow = 4, max = 6, spacing = 1, layer = 5 },
    externals = { anchor = "CENTER", growth = "RIGHTDOWN", size = 28, perRow = 3, max = 2, spacing = 1, layer = 7 },
    debuff = { anchor = "TOPLEFT", growth = "RIGHTDOWN", size = 20, perRow = 3, max = 6, spacing = 1, layer = 6 },
}
GP.AURA_LAYOUT_DEFAULTS = AURA_LAYOUT_DEFAULTS
local function CombatLocked()
    if type(M.IsConfigCombatLocked) == "function" then return M.IsConfigCombatLocked() == true end
    return InCombatLockdown and InCombatLockdown() or false
end
local function RefreshAuraPreviews(scope)
    if CombatLocked() then return false end
    RefreshGFPreview(scope, { auraOnly = true })
    return true
end
-- What the bar workspace needs of a group lane: its read, its writer, its gate and its storage contract. The group editor's
-- aura bar rows (Specs/MSUF_Menu2_Specs_AuraBars.lua) read and write through the same adapter; changed is what the caller
-- repaints after a write (the page its own context).
function GP.AuraBarAdapter(scope, lane, changed)
    local A = MSUF.AuraConfig
    local previewFrame = lane == "debuff" and { _msufGFIsPreviewFrame = true, MSUFUnitKey = "player" }
    local base = "auras." .. lane .. "."
    local function CanEdit() return not CombatLocked() end
    local function EnsureLane() return AuraGroup(CurrentScope(), lane) end
    local function Refresh()
        local active = CurrentScope()
        QueueGF(active, "auras")
        RefreshAuraPreviews(active)
        if changed then changed() end
    end
    return {
        scope = "groups", path = "group-workspace.lane." .. AuraCatalogToken(lane),
        shown = function() return LaneBackendEnabled(CurrentScope(), lane) end,
        followsBuff = previewFrame and function()
            local active = CurrentScope()
            local buffs = AuraGroup(active, "buff")
            if not (buffs.showAuraBars and A.ReadAuraBarStyle(buffs.auraBarStyle, "combineDebuffs")) then return false end
            previewFrame._msufGFKind = active
            previewFrame.MSUFSpec = MSUF.GF.GetCompiledSpec(active)
            local cfg = MSUF.MSUF_Auras3.ResolveAuraPreviewConfig(previewFrame, "player")
            return A.CombinedAuraBarLanes(cfg and cfg.lanes) ~= nil
        end,
        get = function(key)
            local group = AuraGroup(CurrentScope(), lane)
            if key == "showAuraBars" then return group.showAuraBars == true end
            if key == "auraBarFill" then return A.NormalizeAuraBarFill(group.auraBarFill) end
            return group.auraBarStyle
        end,
        write = function(key)
            return {
                source = EnsureLane, accept = CanEdit, after = Refresh,
                resolve = function() return "gf_" .. CurrentScope() .. "." .. base .. key end,
            }
        end,
        contract = function(key, field)
            local searchKey = base .. key
            if key == "auraBarStyle" then searchKey = searchKey .. "." .. field end
            return { setting = Schema.GroupKeys(base .. key), searchSettingKeys = GroupAuraSettingKeys(scope, "." .. searchKey) }
        end,
    }
end
