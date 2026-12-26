-- Cached sticky page headers must follow every committed page width. The Colors page carries two: its category selector and
-- its fixed preview.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local sizeEvents = 0
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, {
    page = "home", clientScriptBindings = true,
    beforeCore = function(world)
        -- The base stub changes .parent but leaves stale GetChildren entries.
        -- Native reparenting removes docked sections from wrapper traversal.
        world.widgets.Methods.SetParent = function(self, parent)
            local old = self.parent
            if old == parent then return end
            if old then
                for _, list in ipairs({ old.children, old.regions }) do
                    for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
                end
            end
            self.parent = parent
            if parent then
                local kind = self:GetObjectType()
                local list = (kind == "Texture" or kind == "FontString") and parent.regions or parent.children
                list[#list + 1] = self
            end
        end
        -- Size callbacks are synchronous for native frames. Limit this fixture
        -- addition to sticky sections and the menu shell, leaving other widgets.
        for _, name in ipairs({ "SetWidth", "SetHeight", "SetSize" }) do
            local setter = world.widgets.Methods[name]
            world.widgets.Methods[name] = function(self, ...)
                local oldWidth, oldHeight = self:GetWidth(), self:GetHeight()
                setter(self, ...)
                if (self._msuf2StickyPageHeaderRecord or self:GetName() == "MSUF2_Window")
                    and (self:GetWidth() ~= oldWidth or self:GetHeight() ~= oldHeight) then
                    sizeEvents = sizeEvents + 1
                    MenuWorld.FireScript(self, "OnSizeChanged", self:GetWidth(), self:GetHeight())
                end
            end
        end
        world.env.UIParent:SetSize(1920, 1080)
    end,
})
local M, width, PAGE = mw.M, 1300, "opt_colors"
local ContentMetrics = M.GetContentMetrics
M.GetContentMetrics = function() return width, 900 end
M.Theme.ReducedMotionEnabled = function() return true end
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
local function Check(entry, label)
    assert(entry == M.cache[PAGE], label .. ": expected retained page")
    assert(#entry.pageHeaders == 2, "category selector and fixed preview are both required")
    assert(entry.wrapper:GetWidth() == width - 12, label .. ": page body did not resize")
    for i, record in ipairs(entry.pageHeaders) do
        local section = record.section
        assert(section:GetParent() == M.pageHeaderHost, label .. ": header was not docked")
        assert(section:GetWidth() == width - 32, string.format(
            "%s: header %d width %.0f exceeds/misses page content %.0f", label, i, section:GetWidth(), width - 32))
    end
end
local function Select()
    assert(M.SelectPage(PAGE))
    Settle()
    return M.cache[PAGE]
end
local entry = Select()
Check(entry, "initial wide")
-- The public builder can reflow a retained entry while its stack is hosted. Every width here keeps the page's columns:
-- under 956 it stacks them, which is a page of its own.
width = 1000
assert(M.BuildPageEntry(PAGE, false) == entry, "same layout slot rebuilt the page")
Settle()
Check(entry, "active shrink")
M.RelayoutPageHeaderHost()
Check(entry, "height-only relayout after shrink")
-- A committed window resize deactivates the stack before selecting the page.
for _, nextWidth in ipairs({ 1200, 1000, 1300, 1000 }) do
    width = nextWidth
    M.SetActivePageHeader(nil)
    M.activeKey = nil
    assert(Select() == entry, "committed resize rebuilt the retained page")
    Check(entry, "deactivated resize " .. width)
end
assert(M.SelectPage("home"))
width = 1100
assert(Select() == entry, "cached return rebuilt the page")
Check(entry, "cached return at new width")
M.HideSlashMenuAndMinibar(mw.win)
Settle()
assert(mw:OpenNativePage(PAGE))
Settle()
Check(entry, "closed/reopened")
-- Closing partway through a shrink cancels its geometry commit. Reopening
-- must compare the new content width with the retained page's stale metrics.
M.Theme.ReducedMotionEnabled = function() return false end
-- Only the lightweight surface moves. The retained page must stay at the same scale.
local beforeShrink, beforeScale = mw.win:GetWidth(), mw.win:GetScale()
mw.win.minimizeButton:Click()
local animation = assert(mw.win._msuf2WindowLayoutAnim, "minimize animation must start")
MenuWorld.FireScript(animation.driver, "OnUpdate", 0.016)
MenuWorld.FireScript(animation.driver, "OnUpdate", 0.016)
local preview = assert(animation.preview, "missing window preview")
local visualWidth = preview:GetWidth()
assert(preview:IsShown() and visualWidth < beforeShrink and mw.win:GetScale() == beforeScale
    and mw.win:GetWidth() == beforeShrink and mw.win._msuf2WindowLayoutAnim == animation,
    "only the preview should shrink during the partial animation")
local oldWidth = width
width = math.floor(width - (beforeShrink - visualWidth) + 0.5)
assert(width >= 956 and width < oldWidth, "interrupted shrink must retain the normal columns layout slot")
M.HideSlashMenuAndMinibar(mw.win)
assert(not preview:IsVisible() and not mw.win._msuf2WindowLayoutAnim, "closing must cancel the pending layout commit")
assert(mw.win:GetScale() == beforeScale, "cancel left the retained window at its temporary scale")
assert(entry.layoutWidth == oldWidth, "cancelled animation unexpectedly committed the page metrics")
M.Theme.ReducedMotionEnabled = function() return true end
assert(mw:OpenNativePage(PAGE))
Settle()
Check(entry, "reopen after interrupted shrink")
-- Exercise the actual titlebar commands; geometry metrics stand in for native
-- two-point anchors, which the shared fixture deliberately does not solve.
width = 1500
mw.win.maximizeButton:Click()
Settle()
assert(mw.win._msuf2WindowState == "maximized", "maximize command did not run")
local maximized = M.cache[PAGE]
Check(maximized, "maximized")
width = 1000
mw.win.maximizeButton:Click()
Settle()
assert(mw.win._msuf2WindowState == "normal", "restore command did not run")
Check(entry, "restored cached normal slot")
-- A grip shrink keeps the requested window size.
mw.win:SetHeight(850)
local beforeGrip = mw.win:GetHeight()
local cursorY = 400
mw.env.GetCursorPosition = function() return 300, cursorY end
MenuWorld.FireScript(mw.win.resizeGrip, "OnMouseDown", "LeftButton")
assert(mw.win._msuf2ResizeState, "the resize grip did not start")
cursorY = cursorY + 180
MenuWorld.FireScript(mw.win.resizeGrip, "OnMouseUp", "LeftButton")
Settle()
assert(mw.win:GetHeight() < beforeGrip, "the grip shrink did not keep the requested window size")
assert(sizeEvents > 0, "native size callbacks were not exercised")
-- The window's own size handler gives the page body its new width before the retained page is resized: the sections of the
-- open page still follow every drag of the grip, and coming back finds them right.
M.GetContentMetrics, PAGE = ContentMetrics, "gameplay"
mw.env.UIParent:SetSize(2560, 1440)
mw.win.GetLeft, mw.win.GetTop = function() return 100 end, function() return 1300 end
mw.win.GetRight = function(self) return 100 + self:GetWidth() end
mw.win.GetBottom = function(self) return 1300 - self:GetHeight() end
Select()
local cursorX = 1000
mw.env.GetCursorPosition = function() return cursorX, 500 end
local function CheckSections(label)
    local page, sections = M.cache[PAGE], 0
    for id, section in pairs(page.sections) do
        local collapsible = section._msuf2CollapsibleEntry
        local got = (collapsible and collapsible.outer or section):GetWidth()
        assert(got == page.context.width, string.format("%s: section %s is %.0f wide in a page of %.0f",
            label, id, got, page.context.width))
        sections = sections + 1
    end
    assert(sections > 1 and page.wrapper:GetWidth() == page.context.width + 20, label .. ": wrong page body")
    return page.context.width
end
local last = CheckSections("before the drag")
for _, step in ipairs({ -200, 160, -60 }) do
    MenuWorld.FireScript(mw.win.resizeGrip, "OnMouseDown", "LeftButton")
    cursorX = cursorX + step * mw.win:GetEffectiveScale()
    MenuWorld.FireScript(mw.win.resizeGrip, "OnMouseUp", "LeftButton")
    Settle()
    local now = CheckSections("grip drag by " .. step)
    assert(step < 0 and now < last or step > 0 and now > last, "the grip drag did not resize the page")
    last = now
end
assert(M.SelectPage("home"))
Settle()
Select()
assert(CheckSections("cached return after the drag") == last, "the page changed its width on return")
print("menu_sticky_header_width_smoke " .. flavor .. ": resize, relayout, cached return, reopen and maximize/restore pass")
