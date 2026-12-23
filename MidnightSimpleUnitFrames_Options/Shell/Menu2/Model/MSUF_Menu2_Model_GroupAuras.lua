-- Group auras model: the lane gates, the write targets of the aura rows and the aura bar
-- adapter the editor rows share.
local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local Schema = M.ControlSchema
local GP = M.GroupPage or {}

local RefreshGFPreview = GP.RefreshGFPreview
local AuraGroup = GP.AuraGroup
local AurasRoot, QueueGroupApply = GP.AurasRoot, GP.QueueGF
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
-- aura bar rows (Specs/MSUF_Menu2_Specs_AuraBars.lua) read and write through the same adapter, for the scope it is built for;
-- changed is what the caller repaints after a write (the page its own context).
function GP.AuraBarAdapter(scope, lane, changed)
    local A = MSUF.AuraConfig
    local previewFrame = lane == "debuff" and { _msufGFIsPreviewFrame = true, MSUFUnitKey = "player" }
    local base = "auras." .. lane .. "."
    local function CanEdit() return not CombatLocked() end
    local function EnsureLane() return AuraGroup(scope, lane) end
    local function Refresh()
        if QueueGroupApply then QueueGroupApply(scope, "auras") end
        RefreshAuraPreviews(scope)
        if changed then changed() end
    end
    local function Apply()
        AurasRoot(scope, true)
        Refresh()
    end
    return {
        scope = "groups", path = "group-workspace.lane." .. AuraCatalogToken(lane),
        shown = function() return LaneBackendEnabled(scope, lane) end,
        followsBuff = previewFrame and function()
            local buffs = AuraGroup(scope, "buff")
            if not (buffs.showAuraBars and A.ReadAuraBarStyle(buffs.auraBarStyle, "combineDebuffs")) then return false end
            previewFrame._msufGFKind = scope
            previewFrame.MSUFSpec = MSUF.GF.GetCompiledSpec(scope)
            local cfg = MSUF.MSUF_Auras3.ResolveAuraPreviewConfig(previewFrame, "player")
            return A.CombinedAuraBarLanes(cfg and cfg.lanes) ~= nil
        end,
        get = function(key)
            local group = AuraGroup(scope, lane)
            if key == "showAuraBars" then return group.showAuraBars == true end
            if key == "auraBarFill" then return A.NormalizeAuraBarFill(group.auraBarFill) end
            return group.auraBarStyle
        end,
        -- Applying a bar color also selects the custom renderer. Cancel must
        -- repaint without activating it again or saving explicit defaults.
        colorState = function()
            return {
                captureState = function()
                    return { style = EnsureLane().auraBarStyle, renderer = AurasRoot(scope).renderer }
                end,
                restoreState = function(state)
                    EnsureLane().auraBarStyle = state.style
                    AurasRoot(scope).renderer = state.renderer
                    Refresh()
                end,
            }
        end,
        write = function(key)
            return {
                source = EnsureLane, accept = CanEdit, after = Apply,
                convert = key == "showAuraBars" and function(value)
                    if value == true then return true end
                    local current = EnsureLane()
                    if current.showDurationBar == true and current.durationBarDisplay == "BAR_ONLY" then return false end
                end or nil,
                resolve = function() return "gf_" .. scope .. "." .. base .. key end,
            }
        end,
        contract = function(key, field)
            local searchKey = base .. key
            if key == "auraBarStyle" then searchKey = searchKey .. "." .. field end
            return { setting = Schema.GroupKeys(base .. key), searchSettingKeys = GroupAuraSettingKeys(scope, "." .. searchKey) }
        end,
    }
end

-- The Group Auras editor page's view (the variantKey and viewStateKeys of its descriptor in Shell/Menu2/MSUF_Menu2_EditorRoutes.lua):
-- the selected scope, lane and tool, each combination a cached view of its own.
local HAS_AURA_BARS = MSUF.Client.IsRetail == true
-- PTR 6 permits exact SpellID candidate filters for every non-secret aura.
-- Helpful auras on friendly group units were already eligible; NeverSecret
-- harmful auras such as Sated/Exhaustion are now eligible there as well.
local GF_AURA_BLACKLIST_AVAILABLE = true
local GF_AURA_WORKSPACE_TOOL_OK = {
    layout = true, behavior = true, filters = true, blacklist = GF_AURA_BLACKLIST_AVAILABLE, style = true, bars = HAS_AURA_BARS,
}
local GF_AURA_EXTERNAL_TOOL_OK = { layout = true, behavior = true, style = true }
local function AuraWorkspaceToolAllowed(lane, tool)
    local allowed = lane == "externals" and GF_AURA_EXTERNAL_TOOL_OK or GF_AURA_WORKSPACE_TOOL_OK
    return allowed[tool] == true
end
-- The per-scope tool selection record, created on first use.
local function AuraToolScopeState(scope)
    M.gfAuraToolSelection = M.gfAuraToolSelection or {}
    local scopeState = M.gfAuraToolSelection[scope]
    if type(scopeState) ~= "table" then
        scopeState = {}
        M.gfAuraToolSelection[scope] = scopeState
    end
    return scopeState
end
local function CurrentAuraWorkspaceTool(scope, lane)
    local scopeState = AuraToolScopeState(scope)
    local tool = scopeState[lane]
    if not AuraWorkspaceToolAllowed(lane, tool) then
        tool = tool == "blacklist" and "filters" or "layout"
        if not AuraWorkspaceToolAllowed(lane, tool) then tool = "layout" end
        scopeState[lane] = tool
    end
    return tool
end
local function CurrentAuraWorkspaceLane(scope)
    M.gfAuraLaneSelection = M.gfAuraLaneSelection or {}
    local lane = M.gfAuraLaneSelection[scope]
    if lane ~= "buff" and lane ~= "debuff" and lane ~= "externals" then
        lane = "buff"
        M.gfAuraLaneSelection[scope] = lane
    end
    return lane
end
local GROUP_AURA_VIEWS = {}
local GROUP_AURA_VIEW_STATE = { gfScope = true, gfAuraLaneSelection = true, gfAuraToolSelection = true }
local function GroupAuraWorkspaceView()
    local scope = tostring(GP.CurrentScope())
    local lane = CurrentAuraWorkspaceLane(scope)
    local tool = CurrentAuraWorkspaceTool(scope, lane)
    local id = scope .. ":" .. lane
    local byLane = GROUP_AURA_VIEWS[id]
    if not byLane then
        byLane = {}
        GROUP_AURA_VIEWS[id] = byLane
    end
    local view = byLane[tool]
    if not view then
        view = id .. ":" .. tool
        byLane[tool] = view
    end
    return view
end
GP.AuraWorkspaceView = GroupAuraWorkspaceView
GP.AURA_WORKSPACE_VIEW_STATE = GROUP_AURA_VIEW_STATE
