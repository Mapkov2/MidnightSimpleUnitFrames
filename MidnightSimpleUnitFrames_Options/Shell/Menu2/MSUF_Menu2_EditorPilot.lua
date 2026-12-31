-- Editor selection stays local to the open menu session.
local _, MSUF = ...
local M = MSUF.MSUF2
local Pilot = {}
M.EditorPilot = Pilot
local pageKey = "uf_editor"
local defaultsPageKey = "frame_defaults"
-- A new player wants their own frame first: Player > Health, not the shared layer.
local nextScope = "player"
local function Build(ctx)
    if ctx.hiddenBuild then return end
    ctx.entry.editorUI = M.UnitEditor.Attach(ctx, nextScope)
end
local function BuildDefaults(ctx)
    if ctx.hiddenBuild then return end
    ctx.entry.editorUI = M.UnitEditor.AttachDefaults(ctx)
    M.LooksPage.AttachBack(ctx.entry.editorUI)
end
function Pilot.RegisterDefaultsPage()
    if not M.pages[defaultsPageKey] then
        M.RegisterPage(defaultsPageKey, { title = "All frames", build = BuildDefaults, refreshInPlace = true })
    end
end

local function Open(scope, part)
    if M.BlockCombatAction() then return false end
    -- The timer bars are Player's (Player > Castbar), whichever frame an older link names.
    if part == "Timer bars" then scope, part = "player", M.TimerBarPreview.Part() end
    if scope == "all frames" then
        Pilot.RegisterDefaultsPage()
        if not M.SelectPage(defaultsPageKey) then return false end
        local ui = M.cache[defaultsPageKey].editorUI
        if part then ui:SelectPart(part, true) end
        return ui
    end
    if not scope and not part and M.LooksPage.Wants("units") then return M.LooksPage.Select("units") end
    local current = M.cache[pageKey] and M.cache[pageKey].editorUI
    scope = scope or (current and current.scope) or nextScope
    if not M.editorSources["uf_" .. scope] or not M.SupportsFrameScope(scope) then return false end
    nextScope = scope
    if not M.pages[pageKey] then
        M.RegisterPage(pageKey, { title = "Unit Frames", build = Build, refreshInPlace = true })
    end
    if not M.SelectPage(pageKey) then return false end
    local ui = M.cache[pageKey].editorUI
    if ui.scope ~= nextScope then ui:SetScope(nextScope) end
    if part then ui:SelectPart(scope == "player" and part == "Player power bar" and "Power" or part, true) end
    return ui
end

function Pilot.Open(scope, part)
    return M.NavigateMenu(Open, scope, part)
end

-- A bar preview may only exist once Edit Mode has placed its movers. Until
-- then the unit itself is the valid fallback, including for attached bars.
function Pilot.FocusEditMover(em)
    local frame = M.frame
    if not (frame and frame._msuf2EditModeParked and M.activeKey == pageKey) then return end
    local ui = M.cache[pageKey] and M.cache[pageKey].editorUI
    if not ui or em.State.GetUnitKey() ~= ui.scope then return end
    local part, key = ui.partByKey[ui.inspectedKey]
    if part and ui.mod.adapter.PartGroup(part) == "Castbar" then key = "castbar_" .. ui.scope
    elseif ui.homeKey == "Power bar" then key = "power_" .. ui.scope
    elseif ui.scope == "player" and ui.inspectedKey == "Class resource" then key = "classpower" end
    if not key or not em.Movers.Groupable(key) then return end
    if frame._msuf2EditTarget == ui.scope then frame._msuf2EditTarget = key end
    em.State.SetUnitKey(key)
end

-- The Class Resources page offers its quick setup the first time it opens. The editor shows that part without building the
-- page, so opening the part makes the same offer (MaybeOfferQuickSetup keeps the once-only flag).
function Pilot.PartOpened(part)
    if part.key == "Class resource" and not part.targetOutput then M.ClassPowerPageParts.MaybeOfferQuickSetup() end
end

-- Measure in scroll-child coordinates. A control can sit inside a tile or on a caption beside the tile's detail rows.
local function AnchorY(frame, point)
    if point:find("TOP") then return 0 end
    return point:find("BOTTOM") and frame:GetHeight() or frame:GetHeight() / 2
end
local function CenterHit(ui, widget)
    local scroll, child = ui.inspectorPanel, ui.inspectorChild
    -- Painting newly visible rows can replace estimated heights above the hit.
    for pass = 1, 3 do
        local frame, middle = widget, widget:GetHeight() / 2
        while frame ~= child do
            local point, relative, anchor, _, y = frame:GetPoint(1)
            if not relative or type(anchor) ~= "string" then return end
            middle = middle - AnchorY(frame, point) - y + AnchorY(relative, anchor)
            frame = relative
        end
        local height = scroll:GetHeight()
        local offset = math.max(0, math.min(middle - height / 2, child:GetHeight() - height))
        if math.abs(offset - scroll:GetVerticalScroll()) < 1 then return end
        scroll:_msuf2RefreshScrollBar()
        scroll:SetVerticalScroll(offset)
        M.EditorShellPanels.Inspector.PaintRows(ui)
    end
end

local function Flash(widget, kind, ui)
    if not widget or not widget.IsVisible or not widget:IsVisible() then return false end
    if ui and ui.homes then CenterHit(ui, widget) end
    if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(widget, kind or "info", { beacon = true }) end
    return true
end

Pilot.Flash = Flash
-- The shown action button for a control: the inspector's action row, or the action strip of a unit frame's open home.
-- Several parts of a home can share an action's control (each status icon's text colors): the focused part's button wins.
function Pilot.ActionButton(ui, control)
    local homes, first = ui.homes ~= nil, nil
    if homes then
        -- A color action is the dots on its section's heading or on the selected status tile's caption (UnitEditorHomes).
        local status = ui.homeStatusDots
        for _, button in ipairs(ui.homeDotButtons or {}) do
            if M.UnitEditorHomes.DotsHas(button, control) then
                M.UnitEditorHomes.ShowDots(ui, button)
                if button:IsVisible() then return button end
            end
        end
        if status and status:IsVisible() and M.UnitEditorHomes.DotsHas(status, control) then return status end
        -- The strip closes the home's Color section (UnitEditorHomes' Build): scroll it into view, so it is painted with the actions
        -- offered now.
        local top, tops = nil, ui.entryTops
        for index, entry in ipairs(ui.entries or {}) do
            if entry.custom and entry.custom.key:sub(1, 8) == "actions:" then top = tops and tops[index + 1] break end
        end
        if not top then return end
        local scroll = ui.inspectorPanel
        scroll:SetVerticalScroll(math.min(top, math.max(0, ui.inspectorChild:GetHeight() - scroll:GetHeight())))
        M.EditorShellPanels.Inspector.PaintRows(ui)
    end
    for _, button in ipairs(homes and ui.homeActionButtons or ui.actionButtons or {}) do
        if (homes and button:IsVisible() or not homes and button:IsShown()) and button.action and button.action.control == control then
            if not homes or button.part and button.part.key == ui.inspectedKey then return button end
            first = first or button
        end
    end
    return first
end

-- Status tiles share a single entry. Their caption is a font string, so give the beacon a frame over it on first use.
local function StatusHeading(ui)
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        if key and key:sub(1, 6) == "tiles:" then
            ui.revealSetting = key
            M.EditorShellPanels.Inspector.PaintRows(ui)
            local holder = ui.currentRows.widgets[key]
            local captions = holder and holder.captions
            if not captions then return end
            local caption = captions.icons:IsShown() and captions.icons or captions.texts
            local mark = holder.searchHeading
            if not mark then
                mark = CreateFrame("Frame", nil, holder)
                holder.searchHeading = mark
            end
            mark:ClearAllPoints()
            mark:SetPoint("TOPLEFT", caption, "TOPLEFT", 0, 0)
            mark:SetSize(caption:GetWidth(), caption:GetHeight())
            return mark
        end
    end
end

local function ShowSettingHit(ui, setting, widget)
    -- A list card is itself the search target. Only clicking its button opens the full editor.
    if widget and widget._msuf2EditorTool and not setting.listPart then
        if not widget:IsVisible() then return false end
        return Pilot.OpenTool(ui, setting)
    end
    return Flash(widget, nil, ui)
end

-- A cold editor has no rows until its first layout. A later selection or closing the page cancels that jump.
function Pilot.ShowHit(ui, action, heading)
    if not ui.columns then
        ui.pendingSearchHit = function() Pilot.ShowHit(ui, action, heading) end
        return true
    end
    local setting, widget = ui.inspectedSetting
    if action then widget = Pilot.ActionButton(ui, action)
    elseif heading == "Status icons" then widget = StatusHeading(ui)
    elseif heading then widget = ui.currentRows.disclosures and ui.currentRows.disclosures[heading]
    elseif setting then
        widget = ui.colorDots and ui.colorDots[setting]
        if not widget then return ShowSettingHit(ui, setting, ui.unitEditorWidgets and ui.unitEditorWidgets[setting.key]) end
        ui.revealSetting = nil
        M.UnitEditorHomes.ShowDots(ui, widget)
    end
    return Flash(widget, nil, ui)
end

function Pilot.CreateToolFrame(ui, onBack)
    local frame = CreateFrame("Frame", nil, ui.body)
    frame:SetPoint("TOPLEFT", ui.elementPanel, "TOPRIGHT", 8, 0)
    frame:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", -12, 0)
    local back = M.Theme.Button(frame, "Back", 92, 28, { history = false, fontRole = "section" })
    back._msuf2Label:SetJustifyH("CENTER")
    back._msuf2Label:SetWordWrap(false)
    M.Theme.FitButtonWidth(back, 92, 180)
    back:SetPoint("TOPLEFT", 10, -5)
    back:SetScript("OnClick", onBack)
    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 8, -39)
    scroll:SetPoint("BOTTOMRIGHT", -16, 5)
    scroll:SetClipsChildren(true)
    M.Theme.StyleScrollFrame(scroll, scroll)
    return { frame = frame, scroll = scroll, back = back }
end

-- A tool row opens the tool its spec names (Specs/MSUF_Menu2_Specs_Tools.lua and the specs that declare kind = "tool").
function Pilot.OpenTool(ui, setting)
    if M.IsConfigCombatLocked() or not ui.body:IsVisible() then return false end
    return M.NavigateMenu(M.EditorSpecs.OpenTool, ui, setting)
end

function Pilot.ToolRow(parent, setting, width, ui)
    local holder = CreateFrame("Frame", nil, parent)
    if M.EditorRows and M.EditorRows.MarkRow then M.EditorRows.MarkRow(holder, parent) else holder._msuf2EditorRow = true end
    holder:SetSize(width, M.Theme.editorRow.single)
    local button = M.Theme.Button(holder, M.Tr(setting.label), width, M.Theme.controlHeights.input)
    button:SetPoint("LEFT")
    button._msuf2EditorTool = true
    button:SetScript("OnClick", function()
        if button:IsVisible() then Pilot.OpenTool(ui, setting) end
    end)
    return button, holder
end

function Pilot.ShowCopy(button, ui)
    if M.BlockCombatAction() or M.activeKey ~= pageKey or ui.scope == "all frames" then return false end
    ui.copyPopup = M.CopyWindow.api
    return M.CopyWindow.Toggle(button, ui, ui.scope)
end

-- The aura workspace pages open the part their route names (EditorRoutes) on the group tab or the unit tab that is showing.
function Pilot.OpenAuraWorkspace(unitPart, groupPart)
    local group = M.activeKey == "gf_editor" and M.GroupEditor.CurrentScope()
    if group then return M.GroupEditor.Open(group, groupPart) end
    local ui = M.activeKey == pageKey and M.cache[pageKey].editorUI
    local unit = ui and ui.scope
    if not unit or unit == "all frames" or not M.AuraLists.Supports(unit, "Buffs") then unit = "player" end
    return Pilot.Open(unit, unitPart)
end

function Pilot.Navigate(page)
    if type(page) ~= "string" then return end
    if M.EditorRoutes.Unaliased(page) then return M.EditorRoutes.Open(page) end
    if page ~= "player" and M.ALIASES[page] == "uf_player" then return Pilot.Open() end
    page = M.ALIASES[page] or page
    local scope = page:match("^uf_(%a+)$")
    if page == defaultsPageKey then return Pilot.Open("all frames") end
    if page == pageKey then return Pilot.Open() end
    if scope then return Pilot.Open(scope) end
    return M.EditorRoutes.Open(page)
end


local groups = { party = true, raid = true, mythicraid = true, priority = true }
Pilot.GROUP_SCOPES = groups
local scopeSelectors = { barsScope = true, fontScope = true, groupScope = true, editorScope = true }
local auraWorkspaceKinds = { unitAuraWorkspace = true, groupAuraWorkspace = true }
local function ScopeName(token)
    if not token then return end
    token = token:gsub("^gf_", "")
    if token == "shared" or token == "all frames" then return "all frames" end
    if groups[token] or M.editorSources["uf_" .. token] then return token end
end
-- A unit tab lists a row of this page under this saved key (the Target of Target inline text is copied onto the Target tab).
-- A unit part that was never read keeps its rows in part.pending: reading part.settings would place them (UnitEditorSections).
-- Returns the page of the listing row; with no page given, any page counts.
local function ListsKey(unit, page, key)
    local mod = M.EditorShell.Module(unit == "all frames" and "framedefaults" or "unitframes")
    for _, part in ipairs(mod and mod.adapter.Parts(unit) or {}) do
        for _, row in ipairs(part.pending or part.settings) do
            if (not page or row.page == page) and (row.savedKey == key or row.companionKey == key) then return row.page end
        end
    end
    return false
end
local function ResultScope(page, exact)
    local unit = page:match("^uf_(%a+)$")
    local groupPage = page:match("^gf_")
    local results = M.EditorRoutes.Results(page)
    if not unit and not groupPage and not results and page ~= defaultsPageKey
        and not (page == "opt_colors" and exact.editorScope) then return end
    local fixed = page == defaultsPageKey and "all frames" or unit or results and results.fixed
    if unit and exact.settingKey == "general.statusIconsUseMidnightStyle"
        and ListsKey("all frames", nil, exact.settingKey) then
        fixed = "all frames"
    end
    local stored = ScopeName((exact.settingKey or ""):match("^([%a_]+)%."))
    if stored and unit and stored ~= unit and ListsKey(unit, page, exact.settingKey) then stored = nil end
    local prepared
    if scopeSelectors[exact.prepareKind] then
        prepared = ScopeName(exact.prepareValue)
        if not prepared then return nil, "invalid scope" end
    elseif exact.prepareKind == "groupSpellIndicator" then
        prepared = ScopeName((exact.prepareValue or ""):match("^([%a]+):"))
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

function Pilot.ResultGroupLabel(page, exact)
    if not (page and exact and page:match("^gf_")) then return end
    local scope = ResultScope(page, exact)
    local labels = M.EditorShell.Module("groupframes").spec.scopeLabels
    return scope and labels[scope] and M.Tr(labels[scope])
end

-- The 7.0 Status card's two routes: an indicator's text settings, and the selector that chose which indicator the card edits
-- (the editor lists each indicator as its own part). nil for any other control.
local function RevealStatusRoute(scope, control, kind, exact)
    if control == "menu2.uf_" .. scope .. ".unit.status.selected.text_settings" and kind == "unitStatus" then
        if exact.settingKey then return false end
        local spec = M.UnitPage.FindStatusSpec(scope, exact.prepareValue)
        if not spec or spec.value ~= exact.prepareValue or not (spec.textIndicator or spec.inlineName or spec.statusTextState) then return false end
        local ui = Pilot.Open(scope, "status:" .. spec.value)
        local part = ui and ui.partByKey[ui.inspectedKey]
        if not part or part.status ~= spec.value or not part.presence then return false end
        return ui:Reveal(scope, part.key, part.presence) and Pilot.ShowHit(ui, control)
    end
    if control == "menu2.uf_" .. scope .. ".unit.status.selector" and kind == "menuTab" and not exact.settingKey then
        local first = M.UnitPage.StatusValues(scope)[1]
        local ui = first and Pilot.Open(scope, "status:" .. first.value)
        local part = ui and ui.partByKey["status:" .. first.value]
        if not part or not part.presence then return false end
        return ui:Reveal(scope, part.key, part.presence) and Pilot.ShowHit(ui)
    end
end

local function RevealSection(ui, part, row)
    if not ui or not ui.homes then return ui and true or false end
    local section = M.UnitEditorHomes.SectionOf(ui.homes, part, row)
    if not section then return true end
    ui.revealSetting = section.id
    ui:SelectPart(part.key, true, row, "all")
    return Pilot.ShowHit(ui, nil, section.status and "Status icons" or section.id)
end

-- Resolve the stored owner before navigation. A compound control can keep its native exact route,
-- while an explicit key for another owner must never turn a shared or sibling setting into a match.
-- A page's own rules for its controls (EditorRoutes.Reveal) come first; the row match below is the same for every page.
local function AvailablePrerequisite(page, exact)
    local unitPage = M.UnitPage
    local control, settingKey = exact.controlId or "", exact.settingKey
    local unit = page:match("^uf_(%a+)$")
    local prerequisite
    if page == "uf_focustarget" and settingKey == "focus.enabled"
        and control == "menu2.uf_focustarget.unit.basics.enable_now"
        and unitPage.ReadBool("focus", "enabled", true) and unitPage.ReadBool("focustarget", "enabled", true) then
        prerequisite = { settingKey = "focustarget.enabled", controlId = "menu2.uf_focustarget.unit.basics.enabled" }
    elseif unit and (settingKey == unit .. ".point" or settingKey == unit .. ".relativePoint")
        and not M.EditorSpecs.AnchorPointsEditable(unit) then
        prerequisite = { settingKey = unit .. ".anchorToUnitframe", controlId = "menu2." .. page .. ".unit.anchoring.anchor_to" }
    end
    if not prerequisite then return page, exact end
    local redirected = {}
    for key, value in pairs(exact) do redirected[key] = value end
    redirected.settingKey, redirected.controlId = prerequisite.settingKey, prerequisite.controlId
    return page, redirected
end

local function RevealFound(page, scope, tab, owner, found, requestedId, requestedKey, control)
    if type(found.editorTwin) == "table" then found = found.editorTwin end
    -- An attached GCD follows the Player bar. Its legacy position links land on the detachment control.
    if found.previewPlacement and owner.key == "GCD bar" and not (MSUF_DB.general and MSUF_DB.general.gcdBarDetached == true) then
        for _, row in ipairs(owner.settings) do if row.savedKey == "general.gcdBarDetached" then found = row break end end
    end
    local open = groups[scope] and M.GroupEditor.Open or Pilot.Open
    local ui = open(tab)
    if not ui or ui.scope ~= tab then return false end
    local shown = ui:Reveal(tab, owner.key, found)
    local auraLayerHit = requestedId and (requestedId:match("%.auras%.unit%-workspace%.lane%.%a+%.layout%.layer$")
        or requestedId:match("%.auras%.group%-workspace%.lane%.%a+%.layout%.layer$"))
    local inspected = ui.inspectedSetting
    local layerHit = auraLayerHit and inspected and inspected.control == requestedId
        and (not requestedKey or inspected.savedKey == requestedKey)
        and ui.layerButton and ui.layerButton:IsVisible()
    if not shown then
        local widget = ui.unitEditorWidgets and ui.unitEditorWidgets[found.key]
        if widget and widget.IsVisible and widget:IsVisible() then return ShowSettingHit(ui, found, widget) end
        if layerHit then return true end
        -- A newly built editor can select the exact part before its first layout
        -- has created the row widgets. Keep the search route on that part and let
        -- the normal layout paint it, instead of falling back to Search Results.
        if ui.inspectedKey == owner.key and ui.inspectedSetting == found and ui.body
            and ui.body:GetWidth() < 200 then return false, "layout" end
        return false
    end
    if layerHit then return true end
    -- A color of the part's palette: the reveal flashed the palette's button (ui:Reveal).
    if ui.inPalette and ui.inPalette[found] then return ui.headerPalette ~= nil and ui.headerPalette:IsVisible() end
    if ui.colorDots and ui.colorDots[found] then return ui.colorDots[found]:IsVisible() end
    if ui.mod.adapter.PreviewField and ui.mod.adapter.PreviewField(ui, owner, found) then return true end
    if ui.homes and not ui.columns then return Pilot.ShowHit(ui) end
    local widget = ui.unitEditorWidgets and ui.unitEditorWidgets[found.key]
    if widget and widget:IsVisible() then return ShowSettingHit(ui, found, widget) end
    if control:find(".status.indicator.", 1, true) and ui.inspectedSetting == found then return true end
    if not ui.unitEditorWidgets and ui.body:GetWidth() < 200 then return false, "layout" end
    if found == owner.presence then return true end
    return false
end

local function RevealResult(page, exact)
    if not exact or not (M.PageDescriptor(page) or M.EditorRoutes.Results(page)) then return false end
    page, exact = AvailablePrerequisite(page, exact)
    local scope, why = ResultScope(page, exact)
    if not scope then return false, why end
    local control = exact.controlId or ""
    local kind = exact.prepareKind
    if kind == "editorScope" then kind = nil end  -- The observed editor tab has already been selected above.
    if control:find(".status.indicator.", 1, true) and kind then
        local accepted = groups[scope] and kind == "groupStatus" or not groups[scope] and (kind == "unitStatus" or kind == "unitStatusIndicator")
        if not accepted then return false end
    end
    local status = RevealStatusRoute(scope, control, kind, exact)
    if status ~= nil then return status end
    if control:match("%.copy%.open$") then
        local unit = page:match("^uf_(%a+)$")
        local ui = unit and Pilot.Open(unit) or page:match("^gf_") and M.GroupEditor.Open(scope)
        return ui and Flash(ui.headerAction) or false
    end
    local state = { page = page, scope = scope, control = control, kind = kind, exact = exact, id = exact.controlId,
        view = exact.prepareValue, key = exact.settingKey }
    if scope == "all frames" and exact.settingKey == "general.statusIconsUseMidnightStyle" then
        -- All frames lists the shared switch once, under the last frame page this client has.
        state.page = ListsKey(scope, nil, exact.settingKey) or page
        state.id = "menu2." .. state.page .. ".unit.status.midnight_style"
    end
    local landed, reason = M.EditorRoutes.Reveal(state)
    if landed ~= nil then return landed, reason end
    page, scope, kind = state.page, state.scope, state.kind
    local requestedId, viewValue, requestedKey = state.id, state.view, state.key
    -- The search record names the first channel of the editor's combined color.
    if requestedId == "menu2.uf_" .. scope .. ".unit.basics.health_color" and requestedKey == scope .. ".healthBarColorR" then
        requestedKey = scope .. ".healthBarColor"
    end
    local mod = M.EditorShell.Module(groups[scope] and "groupframes" or scope == "all frames" and "framedefaults" or "unitframes")
    if not mod then return false end
    local companion = groups[scope] and exact.controlId ~= "menu2.aura_lists.card"
        and M.GroupEditor.ResolveCompanion and M.GroupEditor.ResolveCompanion(scope, page, exact)
    local tab = companion or scope
    local parts = mod.adapter.Parts(tab)
    if companion then
        local groupOwner
        for _, part in ipairs(parts) do if part.key == scope then groupOwner = part break end end
        if not groupOwner then return false end
        parts = { groupOwner }
    end
    -- The index names a castbar switch by its provider memory: castbarTargetBackend... or bossCastbarBackend..., the row by its backend.
    local backendKey = type(requestedKey) == "string" and requestedKey:match("^(general%.%a*[Cc]astbar%a*Backend)BeforeHide$")
    local found, owner, rank, prerequisite
    -- Only the part the reveal lands in is placed (ui:Reveal reads its settings).
    for _, part in ipairs(parts) do
        for _, row in ipairs(part.pending or part.settings) do
            local rawControl = row.control and row.control:gsub("^schema:[^:]+:", "")
            local identity = row.control == requestedId or rawControl == requestedId
            if not identity and requestedId then
                for _, alias in ipairs(row.aliases or {}) do if alias == requestedId then identity = true break end end
            end
            local keyMatch = not requestedKey or requestedKey == row.savedKey or requestedKey == row.companionKey
                or (backendKey and backendKey == row.savedKey)
                or (type(row.companionKey) == "string" and row.companionKey:sub(1, 1) == "^"
                    and requestedKey:match(row.companionKey) ~= nil)
            local pageMatch = row.page == page or (page == "classpower" and row.page == "uf_player" and requestedKey ~= nil)
            if (identity or (page == "classpower" and row.page == "uf_player") or not exact.controlId and exact.settingKey)
                and pageMatch and keyMatch then
                local viewMatch = kind and row.prepareKind == kind and row.prepareValue == viewValue
                -- A size tier and its group are independent preparations of the same
                -- control. The editor catalog stores one, while a search result can name the other.
                if kind == "groupSizingTab" and page == "gf_layout" and row.prepareKind == "groupScope"
                    and row.prepareValue == scope and M.EditorSpecs.GroupSizingTab(row.control) == viewValue and viewValue then
                    viewMatch = true
                end
                local legacyTab = kind == "menuTab" and (exact.prepareValue == "basic" or exact.prepareValue == "advanced")
                local legacyMarker = row.status and (exact.settingKey and legacyTab
                    or exact.prepareKind == "unitStatusIndicator" and exact.prepareValue == row.status)
                if (not kind or viewMatch or legacyMarker or scopeSelectors[kind] or row.opens and auraWorkspaceKinds[kind])
                    and (exact.settingKey or not row.textSlot or row.textSlot == "center") then
                    -- A section shortcut can repeat a sidebar switch. Exact
                    -- setting links belong to the part that owns the switch.
                    local score = (viewMatch and 2 or 0) + ((part.utility or row.editorTwin) and 0 or 1)
                    -- A link row repeats on every part that offers it (Set in Frame Defaults ›: the copies open different parts of All
                    -- frames, each one a button of its own part): a search result lands on the first copy, Buffs.
                    if mod.adapter.IsAvailable and not mod.adapter.IsAvailable(row, tab) then
                        if identity and requestedId and (row.castbarRestore or requestedId:find(".custom-container.filters.", 1, true)
                            or row.auraType and requestedId:find("%.custom%-container%.custom[123]%.ordering%.")) then
                            prerequisite = prerequisite or part
                        end
                    elseif not rank or rank < score then
                        rank, owner, found = score, part, row
                    elseif rank == score then
                        local keepList = row.control == "menu2.aura_lists.card" and found and found.control == row.control
                        if keepList then
                            local wantDebuff = exact.label == "Debuff Blacklist"
                            if (wantDebuff and row.listPart == "Debuffs" and part.key == "Debuffs")
                                or (not wantDebuff and row.listPart == "Buffs" and part.key == "Buffs") then
                                owner, found = part, row
                            end
                        elseif not (row.opens and found and found.opens)
                            and not (requestedId and not requestedKey and not kind) then
                            found = nil
                        end
                    end
                end
            end
        end
    end
    if not found and not rank and prerequisite then
        local ui = Pilot.Open(tab, prerequisite.key)
        if ui and ui.inspectedKey == prerequisite.key then
            for _, row in ipairs(prerequisite.settings) do
                if row.control and (row.control:find(".setup.aura-type", 1, true) or row.control:find(".unit.castbar.enabled", 1, true)) then
                    ui:Reveal(tab, prerequisite.key, row)
                    break
                end
            end
            return false, "prerequisite"
        end
    end
    if not found and not exact.controlId and exact.sectionId then
        for _, part in ipairs(parts) do
            for _, row in ipairs(part.pending or part.settings) do
                if row.page == page and row.section == exact.sectionId then
                    local ui = groups[scope] and M.GroupEditor.Open(tab, part.key) or Pilot.Open(tab, part.key)
                    return RevealSection(ui, part, row)
                end
            end
        end
    end
    if not found then return false end
    return RevealFound(page, scope, tab, owner, found, requestedId, requestedKey, control)
end

function Pilot.RevealResult(page, exact)
    return M.NavigateMenu(RevealResult, page, exact)
end

-- Old bookmarks keep their control IDs. A unit page's hidden build registers the link; it leads to the editor's visible Copy button.
function Pilot.RegisterCopyLink(page)
    local unit = MSUF.History.UnitByPage[page]
    if not unit then return end
    local id = "menu2." .. page .. ".unit.copy.open"
    local function OpenCopy()
        if M.BlockCombatAction() then return false end
        local ui = Pilot.Open(unit)
        if not (ui and ui.headerAction and ui.headerAction:IsVisible()) then return false end
        ui.headerAction:Click("LeftButton")
        return true
    end
    M.RegisterVirtualRuntimeControl({
        pageKey = page, controlId = id, identityKey = id, controlPath = id:gsub("%.", "/"),
        kind = "button", label = M.Tr("Copy to settings"),
        classification = "ephemeral", searchIndexed = true, historyMode = "none",
        command = { kind = "button", set = OpenCopy, historyMode = "none", blockCombat = M.BlockCombatAction },
    }, "editor-copy")
end
