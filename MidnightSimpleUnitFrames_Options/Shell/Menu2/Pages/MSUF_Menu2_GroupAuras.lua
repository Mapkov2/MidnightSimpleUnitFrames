local _, MSUF = ...
local M = MSUF.MSUF2
local CurrentScope = M.GroupPage.CurrentScope

-- The editor owns every Group Auras row (Model/MSUF_Menu2_Model_GroupAuras.lua). This descriptor keeps the page key, title
-- and cache version for navigation and search; its view names the selected scope, lane and tool.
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
M.RegisterEditorSource("gf_auras", { title = "MSUF Group Auras", version = 33,
    variantKey = GroupAuraWorkspaceView, viewStateKeys = GROUP_AURA_VIEW_STATE })
