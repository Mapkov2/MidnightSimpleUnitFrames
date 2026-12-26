-- menu_font_scope_reuse_smoke.lua <root> <flavor> [original-source-root]
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local setters = {}
-- A replay loads the candidate's copy of a file when it has one.
local function Replayed(path, relative)
    local candidate = arg[3] .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/" .. relative
    local f = io.open(candidate, "rb")
    if f then f:close() return candidate end
    return path
end
local mw = MenuWorld.Open(root, flavor, { page = "opt_fonts", clientScriptBindings = true, beforeCore = function(world)
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        if path:match("MSUF_Menu2_Fonts.lua$") then
            local gp = self.core.MSUF2.GlobalPage
            local build = gp.BuildScopeOverrideSection
            gp.BuildScopeOverrideSection = function(ctx, b, opts)
                setters[#setters + 1] = opts.setValue
                return build(ctx, b, opts)
            end
            if arg[3] then path = Replayed(path, "Public/MSUF_Menu2_Fonts.lua") end
        end
        if arg[3] and path:match("MSUF_Menu2_Model_Fonts.lua$") then path = Replayed(path, "Model/MSUF_Menu2_Model_Fonts.lua") end
        if arg[3] and path:match("MSUF_Menu2_Fonts_Scope.lua$") then path = Replayed(path, "Public/MSUF_Menu2_Fonts_Scope.lua") end
        if arg[3] and path:match("MSUF_Menu2_Search_Routing.lua$") then path = Replayed(path, "Search/MSUF_Menu2_Search_Routing.lua") end
        return load(self, path, addon, ns)
    end
end })
local M = mw.M
local function Switch(scope)
    if arg[4] == "routes" then
        M.Search._RoutingAPI.ApplySearchRoute("opt_fonts", { general = { _fontScopeKey = scope } })
        M.SelectPage("opt_fonts")
    else setters[#setters](scope) end
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
    assert(M.GlobalPage.CurrentFontScope() == scope, "font scope did not change")
end
local entries = {}
for _, item in ipairs(M.GlobalPage.SCOPE_VALUES) do
    Switch(item.value)
    entries[item.value] = M.cache.opt_fonts
end
Switch("shared")
local frames = mw:Frames()
local regions = 0
for _, f in ipairs(mw.world.widgets.frames) do regions = regions + #f.regions end
for _ = 1, 4 do
    for _, item in ipairs(M.GlobalPage.SCOPE_VALUES) do
        Switch(item.value)
        assert(M.cache.opt_fonts == entries[item.value], "scope discarded its retained font page")
    end
end
local afterRegions = 0
for _, f in ipairs(mw.world.widgets.frames) do afterRegions = afterRegions + #f.regions end
assert(mw:Frames() == frames and afterRegions == regions, "font switching grew frames or regions")
M.HideSlashMenuAndMinibar(mw.win)
-- Fonts is a public page again (owner D5 reversal): the sidebar's Global Font reopens the retained page, which builds nothing.
assert(M.Open("opt_fonts") ~= false)
mw:RunTimers()
assert(M.activeKey == "opt_fonts", "Global Font did not open the Fonts page")
local editorFrames = mw:Frames()
M.HideSlashMenuAndMinibar(mw.win)
assert(M.Open("opt_fonts") ~= false)
mw:RunTimers()
assert(mw:Frames() == editorFrames, "reopening fonts built another page")
-- A new menu font reaches the reused popups on UIParent too: at once, or for a hidden one under the linked font when it shows.
do
    local T, general = M.Theme, M.GetGeneralDB()
    local link, create = nil, mw.env.CreateFrame
    mw.env.CreateFrame = function(kind, name, ...)
        local frame = create(kind, name, ...)
        if name == "MSUF_CopyLinkPopup" then link = frame end
        return frame
    end
    mw.core.Require("MSUF_ShowCopyLink", "test")("Link", "https://example.org")
    mw.env.CreateFrame = create
    local popup = M.CreateMenuPopupPanel(mw.env.UIParent)
    for name, case in pairs({ popup = { popup, T.Font(popup, "GameFontNormal", "Popup") }, ["copy link popup"] = { link, link._msufTitleFS } }) do
        local frame, title, path = case[1], case[2], nil
        local set = title.SetFont
        title._msuf2OrigFont, title._msuf2OrigSize = title._msuf2OrigFont or "Fonts\\FRIZQT__.TTF", title._msuf2OrigSize or 14
        MenuWorld.FireVisibilityScripts(frame)
        frame.GetRegions = function() return title end
        title.SetFont = function(self, font, ...) path = font return set(self, font, ...) end
        frame:Hide()
        general.menuFontKey = "FRIZQT"
        T.RefreshMenuFonts()
        local before = path
        general.menuFontKey, path = "ARIALN", nil
        T.RefreshMenuFonts()
        assert(path and path ~= before, name .. " kept the old menu font")
        general.menuFontKey, general.fontKey, path = "GLOBAL", "FRIZQT", nil
        T.RefreshMenuFonts()
        assert(path == nil, name .. " restyled while hidden under the linked font")
        frame:Show()
        assert(path == before, name .. " opened in the old linked font")
        path = nil
        general.fontKey = "ARIALN"
        T.RefreshMenuFonts()
        assert(path and path ~= before, "an open " .. name .. " kept the old linked font")
        frame:Hide()
    end
end
print("menu_font_scope_reuse_smoke " .. flavor .. ": 4 complete scope cycles, 0 new frames/regions")
