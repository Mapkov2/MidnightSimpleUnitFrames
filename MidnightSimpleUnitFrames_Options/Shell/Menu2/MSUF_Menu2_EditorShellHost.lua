local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local panels = M.EditorShellPanels
local modules = {}
local host = {
    M = M, W = W, Tr = M.TranslateText, ElementList = panels.List, NativeInspector = panels.Inspector,
    Suite = { PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_Menu2_EditorShellHost.lua") },
    EditorTopBar = {}, EditorRegistry = {},
}
function host.EditorRegistry.Register(id, spec)
    assert(type(id) == "string" and spec.scopes and #spec.scopes > 0, "missing editor module or scopes")
    local mod = { id = id, spec = spec, adapter = {}, registry = {} }
    modules[id] = mod
    function mod.registry.Scopes() return spec.scopes end
    return mod.registry
end
function host.EditorRegistry.Module(id) return assert(modules[id], "unknown editor " .. tostring(id)) end
function host.EditorRegistry.Scope(mod) return mod.scope end
function host.HasScope(mod, scope)
    for _, value in ipairs(mod.spec.scopes) do if value == scope then return true end end
    return false
end

function host.EditorPreviewUnits(frame)
    if not (frame and GetPhysicalScreenSize and UIParent) then return 420 end
    local physical, logical, scale = GetPhysicalScreenSize(), UIParent:GetWidth(), frame:GetEffectiveScale()
    if type(physical) ~= "number" or type(logical) ~= "number" or type(scale) ~= "number"
        or physical <= 0 or logical <= 0 or scale <= 0 then return 420 end
    return math.ceil(420 * logical * UIParent:GetEffectiveScale() / (physical * scale))
end

local function ActionCaption(action)
    return action.localizedLabel and action.label or M.TranslateText(action.label)
end
local function PaintHeaderButton(button, action)
    button.action = action
    button:SetShown(action ~= nil)
    if action then
        M.Theme.SetTranslatedText(button._msuf2Label, ActionCaption(action))
        M.Theme.FitButtonWidth(button, action.minWidth or 120)
        local enabled = action.enabled ~= false and (type(action.enabled) ~= "function" or action.enabled())
        W.SetControlEnabled(button, enabled == true)
        if action.tip and not button._msuf2HeaderTipSet then
            button._msuf2HeaderTipSet = true
            button:HookScript("OnHide", M.HideOwnedTooltip)
            M.AddTooltip(button, function(self) return self.action and self.action.tip and self.action.tip[1] end,
                function(self) return self.action and self.action.tip and self.action.tip[2] end,
                { hook = true, enabled = function(self) return self.action and self.action.tip ~= nil end })
        end
    end
end
local function HeaderAction(ui)
    if ui.headerAction and ui.mod.adapter.HeaderAction then
        PaintHeaderButton(ui.headerAction, ui.mod.adapter.HeaderAction(ui.scope, ui))
    end
    if ui.headerSecondaryAction and ui.mod.adapter.HeaderSecondaryAction then
        PaintHeaderButton(ui.headerSecondaryAction, ui.mod.adapter.HeaderSecondaryAction(ui.scope, ui))
        if ui.headerSecondaryAction:IsShown() then
            ui.headerSecondaryAction:ClearAllPoints()
            if ui.headerAction and ui.headerAction:IsShown() then
                ui.headerSecondaryAction:SetPoint("RIGHT", ui.headerAction, "LEFT", -M.Theme.spacing.sm, 0)
            else
                ui.headerSecondaryAction:SetPoint("TOPRIGHT", ui.head, "TOPRIGHT", -M.Theme.spacing.md, -M.Theme.spacing.lg)
            end
        end
    end
    local left = ui.headerSecondaryAction and ui.headerSecondaryAction:IsShown() and ui.headerSecondaryAction or ui.headerAction
    if left and left:IsShown() then
        ui.layoutButton:ClearAllPoints()
        ui.layoutButton:SetPoint("RIGHT", left, "LEFT", -M.Theme.spacing.sm, 0)
    else
        ui.layoutButton:ClearAllPoints()
        ui.layoutButton:SetPoint("TOPRIGHT", ui.head, "TOPRIGHT", -M.Theme.spacing.md, -M.Theme.spacing.lg)
    end
end
local function ClickHeaderAction(button)
    if button.action and button:IsEnabled() then button.action.click(button) end
end

function host.EditorTopBar.Header(ctx, builder, mod, opts)
    local ui = opts.ui
    local width = builder.width or ctx.width or 720
    local actionWidth, actionRole = 0, "success"
    if mod.adapter.HeaderAction then
        for _, scope in ipairs(mod.spec.scopes) do
            local action = mod.adapter.HeaderAction(scope, ui)
            if action then
                actionWidth = math.max(actionWidth, M.Theme.MeasureTabWidth(ActionCaption(action), 120))
                if action.role then actionRole = action.role end
            end
        end
    end
    local secondaryWidth, secondaryRole = 0, "reset"
    if mod.adapter.HeaderSecondaryAction then
        for _, scope in ipairs(mod.spec.scopes) do
            local action = mod.adapter.HeaderSecondaryAction(scope, ui)
            if action then
                secondaryWidth = math.max(secondaryWidth, M.Theme.MeasureTabWidth(ActionCaption(action), action.minWidth or 90))
                if action.role then secondaryRole = action.role end
            end
        end
    end
    local rightWidth = M.EditorShell.LayoutWidth() + actionWidth + secondaryWidth + 3 * M.Theme.spacing.sm + 8
    local values = mod.adapter.HeaderTabs and mod.adapter.HeaderTabs(ui) or mod.adapter.ScopeTabs(ui)
    local subtitle = mod.adapter.HeaderSubtitle and mod.adapter.HeaderSubtitle(ui) or nil
    local head
    if subtitle and #values <= 1 then
        head = builder:Section(opts.title or "Settings", 54)
        if head.title then head.title:Hide() end
        local T = M.Theme
        local heading = T.Font(head, "GameFontNormalLarge", M.TranslateText(opts.title or "Settings"), T.colors.title, "section")
        heading:SetPoint("TOPLEFT", head, "TOPLEFT", 14, -8)
        heading:SetJustifyH("LEFT")
        local sub = T.Font(head, "GameFontHighlightSmall", M.TranslateText(subtitle), T.colors.muted, "body")
        sub:SetPoint("TOPLEFT", head, "TOPLEFT", 14, -30)
        sub:SetJustifyH("LEFT")
        ui.headerTitle, ui.headerSubtitle = heading, sub
        ui.selector = { values = values, buttons = {}, Refresh = function() end }
    else
        local selector = { values = values, width = width, maxRight = width - rightWidth - 28, label = "",
            labelWidth = 0, startX = 12, gap = 4, getValue = opts.get, setValue = opts.set, compactWhenWrapped = true }
        local metrics = W.MeasureScopeOverrideBar(values, selector)
        head = builder:Section(opts.title or "Settings", math.max(54, math.abs(metrics.bottomY) + 10))
        if head.title then head.title:Hide() end
        -- Changing editor tabs is navigation and must never checkpoint a profile.
        ui.selector = W.ScopeOverrideBar(ctx, head, selector)
        for i, entry in ipairs(values) do
            M.EditorShell.BindTab(ui.selector, i, function(value)
                if entry.page then M.SelectPage(entry.page) else M.NavigateMenu(ui.SetScope, ui, value) end
            end)
        end
    end
    ui.head = head
    ui.layoutButton = M.EditorShell.EditorLayoutButton(head, ui)
    if ui.headerSubtitle then ui.headerSubtitle:SetWidth(math.max(80, width - rightWidth - 30)) end
    if mod.adapter.HeaderAction then
        local action = W.RoleButton(head, "", actionRole, actionWidth, 24)
        action._msuf2SkipHistoryCheckpoint = true
        action:SetScript("OnClick", ClickHeaderAction)
        -- Level with the head's tabs: both are one height and centred on the same line.
        action:SetPoint("TOPRIGHT", head, "TOPRIGHT", -M.Theme.spacing.md, -M.Theme.spacing.lg)
        ui.headerAction = action
    end
    if mod.adapter.HeaderSecondaryAction then
        local secondary = W.RoleButton(head, "", secondaryRole, secondaryWidth, 24)
        secondary._msuf2SkipHistoryCheckpoint = true
        secondary:SetScript("OnClick", ClickHeaderAction)
        ui.headerSecondaryAction = secondary
    end
    HeaderAction(ui)
    if W.AttachStickyPageHeader then W.AttachStickyPageHeader(head, { ctx = ctx, builder = builder, gap = 8 }) end
    return ui
end

-- Only a previously unvisited sibling may borrow the last compatible selection.
-- Save identifiers, never widgets or another frame's bindings.
local function FrameEditor(ui)
    return ui.ctx.key == "uf_editor" or ui.ctx.key == "gf_editor"
end
function host.LeaveFrame(ui)
    if not FrameEditor(ui) then return end
    M.CancelEditorReset()
    ui.fromFrame = nil
    if not (ui.homes and ui.inspectedKey and ui.partByKey[ui.inspectedKey]) then return end
    local entry = { part = ui.inspectedKey, home = ui.homeKey, mode = ui.inspectorMode,
        setting = ui.inspectedSetting and ui.inspectedSetting.key,
        path = ui.inspectedSetting and ui.inspectedSetting.savedKey,
        slot = ui.inspectedSetting and ui.inspectedSetting.textSlot,
        top = ui.inspectorPanel and ui.inspectorPanel:GetVerticalScroll(),
        list = ui.listScroll and ui.listScroll:GetVerticalScroll() }
    ui.framePlaces = ui.framePlaces or {}
    ui.framePlaces[ui.scope] = entry
    -- A temporary aura-list tool holds a hidden preview selection. Never
    -- project that suspended handle onto a newly opened sibling.
    if not ui.auraListEntry then ui.fromFrame = entry end
end
local function Relative(key)
    return (key:gsub("^menu2%.[ug]f_[^.]+%.", "menu2."))
end
local function Field(path)
    return path and path:match("^[^.]+%.(.+)$")
end
local function FramePlace(ui, remembered)
    if not (FrameEditor(ui) and ui.homes) then return end
    local own = ui.framePlaces and ui.framePlaces[ui.scope]
    local place = own or not remembered and not ui.partForScope[ui.scope] and ui.fromFrame
    local part = place and ui.partByKey[place.part]
    local home = place and ui.homes.byKey[place.home]
    -- A custom list can be a buff on one frame and a debuff on another. Follow its slot across the two categories.
    if part and home and home.customTabs and not home.partSet[part] then home = ui.homes.primary[part] end
    if not (part and home and home.partSet[part]) then return end
    local adapter = ui.mod.adapter
    local setting
    if place.setting then
        local wanted = Relative(place.setting)
        for _, row in ipairs(part.settings or {}) do
            if row.key and (not adapter.IsAvailable or adapter.IsAvailable(row, ui.scope)) then
                if row.key == place.setting or not own and Relative(row.key) == wanted then
                    setting = row
                    break
                end
                -- Group record ids can contain a second scope prefix. Match a unique
                -- local field in this part, never a similarly named global setting.
                if not own and place.path and Field(place.path) and Field(row.savedKey) == Field(place.path)
                    and row.textSlot == place.slot and not row.editorTwin then
                    if setting == nil then setting = row else setting = false end
                end
            end
        end
    end
    ui.inspectedKey, ui.homeWanted = part.key, home.key
    return own, setting or nil
end
local function RestoreScroll(frame, child, offset)
    if not (frame and child and offset) then return end
    local limit = math.max(0, child:GetHeight() - frame:GetHeight())
    frame:SetVerticalScroll(math.min(limit, math.max(0, offset)))
end
local function SetParts(ui)
    ui.modeByScope[ui.scope] = ui.modeByScope[ui.scope] or {}
    local parts = ui.mod.adapter.Parts(ui.scope, ui)
    ui.parts, ui.partByKey, ui.searchRecords = parts, {}, {}
    -- An editor whose adapter has homes (the unit frames) lists those in place of its parts.
    ui.homes = ui.mod.adapter.Homes and ui.mod.adapter.Homes(ui.scope) or nil
    ui.auraMask = ui.homes and ui.homes.auraMask
    for _, part in ipairs(parts) do ui.partByKey[part.key] = part end
    local remembered = ui.homes and M.UnitEditorHomes.RememberedPart(ui)
    if not ui.partByKey[ui.inspectedKey] then
        local default = remembered
            or ui.mod.adapter.DefaultPart and ui.mod.adapter.DefaultPart(ui.scope) or ui.mod.spec.global
        ui.inspectedKey = ui.partByKey[default] and default or parts[1] and parts[1].key
    end
    ui.matchesDirty = true
    return FramePlace(ui, remembered)
end
local function InitialMode() return M.EditorShell.DefaultMode() end
function host.ScopeChanged(ui)
    if not ui then return end
    if ui.layerButton then M.HideLayerOverviewForAnchor(ui.layerButton) end
    ui.inspectedKey, ui.inspectorMode = ui.partForScope[ui.scope], InitialMode(ui)
    ui.inspectedSetting, ui.revealSetting = nil, nil
    panels.Inspector.Invalidate(ui)
    panels.List.Enter(ui)
    local hadHomes = ui.homes ~= nil
    local own, setting = SetParts(ui)
    ui.fromFrame = nil
    if setting and not own then ui.revealSetting = setting.key end
    if ui.ctx.key == "gf_editor" and hadHomes ~= (ui.homes ~= nil) and M.RefreshToolbarPageReset then M.RefreshToolbarPageReset() end
    if ui.inspectorPanel then M.Theme.ScrollToTop(ui.inspectorPanel) end
    HeaderAction(ui)
    if not ui:SelectPart(ui.inspectedKey, nil, setting, own and own.mode, true) then ui:Paint() end
    if own then
        RestoreScroll(ui.inspectorPanel, ui.inspectorChild, own.top)
        RestoreScroll(ui.listScroll, ui.listChild, own.list)
    end
end
function host.InitEditor(ui, spec, setScope)
    ui.partForScope, ui.modeByScope = {}, {}
    ui.inspectedKey = spec.part
    ui.inspectorMode = InitialMode(ui)
    function ui:RefreshPartReset() panels.Inspector.RefreshReset(self) end
    function ui:RefreshSelection()
        self.controlRevision = (self.controlRevision or 0) + 1
        self.refreshEditorControls = true
        if self.homes and self.mod.id == "unitframes" then M.UnitEditorHomes.RefreshAuraTabs(self) end
        if self.onOnly or (self.query ~= "" and self.query and self.mod.adapter.IsAvailable) then self.matchesDirty = true end
        HeaderAction(self)
        self:Paint()
    end
    function ui:SetScope(scope)
        if not host.HasScope(self.mod, scope) then return false end
        setScope(self.mod, self, scope)
        return true
    end
    function ui:SelectPart(key, show, setting, mode, keepFilter)
        local part = self.partByKey[key]
        if not part then return false end
        -- A tab or setting in the same home can reuse the moving fold's rows. Its earlier pick no longer owns the scroll.
        local fold = self.sectionFold
        if fold and fold.heading then
            fold.heading = nil
            fold.driver:Stop()
            self.currentRows.built, self.refreshEditorControls = nil, true
        end
        self.pendingSearchHit = nil
        if self.auraListEntry then M.AuraLists.Hide(self) end
        if not keepFilter and not panels.List.AllowsPart(self, part, setting) then
            self.onOnly, self.matchesDirty = false, true
        end
        local changed = self.inspectedKey ~= key
        if changed or self.inspectedSetting ~= setting then M.CancelEditorReset() end
        if changed and self.layerButton then M.HideLayerOverviewForAnchor(self.layerButton) end
        if setting or changed then panels.List.OpenGroup(self, part) end
        if mode or changed then self.inspectorMode = mode or self.modeByScope[self.scope][key] or InitialMode(self) end
        if not setting then self.revealSetting = nil end
        if self.inspectedSetting ~= setting then self.refreshEditorControls = true end
        self.inspectedKey, self.inspectedSetting, self.partForScope[self.scope] = key, setting, key
        if part.companion and self.ctx.key == M.activeKey then M._persistentMenuState.lastCompanionOwner = part.owner end
        -- A home keeps its place while the focus moves between its parts; only another home starts at the top.
        if self.homes then
            changed = M.UnitEditorHomes.Place(self, part, setting, show ~= nil and not self.switchSelect)
            if changed then M.CancelEditorReset() end
        end
        local box = self.unitBox or self.groupBox
        if box and (box._msuf2AuraSize or part.key == "Buffs" or part.key == "Debuffs") then
            M.PreviewSelectionBar.BindAuraSize(box, self, part)
        end
        if self._msuf2OnPartSelected then self._msuf2OnPartSelected() end
        if show ~= false and self.mod.adapter.Select then self.mod.adapter.Select(self, part, true) end
        if changed and self.inspectorPanel then M.Theme.ScrollToTop(self.inspectorPanel) end
        if self.inspector then self:Paint() end
        if show == false and self.listScroll then panels.List.ShowPart(self, part) end
        return true
    end
    function ui:Reveal(scope, key, setting, keepPreview)
        if not self:SetScope(scope) or not self.partByKey[key] then return false end
        -- Reading the landing part's settings places it, so a record found in its waiting list carries its layer and detail group.
        local settings = self.partByKey[key].settings or {}
        local record = type(setting) == "table" and setting
        if setting and not record then
            for _, item in ipairs(settings) do
                if item.key == setting then record = item break end
            end
        end
        -- Page search can also reach the hidden alias directly.
        if record and record.revealAs then record = record.revealAs end
        if record and self.mod.adapter.IsAvailable and not self.mod.adapter.IsAvailable(record, scope) then return false end
        local mode = record and record.layer and "layer" or "all"
        if record then self.refreshEditorControls = true end
        self.revealSetting = record and record.key or nil
        local ok = self:SelectPart(key, not keepPreview, record, mode)
        if ok and record and record.layer and self.layerButton and self.layerButton:IsShown()
            and (self.partByKey[key].auraLane or self.partByKey[key].lane) then
            self.revealSetting = nil
            M.EditorPilot.Flash(self.layerButton)
            return true
        end
        -- A color the part's palette sets has no row to show: the reveal ends on the palette's button.
        if ok and record and self.inPalette and self.inPalette[record] then
            self.revealSetting = nil
            M.EditorPilot.Flash(self.headerPalette)
            return true
        end
        -- A home's color sits behind the dots on its section's heading (UnitEditorHomes): the reveal shows and flashes them.
        local dots = ok and record and self.colorDots and self.colorDots[record]
        if dots then
            self.revealSetting = nil
            M.UnitEditorHomes.ShowDots(self, dots)
            M.EditorPilot.Flash(dots, nil, self)
            return true
        end
        local landing = self.partByKey[key]
        if ok and record and record == landing.presence and not landing.sidebarParent
            and not (self.homes and not self.homes.switchOf[landing]) then
            self.revealSetting = nil
            return panels.List.RevealPresence(self, self.partByKey[key])
        end
        if ok and record and record.anchorOffset then
            return M.EditorSpecs.FocusAnchorOffset(self, record.key) == true
        end
        local focus = self.mod.adapter.FocusSetting
        if ok and record and focus then
            local focused = focus(self, self.partByKey[key], record)
            if focused then self.revealSetting = nil end
            if record.previewSize then return focused == true end
        end
        return ok
    end
    SetParts(ui)
end
function host.Activate(ui)
    local mod, adapter = ui.mod, ui.mod.adapter
    local body = ui.body
    body:HookScript("OnHide", function()
        ui.pendingSearchHit = nil
        -- A resize or a re-layout hides the page with no page active and shows it again (Window.lua's RebuildActivePageForResize);
        -- a page rebuild hides an invalidated entry; a minimized window (the button, Edit Mode parking it) hides with its page and
        -- comes back to it. Every other hide leaves the editor.
        local entry, window = ui.ctx.entry, M.frame
        mod.left = M.activeKey ~= nil and not (entry and entry._msuf2Invalidated) and not (window and window._msuf2Minimized)
        if adapter.OnHide then adapter.OnHide(ui) end
        if ui.search and ui.search:HasFocus() then ui.search:ClearFocus() end
    end)
    body:HookScript("OnShow", function()
        panels.Inspector.Invalidate(ui)
        if mod.left then
            mod.left = nil
            panels.List.Enter(ui)
            if ui.homes then M.UnitEditorHomes.RevealFolded(ui) end
        end
        -- A minimized editor misses the visible page's refresh after a profile change.
        if ui.auraMask then M.UnitEditorHomes.RefreshAuraTabs(ui, true) end
        if adapter.OnShow then adapter.OnShow(ui) end
        HeaderAction(ui)
        if ui.inspector and not M.EditorShell.RestoreLayout(ui) then ui:Paint() end
    end)
    if ui.inspectedKey and adapter.Select then adapter.Select(ui, ui.partByKey[ui.inspectedKey], true) end
end

M.EditorShell = M.CreateEditorShell(host)
