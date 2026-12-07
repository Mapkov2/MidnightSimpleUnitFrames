-- Group order editor; shared scope and history remain in the foundation.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GroupPageParts
local GroupPage = M.GroupPage
local Conf = Parts.Conf
local QueueGF = Parts.QueueGF

local GROWTH_TILE_VALUES = {
    { value = "DOWN", text = "Down", dx = 0, dy = -1, arrow = "v" },
    { value = "UP", text = "Up", dx = 0, dy = 1, arrow = "^" },
    { value = "RIGHT", text = "Right", dx = 1, dy = 0, arrow = ">" },
    { value = "LEFT", text = "Left", dx = -1, dy = 0, arrow = "<" },
}
local ROLE_SORT_DEFS = {
    { key = "TANK", label = "Tank", r = 0.30, g = 0.55, b = 0.85 },
    { key = "HEALER", label = "Healer", r = 0.20, g = 0.72, b = 0.35 },
    { key = "DAMAGER", label = "DPS", r = 0.82, g = 0.30, b = 0.30 },
}
local ROLE_SORT_BY_KEY = {}
for i = 1, #ROLE_SORT_DEFS do
    ROLE_SORT_BY_KEY[ROLE_SORT_DEFS[i].key] = i
end
local function NormalizeRoleOrder(value)
    if type(value) ~= "string" then return nil end
    local parts, seen = {}, {}
    for token in value:gmatch("[^,]+") do
        token = token:match("^%s*(.-)%s*$"):upper()
        if token == "MELEE" or token == "RANGED" then token = "DAMAGER" end
        if not ROLE_SORT_BY_KEY[token] or seen[token] then return nil end
        seen[token], parts[#parts + 1] = true, token
    end
    if #parts ~= #ROLE_SORT_DEFS then return nil end
    return table.concat(parts, ",")
end
local function RoleOrder(scope) return NormalizeRoleOrder(Conf(scope).roleOrder) or "TANK,HEALER,DAMAGER" end
local function SetRoleOrder(scope, value)
    value = NormalizeRoleOrder(value)
    if not value then return false end
    Conf(scope).roleOrder = value
    QueueGF(scope, "rebuild")
    return true
end
-- The editor's slot rows write the order in one undo step, as the drag of the role rows does (SaveOrder).
local function WriteRoleOrder(scope, value)
    return M.RunWithHistory("Role Priority Order", "group:roleOrder:" .. tostring(scope), function() return SetRoleOrder(scope, value) end)
end

-- What the editor's rows of the same three lists read and write (Specs/MSUF_Menu2_Specs_GroupLayout.lua).
GroupPage.GROWTH_TILE_VALUES = GROWTH_TILE_VALUES
GroupPage.ROLE_SORT_DEFS, GroupPage.RoleOrder, GroupPage.WriteRoleOrder = ROLE_SORT_DEFS, RoleOrder, WriteRoleOrder
