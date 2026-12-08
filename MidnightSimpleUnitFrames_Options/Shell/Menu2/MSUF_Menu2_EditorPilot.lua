-- Editor selection stays local to the open menu session.
local _, MSUF = ...
local M = MSUF.MSUF2
local Pilot = {}
M.EditorPilot = Pilot
local pageKey = "uf_editor"
-- A new player wants their own frame first: Player > Health, not the shared layer.
local nextScope = "player"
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

-- The Class Resources page offers its quick setup the first time it opens. The editor shows that part without building the
-- page, so opening the part makes the same offer (MaybeOfferQuickSetup keeps the once-only flag).
function Pilot.PartOpened(part)
    if part.key == "Class resource" then M.ClassPowerPageParts.MaybeOfferQuickSetup() end
end

local function Flash(widget)
    if not widget or not widget.IsVisible or not widget:IsVisible() then return false end
    if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(widget, "info") end
    return true
end

Pilot.Flash = Flash

function Pilot.CreateToolFrame(ui, onBack)
    local frame = CreateFrame("Frame", nil, ui.body)
    frame:SetPoint("TOPLEFT", ui.previewColumn, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", -12, 0)
    local back = M.Theme.Button(frame, M.Tr("Back"), 74, 24)
    back:SetPoint("TOPLEFT", 10, -5)
    back:SetScript("OnClick", onBack)
    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", 8, -35)
    scroll:SetPoint("BOTTOMRIGHT", -16, 5)
    scroll:SetClipsChildren(true)
    M.Theme.StyleScrollFrame(scroll, scroll)
    return { frame = frame, scroll = scroll, back = back }
end

-- A tool row opens the tool its spec names (Specs/MSUF_Menu2_Specs_Tools.lua and the specs that declare kind = "tool").
function Pilot.OpenTool(ui, setting)
    if M.IsConfigCombatLocked() or not ui.body:IsVisible() then return false end
    return M.EditorSpecs.OpenTool(ui, setting)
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
local auraWorkspaceKinds = { unitAuraWorkspace = true, groupAuraWorkspace = true }
local function ScopeName(token)
    if not token then return end
    token = token:gsub("^gf_", "")
    if token == "shared" or token == "all frames" then return "all frames" end
    if groups[token] or M.editorSources["uf_" .. token] then return token end
end
-- A unit tab lists a row of this page under this saved key (the Target of Target inline text is copied onto the Target tab).
local function ListsKey(unit, page, key)
    local mod = M.EditorShell.Module("unitframes")
    for _, part in ipairs(mod and mod.adapter.Parts(unit) or {}) do
        for _, row in ipairs(part.settings) do
            if row.page == page and (row.savedKey == key or row.companionKey == key) then return true end
        end
    end
    return false
end
local function ResultScope(page, exact)
    local unit = page:match("^uf_(%a+)$")
    local groupPage = page:match("^gf_")
    local sharedPage = sharedAuras[page] or page == "opt_bars" or page == "opt_fonts" or page == "opt_castbar"
    if not unit and not groupPage and not sharedPage and page ~= "classpower" then return end
    local fixed = unit or sharedAuras[page] and "all frames" or page == "gf_priority" and "priority" or page == "classpower" and "player"
    local stored = ScopeName((exact.settingKey or ""):match("^([%a_]+)%."))
    if stored and unit and stored ~= unit and ListsKey(unit, page, exact.settingKey) then stored = nil end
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

function Pilot.ResultGroupLabel(page, exact)
    if not (page and exact and page:match("^gf_")) then return end
    local scope = ResultScope(page, exact)
    local labels = M.EditorShell.Module("groupframes").spec.scopeLabels
    return scope and labels[scope] and M.Tr(labels[scope])
end

local function RevealOpacityColor(scope, kind)
    local ui = Pilot.Open(scope)
    if not ui or not ui:SelectPart("Opacity", true, nil, "basics") then return false end
    ui.inspectorPanel:SetVerticalScroll(0)
    local heading = kind == "health" and "Health bar" or "Power bar"
    local link = ui.headingActions and ui.headingActions[heading]
    return Flash(link)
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
        ui:Reveal(scope, part.key, part.presence)
        ui.inspectorPanel:SetVerticalScroll(0)
        for _, button in ipairs(ui.actionButtons or {}) do
            if button:IsShown() and button.action and button.action.control == control then return Flash(button) end
        end
        -- A cold menu paints the selected indicator's actions in its first layout.
        return ui.body:GetWidth() < 200 and ui.inspectedSetting == part.presence
    end
    if control == "menu2.uf_" .. scope .. ".unit.status.selector" and kind == "menuTab" and not exact.settingKey then
        local first = M.UnitPage.StatusValues(scope)[1]
        local ui = first and Pilot.Open(scope, "status:" .. first.value)
        return ui and ui.inspectedKey == "status:" .. first.value or false
    end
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
    local status = RevealStatusRoute(scope, control, kind, exact)
    if status ~= nil then return status end
    if control:match("%.copy%.open$") then
        local unit = page:match("^uf_(%a+)$")
        local ui = unit and Pilot.Open(unit) or page:match("^gf_") and M.GroupEditor.Open(scope)
        return ui and Flash(ui.headerAction) or false
    end
    if page == "gf_priority" and (control:match("%.open_edit_mode$") or control:match("%.binding%.capture$")) then
        return Flash(M.GroupEditor.PriorityTarget(M.GroupEditor.Open("priority"), control))
    end
    -- The 7.0 spell card's add button is the "+" tile of the Spell indicators part's spell grid.
    if control == "menu2.gf_auras.group.spell.custom.add" then
        local ui = M.GroupEditor.Open(scope)
        return ui and M.AuraLists.OpenSetting(ui, { page = page, control = control }) or false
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
            if not row.ownLookCopy and (identity or not exact.controlId and exact.settingKey) and row.page == page
                and (not requestedKey or requestedKey == row.savedKey or requestedKey == row.companionKey)
                and (not mod.adapter.IsAvailable or mod.adapter.IsAvailable(row, tab)) then
                local viewMatch = kind and row.prepareKind == kind and row.prepareValue == viewValue
                local legacyTab = kind == "menuTab" and (exact.prepareValue == "basic" or exact.prepareValue == "advanced")
                local legacyMarker = row.status and (exact.settingKey and legacyTab
                    or exact.prepareKind == "unitStatusIndicator" and exact.prepareValue == row.status)
                if (not kind or viewMatch or legacyMarker or scopeSelectors[kind] or row.opens and auraWorkspaceKinds[kind])
                    and (exact.settingKey or not row.textSlot or row.textSlot == "center") then
                    local score = viewMatch and 1 or 0
                    -- A link row repeats on every part that offers it (Global Aura Appearance: the copies open different parts of All
                    -- frames, each one a button of its own part): a search result lands on the first copy, Buffs.
                    if not rank or rank < score then rank, owner, found = score, part, row
                    elseif rank == score and not (row.opens and found and found.opens) then found = nil end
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
    -- A color of the part's palette: the reveal flashed the palette's button (ui:Reveal).
    if ui.inPalette and ui.inPalette[found] then return ui.headerPalette ~= nil and ui.headerPalette:IsVisible() end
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
