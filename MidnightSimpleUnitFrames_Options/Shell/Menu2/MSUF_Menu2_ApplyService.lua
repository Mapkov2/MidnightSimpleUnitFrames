local _, MSUF = ...
local M = MSUF.MSUF2
local Apply = MSUF.ApplyService
M.ApplyService = Apply
Apply.AttachUI(function(name, ...)
    if name == "RefreshUnitPreview" then
        return MSUF.Require("MSUF_UFPreview_RequestRefresh", "Shell/Menu2/MSUF_Menu2_ApplyService.lua")(...)
    end
    local follower = M[name]
    if follower then return follower(...) end
end)
MSUF.ExportPublic("MSUF_Menu2_ApplyService", Apply)
