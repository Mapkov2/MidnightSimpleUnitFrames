--- Menu2 navigation rail builder.
---
--- Builds the left rail's collapsible page groups, and fills the undo/redo strip that the window chrome places under the page area. Page
--- routing remains owned by `MSUF_Menu2_Window.lua`; this module only creates
--- and reflows navigation widgets against the existing Menu2 theme and state APIs.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_NavRail.lua")
local C_Timer = M.MenuTimer or C_Timer
local T = M.Theme
local NAV = M.navItems or {}
local floor = math.floor
local max = math.max
local abs = math.abs
local NAV_W = 200
local navW = NAV_W
-- The folded rail (M.FitNavRail picks its width): icon-only page buttons, group titles drawn as rules.
local NAV_MINI_BUTTON_W, NAV_MINI_RULE_W = 32, 28
local function NavMini()
    local nav = M.nav
    return nav ~= nil and nav._msuf2NavMini == true
end
local NAV_BUTTON_H = 24
local NAV_BUTTON_STEP = 28
local NAV_ITEM_X = 8
local NAV_ITEM_RIGHT_PAD = 8
-- Group headings already provide hierarchy; peer destinations share one column.
local NAV_ITEM_INDENT = 0
local NAV_SCROLL_GUTTER = 8
local NAV_PILL_REFERENCE_LABEL = "Status & Indicators"
local NAV_PILL_MIN_W = 152
local NAV_PILL_MAX_W = 164
local NAV_TEXT_BUMP = 3
--- Rail font string styled with the shared navigation text bump.
local function NavFont(parent, template, text, color)
    local fs = T.Font(parent, template, text, color)
    T.StyleFontString(fs, color, NAV_TEXT_BUMP)
    return fs
end
local function IsAdvancedNavHidden()
    local g = M.GetGeneralDB and M.GetGeneralDB()
    if type(g) ~= "table" then return true end
    return g.hideAdvancedMenu ~= false
end
-- On unless turned off: Defaults_Shell seeds showNavigationIcons = true.
local function NavIconsEnabled()
    local g = M.GetGeneralDB and M.GetGeneralDB()
    return type(g) ~= "table" or g.showNavigationIcons ~= false
end
local function NavItemWidth(indent)
    return NAV_W - NAV_ITEM_X - NAV_ITEM_RIGHT_PAD - (tonumber(indent) or 0)
end
local function NavPillVisualWidth(parent)
    if M._navPillVisualWidth then return M._navPillVisualWidth end
    local width = 124
    if parent and parent.CreateFontString then
        local probe = parent._msuf2NavPillWidthProbe
        if not probe then
            probe = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), true)
            probe:Hide()
            parent._msuf2NavPillWidthProbe = probe
        end
        T.StyleFontString(probe, T.colors.text, 0, "navigation")
        probe:SetText(M.Tr(NAV_PILL_REFERENCE_LABEL))
        local textWidth = probe.GetStringWidth and probe:GetStringWidth()
        if textWidth and textWidth > 0 then width = floor(textWidth + 24 + 0.5) end
    end
    width = max(NAV_PILL_MIN_W, width)
    if width > NAV_PILL_MAX_W then width = NAV_PILL_MAX_W end
    M._navPillVisualWidth = width
    return width
end
local function ResolveNavClickTarget(key)
    local fn = M.ResolvePrimaryNavClickTarget
    if type(fn) == "function" then
        local target = fn(key)
        if type(target) == "string" and target ~= "" then return target end
    end
    return key
end
local function CurrentNavItems()
    return type(M.navItems) == "table" and M.navItems or NAV or {}
end
local function ReflowNavRail(animate)
    local nav = M.nav
    if nav and type(nav._msuf2NavReflow) == "function" then
        nav:_msuf2NavReflow(animate)
        return true
    end
    local frame = M.frame
    nav = frame and (frame.nav or frame._msufNavRail or frame._msufNavStack)
    if nav and type(nav._msuf2NavReflow) == "function" then
        nav:_msuf2NavReflow(animate)
        return true
    end
    return false
end
-- Group titles fold the pages below them. The state rides the persisted
-- navHeaderState table (MSUF_Menu2_State.lua) under the group id; unset is open.
function M.SetNavGroupOpen(id, open)
    if id == nil or id == "" then return false end
    M.EnsurePersistentMenuState()
    M.navHeaderState = type(M.navHeaderState) == "table" and M.navHeaderState or {}
    if open == nil then open = M.navHeaderState[id] == false end
    M.navHeaderState[id] = open and true or false
    ReflowNavRail(true)
    return true, M.navHeaderState[id]
end
local function NavTooltipTitle(btn) return btn._msuf2RawLabel end
local function NavTooltipBody(btn)
    if btn._msuf2NavOff then return btn._msuf2NavOffReason or "Unavailable" end
end
local function NavTooltipEnabled(btn)
    local label = btn._msuf2Label
    return NavMini() or btn._msuf2NavOff == true or (label and label.IsTruncated and label:IsTruncated())
end
local function NavMotionHidden(row)
    if row._msuf2NavTitleText then
        T.StyleFontString(row._msuf2NavTitleText, T.colors.navHeaderText or T.colors.muted, NAV_TEXT_BUMP)
    end
end
local function AttachNavMotion(row)
    M.Widgets.AttachButtonMotion(row)
    row:HookScript("OnHide", NavMotionHidden)
end
local function PaintNavFold(driver)
    local list = driver:GetParent()
    for i = 1, #driver.rows do
        local item = driver.rows[i]
        local frame, y, opacity = item.button or item.frame, item.foldY, item.foldOpacity
        if opacity.value > 0 or opacity.target > 0 then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", list, "TOPLEFT", item.foldX, y.value)
            frame:SetAlpha((frame._msuf2NavOff and 0.4 or 1) * max(0, math.min(1, opacity.value)))
            M.Widgets.ShiftSelectionMotion(frame, y.value - item.displayY)
            M.Widgets.UpdateSelectionAlpha(frame)
            if not frame:IsShown() then frame:Show() end
        elseif frame:IsShown() then
            frame:Hide()
        end
        frame:EnableMouse(opacity.target > 0 and not (item.kind == "title" and NavMini()))
        item.displayY = y.value
    end
    list:SetHeight(driver.height.value)
    if not driver:GetScript("OnUpdate") then
        list._msuf2NavFolding = nil
        local scroll = list:GetParent()
        if scroll._msuf2RefreshScrollBar then scroll:_msuf2RefreshScrollBar() end
    end
end
local function CaptureNavFold(list, rows)
    local driver = list._msuf2NavFoldMotion
    if not driver then
        driver = M.Widgets.CreateLayoutMotion(list, PaintNavFold)
        driver.rows = rows
        driver.height = { value = list:GetHeight(), velocity = 0, target = list:GetHeight() }
        driver.channels[1] = driver.height
        for i = 1, #rows do
            local item = rows[i]
            item.foldY = { value = 0, velocity = 0, target = 0 }
            item.foldOpacity = { value = 0, velocity = 0, target = 0 }
            driver.channels[#driver.channels + 1] = item.foldY
            driver.channels[#driver.channels + 1] = item.foldOpacity
        end
        list._msuf2NavFoldMotion = driver
    end
    local running = driver:GetScript("OnUpdate") ~= nil
    for i = 1, #rows do
        local item, frame = rows[i], rows[i].button or rows[i].frame
        local _, _, _, x, y = frame:GetPoint(1)
        item.foldX, item.displayY = x or NAV_ITEM_X, y or -4
        if not running then
            item.foldY.value, item.foldY.velocity = item.displayY, 0
            item.foldOpacity.value, item.foldOpacity.velocity = frame:IsShown() and 1 or 0, 0
        end
    end
    if not running then driver.height.value, driver.height.velocity = list:GetHeight(), 0 end
    list._msuf2NavFolding, list._msuf2NavFoldPreparing = true, true
    return driver
end
local function RetargetNavFold(driver)
    local list, edge = driver:GetParent(), -4
    for i = 1, #driver.rows do
        local item, frame = driver.rows[i], driver.rows[i].button or driver.rows[i].frame
        local shown = frame:IsShown()
        local _, _, _, x, y = frame:GetPoint(1)
        if shown then
            item.foldX = x
            if item.kind == "title" or item.kind == "header" then edge = y - frame:GetHeight() end
        end
        if shown and item.foldOpacity.value == 0 then
            item.foldY.value, item.displayY = edge, edge
        end
        item.foldY.target, item.foldOpacity.target = shown and y or edge, shown and 1 or 0
    end
    driver.height.target = list:GetHeight()
    list._msuf2NavFoldPreparing = nil
    M.Widgets.PlayLayoutMotion(driver)
    PaintNavFold(driver)
end
local function FinalizeNavMotion(parent, list, rows)
    if not M.RefreshNavAvailability() then parent:_msuf2NavReflow() end
    M.Widgets.AttachSelectionMotion(list, M.navButtons, true)
    local reflow = parent._msuf2NavReflow
    parent._msuf2NavReflow = function(self, animate)
        if animate and self:IsVisible() and not T.ReducedMotionEnabled() then
            local driver = CaptureNavFold(list, rows)
            reflow(self)
            RetargetNavFold(driver)
        else
            if list._msuf2NavFoldMotion then list._msuf2NavFoldMotion:Stop() end
            reflow(self)
            for i = 1, #rows do
                local item, frame = rows[i], rows[i].button or rows[i].frame
                frame:SetAlpha(frame._msuf2NavOff and 0.4 or 1)
                frame:EnableMouse(frame:IsShown() and not (item.kind == "title" and NavMini()))
            end
            M.Widgets.RefreshSelectionMotion(list, true)
        end
    end
end
local NAV_ITEM_BUTTON = { nav = "item", deferVisual = true, noSearch = true }
-- A name wider than its row (a long translation) takes the row's right padding too, and past that
-- the supporting text size, instead of ending in "...". Runs again on show: a cold font measures 0.
local function FitNavLabel(btn)
    -- The folded rail hides labels; its 32-unit buttons would shrink every font for good.
    if btn._msuf2NavOff or NavMini() then return end
    local label = btn._msuf2Label
    local _, _, _, left = label:GetPoint(1)
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    local over = measure(label) - (btn:GetWidth() - (left or 0) - 8)
    if over <= 0 then return end
    if over <= 8 then label:SetPoint("RIGHT", btn, "RIGHT", 0, 0)
    else T.ApplyMenuFont(label, 0, "supporting") end
end
local function CreateNavButton(parent, key, label, indent, availability, icons)
    local btn = T.Button(parent, label, NavItemWidth(indent), NAV_BUTTON_H, NAV_ITEM_BUTTON)
    if btn._msuf2Label and btn._msuf2Label.SetFontObject and GameFontHighlight then
        btn._msuf2Label:SetFontObject(GameFontHighlight)
    end
    T.StyleFontString(btn._msuf2Label, T.colors.text, 0, "navigation")
    btn:SetScript("OnClick", function()
        local previousKey = M.activeKey
        local opened
        if key == "uf_player" then
            opened = M.EditorPilot.Open()
        else
            opened = M.EditorPilot.Navigate(key) or M.SelectPage(ResolveNavClickTarget(key))
        end
        if opened and M.activeKey ~= previousKey then
            M.Widgets.PlayMenuClickSound()
        end
    end)
    if M.RegisterMenuChromeControl then
        M.RegisterMenuChromeControl(btn, "navigation." .. tostring(key), label, "navigation",
            { navigationKey = ResolveNavClickTarget(key), help = "Opens this MSUF options page." })
    end
    btn._msuf2SkipHistoryCheckpoint = true
    btn._msuf2NavIndent = indent or 0
    btn._msuf2NavPillVisualWidth = NavPillVisualWidth(parent)
    btn._msuf2RawLabel = label
    btn._msuf2NavAvailability = availability
    M.AddTooltip(btn, NavTooltipTitle, NavTooltipBody, { hook = true, enabled = NavTooltipEnabled })
    -- Attaching an icon already paints the finished button.
    T.AttachNavIcon(btn, key, (indent or 0) > 0, icons)
    if not btn._msuf2NavIcon then btn:RefreshVisual() end
    FitNavLabel(btn)
    btn:HookScript("OnShow", FitNavLabel)
    AttachNavMotion(btn)
    M.navButtons[key] = btn
    return btn
end
-- Availability answers ok, reason, hide. A dimmed row keeps its reason for a
-- tooltip and shows an "Off" badge, so the state is not carried by alpha alone.
-- A hidden row (its addon is not installed) leaves the rail but stays in
-- M.navButtons, so SelectPage, search and aliases still reach its page.
local function ApplyNavAvailabilityVisual(btn)
    local off = btn._msuf2NavOff == true
    btn:SetAlpha(off and 0.4 or 1)
    M.Widgets.UpdateSelectionAlpha(btn)
    local badge = btn._msuf2NavOffBadge
    if off and not badge then
        badge = T.Font(btn, "GameFontDisableSmall", "", T.colors.dim)
        badge:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
        badge:SetJustifyH("RIGHT")
        btn._msuf2NavOffBadge = badge
    end
    if not badge then return end
    badge:SetText("Off")
    M.Widgets.RaiseSelectionText(btn)
    -- The folded rail has no room for the badge: the dimmed icon and its tooltip carry the state.
    local mini = NavMini()
    badge:SetShown(off and not mini)
    local width = off and badge.GetStringWidth and tonumber(badge:GetStringWidth()) or 0
    if off and width <= 0 then width = 24 end
    local label = btn._msuf2Label
    local _, _, _, left = label:GetPoint(1)
    local badgeInset = floor(width + 0.5) + 12
    -- A long localized name can use the full row while its state stays visible below it.
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    local badgeBelow = off and not mini and measure(label) > btn:GetWidth() - (left or 0) - badgeInset
    local offset = badgeBelow and 10 or 0
    local right = off and not badgeBelow and -badgeInset or -8
    label:SetPoint("LEFT", btn, "LEFT", left, offset)
    label:SetPoint("RIGHT", btn, "RIGHT", right, offset)
    badge:SetPoint("RIGHT", btn, "RIGHT", -8, -offset)
    local height = NAV_BUTTON_H + 2 * offset
    if btn:GetHeight() ~= height then
        btn:SetHeight(height)
        return true
    end
end
function M.RefreshNavAvailability()
    local relayout = false
    for _, btn in pairs(M.navButtons or {}) do
        local available = btn._msuf2NavAvailability
        if type(available) == "function" then
            local ok, reason, hide = available()
            local off = not ok
            hide = off and hide == true
            if (btn._msuf2NavHidden == true) ~= hide then relayout = true end
            btn._msuf2NavOff = off
            btn._msuf2NavOffReason = off and type(reason) == "string" and reason ~= "" and reason or nil
            btn._msuf2NavHidden = hide
            if ApplyNavAvailabilityVisual(btn) then relayout = true end
        end
    end
    if relayout then ReflowNavRail() end
    return relayout
end
function M.RefreshNavIconVisibility()
    local buttons = M.navButtons
    if type(buttons) ~= "table" then return end
    -- The folded rail shows only icons, so it keeps them even when "Show navigation icons" is off.
    local visible = NavIconsEnabled() or NavMini()
    for key, btn in pairs(buttons) do
        if btn and btn._msuf2NavItem then
            T.AttachNavIcon(btn, key, (btn._msuf2NavIndent or 0) > 0, visible)
            if btn._msuf2NavOffBadge then ApplyNavAvailabilityVisual(btn) end
        end
    end
end
local function ApplyNavHeaderVisual(btn, open)
    if not btn then return end
    local arrow = btn._msuf2NavArrow
    if arrow then
        T.ApplyCollapseRotation(arrow, open, not btn:GetParent()._msuf2NavFoldPreparing)
        if arrow.SetVertexColor then
            local c = open and T.colors.navArrowOpen or T.colors.navArrowClosed
            arrow:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
        end
    end
    if btn.RefreshVisual then btn:RefreshVisual() end
end
local function NavTitleHover(row, hover)
    local c = hover and (T.colors.navHeaderHover or T.colors.text) or (T.colors.navHeaderText or T.colors.muted)
    T.StyleFontString(row._msuf2NavTitleText, c, NAV_TEXT_BUMP)
end
local function NavTitleOnEnter(row) NavTitleHover(row, true) end
local function NavTitleOnLeave(row) NavTitleHover(row, false) end
local function NavTitleOnClick(row)
    -- A folded rail shows every page; its group rules fold nothing.
    if NavMini() then return end
    if M.SetNavGroupOpen(row._msuf2NavTitleId, nil) then
        M.Widgets.PlayMenuClickSound()
    end
end
local function NavTitleTooltip(row)
    return M.navHeaderState and M.navHeaderState[row._msuf2NavTitleId] == false and "Expand" or "Collapse"
end
local function NavTitleTooltipEnabled() return not NavMini() end
local function NavMenuTooltip() return NavMini() and "Expand" or "Collapse" end
local function AttachHistoryTooltip(btn, getTitle, getText)
    if not btn then return end
    M.AddTooltip(btn, getTitle, getText, { hook = true, titleAsLine = true, bodyColor = { 0.72, 0.78, 0.92 } })
end
M.AttachHistoryTooltip = AttachHistoryTooltip
-- Changes remain, no step is left to undo and the byte budget dropped one of them: only Undo all brings the opening state
-- back, so the strip says why Undo is off. (An undone change of an earlier session is no such case: Redo takes it back.)
local OLDER_CHANGES = "Older changes can only be undone with Undo all"
-- The history state is read inline at each use: every slider commit refreshes
-- the controls and every hover rebuilds the tooltip.
local function HistoryTooltipText(kind)
    local s = M.GetHistoryState and M.GetHistoryState() or {}
    local label, canUse, details
    if kind == "undo" then label, canUse, details = s.undoAction or s.undoLabel, s.canUndo, s.undoDetails
    else label, canUse, details = s.redoChange or s.redoLabel, s.canRedo, s.redoDetails end
    local undoCount, redoCount = tonumber(s.undoCount) or 0, tonumber(s.redoCount) or 0
    local text
    if canUse and label then
        if details and details ~= "" then label = label .. "\n" .. details end
        text = M.Format("%s\nUndo: %d   Redo: %d", label, undoCount, redoCount)
    elseif kind == "undo" and s.canResetAll and s.stepsDropped then
        return M.Tr(OLDER_CHANGES)
    else
        local empty = kind == "undo" and M.Tr("Nothing to undo.") or M.Tr("Nothing to redo.")
        text = M.Format("%s\nUndo: %d   Redo: %d", empty, undoCount, redoCount)
    end
    if kind == "undo" and s.canResetAll then
        text = text .. "\n" .. M.Tr("History lasts until you reload or switch profiles. Shift-click to undo all changes after confirmation.")
    end
    return text
end
-- Count edits across both editors, including those evicted from the step history.
local function SessionChangeCount(s)
    return tonumber(s.sessionUndoCount) or tonumber(s.undoCount) or 0
end
-- Undo all (and Shift-click on Undo): every change in this profile session is undone
-- and the history is cleared, so it asks first and says how many steps go.
local function ConfirmResetHistorySession()
    local s = M.GetHistoryState and M.GetHistoryState() or {}
    if not (s.canResetAll and M.ResetHistorySession) then return end
    local count = SessionChangeCount(s)
    M.ConfirmEditorReset("MSUF2_RESET_HISTORY_SESSION_CONFIRM", {
        text = M.Format("Undo all changes to this profile in this session?\n\nAffected: %s\nChanges undone: %d. Undo and redo will be cleared.",
            M.HistoryAreaNames(M.GetHistorySessionAreas()), count),
        accept = M.Tr("Undo all"),
        cancel = CANCEL or M.Tr("Cancel"),
        onAccept = function() M.ResetHistorySession() end,
    })
end
local function StyleHistoryButton(btn, label, texture)
    btn._msuf2SolidPill = true
    if btn._msuf2Label then
        btn._msuf2Label:ClearAllPoints()
        btn._msuf2Label:SetPoint("LEFT", btn, "LEFT", 32, 0)
        btn._msuf2Label:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
        btn._msuf2Label:SetJustifyH("LEFT")
        T.SetTranslatedText(btn._msuf2Label, M.Tr(label))
        btn._msuf2Label:SetWordWrap(false)
        T.StyleFontString(btn._msuf2Label, T.colors.text, NAV_TEXT_BUMP)
    end
    local icon = PixelLayoutRegion(btn:CreateTexture(nil, "ARTWORK", nil, 5))
    icon:SetTexture(texture)
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", btn, "LEFT", 8, 0)
    if icon.SetDesaturated then icon:SetDesaturated(true) end
    icon:SetVertexColor(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0.92)
    btn._msuf2HistoryIcon = icon
    return icon
end
-- Always reserve space for the actions. The last edit and next redo share the rest by their
-- rendered widths. Let the font strings clip at the edge, never at a fixed character count.
local HISTORY_PAD, HISTORY_GAP, HISTORY_BUTTON_W, HISTORY_LABEL_MIN_W = 8, 12, 88, 120
local HISTORY_REDO_OFF_ALPHA = 0.42 * 85 / 117
local function HistoryTextWidth(text)
    local value = text:GetText()
    if not value or value == "" then return 0 end
    return math.ceil(tonumber((text.GetUnboundedStringWidth or text.GetStringWidth)(text)) or 0) + 4
end
-- Feedback and the history labels occupy the same slot, including during a resize.
local function ShowHistoryLabels(row, show)
    row.label:SetShown(show)
    row.nextRedo:SetShown(show and row.showNextRedo)
    row.divider:SetShown(show and row.showDivider)
end
local function LayoutHistoryStrip(row)
    local buttons = row.undo:GetWidth() + row.redo:GetWidth() + row.undoAll:GetWidth()
    local room = (tonumber(row:GetWidth()) or 0) - buttons - 3 * HISTORY_PAD - 2 * HISTORY_GAP
    local countW = HistoryTextWidth(row.count)
    local last, nextStep = HistoryTextWidth(row.label), HistoryTextWidth(row.nextRedo)
    local both = last > 0 and nextStep > 0
    local minimum = both and HISTORY_LABEL_MIN_W * 2 + HISTORY_GAP or HISTORY_LABEL_MIN_W
    local showCount = countW > 0 and room - countW - HISTORY_GAP >= minimum
    row.count:SetShown(showCount)
    room = max(1, showCount and (room - countW - HISTORY_GAP) or room)
    local left, offset = room, 0
    local split = both and room >= HISTORY_LABEL_MIN_W * 2 + HISTORY_GAP
    if split then
        local usable = room - HISTORY_GAP * 2
        left = math.min(last, max(math.floor(usable * 0.55), usable - nextStep))
        offset = left + HISTORY_GAP * 2
    end
    row.label:SetWidth(max(1, left))
    row.nextRedo:ClearAllPoints()
    row.nextRedo:SetPoint("LEFT", row.label, "LEFT", offset, 0)
    row.nextRedo:SetWidth(max(1, room - offset))
    row.showNextRedo = nextStep > 0 and (not both or split)
    row.showDivider = split
    if not row.feedback:IsShown() then ShowHistoryLabels(row, true) end
    row.feedback:SetWidth(max(1, room - 13))
end
local function InstallHistoryFeedback(row, feedback, feedbackIcon)
    -- The message stands in the last-change slot while it shows. The fade-out
    -- runs on a MenuTimer task; when the menu quiesces (or the task is refused
    -- in combat) the message is cleared at once instead.
    local function ClearHistoryFeedback()
        row._msuf2FeedbackSerial = (row._msuf2FeedbackSerial or 0) + 1
        T.StopMotion(feedback)
        T.StopMotion(feedbackIcon)
        feedback:Hide()
        feedbackIcon:Hide()
        feedback:SetText("")
        ShowHistoryLabels(row, true)
    end
    row.clearHistoryFeedback = ClearHistoryFeedback
    M.MenuRuntime:SetQuiesceSettler("history-feedback", function()
        if M.historyControls == row then ClearHistoryFeedback() end
    end)
    function M.ShowHistoryFeedback(text, seconds)
        local controls = M.historyControls
        local message = controls and controls.feedback
        local icon = controls and controls.feedbackIcon
        text = M.TrimText(text)
        if not (message and icon and text ~= "") then return end
        controls._msuf2FeedbackSerial = (controls._msuf2FeedbackSerial or 0) + 1
        local serial = controls._msuf2FeedbackSerial
        T.SetTranslatedText(message, text)
        message:SetTextColor(T.colors.ok[1], T.colors.ok[2], T.colors.ok[3], 1)
        message:SetAlpha(1)
        icon:SetAlpha(1)
        ShowHistoryLabels(controls, false)
        message:Show()
        icon:Show()
        if T.PlayMotion then
            T.PlayMotion(message, "controlFocusIn", { fromAlpha = 0.25, toAlpha = 1, duration = 0.10 })
            T.PlayMotion(icon, "controlFocusIn", { fromAlpha = 0.25, toAlpha = 1, duration = 0.10 })
        end
        local fade = C_Timer.After(tonumber(seconds) or 2.0, function()
            if M.historyControls ~= controls or controls._msuf2FeedbackSerial ~= serial then return end
            local function ClearFeedback()
                if M.historyControls ~= controls or controls._msuf2FeedbackSerial ~= serial then return end
                ClearHistoryFeedback()
            end
            if T.PlayMotion then
                T.PlayMotion(icon, "controlFocusOut", {
                    fromAlpha = icon.GetAlpha and icon:GetAlpha() or 1,
                    toAlpha = 0,
                    duration = 0.16,
                })
                T.PlayMotion(message, "controlFocusOut", {
                    fromAlpha = message.GetAlpha and message:GetAlpha() or 1,
                    toAlpha = 0,
                    duration = 0.16,
                    onFinished = ClearFeedback,
                })
            else
                ClearFeedback()
            end
        end)
        if not fade and controls == row then ClearHistoryFeedback() end
    end
end
local function CreateHistoryButton(row, kind, label, texture, relativeTo, relativePoint, set, onClick)
    local btn = T.Button(row, "", HISTORY_BUTTON_W, T.controlHeights.button)
    btn._msuf2SkipHistoryCheckpoint = true
    btn._msuf2HistorySource = "history:" .. kind
    btn._msuf2HistoryLabel = label
    btn:SetPoint("LEFT", relativeTo, relativePoint, HISTORY_PAD, 0)
    StyleHistoryButton(btn, label, texture)
    -- Account for the 32 px icon inset and the 8 px gap at the right edge.
    btn:SetWidth(max(HISTORY_BUTTON_W, HistoryTextWidth(btn._msuf2Label) + 40))
    btn:SetScript("OnClick", onClick)
    -- A click can disable the button under the mouse (the last step undone or redone); a disabled button runs no OnLeave
    -- unless told to, and its tooltip would stay up.
    if btn.SetMotionScriptsWhileDisabled then btn:SetMotionScriptsWhileDisabled(true) end
    if M.RegisterMenuChromeControl then
        M.RegisterMenuChromeControl(btn, "history." .. kind, label, "action", {
            actionKey = "menu_history_" .. kind,
            historyMode = "none", command = { kind = "button", historyMode = "none", set = set },
        })
    end
    return btn
end
local function CreateHistoryTexts(row, redo, undoAll)
    local label = NavFont(row, "GameFontHighlightSmall", "", T.colors.text)
    label:SetPoint("LEFT", redo, "RIGHT", HISTORY_GAP, 0)
    label:SetJustifyH("LEFT")
    if label.SetWordWrap then label:SetWordWrap(false) end
    local divider = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK"))
    divider:SetColorTexture(0.65, 0.72, 0.80, 0.55)
    divider:SetSize(1, 15)
    divider:SetPoint("LEFT", label, "RIGHT", HISTORY_GAP, 0)
    row.divider = divider
    local nextRedo = NavFont(row, "GameFontHighlightSmall", "", T.colors.text)
    nextRedo:SetJustifyH("LEFT")
    if nextRedo.SetWordWrap then nextRedo:SetWordWrap(false) end
    row.nextRedo = nextRedo
    local count = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted)
    T.StyleFontString(count, T.colors.muted, 1)
    count:SetPoint("RIGHT", undoAll, "LEFT", -HISTORY_GAP, 0)
    count:SetJustifyH("RIGHT")
    if count.SetWordWrap then count:SetWordWrap(false) end
    local feedbackIcon = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK", nil, 5))
    feedbackIcon:SetTexture(T.media.checkTickMedium)
    feedbackIcon:SetSize(9, 9)
    feedbackIcon:SetPoint("LEFT", label, "LEFT", 0, 0)
    feedbackIcon:SetVertexColor(T.colors.ok[1], T.colors.ok[2], T.colors.ok[3], 1)
    feedbackIcon:Hide()
    local feedback = NavFont(row, "GameFontHighlightSmall", "", T.colors.ok)
    feedback:SetPoint("LEFT", feedbackIcon, "RIGHT", 4, 0)
    feedback:SetJustifyH("LEFT")
    if feedback.SetWordWrap then feedback:SetWordWrap(false) end
    feedback:Hide()
    row.label, row.count, row.feedback, row.feedbackIcon = label, count, feedback, feedbackIcon
    return feedback, feedbackIcon
end
--- Fills the strip the window chrome places under the page area (MSUF_Menu2_Window_Chrome).
local function BuildHistoryStrip(row)
    local undo = CreateHistoryButton(row, "undo", "Undo", T.media.historyUndo, row, "LEFT",
        function() return M.Undo and M.Undo() or false end,
        function()
            if IsShiftKeyDown and IsShiftKeyDown() then
                ConfirmResetHistorySession()
            elseif M.Undo then
                M.Undo()
            end
        end)
    local redo = CreateHistoryButton(row, "redo", "Redo", T.media.historyRedo, undo, "RIGHT",
        function() return M.Redo and M.Redo() or false end,
        function() M.Redo() end)
    AttachHistoryTooltip(undo, "Undo", function() return HistoryTooltipText("undo") end)
    AttachHistoryTooltip(redo, "Redo", function() return HistoryTooltipText("redo") end)
    local undoAll = T.Button(row, "", 80, T.controlHeights.button)
    undoAll._msuf2SkipHistoryCheckpoint = true
    undoAll:SetPoint("RIGHT", row, "RIGHT", -HISTORY_PAD, 0)
    T.CenterButtonLabel(undoAll)
    T.SetTranslatedText(undoAll._msuf2Label, M.Tr("Undo all"))
    T.FitButtonWidth(undoAll, 80)
    undoAll:SetScript("OnClick", ConfirmResetHistorySession)
    row.undo, row.redo, row.undoAll = undo, redo, undoAll
    local feedback, feedbackIcon = CreateHistoryTexts(row, redo, undoAll)
    M.historyControls = row
    InstallHistoryFeedback(row, feedback, feedbackIcon)
    row:HookScript("OnSizeChanged", LayoutHistoryStrip)
    -- Repaints the strip: last change, session count, enabled state and icon
    -- tint. Every slider commit lands here, so both sides are written out inline.
    function M.RefreshHistoryControls()
        local controls = M.historyControls
        if not controls then return end
        local s = M.GetHistoryState and M.GetHistoryState() or {}
        local canUndo = s.canUndo and true or false
        local canRedo = s.canRedo and true or false
        local canResetAll = s.canResetAll and true or false
        local colors = T.colors
        local undoButton, redoButton = controls.undo, controls.redo
        if controls.feedback:IsShown() then controls.clearHistoryFeedback() end
        local change = s.undoChange or s.undoLabel
        local label = canUndo and change and M.Format("Last change: %s", change)
            or not canUndo and canResetAll and s.stepsDropped and M.Tr(OLDER_CHANGES) or ""
        if canUndo or canRedo or canResetAll then controls.resetNote = nil end
        local resetNote = controls.resetNote
        if not (canUndo or canRedo or canResetAll) then label = resetNote or M.Tr("No open changes") end
        T.SetTranslatedText(controls.label, label)
        local labelColor = resetNote and colors.ok or colors.text
        controls.label:SetTextColor(labelColor[1], labelColor[2], labelColor[3], 1)
        local nextChange = canRedo and (s.redoChange or s.redoLabel)
        T.SetTranslatedText(controls.nextRedo, nextChange and M.Format("Redo: %s", nextChange) or "")
        local count = canResetAll and SessionChangeCount(s) or 0
        T.SetTranslatedText(controls.count, count > 0 and M.Format(count == 1 and "%d change this session"
            or "%d changes this session", count) or "")
        controls.undoAll:SetEnabled(canResetAll)
        LayoutHistoryStrip(controls)
        undoButton:SetEnabled(canUndo)
        redoButton:SetEnabled(canRedo)
        M.RefreshOwnedTooltip(undoButton)
        M.RefreshOwnedTooltip(redoButton)
        local color, alpha = colors.dim, 0.42
        if canUndo then color, alpha = colors.accent, 0.96 end
        undoButton._msuf2HistoryIcon:SetVertexColor(color[1], color[2], color[3], alpha)
        -- Desaturated, the green Redo art is lighter than the red Undo art (luminance 117 to 85): an off Redo is drawn at the
        -- matching lower alpha, else it looked on beside an off Undo (Forever's lighter dim color showed it most).
        color, alpha = colors.dim, HISTORY_REDO_OFF_ALPHA
        if canRedo then color, alpha = colors.accent, 0.96 end
        redoButton._msuf2HistoryIcon:SetVertexColor(color[1], color[2], color[3], alpha)
    end
    M.RefreshHistoryControls()
    return row
end
M.BuildHistoryStrip = BuildHistoryStrip
-- Folds the rail to its icons and back (M.ToggleNavRail); it keeps its place in both widths.
local function CreateNavMenuButton(parent)
    local btn = T.Button(parent, "", NAV_MINI_BUTTON_W, NAV_BUTTON_H, NAV_ITEM_BUTTON)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", NAV_ITEM_X, -8)
    btn._msuf2SkipHistoryCheckpoint = true
    btn._msuf2NavIconCentered = true
    T.AttachNavIcon(btn, "nav_menu", false, true)
    if not btn._msuf2NavIcon then btn:RefreshVisual() end
    M.AddTooltip(btn, NavMenuTooltip, nil, { hook = true })
    btn:SetScript("OnClick", function()
        M.ToggleNavRail()
        M.Widgets.PlayMenuClickSound()
    end)
    AttachNavMotion(btn)
    parent._msuf2NavMenuButton = btn
    return btn
end
local function CreateNavBrand(parent)
    local menuButton = CreateNavMenuButton(parent)
    local brandIconFrame = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    brandIconFrame:SetSize(24, 24)
    brandIconFrame:SetPoint("LEFT", menuButton, "RIGHT", 4, 0)
    brandIconFrame:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 1) + 1)
    if T.CreateSuperellipseLayers then
        local fill, edge = T.CreateSuperellipseLayers(brandIconFrame, "_msuf2BrandIconWell", 0, "BACKGROUND", "BORDER")
        if fill and T.SetFillGradient then
            T.SetFillGradient(fill, T.colors.coreShadow or T.colors.panelNav, 0.08, -0.24, 0.86)
        elseif fill and fill.SetVertexColor then
            local bg = T.colors.coreShadow or T.colors.panelNav or { 0.006, 0.016, 0.032, 0.96 }
            fill:SetVertexColor(bg[1], bg[2], bg[3], 0.86)
        end
        if edge and edge.SetVertexColor then
            local rim = T.colors.coreGlow or T.colors.accent or { 0.090, 0.360, 0.540, 1 }
            edge:SetVertexColor(rim[1], rim[2], rim[3], 0.14)
        end
    end
    local brandIcon = PixelLayoutRegion(brandIconFrame:CreateTexture(nil, "ARTWORK", nil, 1))
    brandIcon:SetSize(20, 20)
    brandIcon:SetPoint("CENTER", brandIconFrame, "CENTER", 0, 0)
    brandIcon:SetTexture((T.media and T.media.logo) or "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\MSUF_MinimapIcon.tga")
    if brandIcon.SetTexCoord then brandIcon:SetTexCoord(0.075, 0.925, 0.075, 0.925) end
    if brandIcon.SetBlendMode then brandIcon:SetBlendMode("BLEND") end
    brandIcon:SetVertexColor(0.58, 0.74, 0.88, 0.82)
    if brandIconFrame.CreateMaskTexture and brandIcon.AddMaskTexture and T.media and T.media.superellipse then
        local mask = brandIconFrame:CreateMaskTexture(nil, "ARTWORK")
        mask:SetTexture(T.media.superellipse, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(brandIcon)
        brandIcon:AddMaskTexture(mask)
        brandIconFrame._msuf2BrandIconMask = mask
    end
    local brand = NavFont(parent, "GameFontHighlightSmall", "MSUF", T.colors.title or T.colors.text)
    brand:SetPoint("LEFT", brandIconFrame, "RIGHT", 8, 0)
    brand:SetPoint("RIGHT", parent, "RIGHT", -12, 0)
    brand:SetJustifyH("LEFT")
    parent._msuf2BrandIconFrame = brandIconFrame
    parent._msuf2BrandIcon = brandIcon
    parent._msuf2BrandTitle = brand
end
local function InstallNavReflow(parent, listScroll, list, created, initialIcons)
    -- A group title without visible pages stays hidden: Combat and Interface
    -- without the Suite, or a group whose Suite addons are not installed.
    local groupHasPages = {}
    function parent:_msuf2NavReflow()
        -- Newly created rows already have the current icons and anchors.
        if initialIcons == nil or initialIcons ~= NavIconsEnabled() then M.RefreshNavIconVisibility() end
        initialIcons = nil
        local mini = NavMini()
        for group in pairs(groupHasPages) do groupHasPages[group] = nil end
        for i = 1, #created do
            local item = created[i]
            if item.kind == "page" and item.group and not item.button._msuf2NavHidden then groupHasPages[item.group] = true end
        end
        local y = -4
        local advancedHidden = IsAdvancedNavHidden()
        for i = 1, #created do
            local item = created[i]
            local btn = item.button
            if advancedHidden and (item.id == "modules" or item.group == "modules") then
                if btn then btn:Hide() end
                if item.frame then item.frame:Hide() end
            elseif item.kind == "title" and not groupHasPages[item.id] then
                item.frame:Hide()
            elseif item.kind == "title" then
                local frame = item.frame
                frame:Show()
                frame:ClearAllPoints()
                if y < -4 then y = y - 8 else y = y - 4 end
                frame:SetPoint("TOPLEFT", list, "TOPLEFT", NAV_ITEM_X + 2, y)
                ApplyNavHeaderVisual(frame, M.navHeaderState[item.id] ~= false)
                y = y - 20
            elseif item.kind == "page" and btn._msuf2NavHidden then
                btn:Hide()
            elseif mini or not item.group or M.navHeaderState[item.group] ~= false then
                btn:Show()
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", list, "TOPLEFT", NAV_ITEM_X + (mini and 0 or btn._msuf2NavIndent or 0), y)
                y = y - btn:GetHeight() - (NAV_BUTTON_STEP - NAV_BUTTON_H)
            else
                if btn then btn:Hide() end
                if item.frame then item.frame:Hide() end
            end
        end
        local contentH = max(abs(y) + 8, (listScroll.GetHeight and listScroll:GetHeight()) or 1)
        list:SetSize((parent._msuf2NavWidth or NAV_W) - NAV_SCROLL_GUTTER, contentH)
        if listScroll._msuf2RefreshScrollBar then listScroll:_msuf2RefreshScrollBar() end
    end
end
local function AddNavRow(list, created, item, icons)
    if item.title then
        local id = item.id or item.title
        if M.navHeaderState[id] == nil then M.navHeaderState[id] = true end
        -- The title row is the group's fold toggle; the caret sits on the
        -- right so the title keeps its alignment above the page rows.
        local row = PixelLayoutRegion(CreateFrame("Button", nil, list))
        row:SetSize(NavItemWidth(0) - 2, 18)
        local title = NavFont(row, "GameFontNormalSmall", item.title, T.colors.navHeaderText or T.colors.muted)
        title:SetJustifyH("LEFT")
        title:SetSize(NavItemWidth(0) - 20, 18)
        title:SetPoint("LEFT", row, "LEFT", 0, 0)
        title._msuf2NavTitle = true
        title._msuf2NavTitleId = id
        title._msuf2RawLabel = item.title
        local caret = PixelLayoutRegion(row:CreateTexture(nil, "OVERLAY"))
        caret:SetSize(10, 10)
        caret:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        caret:SetTexture(T.media.collapseArrow)
        row._msuf2NavArrow = caret
        row._msuf2NavTitleText = title
        row._msuf2NavTitleId = id
        row:SetScript("OnClick", NavTitleOnClick)
        row:SetScript("OnEnter", NavTitleOnEnter)
        row:SetScript("OnLeave", NavTitleOnLeave)
        AttachNavMotion(row)
        M.AddTooltip(row, NavTitleTooltip, nil, { hook = true, enabled = NavTitleTooltipEnabled })
        ApplyNavHeaderVisual(row, M.navHeaderState[id] ~= false)
        M.navTitles[id] = title
        created[#created + 1] = { kind = "title", id = id, frame = row }
    elseif item.key then
        local indent = item.group and NAV_ITEM_INDENT or 0
        local btn = CreateNavButton(list, item.key, item.label, indent, item.availability, icons)
        if item.group then M.navGroupForKey[item.key] = item.group end
        created[#created + 1] = { kind = "page", group = item.group, button = btn }
    end
end
-- The launcher's existing queue advances this builder. A direct open can
-- drain the same unfinished list synchronously without recreating rows.
local ROWS_PER_TURN = 6
local function CreateNavList(parent)
    local listScroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, parent))
    listScroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -40)
    listScroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -NAV_SCROLL_GUTTER, 6)
    local list = PixelLayoutRegion(CreateFrame("Frame", nil, listScroll))
    list:SetSize(NAV_W - NAV_SCROLL_GUTTER, 1)
    listScroll:SetScrollChild(list)
    parent._msuf2NavListScroll = listScroll
    parent._msuf2NavList = list
    T.StyleScrollFrame(listScroll, parent)
    local created, items, first, icons = {}, CurrentNavItems(), 1, NavIconsEnabled()
    return function()
        local last = math.min(first + ROWS_PER_TURN - 1, #items)
        while first <= last do
            AddNavRow(list, created, items[first], icons)
            first = first + 1
        end
        if first <= #items then return true end
        parent._msuf2NavCreated, parent._msuf2NavWidth = created, NAV_W
        InstallNavReflow(parent, listScroll, list, created, icons)
        FinalizeNavMotion(parent, list, created)
        M.ApplyNavRailWidth(navW)
    end
end
-- Below the full width the rail shows icons only. Names move into the
-- buttons' tooltips, group titles become rules and every page shows, folded groups included.
function M.ApplyNavRailWidth(width)
    local nav = M.nav
    local created = nav and nav._msuf2NavCreated
    if not created or nav._msuf2NavWidth == width then return end
    local mini = width < NAV_W
    nav._msuf2NavWidth, nav._msuf2NavMini = width, mini
    nav:SetWidth(width)
    nav._msuf2BrandIconFrame:SetShown(not mini)
    nav._msuf2BrandTitle:SetShown(not mini)
    for i = 1, #created do
        local item = created[i]
        local btn, row = item.button, item.frame
        if btn then
            btn._msuf2NavIconCentered = mini
            btn:SetWidth(mini and NAV_MINI_BUTTON_W or NavItemWidth(btn._msuf2NavIndent))
            btn._msuf2Label:SetShown(not mini)
            ApplyNavAvailabilityVisual(btn)
            if not mini then FitNavLabel(btn) end
        elseif row then
            row:SetWidth(mini and NAV_MINI_RULE_W or NavItemWidth(0) - 2)
            row._msuf2NavTitleText:SetShown(not mini)
            row._msuf2NavArrow:SetShown(not mini)
            local rule = row._msuf2NavMiniRule
            if mini and not rule then
                rule = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK"))
                rule:SetHeight(1)
                rule:SetPoint("LEFT", row, "LEFT", 0, 0)
                rule:SetPoint("RIGHT", row, "RIGHT", 0, 0)
                local c = T.colors.borderSoft or T.colors.muted
                rule:SetColorTexture(c[1], c[2], c[3], 0.6)
                row._msuf2NavMiniRule = rule
            end
            if rule then rule:SetShown(mini) end
        end
    end
    nav:_msuf2NavReflow()
end
-- The rail folds to its icons. Below NAV_MINI_BELOW (1044) the full rail would stack the editor
-- (list 160, inspector 320, preview 268 + gaps and page margins), so resizing or opening in that
-- smallest window stage folds automatically and widening back above it opens the rail again.
-- In that stage the menu button still peeks the rail open until the next click, resize or hide.
local NAV_MINI_W, NAV_MINI_BELOW = 48, 1044
local navPeekFullW
-- Window.lua's metrics: the rail width for this window width, applied to the rail; the page area gets the rest.
function M.FitNavRail(windowW)
    local narrow = windowW < NAV_MINI_BELOW
    if not narrow or navPeekFullW ~= windowW then navPeekFullW = nil end
    local mini = narrow and navPeekFullW == nil or not narrow and M.navRail == "mini"
    navW = mini and NAV_MINI_W or NAV_W
    M.ApplyNavRailWidth(navW)
    return navW
end
-- The rail's menu button. Above NAV_MINI_BELOW it saves "mini" or returns to "auto";
-- below NAV_MINI_BELOW it peeks the rail open without blocking auto-fold on resize or reload.
function M.ToggleNavRail()
    local parts, frame = M.WindowParts, M.frame
    local windowW = parts.WindowSize()
    if windowW < NAV_MINI_BELOW then
        navPeekFullW = navW == NAV_MINI_W and windowW or nil
    else
        navPeekFullW = nil
        M.PersistMenuStateValue("navRail", navW ~= NAV_MINI_W and "mini" or "auto")
    end
    -- The page area changes width as in a resize, so the page reflows the same way.
    if frame and frame:IsShown() then
        parts.RebuildActivePageForResize(frame)
    else
        parts.RefreshWindowMetrics(frame)
    end
end
local function BuildNavRail(parent, incremental)
    M.EnsurePersistentMenuState()
    M.nav = parent
    M.navButtons = {}
    M.navTitles = {}
    M.navGroupForKey = {}
    M.navHeaderState = M.navHeaderState or {}
    M.MenuRuntime:SetQuiesceSettler("nav-rail-peek", function() navPeekFullW = nil end)
    CreateNavBrand(parent)
    local buildRows = CreateNavList(parent)
    -- Only window construction owns a stepper. Direct callers use the buttons immediately.
    if incremental then return buildRows end
    while buildRows() do end
end
M.BuildNavRail = BuildNavRail
function M.RefreshAdvancedNavVisibility()
    if M.nav and M.nav._msuf2NavReflow then M.nav:_msuf2NavReflow() end
    if M.activeKey then M.UpdateNav(M.activeKey) end
end
