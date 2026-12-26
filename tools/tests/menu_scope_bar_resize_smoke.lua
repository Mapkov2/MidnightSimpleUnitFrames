-- menu_scope_bar_resize_smoke.lua <repoRoot> <flavor>
--
-- A retained page only reflows when the menu window is resized
-- (Shell/Menu2/MSUF_Menu2_Window_PageEntry.lua). The Editing scope bar
-- (MSUF_Menu2_Widgets_Controls.lua) wraps its buttons again on that reflow, so
-- a Fonts page built wide and shown narrow no longer keeps one long row of
-- scope buttons past the window edge. On the client's real menu:
--   * the narrowed page is the same retained entry, every scope button ends
--     inside its bar, and the section's controls below the buttons moved down
--     with the extra rows, inside the section's new height;
--   * widening again restores the original rows and every original position;
--   * a resized Gameplay and Colors page puts its columns where a page built at
--     that width has them, in both directions, and a section opened only after
--     the resize too;
--   * on every Colors tab no control and no text runs out of its card, panel or
--     section after a resize that did not do so on a new page.
-- Plain Lua 5.1, repo root and flavor as arguments.

local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", beforeCore = function(world)
    -- Native: a frame held at its parent's left and right edge is as wide as that room.
    local GetWidth = world.widgets.Methods.GetWidth
    world.widgets.Methods.GetWidth = function(self)
        local left, right
        for i = 1, self:GetNumPoints() do
            local point, relative, relativePoint, x = self:GetPoint(i)
            if relative == self.parent and point == relativePoint then
                if point == "TOPLEFT" or point == "BOTTOMLEFT" then left = x or 0
                elseif point == "TOPRIGHT" or point == "BOTTOMRIGHT" then right = x or 0 end
            end
        end
        if left and right and self.parent then return math.max(0, self.parent:GetWidth() + right - left) end
        return GetWidth(self)
    end
end })
local M = mw.M

local function Check(condition, message)
    if not condition then error(flavor .. ": " .. message, 2) end
    return condition
end

local _, height = M.GetContentMetrics()
local function SetContentWidth(width)
    M.GetContentMetrics = function() return width, height end
end

-- The scope bars in a page's frame tree.
local function CollectBars(frame, bars)
    for _, child in ipairs({ frame:GetChildren() }) do
        if child._msuf2Rows and child.buttons then bars[#bars + 1] = child end
        CollectBars(child, bars)
    end
    return bars
end

-- Top-edge offsets of everything a scope bar's section places, except the bar.
local function SectionLayout(bar)
    local section, skip, layout = bar:GetParent(), { [bar] = true, [bar.label] = true }, {}
    for _, button in ipairs(bar.buttons) do skip[button] = true end
    local objects = { section:GetChildren() }
    for _, region in ipairs({ section:GetRegions() }) do objects[#objects + 1] = region end
    for _, object in ipairs(objects) do
        if not skip[object] then
            local _, relative, relativePoint, _, y = object:GetPoint(1)
            if relative == section and type(relativePoint) == "string" and relativePoint:find("^TOP") then
                layout[object] = y or 0
            end
        end
    end
    return section, layout
end

-- Every scope button ends inside its bar; nothing in the section overlaps the
-- button rows, and the section is tall enough for what it places.
local function CheckBars(label)
    local entry = Check(M.cache.opt_fonts, label .. ": the Fonts page did not build")
    local bars = CollectBars(entry.wrapper, {})
    Check(#bars > 0, label .. ": the Fonts page has no scope bar")
    local rows, layouts = 0, {}
    for _, bar in ipairs(bars) do
        local barWidth = bar:GetWidth()
        for _, button in ipairs(bar.buttons) do
            local _, _, _, x = button:GetPoint(1)
            Check(x + button:GetWidth() <= barWidth, ("%s: scope button %s ends at %d, past the bar width %d")
                :format(label, tostring(button._msuf2Value), x + button:GetWidth(), barWidth))
        end
        local section, layout = SectionLayout(bar)
        local lowest = bar._msuf2BottomY
        for _, y in pairs(layout) do
            Check(y >= bar._msuf2LastRowCenterY + 12 or y <= bar._msuf2BottomY,
                ("%s: a control at y %d overlaps the scope rows down to %d"):format(label, y, bar._msuf2BottomY))
            if y < lowest then lowest = y end
        end
        Check(section:GetHeight() > -lowest, ("%s: the section height %d ends above its control at y %d")
            :format(label, section:GetHeight(), lowest))
        rows = math.max(rows, bar._msuf2Rows)
        layouts[bar] = layout
    end
    return entry, rows, layouts
end

SetContentWidth(1180)
Check(mw:Select("opt_fonts"), "the Fonts page did not open")
local wide, wideRows, wideLayouts = CheckBars("built wide")

-- Another page, a narrower window, then back: the retained entry reflows.
Check(mw:Select("home"), "the Dashboard did not open")
SetContentWidth(620)
Check(mw:Select("opt_fonts"), "the Fonts page did not reopen")
local narrow, narrowRows = CheckBars("reopened narrow")
Check(narrow == wide, "narrowing rebuilt the Fonts page instead of reflowing it")
Check(narrowRows > wideRows, "the narrow Fonts page kept the wide scope rows")

-- The active page's resize path (Window.lua RebuildActivePageForResize).
SetContentWidth(1180)
M.activeKey = nil
Check(mw:Select("opt_fonts"), "the active Fonts page did not reselect after widening")
local widened, widenedRows, widenedLayouts = CheckBars("widened in place")
Check(widened == wide and widenedRows == wideRows, "widening left the scope buttons on " .. widenedRows .. " rows")
for bar, layout in pairs(wideLayouts) do
    for object, y in pairs(layout) do
        Check(widenedLayouts[bar][object] == y, ("widening left a control at y %s instead of %d")
            :format(tostring(widenedLayouts[bar][object]), y))
    end
end

-- What a page lays out in the named sections and its Player/Target preview boxes, by build order.
local function ColumnLayout(entry, ids)
    local layout = {}
    local function Add(owner, object, name)
        local _, relative, _, x, y = object:GetPoint(1)
        if relative ~= owner then return end
        local kind = object._msuf2ControlKind
        -- A dropdown's or input's own width counts; a caption only has to start at the right place.
        local width = object:GetObjectType() ~= "FontString" and kind ~= "toggle" and object:GetWidth() or 0
        layout[name] = { x = x, y = y, w = width }
    end
    for _, id in ipairs(ids) do
        local section = entry.sections[id]
        layout[id .. " height"] = { x = 0, y = section:GetHeight(), w = 0 }
        for i, child in ipairs({ section:GetChildren() }) do Add(section, child, id .. " child " .. i) end
        for i, region in ipairs({ section:GetRegions() }) do Add(section, region, id .. " region " .. i) end
    end
    for _, record in ipairs(entry.pageHeaders or {}) do
        for _, host in ipairs({ record.section:GetChildren() }) do
            for _, box in ipairs({ host:GetChildren() }) do
                if box._msuf2ColorPainterUnitKey then Add(host, box, "preview box " .. box._msuf2ColorPainterUnitKey) end
            end
        end
    end
    return layout
end
local function Open(page, ids, width, open)
    SetContentWidth(width)
    M.activeKey = nil
    Check(mw:Select(page), page .. " did not open")
    local entry = M.cache[page]
    for _, id in ipairs(open and ids or {}) do
        entry.sections[id]._msuf2CollapsibleEntry.SetOpenImmediate(true)
        Check(M.Widgets.EnsureSectionContent(entry.sections[id]), id .. " did not build")
    end
    mw:RunTimers()
    return entry
end
local GAMEPLAY = { "gameplay_timer", "gameplay_state", "gameplay_class_specific", "gameplay_crosshair" }
local COLORS = { "colors_bar_gradients", "colors_background", "colors_classes" }
local compared = 0
for _, case in ipairs({
    { "gameplay", GAMEPLAY, 1468, 820 }, { "gameplay", GAMEPLAY, 1468, 668 }, { "gameplay", GAMEPLAY, 668, 1468 },
    { "opt_colors", COLORS, 1468, 960 }, { "opt_colors", COLORS, 960, 1468 }, { "opt_colors", COLORS, 825, 668 },
    { "opt_colors", COLORS, 1468, 820 }, { "opt_colors", COLORS, 825, 668, true },
}) do
    local page, ids, from, to, openLate = case[1], case[2], case[3], case[4], case[5]
    local label = ("%s from %d to %d%s"):format(page, from, to, openLate and ", opened after the resize" or "")
    M.InvalidatePage(page)
    for _, id in ipairs(ids) do M.accordionState[page .. ":" .. id] = not openLate end
    local built = Open(page, ids, from, not openLate)
    Check(built.sections[ids[1]]._msuf2CollapsibleEntry.open == not openLate, label .. ": wrong section state before the resize")
    local resized = ColumnLayout(Open(page, ids, to, true), ids)
    Check(M.cache[page] == built or page == "opt_colors", label .. ": the page was rebuilt")
    M.InvalidatePage(page)
    for name, place in pairs(ColumnLayout(Open(page, ids, to, true), ids)) do
        local got = Check(resized[name], label .. ": " .. name .. " is missing")
        -- A scope bar that wraps moves the rows below it by whole rows, a new page starts them at least 104 down.
        Check(math.abs(got.x - place.x) <= 1 and math.abs(got.w - place.w) <= 1 and math.abs(got.y - place.y) <= 12,
            ("%s: %s is at %d, %d and %d wide, a page built there has it at %d, %d and %d wide")
            :format(label, name, got.x, got.y, got.w, place.x, place.y, place.w))
        compared = compared + 1
    end
end
Check(compared > 300, "only " .. compared .. " places were compared")

local SIDE = { LEFT = 0, RIGHT = 1 }
local function Side(point) return SIDE[point:match("LEFT$") or point:match("RIGHT$")] or 0.5 end
-- An object's left edge, measured from the left edge of the frame that holds it.
local function Left(object, frame)
    if object == frame then return 0 end
    local point, relative, relativePoint, x = object:GetPoint(1)
    local left = point and relative and Left(relative, frame)
    return left and left + Side(relativePoint or point) * relative:GetWidth() + (x or 0) - Side(point) * object:GetWidth()
end
-- How far each shown control, text and texture ends past the frame that holds it (card, panel, row, section), by build order.
local function Overhang(frame, path, found)
    for kind, objects in pairs({ child = { frame:GetChildren() }, region = { frame:GetRegions() } }) do
        for i, object in ipairs(objects) do
            local name = path .. " > " .. kind .. " " .. i
            local left = object:IsShown() and Left(object, frame)
            if left then
                found[name] = { over = left + object:GetWidth() - frame:GetWidth(), text = object._msuf2ColorLabel
                    or object._msuf2SearchText or object.GetText and object:GetText() or object:GetObjectType() }
            end
            -- The client lays a segment's buttons out from its OnSizeChanged, which this world does not fire.
            if kind == "child" and object:IsShown() and object._msuf2ControlKind ~= "segment" then Overhang(object, name, found) end
        end
    end
    return found
end
local function PageOverhang(entry, ids)
    local found = {}
    for _, id in ipairs(ids) do Overhang(entry.sections[id], id, found) end
    for i, record in ipairs(entry.pageHeaders) do Overhang(record.section, "page header " .. i, found) end
    return found
end
for _, tab in ipairs({ "unit", "cast", "group", "resources", "auras" }) do
    M.SetMenuStateValue("colorsPainterCategory", tab)
    for _, widths in ipairs({ { 820, 668 }, { 668, 820 }, { 950, 832 }, { 1468, 960 }, { 1468, 1100 } }) do
        M.InvalidatePage("opt_colors")
        local ids, inside = {}, 0
        for id, section in pairs(Open("opt_colors", {}, widths[1]).sections) do
            if section._msuf2CollapsibleEntry then ids[#ids + 1] = id end
        end
        local built = Open("opt_colors", ids, widths[1], true)
        local before = PageOverhang(built, ids)
        local resized = Open("opt_colors", {}, widths[2])
        local label = ("Colors tab %s from %d to %d"):format(tab, widths[1], widths[2])
        Check(resized == built, label .. ": the page was rebuilt")
        local places = PageOverhang(resized, ids)
        M.InvalidatePage("opt_colors")
        -- What already stands out on a new page (the caption beside a switch, a text frame longer than its words) may stay so.
        for name, fresh in pairs(PageOverhang(Open("opt_colors", ids, widths[2], true), ids)) do
            local place = places[name]
            if place then
                local allowed = math.max(0, fresh.over, before[name] and before[name].over or 0)
                Check(place.over <= allowed + 0.5, ("%s: %s (%s) ends %d past its frame, on a new page %d")
                    :format(label, name, tostring(place.text), place.over, allowed))
                inside = inside + 1
            end
        end
        Check(inside > 100, label .. ": only " .. inside .. " controls and texts were checked")
    end
end
M.SetMenuStateValue("colorsPainterCategory", "unit")

print(("menu_scope_bar_resize_smoke: ok (%s, %d rows wide, %d narrow)"):format(flavor, wideRows, narrowRows))
