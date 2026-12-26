--- Menu2/MSUF_Menu2_Window_PageNavigation.lua
--- Cold-path page selection support for the options window: nav/title sync,
--- refresher runs, the browser-style page history and the keep-scroll rebuild.
---
--- Split from MSUF_Menu2_Window.lua; it loads before the window shell and only
--- touches shared M state, never window geometry.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local C_Timer = M.MenuTimer or C_Timer
local IS_FOREVER = MSUF.Client.IsForever == true
local AccessibleNumber = M.AccessibleNumber
local SearchBridge = M.SearchBridge or {}
local UpdateSearchPlaceholder = SearchBridge.UpdateSearchPlaceholder
local CurrentMenuLocaleKey = SearchBridge.CurrentMenuLocaleKey
local function HideAllCachedPages()
    M.ReleasePinnedPreviews("HIDE_ALL_PAGES", nil)
    M.ReleaseGFNativePreviews("HIDE_ALL_PAGES", nil)
    M.SetActivePageHeader(nil)
    for _, entry in pairs(M.cache) do
        if entry.wrapper and entry.wrapper.Hide then entry.wrapper:Hide() end
    end
end
-- The shared editor keeps its origin through a rebuild and history navigation.
local restoringPage, restoringRail, defaultsRail
local function CameFrom(key)
    if key == "frame_defaults" then return defaultsRail end
end
-- The window title is the rail breadcrumb (group > page > workspace tab), so
-- it names the page exactly as the rail and search results do. Each part is
-- translated on its own; the separator stays.
local function BreadcrumbTitle(key)
    -- The lit rail item names the path: a page opened from another one says so, as the rail does.
    local crumb = M.GetMenuBreadcrumb(key, CameFrom(key)) or nil
    if type(crumb) ~= "string" or crumb == "" then return nil end
    local parts = {}
    for part in (crumb .. " > "):gmatch("(.-) > ") do parts[#parts + 1] = M.Tr(part) end
    return table.concat(parts, " > ")
end
-- Theme font strings translate on SetText; the title is translated already and
-- the joined breadcrumb is no locale key, so it goes through the raw setter.
local function SetTranslatedText(fs, text)
    local raw = fs._msuf2RawSetText
    if raw then return raw(fs, text) end
    return fs:SetText(text)
end
local function SetTitle(key)
    local frame = M.frame
    if not frame then return end
    local title = IS_FOREVER and M.Tr("MSUF (Forever Version)") or BreadcrumbTitle(key) or "MSUF"
    if frame._msuf2TitleKey ~= title then
        frame._msuf2TitleKey = title
        SetTranslatedText(frame.title, title)
        -- The minimized bar copies the title when it opens; keep it current
        -- when a page changes behind it.
        local bar = M.minimizedBar
        if frame._msuf2Minimized and bar and bar.title then SetTranslatedText(bar.title, title) end
    end
    if frame.subtitle and frame._msuf2SubtitleText ~= "" then
        frame._msuf2SubtitleText = ""
        frame.subtitle:SetText("")
    end
    if frame.RefreshStatus then frame:RefreshStatus() end
end
local function UpdateNav(key)
    if not M.navButtons then return end
    local activeNavKey = CameFrom(key) or (M.navPrimaryForKey and M.navPrimaryForKey[key]) or key
    -- Landing inside a folded group opens it so the active row shows. The group
    -- is looked up by the rail key (workspace tabs such as uf_target have no
    -- row of their own); an in-place rebuild of the same page keeps a group the
    -- reader folded on purpose.
    local group = M.navGroupForKey and M.navGroupForKey[activeNavKey]
    if group and activeNavKey ~= M._msuf2NavActiveKey and M.navHeaderState and M.navHeaderState[group] == false then
        M.navHeaderState[group] = true
        if M.nav and M.nav._msuf2NavReflow then M.nav:_msuf2NavReflow() end
    end
    local localeKey = CurrentMenuLocaleKey()
    local labelsDirty = M._msuf2NavLocaleKey ~= localeKey
    M._msuf2NavLocaleKey = localeKey
    for pageKey, btn in pairs(M.navButtons) do
        if labelsDirty and btn._msuf2RawLabel and btn.SetText then btn:SetText(btn._msuf2RawLabel) end
        local active = pageKey == activeNavKey
        if btn.SetActive and btn._msuf2Active ~= active then btn:SetActive(active) end
    end
    if M.RefreshNavAvailability then M.RefreshNavAvailability() end
    M._msuf2NavActiveKey = activeNavKey
    if labelsDirty and M.navTitles then
        for _, title in pairs(M.navTitles) do
            if title._msuf2RawLabel and title.SetText then SetTranslatedText(title, string.upper(M.Tr(title._msuf2RawLabel))) end
        end
    end
    if labelsDirty and M.nav and M.nav.searchBox then UpdateSearchPlaceholder(M.nav.searchBox) end
end
local function RememberPrimaryNavPage(key)
    if key ~= "frame_defaults" then defaultsRail = nil
    elseif restoringPage == key then defaultsRail = restoringRail
    elseif M.frameDefaultsFromGroups then defaultsRail = "gf_layout" end
    local primary = M.navPrimaryForKey and M.navPrimaryForKey[key]
    -- Visited from another rail item, the page is no tab of its own item's memory.
    if type(primary) ~= "string" or primary == "" or CameFrom(key) then return end
    M.navLastPageForPrimary = type(M.navLastPageForPrimary) == "table" and M.navLastPageForPrimary or {}
    M.navLastPageForPrimary[primary] = key
end
function M.ResolvePrimaryNavClickTarget(primaryKey)
    primaryKey = tostring(primaryKey or "")
    local last = type(M.navLastPageForPrimary) == "table" and M.navLastPageForPrimary[primaryKey] or nil
    if type(last) == "string"
        and M.pages[last]
        and M.navPrimaryForKey
        and M.navPrimaryForKey[last] == primaryKey
    then
        return last
    end
    return primaryKey
end
local function CurrentMenuDataRevision()
    return tonumber(M._msuf2MenuDataRevision) or 0
end
function M.MarkMenuDataDirty()
    if M.CancelEditorReset then M.CancelEditorReset() end
    M._msuf2MenuDataRevision = CurrentMenuDataRevision() + 1
    return M._msuf2MenuDataRevision
end
local function RunRefreshers(entry, opts)
    if not entry or not entry.refreshers then return end
    local revision = CurrentMenuDataRevision()
    if not (opts and opts.force == true) and entry._msuf2RefreshRevision == revision then return false end
    for i = 1, #entry.refreshers do
        local fn = entry.refreshers[i]
        if type(fn) == "function" then fn() end
    end
    entry._msuf2RefreshRevision = revision
    -- Frame Basics and profile/history changes also change the rail's state.
    -- Reuse the existing menu refresh; no polling or runtime listener needed.
    if M.RefreshNavAvailability then M.RefreshNavAvailability() end
    return true
end
local PAGE_HISTORY_LIMIT = 30
local pageScrollRestoreSerial = 0
local searchOrigin
local function EnsurePageHistoryStacks()
    M.pageBackStack = type(M.pageBackStack) == "table" and M.pageBackStack or {}
    M.pageForwardStack = type(M.pageForwardStack) == "table" and M.pageForwardStack or {}
    return M.pageBackStack, M.pageForwardStack
end
local function Offset(scroll)
    if scroll and scroll.GetVerticalScroll then return AccessibleNumber(scroll:GetVerticalScroll(), 0) end
    return 0
end
local function CurrentEditor(key)
    local entry = M.cache[key]
    return entry and entry.editorUI
end
-- A page supplied by another addon can contribute its own steps to the same
-- Back/Forward stacks. Callbacks belong to the current build of the page.
-- Capture returns a flat table of scalar identifiers and an optional offset.
function M.PageNavigation(entry)
    entry.navigation = entry.navigation or {}
    return entry.navigation
end
local function SameView(a, b)
    if a == b then return true end
    if not a or not b then return false end
    for key, value in pairs(a) do if b[key] ~= value then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
-- Keep only values, never a cached page, row or widget. An editor can have been
-- rebuilt at a different width by the time the reader comes back.
local function Location()
    local key = M.activeKey
    if not key then return end
    if key == "search" then return searchOrigin end
    local loc = { page = key, scroll = Offset(M.scrollFrame), anchor = M.pageHistoryAnchor, rail = CameFrom(key) }
    if key == "changelog" then
        loc.source = M.changelogSource == "suite" and "suite" or "msuf"
        loc.release = M[loc.source == "suite" and "suiteChangelogSelectedVersion" or "changelogSelectedVersion"]
    elseif key == "opt_colors" then
        loc.category = M.colorsPainterCategory
    end
    local nav = M.cache[key] and M.cache[key].navigation
    if nav and nav.Capture then loc.view, loc.viewOffset = nav:Capture() end
    local ui = CurrentEditor(key)
    if ui then
        loc.home = ui.homes and ui.homeKey
        local labels = ui.mod and ui.mod.spec.scopeLabels
        if type(labels) == "table" and labels[ui.scope] then loc.scopeCaption = M.Tr(labels[ui.scope]) end
        loc.scope, loc.part, loc.mode = ui.scope, ui.inspectedKey, ui.inspectorMode
        loc.setting = ui.inspectedSetting and ui.inspectedSetting.key
        loc.list, loc.inspector = Offset(ui.listScroll), Offset(ui.inspectorPanel)
        loc.query, loc.onOnly = ui.search and ui.search:GetText(), ui.onOnly
        loc.lane = ui.auraListLane
        if loc.lane then loc.tool = Offset(ui.auraListTool.scroll) end
    end
    return loc
end
-- A resource can change after capture. History restores the category, never the resource selector.
local function AvailableAnchor(loc)
    if loc.page == "opt_colors" and loc.anchor then
        local colors = M.ColorsPage
        local slot = colors.NATIVE_CLASS_POWER_COLOR_STATES[loc.anchor]
        if slot and slot > colors.ClassPowerSlotCount(colors.ClassPowerToken()) then return nil end
    end
    return loc.anchor
end
local function SameLocation(a, b)
    return a and b and a.page == b.page and a.rail == b.rail and a.anchor == b.anchor and a.scope == b.scope and a.part == b.part
        and a.home == b.home and SameView(a.view, b.view)
        and a.mode == b.mode and a.setting == b.setting and a.lane == b.lane
        and a.source == b.source and a.release == b.release and a.category == b.category
end
local function Push(stack, loc)
    if not loc then return end
    local last = #stack
    if not SameLocation(stack[last], loc) then last = last + 1 end
    stack[last] = loc
    if last > PAGE_HISTORY_LIMIT then table.remove(stack, 1) end
end
local function Record(from)
    local back, forward = EnsurePageHistoryStacks()
    Push(back, from)
    for i = #forward, 1, -1 do forward[i] = nil end
    M.RefreshPageHistoryNav()
end

-- One link can open a page, change the scope and reveal a row. Only the
-- outermost action records a visit. Repaints and data writes never enter here.
-- The existing one-frame guard clears the latch even if a page builder raises.
local Invoke = M.UnitEditorRows.ScopedInvoker("_msuf2Navigating", true)
local function FinishNavigation(from, ...)
    if M.activeKey == "search" then
        -- A resize reselects the same search page with activeKey temporarily nil.
        searchOrigin = from or searchOrigin
        M.RefreshPageHistoryNav()
    else
        local leftSearch = searchOrigin ~= nil
        searchOrigin = nil
        if from and from.page == "opt_colors" and M.activeKey == from.page and from.anchor ~= M.pageHistoryAnchor then
            from.anchor = AvailableAnchor(from)
        end
        if from and M.activeKey and (from.page ~= M.activeKey or not SameLocation(from, Location())) then
            M.CancelEditorReset()
            Record(from)
        elseif leftSearch then
            M.RefreshPageHistoryNav()
        end
    end
    return ...
end
function M.NavigateMenu(action, ...)
    if M._msuf2Navigating then return action(...) end
    local from = Location()
    return FinishNavigation(from, Invoke(action, ...))
end

local function SetOffset(scroll, value)
    if not (scroll and scroll.SetVerticalScroll) then return end
    if scroll._msuf2RefreshScrollBar then scroll:_msuf2RefreshScrollBar() end
    scroll:SetVerticalScroll(value)
end
-- Search can reject a hidden target after the route has already changed tabs.
-- Give it the same origin that FinishNavigation will record, including direct results.
function M.NavigateSearchResult(action, ...)
    if M._msuf2Navigating then return action(searchOrigin, ...) end
    local from = Location()
    return FinishNavigation(from, Invoke(action, from, ...))
end
function M.RestoreColorSearchOrigin(from)
    if not from or from.page ~= "opt_colors" then return end
    if from.category ~= M.colorsPainterCategory then
        -- A manual tab change can carry a numbered Resources ID into another tab.
        -- Keep the actual tab change, without making that ID a second stop on the old tab.
        local slot = from.anchor and M.ColorsPage.NATIVE_CLASS_POWER_COLOR_STATES[from.anchor]
        if from.category ~= "resources" and slot and slot > 0 then
            if M.pageHistoryAnchor == from.anchor then M.pageHistoryAnchor = nil end
            from.anchor = nil
        end
    elseif searchOrigin then
        M.pageHistoryAnchor = AvailableAnchor(from)
        if from.scroll > 0 then SetOffset(M.scrollFrame, from.scroll) end
    end
end
local function FindSetting(part, key)
    if not key then return end
    if part.presence and part.presence.key == key then return part.presence end
    for _, row in ipairs(part.settings or {}) do
        if row.key == key then return row end
    end
end
local function RestoreEditor(ui, loc)
    -- Availability can change between visits. Keep the nearest available view
    -- instead of trapping the reader behind a removed part or an empty filter.
    if ui.scope ~= loc.scope and not ui:SetScope(loc.scope) then return true end
    local part = ui.partByKey[loc.part]
    if not part then return true end
    if ui.onOnly ~= loc.onOnly then ui.onOnly, ui.matchesDirty = loc.onOnly, true end
    if loc.query and ui.search:GetText() ~= loc.query then ui.search:SetText(loc.query) end
    local setting = FindSetting(part, loc.setting)
    ui.revealSetting = nil
    if ui.homes then ui.homeWanted = loc.home end
    if not ui:SelectPart(loc.part, true, setting, loc.mode) then return false end
    if loc.lane and M.AuraLists.Open(loc.scope, loc.part, loc.lane) and ui.auraListLane == loc.lane then
        SetOffset(ui.auraListTool.scroll, loc.tool)
    end
    SetOffset(ui.listScroll, loc.list)
    SetOffset(ui.inspectorPanel, loc.inspector)
    return ui.scope == loc.scope and ui.inspectedKey == loc.part
end
local function RestoreLocation(loc)
    local key = loc.page
    if not M.pages[key] then return false end
    if loc.source then
        M.changelogSource = loc.source
        M[loc.source == "suite" and "suiteChangelogSelectedVersion" or "changelogSelectedVersion"] = loc.release
    end
    -- Supersede any queued focus on the same page as well as a previous page.
    M.pageVisit = (M.pageVisit or 0) + 1
    restoringPage, restoringRail = key, loc.rail
    local selected = M.SelectPage(key, true)
    restoringPage, restoringRail = nil, nil
    if not selected or M.activeKey ~= key then return false end
    if loc.category and M.ColorsSetPainterCategory then M.ColorsSetPainterCategory(loc.category) end
    if loc.scope then
        local ui = CurrentEditor(key)
        if not ui or not RestoreEditor(ui, loc) then return false end
    end
    local nav = M.cache[key] and M.cache[key].navigation
    if loc.view and nav and nav.Restore then nav:Restore(loc.view, loc.viewOffset) end
    M.pageHistoryAnchor = AvailableAnchor(loc)
    pageScrollRestoreSerial = pageScrollRestoreSerial + 1
    SetOffset(M.scrollFrame, loc.scroll)
    M.RefreshPinnedPreviews(M.scrollFrame)
    return true
end
local function OpenHistoryPage(loc, current)
    if M._msuf2Navigating or not M.pages[loc.page] then return false end
    local searching = M.activeKey == "search"
    local ok = Invoke(RestoreLocation, loc)
    if ok then
        searchOrigin = nil
    elseif searching then
        if M.activeKey ~= "search" then Invoke(M.SelectPage, "search", true) end
    elseif current then
        Invoke(RestoreLocation, current)
    end
    return ok
end
function M.CancelPageSearch()
    if not searchOrigin or M.BlockCombatAction() then return false end
    local ok = OpenHistoryPage(searchOrigin)
    M.RefreshPageHistoryNav()
    return ok
end
local function ReturnLabel(loc)
    if not loc then return end
    local view = loc.view
    local entry = view and M.cache[loc.page]
    local nav = entry and entry.navigation
    if nav and nav.validScope and not nav.validScope(view.scope) then return end
    local caption = loc.scopeCaption or view and view.scopeCaption
    local page = M.pages[loc.page]
    return caption or page and page.title and M.Tr(page.title)
end
-- A step can discard obsolete visits, but a hidden swatch can become available again.
-- Keep it until we actually reach a destination beyond it. Button and tooltip queries never prune.
local function NextVisit(stack, prune)
    for i = #stack, 1, -1 do
        local loc = stack[i]
        local lostSlot
        if M.pages[loc.page] and not M.LooksPage.OffPage(loc.page) then
            if loc.page ~= M.activeKey then return loc, i end
            lostSlot = loc.page == "opt_colors" and loc.category == M.colorsPainterCategory and loc.anchor and not AvailableAnchor(loc)
            if not lostSlot and not SameLocation(loc, Location()) then return loc, i end
        end
        if prune and not lostSlot then table.remove(stack, i) end
    end
end
function M.GetPageHistoryState()
    local back, forward = EnsurePageHistoryStacks()
    local previous, following = searchOrigin or NextVisit(back), (NextVisit(forward))
    return {
        canBack = previous ~= nil,
        canForward = following ~= nil,
        backCount = #back + (searchOrigin and 1 or 0),
        forwardCount = #forward,
        previousPage = previous and previous.page,
        previousLabel = ReturnLabel(previous),
        nextLabel = ReturnLabel(following),
        nextPage = following and following.page,
    }
end
local function StepPageHistory(source, other, blocked, missing, opened, failed)
    if M.BlockCombatAction and M.BlockCombatAction() then return false, blocked end
    EnsurePageHistoryStacks()
    local stack = M[source]
    local cancelSearch = searchOrigin and source == "pageBackStack"
    local current, target, place = Location(), searchOrigin, nil
    if not cancelSearch then
        target, place = NextVisit(stack, true)
    end
    if not target then
        M.RefreshPageHistoryNav()
        return false, missing
    end
    local ok = OpenHistoryPage(target, current)
    if ok and not cancelSearch then
        for i = #stack, place, -1 do stack[i] = nil end
        Push(M[other], current)
    end
    M.RefreshPageHistoryNav()
    if ok then return true, opened end
    return false, failed
end
-- The list tool has its own Back button. Consume the matching visit so
-- the window's Back will not just reopen the tool the reader closed.
function M.ReturnFromAuraList(ui, key)
    local stack = M.pageBackStack
    local prev = stack and stack[#stack]
    if M.BlockCombatAction() or not ui.auraListEntry then return false end
    -- The tool overlays the same editor. Restore its part in place, even when page navigation is busy.
    if M.Widgets.CloseDropdown then M.Widgets.CloseDropdown(true) end
    if prev and prev.page == M.activeKey and prev.scope == ui.scope and prev.part == key and not prev.lane then
        local current = Location()
        if Invoke(RestoreEditor, ui, prev) and not ui.auraListEntry then
            stack[#stack] = nil
            Push(M.pageForwardStack, current)
            M.pageHistoryAnchor = prev.anchor
            M.RefreshPageHistoryNav()
            return true
        end
    end
    if not ui.partByKey[key] then key = ui.partByKey.Auras and "Auras" or "Buffs" end
    return ui:SelectPart(key, true, key == ui.inspectedKey and ui.inspectedSetting or nil)
end
function M.GoBackPage()
    return StepPageHistory("pageBackStack", "pageForwardStack",
        "Dashboard back navigation is blocked in combat.",
        "Dashboard back navigation has no previous native Menu2 page.",
        "Opened previous page.", "Dashboard back navigation is not available right now.")
end
function M.GoForwardPage()
    return StepPageHistory("pageForwardStack", "pageBackStack",
        "Dashboard forward navigation is blocked in combat.",
        "Dashboard forward navigation has no next native Menu2 page.",
        "Opened next page.", "Dashboard forward navigation is not available right now.")
end
--- Chrome hook: keeps the status-strip Back/Forward buttons in sync with the
--- page history stacks. Runs on navigation, color tab or slot changes, when the
--- window shows and when a system was switched off, and stays a no-op until
--- BuildWindowChrome has created the buttons.
function M.RefreshPageHistoryNav()
    -- A search opened from a page whose system went off returns to the All tab that shows instead.
    local offPage = searchOrigin and M.LooksPage.OffPage(searchOrigin.page)
    if offPage then searchOrigin = { page = offPage } end
    local back, forward = M.pageHistoryBackButton, M.pageHistoryForwardButton
    if not (back and forward) then return end
    local backStack, forwardStack = EnsurePageHistoryStacks()
    local link, visit = back.returnLink, NextVisit(backStack)
    if link then
        local previous = not searchOrigin and visit
        local label = previous and ReturnLabel(previous)
        local changed = previous and previous.page ~= M.activeKey
        if previous and not changed then
            local editor = CurrentEditor(M.activeKey)
            changed = previous.scope and editor and previous.scope ~= editor.scope
            if previous.view and previous.view.scopeCaption then
                local entry = M.cache[M.activeKey]
                local nav = entry and entry.navigation
                local current = nav and nav.Capture and nav:Capture()
                changed = current and current.scope ~= previous.view.scope
            end
        end
        link.caption = changed and label or nil
        link:Fit()
    end
    if back.SetEnabled then back:SetEnabled(searchOrigin ~= nil or visit ~= nil) end
    if forward.SetEnabled then forward:SetEnabled(NextVisit(forwardStack) ~= nil) end
end
local function RestorePageScroll(key, offset, serial)
    if M.activeKey ~= key or serial ~= pageScrollRestoreSerial then return end
    local scroll = M.scrollFrame
    if not (scroll and scroll.SetVerticalScroll) then return end
    -- The themed setter already clamps against its accessible cached range.
    -- Avoid GetVerticalScrollRange here: Midnight may return a secret number.
    scroll:SetVerticalScroll(AccessibleNumber(offset, 0))
    M.RefreshPinnedPreviews(scroll)
end
-- True when the active page declares views (variantKey) and the view state
-- now names another view than the one on screen: the page switches views
-- instead of rebuilding.
local function ActiveViewChanged(key)
    local spec = M.pages and M.pages[key]
    if not (spec and spec.variantKey and key == M.activeKey) then return false end
    local entry = M.cache and M.cache[key]
    return entry ~= nil and entry.layoutSlot ~= M.CurrentPageLayoutSlot(key)
end
--- Rebuilds a page in place and keeps the reader where they were. Disclosures
--- that only grow or shrink a card need the rebuild for the new heights, but
--- SelectPage's viewport reset then throws the page back to the top.
--- Cards below the toggle settle their height after selection, so the immediate
--- restore covers the common case and the two retries cover the settled layout;
--- the serial drops stale retries once a newer rebuild has started.
--- A page that declares views (spec.variantKey) and only changed its view
--- shows that view's cached entry, or builds it once, and keeps the other
--- views cached. Pages with pooled editor rows declare refreshInPlace and run
--- their refreshers instead; other calls rebuild the page from scratch.
--- Returns false only when nothing was rebuilt, so callers keep their fallback.
function M.RebuildPageKeepingScroll(key)
    key = key or M.activeKey
    if not (key and M.frame and M.frame.IsShown and M.frame:IsShown()) then return false end
    local scroll = M.scrollFrame
    local offset = AccessibleNumber(scroll and scroll.GetVerticalScroll and scroll:GetVerticalScroll() or 0, 0)
    pageScrollRestoreSerial = pageScrollRestoreSerial + 1
    local serial = pageScrollRestoreSerial
    local spec = M.pages[key]
    if spec and spec.refreshInPlace then
        local entry = M.cache[key]
        if entry then entry._msuf2RefreshRevision = nil end
    elseif not ActiveViewChanged(key) then
        M.InvalidatePage(key)
    end
    if M.SelectPage(key) ~= false then
        RestorePageScroll(key, offset, serial)
        if C_Timer and C_Timer.After then
            C_Timer.After(0, function() RestorePageScroll(key, offset, serial) end)
            C_Timer.After(0.05, function() RestorePageScroll(key, offset, serial) end)
        end
    end
    return true
end
M.Assign(M, {
    HideAllCachedPages = HideAllCachedPages, SetTitle = SetTitle, UpdateNav = UpdateNav,
    RememberPrimaryNavPage = RememberPrimaryNavPage, RunEntryRefreshers = RunRefreshers,
})
