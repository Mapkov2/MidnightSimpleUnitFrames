local _, MSUF = ...
local M = MSUF.MSUF2

-- The core menu's editor shell; MSUF_Menu2_EditorShellHost.lua supplies its registry, controls and preview.
-- Leave room for long names such as Gesundheitsbalken and the status dot between the symbol and the switch.
local LIST_WIDE, LIST_WIDTH, LIST_NARROW, LIST_MIN, GAP, MIN_PREVIEW = 264, 240, 200, 160, 8, 420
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
-- One preference per character for every editor. Navigation and layout never write a profile.
local function View()
    local state = M._persistentMenuState
    return state and state.editorView or M.GetPersistentMenuStateTable("editorView")
end
Shared.BasicLimit = 5
function Shared.DefaultMode() return View().mode == "all" and "all" or "basics" end
function Shared.RememberMode(mode)
    if mode == "all" or mode == "basics" then View().mode = mode end
end
function Shared.BindTab(selector, i, selectTab)
    local tab, entry = selector.buttons[i], selector.values[i]
    if entry.choices and not tab._msuf2TabChevron then
        local chevron = (tab._msuf2MotionForeground or tab):CreateTexture(nil, "OVERLAY")
        chevron:SetTexture(M.Theme.media.dropdownChevron)
        chevron:SetSize(12, 12)
        chevron:SetPoint("CENTER", tab, "CENTER", 0, 0)
        local muted = M.Theme.colors.muted
        chevron:SetVertexColor(muted[1], muted[2], muted[3], 0.95)
        tab._msuf2TabChevron = chevron
    end
    if tab._msuf2TabChevron then tab._msuf2TabChevron:SetShown(entry.choices ~= nil) end
    local function Select(value)
        M.Widgets.BeginSelectionMotion(selector, value)
        selectTab(value)
    end
    if entry.choices then
        M.AddTooltip(tab, M.Tr(entry.choices[1].text) .. " / " .. M.Tr(entry.choices[2].text), nil, { hook = true })
        tab:SetScript("OnClick", function()
            M.Widgets.OpenDropdown(tab, entry.choices, selector:GetValue(), Select)
        end)
    else
        tab:SetScript("OnClick", function() Select(entry.value) end)
    end
end

function Shared.MoreButton(parent, click)
    return M.EditorShellPanels.Button(parent, "More in Full list", click, 128)
end
function Shared.FoldButton(parent, tab, click)
    local button = M.EditorShellPanels.Button(parent, "", click, 88)
    button:SetPoint("LEFT", tab, "RIGHT", M.Theme.spacing.xs, 0)
    return button
end
function Shared.FoldLabel(button, any, room)
    if button.anyOpen ~= any or button.lastWidth ~= room then
        button.anyOpen, button.lastWidth = any, room
        M.Theme.SetTranslatedText(button._msuf2Label, M.Tr(any and "Collapse all" or "Expand all"))
        M.Theme.FitButtonWidth(button, 52, math.max(52, room - 4 * M.Theme.spacing.sm))
    end
    button:Show()
end
function Shared.LayoutWidth() return M.Theme.MeasureTabWidth(M.Tr("Menu layout"), 76) + 2 end
-- Older external editors use the original three choices and non-stacking columns. Keep their
-- selection and geometry in sync without replacing the native editor's saved order.
local LEGACY_ORDER = { settingsPreviewParts = "first", previewPartsSettings = "center", previewSettingsParts = "center" }
local function EditorOrder(legacy)
    local order = View().order
    return legacy and LEGACY_ORDER[order] or order
end
local function PairPosition(order)
    return (LEGACY_ORDER[order] or order) == "center" and 1 or 0
end
Shared.PairPosition = PairPosition
function Shared.PreviewFirst() return PairPosition(View().order) == 1 end
-- A full-width preview stays above its page unless the user explicitly docks it below.
function Shared.DockBelow() return View().dockBelow == true end
function Shared.LayoutButton(head, refresh, paired, dock, expanded, isPair)
    local button = M.Widgets.RoleButton(head, M.Tr("Menu layout"), "normal", Shared.LayoutWidth(), 24)
    button._msuf2SkipHistoryCheckpoint = true
    button._msuf2DropdownPreferredWidth = 350
    button:SetScript("OnClick", function(self)
        local list, settings, preview = M.Tr("Parts"), M.Tr("Settings"), M.Tr("Live preview")
        local sep = "  ›  "
        local pair = paired or isPair and isPair()
        local current = EditorOrder(not expanded)
        if dock then current = Shared.DockBelow() and "right" or "center"
        elseif pair then current = Shared.PreviewFirst() and "center" or "right" end
        local choices
        if pair then
            choices = {
                { value = "right", text = settings .. sep .. preview },
                { value = "center", text = preview .. sep .. settings },
            }
        else
            local right = { value = "right", text = list .. sep .. settings .. sep .. preview }
            local center = { value = "center", text = list .. sep .. preview .. sep .. settings }
            local first = { value = "first", text = settings .. sep .. list .. sep .. preview, dividerBefore = expanded }
            choices = expanded and {
                right, center,
                first, { value = "settingsPreviewParts", text = settings .. sep .. preview .. sep .. list },
                { value = "previewPartsSettings", text = preview .. sep .. list .. sep .. settings, dividerBefore = true },
                { value = "previewSettingsParts", text = preview .. sep .. settings .. sep .. list },
            } or { right, first, center }
        end
        M.Widgets.OpenDropdown(self, choices, current, function(order)
            if current == order or dock and not dock.active then return end
            local view = View()
            if dock then
                view.dockBelow = order == "right"
            else
                if pair and order == "right" then order = view.beforePreview or "right" end
                if not Shared.PreviewFirst() then view.beforePreview = view.order end
                view.order = order
            end
            refresh()
        end)
    end)
    return button
end

-- Standalone previews keep their full-width canvas and the existing scroll host.
function Shared.DockLayout(toolbar, record, anchor)
    if not record then return end
    record.layoutButton = Shared.LayoutButton(toolbar, function() M.RelayoutPageHeaderHost() end, true, record)
    record.layoutButton:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
end

local function Positions(list, inspector, preview, gap, order)
    -- Each span includes its trailing gap. A stacked or absent preview takes no horizontal
    -- space, so removing it keeps the relative order of Parts and Settings.
    local parts, settings = list + gap, inspector + gap
    if preview <= 0 then
        if order == "first" or order == "settingsPreviewParts" or order == "previewSettingsParts" then
            return settings, 0, 0
        end
        return 0, parts, parts
    end
    local sample = preview + gap
    if order == "center" then return 0, parts + sample, parts end
    if order == "first" then return settings, 0, settings + parts end
    if order == "settingsPreviewParts" then return settings + sample, 0, settings end
    if order == "previewPartsSettings" then return sample, sample + parts, 0 end
    if order == "previewSettingsParts" then return sample + settings, sample, 0 end
    return 0, parts, parts + settings
end

local function Measure(list, inspector, preview, gap, order)
    local listX, inspectorX, previewX = Positions(list, inspector, preview, gap, order)
    return { list = list, inspector = inspector, preview = preview, gap = gap, order = order,
        listX = listX, inspectorX = inspectorX, previewX = previewX }
end

function Shared.RestoreLayout(ui)
    if ui.columns and ui.columns.order ~= EditorOrder(ui.noStack and not ui.expandedLayout) then ui:Layout() return true end
end

local function Plain(width, gap, order)
    local list = width >= 1000 and LIST_WIDTH or LIST_NARROW
    local inspector = width - list - gap
    if inspector < INSPECTOR_NARROW then
        list = math.max(LIST_MIN, math.min(LIST_WIDTH, width - gap - INSPECTOR_NARROW))
        inspector = math.max(INSPECTOR_MIN, width - list - gap)
    end
    return Measure(list, inspector, 0, gap, order)
end

-- { list, inspector, comfortable }: a comfortable step needs the preview at PREVIEW_COMFORT or more.
local COLUMN_STEPS = { { LIST_WIDE, INSPECTOR_WIDE, true }, { LIST_WIDTH, INSPECTOR_WIDE, true }, { LIST_WIDTH, INSPECTOR_NARROW, true },
    { LIST_WIDTH, 360, true }, { LIST_NARROW, 360 }, { LIST_MIN, 360 }, { LIST_MIN, INSPECTOR_MIN } }

local function Columns(P, width, hasPreview, gap, frame, noStack, expanded)
    gap = gap or GAP
    local order = EditorOrder(noStack and not expanded)
    if not hasPreview then return Plain(width, gap, order) end
    local minimum = P.EditorPreviewUnits(frame)
    local comfort = math.max(minimum, PREVIEW_COMFORT)
    local room = width - 2 * gap
    for _, step in ipairs(COLUMN_STEPS) do
        local preview = room - step[1] - step[2]
        if preview >= (step[3] and comfort or minimum) then return Measure(step[1], step[2], preview, gap, order) end
    end
    local available = width - LIST_MIN - INSPECTOR_MIN
    local tight = math.max(4, math.min(gap, math.floor((available - minimum) / 2)))
    if noStack or available - 2 * tight >= STACK_BELOW then
        return Measure(LIST_MIN, INSPECTOR_MIN, math.max(1, available - 2 * tight), tight, order)
    end
    local columns = Plain(width, gap, order)
    columns.preview, columns.stacked = columns.inspector, true
    return columns
end

------------------------------------------------------------------ the parts list
-- The list stands beside the preview at every width. The editor places it on every layout; a page that
-- lays out its own columns (Nameplates) calls this with its own bottom gap, and hides the list itself
-- while it shows no parts.
function Shared.PlaceList(ui, columns, bottom)
    local panel, body = ui.elementPanel, ui.body
    local x = ui.auraListEntry and 0 or columns.listX
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", body, "TOPLEFT", x, 0)
    panel:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", x, bottom)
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
    if ui.previewThumb then ui.previewThumb(column, column, height, ui.previewOffset) end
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

-- A reorder changes only three horizontal offsets. Keep ui.columns at the committed order so
-- cancelling never repaints the inspector, recreates the preview or touches the character's view.
local function ShiftColumn(frame, body, channel, bottom)
    local x = channel.value
    if channel.painted == x then return end
    channel.painted = x
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", body, "TOPLEFT", x, 0)
    frame:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", x, bottom or 0)
end

local function PaintOrder(driver)
    local ui, channels = driver.ui, driver.channels
    if not driver.order then return end
    if ui.shiftPair then return ui:shiftPair(channels[1].value) end
    ShiftColumn(ui.elementPanel, ui.body, channels[1], ui.layoutBottom)
    ShiftColumn(ui.inspector, ui.body, channels[2], ui.layoutBottom)
    local preview = channels[3]
    if ui.shiftPreview and preview.painted ~= preview.value then
        preview.painted = preview.value
        ui:shiftPreview(preview.value)
    elseif ui.preview then ShiftColumn(ui.previewColumn, ui.body, preview) end
end

local function CancelOrderTask(ui)
    if ui.orderTask then ui.orderTask:Cancel() ui.orderTask = nil end
end

local function ResetOrder(ui)
    CancelOrderTask(ui)
    local driver = ui.orderMotion
    if driver and driver.order then
        local c, channels = ui.columns, driver.channels
        -- A list tool replaces the two right columns and pins the parts list on the left.
        channels[1].target = ui.auraListEntry and 0 or c.listX
        channels[2].target, channels[3].target = c.inspectorX, c.previewX
        if ui.shiftPair then channels[1].target = PairPosition(c.order) end
        driver:Stop()
        driver.order = nil
    end
end

Shared.ResetLayoutMotion = ResetOrder

local function CanMove(ui, c)
    if not c or ui.auraListEntry then return false end
    if ui.shiftPair then return ui.body:IsVisible() end
    if c.stacked then return false end
    if ui.shiftPreview then return ui.body:IsVisible() end
    if ui.preview then return ui.previewColumn:IsVisible() end
    return ui.expandedLayout and c.preview == 0 and ui.body:IsVisible()
end

local function MoveOrder(ui, order, commit)
    local c, driver = ui.columns, ui.orderMotion
    if not CanMove(ui, c) or not Shared.PageAttached(ui) or M.IsConfigCombatLocked() then
        ResetOrder(ui)
        if commit then ui:Layout() end
        return
    end
    if order == c.order and not (driver and driver.order) then return end
    if not driver then
        driver = M.Widgets.CreateLayoutMotion(ui.body, PaintOrder)
        ui.orderMotion, driver.ui = driver, ui
        for i = 1, 3 do driver.channels[i] = { velocity = 0 } end
    end
    local channels = driver.channels
    if not driver.order then
        channels[1].value, channels[2].value, channels[3].value = c.listX, c.inspectorX, c.previewX
        if ui.shiftPair then channels[1].value = PairPosition(c.order) end
        for i = 1, 3 do channels[i].painted = channels[i].value end
        driver.order = c.order
    end
    local list, inspector, preview = Positions(c.list, c.inspector, c.preview, c.gap, order)
    if commit then
        c.order = order
        if not c.stacked then c.listX, c.inspectorX, c.previewX = list, inspector, preview end
    end
    -- A click during the slide promotes its destination without restarting the motion.
    if driver.order == order then return end
    driver.order = order
    channels[1].target, channels[2].target, channels[3].target = list, inspector, preview
    if ui.shiftPair then channels[1].target = PairPosition(order) end
    M.Widgets.PlayLayoutMotion(driver)
end

-- A tabbed editor can keep the same button while replacing its active body. A pending
-- hover belongs only to the body that requested it. Recheck it before moving any panels.
function Shared.DynamicLayoutButton(head, resolve)
    local ui, pending
    local function Target(commit)
        local current = resolve(commit)
        if ui and ui ~= current then ResetOrder(ui) end
        ui = current
        if ui then CancelOrderTask(ui) end
        return ui
    end
    local button = Shared.LayoutButton(head, function()
        if Target(true) then MoveOrder(ui, View().order, true) end
    end, nil, nil, true, function()
        local editor = resolve()
        return editor and editor.shiftPair ~= nil
    end)
    local function Preview()
        ui.orderTask = nil
        if M.Widgets.IsDropdownOpen(button) and resolve() == ui then MoveOrder(ui, pending) end
    end
    button._msuf2DropdownFocus = function(row, leaving)
        if not Target() then return end
        local c = ui.columns
        if not CanMove(ui, c) then return end
        pending = row and row.value or c.order or "right"
        local driver = ui.orderMotion
        if pending == (driver and driver.order or c.order) then return end
        if not row and not leaving then MoveOrder(ui, pending)
        else ui.orderTask = M.MenuTimer.After(0.040, Preview) end
    end
    button:HookScript("OnHide", function()
        if M.Widgets.IsDropdownOpen(button) then M.Widgets.CloseDropdown() end
        if ui then ResetOrder(ui) ui = nil end
    end)
    return button
end

-- A paired editor can be side by side or vertical. Its owner supplies the geometry
-- for a single blend from settings first (0) to preview first (1).
function Shared.PairLayoutButton(head, refresh, paint)
    local button, driver, task, pending
    local function Saved() return Shared.PreviewFirst() and 1 or 0 end
    local current = Saved()
    local channel = { value = current, target = current, velocity = 0 }
    local function Cancel()
        if task then task:Cancel() task = nil end
    end
    local function Reset()
        Cancel()
        channel.target = Saved()
        if driver then
            driver:Stop()
        else
            channel.value = channel.target
            paint(channel.value)
        end
    end
    local function Move(target)
        if target == channel.target then return end
        if M.IsConfigCombatLocked() then Reset() return end
        if not driver then
            driver = M.Widgets.CreateLayoutMotion(head, function() paint(channel.value) end)
            driver.channels[1] = channel
        end
        channel.target = target
        M.Widgets.PlayLayoutMotion(driver)
    end
    local function Preview()
        task = nil
        if M.Widgets.IsDropdownOpen(button) then Move(pending) end
    end
    button = Shared.LayoutButton(head, function()
        Cancel()
        Move(Saved())
        refresh()
    end, true)
    button._msuf2DropdownFocus = function(row, leaving)
        Cancel()
        pending = row and (row.value == "center" and 1 or 0) or Saved()
        if pending == channel.target then return end
        if not row and not leaving then Move(pending)
        else task = M.MenuTimer.After(0.040, Preview) end
    end
    button:HookScript("OnHide", function()
        if M.Widgets.IsDropdownOpen(button) then M.Widgets.CloseDropdown() end
        Reset()
    end)
    return button, Reset
end

function Shared.EditorLayoutButton(head, ui)
    return Shared.DynamicLayoutButton(head, function() return ui end)
end

local function Layout(ui)
    ResetOrder(ui)
    ui.laidWidth, ui.laidHeight = ui.body:GetWidth(), ui.body:GetHeight()
    local width = math.floor(ui.laidWidth or 0)
    -- Laid out by size (the body's OnSizeChanged; ui:Layout() after a resize).
    if width < 200 then return end
    local columns = Columns(ui.editorHost or ui.mod.editorHost, width, ui.preview ~= nil, nil, ui.body, ui.noStack, ui.expandedLayout)
    ui.columns = columns
    Shared.PlaceList(ui, columns, 0)
    local inspector, band = ui.inspector, Band(ui, columns)
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPLEFT", ui.body, "TOPLEFT", columns.inspectorX, band > 0 and -(band + GAP) or 0)
    inspector:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", columns.inspectorX, 0)
    inspector:SetWidth(columns.inspector)
    PlacePreview(ui, columns, math.floor(ui.laidHeight or 0))
    -- The page is taller by the band while the preview is stacked.
    if ui.fitPage then ui.fitPage() end
    ui:Paint()
end

Shared.Layout = Layout
Shared.AnchorPreviewColumn, Shared.ScrollPreview = AnchorPreviewColumn, ScrollPreview

-- Menu2 detaches a retired page wrapper. Its queued size events can still arrive after a replacement
-- has claimed the same module. Hidden wrappers which are still attached can lay out before display.
function Shared.PageAttached(ui)
    local wrapper = ui.ctx.wrapper
    return not wrapper or wrapper:GetParent() ~= nil
end

------------------------------------------------------------------ the shell
local function NewUi(P, mod, ctx)
    local ui = { ctx = ctx, mod = mod, layerButtons = {}, scope = P.EditorRegistry.Scope(mod), editorHost = P }
    function ui:Paint()
        if self.elementPanel:IsShown() and (not P.NativeInspector or not P.ElementList.Select(self)) then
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
    local held = M.previewHandleDriver
    if held then held._stopPress(held._handle) end
    if ui and mod.editorHost.LeaveFrame then mod.editorHost.LeaveFrame(ui) end
    mod.scope = scope
    if ui then ui.scope = scope end
    if ui and ui.ctx.key == M.activeKey then M._persistentMenuState.lastScope = scope end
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
        if P.M.frame and P.M.frame._msuf2WindowLayoutAnim then return end
        for _, fit in pairs(fitters) do fit() end
    end)
end

local function FillPage(P, ctx, ui, builder, section, module)
    local function Fit() FitPage(P, ctx, ui, builder, section) end
    ui.fitPage = Fit
    Fit()
    if ctx.AddResizeCallback then ctx:AddResizeCallback(Fit) end
    WatchScroll(P)
    local function FitShown() if section:IsVisible() then Fit() end end
    section:HookScript("OnShow", function()
        if P.editorFitters then P.editorFitters[module] = FitShown end
        Fit()
    end)
    if P.editorFitters then P.editorFitters[module] = FitShown end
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
    function ui._msuf2OnPartSelected(fromSection)
        if fromSection or not OverInspector(ui) and not FocusInInspector(ui) then SetHighlightHidden(P, ui, false) end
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

-- Both hosts mount the same editor. Adapters keep their registries, page actions and row providers.
function Shared.Mount(P, ctx, mod, spec, adapter)
    local ui = NewUi(P, mod, ctx)
    if adapter then
        ui.noStack, ui.previewThumb, ui.expandedLayout = true, adapter.thumb, adapter.expandedLayout
    else P.InitEditor(ui, spec, SetScope) end
    local body = spec.body
    if not body then
        local builder = spec.builder or P.W.PageBuilder(ctx)
        if adapter then adapter.header(ctx, builder, mod, spec, ui)
        else Header(ctx, builder, mod, spec, ui) end
        local section = builder:Section(P.Tr(spec.title or "Settings"), spec.height or 640)
        if section.title then section.title:Hide() end
        body = P.Suite.PixelLayoutRegion(CreateFrame("Frame", nil, section))
        body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -8)
        body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 8)
        FillPage(P, ctx, ui, builder, section, spec.module)
    end
    ui.body = body
    if adapter then adapter.list(body, ui, mod)
    else P.ElementList.Build(body, ui) end
    mod.inspector.Build(ui)
    if type(spec.preview) == "function" then
        local column = P.Suite.PixelLayoutRegion(CreateFrame("Frame", nil, body))
        ui.previewColumn = column
        local width = math.floor(body:GetWidth() or 0)
        if width >= 200 then
            AnchorPreviewColumn(ui, Columns(P, width, true, nil, body, ui.noStack, ui.expandedLayout))
        else
            column:SetAllPoints(body)
        end
        column:SetScript("OnMouseWheel", function(_, delta) ScrollPreview(ui, delta) end)
        if adapter then column:EnableMouse(true) end
        ui.preview = spec.preview(ui, column)
        column:SetShown(ui.preview ~= nil)
    end
    return ui
end

local function Attach(P, ctx, spec)
    local mod = Ensure(P, P.EditorRegistry.Module(spec.module))
    if spec.scope then mod.scope = spec.scope end
    mod.scope = mod.scope or mod.spec.scopes[1]
    local ui = Shared.Mount(P, ctx, mod, spec)
    local body = ui.body
    BindPreviewHighlightAutoHide(P, ui)
    if ui.previewColumn then ui.previewColumn:HookScript("OnHide", function() ResetOrder(ui) end) end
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
    function shell.Columns(width, preview, gap, frame, noStack, expanded)
        return Columns(P, width, preview, gap, frame, noStack, expanded)
    end
    function shell.Module(id) return P.EditorRegistry.Module(id) end
    function shell.Register(id, spec, adapter) return Register(P, id, spec, adapter) end
    function shell.Attach(ctx, spec) return Attach(P, ctx, spec) end
    return shell
end
