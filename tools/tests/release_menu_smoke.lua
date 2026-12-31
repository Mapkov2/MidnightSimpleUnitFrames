-- Real shipped graph and the existing schema projection capture, without
-- slicing or matching product source. Build every registered page and section.
local root, flavor = assert(arg[1]), assert(arg[2])
local function CheckNavHover(material, accent)
    local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local mw = World.Open(root, flavor, { clientScriptBindings = true, beforeOptions = function(world)
        local g = world.core.History.EnsureDB().general
        g.menuAppearancePreset, g.menuAccent = material, accent
        if accent == "custom" then g.menuAccentColor = "ffffff" end
        g.reduceMotion, g.mapkoSkinMenus, g.menuAccentTintSurfaces = true, false, false
    end })
    local M, T = mw.M, mw.M.Theme
    local p, home = M.navButtons.profiles, M.navButtons.home
    assert(T.menuAppearancePreset == material and not mw.core.MenuSkin.IsActive())
    assert(T.MenuAccentActive() == (accent ~= "midnight"))
    assert(p:IsEnabled() and p:GetWidth() > 32 and not p._msuf2Active and home._msuf2Active)
    local function SameInk(button, color)
        local r, g, b, a = button._msuf2Label:GetTextColor()
        return r == color[1] and g == color[2] and b == color[3] and a == 1
    end
    local function Over(f, b)
        local a = f[4]
        return { f[1]*a + b[1]*(1-a), f[2]*a + b[2]*(1-a), f[3]*a + b[3]*(1-a) }
    end
    local function Linear(x) return x <= .04045 and x/12.92 or ((x+.055)/1.055)^2.4 end
    local function Lum(c) return .2126*Linear(c[1]) + .7152*Linear(c[2]) + .0722*Linear(c[3]) end
    assert(SameInk(p, T.colors.navText))
    World.FireScript(p, "OnEnter")
    mw:RunTimers()
    p:RefreshVisual()
    assert(p._msuf2Hover and p._msuf2Fill.M:IsShown() and p._msuf2Edge.M:IsShown())
    local gradient, edge = p._msuf2Fill.M.gradientAlpha, { p._msuf2Edge.M:GetVertexColor() }
    local ink = Lum({ p._msuf2Label:GetTextColor() })
    for i = 2, 6, 4 do
        local fill, rail = { unpack(gradient, i, i+3) }, T.colors.panelNav
        local surface = material == "modernMSUF" and Over(fill, Over(edge, rail)) or Over(edge, Over(fill, rail))
        local bg = Lum(surface)
        local ratio = (math.max(ink, bg)+.05) / (math.min(ink, bg)+.05)
        assert(ratio >= 4.5, material .. "/" .. accent .. " Profiles hover contrast " .. ratio)
    end
    if accent == "midnight" then assert(SameInk(p, T.colors.navHeaderHover)) end
    World.FireScript(p, "OnLeave")
    mw:RunTimers()
    assert(SameInk(p, T.colors.navText) and p._msuf2SelectionMotion.selected == home)
    if accent ~= "midnight" then
        World.FireScript(home, "OnEnter")
        mw:RunTimers()
        assert(SameInk(home, T.colors.navTextActive), "selected hover lost selection ink")
    end
end
CheckNavHover("modernMSUF", "violet")
if flavor == "Mainline" then
    CheckNavHover("modernMSUF", "midnight")
    CheckNavHover("modernMSUF", "custom")
    CheckNavHover("midnightBlue", "custom")
end
if arg[3] == "nav-hover" then return end

local initial = assert(loadfile(root .. "/tools/menu_schema_initial.lua"))()(root, flavor)
local mw, M = initial.world, initial.menu
if flavor == "Forever" then
    local swing = assert(M.navButtons.swingtimers, "missing Swing Timers navigation button")
    assert(swing._msuf2NavIcon, "Swing Timers navigation button has no icon")
end
local pages, failures, projected = initial.pages, initial.failures, initial.count
local expected = assert(tonumber(arg[3]), "exact schema projection count required")
assert(projected == expected, string.format("schema projection count: expected %d, built %d", expected, projected))

-- Query and navigate the exact result, as a real search result click does.
local hit
M.Search._CoreAPI.OpenSearchResults("player power bar height")
for _ = 1, 30 do
    if #mw.world.widgets.timers == 0 then break end
    mw:RunTimers(1000)
end
assert(not M.searchResultsPending, "search did not finish its deferred build")
for _, row in ipairs(M.searchResults or {}) do
    if row.exactTarget and row.exactTarget.settingKey == "player.powerBarHeight" then hit = row break end
end
assert(hit, "player power bar height query found no setting row")
assert(mw:Select("opt_misc"), "could not leave search target page")
local selected, _, exact = M.Search.OpenTarget(hit.key, hit.label, hit.anchorFallback or hit.label,
    hit.anchor, hit.route, hit.exactTarget)
mw:RunTimers()
local record, widget = M.RuntimeControlCatalog.ResolveExactTarget(hit.key, hit.exactTarget)
assert(selected == true and exact == true and widget and record, "search did not reach exact control")
-- A player setting is indexed under its source and displayed by the shared editor.
assert(M.activeKey == "uf_editor", "search did not open the unit editor")
local ui = assert(M.cache.uf_editor.editorUI)
local setting = assert(ui.inspectedSetting, "no setting selected after search")
assert(ui.scope == "player" and ui.inspectedKey == "Power" and setting.savedKey == "player.powerBarHeight"
    and setting.control == record.controlId and widget:IsVisible(), "search selected the wrong unit or setting")
local anchor = record.anchor or widget
while anchor do
    assert(anchor:IsShown(), "search control has a hidden ancestor")
    anchor = anchor:GetParent()
end
assert(#failures == 0, flavor .. " page build failures:\n" .. table.concat(failures, "\n"))
print(string.format("menu: %s, %d pages / %d projected controls; query and exact navigation passed", flavor, #pages, projected))
