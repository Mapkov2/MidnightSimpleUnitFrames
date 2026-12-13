local _, MSUF = ...
local M = MSUF.MSUF2

-- The core menu's editor shell; MSUF_Menu2_EditorShellHost.lua supplies its registry, controls and preview.
local LIST_WIDTH, LIST_NARROW, LIST_MIN, GAP, MIN_PREVIEW = 240, 200, 160, 8, 420
local INSPECTOR_WIDE, INSPECTOR_NARROW, INSPECTOR_MIN = 432, 400, 320
-- Menu units the preview reaches before the list passes 200 and the inspector 360.
local PREVIEW_COMFORT = 600
local WHEEL_STEP = 40
-- The editor's least height, and what the page keeps below it (the section gap and the page's bottom margin).
local EDITOR_MIN_HEIGHT, PAGE_BOTTOM = 480, 48
-- A preview narrower than this cannot hold the X and Y fields of its bar side by side: the preview then stands
-- above the inspector, STACK_PREVIEW tall or as tall as its declared content, and the page grows by that band.
local STACK_BELOW, STACK_PREVIEW = 268, 224

local Shared = {}

-- Binds a module to the host, whose inspector is the module's.
local function Ensure(P, mod)
    mod.editorHost, mod.inspector = P, P.NativeInspector
    return mod
end

-- Registers a module (registry data and adapter).
local function Register(P, id, spec, adapter)
    local registry = P.EditorRegistry.Register(id, spec)
    local mod = P.EditorRegistry.Module(id)
    Ensure(P, mod)
    for name, value in pairs(adapter or {}) do mod.adapter[name] = value end
    return registry, mod
end

local function Scope(mod) return mod.editorHost.EditorRegistry.Scope(mod) end

------------------------------------------------------------------ columns
-- On preview pages the preview keeps its width first: the list stays at 200 and the inspector at 360 or
-- less until the preview has PREVIEW_COMFORT menu units, and no step takes the preview below its target
-- of 420 physical pixels. Only a body too narrow for that target ends on the last step with gaps of four,
-- and one too narrow for STACK_BELOW stacks the preview above the inspector (stacked).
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

-- { list, inspector, comfortable }: a comfortable step needs the preview at PREVIEW_COMFORT or more.
local COLUMN_STEPS = { { LIST_WIDTH, INSPECTOR_WIDE, true }, { LIST_WIDTH, INSPECTOR_NARROW, true }, { LIST_WIDTH, 360, true },
    { LIST_NARROW, 360 }, { LIST_MIN, 360 }, { LIST_MIN, INSPECTOR_MIN } }

local function Columns(P, width, hasPreview, gap, frame)
    gap = gap or GAP
    if not hasPreview then return Plain(width, gap) end
    local minimum = P.EditorPreviewUnits(frame)
    local comfort = math.max(minimum, PREVIEW_COMFORT)
    local room = width - 2 * gap
    for _, step in ipairs(COLUMN_STEPS) do
        local preview = room - step[1] - step[2]
        if preview >= (step[3] and comfort or minimum) then return Measure(step[1], step[2], preview, gap) end
    end
    local available = width - LIST_MIN - INSPECTOR_MIN
    local tight = math.max(4, math.min(gap, math.floor((available - minimum) / 2)))
    if available - 2 * tight >= STACK_BELOW then return Measure(LIST_MIN, INSPECTOR_MIN, available - 2 * tight, tight) end
    local columns = Plain(width, gap)
    columns.preview, columns.stacked = columns.inspector, true
    return columns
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
end

-- A preview taller than its column (Skinning: a vertical micro bar and a toast) declares its
-- content height; the column then scrolls it. nil or 0: the content fits the column again.
function Shared.PreviewHeight(ui, height)
    height = math.floor((tonumber(height) or 0) + 0.5)
    if not ui or ui.previewContentHeight == height then return end
    ui.previewContentHeight = height
    if ui.columns and ui.columns.stacked then return ui:Layout() end
    FitPreview(ui)
end

local function ScrollPreview(ui, delta)
    ui.previewOffset = (ui.previewOffset or 0) - delta * WHEEL_STEP
    FitPreview(ui)
end

-- The stacked preview's height; 0 while the preview stands beside the inspector.
local function Band(ui, columns)
    return columns.stacked and math.max(STACK_PREVIEW, ui.previewContentHeight or 0) or 0
end

local function AnchorPreviewColumn(ui, columns)
    local column = ui.previewColumn
    column:ClearAllPoints()
    column:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.previewX, 0)
    if columns.stacked then
        column:SetHeight(Band(ui, columns))
    else
        column:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.previewX, 0)
    end
    column:SetWidth(columns.preview)
end

local function PlacePreview(ui, columns, height)
    if not (ui.previewColumn and ui.preview) then return end
    AnchorPreviewColumn(ui, columns)
    columns.visible = columns.stacked and Band(ui, columns) or math.max(0, height)
    FitPreview(ui)
end

local function Layout(ui)
    local width = math.floor(ui.body:GetWidth() or 0)
    -- Laid out by size (the body's OnSizeChanged; ui:Layout() after a resize).
    if width < 200 then return end
    local columns = Columns(ui.mod.editorHost, width, ui.preview ~= nil, nil, ui.body)
    ui.columns = columns
    Shared.PlaceList(ui, columns, 0)
    local inspector, band = ui.inspector, Band(ui, columns)
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.inspectorX, band > 0 and -(band + GAP) or 0)
    inspector:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.inspectorX, 0)
    inspector:SetWidth(columns.inspector)
    PlacePreview(ui, columns, math.floor(ui.body:GetHeight() or 0))
    -- The page is taller by the band while the preview is stacked.
    if ui.fitPage then ui.fitPage() end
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
        if self.elementPanel:IsShown() and not P.ElementList.Select(self) then
            P.ElementList.Layout(self.elementPanel)
        end
        mod.inspector.Refresh(self)
    end
    function ui:RefreshSelection() self:Paint() end
    function ui:Layout() Shared.Layout(self) end
    function ui:LayerOn() return true end
    function ui:LayerActive() return true end
    return ui
end

local function SetScope(mod, ui, scope)
    if mod.scope == scope and (not ui or ui.scope == scope) then return end
    if not mod.editorHost.HasScope(mod, scope) then return end
    mod.scope = scope
    if ui then ui.scope = scope end
    local onScope = mod.adapter.OnScope
    if onScope then onScope(scope, ui) end
    -- ScopeChanged selects the scope's part, which paints the list and the inspector once.
    mod.editorHost.ScopeChanged(ui)
    if ui and ui.selector then ui.selector:Refresh() end
end

local function Header(ctx, builder, mod, spec, ui)
    return mod.editorHost.EditorTopBar.Header(ctx, builder, mod, { ui = ui, title = spec.title,
        get = function() return Scope(mod) end, set = function(scope) SetScope(mod, ui, scope) end })
end

------------------------------------------------------------------ page height
-- The editor fills the page: its section is as tall as the scrolling area under the fixed head, so no part
-- of it hangs below the window and no room stays empty below 640 px.
local function FitPage(P, ctx, ui, builder, section)
    local scroll = P.M.scrollFrame
    local visible = scroll and math.floor(scroll:GetHeight() or 0) or 0
    if visible <= 0 then return end
    local band = ui.columns and Band(ui, ui.columns) or 0
    local height = math.max(EDITOR_MIN_HEIGHT, visible - PAGE_BOTTOM) + (band > 0 and band + GAP or 0)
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
    ui.fitPage = Fit
    Fit()
    if ctx.AddResizeCallback then ctx:AddResizeCallback(Fit) end
    section:HookScript("OnShow", Fit)
    WatchScroll(P)
    if P.editorFitters then
        P.editorFitters[module] = function() if section:IsVisible() then Fit() end end
    end
end



local function OverPreview(ui)
    local column = ui.previewColumn
    return column ~= nil and column:IsVisible() and column.IsMouseOver ~= nil and column:IsMouseOver() == true
end

local function OverInspector(ui)
    local inspector = ui.inspector
    return inspector ~= nil and inspector:IsVisible() and inspector.IsMouseOver ~= nil and inspector:IsMouseOver() == true
end

local function FocusInInspector(ui)
    local inspector = ui.inspector
    local focus = inspector and GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    for _ = 1, 20 do
        if not focus then return false end
        if focus == inspector then return true end
        local parent = focus.GetParent and focus:GetParent() or nil
        if not parent or parent == focus then return false end
        focus = parent
    end
    return false
end

local function ApplyBoxHighlightHidden(P, box, hidden)
    if not box or (box._msuf2HideSelectionHighlight == true) == hidden then return end
    box._msuf2HideSelectionHighlight = hidden
    local region = box.host or box
    if not region.IsVisible or region:IsVisible() then
        if box._msuf2RefreshSelectionVisuals then box._msuf2RefreshSelectionVisuals() end
        if P.M.EditorPreview and P.M.EditorPreview.RefreshMark then P.M.EditorPreview.RefreshMark(box) end
    end
end

local function SetHighlightHidden(P, ui, hidden)
    hidden = hidden == true
    ui._msuf2HidePreviewHighlight = hidden
    ApplyBoxHighlightHidden(P, ui.unitBox, hidden)
    ApplyBoxHighlightHidden(P, ui.groupBox, hidden)
    ApplyBoxHighlightHidden(P, ui.sharedSample, hidden)
    if ui.preview and ui.preview._msuf2RefreshSelectionVisuals then
        ApplyBoxHighlightHidden(P, ui.preview, hidden)
    end
end

local function BindPreviewHighlightAutoHide(P, ui)
    local column, inspector = ui.previewColumn, ui.inspector
    if not (column and inspector) then return end
    local function OnInspectorEnter() SetHighlightHidden(P, ui, true) end
    local function OnInspectorLeave()
        if OverPreview(ui) then SetHighlightHidden(P, ui, false) end
    end
    local function OnPreviewEnter() SetHighlightHidden(P, ui, false) end
    local function OnPreviewLeave()
        if not OverPreview(ui) and OverInspector(ui) then SetHighlightHidden(P, ui, true) end
    end
    if inspector.EnableMouse then inspector:EnableMouse(true) end
    inspector:HookScript("OnEnter", OnInspectorEnter)
    inspector:HookScript("OnLeave", OnInspectorLeave)
    if ui.inspectorPanel and ui.inspectorPanel.HookScript then
        ui.inspectorPanel:HookScript("OnEnter", OnInspectorEnter)
    end
    if ui.inspectorChild and ui.inspectorChild.HookScript then
        ui.inspectorChild:HookScript("OnEnter", OnInspectorEnter)
    end
    if column.EnableMouse then column:EnableMouse(true) end
    column:HookScript("OnEnter", OnPreviewEnter)
    column:HookScript("OnLeave", OnPreviewLeave)
    column:HookScript("OnHide", OnPreviewEnter)
    function ui._msuf2SyncHighlight()
        if column:IsVisible() and not OverPreview(ui) and (OverInspector(ui) or FocusInInspector(ui)) then
            SetHighlightHidden(P, ui, true)
        end
    end
    function ui._msuf2OnPartSelected()
        if not OverInspector(ui) and not FocusInInspector(ui) then SetHighlightHidden(P, ui, false) end
    end
    function ui._msuf2BindPreviewBox(box, ...)
        if not box or box._msuf2PreviewHighlightBound then return end
        box._msuf2PreviewHighlightBound = true
        box._msuf2OnPreviewEnter = OnPreviewEnter
        box._msuf2OnPreviewLeave = OnPreviewLeave
        if ui._msuf2HidePreviewHighlight then box._msuf2HideSelectionHighlight = true end
        for i = 1, select("#", ...) do
            local frame = select(i, ...)
            if frame and frame.HookScript then
                frame:HookScript("OnEnter", OnPreviewEnter)
                frame:HookScript("OnLeave", OnPreviewLeave)
            end
        end
        if box.HookScript then
            box:HookScript("OnEnter", OnPreviewEnter)
            box:HookScript("OnLeave", OnPreviewLeave)
        end
    end
end

-- Attach to a Menu2 page wrapper: the fixed head, then the editor body in a section that fills the page.
local function Attach(P, ctx, spec)
    local mod = Ensure(P, P.EditorRegistry.Module(spec.module))
    if spec.scope then mod.scope = spec.scope end
    mod.scope = mod.scope or mod.spec.scopes[1]
    local ui = NewUi(mod, ctx, nil)
    P.InitEditor(ui, spec, SetScope)
    local builder = P.W.PageBuilder(ctx)
    Header(ctx, builder, mod, spec, ui)
    local section = builder:Section(P.Tr(spec.title or "Settings"), 640)
    if section.title then section.title:Hide() end
    local body = P.Suite.PixelLayoutRegion(CreateFrame("Frame", nil, section))
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -8)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 8)
    FillPage(P, ctx, ui, builder, section, spec.module)
    ui.body = body
    P.ElementList.Build(body, ui)
    mod.inspector.Build(ui)
    if type(spec.preview) == "function" then
        local column = P.Suite.PixelLayoutRegion(CreateFrame("Frame", nil, body))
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
    BindPreviewHighlightAutoHide(P, ui)
    P.Activate(ui)
    P.M.TrackRefresh(ctx, function()
        if ui.elementPanel:IsVisible() then ui:RefreshSelection() end
        if ui._msuf2SyncHighlight then ui._msuf2SyncHighlight() end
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
    function shell.Attach(ctx, spec) return Attach(P, ctx, spec) end
    return shell
end
