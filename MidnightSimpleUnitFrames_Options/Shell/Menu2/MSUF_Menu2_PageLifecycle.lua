--- Owns page construction, cache disposal and deferred visibility/preview work.
--- Window owns geometry; live metrics are read only when a page is built.
local _, MSUF = ...
local M = MSUF.MSUF2
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_PageLifecycle.lua")
local T = M.Theme
local C_Timer = M.MenuTimer
local ALIASES = M.ALIASES
local EnsurePersistentMenuState = M.EnsurePersistentMenuState
local SearchBridge = M.SearchBridge
local ClearSearchRegistryPage = SearchBridge.ClearSearchRegistryPage
local MarkSearchIndexDirty = SearchBridge.MarkSearchIndexDirty
local BumpSearchInputSerial = SearchBridge.BumpSearchInputSerial
local CancelSearchBackgroundIndex = SearchBridge.CancelSearchBackgroundIndex
M.pages = M.pages or {}
M.pageOrder = M.pageOrder or {}
M.cache = M.cache or {}
M._msuf2PageLayoutVariants = M._msuf2PageLayoutVariants or {}

local function ApplyScrollMetrics()
    local CONTENT_W, CONTENT_H = M.GetContentMetrics()
    if not M.scrollChild then return end
    local height = CONTENT_H
    local entry = M.activeKey and M.cache and M.cache[M.activeKey]
    if entry and tonumber(entry.height) then height = math.max(height, entry.height) end
    M.scrollChild:SetSize(CONTENT_W - 12, height)
    if entry and entry.wrapper then entry.wrapper:SetSize(CONTENT_W - 12, height) end
    if M.scrollFrame and M.scrollFrame._msuf2RefreshScrollBar then M.scrollFrame:_msuf2RefreshScrollBar() end
end
local VISIBLE_SETTLE_RELAYOUT = { refreshUntrackedState = true }
local function QueueVisiblePageLayoutSettle(key, entry)
    if type(entry) ~= "table" then return end
    local width, height = M.GetContentMetrics()
    if entry._msuf2VisibleLayoutWidth == width and entry._msuf2VisibleLayoutHeight == height
        and entry._msuf2VisibleLayoutRevision == M._msuf2MenuDataRevision
        and entry._msuf2VisibleLayoutSlot == entry.layoutSlot
        and entry._msuf2VisibleContentHeight == entry.height
    then return end
    local queued = entry._msuf2VisibleLayoutSettleQueued
    if queued and queued.active then return end
    local function Settle()
        entry._msuf2VisibleLayoutSettleQueued = nil
        if M.activeKey ~= key or not M.cache or M.cache[key] ~= entry then return end
        if not (M.frame and M.frame.IsShown and M.frame:IsShown()) then return end
        if not (entry.wrapper and entry.wrapper.IsShown and entry.wrapper:IsShown()) then return end

        -- A fresh WoW client can accept the first custom semibold SetFont call
        -- before its glyph metrics are renderable. Reapply this page's fonts
        -- once after visibility and fall back immediately when the requested
        -- face still cannot render text. Cached pages pay this cost only once.
        if not entry._msuf2VisibleFontSettled and T then
            -- This is the one-shot visibility retry for freshly created font
            -- strings, not a font-setting change. Preserve the resolved-path
            -- cache populated while the page was built.
            if T.SettlePageFonts then
                T.SettlePageFonts(entry)
            elseif type(entry.fontStrings) == "table" then
                T.RefreshMenuFontStrings(entry.fontStrings, true, true)
            else
                T.RefreshMenuFonts(entry.wrapper, true, true)
            end
            entry._msuf2VisibleFontSettled = true
        end

        -- A cached/new page can become visible in the same layout turn in
        -- which its accordion headers were created. If their anchored width
        -- resolved before OnSizeChanged was hooked, the first label layout can
        -- retain a zero-width span until an unrelated menu scale/resize event.
        -- Refresh once after visibility has settled; this is cold-path work and
        -- installs no recurring handler.
        local builders = {}
        local seenBuilders = {}
        for _, body in pairs(entry.sections or {}) do
            local section = body and body._msuf2CollapsibleEntry
            if section then
                if type(section._msuf2RefreshLayout) == "function" then
                    section._msuf2RefreshLayout()
                end
                local builder = section.builder
                if builder and not seenBuilders[builder] then
                    seenBuilders[builder] = true
                    builders[#builders + 1] = builder
                end
            end
        end
        for i = 1, #builders do
            local builder = builders[i]
            if type(builder.RelayoutCollapsibles) == "function" then
                builder:RelayoutCollapsibles(VISIBLE_SETTLE_RELAYOUT)
            end
        end
        ApplyScrollMetrics()
        entry._msuf2VisibleLayoutWidth, entry._msuf2VisibleLayoutHeight = M.GetContentMetrics()
        entry._msuf2VisibleLayoutRevision = M._msuf2MenuDataRevision
        entry._msuf2VisibleLayoutSlot = entry.layoutSlot
        entry._msuf2VisibleContentHeight = entry.height
    end
    entry._msuf2VisibleLayoutSettleQueued = C_Timer.After(0, Settle)
end
local fixedPreviewRestoreSerial = 0
local fixedPreviewExpandIntentSerial = 0
local fixedPreviewRebuildExpandPageKey
local function ActiveFixedPreviewIsExpanded(pageKey)
    local expander = M._msuf2ActiveFixedPreviewExpander
    return expander and expander.expanded == true and not expander.disposed
        and (not pageKey or not expander.pageKey or expander.pageKey == pageKey)
end
function M.RememberFixedPreviewExpansionForRebuild(pageKey)
    if not ActiveFixedPreviewIsExpanded(pageKey) then return false end
    fixedPreviewRebuildExpandPageKey = pageKey or M.activeKey
    return fixedPreviewRebuildExpandPageKey ~= nil
end
function M.ConsumeFixedPreviewExpansionForSelection(pageKey)
    local restore = ActiveFixedPreviewIsExpanded()
        or fixedPreviewRebuildExpandPageKey == pageKey
        or (M.ShouldExpandFixedPreview())
    fixedPreviewRebuildExpandPageKey = nil
    return restore == true and not M._msuf2DeferPreviewExpansionForResize
end
local function FixedPreviewExpanderForEntry(entry)
    local records = type(entry) == "table" and entry.pageHeaders or nil
    if type(records) ~= "table" then return nil end
    for i = 1, #records do
        local expander = records[i] and records[i].previewExpander
        if expander and not expander.disposed and type(expander.Open) == "function" then return expander end
    end
    return nil
end
local function RestoreExpandedFixedPreview(key, entry, serial, options)
    options = type(options) == "table" and options or {}
    local pendingIntent = options.pendingIntent
    local resolved = false
    local function TryRestore()
        if resolved or serial ~= fixedPreviewRestoreSerial or M.activeKey ~= key
            or not (M.cache and M.cache[key] == entry)
        then
            resolved = true
            return
        end
        local frame = M.frame
        if pendingIntent and not (frame and frame._msuf2PendingFixedPreviewExpand == pendingIntent) then
            resolved = true
            return
        end
        local expander = FixedPreviewExpanderForEntry(entry)
        if not expander then return end
        -- Responsive headers can wrap differently after the new page variant
        -- is built. A resize-grip shrink therefore decides against the NEW
        -- stack, never against stale pre-rebuild geometry.
        if options.autoCompactIfNoFit == true
            and type(expander.CanFitPreferredExpansion) == "function"
            and expander:CanFitPreferredExpansion() == false
        then
            resolved = true
            return
        end
        if pendingIntent then
            -- Consume only when the current page actually has an expander to
            -- satisfy the request. Until here, deferred Unit construction keeps
            -- the exact same intent alive across the bounded retry window.
            frame._msuf2PendingFixedPreviewExpand = nil
        end
        if expander.expanded == true then
            resolved = true
            local grew = options.ensureRoom == true and M.EnsureFixedPreviewExpansionRoom(expander, options.animate)
            if options.animate and not grew then expander:AnimateExpansion() end
        elseif expander:Open(options.reason or "WINDOW_LAYOUT_RESTORE", {
            preserveExpandedZoom = true, animate = options.animate,
        }) then
            resolved = true
        elseif pendingIntent and not frame._msuf2PendingFixedPreviewExpand
            and pendingIntent.serial == fixedPreviewExpandIntentSerial
            and M.activeKey == key and M.cache and M.cache[key] == entry
        then
            -- A temporarily hidden/not-yet-owned renderer can reject Open even
            -- after it exists. Restore the same intent for the remaining retry;
            -- never overwrite a newer user action.
            frame._msuf2PendingFixedPreviewExpand = pendingIntent
        end
    end
    TryRestore()
    if resolved or not (C_Timer and C_Timer.After) then return end
    -- Unit previews create their shared renderer on the first visible frame;
    -- Group and Class previews normally restore synchronously. These bounded
    -- retries cover that one deferred construction without adding a ticker.
    C_Timer.After(0, TryRestore)
    C_Timer.After(0.05, TryRestore)
end
function M.ClearPendingFixedPreviewExpansion(pageKey)
    local frame = M.frame
    local pending = frame and frame._msuf2PendingFixedPreviewExpand
    if pending and pageKey and pending.pageKey ~= pageKey then return false end
    -- Also invalidate already-scheduled Unit construction retries. This closes
    -- the A -> B -> A and hide -> show windows where activeKey/cache identity can
    -- otherwise become true again before a 0.05-second retry fires.
    fixedPreviewRestoreSerial = fixedPreviewRestoreSerial + 1
    fixedPreviewExpandIntentSerial = fixedPreviewExpandIntentSerial + 1
    if frame then frame._msuf2PendingFixedPreviewExpand = nil end
    return pending ~= nil
end
function M.ResolvePendingFixedPreviewExpansion(frame)
    frame = frame or M.frame
    local pending = frame and frame._msuf2PendingFixedPreviewExpand
    if not pending then return false end
    -- Replacement animations inherit the intent. Only the newest settled
    -- layout may decide whether the full canvas needs more window height.
    if frame._msuf2WindowLayoutAnim then return false end
    local key = pending.pageKey
    local entry = key and M.cache and M.cache[key]
    if pending.serial ~= fixedPreviewExpandIntentSerial or M.activeKey ~= key
        or not entry or (frame.IsShown and not frame:IsShown())
    then
        frame._msuf2PendingFixedPreviewExpand = nil
        return false
    end
    fixedPreviewRestoreSerial = fixedPreviewRestoreSerial + 1
    RestoreExpandedFixedPreview(key, entry, fixedPreviewRestoreSerial, {
        reason = "DEFERRED_EXPLICIT_EXPAND",
        ensureRoom = true,
        animate = true,
        pendingIntent = pending,
    })
    return true
end
-- Logical view keys still drive selection/search; unit pages store only their
-- structural layout and rebind each independent area inside that page.
local function UnitTexturePageView(key, spec)
    local unit = key:match("^uf_(.+)$")
    if not unit then return end
    local viewKey = spec.variantKey
    spec.variantKey = function(pageKey)
        local slots = M.unitTexLayerSlot
        local slot = tonumber(slots and slots[unit]) or 1
        if slot < 1 or slot > 3 then slot = 1 end
        return (viewKey and viewKey(pageKey) or "") .. ":texture:" .. slot
    end
    local stateKeys = {}
    for name, owned in pairs(spec.viewStateKeys or {}) do stateKeys[name] = owned end
    stateKeys.unitTexLayerSlot = true
    spec.viewStateKeys = stateKeys
end
--- Optional page spec fields read here:
---   version         a bump drops every cached entry of the page;
---   variantKey(key) names the page's current view state (a short string). Each
---                   view keeps its own cached entry, so switching back to a view
---                   built before shows that entry again. Unit pages instead select
---                   their independent areas inside one structural page entry;
---   viewStateKeys   set of the menu state names variantKey reads. A search route
---                   that changes only these switches the view instead of rebuilding;
---   rebuildsItself  true when the page's frame structure follows its saved data
---                   from the first build on (see M.PageRebuildsItself).
---   refreshInPlace  true when pooled rows handle keep-scroll editor refreshes;
---   copyLink        true for a unit page whose editor owns its rows: the hidden build
---                   only registers the page's copy link (EditorPilot.RegisterCopyLink).
M.editorSources = {}
-- Castbars is an editor source without a navigation page of its own; code that looks pages up by key (titles) still finds its descriptor.
setmetatable(M.pages, { __index = function(_, key)
    if key == "opt_castbar" then return M.editorSources[key] end
end })
function M.RegisterEditorSource(key, spec)
    UnitTexturePageView(key, spec)
    M.editorSources[key] = spec
end
function M.PageDescriptor(key)
    return M.pages[key] or M.editorSources[key]
end
function M.RegisterPage(key, spec)
    if type(key) ~= "string" or type(spec) ~= "table" then return end
    if M.editorSources[key] then M.editorSources[key] = spec return end
    UnitTexturePageView(key, spec)
    if not M.pages[key] then M.pageOrder[#M.pageOrder + 1] = key end
    M.pages[key] = spec
end
-- A page rebuilds itself when an edit changes its frame structure, not just
-- the values its controls show: a list row added or removed, a lane switched.
-- The page then invalidates itself while on screen (directly or through
-- RebuildPageKeepingScroll). Undo, redo and page resets rebuild exactly these
-- pages; every other page repaints in place through its refreshers.
local selfRebuildingPages = {}
function M.PageRebuildsItself(key)
    local spec = key and M.pages[key]
    if spec and spec.refreshInPlace then return false end
    return selfRebuildingPages[key] == true or (spec ~= nil and spec.rebuildsItself == true)
end
local function MenuShown()
    local frame = M.frame
    return frame ~= nil and frame.IsShown ~= nil and frame:IsShown() == true
end
local InvalidatePageEntries
local BUILD_LAYOUT_ONLY_RELAYOUT = { skipStateRefresh = true }
-- The content height of a copy-link page (spec.copyLink), whose hidden build holds no rows.
local COPY_LINK_PAGE_HEIGHT = 42
local function RelayoutBuiltPageBuilders(ctx)
    local builders = ctx._msuf2PageBuilders
    if type(builders) ~= "table" then return end
    local nestedLayoutChanged = false
    for i = 1, #builders do
        local builder = builders[i]
        if builder and builder._msuf2RelayoutPending and builder.RelayoutCollapsibles then
            builder._msuf2RelayoutPending = nil
            local changed = builder:RelayoutCollapsibles(BUILD_LAYOUT_ONLY_RELAYOUT)
            if changed and builder.parent ~= ctx.wrapper then nestedLayoutChanged = true end
        end
    end
    -- Nested builders can resize their owning collapsible while they
    -- relayout. Reflow the page-level builder once more afterwards so
    -- its final cursor, not an earlier nested height, owns the page.
    if nestedLayoutChanged then
        for i = 1, #builders do
            local builder = builders[i]
            if builder and builder.parent == ctx.wrapper and builder.RelayoutCollapsibles then
                builder:RelayoutCollapsibles(BUILD_LAYOUT_ONLY_RELAYOUT)
            end
        end
    end
end
local function BuildPageEntry(key, hidden)
    local CONTENT_W, CONTENT_H = M.GetContentMetrics()
    if not M.scrollChild then return nil end
    key = ALIASES[key or ""] or key or "home"
    local spec = M.PageDescriptor(key)
    if M.editorSources[key] and not hidden then return nil end
    local specVersion = spec and spec.version
    local layoutVersion = M._msuf2LayoutVersion or 0
    local layoutSlot = M.CurrentPageLayoutSlot(key)
    local storageSlot = M.PageStorageSlot(key, layoutSlot)
    local cached = M.cache and M.cache[key]
    if cached and (cached._msuf2BuildIncomplete or (specVersion and cached.version ~= specVersion)) then
        InvalidatePageEntries(key)
        cached = nil
    end
    local registryCleared = false
    if cached and not M.PageEntryMatchesLayout(cached, layoutSlot) then
        if cached.wrapper and cached.wrapper.Hide then cached.wrapper:Hide() end
        ClearSearchRegistryPage(key)
        registryCleared = true
        M.cache[key] = nil
        local variants = M._msuf2PageLayoutVariants[key]
        local variant = type(variants) == "table" and variants[storageSlot] or nil
        if M.PageEntryMatchesLayout(variant, layoutSlot)
            and (not specVersion or variant.version == specVersion)
            and variant._msuf2Invalidated ~= true
        then
            cached = variant
            cached.layoutVersion = layoutVersion
            -- The view was last painted while another one was on screen, and
            -- the selector that left it already repainted itself with the new
            -- value: its refreshers run again whenever it comes back.
            cached._msuf2RefreshRevision = nil
            M.cache[key] = cached
            M.RestorePageEntryRegistrations(cached)
            M.RehydratePageAccordion(cached)
        else
            cached = nil
        end
    end
    if cached and cached.hiddenBuild and not hidden then
        M.DisposePageHeader(cached)
        if cached.wrapper and cached.wrapper.Hide then cached.wrapper:Hide() end
        if cached.wrapper and cached.wrapper.SetParent then cached.wrapper:SetParent(nil) end
        local variants = M._msuf2PageLayoutVariants[key]
        if type(variants) == "table" and variants[M.PageStorageSlot(key, cached.layoutSlot)] == cached then
            variants[M.PageStorageSlot(key, cached.layoutSlot)] = nil
        end
        M.cache[key] = nil
        cached = nil
    end
    if cached then
        cached.layoutSlot = layoutSlot
        return cached
    end
    if not registryCleared then ClearSearchRegistryPage(key) end
    local wrapper = PixelLayoutRegion(CreateFrame("Frame", nil, M.scrollChild))
    wrapper._msuf2PageWrapper = true
    wrapper:SetPoint("TOPLEFT", M.scrollChild, "TOPLEFT", 0, 0)
    wrapper:SetSize(CONTENT_W - 12, CONTENT_H)
    -- Building is always passive. SelectPage commits the entry, activates its
    -- optional fixed header, and only then reveals the completed wrapper.
    if wrapper.Hide then wrapper:Hide() end
    local entry = {
        key = key,
        _msuf2BuildIncomplete = true,
        wrapper = wrapper,
        refreshers = {},
        fontStrings = {},
        searchWidgets = {},
        height = CONTENT_H,
        version = specVersion,
        layoutVersion = layoutVersion,
        layoutSlot = layoutSlot,
        layoutWidth = CONTENT_W,
        layoutHeight = CONTENT_H,
        hiddenBuild = hidden == true,
    }
    M.cache[key] = entry
    M.RememberPageLayoutVariant(key, entry)
    local ctx = M.CreateContext(key, wrapper, entry)
    entry._msuf2PendingContentHeight = nil
    ctx._msuf2DeferContentHeight = true
    local result
    if spec and (spec.copyLink or type(spec.build) == "function") then
        entry._msuf2Building = true
        ctx._msuf2Building = true
        if spec.copyLink then
            ctx:SetContentHeight(COPY_LINK_PAGE_HEIGHT)
            M.EditorPilot.RegisterCopyLink(key)
        else
            result = spec.build(ctx)
        end
        ctx._msuf2Building = nil
        entry._msuf2Building = nil
        RelayoutBuiltPageBuilders(ctx)
    else
        M.BuildPlaceholderPage(ctx, key)
    end
    local finalHeight = tonumber(result) or entry._msuf2PendingContentHeight or entry.height or CONTENT_H
    ctx._msuf2DeferContentHeight = nil
    entry._msuf2PendingContentHeight = nil
    ctx:SetContentHeight(finalHeight)
    if hidden and wrapper.Hide then wrapper:Hide() end
    -- A builder may settle its own view state while it builds (the changelog
    -- picks its selected release on the first build). Key the entry by the
    -- view it was actually built for, or the next selection would miss it.
    local builtSlot = M.CurrentPageLayoutSlot(key)
    if builtSlot ~= layoutSlot then
        local variants = M._msuf2PageLayoutVariants[key]
        if type(variants) == "table" and variants[storageSlot] == entry then variants[storageSlot] = nil end
        entry.layoutSlot = builtSlot
        M.RememberPageLayoutVariant(key, entry)
    end
    entry._msuf2BuildIncomplete = nil
    return entry
end
-- True when a page with declared views is still showing the view it was
-- built for. Pages without variantKey keep the old rule: the cached entry of
-- the active page is shown as it is.
local function EntryShowsCurrentView(entry, key, spec)
    if not (spec and spec.variantKey) then return true end
    return entry.layoutSlot == M.CurrentPageLayoutSlot(key)
end
-- Cold-path public entry point used by Search. Callers must
-- invoke it only after an explicit menu interaction; it intentionally creates
-- and caches the requested page's real controls so RuntimeControlCatalog stays
-- the single executable source of truth.
M.BuildPageEntry = BuildPageEntry
local function CatchUpMenuFont(entry)
    if entry.wrapper._msuf2PendingMenuFont then T.RefreshMenuFonts(entry.wrapper, false, true) end
end
local function RestoreEditorLayout(key, from, to, resume)
    if not resume then
        -- Explicit and history routes start from the destination. Its rows are local, its tab state is shared.
        to.mod.scope = to.scope
        return
    end
    local part = key == "gf_editor" and from.partByKey[from.inspectedKey]
    local owner = part and part.companion == from.scope and part.owner
    -- Companion rows have one owner switch. A retained On filter must not replace a disabled selection.
    if owner and to.onOnly and from.mod.adapter.Presence(part, from.scope) == false then
        to.onOnly, to.matchesDirty = false, true
    end
    if to.scope ~= from.scope then
        -- A companion tab resolves its group from the remembered row during SetScope.
        if owner then to.partForScope[from.scope] = owner end
        to:SetScope(from.scope)
    elseif owner and to.inspectedKey ~= owner then
        to:SelectPart(owner, nil, nil, nil, true) -- The owner filter was checked above.
    end
end
local function SelectPage(key, restoring, resumeEditor)
    local CONTENT_W, CONTENT_H = M.GetContentMetrics()
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    -- A page of a system that is off shows its All tab's off card instead; a caller that wanted the page itself gets false.
    local offPage, stale = M.LooksPage.OffPage(key)
    if offPage then return SelectPage(offPage, restoring) and false end
    if stale then InvalidatePageEntries(stale) end
    local state = EnsurePersistentMenuState()
    if M.EditorRoutes.Unaliased(key) then return M.EditorPilot.Navigate(key) end
    key = ALIASES[key or ""] or key or "home"
    -- Unknown slash/deep-link targets must never hide the current page and
    -- leave an empty content area. Removed legacy pages and typos safely land
    -- on the Dashboard instead.
    if M.editorSources[key] or M.EditorRoutes.Workspace(key) then
        return M.EditorPilot.Navigate(key)
    end
    if not M.pages[key] then key = "home" end
    if key ~= "profiles" then M.resumeUnitFrameSetupOnImport = nil end
    local restoreExpandedFixedPreview = M.ConsumeFixedPreviewExpansionForSelection(key)
    if M.activeKey and key ~= M.activeKey then M.ClearPendingFixedPreviewExpansion() end
    local req = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    local hasPendingFocus = not restoring and type(req) == "table"
        and req.explicit == true
        and req.consumed ~= true
        and (not req.pageKey or tostring(req.pageKey) == tostring(key))
    if not hasPendingFocus and not restoring then M.CloseAutoFocusedSections(key) end
    -- Leaving the results page can leave a live query in the shared header.
    local searchBox = M.nav and M.nav.searchBox
    if key ~= "search" and M.activeKey == "search" and not (searchBox and M.Search.SearchBoxHasText(searchBox)) then
        BumpSearchInputSerial()
        CancelSearchBackgroundIndex(true)
        M.searchResultsPending = nil
    end
    local spec = M.pages[key]
    local cached = M.cache[key]
    if cached and spec.refreshInPlace then cached._msuf2RefreshRevision = nil end
    local specVersion = spec and spec.version
    if cached and (cached._msuf2BuildIncomplete or (specVersion and cached.version ~= specVersion)) then
        InvalidatePageEntries(key)
        cached = nil
        if M.activeKey == key then M.activeKey = nil end
    end
    -- A cancelled window animation can leave new metrics on the same page.
    -- Reuse the fast path only after its retained layout has caught up.
    if key == M.activeKey and cached and cached.layoutWidth == CONTENT_W and cached.layoutHeight == CONTENT_H
        and EntryShowsCurrentView(cached, key, spec) then
        M.RememberPrimaryNavPage(key)
        CatchUpMenuFont(cached)
        M.SetActivePageHeader(cached)
        M.ReleasePinnedPreviews("SELECT_CACHED", key)
        M.ReleaseGFNativePreviews("SELECT_CACHED", key)
        cached.wrapper:Show()
        M.RunEntryRefreshers(cached)
        QueueVisiblePageLayoutSettle(key, cached)
        M.ResumeGFNativePreviews("SELECT_CACHED", key)
        M.RunStickyHeaderActivation()
        M.RequestBossPagePreviewForKey(key)
        M.RequestGFPagePreviewForKey(key)
        if hasPendingFocus then M.FocusRequestedSection(key, { flash = true }) end
        if M.RefreshToolbarPageReset then M.RefreshToolbarPageReset() end
        M.RefreshLayerOverviewContext()
        return true
    end
    local previousKey = M.activeKey
    local previous = previousKey and M.cache and M.cache[previousKey]
    if M.CancelEditorReset then M.CancelEditorReset() end
    M.ReleasePinnedPreviews("SELECT_PAGE", key)
    M.ReleaseGFNativePreviews("SELECT_PAGE", key)
    -- Clear the shared slot before touching either wrapper. Pages without an
    -- Editing/Page header therefore return to the original direct scroll
    -- anchor synchronously instead of inheriting stale chrome.
    M.SetActivePageHeader(nil, true)
    if previous and previous.wrapper and previous.wrapper.Hide then
        previous.wrapper:Hide()
    else
        M.HideAllCachedPages()
    end
    local entry = BuildPageEntry(key, false)
    if not entry then
        fixedPreviewRebuildExpandPageKey = nil
        M.SetActivePageHeader(nil)
        return false
    end
    entry.hiddenBuild = false
    if previousKey ~= key then
        if not restoring then M.pageVisit = (M.pageVisit or 0) + 1 end
        M.pageHistoryAnchor = nil
    end
    if cached and cached ~= entry and cached.editorUI and entry.editorUI then
        -- A resize clears activeKey. A rail reopen can resume the editor after resizing on another page.
        if resumeEditor == nil then resumeEditor = not previousKey and not restoring end
        RestoreEditorLayout(key, cached.editorUI, entry.editorUI, resumeEditor)
    end
    M.activeKey = key
    CatchUpMenuFont(entry)
    M.SetActivePageHeader(entry)
    M.RefreshLayerOverviewContext()
    if key ~= "search" then
        state.lastPage = key
        state.lastScope = entry.editorUI and entry.editorUI.scope
        state.lastCompanionOwner = key == "gf_editor" and M.GroupEditorSections.Titles[state.lastScope] and entry.editorUI.inspectedKey or nil
    end
    if M.frame then M.frame._msufCurrentKey = key end
    if M.scrollChild then M.SetFrameHeightIfChanged(M.scrollChild, entry.height or CONTENT_H) end
    if M.scrollFrame then
        -- Every rebuild lands the reader at the top. That is right for a page
        -- switch or a fresh result list; callers that only regrew a card on the
        -- current page use M.RebuildPageKeepingScroll below instead.
        if M.scrollFrame.SetVerticalScroll then
            M.scrollFrame:SetVerticalScroll(0)
        elseif M.scrollFrame._msuf2RefreshScrollBar then
            M.scrollFrame:_msuf2RefreshScrollBar()
        end
    end
    entry.wrapper:Show()
    -- The wrapper is visible and activeKey committed: this is the earliest
    -- moment the docked panels' page-ownership gates pass, so wake their
    -- content now. Anything earlier sees a hidden wrapper and builds nothing.
    M.RunStickyHeaderActivation()
    M.RememberPrimaryNavPage(key)
    M.RunEntryRefreshers(entry)
    QueueVisiblePageLayoutSettle(key, entry)
    M.ResumeGFNativePreviews("SELECT_PAGE", key)
    M.SetTitle(key)
    M.UpdateNav(key)
    if M.RefreshToolbarPageReset then M.RefreshToolbarPageReset() end
    M.RequestBossPagePreviewForKey(key)
    M.RequestGFPagePreviewForKey(key)
    if hasPendingFocus then M.FocusRequestedSection(key, { flash = true }) end
    -- A spec-version invalidation may have occurred inside this SelectPage.
    -- The local restore decision already owns that transition, so do not leave
    -- a second one-shot intent behind for an unrelated later navigation.
    fixedPreviewRebuildExpandPageKey = nil
    if restoreExpandedFixedPreview then
        fixedPreviewRestoreSerial = fixedPreviewRestoreSerial + 1
        RestoreExpandedFixedPreview(key, entry, fixedPreviewRestoreSerial, {
            reason = "PAGE_STATE_RESTORE",
        })
    end
    return true
end
function M.SelectPage(key, restoring, resumeEditor)
    if key == M.activeKey or restoring then return SelectPage(key, restoring, resumeEditor) end
    return M.NavigateMenu(SelectPage, key, restoring, resumeEditor)
end
InvalidatePageEntries = function(key)
    if key then
        M.RememberFixedPreviewExpansionForRebuild(key)
        if key ~= "search" then MarkSearchIndexDirty() end
        M.ReleasePinnedPreviews("INVALIDATE_PAGE", nil, key)
        -- Invalidating another page must not hide the visible page's group preview.
        M.ReleaseGFNativePreviews("INVALIDATE_PAGE", key ~= M.activeKey and M.activeKey or nil)
        ClearSearchRegistryPage(key)
        if key == "home" then M.dashboardEditModeButton = nil end
        local entries, seen = {}, {}
        local entry = M.cache[key]
        if entry then
            entries[#entries + 1] = entry
            seen[entry] = true
        end
        local variants = M._msuf2PageLayoutVariants[key]
        if type(variants) == "table" then
            for _, variant in pairs(variants) do
                if variant and not seen[variant] then
                    entries[#entries + 1] = variant
                    seen[variant] = true
                end
            end
        end
        -- Invalidated wrappers are released (hidden and unparented), never
        -- pooled: the next SelectPage builds the page from scratch, and WoW
        -- never frees a frame. So invalidation stays rare and deliberate: a
        -- page that rebuilds itself, a page spec version bump or a search
        -- re-index.
        -- Undo, redo and page resets repaint in place instead
        -- (M.RepaintPageAfterDataChange), and declared views switch between
        -- cached entries (variantKey).
        for i = 1, #entries do
            local invalidated = entries[i]
            invalidated._msuf2Invalidated = true
            M.DisposePageHeader(invalidated)
            if invalidated.wrapper then
                invalidated.wrapper:Hide()
                invalidated.wrapper:SetParent(nil)
            end
        end
        M.cache[key] = nil
        M._msuf2PageLayoutVariants[key] = nil
    else
        MarkSearchIndexDirty()
        local keys = {}
        for k in pairs(M.cache) do keys[k] = true end
        for k in pairs(M._msuf2PageLayoutVariants) do keys[k] = true end
        for k in pairs(keys) do InvalidatePageEntries(k) end
    end
end
--- Drops every cached entry of a page (or of all pages, without a key). A page
--- that invalidates itself while it is on screen is rebuilding itself; that
--- marks it for M.PageRebuildsItself.
function M.InvalidatePage(key)
    if key and key == M.activeKey and MenuShown() then selfRebuildingPages[key] = true end
    return InvalidatePageEntries(key)
end
--- Repaints the page on screen after saved values changed under it: undo, redo
--- and page resets. Its refreshers re-read every bound control and the visible
--- settle relayouts its sections, so no frame is created. A page that rebuilds
--- itself (or a caller passing options.rebuild) is built again instead, the way
--- every restore used to work. options.inPlace keeps even such a page: the
--- caller changed rows its refreshers repaint from a pool (a list edit). Returns
--- false when the menu is hidden or shows another page; the caller then queues
--- its ordinary refresh.
function M.RepaintPageAfterDataChange(key, reason, options)
    key = ALIASES[key or ""] or key
    if not (key and key == M.activeKey and MenuShown()) then return false end
    M.MarkMenuDataDirty(reason or "data-change")
    -- Values changed, not rows: the search keeps its index; shown switches re-read their state when painted.
    local cached = M.cache[key]
    local inPlace = options and options.inPlace == true
    local rebuild = (options and options.rebuild == true) or not cached
        or (not inPlace and M.PageRebuildsItself(key))
    if rebuild then
        InvalidatePageEntries(key)
        M.activeKey = nil
    end
    M.SelectPage(key)
    return true
end

function M.RestoreFixedPreview(key, entry, options)
    fixedPreviewRestoreSerial = fixedPreviewRestoreSerial + 1
    RestoreExpandedFixedPreview(key, entry, fixedPreviewRestoreSerial, options)
end

function M.QueueFixedPreviewExpansion(key)
    fixedPreviewExpandIntentSerial = fixedPreviewExpandIntentSerial + 1
    M.frame._msuf2PendingFixedPreviewExpand = {
        serial = fixedPreviewExpandIntentSerial,
        pageKey = key,
    }
end

M.ApplyScrollMetrics = ApplyScrollMetrics
M.QueueVisiblePageLayoutSettle = QueueVisiblePageLayoutSettle
