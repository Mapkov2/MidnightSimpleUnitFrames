-- menu_nav_rail_fold_smoke.lua <root> <client>
-- The rail's menu button folds the navigation to its icons and back:
--  1 folded, the rail is 48 wide and the page area gains the 152 it gave up; page buttons show only their
--    centered icon and name themselves in the tooltip, group titles are rules and every page shows, also the
--    pages of a folded group; unfolded, everything is as before, the folded group included, the page names keep
--    their font and the selection pill its width (the client's OnShow and OnSizeChanged run by hand here);
--  2 the folded rail keeps its icons when "Show navigation icons" is off;
--  3 the "auto" rail folds below a 1580 wide window; the button's choice goes back to "auto" when it matches
--    what the window width does on its own, and the choice is saved with the menu state;
--  4 a rail saved folded is built folded.
local root, client = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true })
local M, env = mw.M, mw.env
env.UIParent.width, env.UIParent.height = 2560, 1440
local win, nav = assert(M.frame), assert(M.nav)
local menuButton = assert(nav._msuf2NavMenuButton, "the rail has no menu button")
local created = assert(nav._msuf2NavCreated)
local checked = 0
local function Check(ok, message)
    assert(ok, client .. ": " .. message)
    checked = checked + 1
end
local function Resize(width)
    win:SetSize(width, 860)
    win:GetScript("OnSizeChanged")(win)
    mw:RunTimers()
end
local function Click()
    menuButton:Click()
    mw:RunTimers()
end
local function TooltipOn(btn)
    local enabled = btn._msuf2TTEnabled
    for _, entry in ipairs(btn._msuf2TTList or {}) do enabled = entry.enabled or enabled end
    return enabled ~= nil and enabled(btn) == true
end
local function IconCentered(btn)
    local point = btn._msuf2NavIcon and btn._msuf2NavIcon:GetPoint(1)
    return point == "CENTER"
end
local function RunHooks(frame, name)
    for _, hook in ipairs(frame._clientHooks and frame._clientHooks[name] or {}) do hook(frame) end
end
local selection = assert(nav._msuf2NavList._msuf2SelectionMotions, "the rail has no selection")[1]
local surface = selection.driver.art
local function PillFits()
    RunHooks(surface, "OnSizeChanged")
    local pill = surface._msuf2NavPillArt
    if not pill then return true end
    local width = surface:GetWidth()
    return pill.texture:GetWidth() == math.min(width, surface._msuf2NavPillVisualWidth or width)
end
local fonts = {}
for key, btn in pairs(M.navButtons) do fonts[key] = btn._msuf2Label._msuf2FontRole end

Resize(1700)
Check(M.navRail == "auto" and nav:GetWidth() == 200, "a fresh rail is not the full auto rail")
local fullW = M.GetContentMetrics()
local group
for _, item in ipairs(created) do
    if item.kind == "page" and item.group and item.button:IsShown() then group = item.group break end
end
Check(group ~= nil, "no group with a visible page")
M.SetNavGroupOpen(group, false)
nav:_msuf2NavReflow()

-- 1 Fold and unfold.
Click()
Check(M.navRail == "mini" and nav:GetWidth() == 48, "the menu button did not fold the rail")
Check(M.GetContentMetrics() == fullW + 152, "the page area did not take the rail's width")
Check(not nav._msuf2BrandTitle:IsShown(), "the brand name stays in the folded rail")
local pages = 0
for _, item in ipairs(created) do
    local btn, row = item.button, item.frame
    if btn and not btn._msuf2NavHidden and btn:IsShown() then
        pages = pages + 1
        Check(btn:GetWidth() == 32 and not btn._msuf2Label:IsShown(), "a folded page button still shows its name")
        Check(btn._msuf2NavIcon:IsShown() and IconCentered(btn), "a folded page button has no centered icon")
        Check(TooltipOn(btn), "a folded page button does not name itself in its tooltip")
    elseif btn and item.group == group and not btn._msuf2NavHidden then
        Check(false, "the folded rail hides a page of a folded group")
    elseif row and row:IsShown() then
        Check(not row._msuf2NavTitleText:IsShown() and row._msuf2NavMiniRule:IsShown(), "a group title is not a rule")
    end
end
Check(pages > 4, "the folded rail shows too few pages")
Check(menuButton._msuf2TooltipWired == "manual", "the menu button does not name itself")
for _, btn in pairs(M.navButtons) do if btn:IsShown() then RunHooks(btn, "OnShow") end end
Check(PillFits(), "the selection pill is wider than the folded button")
Click()
Check(PillFits(), "the selection pill kept the folded width")
for key, btn in pairs(M.navButtons) do
    Check(btn._msuf2Label._msuf2FontRole == fonts[key], "a page name kept the folded rail's font: " .. key)
end
Check(M.navRail == "auto" and nav:GetWidth() == 200 and M.GetContentMetrics() == fullW, "unfolding did not restore the rail")
for _, item in ipairs(created) do
    local btn, row = item.button, item.frame
    if btn and item.group == group then
        Check(not btn:IsShown(), "unfolding opened a folded group")
    elseif btn and btn:IsShown() then
        Check(btn:GetWidth() > 100 and btn._msuf2Label:IsShown() and not IconCentered(btn), "a page button did not get its name back")
    elseif row and row:IsShown() then
        Check(row._msuf2NavTitleText:IsShown() and not row._msuf2NavMiniRule:IsShown(), "a group title did not come back")
    end
end
M.SetNavGroupOpen(group, true)
nav:_msuf2NavReflow()

-- 2 Icons off: only the folded rail keeps them.
local general = M.GetGeneralDB()
local iconsSetting = general.showNavigationIcons
general.showNavigationIcons = false
M.RefreshNavIconVisibility()
local sample = M.navButtons.home
Check(not sample._msuf2NavIcon:IsShown(), "icons stay on in the full rail with the setting off")
Click()
Check(sample._msuf2NavIcon:IsShown(), "the folded rail lost its icons with the setting off")
Click()
Check(not sample._msuf2NavIcon:IsShown(), "unfolding kept the icons with the setting off")
general.showNavigationIcons = iconsSetting
M.RefreshNavIconVisibility()

-- 3 Auto folds a narrow window; a matching choice goes back to auto.
Resize(1400)
Check(M.navRail == "auto" and nav:GetWidth() == 48, "the auto rail did not fold in a 1400 wide window")
Click()
Check(M.navRail == "full" and nav:GetWidth() == 200, "the menu button did not open the rail in a narrow window")
Resize(1500)
Check(nav:GetWidth() == 200, "a resize overrode the player's choice")
Click()
Check(M.navRail == "auto" and nav:GetWidth() == 48, "folding in a narrow window did not go back to auto")
Check(M.EnsurePersistentMenuState().navRail == "auto", "the rail choice is not in the saved menu state")
Resize(1700)
Check(nav:GetWidth() == 200, "the auto rail did not open again in a wide window")
Click()
Check(M.EnsurePersistentMenuState().navRail == "mini", "the folded choice is not saved")
Click()
Check(M.navRail == "auto", "the rail did not end on auto")

-- 4 A rail saved folded is built folded.
local saved = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true, open = false })
saved.M.PersistMenuStateValue("navRail", "mini")
assert(saved:OpenNativePage("home") ~= false, "the second menu did not open")
saved:RunTimers()
local home = saved.M.navButtons.home
Check(saved.M.nav:GetWidth() == 48 and home:GetWidth() == 32, "a rail saved folded was built full")
Check(not home._msuf2Label:IsShown() and IconCentered(home), "a rail built folded shows page names")
print(("menu_nav_rail_fold_smoke %s: ok (%d checks)"):format(client, checked))
