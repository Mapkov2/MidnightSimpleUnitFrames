--- Shell/Menu2/MSUF_Menu2_Widgets_PageBuilder.lua
--- W.PageBuilder and everything private to it: menu focus requests, scrolling
--- to and flashing a focused section, collapsible sections and their header
--- layout, the per-build layout and section methods, nested aura builders and
--- the uniform settings rows (W.SettingsRows).
---
--- Split from MSUF_Menu2_Widgets.lua; loads right after it.

local _, MSUF = ...
local FILE = "Shell/Menu2/MSUF_Menu2_Widgets_PageBuilder.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", FILE, MSUF.Util)
local M = MSUF.MSUF2
local T = M.Theme
local W = M.Widgets
local Shared = W._Shared
local ExportPublic = MSUF.ExportPublic
local C_Timer = M.MenuTimer or C_Timer
local floor, max, min = math.floor, math.max, math.min
local Tr = M.TranslateText
local ACCORDION_OPEN_CORNER_SIZE = Shared.ACCORDION_OPEN_CORNER_SIZE
local ACCORDION_HEADER_RIGHT_INSET = Shared.ACCORDION_HEADER_RIGHT_INSET
local ThemeColor = Shared.ThemeColor
local CreateAccordionRoundedRegions = W.CreateAccordionRoundedRegions
local CreateAccordionOpenHighlight = W.CreateAccordionOpenHighlight
local SetSearchText = Shared.SetSearchText
local SetSearchTitle = Shared.SetSearchTitle
local PlaceBackdropFrameBehindControls = Shared.PlaceBackdropFrameBehindControls
local RegisterSearchObject = W.RegisterSearchObject
local QueueDockedPreviewOwnershipRefresh = Shared.QueueDockedPreviewOwnershipRefresh

local function CurrentMenuFocusRequest()
    return MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
end
local function MenuFocusRequestMatches(pageKey, sectionId)
    local req = CurrentMenuFocusRequest()
    if type(req) ~= "table" or not req.sectionId then return nil end
    if req.explicit ~= true then return nil end
    if req.consumed == true then return nil end
    if tostring(req.sectionId) ~= tostring(sectionId or "") then return nil end
    if req.pageKey and tostring(req.pageKey) ~= tostring(pageKey or "") then return nil end
    return req
end
local function ConsumeMenuFocusRequest(req)
    if type(req) == "table" and CurrentMenuFocusRequest() == req then req.consumed = true end
end
-- Every collapsible section reads two state tables while it builds and
-- refreshes. Once the persisted per-character state holds the bound table
-- there is nothing to resolve; only the first read (or a rebound table) runs
-- the full EnsurePersistentMenuState pass.
local function MenuStateTable(field)
    local bound = M[field]
    local state = M._persistentMenuState
    if bound ~= nil and state and state[field] == bound then return bound end
    M[field] = M.GetPersistentMenuStateTable(field)
    return M[field]
end
local function GetCollapseHintClickState() return MenuStateTable("collapseHintClickState") end
local function RefreshCollapseHintSuppression(entry)
    local hint = entry and entry.hint
    if not hint then return end
    local counts = GetCollapseHintClickState()
    local count = tonumber(counts and counts.total) or 0
    hint._msuf2SuppressCollapseHint = count >= (tonumber(T.collapseHintClickHideThreshold) or 8)
end
local function CloseAutoFocusedSections(pageKey)
    local entry = M.cache and M.cache[pageKey]
    local sections = entry and entry.sections
    if type(sections) ~= "table" then return false end
    local changed
    local relayout = {}
    for _, section in pairs(sections) do
        local collapsible = section and section._msuf2CollapsibleEntry
        if collapsible and collapsible._msuf2AutoOpened == true then
            collapsible._msuf2AutoOpened = nil
            collapsible._msuf2Closing = nil
            collapsible._msuf2MotionActive = nil
            collapsible.open = false
            if collapsible.body then
                if collapsible.body.SetAlpha then collapsible.body:SetAlpha(1) end
                if collapsible.body.Hide then collapsible.body:Hide() end
            end
            if collapsible._msuf2RefreshHeaderTone then collapsible._msuf2RefreshHeaderTone(false) end
            if T.ApplyCollapseVisual then T.ApplyCollapseVisual(collapsible.arrow, collapsible.hint, false) end
            if collapsible.builder then relayout[collapsible.builder] = true end
            changed = true
        end
    end
    if changed then
        for builder in pairs(relayout) do
            if builder.RelayoutCollapsibles then builder:RelayoutCollapsibles() end
        end
    end
    return changed and true or false
end
-- Everything private to W.PageBuilder lives here: the per-build method
-- installers, the shared collapsible-header layout pass and the state notifier.
local PageBuilderStages = {}
function PageBuilderStages.NotifyCollapsibleSectionState(entry, open)
    if not entry then return end
    open = open and true or false
    if entry._msuf2LastNotifiedOpen == open then return end
    entry._msuf2LastNotifiedOpen = open
    local fn = M.OnCollapsibleSectionStateChanged
    if type(fn) == "function" then fn(entry.pageKey, entry.sectionId, open, entry) end
end
local SECTION_FOCUS_GAP = 12
-- Vertical room between settings groups in the page flow: cards/headers and
-- accordions. Rows inside a group keep their own compact spacing.
local SECTION_FLOW_GAP = 16
local ACCORDION_FLOW_GAP = 12
W.SECTION_FLOW_GAP, W.ACCORDION_FLOW_GAP = SECTION_FLOW_GAP, ACCORDION_FLOW_GAP
local function EffectiveFrameScale(frame, fallback)
    local scale = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale())
    if not scale or scale <= 0 then return fallback or 1 end
    return scale
end
local function ScrollToCollapsibleEntry(entry)
    local outer = entry and entry.outer
    local scroll = M.scrollFrame
    local child = M.scrollChild
    if not (outer and scroll and child and outer.GetTop and child.GetTop and scroll.SetVerticalScroll) then return false end
    local childTop = child:GetTop()
    local outerTop = outer:GetTop()
    if not (childTop and outerTop) then return false end
    local scrollScale = EffectiveFrameScale(scroll, 1)
    local childScale = EffectiveFrameScale(child, scrollScale)
    local outerScale = EffectiveFrameScale(outer, scrollScale)
    local contentOffset = ((childTop * childScale) - (outerTop * outerScale)) / scrollScale
    scroll:SetVerticalScroll(max(0, floor(contentOffset + 0.5) - SECTION_FOCUS_GAP))
    if scroll._msuf2RefreshScrollBar then scroll:_msuf2RefreshScrollBar() end
    return true
end
local function FlashCollapsibleHeader(entry)
    local header = entry and entry.header
    if not header then return end
    if not entry._msuf2FocusFlash then
        local flash = PixelLayoutRegion(CreateFrame("Frame", nil, header))
        flash:SetAllPoints(header)
        flash:EnableMouse(false)
        local c = T.colors.accent or ThemeColor("coreBlue", { 0.060, 0.250, 0.390, 1.00 })
        local flashFill = CreateAccordionRoundedRegions(flash, "ARTWORK", 0)
        flashFill:SetColorTexture(c[1], c[2], c[3], 0.18)
        flash._msuf2RoundedFill = flashFill
        flash:SetAlpha(0)
        flash:Hide()
        entry._msuf2FocusFlash = flash
    end
    local flash = entry._msuf2FocusFlash
    entry._msuf2FocusToken = (entry._msuf2FocusToken or 0) + 1
    local token = entry._msuf2FocusToken
    if flash:IsShown() then T.StopMotion(flash) end
    flash:SetAlpha(0.72)
    flash:Show()
    -- Quiesce can cancel the hold timer before any animation exists.
    local function ClearFlash()
        if entry._msuf2FocusToken ~= token then return end
        M.MenuRuntime:SetQuiesceSettler(flash, nil)
        flash:Hide()
        flash:SetAlpha(0)
    end
    local function FadeOut()
        if entry._msuf2FocusToken ~= token then return end
        if T.PlayMotion then
            T.PlayMotion(flash, "controlFocusOut", {
                fromAlpha = flash.GetAlpha and flash:GetAlpha() or 0.72,
                toAlpha = 0,
                duration = 0.18,
                onFinished = ClearFlash,
            })
        else
            ClearFlash()
        end
    end
    if C_Timer.After(0.14, FadeOut) then
        M.MenuRuntime:SetQuiesceSettler(flash, ClearFlash)
    else
        ClearFlash()
    end
end

--- Used by search/edit-mode deep links. Opens the section, scrolls it into view,
--- and flashes the header without permanently changing accordion state unless
--- the caller asks to persist.
function W.FocusCollapsibleSection(section, opts)
    local entry = section and section._msuf2CollapsibleEntry
    if not entry then return false end
    opts = opts or {}
    -- Pages that show only one section group at a time (e.g. the Colors
    -- categories) install this to reveal the group the target lives in.
    if type(entry._msuf2EnsureVisible) == "function" then entry._msuf2EnsureVisible(entry) end
    local chain, cursor = {}, entry
    while cursor do
        table.insert(chain, 1, cursor)
        cursor = cursor.ancestorEntry
    end
    for i = 1, #chain do
        local current = chain[i]
        local wasOpen = current.open == true
        current._msuf2MotionSerial = (current._msuf2MotionSerial or 0) + 1
        current._msuf2MotionActive = nil
        current.open = true
        current._msuf2Closing = nil
        if opts.persist == true then
            current._msuf2AutoOpened = nil
            if M.accordionState and current.stateKey then M.accordionState[current.stateKey] = true end
        elseif not wasOpen or current._msuf2AutoOpened == true then
            current._msuf2AutoOpened = true
        end
        if current.body then
            current.body:Show()
            if current.body.SetAlpha then current.body:SetAlpha(1) end
        end
        if current.builder and current.builder.RelayoutCollapsibles then current.builder:RelayoutCollapsibles() end
    end
    local visit = M.pageVisit
    local function FinishFocus()
        if M.pageVisit ~= visit then return end
        if opts.scroll ~= false then ScrollToCollapsibleEntry(entry) end
        if opts.flash ~= false then
            FlashCollapsibleHeader(entry)
        end
        if opts.onFocus then opts.onFocus() end
    end
    -- Open sections still building one per frame move the target: scroll once they are done.
    local ctx = entry.builder and entry.builder.ctx
    local frame = ctx and ctx._msuf2OpenSectionFrame
    if frame and frame:IsVisible() then
        frame.afterLayout = FinishFocus
    else
        C_Timer.After(0, FinishFocus)
    end
    return true
end
function M.FocusRequestedSection(pageKey, opts)
    local req = CurrentMenuFocusRequest()
    if type(req) ~= "table" or not req.sectionId then
        CloseAutoFocusedSections(pageKey or M.activeKey)
        return false
    end
    if req.consumed == true then return false end
    if req.explicit ~= true then
        CloseAutoFocusedSections(pageKey or req.pageKey or M.activeKey)
        return false
    end
    pageKey = pageKey or req.pageKey or M.activeKey
    if req.pageKey and tostring(req.pageKey) ~= tostring(pageKey or "") then
        CloseAutoFocusedSections(pageKey)
        return false
    end
    local entry = M.cache and M.cache[pageKey]
    local sections = entry and entry.sections
    local section = sections and sections[tostring(req.sectionId)]
    if not section and entry and type(entry._msuf2ResolveMissingSection) == "function" then
        -- Lazily built section groups (Colors categories) can materialize the
        -- requested section on demand before the focus attempt gives up.
        section = entry._msuf2ResolveMissingSection(tostring(req.sectionId))
    end
    if not section then
        CloseAutoFocusedSections(pageKey)
        return false
    end
    ExportPublic("MSUF_EM2_MenuFocusSection", section)
    local focusOpts = opts
    if req.persistSection == true then
        -- Keep request-owned options isolated: callers may reuse their table
        -- for temporary search/edit-mode focus, which must remain transient.
        focusOpts = {}
        for key, value in pairs(opts or {}) do focusOpts[key] = value end
        focusOpts.persist = true
    end
    -- An editor resolver has already revealed its home when it returns the inspector.
    local focused = entry.editorUI and section == entry.editorUI.inspector or W.FocusCollapsibleSection(section, focusOpts)
    if focused then ConsumeMenuFocusRequest(req) end
    return focused
end
function M.CloseAutoFocusedSections(pageKey)
    return CloseAutoFocusedSections(pageKey or M.activeKey)
end

--- Page layout builder used by most Menu2 pages. It owns vertical flow,
--- collapsible section state, search metadata registration, and content height.
local function NextGuidedTourOrder(ctx)
    local entry = ctx and ctx.entry
    if type(entry) ~= "table" then return nil end
    entry._msuf2GuidedTourOrder = (tonumber(entry._msuf2GuidedTourOrder) or 0) + 1
    return entry._msuf2GuidedTourOrder
end

local function WatchSectionActionHover(frame, refresh)
    if not frame or frame._msuf2RefreshSectionAction == refresh then return end
    frame._msuf2RefreshSectionAction = refresh
    frame:HookScript("OnEnter", refresh)
    frame:HookScript("OnLeave", refresh)
end

-- The button keeps its header space even when hidden. A pointer over a
-- header child or a controller selection on that child also counts.
function W.AttachSectionActionVisibility(entry, button)
    local header = entry.header
    local function Refresh()
        local popup = button._msuf2GetSectionPopup and button._msuf2GetSectionPopup()
        local popupOpen = popup and popup:IsShown()
        if not entry.open and popupOpen then popup:Hide() end
        local navigation = MSUF.PadNavigation
        local shown = entry.open and (popupOpen or header:IsMouseOver()
            or (navigation and navigation.IsSelectionIn(header)))
        button:SetShown(shown == true)
    end
    entry._msuf2RefreshSectionAction = Refresh
    WatchSectionActionHover(header, Refresh)
    WatchSectionActionHover(button, Refresh)
    header:HookScript("OnShow", Refresh)
    Refresh()
end

--- Header layout for one collapsible entry: the UX summary, the badge row, or
--- the hint. Shared by every accordion instead of one closure body per section;
--- the section's wrapper hands in the regions it captured at creation.
function PageBuilderStages.RefreshCollapsibleHeaderLayout(entry, header, hint, label, arrow, width)
    local actionRefresh = entry._msuf2RefreshSectionAction
    if actionRefresh then
        WatchSectionActionHover(entry.featureSwitch, actionRefresh)
        WatchSectionActionHover(entry._msuf2CustomBadge, actionRefresh)
    end
    local headerW = width
    local reserve = math.max(120, math.min(136, math.floor(headerW * 0.38 + 0.5)))
    local swatchReserve = (tonumber(entry._msuf2ColorSwatchReserve) or 0)
        + (tonumber(entry._msuf2FeatureSwitchReserve) or 0)
    if entry._msuf2UXSummary then
        local actions = tonumber(entry._msuf2ActionReserve) or 0
        if entry.featureSwitch then
            entry.featureSwitch:ClearAllPoints()
            entry.featureSwitch:SetPoint("RIGHT", header, "RIGHT", -14 - actions - (tonumber(entry._msuf2ColorSwatchReserve) or 0), 0)
        end
        if entry._msuf2SectionActions then
            entry._msuf2SectionActions:ClearAllPoints()
            entry._msuf2SectionActions:SetPoint("RIGHT", header, "RIGHT", -10 - (tonumber(entry._msuf2ColorSwatchReserve) or 0), 0)
        end
        local right = 16 + swatchReserve + actions
        local custom = entry._msuf2CustomBadge
        if custom then
            -- The Custom marker sits left of the switch and actions; a narrow
            -- header drops it before the title loses its last 150px.
            local customW = (custom.GetWidth and custom:GetWidth()) or 0
            if entry._msuf2CustomBadgeWanted == true and headerW - right - customW - 8 >= 150 then
                custom:ClearAllPoints()
                custom:SetPoint("RIGHT", header, "RIGHT", -right, 0)
                custom:Show()
                right = right + customW + 8
            else
                custom:Hide()
            end
        end
        local left = math.max(180, math.min(330, math.floor(headerW * 0.34)))
        local room = headerW - left - right
        local summary = entry._msuf2UXSummary
        summary:ClearAllPoints()
        summary:SetPoint("LEFT", header, "LEFT", left, 0)
        summary:SetWidth(math.max(1, room))
        local showSummary = not entry.open and room >= 110
        if showSummary and entry._msuf2SummaryPrimary then
            local measure = summary.GetUnboundedStringWidth or summary.GetStringWidth
            T.SetTranslatedText(summary, entry._msuf2SummaryText)
            if measure(summary) > room - 2 then
                T.SetTranslatedText(summary, entry._msuf2SummaryPrimary)
                if measure(summary) > room - 2 then
                    T.SetTranslatedText(summary, entry._msuf2SummarySecondary or "")
                    if measure(summary) > room - 2 then T.SetTranslatedText(summary, "") end
                end
            end
        end
        showSummary = showSummary and (summary:GetText() or "") ~= ""
        summary:SetShown(showSummary)
        hint:Hide()
        local badges = entry._msuf2Badges
        if badges then
            for _, badge in ipairs(badges) do badge:Hide() end
        end
        label:ClearAllPoints()
        label:SetPoint("LEFT", arrow, "RIGHT", 8, 0)
        label:SetPoint("RIGHT", header, "LEFT", showSummary and (left - 16) or math.max(80, headerW - right), 0)
        return
    end
    if not entry._msuf2ManualHintLayout then
        local badges = entry._msuf2Badges
        if badges and #badges > 0 then
            local availableBadges = {}
            local availableW = headerW - 12 - 28 - (headerW < 520 and 96 or 136) - swatchReserve
            local totalW = 0
            for i = 1, #badges do
                local badge = badges[i]
                if badge and badge._msuf2BadgeWantedShown ~= false then
                    local bw = (badge.GetWidth and badge:GetWidth()) or 0
                    if bw > 0 then
                        totalW = totalW + bw + (#availableBadges > 0 and 8 or 0)
                        availableBadges[#availableBadges + 1] = badge
                    end
                end
            end
            availableW = max(0, availableW)
            while #availableBadges > 1 and totalW > availableW do
                local badge = availableBadges[#availableBadges]
                totalW = totalW - ((badge.GetWidth and badge:GetWidth()) or 0) - (#availableBadges > 1 and 8 or 0)
                availableBadges[#availableBadges] = nil
            end
            if #availableBadges == 1 and totalW > availableW then availableBadges[1] = nil end
            local right = -12 - swatchReserve
            for i = #badges, 1, -1 do
                local badge = badges[i]
                if badge then badge:SetShown(false) end
            end
            for i = #availableBadges, 1, -1 do
                local badge = availableBadges[i]
                local bw = (badge.GetWidth and badge:GetWidth()) or 0
                badge:ClearAllPoints()
                badge:SetPoint("RIGHT", header, "RIGHT", right, 0)
                badge:SetShown(true)
                right = right - bw - 8
            end
            if #availableBadges > 0 then
                if hint.Hide then hint:Hide() end
                label:ClearAllPoints()
                label:SetPoint("LEFT", arrow, "RIGHT", 8, 0)
                label:SetPoint("RIGHT", header, "RIGHT", right - 8, 0)
                label:SetJustifyH("LEFT")
                return
            end
        end
        if hint.Show then hint:Show() end
        hint:ClearAllPoints()
        hint:SetPoint("TOPRIGHT", header, "TOPRIGHT", -(12 + swatchReserve), -1)
        hint:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", -(12 + swatchReserve), 1)
        hint:SetPoint("LEFT", header, "RIGHT", -(12 + reserve + swatchReserve), 0)
        hint:SetJustifyH("RIGHT")
        label:ClearAllPoints()
        label:SetPoint("LEFT", arrow, "RIGHT", 8, 0)
        label:SetPoint("RIGHT", hint, "LEFT", -8, 0)
        label:SetJustifyH("LEFT")
    end
end
-- User disclosures share the rail's native ease-out. Search/focus and initial layout
-- remain immediate; only visible interaction creates a finite driver.
local ACCORDION_MOTION_LAYOUT = { skipStateRefresh = true, deferPreview = true }
function PageBuilderStages.AccordionHeight(entry)
    local height = entry.open and entry.contentHeight or 0
    local driver = entry._msuf2AccordionMotion
    if entry._msuf2MotionActive then
        local channel = driver.channels[1]
        channel.target = height
        height = max(0, min(entry.contentHeight, channel.value))
    end
    return entry.headerHeight + height
end
function PageBuilderStages.UpdateAccordionBody(entry)
    local driver = entry._msuf2AccordionMotion
    local moving = entry._msuf2MotionActive == true
    if not moving then T.ApplyCollapseRotation(entry.arrow, entry.open, true) end
    if not moving and driver and driver:GetScript("OnUpdate") then driver:Stop() end
    if entry._msuf2ClipMotion ~= moving then
        entry._msuf2ClipMotion = moving
        if moving then
            entry._msuf2RestoreClipping = entry.outer:DoesClipChildren()
            entry.outer:SetClipsChildren(true)
        elseif driver then
            entry.outer:SetClipsChildren(entry._msuf2RestoreClipping == true)
        end
    end
    local shown = entry.open or moving
    if entry.body._msuf2ShownState == shown then return false end
    entry.body._msuf2ShownState = shown
    if shown and not entry.bodySurface then
        entry.bodySurface = PageBuilderStages.CreateBodySurface(entry.outer, entry.headerHeight, false)
    end
    entry.body:SetShown(shown)
    if entry.bodySurface then entry.bodySurface:SetShown(shown) end
    return true
end
function PageBuilderStages.PaintAccordionMotion(driver)
    local entry = driver.entry
    if not entry._msuf2MotionActive then return end
    if not driver:GetScript("OnUpdate") then entry._msuf2MotionActive = nil end
    local highlight = entry.headerOpenHighlight
    if highlight then
        highlight:SetProgress(driver.channels[2].value)
        if not entry._msuf2MotionActive then entry.headerBg:SetAlpha(entry._msuf2OpenHighlightShown and 0 or 1) end
    end
    entry.builder:RelayoutCollapsibles(entry._msuf2MotionActive and ACCORDION_MOTION_LAYOUT or nil)
end
function PageBuilderStages.PrepareAccordionMotion(entry, animated)
    if animated and entry.outer:IsVisible() and not T.ReducedMotionEnabled() then
        local driver = entry._msuf2AccordionMotion
        if not driver then
            driver = W.CreateLayoutMotion(entry.outer, PageBuilderStages.PaintAccordionMotion)
            driver.entry = entry
            driver.channels[1] = { value = 0, velocity = 0, target = 0 }
            driver.channels[2] = { value = 0, velocity = 0, target = 0 }
            entry._msuf2AccordionMotion = driver
        end
        if not entry._msuf2MotionActive then
            local channel = driver.channels[1]
            driver.channels[2].value = entry._msuf2OpenHighlightShown and 1 or 0
            channel.value = max(0, entry.outer:GetHeight() - entry.headerHeight)
            channel.velocity = 0
        end
        entry._msuf2MotionActive = true
        return driver
    end
    entry._msuf2MotionActive = nil
    if entry._msuf2AccordionMotion then entry._msuf2AccordionMotion:Stop() end
end
function PageBuilderStages.SetAccordionOpen(entry, value, animated)
    local wanted = value == true or value == 1
        or type(value) == "string" and (value:lower() == "true" or value:lower() == "on" or value == "1")
    if entry.open == wanted and not entry._msuf2MotionActive then return true end
    local driver = PageBuilderStages.PrepareAccordionMotion(entry, animated)
    entry._msuf2MotionSerial = (entry._msuf2MotionSerial or 0) + 1
    if T.StopMotion then T.StopMotion(entry.body) end
    entry._msuf2Closing = nil
    entry.open = wanted
    entry._msuf2RefreshHeaderTone(false)
    M.accordionState[entry.stateKey] = wanted
    entry.body:SetAlpha(1)
    entry.builder:RelayoutCollapsibles()
    if wanted and type(entry._msuf2SettleContentLayout) == "function" then
        entry._msuf2SettleContentLayout()
        entry.builder:RelayoutCollapsibles()
    end
    if driver then W.PlayLayoutMotion(driver) end
    return entry.open == wanted
end
-- A card inside a collapsible flow is laid out together with the accordions.
local function AddSectionLayoutEntry(builder, section, height)
    section._msuf2SectionFlowGap = SECTION_FLOW_GAP
    if not builder._collapsibleStartY then return end
    builder.layoutEntries[#builder.layoutEntries + 1] = { kind = "section", frame = section, height = height, gap = SECTION_FLOW_GAP }
end
--- The builder's vertical-flow and relayout methods; installed once per build.
function PageBuilderStages.InstallLayoutMethods(b, ctx, UpdateContentHeight)
    function b:RequestRelayoutCollapsibles(opts)
        if ctx and ctx._msuf2Building then
            self._msuf2RelayoutPending = true
            return
        end
        return self:RelayoutCollapsibles(opts)
    end
    function b:RelayoutCollapsibles(opts)
        opts = type(opts) == "table" and opts or nil
        self._msuf2RelayoutPending = nil
        if not self._collapsibleStartY then return false end
        local y = self._collapsibleStartY
        local layoutChanged = false
        local entries = (#self.layoutEntries > 0) and self.layoutEntries or self.collapsibles
        for i = 1, #entries do
            local entry = entries[i]
            if entry.kind == "section" then
                local section = entry.frame
                if section and not section._msuf2FlowHidden then
                    local h = (section.GetHeight and section:GetHeight()) or entry.height or 120
                    -- Compared field by field: a relayout runs on every
                    -- disclosure and settle and must not build key strings.
                    if section._msuf2RelayoutParent ~= self.parent or section._msuf2RelayoutX ~= self.x
                        or section._msuf2RelayoutY ~= y or section._msuf2RelayoutH ~= h
                    then
                        section._msuf2RelayoutParent, section._msuf2RelayoutX = self.parent, self.x
                        section._msuf2RelayoutY, section._msuf2RelayoutH = y, h
                        section:ClearAllPoints()
                        section:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, y)
                        layoutChanged = true
                    end
                    y = y - h - (entry.gap or SECTION_FLOW_GAP)
                end
            elseif not entry.outer._msuf2FlowHidden then
                local open = entry.open and true or false
                local openChanged = entry._msuf2RelayoutOpen ~= open
                entry._msuf2RelayoutOpen = open
                local outerH = PageBuilderStages.AccordionHeight(entry)
                if entry._msuf2RelayoutParent ~= self.parent or entry._msuf2RelayoutX ~= self.x
                    or entry._msuf2RelayoutY ~= y or entry._msuf2RelayoutH ~= outerH or openChanged
                then
                    entry._msuf2RelayoutParent, entry._msuf2RelayoutX = self.parent, self.x
                    entry._msuf2RelayoutY, entry._msuf2RelayoutH = y, outerH
                    entry.outer:ClearAllPoints()
                    entry.outer:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, y)
                    entry.outer:SetHeight(outerH)
                    layoutChanged = true
                end
                if PageBuilderStages.UpdateAccordionBody(entry) then layoutChanged = true end
                if openChanged or (opts and opts.refreshVisuals) then
                    if entry.body.SetAlpha and not entry._msuf2MotionActive then entry.body:SetAlpha(1) end
                    T.ApplyCollapseVisual(entry.arrow, entry.hint, open, not entry._msuf2MotionActive)
                    if openChanged and entry._msuf2UXSummary then entry._msuf2RefreshLayout() end
                    if entry._msuf2RefreshHeaderTone then entry._msuf2RefreshHeaderTone(false) end
                    if entry._msuf2RefreshColorSwatchVisibility then entry._msuf2RefreshColorSwatchVisibility() end
                    if entry._msuf2RefreshSectionAction then entry._msuf2RefreshSectionAction() end
                    PageBuilderStages.NotifyCollapsibleSectionState(entry, open)
                end
                local refreshState = entry._msuf2RefreshState
                local refreshUntracked = opts and opts.refreshUntrackedState
                local trackedState = refreshState and entry._msuf2TrackedRefreshState == refreshState
                if refreshState
                    and not (opts and opts.skipStateRefresh)
                    and (openChanged or (refreshUntracked and not trackedState) or (opts and opts.forceStateRefresh))
                then
                    refreshState(entry)
                end
                -- A lazy disclosure can resize the outer frame inside a state callback
                -- before its animation advances. Follow the displayed height during motion.
                local height = entry._msuf2MotionActive and entry.outer:GetHeight() or PageBuilderStages.AccordionHeight(entry)
                y = y - height - ACCORDION_FLOW_GAP
            end
        end
        if self.y ~= y then
            self.y = y
            layoutChanged = true
        end
        local contentHeight = math.abs(y) + 42
        if self._msuf2LastContentHeight ~= contentHeight then
            self._msuf2LastContentHeight = contentHeight
            UpdateContentHeight(contentHeight, opts)
            layoutChanged = true
        end
        if layoutChanged and not (opts and opts.deferPreview) then QueueDockedPreviewOwnershipRefresh(M.scrollFrame) end
        return layoutChanged
    end
    --- opts.translated marks a title the caller composed from translated parts
    --- (M.Format with a translated argument); it is shown as it is.
    function b:Section(title, height, opts)
        local translated = opts ~= nil and opts.translated == true
        local section = T.Panel(self.parent, nil, T.colors.panel2, T.colors.cardBorder or T.colors.borderSoft, "card")
        SetSearchTitle(section, title)
        RegisterSearchObject(section, title, "section")
        section:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, self.y)
        section:SetSize(self.width, height or 120)
        section._msuf2CursorY = -40
        section._msuf2ContentX = 16
        section._msuf2Width = self.width
        section._msuf2ContextColorHost = true
        section._msuf2ContextColorHostTitle = title
        local fs = T.Font(section, "GameFontNormal", translated and "" or (title or ""), T.colors.text, "section")
        if translated then T.SetTranslatedText(fs, title or "") end
        SetSearchText(fs, title)
        fs:SetPoint("TOPLEFT", 16, -12)
        section.title = fs
        self.y = self.y - (height or 120) - SECTION_FLOW_GAP
        UpdateContentHeight(math.abs(self.y) + 28)
        AddSectionLayoutEntry(self, section, height or 120)
        return section
    end
end
--- Closed-accordion decoration on demand. A section that builds closed gets
--- neither its body card nor its open highlight until it first opens; both are
--- hidden while closed and most sections never open in a session. A theme
--- change rebuilds every cached page and the highlight is repainted from the
--- live tokens on every tone refresh, so a late copy matches the eager one.
function PageBuilderStages.CreateBodySurface(outer, headerH, shown)
    local bodySurface = T.Panel(outer, nil, T.colors.panel2, T.colors.cardBorder or T.colors.borderSoft, "card")
    bodySurface:SetPoint("TOPLEFT", outer, "TOPLEFT", 0, -(headerH + ACCORDION_OPEN_CORNER_SIZE))
    -- Match the header's scrollbar clearance. Extending the open surface to
    -- the full wrapper width puts its right border underneath the viewport
    -- edge, where it is visibly clipped while scrolling.
    bodySurface:SetPoint("BOTTOMRIGHT", outer, "BOTTOMRIGHT", -ACCORDION_HEADER_RIGHT_INSET, 0)
    bodySurface:SetShown(shown)
    PlaceBackdropFrameBehindControls(bodySurface, outer)
    return bodySurface
end
--- Repaints the open highlight from the live accent tokens (SavedVariables may
--- apply the accent after Options loaded); create = true builds it first.
function PageBuilderStages.PaintOpenHighlight(entry, create)
    local highlight = entry.headerOpenHighlight
    local from, to = entry._msuf2HeaderActiveFrom, entry._msuf2HeaderActiveTo
    if not (from and to and (create or (highlight and highlight.SetColors))) then return highlight end
    local activeBlue = ThemeColor("coreGlow", { 0.231, 0.510, 0.965, 1.00 })
    local activeDeep = ThemeColor("coreBlue", { 0.141, 0.365, 0.741, 1.00 })
    from[1], from[2], from[3] = activeBlue[1], activeBlue[2], activeBlue[3]
    to[1], to[2], to[3] = activeDeep[1], activeDeep[2], activeDeep[3]
    if highlight then
        highlight:SetColors(from, to)
    else
        highlight = CreateAccordionOpenHighlight(entry.header, from, to)
        entry.headerOpenHighlight = highlight
    end
    return highlight
end
--- The frames of one accordion section: the empty wrapper, the header with its
--- surface, open highlight, arrow, title and hint, and the content body. The
--- returned table becomes the section's collapsible entry.
function PageBuilderStages.CreateAccordionFrames(builder, title, height, open)
    local headerH = 32
    -- The wrapper must stay visually empty. A full card surface here sits
    -- underneath the header and fills its transparent rounded corners.
    local outer = PixelLayoutLeaf(CreateFrame("Frame", nil, builder.parent))
    outer._msuf2NoPanelNeon = true
    SetSearchTitle(outer, title)
    RegisterSearchObject(outer, title, "section")
    outer:SetPoint("TOPLEFT", builder.parent, "TOPLEFT", builder.x, builder.y)
    outer:SetSize(builder.width, headerH + (open and (height or 120) or 0))
    local bodySurface = open and PageBuilderStages.CreateBodySurface(outer, headerH, true) or nil
    local header = PixelLayoutLeaf(CreateFrame("Button", nil, outer))
    SetSearchTitle(header, title)
    header:SetPoint("TOPLEFT", outer, "TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", outer, "TOPRIGHT", -ACCORDION_HEADER_RIGHT_INSET, 0)
    header:SetHeight(headerH)
    local headerBg = CreateAccordionRoundedRegions(header, "BACKGROUND", 0)
    local headerSurface = ThemeColor("coreSurface", T.colors.panel2)
    headerBg:SetColorTexture(headerSurface[1], headerSurface[2], headerSurface[3], 0.58)
    local headerActiveBlue = ThemeColor("coreGlow", { 0.231, 0.510, 0.965, 1.00 })
    local headerActiveDeep = ThemeColor("coreBlue", { 0.141, 0.365, 0.741, 1.00 })
    local headerActiveFrom = { headerActiveBlue[1], headerActiveBlue[2], headerActiveBlue[3], 0.62 }
    local headerActiveTo = { headerActiveDeep[1], headerActiveDeep[2], headerActiveDeep[3], 0.56 }
    local headerOpenHighlight
    if open then headerOpenHighlight = CreateAccordionOpenHighlight(header, headerActiveFrom, headerActiveTo) end
    local arrow = PixelLayoutLeaf(header:CreateTexture(nil, "OVERLAY"))
    arrow:SetSize(10, 10)
    arrow:SetPoint("LEFT", header, "LEFT", 12, 0)
    arrow:SetTexture(T.media.collapseArrow)
    -- Keep the selected face for accordion titles. Expressway's automatic
    -- Regular -> SemiBold face switch can cold-start blank until a relayout.
    local label = T.Font(header, "GameFontNormal", title or "", T.colors.text, "accordion")
    SetSearchText(label, title)
    label:SetJustifyH("LEFT")
    local hint = T.Font(header, "GameFontDisableSmall", "", T.colors.dim)
    hint:SetJustifyH("RIGHT")
    local contentW = math.min(builder.width, M.formContentMaxWidth or 980)
    local body = PixelLayoutLeaf(CreateFrame("Frame", nil, outer))
    SetSearchTitle(body, title)
    body:SetPoint("TOPLEFT", outer, "TOPLEFT", 0, -headerH)
    body:SetSize(contentW, height or 120)
    body._msuf2CursorY = -40
    body._msuf2ContentX = 16
    body._msuf2Width = contentW
    body._msuf2ContextColorHost = true
    body._msuf2ContextColorHostTitle = title
    return {
        outer = outer, header = header, headerBg = headerBg, headerOpenHighlight = headerOpenHighlight,
        _msuf2HeaderActiveFrom = headerActiveFrom, _msuf2HeaderActiveTo = headerActiveTo,
        body = body, bodySurface = bodySurface, arrow = arrow, label = label, hint = hint,
        headerHeight = headerH,
    }
end
--- Header surface and border tone of one accordion entry. Hover and open state
--- repaint from the live tokens; returns the refresh function.
function PageBuilderStages.InstallHeaderTone(entry)
    local headerBg, arrow = entry.headerBg, entry.arrow
    local function SetHeaderSolid(color, alpha)
        headerBg._msuf2TextureMode = "solid"
        headerBg:SetColorTexture(color[1], color[2], color[3], alpha)
    end
    local PaintHeaderBorder = W.CreateAccordionBorder(entry.header)
    local headerHoverColor = { 0, 0, 0, 1 }
    local function RefreshHeaderTone(hover)
        PaintHeaderBorder(entry.open, hover)
        -- SavedVariables may apply the selected accent after Options code
        -- has loaded. Resolve live tokens on every interaction transition
        -- instead of repainting a header from a stale Midnight snapshot.
        local liveSurface = ThemeColor("coreSurface", T.colors.panel2)
        local liveRaised = ThemeColor("coreRaised", { 0.026, 0.070, 0.110, 1.00 })
        local active = entry.open == true and entry.openHighlightEnabled == true
        local headerOpenHighlight = PageBuilderStages.PaintOpenHighlight(entry, active)
        local target = active and 1 or 0
        if entry._msuf2MotionActive then
            entry._msuf2AccordionMotion.channels[2].target = target
            if entry._msuf2OpenHighlightShown ~= active then headerBg:SetAlpha(1) end
        elseif entry._msuf2OpenHighlightShown ~= active or (headerOpenHighlight and headerOpenHighlight.progress ~= target) then
            if headerOpenHighlight then headerOpenHighlight:SetProgress(target) end
            headerBg:SetAlpha(1 - target)
        end
        entry._msuf2OpenHighlightShown = active
        if active then
            arrow:SetVertexColor(1, 1, 1, 0.98)
        elseif T.ApplyCollapseVisual then
            T.ApplyCollapseVisual(arrow, nil, entry.open, not entry._msuf2MotionActive)
        end
        local base = entry._msuf2HeaderBaseColor or liveSurface
        local baseAlpha = entry._msuf2HeaderBaseAlpha or (entry.open and 0.64 or 0.58)
        if hover and entry._msuf2HeaderBaseColor then
            headerHoverColor[1] = min((base[1] or 0) * 1.16, 1)
            headerHoverColor[2] = min((base[2] or 0) * 1.16, 1)
            headerHoverColor[3] = min((base[3] or 0) * 1.16, 1)
            SetHeaderSolid(headerHoverColor, max(baseAlpha, 0.42))
        elseif entry.open then
            SetHeaderSolid(hover and liveRaised or base, baseAlpha)
        elseif hover then
            SetHeaderSolid(liveRaised, 0.78)
        else
            SetHeaderSolid(base, baseAlpha)
        end
    end
    entry._msuf2RefreshHeaderTone = RefreshHeaderTone
    return RefreshHeaderTone
end
--- Open and close entry points, the header click and hover scripts, and the
--- search record of the section's expand toggle.
function PageBuilderStages.WireAccordionHeader(entry, ctx, title, collapseHintClickState, RefreshHeaderLayout, RefreshHeaderTone)
    local header = entry.header
    local function SetSectionOpenImmediate(value)
        return PageBuilderStages.SetAccordionOpen(entry, value, false)
    end
    entry.SetOpenImmediate = SetSectionOpenImmediate
    entry.SetOpenByUser = function(value)
        entry._msuf2AutoOpened = nil
        return PageBuilderStages.SetAccordionOpen(entry, value, true)
    end
    header:SetScript("OnClick", function()
        local featureSwitch = entry.featureSwitch
        if featureSwitch
            and ((featureSwitch.IsMouseOver and featureSwitch:IsMouseOver())
                or (entry._msuf2FeatureSwitchLabel and entry._msuf2FeatureSwitchLabel.IsMouseOver
                    and entry._msuf2FeatureSwitchLabel:IsMouseOver()))
        then
            if featureSwitch.IsEnabled and featureSwitch:IsEnabled() then
                featureSwitch:Click("LeftButton")
            end
            return
        end
        local nextOpen = not entry.open
        local threshold = tonumber(T.collapseHintClickHideThreshold) or 8
        collapseHintClickState.total = math.min((tonumber(collapseHintClickState.total) or 0) + 1, threshold)
        RefreshCollapseHintSuppression(entry)
        if entry.SetOpenByUser(nextOpen) then
            W.PlayMenuClickSound()
        end
    end)
    header:HookScript("OnEnter", function() RefreshHeaderTone(true) end)
    header:HookScript("OnLeave", function() RefreshHeaderTone(false) end)
    header:HookScript("OnSizeChanged", RefreshHeaderLayout)
    W.RegisterSectionToggle(entry, ctx, title)
end
function W.RegisterSectionToggle(entry, ctx, title)
    local header, sectionId = entry.header, entry.sectionId
    if type(M.RegisterSearchWidget) == "function" then
        local pageToken = tostring(ctx.key or "page"):lower():gsub("[^%w_]+", "."):gsub("^%.*", ""):gsub("%.*$", "")
        local sectionToken = sectionId:lower():gsub("[^%w_]+", "."):gsub("^%.*", ""):gsub("%.*$", "")
        if pageToken == "" then pageToken = "page" end
        if sectionToken == "" then sectionToken = "section" end
        local identity = pageToken .. ".section." .. sectionToken .. ".expanded"
        M.RegisterSearchWidget(header, {
            controlId = "menu2." .. identity,
            identityKey = identity,
            controlPath = identity:gsub("%.", "/"),
            pageKey = pageToken,
            label = M.Format("%s section", M.TranslateText(tostring(title or sectionId))),
            kind = "toggle",
            classification = "ephemeral",
            ephemeral = true,
            help = "Expands or collapses this options section.",
            command = {
                kind = "toggle",
                historyMode = "none",
                get = function() return entry.open == true end,
                set = entry.SetOpenImmediate,
            },
        })
        M.ControlSchema.Owned(header, pageToken, "sectionNavigation")
    end
end
--- The accordion builder; installed once per build.
function PageBuilderStages.InstallCollapsibleSection(b, ctx)
    function b:CollapsibleSection(id, title, height, defaultOpen)
        M.accordionState = MenuStateTable("accordionState")
        local collapseHintClickState = GetCollapseHintClickState()
        local sectionId = tostring(id or title or "section")
        local stateKey = tostring(ctx.key or "page") .. ":" .. sectionId
        local saved = M.accordionState[stateKey]
        local open = (saved == nil) and (defaultOpen and true or false) or (saved and true or false)
        if not self._collapsibleStartY then self._collapsibleStartY = self.y end
        local entry = PageBuilderStages.CreateAccordionFrames(self, title, height, open)
        local outer, header, body = entry.outer, entry.header, entry.body
        entry.open = open
        entry.builder = self
        entry.pageKey = tostring(ctx.key or "")
        entry.sectionId = sectionId
        entry.contentHeight = height or 120
        entry.stateKey = stateKey
        entry.defaultOpen = defaultOpen == true
        entry.openHighlightEnabled = true
        entry.guidedOrder = NextGuidedTourOrder(ctx)
        entry.ancestorEntry = self.ancestorEntry
        RefreshCollapseHintSuppression(entry)
        local function RefreshHeaderLayout()
            -- The header spans the declared outer width minus the scroll inset.
            -- Once visible, use the resolved width for font fitting and badges.
            local width = not ctx._msuf2Building and header:GetWidth()
            PageBuilderStages.RefreshCollapsibleHeaderLayout(entry, header, entry.hint, entry.label, entry.arrow,
                width or (self.width - ACCORDION_HEADER_RIGHT_INSET))
        end
        entry._msuf2RefreshLayout = RefreshHeaderLayout
        outer._msuf2CollapsibleEntry = entry
        body._msuf2CollapsibleEntry = entry
        body._msuf2SectionId = sectionId
        body._msuf2PageKey = tostring(ctx.key or "")
        if ctx.entry then
            outer._msuf2PageEntry = ctx.entry
            header._msuf2PageEntry = ctx.entry
            body._msuf2PageEntry = ctx.entry
            ctx.entry.sections = ctx.entry.sections or {}
            ctx.entry.sections[sectionId] = body
        end
        self.collapsibles[#self.collapsibles + 1] = entry
        local RefreshHeaderTone = PageBuilderStages.InstallHeaderTone(entry)
        entry.kind = "collapsible"
        PageBuilderStages.WireAccordionHeader(entry, ctx, title, collapseHintClickState, RefreshHeaderLayout, RefreshHeaderTone)
        self.y = self.y - PageBuilderStages.AccordionHeight(entry) - ACCORDION_FLOW_GAP
        RefreshHeaderLayout()
        RefreshHeaderTone(false)
        self.layoutEntries[#self.layoutEntries + 1] = entry
        self:RequestRelayoutCollapsibles()
        local focusReq = MenuFocusRequestMatches(ctx.key, sectionId)
        if focusReq then
            ExportPublic("MSUF_EM2_MenuFocusSection", body)
            if W.FocusCollapsibleSection(body, {
                flash = true,
                persist = focusReq.persistSection == true,
            }) then ConsumeMenuFocusRequest(focusReq) end
        end
        return body
    end
end
--- Lazy accordion content. b:LazyCollapsibleSection builds a closed section's
--- content when it first opens instead of during the page build. Open sections
--- build at once unless opts.deferOpen spreads them over the page's visible
--- frames. Hidden (search index) builds and opts.eager build at once, exactly
--- like a CollapsibleSection followed by its content. A closed section arms its
--- chained state refresher, a body OnShow hook and entry._msuf2EnsureContent
--- (W.EnsureSectionContent). A trigger under the configuration combat lock
--- builds nothing and stays armed for the next show or refresh.
local NO_LAZY_OPTS = {}
local LazySection = {}
--- The owning builder's panel (a facade tab or hand panel) is not selected.
function LazySection.ParentHidden(entry)
    local parent = entry.builder and entry.builder.parent
    return parent ~= nil and parent.IsShown ~= nil and not parent:IsShown()
end
function LazySection.Wanted(lazy)
    local entry = lazy.entry
    return entry.open and not (lazy.deferWhileHidden and LazySection.ParentHidden(entry)) and true or false
end
function LazySection.RunContent(lazy)
    lazy.build(lazy.body, lazy.entry)
    if lazy.onBuilt then lazy.onBuilt(lazy.body) end
end
-- MSUF.RunEach's one item: ok only once the content returned.
local ONE = { true }
local function ContentTurn(_, _, lazy)
    LazySection.RunContent(lazy)
    lazy.ok = true
end
--- Builders inside the new content queued their relayout while it was built.
--- Settle them first, so the owner lays out once with their final heights.
function LazySection.SettleNested(ctx, owner)
    local builders = ctx._msuf2PageBuilders
    if not builders then return end
    for i = 1, #builders do
        local nested = builders[i]
        if nested ~= owner and nested._msuf2RelayoutPending then nested:RelayoutCollapsibles() end
    end
end
--- Hands the section back the refresher it had before the lazy one wrapped it.
function LazySection.Disarm(lazy)
    local entry = lazy.entry
    if entry._msuf2RefreshState ~= lazy.refresh then return end
    entry._msuf2RefreshState = lazy.previous
    if lazy.tracked then entry._msuf2TrackedRefreshState = lazy.previous end
end
--- Builds the content once; true when it is built. A replaced page entry, a
--- build already running and the combat lock build nothing.
function LazySection.Build(lazy)
    if lazy.built then return lazy.ok end
    if lazy.building then return false end
    local combatLocked = M.IsConfigCombatLocked
    if combatLocked and combatLocked() then return false end
    local ctx = lazy.ctx
    local page = ctx.entry
    if page and M.cache and M.cache[ctx.key] ~= page then return false end
    lazy.building = true
    local wasBuilding, pageBuilding = ctx._msuf2Building, page and page._msuf2Building
    local wasIncomplete = page and page._msuf2BuildIncomplete
    -- An enclosing build runs the refreshers, the gates and the relayout itself.
    local enclosed = wasBuilding or pageBuilding
    ctx._msuf2Building = true
    if page then page._msuf2Building, page._msuf2BuildIncomplete = true, true end
    local refreshers = ctx.refreshers or (page and page.refreshers)
    local first = refreshers and #refreshers or 0
    -- The content builds in a turn of its own: a raise goes to the error
    -- handler with its own file:line and leaves no building state behind. The
    -- page stays incomplete, so its next selection rebuilds it, as after a
    -- raise in the page build itself.
    lazy.ok = false
    MSUF.RunEach(ONE, ContentTurn, lazy)
    local ok = lazy.ok
    local owner = lazy.entry.builder
    if not enclosed then LazySection.SettleNested(ctx, owner) end
    if not ok then wasIncomplete = true end
    ctx._msuf2Building = wasBuilding
    if page then page._msuf2Building, page._msuf2BuildIncomplete = pageBuilding, wasIncomplete end
    lazy.building, lazy.built, lazy.ok = false, true, ok and true or false
    LazySection.Disarm(lazy)
    if enclosed then return lazy.ok end
    if refreshers then
        for i = first + 1, #refreshers do
            local refresh = refreshers[i]
            if refresh then refresh() end
        end
    end
    local gate, gates = page and page._msuf2FrameGate, M.ControlGates
    if gate and gates and gates.ApplySections then gates.ApplySections(ctx, gate.key, gate.enabled, gate.opts) end
    if owner and owner.RelayoutCollapsibles then owner:RelayoutCollapsibles() end
    return lazy.ok
end
-- Builds one queued open body per visible frame. The frame is a child of the
-- page wrapper, so a hidden page pauses the queue; it hides itself when empty.
function LazySection.NextFrame(frame)
    if M.IsConfigCombatLocked and M.IsConfigCombatLocked() then frame:Hide() return end
    local pending = frame.pending
    while #pending > 0 do
        local lazy = table.remove(pending, 1)
        lazy.queued = nil
        if not lazy.built and LazySection.Wanted(lazy) then
            LazySection.Build(lazy)
            break
        end
    end
    if #pending == 0 then
        local afterLayout = frame.afterLayout
        frame:Hide()
        if afterLayout then afterLayout() end
    end
end
-- Click handlers run before the OnUpdate pass: the game frame that showed the
-- queue (the click that built or showed the page) builds nothing. Only the
-- script waits; Ensure calls NextFrame directly and must never skip.
function LazySection.OnUpdate(frame)
    if frame.shownAt == GetTime() then return end
    LazySection.NextFrame(frame)
end
function LazySection.Request(lazy)
    if lazy.built or not LazySection.Wanted(lazy) then return end
    if not lazy.deferOpen then return LazySection.Build(lazy) end
    local ctx = lazy.ctx
    local frame = ctx._msuf2OpenSectionFrame
    if not frame then
        frame = CreateFrame("Frame", nil, ctx.wrapper)
        -- Created shown: hidden first, so the Show below fires OnShow on a visible page.
        frame:Hide()
        frame.pending = {}
        frame:SetScript("OnUpdate", LazySection.OnUpdate)
        frame:SetScript("OnShow", function(self) self.shownAt = GetTime() end)
        frame:SetScript("OnHide", function(self) self.afterLayout = nil end)
        ctx._msuf2OpenSectionFrame = frame
    end
    if not lazy.queued then
        lazy.queued = true
        frame.pending[#frame.pending + 1] = lazy
    end
    frame:Show()
end
--- An explicit request (exact search, a page resolver) scrolls right after it:
--- the open bodies still queued on the shown page build first, in order, so
--- nothing above the target grows later.
function LazySection.Ensure(lazy)
    local frame = lazy.ctx._msuf2OpenSectionFrame
    while frame and frame:IsVisible() do LazySection.NextFrame(frame) end
    return LazySection.Build(lazy)
end
function LazySection.Arm(ctx, body, entry, build, opts)
    local previous = entry._msuf2RefreshState
    local lazy = {
        ctx = ctx, body = body, entry = entry, build = build, onBuilt = opts.onBuilt,
        deferWhileHidden = opts.deferWhileHidden, deferOpen = opts.deferOpen and entry.open, previous = previous,
        tracked = previous ~= nil and entry._msuf2TrackedRefreshState == previous,
    }
    lazy.refresh = function(state)
        LazySection.Request(lazy)
        if previous then return previous(state) end
    end
    entry._msuf2RefreshState = lazy.refresh
    if lazy.tracked then entry._msuf2TrackedRefreshState = lazy.refresh end
    entry._msuf2EnsureContent = function() return LazySection.Ensure(lazy) end
    if body.HookScript then
        body:HookScript("OnShow", function() LazySection.Request(lazy) end)
    end
    if lazy.deferOpen then LazySection.Request(lazy) end
end
--- Builds a lazy section's content now (exact search, page resolvers). Takes
--- the body (or outer) or its collapsible entry. True when the content exists:
--- built now, built before, or never lazy.
function W.EnsureSectionContent(section)
    if section == nil then return false end
    local entry = section._msuf2CollapsibleEntry or section
    local ensure = entry._msuf2EnsureContent
    if ensure then return ensure() end
    return true
end
--- The lazy accordion builder; installed once per build.
---   body = b:LazyCollapsibleSection(id, title, height, defaultOpen, build, opts)
---   build(body, entry)       the content; ends with FinishSection as usual
---   opts.shell(body, entry)  runs now: everything a closed header shows
---   opts.eager               true, or fn(ctx) returning true: build now
---   opts.deferOpen           spread initially open bodies across visible frames
---   opts.deferWhileHidden    open, but the owning builder's panel is hidden:
---                            build on its first show
---   opts.onBuilt(body)       post-processing that needs the content widgets
function PageBuilderStages.InstallLazySection(b, ctx)
    function b:LazyCollapsibleSection(id, title, height, defaultOpen, build, opts)
        opts = opts or NO_LAZY_OPTS
        local page = ctx.entry
        local before = page and page._msuf2GuidedTourOrder or 0
        -- Through self: builder facades route the shell to their tab builder,
        -- and lazy proxies hand back the body they are filling right now.
        local body = self:CollapsibleSection(id, title, height, defaultOpen)
        local entry = body and body._msuf2CollapsibleEntry
        if opts.shell then opts.shell(body, entry) end
        local eager = opts.eager
        if eager and eager ~= true then eager = eager(ctx) end
        -- A body this call did not create belongs to a build already running.
        local created = entry and (entry.guidedOrder == nil or entry.guidedOrder > before)
        if eager or not created or ctx.hiddenBuild or (page and page.hiddenBuild)
            or (entry.open and not opts.deferOpen and not (opts.deferWhileHidden and LazySection.ParentHidden(entry)))
        then
            build(body, entry)
            if opts.onBuilt then opts.onBuilt(body) end
        else
            LazySection.Arm(ctx, body, entry, build, opts)
        end
        return body
    end
end
--- Headers, spacers, auto-height and declarative cards; installed once per build.
function PageBuilderStages.InstallSectionMethods(b, ctx, UpdateContentHeight)
    function b:Header(title, subtitle, height)
        local section = T.Panel(self.parent, nil, T.colors.panel2, T.colors.border)
        if ctx and ctx.entry then section._msuf2PageEntry = ctx.entry end
        SetSearchTitle(section, title)
        RegisterSearchObject(section, title, "section")
        section:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, self.y)
        section:SetSize(self.width, height or 78)
        local fs = T.Font(section, "GameFontNormalLarge", title or "", T.colors.text, "heading")
        SetSearchText(fs, title)
        fs:SetPoint("TOPLEFT", 16, -12)
        section.title = fs
        if subtitle and subtitle ~= "" then
            local sub = W.Description(section, subtitle, 16, -38, self.width - 32, title)
            sub:ClearAllPoints()
            sub:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -8)
            section.subtitle = sub
        end
        self.y = self.y - (height or 78) - SECTION_FLOW_GAP
        UpdateContentHeight(math.abs(self.y) + 28)
        AddSectionLayoutEntry(self, section, height or 78)
        return section
    end
    --- Auto-height: derives a section's height from its content cursor instead of a
    --- hand-declared constant. Call after the section content is built. Works for
    --- plain b:Section frames and collapsible bodies. Only acts when the content
    --- actually advanced the cursor (W.Toggle/W.Slider/W.NextRow flow); sections
    --- placed purely with explicit y offsets keep their declared height.
    function b:FinishSection(section, bottomPad)
        if not section then return nil end
        local cursor = tonumber(section._msuf2CursorY)
        if not cursor or cursor >= -38 then return nil end
        local height = math.max(48, -cursor + (tonumber(bottomPad) or 14))
        local entry = section._msuf2CollapsibleEntry
        if entry then
            entry.contentHeight = height
            if entry.body and entry.body.SetHeight then entry.body:SetHeight(height) end
            if entry.outer and entry.outer.SetHeight then
                entry.outer:SetHeight(PageBuilderStages.AccordionHeight(entry))
            end
            local owner = entry.builder or self
            if owner.RequestRelayoutCollapsibles then
                owner:RequestRelayoutCollapsibles()
            elseif owner.RelayoutCollapsibles then
                owner:RelayoutCollapsibles()
            end
            return height
        end
        local old = (section.GetHeight and section:GetHeight()) or 0
        if section.SetHeight then section:SetHeight(height) end
        if self._collapsibleStartY then
            for i = #self.layoutEntries, 1, -1 do
                local layoutEntry = self.layoutEntries[i]
                if layoutEntry.kind == "section" and layoutEntry.frame == section then
                    layoutEntry.height = height
                    break
                end
            end
            self:RequestRelayoutCollapsibles()
        else
            self.y = self.y - (height - old)
            if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(self.y) + 28) end
        end
        return height
    end
end
function W.PageBuilder(ctx, opts)
    opts = type(opts) == "table" and opts or {}
    local contentX = tonumber(opts.contentX) or tonumber(ctx and ctx._msuf2ContentX) or 12
    local topInset = tonumber(opts.topInset) or tonumber(ctx and ctx._msuf2TopInset) or 0
    local function UpdateContentHeight(height, layoutOpts)
        if type(opts.onContentHeight) == "function" then
            opts.onContentHeight(height, layoutOpts)
        elseif ctx.SetContentHeight then
            ctx:SetContentHeight(height, layoutOpts)
        end
    end
    local b = {
        ctx = ctx,
        parent = opts.parent or ctx.wrapper,
        x = contentX,
        y = -12 - topInset,
        width = tonumber(opts.width) or ctx.width or 720,
        ancestorEntry = opts.ancestorEntry,
        collapsibles = {},
        layoutEntries = {},
    }
    if type(ctx) == "table" then
        if ctx.entry and b.parent and not b.parent._msuf2PageEntry then b.parent._msuf2PageEntry = ctx.entry end
        ctx._msuf2PageBuilders = ctx._msuf2PageBuilders or {}
        ctx._msuf2PageBuilders[#ctx._msuf2PageBuilders + 1] = b
    end
    PageBuilderStages.InstallLayoutMethods(b, ctx, UpdateContentHeight)
    PageBuilderStages.InstallCollapsibleSection(b, ctx)
    PageBuilderStages.InstallLazySection(b, ctx)
    PageBuilderStages.InstallSectionMethods(b, ctx, UpdateContentHeight)
    return b
end

--- Height each auto-flowing widget kind consumes inside a settings row, matching the
--- NextRow() advances in the individual W.* constructors.
local CARD_ROW_HEIGHT = {
    toggle = 30, switch = 30, button = 30,
    slider = 48, dropdown = 48, segment = 48, textinput = 50,
    color = 34, text = 24, divider = 14, spacer = 0,
}

--- Resolve a per-row value that may be a literal or a function (values lists are often
--- runtime-built, e.g. SharedMedia font lists).
local function CardResolve(v)
    if type(v) == "function" then return v() end
    return v
end

--- Keep field labels aligned to the same reading edge across every control kind.
local CARD_MOVE_JUSTIFY = { slider = "LEFT", dropdown = "LEFT", segment = "LEFT", textinput = "LEFT" }

local function PlaceToggleCaption(widget, width)
    local gear = widget._msuf2OutlineGear
    widget._msuf2Label:SetWidth(max(20, width - (gear and 62 or 36)))
    if gear then
        gear:ClearAllPoints()
        gear:SetPoint("RIGHT", widget, "LEFT", width - 4, 0)
    end
end

--- Create + bind one control row, placing it at (x, y) inside the card via the SAME
--- MoveWidget call the hand-written pages use. Returns the widget, or nil for
--- non-interactive rows (text/divider/spacer handled by the caller).
local function BuildCardControl(ctx, card, row, set, x, y, width)
    local kind = row.kind or row.type
    local widget
    -- An anonymous row can share its setter with another view. Anchor the
    -- follow-up menu to the actual widget that initiated this change.
    if row.chooseRendering then
        local apply = set
        set = function(value) return apply(value, widget) end
    end
    if kind == "toggle" then
        -- ToggleAt measures its label separately from the 28 px box and 8 px gap.
        if row.textSwitch then
            widget = W.SwitchAt(card, CardResolve(row.label), x, y, max(20, width - 48))
        else
            widget = W.ToggleAt(card, CardResolve(row.label), x, y, max(20, width - 36))
        end
        M.BindBoolWidget(ctx, widget, row.get, set, row)
        if widget._msuf2OutlineGear then PlaceToggleCaption(widget, width) end
        return widget
    elseif kind == "color" then
        widget = W.Color(card, CardResolve(row.label))
        W.MoveWidget(widget, card, x, y)
        M.BindColor(ctx, widget, row.get, set, row)
        return widget
    elseif kind == "slider" then
        widget = W.Slider(card, CardResolve(row.label), row.min or 0, row.max or 100, row.step or 1, row.width or width)
        if row.format and widget.SetValueFormatter then widget:SetValueFormatter(row.format) end
        widget._msuf2StepBase = row.stepBase
        if row.valueBoxWidth and widget.SetValueBoxWidth then widget:SetValueBoxWidth(row.valueBoxWidth) end
        local metadata = {}
        for key, value in pairs(row) do metadata[key] = value end
        metadata.step = row.step or 1
        metadata.roundStep = row.roundStep ~= false
        M.BindNumberWidget(ctx, widget, row.get, set, row.default, metadata)
    elseif kind == "segment" then
        widget = W.Segment(card, CardResolve(row.label), CardResolve(row.values), row.width or width)
        M.BindSegment(ctx, widget, row.get, set, row)
    elseif kind == "dropdown" then
        widget = W.Dropdown(card, CardResolve(row.label), CardResolve(row.values), row.width or width)
        M.BindDropdownWidget(ctx, widget, row.get, set, row)
    else
        return nil
    end
    W.MoveWidget(widget, card, x, y, row.width or width, CARD_MOVE_JUSTIFY[kind])
    return widget
end

local SETTINGS_CAPTION_INSET = { toggle = 40, slider = 4, dropdown = 4, segment = 4, color = 32 }
local function SettingsCaptionFits(parent, row, kind, width)
    local inset = SETTINGS_CAPTION_INSET[kind]
    if not inset or not row.label then return true end
    local probe = parent._msuf2SettingsCaptionProbe
    if not probe then
        probe = T.Font(parent, "GameFontHighlightSmall", "", T.colors.text, "control")
        probe:Hide()
        parent._msuf2SettingsCaptionProbe = probe
    end
    T.SetTranslatedText(probe, Tr(CardResolve(row.label) or ""))
    local measure = probe.GetUnboundedStringWidth or probe.GetStringWidth
    if measure(probe) + inset > width then return false end
    if kind == "dropdown" and type(row.values) == "table" then
        for _, choice in ipairs(row.values) do
            local text = type(choice) == "table" and choice.text or choice
            if type(text) == "string" then
                T.SetTranslatedText(probe, Tr(text))
                if measure(probe) + 48 > width then return false end
            end
        end
    end
    return true
end

-- Keep the measured title offset for page resizes. A new field layout starts at the default offset.
function W.PlaceSettingsField(widget, parent, x, y, width, titleOffset)
    widget._msuf2SettingsTitleOffset = titleOffset
    return W.MoveWidget(widget, parent, x, y, width, CARD_MOVE_JUSTIFY[widget._msuf2ControlKind])
end

local function FitWrappedSettingCaption(widget, kind, parent, x, y, cellH)
    local label = kind == "toggle" and widget._msuf2Label or CARD_MOVE_JUSTIFY[kind] and widget._msuf2Title
    if not label then return cellH end
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    if measure(label) <= label:GetWidth() + 1 then return cellH end
    label:SetWordWrap(true)
    local height = math.ceil(label:GetStringHeight())
    if kind == "toggle" then
        if height + 6 <= cellH then return cellH end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", widget, "TOPRIGHT", 8, -3)
        widget._msuf2ToggleCaptionHeight = height + 6
        if widget._msuf2UpdateToggleProxyBounds then widget:_msuf2UpdateToggleProxyBounds() end
        return height + 6
    end
    local baseOffset = (kind == "dropdown" and W.DROPDOWN_FIELD_OFFSET) or (kind == "textinput" and W.TEXT_INPUT_OFFSET) or 24
    local titleOffset = math.max(baseOffset, height + 6)
    if titleOffset > baseOffset then
        W.PlaceSettingsField(widget, parent, x, y, nil, titleOffset)
    end
    return cellH + titleOffset - baseOffset
end

-- Only a single unpinned cell can be resized without laying out neighbours.
local DEFAULT_ROW_GAP = 6
local function ResizeSettingCell(widget, parent, x, y, width, baseHeight)
    local kind = widget._msuf2ControlKind
    if kind == "toggle" then
        local label = widget._msuf2Label
        if widget._msuf2ToggleCaptionHeight then
            widget._msuf2ToggleCaptionHeight = nil
            label:ClearAllPoints()
            label:SetPoint("LEFT", widget, "RIGHT", 8, 0)
        end
        PlaceToggleCaption(widget, width)
    else
        W.PlaceSettingsField(widget, parent, x, y, width)
    end
    local height = FitWrappedSettingCaption(widget, kind, parent, x, y, baseHeight)
    if kind == "toggle" and not widget._msuf2ToggleCaptionHeight and widget._msuf2UpdateToggleProxyBounds then
        widget:_msuf2UpdateToggleProxyBounds()
    end
    return y - height - DEFAULT_ROW_GAP
end

--- Uniform multi-column settings rows inside an EXISTING section or card (the
--- "Zeilen-Grid" building block): fixed cell metrics, cells flow left-to-right
--- then top-to-bottom, optional per-row reset-to-default action. Uses the same
--- row specs, constructors and binders as hand-placed controls, so converted sections
--- keep their control behavior and Search metadata unchanged.
---
--- spec = {
---   x?, y?, width?, columns? (default 2), colGap?, rowGap?,
---   rows = { { <BuildCardControl row fields>, fullWidth?, startsGroup?, reset? } , ... },
--- }
--- A row's `reset` writes its default through the row's own apply path; the
--- glyph next to the control stays dim until hovered.
--- Returns { controls = <id -> widget>, list = { widgets... },
---           resets = { buttons... }, bottomY = <next free y> }.
function W.SettingsRows(ctx, parent, spec)
    if not (parent and type(spec) == "table") then return nil end
    local rows = spec.rows or {}
    local width = spec.width or ((parent._msuf2Width or 400) - 32)
    local columns = max(1, spec.columns or 2)
    local colGap = spec.colGap or 18
    local rowGap = spec.rowGap or DEFAULT_ROW_GAP
    local x0 = spec.x or 16
    local colW = floor((width - colGap * (columns - 1)) / columns)
    local y = spec.y or -34
    local controls, list, resets = {}, {}, {}
    local baseHeight
    local col, rowH = 0, 0
    for i = 1, #rows do
        local row = rows[i]
        local kind = row.kind or row.type
        local cellH = row.height or CARD_ROW_HEIGHT[kind] or 30
        local hasReset = type(row.reset) == "function"
        local resetWidth = hasReset and 22 or 0
        local fullWidth = row.fullWidth or (columns > 1 and not row.width
            and not SettingsCaptionFits(parent, row, kind, colW - resetWidth))
        if col > 0 and (fullWidth or row.startsGroup) then
            y = y - rowH - rowGap
            col, rowH = 0, 0
        end
        if i > 1 and row.startsGroup then y = y - 4 end
        local cellW = fullWidth and width or colW
        local x = x0 + col * (colW + colGap)
        local set = row.write and M.ControlSchema.Setter(row) or row.set
        local widget = BuildCardControl(ctx, parent, row, set, x, y, cellW - resetWidth)
        if widget then
            if #rows == 1 and columns == 1 and rowGap == DEFAULT_ROW_GAP and not row.width and not hasReset
                and (kind == "toggle" or CARD_MOVE_JUSTIFY[kind]) then baseHeight = cellH end
            cellH = FitWrappedSettingCaption(widget, kind, parent, x, y, cellH)
            M.ControlSchema.Custom(widget, { id = row.controlId or row.id, kind = kind,
                scope = ctx.key, applyDomain = "settingsRows", meta = row, setting = row.setting,
                settingPath = row.settingKey, get = row.get, set = set, write = row.write,
                customSetReason = row.customSetReason or "Uses the selected aura lane model's compatibility and layout writer." })
            if row.id then controls[row.id] = widget end
            list[#list + 1] = widget
            if hasReset then
                local resetBtn = PixelLayoutRegion(CreateFrame("Button", nil, parent))
                resetBtn:SetSize(18, 18)
                resetBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", x + cellW - 17, y - (kind == "slider" and 20 or 4))
                local glyph = resetBtn:CreateTexture(nil, "ARTWORK")
                glyph:SetTexture(T.media.historyUndo)
                glyph:SetSize(14, 14)
                glyph:SetPoint("CENTER", resetBtn, "CENTER", 0, 0)
                resetBtn:SetAlpha(0.35)
                resetBtn:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
                resetBtn:SetScript("OnLeave", function(self) self:SetAlpha(0.35) end)
                -- Like every menu edit: refused in combat, one undo step.
                resetBtn:SetScript("OnClick", function()
                    if M.BlockCombatAction and M.BlockCombatAction() then return end
                    local label = CardResolve(row.label) or "Setting"
                    M.RunWithHistory(M.TranslatedHistoryLabel(M.Format("Reset %s", Tr(label))),
                        "settings-row:reset:" .. tostring(row.id or label), function()
                            row.reset()
                            return true
                        end)
                    if M.RequestRefresh then M.RequestRefresh(ctx, "settings-row-reset") end
                end)
                if M.AddTooltip then
                    M.AddTooltip(resetBtn, Tr(CardResolve(row.label) or "Setting"), Tr("Reset this value to its default."), { hook = true })
                end
                resets[#resets + 1] = resetBtn
            end
        end
        rowH = max(rowH, cellH)
        col = col + (fullWidth and columns or 1)
        if col >= columns then
            col = 0
            y = y - rowH - rowGap
            rowH = 0
        end
    end
    if col > 0 then y = y - rowH - rowGap end
    return { controls = controls, list = list, resets = resets, bottomY = y,
        baseHeight = baseHeight, resizeCell = baseHeight and ResizeSettingCell }
end
