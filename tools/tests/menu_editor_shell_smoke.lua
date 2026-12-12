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
    [1287] = { 240, 400 }, [1288] = { 240, 432 }, [1440] = { 240, 432 } }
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
print(("PASS editor shell %s: 400 settings, %d rows built, zero setting writes"):format(client or "Mainline", builds))
