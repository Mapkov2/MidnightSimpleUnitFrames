--- Menu2/MSUF_Menu2_Window_PageEntry.lua
--- Cold-path page entry construction support: the page context object, the
--- placeholder page and the normal/maximized
--- layout-variant cache (window slot plus the page's declared view state) used
--- while a page is built.
---
--- Split from MSUF_Menu2_Window.lua; it loads before the window shell and reads
--- the live content metrics through M.GetContentMetrics at call time.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local T = M.Theme
local W = M.Widgets
local function SetFrameHeightIfChanged(frame, height)
    if not (frame and frame.SetHeight) then return end
    local _, CONTENT_H = M.GetContentMetrics()
    height = tonumber(height) or CONTENT_H
    if frame._msuf2LastMenuHeight == height then return end
    frame:SetHeight(height)
    frame._msuf2LastMenuHeight = height
end
local function ApplyContextContentHeight(entry, wrapper, height)
    if type(entry) ~= "table" then return end
    local _, CONTENT_H = M.GetContentMetrics()
    height = math.max(CONTENT_H, tonumber(height) or CONTENT_H)
    entry.height = height
    SetFrameHeightIfChanged(wrapper, height)
    if not entry.hiddenBuild and M.scrollChild then
        SetFrameHeightIfChanged(M.scrollChild, height)
        if M.scrollFrame then
            M.scrollFrame._msuf2MaxScroll = nil
            M.scrollFrame._msuf2SmoothScrollTarget = nil
            if M.scrollFrame._msuf2RefreshScrollBar then M.scrollFrame:_msuf2RefreshScrollBar() end
        end
    end
end
local function CreateContext(key, wrapper, entry)
    wrapper._msuf2PageEntry = entry
    wrapper._msuf2PageRoot = true
    local CONTENT_W = M.GetContentMetrics()
    local ctx = {
        key = key,
        wrapper = wrapper,
        entry = entry,
        refreshers = entry.refreshers,
        width = CONTENT_W - 32,
        fullWidth = CONTENT_W - 32,
        hiddenBuild = entry.hiddenBuild == true,
    }
    entry.context = ctx
    function ctx:SetContentHeight(height)
        entry.contentHeight = tonumber(height)
        local _, CONTENT_H = M.GetContentMetrics()
        height = math.max(CONTENT_H, tonumber(height) or CONTENT_H)
        if ctx._msuf2DeferContentHeight then
            entry.height = height
            entry._msuf2PendingContentHeight = height
            return
        end
        ApplyContextContentHeight(entry, wrapper, height)
    end
    function ctx:AddRefresher(fn)
        M.AddRefresher(ctx, fn)
    end
    function ctx:AddResizeCallback(fn)
        entry.resizeCallbacks = entry.resizeCallbacks or {}
        entry.resizeCallbacks[#entry.resizeCallbacks + 1] = fn
    end
    return ctx
end
local function BuildPlaceholderPage(ctx, requestedKey)
    local b = W.PageBuilder(ctx)
    local sec = b:Section("Native page missing", 130)
    W.Text(sec, "This native page is not implemented yet.", 16, -40, ctx.width - 32, T.colors.muted)
    W.Text(sec, M.Format("Requested page: %s", tostring(requestedKey or "unknown")), 16, -68, ctx.width - 32, T.colors.dim)
    ctx:SetContentHeight(210)
end
-- A page whose spec declares variantKey(key) caches one entry per view state
-- (the Dashboard's open disclosures, for example) next to the window slot, so
-- switching back to a view it already built shows that entry again instead of
-- building a new frame tree. The composite slot strings are memoized: a page
-- selection allocates nothing for them.
local VARIANT_SLOTS = { normal = {}, maximized = {} }
-- The page widths (the window's content width less the 32 gutter) at which the Profiles page lays itself out
-- differently: specialization columns, management cards, hero stack, import columns (Public/MSUF_Menu2_Profiles.lua).
local PROFILES_WIDTH_EDGES = { 640, 720, 760, 980, 1120, 1180, 1380 }
-- The page is laid out for the lower edge of its step, so it also fits when the window gets narrower within the step.
function M.ProfilesLayoutWidth(content)
    for i = #PROFILES_WIDTH_EDGES, 1, -1 do
        if content >= PROFILES_WIDTH_EDGES[i] then return PROFILES_WIDTH_EDGES[i] end
    end
end
-- Only discrete changes in page structure need another tree. Size commits
-- within a structure reflow its existing native frames instead of retiring them.
local function ResponsiveLayoutClass(key)
    local width = M.GetContentMetrics()
    if key == "home" then
        local cardWidth = width - 44
        return (width < 744 and "intro-small" or "intro-large")
            .. (cardWidth < 390 and "/tall-hero" or "/hero")
            .. (cardWidth < 420 and "/reset-wrap" or "/reset")
            .. (cardWidth < 458 and "/suite-stack" or "/suite-row")
            .. (cardWidth < 520 and "/plain" or "/pill")
            .. (cardWidth < 560 and "/stack" or cardWidth < 800 and "/bottom" or "/inline")
            .. (cardWidth < 590 and "/wrapped" or "/row")
            .. (cardWidth < 680 and "/one" or cardWidth < 960 and "/two" or "/three")
    elseif key == "classpower" then
        return width < 712 and "compact" or "columns"
    elseif key == "gameplay" then
        return width < 652 and "compact" or "columns"
    elseif key == "swingtimers" then
        return width < 692 and "compact" or "columns"
    elseif key == "gf_bars" or key:match("^uf_") then
        return width < 832 and "compact" or "columns"
    elseif key == "opt_colors" then
        -- UNIT_TWO_COLUMNS and BAR_TWO_COLUMNS (Public/MSUF_Menu2_Colors_Frames.lua) plus the page's 32 gutter.
        return width < 832 and "stacked" or width < 956 and "stacked-bars" or "columns"
    elseif key == "profiles" then
        return "step" .. (M.ProfilesLayoutWidth(width - 32) or 0)
    end
    return "fixed"
end
local function CurrentPageLayoutSlot(key)
    local slot = M.frame and M.frame._msuf2WindowState == "maximized" and "maximized" or "normal"
    slot = slot .. ":" .. ResponsiveLayoutClass(key or "")
    if not VARIANT_SLOTS[slot] then VARIANT_SLOTS[slot] = {} end
    local spec = key and M.PageDescriptor(key)
    local variantKey = spec and spec.variantKey
    if not variantKey then return slot end
    local variant = variantKey(key)
    if variant == nil or variant == "" then return slot end
    local bySlot = VARIANT_SLOTS[slot]
    local composite = bySlot[variant]
    if not composite then
        composite = slot .. "|" .. tostring(variant)
        bySlot[variant] = composite
    end
    return composite
end
-- Native anchors resize the decoration, headers and preview hosts. Explicit
-- full-width surfaces/text follow the same gutter; compact controls keep their
-- requested width and are clamped again by MoveWidget below. This runs only
-- at a committed selection/resize, never on the window animation's ticks.
local ResizePageSurface
local function ResizeGridItem(parent, item, oldWidth, width, grid)
    local kind = item:GetObjectType()
    if kind == "Texture" then return end
    local point, relative, relativePoint, x, y = item:GetPoint()
    if relative ~= parent or point ~= relativePoint or (point ~= "TOPLEFT" and point ~= "LEFT") then return end
    local basis = grid.owner and grid.owner.width or width
    local previous = grid.basis or oldWidth
    local inset = grid.inset or 32
    local oldColumn = math.floor((previous - inset - grid.gap * (grid.count - 1)) / grid.count)
    local column = math.floor((basis - inset - grid.gap * (grid.count - 1)) / grid.count)
    local index = math.max(0, math.min(grid.count - 1,
        math.floor((x - (grid.left or 16)) / (oldColumn + grid.gap) + 0.2)))
    local itemWidth = item._msuf2RequestedWidth or item._msuf2RowWidth or item:GetWidth()
    if itemWidth >= oldWidth - 64 then return end
    local newX = x + index * (column - oldColumn)
    item:ClearAllPoints()
    item:SetPoint(point, parent, relativePoint, newX, y)
    if item._msuf2ContextLayoutParent == parent then item._msuf2ContextLayoutX = newX end
    if itemWidth >= oldColumn - 64 then
        local newWidth = math.max(1, itemWidth + column - oldColumn)
        if kind == "FontString" then
            item:SetWidth(newWidth)
        else
            item._msuf2RequestedWidth = newWidth
            if item._msuf2SetLayoutWidth then
                item:_msuf2SetLayoutWidth(newWidth)
                if item._msuf2HideValueBox then
                    if item.editBox then item.editBox:Hide() end
                    for _, button in ipairs(item._msuf2StepButtons or {}) do button:Hide() end
                end
            elseif item._msuf2ControlKind == "toggle" then
                if item._msuf2Label then item._msuf2Label:SetWidth(newWidth) end
            else
                ResizePageSurface(item, newWidth)
            end
        end
    end
end
ResizePageSurface = function(frame, width, oldWidth)
    oldWidth = oldWidth or frame:GetWidth()
    local delta = width - oldWidth
    local ownGrid = frame._msuf2ResizeGrid
    if delta == 0 and not (ownGrid and ownGrid.owner and ownGrid.basis ~= ownGrid.owner.width) then return end
    local children = { frame:GetChildren() }
    local grid = frame._msuf2ResizeGrid
    if grid then
        for i = 1, #children do ResizeGridItem(frame, children[i], oldWidth, width, grid) end
    end
    for i = 1, #children do
        local child = children[i]
        local childWidth = child:GetWidth()
        local accordion = child._msuf2CollapsibleEntry
        local column = child._msuf2ResizeColumn
        if accordion and accordion.body == child then
            ResizePageSurface(child, math.min(width, M.formContentMaxWidth or 980))
        elseif column then
            local columnWidth = math.max(column.min or 1,
                math.floor((width - column.left - column.right - column.gap * (column.count - 1)) / column.count))
            ResizePageSurface(child, columnWidth)
            child:ClearAllPoints()
            child:SetPoint("TOPLEFT", frame, "TOPLEFT", column.left + (column.index - 1) * (columnWidth + column.gap), column.y)
            child._msuf2ContextColorLeft = column.left + (column.index - 1) * (columnWidth + column.gap)
            child._msuf2ContextColorWidth = columnWidth
        elseif childWidth >= oldWidth - 64 then
            ResizePageSurface(child, math.max(1, childWidth + delta))
        end
    end
    local regions = { frame:GetRegions() }
    if grid then
        for i = 1, #regions do ResizeGridItem(frame, regions[i], oldWidth, width, grid) end
    end
    for i = 1, #regions do
        local region = regions[i]
        if region:GetObjectType() == "FontString" and region:GetWidth() >= oldWidth - 72 then
            region:SetWidth(math.max(1, region:GetWidth() + delta))
        end
    end
    if grid then grid.basis = grid.owner and grid.owner.width or width end
    if frame._msuf2Width then frame._msuf2Width = width end
    frame:SetWidth(width)
end
local function ResizePageControl(widget)
    local parent = widget._msuf2ContextLayoutParent
    if parent then
        W.MoveWidget(widget, parent, widget._msuf2ContextLayoutX, widget._msuf2ContextLayoutY,
            widget._msuf2RequestedWidth)
        if widget._msuf2HideValueBox then
            if widget.editBox then widget.editBox:Hide() end
            for _, button in ipairs(widget._msuf2StepButtons or {}) do button:Hide() end
        end
    end
end
local function ResizePageEntry(entry, width, height)
    local ctx = entry.context
    if not ctx then return end
    -- The window's size handler can give the wrapper its new width before this runs; the sections still have the old one.
    local oldWidth = entry.layoutWidth - 12
    local builders = ctx._msuf2PageBuilders or {}
    for i = 1, #builders do
        local builder = builders[i]
        local parentWidth = builder.parent == entry.wrapper and oldWidth or builder.parent:GetWidth()
        builder._msuf2ResizeWidthOffset = parentWidth - builder.width
    end
    ctx.width, ctx.fullWidth = width - 32, width - 32
    if ctx.resizeWidthOwner then ctx.resizeWidthOwner.width = ctx.width end
    ResizePageSurface(entry.wrapper, width - 12, oldWidth)
    -- Docked headers live outside the wrapper; parked headers were already
    -- resized above. Keep their restore geometry current before size callbacks
    -- can reactivate them, then reflow only any still-outdated subtree.
    local widthDelta = width - entry.layoutWidth
    if widthDelta ~= 0 then
        for i = 1, #(entry.pageHeaders or {}) do
            local record = entry.pageHeaders[i]
            if not record.disposed then
                record.originalWidth = math.max(1, record.originalWidth + widthDelta)
                ResizePageSurface(record.section, record.originalWidth)
            end
        end
    end
    for i = #builders, 1, -1 do
        local builder = builders[i]
        builder.width = math.max(1, builder.parent:GetWidth() - builder._msuf2ResizeWidthOffset)
        if builder.ctx ~= ctx then builder.ctx.width = builder.width end
        builder._msuf2LastContentHeight = nil
        builder:RelayoutCollapsibles()
    end
    for i = 1, #(entry.searchWidgets or {}) do
        ResizePageControl(entry.searchWidgets[i])
    end
    for i = 1, #(entry.resizeCallbacks or {}) do entry.resizeCallbacks[i]() end
    entry.layoutWidth, entry.layoutHeight = width, height
    ApplyContextContentHeight(entry, entry.wrapper, entry.contentHeight or entry.height)
end
local function PageStorageSlot(key, slot)
    if key:match("^uf_") or key == "gf_auras" then return slot:match("^[^|]+") end
    return slot
end
local function PageEntryMatchesLayout(entry, slot)
    if type(entry) ~= "table" then return false end
    if PageStorageSlot(entry.key, entry.layoutSlot) ~= PageStorageSlot(entry.key, slot) then return false end
    local width, height = M.GetContentMetrics()
    if entry.layoutWidth ~= width or entry.layoutHeight ~= height then ResizePageEntry(entry, width, height) end
    return true
end
local function RehydratePageAccordion(entry)
    for _, section in pairs(entry.sections or {}) do
        local collapsible = section._msuf2CollapsibleEntry
        if collapsible then
            local saved = M.accordionState[collapsible.stateKey]
            local wanted = saved == nil and collapsible.defaultOpen or saved == true
            collapsible._msuf2AutoOpened = nil
            if collapsible.open ~= wanted then collapsible.SetOpenImmediate(wanted) end
        end
    end
end
local function RestorePageEntryRegistrations(entry)
    if type(entry) ~= "table" or type(entry.searchWidgets) ~= "table"
        or type(M.RegisterSearchWidget) ~= "function"
    then
        return
    end
    for i = 1, #entry.searchWidgets do
        local widget = entry.searchWidgets[i]
        local meta = widget and widget._msuf2SearchMeta
        if widget and type(meta) == "table" then
            -- Pooled preview controls can belong to both retained layouts.
            -- Their membership already exists here; registration must not append it again.
            widget._msuf2SearchOwnerEntry = entry
            M.RuntimeControlCatalog.RestoreWidget(widget)
            M.RegisterSearchWidget(widget, meta)
        end
    end
end
local function RememberPageLayoutVariant(key, entry)
    if type(entry) ~= "table" then return end
    local variants = M._msuf2PageLayoutVariants[key]
    if type(variants) ~= "table" then
        variants = {}
        M._msuf2PageLayoutVariants[key] = variants
    end
    local storageSlot = PageStorageSlot(key, entry.layoutSlot)
    local previous = variants[storageSlot]
    if previous and previous ~= entry and previous.wrapper then
        previous._msuf2Invalidated = true
        M.DisposePageHeader(previous)
        previous.wrapper:Hide()
        previous.wrapper:SetParent(nil)
    end
    variants[storageSlot] = entry
end
M.Assign(M, {
    SetFrameHeightIfChanged = SetFrameHeightIfChanged, CreateContext = CreateContext,
    ResizePageSurface = ResizePageSurface,
    BuildPlaceholderPage = BuildPlaceholderPage,
    PageStorageSlot = PageStorageSlot,
    CurrentPageLayoutSlot = CurrentPageLayoutSlot, PageEntryMatchesLayout = PageEntryMatchesLayout,
    RehydratePageAccordion = RehydratePageAccordion,
    RestorePageEntryRegistrations = RestorePageEntryRegistrations, RememberPageLayoutVariant = RememberPageLayoutVariant,
})

function M.DisposePageHeader(entry)
    if type(entry) ~= "table" then return end
    -- Discarded wrappers can still retain their entry through widget scripts.
    if entry.barsPainter or entry.extrasPainter then entry.barsPainter, entry.extrasPainter = nil, nil end
    local records = entry.pageHeaders
    if type(records) ~= "table" or #records == 0 then return end
    local active = M.scrollFrame and M.scrollFrame._msuf2StickyPageHeaders
    if type(active) == "table" then
        for i = 1, #active do
            if active[i] and active[i].entry == entry then
                M.SetActivePageHeader(nil)
                break
            end
        end
    end
    for i = #records, 1, -1 do
        local record = records[i]
        if record and record.Dispose then record:Dispose() end
    end
end
