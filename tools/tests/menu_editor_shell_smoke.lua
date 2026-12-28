local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client or "Mainline", { tocMetadata = true, clientScriptBindings = true })
local M, env = mw.M, mw.env
local Shell = assert(M.EditorShell, "editor shell absent from the real Options graph")
local all, target = {}, {}
local selected, scoped, builds, hidden, writes = nil, nil, 0, 0, 0
for i = 1, 200 do
    all[i] = { key = "all" .. i, label = "General " .. i, group = "General", basics = i <= 8 }
    target[i] = { key = "target" .. i, label = "Target " .. i, group = "Health", basics = i <= 8 }
end
local allParts = { { key = "whole", label = "Whole frame", settings = all } }
local targetParts = {
    { key = "whole", label = "Whole frame", settings = {} },
    { key = "health", label = "Health", settings = target },
}
targetParts[2].presence = target[1]
target[1].control = "contract.health.enabled"
-- The part's palette asks the specs for each color row when the rows are listed, and a spec is found by the control id every
-- setting of the editors carries. This one has no spec, so no palette sets it and it keeps its row.
target[199].color, target[199].control = true, "contract.health.color"
target[200].layer = true
target[178].label = "Absorb shield"
target[179].geometry = "x"
local contextAvailable, nativeField, focused = true, true, nil
local refreshes = 0
-- Runs once inside the next row build: the inspector refresh a resize can start while rows are painted.
local midPaint
local before = mw:Frames()
Shell.Register("contract", { scopes = { "all", "target" }, global = "whole" }, {
    Parts = function(scope) return scope == "all" and allParts or targetParts end,
    DefaultPart = function(scope) return scope == "target" and "health" or "whole" end,
    PartGroup = function() return "Bars" end,
    ScopeTabs = function() return { { value = "all", text = "All" }, { value = "target", text = "Target" } } end,
    BindPresence = function(ui, _, button)
        button._msuf2ControlSchema = target[1].control
        ui.unitEditorWidgets = { [target[1].key] = button, [target[1].control] = button }
    end,
    Select = function(_, part) selected = part.key end,
    OnScope = function(s) scoped = s end,
    OnHide = function() hidden = hidden + 1 end,
    IsAvailable = function(setting) return setting ~= target[178] or contextAvailable end,
    PreviewField = function(_, _, setting) return setting == target[179] and nativeField end,
    FocusSetting = function(_, _, setting)
        if setting == target[179] and nativeField then focused = setting return true end
    end,
    Presence = function(part) if part.key == "health" then return false end end,
    SetPresence = function() writes = writes + 1 end,
    BuildRow = function(parent, setting)
        if midPaint then midPaint() end
        builds = builds + 1
        local row = env.CreateFrame("Frame", nil, parent)
        row:SetSize(250, 44)
        row.setting = setting
        function row:RefreshEditorRow() refreshes = refreshes + 1 end
        return row
    end,
})
assert(before == mw:Frames(), "registration must be cold")
local ctx = { key = "filter-contract", wrapper = env.CreateFrame("Frame", nil, env.UIParent), refreshers = {} }
local ui = Shell.Attach(ctx, { module = "contract", scope = "all", preview = function(_, parent)
    return { frame = env.CreateFrame("Frame", nil, parent) }
end })
-- The shell builds its own body inside the page section; the test sizes it like the real window does.
local body = ui.body
body:SetSize(1220, 530)
ui.listScroll:SetSize(178, 260)
ui.inspectorPanel:SetSize(350, 240)
ui:Layout()
assert(ui.scope == "all" and selected == "whole")
do
    local saved = M.GetPersistentMenuStateTable("editorView")
    local state = M.EnsurePersistentMenuState()
    assert(saved.order == "right", "a fresh editor must start with Parts, Settings, Live preview")
    local function Reload(view)
        state.editorView, M._persistentMenuStateLoaded = view, false
        return M.EnsurePersistentMenuState().editorView
    end
    assert(Reload(nil).order == "right", "a returning character without an editor preference got a different default")
    local partial = Reload({ mode = "all", dockBelow = true })
    assert(partial.order == "right" and partial.mode == "all" and partial.dockBelow)
    assert(Reload(saved) == saved)
    local initial, previous = saved.order, saved.beforePreview
    local choices, choose, checked
    local dropdown = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, items, current, callback) choices, choose, checked = items, callback, current end
    assert(ui.layoutButton, "missing editor layout selector")
    ui.layoutButton:GetScript("OnClick")(ui.layoutButton)
    M.Widgets.OpenDropdown = dropdown
    local labels = { list = M.Tr("Parts"), inspector = M.Tr("Settings"), preview = M.Tr("Live preview") }
    local layouts = {
        { "right", "list", "inspector", "preview" }, { "center", "list", "preview", "inspector" },
        { "first", "inspector", "list", "preview" }, { "settingsPreviewParts", "inspector", "preview", "list" },
        { "previewPartsSettings", "preview", "list", "inspector" }, { "previewSettingsParts", "preview", "inspector", "list" },
    }
    assert(#choices == 6 and checked == "right")
    for index, option in ipairs(choices) do
        local order, left, middle, right = unpack(layouts[index])
        assert(option.value == order and option.text == table.concat({ labels[left], labels[middle], labels[right] }, "  ›  "))
        choose(option.value)
        assert(saved.order == order and Reload(saved).order == order)
        for _, width in ipairs({ 770, 910, 1220, 1500 }) do
            local c = Shell.Columns(width, true)
            assert(c[left .. "X"] == 0 and c[middle .. "X"] == c[left] + c.gap)
            assert(c[right .. "X"] == c[middle .. "X"] + c[middle] + c.gap and c[right .. "X"] + c[right] == width)
            assert(Shell.PreviewFirst() == (c.previewX < c.inspectorX))
            local small, plain = Shell.Columns(612, true), Shell.Columns(width, false)
            assert(small.stacked and small.previewX == small.inspectorX)
            assert((small.listX < small.inspectorX) == (c.listX < c.inspectorX))
            assert((plain.listX < plain.inspectorX) == (c.listX < c.inspectorX))
        end
        local external = Shell.Columns(1220, true, nil, nil, true)
        assert(external.order == ({ "right", "center", "first", "first", "center", "center" })[index])
    end
    saved.order, saved.beforePreview = initial, previous
    ui:Layout()
end
assert(ui.pinned.hit.part.key == "whole" and ui.pinned:IsShown() and ui.pinned:GetParent() == ui.elementPanel)
-- Owner order G18: the parts list has no manual collapse; it stands beside the preview at every width.
assert(not ui.partsToggle and not M.EditorShellPanels.List.SetCollapsed and ui.partsTitle:IsShown()
    and ui.elementPanel:GetWidth() == ui.columns.list, "the parts list must have no collapse control")
local keyboardFocus = false
ui.search.SetFocus = function() keyboardFocus = true end
env.IsControlKeyDown = function() return true end
World.FireScript(ui.elementPanel, "OnKeyDown", "F")
assert(keyboardFocus and ui.search:IsShown() and ui.pinned:IsShown(), "Ctrl+F did not focus editor search")
local globalSearch = M.nav.searchBox
ui.search:SetText("zqvxyj")
World.FireScript(ui.search, "OnTextChanged", true)
assert(#ui.matches == 0 and ui.searchEverywhere:IsShown())
World.FireScript(ui.search, "OnEnterPressed")
World.FireScript(ui.search, "OnTextChanged", false)
assert(globalSearch:GetText() == "zqvxyj" and ui.search:GetText() == "" and not ui.searchEverywhere:IsShown(),
    "a local miss did not transfer to global search")
globalSearch:SetText("")
globalSearch:ClearFocus()
env.IsControlKeyDown = function() return false end
assert(builds > 0 and builds <= 8, "Basics eagerly created extra settings")
local initial = builds
ui:Layout()
assert(initial == builds, "repaint recreated the visible rows")
assert(ui:SetScope("target") and scoped == "target" and selected == "health")
-- R3 U10: a group of one part is that part's plain row, with no header and no count.
assert(ui.pinned.hit.part.key == "whole" and ui.listEntries[2].part.key == "health" and not ui.listEntries[2].heading)
assert(ui:SelectPart("health") and selected == "health")
assert(not ui:SetScope("bad") and not ui:SelectPart("bad"))
ui.search:SetText("Target 20")
World.FireScript(ui.search, "OnTextChanged", true)
assert(#ui.matches == 3 and ui.matches[1].setting.key == "target20")
assert(not ui.pinned:IsShown(), "search results were hidden by the pinned part")
World.FireScript(ui.search, "OnArrowPressed", "DOWN")
local chosen = ui.matches[2].setting
World.FireScript(ui.search, "OnEnterPressed")
assert(ui.inspectedSetting == chosen, "keyboard did not open the chosen search result")
World.FireScript(ui.listRows[1], "OnClick")
assert(ui.inspectorMode == "all" and ui.inspectedKey == "health")
assert(builds < 60, "search constructed every native setting")
assert(ui:Reveal("target", "health", "target198"))
local distant = assert(ui.currentRows.widgets.target198, "distant search result did not build inline")
assert(distant:IsShown() and ui.currentRows.visible[distant] and ui.inspectorPanel:GetVerticalScroll() > 0,
    "distant search result was not in the viewport")
ui.search:SetText("Absobr")
World.FireScript(ui.search, "OnTextChanged", true)
local found
for _, hit in ipairs(ui.matches) do if hit.setting == target[178] then found = true end end
assert(found, "local search lost the sidebar spelling matcher")
contextAvailable = false
ui:RefreshSelection()
for _, hit in ipairs(ui.matches) do assert(hit.setting ~= target[178], "inapplicable aura lane was still searchable") end
assert(not ui:Reveal("target", "health", target[178]))
contextAvailable = true
assert(ui:Reveal("target", "health", target[179]) and focused == target[179])
assert(not ui.currentRows.widgets.target179, "preview geometry had a second editable row")
nativeField = false
ui:RefreshSelection()
assert(ui:Reveal("target", "health", target[179]) and ui.currentRows.widgets.target179:IsShown(),
    "geometry with no available native handle lost its editor")
assert(ui:Reveal("target", "health", "target199") and ui.inspectorMode == "all")
assert(ui.headerPalette and ui.currentRows.widgets.target199:IsShown() and not ui.inPalette[target[199]],
    "a color no spec answers for lost its row to the part's palette")
assert(ui:Reveal("target", "health", "target200") and ui.inspectorMode == "layer")
assert(#ui.layerButton._msuf2LayerSquares == 2, "native layer symbol missing")
World.FireScript(ui.layerButton, "OnClick", "LeftButton")
assert(M.LayerOverview.popup:IsShown() and M.LayerOverview.popup._anchor == ui.layerButton,
    "layer chip did not open the native layer overview")
World.FireScript(ui.layerButton, "OnClick", "LeftButton")
assert(not M.LayerOverview.popup:IsShown(), "clicking the same layer chip did not close the overview")
ui.search:SetText("")
World.FireScript(ui.search, "OnTextChanged", true)
World.FireScript(ui.onFilter, "OnClick")
local visibleParts = 0
for _, hit in ipairs(ui.listEntries) do
    if not hit.heading then
        assert(hit.part.key == "whole")
        visibleParts = visibleParts + 1
    end
end
assert(visibleParts == 1 and writes == 0)
assert(ui:Reveal("target", "health", target[1]))
local check = assert(ui.unitEditorWidgets.target1)
assert(check:IsVisible() and check:GetParent().hit.part == targetParts[2] and ui.onOnly == false)
assert(not ui.currentRows.widgets.target1, "list presence was duplicated in the inspector")
-- A refresh to another width while rows are painted swaps them out: none of them stays shown over the new ones.
do
    local wide, outer = ui.columns.inspector, nil
    ui.columns.inspector = 400
    midPaint = function()
        midPaint, outer = nil, ui.currentRows
        ui.columns.inspector = 360
        ui:Paint()
    end
    ui:Paint()
    assert(outer and ui.currentRows ~= outer and next(ui.currentRows.visible), "the refresh inside a paint left no rows")
    for _, row in pairs(outer.widgets) do assert(not (row and row:IsShown()), "a row swapped out during its paint stayed shown") end
    ui.columns.inspector = wide
    ui:Paint()
end
-- The range read for an interim height (PreScroll's estimate) does not outlive the paint: the engine sends no range report when
-- the paint ends on the height it knew, and the column then hid its bar and would not take the wheel.
do
    local scroll, child = ui.inspectorPanel, ui.inspectorChild
    local full = child:GetHeight()
    assert(full > scroll:GetHeight() + 1, "the target rows must overflow the inspector for this check")
    child:SetHeight(1)
    scroll:_msuf2RefreshScrollBar()
    child:SetHeight(full)
    World.FireScript(scroll, "OnVerticalScroll", scroll:GetVerticalScroll())
    assert(scroll._msuf2MaxScroll == math.max(0, child:GetHeight() - scroll:GetHeight()) and scroll._msuf2ScrollBar:IsShown(),
        "a paint kept the scroll range of an interim height")
    local bar = scroll._msuf2ScrollBar
    local edge = bar._msuf2TrackEdge
    local set, writes, alpha = edge.SetColorTexture, 0
    edge.SetColorTexture = function(self, r, g, b, a)
        writes, alpha = writes + 1, a
        return set(self, r, g, b, a)
    end
    World.FireScript(bar, "OnEnter")
    assert(alpha == 0.62, "scroll hover did not paint the edge")
    World.FireScript(bar, "OnLeave")
    assert(alpha == 0.38, "scroll leave did not restore the edge")
    scroll:_msuf2RefreshScrollBar()
    writes = 0
    collectgarbage("stop")
    local before = collectgarbage("count")
    for i = 1, 100 do scroll:_msuf2RefreshScrollBar() end
    local growth = collectgarbage("count") - before
    collectgarbage("restart")
    edge.SetColorTexture = set
    assert(writes == 0 and growth < 3, ("unchanged scroll bar repainted %d edges and allocated %.1f KiB"):format(writes, growth))
    scroll:SetVerticalScroll(scroll._msuf2MaxScroll + 1)
    assert(scroll:GetVerticalScroll() == scroll._msuf2MaxScroll, "scroll passed the last row")
    child:SetHeight(1)
    scroll:_msuf2RefreshScrollBar()
    assert(scroll:GetVerticalScroll() == 0 and bar._msuf2Thumb._msuf2LastY == 0 and not bar:IsShown(), "shrunken range kept its offset")
    child:SetHeight(full)
    scroll:_msuf2RefreshScrollBar()
end
ui.search:SetText("Target 20")
World.FireScript(ui.search, "OnTextChanged", true)
assert(not check._msuf2ControlSchema and not ui.unitEditorWidgets.target1, "recycled list button kept its old command")
ui:Reveal("target", "health")
for _ = 1, 2 do
    local prevBuilds = builds
    for offset = 0, 9800, 120 do
        ui.inspectorPanel:SetVerticalScroll(offset)
        World.FireScript(ui.inspectorPanel, "OnVerticalScroll", offset)
    end
    if _ == 2 then assert(builds == prevBuilds, "repeated scrolling allocated more native rows") end
end
assert(builds < 220 and #ui.listRows <= 12, "native rows or search buttons multiplied")
ui.inspectorPanel:SetVerticalScroll(0)
ui:RefreshSelection()
assert(refreshes > 0, "native rows were not refreshed after an external write")
-- A second external write refreshes the rows on screen in place (the spec rows own their values); none is rebuilt.
local previous, refreshed = builds, refreshes
ui:RefreshSelection()
assert(builds == previous, "an external write rebuilt rows instead of refreshing them")
assert(refreshes > refreshed and refreshes <= refreshed + 12, "an external write must refresh only the visible rows")
-- The multi-switch Resource Bar has no separate parent toggle.
local resource = { key = "resource", label = "Resource Bar", settings = {}, switches = {}, unitSection = true }
local portrait = { key = "portrait", label = "Portrait", settings = {} }
local first = { key = "first", label = "Independent mana switch" }
local second = { key = "second", label = "Independent casting switch" }
resource.settings, resource.switches = { first, second }, { first, second }
targetParts[3], targetParts[4] = resource, portrait
local adapter = ui.mod.adapter
local originalPresence = adapter.Presence
local active = { [first] = false, [second] = false }
adapter.Presence = function(part, scope, setting)
    if part == resource then return active[setting] end
    if part == portrait then return false end
    return originalPresence(part, scope, setting)
end
adapter.SetPresence = function(_, _, on, setting) active[setting] = on end
-- R3 U10: a group of one part is a plain row, so the heading mechanics need two parts under one heading.
adapter.PartGroup = function(part)
    if part == resource or part == portrait then return "Resource Bar" end
    return "Bars"
end
local function Listed(key)
    for _, hit in ipairs(ui.listEntries) do
        if hit.heading == key or hit.setting == key or hit.part and hit.part.key == key then return hit end
    end
end
local function TypeQuery(text)
    ui.search:SetText(text)
    World.FireScript(ui.search, "OnTextChanged", true)
end
TypeQuery("")
assert(ui:SetScope("all") and ui:SetScope("target"))
assert(ui:SelectPart("portrait"))
World.FireScript(ui.onFilter, "OnClick")
assert(not Listed("Resource Bar") and not Listed("Portrait") and not Listed("Bars"), "ON kept an empty section")
assert(ui.inspectedKey == "whole", "ON kept an off part in the inspector")
TypeQuery("Resource Bar")
assert(#ui.matches == 0, "search exposed a section with all switches off")
TypeQuery("")
World.FireScript(ui.allFilter, "OnClick")
-- The heading now counts both parts under it: the two Resource Bar switches and Portrait.
assert(Listed("Resource Bar").known == 3 and Listed(first) and Listed(second), "All did not restore the off switches")
-- A label wider than its row wraps: the row takes the text's height and the rows below move down.
local function Index(key)
    for index, hit in ipairs(ui.listEntries) do if hit.setting == key then return index end end
end
local measure, oneLine = ui.rowMeasure, ui.listY[Index(second)] - ui.listY[Index(first)]
measure.GetStringHeight = function(self) return self:GetText() == M.Tr(first.label) and 28 or 12 end
measure.heights, ui.matchesDirty = nil, true
ui:Layout()
local wrapped
for _, row in ipairs(ui.listRows) do if row:IsShown() and row.hit.setting == first then wrapped = row end end
assert(oneLine == 24 and ui.listY[Index(second)] - ui.listY[Index(first)] == 36 and wrapped:GetHeight() == 36
    and wrapped._msuf2Label.wordWrap == true, "a long list label did not wrap into a taller row")
assert(wrapped._msuf2Label:GetWidth() == ui.listWidth - 52, "a switch row's label is not as wide as the width its height was measured at")
assert(ui.listChild:GetHeight() == ui.listY[#ui.listEntries + 1], "the list's scroll height ignores wrapped rows")
local wide = ui.listWidth
measure.GetStringHeight = function(self) return self:GetWidth() < wide - 60 and 28 or 12 end
measure.heights, ui.matchesDirty = nil, true
ui:Layout()
assert(wrapped:GetHeight() == 24, "a one-line label kept the wrapped height")
-- The row offsets are kept for one width: a narrower list measures its labels again.
ui.elementPanel:SetWidth(ui.elementPanel:GetWidth() - 20)
M.EditorShellPanels.List.Layout(ui.elementPanel)
assert(wrapped:GetHeight() == 36, "a narrower list kept the row heights of the wider one")
measure.GetStringHeight = nil
ui:Layout()
assert(wrapped:GetHeight() == 24, "the list did not measure again at its own width")
active[first] = true
World.FireScript(ui.onFilter, "OnClick")
assert(Listed("Resource Bar").known == 3 and Listed("Resource Bar").enabled == 1 and Listed(first) and not Listed(second),
    "ON did not show only the active child")
for _, header in ipairs(ui.listHeaders) do
    if header:IsShown() and header.heading == "Resource Bar" then World.FireScript(header, "OnClick") break end
end
-- The group shuts with the menu's fold motion: its rows leave the list once it is closed.
M.Theme.StopAllMenuAnimations()
assert(Listed("Resource Bar").enabled == 1 and not Listed(first), "folding changed the active count")
TypeQuery("Independent")
assert(#ui.matches == 1 and ui.matches[1].switch == first, "search exposed an off child switch")
TypeQuery("")
assert(ui:SelectPart("resource"))
local child
for _, row in ipairs(ui.listRows) do
    if row:IsVisible() and row.hit.switch == first then child = row.presence break end
end
assert(child and child:IsVisible(), "active child has no inline switch")
World.FireScript(child, "OnClick", "LeftButton")
assert(active[first] == false and ui.onOnly and not Listed("Resource Bar") and ui.inspectedKey == "whole",
    "switching off the last child kept a stale section or inspector")
assert(ui:Reveal("target", "resource", second) and not ui.onOnly and Listed(second), "exact reveal did not restore the off switch")
ui.mod.spec.global = "unpinned"
local readPresence = adapter.Presence
adapter.Presence = function(part, scope, setting)
    if part.key == "whole" then return false end
    return readPresence(part, scope, setting)
end
World.FireScript(ui.onFilter, "OnClick")
assert(#ui.listEntries == 0 and not ui.inspectedKey and not ui.inspector:IsShown(), "an entirely off scope kept a stale inspector")
World.FireScript(ui.allFilter, "OnClick")
assert(ui.inspector:IsShown() and ui.inspectedKey and Listed(second), "All did not recover an entirely off scope")
World.FireScript(ui.body, "OnHide")
assert(hidden == 1, "preview ownership was kept after hide")
-- The preview keeps its width first: list 200 and inspector 360 at most until it has 600 units, and it
-- stays at its 420 target until list and inspector are at their minimum.
local steps = { [860] = { 160, 320 }, [940] = { 160, 320 }, [990] = { 160, 360 }, [1100] = { 200, 360 },
    [1287] = { 240, 400 }, [1288] = { 240, 432 }, [1311] = { 240, 432 }, [1312] = { 264, 432 },
    [1440] = { 264, 432 } }
for w, step in pairs(steps) do
    ui.body:SetSize(w, 530)
    ui:Layout()
    local c = ui.columns
    assert(c.list >= 160 and c.inspector >= 320 and c.preview > 0 and c.inspectorX + c.inspector <= w)
    assert(c.list == step[1] and c.inspector == step[2], ("columns at %d: %d | %d | %d"):format(w, c.list, c.preview, c.inspector))
    assert(c.preview >= 600 or (c.list <= 200 and c.inspector <= 360), "list or inspector grew before the preview had 600 units")
    assert(c.preview >= 420 or (c.list == 160 and c.inspector == 320), "the preview went under its target while a column had room")
end
-- The smallest window's body has no room for a preview beside the inspector: the preview stands above it, 224 tall.
ui.body:SetSize(612, 530)
ui:Layout()
local stacked = ui.columns
assert(stacked.stacked and stacked.preview == stacked.inspector and stacked.previewX == stacked.inspectorX
    and stacked.inspectorX + stacked.inspector <= 612, "a narrow body did not stack the preview above the inspector")
assert(ui.previewColumn:GetHeight() == 224 and select(5, ui.inspector:GetPoint(1)) == -232,
    "the stacked inspector does not start one gap below the preview band")
ui.body:SetSize(1440, 530)
ui:Layout()
assert(not ui.columns.stacked and select(5, ui.inspector:GetPoint(1)) == 0, "a wide body kept the preview stacked")
-- Walk the real dropdown. The fixture supplies the in-between positions of the reverse ease-out clock.
do
    local saved = M.GetPersistentMenuStateTable("editorView")
    local initial, previous, reduced = saved.order, saved.beforePreview, M.Theme.ReducedMotionEnabled
    saved.order = "right"
    body:SetSize(1220, 530)
    ui:Layout()
    M.Theme.ReducedMotionEnabled = function() return false end
    local button, rows, popup = ui.layoutButton, {}
    local function Open()
        button:Click()
        assert(M.Widgets.IsDropdownOpen(button))
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame._msuf2Owner == button and frame._msuf2Value then rows[frame._msuf2Value] = frame end
            if frame:GetName() == "MSUF2NativeDropdownList" then popup = frame end
        end
    end
    local function X(frame) return select(4, frame:GetPoint(1)) end
    local function Check(c)
        assert(X(ui.elementPanel) == c.listX and X(ui.inspector) == c.inspectorX and X(ui.previewColumn) == c.previewX)
    end
    local function Hover(order)
        World.FireScript(rows[order], "OnEnter")
        mw:RunTimers()
    end
    local function Tick(left)
        local driver = assert(ui.orderMotion)
        driver.foldClock.GetSmoothProgress = function() return left end
        if left == 0 then driver.foldGroup:Finish() end
        World.FireScript(driver, "OnUpdate", 0)
    end
    Open()
    local c, count, paints = ui.columns, builds, refreshes
    assert(not ui.orderTask, "opening a layout picker moved the saved selection")
    World.FireScript(rows.first, "OnEnter")
    assert(ui.orderTask.timer.delay == 0.040)
    World.FireScript(rows.first, "OnLeave")
    mw:RunTimers()
    Check(c)
    Hover("first")
    local driver = assert(ui.orderMotion)
    assert(driver.foldClock.duration == 0.150 and driver.foldGroup.reverse)
    Tick(0.5)
    local x = X(ui.elementPanel)
    assert(x > 0 and x < c.inspector and X(ui.previewColumn) == c.previewX)
    World.FireScript(rows.first, "OnLeave")
    Hover("center")
    assert(X(ui.elementPanel) == x, "retarget snapped to a different position")
    Tick(0.5)
    assert(X(ui.elementPanel) == x / 2 and X(ui.previewColumn) < c.previewX)
    assert(ui.columns == c and c.order == "right" and saved.order == "right" and saved.beforePreview == previous)
    assert(builds == count and refreshes == paints, "a hover rebuilt editor contents")
    World.FireScript(popup, "OnKeyDown", "ESCAPE")
    Tick(0)
    Check(c)
    assert(not driver:GetScript("OnUpdate") and not ui.orderTask)
    Open()
    World.FireScript(popup, "OnKeyDown", "END")
    mw:RunTimers()
    Tick(0)
    assert(X(ui.previewColumn) == 0 and X(ui.inspector) < X(ui.elementPanel) and saved.order == "right")
    World.FireScript(popup, "OnKeyDown", "HOME")
    mw:RunTimers()
    Tick(0)
    Check(c)
    World.FireScript(popup, "OnKeyDown", "DOWN")
    mw:RunTimers()
    Tick(0.5)
    local mid = X(ui.previewColumn)
    World.FireScript(popup, "OnKeyDown", "ENTER")
    assert(saved.order == "center" and saved.beforePreview == "right" and c.order == "center")
    assert(X(ui.previewColumn) == mid and driver.channels[3].start == c.previewX + c.inspector + c.gap)
    Tick(0)
    Check(Shell.Columns(1220, true))
    assert(builds == count and refreshes == paints and not driver:GetScript("OnUpdate"))
    Open()
    M.Theme.ReducedMotionEnabled = function() return true end
    Hover("first")
    assert(X(ui.inspector) == 0 and not driver:GetScript("OnUpdate"))
    World.FireScript(rows.first, "OnLeave")
    mw:RunTimers()
    Check(c)
    World.FireScript(rows.first, "OnEnter")
    rows.first:Click()
    mw:RunTimers()
    assert(saved.order == "first" and saved.beforePreview == "right" and not ui.orderTask)
    Check(Shell.Columns(1220, true))
    M.Theme.ReducedMotionEnabled = function() return false end
    Open()
    Hover("center")
    Tick(0.5)
    body:SetSize(612, 530)
    ui:Layout()
    Hover("right")
    assert(ui.columns.stacked and not driver:GetScript("OnUpdate") and not ui.orderTask)
    Check(ui.columns)
    rows.right:Click()
    assert(saved.order == "right" and ui.columns.order == "right")
    body:SetSize(1220, 530)
    ui:Layout()
    Open()
    Hover("first")
    Tick(0.5)
    World.FireScript(ui.previewColumn, "OnHide")
    Check(ui.columns)
    assert(not driver:GetScript("OnUpdate"))
    Hover("center")
    Tick(0.5)
    World.FireScript(button, "OnHide")
    assert(not M.Widgets.IsDropdownOpen() and not driver:GetScript("OnUpdate"))
    Check(ui.columns)
    Open()
    Hover("first")
    Tick(0.5)
    World.FireScript(popup, "OnHide")
    Tick(0)
    Check(ui.columns)
    assert(not M.Widgets.IsDropdownOpen() and not driver:GetScript("OnUpdate"))
    -- Each pair starts in the same column. Dividers are row artwork, never focus stops.
    local orders = { "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }
    for _, order in ipairs({ "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts", "right" }) do
        Open()
        assert(popup._msuf2RowCount == 6)
        for i, key in ipairs(orders) do
            local row = rows[key]
            local line = row._msuf2DropdownDivider
            assert((line and line:IsShown() or false) == (i == 3 or i == 5))
            assert(row._msuf2Index == i and row._msuf2Selected:IsShown() == (key == saved.order))
        end
        local from = saved.order
        Hover(order)
        Tick(0.5)
        assert(saved.order == from and driver:GetScript("OnUpdate"))
        Tick(0)
        rows[order]:Click()
        assert(saved.order == order and ui.columns.order == order and not driver:GetScript("OnUpdate"))
        Check(Shell.Columns(1220, true))
    end
    M.Widgets.OpenDropdown(button, { "a", "b", "c", "d", "e", "f" }, "a", function() end)
    assert(not rows.first._msuf2DropdownDivider:IsShown() and not rows.previewPartsSettings._msuf2DropdownDivider:IsShown(),
        "a reused dropdown kept the layout dividers")
    M.Widgets.CloseDropdown()
    M.Theme.ReducedMotionEnabled = reduced
    saved.order, saved.beforePreview = initial, previous
    ui:Layout()
end
print(("PASS editor shell %s: 400 settings, %d rows built, zero setting writes"):format(client or "Mainline", builds))

-- Independent inventory of the former Swing Timers controls, including colors that used to live in palettes.
if client ~= "Forever" then
    assert(not M.PageDescriptor("swingtimers") and not M.SwingTimerPreview and not mw.core.SwingTimer)
else
    assert(M.SelectPage("swingtimers"))
    mw:RunTimers()
    local ui = assert(M.cache.swingtimers.editorUI, "Swing Timers must use the editor shell")
    ui.body:SetSize(1350, 620)
    -- The fixture does not resolve the inspector's opposing anchors.
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    local fields = {
        ["Whole bar"] = "display fill direction opacity width height scale x y", ["When shown"] = "enabled visibility",
        Bar = "texture color", Background = "backgroundTexture backgroundColor backgroundOpacity", Border = "borderColor borderSize",
        Name = "title", Time = "time font fontSize outline textAlign textX textY textColor", ["Out of range"] = "reachCheck reachOpacity reachColor",
    }
    local expected, seen, total = { ["swingTimers.enabled"] = "Whole bar" }, {}, 0
    for _, hand in ipairs({ "main", "off", "ranged" }) do
        assert(ui:SetScope(hand))
        local function Expect(home, keys)
            for key in keys:gmatch("%S+") do expected["swingTimers." .. hand .. "." .. key] = home end
        end
        for home, keys in pairs(fields) do Expect(home, keys) end
        if hand == "main" then
            Expect("Whole bar", "offhandLane")
            Expect("Next swing", "nextSwingCue nextSwingColor nextSwingText nextSwingAttackColors")
            for _, id in ipairs({ 78, 845, 6807, 2973 }) do Expect("Next swing", "nextSwingLabel" .. id .. " nextSwingColor" .. id) end
        end
        local inHand = {}
        assert(#ui.homes == (hand == "main" and 9 or 8))
        for _, home in ipairs(ui.homes) do
            assert(M.UnitEditorHomes.Open(ui, home.key))
            for _, item in ipairs(M.UnitEditorHomes.Settings(ui, home)) do
                local setting = item.setting
                local path = setting.savedKey
                if path then
                    assert(not inHand[path], "duplicate in " .. hand .. ": " .. path)
                    inHand[path] = true
                    assert(expected[path] == home.key, path .. " in " .. home.key)
                    assert(not seen[path] or path == "swingTimers.enabled" and seen[path] == setting, "duplicate " .. path)
                    if not seen[path] then total = total + 1 end
                    seen[path] = setting
                    assert(ui:Reveal(hand, item.part.key, setting), "failed reveal " .. path)
                    -- A color sits behind its part's color dots (no row): the reveal ends on them.
                    local dots = ui.colorDots and ui.colorDots[setting]
                    if dots then
                        assert(dots:IsVisible() and not ui.unitEditorWidgets[setting.key], "hidden dots " .. path)
                    else
                        local widget = assert(ui.unitEditorWidgets[setting.key], "unbuilt " .. path)
                        assert(widget:IsVisible(), "hidden " .. path)
                        assert(widget._msuf2CommandAction.settingKey == path, "wrong binding " .. path)
                    end
                    assert(ui.homeKey == home.key, "wrong landing " .. path)
                end
            end
        end
    end
    for path in pairs(expected) do assert(seen[path], "lost " .. path) end
    assert(total == 104, total)
    local view = M.GetPersistentMenuStateTable("editorView")
    local saved = view.order
    for _, order in ipairs({ "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }) do
        view.order = order
        ui:Layout()
        assert(ui.columns.order == order and not ui.columns.stacked and ui.homeKey == "Out of range")
    end
    ui.body:SetSize(600, 900)
    ui:Layout()
    assert(ui.columns.stacked and ui.scope == "ranged" and ui.homeKey == "Out of range")
    view.order = saved
    ui.body:SetSize(1350, 620)
    ui:Layout()
    local preview, swing = ui.preview, mw.core.SwingTimer
    local function Click(button)
        assert(button:IsVisible())
        World.FireScript(button, "OnClick", "LeftButton")
        mw:RunTimers()
    end
    -- Off, the preview says so, offers no dragging and turns the module on; it never starts the preview by itself.
    do
        assert(ui.partByKey["Whole bar"].label == "Swing Timers", "the module's switch is not named after it")
        local whole, was = ui.partByKey["Whole bar"], swing.GetEnabled()
        assert(ui.mod.adapter.SetPresence(whole, ui.scope, true))
        M.Refresh(ui.ctx)
        mw:RunTimers()
        assert(swing.GetEnabled() and preview.drag:IsEnabled() and not preview.offNote:IsShown())
        preview.frame:SetSize(640, 480)
        preview.Paint()
        local enabledRoom = preview.canvasHeight
        local alpha = preview.samples.main:GetAlpha()
        assert(ui.mod.adapter.SetPresence(ui.partByKey["Whole bar"], ui.scope, false))
        M.Refresh(ui.ctx)
        mw:RunTimers()
        assert(preview.offNote:IsShown() and not preview.drag:IsEnabled(), "the preview looks usable while the module is off")
        assert(preview.samples.main:GetAlpha() < alpha and not swing.GetPreview() and not preview.drag:GetChecked())
        assert(preview.canvasHeight <= enabledRoom - preview.offNote:GetHeight(), "disabled message covers the sample bars")
        local steps = #M.historyUndo
        Click(preview.offNote.turnOn)
        assert(swing.GetEnabled() and not preview.offNote:IsShown() and preview.drag:IsEnabled(), "Turn on did not turn the module on")
        assert(preview.samples.main:GetAlpha() == alpha and not swing.GetPreview(), "turning the module on started the preview")
        assert(preview.canvasHeight == enabledRoom, "hidden module message still takes up space")
        assert(#M.historyUndo == steps + 1 and M.Undo() and not swing.GetEnabled() and M.Redo(), "Turn on is not one undo step")
        mw:RunTimers()
        assert(ui.mod.adapter.SetPresence(whole, ui.scope, was))
        M.Refresh(ui.ctx)
        mw:RunTimers()
    end
    do
        local tools = {}
        for _, child in ipairs({ preview.canvas:GetChildren() }) do
            local label = child._msuf2Label
            if label then tools[label:GetText()] = child end
        end
        for _, label in ipairs({ "-", "+", "Fit" }) do
            local button = assert(tools[M.Tr(label)], label)
            assert(button:GetWidth() >= M.Theme.MeasureButtonWidth(button, 32), "clipped swing tool " .. label)
        end
        assert(not tools["?"] and not preview.rail:IsShown())
        Click(tools["-"])
        assert(preview.zoom == 1.25)
        Click(tools["+"])
        assert(preview.zoom == 1.5)
        Click(tools[M.Tr("Fit")])
        assert(preview.zoom == nil)
        World.FireScript(preview.canvas, "OnMouseUp", "RightButton")
        assert(preview.rail:IsShown())
        Click(preview.layerButtons[1])
        Click(preview.layerButtons[2])
        assert(not preview.layerVisibility.bar and not preview.layerVisibility.background)
        Click(preview.layerButtons[1])
        Click(preview.layerButtons[2])
        World.FireScript(preview.canvas, "OnMouseUp", "RightButton")
        assert(not preview.rail:IsShown())
    end
    local function Find(hand, key)
        local path = "swingTimers." .. hand .. "." .. key
        local _, opened, focused, exact = M.SearchBridge.OpenSearchTarget("swingtimers", key, nil, nil, nil,
            { pageKey = "swingtimers", settingKey = path, controlId = seen[path].control })
        assert(opened and focused and exact and ui.scope == hand and ui.homeKey == expected[path], path)
        return assert(ui.unitEditorWidgets[seen[path].key])
    end
    do
        local flash, play = nil, M.Theme.PlayNeonFlash
        M.Theme.PlayNeonFlash = function(button) flash = button end
        for _, path in ipairs({ "swingTimers.off.color", "swingTimers.main.nextSwingColor", "swingTimers.ranged.textColor" }) do
            local setting = assert(seen[path])
            flash = nil
            local _, opened, focused, exact = M.SearchBridge.OpenSearchTarget("swingtimers", setting.label, nil, nil, nil,
                { pageKey = "swingtimers", settingKey = path, controlId = setting.control })
            mw:RunTimers()
            assert(opened and focused and exact and ui.homeKey == expected[path], path)
            assert(flash and flash == ui.colorDots[setting] and flash:IsVisible() and not ui.revealSetting, "no visible color hit for " .. path)
        end
        M.Theme.PlayNeonFlash = play
    end
    local initial = swing.Get("off", "width")
    local width = Find("off", "width")
    World.FireScript(width, "OnEditFocusGained")
    width:SetText("1200")
    World.FireScript(width, "OnEnterPressed")
    assert(swing.Get("off", "width") == 1200, "four-digit entry failed")
    World.FireScript(width, "OnEditFocusGained")
    width:SetText("8")
    World.FireScript(width, "OnEscapePressed")
    assert(swing.Get("off", "width") == 1200, "Escape saved an edit")
    Click(preview.bar.resetButton)
    Click(preview.axes.width.plusButton)
    assert(swing.Get("off", "width") == initial + 1)
    Click(preview.bar.resetButton)
    assert(swing.Get("off", "width") == swing.Default("off", "width"))
    Click(preview.samples.ranged.selectButton)
    assert(ui.scope == "ranged" and preview.selected == "ranged")
    for i, scene in ipairs({ "Fighting", "Next swing", "Out of range", "Waiting" }) do
        Click(preview.sceneButtons[i])
        assert(preview.scene == scene)
        if i == 2 then assert(preview.samples.main.Cue:IsShown()) end
        if i == 3 then assert(preview.samples.ranged.Bar:GetValue() > 0, "missing ranged fill") end
        if i == 4 then assert(preview.samples.main.Bar:GetValue() == 0) end
    end
    Click(preview.samples.main.selectButton)
    assert(ui.scope == "main")
    for key, value in pairs({ backgroundOpacity = 37, borderSize = 6 }) do
        local command = Find("main", key)._msuf2CommandAction
        command.set(value)
        local part = ui.partByKey[expected["swingTimers.main." .. key]]
        assert(ui:Reveal("main", part.key, part.presence))
        local switch = ui.unitEditorWidgets[part.presence.key]
        Click(switch)
        assert(swing.Get("main", key) == 0, key)
        Click(switch)
        assert(swing.Get("main", key) == value, key)
        command.set(value - 1)
        command.set(0)
        Click(switch)
        assert(swing.Get("main", key) == value - 1, "slider lost " .. key)
    end
    local style = Find("main", "display")
    assert(style._msuf2TileFace and #style.buttons == 2)
    assert(ui.homesHint:GetParent() == preview.canvas)
    Click(style.buttons[2])
    assert(swing.Get("main", "display") == "text" and not preview.samples.main.Bar:IsShown())
    Click(style.buttons[1])
    assert(swing.Get("main", "display") == "bar" and preview.samples.main.Bar:IsShown())
    local palette = ui.unitEditorWidgets[preview.fields.main.palette.key]
    assert(palette._msuf2TileFace and #palette.buttons == 6)
    -- A translated palette name can wrap below the bar, e.g. the German Clean Modern caption.
    for _, tile in ipairs(palette.buttons) do
        local barBottom = tile.sample:GetHeight() - select(5, tile.sample:GetPoint(1))
        local inset = select(5, tile._msuf2Label:GetPoint(1))
        assert(tile:GetHeight() - barBottom - inset >= 2 * M.Theme.editorType.editorTile, "swing swatch covers a two-line caption")
        assert(tile:GetHeight() - select(5, tile:GetPoint(1)) <= palette:GetHeight(), "swing tile extends past its palette")
    end
    assert(palette:GetHeight() <= palette:GetParent():GetHeight(), "swing palette extends past its row")
    local original = swing.Get("main", "color")
    local originalBack = swing.Get("main", "backgroundColor")
    local originalEdge = swing.Get("main", "borderColor")
    local function IsOriginal()
        return mw.core.ProfileFields.Equal(original, swing.Get("main", "color"))
            and mw.core.ProfileFields.Equal(originalBack, swing.Get("main", "backgroundColor"))
            and mw.core.ProfileFields.Equal(originalEdge, swing.Get("main", "borderColor"))
    end
    Click(palette.buttons[2])
    assert(palette._msuf2CommandAction.get() == "Midnight Blue")
    assert(M.Undo() and IsOriginal(), "palette did not undo all three colors together")
    assert(M.Redo() and palette._msuf2CommandAction.get() == "Midnight Blue", "palette redo")
    Click(palette.buttons[6])
    assert(IsOriginal(), "lost custom colors")
    Click(ui.headerAction)
    local popup = assert(ui.copyPopup.GetPopup())
    Click(popup.from)
    Click(popup._targetBtns.off)
    assert(not popup._targetBtns.all:IsShown() and ui.copyPopup.target == "main")
    Click(popup.checkNone)
    assert(not ui.copyPopup.ready)
    local appearance = popup._checks[2]
    appearance:SetChecked(true)
    Click(appearance)
    local width, x = swing.Get("main", "width"), swing.Get("main", "x")
    local border = swing.Get("off", "borderSize")
    assert(border ~= 5)
    Click(popup.run)
    assert(swing.Get("main", "borderSize") == border and swing.Get("off", "borderSize") == border)
    assert(swing.Get("main", "width") == width and swing.Get("main", "x") == x)
    assert(M.Undo() and swing.Get("main", "borderSize") == 5)
    Click(ui.headerAction)
    Click(popup.checkAll)
    Click(popup._runBtn)
    assert(swing.Get("off", "borderSize") == 5 and not popup:IsShown())
    local oldPrompt, accept = M.ShowPrompt
    M.ShowPrompt = function(_, opts) accept = opts.onAccept end
    Click(ui.headerSecondaryAction)
    M.ShowPrompt = oldPrompt
    assert(accept() and swing.Get("main", "borderSize") == swing.Default("main", "borderSize"))
    assert(swing.Get("off", "borderSize") == 5, "reset changed another hand")
    -- One reset restyles the live bars once; a confirmation answered after the menu closed resets nothing.
    local applies, apply = 0, swing.Apply
    swing.Apply = function(...) applies = applies + 1 return apply(...) end
    M.ShowPrompt = function(_, opts) accept = opts.onAccept end
    Click(ui.headerSecondaryAction)
    assert(accept())
    swing.Apply = apply
    assert(applies == 1, "reset applied the module " .. applies .. " times")
    swing.Set("main", "width", 503)
    Click(ui.headerSecondaryAction)
    M.ShowPrompt = oldPrompt
    M.frame:Hide()
    assert(not accept() and swing.Get("main", "width") == 503, "reset ran after the menu closed")
    M.frame:Show()
    assert(M.SelectPage("swingtimers"))
    mw:RunTimers()
    -- "Only the number" always shows the time: Time reads on there and its rows stay open.
    local timePart, adapter = ui.partByKey.Time, ui.mod.adapter
    swing.Set("main", "time", false)
    Click(style.buttons[2])
    assert(adapter.Presence(timePart, "main") == true and not adapter.CanToggle(timePart, "main"), "number-only time reads off")
    Click(style.buttons[1])
    assert(adapter.Presence(timePart, "main") == false and adapter.CanToggle(timePart, "main"))
    swing.Set("main", "time", true)
    -- Next swing off shows no queued attack; a number-only ranged bar keeps its number; no Snap that dragging ignores.
    swing.Set("main", "nextSwingCue", false)
    preview.ShowScene("Next swing")
    assert(not preview.samples.main.Cue:IsShown(), "queued attack shown while Next swing is off")
    swing.Set("main", "nextSwingCue", true)
    preview.ShowScene("Fighting")
    swing.Set("ranged", "display", "text")
    preview.Paint()
    assert(preview.samples.ranged.Time:IsShown() and preview.samples.ranged.Time:GetText() ~= "", "number-only ranged vanished")
    swing.Set("ranged", "display", "bar")
    assert(not preview.bar.snap, "Snap does not reach Swing Timer dragging")
    -- What a switch and My colors bring back belongs to the profile it was seen in.
    local db = M.EnsureDB()
    local profileA = db.swingTimers
    local border = ui.partByKey.Border
    Find("main", "borderSize")._msuf2CommandAction.set(7)
    assert(ui:Reveal("main", "Border", border.presence))
    local borderSwitch = ui.unitEditorWidgets[border.presence.key]
    Click(borderSwitch)
    local mine = { 0.1, 0.2, 0.3 }
    swing.Set("main", "color", mine)
    Click(palette.buttons[2])
    db.swingTimers = { enabled = profileA.enabled }
    assert(swing.Get("main", "borderSize") == swing.Default("main", "borderSize"), "second profile not in use")
    M.Refresh()
    mw:RunTimers()
    Find("main", "borderSize")._msuf2CommandAction.set(3)
    assert(ui:Reveal("main", "Border", border.presence))
    Click(borderSwitch)
    swing.Set("main", "color", { 0.9, 0.9, 0.1 })
    Click(palette.buttons[3])
    db.swingTimers = profileA
    M.Refresh()
    mw:RunTimers()
    assert(ui:Reveal("main", "Border", border.presence))
    Click(borderSwitch)
    assert(swing.Get("main", "borderSize") == 7, "border came back with another profile's thickness")
    Click(palette.buttons[6])
    assert(mw.core.ProfileFields.Equal(swing.Get("main", "color"), mine), "My colors lost this profile's colors")
    assert(M.SelectPage("home"))
    mw:RunTimers()
    assert(M.activeKey == "home")
    local paints, originalPaint = 0, swing.PaintMenuPreview
    swing.PaintMenuPreview = function(...) paints = paints + 1 return originalPaint(...) end
    preview.Paint()
    assert(paints == 0, "hidden preview painted")
    assert(M.SelectPage("swingtimers"))
    mw:RunTimers()
    assert(paints > 0 and preview.samples.main:IsVisible(), "preview did not reopen")
    swing.PaintMenuPreview = originalPaint
    assert(M.SelectPage("home"))
    print("PASS Swing Timers: 104 settings, three hands, all six orders and stacked")
end

-- The vertical preview docks are independent of every horizontal editor order.
if client == "Forever" then
    local view = M.GetPersistentMenuStateTable("editorView")
    local open, choose, checked = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, items, current, callback)
        assert(#items == 2)
        choose, checked = callback, current
    end
    M.RegisterPage("dock_contract", { title = "Preview", build = function(ctx)
        local builder = M.Widgets.PageBuilder(ctx)
        local _, toolbar, record = M.Widgets.FixedPreviewSection(ctx, builder, { title = "Preview", height = 180 })
        M.EditorShell.DockLayout(toolbar, record, toolbar)
    end })
    local function Dock(below)
        assert(M.SelectPage("dock_contract"))
        mw:RunTimers()
        local dock = assert(M.scrollFrame._msuf2StickyPageHeaders[1])
        assert(dock.active and dock.section:IsShown())
        assert(M.pageHeaderHost:GetPoint(1) == (below and "BOTTOMLEFT" or "TOPLEFT"), "wrong vertical preview position")
        assert((select(2, M.scrollFrame:GetPoint(1)) == M.pageHeaderHost) == not below, "wrong scroll anchor")
        World.FireScript(dock.layoutButton, "OnClick", "LeftButton")
        assert(checked == (below and "right" or "center"), "wrong selected dock order")
        return dock
    end
    assert(view.dockBelow == nil)
    view.order, view.beforePreview = "first", "right"
    local dock = Dock(false)
    choose("right")
    assert(M.SavePersistentMenuState().editorView.dockBelow == true)
    assert(view.order == "first" and view.beforePreview == "right")
    assert(M.pageHeaderHost:GetPoint(1) == "BOTTOMLEFT")
    assert(M.SelectPage("home"))
    mw:RunTimers()
    assert(not dock.active and not dock.section:IsShown(), "hidden preview kept ownership")
    choose("center")
    assert(view.dockBelow, "a stale dropdown changed the dock after leaving the page")
    view.order = "center"
    Dock(true)
    choose("center")
    assert(not view.dockBelow and view.order == "center" and view.beforePreview == "right")
    assert(M.pageHeaderHost:GetPoint(1) == "TOPLEFT")
    view.order = "right"
    dock = Dock(false)
    M.Widgets.OpenDropdown = open
    World.FireScript(dock.layoutButton, "OnClick", "LeftButton")
    assert(M.Widgets.IsDropdownOpen())
    assert(M.SelectPage("home"))
    assert(not M.Widgets.IsDropdownOpen(), "layout dropdown outlived its preview")
end

-- Setting the scroll offset can fire OnVerticalScroll before the new scope has
-- swapped in its rows. Boss controls cannot resolve against the Player scope.
do
    local source = M.SupportsFrameScope("boss") and "boss" or "target"
    assert(M.Open("uf_" .. source))
    mw:RunTimers()
    local editor = M.cache.uf_editor.editorUI
    assert(editor.scope == source)
    editor.body:SetSize(1220, 530)
    editor.inspectorPanel:SetSize(402, 240)
    editor:Layout()
    assert(M.UnitEditorHomes.Open(editor, "Buffs"))
    mw:RunTimers()
    local scroll, old = editor.inspectorPanel, assert(editor.currentRows)
    local raw, resets = scroll._msuf2RawSetVerticalScroll, 0
    raw(scroll, 420)
    World.FireScript(scroll, "OnVerticalScroll", 420)
    -- Model a scrolled-in view whose off-screen Show as tile has not yet been built.
    for _, entry in ipairs(editor.entries) do
        if entry.custom and entry.custom.key:find("/Show as:", 1, true) then old.widgets[entry.custom.key] = nil end
    end
    assert(scroll:GetVerticalScroll() > 0)
    scroll._msuf2RawSetVerticalScroll = function(self, offset)
        raw(self, offset)
        if editor.scope == "player" and editor.currentRows == old and offset == 0 then
            resets = resets + 1
            local visible = old.visible
            World.FireScript(self, "OnVerticalScroll", offset)
            assert(old.visible == visible, "scroll reset repainted the previous scope under Player")
        end
    end
    assert(editor:SetScope("player"))
    scroll._msuf2RawSetVerticalScroll = raw
    mw:RunTimers()
    assert(resets == 1 and editor.scope == "player" and editor.currentRows ~= old, "scope switch did not swap inspector rows")
    assert(next(editor.currentRows.visible) and not next(old.visible), "Player must replace the previous controls")
    assert(editor:SetScope(source) and editor.currentRows == old and next(old.visible), "returning to the previous scope lost its rows")
end
