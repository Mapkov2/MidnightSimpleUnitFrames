-- Resize the real cached Dashboard, then exercise the first-run and installer routes.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Forever"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", clientScriptBindings = true, locale = arg[3] })
local M, core = mw.M, mw.core
do
    local control, slider = mw.win.menuScaleControl, mw.win.menuScaleSlider
    local wheel = assert(control:GetScript("OnMouseWheel"))
    local before = slider:GetValue()
    wheel(control, 1)
    assert(slider:GetValue() > before, "wheel on the menu percentage missed its slider")
    slider:GetScript("OnMouseWheel")(slider, -1)
    assert(slider:GetValue() == before, "menu wheel handlers disagree")
end
local width, installed, needsSetup, installerCalls = 1480, true, true, 0
M.GetContentMetrics = function() return width, 900 end
M.Theme.ReducedMotionEnabled = function() return true end
core.SuiteLink.GetOverview = function()
    if installed then return { version = "0.1.12-alpha", total = 10, enabled = 2, needsSetup = needsSetup, pageKey = "opt_misc" } end
end
local suiteVersion = "Suite Test Version"
local suiteHasNotes = true
core.SuiteLink.GetChangelog = function()
    if installed and suiteHasNotes then
        return { entries = { { version = suiteVersion, sections = {
            { title = "Highlights", bullets = { "Suite test release note" } },
        } } } }
    end
end
core.SuiteLink.IsLoaded = function() return installed end
core.SuiteLink.CanOpenInstaller = function() return installed end
core.SuiteLink.CanContinueSetup = function() return installed end
local previewCapable = true
core.SuiteLink.CanPreviewSetup = function() return installed and previewCapable end
core.SuiteLink.OpenInstaller = function()
    installerCalls = installerCalls + 1
    return true
end

local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
    -- The harness runs no OnUpdate: build the open bodies the page defers to later frames.
    local page = M.cache[M.activeKey]
    for _, body in pairs(page and page.sections or {}) do
        if body._msuf2CollapsibleEntry.open then M.Widgets.EnsureSectionContent(body) end
    end
end
local function SelectHome(invalidate)
    if invalidate then M.InvalidatePage("home") end
    -- The native window's OnSizeChanged updates the active wrapper first.
    M.ApplyScrollMetrics()
    assert(M.SelectPage("home"))
    Settle()
    return M.cache.home
end
local function Find(parent, predicate)
    for _, child in ipairs({ parent:GetChildren() }) do
        if predicate(child) then return child end
        local match = Find(child, predicate)
        if match then return match end
    end
end
local function Button(label)
    label = M.Tr(label)
    return Find(M.cache[M.activeKey].wrapper, function(child)
        if child:GetObjectType() ~= "Button" or not child:IsShown() then return false end
        if child.GetText and child:GetText() == label then return true end
        for _, region in ipairs({ child:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:GetText() == label then return true end
        end
        return false
    end)
end
local function HorizontalFraction(point)
    if point:find("LEFT") then return 0 end
    if point:find("RIGHT") then return 1 end
    return 0.5
end
local function Span(frame, parentWidth)
    local left, right
    local parent = frame:GetParent()
    for i = 1, frame:GetNumPoints() do
        local point, relative, anchor, x = frame:GetPoint(i)
        assert(relative == parent, "fixture expects direct-parent anchors")
        local position = HorizontalFraction(anchor) * parentWidth + x
        local side = HorizontalFraction(point)
        if side == 0 then left = position
        elseif side == 1 then right = position
        else left = position - frame:GetWidth() / 2 end
    end
    left = left or right - frame:GetWidth()
    return left, right or left + frame:GetWidth()
end
local function CheckButton(label, inset)
    local button = assert(Button(label), "missing " .. label)
    local card = button:GetParent()
    local cardLeft, cardRight = Span(card, width - 12)
    assert(cardLeft == 12 and cardRight == width - 32, label .. " card drifted")
    local cardWidth = cardRight - cardLeft
    local left, right = Span(button, cardWidth)
    assert(left >= 12 and right <= cardWidth - 12, label .. " clipped after resizing")
    if inset then assert(right == cardWidth - inset, label .. " lost right alignment") end
    return left, right, select(5, button:GetPoint()), card
end
-- The one search field is the window header's: the Dashboard keeps its greeting card above setup, without a field of its own.
local function CheckSearch()
    local wrapper = M.cache.home.wrapper
    local hero = assert(Find(wrapper, function(child) return child._msuf2SearchGreeting ~= nil end), "missing greeting card")
    local launcher = assert(Button("Setup")):GetParent()
    assert(select(5, hero:GetPoint()) - hero:GetHeight() >= select(5, launcher:GetPoint()) + 8,
        "the greeting must be above setup on the regular dashboard")
    assert(not Find(wrapper, function(child) return child._msuf2SearchPlaceholder ~= nil end),
        "the Dashboard built its own search field")
    assert(not Button("Search"), "the Dashboard kept its Search button")
end

local function CheckChangelog()
    local card = M.cache.home.wrapper._msuf2DashboardState.cards.dashboardChangelogOpen.body
    local scroll = assert(Find(card, function(child) return child:GetObjectType() == "ScrollFrame" end))
    assert(scroll:GetScrollChild():GetWidth() == width - 104, "release notes retained a stale width")
end

local function CheckChangelogTabs()
    local body = M.cache.home.wrapper._msuf2DashboardState.cards.dashboardChangelogOpen.body
    local msuf = assert(Button("MSUF Changelog"), "missing MSUF changelog tab")
    local suite = assert(Button("Suite Changelog"), "missing Suite changelog tab")
    local scroll = assert(Find(body, function(child) return child:GetObjectType() == "ScrollFrame" end))
    local msufLeft, msufRight = Span(msuf, width - 44)
    local suiteLeft, suiteRight = Span(suite, width - 44)
    assert(msuf:GetParent() == body and suite:GetParent() == body, "tabs must sit outside the scroll viewport")
    assert(msufLeft >= 12 and suiteLeft >= msufRight + 8 and suiteRight <= width - 56,
        "changelog tabs overlap or clip")
    local msufY, suiteY = select(5, msuf:GetPoint()), select(5, suite:GetPoint())
    local scrollY = select(5, scroll:GetPoint())
    assert(msufY == suiteY and scrollY <= suiteY - suite:GetHeight() - 8, "notes overlap the tab row")
    assert(msuf:GetWidth() >= M.Theme.MeasureTabWidth(msuf:GetText())
        and suite:GetWidth() >= M.Theme.MeasureTabWidth(suite:GetText()), "tab labels would clip")
    assert(not msuf._msuf2HistoryCheckpoint and not suite._msuf2HistoryCheckpoint, "tabs must not checkpoint settings")
    assert(not msuf._msuf2SearchMeta and not suite._msuf2SearchMeta, "tabs must stay out of settings search")

    local function HasVisibleNotes(heading)
        local pane = Find(scroll:GetScrollChild(), function(child)
            if not child:IsVisible() then return false end
            for _, region in ipairs({ child:GetRegions() }) do
                if region:GetObjectType() == "FontString" and (region:GetText() or ""):find(heading, 1, true) then
                    return true
                end
            end
        end)
        return pane ~= nil
    end
    local msufVersion = mw.env.MSUF_Changelog.entries[1].version
    assert(msuf._msuf2Active and HasVisibleNotes(msufVersion), "MSUF notes must be selected initially")
    scroll:SetVerticalScroll(100)
    suite:Click()
    assert(suite._msuf2Active and not msuf._msuf2Active, "Suite tab selection did not update")
    assert(HasVisibleNotes(suiteVersion) and not HasVisibleNotes(msufVersion), "Suite notes did not replace MSUF notes")
    assert(scroll:GetVerticalScroll() == 0, "switching changelogs must reset their scroll position")
    msuf:Click()
    assert(msuf._msuf2Active and not suite._msuf2Active and HasVisibleNotes(msufVersion)
        and not HasVisibleNotes(suiteVersion), "could not switch back to the MSUF notes")
end

local function CheckScaling()
    local card = M.cache.home.wrapper._msuf2DashboardState.cards.dashboardScalingOpen.body
    local cardWidth = width - 44
    local count = 0
    for _, column in ipairs({ card:GetChildren() }) do
        local apply = Find(column, function(child)
            return child:GetObjectType() == "Button" and child.GetText and child:GetText() == M.Tr("Apply")
        end)
        if apply then
            local columnLeft, columnRight = Span(column, cardWidth)
            local _, applyRight = Span(apply, columnRight - columnLeft)
            assert(columnLeft + applyRight <= cardWidth - 12, "Scaling column clipped after wrapper presize")
            assert(columnRight <= cardWidth - 12, "Scaling slider would overrun the card")
            count = count + 1
        end
    end
    assert(count == 3, "fixture missed the three scaling columns")
end

core.FirstLoad6:Dismiss("test_dashboard")
if M.IsUnitFrameSetupActive() then
    SelectHome(true)
    assert(Button("Open full settings"), "first-run setup could not exit to Dashboard"):Click()
end
-- A closed Changelog card owes no body; resizing the window before its first open must not leave that body at the old width.
M.SetMenuStateValue("dashboardChangelogOpen", false)
local getVersion = core.GetAddonVersion
core.GetAddonVersion = function() return "8.0-test" end
local closed = SelectHome(true)
core.GetAddonVersion = getVersion
do
    local credits = assert(Button("Credits"), "missing Dashboard credits")
    assert(credits:GetParent() == closed.wrapper._msuf2DashboardState.support)
    local versionFound = false
    for _, region in ipairs({ credits:GetParent():GetRegions() }) do
        if region:GetObjectType() == "FontString" then
            local text = region:GetText() or ""
            assert(not text:find("Mapko", 1, true), "old byline still visible")
            if text == "v8.0-test" then versionFound = true end
        end
    end
    assert(versionFound, "credits replaced the version")
    credits:Click()
    Settle()
    assert(M.activeKey == "credits", "credits did not open")
    local names = {}
    Find(M.cache.credits.wrapper, function(child)
        for _, region in ipairs({ child:GetRegions() }) do
            if region:GetObjectType() == "FontString" then names[region:GetText() or ""] = true end
        end
    end)
    for _, line in ipairs({ "Mapko", "R41z0r", "Hayato", "Aur0r4", "Heel Classic, SIF, Flare Star, SlickRock, Uplift",
        "Indsey, Skaffun", "Skaffun", "Kuro", "Cruzen", "Kev-Nikuki, Jaye", "Sha, ArchRomfour", "DUN" }) do
        assert(names[line], "missing credit " .. line)
    end
    width = 1040
    M.ApplyScrollMetrics()
    Settle()
    width = 1480
    M.ApplyScrollMetrics()
    Settle()
    assert(Button("Back")):Click()
    Settle()
    assert(M.activeKey == "home" and M.cache.home == closed, "credits lost the Dashboard")
end
local changelogCard = closed.wrapper._msuf2DashboardState.cards.dashboardChangelogOpen
assert(changelogCard.body == nil, "a closed Changelog card built its body with the page")
width = 1040
assert(SelectHome() == closed and changelogCard.body == nil, "resizing built a closed Changelog body")
assert(Button("Changelog"), "missing Changelog header"):Click()
Settle()
assert(changelogCard.body and changelogCard.open, "the Changelog header did not open its first body")
CheckChangelog()
CheckChangelogTabs()
width = 1480
M.SetMenuStateValue("dashboardScalingOpen", true)
M.SetMenuStateValue("dashboardChangelogOpen", true)
local wide = SelectHome(true)
do
    local card = wide.wrapper._msuf2DashboardState.cards.dashboardChangelogOpen
    local _, glow = debug.getupvalue(card.frame._msuf2DisclosureProgress, 1)
    assert(card.open and glow.progress == 1 and glow.middle:IsShown(), "saved-open Changelog did not restore its fill")
end
width = 1040
assert(SelectHome() == wide, "same width class must retain its Dashboard")
CheckSearch()
CheckScaling()
CheckChangelog()
CheckChangelogTabs()
local general = M.GetGeneralDB()
local oldFrameScale = general.msufUiScale
general.msufUiScale = 1.23
M.MarkMenuDataDirty("scaling-fixture")
assert(SelectHome() == wide, "refreshing the scale header replaced the Dashboard")
local pill = wide.wrapper._msuf2DashboardState.scalePills[3]
assert(pill:GetText() == M.Format("Frames %d%%", 123), "retained Scaling header shows stale applied scale")
general.msufUiScale = oldFrameScale
M.MarkMenuDataDirty("scaling-fixture")
-- A scale picked in one profile is never offered, nor applied, in the next one.
do
    local env, copy = mw.env, core.Require("MSUF_DeepCopy", "dashboard scaling test")
    local first, firstName, second = env.MSUF_DB, env.MSUF_ActiveProfile, copy(env.MSUF_DB)
    local oldUI, oldMenuScale = general.UIScale, general.slashMenuScale
    local char = env.MSUF_GlobalDB.char[core.Require("MSUF_GetCharKey", "dashboard scaling test")()]
    env.MSUF_GlobalDB.profiles.Second = second
    first.general.UIScale, first.general.msufUiScale, first.general.slashMenuScale = { Enabled = true, Scale = 0.8 }, 1, 0.8
    second.general.UIScale, second.general.msufUiScale, second.general.slashMenuScale = { Enabled = true, Scale = 1.2 }, 1.3, 0.88
    local function Control(column, key)
        return assert(M.RuntimeControlCatalog.Get("menu2.home.dashboard.scaling." .. column .. "." .. key), column .. "." .. key).widget
    end
    local function Pick(column, percent)
        local slider = Control(column, "percent")
        slider:SetValue(percent)
        MenuWorld.FireScript(slider, "OnValueChanged", percent, true)
    end
    local function Use(name, db)
        char.activeProfile, env.MSUF_ActiveProfile, env.MSUF_DB = name, name, db
        M.MarkMenuDataDirty("profile-fixture")
        SelectHome()
    end
    for _, picks in ipairs({
        { "a selection moved back", { 60, 80 }, { 155, 100 }, { 120, 100 } },
        { "a selection not applied", { 60 }, { 155 }, { 120 } },
        { "Off not applied", {}, {}, {}, off = true },
    }) do
        Use(firstName, first)
        for i, column in ipairs({ "global.ui", "msuf.frames", "menu" }) do
            for _, percent in ipairs(picks[i + 1]) do Pick(column, percent) end
        end
        if picks.off then Control("global.ui", "select.off"):Click() end
        assert(Control("global.ui", "apply"):IsEnabled() == (picks[1] ~= "a selection moved back"), picks[1] .. ": wrong Apply")
        Use("Second", second)
        for column, percent in pairs({ ["global.ui"] = 120, ["msuf.frames"] = 130, menu = 110 }) do
            assert(not Control(column, "apply"):IsEnabled() and not Control(column, "revert.pending"):IsEnabled()
                and Control(column, "percent"):GetValue() == percent,
                picks[1] .. " waits in the next profile: " .. column .. " " .. Control(column, "percent"):GetValue())
        end
    end
    Use(firstName, first)
    Pick("msuf.frames", 155)
    M.MarkMenuDataDirty("scaling-fixture")
    SelectHome()
    assert(Control("msuf.frames", "percent"):GetValue() == 155 and Control("msuf.frames", "apply"):IsEnabled(),
        "a refresh of the same profile dropped the selection")
    Pick("msuf.frames", 100)
    first.general.msufUiScale = 1.3
    M.MarkMenuDataDirty("scaling-fixture")
    SelectHome()
    assert(Control("msuf.frames", "percent"):GetValue() == 130 and not Control("msuf.frames", "apply"):IsEnabled(),
        "a selection moved back to the applied scale came back after Undo")
    general.UIScale, general.msufUiScale, general.slashMenuScale = oldUI, oldFrameScale, oldMenuScale
    env.MSUF_GlobalDB.profiles.Second = nil
    M.MarkMenuDataDirty("scaling-fixture")
end

-- A footer menu-scale commit refreshes the open Dashboard pills and Menu Scale column without dropping a real draft.
do
    local state = wide.wrapper._msuf2DashboardState
    local card = state.cards.dashboardScalingOpen.body
    local footer = assert(mw.win.menuScaleSlider, "missing footer menu scale slider")
    local dashSlider, dashApply, dashRevert
    for _, column in ipairs({ card:GetChildren() }) do
        local s = Find(column, function(child)
            local rec = child._msuf2RuntimeControlRecord
            return rec and rec.settingKey == "general.slashMenuScale"
        end)
        if s then
            dashSlider = s
            dashApply = Find(column, function(c) return c:GetObjectType() == "Button" and c:GetText() == M.Tr("Apply") end)
            dashRevert = Find(column, function(c) return c:GetObjectType() == "Button" and c:GetText() == M.Tr("Revert") end)
        end
    end
    assert(dashSlider and dashApply and dashRevert, "missing Dashboard Menu Scale column")
    -- Real client sliders fire OnValueChanged when SetValue changes the value; the shared stub only stores it.
    local storeDashValue = dashSlider.SetValue
    function dashSlider:SetValue(v)
        local prev = self:GetValue()
        storeDashValue(self, v)
        if v ~= prev then MenuWorld.FireScript(self, "OnValueChanged", v) end
    end
    local oldScale = general.slashMenuScale
    general.slashMenuScale = 0.80
    M.ApplyMenuFrameScale(mw.win)
    M.MarkMenuDataDirty("scaling-footer-reset")
    SelectHome()
    assert(footer:GetValue() == 100 and dashSlider:GetValue() == 100, "initial menu scale was not 100%")
    -- Wheel footer down 100% -> 95% while window dimensions stay fixed.
    MenuWorld.FireScript(footer, "OnMouseWheel", -1)
    assert(footer:GetValue() == 95, "footer wheel did not move to 95%")
    assert(state.scalePills[2]:GetText() == M.Format("Menu %d%%", 95),
        "footer wheel left Dashboard Menu pill stale: " .. tostring(state.scalePills[2]:GetText()))
    assert(dashSlider:GetValue() == 95,
        "footer wheel left Dashboard Menu Scale slider stale at " .. tostring(dashSlider:GetValue()))
    -- One upward wheel on the Dashboard slider returns to 100%, not 105%.
    MenuWorld.FireScript(dashSlider, "OnMouseWheel", 1)
    assert(dashSlider:GetValue() == 100, "Dashboard wheel stepped from stale scale to " .. tostring(dashSlider:GetValue()))
    dashApply:Click()
    assert(math.abs(general.slashMenuScale - 0.80) < 0.001, "Apply did not save 100% menu scale")
    -- With an active Dashboard draft (105%), a footer drag commit refreshes the pill without discarding the draft.
    MenuWorld.FireScript(dashSlider, "OnMouseWheel", 1)
    assert(dashSlider:GetValue() == 105 and dashApply:IsEnabled(), "Dashboard draft did not become pending")
    local oldCursor = mw.env.GetCursorPosition
    mw.env.GetCursorPosition = function() return (footer:GetLeft() or 0) end
    MenuWorld.FireScript(footer, "OnMouseDown", "LeftButton")
    MenuWorld.FireScript(footer, "OnMouseUp", "LeftButton")
    mw.env.GetCursorPosition = oldCursor
    local committedPct = footer:GetValue()
    assert(committedPct ~= 100, "footer drag release did not change scale")
    assert(state.scalePills[2]:GetText() == M.Format("Menu %d%%", committedPct),
        "footer drag release left Dashboard Menu pill stale")
    assert(dashSlider:GetValue() == 105 and dashApply:IsEnabled(), "footer commit dropped an active Dashboard scale draft")
    dashRevert:Click()
    assert(dashSlider:GetValue() == committedPct and not dashApply:IsEnabled(), "Revert did not return to committed footer scale")
    local screen = mw.env.UIParent
    local oldW, oldH = screen.width, screen.height
    local function CheckAppliedZoom(applied, selected, dirty)
        local expected = M.Format("Applied: %d%%  Selected: %d%%", applied, selected)
        local matched
        for _, region in ipairs({ dashSlider:GetParent():GetRegions() }) do
            if region.GetText and region:GetText() == expected then matched = region end
        end
        assert(math.abs(mw.win:GetScale() - 0.864 * applied / 100) < 0.001 and footer:GetValue() == applied, "window zoom")
        assert(matched, "Dashboard status should read " .. expected)
        assert(state.scalePills[2]:GetText() == M.Format("Menu %d%%", applied), "Dashboard zoom pill disagrees with footer")
        assert(general.slashMenuScale == 1.6 and dashSlider:GetValue() == selected, "screen limit replaced the requested zoom")
        assert(dashApply:IsEnabled() == dirty and dashRevert:IsEnabled() == dirty, "zoom draft compared against the screen limit")
        return matched
    end
    local function CheckZoomBounds(maxW, maxH)
        local win, env = mw.win, mw.env
        local getCursor, mouseDown, snap = env.GetCursorPosition, env.IsMouseButtonDown, general.slashMenuSnapEnabled
        local x, y = 0, screen.height
        env.GetCursorPosition = function() return x, y end
        env.IsMouseButtonDown = function() return true end
        general.slashMenuSnapEnabled = true
        local w, h = win:GetWidth(), win:GetHeight()
        MenuWorld.FireScript(win.resizeGrip, "OnMouseDown", "LeftButton")
        local proxy = assert(win._msuf2ResizeProxy)
        x, y = screen.width, 0
        MenuWorld.FireScript(proxy, "OnUpdate", 0.016)
        local resize = assert(win._msuf2ResizeState)
        assert(resize.w == maxW and resize.h == maxH, "resize preview missed the scaled screen bounds")
        MenuWorld.FireScript(win.resizeGrip, "OnHide")
        assert(not win._msuf2ResizeState and not proxy:GetScript("OnUpdate"))
        x, y = 0, 0
        win:_msuf2BeginWindowDrag()
        MenuWorld.FireScript(win, "OnUpdate", 0.016)
        local layout = assert(win._msuf2LastSnapLayout)
        assert(layout.left and layout.bottom and layout.w == 900 and layout.h == 660, "corner snap missed the minimum size")
        win._msuf2FinishWindowDrag(false)
        assert(not win:GetScript("OnUpdate") and not win._msuf2LastSnapLayout and not proxy:IsShown())
        assert(win:GetWidth() == w and win:GetHeight() == h and general.slashMenuScale == 1.6, "cancelled preview committed")
        env.GetCursorPosition, env.IsMouseButtonDown, general.slashMenuSnapEnabled = getCursor, mouseDown, snap
    end
    screen.width, screen.height = 1366, 768
    dashSlider:SetValue(200)
    dashApply:Click()
    CheckAppliedZoom(125, 200, false)
    CheckZoomBounds(1232, 679)
    dashSlider:SetValue(125)
    CheckAppliedZoom(125, 125, true)
    dashRevert:Click()
    CheckAppliedZoom(125, 200, false)
    local savedW, savedH = general.msuf2WindowW, general.msuf2WindowH
    general.msuf2WindowW, general.msuf2WindowH = 1100, 660
    screen.width, screen.height = 2560, 1440
    M.ApplyMenuFrameScale(mw.win, true)
    local status = CheckAppliedZoom(200, 200, false)
    CheckZoomBounds(1449, 801)
    local setText, refreshMenu = M.Theme.SetTranslatedText, M.RefreshDashboardMenuScale
    local statuses, pills, direct
    local otherPills, directReads, controlWrites = 0, 0, 0
    local viewportOnly, inRefresh
    local getDB, restore = M.GetGeneralDB, {}
    M.GetGeneralDB = function(...)
        if inRefresh then directReads = directReads + 1 end
        return getDB(...)
    end
    local function WatchControl(widget, key)
        local setter = widget[key]
        if not setter then return end
        restore[#restore + 1] = function() widget[key] = setter end
        widget[key] = function(...)
            if viewportOnly then controlWrites = controlWrites + 1 end
            return setter(...)
        end
    end
    WatchControl(dashSlider, "SetValue")
    for _, button in ipairs({ dashApply, dashRevert }) do
        WatchControl(button, "Enable")
        WatchControl(button, "Disable")
        WatchControl(button, "SetActive")
    end
    M.Theme.SetTranslatedText = function(region, ...)
        if viewportOnly and (region == state.scalePills[1] or region == state.scalePills[3]) then
            otherPills = otherPills + 1
        end
        if region == status then statuses = statuses + 1 end
        if region == state.scalePills[2] then pills = pills + 1 end
        return setText(region, ...)
    end
    M.RefreshDashboardMenuScale = function(...)
        direct = direct + 1
        inRefresh = true
        refreshMenu(...)
        inRefresh = false
    end
    local function ChangeScreen(w, h, expected, reflow, draft)
        local oldHeight = mw.win:GetHeight()
        viewportOnly = not reflow
        statuses, pills, direct = 0, 0, 0
        screen.width, screen.height = w, h
        M.ApplyMenuFrameScale(mw.win, true)
        assert((mw.win:GetHeight() ~= oldHeight) == reflow, "fixture missed the expected resize path")
        assert(M.activeKey == "home" and M.cache.home.wrapper:IsShown() and M.cache.home.wrapper._msuf2DashboardState == state)
        assert(CheckAppliedZoom(expected, draft or 200, draft ~= nil) == status)
        assert(statuses == 1 and pills == 1 and direct == (reflow and 0 or 1),
            ("zoom reflow=%s status=%d pill=%d direct=%d"):format(tostring(reflow), statuses, pills, direct))
        M.ApplyMenuFrameScale(mw.win, true)
        assert(statuses == 1 and pills == 1 and direct == (reflow and 0 or 1), "duplicate viewport event repainted zoom")
        viewportOnly = false
    end
    ChangeScreen(1366, 768, 125, false)
    ChangeScreen(2560, 1440, 200, false)
    dashSlider:SetValue(150)
    ChangeScreen(1366, 768, 125, false, 150)
    ChangeScreen(2560, 1440, 200, false, 150)
    dashRevert:Click()
    CheckAppliedZoom(200, 200, false)
    general.msuf2WindowH = 800
    ChangeScreen(1366, 768, 125, true)
    ChangeScreen(2560, 1440, 200, true)
    M.Theme.SetTranslatedText, M.RefreshDashboardMenuScale = setText, refreshMenu
    M.GetGeneralDB = getDB
    for _, undo in ipairs(restore) do undo() end
    -- Legacy values between slider steps retain their exact window scale and whole-percent status.
    general.slashMenuScale = 0.90
    M.ApplyMenuFrameScale(mw.win)
    M.RefreshDashboardMenuScale()
    assert(general.slashMenuScale == 0.90 and math.abs(mw.win:GetScale() - 0.972) < 0.001)
    assert(not dashApply:IsEnabled() and not dashRevert:IsEnabled() and dashSlider:GetValue() == 115)
    assert(status:GetText() == M.Format("Applied: %d%%  Selected: %d%%", 113, 113)
        and state.scalePills[2]:GetText() == M.Format("Menu %d%%", 113)
        and otherPills == 0 and directReads == 0 and controlWrites == 0,
        ("legacy 113/113 expected, got %s, %s. Viewport other pills=%d DB reads=%d control writes=%d")
            :format(status:GetText(), state.scalePills[2]:GetText(), otherPills, directReads, controlWrites))
    -- The global setter resizes UIParent synchronously before the Dashboard click returns.
    do
        local prefix = "menu2.home.dashboard.scaling.global.ui."
        local globalSlider = assert(M.RuntimeControlCatalog.Get(prefix .. "percent")).widget
        local globalApply = assert(M.RuntimeControlCatalog.Get(prefix .. "apply")).widget
        local oldUI, preset, value = general.UIScale, general.globalUiScalePreset, general.globalUiScaleValue
        local setScale, parentScale = screen.SetScale, screen:GetScale()
        general.UIScale = { Enabled = true, Scale = 0.8 }
        general.msuf2WindowH, general.slashMenuScale = 660, 1.6
        setScale(screen, 0.8)
        function screen:SetScale(scale)
            setScale(self, scale)
            self.width, self.height = 2048 / scale, 1152 / scale
        end
        M.ApplyMenuFrameScale(mw.win, true)
        CheckAppliedZoom(200, 200, false)
        local function ApplyGlobal(percent, zoom, reflow, expectedMenuWrites)
            globalSlider:SetValue(percent)
            MenuWorld.FireScript(globalSlider, "OnValueChanged", percent, true)
            assert(globalApply:IsEnabled(), "global scale selection was not pending")
            local oldHeight = mw.win:GetHeight()
            local ui, menu, frames, menuStatus = 0, 0, 0, 0
            M.Theme.SetTranslatedText = function(region, ...)
                if region == state.scalePills[1] then ui = ui + 1
                elseif region == state.scalePills[2] then menu = menu + 1
                elseif region == state.scalePills[3] then frames = frames + 1
                elseif region == status then menuStatus = menuStatus + 1 end
                return setText(region, ...)
            end
            globalApply:Click()
            M.Theme.SetTranslatedText = setText
            assert(screen:GetScale() == percent / 100 and general.UIScale.Enabled and general.UIScale.Scale == percent / 100)
            assert((mw.win:GetHeight() ~= oldHeight) == reflow and not globalApply:IsEnabled())
            assert(CheckAppliedZoom(zoom, 200, false) == status)
            assert(state.scalePills[1]:GetText() == M.Format("UI %s", M.Format("%d%%", percent)))
            assert(ui == 1 and menu == expectedMenuWrites and frames == (reflow and 1 or 0) and menuStatus == expectedMenuWrites,
                ("global UI %d%% paints ui=%d menu=%d frames=%d status=%d"):format(percent, ui, menu, frames, menuStatus))
        end
        ApplyGlobal(150, 125, false, 1)
        general.msuf2WindowH = 800
        ApplyGlobal(80, 200, true, 1)
        ApplyGlobal(75, 200, false, 0)
        screen.SetScale = setScale
        setScale(screen, parentScale)
        general.UIScale, general.globalUiScalePreset, general.globalUiScaleValue = oldUI, preset, value
    end
    general.msuf2WindowW, general.msuf2WindowH = savedW, savedH
    screen.width, screen.height = oldW, oldH
    general.slashMenuScale = oldScale
    M.ApplyMenuFrameScale(mw.win)
end
CheckButton("Setup")
assert(not Button("Frame presets") and not Button("Suite Setup"), "duplicate setup launchers")
local function CheckHomepageLogo(button, expected)
    for _, region in ipairs({ button:GetRegions() }) do
        if region:GetObjectType() == "Texture" and region:GetTexture() == expected then
            assert(region:IsShown() and region:GetWidth() >= 22 and region:GetHeight() >= 22, "hidden homepage logo")
            return
        end
    end
    error("missing homepage logo: " .. expected)
end
CheckButton("Check out MSUF Homepage", 16)
do
    local registry = core.PublicGlobals
    local original, copied = registry.MSUF_ShowCopyLink
    registry.MSUF_ShowCopyLink = function(_, url) copied = url end
    local homepage = Button("Check out MSUF Homepage")
    CheckHomepageLogo(homepage, [[Interface\AddOns\MSUF_Suite\Media\SuiteIcon.tga]])
    homepage:Click()
    registry.MSUF_ShowCopyLink = original
    assert(copied == "https://msuf.dev/" and not Button("Wago Profiles"), "Dashboard homepage link")
end
CheckButton("Open Suite Modules", 16)
needsSetup = false
M.MarkMenuDataDirty("suite-completed")
SelectHome()
CheckButton("Setup")
assert(not Button("Redo Suite Setup"), "setup title changed on an existing installation")
Button("Setup"):Click()
assert(installerCalls == 1 and not mw.win:IsShown(), "Redo did not open the installer and hide the menu")
assert(M.Open("home"))
Settle()

-- One-click actions that cannot be undone ask first; only the answer runs them.
local showPrompt, prompt = M.ShowPrompt, nil
M.ShowPrompt = function(_, spec) prompt = spec end
local function Answer(what)
    local asked = assert(prompt, what .. " ran without asking")
    prompt = nil
    assert(asked.text:find("?", 1, true) and asked.accept and asked.cancel and not asked.text:find("MSUF2", 1, true),
        what .. " question lacks its question, action or Cancel")
    return asked
end
do
    local undo = assert(M.historyControls and M.historyControls.undo, "nav rail has no Undo button")
    local state, reset, shift = M.GetHistoryState, M.ResetHistorySession, mw.env.IsShiftKeyDown
    -- Hover once, then undo twice without moving the mouse to another button.
    local previous, hovered, lines = mw.env.GameTooltip, undo, {}
    mw.env.GameTooltip = {
        IsShown = function() return true end,
        GetOwner = function() return hovered end,
        SetOwner = function(_, owner) assert(owner == hovered) lines = {} end,
        AddLine = function(_, text) lines[#lines + 1] = text end,
        Show = function() end,
    }
    for i = 0, 2 do
        M.GetHistoryState = function()
            return { canUndo = i < 2, canRedo = i > 0, undoCount = 2 - i, redoCount = i,
                undoLabel = i < 2 and "Calendar" or nil, redoLabel = i > 0 and "Mail" or nil }
        end
        M.RefreshHistoryControls()
        if i == 0 then MenuWorld.FireScript(undo, "OnEnter") end
        local text = table.concat(lines, " ")
        assert(text:find(tostring(2 - i), 1, true) and text:find(tostring(i), 1, true),
            "stale history on hover after undo " .. i .. ": " .. text)
        local strip = M.historyControls
        assert(strip.label:GetText() == (i < 2 and "Last change: Calendar" or "") and not strip.undoAll:IsEnabled()
            and not strip.count:IsShown(), "history strip shows a wrong last change or a session count without changes")
        assert(strip.nextRedo:GetText() == (i > 0 and "Redo: Mail" or ""), "history strip shows a stale Redo")
        if i == 2 then assert(not text:find("Mail", 1, true), "empty undo shows the next redo") end
    end
    hovered, lines = M.historyControls.redo, {}
    M.RefreshHistoryControls()
    assert(table.concat(lines, " "):find("Mail", 1, true), "hovered redo ignored")
    hovered, lines = mw.win, {}
    M.RefreshHistoryControls()
    assert(#lines == 0, "history took another tooltip")
    mw.env.GameTooltip = previous
    local resets = 0
    M.GetHistoryState = function() return { canUndo = true, canResetAll = true, undoCount = 3, redoCount = 0 } end
    M.ResetHistorySession = function() resets = resets + 1 return true end
    mw.env.IsShiftKeyDown = function() return true end
    M.RefreshHistoryControls()
    undo:Click()
    local asked = Answer("Shift-click on Undo")
    assert(resets == 0 and asked.text:find("3", 1, true), "Shift-click on Undo must count the changes before undoing them")
    asked.onAccept()
    assert(resets == 1, "the Shift-click answer did not undo the session")
    mw.env.IsShiftKeyDown = shift
    M.GetHistoryState = function() return { canResetAll = true, sessionUndoCount = 1, undoCount = 4, redoCount = 0 } end
    M.RefreshHistoryControls()
    local strip = M.historyControls
    assert(strip.undoAll:IsEnabled() and strip.count:GetText() == "1 change this session",
        "the strip lacks Undo all or a singular session count")
    strip.undoAll:Click()
    Answer("Undo all").onAccept()
    assert(resets == 2, "the Undo all answer did not undo the session")
    M.GetHistoryState, M.ResetHistorySession = state, reset
    M.RefreshHistoryControls()
end
M.ShowPrompt = showPrompt

for _, nextWidth in ipairs({ 830, 630, 540, 428, 1040 }) do
    width = nextWidth
    SelectHome()
    CheckSearch()
    CheckScaling()
    CheckChangelog()
    CheckChangelogTabs()
    local _, setupEdge, setupY = CheckButton("Setup")
    local homeLeft, _, homepageY = CheckButton("Check out MSUF Homepage")
    assert((homepageY < setupY) == (nextWidth - 44 < 386), "Homepage wrapped at the wrong width")
    if homepageY == setupY then assert(setupEdge + 8 == homeLeft, "setup action drifted") end
    CheckButton("Open Suite Modules")
end
assert(M.cache.home == wide, "returning to a width class did not reuse its Dashboard")

-- Emulate wider labels in a narrow window and exercise the shared font reflow.
local measureTabWidth = M.Theme.MeasureTabWidth
M.Theme.MeasureTabWidth = function(label, minimum)
    if label == M.Tr("MSUF Changelog") or label == M.Tr("Suite Changelog") then return 220 end
    return measureTabWidth(label, minimum)
end
width = 428
SelectHome()
M.Theme.RefreshTabLayouts()
local changelogBody = M.cache.home.wrapper._msuf2DashboardState.cards.dashboardChangelogOpen.body
local msufTab, suiteTab = assert(Button("MSUF Changelog")), assert(Button("Suite Changelog"))
local _, _, _, msufX, msufY = msufTab:GetPoint()
local _, _, _, suiteX, suiteY = suiteTab:GetPoint()
local notes = assert(Find(changelogBody, function(child) return child:GetObjectType() == "ScrollFrame" end))
assert(msufX == suiteX and suiteY <= msufY - msufTab:GetHeight() - 8, "wide changelog tabs must stack")
assert(select(5, notes:GetPoint()) <= suiteY - suiteTab:GetHeight() - 8, "stacked tabs overlap the changelog")
M.Theme.MeasureTabWidth = measureTabWidth
M.Theme.RefreshTabLayouts()
CheckChangelogTabs()
do
    -- The button asks in its own prompt and then runs the reset itself: /msuf reset would only ask again in chat.
    local commands, resets = mw.world.core.SlashCommands, 0
    local resetPositions = commands.ResetPositions
    commands.ResetPositions = function() resets = resets + 1 end
    M.ShowPrompt = function(_, spec) prompt = spec end
    M.SetMenuStateValue("dashboardRecoveryOpen", true)
    SelectHome(true)
    assert(Button("Reset positions"), "missing Reset positions"):Click()
    local asked = Answer("Reset positions")
    mw:RunTimers()
    assert(resets == 0, "Reset positions ran before the answer")
    asked.onAccept()
    assert(resets == 1, "the Reset positions answer did not reset once")
    -- An answer after the profile changed resets nothing.
    -- This world cannot apply a whole profile: bind the other one the way a switch leaves it.
    local env, profiles = mw.env, mw.env.MSUF_GlobalDB.profiles
    local own, ownDB, other = env.MSUF_ActiveProfile, env.MSUF_DB, mw.world.core.ProfileFields.CopySnapshot(mw.env.MSUF_DB)
    Button("Reset positions"):Click()
    asked = Answer("Reset positions")
    profiles.Other, env.MSUF_ActiveProfile, env.MSUF_DB = other, "Other", other
    asked.onAccept()
    assert(M.EnsureDB() == other and resets == 1, "Reset positions reset a profile the question was not about")
    profiles.Other, env.MSUF_ActiveProfile, env.MSUF_DB = nil, own, ownDB
    assert(M.EnsureDB() == ownDB)
    -- The factory reset question names its action on the button, never Yes/No.
    local stage, staged = M.StageFactoryReset, 0
    M.StageFactoryReset = function() staged = staged + 1 end
    mw.env.CANCEL = "Cancel" -- the client's shared button string
    assert(Button("MSUF Factory Reset"), "missing MSUF Factory Reset"):Click()
    asked = Answer("MSUF Factory Reset")
    assert(staged == 0 and asked.accept == M.Tr("Reset") and asked.cancel == M.Tr("Cancel"),
        "the factory reset question must offer Reset and Cancel and wait for the answer")
    -- Gamepad UI: MSUF's own frame asks. The client blocks a ReloadUI whose click has already closed its dialog.
    if flavor == "Forever" then
        local pad, question, open = mw.world.core.PadNavigation
        local isGamepadUI, reload = pad.IsGamepadUI, mw.env.ReloadUI
        pad.IsGamepadUI = function() return true end
        M.StageFactoryReset = function() return true end
        M.ShowPrompt = function(...) question = showPrompt(...) return question end
        mw.env.ReloadUI = function() open = question:IsShown() == true end
        Button("MSUF Factory Reset"):Click()
        question._msufPromptButtons[1]:Click()
        assert(open, "the factory reset closed its question before the reload")
        question:Hide()
        pad.IsGamepadUI, mw.env.ReloadUI = isGamepadUI, reload
    end
    M.StageFactoryReset = stage
    commands.ResetPositions, M.ShowPrompt = resetPositions, showPrompt
    M.SetMenuStateValue("dashboardRecoveryOpen", false)
end

suiteHasNotes = false
SelectHome(true)
assert(not Button("MSUF Changelog") and not Button("Suite Changelog"), "tabs appeared with an older Suite")
installed = false
SelectHome(true)
assert(not Button("MSUF Changelog") and not Button("Suite Changelog"), "changelog tabs appeared without Suite")
CheckChangelog()
assert(not Button("Suite Setup") and not Button("Redo Suite Setup"), "Suite setup appeared without Suite")
CheckButton("Setup")
CheckButton("Check out MSUF Homepage")
CheckHomepageLogo(Button("Check out MSUF Homepage"), [[Interface\AddOns\MidnightSimpleUnitFrames\Media\MSUF_MinimapIcon.tga]])

-- Fresh installs offer the compact frame setup on supported clients.
local FL = core.FirstLoad6
local forever = core.Client.SupportsOnboardingScenes == false
assert(forever == (flavor == "Forever"), "fixture client does not match the flavor")
local originalProfile, originalScale = mw.env.MSUF_ActiveProfile, general.msufUiScale
local ui = general.UIScale.Enabled
local function Arm(kind, status, reason)
    FL:Reset()
    local state = FL:GetState()
    state.installKind, state.status, state.installReason = kind, status, reason or "no_saved_variables"
    FL.deferredThisSession = false
end
local function Owed() return FL:ShouldShowDashboard() or FL:IsFirstRunPending() end
installed = false
Arm("fresh", "pending")
assert(Owed(), "standalone fresh frame setup is missing")
if core.Client.IsRetail then
    SelectHome(true)
    local nextStep = assert(Button("Quick setup"), "automatic first run did not offer Quick setup")
    nextStep:Click()
    Settle()
    SelectHome(true)
    assert(Button("Back") and Button("Apply and reload"), "rebuilding the dashboard lost step two")
    Button("Back"):Click()
    Settle()
    Button("Skip"):Click()
    Settle()
    assert(not Owed() and Button("Setup"), "skipping quick setup did not return to the dashboard")
    assert(mw.env.MSUF_ActiveProfile == originalProfile and not FL:GetState().moveHint, "skip applied a profile or hint")
    Arm("fresh", "pending")
end
core.SlashCommands.Dispatch("firstload")
assert(FL:GetState().installReason == "debug_forced_fresh" and Owed(), "standalone setup could not be replayed")
SelectHome(true)
assert(M.IsUnitFrameSetupActive() and Button("Apply and reload"), "standalone first run did not offer frame setup")
Button("Open full settings"):Click()
Settle()
assert(not M.IsUnitFrameSetupActive() and Button("Setup") and Button("Check out MSUF Homepage"),
    "leaving standalone setup did not return to the Dashboard")
Arm("fresh", "pending")
local function SceneTexts()
    local texts = {}
    local function Collect(parent)
        for _, region in ipairs({ parent:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:IsShown() and region:GetText() then
                texts[#texts + 1] = region:GetText()
            end
        end
        for _, child in ipairs({ parent:GetChildren() }) do
            if child:IsShown() then Collect(child) end
        end
    end
    Collect(M.cache.home.wrapper)
    return table.concat(texts, "\n")
end
Button("Setup"):Click()
Settle()
assert(M.IsUnitFrameSetupActive() and Button("Apply and reload") and Button("Import a profile") and Button("Wago Profiles")
    and Button("Open full settings"), "the Frame Presets button did not open the no-Suite setup")
assert(not Button("Customize frames") and not Button("Continue with these frames"),
    "the Suite-only buttons showed without the Suite")
local sceneText = SceneTexts()
assert(not sceneText:find("Suite", 1, true) and not sceneText:find("1 / 2", 1, true),
    "the no-Suite setup mentions the Suite or counts steps")
local picker = assert(Find(M.cache.home.wrapper, function(child) return child._msuf2OnValueChanged ~= nil end),
    "the no-Suite setup has no preset list")
picker:SetValue("default")
picker._msuf2OnValueChanged("default")
-- The fixture has no factory defaults, so it records the profile calls instead of running them.
local createProfile, switchProfile = mw.env.MSUF_CreateProfile, mw.env.MSUF_SwitchProfile
local created, switched, reloads, cues = {}, {}, 0, 0
local reload, playSound = mw.env.ReloadUI, mw.env.PlaySoundFile
mw.env.ReloadUI = function() reloads = reloads + 1 end
mw.env.PlaySoundFile = function(path) if path:find("MSUF_SetupDone", 1, true) then cues = cues + 1 end return true end
general.muteMenuSounds = false
mw.env.MSUF_CreateProfile = function(name) created[#created + 1] = name return true end
mw.env.MSUF_SwitchProfile = function(name) switched[#switched + 1] = name return true end
Button("Apply and reload"):Click()
Settle()
mw.env.MSUF_CreateProfile, mw.env.MSUF_SwitchProfile = createProfile, switchProfile
assert(#created == 1 and created[1] == "MSUF Default" and switched[1] == "MSUF Default",
    "Done did not apply the chosen preset as a new profile")
assert(not M.IsUnitFrameSetupActive() and reloads == 1 and cues == 1,
    "standalone setup did not finish with a reload and its own cue")
assert(FL:GetState().status == "completed", "Apply and reload must complete the setup lifecycle")
SelectHome(true)
assert(Button("Setup") and not Button("Apply and reload"), "reopening the menu still shows completed setup")
for _, status in ipairs({ "pending", "active", "later", "completed", "dismissed" }) do
    for _, withSuite in ipairs({ false, true }) do
        installed = withSuite
        Arm("upgrade", status, "saved_profiles_schema")
        assert(not Owed(), "an upgrade record (" .. status .. ") owes a setup")
    end
end
installed = true
Arm("upgrade", "pending", "saved_profiles_schema")
SelectHome(true)
assert(not M.IsUnitFrameSetupActive() and Button("Setup") and not Button("Continue with these frames"),
    "an upgrade showed the setup scene")
assert(FL:GetState().status == "pending" and FL:GetState().installKind == "upgrade", "an upgrade record was rewritten")
Arm("fresh", "pending")
FL.deferredThisSession = true
assert(not Owed(), "a deferred session still owes the setup")
Arm("fresh", "active")
assert(not Owed(), "an active record still owes the setup")
Arm("fresh", "pending")
assert(FL:ShouldShowDashboard() and FL:IsFirstRunPending(),
    "a fresh install with the Suite owes the setup on both clients")
core.SlashCommands.Dispatch("firstload")
assert(FL:GetState().installReason == "debug_forced_fresh", "/msuf firstload did not replay the setup with a Suite installed")
assert(FL:ShouldShowDashboard() and FL:IsFirstRunPending(), "the debug reset must re-arm the setup on every client")
SelectHome(true)
assert(M.IsUnitFrameSetupActive() and Button("Full setup") and Button("Customize frames"),
    "fresh install with the Suite did not show the frame setup")
assert(not Button("Apply and reload"), "the Suite setup must continue to the Suite, not end in Done")
assert(Button("Open full settings"), "setup has no exit"):Click()
Settle()
assert(FL:GetState().status == "dismissed" and not Owed(), "leaving the setup must persist and return to the dashboard")
assert(mw.env.MSUF_ActiveProfile == originalProfile and general.msufUiScale == originalScale,
    "leaving setup changed the existing profile or scale")
assert(Button("Setup")):Click()
assert(installerCalls == 2 and not mw.win:IsShown(), "completed setup did not open the same installer")
assert(M.Open("home"))
Settle()
installed = true
mw.env.MSUFSuite = {}
FL:Dismiss("scale-check")
if M.IsUnitFrameSetupActive() then
    SelectHome(true)
    assert(Button("Open full settings"), "Unit Frame Setup could not return to Dashboard"):Click()
end
local function Shortcut()
    M.SetMenuStateValue("dashboardScalingOpen", false)
    SelectHome(true)
    local pill = assert(M.cache.home.wrapper._msuf2DashboardState.scalePills[3]):GetParent()
    for _, child in ipairs({pill:GetChildren()}) do
        if child:GetObjectType() == "Button" then return child end
    end
end
width = 1040
assert(not Shortcut(), "Suite Dashboard acquired a standalone shortcut")
installed = false
mw.env.MSUFSuite = nil
width = 428
local shortcut = assert(Shortcut())
local open = M.SearchBridge.OpenSearchTarget
local ok, focused, exact
M.SearchBridge.OpenSearchTarget = function(...)
    local called
    called, ok, focused, exact = open(...)
    return called, ok, focused, exact
end
shortcut:Click()
assert(ok and focused and exact and M.dashboardScalingOpen, "percentage did not focus the exact frame slider")
assert(general.msufUiScale == originalScale and general.UIScale.Enabled == ui)
M.SearchBridge.OpenSearchTarget = open

installed = true
assert(M.OpenUnitFrameSetup())
assert(Button("Import a profile")):Click()
Settle()
assert(M.activeKey == "profiles" and Button("Back to setup"), "Setup import did not offer a return to Setup")
assert(M.SelectPage("opt_misc") and M.SelectPage("profiles"))
Settle()
assert(Button("Browse Wago Profiles") and not Button("Back to setup"), "ordinary Profiles kept the abandoned Setup route")
local profileEntry = M.cache.profiles
assert(M.OpenUnitFrameSetup())
assert(Button("Import a profile")):Click()
Settle()
M.ResumeUnitFrameSetupAfterImport()
assert(M.activeKey == "home" and Button("Import a profile"), "Setup import could not resume Setup")
assert(M.SelectPage("profiles"))
Settle()
assert(M.cache.profiles == profileEntry and Button("Browse Wago Profiles"), "ordinary Profiles did not retain its cached view")
-- Without the Suite no step is left after the import: the Dashboard opens, not the choice of a preset.
installed = false
assert(M.OpenUnitFrameSetup())
assert(Button("Import a profile")):Click()
Settle()
M.ResumeUnitFrameSetupAfterImport()
Settle()
assert(M.activeKey == "home" and not M.IsUnitFrameSetupActive() and not Button("Import a profile"),
    "a finished import opened the setup again")
installed = true

-- Resizing the window with the setup open fits the kept scene into the page.
do
    local function Fit()
        local scene = assert(Find(M.cache.home.wrapper, function(child) return child.canvas and child.picker end), "no setup scene")
        return scene:GetWidth(), scene:GetHeight(), scene:GetScale(), M.cache.home.height
    end
    local metrics = M.GetContentMetrics
    M.GetContentMetrics = function() return width, 300 end
    for _, sizes in ipairs({ { 1003, 845 }, { 845, 1003 }, { 963, 844 } }) do
        width = sizes[1]
        assert(M.OpenUnitFrameSetup())
        local kept = SelectHome(true)
        width = sizes[2]
        assert(SelectHome() == kept, "the resize rebuilt the setup")
        local sceneWidth, sceneHeight, scale, page = Fit()
        SelectHome(true)
        local freshWidth, _, freshScale = Fit()
        assert(sceneWidth * scale <= freshWidth * freshScale + 1 and math.abs(page - sceneHeight * scale - 24) < 0.01,
            ("setup resized from %d to %d: %.0f x%.4f, height %.1f"):format(sizes[1], sizes[2], sceneWidth, scale, page))
    end
    M.GetContentMetrics = metrics
end

width = 740
assert(M.OpenUnitFrameSetup())
Settle()
-- A cached setup card must follow a switch made from Profiles.
do
    local old = mw.env.MSUF_ActiveProfile
    mw.env.MSUF_ActiveProfile = "Setup test"
    SelectHome(false)
    local dp = assert(Find(M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title:GetText() == M.Tr("Preset")
    end))
    assert(dp.values[1].label == M.Tr("Current profile") .. "  -  Setup test", "stale active profile in the preset list")
    mw.env.MSUF_ActiveProfile = old
    SelectHome(false)
end
-- A v1 Suite without staged setup must not receive the new preview request.
do
    local previous = mw.env.MSUFSuite
    local calls = 0
    local host = { ProfileImportReview = { Factory = function() return { player = {} } end } }
    local mock = { version = 1, OpenInstaller = function() calls = calls + 1 return true end,
        OpenAfterUnitFrameSetup = function() return true end }
    local env = { MSUFSuite = { API = mock } }
    setmetatable(env, { __index = _G })
    env._G = env
    local loadLink = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_SuiteLink.lua"))
    setfenv(loadLink, env)
    loadLink("MidnightSimpleUnitFrames", host)
    local link = host.SuiteLink
    assert(not link.CanPreviewSetup() and link.CanContinueSetup())
    assert(not link.OpenInstaller("default", {}) and calls == 0, "legacy Suite received a staging request")
    assert(link.OpenInstaller() and calls == 1, "legacy Dashboard launch broke")
    mock.PreviewSetup = function(key, request)
        assert(key == "default" and request.factory == host.ProfileImportReview.Factory)
        return true
    end
    assert(link.CanPreviewSetup() and link.OpenInstaller("default", {}) and calls == 1)
    assert(mw.env.MSUFSuite == previous)
    previewCapable = false
    SelectHome(true)
    assert(not Button("Customize frames") and Button("Continue with these frames"),
        "an older Suite must keep the frame-first route without an unsafe preview")
    previewCapable = true
    SelectHome(true)
end
local callsBefore = installerCalls
local fullLayout = assert(Button("Full setup"))
assert(Button("Customize frames"), "the frame-first route disappeared with Suite")
fullLayout:Click()
Settle()
assert(installerCalls == callsBefore + 1 and not M.IsUnitFrameSetupActive(), "full-layout choice did not open the normal Suite installer")
assert(mw.env.MSUF_ActiveProfile == originalProfile and general.msufUiScale == originalScale,
    "previewing Suite layouts applied a Core preset or changed its scale")

-- Verify live settings, profile isolation, and the inherited group-color edge through the real setup and profile APIs.
installed = false
local function SelectStyle(label, mode)
    local dropdown = assert(Find(M.cache.home.wrapper, function(widget)
        return (widget._msuf2OnValueChanged or widget._msuf2TileFace) and widget._msuf2Title:GetText() == M.Tr(label)
    end), label)
    if dropdown._msuf2TileFace then
        for _, tile in ipairs(dropdown.buttons) do if tile._msuf2Value == mode then tile:Click() end end
        assert(dropdown:GetValue() == mode, label .. " ignored its tile")
    else
        dropdown:SetValue(mode)
        dropdown._msuf2OnValueChanged(mode)
    end
    return dropdown
end
-- This menu fixture does not simulate the unrelated native modules the full profile switch starts.
-- Copying and color application use the real profile storage and apply service.
mw.env.MSUF_SwitchProfile = function(name)
    local profile = assert(mw.env.MSUF_GlobalDB.profiles[name])
    local key = core.Require("MSUF_GetCharKey", "dashboard setup test")()
    mw.env.MSUF_GlobalDB.char[key].activeProfile = name
    mw.env.MSUF_ActiveProfile, mw.env.MSUF_DB = name, profile
    return true
end
local before = mw.env.MSUF_DB
before.general.barMode, before.general.enableHealthGradient, before.gf_party.gfBarMode = "gradient", false, nil
before.general.healthGradientLowR = .2
local oldUnitMode = before.player.healthColorMode
assert(M.Open("home"))
assert(M.OpenUnitFrameSetup())
Settle()
SelectStyle("Preset", "current")
local unit = SelectStyle("Unit frame colors", "gradient")
local group = SelectStyle("Group frame colors", "profile")
-- Five tiles in one row at desktop width, two columns in a narrow menu; the group's choice sits below the unit's.
local function CheckTiles(columns)
    local unitRow, groupRow = unit:GetParent(), group:GetParent()
    assert(unitRow:GetWidth() <= unitRow:GetParent():GetWidth() - 40, "the color tiles leave the page")
    assert(-select(5, groupRow:GetPoint()) >= unitRow:GetHeight() - select(5, unitRow:GetPoint()), "the color choices overlap")
    local first = select(5, unit.buttons[1]:GetPoint())
    for index, tile in ipairs(unit.buttons) do
        assert((select(5, tile:GetPoint()) == first) == (index <= columns), "wrong number of color tiles in a row")
    end
end
CheckTiles(5)
do
    -- The sample shows the red, yellow and green this setup writes, whatever gradient the active profile has.
    local sample
    for _, tile in ipairs(unit.buttons) do if tile._msuf2Value == "gradient" then sample = tile.sample end end
    local low, seen = sample.low, nil
    local set = low.SetGradient
    low.SetGradient = function(self, way, from, to) seen = { from, to } return set(self, way, from, to) end
    unit:SetValue("gradient")
    low.SetGradient = set
    assert(seen[1].r == 1 and seen[1].g == 0 and seen[2].r == 1 and seen[2].g == 1, "the gradient tile shows the active profile's colors")
end
assert(mw.env.MSUF_DB == before and not before.general.enableHealthGradient and before.player.healthColorMode == oldUnitMode,
    "changing the selection wrote into the active profile before applying")
Button("Apply and reload"):Click()
Settle()
local styled = mw.env.MSUF_DB
assert(styled ~= before and before.general.healthGradientLowR == .2 and before.player.healthColorMode == oldUnitMode,
    "colors were written into the original saved profile")
assert(styled.player.healthColorMode == "GRADIENT" and styled.general.enableHealthGradient
    and styled.general.healthGradientLowR == 1 and styled.general.healthGradientMidG == 1
    and styled.general.healthGradientHighR == 0 and styled.general.healthGradientHighG == 1,
    "unit frames did not receive the staged red/yellow/green gradient")
assert(styled.gf_party.gfBarMode == "CLASS", "unit gradient changed a group left on its effective profile colors")
assert(reloads == 2 and cues == 2, "standalone and shared launch feedback did not fire exactly once per success")

width = 428
assert(M.Open("home"))
assert(M.OpenUnitFrameSetup())
Settle()
unit = SelectStyle("Unit frame colors", "dark")
group = SelectStyle("Group frame colors", "gradient")
CheckTiles(2)
Button("Apply and reload"):Click()
Settle()
styled = mw.env.MSUF_DB
assert(styled.player.healthColorMode == "DARK"
    and styled.gf_party.gfBarMode == "GRADIENT" and styled.gf_party.healthGradientLowR == 1
    and styled.gf_party.healthGradientMidG == 1 and styled.gf_party.healthGradientHighG == 1,
    "global frame preset failed to apply independent group and unit styles")
assert(reloads == 3 and cues == 3, "a completed compact setup did not reload once")

-- Saving custom frames applies them before Suite setup. Preview stages both colors without an import.
installed, needsSetup = true, true
local suitePresets, importProfile, continueSetup =
    core.SuiteLink.SetupFramePresets, mw.env.MSUF_ImportIntoNewProfile, core.SuiteLink.ContinueSetup
local imported, handed = {}, {}
core.SuiteLink.SetupFramePresets = function() return { { name = "Suite Test Preset", compact = "!test", key = "suite-test" } } end
mw.env.MSUF_ImportIntoNewProfile = function(name, text) imported[#imported + 1] = name .. "=" .. text return true end
local staged
core.SuiteLink.OpenInstaller = function(key, preview)
    staged = preview
    handed[#handed + 1] = "installer:" .. tostring(key)
    return true
end
core.SuiteLink.ContinueSetup = function(onBack, key)
    handed[#handed + 1] = "continue:" .. tostring(key)
    return onBack == M.OpenUnitFrameSetup
end
-- exit, unit pick, stored unit mode, group pick, stored group mode (the group editor's spelling).
for _, case in ipairs({
    { "Full setup", "class", "CLASS", "unified", "unified" },
    { "Customize frames", "unified", "UNIFIED", "dark", "dark" },
}) do
    local exit, unitPick, unitMode, groupPick, groupMode = unpack(case)
    width = exit == "Customize frames" and 1040 or 428
    assert(M.Open("home"))
    assert(M.OpenUnitFrameSetup())
    Settle()
    assert(not SceneTexts():find("1 / 2", 1, true), "the Suite card still counts its own step")
    SelectStyle("Preset", "Suite Test Preset")
    local labels = {}
    for _, style in ipairs(SelectStyle("Unit frame colors", unitPick).values) do labels[#labels + 1] = style.label end
    assert(table.concat(labels, ",") == "Profile colors,Dark mode,Class colors,Health gradient,Unified",
        "the card must offer Suite Setup's health bar colors: " .. table.concat(labels, ","))
    SelectStyle("Group frame colors", groupPick)
    mw.env.MSUF_DB.player.healthColorMode, mw.env.MSUF_DB.gf_party.gfBarMode = "DARK", "CLASS"
    assert(Button(exit), "missing " .. exit):Click()
    Settle()
    if exit == "Customize frames" then
        for i = 1, 2 do
            assert(Button("Next"), "frame details step " .. i):Click()
            Settle()
        end
        assert(#imported == 0, "customization committed before confirmation")
        assert(Button("Save frames and continue")):Click()
        Settle()
    end
    assert(not M.IsUnitFrameSetupActive())
    if exit == "Full setup" then
        assert(#imported == 0 and mw.env.MSUF_DB.player.healthColorMode == "DARK"
            and mw.env.MSUF_DB.gf_party.gfBarMode == "CLASS", "Preview wrote to the active profile")
        assert(staged.unit == unitPick and staged.group == groupPick and staged.onBack == M.OpenUnitFrameSetup)
    else
        assert(mw.env.MSUF_DB.player.healthColorMode == unitMode and mw.env.MSUF_DB.gf_party.gfBarMode == groupMode,
            exit .. " dropped the picked colors")
    end
end
assert(table.concat(imported, ",") == "Suite Test Preset=!test", "a Suite exit dropped the picked preset")
assert(table.concat(handed, ",") == "installer:suite-test,continue:suite-test", "Suite Setup did not receive the picked preset key")
assert(reloads == 3 and cues == 4, "only applying a preset should play a success cue")
-- An explicit non-factory choice must remain distinguishable from a plain Dashboard launch.
-- The menu fixture has no native factory decoder. As above, record creation and switching.
mw.env.MSUF_CreateProfile = function(name) created[#created + 1] = name return true end
mw.env.MSUF_SwitchProfile = function(name) switched[#switched + 1] = name return true end
for _, choice in ipairs({ "current", "default" }) do
    assert(M.Open("home"))
    assert(M.OpenUnitFrameSetup())
    Settle()
    SelectStyle("Preset", choice)
    local before = #handed
    assert(Button("Full setup")):Click()
    Settle()
    assert(#handed == before + 1 and handed[#handed] == "installer:" .. choice,
        choice .. " frame selection was mistaken for a Dashboard launch: " .. tostring(handed[#handed]))
end
assert(#created == 1 and #switched == 1, "preview created or switched a profile")
-- Going back restores the selected preview without committing setup.
do
    local launch = core.OpenOptionsFromLauncher
    core.OpenOptionsFromLauncher = function(page, opened)
        assert(M.Open(page))
        opened()
        return true
    end
    assert(staged.onBack("Suite Test Preset"))
    Settle()
    local dropdown = assert(Find(M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title:GetText() == M.Tr("Preset")
    end))
    assert(dropdown:GetValue() == "Suite Test Preset", "Back discarded the newly previewed preset")
    assert(Button("Full setup")):Click()
    Settle()
    assert(#created == 1 and #switched == 1 and #imported == 1, "preview changed profiles")
    M.frame:Hide()
    core.OpenOptionsFromLauncher = launch
end
mw.env.MSUF_CreateProfile, mw.env.MSUF_SwitchProfile = createProfile, switchProfile
-- Leaving the card while Suite Setup is still owed says where it waits.
local said, statusFeedback = {}, M.ShowStatusFeedback
M.ShowStatusFeedback = function(text) said[#said + 1] = text end
assert(M.Open("home"))
assert(M.OpenUnitFrameSetup())
Settle()
assert(Button("Open full settings")):Click()
Settle()
assert(table.concat(said, "\n"):find(M.Tr("Suite Setup is waiting on the Dashboard."), 1, true),
    "leaving the card did not say where Suite Setup waits")
M.ShowStatusFeedback, core.SuiteLink.SetupFramePresets, mw.env.MSUF_ImportIntoNewProfile, core.SuiteLink.ContinueSetup =
    statusFeedback, suitePresets, importProfile, continueSetup
mw.env.ReloadUI, mw.env.PlaySoundFile, mw.env.MSUF_SwitchProfile = reload, playSound, switchProfile

print("PASS Dashboard resize, Changelog tabs, frame setup lifecycle, first-run persistence and Suite Setup (" .. flavor .. ")")
