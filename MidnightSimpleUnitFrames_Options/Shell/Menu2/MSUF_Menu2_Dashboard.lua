-- Menu2 dashboard: builds dashboard panels, summaries, and launcher actions.
-- UI construction stays here; profile/runtime mutations route through shared Menu2 helpers.
local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/MSUF_Menu2_Dashboard.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local C_Timer = M.MenuTimer or C_Timer
local T = M.Theme
local W = M.Widgets

-- Menu2 dashboard page.
-- Builds the home overview, recovery panels, changelog preview, and quick actions. Dashboard
-- widgets should call workflow/page helpers; profile/runtime mutation stays outside this file.
local floor = math.floor
local max = math.max
local min = math.min
local CreateFrame = CreateFrame
local CreateColor = CreateColor

local NormalizeControlPath = M.NormalizeControlPath
local function DashboardMeta(semanticPath, classification, exact)
    local identity = table.concat({ "home", "dashboard", NormalizeControlPath(semanticPath) }, ".")
    local meta = {
        controlId = "menu2." .. identity,
        identityKey = identity,
        controlPath = identity:gsub("%.", "/"),
        pageKey = "home",
        classification = classification or "setting",
    }
    if meta.classification == "ephemeral" then meta.ephemeral = true end
    if type(exact) == "table" then
        for key, value in pairs(exact) do meta[key] = value end
    end
    local disclosure = semanticPath:find("^scaling%.") and "dashboardScalingOpen"
        or semanticPath:find("^display_recovery%.") and "dashboardRecoveryOpen"
        or semanticPath:find("^support%.") and "dashboardSupportOpen"
    if disclosure and not semanticPath:find("%.disclosure$") then
        meta.searchPrepareKind, meta.searchPrepareValue = "dashboardDisclosure", disclosure
        meta.prepareExactSearchTarget = function()
            M.SetMenuStateValue(disclosure, true)
            return true
        end
    end
    return meta
end
local RegisterDashboardControl = M.RegisterControlMetadata

local function DirectClamp(value, minValue, maxValue)
    value = tonumber(value) or minValue
    if value < minValue then return minValue end
    if value > maxValue then return maxValue end
    return value
end
local function DirectPercent(value, fallback)
    return math.floor(((tonumber(value) or fallback or 1) * 100) + 0.5)
end
local function DirectSnapPercent(value, minPercent, maxPercent, stepPercent)
    stepPercent = stepPercent or 1
    local percent = math.floor((tonumber(value) or 100) / stepPercent + 0.5) * stepPercent
    return DirectClamp(percent, minPercent, maxPercent)
end
local MENU_SCALE_REFERENCE = 0.80
local MENU_SCALE_MIN_PERCENT, MENU_SCALE_MAX_PERCENT, MENU_SCALE_STEP_PERCENT = 25, 200, 5
local MSUF_SCALE_MIN_PERCENT, MSUF_SCALE_MAX_PERCENT, MSUF_SCALE_STEP_PERCENT = 25, 200, 5
local function SavedMenuScale(g)
    local value = (g or M.GetGeneralDB()).slashMenuScale
    local minStored = MENU_SCALE_REFERENCE * (MENU_SCALE_MIN_PERCENT / 100)
    local maxStored = MENU_SCALE_REFERENCE * (MENU_SCALE_MAX_PERCENT / 100)
    local requested = DirectPercent(DirectClamp(tonumber(value) or MENU_SCALE_REFERENCE, minStored, maxStored) / MENU_SCALE_REFERENCE, 1)
    local limit = M.frame and M.frame._msuf2MenuScaleFitPercent
    return requested / 100, limit and limit < requested and limit or requested
end
local function MenuScaleStoredFromPercent(value)
    return (DirectSnapPercent(value, MENU_SCALE_MIN_PERCENT, MENU_SCALE_MAX_PERCENT, MENU_SCALE_STEP_PERCENT) / 100)
        * MENU_SCALE_REFERENCE
end
local function DirectCombatLocked()
    return M.IsConfigCombatLocked() == true
end
local function DirectRunSlash(message)
    local slash = SlashCmdList and SlashCmdList["MIDNIGHTSUF"]
    if type(slash) ~= "function" then return false end
    slash(message or "")
    return true
end
local function LoadedSuiteFactoryReset()
    return MSUF.SuiteLink.CanStageFactoryReset()
end

local function RunSuiteFactoryReset()
    if DirectCombatLocked() or not LoadedSuiteFactoryReset() or type(ReloadUI) ~= "function" then return false end
    local ok = MSUF.SuiteLink.StageFactoryReset()
    if not ok then return false end
    ReloadUI()
    return true
end

local function ShowFactoryResetConfirm(kind)
    if M.BlockCombatAction and M.BlockCombatAction() then return false end
    if kind == "suite" and not LoadedSuiteFactoryReset() then return false end
    local suiteReset = kind == "suite"
    local key = suiteReset and "MSUF2_SUITE_FACTORY_RESET_CONFIRM" or "MSUF2_FACTORY_RESET_CONFIRM"
    M.ShowPrompt(key, {
        text = M.Tr(suiteReset
            and "Factory reset MSUF Suite?\n\nAll Suite profiles and skin settings on this account will be deleted. MSUF settings stay intact. " ..
                "The UI will reload."
            or "Factory reset MSUF?\n\nAll MSUF profiles and settings on this account will be deleted. Suite profiles are kept, but the active " ..
                "Suite profile may follow MSUF back to Default. The UI will reload."),
        accept = M.Tr("Reset"),
        cancel = CANCEL or M.Tr("Cancel"),
        keepOpenOnAccept = true,
        onAccept = function()
            if M.BlockCombatAction and M.BlockCombatAction() then return end
            if suiteReset then
                RunSuiteFactoryReset()
            elseif M.StageFactoryReset() then
                ReloadUI()
            end
        end,
    })
    return true
end

--- Read-only view of the optional MSUF Suite: nil when the Suite is absent,
--- predates GetOverview or answers with anything but a table. Callers treat nil
--- as "not installed" and never promote the Suite then.
function M.GetSuiteOverview()
    local overview = MSUF.SuiteLink.GetOverview()
    return type(overview) == "table" and overview or nil
end

--- The Suite names its own module page; offer it only once this menu has the
--- page registered, so a stale key never lands the player on the Dashboard.
function M.GetSuiteModulesPageKey(overview)
    local pageKey = type(overview) == "table" and overview.pageKey or nil
    if type(pageKey) ~= "string" or pageKey == "" then return nil end
    return type(M.pages) == "table" and M.pages[pageKey] ~= nil and pageKey or nil
end

--- "MSUF Suite v1.2" when the Suite reports a version, "MSUF Suite" otherwise.
function M.FormatSuiteTitle(overview)
    local version = type(overview) == "table" and overview.version or nil
    if type(version) ~= "string" or version == "" then return M.Tr("MSUF Suite") end
    return M.Format("MSUF Suite %s", version:match("^%d") and ("v" .. version) or version)
end

local function ChangelogEntries(data)
    local entries = type(data) == "table" and data.entries
    if type(entries) == "table" and type(entries[1]) == "table" then return entries end
end

local function GetBundledChangelogEntries()
    -- Changelog data is bundled as static state. The dashboard renders it read-only and should
    -- tolerate older builds where no changelog table exists.
    local data = MSUF.MSUF_Changelog or MSUF.Require("MSUF_Changelog", FILE)
    return ChangelogEntries(data)
end
local function ThemeColor(name, fallback)
    local color = T and T.colors and T.colors[name]
    return color or fallback
end
local function CreateDashboardAccordionTone(header, arrow)
    local headerActiveBlue = ThemeColor("coreGlow", { 0.231, 0.510, 0.965, 1.00 })
    local headerActiveDeep = ThemeColor("coreBlue", { 0.141, 0.365, 0.741, 1.00 })
    local headerBg = W.CreateAccordionRoundedRegions(header, "BACKGROUND", 0)
    local headerActiveFrom = { headerActiveBlue[1], headerActiveBlue[2], headerActiveBlue[3], 0.62 }
    local headerActiveTo = { headerActiveDeep[1], headerActiveDeep[2], headerActiveDeep[3], 0.56 }
    local headerOpenHighlight = W.CreateAccordionOpenHighlight(header, headerActiveFrom, headerActiveTo)
    local PaintHeaderBorder = W.CreateAccordionBorder(header)
    local function Progress(value)
        if headerOpenHighlight.progress == value then return end
        if not headerOpenHighlight.progress or (headerOpenHighlight.progress == 1) ~= (value == 1) then
            headerBg:SetAlpha(value == 1 and 0 or 1)
        end
        headerOpenHighlight:SetProgress(value)
    end
    header:GetParent()._msuf2DisclosureProgress = Progress
    local function Refresh(open, hover)
        PaintHeaderBorder(open, hover)
        local headerSurface = ThemeColor("coreSurface", { 0.014, 0.038, 0.072, 1.00 })
        local headerRaised = ThemeColor("coreRaised", { 0.026, 0.070, 0.110, 1.00 })
        headerActiveBlue = ThemeColor("coreGlow", { 0.231, 0.510, 0.965, 1.00 })
        headerActiveDeep = ThemeColor("coreBlue", { 0.141, 0.365, 0.741, 1.00 })
        headerActiveFrom[1], headerActiveFrom[2], headerActiveFrom[3] = headerActiveBlue[1], headerActiveBlue[2], headerActiveBlue[3]
        headerActiveTo[1], headerActiveTo[2], headerActiveTo[3] = headerActiveDeep[1], headerActiveDeep[2], headerActiveDeep[3]
        if headerOpenHighlight.SetColors then headerOpenHighlight:SetColors(headerActiveFrom, headerActiveTo) end
        if not headerOpenHighlight.progress then Progress(open and 1 or 0) end
        T.ApplyCollapseVisual(arrow, nil, open, true)
        if open then arrow:SetVertexColor(1, 1, 1, 0.98) end
        local color = hover and headerRaised or headerSurface
        headerBg:SetColorTexture(color[1], color[2], color[3], hover and 0.78 or 0.58)
    end
    return Refresh
end
-- Disclosures keep their cached views; user clicks animate the expanded card
-- before a closing transition switches to the collapsed view.
local ToggleDashboardDisclosure
local function RawFont(parentFrame, template, text, color, bump, role)
    local fs = PixelLayoutRegion(parentFrame:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall"))
    if T.StyleFontString then
        T.StyleFontString(fs, color or T.colors.muted, bump or 0, role)
    elseif color and fs.SetTextColor then
        fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    end
    fs:SetText(tostring(text or ""))
    return fs
end
local function WordWrap(fs)
    if fs.SetWordWrap then fs:SetWordWrap(true) end
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
end
local function WrapLeft(fs, width)
    fs:SetWidth(width)
    fs:SetJustifyH("LEFT")
    WordWrap(fs)
    if fs.SetSpacing then fs:SetSpacing(3) end
end
local function StringHeight(fs)
    return max((fs.GetStringHeight and fs:GetStringHeight()) or 0, (fs.GetHeight and fs:GetHeight()) or 0)
end
--- Accordion header row (arrow, tone, title) shared by the changelog and the disclosures.
local function AccordionHead(parent, top, open, title)
    local head = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    head:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, top)
    head:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, top)
    head:SetHeight(44)
    local arrow = PixelLayoutRegion(head:CreateTexture(nil, "OVERLAY"))
    arrow:SetSize(10, 10)
    arrow:SetPoint("LEFT", head, "LEFT", 16, 0)
    arrow:SetTexture(T.media.collapseArrow)
    parent._msuf2DashboardArrow = arrow
    local PaintHeaderTone = CreateDashboardAccordionTone(head, arrow)
    PaintHeaderTone(open, false)
    local label = T.Font(head, "GameFontNormal", title, T.colors.text)
    label:SetPoint("LEFT", arrow, "RIGHT", 8, 0)
    return head, arrow, PaintHeaderTone, label
end
-- Release notes are long-form prose, so they run on the shared type roles (body/card/
-- section) with real line spacing instead of the smallest Blizzard template. Roles keep
-- the sizes identical at every UI and menu scale. The retained rows rewrap on resize.
local function FillChangelog(child, scrollW, entries)
    local rows = {}
    local bodyColor = { T.colors.text[1], T.colors.text[2], T.colors.text[3], 0.94 }
    local function AddText(text, fontObject, color, indent, gap, translate, role)
        local rawText = tostring(text or "")
        if translate then rawText = M.Tr(rawText) end
        local fs = RawFont(child, fontObject or "GameFontHighlightSmall", rawText, color or T.colors.muted, 0, role or "body")
        indent = indent or 0
        rows[#rows + 1] = { text = fs, indent = indent, gap = gap or 4 }
        return fs
    end
    local function AddBullet(value, dotColor, textColor)
        local text, link = M.GetChangelogBullet(value)
        dotColor = dotColor or T.colors.accent
        textColor = textColor or bodyColor
        local dot = PixelLayoutRegion(child:CreateTexture(nil, "ARTWORK"))
        dot:SetSize(5, 5)
        dot:SetColorTexture(dotColor[1], dotColor[2], dotColor[3], 0.95)
        if not link then
            AddText(text, "GameFontHighlightSmall", textColor, 22, 9, true, "body")
            rows[#rows].dot = dot
            return
        end
        local button = PixelLayoutRegion(CreateFrame("Button", nil, child))
        local fs = RawFont(button, "GameFontHighlightSmall", M.Tr(text), T.colors.accent2 or T.colors.warning, 0, "body")
        fs:SetPoint("TOPLEFT", button, "TOPLEFT", 0, 0)
        rows[#rows + 1] = { text = fs, button = button, dot = dot, indent = 22, gap = 9 }
        local PaintFeatureLink = T.StyleFeatureLink(button, fs) or nil
        button:SetScript("OnClick", function()
            if type(M.OpenChangelogMenuLink) == "function" then M.OpenChangelogMenuLink(link) end
        end)
        button:SetScript("OnEnter", function()
            if PaintFeatureLink then PaintFeatureLink(true) end
        end)
        button:SetScript("OnLeave", function()
            if PaintFeatureLink then PaintFeatureLink(false) end
        end)

    end
    for entryIndex = 1, min(#entries, 4) do
        local entry = entries[entryIndex]
        if type(entry) == "table" then
            local version = tostring(entry.version or "")
            local date = tostring(entry.date or "")
            local detail = type(entry.title) == "string" and entry.title ~= "" and entry.title or date
            local heading = detail ~= "" and (version .. " - " .. detail) or version
            if entryIndex > 1 then
                local rule = PixelLayoutRegion(child:CreateTexture(nil, "ARTWORK"))
                rule:SetHeight(1)
                rule:SetColorTexture(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.55)
                rows[#rows + 1] = { rule = rule }
            end
            AddText(heading, "GameFontNormal", T.colors.accent, 0, 10, false, "section")
            local sections = entry.sections
            if type(sections) == "table" then
                for sectionIndex = 1, #sections do
                    local section = sections[sectionIndex]
                    if type(section) == "table" and type(section.bullets) == "table" and #section.bullets > 0 then
                        local sectionTitle = tostring(section.title or "")
                        local isHighlights = sectionTitle == "Highlights"
                        AddText(sectionTitle, "GameFontNormalSmall", isHighlights and T.colors.accent or T.colors.accent2, 0, 7, true, "card")
                        if sectionIndex > 1 then rows[#rows].before = 8 end
                        for bulletIndex = 1, #section.bullets do
                            AddBullet(section.bullets[bulletIndex], isHighlights and T.colors.accent2 or nil, isHighlights and T.colors.text or nil)
                        end
                    end
                end
            end
        end
    end
    local function Layout(width)
        local y = 0
        child:SetWidth(width)
        for i = 1, #rows do
            local row = rows[i]
            if row.rule then
                row.rule:ClearAllPoints()
                row.rule:SetPoint("TOPLEFT", child, "TOPLEFT", 0, y - 10)
                row.rule:SetPoint("TOPRIGHT", child, "TOPRIGHT", -4, y - 10)
                y = y - 23
            else
                y = y - (row.before or 0)
                local anchor = row.button or row.text
                anchor:ClearAllPoints()
                anchor:SetPoint("TOPLEFT", child, "TOPLEFT", row.indent, y)
                if row.dot then
                    row.dot:ClearAllPoints()
                    row.dot:SetPoint("TOPLEFT", child, "TOPLEFT", 9, y - 6)
                end
                local textWidth = max(40, width - row.indent - (row.button and 10 or 4))
                WrapLeft(row.text, textWidth)
                local height = max(14, StringHeight(row.text))
                if row.button then row.button:SetSize(textWidth, height) end
                y = y - height - row.gap
            end
        end
        child:SetHeight(max(1, -y + 8))
    end
    Layout(scrollW)
    return Layout
end
local function BuildChangelogTabs(body, scroll, child, msufEntries, suiteEntries, ctx, top, bottom)
    local tabOptions = { history = false, noSearch = true }
    local msuf = T.StyleTabButton(T.Button(body, "MSUF Changelog", 120, 28, tabOptions))
    local suite = T.StyleTabButton(T.Button(body, "Suite Changelog", 120, 28, tabOptions))
    local current
    local function NewPane(entries)
        local pane = PixelLayoutRegion(CreateFrame("Frame", nil, child))
        pane:SetPoint("TOPLEFT")
        return { frame = pane, layout = FillChangelog(pane, child:GetWidth(), entries) }
    end
    local msufPane = NewPane(msufEntries)
    local suitePane
    local function LayoutNotes(width)
        child:SetWidth(width)
        current.layout(width)
        child:SetHeight(current.frame:GetHeight())
    end
    local function SelectPane(pane)
        if current == pane then return end
        if current then current.frame:Hide() end
        current = pane
        current.frame:Show()
        LayoutNotes(child:GetWidth())
        msuf:SetActive(pane == msufPane)
        suite:SetActive(pane == suitePane)
        scroll:SetVerticalScroll(0)
    end
    msuf:SetScript("OnClick", function() SelectPane(msufPane) end)
    suite:SetScript("OnClick", function()
        if not suitePane then suitePane = NewPane(suiteEntries) end
        SelectPane(suitePane)
    end)
    local function LayoutTabs()
        local msufW = T.MeasureTabWidth(msuf:GetText(), 120)
        local suiteW = T.MeasureTabWidth(suite:GetText(), 120)
        local stacked = msufW + suiteW + 10 > ctx.width - 44
        msuf:SetWidth(msufW)
        suite:SetWidth(suiteW)
        msuf:ClearAllPoints()
        suite:ClearAllPoints()
        msuf:SetPoint("TOPLEFT", body, "TOPLEFT", 16, top)
        suite:SetPoint("TOPLEFT", body, "TOPLEFT", stacked and 16 or 26 + msufW, stacked and top - 36 or top)
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 16, top - (stacked and 74 or 38))
        scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -36, bottom)
    end
    SelectPane(msufPane)
    LayoutTabs()
    ctx:AddResizeCallback(LayoutTabs)
    T.TrackTabLayout(body, LayoutTabs)
    return LayoutNotes
end

-- The header is built with the card; the release notes (up to four entries, the scroll and the tabs) are the returned
-- body builder, which ShowDashboardBody runs at the first open like the Scaling and Recovery bodies.
local function BuildDashboardChangelog(parent, opts, ctx)
    opts = opts or {}
    local msufEntries = GetBundledChangelogEntries()
    local top = opts.top or -130
    local headerH = 44
    local contentTop = top - headerH - 12
    local bottom = opts.bottom or 72
    local open = msufEntries and M.dashboardChangelogOpen == true
    local header, arrow, PaintHeaderTone, title = AccordionHead(parent, top, open, opts.title or "Changelog")
    title:SetPoint("RIGHT", header, "RIGHT", -94, 0)
    title:SetJustifyH("LEFT")
    local hint = T.Font(header, "GameFontDisableSmall", "", T.colors.muted, "caption")
    hint:SetPoint("RIGHT", header, "RIGHT", -16, 0)
    hint:SetJustifyH("RIGHT")
    if not msufEntries then
        header:EnableMouse(false)
        hint:SetText("")
        RawFont(parent, "GameFontHighlightSmall", M.Tr("No release notes bundled with this build."), T.colors.muted, 0, "body")
            :SetPoint("TOPLEFT", parent, "TOPLEFT", 16, top - headerH - 8)
        if arrow.SetVertexColor then arrow:SetVertexColor(T.colors.dim[1], T.colors.dim[2], T.colors.dim[3], 0.55) end
        parent._msuf2PaintDisclosure = PaintHeaderTone
        return
    end
    RegisterDashboardControl(header, DashboardMeta("changelog.disclosure", "ephemeral", {
        help = "Shows or hides the bundled MSUF release notes.",
    }), opts.title or "Changelog", "button")
    local function PaintHeader(isOpen, hover)
        PaintHeaderTone(isOpen, hover)
        hint:SetText(isOpen and "Hide" or "View")
    end
    parent._msuf2DashboardOpen, parent._msuf2PaintDisclosure = open, PaintHeader
    header:SetScript("OnClick", function()
        ToggleDashboardDisclosure("dashboardChangelogOpen")
        if M.dashboardChangelogOpen == true and M.MarkChangelogSeen then
            M.MarkChangelogSeen()
            if M.RefreshSeeNewFeaturesBadge then M.RefreshSeeNewFeaturesBadge() end
        end
    end)
    header:SetScript("OnEnter", function()
        PaintHeader(parent._msuf2DashboardOpen, true)
    end)
    header:SetScript("OnLeave", function()
        PaintHeader(parent._msuf2DashboardOpen)
    end)
    PaintHeader(open, false)
    return function(body)
        local scrollW = max(80, ctx.width - 72)
        local scroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, body))
        scroll:SetPoint("TOPLEFT", body, "TOPLEFT", 16, contentTop)
        scroll:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT", -36, bottom)
        local child = PixelLayoutRegion(CreateFrame("Frame", nil, scroll))
        child:SetSize(scrollW, 1)
        scroll:SetScrollChild(child)
        local suiteEntries = ChangelogEntries(MSUF.SuiteLink.GetChangelog())
        local layout
        if suiteEntries then
            layout = BuildChangelogTabs(body, scroll, child, msufEntries, suiteEntries, ctx, contentTop, bottom)
        else
            layout = FillChangelog(child, scrollW, msufEntries)
        end
        T.StyleScrollFrame(scroll, body)
        ctx:AddResizeCallback(function()
            local width = max(80, ctx.width - 72)
            if width ~= scrollW then
                scrollW = width
                layout(width)
            end
        end)
    end
end

-- The home page is assembled by Dashboard.Build from one stage per card. Stages
-- share one per-build `state` table (helpers, geometry, disclosure flags) and run
-- in the order the cards used to be built inline.
local Dashboard = {}
local DISCLOSURE_KEYS = { "dashboardChangelogOpen", "dashboardScalingOpen", "dashboardRecoveryOpen" }
local function AnchorCard(card, root, x, y)
    if card._msuf2DashboardTop == y then return end
    card._msuf2DashboardTop = y
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", root, "TOPLEFT", x, y)
    card:SetPoint("TOPRIGHT", root, "TOPRIGHT", -20, y)
end
local function LayoutDashboardMotion(state, moving)
    local top = state.changelogTop
    for i = 1, #DISCLOSURE_KEYS do
        local card = state.cards[DISCLOSURE_KEYS[i]]
        local height = card.open and card.height or 42
        local fraction = card.open and 1 or 0
        if moving and moving.card == card then
            height = max(42, min(card.height, moving.channels[1].value))
            fraction = (height - 42) / (card.height - 42)
        end
        card.frame._msuf2DashboardArrow:SetRotation(fraction * math.pi * 0.5)
        card.frame._msuf2DisclosureProgress(fraction)
        M.SetFrameHeightIfChanged(card.frame, height)
        AnchorCard(card.frame, state.root, state.x0, top)
        top = top - height - 10
    end
    AnchorCard(state.support, state.root, state.x0, top)
    -- A hidden cached view must restore its own size without resizing the page
    -- the player navigated to while the motion was running.
    local entry = state.ctx.entry
    local hiddenBuild = entry.hiddenBuild
    if not state.root:IsVisible() then entry.hiddenBuild = true end
    local height = math.abs(top - state.support:GetHeight()) + 42
    if state.ctx.entry.contentHeight ~= height then state.ctx:SetContentHeight(height) end
    entry.hiddenBuild = hiddenBuild
end
local function CreateDashboardBody(card)
    local body = PixelLayoutRegion(CreateFrame("Frame", nil, card.frame))
    body:SetPoint("TOPLEFT", card.frame, "TOPLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", card.frame, "TOPRIGHT", 0, 0)
    body:SetHeight(card.height)
    return body
end
local function ShowDashboardBody(card, shown)
    if shown and card.build then
        -- Keep the body's geometry fixed. Only the outer card clips during
        -- the fold, so its sliders and the changelog scroll do not resize.
        card.body = CreateDashboardBody(card)
        card.build(card.body)
        card.build = nil
    end
    if card.body then card.body:SetShown(shown) end
end
local function PaintDashboardDisclosure(card, open)
    card.open = open
    card.frame._msuf2DashboardOpen = open
    card.frame._msuf2PaintDisclosure(open, false)
    if card.frame._msuf2ClosedPill then card.frame._msuf2ClosedPill:SetShown(not open) end
end
local function PaintDashboardMotion(driver)
    if not driver.active then return end
    local state, card = driver.state, driver.card
    if driver:GetScript("OnUpdate") then
        LayoutDashboardMotion(state, driver)
        return
    end
    driver.active = nil
    ShowDashboardBody(card, card.open)
    card.frame:SetClipsChildren(card.clipped)
    LayoutDashboardMotion(state)
end
ToggleDashboardDisclosure = function(key)
    local entry = M.cache.home
    local state = entry and entry.wrapper._msuf2DashboardState
    if not state or not state.root:IsVisible() or M.BlockCombatAction() then return end
    local card, driver = state.cards[key], state.motion
    if driver and driver.active and driver.card ~= card then driver:Stop() end
    local open = not card.open
    M.SetMenuStateValue(key, open)
    PaintDashboardDisclosure(card, open)
    W.PlayMenuClickSound()
    if T.ReducedMotionEnabled() then
        if driver and driver.active then driver:Stop() end
        ShowDashboardBody(card, open)
        LayoutDashboardMotion(state)
        return
    end
    if not driver then
        driver = W.CreateLayoutMotion(state.root, PaintDashboardMotion)
        driver.state = state
        driver.channels[1] = { value = 0, velocity = 0, target = 0 }
        state.motion = driver
    end
    driver.card, driver.active = card, true
    driver.channels[1].value = card.frame:GetHeight()
    driver.channels[1].target = open and card.height or 42
    card.frame:SetClipsChildren(true)
    ShowDashboardBody(card, true)
    W.PlayLayoutMotion(driver)
    if driver.active then LayoutDashboardMotion(driver.state, driver) end
end
local function RegisterDashboardCard(state, key, frame, height, build)
    local card = { frame = frame, height = height, open = M[key] == true, clipped = frame:DoesClipChildren(), build = build }
    state.cards[key] = card
    ShowDashboardBody(card, card.open)
    return card
end
local function RefreshDashboardDisclosures(state)
    local changed
    for i = 1, #DISCLOSURE_KEYS do
        local key = DISCLOSURE_KEYS[i]
        local card, open = state.cards[key], M[key] == true
        if card.open ~= open then
            if state.motion and state.motion.active then state.motion:Stop() end
            PaintDashboardDisclosure(card, open)
            ShowDashboardBody(card, open)
            changed = true
        end
    end
    if changed then LayoutDashboardMotion(state) end
end
local function Card(parent, title, x, y, w, h, bg, border)
    bg = bg or T.colors.panel2
    border = border or T.colors.cardBorder or T.colors.borderSoft
    local card = T.Panel(parent, nil, bg, border)
    if T.ApplyMaterial then
        T.ApplyMaterial(card, { bg = bg, border = border, glass = "card", gradient = "card" })
    elseif T.ApplySurface then
        T.ApplySurface(card, "card")
    end
    card:SetSize(w, h)
    AnchorCard(card, parent, x, y)
    if title and title ~= "" then
        local label = T.Font(card, "GameFontNormal", title, T.colors.text)
        label:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -16)
        card._msuf2Title = label
    end
    return card
end
local function SetDashboardGradient(texture, orientation, from, to)
    if not texture then return end
    from = from or { 1, 1, 1, 0 }
    to = to or { 1, 1, 1, 1 }
    local fromA = from[4] or 1
    local toA = to[4] or 1
    local media = T and T.media
    local horizontal = (orientation or "HORIZONTAL") == "HORIZONTAL"
    local path
    local color
    if horizontal then
        path = (toA >= fromA) and (media and media.gradHRev) or (media and media.gradH)
        color = (toA >= fromA) and to or from
    else
        path = (fromA >= toA) and (media and media.gradV) or (media and media.gradVRev)
        color = (fromA >= toA) and from or to
    end
    if path and path ~= "" then
        texture:SetTexture(path)
        texture:SetTexCoord(0, 1, 0, 1)
        if texture.SetVertexColor then texture:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
    elseif texture.SetGradientAlpha then
        texture:SetTexture("Interface\\Buttons\\WHITE8X8")
        texture:SetGradientAlpha(orientation or "HORIZONTAL", from[1], from[2], from[3], fromA, to[1], to[2], to[3], toA)
    elseif texture.SetGradient and CreateColor then
        texture:SetTexture("Interface\\Buttons\\WHITE8X8")
        texture:SetGradient(orientation or "HORIZONTAL", CreateColor(from[1], from[2], from[3], fromA), CreateColor(to[1], to[2], to[3], toA))
    elseif texture.SetColorTexture then
        texture:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
    end
end
local function HeroLayer(card, sublevel, corner, orientation, from, fromA, to, toA)
    local layer = PixelLayoutRegion(card:CreateTexture(nil, "BACKGROUND", nil, sublevel))
    layer:SetPoint("TOPLEFT", card, "TOPLEFT", 2, -2)
    if corner == "TOPRIGHT" then
        layer:SetPoint("TOPRIGHT", card, "TOPRIGHT", -2, -2)
    else
        layer:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -2, 2)
    end
    SetDashboardGradient(layer, orientation, { from[1], from[2], from[3], fromA }, { to[1], to[2], to[3], toA })
    return layer
end
local function ApplyDashboardHeroGradient(card, h)
    if not (card and card.CreateTexture) or card._msuf2DashboardHeroGradient then return end
    card._msuf2DashboardHeroGradient = true
    local c = T.colors
    HeroLayer(card, 1, "BOTTOMRIGHT", "HORIZONTAL", c.coreShadow, 0, c.coreRaised, 0.12)
    HeroLayer(card, 2, "TOPRIGHT", "VERTICAL", c.coreBlue, 0.055, c.coreShadow, 0)
        :SetHeight(max(54, min(96, floor((h or 190) * 0.42))))
    HeroLayer(card, 3, "BOTTOMRIGHT", "HORIZONTAL", c.coreBlue, 0, c.coreBlue, 0.035)
end
local function AddTooltip(frame, title, text)
    return M.AddTooltip and M.AddTooltip(frame, title, text, {
        hook = true,
        titleAsLine = true,
        bodyColor = { 0.85, 0.85, 0.85 },
    }) or frame
end
local SKIN_BUTTON = { primary = "SkinPrimaryButton", success = "SkinSuccessButton", danger = "SkinDangerButton" }
local function Button(parent, text, x, y, w, h, onClick, skin, semanticPath, classification, exact, tip)
    local btn = T.Button(parent, text or "", w, h or 24)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    T.CenterButtonLabel(btn)
    local skinner = SKIN_BUTTON[skin] and T[SKIN_BUTTON[skin]]
    if skinner then skinner(btn) end
    if onClick then btn:SetScript("OnClick", onClick) end
    RegisterDashboardControl(btn, DashboardMeta(semanticPath, classification or "action", exact), text, "button")
    if tip then AddTooltip(btn, text, tip) end
    return btn
end
local function AnchorRight(frame, parent, inset, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -inset, y)
end
local function Kicker(parent, text, x, y, color)
    local fs = T.Font(parent, "GameFontDisableSmall", "", color or T.colors.accent)
    T.SetTranslatedText(fs, M.Tr(text or ""))
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 16, y or -16)
    return fs
end
local function Pill(parent, text, inset, y, w, color)
    local pill = T.Panel(parent, nil, T.colors.pillBaseSolid, T.colors.pillEdge)
    AnchorRight(pill, parent, inset, y)
    pill:SetSize(w or 82, 20)
    local label = T.Font(pill, "GameFontDisableSmall", text or "", color or T.colors.muted)
    label:SetPoint("CENTER", pill, "CENTER", 0, 0)
    label:SetJustifyH("CENTER")
    pill._msuf2Label = label
    return pill
end
--- Wrapped text label at an absolute offset of its parent (width and justify optional).
local function Label(parent, template, text, color, x, y, width, justify)
    local fs = T.Font(parent, template, text, color)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if width then fs:SetWidth(width) end
    if justify then fs:SetJustifyH(justify) end
    return fs
end
local ICON_DIR = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Masks\\"
local function CopyLink(title, url)
    MSUF.Require("MSUF_ShowCopyLink", FILE)(title, url)
end
local function RefreshDashboardEditModeButtonSafe() M.RefreshDashboardEditModeButton() end
local function RefreshMenuFramePrioritySafe() M.RefreshMenuFramePriority() end
local function RefreshDashboardFrameStatus()
    local f = M.frame
    if f and f.RefreshStatus then
        f:RefreshStatus()
    end
end
local function ToggleEditMode()
    local active = M.IsMSUFEditModeActive(true)
    if (not active) and M.IsEditModeCombatLocked(true) then
        M.BlockCombatAction()
        RefreshDashboardEditModeButtonSafe()
        RefreshDashboardFrameStatus()
        return
    end
    MSUF.Require("MSUF_SetMSUFEditModeDirect", FILE)(not active, not active and M.ActiveEditUnitKey() or nil)
    if not active and M.ParkMenuForEditMode() then return end
    RefreshMenuFramePrioritySafe()
    C_Timer.After(0, RefreshMenuFramePrioritySafe)
    RefreshDashboardEditModeButtonSafe()
    RefreshDashboardFrameStatus()
end
local function SetSliderValueSafe(slider, value)
    if not (slider and slider.SetValue) then return end
    slider._msuf2Refreshing = true
    slider:SetValue(value)
    if slider.editBox and slider._msuf2FormatValue then slider.editBox:SetText(slider._msuf2FormatValue(value)) end
    if slider._msuf2UpdateFill then slider:_msuf2UpdateFill() end
    slider._msuf2Refreshing = nil
end
local function HideSliderValueBox(slider)
    if slider then slider._msuf2HideValueBox = true end
    if slider and slider.editBox then slider.editBox:Hide() end
    if slider and slider._msuf2StepButtons then
        for i = 1, #slider._msuf2StepButtons do
            slider._msuf2StepButtons[i]:Hide()
        end
    end
end
local function EnablePercentWheel(slider, minPct, maxPct, stepPct)
    if not slider then return end
    slider:EnableMouseWheel(true)
    slider:SetScript("OnMouseWheel", function(self, delta)
        if not delta then return end
        local value = tonumber((self.GetValue and self:GetValue()) or 100) or 100
        value = value + ((delta > 0) and stepPct or -stepPct)
        self:SetValue(DirectSnapPercent(value, minPct, maxPct, stepPct))
    end)
end
local function PixelScale()
    local v = MSUF.Require("MSUF_GetPixelPerfectScale", FILE)()
    if tonumber(v) then return DirectClamp(v, 0.3, 1.5) end
    if type(GetPhysicalScreenSize) == "function" then
        local _, h = GetPhysicalScreenSize()
        h = tonumber(h)
        if h and h > 0 then return DirectClamp(768 / h, 0.3, 1.5) end
    end
    return 1
end
local function GlobalState()
    local g = M.GetGeneralDB()
    g.UIScale = (type(g.UIScale) == "table") and g.UIScale or { Enabled = false, Scale = 1 }
    local ui = g.UIScale
    ui.Enabled = ui.Enabled == true
    ui.Scale = DirectClamp(ui.Scale, 0.3, 1.5)
    return g, ui
end
--- The one way into the setup: the Suite's installer, or without it the frame setup of this menu.
function M.OpenSetup()
    if not MSUF.SuiteLink.CanOpenInstaller() then return M.OpenUnitFrameSetup() end
    if M.BlockCombatAction and M.BlockCombatAction() then return end
    if MSUF.SuiteLink.OpenInstaller() == true then
        if M.frame and M.frame:IsShown() then M.HideSlashMenuAndMinibar(M.frame) end
    elseif M.ShowStatusFeedback then
        M.ShowStatusFeedback(M.Tr("Suite Setup unavailable"), "danger", 1.4, true)
    end
end
-- One entry for new and existing installations. Resolve the installer on click.
function Dashboard.BuildSetupLauncher(state, mainTop)
    local root, x0, mainW = state.root, state.x0, state.mainW
    local setupW, homepageW, gap = 140, 206, 8
    local widths = { setupW, homepageW }
    local rowW = -gap
    for i = 1, #widths do rowW = rowW + widths[i] + gap end
    local wide = mainW >= rowW + 300
    -- Narrow cards put the buttons in rows under the title instead of beside it.
    local rows, used = 1, -gap
    for i = 1, #widths do
        if used > 0 and used + gap + widths[i] > mainW - 32 then rows, used = rows + 1, widths[i]
        else used = used + gap + widths[i] end
    end
    local launcherH = wide and 92 or (136 + (rows - 1) * 38)
    local launcher = Card(root, "", x0, mainTop, mainW, launcherH, T.colors.panel2, T.colors.borderSoft)
    Kicker(launcher, "Get started", 16, -14)
    local titleInset = wide and rowW + 32 or 16
    local titleText = "Pick a frame preset or start from a community profile"
    local title = Label(launcher, "GameFontNormal", titleText, T.colors.text, 16, -34,
        mainW - 16 - titleInset, "LEFT")
    title:SetPoint("TOPRIGHT", launcher, "TOPRIGHT", -titleInset, -34)
    T.SetTranslatedText(title, M.Tr(titleText))
    WordWrap(title)
    local actionY = wide and -31 or -88
    local help = MSUF.SuiteLink.CanOpenInstaller() and "Opens Suite Setup: profile, modules and UI scaling."
        or "Choose a preset for your unit frames, or keep your current profile."
    local setup = Button(launcher, "Setup", 16, actionY, setupW, 34, M.OpenSetup,
        nil, "dashboard.frame_presets", "ephemeral",
        { keywords = { "Frame presets", "Unit frame presets", "Choose a preset", "Frame setup", "Suite Setup", "Redo Suite Setup" },
          help = help }, help)
    local placed = { { setup, setupW } }
    local homepage = Button(launcher, "Check out MSUF Homepage", 16, actionY, homepageW, 34,
        function() CopyLink("MSUF Homepage", "https://msuf.dev/") end,
        nil, "guided_setup.homepage", "action",
        { actionKey = "copy_msuf_homepage_link",
          keywords = { "MSUF Homepage", "msuf.dev" },
          help = "Copy the link to the MSUF homepage." }, "Copy the link to the MSUF homepage.")
    placed[#placed + 1] = { homepage, homepageW }
    if wide then
        local right = 16
        for i = #placed, 1, -1 do
            AnchorRight(placed[i][1], launcher, right, actionY)
            right = right + placed[i][2] + gap
        end
    else
        local x, y = 16, actionY
        for i = 1, #placed do
            local button, width = placed[i][1], placed[i][2]
            if x > 16 and x - 16 + width > mainW - 32 then x, y = 16, y - 38 end
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", launcher, "TOPLEFT", x, y)
            x = x + width + gap
        end
    end
    local homepageIcon = PixelLayoutRegion(homepage:CreateTexture(nil, "OVERLAY", nil, 3))
    homepageIcon:SetTexture(MSUF.SuiteLink.IsLoaded() and [[Interface\AddOns\MSUF_Suite\Media\SuiteIcon.tga]] or T.media.logo)
    homepageIcon:SetSize(22, 22)
    homepageIcon:SetPoint("LEFT", homepage, "LEFT", 8, 0)
    if homepage._msuf2Label then
        homepage._msuf2Label:ClearAllPoints()
        homepage._msuf2Label:SetPoint("LEFT", homepageIcon, "RIGHT", 6, 0)
        homepage._msuf2Label:SetPoint("RIGHT", homepage, "RIGHT", -10, 0)
        homepage._msuf2Label:SetJustifyH("CENTER")
        WordWrap(homepage._msuf2Label)
    end
    return launcherH
end
--- The greeting card greets by the player's local time of day: morning from 5,
--- midday from 12, afternoon from 14, evening from 18 and night from 22 until 5.
--- Each greeting is one translated sentence with the character name in it.
local SEARCH_GREETINGS = {
    { from = 22, key = "Up late, %s?" },
    { from = 18, key = "Good evening, %s" },
    { from = 14, key = "Good afternoon, %s" },
    { from = 12, key = "Good day, %s" },
    { from = 5, key = "Good morning, %s" },
}

function Dashboard.SearchGreetingKey(hour)
    hour = tonumber(hour)
    if not hour then return nil end
    hour = floor(hour) % 24
    for index = 1, #SEARCH_GREETINGS do
        local greeting = SEARCH_GREETINGS[index]
        if hour >= greeting.from then return greeting.key end
    end
    return SEARCH_GREETINGS[1].key
end

local function LocalHour()
    return type(date) == "function" and tonumber(date("%H")) or nil
end

function Dashboard.SearchGreeting(hour)
    local key = Dashboard.SearchGreetingKey(hour or LocalHour())
    local playerName = M.PlayerDisplayName
    local name = type(playerName) == "function" and playerName() or nil
    if not key or type(name) ~= "string" or name == "" then return M.Tr("Find settings and help") end
    return M.Format(key, name)
end

--- The search lives in the window header now; the card keeps the greeting.
function Dashboard.BuildSearchHero(state, mainTop, ctx)
    local mainW = state.mainW
    local heroH = 76
    local hero = Card(state.root, "", state.x0, mainTop, mainW, heroH, T.colors.glassHost, T.colors.cardBorder)
    ApplyDashboardHeroGradient(hero, heroH)
    Kicker(hero, "MSUF", 22, -20)
    local title = Label(hero, "GameFontNormalLarge", "", T.colors.text, 22, -42, mainW - 44, "LEFT")
    hero._msuf2SearchGreeting = title
    local function RefreshGreeting() T.SetTranslatedText(title, Dashboard.SearchGreeting()) end
    RefreshGreeting()
    if ctx and ctx.AddRefresher then ctx:AddRefresher(RefreshGreeting) end
    return heroH
end
--- Compact MSUF Suite card between the greeting card and the collapsed cards.
--- It is built only while the Suite reports an overview, so nothing is promoted
--- when the Suite is not installed. Returns its height, 0 when there is no card.
function Dashboard.BuildSuiteCard(state, ctx, top)
    local overview = M.GetSuiteOverview()
    if not overview then return 0 end
    local root, x0, mainW = state.root, state.x0, state.mainW
    local pageKey = M.GetSuiteModulesPageKey(overview)
    local openW = 170
    local stacked = pageKey and mainW < 458
    local right = pageKey and not stacked and (openW + 32) or 16
    local textW = mainW - 16 - right
    local card = Card(root, "", x0, top, mainW, 100, T.colors.panel2, T.colors.borderSoft)
    Kicker(card, "MSUF Suite", 16, -14)
    local title = Label(card, "GameFontNormal", "", T.colors.text, 16, -34, textW, "LEFT")
    local status = Label(card, "GameFontHighlightSmall", "", T.colors.ok or T.colors.accent, 16, -56, textW, "LEFT")
    local about = W.Text(card, "Optional modules beyond unit frames: action bars, bags, chat, minimap and more.", 16, -74, textW, T.colors.muted)
    title:SetPoint("TOPRIGHT", card, "TOPRIGHT", -right, -34)
    status:SetPoint("TOPRIGHT", card, "TOPRIGHT", -right, -56)
    about:SetPoint("TOPRIGHT", card, "TOPRIGHT", -right, -74)
    WordWrap(about)
    local modules
    if pageKey then
        modules = Button(card, "Open Suite Modules", 16, -34, openW, 28, function()
            if M.BlockCombatAction and M.BlockCombatAction() then return end
            M.SelectPage(pageKey)
        end, "primary", "suite.open_modules", "navigation",
            { navigationKey = pageKey, help = "Shows the Suite page that switches each optional module on or off." },
            "Shows the Suite page that switches each optional module on or off.")
        if not stacked then AnchorRight(modules, card, 16, -34) end
    end
    local function Layout(width)
        about:SetWidth(width - 16 - right)
        local textBottom = 74 + max(12, StringHeight(about))
        local height = max(100, textBottom + (stacked and 54 or 16))
        if stacked then
            modules:ClearAllPoints()
            modules:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -(textBottom + 12))
        end
        card:SetHeight(height)
        return height
    end
    state.layoutSuiteCard = Layout
    local function Refresh()
        local live = M.GetSuiteOverview() or overview
        title:SetText(M.FormatSuiteTitle(live))
        local total, enabled = tonumber(live.total), tonumber(live.enabled)
        status:SetText((total and enabled) and M.Format("%d of %d modules on", floor(enabled), floor(total)) or "")
    end
    Refresh()
    M.TrackRefresh(ctx, Refresh)
    return Layout(mainW)
end
local function DashboardDisclosure(parent, title, open, stateKey, width, fillPills, semanticPath)
    local head, _, PaintHeaderTone = AccordionHead(parent, 0, open, title)
    if type(fillPills) == "function" then fillPills(head, width) end
    parent._msuf2DashboardOpen, parent._msuf2PaintDisclosure = open, PaintHeaderTone
    head:SetScript("OnClick", function()
        ToggleDashboardDisclosure(stateKey)
    end)
    head:SetScript("OnEnter", function()
        PaintHeaderTone(parent._msuf2DashboardOpen, true)
    end)
    head:SetScript("OnLeave", function()
        PaintHeaderTone(parent._msuf2DashboardOpen, false)
    end)
    RegisterDashboardControl(head, DashboardMeta(semanticPath, "ephemeral", {
        help = M.Format("Shows or hides the %s dashboard section.", tostring(title)),
    }), title, "button")
    return head
end
function Dashboard.ResolveCardStack(state, featureBlockBottom)
    local layoutW = state.layoutW
    local recoveryW = layoutW
    local recoveryOpen = M.dashboardRecoveryOpen == true
    local hasSuiteReset = LoadedSuiteFactoryReset()
    -- The reset buttons move together to a second row when the first row
    -- cannot hold both without colliding with Print Help.
    local recoveryWrap = recoveryW < (hasSuiteReset and 590 or 420)
    local recoveryStacked = hasSuiteReset and recoveryW < 352
    local recoveryH = recoveryStacked and 186 or (recoveryWrap and 154 or 122)
    local changelogOpen = M.dashboardChangelogOpen == true
    local scalingOpen = M.dashboardScalingOpen == true
    local scalingColumns = (recoveryW >= 960) and 3 or ((recoveryW >= 680) and 2 or 1)
    local scalingH = (scalingColumns == 3) and 250 or ((scalingColumns == 2) and 382 or 548)
    --- Card order top to bottom: Changelog, Scaling, Display and recovery, Support. The
    --- cards are still built in their old order below, so the whole top chain has to be
    --- resolved here where every height is known.
    local changelogTop = featureBlockBottom - 16
    local scalingTop = changelogTop - (changelogOpen and 420 or 42) - 10
    local recoveryTop = scalingTop - (scalingOpen and scalingH or 42) - 10
    local supportTop = recoveryTop - (recoveryOpen and recoveryH or 42) - 10
    state.recoveryW, state.recoveryOpen, state.recoveryWrap, state.recoveryH, state.hasSuiteReset, state.recoveryStacked =
        recoveryW, recoveryOpen, recoveryWrap, recoveryH, hasSuiteReset, recoveryStacked
    state.changelogOpen, state.scalingOpen, state.scalingColumns, state.scalingH =
        changelogOpen, scalingOpen, scalingColumns, scalingH
    state.changelogTop, state.scalingTop, state.recoveryTop, state.supportTop = changelogTop, scalingTop, recoveryTop, supportTop
end
local function FeedbackUnless(ok, text)
    if not ok and M.ShowStatusFeedback then M.ShowStatusFeedback(M.Tr(text), "danger", 1.4, true) end
end
function Dashboard.BuildRecoveryBody(state, recovery)
    local recoveryW = state.ctx.width - state.x0
    local recoveryWrap = state.recoveryWrap
    W.Text(recovery, state.hasSuiteReset and "Fix positions, print help, or reset MSUF or Suite."
        or "Fix positions, print help, or reset MSUF.", 16, -60, recoveryW - 32, T.colors.muted)
    -- The reset bypasses the menu history, so it asks first. /msuf reset asks in chat instead; after this prompt
    -- the button runs the reset itself.
    Button(recovery, "Reset positions", 16, -94, 118, 22, function()
        if M.BlockCombatAction and M.BlockCombatAction() then return end
        M.ShowPrompt("MSUF2_RESET_POSITIONS_CONFIRM", {
            text = M.Tr("Reset positions, sizes, anchors and text display for supported unit frames? Pet target will be "
                .. "turned off. Other frames keep their on/off settings.\n\nThis cannot be undone."),
            accept = M.Tr("Reset"),
            cancel = CANCEL or M.Tr("Cancel"),
            onAccept = function()
                if M.BlockCombatAction and M.BlockCombatAction() then return end
                MSUF.SlashCommands.ResetPositions()
            end,
        })
    end, "primary", "display_recovery.reset_positions", nil, { confirmRequired = true },
        "Resets the position, size, anchors and text display of supported unit frames. Pet target is turned "
            .. "off. Other frames keep their on/off settings.")
    local factoryY = recoveryWrap and -126 or -94
    --- "all" includes the diagnostic commands: someone who opened this card
    --- is usually troubleshooting and wants the complete list, not a subset.
    Button(recovery, "Print help", 146, -94, 86, 22, function()
        FeedbackUnless(DirectRunSlash("help all"), "Help unavailable")
    end, nil, "display_recovery.print_help", nil, nil, "Lists every MSUF slash command in chat, diagnostics included.")
    local msufReset = Button(recovery, "MSUF Factory Reset", 16, factoryY, 156, 22, function()
        FeedbackUnless(ShowFactoryResetConfirm("msuf"), "Reset unavailable")
    end, "danger", "display_recovery.factory_reset_all", "action", { confirmRequired = true },
        "Deletes all MSUF profiles and settings after confirmation. Suite profiles are kept.")
    if not recoveryWrap then AnchorRight(msufReset, recovery, state.hasSuiteReset and 180 or 12, factoryY) end
    if state.hasSuiteReset then
        local suiteX = state.recoveryStacked and 16 or 180
        local suiteY = state.recoveryStacked and -158 or factoryY
        local suiteReset = Button(recovery, "Suite Factory Reset", suiteX, suiteY, 156, 22, function()
            FeedbackUnless(ShowFactoryResetConfirm("suite"), "Reset unavailable")
        end, "danger", "display_recovery.suite_factory_reset", "action", { confirmRequired = true },
            "Deletes all Suite profiles and skin settings after confirmation. MSUF data stays intact.")
        if not recoveryWrap then AnchorRight(suiteReset, recovery, 12, suiteY) end
    elseif recoveryWrap then
        W.Text(recovery, "Factory reset affects every MSUF setting.", 160, -128, recoveryW - 176, T.colors.muted)
    end
end
function Dashboard.BuildRecoveryCard(state)
    local width, height, open = state.recoveryW, state.recoveryH, state.recoveryOpen
    local recovery = Card(state.root, "", state.x0, state.recoveryTop, width, open and height or 42)
    DashboardDisclosure(recovery, "Display and recovery", open, "dashboardRecoveryOpen", width, function(head)
        if width >= 520 then
            local pill = Pill(head, "Factory reset hidden", 14, -11, 110, T.colors.accent2)
            pill:SetShown(not open)
            recovery._msuf2ClosedPill = pill
        end
    end, "display_recovery.disclosure")
    RegisterDashboardCard(state, "dashboardRecoveryOpen", recovery, height, function(body)
        Dashboard.BuildRecoveryBody(state, body)
    end)
end
function M.ApplyUnitFrameScaleSetting(scale)
    M.GetGeneralDB().msufUiScale = scale
    MSUF.Require("MSUF_ApplyMsufScale", FILE)(scale)
    if M.RequestGeneralDomains then
        M.RequestGeneralDomains("MSUF2_DASH_MSUF_SCALE", { preview = true, applyAll = false, notify = false })
    end
end

local function RefreshMenuScalePill(pills, appliedPct)
    if pills and pills[2] then T.SetTranslatedText(pills[2], M.Format("Menu %d%%", appliedPct)) end
end
local function RefreshGlobalScalePill(pills, ui)
    if not (pills and pills[1]) then return end
    local uiValue = ui.Enabled and M.Format("%d%%", DirectPercent(ui.Scale, 1)) or M.Tr("Off")
    T.SetTranslatedText(pills[1], M.Format("UI %s", uiValue))
end
local function RefreshScalePills(state)
    local pills = state.scalePills
    if not pills then return end
    local g, ui = GlobalState()
    RefreshGlobalScalePill(pills, ui)
    if pills[2] then
        local _, appliedPct = SavedMenuScale(g)
        RefreshMenuScalePill(pills, appliedPct)
    end
    T.SetTranslatedText(pills[3], M.Format("Frames %d%%", DirectPercent(g.msufUiScale, 1)))
end
function M.RefreshDashboardMenuScale(g, displayOnly)
    local entry = M.cache and M.cache.home
    local wrapper = entry and entry.wrapper
    local state = wrapper and wrapper._msuf2DashboardState
    if not state or not wrapper:IsShown() then return end
    local saved, appliedPct = SavedMenuScale(g)
    RefreshMenuScalePill(state.scalePills, appliedPct)
    if state.refreshMenuScale then state.refreshMenuScale(saved, appliedPct, displayOnly) end
end
function Dashboard.BuildScalingCard(state, ctx)
    local recoveryW, scalingOpen = state.recoveryW, state.scalingOpen
    local scaling = Card(state.root, "", state.x0, state.scalingTop, recoveryW, scalingOpen and state.scalingH or 42)
    DashboardDisclosure(scaling, "Scaling", scalingOpen, "dashboardScalingOpen", recoveryW, function(scaleHead)
        local standalone = not MSUF.SuiteLink.IsLoaded()
        if recoveryW < 520 and not standalone then return end
        local frames = Pill(scaleHead, "", 14, -11, 84, standalone and T.colors.accent or nil)
        state.scalePills = { [3] = frames._msuf2Label }
        local uiPill, menuPill
        if recoveryW >= 520 then
            uiPill = Pill(scaleHead, "", 186, -11, 64)
            menuPill = Pill(scaleHead, "", 104, -11, 76)
            state.scalePills[1], state.scalePills[2] = uiPill._msuf2Label, menuPill._msuf2Label
        end
        if standalone then
            local button = PixelLayoutRegion(CreateFrame("Button", nil, frames))
            button:SetAllPoints(frames)
            button:SetScript("OnClick", function()
                local target = DashboardMeta("scaling.msuf_frames.percent", "setting")
                M.SearchBridge.OpenSearchTarget("home", "MSUF Frame Scale", nil, nil,
                    { state = { dashboardScalingOpen = true } }, target)
            end)
        end
        RefreshScalePills(state)
        M.TrackRefresh(ctx, function() RefreshScalePills(state) end)
    end, "scaling.disclosure")
    RegisterDashboardCard(state, "dashboardScalingOpen", scaling, state.scalingH, function(body)
        Dashboard.BuildScalingColumns(state, ctx, body)
    end)
end
--- One scale column: help line, status line, percent slider and an Apply / Revert pair.
--- `spec` names the paths and bounds, the shared `pending` table with the column's `key`
--- (and `enableKey` for the global on/off choice), and either selected() -> selected on,
--- selected scale, applied on, applied scale (the global column) or saved() -> requested scale,
--- optional displayed percent and current() -> scale (the percent columns); apply(); revert(). `presets` ({ text, dx,
--- width, key, run }) and `extra(column, buttonsTop, Refresh)` add the global column's own buttons.
--- The refresh and the drag hook read and write those directly: a slider drag step makes
--- no call through a spec wrapper.
local function BuildScaleColumn(scaling, colW, spec)
    local column = PixelLayoutRegion(CreateFrame("Frame", nil, scaling))
    column:SetHeight(146)
    local minPct, maxPct, stepPct = spec.minPct, spec.maxPct, spec.stepPct
    local help = W.Text(column, spec.help, 0, -20, colW, T.colors.muted)
    local status = W.Text(column, "", 0, -40, colW, T.colors.muted)
    local slider = W.Slider(column, spec.label, minPct, maxPct, stepPct, colW)
    slider:HookScript("OnShow", HideSliderValueBox)
    slider:ClearAllPoints()
    slider:SetPoint("TOPLEFT", column, "TOPLEFT", 0, -64)
    local title = slider._msuf2Title
    if title then
        title:ClearAllPoints()
        title:SetPoint("TOPLEFT", column, "TOPLEFT", 0, 0)
        T.StyleFontString(title, T.colors.text, 3)
    end
    local function Layout(width, gap)
        column:ClearAllPoints()
        column:SetPoint("TOPLEFT", scaling, "TOPLEFT", 16 + spec.index * (width + gap), spec.top)
        column:SetWidth(width)
        help:SetWidth(width)
        status:SetWidth(width)
        if slider._msuf2SetLayoutWidth then slider:_msuf2SetLayoutWidth(width) end
        HideSliderValueBox(slider)
        if title then title:SetWidth(width) end
    end
    EnablePercentWheel(slider, minPct, maxPct, stepPct)
    RegisterDashboardControl(slider, DashboardMeta(spec.semanticPath .. ".percent", spec.settingKey and "setting" or "ephemeral", {
        help = "Selects a pending scale percentage; use Apply to commit it.",
        settingKey = spec.settingKey,
    }), spec.label, "slider")
    local apply, revert
    local selected, savedScale, currentScale = spec.selected, spec.saved, spec.current
    local pending, pendingKey, enableKey = spec.pending, spec.key, spec.enableKey
    local function Refresh(saved, appliedPct, displayOnly)
        local text, percent, changed
        if selected then
            local selectedEnabled, selectedScale, appliedEnabled, appliedValue = selected()
            local appliedText = appliedEnabled and (DirectPercent(appliedValue, 1) .. "%") or M.Tr("Off")
            local selectedText = selectedEnabled and (DirectPercent(selectedScale, 1) .. "%") or M.Tr("Off")
            text, percent = M.Format("Applied: %s   Selected: %s", appliedText, selectedText), selectedScale * 100
            changed = (selectedEnabled ~= appliedEnabled) or math.abs(selectedScale - appliedValue) > 0.001
        else
            if not saved then saved, appliedPct = savedScale() end
            local current = currentScale(saved)
            text = M.Format("Applied: %d%%  Selected: %d%%", appliedPct or DirectPercent(saved, 1), DirectPercent(current, 1))
            percent, changed = current * 100, math.abs(saved - current) > 0.001
        end
        T.SetTranslatedText(status, text)
        if displayOnly then return end
        if not changed then
            pending[pendingKey] = nil
            if enableKey then pending[enableKey] = nil end
        end
        SetSliderValueSafe(slider, DirectSnapPercent(percent, minPct, maxPct, stepPct))
        if apply then
            if changed then apply:Enable() else apply:Disable() end
            if apply.SetActive then apply:SetActive(changed) end
        end
        if revert then
            if changed then revert:Enable() else revert:Disable() end
        end
    end
    slider:HookScript("OnValueChanged", function(self, value)
        if self._msuf2Refreshing then return end
        local pct = DirectSnapPercent(value, minPct, maxPct, stepPct)
        if pct ~= value then SetSliderValueSafe(self, pct) end
        if enableKey then pending[enableKey] = true end
        pending[pendingKey] = DirectClamp(pct / 100, minPct / 100, maxPct / 100)
        Refresh()
    end)
    local presets = spec.presets or {}
    for i = 1, #presets do
        local preset = presets[i]
        Button(column, preset[1], preset[2], -100, preset[3], 20, function()
            preset[5]()
            Refresh()
        end, nil, spec.semanticPath .. ".preset." .. preset[4])
    end
    local buttonsTop = #presets > 0 and -126 or -100
    apply = Button(column, "Apply", 0, buttonsTop, 72, 20, function()
        spec.apply()
        Refresh()
    end, "primary", spec.semanticPath .. ".apply")
    revert = Button(column, "Revert", 82, buttonsTop, 72, 20, function()
        spec.revert()
        Refresh()
    end, nil, spec.semanticPath .. ".revert_pending", "ephemeral")
    if spec.extra then spec.extra(column, buttonsTop, Refresh) end
    return Refresh, Layout
end
function Dashboard.BuildScalingColumns(state, ctx, scaling)
    local recoveryW, scalingColumns = state.recoveryW, state.scalingColumns
    local description = W.Text(scaling, "Use sliders for exact scale changes. Apply commits the selected value; Revert returns to the active " ..
        "value.", 16, -60, recoveryW - 32, T.colors.muted)
    description:SetPoint("TOPRIGHT", scaling, "TOPRIGHT", -16, -60)
    -- The selections not applied yet: globalEnabled, global, msuf and menu.
    local pending = {}
    local colGap = 24
    local function ColumnWidth(width)
        return floor((width - 32 - colGap * (scalingColumns - 1)) / scalingColumns)
    end
    local colW = ColumnWidth(recoveryW)
    local msufIndex = scalingColumns >= 2 and 1 or 0
    local msufTop = scalingColumns >= 2 and -94 or -242
    local menuIndex = scalingColumns == 3 and 2 or 0
    local menuTop = (scalingColumns == 3) and -94 or ((scalingColumns == 2) and -242 or -390)
    local function SelectedGlobalScale()
        local _, ui = GlobalState()
        local enabled, appliedScale = ui.Enabled, DirectClamp(ui.Scale, 0.3, 1.5)
        local selectedEnabled = pending.globalEnabled
        if selectedEnabled == nil then selectedEnabled = enabled end
        return selectedEnabled, DirectClamp(pending.global or appliedScale, 0.3, 1.5), enabled, appliedScale
    end
    local function AppliedMsufScale()
        return DirectClamp(tonumber(M.GetGeneralDB().msufUiScale) or 1, 0.25, 2.0)
    end
    local function PendingMsufScale()
        return DirectClamp(pending.msuf or AppliedMsufScale(), 0.25, 2.0)
    end
    local function PendingMenuScale(saved)
        return DirectClamp(pending.menu or saved or SavedMenuScale(), MENU_SCALE_MIN_PERCENT / 100, MENU_SCALE_MAX_PERCENT / 100)
    end
    local function ApplyGlobalScale(enabled, value, preset)
        local dbScale, ui = GlobalState()
        ui.Enabled = enabled == true
        ui.Scale = DirectClamp(value or ui.Scale, 0.3, 1.5)
        dbScale.globalUiScalePreset = preset or (ui.Enabled and "custom" or "auto")
        dbScale.globalUiScaleValue = ui.Enabled and ui.Scale or nil
        pending.globalEnabled, pending.global = nil, nil
        local layoutVersion = M._msuf2LayoutVersion
        if ui.Enabled then
            local setScale = MSUF.Optional("MSUF_SetGlobalUiScale")
            if type(setScale) == "function" then setScale(ui.Scale, true) end
        else
            MSUF.Require("MSUF_ResetGlobalUiScale", FILE)(true)
        end
        if M.RequestGeneralDomains then M.RequestGeneralDomains("MSUF2_DASH_GLOBAL_SCALE", { preview = true, applyAll = false }) end
        -- A synchronous resize already refreshed the whole card.
        if M._msuf2LayoutVersion == layoutVersion then RefreshGlobalScalePill(state.scalePills, ui) end
    end
    local RefreshGlobalScale, LayoutGlobalScale = BuildScaleColumn(scaling, colW, {
        index = 0, top = -94, label = "Global UI Scale", settingKey = "general.globalUiScale",
        help = "Changes the global WoW UI scale through MSUF presets.",
        semanticPath = "scaling.global_ui", minPct = 30, maxPct = 150, stepPct = 1,
        pending = pending, key = "global", enableKey = "globalEnabled", selected = SelectedGlobalScale,
        apply = function()
            local selectedEnabled, selectedScale = SelectedGlobalScale()
            ApplyGlobalScale(selectedEnabled, selectedScale, selectedEnabled and "custom" or "auto")
        end,
        revert = function() pending.globalEnabled, pending.global = nil, nil end,
        presets = {
            { "1080p", 0, 52, "1080p", function() ApplyGlobalScale(true, 768 / 1080, "1080p") end },
            { "1440p", 60, 52, "1440p", function() ApplyGlobalScale(true, 768 / 1440, "1440p") end },
            { "4K", 120, 42, "4k", function() ApplyGlobalScale(true, 768 / 2160, "4k") end },
            { "Pixel", 170, 52, "pixel", function() ApplyGlobalScale(true, PixelScale(), "pixel") end },
        },
        extra = function(column, buttonsTop, Refresh)
            Button(column, "Off", 164, buttonsTop, 52, 20, function()
                pending.globalEnabled = false
                Refresh()
            end, nil, "scaling.global_ui.select_off", "ephemeral")
        end,
    })
    local RefreshMsufScale, LayoutMsufScale = BuildScaleColumn(scaling, colW, {
        index = msufIndex, top = msufTop, label = "MSUF Frame Scale", settingKey = "general.msufUiScale", help = "Changes the actual MSUF unit frames in-game.",
        semanticPath = "scaling.msuf_frames",
        minPct = MSUF_SCALE_MIN_PERCENT, maxPct = MSUF_SCALE_MAX_PERCENT, stepPct = MSUF_SCALE_STEP_PERCENT,
        pending = pending, key = "msuf", saved = AppliedMsufScale, current = PendingMsufScale,
        revert = function() pending.msuf = nil end,
        apply = function()
            local scaleValue = PendingMsufScale()
            pending.msuf = nil
            M.ApplyUnitFrameScaleSetting(scaleValue)
            RefreshScalePills(state)
        end,
    })
    local RefreshMenuScale, LayoutMenuScale = BuildScaleColumn(scaling, colW, {
        index = menuIndex, top = menuTop, label = "MSUF Menu Scale", settingKey = "general.slashMenuScale",
        help = "Changes this configuration menu window (also in the bottom-right footer).",
        semanticPath = "scaling.menu",
        minPct = MENU_SCALE_MIN_PERCENT, maxPct = MENU_SCALE_MAX_PERCENT, stepPct = MENU_SCALE_STEP_PERCENT,
        pending = pending, key = "menu", saved = SavedMenuScale, current = PendingMenuScale,
        revert = function() pending.menu = nil end,
        apply = function()
            local scaleValue = PendingMenuScale()
            local dbScale = M.GetGeneralDB()
            dbScale.slashMenuScale = MenuScaleStoredFromPercent(scaleValue * 100)
            pending.menu = nil
            if M.frame and M.ApplyMenuFrameScale then M.ApplyMenuFrameScale(M.frame)
            elseif M.frame and M.frame.SetScale then
                local storedScale = dbScale.slashMenuScale
                M.frame:SetScale((M.GetEffectiveMenuScale and M.GetEffectiveMenuScale(storedScale)) or storedScale)
            end
            RefreshScalePills(state)
        end,
    })
    local function Layout()
        local width = ColumnWidth(ctx.width - state.x0)
        LayoutGlobalScale(width, colGap)
        LayoutMsufScale(width, colGap)
        LayoutMenuScale(width, colGap)
    end
    Layout()
    ctx:AddResizeCallback(Layout)
    local identity = MSUF.ProfileRuntime.Identity()
    local function Refresh()
        -- A selection belongs to the profile it was made in.
        if not MSUF.ProfileRuntime.IsCurrentIdentity(identity) then
            identity = MSUF.ProfileRuntime.Identity()
            wipe(pending)
        end
        RefreshGlobalScale()
        RefreshMsufScale()
        RefreshMenuScale()
    end
    state.refreshMenuScale = RefreshMenuScale
    M.TrackRefresh(ctx, Refresh)
    -- A page originally built by search may now be visible when this body is first opened.
    if ctx.hiddenBuild and not ctx.entry.hiddenBuild then Refresh() end
end
function Dashboard.BuildChangelogCard(state)
    local recoveryW = state.recoveryW
    local height = state.changelogOpen and 420 or 42
    local changelog = Card(state.root, "", state.x0, state.changelogTop, recoveryW, height, T.colors.panel2, T.colors.borderSoft)
    local build = BuildDashboardChangelog(changelog, {
        title = "Changelog",
        sectionHeader = true,
        top = 0,
        bottom = 18,
        hideSummaryWhenClosed = true,
    }, state.ctx)
    RegisterDashboardCard(state, "dashboardChangelogOpen", changelog, 420, build)
end
local SUPPORT_LINKS = {
    { key = "discord", texture = "Discord.png", title = "Discord", tooltip = "Copy Discord Link", url = "https://discord.gg/2Gf9b2Wprz" },
    { key = "patreon", texture = "Patreon.png", title = "Patreon", tooltip = "Click to copy the Patreon support link.",
        url = "https://www.patreon.com/cw/MidnightSimpleUnitframes" },
    { key = "paypal", texture = "PayPal.png", title = "PayPal", tooltip = "Click to copy the PayPal support link.",
        url = "https://www.paypal.com/ncp/payment/H3N2P87S53KBQ" },
    { key = "kofi", texture = "Ko-Fi.png", title = "Ko-fi", tooltip = "Click to copy the Ko-fi link.",
        url = "https://ko-fi.com/midnightsimpleunitframes#linkModal" },
    { key = "github", texture = "GitHub.png", title = "GitHub", tooltip = "Click to copy the GitHub repository link.",
        url = "https://github.com/Mapkov2/MidnightSimpleUnitFrames" },
}
--- Wrapped string height, at least one text line (12) tall.
local function WrappedHeight(fs)
    local h = (fs.GetStringHeight and fs:GetStringHeight()) or 0
    return h < 12 and 12 or h
end
local function BuildCredits(ctx)
    local groups = {
        {
            { "Lead Developer", "Mapko" },
            { "Coding Assistance", "R41z0r" },
            { "Skinning API Co-Developer", "Hayato" },
        },
        {
            { "Lead QA", "Aur0r4" },
            { "QA", "Heel Classic, SIF, Flare Star, SlickRock, Uplift" },
            { "Healer QA", "Indsey, Skaffun" },
            { "DPS QA", "Skaffun" },
            { "DPS Feedback", "Kuro" },
            { "Range DPS Feedback", "Cruzen" },
            { "Warlock Feedback", "Kev-Nikuki, Jaye" },
        },
        {
            { "Patreon Supporters", "Sha, ArchRomfour" },
            { "Thank you to our moderators", "DUN" },
        },
    }
    local header = Card(ctx.wrapper, "Credits", 12, -12, ctx.width, 48)
    local back = T.Button(header, "Back", 112, 26)
    AnchorRight(back, header, 12, -11)
    back:SetScript("OnClick", function() M.SelectPage("home") end)
    local cards = {}
    for i, group in ipairs(groups) do
        local card = Card(ctx.wrapper, "", 12, -70, ctx.width, 1)
        cards[i] = card
        for j, row in ipairs(group) do
            local role = Label(card, "GameFontNormal", row[1], T.colors.accent, 0, 0, nil, "LEFT")
            local names = Label(card, "GameFontHighlight", "", T.colors.text, 0, 0, nil, "LEFT")
            names:SetText(row[2])
            WordWrap(role)
            WordWrap(names)
            group[j] = { role, names }
        end
    end
    local function Layout()
        local top, width = 70, ctx.width - 64
        local stacked = width < 500
        local column = stacked and width or floor(width * 0.4)
        for i, group in ipairs(groups) do
            local card, y = cards[i], 16
            AnchorCard(card, ctx.wrapper, 12, -top)
            for _, row in ipairs(group) do
                local role, names = row[1], row[2]
                role:SetWidth(column)
                role:ClearAllPoints()
                role:SetPoint("TOPLEFT", card, "TOPLEFT", 16, -y)
                local roleH = WrappedHeight(role)
                local offset = stacked and 0 or column + 16
                local gap = stacked and roleH + 4 or 0
                names:SetWidth(width - offset)
                names:ClearAllPoints()
                names:SetPoint("TOPLEFT", card, "TOPLEFT", 16 + offset, -y - gap)
                y = y + max(roleH, gap + WrappedHeight(names)) + 14
            end
            card:SetHeight(y + 2)
            top = top + y + 12
        end
        ctx:SetContentHeight(top + 24)
    end
    Layout()
    ctx:AddResizeCallback(Layout)
end

M.RegisterPage("credits", { title = "Credits", build = BuildCredits, version = 1 })

function Dashboard.BuildSupportCard(state)
    local recoveryW = state.recoveryW
    local supportCompact = recoveryW < 560
    local supportH = supportCompact and 116 or 78
    local support = Card(state.root, "", state.x0, state.supportTop, recoveryW, supportH, T.colors.panel2, T.colors.borderSoft)
    local supportTitle = Label(support, "GameFontNormal", "How to support MSUF", T.colors.text, 16, -16)
    local supportTextW = max(160, recoveryW - (supportCompact and 32 or 230))
    local supportDesc = W.Text(support, "If MSUF helps your UI, support links are one click away.", 16, -42, supportTextW, T.colors.muted)
    WordWrap(supportDesc)
    -- One shared accessor, MSUF.GetAddonVersion from Game/Shared/Initialize.lua:
    -- the core resolves it once from the TOC this client loaded, so the Options
    -- package never reports its own "## Version" here.
    local getVersion = MSUF.GetAddonVersion
    local aboutVer = type(getVersion) == "function" and getVersion() or nil
    local version
    if type(aboutVer) == "string" and aboutVer ~= "" then
        local displayVersion = aboutVer:match("^%d") and ("v" .. aboutVer) or aboutVer
        version = Label(support, "GameFontHighlight", displayVersion, T.colors.muted, 16, -60)
    end
    local credits = Button(support, "Credits", 16, -60, 120, 24, function()
        M.SelectPage("credits")
    end, nil, "support.credits", "ephemeral", { anchor = supportTitle })
    local function Layout(width)
        local textWidth = max(160, width - (supportCompact and 32 or 230))
        supportDesc:SetWidth(textWidth)
        local rowTop = 50 + WrappedHeight(supportDesc)
        local left = 16
        if version then
            version:ClearAllPoints()
            version:SetPoint("TOPLEFT", support, "TOPLEFT", left, -rowTop - 5)
            local offset = version:GetStringWidth() + 14
            if offset + 120 <= textWidth then
                left = left + offset
            else
                rowTop = rowTop + 24
            end
        end
        credits:ClearAllPoints()
        credits:SetPoint("TOPLEFT", support, "TOPLEFT", left, -rowTop)
        local height = max(supportH, floor(rowTop + 24 + (supportCompact and 48 or 14)))
        support:SetHeight(height)
        return height
    end
    state.layoutSupportCard = Layout
    local iconRow = PixelLayoutRegion(CreateFrame("Frame", nil, support))
    iconRow:SetSize(168, 24)
    if supportCompact then
        iconRow:SetPoint("BOTTOMLEFT", support, "BOTTOMLEFT", 16, 12)
    else
        iconRow:SetPoint("RIGHT", support, "RIGHT", -16, 0)
    end
    local previous
    for i = 1, #SUPPORT_LINKS do
        local data = SUPPORT_LINKS[i]
        local btn = PixelLayoutRegion(CreateFrame("Button", nil, iconRow))
        btn:SetSize(24, 24)
        local tex = PixelLayoutRegion(btn:CreateTexture(nil, "ARTWORK"))
        tex:SetAllPoints()
        tex:SetTexture(ICON_DIR .. data.texture)
        local hover = PixelLayoutRegion(btn:CreateTexture(nil, "HIGHLIGHT"))
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.10)
        btn:SetScript("OnClick", function()
            CopyLink(data.title, data.url)
        end)
        AddTooltip(btn, data.title, data.tooltip)
        RegisterDashboardControl(btn, DashboardMeta("support.link." .. tostring(data.title), "action", {
            actionKey = "copy_support_link",
            actionFixedArgs = { link = data.key },
            anchor = supportTitle,
            keywords = { data.tooltip, "How to support MSUF", "support links", data.url },
            help = data.tooltip,
        }), data.title, "button")
        if previous then
            btn:SetPoint("LEFT", previous, "RIGHT", 12, 0)
        else
            btn:SetPoint("LEFT", iconRow, "LEFT", 0, 0)
        end
        previous = btn
    end
    state.support = support
    return Layout(recoveryW)
end
function Dashboard.Build(ctx)
    if M.BuildFirstLoadDashboardScene(ctx) == true then return end
    local x0, y0 = 12, -12
    local layoutW = max(1, (ctx.width or 760) - x0)
    local state = { root = ctx.wrapper, ctx = ctx, cards = {}, x0 = x0, layoutW = layoutW, mainW = layoutW }
    state.root._msuf2DashboardState = state
    state.root:HookScript("OnHide", function()
        if state.motion then state.motion:Stop() end
    end)
    M.ToggleDashboardEditMode = ToggleEditMode
    M.dashboardEditModeButton = nil
    M.TrackRefresh(ctx, RefreshDashboardEditModeButtonSafe)
    local mainTop = y0
    local heroH = Dashboard.BuildSearchHero(state, mainTop, ctx)
    mainTop = mainTop - heroH - 10
    local launcherH = Dashboard.BuildSetupLauncher(state, mainTop, ctx)
    local featureBlockBottom = mainTop - launcherH
    local suiteH = Dashboard.BuildSuiteCard(state, ctx, featureBlockBottom - 10)
    if suiteH > 0 then featureBlockBottom = featureBlockBottom - 10 - suiteH end
    Dashboard.ResolveCardStack(state, featureBlockBottom)
    Dashboard.BuildRecoveryCard(state)
    Dashboard.BuildScalingCard(state, ctx)
    Dashboard.BuildChangelogCard(state)
    local supportH = Dashboard.BuildSupportCard(state)
    local bottom = state.supportTop - supportH
    ctx:SetContentHeight(math.abs(bottom) + 42)
    ctx:AddResizeCallback(function()
        local width = ctx.width - x0
        if width == state.mainW then return end
        state.mainW = width
        if state.layoutSuiteCard then
            local height = state.layoutSuiteCard(width)
            state.changelogTop = state.changelogTop + suiteH - height
            suiteH = height
        end
        state.layoutSupportCard(width)
        LayoutDashboardMotion(state, state.motion and state.motion.active and state.motion or nil)
    end)
    M.TrackRefresh(ctx, function() RefreshDashboardDisclosures(state) end)
end
M.RegisterPage("home", { title = "Dashboard", build = Dashboard.Build, version = 11, refreshInPlace = true })
