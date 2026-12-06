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
local GF_AURA_WORKSPACE_TOOLS = {
    { value = "layout", text = "Layout" },
    { value = "behavior", text = "Ordering" },
    { value = "filters", text = "Filters" },
    { value = "blacklist", text = "Blacklist" },
    { value = "style", text = "Style" },
}
local HAS_AURA_BARS = MSUF.Client.IsRetail == true
if HAS_AURA_BARS then GF_AURA_WORKSPACE_TOOLS[#GF_AURA_WORKSPACE_TOOLS + 1] = { value = "bars", text = "Bars" } end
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
local function SetAuraWorkspaceTool(scope, lane, tool)
    AuraToolScopeState(scope)[lane] = AuraWorkspaceToolAllowed(lane, tool) and tool or "layout"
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
local function SetAuraWorkspaceLane(scope, lane)
    M.gfAuraLaneSelection = M.gfAuraLaneSelection or {}
    M.gfAuraLaneSelection[scope] = (lane == "debuff" and "debuff") or (lane == "externals" and "externals") or "buff"
end
--- Only the aura area varies with scope, lane and tool. The scope header,
--- preview and spell indicators keep their existing native trees.
local function RebuildGroupAuraPage(ctx)
    M.RebuildPageKeepingScroll((ctx and ctx.key) or M.activeKey or "gf_auras")
end
function GP.OpenAuraBarWorkspace(ctx, lane)
    local scope = CurrentScope()
    SetAuraWorkspaceLane(scope, lane)
    SetAuraWorkspaceTool(scope, lane, "bars")
    RebuildGroupAuraPage(ctx)
end
local GROUP_AURA_VIEWS = {}
local GROUP_AURA_VIEW_STATE = { gfScope = true, gfAuraLaneSelection = true, gfAuraToolSelection = true }
local function GroupAuraWorkspaceView()
    local scope = tostring(CurrentScope())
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

M.RegisterEditorSource("gf_auras", { title = "MSUF Group Auras", version = 33,
    variantKey = GroupAuraWorkspaceView, viewStateKeys = GROUP_AURA_VIEW_STATE })
