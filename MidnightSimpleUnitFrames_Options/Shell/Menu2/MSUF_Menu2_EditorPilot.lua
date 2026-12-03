-- Editor selection stays local to the open menu session.
local _, MSUF = ...
local M = MSUF.MSUF2
local Pilot = {}
M.EditorPilot = Pilot
local pageKey = "uf_editor"
local nextScope = "all frames"
local function Build(ctx)
    if ctx.hiddenBuild then return end
    ctx.entry.editorUI = M.UnitEditor.Attach(ctx, nextScope)
end

function Pilot.Open(scope, part)
    if M.BlockCombatAction() then return false end
    local current = M.cache[pageKey] and M.cache[pageKey].editorUI
    scope = scope or (current and current.scope) or nextScope
    if scope ~= "all frames" and (not M.editorSources["uf_" .. scope] or not M.SupportsFrameScope(scope)) then return false end
    nextScope = scope
    if not M.pages[pageKey] then
        M.RegisterPage(pageKey, { title = "Unitframes", build = Build, refreshInPlace = true })
    end
    if not M.SelectPage(pageKey) then return false end
    local ui = M.cache[pageKey].editorUI
    if ui.scope ~= nextScope then ui:SetScope(nextScope) end
    if scope == "all frames" and part == "Timer bars" then part = M.GlobalPage.EditorCastbarActionPart("menu2.opt.castbar.global.timers.preview") end
    if part then ui:SelectPart(scope == "player" and part == "Player power bar" and "Power" or part, true) end
    return ui
end

local function Flash(widget)
    if not widget or not widget.IsVisible or not widget:IsVisible() then return false end
    if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(widget, "info") end
    return true
end

function Pilot.CloseTool(ui)
    local tool = ui and ui.controlTool
    if not tool or not tool.body then return end
    local body = tool.body
    body:Hide()
    if tool.resource then
        local box = tool.resource
        box._msufCPPreviewPageKey, box._msufCPPreviewWrapper = tool.resourcePage, tool.resourceWrapper
        box:SetHeight(tool.resourceHeight)
        body:SetHeight(tool.bodyHeight)
        box:ApplyCompactPreviewPresentation(tool.resourceCompact)
        tool.resource = nil
    end
    body:SetParent(tool.parent)
    body:ClearAllPoints()
    for _, point in ipairs(tool.points) do body:SetPoint(unpack(point)) end
    body:SetWidth(tool.originalWidth)
    body:SetScale(tool.scale)
    body:SetShown(tool.shown)
    tool.body = nil
    if tool.barsExtension then M.SelectBarsExtension(nil) tool.barsExtension = nil end
    if tool.scopeField then M[tool.scopeField] = tool.previousScope end
    tool.scopeField, tool.previousScope, tool.target = nil, nil, nil
    tool.frame:Hide()
    ui.previewColumn:Show()
    ui.inspector:Show()
end

local function ShowTool(ui, section, target, scopeField, scopeValue)
    local tool = ui.controlTool
    if not tool then
        local frame = CreateFrame("Frame", nil, ui.body)
        frame:SetPoint("TOPLEFT", ui.elementPanel, "TOPRIGHT", 6, 0)
        frame:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", -12, 0)
        local back = M.Theme.Button(frame, M.Tr("Back"), 74, 24)
        back:SetPoint("TOPLEFT", 10, -5)
        back:SetScript("OnClick", function() Pilot.CloseTool(ui) ui:SelectPart(ui.inspectedKey) end)
        local scroll = CreateFrame("ScrollFrame", nil, frame)
        scroll:SetPoint("TOPLEFT", 8, -35)
        scroll:SetPoint("BOTTOMRIGHT", -16, 5)
        scroll:SetClipsChildren(true)
        M.Theme.StyleScrollFrame(scroll, scroll)
        tool = { frame = frame, scroll = scroll }
        ui.controlTool = tool
        scroll:HookScript("OnSizeChanged", function()
            if tool.body then tool.body:SetScale(math.min(1, math.max(1, scroll:GetWidth()) / tool.width)) end
        end)
    end
    Pilot.CloseTool(ui)
    tool.body, tool.parent, tool.points = section, section:GetParent(), {}
    tool.target, tool.scopeField = target, scopeField
    if scopeField then tool.previousScope, M[scopeField] = M[scopeField], scopeValue end
    tool.shown, tool.scale = section:IsShown(), section:GetScale()
    tool.originalWidth = section:GetWidth()
    tool.width = math.max(1, tool.originalWidth, section._msuf2Width or 0)
    for i = 1, section:GetNumPoints() do tool.points[i] = { section:GetPoint(i) } end
    ui.previewColumn:Hide()
    ui.inspector:Hide()
    tool.frame:Show()
    section:SetParent(tool.scroll)
    section:ClearAllPoints()
    section:SetWidth(tool.width)
    tool.scroll:SetScrollChild(section)
    section:SetScale(math.min(1, math.max(1, tool.scroll:GetWidth()) / tool.width))
    section:Show()
    local delta = target and target.GetTop and section:GetTop() and target:GetTop()
    tool.scroll:SetVerticalScroll(delta and math.max(0, section:GetTop() - delta - 12) or 0)
    return Flash(target)
end

local function FindControl(entry, setting, section)
    for _, widget in ipairs(entry.searchWidgets or {}) do
        local spec = widget._msuf2ControlSchema
        local meta = widget._msuf2SearchMeta or spec and spec.meta
        local id = widget._msuf2RuntimeControlId or meta and meta.controlId
        if setting.control and id == setting.control or not setting.control and setting.savedKey and meta and meta.settingKey == setting.savedKey then
            local parent = widget
            while section and parent and parent ~= section do parent = parent:GetParent() end
            if not section or parent then return widget end
        end
    end
end
function Pilot.OpenTool(ui, setting)
    if M.IsConfigCombatLocked() or not ui.body:IsVisible() then return false end
    local list = M.AuraLists.OpenSetting(ui, setting)
    if list ~= nil then return list end
    if setting.page == "gf_priority" and setting.control:find(".group.pins.", 1, true) then
        return Flash(M.GroupEditor.PriorityTarget(ui, setting.control))
    end
    local page, scope = setting.page, ui.scope
    if setting.control:match("%.scope%.selector$") and ui.selector then
        for _, button in ipairs(ui.selector.buttons) do
            if button._msuf2Value == scope then return Flash(button) end
        end
        return Flash(ui.selector)
    end
    local axis = setting.control:match("%.preview%.selection%.[%w_]+_offset_([xy])$")
    if axis then
        local group = page == "gf_layout"
        local box = group and ui.groupBox or ui.unitBox
        local handle = group and box and box._handles.portrait
            or box and MSUF.UFPreviewSelection.FindHandle(box, "dispelSymbol")
        if not handle then return false end
        M.PreviewSelectionBar.SelectHandle(box, handle)
        local bar = box._msuf2SelectionBar
        return Flash(axis == "x" and bar.editX or bar.editY)
    end
    local entry = M.BuildPageEntry(page, "editor")
    if not entry then return false end
    if setting.control == "menu2.classpower.class-power-preview.animation.toggle" and entry.resourcePreview then
        local box = entry.classPowerPreview
        if not box then return false end
        local target, body = box.animateButton, entry.resourcePreview
        ShowTool(ui, body, target)
        local tool = ui.controlTool
        tool.resource, tool.resourcePage, tool.resourceWrapper = box, box._msufCPPreviewPageKey, box._msufCPPreviewWrapper
        tool.resourceHeight, tool.bodyHeight, tool.resourceCompact = box:GetHeight(), body:GetHeight(), box._msuf2CompactPreview
        box._msufCPPreviewPageKey, box._msufCPPreviewWrapper = M.activeKey, tool.frame
        local height = math.max(tool.resourceHeight, tool.scroll:GetHeight() - 42)
        box:SetHeight(height)
        body:SetHeight(height + 42)
        box:ApplyCompactPreviewPresentation(false)
        box:Show()
        box:Refresh()
        return Flash(target)
    end
    if entry.PrepareEditorColors then entry.PrepareEditorColors(setting) end
    if setting.prepareKind == "classPowerWorkspace" then M.ClassPowerWorkspace.Select(setting.prepareValue) end
    local prepare = entry.editorSections and entry.editorSections[setting.section]
    if prepare then prepare() end
    local section = entry.sections and entry.sections[setting.section]
    if not section then return false end
    M.Widgets.EnsureSectionContent(section)
    local widget = FindControl(entry, setting, section)
    if widget and widget._msuf2PrepareExactSearchTarget and setting.prepareKind then
        widget:_msuf2PrepareExactSearchTarget({ pageKey = page, sectionId = setting.section, controlId = setting.control,
            prepareKind = setting.prepareKind, prepareValue = setting.prepareValue, settingKey = setting.savedKey })
    end
    M.RunEntryRefreshers(entry, { force = true })
    local field = page == "opt_bars" and "editorBarsScope" or page == "opt_fonts" and "editorFontScope"
    local owner = ui.groupBox and "gf_" .. scope or scope == "all frames" and "shared" or scope
    return ShowTool(ui, section, widget, field, owner)
end

function Pilot.RevealExtension(page, exact)
    if page ~= "opt_bars" and page ~= "opt_castbar" then return end
    local id = exact.controlId or ""
    local sectionId = exact.sectionId or ""
    if not (sectionId:match("^suite_") or id:lower():find("msufsuite", 1, true)
        or (exact.settingKey or ""):match("^msufsuite%.")) then return end
    local extension = page == "opt_bars" and M.SelectedBarsExtension()
    local ui = Pilot.Open("all frames", page == "opt_bars" and "Health" or "Castbar")
    local entry = ui and M.BuildPageEntry(page, "editor")
    if not entry then return false end
    if entry.BuildBarsExtension then entry.BuildBarsExtension() end
    local prepare = entry.editorSections and entry.editorSections[sectionId]
    if prepare then prepare() end
    local section = entry.sections and entry.sections[sectionId]
    if not section then return false end
    M.Widgets.EnsureSectionContent(section)
    local widget = FindControl(entry, { control = exact.controlId, savedKey = exact.settingKey }, section)
    if not widget and exact.settingKey then widget = FindControl(entry, { savedKey = exact.settingKey }, section) end
    if not widget then return false end
    local matched = ShowTool(ui, section, widget)
    if extension then
        M.SelectBarsExtension(extension)
        ui.controlTool.barsExtension = extension
        M.RunEntryRefreshers(entry, { force = true })
    end
    return matched
end

function Pilot.ToolRow(parent, setting, width, ui)
    local holder = CreateFrame("Frame", nil, parent)
    holder._msuf2EditorRow = true
    holder:SetSize(width, 32)
    local button = M.Theme.Button(holder, M.Tr(setting.label), width, 26)
    button:SetPoint("TOPLEFT")
    button._msuf2EditorTool = true
    button:SetScript("OnClick", function()
        if button:IsVisible() then Pilot.OpenTool(ui, setting) end
    end)
    return button, holder
end

function Pilot.ShowCopy(button, ui)
    if M.BlockCombatAction() or M.activeKey ~= pageKey or ui.scope == "all frames" then return false end
    ui.copyPopups = ui.copyPopups or {}
    ui.copyPopup = ui.copyPopups[ui.scope]
    if not ui.copyPopup then
        local popup = M.UnitPage.MakeCopyPopup(ui.ctx, button, ui.scope)
        if not popup then return false end
        ui.copyPopup, ui.copyPopups[ui.scope] = popup, popup
        button:HookScript("OnHide", function() popup.Hide() end)
    end
    ui.copyPopup.Show(button)
    return true
end

local sharedAuras = { auras3_styling = true, auras3_buffs = true, auras3_debuffs = true }
local function OpenAuraWorkspace(page)
    local custom = page == "auras3_custom"
    local group = M.activeKey == "gf_editor" and M.GroupEditor.CurrentScope()
    if group then return M.GroupEditor.Open(group, custom and "Spell indicators" or "Buffs") end
    local ui = M.activeKey == pageKey and M.cache[pageKey].editorUI
    local unit = ui and ui.scope
    if not unit or unit == "all frames" or not M.AuraLists.Supports(unit, "Buffs") then unit = "player" end
    return Pilot.Open(unit, custom and "Custom container 1" or "Buffs")
end

function Pilot.Navigate(page)
    if type(page) ~= "string" then return end
    if page == "party" or page == "raid" then return M.GroupEditor.Open(page) end
    if page ~= "player" and M.ALIASES[page] == "uf_player" then return Pilot.Open() end
    page = M.ALIASES[page] or page
    local scope = page:match("^uf_(%a+)$")
    if page == pageKey then return Pilot.Open() end
    if scope then return Pilot.Open(scope) end
    if sharedAuras[page] then
        local part = page == "auras3_buffs" and "Buffs" or page == "auras3_debuffs" and "Debuffs" or "Auras"
        return Pilot.Open("all frames", part)
    end
    if page == "auras3_custom" or page == "auras3_filters" then return OpenAuraWorkspace(page) end
    if page == "opt_bars" then return Pilot.Open("all frames", "Health") end
    if page == "opt_castbar" then return Pilot.Open("all frames", "Castbar") end
    if page == "opt_fonts" then
        local _, selected = M.SearchBridge.OpenSearchTarget(page, "Global Font", "Global Font", nil, nil, {
            standalone = true, sectionId = "fonts_global_font", controlId = "menu2.opt.fonts.global.font.family",
            settingKey = "general.fontKey", prepareKind = "fontScope", prepareValue = "shared", editorScope = "shared",
        })
        return selected
    end
    if page == "classpower" then return Pilot.Open("player", "Class resource") end
    if page == "gf_layout" or page == "gf_editor" then return M.GroupEditor.Open() end
    if page == "gf_indicators" then return M.GroupEditor.Open(nil, "Status icons") end
    if page == "gf_bars" then return M.GroupEditor.Open(nil, "Dispel") end
    if page == "gf_auras" then return M.GroupEditor.Open(nil, "Auras") end
    if page == "gf_priority" then return M.GroupEditor.Open("priority") end
    if page == "aura_lists" then return M.AuraLists.Open() end
end


local groups = { party = true, raid = true, mythicraid = true, priority = true }
local scopeSelectors = { barsScope = true, fontScope = true, groupScope = true }
local function ScopeName(token)
    if not token then return end
    token = token:gsub("^gf_", "")
    if token == "shared" or token == "all frames" then return "all frames" end
    if groups[token] or M.editorSources["uf_" .. token] then return token end
end
local function ResultScope(page, exact)
    local unit = page:match("^uf_(%a+)$")
    local groupPage = page:match("^gf_")
    local sharedPage = sharedAuras[page] or page == "opt_bars" or page == "opt_fonts" or page == "opt_castbar"
    if not unit and not groupPage and not sharedPage and page ~= "classpower" then return end
    local fixed = unit or sharedAuras[page] and "all frames" or page == "gf_priority" and "priority" or page == "classpower" and "player"
    local stored = ScopeName((exact.settingKey or ""):match("^([%a_]+)%."))
    local prepared
    if scopeSelectors[exact.prepareKind] then
        prepared = ScopeName(exact.prepareValue)
        if not prepared then return nil, "invalid scope" end
    elseif exact.prepareKind == "groupAuraWorkspace" or exact.prepareKind == "groupStatus" then
        prepared = ScopeName((exact.prepareValue or ""):match("^([%a]+)_"))
    end
    local explicit = ScopeName(exact.editorScope)
    local selected = fixed or stored or prepared or explicit
    if (stored and stored ~= selected) or (prepared and prepared ~= selected) or (explicit and explicit ~= selected)
        or (groupPage and selected and not groups[selected]) then return nil, "conflict" end
    if not selected then
        local activeGroup = groupPage and M.activeKey == "gf_editor" and M.GroupEditor.CurrentScope()
        selected = groupPage and (activeGroup or M.gfScope or "party") or "all frames"
    end
    return selected
end

-- Resolve the stored owner before navigation. A compound control can keep its native exact route,
-- while an explicit key for another owner must never turn a shared or sibling setting into a match.
local function RevealCastbarAction(part, control, selector)
    local ui = Pilot.Open("all frames", part)
    if not ui then return false end
    if selector or control == "menu2.opt.castbar.global.timers.preview" then
        return Flash(ui.castPreview and ui.castPreview.typeButton)
    end
    for _, button in ipairs(ui.actionButtons or {}) do
        if button:IsShown() and button.action and button.action.control == control then
            ui.inspectorPanel:SetVerticalScroll(0)
            return Flash(button)
        end
    end
    if ui.body:GetWidth() < 200 then return false, "layout" end
    return false
end

local function RevealOpacityColor(scope, kind)
    local ui = Pilot.Open(scope)
    if not ui or not ui:SelectPart("Opacity", true, nil, "basics") then return false end
    ui.inspectorPanel:SetVerticalScroll(0)
    local heading = kind == "health" and "Health Bar" or "Resource Bar"
    local link = ui.headingActions and ui.headingActions[heading]
    return Flash(link)
end

function Pilot.RevealResult(page, exact)
    if not exact or not M.PageDescriptor(page) then return false end
    local scope, why = ResultScope(page, exact)
    if not scope then return false, why end
    local control = exact.controlId or ""
    local kind = exact.prepareKind
    if not kind and not exact.settingKey and page == "uf_" .. scope then
        local color = control:match("^menu2%." .. page .. "%.section%.transparency%.colors%.(%a+)$")
        if color == "health" or color == "resource" then return RevealOpacityColor(scope, color) end
    end
    if kind == "unitAuraWorkspace" and page == "uf_" .. scope then
        local lane = (exact.prepareValue or ""):match("^(%a+)_blacklist$")
        if lane == "buff" or lane == "debuff" then
            local prefix = "menu2." .. page .. ".auras.unit-workspace.lane." .. lane .. ".blacklist.add-"
            local action = control:sub(1, #prefix) == prefix and control:sub(#prefix + 1)
            if action == "manual" or action == "preset-set" or action == "preset-spell" then
                local unit = (scope == "boss" or scope == "arena") and scope .. "1" or scope
                local storage = "auras3.perUnit." .. unit .. ".blacklist." .. lane .. "s"
                if exact.settingKey and exact.settingKey ~= storage or not M.AuraLists.Supports(scope, "Auras") then return false end
                return M.AuraLists.OpenSetting(Pilot.Open(scope), { page = page, control = control, prepareKind = kind, prepareValue = exact.prepareValue })
            end
        end
    end
    if control:find(".status.indicator.", 1, true) and kind then
        local accepted = groups[scope] and kind == "groupStatus" or not groups[scope] and (kind == "unitStatus" or kind == "unitStatusIndicator")
        if not accepted then return false end
    end
    if control == "menu2.uf_" .. scope .. ".unit.status.selected.text_settings" and kind == "unitStatus" then
        if exact.settingKey then return false end
        local spec = M.UnitPage.FindStatusSpec(scope, exact.prepareValue)
        if not spec or spec.value ~= exact.prepareValue or not (spec.textIndicator or spec.inlineName or spec.statusTextState) then return false end
        local ui = Pilot.Open(scope, "status:" .. spec.value)
        local part = ui and ui.partByKey[ui.inspectedKey]
        if not part or part.status ~= spec.value or not part.presence then return false end
        ui:Reveal(scope, part.key, part.presence)
        ui.inspectorPanel:SetVerticalScroll(0)
        for _, button in ipairs(ui.actionButtons or {}) do
            if button:IsShown() and button.action and button.action.control == control then return Flash(button) end
        end
        -- A cold menu paints the selected indicator's actions in its first layout.
        return ui.body:GetWidth() < 200 and ui.inspectedSetting == part.presence
    end
    if control:match("%.copy%.open$") then
        local unit = page:match("^uf_(%a+)$")
        local ui = unit and Pilot.Open(unit) or page:match("^gf_") and M.GroupEditor.Open(scope)
        return ui and Flash(ui.headerAction) or false
    end
    if page == "gf_priority" and (control:match("%.open_edit_mode$") or control:match("%.binding%.capture$")) then
        return Flash(M.GroupEditor.PriorityTarget(M.GroupEditor.Open("priority"), control))
    end
    if page == "opt_castbar" and scope == "all frames" and not exact.settingKey then
        local selector = control == "menu2.opt.castbar.global.timers.selected"
        if not kind or selector and kind == "menuTab" then
            local part = M.GlobalPage.EditorCastbarActionPart(control, selector and exact.prepareValue)
            if part then return RevealCastbarAction(part, control, selector) end
        end
    end
    local requestedId, viewValue, requestedKey = exact.controlId, exact.prepareValue, exact.settingKey
    if scope == "all frames" and sharedAuras[page] then
        local id, appearance = M.UnitEditorAuraRows.AppearanceTarget(page, control, exact)
        if id == false then return false end
        if id then page, requestedId, kind, viewValue = "auras3_styling", id, appearance and "auraStyleContainer", appearance end
    end
    if page == "opt_bars" then
        -- Older search results indexed global shape presets by the unit they could restyle.
        if scope ~= "all frames" and (control:find(".global.rounded.", 1, true) or control:find(".global.slanted.", 1, true))
            and control ~= "menu2.opt.bars.global.slanted.direction" then
            if scope == "priority" then return false end
            local prefix = groups[scope] and "gf_" .. scope or scope
            if requestedKey == prefix .. ".frameBarShape" and (control:match("%.slanted%.enabled$") or
                control:match("%.slanted%.apply%.preset$") or control == "menu2.opt.bars.global.slanted." .. (groups[scope] and "groups" or "units")) then
                requestedKey = nil
            end
            scope = "all frames"
        end
        local fill = control:match("^menu2%.opt%.bars%.global%.power%.(%a+)%.fill$")
        if fill == "chunked" or fill == "smooth" then
            if scope == "all frames" then
                if exact.settingKey then return false end
                scope = "player"
            end
            page = groups[scope] and "gf_layout" or "uf_" .. scope
            local field = "power" .. fill .. "fill"
            requestedId = "menu2." .. page .. (groups[scope] and ".group.field." or ".unit.power.") .. field
        end
    end
    local mod = M.EditorShell.Module(groups[scope] and "groupframes" or "unitframes")
    if not mod then return false end
    local companion = groups[scope] and M.GroupEditor.ResolveCompanion and M.GroupEditor.ResolveCompanion(scope, page, exact)
    local tab = companion or scope
    local parts = mod.adapter.Parts(tab)
    if companion then
        local groupOwner
        for _, part in ipairs(parts) do if part.key == scope then groupOwner = part break end end
        if not groupOwner then return false end
        parts = { groupOwner }
    end
    local found, owner, rank
    for _, part in ipairs(parts) do
        for _, row in ipairs(part.settings) do
            local identity = row.control == requestedId
            if not identity and requestedId then
                for _, alias in ipairs(row.aliases or {}) do if alias == requestedId then identity = true break end end
            end
            if (identity or not exact.controlId and exact.settingKey) and row.page == page
                and (not requestedKey or requestedKey == row.savedKey or requestedKey == row.companionKey)
                and (not mod.adapter.IsAvailable or mod.adapter.IsAvailable(row, tab)) then
                local viewMatch = kind and row.prepareKind == kind and row.prepareValue == viewValue
                local legacyTab = kind == "menuTab" and (exact.prepareValue == "basic" or exact.prepareValue == "advanced")
                local legacyMarker = row.status and (exact.settingKey and legacyTab
                    or exact.prepareKind == "unitStatusIndicator" and exact.prepareValue == row.status)
                if (not kind or viewMatch or legacyMarker or scopeSelectors[kind])
                    and (exact.settingKey or not row.textSlot or row.textSlot == "center") then
                    local score = viewMatch and 1 or 0
                    if not rank or rank < score then rank, owner, found = score, part, row
                    elseif rank == score then found = nil end
                end
            end
        end
    end
    if not found and not exact.controlId and exact.sectionId then
        for _, part in ipairs(parts) do
            for _, row in ipairs(part.settings) do
                if row.page == page and row.section == exact.sectionId then
                    local ui = groups[scope] and M.GroupEditor.Open(tab, part.key) or Pilot.Open(tab, part.key)
                    return ui and true or false
                end
            end
        end
    end
    if not found then return false end
    -- An attached GCD follows the Player bar. Its legacy position links land on the detachment control.
    if found.previewPlacement and owner.key == "GCD bar" and not (MSUF_DB.general and MSUF_DB.general.gcdBarDetached == true) then
        for _, row in ipairs(owner.settings) do if row.savedKey == "general.gcdBarDetached" then found = row break end end
    end
    local open = groups[scope] and M.GroupEditor.Open or Pilot.Open
    local ui = open(tab)
    if not ui or ui.scope ~= tab or not ui:Reveal(tab, owner.key, found) then return false end
    if ui.mod.adapter.PreviewField and ui.mod.adapter.PreviewField(ui, owner, found) then return true end
    if control:find(".status.indicator.", 1, true) and ui.inspectedSetting == found then return true end
    if not ui.unitEditorWidgets and ui.body:GetWidth() < 200 then return false, "layout" end
    local widget = ui.unitEditorWidgets and ui.unitEditorWidgets[found.key]
    if widget and widget:IsVisible() then
        if widget._msuf2EditorTool then return Pilot.OpenTool(ui, found) end
        return true
    end
    if found == owner.presence then return true end
    return false
end

-- Old bookmarks keep their control IDs. All of them lead to the editor's visible Copy button.
local groupCopyPages = { gf_layout = true, gf_auras = true, gf_bars = true, gf_indicators = true }
function Pilot.RegisterCopyLink(page)
    local unit = MSUF.History.UnitByPage[page]
    if not unit and not groupCopyPages[page] then return end
    local id = "menu2." .. page .. (unit and ".unit.copy.open" or ".group.copy.open")
    local function OpenCopy()
        if M.BlockCombatAction() then return false end
        local ui = unit and Pilot.Open(unit) or M.GroupEditor.Open(M.gfScope or "party")
        if not (ui and ui.headerAction and ui.headerAction:IsVisible()) then return false end
        ui.headerAction:Click("LeftButton")
        return true
    end
    M.RegisterVirtualRuntimeControl({
        pageKey = page, controlId = id, identityKey = id, controlPath = id:gsub("%.", "/"),
        kind = "button", label = M.Tr(unit and "Copy To Settings" or "Copy To"),
        classification = "ephemeral", searchIndexed = true, historyMode = "none",
        command = { kind = "button", set = OpenCopy, historyMode = "none", blockCombat = M.BlockCombatAction },
    }, "editor-copy")
end
