local _, MSUF = ...
local M = MSUF.MSUF2

-- Shared Suite editor shell. Each client supplies its own registry, controls and preview.
local LIST_WIDTH, LIST_NARROW, LIST_MIN, GAP, MIN_PREVIEW = 240, 200, 160, 8, 420
local INSPECTOR_WIDE, INSPECTOR_NARROW, INSPECTOR_MIN = 432, 400, 320
local WHEEL_STEP = 40
-- The editor's least height, and what the page keeps below it (the section gap and the page's bottom margin).
local EDITOR_MIN_HEIGHT, PAGE_BOTTOM = 480, 48

local Shared = {}

-- Creates the editor parts a module does not have yet.
local function Ensure(P, mod)
    mod.editorHost = P
    if P.NativeInspector then
        mod.inspector = P.NativeInspector
        return mod
    end
    if not mod.rows then P.EditorSettingRows.New(mod) end
    if not mod.allSettings then P.EditorAllSettings.New(mod) end
    if not mod.inspector then P.EditorInspector.New(mod) end
    if not mod.overlay then P.EditorOverlay.New(mod) end
    if not mod.nav then P.EditorNav.New(mod) end
    if not mod.search then P.EditorSearch.New(mod) end
    if not mod.searchHost then P.EditorSearchHost.New(mod) end
    return mod
end

-- Adds the adapter's hooks; its Editors become row builders (rows.EDITORS).
local SEARCH_HOOKS = { Words = true, PartLabel = true, HostLabels = true, HostAvailable = true,
    Searchable = true, SearchHidden = true, SidebarSearchable = true }

local function Merge(mod, adapter)
    local indexed = mod.searchState and mod.searchState.index
    local refresh
    for name, value in pairs(adapter or {}) do
        if indexed and SEARCH_HOOKS[name] and mod.adapter[name] ~= value then refresh = true end
        mod.adapter[name] = value
    end
    if refresh then
        mod.searchState.index = nil
        mod.editorHost.InvalidateSearch()
    end
    if mod.rows then
        for id, build in pairs(mod.adapter.Editors or {}) do mod.rows.EDITORS[id] = build end
    end
end

-- Registers a module (registry data and adapter) and creates its parts.
local function Register(P, id, spec, adapter)
    local registry = P.EditorRegistry.Register(id, spec)
    local mod = P.EditorRegistry.Module(id)
    Ensure(P, mod)
    Merge(mod, adapter)
    return registry, mod
end

------------------------------------------------------------------ parts list model
local function Global(mod) return mod.registry.Part(mod.spec.global or "") or mod.registry.Parts()[1] end
local function Scope(mod) return mod.editorHost.EditorRegistry.Scope(mod) end

local function ListGroups(mod)
    if mod.listGroups then return mod.listGroups end
    local groups, seen = {}, {}
    for _, group in ipairs(mod.spec.listGroups or {}) do
        groups[#groups + 1], seen[group.id] = { id = group.id, title = group.title }, true
    end
    for _, part in ipairs(mod.registry.Parts()) do
        if part ~= Global(mod) and part.listGroup and not seen[part.listGroup] then
            groups[#groups + 1], seen[part.listGroup] = { id = part.listGroup, title = part.listGroup }, true
        end
    end
    mod.listGroups = groups
    return groups
end

-- A part has a switch in the list when it has one on any scope (a first
-- "All" scope may hold none of the per-scope switches).
local function HasPresence(mod, part)
    for _, scope in ipairs(mod.registry.Scopes()) do
        if #mod.registry.PresenceFor(part, scope) > 0 then return true end
    end
    return false
end

-- Every part but the global one (the pinned row) and the items of a checklist (their parent's inspector holds them).
local function ListDefs(mod)
    if mod.listDefs then return mod.listDefs end
    local defs = {}
    for _, part in ipairs(mod.registry.Parts()) do
        if part ~= Global(mod) and not part.checklistParent then
            local presence = HasPresence(mod, part)
            defs[#defs + 1] = { key = part.key, group = part.listGroup, parent = part.parent, locked = part.locked,
                presence = presence, label = part.label, part = part }
        end
    end
    mod.listDefs = defs
    return defs
end

local function Presence(mod, def)
    local keys, on = mod.rows.Presence(def.part, Scope(mod))
    local key, rule = keys[1], nil
    if key then
        rule = mod.rows.Rule(key)
    elseif mod.adapter.PresenceKey then
        -- A switch on another catalog module's rule (adapter.Presence gives its state).
        key, rule = mod.adapter.PresenceKey(def.part)
    end
    if not key then return nil end
    return key, on == true, rule
end

local function Blocker(mod, ui, def)
    local hook = mod.adapter.Blocker
    return hook and hook(ui, def.part) or nil
end

local function Model(mod)
    local P = mod.editorHost
    local model = { GROUPS = ListGroups(mod), LIST = ListDefs(mod), FOLD_STATE = "MSUF_Suite_EditorParts_" .. mod.id,
        SEARCH = mod.search.List(),
        OPTIONS = { switches = true, global = true, dimOff = true, filter = true, indent = true, keyboard = true,
            rowHeight = 28, fold = true, noEye = true } }
    -- The pinned row has the module's own switch when the global part has one (the inspector has none).
    local global = Global(mod)
    model.GLOBAL = { key = global.key, part = global, label = global.label, presence = HasPresence(mod, global) }
    -- adapter.Listed(part, scope) == false keeps a part out of the list (search still finds it).
    function model.Applies(_, def)
        local scope = Scope(mod) or "all"
        local listed = mod.adapter.Listed
        return mod.registry.HasScope(def.part.applies, scope) and not (listed and listed(def.part, scope) == false)
    end
    function model.Presence(_, def) return Presence(mod, def) end
    function model.On(ui, def)
        local key, on = Presence(mod, def)
        if key and not on then return false, key end
        local blocker = Blocker(mod, ui, def)
        if blocker then return false, blocker end
        return true
    end
    function model.Blocker(ui, def) return Blocker(mod, ui, def) end
    function model.Locked(_, def)
        local key, _, rule = Presence(mod, def)
        if not key then return nil end
        if P.Combat() then return true end
        -- A switch without a catalog rule (a module store) is held only by combat.
        if not rule then return nil end
        local enabled, reason = P.RuleEnabled(mod.id, rule, nil, true)
        if enabled then return nil end
        return reason or true
    end
    -- The row of the part the inspector shows: the element selected in the preview
    -- (adapter.CurrentPart), else a part picked without one; nil for the global part.
    function model.Current(ui)
        local part = mod.inspector.Part(ui)
        local key = part and part.key
        for _, def in ipairs(model.LIST) do if def.key == key then return def end end
    end
    function model.Inspect(_, def, show) return mod.nav.SelectPart(def.key, { show = show }) end
    function model.Control(def) return def.locked and "lock" or def.presence and "switch" or nil end
    function model.SetPresence(ui, def, on)
        if mod.rows.SetPresence(def.part, Scope(mod), on) == false then return false end
        ui:Paint()
        return true
    end
    function model.ReasonText(reason)
        local hook = mod.adapter.ReasonText
        if hook then return hook(reason) end
        local rule = type(reason) == "string" and mod.rows.Rule(reason)
        return rule and P.Tr("Hidden by: %s"):format(P.Tr(rule.label)) or nil
    end
    function model.SelectGlobal() return mod.nav.SelectPart(Global(mod).key) end
    function model.Hover(ui, def, entering)
        local hover = mod.adapter.Hover
        if hover then hover(ui, def.key, entering) end
    end
    function model.Enter(ui) mod.inspector.Focus(ui) end
    -- The part's name on the shown scope (adapter.PartLabel), read on every list layout.
    function model.Label(def)
        if not def.part then return def.label end
        return mod.registry.Label(def.part, Scope(mod) or "all") or def.label
    end
    function model.OpenLayer(_, key) return mod.nav.SelectPart(key, { tab = "all" }) end
    -- A right click opens All settings: more than a left click only on a part with Basics | All settings tabs.
    function model.RightClickDiffers(ui, def) return mod.inspector.Split(ui, def.part) end
    function model.Register() end
    return model
end

local function ListTexts(mod)
    return { title = "Parts", rowHelp = "Right-click opens All settings.", global = Global(mod).label, shortGlobal = mod.adapter.shortGlobalLabel,
        presenceTitle = "On", presenceHelp = "Turning it off keeps its settings.",
        filterAll = { "All parts", "Lists every part, including the ones that are off." },
        filterOn = { "Parts that are on", "Lists only the parts that are on." } }
end

------------------------------------------------------------------ columns
-- On preview pages, shrink the inspector from 432 to 320 menu units before narrowing the list from
-- 240 to 160. Then the gaps shrink to four units. The preview target is 420 physical pixels.
-- Without a preview the inspector takes the remaining width. Column steps let cached panels reuse a width.
-- Returns { list, inspector, preview, previewX, inspectorX } (px; X: left edges in the body).
local function Measure(list, inspector, preview, gap)
    local previewX = list + gap
    return { list = list, inspector = inspector, preview = preview, previewX = previewX,
        inspectorX = preview > 0 and previewX + preview + gap or previewX }
end

local function Plain(width, gap)
    local list = width >= 1000 and LIST_WIDTH or LIST_NARROW
    local inspector = width - list - gap
    if inspector < INSPECTOR_NARROW then
        list = math.max(LIST_MIN, math.min(LIST_WIDTH, width - gap - INSPECTOR_NARROW))
        inspector = math.max(INSPECTOR_MIN, width - list - gap)
    end
    return Measure(list, inspector, 0, gap)
end

local COLUMN_STEPS = { { LIST_WIDTH, INSPECTOR_WIDE }, { LIST_WIDTH, INSPECTOR_NARROW }, { LIST_WIDTH, 360 },
    { LIST_WIDTH, INSPECTOR_MIN }, { LIST_NARROW, INSPECTOR_MIN }, { LIST_MIN, INSPECTOR_MIN } }

local function Columns(P, width, hasPreview, gap, frame)
    gap = gap or GAP
    if not hasPreview then return Plain(width, gap) end
    local minimum = P.EditorPreviewUnits(frame)
    local room = width - 2 * gap
    for _, step in ipairs(COLUMN_STEPS) do
        local preview = room - step[1] - step[2]
        if preview >= minimum then return Measure(step[1], step[2], preview, gap) end
    end
    local available = width - LIST_MIN - INSPECTOR_MIN
    gap = math.max(4, math.min(gap, math.floor((available - minimum) / 2)))
    return Measure(LIST_MIN, INSPECTOR_MIN, math.max(1, available - 2 * gap), gap)
end

------------------------------------------------------------------ the parts list
-- The list stands beside the preview at every width. The editor places it on every layout; a page that
-- lays out its own columns (Nameplates) calls this with its own bottom gap, and hides the list itself
-- while it shows no parts.
function Shared.PlaceList(ui, columns, bottom)
    local panel, body = ui.elementPanel, ui.body
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    panel:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 0, bottom)
    panel:SetWidth(columns.list)
    panel:Show()
end

-- The page's frame in the column: the column's width, its height or the declared content height
-- (Shared.PreviewHeight), whichever is taller; a taller one clips to the column and scrolls (the
-- mouse wheel, only then: a preview that fits leaves the wheel to the menu).
local function FitPreview(ui)
    local column, columns = ui.previewColumn, ui.columns
    local frame = ui.preview and ui.preview.frame
    if not (column and frame and columns) then return end
    local visible = math.max(0, columns.visible or 0)
    local height = math.max(visible, ui.previewContentHeight or 0)
    local overflow = height > visible
    ui.previewOffset = overflow and math.max(0, math.min(height - visible, ui.previewOffset or 0)) or 0
    -- Narrower than MIN_PREVIEW (the narrowest windows) the column clips too: a sample wider than
    -- its column never overlaps the inspector or the list.
    column:SetClipsChildren(overflow or columns.preview < MIN_PREVIEW)
    column:EnableMouseWheel(overflow)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", column, "TOPLEFT", 0, ui.previewOffset)
    frame:SetSize(columns.preview, height)
    local panel = ui.mod.editorHost.BasicsPanel
    if panel then panel.Thumb(column, column, height, ui.previewOffset) end
end

-- A preview taller than its column (Skinning: a vertical micro bar and a toast) declares its
-- content height; the column then scrolls it. nil or 0: the content fits the column again.
function Shared.PreviewHeight(ui, height)
    height = math.floor((tonumber(height) or 0) + 0.5)
    if not ui or ui.previewContentHeight == height then return end
    ui.previewContentHeight = height
    FitPreview(ui)
end

local function ScrollPreview(ui, delta)
    ui.previewOffset = (ui.previewOffset or 0) - delta * WHEEL_STEP
    FitPreview(ui)
end

local function AnchorPreviewColumn(ui, columns)
    local column = ui.previewColumn
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.previewX, 0)
    column:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.previewX, 0)
    column:SetWidth(columns.preview)
end

local function PlacePreview(ui, columns, height)
    if not (ui.previewColumn and ui.preview) then return end
    AnchorPreviewColumn(ui, columns)
    columns.visible = height
    FitPreview(ui)
end

local function Layout(ui)
    local width = math.floor(ui.body:GetWidth() or 0)
    -- Laid out by size (the body's OnSizeChanged; ui:Layout() after a resize).
    if width < 200 then return end
    local columns = Columns(ui.mod.editorHost, width, ui.preview ~= nil, nil, ui.body)
    ui.columns = columns
    Shared.PlaceList(ui, columns, 0)
    local inspector = ui.inspector
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.inspectorX, 0)
    inspector:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.inspectorX, 0)
    inspector:SetWidth(columns.inspector)
    PlacePreview(ui, columns, math.floor(ui.body:GetHeight() or 0))
    ui:Paint()
end

Shared.Layout = Layout

-- Menu2 detaches a retired page wrapper. Its queued size events can still arrive after a replacement
-- has claimed the same module. Hidden wrappers which are still attached can lay out before display.
function Shared.PageAttached(ui)
    local wrapper = ui.ctx.wrapper
    return not wrapper or wrapper:GetParent() ~= nil
end

------------------------------------------------------------------ the shell
local function NewUi(mod, ctx, body)
    local P = mod.editorHost
    local ui = { ctx = ctx, body = body, mod = mod, layerButtons = {}, scope = Scope(mod) }
    function ui:Paint()
        if self.elementPanel:IsShown() then P.ElementList.Layout(self.elementPanel) end
        mod.inspector.Refresh(self)
    end
    function ui:RefreshSelection() self:Paint() end
    function ui:Layout() Shared.Layout(self) end
    function ui:LayerOn() return true end
    function ui:LayerActive() return true end
    return ui
end

-- A part picked without an element (ui.inspectedKey) that the new scope does
-- not hold gives way to the global part (after the module's OnScope).
local function DropInspected(mod, ui, scope)
    local part = ui and ui.inspectedKey and mod.registry.Part(ui.inspectedKey)
    if part and not mod.registry.HasScope(part.applies, scope) then ui.inspectedKey = nil end
end

-- The part the inspector keeps on the new scope stays selected in its preview.
local function SelectInspected(mod, ui)
    local select, part = mod.adapter.Select, ui and ui.inspectedKey and mod.registry.Part(ui.inspectedKey)
    if select and part then select(ui, part, true) end
end

local function SetScope(mod, ui, scope)
    if mod.scope == scope and (not ui or ui.scope == scope) then return end
    if mod.editorHost.NativeInspector and not mod.editorHost.HasScope(mod, scope) then return end
    mod.scope = scope
    if ui then ui.scope = scope end
    local onScope = mod.adapter.OnScope
    if onScope then onScope(scope, ui) end
    if mod.editorHost.NativeInspector then
        mod.editorHost.ScopeChanged(ui)
    else
        DropInspected(mod, ui, scope)
        SelectInspected(mod, ui)
    end
    if ui and ui.selector then ui.selector:Refresh() end
    if ui and ui.elementPanel then ui:Paint() end
end

local function HeaderRoom(width) return math.min(360, math.floor(width * 0.4)) end
local function Header(ctx, builder, mod, spec, ui)
    local P = mod.editorHost
    local values = {}
    -- spec.scopeTabs = false: the module draws its own scope picker (Cooldown manager's bar strip).
    if mod.spec.scopes and mod.spec.scopeTabs ~= false then
        for _, scope in ipairs(mod.registry.Scopes()) do
            local labels = mod.spec.scopeLabels
            local label = type(labels) == "function" and labels(scope) or labels and labels[scope] or scope
            values[#values + 1] = { value = scope, text = P.Tr(label) }
        end
        mod.scope = mod.scope or values[1] and values[1].value
    end
    return P.EditorTopBar.Header(ctx, builder, mod, { ui = ui, values = values, title = spec.title,
        compact = spec.compactScopesAbove and #values > spec.compactScopesAbove,
        get = function() return Scope(mod) end, set = function(scope) SetScope(mod, ui, scope) end,
        meta = P.Meta and P.Meta(mod.page, mod.id, "view.scope", "ephemeral"),
        room = spec.room or HeaderRoom,
        actions = spec.actions })
end

------------------------------------------------------------------ page height
-- The editor fills the page: its section is as tall as the scrolling area under the fixed head, so no part
-- of it hangs below the window and no room stays empty below 640 px. A host without the fixed head keeps
-- spec.height (the head then scrolls in the page's flow).
local function FitPage(P, ctx, ui, builder, section)
    local scroll = P.M.scrollFrame
    local visible = scroll and math.floor(scroll:GetHeight() or 0) or 0
    if visible <= 0 or not ui.head then return end
    local height = math.max(EDITOR_MIN_HEIGHT, visible - PAGE_BOTTOM)
    local old = section:GetHeight() or 0
    if math.floor(old + 0.5) == height then return end
    section:SetHeight(height)
    -- The flow below the section and the page's scroll height follow (the builder's own FinishSection step).
    builder.y = builder.y - (height - old)
    if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(builder.y) + 28) end
end

-- The fixed head can change the scrolling area after the page was built (tabs that wrap, the header
-- settling when the page opens): one hook on the shared scroll frame fits the shown page again; a page
-- built anew replaces its own entry.
local function WatchScroll(P)
    local scroll = P.M.scrollFrame
    if not scroll or P.editorFitters then return end
    local fitters = {}
    P.editorFitters = fitters
    scroll:HookScript("OnSizeChanged", function()
        for _, fit in pairs(fitters) do fit() end
    end)
end

local function FillPage(P, ctx, ui, builder, section, module)
    local function Fit() FitPage(P, ctx, ui, builder, section) end
    Fit()
    if ctx.AddResizeCallback then ctx:AddResizeCallback(Fit) end
    section:HookScript("OnShow", Fit)
    WatchScroll(P)
    if P.editorFitters then
        P.editorFitters[module] = function() if section:IsVisible() then Fit() end end
    end
end



local function PlainRegion(region) return region end

-- Attach to a Menu2 page wrapper or a caller-owned body.
local function Attach(P, ctx, spec)
    local mod = Ensure(P, P.EditorRegistry.Module(spec.module))
    local pixelRegion = P.Suite.PixelLayoutRegion or PlainRegion
    if P.NativeInspector and spec.scope then mod.scope = spec.scope end
    Merge(mod, spec.adapter)
    if P.NativeInspector then
        mod.scope = mod.scope or mod.spec.scopes[1]
    elseif spec.ui then
        mod.nav.AttachPage(ctx, spec.ui)
        return spec.ui
    end
    if not P.NativeInspector and not mod.adapter.SetScope then mod.adapter.SetScope = function(scope) SetScope(mod, mod.nav.ui, scope) end end
    local ui = NewUi(mod, ctx, nil)
    if P.NativeInspector then P.InitEditor(ui, spec, SetScope) end
    local body = spec.body
    if not body then
        local builder = spec.builder or P.W.PageBuilder(ctx)
        Header(ctx, builder, mod, spec, ui)
        local section = builder:Section(P.Tr(spec.title or "Settings"), spec.height or 640)
        if section.title then section.title:Hide() end
        body = pixelRegion(CreateFrame("Frame", nil, section))
        body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -8)
        body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 8)
        FillPage(P, ctx, ui, builder, section, spec.module)
    end
    ui.body = body
    if P.NativeInspector then
        P.ElementList.Build(body, ui)
    else
        P.ElementList.Build(body, ui, Model(mod), ListTexts(mod))
    end
    mod.inspector.Build(ui)
    if type(spec.preview) == "function" then
        local column = pixelRegion(CreateFrame("Frame", nil, body))
        ui.previewColumn = column
        local width = math.floor(body:GetWidth() or 0)
        if width >= 200 then
            AnchorPreviewColumn(ui, Columns(P, width, true, nil, body))
        else
            column:SetAllPoints(body)
        end
        column:SetScript("OnMouseWheel", function(_, delta) ScrollPreview(ui, delta) end)
        ui.preview = spec.preview(ui, column)
        column:SetShown(ui.preview ~= nil)
    end
    if P.NativeInspector then
        P.Activate(ui)
    else
        mod.nav.AttachPage(ctx, ui)
    end
    P.M.TrackRefresh(ctx, function()
        if ui.elementPanel:IsVisible() then
            if P.NativeInspector then ui:RefreshSelection() else P.ElementList.Layout(ui.elementPanel) end
        end
    end)
    body:SetScript("OnSizeChanged", function()
        if Shared.PageAttached(ui) then Layout(ui) end
    end)
    Layout(ui)
    ui.building = nil
    return ui
end

function M.CreateEditorShell(P)
    local shell = {}
    for key, value in pairs(Shared) do shell[key] = value end
    function shell.Module(id) return P.EditorRegistry.Module(id) end
    function shell.Register(id, spec, adapter) return Register(P, id, spec, adapter) end
    function shell.Ensure(mod) return Ensure(P, mod) end
    function shell.FillPage(ctx, ui, builder, section, module) return FillPage(P, ctx, ui, builder, section, module) end
    function shell.Attach(ctx, spec) return Attach(P, ctx, spec) end
    function shell.Columns(width, preview, gap, frame) return Columns(P, width, preview, gap, frame) end
    return shell
end
