local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local Lists = {}
M.AuraLists = Lists

local scope, lane, owner = "player", "buff", nil
local groups = { party = true, raid = true, mythicraid = true }
local listed = { player = true, target = true, focus = true, pet = true, boss = true, arena = true,
    party = true, raid = true, mythicraid = true }
local partLanes = { Buffs = "buff", Debuffs = "debuff", ["Defensive Buffs"] = "custom4",
    ["Dots on target"] = "custom4", ["Spell indicators"] = "spells", ["Spell Indicators"] = "spells" }

local function Supported(unit)
    if not listed[unit] then return false end
    if groups[unit] then return MSUF.Client.SupportsGroupKind(unit) end
    return M.AurasParts and M.AurasParts.Model.UnitSupported(unit) and M.SupportsFrameScope(unit)
end

local function Choices(unit)
    local values = { { value = "buff", text = "Buff Blacklist", part = "Buffs" },
        { value = "debuff", text = "Debuff Blacklist", part = "Debuffs" } }
    if groups[unit] then
        values[#values + 1] = { value = "spells", text = "Spell Indicators", part = "Spell indicators" }
    else
        local limit = M.AurasParts.Model.CustomContainerMax()
        for i = 1, math.min(3, limit) do
            values[#values + 1] = { value = "custom" .. i, text = "Custom " .. i, part = "Custom container " .. i }
        end
        if limit >= 4 and unit ~= "pet" then
            local part = unit == "player" and "Defensive Buffs" or "Dots on target"
            values[#values + 1] = { value = "custom4", text = part, part = part }
        end
    end
    return values
end

local function Choice(unit, value)
    local choices = Choices(unit)
    for _, choice in ipairs(choices) do
        if choice.value == value then return choice end
    end
    return choices[1]
end

function Lists.Supports(unit, part)
    if not Supported(unit) or type(part) ~= "string" then return false end
    if part == "Auras" or part == "Buffs" or part == "Debuffs" then return true end
    if groups[unit] then return partLanes[part] == "spells" end
    return part:match("^Custom container [1-3]$") ~= nil or (unit ~= "pet" and partLanes[part] == "custom4")
end

function Lists.CurrentGroupScope()
    if owner and lane == "spells" and groups[scope] then return scope end
end

function Lists.Action(unit, part)
    local selected = partLanes[part] or "buff"
    local slot = part:match("^Custom container ([1-3])$")
    local model = M.AurasParts.Model
    local count
    if unit ~= "all frames" and (slot or selected == "buff" or selected == "debuff") then
        if groups[unit] then
            count = model.GroupBlacklistCount(unit, selected)
        else
            local view = slot and "custom" .. slot .. "_whitelist" or selected .. "_blacklist"
            local read = M.UnitEditorAuraRows.Invoker({ page = "uf_" .. unit, prepareKind = "unitAuraWorkspace", prepareValue = view })
            if slot then count = read(model.CustomContainerSpellCount, unit, tonumber(slot))
            else count = read(model.BlacklistCount, unit, selected) end
        end
    end
    local label = M.TranslateText("Edit list")
    if count then label = label .. " (" .. count .. ")" end
    return { label = label, localizedLabel = true, click = function() Lists.Open(unit, part) end }
end

function Lists.AddPart(parts, unit)
    if Supported(unit) then parts[#parts + 1] = { key = "Aura lists", label = "Aura lists", category = "Auras", utility = not groups[unit], settings = {} } end
end

-- The width of the tool frame's scroll: the frame ends 12 before the body's edge and insets its scroll by
-- 8 and 16; one more unit stays inside the pixel-snapped scroll. Content built wider than that was shrunk
-- by FitList to a fractional scale, which cut "Buff Blacklist" and "Add spell".
local function PaneWidth(ui)
    local columns = ui.columns
    return columns and columns.inspectorX + columns.inspector - columns.previewX - 37 or ui.ctx.width - 210
end

local function FitList(ui)
    local entry = ui.auraListEntry
    if entry then
        local width = ui.auraListTool.scroll:GetWidth()
        entry.wrapper:SetScale(math.min(1, math.max(1, width) / entry.auraContentWidth))
    end
end

function Lists.Hide(ui)
    if not ui or not ui.auraListEntry then return end
    ui.auraListEntry.wrapper:Hide()
    ui.auraListTool.frame:Hide()
    ui.auraListEntry = nil
    ui.refreshEditorControls = true
    if owner == ui then owner = nil end
    ui.inspector:Show()
    ui.previewColumn:Show()
end

function Lists.RefreshEmbedded(ctx)
    if not (ctx and ctx.key == "aura_lists" and ctx.entry.editorSource) then return false end
    if owner and owner.auraListEntry == ctx.entry then M.RequestRefresh(ctx, "editor-aura-list") end
    return true
end

local function ShowList(ui)
    if not ui.previewColumn then return false end
    if owner and owner ~= ui then Lists.Hide(owner) end
    owner = ui
    local tool = ui.auraListTool
    if not tool then
        tool = M.EditorPilot.CreateToolFrame(ui, function()
            local key = ui.inspectedKey == "Aura lists" and Choice(ui.scope, lane).part or ui.inspectedKey
            ui:SelectPart(key, true, ui.inspectedSetting)
        end)
        ui.auraListTool = tool
        local title = M.Theme.Font(tool.frame, "GameFontNormal", "", M.Theme.colors.text, "section")
        title:SetPoint("LEFT", tool.back, "RIGHT", 12, 0)
        title:SetJustifyH("LEFT")
        title:SetWordWrap(false)
        tool.title = title
        local selector = W.Dropdown(tool.frame, "Container", function() return Choices(ui.scope) end, 168)
        selector:ClearAllPoints()
        selector:SetPoint("RIGHT", tool.frame, "TOPRIGHT", -16, -17)
        selector._msuf2Title:Hide()
        selector:SetOnValueChanged(function(value) Lists.Open(ui.scope, ui.inspectedKey, value) end)
        tool.selector = selector
        tool.scroll:HookScript("OnSizeChanged", function() FitList(ui) end)
        M.TrackRefresh(ui.ctx, function()
            if owner == ui and ui.auraListEntry and tool.frame:IsVisible() then M.RunEntryRefreshers(ui.auraListEntry) end
        end)
    end
    local scroll = tool.scroll
    local entry = M.BuildPageEntry("aura_lists", "editor")
    if not entry then return false end
    if ui.auraListEntry and ui.auraListEntry ~= entry then ui.auraListEntry.wrapper:Hide() end
    ui.auraListEntry = entry
    local part = ui.partByKey[ui.inspectedKey]
    local browse = part.key == "Aura lists" or part.key == "Auras"
    tool.selector:SetShown(browse)
    if browse then tool.selector:SetValue(lane) end
    local label = ui.mod.adapter.PartLabel and ui.mod.adapter.PartLabel(part, scope) or part.label
    M.Theme.SetTranslatedText(tool.title, M.Tr(ui.mod.spec.scopeLabels[scope]) .. "  ›  " .. M.Tr(label or part.key))
    tool.title:SetPoint("RIGHT", browse and tool.selector or tool.frame, browse and "LEFT" or "RIGHT", -12, 0)
    ui.inspector:Hide()
    ui.previewColumn:Hide()
    local frame = entry.wrapper
    if scroll:GetScrollChild() ~= frame then
        frame:SetParent(scroll)
        frame:ClearAllPoints()
        scroll:SetScrollChild(frame)
        scroll:SetVerticalScroll(0)
    end
    tool.frame:Show()
    FitList(ui)
    frame:Show()
    M.RunEntryRefreshers(entry, { force = true })
    return true
end

function Lists.Select(ui, part)
    if not part or part.key ~= "Aura lists" then Lists.Hide(ui) return false end
    if scope ~= ui.scope then scope, lane = ui.scope, "buff" end
    return ShowList(ui)
end

function Lists.Open(unit, part, tool)
    if M.BlockCombatAction() then return false end
    local current = M.activeKey == "gf_editor" and M.GroupEditor.CurrentScope()
        or M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope
    unit = unit or (Supported(current) and current) or scope
    if not Supported(unit) then return false end
    local container = part and part:match("^Custom container ([1-3])$")
    local selected = tool or partLanes[part] or (container and "custom" .. container) or (scope == unit and lane) or "buff"
    local open = groups[unit] and M.GroupEditor.Open or M.EditorPilot.Open
    local ui = open(unit)
    if not ui then return false end
    local choice = Choice(unit, selected)
    scope, lane = unit, choice.value
    local key = part or (tool and choice.part) or "Aura lists"
    if key == "Auras" and not ui.partByKey[key] then key = "Aura lists" end
    if key == "Spell Indicators" then key = "Spell indicators" end
    if ui.inspectedKey ~= key then
        if not ui:SelectPart(key, true) then return false end
        if key == "Aura lists" then return ui.auraListEntry ~= nil end
    end
    return ShowList(ui)
end

function Lists.OpenSetting(ui, setting)
    local lane
    local toolSelector = setting.control:match("%.group%-workspace%.lane%.%a+%.tool%-selector$")
        or setting.control:match("%.group%-workspace%.container%-selector$")
    if setting.page == "gf_auras" then
        if setting.control:find(".group.spell.", 1, true) or setting.savedKey and setting.savedKey:find("spellIndicators",1,true)
            and setting.control:find("selector",1,true) then lane = "spells"
        else lane = setting.control:match("%.lane%.(%a+)%.blacklist%.") end
    elseif setting.prepareKind == "unitAuraWorkspace" then
        local tab, tool = setting.prepareValue:match("^(%w+)_(%w+)$")
        if tool == "blacklist" or tool == "whitelist" or tool == "dots" or tool == "defensives" then lane = tab end
    end
    if not lane then return end
    if not Lists.Open(ui.scope, toolSelector and "Aura lists" or nil, lane) then return false end
    local suffix = setting.control:gsub("^menu2%.[^.]+%.", "")
    local entry = ui.auraListEntry
    local selector = ui.auraListTool.selector
    if toolSelector and selector:IsVisible() then
        if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(selector, "info") end
        return true
    end
    for _, widget in ipairs(entry.searchWidgets) do
        local id = widget._msuf2RuntimeControlId
        if id and id:match("^menu2%.aura_lists%.(.+)$") == suffix and widget:IsVisible() then
            -- The spell grid answers with its "+" tile, the control the hit names.
            for _, tile in ipairs(widget._tiles or {}) do
                if tile._isAddTile and tile:IsVisible() then widget = tile end
            end
            if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(widget, "info") end
            return true
        end
    end
    -- A spell's dependent rows are selectable once that spell is placed.
    return false
end

local function BuildSpellList(ctx, builder, unit)
    -- Before SelectPage activates the wrapper, bind the native grid's initial reads.
    -- Subsequent clicks resolve the visible list via GroupPage.CurrentScope.
    local previousScope = M.editorGroupScope
    M.editorGroupScope = unit
    MSUF.RunLabeledStep("group spell list", function()
        M.GroupPage.BuildSpellIndicatorsSection(ctx, builder, function() M.RequestRefresh(ctx, "MSUF2_AURA_LISTS") end)
        local section = ctx.entry.sections.si
        if section and section._msuf2CollapsibleEntry then section._msuf2CollapsibleEntry.SetOpenImmediate(true) end
    end, function()
        M.editorGroupScope = previousScope
    end)
end

local function Build(ctx)
    if ctx.hiddenBuild then return end
    local unit, selected = scope, lane
    ctx.auraSettingsPage = groups[unit] and "gf_auras" or "uf_" .. unit
    if ctx.entry.editorSource and owner then
        local width = math.max(550, PaneWidth(owner))
        ctx.entry.auraContentWidth = width
        ctx.wrapper:SetWidth(width)
        ctx.width, ctx.fullWidth = width - 24, width - 24
    end
    local b = W.PageBuilder(ctx)
    -- A heading spans its section: a width measured before the section font arrived cut "Buff Blacklist".
    local Section = b.Section
    function b:Section(...)
        local section = Section(self, ...)
        section.title:SetPoint("TOPRIGHT", section, "TOPRIGHT", -16, -12)
        section.title:SetJustifyH("LEFT")
        return section
    end
    if selected == "spells" then
        BuildSpellList(ctx, b, unit)
    elseif groups[unit] then
        M.AurasParts.BuildCompactGroupAuraBlacklist(ctx, b, unit, selected)
    else
        local slot = tonumber(selected:match("^custom(%d+)$"))
        local tool = not slot and "blacklist" or slot < 4 and "whitelist" or unit == "player" and "defensives" or "dots"
        local setting = { page = "uf_" .. unit, prepareKind = "unitAuraWorkspace", prepareValue = selected .. "_" .. tool }
        local read = M.UnitEditorAuraRows.Invoker(setting)
        local first = #ctx.refreshers + 1
        if slot then read(M.BuildAuras3CompactCustomWorkspace, ctx, b, unit, slot, tool)
        else read(M.AurasParts.BuildCompactUnitAuraBlacklist, ctx, b, unit, selected) end
        for i = first, #ctx.refreshers do
            local refresh = ctx.refreshers[i]
            ctx.refreshers[i] = function() read(refresh) end
        end
        ctx.wrapper:HookScript("OnHide", M.UnitEditorAuraRows.Release)
    end
    ctx:SetContentHeight(math.abs(b.y) + 32)
end

M.RegisterEditorSource("aura_lists", { title = "Aura lists", build = Build, version = 2,
    variantKey = function() return scope .. "_" .. lane end })

local editSources = { ["open-settings"] = true, ["unit-popup"] = true, ["cast-popup"] = true, ["aura-popup"] = true,
    ["mover-inspect"] = true }
local castParts = { casttime = "Castbar time", casttext = "Castbar text", casttarget = "Cast target text", casticon = "Castbar icon" }
local auraParts = { buff = "Buffs", debuff = "Debuffs" }
local textSlots = { left = "Left", center = "Center", right = "Right" }
local unitParts = { frame = "Whole frame", bounds = "Whole frame", hp = "HP Text", name = "Name and texts",
    text = "Name and texts", power = "Power Text", health = "Health", healthbar = "Health", powerbar = "Power", castbar = "Castbar",
    portrait = "Portrait", trinket = "Status icons", auras = "Auras", buff = "Buffs", debuff = "Debuffs" }
local groupParts = { frame = "Whole group", name = "Name", health = "Health", hp = "Health", power = "Power",
    powerbar = "Power", portrait = "Portrait", auras = "Auras", range = "Range fade" }
local groupInspectParts = { healthbar = "Health", hp = "Health text", power = "Power text", targethighlight = "Target Highlight" }

function M.OpenEditModeEditor(page)
    local req = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    if type(req) ~= "table" or not req.explicit or req.consumed or not editSources[req.source] then return end
    page = M.ALIASES[page or ""] or page
    if not page or req.pageKey and (M.ALIASES[req.pageKey] or req.pageKey) ~= page then return end
    local scope = page:match("^uf_(%a+)$")
    local open, part
    if scope and M.SupportsFrameScope(scope) then
        local aura = req.source == "mover-inspect" and req.component == "auras" and req.slot
        open, part = M.EditorPilot.Open, castParts[req.component] or auraParts[aura] or unitParts[req.component] or "Whole frame"
        local custom = (aura or req.component or ""):match("^custom([1-4])$")
        if custom then
            if custom ~= "4" then part = "Custom container " .. custom
            else part = scope == "player" and "Defensive Buffs" or "Dots on target" end
        end
        if req.key == "classpower" then part = "Class resource"
        elseif req.key == "power_player" then part = "Power" end
    elseif page == "classpower" and req.key == "classpower" then
        scope, part, open = "player", "Class resource", M.EditorPilot.Open
    elseif page == "opt_castbar" and req.source == "cast-popup" then
        scope, part, open = "all frames", "Castbar", M.EditorPilot.Open
    elseif M.GroupEditor and page:match("^gf_") then
        scope = (req.key or ""):match("^gf_(%a+)$")
        if scope ~= "priority" and not groups[scope] then return end
        local exact = req.source == "mover-inspect" and groupInspectParts[req.component]
        part, open = exact or groupParts[req.component] or "Whole group", M.GroupEditor.Open
    end
    if not open then return end
    req.consumed = true
    local ui = open(scope, part)
    if ui then
        local suffix = req.source == "mover-inspect" and textSlots[req.slot]
        local text = req.component == "hp" and "hp" or req.component == "power" and "power"
        if suffix and text and ui.inspectedKey == part then
            local key = text .. suffix
            local box = ui.unitBox or ui.groupBox
            local handle = ui.unitBox and MSUF.UFPreviewSelection.FindHandle(box, key)
                or ui.groupBox and box._handles[key]
            if handle then M.PreviewSelectionBar.SelectHandle(box, handle) end
        end
        return ui
    end
    req.consumed = nil
end
