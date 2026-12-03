local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Editor = {}
M.GroupEditor = Editor
local PAGE = "gf_editor"
local Sections = M.GroupEditorSections
local scopes, tabs, byScope = {}, {}, {}
for _, tab in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    scopes[#scopes + 1], tabs[#tabs + 1] = tab.value, tab
    byScope[tab.value] = tab.text
end
scopes[#scopes + 1] = "priority"
tabs[#tabs + 1] = { value = "priority", text = "Priority Frames" }
byScope.priority = "Priority Frames"
for _, id in ipairs({ "pets", "friendlyBoss" }) do
    if id == "pets" or MSUF.Client.SupportsUnit("boss1") then
        scopes[#scopes + 1], byScope[id] = id, Sections.Titles[id]
        tabs[#tabs + 1] = { value = id, text = Sections.Titles[id] }
    end
end

local masters = {
    ["Whole group"] = "enabled", Name = "showName", Power = "powerBarEnabled", Portrait = "portraitMode",
    ["Corner indicators"] = "ciEnabled", ["Range fade"] = "rangeFadeEnabled", ["Spell indicators"] = "spellIndicators.enabled",
    Auras = "auras.enabled", ["Name bar"] = "nameBarEnabled", Opacity = "opacityEnabled",
}
local lanes = { buff = "Buffs", debuff = "Debuffs", externals = "Externals" }
local subparts = {
    { "friendlyBoss", "Allied boss frames", "friendlyBossEnabled" }, { "pets", "Pet frames", "petsEnabled" },
    { "targets", "Member targets", "targetsEnabled" }, { "healerMana", "Healer mana bars", "healerManaEnabled" },
    { "dispelOverlay", "Dispel Overlay", "dispelOverlayEnabled" }, { "dispelSymbol", "Dispel Symbol", "dispelSymbolEnabled" },
    { "debuffStripe", "Debuff Stripe", "debuffStripeEnabled" }, { "groupBorder", "Group Border", "groupBorderEnabled" },
    { "hlFocus", "Focus Highlight", "hlFocusEnabled" }, { "bossTargetHighlight", "Boss target border", "bossTargetHighlightEnabled" },
    { "powerBarBorder", "Show power bar border", "powerBarBorderEnabled" },
    { "targetIndicator", "Target Highlight", "targetIndicator" }, { "groupNumber", "Group Number", "showGroupNumber" },
    { "hpText", "Health text", "showHPText" }, { "powerText", "Power text", "showPower" },
    { "buffCoverage", "Buff coverage", "buffCoverageEnabled" },
}
for _, sub in ipairs(subparts) do masters[sub[2]] = sub[3] end
local absorbParts = { positive = "Absorb (positive)", negative = "Absorb (negative)", heal = "Heal Prediction" }
local markerControls = {
    { "enabled", "selected.enabled", "toggle", "Enabled" }, { "size", "selected.size", "slider", "Size" },
    { "anchor", "selected.anchor", "dropdown", "Anchor" }, { "layer", "selected.layer.extended", "slider", "Layer" },
    { "iconStyle", "selected.iconstyle", "dropdown", "Indicator style" },
    { "customIcon", "selected.customicon", "dropdown", "Custom icon" }, { "anchor", "selected.reset", "button", "Reset selected" },
}
local function IsMarkerControl(control)
    local suffix = control:match("^menu2%.gf_indicators%.group%.status%.(.+)$")
    if not suffix then return false end
    for _, row in ipairs(markerControls) do if row[2] == suffix then return true end end
    return suffix == "advanced.reset"
end
local cachedParts = {}
local function Parts(scope)
    if cachedParts[scope] then return cachedParts[scope] end
    if Sections.Titles[scope] then
        local parts = Sections.Companions(scope, Parts)
        cachedParts[scope] = parts
        return parts
    end
    local parts, lookup, seen = {}, {}, {}
    local function Part(key, section)
        local part = lookup[key]
        if not part then
            part = { key = key, label = key, category = section, settings = {} }
            lookup[key], parts[#parts + 1] = part, part
        end
        return part
    end
    local prefix = "gf_" .. scope .. "."
    local barOverride, barOverridePart
    local statusFields = {}
    if scope ~= "priority" then
        for _, status in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
            for _, field in ipairs({ "enabled", "iconStyle", "size", "anchor", "x", "y", "layer", "customIcon" }) do
                if status[field] then statusFields[prefix .. status[field]] = status end
            end
        end
    end
    local function Add(part, row, status)
        local id = row.control .. "\031" .. row.key .. "\031" .. (row.prepareValue or "")
        if seen[id] then return end
        seen[id] = true
        local setting = { key = id, control = row.control, savedKey = row.key, page = row.page, section = row.section,
            prepareKind = row.prepareKind, prepareValue = row.prepareValue, label = row.label, kind = row.kind,
            basics = row.basics, group = row.group, status = status, color = row.kind == "color",
            previewSize = status and status.size and row.key == prefix .. status.size or row.key == prefix .. "groupNumberSize",
            layer = row.geometry == "layer" or row.group == "layer", aliases = row.aliases }
        part.settings[#part.settings + 1] = setting
        M.UnitEditorRows.AddTextSlots(part, setting)
        if row.kind == "toggle" and (row.key == prefix .. (masters[part.key] or "") or status and row.key == prefix .. status.enabled
            or part.lane and row.key == prefix .. "auras." .. part.lane .. ".enabled") then part.presence = setting end
        return setting
    end
    for _, source in ipairs(M.EditorCatalog.Scope("Party/Raid", scope)) do
        for _, group in ipairs(source.groups) do
            for _, row in ipairs(group.rows) do
                local lane = source.id == "Auras" and row.key:match("^gf_[^.]+%.auras%.([^.]+)%.")
                if source.id == "Auras" and not lanes[lane] then lane = row.control:match("%.lane%.([a-z]+)%.") end
                local toggleLane = row.control:match("%.group%-workspace%.lane%.([a-z]+)%.enabled$")
                if lanes[toggleLane] then lane, row.key = toggleLane, prefix .. "auras." .. toggleLane .. ".enabled" end
                if row.prepareKind == "groupAuraWorkspace" or row.prepareKind == "groupStatus" then
                    row.prepareValue = row.prepareValue:gsub("^[^_]+_", scope .. "_")
                end
                local status = source.id == "Status icons" and statusFields[row.key]
                local key = status and status.text or lanes[lane] or source.id
                local field = row.key:sub(#prefix + 1)
                for _, sub in ipairs(subparts) do
                    if field == sub[3] or field:sub(1, #sub[1]) == sub[1] then key = sub[2] break end
                end
                local absorb = row.prepareKind == "barsAbsorbTab" and absorbParts[row.prepareValue]
                if absorb then key = absorb end
                key = Sections.Destination(scope, key, field, row)
                local part = Part(key, key ~= source.id and source.id or nil)
                if absorb then part.absorb = true end

                if lanes[lane] then part.lane = lane end
                row.group = group.id
                if not IsMarkerControl(row.control) then
                    local setting = Add(part, row, status)
                    if setting and absorb and row.control:match("%.enabled$") then
                        if row.prepareValue == "positive" then
                            setting.companionKey, setting.savedKey = setting.savedKey, prefix .. "enableAbsorbBar"
                        end
                        part.presence = setting
                    end
                    if setting and row.control == "menu2.opt.bars.global.scope.override.enabled" then
                        setting.overrideSwitch = "hlOverride"
                        barOverride, barOverridePart = setting, part
                    end
                end
            end
        end
    end
    if scope ~= "priority" then
        for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
            local part = Part(spec.text, "Status icons")
            local controlPrefix = "menu2.gf_indicators.group.status."
            for _, item in ipairs(markerControls) do
                local field, suffix, kind, label = unpack(item)
                if spec[field] and (field ~= "iconStyle" or M.GroupPage.StatusIconStyleAvailable(spec, scope)) then
                    Add(part, { key = prefix .. spec[field], control = controlPrefix .. suffix, page = "gf_indicators",
                        section = "sicons", prepareKind = "groupStatus", prepareValue = scope .. "_" .. spec.value,
                        kind = kind, label = label, basics = field == "enabled", group = field,
                        aliases = field == "enabled" and { controlPrefix .. "indicator." .. scope .. "." .. spec.value:lower() }
                            or kind == "button" and { controlPrefix .. "advanced.reset" } or nil }, spec)
                end
            end
        end
    end
    M.GroupFrameAppearance.Add(scope, function(name, row) Add(Part(name), row) end)
    local opacity = lookup.Opacity
    if opacity then
        Add(opacity, { control = "menu2.gf_layout.group.field.opacityenabled", key = prefix .. "opacityEnabled",
            page = "gf_layout", section = "transparency", label = "Opacity", kind = "toggle", group = "shown" })
        opacity.presence.factoryValue = true
        for _, row in ipairs(opacity.settings) do row.opacityControl = row ~= opacity.presence end
    end
    for index = #parts, 1, -1 do
        local part = parts[index]
        if part.absorb or part.key == "Textures" or part.key == "Frame Outline" then
            part.barOverride, part.barOverridePart = barOverride, barOverridePart
        end
        if Sections.TakeCompanion(part, scope) then table.remove(parts, index) end
        Sections.Prepare(part, scope)
    end
    M.AuraLists.AddPart(parts, scope)
    if parts[#parts] and parts[#parts].key == "Aura lists" then parts[#parts].utility = true end
    cachedParts[scope] = parts
    return parts
end

local function InView(scope, setting, fn, ...)
    local previousScope, previousStatus, previousText = M.editorGroupScope, M.editorGroupStatus, M.editorTextSlot
    scope = setting.groupOwner or scope
    M.editorTextSlot = setting.textSlot
    local previousLane, previousTool = M.editorGroupAuraLane, M.editorGroupAuraTool
    local previousBars, previousFonts = M.editorBarsScope, M.editorFontScope
    M.editorGroupScope = scope ~= "priority" and scope or nil
    M.editorGroupStatus = setting.status
    if setting.page == "opt_bars" then M.editorBarsScope = "gf_" .. scope end
    if setting.page == "opt_fonts" then M.editorFontScope = "gf_" .. scope end
    if setting.prepareKind == "groupAuraWorkspace" then
        M.editorGroupAuraLane, M.editorGroupAuraTool = setting.prepareValue:match("^[^_]+_([^_]+)_(.+)$")
    end
    local a, b, c, d
    local function Run(...) a, b, c, d = fn(...) end
    local function Restore()
        M.editorGroupScope, M.editorGroupStatus, M.editorTextSlot = previousScope, previousStatus, previousText
        M.editorGroupAuraLane, M.editorGroupAuraTool = previousLane, previousTool
        M.editorBarsScope, M.editorFontScope = previousBars, previousFonts
    end
    if MSUF.RunLabeledStep("group editor native view", Run, Restore, ...) then return a, b, c, d end
end

local function Source(setting)
    if setting.kind == "button" and not setting.status or setting.kind == "dragrow" or setting.page == "opt_colors" then return end
    local entry = M.BuildPageEntry(setting.page, "editor")
    if not entry then return end
    local prepare = entry.editorSections and entry.editorSections[setting.section]
    if prepare then prepare() end
    local section = entry.sections and entry.sections[setting.section]
    if section then W.EnsureSectionContent(section) end
    if setting.page:match("^gf_") and setting.page ~= "gf_priority" then
        local gate = entry._msuf2FrameGate
        local enabled = M.GroupPage.Bool(M.GroupPage.CurrentScope(), "enabled", false)
        if not gate or gate.enabled ~= enabled then M.GroupPage.ApplyScopeEnabledGate(entry.context) end
    end
    local record = M.RuntimeControlCatalog.Get(setting.control)
    local widget = section and section.appearanceWidgets and section.appearanceWidgets[setting.control]
    if not widget and record and record.pageKey == setting.page then widget = record.widget end
    if not widget or widget._msuf2VirtualRuntimeControl then return end
    if section and section.RefreshEditorFeature then section.RefreshEditorFeature() end
    if setting.status and section and section.RefreshEditorStatus then section.RefreshEditorStatus() end
    if setting.status and setting.kind == "button" and widget._msuf2ControlSchema.action then return widget, entry end
    if not M.EditorRows.CanBuild(widget) then return end
    local holder = widget
    while holder and holder ~= entry.wrapper do holder = holder:GetParent() end
    if not holder then return end
    local schema = widget._msuf2ControlSchema
    local path = setting.savedKey
    if setting.control == "menu2.gf_indicators.group.corner.editor.color" then
        path = "gf_" .. M.GroupPage.CurrentScope() .. ".ciCustom" .. (M.gfCornerSlotSelection or "TL") .. ".r"
    end
    if not schema or not schema.setting or not M.ControlSchema.MatchesWrite(schema, path) then return end
    -- Other selectors continuously rebind a physical widget. Their own page handles preparation and focus.
    local kind = setting.prepareKind
    local marker = setting.savedKey:match("^gf_[^.]+%.(.+)$")
    local fixedField = marker and setting.control:lower():match("%.field%.(.+)$") == marker:lower()
    local powerText = setting.control == "menu2.gf_layout.group.text.power.show"
    if kind and not setting.textSlot and not fixedField and not powerText and kind ~= "groupScope" and kind ~= "barsScope" and kind ~= "fontScope"
        and kind ~= "groupAuraWorkspace" and not setting.status and type(schema.setting) ~= "string" then return end
    if not widget:IsShown() then return end
    return widget, entry
end

function Editor.PriorityTarget(ui, control)
    local tools = ui and ui.priorityTools
    if not tools or not tools:IsVisible() then return end
    if control:match("%.open_edit_mode$") then return tools.editMode end
    if control:match("%.binding%.capture$") then return tools.binding end
    local pins = tools.pins
    if control:match("%.pins%.clear_all$") then return pins.clearPins:IsVisible() and pins.clearPins or pins.emptyPins end
    local index, action = control:match("%.pins%.row%.(%d+)%.([%w_]+)$")
    local row = pins.rows[tonumber(index)]
    if row and row[action] then return row[action]:IsVisible() and row[action] or pins.status end
end

local function BuildRow(parent, setting, ui, width)
    local scope = ui.scope
    if setting.page == "opt_bars" or setting.page == "opt_colors" or setting.page == "opt_fonts" then
        return M.UnitEditorRows.BuildRow(parent, setting, ui, width, "gf_" .. scope)
    end
    local function Invoke(fn, ...) return InView(scope, setting, fn, ...) end
    local old, entry = Invoke(Source, setting)
    local widget, holder
    if old then
        local building = true
        local function Valid() return M.cache[setting.page] == entry and not entry._msuf2Invalidated end
        local function Active()
            return building or M.activeKey == PAGE and ui.scope == scope and holder and holder:IsVisible() and Valid()
                and (not setting.groupOwner or ui.inspectedKey == setting.groupOwner)
        end
        local ctx = { key = setting.page, refreshers = {} }
        ctx.afterNativeWrite = function()
            ui:RefreshSelection()
            if setting.groupOwner then ui.mod.adapter.Select(ui, ui.partByKey[setting.groupOwner]) end
            if ui.prioritySample and ui.prioritySample:IsVisible() then ui.prioritySample:Refresh() end
        end
        local section = entry.sections[setting.section]
        if section then
            local refresh = setting.status and section.RefreshEditorStatus or section.RefreshEditorFeature
            if refresh then ctx.refreshNativeGate = function() Invoke(refresh) end end
        end
        if setting.kind == "button" then
            widget, holder = M.UnitEditorRows.ActionRow(old, setting, parent, width, Active, Invoke)
        else
            local canWrite = setting.opacityControl and function() return M.GroupPage.Bool(scope, "opacityEnabled", true) end
            widget, holder = M.EditorRows.BuildRow(parent, { context = ctx, widget = old, width = width,
                isActive = Active, invoke = Invoke, canWrite = canWrite })
        end
        if setting.textSlot then M.Theme.SetTranslatedText(widget._msuf2Label or widget._msuf2Title, setting.label) end
        local function Refresh()
            if Active() then for _, refresh in ipairs(ctx.refreshers) do Invoke(refresh) end end
        end
        Refresh()
        building = false
        holder:SetScript("OnShow", Refresh)
        holder.EditorSourceValid, holder.RefreshEditorRow = Valid, Refresh
    else
        widget, holder = M.EditorPilot.ToolRow(parent, setting, width, ui)
    end
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = widget, widget
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = widget end
    return widget, holder
end

local adapter = { Parts = Parts, BuildRow = BuildRow }
function adapter.PaletteSource(setting, scope)
    if setting.page == "opt_bars" or setting.page == "opt_colors" or setting.page == "opt_fonts" then
        return M.UnitEditorRows.ResolveReset(setting, "gf_" .. scope)
    end
    local function Invoke(fn, ...) return InView(scope, setting, fn, ...) end
    local widget, entry = Invoke(Source, setting)
    return widget, Invoke, entry
end
function adapter.ScopeTabs() return tabs end
function adapter.AppliesTo(part) return part.companion and part.label or nil end
local lastOwner = "party"
local function IsGroupOwner(scope)
    return byScope[scope] and scope ~= "priority" and not Sections.Titles[scope]
end
function adapter.DefaultPart(scope) return Sections.Titles[scope] and lastOwner or "Whole group" end
function adapter.GroupOrder(scope) return Sections.Titles[scope] and {} or Sections.Order end
function adapter.DefaultFolded(group, scope)
    return not Sections.Titles[scope] and group ~= "Frame"
end
function adapter.PartGroup(part) return part.category or part.key end
function adapter.Presence(part, scope)
    local s = part.presence
    if not s then return end
    if scope == "priority" then return M.GroupPage.GF().GetPriorityConf().enabled == true end
    if part.absorb then return M.UnitEditorRows.ReadPresence(s, "gf_" .. scope) end
    if part.lane then return M.GroupPage.AuraLaneEnabled(scope, part.lane) end
    if part.key == "Power text" then return M.GroupPage.GF().IsPowerTextEnabled(scope) end
    scope = part.owner or scope
    local path = s.savedKey:sub(#scope + 5)
    local root, child = path:match("^([^.]+)%.([^.]+)$")
    if root then
        local node = M.GroupPage.Val(scope, root)
        if part.key == "Auras" then return not node or node.enabled ~= false end
        return node and node[child] == true or false
    end
    local value = M.GroupPage.Val(scope, path)
    if path == "opacityEnabled" then return value ~= false end
    if path == "portraitMode" then return value ~= nil and value ~= "OFF" end
    return value == true
end
function adapter.CanToggle(part, scope)
    if part.companion then return M.GroupPage.Bool(part.owner, "enabled", false) end
    return not part.absorb or M.UnitEditorRows.PresenceEnabled(part.presence, "gf_" .. scope)
end
function adapter.SetPresence(part, scope, value)
    local s = part.presence
    if not s or M.activeKey ~= PAGE or M.IsConfigCombatLocked() then return false end
    local ui = M.cache[PAGE].editorUI
    if ui.scope ~= scope or ui.partByKey[part.key] ~= part then return false end
    if part.absorb then return M.UnitEditorRows.SetPresence(s, "gf_" .. scope, value) end
    return InView(scope, s, function()
        local w = Source(s)
        local action = w and w._msuf2CommandAction
        if not action or action.kind ~= "toggle" or not w:IsEnabled() or w._msuf2AppliedEnabled == false then return false end
        if (action.get() and true or false) ~= value then w:Click("LeftButton") end
        return (action.get() and true or false) == value
    end)
end
function adapter.BindPresence(ui, part, check)
    local setting, scope = part.presence, ui.scope
    local native
    if part.absorb then native = M.UnitEditorRows.ResolveReset(setting, "gf_" .. scope)
    elseif setting then native = InView(scope, setting, Source, setting) end
    if not native then return end
    local function Active()
        local hit = check:GetParent().hit
        return M.activeKey == PAGE and ui.scope == scope and check:IsVisible() and hit and hit.part == part and not hit.setting
    end
    local action, schema = {}, {}
    for k, v in pairs(native._msuf2CommandAction) do action[k] = v end
    for k, v in pairs(native._msuf2ControlSchema) do schema[k] = v end
    function action.get() if Active() then return adapter.Presence(part, scope) end end
    function action.set(v) if Active() then return adapter.SetPresence(part, scope, v == true) end end
    if schema.owner == native then schema.owner = check end
    check._msuf2CommandAction, check._msuf2ControlSchema = action, schema
    M.ControlSchema.SetSetting(check, schema.setting)
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = check, check
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = check end
    return check
end
function adapter.Actions(part, scope, ui)
    if part.key == "Whole group" then
        local colors = {}
        for _, name in ipairs({ "Whole group", "Health", "Frame Outline" }) do
            for _, row in ipairs(ui.partByKey[name] and ui.partByKey[name].settings or {}) do
                if row.color and (name == "Whole group" or row.control == "menu2.opt.colors.advanced.group.frame.health.color"
                    or name == "Frame Outline") then colors[#colors + 1] = row end
            end
        end
        return { M.EditorRows.PartPalette(ui, part, colors) }
    end
    if scope == "priority" and part.key == "Frame Outline" and MSUF.GF.GetPriorityConf().barOutlineColor ~= nil then
        return { { label = "Reset color", click = function()
            M.GroupFrameAppearance.SetPriorityOption(ui.ctx, "barOutlineColor", nil, "Frame Outline Color")
            ui:RefreshSelection()
            if ui.prioritySample and ui.prioritySample:IsVisible() then ui.prioritySample:Refresh() end
        end } }
    end
    if part.companion and not adapter.CanToggle(part, scope) then
        return { note = "Enable the group to use these frames.",
            { label = part.label, click = function() Editor.Open(part.owner, "Whole group") end } }
    end
    if (part.key == "Textures" or part.key == "Frame Outline") and part.barOverride and not M.GroupPage.Bool(scope, "hlOverride", false) then
        return { { label = "Own bar settings", click = function() ui:Reveal(scope, part.barOverridePart.key, part.barOverride) end } }
    end
    if part.absorb and part.barOverride and not adapter.CanToggle(part, scope) then
        return { note = "Uses All frames look",
            { label = "Own bar settings", click = function() ui:Reveal(scope, part.barOverridePart.key, part.barOverride) end },
            { label = "Edit in All frames", click = function()
                local shared = M.EditorPilot.Open("all frames", "Absorb and heal prediction")
                local partKey = "Absorb and heal prediction"
                for _, row in ipairs(shared.partByKey[partKey].settings) do
                    if row.control == part.presence.control then shared:Reveal("all frames", partKey, row) break end
                end
            end } }
    end
    if M.AuraLists.Supports(scope, part.key) then
        return { M.AuraLists.Action(scope, part.key) }
    end
end
function adapter.HeaderAction(scope, ui)
    if scope == "priority" or Sections.Titles[scope] then return end
    return { label = M.Format("Copy %s to…", M.Tr(byScope[scope])), localizedLabel = true, click = function(button)
        if M.BlockCombatAction() then return end
        M.gfCopyScopes = M.gfCopyScopes or M.GroupPage.NewGFCopyScopes()
        ui.groupCopy = ui.groupCopy or M.GroupPage.NewScopeCopyPopup(ui.ctx, button)
        ui.groupCopy.Show(button)
    end }
end
local function FitPriority(ui)
    local width = ui.groupHost:GetWidth()
    if not ui.priorityTools or not width or width <= 0 or ui.scope ~= "priority" then return end
    local scale = math.min(1, width / ui.priorityWidth)
    ui.priorityTools:SetScale(scale)
    M.EditorShell.PreviewHeight(ui, math.ceil(ui.priorityHeight * scale))
end
local textHandles = { ["Health text"] = { "hpGroup", "hpLeft", "hpCenter", "hpRight" },
    ["Power text"] = { "powerGroup", "powerLeft", "powerCenter", "powerRight" } }
local textParts = {}
for part, handles in pairs(textHandles) do for _, key in ipairs(handles) do textParts[key] = part end end
-- The native group page owns a full-width toolbar. In the editor its original buttons share a
-- column with two neighbouring panels. Reflow those buttons while leaving the scene and input handlers intact.
local function FitGroupTools(box)
    local width = math.floor((box:GetWidth() or 0) + 0.5)
    if width < 100 or width == box._editorChromeWidth then return end
    box._editorChromeWidth = width
    local narrow = width < 650
    local bar, stage, layers = box._msuf2SelectionBar, box._stage, box._layers
    local button = M.GroupPreviewChrome.EnsureLayersButton(box)
    local wasOpen = box._msuf2LayerPopoverWidth and layers:IsShown()
    box._hint:SetWordWrap(false)
    box._hint:SetPoint("RIGHT", box, "RIGHT", -12, 0)
    box._hint:SetShown(not narrow)
    box._title:SetWidth(narrow and math.max(60, width - button:GetWidth() - 34) or 205)
    box._title:SetJustifyH("LEFT")
    box._title:SetWordWrap(false)
    button:SetShown(narrow)
    if narrow then
        button:ClearAllPoints()
        button:SetPoint("TOPRIGHT", box, "TOPRIGHT", -10, -5)
        layers:ClearAllPoints()
        layers:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
        layers:SetFrameLevel(stage:GetFrameLevel() + 100)
        box._msuf2LayerRailHeader:Hide()
        box._msuf2LayerPopoverWidth = math.min(268, width - 24)
        box:LayoutLayerRail(box._msuf2LayerPopoverWidth)
        layers:SetShown(wasOpen == true)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 12, 12)
        bar:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -12, 12)
        stage:ClearAllPoints()
        stage:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -32)
        stage:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 6)
    else
        box._msuf2LayerPopoverWidth = nil
        box:ApplyDockedPreviewLayout(12)
    end
    bar.editorNarrow = narrow
    bar:LayoutFields()
    if bar.quick then bar.quick.label:SetWidth(narrow and math.max(36, math.min(132, width - 315)) or 132) end
    local role, animation, zoom, picker = box._previewRoleButton, box._previewAnimationButton, box._zoomBar, box._msuf2ElementPicker
    local wrapTools = width < role:GetWidth() + animation:GetWidth() + zoom:GetWidth() + 56
    animation:ClearAllPoints()
    role:ClearAllPoints()
    if wrapTools then
        role:SetPoint("TOPLEFT", stage, "TOPLEFT", 8, -38)
        animation:SetPoint("LEFT", role, "RIGHT", 6, 0)
    else
        animation:SetPoint("RIGHT", zoom, "LEFT", -6, 0)
        role:SetPoint("RIGHT", animation, "LEFT", -6, 0)
    end
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", stage, "TOPLEFT", 8, wrapTools and -66 or -38)
end
local function HideCompanion(ui)
    if ui.companionHost then
        M.GroupPage.GF().HideAdditionalPreview(ui.companionHost)
        ui.companionHost:Hide()
    end
end
local companionPreview = { position = false, sampleCount = 8, showDisabled = true }
local function ShowCompanion(ui, scope, owner)
    if not ui.groupHost then return end
    if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
    if ui.priorityTools then ui.priorityTools:Hide() M.EditorShell.PreviewHeight(ui, 0) end
    if not ui.companionHost then
        local host = CreateFrame("Frame", nil, ui.groupHost)
        host:SetAllPoints(ui.groupHost)
        host:SetClipsChildren(true)
        host:HookScript("OnSizeChanged", function()
            if host:IsVisible() and Sections.Titles[ui.scope] then ShowCompanion(ui, ui.scope, Editor.CurrentScope()) end
        end)
        ui.companionHost = host
    end
    local host, gf = ui.companionHost, M.GroupPage.GF()
    host:Show()
    if host.prefix ~= scope then gf.HideAdditionalPreview(host) end
    host.prefix = scope
    local sample, spec = gf.RenderAdditionalPreview(host, owner, scope, owner == "party" and 5 or 10, companionPreview)
    if sample then
        local fit = math.min((host:GetWidth()-20) / spec.totalWidth, (host:GetHeight()-20) / spec.totalHeight)
        sample:SetScale(math.max(.1, math.min(1, fit)))
        sample:ClearAllPoints()
        sample:SetPoint("CENTER", host, "CENTER")
    end
end
local function ShowPreview(ui)
    if not ui.groupHost then return end
    if ui.scope == "priority" and (ui.inspectedKey == "Textures" or ui.inspectedKey == "Frame Outline") then
        HideCompanion(ui)
        if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
        if ui.priorityTools then ui.priorityTools:Hide() end
        M.EditorShell.PreviewHeight(ui, 0)
        return M.GroupFrameAppearance.ShowSample(ui)
    end
    if ui.prioritySample then ui.prioritySample:Hide() end
    if Sections.Titles[ui.scope] then return ShowCompanion(ui, ui.scope, Editor.CurrentScope()) end
    HideCompanion(ui)
    if ui.scope == "priority" then
        if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
        if not ui.priorityTools then
            ui.priorityTools, ui.priorityWidth, ui.priorityHeight = M.GroupPage.BuildEditorPriorityTools(ui.ctx, ui.groupHost)
            ui.groupHost:HookScript("OnSizeChanged", function() FitPriority(ui) end)
        end
        ui.priorityTools:Show()
        FitPriority(ui)
        return
    end
    if ui.priorityTools then ui.priorityTools:Hide() M.EditorShell.PreviewHeight(ui, 0) end
    if not ui.groupBox then
        ui.groupBox = M.GroupPreview.CreateNative(ui.groupHost, ui.ctx)
        ui.groupBox:SetAllPoints(ui.groupHost)
        ui.groupBox:SetClipsChildren(true)
        ui.groupBox:HookScript("OnSizeChanged", FitGroupTools)
        local box = ui.groupBox
        local function ReflowOpenLayers()
            if box._msuf2LayerPopoverWidth and box._layers:IsVisible() then box:LayoutLayerRail(box._msuf2LayerPopoverWidth) end
        end
        box._layers:HookScript("OnShow", ReflowOpenLayers)
        for _, chip in ipairs(box._layerButtons) do
            if chip._layerKey == "portrait" then
                chip:HookScript("OnShow", ReflowOpenLayers)
                chip:HookScript("OnHide", ReflowOpenLayers)
            end
        end
        M.GroupPreview.RegisterNative(ui.groupBox, ui.ctx)
        ui.groupBox._msufGFPreviewHostShown = function() return not Sections.Titles[ui.scope] and ui.scope ~= "priority" and ui.groupHost:IsVisible() end
    end
    M.EditorPreview.Attach(ui.groupBox, ui.scope, function(tab, part, handle)
        if ui.scope ~= tab then return false end
        if handle._statusSpec then part = handle._statusSpec.text
        elseif handle._key == "external" then part = lanes.externals
        else part = textParts[handle._key] or lanes[handle._key] or part end
        return ui:SelectPart(part, false)
    end)
    ui.groupBox:Show()
    FitGroupTools(ui.groupBox)
    ui.groupBox:RequestRefresh("GROUP_EDITOR_SCOPE")
end
function adapter.OnShow(ui)
    if not M.AuraLists.Select(ui, ui.partByKey[ui.inspectedKey]) then ShowPreview(ui) end
end
function adapter.OnScope(scope, ui)
    if IsGroupOwner(scope) then lastOwner = scope end
    if ui and ui.groupBox then ui.groupBox._msuf2SelectionBar.inspectedStatus = nil end
    M.AuraLists.Hide(ui)
    if ui.groupCopy then ui.groupCopy.Hide() end
    if ui.groupHost and ui.groupHost:IsVisible() then ShowPreview(ui) end
end
function adapter.OnHide(ui)
    if ui.prioritySample then ui.prioritySample:Hide() end
    HideCompanion(ui)
    M.AuraLists.Hide(ui)
    if ui.groupCopy then ui.groupCopy.Hide() end
    if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
    if ui.priorityTools then ui.priorityTools:Hide() end
end
function adapter.PreviewField(ui, _, setting)
    local box = ui.groupBox
    if setting.previewSize and box and box:IsVisible() then
        return box._handles["status_" .. (setting.status and setting.status.value or "showGroupNumber")]
    end
end
function adapter.FocusSetting(ui, part, setting)
    local handle = adapter.PreviewField(ui, part, setting)
    if handle then return M.PreviewSelectionBar.InspectStatus(ui.groupBox, handle, true) end
end
function adapter.Select(ui, part)
    if ui.scope == "priority" then return ShowPreview(ui) end
    if part.companion then return ShowCompanion(ui, part.companion, part.owner) end
    if M.AuraLists.Select(ui, part) then return end
    local box = ui.groupBox
    if not box or not box:IsVisible() or M.IsConfigCombatLocked() then return end
    box._msuf2SelectionBar.inspectedStatus = nil
    local status = part.presence and part.presence.status
    local key = status and "status_" .. status.value or part.key == "Group Number" and "status_showGroupNumber"
        or part.lane == "externals" and "external" or part.lane
    local handle = key and box._handles[key]
    if handle and handle._statusSpec and M.PreviewSelectionBar.InspectStatus(box, handle) then return end
    for _, textKey in ipairs(textHandles[part.key] or {}) do
        local candidate = box._handles[textKey]
        if candidate and candidate:IsShown() and candidate._msufPlaced ~= false then handle = candidate break end
    end
    if handle and handle:IsShown() and handle._msufPlaced ~= false then M.PreviewSelectionBar.SelectHandle(box, handle)
    else M.EditorPreview.SelectPart(ui.scope, part.key) end
end

M.EditorShell.Register("groupframes", { scopes = scopes, scopeLabels = byScope, global = "Whole group" }, adapter)
local nextScope = "party"
function Editor.CurrentScope()
    local ui = M.cache[PAGE] and M.cache[PAGE].editorUI
    local scope = ui and ui.scope or nextScope
    if Sections.Titles[scope] then
        local part = ui and ui.partByKey and ui.partByKey[ui.inspectedKey]
        return part and part.companion == scope and part.owner or lastOwner
    end
    return scope ~= "priority" and scope or nil
end
local function Build(ctx)
    if ctx.hiddenBuild then return end
    if IsGroupOwner(nextScope) then lastOwner = nextScope end
    local ui = M.EditorShell.Attach(ctx, { module = "groupframes", scope = nextScope, title = "Group Frames",
        preview = function(editor, parent)
            editor.groupHost = CreateFrame("Frame", nil, parent)
            return { frame = editor.groupHost }
        end })
    ctx.entry.editorUI = ui
    M.TrackRefresh(ctx, function()
        if M.activeKey == PAGE and ui.groupHost:IsVisible() then
            if Sections.Titles[ui.scope] then ShowCompanion(ui, ui.scope, Editor.CurrentScope())
            elseif ui.scope == "priority" then
                if not ui.priorityTools or not ui.priorityTools:IsVisible() then adapter.OnShow(ui) end
            elseif ui.groupBox and ui.groupBox:IsVisible() then ui.groupBox:RequestRefresh("GROUP_EDITOR_SETTINGS")
            else adapter.OnShow(ui) end
        end
    end)
end
M.RegisterPage(PAGE, { title = "Group Frames", build = Build, refreshInPlace = true })
function Editor.ResolveCompanion(owner, page, exact)
    return Sections.Resolve(owner, page, exact, Parts)
end
function Editor.Open(scope, part)
    local companion = Sections.CompanionKeys[part]
    if companion then
        local owner = scope or Editor.CurrentScope() or lastOwner
        if not byScope[companion] or not IsGroupOwner(owner) then return false end
        scope, part = companion, owner
    end
    if M.BlockCombatAction() then return false end
    local current = M.cache[PAGE] and M.cache[PAGE].editorUI
    if not scope and current then scope = part and Editor.CurrentScope() or current.scope end
    nextScope = byScope[scope] and scope or byScope[M.gfScope] and M.gfScope or "party"
    if not M.SelectPage(PAGE) then return false end
    local ui = M.cache[PAGE].editorUI
    if ui.scope ~= nextScope then ui:SetScope(nextScope) end
    if part then ui:SelectPart(part, true) end
    return ui
end
