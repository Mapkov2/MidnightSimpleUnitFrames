-- menu_header_links_smoke.lua <root> <client>
-- The menu header links: logo and "MSUF" copy msuf.dev, the Core and Suite versions copy their CurseForge pages, through
-- the menu's copy popup. No Suite, no Suite target; a hidden line or brand leaves no target; the window still drags there.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true, locale = "enUS" })
local M, core, env = mw.M, mw.core, mw.env
M.BuildFirstLoadDashboardScene = function() return false end
local suite
core.SuiteLink.GetOverview = function() return suite end

local function Drain()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("menu timers did not drain")
end
local function Visible(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end
core.Client.AddonVersion = "8.0"
assert(M.Open("home") ~= false)
Drain()
MenuWorld.FireVisibilityScripts(M.frame)
local win, status, nav = M.frame, M.frame.status, M.frame.nav
local brand = assert(nav._msuf2BrandLink, "the logo and name are no link")
local version = assert(status.versionLink, "the Core version is no link")
local suiteLink = assert(status.suiteLink, "no Suite version link")

local function Popup()
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame._msufEditBox then return frame end
    end
end
local function Copies(button, url)
    assert(Visible(button), url .. ": the link is not shown")
    button:Click("LeftButton")
    local popup = assert(Popup(), "no copy popup")
    assert(popup:IsShown(), url .. ": the popup did not open")
    MenuWorld.FireScript(popup, "OnShow")
    assert(popup._msufEditBox:GetText() == url, url .. ": copied " .. tostring(popup._msufEditBox:GetText()))
    popup:Hide()
end
-- The stubs run no layout: give the header its width.
local function Width(width)
    status:SetSize(width, 60)
    MenuWorld.FireScript(status, "OnSizeChanged", width, 60)
end
Width(1460)
Copies(brand, "https://msuf.dev/")
Copies(version, "https://www.curseforge.com/wow/addons/midnightsimpleunitframes")
assert(not Visible(suiteLink), "without the Suite its link is still a target")

suite = { version = "1.2" }
win._msuf2StatusSession = nil
win:RefreshStatus()
assert(status.suiteText:GetText():find("v1.2", 1, true), "no Suite version")
assert(not status.versionText:GetText():find("Suite", 1, true), "the Core target covers the Suite version")
Copies(suiteLink, "https://www.curseforge.com/wow/addons/msuf-suite")
Copies(version, "https://www.curseforge.com/wow/addons/midnightsimpleunitframes")

-- Each target covers its own text and nothing else: Core ends before Suite starts.
local _, coreAnchor = status.versionText:GetPoint(1)
assert(coreAnchor == status.suiteText, "the Core version does not end left of the Suite version")
for button, text in pairs({ [version] = status.versionText, [suiteLink] = status.suiteText }) do
    local _, left = button:GetPoint(1)
    local _, right = button:GetPoint(2)
    assert(left == text and right == text, "a version target does not sit on its own text")
end

-- A narrow header hides the lines and their targets; a wide one brings them back.
Width(560)
assert(status._msuf2HeaderStacked and not version:IsShown() and not suiteLink:IsShown(), "narrow: a hidden line kept its target")
Width(1460)
assert(version:IsShown() and suiteLink:IsShown(), "wide: the version targets did not return")

-- A status message covers the version lines: no target there until it ends, also across a relayout.
local function Targets() return version:IsShown(), suiteLink:IsShown() end
local function Feedback(during)
    M.ShowStatusFeedback("Saved", "ok", 1)
    local core_, suite_ = Targets()
    assert(not core_ and not suite_, "a status message left an invisible version target")
    if during then during() end
    Drain()
    -- The stubs finish no animation: end the message's fade-out as the client does.
    MenuWorld.FireScript(assert(status.feedbackText._msuf2AlphaFade, "no fade-out"), "OnFinished")
    assert(status.feedbackText:GetText() == "", "the status message did not end")
end
Feedback(function()
    Width(1300)
    local core_, suite_ = Targets()
    assert(not core_ and not suite_, "a relayout brought a covered target back")
end)
assert(version:IsShown() and suiteLink:IsShown(), "the version targets did not return after the message")
Feedback(function() Width(560) end)
assert(not version:IsShown() and not suiteLink:IsShown(), "narrow: the message's end brought a hidden target back")
Width(1460)
local reported = suite
suite = nil
status.suiteText:SetText("")
Width(1460)
Feedback()
assert(version:IsShown() and not suiteLink:IsShown(), "without the Suite the message's end brought its target back")
suite = reported
status.suiteText:SetText("MSUF Suite v1.2")
Width(1460)

-- The window drags from a link as it does from the header behind it.
local starts, stops = 0, 0
local begin, finish = win._msuf2BeginWindowDrag, win._msuf2FinishWindowDrag
win._msuf2BeginWindowDrag = function() starts = starts + 1 end
win._msuf2FinishWindowDrag = function() stops = stops + 1 end
for _, button in ipairs({ brand, version, suiteLink }) do
    -- A short drag releases over the link, so the client also clicks it.
    MenuWorld.FireScript(button, "OnMouseDown", "LeftButton")
    MenuWorld.FireScript(button, "OnDragStart")
    button:Click("LeftButton")
    MenuWorld.FireScript(button, "OnDragStop")
    assert(not Popup():IsShown(), "a drag also opened the copy popup")
    MenuWorld.FireScript(button, "OnMouseDown", "LeftButton")
    button:Click("LeftButton")
    assert(Popup():IsShown(), "the click after a drag was swallowed")
    Popup():Hide()
end
assert(starts == 3 and stops == 3, "a link swallowed the window drag")
win._msuf2BeginWindowDrag, win._msuf2FinishWindowDrag = begin, finish

-- Hiding a hovered link releases the shared tooltip.
local tip, owner = env.GameTooltip, nil
function tip:SetOwner(value) owner = value end
function tip:GetOwner() return owner end
function tip:AddLine() end
for _, button in ipairs({ brand, version, suiteLink }) do
    MenuWorld.FireScript(button, "OnEnter")
    assert(owner == button and tip:IsShown(), "no tooltip on a link")
    MenuWorld.FireScript(button, "OnHide")
    assert(not tip:IsShown(), "a hidden link kept the tooltip")
end

-- The menu button beside the logo still folds the rail, and a folded rail has no brand target.
nav._msuf2NavMenuButton:Click("LeftButton")
Drain()
assert(nav._msuf2NavMini and not Visible(brand), "the folded rail kept the brand target")
nav._msuf2NavMenuButton:Click("LeftButton")
Drain()
assert(not nav._msuf2NavMini and Visible(brand), "the unfolded rail lost the brand target")
print("menu_header_links_smoke " .. flavor .. ": brand, Core and Suite links copy their pages; absent, narrow and folded leave no target; drag and tooltip kept")
