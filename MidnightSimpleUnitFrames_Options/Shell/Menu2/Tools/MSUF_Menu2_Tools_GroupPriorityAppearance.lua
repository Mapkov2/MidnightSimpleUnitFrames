-- The Priority Frames appearance sample: the live runtime unit surface the group editor shows for the priority scope.
local _, MSUF = ...
local M = MSUF.MSUF2
local Appearance = M.GroupFrameAppearance

function Appearance.ShowSample(ui)
    local gf = MSUF.GF
    if not ui.prioritySample then
        local host = CreateFrame("Frame", nil, ui.groupHost, M.Theme.Template())
        host:SetAllPoints(ui.groupHost)
        host:SetClipsChildren(true)
        M.PreviewHelpers.ApplyPreviewChrome(host, "canvas", M.Theme)
        local zoom = {}
        M.PreviewHelpers.InstallZoomPan(zoom, { themeButton = true })
        zoom.Configure({ T = M.Theme, TR = M.Tr })
        host._msuf2SmartEditor = true
        M.PreviewHelpers.BuildZoomBar(host, host, {
            T = M.Theme, Tr = M.Tr, themeReadout = true, CreateZoomButton = zoom.CreateButton,
            StepZoom = zoom.Step, SetZoom = zoom.SetZoom,
        })
        local function Scope() return gf.GetPriorityBaseKind() or "party" end
        local surface = M.PreviewHelpers.NewRuntimeUnitSurface(host, Scope)
        surface.fit = false
        function host:Refresh()
            if not self:IsVisible() then return end
            local scene = surface.root:Group(Scope())
            if surface.scene and surface.scene ~= scene then surface.scene:SetChoice() end
            scene.priorityAppearance = true
            scene:SetChoice(nil, nil, self._msuf2ChoiceProfile)
            local member = surface:Refresh()
            if not member then return end
            self._mockAutoScale = math.min(2.5, math.max(1, self:GetWidth() - 32) / math.max(1, member:GetWidth()),
                math.max(1, self:GetHeight() - 116) / math.max(1, member:GetHeight()))
            self._mockScale = self._manualZoom or self._mockAutoScale
            scene:SetScale(self._mockScale)
            zoom.UpdateControls(self)
            return member
        end
        host:HookScript("OnSizeChanged", function() host:Refresh() end)
        host:HookScript("OnShow", function()
            host:RegisterEvent("GROUP_ROSTER_UPDATE")
            host:RegisterEvent("PLAYER_ENTERING_WORLD")
            host:Refresh()
        end)
        host:HookScript("OnHide", function()
            if surface.scene then surface.scene:SetChoice() end
            host:UnregisterAllEvents()
        end)
        host:SetScript("OnEvent", function() host:Refresh() end)
        host:Hide()
        ui.prioritySample = host
    end
    if ui.prioritySample:IsShown() then return ui.prioritySample:Refresh() end
    ui.prioritySample:Show()
end
