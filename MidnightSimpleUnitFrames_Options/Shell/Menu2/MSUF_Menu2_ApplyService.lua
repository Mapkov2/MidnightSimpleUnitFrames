local _, MSUF = ...
local M = MSUF.MSUF2
local Apply = MSUF.ApplyService
M.ApplyService = Apply
local function ApplyUIBridge(name, ...)
    if name == "RefreshUnitPreview" then return MSUF.UFPreview.RequestRefresh(...) end
    local follower = M[name]
    if follower then return follower(...) end
end
-- Attached only while the menu window is shown (M.AttachRuntimeUI).
function M.AttachApplyUI(attached)
    Apply.AttachUI(attached and ApplyUIBridge or nil)
end
MSUF.ExportPublic("MSUF_Menu2_ApplyService", Apply)
