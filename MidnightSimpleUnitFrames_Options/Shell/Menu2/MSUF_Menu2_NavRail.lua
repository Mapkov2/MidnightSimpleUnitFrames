--- Menu2 navigation rail builder.
---
--- Builds the left rail search field, collapsible page groups, and undo/redo
--- controls. Page routing remains owned by `MSUF_Menu2_Window.lua`; this module
--- only creates and reflows navigation widgets against the existing Menu2
--- theme and state APIs.
local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_NavRail.lua")
local C_Timer = M.MenuTimer or C_Timer
local T = M.Theme
local NAV = M.navItems or {}
local SearchBridge = M.SearchBridge or {}
local floor = math.floor
local max = math.max
local abs = math.abs
local NAV_W = 200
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
local NAV_SEARCH_TEXT_BUMP = 2
--- Rail font string styled with the shared navigation text bump.
local function NavFont(parent, template, text, color)
    local fs = T.Font(parent, template, text, color)
    T.StyleFontString(fs, color, NAV_TEXT_BUMP)
    return fs
end
local UpdateSearchPlaceholder = SearchBridge.UpdateSearchPlaceholder
local ScheduleSearchInputQuery = SearchBridge.ScheduleSearchInputQuery
local RunSearchInputQuery = SearchBridge.RunSearchInputQuery
local OpenSearchTarget = SearchBridge.OpenSearchTarget
local BumpSearchInputSerial = SearchBridge.BumpSearchInputSerial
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
local TrimText = M.TrimText
-- History labels are translated: counted in UTF-8 characters.
local function ShortLabel(text, limit)
    return M.ShortenUtf8(TrimText(text), tonumber(limit) or 22)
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
local function NormalizeNavToken(text)
    text = tostring(text or ""):lower()
    text = text:gsub("&", " and ")
    text = text:gsub("[^%w]+", "")
    return text
end
local NAV_HEADER_SPECS = {
    unitframes = { label = "Frames", aliases = { "frames", "frame", "unit frame", "unit frames", "unitframes", "unitframe" } },
    groupframes = { label = "Group Frames", aliases = { "group", "groups", "group frame", "group frames", "groupframes", "raid frames", "party frames" } },
    auras = { label = "Auras", aliases = { "aura", "auras", "buffs", "debuffs" } },
    globalstyle = { label = "Appearance", aliases = { "appearance", "global style", "globalstyle", "style", "global", "look" } },
    modules = { label = "Advanced", aliases = { "advanced", "module", "modules", "advanced menu" } },
}
local NAV_HEADER_ALIASES = {}
for id, spec in pairs(NAV_HEADER_SPECS) do
    NAV_HEADER_ALIASES[NormalizeNavToken(id)] = id
    NAV_HEADER_ALIASES[NormalizeNavToken(spec.label)] = id
    for i = 1, #(spec.aliases or {}) do
        NAV_HEADER_ALIASES[NormalizeNavToken(spec.aliases[i])] = id
    end
end
local function CurrentNavItems()
    return type(M.navItems) == "table" and M.navItems or NAV or {}
end
local function ResolveNavHeader(section)
    local token = NormalizeNavToken(section)
    if token == "" then return nil end
    local aliasId = NAV_HEADER_ALIASES[token]
    local nav = CurrentNavItems()
    for i = 1, #nav do
        local item = nav[i]
        if item and item.header then
            local id = tostring(item.id or item.header)
            if token == NormalizeNavToken(id) or token == NormalizeNavToken(item.header) or aliasId == id then return id, item.header, item end
        end
    end
    if aliasId and NAV_HEADER_SPECS[aliasId] then return aliasId, NAV_HEADER_SPECS[aliasId].label, nil end
    return nil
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
function M.ResolveNavHeader(section)
    return ResolveNavHeader(section)
end
function M.SetNavHeaderOpen(section, open)
    local id, label, item = ResolveNavHeader(section)
    if not id then return false, "I do not know that navigation section." end
    M.EnsurePersistentMenuState()
    M.navHeaderState = type(M.navHeaderState) == "table" and M.navHeaderState or {}
    if M.navHeaderState[id] == nil then M.navHeaderState[id] = not (item and item.defaultOpen == false) end
    if open == nil then
        open = not M.navHeaderState[id]
    else
        open = open and true or false
    end
    M.navHeaderState[id] = open
    ReflowNavRail(true)
    local sectionName = tostring(label or id)
    return true, (open and M.Format("Opened %s navigation section.", sectionName)
        or M.Format("Closed %s navigation section.", sectionName)), open, id, label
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
function M.SetSearchIntroSeen(seen, keepVisible)
    seen = seen and true or false
    M.SetMenuStateValue("searchIntroSeen", seen)
    if seen and not keepVisible and type(M.HideNavSearchIntro) == "function" then M.HideNavSearchIntro() end
    return true
end
local function NavTooltipTitle(btn) return btn._msuf2RawLabel end
local function NavTooltipBody(btn)
    if btn._msuf2NavOff then return btn._msuf2NavOffReason or "Unavailable" end
end
local function NavTooltipEnabled(btn)
    local label = btn._msuf2Label
    return btn._msuf2NavOff == true or (label and label.IsTruncated and label:IsTruncated())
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
        if item.kind ~= "history" then frame:EnableMouse(opacity.target > 0) end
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
    parent:_msuf2NavReflow()
    M.RefreshNavAvailability()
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
                if item.kind ~= "history" then frame:EnableMouse(frame:IsShown()) end
            end
            M.Widgets.RefreshSelectionMotion(list, true)
        end
    end
end
local NAV_ITEM_BUTTON, NAV_HEADER_BUTTON = { nav = "item" }, { nav = "header" }
local function CreateNavButton(parent, key, label, indent, availability)
    local btn = T.Button(parent, label, NavItemWidth(indent), NAV_BUTTON_H, NAV_ITEM_BUTTON)
    if btn._msuf2Label and btn._msuf2Label.SetFontObject and GameFontHighlight then
        btn._msuf2Label:SetFontObject(GameFontHighlight)
    end
    T.StyleFontString(btn._msuf2Label, T.colors.text, 0, "navigation")
    btn:SetScript("OnClick", function()
        local previousKey = M.activeKey
        if M.SelectPage(ResolveNavClickTarget(key)) and M.activeKey ~= previousKey then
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
    T.AttachNavIcon(btn, key, (indent or 0) > 0, NavIconsEnabled())
    AttachNavMotion(btn)
    M.navButtons[key] = btn
    if btn.RefreshVisual then btn.RefreshVisual(btn) end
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
    badge:SetShown(off)
    local width = off and badge.GetStringWidth and tonumber(badge:GetStringWidth()) or 0
    if off and width <= 0 then width = 24 end
    local label = btn._msuf2Label
    local _, _, _, left = label:GetPoint(1)
    local badgeInset = floor(width + 0.5) + 12
    -- A long localized name can use the full row while its state stays visible below it.
    local measure = label.GetUnboundedStringWidth or label.GetStringWidth
    local badgeBelow = off and measure(label) > btn:GetWidth() - (left or 0) - badgeInset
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
    local visible = NavIconsEnabled()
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
    if M.SetNavGroupOpen(row._msuf2NavTitleId, nil) then
        M.Widgets.PlayMenuClickSound()
    end
end
local function NavHeaderOnClick(row)
    if M.SetNavHeaderOpen(row._msuf2NavHeaderId, nil) then
        M.Widgets.PlayMenuClickSound()
    end
end
local function NavTitleTooltip(row)
    return M.navHeaderState and M.navHeaderState[row._msuf2NavTitleId] == false and "Expand" or "Collapse"
end
local function AttachHistoryTooltip(btn, getTitle, getText)
    if not btn then return end
    M.AddTooltip(btn, getTitle, getText, { hook = true, titleAsLine = true, bodyColor = { 0.72, 0.78, 0.92 } })
end
M.AttachHistoryTooltip = AttachHistoryTooltip
-- The history state is read inline at each use: every slider commit refreshes
-- the controls and every hover rebuilds the tooltip.
local function HistoryTooltipText(kind)
    local s = M.GetHistoryState and M.GetHistoryState() or {}
    local label = (kind == "undo") and s.undoLabel or s.redoLabel
    local canUse = (kind == "undo") and s.canUndo or s.canRedo
    local undoCount, redoCount = tonumber(s.undoCount) or 0, tonumber(s.redoCount) or 0
    local text
    if canUse and label then
        text = M.Format("%s\nUndo: %d   Redo: %d", ShortLabel(label, 36), undoCount, redoCount)
    else
        text = M.Format("No %s action in this MSUF2 menu session.\nUndo: %d   Redo: %d",
            kind == "undo" and "undo" or "redo", undoCount, redoCount)
    end
    if kind == "undo" and s.canResetAll then text = text .. "\n" .. M.Tr("Shift-click: reset all MSUF2 menu changes from this open session.") end
    return text
end
local function StyleHistoryButton(btn, label, texture)
    btn._msuf2SolidPill = true
    if btn._msuf2Label then
        btn._msuf2Label:ClearAllPoints()
        btn._msuf2Label:SetPoint("LEFT", btn, "LEFT", 32, 0)
        btn._msuf2Label:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
        btn._msuf2Label:SetJustifyH("LEFT")
        btn._msuf2Label:SetText(label)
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
local function HistorySummaryText(label, count)
    if not label then return "" end
    count = tonumber(count) or 0
    return (count > 1 and ("[" .. tostring(count) .. "] ") or "") .. ShortLabel(label, count > 1 and 15 or 18)
end
local function InstallHistoryFeedback(row, feedback, feedbackIcon)
    -- The fade-out runs on a MenuTimer task; when the menu quiesces (or the
    -- task is refused in combat) the message is cleared at once instead.
    local function ClearHistoryFeedback()
        row._msuf2FeedbackSerial = (row._msuf2FeedbackSerial or 0) + 1
        feedback:SetText("")
        feedback:SetAlpha(0)
        feedbackIcon:SetAlpha(0)
    end
    M.MenuRuntime:SetQuiesceSettler("history-feedback", function()
        if M.historyControls == row then ClearHistoryFeedback() end
    end)
    function M.ShowHistoryFeedback(text, seconds)
        local controls = M.historyControls
        local message = controls and controls.feedback
        local icon = controls and controls.feedbackIcon
        text = ShortLabel(text, 30)
        if not (message and icon and text ~= "") then return end
        controls._msuf2FeedbackSerial = (controls._msuf2FeedbackSerial or 0) + 1
        local serial = controls._msuf2FeedbackSerial
        T.SetTranslatedText(message, text)
        message:SetTextColor(T.colors.ok[1], T.colors.ok[2], T.colors.ok[3], 1)
        message:SetAlpha(1)
        icon:SetAlpha(1)
        if T.PlayMotion then
            T.PlayMotion(message, "controlFocusIn", { fromAlpha = 0.25, toAlpha = 1, duration = 0.10 })
            T.PlayMotion(icon, "controlFocusIn", { fromAlpha = 0.25, toAlpha = 1, duration = 0.10 })
        end
        local fade = C_Timer.After(tonumber(seconds) or 2.0, function()
            if M.historyControls ~= controls or controls._msuf2FeedbackSerial ~= serial then return end
            local function ClearFeedback()
                if M.historyControls ~= controls or controls._msuf2FeedbackSerial ~= serial then return end
                message:SetText("")
                message:SetAlpha(0)
                icon:SetAlpha(0)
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
local function CreateHistoryButton(row, kind, label, texture, buttonW, relativeTo, relativePoint, dx, set, onClick)
    local btn = T.Button(row, "", buttonW, 22)
    btn._msuf2SkipHistoryCheckpoint = true
    btn._msuf2HistorySource = "history:" .. kind
    btn._msuf2HistoryLabel = label
    btn:SetPoint("TOPLEFT", relativeTo, relativePoint, dx, 0)
    StyleHistoryButton(btn, label, texture)
    btn:SetScript("OnClick", onClick)
    if M.RegisterMenuChromeControl then
        M.RegisterMenuChromeControl(btn, "history." .. kind, label, "action", {
            actionKey = "menu_history_" .. kind,
            historyMode = "none", command = { kind = "button", historyMode = "none", set = set },
        })
    end
    return btn
end
local function CreateHistorySummary(row, x, width)
    local summary = T.Font(row, "GameFontDisableSmall", "", T.colors.muted)
    summary:SetPoint("TOPLEFT", row, "TOPLEFT", x, -27)
    summary:SetSize(width, 13)
    summary:SetJustifyH("LEFT")
    if summary.SetWordWrap then summary:SetWordWrap(false) end
    return summary
end
local function CreateHistoryControls(parent)
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    local rowW = NavItemWidth(0)
    row:SetSize(rowW, 60)
    local buttonGap = 8
    local buttonW = floor((rowW - buttonGap) * 0.5)
    local undo = CreateHistoryButton(row, "undo", "Undo", T.media.historyUndo, buttonW, row, "TOPLEFT", 0,
        function() return M.Undo and M.Undo() or false end,
        function()
            if IsShiftKeyDown and IsShiftKeyDown() and M.ResetHistorySession then
                M.ResetHistorySession()
            elseif M.Undo then
                M.Undo()
            end
        end)
    local redo = CreateHistoryButton(row, "redo", "Redo", T.media.historyRedo, buttonW, undo, "TOPRIGHT", buttonGap,
        function() return M.Redo and M.Redo() or false end,
        function() M.Redo() end)
    AttachHistoryTooltip(undo, function()
        local s = M.GetHistoryState and M.GetHistoryState() or {}
        return s.undoLabel and M.Format("Undo: %s", ShortLabel(s.undoLabel, 28)) or "Undo"
    end, function() return HistoryTooltipText("undo") end)
    AttachHistoryTooltip(redo, function()
        local s = M.GetHistoryState and M.GetHistoryState() or {}
        return s.redoLabel and M.Format("Redo: %s", ShortLabel(s.redoLabel, 28)) or "Redo"
    end, function() return HistoryTooltipText("redo") end)
    local undoSummary = CreateHistorySummary(row, 3, buttonW - 6)
    local redoSummary = CreateHistorySummary(row, buttonW + buttonGap + 3, buttonW - 6)
    local feedbackIcon = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK", nil, 5))
    feedbackIcon:SetTexture(T.media.checkTickMedium)
    feedbackIcon:SetSize(9, 9)
    feedbackIcon:SetPoint("TOPLEFT", row, "TOPLEFT", 3, -44)
    feedbackIcon:SetVertexColor(T.colors.ok[1], T.colors.ok[2], T.colors.ok[3], 1)
    feedbackIcon:SetAlpha(0)
    local feedback = T.Font(row, "GameFontDisableSmall", "", T.colors.ok)
    feedback:SetPoint("LEFT", feedbackIcon, "RIGHT", 4, 0)
    feedback:SetPoint("RIGHT", row, "RIGHT", -2, 0)
    feedback:SetJustifyH("LEFT")
    if feedback.SetWordWrap then feedback:SetWordWrap(false) end
    feedback:SetAlpha(0)
    row.undo = undo
    row.redo = redo
    row.undoSummary = undoSummary
    row.redoSummary = redoSummary
    row.feedback = feedback
    row.feedbackIcon = feedbackIcon
    M.historyControls = row
    InstallHistoryFeedback(row, feedback, feedbackIcon)
    -- Repaints both sides (undo and redo): summary line, enabled state and icon
    -- tint. Every slider commit lands here, so both sides are written out inline.
    function M.RefreshHistoryControls()
        local controls = M.historyControls
        if not controls then return end
        local s = M.GetHistoryState and M.GetHistoryState() or {}
        local canUndo = s.canUndo and true or false
        local canRedo = s.canRedo and true or false
        local canResetAll = s.canResetAll and true or false
        local colors = T.colors
        local undoSummary, redoSummary, undoButton, redoButton = controls.undoSummary, controls.redoSummary, controls.undo, controls.redo
        if undoSummary then
            T.SetTranslatedText(undoSummary, HistorySummaryText(s.undoLabel, s.undoCount))
            local color = canUndo and colors.muted or colors.dim
            undoSummary:SetTextColor(color[1], color[2], color[3], canUndo and 0.96 or 0.52)
        end
        if redoSummary then
            T.SetTranslatedText(redoSummary, HistorySummaryText(s.redoLabel, s.redoCount))
            local color = canRedo and colors.muted or colors.dim
            redoSummary:SetTextColor(color[1], color[2], color[3], canRedo and 0.96 or 0.52)
        end
        if undoButton and undoButton.SetEnabled then undoButton:SetEnabled(canUndo or canResetAll) end
        if redoButton and redoButton.SetEnabled then redoButton:SetEnabled(canRedo) end
        local undoIcon = undoButton and undoButton._msuf2HistoryIcon
        if undoIcon then
            local color, alpha = colors.dim, 0.42
            if canUndo then
                color, alpha = colors.accent, 0.96
            elseif canResetAll then
                color, alpha = colors.muted, 0.88
            end
            undoIcon:SetVertexColor(color[1], color[2], color[3], alpha)
        end
        local redoIcon = redoButton and redoButton._msuf2HistoryIcon
        if redoIcon then
            local color, alpha = colors.dim, 0.42
            if canRedo then color, alpha = colors.accent, 0.96 end
            redoIcon:SetVertexColor(color[1], color[2], color[3], alpha)
        end
    end
    M.RefreshHistoryControls()
    return row
end
-- The one-time search intro closes from its close button, its dismiss command
-- and a menu quiesce: the 10 second auto-hide is a MenuTimer task, which a
-- quiesce cancels, so the intro would otherwise stay open for the next visit.
local function InstallSearchIntroHider(parent)
    local function HideSearchIntro()
        local intro = parent._msuf2SearchIntro
        if intro and intro.Hide then intro:Hide() end
    end
    M.MenuRuntime:SetQuiesceSettler("search-intro", HideSearchIntro)
    if M.RegisterVirtualRuntimeControl then
        M.RegisterVirtualRuntimeControl({
            controlId = "menu2.menu-chrome.search-intro-dismiss",
            identityKey = "menu-chrome.search-intro-dismiss",
            controlPath = "menu-chrome/search-intro-dismiss",
            pageKey = "menu_chrome",
            kind = "button",
            label = "Dismiss search help",
            classification = "action",
            actionKey = "set_nav_search_intro",
            historyMode = "none",
            help = "Dismisses the one-time settings-search introduction.",
            command = {
                kind = "button",
                historyMode = "none",
                set = function()
                    HideSearchIntro()
                    return true
                end,
            },
        }, "menu-chrome-lazy")
    end
    return HideSearchIntro
end
local function CreateNavBrand(parent)
    local brandIconFrame = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    brandIconFrame:SetSize(24, 24)
    brandIconFrame:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -8)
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
local function CreateNavSearchBox(parent)
    -- The visual template supplies a bright native search atlas that covers the
    -- dark MSUF input surface. Keep its keyboard scripts without its artwork.
    local search = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "InputBoxScriptTemplate"))
    search:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
    search:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, -40)
    search:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -12, -40)
    search:SetHeight(28)
    search:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 1) + 20)
    search:EnableMouse(true)
    search:SetAutoFocus(false)
    search:SetMaxLetters(60)
    search:SetTextInsets(6, 22, 0, 0)
    T.SkinEditBox(search)
    T.StyleFontString(search, T.colors.text, NAV_SEARCH_TEXT_BUMP)
    if T.CreateSuperellipseLayers then
        local fill, edge = T.CreateSuperellipseLayers(search, "_msuf2SearchEdit", 2, "BACKGROUND", "BORDER")
        search._msuf2RoundedEditFill = fill
        search._msuf2RoundedEditEdge = edge
        local c = T.colors.coreShadow or { 0.006, 0.016, 0.032 }
        search._msuf2RoundedEditColor = { c[1], c[2], c[3], 0.96 }
        if search._msuf2PaintEditBox then search:_msuf2PaintEditBox(false) end
    end
    local placeholder = search.Instructions
    if not (placeholder and placeholder.SetText and placeholder.SetPoint) then
        placeholder = PixelLayoutRegion(search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"))
    elseif placeholder.ClearAllPoints then
        placeholder:ClearAllPoints()
    end
    placeholder:SetPoint("LEFT", search, "LEFT", 8, 0)
    placeholder:SetPoint("RIGHT", search, "RIGHT", -24, 0)
    if placeholder.SetJustifyH then placeholder:SetJustifyH("LEFT") end
    if placeholder.SetJustifyV then placeholder:SetJustifyV("MIDDLE") end
    if placeholder.SetWordWrap then placeholder:SetWordWrap(false) end
    if placeholder.SetNonSpaceWrap then placeholder:SetNonSpaceWrap(false) end
    T.StyleFontString(placeholder, T.colors.searchPlaceholder or T.colors.muted, NAV_TEXT_BUMP)
    if placeholder.SetAlpha then placeholder:SetAlpha(0.94) end
    search._msuf2SearchPlaceholder = placeholder
    UpdateSearchPlaceholder(search)
    parent.searchBox = search
    return search
end
local function InstallNavSearchIntro(parent, search)
    local HideSearchIntro = InstallSearchIntroHider(parent)
    local function EnsureSearchIntro()
        local intro = parent._msuf2SearchIntro
        if intro then return intro end
        local introBg = T.colors.glassPopup or { 0.006, 0.016, 0.032, 0.980 }
        intro = T.Panel(parent, nil, introBg, T.colors.accent)
        T.ApplySurface(intro, { bg = introBg, border = T.colors.accent, glass = "popup" })
        intro:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -8)
        intro:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -8)
        intro:SetHeight(96)
        intro:SetFrameLevel(search:GetFrameLevel() + 6)
        intro:EnableMouse(true)
        intro:Hide()
        local title = NavFont(intro, "GameFontNormalSmall", "Search or ask a question", T.colors.text)
        title:SetPoint("TOPLEFT", intro, "TOPLEFT", 12, -12)
        title:SetPoint("TOPRIGHT", intro, "TOPRIGHT", -28, -12)
        title:SetJustifyH("LEFT")
        local body = NavFont(intro, "GameFontDisableSmall", "Try \"raid auras\" or \"how do I make text bigger?\"", T.colors.muted)
        body:SetPoint("TOPLEFT", intro, "TOPLEFT", 12, -32)
        body:SetPoint("TOPRIGHT", intro, "TOPRIGHT", -12, -32)
        body:SetWordWrap(true)
        body:SetJustifyH("LEFT")
        local foot = NavFont(intro, "GameFontDisableSmall", "Matches appear while you type. Enter opens the selected result.", T.colors.dim)
        foot:SetPoint("BOTTOMLEFT", intro, "BOTTOMLEFT", 12, 12)
        foot:SetPoint("BOTTOMRIGHT", intro, "BOTTOMRIGHT", -12, 12)
        foot:SetJustifyH("LEFT")
        local close = PixelLayoutRegion(CreateFrame("Button", nil, intro))
        close:SetSize(20, 20)
        close:SetPoint("TOPRIGHT", intro, "TOPRIGHT", -4, -4)
        local closeText = NavFont(close, "GameFontDisableSmall", "x", T.colors.dim)
        closeText:SetPoint("CENTER", close, "CENTER", 0, 0)
        close:SetScript("OnEnter", function() closeText:SetTextColor(1, 1, 1, 0.95) end)
        close:SetScript("OnLeave", function() T.StyleFontString(closeText, T.colors.dim, NAV_TEXT_BUMP) end)
        close:SetScript("OnClick", HideSearchIntro)
        if M.RegisterMenuChromeControl then
            M.RegisterMenuChromeControl(close, "search.intro-dismiss", "Dismiss search help", "action", {
                actionKey = "set_nav_search_intro",
                historyMode = "none",
                help = "Dismisses the one-time settings-search introduction.",
            })
        end
        parent._msuf2SearchIntro = intro
        return intro
    end
    local function ShowSearchIntro()
        if M.searchIntroSeen == true then return end
        local intro = EnsureSearchIntro()
        intro:Show()
        M.SetSearchIntroSeen(true, true)
        C_Timer.After(10, function()
            if intro and intro.Hide then intro:Hide() end
        end)
    end
    M.HideNavSearchIntro = HideSearchIntro
    M.ShowNavSearchIntro = ShowSearchIntro
    return HideSearchIntro, ShowSearchIntro
end
local function InstallNavSearchScripts(search, searchPalette, HideSearchIntro, ShowSearchIntro)
    local function SchedulePaletteQuery(searchBox, query)
        ScheduleSearchInputQuery(searchBox, query, false, function(latest)
            if searchPalette then searchPalette:Refresh(latest, false) end
        end)
        if searchPalette then searchPalette:Refresh(query, M.searchResultsPending == true) end
    end
    search:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then self:SetFocus() end
    end)
    search:HookScript("OnEditFocusGained", function(self)
        if self.HighlightText then self:HighlightText() end
        UpdateSearchPlaceholder(self)
        local query = TrimText(self:GetText() or "")
        if query == "" then
            if not (searchPalette and searchPalette:ShowRecent()) then ShowSearchIntro() end
        elseif searchPalette then
            SchedulePaletteQuery(self, query)
        end
    end)
    search:HookScript("OnEditFocusLost", function(self)
        if self.HighlightText then self:HighlightText(0, 0) end
        UpdateSearchPlaceholder(self)
        -- Leaving the field with matches on screen finishes that search too.
        local query = TrimText(self:GetText() or "")
        if query ~= "" and M.searchResultsQuery == query and #(M.searchResults or {}) > 0 then
            SearchBridge.RememberSearchQuery(query)
        end
    end)
    search:SetScript("OnTextChanged", function(self)
        UpdateSearchPlaceholder(self)
        if self._msuf2SearchInternal then return end
        local query = TrimText(self:GetText() or "")
        if query ~= "" then HideSearchIntro() end
        SchedulePaletteQuery(self, query)
        if query == "" and searchPalette and self:HasFocus() then searchPalette:ShowRecent() end
    end)
    search:SetScript("OnArrowPressed", function(_, key)
        if not searchPalette then return end
        if key == "UP" then searchPalette:MoveSelection(-1)
        elseif key == "DOWN" then searchPalette:MoveSelection(1) end
    end)
    search:SetScript("OnEnterPressed", function(self)
        HideSearchIntro()
        local query = TrimText(self:GetText() or "")
        if query == "" then
            if searchPalette and searchPalette:SubmitRecent() then return end
            self:ClearFocus()
            return
        end
        if searchPalette then searchPalette:Submit(query)
        else
            SearchBridge.RememberSearchQuery(query)
            RunSearchInputQuery(query, true)
        end
    end)
    search:SetScript("OnEscapePressed", function(self)
        HideSearchIntro()
        self._msuf2SearchInternal = true
        self:SetText("")
        self._msuf2SearchInternal = nil
        if searchPalette then searchPalette:Hide() end
        self:ClearFocus()
        BumpSearchInputSerial()
        RunSearchInputQuery("", true)
    end)
end
local function InstallNavSearchClear(parent, search, searchPalette, HideSearchIntro)
    local clear = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    clear:SetSize(16, 16)
    clear:SetFrameLevel(search:GetFrameLevel() + 1)
    clear:SetPoint("RIGHT", search, "RIGHT", -3, 0)
    local clearText = NavFont(clear, "GameFontDisableSmall", "x", T.colors.dim)
    clearText:SetPoint("CENTER", clear, "CENTER", 0, 0)
    clear:Hide()
    local function ClearSearchInput()
        HideSearchIntro()
        search._msuf2SearchInternal = true
        search:SetText("")
        search._msuf2SearchInternal = nil
        if searchPalette then searchPalette:Hide() end
        BumpSearchInputSerial()
        RunSearchInputQuery("", true)
        clear:Hide()
        search:SetFocus()
        return true
    end
    clear:SetScript("OnClick", ClearSearchInput)
    if M.RegisterMenuChromeControl then
        M.RegisterMenuChromeControl(clear, "search.clear", "Clear menu search", "action", {
            actionKey = "menu_search_clear",
            historyMode = "none",
            help = "Clears the current settings search.",
        })
    end
    search:HookScript("OnTextChanged", function(self)
        clear:SetShown(TrimText(self:GetText() or "") ~= "")
    end)
    parent:HookScript("OnHide", function()
        if searchPalette then searchPalette:Hide() end
    end)
end
local function InstallNavReflow(parent, listScroll, list, created)
    -- A group title without visible pages stays hidden: Combat and Interface
    -- without the Suite, or a group whose Suite addons are not installed.
    local groupHasPages = {}
    function parent:_msuf2NavReflow()
        M.RefreshNavIconVisibility()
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
            elseif item.kind == "header" then
                btn:Show()
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", list, "TOPLEFT", NAV_ITEM_X, y)
                ApplyNavHeaderVisual(btn, M.navHeaderState[item.id])
                y = y - NAV_BUTTON_STEP
            elseif item.kind == "history" then
                local frame = item.frame
                frame:Show()
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", list, "TOPLEFT", NAV_ITEM_X, y - 2)
                y = y - 66
            elseif item.kind == "page" and btn._msuf2NavHidden then
                btn:Hide()
            elseif not item.group or M.navHeaderState[item.group] ~= false then
                btn:Show()
                btn:ClearAllPoints()
                btn:SetPoint("TOPLEFT", list, "TOPLEFT", NAV_ITEM_X + (btn._msuf2NavIndent or 0), y)
                y = y - btn:GetHeight() - (NAV_BUTTON_STEP - NAV_BUTTON_H)
            else
                if btn then btn:Hide() end
                if item.frame then item.frame:Hide() end
            end
        end
        local contentH = max(abs(y) + 8, (listScroll.GetHeight and listScroll:GetHeight()) or 1)
        list:SetSize(NAV_W - NAV_SCROLL_GUTTER, contentH)
        if listScroll._msuf2RefreshScrollBar then listScroll:_msuf2RefreshScrollBar() end
        M.RefreshHistoryControls()
    end
end
local function CreateNavList(parent)
    local listScroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, parent))
    listScroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -76)
    listScroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -NAV_SCROLL_GUTTER, 8)
    local list = PixelLayoutRegion(CreateFrame("Frame", nil, listScroll))
    list:SetSize(NAV_W - NAV_SCROLL_GUTTER, 1)
    listScroll:SetScrollChild(list)
    parent._msuf2NavListScroll = listScroll
    parent._msuf2NavList = list
    T.StyleScrollFrame(listScroll, parent)
    local created = {}
    local navItems = CurrentNavItems()
    for i = 1, #navItems do
        local item = navItems[i]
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
            M.AddTooltip(row, NavTitleTooltip, nil, { hook = true })
            ApplyNavHeaderVisual(row, M.navHeaderState[id] ~= false)
            M.navTitles[id] = title
            created[#created + 1] = { kind = "title", id = id, frame = row }
        elseif item.header then
            local id = item.id or item.header
            if M.navHeaderState[id] == nil then M.navHeaderState[id] = item.defaultOpen ~= false end
            local btn = T.Button(list, item.header, NavItemWidth(0), NAV_BUTTON_H, NAV_HEADER_BUTTON)
            btn._msuf2NavHeaderId = id
            btn._msuf2RawLabel = item.header
            if btn._msuf2Label and btn._msuf2Label.SetFontObject and GameFontNormal then
                btn._msuf2Label:SetFontObject(GameFontNormal)
            end
            T.StyleFontString(btn._msuf2Label, T.colors.navHeaderText or T.colors.muted, NAV_TEXT_BUMP)
            btn._msuf2Label:ClearAllPoints()
            btn._msuf2Label:SetPoint("LEFT", 24, 0)
            btn._msuf2Label:SetPoint("RIGHT", -8, 0)
            btn._msuf2Label:SetJustifyH("LEFT")
            local arrow = PixelLayoutRegion(btn:CreateTexture(nil, "OVERLAY"))
            arrow:SetSize(10, 10)
            arrow:SetPoint("LEFT", btn, "LEFT", 5, 0)
            arrow:SetTexture(T.media.collapseArrow)
            btn._msuf2NavArrow = arrow
            btn:SetScript("OnClick", NavHeaderOnClick)
            if M.RegisterMenuChromeControl then
                M.RegisterMenuChromeControl(btn, "navigation.group." .. tostring(id), item.header, "ephemeral", {
                    kind = "toggle", historyMode = "none", help = "Expands or collapses this navigation group.",
                    command = {
                        kind = "toggle",
                        historyMode = "none",
                        get = function() return M.navHeaderState[id] == true end,
                        set = function(value)
                            local changed, _, open = M.SetNavHeaderOpen(id, value == true)
                            return changed and open == (value == true)
                        end,
                    },
                })
            end
            btn._msuf2SkipHistoryCheckpoint = true
            AttachNavMotion(btn)
            ApplyNavHeaderVisual(btn, M.navHeaderState[id])
            M.navHeaders[id] = btn
            created[#created + 1] = { kind = "header", id = id, button = btn }
        elseif item.key then
            local indent = item.group and NAV_ITEM_INDENT or 0
            local btn = CreateNavButton(list, item.key, item.label, indent, item.availability)
            if item.group then M.navGroupForKey[item.key] = item.group end
            created[#created + 1] = { kind = "page", group = item.group, button = btn }
            if item.key == "profiles" then created[#created + 1] = { kind = "history", frame = CreateHistoryControls(list) } end
        end
    end
    InstallNavReflow(parent, listScroll, list, created)
    FinalizeNavMotion(parent, list, created)
end
local function BuildNavRail(parent)
    M.EnsurePersistentMenuState()
    M.nav = parent
    M.navButtons = {}
    M.navHeaders = {}
    M.navTitles = {}
    M.navGroupForKey = {}
    M.navHeaderState = M.navHeaderState or {}
    CreateNavBrand(parent)
    local search = CreateNavSearchBox(parent)
    local searchPalette = M.CreateNavSearchPalette(parent, search)
    local HideSearchIntro, ShowSearchIntro = InstallNavSearchIntro(parent, search)
    InstallNavSearchScripts(search, searchPalette, HideSearchIntro, ShowSearchIntro)
    InstallNavSearchClear(parent, search, searchPalette, HideSearchIntro)
    CreateNavList(parent)
end
M.BuildNavRail = BuildNavRail
function M.RefreshAdvancedNavVisibility()
    if M.nav and M.nav._msuf2NavReflow then M.nav:_msuf2NavReflow() end
    if M.activeKey then M.UpdateNav(M.activeKey) end
end
