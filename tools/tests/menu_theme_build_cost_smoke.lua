-- Creation-time menu caches: native readback, resize and registration snapshots.
-- Plain Lua 5.1; root, flavor, optional source overlay for a causal baseline.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local source = (arg[3] or root):gsub("\\", "/"):gsub("/$", "")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local parts
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, beforeCore = function(world)
    local load = world.LoadFile
    function world:LoadFile(path, addon, ns)
        local name = path:gsub("\\", "/"):sub(#root + 2)
        if name:match("MSUF_Menu2_Theme_[^/]+%.lua$") or name:match("MSUF_Util.lua$")
            or name:match("MSUF_Menu2_Search_Registry.lua$") or name:match("MSUF_Menu2_ControlCatalog.lua$") then
            path = source .. "/" .. name
        end
        local ok, message = load(self, path, addon, ns)
        if name:match("MSUF_Menu2_Search_Registry.lua$") then parts = self.core.SearchIndexParts end
        return ok, message
    end
    if flavor == "Mainline" or flavor == "Forever" then
        world.widgets.Methods.SetRoundLayoutToNearestPixel = function(self, enabled) self.roundLayout = enabled end
    end
end })
local M, T, env = mw.M, mw.M.Theme, mw.env
local failures = {}
local function Case(name, fn)
    local ok, message = pcall(fn)
    if not ok then failures[#failures + 1] = name .. ": " .. tostring(message) end
    print((ok and "PASS " or "FAIL ") .. name)
end
Case("fresh leaf and protected retry", function()
    if not mw.core.Client.IsRetail then return end
    local Pixel = mw.core.Require("MSUF_PixelLayoutRegion", "menu theme smoke")
    local Leaf = mw.core.Util.PreparePixelLayoutLeaf or function(region, policy) return Pixel(region, policy) end
    local walks = 0
    local leaf = env.CreateFrame("Frame", nil, env.UIParent)
    leaf.GetRegions = function() walks = walks + 1 end
    leaf.GetChildren = leaf.GetRegions
    Leaf(leaf)
    assert(leaf.roundLayout and leaf._msufPixelLayoutTemplateVisited == "ready", "fresh leaf was not prepared")
    assert(walks == 0, "fresh childless region walked its tree")
    local protected = env.CreateFrame("Frame", nil, env.UIParent)
    protected.IsProtected = function() return true end
    mw.world.widgets:SetCombat(true)
    Leaf(protected)
    mw.world.widgets:SetCombat(false)
    assert(not protected._msufPixelLayoutTemplateVisited, "blocked leaf was marked ready")
    Leaf(protected)
    assert(protected.roundLayout, "blocked leaf did not retry")
end)
Case("smooth art retries combat-blocked exclusion", function()
    if not mw.core.Client.IsRetail then return end
    local Pixel = mw.core.Require("MSUF_PixelLayoutRegion", "menu theme smoke")
    local texture = env.UIParent:CreateTexture(nil, "ARTWORK")
    texture.IsProtected = function() return true end
    Pixel(texture)
    mw.world.widgets:SetCombat(true)
    Pixel(texture, true)
    mw.world.widgets:SetCombat(false)
    assert(texture._msufPixelLayoutExcluded and texture._msufPixelLayoutEnabled, "fixture did not defer native exclusion")
    T._Surface.SmoothTexture(texture)
    assert(not texture._msufPixelLayoutEnabled and texture.roundLayout == false, "smooth art did not retry deferred exclusion")
end)
Case("font readback and style invalidation", function()
    local fs = env.UIParent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetFont("Fonts\\FRIZQT__.TTF", 12, "OUTLINE")
    local reads, writes = 0, 0
    local get, set = fs.GetFont, fs.SetFont
    fs.GetFont = function(self) reads = reads + 1 return get(self) end
    fs.SetFont = function(self, ...) writes = writes + 1 return set(self, ...) end
    T.StyleFontString(fs, T.colors.text, 1, "body")
    reads, writes = 0, 0
    for _ = 1, 20 do T.ApplyMenuFont(fs, 1, "body") end
    assert(reads == 20 and writes == 0, "unchanged font repeated native work: " .. reads .. "/" .. writes)
    set(fs, "Fonts\\ARIALN.TTF", 7, "OUTLINE")
    T.ApplyMenuFont(fs, 1, "body")
    assert(fs.fontSize == T.FontSize("body") and fs.fontFlags == "", "direct font mutation was not repaired")
    local general = M.GetGeneralDB()
    local oldKey = general.menuFontKey
    general.menuFontKey = "Fonts\\ARIALN.TTF"
    T.ApplyMenuFont(fs, 1, "body")
    local alternate = fs.fontPath
    assert(alternate:lower():find("arialn", 1, true), "menu font change was ignored")
    local oldGlobal = general.fontKey
    general.menuFontKey, general.fontKey = "GLOBAL", "Fonts\\FRIZQT__.TTF"
    T.ApplyMenuFont(fs, 1, "body")
    assert(fs.fontPath:lower():find("frizqt", 1, true), "the menu did not inherit the global font")
    general.fontKey = "Fonts\\ARIALN.TTF"
    T.ApplyMenuFont(fs, 1, "body")
    assert(fs.fontPath == alternate, "a global font change left stale menu typography")
    general.fontKey = oldGlobal
    general.menuFontKey = oldKey
    T.ApplyMenuFont(fs, 1, "caption")
    assert(fs.fontSize == T.FontSize("caption") and fs.fontPath ~= alternate, "font role/key restoration failed")
    T.ClearMenuFontCache()
    T.ApplyMenuFont(fs, 1, "body")
    assert(fs.fontSize == T.FontSize("body"), "cache clear left stale font size")
end)
Case("fresh surface skips empty anchor clears", function()
    local owner = env.CreateFrame("Button", nil, env.UIParent)
    owner:SetSize(140, 24)
    local create, cleared = owner.CreateTexture, 0
    owner.CreateTexture = function(self, ...)
        local tex = create(self, ...)
        local clear = tex.ClearAllPoints
        tex.ClearAllPoints = function(region)
            cleared = cleared + 1
            return clear(region)
        end
        return tex
    end
    local fill, border = T.CreateSuperellipseLayers(owner, "_fresh", 2)
    assert(cleared == 0, "fresh parts cleared empty anchors: " .. cleared)
    for _, layer in ipairs({ fill, border }) do
        for _, part in ipairs({ layer.L, layer.M, layer.R }) do
            local _, relative = part:GetPoint(1)
            local _, second = part:GetPoint(2)
            assert(relative == owner and second == owner, "fresh part lost an owner anchor")
        end
    end
end)
Case("navigation only builds the procedural fallback when used", function()
    local accent = T.MenuAccentActive
    T.MenuAccentActive = function() return true end
    local nav = T.Button(env.UIParent, "Nav", 140, 24, { nav = "item", noSearch = true })
    assert(not nav._msuf2Fill, "idle navigation allocated standard button art")
    -- The rail itself: a page row is a navigation item, a group title is a plain row of its title and caret.
    local pages, titles = 0, 0
    for key, row in pairs(M.navButtons) do
        pages = pages + 1
        assert(row._msuf2NavItem and (key == M.activeKey or not row._msuf2Fill), "idle rail page row allocated standard button art: " .. key)
    end
    for id, title in pairs(M.navTitles) do
        titles = titles + 1
        local row = title:GetParent()._msuf2ControlPartOf
        assert(row._msuf2NavTitleText == title and not row._msuf2Fill and #row.regions == 2,
            "rail group title allocated more than its title and caret: " .. id)
    end
    assert(pages > 0 and titles > 0, "the rail built no rows to measure")
    nav:SetEnabled(false)
    local fill = assert(nav._msuf2Fill, "disabled navigation lacks the standard painter")
    assert(not fill.L:IsShown(), "disabling idle navigation revealed its pill")
    nav:SetEnabled(true)
    nav:SetActive(true)
    assert(fill == nav._msuf2Fill and fill.L:IsShown(), "accent selection did not reveal the retained fallback")
    nav:SetActive(false)
    assert(not fill.L:IsShown(), "idle navigation left the fallback visible")
    local hovered = T.Button(env.UIParent, "Hover", 140, 24, { nav = "item", noSearch = true })
    hovered._msuf2NavPillVisualWidth = 100
    World.FireScript(hovered, "OnEnter")
    local hoverFill = assert(hovered._msuf2Fill, "accent hover did not create its fallback")
    local _, _, _, x = hoverFill.R:GetPoint(1)
    assert(hoverFill.R:IsShown() and x == -42, "new fallback did not use navigation width")
    World.FireScript(hovered, "OnLeave")
    assert(not hoverFill.L:IsShown(), "hover ended with the fallback visible")
    T.MenuAccentActive = accent
end)
Case("retained surface parts and resize", function()
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame:SetSize(120, 24)
    local cap = T.controlCapWidth
    T.controlCapWidth = nil
    local fill, border = T.CreateSuperellipseLayers(frame, "_cost", 2)
    local regions = #frame.regions
    local calls = 0
    for _, group in ipairs({ fill, border }) do
        for _, part in ipairs({ group.L, group.M, group.R }) do
            local clear = part.ClearAllPoints
            part.ClearAllPoints = function(self) calls = calls + 1 return clear(self) end
        end
    end
    for _ = 1, 20 do
        local a, b = T.CreateSuperellipseLayers(frame, "_cost", 2)
        assert(a == fill and b == border, "owner parts were not reused")
        fill.Layout()
    end
    assert(#frame.regions == regions and calls == 0, "unchanged surface allocated or reanchored")
    frame:SetSize(200, 40)
    World.FireScript(frame, "OnSizeChanged", 200, 40)
    assert(fill.L:GetWidth() == 18 and border.L:GetWidth() == 19, "height resize retained old caps")
    frame._msuf2NavPillVisualWidth = 150
    fill.Layout()
    local _, _, _, x = fill.R:GetPoint(1)
    assert(x == -52, "visual-width padding was not refreshed")
    T.controlCapWidth = 5
    fill.Layout()
    assert(fill.L:GetWidth() == 5 and border.L:GetWidth() == 5, "theme cap change was ignored")
    T.controlCapWidth = cap
end)
Case("middle fill retains owner bounds during layout", function()
    local NewFrame, UIParentFrame = env.CreateFrame, env.UIParent
    -- Native texture rectangles may be unavailable while a hidden header is
    -- moved. The middle fill must keep its owner bounds through that interval.
    local parent = NewFrame("Frame", nil, UIParentFrame)
    local owner = NewFrame("Button", nil, parent)
    local x, y, ready = 265, 508, true
    owner.GetRect = function(self) return x, y, self:GetWidth(), self:GetHeight() end
    local function Corner(part, index)
        local _, relative, point, dx, dy = part:GetPoint(index)
        local left, bottom, width, height = relative:GetRect()
        if not left or not bottom or not width or not height then return end
        return left + (point:find("RIGHT", 1, true) and width or 0) + dx,
            bottom + (point:find("TOP", 1, true) and height or 0) + dy
    end
    owner:SetSize(330, 22)
    local fill, border = T.CreateSuperellipseLayers(owner, "_bounds", 2)
    local function Check()
        local visual = owner._msuf2NavPillVisualWidth or owner:GetWidth()
        for i, parts in ipairs({ fill, border }) do
            local inset, cap = i == 1 and 2 or 1, parts.L:GetWidth()
            parts.L.GetRect = function()
                if ready then return x + inset, y + inset, cap, owner:GetHeight() - 2 * inset end
            end
            parts.R.GetRect = function()
                if ready then return x + visual - inset - cap, y + inset, cap, owner:GetHeight() - 2 * inset end
            end
            for _, resolved in ipairs({ true, false }) do
                ready = resolved
                local left, top = Corner(parts.M, 1)
                local right, bottom = Corner(parts.M, 2)
                assert(left and right, "middle texture lost its bounds while cap rectangles were unavailable")
                assert(left == x + inset + cap and right == x + visual - inset - cap,
                    "middle texture escaped the dropdown horizontally")
                assert(top == y + owner:GetHeight() - inset and bottom == y + inset,
                    "middle texture escaped the dropdown vertically")
            end
        end
    end
    for _, dimensions in ipairs({ { 330, 22 }, { 60, 22 }, { 240, 40 } }) do
        owner:SetSize(dimensions[1], dimensions[2])
        owner._msuf2NavPillVisualWidth = nil
        fill.Layout()
        Check()
        owner._msuf2NavPillVisualWidth = math.min(48, dimensions[1])
        fill.Layout()
        Check()
    end
    owner:Hide()
    owner:SetParent(NewFrame("Frame", nil, UIParentFrame))
    x, y = 90, 200
    owner:Show()
    fill.Layout()
    Check()
end)
Case("search snapshots and catalog aliases", function()
    local widget = T.Button(M.cache.home.wrapper, "Snapshot control", 120, 24, { noSearch = true })
    local values = { { text = "First choice" }, "Second choice" }
    local calls = 0
    local meta = { pageKey = "home", label = "Snapshot control", kind = "dropdown", values = function()
        calls = calls + 1 return values
    end, controlId = "menu2.home.cost.snapshot", identityKey = "home.cost.snapshot", classification = "ephemeral" }
    M.RegisterSearchWidget(widget, meta)
    local entry = parts.SEARCH_STATE.registry[widget._msuf2SearchRegistryId]
    assert(calls == 1, "value provider did not run at registration")
    assert(entry.controlId == meta.controlId and entry._rawValues == meta.values, "registration identity/value projection changed")
    values[1].text, meta.label = "Mutated choice", "Mutated label"
    assert(entry.label == "Snapshot control" and entry.values[1] == "First choice", "registration lost its snapshot")
    local record = parts.BuildRegistrySearchRecord(entry, {})
    assert(record and record.label == "Snapshot control" and record.haystack:find("first choice", 1, true), "lazy row lost snapshot")
    assert(calls == 1, "search repeated a captured value provider")
    local catalog = M.RuntimeControlCatalog
    local aliases = { " test.alias ", "test.alias", "" }
    local id, registered = catalog.Register(widget, { pageKey = "home", kind = "dropdown", label = "Snapshot control",
        controlId = meta.controlId, classification = "setting", searchSettingKeys = aliases,
        searchSettingKeyPatterns = { "^test%.slot%d+$", "[invalid" } })
    aliases[1] = "mutated.alias"
    assert(#registered.searchSettingKeys == 1 and registered.searchSettingKeys[1] == "test.alias", "alias snapshot changed")
    assert(#registered.searchSettingKeyPatterns == 1, "invalid alias pattern was retained")
    for _, key in ipairs({ "test.alias", "test.slot7" }) do
        local found, target = catalog.FindBySettingKey(key, "home")
        assert(found and found.controlId == id and target == widget, "exact alias did not resolve: " .. key)
    end
    M.RegisterSearchWidget(widget, { pageKey = "home", label = "Cleared snapshot", kind = "button", catalog = false })
    assert(entry.controlId == nil and entry._rawValues == nil, "registration identity/value projection did not clear")
end)
Case("registration metadata update move and restore", function()
    local widget = T.Button(M.cache.home.wrapper, "Metadata control", 120, 24, { noSearch = true })
    local meta = { pageKey = "home", label = "Metadata control", kind = "button", catalog = false,
        values = { "Choice" }, identityLabel = "Identity", identityKey = "identity.key", controlPath = "identity/path",
        sectionId = "section", classification = "ephemeral", searchPrepareKind = "tab", searchPrepareValue = "value",
        ephemeral = false, settingKey = "test.setting", actionKey = "test.action", actionFixedArgs = { 7 },
        actionInputArg = false, navigationKey = "opt_misc", confirmRequired = false, keywords = { "find" }, help = "Help" }
    M.RegisterSearchWidget(widget, meta)
    local entry = parts.SEARCH_STATE.registry[widget._msuf2SearchRegistryId]
    for _, name in ipairs({ "identityLabel", "identityKey", "controlPath", "sectionId", "classification", "searchPrepareKind",
        "searchPrepareValue", "ephemeral", "settingKey", "actionKey", "actionFixedArgs", "actionInputArg", "navigationKey",
        "confirmRequired", "keywords", "help" }) do
        assert(entry[name] == meta[name], "registration metadata lost " .. name)
    end
    assert(entry.values[1] == "Choice" and entry.values ~= meta.values, "static values were not captured")
    local minimal = { pageKey = "home", label = "Changed metadata", kind = "button", catalog = false }
    M.RegisterSearchWidget(widget, minimal)
    assert(parts.SEARCH_STATE.registry[widget._msuf2SearchRegistryId] == entry, "changed registration replaced its entry")
    for _, name in ipairs({ "values", "identityKey", "controlPath", "sectionId", "classification", "searchPrepareKind",
        "searchPrepareValue", "ephemeral", "settingKey", "actionKey", "actionFixedArgs", "actionInputArg", "navigationKey",
        "confirmRequired", "keywords", "help" }) do
        assert(entry[name] == nil, "changed registration did not clear " .. name)
    end
    local oldId = widget._msuf2SearchRegistryId
    minimal.pageKey = "opt_misc"
    M.RegisterSearchWidget(widget, minimal)
    local movedId = widget._msuf2SearchRegistryId
    assert(not parts.SEARCH_STATE.registry[oldId] and parts.SEARCH_STATE.registry[movedId] == entry, "page move left a stale entry")
    parts.ClearSearchRegistryPage("opt_misc")
    assert(not parts.SEARCH_STATE.registry[movedId], "page clear retained registry entry")
    M.RegisterSearchWidget(widget, minimal)
    local restored = parts.SEARCH_STATE.registry[widget._msuf2SearchRegistryId]
    assert(restored and restored.label == minimal.label and restored.pageKey == "opt_misc", "page restore lost metadata")
end)
do
    local owner = env.CreateFrame("Frame", nil, env.UIParent)
    local texture = owner:CreateTexture(nil, "OVERLAY")
    local groups, animations, plays, stops = 0, 0, 0, 0
    local group, alpha = {}, {}
    function owner:CreateTexture() return texture end
    function texture:CreateAnimationGroup()
        groups = groups + 1
        group = {}
        function group:CreateAnimation(kind)
            assert(kind == "Alpha")
            animations = animations + 1
            return alpha
        end
        function group:SetScript(key, fn) self[key] = fn end
        function group:Play() plays = plays + 1 end
        function group:Stop() stops = stops + 1 end
        return group
    end
    function alpha:SetFromAlpha(value) self.first = value end
    function alpha:SetDuration(value) self.duration = value end
    local reduced = T.ReducedMotionEnabled
    T.ReducedMotionEnabled = function() return false end
    T.PlayNeonFlash(owner, "info")
    group:OnFinished()
    assert(not texture:IsShown(), "finished flash stayed visible")
    for _ = 1, 99 do T.PlayNeonFlash(owner, "info", { alpha = 0.51, duration = 0.4 }) end
    assert(groups == 1 and animations == 1, "plain flash created " .. groups .. " animation groups")
    assert(plays == 100 and stops == 99 and texture:IsShown() and alpha.first == 0.51 and alpha.duration == 0.4)
    T.StopAllMenuAnimations()
    assert(stops == 100, "reused flash was not tracked")
    T.ReducedMotionEnabled = function() return true end
    T.PlayNeonFlash(owner, "info")
    assert(not texture:IsShown() and plays == 100 and stops == 101)
    T.ReducedMotionEnabled = reduced
end
Case("translation coverage counts each key once without freezing its value", function()
    local keys, tr = {}, M.Tr
    for i = 1, 100 do keys[i] = "Locale coverage sample " .. i end
    local total, missing = M.GetLocaleCoverage()
    local vm = 0
    local function Tick() vm = vm + 1 end
    debug.sethook(Tick, "", 1)
    for i = 1, #keys do tr(keys[i]) end
    debug.sethook()
    local first, firstMissing = M.GetLocaleCoverage()
    assert(first == total + #keys and firstMissing == missing, "English fallback changed coverage")
    local key = keys[1]
    assert(tr(key) == key and tr(nil) == nil and tr(false) == false, "fallback or non-text input changed")
    mw.core.AddLocale(mw.core.LOCALE, { [key] = "Late translation" })
    assert(tr(key) == "Late translation", "late text hidden by coverage tracking")
    local repeated, repeatedMissing = M.GetLocaleCoverage()
    assert(repeated == first and repeatedMissing == firstMissing, "repeated labels changed coverage")
    print("first 100 English labels: " .. vm .. " VM instructions")
    assert(vm < 4600, "translation tracking repeated work: " .. vm)
end)
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS menu_theme_build_cost_smoke " .. flavor)
