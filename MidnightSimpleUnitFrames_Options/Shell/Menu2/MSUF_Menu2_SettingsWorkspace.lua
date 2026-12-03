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
    local values = { { value = "buff", text = "Buff Blacklist" }, { value = "debuff", text = "Debuff Blacklist" } }
    if groups[unit] then
        values[#values + 1] = { value = "spells", text = "Spell Indicators" }
    else
        local limit = M.AurasParts.Model.CustomContainerMax()
        for i = 1, math.min(3, limit) do
            values[#values + 1] = { value = "custom" .. i, text = "Custom " .. i }
        end
        if limit >= 4 and unit ~= "pet" then
            values[#values + 1] = { value = "custom4", text = unit == "player" and "Defensive Buffs" or "Dots on target" }
        end
    end
    return values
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

local function PaneWidth(ui)
    local columns = ui.columns
    return columns and columns.inspectorX + columns.inspector - columns.previewX - 18 or ui.ctx.width - 210
end

local function FitList(ui)
    local entry = ui.auraListEntry
    if entry then entry.wrapper:SetScale(math.min(1, math.max(1, PaneWidth(ui)) / entry.auraContentWidth)) end
end

function Lists.Hide(ui)
    if not ui or not ui.auraListEntry then return end
    ui.auraListEntry.wrapper:Hide()
    ui.auraListScroll:Hide()
    ui.auraListEntry = nil
    if owner == ui then owner = nil end
    ui.inspector:Show()
    ui.previewColumn:Show()
end

function Lists.RefreshEmbedded(ctx)
    if not (ctx and ctx.key == "aura_lists" and ctx.entry.editorSource) then return false end
    if owner and owner.auraListEntry == ctx.entry then M.RequestRefresh(ctx, "editor-aura-list") end
    return true
end

function Lists.Select(ui, part)
    if not part or part.key ~= "Aura lists" then Lists.Hide(ui) return false end
    if not ui.previewColumn then return true end
    if owner and owner ~= ui then Lists.Hide(owner) end
    if scope ~= ui.scope then scope, lane = ui.scope, "buff" end
    owner = ui
    local scroll = ui.auraListScroll
    if not scroll then
        scroll = CreateFrame("ScrollFrame", nil, ui.body)
        scroll:SetPoint("TOPLEFT", ui.elementPanel, "TOPRIGHT", 6, 0)
        scroll:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", -12, 0)
        scroll:SetClipsChildren(true)
        M.Theme.StyleScrollFrame(scroll, scroll)
        scroll:HookScript("OnSizeChanged", function() FitList(ui) end)
        ui.auraListScroll = scroll
        M.TrackRefresh(ui.ctx, function()
            if owner == ui and ui.auraListEntry and scroll:IsVisible() then M.RunEntryRefreshers(ui.auraListEntry) end
        end)
    end
    local entry = M.BuildPageEntry("aura_lists", "editor")
    if not entry then return false end
    if ui.auraListEntry and ui.auraListEntry ~= entry then ui.auraListEntry.wrapper:Hide() end
    ui.auraListEntry = entry
    ui.inspector:Hide()
    ui.previewColumn:Hide()
    local frame = entry.wrapper
    if scroll:GetScrollChild() ~= frame then
        frame:SetParent(scroll)
        frame:ClearAllPoints()
        scroll:SetScrollChild(frame)
        scroll:SetVerticalScroll(0)
    end
    FitList(ui)
    scroll:Show()
    frame:Show()
    M.RunEntryRefreshers(entry, { force = true })
    return true
end

function Lists.Open(unit, part, tool)
    if M.BlockCombatAction() then return false end
    local current = M.activeKey == "gf_editor" and M.GroupEditor.CurrentScope()
        or M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope
    unit = unit or (Supported(current) and current) or scope
    if not Supported(unit) then return false end
    local container = part and part:match("^Custom container ([1-3])$")
    local selected = tool or partLanes[part] or (container and "custom" .. container) or (scope == unit and lane) or "buff"
    scope, lane = unit, "buff"
    for _, choice in ipairs(Choices(unit)) do
        if choice.value == selected then
            lane = selected
            break
        end
    end
    local open = groups[unit] and M.GroupEditor.Open or M.EditorPilot.Open
    local ui = open(unit)
    return ui and ui:SelectPart("Aura lists", true) or false
end

function Lists.OpenSetting(ui, setting)
    local lane
    local toolSelector = setting.control:match("%.group%-workspace%.lane%.%a+%.tool%-selector$")
        or setting.control:match("%.group%-workspace%.container%-selector$")
    if setting.page == "gf_auras" then
        if setting.control:find(".group.spell.", 1, true) or setting.savedKey:find("spellIndicators",1,true)
            and setting.control:find("selector",1,true) then lane = "spells"
        else lane = setting.control:match("%.lane%.(%a+)%.blacklist%.") end
    elseif setting.prepareKind == "unitAuraWorkspace" then
        local tab, tool = setting.prepareValue:match("^(%w+)_(%w+)$")
        if tool == "blacklist" or tool == "whitelist" or tool == "dots" or tool == "defensives" then lane = tab end
    end
    if not lane then return end
    if not Lists.Open(ui.scope, nil, lane) then return false end
    local suffix = setting.control:gsub("^menu2%.[^.]+%.", "")
    local entry = ui.auraListEntry
    if toolSelector and entry.containerSelector and entry.containerSelector:IsVisible() then
        if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(entry.containerSelector, "info") end
        return true
    end
    for _, widget in ipairs(entry.searchWidgets) do
        local id = widget._msuf2RuntimeControlId
        if id and id:match("^menu2%.aura_lists%.(.+)$") == suffix and widget:IsVisible() then
            if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(widget, "info") end
            return true
        end
    end
    -- A spell's dependent rows are selectable once that spell is placed.
    return false
end

local function Selector(parent, text, choices, current, x, width, select)
    local control = W.Dropdown(parent, text, choices, width)
    W.MoveWidget(control, parent, x, -42, width)
    control:SetValue(current)
    control:SetOnValueChanged(select)
    return control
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
    if ctx.entry.editorSource and owner then
        local width = math.max(550, PaneWidth(owner))
        ctx.entry.auraContentWidth = width
        ctx.wrapper:SetWidth(width)
        ctx.width, ctx.fullWidth = width - 24, width - 24
    end
    local b = W.PageBuilder(ctx)
    local head = b:Section("Aura lists", 94)
    ctx.entry.containerSelector = Selector(head, "Container", Choices(unit), selected, 24, math.min(258, b.width - 48),
        function(value) Lists.Open(unit, nil, value) end)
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

M.RegisterEditorSource("aura_lists", { title = "Aura lists", build = Build, version = 1,
    variantKey = function() return scope .. "_" .. lane end })

local editSources = { ["open-settings"] = true, ["unit-popup"] = true, ["cast-popup"] = true, ["aura-popup"] = true }
local unitParts = { frame = "Whole frame", bounds = "Whole frame", hp = "HP Text", name = "Name and texts",
    text = "Name and texts", power = "Power Text", health = "Health", powerbar = "Power", castbar = "Castbar",
    portrait = "Portrait", trinket = "Status icons", auras = "Auras", buff = "Buffs", debuff = "Debuffs" }
local groupParts = { frame = "Whole group", name = "Name", health = "Health", hp = "Health", power = "Power",
    powerbar = "Power", portrait = "Portrait", auras = "Auras", range = "Range fade" }

function M.OpenEditModeEditor(page)
    local req = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    if type(req) ~= "table" or not req.explicit or req.consumed or not editSources[req.source] then return end
    page = M.ALIASES[page or ""] or page
    if not page or req.pageKey and (M.ALIASES[req.pageKey] or req.pageKey) ~= page then return end
    local scope = page:match("^uf_(%a+)$")
    local open, part
    if scope and M.SupportsFrameScope(scope) then
        open, part = M.EditorPilot.Open, unitParts[req.component] or "Whole frame"
        local custom = (req.component or ""):match("^custom([1-4])$")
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
        part, open = groupParts[req.component] or "Whole group", M.GroupEditor.Open
    end
    if not open then return end
    req.consumed = true
    local ui = open(scope, part)
    if ui then return ui end
    req.consumed = nil
end
