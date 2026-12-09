-- The Priority Frames appearance sample: the live runtime unit surface the group editor shows for the priority scope.
local _, MSUF = ...
local M = MSUF.MSUF2
local Appearance = M.GroupFrameAppearance

function Appearance.ShowSample(ui)
    local gf = MSUF.GF
    if not ui.prioritySample then
        local host = CreateFrame("Frame", nil, ui.groupHost)
        host:SetAllPoints(ui.groupHost)
        local function Scope() return gf.GetPriorityBaseKind() or "party" end
        local surface = M.PreviewHelpers.NewRuntimeUnitSurface(host, Scope)
        function host:Refresh()
            if not self:IsVisible() then return end
            surface.root:Group(Scope()).priorityAppearance = true
            return surface:Refresh()
        end
        host:HookScript("OnShow", function()
            host:RegisterEvent("GROUP_ROSTER_UPDATE")
            host:RegisterEvent("PLAYER_ENTERING_WORLD")
            host:Refresh()
        end)
        host:HookScript("OnHide", function() host:UnregisterAllEvents() end)
        host:SetScript("OnEvent", function() host:Refresh() end)
        host:Hide()
        ui.prioritySample = host
    end
    if ui.prioritySample:IsShown() then return ui.prioritySample:Refresh() end
    ui.prioritySample:Show()
end
