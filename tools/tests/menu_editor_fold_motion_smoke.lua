-- menu_editor_fold_motion_smoke.lua <repoRoot> <client>
--
-- Headings of the editor that fold (owner 2026-12-06): a group of the parts list and a section of the inspector's full list
-- carry a caret, open and close with the menu's accordion motion (W.PlayLayoutMotion: 150 ms, the native ease-out; "Reduce
-- menu motion" snaps it) and leave no OnUpdate behind. A fold lays the list out once: a motion frame lays nothing out and leaves
-- no garbage. Only a long full list folds (owner 2026-12-07): a part of more than 20 available rows (counted before its palette
-- and the preview's geometry rows take theirs; placement and size handles are never rows) starts with its sections closed, lists
-- and builds no row of a closed section, opens the section a reveal points into, and keeps what was opened when the page is built
-- again; a shorter one shows every row under plain headings, and a color or a geometry row that comes or goes moves neither. A
-- part picked while a section still moves ends that fold, and no full list of any part shows a row under a closed section. A
-- group that has opened leaves nothing shown past the view.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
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
ui.listScroll:SetHeight(460)
Panels.List.Layout(ui.elementPanel)

-- The inspector: the full list of a long part starts with its sections closed and builds none of their rows. Power and Portrait
-- list over 20 rows on every client; OPENED is a section of Power, SHARED the name of a section in both.
local OPENED, SHARED = "Gradient and gloss", "Appearance"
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
assert(ui:SelectPart("Power", true, nil, "all"))
local gain = Setting("Power", "enablePowerGradient")
local change = Section(OPENED)
assert(change.folds and change.arrow:IsShown(), "a section of the full list has no caret")
assert(not Entry(gain) and ui.currentRows.widgets[gain.key] == nil, "a closed section lists or builds its rows")
for _, entry in ipairs(ui.entries) do
    assert(not entry.heading or entry.disclosure and not entry.expanded, "a section of the full list starts open: " .. tostring(entry.heading))
end
local refreshes = built.refresh
World.FireScript(change, "OnClick")
local section = assert(ui.sectionFold, "a click on a section heading started no fold").driver
Accordion(section, "the section")
assert(Entry(gain) and not Shown(gain), "the section did not start from its closed place")
Frame(section, 0.5, "an opening section")
M.Theme.StopAllMenuAnimations()
assert(not section:GetScript("OnUpdate") and Shown(gain), "the settled section does not show its rows")
assert(built.refresh == refreshes + 1, ("an opening section listed the entries %d times"):format(built.refresh - refreshes))
-- A part picked again lists the entries it kept (R6): they show the section as the player left it.
local function Repick() return ui:SelectPart("Portrait", true, nil, "all") and ui:SelectPart("Power", true, nil, "all") end
assert(Repick() and Entry(gain), "a part picked again closed the section the player opened")
refreshes = built.refresh
World.FireScript(Section(OPENED), "OnClick")
Accordion(section, "the closing section")
assert(Entry(gain) and Shown(gain), "a closing section dropped its rows at once")
Frame(section, 0.5, "a closing section")
Tick(section, 0.01)
assert(Entry(gain) and not Shown(gain), "the fold did not pass the rows of the closing section")
M.Theme.StopAllMenuAnimations()
assert(not section:GetScript("OnUpdate") and not Entry(gain), "the closed section still lists its rows")
assert(built.refresh == refreshes + 1, ("a closing section listed the entries %d times"):format(built.refresh - refreshes))
assert(Repick() and not Entry(gain), "a part picked again lists the rows of the section the player closed")
-- Another part picked while a section still moves (within its 150 ms): the fold ends with the part that is left. Both parts show
-- their own sections at rest, no row under a closed caret, and the caret's next click works.
local function AtRest(what)
    local closed
    for _, entry in ipairs(ui.entries) do
        if entry.heading then closed = entry.disclosure and not entry.expanded and entry.heading or nil
        else assert(not closed, ("%s lists %s under the closed section %s"):format(what, tostring(entry.setting.label), tostring(closed))) end
    end
end
World.FireScript(Section(SHARED), "OnClick")
assert(ui.sectionFold.heading == SHARED and ui:SelectPart("Portrait", true, nil, "all"))
AtRest("Portrait, picked while a section of Power opened,")
assert(not ui.sectionFold.heading and not section:GetScript("OnUpdate"), "a section of the part that was left still moves")
M.Theme.StopAllMenuAnimations()
AtRest("Portrait, after the fold it was picked in,")
local listed = #ui.entries
World.FireScript(Section(SHARED), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(#ui.entries > listed, "the caret of a section did nothing after a part was picked mid-fold")
AtRest("Portrait, its section opened,")
-- The same while a section closes: the part that was left lists it closed when it is picked again.
World.FireScript(Section(SHARED), "OnClick")
assert(ui.sectionFold.heading == SHARED and ui:SelectPart("Power", true, nil, "all"))
M.Theme.StopAllMenuAnimations()
AtRest("Power, picked while a section of Portrait closed,")
assert(ui:SelectPart("Portrait", true, nil, "all"))
AtRest("Portrait, left while its section closed,")
assert(ui:SelectPart("Power", true, nil, "all"))
World.FireScript(Section(SHARED), "OnClick")
M.Theme.StopAllMenuAnimations()
AtRest("Power, its section closed again,")
-- A reveal (a search hit, a reason link) opens the section that holds its row.
local whenFull = Setting("Power", "playerPowerHideWhenFull")
assert(not Entry(whenFull) and ui:Reveal("player", "Power", whenFull) and Entry(whenFull), "a reveal did not open its section")
-- What was opened stays open when the page is built again (a resize, an undo).
World.FireScript(Section(OPENED), "OnClick")
M.Theme.StopAllMenuAnimations()
assert(M.RepaintPageAfterDataChange("uf_editor", "fold test", { rebuild = true }))
mw:RunTimers()
assert(M.cache.uf_editor.editorUI ~= ui, "the page was not built again")
ui = Sized(M.cache.uf_editor.editorUI)
assert(ui:SelectPart("Power", true, nil, "all") and Entry(Setting("Power", "enablePowerGradient")), "a rebuilt page closed an open section")
assert(not Entry(Setting("Power", "detachedPowerBarTextOnBar")), "a rebuilt page opened a closed section")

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
-- No full list shows a row under the heading of a closed section (a row without a section of its own is listed above the
-- sections): every part of every scope, as it first opens. Only a long list is split into sections that fold: a part of more
-- than 20 available rows (its twins, test switches and placement or size handles not counted), the rows it has before its palette
-- and the preview's geometry rows take theirs; one of up to 20 shows them all under plain headings. Neither moves when a color or
-- a geometry row comes or goes: every part is asked again with its palette colors and its geometry rows listed as rows. And a
-- setting of the detached power bar is listed under the switch that detaches it.
local swept, long, short, held, moved = 0, 0, 0, 0, 0
local function Available(part)
    local presence, IsAvailable, count = part.presence, ui.mod.adapter.IsAvailable, 0
    for _, s in ipairs(part.settings) do
        local twin = s.editorTwin or presence and s.savedKey == presence.savedKey and s.control:match("%.enable_now$")
        if (s ~= presence or part.sidebarParent) and not s.ephemeral and not twin and not (s.previewPlacement or s.previewSize)
            and (not IsAvailable or IsAvailable(s, ui.scope)) then
            count = count + 1
        end
    end
    return count
end
local function Folds(where, part)
    local folds, plain, count = 0, 0, Available(part)
    for _, entry in ipairs(ui.entries) do
        if entry.heading then
            if entry.disclosure then folds = folds + 1 else plain = plain + 1 end
        end
    end
    if count > 20 then
        assert(plain == 0, ("%s: a part of %d rows has %d headings that do not fold"):format(where, count, plain))
    else
        assert(folds == 0, ("%s: a part of %d rows folds"):format(where, count))
    end
    return count > 20
end
local function Rows()
    local rows, tests = 0, 0
    World.OpenSections(ui)
    for _, entry in ipairs(ui.entries) do
        if entry.setting then
            rows = rows + 1
            if entry.setting.ephemeral then tests = tests + 1 end
        end
    end
    return rows - tests
end
local function Split(where, part)
    local folded = Folds(where, part)
    local detach
    local rows = Rows()
    for _, entry in ipairs(ui.entries) do
        local key = entry.setting and entry.setting.savedKey
        local name = key and key:match("([^.]+)$")
        if name == "powerBarDetached" then detach = true
        elseif name and name:find("^detachedPower") then
            assert(detach, ("%s lists %s above the switch that detaches the bar"):format(where, tostring(entry.setting.label)))
        end
    end
    if folded then long = long + 1 else short = short + 1 end
    if folded and rows <= 20 then held = held + 1 end
    local palette, adapter = M.EditorRows.InPalette, ui.mod.adapter
    local handles = adapter.PreviewField
    M.EditorRows.InPalette, adapter.PreviewField = function() return {} end, function() end
    ui:RefreshSelection()
    assert(Folds(where .. ", every color and geometry row listed,", part) == folded, where .. ": the rows that came back moved the fold")
    if Rows() ~= rows then moved = moved + 1 end
    M.EditorRows.InPalette, adapter.PreviewField = palette, handles
    ui:RefreshSelection()
end
local function Sweep(editor, name)
    ui = Sized(assert(editor, "no " .. name .. " editor"))
    for _, scope in ipairs(ui.mod.spec.scopes) do
        if ui:SetScope(scope) or ui.scope == scope then
            for _, part in ipairs(ui.parts) do
                if not part.utility and ui:SelectPart(part.key, true, nil, "all") then
                    AtRest(name .. " " .. scope .. " > " .. part.key)
                    Split(name .. " " .. scope .. " > " .. part.key, part)
                    swept = swept + 1
                end
            end
        end
    end
end
Sweep(M.EditorPilot.Open("all frames"), "defaults")
Sweep(M.EditorPilot.Open("player"), "unit")
Sweep(M.GroupEditor.Open("party"), "group")
assert(swept > 100 and long > 20 and short > 20, ("the sweep saw %d full lists, %d long and %d short"):format(swept, long, short))
-- A palette and the preview handles take rows from a part without moving the line: some long part lists 20 rows or fewer, and the
-- rows that came back were rows of some parts (a color of the palette, a geometry row).
assert(held > 0 and moved > 0, ("the sweep met %d long parts held by a palette or handles and %d that got rows back"):format(held, moved))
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
    .. "show no row under a closed section, the %d of over 20 available rows fold (%d of them list 20 or fewer) and the %d shorter "
    .. "ones do not"):format(client, swept, long, held, short))
