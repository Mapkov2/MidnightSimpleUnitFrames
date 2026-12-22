-- menu_nav_rail_fold_smoke.lua <root> <client>
-- The rail's menu button folds the navigation to its icons and back:
--  1 folded, the rail is 48 wide and the page area gains the 152 it gave up; page buttons show only their
--    centered icon and name themselves in the tooltip, group titles are rules and every page shows, also the
--    pages of a folded group; unfolded, everything is as before, the folded group included, the page names keep
--    their font and the selection pill its width (the client's OnShow and OnSizeChanged run by hand here);
--  2 the folded rail keeps its icons when "Show navigation icons" is off;
--  3 the "auto" rail stays full on moderate shrinks (1550, 1400, 1100), folds automatically only in the
--    smallest window stage (< 1044, even over a legacy saved "full"), opens back up when widened (>= 1044),
--    keeps the button usable as a temporary peek below 1044, and saves manual "mini" / "auto" above 1044;
--  4 a rail saved folded is built folded; a smallest window saved full still opens folded.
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
    local width = math.min(surface:GetWidth(), surface._msuf2NavPillVisualWidth or surface:GetWidth())
    local setSize = pill.texture.SetSize
    pill.texture.SetSize = function() error("unchanged rail repainted its selection geometry") end
    RunHooks(surface, "OnSizeChanged")
    pill.texture.SetSize = setSize
    for _, tex in ipairs({ pill.texture, pill.glow, pill.hoverWash, pill.sheen }) do
        local point, parent, relative = tex:GetPoint(1)
        if point ~= "TOPLEFT" or parent ~= surface or relative ~= "TOPLEFT" then return false end
        if tex:GetWidth() ~= width or tex:GetHeight() ~= surface:GetHeight() then return false end
    end
    return true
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

-- 3 Moderate shrinks keep the auto rail full; only the smallest stage (< 1044) auto-folds,
-- and widening back above 1044 opens it again.
for _, width in ipairs({ 1550, 1400, 1100, 1044 }) do
    Resize(width)
    Check(M.navRail == "auto" and nav:GetWidth() == 200,
        "the auto rail folded too early in a " .. width .. " wide window")
end
Resize(1043)
Check(M.navRail == "auto" and nav:GetWidth() == 48, "the auto rail did not fold in a 1043 wide window")
Resize(900)
Check(nav:GetWidth() == 48 and M.GetContentMetrics() == 900 - 48 - 32,
    "the smallest window stage did not stay folded")
Resize(1100)
Check(M.navRail == "auto" and nav:GetWidth() == 200, "widening out of the smallest stage did not unfold the rail")
-- Legacy saved "full" still auto-folds in the smallest stage and opens again when widened.
M.PersistMenuStateValue("navRail", "full")
Resize(900)
Check(nav:GetWidth() == 48 and M.GetContentMetrics() == 900 - 48 - 32,
    "the smallest window stage did not auto-fold over a saved full choice")
Click()
Check(nav:GetWidth() == 200 and M.GetContentMetrics() == 900 - 200 - 32,
    "the menu button did not peek the rail open in the smallest window stage")
Click()
Check(nav:GetWidth() == 48, "the menu button did not fold the peeked rail back")
Click()
Resize(960)
Check(nav:GetWidth() == 48, "resizing in the smallest window stage kept the peeked rail open")
Click()
win:Hide()
M.ApplyMenuFrameScale(win)
Check(nav:GetWidth() == 48, "hiding the menu kept the peeked rail open")
win:Show()
Resize(1400)
Check(nav:GetWidth() == 200, "widening out of the smallest stage did not restore the full rail")
Click()
Check(M.navRail == "mini" and nav:GetWidth() == 48, "the menu button did not fold the rail at 1400")
Check(M.EnsurePersistentMenuState().navRail == "mini", "the folded choice is not saved")
Resize(1700)
Check(nav:GetWidth() == 48, "widening overrode a manual mini choice")
Click()
Check(M.navRail == "auto" and nav:GetWidth() == 200, "unfolding did not return to auto")
Check(M.EnsurePersistentMenuState().navRail == "auto", "the auto choice is not in the saved menu state")

-- 4 A rail saved folded is built folded; a smallest window saved full still opens folded.
local saved = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true, open = false })
saved.M.PersistMenuStateValue("navRail", "mini")
assert(saved:OpenNativePage("home") ~= false, "the second menu did not open")
saved:RunTimers()
local home = saved.M.navButtons.home
Check(saved.M.nav:GetWidth() == 48 and home:GetWidth() == 32, "a rail saved folded was built full")
Check(not home._msuf2Label:IsShown() and IconCentered(home), "a rail built folded shows page names")

local compactSaved = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true, open = false })
compactSaved.M.PersistMenuStateValue("navRail", "full")
compactSaved.M.GetGeneralDB().msuf2WindowW = 900
assert(compactSaved:OpenNativePage("home") ~= false, "the compact menu did not open")
compactSaved:RunTimers()
Check(compactSaved.M.nav:GetWidth() == 48, "a smallest window saved full opened with an expanded rail")
print(("menu_nav_rail_fold_smoke %s: ok (%d checks)"):format(client, checked))
