-- Window: Lifecycle responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.WindowParts
local ApplyMenuFramePriority = Parts.ApplyMenuFramePriority
local ApplyMenuFrameScale = Parts.ApplyMenuFrameScale
local BuildWindowChrome = Parts.BuildWindowChrome
local BuildWindowShell = Parts.BuildWindowShell
local BuildWindowToolbar = Parts.BuildWindowToolbar
local CONTENT_H = Parts.CONTENT_H
local CONTENT_W = Parts.CONTENT_W
local CreateWindowControlButton = M.CreateWindowControlButton
local EffectiveMenuScale = Parts.EffectiveMenuScale
local EnsurePersistentMenuState = Parts.EnsurePersistentMenuState
local HideSlashMenuAndMinibar = Parts.HideSlashMenuAndMinibar
local IS_FOREVER = Parts.IS_FOREVER
local InstallWindowInteractions = Parts.InstallWindowInteractions
local InstallWindowLifecycle = Parts.InstallWindowLifecycle
local InstallWindowStatusRuntime = Parts.InstallWindowStatusRuntime
local KeepWindowOnScreen = Parts.KeepWindowOnScreen
local MaximizeSlashMenuWindow = Parts.MaximizeSlashMenuWindow
local MINIMIZED_WINDOW_W, MINIMIZED_WINDOW_H = Parts.MINIMIZED_WINDOW_W, Parts.MINIMIZED_WINDOW_H
local MinimizeSlashMenuWindow = Parts.MinimizeSlashMenuWindow
local PixelLayoutRegion = Parts.PixelLayoutRegion
local RaiseForeverPadCursor = Parts.RaiseForeverPadCursor
local RefreshDashboardEditModeButton = Parts.RefreshDashboardEditModeButton
local RestoreMinimizedSlashMenu = Parts.RestoreMinimizedSlashMenu
local RestoreSlashMenuWindow = Parts.RestoreSlashMenuWindow
local SeedMenuScaleForScreen = Parts.SeedMenuScaleForScreen
local T = Parts.T
local max = Parts.max
-- Centres the 14 wide scrollbar in the 12 px between a section's right border and the host edge.
local PAGE_SCROLLBAR_X = -5

local function ForwardMenuScrollWheel(delta)
    if not delta or delta == 0 then return false end
    local scroll = M.scrollFrame
    if not scroll then return false end
    local scrollBy = scroll._msuf2ScrollByWheel
    if type(scrollBy) == "function" then
        scrollBy(delta)
        return true
    end
    local handler = scroll.GetScript and scroll:GetScript("OnMouseWheel")
    if type(handler) ~= "function" then return false end
    handler(scroll, delta)
    return true
end
M.ForwardMenuScrollWheel = ForwardMenuScrollWheel

--- LayoutPageHeaderHost's native half. Every page switch lays the slot out,
--- mostly with nothing changed, and re-anchoring the ScrollFrame invalidates
--- the whole page tree. Only this function anchors the two frames, so the same
--- geometry whose anchors still point where it left them writes nothing.
local function AnchorPageHeaderHost(pageHeaderHost, scroll, topOwner, layoutHost, stackHeight, clipped)
    local records = scroll._msuf2StickyPageHeaders
    local below = stackHeight > 0 and records and #records == 1 and records[1].layoutButton
        and M.EditorShell.DockBelow() or false
    if pageHeaderHost._msuf2LaidBelow == below and pageHeaderHost._msuf2LaidOwner == topOwner and pageHeaderHost._msuf2LaidHost == layoutHost
        and pageHeaderHost._msuf2LaidHeight == stackHeight and pageHeaderHost._msuf2LaidClipped == clipped
    then
        local _, hostAnchor = pageHeaderHost:GetPoint(1)
        local _, scrollAnchor = scroll:GetPoint(1)
        if hostAnchor == (below and layoutHost or topOwner)
            and scrollAnchor == (stackHeight > 0 and not below and pageHeaderHost or topOwner) then return end
    end
    pageHeaderHost._msuf2LaidBelow = below
    pageHeaderHost._msuf2LaidOwner, pageHeaderHost._msuf2LaidHost = topOwner, layoutHost
    pageHeaderHost._msuf2LaidHeight, pageHeaderHost._msuf2LaidClipped = stackHeight, clipped
    pageHeaderHost:ClearAllPoints()
    local edge, anchor = below and "BOTTOM" or "TOP", below and layoutHost or topOwner
    pageHeaderHost:SetPoint(edge .. "LEFT", anchor, "BOTTOMLEFT", 0, 0)
    -- The fixed panel keeps the PageBuilder width (content - 32) with
    -- equal 12 px side insets.  The ScrollFrame shares its right edge, so
    -- a section's right border is not clipped; the scrollbar sits in the inset.
    pageHeaderHost:SetPoint(edge .. "RIGHT", anchor, "BOTTOMRIGHT", -T.spacing.sm, 0)
    scroll:ClearAllPoints()
    if stackHeight > 0 then
        pageHeaderHost:SetHeight(stackHeight)
        -- On a window too short for the full stack, clip its overflow rather
        -- than painting over the settings body or outside the window.
        if pageHeaderHost.SetClipsChildren then pageHeaderHost:SetClipsChildren(clipped and true or false) end
        pageHeaderHost:Show()
        scroll:SetPoint("TOPLEFT", below and topOwner or pageHeaderHost, "BOTTOMLEFT", 0, 0)
    else
        pageHeaderHost:SetHeight(0)
        pageHeaderHost:Hide()
        -- Plain pages bypass the optional slot completely. A hidden
        -- zero-height intermediary previously left several menus blank
        -- until a later layout pass repaired their mixed anchors.
        scroll:SetPoint("TOPLEFT", topOwner, "BOTTOMLEFT", 0, 0)
    end
    scroll:SetPoint("BOTTOMRIGHT", layoutHost, "BOTTOMRIGHT", -T.spacing.sm, below and stackHeight or 0)
end

local function InstallStickyHeaderActivation(scroll, pageHeaderHost, LayoutPageHeaderHost, RefreshPinnedHeaderGeometry)
    --- Geometry only. Content wake-up runs separately (RunStickyHeaderActivation)
    --- once the page wrapper is shown, because a docked panel's page-visibility
    --- gates would reject any work started while the wrapper is still hidden.
    local function ActivateStickyHeaderStack(entry)
        local records = type(entry) == "table" and entry.pageHeaders or nil
        local active = scroll._msuf2StickyPageHeaders or {}
        for i = #active, 1, -1 do active[i] = nil end
        if type(records) ~= "table" then return active end
        local stackOffset = 0
        for i = 1, #records do
            local record = records[i]
            if record and not record.disposed and record.entry == entry and record.Activate then
                if record:Activate(pageHeaderHost, stackOffset) then
                    stackOffset = stackOffset + max(0, tonumber(record.hostHeight) or 0)
                    active[#active + 1] = record
                end
            end
        end
        return active
    end
    --- The post-show half of page selection for docked panels. They live outside
    --- the page wrapper, so wrapper:Show() cannot reach them; SelectPage calls
    --- this after the wrapper is visible so every page-ownership gate inside the
    --- callbacks (activeKey, wrapper shown) evaluates against the final state.
    function M.RunStickyHeaderActivation()
        local list = scroll._msuf2StickyPageHeaders
        if type(list) ~= "table" then return 0 end
        local ran = 0
        for i = 1, #list do
            local record = list[i]
            if record and record.active and not record.disposed and type(record.onActivate) == "function" then
                record.onActivate(record)
                ran = ran + 1
            end
        end
        M.ResolvePendingFixedPreviewExpansion(M.frame)
        return ran
    end
    function M.SetActivePageHeader(entry, deferLayout)
        local previous = scroll._msuf2StickyPageHeaders
        if type(previous) == "table" then
            for i = 1, #previous do
                local record = previous[i]
                if record and record.Deactivate and (type(entry) ~= "table" or record.entry ~= entry) then
                    record:Deactivate()
                end
            end
        end
        scroll._msuf2StickyPageHeaders = ActivateStickyHeaderStack(entry)
        -- Retained for the single-panel readers that predate the stack.
        scroll._msuf2StickyPageHeader = scroll._msuf2StickyPageHeaders[1]
        if not deferLayout then
            LayoutPageHeaderHost()
            RefreshPinnedHeaderGeometry()
        end
        return scroll._msuf2StickyPageHeader ~= nil
    end
    --- Re-drive the slot after a docked panel changed its own height, without
    --- re-parenting anything: only the stack offsets and the host height move.
    function M.RelayoutPageHeaderHost(geometryOnly)
        local list = scroll._msuf2StickyPageHeaders
        if type(list) ~= "table" or #list == 0 then return false end
        local stackOffset = 0
        for i = 1, #list do
            local record = list[i]
            if record and record.active and not record.disposed and record.Activate then
                record:Activate(pageHeaderHost, stackOffset)
                stackOffset = stackOffset + max(0, tonumber(record.hostHeight) or 0)
            end
        end
        LayoutPageHeaderHost()
        if not geometryOnly then RefreshPinnedHeaderGeometry() end
        return true
    end

end

local function BuildWindowScrollHost(state)
    local CONTENT_W, CONTENT_H = M.GetContentMetrics()
    local f = state.frame
    local host, status = f.host, f.status
    local pageHeaderHost = PixelLayoutRegion(CreateFrame("Frame", nil, host))
    pageHeaderHost:SetHeight(0)
    pageHeaderHost:Hide()
    -- Structural only: the page panel already owns its rounded glass surface,
    -- so the host paints no background of its own. Clipping is normally off
    -- (it cuts the panels' overscanned nine-slice corners) and turns on only
    -- while the stack overflows a too-short window - see LayoutPageHeaderHost.
    f.pageHeaderHost = pageHeaderHost
    M.pageHeaderHost = pageHeaderHost
    local scroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, host))
    f.scrollFrame = scroll
    M.scrollFrame = scroll
    local activeTopOwner, activeLayoutHost = status, host
    local function RefreshPinnedHeaderGeometry()
        if scroll._msuf2RefreshScrollBar then scroll:_msuf2RefreshScrollBar() end
        M.RefreshPinnedPreviews(scroll)
    end
    --- Compact fixed chrome keeps a useful settings viewport. An explicitly
    --- expanded preview behaves like an accordion and may consume nearly all
    --- of it: the ScrollFrame still begins below the complete preview instead
    --- of letting the preview overlay or clip against the settings body.
    local STICKY_HEADER_MIN_BODY_REVEAL = 120
    local STICKY_HEADER_EXPANDED_BODY_REVEAL = 16
    local function ReadFrameCoordinate(frame, getter)
        if not (frame and type(frame[getter]) == "function") then return nil end
        local value = frame[getter](frame)
        if type(canaccessvalue) == "function" and canaccessvalue(value) ~= true then return nil end
        if type(issecretvalue) == "function" and issecretvalue(value) == true then return nil end
        return tonumber(value)
    end
    local function HeaderAvailableHeight(topOwner, layoutHost)
        topOwner = topOwner or activeTopOwner or status
        layoutHost = layoutHost or activeLayoutHost or host
        local ownerBottom = ReadFrameCoordinate(topOwner, "GetBottom")
        local hostBottom = ReadFrameCoordinate(layoutHost, "GetBottom")
        if ownerBottom and hostBottom and ownerBottom > hostBottom then return ownerBottom - hostBottom end
        -- Construction-test and first-layout fallback. The normal top owner is
        -- status itself; any other owner sits below it.
        local available = (tonumber(layoutHost and layoutHost.GetHeight and layoutHost:GetHeight()) or 0)
            - (tonumber(topOwner and topOwner.GetHeight and topOwner:GetHeight()) or 0)
        if topOwner ~= status then
            available = available - (tonumber(status and status.GetHeight and status:GetHeight()) or 0)
        end
        return max(0, available)
    end
    function M.GetPageHeaderAvailableHeight()
        return HeaderAvailableHeight(activeTopOwner, activeLayoutHost)
    end
    local function StickyHeaderStackHeight(topOwner, layoutHost)
        local list = scroll._msuf2StickyPageHeaders
        if type(list) ~= "table" or #list == 0 then return 0 end
        local total = 0
        for i = 1, #list do
            local record = list[i]
            if record and record.active then total = total + max(0, tonumber(record.hostHeight) or 0) end
        end
        if total <= 0 then return 0 end
        local available = HeaderAvailableHeight(topOwner, layoutHost)
        local minimumReveal = STICKY_HEADER_MIN_BODY_REVEAL
        for i = 1, #list do
            local record = list[i]
            if record and record.active and record.previewExpander
                and record.previewExpander.expanded == true
            then
                minimumReveal = STICKY_HEADER_EXPANDED_BODY_REVEAL
                break
            end
        end
        local limit = available - minimumReveal
        if limit > 0 and total > limit then return limit, true end
        return total, false
    end
    local function LayoutPageHeaderHost(topOwner, layoutHost)
        if topOwner then activeTopOwner = topOwner end
        if layoutHost then activeLayoutHost = layoutHost end
        topOwner = activeTopOwner or status
        layoutHost = activeLayoutHost or host
        local stackHeight, clipped = StickyHeaderStackHeight(topOwner, layoutHost)
        AnchorPageHeaderHost(pageHeaderHost, scroll, topOwner, layoutHost, stackHeight, clipped)
        scroll._msuf2MaxScroll = nil
        scroll._msuf2SmoothScrollTarget = nil
    end
    M.LayoutPageHeaderHost = LayoutPageHeaderHost
    InstallStickyHeaderActivation(scroll, pageHeaderHost, LayoutPageHeaderHost, RefreshPinnedHeaderGeometry)

    LayoutPageHeaderHost(status, host)
    local child = PixelLayoutRegion(CreateFrame("Frame", nil, scroll))
    child:SetSize(CONTENT_W - 12, CONTENT_H)
    scroll:SetScrollChild(child)
    M.scrollChild = child
    T.StyleScrollFrame(scroll, host, PAGE_SCROLLBAR_X)
    pageHeaderHost:EnableMouseWheel(true)
    if pageHeaderHost.SetPropagateMouseWheel then pageHeaderHost:SetPropagateMouseWheel(false) end
    pageHeaderHost:SetScript("OnMouseWheel", function(_, delta)
        ForwardMenuScrollWheel(delta)
    end)
end

local function CreateMinimizedBar(frame)
    if M.minimizedBar then return M.minimizedBar end
    local bar = T.Panel(UIParent, "MSUF2_MinimizedWindow", T.colors.glassShell or T.colors.bg, T.colors.border)
    T.ApplySurface(bar, "shell")
    bar:SetSize(MINIMIZED_WINDOW_W, MINIMIZED_WINDOW_H)
    bar:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 16, 16)
    ApplyMenuFramePriority(bar)
    bar:EnableMouse(true)
    bar:SetMovable(true)
    if bar.SetClampedToScreen then bar:SetClampedToScreen(true) end
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function(self) self:StartMoving() end)
    bar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    bar:Hide()
    bar:HookScript("OnHide", function(self)
        if self._anchorPicker then self._anchorPicker:Hide() end
    end)
    local title = T.Font(bar, "GameFontHighlightSmall", "MSUF Menu", T.colors.accent)
    title:SetPoint("LEFT", bar, "LEFT", 12, 0)
    title:SetPoint("RIGHT", bar, "RIGHT", -64, 0)
    title:SetJustifyH("LEFT")
    bar.title = title
    local restore = CreateWindowControlButton(bar, "maximize", "Restore", "Restore the minimized MSUF menu.")
    restore:SetPoint("RIGHT", bar, "RIGHT", -32, 0)
    restore:SetScript("OnClick", function() RestoreMinimizedSlashMenu(frame) end)
    M.RegisterMenuChromeControl(restore, "window.restore", "Restore MSUF menu", "action", {
        actionKey = "menu_window_restore",
        historyMode = "none",
        help = "Restores the minimized or maximized MSUF menu window.",
        command = {
            kind = "button",
            historyMode = "none",
            set = function()
                if frame and frame._msuf2WindowState == "maximized" then
                    return RestoreSlashMenuWindow(frame)
                end
                return RestoreMinimizedSlashMenu(frame)
            end,
        },
    })
    bar.restoreButton = restore
    local close = CreateWindowControlButton(bar, "close", "Close", "Close the minimized MSUF menu.")
    close:SetPoint("RIGHT", bar, "RIGHT", -4, 0)
    close:SetScript("OnClick", function() M.HideSlashMenuAndMinibar(frame) end)
    bar.closeButton = close
    M.minimizedBar = bar
    return bar
end

-- Only the complete, hidden window is published. If combat interrupts the
-- launcher, the next safe visit resumes the same named frames.
local building
local function AdvanceWindow(launcher)
    local state = building
    if not state then
        SeedMenuScaleForScreen()
        -- A preset or import carries its author's last tab.
        M.GetGeneralDB()._fontScopeKey = nil
        T.ApplyMenuAccent()
        state = BuildWindowShell()
        InstallWindowInteractions(state)
        building = state
    elseif not state.buildRows then
        state.buildRows = BuildWindowChrome(state)
    else
        -- Decode the two landing scopes on separate spinner frames. Parts owns the
        -- normal editor cache. No page, search index or preview is built here.
        if not state.navReady then
            if state.buildRows() then return end
            state.navReady = true
            if launcher and not M.LooksPage.Off("units") then
                M.EditorShell.Module("unitframes").adapter.Parts("player")
                return
            end
        end
        if launcher and not state.groupsReady and not M.LooksPage.Off("groups") then
            state.groupsReady = true
            M.EditorShell.Module("groupframes").adapter.Parts("party")
            return
        end
        BuildWindowToolbar(state)
        InstallWindowStatusRuntime(state)
        InstallWindowLifecycle(state)
        BuildWindowScrollHost(state)
        M.frame = state.frame
        Parts.ExportPublic("MSUF_StandaloneOptionsWindow", M.frame)
        building = nil
    end
end
local function BuildWindow()
    while not M.frame do AdvanceWindow() end
    return M.frame
end
function M.PrepareLauncherWindow()
    if M.frame then return true end
    if not building then
        EnsurePersistentMenuState()
        M.ApplyLocaleSelection()
    end
    AdvanceWindow(true)
    return M.frame ~= nil
end
M.Assign(M, {
    RefreshDashboardEditModeButton = RefreshDashboardEditModeButton,
    GetEffectiveMenuScale = EffectiveMenuScale, ApplyMenuFrameScale = ApplyMenuFrameScale,
    HideSlashMenuAndMinibar = HideSlashMenuAndMinibar,
})
for name, windowAction in pairs({
    MinimizeSlashMenuWindow = MinimizeSlashMenuWindow, MaximizeSlashMenuWindow = MaximizeSlashMenuWindow,
    RestoreSlashMenuWindow = RestoreSlashMenuWindow, RestoreMinimizedSlashMenu = RestoreMinimizedSlashMenu,
}) do
    M[name] = function(frame) return windowAction(frame or M.frame) end
end
local function ShowWindow(state, firstOpen)
    local x, y = tonumber(state.windowX), tonumber(state.windowTop)
    M.ApplyLocaleSelection()
    local f = BuildWindow()
    if not f:IsShown() then M.resumeUnitFrameSetupOnImport = nil end
    -- A second open can arrive before minimizing has hidden the window.
    -- Cancel only that transition, before reapplying the menu scale.
    local animation = f._msuf2WindowLayoutAnim
    if animation and animation.hideOnFinish then M.StopWindowLayoutAnimation(f) end
    f._msuf2Minimized, f._msuf2EditModeParked, f._msuf2PreMinimizeLayout = nil, nil, nil
    if M.minimizedBar and M.minimizedBar.Hide then M.minimizedBar:Hide() end
    ApplyMenuFrameScale(f)
    if firstOpen and x and y then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    end
    -- A place saved on a larger screen or at another scale must not leave the footer or the scale control off-screen.
    KeepWindowOnScreen(f)
    ApplyMenuFramePriority(f)
    -- Cached pages can outlive external model changes while the window is
    -- hidden, including specialization-driven profile switches. Advance the
    -- shared snapshot revision once per explicit open so SelectPage refreshes
    -- the visible page from the current MSUF_DB instead of reusing stale UI.
    M.MarkMenuDataDirty("menu-open")
    f:Show()
end

-- OnShow takes the undo baseline from the live profile. The launcher
-- lets the complete shell paint before dispatching the requested page.
function M.ShowLauncherWindow()
    ShowWindow(EnsurePersistentMenuState(), true)
end
function M.Open(pageKey)
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    local state = EnsurePersistentMenuState()
    local firstOpen = not M.activeKey
    local last = type(state.lastPage) == "string" and state.lastPage
    local scope = type(state.lastScope) == "string" and state.lastScope
    if not firstOpen or not M.frame or not M.frame:IsShown() or M.frame._msuf2Minimized then ShowWindow(state, firstOpen) end
    -- Keep pending setup on an ordinary reopen, but let the first open resume a saved page.
    if pageKey == nil and not (firstOpen and last) then
        local firstLoad = MSUF.FirstLoad6
        if firstLoad and firstLoad:ShouldShowDashboard() then pageKey = "home" end
    end
    -- A bare editor route would open the looks tab before the rail has any session history.
    local page = pageKey or last or "home"
    local opened = M.OpenEditModeEditor and M.OpenEditModeEditor(page)
    if not opened and firstOpen and not pageKey and scope then
        if page == "uf_editor" then opened = M.EditorPilot.Open(scope)
        elseif page == "gf_editor" then opened = M.GroupEditor.Restore(scope, state.lastCompanionOwner)
        elseif page == "swingtimers" and IS_FOREVER and M.EditorShell.Module(page).spec.scopeLabels[scope] then
            M.swingTimerHand = scope
        end
    end
    if not opened then
        local focus = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
        local exact = focus and not focus.consumed and focus.pageKey == page
        if exact or not M.EditorPilot.Navigate(page) then M.SelectPage(page) end
    end
    RaiseForeverPadCursor()
    return true
end
-- Keep the history session alive while the picker borrows the window. Manual restore/close cancels the pick.
function M.ShowAnchorPicker(picker)
    picker:Show()
    if not picker:IsShown() then return end
    local frame, bar = M.frame, M.minimizedBar
    if not (frame and bar and frame:IsShown()) or frame._msuf2Minimized or frame._msuf2Closing then return end
    if not M.StartHistorySession("anchor-picker") then return end
    MinimizeSlashMenuWindow(frame, true)
    bar._anchorPicker = picker
    picker._returnMenu = function()
        bar._anchorPicker = nil
        if frame._msuf2Minimized and bar:IsShown() and not frame._msuf2Closing and not M.IsConfigCombatLocked() then
            RestoreMinimizedSlashMenu(frame, true)
        end
        M.EndHistorySession("anchor-picker")
    end
    -- The original writer checks that its editor row is visible. Restore before it validates and records the change.
    local commit = picker._onPick
    picker._onPick = function(name)
        if bar._anchorPicker ~= picker then return end
        picker:Hide()
        if commit and frame:IsShown() and not M.IsConfigCombatLocked() then commit(name) end
    end
end
function M.Toggle(pageKey)
    if M.BlockCombatAction and M.BlockCombatAction() then
        HideSlashMenuAndMinibar(M.frame)
        return false
    end
    local f = BuildWindow()
    if M.minimizedBar and M.minimizedBar.IsShown and M.minimizedBar:IsShown() then
        M.Open(pageKey or M.activeKey)
        return
    end
    if f:IsShown() and (not pageKey or pageKey == M.activeKey) then
        HideSlashMenuAndMinibar(f)
    else
        M.Open(pageKey)
    end
    return true
end

if IS_FOREVER then
    -- LB/RB press the status strip's Back/Forward page buttons, so the pad
    -- walks the same page history as the mouse.
    local function PressHistoryButton(button)
        if button and button:IsVisible() and button:IsEnabled() then button:Click() end
    end
    -- View jumps between the navigation rail and the page; each page keeps the
    -- spot the pad last left in it.
    local pageSpots = {}
    local function RememberPageSpot(navigation)
        local content = M.scrollFrame
        if M.activeKey and content and navigation.IsSelectionIn(content) then
            pageSpots[M.activeKey] = navigation.GetSelection()
        end
    end
    local function JumpNavigationContent()
        local navigation = MSUF.PadNavigation
        local content = M.scrollFrame
        if not (navigation and content) then return end
        if navigation.IsSelectionIn(content) then
            RememberPageSpot(navigation)
            local button = M.navButtons and M.activeKey and M.navButtons[M.activeKey]
            if not (button and navigation.SelectControl(button)) and M.navButtons then
                for _, other in pairs(M.navButtons) do
                    if navigation.SelectControl(other) then return end
                end
            end
        else
            navigation.SelectFirstIn(content, M.activeKey and pageSpots[M.activeKey])
        end
    end
    local padActions = {
        PADLSHOULDER = function() PressHistoryButton(M.pageHistoryBackButton) end,
        PADRSHOULDER = function() PressHistoryButton(M.pageHistoryForwardButton) end,
        PADBACK = JumpNavigationContent,
    }
    -- Y where nothing moves opens the navigation search with the keyboard; LT
    -- held with LB/RB undoes/redoes through the menu's history.
    local padOptions = {
        hints = { "PADLSHOULDER/PADRSHOULDER", "Previous / next page", "PADBACK", "Navigation / content" },
        searchField = function() return M.nav and M.nav.searchBox end,
        undo = function() return M.Undo() == true end,
        redo = function() return M.Redo() == true end,
    }
    -- The window takes the pad again after every page change, so a press that
    -- rebuilt the page keeps a visible selection. B and Start close the menu.
    local function ShowForeverPadNavigation()
        local navigation = MSUF.PadNavigation
        local frame = M.frame
        if not (navigation and frame and frame:IsShown()) then return end
        navigation.Attach(frame, HideSlashMenuAndMinibar, padActions, padOptions)
        navigation.Activate(frame)
    end
    -- The Suite's embedded Skinning pages call this after building a page.
    M.ResumeForeverPadNavigation = ShowForeverPadNavigation
    local SelectPage = M.SelectPage
    function M.SelectPage(...)
        local navigation = MSUF.PadNavigation
        if navigation then RememberPageSpot(navigation) end
        local selected = SelectPage(...)
        ShowForeverPadNavigation()
        return selected
    end
end

-- InstallWindowInteractions creates the bar when the window is first built.
Parts.CreateMinimizedBar = CreateMinimizedBar
