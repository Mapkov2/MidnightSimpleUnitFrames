-- menu_editor_fold_motion_smoke.lua <repoRoot> <client>
--
-- Headings of the editor that fold (owner 2026-12-06): a group of the parts list and a section of the inspector's full list
-- carry a caret, open and close with the menu's accordion motion (W.PlayLayoutMotion: 150 ms, the native ease-out; "Reduce
-- menu motion" snaps it) and leave no OnUpdate behind. A fold lays the list out once: a motion frame lays nothing out and leaves
-- no garbage. A group that has opened leaves nothing shown past the view. Every heading of an inspector's full list is a section
-- (owner 2026-12-11) with the parts list's heading anatomy and numbers; its tests start at "The inspector" below.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local shiftDown = false
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return shiftDown end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
local reduced = false
M.Theme.ReducedMotionEnabled = function() return reduced end
assert(M.Open("home"))
mw:RunTimers()
World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
-- Unit Frames opens on its All frames tab (the looks) the first time; Player is the next tab.
assert(M.activeKey == "looks_units", "Unit Frames did not open on All frames")
World.FireScript(M.cache.looks_units.looksUI.selector.buttons[2], "OnClick", "LeftButton")
mw:RunTimers()
-- The widget fixture does not calculate anchor-driven sizes: the panels need them to paint.
local function Sized(editor)
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 470)
    editor.listScroll:SetHeight(460)
    editor:Layout()
    return editor
end
-- The unit editor lists homes (MSUF_Menu2_UnitEditorHomes.lua): the parts list and its full lists fold in the Frame Defaults
-- editor, which keeps them.
local ui = Sized(assert(M.EditorPilot.Open("all frames")))
mw:RunTimers()
-- One step of the fold clock: `remaining` runs from 1 to 0 (the animation plays in reverse).
local remaining = 1
local function Clock() return remaining end
local function Tick(driver, left)
    remaining, driver.foldClock.GetSmoothProgress = left, Clock
    driver:GetScript("OnUpdate")(driver, 0)
end
local function Accordion(driver, what)
    assert(driver:GetScript("OnUpdate"), what .. " moved without the fold motion")
    assert(driver.foldClock.duration == 0.150 and driver.foldClock.smoothing == "IN" and driver.foldGroup.reverse,
        what .. " does not use the accordion curve")
end
-- What a fold costs (owner 2026-12-06: max menu speed): the list is laid out and the entries are listed once per fold, and a
-- motion frame lays nothing out and leaves no garbage. Built counts those passes; Frame is one motion frame that checks itself.
local Panels = M.EditorShellPanels
local built = { layout = 0, refresh = 0, rows = 0 }
for name, at in pairs({ layout = { Panels.List, "Layout" }, refresh = { Panels.Inspector, "Refresh" }, rows = { Panels.Inspector, "PaintRows" } }) do
    local owner, key = at[1], at[2]
    local run = owner[key]
    owner[key] = function(...)
        built[name] = built[name] + 1
        return run(...)
    end
end
local function Built() return built.layout, built.refresh, built.rows end
local function Frame(driver, left, what)
    local layout, refresh, rows = Built()
    collectgarbage("stop")
    local before = collectgarbage("count")
    Tick(driver, left)
    local garbage = collectgarbage("count") - before
    collectgarbage("restart")
    assert(built.layout == layout and built.refresh == refresh and built.rows == rows, "a motion frame of " .. what .. " laid the list out again")
    assert(garbage == 0, ("a motion frame of %s left %.0f bytes of garbage"):format(what, garbage * 1024))
end

-- The parts list: a group heading has the caret, a click opens the group along the curve.
local function Header(name)
    for _, header in ipairs(ui.listHeaders) do
        if header:IsShown() and header.heading == name then return header end
    end
    error("no heading " .. name)
end
local function Index(name)
    for index, hit in ipairs(ui.listEntries) do if hit.heading == name then return index end end
    error("no group " .. name)
end
-- Where a heading sits in the list: its own offset, plus the lower edge of the tail it hangs under while a group above it moves.
local function Top(name)
    local _, anchor, _, _, y = Header(name):GetPoint(1)
    if anchor == ui.listChild then return -y end
    local _, _, _, _, tailY = anchor:GetPoint(1)
    return anchor:GetHeight() - tailY - y
end
local function Near(a, b) return math.abs(a - b) < 0.5 end
-- The group the list's fold is shown on: the second of the list, as Bars was in the unit editor's parts list.
local GROUP
for _, hit in ipairs(ui.listEntries) do
    if hit.heading and GROUP == false then GROUP = hit.heading break end
    if hit.heading and GROUP == nil then GROUP = false end
end
assert(GROUP, "the Frame Defaults list has no second group")
local function InGroup(hit) return hit.part and not hit.setting and ui.mod.adapter.PartGroup(hit.part, ui.scope) == GROUP end
local function Listed()
    local count = 0
    for _, hit in ipairs(ui.listEntries) do if InGroup(hit) then count = count + 1 end end
    return count
end
local function Painted()
    local count = 0
    for _, row in ipairs(ui.listRows) do if row:IsShown() and row.hit and InGroup(row.hit) then count = count + 1 end end
    return count
end
local bars = Header(GROUP)
assert(bars.folds and bars.arrow and bars.arrow:IsShown(), "a group heading of the parts list has no caret")
-- The editor opens with its groups closed (menu_editor_fold_memory_smoke.lua).
assert(Listed() == 0, "Bars is open on the first open")
local after = ui.listEntries[Index(GROUP) + 1].heading
local closedY = Top(after)
local layouts = built.layout
World.FireScript(Header(GROUP), "OnClick")
local list = assert(ui.listFold, "a click on a group heading started no fold").driver
Accordion(list, "the group")
local members = Listed()
assert(members > 1 and Painted() == 0 and Near(Top(after), closedY), "the group did not start from its closed place")
Frame(list, 0.5, "an opening group")
local midY = Top(after)
assert(midY > closedY + 1 and Painted() > 0 and Painted() < members, "half way, the group is not half open")
M.Theme.StopAllMenuAnimations()
assert(not list:GetScript("OnUpdate"), "the settled list keeps an OnUpdate")
assert(Top(after) > midY + 1 and Painted() == members, "the settled group is not fully open")
assert(built.layout == layouts + 1, ("an opening group laid the list out %d times"):format(built.layout - layouts))
-- Closing: the rows stay listed until the fold has shut, then they leave the list.
local openY = Top(after)
layouts = built.layout
World.FireScript(Header(GROUP), "OnClick")
Accordion(list, "the closing group")
assert(Listed() == members and Painted() == members and Near(Top(after), openY), "a closing group dropped its rows at once")
Frame(list, 0.5, "a closing group")
assert(Painted() < members and Top(after) < openY - 1, "half way, the closing group still shows every row")
M.Theme.StopAllMenuAnimations()
assert(not list:GetScript("OnUpdate") and Listed() == 0 and Near(Top(after), closedY), "the closed group did not leave the list")
assert(built.layout == layouts + 1, ("a closing group laid the list out %d times"):format(built.layout - layouts))
-- Every other fold driver is stopped along with a moving one: a driver at rest paints nothing.
layouts = built.layout
M.Theme.StopAllMenuAnimations()
assert(built.layout == layouts, "stopping a fold at rest laid the list out again")
-- "Reduce menu motion": the group opens at once.
reduced = true
World.FireScript(Header(GROUP), "OnClick")
assert(not list:GetScript("OnUpdate") and Painted() == members, "reduced motion did not open the group at once")
assert(built.layout == layouts + 1, ("a snapped group laid the list out %d times"):format(built.layout - layouts))
reduced = false
-- While a group is shut, the fold paints the headings and rows it pulls into view; open, the group has pushed them out again.
-- At rest the list shows what a fresh layout of the same entries shows. The view here ends right under the Bars heading, so
-- every heading after it is in view while Bars is shut and past it once Bars is open.
local function ShownList()
    local names = {}
    for _, header in ipairs(ui.listHeaders) do if header:IsShown() then names[#names + 1] = "[" .. header.heading .. "]" end end
    for _, row in ipairs(ui.listRows) do if row:IsShown() then names[#names + 1] = row.hit.part.key end end
    return table.concat(names, ", ")
end
local short = ui.listY[Index(GROUP) + 1] + 8
World.FireScript(Header(GROUP), "OnClick")
M.Theme.StopAllMenuAnimations()
ui.listScroll:SetHeight(short)
Panels.List.Layout(ui.elementPanel)
local shut = ShownList()
World.FireScript(Header(GROUP), "OnClick")
assert(list:GetScript("OnUpdate") and ShownList() == shut, "the opening group does not start from the closed list in the short view")
M.Theme.StopAllMenuAnimations()
local settled = ShownList()
ui.listY.entries = nil
Panels.List.Layout(ui.elementPanel)
assert(settled ~= shut and settled == ShownList(), "the opened group left shown past the view: " .. settled .. " | a fresh layout: " .. ShownList())
local function CheckFirstMember()
    local i = Index(GROUP)
    local y = ui.listScroll:GetVerticalScroll()
    assert(y <= ui.listY[i] and y + short >= ui.listY[i + 2], "opening Bars at the lower edge left every option below the view")
end
CheckFirstMember()
reduced = true
World.FireScript(Header(GROUP), "OnClick")
ui.listScroll:SetVerticalScroll(0)
Panels.List.Layout(ui.elementPanel)
World.FireScript(Header(GROUP), "OnClick")
CheckFirstMember()
reduced = false
ui.listScroll:SetVerticalScroll(0)
ui.listScroll:SetHeight(460)
Panels.List.Layout(ui.elementPanel)

-- The inspector (owner 2026-12-11): every heading of a home that folds is a section with the parts list's heading anatomy and
-- numbers (caret, title, rule, the air above and below it). It lists and builds none of its rows while folded, and stays as the
-- player set it for every scope of the home and on a page built again (the menu state); a caption stays a plain label. A reveal
-- opens the section that holds its row. Shift-click folds every section when one is open, else opens every one, at once and with
-- the clicked heading in place.
-- The unit and group editors list homes (MSUF_Menu2_UnitEditorHomes.lua): Party's stand in. Health bar opens on its lead sections
-- (Color, Texture) above captions and sections that start folded (Gradient and gloss with its governed rows, Maximum-health loss
-- of one row, Heal prediction); Power bar and Portrait are the homes picked in between. A home's sections name no count while
-- folded (the shell's design: their switch and summary instead); the parts list's long-list default is the homes' lead rule.
-- The list heading the sections share their anatomy with: the Frame Defaults parts list's group above.
local group, listAt = Header(GROUP), Index(GROUP)
local listAbove, listBelow = Top(GROUP) - ui.listY[listAt], ui.listY[listAt + 1] - Top(GROUP) - group:GetHeight()
local Homes = M.UnitEditorHomes
ui = Sized(assert(M.GroupEditor.Open("party")))
mw:RunTimers()
assert(ui.homes, "Party lists no homes")
local HOME, OTHER, THIRD = "Health bar", "Power bar", "Portrait"
local function Id(home, name) return home .. "//" .. name end
local OPENED, SHARED, SINGLE = Id(HOME, "Gradient and gloss"), Id(HOME, "Health change"), Id(HOME, "Saved bar style")
local CAPTION, THIRD_SECTION = Id("Health text", "~Positions"), Id(THIRD, "Border")
local function Show(home)
    Homes.Open(ui, home)
    mw:RunTimers()
    return true
end
local function Setting(part, name)
    for _, s in ipairs(ui.partByKey[part].settings) do
        if s.savedKey:match("([^.]+)$") == name then return s end
    end
    error("no setting " .. name)
end
local function Entry(setting)
    for _, entry in ipairs(ui.entries) do if entry.setting == setting then return entry end end
end
local function Section(name)
    local frame = ui.currentRows.disclosures and ui.currentRows.disclosures[name]
    return assert(frame and frame:IsShown() and frame, "no section " .. name)
end
local function Shown(setting)
    local frame = ui.currentRows.widgets[setting.key]
    return frame and frame:IsShown() or false
end
local function At(name)
    for index, entry in ipairs(ui.entries) do if entry.heading == name then return index end end
    error("no heading " .. name .. " listed")
end
-- The inspector scrolled to `offset` (the scroll bar reads the list's height first, as a reveal does) and painted there.
local function ScrollTo(offset)
    ui.inspectorPanel:_msuf2RefreshScrollBar()
    ui.inspectorPanel:SetVerticalScroll(offset)
    Panels.Inspector.PaintRows(ui)
end
-- The section's heading, scrolled to the top of the inspector and painted.
local function Into(name)
    ScrollTo(ui.entryTops[At(name) + 1])
    return Section(name)
end
local function PointX(region, which)
    for i = 1, region:GetNumPoints() do
        local point, _, _, x = region:GetPoint(i)
        if point == which then return x end
    end
end
local function Settle() M.Theme.StopAllMenuAnimations() end
-- The home's open sections are the menu state's, one set for every scope of the frame kind: its table, kept as the rows read it.
local state = M.GetPersistentMenuStateTable("editorSections")
local function Saved(home)
    local key = ui.ctx.key .. "/home:" .. home
    state[key] = state[key] or {}
    return state[key]
end
-- A palette or Target's single fill switch lives entirely on its heading. Neither may offer an empty fold.
local function HeadingOnly(entry)
    if entry.heading == "Castbar//Bar" and ui.scope == "target" then
        assert(entry.switch and entry.switch.savedKey == "general.castbarOpositeDirectionTarget"
            and not entry.first and not entry.disclosure and entry.expanded, "Target's fill switch must have no empty fold")
        return true
    end
    return entry.dots ~= nil and entry.first == nil and entry.switch == nil and not entry.disclosure
end
-- The rows each section of the shown home holds, every section opened; the player's folds stay as they were.
local function Held(home)
    local saved, was = Saved(home), {}
    for id, open in pairs(saved) do was[id] = open end
    World.OpenSections(ui)
    local held, name = {}, nil
    for _, entry in ipairs(ui.entries) do
        if entry.heading then
            name = entry.section and not HeadingOnly(entry) and entry.heading or nil
            if name then held[name] = 0 end
        elseif name then held[name] = held[name] + 1 end
    end
    for id in pairs(saved) do saved[id] = nil end
    for id, open in pairs(was) do saved[id] = open end
    ui.refreshEditorControls = true
    ui:RefreshSelection()
    mw:RunTimers()
    return held
end
-- No row is listed under a folded section.
local function AtRest(what)
    local closed
    for _, entry in ipairs(ui.entries) do
        if entry.heading then closed = entry.disclosure and not entry.expanded and entry.heading or nil
        elseif closed then
            local name = entry.setting and entry.setting.label or entry.custom and entry.custom.key
            error(("%s lists %s under the folded section %s"):format(what, tostring(name), closed))
        end
    end
end
-- How a home starts while nothing of it is set: its lead sections open, with no caret; every other section folded.
local function Default(where)
    for _, entry in ipairs(ui.entries) do
        if entry.section and not HeadingOnly(entry) then
            local lead = entry.homeSection.open and true or false
            assert(entry.disclosure == not lead and entry.expanded == lead,
                ("%s: the section %s starts %s"):format(where, entry.heading, entry.expanded and "open" or "folded"))
        end
    end
end
assert(Show(HOME) and next(Saved(HOME)) == nil, HOME .. " is set before the test")
Default(HOME)
AtRest(HOME .. " as it starts")
local held = Held(HOME)
-- A folded section lists and builds none of its rows; a click opens it, and the menu state keeps that.
local gain = Setting("Health", "gradientStrength")
assert(not Entry(gain) and ui.currentRows.widgets[gain.key] == nil, "a folded section lists or builds its rows")
World.FireScript(Into(OPENED), "OnClick")
Settle()
assert(ui.entries[At(OPENED)].expanded and Saved(HOME)[OPENED] == true, "a click did not open a section its home folded")
local change = Into(OPENED)
assert(Entry(gain) and Shown(gain), "an open section hides its rows")
-- The anatomy: the parts list's group heading, caret, title and height. Each sits low in its slot, more above it than below. The
-- numbers differ, as the rows around them do: the list's rows touch (8 above its heading, none below), the inspector's rows stand
-- 2 inside their frames and 4 apart (6 above and 2 below in the slot: 12 from the content above, 4 to the content below).
local index, tops = At(OPENED), ui.entryTops
local above, below = change._msuf2AtY - tops[index + 1], tops[index + 2] - change._msuf2AtY - change:GetHeight()
assert(change.folds and change.arrow:IsShown() and PointX(change.arrow, "LEFT") == PointX(group.arrow, "LEFT")
    and PointX(change.title, "LEFT") == PointX(group.title, "LEFT") and change:GetHeight() == 40 and group:GetHeight() == 24
    and Near(above, 6) and Near(below, 2) and Near(listAbove, 8) and Near(listBelow, 0),
    ("wrong 48-pixel section spacing (%s above, %s below; list %s, %s)"):format(above, below, listAbove, listBelow))
-- Folding: the rows stay listed until the fold has shut, then they leave the list.
local refreshes = built.refresh
World.FireScript(change, "OnClick")
local section = assert(ui.sectionFold, "a click on a section heading started no fold").driver
Accordion(section, "the folding section")
assert(Entry(gain) and Shown(gain), "a folding section dropped its rows at once")
Frame(section, 0.5, "a folding section")
Tick(section, 0.01)
assert(Entry(gain) and not Shown(gain), "the fold did not pass the rows of the folding section")
Settle()
assert(not section:GetScript("OnUpdate") and not Entry(gain), "the folded section still lists its rows")
assert(built.refresh == refreshes + 1, ("a folding section listed the entries %d times"):format(built.refresh - refreshes))
-- The fold is the home's in every scope, kept in the menu state: a home opened again, and the home in another scope, list it
-- folded. Switched quickly through the group's scopes, each reads the open state the others wrote.
assert(Show(OTHER) and Show(HOME) and not Entry(gain), "a home opened again lists the rows of the section the player folded")
assert(Saved(HOME)[OPENED] == false, "the folded section is not in the menu state")
local scopes = {}
for _, scope in ipairs({ "raid", "mythicraid", "party" }) do
    if ui:SetScope(scope) then
        scopes[#scopes + 1] = scope
        Show(HOME)
        assert(ui.entries[At(OPENED)].disclosure and not ui.entries[At(OPENED)].expanded, scope .. "'s " .. HOME .. " does not share the fold")
    end
end
assert(#scopes >= 2 and ui.scope == "party", "the group editor has no other scope to share the fold with")
assert(ui:SetScope(scopes[1]) and Show(HOME))
World.FireScript(Into(OPENED), "OnClick")
Settle()
for _, scope in ipairs(scopes) do
    assert(ui:SetScope(scope) and Show(HOME) and ui.entries[At(OPENED)].expanded, scope .. " does not read the section " .. scopes[1] .. " opened")
end
World.FireScript(Into(OPENED), "OnClick")
Settle()
assert(not ui.entries[At(OPENED)].expanded and Saved(HOME)[OPENED] == false, "the section did not fold again")
-- A header at the bottom of the inspector must expose its first row on opening.
do
    local panel = ui.inspectorPanel
    local height = panel:GetHeight()
    panel:SetHeight(130)
    local first = At(OPENED)
    ScrollTo(math.max(0, ui.entryTops[first + 1] - 93))
    World.FireScript(Section(OPENED), "OnClick")
    Settle()
    assert(ui.entryTops[first + 1] >= panel:GetVerticalScroll() and
        ui.entryTops[first + 3] <= panel:GetVerticalScroll() + panel:GetHeight(),
        "opened section hides first setting below inspector")
    World.FireScript(Section(OPENED), "OnClick")
    Settle()
    panel:SetHeight(height)
end
-- Opening: the rows are listed at once and show as the fold passes them.
change = Into(OPENED)
refreshes = built.refresh
World.FireScript(change, "OnClick")
Accordion(section, "the opening section")
assert(Entry(gain) and not Shown(gain), "the section did not start from its folded place")
Frame(section, 0.5, "an opening section")
Settle()
assert(not section:GetScript("OnUpdate") and Shown(gain), "the opened section hides its rows")
assert(built.refresh == refreshes + 1, ("an opening section listed the entries %d times"):format(built.refresh - refreshes))
-- Another home picked while a section still moves (within its 150 ms): the fold ends with the home that is left. Both homes show
-- their own sections at rest, no row under a folded caret, and the caret's next click works.
World.FireScript(Into(SHARED), "OnClick")
assert(ui.sectionFold.heading == SHARED and Show(THIRD))
AtRest(THIRD .. ", picked while a section of " .. HOME .. " opened,")
assert(not ui.sectionFold.heading and not section:GetScript("OnUpdate"), "a section of the home that was left still moves")
Settle()
AtRest(THIRD .. ", after the fold it was picked in,")
local listed = #ui.entries
World.FireScript(Into(THIRD_SECTION), "OnClick")
Settle()
assert(#ui.entries > listed, "the caret of a section did nothing after a home was picked mid-fold")
AtRest(THIRD .. ", its section opened,")
-- The same while a section folds: the home that was left lists it folded when it is picked again.
World.FireScript(Into(THIRD_SECTION), "OnClick")
assert(ui.sectionFold.heading == THIRD_SECTION and Show(HOME))
Settle()
AtRest(HOME .. ", picked while a section of " .. THIRD .. " folded,")
assert(ui.entries[At(SHARED)].expanded, HOME .. "'s section opened mid-fold did not stay open")
assert(Show(THIRD) and #ui.entries == listed, THIRD .. ", left while its section folded, lists it open")
assert(Show(HOME))
World.FireScript(Into(SHARED), "OnClick")
Settle()
assert(not ui.entries[At(SHARED)].expanded, HOME .. "'s section did not fold again")
AtRest(HOME .. ", its section folded again,")
-- A reveal (a reason link, a "Set in" jump) and a search hit open the folded section that holds their row.
local whenFull = Setting("Health", "tempMaxHealthOpacity")
local hidden = assert(Homes.SectionOf(ui.homes, ui.partByKey.Health, whenFull), "no section holds " .. whenFull.savedKey).id
assert(ui.entries[At(hidden)].disclosure and not ui.entries[At(hidden)].expanded, "the section of " .. whenFull.savedKey .. " is not folded")
assert(not Entry(whenFull) and ui:Reveal("party", "Health", whenFull) and Entry(whenFull), "a reveal did not open its section")
World.FireScript(Into(hidden), "OnClick")
Settle()
assert(not Entry(whenFull), "the section did not fold again")
local found, why = M.EditorPilot.RevealResult(whenFull.page, { controlId = whenFull.control, settingKey = whenFull.savedKey })
assert(found, ("the search route to %s on %s failed: %s"):format(whenFull.control, whenFull.page, tostring(why)))
assert(Entry(whenFull) and ui.currentRows.openDetails[hidden], "a search hit did not open its section")
-- Shift-click folds every section when one is open, else opens every one: at once, with the clicked heading in place. The
-- inspector is short here, so the heading can keep its place in the shorter list too.
assert(Show(HOME))
local panel = ui.inspectorPanel
panel:SetSize(380, 150)
local function Place(name) return Section(name)._msuf2AtY - panel:GetVerticalScroll() end
local sections = {}
for _, entry in ipairs(ui.entries) do if entry.disclosure then sections[#sections + 1] = entry.heading end end
assert(#sections > 3, HOME .. " has too few sections to fold them all")
local second, last = sections[2]
ScrollTo(ui.entryTops[At(second) + 1] - 34)
local place = Place(second)
shiftDown = true
World.FireScript(Section(second), "OnClick")
shiftDown = false
assert(not ui.sectionFold.heading and not section:GetScript("OnUpdate"), "Shift-click folded the sections with the motion")
for _, entry in ipairs(ui.entries) do
    assert(not entry.disclosure or not entry.expanded, "Shift-click left a section open: " .. tostring(entry.heading))
end
AtRest(HOME .. ", its sections folded by Shift-click,")
assert(Near(Place(second), place), "Shift-click moved its heading")
ScrollTo(math.max(0, ui.inspectorChild:GetHeight() - panel:GetHeight()))
-- A subordinate section disappears when its parent is folded.
for _, entry in ipairs(ui.entries) do if entry.disclosure then last = entry.heading end end
assert(last and not ui.entries[At(last)].expanded, "missing last folded heading")
place = Place(last)
shiftDown = true
World.FireScript(Section(last), "OnClick")
shiftDown = false
for _, entry in ipairs(ui.entries) do
    assert(not entry.disclosure or entry.expanded, "Shift-click left a section folded: " .. tostring(entry.heading))
end
assert(Near(Place(last), place), "Shift-click on a folded home moved its heading")
panel:SetSize(380, 470)
-- A folded section stays folded on a page built again (a resize, an undo), and its rows are not built.
World.FireScript(Into(OPENED), "OnClick")
Settle()
assert(M.RepaintPageAfterDataChange("gf_editor", "fold test", { rebuild = true }))
mw:RunTimers()
assert(M.cache.gf_editor.editorUI ~= ui, "the page was not built again")
ui = Sized(M.cache.gf_editor.editorUI)
assert(Show(HOME))
gain = Setting("Health", "gradientStrength")
assert(not Entry(gain) and ui.currentRows.widgets[gain.key] == nil, "a rebuilt page lists or builds a row of a folded section")
Into(OPENED)
assert(ui.currentRows.widgets[gain.key] == nil, "a rebuilt page opened the folded section")
-- A section of one row folds just like a multi-row section (caret, tooltip, click to fold/open). A governed row sits one step in
-- under its switch.
assert(held[SINGLE] == 1, SINGLE .. " is no section of one row")
World.FireScript(Into(OPENED), "OnClick")
Settle()
local lone = Into(SINGLE)
local single = ui.entries[At(SINGLE)]
assert(lone.section and single.disclosure and lone.folds and lone.arrow and lone.arrow:IsShown() and lone:IsMouseEnabled()
    and PointX(lone.arrow, "LEFT") == PointX(group.arrow, "LEFT")
    and PointX(lone.title, "LEFT") == PointX(group.title, "LEFT") and Near(lone:GetHeight(), change:GetHeight()),
    "a one-row section does not have folding section anatomy")
local wasOpen = single.expanded
World.FireScript(lone, "OnClick")
Settle()
assert(ui.entries[At(SINGLE)].expanded == not wasOpen, "a one-row section did not fold or open on click")
World.FireScript(Into(SINGLE), "OnClick")
Settle()
assert(ui.entries[At(SINGLE)].expanded == wasOpen, "a one-row section did not go back on click")
local head, row = Setting("Health", "enableGradient"), Setting("Health", "gradientStrength")
Into(OPENED)
local headFrame, rowFrame = ui.currentRows.widgets[head.key], ui.currentRows.widgets[row.key]
assert(Entry(head).block == "head" and Entry(row).block == "row" and headFrame and rowFrame
    and rowFrame._msuf2AtX - headFrame._msuf2AtX == 8, "a governed row does not sit one step in under its switch")
-- The home's folds go back to the default.
for id in pairs(Saved(HOME)) do Saved(HOME)[id] = nil end
ui.refreshEditorControls = true
ui:RefreshSelection()
mw:RunTimers()
-- A caption keeps a plain label's anatomy (no caret, no count, the label's slot); a section under it is a folding heading.
assert(Show("Health text"))
ScrollTo(ui.entryTops[At(CAPTION) + 1])
local label = assert(ui.currentRows.headers[CAPTION], "missing caption " .. CAPTION)
assert(label:IsShown() and not label.folds and not label.section and label:GetHeight() == 40 and PointX(label.title, "LEFT") == 2
    and not label.count, "a caption took the anatomy of a section")
assert(Section(Id("Health text", "Left")).folds, "the section under the caption does not fold")

-- Whole group > Scale by raid size, the list the owner named (Party > Scaling: 35 rows in one run before): the lead rows and one
-- closed section per raid size.
assert(Show("Whole group") and next(Saved("Whole group")) == nil, "Whole group is set before the test")
local sizes, caption, under = 0, nil, 0
for _, entry in ipairs(ui.entries) do
    if entry.heading then
        caption = not entry.section and entry.label or caption
        if entry.section and entry.label:find("players", 1, true) then
            sizes = sizes + 1
            assert(entry.disclosure and not entry.expanded, "a raid size section does not start closed: " .. entry.heading)
        end
    elseif caption == "Scale by raid size" then under = under + 1 end
end
assert(sizes == 4 and under == 0, ("Scale by raid size lists %d rows and %d raid size sections at first sight"):format(under, sizes))
local all = 0
World.OpenSections(ui)
caption = nil
for _, entry in ipairs(ui.entries) do
    if entry.heading and not entry.section then caption = entry.label
    elseif entry.setting and caption == "Scale by raid size" then all = all + 1 end
end
assert(all > 25, "the opened Scale by raid size lost rows: " .. all)
for id in pairs(Saved("Whole group")) do Saved("Whole group")[id] = nil end
-- A normal click uses the same motion for headings with and without their own switch.
local function CheckFold(id)
    local header = Into(id)
    assert(not header.entry.expanded, id .. " already open")
    local before = #ui.entries
    World.FireScript(header, "OnClick")
    local fold = ui.sectionFold
    assert(fold and fold.heading == id, ui.scope .. " snapped open " .. id)
    Accordion(fold.driver, id)
    Frame(fold.driver, 0.5, id)
    local middle = ui.inspectorChild:GetHeight()
    Settle()
    assert(Section(id).entry.expanded and not fold.driver:GetScript("OnUpdate"), id .. " failed to settle open")
    assert(ui.inspectorChild:GetHeight() > middle, id .. " skipped its intermediate height")
    World.FireScript(Section(id), "OnClick")
    Accordion(fold.driver, id)
    Frame(fold.driver, 0.5, id)
    Settle()
    assert(not Section(id).entry.expanded and not fold.driver:GetScript("OnUpdate"), id .. " failed to settle closed")
    assert(#ui.entries == before, id .. " left rows behind")
end
local function AuraFolds(editor)
    ui = Sized(assert(editor))
    for _, home in ipairs({ "Buffs", "Debuffs" }) do
        Show(home)
        for _, name in ipairs({ "Never show", "Cooldown", "Stack count", "Duration bar" }) do
            local id = home .. "/" .. home .. "/" .. name
            CheckFold(id)
            Saved(home)[id] = nil
        end
        AtRest(ui.scope .. " " .. home)
    end
end
AuraFolds(M.EditorPilot.Open("player"))
AuraFolds(M.GroupEditor.Open("party"))
-- Children can be separated from their parent by independent sections. Only the children fold with it.
Show(HOME)
do
    local child = Id(HOME, "Saved bar style")
    local sibling = Id(HOME, "Opacity")
    ui.inspectorPanel:SetHeight(2200)
    local function ShownHeader(id)
        local frame = ui.currentRows.disclosures[id]
        return frame and frame:IsShown()
    end
    local function Nested(parent, dependent, independent)
        World.OpenSections(ui)
        assert(Into(parent) and ShownHeader(dependent), "missing child " .. dependent)
        World.FireScript(Into(parent), "OnClick")
        local fold = ui.sectionFold
        Frame(fold.driver, 0.001, parent)
        assert(not ShownHeader(dependent), dependent .. " stays visible until its parent snaps shut")
        if independent then assert(ShownHeader(independent), independent .. " folded with " .. parent) end
        Settle()
        World.FireScript(Into(parent), "OnClick")
        assert(not ShownHeader(dependent), dependent .. " appeared before its parent opened")
        Settle()
        assert(ui.entries[At(dependent)].expanded, dependent .. " lost its open state")
    end
    local saved, was = Saved(HOME), {}
    for id, value in pairs(saved) do was[id] = value end
    Nested(OPENED, child, sibling)
    Nested(SHARED, Id(HOME, "Absorbs"))
    for id in pairs(saved) do saved[id] = was[id] end
    ui.refreshEditorControls = true
    ui:RefreshSelection()
    ui.inspectorPanel:SetHeight(470)
end
-- The last group in the homes list uses the parts list's animation and scroll handling.
ui = Sized(assert(M.EditorPilot.Open("player")))
do
    local function More()
        for _, row in ipairs(ui.listRows) do
            if row:IsShown() and row.hit.home and row.hit.home.fold then return row end
        end
        error("no More parts row")
    end
    ui.listScroll:SetHeight(1300)
    Panels.List.Layout(ui.elementPanel)
    local closed = ui.listChild:GetHeight()
    World.FireScript(More(), "OnClick", "LeftButton")
    local driver = assert(ui.listFold, "More parts snapped open").driver
    Accordion(driver, "More parts")
    Frame(driver, 0.5, "More parts")
    local half = ui.listChild:GetHeight()
    Settle()
    assert(half > closed and half < ui.listChild:GetHeight(), "More parts skipped its intermediate height")
    World.FireScript(More(), "OnClick", "LeftButton")
    Frame(driver, 0.5, "More parts closing")
    local member = More().hit.home.members[1]
    assert(Homes.Open(ui, member.key))
    Settle()
    Panels.List.Layout(ui.elementPanel)
    local row = ui.visibleByKey[member.key]
    assert(row and row:IsShown() and ui.listChild:GetHeight() > half, "a closing group hid the selected home")
    World.FireScript(More(), "OnClick", "LeftButton")
    Settle()
    assert(not driver:GetScript("OnUpdate") and Near(closed, ui.listChild:GetHeight()), "More parts kept its rows")
    reduced = true
    World.FireScript(More(), "OnClick", "LeftButton")
    assert(not driver:GetScript("OnUpdate") and ui.listChild:GetHeight() > half, "More parts ignored reduced motion")
    World.FireScript(More(), "OnClick", "LeftButton")
    reduced = false
end
-- Every view of every home of every scope, as it first opens: its lead sections open, the rest folded while nothing of it is set,
-- each section listed holds a row, no row is listed under a folded section, and every folding section takes the mouse and says
-- what a click and a Shift-click do.
local swept, folding, singles, starts = 0, 0, 0, 0
local tips = {}
local function Tips(where, name)
    for _, frame in pairs(ui.currentRows.disclosures or {}) do
        if frame:IsShown() then
            assert(frame:IsMouseEnabled() == frame.folds and frame._msuf2SearchTooltipTitle == "Click: fold or open this section"
                and frame._msuf2SearchTooltipBody == "Shift-click: fold or open all sections", where .. ": the tooltip of " .. frame.heading)
            if frame.folds then tips[name] = (tips[name] or 0) + 1 end
        end
    end
end
local function Sections(where, home)
    AtRest(where)
    if next(Saved(home.key)) == nil then
        Default(where)
        starts = starts + 1
    end
    for id, count in pairs(Held(home.key)) do
        assert(count > 0, ("%s: the section %s is listed with no row"):format(where, id))
        if count > 1 then folding = folding + 1 else singles = singles + 1 end
    end
end
-- The parts list's full lists (Frame Defaults, the group's pets): a long one (over 20 rows) starts on the section that leads it,
-- every other section folded, a short one with every section open, while nothing of it is set; each heading is a section that
-- folds whenever it holds a row and names that count; a setting of the detached power bar is listed under the switch that
-- detaches it.
local Long, longs, shorts = M.UnitEditorSections.LongList, 0, 0
local function PartSections(where, part)
    AtRest(where)
    if next(state[ui.ctx.key .. "/" .. part.key] or {}) == nil then
        local long = Long(ui, part)
        for at, entry in ipairs(ui.entries) do
            local after = ui.entries[at + 1]
            if entry.disclosure then
                assert(entry.expanded == (not long or at == 1) and (entry.expanded or not (after and after.setting)),
                    ("%s: the section %s starts %s"):format(where, entry.heading, entry.expanded and "open" or "folded"))
            end
        end
        if long then longs = longs + 1 else shorts = shorts + 1 end
    end
    World.OpenSections(ui)
    local counts, name, detach = {}, nil, nil
    for _, entry in ipairs(ui.entries) do
        if entry.heading then name, counts[entry.heading] = entry.heading, 0 elseif name then counts[name] = counts[name] + 1 end
    end
    for _, entry in ipairs(ui.entries) do
        if entry.heading then
            assert(entry.section and entry.disclosure == (entry.count >= 1) and entry.count == counts[entry.heading],
                ("%s: the section %s holds %d rows and names %s"):format(where, entry.heading, counts[entry.heading], tostring(entry.count)))
            if entry.count > 1 then folding = folding + 1 else singles = singles + 1 end
        end
        local key = entry.setting and entry.setting.savedKey
        local field = key and key:match("([^.]+)$")
        if field == "powerBarDetached" then detach = true
        elseif field and field:find("^detachedPower") then
            assert(detach, ("%s lists %s above the switch that detaches the bar"):format(where, tostring(entry.setting.label)))
        end
    end
    swept = swept + 1
end
local function Sweep(editor, name)
    ui = Sized(assert(editor, "no " .. name .. " editor"))
    for _, scope in ipairs(ui.mod.spec.scopes) do
        if (ui:SetScope(scope) or ui.scope == scope) and ui.homes then
            for _, home in ipairs(ui.homes) do
                for _, tab in ipairs(home.tabs or { false }) do
                    Homes.Open(ui, home.key)
                    if tab then ui:SelectPart(tab.parts[1].key, true) end
                    mw:RunTimers()
                    local where = name .. " " .. ui.scope .. " > " .. home.key .. (tab and " > " .. tab.label or "")
                    Tips(where, name)
                    Sections(where, home)
                    swept = swept + 1
                end
            end
        elseif ui.scope == scope then
            for _, part in ipairs(ui.parts) do
                if not part.utility and ui:SelectPart(part.key, true, nil, "all") then
                    PartSections(name .. " " .. scope .. " > " .. part.key, part)
                    Tips(name .. " " .. scope .. " > " .. part.key, name)
                end
            end
        end
    end
end
Sweep(M.EditorPilot.Open("all frames"), "defaults")
Sweep(M.EditorPilot.Open("player"), "unit")
Sweep(M.GroupEditor.Open("party"), "group")
-- The group's long lists are homes now: Frame Defaults keeps the parts list's long ones. The five timer bars' short lists left
-- Frame Defaults for sections of Player's Castbar home (Forever keeps 18 short lists, Mainline 21).
assert(swept > 100 and folding > 100 and singles > 0 and starts > 30 and longs > 3 and shorts > 15,
    ("the sweep saw %d home views and full lists, %d sections that fold, "
    .. "%d of one row, %d homes, %d long and %d short lists as they start"):format(swept, folding, singles, starts, longs, shorts))
assert(tips.defaults and tips.unit and tips.group, "an editor shows no section with its tooltip")
-- The detached power bar's text layer is listed in its text section, with the other settings of that text.
ui = Sized(assert(M.EditorPilot.Open("player")))
local power = assert(ui.partByKey.Power)
local function SectionOfField(field)
    for _, s in ipairs(power.settings) do
        -- A field may have a twin row (the same saved key under another control) that no home lists: the first listed one counts.
        local section = s.savedKey and s.savedKey:match("([^.]+)$") == field and M.UnitEditorHomes.SectionOf(ui.homes, power, s)
        if section then return section end
    end
end
local layer, text = SectionOfField("powerTextLayer"), SectionOfField("detachedPowerBarTextOnBar")
assert(layer and layer == text, "the detached bar's text layer is listed under " .. tostring(layer and layer.id)
    .. ", its text under " .. tostring(text and text.id))
print(("menu_editor_fold_motion_smoke %s: groups and sections fold along the accordion curve at no layout per frame; %d full lists "
    .. "show their headings as folding sections (%d multi-row, %d one-row) and no row under a folded one; %d homes and %d long lists start on "
    .. "their lead, %d short ones open"):format(client, swept, folding, singles, starts, longs, shorts))
