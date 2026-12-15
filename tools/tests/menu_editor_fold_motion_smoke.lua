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
-- The widget fixture does not calculate anchor-driven sizes: the panels need them to paint.
local function Sized(editor)
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 470)
    editor.listScroll:SetHeight(460)
    editor:Layout()
    return editor
end
local ui = Sized(assert(M.cache.uf_editor.editorUI))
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
local function InGroup(hit) return hit.part and not hit.setting and ui.mod.adapter.PartGroup(hit.part, ui.scope) == "Bars" end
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
local bars = Header("Bars")
assert(bars.folds and bars.arrow and bars.arrow:IsShown(), "a group heading of the parts list has no caret")
-- The editor opens with its groups closed (menu_editor_fold_memory_smoke.lua).
assert(Listed() == 0, "Bars is open on the first open")
local after = ui.listEntries[Index("Bars") + 1].heading
local closedY = Top(after)
local layouts = built.layout
World.FireScript(Header("Bars"), "OnClick")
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
World.FireScript(Header("Bars"), "OnClick")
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
World.FireScript(Header("Bars"), "OnClick")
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
local short = ui.listY[Index("Bars") + 1] + 8
World.FireScript(Header("Bars"), "OnClick")
M.Theme.StopAllMenuAnimations()
ui.listScroll:SetHeight(short)
Panels.List.Layout(ui.elementPanel)
local shut = ShownList()
World.FireScript(Header("Bars"), "OnClick")
assert(list:GetScript("OnUpdate") and ShownList() == shut, "the opening group does not start from the closed list in the short view")
M.Theme.StopAllMenuAnimations()
local settled = ShownList()
ui.listY.entries = nil
Panels.List.Layout(ui.elementPanel)
assert(settled ~= shut and settled == ShownList(), "the opened group left shown past the view: " .. settled .. " | a fresh layout: " .. ShownList())
local function CheckFirstMember()
    local i = Index("Bars")
    local y = ui.listScroll:GetVerticalScroll()
    assert(y <= ui.listY[i] and y + short >= ui.listY[i + 2], "opening Bars at the lower edge left every option below the view")
end
CheckFirstMember()
reduced = true
World.FireScript(Header("Bars"), "OnClick")
ui.listScroll:SetVerticalScroll(0)
Panels.List.Layout(ui.elementPanel)
World.FireScript(Header("Bars"), "OnClick")
CheckFirstMember()
reduced = false
ui.listScroll:SetVerticalScroll(0)
ui.listScroll:SetHeight(460)
Panels.List.Layout(ui.elementPanel)

-- The inspector (owner 2026-12-11): every heading of a full list is a section with the parts list's heading anatomy and numbers
-- (caret, title, rule, the air above and below it). Every section of one or more rows folds: it starts open (in a long list only
-- the one that leads it), names its row count while folded, lists and builds none of its rows then, and stays as the player set
-- it for every scope of the part and on a page built again (the menu state); a heading of Basics stays a plain label. A reveal
-- opens the section that holds its row. Shift-click folds every section when one is open, else opens every one, at once and with
-- the clicked heading in place. OPENED is a section of Power, SHARED the name of a section of Power and of Portrait.
local OPENED, SHARED = "Gradient and gloss", "Look"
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
-- The count a folded section shows; nil while it shows none.
local function Count(name)
    local count = Section(name).count
    return count and count:IsShown() and tonumber(count:GetText()) or nil
end
-- The rows each section of the list holds, every section opened.
local function Held()
    World.OpenSections(ui)
    local held, name = {}, nil
    for _, entry in ipairs(ui.entries) do
        if entry.heading then name, held[entry.heading] = entry.heading, 0
        elseif name then held[name] = held[name] + 1 end
    end
    return held
end
-- The section a row is listed in.
local function Holder(setting)
    local name
    for _, entry in ipairs(ui.entries) do
        if entry.heading then name = entry.heading elseif entry.setting == setting then return name end
    end
end
-- How a list starts while nothing of it is set: a short one with every section open; a long one (over 20 rows) only on the
-- section that leads it, every other section folded (a part never opens on headings alone). The menu state keeps nothing until
-- the player sets something, and a click opens a section that the default folded.
local Long, state = M.UnitEditorSections.LongList, M.GetPersistentMenuStateTable("editorSections")
local function Unset(part) return next(state[ui.ctx.key .. "/" .. part] or {}) == nil end
-- The sections of the list shown start as the default says; the first that starts folded.
local function Default(where, long)
    local shut
    for index, entry in ipairs(ui.entries) do
        local after = ui.entries[index + 1]
        if entry.disclosure then
            assert(entry.expanded == (not long or index == 1) and (entry.expanded or not (after and after.setting)),
                ("%s: the section %s starts %s"):format(where, entry.heading, entry.expanded and "open" or "folded"))
            shut = shut or not entry.expanded and entry.heading or nil
        end
    end
    return shut
end
local function Starts(part, long)
    assert(ui:SelectPart(part, true, nil, "all") and Unset(part) and Long(ui, ui.partByKey[part]) == long,
        ("%s is set, or not a %s list"):format(part, long and "long" or "short"))
    return Default(part, long)
end
assert(not Starts("Health", false), "a short list starts with a section folded")
local HEAL = "Absorb and heal prediction"
local folded = assert(Starts(HEAL, true), "a long list starts with no section folded")
assert(ui.entries[1].expanded and ui.entries[2].setting, "a long list does not start on the rows of the section that leads it")
assert(Into(folded) and Count(folded) == ui.entries[At(folded)].count and Unset(HEAL), "a folded section names no count, or its start was saved")
World.FireScript(Section(folded), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(ui.entries[At(folded)].expanded and (state[ui.ctx.key .. "/" .. HEAL] or {})[folded] == true, "a click did not open a section its list folded")
local gain = Setting("Power", "enablePowerGradient")
assert(Starts("Power", true) and ui.entries[1].setting, "Power does not start on its rows above the sections")
assert(not Entry(gain) and ui.currentRows.widgets[gain.key] == nil, "a folded section lists or builds its rows")
local held = Held()
local change = Into(OPENED)
assert(Entry(gain) and Shown(gain) and not Count(OPENED), "an open section hides its rows or shows a count")
-- The anatomy: the parts list's group heading, caret, title and height. Each sits low in its slot, more above it than below. The
-- numbers differ, as the rows around them do: the list's rows touch (8 above its heading, none below), the inspector's rows stand
-- 2 inside their frames and 4 apart (6 above and 2 below in the slot: 12 from the content above, 4 to the content below).
local group, index, listAt, tops = Header("Bars"), At(OPENED), Index("Bars"), ui.entryTops
local above, below = change._msuf2AtY - tops[index + 1], tops[index + 2] - change._msuf2AtY - change:GetHeight()
local listAbove, listBelow = Top("Bars") - ui.listY[listAt], ui.listY[listAt + 1] - Top("Bars") - group:GetHeight()
assert(change.folds and change.arrow:IsShown() and PointX(change.arrow, "LEFT") == PointX(group.arrow, "LEFT")
    and PointX(change.title, "LEFT") == PointX(group.title, "LEFT") and change:GetHeight() == 24 and group:GetHeight() == 24
    and Near(above, 6) and Near(below, 2) and Near(listAbove, 8) and Near(listBelow, 0),
    ("a section does not have the parts list's heading anatomy (%s above, %s below; list %s, %s)"):format(above, below, listAbove, listBelow))
-- Folding: the rows stay listed until the fold has shut, then they leave the list and the heading names how many they are.
local refreshes = built.refresh
World.FireScript(change, "OnClick")
local section = assert(ui.sectionFold, "a click on a section heading started no fold").driver
Accordion(section, "the folding section")
assert(Entry(gain) and Shown(gain), "a folding section dropped its rows at once")
Frame(section, 0.5, "a folding section")
Tick(section, 0.01)
assert(Entry(gain) and not Shown(gain), "the fold did not pass the rows of the folding section")
M.Theme.StopAllMenuAnimations()
assert(not section:GetScript("OnUpdate") and not Entry(gain), "the folded section still lists its rows")
assert(built.refresh == refreshes + 1, ("a folding section listed the entries %d times"):format(built.refresh - refreshes))
assert(Count(OPENED) == held[OPENED] and ui.entries[At(OPENED)].count == held[OPENED],
    ("the folded section names %s rows, it holds %d"):format(tostring(Count(OPENED)), held[OPENED]))
-- The fold is the part's in every scope, kept in the menu state: a part picked again, and the part in another scope, list it folded.
local function Repick() return ui:SelectPart("Portrait", true, nil, "all") and ui:SelectPart("Power", true, nil, "all") end
assert(Repick() and not Entry(gain), "a part picked again lists the rows of the section the player folded")
local remembered = M.GetPersistentMenuStateTable("editorSections")[ui.ctx.key .. "/Power"]
assert(remembered and remembered[OPENED] == false, "the folded section is not in the menu state")
assert(ui:SetScope("target") and ui:SelectPart("Power", true, nil, "all"))
assert(ui.entries[At(OPENED)].disclosure and not ui.entries[At(OPENED)].expanded, "the target's Power does not share the player's fold")
assert(ui:SetScope("player") and ui:SelectPart("Power", true, nil, "all"))
-- A header at the bottom of the inspector must expose its first row on opening.
do
    local panel = ui.inspectorPanel
    local height = panel:GetHeight()
    panel:SetHeight(130)
    local first = At(OPENED)
    ScrollTo(math.max(0, ui.entryTops[first + 1] - 93))
    World.FireScript(Section(OPENED), "OnClick")
    M.Theme.StopAllMenuAnimations()
    assert(ui.entryTops[first + 1] >= panel:GetVerticalScroll() and
        ui.entryTops[first + 3] <= panel:GetVerticalScroll() + panel:GetHeight(),
        "opened section hides first setting below inspector")
    World.FireScript(Section(OPENED), "OnClick")
    M.Theme.StopAllMenuAnimations()
    panel:SetHeight(height)
end
-- Opening: the rows are listed at once and show as the fold passes them; the count goes.
change = Into(OPENED)
refreshes = built.refresh
World.FireScript(change, "OnClick")
Accordion(section, "the opening section")
assert(Entry(gain) and not Shown(gain), "the section did not start from its folded place")
Frame(section, 0.5, "an opening section")
M.Theme.StopAllMenuAnimations()
assert(not section:GetScript("OnUpdate") and Shown(gain) and not Count(OPENED), "the opened section hides its rows or keeps its count")
assert(built.refresh == refreshes + 1, ("an opening section listed the entries %d times"):format(built.refresh - refreshes))
-- Another part picked while a section still moves (within its 150 ms): the fold ends with the part that is left. Both parts show
-- their own sections at rest, no row under a folded caret, and the caret's next click works.
local function AtRest(what)
    local closed
    for _, entry in ipairs(ui.entries) do
        if entry.heading then closed = entry.disclosure and not entry.expanded and entry.heading or nil
        else assert(not closed, ("%s lists %s under the folded section %s"):format(what, tostring(entry.setting.label), tostring(closed))) end
    end
end
World.FireScript(Into(SHARED), "OnClick")
assert(ui.sectionFold.heading == SHARED and ui:SelectPart("Portrait", true, nil, "all"))
AtRest("Portrait, picked while a section of Power folded,")
assert(not ui.sectionFold.heading and not section:GetScript("OnUpdate"), "a section of the part that was left still moves")
M.Theme.StopAllMenuAnimations()
AtRest("Portrait, after the fold it was picked in,")
-- Portrait, a long list, starts with the section folded: the click opens it.
local listed = #ui.entries
World.FireScript(Section(SHARED), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(#ui.entries > listed, "the caret of a section did nothing after a part was picked mid-fold")
AtRest("Portrait, its section opened,")
-- The same while a section folds: the part that was left lists it folded when it is picked again.
World.FireScript(Section(SHARED), "OnClick")
assert(ui.sectionFold.heading == SHARED and ui:SelectPart("Power", true, nil, "all"))
M.Theme.StopAllMenuAnimations()
AtRest("Power, picked while a section of Portrait folded,")
assert(ui:SelectPart("Portrait", true, nil, "all") and #ui.entries == listed, "Portrait, left while its section folded, lists it open")
assert(ui:SelectPart("Power", true, nil, "all"))
World.FireScript(Into(SHARED), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(ui.entries[At(SHARED)].expanded, "Power's section did not open again")
AtRest("Power, its section opened again,")
-- A reveal (a reason link, a "Set in" jump) and a search hit open the folded section that holds their row.
local whenFull = Setting("Power", "playerPowerHideWhenFull")
local hidden = assert(Holder(whenFull), "no section holds " .. whenFull.savedKey)
World.FireScript(Into(hidden), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(not Entry(whenFull) and ui:Reveal("player", "Power", whenFull) and Entry(whenFull), "a reveal did not open its section")
World.FireScript(Into(hidden), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(not Entry(whenFull), "the section did not fold again")
local found, why = M.EditorPilot.RevealResult(whenFull.page, { controlId = whenFull.control, settingKey = whenFull.savedKey })
assert(found, ("the search route to %s on %s failed: %s"):format(whenFull.control, whenFull.page, tostring(why)))
assert(Entry(whenFull) and ui.currentRows.openDetails[hidden], "a search hit did not open its section")
-- Shift-click folds every section when one is open, else opens every one: at once, with the clicked heading in place. The
-- inspector is short here, so the heading can keep its place in the shorter list too.
assert(ui:SelectPart("Power", true, nil, "all"))
local panel = ui.inspectorPanel
panel:SetSize(380, 150)
local function Place(name) return Section(name)._msuf2AtY - panel:GetVerticalScroll() end
local sections = {}
for _, entry in ipairs(ui.entries) do if entry.disclosure then sections[#sections + 1] = entry.heading end end
assert(#sections > 3, "Power has too few sections to fold them all")
local second, last = sections[2], sections[#sections]
ScrollTo(ui.entryTops[At(second) + 1] - 34)
local place = Place(second)
shiftDown = true
World.FireScript(Section(second), "OnClick")
shiftDown = false
assert(not ui.sectionFold.heading and not section:GetScript("OnUpdate"), "Shift-click folded the sections with the motion")
for _, entry in ipairs(ui.entries) do
    assert(not entry.disclosure or not entry.expanded, "Shift-click left a section open: " .. tostring(entry.heading))
end
AtRest("Power, its sections folded by Shift-click,")
assert(Near(Place(second), place) and Count(second) == held[second], "Shift-click moved its heading, or the heading names no count")
ScrollTo(math.max(0, ui.inspectorChild:GetHeight() - panel:GetHeight()))
place = Place(last)
shiftDown = true
World.FireScript(Section(last), "OnClick")
shiftDown = false
for _, entry in ipairs(ui.entries) do
    assert(not entry.disclosure or entry.expanded, "Shift-click left a section folded: " .. tostring(entry.heading))
end
assert(Near(Place(last), place) and not Count(last), "Shift-click on a folded list moved its heading, or kept its count")
panel:SetSize(380, 470)
-- A folded section stays folded on a page built again (a resize, an undo), and its rows are not built.
World.FireScript(Into(OPENED), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(M.RepaintPageAfterDataChange("uf_editor", "fold test", { rebuild = true }))
mw:RunTimers()
assert(M.cache.uf_editor.editorUI ~= ui, "the page was not built again")
ui = Sized(M.cache.uf_editor.editorUI)
assert(ui:SelectPart("Power", true, nil, "all"))
gain = Setting("Power", "enablePowerGradient")
assert(not Entry(gain) and ui.currentRows.widgets[gain.key] == nil, "a rebuilt page lists or builds a row of a folded section")
Into(OPENED)
assert(Count(OPENED) == held[OPENED] and ui.currentRows.widgets[gain.key] == nil, "a rebuilt page opened the folded section")
-- A section of one row folds just like a multi-row section (caret, tooltip, click to fold/open). A governed row sits one step in
-- under its switch.
assert(ui:SelectPart("Health", true, nil, "all"))
local single
for _, entry in ipairs(ui.entries) do
    if entry.section and entry.count == 1 then single = entry end
end
single = assert(single, "Player > Health has no one-row section")
local lone = Into(single.heading)
assert(lone.section and single.disclosure and lone.folds and lone.arrow and lone.arrow:IsShown() and lone:IsMouseEnabled()
    and not Count(single.heading) and PointX(lone.arrow, "LEFT") == PointX(group.arrow, "LEFT")
    and PointX(lone.title, "LEFT") == PointX(group.title, "LEFT") and Near(lone:GetHeight(), group:GetHeight()),
    "a one-row section does not have folding section anatomy")
World.FireScript(lone, "OnClick")
M.Theme.StopAllMenuAnimations()
assert(not ui.entries[At(single.heading)].expanded and Count(single.heading) == 1, "a one-row section did not fold on click")
World.FireScript(Into(single.heading), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(ui.entries[At(single.heading)].expanded and not Count(single.heading), "a one-row section did not reopen on click")
state[ui.ctx.key .. "/Health"] = nil
local head, row = Setting("Health", "enableGradient"), Setting("Health", "gradientStrength")
Into(Holder(head))
local headFrame, rowFrame = ui.currentRows.widgets[head.key], ui.currentRows.widgets[row.key]
assert(Entry(head).block == "head" and Entry(row).block == "row" and headFrame and rowFrame
    and rowFrame._msuf2AtX - headFrame._msuf2AtX == 8, "a governed row does not sit one step in under its switch")
-- Basics keeps its headings as plain labels (no caret, no count, their old slot); the full list shows the same headings as
-- sections. A heading's color button sits level with the heading in both.
local function Level(frame, name)
    local link = ui.headingActions and ui.headingActions[name]
    return not link or Near(-select(5, link:GetPoint(1)) + link:GetHeight() / 2, frame._msuf2AtY + frame:GetHeight() / 2)
end
assert(ui:SelectPart("Opacity", true, nil, "basics") and ui.inspectorMode == "basics")
local label = assert(ui.currentRows.headers["Health bar"], "Opacity has no Health bar heading in Basics")
assert(label:IsShown() and not label.folds and not label.section and label:GetHeight() == 16 and PointX(label.title, "LEFT") == 2
    and not label.count and Level(label, "Health bar"), "a heading of Basics took the anatomy of a section")
assert(ui:SelectPart("Opacity", true, nil, "all"))
local bar = Section("Health bar")
assert(bar.folds and Near(bar:GetHeight(), group:GetHeight()) and Level(bar, "Health bar"), "Opacity's full list shows no section")

-- Party > Scaling, the list the owner named: 35 rows in one run before; now the lead rows, the raid size switch and one closed
-- section per raid size.
ui = Sized(assert(M.GroupEditor.Open("party")))
assert(ui:SelectPart("Scaling", true, nil, "all"))
local rows, sizes = 0, 0
for _, entry in ipairs(ui.entries) do
    if entry.setting then rows = rows + 1
    elseif entry.heading:find("players", 1, true) then
        sizes = sizes + 1
        assert(entry.disclosure and not entry.expanded, "a raid size section does not start closed: " .. entry.heading)
    end
end
assert(sizes == 4 and rows <= 8, ("Scaling lists %d rows and %d raid size sections at first sight"):format(rows, sizes))
World.OpenSections(ui)
local all = 0
for _, entry in ipairs(ui.entries) do if entry.setting then all = all + 1 end end
assert(all > 25, "the opened Scaling list lost rows: " .. all)
-- Every full list of every scope, as it first opens: each heading is a section, which folds whenever it holds at least one row and
-- names that count, and starts as the default says while nothing of it is set; no row is listed under a folded section (a row
-- without a section of its own is listed above the sections); and a setting of the detached power bar is listed under the switch
-- that detaches it.
local swept, folding, singles, longs, shorts = 0, 0, 0, 0, 0
local function Sections(where, part)
    AtRest(where)
    if Unset(part.key) then
        local long = Long(ui, part)
        Default(where, long)
        if long then longs = longs + 1 else shorts = shorts + 1 end
    end
    local counts, detach = Held(), nil
    for _, entry in ipairs(ui.entries) do
        if entry.heading then
            assert(entry.section and entry.disclosure == (entry.count >= 1) and entry.count == counts[entry.heading],
                ("%s: the section %s holds %d rows and names %s"):format(where, entry.heading, counts[entry.heading], tostring(entry.count)))
            if entry.count > 1 then folding = folding + 1 else singles = singles + 1 end
        end
        local key = entry.setting and entry.setting.savedKey
        local name = key and key:match("([^.]+)$")
        if name == "powerBarDetached" then detach = true
        elseif name and name:find("^detachedPower") then
            assert(detach, ("%s lists %s above the switch that detaches the bar"):format(where, tostring(entry.setting.label)))
        end
    end
end
-- Every folding section takes the mouse and says what a click and a Shift-click do.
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
local function Sweep(editor, name)
    ui = Sized(assert(editor, "no " .. name .. " editor"))
    for _, scope in ipairs(ui.mod.spec.scopes) do
        if ui:SetScope(scope) or ui.scope == scope then
            for _, part in ipairs(ui.parts) do
                if not part.utility and ui:SelectPart(part.key, true, nil, "all") then
                    Sections(name .. " " .. scope .. " > " .. part.key, part)
                    Tips(name .. " " .. scope .. " > " .. part.key, name)
                    swept = swept + 1
                end
            end
        end
    end
end
Sweep(M.EditorPilot.Open("all frames"), "defaults")
Sweep(M.EditorPilot.Open("player"), "unit")
Sweep(M.GroupEditor.Open("party"), "group")
assert(swept > 100 and folding > 100 and singles > 0 and longs > 20 and shorts > 20, ("the sweep saw %d full lists, %d sections that "
    .. "fold, %d of one row, and %d long and %d short lists as they start"):format(swept, folding, singles, longs, shorts))
assert(tips.defaults and tips.unit and tips.group, "an editor shows no section with its tooltip")
-- The detached power bar's text layer is listed in its text section, with the other settings of that text.
ui = Sized(assert(M.EditorPilot.Open("player")))
assert(ui:SelectPart("Power", true, nil, "all"))
World.OpenSections(ui)
local under, layer
for _, entry in ipairs(ui.entries) do
    if entry.heading then under = entry.heading
    elseif entry.setting.savedKey:match("([^.]+)$") == "powerTextLayer" then layer = under end
end
assert(layer == "Detached bar text", "the detached bar's text layer is listed under " .. tostring(layer))
print(("menu_editor_fold_motion_smoke %s: groups and sections fold along the accordion curve at no layout per frame; %d full lists "
    .. "show their headings as folding sections (%d multi-row, %d one-row) and no row under a folded one; %d long lists start on "
    .. "their lead, %d short ones open"):format(client, swept, folding, singles, longs, shorts))
